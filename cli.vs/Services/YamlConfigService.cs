using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Newtonsoft.Json.Linq;
using YamlDotNet.Serialization;

namespace TealKit.VisualStudio.Services
{
    /// <summary>
    /// Reads and writes TealKit's shared YAML configs (~/.tealkitcoder/llm.yaml, config.yaml,
    /// extern_mcp_tools.yaml, mcp.yaml, web_search.yaml, servers.yaml, permissions.yaml) and
    /// project-scoped episodic memory archives under &lt;workspace&gt;/.tealkit/memory/.
    /// </summary>
    public sealed class YamlConfigService
    {
        private readonly IDeserializer _deserializer = new DeserializerBuilder().Build();
        private readonly ISerializer _serializer = new SerializerBuilder()
            .ConfigureDefaultValuesHandling(DefaultValuesHandling.OmitNull)
            .Build();

        public string GlobalConfigDir
        {
            get
            {
                var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
                var dir = Path.Combine(home, ".tealkitcoder");
                Directory.CreateDirectory(dir);
                return dir;
            }
        }

        public string ResolveConfigPath(string fileName, string? workspaceDir)
        {
            if (!string.IsNullOrWhiteSpace(workspaceDir))
            {
                var rootLocal = Path.Combine(workspaceDir!, fileName);
                if (File.Exists(rootLocal)) return rootLocal;
                var local = Path.Combine(workspaceDir!, ".tealkit", fileName);
                if (File.Exists(local)) return local;
            }
            return Path.Combine(GlobalConfigDir, fileName);
        }

        public string ResolveMcpConfigPath(string? workspaceDir)
        {
            var extTools = ResolveConfigPath("extern_mcp_tools.yaml", workspaceDir);
            if (File.Exists(extTools)) return extTools;
            var mcpYaml = ResolveConfigPath("mcp.yaml", workspaceDir);
            if (File.Exists(mcpYaml)) return mcpYaml;
            return Path.Combine(GlobalConfigDir, "extern_mcp_tools.yaml");
        }

        public string ResolveSkillsDir(string? workspaceDir)
        {
            if (!string.IsNullOrWhiteSpace(workspaceDir))
            {
                var local = Path.Combine(workspaceDir!, ".tealkit", "skills");
                if (Directory.Exists(local)) return local;
            }
            var globalSkills = Path.Combine(GlobalConfigDir, "skills");
            Directory.CreateDirectory(globalSkills);
            return globalSkills;
        }

        public JObject LoadLlmConfig(string? workspaceDir)
        {
            var path = ResolveConfigPath("llm.yaml", workspaceDir);
            var profiles = new JArray();
            var defaultName = string.Empty;

            if (File.Exists(path))
            {
                try
                {
                    var raw = _deserializer.Deserialize<Dictionary<object, object>>(File.ReadAllText(path));
                    if (raw != null)
                    {
                        defaultName = GetStr(raw, "default") ?? GetStr(raw, "default_llm") ?? string.Empty;
                        var defaultMaxTokens = GetInt(raw, "max_tokens") ?? 0;
                        var defaultTemp = GetDouble(raw, "temperature") ?? 0.2;

                        var listObj = raw.TryGetValue("llms", out var llmsObj) ? llmsObj
                            : (raw.TryGetValue("models", out var modelsObj) ? modelsObj : null);

                        if (listObj is IList<object> list)
                        {
                            foreach (var itemObj in list)
                            {
                                if (itemObj is not IDictionary<object, object> item) continue;
                                var name = GetStr(item, "name") ?? GetStr(item, "id") ?? "default";
                                profiles.Add(new JObject
                                {
                                    ["name"] = name,
                                    ["provider"] = GetStr(item, "provider") ?? "openai_compatible",
                                    ["model"] = GetStr(item, "model") ?? string.Empty,
                                    ["baseUrl"] = GetStr(item, "base_url") ?? string.Empty,
                                    ["apiKey"] = GetStr(item, "api_key") ?? string.Empty,
                                    ["temperature"] = GetDouble(item, "temperature") ?? defaultTemp,
                                    ["maxTokens"] = GetInt(item, "max_tokens") ?? defaultMaxTokens,
                                    ["contextSize"] = GetInt(item, "context_size"),
                                    ["topP"] = GetDouble(item, "top_p"),
                                    ["topK"] = GetInt(item, "top_k"),
                                    ["repeatPenalty"] = GetDouble(item, "repeat_penalty"),
                                    ["timeoutSeconds"] = GetInt(item, "timeout_seconds") ?? 180,
                                    ["reasoningEffort"] = GetStr(item, "reasoning_effort") ?? string.Empty,
                                    ["isSlm"] = GetBool(item, "is_slm") ?? false,
                                    ["thinking"] = GetBool(item, "thinking") ?? false,
                                    ["useStreaming"] = GetBool(item, "use_streaming") ?? true,
                                    ["isDefault"] = string.Equals(name, defaultName, StringComparison.OrdinalIgnoreCase)
                                });
                            }
                        }
                    }
                }
                catch
                {
                    // Return empty gracefully on malformed YAML
                }
            }

            return new JObject
            {
                ["filePath"] = path,
                ["defaultName"] = defaultName,
                ["defaultModel"] = defaultName,
                ["profiles"] = profiles
            };
        }

