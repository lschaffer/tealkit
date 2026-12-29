import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'app_logger.dart';
import 'coding_settings_service.dart';

/// Decision produced by evaluating granular per-command / per-path permission rules.
enum CodingPermissionRuleDecision { allow, ask, deny }

/// Granular permission rules (`allow` / `ask` / `deny`) for Coding Mode.
class CodingPermissionRules {
  final List<String> allow;
  final List<String> ask;
  final List<String> deny;

  const CodingPermissionRules({
    this.allow = const [],
    this.ask = const [],
    this.deny = const [],
  });

  bool get isEmpty => allow.isEmpty && ask.isEmpty && deny.isEmpty;

  CodingPermissionRules copyWith({
    List<String>? allow,
    List<String>? ask,
    List<String>? deny,
  }) =>
      CodingPermissionRules(
        allow: allow ?? this.allow,
        ask: ask ?? this.ask,
        deny: deny ?? this.deny,
      );

  Map<String, dynamic> toJson() => {
        'allow': List<String>.from(allow),
        'ask': List<String>.from(ask),
        'deny': List<String>.from(deny),
      };

  factory CodingPermissionRules.fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return const CodingPermissionRules();
    List<String> parseList(dynamic v) {
      if (v is! List) return const [];
      return v
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }

    return CodingPermissionRules(
      allow: parseList(raw['allow']),
      ask: parseList(raw['ask']),
      deny: parseList(raw['deny']),
    );
  }

  /// Evaluates rules with strict precedence: `deny` > `ask` > `allow`.
  ({CodingPermissionRuleDecision decision, String matchedRule})? evaluate(
    String toolName,
    Map<String, dynamic> parameters,
  ) {
    for (final rule in deny) {
      if (matchesRule(rule, toolName, parameters)) {
        return (decision: CodingPermissionRuleDecision.deny, matchedRule: rule);
      }
    }
    for (final rule in ask) {
      if (matchesRule(rule, toolName, parameters)) {
        return (decision: CodingPermissionRuleDecision.ask, matchedRule: rule);
      }
    }
    for (final rule in allow) {
      if (matchesRule(rule, toolName, parameters)) {
        return (
          decision: CodingPermissionRuleDecision.allow,
          matchedRule: rule,
        );
      }
    }
    return null;
  }

  static bool matchesRule(
    String rule,
    String toolName,
    Map<String, dynamic> parameters,
  ) {
    final trimmed = rule.trim();
    if (trimmed.isEmpty) return false;

    String ruleTool;
    String? argPattern;
    final openParen = trimmed.indexOf('(');
    if (openParen > 0 && trimmed.endsWith(')')) {
      ruleTool = trimmed.substring(0, openParen).trim();
      argPattern = trimmed.substring(openParen + 1, trimmed.length - 1).trim();
    } else {
      ruleTool = trimmed;
      argPattern = null;
    }

    if (!_toolNameMatches(ruleTool, toolName)) return false;
    if (argPattern == null || argPattern.isEmpty || argPattern == '*') {
      return true;
    }

    final candidate = _extractTargetValue(toolName, parameters);
    if (candidate == null || candidate.isEmpty) return false;

    return _matchArgPattern(argPattern, candidate);
  }

  static bool _toolNameMatches(String ruleTool, String actualTool) {
    final r = ruleTool.toLowerCase();
    final a = actualTool.toLowerCase();
    if (r == '*' || r == a) return true;
    if (r == 'bash' && (a == 'terminal_exec' || a == 'execute_command')) {
      return true;
    }
    if (r == 'read' &&
        (a == 'fs_read_file' ||
            a == 'fs_list_dir' ||
            a == 'fs_find' ||
            a == 'fs_grep')) {
      return true;
    }
    if (r == 'write' && (a == 'fs_write_file' || a == 'fs_create_dir')) {
      return true;
    }
    if (r == 'edit' && (a == 'fs_replace_text' || a == 'fs_patch_file')) {
      return true;
    }
    if (r == 'delete' && (a == 'fs_delete' || a == 'fs_delete_file')) {
      return true;
    }
    if (r == 'webfetch' && (a == 'web_fetch' || a == 'fetch_web')) {
      return true;
    }
    if (r == 'websearch' && a == 'web_search') return true;
    return _globMatches(r, a);
  }

  static String? _extractTargetValue(
    String toolName,
    Map<String, dynamic> params,
  ) {
    final lower = toolName.toLowerCase();
    if (lower == 'terminal_exec' ||
        lower == 'execute_command' ||
        lower == 'ssh_execute_command') {
      return (params['command'] ?? params['cmd'] ?? '').toString().trim();
    }
    if (lower == 'web_fetch' || lower == 'fetch_web') {
      return (params['url'] ?? '').toString().trim();
    }
    if (lower == 'web_search') {
      return (params['query'] ?? '').toString().trim();
    }
    for (final k in const [
      'path',
      'file_path',
      'target_path',
      'directory',
      'destination',
      'source',
    ]) {
      final v = params[k];
      if (v is String && v.trim().isNotEmpty) {
        return v.trim().replaceAll('\\', '/');
      }
    }
    return jsonEncode(params);
  }

  static bool _matchArgPattern(String pattern, String value) {
    final normVal = value.trim().replaceAll('\\', '/');
    var normPat = pattern.trim().replaceAll('\\', '/');

    if (normPat.endsWith(':*')) {
      final prefix = normPat.substring(0, normPat.length - 2).trim();
      final lowerVal = normVal.toLowerCase();
      final lowerPrefix = prefix.toLowerCase();
      return lowerVal == lowerPrefix ||
          lowerVal.startsWith('$lowerPrefix ') ||
          lowerVal.startsWith('$lowerPrefix\t') ||
          lowerVal.startsWith('$lowerPrefix/');
    }

    final msysPrefix = RegExp(r'^//([a-zA-Z])/');
    final m = msysPrefix.firstMatch(normPat);
    if (m != null) {
      normPat = '${m.group(1)}:/${normPat.substring(m.end)}';
    }

    return _globMatches(normPat.toLowerCase(), normVal.toLowerCase());
  }

  static bool _globMatches(String pattern, String text) {
    final buf = StringBuffer('^');
    for (int i = 0; i < pattern.length; i++) {
      final ch = pattern[i];
      if (ch == '*') {
        if (i + 1 < pattern.length && pattern[i + 1] == '*') {
          buf.write('.*');
          i++;
        } else {
          buf.write('[^/]*');
        }
      } else if (ch == '?') {
        buf.write('.');
      } else if (r'\.+^${}()|[]'.contains(ch)) {
        buf.write('\\$ch');
      } else {
        buf.write(ch);
      }
    }
    buf.write(r'$');
    return RegExp(buf.toString(), dotAll: true).hasMatch(text);
  }
}

