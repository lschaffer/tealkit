import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:path/path.dart' as p;

import '../commands/code_command.dart';
import '../config/cli_config.dart';
import '../config/global_config.dart';
import '../config/llm_config_manager.dart';
import '../config/permission_settings.dart';
import '../config/server_config.dart';
import 'package:tealkit_api/tealkit_api.dart'
    hide
        ChatMessage,
        MCPTool,
        MCPToolResult,
        Agent,
        ChatRole,
        MessageType,
        MessageAttachment;
import '../engine/ask_user_question_tool.dart';
import '../engine/builtin_mcp_servers.dart';
import '../engine/checkpoint_manager.dart';
import '../engine/cli_attachment_helper.dart';
import '../engine/embedded/cli_embedded_llm_adapter.dart';
import '../engine/embedded/cli_embedded_model_manager.dart';
import '../engine/session_manager.dart';
import '../engine/skill_runner.dart';
import '../engine/subagent_helper.dart';
import '../engine/token_usage_tracker.dart';
import '../rag/rag_config.dart';
import '../rag/rag_service.dart';

/// Headless JSON-RPC / NDJSON engine for IDE plugins (VS Code, Antigravity).
///
/// Communicates over stdio:
/// - Inbound (`stdin`): Line-delimited JSON commands.
/// - Outbound (`stdout`): Line-delimited JSON events.
/// - Diagnostics (`stderr`): Log and error messages.
class TealKitRpcEngine {
  final String workspaceDir;
  final String? customConfigPath;
  final String? customInstructionsPath;
  final String llmPath;
  final String? initialLlmName;
  final String toolsPath;
  CodingMode currentMode;
  final String? saveSessionPath;
  final String? loadSessionPath;
  final bool continueSession;
  final bool autoSaveSession;

  McpAgentEngine? _activeEngine;
  bool _isTurnActive = false;
  final Map<String, Completer<bool>> _pendingPermissions = {};
  final Map<String, Completer<Map<String, String>?>> _pendingQuestions = {};
  final Map<
    String,
    ({String rawTool, String effectiveTool, ToolRiskLevel risk})
  >
  _pendingPermissionMeta = {};
  final Set<String> _alwaysApprovedTools = {};
  final Set<String> _attachedSkills = {};
  final List<AllowedFolder> _extraWorkspaceDirs = [];
  late final TurnCheckpointManager _checkpoints = TurnCheckpointManager(
    workspaceDir: workspaceDir,
  );
  int _sessionTurnCounter = 0;
  String _activeSessionId = 'session_${DateTime.now().millisecondsSinceEpoch}';
  DateTime _activeSessionCreatedAt = DateTime.now();
  String _activeSessionTitle = 'TealKit Coding Session';
  String? _activeSessionFilePath;
  int _activeSessionMessageCount = 0;

  TealKitRpcEngine({
    required this.workspaceDir,
    this.customConfigPath,
    this.customInstructionsPath,
    this.llmPath = 'llm.yaml',
    this.initialLlmName,
    this.toolsPath = 'extern_mcp_tools.yaml',
    this.currentMode = CodingMode.code,
    this.saveSessionPath,
    this.loadSessionPath,
    this.continueSession = false,
    this.autoSaveSession = true,
  });

  void _sendEvent(String eventName, Map<String, dynamic> data) {
    try {
      final payload = jsonEncode({
        'event': eventName,
        ...data,
      }, toEncodable: (nonEncodable) => nonEncodable.toString());
      stdout.writeln(payload);
    } catch (e) {
      stderr.writeln('[TealKit-RPC] Failed to encode event $eventName: $e');
    }
  }

  void _cancelPendingPermissions() {
    for (final completer in _pendingPermissions.values) {
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    }
    _pendingPermissions.clear();
    _pendingPermissionMeta.clear();
    for (final qCompleter in _pendingQuestions.values) {
      if (!qCompleter.isCompleted) {
        qCompleter.complete(null);
      }
    }
    _pendingQuestions.clear();
  }

  bool _isRagConfigured(CliConfig cfg) {
    return cfg.rag.enabled &&
        (cfg.rag.folderSources.isNotEmpty || cfg.rag.webSources.isNotEmpty);
  }

  ({
    String effectiveTool,
    ToolRiskLevel risk,
    Map<String, dynamic> effectiveParams,
  })
  _resolveEffectiveToolAndRisk(
    String toolName,
    Map<String, dynamic> parameters,
    ToolRiskLevel defaultRisk,
    List<McpLocalTool> dartTools,
  ) {
    if (toolName == 'mcp_list_tools') {
      return (
        effectiveTool: 'mcp_list_tools',
        risk: ToolRiskLevel.read,
        effectiveParams: parameters,
      );
    }

    String effectiveName = toolName;
    Map<String, dynamic> effectiveParams = parameters;
    if (toolName == 'mcp_call_tool') {
      final innerName = (parameters['tool_name'] ?? parameters['name'] ?? '')
          .toString()
          .trim();
      if (innerName.isNotEmpty) {
        effectiveName = innerName;
      }
      final innerArgs = parameters['arguments'];
      if (innerArgs is Map) {
        effectiveParams = Map<String, dynamic>.from(innerArgs);
      }
    }

    for (final t in dartTools) {
      if (t.name == effectiveName) {
        return (
          effectiveTool: effectiveName,
          risk: t.riskLevel,
          effectiveParams: effectiveParams,
        );
      }
    }

    const readTools = {
      'fs_read_file',
      'fs_list_dir',
      'fs_find',
      'fs_grep',
      'get_current_time',
      'get_timezone_info',
      'calculate',
      'sum_numbers',
      'search_documents',
      'get_document_content',
      'list_documents',
      'search_indexed_websites',
      'get_indexed_page',
      'list_indexed_pages',
      'rag_search',
      'recall_memory',
      'activate_skills',
      'deactivate_skills',
    };
    const writeTools = {
      'fs_write_file',
      'fs_replace_text',
      'fs_create_dir',
      'fs_move',
      'fs_delete',
      'store_memory',
      'create_mermaid_png',
    };
    const execTools = {
      'terminal_exec',
      'execute_command',
      'git_commit',
      'ssh_execute_command',
      'ssh_upload_file',
    };

    if (readTools.contains(effectiveName)) {
      return (
        effectiveTool: effectiveName,
        risk: ToolRiskLevel.read,
        effectiveParams: effectiveParams,
      );
    }
    if (writeTools.contains(effectiveName)) {
      return (
        effectiveTool: effectiveName,
        risk: ToolRiskLevel.write,
        effectiveParams: effectiveParams,
      );
    }
    if (execTools.contains(effectiveName)) {
      return (
        effectiveTool: effectiveName,
        risk: ToolRiskLevel.execute,
        effectiveParams: effectiveParams,
      );
    }

    return (
      effectiveTool: effectiveName,
      risk: defaultRisk,
      effectiveParams: effectiveParams,
    );
  }

  void _log(String message) {
    stderr.writeln('[TealKit-RPC] $message');
  }

  Future<void> run() async {
    _log('Initializing TealKit RPC engine for workspace: $workspaceDir');

    // 1. Load configurations
    final runner = SkillRunner(
      llmConfigPath: llmPath,
      toolsConfigPath: toolsPath,
      verbose: false,
    );

    final allProfiles = LlmConfigManager.loadAllProfiles(configPath: llmPath);
    NamedLlmProfile? activeProfile;
    if (initialLlmName != null && initialLlmName!.trim().isNotEmpty) {
      final q = initialLlmName!.trim().toLowerCase();
      for (final p in allProfiles) {
        if (p.name.toLowerCase() == q) {
          activeProfile = p;
          break;
        }
      }
    }
    activeProfile ??= allProfiles.isNotEmpty
        ? allProfiles.firstWhere(
            (p) => p.isDefault,
            orElse: () => allProfiles.first,
          )
        : null;
    String activeLlmName = activeProfile?.name ?? (initialLlmName ?? 'default');
    LlmConfig activeLlmConfig =
        activeProfile?.config ??
        runner.loadLlmConfig(targetName: initialLlmName);

    if (activeProfile != null &&
        activeProfile.config.provider == LlmProvider.embedded) {
      try {
        final filename = activeProfile.config.model;
        final manager = CliEmbeddedModelManager.instance;
        final isDownloaded = await manager.isModelDownloaded(filename);
        if (isDownloaded) {
          final file = await manager.getModelFile(filename);
          await CliEmbeddedLlmAdapter.instance.initialize(
            file.path,
            gpuLayers: activeProfile.gpuLayers ?? 0,
            contextSize: activeProfile.contextSize ?? 4096,
          );
          CliEmbeddedLlmAdapter.instance.registerWithMcpCore();
        }
      } catch (e) {
        _log('Embedded model initialization note: $e');
      }
    }

    var permissions = ToolPermissionSettings.load();
    var cliConfig = CliConfig.load();

    // 2. Initialize native tools bound to the workspace directory
    final builtinTools = BuiltinMcpServers.createAll();
    if (cliConfig.tempDir.trim().isNotEmpty) {
      try {
        Directory(cliConfig.tempDir.trim()).createSync(recursive: true);
      } catch (_) {}
    }
    final allDartTools = [
      ...CodingTools.createAll(
        workingDirectory: workspaceDir,
        shell: cliConfig.terminalShell,
      ),
      ...builtinTools,
    ];
    final dartTools = List<McpLocalTool>.from(allDartTools);

    // 3. Connect External MCP servers if configured
    var localServers = runner.loadMcpServers();
    var mcpManager = await runner.connectMcpServers(localServers, silent: true);
    var mcpTools = mcpManager.availableTools;

    final history = <ChatMessage>[];
    final episodicMemoryStore = EpisodicMemoryStore();
    _loadEpisodicMemoryFromDisk(workspaceDir, episodicMemoryStore);
    final usageTracker = TokenUsageTracker();

    // Load initial or most recent session if requested
    String? initialSessionToLoad = loadSessionPath;
    if (initialSessionToLoad == null && continueSession) {
      final lastFile = SessionManager.findLastSessionFile(
        workspaceDir: workspaceDir,
      );
      if (lastFile != null) {
        initialSessionToLoad = lastFile.path;
      }
    }
    if (initialSessionToLoad != null &&
        File(initialSessionToLoad).existsSync()) {
      try {
        final loaded = await SessionManager.loadSession(initialSessionToLoad);
        if (loaded.messages.isNotEmpty) {
          final trimResult = SessionManager.trimForReload(
            loaded.messages,
            maxMessages: cliConfig.maxReloadMessages,
          );
          history.addAll(trimResult.messages);
          _activeSessionId = loaded.id;
          _activeSessionCreatedAt = loaded.createdAt;
          _activeSessionTitle = loaded.title;
          // Preserve original full file on disk when trimmed; continuing saves to a new file.
          _activeSessionFilePath =
              trimResult.wasTrimmed ? null : initialSessionToLoad;
          _activeSessionMessageCount = trimResult.messages.length;
          _log(
            trimResult.wasTrimmed
                ? 'Fast-reloaded ${trimResult.keptHeadCount} initial + ${trimResult.keptTailCount} recent of ${loaded.messages.length} messages from $initialSessionToLoad (original file preserved)'
                : 'Restored session from $initialSessionToLoad (${history.length} messages)',
          );
        }
      } catch (e) {
        _log('Could not load initial session $initialSessionToLoad: $e');
      }
    }

    final resolvedLlmFile = GlobalConfigLocator.resolveConfigFile(llmPath);
    final resolvedMcpFile = GlobalConfigLocator.resolveConfigFile(toolsPath);

    // Send initial ready event
    _sendEvent('ready', {
      'version': '1.4.21',
      'workspace': workspaceDir,
      'mode': currentMode.name,
      'ragConfigured': _isRagConfigured(cliConfig),
      'model': activeLlmName,
      'provider': activeLlmConfig.provider.displayName,
      'modelId': activeLlmConfig.model,
      'toolsCount': dartTools.length + mcpTools.length,
      'llmConfigPath': resolvedLlmFile.path,
      'mcpConfigPath': resolvedMcpFile.path,
      'activeSkills': _attachedSkills.toList(),
      'sessionId': _activeSessionId,
      'sessionTitle': _activeSessionTitle,
      'sessionFilePath': _activeSessionFilePath,
      'isTurnActive': _isTurnActive,
      'history': _serializeHistoryForUi(history),
    });

    // 4. Listen on stdin for line-delimited JSON commands
    final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());

    await for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      Map<String, dynamic> request;
      try {
        request = jsonDecode(trimmed) as Map<String, dynamic>;
      } catch (e) {
        _sendEvent('error', {'message': 'Invalid JSON request: $e'});
        continue;
      }

      final action = request['action'] as String? ?? '';
      final requestId = request['id'] as String?;

