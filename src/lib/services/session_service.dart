import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'app_logger.dart';

/// Result of turn-safe Head + Tail trimming when reloading a large session.
class SessionReloadTrimResult {
  final List<ChatMessage> messages;
  final List<ChatMessage> omittedMessages;
  final int originalCount;
  final int keptHeadCount;
  final int keptTailCount;
  final int omittedCount;
  final bool wasTrimmed;

  const SessionReloadTrimResult({
    required this.messages,
    required this.omittedMessages,
    required this.originalCount,
    required this.keptHeadCount,
    required this.keptTailCount,
    required this.omittedCount,
    required this.wasTrimmed,
  });
}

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
  bool _isLoadingSession = false;
  SessionReloadTrimResult? _lastReloadTrimResult;

  /// Detaches the active auto-save file path so a newly initialized or cleared
  /// Assistant screen never overwrites a previous session file on disk.
  void resetActiveSession() {
    _activeSessionFilePath = null;
    _activeSessionMessageCount = 0;
    _lastReloadTrimResult = null;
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
  bool get isLoadingSession => _isLoadingSession;
  SessionReloadTrimResult? get lastReloadTrimResult => _lastReloadTrimResult;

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

  static void _writeSerializedSessionSync(
    String targetPath,
    Map<String, dynamic> jsonPayload,
  ) {
    final file = File(p.normalize(targetPath));
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }

    final tmpFile = File(
      '${file.path}.tmp_${DateTime.now().microsecondsSinceEpoch}',
    );
    final jsonStr = const JsonEncoder.withIndent('  ').convert(jsonPayload);
    tmpFile.writeAsStringSync(jsonStr, flush: true);

    if (file.existsSync()) {
      try {
        file.deleteSync();
      } catch (_) {}
    }
    try {
      tmpFile.renameSync(file.path);
    } catch (_) {
      tmpFile.copySync(file.path);
      try {
        tmpFile.deleteSync();
      } catch (_) {}
    }
  }

  /// Saves a session object to [targetPath] atomically inside a background
  /// isolate so large auto-saves never stutter the Flutter UI thread.
  Future<File> saveSession(SessionData session, String targetPath) async {
    final normalizedPath = p.normalize(targetPath);
    final jsonPayload = session.toJson();
    if (kIsWeb) {
      _writeSerializedSessionSync(normalizedPath, jsonPayload);
    } else {
      await Isolate.run(
        () => _writeSerializedSessionSync(normalizedPath, jsonPayload),
      );
    }

    _activeSessionFilePath = normalizedPath;
    _activeSessionMessageCount = session.messages.length;
    return File(normalizedPath);
  }

  static SessionData _loadSessionSync(String filePath) {
    final file = File(p.normalize(filePath));
    if (!file.existsSync()) {
      throw FileSystemException('Session file not found', filePath);
    }
    final content = file.readAsStringSync();
    try {
      final json = jsonDecode(content) as Map<String, dynamic>;
      return SessionData.fromJson(json);
    } catch (_) {
      final repaired = _tryRepairCorruptedJson(content);
      if (repaired != null) {
        final json = jsonDecode(repaired) as Map<String, dynamic>;
        return SessionData.fromJson(json);
      }
      rethrow;
    }
  }

  /// Attempts to repair JSON with concatenated blocks (`}{`) from overlapping writes.
  static String? _tryRepairCorruptedJson(String content) {
    final match = RegExp(r'\}\s*\{').firstMatch(content);
    if (match != null) {
      return content.substring(0, match.start + 1).trim();
    }
    return null;
  }

  /// Loads and parses a session JSON file in a background isolate so large
  /// session files never freeze the Flutter UI thread.
  Future<SessionData> loadSession(String filePath) async {
    _isLoadingSession = true;
    _lastReloadTrimResult = null;
    notifyListeners();
    try {
      final normalizedPath = p.normalize(filePath);
      final session = kIsWeb
          ? _loadSessionSync(normalizedPath)
          : await Isolate.run(() => _loadSessionSync(normalizedPath));
      _activeSessionFilePath = normalizedPath;
      _activeSessionMessageCount = session.messages.length;
      return session;
    } finally {
      _isLoadingSession = false;
      notifyListeners();
    }
  }

  /// Loads a session in a background isolate and applies turn-safe Head + Tail
  /// trimming for large histories. When trimmed, detaches [_activeSessionFilePath]
  /// so the original full session file on disk is left untouched.
  Future<({SessionData session, SessionReloadTrimResult trimResult})>
      loadSessionTrimmed(
    String filePath, {
    int? maxMessages,
    int headUserTurns = 2,
    int maxTotalChars = 400000,
  }) async {
    final session = await loadSession(filePath);
    final trimResult = trimForReload(
      session.messages,
      maxMessages: maxMessages,
      headUserTurns: headUserTurns,
      maxTotalChars: maxTotalChars,
    );
    _lastReloadTrimResult = trimResult;
    if (trimResult.wasTrimmed) {
      // Preserve the original full file on disk; continuing starts a new file.
      _activeSessionFilePath = null;
      _activeSessionMessageCount = trimResult.messages.length;
    }
    notifyListeners();
    return (session: session, trimResult: trimResult);
  }

  static int _estimateMessageChars(ChatMessage m) {
    var chars = m.content.length;
    if (m.toolName != null) chars += m.toolName!.length + 10;
    if (m.toolResult != null) chars += m.toolResult!.text.length;
    return chars;
  }

  /// Trims [messages] using turn-safe **Head + Tail** selection for fast,
  /// responsive reloading of large sessions without losing initial context.
  ///
  /// Keeps up to [headUserTurns] initial user turns (task goal & setup) plus
  /// the most recent tail turns fitting within [maxMessages] (defaults to
  /// [_maxReloadMessages], 10–500) and [maxTotalChars] (~400 KB default).
  SessionReloadTrimResult trimForReload(
    List<ChatMessage> messages, {
    int? maxMessages,
    int headUserTurns = 2,
    int maxTotalChars = 400000,
  }) {
    if (messages.isEmpty) {
      return const SessionReloadTrimResult(
        messages: [],
        omittedMessages: [],
        originalCount: 0,
        keptHeadCount: 0,
        keptTailCount: 0,
        omittedCount: 0,
        wasTrimmed: false,
      );
    }

    final msgLimit = (maxMessages ?? _maxReloadMessages).clamp(10, 500);
    final totalChars = messages.fold<int>(
      0,
      (sum, m) => sum + _estimateMessageChars(m),
    );
    if (messages.length <= msgLimit && totalChars <= maxTotalChars) {
      return SessionReloadTrimResult(
        messages: List<ChatMessage>.from(messages),
        omittedMessages: const [],
        originalCount: messages.length,
        keptHeadCount: 0,
        keptTailCount: messages.length,
        omittedCount: 0,
        wasTrimmed: false,
      );
    }

    // Group messages into atomic turn blocks starting at each ChatRole.user message.
    final turns = <List<ChatMessage>>[];
    var currentTurn = <ChatMessage>[];
    for (final msg in messages) {
      if (msg.role == ChatRole.user && currentTurn.isNotEmpty) {
        turns.add(currentTurn);
        currentTurn = <ChatMessage>[];
      }
      currentTurn.add(msg);
    }
    if (currentTurn.isNotEmpty) {
      turns.add(currentTurn);
    }

    // Single long turn fallback: keep last N messages safely.
    if (turns.length <= 1) {
      final tailSlice = messages.length > msgLimit
          ? messages.sublist(messages.length - msgLimit)
          : List<ChatMessage>.from(messages);
      final omittedCount = messages.length - tailSlice.length;
      return SessionReloadTrimResult(
        messages: tailSlice,
        omittedMessages: omittedCount > 0
            ? messages.sublist(0, omittedCount)
            : const [],
        originalCount: messages.length,
        keptHeadCount: 0,
        keptTailCount: tailSlice.length,
        omittedCount: omittedCount,
        wasTrimmed: omittedCount > 0,
      );
    }

    // 1. Select Head turns (up to headUserTurns, keeping at least 1 turn for Tail)
    final maxHeadMessages = (msgLimit * 0.35).floor().clamp(1, msgLimit);
    final maxHeadChars = (maxTotalChars * 0.35).floor();
    final effectiveHeadLimit = headUserTurns.clamp(0, turns.length - 1);

    var headEndTurnIdx = 0;
    var headMsgCount = 0;
    var headCharCount = 0;

    for (var t = 0; t < effectiveHeadLimit; t++) {
      final turn = turns[t];
      final turnChars = turn.fold<int>(
        0,
        (sum, m) => sum + _estimateMessageChars(m),
      );
      final wouldExceedMsgs = headMsgCount + turn.length > maxHeadMessages;
      final wouldExceedChars = headCharCount + turnChars > maxHeadChars;
      if (t > 0 && (wouldExceedMsgs || wouldExceedChars)) {
        break;
      }
      headMsgCount += turn.length;
      headCharCount += turnChars;
      headEndTurnIdx = t + 1;
    }

    // 2. Select Tail turns walking backward down to headEndTurnIdx
    var tailStartTurnIdx = turns.length;
    var tailMsgCount = 0;
    var tailCharCount = 0;

    for (var t = turns.length - 1; t >= headEndTurnIdx; t--) {
      final turn = turns[t];
      final turnChars = turn.fold<int>(
        0,
        (sum, m) => sum + _estimateMessageChars(m),
      );
      final wouldExceedMsgs =
          headMsgCount + tailMsgCount + turn.length > msgLimit;
      final wouldExceedChars =
          headCharCount + tailCharCount + turnChars > maxTotalChars;
      if (t < turns.length - 1 && (wouldExceedMsgs || wouldExceedChars)) {
        break;
      }
      tailMsgCount += turn.length;
      tailCharCount += turnChars;
      tailStartTurnIdx = t;
    }

    if (headEndTurnIdx >= tailStartTurnIdx) {
      return SessionReloadTrimResult(
        messages: List<ChatMessage>.from(messages),
        omittedMessages: const [],
        originalCount: messages.length,
        keptHeadCount: 0,
        keptTailCount: messages.length,
        omittedCount: 0,
        wasTrimmed: false,
      );
    }

    final headMessages = <ChatMessage>[
      for (var t = 0; t < headEndTurnIdx; t++) ...turns[t],
    ];
    final omittedMessages = <ChatMessage>[
      for (var t = headEndTurnIdx; t < tailStartTurnIdx; t++) ...turns[t],
    ];
    final tailMessages = <ChatMessage>[
      for (var t = tailStartTurnIdx; t < turns.length; t++) ...turns[t],
    ];

    final omittedTurnsCount = tailStartTurnIdx - headEndTurnIdx;
    final noticeMsg = ChatMessage(
      id: 'session_trim_notice',
      role: ChatRole.assistant,
      timestamp: tailMessages.isNotEmpty
          ? tailMessages.first.timestamp
          : DateTime.now(),
      content: '---\n'
          '⚡ **Fast Session Reload Active**: Loaded **${headMessages.length}** initial message(s) '
          'and **${tailMessages.length}** recent message(s). '
          'Omitted **$omittedTurnsCount** middle turn(s) (**${omittedMessages.length}** messages) '
          'from UI display to prevent sluggish rendering *(original full session file on disk was left untouched)*.\n'
          '---',
    );

    final combined = <ChatMessage>[
      ...headMessages,
      if (omittedMessages.isNotEmpty) noticeMsg,
      ...tailMessages,
    ];

    return SessionReloadTrimResult(
      messages: combined,
      omittedMessages: omittedMessages,
      originalCount: messages.length,
      keptHeadCount: headMessages.length,
      keptTailCount: tailMessages.length,
      omittedCount: omittedMessages.length,
      wasTrimmed: omittedMessages.isNotEmpty,
    );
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
