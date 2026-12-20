import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:tealkit_api/tealkit_api.dart' show ServerApiClient;

import '../models/git_diff_models.dart';

class _GitCmdResult {
  final int exitCode;
  final String stdout;
  final String stderr;
  final List<int> stdoutBytes;

  const _GitCmdResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.stdoutBytes,
  });
}

/// Service managing Git repository detection, working-tree/index status,
/// file diff computation, and safe staging/discarding actions.
class GitService extends ChangeNotifier {
  static const int _maxDiffFileBytes = 1500 * 1024; // 1.5 MB cap

  final String Function() workspaceDirProvider;
  final ServerApiClient? Function()? serverClientProvider;

  bool _isGitRepo = false;
  bool _isLoading = false;
  bool _isLoadingDiff = false;
  String _repoRoot = '';
  String _branchName = '';
  String _shortCommit = '';
  String? _errorMessage;
  List<GitChangedFile> _changedFiles = const [];
  GitChangedFile? _selectedFile;
  GitFileDiffData? _currentDiff;
  bool _stagedOnly = false;

  int _refreshToken = 0;
  int _diffToken = 0;
  Timer? _debounceTimer;
  bool _disposed = false;

  GitService({
    required this.workspaceDirProvider,
    this.serverClientProvider,
  });

  bool get isRemoteMode => serverClientProvider?.call() != null;

  bool get isGitRepo => _isGitRepo;
  bool get isLoading => _isLoading;
  bool get isLoadingDiff => _isLoadingDiff;
  String get repoRoot => _repoRoot;
  String get branchName => _branchName;
  String get shortCommit => _shortCommit;
  String? get errorMessage => _errorMessage;
  List<GitChangedFile> get changedFiles => _changedFiles;
  GitChangedFile? get selectedFile => _selectedFile;
  GitFileDiffData? get currentDiff => _currentDiff;
  bool get stagedOnly => _stagedOnly;
  int get changedFileCount => _changedFiles.length;

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Debounced refresh suitable for bursts of tool executions.
  void scheduleRefresh({Duration delay = const Duration(milliseconds: 350)}) {
    if (_disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () {
      if (!_disposed) {
        unawaited(refresh());
      }
    });
  }

  static String _shellQuote(String arg) {
    if (arg.isEmpty) return "''";
    if (RegExp(r'^[a-zA-Z0-9_./:@=+-]+$').hasMatch(arg)) {
      return arg;
    }
    return "'${arg.replaceAll("'", "'\\''")}'";
  }

  static _GitCmdResult _parseRemoteTerminalResponse(Map<String, dynamic> resp) {
    final raw = (resp['content'] as String?) ?? '';
    final isError = resp['isError'] == true;
    var exitCode = isError ? 1 : 0;
    var body = raw;

    final exitMatch = RegExp(
      r'(?:^|\r?\n)Exit code:\s*(-?\d+)\s*$',
    ).firstMatch(body);
    if (exitMatch != null) {
      exitCode = int.tryParse(exitMatch.group(1) ?? '') ?? exitCode;
      body = body.substring(0, exitMatch.start);
    }

    var stdoutStr = body;
    var stderrStr = '';
    final stderrMarker = RegExp(r'(?:^|\r?\n)\[stderr\]\r?\n').firstMatch(body);
    if (stderrMarker != null) {
      stdoutStr = body.substring(0, stderrMarker.start);
      stderrStr = body.substring(stderrMarker.end);
    } else if (isError && exitMatch == null) {
      stdoutStr = '';
      stderrStr = body;
    }

    return _GitCmdResult(
      exitCode: exitCode,
      stdout: stdoutStr,
      stderr: stderrStr,
      stdoutBytes: utf8.encode(stdoutStr),
    );
  }

