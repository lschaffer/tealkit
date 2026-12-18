import 'dart:io';
import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import '../rag/rag_config.dart';
import 'global_config.dart';
import 'permission_rules.dart';
export 'permission_rules.dart';

/// Represents an allowed workspace folder and its write permission.
class AllowedFolder {
  String path;
  bool allowWrite;

  AllowedFolder({
    required this.path,
    this.allowWrite = true,
  });

  Map<String, dynamic> toMap() => {
        'path': path,
        'allow_write': allowWrite,
      };

  factory AllowedFolder.fromMap(Map<dynamic, dynamic> map) {
    return AllowedFolder(
      path: (map['path'] ?? map['folder'] ?? '').toString().trim(),
      allowWrite: map['allow_write'] == true ||
          map['write'] == true ||
          map['allowWrite'] == true,
    );
  }

  AllowedFolder copyWith({String? path, bool? allowWrite}) {
    return AllowedFolder(
      path: path ?? this.path,
      allowWrite: allowWrite ?? this.allowWrite,
    );
  }

  static bool isWriteTool(String toolName) {
    final lower = toolName.toLowerCase();
    return lower == 'fs_write_file' ||
        lower == 'write_file' ||
        lower == 'create_file' ||
        lower == 'fs_replace_text' ||
        lower == 'replace_text' ||
        lower == 'edit_code' ||
        lower == 'fs_delete_file' ||
        lower == 'fs_delete' ||
        lower == 'delete_file' ||
        lower == 'fs_create_dir' ||
        lower == 'create_dir' ||
        lower == 'fs_move' ||
        lower == 'move_file' ||
        lower == 'rename_file';
  }

  /// Validates whether [targetPath] is permitted against [allowedFolders],
  /// [fallbackWorkspaceDir] (always Read/Write), and [tempDir] (always Read/Write).
  /// Most specific (longest matching canonical path) rule wins.
  static String? validateAccess({
    required String targetPath,
    required List<AllowedFolder> allowedFolders,
    required String fallbackWorkspaceDir,
    bool isWrite = false,
    String? tempDir,
  }) {
    if (targetPath.trim().isEmpty) return null;

    String normalizedTarget;
    try {
      normalizedTarget = p.isAbsolute(targetPath)
          ? p.canonicalize(targetPath)
          : (fallbackWorkspaceDir.trim().isNotEmpty
              ? p.canonicalize(p.join(fallbackWorkspaceDir, targetPath))
              : p.canonicalize(p.normalize(targetPath)));
    } catch (_) {
      normalizedTarget = p.normalize(targetPath);
    }

    final effectiveFolders = <AllowedFolder>[];
    if (fallbackWorkspaceDir.trim().isNotEmpty) {
      effectiveFolders.add(AllowedFolder(path: fallbackWorkspaceDir, allowWrite: true));
    }
    if (tempDir != null && tempDir.trim().isNotEmpty) {
      effectiveFolders.add(AllowedFolder(path: tempDir.trim(), allowWrite: true));
    }

    for (final folder in allowedFolders) {
      if (folder.path.trim().isEmpty) continue;
      String nFolder;
      try {
        nFolder = p.canonicalize(folder.path);
      } catch (_) {
        nFolder = p.normalize(folder.path);
      }
      final existingIdx = effectiveFolders.indexWhere((ef) {
        try {
          return p.canonicalize(ef.path).toLowerCase() == nFolder.toLowerCase();
        } catch (_) {
          return p.normalize(ef.path).toLowerCase() == nFolder.toLowerCase();
        }
      });
      if (existingIdx >= 0) {
        effectiveFolders[existingIdx] = folder;
      } else {
        effectiveFolders.add(folder);
      }
    }

    if (effectiveFolders.isEmpty) return null;

    AllowedFolder? bestMatch;
    int bestMatchLength = -1;
    final targetLower = normalizedTarget.toLowerCase();

    for (final folder in effectiveFolders) {
      if (folder.path.trim().isEmpty) continue;
      String normalizedFolder;
      try {
        normalizedFolder = p.canonicalize(folder.path);
      } catch (_) {
        normalizedFolder = p.normalize(folder.path);
      }
      final folderLower = normalizedFolder.toLowerCase();

      final matches = targetLower == folderLower ||
          targetLower.startsWith(folderLower.endsWith(p.separator)
              ? folderLower
              : '$folderLower${p.separator}') ||
          targetLower.startsWith(folderLower.endsWith('/')
              ? folderLower
              : '$folderLower/');

      if (matches && folderLower.length > bestMatchLength) {
        bestMatchLength = folderLower.length;
        bestMatch = folder;
      }
    }

    if (bestMatch == null) {
      final allowedListStr = effectiveFolders
          .map((f) => '  - "${f.path}" (${f.allowWrite ? "Read/Write" : "Read-Only"})')
          .join('\n');
      return '⛔ Access Denied: Path "$targetPath" is outside of allowed workspace folders.\n'
          'Allowed folders:\n$allowedListStr';
    }

    if (isWrite && !bestMatch.allowWrite) {
      return '⛔ Write Permission Denied: Folder "${bestMatch.path}" is configured as Read-Only in allowed_folders.';
    }

    return null;
  }

