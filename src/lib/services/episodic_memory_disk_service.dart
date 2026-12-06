import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'app_logger.dart';

/// Persists [EpisodicMemoryStore] archive entries as individual `.json` files
/// inside `<workspaceDirectory>/.tealkit/memory` (Coding Mode on desktop) or
/// `~/.tealkit/memory` (Assistant Mode) / app documents dir on mobile.
class EpisodicMemoryDiskService {
  static final EpisodicMemoryDiskService instance = EpisodicMemoryDiskService._();
  EpisodicMemoryDiskService._();

  String? _appDocsMemoryDir;

  static bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> init() async {
    if (_appDocsMemoryDir != null || kIsWeb) return;
    try {
      final docs = await getApplicationDocumentsDirectory();
      _appDocsMemoryDir = p.join(docs.path, 'tealkit', 'memory');
    } catch (_) {}
  }

  /// Resolves the active episodic memory directory:
  /// - Coding Mode (desktop with [workspaceDirectory]): `<workspaceDirectory>/.tealkit/memory`
  /// - Assistant Mode / fallback: `~/.tealkit/memory` (or app docs on mobile)
  String resolveMemoryDirectory({String? workspaceDirectory}) {
    if (!_isMobilePlatform &&
        workspaceDirectory != null &&
        workspaceDirectory.isNotEmpty) {
      return p.join(workspaceDirectory, '.tealkit', 'memory');
    }
    if (_isMobilePlatform && _appDocsMemoryDir != null) {
      return _appDocsMemoryDir!;
    }
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        _appDocsMemoryDir ??
        Directory.current.path;
    return p.join(home, '.tealkit', 'memory');
  }

  /// Loads all saved `<archiveId>.json` files from the resolved memory directory
  /// into [store] (replacing existing entries).
  Future<int> loadIntoStore(
    EpisodicMemoryStore store, {
    String? workspaceDirectory,
  }) async {
    if (kIsWeb) return 0;
    await init();
    final dirPath = resolveMemoryDirectory(workspaceDirectory: workspaceDirectory);
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      store.clear();
      return 0;
    }

    final loaded = <EpisodicMemoryEntry>[];
    try {
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => p.extension(f.path).toLowerCase() == '.json')
          .toList();
      files.sort((a, b) {
        try {
          return a.lastModifiedSync().compareTo(b.lastModifiedSync());
        } catch (_) {
          return 0;
        }
      });

      for (final file in files) {
        try {
          final raw = await file.readAsString();
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            loaded.add(EpisodicMemoryEntry.fromJson(decoded));
          }
        } catch (e) {
          log.warning('[EpisodicMemoryDisk] Skipped invalid file ${file.path}: $e');
        }
      }
    } catch (e) {
      log.warning('[EpisodicMemoryDisk] Failed reading $dirPath: $e');
    }

    store.loadEntries(loaded, replace: true);
    return loaded.length;
  }

  /// Writes any unsaved entries from [store] to `<dir>/<archiveId>.json` and
  /// prunes the oldest files beyond [maxFiles] (1–100).
  Future<void> syncStoreToDisk(
    EpisodicMemoryStore store, {
    String? workspaceDirectory,
    int maxFiles = 10,
  }) async {
    if (kIsWeb) return;
    await init();
    final dirPath = resolveMemoryDirectory(workspaceDirectory: workspaceDirectory);
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }

    final encoder = const JsonEncoder.withIndent('  ');
    for (final entry in store.entries) {
      final file = File(p.join(dirPath, '${entry.archiveId}.json'));
      if (!file.existsSync()) {
        try {
          await file.writeAsString(encoder.convert(entry.toJson()), flush: true);
        } catch (e) {
          log.warning('[EpisodicMemoryDisk] Failed writing ${file.path}: $e');
        }
      }
    }

    _pruneOldMemoryFiles(dirPath, maxFiles: maxFiles);
  }

  /// Archives the current [messages] into [store] and persists it immediately to disk.
  Future<EpisodicMemoryEntry?> archiveCurrentChat(
    EpisodicMemoryStore store,
    List<ChatMessage> messages, {
    String? workspaceDirectory,
    int maxFiles = 10,
  }) async {
    if (messages.isEmpty) return null;
    final id = 'mem_${const Uuid().v4().replaceAll('-', '').substring(0, 10)}';
    final entry = EpisodicMemoryEntry(
      archiveId: id,
      summary: 'Archived session transcript (${messages.length} messages)',
      rawMessages: List<ChatMessage>.from(messages),
      timestamp: DateTime.now(),
      startTurnIndex: 0,
      endTurnIndex: messages.length - 1,
    );
    store.addEntry(entry);
    await syncStoreToDisk(
      store,
      workspaceDirectory: workspaceDirectory,
      maxFiles: maxFiles,
    );
    return entry;
  }

  /// Deletes a single episodic memory archive from both [store] and disk.
  Future<void> deleteEntry(
    EpisodicMemoryStore store,
    String archiveId, {
    String? workspaceDirectory,
  }) async {
    final remaining = store.entries
        .where((e) => e.archiveId != archiveId)
        .toList();
    store.loadEntries(remaining, replace: true);

    if (kIsWeb) return;
    await init();
    final dirPath = resolveMemoryDirectory(workspaceDirectory: workspaceDirectory);
    final file = File(p.join(dirPath, '$archiveId.json'));
    if (file.existsSync()) {
      try {
        await file.delete();
      } catch (e) {
        log.warning('[EpisodicMemoryDisk] Failed deleting ${file.path}: $e');
      }
    }
  }

  /// Deletes ALL episodic memory archive files in the resolved directory.
  Future<void> clearAll(
    EpisodicMemoryStore store, {
    String? workspaceDirectory,
  }) async {
    store.clear();
    if (kIsWeb) return;
    await init();
    final dirPath = resolveMemoryDirectory(workspaceDirectory: workspaceDirectory);
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return;
    try {
      for (final entity in dir.listSync()) {
        if (entity is File && p.extension(entity.path).toLowerCase() == '.json') {
          try {
            entity.deleteSync();
          } catch (_) {}
        }
      }
    } catch (e) {
      log.warning('[EpisodicMemoryDisk] Failed clearing $dirPath: $e');
    }
  }

  void _pruneOldMemoryFiles(String dirPath, {int maxFiles = 10}) {
    final limit = maxFiles.clamp(1, 100);
    try {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) return;
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => p.extension(f.path).toLowerCase() == '.json')
          .toList();
      if (files.length <= limit) return;
      files.sort((a, b) {
        try {
          return b.lastModifiedSync().compareTo(a.lastModifiedSync());
        } catch (_) {
          return 0;
        }
      });
      for (final f in files.skip(limit)) {
        try {
          f.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }
}
