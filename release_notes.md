# Release Notes

This file tracks release changes by version.

## v3.0.14+231 - Reactive `context_length_exceeded` Auto-Compaction & Retry Recovery (`dart_mcp_core: ^2.0.1`, `flutter_ui_mcp*: ^2.0.1`)

### Highlights & Fixes
- **Reactive `context_length_exceeded` Recovery (Hypura, OpenAI, Anthropic, Gemini, Ollama & `llama.cpp`)**:
  - Upgraded the full Flutter MCP Suite to **`2.0.1`** (`dart_mcp_core ^2.0.1`, `flutter_ui_mcp_core ^2.0.1`, `flutter_ui_mcp ^2.0.1`, `flutter_ui_mcp_embedded ^2.0.1`).
  - Added typed `ContextLengthExceededException` classification across all providers and eliminated redundant non-streaming fallback retries when a streaming request fails with HTTP 400 `context_length_exceeded`.
  - Both `McpAgentEngine` (CLI / IDE extensions) and `PlaygroundController` (Desktop / Mobile Assistant & Coding Mode) now automatically catch context-overflow errors (up to 2 recovery passes per turn), truncate oversized historical tool outputs, summarize or deterministically drop oldest turn groups while preserving the system prompt, latest user prompt, and valid `assistant(tool_calls)` ↔ `tool` pair boundaries, and retry seamlessly — even when Episodic Memory is disabled.
  - Surfaces clear, actionable guidance when a single prompt/attachment alone exceeds the server's context window.
- **Synchronized Suite Builds**:
  - Shipped **`tealkit_cli` `1.4.34`**, **`tealkit-vscode` `0.1.41`**, **`TealKit.VisualStudio` `0.1.21`**, **`tealkit_server` `1.0.236`**, Windows Store MSIX `3.0.14+231`, and Full + Light Windows sideload bundles (`3.0.231.0`).

---

## v3.0.13+230 - Concurrent Tool Approval Queue (Parallel Claude Code Fix) & Major MCP Suite `2.0.0` / AI SDK Upgrades (`dart_mcp_core: ^2.0.0`, `flutter_ui_mcp*: ^2.0.0`)

### Highlights & Fixes
- **Concurrent Tool Approval Queue — Fixes Parallel Claude Code Tool Hang (`flutter_ui_mcp_core: ^2.0.0`, `flutter_ui_mcp: ^2.0.0`)**:
  - Replaced `PlaygroundController`'s single `_pendingToolApproval` slot with a FIFO `_pendingToolApprovals` queue so parallel Claude Code `can_use_tool` requests (such as simultaneous `WebSearch` or `WebFetch` calls in a single turn) no longer overwrite each other and hang waiting for an orphaned `control_response`.
  - Renders all active `PendingToolApprovalCard`s simultaneously with queue badges (`1 of N pending`), per-card `approvalId` resolution, same-tool **Always Allow** sibling auto-approval, and full queue cleanup on **Stop** or process close.
- **Major AI Provider SDK & `llamadart` Upgrades Across App, CLI & Server**:
  - Upgraded the full Flutter MCP Suite to **`2.0.0`** (`dart_mcp_core ^2.0.0`, `flutter_ui_mcp_core ^2.0.0`, `flutter_ui_mcp ^2.0.0`, `flutter_ui_mcp_embedded ^2.0.0`).
  - Upgraded all direct AI provider SDKs: **`openai_dart ^15.0.0+1`** (with `tc.custom == null` tool-call guards across `llm_service.dart` and `server_llm_runner.dart`), **`anthropic_sdk_dart ^12.0.0+1`**, **`googleai_dart ^15.0.0+1`**, **`ollama_dart ^6.0.0+1`**, and **`llamadart ^0.39.0`** (native `llama.cpp v1.2.0-7`, `LlamaGpuDeviceLostException`, faster lazy tool calling).
- **Synchronized Suite Builds**:
  - Shipped **`tealkit_cli` `1.4.33`**, **`tealkit-vscode` `0.1.40`**, **`TealKit.VisualStudio` `0.1.20`**, **`tealkit_server` `1.0.235`**, and Windows MSIX `3.0.13+230`.

---

## v3.0.12+228 - Git-Aware Rewind Checkpoints for Claude Code, Live Queue Button Fix, SSH/SFTP Reliability & Tool Card UX (`dart_mcp_core: ^1.5.35`, `flutter_ui_mcp*: ^1.5.41`)

### Highlights & Fixes
- **Git-Aware Turn Checkpoints for Claude Code & Shell Edits (`FlutterCheckpointManager`)**:
  - Upgraded per-turn Rewind snapshotting to capture Git working-tree diffs (`git status --porcelain=v1 -z -uall` + `HEAD` + in-turn commits), so edits, creations, and deletions made outside Dart tools — including **Claude Code (`Edit`/`Write`/`Bash`)** and **`terminal_exec`** — are accurately snapshotted and restored on Rewind (previously showing `0 file(s) snapshotted` for Claude Code turns).
- **Live Queue `>` Button While Typing During Generation (`flutter_ui_mcp: ^1.5.41`)**:
  - Upgraded to `dart_mcp_core: ^1.5.35`, `flutter_ui_mcp_core: ^1.5.41`, `flutter_ui_mcp: ^1.5.41`, and `flutter_ui_mcp_embedded: ^1.5.44`, wrapping `McpPlayground._buildInputBar`'s trailing actions in `ValueListenableBuilder<TextEditingValue>` so typing a follow-up prompt while generating immediately enables the Queue `>` button on every keystroke.
- **SSH / SFTP Initialization, Live Reload, Prompt Execution Test & Assistant Tool Card Fixes**:
  - Fixed `SshMcpServer` not initializing when registered via `TealKitToolsBuilder` (`Bad state: SSH host is not configured`), added live global SSH credential syncing in both local `SshMcpServer` and `ServerSshMcp`, and synced `DataSourcesSettingsService` immediately after saving in Server Mode.
  - Added explicit `ssh` capability hints (`run_script`, `list_scripts`, `execute_command`, etc.) to `ActiveTaskProvider`, allowed `/api/v1/mcp/servers/ssh/start` to re-initialize with fresh params, and added local fallback if remote MCP proxy fails.
  - Restored inline **SSH / SFTP Server Configuration** (Host, Port, Username, Password, Private Key PEM picker, **Test SSH Connection**, and **Save**) inside Assistant Tool Selection, and decoupled card header / **`9 tools`** tap (expand/collapse) from the enable/disable switch on both mobile and desktop.
- **Dependency & Synchronized Suite Builds**:
  - Upgraded safe & aligned dependencies across App, CLI, and Server (`archive ^4.8.3`, `dartssh2 ^4.6.0`, `enough_mail ^3.0.6`, `mailer ^7.4.0`, `openai_dart ^14.0.0`, `file_picker ^13.6.3`, `flutter_local_notifications ^23.2.0`, `flutter_markdown_plus ^2.0.2`, `pdf ^3.14.0`, `talker_flutter ^5.4.4`, `sqlite3 ^3.9.4` in CLI, `image ^4.15.1`).
  - Shipped **`tealkit_cli` `1.4.32`**, **`tealkit-vscode` `0.1.39`**, **`TealKit.VisualStudio` `0.1.19`**, **`tealkit_server` `1.0.234`**, and Windows MSIX `3.0.12+228`.

---

## v3.0.11+226 - Antigravity-Style Prompt Queue, Mid-Turn Steering, Compact Intermediate Cards & Claude Code Background-Task Auto-Continue (`dart_mcp_core: ^1.5.34`, `flutter_ui_mcp*: ^1.5.40`)

### Highlights & New Features
- **Antigravity-Style Prompt Queue & Mid-Turn Steering (App, CLI, VS Code & Visual Studio)**:
  - Keep composing follow-up prompts (with attachments) while the agent is actively running (`isGenerating == true`) — submitting queues items into a compact **Prompt Queue Tray** above the input box instead of blocking or cancelling the active turn.
  - Per-item controls let you **`→` Send Immediately (Steer)** straight into the running TealKit (`McpAgentEngine.injectUserMessage` / `action: 'steer'`) or Claude Code (`stream-json` mid-turn stdin injection) loop, **`↑` / `↓` Reorder**, **`✕` Remove**, or **`Clear`**.
  - Automatically drains the next queued prompt on normal turn completion while keeping queued items intact if you click **Stop**.
- **Clean Intermediate Step Cards & Claude Code Narration Fix (`flutter_ui_mcp_core: ^1.5.40`)**:
  - Fixed Claude Code multi-tool turns concatenating and re-displaying prior narrations below every tool approval/execution: each intermediate narration is now flushed above its tool call as a compact **2–3 line card** (`isIntermediate: true`) with inline expand/collapse and the existing fullscreen magnifier (`Icons.zoom_in`), keeping only the final answer full-size.
- **Claude Code Background Task Auto-Continue in Desktop App (`dart_mcp_core: ^1.5.34`, `flutter_ui_mcp_core: ^1.5.40`)**:
  - Added `task_started`, `task_progress`, `task_notification`, and `<task-notification>` XML tracking plus 2.5s idle auto-continue in `ClaudeCodeService` so Desktop Coder Mode automatically resumes when Claude Code background builds/tests complete instead of stalling at Idle.
- **Synchronized Suite Builds**:
  - Upgraded `flutter_ui_mcp_embedded: ^1.5.43` and shipped **`tealkit_cli` `1.4.31`**, **`tealkit-vscode` `0.1.38`**, **`TealKit.VisualStudio` `0.1.18`**, and Windows MSIX `3.0.11+226`.

---

## v3.0.11+225 - Claude Code Interactive `AskUserQuestion`, Windows `.cmd` Space-Quoting & Missing-CLI Install Prompt (`dart_mcp_core: ^1.5.33`, `flutter_ui_mcp*: ^1.5.39`)

### Highlights & Fixes
- **Interactive Claude Code `AskUserQuestion` Support (`dart_mcp_core: ^1.5.33`, `flutter_ui_mcp_core: ^1.5.39`, `flutter_ui_mcp: ^1.5.39`)**:
  - Wired `PlaygroundController.onAskUserQuestion` to TealKit's modal question dialog in `PlaygroundScreen` (alongside the built-in inline `_AskUserQuestionCard` fallback), returning user selections in `updatedInput.answers` and guarding `AskUserQuestion` against `updatedPermissions` auto-allow rules across the Flutter app, VS Code, and Visual Studio extensions.
- **Windows Claude Code CLI Path Resolution & `.cmd` Quoting Fixes**:
  - Fixed launching Windows `.cmd`/`.bat` shims in paths containing spaces (such as `C:\Program Files\nodejs\claude.cmd`) across `dart_mcp_core`, `cli.vscode`, and `cli.vs`, eliminating `"C:\Program" is not recognized` errors.
  - Automatically resolves `claude.exe` / `claude.cmd` / `claude.bat` when a folder path (e.g. `C:\Program Files\nodejs` or an NVM version folder) is entered as the CLI path, strips surrounding quotes, and checks `%NVM_SYMLINK%` & `%ProgramFiles%\nodejs`.
- **Missing Claude Code CLI Install Prompt (`CLAUDE_NOT_FOUND`)**:
  - Detects `npm` automatically and displays a warning confirmation popup offering one-click `npm install -g @anthropic-ai/claude-code` (or clear native installer / Node.js setup instructions when `npm` is missing) in TealKit Desktop (`showClaudeCliInstallDialog`), VS Code, and Visual Studio.
- **Synchronized Suite Builds**:
  - Upgraded `flutter_ui_mcp_embedded: ^1.5.42` (`llamadart: ^0.35.0`) and shipped **`tealkit_cli` `1.4.30`**, **`tealkit-vscode` `0.1.37`**, **`TealKit.VisualStudio` `0.1.17`**, and Windows MSIX `3.0.11+225`.

---

## v3.0.11+223 - Local Claude Code CLI Provider, Deterministic Disk KV Prefix Caching, Live Hypura Prefill Status & Mobile Server Mode Git Diff Tab (`dart_mcp_core: ^1.5.31`, `flutter_ui_mcp*: ^1.5.37`)

### Highlights & New Features
- **Local Claude Code CLI Provider & Inspector (`dart_mcp_core: ^1.5.31`, `flutter_ui_mcp_core: ^1.5.37`)**:
  - Added **`Claude Code (Local CLI)`** (`LlmProvider.claudeCode`, desktop-only — hidden on Web, Android, and iOS) to TealKit's **Settings → LLM Profiles**, **Assistant Settings**, and **Agent LLM Selector**.
  - Embeds the dedicated `ClaudeCodeConfigPanel` (hiding incompatible API/hyperparameter fields) with CLI auto-detection, live `initialize` model & reasoning effort (`--effort`) discovery, `--permission-mode`, `--add-dir`, optional `--mcp-config` forwarding, and `.claude/settings.local.json` permission rules editor.
  - Both normal Assistant and Coding Mode use `AgentInspector`, which automatically switches to **Claude Usage Limits (Pro / Max)** (5-hour & 7-day quota bars + compact session telemetry) whenever Claude Code is active.
- **Deterministic Disk KV Prefix Caching & Live Hypura Prefill Progress (`dart_mcp_core: ^1.5.31`, `flutter_ui_mcp_core: ^1.5.37`)**:
  - Deterministically sorts MCP tool definitions, nested JSON Schema keys, and skills, and moves volatile per-turn context onto the trailing `user` message so local Hypura / `llama.cpp` Disk KV prefix caches hit reliably across restarts and days.
  - Streams `[Hypura] Prefill: ...` and prefix-cache restoration progress into chat typing indicators and `AgentInspector`, and resets stream inactivity timeouts on SSE keep-alive / prefill ticks during long cold prefills.
- **Git Diff Tab in Server Mode (Assistant Mobile View & Desktop Server Mode) & Overflow Fix**:
  - Extended `GitService` to execute `git` status, diffs, staging/unstaging, and remote file reads/deletes over TealKit Server's sandboxed coding endpoints (`executeServerCodingTool`) when connected in Server Mode.
  - Added a live **`Chat` | `Git (<branch>)`** tab bar right inside Assistant Mobile View (with changed-file badge), enabled the right-side Git Diff panel for Desktop Server Mode, and wrapped `GitDiffViewer` / `GitDiffPanel` empty & binary-file notices in `SingleChildScrollView` to prevent `RenderFlex` overflows in tight layouts.
- **Synchronized Suite Builds**:
  - Shipped **`tealkit_cli` `1.4.29`**, **`tealkit-vscode` `0.1.36`**, **`TealKit.VisualStudio` `0.1.16`**, and Windows MSIX `3.0.11+223`.

---

## v3.0.10+221 - Workspace Scoping, Scratch Dir, Windows Git Bash, Granular Rules, Hooks, `ask_user_question`, Rewind Checkpoints & Dual-Engine IDE Extensions

### Highlights & New Features
- **Allowed Workspace Folders, Scratch Directory & Windows Git Bash Auto-Detect (App, CLI, VS Code & Visual Studio)**:
  - Configure additional whitelisted folders beyond the active workspace with per-folder **Read-Only** / **Write** permissions and an **Outside-Workspace Policy** (`ask` / `deny` / `allow`).
  - Added a dedicated **Temporary / Scratch Directory** (`temp_dir`, default `C:\temp\tealkit` on Windows / `/tmp/tealkit` on macOS & Linux) automatically whitelisted Read & Write and injected into system prompts so temporary scripts and logs keep Git clean.
  - Automatically detects **Git Bash** on Windows (`git-bash.exe` / `Git\bin\bash.exe` on `PATH` or standard install locations, skipping WSL `System32\bash.exe`) and defaults `terminal_shell` to `git-bash` when available (falling back to `powershell`).
- **Granular Permission Rules (`Allow` / `Ask` / `Deny`) & Lifecycle Hooks (`PreToolUse` / `PostToolUse`)**:
  - Per-command and per-path permission matchers (`deny > ask > allow`, e.g. `terminal_exec(git status:*)`, `terminal_exec(rm -rf:*)`, `fs_write_file(*.g.dart)`).
  - Shell lifecycle hooks with `TEALKIT_TOOL_NAME`, `TEALKIT_TOOL_PATH`, and `TEALKIT_TOOL_COMMAND` environment variables (exit code `2` on `PreToolUse` blocks execution).
- **Structured `ask_user_question` Tool, Auto-Loaded `AGENTS.md`/`CLAUDE.md` & Per-Turn Rewind Checkpoints**:
  - Built-in `ask_user_question` tool renders interactive radio/checkbox option dialogs in TealKit App Coding Mode and both IDE extensions.
  - Automatically merges project instructions from `tealkit_agent.md`, `AGENTS.md`, `CLAUDE.md`, `.tealkit/AGENTS.md`, and `.claude/CLAUDE.md`.
  - Lightweight `.tealkit/checkpoints/` snapshots let you **Rewind** both modified/created files and conversation history back to any earlier turn in one click.
- **Dual-Engine Switcher (`🦆 TealKit` ⇄ `✦ Claude Code`) in `tealkit-vscode` `0.1.34` & `TealKit.VisualStudio` `0.1.14`**:
  - Instant engine switching with live Claude model/effort discovery, Phase 2 localhost WebSocket IDE bridge (`openDiff`, selection, open editors), live 5h/7d quota tracking, Claude session history (`--resume`), multi-root `--add-dir`, `.claude/settings.local.json` rules editor, and optional **`mcp.yaml` → `--mcp-config`** forwarding into Claude Code.
- **Synchronized Suite Builds**:
  - Shipped **`tealkit_cli` `1.4.28`**, **`tealkit-vscode` `0.1.34`**, **`TealKit.VisualStudio` `0.1.14`**, and Windows MSIX `3.0.10+221`.

---

## v3.0.9+217 - Remove Legacy Duplicate-Signature Tool Strip, Deduplicated PDF Chips & HITL Permission Mode UI (`dart_mcp_core: ^1.5.29`, `flutter_ui_mcp*: ^1.5.35`)

