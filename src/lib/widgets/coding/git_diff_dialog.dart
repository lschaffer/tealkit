import 'package:material_ui/material_ui.dart';

import '../../models/git_diff_models.dart';
import '../../services/git_service.dart';
import 'git_diff_viewer.dart';

/// Fullscreen VS Code-style Git Diff modal opened by the "Show Diff" action.
class GitDiffDialog extends StatefulWidget {
  final GitService gitService;
  final String? initialFilePath;

  const GitDiffDialog({
    super.key,
    required this.gitService,
    this.initialFilePath,
  });

  static Future<void> show(
    BuildContext context, {
    required GitService gitService,
    String? initialFilePath,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => GitDiffDialog(
        gitService: gitService,
        initialFilePath: initialFilePath,
      ),
    );
  }

  @override
  State<GitDiffDialog> createState() => _GitDiffDialogState();
}

class _GitDiffDialogState extends State<GitDiffDialog> {
  static const double _defaultSidebarWidth = 270.0;
  static const double _minSidebarWidth = 180.0;
  static const double _maxSidebarWidth = 520.0;

  final TextEditingController _filterCtrl = TextEditingController();
  String _filterQuery = '';
  double _sidebarWidth = _defaultSidebarWidth;
  bool _isDraggingSidebar = false;
  bool _isHoveringSidebar = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final gitService = widget.gitService;
      if (widget.initialFilePath != null &&
          widget.initialFilePath!.trim().isNotEmpty) {
        gitService.selectFileByPath(widget.initialFilePath!);
      } else {
        gitService.refresh();
      }
    });
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.gitService,
      builder: (context, _) => _buildDialog(context),
    );
  }

  Widget _buildDialog(BuildContext context) {
    final theme = Theme.of(context);
    final gitService = widget.gitService;
    final allFiles = gitService.changedFiles;
    final query = _filterQuery.trim().toLowerCase();
    final filteredFiles = query.isEmpty
        ? allFiles
        : allFiles.where((f) => f.path.toLowerCase().contains(query)).toList();
    final selected = gitService.selectedFile;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      backgroundColor: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: MediaQuery.of(context).size.width * 0.94,
          height: MediaQuery.of(context).size.height * 0.92,
          child: Column(
            children: [
              // Top Dialog Bar
              Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withAlpha(
                    80,
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: theme.colorScheme.outlineVariant.withAlpha(60),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.difference_outlined,
                      color: Color(0xFFFB923C),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Git Diff — ${gitService.branchName}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFB923C).withAlpha(30),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFFB923C).withAlpha(90),
                        ),
                      ),
                      child: Text(
                        '${allFiles.length} ${allFiles.length == 1 ? 'file' : 'files'} changed',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFB923C),
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      tooltip: 'Refresh Git Status',
                      onPressed: () => gitService.refresh(force: true),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      tooltip: 'Close Diff Viewer',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Main Split Body: Changed Files Sidebar + VS Code Diff Viewer
              Expanded(
                child: Row(
                  children: [
                    // Left Changed Files Sidebar
                    Container(
                      width: _sidebarWidth,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withAlpha(28),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: TextField(
                              controller: _filterCtrl,
                              style: const TextStyle(fontSize: 12),
                              decoration: InputDecoration(
                                hintText: 'Filter changed files...',
                                prefixIcon: const Icon(Icons.search, size: 16),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                suffixIcon: _filterQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear, size: 15),
                                        onPressed: () {
                                          _filterCtrl.clear();
                                          setState(() => _filterQuery = '');
                                        },
                                      )
                                    : null,
                              ),
                              onChanged: (v) =>
                                  setState(() => _filterQuery = v),
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: filteredFiles.isEmpty
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Text(
                                        allFiles.isEmpty
                                            ? 'Working tree is clean'
                                            : 'No matching files',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    itemCount: filteredFiles.length,
                                    itemBuilder: (ctx, idx) {
                                      final file = filteredFiles[idx];
                                      final isSel = selected?.path == file.path;
                                      final statusColor = _statusColor(
                                        file.primaryStatus,
                                      );
                                      return InkWell(
                                        onTap: () =>
                                            gitService.selectFile(file),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isSel
                                                ? const Color(
                                                    0xFFFB923C,
                                                  ).withAlpha(32)
                                                : Colors.transparent,
                                            border: Border(
                                              left: BorderSide(
                                                width: 3,
                                                color: isSel
                                                    ? const Color(0xFFFB923C)
                                                    : Colors.transparent,
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons
                                                    .insert_drive_file_outlined,
                                                size: 14,
                                                color: statusColor,
                                              ),
                                              const SizedBox(width: 7),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      file.fileName,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: isSel
                                                            ? FontWeight.w600
                                                            : FontWeight.normal,
                                                      ),
                                                    ),
                                                    if (file
                                                        .directoryPath
                                                        .isNotEmpty)
                                                      Text(
                                                        file.directoryPath,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant
                                                              .withAlpha(160),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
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
                                              const SizedBox(width: 6),
                                              Text(
                                                file.statusBadge,
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: statusColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),

                    // Horizontal Resizer Handle between Sidebar & Diff Viewer
                    MouseRegion(
                      cursor: SystemMouseCursors.resizeColumn,
                      onEnter: (_) => setState(() => _isHoveringSidebar = true),
                      onExit: (_) => setState(() => _isHoveringSidebar = false),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: () => setState(
                          () => _sidebarWidth = _defaultSidebarWidth,
                        ),
                        onHorizontalDragStart: (_) =>
                            setState(() => _isDraggingSidebar = true),
                        onHorizontalDragUpdate: (details) {
                          setState(() {
                            _sidebarWidth = (_sidebarWidth + details.delta.dx)
                                .clamp(_minSidebarWidth, _maxSidebarWidth);
                          });
                        },
                        onHorizontalDragEnd: (_) =>
                            setState(() => _isDraggingSidebar = false),
                        child: Tooltip(
                          message:
                              'Drag to resize file sidebar (Double-click to reset)',
                          waitDuration: const Duration(milliseconds: 500),
                          child: Container(
                            width: 9,
                            color: Colors.transparent,
                            alignment: Alignment.center,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              width: (_isDraggingSidebar || _isHoveringSidebar)
                                  ? 3
                                  : 1,
                              color: (_isDraggingSidebar || _isHoveringSidebar)
                                  ? const Color(0xFFFB923C)
                                  : theme.colorScheme.outlineVariant.withAlpha(
                                      80,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Right Diff Viewer (Side-by-Side default in Fullscreen Modal)
                    Expanded(
                      child: GitDiffViewer(
                        key: ValueKey(
                          'dialog_${gitService.selectedFile?.path ?? ''}',
                        ),
                        diffData: gitService.currentDiff,
                        isLoading:
                            gitService.isLoadingDiff || gitService.isLoading,
                        initialViewMode: GitDiffViewMode.sideBySide,
                        stagedOnly: gitService.stagedOnly,
                        onStagedOnlyChanged: (val) =>
                            gitService.setStagedOnly(val),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
