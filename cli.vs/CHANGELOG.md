# Changelog - TealKit Coder for Visual Studio (`cli.vs`)

All notable changes to the Visual Studio 2022 & 2026 extension will be documented in this file.

## 0.1.5

### WebView2 Dispatch Reliability, Process Crash Reporting & Full Config CRUD

- **WebView2 & Connection Reliability**:
  - Dispatched `OnWebMessageReceived` via `Dispatcher.BeginInvoke` + `ThreadHelper.JoinableTaskFactory.RunAsync` to prevent WebView2 COM callback reentrancy stalls.
  - Added `LastReadyEvent` replay on `ready_request`, started `tealkit.exe` during tool window initialization, and guarded `StopInternal()` + `ReadStdoutLoopAsync` / `ReadStderrLoopAsync` with `IsCurrentProcess`.
  - Forwarded `process_closed` and recent `stderr` error details as `agent_event` messages so startup failures (such as malformed `llm.yaml`) surface clearly instead of hanging on `Connecting...` / `Restarting...`.
- **Full Settings, LLM, MCP, Web Search & Skills Parity**:
  - Added full read/write support for LLM profiles (`save_llm_profile`, `set_default_llm_profile`, `delete_llm_profile`, `fetch_provider_models`, `test_llm_api`), MCP servers (`save_mcp_server`, `toggle_mcp_server`, `delete_mcp_server`), Web Search (`save_web_search_config`), Skills (`save_skill`, `skills_data`), and Markdown response export.
  - Upgraded `VsIdeBridge.OpenFileAsync` with 3-level Visual Studio editor fallbacks, `createIfMissing` for config YAML files, and Explorer support for directories.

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
