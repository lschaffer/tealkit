# Plan: Migrate `tealkit_server` on `tealkit.dev` from Docker to a Native `systemd` Service

## Goal
Replace the `tealkit_server` Docker container on `tealkit.dev` (Ubuntu x86_64) with a native `systemd` service running as user `tealkit`, remove the Docker container, and add a repeatable deployment script — while **preserving 100% of existing file paths, settings, secrets, and the SQLite database**, so the mobile/desktop Coding Agent has direct access to host tools (`git`, `dart`, `flutter`, `python3`, etc.).

---

## Verified Current Server State (`tealkit.dev`)
* **Host OS & Tools**: Ubuntu x86_64, user `tealkit` (`uid=1000`, `docker` group); already has `/usr/bin/git`, `/snap/bin/dart` (`3.14.3`), `/snap/bin/flutter`, `/usr/bin/python3`. Missing on host: `node`/`npm`/`npx`, `uv`/`uvx`, `chromium`.
* **Current Docker Container** (`/apps/containers/docker-compose.yaml`):
  * Service `tealkit_server` (`tealkit_server:prod-full`) on internal Docker network `proxy`, port `7771`.
  * Sibling containers staying in Docker: `nginx` (`80`/`443`), `weather-sensors-mcp` (`3945`), `matplotlib-mcp-server` (`3950`).
* **Current Volume Mounts & Database**:
  * `/apps/containers/vol/tealkit_server/data` → `/data` (`config.json`, `master.key`, `secrets.enc`, `scripts.json`, `db/tealkit_server.sqlite` + `-wal`/`-shm`, `models/`, `output/`, `js_scripts/`, `py_scripts/`, `.npm-global/`, `.cache/`)
  * `/apps/containers/vol/tealkit_server/tealkit` → `/tealkit`
  * `/apps/containers/vol/tealkit_server/files` → `/tealkit/files` (`projects/`, `mcp_servers/`, `docker-status-report/`)
  * `/apps/containers/vol/tealkit_server/upload` → `/home/tealkit/upload` (note: `/home/tealkit/upload` already exists on host)
* **Current Nginx Routing**:
  * `/apps/containers/vol/nginx/conf.d/configs/tealkit_server.conf` → `proxy_pass http://tealkit_server:7771/;`
  * `/apps/containers/vol/nginx/conf.d/default.conf` (line 43) → `proxy_pass http://tealkit_server:7771/;`

---

## Strategy: Zero-Breakage Path & Data Preservation

1. **Preserve Exact Container Paths on Host via Symlinks** (zero DB/config path rewriting needed):
   * Neither `/data` nor `/tealkit` exist on the host root today.
   * Create root symlinks pointing directly to the existing Docker volume folders:
     * `/data` → `/apps/containers/vol/tealkit_server/data`
     * `/tealkit` → `/apps/containers/vol/tealkit_server/tealkit`
     * `/tealkit/files` → `/apps/containers/vol/tealkit_server/files` (replacing the empty mount-point directory inside `tealkit/`)
   * Keep `TEALKIT_DATA_DIR=/data` and `TEALKIT_FILES_DIR=/tealkit/files` identical in `systemd` so every path stored in `tealkit_server.sqlite`, `config.json`, RAG sources, and workspace sessions (`/tealkit/files/projects/...`) resolves unchanged.
   * Preserve `/home/tealkit/upload` (sync/symlink if `/apps/containers/vol/tealkit_server/upload` has files).

2. **Preserve Container-to-Container Hostnames & Nginx Proxy**:
   * **Nginx (Docker) → `tealkit-server` (Host)**:
     * Add `extra_hosts: ["host.docker.internal:host-gateway"]` to `nginx` in `/apps/containers/docker-compose.yaml`.
     * Update `proxy_pass http://tealkit_server:7771/;` → `proxy_pass http://host.docker.internal:7771/;` in both `tealkit_server.conf` and `default.conf`.
     * Ensure host firewall (`ufw`) blocks external access to port `7771` while allowing `127.0.0.1` and the Docker bridge subnet.
   * **`tealkit-server` (Host) → Docker MCP Containers**:
     * Both `weather-sensors-mcp` (`3945`) and `matplotlib-mcp-server` (`3950`) are already published on the host.
     * Add `127.0.0.1 weather-sensors-mcp matplotlib-mcp-server` to `/etc/hosts` so any existing MCP URLs stored in `config.json` continue working without edits.

3. **Safe Database Cutover & Rollback Backup**:
   * Before touching anything, stop the `tealkit_server` container cleanly (`docker compose stop tealkit_server`) so SQLite flushes its 4.5 MB WAL (`tealkit_server.sqlite-wal`).
   * Copy a timestamped backup of `tealkit_server.sqlite*`, `config.json`, `secrets.enc`, `master.key`, `docker-compose.yaml`, and Nginx configs to `/apps/containers/backups/pre-systemd-<timestamp>/`.

---

## Scripts to Create

