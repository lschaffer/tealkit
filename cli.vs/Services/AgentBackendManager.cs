using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace TealKit.VisualStudio.Services
{
    /// <summary>
    /// Coordinates instant switching between the bundled TealKit CLI backend
    /// ([AgentProcessManager]) and the optional user-installed Claude Code CLI
    /// backend ([ClaudeCodeBackend]), persisting preferences under %LOCALAPPDATA%\TealKit.
    /// </summary>
    public sealed class AgentBackendManager : IDisposable
    {
        private readonly AgentProcessManager _tealkit = new AgentProcessManager();
        private readonly ClaudeCodeBackend _claude = new ClaudeCodeBackend();
        private readonly ClaudeIdeBridge? _ideBridge;
        private string _activeEngine = "tealkit";
        private string _workspaceDir = string.Empty;

        public event Action<JObject>? OnEvent;
        public event Action<string>? OnStatusChanged;
        public event Action<string>? OnLog;

        public string ActiveEngine => _activeEngine;
        public string? ResolveClaudeCliPath() => _claude.ResolveClaudePath();
        public string WorkspaceDir => _activeEngine == "claude" ? _claude.WorkspaceDir : _tealkit.WorkspaceDir;
        public bool IsRunning => _activeEngine == "claude" ? _claude.IsRunning : _tealkit.IsRunning;
        public JObject? LastReadyEvent => _activeEngine == "claude" ? _claude.LastReadyEvent : _tealkit.LastReadyEvent;

        private static string StateFilePath => Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "TealKit",
            "vs_engine_settings.json");

        public AgentBackendManager(VsIdeBridge? ide = null)
        {
            LoadPersistedState();

            if (ide != null)
            {
                _ideBridge = new ClaudeIdeBridge(ide);
                _ideBridge.OnEvent += ev =>
                {
                    if (_activeEngine == "claude") OnEvent?.Invoke(ev);
                };
                _ideBridge.OnLog += line => OnLog?.Invoke(line);
            }

            _tealkit.OnEvent += ev =>
            {
                if (_activeEngine != "tealkit") return;
                ev["engine"] = "tealkit";
                OnEvent?.Invoke(ev);
            };
            _tealkit.OnStatusChanged += status =>
            {
                if (_activeEngine == "tealkit") OnStatusChanged?.Invoke(status);
            };
            _tealkit.OnLog += line => OnLog?.Invoke(line);

            _claude.OnEvent += ev =>
            {
                if (_activeEngine != "claude") return;
                ev["engine"] = "claude";
                OnEvent?.Invoke(ev);
            };
            _claude.OnStatusChanged += status =>
            {
                if (_activeEngine == "claude") OnStatusChanged?.Invoke(status);
            };
            _claude.OnLog += line => OnLog?.Invoke(line);
        }

        private void LoadPersistedState()
        {
            try
            {
                if (!File.Exists(StateFilePath)) return;
                var obj = JObject.Parse(File.ReadAllText(StateFilePath));
                var engine = obj.Value<string>("defaultEngine");
                if (string.Equals(engine, "claude", StringComparison.OrdinalIgnoreCase))
                {
                    _activeEngine = "claude";
                }
                var addDirs = (obj["claudeAdditionalDirs"] as JArray)?
                    .Select(t => t.Value<string>() ?? string.Empty)
                    .Where(s => !string.IsNullOrWhiteSpace(s))
                    .ToList() ?? new List<string>();
                _claude.UpdateSettings(new ClaudeBackendSettings
                {
                    CliPath = obj.Value<string>("claudeCliPath") ?? string.Empty,
                    PermissionMode = obj.Value<string>("claudePermissionMode") ?? "default",
                    Effort = obj.Value<string>("claudeEffort") ?? string.Empty,
                    Model = obj.Value<string>("claudeModel") ?? string.Empty,
                    AdditionalDirs = addDirs,
                    ShareTealKitMcp = obj.Value<bool?>("claudeShareMcpServers") ?? false,
                    AutoContinueBackgroundTasks = obj.Value<bool?>("claudeAutoContinueBackgroundTasks") ?? true
                }, restartIfRunning: false);
            }
            catch { }
        }

        private void SavePersistedState()
        {
            try
            {
                var dir = Path.GetDirectoryName(StateFilePath);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                var obj = new JObject
                {
                    ["defaultEngine"] = _activeEngine,
                    ["claudeCliPath"] = _claude.Settings.CliPath ?? string.Empty,
                    ["claudePermissionMode"] = _claude.Settings.PermissionMode ?? "default",
                    ["claudeEffort"] = _claude.Settings.Effort ?? string.Empty,
                    ["claudeModel"] = _claude.Settings.Model ?? string.Empty,
                    ["claudeAdditionalDirs"] = new JArray(_claude.Settings.AdditionalDirs ?? new List<string>()),
                    ["claudeShareMcpServers"] = _claude.Settings.ShareTealKitMcp,
                    ["claudeAutoContinueBackgroundTasks"] = _claude.Settings.AutoContinueBackgroundTasks
                };
                File.WriteAllText(StateFilePath, obj.ToString(Formatting.Indented));
            }
            catch { }
        }

        public async Task<JObject> GetEngineStatePayloadAsync()
        {
            await _claude.ProbeVersionAsync();
            var info = _claude.GetDetectedInfoPayload();
            info["engine"] = _activeEngine;
            return info;
        }

        public void ResolveIdeDiffDecision(string diffId, bool accepted)
        {
            _ideBridge?.ResolveDiffDecision(diffId, accepted);
        }

        public void Start(string workspaceDir)
        {
            _workspaceDir = workspaceDir;
            if (_activeEngine == "claude")
            {
                _claude.IdeBridgePort = _ideBridge?.Start(workspaceDir);
                _claude.Start(workspaceDir);
            }
            else
            {
                _tealkit.Start(workspaceDir);
            }
        }

        public void Restart(string? newWorkspaceDir = null)
        {
            if (!string.IsNullOrWhiteSpace(newWorkspaceDir)) _workspaceDir = newWorkspaceDir!;
            if (_activeEngine == "claude")
            {
                _claude.IdeBridgePort = _ideBridge?.Start(_workspaceDir);
                _claude.Restart(_workspaceDir);
            }
            else
            {
                _tealkit.Restart(_workspaceDir);
            }
        }

        public async Task<JObject> SwitchEngineAsync(string targetEngine, string workspaceDir)
        {
            var next = string.Equals(targetEngine, "claude", StringComparison.OrdinalIgnoreCase) ? "claude" : "tealkit";
            if (!string.IsNullOrWhiteSpace(workspaceDir)) _workspaceDir = workspaceDir;

            if (next != _activeEngine)
            {
                if (_activeEngine == "tealkit" && _tealkit.IsRunning)
                {
                    _tealkit.SendCommand(new { action = "cancel" });
                }
                else if (_activeEngine == "claude" && _claude.IsRunning)
                {
                    _claude.Dispose();
                }
                _activeEngine = next;
                SavePersistedState();
            }

            var state = await GetEngineStatePayloadAsync();
            var changeEvt = (JObject)state.DeepClone();
            changeEvt["event"] = "engine_changed";
            OnEvent?.Invoke(changeEvt);

            if (_activeEngine == "claude")
            {
                _claude.IdeBridgePort = _ideBridge?.Start(_workspaceDir);
                await Task.Run(() => _claude.Start(_workspaceDir));
            }
            else
            {
                _ideBridge?.Stop();
                _claude.IdeBridgePort = null;
                if (!_tealkit.IsRunning)
                {
                    await Task.Run(() => _tealkit.Start(_workspaceDir));
                }
                else
                {
                    _tealkit.SendCommand(new { action = "get_status" });
                    _tealkit.SendCommand(new { action = "list_models" });
                }
            }

            return state;
        }

        public async Task<JObject> SaveClaudeSettingsAsync(string cliPath, string permissionMode, string effort, List<string>? additionalDirs = null, bool? shareTealKitMcp = null, bool? autoContinueBackgroundTasks = null)
        {
            _claude.UpdateSettings(new ClaudeBackendSettings
            {
                CliPath = cliPath,
                PermissionMode = permissionMode,
                Effort = effort,
                Model = _claude.Settings.Model,
                AdditionalDirs = additionalDirs ?? _claude.Settings.AdditionalDirs,
                ShareTealKitMcp = shareTealKitMcp ?? _claude.Settings.ShareTealKitMcp,
                AutoContinueBackgroundTasks = autoContinueBackgroundTasks ?? _claude.Settings.AutoContinueBackgroundTasks
            }, restartIfRunning: _activeEngine == "claude");
            SavePersistedState();
            return await GetEngineStatePayloadAsync();
        }

        public void ListSessions()
        {
            if (_activeEngine == "claude") _claude.ListSessions();
            else _tealkit.SendCommand(new { action = "list_sessions" });
        }

        public void LoadSession(string path)
        {
            if (_activeEngine == "claude") _claude.LoadSession(path);
            else _tealkit.SendCommand(new { action = "load_session", path });
        }

        public void DeleteSession(string path)
        {
            if (_activeEngine == "claude") _claude.DeleteSession(path);
            else _tealkit.SendCommand(new { action = "delete_session", path });
        }

        public void SetEffort(string effort)
        {
            _claude.SetEffort(effort);
            SavePersistedState();
        }

        public void SendPrompt(string text, JToken? images, JToken? attachments, JToken? contextFiles)
        {
            if (_activeEngine == "claude")
            {
                _claude.SendPrompt(text, images, attachments, contextFiles);
            }
            else
            {
                _tealkit.SendCommand(new
                {
                    action = "prompt",
                    text = text ?? string.Empty,
                    prompt = text ?? string.Empty,
                    images = images,
                    attachments = attachments,
                    contextFiles = contextFiles
                });
            }
        }

        public void SteerPrompt(string text, JToken? images, JToken? attachments, JToken? contextFiles)
        {
            if (_activeEngine == "claude")
            {
                _claude.SteerPrompt(text, images, attachments, contextFiles);
            }
            else
            {
                _tealkit.SendCommand(new
                {
                    action = "steer",
                    text = text ?? string.Empty,
                    prompt = text ?? string.Empty,
                    images = images,
                    attachments = attachments,
                    contextFiles = contextFiles
                });
            }
        }

        public void RespondPermission(string id, bool approved, bool always, string? tool, string? risk, JToken? updatedInput = null)
        {
            if (_activeEngine == "claude")
            {
                _claude.RespondPermission(id, approved, always, updatedInput);
            }
            else
            {
                _tealkit.SendCommand(new
                {
                    action = "permission_response",
                    id = id,
                    requestId = id,
                    approved = approved,
                    allowed = approved,
                    always = always,
                    tool = tool,
                    risk = risk,
                    updatedInput = updatedInput
                });
            }
        }

        public void Cancel()
        {
            if (_activeEngine == "claude") _claude.Cancel();
            else _tealkit.SendCommand(new { action = "cancel" });
        }

        public void ClearSession()
        {
            if (_activeEngine == "claude") _claude.ClearSession();
            else _tealkit.SendCommand(new { action = "clear_session" });
        }

        public void SetMode(string mode)
        {
            if (_activeEngine == "claude") _claude.SetMode(mode);
            else _tealkit.SendCommand(new { action = "set_mode", mode = mode });
        }

        public void SetModel(string model)
        {
            if (_activeEngine == "claude")
            {
                _claude.SetModel(model);
                SavePersistedState();
            }
            else
            {
                _tealkit.SendCommand(new { action = "set_model", model = model });
            }
        }

        public void GetStatus()
        {
            if (_activeEngine == "claude") _claude.GetStatus();
            else _tealkit.SendCommand(new { action = "get_status" });
        }

        public void ListModels()
        {
            if (_activeEngine == "claude") _claude.ListModels();
            else _tealkit.SendCommand(new { action = "list_models" });
        }

        public void SendCommand(object payload)
        {
            if (_activeEngine == "tealkit")
            {
                _tealkit.SendCommand(payload);
            }
        }

        public void Dispose()
        {
            _ideBridge?.Dispose();
            _tealkit.Dispose();
            _claude.Dispose();
        }
    }
}
