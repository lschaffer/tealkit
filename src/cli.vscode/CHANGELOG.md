# Changelog - TealKit Coder for VS Code (`tealkit-vscode`)

All notable changes to the TealKit Coder extension will be documented in this file.

## 0.1.41

- **Bundled `tealkit_cli` `1.4.34` (`dart_mcp_core: ^2.0.1`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.34` with reactive `context_length_exceeded` auto-compaction & retry recovery for Hypura, OpenAI, Anthropic, Gemini, Ollama, and `llama.cpp` servers.

## 0.1.40

- **Bundled `tealkit_cli` `1.4.33` (`dart_mcp_core: ^2.0.0`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.33` with `dart_mcp_core ^2.0.0` and major AI provider SDK upgrades (`openai_dart ^15.0.0+1`, `anthropic_sdk_dart ^12.0.0+1`, `googleai_dart ^15.0.0+1`, `ollama_dart ^6.0.0+1`).

## 0.1.39

- **Bundled `tealkit_cli` `1.4.32` (`dart_mcp_core: ^1.5.35`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.32` with `dart_mcp_core ^1.5.35`, `dartssh2 ^4.6.0`, `archive ^4.8.3`, `image ^4.15.1`, and `sqlite3 ^3.9.4`.

## 0.1.38

- **Antigravity-Style Prompt Queue & Mid-Turn Steering (Both TealKit & Claude Code Engines)**:
  - Chat composer and attachments stay active while an agent turn is running; shows **`+ Queue`** next to **`⏹ Stop`** so `Ctrl+Enter` or clicking `+ Queue` appends follow-up prompts to the queue instead of cancelling the active run.
  - Added a compact **Prompt Queue Tray** above the input box with per-item controls: **`→` Send Now (Steer)** to inject immediately into the working engine (`stream-json` mid-turn `user` injection for Claude Code; `action: 'steer'` for TealKit CLI), **`↑` / `↓` Reorder**, **`✕` Remove**, and **`Clear`**.
  - Automatically drains the next queued prompt when a turn finishes normally while preserving remaining queued prompts if you click **Stop**.
- **Bundled `tealkit_cli` `1.4.31` (`dart_mcp_core: ^1.5.34`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.31` with mid-turn steering (`action: 'steer'`).

## 0.1.37

- **Windows Claude Code CLI Path & `.cmd` Quoting Fixes**:
  - Fixed launching Windows `.cmd`/`.bat` wrappers located in paths containing spaces (such as `C:\Program Files\nodejs\claude.cmd`) via explicit `ComSpec` `/d /s /c` quoting (`windowsVerbatimArguments: true`) instead of Node's unquoted `shell: true`, eliminating `"C:\Program" is not recognized` startup failures.
  - Fixed `ENOENT` errors when a folder path (e.g. `C:\Program Files\nodejs` or `...\nvm\v26.12.1`) is configured as `Claude CLI Executable Path`: automatically resolves `claude.exe` / `claude.cmd` / `claude.bat` inside configured directories, strips surrounding quotes, prefers native `claude.exe` when available, and checks `%NVM_SYMLINK%` & `%ProgramFiles%\nodejs`.
- **Interactive Missing-CLI Install Prompt & `AskUserQuestion` Safeguard**:
  - Added `findNpmCliPath()` detection and an interactive VS Code warning popup + **`⬇ Install Claude CLI`** action button on `CLAUDE_NOT_FOUND`: offers one-click `npm install -g @anthropic-ai/claude-code` in an integrated terminal when `npm` is detected, or clear native/Node.js setup instructions when `npm` is absent.
  - Guarded `respondPermission()` so Claude Code's `AskUserQuestion` tool never receives `updatedPermissions` auto-allow rules even if `always` is passed.
- **Bundled `tealkit_cli` `1.4.30` (`dart_mcp_core: ^1.5.33`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.30`.

## 0.1.36

- **Bundled `tealkit_cli` `1.4.29` (`dart_mcp_core: ^1.5.31`)**:
  - Refreshed the bundled native `tealkit.exe` engine to `1.4.29` with deterministic tool/schema ordering for Hypura / `llama.cpp` Disk KV prefix caching, SSE keep-alive cold-prefill timeout resilience, and live `[Hypura]` prefill progress streaming.

## 0.1.35

- **Claude Code Background Task Detection, Live Status Bar & Host Notifications**:
  - Parses Claude Code `stream-json` `system` lifecycle events (`task_started`, `task_progress`, `task_notification`) as well as synthetic `<task-notification>` XML blocks (deduplicated by `task_id`).
  - Displays a live **Background Tasks Running** bar above the input box (plus VS Code status bar spinner `Claude: N bg task(s)`) even while the main chat turn is `Ready`.
  - Renders a completion card (`✅ Completed` / `❌ Failed` / `⏹ Stopped`) with summary, **`▶ Continue with Results`** button, and **`📄 Open Output`** link, and fires a native VS Code notification toast (`Focus TealKit` / `Continue`).
  - Adds **`Auto-continue when background tasks finish while idle`** (`tealkit.claudeAutoContinueBackgroundTasks`, default `true`) with a 2.5s grace window so Claude Code automatically resumes after all background agents/shells finish without duplicating turns when Claude wakes up on its own.
- **Automatic Windows Git Bash Detection for Claude Code**:
  - Automatically sets `CLAUDE_CODE_GIT_BASH_PATH` on Windows when unset (skipping WSL `System32\bash.exe`) so Claude Code's `Bash` tool works reliably alongside `PowerShell`.

## 0.1.34

### Dual-Engine Switcher: `🦆 TealKit` ⇄ `✦ Claude Code`

- **Instant Engine Switcher in Header & Command Palette**:
  - Switch at any time between the bundled **🦆 TealKit CLI** engine and your locally installed **✦ Claude Code CLI** (`claude -p --input-format stream-json --output-format stream-json`) from the header dropdown or **`TealKit: Switch Agent Engine`**, while keeping each engine's session preserved independently.
- **Dynamic Claude Model & Per-Model Reasoning Effort (`--effort`) Selector**:
  - Sends the `initialize` control handshake to discover live versioned Claude models (`value`, `displayName`, `supportsEffort`, `supportedEffortLevels`), populates the shared **Model** dropdown, and shows a per-model **Reasoning Effort** dropdown (automatically hidden for models without effort support such as Haiku).
- **Strict UI Filtering, Interactive Approvals & Structured Questions in Claude Code Mode**:
  - Automatically hides incompatible TealKit-only tabs (`LLMs`, `MCP Tools`, `Web Search`, `Skills`, `Memory`, `Server`, `.env`), the attached-skills bar, TealKit session history button, and `RAG` mode while Claude Code is active, showing only Claude-compatible controls (`Claude CLI Path`, `--permission-mode` including `default`, `auto`, `acceptEdits`, `plan`, default `--effort`, one-click **`🔑 Sign in (claude auth login)`**, and a quick button to open `~/.claude/settings.json`).
  - Passes `--permission-prompt-tool stdio` to bridge `control_request` (`can_use_tool`) permission prompts directly into TealKit's interactive approval modal (`control_response` with Claude's native `permission_suggestions`), and renders Claude's structured **`AskUserQuestion`** tool as clickable radio/checkbox option cards with custom answer support.
- **Native Localhost IDE WebSocket + MCP Bridge (Phase 2)**:
  - Starts a strictly localhost-only (`127.0.0.1`) authenticated WebSocket + MCP JSON-RPC 2.0 server (`~/.claude/ide/<port>.lock`, `x-claude-code-ide-authorization`, `--ide` + `CLAUDE_CODE_SSE_PORT`) when **✦ Claude Code** is active, exposing native `openDiff` (`FILE_SAVED` / `DIFF_REJECTED`), `openFile`, `getCurrentSelection` / `getLatestSelection`, `getOpenEditors`, `getWorkspaceFolders`, `getDiagnostics`, and live `selection_changed` editor notifications.
- **Claude Usage Quota, Session History (`🕒`), Multi-Folder `--add-dir` & Permission Rules**:
  - Parses live `rate_limit_event` windows to display a compact header quota badge (`⚡ 5h: X% · HH:MM`) and full 5-hour / 7-day progress bars in Claude Settings.
  - Enables the **`🕒` Session History** modal in Claude Code mode to list, inspect, delete, and `--resume` workspace transcripts from `~/.claude/projects/`.
  - Auto-forwards multi-root VS Code folders plus user-configured **Additional Allowed Directories (`--add-dir`)**, adds an optional **"Use TealKit MCP Servers (`mcp.yaml`) in Claude Code (`--mcp-config`)"** toggle with `.env` expansion, adds a **Permission Rules (`Allow` / `Ask` / `Deny`)** editor backed by `.claude/settings.local.json`, and adds **`🗜 /compact`** and **`📄 CLAUDE.md`** shortcuts.

### TealKit Workspace Scoping, Scratch Dir & Windows Git Bash (`tealkit_cli` 1.4.28)

- **Allowed Workspace Folders & Outside-Workspace Policy (`allowed_folders`, `outside_workspace_access`)**:
  - Configure additional folders outside the active workspace in TealKit Settings (with `📂 Browse` picker and per-folder **Write** toggle) plus an outside-workspace policy (`ask` / `deny` / `allow`), enforced live by `tealkit_cli` 1.4.28.
- **Temporary / Scratch Directory Outside Git (`temp_dir`)**:
  - Configurable scratch directory (default `C:\temp\tealkit` on Windows, `/tmp/tealkit` on macOS/Linux) automatically whitelisted Read & Write and injected into the system prompt so scratch scripts/logs stay out of Git.
- **Auto-Detect Git Bash on Windows & Delete Approval Toggle**:
  - Automatically defaults `agent.terminal_shell` to `git-bash` on Windows when Git Bash is detected on `PATH` (falling back to `powershell`), with shell autocomplete presets (`auto`, `git-bash`, `powershell`, `pwsh`, `cmd`, `bash`, `zsh`, `sh`) and a dedicated `permissions.auto_approve_delete` checkbox.
- **Multi-Root Auto-Forwarding, Granular Permission Rules, Lifecycle Hooks, `ask_user_question` & Per-Turn Rewind**:
  - Automatically forwards all open VS Code multi-root workspace folders to `tealkit_cli` (`set_extra_workspace_dirs`).
  - Adds **Granular Permission Rules (`Allow` / `Ask` / `Deny`)** and **Lifecycle Hooks (`PreToolUse` / `PostToolUse`)** editors in TealKit Settings, built-in `ask_user_question` interactive cards for TealKit's own engine, merged `AGENTS.md` / `CLAUDE.md` auto-loading, and one-click **`↩ Rewind`** buttons on user turns to roll back both edited files and conversation history.

## 0.1.33

### Remove Legacy Duplicate-Signature Tool Strip (`tealkit_cli` 1.4.27, `dart_mcp_core` 1.5.29)

- **Bundled `tealkit_cli` 1.4.27 (`dart_mcp_core` 1.5.29)**:
  - Removes the legacy single-repeat `hasDuplicateSignature` short-circuit that stripped tools after normal file re-reads (`fs_read_file`) or repeated `git status` / test commands, relying on `ToolLoopGuard` for true consecutive infinite loops.

## 0.1.32

### Refined Human-in-the-Loop Policy & Separate `delete` Risk (`tealkit_cli` 1.4.26, `dart_mcp_core` 1.5.28)

- **Bundled `tealkit_cli` 1.4.26 (`dart_mcp_core` 1.5.28)**:
  - Separates destructive file deletion (`ToolRiskLevel.delete`) from normal file writes/edits (`ToolRiskLevel.write`) with dedicated `auto_approve_delete` (default `false`) in CLI & RPC permission handling, backed by `dart_mcp_core`'s `ToolPermissionPolicy` and workspace-scoped `PermissionMode`.

## 0.1.31

### Reasoning Exhaustion Recovery & `enable_thinking: false` (`tealkit_cli` 1.4.25, `dart_mcp_core` 1.5.27)

- **Bundled `tealkit_cli` 1.4.25 (`dart_mcp_core` 1.5.27)**:
  - Detects `finish_reason: "length"` / `"max_tokens"` when reasoning models (e.g. GLM-5.3) exhaust output tokens during internal reasoning, stops redundant double-calls during streaming, logs an actionable truncation warning, and performs one automatic nudge retry before surfacing a clear truncation message.
  - Sends `chat_template_kwargs: {"enable_thinking": false}` on OpenAI-compatible providers when `reasoning_effort` is set to `none`.

## 0.1.30

### Anthropic Session Sanitization & `[tool call]` Fallback (`tealkit_cli` 1.4.24, `dart_mcp_core` 1.5.26)

- **Bundled `tealkit_cli` 1.4.24 (`dart_mcp_core` 1.5.26)**:
  - Fixes Anthropic HTTP 400 (`unexpected tool_use_id`) errors when resuming or switching models mid-session.
  - Automatically recognizes and executes `[tool call] <name>({...})` textual tool calls (with early stream termination on `})`) and replaces bracketed tool-call history formatting with neutral prose in `ContextCompressor` / `RetrieveMemoryTool` to stop imitation drift on long sessions and local `llama.cpp` models.

## 0.1.29

### New `.env` Variables Editor Tab

- **🔑 `.env` Tab**:
  - Added a dedicated **🔑 `.env`** tab next to **Settings** for viewing, editing, reloading, and saving `~/.tealkitcoder/.env` directly inside VS Code so `${...}` API key placeholders can be updated without leaving the IDE.

## 0.1.28

### Fix `${ENV_VAR}` & `.env` API Key Resolution in Load Models / Test API

- **Resolved `HTTP 401` on `Load Models` & `Test API`**:
  - Added `resolveApiKey` in `ChatViewProvider` to expand `${VAR_NAME}` placeholders and load fallback provider keys from `~/.tealkitcoder/.env`, `<workspace>/.tealkit/.env`, `<workspace>/.env`, and OS environment variables before calling `fetchProviderModelsList` / `testLlmApiConnection`.

## 0.1.27

### Synchronized Release (`tealkit_cli` 1.4.23)

- **Bundled `tealkit_cli` 1.4.23**:
  - Rebuilt and synchronized with TealKit `v3.0.7` (`flutter_ui_mcp_core: ^1.5.30`, `dart_mcp_core: ^1.5.24`).

## 0.1.26

### Provider Default Base URLs, Provider-Switch Reset & `tealkit_cli` 1.4.22 (`dart_mcp_core` 1.5.24)

- **LLM Profile Editor — Default URL by Provider & Clean Reset on Switch**:
  - Auto-fills canonical Base Endpoint URLs when switching providers (`OpenAI`: `https://api.openai.com/v1`, `Anthropic Claude`: `https://api.anthropic.com`, `Google Gemini`: `https://generativelanguage.googleapis.com/v1beta`, `Hetzner AI`, `Melious AI`, `Mistral AI`, `DeepSeek`, `Groq`) and clears Base URL, Model ID, model suggestions, and status for `Ollama` / `OpenAI-compatible` / `Custom`.
  - Updated **Load Models** and **Test API Connection** to support Google Gemini (`x-goog-api-key`) and Anthropic Claude (`x-api-key` + `anthropic-version: 2023-06-01` + `/v1` normalization).
- **Bundled `tealkit_cli` 1.4.22 (`dart_mcp_core` 1.5.24)**:
  - Non-blocking isolate-backed `fs_grep` & `fs_find` with pre-descent directory pruning, Anthropic/OpenAI/Gemini provider fixes, multimodal `ChatMessage.parts` forwarding, and `openai_dart` `^14.0.0`.

## 0.1.25

### Early Stream Stop for Local `llama.cpp` Textual Tool Calls (`tealkit_cli` 1.4.21, `dart_mcp_core` 1.5.23)

- **Bundled `tealkit_cli` 1.4.21 (`dart_mcp_core` 1.5.23)**:
  - Immediately stops SSE streaming as soon as a valid, complete textual tool call (e.g. Qwen2.5-Coder 14B fenced JSON or `<tool_call>` XML/JSON) finishes mid-stream, eliminating multi-minute rambling before tool execution.
- **Shared WebView Bridge (`ideBridge.js`)**:
  - Added `media/ideBridge.js` enabling 100% shared WebView UI between VS Code and the new Visual Studio 2022/2026 extension (`cli.vs`).

## 0.1.24

### Local `llama.cpp` Tool Calling for Qwen3-Coder, Qwen2.5-Coder 14B, Gemma4 12B & OmniCoder (`tealkit_cli` 1.4.20, `dart_mcp_core` 1.5.22)

- **Bundled `tealkit_cli` 1.4.20 (`dart_mcp_core` 1.5.22)**:
  - Fixed Qwen3-Coder / Gemma4 `"The model returned an empty response."` caused by empty `id`/`name` strings in subsequent streaming `delta.tool_calls` chunks.
  - Added strict tool-name-validated textual tool-call fallback for Qwen2.5-Coder fenced JSON, `<tool_call>` JSON/XML (OmniCoder), and Gemma4 tool syntax, plus SSE line buffering and double-encoded arguments decoding.
  - Upgraded core dependencies (`http 1.7.0`, `sqlite3 3.9.3`, `dartssh2 4.3.0`, `archive 4.7.1`).

## 0.1.23

### Session Overwrite Protection, Head+Tail Reload, Instant Memory Sync & Max Output Tokens (`tealkit_cli` 1.4.19)

- **LLM Profile Editor — Max Output Tokens (`0 = provider default`)**:
  - Renamed `Max Tokens` to **Max Output Tokens**, lowered `min` from `256` to `0`, defaulted new profiles to `0` (`0 = provider/model default`, omitting `max_tokens` for OpenAI-compatible/llama.cpp/Mistral/Gemini/Ollama; Anthropic Claude falls back to `4096`), and added a descriptive tooltip.
- **Bundled `tealkit_cli` 1.4.19**:
  - Atomic session writes + corrupted JSON recovery + shrink-protection guard preventing disconnects/retries from overwriting larger session files.
  - Turn-safe **Head + Tail** fast session reloading (preserving original full session files on disk when trimmed).
  - Immediate `.tealkit/memory/<archiveId>.json` persistence + `memory_archived` event on context compression so the **Memory** tab updates right away.

## 0.1.22

### Per-File Episodic Memory Delete (`tealkit_cli` 1.4.18)

- **Memory Tab — Delete Individual Archive Files**:
  - Added a **`🗑 Delete`** button on every episodic memory archive card (with modal confirmation and safe path validation inside `.tealkit/memory/` and `.tealkitcoder/memory/`) so you can remove individual memory files instead of clearing all.
  - Added `rawMessages` turn-count fallback for seamless compatibility with archives written by TealKit Desktop App.
- **Bundled `tealkit_cli` 1.4.18**:
  - Rebuilt bundled `tealkit.exe` and `sqlite3.dll`.

## 0.1.21

### Dedicated EU Sovereign Providers — Hetzner AI & Melious AI (`tealkit_cli` 1.4.17)

- **LLM Profile Editor — EU-First Provider List (`🇪🇺 Hetzner AI`, `🇪🇺 Melious AI`, `🇪🇺 Mistral AI`)**:
  - Added dedicated **`🇪🇺 Hetzner AI (EU)`** (`https://inference.hetzner.com/v1`) and **`🇪🇺 Melious AI (EU)`** (`https://api.melious.ai/v1`) providers at the top of the provider selector (followed by `🇪🇺 Mistral AI (EU)`, `OpenAI-compatible`, `Google Gemini`, `OpenAI`, `Anthropic Claude`, `Ollama`, etc.), with auto-filled endpoints, live model fetching, and API connection testing.
- **Bundled `tealkit_cli` 1.4.17**:
  - Rebuilt bundled `tealkit.exe` with native `hetzner` & `melious` provider resolution and `sqlite3.dll`.

## 0.1.20

### Session Retention, Safe Reload Limits & Memory Compression Fixes (`tealkit_cli` 1.4.16, `dart_mcp_core` 1.5.21)

- **Settings — Max Session Files & Max Reload Messages**:
  - Added **Max Session Files (`1–100`, default `10`)** and **Max Reload Messages (`10–500`, default `100`)** under *Execution & Session Limits*, persisted to `config.yaml` (`session.max_files` and `session.max_reload_messages`).
- **Bundled `tealkit_cli` 1.4.16 (`dart_mcp_core` 1.5.21)**:
  - Automatically prunes the oldest session files once `max_files` is exceeded and trims reloaded sessions cleanly to a safe user-turn tail window.
  - Fixes the `RetrieveMemoryTool` exponential context explosion (HTTP 413), eliminates `0 turns archived` compression loops, and caps episodic memory archive retention.

## 0.1.19

### Configurable Terminal Shell, Built-In `fs_grep` & Mid-Stream Stall Recovery (`tealkit_cli` 1.4.15, `dart_mcp_core` 1.5.20)

- **Settings — Default Terminal Shell (`agent.terminal_shell`)**:
  - Added an editable **Default Terminal Shell** input in the **Settings** tab (persisted to `config.yaml` and hot-reloaded into `terminal_exec`; defaults to `powershell` on Windows, `zsh` on macOS, `bash` on Linux, supporting `pwsh`, `cmd`, `git-bash`, `sh`, or custom paths).
- **Bundled `tealkit_cli` 1.4.15 (`dart_mcp_core` 1.5.20)**:
  - Includes the pure-Dart **`fs_grep`** content-search tool, 45s mid-stream inter-chunk stall auto-retry, and strict Jinja role-alternation sanitization for local `llama.cpp` models.

## 0.1.18

### Reasoning Effort Setting & Bundled `tealkit_cli` 1.4.14 (`dart_mcp_core` 1.5.18)

- **LLM Profile Editor — Reasoning Effort**:
  - Added a **Reasoning Effort** dropdown (`Default (Auto)`, `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`) in the LLM Profile modal next to **Thinking / Reasoning Mode**, persisted as `reasoning_effort` in `llm.yaml` and shown on profile cards.
- **Bundled `tealkit_cli` 1.4.14 (`dart_mcp_core` 1.5.18)**:
  - Rebuilt bundled `tealkit.exe` with `dart_mcp_core 1.5.18` and full `reasoning_effort` + `timeout_seconds` support.

## 0.1.17

### Resilient Streaming & HTTP Inactivity Auto-Retry (`tealkit_cli` 1.4.13, `dart_mcp_core` 1.5.17)

- **Bundled `tealkit_cli` 1.4.13 (`dart_mcp_core` 1.5.17)**:
  - Rebuilt bundled `tealkit.exe` with resilient HTTP/SSE inactivity auto-retry, abrupt/truncated stream detection (so mid-stream provider drops retry cleanly instead of finishing with 1–3 word fragments), and throttled reasoning/tool-call progress heartbeats.

## 0.1.16

### Packaging Fix (`yaml` Runtime Dependency)

- Fixed `Error: Cannot find module 'yaml'` on activation by bundling production `node_modules` (`yaml`) in the VSIX package.

## 0.1.15

### Live Agent Status Indicator, Send/Stop Toggle, Stall Detection & Bundled `tealkit_cli` 1.4.12 (`dart_mcp_core` 1.5.17)

- **Clear Running / Approval / Ready / Disconnected State**:
  - Top-right status badge now dynamically reflects **`Ready`**, **`Working...`** (pulsing amber), **`Approval Needed`** (orange), and **`Disconnected`** (red on `process_closed`, stopping any stale spinner and offering a one-click **Restart Agent** button).
  - The **`Send ↵`** button transforms into a red **`⏹ Stop`** button while a turn is active so it is immediately obvious whether the agent is running or waiting for input.
- **Per-Step Elapsed Timer & Provider Stall Warning**:
  - Activity bar updates live on streaming chunks, completed tools, context compression (`Context compressed — resuming agent...`), and tool approval prompts, displaying both **step elapsed** and **total turn elapsed** time.
  - Highlights with a warning (`⚠️ ... — waiting on LLM provider`) if no RPC event arrives for >90s during an active step.
- **One-Click `▶ Continue` Chip**:
  - Automatically adds a **`▶ Continue`** button next to `Copy` / `Export` when a response ends with a very short or unterminated fragment (e.g. mid-stream provider drop).
- **Bundled `tealkit_cli` 1.4.12 (`dart_mcp_core` 1.5.17)**:
  - Rebuilt bundled `tealkit.exe` against the updated `dart_mcp_core 1.5.17` package.

## 0.1.14

### Reliable Session Auto-Save (`tealkit_cli` 1.4.11) & Markdown/Text Response Export

- **Bundled `tealkit_cli` 1.4.11**:
  - Fixed missing session files on long multi-tool turns or mid-turn `llama.cpp` context overflows: `TealKitRpcEngine` now checkpoints `.tealkit/sessions/tealkitcoder_<id>.json` every 5 tool calls, flushes `AgentFinalResultEvent` cleanly, and guarantees writing the session file in `finally`.
- **Export Assistant Responses (`.md` / `.txt`)**:
  - Added an **Export** button next to **Copy** on every assistant message bubble (preserving raw Markdown) that opens VS Code's native Save dialog with **Markdown (`*.md`)** and **Plain Text (`*.txt`)** filters plus a one-click **Open File** action.

## 0.1.13

### Bundled `tealkit_cli` 1.4.10 — Built-In `generate_image` & GitHub REST API (`github_*`) Tools

- **Bundled `tealkit_cli` 1.4.10**:
  - Added built-in **`generate_image`** (`GenerateImageTool` from `dart_mcp_core` 1.5.15) and 16 pure-Dart **GitHub REST API v3** tools (`github_*`) into the bundled `tealkit.exe` RPC engine (configured via `GITHUB_TOKEN` in `.env` or environment variables).

## 0.1.12

### Context Compression Fix, Persistent Episodic Memory & UI Polish

- **Bundled `tealkit_cli` 1.4.9 (`dart_mcp_core` 1.5.15)**:
  - Fixed infinite `ContextCompressor` thrashing loop on large refactoring tasks (1-turn archival loops that failed to reduce token count) and raised default non-SLM compression threshold to `64,000` tokens.
  - Persisted `MemoryArchive` blocks to `.tealkit/episodic_memory.json` so `retrieve_memory` remains available after restarting VS Code or resuming a session.
- **Memory Tab & File Update Card Polish**:
  - Fixed `#saved-sessions-list` scrolling (`overflow-y: auto; flex-shrink: 0;`) in the **Memory** tab so saved session cards no longer overlap the **Archived Episodic Memories** section.
  - Simplified post-write diff cards to display `File updated:` with **Review Diff** and **Dismiss** actions cleanly without duplicating pre-approval buttons.

## 0.1.11

### Lean CLI Binary Without `llamadart` Native Binaries

- **Bundled Lean `tealkit.exe` (14.25 MB, down from 17.82 MB)**:
  - Switched `cli/pubspec.yaml` to `third_party/llamadart_stub` so the bundled CLI drops all 20 unused `llamadart` / `ggml` / `litert_lm` / `webgpu_dawn` native dependencies while keeping full `sqlite3` + FTS5 RAG support.

## 0.1.10

### Session Token & Cost Top-Bar, Diff Preview Fixes, LLM Delete/Rename & Clean `~/.tealkitcoder`
- **Top-Bar Session Token Counter & Estimated Cost (`#tokens-badge`)**:
  - Added live session token usage (`tok`) and estimated USD cost (`$...` when model pricing is available) directly in the top header bar, with a detailed hover tooltip showing input/output breakdown and active pricing rate. Resets automatically on new/cleared sessions.
- **Fixed LLM Profile Delete & Rename (and All Webview Delete Confirmations)**:
  - Replaced blocked VS Code webview `window.confirm()` / `window.alert()` calls with native VS Code modal confirmation dialogs (`showWarningMessage(..., { modal: true })`) across LLM profiles, MCP servers, Server profiles, and saved sessions so **Delete** works reliably.
  - Fixed editing and renaming an LLM profile to update the profile in-place (by trimmed original name and index) without inserting a duplicate entry, and immediately reloads `llm.yaml` in the active RPC engine.
- **Fixed "Show Diff" / "Review Diff" on File Write Operations**:
  - Bundled `tealkit_cli` v1.4.8 captures pre-write file snapshots and proposed diff previews (`path`, `original`, `modified`) before `fs_write_file` and `fs_replace_text` execution.
  - Added a working **🔀 Show Diff** button directly on file-write approval cards (`permission_request`) and fixed post-write **Review Diff** (`review_diff`) so VS Code's side-by-side diff editor opens reliably even for new files or fallback parameters.
- **Fixed `~/.tealkitcoder` Workspace YAML Pollution (`tealkit_cli` v1.4.8)**:
  - Restricted initial `~/.tealkitcoder` template seeding in `GlobalConfigLocator` to an explicit allowlist of TealKit config files so unrelated workspace YAML files (`pubspec.yaml`, `l10n.yaml`, `melos.yaml`, `analysis_options.yaml`, `devtools_options.yaml`) are never copied into `~/.tealkitcoder/`.

## 0.1.9

### Bundled CLI Engine Upgrade (`tealkit_cli` 1.4.7, `dart_mcp_core` 1.5.13, `llamadart` 0.20.0, `sqlite3` 3.9.1)
- **Fixed Strict Jinja System Message Ordering on Local `llama.cpp` / Qwen 3.8 (`dart_mcp_core` 1.5.13)**:
  - Rebuilt bundled `tealkit.exe` with `dart_mcp_core: ^1.5.13` so mid-conversation system/compression messages no longer trigger HTTP 500 `Jinja Exception: System message must be at the beginning` errors on `llama.cpp` / Qwen 3.8 servers.
- **Native SQLite 3.9.1 Asset & `llamadart` 0.20.0**:
  - Updated bundled `tealkit.exe` to `llamadart: ^0.20.0` and `sqlite3: ^3.9.1` (bundling `lib/sqlite3.dll` alongside `bin/tealkit.exe` for out-of-the-box FTS5 RAG support).

## 0.1.8

### Web Search Configuration Tab & Built-in `web_fetch` Preconfigured Tool
- **Dedicated `🔍 Web Search` Tab (`web_search.yaml`)**:
  - Added a **🔍 Web Search** configuration tab to configure `provider` (`duckduckgo`, `serpapi`, `serper`, `auto`), `api_key` (including `${SERP_API_KEY}` placeholders with visibility toggle), `max_results`, and an **📄 Open** shortcut for `web_search.yaml`.
  - Auto-refreshes via file watcher whenever `web_search.yaml` is edited in VS Code or on disk.
- **Built-in `web_fetch` Tool & Preconfigured Built-in Tools View**:
  - Added pure-Dart `web_fetch` tool into `tealkit.exe` (`BuiltinMcpServers`) to fetch public HTTP/HTTPS pages and extract clean readable text (stripping HTML `<script>`/`<style>` tags) with `start_index` & `max_length` pagination and zero external dependencies.
  - Added a **Preconfigured Built-in Tools** section to the **🔌 MCP Tools** tab listing `web_fetch`, `web_search` (with **⚙ Configure** link), `fetch_web`, `fs_*`, `terminal_exec`, `write_todos`, `create_mermaid_png`, and `ssh_*`.

## 0.1.7

### Fresh-Install LLM Profile Sync, Architect / Plan Fix & Release Notes
- **Immediate LLM Profile Activation on Fresh Install / Edit**:
  - Fixed a bug where saving or setting a default LLM profile in the **LLMs** tab on a fresh install still left the running RPC engine using an unconfigured fallback profile (causing `AuthenticationException`) until manually re-selected in the Chat dropdown.
  - `LlmConfigManager` now honors `default` / `default_llm` in `llm.yaml`, `rpc_engine` automatically switches onto newly saved default profiles and refreshes active credentials before each prompt turn, and `set_default_llm_profile` / `save_llm_profile` notify the active engine immediately.
- **Architect / Plan Mode RAG Isolation**:
  - Restricted automatic RAG prompt context injection in the bundled CLI RPC engine (`tealkit.exe`) strictly to `📚 RAG` mode, preventing offline embedding server errors when starting turns in `📐 Architect / Plan`, `💻 Code`, or `💬 Ask` modes.
  - Softened offline embedding fallback logging in `RagEmbedder` so falling back to keyword search does not trigger false `Agent Error` banners.
- **Changelog & Packaging**:
  - Updated `CHANGELOG.md` for `0.1.6` and `0.1.7` releases.

## 0.1.6

### Bundled CLI, Live Todo Checklists, File/Image Attachments & Architecture Diagram
- **Bundled CLI Binary & Starter Skills**:
  - Bundled `tealkit.exe` inside the VSIX (`bin/tealkit.exe`) and resolved it automatically on Windows without requiring manual `PATH` setup.
  - Bundled starter coding skills (`coding-agent-skill.md`, `dotnet-engineer-skill.md`) into `./skills` and seeded them automatically into `~/.tealkitcoder/skills/` on activation (deduplicated by skill name in RPC discovery).
  - Fixed `ENOENT` auto-restart loop when the CLI binary cannot be found: shows an actionable **Open Settings / Download CLI / Retry** error popup once and displays a `CLI Not Found` status badge instead of looping.
- **Live Todo Checklists & `tasks.md` Sync**:
  - Automatically syncs `write_todos` (`AgentPlanEvent`) updates into workspace `tasks.md` (`- [x]`, `- [-]`, `- [ ]`, `- [~]`).
  - Added an interactive collapsible `write_todos (tasks.md)` progress card directly in the Chat thread with a one-click **Open tasks.md** button.
- **Attachments, `@` File Lookup & `Ctrl+V` Paste**:
  - Added **📎 Attach** file/image picker, `@` workspace file lookup popup (keyboard + click selection, plus manual `@path` mentions), and `Ctrl+V` clipboard image/file pasting (including OS clipboard fallback via PowerShell / `pngpaste` / `wl-paste` / `xclip`).
  - Updated TealKit CLI RPC engine to ingest attached images (auto-downscaled to 1280px multimodal payloads) and extracted text/code files.
- **Documentation**:
  - Replaced the Mermaid code block in `README.md` with a rendered `architecture.png` diagram for VS Code Marketplace rendering.

## 0.1.5

### RAG Mode, Dropdown & Approval Fixes, Scrollable Settings & Expanded Docs
- **Local RAG Mode (`📚 RAG`) & Search Tool (`rag_search`)**:
  - Added full `rag` mode support in the Chat mode selector and CLI RPC engine; automatically disables `📚 RAG (Not Configured)` when RAG is disabled or has no folder/web sources configured.
  - Added built-in `rag_search` tool querying `rag_index.db` directly and restricted `📚 RAG` mode to RAG/non-filesystem tools so models use the extracted RAG index instead of calling `fs_read_file` on binary `.docx`/`.pdf` files.
  - Fixed oversized activity-indicator popups caused by multi-line `AgentLogEvent` prompt dumps.
- **LLM Dropdown, Tool Approvals & Scrollable Settings**:
  - Fixed LLM profile dropdown becoming empty when selecting non-default profiles (`model_changed` now syncs by profile name).
  - Fixed **⚡ Always Allow** on tool approval cards so wrapped `mcp_call_tool` calls unwrap inner tool names/risks, persist auto-approval settings across both `permissions.yaml` and `config.yaml`, and sync checkboxes in the Settings tab.
  - Enabled scrolling on `#panel-settings` and all configuration tabs (`#panel-llms`, `#panel-mcp`, `#panel-skills`, `#panel-memory`, `#panel-server`).
- **Skills & Documentation**:
  - Fixed `(no description)` in the Skills tab by hardening frontmatter parsing.
  - Updated starter coding skills with Git verification/commit workflow instructions.
  - Expanded `README.md` with Mermaid architecture diagram, operating modes, parameter tables, and step-by-step RAG guide, and added MIT `LICENSE` for VS Code Marketplace publishing.

## 0.1.4

### Configuration, MCP Tool Discovery, RAG Settings & Server Workflow Controls
- **LLM Profile Editor (`llm.yaml`)**:
  - Enabled editing and renaming the **Profile Name** for existing LLM profiles while preserving profile order and updating the default profile reference if renamed.
  - Added **🔌 Test API** connection button and status badge directly in the LLM Profile modal.
- **MCP Server Testing & Tool Discovery (`mcp.yaml`)**:
  - Enabled renaming existing MCP servers in the Edit MCP Server modal.
  - Added **🔍 Test / Show Tools** action both in the Edit MCP Server modal and on every MCP Server card to spawn the MCP server over stdio, perform JSON-RPC `initialize` + `tools/list`, and display all discovered tools and descriptions.
  - Automatically reloads MCP servers in the active RPC engine when saving, toggling, or deleting servers.
- **Full `config.yaml` Synchronization, Checkboxes & Local RAG Settings**:
  - Synchronized all generic settings, checkboxes (`agent.planning`, `compact_tools`, `prompt.multiline`, `prompt.auto_paste_images`, `session.auto_save`, `permissions.auto_approve_*`, `rag.enabled`), and `agent.max_tool_iterations` between the Settings view and `config.yaml`.
  - Added full **RAG Configuration** section in the Settings view (`database_path`, `sources.folders`, `sources.web`, `sources.max_pages`, `file_extensions`, `chunking`, `embedding`, and `search` parameters).
  - Auto-saves and reloads `config.yaml` in the RPC engine whenever any setting or checkbox is changed, and live-reloads the Settings UI when `config.yaml` is edited in VS Code.
- **TealKit Server Profiles & Remote Workflow Status / Logs (`server.yaml`)**:
  - Added **Edit** (including profile renaming) and **🔌 Test** connection buttons to each TealKit Server profile card and modal.
  - Added live workflow execution status badges (`IDLE`, `🔄 RUNNING`, `✔ COMPLETED`, `✖ FAILED`), automatic status polling, **⏹ Stop** cancellation, and **📋 Fetch Logs** viewer for remote scheduled workflows.

## 0.1.3

### Stability & Multi-Turn Fixes
- **Human-in-the-Loop Tool Approval**:
  - Fixed permission request/response protocol key mismatches (`id`/`requestId`, `approved`/`allowed`) between `agentProcess.ts` and `TealKitRpcEngine`.
  - Added full interactive `.approval-card` UI in chat with `Approve`, `Always Allow`, and `Reject` buttons.
  - Implemented `_cancelPendingPermissions()` and prompt cancellation unblocking to prevent the engine from freezing on tool approval.
- **Sequential Tool Result & Assistant Rendering**:
  - Fixed assistant response placement after tool executions so results render cleanly below tool summary cards instead of above or disappearing.
  - Handled `done` event fallback rendering if chunks are not streamed.
- **Context Compression Safeguards**:
  - Raised context compression threshold safeguards in RPC engine to prevent repeated compression loops and formatting errors with long system prompts.
- **Smooth Chat Scrolling**:
  - Enforced uncompressed scrollable chat thread with styled scrollbar and `scroll-behavior: smooth`.

## 0.1.2

- **Fix Webview Initialization**:
  - Added `bundledDependencies: ["yaml"]` to ensure runtime YAML parser is properly bundled into the VSIX distribution package, resolving `Cannot find module 'yaml'` extension activation failure on clean installations.

## 0.1.1

### Features & UI Enhancements
- **Generic CLI Settings Panel**:
  - Restored and populated the dedicated **Settings** tab.
  - Allows editing CLI configuration directly from the UI: `max_turns`, `max_tool_iterations`, `planning`, `compact_tools`, `compression_threshold`, and `auto_paste_images`.
  - Added one-click **Open config.yaml** button to open the workspace configuration file in the VS Code editor.
  - Removed redundant top-right header gear button in favor of the clean tab navigation.
- **Extended LLM Hyperparameters**:
  - Added full hyperparameter configuration to the Add/Edit Profile modal: `temperature`, `max_tokens`, `context_size`, `top_p`, `top_k`, `repeat_penalty`, `is_slm`, `thinking`, and `use_streaming`.
  - Integrated **Load Models** and **Test API** actions.
- **One-Click Clipboard Copying**:
  - Added copy buttons with visual feedback (`✓ Copied!`) to:
    - User prompt bubbles
    - Assistant response messages
    - Rendered Markdown code blocks
    - Tool execution output cards
- **Chat Layout & Fluid Vertical Scrolling**:
  - Fixed flexbox layout where messages and tool cards collapsed vertically into thin horizontal bars.
  - Enforced `flex-shrink: 0` on all cards and message bubbles with `overflow-y: auto` on the message container.
  - Added live elapsed timer to the thinking/activity indicator (`Agent thinking... (14s)`).
- **Session Management**:
  - Clicking the **+** (New Session) button in the chat header now immediately clears the current conversation view and starts a fresh turn.

### Bug Fixes
- Fixed RPC stdout streaming events and watchdog timeouts during long model thinking phases.
- Sanitized message formatting to prevent `BadRequestException: can only concatenate str (not "NoneType") to str` when executing multi-turn tool loops.

---

## 0.1.0

- **Initial Release of TealKit Coder for VS Code**:
  - Autonomous AI Coding Agent powered by `tealkit.exe rpc`.
  - Interactive sidebar webview with **Chat**, **LLMs**, **MCP Tools**, **Skills**, **Memory**, and **Server** views.
  - Side-by-side interactive Git diff viewer for reviewing proposed file changes before acceptance.
  - Real-time agent event streaming with Markdown formatting and syntax-highlighted code blocks.
  - Sub-agent and tool permission approval prompts.

