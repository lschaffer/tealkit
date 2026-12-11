using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Newtonsoft.Json.Linq;
using YamlDotNet.Serialization;

namespace TealKit.VisualStudio.Services
{
    /// <summary>
    /// Reads and writes TealKit's shared YAML configs (~/.tealkit/llm.yaml, config.yaml,
    /// extern_mcp_tools.yaml, web_search.yaml) and project-scoped episodic memory archives.
    /// </summary>
    public sealed class YamlConfigService
    {
        private readonly IDeserializer _deserializer = new DeserializerBuilder().Build();
        private readonly ISerializer _serializer = new SerializerBuilder().ConfigureDefaultValuesHandling(DefaultValuesHandling.OmitNull).Build();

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

        public JObject LoadLlmConfig(string? workspaceDir)
        {
            var path = ResolveConfigPath("llm.yaml", workspaceDir);
            var profiles = new JArray();
            string defaultName = string.Empty;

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

                        if (raw.TryGetValue("llms", out var llmsObj) && llmsObj is IList<object> list)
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
                                    ["timeoutSeconds"] = GetInt(item, "timeout_seconds") ?? 180,
                                    ["reasoningEffort"] = GetStr(item, "reasoning_effort") ?? string.Empty,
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
                ["defaultModel"] = defaultName,
                ["profiles"] = profiles
            };
        }