      try {
        switch (action) {
          case 'ping':
            _sendEvent('pong', {
              'id': ?requestId,
              'time': DateTime.now().toIso8601String(),
            });

          case 'get_status':
            _sendEvent('status', {
              'id': ?requestId,
              'workspace': workspaceDir,
              'mode': currentMode.name,
              'ragConfigured': _isRagConfigured(cliConfig),
              'model': activeLlmName,
              'provider': activeLlmConfig.provider.displayName,
              'modelId': activeLlmConfig.model,
              'toolsCount': dartTools.length + mcpTools.length,
              'autoApproveRead': permissions.autoApproveRead,
              'autoApproveWrite': permissions.autoApproveWrite,
              'autoApproveExecute': permissions.autoApproveExecute,
              'autoApproveNetwork': permissions.autoApproveNetwork,
              'llmConfigPath': resolvedLlmFile.path,
              'mcpConfigPath': resolvedMcpFile.path,
            });

          case 'get_config':
            _sendEvent('config_data', {
              'id': ?requestId,
              'llmPath': resolvedLlmFile.path,
              'mcpPath': resolvedMcpFile.path,
              'llmContent': resolvedLlmFile.existsSync()
                  ? resolvedLlmFile.readAsStringSync()
                  : '',
              'mcpContent': resolvedMcpFile.existsSync()
                  ? resolvedMcpFile.readAsStringSync()
                  : '',
            });

          case 'reload_config':
            try {
              cliConfig = CliConfig.load();
              permissions = ToolPermissionSettings.load();
              for (final t in dartTools) {
                if (t is TerminalExecTool) {
                  t.shell = cliConfig.terminalShell;
                }
              }
              if (cliConfig.tempDir.trim().isNotEmpty) {
                try {
                  Directory(cliConfig.tempDir.trim()).createSync(recursive: true);
                } catch (_) {}
              }
              if (currentMode == CodingMode.rag &&
                  !_isRagConfigured(cliConfig)) {
                currentMode = CodingMode.code;
              }
              _sendEvent('config_reloaded', {
                'id': ?requestId,
                'compressionThreshold': cliConfig.contextCompressionThreshold,
                'maxToolIterations': cliConfig.maxToolIterations,
                'enablePlanning': cliConfig.enablePlanning,
                'compactTools': cliConfig.compactTools,
                'terminalShell': cliConfig.terminalShell,
                'tempDir': cliConfig.tempDir,
                'outsideWorkspaceAccess': cliConfig.outsideWorkspaceAccess,
                'allowedFolders': cliConfig.allowedFolders.map((f) => f.toMap()).toList(),
                'permissionRules': cliConfig.permissionRules.toMap(),
                'hooks': cliConfig.hooks.toMap(),
                'ragConfigured': _isRagConfigured(cliConfig),
                'mode': currentMode.name,
              });
            } catch (e) {
              _sendEvent('error', {
                'id': ?requestId,
                'message': 'Failed to reload config.yaml: $e',
              });
            }

          case 'reload_mcp':
            try {
              localServers = runner.loadMcpServers();
              mcpManager = await runner.connectMcpServers(
                localServers,
                silent: true,
              );
              mcpTools = mcpManager.availableTools;
              _sendEvent('status', {
                'id': ?requestId,
                'workspace': workspaceDir,
                'mode': currentMode.name,
                'model': activeLlmName,
                'provider': activeLlmConfig.provider.displayName,
                'modelId': activeLlmConfig.model,
                'toolsCount': dartTools.length + mcpTools.length,
                'autoApproveWrite': permissions.autoApproveWrite,
                'autoApproveExecute': permissions.autoApproveExecute,
                'llmConfigPath': resolvedLlmFile.path,
                'mcpConfigPath': resolvedMcpFile.path,
              });
            } catch (e) {
              _sendEvent('error', {
                'id': ?requestId,
                'message': 'Failed to reload MCP servers: $e',
              });
            }

          case 'save_llm_config':
            final content = request['content'] as String?;
            final targetPath =
                request['path'] as String? ?? resolvedLlmFile.path;
            if (content != null) {
              final f = File(targetPath);
              f.parent.createSync(recursive: true);
              f.writeAsStringSync(content);
              try {
                allProfiles.clear();
                allProfiles.addAll(
                  LlmConfigManager.loadAllProfiles(configPath: llmPath),
                );
              } catch (_) {}
              _sendEvent('llm_config_saved', {
                'id': ?requestId,
                'path': targetPath,
                'models': allProfiles
                    .map(
                      (p) => {
                        'name': p.name,
                        'provider': p.config.provider.displayName,
                        'model': p.config.model,
                        'isDefault': p.name == activeLlmName,
                      },
                    )
                    .toList(),
              });
            }

          case 'save_mcp_config':
            final content = request['content'] as String?;
            final targetPath =
                request['path'] as String? ?? resolvedMcpFile.path;
            if (content != null) {
              final f = File(targetPath);
              f.parent.createSync(recursive: true);
              f.writeAsStringSync(content);
              try {
                localServers = runner.loadMcpServers();
                mcpManager = await runner.connectMcpServers(
                  localServers,
                  silent: true,
                );
                mcpTools = mcpManager.availableTools;
              } catch (_) {}
              _sendEvent('mcp_config_saved', {
                'id': ?requestId,
                'path': targetPath,
                'toolsCount': dartTools.length + mcpTools.length,
              });
            }

          case 'list_models':
            var switchedToNewDefault = false;
            try {
              allProfiles.clear();
              allProfiles.addAll(
                LlmConfigManager.loadAllProfiles(configPath: llmPath),
              );
              NamedLlmProfile? matched;
              for (final p in allProfiles) {
                if (p.name == activeLlmName) {
                  matched = p;
                  break;
                }
              }
              if (matched != null) {
                activeLlmConfig = matched.config;
              } else if (allProfiles.isNotEmpty) {
                final def = allProfiles.firstWhere(
                  (p) => p.isDefault,
                  orElse: () => allProfiles.first,
                );
                activeLlmName = def.name;
                activeLlmConfig = def.config;
                switchedToNewDefault = true;
              }
            } catch (_) {}

            final profilesList = await Future.wait(
              allProfiles.map((p) async {
                final isCurrent = (p.name == activeLlmName);
                final rates = await TokenUsageTracker.getRatesAsync(p.config);
                final badgeParts = <String>[];
                if (rates?.contextWindow != null) {
                  badgeParts.add(
                    TokenUsageTracker.formatContextWindow(rates!.contextWindow),
                  );
                }
                if (rates != null &&
                    rates.inputPerM == 0.0 &&
                    rates.outputPerM == 0.0) {
                  badgeParts.add('Free');
                } else if (rates != null &&
                    (rates.inputPerM > 0 || rates.outputPerM > 0)) {
                  badgeParts.add(
                    '\$${rates.inputPerM.toStringAsFixed(2)}/\$${rates.outputPerM.toStringAsFixed(2)}',
                  );
                }
                final ctxAndPricing = badgeParts.isNotEmpty
                    ? badgeParts.join(' \u2022 ')
                    : null;

                return {
                  'name': p.name,
                  'provider': p.config.provider.displayName,
                  'model': p.config.model,
                  'baseUrl': p.config.baseUrl,
                  'isDefault': isCurrent,
                  'temperature': p.config.temperature,
                  'maxTokens': p.config.maxTokens,
                  'timeoutSeconds': p.config.timeoutSeconds,
                  'contextWindow': rates?.contextWindow != null
                      ? TokenUsageTracker.formatContextWindow(
                          rates!.contextWindow,
                        )
                      : null,
                  'pricing':
                      (rates != null &&
                          rates.inputPerM == 0.0 &&
                          rates.outputPerM == 0.0)
                      ? 'Free'
                      : (rates != null
                            ? '\$${rates.inputPerM.toStringAsFixed(2)}/\$${rates.outputPerM.toStringAsFixed(2)}'
                            : null),
                  'ctxAndPricing': ctxAndPricing,
                };
              }),
            );
            _sendEvent('models', {'id': ?requestId, 'models': profilesList});
            if (switchedToNewDefault) {
              _sendEvent('model_changed', {
                'id': ?requestId,
                'profile': activeLlmName,
                'model': activeLlmName,
                'modelId': activeLlmConfig.model,
                'provider': activeLlmConfig.provider.displayName,
              });
            }

          case 'set_model':
            final profileName =
                (request['model'] as String? ??
                        request['profile'] as String? ??
                        '')
                    .trim();
            if (profileName.isEmpty) break;
            try {
              allProfiles.clear();
              allProfiles.addAll(
                LlmConfigManager.loadAllProfiles(configPath: llmPath),
              );
              final newConfig = runner.loadLlmConfig(targetName: profileName);
              activeLlmConfig = newConfig;
              activeLlmName = profileName;
              _sendEvent('model_changed', {
                'id': ?requestId,
                'profile': activeLlmName,
                'model': activeLlmName,
                'modelId': activeLlmConfig.model,
                'provider': activeLlmConfig.provider.displayName,
              });
            } catch (e) {
              _sendEvent('error', {
                'id': ?requestId,
                'message': 'Failed to switch model to $profileName: $e',
              });
            }

          case 'set_mode':
            final newModeStr = request['mode'] as String? ?? 'code';
            if (newModeStr == 'rag') {
              cliConfig = CliConfig.load();
              if (_isRagConfigured(cliConfig)) {
                currentMode = CodingMode.rag;
              } else {
                currentMode = CodingMode.code;
              }
            } else {
              currentMode = switch (newModeStr) {
                'architect' => CodingMode.architect,
                'ask' => CodingMode.ask,
                _ => CodingMode.code,
              };
            }
            _sendEvent('mode_changed', {
              'id': ?requestId,
              'mode': currentMode.name,
              'ragConfigured': _isRagConfigured(cliConfig),
            });

          case 'attach_skill':
            final skillName = (request['name'] ?? request['skill'])?.toString();
            if (skillName != null && skillName.isNotEmpty) {
              _attachedSkills.add(skillName);
              _sendEvent('skills_changed', {
                'id': ?requestId,
                'activeSkills': _attachedSkills.toList(),
                'attached': skillName,
              });
            }

          case 'detach_skill':
            final skillName = (request['name'] ?? request['skill'])?.toString();
            if (skillName != null) {
              _attachedSkills.remove(skillName);
              _sendEvent('skills_changed', {
                'id': ?requestId,
                'activeSkills': _attachedSkills.toList(),
                'detached': skillName,
              });
            }

          case 'list_skills':
            final skills = _discoverSkills(runner);
            for (final s in skills) {
              s['isAttached'] = _attachedSkills.contains(s['name']);
            }
            _sendEvent('skills', {
              'id': ?requestId,
              'skills': skills,
              'activeSkills': _attachedSkills.toList(),
            });

          case 'archive_memory':
            if (history.isNotEmpty) {
              final count = await _archiveMemorySnapshot(
                workspaceDir: workspaceDir,
                history: history,
              );
              _sendEvent('memory_archived', {
                'id': ?requestId,
                'turnCount': count,
                'timestamp': DateTime.now().toIso8601String(),
              });
            } else {
              _sendEvent('memory_archives', {
                'id': ?requestId,
                'archives': _listMemoryArchives(workspaceDir),
              });
            }

          case 'get_memory_archives':
            final archives = _listMemoryArchives(workspaceDir);
            _sendEvent('memory_archives', {
              'id': ?requestId,
              'archives': archives,
            });

          case 'get_server_config':
            final serverManager = ServerConfigManager();
            final profiles = serverManager.loadProfiles();
            final active = serverManager.getActiveProfile();
            _sendEvent('server_config', {
              'id': ?requestId,
              'configPath': serverManager.file.path,
              'activeProfile': active?.toMap(),
              'profiles': profiles.map((p) => p.toMap()).toList(),
            });

          case 'save_server_config':
            final profileMap = request['profile'] as Map<String, dynamic>?;
            if (profileMap != null) {
              final serverManager = ServerConfigManager();
              final newProfile = ServerProfile(
                name: profileMap['name'] as String? ?? 'Default',
                url: profileMap['url'] as String? ?? 'http://localhost:7771',
                apiKey:
                    profileMap['apiKey'] as String? ??
                    profileMap['api_key'] as String? ??
                    '',
                isActive:
                    profileMap['isActive'] as bool? ??
                    profileMap['is_active'] as bool? ??
                    true,
              );
              _saveServerProfile(serverManager, newProfile);
              final profiles = serverManager.loadProfiles();
              _sendEvent('server_config', {
                'id': ?requestId,
                'configPath': serverManager.file.path,
                'profiles': profiles.map((p) => p.toMap()).toList(),
              });
            }

          case 'list_workflows':
            try {
              final serverManager = ServerConfigManager();
              final profile = serverManager.getActiveProfile();
              if (profile == null) {
                _sendEvent('workflows', {
                  'id': ?requestId,
                  'workflows': [],
                  'error': 'No active server profile found in server.yaml',
                });
              } else {
                final client = ServerApiClient(
                  serverUrl: profile.url,
                  apiKey: profile.apiKey.isNotEmpty ? profile.apiKey : null,
                );
                final tasks = await client.getAllTasks();
                final wfList = tasks
                    .map(
                      (t) => {
                        'id': t.id,
                        'name': t.name,
                        'enabled': t.enabled,
                        'agentsCount': t.agents.length,
                        'internalMcps': t.internalMcps
                            .map((m) => m.mcpType)
                            .toList(),
                      },
                    )
                    .toList();
                _sendEvent('workflows', {
                  'id': ?requestId,
                  'workflows': wfList,
                  'serverUrl': profile.url,
                });
              }
            } catch (e) {
              _sendEvent('workflows', {
                'id': ?requestId,
                'workflows': [],
                'error': e.toString(),
              });
            }

          case 'run_workflow':
            try {
              final workflowId = (request['workflowId'] ?? request['id'])
                  ?.toString();
              if (workflowId == null) {
                _sendEvent('error', {
                  'id': ?requestId,
                  'message': 'Workflow ID required.',
                });
              } else {
                final serverManager = ServerConfigManager();
                final profile = serverManager.getActiveProfile();
                if (profile == null) {
                  throw StateError('No active server profile.');
                }
                final client = ServerApiClient(
                  serverUrl: profile.url,
                  apiKey: profile.apiKey.isNotEmpty ? profile.apiKey : null,
                );
                final runId = await client.runTask(workflowId);
                _sendEvent('workflow_run_started', {
                  'id': ?requestId,
                  'workflowId': workflowId,
                  'runId': runId,
                });
              }
            } catch (e) {
              _sendEvent('error', {
                'id': ?requestId,
                'message': 'Failed to run workflow: $e',
              });
            }

          case 'get_workflow_status':
            try {
              final workflowId = (request['workflowId'] ?? request['id'])
                  ?.toString();
              if (workflowId == null) {
                _sendEvent('error', {
                  'id': ?requestId,
                  'message': 'Workflow ID required.',
                });
              } else {
                final serverManager = ServerConfigManager();
                final profile = serverManager.getActiveProfile();
                if (profile == null) {
                  throw StateError('No active server profile.');
                }
                final client = ServerApiClient(
                  serverUrl: profile.url,
                  apiKey: profile.apiKey.isNotEmpty ? profile.apiKey : null,
                );
                final running = await client.getTaskRunStatus(workflowId);
                Map<String, dynamic>? latestLog;
                if (!running) {
                  try {
                    final logsResp =
                        await client.getTaskExecutionLogs(workflowId) ?? {};
                    final logsList =
                        logsResp['logs'] ??
                        logsResp['executions'] ??
                        logsResp['items'];
                    if (logsList is List &&
                        logsList.isNotEmpty &&
                        logsList.first is Map) {
                      latestLog = Map<String, dynamic>.from(
                        logsList.first as Map,
                      );
                    }
                  } catch (_) {}
                }
                _sendEvent('workflow_status', {
                  'id': ?requestId,
                  'workflowId': workflowId,
                  'running': running,
                  'latestLog': latestLog,
                });
              }
            } catch (e) {
              _sendEvent('workflow_status', {
                'id': ?requestId,
                'workflowId': (request['workflowId'] ?? request['id'])
                    ?.toString(),
                'running': false,
                'error': e.toString(),
              });
            }

          case 'get_workflow_logs':
            try {
              final workflowId = (request['workflowId'] ?? request['id'])
                  ?.toString();
              if (workflowId == null) {
                _sendEvent('error', {
                  'id': ?requestId,
                  'message': 'Workflow ID required.',
                });
              } else {
                final serverManager = ServerConfigManager();
                final profile = serverManager.getActiveProfile();
                if (profile == null) {
                  throw StateError('No active server profile.');
                }
                final client = ServerApiClient(
                  serverUrl: profile.url,
                  apiKey: profile.apiKey.isNotEmpty ? profile.apiKey : null,
                );
                Map<String, dynamic> logsResp = {};
                Map<String, dynamic> outputResp = {};
                bool running = false;
                try {
                  running = await client.getTaskRunStatus(workflowId);
                } catch (_) {}
                try {
                  logsResp =
                      await client.getTaskExecutionLogs(workflowId) ?? {};
                } catch (e) {
                  logsResp = {'error': e.toString()};
                }
                try {
                  outputResp = await client.getTaskOutput(workflowId) ?? {};
                } catch (e) {
                  outputResp = {'error': e.toString()};
                }
                _sendEvent('workflow_logs', {
                  'id': ?requestId,
                  'workflowId': workflowId,
                  'running': running,
                  'logs': logsResp,
                  'output': outputResp,
                });
              }
            } catch (e) {
              _sendEvent('workflow_logs', {
                'id': ?requestId,
                'workflowId': (request['workflowId'] ?? request['id'])
                    ?.toString(),
                'error': e.toString(),
              });
            }

          case 'cancel_workflow':
            try {
              final workflowId = (request['workflowId'] ?? request['id'])
                  ?.toString();
              if (workflowId != null) {
                final serverManager = ServerConfigManager();
                final profile = serverManager.getActiveProfile();
                if (profile != null) {
                  final client = ServerApiClient(
                    serverUrl: profile.url,
                    apiKey: profile.apiKey.isNotEmpty ? profile.apiKey : null,
                  );
                  await client.cancelTask(workflowId);
                  _sendEvent('workflow_status', {
                    'id': ?requestId,
                    'workflowId': workflowId,
                    'running': false,
                    'cancelled': true,
                  });
                }
              }
            } catch (e) {
              _sendEvent('error', {
                'id': ?requestId,
                'message': 'Failed to cancel workflow: $e',
              });
            }

          case 'list_mcp_tools':
            final toolsInfo = <Map<String, dynamic>>[];
            for (final t in dartTools) {
              toolsInfo.add({
                'name': t.name,
                'description': t.description,
                'isNative': true,
              });
            }
            for (final t in mcpTools) {
              toolsInfo.add({
                'name': t.name,
                'description': t.description,
                'isNative': false,
              });
            }
            _sendEvent('mcp_tools', {'id': ?requestId, 'tools': toolsInfo});

          case 'permission_response':
            final permReqId = (request['requestId'] ?? request['id'])
                ?.toString();
            final allowed =
                (request['allowed'] ?? request['approved']) as bool? ?? false;
            if (permReqId != null && _pendingQuestions.containsKey(permReqId)) {
              final qCompleter = _pendingQuestions.remove(permReqId)!;
              if (!allowed) {
                if (!qCompleter.isCompleted) qCompleter.complete(null);
              } else {
                final updatedInput = request['updatedInput'];
                final rawAnswers = (updatedInput is Map &&
                        updatedInput['answers'] is Map)
                    ? updatedInput['answers'] as Map
                    : (request['answers'] is Map ? request['answers'] as Map : null);
                final answers = <String, String>{};
                if (rawAnswers != null) {
                  rawAnswers.forEach((k, v) {
                    answers[k.toString()] = v?.toString() ?? '';
                  });
                }
                if (!qCompleter.isCompleted) qCompleter.complete(answers);
              }
              break;
            }
            final always = request['always'] as bool? ?? false;
            final meta = permReqId != null
                ? _pendingPermissionMeta[permReqId]
                : null;
            if (always && allowed) {
              final toolName =
                  (request['tool'] ??
                          request['toolName'] ??
                          meta?.effectiveTool ??
                          '')
                      .toString()
                      .trim();
              if (toolName.isNotEmpty) {
                _alwaysApprovedTools.add(toolName);
              }
              if (meta != null) {
                _alwaysApprovedTools.add(meta.rawTool);
                _alwaysApprovedTools.add(meta.effectiveTool);
              }
              final reqRiskStr = (request['risk'] ?? meta?.risk.name ?? '')
                  .toString()
                  .toLowerCase();
              final resolvedRisk = switch (reqRiskStr) {
                'read' => ToolRiskLevel.read,
                'write' => ToolRiskLevel.write,
                'network' => ToolRiskLevel.network,
                'delete' => ToolRiskLevel.delete,
                'execute' => ToolRiskLevel.execute,
                _ => _resolveEffectiveToolAndRisk(
                  toolName,
                  const {},
                  ToolRiskLevel.execute,
                  dartTools,
                ).risk,
              };
              switch (resolvedRisk) {
                case ToolRiskLevel.read:
                  permissions.autoApproveRead = true;
                case ToolRiskLevel.write:
                  permissions.autoApproveWrite = true;
                case ToolRiskLevel.delete:
                  permissions.autoApproveDelete = true;
                case ToolRiskLevel.execute:
                  permissions.autoApproveExecute = true;
                case ToolRiskLevel.network:
                  permissions.autoApproveNetwork = true;
              }
              permissions.save();
              try {
                // config.yaml synced via permissions.save()
              } catch (_) {}
              _sendEvent('permissions_updated', {
                'autoApproveRead': permissions.autoApproveRead,
                'autoApproveWrite': permissions.autoApproveWrite,
                'autoApproveDelete': permissions.autoApproveDelete,
                'autoApproveExecute': permissions.autoApproveExecute,
                'autoApproveNetwork': permissions.autoApproveNetwork,
              });
            }
            if (permReqId != null &&
                _pendingPermissions.containsKey(permReqId)) {
              _pendingPermissions[permReqId]!.complete(allowed);
              _pendingPermissions.remove(permReqId);
              _pendingPermissionMeta.remove(permReqId);
            } else if (_pendingPermissions.isNotEmpty) {
              final firstKey = _pendingPermissions.keys.first;
              _pendingPermissions[firstKey]!.complete(allowed);
              _pendingPermissions.remove(firstKey);
              _pendingPermissionMeta.remove(firstKey);
            }

          case 'set_permissions':
            final autoRead = request['autoApproveRead'] as bool?;
            final autoWrite = request['autoApproveWrite'] as bool?;
            final autoDelete = request['autoApproveDelete'] as bool?;
            final autoExec = request['autoApproveExecute'] as bool?;
            final autoNet = request['autoApproveNetwork'] as bool?;
            if (autoRead != null) permissions.autoApproveRead = autoRead;
            if (autoWrite != null) permissions.autoApproveWrite = autoWrite;
            if (autoDelete != null) permissions.autoApproveDelete = autoDelete;
            if (autoExec != null) permissions.autoApproveExecute = autoExec;
            if (autoNet != null) permissions.autoApproveNetwork = autoNet;
            permissions.save();
            _sendEvent('permissions_updated', {
              'id': ?requestId,
              'autoApproveRead': permissions.autoApproveRead,
              'autoApproveWrite': permissions.autoApproveWrite,
              'autoApproveDelete': permissions.autoApproveDelete,
              'autoApproveExecute': permissions.autoApproveExecute,
              'autoApproveNetwork': permissions.autoApproveNetwork,
            });

          case 'set_extra_workspace_dirs':
            final rawDirs = request['dirs'];
            _extraWorkspaceDirs.clear();
            if (rawDirs is List) {
              for (final d in rawDirs) {
                final s = d?.toString().trim() ?? '';
                if (s.isNotEmpty) {
                  _extraWorkspaceDirs.add(AllowedFolder(path: s, allowWrite: true));
                }
              }
            }
            _sendEvent('extra_workspace_dirs_updated', {
              'id': ?requestId,
              'dirs': _extraWorkspaceDirs.map((f) => f.path).toList(),
            });

          case 'list_checkpoints':
            _sendEvent('checkpoints_list', {
              'id': ?requestId,
              'checkpoints': _checkpoints.listCheckpoints().map((c) => c.toJson()).toList(),
            });

          case 'rewind_turn':
            final targetTurnId = request['turnId']?.toString().trim() ?? '';
            if (targetTurnId.isEmpty) {
              _sendEvent('error', {
                'id': ?requestId,
                'message': 'rewind_turn requires a non-empty turnId',
              });
              break;
            }
            if (_isTurnActive) {
              _cancelPendingPermissions();
              _activeEngine?.cancel('code_agent');
              await Future.delayed(const Duration(milliseconds: 100));
            }
            final rewindRes = _checkpoints.rewindToTurn(targetTurnId);
            if (rewindRes == null) {
              _sendEvent('error', {
                'id': ?requestId,
                'message': 'Checkpoint not found for turn: $targetTurnId',
              });
              break;
            }
            final targetHistoryLen = rewindRes.historyIndex.clamp(0, history.length);
            if (targetHistoryLen < history.length) {
              history.removeRange(targetHistoryLen, history.length);
            }
            if (autoSaveSession || cliConfig.autoSaveSession || saveSessionPath != null) {
              try {
                await _autoSaveActiveSession(
                  workspaceDir: workspaceDir,
                  history: history,
                  activeLlmName: activeLlmName,
                  activeLlmConfig: activeLlmConfig,
                  maxSessionFiles: cliConfig.maxSessionFiles,
                );
              } catch (_) {}
            }
            _sendEvent('turn_rewound', {
              'id': ?requestId,
              ...rewindRes.toJson(),
              'messages': _serializeHistoryForUi(history),
            });
            _sendEvent('checkpoints_list', {
              'checkpoints': _checkpoints.listCheckpoints().map((c) => c.toJson()).toList(),
            });

          case 'cancel':
            if (_isTurnActive) {
              _log('Cancelling active agent turn on request');
              _cancelPendingPermissions();
              _activeEngine?.cancel('code_agent');
              _sendEvent('cancelled', {'id': ?requestId});
            }

          case 'steer':
            final steerText =
                (request['text'] as String? ?? request['prompt'] as String? ?? '')
                    .trim();
            final steerContextFiles =
                (request['contextFiles'] as List?)
                    ?.map((e) => e.toString())
                    .where((e) => e.trim().isNotEmpty)
                    .toList() ??
                const <String>[];
            final fullSteerText = steerContextFiles.isNotEmpty
                ? '${steerContextFiles.map((f) => '@$f').join(' ')}\n\n$steerText'
                : steerText;
            if (fullSteerText.isEmpty) break;
            if (_isTurnActive && _activeEngine != null) {
              final accepted = _activeEngine!.injectUserMessage(
                'code_agent',
                fullSteerText,
              );
              if (accepted) {
                _log('Queued mid-turn steer message (${fullSteerText.length} chars)');
                _sendEvent('log', {
                  'id': ?requestId,
                  'message': '↪ Queued immediate follow-up for next agent step...',
                });
              }
            } else {
              _sendEvent('log', {
                'id': ?requestId,
                'message': 'Agent is idle — send as normal prompt.',
              });
            }

          case 'clear_session':
          case 'new_session':
            history.clear();
            _checkpoints.clearAll();
            _activeSessionId =
                'session_${DateTime.now().millisecondsSinceEpoch}';
            _activeSessionCreatedAt = DateTime.now();
            _activeSessionTitle = 'TealKit Coding Session';
            _activeSessionFilePath = null;
            _sendEvent('session_cleared', {
              'id': ?requestId,
              'sessionId': _activeSessionId,
            });

          case 'get_session_history':
            _sendEvent('session_loaded', {
              'id': ?requestId,
              'sessionId': _activeSessionId,
              'title': _activeSessionTitle,
              'filePath': _activeSessionFilePath,
              'isTurnActive': _isTurnActive,
              'messages': _serializeHistoryForUi(history),
            });

          case 'list_sessions':
            final sessions = await _listSavedSessions(workspaceDir);
            _sendEvent('sessions_list', {
              'id': ?requestId,
              'activeSessionId': _activeSessionId,
              'sessions': sessions,
            });

          case 'load_session':
            final targetPath = request['path'] as String?;
            if (targetPath != null && File(targetPath).existsSync()) {
              try {
                final loaded = await SessionManager.loadSession(targetPath);
                final trimResult = SessionManager.trimForReload(
                  loaded.messages,
                  maxMessages: cliConfig.maxReloadMessages,
                );
                history.clear();
                history.addAll(trimResult.messages);
                _activeSessionId = loaded.id;
                _activeSessionCreatedAt = loaded.createdAt;
                _activeSessionTitle = loaded.title;
                // Preserve original full file on disk when trimmed; continuing saves to a new file.
                _activeSessionFilePath =
                    trimResult.wasTrimmed ? null : targetPath;
                _activeSessionMessageCount = trimResult.messages.length;
                _sendEvent('session_loaded', {
                  'id': ?requestId,
                  'sessionId': _activeSessionId,
                  'title': _activeSessionTitle,
                  'filePath': targetPath,
                  'wasTrimmed': trimResult.wasTrimmed,
                  'originalCount': trimResult.originalCount,
                  'isTurnActive': _isTurnActive,
                  'messages': _serializeHistoryForUi(history),
                });
              } catch (e) {
                _sendEvent('error', {
                  'id': ?requestId,
                  'message': 'Failed to load session: $e',
                });
              }
            }

          case 'delete_session':
            final targetPath = request['path'] as String?;
            if (targetPath != null) {
              try {
                final f = File(targetPath);
                if (f.existsSync()) f.deleteSync();
                if (_activeSessionFilePath == targetPath) {
                  _activeSessionFilePath = null;
                }
              } catch (_) {}
              final sessions = await _listSavedSessions(workspaceDir);
              _sendEvent('sessions_list', {
                'id': ?requestId,
                'activeSessionId': _activeSessionId,
                'sessions': sessions,
              });
            }

          case 'prompt':
            final promptText =
                request['text'] as String? ??
                request['prompt'] as String? ??
                '';
            final contextFiles =
                (request['contextFiles'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                const <String>[];
            final rawImages = (request['images'] as List?) ?? const [];
            final rawAttachments =
                (request['attachments'] as List?) ?? const [];
            final overrideMode = request['mode'] as String?;
            if (overrideMode != null) {
              currentMode = switch (overrideMode) {
                'architect' => CodingMode.architect,
                'ask' => CodingMode.ask,
                'rag' =>
                  _isRagConfigured(cliConfig)
                      ? CodingMode.rag
                      : CodingMode.code,
                _ => CodingMode.code,
              };
            }

            final trimmedPrompt = promptText.trim();
            final turnId =
                requestId ?? 'turn_${DateTime.now().millisecondsSinceEpoch}';

            if (trimmedPrompt.startsWith('/reindex')) {
              _sendEvent('start', {'id': turnId, 'prompt': promptText});
              cliConfig = CliConfig.load();
              final ragService = RagService(cliConfig.rag);
              try {
                final res = await ragService.reindex(
                  onProgress: (current, total, status) {
                    _sendEvent('log', {
                      'id': turnId,
                      'message': 'Indexing [$current/$total] $status',
                    });
                  },
                );
                final stats = res['stats'] as Map<String, dynamic>;
                final msg =
                    '✔ **RAG Indexing completed in ${res['duration_seconds']}s**\n'
                    '- Evaluated: `${res['evaluated']}` | Updated: `${res['updated']}` | Unchanged: `${res['skipped']}` | New Chunks: `${res['new_chunks']}`\n'
                    '- Total Documents: `${stats['document_count']}` | Total Chunks: `${stats['chunk_count']}` | DB Size: `${stats['file_size_mb']} MB`';
                _sendEvent('chunk', {'id': turnId, 'text': msg});
                _sendEvent('done', {
                  'id': turnId,
                  'response': msg,
                  'usage': {
                    'promptTokens': 0,
                    'completionTokens': 0,
                    'totalTokens': 0,
                  },
                });
              } catch (e) {
                _sendEvent('error', {
                  'id': turnId,
                  'message': 'RAG indexing failed: $e',
                });
              } finally {
                ragService.dispose();
              }
              break;
            }

            if (trimmedPrompt == '/rag' || trimmedPrompt.startsWith('/rag ')) {
              _sendEvent('start', {'id': turnId, 'prompt': promptText});
              cliConfig = CliConfig.load();
              final parts = trimmedPrompt.split(RegExp(r'\s+'));
              final sub = parts.length > 1 ? parts[1].toLowerCase() : 'status';
              final ragService = RagService(cliConfig.rag);
              try {
                if (sub == 'search' && parts.length > 2) {
                  final query = parts.sublist(2).join(' ').trim();
                  final results = await ragService.search(
                    query,
                    limit: cliConfig.rag.maxChunks,
                  );
                  final sb = StringBuffer(
                    '### 📚 RAG Search Results for `"$query"`\n\n',
                  );
                  if (results.isEmpty) {
                    sb.writeln(
                      '_No matching chunks found in RAG index. Run `/reindex` after configuring folders/web URLs in Settings._',
                    );
                  } else {
                    for (int i = 0; i < results.length; i++) {
                      final r = results[i];
                      final scoreStr = (r.score * 100).toStringAsFixed(1);
                      final title = r.documentTitle ?? r.documentUri;
                      sb.writeln(
                        '**[${i + 1}] $title** (${r.matchType.toUpperCase()}, $scoreStr%, ${r.locationLabel})',
                      );
                      sb.writeln('- Source: `${r.terminalLocation}`');
                      final snippet = r.content.length > 280
                          ? '${r.content.substring(0, 280)}...'
                          : r.content;
                      sb.writeln('> ${snippet.replaceAll("\n", " ")}\n');
                    }
                  }
                  final outText = sb.toString();
                  _sendEvent('chunk', {'id': turnId, 'text': outText});
                  _sendEvent('done', {
                    'id': turnId,
                    'response': outText,
                    'usage': {
                      'promptTokens': 0,
                      'completionTokens': 0,
                      'totalTokens': 0,
                    },
                  });
                } else {
                  ragService.init();
                  final stats = ragService.database.getStats();
                  final outText =
                      '### 📚 Local RAG Status\n'
                      '- **Enabled**: `${cliConfig.rag.enabled}` (Configured: `${_isRagConfigured(cliConfig)}`)\n'
                      '- **Database**: `${stats['database_path']}` (`${stats['file_size_mb']} MB`)\n'
                      '- **Documents**: `${stats['document_count']}` | **Chunks**: `${stats['chunk_count']}` (Vectors: `${stats['vector_count']}`)\n'
                      '- **Search Mode**: `${cliConfig.rag.searchMode}` | **Embedder**: `${cliConfig.rag.embeddingProvider}`\n'
                      '- **Folder Sources**: `${cliConfig.rag.folderSources.isEmpty ? "(none)" : cliConfig.rag.folderSources.join(", ")}`\n'
                      '- **Web Sources**: `${cliConfig.rag.webSources.isEmpty ? "(none)" : cliConfig.rag.webSources.join(", ")}`\n\n'
                      '_Tip: Use `/reindex` to build/update the index or `/rag search <query>` to test retrieval._';
                  _sendEvent('chunk', {'id': turnId, 'text': outText});
                  _sendEvent('done', {
                    'id': turnId,
                    'response': outText,
                    'usage': {
                      'promptTokens': 0,
                      'completionTokens': 0,
                      'totalTokens': 0,
                    },
                  });
                }
              } catch (e) {
                _sendEvent('error', {'id': turnId, 'message': 'RAG error: $e'});
              } finally {
                ragService.dispose();
              }
              break;
            }

            if (trimmedPrompt == '/llm' ||
                trimmedPrompt == '/models' ||
                trimmedPrompt.startsWith('/llm:') ||
                (trimmedPrompt.startsWith('/llm ') &&
                    !trimmedPrompt.startsWith('/llm.yaml'))) {
              String? target;
              if (trimmedPrompt.startsWith('/llm:')) {
                target = trimmedPrompt.substring(5).trim();
              } else if (trimmedPrompt.startsWith('/llm ')) {
                target = trimmedPrompt.substring(5).trim();
              }

              if (target != null && target.isNotEmpty) {
                try {
                  final newConfig = runner.loadLlmConfig(targetName: target);
                  activeLlmConfig = newConfig;
                  activeLlmName = target;
                  final rates = await TokenUsageTracker.getRatesAsync(
                    activeLlmConfig,
                  );
                  final badgeParts = <String>[];
                  if (rates?.contextWindow != null) {
                    badgeParts.add(
                      TokenUsageTracker.formatContextWindow(
                        rates!.contextWindow,
                      ),
                    );
                  }
                  if (rates != null &&
                      rates.inputPerM == 0.0 &&
                      rates.outputPerM == 0.0) {
                    badgeParts.add('Free');
                  } else if (rates != null) {
                    badgeParts.add(
                      '\$${rates.inputPerM.toStringAsFixed(2)}/\$${rates.outputPerM.toStringAsFixed(2)}',
                    );
                  }
                  final badgeStr = badgeParts.isNotEmpty
                      ? ' [${badgeParts.join(' \u2022 ')}]'
                      : '';
                  final msg =
                      'Switched active LLM to: **$target** (${activeLlmConfig.provider.displayName} / ${activeLlmConfig.model})$badgeStr (temp: ${activeLlmConfig.temperature}, max_tokens: ${activeLlmConfig.maxTokens})';
                  _sendEvent('chunk', {'id': turnId, 'text': msg});
                  _sendEvent('done', {
                    'id': turnId,
                    'response': msg,
                    'usage': {
                      'promptTokens': 0,
                      'completionTokens': 0,
                      'totalTokens': 0,
                    },
                  });
                  _sendEvent('model_changed', {
                    'id': turnId,
                    'profile': activeLlmName,
                    'model': activeLlmName,
                    'modelId': activeLlmConfig.model,
                    'provider': activeLlmConfig.provider.displayName,
                  });
                } catch (e) {
                  _sendEvent('error', {
                    'id': turnId,
                    'message': 'Failed to switch model to $target: $e',
                  });
                }
                break;
              }

              final buffer = StringBuffer();
              buffer.writeln('### Configured LLM Profiles');
              buffer.writeln('```text');
              for (final p in allProfiles) {
                final isCurrent = (p.name == activeLlmName);
                final marker = isCurrent ? '* [ACTIVE]' : '          ';
                final rates = await TokenUsageTracker.getRatesAsync(p.config);
                final badgeParts = <String>[];
                if (rates?.contextWindow != null) {
                  badgeParts.add(
                    TokenUsageTracker.formatContextWindow(rates!.contextWindow),
                  );
                }
                if (rates != null &&
                    rates.inputPerM == 0.0 &&
                    rates.outputPerM == 0.0) {
                  badgeParts.add('Free');
                } else if (rates != null) {
                  badgeParts.add(
                    '\$${rates.inputPerM.toStringAsFixed(2)}/\$${rates.outputPerM.toStringAsFixed(2)}',
                  );
                }
                final badgeStr = badgeParts.isNotEmpty
                    ? ' [${badgeParts.join(' \u2022 ')}]'
                    : '';
                buffer.writeln(
                  '$marker ${p.name.padRight(16)} : ${p.config.provider.displayName} / ${p.config.model}$badgeStr (temp: ${p.config.temperature}, max_tokens: ${p.config.maxTokens})',
                );
              }
              buffer.writeln('```');
              buffer.writeln(
                '*Tip: Use `/llm <name>` or the dropdown selector to switch models.*',
              );
              final outText = buffer.toString();
              _sendEvent('chunk', {'id': turnId, 'text': outText});
              _sendEvent('done', {
                'id': turnId,
                'response': outText,
                'usage': {
                  'promptTokens': 0,
                  'completionTokens': 0,
                  'totalTokens': 0,
                },
              });
              break;
            }

            if (_isTurnActive) {
              _log(
                'Turn already active, cancelling previous turn before starting new prompt',
              );
              _cancelPendingPermissions();
              _activeEngine?.cancel('code_agent');
              await Future.delayed(const Duration(milliseconds: 150));
            }

            unawaited(
              _executePromptTurn(
                promptText: promptText,
                contextFiles: contextFiles,
                rawImages: rawImages,
                rawAttachments: rawAttachments,
                turnId:
                    requestId ??
                    'turn_${DateTime.now().millisecondsSinceEpoch}',
                runner: runner,
                activeLlmConfig: activeLlmConfig,
                activeLlmName: activeLlmName,
                allProfiles: allProfiles,
                dartTools: dartTools,
                localServers: localServers,
                mcpTools: mcpTools,
                history: history,
                episodicMemoryStore: episodicMemoryStore,
                usageTracker: usageTracker,
                cliConfig: cliConfig,
                permissions: permissions,
              ),
            );

          case 'exit':
            _log('Exiting RPC engine on request');
            exit(0);

          default:
            _sendEvent('error', {
              'id': ?requestId,
              'message': 'Unknown action: $action',
            });
        }
      } catch (e, stack) {
        _log('Error handling action $action: $e\n$stack');
        _sendEvent('error', {
          'id': ?requestId,
          'message': 'Internal error: $e',
        });
      }
    }
  }