        public void SaveLlmProfile(
            string? workspaceDir,
            JObject profileObj,
            string? originalName = null,
            int? originalIndex = null,
            bool setDefault = false)
        {
            var path = ResolveConfigPath("llm.yaml", workspaceDir);
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var root = ReadYamlRoot(path);

            var listKey = root.ContainsKey("llms") ? "llms" : (root.ContainsKey("models") ? "models" : "llms");
            var list = root.TryGetValue(listKey, out var existing) && existing is IList<object> l
                ? new List<object>(l)
                : new List<object>();

            var name = (profileObj.Value<string>("name") ?? "default").Trim();
            var entry = new Dictionary<object, object>
            {
                ["name"] = name,
                ["provider"] = profileObj.Value<string>("provider") ?? "openai_compatible",
                ["model"] = profileObj.Value<string>("model") ?? string.Empty
            };
            SetOptionalStr(entry, "base_url", profileObj.Value<string>("baseUrl"));
            SetOptionalStr(entry, "api_key", profileObj.Value<string>("apiKey"));
            if (profileObj["temperature"] != null && profileObj["temperature"]!.Type != JTokenType.Null)
                entry["temperature"] = profileObj.Value<double>("temperature");
            if (profileObj["maxTokens"] != null && profileObj["maxTokens"]!.Type != JTokenType.Null)
                entry["max_tokens"] = profileObj.Value<int>("maxTokens");
            if (profileObj["contextSize"] != null && profileObj["contextSize"]!.Type != JTokenType.Null)
                entry["context_size"] = profileObj.Value<int>("contextSize");
            if (profileObj["topP"] != null && profileObj["topP"]!.Type != JTokenType.Null)
                entry["top_p"] = profileObj.Value<double>("topP");
            if (profileObj["topK"] != null && profileObj["topK"]!.Type != JTokenType.Null)
                entry["top_k"] = profileObj.Value<int>("topK");
            if (profileObj["repeatPenalty"] != null && profileObj["repeatPenalty"]!.Type != JTokenType.Null)
                entry["repeat_penalty"] = profileObj.Value<double>("repeatPenalty");
            if (profileObj["timeoutSeconds"] != null && profileObj["timeoutSeconds"]!.Type != JTokenType.Null)
                entry["timeout_seconds"] = profileObj.Value<int>("timeoutSeconds");
            SetOptionalStr(entry, "reasoning_effort", profileObj.Value<string>("reasoningEffort"));
            if (profileObj["isSlm"]?.Value<bool?>() == true)
                entry["is_slm"] = true;
            if (profileObj["thinking"]?.Value<bool?>() == true)
                entry["thinking"] = true;
            if (profileObj["useStreaming"] != null && profileObj["useStreaming"]!.Type != JTokenType.Null)
                entry["use_streaming"] = profileObj.Value<bool>("useStreaming");

            var replacedIdx = -1;
            if (originalIndex.HasValue && originalIndex.Value >= 0 && originalIndex.Value < list.Count)
            {
                replacedIdx = originalIndex.Value;
            }
            else if (!string.IsNullOrWhiteSpace(originalName))
            {
                for (int i = 0; i < list.Count; i++)
                {
                    if (list[i] is IDictionary<object, object> d &&
                        string.Equals(GetStr(d, "name") ?? GetStr(d, "id"), originalName, StringComparison.OrdinalIgnoreCase))
                    {
                        replacedIdx = i;
                        break;
                    }
                }
            }
            else
            {
                for (int i = 0; i < list.Count; i++)
                {
                    if (list[i] is IDictionary<object, object> d &&
                        string.Equals(GetStr(d, "name") ?? GetStr(d, "id"), name, StringComparison.OrdinalIgnoreCase))
                    {
                        replacedIdx = i;
                        break;
                    }
                }
            }

            if (replacedIdx >= 0) list[replacedIdx] = entry;
            else list.Add(entry);

            root[listKey] = list;
            if (setDefault || !root.ContainsKey("default"))
            {
                root["default"] = name;
            }

            File.WriteAllText(path, _serializer.Serialize(root));
        }

        public void SetDefaultLlmProfile(string? workspaceDir, string name)
        {
            var path = ResolveConfigPath("llm.yaml", workspaceDir);
            if (!File.Exists(path) || string.IsNullOrWhiteSpace(name)) return;
            var root = ReadYamlRoot(path);
            root["default"] = name.Trim();
            File.WriteAllText(path, _serializer.Serialize(root));
        }

        public void DeleteLlmProfile(string? workspaceDir, string name)
        {
            var path = ResolveConfigPath("llm.yaml", workspaceDir);
            if (!File.Exists(path) || string.IsNullOrWhiteSpace(name)) return;
            var root = ReadYamlRoot(path);
            var listKey = root.ContainsKey("llms") ? "llms" : (root.ContainsKey("models") ? "models" : "llms");
            if (root.TryGetValue(listKey, out var existing) && existing is IList<object> l)
            {
                var updated = l.Where(o => !(o is IDictionary<object, object> d &&
                    string.Equals(GetStr(d, "name") ?? GetStr(d, "id"), name, StringComparison.OrdinalIgnoreCase))).ToList();
                root[listKey] = updated;
                if (string.Equals(GetStr(root, "default"), name, StringComparison.OrdinalIgnoreCase))
                {
                    var first = updated.OfType<IDictionary<object, object>>().FirstOrDefault();
                    if (first != null) root["default"] = GetStr(first, "name") ?? GetStr(first, "id") ?? string.Empty;
                }
                File.WriteAllText(path, _serializer.Serialize(root));
            }
        }

