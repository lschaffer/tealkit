# TealKit Usage Examples

Real-life usage scenarios across **TealKit Mobile & Desktop**, **TealKit Coding Agent (Desktop, CLI, VS Code & Visual Studio 2022/2026)**, and **Headless Server Mode**.

---

## Recommended Providers & Models

Instead of locking individual examples to a single model, choose a provider and model tier that matches your privacy requirements and task complexity.

### 🇪🇺 EU Sovereign Providers — EU AI Act (Regulation (EU) 2024/1689) & GDPR-Ready

For European organizations and privacy-conscious developers who require **EU data residency**, **zero training on prompts**, and **EU AI Act (Regulation (EU) 2024/1689) / GDPR (DSGVO)** readiness:

| Provider | Endpoint | Recommended Models | Best For |
|----------|----------|--------------------|----------|
| **🇪🇺 Hetzner AI** | `https://inference.hetzner.com/v1` | `GLM-5.4-Flash` | Fast, cost-effective EU-hosted inference for daily assistant tasks, multi-step workflows, and autonomous coding |
| **🇪🇺 Melious AI** | `https://api.melious.ai/v1` | `Gemma 4 31B` | Sovereign European inference with strong reasoning, tool calling, and multimodal support |
| **🇪🇺 Mistral AI** | `https://api.mistral.ai/v1` | `mistral-medium-latest` | European frontier provider for multilingual drafting, analysis, and structured tool use |

### 🌍 International Cloud Providers (BYOK)

| Provider | Endpoint | Recommended Models | Best For |
|----------|----------|--------------------|----------|
| **OpenAI** | `https://api.openai.com/v1` | `gpt-5.2`, `gpt-5-mini`, `o4-mini` | Complex reasoning, architecture planning, and coding |
| **Anthropic** | `https://api.anthropic.com` | `claude-sonnet-4-6`, `claude-opus-4-7`, `claude-haiku-4-5` | Autonomous software engineering, refactoring, and long-context synthesis |
| **Google Gemini** | `https://generativelanguage.googleapis.com/v1beta` | `gemini-3.8-flash`, `gemini-3.8-pro` | Large-context document/web analysis, multimodal vision, and fast tool execution |
| **DeepInfra** | `https://api.deepinfra.com/v1/openai` | `DeepSeek-V4.1-Flash`, `Gemma 4 31B` | High-speed, low-cost open-weights inference for coding and multi-agent pipelines |

### 🖥️ Local & Private Inference (Zero Cloud Dependency)

Example hardware profile: **Mac Mini M4 Pro (24 GB Unified Memory)** — or equivalent Windows/Linux workstation with Vulkan/CUDA GPU:

| Runtime | Recommended Models | Best For |
|---------|--------------------|----------|
| **Ollama** (`http://localhost:11434`) | `Ministral 14B`, `Qwen 3.8 9B` | **Simpler workflows**: calendar/email summaries, Home Assistant control, SSH checks, and fast single-turn tool calls |
| **Hypura** (beyond-RAM / NVMe-assisted local `llama.cpp` inference) | `Qwen 3.8 27B`, `Gemma 4 26B IT` | **Complex workflows**: multi-step autonomous coding, deep codebase analysis, refactoring, and multi-agent orchestration |

### Quick Workload Guide

| Workload | Expected Context | Recommended Tier |
|----------|-----------------|------------------|
| Quick lookup (weather, Home Assistant, SSH check, email triage) | 8K – 16K | Local Ollama (`Ministral 14B`, `Qwen 3.8 9B`) or `GLM-5.4-Flash` |
| Web research, RAG over PDFs/docs, CSV/Python analysis | 32K – 128K | `GLM-5.4-Flash`, `Gemma 4 31B`, `mistral-medium-latest`, `DeepSeek-V4.1-Flash`, `gemini-3.8-flash` |
| Autonomous Coding Agent (multi-file edits, builds, test loops) | 64K – 256K+ | `GLM-5.4-Flash`, `Gemma 4 31B`, `claude-sonnet-4-6`, `gpt-5.2`, or Local Hypura (`Qwen 3.8 27B`, `Gemma 4 26B IT`) |
| Executive synthesis & complex multi-agent orchestration | 64K – 1M | `claude-opus-4-7`, `gemini-3.8-pro`, `gpt-5.2`, `mistral-medium-latest` |

---

## Autonomous Coding Agent (Desktop Coder, CLI, VS Code & Visual Studio)

