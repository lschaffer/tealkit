import 'dart:convert';
import 'dart:io';

/// Decision produced by matching granular [PermissionRulesConfig] patterns.
enum PermissionRuleDecision { allow, ask, deny }

/// Granular per-command / per-path permission rules stored in `config.yaml`:
/// ```yaml
/// permission_rules:
///   allow:
///     - "terminal_exec(git status:*)"
///     - "terminal_exec(dotnet test:*)"
///     - "fs_read_file(C:/projects/shared/**)"
///   ask:
///     - "terminal_exec(git push:*)"
///   deny:
///     - "terminal_exec(rm -rf:*)"
/// ```
class PermissionRulesConfig {
  final List<String> allow;
  final List<String> ask;
  final List<String> deny;

  const PermissionRulesConfig({
    this.allow = const [],
    this.ask = const [],
    this.deny = const [],
  });

  bool get isEmpty => allow.isEmpty && ask.isEmpty && deny.isEmpty;

  Map<String, dynamic> toMap() => {
        'allow': List<String>.from(allow),
        'ask': List<String>.from(ask),
        'deny': List<String>.from(deny),
      };

  factory PermissionRulesConfig.fromMap(Map? raw) {
    if (raw == null) return const PermissionRulesConfig();
    List<String> parseList(dynamic v) {
      if (v is! List) return const [];
      return v
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }

    return PermissionRulesConfig(
      allow: parseList(raw['allow']),
      ask: parseList(raw['ask']),
      deny: parseList(raw['deny']),
    );
  }

  /// Evaluates rules with strict precedence: `deny` > `ask` > `allow`.
  /// Returns `null` if no rule matched (caller falls back to category flags).
  ({PermissionRuleDecision decision, String matchedRule})? evaluate(
    String toolName,
    Map<String, dynamic> parameters,
  ) {
    for (final rule in deny) {
      if (matchesRule(rule, toolName, parameters)) {
        return (decision: PermissionRuleDecision.deny, matchedRule: rule);
      }
    }
    for (final rule in ask) {
      if (matchesRule(rule, toolName, parameters)) {
        return (decision: PermissionRuleDecision.ask, matchedRule: rule);
      }
    }
    for (final rule in allow) {
      if (matchesRule(rule, toolName, parameters)) {
        return (decision: PermissionRuleDecision.allow, matchedRule: rule);
      }
    }
    return null;
  }

  /// Matches a single rule such as:
  /// - `terminal_exec` (any call to `terminal_exec`)
  /// - `terminal_exec(git status:*)` (command starts with `git status`)
  /// - `terminal_exec(*--force*)` (glob match against command)
  /// - `fs_write_file(C:/projects/shared/**)` (glob match against file path)
  /// - `Bash(git status:*)` / `Read(...)` / `Write(...)` / `Edit(...)` aliases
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
    // Friendly Claude-style aliases mapped to TealKit native tools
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
    if (r == 'websearch' && a == 'web_search') {
      return true;
    }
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

    // Support Claude-style prefix syntax: `git status:*` matches `git status` or `git status --short`
    if (normPat.endsWith(':*')) {
      final prefix = normPat.substring(0, normPat.length - 2).trim();
      final lowerVal = normVal.toLowerCase();
      final lowerPrefix = prefix.toLowerCase();
      return lowerVal == lowerPrefix ||
          lowerVal.startsWith('$lowerPrefix ') ||
          lowerVal.startsWith('$lowerPrefix\t') ||
          lowerVal.startsWith('$lowerPrefix/');
    }

    // Normalize `//c/foo` (Claude Git-Bash path prefix) to `c:/foo`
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

/// A single shell hook triggered before or after tool execution.
class LifecycleHookEntry {
  /// Tool matcher: exact name, glob (`fs_*`), pipe-separated (`fs_write_file|fs_replace_text`), or `*`.
  final String matcher;

  /// Shell command executed in the workspace root.
  final String command;

  /// Execution timeout in seconds (default 30s).
  final int timeoutSeconds;

  const LifecycleHookEntry({
    required this.matcher,
    required this.command,
    this.timeoutSeconds = 30,
  });