  Future<_GitCmdResult> _runGit(
    List<String> args, {
    String? workingDirectory,
  }) async {
    final cwd = workingDirectory ?? workspaceDirProvider();
    final serverClient = serverClientProvider?.call();
    if (serverClient != null) {
      try {
        final cmd =
            'git -c core.quotepath=false ${args.map(_shellQuote).join(' ')}';
        final resp = await serverClient.executeServerCodingTool(
          'terminal_exec',
          workspace: cwd,
          arguments: {'command': cmd},
        );
        return _parseRemoteTerminalResponse(resp);
      } catch (e) {
        return _GitCmdResult(
          exitCode: -1,
          stdout: '',
          stderr: e.toString(),
          stdoutBytes: const [],
        );
      }
    }

    try {
      final result = await Process.run(
        'git',
        ['-c', 'core.quotepath=false', ...args],
        workingDirectory: cwd,
        stdoutEncoding: null,
        stderrEncoding: null,
        runInShell: false,
      );
      final outBytes = (result.stdout as List<int>?) ?? const <int>[];
      final errBytes = (result.stderr as List<int>?) ?? const <int>[];
      return _GitCmdResult(
        exitCode: result.exitCode,
        stdout: utf8.decode(outBytes, allowMalformed: true),
        stderr: utf8.decode(errBytes, allowMalformed: true),
        stdoutBytes: outBytes,
      );
    } on ProcessException catch (e) {
      return _GitCmdResult(
        exitCode: -1,
        stdout: '',
        stderr: e.message,
        stdoutBytes: const [],
      );
    } catch (e) {
      return _GitCmdResult(
        exitCode: -1,
        stdout: '',
        stderr: e.toString(),
        stdoutBytes: const [],
      );
    }
  }

  void _clearRepoState({String? error}) {
    _isGitRepo = false;
    _isLoading = false;
    _isLoadingDiff = false;
    _repoRoot = '';
    _branchName = '';
    _shortCommit = '';
    _errorMessage = error;
    _changedFiles = const [];
    _selectedFile = null;
    _currentDiff = null;
    _safeNotify();
  }

  /// Refreshes Git repository state, branch metadata, changed files list, and active diff.
  Future<void> refresh({bool force = false}) async {
    if (_disposed) return;
    final token = ++_refreshToken;

    final workspace = workspaceDirProvider();
    final isRemote = serverClientProvider?.call() != null;
    if (workspace.trim().isEmpty || (!isRemote && !Directory(workspace).existsSync())) {
      _clearRepoState();
      return;
    }

    if (force || !_isGitRepo) {
      _isLoading = true;
      _errorMessage = null;
      _safeNotify();
    }

    final insideCheck = await _runGit(
      ['rev-parse', '--is-inside-work-tree'],
      workingDirectory: workspace,
    );
    if (token != _refreshToken || _disposed) return;

    if (insideCheck.exitCode != 0 ||
        insideCheck.stdout.trim().toLowerCase() != 'true') {
      _clearRepoState();
      return;
    }

    final topLevelRes = await _runGit(
      ['rev-parse', '--show-toplevel'],
      workingDirectory: workspace,
    );
    if (token != _refreshToken || _disposed) return;

    final root = topLevelRes.exitCode == 0 && topLevelRes.stdout.trim().isNotEmpty
        ? p.normalize(topLevelRes.stdout.trim())
        : p.normalize(workspace);

    // Resolve branch name (support detached HEAD and unborn initial repos)
    var branch = '';
    final branchRes = await _runGit(
      ['rev-parse', '--abbrev-ref', 'HEAD'],
      workingDirectory: root,
    );
    if (branchRes.exitCode == 0) {
      branch = branchRes.stdout.trim();
      if (branch == 'HEAD') {
        final shaRes = await _runGit(
          ['rev-parse', '--short', 'HEAD'],
          workingDirectory: root,
        );
        branch = shaRes.exitCode == 0 && shaRes.stdout.trim().isNotEmpty
            ? 'detached@${shaRes.stdout.trim()}'
            : 'HEAD (detached)';
      }
    } else {
      final symRes = await _runGit(
        ['symbolic-ref', '--short', 'HEAD'],
        workingDirectory: root,
      );
      branch = symRes.exitCode == 0 && symRes.stdout.trim().isNotEmpty
          ? symRes.stdout.trim()
          : 'unborn';
    }

    var shortHash = '';
    final hashRes = await _runGit(
      ['rev-parse', '--short', 'HEAD'],
      workingDirectory: root,
    );
    if (hashRes.exitCode == 0) {
      shortHash = hashRes.stdout.trim();
    }

    if (token != _refreshToken || _disposed) return;

    final statusRes = await _runGit(
      ['status', '--porcelain=v1', '-uall'],
      workingDirectory: root,
    );
    final unstagedNumstatRes = await _runGit(
      ['diff', '--numstat'],
      workingDirectory: root,
    );
    final stagedNumstatRes = await _runGit(
      ['diff', '--cached', '--numstat'],
      workingDirectory: root,
    );

    if (token != _refreshToken || _disposed) return;

    if (statusRes.exitCode != 0) {
      _isGitRepo = true;
      _repoRoot = root;
      _branchName = branch;
      _shortCommit = shortHash;
      _isLoading = false;
      _errorMessage = statusRes.stderr.trim().isNotEmpty
          ? statusRes.stderr.trim()
          : 'Failed to read git status';
      _safeNotify();
      return;
    }

    final mergedStats = GitDiffParser.mergeNumstats([
      GitDiffParser.parseNumstat(unstagedNumstatRes.stdout),
      GitDiffParser.parseNumstat(stagedNumstatRes.stdout),
    ]);

    final files = GitDiffParser.parsePorcelainStatus(
      statusRes.stdout,
      numstat: mergedStats,
    );

    _isGitRepo = true;
    _isLoading = false;
    _repoRoot = root;
    _branchName = branch;
    _shortCommit = shortHash;
    _errorMessage = null;
    _changedFiles = files;

    GitChangedFile? nextSelection;
    if (_selectedFile != null) {
      final prevPath = _selectedFile!.path;
      for (final f in files) {
        if (_pathsEqual(f.path, prevPath)) {
          nextSelection = f;
          break;
        }
      }
      // Preserve clean file view if user explicitly requested diff for a clean file
      if (nextSelection == null && (_currentDiff?.isClean ?? false)) {
        nextSelection = _selectedFile;
      }
    }
    nextSelection ??= files.isNotEmpty ? files.first : null;
    _selectedFile = nextSelection;

    if (nextSelection == null) {
      _currentDiff = null;
      _safeNotify();
      return;
    }

    // If selection cannot be staged-only (e.g. untracked), keep flag safe cleanly
    if (_stagedOnly && !nextSelection.isStaged) {
      _stagedOnly = false;
    }

    _safeNotify();
    await _loadAndPublishDiff(nextSelection, stagedOnly: _stagedOnly);
  }

