import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'app_logger.dart';

/// Represents a serialized conversation session for saving/loading.
class SessionData {
  final String version;
  final String id;
  final String title;
  final String mode;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? llmName;
  final String? llmProvider;
  final String? llmModel;
  final List<ChatMessage> messages;
  final List<EpisodicMemoryEntry> episodicMemories;

  SessionData({
    this.version = '1.0',
    required this.id,
    required this.title,
    this.mode = 'code',
    required this.createdAt,
    required this.updatedAt,
    this.llmName,
    this.llmProvider,
    this.llmModel,
    required this.messages,
    this.episodicMemories = const [],
  });

  Map<String, dynamic> toJson() => {
    'version': version,
    'id': id,
    'title': title,
    'mode': mode,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    if (llmName != null) 'llmName': llmName,
    if (llmProvider != null) 'llmProvider': llmProvider,
    if (llmModel != null) 'llmModel': llmModel,
    'messages': messages.map((m) => m.toJson()).toList(),
    if (episodicMemories.isNotEmpty)
      'episodicMemories': episodicMemories.map((e) => e.toJson()).toList(),
  };

  factory SessionData.fromJson(Map<String, dynamic> json) {
    final rawMsgs = (json['messages'] as List?) ?? [];
    final rawMemories = (json['episodicMemories'] as List?) ?? [];
    final parsedMemories = <EpisodicMemoryEntry>[];
    for (final item in rawMemories) {
      if (item is Map<String, dynamic>) {
        try {
          parsedMemories.add(EpisodicMemoryEntry.fromJson(item));
        } catch (_) {}
      }
    }
    return SessionData(
      version: json['version'] as String? ?? '1.0',
      id: json['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: json['title'] as String? ?? 'TealKit Session',
      mode: json['mode'] as String? ?? 'code',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
      llmName: json['llmName'] as String?,
      llmProvider: json['llmProvider'] as String?,
      llmModel: json['llmModel'] as String?,
      messages: rawMsgs
          .whereType<Map<String, dynamic>>()
          .map((e) => ChatMessage.fromJson(e))
          .toList(),
      episodicMemories: parsedMemories,
    );
  }
}

/// Service managing saving, loading, auto-saving, and continuing sessions.
class SessionService extends ChangeNotifier {
  static final SessionService instance = SessionService._internal();
  SessionService._internal();

  static const String _keyAutoSaveEnabled = 'session_auto_save_enabled';
  static const String _keyAutoSaveDir = 'session_auto_save_dir';
  static const String _keyAutoSavePattern = 'session_auto_save_pattern';
  static const String _keyPromptContinue = 'session_prompt_continue_last';
  static const String _keyMaxSessionSizeMb = 'session_max_size_mb';
  static const String _keyMaxSessionTurns = 'session_max_turns';
  static const String _keyMaxSessionFiles = 'session_max_files';
  static const String _keyMaxReloadMessages = 'session_max_reload_messages';

  bool _initialized = false;
  bool _autoSaveEnabled = true;
  String _autoSaveDir = '';
  String _autoSavePattern = 'session_{timestamp}.json';
  bool _promptContinueLastSession = true;
  int _maxSessionSizeMb = 10;
  int _maxSessionTurns = 200;
  int _maxSessionFiles = 10;
  int _maxReloadMessages = 100;

  String? _activeSessionFilePath;
  int _activeSessionMessageCount = 0;
  String? _appDocumentsSessionsDir;
  bool _isSaving = false;
  bool _pendingSave = false;

  /// Detaches the active auto-save file path so a newly initialized or cleared
  /// Assistant screen never overwrites a previous session file on disk.
  void resetActiveSession() {
    _activeSessionFilePath = null;
    _activeSessionMessageCount = 0;
  }

  static bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  bool get autoSaveEnabled => _autoSaveEnabled;
  String get autoSaveDir => _autoSaveDir;
  String get autoSavePattern => _autoSavePattern;
  bool get promptContinueLastSession => _promptContinueLastSession;
  int get maxSessionSizeMb => _maxSessionSizeMb;
  int get maxSessionTurns => _maxSessionTurns;
  int get maxSessionFiles => _maxSessionFiles;
  int get maxReloadMessages => _maxReloadMessages;
  String? get activeSessionFilePath => _activeSessionFilePath;