  static bool isInside(String targetPath, String parentDir) {
    if (targetPath.trim().isEmpty) return true;
    String normalizedTarget;
    try {
      normalizedTarget = p.isAbsolute(targetPath)
          ? p.canonicalize(targetPath)
          : p.canonicalize(p.join(parentDir, targetPath));
    } catch (_) {
      normalizedTarget = p.normalize(targetPath);
    }
    String normalizedParent;
    try {
      normalizedParent = p.canonicalize(parentDir);
    } catch (_) {
      normalizedParent = p.normalize(parentDir);
    }
    final targetLower = normalizedTarget.toLowerCase();
    final parentLower = normalizedParent.toLowerCase();
    return targetLower == parentLower ||
        targetLower.startsWith(parentLower.endsWith(p.separator)
            ? parentLower
            : '$parentLower${p.separator}') ||
        targetLower.startsWith(parentLower.endsWith('/')
            ? parentLower
            : '$parentLower/');
  }

  /// Extracts target filesystem path from coding tool arguments (does NOT treat `fs_grep` regex pattern as a path).
  static String? extractPathFromArguments(
    String toolName,
    Map<String, dynamic> arguments,
  ) {
    final nameLower = toolName.toLowerCase();
    final canonicalName = switch (nameLower) {
      'fs_find' || 'find_by_name' || 'find' => 'fs_find',
      'fs_grep' || 'grep_search' || 'grep' => 'fs_grep',
      'fs_read_file' || 'read_file' || 'view_file' => 'fs_read_file',
      'fs_write_file' || 'write_file' || 'create_file' => 'fs_write_file',
      'fs_replace_text' || 'replace_text' || 'edit_code' => 'fs_replace_text',
      'fs_delete_file' || 'fs_delete' || 'delete_file' => 'fs_delete_file',
      'fs_list_dir' || 'fs_list_directory' || 'list_dir' || 'list_directory' => 'fs_list_dir',
      'fs_create_dir' || 'create_dir' => 'fs_create_dir',
      'fs_move' || 'move_file' || 'rename_file' => 'fs_move',
      'terminal_exec' || 'terminal' || 'execute_command' || 'run_terminal_cmd' => 'terminal_exec',
      _ => nameLower,
    };

    if (canonicalName == 'fs_write_file' ||
        canonicalName == 'fs_replace_text' ||
        canonicalName == 'fs_delete_file' ||
        canonicalName == 'fs_create_dir' ||
        canonicalName == 'fs_read_file' ||
        canonicalName == 'fs_list_dir') {
      final pth = (arguments['path'] ??
              arguments['file_path'] ??
              arguments['target'] ??
              arguments['directory'] ??
              arguments['directory_path'] ??
              arguments['dir'] ??
              '')
          .toString()
          .trim();
      return pth.isNotEmpty ? pth : null;
    }

    if (canonicalName == 'fs_move') {
      final dest = (arguments['destination'] ?? arguments['to'] ?? arguments['dest'] ?? '').toString().trim();
      if (dest.isNotEmpty) return dest;
      final src = (arguments['source'] ?? arguments['from'] ?? arguments['src'] ?? '').toString().trim();
      if (src.isNotEmpty) return src;
    }

    if (canonicalName == 'fs_find' || canonicalName == 'fs_grep') {
      final dir = (arguments['directory'] ??
              arguments['directory_path'] ??
              arguments['dir'] ??
              arguments['path'] ??
              '')
          .toString()
          .trim();
      if (dir.isNotEmpty) return dir;
    }

    if (canonicalName == 'terminal_exec') {
      final cwd = (arguments['working_directory'] ?? arguments['cwd'] ?? '').toString().trim();
      if (cwd.isNotEmpty) return cwd;
    }

    return null;
  }
}