TealKit's coding engine runs across four synchronized surfaces sharing `~/.tealkitcoder/` configs and project-scoped `<project>/.tealkit/sessions` + `.tealkit/memory`:

- **TealKit Desktop (Coding Mode)**: Built-in **Git Diff UI** (`Source + Diff`, `Inline`, `Side-by-Side`) + **Agent Inspector** in a resizable tabbed panel, with Head + Tail background session loading.
- **TealKit CLI (`tealkit code`)**: Native terminal coding agent with `/plan`, `/code`, `/ask`, `/rag` modes and headless `tealkit run` automation.
- **VS Code Extension (`tealkit.vscode`)**: Full sidebar chat, LLM/MCP/Skills/Memory/Settings tabs, and native VS Code diff preview.
- **Visual Studio 2022 & 2026 Extension ([TealKit Coder on Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=tealkit.tealkit-vs))**: Dockable WebView2 Tool Window, right-click **Ask TealKit about Selection**, and native `IVsDifferenceService` side-by-side diffs.

### 1. Architect-First Feature Implementation (`/plan` → `tasks.md` → `/code`)

**Scenario:** Plan a new feature safely before modifying production code, then implement and verify it automatically.

> **Step 1 (Architect Mode — `/plan`):**
> "Inspect `lib/services/` and design a rate-limiting middleware for our REST API client. Write a step-by-step checklist in `tasks.md` without modifying source files."

> **Step 2 (Code Mode — `/code`):**
> "Implement the approved checklist in `tasks.md`, add unit tests, and run `dart test` until all tests pass."

| Field | Value |
|-------|-------|
| Surface | Desktop Coding Mode / CLI (`tealkit code`) / VS Code / Visual Studio |
| Built-in Tools | `fs_find`, `fs_grep`, `fs_read_file`, `fs_write_file`, `fs_replace_text`, `terminal_exec` |
| Review Flow | Native Git Diff UI (Desktop) or IDE Side-by-Side Diff Viewer (VS Code / Visual Studio) |

### 2. Legacy .NET / C# Modernization in Visual Studio 2022 & 2026

**Scenario:** Refactor a WinForms form or legacy service method directly inside Visual Studio.

1. Open your `.sln` in **Visual Studio 2026** (or 2022) and open **View → Other Windows → TealKit Coder**.
2. Highlight a legacy method in the C# editor, right-click, and choose **Ask TealKit about Selection**.

> **Prompt:** "Refactor this WinForms event handler into an async `IAppService` method with `CancellationToken` support, update callers across the solution using `fs_grep`, and verify with `dotnet build`."

| Field | Value |
|-------|-------|
| Surface | Visual Studio 2022 & 2026 (`cli.vs`) |
| Built-in Tools | `fs_grep`, `fs_read_file`, `fs_replace_text`, `terminal_exec` (`dotnet build` / `dotnet test`) |
| Attached Skill | `dotnet-engineer-skill.md` |

### 3. Autonomous Sub-Agent Code Review & Test Generation

**Scenario:** Delegate specialized sub-tasks (`code_scout`, `unit_tester`, `git_auditor`) from a single coding prompt.

> **Prompt:** "Use `git_auditor` to inspect my uncommitted changes for security or null-safety issues, and delegate to `unit_tester` to add missing regression tests for every changed service."

| Field | Value |
|-------|-------|
| Surface | Desktop Coding Mode / CLI / VS Code / Visual Studio |
| Capabilities | `delegate_task` isolated sub-agent contexts + Episodic Memory archiving in `.tealkit/memory/` |

### 4. Headless CLI Automation (`tealkit run`)

**Scenario:** Run a repeatable repository check from a terminal or CI script without opening an IDE.

```powershell
tealkit run --workspace . --mode ask "Audit all public API endpoints for missing auth checks and write a markdown summary."
```

---

## Mobile (Android / iOS) & Desktop (Assistant Mode)

TealKit runs in **local UI mode** on both mobile and desktop — the Flutter app handles built-in tools directly (email, calendar, local SQLite + `sqlite_vector` RAG, web search/crawl, SSH, Home Assistant, image generation, etc.) without any separate backend.

Optionally, connect the app to a remote **TealKit Server** (headless Dart daemon in Docker) for 24/7 scheduled workflows and shared tool execution.

---

### Google Calendar

**Scenario:** "What meetings do I have tomorrow? Summarize them."

> **Prompt:** "List my calendars, then list events for tomorrow. Summarize all events in a table with time, title, and location."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop / Server |
| Inbuilt Tools | `list_calendars`, `list_events`, `get_event` |
| Auth Required | Google OAuth (Settings → Data Sources) |

