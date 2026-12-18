import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Metadata for a single file snapshotted before a turn modifies it.
class CheckpointFileRecord {
  final String absPath;
  final bool existed;
  final String? backupFileName;

  const CheckpointFileRecord({
    required this.absPath,
    required this.existed,
    this.backupFileName,
  });

  Map<String, dynamic> toJson() => {
        'absPath': absPath,
        'existed': existed,
        if (backupFileName != null) 'backupFileName': backupFileName,
      };

  factory CheckpointFileRecord.fromJson(Map<String, dynamic> json) =>
      CheckpointFileRecord(
        absPath: (json['absPath'] ?? '').toString(),
        existed: json['existed'] == true,
        backupFileName: json['backupFileName']?.toString(),
      );
}

/// Per-turn checkpoint manifest persisted under `<workspace>/.tealkit/checkpoints/`.
class TurnCheckpoint {
  final String turnId;
  final DateTime timestamp;
  final String promptPreview;
  final int historyIndexBeforeTurn;
  final List<CheckpointFileRecord> files;

  const TurnCheckpoint({
    required this.turnId,
    required this.timestamp,
    required this.promptPreview,
    required this.historyIndexBeforeTurn,
    required this.files,
  });

  Map<String, dynamic> toJson() => {
        'turnId': turnId,
        'timestamp': timestamp.toIso8601String(),
        'promptPreview': promptPreview,
        'historyIndexBeforeTurn': historyIndexBeforeTurn,
        'files': files.map((f) => f.toJson()).toList(),
      };

  factory TurnCheckpoint.fromJson(Map<String, dynamic> json) => TurnCheckpoint(
        turnId: (json['turnId'] ?? '').toString(),
        timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
            DateTime.now(),
        promptPreview: (json['promptPreview'] ?? '').toString(),
        historyIndexBeforeTurn:
            (json['historyIndexBeforeTurn'] as num?)?.toInt() ?? 0,
        files: ((json['files'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) =>
                CheckpointFileRecord.fromJson(Map<String, dynamic>.from(m)))
            .where((f) => f.absPath.isNotEmpty)
            .toList(),
      );
}

class RewindResult {
  final String turnId;
  final int historyIndex;
  final List<String> restoredFiles;
  final List<String> deletedFiles;
  final int checkpointsRolledBack;

  const RewindResult({
    required this.turnId,
    required this.historyIndex,
    required this.restoredFiles,
    required this.deletedFiles,
    required this.checkpointsRolledBack,
  });

  Map<String, dynamic> toJson() => {
        'turnId': turnId,
        'historyIndex': historyIndex,
        'restoredFiles': restoredFiles,
        'deletedFiles': deletedFiles,
        'checkpointsRolledBack': checkpointsRolledBack,
      };
}

/// Manages lightweight per-turn file snapshots under `<workspace>/.tealkit/checkpoints/`
/// so users can roll back both edited files and conversation history to any turn.
class TurnCheckpointManager {
  final String workspaceDir;
  final int maxCheckpoints;

  final Map<String, _ActiveTurnCapture> _active = {};
  final List<TurnCheckpoint> _checkpoints = [];

  TurnCheckpointManager({
    required this.workspaceDir,
    this.maxCheckpoints = 25,
  }) {
    _loadExisting();
  }

  Directory get _rootDir =>
      Directory(p.join(workspaceDir, '.tealkit', 'checkpoints'));

  String get _indexPath => p.join(_rootDir.path, 'index.json');

  void _loadExisting() {
    try {
      final indexFile = File(_indexPath);
      if (!indexFile.existsSync()) return;
      final raw = jsonDecode(indexFile.readAsStringSync());
      if (raw is List) {
        _checkpoints
          ..clear()
          ..addAll(
            raw
                .whereType<Map>()
                .map((m) => TurnCheckpoint.fromJson(Map<String, dynamic>.from(m)))
                .where((c) => c.turnId.isNotEmpty),
          );
      }
    } catch (_) {}
  }