/// Single shell hook entry for `PreToolUse` / `PostToolUse`.
class CodingHookEntry {
  final String matcher;
  final String command;
  final int timeoutSeconds;

  const CodingHookEntry({
    required this.matcher,
    required this.command,
    this.timeoutSeconds = 30,
  });

  Map<String, dynamic> toJson() => {
        'matcher': matcher,
        'command': command,
        'timeout_seconds': timeoutSeconds,
      };

  factory CodingHookEntry.fromJson(Map<String, dynamic> map) => CodingHookEntry(
        matcher: (map['matcher'] ?? '*').toString().trim().isEmpty
            ? '*'
            : map['matcher'].toString().trim(),
        command: (map['command'] ?? '').toString().trim(),
        timeoutSeconds:
            (int.tryParse((map['timeout_seconds'] ?? map['timeoutSeconds'] ?? 30)
                        .toString()) ??
                    30)
                .clamp(1, 300),
      );

  bool matchesTool(String toolName) {
    final m = matcher.trim();
    if (m.isEmpty || m == '*') return true;
    for (final part in m.split(RegExp(r'[|,]'))) {
      final s = part.trim();
      if (s.isEmpty) continue;
      if (CodingPermissionRules.matchesRule(s, toolName, const {})) {
        return true;
      }
    }
    return false;
  }
}

/// Lifecycle hooks configuration (`pre_tool_use` / `post_tool_use`).
class CodingLifecycleHooks {
  final List<CodingHookEntry> preToolUse;
  final List<CodingHookEntry> postToolUse;

  const CodingLifecycleHooks({
    this.preToolUse = const [],
    this.postToolUse = const [],
  });

  bool get isEmpty => preToolUse.isEmpty && postToolUse.isEmpty;

  CodingLifecycleHooks copyWith({
    List<CodingHookEntry>? preToolUse,
    List<CodingHookEntry>? postToolUse,
  }) =>
      CodingLifecycleHooks(
        preToolUse: preToolUse ?? this.preToolUse,
        postToolUse: postToolUse ?? this.postToolUse,
      );

  Map<String, dynamic> toJson() => {
        'pre_tool_use': preToolUse.map((h) => h.toJson()).toList(),
        'post_tool_use': postToolUse.map((h) => h.toJson()).toList(),
      };

  factory CodingLifecycleHooks.fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return const CodingLifecycleHooks();
    List<CodingHookEntry> parseList(dynamic v) {
      if (v is! List) return const [];
      return v
          .whereType<Map>()
          .map((m) => CodingHookEntry.fromJson(Map<String, dynamic>.from(m)))
          .where((h) => h.command.isNotEmpty)
          .toList();
    }

    return CodingLifecycleHooks(
      preToolUse: parseList(raw['pre_tool_use'] ?? raw['preToolUse'] ?? raw['PreToolUse']),
      postToolUse: parseList(raw['post_tool_use'] ?? raw['postToolUse'] ?? raw['PostToolUse']),
    );
  }
}

/// Workspace path scoping + Pre/Post hook execution helper for Flutter Desktop.
class CodingWorkspaceGuard {
  static bool isWriteTool(String toolName) {
    final lower = toolName.toLowerCase();
    return lower == 'fs_write_file' ||
        lower == 'write_file' ||
        lower == 'create_file' ||
        lower == 'fs_replace_text' ||
        lower == 'replace_text' ||
        lower == 'fs_patch_file' ||
        lower == 'fs_delete_file' ||
        lower == 'fs_delete' ||
        lower == 'fs_create_dir' ||
        lower == 'fs_move';
  }