        public JObject LoadMcpConfig(string? workspaceDir)
        {
            var path = ResolveMcpConfigPath(workspaceDir);
            var servers = new JArray();

            if (File.Exists(path))
            {
                try
                {
                    var raw = ReadYamlRoot(path);
                    if (raw.TryGetValue("servers", out var srvObj) && srvObj is IList<object> list)
                    {
                        foreach (var itemObj in list)
                        {
                            if (itemObj is not IDictionary<object, object> item) continue;
                            var envObj = new JObject();
                            if (item.TryGetValue("env", out var rawEnv) && rawEnv is IDictionary<object, object> envDict)
                            {
                                foreach (var kv in envDict)
                                {
                                    envObj[kv.Key.ToString()!] = kv.Value?.ToString() ?? string.Empty;
                                }
                            }
                            var cmd = GetStr(item, "custom_launch_command")
                                ?? GetStr(item, "customLaunchCommand")
                                ?? GetStr(item, "local_command")
                                ?? string.Empty;
                            var parts = string.IsNullOrWhiteSpace(cmd)
                                ? Array.Empty<string>()
                                : cmd.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
                            servers.Add(new JObject
                            {
                                ["name"] = GetStr(item, "name") ?? "unnamed",
                                ["command"] = parts.Length > 0 ? parts[0] : string.Empty,
                                ["args"] = new JArray(parts.Skip(1)),
                                ["env"] = envObj,
                                ["enabled"] = GetBool(item, "enabled") ?? true
                            });
                        }
                    }
                    else if (raw.TryGetValue("mcpServers", out var mapObj) && mapObj is IDictionary<object, object> map)
                    {
                        foreach (var kv in map)
                        {
                            if (kv.Value is not IDictionary<object, object> srv) continue;
                            servers.Add(new JObject
                            {
                                ["name"] = kv.Key.ToString(),
                                ["transport"] = GetStr(srv, "url") != null ? "sse" : "stdio",
                                ["command"] = GetStr(srv, "command") ?? string.Empty,
                                ["url"] = GetStr(srv, "url") ?? string.Empty,
                                ["enabled"] = !(GetBool(srv, "disabled") ?? false)
                            });
                        }
                    }
                }
                catch { }
            }

            return new JObject
            {
                ["filePath"] = path,
                ["servers"] = servers,
                ["preconfiguredTools"] = new JArray
                {
                    new JObject
                    {
                        ["name"] = "web_search",
                        ["category"] = "Built-in Search",
                        ["risk"] = "network",
                        ["description"] = "Search web documentation via web_search.yaml (DuckDuckGo / SerpApi / Serper).",
                        ["configurableTab"] = "websearch"
                    },
                    new JObject
                    {
                        ["name"] = "coding_tools",
                        ["category"] = "Workspace & Terminal",
                        ["risk"] = "read / write / execute",
                        ["description"] = "Native file read/search/edit and terminal_exec tools."
                    }
                }
            };
        }

        public void SaveMcpServer(string? workspaceDir, JObject serverObj, string? originalName = null)
        {
            var path = ResolveMcpConfigPath(workspaceDir);
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var root = ReadYamlRoot(path);
            var list = root.TryGetValue("servers", out var existing) && existing is IList<object> l
                ? new List<object>(l)
                : new List<object>();

            var name = (serverObj.Value<string>("name") ?? "server").Trim();
            var cmd = (serverObj.Value<string>("command") ?? string.Empty).Trim();
            var args = (serverObj["args"] as JArray)?.Select(t => t.ToString()) ?? Enumerable.Empty<string>();
            var fullCmd = string.Join(" ", new[] { cmd }.Concat(args).Where(s => !string.IsNullOrWhiteSpace(s)));
            var enabled = serverObj.Value<bool?>("enabled") ?? true;

            var entry = new Dictionary<object, object>
            {
                ["id"] = name.ToLowerInvariant().Replace(' ', '_'),
                ["name"] = name,
                ["is_local"] = true,
                ["local_install_method"] = cmd.Contains("uvx") ? "uvx" : "npx",
                ["custom_launch_command"] = fullCmd,
                ["enabled"] = enabled
            };

            if (serverObj["env"] is JObject envObj && envObj.Count > 0)
            {
                var envDict = new Dictionary<object, object>();
                foreach (var prop in envObj.Properties())
                {
                    envDict[prop.Name] = prop.Value.ToString();
                }
                entry["env"] = envDict;
            }

            var matchName = !string.IsNullOrWhiteSpace(originalName) ? originalName : name;
            var idx = list.FindIndex(o => o is IDictionary<object, object> d &&
                string.Equals(GetStr(d, "name"), matchName, StringComparison.OrdinalIgnoreCase));
            if (idx >= 0) list[idx] = entry;
            else list.Add(entry);

            root["servers"] = list;
            File.WriteAllText(path, _serializer.Serialize(root));
        }

        public void ToggleMcpServer(string? workspaceDir, string name, bool enabled)
        {
            var path = ResolveMcpConfigPath(workspaceDir);
            if (!File.Exists(path) || string.IsNullOrWhiteSpace(name)) return;
            var root = ReadYamlRoot(path);
            if (root.TryGetValue("servers", out var existing) && existing is IList<object> l)
            {
                foreach (var item in l.OfType<Dictionary<object, object>>())
                {
                    if (string.Equals(GetStr(item, "name"), name, StringComparison.OrdinalIgnoreCase))
                    {
                        item["enabled"] = enabled;
                    }
                }
                File.WriteAllText(path, _serializer.Serialize(root));
            }
        }

        public void DeleteMcpServer(string? workspaceDir, string name)
        {
            var path = ResolveMcpConfigPath(workspaceDir);
            if (!File.Exists(path) || string.IsNullOrWhiteSpace(name)) return;
            var root = ReadYamlRoot(path);
            if (root.TryGetValue("servers", out var existing) && existing is IList<object> l)
            {
                root["servers"] = l.Where(o => !(o is IDictionary<object, object> d &&
                    string.Equals(GetStr(d, "name"), name, StringComparison.OrdinalIgnoreCase))).ToList();
                File.WriteAllText(path, _serializer.Serialize(root));
            }
        }

        public JObject LoadWebSearchConfig(string? workspaceDir)
        {
            var path = ResolveConfigPath("web_search.yaml", workspaceDir);
            var provider = "duckduckgo";
            var apiKey = string.Empty;
            var maxResults = 15;

            if (File.Exists(path))
            {
                var root = ReadYamlRoot(path);
                provider = GetStr(root, "provider") ?? "duckduckgo";
                apiKey = GetStr(root, "api_key") ?? string.Empty;
                maxResults = GetInt(root, "max_results") ?? 15;
            }

            return new JObject
            {
                ["filePath"] = path,
                ["provider"] = provider,
                ["apiKey"] = apiKey,
                ["maxResults"] = maxResults
            };
        }