### Highlights & Fixes
- **Remove Legacy `hasDuplicateSignature` Force-No-Tools Short-Circuit (`dart_mcp_core: ^1.5.29`, `flutter_ui_mcp_core: ^1.5.35`)**:
  - Removed the legacy single-repeat `executedSignatures` / `_executedToolCallSignatures` check in `McpAgentEngine` and `PlaygroundController` that stripped all tools (`mcpTools = []`) after normal file re-reads (`fs_read_file`) or repeated commands — eliminating both false *"tool budget exhausted"* stops and literal `[tool call] ...` text outputs. True infinite loops continue to be blocked cleanly by `ToolLoopGuard`.
- **Clean PDF / DOCX Attachment Chips (`flutter_ui_mcp_core: ^1.5.35`)**:
  - Deduplicated extracted `DocumentPart` entries against original `MessageAttachment` chips in `ChatBubble._buildParts` and fixed text-only `DocumentPart` size display so attached PDFs render a single chip with their real file size instead of a duplicate `0 KB` chip.
- **Refined Human-in-the-Loop UI in TealKit App (`CodingSettingsCard` & `PlaygroundScreen`)**:
  - Wired **Permission Mode** (`Ask` / `Accept Edits` / `Full Auto` / `Custom`) and a dedicated **Auto-Approve Delete Tools** (`fs_delete`, `fs_delete_file`) switch into `CodingSettingsService` & `CodingSettingsCard`, plus a one-click **Permission Mode** pill right in the Coding Mode toolbar.
- **Synchronized Suite Builds**:
  - Shipped **`tealkit_cli` `1.4.27`**, **`tealkit-vscode` `0.1.33`**, **`TealKit.VisualStudio` `0.1.13`**, and Windows MSIX `3.0.9+217` (`flutter_ui_mcp_core: ^1.5.35`, `flutter_ui_mcp: ^1.5.35`, `flutter_ui_mcp_embedded: ^1.5.38`).

---

## v3.0.9 - Refined Human-in-the-Loop (`Accept Edits in Workspace` & `delete` Risk) & Native Linux Server (`dart_mcp_core: ^1.5.28`, `flutter_ui_mcp*: ^1.5.34`)

### Highlights & Fixes
- **Refined Human-in-the-Loop Policy (`dart_mcp_core: ^1.5.28`, `flutter_ui_mcp_core: ^1.5.34`)**:
  - Split destructive file deletions (`fs_delete`, `*delete*`, `*remove*`) into a dedicated `ToolRiskLevel.delete` category (default `auto_approve_delete: false`) separate from routine file creation/updates (`ToolRiskLevel.write`).
  - Added workspace-scoped `PermissionMode` (`ask`, `acceptEdits`, `fullAuto`, `custom`) and `ToolPermissionPolicy` with canonicalized `allowedProjectRoots` path validation, plus a one-click **"Accept Edits in Workspace"** action and `DELETE` badge in the approval card (`PendingToolApprovalCard`).
- **Native Linux `systemd` Server Deployment (`tealkit_server` `1.0.233`)**:
  - Added `scripts/migrate-server-to-systemd.sh` and `scripts/deploy-server-systemd.ps1` to run `tealkit_server` natively on Ubuntu via `systemd` with preserved `/data` & `/tealkit/files` paths, SQLite DB, Nginx HTTPS proxy, atomic rollbacks, and direct host toolchain access (`git`, `dart`, `flutter`, `node`/`npm`, `python3`, `uv`/`uvx`) for remote mobile Coding Mode.
- **Synchronized Suite Builds**:
  - Shipped **`tealkit_cli` `1.4.26`**, **`tealkit-vscode` `0.1.32`**, **`TealKit.VisualStudio` `0.1.12`**, and Windows MSIX `3.0.9+216` (`flutter_ui_mcp_core: ^1.5.34`, `flutter_ui_mcp: ^1.5.34`, `flutter_ui_mcp_embedded: ^1.5.37`).

---

## v3.0.8+215 - Reasoning Exhaustion Recovery & OpenAI-Compatible `enable_thinking: false` (`dart_mcp_core: ^1.5.27`, `flutter_ui_mcp*: ^1.5.33`)

### Highlights & Fixes
- **Length Truncation & Reasoning Exhaustion Handling (`dart_mcp_core: ^1.5.27`)**:
  - Added normalized `finishReason` and `hadReasoning` metadata to `LLMResponse` across OpenAI/OpenAI-compatible, Anthropic, Gemini, and Ollama adapters.
  - Prevented redundant non-streaming fallback calls in `LLMService._streamOpenAIWithClient` when a stream completes cleanly with `finish_reason: "length"` or `"max_tokens"` after reasoning-only output (avoiding 2× token burn and latency on models like GLM-5.3).
  - Updated `McpAgentEngine` to emit an actionable truncation warning, perform one automatic transient nudge retry per step, and surface a clear truncation message instead of silently exiting with `"Completed tool executions."`.
- **OpenAI-Compatible `enable_thinking: false` Control**:
  - Injected `chat_template_kwargs: {"enable_thinking": false}` on OpenAI-compatible requests when `reasoning_effort` is explicitly set to `none`.
- **Synchronized Suite Builds**:
  - Shipped **`tealkit_cli` `1.4.25`**, **`tealkit-vscode` `0.1.31`**, **`TealKit.VisualStudio` `0.1.11`**, and Windows MSIX `3.0.8+215` (`flutter_ui_mcp_core: ^1.5.33`, `flutter_ui_mcp: ^1.5.33`, `flutter_ui_mcp_embedded: ^1.5.36`).

---

## v3.0.8 - Anthropic Tool-Turn Sanitization, `[tool call]` Fallback & Anti-Imitation Drift (`dart_mcp_core: ^1.5.26`, `flutter_ui_mcp*: ^1.5.32`)

### Highlights & Fixes
- **Anthropic `tool_use` / `tool_result` Turn Sanitization (`dart_mcp_core: ^1.5.26`)**:
  - Tracks `tool_use` IDs strictly from the immediately preceding `assistant` turn in `_buildAnthropicMessages`, converts orphan `ChatRole.tool` entries to plain text, ensures conversations always begin with `user`, and injects synthetic `tool_result` blocks for interrupted `tool_use` turns — eliminating HTTP 400 errors when resuming or switching models mid-session with Claude.
- **Bracketed `[tool call] <name>({...})` Recognition & Imitation Drift Prevention**:
  - Added balanced-brace parsing for `[tool call] <name>({...})` textual tool calls in `LLMService.extractTextualToolCalls` with early stream termination on `})` in `_streamOpenAIWithClient`.
  - Updated `ContextCompressor` and `RetrieveMemoryTool` to format past tool invocations as neutral prose (`Executed tool <name>`) so both large models after long compression and smaller local `llama.cpp` models (Qwen2.5/3, Gemma) no longer imitate bracketed tool-call text.
- **IDE Extensions & Ecosystem**:
  - Shipped **🔑 `.env` Variables Editor Tab** in both **VS Code (`0.1.30`)** and **Visual Studio 2022/2026 (`0.1.10`)**, plus Visual Studio MCP **Test / Show Tools** handshake and `${ENV_VAR}` / `.env` API key resolution.
  - Shipped **`tealkit_cli` `1.4.24`**, **`tealkit-vscode` `0.1.30`**, **`TealKit.VisualStudio` `0.1.10`**, and Windows MSIX `3.0.8+213` (`flutter_ui_mcp_core: ^1.5.32`, `flutter_ui_mcp: ^1.5.32`, `flutter_ui_mcp_embedded: ^1.5.35`).

---

## v3.0.7 - Direct PDF & DOCX Chat Attachment Extraction (`flutter_ui_mcp*: ^1.5.30`) & Coding Mode RAG Tool Isolation

### Highlights & Fixes
- **Direct PDF & DOCX Attachment Reading (`flutter_ui_mcp_core: ^1.5.30`, `flutter_ui_mcp: ^1.5.30`, `flutter_ui_mcp_embedded: ^1.5.33`)**:
  - Wired TealKit's `pdfrx` PDFium and `.docx` XML text extractors into `PlaygroundController.attachmentTextExtractor` (`PlaygroundScreen`), so attaching a `.pdf` or `.docx` file directly in Assistant or Coding Mode extracts its full text and forwards it cleanly to **every** LLM provider (including local / OpenAI-compatible and text-only models) instead of silently dropping binary attachments.
  - Restricted `ModelPricingService` host `/models` pricing queries to `LlmProvider.openaiCompatible` to prevent spurious browser CORS errors on official API providers.
- **Coding Mode RAG Tool Isolation (`PlaygroundScreen`)**:
  - Explicitly disabled `_kRagToolNames` (`list_documents`, `search_documents`, `get_document_content`, etc.) in `/code`, `/plan`, and `/ask` sub-modes so Coding Mode stays focused on the active workspace and no longer leaks global Document Root searches.
- **Documentation & Releases**:
  - Modernized `USAGE_EXAMPLES.md` with EU AI Act (Regulation (EU) 2024/1689) & GDPR-ready providers (`Hetzner AI`, `Melious AI`, `Mistral AI`), international & local Ollama/Hypura tiers, and Autonomous Coding Agent workflows across Desktop, CLI, VS Code, and Visual Studio 2022/2026.
  - Shipped **`tealkit_cli` `1.4.23`**, **`tealkit-vscode` `0.1.27`**, **`TealKit.VisualStudio` `0.1.7`**, and Windows MSIX `3.0.7`.

---

## v3.0.6 - Core Suite Upgrade (`dart_mcp_core: ^1.5.24`, `flutter_ui_mcp*: ^1.5.29 / ^1.5.32`), Provider Default URLs & Reset UX, and `llamadart ^0.28.0`

### Highlights & New Releases
- **LLM Settings UX Across Desktop/Mobile App, VS Code (`0.1.26`) & Visual Studio (`0.1.6`)**:
  - Enabled editable **Base Endpoint URL** for all API providers (including **OpenAI**, **Anthropic Claude**, and **Google Gemini**) with canonical default URLs (`https://api.openai.com/v1`, `https://api.anthropic.com`, `https://generativelanguage.googleapis.com/v1beta`, `https://api.mistral.ai/v1`, `https://inference.hetzner.com/v1`, `https://api.melious.ai/v1`).
  - Switching providers now cleanly resets the Base URL to the provider's canonical default (empty for `Ollama` / `OpenAI-compatible`) and clears the **Model** field and fetched model cache; updated 2026 model presets (`gpt-5.2`, `claude-opus-4-7`, `claude-sonnet-4-6`, `gemini-3.8-*`, etc.) and added native Gemini (`x-goog-api-key`) & Anthropic (`x-api-key` + `anthropic-version: 2023-06-01`) model fetching & connection testing.
- **Core Package Upgrades (`dart_mcp_core: ^1.5.24`, `flutter_ui_mcp_core: ^1.5.29`, `flutter_ui_mcp: ^1.5.29`, `flutter_ui_mcp_embedded: ^1.5.32`)**:
  - **Non-blocking isolate-backed `fs_grep` & `fs_find`** with pre-descent directory pruning, expanded ignore/binary lists, and time/size budgets so workspace search never blocks the UI.
  - **Anthropic, OpenAI & Gemini provider fixes**: Claude 4.7+/5.x+ sampling omission + HTTP 400 retry fallback, OpenAI reasoning models (`o1`/`o3`/`o4`/`gpt-5`) with `max_completion_tokens`, Gemini `x-goog-api-key` + `thinkingBudget`/`thinkingLevel` + `thoughtSignature` echo + transient `503`/`429` retry.
  - **Multimodal `ChatMessage.parts` forwarding & previews**: magic-byte MIME sniffing, `ImagePart.resolvedBytes` thumbnails in chat bubbles and pending attachment cards, and low-GPU `SteppedThinkingSpinner` in evaluation benchmarks.
  - Upgraded **`openai_dart`** to `^14.0.0` and **`llamadart`** to `^0.28.0`.
- **New Extension & CLI Releases**:
  - Shipped **`tealkit_cli` `1.4.22`**, **`tealkit-vscode` `0.1.26`**, **`TealKit.VisualStudio` `0.1.6`**, and Windows MSIX `3.0.6`.

---

## v3.0.5 - TealKit Coder for Visual Studio 2022/2026 (`cli.vs`), Local `llama.cpp` Tool-Calling Fixes (`dart_mcp_core: ^1.5.23`) & Dependency Upgrades

### Highlights & New Releases
- **New: TealKit Coder for Visual Studio 2022 & 2026 (`cli.vs` `v0.1.1`)**:
  - Launched a native Visual Studio 2022 (v17) & Visual Studio 2026 (v18) VSIX extension hosting the shared WebView2 coding agent UI (**View → Other Windows → TealKit Coder**, **Tools → TealKit Coder**, and editor right-click **Ask TealKit about Selection**).
  - Bundles `tealkit.exe` (`1.4.21`), `sqlite3.dll`, and starter skills directly inside `TealKit.VisualStudio.vsix`, with automatic Solution folder detection, Visual Studio Dark/Light theme sync, and native side-by-side diff previews (`IVsDifferenceService`).
- **Local `llama.cpp` Tool-Calling Reliability (`dart_mcp_core: ^1.5.23`, `flutter_ui_mcp*: ^1.5.28 / ^1.5.31`)**:
  - Fixed streaming `delta.tool_calls` accumulation when `llama.cpp` sends empty `id`/`name` on subsequent chunks (resolving Qwen3-Coder / Gemma4 `"The model returned an empty response."`), added SSE line buffering across TCP chunks, `"type": null` sanitization, and double-encoded `arguments` JSON decoding.
  - Added strict tool-name-validated textual tool-call fallback (Qwen2.5-Coder fenced JSON, `<tool_call>` XML/JSON, Gemma4 syntax) with **early mid-stream termination** (`1.5.23`) so Qwen2.5-Coder executes tool calls immediately without rambling into later steps.
- **Core Dependency Modernization & Releases**:
  - Upgraded 60 Flutter app dependencies (`http 1.7.0`, `file_picker 13.6.1`, `dartssh2 4.3.0`, `mailer 7.3.1`, `geolocator 14.2.0`, `permission_handler 13.1.1`, `material_ui 1.13.0`, `flutter_markdown_plus 1.1.0`, `flutter_widget_from_html 0.18.0`, `talker_flutter 5.3.0`, `uuid 4.7.0`, `provider 6.1.6`, `fl_chart 1.3.2`, etc.) and 14 CLI dependencies (`sqlite3 3.9.3`, `http 1.7.0`, `dartssh2 4.3.0`, `archive 4.7.1`).
  - Shipped **`tealkit_cli` `1.4.21`**, **`tealkit-vscode` `0.1.25`**, **`TealKit.VisualStudio` `0.1.1`**, and updated Windows MSIX.

---

## v3.0.4 - Background Isolate Head+Tail Session Loader, CLI/VS Code Session & Memory Hardening, and Max Output Tokens Fixes

### Highlights & Fixes
- **Background-Isolate Head + Tail Session Loader (`SessionService`, `PlaygroundScreen`)**:
  - Moved session JSON parsing and atomic auto-saving into background isolates (`Isolate.run`) so opening or saving large coding sessions never freezes the Flutter UI.
  - Upgraded `trimForReload` to turn-safe **Head + Tail** reloading (`SessionReloadTrimResult`), keeping the first 2 user turns (initial task/context) plus the most recent tail turns up to `Max Reload Messages` (~400 KB), inserting a `⚡ Fast Session Reload Active` divider, and leaving the original full session file untouched on disk whenever trimmed.
  - Added automatic corrupted-JSON (`}{`) repair on session load.
- **TealKit CLI (`v1.4.19`) & VS Code Extension (`v0.1.23`) Session & Memory Hardening**:
  - Added atomic `.tmp` + `flush` + rename session writes, corrupted-JSON recovery, and a **shrink-protection guard** in `TealKitRpcEngine` so disconnects or retry turns can never overwrite a larger existing session file.
  - Upgraded CLI/VS Code session reload to Head + Tail (`SessionReloadTrimResult`) without aggressively dropping history on large tool outputs, preserving original full session files on disk when trimmed.
  - Fixed empty **Memory** tab after context compression: `AgentContextCompressedEvent` now immediately writes per-file archives to `<workspace>/.tealkit/memory/<archiveId>.json` and emits `memory_archived`.
- **Max Output Tokens (`0 = provider default`) & Localization**:
  - Standardized `max_tokens` across App, CLI (`1.4.19`), and VS Code (`0.1.23`) so `0` means provider/model default (`max_tokens` omitted for OpenAI / OpenAI-compatible / Hetzner / Melious / Mistral / Gemini / Ollama; Anthropic Claude falls back to `4096`), preventing mid-tool-call truncation on local `llama.cpp` servers.
  - Localized `Max Output Tokens` label, helper text, and tooltip in English & German (`app_en.arb`, `app_de.arb`) and fixed the remaining `!= 4096` check in `workflow_detail_screen.dart`.

---

## v3.0.2+192 - Project-Scoped Coding Sessions, Session Retention & Safe Reload Limits, GPU/Rebuild Optimization & Memory Compression Fixes

### Highlights & Fixes
- **Coding Mode Project-Folder Session Priority (`SessionService`, `PlaygroundScreen`)**:
  - In **Coding Mode** on desktop, sessions now strictly prioritize `<project>/.tealkit/sessions` over any global Auto-Save directory when saving, loading, or continuing the last session.
  - Prevents cross-folder overwrites when switching between **Assistant Mode** (global `~/.tealkit/sessions`) and **Coding Mode** (project folder) or switching workspaces, and opens the Load Session file picker directly inside the active project's sessions folder.
- **Session File Retention (`Max Session Files`) & Safe Reload Tail Limit (`Max Reload Messages`)**:
  - Added **Max Session Files (`1–100`, default `10`)** across **Global Settings**, **Assistant Settings** (`CodingSettingsCard` / `CodingSettingsService`), **TealKit CLI (`v1.4.16`, `session.max_files`)**, and **`cli.vscode` (`v0.1.20`)** — automatically deleting the oldest `.json` session files when the limit is exceeded while preserving the active session.
  - Added **Max Reload Messages (`10–500`, default `100`)** (`session.max_reload_messages`) with automatic tail trimming (`trimForReload`) enforcing both the message count cap and `Compression Threshold` token budget, aligned cleanly on a `ChatRole.user` turn boundary so tool-call pairs are never split on reload/continue.
