import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:path/path.dart' as p;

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

/// Represents a serialized conversation session.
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
  };

  factory SessionData.fromJson(Map<String, dynamic> json) {
    final rawMsgs = (json['messages'] as List?) ?? [];
    return SessionData(
      version: json['version'] as String? ?? '1.0',
      id:
          json['id'] as String? ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      title: json['title'] as String? ?? 'TealKit Session',
      mode: json['mode'] as String? ?? 'code',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
      llmName: json['llmName'] as String?,
      llmProvider: json['llmProvider'] as String?,
      llmModel: json['llmModel'] as String?,
      messages: rawMsgs
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Helper for exporting, saving, loading, and continuing interactive sessions.
class SessionManager {
  /// Saves a session to a JSON or Markdown file depending on extension.
  /// Uses atomic write (.tmp + flush + rename) to prevent corruption during
  /// concurrent saves or disconnects.
  static Future<File> saveSession(
    SessionData session,
    String targetPath,
  ) async {
    final file = File(p.normalize(targetPath));
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }

    final tmpFile = File(
      '${file.path}.tmp_${DateTime.now().microsecondsSinceEpoch}',
    );
    if (targetPath.endsWith('.md')) {
      final mdContent = exportMarkdown(session);
      await tmpFile.writeAsString(mdContent, flush: true);
    } else {
      final jsonStr = const JsonEncoder.withIndent(
        '  ',
      ).convert(session.toJson());
      await tmpFile.writeAsString(jsonStr, flush: true);
    }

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
    return file;
  }

  /// Synchronous load helper safe to invoke inside a background `Isolate.run`.
  static SessionData loadSessionSync(String filePath) {
    final file = File(p.normalize(filePath));
    if (!file.existsSync()) {
      throw FileSystemException('Session file not found', filePath);
    }

    final content = file.readAsStringSync();
    if (filePath.endsWith('.md') || content.trim().startsWith('---')) {
      return importMarkdown(content, filePath: filePath);
    }

    try {
      final json = jsonDecode(content) as Map<String, dynamic>;
      return SessionData.fromJson(json);
    } catch (_) {
      final repaired = _tryRepairCorruptedJson(content);
      if (repaired != null) {
        try {
          final json = jsonDecode(repaired) as Map<String, dynamic>;
          return SessionData.fromJson(json);
        } catch (_) {}
      }
      if (!filePath.endsWith('.json')) {
        return importMarkdown(content, filePath: filePath);
      }
      rethrow;
    }
  }

  /// Loads a session from a JSON or Markdown file (in a background isolate).
  static Future<SessionData> loadSession(String filePath) {
    return Isolate.run(() => loadSessionSync(filePath));
  }

  /// Attempts to repair JSON that has concatenated blocks (e.g. `}{`) from overlapping writes.
  static String? _tryRepairCorruptedJson(String content) {
    final match = RegExp(r'\}\s*\{').firstMatch(content);
    if (match != null) {
      return content.substring(0, match.start + 1).trim();
    }
    return null;
  }

  /// Exports a [SessionData] object to GitHub-flavored Markdown.
  static String exportMarkdown(SessionData session) {
    final buffer = StringBuffer();
    buffer.writeln('---');
    buffer.writeln('title: "${session.title}"');
    buffer.writeln('id: "${session.id}"');
    buffer.writeln('mode: "${session.mode}"');
    if (session.llmName != null) buffer.writeln('llm: "${session.llmName}"');
    if (session.llmModel != null) {
      buffer.writeln('model: "${session.llmModel}"');
    }
    buffer.writeln('created: "${session.createdAt.toIso8601String()}"');
    buffer.writeln('updated: "${session.updatedAt.toIso8601String()}"');
    buffer.writeln('turns: ${session.messages.length}');
    buffer.writeln('---');
    buffer.writeln('');
    buffer.writeln('# ${session.title}');
    buffer.writeln('');

    for (final msg in session.messages) {
      final roleHeader = switch (msg.role) {
        ChatRole.user => '### 👤 User',
        ChatRole.assistant => '### 🤖 Assistant',
        ChatRole.tool => '### ⚙️ Tool Result (${msg.toolName ?? "tool"})',
        ChatRole.system => '### ℹ️ System',
      };

      buffer.writeln('$roleHeader (${_formatTime(msg.timestamp)})');
      buffer.writeln('');
      buffer.writeln(msg.content.trim());
      buffer.writeln('');
    }

    return buffer.toString();
  }

  /// Imports a [SessionData] object from Markdown transcript.
  static SessionData importMarkdown(String content, {String? filePath}) {
    final lines = content.split('\n');
    final messages = <ChatMessage>[];

    String mode = 'code';
    String? llmName;
    String? llmModel;
    DateTime createdAt = DateTime.now();
    DateTime updatedAt = DateTime.now();

    int contentStartIdx = 0;

    // Check for frontmatter
    if (lines.isNotEmpty && lines.first.trim() == '---') {
      int endFm = -1;
      for (int i = 1; i < lines.length; i++) {
        if (lines[i].trim() == '---') {
          endFm = i;
          break;
        }
        final line = lines[i];
        final parts = line.split(':');
        if (parts.length >= 2) {
          final key = parts[0].trim().toLowerCase();
          final val = parts.sublist(1).join(':').trim().replaceAll('"', '');
          if (key == 'mode') mode = val;
          if (key == 'llm') llmName = val;
          if (key == 'model') llmModel = val;
          if (key == 'created') createdAt = DateTime.tryParse(val) ?? createdAt;
          if (key == 'updated') updatedAt = DateTime.tryParse(val) ?? updatedAt;
        }
      }
      if (endFm != -1) {
        contentStartIdx = endFm + 1;
      }
    }

    ChatRole currentRole = ChatRole.user;
    String? currentToolName;
    final msgBuffer = StringBuffer();
    DateTime currentTs = DateTime.now();

    void flushMessage() {
      final text = msgBuffer.toString().trim();
      if (text.isNotEmpty) {
        MessageType type = currentRole == ChatRole.tool
            ? MessageType.toolResponse
            : MessageType.text;
        String? tName = currentToolName;
        Map<String, dynamic>? tArgs;

        if (currentRole == ChatRole.assistant && text.startsWith('Calling tool: ')) {
          final toolMatch = RegExp(r'Calling tool:\s*([^\s]+)\s+with args:\s*(.*)', dotAll: true).firstMatch(text);
          if (toolMatch != null) {
            type = MessageType.toolCall;
            tName = toolMatch.group(1);
            final argsRaw = toolMatch.group(2)?.trim();
            if (argsRaw != null && argsRaw.isNotEmpty) {
              try {
                final decoded = jsonDecode(argsRaw);
                if (decoded is Map<String, dynamic>) {
                  tArgs = decoded;
                }
              } catch (_) {}
            }
          }
        }

        messages.add(
          ChatMessage(
            id: '${DateTime.now().millisecondsSinceEpoch}_${messages.length}',
            content: text,
            role: currentRole,
            toolName: tName,
            toolArguments: tArgs,
            type: type,
            timestamp: currentTs,
          ),
        );
      }
      msgBuffer.clear();
      currentToolName = null;
    }

    for (int i = contentStartIdx; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.startsWith('### 👤 User') ||
          trimmed.startsWith('## User') ||
          trimmed == 'User:') {
        flushMessage();
        currentRole = ChatRole.user;
        currentTs = _extractTimestamp(line) ?? DateTime.now();
      } else if (trimmed.startsWith('### 🤖 Assistant') ||
          trimmed.startsWith('## Assistant') ||
          trimmed == 'Assistant:') {
        flushMessage();
        currentRole = ChatRole.assistant;
        currentTs = _extractTimestamp(line) ?? DateTime.now();
      } else if (trimmed.startsWith('### ⚙️ Tool Result') ||
          trimmed.startsWith('## Tool Result') ||
          trimmed.startsWith('### Tool')) {
        flushMessage();
        currentRole = ChatRole.tool;
        currentTs = _extractTimestamp(line) ?? DateTime.now();
        final match = RegExp(r'\((.*?)\)').firstMatch(line);
        currentToolName = match?.group(1);
      } else if (trimmed.startsWith('# ') && !trimmed.startsWith('### ')) {
        // Skip main title
        continue;
      } else {
        msgBuffer.writeln(line);
      }
    }
    flushMessage();

    final title = filePath != null
        ? p.basenameWithoutExtension(filePath)
        : 'TealKit Session';
    return SessionData(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: title,
      mode: mode,
      createdAt: createdAt,
      updatedAt: updatedAt,
      llmName: llmName,
      llmModel: llmModel,
      messages: messages,
    );
  }

  static String _formatTime(DateTime dt) {
    return '${dt.year}-${_twoDigits(dt.month)}-${_twoDigits(dt.day)} ${_twoDigits(dt.hour)}:${_twoDigits(dt.minute)}:${_twoDigits(dt.second)}';
  }

  static String _twoDigits(int n) => n >= 10 ? '$n' : '0$n';

  static DateTime? _extractTimestamp(String line) {
    final reg = RegExp(r'\((\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2})\)');
    final match = reg.firstMatch(line);
    if (match != null) {
      return DateTime.tryParse(match.group(1)!.replaceAll(' ', 'T'));
    }
    return null;
  }

  /// Searches candidate directories for the most recently modified session file.
  static File? findLastSessionFile({String? workspaceDir}) {
    final candidateDirs = <String>{};
    if (workspaceDir != null && workspaceDir.isNotEmpty) {
      candidateDirs.add(p.join(workspaceDir, '.tealkit', 'sessions'));
      candidateDirs.add(p.join(workspaceDir, 'sessions'));
    }
    candidateDirs.add(p.join(Directory.current.path, '.tealkit', 'sessions'));
    candidateDirs.add(p.join(Directory.current.path, 'sessions'));

    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        '';
    if (home.isNotEmpty) {
      candidateDirs.add(p.join(home, '.tealkit', 'sessions'));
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

  /// Keeps at most [maxFiles] (1–100) `.json` session files in [dirPath],
  /// deleting the oldest files once the limit is exceeded.
  static void pruneOldSessionFiles(
    String dirPath, {
    int maxFiles = 10,
    String? activeFilePath,
  }) {
    final limit = maxFiles.clamp(1, 100);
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

      final activeNorm = activeFilePath != null ? p.normalize(activeFilePath) : null;
      for (final file in sessionFiles.skip(limit)) {
        if (activeNorm != null && p.equals(p.normalize(file.path), activeNorm)) {
          continue;
        }
        try {
          file.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }

  static int _estimateMessageChars(ChatMessage m) {
    var chars = m.content.length;
    if (m.toolName != null) chars += m.toolName!.length + 10;
    if (m.toolResult != null) chars += m.toolResult!.text.length;
    return chars;
  }

  /// Trims [messages] using turn-safe **Head + Tail** selection for fast,
  /// responsive reloading of large sessions without dropping initial context.
  ///
  /// Keeps up to [headUserTurns] initial user turns (task goal & setup) plus
  /// the most recent tail turns fitting within [maxMessages] (10–500) and
  /// [maxTotalChars] (~400 KB default), inserting a notice when middle turns
  /// are omitted. The original full session file on disk is left untouched.
  static SessionReloadTrimResult trimForReload(
    List<ChatMessage> messages, {
    int maxMessages = 100,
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

    final msgLimit = maxMessages.clamp(10, 500);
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

    // Single long turn fallback: keep last N messages safely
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
          '*(original full session file on disk was left untouched)*.\n'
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
}