        public JObject SaveWebSearchConfig(string? workspaceDir, JObject payload)
        {
            var path = ResolveConfigPath("web_search.yaml", workspaceDir);
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var root = ReadYamlRoot(path);
            root["provider"] = payload.Value<string>("provider") ?? "duckduckgo";
            root["api_key"] = payload.Value<string>("apiKey") ?? string.Empty;
            root["max_results"] = Math.Max(1, Math.Min(20, payload.Value<int?>("maxResults") ?? 15));
            File.WriteAllText(path, _serializer.Serialize(root));

            var result = LoadWebSearchConfig(workspaceDir);
            result["savedAt"] = DateTime.Now.ToString("HH:mm:ss");
            return result;
        }

        public JObject LoadServerConfig(string? workspaceDir)
        {
            var path = ResolveConfigPath("servers.yaml", workspaceDir);
            return new JObject
            {
                ["filePath"] = path,
                ["profiles"] = new JArray()
            };
        }

        public static string DefaultTempDirForPlatform() => @"C:\temp\tealkit";

        /// <summary>
        /// Detects Git Bash on Windows via PATH or standard Git for Windows install directories.
        /// Skips System32\bash.exe (WSL shim).
        /// </summary>
        public static string? DetectGitBashOnWindows()
        {
            var candidates = new List<string>();
            var rawPath = Environment.GetEnvironmentVariable("PATH") ?? string.Empty;
            foreach (var rawDir in rawPath.Split(new[] { ';' }, StringSplitOptions.RemoveEmptyEntries))
            {
                var dir = rawDir.Trim().Trim('"');
                if (string.IsNullOrWhiteSpace(dir)) continue;
                var lower = dir.ToLowerInvariant();
                if (lower.Contains("system32") || lower.Contains("windowsapps")) continue;

                var gitBashExe = Path.Combine(dir, "git-bash.exe");
                if (File.Exists(gitBashExe))
                {
                    candidates.Add(Path.Combine(dir, "bin", "bash.exe"));
                    candidates.Add(Path.Combine(dir, "usr", "bin", "bash.exe"));
                    candidates.Add(gitBashExe);
                }

                var bashExe = Path.Combine(dir, "bash.exe");
                if (lower.Contains("git") && File.Exists(bashExe))
                {
                    candidates.Add(bashExe);
                }

                var gitExe = Path.Combine(dir, "git.exe");
                if (File.Exists(gitExe))
                {
                    var parent = Directory.GetParent(dir)?.FullName;
                    if (!string.IsNullOrEmpty(parent))
                    {
                        candidates.Add(Path.Combine(parent!, "bin", "bash.exe"));
                        candidates.Add(Path.Combine(parent!, "usr", "bin", "bash.exe"));
                    }
                }
            }

            var progFiles = Environment.GetEnvironmentVariable("ProgramFiles") ?? @"C:\Program Files";
            var progFilesX86 = Environment.GetEnvironmentVariable("ProgramFiles(x86)") ?? @"C:\Program Files (x86)";
            var localAppData = Environment.GetEnvironmentVariable("LOCALAPPDATA") ?? string.Empty;
            candidates.Add(Path.Combine(progFiles, "Git", "bin", "bash.exe"));
            candidates.Add(Path.Combine(progFiles, "Git", "usr", "bin", "bash.exe"));
            candidates.Add(Path.Combine(progFilesX86, "Git", "bin", "bash.exe"));
            candidates.Add(Path.Combine(progFilesX86, "Git", "usr", "bin", "bash.exe"));
            if (!string.IsNullOrWhiteSpace(localAppData))
            {
                candidates.Add(Path.Combine(localAppData, "Programs", "Git", "bin", "bash.exe"));
                candidates.Add(Path.Combine(localAppData, "Programs", "Git", "usr", "bin", "bash.exe"));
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

        public static string DefaultTerminalShellForPlatform()
            => DetectGitBashOnWindows() != null ? "git-bash" : "powershell";

        public JObject LoadCliConfig(string? workspaceDir)
        {
            var path = ResolveConfigPath("config.yaml", workspaceDir);
            var permPath = ResolveConfigPath("permissions.yaml", workspaceDir);
            var defaultShell = DefaultTerminalShellForPlatform();

            var cfg = new JObject
            {
                ["filePath"] = path,
                ["configPath"] = path,
                ["multiline"] = true,
                ["submitKey"] = "enter",
                ["autoPasteImages"] = true,
                ["planning"] = true,
                ["compressionThreshold"] = 24000,
                ["maxToolIterations"] = 30,
                ["terminalShell"] = defaultShell,
                ["tempDir"] = DefaultTempDirForPlatform(),
                ["outsideWorkspaceAccess"] = "ask",
                ["allowedFolders"] = new JArray(),
                ["permissionRules"] = new JObject
                {
                    ["allow"] = new JArray(),
                    ["ask"] = new JArray(),
                    ["deny"] = new JArray()
                },
                ["hooks"] = new JObject
                {
                    ["preToolUse"] = new JArray(),
                    ["postToolUse"] = new JArray()
                },
                ["compactTools"] = true,
                ["maxTurns"] = 500,
                ["maxSizeMb"] = 10,
                ["maxSessionFiles"] = 10,
                ["maxReloadMessages"] = 100,
                ["autoSave"] = true,
                ["permissions"] = LoadPermissions(permPath),
                ["rag"] = new JObject
                {
                    ["enabled"] = false,
                    ["databasePath"] = "rag_index.db",
                    ["folders"] = new JArray(),
                    ["web"] = new JArray(),
                    ["maxPages"] = 50,
                    ["fileExtensions"] = new JArray(".txt", ".md", ".pdf", ".docx", ".csv", ".json"),
                    ["chunkSize"] = 1000,
                    ["chunkOverlap"] = 150,
                    ["embeddingProvider"] = "embedded",
                    ["embeddingModel"] = string.Empty,
                    ["embeddingBaseUrl"] = string.Empty,
                    ["embeddingGpuLayers"] = 0,
                    ["embeddingApiKey"] = string.Empty,
                    ["searchMode"] = "hybrid",
                    ["maxChunks"] = 5,
                    ["minScore"] = 0.15
                }
            };

            if (File.Exists(path))
            {
                try
                {
                    var raw = ReadYamlRoot(path);
                    cfg["compactTools"] = GetBool(raw, "compact_tools") ?? true;
                    var rawRootShell = GetStr(raw, "terminal_shell");
                    if (!string.IsNullOrWhiteSpace(rawRootShell))
                    {
                        cfg["terminalShell"] = string.Equals(rawRootShell!.Trim(), "auto", StringComparison.OrdinalIgnoreCase)
                            ? defaultShell
                            : rawRootShell.Trim();
                    }
                    var rawTempDir = GetStr(raw, "temp_dir");
                    if (!string.IsNullOrWhiteSpace(rawTempDir))
                    {
                        cfg["tempDir"] = rawTempDir!.Trim();
                    }
                    var rawOutside = GetStr(raw, "outside_workspace_access")?.Trim().ToLowerInvariant();
                    if (rawOutside == "ask" || rawOutside == "deny" || rawOutside == "allow")
                    {
                        cfg["outsideWorkspaceAccess"] = rawOutside;
                    }
                    if (raw.TryGetValue("allowed_folders", out var afObj) && afObj is IList<object> afList)
                    {
                        var afOut = new JArray();
                        foreach (var item in afList)
                        {
                            if (item is string s && !string.IsNullOrWhiteSpace(s))
                            {
                                afOut.Add(new JObject { ["path"] = s.Trim(), ["allowWrite"] = false });
                            }
                            else if (item is IDictionary<object, object> map)
                            {
                                var p = GetStr(map, "path")?.Trim();
                                if (!string.IsNullOrWhiteSpace(p))
                                {
                                    afOut.Add(new JObject
                                    {
                                        ["path"] = p,
                                        ["allowWrite"] = GetBool(map, "allow_write") ?? GetBool(map, "allowWrite") ?? false
                                    });
                                }
                            }
                        }
                        cfg["allowedFolders"] = afOut;
                    }
                    if (raw.TryGetValue("permission_rules", out var prObj) && prObj is IDictionary<object, object> prMap)
                    {
                        cfg["permissionRules"] = new JObject
                        {
                            ["allow"] = ToStringArray(prMap, "allow"),
                            ["ask"] = ToStringArray(prMap, "ask"),
                            ["deny"] = ToStringArray(prMap, "deny")
                        };
                    }
                    if (raw.TryGetValue("hooks", out var hkObj) && hkObj is IDictionary<object, object> hkMap)
                    {
                        JArray ParseHooks(string k1, string k2)
                        {
                            var outArr = new JArray();
                            var listObj = hkMap.TryGetValue(k1, out var v1) ? v1 : (hkMap.TryGetValue(k2, out var v2) ? v2 : null);
                            if (listObj is IList<object> l)
                            {
                                foreach (var it in l.OfType<IDictionary<object, object>>())
                                {
                                    var cmd = GetStr(it, "command")?.Trim();
                                    if (!string.IsNullOrWhiteSpace(cmd))
                                    {
                                        outArr.Add(new JObject
                                        {
                                            ["matcher"] = GetStr(it, "matcher")?.Trim() ?? "*",
                                            ["command"] = cmd,
                                            ["timeoutSeconds"] = GetInt(it, "timeout_seconds") ?? 30
                                        });
                                    }
                                }
                            }
                            return outArr;
                        }
                        cfg["hooks"] = new JObject
                        {
                            ["preToolUse"] = ParseHooks("pre_tool_use", "PreToolUse"),
                            ["postToolUse"] = ParseHooks("post_tool_use", "PostToolUse")
                        };
                    }
                    if (raw.TryGetValue("permissions", out var permYamlObj) && permYamlObj is IDictionary<object, object> permYaml)
                    {
                        var permOut = (JObject)cfg["permissions"]!;
                        if (GetBool(permYaml, "auto_approve_read") is bool r) permOut["autoApproveRead"] = r;
                        if (GetBool(permYaml, "auto_approve_write") is bool w) permOut["autoApproveWrite"] = w;
                        if (GetBool(permYaml, "auto_approve_delete") is bool d) permOut["autoApproveDelete"] = d;
                        if (GetBool(permYaml, "auto_approve_execute") is bool e) permOut["autoApproveExecute"] = e;
                        if (GetBool(permYaml, "auto_approve_network") is bool n) permOut["autoApproveNetwork"] = n;
                    }

                    if (raw.TryGetValue("prompt", out var promptObj) && promptObj is IDictionary<object, object> prompt)
                    {
                        cfg["multiline"] = GetBool(prompt, "multiline") ?? true;
                        cfg["submitKey"] = GetStr(prompt, "submit_key") ?? "enter";
                        cfg["autoPasteImages"] = GetBool(prompt, "auto_paste_images") ?? true;
                    }
                    if (raw.TryGetValue("limits", out var limObj) && limObj is IDictionary<object, object> limits)
                    {
                        cfg["maxToolIterations"] = GetInt(limits, "max_tool_calls") ?? 30;
                    }
                    if (raw.TryGetValue("agent", out var agentObj) && agentObj is IDictionary<object, object> agent)
                    {
                        cfg["planning"] = GetBool(agent, "planning") ?? true;
                        cfg["compressionThreshold"] = GetInt(agent, "compression_threshold") ?? 24000;
                        if (GetInt(agent, "max_tool_iterations") is int mti) cfg["maxToolIterations"] = mti;
                        if (GetStr(agent, "terminal_shell") is string ts && !string.IsNullOrWhiteSpace(ts))
                        {
                            cfg["terminalShell"] = string.Equals(ts.Trim(), "auto", StringComparison.OrdinalIgnoreCase)
                                ? defaultShell
                                : ts.Trim();
                        }
                        cfg["progressiveToolDiscovery"] = GetBool(agent, "progressive_tool_discovery") ?? false;
                        cfg["episodicMemory"] = GetBool(agent, "episodic_memory") ?? true;
                        cfg["specializedSubAgents"] = GetBool(agent, "specialized_subagents") ?? true;
                    }
                    if (raw.TryGetValue("session", out var sessObj) && sessObj is IDictionary<object, object> sess)
                    {
                        cfg["maxTurns"] = GetInt(sess, "max_turns") ?? 500;
                        cfg["maxSizeMb"] = GetInt(sess, "max_size_mb") ?? 10;
                        cfg["maxSessionFiles"] = GetInt(sess, "max_files") ?? 10;
                        cfg["maxReloadMessages"] = GetInt(sess, "max_reload_messages") ?? 100;
                        cfg["autoSave"] = GetBool(sess, "auto_save") ?? true;
                    }
                    if (raw.TryGetValue("rag", out var ragObj) && ragObj is IDictionary<object, object> rag)
                    {
                        var ragOut = (JObject)cfg["rag"]!;
                        ragOut["enabled"] = GetBool(rag, "enabled") ?? false;
                        ragOut["databasePath"] = GetStr(rag, "database_path") ?? "rag_index.db";
                        if (rag.TryGetValue("sources", out var srcObj) && srcObj is IDictionary<object, object> src)
                        {
                            ragOut["folders"] = ToStringArray(src, "folders");
                            ragOut["web"] = ToStringArray(src, "web");
                            ragOut["maxPages"] = GetInt(src, "max_pages") ?? 50;
                        }
                        if (rag.ContainsKey("file_extensions"))
                        {
                            ragOut["fileExtensions"] = ToStringArray(rag, "file_extensions");
                        }
                        if (rag.TryGetValue("chunking", out var chObj) && chObj is IDictionary<object, object> ch)
                        {
                            ragOut["chunkSize"] = GetInt(ch, "chunk_size") ?? 1000;
                            ragOut["chunkOverlap"] = GetInt(ch, "chunk_overlap") ?? 150;
                        }
                        if (rag.TryGetValue("embedding", out var emObj) && emObj is IDictionary<object, object> em)
                        {
                            ragOut["embeddingProvider"] = GetStr(em, "provider") ?? "embedded";
                            ragOut["embeddingModel"] = GetStr(em, "model") ?? string.Empty;
                            ragOut["embeddingBaseUrl"] = GetStr(em, "base_url") ?? string.Empty;
                            ragOut["embeddingGpuLayers"] = GetInt(em, "gpu_layers") ?? 0;
                            ragOut["embeddingApiKey"] = GetStr(em, "api_key") ?? string.Empty;
                        }
                        if (rag.TryGetValue("search", out var srObj) && srObj is IDictionary<object, object> sr)
                        {
                            ragOut["searchMode"] = GetStr(sr, "mode") ?? "hybrid";
                            ragOut["maxChunks"] = GetInt(sr, "max_chunks") ?? 5;
                            ragOut["minScore"] = GetDouble(sr, "min_score") ?? 0.15;
                        }
                    }
                }
                catch { }
            }

            return cfg;
        }

        public void SaveCliConfig(string? workspaceDir, JObject payload)
        {
            var path = ResolveConfigPath("config.yaml", workspaceDir);
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var root = ReadYamlRoot(path);

            var prompt = GetOrCreateDict(root, "prompt");
            prompt["multiline"] = payload.Value<bool?>("multiline") ?? true;
            prompt["submit_key"] = payload.Value<string>("submitKey") ?? "enter";
            prompt["auto_paste_images"] = payload.Value<bool?>("autoPasteImages") ?? true;

            var limits = GetOrCreateDict(root, "limits");
            limits["max_tool_calls"] = payload.Value<int?>("maxToolIterations") ?? 30;

            var agent = GetOrCreateDict(root, "agent");
            agent["planning"] = payload.Value<bool?>("planning") ?? true;
            agent["compression_threshold"] = payload.Value<int?>("compressionThreshold") ?? 24000;
            agent["max_tool_iterations"] = payload.Value<int?>("maxToolIterations") ?? 30;
            if (payload["progressiveToolDiscovery"] != null)
                agent["progressive_tool_discovery"] = payload.Value<bool>("progressiveToolDiscovery");
            if (payload["episodicMemory"] != null)
                agent["episodic_memory"] = payload.Value<bool>("episodicMemory");
            if (payload["specializedSubAgents"] != null)
                agent["specialized_subagents"] = payload.Value<bool>("specializedSubAgents");

            root["compact_tools"] = payload.Value<bool?>("compactTools") ?? true;
            if (payload["terminalShell"] != null)
            {
                var shell = (payload.Value<string>("terminalShell") ?? string.Empty).Trim();
                var effectiveShell = string.IsNullOrWhiteSpace(shell) ? "auto" : shell;
                root["terminal_shell"] = effectiveShell;
                agent["terminal_shell"] = effectiveShell;
            }
            if (payload["tempDir"] != null)
            {
                var td = (payload.Value<string>("tempDir") ?? string.Empty).Trim();
                root["temp_dir"] = string.IsNullOrWhiteSpace(td) ? DefaultTempDirForPlatform() : td;
            }
            if (payload["outsideWorkspaceAccess"] != null)
            {
                var pol = (payload.Value<string>("outsideWorkspaceAccess") ?? "ask").Trim().ToLowerInvariant();
                root["outside_workspace_access"] = (pol == "deny" || pol == "allow") ? pol : "ask";
            }
            if (payload["allowedFolders"] is JArray afIn)
            {
                var afOut = new List<object>();
                foreach (var item in afIn)
                {
                    if (item is JObject obj)
                    {
                        var p = (obj.Value<string>("path") ?? string.Empty).Trim();
                        if (!string.IsNullOrWhiteSpace(p))
                        {
                            afOut.Add(new Dictionary<object, object>
                            {
                                ["path"] = p,
                                ["allow_write"] = obj.Value<bool?>("allowWrite") ?? false
                            });
                        }
                    }
                }
                root["allowed_folders"] = afOut;
            }
            if (payload["permissionRules"] is JObject prIn)
            {
                root["permission_rules"] = new Dictionary<object, object>
                {
                    ["allow"] = (prIn["allow"] as JArray)?.Select(t => (object)t.ToString().Trim()).Where(s => !string.IsNullOrWhiteSpace(s.ToString())).ToList() ?? new List<object>(),
                    ["ask"] = (prIn["ask"] as JArray)?.Select(t => (object)t.ToString().Trim()).Where(s => !string.IsNullOrWhiteSpace(s.ToString())).ToList() ?? new List<object>(),
                    ["deny"] = (prIn["deny"] as JArray)?.Select(t => (object)t.ToString().Trim()).Where(s => !string.IsNullOrWhiteSpace(s.ToString())).ToList() ?? new List<object>()
                };
            }
            if (payload["hooks"] is JObject hkIn)
            {
                List<object> SerializeHooks(JArray? arr)
                {
                    var list = new List<object>();
                    if (arr == null) return list;
                    foreach (var h in arr.OfType<JObject>())
                    {
                        var cmd = (h.Value<string>("command") ?? string.Empty).Trim();
                        if (string.IsNullOrWhiteSpace(cmd)) continue;
                        list.Add(new Dictionary<object, object>
                        {
                            ["matcher"] = string.IsNullOrWhiteSpace(h.Value<string>("matcher")) ? "*" : h.Value<string>("matcher")!.Trim(),
                            ["command"] = cmd,
                            ["timeout_seconds"] = Math.Max(1, Math.Min(300, h.Value<int?>("timeoutSeconds") ?? 30))
                        });
                    }
                    return list;
                }
                root["hooks"] = new Dictionary<object, object>
                {
                    ["pre_tool_use"] = SerializeHooks(hkIn["preToolUse"] as JArray),
                    ["post_tool_use"] = SerializeHooks(hkIn["postToolUse"] as JArray)
                };
            }

            var session = GetOrCreateDict(root, "session");
            session["max_turns"] = payload.Value<int?>("maxTurns") ?? payload.Value<int?>("maxSessionTurns") ?? 500;
            session["max_size_mb"] = payload.Value<int?>("maxSizeMb") ?? 10;
            session["max_files"] = payload.Value<int?>("maxSessionFiles") ?? 10;
            session["max_reload_messages"] = Math.Max(10, Math.Min(500, payload.Value<int?>("maxReloadMessages") ?? 100));
            session["auto_save"] = payload.Value<bool?>("autoSave") ?? true;

            if (payload["rag"] is JObject ragIn)
            {
                var rag = GetOrCreateDict(root, "rag");
                rag["enabled"] = ragIn.Value<bool?>("enabled") ?? false;
                rag["database_path"] = ragIn.Value<string>("databasePath") ?? "rag_index.db";
                var src = GetOrCreateDict(rag, "sources");
                src["folders"] = (ragIn["folders"] as JArray)?.Select(t => (object)t.ToString()).ToList() ?? new List<object>();
                src["web"] = (ragIn["web"] as JArray)?.Select(t => (object)t.ToString()).ToList() ?? new List<object>();
                src["max_pages"] = ragIn.Value<int?>("maxPages") ?? 50;
                rag["file_extensions"] = (ragIn["fileExtensions"] as JArray)?.Select(t => (object)t.ToString()).ToList()
                    ?? new List<object> { ".txt", ".md", ".pdf", ".docx", ".csv", ".json" };
                var ch = GetOrCreateDict(rag, "chunking");
                ch["chunk_size"] = ragIn.Value<int?>("chunkSize") ?? 1000;
                ch["chunk_overlap"] = ragIn.Value<int?>("chunkOverlap") ?? 150;
                var em = GetOrCreateDict(rag, "embedding");
                em["provider"] = ragIn.Value<string>("embeddingProvider") ?? "embedded";
                em["model"] = ragIn.Value<string>("embeddingModel") ?? string.Empty;
                em["base_url"] = ragIn.Value<string>("embeddingBaseUrl") ?? string.Empty;
                em["gpu_layers"] = ragIn.Value<int?>("embeddingGpuLayers") ?? 0;
                em["api_key"] = ragIn.Value<string>("embeddingApiKey") ?? string.Empty;
                var sr = GetOrCreateDict(rag, "search");
                sr["mode"] = ragIn.Value<string>("searchMode") ?? "hybrid";
                sr["max_chunks"] = ragIn.Value<int?>("maxChunks") ?? 5;
                sr["min_score"] = ragIn.Value<double?>("minScore") ?? 0.15;
            }

            if (payload["permissions"] is JObject permIn)
            {
                var yamlPerm = GetOrCreateDict(root, "permissions");
                yamlPerm["auto_approve_read"] = permIn.Value<bool?>("autoApproveRead") ?? true;
                yamlPerm["auto_approve_write"] = permIn.Value<bool?>("autoApproveWrite") ?? false;
                yamlPerm["auto_approve_delete"] = permIn.Value<bool?>("autoApproveDelete") ?? false;
                yamlPerm["auto_approve_execute"] = permIn.Value<bool?>("autoApproveExecute") ?? false;
                yamlPerm["auto_approve_network"] = permIn.Value<bool?>("autoApproveNetwork") ?? false;
            }

            File.WriteAllText(path, _serializer.Serialize(root));

            if (payload["permissions"] is JObject permIn2)
            {
                var permPath = ResolveConfigPath("permissions.yaml", workspaceDir);
                var permRoot = ReadYamlRoot(permPath);
                permRoot["auto_approve_read"] = permIn2.Value<bool?>("autoApproveRead") ?? true;
                permRoot["auto_approve_write"] = permIn2.Value<bool?>("autoApproveWrite") ?? false;
                permRoot["auto_approve_delete"] = permIn2.Value<bool?>("autoApproveDelete") ?? false;
                permRoot["auto_approve_execute"] = permIn2.Value<bool?>("autoApproveExecute") ?? false;
                permRoot["auto_approve_network"] = permIn2.Value<bool?>("autoApproveNetwork") ?? false;
                File.WriteAllText(permPath, _serializer.Serialize(permRoot));
            }
        }

        public void SaveSkill(string? workspaceDir, string name, string content)
        {
            var skillsDir = ResolveSkillsDir(workspaceDir);
            Directory.CreateDirectory(skillsDir);
            var safeName = string.Concat(name.Trim().Select(c => char.IsLetterOrDigit(c) || c == '-' || c == '_' ? c : '_'));
            if (string.IsNullOrWhiteSpace(safeName)) safeName = "custom_skill";
            var path = Path.Combine(skillsDir, $"{safeName}.md");
            File.WriteAllText(path, content ?? string.Empty);
        }

        public JArray ListMemoryArchives(string? workspaceDir)
        {
            var list = new JArray();
            var dirs = new List<string>();
            if (!string.IsNullOrWhiteSpace(workspaceDir))
            {
                dirs.Add(Path.Combine(workspaceDir!, ".tealkit", "memory"));
                dirs.Add(Path.Combine(workspaceDir!, ".tealkit", "memories"));
            }
            dirs.Add(Path.Combine(GlobalConfigDir, "memory"));
            dirs.Add(Path.Combine(GlobalConfigDir, "memories"));

            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var dir in dirs)
            {
                if (!Directory.Exists(dir)) continue;
                foreach (var file in Directory.GetFiles(dir, "*.json").OrderByDescending(File.GetLastWriteTimeUtc))
                {
                    if (!seen.Add(file)) continue;
                    try
                    {
                        var obj = JObject.Parse(File.ReadAllText(file));
                        var turns = obj["rawMessages"] as JArray ?? obj["turns"] as JArray;
                        list.Add(new JObject
                        {
                            ["archiveId"] = obj.Value<string>("archiveId") ?? Path.GetFileNameWithoutExtension(file),
                            ["timestamp"] = obj.Value<string>("timestamp") ?? File.GetLastWriteTimeUtc(file).ToString("o"),
                            ["turnCount"] = obj.Value<int?>("turnCount") ?? turns?.Count ?? 0,
                            ["summary"] = obj.Value<string>("summary") ?? string.Empty,
                            ["path"] = file
                        });
                    }
                    catch { }
                }
            }
            return list;
        }

        public bool DeleteMemoryArchive(string filePath, string? workspaceDir)
        {
            if (string.IsNullOrWhiteSpace(filePath) || !File.Exists(filePath)) return false;
            var full = Path.GetFullPath(filePath);
            var allowedRoots = new List<string>
            {
                Path.GetFullPath(Path.Combine(GlobalConfigDir, "memory")),
                Path.GetFullPath(Path.Combine(GlobalConfigDir, "memories"))
            };
            if (!string.IsNullOrWhiteSpace(workspaceDir))
            {
                allowedRoots.Add(Path.GetFullPath(Path.Combine(workspaceDir!, ".tealkit", "memory")));
                allowedRoots.Add(Path.GetFullPath(Path.Combine(workspaceDir!, ".tealkit", "memories")));
            }
            if (!allowedRoots.Any(r => full.StartsWith(r, StringComparison.OrdinalIgnoreCase)))
            {
                return false;
            }
            File.Delete(full);
            return true;
        }

        private JObject LoadPermissions(string permPath)
        {
            var res = new JObject
            {
                ["autoApproveRead"] = true,
                ["autoApproveWrite"] = false,
                ["autoApproveDelete"] = false,
                ["autoApproveExecute"] = false,
                ["autoApproveNetwork"] = false
            };
            if (!File.Exists(permPath)) return res;
            try
            {
                var root = ReadYamlRoot(permPath);
                res["autoApproveRead"] = GetBool(root, "auto_approve_read") ?? true;
                res["autoApproveWrite"] = GetBool(root, "auto_approve_write") ?? false;
                res["autoApproveDelete"] = GetBool(root, "auto_approve_delete") ?? false;
                res["autoApproveExecute"] = GetBool(root, "auto_approve_execute") ?? false;
                res["autoApproveNetwork"] = GetBool(root, "auto_approve_network") ?? false;
            }
            catch { }
            return res;
        }

        private Dictionary<object, object> ReadYamlRoot(string path)
        {
            if (!File.Exists(path)) return new Dictionary<object, object>();
            try
            {
                return _deserializer.Deserialize<Dictionary<object, object>>(File.ReadAllText(path))
                    ?? new Dictionary<object, object>();
            }
            catch
            {
                return new Dictionary<object, object>();
            }
        }

        private static Dictionary<object, object> GetOrCreateDict(Dictionary<object, object> root, string key)
        {
            if (root.TryGetValue(key, out var val) && val is Dictionary<object, object> existing)
                return existing;
            var created = new Dictionary<object, object>();
            root[key] = created;
            return created;
        }

        private static void SetOptionalStr(Dictionary<object, object> dict, string key, string? val)
        {
            if (!string.IsNullOrWhiteSpace(val)) dict[key] = val!.Trim();
        }

        private static JArray ToStringArray(IDictionary<object, object> map, string key)
        {
            var arr = new JArray();
            if (map.TryGetValue(key, out var raw) && raw is IList<object> list)
            {
                foreach (var item in list)
                {
                    var s = item?.ToString();
                    if (!string.IsNullOrWhiteSpace(s)) arr.Add(s);
                }
            }
            return arr;
        }

        private static string? GetStr(IDictionary<object, object> map, string key)
            => map.TryGetValue(key, out var v) && v != null ? v.ToString() : null;

        private static int? GetInt(IDictionary<object, object> map, string key)
            => map.TryGetValue(key, out var v) && v != null && int.TryParse(v.ToString(), out var i) ? i : null;

        private static double? GetDouble(IDictionary<object, object> map, string key)
            => map.TryGetValue(key, out var v) && v != null &&
               double.TryParse(v.ToString(), System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out var d)
               ? d : null;

        private static bool? GetBool(IDictionary<object, object> map, string key)
            => map.TryGetValue(key, out var v) && v != null && bool.TryParse(v.ToString(), out var b) ? b : null;
    }
}
