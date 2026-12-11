using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading.Tasks;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace TealKit.VisualStudio.Services
{
    /// <summary>
    /// Spawns and manages the bundled tealkit.exe JSON-RPC process over stdio.
    /// </summary>
    public sealed class AgentProcessManager : IDisposable
    {
        private readonly object _sync = new object();
        private readonly Queue<string> _recentStderr = new Queue<string>();
        private Process? _process;
        private string _workspaceDir = string.Empty;
        private bool _disposed;

        public JObject? LastReadyEvent { get; private set; }

        public event Action<JObject>? OnEvent;
        public event Action<string>? OnStatusChanged;
        public event Action<string>? OnLog;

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

        public string WorkspaceDir => _workspaceDir;

        public string ResolveExecutablePath()
        {
            var extDir = Path.GetDirectoryName(typeof(AgentProcessManager).Assembly.Location)
                ?? AppDomain.CurrentDomain.BaseDirectory;
            var bundled = Path.Combine(extDir, "Resources", "bin", "tealkit.exe");
            if (File.Exists(bundled))
            {
                return bundled;
            }
            var userBin = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
                ".tealkitcoder",
                "bin",
                "tealkit.exe");
            if (File.Exists(userBin))
            {
                return userBin;
            }
            return "tealkit.exe";
        }

        public void Start(string workspaceDir)
        {
            lock (_sync)
            {
                if (_disposed) return;
                StopInternal();
                _recentStderr.Clear();

                _workspaceDir = string.IsNullOrWhiteSpace(workspaceDir)
                    ? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)
                    : workspaceDir;

                var exePath = ResolveExecutablePath();
                var extDir = Path.GetDirectoryName(typeof(AgentProcessManager).Assembly.Location)
                    ?? AppDomain.CurrentDomain.BaseDirectory;
                var binDir = Path.Combine(extDir, "Resources", "bin");
                var libDir = Path.Combine(extDir, "Resources", "lib");

                var psi = new ProcessStartInfo
                {
                    FileName = exePath,
                    Arguments = $"rpc --workspace \"{_workspaceDir}\" --mode code --auto-save-session --continue",
                    WorkingDirectory = Directory.Exists(_workspaceDir) ? _workspaceDir : Environment.CurrentDirectory,
                    UseShellExecute = false,
                    RedirectStandardInput = true,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true,
                    CreateNoWindow = true,
                    StandardOutputEncoding = Encoding.UTF8,
                    StandardErrorEncoding = Encoding.UTF8
                };

                // Ensure bundled native DLLs (sqlite3.dll, etc.) are discoverable on PATH
                var pathAdditions = new StringBuilder();
                if (Directory.Exists(libDir)) pathAdditions.Append(libDir).Append(';');
                if (Directory.Exists(binDir)) pathAdditions.Append(binDir).Append(';');
                if (pathAdditions.Length > 0)
                {
                    var existingPath = psi.EnvironmentVariables["PATH"] ?? string.Empty;
                    psi.EnvironmentVariables["PATH"] = pathAdditions + existingPath;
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
                            stderrSummary = string.Join("\n", _recentStderr);
                        }
                        OnStatusChanged?.Invoke("disconnected");
                        OnLog?.Invoke($"[TealKit] Process exited with code {exitCode}");
                        if (exitCode != 0 && !string.IsNullOrWhiteSpace(stderrSummary))
                        {
                            OnEvent?.Invoke(new JObject
                            {
                                ["event"] = "error",
                                ["message"] = $"tealkit.exe exited with code {exitCode}:\n{stderrSummary}"
                            });
                        }
                        OnEvent?.Invoke(new JObject
                        {
                            ["event"] = "process_closed",
                            ["code"] = exitCode
                        });
                    };

                    proc.Start();
                    _process = proc;
                    OnStatusChanged?.Invoke("starting");
                    OnLog?.Invoke($"[TealKit] Started {exePath} (PID {proc.Id}) in {_workspaceDir}");

                    _ = Task.Run(() => ReadStdoutLoopAsync(proc));
                    _ = Task.Run(() => ReadStderrLoopAsync(proc));
                }
                catch (Exception ex)
                {
                    OnStatusChanged?.Invoke("error");
                    OnLog?.Invoke($"[TealKit] Failed to start tealkit.exe: {ex.Message}");
                    OnEvent?.Invoke(new JObject
                    {
                        ["event"] = "error",
                        ["code"] = "ENOENT",
                        ["message"] = $"Failed to start tealkit.exe ({exePath}): {ex.Message}"
                    });
                }
            }
        }

        public void Restart(string? newWorkspaceDir = null)
        {
            var targetDir = !string.IsNullOrWhiteSpace(newWorkspaceDir) ? newWorkspaceDir! : _workspaceDir;
            Start(targetDir);
        }

        public void SendCommand(object payload)
        {
            lock (_sync)
            {
                if (_process == null || _process.HasExited)
                {
                    OnLog?.Invoke("[TealKit] Cannot send command: process is not running.");
                    return;
                }

                try
                {
                    var json = JsonConvert.SerializeObject(payload, Formatting.None);
                    _process.StandardInput.WriteLine(json);
                    _process.StandardInput.Flush();
                }
                catch (Exception ex)
                {
                    OnLog?.Invoke($"[TealKit] Failed writing stdin: {ex.Message}");
                }
            }
        }

        private bool IsCurrentProcess(Process proc)
        {
            lock (_sync)
            {
                return ReferenceEquals(_process, proc);
            }
        }

        private async Task ReadStdoutLoopAsync(Process proc)
        {
            try
            {
                while (true)
                {
                    var line = await proc.StandardOutput.ReadLineAsync().ConfigureAwait(false);
                    if (line == null || !IsCurrentProcess(proc)) break;
                    var trimmed = line.Trim();
                    if (trimmed.Length == 0) continue;

                    if (trimmed.StartsWith("{"))
                    {
                        try
                        {
                            var obj = JObject.Parse(trimmed);
                            if (!IsCurrentProcess(proc)) break;
                            if (string.Equals(obj.Value<string>("event"), "ready", StringComparison.OrdinalIgnoreCase))
                            {
                                LastReadyEvent = (JObject)obj.DeepClone();
                            }
                            OnEvent?.Invoke(obj);
                            continue;
                        }
                        catch
                        {
                            // Fall through to log
                        }
                    }

                    if (!IsCurrentProcess(proc)) break;
                    OnLog?.Invoke(trimmed);
                }
            }
            catch (Exception ex)
            {
                if (IsCurrentProcess(proc))
                {
                    OnLog?.Invoke($"[TealKit] stdout loop ended: {ex.Message}");
                }
            }
        }

        private async Task ReadStderrLoopAsync(Process proc)
        {
            try
            {
                while (true)
                {
                    var line = await proc.StandardError.ReadLineAsync().ConfigureAwait(false);
                    if (line == null || !IsCurrentProcess(proc)) break;
                    if (!string.IsNullOrWhiteSpace(line))
                    {
                        lock (_sync)
                        {
                            if (_recentStderr.Count >= 12) _recentStderr.Dequeue();
                            _recentStderr.Enqueue(line);
                        }
                        OnLog?.Invoke($"[stderr] {line}");
                    }
                }
            }
            catch
            {
                // Ignore stream close
            }
        }

        private void StopInternal()
        {
            var oldProc = _process;
            _process = null;
            LastReadyEvent = null;
            if (oldProc == null) return;
            try
            {
                if (!oldProc.HasExited)
                {
                    oldProc.Kill();
                }
            }
            catch
            {
                // Ignore kill race
            }
            finally
            {
                try { oldProc.Dispose(); } catch { }
            }
        }

        public void Dispose()
        {
            lock (_sync)
            {
                if (_disposed) return;
                _disposed = true;
                StopInternal();
            }
        }
    }
}