  Future<void> _executePromptTurn({
    required String promptText,
    required List<String> contextFiles,
    List<dynamic> rawImages = const [],
    List<dynamic> rawAttachments = const [],
    required String turnId,
    required SkillRunner runner,
    required LlmConfig activeLlmConfig,
    required String activeLlmName,
    required List<NamedLlmProfile> allProfiles,
    required List<McpLocalTool> dartTools,
    required List<McpServerConfig> localServers,
    required List<MCPTool> mcpTools,
    required List<ChatMessage> history,
    required EpisodicMemoryStore episodicMemoryStore,
    required TokenUsageTracker usageTracker,
    required CliConfig cliConfig,
    required ToolPermissionSettings permissions,
  }) async {
    _sendEvent('start', {'id': turnId, 'prompt': promptText});

    // Always pick up latest edited credentials/profiles from llm.yaml before executing a turn
    try {
      allProfiles.clear();
      allProfiles.addAll(LlmConfigManager.loadAllProfiles(configPath: llmPath));
      if (allProfiles.isNotEmpty) {
        final current = allProfiles.cast<NamedLlmProfile?>().firstWhere(
          (p) => p!.name == activeLlmName,
          orElse: () => null,
        );
        if (current != null) {
          activeLlmConfig = current.config;
        } else {
          final def = allProfiles.firstWhere(
            (p) => p.isDefault,
            orElse: () => allProfiles.first,
          );
          activeLlmConfig = def.config;
        }
      }
    } catch (_) {}

    // Build effective prompt with staged attachments & @contextFiles
    final effectivePromptBuffer = StringBuffer();
    final stagedAttachments = <CliAttachment>[];
    final seenPaths = <String>{};

    Future<void> tryAddFileAttachment(String filePath) async {
      final trimmed = filePath.trim();
      if (trimmed.isEmpty) return;
      final absPath = p.normalize(
        p.isAbsolute(trimmed) ? trimmed : p.join(workspaceDir, trimmed),
      );
      if (!seenPaths.add(absPath.toLowerCase())) return;
      try {
        final att = await CliAttachmentHelper.fromFile(
          trimmed,
          workspaceDir: workspaceDir,
        );
        stagedAttachments.add(att);
      } catch (e) {
        _log('Attachment file note ($trimmed): $e');
      }
    }

    CliAttachment? tryDecodeInlineAttachment({
      required String rawData,
      String? name,
      String? mimeType,
    }) {
      var b64 = rawData.trim();
      var resolvedMime = (mimeType ?? '').trim();
      if (b64.startsWith('data:')) {
        final commaIdx = b64.indexOf(',');
        if (commaIdx > 0) {
          final header = b64.substring(5, commaIdx);
          final semiIdx = header.indexOf(';');
          final hdrMime = (semiIdx >= 0 ? header.substring(0, semiIdx) : header)
              .trim();
          if (hdrMime.isNotEmpty) resolvedMime = hdrMime;
          b64 = b64.substring(commaIdx + 1);
        }
      }
      if (b64.isEmpty) return null;
      try {
        final bytes = base64Decode(b64);
        if (resolvedMime.isEmpty) resolvedMime = 'image/png';
        final ext =
            resolvedMime.contains('jpeg') || resolvedMime.contains('jpg')
            ? '.jpg'
            : (resolvedMime.contains('webp') ? '.webp' : '.png');
        final fileName = (name != null && name.trim().isNotEmpty)
            ? name.trim()
            : 'pasted_${DateTime.now().millisecondsSinceEpoch}$ext';
        return CliAttachmentHelper.fromBytes(
          bytes: bytes,
          name: fileName,
          path: fileName,
          mimeType: resolvedMime,
        );
      } catch (e) {
        _log('Failed to decode inline attachment ($name): $e');
        return null;
      }
    }

    for (final item in rawAttachments) {
      if (item is String) {
        await tryAddFileAttachment(item);
      } else if (item is Map) {
        final map = Map<String, dynamic>.from(item);
        final itemPath = map['path']?.toString();
        final dataRaw = (map['dataBase64'] ?? map['dataUrl'] ?? map['base64'])
            ?.toString();
        final textContent = map['content']?.toString();
        final name = map['name']?.toString();
        final mimeType = map['mimeType']?.toString();

        if (itemPath != null &&
            itemPath.trim().isNotEmpty &&
            (dataRaw == null || dataRaw.trim().isEmpty)) {
          await tryAddFileAttachment(itemPath);
        } else if (dataRaw != null && dataRaw.trim().isNotEmpty) {
          final att = tryDecodeInlineAttachment(
            rawData: dataRaw,
            name: name,
            mimeType: mimeType,
          );
          if (att != null) stagedAttachments.add(att);
        } else if (textContent != null && textContent.isNotEmpty) {
          final bytes = utf8.encode(textContent);
          stagedAttachments.add(
            CliAttachmentHelper.fromBytes(
              bytes: Uint8List.fromList(bytes),
              name: (name != null && name.isNotEmpty) ? name : 'pasted.txt',
              path: itemPath ?? (name ?? 'pasted.txt'),
              mimeType: (mimeType != null && mimeType.isNotEmpty)
                  ? mimeType
                  : 'text/plain',
              textContent: textContent,
            ),
          );
        }
      }
    }

    for (final imgItem in rawImages) {
      if (imgItem is String) {
        if (imgItem.trim().startsWith('data:')) {
          final att = tryDecodeInlineAttachment(rawData: imgItem);
          if (att != null) stagedAttachments.add(att);
        } else {
          await tryAddFileAttachment(imgItem);
        }
      } else if (imgItem is Map) {
        final map = Map<String, dynamic>.from(imgItem);
        final itemPath = map['path']?.toString();
        final dataRaw = (map['dataBase64'] ?? map['dataUrl'] ?? map['base64'])
            ?.toString();
        if (dataRaw != null && dataRaw.trim().isNotEmpty) {
          final att = tryDecodeInlineAttachment(
            rawData: dataRaw,
            name: map['name']?.toString(),
            mimeType: map['mimeType']?.toString(),
          );
          if (att != null) stagedAttachments.add(att);
        } else if (itemPath != null && itemPath.trim().isNotEmpty) {
          await tryAddFileAttachment(itemPath);
        }
      }
    }

    for (final filePath in contextFiles) {
      await tryAddFileAttachment(filePath);
    }

    final messageAttachments = <MessageAttachment>[];
    if (stagedAttachments.isNotEmpty) {
      effectivePromptBuffer.writeln('User Attachments:');
      for (final att in stagedAttachments) {
        if (att.isImage) {
          effectivePromptBuffer.writeln(
            '- [Image Attachment: ${att.name}] (${att.mimeType}, ${att.sizeLabel})',
          );
          messageAttachments.add(att.toMessageAttachment());
        } else {
          const maxInlineChars = 120000;
          var content =
              att.extractedText ??
              '[Binary/unreadable file content: ${att.sizeLabel}]';
          if (content.length > maxInlineChars) {
            content =
                '${content.substring(0, maxInlineChars)}\n... [truncated after $maxInlineChars chars]';
          }
          effectivePromptBuffer.writeln('\n[Attached File: ${att.path}]');
          effectivePromptBuffer.writeln('--- CONTENT START ---');
          effectivePromptBuffer.writeln(content);
          effectivePromptBuffer.writeln('--- CONTENT END ---\n');
        }
      }
      effectivePromptBuffer.writeln('');
    }

    // Inject local RAG context only when in RAG mode (never block Architect/Code/Ask on RAG endpoints)
    if (currentMode == CodingMode.rag && _isRagConfigured(cliConfig)) {
      final ragService = RagService(cliConfig.rag);
      try {
        final ragContext = await ragService.buildPromptContext(promptText);
        if (ragContext != null && ragContext.isNotEmpty) {
          _sendEvent('log', {
            'id': turnId,
            'message':
                '📚 RAG: Retrieved relevant context from indexed documents',
          });
          effectivePromptBuffer.writeln(ragContext);
          effectivePromptBuffer.writeln('');
        }
      } catch (e) {
        _log('RAG retrieval note: $e');
      } finally {
        ragService.dispose();
      }
    }

    effectivePromptBuffer.write(promptText);
    final effectivePromptText = effectivePromptBuffer.toString();

    // Filter tools for ask/rag mode
    List<McpLocalTool> activeDartTools = dartTools;
    if (currentMode == CodingMode.rag) {
      const ragAllowedTools = {
        'rag_search',
        'web_search',
        'calculate',
        'sum_numbers',
        'get_current_time',
        'get_timezone_info',
      };
      activeDartTools = dartTools
          .where((t) => ragAllowedTools.contains(t.name))
          .toList();
    } else if (currentMode == CodingMode.ask) {
      activeDartTools = dartTools.where((t) {
        final isWriteOrExec =
            t.name == "fs_write_file" ||
            t.name == "fs_replace_text" ||
            t.name == "execute_command" ||
            t.name == "terminal_exec" ||
            t.name == "git_commit";
        return !isWriteOrExec;
      }).toList();
    }

    // Build subagents
    final subAgents = SubAgentHelper.buildSubAgents(
      allProfiles: allProfiles,
      activeProfileName: activeLlmName,
      configuredSubagents: cliConfig.subagents,
      availableTools: activeDartTools,
      localServers: localServers.where((s) => s.isLocal).toList(),
      remoteServers: localServers.where((s) => !s.isLocal).toList(),
    );
    final subAgentKeys = subAgents.map((a) => a.key).toList();

    // Build system prompt
    final userInstructions = _loadWorkspaceInstructions();
    final attachedSkillInstructions = StringBuffer();
    if (_attachedSkills.isNotEmpty) {
      final allDiscovered = _discoverSkills(runner);
      for (final s in allDiscovered) {
        if (_attachedSkills.contains(s['name'])) {
          final skillPath = s['path'] as String?;
          if (skillPath != null && File(skillPath).existsSync()) {
            try {
              final manifest = runner.parseSkillFile(skillPath);
              attachedSkillInstructions.writeln(
                '\n--- [Attached Skill: ${manifest.name}] ---',
              );
              if (manifest.systemPrompt.isNotEmpty) {
                attachedSkillInstructions.writeln(manifest.systemPrompt);
              }
            } catch (_) {}
          }
        }
      }
    }

    final combinedInstructions =
        userInstructions + attachedSkillInstructions.toString();
    final systemPrompt = _buildSystemPrompt(
      mode: currentMode,
      workspaceDir: workspaceDir,
      userInstructions: combinedInstructions,
      cliConfig: cliConfig,
    );

    final initialTurnMessages = <ChatMessage>[...history];
    if (messageAttachments.isNotEmpty) {
      initialTurnMessages.add(
        ChatMessage(
          id: 'turn_att_${DateTime.now().millisecondsSinceEpoch}',
          content: effectivePromptText,
          role: ChatRole.user,
          timestamp: DateTime.now(),
          attachments: messageAttachments,
        ),
      );
    }

    // In IDE / RPC mode, coding agents expose native workspace tools directly so models
    // can invoke fs_read_file, fs_list_dir, terminal_exec without mcp_call_tool wrapping.
    // Only enable progressive discovery if there are many external MCP tools (> 20) and progressive_tools is 'on'.
    final isProgressiveActive =
        mcpTools.length > 20 &&
        (cliConfig.progressiveTools.toLowerCase().trim() == 'on' ||
            cliConfig.progressiveTools.toLowerCase().trim() == 'true');

    final availableSkillNames = _discoverSkills(
      runner,
    ).map((s) => s['name'] as String).toList();
    final activateTool = ActivateSkillsTool(
      availableSkills: availableSkillNames,
      onActivate: (skills) async {
        _attachedSkills.addAll(skills);
        _sendEvent('skills_changed', {
          'id': turnId,
          'activeSkills': _attachedSkills.toList(),
          'activated': skills,
        });
        return 'Skills dynamically activated: ${skills.join(", ")}';
      },
    );
    final deactivateTool = DeactivateSkillsTool(
      onDeactivate: (skills) async {
        _attachedSkills.removeAll(skills);
        _sendEvent('skills_changed', {
          'id': turnId,
          'activeSkills': _attachedSkills.toList(),
          'deactivated': skills,
        });
        return 'Skills deactivated: ${skills.join(", ")}';
      },
    );

    final effectiveDartTools = List<McpLocalTool>.from(activeDartTools);
    if (cliConfig.rag.enabled && _isRagConfigured(cliConfig)) {
      effectiveDartTools.add(_RagSearchTool(cliConfig.rag));
    }
    effectiveDartTools.add(activateTool);
    effectiveDartTools.add(deactivateTool);
    effectiveDartTools.add(
      AskUserQuestionTool(
        onAsk: (questions) async {
          final qReqId =
              'ask_${DateTime.now().millisecondsSinceEpoch}_${questions.length}';
          final completer = Completer<Map<String, String>?>();
          _pendingQuestions[qReqId] = completer;
          _sendEvent('permission_request', {
            'requestId': qReqId,
            'id': qReqId,
            'tool': 'AskUserQuestion',
            'toolName': 'AskUserQuestion',
            'rawTool': 'ask_user_question',
            'parameters': {'questions': questions},
            'risk': 'read',
          });
          return await completer.future;
        },
      ),
    );

    _checkpoints.beginTurn(
      turnId: turnId,
      historyIndexBeforeTurn: history.length,
      promptText: promptText,
    );

    final agent = Agent(
      key: 'code_agent',
      name: 'Coding Assistant',
      llmConfig: activeLlmConfig,
      systemPrompt: systemPrompt,
      enablePlanning: cliConfig.enablePlanning,
      progressiveMcpDiscovery: isProgressiveActive,
      enableDelegation: true,
      subAgentKeys: subAgentKeys,
      contextCompressor: ContextCompressor(
        tokenThreshold: cliConfig.contextCompressionThreshold > 8000
            ? cliConfig.contextCompressionThreshold
            : (activeLlmConfig.isSlm ? 12000 : 64000),
        memoryStore: episodicMemoryStore,
      ),
      prompts: messageAttachments.isNotEmpty
          ? const [SubPromptStep(text: '')]
          : [SubPromptStep(text: effectivePromptText)],
      dartTools: effectiveDartTools,
      localServers: localServers.where((s) => s.isLocal).toList(),
      remoteServers: localServers.where((s) => !s.isLocal).toList(),
      initialMessages: initialTurnMessages,
      maxToolIterations: cliConfig.maxToolIterations > 0
          ? cliConfig.maxToolIterations
          : 100,
    );

    final engine = McpAgentEngine();
    engine.setAgents([agent, ...subAgents]);
    _activeEngine = engine;
    _isTurnActive = true;

    String finalResponse = '';
    bool receivedFinalResult = false;
    final liveTurnToolMessages = <ChatMessage>[];
    int liveToolCount = 0;
    final preWriteSnapshots = <String, String>{};
    ModelRateInfo? resolvedRates = TokenUsageTracker.getRates(activeLlmConfig);
    if (resolvedRates == null) {
      unawaited(
        TokenUsageTracker.getRatesAsync(activeLlmConfig)
            .then((rates) {
              resolvedRates = rates;
            })
            .catchError((_) {}),
      );
    }

    Map<String, dynamic>? buildWriteDiffPreview(
      String toolName,
      Map<String, dynamic> params,
    ) {
      if (toolName != 'fs_write_file' && toolName != 'fs_replace_text') {
        return null;
      }
      final targetPath = (params['path'] ?? params['file_path'])
          ?.toString()
          .trim();
      if (targetPath == null || targetPath.isEmpty) return null;
      final absPath = p.normalize(
        p.isAbsolute(targetPath)
            ? targetPath
            : p.join(workspaceDir, targetPath),
      );
      final f = File(absPath);
      final original = f.existsSync() ? f.readAsStringSync() : '';
      preWriteSnapshots[absPath.toLowerCase()] = original;

      String proposed = original;
      if (toolName == 'fs_write_file') {
        proposed = (params['content'] ?? '').toString();
      } else if (toolName == 'fs_replace_text') {
        final target =
            (params['target'] ?? params['old_text'] ?? params['search'])
                ?.toString();
        final replacement =
            (params['replacement'] ?? params['new_text'] ?? params['replace'])
                ?.toString();
        if (target != null && replacement != null && target.isNotEmpty) {
          final replaceAll = params['replace_all'] == true;
          proposed = replaceAll
              ? original.replaceAll(target, replacement)
              : original.replaceFirst(target, replacement);
        }
      }

      return {'path': targetPath, 'original': original, 'modified': proposed};
    }

    try {
      final subscription = engine.agentEvents.listen(
        (event) {
          try {
            switch (event) {
              case AgentLogEvent(:final message):
                if (message.startsWith('User prompt [') ||
                    message.contains('[Relevant Knowledge Base Documents]') ||
                    message.length > 200) {
                  final firstLine = message.split('\n').first.trim();
                  final summary = firstLine.startsWith('User prompt [')
                      ? 'Agent thinking...'
                      : (firstLine.length > 140
                            ? '${firstLine.substring(0, 140)}...'
                            : firstLine);
                  _sendEvent('log', {'id': turnId, 'message': summary});
                } else {
                  _sendEvent('log', {'id': turnId, 'message': message});
                }

              case AgentTextChunkEvent(:final chunk):
                finalResponse += chunk;
                _sendEvent('chunk', {'id': turnId, 'text': chunk});

              case AgentAssistantResultEvent(:final response):
                if (finalResponse.trim().isEmpty) {
                  finalResponse = response;
                  _sendEvent('chunk', {'id': turnId, 'text': response});
                }

              case AgentToolResultEvent(
                :final toolName,
                :final parameters,
                :final result,
              ):
                liveToolCount++;
                liveTurnToolMessages.add(
                  ChatMessage(
                    id: 'tool_${DateTime.now().microsecondsSinceEpoch}_$liveToolCount',
                    role: ChatRole.tool,
                    content: result,
                    toolName: toolName,
                    toolArguments: parameters,
                    timestamp: DateTime.now(),
                  ),
                );
                // Progressively checkpoint session every 5 tool calls so even a
                // mid-turn crash or context overflow preserves the session file.
                if (liveToolCount % 5 == 0 &&
                    (autoSaveSession ||
                        cliConfig.autoSaveSession ||
                        saveSessionPath != null)) {
                  final snapshot = <ChatMessage>[
                    ...history,
                    ChatMessage(
                      id: 'user_${turnId}_live',
                      role: ChatRole.user,
                      content: effectivePromptText,
                      timestamp: DateTime.now(),
                    ),
                    ...liveTurnToolMessages,
                  ];
                  unawaited(
                    _autoSaveActiveSession(
                      workspaceDir: workspaceDir,
                      history: snapshot,
                      activeLlmName: activeLlmName,
                      activeLlmConfig: activeLlmConfig,
                      maxSessionFiles: cliConfig.maxSessionFiles,
                    ).catchError((_) {}),
                  );
                }
                _sendEvent('tool_result', {
                  'id': turnId,
                  'tool': toolName,
                  'parameters': parameters,
                  'output': result,
                });

                // Fire PostToolUse lifecycle hooks if configured
                if (cliConfig.hooks.postToolUse.isNotEmpty) {
                  final hookTarget = AllowedFolder.extractPathFromArguments(
                    toolName,
                    parameters,
                  );
                  unawaited(
                    LifecycleHooksRunner.runHooks(
                      eventName: 'PostToolUse',
                      hooks: cliConfig.hooks.postToolUse,
                      toolName: toolName,
                      parameters: parameters,
                      workspaceDir: workspaceDir,
                      targetPath: hookTarget,
                    ).then((res) {
                      if (res.output.trim().isNotEmpty) {
                        _sendEvent('log', {
                          'id': turnId,
                          'message': '🪝 PostToolUse ($toolName): ${res.output.trim()}',
                        });
                      }
                    }).catchError((_) {}),
                  );
                }

                // Detect and emit diff events for file modifications
                if (toolName == 'fs_replace_text' ||
                    toolName == 'fs_write_file') {
                  final targetPath =
                      (parameters['path'] ?? parameters['file_path'])
                          ?.toString();
                  if (targetPath != null && targetPath.isNotEmpty) {
                    final absPath = p.normalize(
                      p.isAbsolute(targetPath)
                          ? targetPath
                          : p.join(workspaceDir, targetPath),
                    );
                    final f = File(absPath);
                    if (f.existsSync()) {
                      final original =
                          preWriteSnapshots.remove(absPath.toLowerCase()) ?? '';
                      _sendEvent('diff', {
                        'id': turnId,
                        'path': targetPath,
                        'original': original,
                        'modified': f.readAsStringSync(),
                      });
                    }
                  }
                }

              case AgentPlanEvent(:final plan):
                _syncPlanToTasksMd(plan);
                _sendEvent('plan', {
                  'id': turnId,
                  'plan': plan.toJson(),
                  'tasksFile': 'tasks.md',
                });

              case AgentSubAgentStartedEvent(:final subAgentKey, :final task):
                _sendEvent('subagent_start', {
                  'id': turnId,
                  'subagent': subAgentKey,
                  'task': task,
                });

              case AgentSubAgentCompletedEvent(:final subAgentKey):
                _sendEvent('subagent_done', {
                  'id': turnId,
                  'subagent': subAgentKey,
                });

              case AgentContextCompressedEvent(
                :final originalTokens,
                :final compressedTokens,
                :final compressedTurnCount,
              ):
                _saveEpisodicMemoryToDisk(workspaceDir, episodicMemoryStore);
                _persistCompressedEpisodesToMemoryDir(
                  workspaceDir,
                  episodicMemoryStore,
                );
                _sendEvent('context_compressed', {
                  'id': turnId,
                  'originalTokens': originalTokens,
                  'compressedTokens': compressedTokens,
                  'compressedTurnCount': compressedTurnCount,
                });
                _sendEvent('memory_archived', {
                  'periodic': false,
                  'compressed': true,
                  'turnCount': compressedTurnCount,
                  'timestamp': DateTime.now().toIso8601String(),
                });

              case AgentMemoryRetrievedEvent(
                :final archiveId,
                :final recalledTurnCount,
                :final query,
              ):
                _sendEvent('memory_retrieved', {
                  'id': turnId,
                  'archiveId': archiveId,
                  'recalledTurnCount': recalledTurnCount,
                  'query': query,
                });

              case AgentSteerInjectedEvent(:final message):
                _sendEvent('steer_injected', {
                  'id': turnId,
                  'message': message,
                });
                _sendEvent('log', {
                  'id': turnId,
                  'message': '↪ Injected follow-up prompt into active turn',
                });

              case AgentSkillsChangedEvent(:final activeSkills):
                _attachedSkills.clear();
                _attachedSkills.addAll(activeSkills);
                _sendEvent('skills_changed', {
                  'id': turnId,
                  'activeSkills': activeSkills,
                });

              case AgentUsageEvent(
                :final promptTokens,
                :final completionTokens,
              ):
                usageTracker.recordUsage(
                  prompt: promptTokens,
                  completion: completionTokens,
                );
                resolvedRates ??= TokenUsageTracker.getRates(activeLlmConfig);
                final estCost = usageTracker.calculateEstimatedCost(
                  activeLlmConfig,
                  rates: resolvedRates,
                );
                _sendEvent('usage', {
                  'id': turnId,
                  'promptTokens': promptTokens,
                  'completionTokens': completionTokens,
                  'sessionPromptTokens': usageTracker.promptTokens,
                  'sessionCompletionTokens': usageTracker.completionTokens,
                  'sessionTotalTokens': usageTracker.totalTokens,
                  'estimatedCostUsd': ?estCost,
                  if (resolvedRates != null)
                    'rateDescription': resolvedRates!.rateDescription,
                });

              case AgentErrorEvent(:final error):
                _sendEvent('error', {
                  'id': turnId,
                  'message': error.toString(),
                });

              case AgentFinalResultEvent(:final response, :final messages):
                receivedFinalResult = true;
                if (finalResponse.trim().isEmpty &&
                    response.trim().isNotEmpty) {
                  finalResponse = response;
                  _sendEvent('chunk', {'id': turnId, 'text': response});
                }
                history.clear();
                history.addAll(messages);

              default:
                break;
            }
          } catch (e) {
            _sendEvent('error', {'id': turnId, 'message': e.toString()});
          }
        },
        onError: (err) {
          _sendEvent('error', {'id': turnId, 'message': err.toString()});
        },
      );

      await engine.run(
        agent.key,
        onToolApproval:
            ({
              required String toolName,
              required Map<String, dynamic> parameters,
              required ToolRiskLevel riskLevel,
            }) async {
              final resolved = _resolveEffectiveToolAndRisk(
                toolName,
                parameters,
                riskLevel,
                effectiveDartTools,
              );
              final effectiveTool = resolved.effectiveTool;
              final effectiveRisk = resolved.risk;
              final effectiveParams = resolved.effectiveParams;

              // Enforce Allowed Workspace Folders (+ IDE multi-root folders), Temp Dir & Outside-Workspace policy
              final targetPath = AllowedFolder.extractPathFromArguments(
                effectiveTool,
                effectiveParams,
              );
              final isWriteOp = AllowedFolder.isWriteTool(effectiveTool) ||
                  effectiveRisk == ToolRiskLevel.write ||
                  effectiveRisk == ToolRiskLevel.delete;
              final combinedAllowedFolders = <AllowedFolder>[
                ...cliConfig.allowedFolders,
                ..._extraWorkspaceDirs,
              ];
              bool forceAskOutside = false;
              if (targetPath != null && targetPath.isNotEmpty) {
                final accessErr = AllowedFolder.validateAccess(
                  targetPath: targetPath,
                  allowedFolders: combinedAllowedFolders,
                  fallbackWorkspaceDir: workspaceDir,
                  isWrite: isWriteOp,
                  tempDir: cliConfig.tempDir,
                );
                if (accessErr != null) {
                  final isReadOnlyWriteDeny = accessErr.contains('Write Permission Denied');
                  final isStrictDeny = isReadOnlyWriteDeny ||
                      cliConfig.allowedFolders.isNotEmpty ||
                      cliConfig.outsideWorkspaceAccess == 'deny';
                  if (isStrictDeny) {
                    _sendEvent('log', {'id': turnId, 'message': accessErr});
                    return false;
                  }
                  if (cliConfig.outsideWorkspaceAccess != 'allow') {
                    forceAskOutside = true;
                  }
                }
              }

              // Granular per-command / per-path permission rules (deny > ask > allow)
              final ruleMatch = cliConfig.permissionRules.evaluate(
                effectiveTool,
                effectiveParams,
              );
              if (ruleMatch != null &&
                  ruleMatch.decision == PermissionRuleDecision.deny) {
                _sendEvent('log', {
                  'id': turnId,
                  'message':
                      '🚫 Blocked $effectiveTool by deny rule: ${ruleMatch.matchedRule}',
                });
                return false;
              }
              final forceAskByRule =
                  ruleMatch?.decision == PermissionRuleDecision.ask;
              final allowByRule =
                  ruleMatch?.decision == PermissionRuleDecision.allow;

              // Always capture pre-write snapshot (and proposed diff preview) before execution
              final diffPreview = buildWriteDiffPreview(
                effectiveTool,
                effectiveParams,
              );

              Future<bool> finalizeApproval(bool approved) async {
                if (!approved) return false;
                if (cliConfig.hooks.preToolUse.isNotEmpty) {
                  final hookRes = await LifecycleHooksRunner.runHooks(
                    eventName: 'PreToolUse',
                    hooks: cliConfig.hooks.preToolUse,
                    toolName: effectiveTool,
                    parameters: effectiveParams,
                    workspaceDir: workspaceDir,
                    targetPath: targetPath,
                  );
                  if (hookRes.output.trim().isNotEmpty) {
                    _sendEvent('log', {
                      'id': turnId,
                      'message': hookRes.blocked
                          ? '🪝 PreToolUse hook BLOCKED $effectiveTool: ${hookRes.output.trim()}'
                          : '🪝 PreToolUse ($effectiveTool): ${hookRes.output.trim()}',
                    });
                  }
                  if (hookRes.blocked) return false;
                }
                if (isWriteOp && targetPath != null && targetPath.isNotEmpty) {
                  _checkpoints.snapshotFileBeforeEdit(turnId, targetPath);
                }
                return true;
              }

              if (effectiveTool == 'ask_user_question') {
                return true;
              }

              if (!forceAskOutside &&
                  !forceAskByRule &&
                  (allowByRule ||
                      _alwaysApprovedTools.contains(toolName) ||
                      _alwaysApprovedTools.contains(effectiveTool))) {
                return await finalizeApproval(true);
              }

              final autoApproved = !forceAskOutside &&
                  !forceAskByRule &&
                  switch (effectiveRisk) {
                    ToolRiskLevel.read => permissions.autoApproveRead,
                    ToolRiskLevel.write => permissions.autoApproveWrite,
                    ToolRiskLevel.delete => permissions.autoApproveDelete,
                    ToolRiskLevel.execute => permissions.autoApproveExecute,
                    ToolRiskLevel.network => permissions.autoApproveNetwork,
                  };
              if (autoApproved) return await finalizeApproval(true);

              final permReqId =
                  'perm_${DateTime.now().millisecondsSinceEpoch}_$effectiveTool';
              final completer = Completer<bool>();
              _pendingPermissions[permReqId] = completer;
              _pendingPermissionMeta[permReqId] = (
                rawTool: toolName,
                effectiveTool: effectiveTool,
                risk: effectiveRisk,
              );
              _sendEvent('permission_request', {
                'requestId': permReqId,
                'id': permReqId,
                'tool': effectiveTool,
                'toolName': effectiveTool,
                'rawTool': toolName,
                'parameters': effectiveParams,
                'risk': effectiveRisk.name,
                'diff': ?diffPreview,
              });
              final userApproved = await completer.future;
              return await finalizeApproval(userApproved);
            },
      );

      // Allow any buffered broadcast events (e.g. AgentFinalResultEvent) to flush
      // before cancelling the subscription.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await subscription.cancel();

      if (finalResponse.trim().isEmpty) {
        for (final m in history.reversed) {
          if (m.role == ChatRole.assistant && m.content.trim().isNotEmpty) {
            finalResponse = m.content;
            _sendEvent('chunk', {'id': turnId, 'text': finalResponse});
            break;
          }
        }
      }

      resolvedRates ??= TokenUsageTracker.getRates(activeLlmConfig);
      final finalEstimatedCost = usageTracker.calculateEstimatedCost(
        activeLlmConfig,
        rates: resolvedRates,
      );

      final finalizedCheckpoint = _checkpoints.finalizeTurn(turnId);
      _sendEvent('done', {
        'id': turnId,
        'response': finalResponse,
        if (finalizedCheckpoint != null)
          'checkpoint': finalizedCheckpoint.toJson(),
        'usage': {
          'promptTokens': usageTracker.promptTokens,
          'completionTokens': usageTracker.completionTokens,
          'totalTokens': usageTracker.totalTokens,
          'estimatedCostUsd': ?finalEstimatedCost,
          if (resolvedRates != null)
            'rateDescription': resolvedRates!.rateDescription,
        },
      });
    } catch (e) {
      _sendEvent('error', {'id': turnId, 'message': e.toString()});
    } finally {
      _isTurnActive = false;
      _activeEngine = null;
      _cancelPendingPermissions();
      try {
        await engine.dispose();
      } catch (_) {}

      // Guarantee turn messages are captured in history even if AgentFinalResultEvent
      // was not emitted (e.g. context overflow, connection drop, or cancellation).
      if (!receivedFinalResult &&
          (effectivePromptText.trim().isNotEmpty ||
              liveTurnToolMessages.isNotEmpty ||
              finalResponse.trim().isNotEmpty)) {
        if (effectivePromptText.trim().isNotEmpty) {
          history.add(
            ChatMessage(
              id: 'user_${DateTime.now().microsecondsSinceEpoch}',
              role: ChatRole.user,
              content: effectivePromptText,
              timestamp: DateTime.now(),
            ),
          );
        }
        history.addAll(liveTurnToolMessages);
        if (finalResponse.trim().isNotEmpty) {
          history.add(
            ChatMessage(
              id: 'assistant_${DateTime.now().microsecondsSinceEpoch}',
              role: ChatRole.assistant,
              content: finalResponse,
              timestamp: DateTime.now(),
            ),
          );
        }
      }

      // Auto-save session transcript if enabled
      if (history.isNotEmpty &&
          (autoSaveSession ||
              cliConfig.autoSaveSession ||
              saveSessionPath != null)) {
        try {
          await _autoSaveActiveSession(
            workspaceDir: workspaceDir,
            history: history,
            activeLlmName: activeLlmName,
            activeLlmConfig: activeLlmConfig,
            maxSessionFiles: cliConfig.maxSessionFiles,
          );
        } catch (e) {
          _log('Session auto-save warning: $e');
        }
      }

      // Periodic episodic memory auto-archiving every 8 turns
      _sessionTurnCounter++;
      if (_sessionTurnCounter >= 8 && history.isNotEmpty) {
        _sessionTurnCounter = 0;
        try {
          await _archiveMemorySnapshot(
            workspaceDir: workspaceDir,
            history: history,
          );
          _sendEvent('memory_archived', {
            'periodic': true,
            'turnCount': history.length,
            'timestamp': DateTime.now().toIso8601String(),
          });
        } catch (_) {}
      }
    }
  }

