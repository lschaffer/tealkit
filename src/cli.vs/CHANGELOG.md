# Changelog - TealKit Coder for Visual Studio (`cli.vs`)

All notable changes to the Visual Studio 2022 & 2026 extension will be documented in this file.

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
