import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:dart_mcp_core/dart_mcp_core.dart';

/// Modal dialog for browsing and searching through episodic memory archives
/// stashed during conversation context compression or active sessions.
class TealKitMemoryArchiveDialog extends StatefulWidget {
  final EpisodicMemoryStore memoryStore;
  final ValueChanged<String>? onRecallPrompt;
  final VoidCallback? onArchiveCurrent;
  final bool canArchiveCurrent;
  final VoidCallback? onClear;
  final Future<void> Function(String archiveId)? onDeleteEntry;
  final String? storagePath;

  const TealKitMemoryArchiveDialog({
    super.key,
    required this.memoryStore,
    this.onRecallPrompt,
    this.onArchiveCurrent,
    this.canArchiveCurrent = false,
    this.onClear,
    this.onDeleteEntry,
    this.storagePath,
  });

  static Future<void> show(
    BuildContext context, {
    required EpisodicMemoryStore memoryStore,
    ValueChanged<String>? onRecallPrompt,
    VoidCallback? onArchiveCurrent,
    bool canArchiveCurrent = false,
    VoidCallback? onClear,
    Future<void> Function(String archiveId)? onDeleteEntry,
    String? storagePath,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => TealKitMemoryArchiveDialog(
        memoryStore: memoryStore,
        onRecallPrompt: onRecallPrompt,
        onArchiveCurrent: onArchiveCurrent,
        canArchiveCurrent: canArchiveCurrent,
        onClear: onClear,
        onDeleteEntry: onDeleteEntry,
        storagePath: storagePath,
      ),
    );
  }

  @override
  State<TealKitMemoryArchiveDialog> createState() =>
      _TealKitMemoryArchiveDialogState();
}