- **Core Engine & Desktop UI Performance (`dart_mcp_core: ^1.5.21`, `flutter_ui_mcp_core` / `flutter_ui_mcp`)**:
  - **Context Compression & Episodic Memory Safety (`dart_mcp_core 1.5.21`)**: Capped `RetrieveMemoryTool` output and excluded nested `retrieve_memory` results from archives (preventing exponential context blowups / HTTP 413), fixed single-turn `ContextCompressor` splitting to eliminate `0 turns archived` spam, and added retention limits for episodic memory archives.
  - **Desktop GPU & Long-Session UI Optimization (`flutter_ui_mcp*`)**: Isolated 60 FPS spinners/typing indicators, chat list, and `AgentInspector` with `RepaintBoundary` (eliminating 70–90% idle integrated GPU load while thinking), switched chat rendering to lazy `ListView.builder`, and throttled streaming notifications.
- **Coding Mode Git Diff UI, Resizable Right Panel, Project Episodic Memory & Workspace Persistence**:
  - Added a dedicated **Git Diff UI** in desktop **Coding Mode** (tabbed right panel with **Git Diff** on the left tab and **Agent Inspector** on the right tab, draggable vertical resize splitter, branch status, stage/unstage/discard, `Source + Diff` / `Inline` / `Side-by-Side` viewer, and top-bar **`Show Diff (N)`** modal).
  - Added an **Episodic Memory Archive** dialog with individual `.json` files stored in `<project>/.tealkit/memory/` (Coding Mode) / `~/.tealkit/memory/` (Assistant Mode), **Archive Current Chat**, and **per-file delete** (in both TealKit App and `cli.vscode` `v0.1.22`).
  - Preserved desktop `PlaygroundScreen` state across sidebar tab switches (`IndexedStack`), added shrink-protection in `SessionService` so a short error turn can never overwrite a larger session file, and persisted last project workspace folder + Coding Mode across app restarts.
  - Accelerated WSL2 Linux builds (`scripts/build-linux.sh`) via automatic `rsync` staging to native Linux ext4.
- **Dedicated EU Sovereign Providers (`🇪🇺 Hetzner AI` & `🇪🇺 Melious AI`) & EU-First Provider Order (App, CLI `v1.4.18` & VS Code `v0.1.22`)**:
  - Added dedicated **`Hetzner AI`** (`https://inference.hetzner.com/v1`) and **`Melious AI`** (`https://api.melious.ai/v1`) providers with crisp vector EU flags at the top of the LLM Provider dropdown alongside **`Mistral AI`**, followed by `OpenAI-compatible`, `Google Gemini`, `OpenAI`, `Anthropic Claude`, `Ollama (local)`, and `Embedded (on-device)` (Mobile & Desktop Full editions only).
  - Shipped `tealkit_cli` `1.4.18` (`tealkit_cli_setup.zip`) and `tealkit-vscode` `0.1.22` (`tealkit-vscode-0.1.22.vsix`) bundling `dart_mcp_core 1.5.21`.

---

## v3.0.0+187 - Pure SQLite + `sqlite_vector` Engine (DuckDB Removed), Major Dependency Modernization, Assistant Wakelock/Foreground Service, Resilient Streaming, Request Timeout & Reasoning Effort

### ⚠️ Breaking / Major Changes
- **Complete DuckDB Removal (Release 2 — Pure `sqlite3` + `sqlite_vector` + `FTS5`)**:
  - Removed `dart_duckdb` and all legacy DuckDB migration/adapter code (`legacy_duckdb_migrator.dart`, `database_upgrade_dialog.dart`, `server_duckdb_*.dart`, `server_legacy_duckdb_migrator.dart`) from both the TealKit client app and Headless TealKit Server (`tealkit_server`).
  - Eliminates native DuckDB binaries for a leaner package size, faster startup, and lower memory footprint. *(Users upgrading from pre-v2.4.0 DuckDB installations should first launch the v2.4.x bridge release once or restore an encrypted `.tkv` Settings Vault backup.)*

### Major Upgrades & Enhancements
- **Major Dependency & Platform Stack Upgrade (10 Major + 18 Minor/Patch Updates)**:
  - Upgraded core dependencies in `pubspec.yaml`: `flutter_local_notifications` (`^23.0.4`), `permission_handler` (`^13.0.2`), `flutter_secure_storage` (`^11.2.0`), `flutter_web_auth_2` (`^6.1.0`), `enough_mail` (`^3.0.0`), `open_file` (`^4.0.0`), `pdfrx` (`^3.0.0`), `fl_chart` (`^1.3.1`), `tray_manager` (`^0.7.0`), and `workmanager` (`^0.10.10`), alongside 18 in-range minor/patch updates (`file_picker` `13.4.1`, `sqlite3` `3.5.2`, `flutter_riverpod` `3.5.0`, `mailer` `7.3.0`, etc.).
  - **Windows System Tray Native API (`WindowsTrayService`)**: Migrated from `tray_manager 0.5.x` (`TrayListener`) to the `tray_manager 0.7.0` `nativeapi` `TrayIcon` / `Menu` / `MenuItem` API with live EN/DE language switching via `AppPreferencesService`.
  - **Modern URI-Based Directory Pickers (`FilePicker.pickDirectory`)**: Replaced all 9 deprecated `FilePicker.getDirectoryPath` calls across Playground, Startup Wizard, Workflow Editor, Settings Vault, Data Sources, and Assistant Settings with `FilePicker.pickDirectory()` (native file paths on Desktop/iOS, `content://` SAF URIs on Android).
- **Execution & Session Limits Across All Modes (`CodingSettingsService`, `CodingSettingsCard`)**:
  - Added a responsive **Execution & Session Limits** settings card to both **Global Settings** and **Assistant Settings** (2-column grid on desktop, vertical stacked layout on mobile) controlling `Max Tool Iterations`, `Max Session Turns`, `Session Turn Limit`, `Max Session Size (MB)`, `Compression Threshold (tokens)`, `Progressive Tool Discovery`, `Episodic Memory`, `Specialized Sub-Agents`, and Human-in-the-Loop Tool Auto-Approval checks.
  - Added `GET/PUT /api/v1/coding/settings` on TealKit Server so execution limits sync seamlessly in Server Mode.
  - Fixed Desktop **Server Mode** Coding Mode switch (`PlaygroundScreen`, `TealKitToolsBuilder`) so toggling **Local ↔ Server** on Desktop immediately switches Coding Mode workspace, folder picker, and tools between the remote server (`TEALKIT_FILES_DIR` / `RemoteCodingTool`) and local PC.
- **Document Search Server/Local Separation & Clickable Download Links**:
  - Cleanly separated **Server Mode** vs **Local Mode** in Assistant Settings → Document Search (`Server Document Folders` with **Add Server Path...** and server-side reindex in Server Mode; local folder/file pickers and local SQLite index in Local Mode) and fixed dynamic root-path sync in `DocumentMcpServer` & `WebsiteSearchMcpServer`.
  - Added signed 24-hour HMAC-SHA256 document download endpoint `GET /api/v1/index/document/download` on TealKit Server and pre-formatted `markdownLink` (`[fileName](downloadUrl)`) + `formattingHint` in both Server Mode and Local Mode.
  - Replaced all remaining user-facing `"DuckDB"` strings with neutral local-index wording across `app_en.arb`, `app_de.arb`, and MCP descriptions.
- **UI Localization, Mobile Layout & Android Toolchain Fixes**:
  - Fixed mobile `Image Generator Settings` preset dropdown overflow and redesigned mobile Tool Group cards (`_buildToolGroupHeader`) so long tool titles never wrap mid-word.
  - Upgraded Android build toolchain to **Gradle 9.5.0**, **AGP 9.3.1**, **Kotlin 2.4.20**, and **`compileSdk = 37`** for Flutter 3.47+ and `flutter_local_notifications 23` / `permission_handler 13`.
  - Completed German (`DE`) translations across Settings, Assistant empty chat background, Session Continue dialog, Embedded Model picker, and Windows tasktray menu, and added `tool/scan_untranslated_ui.dart` + `tool/scan_untranslated_ui.ps1` to audit untranslated UI strings.
- **Cross-Platform Assistant Wakelock & Android Foreground Service (`wakelock_plus` `^1.8.0`, `AssistantForegroundService`)**:
  - Added a **"Keep Assistant Awake (Wakelock / Foreground)"** toggle in Global Settings and Assistant Settings (`CodingSettingsCard`, persisted via `AppPreferencesService`) that applies **only while an Assistant turn is running** (`PlaygroundScreen`).
  - Uses `wakelock_plus` (`^1.8.0`) across Android, iOS, Windows, macOS, and Linux to prevent device sleep, paired on Android with a native `dataSync` Foreground Service (`AssistantForegroundService.kt`) and 60-minute capped `PARTIAL_WAKE_LOCK` so long-running Coding Agent and network requests survive app switching.
- **Mobile SAF Save-As Export Fixes (Settings Vault & Document Export)**:
  - Fixed Android Settings Vault (Tresor) export (`PathNotFoundException` on `content://` URIs) in `SettingsVaultScreen` by using `FilePicker.saveFile(fileName: ..., bytes: ...)` (`ACTION_CREATE_DOCUMENT`) on mobile so `.tkv` backups save cleanly into `Downloads`, `Documents`, or Google Drive.
  - Upgraded `dart_mcp_core` (`^1.5.20` with built-in pure-Dart `fs_grep`, configurable `TerminalExecTool` shell defaulting to PowerShell on Windows, 45s mid-stream inter-chunk stall auto-retry, truncated stream guard, strict Jinja role-alternation sanitizer for local `llama.cpp`, and `reasoning_effort` support), `flutter_ui_mcp_core` / `flutter_ui_mcp` (`^1.5.24` with native GFM Markdown tables in Word `.docx` & PDF exports and `PlaygroundController.terminalShell`), `flutter_ui_mcp_embedded`, and `llamadart` (`^0.21.0` in Full & Server builds).
- **Built-In `fs_grep` & Configurable Default Terminal Shell (App, Server, CLI & VS Code)**:
  - Added editable **Default Terminal Shell (`terminal_exec`)** field to **Global Settings** and **Assistant Settings** (`CodingSettingsCard` / `CodingSettingsService`, EN/DE, defaulting to `powershell` on Windows, `zsh` on macOS, `bash` on Linux; supports `pwsh`, `cmd`, `git-bash`, `sh`, or custom paths) and to `cli.vscode` Settings (`agent.terminal_shell` in `config.yaml`).
  - Wired pure-Dart **`fs_grep`** across Desktop/Local Coding Mode (`PlaygroundScreen`, `CodingTools`), Server Mode (`ServerCodingTools`), TealKit CLI (`v1.4.15`), and `cli.vscode` (`v0.1.19`).
- **Advanced LLM Parameters — Request Timeout & Reasoning Effort (App, CLI & VS Code)**:
  - Added **Request Timeout (sec)** (`timeout_seconds`, default `180s`) and **Reasoning Effort** (`reasoning_effort`: `Default (Auto)`, `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`) to **Global LLM Settings** (`LlmSettingsFormWidget` / `LlmSettingsDialog`), **Assistant Settings** (`TealKitAssistantSettingsDialog` / `LlmAdvancedSettingsForm`), `NamedLlmProfile`, `LlmSettingsService`, and `TealKitDatabaseStorageDelegate` with full EN/DE localization.
  - Wired `reasoning_effort` (alongside existing `timeout_seconds`) into TealKit CLI (`LlmConfigManager`) and the `cli.vscode` LLM profile editor (`llm.yaml`).
- **TealKit CLI (`v1.4.14`) & VS Code Extension (`v0.1.18`)**:
  - Added built-in `generate_image` (AI Image Generator) and pure-Dart `github_*` API tools to TealKit CLI and the VS Code extension.
  - **Bulletproof Session Auto-Save & Resilient Streaming (`tealkit_cli` v1.4.11–v1.4.14)**: Progressively checkpoints `.tealkit/sessions/tealkitcoder_<id>.json` every 5 tool calls, flushes broadcast events before unsubscribing, guarantees writing the session file in `finally`, and bundles `dart_mcp_core 1.5.18` with automatic retry on stalled HTTP/SSE streams, truncated stream detection, and `reasoning_effort` support.
  - **VS Code Live Status, Stop Toggle, Stall Warning, Reasoning Effort & Export (`tealkit-vscode` v0.1.14–v0.1.18)**: Added an **Export** button (`.md`/`.txt`) next to **Copy**, dynamic **`Ready` / `Working...` / `Approval Needed` / `Disconnected`** header badge, **`Send ↵` ↔ `⏹ Stop`** toggle, per-step & total elapsed timer with >90s provider-wait warning, a one-click **`▶ Continue`** chip for truncated responses, and **Reasoning Effort** in LLM Profile settings.

## v2.4.1+173 - Built-In AI Image Generator & GitHub API Tools, Mobile Server Coding Mode, LiteRT-LM Models, Android SAF Save-As & Server Runner Fixes

### Major Features & Fixes
- **Built-In AI Image Generator (`image_generator` / `generate_image`) (`dart_mcp_core` 1.5.15, `flutter_ui_mcp` 1.5.16)**:
  - Added selectable built-in **AI Image Generator** (`ImageGeneratorMcpServer` + `GenerateImageTool`) across Assistant and Workflows, rendering generated images inline in chat.
  - Added an **Image Generation Model → Configure** dialog in Assistant Settings supporting Auto, DeepInfra FLUX-1-schnell, Google Gemini (`gemini-2.5-flash-image`), OpenAI (`gpt-image-1`), and custom endpoints with optional dedicated API keys.
- **Pure-Dart Built-In GitHub API Tool (`github` / `github_*`)**:
  - Added a pure-Dart GitHub REST API v3 MCP server (`GithubApiMcpServer` on client & `ServerGithubMcp` on server) mimicking `@modelcontextprotocol/server-github` (repos, file contents, create/update file, branches, commits, issues, PRs, code search) with zero Node.js/Docker dependencies.
  - Added secure local Personal Access Token (`githubToken` + optional `defaultOwner`) storage and UI in both **Data Sources → GitHub (Built-in API)** and **Assistant Settings → Tools → GitHub (Built-in API)**, synced with TealKit Server.
- **Mobile Coding Mode in Server Mode**:
  - Enabled **Coding Mode** (`/code`, `/plan`, `/ask`, `/rag`) on Mobile when connected in Server Mode (`isRemote`), executing all 10 coding tools (`fs_*`, `terminal_exec`, `fetch_web`) via sandboxed server endpoints (`GET /api/v1/coding/workspace`, `POST /api/v1/coding/tools/<toolName>`) jailed inside the server's configured files root directory (`TEALKIT_FILES_DIR`), with a mobile **Select Server Workspace** subfolder picker.
- **Android & iOS SAF Save-As Fix (Downloads / Documents & Any Folder)**:
  - Updated **Save Session** (`PlaygroundScreen`, `AssistantSessionService`), generated PNG/chart/document saves (`MultimediaMessageWidget`), SFTP downloads (`ChatService`), and backup exports (`ImportExportService`) to use native `FilePicker.saveFile(..., bytes: ...)` (`ACTION_CREATE_DOCUMENT` on Android) so users can choose **Downloads, Documents, or any folder** and edit filenames without `MANAGE_EXTERNAL_STORAGE`.
  - Fixed Android `content://` URI crashes (`uri.toFilePath()`) across `MultimediaMessageWidget`, `FileDownloadService`, `ImportExportService`, `SkillsListScreen`, and `ToolListExportSheet`.
- **Headless Server Multi-Turn Workflow Reliability (`server_llm_runner.dart`, `server_internal_mcp.dart`)**:
  - Raised server tool loop limit `_maxToolIterations` from `15` to `50` and added an automatic **final synthesis turn** (`mcpTools: const []`) when the limit is reached so long multi-turn workflows synthesize their final answer instead of failing with `LLM returned empty response`.
  - Added missing built-in **`ServerFetchMcp` (`'fetch'`)** and **`ServerGithubMcp` (`'github'`)** to `createServerInternalMcp` so server workflows can fetch GitHub/pub.dev/web URLs directly.
- **LiteRT-LM (`.litertlm`) Embedded Model Support & `Add from Disk` (`tealkit` v2.2.2+173, `llamadart` 0.20.4, `flutter_ui_mcp_embedded` 1.5.18)**:
  - Added **`GGUF (.gguf)`** and **`LiteRT-LM (.litertlm)`** format filter chips and HuggingFace `.litertlm` repo discovery in `HfDiscoverDialog`, alongside the `Hide too large for CPU (>1.5 GB)` filter.
  - Updated `EmbeddedModelPickerWidget`, `AddGgufDialog`, and `EmbeddedLlmAdapter` with purple **`LiteRT-LM (.litertlm)`** model badges, LiteRT-LM `ModelParams` initialization, **`Add Model URL`** (accepting both `.gguf` and `.litertlm`), and **`Add from Disk`** supporting `.gguf` and `.litertlm` on both desktop and mobile (including local-disk path resolution in `_refresh()` and `_loadModelIntoApp()`).
- **`tealkit_cli` v1.4.9 & `tealkit-vscode` v0.1.12 (`dart_mcp_core` 1.5.15)**:
  - **Fixed Context Compression Thrashing**: Upgraded `dart_mcp_core` to `^1.5.15` to eliminate the infinite `ContextCompressor` single-turn archival loop on large refactoring sessions, and raised the default non-SLM compression threshold in `TealKitRpcEngine` to `64,000` tokens.
  - **Persistent Episodic Memory Across Restarts**: Persisted `MemoryArchive` blocks to `.tealkit/episodic_memory.json` and restored them automatically on startup so `retrieve_memory` works reliably after VS Code or CLI restarts.
  - **VS Code Extension Polish (`tealkit-vscode` v0.1.12)**: Bundled lean `tealkit.exe` (v1.4.9, 14.39 MB) + `lib/sqlite3.dll` (1.65 MB); fixed `#saved-sessions-list` scrolling in the **Memory** tab so session cards never overlap **Archived Episodic Memories**; and simplified post-write diff cards (`File updated:` + **Review Diff** / **Dismiss**).
- **Core LLM SDK & Server Updates**:
  - Upgraded `openai_dart` (`^13.0.0`), `anthropic_sdk_dart` (`^11.0.0`), `googleai_dart` (`^13.1.0`), `ollama_dart` (`^5.0.0`), `flutter_ui_mcp_core` / `flutter_ui_mcp` (`^1.5.16`), `flutter_ui_mcp_embedded` (`^1.5.18`), and `llamadart` (`^0.20.4` app / `^0.20.3` server), plus SQLite adapter refinements in `server/lib/database/server_sqlite_adapter.dart`.