  List<Map<String, dynamic>> _serializeHistoryForUi(List<ChatMessage> history) {
    final result = <Map<String, dynamic>>[];
    for (final m in history) {
      if (m.role == ChatRole.system) continue;
      result.add({
        'id': m.id,
        'role': m.role.name,
        'type': m.type.name,
        'content': m.content,
        'toolName': m.toolName,
        'toolArguments': m.toolArguments,
        'timestamp': m.timestamp.toIso8601String(),
      });
    }
    return result;
  }

  Future<void> _autoSaveActiveSession({
    required String workspaceDir,
    required List<ChatMessage> history,
    required String activeLlmName,
    required LlmConfig activeLlmConfig,
    int maxSessionFiles = 10,
  }) async {
    if (history.isEmpty) return;

    // Derive a clean session title from the first user prompt
    if (_activeSessionTitle == 'TealKit Coding Session') {
      for (final m in history) {
        if (m.role == ChatRole.user && m.content.trim().isNotEmpty) {
          var firstLine = m.content.trim().split('\n').first.trim();
          if (firstLine.startsWith('Active Context Files:')) {
            final parts = m.content.split('--- end ');
            firstLine = parts.last.split('\n').skip(1).join(' ').trim();
          }
          if (firstLine.length > 60) {
            firstLine = '${firstLine.substring(0, 57)}...';
          }
          if (firstLine.isNotEmpty) {
            _activeSessionTitle = firstLine;
          }
          break;
        }
      }
    }

    String targetPath;
    if (saveSessionPath != null && saveSessionPath!.trim().isNotEmpty) {
      targetPath = saveSessionPath!;
    } else if (_activeSessionFilePath != null &&
        _activeSessionFilePath!.isNotEmpty) {
      targetPath = _activeSessionFilePath!;
    } else {
      final sessionsDir = Directory(
        p.join(workspaceDir, '.tealkit', 'sessions'),
      );
      if (!sessionsDir.existsSync()) {
        sessionsDir.createSync(recursive: true);
      }
      targetPath = p.join(
        sessionsDir.path,
        'tealkitcoder_$_activeSessionId.json',
      );
      _activeSessionFilePath = targetPath;
    }

    final sessionData = SessionData(
      id: _activeSessionId,
      title: _activeSessionTitle,
      mode: currentMode.name,
      createdAt: _activeSessionCreatedAt,
      updatedAt: DateTime.now(),
      llmName: activeLlmName,
      llmProvider: activeLlmConfig.provider.displayName,
      llmModel: activeLlmConfig.model,
      messages: history,
    );

    // Shrink-protection guard: never overwrite a larger existing session file
    // (e.g. after a disconnect/restart with only 2 retry messages). Rotate to a
    // brand-new timestamped file so the previous session stays intact on disk.
    final existingFile = File(targetPath);
    if (existingFile.existsSync()) {
      try {
        final existingBytes = existingFile.lengthSync();
        final newBytes = utf8.encode(jsonEncode(sessionData.toJson())).length;
        final shrankDramatically =
            existingBytes > 4096 && newBytes < (existingBytes * 0.5);
        final messageCountDropped =
            _activeSessionMessageCount >= 6 &&
            history.length < (_activeSessionMessageCount ~/ 2);
        if (shrankDramatically || messageCountDropped) {
          _log(
            'Shrink-protection: rotating session file instead of overwriting '
            '$targetPath ($existingBytes B -> $newBytes B, '
            '$_activeSessionMessageCount -> ${history.length} msgs)',
          );
          final sessionsDir = Directory(
            p.join(workspaceDir, '.tealkit', 'sessions'),
          );
          if (!sessionsDir.existsSync()) {
            sessionsDir.createSync(recursive: true);
          }
          _activeSessionId =
              'session_${DateTime.now().millisecondsSinceEpoch}';
          _activeSessionCreatedAt = DateTime.now();
          targetPath = p.join(
            sessionsDir.path,
            'tealkitcoder_$_activeSessionId.json',
          );
          _activeSessionFilePath = targetPath;
        }
      } catch (_) {}
    }

    await SessionManager.saveSession(sessionData, targetPath);
    _activeSessionMessageCount = history.length;
    SessionManager.pruneOldSessionFiles(
      File(targetPath).parent.path,
      maxFiles: maxSessionFiles,
      activeFilePath: targetPath,
    );
    _sendEvent('session_saved', {
      'sessionId': _activeSessionId,
      'title': _activeSessionTitle,
      'path': targetPath,
      'turnCount': history.length,
      'updatedAt': sessionData.updatedAt.toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> _listSavedSessions(
    String workspaceDir,
  ) async {
    final searchDirs = <String>{
      p.join(workspaceDir, '.tealkit', 'sessions'),
      p.join(workspaceDir, 'sessions'),
    };
    final list = <Map<String, dynamic>>[];
    final seenPaths = <String>{};

    for (final dirPath in searchDirs) {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) continue;
      try {
        for (final entity in dir.listSync()) {
          if (entity is File) {
            final normPath = p.normalize(entity.path);
            if (!seenPaths.add(normPath)) continue;
            final ext = p.extension(normPath).toLowerCase();
            if (ext != '.json' && ext != '.md') continue;
            try {
              final session = await SessionManager.loadSession(normPath);
              if (session.messages.isEmpty) continue;
              list.add({
                'id': session.id,
                'title': session.title,
                'mode': session.mode,
                'llmName': session.llmName ?? '',
                'llmModel': session.llmModel ?? '',
                'createdAt': session.createdAt.toIso8601String(),
                'updatedAt': session.updatedAt.toIso8601String(),
                'turnCount': session.messages
                    .where(
                      (m) =>
                          m.role == ChatRole.user ||
                          m.role == ChatRole.assistant,
                    )
                    .length,
                'messageCount': session.messages.length,
                'path': normPath,
                'isCurrent':
                    _activeSessionFilePath != null &&
                    p.normalize(_activeSessionFilePath!) == normPath,
              });
            } catch (_) {}
          }
        }
      } catch (_) {}
    }

    list.sort(
      (a, b) => (b['updatedAt'] as String).compareTo(a['updatedAt'] as String),
    );
    return list;
  }

  static File _episodicMemoryFile(String workspaceDir) {
    return File(p.join(workspaceDir, '.tealkit', 'episodic_memory.json'));
  }

  static void _loadEpisodicMemoryFromDisk(
    String workspaceDir,
    EpisodicMemoryStore store,
  ) {
    try {
      final f = _episodicMemoryFile(workspaceDir);
      if (!f.existsSync()) return;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is Map<String, dynamic> && decoded['entries'] is List) {
        store.loadFromJsonList(decoded['entries'] as List, replace: true);
      } else if (decoded is List) {
        store.loadFromJsonList(decoded, replace: true);
      }
    } catch (_) {}
  }

  static void _saveEpisodicMemoryToDisk(
    String workspaceDir,
    EpisodicMemoryStore store,
  ) {
    try {
      final f = _episodicMemoryFile(workspaceDir);
      if (!f.parent.existsSync()) {
        f.parent.createSync(recursive: true);
      }
      f.writeAsStringSync(jsonEncode(store.toJson()));
    } catch (_) {}
  }

  /// Persists compressed episodic memory entries as individual `.json` files in
  /// `<workspace>/.tealkit/memory/` so the VS Code Memory tab and Desktop App
  /// immediately display compressed episodes alongside manual archives.
  static void _persistCompressedEpisodesToMemoryDir(
    String workspaceDir,
    EpisodicMemoryStore store,
  ) {
    try {
      final memoryDir = Directory(p.join(workspaceDir, '.tealkit', 'memory'));
      if (!memoryDir.existsSync()) {
        memoryDir.createSync(recursive: true);
      }
      for (final entry in store.entries) {
        final safeId = entry.archiveId.replaceAll(
          RegExp(r'[^a-zA-Z0-9_\-]'),
          '_',
        );
        final file = File(p.join(memoryDir.path, '$safeId.json'));
        if (file.existsSync()) continue;
        final payload = <String, dynamic>{
          ...entry.toJson(),
          'turnCount': entry.rawMessages.length,
          'turns': entry.rawMessages
              .map(
                (m) => {
                  'role': m.role.name,
                  'content': m.content,
                  'timestamp': m.timestamp.toIso8601String(),
                },
              )
              .toList(),
        };
        file.writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert(payload),
        );
      }
    } catch (_) {}
  }