class _TealKitMemoryArchiveDialogState
    extends State<TealKitMemoryArchiveDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  final Set<String> _expandedArchiveIds = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Clear All Episodic Memories?'),
          ],
        ),
        content: Text(
          'This will delete all ${widget.memoryStore.entries.length} archived memory file(s) from this project.',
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
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      widget.memoryStore.clear();
      widget.onClear?.call();
      _expandedArchiveIds.clear();
      setState(() {});
    }
  }

  Future<void> _deleteSingleEntry(EpisodicMemoryEntry entry) async {
    if (widget.onDeleteEntry != null) {
      await widget.onDeleteEntry!(entry.archiveId);
    } else {
      final remaining = widget.memoryStore.entries
          .where((e) => e.archiveId != entry.archiveId)
          .toList();
      widget.memoryStore.clear();
      for (final item in remaining) {
        widget.memoryStore.addEntry(item);
      }
    }
    _expandedArchiveIds.remove(entry.archiveId);
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openStorageFolder() async {
    final dirPath = widget.storagePath;
    if (dirPath == null || dirPath.trim().isEmpty) return;
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      try {
        dir.createSync(recursive: true);
      } catch (_) {}
    }
    if (dir.existsSync() && Platform.isWindows) {
      await Process.run('explorer.exe', [dir.path]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _searchQuery.trim().isEmpty
        ? widget.memoryStore.entries
        : widget.memoryStore.search(_searchQuery.trim());

    return Dialog(
      backgroundColor: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(80)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 850,
          maxHeight: 700,
          minWidth: 500,
          minHeight: 400,
        ),
        child: Column(
          children: [
            // ─── Header ───
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withAlpha(60),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                border: Border(
                  bottom: BorderSide(
                    color: theme.colorScheme.outlineVariant.withAlpha(50),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.purpleAccent.withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.psychology_outlined,
                      color: Colors.purpleAccent,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Episodic Memory Archive',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${widget.memoryStore.entries.length} archived turn block(s) saved during context compression',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (widget.storagePath != null &&
                            widget.storagePath!.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                Icons.folder_outlined,
                                size: 12,
                                color: theme.colorScheme.onSurfaceVariant
                                    .withAlpha(180),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  widget.storagePath!,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withAlpha(180),
                                  ),
                                ),
                              ),
                              InkWell(
                                borderRadius: BorderRadius.circular(4),
                                onTap: _openStorageFolder,
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  child: Text(
                                    'Open',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFFB923C),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.canArchiveCurrent &&
                      widget.onArchiveCurrent != null) ...[
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                      label: const Text(
                        'Archive Current Chat',
                        style: TextStyle(fontSize: 12),
                      ),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () {
                        widget.onArchiveCurrent!();
                        setState(() {});
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (widget.memoryStore.entries.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.delete_sweep_outlined, size: 19),
                      tooltip: 'Clear All Memories',
                      onPressed: _confirmClearAll,
                    ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // ─── Search Bar ───
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText:
                      'Search memories by keyword, tool output, or topic...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              ),
            ),

            // ─── Content List ───
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.history_edu_outlined,
                            size: 48,
                            color: theme.colorScheme.outlineVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _searchQuery.isNotEmpty
                                ? 'No memories matching "$_searchQuery"'
                                : 'No episodic memories archived yet.',
                            style: TextStyle(
                              fontSize: 14,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Memories are automatically stashed when context window compresses.',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant
                                  .withAlpha(160),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      itemCount: entries.length,
                      separatorBuilder: (_, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (ctx, idx) {
                        final entry = entries[idx];
                        final isExpanded = _expandedArchiveIds.contains(
                          entry.archiveId,
                        );

                        return Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant.withAlpha(
                                70,
                              ),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Archive Title / Meta Row
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    if (isExpanded) {
                                      _expandedArchiveIds.remove(
                                        entry.archiveId,
                                      );
                                    } else {
                                      _expandedArchiveIds.add(entry.archiveId);
                                    }
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.purple.withAlpha(40),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          entry.archiveId,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.purpleAccent,
                                            fontFamily: 'monospace',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme
                                              .colorScheme
                                              .outlineVariant
                                              .withAlpha(40),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          'Turns ${entry.startTurnIndex}–${entry.endTurnIndex}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '(${entry.rawMessages.length} msgs)',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: theme.colorScheme.outline,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${entry.timestamp.hour.toString().padLeft(2, '0')}:${entry.timestamp.minute.toString().padLeft(2, '0')}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: theme.colorScheme.outline,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      IconButton(
                                        icon: Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                          color: Colors.redAccent.withAlpha(
                                            210,
                                          ),
                                        ),
                                        tooltip:
                                            'Delete memory file (${entry.archiveId}.json)',
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 26,
                                          minHeight: 26,
                                        ),
                                        onPressed: () =>
                                            _deleteSingleEntry(entry),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        isExpanded
                                            ? Icons.expand_less
                                            : Icons.expand_more,
                                        size: 18,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // Summary Container
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                child: Text(
                                  entry.summary.isNotEmpty
                                      ? entry.summary
                                      : 'No summary generated.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.4,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),

                              // Expanded Verbatim Messages
                              if (isExpanded) ...[
                                const Divider(height: 1),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  color: theme
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withAlpha(40),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Text(
                                            'Verbatim Turn Details',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const Spacer(),
                                          TextButton.icon(
                                            icon: const Icon(
                                              Icons.copy,
                                              size: 13,
                                            ),
                                            label: const Text(
                                              'Copy All',
                                              style: TextStyle(fontSize: 11),
                                            ),
                                            style: TextButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding: EdgeInsets.zero,
                                            ),
                                            onPressed: () {
                                              final full = StringBuffer();
                                              full.writeln(
                                                'Archive: ${entry.archiveId}',
                                              );
                                              full.writeln(
                                                'Summary: ${entry.summary}\n',
                                              );
                                              for (final m
                                                  in entry.rawMessages) {
                                                full.writeln(
                                                  '[${m.role.name.toUpperCase()}]: ${m.content}',
                                                );
                                                if (m.toolName != null) {
                                                  full.writeln(
                                                    '[Tool: ${m.toolName}]',
                                                  );
                                                }
                                              }
                                              Clipboard.setData(
                                                ClipboardData(
                                                  text: full.toString(),
                                                ),
                                              );
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Copied archive to clipboard',
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          if (widget.onRecallPrompt !=
                                              null) ...[
                                            const SizedBox(width: 8),
                                            FilledButton.tonalIcon(
                                              icon: const Icon(
                                                Icons.reply,
                                                size: 13,
                                              ),
                                              label: const Text(
                                                'Recall into Prompt',
                                                style: TextStyle(fontSize: 11),
                                              ),
                                              style: FilledButton.styleFrom(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                              ),
                                              onPressed: () {
                                                widget.onRecallPrompt!(
                                                  'Please recall archive ${entry.archiveId}: ${entry.summary}',
                                                );
                                                Navigator.pop(context);
                                              },
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      for (final m in entry.rawMessages) ...[
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 3,
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '[${m.role.name}]: ',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  fontFamily: 'monospace',
                                                  color: m.role == ChatRole.user
                                                      ? const Color(0xFFFB923C)
                                                      : m.role ==
                                                            ChatRole.assistant
                                                      ? Colors.cyanAccent
                                                      : Colors.purpleAccent,
                                                ),
                                              ),
                                              Expanded(
                                                child: Text(
                                                  m.content.length > 250
                                                      ? '${m.content.substring(0, 250)}...'
                                                      : m.content,
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    fontFamily: 'monospace',
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