## v2.4.0+170 - Breaking Changes: SQLite + `sqlite_vector` Engine Migration (Bridge Release 1), Desktop Store Light Editions & `llamadart` 0.20.0

### ⚠️ Breaking Changes (Action Required for Existing Users)
1. **Mandatory Two-Release Database Engine Migration (`DuckDB` → `SQLite` + `sqlite_vector` + `FTS5`)**:
   - **All existing TealKit Client and Headless Server users MUST install and launch this bridge update at least once before installing future releases!**
   - **Client App (`mobile_ai_agent.duckdb` → `mobile_ai_agent.sqlite`)**: On first launch, TealKit detects existing `.duckdb` storage (checking current app support directory, sibling desktop app support directories, and legacy `Documents` paths), opens an interactive **Database Upgrade** popup (`DatabaseUpgradeDialog`), migrates all **Workflows, Skills, Sub-Agents, MCP Configurations, Custom Python Tools, and Tool Hints**, and safely archives the old database as `mobile_ai_agent.duckdb.migrated.bak`. (Users can also export/restore an encrypted `.tkv` backup anytime in **Settings → Settings Vault / Tresor**.)
   - **Headless TealKit Server (`tealkit_server.duckdb` → `tealkit_server.sqlite`)**: Performs a **silent automatic startup migration** (`ServerLegacyDuckDbMigrator`) across all 11 persistent server tables (`llm_profiles`, `tasks`, `skill_defs`, `subagent_definitions`, `py_tools`, `js_tools`, `github_mcp_servers`, `playground_sessions`, `internal_mcp_configs`, `tool_skills`, `scheduler_log`), archiving `tealkit_server.duckdb.migrated.bak` while **retaining full `llamadart: ^0.20.0` embedded GGUF support** in server mode.
   - **Legacy DuckDB Removal in Next Release**: Legacy DuckDB migration support is included **only in this bridge release** and will be **completely removed in the next update** (~1–2 weeks).
2. **Breaking Local RAG Re-index Requirement**:
   - Rebuildable vector chunk tables (`document_index`, `website_index`) and transient `workflow_memory_store` rows are intentionally **not migrated** so startup upgrades complete in seconds—users relying on local Document Search or Web-Crawl must click **Re-index** once after upgrading.
3. **Breaking Desktop Store Change — Streamlined "Light" Desktop Store Editions**:
   - **Microsoft Store (Windows), Mac App Store (macOS), and Linux Desktop** builds now ship exclusively as **Light** editions (`--dart-define=TEALKIT_LIGHT=true` + `third_party/llamadart_stub`), removing bundled `llamadart` / `llama.cpp` / `ggml` / `litert_lm` native libraries and hiding **Embedded (on-device)** in LLM settings. Desktop Store users should connect to Cloud APIs or external local inference servers (`llama.cpp`, Ollama, LM Studio, vLLM).
   - **Direct / Sideload Desktop Installers (`tealkit.dev/download/`)** offer **both Full and Light** setups for Windows (`tealkit_windows_setup.zip` & `tealkit_windows_light_setup.zip`) and macOS Direct (`TealKit-macos-direct.dmg` & `TealKit-macos-direct-light.dmg`).
   - **Mobile (Android & iOS)** and **Headless Server (`tealkit_server`)** remain **Full** with embedded on-device GGUF inference (`llamadart: ^0.20.0`).

### Major Features, Fixes & Tooling Updates
- **SQLite + `sqlite_vector` + FTS5 Unified Storage (Client & Server)**:
  - Replaced runtime `dart_duckdb` storage with `sqlite3` (WAL mode) + `sqlite_vector` (`vector_init`, `vector_full_scan` cosine/L2 search) + **SQLite FTS5 (`bm25()`)** hybrid Reciprocal Rank Fusion (RRF) across both Client (`SqliteService`) and Headless Server (`ServerSqliteAdapter.full()`), eliminating `100+ MB` of analytical engine RAM overhead.
  - Fixed SQLite `INTEGER` (`0`/`1`) → `bool?` casting on `/scheduler/log` (`server_runner.dart`) and added null/type-safe `_toBool(...)` normalization across `ServerSqliteAdapter`, `SqliteService`, `WorkflowListScreen`, and `VisualBuilderScreen`.
- **Unified Headless Server (`server/` Full & Light Build Flavors — `server_light/` Retired)**:
  - Unified Full and Light headless server editions into the single `server/` package (`bin/tealkit_server.dart` with `-DTEALKIT_LIGHT=true` or `--light`, plus `server/scripts/build-server-light.sh` / `.ps1`), removing the redundant `server_light/` package.
  - Updated `ServerFeatureFlags.light` so Light Server builds keep the full SQLite + FTS5 + RAG + Scheduler + PDF/Excel/File feature set (`tealkit_server.sqlite`) and disable **only** `enableEmbeddedModels` (`llamadart` stubbed out with zero `llama.cpp` binaries).
- **Google Drive Full Read/Write/Delete OAuth Scope**:
  - Upgraded the Google Drive OAuth2 scope in `DataSourcesSettingsService` and `DataSourcesSettingsScreen` from `drive.file` to `https://www.googleapis.com/auth/drive` so Drive write, overwrite, and delete operations work on existing files as well as newly created files.
- **Startup Initialization & Mobile Settings Vault (Tresor) Fixes**:
  - Removed premature `FunctionHintGenerationService.ensureSkillsForBuiltInTools()` execution from `main()` before startup dialogs so TealKit never fires background tool-hint LLM calls ahead of `DatabaseUpgradeDialog` or user consent.
  - Refactored `SettingsVaultScreen` dialogs (`_VaultPasswordDialog`, `_VaultExportDialog`, `_VaultImportDialog`) into dedicated `StatefulWidget`s so `TextEditingController` disposal follows widget lifecycle, fixing the mobile `'_dependents.isEmpty': is not true` assertion on Vault restore.
- **`tealkit_cli` v1.4.8, `tealkit-vscode` v0.1.10 & Core Dependency Upgrades**:
  - **`tealkit_cli` v1.4.7–1.4.8**: Upgraded `dart_mcp_core` / `flutter_ui_mcp*` to `^1.5.13` (resolving Qwen3 / `llama.cpp` Jinja `System message must be at the beginning` ordering during mid-conversation context compression), `llamadart` to `^0.20.0`, and `sqlite3` to `^3.9.1`. Restricted `GlobalConfigLocator.ensureInitialized()` to an explicit TealKit config filename allowlist so unrelated workspace YAML files (`pubspec.yaml`, `l10n.yaml`, `melos.yaml`, `analysis_options.yaml`, `devtools_options.yaml`) are never copied into `~/.tealkitcoder/`. Added pre-write file diff snapshots (`path`, `original`, `modified`) and cumulative session token & estimated USD cost reporting to `TealKitRpcEngine`.
  - **`tealkit-vscode` v0.1.9–0.1.10**: Bundled `tealkit.exe` (v1.4.8) + `lib/sqlite3.dll`; added a top-bar session token counter & estimated USD cost badge (`#tokens-badge`) with hover breakdown; replaced blocked webview `confirm()` / `alert()` calls with native VS Code modal confirmations (fixing LLM profile, MCP server, Server profile, and session deletion); fixed LLM profile renaming to update in-place without duplicating entries; and fixed **Show Diff** / **Review Diff** on both pre-write approval cards and post-write diff cards.

## v2.3.1+169 - Unified Assistant Modes, Cross-Platform Sessions, Mobile Vault Fullscreen & Dynamic LLM Timeouts

### Major Features & Enhancements
- **Unified Assistant Header & Cross-Platform Session Management (`tealkit` v2.1.5+169)**:
  - **Markant Mode Dropdown in Assistant Header**: Replaced the separate coding toggle icon and static mode pill with a unified dropdown next to **Assistant** featuring distinct styles for **Coding** (desktop-only, amber/orange highlight with active sub-mode tag), **Agent** (cyan/blue with tool count), and **Chat** (indigo/slate direct chat). Compacted mobile AppBar workflow/skills actions into a single menu for overflow-free layout on small screens.
  - **Quick Model Selector & Session Controls Everywhere**: Enabled the Quick Model Selector (`🤖 <model> ▾` popup switcher over configured `LlmSettingsService` profiles plus quick access to Model & Provider Settings) and **Save / Load / Continue Last Session** controls across **Coding**, **Agent**, and **Chat** modes on both **Desktop and Mobile**.
  - **Cross-Platform Session Storage & Mobile File Picker**: Updated `SessionService` to resolve `<appDocuments>/tealkit/sessions` via `path_provider` on mobile platforms and switched session file picking to `FileType.any` on Android/iOS.
  - **Session & Auto-Save Settings Across All Modes**: Enabled the **Session & Auto-Save** card (renamed from `Session & Auto-Save (Coding Mode)`) across all modes and viewports with mobile-safe layout stacking to prevent horizontal overflow.
  - **Full-Screen Mobile Settings Vault (Tresor) Dialogs**: Updated Export ("Save Tresor"), Import ("Restore Tresor"), and Password prompt dialogs in `SettingsVaultScreen` to use `Dialog.fullscreen` on mobile viewports (`width < 700`).

- **Dynamic LLM Timeouts & Streaming Upgrades (`tealkit_cli` v1.4.6, `tealkit-vscode`, `dart_mcp_core` 1.5.12)**:
  - **Configurable `timeout_seconds` (600s Default)**: Wired `timeout_seconds` across `LlmProfile`, `llm.yaml`, `TealKitRpcEngine`, and the VS Code extension's LLM profile editor (`yamlConfigManager.ts`, `chatViewProvider.ts`, `chat.js`).
  - **Dynamic Streaming & Summarization Timeouts (`dart_mcp_core` / `flutter_ui_mcp*` `^1.5.12`)**: Upgraded core packages so SSE chunk streaming, non-streaming fallbacks (`LLMService._streamOpenAIWithClient`), `McpAgentEngine`, and `ContextCompressor` use `config.timeout` dynamically instead of hardcoded `40s`/`45s`/`75s` timeouts—preventing premature aborts during long local `llama.cpp` / vLLM / SLM prompt prefills.
  - **`llamadart` Dependency Upgrade (`server/`, `cli/`, App)**: Updated `server/pubspec.yaml` to `llamadart: ^0.19.11`.

## v2.3.0+166 - TealKit Coder VS Code Extension, Native RPC Engine, Assistant Settings & Mobile Scheduler Fixes

### Major Features & Enhancements
- **TealKit Assistant & Mobile Scheduler Fixes (`tealkit` v2.1.4+166)**:
  - **Persistent MCP Tool Deactivation (`Web Page Fetcher`, `MCP Server Tools`)**: Added explicit disabled-tool tracking (`_explicitlyDisabledTools`) in `TealKitDatabaseStorageDelegate` and removed forced initialization resets so deactivated built-in and MCP tools never jump back to ON when `_syncMcpServers()` runs.
  - **Mobile / Local Scheduled Workflow Deduplication**:
    - Removed the `+ ceil(interval/2)` look-ahead window in `SchedulerService` (`windowEnd = now`) so scheduled workflows never fire minutes before their cron slot, and updated the foreground cron timer on mobile to check every 1 minute.
    - Prevented `agents[0]` from being scheduled as a duplicate due item alongside the main workflow schedule, added an in-flight execution guard (`_inFlightTaskIds`), and ensured post-run `lastRun` and `nextRun` updates in `SchedulerService` and `TaskRunnerService` never regress before the scheduled slot.
    - Normalized `TaskExecution.fromJson` and `TaskRunRecord.fromJson` timestamps with `.toLocal()` to align with local cron evaluation.
  - **Mobile Assistant LLM Settings Layout & Active Profile Sync**:
    - Fixed right layout overflow (`RIGHT OVERFLOWED BY 12 PIXELS`) in `AgentLlmSelectorWidget` and stacked the read-only `Model` field vertically under `Provider` on mobile screens.
    - Fixed `LlmSettingsService` and `TealKitDatabaseStorageDelegate` so the active LLM profile (`selectedProfileId`, e.g. `Mac mini hypura`) is loaded from storage on startup and accurately shown as selected in Assistant LLM Settings instead of falling back to legacy inline Mistral settings.

- **TealKit Coder VS Code Extension (`tealkit-vscode` v0.1.4)**:
  - **Webview State Persistence & Session History (`retainContextWhenHidden`)**:
    - Enabled `retainContextWhenHidden: true` and webview state caching (`vscode.getState` / `setState`) so switching to other VS Code views (e.g. Source Control, Explorer) and back preserves active streaming prompts and chat history without resetting the view.
    - Added **📜 Session History** drawer and auto-started `tealkit.exe rpc` with `--auto-save-session` to automatically persist, browse, and reload previous coding sessions.
    - Routed remote workflow execution notifications to the **Server** tab status banner instead of polluting the main coding chat window.
  - **Editable LLM & Server Profile Names**: Profile names in `llm.yaml`, `mcp.yaml`, and `server.yaml` can now be renamed directly in the Edit modal with automatic default/active reference updates.
  - **MCP Server Test & Tool Inspector**: Added **🔍 Test / Show Tools** on MCP Server cards and in the Edit modal to launch stdio MCP servers and inspect their exposed tools (`name` and `description`).
  - **Two-Way `config.yaml` Synchronization & RAG Settings UI**: Added `agent.max_tool_iterations`, all prompt/session/permission checkboxes, and the full **RAG Configuration** section (`enabled`, `database_path`, `folders`, `web`, `max_pages`, `file_extensions`, `chunking`, `embedding`, `search`) to the Settings tab with instant auto-save and RPC reload.
  - **TealKit Server Connection Testing & Workflow Logs**: Added **Edit** and **🔌 Test** actions for server profiles, live workflow execution status polling (`RUNNING` / `COMPLETED` / `FAILED`), **⏹ Stop**, and **📋 Fetch Logs** viewer for remote workflows.
  - **Tool Approval & Human-in-the-Loop Fixes**: Fixed permission request/response parameter alignment (`id`/`requestId`, `approved`/`allowed`) and added interactive `.approval-card` UI with Approve, Always Allow, and Reject actions.
  - **Sequential Chat Rendering**: Ensured assistant responses stream cleanly into fresh message bubbles following tool executions rather than collapsing or rendering above completed tools.
  - **Uncompressed Scrollable Chat**: Enhanced chat container with dedicated vertical scrollbar and smooth scrolling.
  - **Native IDE Workspace Coding Agent**: Embedded webview sidebar extension backed directly by the `tealkit.exe rpc` subprocess for autonomous code generation, multi-turn reasoning, terminal execution, and file system manipulation.
  - **Modular Tab Navigation**: Clean unified tab panel covering **Chat**, **LLMs**, **MCP Tools**, **Skills**, **Memory**, **Server**, and **Settings** (removed redundant header gear icon).
  - **Generic CLI Settings Panel**: Full GUI configuration of `config.yaml` options including `max_turns`, `max_tool_iterations`, `planning`, `compact_tools`, `compression_threshold`, and `auto_paste_images`, along with a direct config file launcher.
  - **Advanced LLM Hyperparameter Tuning**: Profile editor modal now supports full hyperparameter configuration: `temperature`, `max_tokens`, `context_size`, `top_p`, `top_k`, `repeat_penalty`, `is_slm`, `thinking`, and `use_streaming`.
  - **One-Click Clipboard Copying**: Added intuitive copy buttons with immediate visual feedback (`✓ Copied!`) across user prompts, assistant messages, Markdown code blocks, and tool execution results.
  - **Chat Layout & Fluid Vertical Scrolling**: Resolved flexbox shrinking defect where messages and tool cards collapsed into thin horizontal bars; established a fluid scrolling container with non-shrinking cards and live activity timers (`Agent thinking... (14s)`).
  - **Interactive Side-by-Side Diffs**: Integrated Git diff viewer for reviewing proposed workspace file changes before acceptance.

- **TealKit CLI & RPC Engine (`tealkit_cli` v1.4.5, `tealkit.exe rpc`)**:
  - **Non-Blocking Asynchronous RPC Dispatch & Session Persistence (`--auto-save-session`)**:
    - Decoupled long-running `prompt` turns from the `stdin` line listener in `TealKitRpcEngine` using `unawaited(...)` so `ping`, `cancel`, `permission_response`, and status queries are processed immediately while a turn is active.
    - Added `--auto-save-session` and `--resume-session` flags to `tealkit rpc` / `tealkit code --rpc`, plus RPC actions `list_sessions`, `load_session`, and `delete_session` with full transcript reconstruction (`history` event).
    - Replaced `Process.run` with streaming `Process.start` + timeout and `taskkill /F /T` cleanup in `TerminalExecTool` so long-running or interactive shell commands never hang the RPC process indefinitely.
  - **Clean Default `config.yaml` & RAG Templates**: Removed predefined organization-specific folder/web paths from default `config.yaml` templates and `RagConfig` defaults (`folders: []`, `web: []`).
  - **Bi-Directional JSON-RPC 2.0 Engine**: Implemented headless stdio RPC server with structured request/response methods (`initialize`, `prompt`, `cancel`, `get_tools`, `get_skills`, `get_llm_profiles`, `save_llm_profile`, `get_config`, `set_config`, `reload_config`, `reload_mcp`, `get_workflow_status`, `get_workflow_logs`, `cancel_workflow`).
  - **Direct Tool Schema Exposure**: Configured RPC engine to provide complete tool definitions directly to models in IDE mode, bypassing progressive discovery meta-tools for faster, higher-accuracy tool call decisions.
  - **Dynamic Context Compression Scaling**: Context compressor now intelligently scales threshold up to 16,000+ tokens for full cloud models (e.g. Gemma 31B, 262k context), eliminating perpetual 1-turn compression loops.
  - **Real-Time Agent Observability**: Event stream broadcasting `turn_start`, `turn_end`, `message_delta`, `tool_call_start`, `tool_call_result`, `thinking`, `permission_request`, and `log`.