**Scenario:** "Schedule a planning meeting with a reminder."

> **Prompt:** "On my 'Work' calendar, create an event titled 'Q3 Planning — Lunch with John' next Tuesday at 12:30 PM for 1 hour. Set a reminder 15 minutes before."

| Field | Value |
|-------|-------|
| Inbuilt Tools | `list_calendars`, `create_event` |

---

### Gmail & IMAP Email

**Scenario (Gmail):** "Find the deployment email thread and draft a reply."

> **Prompt:** "Search Gmail for unread messages about 'server deployment' from the last 7 days. Summarize each in one sentence, then draft a polite acknowledgment reply for the most urgent one."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop / Server |
| Inbuilt Tools | `search_gmail`, `get_gmail_message` |
| Auth Required | Google OAuth |

**Scenario (IMAP/SMTP):** "Check work email for deadlines and send a follow-up."

> **Prompt:** "Search my INBOX folder for emails received in the last 48 hours mentioning a deadline or action item. Summarize them in a markdown table."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop / Server |
| Inbuilt Tools | `list_folders`, `search_emails`, `read_email`, `send_email` |
| Auth Required | IMAP/SMTP credentials (Settings → Email) |

---

### Home Assistant

**Scenario:** "Check living room temperature and control lights."

> **Prompt:** "List all Home Assistant entities in the 'living_room' and 'kitchen' areas. Report the current temperature in the living room, then turn on the kitchen light."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop / Server |
| Inbuilt Tools | `list_ha_entities`, `get_ha_entity_state`, `control_ha_entity`, `trigger_ha_automation`, `get_ha_history` |
| Configuration | Home Assistant URL + Long-Lived Access Token in Settings |

---

### SSH / Remote Shell

SSH connectivity is configured per **SSH server profile** in Settings → Data Sources. The agent can only connect to servers you explicitly configure.

**Scenario:** "Check disk usage and restart a failing service."

> **Prompt:** "SSH into my 'web-server' profile and run `df -h` and `systemctl status nginx`. Report any partition over 80% full."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop / Server |
| Tools | SSH tool (per configured profile) |
| Configuration | SSH key or password in Settings → Data Sources |

---

### Web Search, Web-Crawl & Local Hybrid RAG (`SQLite + sqlite_vector + FTS5`)

**Scenario (Web Search):** "Research and compare options."

> **Prompt:** "Search the web for the latest EU AI Act compliance milestones for software teams. Summarize key obligations in a structured table and export it as a Word (`.docx`) or PDF report."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop / Server |
| Inbuilt Tools | `web_search` (SerpAPI / Serper.dev / DuckDuckGo fallback) + Document Export (`.docx` / `.pdf` with GFM tables) |

**Scenario (Local Document & Website RAG):** "Query private PDFs and crawled documentation subpaths."

> **Prompt:** "Search my indexed documents and crawled docs site for 'OAuth token refresh flow'. Cite the exact source file or URL and summarize the required headers."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop / Server |
| Inbuilt Tools | `search_documents`, `get_document_content`, `search_indexed_websites`, `get_indexed_page` |
| Engine | Local SQLite + `sqlite_vector` + FTS5 hybrid search (supports subpath crawling and Google Drive / SAF folders) |

---

### Google Drive

**Scenario:** "Locate and summarize a shared document."

> **Prompt:** "Search Google Drive for files named 'budget' modified this quarter. List the file names and summarize the key figures from the latest spreadsheet or PDF."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop / Server |
| Inbuilt Tools | `search_drive`, `list_drive_folder`, `read_drive_file` |
| Auth Required | Google OAuth |

---

### Built-In AI Image Generation (`generate_image`)

**Scenario:** "Generate visual assets directly inside chat."

> **Prompt:** "Generate a clean architectural diagram illustration of a privacy-first local AI hub connecting a phone, laptop, and home server in teal and slate tones."

| Field | Value |
|-------|-------|
| Platform | Mobile / Desktop |
| Inbuilt Tool | `generate_image` (OpenAI `gpt-image-1`, Google Gemini `gemini-2.5-flash-image`, DeepInfra `FLUX-1-schnell`, or custom endpoint) |
| Configuration | Settings → Agent & Tools → Image Generator Settings |

---

### Custom JavaScript Tools (Mobile & Desktop)

Create custom JavaScript tools directly from a prompt — the LLM generates the JS code and JSON schema, stores it, and registers it immediately as a callable tool.

