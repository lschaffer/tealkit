import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/git_diff_models.dart';
import '../../services/git_service.dart';
import 'git_diff_viewer.dart';

/// Right-side panel tab displaying Git branch status, changed files list,
/// quick stage/unstage/discard actions, and a VS Code-style source + diff viewer.
class GitDiffPanel extends StatefulWidget {
  final GitService gitService;
  final VoidCallback onShowDiffDialog;

  const GitDiffPanel({
    super.key,
    required this.gitService,
    required this.onShowDiffDialog,
  });

  @override
  State<GitDiffPanel> createState() => _GitDiffPanelState();
}

class _GitDiffPanelState extends State<GitDiffPanel> {
  static const double _minChangesHeight = 72.0;
  static const double _defaultChangesHeight = 165.0;
  static const double _minViewerHeight = 140.0;
  static const String _keyChangesListHeight = 'git_diff_changes_list_height';

  bool _filesExpanded = true;
  double _changesListHeight = _defaultChangesHeight;
  bool _isDraggingSplitter = false;
  bool _isHoveringSplitter = false;
  final ScrollController _filesScrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadSavedChangesHeight();
  }

  @override
  void dispose() {
    _filesScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedChangesHeight() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_keyChangesListHeight);
      if (saved != null && saved >= _minChangesHeight && mounted) {
        setState(() => _changesListHeight = saved);
      }
    } catch (_) {}
  }

  Future<void> _saveChangesHeight(double height) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyChangesListHeight, height);
    } catch (_) {}
  }

  Color _statusColor(GitFileStatus status) {
    switch (status) {
      case GitFileStatus.modified:
        return const Color(0xFFD29922);
      case GitFileStatus.added:
      case GitFileStatus.untracked:
        return const Color(0xFF3FB950);
      case GitFileStatus.deleted:
        return const Color(0xFFF85149);
      case GitFileStatus.renamed:
        return const Color(0xFF58A6FF);
      case GitFileStatus.unmerged:
        return Colors.purpleAccent;
    }
  }

  Future<void> _confirmDiscard(
    BuildContext context,
    GitService gitService,
    GitChangedFile file,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            const SizedBox(width: 8),
            Text(
              file.isUntracked ? 'Delete Untracked File?' : 'Discard Changes?',
            ),
          ],
        ),
        content: Text(
          file.isUntracked
              ? 'This will permanently delete "${file.path}" from disk.'
              : 'This will revert all uncommitted changes in "${file.path}" back to HEAD.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(file.isUntracked ? 'Delete' : 'Discard'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await gitService.discardFileChanges(file);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.gitService,
      builder: (context, _) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final gitService = widget.gitService;
    final files = gitService.changedFiles;
    final selected = gitService.selectedFile;

    if (!gitService.isGitRepo) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (gitService.isLoading)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              else
                Icon(
                  Icons.difference_outlined,
                  size: 40,
                  color: theme.colorScheme.onSurfaceVariant.withAlpha(140),
                ),
              const SizedBox(height: 12),
              Text(
                gitService.isLoading
                    ? 'Checking Git repository...'
                    : 'No Git repository detected',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                gitService.isLoading
                    ? 'Inspecting workspace Git status...'
                    : (gitService.errorMessage ??
                          'Select a project folder containing a .git repository in the workspace bar to inspect diffs.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (!gitService.isLoading) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => gitService.refresh(force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Refresh Git Status'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Branch & Quick Actions Header Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withAlpha(45),
            border: Border(
              bottom: BorderSide(
                color: theme.colorScheme.outlineVariant.withAlpha(60),
              ),
            ),
          ),
          child: Row(
            children: [
              // Branch badge
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFB923C).withAlpha(25),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFFB923C).withAlpha(90),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.call_split_rounded,
                        size: 13,
                        color: Color(0xFFFB923C),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          gitService.shortCommit.isNotEmpty
                              ? '${gitService.branchName} (${gitService.shortCommit})'
                              : gitService.branchName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 17),
                tooltip: 'Refresh Git Status & Diff',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () => gitService.refresh(force: true),
              ),
              const SizedBox(width: 4),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.difference_outlined, size: 14),
                label: const Text(
                  'Show Diff',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFB923C).withAlpha(35),
                  foregroundColor: const Color(0xFFFB923C),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 0,
                  ),
                ),
                onPressed: widget.onShowDiffDialog,
              ),
            ],
          ),
        ),

        if (gitService.errorMessage != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: Colors.redAccent.withAlpha(25),
            child: Text(
              gitService.errorMessage!,
              style: const TextStyle(fontSize: 11.5, color: Colors.redAccent),
            ),
          ),

        // 2 & 3. Resizable Changed Files List + Vertical Splitter + Diff Viewer
        Expanded(
          child: (files.isEmpty && gitService.currentDiff == null)
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_outlined,
                          size: 38,
                          color: const Color(0xFF3FB950).withAlpha(200),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Working tree is clean',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'No modified, staged, or untracked files on branch "${gitService.branchName}".',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.refresh_rounded, size: 15),
                          label: const Text('Refresh Status'),
                          onPressed: () => gitService.refresh(force: true),
                        ),
                      ],
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    const headerAndSplitterOverhead = 38.0;
                    final maxChangesHeight = math.max(
                      _minChangesHeight,
                      math.min(
                        constraints.maxHeight -
                            headerAndSplitterOverhead -
                            _minViewerHeight,
                        constraints.maxHeight * 0.72,
                      ),
                    );
                    final effectiveChangesHeight = _changesListHeight.clamp(
                      _minChangesHeight,
                      maxChangesHeight,
                    );

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (files.isNotEmpty) ...[
                          InkWell(
                            onTap: () => setState(
                              () => _filesExpanded = !_filesExpanded,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withAlpha(30),
                              child: Row(
                                children: [
                                  Icon(
                                    _filesExpanded
                                        ? Icons.keyboard_arrow_down
                                        : Icons.keyboard_arrow_right,
                                    size: 16,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'CHANGES',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.6,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        0xFFFB923C,
                                      ).withAlpha(40),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${files.length}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFFB923C),
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (selected != null)
                                    Text(
                                      'Double-click file for split modal',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: theme
                                            .colorScheme
                                            .onSurfaceVariant
                                            .withAlpha(140),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (_filesExpanded) ...[
                            SizedBox(
                              height: effectiveChangesHeight,
                              child: Scrollbar(
                                controller: _filesScrollCtrl,
                                thumbVisibility: true,
                                child: ListView.builder(
                                  controller: _filesScrollCtrl,
                                  itemCount: files.length,
                                  itemBuilder: (ctx, idx) {
                                    final file = files[idx];
                                    final isSelected =
                                        selected?.path == file.path;
                                    final statusColor = _statusColor(
                                      file.primaryStatus,
                                    );

                                    return InkWell(
                                      onTap: () => gitService.selectFile(file),
                                      onDoubleTap: () async {
                                        await gitService.selectFile(file);
                                        widget.onShowDiffDialog();
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? const Color(
                                                  0xFFFB923C,
                                                ).withAlpha(30)
                                              : Colors.transparent,
                                          border: Border(
                                            left: BorderSide(
                                              width: 3,
                                              color: isSelected
                                                  ? const Color(0xFFFB923C)
                                                  : Colors.transparent,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.insert_drive_file_outlined,
                                              size: 14,
                                              color: statusColor,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Tooltip(
                                                message: file.path,
                                                child: Row(
                                                  children: [
                                                    Flexible(
                                                      flex: 2,
                                                      child: Text(
                                                        file.fileName,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontWeight: isSelected
                                                              ? FontWeight.w600
                                                              : FontWeight
                                                                    .normal,
                                                        ),
                                                      ),
                                                    ),
                                                    if (file
                                                        .directoryPath
                                                        .isNotEmpty) ...[
                                                      const SizedBox(width: 5),
                                                      Flexible(
                                                        flex: 3,
                                                        child: Text(
                                                          file.directoryPath,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 10.5,
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant
                                                                .withAlpha(150),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (file.additions > 0 ||
                                                file.deletions > 0) ...[
                                              if (file.additions > 0)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 4,
                                                      ),
                                                  child: Text(
                                                    '+${file.additions}',
                                                    style: const TextStyle(
                                                      fontFamily: 'monospace',
                                                      fontSize: 10,
                                                      color: Color(0xFF3FB950),
                                                    ),
                                                  ),
                                                ),
                                              if (file.deletions > 0)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 4,
                                                      ),
                                                  child: Text(
                                                    '-${file.deletions}',
                                                    style: const TextStyle(
                                                      fontFamily: 'monospace',
                                                      fontSize: 10,
                                                      color: Color(0xFFF85149),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                            const SizedBox(width: 4),
                                            if (file.hasUnstaged ||
                                                file.isUntracked)
                                              IconButton(
                                                icon: const Icon(
                                                  Icons.add,
                                                  size: 14,
                                                ),
                                                tooltip: 'Stage File (git add)',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 22,
                                                      minHeight: 22,
                                                    ),
                                                onPressed: () =>
                                                    gitService.stageFile(file),
                                              ),
                                            if (file.isStaged)
                                              IconButton(
                                                icon: const Icon(
                                                  Icons.remove,
                                                  size: 14,
                                                ),
                                                tooltip: 'Unstage File',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 22,
                                                      minHeight: 22,
                                                    ),
                                                onPressed: () => gitService
                                                    .unstageFile(file),
                                              ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.undo_rounded,
                                                size: 14,
                                              ),
                                              tooltip: file.isUntracked
                                                  ? 'Delete Untracked File'
                                                  : 'Discard Changes',
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding: EdgeInsets.zero,
                                              constraints: const BoxConstraints(
                                                minWidth: 22,
                                                minHeight: 22,
                                              ),
                                              onPressed: () => _confirmDiscard(
                                                context,
                                                gitService,
                                                file,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            SizedBox(
                                              width: 14,
                                              child: Text(
                                                file.statusBadge,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: statusColor,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            // Draggable Vertical Slider between Changes List & Diff Viewer
                            MouseRegion(
                              cursor: SystemMouseCursors.resizeRow,
                              onEnter: (_) =>
                                  setState(() => _isHoveringSplitter = true),
                              onExit: (_) =>
                                  setState(() => _isHoveringSplitter = false),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onDoubleTap: () {
                                  setState(() {
                                    _changesListHeight = _defaultChangesHeight;
                                  });
                                  _saveChangesHeight(_defaultChangesHeight);
                                },
                                onVerticalDragStart: (_) {
                                  setState(() => _isDraggingSplitter = true);
                                },
                                onVerticalDragUpdate: (details) {
                                  setState(() {
                                    _changesListHeight =
                                        (_changesListHeight + details.delta.dy)
                                            .clamp(
                                              _minChangesHeight,
                                              maxChangesHeight,
                                            );
                                  });
                                },
                                onVerticalDragEnd: (_) {
                                  setState(() => _isDraggingSplitter = false);
                                  _saveChangesHeight(_changesListHeight);
                                },
                                child: Tooltip(
                                  message:
                                      'Drag vertically to resize Changes list & Diff viewer (Double-click to reset)',
                                  waitDuration: const Duration(
                                    milliseconds: 500,
                                  ),
                                  child: Container(
                                    height: 9,
                                    color:
                                        (_isDraggingSplitter ||
                                            _isHoveringSplitter)
                                        ? const Color(0xFFFB923C).withAlpha(22)
                                        : theme
                                              .colorScheme
                                              .surfaceContainerHighest
                                              .withAlpha(35),
                                    alignment: Alignment.center,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 120,
                                          ),
                                          height:
                                              (_isDraggingSplitter ||
                                                  _isHoveringSplitter)
                                              ? 2.5
                                              : 1,
                                          width: double.infinity,
                                          color:
                                              (_isDraggingSplitter ||
                                                  _isHoveringSplitter)
                                              ? const Color(0xFFFB923C)
                                              : theme.colorScheme.outlineVariant
                                                    .withAlpha(90),
                                        ),
                                        AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 120,
                                          ),
                                          width: 36,
                                          height: 3,
                                          decoration: BoxDecoration(
                                            color:
                                                (_isDraggingSplitter ||
                                                    _isHoveringSplitter)
                                                ? const Color(0xFFFB923C)
                                                : theme
                                                      .colorScheme
                                                      .onSurfaceVariant
                                                      .withAlpha(110),
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ] else
                            const Divider(height: 1),
                        ],
                        Expanded(
                          child: GitDiffViewer(
                            key: ValueKey(
                              'panel_${gitService.selectedFile?.path ?? ''}',
                            ),
                            diffData: gitService.currentDiff,
                            isLoading:
                                gitService.isLoadingDiff ||
                                gitService.isLoading,
                            initialViewMode: GitDiffViewMode.sourceWithDiff,
                            stagedOnly: gitService.stagedOnly,
                            onStagedOnlyChanged: (val) =>
                                gitService.setStagedOnly(val),
                            onExpandFullScreen: widget.onShowDiffDialog,
                            compactToolbar: true,
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}
