# Changelog - TealKit Coder for Visual Studio (`cli.vs`)

All notable changes to the Visual Studio 2022 & 2026 extension will be documented in this file.

## 0.1.21

- **Bundled `tealkit_cli` `1.4.34` (`dart_mcp_core: ^2.0.1`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.34` with reactive `context_length_exceeded` auto-compaction & retry recovery for Hypura, OpenAI, Anthropic, Gemini, Ollama, and `llama.cpp` servers.

## 0.1.20

- **Bundled `tealkit_cli` `1.4.33` (`dart_mcp_core: ^2.0.0`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.33` with `dart_mcp_core ^2.0.0` and major AI provider SDK upgrades (`openai_dart ^15.0.0+1`, `anthropic_sdk_dart ^12.0.0+1`, `googleai_dart ^15.0.0+1`, `ollama_dart ^6.0.0+1`).

## 0.1.19

- **Bundled `tealkit_cli` `1.4.32` (`dart_mcp_core: ^1.5.35`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.32` with `dart_mcp_core ^1.5.35`, `dartssh2 ^4.6.0`, `archive ^4.8.3`, `image ^4.15.1`, and `sqlite3 ^3.9.4`.

## 0.1.18

- **Antigravity-Style Prompt Queue & Mid-Turn Steering (Both TealKit & Claude Code Engines)**:
  - Chat composer and attachments stay active while an agent turn is running; shows **`+ Queue`** next to **`⏹ Stop`** so `Ctrl+Enter` or clicking `+ Queue` appends follow-up prompts to the queue without cancelling the active run.
  - Added a compact **Prompt Queue Tray** above the input box with per-item controls: **`→` Send Now (Steer)** to inject immediately into the working engine (`SteerPrompt` mid-turn stdin injection for Claude Code; `action: 'steer'` for TealKit CLI), **`↑` / `↓` Reorder**, **`✕` Remove**, and **`Clear`**.
  - Automatically drains the next queued prompt when a turn finishes normally while preserving remaining queued prompts if you click **Stop**.
- **Bundled `tealkit_cli` `1.4.31` (`dart_mcp_core: ^1.5.34`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.31` with mid-turn steering (`action: 'steer'`).

## 0.1.17

- **Windows Claude Code CLI Path Resolution & `.cmd` Quoting Hardening**:
  - Updated `ResolveClaudePath()` to strip outer quotes, automatically resolve `claude.exe` / `claude.cmd` / `claude.bat` when a directory path (e.g. `C:\Program Files\nodejs` or an NVM version folder) is configured, prefer native `claude.exe` when present, and auto-detect `%NVM_SYMLINK%` & `%ProgramFiles%\nodejs`.
  - Updated `BuildProcessStartInfo` to invoke `ComSpec` with `/d /s /c` quoting for `.cmd`/`.bat` scripts.
- **Interactive Missing-CLI Install Prompt & `AskUserQuestion` Safeguard**:
  - Added `FindNpmPath()` detection and a native Visual Studio warning confirmation dialog + **`⬇ Install Claude CLI`** action button on `CLAUDE_NOT_FOUND`: offers to run `npm install -g @anthropic-ai/claude-code` in PowerShell when `npm` is detected, or displays clear native/Node.js setup instructions when `npm` is absent.
  - Guarded `RespondPermission()` so Claude Code's `AskUserQuestion` tool never receives `updatedPermissions` auto-allow rules even if `always` is passed.
- **Bundled `tealkit_cli` `1.4.30` (`dart_mcp_core: ^1.5.33`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.30`.

## 0.1.16

- **Bundled `tealkit_cli` `1.4.29` (`dart_mcp_core: ^1.5.31`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.29` with deterministic tool/schema ordering for Hypura / `llama.cpp` Disk KV prefix caching, SSE keep-alive cold-prefill timeout resilience, and live `[Hypura]` prefill progress streaming.

## 0.1.15

- **Claude Code Background Task Detection, Live Status Bar & Visual Studio Notifications**:
  - Parses Claude Code `stream-json` `system` lifecycle events (`task_started`, `task_progress`, `task_notification`) and synthetic `<task-notification>` XML blocks (deduplicated by `task_id`).
  - Displays a live **Background Tasks Running** bar above the chat input even while the main chat turn is `Ready`, and updates Visual Studio's status bar (`VS.StatusBar.ShowMessageAsync`) when background agents/shells start and finish.
  - Renders a completion card (`✅ Completed` / `❌ Failed` / `⏹ Stopped`) with summary, **`▶ Continue with Results`** button, and **`📄 Open Output`** link.
  - Adds **`Auto-continue when background tasks finish while idle`** (default `true`, persisted in `vs_engine_settings.json`) with a 2.5s grace window so Claude Code automatically resumes after all background tasks complete without duplicating turns when Claude wakes up on its own.
- **Automatic Windows Git Bash Detection for Claude Code**:
  - Automatically sets `CLAUDE_CODE_GIT_BASH_PATH` from `YamlConfigService.DetectGitBashOnWindows()` when unset so Claude Code finds Git Bash reliably even under Visual Studio's modified `PATH`.

## 0.1.14

### Dual-Engine Switcher: `🦆 TealKit` ⇄ `✦ Claude Code`

- **Instant Engine Switcher in Header**:
  - Switch at any time between the bundled **🦆 TealKit CLI** engine and your locally installed **✦ Claude Code CLI** (`claude -p --input-format stream-json --output-format stream-json`) from the tool window header, while preserving each engine's session independently.
- **Dynamic Claude Model & Per-Model Reasoning Effort (`--effort`) Selector**:
  - Sends the `initialize` control handshake to discover live versioned Claude models (`value`, `displayName`, `supportsEffort`, `supportedEffortLevels`), populates the shared **Model** dropdown, and displays a per-model **Reasoning Effort** dropdown (automatically hidden for models without effort support such as Haiku).
- **Strict UI Filtering, Interactive Approvals & Structured Questions in Claude Code Mode**:
  - Automatically hides incompatible TealKit-only tabs (`LLMs`, `MCP Tools`, `Web Search`, `Skills`, `Memory`, `Server`, `.env`), the attached-skills bar, TealKit session history button, and `RAG` mode while Claude Code is active, showing only Claude-compatible settings (`Claude CLI Path`, `--permission-mode` including `default`, `auto`, `acceptEdits`, `plan`, default `--effort`, one-click **`🔑 Sign in (claude auth login)`**, and a quick button to open `~/.claude/settings.json`), persisted in `%LOCALAPPDATA%\TealKit\vs_engine_settings.json`.
  - Passes `--permission-prompt-tool stdio` to bridge `control_request` (`can_use_tool`) permission prompts directly into TealKit's interactive approval modal (`control_response` with native `permission_suggestions`), and renders Claude's structured **`AskUserQuestion`** tool as clickable radio/checkbox option cards with custom answer support.
- **Native Visual Studio Localhost IDE WebSocket + MCP Bridge (Phase 2)**:
  - Hosts a strictly localhost-only (`127.0.0.1`) authenticated WebSocket + MCP JSON-RPC 2.0 server (`~/.claude/ide/<port>.lock`, `x-claude-code-ide-authorization`, `--ide` + `CLAUDE_CODE_SSE_PORT`) when **✦ Claude Code** is active, marshaling Visual Studio APIs onto the UI thread for `openDiff` (native `IVsDifferenceService` side-by-side diff with Accept/Reject → `FILE_SAVED` / `DIFF_REJECTED`), `openFile`, `getCurrentSelection`, `getOpenEditors`, `getWorkspaceFolders`, and `saveDocument`.
- **Claude Usage Quota, Session History (`🕒`), Multi-Folder `--add-dir` & Permission Rules**:
  - Parses live `rate_limit_event` windows to display a compact header quota badge (`⚡ 5h: X% · HH:MM`) and full 5-hour / 7-day progress bars in Claude Settings.
  - Enables the **`🕒` Session History** modal in Claude Code mode to list, inspect, delete, and `--resume` workspace transcripts from `~/.claude/projects/`.
  - Adds **Additional Allowed Directories (`--add-dir`)**, an optional **"Use TealKit MCP Servers (`mcp.yaml`) in Claude Code (`--mcp-config`)"** toggle with `.env` expansion, a **Permission Rules (`Allow` / `Ask` / `Deny`)** editor backed by `.claude/settings.local.json`, and quick **`🗜 /compact`** and **`📄 CLAUDE.md`** shortcuts.

### TealKit Workspace Scoping, Scratch Dir & Windows Git Bash (`tealkit_cli` 1.4.28)

- **Allowed Workspace Folders & Outside-Workspace Policy (`allowed_folders`, `outside_workspace_access`)**:
  - Configure additional folders outside the active solution/workspace in TealKit Settings (with native Windows folder browser and per-folder **Write** toggle) plus an outside-workspace policy (`ask` / `deny` / `allow`), enforced live by `tealkit_cli` 1.4.28.
- **Temporary / Scratch Directory Outside Git (`temp_dir`)**:
  - Configurable scratch directory (default `C:\temp\tealkit`) automatically whitelisted Read & Write and injected into the system prompt so temporary scripts/logs stay out of Git.
- **Auto-Detect Git Bash on Windows & Delete Approval Toggle**:
  - Automatically defaults `agent.terminal_shell` to `git-bash` on Windows when Git Bash is detected on `PATH` (falling back to `powershell`), with shell presets and a dedicated `permissions.auto_approve_delete` checkbox.
- **Granular Permission Rules, Lifecycle Hooks, `ask_user_question` & Per-Turn Rewind**:
  - Adds **Granular Permission Rules (`Allow` / `Ask` / `Deny`)** and **Lifecycle Hooks (`PreToolUse` / `PostToolUse`)** editors in TealKit Settings, built-in `ask_user_question` interactive cards for TealKit's own engine, merged `AGENTS.md` / `CLAUDE.md` auto-loading, and one-click **`↩ Rewind`** buttons on user turns to roll back both edited files and conversation history.

## 0.1.13

### Remove Legacy Duplicate-Signature Tool Strip (`tealkit_cli` 1.4.27, `dart_mcp_core` 1.5.29)

- **Bundled `tealkit_cli` 1.4.27 (`dart_mcp_core` 1.5.29)**:
  - Removes the legacy single-repeat `hasDuplicateSignature` short-circuit that stripped tools after normal file re-reads (`fs_read_file`) or repeated `git status` / test commands, relying on `ToolLoopGuard` for true consecutive infinite loops.

## 0.1.12

### Refined Human-in-the-Loop Policy & Separate `delete` Risk (`tealkit_cli` 1.4.26, `dart_mcp_core` 1.5.28)

- **Bundled `tealkit_cli` 1.4.26 (`dart_mcp_core` 1.5.28)**:
  - Separates destructive file deletion (`ToolRiskLevel.delete`) from normal file writes/edits (`ToolRiskLevel.write`) with dedicated `auto_approve_delete` (default `false`) in CLI & RPC permission handling, backed by `dart_mcp_core`'s `ToolPermissionPolicy` and workspace-scoped `PermissionMode`.

## 0.1.11

### Reasoning Exhaustion Recovery & `enable_thinking: false` (`tealkit_cli` 1.4.25, `dart_mcp_core` 1.5.27)

- **Bundled `tealkit_cli` 1.4.25 (`dart_mcp_core` 1.5.27)**:
  - Detects `finish_reason: "length"` / `"max_tokens"` when reasoning models (e.g. GLM-5.3) exhaust output tokens during internal reasoning, stops redundant double-calls during streaming, logs an actionable truncation warning, and performs one automatic nudge retry before surfacing a clear truncation message.
  - Sends `chat_template_kwargs: {"enable_thinking": false}` on OpenAI-compatible providers when `reasoning_effort` is set to `none`.

## 0.1.10

### Anthropic Session Sanitization & `[tool call]` Fallback (`tealkit_cli` 1.4.24, `dart_mcp_core` 1.5.26)

- **Bundled `tealkit_cli` 1.4.24 (`dart_mcp_core` 1.5.26)**:
  - Fixes Anthropic HTTP 400 (`unexpected tool_use_id`) errors when resuming or switching models mid-session.
  - Automatically recognizes and executes `[tool call] <name>({...})` textual tool calls (with early stream termination on `})`) and uses neutral prose in `ContextCompressor` / `RetrieveMemoryTool` to stop imitation drift on long sessions and local `llama.cpp` models.

## 0.1.9

### New `.env` Variables Editor Tab & MCP `Test / Show Tools` Handshake

- **🔑 `.env` Tab**:
  - Added a dedicated **🔑 `.env`** tab next to **Settings** for viewing, editing, reloading, and saving `~/.tealkitcoder/.env` directly inside Visual Studio 2022 & 2026 so `${...}` API key placeholders can be updated without leaving the IDE.
- **Implemented `test_mcp_server` in `WebViewMessageRouter`**:
  - Spawns the configured stdio MCP server, performs the MCP JSON-RPC `initialize` → `notifications/initialized` → `tools/list` handshake with a 20s timeout, and returns discovered tool names/descriptions (`test_mcp_server_result`) so **Test / Show Tools** works in Visual Studio 2022 & 2026 just like VS Code.

## 0.1.8

### Fix `${ENV_VAR}` & `.env` API Key Resolution in Load Models / Test API

- **Resolved `HTTP 401` on `Load Models` & `Test API`**:
  - Added `ResolveApiKey` in `WebViewMessageRouter` to expand `${VAR_NAME}` placeholders and load fallback provider keys from `~/.tealkitcoder/.env`, `<workspace>/.tealkit/.env`, `<workspace>/.env`, and OS environment variables before calling provider `/models` endpoints.

## 0.1.7

### Synchronized Release (`tealkit_cli` 1.4.23)

- **Bundled `tealkit_cli` 1.4.23**:
  - Rebuilt and synchronized with TealKit `v3.0.7` (`flutter_ui_mcp_core: ^1.5.30`, `dart_mcp_core: ^1.5.24`).

## 0.1.6

### Provider Default Base URLs, Provider-Switch Reset & `tealkit_cli` 1.4.22 (`dart_mcp_core` 1.5.24)

- **LLM Profile Editor — Default URL by Provider & Clean Reset on Switch**:
  - Auto-fills canonical Base Endpoint URLs when switching providers (`OpenAI`, `Anthropic Claude`, `Google Gemini`, `Hetzner AI`, `Melious AI`, `Mistral AI`, `DeepSeek`, `Groq`) and clears Base URL, Model ID, and fetched model list for `Ollama` / `OpenAI-compatible` / `Custom`.
  - Updated `FetchProviderModelsAsync` in `WebViewMessageRouter` with native Google Gemini (`x-goog-api-key`, `models/` stripping) and Anthropic Claude (`x-api-key`, `anthropic-version: 2023-06-01`, `/v1` normalization) support.
- **Bundled `tealkit_cli` 1.4.22 (`dart_mcp_core` 1.5.24)**:
  - Non-blocking isolate-backed `fs_grep` & `fs_find`, Anthropic/OpenAI/Gemini provider fixes, multimodal `ChatMessage.parts` forwarding, and `openai_dart` `^14.0.0`.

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