/// Represents a specialized sub-agent role definition in `config.yaml`.
class SubAgentDefinition {
  final String key;
  final String model;
  final String description;
  final String systemPrompt;
  final List<String>? tools;
  final int maxTurns;

  const SubAgentDefinition({
    required this.key,
    required this.model,
    this.description = '',
    this.systemPrompt = '',
    this.tools,
    this.maxTurns = 10,
  });

  /// Inbuilt predefined sub-agents for TealKit.
  static const List<SubAgentDefinition> predefined = [
    SubAgentDefinition(
      key: 'unit_tester',
      model: 'default',
      description: 'Automated unit test specialist: generates, updates, and executes test suites',
      systemPrompt: '''You are an expert test engineer and QA specialist.
Your task is to analyze code, write robust and comprehensive unit tests (covering happy paths, edge cases, and failure modes), and execute them to verify test suite health.
Follow standard test frameworks for the target project (e.g. xUnit for .NET, pytest for Python, test/flutter_test for Dart).
Always execute the test runner via terminal to verify all tests pass before completing.''',
      tools: ['fs_read_file', 'fs_replace_text', 'fs_write_file', 'terminal_exec', 'fs_list_dir'],
      maxTurns: 10,
    ),
    SubAgentDefinition(
      key: 'git_auditor',
      model: 'default',
      description: 'Git repository auditor: inspects status, diffs, branch health, and formats commits',
      systemPrompt: '''You are an expert Git and version control auditor.
Your job is to inspect git status, review branch diffs, detect untracked or dangling files, ensure working tree hygiene, and prepare clean, conventional commit messages.
Never force-push or destroy uncommitted work.
Report a clean breakdown of modified, added, and deleted files with recommendations.''',
      tools: ['terminal_exec', 'fs_read_file', 'fs_list_dir'],
      maxTurns: 6,
    ),
    SubAgentDefinition(
      key: 'web_researcher',
      model: 'default',
      description: 'Technical web researcher: queries online documentation, APIs, and release notes',
      systemPrompt: '''You are a specialized technical documentation and web researcher.
Your task is to search the web for API documentation, libraries, release notes, and solutions to technical errors or deprecations.
Synthesize your findings concisely with direct links, code snippets, and citations.''',
      tools: ['web_search', 'fs_read_file'],
      maxTurns: 8,
    ),
    SubAgentDefinition(
      key: 'code_scout',
      model: 'default',
      description: 'Fast codebase explorer and caller hierarchy / symbol scout',
      systemPrompt: '''You are a specialized codebase exploration and symbol search agent.
Your objective is to quickly locate symbols, caller hierarchies, interface implementations, and architectural structure without modifying any code.
Return concise, structured findings with exact file paths and line numbers.''',
      tools: ['fs_find', 'fs_grep', 'fs_read_file', 'fs_list_dir'],
      maxTurns: 8,
    ),
    SubAgentDefinition(
      key: 'c_analyzer',
      model: 'default',
      description: 'C/C++ firmware static analyzer and compiler warning expert',
      systemPrompt: '''You are an expert embedded C/C++ systems engineer.
Analyze source files and header files for compiler warnings, buffer overflows,
pointer safety, signed/unsigned mismatches, and missing NULL checks.
Be concise: return only file paths, line numbers, and actionable fixes.''',
      tools: ['fs_read_file', 'fs_find', 'fs_grep', 'fs_list_dir'],
      maxTurns: 8,
    ),
  ];
}