**Example:** Create a live currency converter tool.

> **Prompt:** "Create a JavaScript tool called 'currency_convert' that converts between USD, EUR, and GBP using live exchange rates from `exchangerate-api.com`. Accept `amount`, `from_currency`, and `to_currency` and return the converted amount as JSON."

Next time you can simply ask: *"Convert 50 USD to EUR."*

| Tip | Description |
|-----|-------------|
| **Describe clearly** | Specify tool name, input parameters, and JSON output format |
| **Keep it stateless** | Pass all required inputs through tool arguments |
| **Return structured JSON** | Makes downstream formatting and chaining reliable |

---

### Python Tools & External MCP Servers (Desktop & Server)

On desktop and headless server mode, TealKit supports native **Python tools** (`csv_analyzer`, `json_query`, `text_classify`, plus custom tools via `init_py_tool`) and any standard **External MCP Server** (`stdio` / `SSE`):

**Scenario (Python Tool):**
> **Prompt:** "Run `csv_analyzer` on this CSV dataset and highlight anomalies across numeric columns."

**Scenario (External MCP Servers — via Settings → MCP Servers → Discover):**
- **GitHub MCP (`@modelcontextprotocol/github`)**: *"List open PRs in my repo, summarize the diffs, and draft review comments."*
- **Playwright MCP (`@playwright/mcp`)**: *"Open our staging URL, verify the login flow, and capture a screenshot of the dashboard."*
- **SQLite / Postgres MCP**: *"Inspect the schema of `app.sqlite` and run a read-only aggregation of daily active sessions."*

---

## Multi-Agent Workflows (Sequential & Conditional Chaining)

TealKit supports the **Orchestrator-Executor pattern**, allowing you to build multi-agent pipelines inside a **single workflow** using the **Tabbed Workflow Editor** or the node-based **Visual Builder**:

- **Mix Models Per Agent**: Use a fast/local model (e.g. Ollama `Ministral 14B` or Hetzner `GLM-5.4-Flash`) for data collection and tool calls, and route synthesis to a higher-reasoning model (`Gemma 4 31B`, `claude-sonnet-4-6`, `gemini-3.8-pro`, or local Hypura `Qwen 3.8 27B`).
- **Sequential Pipelines**: Outputs pass downstream via `${task_output}`, `${task_result}`, or `${tool_result}`.
- **Conditional Routing Rules (Edges)**: Branch dynamically with `IF [Variable] [Operator] [Value] THEN Route to [Target Agent]`, including semantic LLM condition evaluation.
- **Multi-Day Weekly Cron Scheduler**: Run workflows on flexible schedules (e.g. `0 8 * * 1,4` for Mondays & Thursdays at 08:00).

### Scenario A: Sequential Pipeline — Research, Analysis & Executive Briefing

```
┌────────────────────────┐      ┌────────────────────────┐      ┌────────────────────────┐
│ Agent 1: News Scout    │ ───► │ Agent 2: Data Analyst  │ ───► │ Agent 3: Scribe        │
│ • Fast / EU Model      │      │ • Coding / Python LLM  │      │ • Frontier / Reasoning │
│ • Web Search Tool      │      │ • Python Bridge        │      │ • Pure Synthesis (No-T)│
└────────────────────────┘      └────────────────────────┘      └────────────────────────┘
```

1. **Agent 1 — News Scout** (`web_search`): *"Search the web for the latest AI agent and MCP developments from the past 24 hours and extract key links and facts."*
2. **Agent 2 — Data Analyst** (`run_py_tool`): *"Take `${task_output}`, group announcements by category using Python, and return structured JSON."*
3. **Agent 3 — Executive Scribe** (Chat Mode / No Tools): *"Turn `${task_output}` into an executive markdown briefing with a summary table and recommended actions."*

### Scenario B: Conditional Routing — Server Health & Incident Escalation

```
                  ┌──────────────────────────────┐
                  │ Agent 1: Health Monitor      │
                  │ (SSH df -h & HA Sensors)     │
                  └──────────────┬───────────────┘
                                 │
                 ┌───────────────┴───────────────┐
                 │ Routing Rules (Edges)         │
                 └───────┬───────────────┬───────┘
  Condition Met:         │               │  Condition Met:
  "disk > 85% or error"  │               │  "all systems healthy"
                         ▼               ▼
          ┌──────────────────────┐  ┌──────────────────────┐
          │ Agent 2: Incident    │  │ Agent 3: Routine     │
          │ Responder            │  │ Logger               │
          │ • Urgent Email       │  │ • Log clean status   │
          │ • Calendar Alert     │  │ • No notifications   │
          │ • SSH Remediation    │  └──────────────────────┘
          └──────────────────────┘
```

