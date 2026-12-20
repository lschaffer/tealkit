import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../models/git_diff_models.dart';
import '../../utils/code_syntax_highlighter.dart';

/// Viewing modes for the VS Code-style diff & source viewer.
enum GitDiffViewMode { sourceWithDiff, unified, sideBySide }

/// VS Code-inspired viewer showing current source code annotated with Git diff
/// markers/inline deletions, classic unified diff, and synchronized side-by-side split diff.
class GitDiffViewer extends StatefulWidget {
  final GitFileDiffData? diffData;
  final bool isLoading;
  final GitDiffViewMode initialViewMode;
  final bool stagedOnly;
  final ValueChanged<bool>? onStagedOnlyChanged;
  final VoidCallback? onExpandFullScreen;
  final bool compactToolbar;

  const GitDiffViewer({
    super.key,
    required this.diffData,
    this.isLoading = false,
    this.initialViewMode = GitDiffViewMode.sourceWithDiff,
    this.stagedOnly = false,
    this.onStagedOnlyChanged,
    this.onExpandFullScreen,
    this.compactToolbar = false,
  });

  @override
  State<GitDiffViewer> createState() => _GitDiffViewerState();
}

class _GitDiffViewerState extends State<GitDiffViewer> {
  static const double _lineHeight = 20.0;
  static const double _charWidth = 7.4;

  late GitDiffViewMode _viewMode;
  bool _showInlineDeletedInSource = true;

  final ScrollController _singleVScroll = ScrollController();
  final ScrollController _singleHScroll = ScrollController();

  final ScrollController _leftVScroll = ScrollController();
  final ScrollController _rightVScroll = ScrollController();
  final ScrollController _leftHScroll = ScrollController();
  final ScrollController _rightHScroll = ScrollController();
  bool _syncingVertical = false;

  @override
  void initState() {
    super.initState();
    _viewMode = widget.initialViewMode;
    _leftVScroll.addListener(_onLeftVScroll);
    _rightVScroll.addListener(_onRightVScroll);
  }

  void _onLeftVScroll() {
    if (_syncingVertical || !_rightVScroll.hasClients) return;
    _syncingVertical = true;
    final target = _leftVScroll.offset.clamp(
      0.0,
      _rightVScroll.position.maxScrollExtent,
    );
    if ((_rightVScroll.offset - target).abs() > 0.5) {
      _rightVScroll.jumpTo(target);
    }
    _syncingVertical = false;
  }

  void _onRightVScroll() {
    if (_syncingVertical || !_leftVScroll.hasClients) return;
    _syncingVertical = true;
    final target = _rightVScroll.offset.clamp(
      0.0,
      _leftVScroll.position.maxScrollExtent,
    );
    if ((_leftVScroll.offset - target).abs() > 0.5) {
      _leftVScroll.jumpTo(target);
    }
    _syncingVertical = false;
  }

  @override
  void dispose() {
    _singleVScroll.dispose();
    _singleHScroll.dispose();
    _leftVScroll.dispose();
    _rightVScroll.dispose();
    _leftHScroll.dispose();
    _rightHScroll.dispose();
    super.dispose();
  }