- **Core MCP & Protocol Upgrades (`dart_mcp_core: ^1.5.10`, `flutter_ui_mcp_core: ^1.5.10`)**:
  - **Jinja Chat Template Compatibility**: Sanitized OpenAI-compatible assistant tool call messages to serialize `content: ''` (empty string) instead of `null`, eliminating server-side template crashes (`BadRequestException: can only concatenate str (not "NoneType") to str`) with models hosted on DeepInfra, vLLM, and Hugging Face TGI.
  - **Context Compressor Loop Prevention**: Added safety bounds requiring minimum message counts and split depth to prevent single-turn archiving cycles.
  - **LLM Specs Visibility**: Added rich specification display across `/llm` listings, model cards, and dropdowns showing context window, token pricing, temperature, and max tokens.

## v2.2.1+160 - Pure Dart Fetch MCP Server, Full-Screen Mobile Sub-Agent Editor & Mobile UI Hardening

### Major Features & Enhancements
- **Pure Dart Fetch MCP Server (FetchMcpServer)**:
  - Implemented an in-process, pure Dart MCP server adhering to the official @modelcontextprotocol/server-fetch specification.
  - Exposed tool etch with full support for url (required), max_length (default: 5000), start_index (default: 0), and 
aw (default: false).
  - Converts HTML documents into clean, readable Markdown (title, headers, resolved links, code blocks, lists, quotes, tables, and entity decoding).
  - Skips non-document binary downloads (.msi, .exe, .zip, .pdf, media) and validates content-type headers.
  - Automatically registered in InternalMcpRegistry and TealKitToolsBuilder for out-of-the-box local tool access across mobile, desktop, and web.
- **Mobile Full-Screen Sub-Agent Editor & Layout Overflow Fixes**:
  - Sub-agent editor now renders as a dedicated full-screen page (Dialog.fullscreen) with an app bar and safe area on mobile viewports.
  - Fixed row layout overflow (RIGHT OVERFLOWED BY X PIXELS) on narrow screens by enforcing isExpanded: true and text truncation on template and LLM profile assignee dropdowns.
  - Mode buttons ('Agentenmodus' / 'Direkter Chat') dynamically stack vertically on mobile to prevent horizontal boundary clipping.
  - Mobile sub-agent tool whitelist automatically filters out desktop coding tools (s_*, 	erminal_exec), focusing on mobile web tools (web_search, etch).

## v2.2.0+159 - Specialized Sub-Agents Catalog, DuckDB Persistence, Server REST API & HITL Tool Permissions

### Major Features & Enhancements
- **Inbuilt Specialized Sub-Agents Catalog (`SubAgentDefinition`)**:
  - Integrated 5 standard specialized sub-agents, fully usable across TealKit Assistant, Workflow Editor, Server Mode, and CLI Coder:
    - **`unit_tester`**: Automated unit test specialist that generates, updates, and runs test suites via project test runners (`max_turns: 10`).
    - **`git_auditor`**: Git repository auditor that inspects status, diffs, branch hygiene, and formats clean conventional commit messages (`max_turns: 6`).
    - **`web_researcher`**: Technical web researcher that queries documentation, APIs, and release notes, synthesizing concise citations (`max_turns: 8`).
    - **`code_scout`**: Fast codebase explorer and symbol / caller-hierarchy scout that explores architecture without mutating files (`max_turns: 8`).
    - **`c_analyzer`**: Embedded C/C++ firmware static analyzer and compiler warning specialist focusing on pointer safety and buffer checks (`max_turns: 8`).
- **Database Persistence & Server Mode Sync (`subagent_definitions`)**:
  - Added persistent `subagent_definitions` table in local DuckDB (`DuckDbService`) and server database (`ServerDuckDbAdapter` and `ServerSqliteAdapter`).
  - Added REST API endpoints in headless server (`server_runner.dart`):
    - `GET /api/v1/subagents` (list)
    - `POST /api/v1/subagents` (save/update)
    - `DELETE /api/v1/subagents/<key>` (delete)
    - `POST /api/v1/subagents/sample` (seed default sample subagents)
  - Seamless local/remote synchronization via `SubAgentDatabaseService` and `ServerApiClient`.
- **Specialized Sub-Agents UI Card & Template Dropdowns**:
  - Added **Specialized Sub-Agents** card to TealKit Assistant Settings with live count badge, one-click `[✨ Generate Sample Subagents]` button, and `[+ Add Subagent]`.
  - Added **"Choose Template / Inbuilt Sub-Agent"** dropdown in the Sub-Agent configuration dialogs across Assistant and Workflow Editor to instantly auto-populate keys, personas, prompts, limits, and tool whitelists.
  - Added one-click quick-add chips for all specialized sub-agents in the Workflow Editor.
- **Human-in-the-Loop (HITL) Tool Permissions & Plan Guard**:
  - Added interactive tool permission toggles in Assistant settings: Auto-Approve Read Tools, Write Tools, Execution Tools, and Network Tools.
  - Enforced strict Architect `/plan` mode guard blocking file modifications and terminal command execution while in planning mode.
- **CLI Coder Out-of-the-Box Sub-Agent Delegation**:
  - Predefined sub-agents are automatically registered and discoverable by `delegate_task` in `tealkit code` and `tealkit chat` even without manual `config.yaml` entries.
  - Sub-agents configured with `model: default` automatically inherit and route to the active CLI LLM profile.
  - Added Windows native DLL loader (`windows_dll_helper.dart`) using Win32 `SetDllDirectoryW` to reliably resolve `llamadart`, `pdfium`, and `ggml` native binaries.

## v2.1.0+158 - Autonomous Sub-Agents, Shared Memory Store, Visual Flow Branching & Assistant UI Modernization

### Major Features & Enhancements
- **Autonomous Sub-Agents & Heterogeneous Model Routing (`SubAgentConfig`, `delegate_task`)**:
  - Primary workflow agents can now dynamically delegate specialized tasks to autonomous child sub-agents via the native `delegate_task` tool.
  - Sub-agents run with isolated fresh conversation contexts, independent system prompts, and custom model profile routing (e.g., Claude 3.5 Sonnet orchestrator delegating deep analysis to DeepSeek-Coder, Gemini Flash, or local Ollama).
  - Enforces execution safety guardrails with configurable `maxTurns` and `maxToolCalls` per sub-agent.
  - Automatically synthesizes and returns structured sub-agent results back to the primary agent's context.
- **Persistent Shared Workflow Memory Store (`workflow_memory_store`, `WorkflowMemoryService`)**:
  - Added native DuckDB persistent memory backing via the `workflow_memory_store` table, supporting string, JSON, and structured data with metadata and TTL expirations.
  - Implemented `WorkflowMemoryService` bridging DuckDB with `dart_mcp_core.WorkflowMemoryStore`.
  - Automatically registers `store_memory` and `recall_memory` tools whenever shared or episodic memory is enabled, allowing agents and sub-agents to persist, query, and coordinate knowledge across steps and sessions.
  - Configurable memory scopes (`global`, `workflow`, `session`).
- **Workflow Editor Sub-Agents Section & 1-Click Worker Cloning**:
  - Added dedicated **Sub-Agents** card in the Workflow Editor with master delegation toggle, memory scope selector, and episodic memory switches.
  - Integrated **`[+ Clone]`** instant worker action that duplicates the primary agent's model, prompts, and parameters into a sub-agent with a single click.
  - Added quick role preset chips (`+ Code Reviewer`, `+ Web Researcher`, `+ Doc Searcher`) for immediate specialized sub-agent bootstrapping.
  - Comprehensive sub-agent configuration dialog for fine-tuning descriptions, prompts, tool overrides, and model choices.
- **Visual Flow Designer Sub-Agent Branching Canvas**:
  - Extended the 2D interactive canvas in Visual Flow Designer to render hierarchical child sub-agent tree branches directly beneath parent agent nodes using clean connector lines (`├──`, `└──`).
  - Displays sub-agent model badges, role tags, and delegation status indicators directly within the visual topology.
- **Assistant UI Simplification & Modernized Controls (`flutter_ui_mcp: ^1.5.1`, `dart_mcp_core: ^1.5.1`)**:
  - Deduplicated actions and menu items across top bar and overflow menus in the TealKit Assistant.
  - Adopted searchable model selector dropdown with inline endpoint reload button (`Icons.refresh_rounded`) from `flutter_ui_mcp_core`.
  - Expanded desktop settings modal dialog to 95% viewport width and height for improved ergonomics and readability.
  - Replaced legacy monolithic layouts with modular responsive components across desktop and mobile.
  - Consolidated settings into a dedicated dialog (fullscreen modal on mobile, clean dialog on desktop) keeping the primary view focused on direct-to-chat interactions and agent inspection.
  - Retained TealKit custom top bar controls: Workflow load/save, Skills manager, and dynamic tool selectors.
  - Dynamically configured system prompts (`showSystemPromptTemplates: false`) generated strictly from active tools or loaded AgentSkills.
- **Dedicated Desktop Coding Agent Button**:
  - Added a prominent Coding Agent icon button (`Icons.terminal_rounded` / `Coding Agent`) on the top bar in desktop mode.
  - Directly launches autonomous coding agent workflows with the complete 10-tool pure-Dart `CodingTools` suite (`fs_find`, `fs_list_dir`, `fs_read_file`, `fs_write_file`, `fs_replace_text`, `terminal_exec`, etc.).

- **RAG Subsystem Overhaul & Query Intent Routing**:
  - Renamed "website search" (`website_search`) to **Web-Crawl** (`web_crawl`) for clarity.
  - Created `RagAutoService` to verify DuckDB index health (`document_index` and `website_index`) and auto-enable Document Search and Web-Crawl tools when RAG is toggled.
  - Parses localized user intents like `"search in documents"` or `"search in websites"` to automatically query DuckDB vector and text indices.
- **Database & Preferences Storage Delegate**:
  - Implemented `TealKitDatabaseStorageDelegate` so all server configs, active LLMs, skills, workflows, and tool whitelists persist directly in TealKit's database and preferences rather than unmanaged YAML files.
- **Modernized FilePicker 13.x APIs**:
  - Upgraded all file handling across the entire application to `file_picker: ^13.1.0` asynchronous streams and bytes methods (`readAsBytes()`, `lengthSync()`, `saveFile(bytes: ...)`).

## v2.0.2+157 - Progressive MCP Tool Selection, CLI Multiline Input & Submit Keys, Local RAG Knowledge Engine & Image Optimization

### Major Features & Enhancements
- **Progressive MCP Tool Discovery & Dynamic Tool Selection (`dart_mcp_core: ^1.2.0`)**:
  - In standard MCP configurations, connecting multiple large MCP servers (Git, FileSystem, Database, Slack, Weather, etc.) injects dozens of verbose tool schemas into the LLM system prompt upfront, consuming **5,000–15,000 prompt tokens on every turn**.
  - Integrated Progressive Tool Discovery via `dart_mcp_core: ^1.2.0`: replaces upfront schema flooding with two lightweight meta-tools:
    - `mcp_list_tools`: Discovers and queries available tools across connected MCP servers on-demand with optional query filtering (e.g. `query: "git"` or `query: "weather"`).
    - `mcp_call_tool`: Invokes any discovered tool by name with arguments.
  - Slashes context window footprint to **~250 tokens total**, preventing context exhaustion on compact SLMs (e.g. Gemma 2 2B, Qwen 2.5 3B/7B, Ministral 3B) and saving extensive API token costs.
  - Seamlessly supported across `MultiMCPManager`, `PlaygroundController`, `McpAgentEngine`, Desktop Assistant, and TealKit CLI (`/progressive [auto|on|off]`).
