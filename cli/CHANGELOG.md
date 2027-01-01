# Changelog - TealKit CLI (`tealkit_cli`)

All notable changes to the TealKit CLI package will be documented in this file.

## 1.4.34

- **Reactive `context_length_exceeded` Recovery (`dart_mcp_core: ^2.0.1`)**:
  - Upgraded `dart_mcp_core` to `^2.0.1`: recognizes HTTP 400 `context_length_exceeded` / context-overflow errors from Hypura, OpenAI, OpenAI-compatible servers, vLLM, `llama.cpp`, Anthropic, Gemini, and Ollama via typed `ContextLengthExceededException`.
  - Skips redundant non-streaming fallback requests on HTTP 400 overflow, automatically compacts/trims older history (truncating oversized historical tool payloads and dropping oldest turn groups while preserving system prompt, latest user prompt, and `assistant(toolCall)` ↔ `tool` pairing), and retries up to 2 times per turn.

## 1.4.33

- **Major Core Engine & AI SDK Upgrades (`dart_mcp_core: ^2.0.0`)**:
  - Upgraded `dart_mcp_core` to `^2.0.0` with major LLM client SDK upgrades (`openai_dart ^15.0.0+1`, `anthropic_sdk_dart ^12.0.0+1`, `googleai_dart ^15.0.0+1`, and `ollama_dart ^6.0.0+1`), including `openai_dart 15` custom tool-call guards.

## 1.4.32

- **Core Engine & Dependency Upgrades (`dart_mcp_core: ^1.5.35`)**:
  - Upgraded `dart_mcp_core` to `^1.5.35` alongside `archive ^4.8.3`, `dartssh2 ^4.6.0`, `image ^4.15.1`, and `sqlite3 ^3.9.4`.

## 1.4.31

- **Mid-Turn Steering RPC (`action: 'steer'`) & Core Engine Upgrade (`dart_mcp_core: ^1.5.34`)**:
  - Upgraded to `dart_mcp_core: ^1.5.34`, adding `McpAgentEngine.injectUserMessage(...)` mid-turn user steering, `AgentSteerInjectedEvent`, `ClaudeCodeService.steerPrompt(...)`, and Claude Code background task tracking (`task_started` / `task_progress` / `task_notification` + 2.5s idle auto-continue).
  - Wired `action: 'steer'` and `steer_injected` events into `TealKitRpcEngine` so IDE extensions can immediately inject follow-up prompts into a running tool-call loop without cancelling completed work.

## 1.4.30

- **Core Engine Upgrade (`dart_mcp_core: ^1.5.33`)**:
  - Upgraded to `dart_mcp_core: ^1.5.33`, fixing Windows `.cmd`/`.bat` Claude Code CLI launching for paths containing spaces (e.g. `C:\Program Files\nodejs\claude.cmd`), adding directory & quote-safe `findClaudeCliPath()` resolution + `findNpmCliPath()`, and guarding `AskUserQuestion` against `updatedPermissions` auto-allow rules.

## 1.4.29

- **Core Engine Upgrade (`dart_mcp_core: ^1.5.31`)**:
  - Upgraded to `dart_mcp_core: ^1.5.31`, bringing deterministic tool/schema/skill ordering for Hypura / `llama.cpp` Disk KV prefix caching, SSE keep-alive & cold-prefill stall-timeout resilience, live `[Hypura]` prefill progress streaming, and core Claude Code CLI protocol support.

## 1.4.28

- **Allowed Workspace Folders & Discovery Scoping (`allowed_folders`, `outside_workspace_access`)**:
  - Added `AllowedFolder` (`path`, `allow_write`) and `outside_workspace_access` (`ask` / `deny` / `allow`) to `CliConfig` (`config.yaml`) and enforced read/write scoping in both interactive `/code` and IDE RPC (`rpc_engine.dart`) tool approvals.
  - Active workspace and scratch directory are always whitelisted Read & Write; configured extra folders can be granted Read-Only or Read & Write permissions.
- **Temporary / Scratch Directory Outside Git (`temp_dir`)**:
  - Added configurable `temp_dir` (default `C:\temp\tealkit` on Windows, `/tmp/tealkit` on macOS/Linux), auto-created on startup/reload, whitelisted Read & Write, and injected into the system prompt so temporary scripts/logs do not pollute Git.
- **Auto-Detect Git Bash on Windows (`agent.terminal_shell`)**:
  - Automatically detects Git for Windows (`git-bash.exe` / `Git\bin\bash.exe` on `PATH` or standard install paths, skipping WSL `System32\bash.exe`) and defaults `terminal_shell` to `git-bash` on Windows when unset or `auto` (falling back to `powershell`).
  - Forwarded `cliConfig.terminalShell` to all `CodingTools.createAll(...)` call sites in `code_command.dart` and updated system prompt shell guidance dynamically.
- **Granular Permission Rules, Lifecycle Hooks, `ask_user_question`, Multi-Root & Per-Turn Rewind Checkpoints**:
  - Added `permission_rules` (`allow` / `ask` / `deny` with `deny > ask > allow` precedence and glob/prefix matchers like `terminal_exec(git status:*)`, `terminal_exec(rm -rf:*)`, `fs_write_file(*.g.dart)`).
  - Added `hooks` (`pre_tool_use` / `post_tool_use` shell commands with `TEALKIT_TOOL_NAME`, `TEALKIT_TOOL_PATH`, `TEALKIT_TOOL_COMMAND`, and exit-code-2 blocking on `PreToolUse`).
  - Added built-in `ask_user_question` tool (reusing the interactive IDE multiple-choice question card), merged `tealkit_agent.md` + `AGENTS.md` + `CLAUDE.md` auto-loading, `set_extra_workspace_dirs` for VS Code multi-root workspaces, and `.tealkit/checkpoints/` per-turn file snapshots + `rewind_turn`.

