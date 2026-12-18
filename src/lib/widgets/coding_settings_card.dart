import 'dart:async';
import 'dart:io';

import 'package:dart_mcp_core/dart_mcp_core.dart'
    show PermissionMode, TerminalExecTool;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_ui_mcp_core/flutter_ui_mcp_core.dart';

import '../providers/server_mode_provider.dart';
import '../services/app_preferences_service.dart';
import '../services/coding_settings_service.dart';
import '../config/app_theme.dart';

/// Responsive settings card for Coding Mode execution limits, discovery,
/// agent capabilities, and Human-in-the-Loop tool auto-approval.
///
/// Shown on Desktop (Windows/macOS/Linux) and on Mobile when connected in
/// Server Mode. Uses a 2-column grid on wide screens and vertical stacking
/// on mobile to avoid horizontal overflow.
class CodingSettingsCard extends ConsumerStatefulWidget {
  /// Optional live [PlaygroundController] (when opened inside Assistant
  /// Settings) so changes apply immediately to the active session.
  final PlaygroundController? controller;

  /// Whether to render the card collapsed in a compact expander by default
  /// (useful inside Global Settings so the page stays tidy).
  final bool initiallyExpanded;

  const CodingSettingsCard({
    super.key,
    this.controller,
    this.initiallyExpanded = true,
  });

  /// Returns true when Human-in-the-Loop Coding Tool Auto-Approval toggles
  /// should be shown: always on Desktop, or on Mobile when Server Mode is active.
  static bool showCodingToolPermissions({required bool isRemoteServerMode}) {
    final isDesktop =
        !kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    return isDesktop || isRemoteServerMode;
  }

  @override
  ConsumerState<CodingSettingsCard> createState() => _CodingSettingsCardState();
}

class _CodingSettingsCardState extends ConsumerState<CodingSettingsCard> {
  final _settings = CodingSettingsService.instance;

  late final TextEditingController _maxToolIterCtrl;
  late final TextEditingController _maxSessionTurnsCtrl;
  late final TextEditingController _turnLimitCtrl;
  late final TextEditingController _maxSessionSizeCtrl;
  late final TextEditingController _maxSessionFilesCtrl;
  late final TextEditingController _maxReloadMessagesCtrl;
  late final TextEditingController _compressionThresholdCtrl;
  late final TextEditingController _terminalShellCtrl;
  late final TextEditingController _tempDirCtrl;
  late final TextEditingController _newAllowedFolderCtrl;
  bool _newAllowedFolderWrite = false;
  late final TextEditingController _newRuleCtrl;
  String _newRuleBucket = 'allow';
  late final TextEditingController _newHookMatcherCtrl;
  late final TextEditingController _newHookCommandCtrl;
  String _newHookEvent = 'postToolUse';

