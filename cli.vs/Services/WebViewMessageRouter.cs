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
        private readonly AgentProcessManager _agent;
        private readonly VsIdeBridge _ide;
        private readonly YamlConfigService _yaml;
        private readonly Action<object> _postToWebView;

        public WebViewMessageRouter(
            AgentProcessManager agent,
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
                        _agent.SendCommand(new { action = "get_status" });
                        _agent.SendCommand(new { action = "list_models" });
                        _agent.SendCommand(new { action = "list_skills" });
                        _agent.SendCommand(new { action = "get_session_history" });
                        _agent.SendCommand(new { action = "list_sessions" });
                    }
                    break;
                }

                case "prompt":
                    _agent.SendCommand(new
                    {
                        action = "prompt",
                        text = message.Value<string>("text") ?? string.Empty,
                        prompt = message.Value<string>("text") ?? string.Empty,
                        images = message["images"],
                        attachments = message["attachments"],
                        contextFiles = message["contextFiles"]
                    });
                    break;

                case "cancel":
                    _agent.SendCommand(new { action = "cancel" });
                    break;

                case "clear":
                case "clear_session":
                case "new_session":
                    _agent.SendCommand(new { action = "clear_session" });
                    break;

                case "set_mode":
                    _agent.SendCommand(new { action = "set_mode", mode = message.Value<string>("mode") ?? "code" });
                    break;

                case "set_model":
                    _agent.SendCommand(new { action = "set_model", model = message.Value<string>("model") ?? string.Empty });
                    break;

                case "permission_response":
                    _agent.SendCommand(new
                    {
                        action = "permission_response",
                        id = message.Value<string>("id"),
                        approved = message.Value<bool?>("approved") ?? false,
                        always = message.Value<bool?>("always") ?? false,
                        tool = message.Value<string>("tool"),
                        risk = message.Value<string>("risk")
                    });
                    break;

                case "restart_agent":
                {
                    var ws = await _ide.GetWorkspaceDirectoryAsync();
                    await Task.Run(() => _agent.Restart(ws));
                    PushAllConfigs();
                    break;
                }

                case "list_sessions":
                    _agent.SendCommand(new { action = "list_sessions" });
                    break;

                case "get_session_history":
                    _agent.SendCommand(new { action = "get_session_history" });
                    break;

                case "load_session":
                    _agent.SendCommand(new { action = "load_session", path = message.Value<string>("path") });
                    break;

                case "delete_session":
                    _agent.SendCommand(new { action = "delete_session", path = message.Value<string>("path") });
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
                                autoApproveExecute = perms.Value<bool?>("autoApproveExecute") ?? false,
                                autoApproveNetwork = perms.Value<bool?>("autoApproveNetwork") ?? false
                            });
                        }
                        if (!(message.Value<bool?>("silent") ?? false))
                        {
                            var reloaded = _yaml.LoadCliConfig(_agent.WorkspaceDir);
                            reloaded["type"] = "cli_config_data";
                            reloaded["savedAt"] = DateTime.Now.ToString("HH:mm:ss");
                            _postToWebView(reloaded);
                        }
                        _postToWebView(new { type = "cli_config_saved", success = true });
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
                    var rawPath = message.Value<string>("path") ?? string.Empty;
                    var fullPath = Path.IsPathRooted(rawPath)
                        ? rawPath
                        : Path.Combine(_agent.WorkspaceDir, rawPath);
                    var proposed = message.Value<string>("modified")
                        ?? message.Value<string>("content")
                        ?? string.Empty;
                    await _ide.OpenDiffAsync(fullPath, proposed, $"TealKit Diff: {Path.GetFileName(fullPath)}");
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
    }
}
