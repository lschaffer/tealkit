# 🐦‍⬛ TealKit
### The Zero-Config Alternative to OpenClaw.
[**Privacy first**](security_privacy.md), agentic AI Platform for Mobile & Desktop

For examples of what is possible with TealKit, see [USAGE_EXAMPLES.md](USAGE_EXAMPLES.md).
For release notes see [release_notes.md](release_notes.md).

![TealKit](images/tealkit_promo.png)


**TealKit** turns your phone and computer into a powerful agentic AI platform with autonomous workflows, built-in tools, and unlimited extensibility. Write your own tools in **JavaScript, Python, PowerShell, or Bash** — or import and connect any MCP server — and let the AI use them autonomously. Provider-independent, fully customizable, and designed for privacy. 
TealKit is completely free. All features are available to every user with no trial, no subscription, and no in-app purchase.

[**English User Guide**](https://lschaffer.github.io/tealkit/guide/) | [**Deutsches Handbuch**](https://lschaffer.github.io/tealkit/guide/de/) | [**Privacy Policy**](https://lschaffer.github.io/tealkit/)

> **🤖 AI-Assisted Development & Ethics:** In the spirit of transparency, the code in this repository is primarily written with AI coding agents (**Antigravity** and **TealKit Coder** itself). However, the project is architected, directed, tested, reviewed, controlled, and published by a human.

---

> ### ⚠️ BREAKING CHANGES & MANDATORY DATABASE UPGRADE (v2.4.0+ Bridge Release)
> TealKit has migrated both its **Client App** and **Headless Server** database engines from DuckDB to **SQLite + `sqlite_vector` + FTS5** for dramatically lower memory usage and compact desktop builds, alongside switching **Desktop Store** editions to streamlined **Light** builds:
> - **Mandatory One-Time Launch for Existing Client Users (`mobile_ai_agent.duckdb` → `mobile_ai_agent.sqlite`)**: Please **install v2.4.0+ and open TealKit at least once** before future updates! An automatic **Database Upgrade** popup migrates all Workflows, Skills, Sub-Agents, MCP settings, Python tools, and Tool Hints to SQLite and archives your old database as `mobile_ai_agent.duckdb.migrated.bak` (you can also export an encrypted `.tkv` backup anytime via **Settings → Settings Vault / Tresor**).
> - **Silent Automatic Migration on Headless TealKit Server (`tealkit_server.duckdb` → `tealkit_server.sqlite`)**: Existing `tealkit_server` instances **must run this bridge release once**; on startup, the server silently migrates all 11 server tables (including `llm_profiles`, `tasks`, `skill_defs`, `subagent_definitions`, MCP/script configs, and `scheduler_log`) to SQLite + `sqlite_vector` + FTS5 while **retaining full on-device `llamadart` (`^0.20.0`) GGUF support** in server mode.
> - **Upcoming Removal of Legacy DuckDB**: The legacy DuckDB migration reader is included **only in this bridge release** and will be **removed completely in the next update** (~1–2 weeks).
> - **Local RAG Re-indexing Required**: Rebuildable vector index tables (`document_index`, `website_index`) are intentionally skipped for an instant migration—please click **Re-index** once in Document / Web-Crawl settings after upgrading if you use local RAG.
> - **Breaking Desktop Store Change — Streamlined Light Editions**: **Microsoft Store (Windows), Mac App Store (macOS), and Linux Desktop** packages now ship as **Light** editions (`TEALKIT_LIGHT=true`) with embedded on-device `llamadart` / `llama.cpp` native binaries removed (**Embedded (on-device)** is hidden in LLM settings; connect to Cloud APIs or external local inference servers like `llama.cpp`, Ollama, LM Studio, or vLLM). Direct/sideload downloads on [tealkit.dev](https://tealkit.dev) offer **both Full and Light** installers for Windows (`tealkit_windows_setup.zip` / `tealkit_windows_light_setup.zip`) and macOS Direct (`TealKit-macos-direct.dmg` / `TealKit-macos-direct-light.dmg`), while **Android, iOS, and Headless Server** remain **Full**.

---

## 🗺️ High-Level System Architecture

TealKit is designed as a hybrid ecosystem: a Flutter-based client app that runs locally on user devices, and a headless Dart server daemon that can run 24/7 in cloud/local VPS Docker containers.

![TealKit Architecture](images/tealkit_architecture.png)

### 🧩 TealKit Coder Ecosystem Architecture

TealKit's autonomous coding agent runs seamlessly across four synchronized surfaces — **TealKit App (Desktop & Mobile)**, **TealKit CLI (`tealkit.exe`)**, **VS Code Extension (`cli.vscode`)**, and **Visual Studio 2022 & 2026 Extension ([Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=tealkit.tealkit-vs))** — all sharing `~/.tealkitcoder/` configs, `.env` variables, project-scoped `.tealkit/` sessions & episodic memory, and the native `dart_mcp_core` engine.

![TealKit Coder Ecosystem Architecture](images/tealkit_coder_ecosystem.jpg)

### 🌐 AI & Flutter MCP Ecosystem

TealKit is built on the open-source [**flutter_mcp_suite**](https://github.com/lschaffer/flutter_mcp_suite) foundations (`dart_mcp_core`, `flutter_ui_mcp_core`, `flutter_ui_mcp`, `flutter_ui_mcp_embedded`) — the same modular core powering enterprise applications in **ThiesCloud** alongside local beyond-RAM inference engines (`hypura` / `hypura_vk`).

![AI & Flutter MCP Ecosystem](images/portfolio_ecosystem.jpg)

---

## 🎥 Latest Videos

> 📺 **Interactive Video Promo Panel**: Explore all latest demo videos and watch interactive previews directly on [tealkit.dev](https://tealkit.dev).

* **Building a Windows Vulkan LLM Engine (Hypura) with TealKit Coding Mode + Claude Code CLI (Sonnet 5.5)**
  https://youtu.be/G24LYZXz8p4

* **AI Coding From Mobile: Porting Hypura (macOS) to Linux & Windows (Vulkan) with TealKit + Hetzner AI (Part 1)**
  https://youtu.be/LOJvz0ypmnE

* **Tealkit CLI Coding Agent in Visual Studio — Modernize .NET WinForms (Part 1)**
  https://youtu.be/9-V3Goqh1v4

* **How to Install TealKit Linux (.deb) on Ubuntu Desktop — Quick Setup Guide**
  https://youtu.be/mGOyhgthQxI

* **TealKit Weather Card Skill: AI Renders Next-Hours Forecast as HTML on Android**
  https://youtube.com/shorts/nQnf1FyxVeI

* **Local AI Beyond RAM Limits: TealKit + Hypura 24B Test on Mac Mini M4 Pro**
  https://youtu.be/qxTgzRVIC_A

* **Tealkit Multi-Agent System in Action — Full Demo on ARM64 Mac Mini M4 Pro**
  https://youtu.be/i28xrFum3KM

* **TealKit Playground: Importing Hermes Agent Skills & Auto-Detecting Missing Tools**
  https://youtu.be/EUQEFbf4UT0

* **Tealkit Android: Filesystem Report — Nemotron 120B via DeepInfra**
  https://youtube.com/shorts/RYRb_WZW3sQ

* **Tealkit Android: EU CO₂ Statistical Report using Skill**
  https://youtube.com/shorts/YQRj-xtX610

---

## 🆕 What's New

* **🧩 New: TealKit Coder for Visual Studio 2022 & 2026 (`cli.vs` `v0.1.5`) & Local `llama.cpp` Tool-Calling Fixes (v3.0.5)** — Launched the native **Visual Studio 2022 & 2026** VSIX extension ([**Visual Studio Marketplace**](https://marketplace.visualstudio.com/items?itemName=tealkit.tealkit-vs) | [`cli.vs`](https://github.com/lschaffer/tealkit/tree/master/cli.vs)) bringing TealKit's autonomous coding agent, EU sovereign & local LLMs, MCP servers, Skills, Episodic Memory, and native Visual Studio side-by-side diffs into a dockable WebView2 Tool Window. Also upgraded to **`dart_mcp_core: ^1.5.23`** / **`flutter_ui_mcp*: ^1.5.28`** (fixing Qwen3-Coder, Qwen2.5-Coder 14B, Gemma4 12B & OmniCoder tool calling on `llama.cpp` with early mid-stream textual tool-call stop), refreshed **TealKit CLI (`v1.4.21`)** & **VS Code Extension (`v0.1.25`)**, and modernized 60+ core dependencies.
* **🇪🇺 Dedicated EU Sovereign Providers (v3.0.2)** — Added first-class European AI providers (**🇪🇺 Hetzner AI**, **🇪🇺 Melious AI**, and **🇪🇺 Mistral AI**) pinned at the top of the provider dropdown across the **TealKit App**, **TealKit CLI (`v1.4.18`)**, and **VS Code Extension (`v0.1.22`)**, with automatic EU endpoint presets (`inference.hetzner.com/v1`, `api.melious.ai/v1`), `Hetzner AI` as the default for new profiles, and automatic model-field reset when switching providers.
* **💻 Coding Agent Improvements — Desktop UI, CLI `v1.4.18` & VS Code `v0.1.22` (v3.0.2)** — Major upgrade across all coding surfaces:
  * **Built-in Desktop Git Diff UI & Resizable Tabbed Panel**: Coding Mode now features a tabbed right side panel (**Git Diff** left tab + **Agent Inspector** right tab) with a draggable vertical resize splitter, live branch/changed-file list, `Source + Diff`, `Inline Diff`, and `Side-by-Side` diff modes, plus a fullscreen **Show Diff** modal.
  * **Project-Scoped Sessions & Crash Resilience**: Coding sessions now live in `<project>/.tealkit/sessions/` with configurable **Max Session Files (`1–100`)** and **Max Reload Messages (`10–500`)** (turn-aligned tail trim), a shrink-protection guard preventing session overwrite/corruption, preserved Playground state across sidebar tab switches, and automatic workspace folder & Coding Mode restoration on restart.
  * **Project-Scoped Episodic Memory Archive**: Memories are persisted per-file in `<project>/.tealkit/memory/` with **Archive Current Chat** and **per-file deletion** in both the Desktop App and the **TealKit Coder VS Code Extension (`v0.1.22`)**.
  * **Pure-Dart `fs_grep`, Configurable Shell & Performance**: Added pure-Dart **`fs_grep`** (no external `ripgrep`/`grep` required), configurable **Default Terminal Shell** (Windows default: `powershell`, plus `pwsh`, `cmd`, `git-bash`, or custom executable), per-profile **Request Timeout** & **Reasoning Effort**, `dart_mcp_core: ^1.5.21` context compression fixes, and desktop GPU/rebuild optimizations.
* **⚠️ Breaking Changes — SQLite + `sqlite_vector` Engine Migration & Desktop Store Light Editions (v2.4.0+170)** — Replaced DuckDB across both the **Client App** (`mobile_ai_agent.sqlite`) and **Headless TealKit Server** (`tealkit_server.sqlite`) with **SQLite + `sqlite_vector` + FTS5** hybrid RAG. Existing users **must launch v2.4.0+ once** for automatic DuckDB → SQLite migration (interactive startup popup in Client App; silent startup migration in `tealkit_server`) before DuckDB is removed in the next release, and click **Re-index** once for local Document / Web-Crawl RAG. **Microsoft Store, Mac App Store, and Linux Desktop** builds now ship as **Light** editions without embedded `llamadart` native libraries (hidden in LLM settings), while **Android, iOS, Headless Server**, and **Full Windows Sideload / macOS Direct** installers retain `llamadart: ^0.20.0` GGUF inference. Also ships `tealkit_cli` v1.4.7 & `tealkit-vscode` v0.1.9 (`dart_mcp_core: ^1.5.13`) and mobile Settings Vault (Tresor) restore fixes.
* **Specialized Sub-Agents Catalog & Database Persistence (v2.2.0+159)** — Built-in catalog of 5 specialized sub-agents (`unit_tester`, `git_auditor`, `web_researcher`, `code_scout`, `c_analyzer`) with SQLite database persistence, Server Mode REST API sync, template selection dropdowns in Assistant settings and Workflow Editor, and CLI coder integration.
* **Human-in-the-Loop Tool Permissions & Architect Plan Guard** — Interactive permission toggles (Read, Write, Execution, Network) and plan mode file modification protections.
* **Autonomous Sub-Agents & Delegation (v2.1.0+158)** — Primary workflow agents can dynamically delegate specialized sub-tasks to child sub-agents (`delegate_task`) with isolated conversation contexts, custom LLM profile routing, and configurable turn and tool-call safety limits. Features 1-click `[+ Clone]` worker creation and quick role presets (`+ Code Reviewer`, `+ Web Researcher`, `+ Doc Searcher`) in the Workflow Editor, along with tree branching connectors (`├──`, `└──`) in the Visual Flow Designer.
* **Shared Workflow Memory Store** — DuckDB-backed persistent memory (`workflow_memory_store` table) enabling real-time knowledge sharing and coordination across primary and sub-agents using native `store_memory` and `recall_memory` tools with global or workflow-scoped memory.
* **Assistant UI Modernization & Coding Agent (`flutter_ui_mcp: ^1.5.1`, `dart_mcp_core: ^1.5.1`)** — Streamlined top bar actions, responsive 95% desktop settings dialog, searchable model selector with inline endpoint reload (`Icons.refresh_rounded`), and dedicated Desktop Coding Agent button.
* **RAG Overhaul & Web-Crawl** — Renamed "website search" to **Web-Crawl** (`web_crawl`), auto-enables document search and web-crawl tools upon RAG activation, and parses localized search queries to route directly to DuckDB vector and text indices.
* **Database & Preferences Storage Delegate** — All assistant settings, LLM profiles, skills, workflows, and tool configurations are stored directly in TealKit's persistent database and user preferences.
* **Multi-Day Weekly Cron Scheduler** — Fully supports multi-day weekly schedules (e.g. `0 10 * * 1,4` for Mondays & Thursdays) and range syntax in both local client and headless server modes, correctly firing only on selected days instead of falling back to daily executions.
* **Document Index Google Drive & SAF Responsive Layout** — Prevents layout overflows from long Android SAF and Google Drive tree URIs (`content://com.google.android.apps.docs.storage/tree/...`). Folders are cleanly labeled with ellipsis truncation, and tapping any folder card opens a detailed path inspection dialog with a quick red **Remove** action.
* **Website Crawl Subpath Support** — Index subpaths for web domains (e.g. `pub.dev/packages/trina_grid` alongside root domains). Website chips adaptively truncate in mobile viewports, and tapping them opens a full URL viewer with a red **Remove** action.
* **TealKit CLI v1.1.0 & Autonomous Coding Agent (`tealkit code`)** — Interactive Claude Code / Roo Code style terminal coding agent with **Architect (`/plan`)**, **Code (`/code`)**, and **Ask (`/ask`)** modes. Supports multi-turn codebase exploration, structured **`tasks.md`** planning, custom **`tealkit_agent.md`** instructions, and native pure-Dart tools (`fs_find`, `fs_read_file`, `fs_write_file`, `fs_replace_text`, `terminal_exec`) now shared across CLI, Desktop, and Server through `dart_mcp_core`. See the [TealKit CLI Guide](cli/README.md).
* **Agentic Skill Interoperability (v1.4.6)** — Export and import workflows as standardized, compliant skills under the `agentskills.io` specification. Workflows containing custom Python scripts are automatically packaged as `.zip` files containing `[workflow-name]/SKILL.md` and script files under `scripts/` (e.g. `main.py` and `requirements.txt`). On import, the ZIP is parsed, and any custom scripts are restored to your local registry. Compatible with active local or remote server databases.
* **Playground Auto-Skills** — Saving and testing workflows in the Playground now automatically compiles and saves them as compliant skills when converted to workflows. Includes automatic duplicate overwrite warnings and filename customization dialogs.
* **Workflow Visual Builder** — An interactive 2D flowchart canvas with zoom, pan, and auto-centering to easily design, configure, and visualize workflow orchestrations.
* **Workflow Orchestration** — Build complex multi-workflow pipelines and workflows with sequential or conditional routing rules.
* **Seeded Default Python Tools** — TealKit now automatically seeds **3 default Python tools** (`csv_analyzer`, `json_query`, and `text_classify`) on first run in both Desktop and Serverless/Server modes, giving you instant data profiling, querying, and classification capabilities using stdlib-only scripts with no extra setup required.
* **Multi-Modal Toggles & Dynamic Overrides** — Easily switch between multi-modal and pure text models in settings (LLM 1, LLM 2, Embedded, Playground, and Task Editor). A new manual toggle allows overriding detected defaults to control whether the attachment button is displayed in the chat interface.
* **Model Prefetching & Autocomplete** — Query and prefetch the list of actual available models directly from Ollama, OpenAI, OpenAI-compatible, and Mistral endpoints, populating autocomplete lists inside settings dynamically.
* **Improved Attachment Handling** — Intelligent pre-processing automatically extracts text content (including PDF/text parsing) and appends/inlines it directly into the prompt context for models operating in text-only mode.
* **macOS Direct Download (Unsandboxed)** — A new direct download installer (`TealKit-macos-direct.dmg`) is now available for macOS. This version runs with the macOS App Sandbox disabled, allowing TealKit to access your host's PATH and run local Python (`uv`, `pip`) and Node.js (`npm`, `npx`) MCP servers directly. The standard Mac App Store version remains sandboxed for maximum security; if you attempt to configure local tools in sandboxed mode, the app will automatically detect the sandbox restriction and provide a link to get the direct version. See the [macOS Direct Download Guide](macos_direct_download.md) for download links and installation instructions.
* **Install Any MCP Server** — Add any Node.js or Python MCP server not listed in the registries (GitHub, Glama, PulseMCP, Smithery) using a simple guided dialog.
* **Auto-Generated function hints** — TealKit now automatically generates a **function hint** for every MCP tool — a concise, model-optimised usage hint that tells the LLM exactly how and when to call that tool. function hints are **size-aware**: a compact one-liner is generated for small/embedded models (≤ 7 B parameters) and a richer, detailed description for larger models; the right variant is selected at runtime based on your active LLM. Tap the **✨ (sparkle)** icon on any MCP server card to auto-generate function hints via the LLM, or tap the **🧠 (brain)** icon to open the per-function hint editor and fine-tune them manually. A new **👁️ Preview Full Prompt** button (eye icon) in every workflow editor shows the complete effective system prompt — including all injected function hints — in an editable dialog; tap **Apply to prompt** to write changes back to the workflow.

* **Multi-step Prompt Editor** — prompt splitting is now a first-class visual editor everywhere a prompt is entered: Playground, workflow task editor, and Chat input. Each step appears as its own text box with a "Step N" divider. A per-step tool selector lets you choose exactly which tools are available for that step. Tools are grouped by toolset (Toolbox, Gmail, Weather MCP, etc.) — each tool can be checked or unchecked individually, or you can tap **All** on a group to enable every tool in it at once. **Select all** / **None** buttons act across all groups. Each step therefore exposes only the exact tools it needs, keeping the model's context focused. Add or remove steps with one tap — no need to type the `++#++` separator manually. When a step runs with no tools, its LLM text response is automatically captured and forwarded as `${tool_result}` to the next step, so fetch → format → visualise pipelines work seamlessly even when the middle step is a pure reformatter.

  See the [decision guide below](#-prompt-splitting-vs-workflow-chaining) on when to use Prompt Splitting vs workflow Chaining.

* **Server Mode** — run the TealKit Server as a headless daemon on any always-on Linux device: an NVIDIA Jetson Nano Super, a Mac Mini M4 Pro, a Raspberry Pi, a home-lab VM, or a cheap VPS. Your phone or desktop app connects remotely via a secure API key while all scheduled tasks, automations, and pipelines run 24/7 without the app being open. The server talks to any LLM on a separate GPU-capable machine over the local network — keeps your data home and your compute yours. Ideal for Home Assistant control, server monitoring, daily report generation, or any long-running headless pipeline. A ready-to-deploy, security-hardened Docker image and a one-command setup script will be available to download and install directly on your local device — no registry login required, just download, `docker load`, and run.
* **Embedded (on-device) models** — download and run GGUF models directly on your device with zero cloud dependency, and now also **fully supported inside the TealKit Server app**. Browse the HuggingFace catalog or add any GGUF URL, select CPU / Partial GPU / Full GPU offloading per model, and run inference without an API key or internet connection. Best suited for formatting, translation, and summarisation in **Chat Mode**; tool calling requires a model trained for function calling **and** sufficient GPU VRAM to load it fully. Go to *Settings → Embedded Models* to get started.
* **Advanced LLM Parameters** — Top-k, top-p, repeat penalty and seed are now configurable in the global LLM Settings dialog (both LLM 1 and LLM 2 tabs) and in the per-task editor. Leave any field blank to use the provider's built-in default. Useful for fine-tuning output diversity and reproducibility — especially with local Ollama models where these parameters have a direct impact on generation quality.
* **Chat Mode** — A new toggle in Playground and workflow settings (Basic tab) that bypasses the system prompt and all tools, forwarding your message directly to the LLM. Perfect for SLMs doing pure text work — translations, formatting, summarisation — where tool overhead adds latency without benefit.
* **workflow Chaining (conditional & unconditional)** — Chain workflows with or without an LLM-evaluated condition. Unconditional chaining always passes the result to the next workflow. Conditional chaining evaluates an expression and routes to different follow-up workflows depending on the outcome. The triggering workflow's output is injected at the `${task_result}` placeholder in the chained workflow's prompt.
* **Stop After Tool Call** — New option in workflow and Playground settings. When enabled the workflow runs exactly one tool call, then stops — handing the raw tool output directly as `${task_result}` to the next chained workflow without any further LLM processing. Ideal for data-extraction pipelines where you want unmodified tool output to flow into a downstream workflow.

---

## 💻 Platforms

| Platform | |
| :--- | :--- |
| **Android** | [<img src="https://play.google.com/intl/en_us/badges/static/images/badges/en_badge_web_generic.png" height="40" alt="Get it on Google Play"/>](https://play.google.com/store/apps/details?id=at.ls.gr.tealkit) |
| **Windows** | [<img src="https://get.microsoft.com/images/en-us%20dark.svg" height="40" alt="Get it from Microsoft"/>](https://apps.microsoft.com/detail/9nb8trlrgwr2) &nbsp; [![Windows Direct MSIX](https://img.shields.io/badge/Windows-Direct%20MSIX%20Setup%20(.zip)-0078D4?logo=windows&logoColor=white)](https://tealkit.dev/#windows-download) &nbsp; [Direct Download from tealkit.dev (no Store)](https://tealkit.dev/#windows-download) |
| **macOS** | [<img src="https://developer.apple.com/assets/elements/badges/download-on-the-app-store.svg" height="40" alt="Download on the App Store"/>](https://apps.apple.com/at/app/tealkit-private-ai-agents/id6760420939) |
| **iOS** | [<img src="https://developer.apple.com/assets/elements/badges/download-on-the-app-store.svg" height="40" alt="Download on the App Store"/>](https://apps.apple.com/us/app/tealkit-private-ai-agents/id6760420939) |
| **Linux** | [![Download for Linux](https://img.shields.io/badge/Linux-Ubuntu%20%2F%20Debian%20%26%20tar.gz-2ea44f?logo=linux&logoColor=white)](https://tealkit.dev/#linux-download) &nbsp; [Download from tealkit.dev](https://tealkit.dev/#linux-download) |

---

## 📸 Desktop Mode Screenshots

### 🎮 Playground
The central AI Playground — test prompts, switch between LLM 1 / LLM 2 and embedded models, and iterate before saving as an automated workflow.

![Desktop Playground](https://lschaffer.github.io/tealkit/images/repo/desktop_playground.png)

### 💻 Coding Assistant (`/code`, `/plan`, `/ask`, `/rag`)
Inspect repositories, analyze project architecture, run workspace tools, and plan or implement code changes directly in the desktop Assistant with live Agent Inspector telemetry, cost/token tracking, and Human-in-the-Loop tool approvals.

![Desktop Coding Assistant — Architecture & Planning](https://lschaffer.github.io/tealkit/images/repo/desktop_coder/desktop_coder_plan2.png)

| Coding Implementation (`/code`) | |
|---|---|
| **Toolchain Audit & Implementation Plan** — Inspecting host build requirements, detecting missing dependencies, and proposing next steps | ![Desktop Coding Assistant — Toolchain Audit](https://lschaffer.github.io/tealkit/images/repo/desktop_coder/desktop_coder_impl1.png) |
| **Autonomous Setup & Build Verification** — Installing/verifying toolchains, fetching submodules, applying fixes, and smoke-testing builds across 250+ tool calls | ![Desktop Coding Assistant — Build Verification](https://lschaffer.github.io/tealkit/images/repo/desktop_coder/desktop_coder_impl2.png) |
| **Human-in-the-Loop File Edits** — Interactive `Accept` / `Deny` / `Always Allow` approval for `fs_replace_text` with full arguments and live Agent Inspector logs | ![Desktop Coding Assistant — Human-in-the-Loop Approval](https://lschaffer.github.io/tealkit/images/repo/desktop_coder/desktop_coder_impl3.png) |
| **Built-In Git Diff UI (Side-by-Side / Inline / Source + Diff)** — Resizable `Git Diff` / `Agent Inspector` panel with live changed-file counts, branch status, stage/discard actions, and fullscreen Side-by-Side diff modal | ![Desktop Coding Assistant — Git Diff UI](https://lschaffer.github.io/tealkit/images/repo/desktop_coder/desktop_coder_impl4_gitui_diff.png) |

### ✏️ Workflow Editor

| workflows | |
|---|---|
| **workflows** — Browse workflow in local mode or headless mode workflows in the connected server | ![Server workflows](https://lschaffer.github.io/tealkit/images/repo/desktop_server_mode_agents.png) |
| **workflow History** — Review past runs and outputs | ![Server History](https://lschaffer.github.io/tealkit/images/repo/desktop_server_mode_agent_hist.png) |
| **Manual Execution** — Trigger workflows on-demand with custom input | ![Manual Exec](https://lschaffer.github.io/tealkit/images/repo/desktop_server_mode_agent_manual_exec.png) |

| Workflow Editor Tabs | |
|---|---|
| **Tools** — Per-step tool selector, grouped by toolset (Toolbox, Gmail, MCP any registered or in app created MCP server) | ![Tools](https://lschaffer.github.io/tealkit/images/repo/desktop_agent_editor_tools.png) |
| **Prompts** — Multi-step visual prompt editor with step-by-step tool selectors, stop after tool call, chat mode, any tool can be enabled/disabled from the preselected toolsets | ![Prompts](https://lschaffer.github.io/tealkit/images/repo/desktop_agent_editor_prompts.png) |
| **Chaining** — Conditional or unconditional workflow chaining with `${task_result}` injection | ![Chaining](https://lschaffer.github.io/tealkit/images/repo/desktop_agent_editor_chaining.png) |
| **Schedule** — Cron-based scheduling for fully autonomous background execution | ![Schedule](https://lschaffer.github.io/tealkit/images/repo/desktop_agent_editor_schedule.png) |
| **LLM** — Use preconfigured LLM1, LLM2 or configure workflow based from any provider including embedded models. Advanced LLM parameters (top-k, top-p, repeat penalty, seed) per task | ![LLM Settings](https://lschaffer.github.io/tealkit/images/repo/desktop_agent_editor_lllm.png) |
| **Output** — Multi-channel output | ![Output](https://lschaffer.github.io/tealkit/images/repo/desktop_agent_editor_output.png) |

### ⚙️ Settings
Comprehensive settings panels for every aspect of TealKit.

| Settings Panels | |
|---|---|
| **General Settings** | ![Settings](https://lschaffer.github.io/tealkit/images/repo/desktop_settings.png) |
| **Data Sources** — Configure DuckDB/RAG document sources, configure web site search API and website crawl (inbuilt tools) | ![Data Sources](https://lschaffer.github.io/tealkit/images/repo/desktop_settings_datasources.png) |
| **MCP Registry** — Browse GitHub, Glama, Smithery, PulseMCP registries | ![MCP Registry](https://lschaffer.github.io/tealkit/images/repo/desktop_settings_mcp_registry.png) |
| **Server Mode — LLM & Embedded** — LLM configuration for server-side workflows | ![Server LLM](https://lschaffer.github.io/tealkit/images/repo/desktop_server_mode_settings_llm_embedded.png) |
| **Server Mode — MCP** — MCP server connections in server mode | ![Server MCP](https://lschaffer.github.io/tealkit/images/repo/desktop_server_mode_settings_mcp_part.png) |

### workflow orchestration & visual editor

| Workflow Orchestration & Visual Editor | |
|---|---|
| **Visual Builder (Desktop)** — Multi-workflow pipeline with conditional routing rules | ![Visual Builder](https://lschaffer.github.io/tealkit/images/repo/agent_orchestration/desktop_multi_agents_conditional.png) |
| **Visual Builder (Desktop)** — Multi-workflow pipeline live execution| ![Visual Builder](images/repo/agent_orchestration/tealkit_visbuilder_cond_run.gif) |
| **Workflow List (Mobile)** — Overview of configured workflows on mobile devices | <img src="https://lschaffer.github.io/tealkit/images/repo/agent_orchestration/mobile_agent_list.png" width="280" alt="Workflow List Mobile" /> |
| **Workflow Routing (Mobile)** — Setup transitions and conditional routes on mobile devices | <img src="https://lschaffer.github.io/tealkit/images/repo/agent_orchestration/mobile_agent_routing.png" width="280" alt="Workflow Routing Mobile" /> |
| **Visual Builder (Mobile)** — Flowchart visualization of the multi-workflow pipelines | <img src="https://lschaffer.github.io/tealkit/images/repo/agent_orchestration/mobile_agent_visual_builder.png" width="280" alt="Visual Builder Mobile" /> |
| **Routing Conditions (Mobile)** — Configure precise conditional rules directly on the canvas | <img src="https://lschaffer.github.io/tealkit/images/repo/agent_orchestration/mobile_agent_visual_builder_condition.png" width="280" alt="Routing Conditions Mobile" /> |
---

## 🚀 Core Capabilities

### 🤖 AI Playground & Flexibility
* **Provider Independent:** Use leading providers like **Google Gemini, OpenAI GPT-5, Anthropic, and Mistral**.
* **🇪🇺 European Privacy & GDPR:** Data sovereignty matters. TealKit works fully with **Mistral AI** — a European provider headquartered in France that processes all data within the EU. Ideal for users and organisations where GDPR compliance is non-negotiable. Just enter your Mistral API key and your prompts never leave European infrastructure.
* **Small Language Models (SLM):** Not every task needs a powerful cloud model. Run lightweight SLMs on your own hardware with **Ollama**, **LM Studio**, or any OpenAI-compatible local endpoint — zero cloud costs, zero data sharing. Or use **Embedded (on-device) models** to download GGUF models directly inside TealKit and run them with no external server at all (*Settings → Embedded Models*). Mark a model as **SLM** in LLM Settings to get a compact, action-focused system prompt that forces the model to call tools immediately instead of explaining its plan. For pure text tasks (translation, formatting, summarisation) enable **Chat Mode** to skip all tools and system prompt overhead entirely — the fastest path from prompt to response for SLMs and embedded models alike. **Important:** Embedded models are most practical for text tasks; agentic tool calling requires a model explicitly trained for function calling **and** enough GPU VRAM (dedicated GPU such as Apple Silicon, Snapdragon 8 Elite, or a discrete GPU) to load the full model — without GPU acceleration, inference on a 3 B+ model can take minutes per response.
* **Dual-LLM Setup:** Configure a secondary LLM (LLM 2) — for example a fast SLM for code tasks — and switch between them directly in the **Playground** with the LLM 1 / LLM 2 selector. Every model behaves differently; use the Playground to compare prompts across models and find the best fit for each task before automating it.
* **Local Intelligence:** Support for **Ollama** models for 100% offline processing.
* **Full Customization:** Tweak model parameters per task and keep token costs predictable.
* **Chat-to-Task:** Test ideas in the chat interface before promoting them to automated tasks.
* **Auto System Prompt:** Select tools and TealKit automatically generates a tailored system prompt via AI — editable before you start.

### 🛠 Built-in AI function hints
* **Document Intelligence:** Local RAG using **SQLite + `sqlite_vector` + FTS5**. Index PDFs, Word, and Excel files for instant hybrid semantic and keyword search across your device.
* **Digital Office:** Deep integration with **Gmail**, **Google Calendar**, **Google Drive**, and universal IMAP/SMTP support.
* **Content & Visualization:** Generate files (TXT, PDF, Excel) and create **Mermaid** diagrams/flowcharts from any data.
* **Web Search & Indexing:** Perform live searches via **SerpApi** or **DuckDuckGo**, and crawl websites for local indexing.
* **Remote Management:** Manage servers via **SSH** on all platforms. On Desktop, generate and execute **Bash scripts** locally (Linux/macOS) or **PowerShell scripts** (Windows).

### ⚙️ Agentic Workflows & Automation
* **Autonomous Execution:** Schedule **cron-based** tasks that run in the background, even when the app is closed.
* **Multi-step Prompt Editor:** Use the visual step editor (available everywhere a prompt is entered — Playground, workflow task editor, Chat input, and Server Mode) to split a single task into sequential steps. Each step is a full LLM call. Per-step tool selectors let you choose exactly which tools each step can use — tools are grouped by toolset (Toolbox, Gmail, Weather MCP, etc.) and each can be toggled individually or all at once per group, so every step is exposed to only what it needs. `${tool_result}` injects the previous step's tool output or LLM response (when no tool was called) into the next step. Ideal for small and local models that benefit from single-purpose, focused micro-steps rather than long multi-goal prompts.
* **workflow Chaining:** Build multi-workflow pipelines — with or without conditions. Chain workflows unconditionally to always pass results forward, or add an LLM-evaluated condition (e.g., "If X is found, escalate, otherwise archive"). The triggering workflow's output is available as `${task_result}` in the chained workflow's prompt. Combine with **Stop After Tool Call** to pass raw tool output (e.g., SSH command result, web scrape) directly to the next workflow without LLM reformatting.
* **Multi-Channel Output:** Save results to local storage, or send them via **Email, Slack, or WhatsApp** (with attachments).

---

## 🔀 Prompt Splitting vs workflow Chaining

| | Prompt Splitting (`++#++`) | workflow Chaining |
|---|---|---|
| **Setup** | One workflow, one prompt field — visual step editor adds/removes steps with per-step tool mode controls | Multiple separate workflows |
| **Model per step** | Same model for all steps | Different model per workflow |
| **Conditional branching** | No | Yes (LLM-evaluated condition) |
| **Scheduling** | One schedule, one task | Each workflow can have its own schedule |
| **`${tool_result}` / `${task_result}`** | Injects previous step's raw tool output | Injects previous workflow's full output |
| **Best for** | Small/local models needing focused single-step prompts; sequential fetch → format → summarise within one workflow | Complex cross-model pipelines; conditional routing; different output channels per step; large workflows where each workflow runs on its own schedule |

---

## 💡 Real-World Examples

### 📱 All Platforms (Mobile + Desktop)

| Scenario | Tools | Overview |
| :--- | :---: | :--- |
| **The Weather Card (Skill Wizard)** | Weather MCP + Agent Skills | Build an automated weather workflow on Android that renders an HTML card in the mobile browser using a template skill created with the built-in Skill Wizard and tested with interactive test. [▶ Watch demo](https://youtube.com/shorts/nQnf1FyxVeI) |
| **The Disk Guardian** | SSH + Email | Two chained workflows monitor your server autonomously. workflow 1 runs a remote shell script to check disk usage on `/dev/sda1`; if usage exceeds the threshold, it triggers workflow 2 — which generates a styled HTML "Disk Warning" email and sends it automatically. [▶ Watch demo](https://youtube.com/shorts/WVhGGEkrO8Q) |
| **The Document Oracle** | RAG / DuckDB | Index local technical documentation folders into an on-device DuckDB vector store. Ask a semantic question to find documents about a specific sensor — results returned as an HTML table with document name, line, and excerpt. Then extract detailed information from any result as structured Markdown. [▶ Watch demo](https://youtu.be/Kd5ZGAA1Ufg) |
| **The File Monitor** | SSH + Ollama | The SLM generates a shell script on the fly to check for newly uploaded files in a target folder within the last N hours. The script is validated in the playground, packaged into a scheduled workflow, and runs automatically against a remote Linux server. [▶ Watch demo](https://youtu.be/U16z-iDifVU) |
| **The Assistant** | Gmail + Calendar | Searches Gmail for mobile provider invoices from the current year, summarizes the costs, and automatically creates a Google Calendar entry if the total exceeds a set threshold. [▶ Watch demo](https://youtube.com/shorts/aFYEG2Xb3aY) |
| **The Travel Planner** | Weather + Web Search | Checks the 2-day weather forecast for a destination. If the average temperature exceeds 12°C, the workflow searches for cheap flight and train tickets — combining forecast data with live web results in one prompt. [▶ Watch demo](https://youtube.com/shorts/hArRzLPjHTM) |
| **The Smart Home Assistant** | Weather + Home Assistant MCP | Fetches the 12-hour weather forecast for your location. If the average temperature is above 14°C, sets the Ecobee target range to 18–22°C; otherwise 21–23°C. Runs hourly to keep your thermostat automatically in sync with outdoor conditions. [▶ Watch demo](https://youtu.be/9skCLFxj1w8) |
| **The Cost Analyst** | IMAP + Excel | Searches email for this year's invoices from a mobile provider, extracts invoice line items automatically, and stores structured results in an Excel file. Runs once per month on schedule — then sends the current Excel balance by email. [▶ Watch demo](https://youtube.com/shorts/lznwpNNrJqE?feature=share) |
| **The Fare Scout** | SerpAPI + Email | Uses web search tools via SerpAPI to find train tickets to Trieste for next weekend. Extracts and compares relevant price options, then generates a clean formatted HTML summary report. Applies a threshold rule — sends the email only if the price is below your configured budget. [▶ Watch demo](https://youtu.be/YrWvgUMoers) |
| **The News Briefing** | Server Mode + MCP Registry + Email | An Android phone connects to a headless server on a cloud Linux VM (also works on Raspberry Pi, Jetson, Mac mini, or any local device). From the mobile UI, browse the GitHub MCP tool registry, download a Python website-fetcher tool, and register it into the server — no SSH, no terminal. Create an workflow that fetches today's top headlines from orf.at, parses them, and delivers the result by email. Full daily news briefing, controlled from your phone. [▶ Watch demo](https://youtube.com/shorts/R6D8wIStIsU?feature=share) |
| **The CPU Reporter** | SSH + Embedded + SFTP | Three chained workflows running on embedded (phi-4-instruct Q6 on Android) and a local SLM (Ministral-3b via Ollama on Mac Mini M4 Pro) build a live server report with no cloud AI. workflow 1 runs a remote `cpu_usage` shell script over SSH for 20 seconds, collecting timestamped CPU samples. workflow 2 formats the raw output as a structured JSON list. workflow 3 generates an HTML line chart from the dataset and uploads the files to the Linux server via SFTP. [▶ Watch demo](https://youtube.com/shorts/Nlw16DYAfhI) |
| **Tealkit Headless Mode: Mobile UI + Private Cloud Server + Remote MCP Automation** | Server Mode + Remote MCP + SFTP | TealKit Server runs in a private Linux mini-cloud behind a proxy while the Android app acts as the UI. A third-party remote MCP server provides weather sensor and battery data; a mobile-configured workflow collects daily battery levels and uploads reports to SFTP. This demonstrates private, self-hosted automation with distributed MCP integration and a mobile-first control flow. [▶ Watch demo](https://youtu.be/AzwQqqbGTLo) |

### 🖥 Desktop Only

#### 🐙 GitHub Integration

| Scenario | Tools | The Workflow |
| :--- | :---: | :--- |
| **The GitHub Reporter** | GitHub MCP + FTP | Install the Node.js GitHub MCP server from GitHub in TealKit with your access token. Create a task: *"Scan this repository for changes since yesterday, write a formatted summary to a text file, and upload it to an FTP server"*, scheduled **daily at 08:00**. |

#### 🪟 Windows Administration

| Scenario | Tools | The Workflow |
| :--- | :---: | :--- |
| **The Downloads Janitor** | PowerShell + Email | **Step 1 — Script:** In the **PowerShell Script Library**, generate a script named `old_files` with prompt *"Accept a parameter DaysOld. Scan the current user's Downloads folder for files older than DaysOld days. Output each file as: path \| modified date \| size in KB. Sort ascending by modified date."* **Step 2 — Following workflow:** Create an workflow named `old_files_alert` with **Following workflow mode** enabled and prompt *"You receive a list of old files. Send an email with subject 'Old files in Downloads' and the list formatted as an HTML table."* **Step 3 — Main workflow:** Create a task using the **PowerShell** tool, prompt *"Call old_files 30. Format the output as a Markdown list."*, enable **workflow Chaining** with condition *"list count > 10"*, link to following workflow `old_files_alert`, scheduled **daily at 07:00**. |

---

## 🔌 Extensibility — Add Any function hint, Connect Any Service

TealKit is an **open agentic platform**: every capability not built-in can be added as a custom AI function hint or by connecting a third-party MCP server — no boilerplate, no backend required.

### Your Own AI function hints

| function hint Type | Platform | What You Can Do |
| :--- | :--- | :--- |
| **JavaScript** | All (Mobile + Desktop) | Write sandboxed custom function hints directly in the app — no server, no install needed. |
| **Bash / Shell Script** | Desktop — Linux & macOS | Generate and run shell scripts locally; stdout/stderr feed straight back into the workflow. |
| **PowerShell Script** | Desktop — Windows | Generate and execute PowerShell scripts for full Windows automation from a single prompt. |
| **Python MCP Server** | Desktop — all OS | Build complete MCP servers with the built-in editor, instant reload, and full library access. |

> **Syntax-highlighted code editor:** All script libraries (JS, Bash, Python, PowerShell) include a full-screen code editor with syntax highlighting and one-tap expand — making it easy to review, tweak, or copy generated scripts before saving.

### Connect to Existing MCP Servers

| Method | Platform | How It Works |
| :--- | :--- | :--- |
| **Import from GitHub** | Desktop | One-click install of any Node.js or Python MCP server straight from a GitHub repository URL. |
| **npm / PyPI Registries** | Desktop & Server Mode | Install any other MCP server package directly from npm or PyPI using a simple guided dialog. |
| **Glama** | All | Browse the Glama registry inside TealKit and connect any listed server with a single tap. |
| **Smithery** | All | Search the Smithery catalog directly from the app and register cloud-hosted MCP servers instantly. |
| **PulseMCP** | All | Discover servers from the PulseMCP directory and add them to your workflow's toolset in one step. |
| **Custom URL** | All | Paste any MCP server URL (SSE or HTTP) to connect private or self-hosted servers. |

**No TealKit Cloud.** Your private data, files, settings, and credentials remain in your device's secure storage. You choose the third-party providers you trust.

---

## ✅ Now Available — Fully Offline with Embedded Models

Run TealKit without any internet connection by loading a GGUF model directly on your device — no API key required. Browse the built-in **HuggingFace catalog**, paste any direct GGUF download URL, choose **CPU / Partial GPU / Full GPU** offloading per model, and chat entirely on-device.

Go to *Settings → On-device models* to download and activate a model. See the [**Embedded Models**](https://lschaffer.github.io/tealkit/guide/#embedded) section in the User Guide for hardware requirements and recommended models.

---

## 📖 Best Practices

See the [**Best Practices**](https://lschaffer.github.io/tealkit/guide/#best-practices) section in the User Guide for tips on reducing token costs, using the script wizards effectively, and choosing the right model for each task.

### 🖥 Multiple Server Instances for Mixed-Frequency workflows

If you run workflows on very different schedules — for example a **monitoring workflow that fires every few minutes** alongside workflows that run once a day or weekly — operate them on **separate TealKit Server instances** (separate Docker containers).

**Why this matters:**
- Each server instance owns its own **DuckDB database**. A high-frequency workflow writing metrics every few minutes will fragment and lock the database in ways that disrupt low-frequency workflows that need long, consistent read windows.
- A short-cycle workflow (interval < 10 min) keeps the inference engine and tool runtime warm continuously. Sharing those resources with a heavy daily pipeline causes unpredictable latency spikes and potential queue saturation.
- Isolating instances ensures a crashed or stuck high-frequency workflow cannot block a critical daily report or scheduled summary.

**Recommended split:**

| Instance | Typical workflows | Suggested schedule |
|---|---|---|
| **Server A — high-frequency** | System monitor, uptime checker, alert watchdog, live dashboard feed | Every 1 – 9 minutes |
| **Server B — low-frequency** | Daily digest, weekly report, scheduled backup, data sync | Hourly, daily, or weekly |

Each Docker container is fully independent — its own data volume, its own DuckDB state. **Implemented in the latest GUI App:** a built-in screen to configure and switch between multiple server instances directly from the app.

> **Tip:** Both instances can share the same Ollama / LM Studio / embedded-model endpoint if your compute host is separate. Only the TealKit Server process and its storage volume need to be duplicated — not the LLM itself.

---

## 🛠️ TealKit CLI (`tealkit_cli`)

TealKit includes a standalone native Dart command-line tool located in [`cli/`](cli/README.md). It allows developers and sysadmins to manage TealKit servers, auto-discover remote configurations, orchestrate tasks, and directly execute **AgentSkills (`SKILL.md`)** in a headless environment.

### Key Capabilities
- **Server Profile Management**: Switch and test connections across development and production servers (`tealkit server`, `tealkit ping`).
- **Configuration Auto-Discovery**: Download server LLM settings, task definitions, MCP registry, and skills directly into local YAML / Markdown files (`tealkit auto-discover all`).
- **Remote Workflow Orchestration**: Trigger remote workflows/agents by name (with spaces) or UUID, poll running status, stream execution logs, and download output artifacts (`tealkit workflow run / logs / download`).
- **Direct Skill Prompt Execution**: Parse any `SKILL.md` (agentskills.io format) and execute multi-step prompt sequences directly with local MCP tools, powered by [`dart_mcp_core`](https://pub.dev/packages/dart_mcp_core) (`tealkit skill run skills/my_skill.md`).
- **Ad-Hoc Prompt Runner & REPL**: Run one-off tool-calling prompts or start an interactive terminal agent chat session (`tealkit prompt run`, `tealkit chat`).

👉 **Read the full guide, practical examples, and command reference in the [TealKit CLI Documentation](cli/README.md).**

---

## 🚀 Coming Soon

- **Prebuilt Docker Images for ARM** — Native ARM64 Docker images optimized for Raspberry Pi 5 (HAT+) and Apple Silicon (Mac M4, M3, M2, M1).

---

## 🔒 Security & Privacy

See the dedicated [**Security & Privacy**](security_privacy.md) document for detailed information on:

- **🔑 Credential Storage** — how API keys, OAuth tokens, SSH keys, and passwords are encrypted and stored per platform (Android Keystore, iOS Keychain, Windows Credential Manager, DuckDB, etc.)
- **🕵️ What Leaves Your Device** — what data is sent to LLM providers and what never leaves the app
- **🖧 SSH Authentication Isolation** — how SSH connections are handled entirely in-process without exposing credentials to the AI model
- **🛡️ Security Best Practices** — MCP server trust guidelines, SSH least-privilege recommendations, workflow automation safety considerations, and vault backup tips

---
**Developed by [L. Schaffer](https://github.com/lschaffer)**