  Future<int> _archiveMemorySnapshot({
    required String workspaceDir,
    required List<ChatMessage> history,
  }) async {
    if (history.isEmpty) return 0;
    final memoryDir = Directory(p.join(workspaceDir, '.tealkit', 'memory'));
    if (!memoryDir.existsSync()) memoryDir.createSync(recursive: true);

    final archiveId = 'mem_${DateTime.now().millisecondsSinceEpoch}';
    final archiveFile = File(p.join(memoryDir.path, '$archiveId.json'));

    final turnsData = history
        .map(
          (m) => {
            'role': m.role.name,
            'content': m.content,
            'timestamp': m.timestamp.toIso8601String(),
          },
        )
        .toList();

    archiveFile.writeAsStringSync(
      jsonEncode({
        'archiveId': archiveId,
        'timestamp': DateTime.now().toIso8601String(),
        'turnCount': history.length,
        'turns': turnsData,
      }),
    );

    return history.length;
  }

  List<Map<String, dynamic>> _listMemoryArchives(String workspaceDir) {
    final memoryDir = Directory(p.join(workspaceDir, '.tealkit', 'memory'));
    if (!memoryDir.existsSync()) return [];

    final list = <Map<String, dynamic>>[];
    for (final f in memoryDir.listSync()) {
      if (f is File && f.path.endsWith('.json')) {
        try {
          final data = jsonDecode(f.readAsStringSync());
          if (data is Map<String, dynamic>) {
            list.add({
              'archiveId':
                  data['archiveId'] ?? p.basenameWithoutExtension(f.path),
              'timestamp':
                  data['timestamp'] ?? f.lastModifiedSync().toIso8601String(),
              'turnCount':
                  data['turnCount'] ?? (data['turns'] as List?)?.length ?? 0,
              'path': f.path,
            });
          }
        } catch (_) {}
      }
    }
    list.sort(
      (a, b) => (b['timestamp'] as String).compareTo(a['timestamp'] as String),
    );
    return list;
  }