  /// Toggles whether tracked diffs display staged-only changes vs working tree + HEAD.
  Future<void> setStagedOnly(bool value) async {
    _stagedOnly = value;
    _safeNotify();
    final sel = _selectedFile;
    if (sel != null) {
      await _loadAndPublishDiff(sel, stagedOnly: _stagedOnly);
    }
  }

  /// Selects a changed file and loads its source + diff.
  Future<void> selectFile(GitChangedFile file) async {
    _selectedFile = file;
    if (_stagedOnly && !file.isStaged) {
      _stagedOnly = false;
    }
    _safeNotify();
    await _loadAndPublishDiff(file, stagedOnly: _stagedOnly);
  }

  /// Selects a file by arbitrary workspace/repo/absolute path (used by `Show Diff`).
  Future<void> selectFileByPath(String inputPath) async {
    final trimmed = inputPath.trim();
    if (trimmed.isEmpty) {
      await refresh(force: true);
      return;
    }

    if (!_isGitRepo || _repoRoot.isEmpty) {
      await refresh(force: true);
    } else {
      await refresh();
    }

    if (!_isGitRepo || _repoRoot.isEmpty) return;

    final relPath = _toRepoRelativePosix(trimmed);
    if (relPath == null || relPath.isEmpty) return;

    GitChangedFile? matched;
    for (final f in _changedFiles) {
      if (_pathsEqual(f.path, relPath) ||
          (f.originalPath != null && _pathsEqual(f.originalPath!, relPath))) {
        matched = f;
        break;
      }
    }

    if (matched != null) {
      await selectFile(matched);
      return;
    }

    // Fallback: file may exist on disk without uncommitted git changes — display clean source view
    final synthetic = GitChangedFile(
      path: relPath,
      indexStatus: ' ',
      workTreeStatus: ' ',
    );
    _selectedFile = synthetic;
    _stagedOnly = false;
    _safeNotify();
    await _loadAndPublishDiff(synthetic, stagedOnly: false, allowCleanFile: true);
  }