/// Configuration options for the TealKit CLI, loaded from `config.yaml`.
class CliConfig {
  /// Whether multi-line prompt entry is enabled (Enter = newline, Ctrl-Enter = submit).
  bool multilinePrompt;

  /// The shortcut to submit multi-line prompts ('ctrl-enter' or 'double-enter').
  String submitKey;

  /// Whether `/paste` automatically inspects and attaches clipboard images.
  bool autoPasteImages;

  /// Whether Structured Agent Planning (`write_todos`) is enabled by default.
  bool enablePlanning;

  /// Token threshold for automatic context window compression (ContextCompressor).
  int contextCompressionThreshold;

  /// Maximum tool iterations per user prompt turn.
  int maxToolIterations;

  /// Whether compact tool output format is enabled.
  bool compactTools;

  /// Progressive MCP Tool Discovery mode ('auto', 'on', 'off').
  /// In 'auto' mode, it is automatically enabled if total tools > 25 or using embedded/SLM models.
  String progressiveTools;

  /// Default shell used by `terminal_exec` ('git-bash', 'powershell', 'pwsh', 'cmd', 'bash', 'zsh', 'sh', or custom path).
  String terminalShell;

  /// Temporary / scratch directory outside Git (always whitelisted Read & Write).
  String tempDir;

  /// Additional allowed workspace folders beyond the active project directory.
  List<AllowedFolder> allowedFolders;

  /// Access policy when a path falls outside active workspace, tempDir, and allowedFolders ('ask' | 'deny' | 'allow').
  String outsideWorkspaceAccess;

  /// Granular per-command / per-path permission rules (`permission_rules:`).
  PermissionRulesConfig permissionRules;

  /// Lifecycle shell hooks (`hooks: { pre_tool_use, post_tool_use }`).
  LifecycleHooksConfig hooks;

  /// Session persistence settings.
  int maxTurns;
  int maxSizeMb;
  int maxSessionFiles;
  int maxReloadMessages;
  bool autoSaveSession;

  /// Local RAG (document & web hybrid search) configuration.
  RagConfig rag;

  /// Configured specialized sub-agents.
  List<SubAgentDefinition> subagents;

  static String defaultTempDirForPlatform({String? operatingSystem}) {
    final os = (operatingSystem ?? Platform.operatingSystem).toLowerCase();
    return os == 'windows' ? r'C:\temp\tealkit' : '/tmp/tealkit';
  }

  /// Detects Git for Windows `bash.exe` / `git-bash.exe` on PATH or standard install locations.
  static bool detectGitBashOnWindows({
    Map<String, String>? environment,
    bool Function(String)? fileExists,
  }) {
    final exists = fileExists ?? (String path) => File(path).existsSync();
    final env = environment ?? Platform.environment;
    final pathVar = env['PATH'] ?? env['Path'] ?? env['path'] ?? '';

    for (final rawDir in pathVar.split(';')) {
      final dir = rawDir.trim().replaceAll('"', '');
      if (dir.isEmpty) continue;
      final lowerDir = dir.toLowerCase();
      // Skip WSL System32 bash shim
      if (lowerDir.contains(r'\windows\system32')) continue;

      if (exists(p.join(dir, 'git-bash.exe'))) return true;
      if (lowerDir.contains('git') && exists(p.join(dir, 'bash.exe'))) return true;

      // If `git.exe` is in `...\Git\cmd`, check sibling `..\bin\bash.exe` and `..\usr\bin\bash.exe`
      if (exists(p.join(dir, 'git.exe'))) {
        final parent = p.dirname(dir);
        if (exists(p.join(parent, 'bin', 'bash.exe')) ||
            exists(p.join(parent, 'usr', 'bin', 'bash.exe'))) {
          return true;
        }
      }
    }

    const standardPaths = [
      r'C:\Program Files\Git\bin\bash.exe',
      r'C:\Program Files\Git\usr\bin\bash.exe',
      r'C:\Program Files (x86)\Git\bin\bash.exe',
    ];
    for (final candidate in standardPaths) {
      if (exists(candidate)) return true;
    }
    return false;
  }