  void _saveServerProfile(ServerConfigManager manager, ServerProfile profile) {
    final profiles = manager.loadProfiles();
    final idx = profiles.indexWhere((p) => p.name == profile.name);
    if (idx >= 0) {
      profiles[idx] = profile;
    } else {
      profiles.add(profile);
    }
    if (profile.isActive) {
      for (int i = 0; i < profiles.length; i++) {
        if (profiles[i].name != profile.name) {
          profiles[i] = profiles[i].copyWith(isActive: false);
        }
      }
    }
    final sb = StringBuffer(
      '# TealKit CLI Server Connection Profiles\nservers:\n',
    );
    for (final p in profiles) {
      sb.writeln('  - name: "${p.name}"');
      sb.writeln('    url: "${p.url}"');
      sb.writeln('    api_key: "${p.apiKey}"');
      sb.writeln('    is_active: ${p.isActive}');
    }
    manager.file.writeAsStringSync(sb.toString());
  }

  List<Map<String, dynamic>> _discoverSkills(SkillRunner runner) {
    final searchDirs = [
      ...GlobalConfigLocator.resolveSkillDirectories().map((d) => d.path),
      p.join(workspaceDir, 'skills'),
      p.join(workspaceDir, '.tealkit', 'skills'),
    ];

    final skillFiles = <File>[];
    final seen = <String>{};

    for (final dirPath in searchDirs) {
      final dir = Directory(dirPath);
      if (dir.existsSync()) {
        for (final entity in dir.listSync(recursive: false)) {
          if (entity is File && entity.path.endsWith('.md')) {
            if (seen.add(entity.path)) {
              skillFiles.add(entity);
            }
          }
        }
      }
    }

    final result = <Map<String, dynamic>>[];
    final seenNames = <String>{};
    for (final file in skillFiles) {
      try {
        final manifest = runner.parseSkillFile(file.path);
        if (!seenNames.add(manifest.name)) continue;
        result.add({
          'name': manifest.name,
          'description': manifest.description,
          'version': manifest.version,
          'path': file.path,
          'steps': manifest.promptSteps.length,
          'tools': manifest.tools,
        });
      } catch (_) {}
    }
    return result;
  }