  String? _toRepoRelativePosix(String inputPath) {
    final cleanInput = inputPath.trim().replaceAll('"', '');
    if (cleanInput.isEmpty) return null;

    String absPath;
    if (p.isAbsolute(cleanInput)) {
      absPath = p.normalize(cleanInput);
    } else if (isRemoteMode) {
      return cleanInput.replaceAll('\\', '/');
    } else {
      final wsCandidate = p.normalize(p.join(workspaceDirProvider(), cleanInput));
      if (File(wsCandidate).existsSync()) {
        absPath = wsCandidate;
      } else if (_repoRoot.isNotEmpty) {
        absPath = p.normalize(p.join(_repoRoot, cleanInput));
      } else {
        absPath = wsCandidate;
      }
    }

    final rootNorm = p.normalize(_repoRoot);
    final rel = p.relative(absPath, from: rootNorm).replaceAll('\\', '/');
    if (rel.startsWith('..')) {
      return cleanInput.replaceAll('\\', '/');
    }
    return rel;
  }

  bool _pathsEqual(String a, String b) {
    final normA = a.replaceAll('\\', '/');
    final normB = b.replaceAll('\\', '/');
    if (Platform.isWindows) {
      return normA.toLowerCase() == normB.toLowerCase();
    }
    return normA == normB;
  }

  Future<void> _loadAndPublishDiff(
    GitChangedFile file, {
    required bool stagedOnly,
    bool allowCleanFile = false,
  }) async {
    final token = ++_diffToken;
    _isLoadingDiff = true;
    _safeNotify();

    final data = await loadFileDiff(
      file,
      stagedOnly: stagedOnly,
      allowCleanFile: allowCleanFile,
    );
    if (token != _diffToken || _disposed) return;

    _currentDiff = data;
    _isLoadingDiff = false;
    _safeNotify();
  }