  Future<void> init() async {
    if (_initialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _autoSaveEnabled = prefs.getBool(_keyAutoSaveEnabled) ?? true;
      _autoSaveDir = prefs.getString(_keyAutoSaveDir) ?? '';
      _autoSavePattern = prefs.getString(_keyAutoSavePattern) ?? 'session_{timestamp}.json';
      _promptContinueLastSession = prefs.getBool(_keyPromptContinue) ?? true;
      _maxSessionSizeMb = prefs.getInt(_keyMaxSessionSizeMb) ?? 10;
      _maxSessionTurns = prefs.getInt(_keyMaxSessionTurns) ?? 200;
      _maxSessionFiles = (prefs.getInt(_keyMaxSessionFiles) ?? 10).clamp(1, 100);
      _maxReloadMessages = (prefs.getInt(_keyMaxReloadMessages) ?? 100).clamp(10, 500);
      if (!kIsWeb) {
        try {
          final docs = await getApplicationDocumentsDirectory();
          _appDocumentsSessionsDir = p.join(docs.path, 'tealkit', 'sessions');
        } catch (_) {}
      }
      _initialized = true;
      notifyListeners();
    } catch (e) {
      log.warning('[SessionService] init error: $e');
    }
  }

  Future<void> updateSettings({
    required bool autoSaveEnabled,
    required String autoSaveDir,
    required String autoSavePattern,
    required bool promptContinueLastSession,
    required int maxSessionSizeMb,
    required int maxSessionTurns,
    int? maxSessionFiles,
    int? maxReloadMessages,
  }) async {
    _autoSaveEnabled = autoSaveEnabled;
    _autoSaveDir = autoSaveDir.trim();
    _autoSavePattern = autoSavePattern.trim().isEmpty ? 'session_{timestamp}.json' : autoSavePattern.trim();
    _promptContinueLastSession = promptContinueLastSession;
    _maxSessionSizeMb = maxSessionSizeMb;
    _maxSessionTurns = maxSessionTurns;
    if (maxSessionFiles != null) {
      _maxSessionFiles = maxSessionFiles.clamp(1, 100);
    }
    if (maxReloadMessages != null) {
      _maxReloadMessages = maxReloadMessages.clamp(10, 500);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyAutoSaveEnabled, _autoSaveEnabled);
      await prefs.setString(_keyAutoSaveDir, _autoSaveDir);
      await prefs.setString(_keyAutoSavePattern, _autoSavePattern);
      await prefs.setBool(_keyPromptContinue, _promptContinueLastSession);
      await prefs.setInt(_keyMaxSessionSizeMb, _maxSessionSizeMb);
      await prefs.setInt(_keyMaxSessionTurns, _maxSessionTurns);
      await prefs.setInt(_keyMaxSessionFiles, _maxSessionFiles);
      await prefs.setInt(_keyMaxReloadMessages, _maxReloadMessages);
    } catch (_) {}
    notifyListeners();
  }

  /// Saves a session object to [targetPath].
  Future<File> saveSession(SessionData session, String targetPath) async {
    final file = File(p.normalize(targetPath));
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }

    final jsonStr = const JsonEncoder.withIndent('  ').convert(session.toJson());
    final tmpFile = File('${file.path}.tmp_${DateTime.now().microsecondsSinceEpoch}');
    await tmpFile.writeAsString(jsonStr, flush: true);

    if (file.existsSync()) {
      try {
        await file.delete();
      } catch (_) {}
    }
    try {
      await tmpFile.rename(file.path);
    } catch (_) {
      await tmpFile.copy(file.path);
      try {
        await tmpFile.delete();
      } catch (_) {}
    }