  void _copyDiff(GitFileDiffData data) {
    final text = data.rawUnifiedDiff.isNotEmpty
        ? data.rawUnifiedDiff
        : data.currentContent;
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          data.rawUnifiedDiff.isNotEmpty
              ? 'Unified diff copied to clipboard'
              : 'File source copied to clipboard',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  double _computeMaxLineWidth(Iterable<String> lines, double gutterWidth) {
    var maxLen = 40;
    for (final line in lines) {
      if (line.length > maxLen) {
        maxLen = line.length;
      }
    }
    final cappedChars = math.min(maxLen, 500);
    return gutterWidth + (cappedChars * _charWidth) + 48.0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final data = widget.diffData;

    if (widget.isLoading && data == null) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: Color(0xFFFB923C),
          ),
        ),
      );
    }

    if (data == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Select a changed file to inspect source & Git diff.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFileHeaderToolbar(context, data),
        if (widget.isLoading)
          const LinearProgressIndicator(minHeight: 2, color: Color(0xFFFB923C)),
        Expanded(child: _buildDiffBody(context, data, isDark)),
      ],
    );
  }

  Widget _buildFileHeaderToolbar(BuildContext context, GitFileDiffData data) {
    final theme = Theme.of(context);
    final adds = data.additionsCount;
    final dels = data.deletionsCount;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withAlpha(55),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withAlpha(60),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildStatusPill(data.file),
              const SizedBox(width: 8),
              Expanded(
                child: Tooltip(
                  message: data.file.originalPath != null
                      ? '${data.file.originalPath} -> ${data.file.path}'
                      : data.file.path,
                  child: Text(
                    data.file.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (data.isClean)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.grey.withAlpha(35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'clean',
                    style: TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                )
              else ...[
                if (adds > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      '+$adds',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF3FB950),
                      ),
                    ),
                  ),
                if (dels > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      '-$dels',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFF85149),
                      ),
                    ),
                  ),
              ],
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.copy_outlined, size: 15),
                tooltip: 'Copy Diff / Source',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                onPressed: () => _copyDiff(data),
              ),
              if (widget.onExpandFullScreen != null)
                IconButton(
                  icon: const Icon(
                    Icons.open_in_full_rounded,
                    size: 15,
                    color: Color(0xFFFB923C),
                  ),
                  tooltip: 'Show Diff in Fullscreen Split View',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                  ),
                  onPressed: widget.onExpandFullScreen,
                ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildViewModeSwitcher(theme),
                if (_viewMode == GitDiffViewMode.sourceWithDiff) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message:
                        'Toggle inline deleted lines from HEAD inside current source view',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => setState(() {
                        _showInlineDeletedInSource =
                            !_showInlineDeletedInSource;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _showInlineDeletedInSource
                              ? const Color(0xFFF85149).withAlpha(28)
                              : theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _showInlineDeletedInSource
                                ? const Color(0xFFF85149).withAlpha(110)
                                : theme.colorScheme.outlineVariant.withAlpha(
                                    70,
                                  ),
                          ),
                        ),
                        child: Text(
                          _showInlineDeletedInSource
                              ? 'Inline - Lines: On'
                              : 'Inline - Lines: Off',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: _showInlineDeletedInSource
                                ? const Color(0xFFF85149)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (data.file.isStaged &&
                    widget.onStagedOnlyChanged != null) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () =>
                        widget.onStagedOnlyChanged!(!widget.stagedOnly),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: widget.stagedOnly
                            ? const Color(0xFFFB923C).withAlpha(35)
                            : theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: widget.stagedOnly
                              ? const Color(0xFFFB923C)
                              : theme.colorScheme.outlineVariant.withAlpha(70),
                        ),
                      ),
                      child: Text(
                        widget.stagedOnly ? 'Staged Only' : 'All vs HEAD',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: widget.stagedOnly
                              ? const Color(0xFFFB923C)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewModeSwitcher(ThemeData theme) {
    Widget pill(GitDiffViewMode mode, String label, IconData icon) {
      final selected = _viewMode == mode;
      return InkWell(
        borderRadius: BorderRadius.circular(5),
        onTap: () => setState(() => _viewMode = mode),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFFB923C) : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 12,
                color: selected
                    ? Colors.white
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? Colors.white
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withAlpha(70),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          pill(
            GitDiffViewMode.sourceWithDiff,
            'Source + Diff',
            Icons.code_rounded,
          ),
          pill(
            GitDiffViewMode.unified,
            'Inline Diff',
            Icons.view_agenda_outlined,
          ),
          pill(
            GitDiffViewMode.sideBySide,
            'Side-by-Side',
            Icons.vertical_split_outlined,
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill(GitChangedFile file) {
    final Color color;
    switch (file.primaryStatus) {
      case GitFileStatus.modified:
        color = const Color(0xFFD29922);
        break;
      case GitFileStatus.added:
      case GitFileStatus.untracked:
        color = const Color(0xFF3FB950);
        break;
      case GitFileStatus.deleted:
        color = const Color(0xFFF85149);
        break;
      case GitFileStatus.renamed:
        color = const Color(0xFF58A6FF);
        break;
      case GitFileStatus.unmerged:
        color = Colors.purpleAccent;
        break;
    }

    return Container(
      width: 18,
      height: 18,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withAlpha(35),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withAlpha(130)),
      ),
      child: Text(
        file.statusBadge,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
          color: color,
        ),
      ),
    );
  }

  Widget _buildDiffBody(
    BuildContext context,
    GitFileDiffData data,
    bool isDark,
  ) {
    final theme = Theme.of(context);

    if (data.errorMessage != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Text(
            data.errorMessage!,
            style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
          ),
        ),
      );
    }

    if (data.isBinary) {
      return _buildNoticeBox(
        theme,
        Icons.inventory_2_outlined,
        'Binary file (${data.file.fileName})',
        'Binary file changes cannot be displayed as a text diff.',
      );
    }

    if (data.isTooLarge) {
      return _buildNoticeBox(
        theme,
        Icons.warning_amber_rounded,
        'File too large to preview',
        'Files larger than 1.5 MB are skipped for responsive rendering.',
      );
    }

    switch (_viewMode) {
      case GitDiffViewMode.sourceWithDiff:
        return _buildSourceWithDiffView(context, data, isDark);
      case GitDiffViewMode.unified:
        return _buildUnifiedDiffView(context, data, isDark);
      case GitDiffViewMode.sideBySide:
        return _buildSideBySideView(context, data, isDark);
    }
  }

  Widget _buildNoticeBox(
    ThemeData theme,
    IconData icon,
    String title,
    String subtitle,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceWithDiffView(
    BuildContext context,
    GitFileDiffData data,
    bool isDark,
  ) {
    final rows = _showInlineDeletedInSource
        ? data.sourceDisplayRows
        : GitDiffParser.buildAnnotatedSourceRows(
            currentContent: data.currentContent,
            unifiedLines: data.unifiedLines,
            includeInlineDeleted: false,
          );

    if (rows.isEmpty) {
      return _buildNoticeBox(
        Theme.of(context),
        Icons.description_outlined,
        data.file.primaryStatus == GitFileStatus.deleted
            ? 'File deleted in working tree'
            : 'Empty file',
        data.file.primaryStatus == GitFileStatus.deleted
            ? 'Switch to "Inline Diff" or "Side-by-Side" to inspect deleted contents.'
            : 'This file has 0 lines.',
      );
    }

    final editorBg = isDark ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF);
    final gutterBg = isDark ? const Color(0xFF252526) : const Color(0xFFF6F8FA);
    final lineNumColor = isDark
        ? const Color(0xFF858585)
        : const Color(0xFF6E7781);
    final contentWidth = _computeMaxLineWidth(rows.map((r) => r.content), 76.0);

    return Container(
      color: editorBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = math.max(constraints.maxWidth, contentWidth);
          return Scrollbar(
            controller: _singleHScroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _singleHScroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: width,
                child: SelectionArea(
                  child: Scrollbar(
                    controller: _singleVScroll,
                    thumbVisibility: true,
                    child: ListView.builder(
                      controller: _singleVScroll,
                      itemExtent: _lineHeight,
                      itemCount: rows.length,
                      itemBuilder: (ctx, idx) {
                        final row = rows[idx];
                        Color? rowBg;
                        Color gutterBar = Colors.transparent;
                        String prefix = ' ';
                        Color prefixColor = Colors.transparent;

                        if (row.isDeletedGhost) {
                          rowBg = isDark
                              ? const Color(0x33F85149)
                              : const Color(0x24CF222E);
                          gutterBar = const Color(0xFFF85149);
                          prefix = '-';
                          prefixColor = const Color(0xFFF85149);
                        } else if (row.marker == SourceLineMarker.added) {
                          rowBg = isDark
                              ? const Color(0x2B2EA043)
                              : const Color(0x242DA44E);
                          gutterBar = const Color(0xFF3FB950);
                          prefix = '+';
                          prefixColor = const Color(0xFF3FB950);
                        } else if (row.marker == SourceLineMarker.modified) {
                          rowBg = isDark
                              ? const Color(0x222EA043)
                              : const Color(0x1E2DA44E);
                          gutterBar = const Color(0xFF58A6FF);
                          prefix = '+';
                          prefixColor = const Color(0xFF3FB950);
                        } else if (row.marker ==
                            SourceLineMarker.deletedAbove) {
                          gutterBar = const Color(0xFFF85149);
                        }

                        final lineNumStr = row.isDeletedGhost
                            ? '${row.oldLineNumber ?? ''}'
                            : '${row.newLineNumber ?? ''}';

                        return Container(
                          height: _lineHeight,
                          color: rowBg ?? editorBg,
                          child: Row(
                            children: [
                              // Gutter container
                              Container(
                                width: 68,
                                height: _lineHeight,
                                color: rowBg ?? gutterBg,
                                child: Row(
                                  children: [
                                    Container(
                                      width: 3,
                                      height: _lineHeight,
                                      color: gutterBar,
                                    ),
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: Text(
                                          lineNumStr,
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            height: 1.4,
                                            color: row.isDeletedGhost
                                                ? const Color(0xFFF85149)
                                                : lineNumColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 14,
                                      child: Text(
                                        prefix,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: prefixColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: RichText(
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.clip,
                                  text: TextSpan(
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      height: 1.4,
                                    ),
                                    children: CodeSyntaxHighlighter.buildSpans(
                                      row.content,
                                      filePath: data.file.path,
                                      isDark: isDark,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildUnifiedDiffView(
    BuildContext context,
    GitFileDiffData data,
    bool isDark,
  ) {
    final lines = data.unifiedLines;
    if (lines.isEmpty) {
      return _buildNoticeBox(
        Theme.of(context),
        Icons.check_circle_outline,
        'No diff hunks',
        data.isClean
            ? 'Working tree matches HEAD for this file.'
            : 'No textual differences to display.',
      );
    }

    final editorBg = isDark ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF);
    final gutterBg = isDark ? const Color(0xFF252526) : const Color(0xFFF6F8FA);
    final lineNumColor = isDark
        ? const Color(0xFF858585)
        : const Color(0xFF6E7781);
    final contentWidth = _computeMaxLineWidth(
      lines.map((l) => l.content),
      106.0,
    );

    return Container(
      color: editorBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = math.max(constraints.maxWidth, contentWidth);
          return Scrollbar(
            controller: _singleHScroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _singleHScroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: width,
                child: SelectionArea(
                  child: Scrollbar(
                    controller: _singleVScroll,
                    thumbVisibility: true,
                    child: ListView.builder(
                      controller: _singleVScroll,
                      itemExtent: _lineHeight,
                      itemCount: lines.length,
                      itemBuilder: (ctx, idx) {
                        final line = lines[idx];
                        if (line.type == DiffLineType.hunkHeader) {
                          return Container(
                            height: _lineHeight,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            alignment: Alignment.centerLeft,
                            color: isDark
                                ? const Color(0xFF1A2A3A)
                                : const Color(0xFFE3F2FD),
                            child: Text(
                              line.content,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFF79C0FF)
                                    : const Color(0xFF0969DA),
                              ),
                            ),
                          );
                        }

                        Color? rowBg;
                        Color gutterBar = Colors.transparent;
                        String prefix = ' ';
                        Color prefixColor = Colors.transparent;

                        if (line.type == DiffLineType.added) {
                          rowBg = isDark
                              ? const Color(0x2E2EA043)
                              : const Color(0x242DA44E);
                          gutterBar = const Color(0xFF3FB950);
                          prefix = '+';
                          prefixColor = const Color(0xFF3FB950);
                        } else if (line.type == DiffLineType.removed) {
                          rowBg = isDark
                              ? const Color(0x33F85149)
                              : const Color(0x24CF222E);
                          gutterBar = const Color(0xFFF85149);
                          prefix = '-';
                          prefixColor = const Color(0xFFF85149);
                        }

                        return Container(
                          height: _lineHeight,
                          color: rowBg ?? editorBg,
                          child: Row(
                            children: [
                              Container(
                                width: 96,
                                height: _lineHeight,
                                color: rowBg ?? gutterBg,
                                child: Row(
                                  children: [
                                    Container(
                                      width: 3,
                                      height: _lineHeight,
                                      color: gutterBar,
                                    ),
                                    SizedBox(
                                      width: 38,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 4,
                                        ),
                                        child: Text(
                                          line.oldLineNumber?.toString() ?? '',
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            color: lineNumColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 38,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 4,
                                        ),
                                        child: Text(
                                          line.newLineNumber?.toString() ?? '',
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            color: lineNumColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 14,
                                      child: Text(
                                        prefix,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: prefixColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: RichText(
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.clip,
                                  text: TextSpan(
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      height: 1.4,
                                    ),
                                    children: CodeSyntaxHighlighter.buildSpans(
                                      line.content,
                                      filePath: data.file.path,
                                      isDark: isDark,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSideBySideView(
    BuildContext context,
    GitFileDiffData data,
    bool isDark,
  ) {
    final rows = data.sideBySideRows;
    if (rows.isEmpty) {
      return _buildNoticeBox(
        Theme.of(context),
        Icons.check_circle_outline,
        'No diff hunks',
        data.isClean
            ? 'Working tree matches HEAD for this file.'
            : 'No textual differences to display.',
      );
    }

    final theme = Theme.of(context);
    final editorBg = isDark ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF);
    final leftMaxWidth = _computeMaxLineWidth(
      rows.map(
        (r) =>
            r.isHunkHeader ? (r.hunkHeaderText ?? '') : (r.left?.content ?? ''),
      ),
      64.0,
    );
    final rightMaxWidth = _computeMaxLineWidth(
      rows.map(
        (r) => r.isHunkHeader
            ? (r.hunkHeaderText ?? '')
            : (r.right?.content ?? ''),
      ),
      64.0,
    );

    return Column(
      children: [
        // Split Header Labels (Original HEAD vs Working Tree)
        Container(
          height: 24,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withAlpha(70),
            border: Border(
              bottom: BorderSide(
                color: theme.colorScheme.outlineVariant.withAlpha(60),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.history,
                        size: 12,
                        color: Color(0xFFF85149),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        widget.stagedOnly ? 'HEAD' : 'Original (HEAD)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: theme.colorScheme.outlineVariant.withAlpha(80),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.edit_note_rounded,
                        size: 14,
                        color: Color(0xFF3FB950),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.stagedOnly
                            ? 'Staged (Index)'
                            : 'Working Tree (Current)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: editorBg,
            child: Row(
              children: [
                // Left Pane (Original)
                Expanded(
                  child: _buildSidePane(
                    rows: rows,
                    isLeft: true,
                    filePath: data.file.path,
                    isDark: isDark,
                    vController: _leftVScroll,
                    hController: _leftHScroll,
                    minContentWidth: leftMaxWidth,
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: theme.colorScheme.outlineVariant.withAlpha(90),
                ),
                // Right Pane (Current)
                Expanded(
                  child: _buildSidePane(
                    rows: rows,
                    isLeft: false,
                    filePath: data.file.path,
                    isDark: isDark,
                    vController: _rightVScroll,
                    hController: _rightHScroll,
                    minContentWidth: rightMaxWidth,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSidePane({
    required List<SideBySideRow> rows,
    required bool isLeft,
    required String filePath,
    required bool isDark,
    required ScrollController vController,
    required ScrollController hController,
    required double minContentWidth,
  }) {
    final editorBg = isDark ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF);
    final gutterBg = isDark ? const Color(0xFF252526) : const Color(0xFFF6F8FA);
    final emptyBg = isDark ? const Color(0x10FFFFFF) : const Color(0x09000000);
    final lineNumColor = isDark
        ? const Color(0xFF858585)
        : const Color(0xFF6E7781);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(constraints.maxWidth, minContentWidth);
        return Scrollbar(
          controller: hController,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: hController,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: SelectionArea(
                child: Scrollbar(
                  controller: vController,
                  thumbVisibility: !isLeft,
                  child: ListView.builder(
                    controller: vController,
                    itemExtent: _lineHeight,
                    itemCount: rows.length,
                    itemBuilder: (ctx, idx) {
                      final row = rows[idx];
                      if (row.isHunkHeader) {
                        return Container(
                          height: _lineHeight,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          alignment: Alignment.centerLeft,
                          color: isDark
                              ? const Color(0xFF1A2A3A)
                              : const Color(0xFFE3F2FD),
                          child: Text(
                            isLeft ? (row.hunkHeaderText ?? '') : '',
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFF79C0FF)
                                  : const Color(0xFF0969DA),
                            ),
                          ),
                        );
                      }

                      final cell = isLeft ? row.left : row.right;
                      if (cell == null) {
                        return Container(height: _lineHeight, color: emptyBg);
                      }

                      Color? bg;
                      Color gutterBar = Colors.transparent;
                      String prefix = ' ';
                      Color prefixColor = Colors.transparent;

                      if (cell.type == DiffLineType.removed) {
                        bg = isDark
                            ? const Color(0x33F85149)
                            : const Color(0x24CF222E);
                        gutterBar = const Color(0xFFF85149);
                        prefix = '-';
                        prefixColor = const Color(0xFFF85149);
                      } else if (cell.type == DiffLineType.added) {
                        bg = isDark
                            ? const Color(0x2E2EA043)
                            : const Color(0x242DA44E);
                        gutterBar = const Color(0xFF3FB950);
                        prefix = '+';
                        prefixColor = const Color(0xFF3FB950);
                      }

                      final lineNum = isLeft
                          ? cell.oldLineNumber
                          : cell.newLineNumber;

                      return Container(
                        height: _lineHeight,
                        color: bg ?? editorBg,
                        child: Row(
                          children: [
                            Container(
                              width: 58,
                              height: _lineHeight,
                              color: bg ?? gutterBg,
                              child: Row(
                                children: [
                                  Container(
                                    width: 3,
                                    height: _lineHeight,
                                    color: gutterBar,
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 5),
                                      child: Text(
                                        lineNum?.toString() ?? '',
                                        textAlign: TextAlign.right,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5,
                                          color: lineNumColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 13,
                                    child: Text(
                                      prefix,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: prefixColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: RichText(
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.clip,
                                text: TextSpan(
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                  children: CodeSyntaxHighlighter.buildSpans(
                                    cell.content,
                                    filePath: filePath,
                                    isDark: isDark,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
