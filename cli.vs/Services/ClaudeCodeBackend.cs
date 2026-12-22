using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace TealKit.VisualStudio.Services
{
    public sealed class ClaudeBackendSettings
    {
        public string CliPath { get; set; } = string.Empty;
        public string PermissionMode { get; set; } = "default";
        public string Effort { get; set; } = string.Empty;
        public string Model { get; set; } = string.Empty;
        public List<string> AdditionalDirs { get; set; } = new List<string>();
        public bool ShareTealKitMcp { get; set; } = false;
        public bool AutoContinueBackgroundTasks { get; set; } = true;
    }

    /// <summary>
    /// Spawns the user's locally installed Claude Code CLI (`claude`) in NDJSON
    /// stream-json mode and translates events into TealKit's shared WebView2 schema.
    /// </summary>
    public sealed class ClaudeCodeBackend : IDisposable
    {
        private readonly object _sync = new object();
        private readonly Dictionary<string, string> _toolNamesById = new Dictionary<string, string>();
        private readonly Dictionary<string, (string ToolName, JToken Input, JArray? Suggestions)> _pendingControls =
            new Dictionary<string, (string, JToken, JArray?)>();
        private readonly Dictionary<string, JObject> _activeBackgroundTasks =
            new Dictionary<string, JObject>(StringComparer.OrdinalIgnoreCase);
        private readonly HashSet<string> _notifiedTaskIds =
            new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        private readonly List<(string TaskId, string Status, string Description, string Summary)> _pendingCompletedTasks =
            new List<(string, string, string, string)>();
        private readonly Queue<string> _recentStderr = new Queue<string>();

        private CancellationTokenSource? _autoContinueCts;

        private Process? _process;
        private string _workspaceDir = string.Empty;
        private string _mode = "code";
        private string? _sessionId;
        private string _activeModel = "default";
        private int _toolsCount;
        private bool _isTurnActive;
        private bool _streamedTextInTurn;
        private DateTime _lastThinkingHeartbeat = DateTime.MinValue;
        private string? _detectedVersion;
        private bool? _loggedIn;
        private JObject? _rateLimit;
        private JArray _models = BuildFallbackModels();
        private string? _tempMcpConfigPath;
        private bool _disposed;

        public ClaudeBackendSettings Settings { get; private set; } = new ClaudeBackendSettings();
        public JObject? LastReadyEvent { get; private set; }
        public int? IdeBridgePort { get; set; }

        public event Action<JObject>? OnEvent;
        public event Action<string>? OnStatusChanged;
        public event Action<string>? OnLog;

        public string WorkspaceDir => _workspaceDir;

        public bool IsRunning
        {
            get
            {
                lock (_sync)
                {
                    return _process != null && !_process.HasExited;
                }
            }
        }

        public static JArray BuildFallbackModels()
        {
            return new JArray
            {
                new JObject
                {
                    ["name"] = "default",
                    ["model"] = "default",
                    ["displayName"] = "Default (Account Default)",
                    ["provider"] = "claude",
                    ["isDefault"] = true,
                    ["supportsEffort"] = true,
                    ["supportedEffortLevels"] = new JArray("low", "medium", "high", "max")
                },
                new JObject
                {
                    ["name"] = "opus",
                    ["model"] = "opus",
                    ["displayName"] = "Claude Opus (Latest)",
                    ["provider"] = "claude",
                    ["supportsEffort"] = true,
                    ["supportedEffortLevels"] = new JArray("low", "medium", "high", "xhigh", "max")
                },
                new JObject
                {
                    ["name"] = "sonnet",
                    ["model"] = "sonnet",
                    ["displayName"] = "Claude Sonnet (Latest)",
                    ["provider"] = "claude",
                    ["supportsEffort"] = true,
                    ["supportedEffortLevels"] = new JArray("low", "medium", "high", "max")
                },
                new JObject
                {
                    ["name"] = "haiku",
                    ["model"] = "haiku",
                    ["displayName"] = "Claude Haiku (Fast)",
                    ["provider"] = "claude",
                    ["supportsEffort"] = false,
                    ["supportedEffortLevels"] = new JArray()
                }
            };
        }

        private static string StripOuterQuotes(string? raw)
        {
            var trimmed = (raw ?? string.Empty).Trim();
            if (trimmed.Length >= 2 &&
                ((trimmed.StartsWith("\"") && trimmed.EndsWith("\"")) ||
                 (trimmed.StartsWith("'") && trimmed.EndsWith("'"))))
            {
                return trimmed.Substring(1, trimmed.Length - 2).Trim();
            }
            return trimmed;
        }

        private static string PreferNativeWindowsBinary(string filePath)
        {
            if (filePath.EndsWith(".cmd", StringComparison.OrdinalIgnoreCase) ||
                filePath.EndsWith(".bat", StringComparison.OrdinalIgnoreCase))
            {
                var dir = Path.GetDirectoryName(filePath);
                if (!string.IsNullOrEmpty(dir))
                {
                    var nativeExe = Path.Combine(dir!, "node_modules", "@anthropic-ai", "claude-code", "bin", "claude.exe");
                    if (File.Exists(nativeExe)) return nativeExe;
                }
            }
            return filePath;
        }

        private static string? ResolveCandidatePath(string rawPath)
        {
            var cleaned = StripOuterQuotes(rawPath);
            if (string.IsNullOrEmpty(cleaned)) return null;

            if (File.Exists(cleaned))
            {
                return PreferNativeWindowsBinary(cleaned);
            }

            if (Directory.Exists(cleaned))
            {
                var relCandidates = new[]
                {
                    "claude.exe",
                    "claude.cmd",
                    "claude.bat",
                    Path.Combine("bin", "claude.exe"),
                    Path.Combine("bin", "claude.cmd"),
                    Path.Combine("node_modules", "@anthropic-ai", "claude-code", "bin", "claude.exe")
                };
                foreach (var rel in relCandidates)
                {
                    try
                    {
                        var candidate = Path.Combine(cleaned, rel);
                        if (File.Exists(candidate)) return PreferNativeWindowsBinary(candidate);
                    }
                    catch { }
                }
            }

            return null;
        }

        public static string? FindNpmPath()
        {
            var pathEnv = Environment.GetEnvironmentVariable("PATH") ?? string.Empty;
            var exts = new[] { ".cmd", ".exe", ".bat" };
            foreach (var dir in pathEnv.Split(new[] { ';' }, StringSplitOptions.RemoveEmptyEntries))
            {
                var trimmed = StripOuterQuotes(dir);
                if (string.IsNullOrEmpty(trimmed)) continue;
                foreach (var ext in exts)
                {
                    try
                    {
                        var full = Path.Combine(trimmed, "npm" + ext);
                        if (File.Exists(full)) return full;
                    }
                    catch { }
                }
            }

            var pf = Environment.GetEnvironmentVariable("ProgramFiles") ?? @"C:\Program Files";
            var pf86 = Environment.GetEnvironmentVariable("ProgramFiles(x86)") ?? @"C:\Program Files (x86)";
            var nvmSymlink = StripOuterQuotes(Environment.GetEnvironmentVariable("NVM_SYMLINK"));
            var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);

            var candidates = new List<string>();
            if (!string.IsNullOrEmpty(nvmSymlink))
            {
                candidates.Add(Path.Combine(nvmSymlink, "npm.cmd"));
                candidates.Add(Path.Combine(nvmSymlink, "npm.exe"));
            }
            candidates.Add(Path.Combine(pf, "nodejs", "npm.cmd"));
            candidates.Add(Path.Combine(pf, "nodejs", "npm.exe"));
            candidates.Add(Path.Combine(pf86, "nodejs", "npm.cmd"));
            if (!string.IsNullOrEmpty(appData))
            {
                candidates.Add(Path.Combine(appData, "npm", "npm.cmd"));
            }

            foreach (var c in candidates)
            {
                try
                {
                    if (File.Exists(c)) return c;
                }
                catch { }
            }

            return null;
        }

        public string? ResolveClaudePath()
        {
            var configured = StripOuterQuotes(Settings.CliPath);
            if (!string.IsNullOrEmpty(configured))
            {
                var resolved = ResolveCandidatePath(configured);
                if (!string.IsNullOrEmpty(resolved))
                {
                    return resolved;
                }
            }

            var userProfile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var pf = Environment.GetEnvironmentVariable("ProgramFiles") ?? @"C:\Program Files";
            var nvmSymlink = StripOuterQuotes(Environment.GetEnvironmentVariable("NVM_SYMLINK"));

            var candidates = new List<string>
            {
                Path.Combine(userProfile, ".local", "bin", "claude.exe"),
                Path.Combine(appData, "npm", "claude.cmd"),
                Path.Combine(appData, "npm", "claude.exe"),
                Path.Combine(localAppData, "Programs", "claude", "claude.exe"),
                Path.Combine(userProfile, ".claude", "local", "claude.exe")
            };
            if (!string.IsNullOrEmpty(nvmSymlink))
            {
                candidates.Add(Path.Combine(nvmSymlink, "claude.exe"));
                candidates.Add(Path.Combine(nvmSymlink, "claude.cmd"));
            }
            candidates.Add(Path.Combine(pf, "nodejs", "claude.exe"));
            candidates.Add(Path.Combine(pf, "nodejs", "claude.cmd"));

            foreach (var c in candidates)
            {
                try
                {
                    if (File.Exists(c)) return PreferNativeWindowsBinary(c);
                }
                catch { }
            }

            var pathEnv = Environment.GetEnvironmentVariable("PATH") ?? string.Empty;
            var exts = new[] { ".exe", ".cmd", ".bat" };
            foreach (var dir in pathEnv.Split(new[] { ';' }, StringSplitOptions.RemoveEmptyEntries))
            {
                var trimmed = StripOuterQuotes(dir);
                if (string.IsNullOrEmpty(trimmed)) continue;
                foreach (var ext in exts)
                {
                    try
                    {
                        var full = Path.Combine(trimmed, "claude" + ext);
                        if (File.Exists(full)) return PreferNativeWindowsBinary(full);
                    }
                    catch { }
                }
            }

            return null;
        }

        public async Task<string?> ProbeVersionAsync()
        {
            var bin = ResolveClaudePath();
            if (string.IsNullOrEmpty(bin))
            {
                _detectedVersion = null;
                return null;
            }

            try
            {
                var psi = BuildProcessStartInfo(bin!, "--version", Environment.CurrentDirectory);
                using (var proc = Process.Start(psi))
                {
                    if (proc == null) return _detectedVersion;
                    var outTask = proc.StandardOutput.ReadToEndAsync();
                    var completed = await Task.WhenAny(outTask, Task.Delay(5000));
                    if (completed == outTask)
                    {
                        var text = (await outTask).Trim();
                        if (!string.IsNullOrEmpty(text))
                        {
                            _detectedVersion = text.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries).FirstOrDefault()?.Trim();
                        }
                    }
                    else
                    {
                        try { proc.Kill(); } catch { }
                    }
                }
            }
            catch { }

            return _detectedVersion;
        }

        public JObject GetDetectedInfoPayload()
        {
            var path = ResolveClaudePath();
            var npmPath = FindNpmPath();
            var payload = new JObject
            {
                ["claudeAvailable"] = !string.IsNullOrEmpty(path),
                ["claudePath"] = path ?? string.Empty,
                ["claudeVersion"] = _detectedVersion ?? string.Empty,
                ["claudeNpmAvailable"] = !string.IsNullOrEmpty(npmPath),
                ["claudeNpmPath"] = npmPath ?? string.Empty,
                ["claudeConfig"] = new JObject
                {
                    ["cliPath"] = Settings.CliPath ?? string.Empty,
                    ["permissionMode"] = Settings.PermissionMode ?? "default",
                    ["effort"] = Settings.Effort ?? string.Empty,
                    ["model"] = Settings.Model ?? string.Empty,
                    ["additionalDirs"] = new JArray(Settings.AdditionalDirs ?? new List<string>()),
                    ["shareTealKitMcp"] = Settings.ShareTealKitMcp,
                    ["autoContinueBackgroundTasks"] = Settings.AutoContinueBackgroundTasks
                }
            };
            if (_loggedIn.HasValue)
            {
                payload["claudeLoggedIn"] = _loggedIn.Value;
            }
            if (_rateLimit != null)
            {
                payload["claudeRateLimit"] = (JObject)_rateLimit.DeepClone();
            }
            return payload;
        }

        public void UpdateSettings(ClaudeBackendSettings next, bool restartIfRunning = true)
        {
            var prevDirs = string.Join("|", Settings.AdditionalDirs ?? new List<string>());
            var nextDirsList = (next.AdditionalDirs ?? new List<string>())
                .Select(d => (d ?? string.Empty).Trim())
                .Where(d => !string.IsNullOrEmpty(d))
                .Distinct(StringComparer.OrdinalIgnoreCase)
                .ToList();
            var nextDirs = string.Join("|", nextDirsList);

            var changed =
                !string.Equals(Settings.CliPath, next.CliPath, StringComparison.Ordinal) ||
                !string.Equals(Settings.PermissionMode, next.PermissionMode, StringComparison.Ordinal) ||
                !string.Equals(Settings.Effort, next.Effort, StringComparison.Ordinal) ||
                !string.Equals(Settings.Model, next.Model, StringComparison.Ordinal) ||
                Settings.ShareTealKitMcp != next.ShareTealKitMcp ||
                !string.Equals(prevDirs, nextDirs, StringComparison.OrdinalIgnoreCase);

            Settings = new ClaudeBackendSettings
            {
                CliPath = next.CliPath ?? string.Empty,
                PermissionMode = string.IsNullOrWhiteSpace(next.PermissionMode) ? "default" : next.PermissionMode,
                Effort = next.Effort ?? string.Empty,
                Model = next.Model ?? string.Empty,
                AdditionalDirs = nextDirsList,
                ShareTealKitMcp = next.ShareTealKitMcp,
                AutoContinueBackgroundTasks = next.AutoContinueBackgroundTasks
            };

            if (changed && restartIfRunning && IsRunning)
            {
                Start(_workspaceDir, _mode);
            }
        }

        private void CleanupTempMcpConfig()
        {
            if (!string.IsNullOrEmpty(_tempMcpConfigPath))
            {
                try { if (File.Exists(_tempMcpConfigPath)) File.Delete(_tempMcpConfigPath); } catch { }
                _tempMcpConfigPath = null;
            }
        }

        private string? WriteSharedMcpConfigIfEnabled()
        {
            CleanupTempMcpConfig();
            if (!Settings.ShareTealKitMcp) return null;
            try
            {
                var yaml = new YamlConfigService();
                var mcpCfg = yaml.LoadMcpConfig(_workspaceDir);
                var servers = mcpCfg["servers"] as JArray;
                if (servers == null || servers.Count == 0) return null;

                var envLookup = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                var envPaths = new[]
                {
                    Path.Combine(yaml.GlobalConfigDir, ".env"),
                    Path.Combine(_workspaceDir, ".tealkit", ".env"),
                    Path.Combine(_workspaceDir, ".env")
                };
                foreach (var ef in envPaths)
                {
                    if (!File.Exists(ef)) continue;
                    foreach (var rawLine in File.ReadAllLines(ef))
                    {
                        var line = rawLine.Trim();
                        if (string.IsNullOrEmpty(line) || line.StartsWith("#")) continue;
                        var eq = line.IndexOf('=');
                        if (eq <= 0) continue;
                        var k = line.Substring(0, eq).Trim();
                        var v = line.Substring(eq + 1).Trim().Trim('"', '\'');
                        if (!string.IsNullOrEmpty(k)) envLookup[k] = v;
                    }
                }

                string Expand(string input)
                {
                    return System.Text.RegularExpressions.Regex.Replace(input ?? string.Empty, @"\$\{([^}]+)\}", m =>
                    {
                        var key = m.Groups[1].Value.Trim();
                        if (envLookup.TryGetValue(key, out var val)) return val;
                        return Environment.GetEnvironmentVariable(key) ?? string.Empty;
                    });
                }

                var mcpServersObj = new JObject();
                foreach (var s in servers.OfType<JObject>())
                {
                    if (s.Value<bool?>("enabled") == false) continue;
                    var name = (s.Value<string>("name") ?? string.Empty).Trim();
                    var cmd = (s.Value<string>("command") ?? string.Empty).Trim();
                    if (string.IsNullOrEmpty(name) || string.IsNullOrEmpty(cmd)) continue;

                    var argsArr = new JArray();
                    if (s["args"] is JArray rawArgs)
                    {
                        foreach (var a in rawArgs) argsArr.Add(Expand(a.ToString()));
                    }
                    var entry = new JObject
                    {
                        ["command"] = cmd,
                        ["args"] = argsArr
                    };
                    if (s["env"] is JObject rawEnv && rawEnv.Count > 0)
                    {
                        var envOut = new JObject();
                        foreach (var prop in rawEnv.Properties())
                        {
                            envOut[prop.Name] = Expand(prop.Value.ToString());
                        }
                        entry["env"] = envOut;
                    }
                    mcpServersObj[name] = entry;
                }

                if (mcpServersObj.Count == 0) return null;
                var tmpPath = Path.Combine(Path.GetTempPath(), $"tealkit-vs-claude-mcp-{Process.GetCurrentProcess().Id}-{DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()}.json");
                File.WriteAllText(tmpPath, new JObject { ["mcpServers"] = mcpServersObj }.ToString(Formatting.Indented), Encoding.UTF8);
                _tempMcpConfigPath = tmpPath;
                OnLog?.Invoke($"[ClaudeCode] Forwarding {mcpServersObj.Count} enabled TealKit MCP server(s) via --mcp-config");
                return tmpPath;
            }
            catch (Exception ex)
            {
                OnLog?.Invoke($"[ClaudeCode] Failed to build --mcp-config from mcp.yaml: {ex.Message}");
                return null;
            }
        }

        private string EffectivePermissionMode()
        {
            if (string.Equals(_mode, "architect", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(_mode, "ask", StringComparison.OrdinalIgnoreCase))
            {
                return "plan";
            }
            return string.IsNullOrWhiteSpace(Settings.PermissionMode) ? "default" : Settings.PermissionMode;
        }

        private static ProcessStartInfo BuildProcessStartInfo(string binPath, string args, string workingDir)
        {
            var isScript = binPath.EndsWith(".cmd", StringComparison.OrdinalIgnoreCase) ||
                           binPath.EndsWith(".bat", StringComparison.OrdinalIgnoreCase);
            var comSpec = Environment.GetEnvironmentVariable("ComSpec");
            if (string.IsNullOrWhiteSpace(comSpec)) comSpec = "cmd.exe";

            var psi = new ProcessStartInfo
            {
                FileName = isScript ? comSpec! : binPath,
                Arguments = isScript ? $"/d /s /c \"\"{binPath}\" {args}\"" : args,
                WorkingDirectory = Directory.Exists(workingDir) ? workingDir : Environment.CurrentDirectory,
                UseShellExecute = false,
                RedirectStandardInput = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8
            };
            return psi;
        }

        public void Start(string workspaceDir, string initialMode = "code")
        {
            lock (_sync)
            {
                if (_disposed) return;
                StopInternal();
                _recentStderr.Clear();

                _workspaceDir = string.IsNullOrWhiteSpace(workspaceDir)
                    ? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)
                    : workspaceDir;
                _mode = string.IsNullOrWhiteSpace(initialMode) ? "code" : initialMode;

                var bin = ResolveClaudePath();
                if (string.IsNullOrEmpty(bin))
                {
                    OnStatusChanged?.Invoke("error");
                    var npmPath = FindNpmPath();
                    var configured = StripOuterQuotes(Settings.CliPath);
                    var configuredHint = !string.IsNullOrEmpty(configured)
                        ? $" (configured path \"{configured}\" did not contain a claude executable)"
                        : string.Empty;
                    var msg = !string.IsNullOrEmpty(npmPath)
                        ? $"Claude Code CLI (`claude`) was not found on PATH{configuredHint}. Node.js/npm was detected — click \"Install Claude CLI\" or run `npm install -g @anthropic-ai/claude-code`, then run `claude auth login`."
                        : $"Claude Code CLI (`claude`) was not found on PATH{configuredHint}. Install Node.js (https://nodejs.org) and run `npm install -g @anthropic-ai/claude-code`, or use `irm https://claude.ai/install.ps1 | iex`, then run `claude auth login`.";
                    OnLog?.Invoke($"[ClaudeCode] {msg}");
                    OnEvent?.Invoke(new JObject
                    {
                        ["event"] = "error",
                        ["engine"] = "claude",
                        ["code"] = "CLAUDE_NOT_FOUND",
                        ["message"] = msg,
                        ["npmAvailable"] = !string.IsNullOrEmpty(npmPath),
                        ["npmPath"] = npmPath ?? string.Empty
                    });
                    OnEvent?.Invoke(new JObject
                    {
                        ["event"] = "models",
                        ["engine"] = "claude",
                        ["models"] = (JArray)_models.DeepClone()
                    });
                    return;
                }

                var argList = new List<string>
                {
                    "-p",
                    "--input-format", "stream-json",
                    "--output-format", "stream-json",
                    "--include-partial-messages",
                    "--verbose",
                    "--permission-prompt-tool", "stdio",
                    "--permission-mode", EffectivePermissionMode()
                };

                if (!string.IsNullOrWhiteSpace(Settings.Model) &&
                    !string.Equals(Settings.Model, "default", StringComparison.OrdinalIgnoreCase))
                {
                    argList.Add("--model");
                    argList.Add(Settings.Model);
                }

                if (!string.IsNullOrWhiteSpace(Settings.Effort))
                {
                    argList.Add("--effort");
                    argList.Add(Settings.Effort);
                }

                if (IdeBridgePort.HasValue && IdeBridgePort.Value > 0)
                {
                    argList.Add("--ide");
                }

                var sharedMcpFile = WriteSharedMcpConfigIfEnabled();
                if (!string.IsNullOrEmpty(sharedMcpFile))
                {
                    argList.Add("--mcp-config");
                    argList.Add(sharedMcpFile!.Contains(" ") ? $"\"{sharedMcpFile}\"" : sharedMcpFile);
                }

                if (Settings.AdditionalDirs != null)
                {
                    var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { Path.GetFullPath(_workspaceDir) };
                    foreach (var rawDir in Settings.AdditionalDirs)
                    {
                        var trimmed = (rawDir ?? string.Empty).Trim();
                        if (string.IsNullOrEmpty(trimmed)) continue;
                        try
                        {
                            var abs = Path.IsPathRooted(trimmed) ? Path.GetFullPath(trimmed) : Path.GetFullPath(Path.Combine(_workspaceDir, trimmed));
                            if (Directory.Exists(abs) && seen.Add(abs))
                            {
                                argList.Add("--add-dir");
                                argList.Add(abs.Contains(" ") ? $"\"{abs}\"" : abs);
                            }
                        }
                        catch { }
                    }
                }

                if (!string.IsNullOrWhiteSpace(_sessionId))
                {
                    argList.Add("--resume");
                    argList.Add(_sessionId!);
                }

                var argStr = string.Join(" ", argList);
                var psi = BuildProcessStartInfo(bin!, argStr, _workspaceDir);
                if (!string.IsNullOrWhiteSpace(Settings.Effort))
                {
                    psi.EnvironmentVariables["CLAUDE_CODE_EFFORT_LEVEL"] = Settings.Effort;
                }
                if (IdeBridgePort.HasValue && IdeBridgePort.Value > 0)
                {
                    psi.EnvironmentVariables["CLAUDE_CODE_SSE_PORT"] = IdeBridgePort.Value.ToString();
                    psi.EnvironmentVariables["ENABLE_IDE_INTEGRATION"] = "true";
                }
                if (string.IsNullOrWhiteSpace(psi.EnvironmentVariables["CLAUDE_CODE_GIT_BASH_PATH"]))
                {
                    var gitBash = YamlConfigService.DetectGitBashOnWindows();
                    if (!string.IsNullOrWhiteSpace(gitBash))
                    {
                        psi.EnvironmentVariables["CLAUDE_CODE_GIT_BASH_PATH"] = gitBash!;
                    }
                }

                try
                {
                    var proc = new Process { StartInfo = psi, EnableRaisingEvents = true };
                    proc.Exited += (s, e) =>
                    {
                        if (!IsCurrentProcess(proc)) return;
                        var exitCode = 0;
                        try { exitCode = proc.ExitCode; } catch { }
                        string stderrSummary;
                        lock (_sync)
                        {
                            _isTurnActive = false;
                            CancelAutoContinueLocked();
                            _pendingCompletedTasks.Clear();
                            _activeBackgroundTasks.Clear();
                            stderrSummary = string.Join("\n", _recentStderr);
                        }
                        OnStatusChanged?.Invoke("disconnected");
                        OnLog?.Invoke($"[ClaudeCode] Process exited with code {exitCode}");
                        if (exitCode != 0 && !string.IsNullOrWhiteSpace(stderrSummary))
                        {
                            OnEvent?.Invoke(new JObject
                            {
                                ["event"] = "error",
                                ["engine"] = "claude",
                                ["message"] = $"claude CLI exited with code {exitCode}:\n{stderrSummary}"
                            });
                        }
                        OnEvent?.Invoke(new JObject
                        {
                            ["event"] = "process_closed",
                            ["engine"] = "claude",
                            ["code"] = exitCode
                        });
                    };

                    proc.Start();
                    _process = proc;
                    OnStatusChanged?.Invoke("ready");
                    OnLog?.Invoke($"[ClaudeCode] Started {bin} (PID {proc.Id}) in {_workspaceDir}");

                    _ = Task.Run(() => ReadStdoutLoopAsync(proc));
                    _ = Task.Run(() => ReadStderrLoopAsync(proc));
                    _ = Task.Run(() => ProbeVersionAsync());

                    var readyEvt = new JObject
                    {
                        ["event"] = "ready",
                        ["engine"] = "claude",
                        ["mode"] = _mode,
                        ["model"] = string.IsNullOrWhiteSpace(Settings.Model) ? _activeModel : Settings.Model,
                        ["effort"] = Settings.Effort ?? string.Empty,
                        ["toolsCount"] = _toolsCount,
                        ["ragConfigured"] = false
                    };
                    LastReadyEvent = readyEvt;
                    OnEvent?.Invoke(readyEvt);
                    OnEvent?.Invoke(new JObject
                    {
                        ["event"] = "models",
                        ["engine"] = "claude",
                        ["models"] = (JArray)_models.DeepClone()
                    });

                    // Send initialize control_request so Claude CLI returns live versioned models & effort capabilities
                    WriteStdinLocked(new JObject
                    {
                        ["type"] = "control_request",
                        ["request_id"] = $"init_{DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()}",
                        ["request"] = new JObject { ["subtype"] = "initialize" }
                    });
                }
                catch (Exception ex)
                {
                    OnStatusChanged?.Invoke("error");
                    OnLog?.Invoke($"[ClaudeCode] Failed to start claude CLI: {ex.Message}");
                    OnEvent?.Invoke(new JObject
                    {
                        ["event"] = "error",
                        ["engine"] = "claude",
                        ["code"] = "SPAWN_ERROR",
                        ["message"] = $"Failed to start claude CLI ({bin}): {ex.Message}"
                    });
                }
            }
        }

        public void Restart(string? workspaceDir = null)
        {
            var dir = !string.IsNullOrWhiteSpace(workspaceDir) ? workspaceDir! : _workspaceDir;
            Start(dir, _mode);
        }

        private static JArray BuildUserContentBlocks(string text, JToken? images, JToken? attachments, JToken? contextFiles)
        {
            var contentBlocks = new JArray();
            var fullText = text ?? string.Empty;

            if (contextFiles is JArray ctxArr && ctxArr.Count > 0)
            {
                var refs = string.Join(" ", ctxArr.Select(c => "@" + c.ToString()));
                fullText = refs + "\n\n" + fullText;
            }

            if (!string.IsNullOrWhiteSpace(fullText))
            {
                contentBlocks.Add(new JObject
                {
                    ["type"] = "text",
                    ["text"] = fullText
                });
            }

            void AppendImages(JToken? tok)
            {
                if (!(tok is JArray arr)) return;
                foreach (var item in arr.OfType<JObject>())
                {
                    var mime = item.Value<string>("mimeType") ?? "image/png";
                    if (!mime.StartsWith("image/", StringComparison.OrdinalIgnoreCase)) continue;
                    var raw = item.Value<string>("base64") ?? item.Value<string>("data") ?? string.Empty;
                    if (string.IsNullOrWhiteSpace(raw)) continue;
                    var commaIdx = raw.IndexOf(',');
                    var cleaned = (raw.StartsWith("data:", StringComparison.OrdinalIgnoreCase) && commaIdx >= 0)
                        ? raw.Substring(commaIdx + 1)
                        : raw;
                    contentBlocks.Add(new JObject
                    {
                        ["type"] = "image",
                        ["source"] = new JObject
                        {
                            ["type"] = "base64",
                            ["media_type"] = mime,
                            ["data"] = cleaned
                        }
                    });
                }
            }

            AppendImages(images);
            AppendImages(attachments);
            return contentBlocks;
        }

        public void SendPrompt(string text, JToken? images, JToken? attachments, JToken? contextFiles)
        {
            if (!IsRunning)
            {
                Start(_workspaceDir, _mode);
                if (!IsRunning) return;
            }

            var contentBlocks = BuildUserContentBlocks(text, images, attachments, contextFiles);
            if (contentBlocks.Count == 0) return;

            lock (_sync)
            {
                CancelAutoContinueLocked();
                _pendingCompletedTasks.Clear();
                _isTurnActive = true;
                _streamedTextInTurn = false;
                OnEvent?.Invoke(new JObject { ["event"] = "start", ["engine"] = "claude" });
                WriteStdinLocked(new JObject
                {
                    ["type"] = "user",
                    ["message"] = new JObject
                    {
                        ["role"] = "user",
                        ["content"] = contentBlocks
                    }
                });
            }
        }

        public bool SteerPrompt(string text, JToken? images, JToken? attachments, JToken? contextFiles)
        {
            if (!IsRunning || !_isTurnActive)
            {
                SendPrompt(text, images, attachments, contextFiles);
                return false;
            }

            var contentBlocks = BuildUserContentBlocks(text, images, attachments, contextFiles);
            if (contentBlocks.Count == 0) return false;

            lock (_sync)
            {
                CancelAutoContinueLocked();
                WriteStdinLocked(new JObject
                {
                    ["type"] = "user",
                    ["message"] = new JObject
                    {
                        ["role"] = "user",
                        ["content"] = contentBlocks
                    }
                });
                OnEvent?.Invoke(new JObject
                {
                    ["event"] = "steer_injected",
                    ["engine"] = "claude",
                    ["message"] = text ?? string.Empty
                });
            }
            return true;
        }

        public void RespondPermission(string id, bool approved, bool always, JToken? updatedInput = null)
        {
            (string ToolName, JToken Input, JArray? Suggestions) pending = (string.Empty, new JObject(), null);
            lock (_sync)
            {
                if (_pendingControls.TryGetValue(id, out var found))
                {
                    pending = found;
                    _pendingControls.Remove(id);
                }

                JObject responseBody;
                if (approved)
                {
                    responseBody = new JObject
                    {
                        ["behavior"] = "allow",
                        ["updatedInput"] = updatedInput ?? pending.Input ?? new JObject()
                    };
                    // Never auto-allow AskUserQuestion — Claude Code CLI requires interactive answers
                    // in updatedInput.answers for every AskUserQuestion turn.
                    var isAskUserQuestion = string.Equals(pending.ToolName, "AskUserQuestion", StringComparison.OrdinalIgnoreCase);
                    if (always && !isAskUserQuestion)
                    {
                        if (pending.Suggestions != null && pending.Suggestions.Count > 0)
                        {
                            responseBody["updatedPermissions"] = (JArray)pending.Suggestions.DeepClone();
                        }
                        else if (!string.IsNullOrEmpty(pending.ToolName))
                        {
                            responseBody["updatedPermissions"] = new JArray
                            {
                                new JObject
                                {
                                    ["type"] = "addRules",
                                    ["rules"] = new JArray { new JObject { ["toolName"] = pending.ToolName } },
                                    ["behavior"] = "allow",
                                    ["destination"] = "session"
                                }
                            };
                        }
                    }
                }
                else
                {
                    responseBody = new JObject
                    {
                        ["behavior"] = "deny",
                        ["message"] = "Denied by user in TealKit Coder."
                    };
                }

                WriteStdinLocked(new JObject
                {
                    ["type"] = "control_response",
                    ["response"] = new JObject
                    {
                        ["subtype"] = "success",
                        ["request_id"] = id,
                        ["response"] = responseBody
                    }
                });
            }
        }

        public void SetMode(string mode)
        {
            _mode = string.Equals(mode, "rag", StringComparison.OrdinalIgnoreCase) ? "ask" : (mode ?? "code");
            OnEvent?.Invoke(new JObject
            {
                ["event"] = "mode_changed",
                ["engine"] = "claude",
                ["mode"] = _mode,
                ["model"] = string.IsNullOrWhiteSpace(Settings.Model) ? _activeModel : Settings.Model
            });
            if (IsRunning) Start(_workspaceDir, _mode);
        }

        public void SetModel(string model)
        {
            var trimmed = (model ?? string.Empty).Trim();
            Settings.Model = trimmed;
            _activeModel = string.IsNullOrEmpty(trimmed) ? "default" : trimmed;
            OnEvent?.Invoke(new JObject
            {
                ["event"] = "model_changed",
                ["engine"] = "claude",
                ["mode"] = _mode,
                ["model"] = _activeModel
            });
            if (IsRunning) Start(_workspaceDir, _mode);
        }

        public void SetEffort(string effort)
        {
            Settings.Effort = effort ?? string.Empty;
            if (IsRunning) Start(_workspaceDir, _mode);
        }

        public void GetStatus()
        {
            JArray bgSnapshot;
            lock (_sync)
            {
                bgSnapshot = SnapshotBackgroundTasksLocked();
            }
            OnEvent?.Invoke(new JObject
            {
                ["event"] = "status",
                ["engine"] = "claude",
                ["mode"] = _mode,
                ["model"] = string.IsNullOrWhiteSpace(Settings.Model) ? _activeModel : Settings.Model,
                ["effort"] = Settings.Effort ?? string.Empty,
                ["toolsCount"] = _toolsCount,
                ["ragConfigured"] = false,
                ["isTurnActive"] = _isTurnActive,
                ["backgroundTasks"] = bgSnapshot
            });
            ListModels();
        }

        public void ListModels()
        {
            OnEvent?.Invoke(new JObject
            {
                ["event"] = "models",
                ["engine"] = "claude",
                ["models"] = (JArray)_models.DeepClone()
            });
        }

        public void Cancel()
        {
            lock (_sync)
            {
                if (_process == null || _process.HasExited) return;
                _isTurnActive = false;
                _streamedTextInTurn = false;
                StopInternal();
            }
            OnEvent?.Invoke(new JObject { ["event"] = "cancelled", ["engine"] = "claude" });
            Start(_workspaceDir, _mode);
        }

        public void ClearSession()
        {
            lock (_sync)
            {
                _sessionId = null;
                _isTurnActive = false;
                _streamedTextInTurn = false;
                _toolNamesById.Clear();
                _pendingControls.Clear();
                CancelAutoContinueLocked();
                _pendingCompletedTasks.Clear();
                _activeBackgroundTasks.Clear();
                _notifiedTaskIds.Clear();
            }
            OnEvent?.Invoke(new JObject { ["event"] = "session_cleared", ["engine"] = "claude" });
            if (IsRunning) Start(_workspaceDir, _mode);
        }

        private async Task ReadStdoutLoopAsync(Process proc)
        {
            try
            {
                while (IsCurrentProcess(proc) && !proc.StandardOutput.EndOfStream)
                {
                    var line = await proc.StandardOutput.ReadLineAsync();
                    if (!IsCurrentProcess(proc)) break;
                    if (string.IsNullOrWhiteSpace(line)) continue;
                    var trimmed = line.Trim();
                    if (!trimmed.StartsWith("{"))
                    {
                        OnLog?.Invoke($"[ClaudeCode RAW] {trimmed}");
                        continue;
                    }
                    try
                    {
                        var obj = JObject.Parse(trimmed);
                        HandleStreamObject(obj);
                    }
                    catch
                    {
                        OnLog?.Invoke($"[ClaudeCode MALFORMED] {(trimmed.Length > 200 ? trimmed.Substring(0, 200) : trimmed)}");
                    }
                }
            }
            catch (Exception ex)
            {
                if (IsCurrentProcess(proc))
                {
                    OnLog?.Invoke($"[ClaudeCode] stdout error: {ex.Message}");
                }
            }
        }

        private async Task ReadStderrLoopAsync(Process proc)
        {
            try
            {
                while (IsCurrentProcess(proc) && !proc.StandardError.EndOfStream)
                {
                    var line = await proc.StandardError.ReadLineAsync();
                    if (!IsCurrentProcess(proc)) break;
                    if (string.IsNullOrWhiteSpace(line)) continue;
                    lock (_sync)
                    {
                        _recentStderr.Enqueue(line);
                        while (_recentStderr.Count > 10) _recentStderr.Dequeue();
                    }
                    OnLog?.Invoke($"[ClaudeCode STDERR] {line}");
                }
            }
            catch { }
        }

        private void HandleStreamObject(JObject obj)
        {
            var sid = obj.Value<string>("session_id");
            if (!string.IsNullOrWhiteSpace(sid)) _sessionId = sid;

            var type = obj.Value<string>("type") ?? string.Empty;
            switch (type)
            {
                case "system":
                {
                    var subtype = obj.Value<string>("subtype") ?? string.Empty;
                    if (subtype == "init")
                    {
                        var model = obj.Value<string>("model");
                        if (!string.IsNullOrWhiteSpace(model)) _activeModel = model!;
                        if (obj["tools"] is JArray toolsArr) _toolsCount = toolsArr.Count;
                        if (obj["models"] is JArray modelsArr && modelsArr.Count > 0)
                        {
                            _models = NormalizeModels(modelsArr);
                            ListModels();
                        }
                        var readyEvt = new JObject
                        {
                            ["event"] = "ready",
                            ["engine"] = "claude",
                            ["mode"] = _mode,
                            ["model"] = _activeModel,
                            ["effort"] = Settings.Effort ?? string.Empty,
                            ["toolsCount"] = _toolsCount,
                            ["ragConfigured"] = false
                        };
                        LastReadyEvent = readyEvt;
                        OnEvent?.Invoke(readyEvt);
                    }
                    else if (subtype == "status")
                    {
                        var st = obj.Value<string>("status");
                        if (!string.IsNullOrWhiteSpace(st))
                        {
                            OnEvent?.Invoke(new JObject { ["event"] = "log", ["engine"] = "claude", ["message"] = $"[Claude] {st}" });
                        }
                    }
                    else if (subtype == "task_started")
                    {
                        var nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                        var taskId = (obj.Value<string>("task_id") ?? obj.Value<string>("taskId") ?? $"bg_{nowMs}").Trim();
                        var taskType = (obj.Value<string>("task_type") ?? obj.Value<string>("taskType") ?? string.Empty).Trim();
                        var desc = (obj.Value<string>("description") ?? obj.Value<string>("summary") ?? "Background task").Trim();
                        JArray activeTasks;
                        lock (_sync)
                        {
                            CancelAutoContinueLocked();
                            _notifiedTaskIds.Remove(taskId);
                            var entry = new JObject
                            {
                                ["taskId"] = taskId,
                                ["description"] = desc,
                                ["status"] = "running",
                                ["startedAt"] = nowMs,
                                ["updatedAt"] = nowMs
                            };
                            if (!string.IsNullOrEmpty(taskType)) entry["taskType"] = taskType;
                            _activeBackgroundTasks[taskId] = entry;
                            activeTasks = SnapshotBackgroundTasksLocked();
                        }
                        var ev = new JObject
                        {
                            ["event"] = "background_task_started",
                            ["engine"] = "claude",
                            ["taskId"] = taskId,
                            ["description"] = desc,
                            ["activeTasks"] = activeTasks
                        };
                        if (!string.IsNullOrEmpty(taskType)) ev["taskType"] = taskType;
                        OnEvent?.Invoke(ev);
                    }
                    else if (subtype == "task_progress")
                    {
                        var taskId = (obj.Value<string>("task_id") ?? obj.Value<string>("taskId") ?? string.Empty).Trim();
                        if (!string.IsNullOrEmpty(taskId))
                        {
                            var nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                            string desc;
                            string lastTool;
                            string summary;
                            JArray activeTasks;
                            lock (_sync)
                            {
                                _activeBackgroundTasks.TryGetValue(taskId, out var existing);
                                desc = (obj.Value<string>("description") ?? existing?.Value<string>("description") ?? "Background task").Trim();
                                lastTool = (obj.Value<string>("last_tool_name") ?? obj.Value<string>("lastToolName") ?? existing?.Value<string>("lastToolName") ?? string.Empty).Trim();
                                summary = (obj.Value<string>("summary") ?? existing?.Value<string>("summary") ?? string.Empty).Trim();
                                var taskType = (existing?.Value<string>("taskType") ?? obj.Value<string>("task_type") ?? obj.Value<string>("taskType") ?? string.Empty).Trim();
                                var entry = new JObject
                                {
                                    ["taskId"] = taskId,
                                    ["description"] = desc,
                                    ["status"] = "running",
                                    ["startedAt"] = existing?.Value<long?>("startedAt") ?? nowMs,
                                    ["updatedAt"] = nowMs
                                };
                                if (!string.IsNullOrEmpty(taskType)) entry["taskType"] = taskType;
                                if (!string.IsNullOrEmpty(lastTool)) entry["lastToolName"] = lastTool;
                                if (!string.IsNullOrEmpty(summary)) entry["summary"] = summary;
                                _activeBackgroundTasks[taskId] = entry;
                                activeTasks = SnapshotBackgroundTasksLocked();
                            }
                            var ev = new JObject
                            {
                                ["event"] = "background_task_progress",
                                ["engine"] = "claude",
                                ["taskId"] = taskId,
                                ["description"] = desc,
                                ["activeTasks"] = activeTasks
                            };
                            if (!string.IsNullOrEmpty(lastTool)) ev["lastToolName"] = lastTool;
                            if (!string.IsNullOrEmpty(summary)) ev["summary"] = summary;
                            OnEvent?.Invoke(ev);
                        }
                    }
                    else if (subtype == "task_notification")
                    {
                        var nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                        var taskId = (obj.Value<string>("task_id") ?? obj.Value<string>("taskId") ?? $"bg_{nowMs}").Trim();
                        var rawStatus = (obj.Value<string>("status") ?? "completed").Trim().ToLowerInvariant();
                        var status = (rawStatus == "failed" || rawStatus == "error")
                            ? "failed"
                            : (rawStatus == "stopped" || rawStatus == "cancelled" || rawStatus == "killed")
                                ? "stopped"
                                : "completed";
                        var desc = (obj.Value<string>("description") ?? string.Empty).Trim();
                        var summary = (obj.Value<string>("summary") ?? obj.Value<string>("result") ?? string.Empty).Trim();
                        var outputFile = (obj.Value<string>("output_file") ?? obj.Value<string>("outputFile") ?? string.Empty).Trim();
                        var taskType = (obj.Value<string>("task_type") ?? obj.Value<string>("taskType") ?? string.Empty).Trim();
                        EmitBackgroundTaskDone(taskId, status, desc, summary, outputFile, taskType);
                    }
                    break;
                }

                case "control_response":
                {
                    var resp = obj["response"]?["response"] as JObject ?? obj["response"] as JObject;
                    var rawModels = (resp?["models"] ?? resp?["supported_models"] ?? resp?["supportedModels"]) as JArray;
                    if (rawModels != null && rawModels.Count > 0)
                    {
                        _models = NormalizeModels(rawModels);
                        ListModels();
                    }
                    if (resp?["account"] is JObject acct)
                    {
                        var tokenSource = (acct.Value<string>("tokenSource") ?? acct.Value<string>("token_source") ?? string.Empty).Trim();
                        if (!string.IsNullOrEmpty(tokenSource))
                        {
                            var loggedIn = !string.Equals(tokenSource, "none", StringComparison.OrdinalIgnoreCase);
                            _loggedIn = loggedIn;
                            OnEvent?.Invoke(new JObject
                            {
                                ["event"] = "claude_auth_status",
                                ["engine"] = "claude",
                                ["loggedIn"] = loggedIn,
                                ["tokenSource"] = tokenSource
                            });
                        }
                    }
                    break;
                }

                case "stream_event":
                {
                    var inner = obj["event"] as JObject;
                    var innerType = inner?.Value<string>("type") ?? string.Empty;
                    if (innerType == "content_block_delta")
                    {
                        var delta = inner?["delta"] as JObject;
                        var deltaType = delta?.Value<string>("type") ?? string.Empty;
                        if (deltaType == "text_delta")
                        {
                            var txt = delta?.Value<string>("text");
                            if (!string.IsNullOrEmpty(txt))
                            {
                                lock (_sync)
                                {
                                    CancelAutoContinueLocked();
                                    _pendingCompletedTasks.Clear();
                                }
                                if (!_isTurnActive)
                                {
                                    _isTurnActive = true;
                                    OnEvent?.Invoke(new JObject { ["event"] = "start", ["engine"] = "claude" });
                                }
                                _streamedTextInTurn = true;
                                OnEvent?.Invoke(new JObject { ["event"] = "chunk", ["text"] = txt });
                            }
                        }
                        else if (deltaType == "thinking_delta")
                        {
                            if ((DateTime.UtcNow - _lastThinkingHeartbeat).TotalSeconds >= 4)
                            {
                                _lastThinkingHeartbeat = DateTime.UtcNow;
                                OnEvent?.Invoke(new JObject { ["event"] = "log", ["message"] = "Claude is reasoning..." });
                            }
                        }
                    }
                    else if (innerType == "content_block_start")
                    {
                        var block = inner?["content_block"] as JObject;
                        if (block?.Value<string>("type") == "tool_use")
                        {
                            var name = block.Value<string>("name") ?? "tool";
                            var id = block.Value<string>("id");
                            if (!string.IsNullOrEmpty(id)) _toolNamesById[id!] = name;
                            OnEvent?.Invoke(new JObject { ["event"] = "log", ["message"] = $"Calling tool: {name}..." });
                        }
                    }
                    break;
                }

                case "assistant":
                {
                    var msg = obj["message"] as JObject;
                    var model = msg?.Value<string>("model");
                    if (!string.IsNullOrWhiteSpace(model)) _activeModel = model!;
                    if (msg?["content"] is JArray content)
                    {
                        foreach (var block in content.OfType<JObject>())
                        {
                            var bType = block.Value<string>("type") ?? string.Empty;
                            if (bType == "text")
                            {
                                var txt = block.Value<string>("text");
                                if (!string.IsNullOrEmpty(txt) && !_streamedTextInTurn)
                                {
                                    lock (_sync)
                                    {
                                        CancelAutoContinueLocked();
                                        _pendingCompletedTasks.Clear();
                                    }
                                    if (!_isTurnActive)
                                    {
                                        _isTurnActive = true;
                                        OnEvent?.Invoke(new JObject { ["event"] = "start", ["engine"] = "claude" });
                                    }
                                    OnEvent?.Invoke(new JObject { ["event"] = "chunk", ["text"] = txt });
                                }
                            }
                            else if (bType == "tool_use")
                            {
                                var name = block.Value<string>("name") ?? "tool";
                                var id = block.Value<string>("id");
                                if (!string.IsNullOrEmpty(id)) _toolNamesById[id!] = name;
                                var inputStr = block["input"]?.ToString(Formatting.None) ?? string.Empty;
                                if (inputStr.Length > 180) inputStr = inputStr.Substring(0, 180) + "...";
                                OnEvent?.Invoke(new JObject
                                {
                                    ["event"] = "log",
                                    ["message"] = string.IsNullOrEmpty(inputStr) ? $"Tool: {name}" : $"Tool: {name} {inputStr}"
                                });
                            }
                        }
                    }
                    break;
                }

                case "user":
                {
                    var rawUserContent = obj["message"]?["content"];
                    if (rawUserContent?.Type == JTokenType.String)
                    {
                        TryEmitTaskNotificationXml(rawUserContent.Value<string>() ?? string.Empty);
                    }
                    if (rawUserContent is JArray content)
                    {
                        foreach (var block in content.OfType<JObject>())
                        {
                            var bType = block.Value<string>("type");
                            if (bType == "text")
                            {
                                TryEmitTaskNotificationXml(block.Value<string>("text") ?? string.Empty);
                                continue;
                            }
                            if (bType != "tool_result") continue;
                            var id = block.Value<string>("tool_use_id") ?? string.Empty;
                            var name = _toolNamesById.TryGetValue(id, out var found) ? found : "tool";
                            var isErr = block.Value<bool?>("is_error") == true;
                            var rawContent = block["content"];
                            string output;
                            if (rawContent == null) output = string.Empty;
                            else if (rawContent.Type == JTokenType.String) output = rawContent.Value<string>() ?? string.Empty;
                            else if (rawContent is JArray arr)
                            {
                                output = string.Join("\n", arr.Select(c => c.Type == JTokenType.String ? c.ToString() : (c["text"]?.ToString() ?? c.ToString(Formatting.None))));
                            }
                            else output = rawContent.ToString(Formatting.None);

                            OnEvent?.Invoke(new JObject
                            {
                                ["event"] = "tool_result",
                                ["tool"] = name,
                                ["toolName"] = name,
                                ["success"] = !isErr,
                                ["isError"] = isErr,
                                ["output"] = output
                            });
                        }
                    }
                    break;
                }

                case "control_request":
                {
                    var reqId = obj.Value<string>("request_id") ?? $"cc_{DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()}";
                    var req = obj["request"] as JObject;
                    if (req?.Value<string>("subtype") == "can_use_tool")
                    {
                        var toolName = req.Value<string>("tool_name") ?? req.Value<string>("toolName") ?? "tool";
                        var input = req["input"] ?? new JObject();
                        var suggestions = req["permission_suggestions"] as JArray;
                        lock (_sync)
                        {
                            _pendingControls[reqId] = (toolName, input, suggestions);
                        }
                        OnEvent?.Invoke(new JObject
                        {
                            ["event"] = "permission_request",
                            ["id"] = reqId,
                            ["requestId"] = reqId,
                            ["tool"] = toolName,
                            ["toolName"] = toolName,
                            ["parameters"] = input,
                            ["risk"] = InferRisk(toolName)
                        });
                    }
                    break;
                }

                case "result":
                {
                    var usage = obj["usage"] as JObject;
                    var inTok = (usage?.Value<long?>("input_tokens") ?? 0) + (usage?.Value<long?>("cache_read_input_tokens") ?? 0);
                    var outTok = usage?.Value<long?>("output_tokens") ?? 0;
                    var cost = obj.Value<double?>("total_cost_usd");
                    if (inTok > 0 || outTok > 0 || cost.HasValue)
                    {
                        var usageEvt = new JObject
                        {
                            ["event"] = "usage",
                            ["promptTokens"] = inTok,
                            ["completionTokens"] = outTok,
                            ["totalTokens"] = inTok + outTok,
                            ["rateDescription"] = "Claude Code CLI"
                        };
                        if (cost.HasValue) usageEvt["estimatedCostUsd"] = cost.Value;
                        OnEvent?.Invoke(usageEvt);
                    }

                    var resText = obj.Value<string>("result");
                    if (obj.Value<bool?>("is_error") == true && !string.IsNullOrWhiteSpace(resText))
                    {
                        OnEvent?.Invoke(new JObject { ["event"] = "error", ["engine"] = "claude", ["message"] = resText });
                    }
                    else if (!_streamedTextInTurn && !string.IsNullOrWhiteSpace(resText))
                    {
                        if (!_isTurnActive)
                        {
                            OnEvent?.Invoke(new JObject { ["event"] = "start", ["engine"] = "claude" });
                        }
                        OnEvent?.Invoke(new JObject { ["event"] = "chunk", ["text"] = resText });
                    }

                    _isTurnActive = false;
                    _streamedTextInTurn = false;
                    lock (_sync)
                    {
                        if (_pendingCompletedTasks.Count > 0 && _activeBackgroundTasks.Count == 0)
                        {
                            ScheduleIdleAutoContinueLocked();
                        }
                    }
                    OnEvent?.Invoke(new JObject { ["event"] = "done", ["engine"] = "claude" });
                    break;
                }

                case "rate_limit_event":
                {
                    var info = (obj["rate_limit_info"] ?? obj["rateLimitInfo"]) as JObject;
                    var uw = (info?["unifiedWindows"] ?? info?["unified_windows"]) as JObject;
                    var fiveRaw = (uw?["five_hour"] ?? uw?["fiveHour"]) as JObject;
                    var sevenRaw = (uw?["seven_day"] ?? uw?["sevenDay"]) as JObject;
                    var rl = new JObject
                    {
                        ["status"] = info?.Value<string>("status") ?? "allowed",
                        ["updatedAt"] = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
                    };
                    var hasAny = false;
                    if (fiveRaw?["utilization"] != null)
                    {
                        var fh = new JObject { ["utilization"] = fiveRaw.Value<double>("utilization") };
                        var r = fiveRaw.Value<long?>("resetsAt") ?? info?.Value<long?>("resetsAt");
                        if (r.HasValue) fh["resetsAt"] = r.Value;
                        rl["fiveHour"] = fh;
                        hasAny = true;
                    }
                    if (sevenRaw?["utilization"] != null)
                    {
                        var sd = new JObject { ["utilization"] = sevenRaw.Value<double>("utilization") };
                        var r = sevenRaw.Value<long?>("resetsAt");
                        if (r.HasValue) sd["resetsAt"] = r.Value;
                        rl["sevenDay"] = sd;
                        hasAny = true;
                    }
                    if (hasAny)
                    {
                        _rateLimit = rl;
                        OnEvent?.Invoke(new JObject
                        {
                            ["event"] = "claude_rate_limit",
                            ["engine"] = "claude",
                            ["rateLimit"] = (JObject)rl.DeepClone()
                        });
                    }
                    break;
                }
            }
        }

        private static string EncodeProjectSlug(string workspaceDir)
        {
            var sb = new StringBuilder(workspaceDir.Length);
            foreach (var ch in workspaceDir ?? string.Empty)
            {
                sb.Append(char.IsLetterOrDigit(ch) ? ch : '-');
            }
            return sb.ToString();
        }

        private string? ResolveClaudeProjectSessionDir()
        {
            var root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", "projects");
            if (!Directory.Exists(root)) return null;
            var expected = EncodeProjectSlug(_workspaceDir);
            try
            {
                foreach (var dir in Directory.GetDirectories(root))
                {
                    if (string.Equals(Path.GetFileName(dir), expected, StringComparison.OrdinalIgnoreCase))
                    {
                        return dir;
                    }
                }
            }
            catch { }
            return null;
        }

        private static (string Title, JArray Messages) ParseSessionMessages(string jsonlText)
        {
            var messages = new JArray();
            var title = string.Empty;
            using (var sr = new StringReader(jsonlText ?? string.Empty))
            {
                string? line;
                while ((line = sr.ReadLine()) != null)
                {
                    var trimmed = line.Trim();
                    if (trimmed.Length == 0 || trimmed[0] != '{') continue;
                    JObject obj;
                    try { obj = JObject.Parse(trimmed); } catch { continue; }
                    if (obj.Value<bool?>("isSidechain") == true) continue;
                    var type = obj.Value<string>("type") ?? string.Empty;
                    if (type != "user" && type != "assistant") continue;
                    var rawContent = obj["message"]?["content"];
                    string text = string.Empty;
                    if (rawContent?.Type == JTokenType.String)
                    {
                        text = (rawContent.Value<string>() ?? string.Empty).Trim();
                    }
                    else if (rawContent is JArray arr)
                    {
                        var parts = arr
                            .OfType<JObject>()
                            .Where(b => b.Value<string>("type") == "text")
                            .Select(b => (b.Value<string>("text") ?? string.Empty).Trim())
                            .Where(s => !string.IsNullOrEmpty(s))
                            .ToList();
                        text = string.Join("\n", parts).Trim();
                    }
                    if (string.IsNullOrEmpty(text)) continue;
                    if (type == "user" && string.IsNullOrEmpty(title))
                    {
                        var firstLine = text.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? text;
                        title = firstLine.Length > 90 ? firstLine.Substring(0, 90) : firstLine;
                    }
                    messages.Add(new JObject
                    {
                        ["role"] = type == "user" ? "user" : "assistant",
                        ["content"] = text,
                        ["timestamp"] = obj.Value<string>("timestamp") ?? string.Empty
                    });
                }
            }
            return (title, messages);
        }

        public void ListSessions()
        {
            var sessions = new JArray();
            var dir = ResolveClaudeProjectSessionDir();
            if (!string.IsNullOrEmpty(dir))
            {
                try
                {
                    var files = new DirectoryInfo(dir!)
                        .GetFiles("*.jsonl")
                        .OrderByDescending(f => f.LastWriteTimeUtc)
                        .Take(30);
                    foreach (var fi in files)
                    {
                        try
                        {
                            var parsed = ParseSessionMessages(File.ReadAllText(fi.FullName));
                            if (parsed.Messages.Count == 0) continue;
                            var id = Path.GetFileNameWithoutExtension(fi.Name);
                            sessions.Add(new JObject
                            {
                                ["id"] = id,
                                ["path"] = fi.FullName,
                                ["title"] = string.IsNullOrEmpty(parsed.Title) ? $"Claude Session {id.Substring(0, Math.Min(8, id.Length))}" : parsed.Title,
                                ["updatedAt"] = fi.LastWriteTimeUtc.ToString("o"),
                                ["messageCount"] = parsed.Messages.Count,
                                ["sizeBytes"] = fi.Length,
                                ["engine"] = "claude"
                            });
                        }
                        catch { }
                    }
                }
                catch { }
            }
            OnEvent?.Invoke(new JObject
            {
                ["event"] = "sessions_list",
                ["engine"] = "claude",
                ["sessions"] = sessions,
                ["activeSessionId"] = _sessionId ?? string.Empty
            });
        }

        public void LoadSession(string filePath)
        {
            if (string.IsNullOrWhiteSpace(filePath) || !File.Exists(filePath)) return;
            try
            {
                var parsed = ParseSessionMessages(File.ReadAllText(filePath));
                var sessionId = Path.GetFileNameWithoutExtension(filePath);
                _sessionId = sessionId;
                var tail = new JArray(parsed.Messages.Skip(Math.Max(0, parsed.Messages.Count - 100)));
                OnEvent?.Invoke(new JObject
                {
                    ["event"] = "session_loaded",
                    ["engine"] = "claude",
                    ["sessionId"] = sessionId,
                    ["messages"] = tail,
                    ["isTurnActive"] = false
                });
                Start(_workspaceDir, _mode);
            }
            catch (Exception ex)
            {
                OnEvent?.Invoke(new JObject
                {
                    ["event"] = "error",
                    ["engine"] = "claude",
                    ["message"] = $"Failed to resume Claude session: {ex.Message}"
                });
            }
        }

        public void DeleteSession(string filePath)
        {
            try
            {
                var root = Path.GetFullPath(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", "projects"));
                var full = Path.GetFullPath(filePath ?? string.Empty);
                if (full.StartsWith(root, StringComparison.OrdinalIgnoreCase) && File.Exists(full))
                {
                    File.Delete(full);
                }
            }
            catch { }
            ListSessions();
        }

        private static JArray NormalizeModels(JArray raw)
        {
            var result = new JArray();
            for (int i = 0; i < raw.Count; i++)
            {
                if (!(raw[i] is JObject m)) continue;
                var value = (m.Value<string>("value") ?? m.Value<string>("id") ?? m.Value<string>("model") ?? m.Value<string>("name") ?? string.Empty).Trim();
                if (string.IsNullOrEmpty(value)) continue;
                var display = (m.Value<string>("displayName") ?? m.Value<string>("display_name") ?? m.Value<string>("label") ?? value).Trim();
                var resolvedModel = (m.Value<string>("resolvedModel") ?? m.Value<string>("resolved_model") ?? string.Empty).Trim();
                var description = (m.Value<string>("description") ?? string.Empty).Trim();
                var rawLevels = (m["supportedEffortLevels"] ?? m["supported_effort_levels"]) as JArray;
                var supportsEffort = m.Value<bool?>("supportsEffort") ?? m.Value<bool?>("supports_effort") ??
                                     (rawLevels != null ? rawLevels.Count > 0 : !value.ToLowerInvariant().Contains("haiku"));

                var item = new JObject
                {
                    ["name"] = value,
                    ["model"] = !string.IsNullOrEmpty(resolvedModel) ? resolvedModel : display,
                    ["displayName"] = display,
                    ["provider"] = "claude",
                    ["isDefault"] = i == 0 || string.Equals(value, "default", StringComparison.OrdinalIgnoreCase),
                    ["supportsEffort"] = supportsEffort,
                    ["supportedEffortLevels"] = supportsEffort
                        ? (rawLevels != null && rawLevels.Count > 0 ? (JArray)rawLevels.DeepClone() : new JArray("low", "medium", "high", "max"))
                        : new JArray()
                };
                if (!string.IsNullOrEmpty(resolvedModel)) item["resolvedModel"] = resolvedModel;
                if (!string.IsNullOrEmpty(description)) item["description"] = description;
                result.Add(item);
            }
            return result.Count > 0 ? result : BuildFallbackModels();
        }

        private static string InferRisk(string toolName)
        {
            var lower = (toolName ?? string.Empty).ToLowerInvariant();
            if (lower.Contains("bash") || lower.Contains("shell") || lower.Contains("exec")) return "execute";
            if (lower.Contains("delete") || lower.Contains("remove")) return "delete";
            if (lower.Contains("write") || lower.Contains("edit") || lower.Contains("notebook")) return "write";
            if (lower.Contains("web") || lower.Contains("fetch")) return "network";
            return "read";
        }

        private void WriteStdinLocked(JObject payload)
        {
            if (_process == null || _process.HasExited) return;
            try
            {
                _process.StandardInput.WriteLine(payload.ToString(Formatting.None));
                _process.StandardInput.Flush();
            }
            catch (Exception ex)
            {
                OnLog?.Invoke($"[ClaudeCode] stdin write failed: {ex.Message}");
            }
        }

        private bool IsCurrentProcess(Process proc)
        {
            lock (_sync)
            {
                return ReferenceEquals(_process, proc);
            }
        }

        private JArray SnapshotBackgroundTasksLocked()
        {
            var arr = new JArray();
            foreach (var kv in _activeBackgroundTasks)
            {
                arr.Add((JObject)kv.Value.DeepClone());
            }
            return arr;
        }

        private void CancelAutoContinueLocked()
        {
            if (_autoContinueCts != null)
            {
                try { _autoContinueCts.Cancel(); } catch { }
                try { _autoContinueCts.Dispose(); } catch { }
                _autoContinueCts = null;
            }
        }

        private void ScheduleIdleAutoContinueLocked()
        {
            CancelAutoContinueLocked();
            if (!Settings.AutoContinueBackgroundTasks) return;
            if (_process == null || _process.HasExited || _isTurnActive || _activeBackgroundTasks.Count > 0 || _pendingCompletedTasks.Count == 0)
            {
                return;
            }

            var cts = new CancellationTokenSource();
            _autoContinueCts = cts;
            var ct = cts.Token;

            _ = Task.Run(async () =>
            {
                try
                {
                    await Task.Delay(2500, ct);
                }
                catch (OperationCanceledException)
                {
                    return;
                }

                string? followUpPrompt = null;
                lock (_sync)
                {
                    if (ct.IsCancellationRequested || _disposed) return;
                    if (_process == null || _process.HasExited || _isTurnActive || _activeBackgroundTasks.Count > 0 || _pendingCompletedTasks.Count == 0)
                    {
                        return;
                    }
                    var lines = _pendingCompletedTasks.Select(t =>
                    {
                        var desc = (!string.IsNullOrEmpty(t.Description) && !string.Equals(t.Description, t.Summary, StringComparison.Ordinal))
                            ? $"{t.Description}: {t.Summary}"
                            : (!string.IsNullOrEmpty(t.Summary) ? t.Summary : (!string.IsNullOrEmpty(t.Description) ? t.Description : t.TaskId));
                        return $"- Task {t.TaskId} ({t.Status}): {desc}";
                    }).ToList();
                    _pendingCompletedTasks.Clear();
                    followUpPrompt = $"[Background task notification]\n{string.Join("\n", lines)}\n\nAll background tasks have finished. Please review their outputs and continue.";
                }

                if (!string.IsNullOrEmpty(followUpPrompt))
                {
                    OnLog?.Invoke("[ClaudeCode] Auto-continuing idle session after background task(s) finished.");
                    OnEvent?.Invoke(new JObject
                    {
                        ["event"] = "log",
                        ["engine"] = "claude",
                        ["message"] = "Background task finished — resuming Claude automatically..."
                    });
                    SendPrompt(followUpPrompt!, null, null, null);
                }
            });
        }

        private void EmitBackgroundTaskDone(string taskId, string status, string description, string summary, string outputFile, string taskType)
        {
            JObject? evToEmit = null;
            lock (_sync)
            {
                if (_notifiedTaskIds.Contains(taskId)) return;
                _notifiedTaskIds.Add(taskId);
                _activeBackgroundTasks.TryGetValue(taskId, out var existing);
                _activeBackgroundTasks.Remove(taskId);

                var finalDesc = !string.IsNullOrEmpty(description)
                    ? description
                    : (existing?.Value<string>("description") ?? (!string.IsNullOrEmpty(summary) ? summary : "Background task"));
                var finalSummary = !string.IsNullOrEmpty(summary) ? summary : finalDesc;
                var finalType = !string.IsNullOrEmpty(taskType) ? taskType : (existing?.Value<string>("taskType") ?? string.Empty);

                _pendingCompletedTasks.Add((taskId, status, finalDesc, finalSummary));
                var activeTasks = SnapshotBackgroundTasksLocked();
                var ev = new JObject
                {
                    ["event"] = "background_task_done",
                    ["engine"] = "claude",
                    ["taskId"] = taskId,
                    ["description"] = finalDesc,
                    ["status"] = status,
                    ["summary"] = finalSummary,
                    ["remainingCount"] = _activeBackgroundTasks.Count,
                    ["activeTasks"] = activeTasks
                };
                if (!string.IsNullOrEmpty(finalType)) ev["taskType"] = finalType;
                if (!string.IsNullOrEmpty(outputFile)) ev["outputFile"] = outputFile;
                evToEmit = ev;

                if (!_isTurnActive && _activeBackgroundTasks.Count == 0)
                {
                    ScheduleIdleAutoContinueLocked();
                }
            }
            if (evToEmit != null) OnEvent?.Invoke(evToEmit);
        }

        private void TryEmitTaskNotificationXml(string text)
        {
            if (string.IsNullOrEmpty(text) || !text.Contains("<task-notification>")) return;
            var blockMatch = Regex.Match(text, @"<task-notification>([\s\S]*?)</task-notification>", RegexOptions.IgnoreCase);
            if (!blockMatch.Success) return;
            var inner = blockMatch.Groups[1].Value;
            string Extract(string tag)
            {
                var m = Regex.Match(inner, $@"<{tag}>([\s\S]*?)</{tag}>", RegexOptions.IgnoreCase);
                return m.Success ? m.Groups[1].Value.Trim() : string.Empty;
            }
            var taskId = Extract("task-id");
            if (string.IsNullOrEmpty(taskId)) taskId = Extract("task_id");
            if (string.IsNullOrEmpty(taskId)) return;

            var rawStatus = Extract("status").ToLowerInvariant();
            var status = (rawStatus == "failed" || rawStatus == "error")
                ? "failed"
                : (rawStatus == "stopped" || rawStatus == "cancelled" || rawStatus == "killed")
                    ? "stopped"
                    : "completed";
            var summary = Extract("summary");
            if (string.IsNullOrEmpty(summary)) summary = Extract("result");
            var outputFile = Extract("output-file");
            if (string.IsNullOrEmpty(outputFile)) outputFile = Extract("output_file");
            EmitBackgroundTaskDone(taskId, status, string.Empty, summary, outputFile, string.Empty);
        }

        private void StopInternal()
        {
            CancelAutoContinueLocked();
            _pendingCompletedTasks.Clear();
            _activeBackgroundTasks.Clear();
            if (_process != null)
            {
                try
                {
                    if (!_process.HasExited)
                    {
                        try { _process.StandardInput.Close(); } catch { }
                        if (!_process.WaitForExit(1000)) _process.Kill();
                    }
                }
                catch { }
                finally
                {
                    _process.Dispose();
                    _process = null;
                }
            }
        }

        public void Dispose()
        {
            lock (_sync)
            {
                if (_disposed) return;
                _disposed = true;
                StopInternal();
                CleanupTempMcpConfig();
            }
        }
    }
}
