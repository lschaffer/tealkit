# TealKit Coder for Visual Studio 2022 & 2026 (`cli.vs`)

[![Visual Studio Marketplace](https://img.shields.io/visual-studio-marketplace/v/tealkit.tealkit-vs?label=Visual%20Studio%20Marketplace&color=0d9488)](https://marketplace.visualstudio.com/items?itemName=tealkit.tealkit-vs)

**[Install from Visual Studio Marketplace →](https://marketplace.visualstudio.com/items?itemName=tealkit.tealkit-vs)**

**TealKit Coder** brings the privacy-first, autonomous **TealKit CLI** coding agent directly into **Visual Studio 2022 (v17)** and **Visual Studio 2026 (v18)** as a dockable WebView2 Tool Window — with zero subscription, BYOK, EU sovereign providers (`Hetzner AI`, `Melious AI`, `Mistral AI`), `Anthropic`, `OpenAI`, `Google`, `OpenAI-compatible` endpoints, and local `llama.cpp` / `Ollama` inference, MCP servers, Skills, Episodic Memory, and native Visual Studio side-by-side diffs.

---

## Features

- **Dockable Tool Window**: Open via **View → Other Windows → TealKit Coder** or **Tools → TealKit Coder**.
- **Shared WebView2 UI**: Reuses the exact `cli.vscode` interface (`ideBridge.js` + `chat.js` + `chat.css`) inside Microsoft Edge WebView2 with automatic Visual Studio Dark/Light theme sync.
- **Bundled Native Engine**: Ships `tealkit.exe` (`dart_mcp_core` JSON-RPC engine) and `sqlite3.dll` directly inside the `.vsix` — no external Node.js or Python runtime required.
- **Native Visual Studio Integration**:
  - Auto-detects the open Solution / Folder workspace.
  - Right-click any selected code → **Ask TealKit about Selection**.
  - Opens proposed file edits in Visual Studio's native side-by-side diff viewer (`IVsDifferenceService`).
  - Shared `~/.tealkitcoder/llm.yaml`, `config.yaml`, `extern_mcp_tools.yaml`, and `<project>/.tealkit/sessions` + `.tealkit/memory` with TealKit Desktop, CLI, and VS Code.

---

## Prerequisites

- **Visual Studio 2022 (17.x)** or **Visual Studio 2026 (18.x)** (x64)
- **Microsoft Edge WebView2 Runtime** (pre-installed on Windows 11 and modern Windows 10)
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