### 1. One-Time Migration & Provisioning Script: `scripts/migrate-server-to-systemd.sh`
Runs on `tealkit.dev` (idempotent, requires `sudo`/root for `/etc/systemd`, `/data`, `/tealkit`, `/etc/hosts`):
1. **Pre-flight & Backup**: Verify host tools, stop `tealkit_server` container cleanly, back up SQLite DB + config + compose + Nginx configs.
2. **Host Symlinks & `/etc/hosts`**: Create `/data`, `/tealkit`, `/tealkit/files` symlinks and add `weather-sensors-mcp` / `matplotlib-mcp-server` loopback entries.
3. **Optional MCP Host Toolchain**: Optionally install `nodejs`/`npm` and `uv`/`uvx` if missing so stdio MCP servers (`npx`, `uvx`) keep working alongside `git`, `dart`, `flutter`, and `python3`.
4. **Native Binary Installation (`/opt/tealkit-server/`)**:
   * Copy/extract built Linux x64 bundle into `/opt/tealkit-server/bundle/` (`bin/tealkit_server`, `lib/`), owned by `tealkit:tealkit`.
   * Note: Using the host's Dart 3.14.3 (`dart build cli`) compiles natively on Ubuntu x86_64 with all Linux native assets (`sqlite3`, etc.) — no Docker build required.
5. **Environment & `systemd` Unit**:
   * Generate `/etc/tealkit-server/tealkit-server.env` (`chmod 600`, owned by `tealkit:tealkit`) containing `TEALKIT_API_KEY` (copied from `/apps/containers/.env`), `TEALKIT_DATA_DIR=/data`, `TEALKIT_FILES_DIR=/tealkit/files`, `TEALKIT_HOST=0.0.0.0`, `TEALKIT_PORT=7771`, `TZ=Europe/Berlin`, `LD_LIBRARY_PATH=/opt/tealkit-server/bundle/lib`, `NPM_CONFIG_PREFIX=/data/.npm-global`, `NPM_CONFIG_CACHE=/data/.cache/npm`, `UV_CACHE_DIR=/data/.cache/uv`, and full `PATH` (`/home/tealkit/.local/bin:/data/.npm-global/bin:/snap/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`).
   * Create `/etc/systemd/system/tealkit-server.service`:
     * `User=tealkit`, `Group=tealkit`
     * `WorkingDirectory=/opt/tealkit-server`
     * `EnvironmentFile=/etc/tealkit-server/tealkit-server.env`
     * `ExecStart=/opt/tealkit-server/bundle/bin/tealkit_server`
     * `Restart=always`, `RestartSec=5`
     * `systemctl daemon-reload && systemctl enable --now tealkit-server`
6. **Remove Container & Update Nginx**:
   * Remove `tealkit_server` container (`docker rm tealkit_server`) and remove the `tealkit_server:` block from `/apps/containers/docker-compose.yaml`.
   * Add `extra_hosts: ["host.docker.internal:host-gateway"]` to `nginx` in `docker-compose.yaml`, update `tealkit_server.conf` + `default.conf`, and recreate/reload `nginx` (`docker compose up -d nginx`).
7. **Verification**:
   * `systemctl is-active tealkit-server`
   * `curl -fsS http://127.0.0.1:7771/health`
   * `curl -fsS https://tealkit.dev/tealkitserver/health`
   * Verify `git --version` & `dart --version` inside the `tealkit-server` service environment.

### 2. Ongoing Deploy Script (Windows Workstation → `tealkit.dev`): `scripts/deploy-server-systemd.ps1`
For future updates after `dart_mcp_core` / `server/` changes:
1. Syncs `server/` and `api/` (excluding `build/`, `data/`, `.dart_tool/`) to `/opt/tealkit-server/src/` on `tealkit.dev`.
2. Runs `dart pub get && dart build cli --output /opt/tealkit-server/staging` natively on `tealkit.dev` (using host Dart SDK).
3. Atomically swaps `/opt/tealkit-server/bundle` → restarts `tealkit-server.service` (with automatic rollback if `/health` fails within 15s).
4. Verifies `https://tealkit.dev/tealkitserver/health` and prints the last 20 lines of `journalctl -u tealkit-server`.

---

## Decisions to Confirm Before Implementing
1. **Build location**: Compile natively on `tealkit.dev` using the installed Dart 3.14.3 SDK (fastest, zero cross-compile issues), or upload a pre-built Linux binary? *(Recommended: build natively on `tealkit.dev`.)*
2. **Host MCP tools**: Should `migrate-server-to-systemd.sh` also install `nodejs`/`npm` and `uv`/`uvx` on the host so stdio MCP servers (`npx`, `uvx`) keep working? *(Recommended: yes.)*
3. **Old Docker image cleanup**: After verifying the `systemd` service is healthy, should the script also remove the unused `tealkit_server:prod-full` Docker image and old `/apps/containers/tealkit_server.prod_full.tar` (1.76 GB), or keep them temporarily for rollback? *(Recommended: keep for a few days, delete manually once verified.)*
