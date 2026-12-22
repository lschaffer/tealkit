using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace TealKit.VisualStudio.Services
{
    /// <summary>
    /// Routes WebView2 messages from the shared chat.js UI to tealkit.exe (JSON-RPC),
    /// Visual Studio IDE APIs (VsIdeBridge), and YAML config storage (YamlConfigService).
    /// </summary>
    public sealed class WebViewMessageRouter
    {
        private static readonly HttpClient _http = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        private readonly AgentBackendManager _agent;
        private readonly VsIdeBridge _ide;
        private readonly YamlConfigService _yaml;
        private readonly Action<object> _postToWebView;
        private bool _claudeMissingPromptShown;

        public WebViewMessageRouter(
            AgentBackendManager agent,
            VsIdeBridge ide,
            YamlConfigService yaml,
            Action<object> postToWebView)
        {
            _agent = agent;
            _ide = ide;
            _yaml = yaml;
            _postToWebView = postToWebView;

            _agent.OnEvent += HandleAgentEvent;
            _agent.OnStatusChanged += status => _postToWebView(new { type = "agent_status", status });
        }

        private void HandleAgentEvent(JObject ev)
        {
            var eventName = ev.Value<string>("event") ?? string.Empty;

            // Wrap tealkit.exe RPC events in { type: 'agent_event', event: ev } matching cli.vscode chatViewProvider.ts
            _postToWebView(new JObject
            {
                ["type"] = "agent_event",
                ["event"] = (JObject)ev.DeepClone()
            });

            if (string.Equals(eventName, "ready", StringComparison.OrdinalIgnoreCase))
            {
                _agent.SendCommand(new { action = "list_models" });
                _agent.SendCommand(new { action = "list_skills" });
                _agent.SendCommand(new { action = "get_session_history" });
                _agent.SendCommand(new { action = "list_sessions" });
            }
            else if (string.Equals(eventName, "skills", StringComparison.OrdinalIgnoreCase))
            {
                _postToWebView(new JObject
                {
                    ["type"] = "skills_data",
                    ["directory"] = ev["directory"] ?? _yaml.ResolveSkillsDir(_agent.WorkspaceDir),
                    ["skills"] = ev["skills"] ?? new JArray(),
                    ["activeSkills"] = ev["activeSkills"] ?? new JArray()
                });
            }
            else if (string.Equals(eventName, "memory_archived", StringComparison.OrdinalIgnoreCase))
            {
                var archives = _yaml.ListMemoryArchives(_agent.WorkspaceDir);
                _postToWebView(new JObject
                {
                    ["type"] = "memory_archives_data",
                    ["archives"] = archives
                });
            }
            else if (string.Equals(eventName, "memory_archives", StringComparison.OrdinalIgnoreCase))
            {
                _postToWebView(new JObject
                {
                    ["type"] = "memory_archives_data",
                    ["archives"] = ev["archives"] ?? new JArray()
                });
            }
            else if (string.Equals(eventName, "background_task_started", StringComparison.OrdinalIgnoreCase))
            {
                var desc = ev.Value<string>("description") ?? "Background task";
                _ = _ide.ShowStatusMessageAsync($"Claude Code: background task running — {desc}");
            }
            else if (string.Equals(eventName, "background_task_done", StringComparison.OrdinalIgnoreCase))
            {
                var status = ev.Value<string>("status") ?? "completed";
                var summary = ev.Value<string>("summary") ?? ev.Value<string>("description") ?? "Background task";
                if (summary.Length > 120) summary = summary.Substring(0, 120) + "...";
                _ = _ide.ShowStatusMessageAsync($"Claude Code: background task {status} — {summary}");
            }
            else if (string.Equals(eventName, "error", StringComparison.OrdinalIgnoreCase) &&
                     string.Equals(ev.Value<string>("code"), "CLAUDE_NOT_FOUND", StringComparison.OrdinalIgnoreCase) &&
                     !_claudeMissingPromptShown)
            {
                _claudeMissingPromptShown = true;
                _ = PromptOrInstallClaudeCliAsync();
            }
        }

        private async Task PromptOrInstallClaudeCliAsync()
        {
            try
            {
                var npmPath = ClaudeCodeBackend.FindNpmPath();
                if (!string.IsNullOrEmpty(npmPath))
                {
                    var confirmed = await _ide.ShowWarningConfirmAsync(
                        "TealKit Coder — Claude Code CLI Not Found",
                        $"Claude Code CLI (claude) was not found on PATH.\n\n" +
                        $"Node.js / npm was detected at:\n{npmPath}\n\n" +
                        $"Do you want TealKit Coder to install @anthropic-ai/claude-code globally now?\n\n" +
                        $"Command: npm install -g @anthropic-ai/claude-code");
                    if (confirmed)
                    {
                        var cmdText = $"& '{npmPath!.Replace("'", "''")}' install -g @anthropic-ai/claude-code; Write-Host ''; Write-Host 'Next step: run claude auth login, then click Retry in TealKit Coder.' -ForegroundColor Green";
                        Process.Start(new ProcessStartInfo
                        {
                            FileName = "powershell.exe",
                            Arguments = $"-NoExit -Command \"{cmdText.Replace("\"", "\\\"")}\"",
                            UseShellExecute = true
                        });
                    }
                    return;
                }

                await _ide.ShowWarningMessageAsync(
                    "TealKit Coder — Claude Code CLI Not Found",
                    "Claude Code CLI and Node.js (npm) were not found on this machine.\n\n" +
                    "Install Claude Code using either:\n" +
                    "1. Native Windows installer (PowerShell):\n   irm https://claude.ai/install.ps1 | iex\n\n" +
                    "2. Or install Node.js (https://nodejs.org) and run:\n   npm install -g @anthropic-ai/claude-code\n\n" +
                    "After installing, run `claude auth login` and click Retry in TealKit Coder (or set the executable path in Claude Settings).");
            }
            catch
            {
                // Ignore popup errors
            }
        }

        private void PushAllConfigs()
        {
            var llmCfg = _yaml.LoadLlmConfig(_agent.WorkspaceDir);
            llmCfg["type"] = "llm_config_data";
            _postToWebView(llmCfg);

            var mcpCfg = _yaml.LoadMcpConfig(_agent.WorkspaceDir);
            mcpCfg["type"] = "mcp_config_data";
            _postToWebView(mcpCfg);

            var cliCfg = _yaml.LoadCliConfig(_agent.WorkspaceDir);
            cliCfg["type"] = "cli_config_data";
            _postToWebView(cliCfg);

            var wsCfg = _yaml.LoadWebSearchConfig(_agent.WorkspaceDir);
            wsCfg["type"] = "web_search_config_data";
            _postToWebView(wsCfg);

            var srvCfg = _yaml.LoadServerConfig(_agent.WorkspaceDir);
            srvCfg["type"] = "server_config_data";
            _postToWebView(srvCfg);
        }

        public async Task HandleWebViewMessageAsync(JObject message)
        {
            var type = message.Value<string>("type") ?? string.Empty;
            switch (type)
            {
                case "ready_request":
                {
                    var engineState = await _agent.GetEngineStatePayloadAsync();
                    engineState["type"] = "engine_state";
                    _postToWebView(engineState);

                    PushAllConfigs();

                    if (!_agent.IsRunning)
                    {
                        var ws = await _ide.GetWorkspaceDirectoryAsync();
                        await Task.Run(() => _agent.Start(ws));
                    }
                    else
                    {
                        if (_agent.LastReadyEvent != null)
                        {
                            _postToWebView(new JObject
                            {
                                ["type"] = "agent_event",
                                ["event"] = (JObject)_agent.LastReadyEvent.DeepClone()
                            });
                        }
                        _agent.GetStatus();
                        _agent.ListModels();
                        _agent.SendCommand(new { action = "list_skills" });
                        _agent.SendCommand(new { action = "get_session_history" });
                        _agent.SendCommand(new { action = "list_sessions" });
                    }
                    break;
                }

                case "switch_engine":
                {
                    var target = message.Value<string>("engine") ?? "tealkit";
                    if (string.Equals(target, "claude", StringComparison.OrdinalIgnoreCase))
                    {
                        _claudeMissingPromptShown = false;
                    }
                    var ws = await _ide.GetWorkspaceDirectoryAsync();
                    var state = await _agent.SwitchEngineAsync(target, ws);
                    state["type"] = "engine_state";
                    _postToWebView(state);
                    break;
                }

                case "set_effort":
                    _agent.SetEffort(message.Value<string>("effort") ?? string.Empty);
                    break;

                case "save_claude_settings":
                {
                    _claudeMissingPromptShown = false;
                    var dirs = (message["additionalDirs"] as JArray)?
                        .Select(t => (t.Value<string>() ?? string.Empty).Trim())
                        .Where(s => !string.IsNullOrEmpty(s))
                        .ToList();
                    var state = await _agent.SaveClaudeSettingsAsync(
                        message.Value<string>("cliPath") ?? string.Empty,
                        message.Value<string>("permissionMode") ?? "default",
                        message.Value<string>("effort") ?? string.Empty,
                        dirs,
                        message.Value<bool?>("shareTealKitMcp"),
                        message.Value<bool?>("autoContinueBackgroundTasks"));
                    var stateMsg = (JObject)state.DeepClone();
                    stateMsg["type"] = "engine_state";
                    _postToWebView(stateMsg);
                    var savedMsg = (JObject)state.DeepClone();
                    savedMsg["type"] = "claude_settings_saved";
                    _postToWebView(savedMsg);
                    break;
                }

                case "get_claude_rules":
                {
                    var ws = !string.IsNullOrWhiteSpace(_agent.WorkspaceDir) ? _agent.WorkspaceDir : await _ide.GetWorkspaceDirectoryAsync();
                    var payload = LoadClaudePermissionRules(ws);
                    payload["type"] = "claude_rules_data";
                    _postToWebView(payload);
                    break;
                }

                case "save_claude_rules":
                {
                    var ws = !string.IsNullOrWhiteSpace(_agent.WorkspaceDir) ? _agent.WorkspaceDir : await _ide.GetWorkspaceDirectoryAsync();
                    var allow = (message["allow"] as JArray)?.Select(t => t.Value<string>() ?? string.Empty).ToList() ?? new List<string>();
                    var ask = (message["ask"] as JArray)?.Select(t => t.Value<string>() ?? string.Empty).ToList() ?? new List<string>();
                    var deny = (message["deny"] as JArray)?.Select(t => t.Value<string>() ?? string.Empty).ToList() ?? new List<string>();
                    var saved = SaveClaudePermissionRules(ws, allow, ask, deny);
                    saved["type"] = "claude_rules_data";
                    saved["savedAt"] = DateTime.Now.ToLongTimeString();
                    _postToWebView(saved);
                    break;
                }

                case "open_claude_local_settings":
                {
                    var ws = !string.IsNullOrWhiteSpace(_agent.WorkspaceDir) ? _agent.WorkspaceDir : await _ide.GetWorkspaceDirectoryAsync();
                    var localDir = Path.Combine(ws, ".claude");
                    var localFile = Path.Combine(localDir, "settings.local.json");
                    Directory.CreateDirectory(localDir);
                    if (!File.Exists(localFile))
                    {
                        File.WriteAllText(localFile, "{\n  \"permissions\": {\n    \"allow\": [],\n    \"ask\": [],\n    \"deny\": []\n  }\n}\n");
                    }
                    await _ide.OpenFileAsync(localFile);
                    break;
                }

                case "open_claude_md":
                {
                    var ws = !string.IsNullOrWhiteSpace(_agent.WorkspaceDir) ? _agent.WorkspaceDir : await _ide.GetWorkspaceDirectoryAsync();
                    var claudeMd = Path.Combine(ws, "CLAUDE.md");
                    if (!File.Exists(claudeMd))
                    {
                        File.WriteAllText(claudeMd, "# Project Guidelines for Claude Code\n\n- Build & test commands:\n- Architecture notes:\n");
                    }
                    await _ide.OpenFileAsync(claudeMd);
                    break;
                }

                case "open_claude_settings_file":
                {
                    var claudeDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude");
                    var settingsFile = Path.Combine(claudeDir, "settings.json");
                    Directory.CreateDirectory(claudeDir);
                    if (!File.Exists(settingsFile)) File.WriteAllText(settingsFile, "{}\n");
                    await _ide.OpenFileAsync(settingsFile);
                    break;
                }

                case "claude_install_cli":
                {
                    await PromptOrInstallClaudeCliAsync();
                    break;
                }

                case "claude_auth_login":
                {
                    try
                    {
                        var bin = _agent.ResolveClaudeCliPath();
                        var cmdText = !string.IsNullOrEmpty(bin)
                            ? $"& '{bin!.Replace("'", "''")}' auth login; Write-Host ''; Write-Host 'Done! You can close this window and click Reconnect in TealKit Coder.' -ForegroundColor Green"
                            : "claude auth login; Write-Host ''; Write-Host 'Done! You can close this window and click Reconnect in TealKit Coder.' -ForegroundColor Green";
                        Process.Start(new ProcessStartInfo
                        {
                            FileName = "powershell.exe",
                            Arguments = $"-NoExit -Command \"{cmdText.Replace("\"", "\\\"")}\"",
                            UseShellExecute = true
                        });
                    }
                    catch (Exception ex)
                    {
                        _postToWebView(new JObject
                        {
                            ["type"] = "agent_event",
                            ["event"] = new JObject
                            {
                                ["event"] = "error",
                                ["engine"] = "claude",
                                ["message"] = $"Could not open terminal for 'claude auth login': {ex.Message}. Please run `claude auth login` manually in PowerShell."
                            }
                        });
                    }
                    break;
                }

                case "prompt":
                    _agent.SendPrompt(
                        message.Value<string>("text") ?? string.Empty,
                        message["images"],
                        message["attachments"],
                        message["contextFiles"]);
                    break;

                case "steer_prompt":
                    _agent.SteerPrompt(
                        message.Value<string>("text") ?? string.Empty,
                        message["images"],
                        message["attachments"],
                        message["contextFiles"]);
                    break;

                case "cancel":
                    _agent.Cancel();
                    break;

                case "clear":
                case "clear_session":
                case "new_session":
                    _agent.ClearSession();
                    break;

                case "set_mode":
                    _agent.SetMode(message.Value<string>("mode") ?? "code");
                    break;

                case "set_model":
                    _agent.SetModel(message.Value<string>("model") ?? string.Empty);
                    break;

                case "permission_response":
                    _agent.RespondPermission(
                        message.Value<string>("id") ?? string.Empty,
                        message.Value<bool?>("approved") ?? false,
                        message.Value<bool?>("always") ?? false,
                        message.Value<string>("tool"),
                        message.Value<string>("risk"),
                        message["updatedInput"]);
                    break;

                case "ide_diff_decision":
                {
                    var diffId = message.Value<string>("diffId") ?? string.Empty;
                    var accepted = message.Value<bool?>("accepted") ?? false;
                    if (!string.IsNullOrEmpty(diffId))
                    {
                        _agent.ResolveIdeDiffDecision(diffId, accepted);
                    }
                    break;
                }

                case "rewind_turn":
                {
                    var turnId = message.Value<string>("turnId") ?? string.Empty;
                    if (!string.IsNullOrEmpty(turnId))
                    {
                        _agent.SendCommand(new { action = "rewind_turn", turnId });
                    }
                    break;
                }

                case "list_checkpoints":
                    _agent.SendCommand(new { action = "list_checkpoints" });
                    break;

                case "restart_agent":
                {
                    _claudeMissingPromptShown = false;
                    var ws = await _ide.GetWorkspaceDirectoryAsync();
                    await Task.Run(() => _agent.Restart(ws));
                    PushAllConfigs();
                    break;
                }

                case "list_sessions":
                    _agent.ListSessions();
                    break;

                case "get_session_history":
                    _agent.SendCommand(new { action = "get_session_history" });
                    break;

                case "load_session":
                    _agent.LoadSession(message.Value<string>("path") ?? string.Empty);
                    break;

                case "delete_session":
                    _agent.DeleteSession(message.Value<string>("path") ?? string.Empty);
                    break;

                case "archive_memory":
                    _agent.SendCommand(new { action = "archive_memory" });
                    break;

                case "get_memory_archives":
                {
                    var archives = _yaml.ListMemoryArchives(_agent.WorkspaceDir);
                    _postToWebView(new { type = "memory_archives_data", archives });
                    break;
                }

                case "delete_memory_archive":
                {
                    var path = message.Value<string>("filePath") ?? message.Value<string>("path") ?? string.Empty;
                    _yaml.DeleteMemoryArchive(path, _agent.WorkspaceDir);
                    var archives = _yaml.ListMemoryArchives(_agent.WorkspaceDir);
                    _postToWebView(new { type = "memory_archives_data", archives });
                    break;
                }

                case "get_llm_config":
                {
                    var cfg = _yaml.LoadLlmConfig(_agent.WorkspaceDir);
                    cfg["type"] = "llm_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "save_llm_profile":
                {
                    if (message["profile"] is JObject profObj)
                    {
                        _yaml.SaveLlmProfile(
                            _agent.WorkspaceDir,
                            profObj,
                            message.Value<string>("originalName"),
                            message.Value<int?>("originalIndex"),
                            message.Value<bool?>("isDefault") ?? false);
                        _agent.SendCommand(new { action = "list_models" });
                        var cfg = _yaml.LoadLlmConfig(_agent.WorkspaceDir);
                        cfg["type"] = "llm_config_data";
                        _postToWebView(cfg);
                    }
                    break;
                }

                case "set_default_llm_profile":
                {
                    var name = message.Value<string>("name") ?? string.Empty;
                    _yaml.SetDefaultLlmProfile(_agent.WorkspaceDir, name);
                    _agent.SendCommand(new { action = "set_model", model = name });
                    var cfg = _yaml.LoadLlmConfig(_agent.WorkspaceDir);
                    cfg["type"] = "llm_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "delete_llm_profile":
                {
                    var name = message.Value<string>("name") ?? string.Empty;
                    _yaml.DeleteLlmProfile(_agent.WorkspaceDir, name);
                    _agent.SendCommand(new { action = "list_models" });
                    var cfg = _yaml.LoadLlmConfig(_agent.WorkspaceDir);
                    cfg["type"] = "llm_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "fetch_provider_models":
                {
                    var provider = message.Value<string>("provider") ?? "openai";
                    var baseUrl = message.Value<string>("baseUrl") ?? string.Empty;
                    var rawKey = message.Value<string>("apiKey") ?? string.Empty;
                    var apiKey = ResolveApiKey(provider, rawKey, _agent.WorkspaceDir);
                    var modelsResult = await FetchProviderModelsAsync(provider, baseUrl, apiKey);
                    _postToWebView(modelsResult);
                    break;
                }

                case "test_llm_api":
                {
                    var provider = message.Value<string>("provider") ?? "openai";
                    var baseUrl = message.Value<string>("baseUrl") ?? string.Empty;
                    var rawKey = message.Value<string>("apiKey") ?? string.Empty;
                    var apiKey = ResolveApiKey(provider, rawKey, _agent.WorkspaceDir);
                    var res = await FetchProviderModelsAsync(provider, baseUrl, apiKey);
                    var ok = res.Value<bool?>("success") ?? false;
                    var count = (res["models"] as JArray)?.Count ?? 0;
                    _postToWebView(new
                    {
                        type = "test_llm_api_result",
                        success = ok,
                        message = ok ? $"Connected cleanly ({count} models reachable)" : (res.Value<string>("error") ?? "Connection failed")
                    });
                    break;
                }

                case "get_mcp_config":
                {
                    var cfg = _yaml.LoadMcpConfig(_agent.WorkspaceDir);
                    cfg["type"] = "mcp_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "save_mcp_server":
                {
                    if (message["server"] is JObject srvObj)
                    {
                        _yaml.SaveMcpServer(_agent.WorkspaceDir, srvObj, message.Value<string>("originalName"));
                        _agent.SendCommand(new { action = "reload_mcp" });
                        var cfg = _yaml.LoadMcpConfig(_agent.WorkspaceDir);
                        cfg["type"] = "mcp_config_data";
                        _postToWebView(cfg);
                    }
                    break;
                }

                case "toggle_mcp_server":
                {
                    _yaml.ToggleMcpServer(
                        _agent.WorkspaceDir,
                        message.Value<string>("name") ?? string.Empty,
                        message.Value<bool?>("enabled") ?? true);
                    _agent.SendCommand(new { action = "reload_mcp" });
                    break;
                }

                case "delete_mcp_server":
                {
                    _yaml.DeleteMcpServer(_agent.WorkspaceDir, message.Value<string>("name") ?? string.Empty);
                    _agent.SendCommand(new { action = "reload_mcp" });
                    var cfg = _yaml.LoadMcpConfig(_agent.WorkspaceDir);
                    cfg["type"] = "mcp_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "test_mcp_server":
                {
                    if (message["server"] is JObject srvObj)
                    {
                        var serverName = srvObj.Value<string>("name") ?? string.Empty;
                        var fromModal = message.Value<bool?>("fromModal") ?? false;
                        var result = await TestMcpServerToolsAsync(srvObj).ConfigureAwait(false);
                        result["type"] = "test_mcp_server_result";
                        result["serverName"] = serverName;
                        result["fromModal"] = fromModal;
                        _postToWebView(result);
                    }
                    break;
                }

                case "get_web_search_config":
                {
                    var cfg = _yaml.LoadWebSearchConfig(_agent.WorkspaceDir);
                    cfg["type"] = "web_search_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "save_web_search_config":
                {
                    if (message["config"] is JObject wsObj)
                    {
                        var saved = _yaml.SaveWebSearchConfig(_agent.WorkspaceDir, wsObj);
                        saved["type"] = "web_search_config_data";
                        _postToWebView(saved);
                    }
                    break;
                }

                case "open_web_search_file":
                {
                    var path = _yaml.ResolveConfigPath("web_search.yaml", _agent.WorkspaceDir);
                    await _ide.OpenFileAsync(path, createIfMissing: true);
                    break;
                }

                case "get_server_config":
                {
                    var cfg = _yaml.LoadServerConfig(_agent.WorkspaceDir);
                    cfg["type"] = "server_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "get_env_file":
                {
                    var envPath = Path.Combine(_yaml.GlobalConfigDir, ".env");
                    var content = File.Exists(envPath) ? File.ReadAllText(envPath) : string.Empty;
                    _postToWebView(new
                    {
                        type = "env_file_data",
                        filePath = envPath,
                        content
                    });
                    break;
                }

                case "save_env_file":
                {
                    var envPath = Path.Combine(_yaml.GlobalConfigDir, ".env");
                    try
                    {
                        Directory.CreateDirectory(_yaml.GlobalConfigDir);
                        var content = message.Value<string>("content") ?? string.Empty;
                        File.WriteAllText(envPath, content, Encoding.UTF8);
                        _postToWebView(new
                        {
                            type = "env_file_data",
                            filePath = envPath,
                            content,
                            savedAt = DateTime.Now.ToString("HH:mm:ss")
                        });
                    }
                    catch (Exception ex)
                    {
                        _postToWebView(new
                        {
                            type = "env_file_data",
                            filePath = envPath,
                            error = ex.Message
                        });
                    }
                    break;
                }

                case "get_cli_config":
                {
                    var cfg = _yaml.LoadCliConfig(_agent.WorkspaceDir);
                    cfg["type"] = "cli_config_data";
                    cfg["workspaceDir"] = _agent.WorkspaceDir ?? string.Empty;
                    cfg["gitBashDetected"] = YamlConfigService.DetectGitBashOnWindows() != null;
                    _postToWebView(cfg);
                    break;
                }

                case "save_cli_config":
                {
                    if (message["config"] is JObject cfgObj)
                    {
                        _yaml.SaveCliConfig(_agent.WorkspaceDir, cfgObj);
                        _agent.SendCommand(new { action = "reload_config" });
                        if (cfgObj["permissions"] is JObject perms)
                        {
                            _agent.SendCommand(new
                            {
                                action = "set_permissions",
                                autoApproveRead = perms.Value<bool?>("autoApproveRead") ?? true,
                                autoApproveWrite = perms.Value<bool?>("autoApproveWrite") ?? false,
                                autoApproveDelete = perms.Value<bool?>("autoApproveDelete") ?? false,
                                autoApproveExecute = perms.Value<bool?>("autoApproveExecute") ?? false,
                                autoApproveNetwork = perms.Value<bool?>("autoApproveNetwork") ?? false
                            });
                        }
                        if (!(message.Value<bool?>("silent") ?? false))
                        {
                            var reloaded = _yaml.LoadCliConfig(_agent.WorkspaceDir);
                            reloaded["type"] = "cli_config_data";
                            reloaded["workspaceDir"] = _agent.WorkspaceDir ?? string.Empty;
                            reloaded["gitBashDetected"] = YamlConfigService.DetectGitBashOnWindows() != null;
                            reloaded["savedAt"] = DateTime.Now.ToString("HH:mm:ss");
                            _postToWebView(reloaded);
                        }
                        _postToWebView(new { type = "cli_config_saved", success = true });
                    }
                    break;
                }

                case "pick_folder":
                {
                    var initialPath = message.Value<string>("initialPath");
                    var target = message.Value<string>("target") ?? "allowed_folder";
                    var picked = await _ide.PickFolderAsync(
                        string.IsNullOrWhiteSpace(initialPath) ? _agent.WorkspaceDir : initialPath,
                        target == "temp_dir" ? "Select Temporary / Scratch Directory" : "Select Allowed Workspace Folder");
                    if (!string.IsNullOrWhiteSpace(picked))
                    {
                        _postToWebView(new
                        {
                            type = "folder_picked",
                            target,
                            path = picked
                        });
                    }
                    break;
                }

                case "get_skills":
                case "list_skills":
                    _agent.SendCommand(new { action = "list_skills" });
                    break;

                case "save_skill":
                {
                    var name = message.Value<string>("name") ?? string.Empty;
                    var content = message.Value<string>("content") ?? string.Empty;
                    if (!string.IsNullOrWhiteSpace(name))
                    {
                        _yaml.SaveSkill(_agent.WorkspaceDir, name, content);
                        _agent.SendCommand(new { action = "list_skills" });
                    }
                    break;
                }

                case "attach_skill":
                    _agent.SendCommand(new { action = "attach_skill", name = message.Value<string>("name") });
                    break;

                case "detach_skill":
                    _agent.SendCommand(new { action = "detach_skill", name = message.Value<string>("name") });
                    break;

                case "open_file":
                {
                    var rawPath = message.Value<string>("filePath")
                        ?? message.Value<string>("path")
                        ?? string.Empty;
                    if (string.IsNullOrWhiteSpace(rawPath)) break;
                    var fullPath = Path.IsPathRooted(rawPath)
                        ? rawPath
                        : Path.Combine(_agent.WorkspaceDir, rawPath);
                    var createIfMissing = (fullPath.IndexOf(".tealkitcoder", StringComparison.OrdinalIgnoreCase) >= 0
                        || fullPath.IndexOf(".tealkit", StringComparison.OrdinalIgnoreCase) >= 0)
                        && (fullPath.EndsWith(".yaml", StringComparison.OrdinalIgnoreCase)
                            || fullPath.EndsWith(".env", StringComparison.OrdinalIgnoreCase));
                    await _ide.OpenFileAsync(fullPath, message.Value<int?>("line"), createIfMissing: createIfMissing);
                    break;
                }

                case "open_config_file":
                {
                    var fileName = message.Value<string>("file") ?? "config.yaml";
                    var path = _yaml.ResolveConfigPath(fileName, _agent.WorkspaceDir);
                    await _ide.OpenFileAsync(path, createIfMissing: true);
                    break;
                }

                case "open_tasks":
                {
                    var tasksPath = Path.Combine(_agent.WorkspaceDir, "tasks.md");
                    await _ide.OpenFileAsync(tasksPath);
                    break;
                }

                case "export_message":
                {
                    await _ide.ExportMarkdownAsync(
                        message.Value<string>("content") ?? string.Empty,
                        _agent.WorkspaceDir);
                    break;
                }

                case "review_diff":
                {
                    var parameters = message["parameters"] as JObject;
                    var rawPath = message.Value<string>("path")
                        ?? parameters?.Value<string>("path")
                        ?? parameters?.Value<string>("file_path")
                        ?? string.Empty;
                    var fullPath = Path.IsPathRooted(rawPath)
                        ? rawPath
                        : Path.Combine(_agent.WorkspaceDir, rawPath);
                    var proposed = message.Value<string>("modified")
                        ?? message.Value<string>("content");

                    if (proposed == null && parameters != null)
                    {
                        var toolName = message.Value<string>("tool") ?? string.Empty;
                        var original = File.Exists(fullPath) ? File.ReadAllText(fullPath) : string.Empty;
                        if (toolName == "fs_write_file" || toolName == "Write" || parameters["content"] != null)
                        {
                            proposed = parameters.Value<string>("content") ?? string.Empty;
                        }
                        else if (toolName == "fs_replace_text" || toolName == "Edit")
                        {
                            var target = parameters.Value<string>("target")
                                ?? parameters.Value<string>("old_string")
                                ?? parameters.Value<string>("old_text")
                                ?? parameters.Value<string>("search");
                            var replacement = parameters.Value<string>("replacement")
                                ?? parameters.Value<string>("new_string")
                                ?? parameters.Value<string>("new_text")
                                ?? parameters.Value<string>("replace");
                            if (!string.IsNullOrEmpty(target) && replacement != null)
                            {
                                var replaceAll = parameters.Value<bool?>("replace_all") == true;
                                if (replaceAll)
                                {
                                    proposed = original.Replace(target!, replacement);
                                }
                                else
                                {
                                    var idx = original.IndexOf(target!, StringComparison.Ordinal);
                                    proposed = idx >= 0
                                        ? original.Substring(0, idx) + replacement + original.Substring(idx + target!.Length)
                                        : original;
                                }
                            }
                            else
                            {
                                proposed = original;
                            }
                        }
                        else if (toolName == "MultiEdit" && parameters["edits"] is JArray editsArr)
                        {
                            var acc = original;
                            foreach (var ed in editsArr.OfType<JObject>())
                            {
                                var oldStr = ed.Value<string>("old_string");
                                var newStr = ed.Value<string>("new_string");
                                if (!string.IsNullOrEmpty(oldStr) && newStr != null)
                                {
                                    if (ed.Value<bool?>("replace_all") == true)
                                    {
                                        acc = acc.Replace(oldStr!, newStr);
                                    }
                                    else
                                    {
                                        var idx = acc.IndexOf(oldStr!, StringComparison.Ordinal);
                                        if (idx >= 0) acc = acc.Substring(0, idx) + newStr + acc.Substring(idx + oldStr!.Length);
                                    }
                                }
                            }
                            proposed = acc;
                        }
                    }

                    await _ide.OpenDiffAsync(fullPath, proposed ?? string.Empty, $"TealKit Diff: {Path.GetFileName(fullPath)}");
                    break;
                }

                case "apply_diff":
                {
                    var rawPath = message.Value<string>("path") ?? string.Empty;
                    var fullPath = Path.IsPathRooted(rawPath)
                        ? rawPath
                        : Path.Combine(_agent.WorkspaceDir, rawPath);
                    var content = message.Value<string>("content") ?? message.Value<string>("modified") ?? string.Empty;
                    var dir = Path.GetDirectoryName(fullPath);
                    if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                    File.WriteAllText(fullPath, content);
                    _postToWebView(new { type = "diff_applied", path = rawPath, id = message.Value<string>("id") });
                    break;
                }

                case "search_workspace_files":
                {
                    var query = message.Value<string>("query") ?? string.Empty;
                    var files = _ide.SearchWorkspaceFiles(_agent.WorkspaceDir, query);
                    _postToWebView(new
                    {
                        type = "workspace_files_result",
                        requestId = message["requestId"],
                        files
                    });
                    break;
                }

                case "pick_attachments":
                {
                    var picked = await _ide.PickFilesAsync();
                    var items = new List<object>();
                    foreach (var p in picked)
                    {
                        var ext = Path.GetExtension(p).ToLowerInvariant();
                        var isImg = ext == ".png" || ext == ".jpg" || ext == ".jpeg" || ext == ".webp" || ext == ".gif" || ext == ".bmp";
                        items.Add(new
                        {
                            name = Path.GetFileName(p),
                            path = p,
                            relativePath = Path.GetFileName(p),
                            isImage = isImg,
                            mimeType = isImg ? "image/png" : "application/octet-stream"
                        });
                    }
                    _postToWebView(new { type = "attachments_picked", items, files = items });
                    break;
                }

                case "paste_from_clipboard":
                {
                    var clip = await _ide.GetClipboardTextAsync();
                    if (!string.IsNullOrEmpty(clip))
                    {
                        _postToWebView(new { type = "clipboard_pasted", text = clip });
                    }
                    break;
                }

                case "list_workflows":
                case "run_workflow":
                case "get_workflow_status":
                case "get_workflow_logs":
                case "cancel_workflow":
                {
                    var rpc = (JObject)message.DeepClone();
                    rpc["action"] = type;
                    _agent.SendCommand(rpc);
                    break;
                }
            }
        }

        private async Task<JObject> TestMcpServerToolsAsync(JObject serverObj)
        {
            var rawCmd = (serverObj.Value<string>("command") ?? string.Empty).Trim();
            if (string.IsNullOrWhiteSpace(rawCmd))
            {
                return new JObject { ["success"] = false, ["error"] = "Command is empty." };
            }

            var argTokens = new List<string>();
            if (serverObj["args"] is JArray argsArr)
            {
                foreach (var a in argsArr)
                {
                    var s = a?.ToString();
                    if (!string.IsNullOrWhiteSpace(s)) argTokens.Add(s!);
                }
            }

            var fullCommand = argTokens.Count > 0
                ? $"{rawCmd} {string.Join(" ", argTokens.Select(a => a.Contains(' ') ? $"\"{a}\"" : a))}"
                : rawCmd;

            var psi = new ProcessStartInfo
            {
                FileName = "cmd.exe",
                Arguments = $"/c {fullCommand}",
                WorkingDirectory = Directory.Exists(_agent.WorkspaceDir) ? _agent.WorkspaceDir : Environment.CurrentDirectory,
                UseShellExecute = false,
                RedirectStandardInput = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8
            };

            if (serverObj["env"] is JObject envObj)
            {
                foreach (var prop in envObj.Properties())
                {
                    var val = prop.Value?.ToString();
                    if (!string.IsNullOrWhiteSpace(val))
                    {
                        psi.EnvironmentVariables[prop.Name] = val!;
                    }
                }
            }

            Process? proc = null;
            try
            {
                proc = new Process { StartInfo = psi };
                proc.Start();

                var stderrLines = new List<string>();
                var stderrTask = Task.Run(async () =>
                {
                    try
                    {
                        while (true)
                        {
                            var line = await proc.StandardError.ReadLineAsync().ConfigureAwait(false);
                            if (line == null) break;
                            if (!string.IsNullOrWhiteSpace(line) && stderrLines.Count < 15)
                                stderrLines.Add(line.Trim());
                        }
                    }
                    catch { }
                });

                // 1. Send MCP JSON-RPC initialize
                var initReq = JsonConvert.SerializeObject(new
                {
                    jsonrpc = "2.0",
                    id = 1,
                    method = "initialize",
                    @params = new
                    {
                        protocolVersion = "2024-11-05",
                        capabilities = new { },
                        clientInfo = new { name = "TealKit.VisualStudio", version = "0.1.9" }
                    }
                });
                await proc.StandardInput.WriteLineAsync(initReq).ConfigureAwait(false);
                await proc.StandardInput.FlushAsync().ConfigureAwait(false);

                using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(20));
                var initialized = false;
                var toolsOut = new JArray();

                var readTask = Task.Run(async () =>
                {
                    while (!cts.IsCancellationRequested)
                    {
                        var line = await proc.StandardOutput.ReadLineAsync().ConfigureAwait(false);
                        if (line == null) break;
                        var trimmed = line.Trim();
                        if (!trimmed.StartsWith("{")) continue;

                        JObject msg;
                        try { msg = JObject.Parse(trimmed); }
                        catch { continue; }

                        var idToken = msg["id"];
                        if (!initialized && idToken != null && idToken.ToString() == "1")
                        {
                            if (msg["error"] != null)
                            {
                                return new JObject
                                {
                                    ["success"] = false,
                                    ["error"] = msg["error"]?["message"]?.ToString() ?? msg["error"]!.ToString()
                                };
                            }
                            initialized = true;
                            var notif = JsonConvert.SerializeObject(new
                            {
                                jsonrpc = "2.0",
                                method = "notifications/initialized"
                            });
                            var listReq = JsonConvert.SerializeObject(new
                            {
                                jsonrpc = "2.0",
                                id = 2,
                                method = "tools/list",
                                @params = new { }
                            });
                            await proc.StandardInput.WriteLineAsync(notif).ConfigureAwait(false);
                            await proc.StandardInput.WriteLineAsync(listReq).ConfigureAwait(false);
                            await proc.StandardInput.FlushAsync().ConfigureAwait(false);
                        }
                        else if (idToken != null && idToken.ToString() == "2")
                        {
                            if (msg["error"] != null)
                            {
                                return new JObject
                                {
                                    ["success"] = false,
                                    ["error"] = msg["error"]?["message"]?.ToString() ?? msg["error"]!.ToString()
                                };
                            }
                            if (msg["result"]?["tools"] is JArray rawTools)
                            {
                                foreach (var t in rawTools)
                                {
                                    toolsOut.Add(new JObject
                                    {
                                        ["name"] = t["name"]?.ToString() ?? string.Empty,
                                        ["description"] = t["description"]?.ToString() ?? string.Empty
                                    });
                                }
                            }
                            return new JObject
                            {
                                ["success"] = true,
                                ["tools"] = toolsOut
                            };
                        }
                    }
                    return null;
                });

                var completed = await Task.WhenAny(readTask, Task.Delay(TimeSpan.FromSeconds(20))).ConfigureAwait(false);
                if (completed == readTask)
                {
                    var res = await readTask.ConfigureAwait(false);
                    if (res != null) return res;
                }

                await Task.WhenAny(stderrTask, Task.Delay(200)).ConfigureAwait(false);
                var errDetail = stderrLines.Count > 0
                    ? string.Join(" | ", stderrLines.Take(4))
                    : "MCP server timed out (20s) or exited before responding to tools/list.";
                return new JObject { ["success"] = false, ["error"] = errDetail };
            }
            catch (Exception ex)
            {
                return new JObject { ["success"] = false, ["error"] = ex.Message };
            }
            finally
            {
                if (proc != null)
                {
                    try { if (!proc.HasExited) proc.Kill(); } catch { }
                    try { proc.Dispose(); } catch { }
                }
            }
        }

        private string ResolveApiKey(string provider, string rawApiKey, string? workspaceDir)
        {
            var envMap = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            var envFiles = new List<string>
            {
                Path.Combine(_yaml.GlobalConfigDir, ".env")
            };
            if (!string.IsNullOrWhiteSpace(workspaceDir))
            {
                envFiles.Add(Path.Combine(workspaceDir!, ".tealkit", ".env"));
                envFiles.Add(Path.Combine(workspaceDir!, ".env"));
            }
            foreach (var ef in envFiles)
            {
                if (!File.Exists(ef)) continue;
                try
                {
                    foreach (var rawLine in File.ReadAllLines(ef))
                    {
                        var line = rawLine.Trim();
                        if (line.Length == 0 || line.StartsWith("#")) continue;
                        var eq = line.IndexOf('=');
                        if (eq <= 0) continue;
                        var k = line.Substring(0, eq).Trim();
                        var v = line.Substring(eq + 1).Trim().Trim('"', '\'');
                        if (!string.IsNullOrEmpty(k)) envMap[k] = v;
                    }
                }
                catch { }
            }

            string LookupEnv(string varName)
            {
                if (envMap.TryGetValue(varName, out var fromFile) && !string.IsNullOrWhiteSpace(fromFile))
                    return fromFile;
                return Environment.GetEnvironmentVariable(varName) ?? string.Empty;
            }

            var trimmed = (rawApiKey ?? string.Empty).Trim();
            if (trimmed.StartsWith("${") && trimmed.EndsWith("}") && trimmed.Length > 3)
            {
                var varName = trimmed.Substring(2, trimmed.Length - 3).Trim();
                return LookupEnv(varName);
            }
            if (!string.IsNullOrEmpty(trimmed)) return trimmed;

            var p = (provider ?? string.Empty).Trim().ToLowerInvariant();
            var fallbackVar = p switch
            {
                "hetzner" => "HETZNER_API_KEY",
                "melious" => "MELIOUS_API_KEY",
                "mistral" => "MISTRAL_API_KEY",
                "openai" => "OPENAI_API_KEY",
                "anthropic" or "claude" => "ANTHROPIC_API_KEY",
                "gemini" => "GEMINI_API_KEY",
                "deepseek" => "DEEPSEEK_API_KEY",
                "groq" => "GROQ_API_KEY",
                _ => string.Empty
            };
            return string.IsNullOrEmpty(fallbackVar) ? string.Empty : LookupEnv(fallbackVar);
        }

        private static async Task<JObject> FetchProviderModelsAsync(string provider, string baseUrl, string apiKey)
        {
            try
            {
                var p = provider.Trim().ToLowerInvariant();
                var url = baseUrl.Trim().TrimEnd('/');
                if (string.IsNullOrEmpty(url))
                {
                    url = p switch
                    {
                        "ollama" => "http://localhost:11434",
                        "mistral" => "https://api.mistral.ai/v1",
                        "hetzner" => "https://inference.hetzner.com/v1",
                        "melious" => "https://api.melious.ai/v1",
                        "gemini" => "https://generativelanguage.googleapis.com/v1beta",
                        "anthropic" or "claude" => "https://api.anthropic.com",
                        "deepseek" => "https://api.deepseek.com/v1",
                        "groq" => "https://api.groq.com/openai/v1",
                        _ => "https://api.openai.com/v1"
                    };
                }

                string endpoint;
                if (p == "ollama" && !url.EndsWith("/v1", StringComparison.OrdinalIgnoreCase))
                {
                    endpoint = $"{url}/api/tags";
                }
                else if (p == "anthropic" || p == "claude")
                {
                    endpoint = url.EndsWith("/v1", StringComparison.OrdinalIgnoreCase)
                        ? $"{url}/models"
                        : $"{url}/v1/models";
                }
                else
                {
                    endpoint = $"{url}/models";
                }

                using var req = new HttpRequestMessage(HttpMethod.Get, endpoint);
                if (p == "gemini")
                {
                    if (!string.IsNullOrWhiteSpace(apiKey))
                        req.Headers.TryAddWithoutValidation("x-goog-api-key", apiKey.Trim());
                }
                else if (p == "anthropic" || p == "claude")
                {
                    req.Headers.TryAddWithoutValidation("anthropic-version", "2023-06-01");
                    if (!string.IsNullOrWhiteSpace(apiKey))
                        req.Headers.TryAddWithoutValidation("x-api-key", apiKey.Trim());
                }
                else if (!string.IsNullOrWhiteSpace(apiKey))
                {
                    req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey.Trim());
                }

                using var resp = await _http.SendAsync(req);
                var body = await resp.Content.ReadAsStringAsync();
                if (!resp.IsSuccessStatusCode)
                {
                    return new JObject { ["type"] = "fetch_provider_models_result", ["success"] = false, ["error"] = $"HTTP {(int)resp.StatusCode}" };
                }

                var root = JObject.Parse(body);
                var models = new JArray();
                if (root["data"] is JArray dataArr)
                {
                    foreach (var m in dataArr)
                    {
                        var id = m["id"]?.ToString();
                        if (!string.IsNullOrEmpty(id)) models.Add(id);
                    }
                }
                else if (root["models"] is JArray ollamaArr)
                {
                    foreach (var m in ollamaArr)
                    {
                        var name = m["name"]?.ToString() ?? m["model"]?.ToString();
                        if (!string.IsNullOrEmpty(name))
                        {
                            if (name.StartsWith("models/", StringComparison.OrdinalIgnoreCase))
                                name = name.Substring(7);
                            models.Add(name);
                        }
                    }
                }

                return new JObject
                {
                    ["type"] = "fetch_provider_models_result",
                    ["success"] = true,
                    ["models"] = models
                };
            }
            catch (Exception ex)
            {
                return new JObject
                {
                    ["type"] = "fetch_provider_models_result",
                    ["success"] = false,
                    ["error"] = ex.Message
                };
            }
        }

        private static JObject LoadClaudePermissionRules(string workspaceDir)
        {
            var filePath = Path.Combine(workspaceDir, ".claude", "settings.local.json");
            var allow = new JArray();
            var ask = new JArray();
            var deny = new JArray();
            try
            {
                if (File.Exists(filePath))
                {
                    var parsed = JObject.Parse(File.ReadAllText(filePath));
                    if (parsed["permissions"] is JObject perms)
                    {
                        if (perms["allow"] is JArray a) foreach (var x in a) if (!string.IsNullOrWhiteSpace(x?.ToString())) allow.Add(x!.ToString());
                        if (perms["ask"] is JArray k) foreach (var x in k) if (!string.IsNullOrWhiteSpace(x?.ToString())) ask.Add(x!.ToString());
                        if (perms["deny"] is JArray d) foreach (var x in d) if (!string.IsNullOrWhiteSpace(x?.ToString())) deny.Add(x!.ToString());
                    }
                }
            }
            catch { }

            return new JObject
            {
                ["filePath"] = filePath,
                ["allow"] = allow,
                ["ask"] = ask,
                ["deny"] = deny
            };
        }

        private static JObject SaveClaudePermissionRules(string workspaceDir, List<string> allowList, List<string> askList, List<string> denyList)
        {
            var dir = Path.Combine(workspaceDir, ".claude");
            var filePath = Path.Combine(dir, "settings.local.json");
            JObject existing;
            try
            {
                existing = File.Exists(filePath) ? JObject.Parse(File.ReadAllText(filePath)) : new JObject();
            }
            catch
            {
                existing = new JObject();
            }

            JArray Clean(List<string> items) => new JArray(
                items.Select(s => (s ?? string.Empty).Trim())
                    .Where(s => !string.IsNullOrEmpty(s))
                    .Distinct(StringComparer.Ordinal));

            var allow = Clean(allowList);
            var ask = Clean(askList);
            var deny = Clean(denyList);

            var perms = existing["permissions"] as JObject ?? new JObject();
            perms["allow"] = allow;
            perms["ask"] = ask;
            perms["deny"] = deny;
            existing["permissions"] = perms;

            try
            {
                Directory.CreateDirectory(dir);
                File.WriteAllText(filePath, existing.ToString(Formatting.Indented) + "\n", new UTF8Encoding(false));
            }
            catch { }

            return new JObject
            {
                ["filePath"] = filePath,
                ["allow"] = allow,
                ["ask"] = ask,
                ["deny"] = deny
            };
        }
    }
}
