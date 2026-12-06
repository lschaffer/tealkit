import 'package:flutter_ui_mcp_core/flutter_ui_mcp_core.dart';

import '../../services/git_service.dart';
import 'git_diff_panel.dart';

/// Vertical drag handle between the chat pane and the right-side panel.
class VerticalResizeSplitter extends StatefulWidget {
  final ValueChanged<double> onDragDelta;
  final VoidCallback? onDragEnd;

  const VerticalResizeSplitter({
    super.key,
    required this.onDragDelta,
    this.onDragEnd,
  });

  @override
  State<VerticalResizeSplitter> createState() => _VerticalResizeSplitterState();
}

class _VerticalResizeSplitterState extends State<VerticalResizeSplitter> {
  bool _hovering = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovering || _dragging;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (details) => widget.onDragDelta(details.delta.dx),
        onHorizontalDragEnd: (_) {
          setState(() => _dragging = false);
          widget.onDragEnd?.call();
        },
        onHorizontalDragCancel: () {
          setState(() => _dragging = false);
          widget.onDragEnd?.call();
        },
        child: Container(
          width: 6,
          color: Colors.transparent,
          alignment: Alignment.center,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: active ? 3 : 1,
            color: active
                ? const Color(0xFFFB923C)
                : Theme.of(context).colorScheme.outlineVariant.withAlpha(70),
          ),
        ),
      ),
    );
  }
}

/// Right-side panel for Coding Mode featuring a tabbed header:
/// - Left tab: **Git Diff** (live branch, changed files, inline/side-by-side diff)
/// - Right tab: **Agent Inspector** (tokens, cost, live execution logs)
class CodingRightSidePanel extends StatelessWidget {
  final double width;
  final PlaygroundController controller;
  final GitService gitService;
  final int activeTabIndex;
  final ValueChanged<int> onTabChanged;
  final VoidCallback onClose;
  final VoidCallback onShowDiffDialog;

  const CodingRightSidePanel({
    super.key,
    required this.width,
    required this.controller,
    required this.gitService,
    required this.activeTabIndex,
    required this.onTabChanged,
    required this.onClose,
    required this.onShowDiffDialog,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clampedIndex = activeTabIndex == 1 ? 1 : 0;

    return RepaintBoundary(
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            left: BorderSide(
              color: theme.colorScheme.outlineVariant.withAlpha(60),
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Tab Bar Header: [ Git Diff | Agent Inspector ] + Close button
            ListenableBuilder(
              listenable: Listenable.merge([gitService, controller]),
              builder: (context, _) {
                final changedCount = gitService.changedFileCount;
                return Container(
                  height: 44,
                  padding: const EdgeInsets.only(left: 6, right: 8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withAlpha(30),
                  ),
                  child: Row(
                    children: [
                      // Left Tab: Git Diff
                      Expanded(
                        child: _SidePanelTabButton(
                          isSelected: clampedIndex == 0,
                          icon: Icons.difference_outlined,
                          label: 'Git Diff',
                          badgeText: changedCount > 0 ? '$changedCount' : null,
                          onTap: () => onTabChanged(0),
                        ),
                      ),
                      // Right Tab: Agent Inspector
                      Expanded(
                        child: _SidePanelTabButton(
                          isSelected: clampedIndex == 1,
                          icon: Icons.bar_chart_rounded,
                          label: 'Agent Inspector',
                          statusDotColor:
                              controller.isGenerating ? Colors.green : Colors.grey,
                          onTap: () => onTabChanged(1),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: const Icon(Icons.close, size: 16),
                        tooltip: 'Hide Side Panel',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        onPressed: onClose,
                      ),
                    ],
                  ),
                );
              },
            ),
            const Divider(height: 1),

            // Tab Body
            Expanded(
              child: IndexedStack(
                index: clampedIndex,
                children: [
                  GitDiffPanel(
                    gitService: gitService,
                    onShowDiffDialog: onShowDiffDialog,
                  ),
                  AgentInspector(
                    controller: controller,
                    onClose: onClose,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidePanelTabButton extends StatelessWidget {
  final bool isSelected;
  final IconData icon;
  final String label;
  final String? badgeText;
  final Color? statusDotColor;
  final VoidCallback onTap;

  const _SidePanelTabButton({
    required this.isSelected,
    required this.icon,
    required this.label,
    this.badgeText,
    this.statusDotColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const activeColor = Color(0xFFFB923C);
    final fgColor = isSelected
        ? activeColor
        : theme.colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withAlpha(20)
              : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              width: 2.5,
              color: isSelected ? activeColor : Colors.transparent,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: fgColor),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: fgColor,
                ),
              ),
            ),
            if (badgeText != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: activeColor.withAlpha(isSelected ? 45 : 30),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badgeText!,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: activeColor,
                  ),
                ),
              ),
            ],
            if (statusDotColor != null) ...[
              const SizedBox(width: 6),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: statusDotColor,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
