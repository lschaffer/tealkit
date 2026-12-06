import 'package:path/path.dart' as p;

/// High-level Git status of a file in the working tree or index.
enum GitFileStatus {
  modified,
  added,
  deleted,
  renamed,
  untracked,
  unmerged,
}

/// Represents a changed or untracked file reported by `git status`.
class GitChangedFile {
  final String path;
  final String? originalPath;
  final String indexStatus;
  final String workTreeStatus;
  final int additions;
  final int deletions;

  const GitChangedFile({
    required this.path,
    this.originalPath,
    required this.indexStatus,
    required this.workTreeStatus,
    this.additions = 0,
    this.deletions = 0,
  });

  bool get isUntracked => indexStatus == '?' && workTreeStatus == '?';

  bool get isStaged =>
      !isUntracked && indexStatus != ' ' && indexStatus != '?';

  bool get hasUnstaged =>
      workTreeStatus != ' ' && workTreeStatus != '?';

  bool get isUnmerged =>
      indexStatus == 'U' ||
      workTreeStatus == 'U' ||
      (indexStatus == 'A' && workTreeStatus == 'A') ||
      (indexStatus == 'D' && workTreeStatus == 'D');

  GitFileStatus get primaryStatus {
    if (isUntracked) return GitFileStatus.untracked;
    if (isUnmerged) return GitFileStatus.unmerged;
    if (indexStatus == 'R' || workTreeStatus == 'R') {
      return GitFileStatus.renamed;
    }
    if (indexStatus == 'A' || workTreeStatus == 'A') {
      return GitFileStatus.added;
    }
    if (indexStatus == 'D' || workTreeStatus == 'D') {
      return GitFileStatus.deleted;
    }
    return GitFileStatus.modified;
  }

  String get statusBadge {
    switch (primaryStatus) {
      case GitFileStatus.modified:
        return 'M';
      case GitFileStatus.added:
        return 'A';
      case GitFileStatus.deleted:
        return 'D';
      case GitFileStatus.renamed:
        return 'R';
      case GitFileStatus.untracked:
        return '?';
      case GitFileStatus.unmerged:
        return 'U';
    }
  }

  String get fileName => p.posix.basename(path);

  String get directoryPath {
    final dir = p.posix.dirname(path);
    return dir == '.' ? '' : dir;
  }

  GitChangedFile copyWith({
    String? path,
    String? originalPath,
    String? indexStatus,
    String? workTreeStatus,
    int? additions,
    int? deletions,
  }) {
    return GitChangedFile(
      path: path ?? this.path,
      originalPath: originalPath ?? this.originalPath,
      indexStatus: indexStatus ?? this.indexStatus,
      workTreeStatus: workTreeStatus ?? this.workTreeStatus,
      additions: additions ?? this.additions,
      deletions: deletions ?? this.deletions,
    );
  }
}

/// Classification of a line in a parsed unified diff.
enum DiffLineType {
  context,
  added,
  removed,
  hunkHeader,
  meta,
}

/// Single line inside a unified diff output.
class DiffLine {
  final DiffLineType type;
  final int? oldLineNumber;
  final int? newLineNumber;
  final String content;

  const DiffLine({
    required this.type,
    this.oldLineNumber,
    this.newLineNumber,
    required this.content,
  });
}

/// Paired row for VS Code side-by-side diff view.
class SideBySideRow {
  final DiffLine? left;
  final DiffLine? right;
  final bool isHunkHeader;
  final String? hunkHeaderText;

  const SideBySideRow({
    this.left,
    this.right,
    this.isHunkHeader = false,
    this.hunkHeaderText,
  });
}

/// Gutter marker for a line in full-source view.
enum SourceLineMarker {
  unchanged,
  added,
  modified,
  deletedAbove,
}

/// Flat row representing a line of the current source file annotated with Git diff state,
/// optionally interleaved with removed (`isDeletedGhost`) lines from HEAD.
class SourceDisplayRow {
  final bool isDeletedGhost;
  final int? oldLineNumber;
  final int? newLineNumber;
  final String content;
  final SourceLineMarker marker;

  const SourceDisplayRow({
    this.isDeletedGhost = false,
    this.oldLineNumber,
    this.newLineNumber,
    required this.content,
    required this.marker,
  });
}

/// Complete diff and source payload for a file.
class GitFileDiffData {
  final GitChangedFile file;
  final String rawUnifiedDiff;
  final List<DiffLine> unifiedLines;
  final List<SideBySideRow> sideBySideRows;
  final List<SourceDisplayRow> sourceDisplayRows;
  final String originalContent;
  final String currentContent;
  final bool isBinary;
  final bool isTooLarge;
  final bool isClean;
  final String? errorMessage;