  Map<String, dynamic> toMap() => {
        'matcher': matcher,
        'command': command,
        'timeout_seconds': timeoutSeconds,
      };

  factory LifecycleHookEntry.fromMap(Map raw) => LifecycleHookEntry(
        matcher: (raw['matcher'] ?? '*').toString().trim(),
        command: (raw['command'] ?? '').toString().trim(),
        timeoutSeconds:
            (int.tryParse(raw['timeout_seconds']?.toString() ?? '30') ?? 30)
                .clamp(1, 300),
      );

  bool matchesTool(String toolName) {
    final m = matcher.trim();
    if (m.isEmpty || m == '*') return true;
    for (final part in m.split(RegExp(r'[|,]'))) {
      final p = part.trim();
      if (p.isEmpty) continue;
      if (PermissionRulesConfig.matchesRule(p, toolName, const {})) {
        return true;
      }
    }
    return false;
  }
}

/// Lifecycle hooks configuration (`hooks:` section in `config.yaml`).
class LifecycleHooksConfig {
  final List<LifecycleHookEntry> preToolUse;
  final List<LifecycleHookEntry> postToolUse;

  const LifecycleHooksConfig({
    this.preToolUse = const [],
    this.postToolUse = const [],
  });

  bool get isEmpty => preToolUse.isEmpty && postToolUse.isEmpty;

  Map<String, dynamic> toMap() => {
        'pre_tool_use': preToolUse.map((h) => h.toMap()).toList(),
        'post_tool_use': postToolUse.map((h) => h.toMap()).toList(),
      };

  factory LifecycleHooksConfig.fromMap(Map? raw) {
    if (raw == null) return const LifecycleHooksConfig();
    List<LifecycleHookEntry> parseList(dynamic v) {
      if (v is! List) return const [];
      return v
          .whereType<Map>()
          .map(LifecycleHookEntry.fromMap)
          .where((h) => h.command.isNotEmpty)
          .toList();
    }

    return LifecycleHooksConfig(
      preToolUse: parseList(raw['pre_tool_use'] ?? raw['PreToolUse']),
      postToolUse: parseList(raw['post_tool_use'] ?? raw['PostToolUse']),
    );
  }
}

class HookExecutionResult {
  final bool blocked;
  final String output;
  final int exitCode;
  final String command;

  const HookExecutionResult({
    required this.blocked,
    required this.output,
    required this.exitCode,
    required this.command,
  });
}

/// Executes `PreToolUse` / `PostToolUse` shell hooks safely with environment variables.
class LifecycleHooksRunner {
  /// Runs all matching hooks for [eventName] (`PreToolUse` or `PostToolUse`).
  ///
  /// For `PreToolUse`, exit code `2` blocks the tool call immediately (matching
  /// Claude Code hook semantics).
  static Future<HookExecutionResult> runHooks({
    required String eventName,
    required List<LifecycleHookEntry> hooks,
    required String toolName,
    required Map<String, dynamic> parameters,
    required String workspaceDir,
    String? targetPath,
  }) async {
    final matching = hooks.where((h) => h.matchesTool(toolName)).toList();
    if (matching.isEmpty) {
      return const HookExecutionResult(
        blocked: false,
        output: '',
        exitCode: 0,
        command: '',
      );
    }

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
        final String exe;
        final List<String> args;
        if (Platform.isWindows) {
          exe = 'cmd.exe';
          args = ['/c', hook.command];
        } else {
          exe = '/bin/sh';
          args = ['-c', hook.command];
        }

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
          return HookExecutionResult(
            blocked: true,
            output: combined.isNotEmpty
                ? combined
                : 'Blocked by PreToolUse hook: ${hook.command}',
            exitCode: 2,
            command: hook.command,
          );
        }
      } catch (e) {
        outputs.add('[${hook.matcher}] Hook error: $e');
      }
    }

    return HookExecutionResult(
      blocked: false,
      output: outputs.join('\n'),
      exitCode: 0,
      command: matching.map((h) => h.command).join('; '),
    );
  }
}