    _activeSessionFilePath = file.path;
    _activeSessionMessageCount = session.messages.length;
    return file;
  }

  /// Loads session data from JSON file.
  Future<SessionData> loadSession(String filePath) async {
    final file = File(p.normalize(filePath));
    if (!file.existsSync()) {
      throw FileSystemException('Session file not found', filePath);
    }
    final content = await file.readAsString();
    final json = jsonDecode(content) as Map<String, dynamic>;
    final session = SessionData.fromJson(json);
    _activeSessionFilePath = file.path;
    _activeSessionMessageCount = session.messages.length;
    return session;
  }

  /// Trims [messages] to a safe tail window for reloading into live UI & LLM context.
  ///
  /// Enforces both [maxMessages] (defaults to [_maxReloadMessages], 10–500) and
  /// an optional [maxTokens] budget (~4 chars/token), then aligns the cut point
  /// on a clean `ChatRole.user` turn boundary so tool-call / tool-result pairs
  /// are never split.
  List<ChatMessage> trimForReload(
    List<ChatMessage> messages, {
    int? maxMessages,
    int? maxTokens,
  }) {
    if (messages.isEmpty) return const [];
    final msgLimit = (maxMessages ?? _maxReloadMessages).clamp(10, 500);
    var startIdx = messages.length > msgLimit ? messages.length - msgLimit : 0;

    if (maxTokens != null && maxTokens > 0) {
      int estimateMsgTokens(ChatMessage m) {
        var chars = m.content.length;
        if (m.toolName != null) chars += m.toolName!.length + 10;
        if (m.toolResult != null) chars += m.toolResult!.text.length;
        return (chars / 4).ceil();
      }

      var totalTokens = 0;
      for (var i = startIdx; i < messages.length; i++) {
        totalTokens += estimateMsgTokens(messages[i]);
      }
      while (totalTokens > maxTokens && startIdx < messages.length - 1) {
        totalTokens -= estimateMsgTokens(messages[startIdx]);
        startIdx++;
      }
    }

    if (startIdx == 0) return List<ChatMessage>.from(messages);

    // Align forward to the first ChatRole.user message so we never start with
    // an orphan tool result or mid-chain assistant toolCall.
    var aligned = startIdx;
    while (aligned < messages.length && messages[aligned].role != ChatRole.user) {
      aligned++;
    }
    if (aligned < messages.length) {
      return messages.sublist(aligned);
    }

    // Fallback: no user message after startIdx — walk backward to the nearest
    // preceding user message so the active turn stays intact.
    aligned = startIdx;
    while (aligned > 0 && messages[aligned].role != ChatRole.user) {
      aligned--;
    }
    return messages.sublist(aligned);
  }

  /// Resolves effective sessions directory for saving.
  ///
  /// Priority 1 (Coding Mode on desktop): when [workspaceDirectory] is provided,
  /// always store sessions inside `<workspaceDirectory>/.tealkit/sessions`.
  /// Otherwise (Assistant Mode), use the global Auto-Save Directory setting or
  /// the default `~/.tealkit/sessions` directory.
  String resolveSessionsDirectory({String? workspaceDirectory}) {
    if (!_isMobilePlatform &&
        workspaceDirectory != null &&
        workspaceDirectory.isNotEmpty) {
      return p.join(workspaceDirectory, '.tealkit', 'sessions');
    }
    if (_autoSaveDir.isNotEmpty && Directory(_autoSaveDir).existsSync()) {
      return _autoSaveDir;
    }
    if (_isMobilePlatform && _appDocumentsSessionsDir != null) {
      return _appDocumentsSessionsDir!;
    }
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        _appDocumentsSessionsDir ??
        Directory.current.path;
    if (_appDocumentsSessionsDir != null &&
        (home == _appDocumentsSessionsDir || home == '/')) {
      return _appDocumentsSessionsDir!;
    }
    return p.join(home, '.tealkit', 'sessions');
  }

  String generateFilename() {
    final ts = DateTime.now()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(':', '-')
        .replaceAll('T', '_');
    return _autoSavePattern
        .replaceAll('{timestamp}', ts)
        .replaceAll('{id}', const Uuid().v4().substring(0, 8));
  }

  /// Searches for the most recently modified session file.
  ///
  /// In Coding Mode (when [workspaceDirectory] is provided on desktop),
  /// restricts the search strictly to the project folder's sessions directory
  /// so continuing a coding session never loads an unrelated global session.
  /// In Assistant Mode (no [workspaceDirectory]), searches global session dirs.
  File? findLastSessionFile({String? workspaceDirectory}) {
    final candidateDirs = <String>{};
    if (!_isMobilePlatform &&
        workspaceDirectory != null &&
        workspaceDirectory.isNotEmpty) {
      candidateDirs.add(p.join(workspaceDirectory, '.tealkit', 'sessions'));
      candidateDirs.add(p.join(workspaceDirectory, 'sessions'));
    } else {
      if (_autoSaveDir.isNotEmpty) {
        candidateDirs.add(_autoSaveDir);
      }
      if (_appDocumentsSessionsDir != null && _appDocumentsSessionsDir!.isNotEmpty) {
        candidateDirs.add(_appDocumentsSessionsDir!);
      }
      if (!_isMobilePlatform) {
        final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '';
        if (home.isNotEmpty) {
          candidateDirs.add(p.join(home, '.tealkit', 'sessions'));
        }
        candidateDirs.add(p.join(Directory.current.path, '.tealkit', 'sessions'));
        candidateDirs.add(p.join(Directory.current.path, 'sessions'));
      }
    }

    final files = <File>[];
    for (final d in candidateDirs) {
      final dir = Directory(d);
      if (!dir.existsSync()) continue;
      try {
        final entries = dir.listSync();
        for (final entry in entries) {
          if (entry is File) {
            final ext = p.extension(entry.path).toLowerCase();
            if ((ext == '.json' || ext == '.md') && entry.lengthSync() > 10) {
              files.add(entry);
            }
          }
        }
      } catch (_) {}
    }

    if (files.isEmpty) return null;

    files.sort((a, b) {
      try {
        return b.lastModifiedSync().compareTo(a.lastModifiedSync());
      } catch (_) {
        return 0;
      }
    });

    return files.first;
  }

  /// Trigger auto-save of current session messages (and optional episodic memory archives).
  Future<void> autoSaveSession({
    required List<ChatMessage> messages,
    required String mode,
    required String? llmModel,
    String? workspaceDirectory,
    List<EpisodicMemoryEntry> episodicMemories = const [],
  }) async {
    await init();
    if (!_autoSaveEnabled || messages.isEmpty) return;
    if (_isSaving) {
      _pendingSave = true;
      return;
    }
    _isSaving = true;

    try {
      final dirPath = resolveSessionsDirectory(workspaceDirectory: workspaceDirectory);
      final dir = Directory(dirPath);
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }

      final session = SessionData(
        id: const Uuid().v4(),
        title: mode == 'code' ? 'TealKit Coding Session' : 'TealKit Assistant Session',
        mode: mode,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        llmModel: llmModel,
        messages: messages,
        episodicMemories: episodicMemories,
      );

      bool needsRotation = false;
      if (_activeSessionFilePath != null) {
        final existingFile = File(_activeSessionFilePath!);
        // If mode or workspace changed (e.g. Assistant -> Coding Mode or another project),
        // do not overwrite the old file in a different directory — start a new file in dirPath.
        final activeDir = p.normalize(existingFile.parent.path);
        final targetDir = p.normalize(dirPath);
        if (!p.equals(activeDir, targetDir)) {
          needsRotation = true;
        } else if (existingFile.existsSync()) {
          final existingBytes = existingFile.lengthSync();
          final maxBytes = _maxSessionSizeMb * 1024 * 1024;
          if (existingBytes >= maxBytes) {
            needsRotation = true;
          } else {
            // Shrink-protection guard: never clobber a larger existing session file
            // (e.g. after a UI reset/clear or 2-message error turn). Rotate to a new
            // timestamped file instead so the previous session stays intact on disk.
            final newBytes = utf8.encode(jsonEncode(session.toJson())).length;
            final shrankDramatically =
                existingBytes > 4096 && newBytes < (existingBytes * 0.5);
            final messageCountDropped =
                _activeSessionMessageCount >= 6 &&
                messages.length < (_activeSessionMessageCount ~/ 2) &&
                episodicMemories.isEmpty;
            if (shrankDramatically || messageCountDropped) {
              log.warning(
                '[SessionService] Rotating session file instead of overwriting '
                '$_activeSessionFilePath ($existingBytes B -> $newBytes B, '
                '$_activeSessionMessageCount -> ${messages.length} msgs)',
              );
              needsRotation = true;
            }
          }
        }
      }
      if (messages.length >= _maxSessionTurns) {
        needsRotation = true;
      }

      if (_activeSessionFilePath == null || needsRotation) {
        final ts = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-').replaceAll('T', '_');
        final fileName = _autoSavePattern
            .replaceAll('{timestamp}', ts)
            .replaceAll('{id}', const Uuid().v4().substring(0, 8));
        _activeSessionFilePath = p.join(dirPath, fileName);
      }

      await saveSession(session, _activeSessionFilePath!);
      _pruneOldSessionFiles(dirPath);
    } catch (e) {
      log.warning('[SessionService] autoSaveSession failed: $e');
    } finally {
      _isSaving = false;
      if (_pendingSave) {
        _pendingSave = false;
        await autoSaveSession(
          messages: messages,
          mode: mode,
          llmModel: llmModel,
          workspaceDirectory: workspaceDirectory,
          episodicMemories: episodicMemories,
        );
      }
    }
  }

  /// Keeps at most [_maxSessionFiles] (1–100) `.json` session files in [dirPath],
  /// deleting the oldest files once the limit is exceeded.
  void _pruneOldSessionFiles(String dirPath) {
    final limit = _maxSessionFiles.clamp(1, 100);
    try {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) return;
      final sessionFiles = dir
          .listSync()
          .whereType<File>()
          .where((f) => p.extension(f.path).toLowerCase() == '.json')
          .toList();
      if (sessionFiles.length <= limit) return;

      sessionFiles.sort((a, b) {
        try {
          return b.lastModifiedSync().compareTo(a.lastModifiedSync());
        } catch (_) {
          return 0;
        }
      });

      final activeNorm = _activeSessionFilePath != null
          ? p.normalize(_activeSessionFilePath!)
          : null;
      for (final file in sessionFiles.skip(limit)) {
        if (activeNorm != null && p.equals(p.normalize(file.path), activeNorm)) {
          continue;
        }
        try {
          file.deleteSync();
        } catch (e) {
          log.warning('[SessionService] Failed to prune old session ${file.path}: $e');
        }
      }
    } catch (e) {
      log.warning('[SessionService] _pruneOldSessionFiles failed: $e');
    }
  }
}
