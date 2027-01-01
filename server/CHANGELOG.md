# Changelog - TealKit Server (`tealkit_server`)

All notable changes to the TealKit Server daemon and deployment tooling are documented in this file.

## 1.0.236

- **Synchronized Suite Release (`v3.0.14+231`)**:
  - Aligned server build and native Linux `systemd` deployment with TealKit App `3.0.14+231`, `tealkit_cli` `1.4.34`, `tealkit-vscode` `0.1.41`, and `TealKit.VisualStudio` `0.1.21` (`dart_mcp_core` / `flutter_ui_mcp*` `^2.0.1`).

## 1.0.235

- **Major AI Provider SDK & `llamadart` Upgrades**:
  - Upgraded `openai_dart` (`^15.0.0+1`, with custom Chat tool-call `tc.custom == null` guard in `server_llm_runner.dart`), `anthropic_sdk_dart` (`^12.0.0+1`), `googleai_dart` (`^15.0.0+1`), `ollama_dart` (`^6.0.0+1`), and `llamadart` (`^0.39.0`, native `llama.cpp v1.2.0-7`, `LlamaGpuDeviceLostException`, faster lazy tool calling).

## 1.0.234

- **Live SSH Credential Refresh & Virtual Internal MCP Proxy Re-Initialization (`server_internal_mcp.dart`, `server_runner.dart`)**:
  - Updated `ServerSshMcp._connect()` to dynamically pick up newly saved global SSH credentials from `ServerDataSourcesService` when no explicit task-level host override is provided (dropping stale connections automatically).
  - Allowed `/api/v1/mcp/servers/<internal>/start` for virtual internal MCPs (`ssh`, `weather`, `document`, `pdf`, `py_bridge`, `toolbox`) to cleanly re-initialize with fresh `initParams` instead of returning `409 Server already running` with stale settings.
- **Dependency Upgrades**:
  - Upgraded `enough_mail ^3.0.6`, `mailer ^7.4.0`, `openai_dart ^14.0.0`, `archive ^4.8.3`, `dartssh2 ^4.6.0`, `http ^1.7.0`, and `uuid ^4.7.0` to align with the TealKit App & CLI suite.

## 1.0.233

- **Native Linux `systemd` Deployment & Docker-to-Host Migration (`scripts/migrate-server-to-systemd.sh`, `scripts/deploy-server-systemd.ps1`)**:
  - Added one-time idempotent Docker → `systemd` migration script (`scripts/migrate-server-to-systemd.sh`) and repeatable Windows deployment script (`scripts/deploy-server-systemd.ps1`) compiling `tealkit_server` natively on Linux x64 (`dart build cli`) into `/opt/tealkit-server/bundle`.
  - Preserves 100% of existing container paths (`/data`, `/tealkit`, `/tealkit/files`, `/home/tealkit/upload`), settings (`config.json`, `secrets.enc`, `master.key`), and SQLite database (`tealkit_server.sqlite`) via host symlinks and pre-migration backups.
  - Exposes full host developer & MCP toolchains (`git`, `dart`, `flutter`, `node`/`npm`/`npx`, `python3`, `uv`/`uvx`) directly to remote Coding Mode (`terminal_exec`) while routing public HTTPS traffic through Docker Nginx via `host.docker.internal:7771` and preserving sibling Docker MCP containers (`weather-sensors-mcp`, `matplotlib-mcp-server`).
  - Added atomic bundle swap with automatic rollback on failed `/health` check and scoped `sudoers` rules so ongoing deploys run purely as user `tealkit`.

## 1.0.232

- **Synchronized Suite Upgrade (`v3.0.8`)**:
  - Upgraded `llamadart` to `^0.28.0` and aligned server build versions with TealKit App `3.0.8`, CLI `1.4.24`, VS Code `0.1.30`, and Visual Studio `0.1.10`.

## 1.0.227 – 1.0.231

- **Coding Tools & Session Hardening**:
  - Added configurable `terminal_shell` and `fs_grep` coding tool support across Server, App, CLI, and IDE extensions.
  - Added project-scoped coding sessions, `max_session_files`, `max_reload_messages`, `compression_threshold`, `timeout_seconds`, and `reasoning_effort` settings sync.

## 1.0.224 – 1.0.226

- **SQLite + `sqlite_vector` Unified Engine (DuckDB Removal)**:
  - Completed migration from DuckDB to unified `sqlite3` + `sqlite_vector` database engine (`tealkit_server.sqlite`), eliminating native DuckDB crashes and simplifying Linux deployments.
  - Added execution limits, document download links, remote mobile Coding Mode, and `generate_image` / GitHub API tools.

## 1.0.49 – 1.0.52

- Migrated to direct native provider SDKs (`openai_dart`, `anthropic_sdk_dart`, `ollama_dart`, `googleai_dart`), deterministic tool call IDs, Ollama loop prevention, scheduled RAG indexing freshness, and markdown link normalization (previously tracked in `server/updates.md`).