  /// Loads diff, original `HEAD` content, current working-tree content, and annotated source rows.
  Future<GitFileDiffData> loadFileDiff(
    GitChangedFile file, {
    bool stagedOnly = false,
    bool allowCleanFile = false,
  }) async {
    if (_repoRoot.isEmpty) {
      return GitFileDiffData(
        file: file,
        rawUnifiedDiff: '',
        unifiedLines: const [],
        sideBySideRows: const [],
        sourceDisplayRows: const [],
        originalContent: '',
        currentContent: '',
        errorMessage: 'No active Git repository.',
      );
    }

    // Read current working tree file if it exists
    var currentContent = '';
    var isBinary = false;
    var isTooLarge = false;

    final serverClient = serverClientProvider?.call();
    if (serverClient != null) {
      if (file.primaryStatus != GitFileStatus.deleted) {
        try {
          final resp = await serverClient.executeServerCodingTool(
            'fs_read_file',
            workspace: _repoRoot,
            arguments: {'path': file.path, 'start_line': 1, 'end_line': 5000},
          );
          if (resp['isError'] != true) {
            final raw = (resp['content'] as String?) ?? '';
            if (raw.trim() != '(empty file)') {
              final strippedLines = raw
                  .split('\n')
                  .map((line) => line.replaceFirst(RegExp(r'^\d+: '), ''))
                  .toList();
              currentContent = strippedLines.join('\n');
              if (currentContent.length > _maxDiffFileBytes) {
                isTooLarge = true;
              }
            }
          }
        } catch (e) {
          return GitFileDiffData(
            file: file,
            rawUnifiedDiff: '',
            unifiedLines: const [],
            sideBySideRows: const [],
            sourceDisplayRows: const [],
            originalContent: '',
            currentContent: '',
            errorMessage: 'Could not read remote file: $e',
          );
        }
      }
    } else {
      final diskPath = p.join(_repoRoot, file.path.replaceAll('/', p.separator));
      final diskFile = File(diskPath);

      if (diskFile.existsSync()) {
        try {
          final stat = await diskFile.stat();
          if (stat.size > _maxDiffFileBytes) {
            isTooLarge = true;
          } else {
            final bytes = await diskFile.readAsBytes();
            isBinary = _looksBinary(bytes);
            if (!isBinary) {
              currentContent = utf8.decode(bytes, allowMalformed: true);
            }
          }
        } catch (e) {
          return GitFileDiffData(
            file: file,
            rawUnifiedDiff: '',
            unifiedLines: const [],
            sideBySideRows: const [],
            sourceDisplayRows: const [],
            originalContent: '',
            currentContent: '',
            errorMessage: 'Could not read working tree file: $e',
          );
        }
      }
    }

    if (isTooLarge) {
      return GitFileDiffData(
        file: file,
        rawUnifiedDiff: '',
        unifiedLines: const [],
        sideBySideRows: const [],
        sourceDisplayRows: const [],
        originalContent: '',
        currentContent: '',
        isTooLarge: true,
      );
    }

    if (isBinary) {
      return GitFileDiffData(
        file: file,
        rawUnifiedDiff: '',
        unifiedLines: const [],
        sideBySideRows: const [],
        sourceDisplayRows: const [],
        originalContent: '',
        currentContent: '',
        isBinary: true,
      );
    }

    // Untracked file: synthesize diff as pure addition
    if (file.isUntracked) {
      final unifiedLines = GitDiffParser.synthesizeAddedFileDiff(currentContent);
      final rawDiff = unifiedLines.isEmpty
          ? ''
          : unifiedLines
              .map((l) => l.type == DiffLineType.hunkHeader
                  ? l.content
                  : '+${l.content}')
              .join('\n');
      final sideBySide = GitDiffParser.buildSideBySideRows(unifiedLines);
      final sourceRows = GitDiffParser.buildAnnotatedSourceRows(
        currentContent: currentContent,
        unifiedLines: unifiedLines,
      );
      return GitFileDiffData(
        file: file,
        rawUnifiedDiff: rawDiff,
        unifiedLines: unifiedLines,
        sideBySideRows: sideBySide,
        sourceDisplayRows: sourceRows,
        originalContent: '',
        currentContent: currentContent,
      );
    }

    // Tracked file diff
    final hasHead = await _hasHeadCommit();
    List<String> diffArgs;
    if (stagedOnly) {
      diffArgs = ['diff', '--cached', '--no-color', '-U3', '--', file.path];
    } else if (hasHead) {
      diffArgs = ['diff', 'HEAD', '--no-color', '-U3', '--', file.path];
    } else {
      diffArgs = ['diff', '--cached', '--no-color', '-U3', '--', file.path];
    }

    var diffRes = await _runGit(diffArgs, workingDirectory: _repoRoot);
    if (!stagedOnly &&
        diffRes.stdout.trim().isEmpty &&
        file.hasUnstaged) {
      diffRes = await _runGit(
        ['diff', '--no-color', '-U3', '--', file.path],
        workingDirectory: _repoRoot,
      );
    }

    final rawDiff = diffRes.stdout;
    if (_diffIndicatesBinary(rawDiff)) {
      return GitFileDiffData(
        file: file,
        rawUnifiedDiff: rawDiff,
        unifiedLines: const [],
        sideBySideRows: const [],
        sourceDisplayRows: const [],
        originalContent: '',
        currentContent: '',
        isBinary: true,
      );
    }

    var originalContent = '';
    if (hasHead && file.primaryStatus != GitFileStatus.added) {
      final targetOrigPath = file.originalPath ?? file.path;
      final showRes = await _runGit(
        ['show', 'HEAD:$targetOrigPath'],
        workingDirectory: _repoRoot,
      );
      if (showRes.exitCode == 0) {
        if (_looksBinary(showRes.stdoutBytes)) {
          return GitFileDiffData(
            file: file,
            rawUnifiedDiff: rawDiff,
            unifiedLines: const [],
            sideBySideRows: const [],
            sourceDisplayRows: const [],
            originalContent: '',
            currentContent: '',
            isBinary: true,
          );
        }
        originalContent = showRes.stdout;
      }
    }

    // Check size guard for deleted/HEAD-only files
    if (originalContent.length > _maxDiffFileBytes) {
      return GitFileDiffData(
        file: file,
        rawUnifiedDiff: rawDiff,
        unifiedLines: const [],
        sideBySideRows: const [],
        sourceDisplayRows: const [],
        originalContent: '',
        currentContent: currentContent,
        isTooLarge: true,
      );
    }

    final unifiedLines = GitDiffParser.parseUnifiedDiff(rawDiff);
    final sideBySide = GitDiffParser.buildSideBySideRows(unifiedLines);

    // If working file was deleted, show full HEAD lines with deleted ghost markers
    final effectiveSourceContent = currentContent.isNotEmpty
        ? currentContent
        : (file.primaryStatus == GitFileStatus.deleted ? '' : currentContent);

    final sourceRows = GitDiffParser.buildAnnotatedSourceRows(
      currentContent: effectiveSourceContent,
      unifiedLines: unifiedLines,
    );

    final isClean = allowCleanFile &&
        unifiedLines.isEmpty &&
        file.indexStatus == ' ' &&
        file.workTreeStatus == ' ';

    return GitFileDiffData(
      file: file,
      rawUnifiedDiff: rawDiff,
      unifiedLines: unifiedLines,
      sideBySideRows: sideBySide,
      sourceDisplayRows: sourceRows,
      originalContent: originalContent,
      currentContent: currentContent,
      isClean: isClean,
    );
  }

