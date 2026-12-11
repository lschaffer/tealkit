using System;
using System.Collections.Generic;
using System.IO;
using System.Threading.Tasks;
using Newtonsoft.Json.Linq;

namespace TealKit.VisualStudio.Services
{
    /// <summary>
    /// Routes WebView2 messages from the shared chat.js UI to tealkit.exe (JSON-RPC),
    /// Visual Studio IDE APIs (VsIdeBridge), and YAML config storage (YamlConfigService).
    /// </summary>
    public sealed class WebViewMessageRouter
    {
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
            // Wrap tealkit.exe RPC events in { type: 'agent_event', event: ev } matching cli.vscode chatViewProvider.ts
            _postToWebView(new JObject
            {
                ["type"] = "agent_event",
                ["event"] = ev
            });

            var eventName = ev.Value<string>("event") ?? string.Empty;
            if (eventName == "ready")
            {
                _agent.SendCommand(new { action = "list_models" });
                _agent.SendCommand(new { action = "list_skills" });
                _agent.SendCommand(new { action = "get_session_history" });
                _agent.SendCommand(new { action = "list_sessions" });
            }
            else if (eventName == "memory_archived")
            {
                var archives = _yaml.ListMemoryArchives(_agent.WorkspaceDir);
                _postToWebView(new { type = "memory_archives_data", archives });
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
                        always = message.Value<bool?>("always") ?? false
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
                    var path = message.Value<string>("path") ?? string.Empty;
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

                case "get_mcp_config":
                {
                    var cfg = _yaml.LoadMcpConfig(_agent.WorkspaceDir);
                    cfg["type"] = "mcp_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "get_web_search_config":
                {
                    var cfg = _yaml.LoadWebSearchConfig(_agent.WorkspaceDir);
                    cfg["type"] = "web_search_config_data";
                    _postToWebView(cfg);
                    break;
                }

                case "get_server_config":
                {
                    var cfg = _yaml.LoadServerConfig(_agent.WorkspaceDir);
                    cfg["type"] = "server_config_data";
                    _postToWebView(cfg);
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
                        _postToWebView(new { type = "cli_config_saved", success = true });
                    }
                    break;
                }

                case "open_file":
                {
                    var rawPath = message.Value<string>("filePath")
                        ?? message.Value<string>("path")
                        ?? string.Empty;
                    if (string.IsNullOrWhiteSpace(rawPath)) break;
                    var fullPath = Path.IsPathRooted(rawPath)
                        ? rawPath
                        : Path.Combine(_agent.WorkspaceDir, rawPath);
                    if (Directory.Exists(fullPath))
                    {
                        try { System.Diagnostics.Process.Start("explorer.exe", fullPath); } catch { }
                    }
                    else
                    {
                        await _ide.OpenFileAsync(fullPath, message.Value<int?>("line"));
                    }
                    break;
                }

                case "open_config_file":
                {
                    var fileName = message.Value<string>("file") ?? "config.yaml";
                    var path = _yaml.ResolveConfigPath(fileName, _agent.WorkspaceDir);
                    await _ide.OpenFileAsync(path);
                    break;
                }

                case "open_web_search_file":
                {
                    var path = _yaml.ResolveConfigPath("web_search.yaml", _agent.WorkspaceDir);
                    await _ide.OpenFileAsync(path);
                    break;
                }

                case "open_tasks":
                {
                    var tasksPath = Path.Combine(_agent.WorkspaceDir, "tasks.md");
                    await _ide.OpenFileAsync(tasksPath);
                    break;
                }

                case "review_diff":
                {
                    var rawPath = message.Value<string>("path") ?? string.Empty;
                    var fullPath = Path.IsPathRooted(rawPath)
                        ? rawPath
                        : Path.Combine(_agent.WorkspaceDir, rawPath);
                    var proposed = message.Value<string>("content") ?? string.Empty;
                    await _ide.OpenDiffAsync(fullPath, proposed, $"TealKit Diff: {Path.GetFileName(fullPath)}");
                    break;
                }

                case "apply_diff":
                {
                    var rawPath = message.Value<string>("path") ?? string.Empty;
                    var fullPath = Path.IsPathRooted(rawPath)
                        ? rawPath
                        : Path.Combine(_agent.WorkspaceDir, rawPath);
                    var content = message.Value<string>("content") ?? string.Empty;
                    var dir = Path.GetDirectoryName(fullPath);
                    if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                    File.WriteAllText(fullPath, content);
                    _postToWebView(new { type = "diff_applied", path = rawPath });
                    break;
                }

                case "search_workspace_files":
                {
                    var query = message.Value<string>("query") ?? string.Empty;
                    var files = _ide.SearchWorkspaceFiles(_agent.WorkspaceDir, query);
                    _postToWebView(new { type = "workspace_files_result", files });
                    break;
                }

                case "pick_attachments":
                {
                    var picked = await _ide.PickFilesAsync();
                    var items = new List<object>();
                    foreach (var p in picked)
                    {
                        items.Add(new { name = Path.GetFileName(p), path = p });
                    }
                    _postToWebView(new { type = "attachments_picked", files = items });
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

                case "get_skills":
                case "attach_skill":
                case "detach_skill":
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
    }
}