  const GitFileDiffData({
    required this.file,
    required this.rawUnifiedDiff,
    required this.unifiedLines,
    required this.sideBySideRows,
    required this.sourceDisplayRows,
    required this.originalContent,
    required this.currentContent,
    this.isBinary = false,
    this.isTooLarge = false,
    this.isClean = false,
    this.errorMessage,
  });

  int get additionsCount =>
      unifiedLines.where((l) => l.type == DiffLineType.added).length;

  int get deletionsCount =>
      unifiedLines.where((l) => l.type == DiffLineType.removed).length;
}

/// Pure-Dart parser and row builder for Git status, numstat, unified diffs,
/// side-by-side split views, and annotated current source views.
class GitDiffParser {
  static final RegExp _hunkHeaderRegex =
      RegExp(r'^@@\s+-(\d+)(?:,(\d+))?\s+\+(\d+)(?:,(\d+))?\s+@@(.*)$');

  /// Unquotes a C-escaped path emitted by Git when `quotepath` is active or paths have quotes.
  static String unquoteGitPath(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length >= 2 &&
        trimmed.startsWith('"') &&
        trimmed.endsWith('"')) {
      final inner = trimmed.substring(1, trimmed.length - 1);
      final buf = StringBuffer();
      for (var i = 0; i < inner.length; i++) {
        final ch = inner[i];
        if (ch == r'\' && i + 1 < inner.length) {
          final next = inner[i + 1];
          switch (next) {
            case 'n':
              buf.write('\n');
              i++;
              break;
            case 't':
              buf.write('\t');
              i++;
              break;
            case 'r':
              buf.write('\r');
              i++;
              break;
            case r'\':
              buf.write(r'\');
              i++;
              break;
            case '"':
              buf.write('"');
              i++;
              break;
            default:
              buf.write(next);
              i++;
          }
        } else {
          buf.write(ch);
        }
      }
      return buf.toString();
    }
    return trimmed;
  }

  /// Parses `git status --porcelain=v1 -uall` output into [GitChangedFile] entries.
  static List<GitChangedFile> parsePorcelainStatus(
    String output, {
    Map<String, (int, int)> numstat = const {},
  }) {
    if (output.trim().isEmpty) return const [];

    final normalized = output.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final results = <GitChangedFile>[];

    for (final line in lines) {
      if (line.length < 4) continue;
      final x = line[0];
      final y = line[1];
      // Porcelain v1 has a space at index 2.
      final rawPathPart = line.substring(3);
      if (rawPathPart.isEmpty) continue;

      String path = rawPathPart;
      String? originalPath;

      final isRenameOrCopy = x == 'R' || y == 'R' || x == 'C' || y == 'C';
      if (isRenameOrCopy && rawPathPart.contains(' -> ')) {
        final splitIdx = rawPathPart.indexOf(' -> ');
        originalPath = unquoteGitPath(rawPathPart.substring(0, splitIdx));
        path = unquoteGitPath(rawPathPart.substring(splitIdx + 4));
      } else {
        path = unquoteGitPath(rawPathPart);
      }

      path = path.replaceAll('\\', '/');
      originalPath = originalPath?.replaceAll('\\', '/');

      final stats = numstat[path] ?? (0, 0);
      results.add(
        GitChangedFile(
          path: path,
          originalPath: originalPath,
          indexStatus: x,
          workTreeStatus: y,
          additions: stats.$1,
          deletions: stats.$2,
        ),
      );
    }

    return results;
  }