  bool _expanded = true;
  bool _saving = false;
  bool _justSaved = false;
  bool _requestedServerSync = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _maxToolIterCtrl = TextEditingController(
      text: _settings.maxToolIterations.toString(),
    );
    _maxSessionTurnsCtrl = TextEditingController(
      text: _settings.maxSessionTurns.toString(),
    );
    _turnLimitCtrl = TextEditingController(
      text: _settings.turnLimit.toString(),
    );
    _maxSessionSizeCtrl = TextEditingController(
      text: _settings.maxSessionSizeMb.toString(),
    );
    _maxSessionFilesCtrl = TextEditingController(
      text: _settings.maxSessionFiles.toString(),
    );
    _maxReloadMessagesCtrl = TextEditingController(
      text: _settings.maxReloadMessages.toString(),
    );
    _compressionThresholdCtrl = TextEditingController(
      text: _settings.compressionThreshold.toString(),
    );
    _terminalShellCtrl = TextEditingController(
      text: _settings.terminalShell,
    );
    _tempDirCtrl = TextEditingController(
      text: _settings.tempDir,
    );
    _newAllowedFolderCtrl = TextEditingController();
    _newRuleCtrl = TextEditingController();
    _newHookMatcherCtrl = TextEditingController();
    _newHookCommandCtrl = TextEditingController();
    _settings.addListener(_syncControllersFromService);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeSyncFromServer();
    });
  }

  @override
  void dispose() {
    _settings.removeListener(_syncControllersFromService);
    _maxToolIterCtrl.dispose();
    _maxSessionTurnsCtrl.dispose();
    _turnLimitCtrl.dispose();
    _maxSessionSizeCtrl.dispose();
    _maxSessionFilesCtrl.dispose();
    _maxReloadMessagesCtrl.dispose();
    _compressionThresholdCtrl.dispose();
    _terminalShellCtrl.dispose();
    _tempDirCtrl.dispose();
    _newAllowedFolderCtrl.dispose();
    _newRuleCtrl.dispose();
    _newHookMatcherCtrl.dispose();
    _newHookCommandCtrl.dispose();
    super.dispose();
  }

  void _syncControllersFromService() {
    if (!mounted) return;
    _setTextIfDifferent(
      _maxToolIterCtrl,
      _settings.maxToolIterations.toString(),
    );
    _setTextIfDifferent(
      _maxSessionTurnsCtrl,
      _settings.maxSessionTurns.toString(),
    );
    _setTextIfDifferent(_turnLimitCtrl, _settings.turnLimit.toString());
    _setTextIfDifferent(
      _maxSessionSizeCtrl,
      _settings.maxSessionSizeMb.toString(),
    );
    _setTextIfDifferent(
      _maxSessionFilesCtrl,
      _settings.maxSessionFiles.toString(),
    );
    _setTextIfDifferent(
      _maxReloadMessagesCtrl,
      _settings.maxReloadMessages.toString(),
    );
    _setTextIfDifferent(
      _compressionThresholdCtrl,
      _settings.compressionThreshold.toString(),
    );
    _setTextIfDifferent(_terminalShellCtrl, _settings.terminalShell);
    _setTextIfDifferent(_tempDirCtrl, _settings.tempDir);
    setState(() {});
  }

  void _setTextIfDifferent(TextEditingController ctrl, String value) {
    if (ctrl.text != value) {
      ctrl.text = value;
    }
  }

  Future<void> _maybeSyncFromServer() async {
    if (_requestedServerSync || !mounted) return;
    final isRemote = ref.read(serverModeProvider).value?.isRemote ?? false;
    final client = ref.read(serverApiClientProvider);
    if (!isRemote || client == null) return;
    _requestedServerSync = true;
    await _settings.syncFromServer(client);
    if (widget.controller != null) {
      _settings.applyToController(widget.controller!);
    }
  }

  Future<void> _saveNumericFields() async {
    final maxToolIter =
        int.tryParse(_maxToolIterCtrl.text.trim()) ??
        _settings.maxToolIterations;
    final maxSessionTurns =
        int.tryParse(_maxSessionTurnsCtrl.text.trim()) ??
        _settings.maxSessionTurns;
    final turnLimit =
        int.tryParse(_turnLimitCtrl.text.trim()) ?? _settings.turnLimit;
    final maxSessionSize =
        int.tryParse(_maxSessionSizeCtrl.text.trim()) ??
        _settings.maxSessionSizeMb;
    final maxSessionFiles =
        int.tryParse(_maxSessionFilesCtrl.text.trim()) ??
        _settings.maxSessionFiles;
    final maxReloadMessages =
        int.tryParse(_maxReloadMessagesCtrl.text.trim()) ??
        _settings.maxReloadMessages;
    final compressionThreshold =
        int.tryParse(_compressionThresholdCtrl.text.trim()) ??
        _settings.compressionThreshold;
    final terminalShell = _terminalShellCtrl.text.trim();
    final tempDir = _tempDirCtrl.text.trim();

    await _applyUpdate(
      maxToolIterations: maxToolIter,
      maxSessionTurns: maxSessionTurns,
      turnLimit: turnLimit,
      maxSessionSizeMb: maxSessionSize,
      maxSessionFiles: maxSessionFiles,
      maxReloadMessages: maxReloadMessages,
      compressionThreshold: compressionThreshold,
      terminalShell: terminalShell,
      tempDir: tempDir,
      showFeedback: true,
    );
  }

  Future<void> _browseTempDir() async {
    try {
      final pickedUri = await FilePicker.pickDirectory();
      final picked = pickedUri == null
          ? null
          : (pickedUri.scheme == 'file'
                ? pickedUri.toFilePath()
                : pickedUri.toString());
      if (picked != null && picked.trim().isNotEmpty) {
        _tempDirCtrl.text = picked.trim();
        await _applyUpdate(tempDir: picked.trim(), showFeedback: true);
      }
    } catch (_) {}
  }

  Future<void> _browseAndAddAllowedFolder() async {
    try {
      final pickedUri = await FilePicker.pickDirectory();
      final picked = pickedUri == null
          ? null
          : (pickedUri.scheme == 'file'
                ? pickedUri.toFilePath()
                : pickedUri.toString());
      if (picked != null && picked.trim().isNotEmpty) {
        await _addAllowedFolder(picked.trim(), _newAllowedFolderWrite);
      }
    } catch (_) {}
  }

  Future<void> _addAllowedFolder(String rawPath, bool allowWrite) async {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) return;
    final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\\/]+$'), '');
    final updated = List<AllowedFolderEntry>.from(_settings.allowedFolders);
    final idx = updated.indexWhere(
      (f) => f.path.toLowerCase().replaceAll(RegExp(r'[\\/]+$'), '') == norm,
    );
    if (idx >= 0) {
      updated[idx] = updated[idx].copyWith(allowWrite: allowWrite);
    } else {
      updated.add(AllowedFolderEntry(path: trimmed, allowWrite: allowWrite));
    }
    _newAllowedFolderCtrl.clear();
    if (mounted) setState(() => _newAllowedFolderWrite = false);
    await _applyUpdate(allowedFolders: updated, showFeedback: true);
  }

  Future<void> _toggleAllowedFolderWrite(int idx, bool allowWrite) async {
    final updated = List<AllowedFolderEntry>.from(_settings.allowedFolders);
    if (idx < 0 || idx >= updated.length) return;
    updated[idx] = updated[idx].copyWith(allowWrite: allowWrite);
    await _applyUpdate(allowedFolders: updated);
  }

  Future<void> _removeAllowedFolder(int idx) async {
    final updated = List<AllowedFolderEntry>.from(_settings.allowedFolders);
    if (idx < 0 || idx >= updated.length) return;
    updated.removeAt(idx);
    await _applyUpdate(allowedFolders: updated);
  }

  Future<void> _addPermissionRule() async {
    final pattern = _newRuleCtrl.text.trim();
    if (pattern.isEmpty) return;
    final cur = _settings.permissionRules;
    final allow = List<String>.from(cur.allow);
    final ask = List<String>.from(cur.ask);
    final deny = List<String>.from(cur.deny);
    final target = switch (_newRuleBucket) {
      'deny' => deny,
      'ask' => ask,
      _ => allow,
    };
    if (!target.contains(pattern)) target.add(pattern);
    _newRuleCtrl.clear();
    await _applyUpdate(
      permissionRules: CodingPermissionRules(allow: allow, ask: ask, deny: deny),
      showFeedback: true,
    );
  }

  Future<void> _removePermissionRule(String bucket, int idx) async {
    final cur = _settings.permissionRules;
    final allow = List<String>.from(cur.allow);
    final ask = List<String>.from(cur.ask);
    final deny = List<String>.from(cur.deny);
    final target = switch (bucket) {
      'deny' => deny,
      'ask' => ask,
      _ => allow,
    };
    if (idx < 0 || idx >= target.length) return;
    target.removeAt(idx);
    await _applyUpdate(
      permissionRules: CodingPermissionRules(allow: allow, ask: ask, deny: deny),
    );
  }

  Future<void> _addLifecycleHook() async {
    final cmd = _newHookCommandCtrl.text.trim();
    if (cmd.isEmpty) return;
    final matcher = _newHookMatcherCtrl.text.trim().isEmpty
        ? '*'
        : _newHookMatcherCtrl.text.trim();
    final cur = _settings.hooks;
    final pre = List<CodingHookEntry>.from(cur.preToolUse);
    final post = List<CodingHookEntry>.from(cur.postToolUse);
    final entry = CodingHookEntry(matcher: matcher, command: cmd);
    if (_newHookEvent == 'preToolUse') {
      pre.add(entry);
    } else {
      post.add(entry);
    }
    _newHookCommandCtrl.clear();
    await _applyUpdate(
      hooks: CodingLifecycleHooks(preToolUse: pre, postToolUse: post),
      showFeedback: true,
    );
  }

  Future<void> _removeLifecycleHook(String evKey, int idx) async {
    final cur = _settings.hooks;
    final pre = List<CodingHookEntry>.from(cur.preToolUse);
    final post = List<CodingHookEntry>.from(cur.postToolUse);
    final list = evKey == 'preToolUse' ? pre : post;
    if (idx < 0 || idx >= list.length) return;
    list.removeAt(idx);
    await _applyUpdate(
      hooks: CodingLifecycleHooks(preToolUse: pre, postToolUse: post),
    );
  }

  Future<void> _resetDefaults() async {
    await _applyUpdate(
      maxToolIterations: 50,
      maxSessionTurns: 500,
      turnLimit: 0,
      maxSessionSizeMb: 10,
      maxSessionFiles: 10,
      maxReloadMessages: 100,
      compressionThreshold: 16000,
      terminalShell: CodingSettingsService.defaultShell,
      tempDir: CodingSettingsService.defaultTempDirForPlatform(),
      outsideWorkspaceAccess: 'ask',
      progressiveMcpDiscovery: false,
      enableEpisodicMemory: true,
      enableSubAgents: true,
      permissionMode: PermissionMode.ask,
      autoApproveRead: true,
      autoApproveWrite: false,
      autoApproveDelete: false,
      autoApproveExecute: false,
      autoApproveNetwork: true,
      showFeedback: true,
    );
  }

  Future<void> _applyUpdate({
    int? maxToolIterations,
    int? maxSessionTurns,
    int? turnLimit,
    int? maxSessionSizeMb,
    int? maxSessionFiles,
    int? maxReloadMessages,
    int? compressionThreshold,
    String? terminalShell,
    String? tempDir,
    List<AllowedFolderEntry>? allowedFolders,
    String? outsideWorkspaceAccess,
    CodingPermissionRules? permissionRules,
    CodingLifecycleHooks? hooks,
    bool? progressiveMcpDiscovery,
    bool? enableEpisodicMemory,
    bool? enableSubAgents,
    PermissionMode? permissionMode,
    bool? autoApproveRead,
    bool? autoApproveWrite,
    bool? autoApproveDelete,
    bool? autoApproveExecute,
    bool? autoApproveNetwork,
    bool showFeedback = false,
  }) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _justSaved = false;
    });

    final isRemote = ref.read(serverModeProvider).value?.isRemote ?? false;
    final client = isRemote ? ref.read(serverApiClientProvider) : null;

    await _settings.update(
      maxToolIterations: maxToolIterations,
      maxSessionTurns: maxSessionTurns,
      turnLimit: turnLimit,
      maxSessionSizeMb: maxSessionSizeMb,
      maxSessionFiles: maxSessionFiles,
      maxReloadMessages: maxReloadMessages,
      compressionThreshold: compressionThreshold,
      terminalShell: terminalShell,
      tempDir: tempDir,
      allowedFolders: allowedFolders,
      outsideWorkspaceAccess: outsideWorkspaceAccess,
      permissionRules: permissionRules,
      hooks: hooks,
      progressiveMcpDiscovery: progressiveMcpDiscovery,
      enableEpisodicMemory: enableEpisodicMemory,
      enableSubAgents: enableSubAgents,
      permissionMode: permissionMode,
      autoApproveRead: autoApproveRead,
      autoApproveWrite: autoApproveWrite,
      autoApproveDelete: autoApproveDelete,
      autoApproveExecute: autoApproveExecute,
      autoApproveNetwork: autoApproveNetwork,
      serverClient: client,
    );

    if (widget.controller != null) {
      _settings.applyToController(widget.controller!);
    }

    if (!mounted) return;
    setState(() {
      _saving = false;
      _justSaved = showFeedback;
    });
    if (showFeedback) {
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _justSaved = false);
      });
    }
  }

  Widget _buildNumberField({
    required TextEditingController controller,
    required String label,
    required String helper,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onSubmitted: (_) => _saveNumericFields(),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 2,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDe = AppPreferencesService.instance.locale == 'de';
    final serverState = ref.watch(serverModeProvider).value;
    final isRemote = serverState?.isRemote ?? false;
    final showToolApprovals = CodingSettingsCard.showCodingToolPermissions(
      isRemoteServerMode: isRemote,
    );

    const accentOrange = Color(0xFFF95721);

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withAlpha(35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(55)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 520;

          final maxToolIterField = _buildNumberField(
            controller: _maxToolIterCtrl,
            label: isDe ? 'Max. Tool-Iterationen' : 'Max Tool Iterations',
            helper: isDe
                ? 'Pro Zug (0 = unbegrenzt)'
                : 'Per turn (0 = unlimited)',
          );
          final maxTurnsField = _buildNumberField(
            controller: _maxSessionTurnsCtrl,
            label: isDe ? 'Max. Sitzungs-Züge' : 'Max Session Turns',
            helper: isDe
                ? 'Vor automatischer Rotation'
                : 'Before auto-rotation',
          );
          final turnLimitField = _buildNumberField(
            controller: _turnLimitCtrl,
            label: isDe ? 'Zug-Limit pro Sitzung' : 'Session Turn Limit',
            helper: isDe ? '0 = unbegrenzt' : '0 = unlimited',
          );
          final maxSizeField = _buildNumberField(
            controller: _maxSessionSizeCtrl,
            label: isDe ? 'Max. Sitzungsgröße (MB)' : 'Max Session Size (MB)',
            helper: isDe
                ? 'Auto-Save Rotationsgröße'
                : 'Auto-save rotation limit',
          );
          final maxFilesField = _buildNumberField(
            controller: _maxSessionFilesCtrl,
            label: isDe ? 'Max. Sitzungsdateien' : 'Max Session Files',
            helper: isDe
                ? '1–100 (älteste werden gelöscht)'
                : '1–100 (oldest deleted when exceeded)',
          );
          final maxReloadField = _buildNumberField(
            controller: _maxReloadMessagesCtrl,
            label: isDe ? 'Max. Reload-Nachrichten' : 'Max Reload Messages',
            helper: isDe
                ? '10–500 (letzte Nachrichten beim Laden)'
                : '10–500 (recent tail kept on reload)',
          );
          final compressionField = _buildNumberField(
            controller: _compressionThresholdCtrl,
            label: isDe
                ? 'Komprimierungsschwelle (Tokens)'
                : 'Compression Threshold (tokens)',
            helper: isDe
                ? 'Ab wie vielen Tokens Kontext komprimiert wird (4.000–200.000)'
                : 'Token count before compressing context (4,000–200,000)',
          );
          final shellPresets = TerminalExecTool.shellPresetsForPlatform(
            operatingSystem: kIsWeb ? 'linux' : Platform.operatingSystem,
          );
          final gitBashDetected =
              CodingSettingsService.detectGitBashOnWindows() != null;
          final terminalShellField = TextField(
            controller: _terminalShellCtrl,
            onSubmitted: (_) => _saveNumericFields(),
            decoration: InputDecoration(
              labelText: isDe
                  ? 'Standard-Terminal-Shell (terminal_exec)'
                  : 'Default Terminal Shell (terminal_exec)',
              hintText: CodingSettingsService.defaultShell,
              helperText: gitBashDetected
                  ? (isDe
                        ? '✓ Git Bash erkannt (Standard). Presets: ${shellPresets.join(', ')}'
                        : '✓ Git Bash detected (default). Presets: ${shellPresets.join(', ')}')
                  : (isDe
                        ? 'Presets: ${shellPresets.join(', ')} oder benutzerdefinierter Pfad'
                        : 'Presets: ${shellPresets.join(', ')} or custom executable path'),
              helperMaxLines: 2,
              isDense: true,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.terminal_rounded, size: 18),
            ),
          );

          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Card Header ──────────────────────────────────────
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        color: accentOrange,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isDe
                              ? 'Ausführungs- & Sitzungslimits'
                              : 'Execution & Session Limits',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isRemote && !isNarrow) ...[
                        const SizedBox(width: 6),
                        _buildServerSyncBadge(isDe),
                      ],
                      const SizedBox(width: 4),
                      Icon(
                        _expanded ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),

                if (isRemote && isNarrow) ...[
                  const SizedBox(height: 6),
                  _buildServerSyncBadge(isDe),
                ],

                const SizedBox(height: 6),
                Text(
                  isDe
                      ? 'Steuert maximale Tool-Aufrufe, Sitzungslimits, Tool-Erkennung und Agenten-Funktionen für Assistent- & Coding-Modus (Lokal & Server).'
                      : 'Controls max tool calls, session turn limits, tool discovery, and agent capabilities across Assistant & Coding modes (Local & Server).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),

                if (_expanded) ...[
                  const SizedBox(height: 14),

                  // ── 1. Execution & Session Limits ──────────────────
                  Text(
                    isDe
                        ? 'Ausführungs- & Sitzungslimits'
                        : 'Execution & Session Limits',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppTheme.primaryBlue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),

                  if (isNarrow) ...[
                    maxToolIterField,
                    const SizedBox(height: 12),
                    maxTurnsField,
                    const SizedBox(height: 12),
                    turnLimitField,
                    const SizedBox(height: 12),
                    maxSizeField,
                    const SizedBox(height: 12),
                    maxFilesField,
                    const SizedBox(height: 12),
                    maxReloadField,
                    const SizedBox(height: 12),
                    compressionField,
                    if (showToolApprovals) ...[
                      const SizedBox(height: 12),
                      terminalShellField,
                    ],
                  ] else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: maxToolIterField),
                        const SizedBox(width: 12),
                        Expanded(child: maxTurnsField),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: turnLimitField),
                        const SizedBox(width: 12),
                        Expanded(child: maxSizeField),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: maxFilesField),
                        const SizedBox(width: 12),
                        Expanded(child: maxReloadField),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (showToolApprovals)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: compressionField),
                          const SizedBox(width: 12),
                          Expanded(child: terminalShellField),
                        ],
                      )
                    else
                      compressionField,
                  ],

                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _saving ? null : _saveNumericFields,
                        icon: _saving
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.save_outlined, size: 16),
                        label: Text(
                          isDe ? 'Limits speichern' : 'Save Limits',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _resetDefaults,
                        icon: const Icon(Icons.restart_alt, size: 16),
                        label: Text(isDe ? 'Standard' : 'Reset Defaults'),
                      ),
                      if (_justSaved)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.check_circle,
                              size: 16,
                              color: AppTheme.success,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isDe ? 'Gespeichert' : 'Saved',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),

                  const Divider(height: 24),

                  // ── 2. Discovery & Agent Capabilities ──────────────
                  Text(
                    isDe
                        ? 'Erkennung & Agenten-Funktionen'
                        : 'Discovery & Agent Capabilities',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppTheme.primaryBlue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      isDe
                          ? 'Progressive Tool-Erkennung'
                          : 'Progressive Tool Discovery',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      isDe
                          ? 'MCP-Tool-Schemas erst bei Bedarf laden (spart Kontext-Tokens)'
                          : 'Load MCP tool schemas on demand instead of sending all upfront',
                      style: const TextStyle(fontSize: 11),
                    ),
                    value: _settings.progressiveMcpDiscovery,
                    onChanged: (v) =>
                        _applyUpdate(progressiveMcpDiscovery: v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      isDe ? 'Episodisches Gedächtnis' : 'Episodic Memory',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      isDe
                          ? 'Archiviert lange Kontexte und ruft sie bei Bedarf ab'
                          : 'Archive and retrieve long-term session context automatically',
                      style: const TextStyle(fontSize: 11),
                    ),
                    value: _settings.enableEpisodicMemory,
                    onChanged: (v) => _applyUpdate(enableEpisodicMemory: v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      isDe
                          ? 'Spezialisierte Sub-Agenten'
                          : 'Specialized Sub-Agents',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      isDe
                          ? 'Erlaubt dem Coding-Agenten Teilaufgaben zu delegieren'
                          : 'Allow the coding agent to delegate subtasks via delegate_task',
                      style: const TextStyle(fontSize: 11),
                    ),
                    value: _settings.enableSubAgents,
                    onChanged: (v) => _applyUpdate(enableSubAgents: v),
                  ),
                  if (!kIsWeb)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        isDe
                            ? 'Assistent aktiv halten (Wakelock / Hintergrund)'
                            : 'Keep Assistant Awake (Wakelock / Foreground)',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        isDe
                            ? 'Nur im Assistenten aktiv: verhindert Standby & hält laufende Agenten stabil (Android zusätzlich als Foreground-Dienst)'
                            : 'Assistant only: prevents device sleep while an agent is running (plus Android Foreground Service when switching apps)',
                        style: const TextStyle(fontSize: 11),
                      ),
                      value: AppPreferencesService
                          .instance
                          .keepAssistantAliveInBackground,
                      onChanged: (v) async {
                        await AppPreferencesService.instance
                            .setKeepAssistantAliveInBackground(v);
                        if (mounted) setState(() {});
                      },
                    ),

                  if (showToolApprovals) ...[
                    const Divider(height: 24),

                    // ── 2b. Workspace Folders & Scratch Directory ───────
                    Text(
                      isDe
                          ? 'Workspace-Ordner & Temporäres Verzeichnis'
                          : 'Workspace Folders & Scratch Directory',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppTheme.primaryBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tempDirCtrl,
                            onSubmitted: (_) => _saveNumericFields(),
                            decoration: InputDecoration(
                              labelText: isDe
                                  ? 'Temporäres / Scratch-Verzeichnis (außerhalb Git)'
                                  : 'Temporary / Scratch Directory (Outside Git)',
                              hintText: CodingSettingsService
                                  .defaultTempDirForPlatform(),
                              helperText: isDe
                                  ? 'Temporäre Skripte & Logs bleiben außerhalb von Git (automatisch Lesen & Schreiben erlaubt).'
                                  : 'Scratch scripts & logs stay outside Git commits (automatically whitelisted Read & Write).',
                              helperMaxLines: 2,
                              isDense: true,
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(
                                Icons.folder_special_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                        if (!kIsWeb && !isRemote) ...[
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: OutlinedButton.icon(
                              onPressed: _browseTempDir,
                              icon: const Icon(Icons.folder_open, size: 16),
                              label: Text(isDe ? 'Wählen' : 'Browse'),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isDe
                          ? 'Zusätzliche erlaubte Ordner (allowed_folders)'
                          : 'Allowed Workspace Folders & Discovery Scoping',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isDe
                          ? 'Aktiver Projekt-Workspace und Scratch-Ordner sind immer mit Lesen & Schreiben freigegeben.'
                          : 'Active project workspace and scratch directory are always whitelisted with Read & Write permissions.',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _newAllowedFolderCtrl,
                            onSubmitted: (v) =>
                                _addAllowedFolder(v, _newAllowedFolderWrite),
                            decoration: InputDecoration(
                              hintText: isDe
                                  ? r'z.B. C:\projects\shared-lib'
                                  : r'e.g. C:\projects\shared-lib',
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        if (!kIsWeb && !isRemote) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: isDe ? 'Ordner wählen' : 'Browse folder',
                            onPressed: _browseAndAddAllowedFolder,
                            icon: const Icon(Icons.folder_open, size: 18),
                          ),
                        ],
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: _newAllowedFolderWrite,
                              onChanged: (v) => setState(
                                () => _newAllowedFolderWrite = v ?? false,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            Text(
                              isDe ? 'Schreiben' : 'Write',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        FilledButton.tonal(
                          onPressed: () => _addAllowedFolder(
                            _newAllowedFolderCtrl.text,
                            _newAllowedFolderWrite,
                          ),
                          child: Text(isDe ? '+ Hinzufügen' : '+ Add'),
                        ),
                      ],
                    ),
                    if (_settings.allowedFolders.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...List.generate(_settings.allowedFolders.length, (idx) {
                        final f = _settings.allowedFolders[idx];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant
                                  .withAlpha(80),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.folder_outlined, size: 16),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  f.path,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontFamily: 'monospace',
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Checkbox(
                                value: f.allowWrite,
                                onChanged: (v) => _toggleAllowedFolderWrite(
                                  idx,
                                  v ?? false,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              Text(
                                isDe ? 'Schreiben' : 'Write',
                                style: const TextStyle(fontSize: 11),
                              ),
                              IconButton(
                                tooltip: isDe ? 'Entfernen' : 'Remove',
                                icon: const Icon(Icons.close, size: 16),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _removeAllowedFolder(idx),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _settings.outsideWorkspaceAccess,
                      decoration: InputDecoration(
                        labelText: isDe
                            ? 'Zugriff außerhalb des Workspace-Ordners'
                            : 'Access Outside Workspace Directory',
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'ask',
                          child: Text(
                            isDe
                                ? 'Vor Zugriff nachfragen (Standard)'
                                : 'Ask before access (Default)',
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'deny',
                          child: Text(
                            isDe
                                ? 'Außerhalb erlaubter Ordner immer verweigern'
                                : 'Always deny outside allowed folders',
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'allow',
                          child: Text(
                            isDe
                                ? 'Zugriff außerhalb des Workspaces erlauben'
                                : 'Allow access outside workspace',
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          _applyUpdate(outsideWorkspaceAccess: v);
                        }
                      },
                    ),

                    const Divider(height: 24),

                    // ── 3. Tool Auto-Approval Checks ─────────────────
                    Text(
                      isDe
                          ? 'Tool-Berechtigungen (Human-in-the-Loop)'
                          : 'Tool Auto-Approval Checks (Human-in-the-Loop)',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: accentOrange,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: PermissionMode.values.map((mode) {
                        final selected = _settings.permissionMode == mode;
                        final label = switch (mode) {
                          PermissionMode.ask => isDe ? 'Nachfragen' : 'Ask',
                          PermissionMode.acceptEdits =>
                            isDe ? 'Edits akzeptieren' : 'Accept Edits',
                          PermissionMode.fullAuto =>
                            isDe ? 'Vollautomatisch' : 'Full Auto',
                          PermissionMode.custom =>
                            isDe ? 'Benutzerdefiniert' : 'Custom',
                        };
                        return ChoiceChip(
                          label: Text(
                            label,
                            style: const TextStyle(fontSize: 12),
                          ),
                          selected: selected,
                          onSelected: (_) => _applyUpdate(permissionMode: mode),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      switch (_settings.permissionMode) {
                        PermissionMode.ask =>
                          isDe
                              ? 'Lese-Tools laufen automatisch; Schreiben, Löschen und Terminal-Befehle erfordern Bestätigung.'
                              : 'Read tools auto-run; file edits, deletes, and terminal commands ask for confirmation.',
                        PermissionMode.acceptEdits =>
                          isDe
                              ? 'Erstellen/Bearbeiten von Dateien im erlaubten Projektordner ohne Rückfrage; Löschen und Terminal-Befehle erfordern weiterhin Bestätigung.'
                              : 'Auto-approves creating & editing files inside the allowed project folder; deleting files and terminal commands still require confirmation.',
                        PermissionMode.fullAuto =>
                          isDe
                              ? 'Genehmigt Lesen, Schreiben, Terminal und Netzwerk automatisch; Löschen wird separat über den Schalter unten gesteuert.'
                              : 'Auto-approves read, write, terminal, and network tools; file deletion stays separately controlled below.',
                        PermissionMode.custom =>
                          isDe
                              ? 'Individuelle automatische Genehmigung pro Risiko-Kategorie unten.'
                              : 'Custom per-category auto-approval flags configured below.',
                      },
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        isDe
                            ? 'Lese-Tools automatisch genehmigen'
                            : 'Auto-Approve Read Tools',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'fs_read_file, fs_list_dir, fs_grep, fs_find',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: _settings.permissionMode == PermissionMode.custom
                          ? _settings.autoApproveRead
                          : true,
                      onChanged: (v) => _applyUpdate(autoApproveRead: v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        isDe
                            ? 'Schreib- / Datei-Edit-Tools automatisch genehmigen'
                            : 'Auto-Approve Write / File Edit Tools',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        _settings.permissionMode == PermissionMode.acceptEdits
                            ? (isDe
                                  ? 'fs_write_file, fs_replace_text, fs_patch_file (nur im Projektordner)'
                                  : 'fs_write_file, fs_replace_text, fs_patch_file (inside project folder)')
                            : 'fs_write_file, fs_replace_text, fs_patch_file, fs_create_dir',
                        style: const TextStyle(fontSize: 11),
                      ),
                      value: switch (_settings.permissionMode) {
                        PermissionMode.ask => false,
                        PermissionMode.acceptEdits ||
                        PermissionMode.fullAuto => true,
                        PermissionMode.custom => _settings.autoApproveWrite,
                      },
                      onChanged: (v) => _applyUpdate(autoApproveWrite: v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        isDe
                            ? 'Lösch-Tools automatisch genehmigen'
                            : 'Auto-Approve Delete Tools',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _settings.autoApproveDelete
                              ? theme.colorScheme.error
                              : null,
                        ),
                      ),
                      subtitle: const Text(
                        'fs_delete, fs_delete_file',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: switch (_settings.permissionMode) {
                        PermissionMode.ask ||
                        PermissionMode.acceptEdits => false,
                        PermissionMode.fullAuto ||
                        PermissionMode.custom => _settings.autoApproveDelete,
                      },
                      onChanged: (v) => _applyUpdate(autoApproveDelete: v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        isDe
                            ? 'Ausführungs-Tools automatisch genehmigen'
                            : 'Auto-Approve Terminal Execution',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'terminal_exec',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: switch (_settings.permissionMode) {
                        PermissionMode.ask ||
                        PermissionMode.acceptEdits => false,
                        PermissionMode.fullAuto => true,
                        PermissionMode.custom => _settings.autoApproveExecute,
                      },
                      onChanged: (v) => _applyUpdate(autoApproveExecute: v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        isDe
                            ? 'Netzwerk-Tools automatisch genehmigen'
                            : 'Auto-Approve Network / Web Tools',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'fetch_web, web_search',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: switch (_settings.permissionMode) {
                        PermissionMode.fullAuto => true,
                        _ => _settings.autoApproveNetwork,
                      },
                      onChanged: (v) => _applyUpdate(autoApproveNetwork: v),
                    ),

                    const Divider(height: 24),

                    // ── 4. Granular Permission Rules ──────────────────
                    Text(
                      isDe
                          ? 'Granulare Berechtigungsregeln (permission_rules)'
                          : 'Granular Permission Rules (Allow / Ask / Deny)',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppTheme.primaryBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isDe
                          ? 'Muster pro Befehl/Pfad (deny > ask > allow), z.B. terminal_exec(git status:*), terminal_exec(rm -rf:*), fs_write_file(*.g.dart).'
                          : 'Per-command & per-path rules (deny > ask > allow), e.g. terminal_exec(git status:*), terminal_exec(rm -rf:*), fs_write_file(*.g.dart).',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: DropdownButtonFormField<String>(
                            initialValue: _newRuleBucket,
                            isDense: true,
                            decoration: const InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'allow', child: Text('Allow', style: TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'ask', child: Text('Ask', style: TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'deny', child: Text('Deny', style: TextStyle(fontSize: 12))),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _newRuleBucket = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _newRuleCtrl,
                            onSubmitted: (_) => _addPermissionRule(),
                            decoration: const InputDecoration(
                              hintText: 'e.g. terminal_exec(dotnet test:*)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton.tonal(
                          onPressed: _addPermissionRule,
                          child: Text(isDe ? '+ Regel' : '+ Add'),
                        ),
                      ],
                    ),
                    if (!_settings.permissionRules.isEmpty) ...[
                      const SizedBox(height: 6),
                      for (final bucket in const [
                        ('allow', 'ALLOW', AppTheme.success),
                        ('ask', 'ASK', Color(0xFFF59E0B)),
                        ('deny', 'DENY', Color(0xFFEF4444)),
                      ])
                        ...List.generate(
                          switch (bucket.$1) {
                            'deny' => _settings.permissionRules.deny.length,
                            'ask' => _settings.permissionRules.ask.length,
                            _ => _settings.permissionRules.allow.length,
                          },
                          (idx) {
                            final ruleText = switch (bucket.$1) {
                              'deny' => _settings.permissionRules.deny[idx],
                              'ask' => _settings.permissionRules.ask[idx],
                              _ => _settings.permissionRules.allow[idx],
                            };
                            return Container(
                              margin: const EdgeInsets.only(bottom: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant
                                      .withAlpha(80),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: bucket.$3.withAlpha(35),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      bucket.$2,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: bucket.$3,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      ruleText,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontFamily: 'monospace',
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: isDe ? 'Entfernen' : 'Remove',
                                    icon: const Icon(Icons.close, size: 16),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () =>
                                        _removePermissionRule(bucket.$1, idx),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],

                    const Divider(height: 24),

                    // ── 5. Lifecycle Hooks (PreToolUse / PostToolUse) ──
                    Text(
                      isDe
                          ? 'Lifecycle-Hooks (PreToolUse / PostToolUse)'
                          : 'Lifecycle Hooks (PreToolUse / PostToolUse)',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppTheme.primaryBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isDe
                          ? 'Shell-Befehle vor/nach Tool-Aufrufen (TEALKIT_TOOL_NAME, TEALKIT_TOOL_PATH). Exit-Code 2 bei PreToolUse blockiert den Aufruf.'
                          : 'Shell commands before/after tools (TEALKIT_TOOL_NAME, TEALKIT_TOOL_PATH). Exit code 2 on PreToolUse blocks execution.',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: 124,
                          child: DropdownButtonFormField<String>(
                            initialValue: _newHookEvent,
                            isDense: true,
                            decoration: const InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'postToolUse', child: Text('PostToolUse', style: TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'preToolUse', child: Text('PreToolUse', style: TextStyle(fontSize: 12))),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _newHookEvent = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _newHookMatcherCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Matcher e.g. fs_write_file|fs_replace_text',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _newHookCommandCtrl,
                            onSubmitted: (_) => _addLifecycleHook(),
                            decoration: const InputDecoration(
                              hintText: 'Command e.g. dart format %TEALKIT_TOOL_PATH%',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton.tonal(
                          onPressed: _addLifecycleHook,
                          child: Text(isDe ? '+ Hook' : '+ Add Hook'),
                        ),
                      ],
                    ),
                    if (!_settings.hooks.isEmpty) ...[
                      const SizedBox(height: 6),
                      for (final ev in const [
                        ('preToolUse', 'PRE', Color(0xFFF59E0B)),
                        ('postToolUse', 'POST', AppTheme.success),
                      ])
                        ...List.generate(
                          ev.$1 == 'preToolUse'
                              ? _settings.hooks.preToolUse.length
                              : _settings.hooks.postToolUse.length,
                          (idx) {
                            final hk = ev.$1 == 'preToolUse'
                                ? _settings.hooks.preToolUse[idx]
                                : _settings.hooks.postToolUse[idx];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant
                                      .withAlpha(80),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ev.$3.withAlpha(35),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      ev.$2,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: ev.$3,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${hk.matcher} → ${hk.command}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontFamily: 'monospace',
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: isDe ? 'Entfernen' : 'Remove',
                                    icon: const Icon(Icons.close, size: 16),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () =>
                                        _removeLifecycleHook(ev.$1, idx),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildServerSyncBadge(bool isDe) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.success.withAlpha(28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.success.withAlpha(90)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_done_outlined, size: 13, color: AppTheme.success),
          const SizedBox(width: 4),
          Text(
            isDe ? 'Mit Server synchronisiert' : 'Synced with Server',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.success,
            ),
          ),
        ],
      ),
    );
  }
}