  /// Returns default shell: prefers `'git-bash'` on Windows when Git Bash is detected,
  /// otherwise falls back to `TerminalExecTool.defaultShellForPlatform()`.
  static String defaultTerminalShellForPlatform({
    String? operatingSystem,
    Map<String, String>? environment,
    bool Function(String)? fileExists,
  }) {
    final os = (operatingSystem ?? Platform.operatingSystem).toLowerCase();
    if (os == 'windows') {
      if (detectGitBashOnWindows(environment: environment, fileExists: fileExists)) {
        return 'git-bash';
      }
      return 'powershell';
    }
    return TerminalExecTool.defaultShellForPlatform(operatingSystem: os);
  }

  static String _yamlSingleQuote(String val) => "'${val.replaceAll("'", "''")}'";

  static String _recoverYamlBackslashes(String input) {
    return input.replaceAllMapped(RegExp(r'"([^"\n]*\\[^"\n]*)"'), (match) {
      final inner = match.group(1)!;
      return "'${inner.replaceAll("'", "''")}'";
    });
  }

  CliConfig({
    this.multilinePrompt = true,
    this.submitKey = 'ctrl-enter',
    this.autoPasteImages = true,
    this.enablePlanning = true,
    this.contextCompressionThreshold = 4000,
    this.maxToolIterations = 100,
    this.compactTools = false,
    this.progressiveTools = 'auto',
    String? terminalShell,
    String? tempDir,
    List<AllowedFolder>? allowedFolders,
    this.outsideWorkspaceAccess = 'ask',
    PermissionRulesConfig? permissionRules,
    LifecycleHooksConfig? hooks,
    this.maxTurns = 500,
    this.maxSizeMb = 10,
    int maxSessionFiles = 10,
    int maxReloadMessages = 100,
    this.autoSaveSession = true,
    RagConfig? rag,
    List<SubAgentDefinition>? subagents,
  })  : terminalShell = (terminalShell != null &&
                terminalShell.trim().isNotEmpty &&
                terminalShell.trim().toLowerCase() != 'auto')
            ? terminalShell.trim()
            : defaultTerminalShellForPlatform(),
        tempDir = (tempDir != null && tempDir.trim().isNotEmpty)
            ? tempDir.trim()
            : defaultTempDirForPlatform(),
        allowedFolders = allowedFolders ?? [],
        permissionRules = permissionRules ?? const PermissionRulesConfig(),
        hooks = hooks ?? const LifecycleHooksConfig(),
        maxSessionFiles = maxSessionFiles.clamp(1, 100),
        maxReloadMessages = maxReloadMessages.clamp(10, 500),
        rag = rag ?? RagConfig(),
        subagents = subagents ?? [];

  /// Returns whether progressive tool discovery should be active given the available tool count and model provider.
  bool isProgressiveToolsActive({required int totalTools, LlmProvider? provider}) {
    final mode = progressiveTools.toLowerCase().trim();
    if (mode == 'on' || mode == 'true' || mode == '1') return true;
    if (mode == 'off' || mode == 'false' || mode == '0') return false;
    // 'auto' mode:
    if (provider == LlmProvider.embedded || provider == LlmProvider.ollama) {
      return true;
    }
    return totalTools > 25;
  }