## 1.4.27

- **Remove Legacy `hasDuplicateSignature` Short-Circuit (`dart_mcp_core: ^1.5.29`)**:
  - Upgraded to `dart_mcp_core: ^1.5.29`: removed the legacy single-repeat `executedSignatures` / `hasDuplicateSignature` check in `McpAgentEngine` that stripped all tools (`forceNoToolCalls = true`) after a normal file re-read (`fs_read_file`) or test re-run, eliminating false *"tool budget exhausted"* stops and unparsed `[tool call]` text fallbacks.
  - Preserved `hasDuplicateId` strictly for protocol duplicate tool-call IDs and delegated infinite-loop protection cleanly to `ToolLoopGuard`.

## 1.4.26

- **Refined Human-in-the-Loop Policy & Separate `delete` Risk Level (`dart_mcp_core: ^1.5.28`)**:
  - Upgraded to `dart_mcp_core: ^1.5.28`: separated destructive file deletions (`fs_delete` / `*delete*` / `*remove*`) into `ToolRiskLevel.delete` while keeping file creation/editing (`fs_write_file`, `fs_replace_text`, `fs_patch_file`, `fs_create_dir`) as `ToolRiskLevel.write`, and introduced `PermissionMode` (`ask`, `acceptEdits`, `fullAuto`, `custom`) + `ToolPermissionPolicy` with allowed workspace root validation.
  - Added dedicated `auto_approve_delete` support (default `false`) across `ToolPermissionSettings`, interactive `/code` approvals, and IDE RPC permission requests (`rpc_engine.dart`).

## 1.4.25

- **Reasoning Exhaustion (`finish_reason: "length"`) Recovery & `enable_thinking: false` Control (`dart_mcp_core: ^1.5.27`)**:
  - Upgraded to `dart_mcp_core: ^1.5.27`: added `finishReason` and `hadReasoning` tracking to `LLMResponse` across OpenAI/OpenAI-compatible, Anthropic, Gemini, and Ollama adapters.
  - Eliminated redundant non-streaming fallback calls in `_streamOpenAIWithClient` when a stream finishes cleanly with `finish_reason: "length"` / `"max_tokens"` after reasoning-only output.
  - Updated `McpAgentEngine` to emit an actionable truncation warning, perform one automatic nudge retry per step, and surface a clear truncation message instead of silently exiting on empty reasoning-truncated turns.
  - Injected `chat_template_kwargs: {'enable_thinking': false}` on OpenAI-compatible requests when `reasoning_effort` is set to `'none'`.

## 1.4.24

- **Anthropic Tool-Turn Sanitization & `[tool call]` Recognition (`dart_mcp_core: ^1.5.26`)**:
  - Upgraded to `dart_mcp_core: ^1.5.26`: fixes Anthropic HTTP 400 errors on resumed/interrupted sessions by converting orphan `ChatRole.tool` entries to text, ensuring conversations start with `user`, and injecting synthetic `tool_result` blocks for interrupted `tool_use` turns.
  - Added balanced-brace `[tool call] <name>({...})` parsing in `extractTextualToolCalls` with early mid-stream termination on `})`, and neutral prose transcript formatting in `ContextCompressor` & `RetrieveMemoryTool` to prevent models from imitating `[tool call]` text after context compression.

## 1.4.23

- **Synchronized Suite Build (`v3.0.7`)**:
  - Rebuilt native `tealkit.exe` against `dart_mcp_core: ^1.5.24` for pairing with `tealkit-vscode` `0.1.27`, `TealKit.VisualStudio` `0.1.7`, and TealKit App `3.0.7` (`flutter_ui_mcp_core: ^1.5.30`).

## 1.4.22

- **Isolate-Backed `fs_grep`/`fs_find`, Anthropic/OpenAI/Gemini Fixes & `openai_dart` 14 (`dart_mcp_core: ^1.5.24`)**:
  - Upgraded to `dart_mcp_core: ^1.5.24`: non-blocking isolate-backed `FsGrepTool` & `FsFindTool` with pre-descent directory pruning, expanded binary/ignore lists, and safety time/size budgets.
  - Added Anthropic (`2023-06-01` header, `/v1` normalization, Claude 4.7+/5.x+ sampling omission + HTTP 400 fallback), OpenAI (reasoning models `o1`/`o3`/`o4`/`gpt-5` with `max_completion_tokens`, `/v1` normalization), and Gemini (`x-goog-api-key`, `models/` prefix stripping, `thinkingBudget`/`thinkingLevel`, `thoughtSignature` echo, transient `503`/`429` retry) fixes.
  - Added multimodal `ChatMessage.parts` forwarding with magic-byte MIME sniffing and upgraded `openai_dart` to `^14.0.0`.

## 1.4.21