  /// Parses `git diff --numstat` output into a map of path -> (additions, deletions).
  static Map<String, (int, int)> parseNumstat(String output) {
    final map = <String, (int, int)>{};
    if (output.trim().isEmpty) return map;

    final lines = output.replaceAll('\r\n', '\n').split('\n');
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('\t');
      if (parts.length < 3) continue;

      final adds = int.tryParse(parts[0].trim()) ?? 0;
      final dels = int.tryParse(parts[1].trim()) ?? 0;
      var path = unquoteGitPath(parts.sublist(2).join('\t'));

      // Handle rename notation like `dir/{old.dart => new.dart}` or `old => new`
      if (path.contains(' => ')) {
        final braceMatch = RegExp(r'^(.*)\{[^}]* => ([^}]*)\}(.*)$').firstMatch(path);
        if (braceMatch != null) {
          path = '${braceMatch.group(1)}${braceMatch.group(2)}${braceMatch.group(3)}';
        } else {
          final arrowIdx = path.indexOf(' => ');
          path = path.substring(arrowIdx + 4).trim();
        }
      }

      path = path.replaceAll('\\', '/');
      final existing = map[path];
      if (existing != null) {
        map[path] = (existing.$1 + adds, existing.$2 + dels);
      } else {
        map[path] = (adds, dels);
      }
    }
    return map;
  }

  /// Merges multiple numstat maps (e.g. staged + unstaged) by summing counts per path.
  static Map<String, (int, int)> mergeNumstats(
    List<Map<String, (int, int)>> maps,
  ) {
    final merged = <String, (int, int)>{};
    for (final m in maps) {
      for (final entry in m.entries) {
        final existing = merged[entry.key];
        if (existing == null) {
          merged[entry.key] = entry.value;
        } else {
          merged[entry.key] = (
            existing.$1 + entry.value.$1,
            existing.$2 + entry.value.$2,
          );
        }
      }
    }
    return merged;
  }

  /// Parses standard unified diff output (`git diff --no-color -U3`) into structured [DiffLine]s.
  static List<DiffLine> parseUnifiedDiff(String rawDiff) {
    if (rawDiff.trim().isEmpty) return const [];

    final normalized = rawDiff.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final result = <DiffLine>[];

    int? oldLine;
    int? newLine;
    bool inHunk = false;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      // Skip trailing empty element created by final newline
      if (i == lines.length - 1 && line.isEmpty) continue;

      final hunkMatch = _hunkHeaderRegex.firstMatch(line);
      if (hunkMatch != null) {
        oldLine = int.parse(hunkMatch.group(1)!);
        newLine = int.parse(hunkMatch.group(3)!);
        inHunk = true;
        result.add(DiffLine(
          type: DiffLineType.hunkHeader,
          content: line,
        ));
        continue;
      }

      if (!inHunk) {
        // Ignore verbose file headers (`diff --git`, `index`, `---`, `+++`) in line list
        continue;
      }

      if (line.startsWith(r'\ No newline at end of file')) {
        continue;
      }

      if (line.startsWith('+')) {
        result.add(DiffLine(
          type: DiffLineType.added,
          newLineNumber: newLine,
          content: line.substring(1),
        ));
        if (newLine != null) newLine++;
      } else if (line.startsWith('-')) {
        result.add(DiffLine(
          type: DiffLineType.removed,
          oldLineNumber: oldLine,
          content: line.substring(1),
        ));
        if (oldLine != null) oldLine++;
      } else if (line.startsWith(' ') || line.isEmpty) {
        result.add(DiffLine(
          type: DiffLineType.context,
          oldLineNumber: oldLine,
          newLineNumber: newLine,
          content: line.isEmpty ? '' : line.substring(1),
        ));
        if (oldLine != null) oldLine++;
        if (newLine != null) newLine++;
      } else {
        // E.g. another diff header starting cleanly
        inHunk = false;
      }
    }

    return result;
  }

  /// Synthesizes unified diff lines for an untracked or newly created file.
  static List<DiffLine> synthesizeAddedFileDiff(String content) {
    final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rawLines = normalized.split('\n');
    if (rawLines.isNotEmpty && rawLines.last.isEmpty && rawLines.length > 1) {
      rawLines.removeLast();
    }
    if (rawLines.length == 1 && rawLines.first.isEmpty && content.isEmpty) {
      return const [];
    }

    final result = <DiffLine>[
      DiffLine(
        type: DiffLineType.hunkHeader,
        content: '@@ -0,0 +1,${rawLines.length} @@ (new file)',
      ),
    ];

    for (var i = 0; i < rawLines.length; i++) {
      result.add(DiffLine(
        type: DiffLineType.added,
        newLineNumber: i + 1,
        content: rawLines[i],
      ));
    }

    return result;
  }

  /// Pairs consecutive removed & added blocks row-by-row for VS Code side-by-side split view.
  static List<SideBySideRow> buildSideBySideRows(List<DiffLine> unifiedLines) {
    final rows = <SideBySideRow>[];
    final removedBuffer = <DiffLine>[];
    final addedBuffer = <DiffLine>[];

    void flushBuffers() {
      if (removedBuffer.isEmpty && addedBuffer.isEmpty) return;
      final count = removedBuffer.length > addedBuffer.length
          ? removedBuffer.length
          : addedBuffer.length;
      for (var i = 0; i < count; i++) {
        rows.add(SideBySideRow(
          left: i < removedBuffer.length ? removedBuffer[i] : null,
          right: i < addedBuffer.length ? addedBuffer[i] : null,
        ));
      }
      removedBuffer.clear();
      addedBuffer.clear();
    }

    for (final line in unifiedLines) {
      switch (line.type) {
        case DiffLineType.hunkHeader:
          flushBuffers();
          rows.add(SideBySideRow(
            isHunkHeader: true,
            hunkHeaderText: line.content,
          ));
          break;
        case DiffLineType.removed:
          removedBuffer.add(line);
          break;
        case DiffLineType.added:
          addedBuffer.add(line);
          break;
        case DiffLineType.context:
          flushBuffers();
          rows.add(SideBySideRow(left: line, right: line));
          break;
        case DiffLineType.meta:
          flushBuffers();
          break;
      }
    }
    flushBuffers();

    return rows;
  }

  /// Overlays parsed unified diff hunks onto the full [currentContent] source file,
  /// marking each current line with VS Code gutter indicators and optionally inserting
  /// deleted (`isDeletedGhost: true`) lines directly at their removal positions.
  static List<SourceDisplayRow> buildAnnotatedSourceRows({
    required String currentContent,
    required List<DiffLine> unifiedLines,
    bool includeInlineDeleted = true,
  }) {
    final normalized =
        currentContent.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final sourceLines = normalized.isEmpty
        ? <String>[]
        : normalized.split('\n');
    if (sourceLines.isNotEmpty && sourceLines.last.isEmpty) {
      sourceLines.removeLast();
    }

    final markers = <int, SourceLineMarker>{};
    final deletedBeforeLine = <int, List<DiffLine>>{};

    // Walk unified diff blocks to identify modified vs purely added vs purely deleted runs
    var i = 0;
    var lastSeenNewLine = 0;
    while (i < unifiedLines.length) {
      final line = unifiedLines[i];
      if (line.type == DiffLineType.context && line.newLineNumber != null) {
        lastSeenNewLine = line.newLineNumber!;
        i++;
        continue;
      }
      if (line.type == DiffLineType.hunkHeader) {
        final hunkMatch = _hunkHeaderRegex.firstMatch(line.content);
        if (hunkMatch != null) {
          final newStart = int.parse(hunkMatch.group(3)!);
          lastSeenNewLine = newStart > 0 ? newStart - 1 : 0;
        }
        i++;
        continue;
      }

      if (line.type == DiffLineType.removed || line.type == DiffLineType.added) {
        final removedRun = <DiffLine>[];
        final addedRun = <DiffLine>[];

        while (i < unifiedLines.length &&
            unifiedLines[i].type == DiffLineType.removed) {
          removedRun.add(unifiedLines[i]);
          i++;
        }
        while (i < unifiedLines.length &&
            unifiedLines[i].type == DiffLineType.added) {
          addedRun.add(unifiedLines[i]);
          if (unifiedLines[i].newLineNumber != null) {
            lastSeenNewLine = unifiedLines[i].newLineNumber!;
          }
          i++;
        }

        if (addedRun.isNotEmpty) {
          final isModification = removedRun.isNotEmpty;
          final firstAddedLine = addedRun.first.newLineNumber ?? 1;
          for (final addedLine in addedRun) {
            if (addedLine.newLineNumber != null) {
              markers[addedLine.newLineNumber!] = isModification
                  ? SourceLineMarker.modified
                  : SourceLineMarker.added;
            }
          }
          if (includeInlineDeleted && removedRun.isNotEmpty) {
            deletedBeforeLine
                .putIfAbsent(firstAddedLine, () => [])
                .addAll(removedRun);
          }
        } else if (removedRun.isNotEmpty) {
          final anchorLine = lastSeenNewLine + 1;
          markers[anchorLine] = SourceLineMarker.deletedAbove;
          if (includeInlineDeleted) {
            deletedBeforeLine
                .putIfAbsent(anchorLine, () => [])
                .addAll(removedRun);
          }
        }
        continue;
      }

      i++;
    }

    final rows = <SourceDisplayRow>[];

    for (var lineIdx = 0; lineIdx < sourceLines.length; lineIdx++) {
      final lineNum = lineIdx + 1;
      final ghosts = deletedBeforeLine.remove(lineNum);
      if (ghosts != null) {
        for (final g in ghosts) {
          rows.add(SourceDisplayRow(
            isDeletedGhost: true,
            oldLineNumber: g.oldLineNumber,
            newLineNumber: null,
            content: g.content,
            marker: SourceLineMarker.unchanged,
          ));
        }
      }

      rows.add(SourceDisplayRow(
        isDeletedGhost: false,
        oldLineNumber: null,
        newLineNumber: lineNum,
        content: sourceLines[lineIdx],
        marker: markers[lineNum] ?? SourceLineMarker.unchanged,
      ));
    }

    // Trailing deletions after the last line of the current file
    final remainingKeys = deletedBeforeLine.keys.toList()..sort();
    for (final key in remainingKeys) {
      for (final g in deletedBeforeLine[key]!) {
        rows.add(SourceDisplayRow(
          isDeletedGhost: true,
          oldLineNumber: g.oldLineNumber,
          newLineNumber: null,
          content: g.content,
          marker: SourceLineMarker.unchanged,
        ));
      }
    }

    return rows;
  }
}
