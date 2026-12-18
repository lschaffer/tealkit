# TealKit Coder for Visual Studio 2022 & 2026 (`cli.vs`)

[![Visual Studio Marketplace](https://img.shields.io/visual-studio-marketplace/v/tealkit.tealkit-vs?label=Visual%20Studio%20Marketplace&color=0d9488)](https://marketplace.visualstudio.com/items?itemName=tealkit.tealkit-vs)

**[Install from Visual Studio Marketplace →](https://marketplace.visualstudio.com/items?itemName=tealkit.tealkit-vs)**

**TealKit Coder** brings a **dual-engine autonomous coding agent** directly into **Visual Studio 2022 (v17)** and **Visual Studio 2026 (v18)** as a dockable WebView2 Tool Window. Switch seamlessly at any time from the header between the bundled, privacy-first **🦆 TealKit CLI** engine (zero subscription, BYOK, EU sovereign providers `Hetzner AI`, `Melious AI`, `Mistral AI`, plus `Anthropic`, `OpenAI`, `Google`, `OpenAI-compatible` endpoints, and local `llama.cpp` / `Ollama`, MCP servers, Skills, Episodic Memory, and native Visual Studio side-by-side diffs) and your locally installed **✦ Claude Code CLI** (reusing your existing `claude login` subscription or API key, with live versioned model discovery and per-model Reasoning Effort controls).

---

## Dual-Engine Switching: `🦆 TealKit` ⇄ `✦ Claude Code`

Use the compact **Engine Switcher** in the TealKit Coder header to switch between engines on the fly — each engine keeps its own active session independently:

| Engine | Powered By | Highlights |
| :--- | :--- | :--- |
| **`🦆 TealKit`** *(Default)* | Bundled native `tealkit.exe` | BYOK & EU sovereign models (`Hetzner AI`, `Melious AI`, `Mistral AI`, `Anthropic`, `OpenAI`, `Google`, `Ollama`, `llama.cpp`), MCP servers, Skills, Local RAG, Episodic Memory, `.env` editor, **Allowed Workspace Folders & Scratch Dir**, **Windows Git Bash auto-detect**, **Granular Permission Rules**, **Pre/Post Lifecycle Hooks**, **`ask_user_question`**, **Per-Turn `↩ Rewind` Checkpoints**, and native Visual Studio diffs. |
| **`✦ Claude Code`** | User-installed `claude` CLI (`stream-json` + localhost IDE bridge) | Uses your existing `claude auth login` subscription or Console key; discovers live versioned Claude models & **Reasoning Effort (`--effort`)** levels; interactive `can_use_tool` approvals (`default`, `auto`, `acceptEdits`, `plan`), clickable **`AskUserQuestion`** option cards, localhost `127.0.0.1` WebSocket IDE MCP bridge (`openDiff`, `openFile`, `getCurrentSelection`, `getOpenEditors`), live **5h/7d Usage Quota** bars, **`🕒` Claude Session History (`--resume`)**, **`--add-dir`** multi-folder support, **`.claude/settings.local.json` Permission Rules** editor, optional **`mcp.yaml` → `--mcp-config`** sharing, and `/compact` + `CLAUDE.md` shortcuts. |

---

## Features

- **Instant Engine Switcher**: Toggle between **🦆 TealKit** and **✦ Claude Code** anytime in the tool window header; incompatible tabs (`LLMs`, `MCP Tools`, `Web Search`, `Skills`, `Memory`, `Server`, `.env`) and settings automatically hide in Claude Code mode and reappear when switching back.
- **Dynamic Claude Model & Reasoning Effort Selector**: When **✦ Claude Code** is active, queries the installed `claude` CLI for available versioned models and displays a per-model **Reasoning Effort (`--effort`)** dropdown (automatically hidden for models that do not support effort, such as Haiku).
- **Claude Quota, Session History & Shared MCP**: Displays live 5-hour & 7-day usage quota badges/bars, lets you browse and `--resume` past `~/.claude/projects/` sessions via **`🕒`**, edit `.claude/settings.local.json` permission rules, pass `--add-dir` sibling folders, and optionally forward enabled TealKit `mcp.yaml` servers to Claude Code via `--mcp-config`.
- **Workspace Scoping, Scratch Dir & Windows Git Bash**: Configure additional whitelisted folders (`allowed_folders`, Read-Only or Read/Write), an outside-workspace policy (`ask` / `deny` / `allow`), a scratch directory outside Git (`temp_dir`, default `C:\temp\tealkit`), and automatic **Git Bash** detection on Windows (`agent.terminal_shell`).
- **Safety & Power-User Controls (TealKit Mode)**: Fine-grained **`permission_rules`** (`Allow` / `Ask` / `Deny`, plus separate `auto_approve_delete`), **`PreToolUse` / `PostToolUse` Lifecycle Hooks** (exit code `2` blocks execution), built-in **`ask_user_question`** clickable option cards, merged **`AGENTS.md` / `CLAUDE.md`** auto-loading, and one-click **`↩ Rewind`** per-turn file checkpoints (`.tealkit/checkpoints/`).
- **Dockable Tool Window**: Open via **View → Other Windows → TealKit Coder** or **Tools → TealKit Coder**.
- **Shared WebView2 UI**: Reuses the exact `cli.vscode` interface (`ideBridge.js` + `chat.js` + `chat.css`) inside Microsoft Edge WebView2 with automatic Visual Studio Dark/Light theme sync.
- **Bundled Native Engine**: Ships `tealkit.exe` (`dart_mcp_core` JSON-RPC engine) and `sqlite3.dll` directly inside the `.vsix` — no external Node.js or Python runtime required for TealKit mode.
- **Native Visual Studio Integration**:
  - Auto-detects the open Solution / Folder workspace.
  - Right-click any selected code → **Ask TealKit about Selection**.
  - Opens proposed file edits in Visual Studio's native side-by-side diff viewer (`IVsDifferenceService`).
  - Shared `~/.tealkitcoder/llm.yaml`, `config.yaml`, `extern_mcp_tools.yaml`, `.env`, and `<project>/.tealkit/sessions` + `.tealkit/memory` with TealKit Desktop, CLI, and VS Code.

---

## Prerequisites

- **Visual Studio 2022 (17.x)** or **Visual Studio 2026 (18.x)** (x64)
- **Microsoft Edge WebView2 Runtime** (pre-installed on Windows 11 and modern Windows 10)
- **Optional (for `✦ Claude Code` engine)**: [Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code) installed on `PATH` (or configured via **Settings → Claude CLI Executable Path**) and signed in via `claude login`
- To build from source: `tealkit.exe` compiled via `cli\deploy.ps1` (or `dart build cli`)

---

## Build & Local Testing (Visual Studio 2026)

1. **Build the VSIX**:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File cli.vs\scripts\build.ps1
   ```
   Output: `cli.vs\tealkit-vs-<version>.vsix`

2. **Install directly into Visual Studio 2026 (or 2022)**:
   - Double-click `cli.vs\tealkit-vs-<version>.vsix` (close Visual Studio first), **or** run:
     ```powershell
     powershell -NoProfile -ExecutionPolicy Bypass -File cli.vs\scripts\deploy.ps1 -InstallLocal
     ```
3. **Launch Visual Studio 2026**, open any `.sln` / folder, and select **View → Other Windows → TealKit Coder**.

---

## How to Deploy / Publish to Visual Studio Marketplace

1. **Manual Upload (easiest):**
   - Run `cli.vs\scripts\build.ps1` (Release).
   - Sign in at https://marketplace.visualstudio.com/manage under your publisher.
   - Click **New extension → Visual Studio** (or **Update**) and upload `cli.vs\tealkit-vs-<version>.vsix`.
2. **CLI Publish (`VsixPublisher.exe`):**
   - Create `cli.vs\publishManifest.json` with your Marketplace `internalName`, `publisher`, and `categories`.
   - Run:
     ```powershell
     powershell -NoProfile -ExecutionPolicy Bypass -File cli.vs\scripts\deploy.ps1 -PublishMarketplace -PersonalAccessToken "<PAT>"
     ```