        public JObject LoadMcpConfig(string? workspaceDir)
        {
            var path = ResolveConfigPath("mcp.yaml", workspaceDir);
            if (!File.Exists(path))
            {
                var alt = ResolveConfigPath("extern_mcp_tools.yaml", workspaceDir);
                if (File.Exists(alt)) path = alt;
            }
            var servers = new JArray();
            if (File.Exists(path))
            {
                try
                {
                    var raw = _deserializer.Deserialize<Dictionary<object, object>>(File.ReadAllText(path));
                    if (raw != null && raw.TryGetValue("mcpServers", out var sObj) && sObj is IDictionary<object, object> map)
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
                ["preconfiguredTools"] = new JArray()
            };
        }

        public JObject LoadWebSearchConfig(string? workspaceDir)
        {
            var path = ResolveConfigPath("web_search.yaml", workspaceDir);
            return new JObject
            {
                ["filePath"] = path,
                ["provider"] = "duckduckgo",
                ["apiKey"] = string.Empty,
                ["maxResults"] = 5
            };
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

        public JObject LoadCliConfig(string? workspaceDir)
        {
            var path = ResolveConfigPath("config.yaml", workspaceDir);
            var cfg = new JObject
            {
                ["configPath"] = path,
                ["maxToolIterations"] = 0,
                ["maxTurns"] = 0,
                ["maxSessionFiles"] = 10,
                ["maxReloadMessages"] = 100,
                ["compressionThreshold"] = 24000,
                ["terminalShell"] = "powershell",
                ["autoSave"] = true
            };

            if (File.Exists(path))
            {
                try
                {
                    var raw = _deserializer.Deserialize<Dictionary<object, object>>(File.ReadAllText(path));
                    if (raw != null)
                    {
                        if (raw.TryGetValue("agent", out var agentObj) && agentObj is IDictionary<object, object> agent)
                        {
                            cfg["maxToolIterations"] = GetInt(agent, "max_tool_iterations") ?? 0;
                            cfg["compressionThreshold"] = GetInt(agent, "compression_threshold") ?? 24000;
                            cfg["terminalShell"] = GetStr(agent, "terminal_shell") ?? "powershell";
                            cfg["progressiveToolDiscovery"] = GetBool(agent, "progressive_tool_discovery") ?? false;
                            cfg["episodicMemory"] = GetBool(agent, "episodic_memory") ?? true;
                            cfg["specializedSubAgents"] = GetBool(agent, "specialized_subagents") ?? true;
                        }
                        if (raw.TryGetValue("session", out var sessObj) && sessObj is IDictionary<object, object> sess)
                        {
                            cfg["maxSessionTurns"] = GetInt(sess, "max_turns") ?? 0;
                            cfg["maxSessionFiles"] = GetInt(sess, "max_files") ?? 10;
                            cfg["maxReloadMessages"] = GetInt(sess, "max_reload_messages") ?? 100;
                            cfg["autoSave"] = GetBool(sess, "auto_save") ?? true;
                        }
                    }
                }
                catch
                {
                    // Return defaults
                }
            }

            return cfg;
        }

        public void SaveCliConfig(string? workspaceDir, JObject payload)
        {
            var path = ResolveConfigPath("config.yaml", workspaceDir);
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);

            Dictionary<object, object> root;
            if (File.Exists(path))
            {
                try
                {
                    root = _deserializer.Deserialize<Dictionary<object, object>>(File.ReadAllText(path)) ?? new Dictionary<object, object>();
                }
                catch
                {
                    root = new Dictionary<object, object>();
                }
            }
            else
            {
                root = new Dictionary<object, object>();
            }

            var agent = root.TryGetValue("agent", out var a) && a is Dictionary<object, object> ad ? ad : new Dictionary<object, object>();
            agent["max_tool_iterations"] = payload.Value<int?>("maxToolIterations") ?? 0;
            agent["compression_threshold"] = payload.Value<int?>("compressionThreshold") ?? 24000;
            agent["terminal_shell"] = payload.Value<string>("terminalShell") ?? "powershell";
            agent["progressive_tool_discovery"] = payload.Value<bool?>("progressiveToolDiscovery") ?? false;
            agent["episodic_memory"] = payload.Value<bool?>("episodicMemory") ?? true;
            agent["specialized_subagents"] = payload.Value<bool?>("specializedSubAgents") ?? true;
            root["agent"] = agent;

            var session = root.TryGetValue("session", out var s) && s is Dictionary<object, object> sd ? sd : new Dictionary<object, object>();
            session["max_turns"] = payload.Value<int?>("maxSessionTurns") ?? 0;
            session["max_files"] = payload.Value<int?>("maxSessionFiles") ?? 10;
            session["max_reload_messages"] = payload.Value<int?>("maxReloadMessages") ?? 100;
            session["auto_save"] = payload.Value<bool?>("autoSave") ?? true;
            root["session"] = session;

            File.WriteAllText(path, _serializer.Serialize(root));
        }

        public JArray ListMemoryArchives(string? workspaceDir)
        {
            var list = new JArray();
            var dirs = new List<string>();
            if (!string.IsNullOrWhiteSpace(workspaceDir))
            {
                dirs.Add(Path.Combine(workspaceDir!, ".tealkit", "memory"));
            }
            dirs.Add(Path.Combine(GlobalConfigDir, "memory"));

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
                        var turns = obj["turns"] as JArray ?? obj["rawMessages"] as JArray;
                        list.Add(new JObject
                        {
                            ["archiveId"] = obj.Value<string>("archiveId") ?? Path.GetFileNameWithoutExtension(file),
                            ["timestamp"] = obj.Value<string>("timestamp") ?? File.GetLastWriteTimeUtc(file).ToString("o"),
                            ["turnCount"] = obj.Value<int?>("turnCount") ?? turns?.Count ?? 0,
                            ["summary"] = obj.Value<string>("summary") ?? string.Empty,
                            ["path"] = file
                        });
                    }
                    catch
                    {
                        // Skip invalid files
                    }
                }
            }
            return list;
        }

        public bool DeleteMemoryArchive(string filePath, string? workspaceDir)
        {
            if (string.IsNullOrWhiteSpace(filePath) || !File.Exists(filePath)) return false;
            var full = Path.GetFullPath(filePath);
            var allowedRoots = new List<string> { Path.GetFullPath(Path.Combine(GlobalConfigDir, "memory")) };
            if (!string.IsNullOrWhiteSpace(workspaceDir))
            {
                allowedRoots.Add(Path.GetFullPath(Path.Combine(workspaceDir!, ".tealkit", "memory")));
            }
            if (!allowedRoots.Any(r => full.StartsWith(r, StringComparison.OrdinalIgnoreCase)))
            {
                return false;
            }
            File.Delete(full);
            return true;
        }

        private static string? GetStr(IDictionary<object, object> map, string key)
            => map.TryGetValue(key, out var v) && v != null ? v.ToString() : null;

        private static int? GetInt(IDictionary<object, object> map, string key)
            => map.TryGetValue(key, out var v) && v != null && int.TryParse(v.ToString(), out var i) ? i : null;

        private static double? GetDouble(IDictionary<object, object> map, string key)
            => map.TryGetValue(key, out var v) && v != null && double.TryParse(v.ToString(), System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out var d) ? d : null;

        private static bool? GetBool(IDictionary<object, object> map, string key)
            => map.TryGetValue(key, out var v) && v != null && bool.TryParse(v.ToString(), out var b) ? b : null;
    }
}
