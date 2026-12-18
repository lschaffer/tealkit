import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp_core/dart_mcp_core.dart'
    show PermissionMode, TerminalExecTool;
import 'package:flutter/foundation.dart';
import 'package:flutter_ui_mcp_core/flutter_ui_mcp_core.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tealkit_api/tealkit_api.dart';

import 'app_logger.dart';
import 'coding_guard_service.dart';
import 'session_service.dart';
export 'coding_guard_service.dart';

/// Represents an additional workspace folder whitelisted for coding tools.
class AllowedFolderEntry {
  final String path;
  final bool allowWrite;

  const AllowedFolderEntry({required this.path, this.allowWrite = false});

  AllowedFolderEntry copyWith({String? path, bool? allowWrite}) =>
      AllowedFolderEntry(
        path: path ?? this.path,
        allowWrite: allowWrite ?? this.allowWrite,
      );

  Map<String, dynamic> toJson() => {'path': path, 'allow_write': allowWrite};

  factory AllowedFolderEntry.fromJson(Map<String, dynamic> map) =>
      AllowedFolderEntry(
        path: (map['path'] ?? '').toString().trim(),
        allowWrite: map['allow_write'] == true || map['allowWrite'] == true,
      );
}

/// Persistent settings for Coding Mode & Agent execution limits.
///
/// Stored locally in [SharedPreferences] and optionally synchronized with
/// TealKit Server (`GET/PUT /api/v1/coding/settings`) when running in Server Mode.
class CodingSettingsService extends ChangeNotifier {
  static final CodingSettingsService instance = CodingSettingsService._();
  CodingSettingsService._();

  static const _kMaxToolIterations = 'coding_pref_max_tool_iterations';
  static const _kMaxSessionTurns = 'coding_pref_max_session_turns';
  static const _kTurnLimit = 'coding_pref_turn_limit';
  static const _kMaxSessionSizeMb = 'coding_pref_max_session_size_mb';
  static const _kMaxSessionFiles = 'coding_pref_max_session_files';
  static const _kMaxReloadMessages = 'coding_pref_max_reload_messages';
  static const _kCompressionThreshold = 'coding_pref_compression_threshold';
  static const _kProgressiveMcpDiscovery =
      'coding_pref_progressive_mcp_discovery';
  static const _kEnableEpisodicMemory = 'coding_pref_enable_episodic_memory';
  static const _kEnableSubAgents = 'coding_pref_enable_sub_agents';
  static const _kPermissionMode = 'coding_pref_permission_mode';
  static const _kAutoApproveRead = 'coding_pref_auto_approve_read';
  static const _kAutoApproveWrite = 'coding_pref_auto_approve_write';
  static const _kAutoApproveDelete = 'coding_pref_auto_approve_delete';
  static const _kAutoApproveExecute = 'coding_pref_auto_approve_execute';
  static const _kAutoApproveNetwork = 'coding_pref_auto_approve_network';
  static const _kTerminalShell = 'coding_pref_terminal_shell';
  static const _kTempDir = 'coding_pref_temp_dir';
  static const _kAllowedFolders = 'coding_pref_allowed_folders';
  static const _kOutsideWorkspaceAccess = 'coding_pref_outside_workspace_access';
  static const _kPermissionRules = 'coding_pref_permission_rules';
  static const _kLifecycleHooks = 'coding_pref_lifecycle_hooks';

  /// Default scratch directory outside Git repos for temporary scripts & logs.
  static String defaultTempDirForPlatform() {
    if (!kIsWeb && Platform.isWindows) return r'C:\temp\tealkit';
    return '/tmp/tealkit';
  }