- **Schedule:** Every hour (`0 * * * *`)
- **Routing:** `IF output contains 'ALERT:' → Agent 2 (Incident Responder)`, `IF output contains 'HEALTHY' → Agent 3 (Routine Logger)`

---

## Sub-Prompt Chaining (Multi-Prompt Editor)

Within a single agent (in both the **Workflow Editor** and **Assistant**), the **Multi-Prompt Editor** breaks a task into sequential turns with per-step tool checklists and **Stop After Tool Call (`[SATC]`)** toggles — ideal for local SLMs (`Ministral 14B`, `Qwen 3.8 9B`).

| Syntax | Meaning |
|--------|---------|
| `++#++` | Step separator (continue with all tools) |
| `++#++[NT:]` | Next step: no tools (text-only formatting/synthesis) |
| `++#++[NT:tool1\|tool2]` | Next step: whitelist only these tools |
| `++#++[SATC]` | Stop after tool call and forward `${tool_result}` to next step |

**Example — Fetch + Format Disk Usage Report:**
```text
Call the SSH tool on my 'web-server' profile to run `df -h` and return the raw output.
++#++[NT:][SATC]
Format ${tool_result} into a markdown table with columns: Filesystem, Size, Used, Avail, Use%, Mounted. Flag any partition > 80% with ⚠️.
```

---

## Platform Capability Matrix

| Capability | Mobile (Android / iOS) | Desktop App (Win / Mac / Linux) | CLI / VS Code / Visual Studio | Headless Server (Docker) |
|-----------|------------------------|---------------------------------|-------------------------------|--------------------------|
| Google Calendar / Gmail / Drive | ✅ Built-in | ✅ Built-in | Via MCP | ✅ Built-in |
| IMAP / SMTP Email | ✅ Built-in | ✅ Built-in | Via MCP | ✅ Built-in |
| Home Assistant | ✅ Built-in | ✅ Built-in | Via MCP | ✅ Built-in |
| Web Search & SQLite Hybrid RAG | ✅ Built-in | ✅ Built-in | ✅ Built-in (`/rag`) | ✅ Built-in |
| SSH (Configured Profiles) | ✅ Built-in | ✅ Built-in | ✅ Native Shell | ✅ Built-in |
| Custom JS Tools | ✅ Built-in | ✅ Built-in | — | ✅ Built-in |
| Python Tools & Shell | Via Server | ✅ Native | ✅ Native (`terminal_exec`) | ✅ Native |
| External MCP Servers (`stdio`/`SSE`) | Via Server | ✅ Native | ✅ Native | ✅ Native |
| Autonomous Coding & Git Diff UI | Remote Server | ✅ Native (Git Diff UI) | ✅ Native (IDE Diff) | ✅ Headless (`tealkit run`) |
| Embedded On-Device GGUF (`llamadart`) | ✅ Full | Full Direct / Light Store | External (`Ollama` / `llama.cpp` / `Hypura`) | ✅ Full |
| Scheduled Multi-Agent Workflows | ✅ OS Scheduler | ✅ Local / Server | Remote Server Tab | ✅ Built-in Cron |

---

## In-Built Agent Configuration Switches

| Switch / Feature | Location | Effect |
|------------------|----------|--------|
| **Multi-Prompt Editor** | Workflow Editor & Assistant | Visual step cards with per-step tool checklists and `[SATC]` toggles |
| **Routing Rules (Edges)** | Workflow Editor → Routing / Visual Builder | Conditional branching between agents |
| **Attached Skill (`SkillDef`)** | Agent Editor / Assistant / Coding Bar | Injects AgentSkills.io instructions and auto-enables required tools |
| **Chat Mode** | Agent Editor | Direct text synthesis without tool-calling overhead |
| **SLM Mode** | LLM Settings → Advanced | Shorter, directive system prompts tuned for smaller local models |
| **Max Output Tokens (`0`)** | LLM Settings → Advanced | `0` uses the provider/model default (prevents premature mid-tool truncation) |
| **Reasoning Effort** | LLM Settings → Advanced | Controls reasoning depth across OpenAI, Anthropic, Gemini, Mistral, and Ollama |
| **Tool Permissions** | Settings / Coding Mode | Granular auto-approve toggles for Read, Write, Execute, and Network actions |