  void _saveIndex() {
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

  void beginTurn({
    required String turnId,
    required int historyIndexBeforeTurn,
    required String promptText,
  }) {
    final preview = promptText.trim().split('\n').first.trim();
    _active[turnId] = _ActiveTurnCapture(
      turnId: turnId,
      timestamp: DateTime.now(),
      promptPreview:
          preview.length > 90 ? '${preview.substring(0, 87)}...' : preview,
      historyIndexBeforeTurn: historyIndexBeforeTurn,
    );
  }

  /// Captures a file's pre-turn contents (or records that it did not exist yet).
  /// Calling this multiple times for the same file in the same turn is a no-op
  /// so the original pre-turn state is always preserved.
  void snapshotFileBeforeEdit(String turnId, String rawPath) {
    final cap = _active[turnId];
    if (cap == null || rawPath.trim().isEmpty) return;

    final absPath = p.normalize(
      p.isAbsolute(rawPath.trim())
          ? rawPath.trim()
          : p.join(workspaceDir, rawPath.trim()),
    );
    final key = Platform.isWindows ? absPath.toLowerCase() : absPath;
    if (cap.recordedKeys.contains(key)) return;
    cap.recordedKeys.add(key);

    try {
      final f = File(absPath);
      if (f.existsSync()) {
        final turnDir = Directory(p.join(_rootDir.path, _safeDirName(turnId)));
        turnDir.createSync(recursive: true);
        final backupName = 'file_${cap.files.length}.bak';
        f.copySync(p.join(turnDir.path, backupName));
        cap.files.add(CheckpointFileRecord(
          absPath: absPath,
          existed: true,
          backupFileName: backupName,
        ));
      } else {
        cap.files.add(CheckpointFileRecord(
          absPath: absPath,
          existed: false,
        ));
      }
    } catch (_) {}
  }

  /// Commits a turn checkpoint to the index and prunes oldest entries.
  TurnCheckpoint? finalizeTurn(String turnId) {
    final cap = _active.remove(turnId);
    if (cap == null) return null;

    final cp = TurnCheckpoint(
      turnId: cap.turnId,
      timestamp: cap.timestamp,
      promptPreview: cap.promptPreview,
      historyIndexBeforeTurn: cap.historyIndexBeforeTurn,
      files: List<CheckpointFileRecord>.from(cap.files),
    );
    _checkpoints.removeWhere((c) => c.turnId == turnId);
    _checkpoints.add(cp);

    while (_checkpoints.length > maxCheckpoints) {
      final oldest = _checkpoints.removeAt(0);
      _deleteBackupDir(oldest.turnId);
    }
    _saveIndex();
    return cp;
  }

  void clearAll() {
    _active.clear();
    for (final c in _checkpoints) {
      _deleteBackupDir(c.turnId);
    }
    _checkpoints.clear();
    _saveIndex();
  }

  List<TurnCheckpoint> listCheckpoints() =>
      List<TurnCheckpoint>.unmodifiable(_checkpoints.reversed);

  /// Rolls back all file edits made in [turnId] and any subsequent turns.
  RewindResult? rewindToTurn(String turnId) {
    final idx = _checkpoints.indexWhere((c) => c.turnId == turnId);
    if (idx < 0) return null;

    final toRollback = _checkpoints.sublist(idx);
    final restored = <String>[];
    final deleted = <String>[];

    // Roll back from newest turn down to target turn so the earliest pre-turn
    // snapshot wins if a file was edited across multiple turns.
    for (int i = toRollback.length - 1; i >= 0; i--) {
      final cp = toRollback[i];
      final turnDir = Directory(p.join(_rootDir.path, _safeDirName(cp.turnId)));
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
          } else if (!rec.existed) {
            if (target.existsSync()) {
              target.deleteSync();
              if (!deleted.contains(rec.absPath)) deleted.add(rec.absPath);
            }
          }
        } catch (_) {}
      }
      _deleteBackupDir(cp.turnId);
    }

    final historyIdx = toRollback.first.historyIndexBeforeTurn;
    _checkpoints.removeRange(idx, _checkpoints.length);
    _saveIndex();

    return RewindResult(
      turnId: turnId,
      historyIndex: historyIdx,
      restoredFiles: restored,
      deletedFiles: deleted,
      checkpointsRolledBack: toRollback.length,
    );
  }

  void _deleteBackupDir(String turnId) {
    try {
      final d = Directory(p.join(_rootDir.path, _safeDirName(turnId)));
      if (d.existsSync()) d.deleteSync(recursive: true);
    } catch (_) {}
  }

  String _safeDirName(String id) =>
      id.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
}

class _ActiveTurnCapture {
  final String turnId;
  final DateTime timestamp;
  final String promptPreview;
  final int historyIndexBeforeTurn;
  final Set<String> recordedKeys = {};
  final List<CheckpointFileRecord> files = [];

  _ActiveTurnCapture({
    required this.turnId,
    required this.timestamp,
    required this.promptPreview,
    required this.historyIndexBeforeTurn,
  });
}