  static String? extractPathFromArguments(
    String toolName,
    Map<String, dynamic> args,
  ) {
    final lower = toolName.toLowerCase();
    if (lower == 'fs_grep' || lower == 'grep') {
      final pVal = args['path'] ?? args['directory'];
      return (pVal is String && pVal.trim().isNotEmpty) ? pVal.trim() : null;
    }
    for (final k in const [
      'path',
      'file_path',
      'target_path',
      'directory',
      'destination',
      'source',
    ]) {
      final v = args[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  static bool _isInside(String candidate, String root) {
    if (root.trim().isEmpty) return false;
    var normCand = p.normalize(p.absolute(candidate));
    var normRoot = p.normalize(p.absolute(root));
    if (!kIsWeb && Platform.isWindows) {
      normCand = normCand.toLowerCase();
      normRoot = normRoot.toLowerCase();
    }
    if (normCand == normRoot) return true;
    final prefix = normRoot.endsWith(p.separator)
        ? normRoot
        : '$normRoot${p.separator}';
    return normCand.startsWith(prefix);
  }

  /// Validates [targetPath] against active workspace, tempDir, and [allowedFolders].
  /// Returns an error string if blocked, or `null` if permitted.
  static String? validatePathAccess({
    required String targetPath,
    required String workspaceDir,
    required CodingSettingsService settings,
    required bool isWrite,
  }) {
    final resolved = p.normalize(
      p.isAbsolute(targetPath) ? targetPath : p.join(workspaceDir, targetPath),
    );

    // Active workspace and configured scratch directory are always Read & Write
    if (_isInside(resolved, workspaceDir)) return null;
    if (settings.tempDir.trim().isNotEmpty &&
        _isInside(resolved, settings.tempDir.trim())) {
      return null;
    }

    // Most specific matching allowed folder wins
    AllowedFolderEntry? bestMatch;
    int bestLen = -1;
    for (final f in settings.allowedFolders) {
      if (f.path.trim().isEmpty) continue;
      if (_isInside(resolved, f.path)) {
        final len = p.normalize(p.absolute(f.path)).length;
        if (len > bestLen) {
          bestLen = len;
          bestMatch = f;
        }
      }
    }

    if (bestMatch != null) {
      if (isWrite && !bestMatch.allowWrite) {
        return 'Write Permission Denied: "$resolved" is inside read-only allowed folder "${bestMatch.path}". Enable Write in Coding Settings to allow modifications.';
      }
      return null;
    }

    if (settings.allowedFolders.isNotEmpty ||
        settings.outsideWorkspaceAccess == 'deny') {
      return 'Access Denied: "$resolved" is outside the active workspace, scratch directory, and configured Allowed Workspace Folders.';
    }

    return null;
  }

  /// Runs desktop shell hooks for [eventName] (`PreToolUse` / `PostToolUse`).
  static Future<({bool blocked, String output})> runHooks({
    required String eventName,
    required List<CodingHookEntry> hooks,
    required String toolName,
    required Map<String, dynamic> parameters,
    required String workspaceDir,
    String? targetPath,
  }) async {
    if (kIsWeb ||
        !(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      return (blocked: false, output: '');
    }
    final matching = hooks.where((h) => h.matchesTool(toolName)).toList();
    if (matching.isEmpty) return (blocked: false, output: '');

    final env = <String, String>{
      ...Platform.environment,
      'TEALKIT_HOOK_EVENT': eventName,
      'TEALKIT_TOOL_NAME': toolName,
      'TEALKIT_WORKSPACE': workspaceDir,
      'TEALKIT_TOOL_ARGS_JSON': jsonEncode(parameters),
      if (targetPath != null && targetPath.isNotEmpty)
        'TEALKIT_TOOL_PATH': targetPath,
      if (parameters['command'] != null)
        'TEALKIT_TOOL_COMMAND': parameters['command'].toString(),
    };

    final outputs = <String>[];
    for (final hook in matching) {
      try {
        final exe = Platform.isWindows ? 'cmd.exe' : '/bin/sh';
        final args = Platform.isWindows ? ['/c', hook.command] : ['-c', hook.command];
        final proc = await Process.run(
          exe,
          args,
          workingDirectory:
              Directory(workspaceDir).existsSync() ? workspaceDir : null,
          environment: env,
        ).timeout(Duration(seconds: hook.timeoutSeconds));

        final combined = [
          proc.stdout.toString().trim(),
          proc.stderr.toString().trim(),
        ].where((s) => s.isNotEmpty).join('\n');
        if (combined.isNotEmpty) {
          outputs.add('[${hook.matcher}] $combined');
        }
        if (eventName == 'PreToolUse' && proc.exitCode == 2) {
          return (
            blocked: true,
            output: combined.isNotEmpty
                ? combined
                : 'Blocked by PreToolUse hook: ${hook.command}',
          );
        }
      } catch (e) {
        log.warning('[CodingHooks] Error running hook "${hook.command}": $e');
      }
    }

    return (blocked: false, output: outputs.join('\n'));
  }

  /// Auto-loads & merges project instructions from `tealkit_agent.md`,
  /// `AGENTS.md`, `CLAUDE.md`, `.tealkit/AGENTS.md`, and `.claude/CLAUDE.md`.
  static String loadWorkspaceInstructions(String workspaceDir) {
    if (kIsWeb || workspaceDir.trim().isEmpty) return '';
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
      try {
        final file = File(filePath);
        if (file.existsSync()) {
          final text = file.readAsStringSync().trim();
          if (text.isNotEmpty) {
            final label = p.relative(filePath, from: workspaceDir);
            parts.add('### Instructions from $label\n$text');
          }
        }
      } catch (_) {}
    }
    return parts.join('\n\n');
  }
}

/// Snapshot metadata for a single file captured before a Coding Mode turn.
class FlutterCheckpointFile {
  final String absPath;
  final bool existed;
  final String? backupFileName;

  const FlutterCheckpointFile({
    required this.absPath,
    required this.existed,
    this.backupFileName,
  });

  Map<String, dynamic> toJson() => {
        'absPath': absPath,
        'existed': existed,
        if (backupFileName != null) 'backupFileName': backupFileName,
      };

  factory FlutterCheckpointFile.fromJson(Map<String, dynamic> json) =>
      FlutterCheckpointFile(
        absPath: (json['absPath'] ?? '').toString(),
        existed: json['existed'] == true,
        backupFileName: json['backupFileName']?.toString(),
      );
}

class FlutterTurnCheckpoint {
  final String turnId;
  final DateTime timestamp;
  final String promptPreview;
  final int messageCountBeforeTurn;
  final List<FlutterCheckpointFile> files;

  const FlutterTurnCheckpoint({
    required this.turnId,
    required this.timestamp,
    required this.promptPreview,
    required this.messageCountBeforeTurn,
    required this.files,
  });

  Map<String, dynamic> toJson() => {
        'turnId': turnId,
        'timestamp': timestamp.toIso8601String(),
        'promptPreview': promptPreview,
        'messageCountBeforeTurn': messageCountBeforeTurn,
        'files': files.map((f) => f.toJson()).toList(),
      };

  factory FlutterTurnCheckpoint.fromJson(Map<String, dynamic> json) =>
      FlutterTurnCheckpoint(
        turnId: (json['turnId'] ?? '').toString(),
        timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
            DateTime.now(),
        promptPreview: (json['promptPreview'] ?? '').toString(),
        messageCountBeforeTurn:
            (json['messageCountBeforeTurn'] as num?)?.toInt() ?? 0,
        files: ((json['files'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) =>
                FlutterCheckpointFile.fromJson(Map<String, dynamic>.from(m)))
            .where((f) => f.absPath.isNotEmpty)
            .toList(),
      );
}

class FlutterRewindResult {
  final int messageCountBeforeTurn;
  final List<String> restoredFiles;
  final List<String> deletedFiles;

  const FlutterRewindResult({
    required this.messageCountBeforeTurn,
    required this.restoredFiles,
    required this.deletedFiles,
  });
}

class _PreTurnGitFile {
  final String gitRelPath;
  final String absPath;
  final bool existed;
  final String? preBackupPath;
  final int length;

  const _PreTurnGitFile({
    required this.gitRelPath,
    required this.absPath,
    required this.existed,
    this.preBackupPath,
    this.length = 0,
  });
}

/// Manages per-turn file snapshots under `<workspace>/.tealkit/checkpoints/` for
/// Desktop Coding Mode so users can rewind code edits + chat history cleanly.
///
/// Captures both direct Dart tool edits (`snapshotFileBeforeEdit`) and external
/// edits made by subprocess agents such as Claude Code (`Edit`/`Write`/`Bash`)
/// or `terminal_exec` via lightweight Git working-tree diff snapshotting.
class FlutterCheckpointManager {
  static final FlutterCheckpointManager instance = FlutterCheckpointManager._();
  FlutterCheckpointManager._();

  static const int _maxCheckpoints = 25;
  static const int _maxGitSnapshotBytes = 10 * 1024 * 1024; // 10 MB per file

  String _workspaceDir = '';
  String? _activeTurnId;
  int _activeMessageCountBefore = 0;
  String _activePromptPreview = '';
  DateTime _activeTurnStarted = DateTime.now();
  final Set<String> _activeRecordedKeys = {};
  final List<FlutterCheckpointFile> _activeFiles = [];
  final List<FlutterTurnCheckpoint> _checkpoints = [];

  // Git working-tree state captured at beginTurn() so edits made outside Dart
  // tools (e.g. Claude Code Edit/Write/Bash or terminal_exec) are snapshotted.
  String? _turnGitRoot;
  String? _turnStartHead;
  final Map<String, _PreTurnGitFile> _turnPreDirtyFiles = {};

  Directory get _rootDir =>
      Directory(p.join(_workspaceDir, '.tealkit', 'checkpoints'));
  String get _indexPath => p.join(_rootDir.path, 'index.json');

  void setWorkspace(String workspaceDir) {
    final norm = workspaceDir.trim();
    if (norm == _workspaceDir) return;
    _workspaceDir = norm;
    _activeTurnId = null;
    _activeRecordedKeys.clear();
    _activeFiles.clear();
    _turnGitRoot = null;
    _turnStartHead = null;
    _turnPreDirtyFiles.clear();
    _checkpoints.clear();
    _loadIndex();
  }

  void _loadIndex() {
    if (kIsWeb || _workspaceDir.isEmpty) return;
    try {
      final f = File(_indexPath);
      if (!f.existsSync()) return;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is List) {
        _checkpoints
          ..clear()
          ..addAll(
            decoded
                .whereType<Map>()
                .map((m) => FlutterTurnCheckpoint.fromJson(
                      Map<String, dynamic>.from(m),
                    ))
                .where((c) => c.turnId.isNotEmpty),
          );
      }
    } catch (_) {}
  }

  void _saveIndex() {
    if (kIsWeb || _workspaceDir.isEmpty) return;
    try {
      _rootDir.createSync(recursive: true);
      final tmp = File('$_indexPath.tmp');
      tmp.writeAsStringSync(
        const JsonEncoder.withIndent('  ')
            .convert(_checkpoints.map((c) => c.toJson()).toList()),
      );
      tmp.renameSync(_indexPath);
    } catch (_) {}
  }

  String _normKey(String absPath) =>
      Platform.isWindows ? absPath.toLowerCase() : absPath;

  bool _isInternalTealKitPath(String gitRelPath) {
    final norm = gitRelPath.replaceAll('\\', '/');
    return norm == '.tealkit' ||
        norm.startsWith('.tealkit/') ||
        norm.contains('/.tealkit/') ||
        norm == '.git' ||
        norm.startsWith('.git/');
  }

  String? _runGitText(List<String> args, String cwd) {
    try {
      final res = Process.runSync(
        'git',
        args,
        workingDirectory: cwd,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (res.exitCode != 0) return null;
      return (res.stdout as String?)?.trim();
    } catch (_) {
      return null;
    }
  }

  List<int>? _runGitBytes(List<String> args, String cwd) {
    try {
      final res = Process.runSync(
        'git',
        args,
        workingDirectory: cwd,
        stdoutEncoding: null,
        stderrEncoding: utf8,
      );
      if (res.exitCode != 0) return null;
      final out = res.stdout;
      if (out is List<int>) return out;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Parses `git status --porcelain=v1 -z -uall` into a map of gitRelPath -> XY status.
  Map<String, String> _readGitStatusPorcelain(String gitRoot) {
    final out = <String, String>{};
    try {
      final res = Process.runSync(
        'git',
        const ['status', '--porcelain=v1', '-z', '-uall'],
        workingDirectory: gitRoot,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (res.exitCode != 0) return out;
      final raw = res.stdout as String? ?? '';
      if (raw.isEmpty) return out;

      final entries = raw.split('\x00');
      int i = 0;
      while (i < entries.length) {
        final entry = entries[i++];
        if (entry.length < 4) continue;
        final xy = entry.substring(0, 2);
        final path1 = entry.substring(3).replaceAll('\\', '/');
        if (path1.isNotEmpty && !_isInternalTealKitPath(path1)) {
          out[path1] = xy;
        }
        // Renames/copies emit a second NUL-terminated original path right after.
        if ((xy[0] == 'R' || xy[0] == 'C' || xy[1] == 'R' || xy[1] == 'C') &&
            i < entries.length) {
          final origPath = entries[i++].replaceAll('\\', '/');
          if (origPath.isNotEmpty && !_isInternalTealKitPath(origPath)) {
            out.putIfAbsent(origPath, () => ' D');
          }
        }
      }
    } catch (_) {}
    return out;
  }

  bool _filesIdentical(File a, File b) {
    try {
      if (a.lengthSync() != b.lengthSync()) return false;
      final bytesA = a.readAsBytesSync();
      final bytesB = b.readAsBytesSync();
      if (bytesA.length != bytesB.length) return false;
      for (int i = 0; i < bytesA.length; i++) {
        if (bytesA[i] != bytesB[i]) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  void _capturePreTurnGitState(String turnId) {
    _turnGitRoot = null;
    _turnStartHead = null;
    _turnPreDirtyFiles.clear();

    final gitRoot = _runGitText(
      const ['rev-parse', '--show-toplevel'],
      _workspaceDir,
    );
    if (gitRoot == null || gitRoot.isEmpty || !Directory(gitRoot).existsSync()) {
      return;
    }
    _turnGitRoot = p.normalize(gitRoot);
    _turnStartHead = _runGitText(const ['rev-parse', '--verify', 'HEAD'], _turnGitRoot!);

    final status = _readGitStatusPorcelain(_turnGitRoot!);
    if (status.isEmpty) return;

    final preDir = Directory(p.join(_rootDir.path, _safe(turnId), '_pre'));
    int idx = 0;
    for (final relPath in status.keys) {
      final absPath = p.normalize(p.join(_turnGitRoot!, relPath));
      final key = _normKey(absPath);
      final file = File(absPath);
      if (file.existsSync()) {
        try {
          final len = file.lengthSync();
          if (len <= _maxGitSnapshotBytes) {
            preDir.createSync(recursive: true);
            final preBakPath = p.join(preDir.path, 'pre_${idx++}.bak');
            file.copySync(preBakPath);
            _turnPreDirtyFiles[key] = _PreTurnGitFile(
              gitRelPath: relPath,
              absPath: absPath,
              existed: true,
              preBackupPath: preBakPath,
              length: len,
            );
          }
        } catch (_) {}
      } else {
        _turnPreDirtyFiles[key] = _PreTurnGitFile(
          gitRelPath: relPath,
          absPath: absPath,
          existed: false,
        );
      }
    }
  }

  void _capturePostTurnGitDiff(String turnId) {
    final gitRoot = _turnGitRoot;
    if (gitRoot == null || gitRoot.isEmpty) return;

    final preDir = Directory(p.join(_rootDir.path, _safe(turnId), '_pre'));
    try {
      final postStatus = _readGitStatusPorcelain(gitRoot);
      final postHead = _runGitText(const ['rev-parse', '--verify', 'HEAD'], gitRoot);

      // Collect all git-relative paths touched during this turn:
      // post-turn dirty/untracked + pre-turn dirty + committed diffs if HEAD moved.
      final candidateRelPaths = <String>{
        ...postStatus.keys,
        for (final pre in _turnPreDirtyFiles.values) pre.gitRelPath,
      };
      if (_turnStartHead != null &&
          postHead != null &&
          _turnStartHead != postHead) {
        final diffOut = _runGitText(
          ['diff', '--name-only', _turnStartHead!, postHead],
          gitRoot,
        );
        if (diffOut != null && diffOut.isNotEmpty) {
          for (final line in diffOut.split(RegExp(r'\r?\n'))) {
            final rel = line.trim().replaceAll('\\', '/');
            if (rel.isNotEmpty && !_isInternalTealKitPath(rel)) {
              candidateRelPaths.add(rel);
            }
          }
        }
      }

      final turnDir = Directory(p.join(_rootDir.path, _safe(turnId)));

      for (final relPath in candidateRelPaths) {
        final absPath = p.normalize(p.join(gitRoot, relPath));
        final key = _normKey(absPath);
        if (_activeRecordedKeys.contains(key)) continue;

        final pre = _turnPreDirtyFiles[key];
        final currentFile = File(absPath);
        final existsNow = currentFile.existsSync();

        if (pre != null) {
          // File was already dirty/untracked before this turn: only snapshot if
          // its contents or existence actually changed during this turn.
          bool changed = false;
          if (pre.existed != existsNow) {
            changed = true;
          } else if (pre.existed && pre.preBackupPath != null) {
            final preBak = File(pre.preBackupPath!);
            changed = !preBak.existsSync() || !_filesIdentical(preBak, currentFile);
          }
          if (!changed) continue;

          _activeRecordedKeys.add(key);
          if (pre.existed && pre.preBackupPath != null) {
            final preBak = File(pre.preBackupPath!);
            if (preBak.existsSync()) {
              turnDir.createSync(recursive: true);
              final bakName = 'file_${_activeFiles.length}.bak';
              preBak.copySync(p.join(turnDir.path, bakName));
              _activeFiles.add(FlutterCheckpointFile(
                absPath: absPath,
                existed: true,
                backupFileName: bakName,
              ));
            }
          } else {
            _activeFiles.add(FlutterCheckpointFile(
              absPath: absPath,
              existed: false,
            ));
          }
          continue;
        }

        // File was clean (or non-existent) at turn start.
        final xy = postStatus[relPath] ?? '';
        final existedAtStartHead = _turnStartHead != null &&
            _runGitText(
                  ['cat-file', '-e', '$_turnStartHead:$relPath'],
                  gitRoot,
                ) !=
                null;

        if (!existedAtStartHead) {
          // Newly created file during this turn (untracked or newly committed).
          if (existsNow || xy == '??') {
            _activeRecordedKeys.add(key);
            _activeFiles.add(FlutterCheckpointFile(
              absPath: absPath,
              existed: false,
            ));
          }
        } else {
          // Tracked file that was clean at _turnStartHead and modified/deleted
          // during this turn: restore exact pre-turn bytes from _turnStartHead.
          final headBytes = _runGitBytes(
            ['show', '$_turnStartHead:$relPath'],
            gitRoot,
          );
          if (headBytes != null && headBytes.length <= _maxGitSnapshotBytes) {
            _activeRecordedKeys.add(key);
            turnDir.createSync(recursive: true);
            final bakName = 'file_${_activeFiles.length}.bak';
            File(p.join(turnDir.path, bakName)).writeAsBytesSync(headBytes);
            _activeFiles.add(FlutterCheckpointFile(
              absPath: absPath,
              existed: true,
              backupFileName: bakName,
            ));
          }
        }
      }
    } catch (_) {
      // Never block turn finalization on git errors
    } finally {
      try {
        if (preDir.existsSync()) preDir.deleteSync(recursive: true);
      } catch (_) {}
      _turnGitRoot = null;
      _turnStartHead = null;
      _turnPreDirtyFiles.clear();
    }
  }

  void beginTurn({
    required int messageCountBeforeTurn,
    required String promptPreview,
  }) {
    if (kIsWeb || _workspaceDir.isEmpty) return;
    _activeTurnId = 'turn_${DateTime.now().millisecondsSinceEpoch}';
    _activeMessageCountBefore = messageCountBeforeTurn;
    final clean = promptPreview.trim().split('\n').first.trim();
    _activePromptPreview =
        clean.length > 85 ? '${clean.substring(0, 82)}...' : clean;
    _activeTurnStarted = DateTime.now();
    _activeRecordedKeys.clear();
    _activeFiles.clear();
    _capturePreTurnGitState(_activeTurnId!);
  }

  void snapshotFileBeforeEdit(String rawPath) {
    if (kIsWeb || _workspaceDir.isEmpty || rawPath.trim().isEmpty) return;
    _activeTurnId ??= 'turn_${DateTime.now().millisecondsSinceEpoch}';

    final absPath = p.normalize(
      p.isAbsolute(rawPath.trim())
          ? rawPath.trim()
          : p.join(_workspaceDir, rawPath.trim()),
    );
    final key = _normKey(absPath);
    if (_activeRecordedKeys.contains(key)) return;
    _activeRecordedKeys.add(key);

    try {
      final f = File(absPath);
      if (f.existsSync()) {
        final turnDir =
            Directory(p.join(_rootDir.path, _safe(_activeTurnId!)));
        turnDir.createSync(recursive: true);
        final bakName = 'file_${_activeFiles.length}.bak';
        f.copySync(p.join(turnDir.path, bakName));
        _activeFiles.add(FlutterCheckpointFile(
          absPath: absPath,
          existed: true,
          backupFileName: bakName,
        ));
      } else {
        _activeFiles.add(FlutterCheckpointFile(
          absPath: absPath,
          existed: false,
        ));
      }
    } catch (_) {}
  }

  void finalizeTurn() {
    final tid = _activeTurnId;
    if (tid == null || kIsWeb || _workspaceDir.isEmpty) return;
    _activeTurnId = null;

    _capturePostTurnGitDiff(tid);

    final cp = FlutterTurnCheckpoint(
      turnId: tid,
      timestamp: _activeTurnStarted,
      promptPreview: _activePromptPreview.isEmpty
          ? 'Coding Turn'
          : _activePromptPreview,
      messageCountBeforeTurn: _activeMessageCountBefore,
      files: List<FlutterCheckpointFile>.from(_activeFiles),
    );
    _activeRecordedKeys.clear();
    _activeFiles.clear();

    if (cp.files.isEmpty) {
      _deleteDir(tid);
    }

    _checkpoints.removeWhere((c) => c.turnId == tid);
    _checkpoints.add(cp);
    while (_checkpoints.length > _maxCheckpoints) {
      final old = _checkpoints.removeAt(0);
      _deleteDir(old.turnId);
    }
    _saveIndex();
  }

  List<FlutterTurnCheckpoint> listCheckpoints() =>
      List.unmodifiable(_checkpoints.reversed);

  FlutterRewindResult? rewindToTurn(String turnId) {
    final idx = _checkpoints.indexWhere((c) => c.turnId == turnId);
    if (idx < 0) return null;

    final toRollback = _checkpoints.sublist(idx);
    final restored = <String>[];
    final deleted = <String>[];

    for (int i = toRollback.length - 1; i >= 0; i--) {
      final cp = toRollback[i];
      final turnDir = Directory(p.join(_rootDir.path, _safe(cp.turnId)));
      for (final rec in cp.files) {
        try {
          final target = File(rec.absPath);
          if (rec.existed && rec.backupFileName != null) {
            final bak = File(p.join(turnDir.path, rec.backupFileName!));
            if (bak.existsSync()) {
              target.parent.createSync(recursive: true);
              bak.copySync(target.path);
              if (!restored.contains(rec.absPath)) restored.add(rec.absPath);
            }
          } else if (!rec.existed && target.existsSync()) {
            target.deleteSync();
            if (!deleted.contains(rec.absPath)) deleted.add(rec.absPath);
          }
        } catch (_) {}
      }
      _deleteDir(cp.turnId);
    }

    final msgIdx = toRollback.first.messageCountBeforeTurn;
    _checkpoints.removeRange(idx, _checkpoints.length);
    _saveIndex();

    return FlutterRewindResult(
      messageCountBeforeTurn: msgIdx,
      restoredFiles: restored,
      deletedFiles: deleted,
    );
  }

  void _deleteDir(String turnId) {
    try {
      final d = Directory(p.join(_rootDir.path, _safe(turnId)));
      if (d.existsSync()) d.deleteSync(recursive: true);
    } catch (_) {}
  }

  String _safe(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
}

/// Decorates any desktop coding [McpLocalTool] to enforce Allowed Folders,
/// Granular Permission Rules (`deny`), `PreToolUse` / `PostToolUse` hooks,
/// and automatic pre-edit file checkpointing.
class GuardedCodingTool extends McpLocalTool {
  final McpLocalTool inner;
  final String workspaceDir;

  GuardedCodingTool({required this.inner, required this.workspaceDir});

  @override
  String get name => inner.name;

  @override
  String get description => inner.description;

  @override
  ToolRiskLevel get riskLevel => inner.riskLevel;

  @override
  Map<String, dynamic> get inputSchema => inner.inputSchema;

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final settings = CodingSettingsService.instance;
    final targetPath =
        CodingWorkspaceGuard.extractPathFromArguments(name, arguments);
    final isWrite = CodingWorkspaceGuard.isWriteTool(name) ||
        riskLevel == ToolRiskLevel.write ||
        riskLevel == ToolRiskLevel.delete;

    // 1. Enforce Allowed Workspace Folders, Scratch Dir & Outside-Workspace policy
    if (targetPath != null && targetPath.isNotEmpty) {
      final err = CodingWorkspaceGuard.validatePathAccess(
        targetPath: targetPath,
        workspaceDir: workspaceDir,
        settings: settings,
        isWrite: isWrite,
      );
      if (err != null) {
        return MCPToolResult.error(err);
      }
    }

    // 2. Enforce granular deny rules
    final ruleMatch = settings.permissionRules.evaluate(name, arguments);
    if (ruleMatch != null &&
        ruleMatch.decision == CodingPermissionRuleDecision.deny) {
      return MCPToolResult.error(
        '🚫 Blocked $name by permission deny rule: ${ruleMatch.matchedRule}',
      );
    }

    // 3. Run PreToolUse lifecycle hooks (exit code 2 blocks execution)
    if (settings.hooks.preToolUse.isNotEmpty) {
      final preRes = await CodingWorkspaceGuard.runHooks(
        eventName: 'PreToolUse',
        hooks: settings.hooks.preToolUse,
        toolName: name,
        parameters: arguments,
        workspaceDir: workspaceDir,
        targetPath: targetPath,
      );
      if (preRes.blocked) {
        return MCPToolResult.error(
          '🪝 PreToolUse hook blocked $name: ${preRes.output}',
        );
      }
    }

    // 4. Snapshot target file before write/delete for per-turn Rewind
    if (isWrite && targetPath != null && targetPath.isNotEmpty) {
      FlutterCheckpointManager.instance.snapshotFileBeforeEdit(targetPath);
    }

    // 5. Execute inner tool
    final result = await inner.execute(arguments);

    // 6. Run PostToolUse lifecycle hooks
    if (settings.hooks.postToolUse.isNotEmpty) {
      final postRes = await CodingWorkspaceGuard.runHooks(
        eventName: 'PostToolUse',
        hooks: settings.hooks.postToolUse,
        toolName: name,
        parameters: arguments,
        workspaceDir: workspaceDir,
        targetPath: targetPath,
      );
      if (postRes.output.trim().isNotEmpty) {
        log.info('[CodingHooks] PostToolUse ($name): ${postRes.output.trim()}');
      }
    }

    return result;
  }
}

typedef FlutterAskUserHandler = Future<Map<String, String>?> Function(
  List<Map<String, dynamic>> questions,
);

/// Built-in structured clarifying question tool (`ask_user_question`) for
/// Flutter Coding Mode (renders a clickable radio/checkbox Material dialog).
class FlutterAskUserQuestionTool extends McpLocalTool {
  final FlutterAskUserHandler onAsk;

  FlutterAskUserQuestionTool({required this.onAsk});

  @override
  String get name => 'ask_user_question';

  @override
  String get description =>
      'Ask the user 1–4 structured multiple-choice questions (with clickable options and an optional custom text answer) to clarify requirements, architecture, or scope before implementing.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.read;

  @override
  Map<String, dynamic> get inputSchema => {
        'type': 'object',
        'properties': {
          'questions': {
            'type': 'array',
            'description': 'List of 1 to 4 structured questions.',
            'items': {
              'type': 'object',
              'properties': {
                'question': {'type': 'string'},
                'header': {'type': 'string'},
                'multiSelect': {'type': 'boolean'},
                'options': {
                  'type': 'array',
                  'items': {
                    'type': 'object',
                    'properties': {
                      'label': {'type': 'string'},
                      'description': {'type': 'string'},
                    },
                    'required': ['label'],
                  },
                },
              },
              'required': ['question', 'options'],
            },
          },
        },
        'required': ['questions'],
      };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final raw = arguments['questions'];
    if (raw is! List || raw.isEmpty) {
      return MCPToolResult.error(
        'Parameter "questions" must be a non-empty list of question objects.',
      );
    }

    final normalized = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final qText = (item['question'] ?? '').toString().trim();
      if (qText.isEmpty) continue;
      final rawOpts = item['options'] is List ? item['options'] as List : const [];
      final opts = <Map<String, dynamic>>[];
      for (final o in rawOpts) {
        if (o is Map) {
          final lbl = (o['label'] ?? o['value'] ?? '').toString().trim();
          if (lbl.isNotEmpty) {
            opts.add({
              'label': lbl,
              if (o['description'] != null &&
                  o['description'].toString().trim().isNotEmpty)
                'description': o['description'].toString().trim(),
            });
          }
        } else if (o is String && o.trim().isNotEmpty) {
          opts.add({'label': o.trim()});
        }
      }
      normalized.add({
        'question': qText,
        if (item['header'] != null && item['header'].toString().trim().isNotEmpty)
          'header': item['header'].toString().trim(),
        'multiSelect':
            item['multiSelect'] == true || item['multi_select'] == true,
        'options': opts,
      });
    }

    if (normalized.isEmpty) {
      return MCPToolResult.error('No valid questions found in "questions".');
    }

    final answers = await onAsk(normalized);
    if (answers == null) {
      return MCPToolResult.text(
        'The user dismissed the question dialog and may reply directly in chat.',
      );
    }

    final sb = StringBuffer('User answers:\n');
    for (final q in normalized) {
      final qText = q['question'] as String;
      final header = q['header']?.toString();
      final ans = answers[qText] ?? '(no answer)';
      sb.writeln('- ${header != null ? "[$header] " : ""}$qText => $ans');
    }
    return MCPToolResult.text(sb.toString().trim());
  }
}