- **Early Stream Stop on Textual Tool Calls (`dart_mcp_core: ^1.5.23`)**:
  - Upgraded to `dart_mcp_core: ^1.5.23`: when local models like **Qwen2.5-Coder 14B** on `llama.cpp` emit a complete fenced ```` ```json ```` or `<tool_call>` block mid-stream, `_streamOpenAIWithClient` immediately terminates the stream and executes the tool call instead of waiting minutes for the model to ramble through future steps.

## 1.4.20

- **Local `llama.cpp` Tool-Calling Fixes (`dart_mcp_core: ^1.5.22`)**:
  - Upgraded to `dart_mcp_core: ^1.5.22` fixing streaming `delta.tool_calls` accumulation when `llama.cpp` sends empty `id`/`name` on subsequent chunks (resolving Qwen3-Coder / Gemma4 `"The model returned an empty response."`), SSE line buffering across TCP chunks, `"type": null` sanitization, double-encoded `arguments` JSON decoding, and strict tool-name-validated textual tool-call fallback for Qwen2.5-Coder fenced JSON, `<tool_call>` XML/JSON, and Gemma4 tool syntax.
- **Dependency Upgrades**:
  - Updated `http` (`^1.7.0`), `sqlite3` (`^3.9.3`), `dartssh2` (`^4.3.0`), `archive` (`^4.7.1`), `crypto` (`^3.0.8`), `path` (`^1.9.1`), and `lints` (`^6.1.0`).

## 1.4.19

- **Session Protection, Atomic Writes & Head + Tail Reload (`SessionManager`, `TealKitRpcEngine`)**:
  - Upgraded `SessionManager.saveSession` to atomic `.tmp` + `flush` + rename writes and added automatic `_tryRepairCorruptedJson` recovery for concatenated `}{` session files.
  - Added a **shrink-protection guard** in `TealKitRpcEngine._autoSaveActiveSession` so a disconnect/restart with 1–2 retry messages never overwrites a larger existing session file on disk (rotates to a fresh timestamped session file instead).
  - Upgraded `SessionManager.trimForReload` to turn-safe **Head + Tail** reloading (`SessionReloadTrimResult`, keeping initial 2 user turns + recent tail turns up to `maxReloadMessages` / ~400 KB) and detached `_activeSessionFilePath` when trimmed so original full session files on disk remain untouched.
  - Loaded sessions inside a background isolate (`Isolate.run`).
- **Episodic Memory Sync on Context Compression**:
  - `AgentContextCompressedEvent` now immediately persists compressed episodes as individual `.json` files in `<workspace>/.tealkit/memory/` and emits `memory_archived` so the VS Code **Memory** tab reflects compressed turns immediately.
- **Max Output Tokens (`0 = provider default`)**:
  - Changed default `max_tokens` in `LlmConfigManager` from `8192`/`4096` to `0` (`0 = provider/model default`, omitting `max_tokens` for OpenAI-compatible/llama.cpp/Mistral/Gemini/Ollama and falling back to `4096` only for Anthropic Claude), preventing premature mid-tool-call truncation on local `llama.cpp` models.

## 1.4.18

- **Episodic Memory Interop & Maintenance Release**:
  - Aligned `.tealkit/memory/` archive format with TealKit Desktop's project-scoped Episodic Memory Archive and rebuilt `tealkit.exe` for pairing with `tealkit-vscode` `0.1.22`.

## 1.4.17

- **Dedicated EU Sovereign Providers (`hetzner` & `melious`)**:
  - Added native `provider: hetzner` (`https://inference.hetzner.com/v1`) and `provider: melious` (`https://api.melious.ai/v1`) support in `LlmConfigManager` (`llm.yaml`) with automatic base-URL resolution alongside `mistral`.
  - Rebuilt `tealkit.exe` against `dart_mcp_core: ^1.5.21` for pairing with `tealkit-vscode` `0.1.21`.

## 1.4.16

- **Session Retention, Safe Reload Tail Limit & Context Compression Fixes (`dart_mcp_core: ^1.5.21`)**:
  - Added configurable **`session.max_files`** (`1–100`, default `10`) with automatic pruning of the oldest `.json` session files on auto-save.
  - Added configurable **`session.max_reload_messages`** (`10–500`, default `100`) with turn-aligned tail trimming (`SessionManager.trimForReload`) on session restore and `load_session` (respecting both message count and `compression_threshold` token budget).
  - Upgraded to `dart_mcp_core: ^1.5.21` with capped `RetrieveMemoryTool` output (preventing exponential context blowups / HTTP 413), single-turn `ContextCompressor` split fix (eliminating `0 turns archived` spam), and bounded `EpisodicMemoryStore` retention.

## 1.4.15

- **Pure-Dart `fs_grep`, Configurable Terminal Shell & Mid-Stream Stall Auto-Retry (`dart_mcp_core: ^1.5.20`)**:
  - Added built-in pure-Dart **`fs_grep`** content-search tool (`ToolRiskLevel.read`) to `CodingTools` and sub-agents (`code_scout`, `c_analyzer`) — works identically on Windows, Linux, and macOS without requiring `grep` or shell pipes.
  - Added configurable **`agent.terminal_shell`** (`CliConfig.terminalShell`, defaulting to **`powershell`** on Windows, **`zsh`** on macOS, **`bash`** on Linux) forwarded live to `TerminalExecTool` on startup and `reload_config`.
  - Upgraded to `dart_mcp_core: ^1.5.20` with 45s mid-stream inter-chunk stall timeout & auto-retry (ignoring empty SSE keep-alives) and strict Jinja role-alternation sanitization for local `llama.cpp` models (Devstral / Mistral / Qwen).

## 1.4.14

- **`reasoning_effort` Support & `dart_mcp_core: ^1.5.18`**:
  - Added `reasoning_effort` (`none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`) global and per-profile parsing in `LlmConfigManager` (`llm.yaml`) alongside `timeout_seconds`.
  - Upgraded to `dart_mcp_core: ^1.5.18`.

## 1.4.13

- **Resilient Streaming & HTTP Inactivity Auto-Retry (`dart_mcp_core: ^1.5.17`)**:
  - Rebuilt against `dart_mcp_core 1.5.17` with automatic retry on stalled HTTP/stream inactivity timeouts and transient gateway errors, truncated/incomplete SSE stream detection (preventing mid-stream drops from ending turns with partial fragments), and throttled reasoning/tool-call progress heartbeats.

## 1.4.11

- **Bulletproof Session Auto-Save (`TealKitRpcEngine`)**:
  - Progressively checkpoints active session transcripts to `.tealkit/sessions/tealkitcoder_<id>.json` every 5 tool calls during long multi-tool turns so even a mid-turn context overflow or connection drop preserves the session.
  - Added a 30ms broadcast flush before cancelling the event stream subscription and a `finally` fallback that synthesizes `history` from the user prompt, tool results, and `finalResponse` whenever `AgentFinalResultEvent` is not emitted—guaranteeing a session file is always written.

## 1.4.10

- **Built-In AI Image Generator (`generate_image`) & Pure-Dart GitHub API Tools (`github_*`)**:
  - Registered `GenerateImageTool` (`generate_image`, from `dart_mcp_core: ^1.5.15`) in `BuiltinMcpServers.createAll()` across `chat`, `code`, and `rpc` modes.
  - Added 16 pure-Dart GitHub REST API v3 tools (`github_get_me`, `github_list_repositories`, `github_search_repositories`, `github_get_file_contents`, `github_create_or_update_file`, `github_list_branches`, `github_create_branch`, `github_list_commits`, `github_list_issues`, `github_get_issue`, `github_create_issue`, `github_add_issue_comment`, `github_list_pull_requests`, `github_get_pull_request`, `github_create_pull_request`, `github_search_code`) reading `GITHUB_TOKEN` / `GITHUB_PERSONAL_ACCESS_TOKEN` and optional `GITHUB_DEFAULT_OWNER` from `.env` or environment variables.

## 1.4.9

- **Fixed Context Compression Thrashing (`dart_mcp_core: ^1.5.15`)**:
  - Updated to `dart_mcp_core: ^1.5.15` resolving the infinite `ContextCompressor` thrashing loop where single-turn archival repeatedly compressed without shrinking token count.
  - Raised default non-SLM compression threshold in `TealKitRpcEngine` to `64000` tokens.
- **Persistent Episodic Memory Across Restarts**:
  - Persisted `MemoryArchive` blocks to `.tealkit/episodic_memory.json` and restored them on RPC engine startup so `retrieve_memory` works seamlessly after restarting VS Code or CLI sessions.

## 1.4.8

- **Removed `llamadart` Native Binaries from CLI (`third_party/llamadart_stub`)**:
  - Switched `cli/pubspec.yaml` to `third_party/llamadart_stub` so `dart build cli` no longer compiles or copies 20 `llamadart` / `ggml` / `litert_lm` / `webgpu_dawn` native DLLs (reducing native assets to just `sqlite3` and `pdfium`), and removed the sample `qwen-coder-embedded` entry from `cli/config/llm.yaml`.
- **Fix `~/.tealkitcoder` Workspace YAML Pollution (`GlobalConfigLocator.ensureInitialized`)**:
  - Restricted initial template seeding in `global_config.dart` to an explicit allowlist of TealKit config files (`.env`, `.env.example`, `config.yaml`, `llm.yaml`, `mcp.yaml`, `extern_mcp_tools.yaml`, `server.yaml`, `permissions.yaml`, `web_search.yaml`) so unrelated workspace YAML files (such as `pubspec.yaml`, `l10n.yaml`, `melos.yaml`, `analysis_options.yaml`, `devtools_options.yaml`) are never copied into `~/.tealkitcoder/`.
- **Pre-Write Diff Snapshots & Live Session Cost in RPC (`TealKitRpcEngine`)**:
  - Captured pre-write file snapshots and proposed diff previews (`path`, `original`, `modified`) before `fs_write_file` and `fs_replace_text` execution, emitting `diff` previews on both `permission_request` and post-write `diff` events.
  - Added cumulative `sessionPromptTokens`, `sessionCompletionTokens`, `sessionTotalTokens`, `estimatedCostUsd`, and `rateDescription` fields to `usage` and `done` RPC events.

## 1.4.7

- **`dart_mcp_core: ^1.5.13`, `llamadart: ^0.20.0` & `sqlite3: ^3.9.1` Native Assets**:
  - Upgraded to `dart_mcp_core: ^1.5.13` (resolving strict Jinja chat template `System message must be at the beginning` errors during context compression on `llama.cpp` / Qwen 3.8 models).
  - Upgraded `llamadart` to `^0.20.0` (`llama.cpp` v1.0.0) and migrated `RagDatabase` (`rag_database.dart`) cleanly to `sqlite3: ^3.9.1` native build hooks.

## 1.4.6

- **Configurable Request Timeouts & Dynamic Streaming (`dart_mcp_core: ^1.5.12`, `llamadart: ^0.19.11`)**:
  - Added per-profile `timeout_seconds` configuration (defaulting to `600` seconds) in `LlmConfigManager` (`llm.yaml`) and `TealKitRpcEngine`, synchronized with the TealKit Coder VS Code extension (`llm.yaml` editor and RPC profile payloads).
  - Upgraded to `dart_mcp_core: ^1.5.12` so `LLMService._streamOpenAIWithClient`, `McpAgentEngine`, and `ContextCompressor` honor `config.timeout` dynamically instead of hardcoded `40s`/`45s`/`75s` timeouts on long local `llama.cpp` / vLLM / SLM prefills.
  - Updated `llamadart` dependency to `^0.19.11` and rebuilt `tealkit.exe` and `cli/setup/tealkit_cli_setup.zip`.
- **Native `rag_search` Tool & Dedicated `rag` Mode in RPC/CLI**:
  - Added `CodingMode.rag` support to `tealkit rpc` / `tealkit code` and added `_RagSearchTool` (`rag_search`) to query `rag_index.db` cleanly without opening binary `.docx`/`.pdf` files via `fs_read_file`.
  - Restricted `CodingMode.rag` tools to RAG & non-filesystem utilities and truncated verbose `AgentLogEvent` prompt dumps before emitting `log` events.
- **Tool Permission & Model Sync Fixes**:
  - Synchronized `ToolPermissionSettings.save()` with `config.yaml` and unwrapped `mcp_call_tool` inner tool/risk when handling `Always Allow` in `TealKitRpcEngine`.
  - Fixed `model_changed` RPC event to report the active profile name so IDE dropdowns keep non-default selections active.
- **Clean Distribution Package (`tealkit_cli_setup.zip`)**:
  - Updated starter configs (`config.yaml`, `mcp.yaml`, `server.yaml`, `ssh.yaml`, `web_search.yaml`) to start clean/empty (while preserving starter profiles in `llm.yaml`) and packaged only the 2 starter skills (`coding-agent-skill.md`, `dotnet-engineer-skill.md`) updated with Git commit instructions.

## 1.4.5

- **Clean Default `config.yaml` & RAG Templates for Distribution**:
  - Removed all predefined organization-specific folder/web paths from default `config.yaml` templates and `RagConfig` defaults (`folders: []`, `web: []`, `database_path: "rag_index.db"`).
  - Added `agent.max_tool_iterations` (default `100`) and `permissions` section to `config.yaml` and `CliConfig`.
- **RPC Engine Live Configuration & Workflow Management**:
  - Added `reload_config` and `reload_mcp` RPC actions for live configuration and MCP tool reloading without restarting the session.
  - Added `get_workflow_status`, `get_workflow_logs`, and `cancel_workflow` RPC actions backed by `ServerApiClient` (`getTaskRunStatus`, `getTaskExecutionLogs`, `getTaskOutput`, `cancelTask`).

## 1.4.4

- **Dynamic Context Compression Scaling**:
  - Dynamically calculates `effectiveCompressionThreshold`, scaling up to 16,000+ tokens for full cloud models (e.g. Gemma 31B, 262k ctx) instead of hardcoding 4,000 tokens, eliminating single-turn compression loops.
- **Direct Tool Schema Exposure for IDE / RPC Mode**:
  - Automatically disables progressive discovery meta-tools (`mcp_list_tools`, `mcp_call_tool`) in RPC mode so AI models directly receive all registered tool schemas for faster and more accurate tool call generation.
- **RPC Observability & Event Streaming**:
  - Added real-time broadcasting for `AgentLogEvent` over stdio RPC (`type: 'log'`).
  - Standardized permission request event payload to include both `requestId`/`id` and `tool`/`toolName` for seamless IDE human-in-the-loop approvals.
- **Template Compatibility & Safety (dart_mcp_core: ^1.5.10)**:
  - Sanitized OpenAI-compatible assistant tool calls to serialize `content: ''` (empty string) instead of `null`, preventing Python/vLLM Jinja template `BadRequestException: can only concatenate str (not "NoneType") to str`.
  - Added threshold safeguards in `ContextCompressor` requiring minimum turn count and split depth.

## 1.4.3

- **Headless JSON-RPC Engine (`TealKitRpcEngine`) for IDE Integrations**:
  - Added line-delimited JSON-RPC protocol over `stdin`/`stdout` powering IDE extensions (VS Code, Antigravity, Cursor).
  - New top-level CLI command `tealkit rpc [--workspace <path>] [--mode <code|architect|ask|rag>] [--llm <profile>] [--tools <path>]`.
  - Added headless flag to coding command: `tealkit code --rpc [--workspace <path>]`.
  - Stdio streaming events: `ready`, `status`, `models`, `skills`, `mcp_tools`, `start`, `chunk`, `tool_result`, `diff`, `plan`, `subagent_start`, `subagent_done`, `usage`, `error`, `done`.
  - Interactive actions supported via JSON: `ping`, `get_status`, `list_models`, `set_model`, `set_mode`, `list_skills`, `list_mcp_tools`, `prompt`, `cancel`, `clear_session`, `permission_response`, `exit`.
  - Non-JSON stdout diagnostics redirected to stderr or silenced via `{bool silent = true}` in MCP runner.
- **Automated Deployment Pipeline (`cli/deploy.ps1`)**:
  - Unified deployment script delegating to `setup.ps1` for compilation, staging, packaging `tealkit_cli_setup.zip`, and automatic upload to `https://tealkit.dev/download/tealkit_cli_setup.zip`.

## 1.4.2

- **Pure Dart Fetch MCP Server Integration (FetchMcpServer)**:
  - Registered etch tool for direct web page content extraction into Markdown/text with character limits and pagination.
  - Skips non-document binary file downloads (.msi, .exe, etc.).
- **Sub-Agent Delegation Whitelist Alignment**:
  - Aligned sub-agent tool whitelists across mobile and desktop environments.

## 1.4.1

- **Predefined Specialized Sub-Agents Catalog (`SubAgentDefinition.predefined`)**:
  - Built-in availability of 5 specialized sub-agents (`unit_tester`, `git_auditor`, `web_researcher`, `code_scout`, `c_analyzer`).
  - Seamless invocation via `delegate_task` in `tealkit code` and `tealkit chat` without requiring manual YAML configuration.
  - Automatically maps `model: "default"` to the currently active LLM profile name.
  - Added smart tool alias matching (`web_search` and `fetch_web`).
- **Windows Native DLL Helper (`windows_dll_helper.dart`)**:
  - Implemented automatic DLL search path configuration using Win32 `SetDllDirectoryW` via `dart:ffi`.
  - Ensures sibling native runtime libraries (`llamadart.dll`, `llama.dll`, `ggml-*.dll`, `pdfium.dll`, `dxcompiler.dll`, `vcomp140.dll`) load reliably across arbitrary working directories on Windows.
- **Architect `/plan` Mode Safety Guard**:
  - Stricter enforcement preventing destructive source file edits and terminal commands while in `/plan` mode.

## 1.4.0

- **Progressive MCP Tool Discovery (`dart_mcp_core: ^1.2.0`)**:
  - Dynamically registers `McpListToolsTool` (`mcp_list_tools`) and `McpCallToolTool` (`mcp_call_tool`) to discover, filter, and invoke tools on connected MCP servers on-demand.
  - Slashes LLM system prompt context consumption from 5,000–15,000+ tokens down to ~250 tokens when connecting multiple large MCP servers (Git, FileSystem, Database, Slack, Weather, etc.).
  - Configurable via `progressive_tools: 'auto' | 'on' | 'off'` in `config.yaml` or CLI arguments (`--progressive <mode>`). In `auto` mode, activates automatically when total tools exceed 25 or when running compact local SLMs / embedded models.
  - Added interactive `/progressive [auto|on|off]` command in both `tealkit chat` and `tealkit code` REPLs.
- **Terminal Multiline Input & Configurable Submit Keys (`submit_key`)**:
  - High-performance raw terminal reader in `cli_prompt_reader.dart` supporting multiple submission key configurations:
    - `ctrl-enter` (default): Enter moves to a new line with dim `... ` continuation prompt; `Ctrl+Enter`, `Ctrl+D` (EOT), or `Ctrl+Z` (SUB) submits.
    - `double-enter`: Enter inserts newlines; pressing Enter twice consecutively on an empty line submits.
    - `enter`: Classic single-line Enter submission with `\` continuation and `"""` triple-quote blocks.
  - Added interactive `/multiline [on|off]` command and `/paste` clipboard detection.
  - Seamless in-terminal `Ctrl+V` clipboard paste support for multiline code blocks, Markdown text, and instant screenshot image attachment.
- **Local RAG Subsystem & Hybrid Retrieval Engine**:
  - Inbuilt local document and web knowledge base powered by SQLite FTS5 (BM25 keyword search) and embedded local GGUF vectors (`nomic-embed-text-v1.5.Q4_K_M.gguf`).
  - Implements **Reciprocal Rank Fusion (RRF)** to dynamically fuse keyword and vector rankings for high precision on technical codes, acronyms, and semantic concepts.
  - Multi-threaded embedding with automatic GPU offloading (`gpuLayers: 99`) and safe fallback to multi-core CPU.
  - Supports documents (`.pdf`, `.docx`, `.txt`, `.md`, `.csv`, `.json`).
- **Inbuilt Pure Dart Web Crawler (`max_pages`)**:
  - Replaces external web fetch MCP servers with an autonomous, pure-Dart web crawler.
  - Breadth-first crawl traversal respecting domain and subpath boundaries (e.g., seeding `/docs` restricts crawling to `/docs`).
  - Configurable `max_pages` parameter per website (default: 50).
  - Skips non-HTML resources, template placeholders, utility/auth noise paths, and extracts clean article text and page titles.
- **Clickable File Links & Precise Line Number Tracking**:
  - Chunks now calculate and store original file starting and ending line numbers (`line_start`, `line_end`).
  - Search results display clickable `file:///` URIs and terminal-friendly `path:line` format for instant **Ctrl+Click** navigation in VS Code and Windows Terminal.
  - Enhanced LLM context injection in `buildPromptContext`: passes precise file links, chunk/line references, and explicit citation instructions to the assistant.
- **CLI & Interactive Commands**:
  - `tealkit rag reindex [-p|--max-pages <N>]`: Rebuilds or incrementally updates local RAG index.
  - `tealkit rag status`: Inspects indexed documents, total chunks, vector embeddings, and storage size.
  - `tealkit rag search <query>`: Executes instant hybrid search across indexed files and web pages.
  - Interactive chat & coding agent commands: `/rag [on|off|status]`, `/rag search <query>`, and `/reindex [max_pages]`.
  - Added `/rag` (Knowledge / RAG) submode in both CLI coding agent and TealKit Desktop Assistant.
- **Automatic Multimodal Image Downscaling & Memory Optimization**:
  - Integrated `ImageOptimizer` to automatically downscale attached images (e.g., high-resolution camera captures) to 768px bounds using native hardware decoders, protecting local SLM context memory and GPU VRAM.
- **Core Dependency Synchronization**:
  - Upgraded to `dart_mcp_core: ^1.2.0` with structured agent planning (`WriteTodosTool`, `PlanState`), context auto-compression (`ContextCompressor`), and agent lifecycle interceptors (`AgentHook`).

## 1.3.0

- **TealKit MCP Server (`tealkit mcp-serve` / `tealkit mcp serve`)**:
  - Exposes TealKit as a full Model Context Protocol (MCP) JSON-RPC 2.0 stdio server.
  - Allows external frontier AI clients (Claude Desktop, Cursor, Roo Code / Cline, VS Code Copilot) to directly invoke TealKit tools, local DuckDB RAG vector queries, offline SLM models, and multi-step AgentSkill workflows.
  - Dynamically inspects registered workflows and turns each into a sanitized MCP tool (`wf_<name>`) with typed JSON Schema specifications.
  - Provides core MCP primitives:
    - **Tools**: `tealkit_rag_query`, `tealkit_run_workflow`, `tealkit_run_skill`, `tealkit_slm_process`, and dynamic workflow tools.
    - **Resources**: `tealkit://workflows`, `tealkit://models`, `tealkit://skills`, `tealkit://rag/collections`.
    - **Prompts**: `tealkit_code_review`, `tealkit_rag_search`.
- **Dual Transport Layers (Local Stdio & Remote HTTP/SSE)**:
  - Supports standard local desktop stdio communication (`tealkit mcp-serve`).
  - Supports remote HTTP / Server-Sent Events (SSE) daemon mode (`tealkit mcp serve --sse --port 8081`) with CORS, session routing (`GET /sse`, `POST /message?sessionId=...`), Bearer token authentication (`--api-key`), and TLS/HTTPS (`--cert`, `--key`) for 24/7 cloud, home lab, and team deployments.
- **Client Configuration Installer (`tealkit mcp install-claude` & `tealkit mcp config`)**:
  - Automatic cross-platform discovery and safe merging into `claude_desktop_config.json` on Windows, macOS, and Linux without disturbing other configured servers.
  - Generates ready-to-copy configuration snippets for Cursor and Roo Code.
- **AI Agent Package Upgrades**:
  - Upgraded `openai_dart` from `^10.0.0` to `^11.0.1`.
- **Public MCP Registry Support**:
  - Added root `smithery.yaml` for 1-click installation via Smithery.ai and listing on Glama.ai / awesome-mcp-servers.

## 1.2.1

- **Startup Missing MCP Server Auto-Installation & Auto-Repair**:
  - Automatically detects missing local MCP servers at CLI startup by inspecting tool availability (e.g. `uv tool list`).
  - Automatically runs package installation (`uv tool install --force` with Python compatibility flags or `npm install -g`) before connecting, matching the behavior of the TealKit App / Server.
  - Implements automatic retry and repair on connection failure: if an active local MCP server fails to connect on startup, the CLI automatically runs re-installation and retries connection before reporting an error.
  - Added compatibility normalization for `mcp-server-fetch` to inject `--with "pydantic<2.10" --with "mcp<1.3.0"` on Python 3.13 / uvx, preventing `ImportError: cannot import name 'McpError'` and Pydantic crashes.
- **On-Demand MCP Server Installation (`/install`)**:
  - Added interactive `/install <name|all_mcp>` command to `code` and `chat` commands.
  - Installs the underlying package, enables it in `mcp.yaml`, connects the MCP client, and immediately registers available tools with `MultiMCPManager` for interactive use without restarting the session.

## 1.2.0

- **Compact Tool Call Mode (`/compact on | off`)**:
  - Added new `/compact [on|off]` command (enabled by default) and `--compact` CLI option.
  - When enabled, file-reading operations (`fs_read_file`, `ssh_read_file`, `read_file`) suppress verbose file contents in the terminal output, displaying only the target file path and line counts (similar to Claude Code and Roo Code).
  - Preserves error reporting when file reads fail, while allowing users to disable compact mode with `/compact off` to view the full file content stream.
- **Session Transcript Replay (`/load-session`)**:
  - Restoring a session via `/load-session <path>` or startup `--load-session <path>` now prints the conversation history as originally entered (user prompts, tool cards respecting compact mode, and assistant responses).
  - Replays and formats all turns locally without re-transmitting requests to the LLM or consuming tokens.
- **Embedded GGUF Model Support (`llamadart`) & Auto-Download**:
  - Integrated local offline LLM execution using `llamadart` GGUF engine.
  - Added support for `provider: "embedded"` in `llm.yaml` with custom parameters (`repo`, `model`, `gpu_layers`, `context_size`).
  - Added automatic download with interactive progress reporting from HuggingFace to `~/.tealkit/models/` when model files are not found locally.
  - Dynamic switching to embedded models via `/llm <profile_name>`.
- **Prompt Attachments & Clipboard Integration**:
  - `/attach <filepath>` or `/attach-file <filepath>`: Attaches local documents (PDF, TXT, MD, JSON, YAML, code files) or image files to the prompt.
  - `/paste` or `/attach-clipboard`: Cross-platform clipboard extractor (PowerShell on Windows, `pngpaste`/`pbpaste` on macOS, `wl-paste`/`xclip` on Linux) supporting copied images (base64) or formatted text.
  - `/attachments`: Lists all currently queued attachments for the next prompt.
  - `/attach clear`: Clears the pending attachments queue.
  - Multi-modal support extended across OpenAI (`imageUrl`), Claude (`image.base64`), Gemini (`Part.bytes`), and `llamadart`.
- **Native Assets Build Support**:
  - Updated build pipeline to use `dart build cli` to package native C/C++ libraries alongside the `tealkit.exe` binary.

## 1.1.4

- **Dynamic Workspace Management (`/workspace`)**:
  - `/workspace set <directory_name>`: Dynamically sets the active working directory for the session. Rebinds all native file operations (`fs_find`, `fs_list_dir`, `fs_read_file`, `fs_write_file`, `fs_replace_text`, `terminal_exec`) to the specified base path and updates system prompts and instructions accordingly.
  - `/workspace`: Displays the current active base workspace directory, startup directory, and default status.
  - `/workspace clear` / `/workspace reset`: Resets the workspace directory back to the startup path.
- **Interactive Remote SSH Session Management (`/ssh`)**:
  - `/ssh connect <user:pwd@host[:port]>` or `<user@host[:port]>`: Overrides `ssh.yaml` in-memory for the current session and connects immediately to the remote server.
  - `/ssh`: Displays current SSH connection status, remote target host, and available SSH tools.
  - `/ssh disconnect`: Closes the active SSH connection and clears the session override, safely preserving preconfigured `ssh.yaml`.
- **Built-in Skill Tool Declarations**:
  - Added native built-in tools (`create_mermaid_png`, `calculate`, `sum_numbers`, `get_current_time`, `ssh_execute_command`, `ssh_list_directory`, `ssh_read_file`) directly into `cli/skills/` (`coding-agent-skill.md`, `dotnet-engineer-skill.md`, `dotnet-upgrade-skill.md`, `winforms-to-flutter-skill.md`).

## 1.1.3

- **Fixed MCP Uninstallation Workflow (`/uninstall <name|all_mcp>`)**:
  - Uninstalls local MCP packages directly from the filesystem (`npm uninstall -g <pkg>` for Node.js, `uv tool uninstall <pkg>` for Python, or cleaning local `.venv`).
  - Switched behavior to update `mcp.yaml` by setting `enabled: false` (persisting the server entry rather than destroying it).
  - For remote servers (`https://...`), files are left untouched and only disabled in `mcp.yaml`.
  - Disconnects and unregisters the server from the live multi-client MCP manager immediately.
  - Eliminated disruptive package manager cache purges (`npm cache clean --force` / `uv cache clean` removed).
- **Dynamic MCP Function Inspection & Filtering**:
  - `/mcp_inspect [server_name]`: Interactively inspects all available tools, transports, active whitelist states, and JSON schemas for external MCP servers and built-in tools.
  - `/mcp_enable_fnc <server_name> <fnc1,fnc2,...>`: Temporarily restricts/whitelists the visible functions of a server in-memory for the current session (valid until `/bye`, process exit, or reset).
  - `/mcp_reset_fnc [server_name]`: Clears all function restrictions and restores tool visibility across one or all MCP servers.
- **Built-in TealKit MCP Tools**:
  - `web_search`: Configured via `web_search.yaml` with multi-provider fallback (`serpapi`, `serper`, and free `duckduckgo` Instant Answer).
  - `create_mermaid_png`: Converts Mermaid diagrams (`flowchart`, `sequenceDiagram`, `classDiagram`, `erDiagram`, etc.) into PNG files via the Kroki API.
  - `toolbox`: General calculation and metadata utility tools (`get_current_time`, `get_timezone_info`, `calculate`, `sum_numbers`, `geocode_city`).
  - `ssh`: Configured via `ssh.yaml` (`host`, `port`, `username`, `password`, `private_key`) offering remote execution and SFTP file operations (`ssh_list_directory`, `ssh_read_file`, `ssh_upload_file`, `ssh_download_file`, `ssh_make_directory`, `ssh_remove_directory`, `ssh_execute_command`).

## 1.1.2

- **Global Configuration Initialization & `--reinit` Parameter**:
  - Added automatic detection on first startup if the user's global settings directory (`~/.tealkit/` on Linux/macOS or `%USERPROFILE%\.tealkit` on Windows) exists.
  - Interactively prompts to create the global configuration directory if not found (`Create global directory for settings at ...? [y/N]`).
  - Added `--reinit` command-line flag to force reinitializing and re-copying settings into the global `.tealkit` directory.
  - Automatically copies `.env`, `llm.yaml`, `mcp.yaml`, all other `*.yaml` files, and recursively syncs the `skills/` directory from the installation/working directory into `~/.tealkit/`.
- **Enhanced .NET Skills**:
  - Added `dotnet-engineer-skill.md` for end-to-end WinForms modernization, service layer testing, and project upgrades.

## 1.1.1

- **Configurable Tool Iteration Limit (`max_tool_iterations: 100`)**:
  - Increased default exploration tool limit from 10 to 100 iterations.
  - Added support for configuring `max_tool_iterations` in `llm.yaml` or via `--max-tool-iterations` (`-t`) CLI argument.
  - Implemented automatic response synthesis: when the tool limit is reached during deep codebase inspection, the engine gracefully prompts the model to summarize its findings and generate its complete architecture and implementation plan.
- **Full Multi-Turn Trajectory Retention**:
  - `AgentFinalResultEvent` and session persistence now retain all intermediate tool calls, parameters, and tool execution outputs across conversational turns.
  - Resuming sessions or typing `continue` preserves full context of previous file reads and directory scans without starting over.
- **Multi-LLM Configuration Array (`llm.yaml`)**:
  - Added support for configuring multiple named LLM model profiles under an `llms:` / `models:` array in `llm.yaml` (e.g. `deepseek`, `mistral`, `openai`, `ollama`).
  - Added dynamic model switching via CLI arguments (`--llm:<name>`, `--llm <name>`) and interactive slash commands (`/llm:<name>`, `/llm <name>`, `/llm`).
  - Configured global root-level fallback parameters (`temperature: 0.1`, `max_tokens: 8192`, `max_tool_iterations: 100`).
- **Session Recording & Persistence (`.json` / `.md`)**:
  - Implemented session persistence in both JSON (`.json`) and Markdown (`.md`) formats.
  - Added `--save-session <path>`, `--load-session <path>`, and interactive slash commands `/save-session`, `/load-session`, `/session`, and `/clear-session`.
- **Token Usage Tracking & Cost Estimation (`/estimated_costs`)**:
  - Integrated provider-aware cost calculation matrix covering DeepSeek, Mistral, OpenAI, Claude, Gemini, and Ollama.
  - Added `/estimated_costs` (aliases: `/costs`, `/tokens`) command.
- **External MCP Server Uninstallation (`/uninstall`)**:
  - Added `/uninstall <name|id>` and `/uninstall all_mcp` with non-blocking subprocess cache cleanup (`uv cache clean` / `npm cache clean --force`).
- **Native Coding Tools**:
  - Integrated 10 pure-Dart coding tools: `fs_find`, `fs_list_dir`, `fs_read_file`, `fs_write_file`, `fs_replace_text`, `fs_create_dir`, `fs_move`, `fs_delete`, `terminal_exec`, `fetch_web`.

## 1.1.0

- Initial release with remote server orchestration, auto-discovery, AgentSkills execution, and autonomous coding agent REPL (`tealkit code`).