  void _syncPlanToTasksMd(PlanState plan) {
    if (plan.steps.isEmpty) return;
    try {
      final tasksFile = File(p.join(workspaceDir, 'tasks.md'));
      final sb = StringBuffer('# Project Tasks\n\n');
      for (final step in plan.steps) {
        final box = switch (step.status) {
          PlanStepStatus.completed => '[x]',
          PlanStepStatus.inProgress => '[-]',
          PlanStepStatus.cancelled => '[~]',
          PlanStepStatus.pending => '[ ]',
        };
        sb.writeln('- $box ${step.description}');
      }
      tasksFile.writeAsStringSync(sb.toString());
    } catch (e) {
      _log('Failed to sync plan to tasks.md: $e');
    }
  }

  String _loadWorkspaceInstructions() {
    if (customInstructionsPath != null &&
        File(customInstructionsPath!).existsSync()) {
      return File(customInstructionsPath!).readAsStringSync().trim();
    }
    final candidates = [
      p.join(workspaceDir, 'tealkit_agent.md'),
      p.join(workspaceDir, 'AGENTS.md'),
      p.join(workspaceDir, 'CLAUDE.md'),
      p.join(workspaceDir, '.tealkit', 'AGENTS.md'),
      p.join(workspaceDir, '.claude', 'CLAUDE.md'),
    ];
    final seen = <String>{};
    final parts = <String>[];
    for (final filePath in candidates) {
      final norm = p.normalize(filePath).toLowerCase();
      if (!seen.add(norm)) continue;
      final file = File(filePath);
      if (file.existsSync()) {
        try {
          final text = file.readAsStringSync().trim();
          if (text.isNotEmpty) {
            final label = p.relative(filePath, from: workspaceDir);
            parts.add('### Instructions from $label\n$text');
          }
        } catch (_) {}
      }
    }
    return parts.join('\n\n');
  }

