import 'dart:io';

import 'package:dart_mcp_core/dart_mcp_core.dart'
    show PermissionMode, TerminalExecTool;
import 'package:flutter/foundation.dart';
import 'package:flutter_ui_mcp_core/flutter_ui_mcp_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tealkit_api/tealkit_api.dart';

import 'app_logger.dart';
import 'session_service.dart';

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

  static String get defaultShell => TerminalExecTool.defaultShellForPlatform(
        operatingSystem: kIsWeb ? 'linux' : Platform.operatingSystem,
      );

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
      _terminalShell = (savedShell != null && savedShell.isNotEmpty)
          ? savedShell
          : defaultShell;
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
      _terminalShell = trimmed.isNotEmpty ? trimmed : defaultShell;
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
      if (s.isNotEmpty) _terminalShell = s;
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
