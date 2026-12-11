# Changelog - TealKit Coder for Visual Studio (`cli.vs`)

All notable changes to the Visual Studio 2022 & 2026 extension will be documented in this file.

## 0.1.4

### Connection Reliability, Shared `~/.tealkitcoder` Configs & Visual Studio Polish

- **RPC Startup & Refresh Reliability**:
  - Fixed CLI launch arguments (`rpc --workspace ... --mode code --auto-save-session --continue`), eliminated startup `ready` race by launching `tealkit.exe` on `ready_request`, fixed `get_status` + automatic `list_models` / `list_skills` / `get_session_history` / `list_sessions` sync, and moved `restart_agent` off the UI thread with stale-exit guards.
- **Shared `~/.tealkitcoder` Configs & WebView Contract**:
  - Aligned `YamlConfigService` with `~/.tealkitcoder` (matching `tealkit` CLI and `cli.vscode`) and added `mcp.yaml`, `web_search.yaml`, and `servers.yaml` loaders.
  - Fixed `open_file` (`filePath` + folder Explorer support), `open_web_search_file`, and `"Open in Visual Studio Editor"` tooltips.
- **Root VSIX Output**:
  - `scripts/build.ps1` now outputs `cli.vs/tealkit-vs-<version>.vsix` directly in `cli.vs/` with `/t:Rebuild` to ensure manifest versions are always fresh.

## 0.1.1

### Bundled `tealkit_cli` 1.4.21 (`dart_mcp_core` 1.5.23) & Marketplace Alignment

- **Bundled `tealkit_cli` 1.4.21 (`dart_mcp_core` 1.5.23)**:
  - Immediate stream termination on completed textual tool calls (fixing Qwen2.5-Coder 14B multi-minute rambling on local `llama.cpp` servers).
- **Visual Studio Marketplace Publisher Alignment**:
  - Aligned `Publisher` / `Authors` metadata (`Tealkit`) for direct Visual Studio Marketplace publishing.

## 0.1.0

### Initial Release (Visual Studio 2022 & 2026)

- **Dockable WebView2 Tool Window**:
  - Added **TealKit Coder** Tool Window accessible via **View → Other Windows → TealKit Coder** and **Tools → TealKit Coder**, with automatic Visual Studio Dark/Light theme synchronization.
  - Reuses the shared `cli.vscode` WebView UI via `ideBridge.js` (`acquireVsCodeApi` ↔ WebView2 `window.chrome.webview` shim).
- **Native Visual Studio Integration**:
  - Automatic active Solution / Folder workspace detection.
  - Code Editor context menu **Ask TealKit about Selection**.
  - Native Visual Studio side-by-side diff preview (`IVsDifferenceService`), file opening at line number, workspace `@` file search, and file attachment picker.
- **Bundled `tealkit_cli` 1.4.20 (`dart_mcp_core` 1.5.22)**:
  - Bundles `tealkit.exe`, `sqlite3.dll`, and starter skills directly inside `TealKit.VisualStudio.vsix`.
  - Full support for EU sovereign providers (`Hetzner AI`, `Melious AI`, `Mistral AI`), local `llama.cpp` / `Ollama` / `hypura` tool calling, project-scoped sessions, and per-file Episodic Memory Archive.