  /// Loads configuration from `config.yaml` (workspace `./config.yaml` or global `~/.tealkitcoder/config.yaml`).
  static CliConfig load({String configPath = 'config.yaml'}) {
    final file = GlobalConfigLocator.resolveConfigFile(configPath);
    if (!file.existsSync()) {
      return CliConfig();
    }

    try {
      final content = file.readAsStringSync();
      dynamic doc;
      try {
        doc = loadYaml(content);
      } catch (_) {
        try {
          doc = loadYaml(_recoverYamlBackslashes(content));
        } catch (_) {}
      }
      if (doc is! Map) return CliConfig();

      final promptSection = doc['prompt'] is Map ? doc['prompt'] as Map : null;
      final agentSection = doc['agent'] is Map ? doc['agent'] as Map : null;

      final multiline = promptSection != null && promptSection.containsKey('multiline')
          ? promptSection['multiline'] == true
          : (doc['multiline_prompt'] == true || doc['multiline'] == true || true);

      final submit = promptSection != null && promptSection.containsKey('submit_key')
          ? (promptSection['submit_key'] as String? ?? 'ctrl-enter').trim().toLowerCase()
          : (doc['submit_key'] as String? ?? 'ctrl-enter').trim().toLowerCase();

      final autoPaste = promptSection != null && promptSection.containsKey('auto_paste_images')
          ? promptSection['auto_paste_images'] == true
          : (doc['auto_paste_images'] != false);

      final planning = agentSection != null && agentSection.containsKey('planning')
          ? agentSection['planning'] == true
          : (doc['enable_planning'] != false);

      final compThreshold = agentSection != null && agentSection.containsKey('compression_threshold')
          ? int.tryParse(agentSection['compression_threshold'].toString()) ?? 4000
          : int.tryParse(doc['compression_threshold']?.toString() ?? '4000') ?? 4000;

      final maxToolIter = agentSection != null && agentSection.containsKey('max_tool_iterations')
          ? int.tryParse(agentSection['max_tool_iterations'].toString()) ?? 100
          : int.tryParse(doc['max_tool_iterations']?.toString() ?? '100') ?? 100;

      final progressive = agentSection != null && agentSection.containsKey('progressive_tools')
          ? (agentSection['progressive_tools'] as String? ?? 'auto').trim().toLowerCase()
          : (doc['progressive_tools'] as String? ?? 'auto').trim().toLowerCase();

      final rawShell = (agentSection != null && agentSection.containsKey('terminal_shell')
              ? agentSection['terminal_shell']
              : doc['terminal_shell'])
          ?.toString()
          .trim();
      final terminalShell = (rawShell != null &&
              rawShell.isNotEmpty &&
              rawShell.toLowerCase() != 'auto')
          ? rawShell
          : defaultTerminalShellForPlatform();

      final rawTempDir = (doc['temp_dir'] ?? agentSection?['temp_dir'])?.toString().trim();
      final tempDir = (rawTempDir != null && rawTempDir.isNotEmpty)
          ? rawTempDir
          : defaultTempDirForPlatform();

      final allowedFoldersList = <AllowedFolder>[];
      final afSection = doc['allowed_folders'];
      if (afSection is List) {
        for (final item in afSection) {
          if (item is Map) {
            final af = AllowedFolder.fromMap(item);
            if (af.path.isNotEmpty) allowedFoldersList.add(af);
          } else if (item is String && item.trim().isNotEmpty) {
            allowedFoldersList.add(AllowedFolder(path: item.trim(), allowWrite: true));
          }
        }
      }

      final outsideAccess = (doc['outside_workspace_access']?.toString().trim().toLowerCase() ?? 'ask');
      final permRules = PermissionRulesConfig.fromMap(
        doc['permission_rules'] is Map ? doc['permission_rules'] as Map : null,
      );
      final hooksConfig = LifecycleHooksConfig.fromMap(
        doc['hooks'] is Map ? doc['hooks'] as Map : null,
      );

      final compact = doc['compact_tools'] == true;
      final sessionSection = doc['session'] is Map ? doc['session'] as Map : null;
      final maxSessionTurns = sessionSection != null && sessionSection['max_turns'] != null
          ? int.tryParse(sessionSection['max_turns'].toString()) ?? 500
          : int.tryParse(doc['max_turns']?.toString() ?? '500') ?? 500;
      final maxSessionSizeMb = sessionSection != null && sessionSection['max_size_mb'] != null
          ? int.tryParse(sessionSection['max_size_mb'].toString()) ?? 10
          : 10;
      final maxSessionFiles = (sessionSection != null && sessionSection['max_files'] != null
              ? int.tryParse(sessionSection['max_files'].toString()) ?? 10
              : 10)
          .clamp(1, 100);
      final maxReloadMessages = (sessionSection != null && sessionSection['max_reload_messages'] != null
              ? int.tryParse(sessionSection['max_reload_messages'].toString()) ?? 100
              : 100)
          .clamp(10, 500);
      final sessionAutoSave = sessionSection != null && sessionSection.containsKey('auto_save')
          ? sessionSection['auto_save'] == true
          : true;

      final ragSection = doc['rag'] is Map ? doc['rag'] as Map : null;
      final ragConfig = RagConfig.fromYaml(ragSection);

      final subagentsList = <SubAgentDefinition>[];
      final subagentsSection = doc['subagents'] is Map ? doc['subagents'] as Map : null;
      if (subagentsSection != null) {
        for (final entry in subagentsSection.entries) {
          final key = entry.key.toString().trim();
          final val = entry.value;
          if (val is Map) {
            final model = val['model']?.toString().trim() ?? '';
            final desc = val['description']?.toString().trim() ?? '';
            final prompt = val['system_prompt']?.toString().trim() ?? '';
            final tools = val['tools'] is List
                ? (val['tools'] as List).map((t) => t.toString().trim()).toList()
                : null;
            final maxTurns = int.tryParse(val['max_turns']?.toString() ?? '10') ?? 10;
            if (key.isNotEmpty && model.isNotEmpty) {
              subagentsList.add(SubAgentDefinition(
                key: key,
                model: model,
                description: desc,
                systemPrompt: prompt,
                tools: tools,
                maxTurns: maxTurns,
              ));
            }
          }
        }
      }

      return CliConfig(
        multilinePrompt: multiline,
        submitKey: submit,
        autoPasteImages: autoPaste,
        enablePlanning: planning,
        contextCompressionThreshold: compThreshold,
        maxToolIterations: maxToolIter,
        compactTools: compact,
        progressiveTools: progressive,
        terminalShell: terminalShell,
        tempDir: tempDir,
        allowedFolders: allowedFoldersList,
        outsideWorkspaceAccess: outsideAccess,
        permissionRules: permRules,
        hooks: hooksConfig,
        maxTurns: maxSessionTurns,
        maxSizeMb: maxSessionSizeMb,
        maxSessionFiles: maxSessionFiles,
        maxReloadMessages: maxReloadMessages,
        autoSaveSession: sessionAutoSave,
        rag: ragConfig,
        subagents: subagentsList,
      );
    } catch (_) {
      return CliConfig();
    }
  }

