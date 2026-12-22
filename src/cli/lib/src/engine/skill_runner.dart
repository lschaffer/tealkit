import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:yaml/yaml.dart';

import '../config/env_loader.dart';
import '../config/global_config.dart';
import '../config/llm_config_manager.dart';
import '../formatters/terminal_printer.dart';
import '../formatters/terminal_spinner.dart';
import 'builtin_mcp_servers.dart';
import 'mcp_manager_helper.dart';

/// Headless skill and prompt execution engine powered by `dart_mcp_core`.
class SkillRunner {
  final String llmConfigPath;
  final String toolsConfigPath;
  final bool verbose;

  SkillRunner({
    this.llmConfigPath = 'llm.yaml',
    this.toolsConfigPath = 'extern_mcp_tools.yaml',
    this.verbose = false,
  });

  /// Loads [LlmConfig] from [llmConfigPath] or named profile.
  LlmConfig loadLlmConfig({String? targetName}) {
    return LlmConfigManager.resolveConfig(
      nameOrPath: targetName,
      configPath: llmConfigPath,
    );
  }

  /// Loads external MCP server configurations from YAML file.
  List<McpServerConfig> loadMcpServers() {
    File file = GlobalConfigLocator.resolveConfigFile(toolsConfigPath);
    if (!file.existsSync()) {
      // Also check fallback mcp.yaml
      file = GlobalConfigLocator.resolveConfigFile('mcp.yaml');
      if (!file.existsSync()) return [];
    }

    try {
      final raw = file.readAsStringSync();
      final resolved = EnvLoader.substitute(raw, file.parent);
      final yaml = loadYaml(resolved) as YamlMap?;
      final serversList = yaml?['servers'] as YamlList?;
      if (serversList == null) return [];

      return serversList.whereType<YamlMap>().map((s) {
        final localEnv = s['env'] as YamlMap?;
        final name = (s['name'] as String?) ?? 'Unnamed';
        final id = (s['id'] as String?) ?? 'mcp_${serversList.indexOf(s)}';
        var localType = (s['local_type'] as String?)?.toLowerCase();
        var installMethod = (s['local_install_method'] as String?)?.toLowerCase();
        var pkg = (s['local_package'] as String?) ?? (s['packageName'] as String?) ?? '';
        var customCmd = (s['custom_launch_command'] as String?) ?? (s['customLaunchCommand'] as String?);

        final url = (s['url'] as String?) ?? (s['server_url'] as String?) ?? '';
        final isLocal = (s['is_local'] as bool?) ??
            !(url.trim().startsWith('http://') || url.trim().startsWith('https://'));
        final mcpEndpoint = (s['mcp_endpoint'] as String?) ?? '/mcp';
        final apiKey = (s['api_key'] as String?) ?? (s['apiKey'] as String?);
        final apiPassword = (s['api_password'] as String?) ?? (s['apiPassword'] as String?);

        // Fallback resolution if YAML has empty/missing package name for local server
        if (isLocal && pkg.trim().isEmpty) {
          if (name.contains('filesystem')) {
            pkg = '@modelcontextprotocol/server-filesystem';
            localType ??= 'nodejs';
            installMethod ??= 'npx';
          } else if (name.contains('fetch')) {
            pkg = 'mcp-server-fetch';
            localType ??= 'python';
            installMethod ??= 'uvx';
          } else if (name.contains('github')) {
            pkg = '@modelcontextprotocol/server-github';
            localType ??= 'nodejs';
            installMethod ??= 'npx';
          } else if (name.contains('puppeteer')) {
            pkg = '@modelcontextprotocol/server-puppeteer';
            localType ??= 'nodejs';
            installMethod ??= 'npx';
          } else if (name.contains('matplotlib')) {
            pkg = 'matplotlib';
            localType ??= 'python';
            installMethod ??= 'uvx';
          } else {
            pkg = name;
          }
        }

        // Infer install method if missing (for local servers)
        if (isLocal) {
          if (installMethod == null || installMethod.isEmpty) {
            if (localType == 'python') {
              installMethod = 'uvx';
            } else {
              installMethod = 'npx';
            }
          }
          if (installMethod == 'npm') installMethod = 'npx';

          // Ensure Windows uses npx.cmd for custom commands or launches
          if (customCmd != null && Platform.isWindows) {
            if (customCmd.startsWith('npx ')) {
              customCmd = 'npx.cmd ${customCmd.substring(4)}';
            }
          }

          // Normalize uvx fetch commands to ensure pydantic<2.10 and mcp<1.3.0 are used
          final isFetchPkg = pkg == 'mcp-server-fetch' || pkg.contains('fetch') || name.contains('fetch');
          if (customCmd != null &&
              customCmd.startsWith('uvx') &&
              (isFetchPkg || customCmd.contains('fetch')) &&
              !customCmd.contains('--with')) {
            customCmd = customCmd.replaceFirst(
              'uvx ',
              'uvx --with "pydantic<2.10" --with "mcp<1.3.0" ',
            );
          }

          // If customLaunchCommand is not provided, generate a sensible default
          if (customCmd == null || customCmd.trim().isEmpty) {
            if (installMethod == 'npx') {
              final npxExe = Platform.isWindows ? 'npx.cmd' : 'npx';
              final extra = pkg.contains('server-filesystem') ? ' .' : '';
              customCmd = '$npxExe -y $pkg$extra';
            } else if (installMethod == 'uvx') {
              final withFlags = isFetchPkg ? '--with "pydantic<2.10" --with "mcp<1.3.0" ' : '';
              customCmd = 'uvx $withFlags$pkg';
            }
          }
        }

        return McpServerConfig(
          id: id,
          name: name,
          url: url,
          mcpEndpoint: mcpEndpoint,
          apiKey: apiKey,
          apiPassword: apiPassword,
          isLocal: isLocal,
          localType: localType,
          localInstallMethod: installMethod,
          localPackage: pkg,
          localCommand: s['local_command'] as String?,
          customLaunchCommand: customCmd,
          enabled: s['enabled'] as bool? ?? true,
          localEnvVars: localEnv?.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          ),
        );
      }).toList();
    } catch (e) {
      if (verbose) stderr.writeln('Warning: Could not parse $toolsConfigPath: $e');
      return [];
    }
  }

  /// Connects active MCP servers and registers them with a [MultiMCPManager].
  Future<MultiMCPManager> connectMcpServers(
    List<McpServerConfig> servers, {
    bool silent = false,
  }) async {
    final mcpManager = MultiMCPManager();
    final activeServers = servers.where((s) => s.enabled).toList();

    void out(String msg, {bool newline = true}) {
      if (silent) {
        if (newline) {
          stderr.writeln(msg);
        } else {
          stderr.write(msg);
        }
      } else {
        if (newline) {
          stdout.writeln(msg);
        } else {
          stdout.write(msg);
        }
      }
    }

    if (activeServers.isEmpty) {
      if (!silent) out(TerminalPrinter.dim('No enabled MCP servers configured in mcp.yaml.'));
      return mcpManager;
    }

    if (!silent) out(TerminalPrinter.bold('Connecting to ${activeServers.length} configured MCP server(s)...'));

    Set<String>? cachedUvTools;
    try {
      cachedUvTools = await McpManagerHelper.getInstalledUvTools();
    } catch (_) {}

    for (int i = 0; i < activeServers.length; i++) {
      final server = activeServers[i];
      final typeLabel = server.isLocal ? 'stdio' : 'remote';
      final label = '[${i + 1}/${activeServers.length}] ${server.name} ($typeLabel)';

      // Auto-install missing local MCP server at startup
      if (server.isLocal) {
        final isInstalled = await McpManagerHelper.isServerInstalled(
          server,
          cachedUvTools: cachedUvTools,
        );
        if (!isInstalled) {
          out(newline: false, '  → $label: missing! Auto-installing... ');
          final installRes = await McpManagerHelper.installServer(
            server,
            onProgress: (msg) {
              if (verbose) stderr.writeln('\n      [AutoInstall:${server.name}] $msg');
            },
          );
          if (installRes.success) {
            out(TerminalPrinter.green('✔ installed'));
            try {
              cachedUvTools = await McpManagerHelper.getInstalledUvTools();
            } catch (_) {}
          } else {
            out(TerminalPrinter.yellow('✘ install warning: ${installRes.message}'));
          }
        }
      }

      out(newline: false, '  → $label: connecting... ');

      try {
        final MCPClient client;
        if (server.isLocal) {
          client = LocalMCPClient(
            server,
            logCallback: (msg, {bool isError = false}) {
              if (verbose) {
                stderr.writeln('\n      [LocalMCP:${server.name}] $msg');
              } else {
                final lower = msg.toLowerCase();
                if (lower.contains('download') ||
                    lower.contains('install') ||
                    lower.contains('resolv') ||
                    lower.contains('pull') ||
                    lower.contains('fetch')) {
                  out(newline: false, '\n      ($msg)... ');
                }
              }
            },
          );
        } else {
          client = MCPClient(
            server.url,
            mcpEndpoint: server.mcpEndpoint,
            bearerToken: server.apiKey,
            apiPassword: server.apiPassword,
            logCallback: (msg, {bool isError = false}) {
              if (verbose) {
                stderr.writeln('\n      [RemoteMCP:${server.name}] $msg');
              }
            },
          );
        }

        final clientDef = MCPClientDef(
          name: server.id,
          client: client,
          displayName: server.name,
        );
        mcpManager.registerClient(clientDef);

        await client.connect().timeout(
          const Duration(seconds: 25),
          onTimeout: () {
            throw TimeoutException('Timed out after 25s');
          },
        );

        final count = client.availableTools.length;
        if (count > 0) {
          out(TerminalPrinter.green('✔ connected ($count tool${count > 1 ? "s" : ""})'));
        } else {
          out(TerminalPrinter.yellow('✔ connected (0 tools reported)'));
        }
      } catch (e) {
        // Auto-install / repair fallback on failure
        bool recovered = false;
        if (server.isLocal) {
          try {
            out(newline: false, '\n      Connection failed. Attempting auto-install/repair for ${server.name}... ');
            final repairRes = await McpManagerHelper.installServer(server);
            if (repairRes.success) {
              final retryClient = LocalMCPClient(
                server,
                logCallback: (msg, {bool isError = false}) {
                  if (verbose) {
                    stderr.writeln('\n      [LocalMCP:${server.name}] $msg');
                  }
                },
              );
              await retryClient.connect().timeout(const Duration(seconds: 25));
              final retryDef = MCPClientDef(
                name: server.id,
                client: retryClient,
                displayName: server.name,
              );
              mcpManager.registerClient(retryDef);
              final count = retryClient.availableTools.length;
              out(TerminalPrinter.green('✔ auto-installed & connected ($count tool${count > 1 ? "s" : ""})'));
              recovered = true;
            }
          } catch (_) {}
        }

        if (!recovered) {
          out(TerminalPrinter.red('✘ failed'));
          out(TerminalPrinter.yellow('      $e'));
          if (!verbose) {
            out(TerminalPrinter.dim('      (Run with --verbose to view full subprocess logs)'));
          }
        }
      }
    }

    final totalTools = mcpManager.availableTools;
    if (totalTools.isNotEmpty) {
      out(TerminalPrinter.green('\n✔ Total tools available: ${totalTools.length} (${totalTools.map((t) => t.name).join(", ")})'));
    } else {
      out(TerminalPrinter.yellow('\nNo MCP tools currently available. Run with --verbose for detailed diagnostic logs.'));
    }

    return mcpManager;
  }

  /// Parses a `SKILL.md` file from path into a [SkillManifest].
  SkillManifest parseSkillFile(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw FileSystemException('Skill file not found', filePath);
    }
    final content = file.readAsStringSync();
    final importer = SkillImporter();
    return importer.parseSkillMd(content);
  }

  /// Executes prompts directly from a `SKILL.md` file.
  Future<void> runSkill({
    required String skillPath,
    int? stepIndex,
    Map<String, String> parameters = const {},
    bool dryRun = false,
  }) async {
    final manifest = parseSkillFile(skillPath);
    final llmConfig = loadLlmConfig();
    final localServers = loadMcpServers();

    TerminalPrinter.printBanner(
      'TealKit Skill Runner: ${manifest.name}',
      [
        'Version     : ${manifest.version}',
        'Description : ${manifest.description.isEmpty ? "N/A" : manifest.description}',
        'Steps       : ${manifest.promptSteps.length}',
        'LLM Model   : ${llmConfig.provider.displayName} / ${llmConfig.model}',
      ],
    );

    if (dryRun) {
      stdout.writeln(TerminalPrinter.bold('─── Dry Run Mode ───'));
      stdout.writeln('System Prompt:');
      stdout.writeln(manifest.systemPrompt.trim());
      stdout.writeln('');
      stdout.writeln('Prompt Steps (${manifest.promptSteps.length}):');
      for (int i = 0; i < manifest.promptSteps.length; i++) {
        final step = manifest.promptSteps[i];
        final interpolated = _applyParams(step.text, parameters);
        stdout.writeln(' [Step ${i + 1}] $interpolated');
        if (step.enabledToolNames != null) {
          stdout.writeln('   Enabled tools: ${step.enabledToolNames!.join(", ")}');
        }
      }
      stdout.writeln('');
      stdout.writeln('Configured MCP Servers (${localServers.length}):');
      for (final s in localServers) {
        stdout.writeln(' • ${s.name} (${s.isLocal ? "Local" : "Remote"})');
      }
      stdout.writeln('');
      return;
    }

    final mcpManager = await connectMcpServers(localServers);

    try {
      final availableTools = mcpManager.availableTools;
      if (availableTools.isNotEmpty && verbose) {
        stdout.writeln(
          TerminalPrinter.dim(
            'Available MCP Tools: ${availableTools.map((t) => t.name).join(", ")}',
          ),
        );
        stdout.writeln('');
      }

      // Determine steps to execute
      final stepsToRun = <({int index, SkillPromptStep step})>[];
      if (stepIndex != null) {
        if (stepIndex < 1 || stepIndex > manifest.promptSteps.length) {
          throw ArgumentError('Step index $stepIndex out of range (1..${manifest.promptSteps.length})');
        }
        stepsToRun.add((index: stepIndex, step: manifest.promptSteps[stepIndex - 1]));
      } else {
        for (int i = 0; i < manifest.promptSteps.length; i++) {
          stepsToRun.add((index: i + 1, step: manifest.promptSteps[i]));
        }
      }

      if (stepsToRun.isEmpty) {
        stdout.writeln(TerminalPrinter.yellow('No prompt steps defined in skill. Nothing to execute.'));
        return;
      }

      for (final item in stepsToRun) {
        final currentStep = item.step;
        final stepPrompt = _applyParams(currentStep.text, parameters);

        stdout.writeln(
          TerminalPrinter.bold(
            TerminalPrinter.cyan('▶ Executing Step ${item.index}/${manifest.promptSteps.length}:'),
          ),
        );
        stdout.writeln(TerminalPrinter.dim('  "$stepPrompt"'));
        stdout.writeln('');

        await _executeTurn(
          llmConfig: llmConfig,
          systemPrompt: manifest.systemPrompt,
          promptText: stepPrompt,
          mcpManager: mcpManager,
          enabledToolNames: currentStep.enabledToolNames,
        );
      }
    } finally {
      await mcpManager.disconnectAll();
      mcpManager.dispose();
    }
  }

  /// Executes a single ad-hoc prompt directly with MCP tools.
  Future<void> runPrompt({
    required String promptText,
    String? customSystemPrompt,
  }) async {
    final llmConfig = loadLlmConfig();
    final localServers = loadMcpServers();
    final mcpManager = await connectMcpServers(localServers);

    try {
      await _executeTurn(
        llmConfig: llmConfig,
        systemPrompt: customSystemPrompt ?? 'You are a helpful AI assistant with tool access.',
        promptText: promptText,
        mcpManager: mcpManager,
      );
    } finally {
      await mcpManager.disconnectAll();
      mcpManager.dispose();
    }
  }

  /// Single execution turn through McpAgentEngine.
  Future<void> _executeTurn({
    required LlmConfig llmConfig,
    required String systemPrompt,
    required String promptText,
    required MultiMCPManager mcpManager,
    List<String>? enabledToolNames,
  }) async {
    final allDartTools = [
      ...CodingTools.createAll(),
      ...BuiltinMcpServers.createAll(),
    ];

    final isWin = Platform.isWindows;
    final os = Platform.operatingSystem;
    final osNotice = isWin
        ? '\n\nHOST ENVIRONMENT: Windows (${Platform.operatingSystemVersion})\n'
          '• Shell commands executed with terminal_exec run under Windows (cmd.exe / PowerShell).\n'
          '• NEVER use Linux/POSIX-specific utilities ("head", "tail", "cat", "grep", "ls", "export") or bash pipelines.\n'
          '• Always use native tool arguments (e.g. `git log -n 20` instead of `| head`) or pure-Dart file tools (`fs_read_file`, `fs_find`).'
        : '\n\nHOST ENVIRONMENT: $os (${Platform.operatingSystemVersion})\n'
          '• Shell commands executed with terminal_exec run in a POSIX shell (/bin/sh).';

    final effectiveSystemPrompt = '$systemPrompt$osNotice'.trim();

    final agent = Agent(
      key: 'cli_runner_agent',
      name: 'CLI Runner Agent',
      llmConfig: llmConfig,
      systemPrompt: effectiveSystemPrompt,
      prompts: [
        SubPromptStep(
          text: promptText,
          enabledToolNames: enabledToolNames,
        ),
      ],
      dartTools: allDartTools,
      localServers: [],
    );

    final engine = McpAgentEngine();
    engine.setAgents([agent]);

    final spinner = TerminalProgress('Thinking...');
    spinner.start();

    try {
      final subscription = engine.agentEvents.listen((event) {
        switch (event) {
          case AgentLogEvent(:final message):
            if (verbose) {
              spinner.clear();
              stdout.writeln(TerminalPrinter.dim('[engine] $message'));
              spinner.start('Thinking...');
            }
          case AgentToolResultEvent(
            :final toolName,
            :final parameters,
            :final result,
          ):
            spinner.clear();
            TerminalPrinter.printToolCall(
              toolName: toolName,
              argumentsJson: _truncate(jsonEncode(parameters), 200),
              result: result,
            );
            spinner.start('Thinking...');
          case AgentAssistantResultEvent(:final response):
            spinner.clear();
            stdout.writeln('');
            stdout.writeln(TerminalPrinter.bold('─── Assistant ───'));
            stdout.writeln(response.trim());
            stdout.writeln('');
          case AgentErrorEvent(:final error):
            spinner.clear();
            stderr.writeln(TerminalPrinter.red('ERROR: $error'));
          case AgentFinalResultEvent():
            spinner.stop();
            break;
          case AgentUsageEvent():
            break;
          case AgentPlanEvent():
            break;
          case AgentContextCompressedEvent():
            break;
          case AgentMemoryRetrievedEvent():
            break;
          case AgentSubAgentStartedEvent():
            break;
          case AgentSubAgentProgressEvent():
            break;
          case AgentSubAgentCompletedEvent():
            break;
          case AgentSkillsChangedEvent():
            break;
          case AgentWorkflowMemoryEvent():
            break;
          case AgentSteerInjectedEvent():
            break;
          case AgentTextChunkEvent():
            spinner.clear();
            break;
        }
      });

      await engine.run(agent.key, mcpManager: mcpManager);
      spinner.stop();
      await Future.delayed(const Duration(milliseconds: 50));
      await subscription.cancel();
    } finally {
      spinner.stop();
      await engine.dispose();
    }
  }

  String _applyParams(String template, Map<String, String> parameters) {
    var result = template;
    for (final entry in parameters.entries) {
      result = result.replaceAll('\${${entry.key}}', entry.value);
      result = result.replaceAll('{{${entry.key}}}', entry.value);
    }
    return result;
  }

  String _truncate(String s, int maxLen) {
    if (s.length <= maxLen) return s;
    return '${s.substring(0, maxLen)}...';
  }
}