  Future<bool> _hasHeadCommit() async {
    final res = await _runGit(
      ['rev-parse', '--verify', 'HEAD'],
      workingDirectory: _repoRoot,
    );
    return res.exitCode == 0;
  }

  bool _looksBinary(List<int> bytes) {
    final sampleLen = bytes.length < 4096 ? bytes.length : 4096;
    for (var i = 0; i < sampleLen; i++) {
      if (bytes[i] == 0) return true;
    }
    return false;
  }

  bool _diffIndicatesBinary(String rawDiff) {
    return rawDiff.contains('Binary files ') && rawDiff.contains(' differ');
  }

  /// Stages [file] with `git add -- <path>`.
  Future<bool> stageFile(GitChangedFile file) async {
    if (!_isGitRepo || _repoRoot.isEmpty) return false;
    final res = await _runGit(
      ['add', '--', file.path],
      workingDirectory: _repoRoot,
    );
    if (res.exitCode != 0) {
      _errorMessage = res.stderr.trim();
      _safeNotify();
      return false;
    }
    await refresh();
    return true;
  }

  /// Unstages [file] with `git reset HEAD -- <path>` (or `git rm --cached` on unborn repos).
  Future<bool> unstageFile(GitChangedFile file) async {
    if (!_isGitRepo || _repoRoot.isEmpty) return false;
    final hasHead = await _hasHeadCommit();
    final res = hasHead
        ? await _runGit(
            ['reset', 'HEAD', '--', file.path],
            workingDirectory: _repoRoot,
          )
        : await _runGit(
            ['rm', '--cached', '--', file.path],
            workingDirectory: _repoRoot,
          );
    if (res.exitCode != 0) {
      _errorMessage = res.stderr.trim();
      _safeNotify();
      return false;
    }
    if (_stagedOnly) {
      _stagedOnly = false;
    }
    await refresh();
    return true;
  }

  /// Discards local working-tree modifications for [file] (deletes untracked files).
  Future<bool> discardFileChanges(GitChangedFile file) async {
    if (!_isGitRepo || _repoRoot.isEmpty) return false;

    if (file.isUntracked) {
      final serverClient = serverClientProvider?.call();
      if (serverClient != null) {
        try {
          final resp = await serverClient.executeServerCodingTool(
            'fs_delete',
            workspace: _repoRoot,
            arguments: {'path': file.path},
          );
          if (resp['isError'] == true) {
            _errorMessage = (resp['content'] as String?) ??
                'Could not delete remote untracked file';
            _safeNotify();
            return false;
          }
        } catch (e) {
          _errorMessage = 'Could not delete remote untracked file: $e';
          _safeNotify();
          return false;
        }
        await refresh();
        return true;
      }
      final f = File(p.join(_repoRoot, file.path.replaceAll('/', p.separator)));
      try {
        if (f.existsSync()) {
          await f.delete();
        }
      } catch (e) {
        _errorMessage = 'Could not delete untracked file: $e';
        _safeNotify();
        return false;
      }
      await refresh();
      return true;
    }

    final hasHead = await _hasHeadCommit();
    final res = hasHead
        ? await _runGit(
            ['checkout', 'HEAD', '--', file.path],
            workingDirectory: _repoRoot,
          )
        : await _runGit(
            ['checkout', '--', file.path],
            workingDirectory: _repoRoot,
          );

    if (res.exitCode != 0) {
      _errorMessage = res.stderr.trim();
      _safeNotify();
      return false;
    }
    await refresh();
    return true;
  }
}