  /// Saves the current configuration to `config.yaml`.
  void save({String configPath = 'config.yaml'}) {
    final file = GlobalConfigLocator.resolveConfigFile(configPath);
    final yamlBuffer = StringBuffer();
    yamlBuffer.writeln('# TealKit CLI Configuration');
    yamlBuffer.writeln('prompt:');
    yamlBuffer.writeln('  multiline: $multilinePrompt');
    yamlBuffer.writeln('  submit_key: "$submitKey"');
    yamlBuffer.writeln('  auto_paste_images: $autoPasteImages');
    yamlBuffer.writeln('');
    yamlBuffer.writeln('agent:');
    yamlBuffer.writeln('  planning: $enablePlanning');
    yamlBuffer.writeln('  compression_threshold: $contextCompressionThreshold');
    yamlBuffer.writeln('  max_tool_iterations: $maxToolIterations');
    yamlBuffer.writeln('  progressive_tools: "$progressiveTools"');
    yamlBuffer.writeln('  terminal_shell: ${_yamlSingleQuote(terminalShell)}');
    yamlBuffer.writeln('');
    yamlBuffer.writeln('temp_dir: ${_yamlSingleQuote(tempDir)}');
    yamlBuffer.writeln('outside_workspace_access: ${_yamlSingleQuote(outsideWorkspaceAccess)}');
    if (allowedFolders.isEmpty) {
      yamlBuffer.writeln('allowed_folders: []');
    } else {
      yamlBuffer.writeln('allowed_folders:');
      for (final af in allowedFolders) {
        if (af.path.trim().isEmpty) continue;
        yamlBuffer.writeln('  - path: ${_yamlSingleQuote(af.path.trim())}');
        yamlBuffer.writeln('    allow_write: ${af.allowWrite}');
      }
    }
    yamlBuffer.writeln('');
    if (!permissionRules.isEmpty) {
      yamlBuffer.writeln('permission_rules:');
      void writeRuleList(String key, List<String> rules) {
        if (rules.isEmpty) {
          yamlBuffer.writeln('  $key: []');
        } else {
          yamlBuffer.writeln('  $key:');
          for (final r in rules) {
            yamlBuffer.writeln('    - ${_yamlSingleQuote(r)}');
          }
        }
      }
      writeRuleList('allow', permissionRules.allow);
      writeRuleList('ask', permissionRules.ask);
      writeRuleList('deny', permissionRules.deny);
      yamlBuffer.writeln('');
    }
    if (!hooks.isEmpty) {
      yamlBuffer.writeln('hooks:');
      void writeHookList(String key, List<LifecycleHookEntry> list) {
        if (list.isEmpty) {
          yamlBuffer.writeln('  $key: []');
        } else {
          yamlBuffer.writeln('  $key:');
          for (final h in list) {
            yamlBuffer.writeln('    - matcher: ${_yamlSingleQuote(h.matcher)}');
            yamlBuffer.writeln('      command: ${_yamlSingleQuote(h.command)}');
            yamlBuffer.writeln('      timeout_seconds: ${h.timeoutSeconds}');
          }
        }
      }
      writeHookList('pre_tool_use', hooks.preToolUse);
      writeHookList('post_tool_use', hooks.postToolUse);
      yamlBuffer.writeln('');
    }
    yamlBuffer.writeln('compact_tools: $compactTools');
    yamlBuffer.writeln('');
    yamlBuffer.writeln('session:');
    yamlBuffer.writeln('  max_size_mb: $maxSizeMb');
    yamlBuffer.writeln('  max_turns: $maxTurns');
    yamlBuffer.writeln('  max_files: $maxSessionFiles');
    yamlBuffer.writeln('  max_reload_messages: $maxReloadMessages');
    yamlBuffer.writeln('  auto_save: $autoSaveSession');
    yamlBuffer.writeln('  file_pattern: "tealkitcoder_session_{timestamp}.json"');
    yamlBuffer.writeln('');
    yamlBuffer.writeln('rag:');
    yamlBuffer.writeln('  enabled: ${rag.enabled}');
    yamlBuffer.writeln('  database_path: "${rag.databasePath}"');
    yamlBuffer.writeln('  sources:');
    if (rag.folderSources.isEmpty) {
      yamlBuffer.writeln('    folders: []');
    } else {
      yamlBuffer.writeln('    folders:');
      for (final f in rag.folderSources) {
        yamlBuffer.writeln('      - "$f"');
      }
    }
    if (rag.webSources.isEmpty) {
      yamlBuffer.writeln('    web: []');
    } else {
      yamlBuffer.writeln('    web:');
      for (final w in rag.webSources) {
        yamlBuffer.writeln('      - "$w"');
      }
    }
    yamlBuffer.writeln('    max_pages: ${rag.maxPages}');
    yamlBuffer.writeln('  file_extensions:');
    for (final ext in rag.fileExtensions) {
      yamlBuffer.writeln('    - "$ext"');
    }
    yamlBuffer.writeln('  chunking:');
    yamlBuffer.writeln('    chunk_size: ${rag.chunkSize}');
    yamlBuffer.writeln('    chunk_overlap: ${rag.chunkOverlap}');
    yamlBuffer.writeln('  embedding:');
    yamlBuffer.writeln('    provider: "${rag.embeddingProvider}"');
    yamlBuffer.writeln('    model: "${rag.embeddingModel}"');
    yamlBuffer.writeln('    gpu_layers: ${rag.embeddingGpuLayers}');
    yamlBuffer.writeln('    base_url: "${rag.embeddingBaseUrl}"');
    yamlBuffer.writeln('    api_key: "${rag.embeddingApiKey}"');
    yamlBuffer.writeln('  search:');
    yamlBuffer.writeln('    mode: "${rag.searchMode}"');
    yamlBuffer.writeln('    max_chunks: ${rag.maxChunks}');
    yamlBuffer.writeln('    min_score: ${rag.minScore}');

    try {
      file.writeAsStringSync(yamlBuffer.toString());
    } catch (_) {}
  }
}