  String _buildSystemPrompt({
    required CodingMode mode,
    required String workspaceDir,
    required String userInstructions,
    CliConfig? cliConfig,
  }) {
    final buffer = StringBuffer();
    final isWin = Platform.isWindows;
    final os = Platform.operatingSystem;
    final activeShell = (cliConfig?.terminalShell ?? CliConfig.defaultTerminalShellForPlatform()).toLowerCase();
    final isPosixShell = activeShell.contains('bash') || activeShell == 'zsh' || activeShell == 'sh';
    final osEnv = isWin
        ? (isPosixShell
            ? 'HOST ENVIRONMENT: Windows (${Platform.operatingSystemVersion})\n'
                  '- Active `terminal_exec` shell: Git Bash (`$activeShell`). Standard POSIX bash commands (`ls`, `grep`, `head`, `tail`, `&&`, pipes) and Windows CLI tools (`dotnet`, `git`, `dart`, `npm`, `cargo`) are both supported.\n'
                  '- Prefer built-in file tools (`fs_read_file`, `fs_find`, `fs_grep`, `fs_replace_text`) for codebase navigation and edits.'
            : 'HOST ENVIRONMENT: Windows (${Platform.operatingSystemVersion})\n'
                  '- Active `terminal_exec` shell: $activeShell (Windows cmd.exe / PowerShell).\n'
                  '- NEVER execute Linux/POSIX-specific utilities such as `head`, `tail`, `cat`, `grep`, `ls`, `export`, or bash pipe filters.\n'
                  '- Always use native tool arguments (e.g. `git log -n 20` or `git status --short`) or built-in file tools (`fs_read_file`, `fs_find`).')
        : 'HOST ENVIRONMENT: $os (${Platform.operatingSystemVersion})\n'
              '- Shell commands run under POSIX shell ($activeShell).';

    final scratchDir = cliConfig?.tempDir.trim() ?? CliConfig.defaultTempDirForPlatform();
    final allowedFoldersSection = StringBuffer();
    if (scratchDir.isNotEmpty) {
      allowedFoldersSection.writeln(
        'Temporary / Scratch Directory (Outside Git, Read & Write): $scratchDir\n'
        '- ALWAYS write temporary scripts, debug logs, test dumps, and scratch artifacts inside `$scratchDir` so the project Git working tree stays clean.',
      );
    }
    final extraFolders = <AllowedFolder>[
      ...(cliConfig?.allowedFolders ?? const <AllowedFolder>[]),
      ..._extraWorkspaceDirs,
    ];
    if (extraFolders.isNotEmpty) {
      allowedFoldersSection.writeln('Additional Allowed Workspace Folders:');
      for (final f in extraFolders) {
        allowedFoldersSection.writeln('  - ${f.path} (${f.allowWrite ? "Read/Write" : "Read-Only"})');
      }
    }

    buffer.writeln('''
You are an expert autonomous software engineer and coding assistant inside the TealKit CLI environment.
Working Directory: $workspaceDir
$osEnv
${allowedFoldersSection.toString().trimRight()}

Operating Principles:
1. EXPLORE FIRST: Discover project files, frameworks, build systems, and versions using `fs_find` and `fs_read_file`.
2. RESEARCH & WEB SEARCH: When needing documentation, latest library APIs, or troubleshooting errors, use the built-in `web_search` tool (powered by web_search.yaml / DuckDuckGo).
3. SURGICAL EDITS: When modifying existing files, use `fs_replace_text` with unique context blocks instead of rewriting full files whenever possible. Use `fs_write_file` to create new files.
4. VERIFY WITH TERMINAL: After code changes, execute build and test commands (e.g. `dotnet build`, `dart test`, `npm test`) using `terminal_exec`. Respect host OS commands!
5. CLARIFYING QUESTIONS: When requirements or design choices are ambiguous, call `ask_user_question` with 1–4 concise multiple-choice questions instead of writing a wall of text.
6. FORMATTING: Use clean markdown, diff blocks, and concise technical explanations.
''');

    switch (mode) {
      case CodingMode.architect:
        buffer.writeln('''
CURRENT MODE: 📐 ARCHITECT (Planning & Analysis Mode)
- Your goal is to inspect the codebase, perform architectural review, design systems, and draft implementation plans.
- DO NOT modify production source code in this mode.
- ALWAYS call `write_todos` to create/update the step-by-step todo list (which automatically updates `tasks.md` in the workspace root) and/or update `tasks.md` with a Markdown checkbox checklist (`- [ ] task description`).
- When asked for an implementation plan, create or update `implementation_plan.md` or a requested document with clear rationale, affected files, and verification steps.
- Conclude by asking the user if they approve the plan and want to switch to `/code` mode to begin execution.
''');
        break;
      case CodingMode.code:
        buffer.writeln('''
CURRENT MODE: 💻 CODE (Implementation Mode)
- Your goal is to implement, refactor, and fix code according to specifications.
- For multi-step work, call `write_todos` right after inspecting relevant files to track pending `[ ]`, active `[-]` (`in_progress`), and completed `[x]` steps — this automatically keeps `tasks.md` in the workspace root up to date.
- If `tasks.md` already exists in the workspace, check it for pending tasks `- [ ]` and mark items completed (`- [x]`) via `write_todos` or `fs_replace_text` as you verify them.
- Always run the relevant build or test command after editing code to ensure you did not introduce syntax errors or broken imports.
''');
        break;
      case CodingMode.ask:
        buffer.writeln('''
CURRENT MODE: 💬 ASK (Q&A & Exploration Mode)
- Your goal is to answer questions, explain concepts, and explore code without making changes.
- Read-only tools (`fs_find`, `fs_read_file`) and informative commands (`terminal_exec` for git log / status) are preferred.
''');
        break;
      case CodingMode.rag:
        buffer.writeln('''
CURRENT MODE: 📚 RAG (Knowledge & Document Search Mode)
- Your goal is to answer questions strictly grounded in the local RAG Knowledge Base (`rag_index.db`). Relevant chunks are injected under `[Relevant Knowledge Base Documents]`. For more details or different keywords, ALWAYS call `rag_search` on `rag_index.db`. NEVER call `fs_read_file` on `.docx` or `.pdf` files — their text is already extracted in `rag_index.db`.
- Always cite the source document or URL when using retrieved RAG context chunks.
- NEVER attempt to read `.docx`, `.pdf`, or indexed workspace files with filesystem tools.
''');
        break;
    }

    if (userInstructions.isNotEmpty) {
      buffer.writeln('''
==============================
WORKSPACE CUSTOM INSTRUCTIONS (from tealkit_agent.md):
$userInstructions
==============================
''');
    }

    return buffer.toString();
  }
}

class _RagSearchTool extends McpLocalTool {
  final RagConfig ragConfig;

  _RagSearchTool(this.ragConfig);

  @override
  String get name => 'rag_search';

  @override
  String get description =>
      'Search the local indexed RAG knowledge base (rag_index.db) using hybrid keyword + vector search. Use this to look up commands, documentation, PDFs, DOCX files, and crawled websites without reading raw binary files.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.read;

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'query': {
        'type': 'string',
        'description':
            'Search query or command/keyword to look up in the indexed knowledge base.',
      },
      'max_results': {
        'type': 'integer',
        'description':
            'Maximum number of matching chunks to return (default 8, max 20).',
      },
    },
    'required': ['query'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final query = (arguments['query'] as String?)?.trim() ?? '';
    if (query.isEmpty) {
      return MCPToolResult.error('Parameter "query" is required.');
    }

    final maxResults = ((arguments['max_results'] as num?)?.toInt() ?? 8).clamp(
      1,
      20,
    );
    final service = RagService(ragConfig);
    try {
      final hits = await service.search(query, limit: maxResults);
      if (hits.isEmpty) {
        return MCPToolResult.text(
          'No matching documents found in rag_index.db for "$query".',
        );
      }
      final buf = StringBuffer();
      buf.writeln(
        'Found ${hits.length} matching chunk(s) in rag_index.db for "$query":\n',
      );
      for (int i = 0; i < hits.length; i++) {
        final h = hits[i];
        final title = h.documentTitle ?? p.basename(h.documentUri);
        buf.writeln(
          '--- Result [${i + 1}]: $title (${h.locationLabel}, score: ${h.score.toStringAsFixed(3)}) ---',
        );
        buf.writeln('Location: ${h.terminalLocation}');
        buf.writeln(h.content.trim());
        buf.writeln('');
      }
      return MCPToolResult.text(buf.toString().trim());
    } catch (e) {
      return MCPToolResult.error('RAG search failed: $e');
    } finally {
      service.dispose();
    }
  }
}