- **CLI Multiline Prompt Input & Configurable Submit Keys (`submit_key`)**:
  - Developed a high-performance raw terminal mode in `cli_prompt_reader.dart` supporting multiple submission key configurations:
    - `ctrl-enter` (Default): Pressing <kbd>Enter</kbd> moves to a new line with a dim continuation prompt (`... `), while <kbd>Ctrl+Enter</kbd>, <kbd>Ctrl+D</kbd>, or <kbd>Ctrl+Z</kbd> submits the prompt.
    - `double-enter`: Pressing <kbd>Enter</kbd> inserts a newline; pressing <kbd>Enter</kbd> twice on an empty line submits.
    - `enter`: Classic single-line mode with backslash line continuations (`\`) and triple-quote blocks (`"""`).
  - Added interactive `/multiline [on|off]` toggle and `/submit-key` configuration in `~/.tealkit/config.yaml`.
  - Supports instant in-terminal <kbd>Ctrl+V</kbd> and `/paste` clipboard detection for multiline code blocks, Markdown documents, and direct screenshot image attachments.
- **Local RAG Subsystem & Built-in Pure Dart Web Crawler (`tealkit rag`)**:
  - Added a zero-cloud, fully offline Local Retrieval-Augmented Generation (RAG) engine to TealKit CLI and Assistant (`/rag` mode).
  - Powered by **SQLite FTS5** for instant BM25 keyword matching and embedded **Nomic Embed Text v1.5 GGUF** vectors (`nomic-embed-text-v1.5.Q4_K_M.gguf`, ~80MB) with automatic GPU acceleration (`gpuLayers: 99`) via Vulkan/Metal and CPU fallback.
  - Dynamically combines keyword and vector relevance using **Reciprocal Rank Fusion (RRF)**.
  - Autonomous pure-Dart web crawler supporting `max_pages` limits, domain boundaries, and HTML boilerplate filtering.
  - Records exact file line start/end numbers (`line_start`, `line_end`) with clickable `file:///` links and `path:line` format for instant **Ctrl+Click** navigation in VS Code and Windows Terminal.
  - Added CLI management suite: `tealkit rag reindex [-p|--max-pages]`, `tealkit rag status`, `tealkit rag search <query>`, and in-session `/rag` commands.
- **Multimodal Image Optimization & Memory Safety (`ImageOptimizer`)**:
  - Integrated `ImageOptimizer.shrinkToOptimalSize` using Flutter native hardware decoders to automatically downscale high-resolution photos and camera shots (e.g. 200MP phone photos) to 768px bounds.
  - Eliminates out-of-memory errors and mobile NPU crashes when passing images to local SLMs, on-device vision models, or cloud multimodal providers.
- **Core Dependency Synchronization (`dart_mcp_core: ^1.2.0`)**:
  - Upgraded dependencies across all packages and examples to `dart_mcp_core: ^1.2.0`.
  - Brings structured agent planning (`WriteTodosTool`, `PlanState`, `PlanStep`), context auto-compression (`ContextCompressor`), and agent lifecycle interceptors (`AgentHook`).

## v2.0.1+155 - Unified Agent LLM Selector, Session Save/Load in Assistant, Desktop Clipboard Images & UI Streamlining

### Major Features & Enhancements
- **Unified Agent LLM Selector (Assistant, Workflow & Agent Editor)**:
  - Unified the LLM profile and provider selector into a single reusable component (`AgentLlmSelectorWidget`) across the Assistant, Workflow Editor, and Visual Builder.
  - Formatted dropdown items into distinct visual sections: configured LLM profiles are prominently highlighted with star icons, theme accent colors, and provider/model badges, clearly delineated from ad-hoc inline providers.
  - LLM profiles defined in Settings are presented as read-only within agent and workflow editors to protect global configuration, while custom providers allow full inline property configuration.
  - Removed the obsolete "override default" checkbox across agent configurations.
  - Integrated automatic model migration and fallback: agents referencing missing or outdated models automatically fall back to the default configured profile both locally and in server execution (`llm_task_resync_service.dart`).
- **Save & Load Assistant Sessions (JSON Recording & Resuming)**:
  - Added Session Save and Load options directly into the Assistant top app bar menu (`AssistantSessionService`).
  - Users can record and export the active conversation trajectory, turns, messages, and tool events to `.json` files, or reload saved sessions to resume interactive discussions, matching the CLI `--save-session` and `--load-session` workflows.
- **Enhanced Desktop Clipboard Image & Document Paste (`Ctrl+V` / `Cmd+V`)**:
  - Implemented native Windows DIB (Device-Independent Bitmap) decoding in `desktop_clipboard_service.dart`.
  - Pasting (`Ctrl+V`) screenshots or copied images in the Assistant prompt input immediately displays thumbnail attachment previews above the prompt input without needing manual file picker dialogs.
- **UI Streamlining & Animated Background Removal**:
  - Removed animated backgrounds from inner screens (Assistant, Workflow Editor, Visual Builder, Workflow List), retaining it exclusively on the start/landing screen for enhanced readability and rendering performance.

### Bug Fixes & Stability
- **Fixed Dropdown Assertion Error in Local and Mobile Modes**:
  - Resolved Flutter Material UI `DropdownButtonFormField` crash (`selectedItemBuilder must return a list of widgets with the same length as the items list`) by correctly matching placeholder widgets for the divider item.
  - Added defensive validation to guarantee dropdown values fall back safely to valid configured profiles or providers when switching between server and local modes.
- **Talker Log Monitor Light Mode Styling & Dev-Mode Production Disabling**:
  - Fixed invisible buttons, search input, and filter tags in Talker Log Monitor when in light mode by configuring explicit high-contrast foreground text and card colors rather than default white-on-white.
  - Restricted Talker logging and in-app monitor access strictly to developer/debug mode (`!kReleaseMode`): in production (`kReleaseMode`), Talker history and logging are completely disabled to optimize performance and prevent memory accumulation, and all log viewer buttons are hidden.
- **Autonomous Coding Agent Multi-Turn Thinking Loop Preservation**:
  - Resolved premature loop termination in Coding Mode (`/code`, `/plan`, `/ask`) where Tool Preselection was mistakenly evaluating queries and stripping all 16 coding tools down to 0, preventing the agent from continuing investigation turns.
  - Bypassed tool preselection entirely whenever Coding Mode is active or when an agent is inside an ongoing multi-turn loop (`_toolIterationCount > 0`), ensuring all workspace tools (`fs_find`, `fs_list_dir`, `fs_read_file`, `fs_replace_text`, etc.) are directly available on every turn.
  - Upgraded `LLMToolSelector` to handle reasoning models (e.g. DeepSeek-V4.1-Flash): increased token budget to 512, stripped `<think>` reasoning blocks, and prevented false zero-tool results when models are truncated inside thinking.
- **Automatic Host OS Environment Detection & Windows Shell Enforcement**:
  - Automatically detects the host operating system (`Platform.operatingSystem`, `Platform.isWindows`) across CLI coding mode (`code_command.dart`), CLI skill runner (`skill_runner.dart`), Desktop Assistant coding mode (`playground_screen.dart`), `CodingToolsMcpServer`, and `active_task_provider.dart`.
  - Injects explicit host OS environment instructions into system prompts to prevent models from generating Linux/POSIX commands (`head`, `tail`, `cat`, `grep`, `ls`, `export`, or bash pipe filters) when executing on Windows.
  - Enforces native CLI arguments (e.g. `git log -n 20` or `git status --short` instead of piping to `head`) or pure-Dart file tools (`fs_read_file`, `fs_find`).
  - Added self-healing recovery hints to `TerminalExecTool` in `dart_mcp_core`: if a command fails on Windows with an unrecognized command or Unix pipe operator, the tool output immediately notifies the model of the Windows host environment and suggests Windows-compatible alternatives.
  - Updated skills (`cpp-engineer-skill.md`, `coding-agent-skill.md`, `dotnet-engineer-skill.md`, `dotnet-upgrade-skill.md`, `winforms-to-flutter-skill.md`) and `tealkit_agent.md` with cross-platform OS environment safety rules.

## v2.0.1+154 - TealKit AI Rebranding, Multi-LLM Profiles, Desktop Coding Mode & Unlimited Limits

### Major Features & Enhancements
- **TealKit AI Ecosystem Rebranding & Terminology Shift**:
  - Rebranded the platform identity from **TealKit** to **TealKit AI** across application manifests, window titles (Windows, macOS, Linux, Android, iOS), and documentation.
  - Renamed **Playground** to **Assistant** across all navigation, sidebar buttons, hub cards, dialogs, and localization files (`en`, `de`).
  - Elevated **AI Data Sharing Consent** to root Settings for enhanced transparency before remote LLM provider interactions.
- **Dynamic Multi-LLM Profile Management & Dual-Tab Settings**:
  - Re-architected LLM configuration into two focused tabs: **LLMs** (custom provider profiles) and **Embedded** (on-device GGUF / HuggingFace model manager).
  - Users can create, edit, clone (duplicate provider configurations with different models or parameters), and delete multiple named LLM profiles.
  - Seamless legacy migration automatically synthesizes existing configurations into "LLM 1" and "LLM 2" profiles.
  - Backed by persistent backend storage (DuckDB / SQLite) with full profile synchronization in encrypted vault backups (`.tkv`) and restore workflows.
- **Desktop Assistant Coding Agent Mode**:
  - Integrated a dedicated **Coding Agent Mode** for desktop platforms (Windows, macOS, Linux) within the Assistant interface.
  - Supports quick mode switching via top bar controls and inline prompt commands:
    - `/plan` (Architect mode for analysis and implementation planning)
    - `/code` (Autonomous development and code modification)
    - `/ask` (Conversational exploration and Q&A)
  - Interactive workspace directory picker with persistent directory memory.
  - Powered by pure-Dart native coding tools (`fs_find`, `fs_read_file`, `fs_write_file`, `fs_replace_text`, `terminal_exec`) via `dart_mcp_core`.
- **Unlimited Execution Limits (0) & Stepper Controls**:
  - Turn and tool call iteration controls updated to compact, intuitive stepper (+/-) controls replacing horizontal sliders.
  - Setting limits to `0` configures **unlimited** turns and tool iterations for deep codebase investigation and long-running autonomous tasks.
- **Desktop Ctrl+V Clipboard Paste for Multimedia Prompts**:
  - Introduced desktop keyboard shortcut (`Ctrl+V` / `Cmd+V`) in the Assistant prompt input to instantly paste clipboard images and documents into prompt attachments alongside existing file picker buttons.
- **Robust Multi-Encoding File Support**:
  - Upgraded file reader tools in `dart_mcp_core` (`fs_read_file`, `fs_replace_text`) with automatic fallback encoding detection (Latin-1 / UTF-8) to reliably read non-UTF-8 source files in embedded firmware projects without decoding errors.
- **UI & Dropdown Overflow Protections**:
  - Added `selectedItemBuilder` and `isExpanded` attributes across dropdowns in Assistant and Workflow Editor to prevent layout overflows on mobile and constrained desktop windows.

## v1.7.3+149 - Multi-Day Weekly Cron Scheduler, Google Drive SAF Layout & Website Crawl Subpaths

### Bug Fixes & Improvements
- **Multi-Day & Range Weekly Cron Scheduler Support**:
  - Resolved an issue in `cron_utils.dart` (both local client and headless server) where multi-day weekly cron expressions (e.g. `0 10 * * 1,4` for Mon, Thu) failed single-integer parsing and incorrectly fell back to running daily at that hour.
  - Added robust parsing for comma-separated days (`1,4`), day ranges (`1-5`), and standard cron Sunday notations (`0` and `7`).
  - Added comprehensive test assertions in `server/test/cron_utils_test.dart` to verify multi-day schedules in both client and server modes.
- **Document Index Folder Chips & Google Drive SAF Handling**:
  - Fixed horizontal layout overflows in Document Index settings when selecting deeply nested Android SAF directories and Google Drive tree URIs (`content://com.google.android.apps.docs.storage/tree/...`).
  - Folder chips are now constrained with text truncation (`TextOverflow.ellipsis`) and clean labels (`Google Drive: <Folder>` or directory name).
  - Tapping a folder chip now opens a full details dialog displaying the complete path with a prominent red **Remove** action button below it.
  - Document indexing reads Google Drive SAF files via Android ContentResolver input streams in local mode.
- **Website Crawl Subpath Support & Responsive Chips**:
  - Enabled website auto-indexing with subpaths (e.g. `pub.dev/packages/trina_grid`, not just root domains like `pub.dev`).
  - URL chips now format with compact labels (`host/path`), protecting mobile layouts against text clipping.
  - Tapping a website chip opens an interactive dialog showing the full URL with a red **Remove** button below the URL.

## TealKit CLI v1.1.1 & dart_mcp_core Upgrade - Multi-LLM Array, Full Session Trajectory & Configurable Tool Iterations

### New Features & Enhancements
- **Configurable Tool Iteration Limit (`max_tool_iterations: 100`)**:
  - Increased default exploration tool limit from `10` to `100` iterations in `McpAgentEngine`, `LlmConfig`, and `Agent`.
  - Added support for configuring `max_tool_iterations` globally or per model profile in `llm.yaml`, as well as via the `--max-tool-iterations` (`-t`) CLI flag.
  - Implemented automatic response synthesis: when the tool limit is reached during deep codebase inspection, the engine now gracefully prompts the model to summarize its findings and generate its complete architecture and implementation plan.
- **Full Multi-Turn Execution Trajectory Retention**:
  - `AgentFinalResultEvent` and session persistence now retain all intermediate tool calls, parameters, and tool execution outputs across conversational turns.
  - Continuing sessions or typing `continue` now preserves full context of previous file reads and directory scans without starting over.
- **Multi-LLM Configuration Array (`llm.yaml`)**:
  - Added support for configuring multiple named LLM model profiles under an `llms:` / `models:` array in `llm.yaml` (e.g. `deepseek`, `mistral`, `openai`, `ollama`), while maintaining backward compatibility with single-model configurations.
  - Configured global root-level fallback parameters (`temperature: 0.1`, `max_tokens: 8192`, `max_tool_iterations: 100`) that are automatically inherited across all profiles unless explicitly overridden.
  - Added model switching via CLI arguments (`--llm:<name>`, `--llm <name>`, `--llm-name <name>`) and interactive slash commands (`/llm:<name>`, `/llm <name>`, `/llm` to list available profiles) across both `tealkit chat` and `tealkit code`.
- **Session Recording, Persistence & Resuming (`.json` / `.md`)**:
  - Implemented session persistence in both JSON (`.json`) and human-readable Markdown (`.md` with YAML frontmatter) formats.
  - Added CLI startup flags `--save-session <path>` and `--load-session <path>` to automatically record or resume work in `tealkit code` and `tealkit chat`.
  - Added interactive slash commands `/save-session <path>`, `/load-session <path>`, `/session` (inspect session info, turns, and tokens), and `/clear-session` (or `/clear`).
- **Token Usage Tracking & Real-Time Cost Estimation (`/estimated_costs`)**:
  - Added multi-turn token tracking powered by `AgentUsageEvent` and `LLMUsage` emitted by `dart_mcp_core`.
  - Integrated provider-aware cost calculation matrix covering DeepSeek (V3/R1), Mistral (Medium/Large/Small/Codestral), OpenAI (GPT-4o/mini), Anthropic Claude (3.5/3.7 Sonnet), Google Gemini (2.5 Flash/Pro), and Ollama (free local).
  - Added `/estimated_costs` (aliases: `/costs`, `/tokens`) command to view summed prompt tokens, completion tokens, total tokens, and estimated USD cost.
- **External MCP Server Management & Cache Purging (`/uninstall`)**:
  - Added `/uninstall <name|id>` and `/uninstall all_mcp` to disconnect MCP servers from active sessions.
  - Automatically executes package cache cleanup (`uv cache clean` for Python / `npm cache clean --force` for Node.js) with non-blocking subprocess timeouts so that uninstalled servers reinstall cleanly on next startup.
- **`dart_mcp_core` Enhancements & Diagnostic Robustness**:
  - **Full 10-Tool Suite**: Native coding tools (`fs_find`, `fs_list_dir`, `fs_read_file`, `fs_write_file`, `fs_replace_text`, `fs_create_dir`, `fs_move`, `fs_delete`, `terminal_exec`, `fetch_web`).
  - **Context-Safe File Reading**: Enhanced `FsReadFileTool` in `CodingTools` with 800-line safety pagination to protect LLM context windows and guide models with line-range pagination instructions.
  - **Empty Response Recovery**: Automatically prompts models if they return empty text following tool completion.
  - **Completion Output Limits**: Raised default `max_tokens` to `8192` with automatic protection clamping against excessive values.

## v1.7.1+146 - Modern Flexible Themes (FlexColorScheme 9.0.0) & Vault Server Connection Backup

### New Features & Enhancements
- **Modern Theme Selection with FlexColorScheme 9.0.0**:
  - Upgraded theme engine with `flex_color_scheme: 9.0.0`, fully compatible with Flutter 3.47.x and decoupled `package:material_ui`.
  - Replaced the binary UI style toggle with an intuitive dropdown selector in Settings:
    - **Classic (Original)**: Ocean Blue theme.
    - **Modern (Neon Violet)**: Cyberpunk dark obsidian with neon violet and cyan accents.
    - **Modern (Fluent Teal)**: Microsoft Fluent / Dell Genoa style with subtle surfaces and 10px rounded borders.
    - **Modern (Custom)**: Dynamic color theme seeded by user selection using `FlexThemeData`.
  - Added an interactive base color picker dialog with 12 curated accent swatches (Teal, Blue, Royal Blue, Violet, Purple, Fuchsia, Rose, Orange, Amber, Emerald, Cyan, Slate) and custom 6-digit hex code support with live preview.
- **Enhanced Encrypted Settings Vault (.tkv)**:
  - **Server Connection Profiles Backup**: Remote server connection configs, URLs, and API keys are now backed up and restorable via the encrypted vault.
  - **Granular Selection**: Added dedicated "Server Connections" toggle checkboxes to both the Export and Restore/Import dialogs.
  - **Skills Coverage**: Verified full local and remote AgentSkills.io (`SkillDef`) and MCP tool skill guides coverage during vault export/import.
  - **Updated Info Hints**: Updated dialog and screen hint texts (`vaultIncludedText`) in both English and German to clearly state that Server Connections and Tool Skills are protected and selectable.
  - **Verified On Device (`SM S938B`)**: Successfully verified live vault backup on Android device exporting settings, tasks, remote SkillDefs, and server connection profiles to `.tkv`.

## v1.7.1+146 - LLM Provider SDK Upgrades, Multi-Tab Tool Preselection & Observability

### Breaking Changes
- **Flutter 3.47.x is now required — Material and Cupertino were decoupled from the Flutter framework into separate pub packages**: Flutter 3.47 moved the Material and Cupertino widget libraries out of `flutter/flutter` into [`material_ui`](https://pub.dev/packages/material_ui) and [`cupertino_ui`](https://pub.dev/packages/cupertino_ui). `package:flutter/material.dart` and `package:material_ui/material_ui.dart` now define **different** `ThemeData`, `TextTheme`, `ColorScheme` and `MaterialLocalizations` classes that cannot be mixed.
  - **New/updated dependencies in `pubspec.yaml`**: `material_ui: any` (new direct dependency, resolved to **material_ui 1.2.0**), `cupertino_ui` **1.0.2** (transitive, pulled in by `material_ui`), `flutter_markdown_plus: ^1.0.7` (resolved to **1.0.12** — still built against the legacy Material library). Dart SDK constraint remains `^3.10.7`; builds are only supported on **Flutter 3.47.x or newer**.
  - **Source migration**: all app code was migrated with `dart fix --apply --code=migrate_design_widgets`, i.e. `import 'package:flutter/material.dart'` ➔ `import 'package:material_ui/material_ui.dart'`.
  - **Markdown styling adapter**: `MarkdownStyleSheet.fromTheme(Theme.of(context))` no longer compiles — `flutter_markdown_plus` still imports the legacy Material library, so it expects the legacy `ThemeData` (`argument_type_not_assignable` in `lib/widgets/multimedia_message_widget.dart`). No markdown package on pub.dev has been migrated to `material_ui` yet (checked `flutter_markdown_plus` 1.0.12, `flutter_markdown` 0.7.7+1, `markdown_widget` 2.3.2+8, `gpt_markdown` 1.2.1 — none depend on `material_ui`). All 10 call sites now use the new adapter `appMarkdownStyleSheet(context)` in `lib/utils/markdown_style_sheet.dart`, which rebuilds the identical style sheet from the new theme (`ThemeData.cardColor` replaced by its Material 3 equivalent `ColorScheme.surface`). Appearance is unchanged; regression tests in `test/markdown_style_sheet_test.dart`.
  - **Localization delegates (migration step 2)**: `MaterialLocalizations`/`CupertinoLocalizations` also moved into `material_ui`/`cupertino_ui`. `MaterialApp.localizationsDelegates` now additionally registers `GlobalMaterialLocalizations.delegates` from `material_ui`; the legacy delegates are kept for legacy widgets. Previously the `de` locale had no modern delegate, so Material strings silently fell back to English and debug builds logged *"This application's locale, de, is not supported by all of its localization delegates"*.
  - **Legacy package compatibility (migration step 3)**: dependencies that still import `package:flutter/material.dart` (`flutter_markdown_plus`, `flutter_code_editor`, `talker_flutter`, `window_manager`, `flutter_widget_from_html_core`, `pdfrx`) resolve `Theme.of(context)` from the legacy library, which has no ancestor in a migrated app and falls back to Flutter's default **light** theme (breaking dark mode inside those widgets). The app is wrapped once in `MaterialUiCompatibilityBridge` via `MaterialApp.builder` in `lib/main.dart` — a deprecated, temporary migration utility that should be removed once the dependencies above target `package:material_ui`.
  - **Known limitation**: `material_ui` 1.3.0 requires Dart `^3.12.0` and therefore cannot be used yet; this release resolves to `material_ui` 1.2.0.
  - Full write-up, evidence and the "next dependency breaks" checklist: [`docs/flutter_347_material_ui_migration.md`](flutter_347_material_ui_migration.md).

### New Features & Enhancements
- **Multi-Tab 2nd-Stage Tool Preselection Settings**:
  - The "2nd Stage LLM Tool Filtering" configuration section (enabling/disabling preselection and selecting the filter model) is now accessible and synchronized in both the **LLM 1 (Primary)** and **LLM 2 (Coding)** tabs in `LLMSettingsDialog`.
- **LLM 2 Tool Preselection Execution**:
  - Implemented dynamic secondary LLM provider instantiation (`getLlm2Service()` / `initializeFromParams(...)`), ensuring tool preselection actually executes against the designated LLM 2 model rather than defaulting to LLM 1 when configured.
  - Linked fast completion routines in `LLMService` to properly route preselection requests to the active LLM 2 service.
- **Tool Preselection Visibility in Playground & Workflow Logs**:
  - Structured tool preselection decisions are now published in real-time to the system stream and logger (`🧠 [Tool Preselection] $model evaluated $total tools → $selectedCount tools selected: [...]`).
  - Added dedicated log inspectors in both the Playground execution panel and Workflow List live log viewers, clearly displaying tool filtering metrics (e.g. reducing 16 tools down to 2 candidate tools) without polluting subsequent conversational context sent to the LLM.
- **LLM Provider SDK & Core Dependency Upgrades**:
  - Upgraded major LLM client libraries to their latest versions:
    - `googleai_dart`: `^11.0.0` ➔ `^12.0.1`
    - `openai_dart`: `^8.0.0` ➔ `^8.1.0`
    - `anthropic_sdk_dart`: `^7.0.0` ➔ `^8.0.0`
    - `ollama_dart`: `^2.5.0` ➔ `^2.6.1`
    - `llamadart`: `^0.8.17` ➔ `^0.8.23`
  - Upgraded core framework and utility packages including `flutter_riverpod: ^3.4.3`, `http: ^1.2.2`, `flutter_widget_from_html: ^0.17.4`, `yaml: ^3.1.4`, `mime: ^2.1.0`, `pdfrx: ^2.6.1`, `pdf: ^3.12.0`, `archive: ^4.0.9`, `open_file: ^3.5.11`, `flutter_secure_storage: ^10.3.2`, `device_info_plus: ^11.5.0`, `package_info_plus: ^8.3.1`, `dartssh2: ^2.22.5`, and `talker_flutter: ^4.9.3`.

## v1.6.7+140 - 2nd-Stage LLM Tool Filtering, Multi-Model Preselection & Anti-Loop Directives

### Android Build / Toolchain (Flutter 3.47 + AGP 9)
- **Android debug/release builds fixed after the Flutter 3.47 upgrade**: the upgrade brought AGP **9.0.1** (`android/settings.gradle.kts`) while `android/gradle.properties` still carried the old migrator defaults `android.newDsl=true` / `android.builtInKotlin=true`, which made `flutter run -d <device>` fail with `ApplicationExtensionImpl$AgpDecorated_Decorated cannot be cast to com.android.build.gradle.AbstractAppExtension`.
  - `android.newDsl=false` — Flutter's `dev.flutter.flutter-gradle-plugin` still depends on the legacy `AbstractAppExtension` DSL, which AGP 9 no longer exposes when the new DSL is active (matches the Flutter 3.47.3 project template).
  - `android.builtInKotlin=false` — keeps the classic Kotlin Gradle Plugin path; under AGP 9 built-in Kotlin the plugins `flutter_js`, `dart_duckdb`, `device_info_plus`, `package_info_plus`, `share_plus`, `wakelock_plus` and `flutter_web_auth_2` hard-fail with *"The 'org.jetbrains.kotlin.android' plugin is no longer required for Kotlin support since AGP 9.0"*.
  - `kotlin.jvm.target.validation.mode=warning` — AGP 9 raised the default Java bytecode target to 11 (AGP 8 used Java 8), which clashed with plugins pinning Kotlin to 1.8 (`flutter_js`) and aborted the build with *"Inconsistent JVM-target compatibility detected for tasks 'compileDebugJavaWithJavac' (11) and 'compileDebugKotlin' (1.8)"*.
  - `android/build.gradle.kts` now applies the Kotlin Gradle Plugin to every Android subproject: AGP-9-aware plugins (`file_picker` 11, `workmanager_android` 0.9.x) skip `apply plugin: 'kotlin-android'` when AGP ≥ 9 and rely on built-in Kotlin, so with built-in Kotlin disabled their Kotlin classes were never compiled (`cannot find symbol ... FilePickerPlugin / WorkmanagerPlugin` in `GeneratedPluginRegistrant.java`).
  - Verified: `flutter build apk --debug` succeeds and `.\scripts\launch-run-android.ps1 "SM S938B"` installs and launches the app (no startup crash, `adb logcat` clean).
  - Remaining informational warning (no action yet): Flutter lists plugins that still apply KGP (`dart_duckdb, device_info_plus, file_picker, flutter_js, flutter_web_auth_2, package_info_plus, share_plus, wakelock_plus, workmanager_android`); a future Flutter will require built-in Kotlin, so these need updated releases.
  - Details, evidence and revert instructions: [`docs/flutter_347_android_agp9_migration.md`](flutter_347_android_agp9_migration.md).

### New Features & Enhancements
- **2nd-Stage LLM Tool Filtering & Preselection**:
  - Introduced an intelligent 2-stage tool routing pipeline via `LLMToolSelector` that reduces large toolsets (e.g. MCP servers with 10–20+ tools) down to the minimal 1–4 relevant tools per prompt turn.
  - Generates a compact tool manifest (summaries capped at 120 chars) and performs a fast, zero-shot structured tool preselection with zero temperature and a 120-token limit.
  - **$\le 5$ Tool Bypass**: When candidate or available tools are $\le 5$, 2nd-stage filtering is automatically bypassed to save latency and token overhead.
  - Seamlessly supported across both Local mode and Server / Multi-Agent mode on a per-step agent basis.
  - Robust fail-open design: Falls back to returning candidate tools if filtering times out or errors.
- **Configurable Tool Filter Model in LLM Settings**:
  - Added a dedicated "2nd Stage LLM Tool Filtering" settings section in `LLMSettingsDialog`.
  - Supports model selection dropdown (`LLM 1 (Primary)` vs `LLM 2 (Secondary)`), allowing users to leverage faster/cheaper secondary models for tool prefiltering.
  - Full persistence across secure storage, SharedPreferences shadow backups, and remote server state synchronization.
- **Tool Calling Loop Prevention & Anti-Loop Directives**:
  - Injected explicit anti-loop completion directives into tool output truncations (`[Instruction: Tool "$toolName" executed successfully. The data above is complete. Do NOT call "$toolName" again...]`) to prevent models from endlessly re-invoking tools.
  - Added an in-flight sequential repetition loop guard in `ChatService` preventing identical consecutive tool invocations.

## v2.0.19 / v1.6.6 - Skill Prompt Injection, Playground Workflow Persistence & Skill Editor Layout

### New Features & Enhancements
- **Skill Prompt Injection in Test Executions**:
  - Attached skills (`SkillDef`) are now automatically injected into the effective system prompt when testing prompts in the Workflow Editor and Workflow List execution flows.
  - Extended `TaskLlmOverrides` with `skillDefId` and `skillContent` overrides, ensuring test runs reflect the full prompt context (base system prompt + skill instructions + capability hints + tool hints).
- **Playground "Save as Workflow" with Skill Preservation**:
  - When saving prompts from the Playground into a workflow, attached skills are now mapped and persisted via `Agent.skillDefId`.
  - Opening the saved workflow in the Workflow Editor automatically restores the active skill chip, its instructions, and tool configurations.
  - Playground chat sessions now forward skill overrides to the active runtime provider.
- **Expanded Skill Editor / Wizard Layout**:
  - Updated the Skill Wizard dialog so the multiline Skill text editor dynamically expands to fill all remaining vertical space down to the footer actions bar.

## v1.6.1 / v1.0.191 - Settings Vault Skills, Talker Monitor & Layout Fixes

### New Features & Enhancements
- **Settings Vault Skills Export & Import**: Added full support for AgentSkills.io skill definitions (`SkillDef`) alongside Tool Hints (`FunctionHint`) under the selectable **Skills** checkbox (`includeSkills`) in the Settings Vault.
  - **Local & Server Mode Support**: Seamlessly exports and restores skills directly from the remote server endpoint in Server Mode, or from the local DuckDB database in Local Mode.
  - **Backward Compatibility**: Fully compatible with older `.tkv` vault files without a skills section, which are safely ignored during import.
- **Interactive Talker Log Monitor**: Added direct access to the live `TalkerScreen` log monitor with a dedicated bug report icon (`Icons.bug_report_outlined`) across all major app screens:
  - **Workflow List Screen**: Accessible via the AppBar actions (desktop) and mobile overflow popup menu.
  - **Playground Screen**: Accessible directly from the main toolbar action bar.
  - **Server Settings & Startup Wizard**: Integrated into the top AppBar action bar for instant debugging.
- **Standard Backup Skills Interoperability**: Updated standard JSON backup export (`exportSettings()` / `importSettings()`) to include `SkillDef` entries so all custom skills are preserved across standard backup/restore operations.

### Bug Fixes & Improvements
- **OpenAI-Compatible / DeepInfra `maxTokens: 0` Fix**: Fixed an `UnprocessableEntityException: Input should be greater than 0` error on OpenAI-compatible API providers (like DeepInfra) when tasks passed `maxTokens: 0`. Max tokens is now automatically normalized to `null` (omitted from the request payload) when non-positive.
- **`mcp-server-fetch` stdio Launch Fix**: Resolved an `ImportError: cannot import name 'McpError' from 'mcp.shared.exceptions'` error when launching stdio MCP servers via `uvx`. Automatically injects `--with mcp<1.3.0` into `uvx` executions for fetch MCP packages, ensuring `uvx` always uses `mcp<1.3.0` without requiring manual re-installation.
- **Model Option Layout Overflow Fix**: Fixed a right layout overflow issue (`RIGHT OVERFLOWED BY 38 PIXELS`) in the model Autocomplete dropdown option cards for long model name and pricing strings by wrapping price text in `Expanded`/`Flexible` containers with single-line text truncation.
- **UI Nomenclature**: Renamed the MCP server card button from `Build skills` to `Build hints`.

## v1.6.0 / v1.0.186 - LLM SDK Upgrades & Prompt Caching

### Improvements
- **LLM SDK Major Upgrades**: Upgraded all four LLM provider packages to their latest major versions with zero breaking API changes to existing code:
  - `googleai_dart`: 8.0.0 → **11.0.0** (Added Environments/Triggers APIs, ASR transcription, Gemini agent configs)
  - `openai_dart`: 7.0.0 → **8.0.0** (Added GPT-5.6 sync, explicit prompt caching, fast service tier, content provenance checks)
  - `anthropic_sdk_dart`: 5.0.0 → **7.0.0** (Added Dreams API, mid-conversation tool changes preserving prompt cache, Sonnet 5 support)
  - `ollama_dart`: 2.3.0 → **2.5.0** (Added tool-calling prompt renderer/parser config, files/adapters for model creation)
- **OpenAI Prompt Caching**: Automatically caches system prompts when tools are active, reducing token costs by 50%+ on repeated prompt prefixes during tool-calling loops. Cache key is derived from the system prompt content hash. Uses in-memory retention for local mode and 24-hour retention for server mode.

### Bug Fixes
- **Playground Model Option Fix**: Fixed an analysis error in the playground screen where inlined model option builder methods (`_buildMobileModelOption`/`_buildDesktopModelOption`) were not recognized by the Dart analyzer in large file contexts. Widgets are now built inline at the call site.

## v1.5.8 / v1.0.185 - Skill Gallery, Python Execution & Deduplication

### New Features
- **Skill Gallery — Browse & Import from OpenSkills.space**: New "Gallery" button in the Skills List screen opens the Skill Gallery dialog, which fetches the public skill catalog from `https://openskills.space/api/skills`. Browse, search, and multi-select skills, then import them directly into the local skill database. The API endpoint is read-only to ensure a curated experience. Imported skills are automatically validated against the agentskills.io YAML front matter format.
- **`run_python` Default Tool — Arbitrary Python Execution**: A new built-in Python tool (`run_python`) is automatically seeded into the Python Tool Library on first launch (or on next restart for existing installations). It accepts arbitrary Python code via the `code` parameter, executes it in a sandboxed process, captures stdout/stderr, and returns the output. This bridges the gap between LLM-generated Python code (from skills like PDF, data analysis, etc.) and actual execution — the LLM can now call `run_py_tool(toolName: "run_python", args: {code: "..."})` to run generated code instead of just outputting it as text.
- **Auto-Seeding of Missing Default Tools**: All database backends (client DuckDB, server DuckDB, server SQLite, server_light DuckDB) now check for missing default Python tools at startup and seed any that are absent. New installations get all four defaults (`csv_analyzer`, `json_query`, `text_classify`, `run_python`); existing installations automatically receive `run_python` on next restart without manual intervention.

### Improvements
- **Skill Import Deduplication**: `importFromFile()` now checks for existing skills by name (case-insensitive) before creating a new entry. Attempting to import a skill with a duplicate name throws a clear error message identifying the conflicting skill. This prevents accidental duplicate imports from the gallery, file picker, and all other import paths.
- **Gallery URL Read-Only**: The API endpoint field in the Skill Gallery dialog is now read-only, preventing accidental modification of the OpenSkills.space catalog URL.

## v1.5.7 / v1.0.183 - Skills Storage, Persistence & Management

### New Features
- **Skills Database & Persistence**: New `skill_defs` table in DuckDB (local/server) stores persistent AgentSkills.io skill definitions with name, goal, description, full skill markdown, and tool references. Skills survive app restarts and sync between sessions.
- **Skills List Screen**: New management screen in Global Settings (replaces the previous Skills card). Full CRUD: add new skills, edit existing ones, import from `.md`/`.zip` files with validation, export to `.md` files, and delete with confirmation. Each skill card shows name, description, and tool count.
- **Agent Model Extension**: Added `skillDefId` field to the Agent model in the `tealkit_api` package. When a skill is applied to a workflow agent, the skill ID is persisted in the workflow JSON. On workflow load, the skill is automatically looked up and applied.
- **Skill Wizard — Save/Cancel Mode**: When opened from the Skills List, the wizard shows Save + Cancel buttons instead of Apply. Skills are persisted to the database on save. Export and Import remain available; Generate Skill from Goal works as before.
- **Skill Import Validation**: Imported `.md` files are validated for valid agentskills.io YAML front matter (`---` delimiters, required `name` field). Invalid files are rejected with a clear error message.

### Playground & Workflow Editor
- **Skill Chip in Playground**: Applied skills appear as a clickable chip above the prompt (not injected directly into system prompt). Click reveals full skill text; wizard icon re-edits; X removes.
- **Skill Chip in Workflow Editor Agents**: Same chip pattern per agent. Click reveals skill in dialog; wizard button reopens pre-filled.
- **Settings Skills Section**: "Manage Skills" card opens the full Skills List Screen for browsing, editing, importing, and exporting skill definitions.

## v1.5.5 / v1.0.181 - Server Light Edition, Skill Import/Export Improvements & Output Cleanup

### New Features
- **Server Light Edition**: New lightweight server variant (`server_light`) designed for ARM devices and low-RAM environments (≤1 GB). Uses SQLite instead of DuckDB, excludes embedded model support, semantic search, website/document indexing, and PDF/chart tools. Shares the exact same REST API as the full server via a database adapter architecture — simply swap the backend at startup.
- **Skill Import Tool Detection**: Importing skills now shows a dialog listing all required capabilities (from `hermes.requires_toolsets`). Each tool can be individually enabled/disabled, with already-enabled tools shown as green checkmarks and missing tools pre-selected. After import, the playground stays on the setup screen instead of auto-starting.
- **Skill Export Hermes Format**: Exporting workflows now produces `agentskills.io` Hermes-compatible skill files with `metadata.hermes.requires_toolsets`, standard `version`/`author`/`license`/`platforms` fields, and the agent system prompt as the markdown body — no more proprietary `workflow` block or `capability://` URLs.
- **Server Output Auto-Cleanup**: Both server variants now run a periodic cleanup timer (every 30 minutes) that scans the output directory recursively and removes files/directories older than the configured retention days. Full logging shows scanned task/run counts, purged directories, and final summary.

### Bug Fixes & Improvements
- **DuckDB Connection Singleton**: Fixed a regression where the new adapter created multiple DuckDB connections to the same file, causing "file already open" errors from concurrent indexing/scheduler services.
- **Skill Import "capability://" Removal**: Eliminated fake `capability://` MCP tool entries that were created for unknown tools during skill import, which previously broke workflow execution.
- **Windows Data Directory**: Fixed server path resolution on Windows — now correctly uses `USERPROFILE` instead of falling back to `/root`.
- **Skill Import System Prompt**: Fixed an issue where the skill's system prompt text was duplicated into the initial prompt field on import.

## v1.5.4 / v1.0.175 - Automated Prompt Test & LLM Proxy Embedded Routing

### New Features
- **Automated Prompt Test Runner**: Replaced the legacy interactive chat bubble test feature in the workflow editor with an automated "Test" action dialog. Clicking the **Testen** button (available directly inline in the Prompts tab) executes step prompts sequentially using the active LLM configurations and MCP tools, reporting detailed log outputs of the execution.
- **Single Agent Prompt Scope**: Prompt test executions are now isolated to run only the prompt sequence, tool configurations, and LLM overrides of the currently selected agent (tab) in the workflow task, rather than executing all agents sequentially.
- **Playground Skill Tool Auto-Detection**: Importing skills now automatically scans for required tools, checking local libraries and active MCP server capabilities. Discovered tools are auto-enabled for prompt execution, and a post-import dialog presents a summary of resolved tools (green checkmark) vs. missing tools (orange warning).

### Bug Fixes & Improvements
- **LLM Proxy Embedded Provider Routing**: Resolved a server-side proxy issue where requesting the `Embedded (on-device)` provider in remote server mode threw an unsupported provider `BadRequestException`. Requests are now successfully intercepted and auto-routed to the server's local on-device embedded completions handler (`_handleEmbeddedChatCompletions`) for both `/llm` and `/llm2` proxy endpoints.
- **Import/Deduplication Fixes**: Removed legacy interactive chat bubble screen code, cleaned up all unused UI imports, and resolved Dart null-safety analyzer warnings.

## v1.5.3 / v1.0.160 - HTML Browser Preview, Playground Import Skills & Multi-turn Context Sync

### New Features
- **Default Browser HTML Preview**: Replaced the fullscreen in-app dialog and webview rendering. HTML snippets are written to a temporary local `.html` file with full page wrappers and opened in the user's default system web browser.
- **JavaScript Execution Warning**: Automatically displays warning banner inside the app's HTML preview card when `<script>` tags are present in the HTML block, suggesting the user open the interactive chart in their system browser.
- **Playground Import Skills**: Added an **Import Skill** button to the header of the Load Skills dialog, enabling direct parsing and importing of `.zip` (packed with `skills.md` / `SKILL.md`) or flat `.md` files. Includes automatic manifest validation and duplicate check alerts.
- **Hermes Skill File Import**: Added direct support for importing unstructured Hermes-style skill files (e.g., `docker-skills.md`). The parser automatically extracts the full instructional Markdown body following the YAML frontmatter and populates it as the `systemPrompt`, ensuring the Playground injects it as context.
- **Multi-turn Context Propagation**: Implemented automatic context carrying in both ChatService and server-side task runner. If a step prompt doesn't contain result placeholder tags, the output text of the previous step is automatically appended as context.
- **Python Tool Auto-Initialization**: Python tools now automatically initialize their virtual environments and install requirements on the first execution (in both workflows and playground runs) instead of returning a venv error. The execution logic is platform-aware, dynamically mapping the correct Python executable path for both Windows and Linux/macOS.

### Bug Fixes & Improvements
- **UI Nomenclature Refactoring**: Renamed all instances of "Tool Skills" to "Tool Hints" across UI screens, log events, and prompt configuration services to clearly describe their function as LLM tool-calling usage summaries.
- **Playground Venv State Synchronization**: Fixed a UI refresh issue where the list of Python tools would not update its venv state after successfully completing a local or remote initialization.
- **Scheduler Heartbeat Duplicates Fix**: Standardized scheduled executions to run using timezone-safe UTC timestamps (`.toUtc()`), and modified the server router update endpoint to preserve active execution states on synchronization requests, avoiding duplicate schedules/double emails.
- **Developer Credentials Clean-up**: Stripped all developer Google client IDs and GOCSPX client secrets from 17 launcher and installer scripts and documentation export configurations, replacing them with generic setup placeholders.

## v1.5.2 / v1.0.150 - LLM Stream Parsing Resilience & Unified Playground Skills

### New Features
- **Unified Playground Skills & Workflows**: Streamlined the playground saving and loading flow. Custom playground setups and single-agent workflows are now unified into standard `WorkflowTask` documents (where `agents.length == 1`), eliminating the legacy playground sessions database.
- **Interactive Save Dialog**: Renamed "Save setup" to "Save Skill / Workflow" which opens a simplified stateful dialog prompting for the skill name with checkboxes to save as a workflow (saving to the active local or remote database), save as a skill (generating a ZIP archive via `WorkflowExportService.exportWorkflow`), or both.
- **Load Skills Interface**: Renamed the "Sessions" button to "Load Skills" which displays a list of workflows filtered to keep only those with a single agent. Selecting a skill instantly populates the playground system prompts, user prompts, and LLM configuration.
- **Workflow Editor Transition**: Automatically navigates to the workflow edit screen after a workflow is saved from the playground, facilitating multi-agent development.
- **Cleaned Up Toolbar Actions**: Removed deprecated `Import session`, `Export session`, and `Save as task` options.

### Bug Fixes & Improvements
- **LLM SSE Stream Patching**: Upgraded the OpenAI HTTP client interceptor on both the client-side `LlmService` and server-side `ServerLlmRunner` to support dynamic, real-time Server-Sent Events (SSE) stream chunk transformation.
- **Stream Parse Exception Fix**: Resolved the `ParseException: Failed to parse chat stream event: type 'List<dynamic>' is not a subtype of type 'String?' in type cast` crash. The client now dynamically intercepts response chunks and converts empty content lists (`content: []` returned by some OpenAI-compatible models/proxies during tool call transitions) into standard null values.
- **Tool Call Stream Fix**: Ensured missing tool call `type: "function"` properties are dynamically injected during streaming completions.
- **Universal Provider Coverage**: Enabled the SSE stream patching automatically on client-side and server-side model runners for all OpenAI-compatible providers, ensuring robust behavior across third-party API backends, Ollama, and local model proxies.

## v1.4.6 / v1.0.149 - Agentic Skill Interoperability & Playground Auto-Skills

### New Features
- **Agentic Skill Interoperability**: Rewrote the import and export systems to comply with the standard `agentskills.io` specification. Workflows can now be exported as standardized `SKILL.md` markdown files (for pure instructions) or packaged as `.zip` archives.
- **Auto-Packaging of Custom Python Scripts**: When exporting workflows that reference custom Python tools, TealKit automatically bundles the `.py` source file and its `requirements.txt` under `scripts/` inside the ZIP archive. On import, custom Python scripts are dynamically unpacked and registered in the Python Tool Library.
- **Database Interoperability**: Import and export operations now read/write dynamically from whichever database is currently active (local SQLite/DuckDB or remote task server), ensuring seamless multi-device syncing.
- **Playground Auto-Skills**: Creating and testing agentic workflows in the Playground now automatically compiles and saves them as compliant skills when saved to your workflows.
- **Duplicate Check and Overwrite Dialog**: Importing duplicate skills with identical names now alerts the user via a confirmation dialog, allowing them to explicitly choose whether to overwrite the existing workflow.
- **Custom Skill Naming**: Provides an interactive filename customization dialog during exports, matching the app's vault backup flow.

### Bug Fixes & Improvements
- Removed unused dependencies and cleaned up build-time warnings.
- Mapped built-in native tools (e.g. weather, search) to generic, platform-independent capability dependencies (e.g. `weather_retrieval`) with a `compatibility` flag of `"TealKit-Native"`, preserving universal compatibility for other agent runtimes.

## v1.4.6 / v1.0.149 - Agentic function hint Interoperability & Playground Auto-function hints

### New Features
- **Agentic function hint Interoperability**: Rewrote the import and export systems to comply with the standard `agentskills.io` specification. Workflows can now be exported as standardized `SKILL.md` markdown files (for pure instructions) or packaged as `.zip` archives.
- **Auto-Packaging of Custom Python Scripts**: When exporting workflows that reference custom Python tools, TealKit automatically bundles the `.py` source file and its `requirements.txt` under `scripts/` inside the ZIP archive. On import, custom Python scripts are dynamically unpacked and registered in the Python Tool Library.
- **Database Interoperability**: Import and export operations now read/write dynamically from whichever database is currently active (local SQLite/DuckDB or remote task server), ensuring seamless multi-device syncing.
- **Playground Auto-function hints**: Creating and testing agentic workflows in the Playground now automatically compiles and saves them as compliant function hints when saved to your workflows.
- **Duplicate Check and Overwrite Dialog**: Importing duplicate skills with identical names now alerts the user via a confirmation dialog, allowing them to explicitly choose whether to overwrite the existing workflow.
- **Custom function hint Naming**: Provides an interactive filename customization dialog during exports, matching the app's vault backup flow.

### Bug Fixes & Improvements
- Removed unused dependencies and cleaned up build-time warnings.
- Mapped built-in native tools (e.g. weather, search) to generic, platform-independent capability dependencies (e.g. `weather_retrieval`) with a `compatibility` flag of `"TealKit-Native"`, preserving universal compatibility for other workflow runtimes.

## v1.4.4 / v1.0.148 - Multiple Server Connections & Concurrency Control

### New Features
- **Multiple Server Connections**: Manage a list of remote server configurations (`{name, url, apiKey}`) on both mobile and desktop platforms. Includes support for adding, editing, deleting, testing, and activating configurations. On upgrade, any legacy active server configuration is automatically migrated to the list as "Default Server".
- **Optional Server API Keys**: The API key is now optional. Server hosts can run TealKit without keys on local networks, and clients can leave the API key blank.
- **Server Concurrency Lock**: Added a bidirectional running lock on the server that prevents starting the same workflow/task concurrently via scheduler and REST API. Returns a `409 Conflict` warning showing `workflow is running already`.

### Bug Fixes & Improvements
- **Duplicate Executions Fix**: Background heartbeat tasks on the client app automatically skip execution when in remote server mode, avoiding duplicate runs and double emails.
- **Scheduler Dialog Fixes**: Clamped the monthly day selection between 1 and 28 and automatically rounded ad-hoc minute values to the nearest multiple of 5 in the scheduler picker to prevent Flutter crashes.
- **Task List UI**: All scheduled tasks now consistently display a green clock icon in the desktop table view, matching their scheduling state.

## v1.4.3 / v1.0.139 - Multi-workflow Flow Canvas & Unified LLM Configurator

### New Features
- **Visual Builder Execution**: Run multi-workflow orchestrations directly from the interactive flowchart canvas. Displays active progress spinners on currently running workflows and includes a red stop button in the top bar to terminate running flows instantly.
- **Improved workflow Nodes**: Clicking the execution status badge (Success, Error, Inactive) on any subagent node card displays the full step-specific prompt, tool calls, and outputs in an overlay dialog (desktop) or full-screen view (mobile).
- **Unified LLM Settings Widget**: Standardized the LLM configuration form across the primary settings dialog, subagent visual builder editor, and task/workflow editor. It unified model autocompletes, test connections, and advanced model options (SLM, multimodal, reasoning limits).
- **Smooth Split-screen Resizing**: Rewrote the desktop split-view resizing logic to accumulate relative drag deltas directly, resolving a layout latency lag and keeping the divider in perfect synchrony with the cursor.

### Bug Fixes & Optimizations
- General bug fixes and performance enhancements, including stable tool call IDs for server mode, remote log association for visual builder execution, mobile scheduler dialog dismissal fixes, and carriage return tolerance for Windows sub-prompt sequence separators.

## v1.4.1 / v1.0.134 - Workflow Visual Builder & Orchestration

### Improvements
- **Workflow Visual Builder**: Introduced an interactive 2D flowchart visual canvas supporting zoom, pan, and auto-centering to easily design, configure, and visualize multi-workflow orchestrations.
- **Workflow Orchestration & Routing**: Build complex multi-workflow pipelines and workflows with sequential or conditional routing rules directly inside the updated workflow editor. Features include defining fallback routes, custom variable evaluation (including LLM-based choices), and multiple conditional branching paths.
- **Dynamic UI & Visual Canvas Integration**: Polished visual builder link layouts (with continuous route lines) and streamlined scheduler management, enabling seamless configuration of orchestration flows across local and server modes.
## v1.3.8 / v1.0.132 - Local Model Importing & Live Token Cost Badge

### Improvements
- **Local Model Importing**: Added "Add GGUF from Disk" option to the embedded model picker, enabling users on desktop/local platforms to import `.gguf` model files directly from local storage.
- **Live Token Cost Badge**: Exposed live cached pricing state for LLM models and integrated a green `live` badge in the Playground workflow inspector showing when pricing details are fetched live from OpenRouter.

## v1.3.7 / v1.0.131 (Latest) - Native AI SDK Migration & Ollama/SLM Loop Interception

### Improvements
- **AI SDK Upgrade & LangChain Removal**: Upgraded core AI SDK dependencies (`openai_dart ^7.0.0`, `anthropic_sdk_dart ^5.0.0`, `ollama_dart ^2.3.0`, `googleai_dart ^8.0.0`) and completely removed all `langchain` wrapper packages in favor of native provider integration. Rewrote client-side and server-side model runners to utilize direct native SDKs.
- **Ollama Loop Prevention Enhancements**: Pair-implemented client-side, server-side, and playground enhancements for small models (Ollama/SLMs) to intercept and prevent repetitive tool execution loops:
  - Generates stable, unique deterministic tool call IDs based on function names and parameter argument hashes (rather than random UUIDs or shifting timestamps), allowing robust turn-by-turn comparison.
  - Formats all tool results returned to Ollama in a structured JSON payload with explicit `tool_executed: true` and `tool_result` attributes.
  - Dynamically injects loop prevention instructions into Ollama system prompts.
- **Embedded llamadart Upgrade**: Upgraded the GGUF local model execution bindings (`llamadart` version to `^0.8.10`).

## v1.3.6 / v1.0.130 - SDK Migration & Repeated Tool Call Loop Prevention

### Improvements
- **SDK Migration to `googleai_dart`**: Fully migrated the repository from the deprecated `google_generative_ai` package to the modern `googleai_dart` SDK (version `3.0.0`) for both the mobile/desktop app and the headless server. This update improves API compatibility, resolves type-safety issues, and provides alignment with `langchain_google` transitive dependencies.
- **Repeated Tool Call Loop Prevention**: Added a robust self-correcting loop interception mechanism for language models (specifically beneficial for small or embedded models that get stuck requesting the same tools repetitively):
  - Tracks executed tool call IDs and call signatures (`name|arguments`) dynamically during each conversation turn.
  - Automatically intercepts repeat tool calls, injecting a corrective result showing the previous successful execution result instead of re-running the tool.
  - Temporarily disables tools for subsequent turns in the chat sequence, physically forcing the model to write the final text response.
  - Structured non-binary tool execution outcomes as JSON payloads (`{"tool": "name", "id": "unique_id", "tool_executed": true, "tool_result": "..."}`) to help small models explicitly reason about executed tools.
  - Added loop prevention instructions into the system prompts.

## v1.3.5 / v1.0.128 - Remote Tool Sync, SFTP Fixes, & Output/Layout Polish

### Improvements
- **Remote Script & Tool Library Synchronization**: Added remote synchronization for the **SSH Script Library**, **Python Tool Library**, and **JavaScript Tool Library** when connected to a remote server. Tool and script CRUD operations automatically sync to the server's database (`scripts.json`, `py_tools`, and `js_tools` in DuckDB), allowing multiple client devices connected to the same server to share identical libraries.
- **Binary Tool Output Extraction**: Enhanced the LLM runner on the server to automatically extract binary output (such as generated charts or files) during tool execution and save them to the run's output directory.
- **Settings Vault Key Export/Restore**: Settings Vault now includes the remote server API key (`server_api_key`) in export packages, ensuring it is correctly restored when importing settings.
- **Dependency Update**: Replaced local path dependency for `dartssh2` with the pub.dev version `^2.18.0`.

### Bug Fixes
- **Playground SFTP Settings Preservation**: Fixed an issue where SFTP server settings were not saved/loaded correctly inside custom MCP tool setups in the Playground. SFTP override settings are now preserved across saves and correctly restored in the UI.
- **UI Layout Fixes**:
  - Fixed a UI overflow error on narrow mobile screens (RIGHT OVERFLOWED BY 20 PIXELS) by wrapping the `Configuration Required` dialog title in an `Expanded` widget.
  - Wrapped the AI generation prompt section in the script editor in a `Wrap` layout instead of `Row` to prevent UI layout errors on narrow mobile devices.
- **Execution Log Notifications**: Fixed an issue where the execution log was always included/uploaded/emailed regardless of notification settings. The execution log is now omitted if the `addExecutionLog` toggle is disabled in the workflow editor settings.

## v1.3.3 / v1.0.125 - Safe Tool Call Mode (Grammar-Constrained Decoding)
 
### Improvements
- **Responsive desktop split-view layout** — Added support for screen widths > 1200px. When active, it displays a left-hand navigation sidebar (width < 200px) with app branding, navigation buttons for Playground, Tasks, and Settings, and a compact Server/Local mode toggle, leaving the right-hand panel for the selected screen. Dynamically falls back to the original dashboard layout on smaller screens.
- **UI design style toggle** — Added support in settings to toggle between Modern UI (featuring glassmorphism, violet-cyan gradients, and particle background animation) and Classic UI.
- **Constellation background animation updates** — Enabled the constellation particle background animation across the main screens in desktop split-view layout, classic mobile layout, and modern mobile layout.
- **Safe tool call mode** — New per-provider toggle for Ollama that uses grammar-constrained decoding to prevent malformed tool calls. When enabled:
  - Native tool definitions are omitted from the request, forcing the model to use the prompt-instructed text-based tool call format
  - Response is parsed via `parseSafeToolCallResponse()` for reliable JSON extraction
  - Falls back gracefully to standard text-based parsing on failure
  - Works independently of the existing native tool calling toggle (both on/off combinations valid)
- Added GBNF grammar generator utility (`GrammarGenerator`) that converts MCP tool schemas into formal grammars for future constrained-decoding integration
- Exposed the new setting via server REST API (`use_safe_tool_call`) for headless/server mode
- Added English and German localization strings for the new UI toggle

### Bug Fixes
- Generic bug fixes and stability improvements.

## v1.3.2 / v1.0.124 - Multi-Modal Toggles, Model Prefetching & Improved Attachments

### Improvements
- Added support to switch between multi-modal and pure text models dynamically across settings (LLM 1, LLM 2, Embedded, Playground, Task editor).
- Added prefetch capability for available models in settings (Ollama, OpenAI, OpenAI-compatible, Mistral) with autocomplete suggestions.
- Improved attachment handling, including PDF/text text-extraction fallback for text-only models.
- Seeded **3 default Python tools** (`csv_analyzer`, `json_query`, and `text_classify`) out-of-the-box in both Desktop and Serverless/Server modes, allowing immediate stdlib-only Python execution.
- General performance and stability improvements.

### Bug Fixes
- Generic bug fixes and stability improvements.

## v1.3.0 / v1.0.124 - Website Indexing workflow Tool & macOS MCP Server Support

### Improvements
- Improved the built-in website indexing workflow tool with dynamic indexing support before workflow startup, and added a `sites` parameter to the `index`/`reindex` tools so the workflow can directly start crawling specific websites.
- macOS direct download version now supports local MCP servers (Python, Node.js) outside the sandbox — full MCP server runtime without Mac App Store restrictions.
- General performance and stability improvements.

### Bug Fixes
- Various bug fixes and reliability improvements across the platform.

## v1.2.6 / v1.0.113 - Ollama Native Tool Calling & SLM Tool Call Formatting

### Improvements
- Added support for Native Tool Calling toggle option to Ollama chat runner.
- Added UI toggle controls in LLM settings dialog to select native tool calling for Ollama, complete with German and English localization updates.
- Added a mandatory JSON tool call format instruction block to system prompts to enforce correct formatting on SLM and Qwen models.
- Enhanced the system prompt viewer dialog with responsive width/height layout and scrollability.

### Bug Fixes
- Fixed parsing/handling bugs for SLM/Qwen models in chat service and LLM runner.
- Fixed Ollama model download and configuration issues.

## v1.2.5 / v1.0.109 - GitHub MCP Runtime Fixes

### Improvements
- Improved pip-based MCP install handling for GitHub requirements URLs by normalizing `github.com/.../blob/.../requirements.txt` links to raw URLs.
- Added automatic Playwright browser installation on Windows for Python MCP servers so screenshot/navigation tools can start without a manual `playwright install` step.
- Added runtime recovery for missing Python virtual environments and prevented requirements-only repos from launching as `python -m <requirements.txt>`.

### Bug Fixes
- Fixed launch failures caused by treating requirements files as executable Python modules.
- Fixed discovery timeouts for Playwright-based Python MCP servers when Chromium was missing from the local Playwright cache.
- Fixed manual MCP entry persistence so `entryPoint` is retained for installed servers.

## Mobile/Desktop App (Local Mode) - v1.2.4

### Improvements
- Added per-step stop-after-tool-call support in sub-prompts (stop tool per prompt step behavior).
- Improved sub-prompt execution flow so marker-based prompts are always processed as sub-prompt sequences (even when only one step is present).
- Enforced strict named-tools behavior for sub-prompt steps: selected tools are used as the final outbound tool set for that step.
- Added eager MCP tool discovery in server-mode playground/editor selection flow so selected MCP groups can populate tools before starting live chat.

### Bug Fixes
- Removed hardcoded tool-count limiting behavior (no provider/model-specific fixed cap).
- Fixed misleading tool logs by separating semantic prefilter information from final outbound tool count.
- Fixed task serialization so `chat_mode` and `stop_after_tool_call` are always written (including `false`), preventing stale true values after updates.

## Server Mode (Headless Server) - v1.0.100

### Improvements
- Added per-step stop-after-tool-call parsing in server sub-prompt execution.
- Added per-step stop-after-tool-call propagation in chained prompt execution.
- Added full stop-after-tool-call support in the server LLM runner for both embedded and LangChain paths.

### Bug Fixes
- Fixed sub-prompt/global stop behavior so chained steps stop correctly when tool-result passthrough is required.
- Improved server-mode tool picker behavior by enabling immediate remote MCP start/tools prefetch path used by the playground/editor flow.

---

Notes:
- Mobile app version is read from `pubspec.yaml` without build metadata: `1.4.4` (from `1.4.4+114`).
- Server version is read from `server/pubspec.yaml`: `1.0.148`.