  /// Detects Git Bash on Windows via PATH or standard Git for Windows install
  /// directories, skipping the WSL `System32\bash.exe` shim.
  static String? detectGitBashOnWindows() {
    if (kIsWeb || !Platform.isWindows) return null;
    final candidates = <String>[];
    final rawPath =
        Platform.environment['PATH'] ?? Platform.environment['Path'] ?? '';
    for (final rawEntry in rawPath.split(';')) {
      final dir = rawEntry.trim().replaceAll('"', '');
      if (dir.isEmpty) continue;
      final lower = dir.toLowerCase();
      if (lower.contains('system32') || lower.contains('windowsapps')) continue;

      final gitBashExe = p.join(dir, 'git-bash.exe');
      if (File(gitBashExe).existsSync()) {
        candidates.addAll([
          p.join(dir, 'bin', 'bash.exe'),
          p.join(dir, 'usr', 'bin', 'bash.exe'),
          gitBashExe,
        ]);
      }

      final bashExe = p.join(dir, 'bash.exe');
      if (lower.contains('git') && File(bashExe).existsSync()) {
        candidates.add(bashExe);
      }

      final gitExe = p.join(dir, 'git.exe');
      if (File(gitExe).existsSync()) {
        final parent = p.dirname(dir);
        candidates.addAll([
          p.join(parent, 'bin', 'bash.exe'),
          p.join(parent, 'usr', 'bin', 'bash.exe'),
        ]);
      }
    }

    final progFiles = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
    final progFilesX86 =
        Platform.environment['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)';
    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
    candidates.addAll([
      p.join(progFiles, 'Git', 'bin', 'bash.exe'),
      p.join(progFiles, 'Git', 'usr', 'bin', 'bash.exe'),
      p.join(progFilesX86, 'Git', 'bin', 'bash.exe'),
      p.join(progFilesX86, 'Git', 'usr', 'bin', 'bash.exe'),
      if (localAppData.isNotEmpty) ...[
        p.join(localAppData, 'Programs', 'Git', 'bin', 'bash.exe'),
        p.join(localAppData, 'Programs', 'Git', 'usr', 'bin', 'bash.exe'),
      ],
    ]);

    for (final c in candidates) {
      try {
        if (File(c).existsSync()) return c;
      } catch (_) {}
    }
    return null;
  }

  static String get defaultShell {
    if (!kIsWeb && Platform.isWindows && detectGitBashOnWindows() != null) {
      return 'git-bash';
    }
    return TerminalExecTool.defaultShellForPlatform(
      operatingSystem: kIsWeb ? 'linux' : Platform.operatingSystem,
    );
  }

  bool _loaded = false;
  bool _syncedFromServer = false;

  /// Max tool call iterations per user turn (0 = unlimited).
  int _maxToolIterations = 50;

  /// Max session conversation turns before auto-rotation.
  int _maxSessionTurns = 500;

  /// Hard turn limit per session (0 = unlimited).
  int _turnLimit = 0;

  /// Max auto-saved session file size in MB.
  int _maxSessionSizeMb = 10;

  /// Max number of auto-saved session files to keep before deleting the oldest (1–100).
  int _maxSessionFiles = 10;

  /// Max number of recent messages to restore when reloading/continuing a session (10–500).
  int _maxReloadMessages = 100;

  /// Context compression token threshold (0 = auto/default).
  int _compressionThreshold = 16000;

  /// On-demand progressive MCP tool discovery instead of sending all schemas.
  bool _progressiveMcpDiscovery = false;

  /// Enable episodic memory archival & retrieval.
  bool _enableEpisodicMemory = true;

  /// Enable specialized sub-agents (`delegate_task`).
  bool _enableSubAgents = true;

  /// Tool Auto-Approval (Human-in-the-Loop) policy & flags.
  PermissionMode _permissionMode = PermissionMode.ask;
  bool _autoApproveRead = true;
  bool _autoApproveWrite = false;
  bool _autoApproveDelete = false;
  bool _autoApproveExecute = false;
  bool _autoApproveNetwork = true;
  String _terminalShell = defaultShell;
  String _tempDir = defaultTempDirForPlatform();
  List<AllowedFolderEntry> _allowedFolders = [];
  String _outsideWorkspaceAccess = 'ask';
  CodingPermissionRules _permissionRules = const CodingPermissionRules();
  CodingLifecycleHooks _hooks = const CodingLifecycleHooks();

  bool get isLoaded => _loaded;
  bool get isSyncedFromServer => _syncedFromServer;
  int get maxToolIterations => _maxToolIterations;
  int get maxSessionTurns => _maxSessionTurns;
  int get turnLimit => _turnLimit;
  int get maxSessionSizeMb => _maxSessionSizeMb;
  int get maxSessionFiles => _maxSessionFiles;
  int get maxReloadMessages => _maxReloadMessages;
  int get compressionThreshold => _compressionThreshold;
  bool get progressiveMcpDiscovery => _progressiveMcpDiscovery;
  bool get enableEpisodicMemory => _enableEpisodicMemory;
  bool get enableSubAgents => _enableSubAgents;
  PermissionMode get permissionMode => _permissionMode;
  bool get autoApproveRead => _autoApproveRead;
  bool get autoApproveWrite => _autoApproveWrite;
  bool get autoApproveDelete => _autoApproveDelete;
  bool get autoApproveExecute => _autoApproveExecute;
  bool get autoApproveNetwork => _autoApproveNetwork;
  String get terminalShell => _terminalShell;
  String get tempDir => _tempDir;
  List<AllowedFolderEntry> get allowedFolders =>
      List.unmodifiable(_allowedFolders);
  String get outsideWorkspaceAccess => _outsideWorkspaceAccess;
  CodingPermissionRules get permissionRules => _permissionRules;
  CodingLifecycleHooks get hooks => _hooks;

  Map<String, dynamic> toJson() => {
        'max_tool_iterations': _maxToolIterations,
        'max_session_turns': _maxSessionTurns,
        'turn_limit': _turnLimit,
        'max_session_size_mb': _maxSessionSizeMb,
        'max_session_files': _maxSessionFiles,
        'max_reload_messages': _maxReloadMessages,
        'compression_threshold': _compressionThreshold,
        'progressive_mcp_discovery': _progressiveMcpDiscovery,
        'enable_episodic_memory': _enableEpisodicMemory,
        'enable_sub_agents': _enableSubAgents,
        'permission_mode': _permissionMode.wireName,
        'auto_approve_read': _autoApproveRead,
        'auto_approve_write': _autoApproveWrite,
        'auto_approve_delete': _autoApproveDelete,
        'auto_approve_execute': _autoApproveExecute,
        'auto_approve_network': _autoApproveNetwork,
        'terminal_shell': _terminalShell,
        'temp_dir': _tempDir,
        'outside_workspace_access': _outsideWorkspaceAccess,
        'allowed_folders': _allowedFolders.map((f) => f.toJson()).toList(),
        'permission_rules': _permissionRules.toJson(),
        'hooks': _hooks.toJson(),
      };

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _maxToolIterations =
          (prefs.getInt(_kMaxToolIterations) ?? 50).clamp(0, 1000);
      _maxSessionTurns =
          (prefs.getInt(_kMaxSessionTurns) ?? 500).clamp(10, 10000);
      _turnLimit = (prefs.getInt(_kTurnLimit) ?? 0).clamp(0, 10000);
      _maxSessionSizeMb =
          (prefs.getInt(_kMaxSessionSizeMb) ?? 10).clamp(1, 500);
      _maxSessionFiles =
          (prefs.getInt(_kMaxSessionFiles) ?? 10).clamp(1, 100);
      _maxReloadMessages =
          (prefs.getInt(_kMaxReloadMessages) ?? 100).clamp(10, 500);
      _compressionThreshold =
          (prefs.getInt(_kCompressionThreshold) ?? 16000).clamp(4000, 200000);
      _progressiveMcpDiscovery =
          prefs.getBool(_kProgressiveMcpDiscovery) ?? false;
      _enableEpisodicMemory = prefs.getBool(_kEnableEpisodicMemory) ?? true;
      _enableSubAgents = prefs.getBool(_kEnableSubAgents) ?? true;
      _autoApproveRead = prefs.getBool(_kAutoApproveRead) ?? true;
      _autoApproveWrite = prefs.getBool(_kAutoApproveWrite) ?? false;
      _autoApproveDelete = prefs.getBool(_kAutoApproveDelete) ?? false;
      _autoApproveExecute = prefs.getBool(_kAutoApproveExecute) ?? false;
      _autoApproveNetwork = prefs.getBool(_kAutoApproveNetwork) ?? true;
      final savedMode = PermissionMode.tryParse(
        prefs.getString(_kPermissionMode),
      );
      _permissionMode = savedMode ??
          ((_autoApproveWrite ||
                  _autoApproveDelete ||
                  _autoApproveExecute ||
                  !_autoApproveRead)
              ? PermissionMode.custom
              : PermissionMode.ask);
      final savedShell = prefs.getString(_kTerminalShell)?.trim();
      _terminalShell = (savedShell != null &&
              savedShell.isNotEmpty &&
              savedShell.toLowerCase() != 'auto')
          ? savedShell
          : defaultShell;
      final savedTempDir = prefs.getString(_kTempDir)?.trim();
      _tempDir = (savedTempDir != null && savedTempDir.isNotEmpty)
          ? savedTempDir
          : defaultTempDirForPlatform();
      final savedOutside =
          prefs.getString(_kOutsideWorkspaceAccess)?.trim().toLowerCase();
      _outsideWorkspaceAccess =
          (savedOutside == 'deny' || savedOutside == 'allow')
              ? savedOutside!
              : 'ask';
      final rawFoldersJson = prefs.getString(_kAllowedFolders);
      if (rawFoldersJson != null && rawFoldersJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawFoldersJson);
          if (decoded is List) {
            _allowedFolders = decoded
                .whereType<Map>()
                .map(
                  (m) => AllowedFolderEntry.fromJson(
                    Map<String, dynamic>.from(m),
                  ),
                )
                .where((f) => f.path.isNotEmpty)
                .toList();
          }
        } catch (_) {}
      }
      final rawRulesJson = prefs.getString(_kPermissionRules);
      if (rawRulesJson != null && rawRulesJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawRulesJson);
          if (decoded is Map) {
            _permissionRules = CodingPermissionRules.fromJson(
              Map<String, dynamic>.from(decoded),
            );
          }
        } catch (_) {}
      }
      final rawHooksJson = prefs.getString(_kLifecycleHooks);
      if (rawHooksJson != null && rawHooksJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawHooksJson);
          if (decoded is Map) {
            _hooks = CodingLifecycleHooks.fromJson(
              Map<String, dynamic>.from(decoded),
            );
          }
        } catch (_) {}
      }
      _loaded = true;
      notifyListeners();
    } catch (e) {
      log.warning('[CodingSettings] Failed to load: $e');
    }
  }

  Future<void> _persistLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kMaxToolIterations, _maxToolIterations);
      await prefs.setInt(_kMaxSessionTurns, _maxSessionTurns);
      await prefs.setInt(_kTurnLimit, _turnLimit);
      await prefs.setInt(_kMaxSessionSizeMb, _maxSessionSizeMb);
      await prefs.setInt(_kMaxSessionFiles, _maxSessionFiles);
      await prefs.setInt(_kMaxReloadMessages, _maxReloadMessages);
      await prefs.setInt(_kCompressionThreshold, _compressionThreshold);
      await prefs.setBool(_kProgressiveMcpDiscovery, _progressiveMcpDiscovery);
      await prefs.setBool(_kEnableEpisodicMemory, _enableEpisodicMemory);
      await prefs.setBool(_kEnableSubAgents, _enableSubAgents);
      await prefs.setString(_kPermissionMode, _permissionMode.wireName);
      await prefs.setBool(_kAutoApproveRead, _autoApproveRead);
      await prefs.setBool(_kAutoApproveWrite, _autoApproveWrite);
      await prefs.setBool(_kAutoApproveDelete, _autoApproveDelete);
      await prefs.setBool(_kAutoApproveExecute, _autoApproveExecute);
      await prefs.setBool(_kAutoApproveNetwork, _autoApproveNetwork);
      await prefs.setString(_kTerminalShell, _terminalShell);
      await prefs.setString(_kTempDir, _tempDir);
      await prefs.setString(_kOutsideWorkspaceAccess, _outsideWorkspaceAccess);
      await prefs.setString(
        _kAllowedFolders,
        jsonEncode(_allowedFolders.map((f) => f.toJson()).toList()),
      );
      await prefs.setString(
        _kPermissionRules,
        jsonEncode(_permissionRules.toJson()),
      );
      await prefs.setString(
        _kLifecycleHooks,
        jsonEncode(_hooks.toJson()),
      );
    } catch (e) {
      log.warning('[CodingSettings] Failed to save locally: $e');
    }
  }

  Future<void> _syncSessionService() async {
    try {
      final s = SessionService.instance;
      if (s.maxSessionTurns != _maxSessionTurns ||
          s.maxSessionSizeMb != _maxSessionSizeMb ||
          s.maxSessionFiles != _maxSessionFiles ||
          s.maxReloadMessages != _maxReloadMessages) {
        await s.updateSettings(
          autoSaveEnabled: s.autoSaveEnabled,
          autoSaveDir: s.autoSaveDir,
          autoSavePattern: s.autoSavePattern,
          promptContinueLastSession: s.promptContinueLastSession,
          maxSessionSizeMb: _maxSessionSizeMb,
          maxSessionTurns: _maxSessionTurns,
          maxSessionFiles: _maxSessionFiles,
          maxReloadMessages: _maxReloadMessages,
        );
      }
    } catch (e) {
      log.warning('[CodingSettings] SessionService sync failed: $e');
    }
  }

  /// Updates settings locally, syncs [SessionService], and optionally pushes
  /// them to TealKit Server when [serverClient] is provided.
  Future<bool> update({
    int? maxToolIterations,
    int? maxSessionTurns,
    int? turnLimit,
    int? maxSessionSizeMb,
    int? maxSessionFiles,
    int? maxReloadMessages,
    int? compressionThreshold,
    bool? progressiveMcpDiscovery,
    bool? enableEpisodicMemory,
    bool? enableSubAgents,
    PermissionMode? permissionMode,
    bool? autoApproveRead,
    bool? autoApproveWrite,
    bool? autoApproveDelete,
    bool? autoApproveExecute,
    bool? autoApproveNetwork,
    String? terminalShell,
    String? tempDir,
    List<AllowedFolderEntry>? allowedFolders,
    String? outsideWorkspaceAccess,
    CodingPermissionRules? permissionRules,
    CodingLifecycleHooks? hooks,
    ServerApiClient? serverClient,
  }) async {
    if (maxToolIterations != null) {
      _maxToolIterations = maxToolIterations.clamp(0, 1000);
    }
    if (maxSessionTurns != null) {
      _maxSessionTurns = maxSessionTurns.clamp(10, 10000);
    }
    if (turnLimit != null) {
      _turnLimit = turnLimit.clamp(0, 10000);
    }
    if (maxSessionSizeMb != null) {
      _maxSessionSizeMb = maxSessionSizeMb.clamp(1, 500);
    }
    if (maxSessionFiles != null) {
      _maxSessionFiles = maxSessionFiles.clamp(1, 100);
    }
    if (maxReloadMessages != null) {
      _maxReloadMessages = maxReloadMessages.clamp(10, 500);
    }
    if (compressionThreshold != null) {
      _compressionThreshold = compressionThreshold.clamp(4000, 200000);
    }
    if (progressiveMcpDiscovery != null) {
      _progressiveMcpDiscovery = progressiveMcpDiscovery;
    }
    if (enableEpisodicMemory != null) {
      _enableEpisodicMemory = enableEpisodicMemory;
    }
    if (enableSubAgents != null) {
      _enableSubAgents = enableSubAgents;
    }
    if (permissionMode != null) {
      _permissionMode = permissionMode;
    } else if (autoApproveRead != null ||
        autoApproveWrite != null ||
        autoApproveExecute != null ||
        autoApproveNetwork != null) {
      _permissionMode = PermissionMode.custom;
    } else if (autoApproveDelete != null &&
        _permissionMode != PermissionMode.fullAuto) {
      _permissionMode = PermissionMode.custom;
    }
    if (autoApproveRead != null) _autoApproveRead = autoApproveRead;
    if (autoApproveWrite != null) _autoApproveWrite = autoApproveWrite;
    if (autoApproveDelete != null) _autoApproveDelete = autoApproveDelete;
    if (autoApproveExecute != null) _autoApproveExecute = autoApproveExecute;
    if (autoApproveNetwork != null) _autoApproveNetwork = autoApproveNetwork;
    if (terminalShell != null) {
      final trimmed = terminalShell.trim();
      _terminalShell =
          (trimmed.isNotEmpty && trimmed.toLowerCase() != 'auto')
              ? trimmed
              : defaultShell;
    }
    if (tempDir != null) {
      final trimmed = tempDir.trim();
      _tempDir =
          trimmed.isNotEmpty ? trimmed : defaultTempDirForPlatform();
      if (!kIsWeb &&
          (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
        try {
          Directory(_tempDir).createSync(recursive: true);
        } catch (_) {}
      }
    }
    if (allowedFolders != null) {
      _allowedFolders = allowedFolders
          .where((f) => f.path.trim().isNotEmpty)
          .map((f) => f.copyWith(path: f.path.trim()))
          .toList();
    }
    if (outsideWorkspaceAccess != null) {
      final pol = outsideWorkspaceAccess.trim().toLowerCase();
      _outsideWorkspaceAccess =
          (pol == 'deny' || pol == 'allow') ? pol : 'ask';
    }
    if (permissionRules != null) {
      _permissionRules = permissionRules;
    }
    if (hooks != null) {
      _hooks = hooks;
    }

    _loaded = true;
    await _persistLocal();
    await _syncSessionService();

    var serverSaved = true;
    if (serverClient != null) {
      try {
        await serverClient.saveServerCodingSettings(toJson());
        _syncedFromServer = true;
      } catch (e) {
        serverSaved = false;
        log.warning('[CodingSettings] Failed to save to server: $e');
      }
    }

    notifyListeners();
    return serverSaved;
  }

  /// Pulls coding settings from TealKit Server and updates local cache.
  Future<bool> syncFromServer(ServerApiClient client) async {
    try {
      final data = await client.getServerCodingSettings();
      if (data.isNotEmpty) {
        _applyFromMap(data);
        await _persistLocal();
        await _syncSessionService();
      }
      _syncedFromServer = true;
      _loaded = true;
      notifyListeners();
      return true;
    } catch (e) {
      log.warning('[CodingSettings] Failed to sync from server: $e');
      return false;
    }
  }

  void _applyFromMap(Map<String, dynamic> data) {
    if (data['max_tool_iterations'] is num) {
      _maxToolIterations =
          (data['max_tool_iterations'] as num).toInt().clamp(0, 1000);
    }
    if (data['max_session_turns'] is num) {
      _maxSessionTurns =
          (data['max_session_turns'] as num).toInt().clamp(10, 10000);
    }
    if (data['turn_limit'] is num) {
      _turnLimit = (data['turn_limit'] as num).toInt().clamp(0, 10000);
    }
    if (data['max_session_size_mb'] is num) {
      _maxSessionSizeMb =
          (data['max_session_size_mb'] as num).toInt().clamp(1, 500);
    }
    if (data['max_session_files'] is num) {
      _maxSessionFiles =
          (data['max_session_files'] as num).toInt().clamp(1, 100);
    }
    if (data['max_reload_messages'] is num) {
      _maxReloadMessages =
          (data['max_reload_messages'] as num).toInt().clamp(10, 500);
    }
    if (data['compression_threshold'] is num) {
      _compressionThreshold =
          (data['compression_threshold'] as num).toInt().clamp(4000, 200000);
    }
    if (data['progressive_mcp_discovery'] is bool) {
      _progressiveMcpDiscovery = data['progressive_mcp_discovery'] as bool;
    }
    if (data['enable_episodic_memory'] is bool) {
      _enableEpisodicMemory = data['enable_episodic_memory'] as bool;
    }
    if (data['enable_sub_agents'] is bool) {
      _enableSubAgents = data['enable_sub_agents'] as bool;
    }
    if (data['auto_approve_read'] is bool) {
      _autoApproveRead = data['auto_approve_read'] as bool;
    }
    if (data['auto_approve_write'] is bool) {
      _autoApproveWrite = data['auto_approve_write'] as bool;
    }
    if (data['auto_approve_delete'] is bool) {
      _autoApproveDelete = data['auto_approve_delete'] as bool;
    }
    if (data['auto_approve_execute'] is bool) {
      _autoApproveExecute = data['auto_approve_execute'] as bool;
    }
    if (data['auto_approve_network'] is bool) {
      _autoApproveNetwork = data['auto_approve_network'] as bool;
    }
    final parsedMode = PermissionMode.tryParse(
      data['permission_mode']?.toString(),
    );
    if (parsedMode != null) {
      _permissionMode = parsedMode;
    }
    if (data['terminal_shell'] is String) {
      final s = (data['terminal_shell'] as String).trim();
      if (s.isNotEmpty) {
        _terminalShell =
            s.toLowerCase() == 'auto' ? defaultShell : s;
      }
    }
    if (data['temp_dir'] is String) {
      final td = (data['temp_dir'] as String).trim();
      if (td.isNotEmpty) _tempDir = td;
    }
    if (data['outside_workspace_access'] is String) {
      final pol =
          (data['outside_workspace_access'] as String).trim().toLowerCase();
      if (pol == 'ask' || pol == 'deny' || pol == 'allow') {
        _outsideWorkspaceAccess = pol;
      }
    }
    if (data['allowed_folders'] is List) {
      _allowedFolders = (data['allowed_folders'] as List)
          .whereType<Map>()
          .map(
            (m) => AllowedFolderEntry.fromJson(Map<String, dynamic>.from(m)),
          )
          .where((f) => f.path.isNotEmpty)
          .toList();
    }
    if (data['permission_rules'] is Map) {
      _permissionRules = CodingPermissionRules.fromJson(
        Map<String, dynamic>.from(data['permission_rules'] as Map),
      );
    }
    if (data['hooks'] is Map) {
      _hooks = CodingLifecycleHooks.fromJson(
        Map<String, dynamic>.from(data['hooks'] as Map),
      );
    }
  }

  /// Applies all coding settings directly onto a live [PlaygroundController].
  void applyToController(PlaygroundController controller) {
    if (controller.terminalShell != _terminalShell) {
      controller.updateTerminalShell(_terminalShell);
    }
    if (controller.maxToolIterations != _maxToolIterations) {
      controller.maxToolIterations = _maxToolIterations;
    }
    if (controller.maxTurns != _maxSessionTurns) {
      controller.maxTurns = _maxSessionTurns;
    }
    if (controller.turnLimit != _turnLimit) {
      controller.turnLimit = _turnLimit;
    }
    if (controller.progressiveMcpDiscovery != _progressiveMcpDiscovery) {
      controller.progressiveMcpDiscovery = _progressiveMcpDiscovery;
    }
    if (controller.enableEpisodicMemory != _enableEpisodicMemory) {
      controller.enableEpisodicMemory = _enableEpisodicMemory;
    }
    if (controller.enableSubAgents != _enableSubAgents) {
      controller.enableSubAgents = _enableSubAgents;
    }

    final perms = controller.permissions;
    final permsChanged =
        perms.mode != _permissionMode ||
        perms.autoApproveRead != _autoApproveRead ||
        perms.autoApproveWrite != _autoApproveWrite ||
        perms.autoApproveDelete != _autoApproveDelete ||
        perms.autoApproveExecute != _autoApproveExecute ||
        perms.autoApproveNetwork != _autoApproveNetwork;
    if (permsChanged) {
      perms.update(
        mode: _permissionMode,
        autoApproveRead: _autoApproveRead,
        autoApproveWrite: _autoApproveWrite,
        autoApproveDelete: _autoApproveDelete,
        autoApproveExecute: _autoApproveExecute,
        autoApproveNetwork: _autoApproveNetwork,
      );
      perms.save();
    }
  }
}
