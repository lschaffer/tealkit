using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace TealKit.VisualStudio.Services
{
    /// <summary>
    /// Phase 2 Native Visual Studio IDE Bridge for Claude Code CLI:
    /// Hosts a localhost-only (127.0.0.1) RFC 6455 WebSocket + MCP JSON-RPC 2.0 server,
    /// writes ~/.claude/ide/{port}.lock, validates x-claude-code-ide-authorization, and
    /// bridges openDiff (IVsDifferenceService), openFile, getCurrentSelection, and getOpenEditors.
    /// </summary>
    public sealed class ClaudeIdeBridge : IDisposable
    {
        private const string WsGuid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

        private sealed class PendingDiff
        {
            public string DiffId { get; set; } = string.Empty;
            public string TabName { get; set; } = string.Empty;
            public string OldFilePath { get; set; } = string.Empty;
            public string NewFilePath { get; set; } = string.Empty;
            public string ProposedContent { get; set; } = string.Empty;
            public TaskCompletionSource<(bool Accepted, string Content)> Tcs { get; } =
                new TaskCompletionSource<(bool, string)>(TaskCreationOptions.RunContinuationsAsynchronously);
        }

        private readonly VsIdeBridge _ide;
        private readonly object _sync = new object();
        private readonly ConcurrentDictionary<string, PendingDiff> _pendingDiffs = new ConcurrentDictionary<string, PendingDiff>();
        private readonly ConcurrentDictionary<Guid, TcpClient> _clients = new ConcurrentDictionary<Guid, TcpClient>();

        private TcpListener? _listener;
        private CancellationTokenSource? _cts;
        private int? _port;
        private string _authToken = string.Empty;
        private string? _lockFilePath;
        private string _workspaceDir = string.Empty;
        private JObject? _latestSelection;
        private bool _disposed;

        public event Action<JObject>? OnEvent;
        public event Action<string>? OnLog;

        public int? ActivePort => _port;
        public bool IsRunning => _listener != null && _port.HasValue;

        public ClaudeIdeBridge(VsIdeBridge ide)
        {
            _ide = ide;
        }

        public int? Start(string workspaceDir)
        {
            lock (_sync)
            {
                if (_disposed) return null;
                if (!string.IsNullOrWhiteSpace(workspaceDir)) _workspaceDir = workspaceDir;

                if (_listener != null && _port.HasValue)
                {
                    WriteLockFile();
                    return _port;
                }

                CleanStaleLockFiles();
                _authToken = Guid.NewGuid().ToString("D");

                try
                {
                    var listener = new TcpListener(IPAddress.Loopback, 0);
                    listener.Start();
                    var ep = (IPEndPoint)listener.LocalEndpoint;
                    _listener = listener;
                    _port = ep.Port;
                    _cts = new CancellationTokenSource();
                    WriteLockFile();
                    OnLog?.Invoke($"[ClaudeIdeBridge] Listening on ws://127.0.0.1:{_port} (lockfile: {_lockFilePath})");
                    var ct = _cts.Token;
                    _ = Task.Run(() => AcceptLoopAsync(listener, ct), ct);
                    return _port;
                }
                catch (Exception ex)
                {
                    OnLog?.Invoke($"[ClaudeIdeBridge] Failed to start: {ex.Message}");
                    StopLocked();
                    return null;
                }
            }
        }

        public void ResolveDiffDecision(string diffId, bool accepted, string? editedContent = null)
        {
            if (_pendingDiffs.TryRemove(diffId, out var pending))
            {
                pending.Tcs.TrySetResult((accepted, editedContent ?? pending.ProposedContent));
            }
        }

        public void Stop()
        {
            lock (_sync)
            {
                StopLocked();
            }
        }

        private void StopLocked()
        {
            try { _cts?.Cancel(); } catch { }
            _cts?.Dispose();
            _cts = null;

            foreach (var kv in _pendingDiffs.ToArray())
            {
                if (_pendingDiffs.TryRemove(kv.Key, out var pending))
                {
                    pending.Tcs.TrySetResult((false, string.Empty));
                }
            }

            foreach (var kv in _clients.ToArray())
            {
                if (_clients.TryRemove(kv.Key, out var client))
                {
                    try { client.Close(); } catch { }
                }
            }

            if (_listener != null)
            {
                try { _listener.Stop(); } catch { }
                _listener = null;
            }
            _port = null;
            RemoveLockFile();
        }

        private async Task AcceptLoopAsync(TcpListener listener, CancellationToken ct)
        {
            while (!ct.IsCancellationRequested)
            {
                TcpClient? client = null;
                try
                {
                    client = await listener.AcceptTcpClientAsync();
                    var clientId = Guid.NewGuid();
                    _clients[clientId] = client;
                    _ = Task.Run(() => HandleClientAsync(clientId, client, ct), ct);
                }
                catch
                {
                    if (ct.IsCancellationRequested) break;
                    try { client?.Close(); } catch { }
                }
            }
        }

        private async Task HandleClientAsync(Guid clientId, TcpClient client, CancellationToken ct)
        {
            try
            {
                using (client)
                using (var stream = client.GetStream())
                {
                    var headers = await ReadHttpUpgradeHeadersAsync(stream, ct);
                    if (headers == null) return;

                    headers.TryGetValue("x-claude-code-ide-authorization", out var auth);
                    headers.TryGetValue("sec-websocket-key", out var wsKey);

                    if (!IsTokenValid(auth))
                    {
                        var unauth = Encoding.ASCII.GetBytes("HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n");
                        await stream.WriteAsync(unauth, 0, unauth.Length, ct);
                        return;
                    }

                    if (string.IsNullOrWhiteSpace(wsKey))
                    {
                        var bad = Encoding.ASCII.GetBytes("HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n");
                        await stream.WriteAsync(bad, 0, bad.Length, ct);
                        return;
                    }

                    var acceptKey = ComputeWsAcceptKey(wsKey!);
                    var sb = new StringBuilder();
                    sb.Append("HTTP/1.1 101 Switching Protocols\r\n");
                    sb.Append("Upgrade: websocket\r\n");
                    sb.Append("Connection: Upgrade\r\n");
                    sb.Append($"Sec-WebSocket-Accept: {acceptKey}\r\n");
                    if (headers.TryGetValue("sec-websocket-protocol", out var proto) && !string.IsNullOrWhiteSpace(proto))
                    {
                        var firstProto = proto.Split(',')[0].Trim();
                        if (!string.IsNullOrEmpty(firstProto))
                        {
                            sb.Append($"Sec-WebSocket-Protocol: {firstProto}\r\n");
                        }
                    }
                    sb.Append("\r\n");
                    var respBytes = Encoding.ASCII.GetBytes(sb.ToString());
                    await stream.WriteAsync(respBytes, 0, respBytes.Length, ct);
                    await stream.FlushAsync(ct);

                    OnLog?.Invoke("[ClaudeIdeBridge] Claude CLI connected to Visual Studio WebSocket bridge.");

                    var writeGate = new SemaphoreSlim(1, 1);
                    var fragStream = new MemoryStream();
                    int fragOpcode = 0;

                    while (!ct.IsCancellationRequested && client.Connected)
                    {
                        var frame = await ReadWsFrameAsync(stream, ct);
                        if (frame == null) break;

                        if (frame.Value.Opcode == 0x8)
                        {
                            await SendWsFrameAsync(stream, writeGate, Array.Empty<byte>(), 0x8, ct);
                            break;
                        }
                        if (frame.Value.Opcode == 0x9)
                        {
                            await SendWsFrameAsync(stream, writeGate, frame.Value.Payload, 0xA, ct);
                            continue;
                        }
                        if (frame.Value.Opcode == 0xA)
                        {
                            continue;
                        }

                        if (frame.Value.Opcode == 0x0)
                        {
                            fragStream.Write(frame.Value.Payload, 0, frame.Value.Payload.Length);
                            if (frame.Value.Fin)
                            {
                                var payload = fragStream.ToArray();
                                fragStream.SetLength(0);
                                if (fragOpcode == 0x1)
                                {
                                    var text = Encoding.UTF8.GetString(payload);
                                    _ = HandleJsonRpcTextAsync(stream, writeGate, text, ct);
                                }
                                fragOpcode = 0;
                            }
                        }
                        else if (frame.Value.Opcode == 0x1)
                        {
                            if (frame.Value.Fin)
                            {
                                var text = Encoding.UTF8.GetString(frame.Value.Payload);
                                _ = HandleJsonRpcTextAsync(stream, writeGate, text, ct);
                            }
                            else
                            {
                                fragOpcode = 0x1;
                                fragStream.SetLength(0);
                                fragStream.Write(frame.Value.Payload, 0, frame.Value.Payload.Length);
                            }
                        }
                    }
                }
            }
            catch
            {
                // Client disconnected
            }
            finally
            {
                _clients.TryRemove(clientId, out _);
            }
        }

        private async Task HandleJsonRpcTextAsync(NetworkStream stream, SemaphoreSlim writeGate, string text, CancellationToken ct)
        {
            JObject msg;
            try
            {
                msg = JObject.Parse(text);
            }
            catch
            {
                return;
            }

            var id = msg["id"];
            var method = msg.Value<string>("method") ?? string.Empty;
            var @params = msg["params"] as JObject ?? new JObject();

            if (id == null || id.Type == JTokenType.Null)
            {
                return; // JSON-RPC notification
            }

            try
            {
                if (method == "initialize")
                {
                    await SendJsonAsync(stream, writeGate, new JObject
                    {
                        ["jsonrpc"] = "2.0",
                        ["id"] = id,
                        ["result"] = new JObject
                        {
                            ["protocolVersion"] = @params.Value<string>("protocolVersion") ?? "2024-11-05",
                            ["capabilities"] = new JObject
                            {
                                ["tools"] = new JObject { ["listChanged"] = false }
                            },
                            ["serverInfo"] = new JObject
                            {
                                ["name"] = "tealkit-coder-vs",
                                ["version"] = "1.0.0"
                            }
                        }
                    }, ct);
                    return;
                }

                if (method == "ping")
                {
                    await SendJsonAsync(stream, writeGate, new JObject
                    {
                        ["jsonrpc"] = "2.0",
                        ["id"] = id,
                        ["result"] = new JObject()
                    }, ct);
                    return;
                }

                if (method == "tools/list")
                {
                    await SendJsonAsync(stream, writeGate, new JObject
                    {
                        ["jsonrpc"] = "2.0",
                        ["id"] = id,
                        ["result"] = new JObject { ["tools"] = BuildToolsManifest() }
                    }, ct);
                    return;
                }

                if (method == "tools/call")
                {
                    var toolName = @params.Value<string>("name") ?? string.Empty;
                    var args = @params["arguments"] as JObject ?? new JObject();
                    var content = await ExecuteIdeToolAsync(toolName, args);
                    await SendJsonAsync(stream, writeGate, new JObject
                    {
                        ["jsonrpc"] = "2.0",
                        ["id"] = id,
                        ["result"] = new JObject { ["content"] = content }
                    }, ct);
                    return;
                }

                await SendJsonAsync(stream, writeGate, new JObject
                {
                    ["jsonrpc"] = "2.0",
                    ["id"] = id,
                    ["error"] = new JObject { ["code"] = -32601, ["message"] = $"Method not found: {method}" }
                }, ct);
            }
            catch (Exception ex)
            {
                await SendJsonAsync(stream, writeGate, new JObject
                {
                    ["jsonrpc"] = "2.0",
                    ["id"] = id,
                    ["error"] = new JObject { ["code"] = -32000, ["message"] = ex.Message }
                }, ct);
            }
        }

        private async Task<JArray> ExecuteIdeToolAsync(string name, JObject args)
        {
            switch (name)
            {
                case "openFile":
                {
                    var filePath = args.Value<string>("filePath") ?? string.Empty;
                    var line = args.Value<int?>("line");
                    if (string.IsNullOrWhiteSpace(filePath))
                    {
                        return TextResult(JsonConvert.SerializeObject(new { success = false, error = "Missing filePath" }));
                    }
                    await _ide.OpenFileAsync(filePath, line);
                    return TextResult(JsonConvert.SerializeObject(new { success = true, filePath }));
                }

                case "openDiff":
                {
                    var oldPath = args.Value<string>("old_file_path") ?? string.Empty;
                    var newPath = args.Value<string>("new_file_path");
                    if (string.IsNullOrWhiteSpace(newPath)) newPath = oldPath;
                    var newContents = args.Value<string>("new_file_contents") ?? string.Empty;
                    var tabName = args.Value<string>("tab_name");
                    if (string.IsNullOrWhiteSpace(tabName)) tabName = Path.GetFileName(!string.IsNullOrEmpty(oldPath) ? oldPath : (!string.IsNullOrEmpty(newPath) ? newPath! : "diff"));
                    var diffId = $"diff_{DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()}_{Guid.NewGuid():N}".Substring(0, 26);

                    var pending = new PendingDiff
                    {
                        DiffId = diffId,
                        TabName = tabName!,
                        OldFilePath = oldPath,
                        NewFilePath = newPath!,
                        ProposedContent = newContents
                    };
                    _pendingDiffs[diffId] = pending;

                    await _ide.OpenDiffAsync(!string.IsNullOrEmpty(oldPath) ? oldPath : (newPath ?? string.Empty), newContents, tabName!);

                    OnEvent?.Invoke(new JObject
                    {
                        ["event"] = "ide_diff_request",
                        ["engine"] = "claude",
                        ["diffId"] = diffId,
                        ["tabName"] = tabName,
                        ["filePath"] = !string.IsNullOrEmpty(oldPath) ? oldPath : newPath
                    });

                    var decision = await pending.Tcs.Task;
                    if (decision.Accepted)
                    {
                        var targetPath = !string.IsNullOrWhiteSpace(newPath) ? newPath! : oldPath;
                        if (!string.IsNullOrWhiteSpace(targetPath))
                        {
                            var dir = Path.GetDirectoryName(targetPath);
                            if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                            File.WriteAllText(targetPath, decision.Content ?? string.Empty, new UTF8Encoding(false));
                        }
                        return new JArray
                        {
                            new JObject { ["type"] = "text", ["text"] = "FILE_SAVED" },
                            new JObject { ["type"] = "text", ["text"] = decision.Content ?? string.Empty }
                        };
                    }

                    return new JArray
                    {
                        new JObject { ["type"] = "text", ["text"] = "DIFF_REJECTED" },
                        new JObject { ["type"] = "text", ["text"] = tabName }
                    };
                }

                case "close_tab":
                {
                    var tabName = args.Value<string>("tab_name") ?? string.Empty;
                    foreach (var kv in _pendingDiffs.ToArray())
                    {
                        if (string.IsNullOrEmpty(tabName) || string.Equals(kv.Value.TabName, tabName, StringComparison.Ordinal))
                        {
                            ResolveDiffDecision(kv.Key, false);
                            OnEvent?.Invoke(new JObject { ["event"] = "ide_diff_resolved", ["engine"] = "claude", ["diffId"] = kv.Key });
                        }
                    }
                    return TextResult("TAB_CLOSED");
                }

                case "closeAllDiffTabs":
                {
                    foreach (var kv in _pendingDiffs.ToArray())
                    {
                        ResolveDiffDecision(kv.Key, false);
                        OnEvent?.Invoke(new JObject { ["event"] = "ide_diff_resolved", ["engine"] = "claude", ["diffId"] = kv.Key });
                    }
                    return TextResult("CLOSED_ALL_DIFF_TABS");
                }

                case "getCurrentSelection":
                {
                    var sel = await _ide.GetDetailedSelectionAsync();
                    if (sel != null)
                    {
                        _latestSelection = sel;
                        sel["success"] = true;
                        return TextResult(sel.ToString(Formatting.None));
                    }
                    return TextResult(JsonConvert.SerializeObject(new { success = false, message = "No active editor" }));
                }

                case "getLatestSelection":
                {
                    var sel = await _ide.GetDetailedSelectionAsync() ?? _latestSelection;
                    if (sel != null)
                    {
                        var clone = (JObject)sel.DeepClone();
                        clone["success"] = true;
                        return TextResult(clone.ToString(Formatting.None));
                    }
                    return TextResult(JsonConvert.SerializeObject(new { success = false, message = "No selection available" }));
                }

                case "getOpenEditors":
                {
                    var tabs = await _ide.GetOpenEditorsAsync();
                    return TextResult(new JObject { ["tabs"] = tabs }.ToString(Formatting.None));
                }

                case "getWorkspaceFolders":
                {
                    var dir = !string.IsNullOrWhiteSpace(_workspaceDir) ? _workspaceDir : await _ide.GetWorkspaceDirectoryAsync();
                    var folders = new JArray();
                    if (!string.IsNullOrWhiteSpace(dir))
                    {
                        folders.Add(new JObject
                        {
                            ["name"] = Path.GetFileName(dir.TrimEnd('\\', '/')),
                            ["uri"] = new Uri(dir).AbsoluteUri,
                            ["path"] = dir
                        });
                    }
                    return TextResult(new JObject { ["success"] = true, ["folders"] = folders }.ToString(Formatting.None));
                }

                case "getDiagnostics":
                    return TextResult("[]");

                case "checkDocumentDirty":
                {
                    var fp = args.Value<string>("filePath") ?? string.Empty;
                    return TextResult(JsonConvert.SerializeObject(new { isDirty = false, filePath = fp }));
                }

                case "saveDocument":
                {
                    var fp = args.Value<string>("filePath") ?? string.Empty;
                    var saved = !string.IsNullOrWhiteSpace(fp) && await _ide.SaveDocumentAsync(fp);
                    return TextResult(JsonConvert.SerializeObject(new { success = saved, filePath = fp }));
                }

                default:
                    return TextResult(JsonConvert.SerializeObject(new { error = $"Unknown IDE tool: {name}" }));
            }
        }

        private static JArray TextResult(string text) => new JArray
        {
            new JObject { ["type"] = "text", ["text"] = text }
        };

        private static JArray BuildToolsManifest() => new JArray
        {
            ToolDef("openFile", "Open a file in Visual Studio and optionally jump to a line.", new JObject
            {
                ["filePath"] = new JObject { ["type"] = "string" },
                ["line"] = new JObject { ["type"] = "number" }
            }, new[] { "filePath" }),
            ToolDef("openDiff", "Open a native Visual Studio side-by-side diff and wait for Accept/Reject.", new JObject
            {
                ["old_file_path"] = new JObject { ["type"] = "string" },
                ["new_file_path"] = new JObject { ["type"] = "string" },
                ["new_file_contents"] = new JObject { ["type"] = "string" },
                ["tab_name"] = new JObject { ["type"] = "string" }
            }, new[] { "old_file_path", "new_file_contents" }),
            ToolDef("close_tab", "Close a pending diff tab.", new JObject
            {
                ["tab_name"] = new JObject { ["type"] = "string" }
            }, new[] { "tab_name" }),
            ToolDef("closeAllDiffTabs", "Close all pending diff tabs.", new JObject(), Array.Empty<string>()),
            ToolDef("getCurrentSelection", "Get the current selection in the active Visual Studio editor.", new JObject(), Array.Empty<string>()),
            ToolDef("getLatestSelection", "Get the latest selection in Visual Studio.", new JObject(), Array.Empty<string>()),
            ToolDef("getOpenEditors", "List currently open document tabs in Visual Studio.", new JObject(), Array.Empty<string>()),
            ToolDef("getWorkspaceFolders", "Get the current solution/workspace directory.", new JObject(), Array.Empty<string>()),
            ToolDef("getDiagnostics", "Get diagnostics from the IDE.", new JObject { ["uri"] = new JObject { ["type"] = "string" } }, Array.Empty<string>()),
            ToolDef("checkDocumentDirty", "Check whether a file has unsaved changes.", new JObject { ["filePath"] = new JObject { ["type"] = "string" } }, new[] { "filePath" }),
            ToolDef("saveDocument", "Save an open Visual Studio document.", new JObject { ["filePath"] = new JObject { ["type"] = "string" } }, new[] { "filePath" })
        };

        private static JObject ToolDef(string name, string description, JObject properties, string[] required) => new JObject
        {
            ["name"] = name,
            ["description"] = description,
            ["inputSchema"] = new JObject
            {
                ["type"] = "object",
                ["properties"] = properties,
                ["required"] = new JArray(required)
            }
        };

        private bool IsTokenValid(string? provided)
        {
            if (string.IsNullOrEmpty(provided) || string.IsNullOrEmpty(_authToken)) return false;
            var a = Encoding.UTF8.GetBytes(provided!.Trim());
            var b = Encoding.UTF8.GetBytes(_authToken);
            if (a.Length != b.Length) return false;
            int diff = 0;
            for (int i = 0; i < a.Length; i++) diff |= a[i] ^ b[i];
            return diff == 0;
        }

        private static string ComputeWsAcceptKey(string secKey)
        {
            using (var sha1 = SHA1.Create())
            {
                var hash = sha1.ComputeHash(Encoding.ASCII.GetBytes(secKey.Trim() + WsGuid));
                return Convert.ToBase64String(hash);
            }
        }

        private static async Task<Dictionary<string, string>?> ReadHttpUpgradeHeadersAsync(NetworkStream stream, CancellationToken ct)
        {
            var ms = new MemoryStream();
            var buf = new byte[1];
            while (ms.Length < 16384)
            {
                var read = await stream.ReadAsync(buf, 0, 1, ct);
                if (read <= 0) return null;
                ms.WriteByte(buf[0]);
                var len = ms.Length;
                if (len >= 4)
                {
                    var arr = ms.GetBuffer();
                    if (arr[len - 4] == '\r' && arr[len - 3] == '\n' && arr[len - 2] == '\r' && arr[len - 1] == '\n')
                    {
                        break;
                    }
                }
            }

            var headerText = Encoding.ASCII.GetString(ms.ToArray());
            var lines = headerText.Split(new[] { "\r\n" }, StringSplitOptions.RemoveEmptyEntries);
            if (lines.Length == 0) return null;
            var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int i = 1; i < lines.Length; i++)
            {
                var idx = lines[i].IndexOf(':');
                if (idx > 0)
                {
                    var key = lines[i].Substring(0, idx).Trim();
                    var val = lines[i].Substring(idx + 1).Trim();
                    headers[key] = val;
                }
            }
            return headers;
        }

        private static async Task<bool> ReadExactAsync(NetworkStream stream, byte[] buffer, int count, CancellationToken ct)
        {
            int offset = 0;
            while (offset < count)
            {
                var n = await stream.ReadAsync(buffer, offset, count - offset, ct);
                if (n <= 0) return false;
                offset += n;
            }
            return true;
        }

        private static async Task<(bool Fin, int Opcode, byte[] Payload)?> ReadWsFrameAsync(NetworkStream stream, CancellationToken ct)
        {
            var hdr = new byte[2];
            if (!await ReadExactAsync(stream, hdr, 2, ct)) return null;

            var fin = (hdr[0] & 0x80) != 0;
            var opcode = hdr[0] & 0x0F;
            var masked = (hdr[1] & 0x80) != 0;
            long len = hdr[1] & 0x7F;

            if (len == 126)
            {
                var ext = new byte[2];
                if (!await ReadExactAsync(stream, ext, 2, ct)) return null;
                len = (ext[0] << 8) | ext[1];
            }
            else if (len == 127)
            {
                var ext = new byte[8];
                if (!await ReadExactAsync(stream, ext, 8, ct)) return null;
                len = 0;
                for (int i = 0; i < 8; i++) len = (len << 8) | ext[i];
            }

            if (len < 0 || len > 64 * 1024 * 1024) return null;

            byte[]? maskKey = null;
            if (masked)
            {
                maskKey = new byte[4];
                if (!await ReadExactAsync(stream, maskKey, 4, ct)) return null;
            }

            var payload = new byte[len];
            if (len > 0 && !await ReadExactAsync(stream, payload, (int)len, ct)) return null;

            if (masked && maskKey != null)
            {
                for (int i = 0; i < payload.Length; i++)
                {
                    payload[i] = (byte)(payload[i] ^ maskKey[i & 3]);
                }
            }

            return (fin, opcode, payload);
        }

        private static async Task SendJsonAsync(NetworkStream stream, SemaphoreSlim writeGate, JObject obj, CancellationToken ct)
        {
            var data = Encoding.UTF8.GetBytes(obj.ToString(Formatting.None));
            await SendWsFrameAsync(stream, writeGate, data, 0x1, ct);
        }

        private static async Task SendWsFrameAsync(NetworkStream stream, SemaphoreSlim writeGate, byte[] payload, int opcode, CancellationToken ct)
        {
            byte[] header;
            if (payload.Length < 126)
            {
                header = new byte[2];
                header[0] = (byte)(0x80 | (opcode & 0x0F));
                header[1] = (byte)payload.Length;
            }
            else if (payload.Length < 65536)
            {
                header = new byte[4];
                header[0] = (byte)(0x80 | (opcode & 0x0F));
                header[1] = 126;
                header[2] = (byte)((payload.Length >> 8) & 0xFF);
                header[3] = (byte)(payload.Length & 0xFF);
            }
            else
            {
                header = new byte[10];
                header[0] = (byte)(0x80 | (opcode & 0x0F));
                header[1] = 127;
                long l = payload.Length;
                for (int i = 0; i < 8; i++)
                {
                    header[9 - i] = (byte)(l & 0xFF);
                    l >>= 8;
                }
            }

            await writeGate.WaitAsync(ct);
            try
            {
                await stream.WriteAsync(header, 0, header.Length, ct);
                if (payload.Length > 0)
                {
                    await stream.WriteAsync(payload, 0, payload.Length, ct);
                }
                await stream.FlushAsync(ct);
            }
            finally
            {
                writeGate.Release();
            }
        }

        private void WriteLockFile()
        {
            if (!_port.HasValue) return;
            try
            {
                var ideDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", "ide");
                Directory.CreateDirectory(ideDir);
                var lockPath = Path.Combine(ideDir, $"{_port.Value}.lock");
                var folders = new JArray();
                if (!string.IsNullOrWhiteSpace(_workspaceDir)) folders.Add(_workspaceDir);
                var payload = new JObject
                {
                    ["pid"] = Process.GetCurrentProcess().Id,
                    ["workspaceFolders"] = folders,
                    ["ideName"] = "Visual Studio",
                    ["transport"] = "ws",
                    ["runningInWindows"] = true,
                    ["authToken"] = _authToken
                };
                File.WriteAllText(lockPath, payload.ToString(Formatting.Indented), new UTF8Encoding(false));
                _lockFilePath = lockPath;
            }
            catch (Exception ex)
            {
                OnLog?.Invoke($"[ClaudeIdeBridge] Could not write lockfile: {ex.Message}");
            }
        }

        private void RemoveLockFile()
        {
            if (!string.IsNullOrEmpty(_lockFilePath))
            {
                try
                {
                    if (File.Exists(_lockFilePath)) File.Delete(_lockFilePath);
                }
                catch { }
                _lockFilePath = null;
            }
        }

        private static void CleanStaleLockFiles()
        {
            try
            {
                var ideDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", "ide");
                if (!Directory.Exists(ideDir)) return;
                var currentPid = Process.GetCurrentProcess().Id;
                foreach (var file in Directory.GetFiles(ideDir, "*.lock"))
                {
                    try
                    {
                        var obj = JObject.Parse(File.ReadAllText(file));
                        var pid = obj.Value<int?>("pid") ?? 0;
                        if (pid > 0 && pid != currentPid)
                        {
                            bool alive = false;
                            try
                            {
                                using (var p = Process.GetProcessById(pid))
                                {
                                    alive = !p.HasExited;
                                }
                            }
                            catch { alive = false; }

                            if (!alive) File.Delete(file);
                        }
                    }
                    catch { }
                }
            }
            catch { }
        }

        public void Dispose()
        {
            lock (_sync)
            {
                if (_disposed) return;
                _disposed = true;
                StopLocked();
            }
        }
    }
}
