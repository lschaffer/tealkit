import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:flutter_ui_mcp_core/flutter_ui_mcp_core.dart';

import '../config/app_theme.dart';
import '../config/build_flavor.dart';
import '../l10n/app_localizations.dart';
import '../database/duckdb_service.dart';
import '../mcp/internal_mcp_registry.dart';
import '../mcp/servers/document_mcp_server.dart';
import '../mcp/servers/ssh_mcp_server.dart';
import '../mcp/servers/website_search_mcp_server.dart';
import '../services/github_mcp_library_service.dart';
import '../services/external_tools_settings_service.dart';
import '../providers/llm_settings_provider.dart';
import '../services/data_sources_settings_service.dart';
import '../services/llm_settings_service.dart' as tk_llm;
import '../models/named_llm_profile.dart';
import '../models/subagent_definition.dart';
import '../services/subagent_database_service.dart';
import '../services/session_service.dart';
import '../services/tealkit_database_storage_delegate.dart';
import '../utils/storage_permission.dart';
import 'agent_llm_selector_widget.dart';
import 'coding_settings_card.dart';
import '../providers/server_mode_provider.dart';
import '../models/github_mcp_server_definition.dart';
import '../mcp/servers/py_bridge_mcp_server.dart';

/// Custom settings dialog for TealKit Assistant mode.
///
/// Combines the full power of:
/// 1. Agent & Tools configuration from [PlaygroundController].
/// 2. TealKit's multi-LLM profile array ([AgentLlmSelectorWidget]) with on-device Embedded GGUF models.
/// 3. MCP Servers management and Registry tabs.
class TealKitAssistantSettingsDialog extends ConsumerStatefulWidget {
  final PlaygroundController controller;
  final int initialTabIndex;
  final VoidCallback? onClose;
  final ValueChanged<bool>? onSessionLlmChanged;
  final List<SystemPromptTemplate>? systemPromptTemplates;
  final bool? showSystemPromptTemplates;
  final bool isCodingMode;

  const TealKitAssistantSettingsDialog({
    super.key,
    required this.controller,
    this.initialTabIndex = 0,
    this.onClose,
    this.onSessionLlmChanged,
    this.systemPromptTemplates,
    this.isCodingMode = false,
    this.showSystemPromptTemplates,
  });

  static LlmConfig profileToLlmConfig(NamedLlmProfile profile) =>
      _TealKitAssistantSettingsDialogState.profileToLlmConfig(profile);

  @override
  ConsumerState<TealKitAssistantSettingsDialog> createState() =>
      _TealKitAssistantSettingsDialogState();
}

class _TealKitAssistantSettingsDialogState
    extends ConsumerState<TealKitAssistantSettingsDialog> {
  final _formKey = GlobalKey<FormState>();

  // ─── Agent & Tools tab controllers ───
  late final TextEditingController _systemPromptCtrl;
  late bool _chatMode;

  // ─── LLM tab controllers (for raw/custom provider override) ───
  String? _selectedProfileId;
  String _selectedProviderKey = 'gemini';
  bool _isCustomOverride = false;
  LlmProvider _customProvider = LlmProvider.gemini;

  final _modelCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _baseUrlCtrl = TextEditingController();
  final _tempCtrl = TextEditingController(text: '0.2');
  final _maxTokensCtrl = TextEditingController(text: '0');
  final _maxToolOutputSizeCtrl = TextEditingController(text: '2560000');
  final _tokenWarningThresholdCtrl = TextEditingController(text: '1500000');
  final _topKCtrl = TextEditingController();
  final _topPCtrl = TextEditingController();
  final _repeatPenaltyCtrl = TextEditingController();
  final _seedCtrl = TextEditingController();
  final _timeoutSecondsCtrl = TextEditingController(text: '180');
  final _reasoningEffortCtrl = TextEditingController();
  final _claudeCliPathCtrl = TextEditingController();
  final _claudeAdditionalDirsCtrl = TextEditingController();

  bool _isSlm = false;
  bool _isMultiModal = true;
  bool _thinking = false;
  bool _useNativeToolCall = true;
  bool _useSafeToolCall = false;
  bool _useStreaming = false;
  String _claudePermissionMode = 'default';
  bool _shareTealKitMcp = false;

  final Map<LlmProvider, _FieldCache> _providerCache = {};
  final Set<String> _expandedToolGroups = {};
  List<GithubMcpServerDefinition> _remoteGithubMcpServers = const [];

  Future<void> _refreshSelectableGithubMcpServers() async {
    final isServerMode = ref.read(serverModeProvider).value?.isRemote ?? false;
    if (!isServerMode) {
      if (mounted) {
        setState(() => _remoteGithubMcpServers = const []);
      }
      return;
    }

    final client = ref.read(serverApiClientProvider);
    if (client == null) return;

    try {
      final raw = await client.listRegistryServers();
      final defs = _dedupeGithubMcpServers(
        raw
            .map(GithubMcpServerDefinition.fromJson)
            .where((s) => s.isInstalled && s.isActive),
      );
      if (mounted) {
        setState(() => _remoteGithubMcpServers = defs);
      }
    } catch (e) {
      // ignore
    }
  }

  List<GithubMcpServerDefinition> _dedupeGithubMcpServers(
    Iterable<GithubMcpServerDefinition> servers,
  ) {
    final map = <String, GithubMcpServerDefinition>{};
    for (final s in servers) {
      final key = s.id.isNotEmpty ? s.id : s.name;
      map.putIfAbsent(key, () => s);
    }
    return map.values.toList();
  }

  void _disableServerModeHiddenTools() {
    final isServerMode = ref.read(serverModeProvider).value?.isRemote ?? false;
    if (!isServerMode) return;
    final isLightServer = ref.read(serverModeProvider).value?.isLightMode == true;
    final registry = InternalMcpRegistry();
    final hiddenTypes = <String>{
      'ps_bridge',
      'chart',
      'gmail',
      'google_calendar',
      'google_drive',
      'pdf',
      if (isLightServer) ...['website_search', 'document'],
    };
    for (final server in registry.availableServers) {
      if (hiddenTypes.contains(server.type)) {
        for (final toolName in server.toolNames) {
          if (widget.controller.enabledToolNames.contains(toolName)) {
            widget.controller.toggleToolEnabled(toolName, false);
          }
        }
      }
    }
  }

  // ─── Document indexing state ───
  bool _isIndexingDocuments = false;
  int _docIndexedCount = 0;
  int _docIndexTotal = 0;
  String _docIndexCurrentFile = '';
  DocumentMcpServer? _activeDocIndexServer;
  DateTime? _docLastIndexed;
  List<String> _remoteDocPaths = [];
  String _remoteDocFileTypes = 'pdf,md,docx';
  DateTime? _remoteDocLastIndexed;
  bool _loadingRemoteDocSettings = false;
  Timer? _remoteDocPollTimer;

  // ─── Website search indexing state ───
  bool _isIndexingWebsites = false;
  int _webIndexedCount = 0;
  int _webIndexTotal = 0;
  String _webIndexCurrentUrl = '';
  WebsiteSearchMcpServer? _activeWebIndexServer;
  DateTime? _webLastIndexed;
  final TextEditingController _websiteUrlInputCtrl = TextEditingController();
  late final TextEditingController _websiteMaxPagesCtrl;

  IconData _mcpIcon(String name) {
    return switch (name) {
      'cloud' => Icons.cloud,
      'description' => Icons.description,
      'email' || 'mail' => Icons.email,
      'search' => Icons.search,
      'language' => Icons.language,
      'build' => Icons.handyman_outlined,
      'terminal' || 'code' => Icons.terminal,
      _ => Icons.extension,
    };
  }

  @override
  void initState() {
    super.initState();
    _docLastIndexed =
        DataSourcesSettingsService.instance.documentIndexLastIndexedAt;
    _webLastIndexed =
        DataSourcesSettingsService.instance.websiteIndexLastIndexedAt;
    _websiteMaxPagesCtrl = TextEditingController(
      text: DataSourcesSettingsService.instance.websiteIndexMaxPages.toString(),
    );
    _loadWebsiteMaxPages();
    _loadIndexTimestampsFromDb();
    unawaited(
      SessionService.instance.init().then((_) {
        if (mounted) setState(() {});
      }),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshSelectableGithubMcpServers();
      _disableServerModeHiddenTools();
      _loadRemoteDocSettings();
    });
    widget.controller.permissions.reload();
    _systemPromptCtrl = TextEditingController(
      text: widget.controller.systemPrompt,
    );
    _chatMode = widget.controller.chatMode;
    widget.controller.addListener(_onControllerChange);

    _syncFromCurrentLlm();
  }

  Future<void> _loadIndexTimestampsFromDb() async {
    try {
      final db = DuckDbService();
      if (_docLastIndexed == null) {
        final rows = await db.query(
          "SELECT MAX(indexed_at) FROM document_index WHERE content_text IS NOT NULL AND content_text != ''",
        );
        if (rows.isNotEmpty &&
            rows.first.isNotEmpty &&
            rows.first.first != null) {
          final raw = rows.first.first.toString();
          final parsed = DateTime.tryParse(raw);
          if (parsed != null && mounted) {
            setState(() => _docLastIndexed = parsed);
          }
        }
      }
      if (_webLastIndexed == null) {
        final rows = await db.query(
          "SELECT MAX(indexed_at) FROM website_index WHERE content_text IS NOT NULL AND content_text != ''",
        );
        if (rows.isNotEmpty &&
            rows.first.isNotEmpty &&
            rows.first.first != null) {
          final raw = rows.first.first.toString();
          final parsed = DateTime.tryParse(raw);
          if (parsed != null && mounted) {
            setState(() => _webLastIndexed = parsed);
          }
        }
      }
    } catch (_) {}
  }

  String _formatLastIndexed(DateTime? dt) {
    if (dt == null) return 'Never indexed';
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm:$ss';
  }

  @override
  void dispose() {
    _remoteDocPollTimer?.cancel();
    _activeDocIndexServer?.cancelIndexing();
    _activeWebIndexServer?.cancelIndexing();
    _websiteUrlInputCtrl.dispose();
    _websiteMaxPagesCtrl.dispose();
    widget.controller.removeListener(_onControllerChange);
    _systemPromptCtrl.dispose();
    _modelCtrl.dispose();
    _apiKeyCtrl.dispose();
    _baseUrlCtrl.dispose();
    _tempCtrl.dispose();
    _maxTokensCtrl.dispose();
    _maxToolOutputSizeCtrl.dispose();
    _tokenWarningThresholdCtrl.dispose();
    _topKCtrl.dispose();
    _topPCtrl.dispose();
    _repeatPenaltyCtrl.dispose();
    _seedCtrl.dispose();
    _timeoutSecondsCtrl.dispose();
    _reasoningEffortCtrl.dispose();
    _claudeCliPathCtrl.dispose();
    _claudeAdditionalDirsCtrl.dispose();
    super.dispose();
  }

  void _onControllerChange() {
    if (mounted) setState(() {});
  }

  void _syncFromCurrentLlm() {
    final llmSettings = ref.read(llmSettingsProvider);
    final activeConfig = widget.controller.activeLlmConfig;

    // Check if active matches any configured TealKit profile (unless explicitly custom)
    NamedLlmProfile? matchingProfile;
    final isExplicitCustom =
        activeConfig.id == '__session_custom__' ||
        widget.controller.customLlmConfig != null;

    if (!isExplicitCustom) {
      if (activeConfig.id != null &&
          activeConfig.id!.isNotEmpty &&
          llmSettings.profiles.any((p) => p.id == activeConfig.id)) {
        matchingProfile = llmSettings.getProfile(activeConfig.id!);
      } else if (llmSettings.selectedProfile != null &&
          _matchesProfile(activeConfig, llmSettings.selectedProfile!)) {
        matchingProfile = llmSettings.selectedProfile;
      } else {
        for (final p in llmSettings.profiles) {
          if (_matchesProfile(activeConfig, p)) {
            matchingProfile = p;
            break;
          }
        }
      }
    }

    // If no explicit custom inline override is active for this session,
    // default to TealKit's selected/active profile and synchronize the controller.
    if (matchingProfile == null &&
        widget.controller.customLlmConfig == null &&
        llmSettings.selectedProfile != null) {
      matchingProfile = llmSettings.selectedProfile;
      final cfg = profileToLlmConfig(matchingProfile!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.controller.updateLlmConfig(cfg);
        }
      });
    }

    if (matchingProfile != null) {
      _selectedProfileId = matchingProfile.id;
      _isCustomOverride = false;
    } else {
      _selectedProfileId = null;
      _isCustomOverride = true;
      _selectedProviderKey = _toTealKitProvider(activeConfig.provider).configKey;
      _customProvider = activeConfig.provider;
      _modelCtrl.text = activeConfig.model;
      _apiKeyCtrl.text = activeConfig.apiKey;
      _baseUrlCtrl.text = activeConfig.baseUrl;
      _tempCtrl.text = activeConfig.temperature.toString();
      _maxTokensCtrl.text = activeConfig.maxTokens.toString();
      _maxToolOutputSizeCtrl.text = activeConfig.maxToolOutputSize.toString();
      _tokenWarningThresholdCtrl.text =
          activeConfig.tokenWarningThreshold.toString();
      _topKCtrl.text = activeConfig.topK?.toString() ?? '';
      _topPCtrl.text = activeConfig.topP?.toString() ?? '';
      _repeatPenaltyCtrl.text = activeConfig.repeatPenalty?.toString() ?? '';
      _seedCtrl.text = activeConfig.seed?.toString() ?? '';
      _timeoutSecondsCtrl.text = activeConfig.timeoutSeconds.toString();
      _reasoningEffortCtrl.text = activeConfig.reasoningEffort ?? '';
      _claudeCliPathCtrl.text = activeConfig.claudeCliPath;
      _claudeAdditionalDirsCtrl.text = activeConfig.claudeAdditionalDirs.join('\n');
      _claudePermissionMode = activeConfig.claudePermissionMode;
      _shareTealKitMcp = activeConfig.shareTealKitMcp;
      _isSlm = activeConfig.isSlm;
      _isMultiModal = activeConfig.isMultiModal;
      _thinking = activeConfig.thinking;
      _useNativeToolCall = activeConfig.useNativeToolCall;
      _useSafeToolCall = activeConfig.useSafeToolCall;
      _useStreaming = activeConfig.useStreaming;
    }
  }

  bool _matchesProfile(LlmConfig config, NamedLlmProfile profile) {
    if (config.id == '__session_custom__') return false;
    if (config.id != null && config.id!.isNotEmpty && config.id == profile.id) {
      return true;
    }
    return _toTealKitProvider(config.provider) == profile.provider &&
        config.model == profile.model &&
        (profile.baseUrl.isEmpty || config.baseUrl == profile.baseUrl);
  }

  static LlmConfig profileToLlmConfig(NamedLlmProfile profile) {
    return LlmConfig(
      id: profile.id,
      name: profile.name,
      provider: _fromTealKitProvider(profile.provider),
      model: profile.model,
      apiKey: profile.apiKey,
      baseUrl: profile.baseUrl,
      temperature: profile.temperature,
      maxTokens: profile.maxTokens,
      maxToolOutputSize: profile.maxToolOutputSize,
      tokenWarningThreshold: profile.tokenWarningThreshold,
      isSlm: profile.isSlm,
      isMultiModal: profile.isMultiModal,
      thinking: profile.thinking,
      useNativeToolCall: profile.useNativeToolCall,
      useSafeToolCall: profile.useSafeToolCall,
      topK: profile.topK,
      topP: profile.topP,
      repeatPenalty: profile.repeatPenalty,
      seed: profile.seed,
      timeoutSeconds: profile.timeoutSeconds,
      reasoningEffort: profile.reasoningEffort,
      claudeCliPath: profile.claudeCliPath,
      claudePermissionMode: profile.claudePermissionMode,
      claudeAdditionalDirs: profile.claudeAdditionalDirs,
      shareTealKitMcp: profile.shareTealKitMcp,
    );
  }

  static LlmProvider _fromTealKitProvider(tk_llm.LlmProvider p) {
    switch (p) {
      case tk_llm.LlmProvider.none:
        return LlmProvider.none;
      case tk_llm.LlmProvider.gemini:
        return LlmProvider.gemini;
      case tk_llm.LlmProvider.openai:
        return LlmProvider.openai;
      case tk_llm.LlmProvider.claude:
        return LlmProvider.claude;
      case tk_llm.LlmProvider.mistral:
        return LlmProvider.mistral;
      case tk_llm.LlmProvider.ollama:
        return LlmProvider.ollama;
      case tk_llm.LlmProvider.openaiCompatible:
        return LlmProvider.openaiCompatible;
      case tk_llm.LlmProvider.embedded:
        return LlmProvider.embedded;
      case tk_llm.LlmProvider.claudeCode:
        return LlmProvider.claudeCode;
    }
  }

  static tk_llm.LlmProvider _toTealKitProvider(LlmProvider p) {
    switch (p) {
      case LlmProvider.none:
        return tk_llm.LlmProvider.none;
      case LlmProvider.gemini:
        return tk_llm.LlmProvider.gemini;
      case LlmProvider.openai:
        return tk_llm.LlmProvider.openai;
      case LlmProvider.claude:
        return tk_llm.LlmProvider.claude;
      case LlmProvider.mistral:
        return tk_llm.LlmProvider.mistral;
      case LlmProvider.ollama:
        return tk_llm.LlmProvider.ollama;
      case LlmProvider.openaiCompatible:
        return tk_llm.LlmProvider.openaiCompatible;
      case LlmProvider.embedded:
        return tk_llm.LlmProvider.embedded;
      case LlmProvider.claudeCode:
        return tk_llm.LlmProvider.claudeCode;
    }
  }

  static LlmProvider _providerKeyToLlmProvider(String key) {
    switch (key) {
      case 'gemini':
        return LlmProvider.gemini;
      case 'openai':
        return LlmProvider.openai;
      case 'claude':
        return LlmProvider.claude;
      case 'claude_code':
        return LlmProvider.claudeCode;
      case 'mistral':
        return LlmProvider.mistral;
      case 'ollama':
        return LlmProvider.ollama;
      case 'openai_compatible':
        return LlmProvider.openaiCompatible;
      case 'embedded':
        return LlmProvider.embedded;
      default:
        return LlmProvider.none;
    }
  }

  void _applySelectedProfile(String profileId) {
    final llmSettings = ref.read(llmSettingsProvider);
    final profile = llmSettings.getProfile(profileId);
    if (profile == null) return;

    // Session-scoped only: NEVER call llmSettings.selectProfile(profileId) here!
    final cfg = profileToLlmConfig(profile);
    widget.controller.customLlmConfig = null;
    widget.controller.updateLlmConfig(cfg);
    if (widget.controller.llmConfigs.any(
      (c) => c.id == profile.id || c.profileId == profile.id,
    )) {
      widget.controller.selectLlm(profile.id);
    }
    widget.onSessionLlmChanged?.call(
      profileId != llmSettings.selectedProfileId,
    );

    setState(() {
      _selectedProfileId = profileId;
      _isCustomOverride = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Switched session LLM to "${profile.name}" (${profile.model})',
        ),
      ),
    );
  }

  void _switchCustomProvider(LlmProvider nextProvider) {
    final llmSettings = ref.read(llmSettingsProvider);
    if (_isCustomOverride) {
      _providerCache[_customProvider] = _FieldCache(
        model: _modelCtrl.text,
        apiKey: _apiKeyCtrl.text,
        baseUrl: _baseUrlCtrl.text,
      );
    }

    final cached = _providerCache[nextProvider];
    if (cached != null) {
      _modelCtrl.text = cached.model;
      _apiKeyCtrl.text = cached.apiKey;
      _baseUrlCtrl.text = cached.baseUrl;
    } else {
      final tkProv = _toTealKitProvider(nextProvider);
      _modelCtrl.text = llmSettings.getModelForProvider(tkProv);
      _apiKeyCtrl.text = nextProvider == LlmProvider.embedded
          ? ''
          : llmSettings.getApiKeyForProvider(tkProv);
      var baseUrl = nextProvider == LlmProvider.embedded
          ? ''
          : llmSettings.getBaseUrlForProvider(tkProv);
      if (nextProvider == LlmProvider.ollama && baseUrl.isEmpty) {
        baseUrl = 'http://localhost:11434/api';
      }
      _baseUrlCtrl.text = baseUrl;
    }

    setState(() {
      _isCustomOverride = true;
      _selectedProfileId = null;
      _customProvider = nextProvider;
      _selectedProviderKey = _toTealKitProvider(nextProvider).configKey;
    });
  }

  LlmConfig _buildCustomLlmConfigFromFields() {
    final tempVal = double.tryParse(_tempCtrl.text.trim()) ?? 0.2;
    final maxTokensVal = int.tryParse(_maxTokensCtrl.text.trim()) ?? 0;
    final maxToolSizeVal =
        int.tryParse(_maxToolOutputSizeCtrl.text.trim()) ?? 2560000;
    final tokenWarningVal =
        int.tryParse(_tokenWarningThresholdCtrl.text.trim()) ?? 1500000;

    return LlmConfig(
      id: '__session_custom__',
      name: 'Session (${_customProvider.displayName})',
      provider: _customProvider,
      model: _modelCtrl.text.trim(),
      apiKey: _apiKeyCtrl.text.trim(),
      baseUrl: _baseUrlCtrl.text.trim(),
      temperature: tempVal,
      maxTokens: maxTokensVal,
      maxToolOutputSize: maxToolSizeVal,
      tokenWarningThreshold: tokenWarningVal,
      topP: double.tryParse(_topPCtrl.text.trim()),
      topK: int.tryParse(_topKCtrl.text.trim()),
      repeatPenalty: double.tryParse(_repeatPenaltyCtrl.text.trim()),
      seed: int.tryParse(_seedCtrl.text.trim()),
      timeoutSeconds:
          (int.tryParse(_timeoutSecondsCtrl.text.trim()) ?? 180).clamp(10, 7200),
      reasoningEffort: _reasoningEffortCtrl.text.trim().isNotEmpty
          ? _reasoningEffortCtrl.text.trim()
          : null,
      isSlm: _isSlm,
      isMultiModal: _isMultiModal,
      thinking: _thinking,
      useNativeToolCall: _useNativeToolCall,
      useSafeToolCall: _useSafeToolCall,
      useStreaming: _useStreaming,
      claudeCliPath: _claudeCliPathCtrl.text.trim(),
      claudePermissionMode: _claudePermissionMode,
      claudeAdditionalDirs: _claudeAdditionalDirsCtrl.text
          .split(RegExp(r'\r?\n'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
      shareTealKitMcp: _shareTealKitMcp,
    );
  }

  Future<void> _saveCustomLlmSettings({bool showFeedback = true}) async {
    final customConfig = _buildCustomLlmConfigFromFields();

    widget.controller.customLlmConfig = customConfig;
    await widget.controller.updateLlmConfig(customConfig);
    widget.onSessionLlmChanged?.call(true);

    if (showFeedback && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Session LLM override applied (temporal to this session).'),
        ),
      );
    }
  }

  Future<void> _applyPendingCustomLlmIfConfigured() async {
    if (!_isCustomOverride || _customProvider == LlmProvider.none) return;
    final candidate = _buildCustomLlmConfigFromFields();
    if (candidate.isConfigured && candidate.model.trim().isNotEmpty) {
      await _saveCustomLlmSettings(showFeedback: false);
    }
  }

  Future<void> _testMcpServerConnection(McpServerConfig server) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final tempClient = MCPClient(
        server.url,
        mcpEndpoint: server.mcpEndpoint,
        bearerToken: server.apiKey,
        apiPassword: server.apiPassword,
      );
      await tempClient.connect().timeout(const Duration(seconds: 10));
      final toolsCount = tempClient.availableTools.length;
      tempClient.dispose();

      await widget.controller.updateServer(server.copyWith(isOnline: true));

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Successfully connected to ${server.name}! ($toolsCount tools found)',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      await widget.controller.updateServer(server.copyWith(isOnline: false));
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to connect: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _discoverServerTools(McpServerConfig server) async {
    await ServerToolsDialog.show(context, server, widget.controller);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = L.of(context);
    final llmSettings = ref.watch(llmSettingsProvider);
    final isDesktop =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.macOS);
    final tabCount = isDesktop ? 4 : 3;

    return DefaultTabController(
      initialIndex: widget.initialTabIndex.clamp(0, tabCount - 1),
      length: tabCount,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.settings_outlined),
                    const SizedBox(width: 8),
                    Text(
                      'Assistant Settings',
                      style: theme.textTheme.titleMedium,
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        await _applyPendingCustomLlmIfConfigured();
                        if (!context.mounted) return;
                        if (widget.onClose != null) {
                          widget.onClose!();
                        } else if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
                ),
              ),
              TabBar(
                labelColor: theme.colorScheme.primary,
                unselectedLabelColor: Colors.grey,
                indicatorSize: TabBarIndicatorSize.tab,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  const Tab(
                    icon: Icon(Icons.smart_toy_outlined),
                    text: 'Agent & Tools',
                  ),
                  const Tab(
                    icon: Icon(Icons.psychology_outlined),
                    text: 'LLM Settings',
                  ),
                  const Tab(
                    icon: Icon(Icons.hub_outlined),
                    text: 'MCP Servers',
                  ),
                  if (isDesktop)
                    const Tab(
                      icon: Icon(Icons.app_registration_outlined),
                      text: 'Registry',
                    ),
                ],
              ),
              const Divider(height: 1),
              Expanded(
                child: TabBarView(
                  children: [
                    // Tab 0: Agent & Tools
                    _buildAgentAndToolsTab(theme, l),

                    // Tab 1: LLM Settings (Multi-LLM profiles from TealKit)
                    _buildLlmTab(theme, llmSettings),

                    // Tab 2: MCP Servers
                    _buildMcpServersTab(theme),

                    // Tab 3: Registry (if desktop)
                    if (isDesktop)
                      McpServerRegistryTab(controller: widget.controller),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Tab 1: LLM Settings with TealKit Multi-LLM Profiles & Selector
  // ─────────────────────────────────────────────────────────────

  Widget _buildLlmTab(ThemeData theme, tk_llm.LlmSettingsService llmSettings) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // TealKit unified AgentLlmSelectorWidget
          AgentLlmSelectorWidget(
            llmSettings: llmSettings,
            selectedProfileId: _isCustomOverride ? null : _selectedProfileId,
            selectedProviderKey: _selectedProviderKey,
            showEmbeddedOption: BuildFlavor.supportsEmbeddedLlm &&
                !(ref.watch(serverModeProvider).value?.isLightMode ?? false),
            onProfileSelected: (profileId) {
              if (profileId != null) {
                _applySelectedProfile(profileId);
              } else {
                setState(() {
                  _isCustomOverride = true;
                });
              }
            },
            onProviderSelected: (providerKey) {
              _switchCustomProvider(_providerKeyToLlmProvider(providerKey));
            },
            editablePanel: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Session-Only Custom LLM Override',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        LlmConfigForm(
                          provider: _customProvider,
                          onProviderChanged: (val) {
                            _switchCustomProvider(val);
                          },
                          modelCtrl: _modelCtrl,
                          apiKeyCtrl: _apiKeyCtrl,
                          baseUrlCtrl: _baseUrlCtrl,
                          reasoningEffortCtrl: _reasoningEffortCtrl,
                          claudeCliPathCtrl: _claudeCliPathCtrl,
                          claudeAdditionalDirsCtrl: _claudeAdditionalDirsCtrl,
                          claudePermissionMode: _claudePermissionMode,
                          onClaudePermissionModeChanged: (v) =>
                              setState(() => _claudePermissionMode = v),
                          shareTealKitMcp: _shareTealKitMcp,
                          onShareTealKitMcpChanged: (v) =>
                              setState(() => _shareTealKitMcp = v),
                          controller: widget.controller,
                        ),
                        if (_customProvider != LlmProvider.none) ...[
                          if (_customProvider != LlmProvider.claudeCode) ...[
                          const SizedBox(height: 12),
                          ExpansionTile(
                            title: const Text(
                              'Advanced Hyperparameters & Flags',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            tilePadding: EdgeInsets.zero,
                            children: [
                              LlmAdvancedSettingsForm(
                                tempCtrl: _tempCtrl,
                                maxTokensCtrl: _maxTokensCtrl,
                                maxToolOutputSizeCtrl: _maxToolOutputSizeCtrl,
                                tokenWarningThresholdCtrl:
                                    _tokenWarningThresholdCtrl,
                                topKCtrl: _topKCtrl,
                                topPCtrl: _topPCtrl,
                                repeatPenaltyCtrl: _repeatPenaltyCtrl,
                                seedCtrl: _seedCtrl,
                                timeoutSecondsCtrl: _timeoutSecondsCtrl,
                                reasoningEffortCtrl: _reasoningEffortCtrl,
                                thinking: _thinking,
                                onThinkingChanged: (val) =>
                                    setState(() => _thinking = val),
                                isSlm: _isSlm,
                                onIsSlmChanged: (val) =>
                                    setState(() => _isSlm = val),
                                isMultiModal: _isMultiModal,
                                onIsMultiModalChanged: (val) =>
                                    setState(() => _isMultiModal = val),
                                useNativeToolCall: _useNativeToolCall,
                                onUseNativeToolCallChanged: (val) =>
                                    setState(() => _useNativeToolCall = val),
                                useStreaming: _useStreaming,
                                onUseStreamingChanged: (val) =>
                                    setState(() => _useStreaming = val),
                              ),
                            ],
                          ),
                          ],
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _saveCustomLlmSettings,
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('Apply Custom Settings'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Document Search Folders & Indexing Helpers
  // ─────────────────────────────────────────────────────────────

  bool get _isServerMode =>
      ref.read(serverModeProvider).value?.isRemote ?? false;

  Future<void> _loadRemoteDocSettings() async {
    if (!_isServerMode) return;
    final client = ref.read(serverApiClientProvider);
    if (client == null) return;
    if (mounted) setState(() => _loadingRemoteDocSettings = true);
    try {
      final data = await client.getDataSourcesSettings();
      final docIdx =
          (data['document_index'] as Map?)?.cast<String, dynamic>() ?? const {};
      final rawPaths = (docIdx['root_paths'] as String? ?? '').trim();
      final fileTypes = (docIdx['file_types'] as String? ?? '').trim();
      final rawLast = docIdx['last_indexed_at'] as String?;
      final parsedPaths = rawPaths
          .split(';')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList();
      if (mounted) {
        setState(() {
          _remoteDocPaths = parsedPaths;
          if (fileTypes.isNotEmpty) _remoteDocFileTypes = fileTypes;
          _remoteDocLastIndexed = rawLast != null
              ? DateTime.tryParse(rawLast)
              : null;
          _loadingRemoteDocSettings = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingRemoteDocSettings = false);
    }
  }

  List<String> _getDocumentPaths() {
    if (_isServerMode) {
      return List<String>.from(_remoteDocPaths);
    }
    final raw = DataSourcesSettingsService.instance.documentRootPaths;
    return raw
        .split(';')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
  }

  Future<void> _updateDocumentPaths(List<String> paths) async {
    final deduped = paths.toSet().toList();
    final joined = deduped.join(';');
    if (_isServerMode) {
      final client = ref.read(serverApiClientProvider);
      if (mounted) setState(() => _remoteDocPaths = deduped);
      if (client != null) {
        try {
          await client.putDataSourcesSettings({
            'document_index': {
              'root_paths': joined,
              'file_types': _remoteDocFileTypes,
            },
          });
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Failed to save server document paths: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      }
      return;
    }
    await DataSourcesSettingsService.instance.saveDocumentIndex(
      rootPaths: joined,
    );
    if (mounted) setState(() {});
  }

  Future<void> _browseDocumentFolder() async {
    if (Platform.isAndroid) {
      final granted = await StoragePermission.request(context);
      if (!mounted || !granted) return;
    }
    final selectedUri = await FilePicker.pickDirectory(
      dialogTitle: 'Select Document Folder',
    );
    final selected = selectedUri == null
        ? null
        : (selectedUri.scheme == 'file'
            ? selectedUri.toFilePath()
            : selectedUri.toString());
    if (selected != null && selected.trim().isNotEmpty && mounted) {
      final current = _getDocumentPaths();
      if (!current.contains(selected)) {
        await _updateDocumentPaths([...current, selected]);
      }
    }
  }

  Future<void> _addDocumentPathManual() async {
    final isRemote = _isServerMode;
    final ctrl = TextEditingController();
    final path = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isRemote ? 'Add Server Document Path' : 'Add Document Path'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: isRemote
                ? '/home/tealkit/documents'
                : 'C:\\Users\\name\\Documents or /home/...',
            labelText: isRemote
                ? 'Absolute folder path on server'
                : 'Absolute folder path',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (path != null && path.isNotEmpty && mounted) {
      final current = _getDocumentPaths();
      if (!current.contains(path)) {
        await _updateDocumentPaths([...current, path]);
      }
    }
  }

  Future<void> _pickDocumentFiles() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'md', 'docx', 'txt', 'xlsx', 'csv'],
    );
    if (result.isEmpty || !mounted) return;

    final supportDir = await getApplicationSupportDirectory();
    final destDir = Directory('${supportDir.path}/tealkit_indexed_files');
    await destDir.create(recursive: true);

    int copied = 0;
    for (final f in result) {
      try {
        final name = f.name;
        if (f.path != null) {
          await File(f.path!).copy('${destDir.path}/$name');
        } else {
          final bytes = await f.readAsBytes();
          await File('${destDir.path}/$name').writeAsBytes(bytes);
        }
        copied++;
      } catch (_) {}
    }

    if (copied > 0 && mounted) {
      final current = _getDocumentPaths();
      if (!current.contains(destDir.path)) {
        await _updateDocumentPaths([...current, destDir.path]);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$copied file(s) imported. Tap "Reindex Documents Now" to update index.',
          ),
        ),
      );
    }
  }

  Future<void> _reindexDocuments() async {
    final paths = _getDocumentPaths();
    if (paths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isServerMode
                ? 'Please add at least one server folder path before indexing.'
                : 'Please add at least one folder before indexing.',
          ),
        ),
      );
      return;
    }

    if (_isServerMode) {
      final client = ref.read(serverApiClientProvider);
      if (client == null) return;
      setState(() {
        _isIndexingDocuments = true;
        _docIndexedCount = 0;
        _docIndexTotal = 0;
        _docIndexCurrentFile = 'Starting server indexer...';
      });
      try {
        await client.startDocumentIndex(
          rootPaths: paths.join(';'),
          fileTypes: _remoteDocFileTypes,
        );
      } catch (e) {
        if (mounted) {
          setState(() => _isIndexingDocuments = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to start server indexing: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      _remoteDocPollTimer?.cancel();
      _remoteDocPollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
        try {
          final status = await client.getDocumentIndexStatus();
          final running = status['running'] as bool? ?? false;
          final indexed = (status['indexed'] as num?)?.toInt() ?? 0;
          final total = (status['total'] as num?)?.toInt() ?? 0;
          if (mounted) {
            setState(() {
              _docIndexedCount = indexed;
              _docIndexTotal = total;
              _docIndexCurrentFile = status['currentFile'] as String? ?? '';
            });
          }
          if (!running) {
            _remoteDocPollTimer?.cancel();
            _remoteDocPollTimer = null;
            final lastRes = status['lastResult'] as Map<String, dynamic>? ?? {};
            if (!mounted) return;
            setState(() {
              _isIndexingDocuments = false;
              _remoteDocLastIndexed = DateTime.now();
            });
            if (lastRes.containsKey('error')) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Server reindex failed: ${lastRes['error']}'),
                  backgroundColor: Colors.red,
                ),
              );
            } else {
              final count = lastRes['documentsIndexed'] ?? lastRes['indexedCount'] ?? indexed;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('✔ Server indexed $count document(s).'),
                  backgroundColor: Colors.green,
                ),
              );
            }
          }
        } catch (_) {}
      });
      return;
    }

    if (Platform.isAndroid) {
      final granted = await StoragePermission.request(context);
      if (!mounted || !granted) return;
    }

    setState(() {
      _isIndexingDocuments = true;
      _docIndexedCount = 0;
      _docIndexTotal = 0;
      _docIndexCurrentFile = '';
    });

    final server = DocumentMcpServer();
    _activeDocIndexServer = server;
    server.onIndexProgress = (indexed, total, currentFile) {
      if (mounted) {
        setState(() {
          _docIndexedCount = indexed;
          _docIndexTotal = total;
          _docIndexCurrentFile = currentFile;
        });
      }
    };

    try {
      await server.initialize({
        'rootPath': paths.join(';'),
        'indexingStrategy': 'before_first_run',
      });
      final res = await server.executeTool('reindex', {});
      if (mounted) {
        setState(() {
          _isIndexingDocuments = false;
          _activeDocIndexServer = null;
        });
        if (res.containsKey('error') && res['error'] != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Reindex error: ${res['error']}'),
              backgroundColor: Colors.red,
            ),
          );
        } else {
          final now = DateTime.now();
          setState(() {
            _docLastIndexed = now;
          });
          await DataSourcesSettingsService.instance.saveDocumentIndex(
            rootPaths: paths.join(';'),
            lastIndexedAt: now,
          );
          final count = res['indexedCount'] ?? res['count'] ?? _docIndexedCount;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('✔ Successfully indexed $count document(s).'),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isIndexingDocuments = false;
          _activeDocIndexServer = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Reindex failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildDocumentFolderSection(ThemeData theme) {
    final isServerMode = ref.watch(serverModeProvider).value?.isRemote ?? false;
    final paths = _getDocumentPaths();
    final lastIndexed = isServerMode ? _remoteDocLastIndexed : _docLastIndexed;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.folder_special_outlined,
                size: 18,
                color: Color(0xFF60A5FA),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  isServerMode
                      ? 'Server Document Folders'
                      : 'Indexed Document Folders',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF60A5FA),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isServerMode) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.success.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.success.withAlpha(90)),
                  ),
                  child: const Text(
                    'Server',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.success,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              if (paths.isNotEmpty)
                Text(
                  '${paths.length} folder${paths.length > 1 ? 's' : ''}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  isServerMode
                      ? 'Server-side folders scanned for PDF, Markdown, DOCX, XLSX, TXT, and CSV documents.'
                      : 'Local folders scanned for PDF, Markdown, DOCX, XLSX, TXT, and CSV documents.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.grey,
                  ),
                ),
              ),
              if (lastIndexed != null) ...[
                const SizedBox(width: 8),
                Icon(Icons.schedule, size: 12, color: Colors.grey[400]),
                const SizedBox(width: 4),
                Text(
                  'Last indexed: ${_formatLastIndexed(lastIndexed)}',
                  style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),

          // Folder chips
          if (isServerMode && _loadingRemoteDocSettings)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Loading server document folders...',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            )
          else if (paths.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.folder_off_outlined, size: 16, color: Colors.grey),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No folders configured. Add folders below to index documents for search.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: paths.map((p) {
                final shortName =
                    p
                        .split(RegExp(r'[\\/]'))
                        .where((s) => s.isNotEmpty)
                        .lastOrNull ??
                    p;
                return InputChip(
                  avatar: const Icon(
                    Icons.folder,
                    size: 15,
                    color: Color(0xFF60A5FA),
                  ),
                  label: Text(shortName, style: const TextStyle(fontSize: 12)),
                  tooltip: p,
                  deleteIcon: const Icon(Icons.close, size: 14),
                  onDeleted: () {
                    final updated = List<String>.from(paths)..remove(p);
                    _updateDocumentPaths(updated);
                  },
                );
              }).toList(),
            ),

          const SizedBox(height: 10),

          // Action buttons row: Server Mode shows Add Server Path only; Local Mode shows Browse / Add / Pick Files
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!isServerMode)
                OutlinedButton.icon(
                  icon: const Icon(Icons.folder_open, size: 16),
                  label: const Text('Browse Folder...'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: _browseDocumentFolder,
                ),
              OutlinedButton.icon(
                icon: const Icon(Icons.create_new_folder_outlined, size: 16),
                label: Text(
                  isServerMode ? 'Add Server Path...' : 'Add Path...',
                ),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                onPressed: _addDocumentPathManual,
              ),
              if (!isServerMode)
                OutlinedButton.icon(
                  icon: const Icon(Icons.file_copy_outlined, size: 16),
                  label: const Text('Pick Files...'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: _pickDocumentFiles,
                ),
            ],
          ),

          const SizedBox(height: 12),

          // Reindex section / Live progress bar
          if (_isIndexingDocuments) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.primaryBlue.withAlpha(80)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _docIndexTotal > 0
                              ? 'Indexing $_docIndexedCount / $_docIndexTotal: $_docIndexCurrentFile'
                              : 'Scanning & building vector index...',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        icon: const Icon(
                          Icons.stop,
                          size: 14,
                          color: Colors.redAccent,
                        ),
                        label: const Text(
                          'Stop',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 11,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        ),
                        onPressed: () {
                          if (isServerMode) {
                            _remoteDocPollTimer?.cancel();
                            _remoteDocPollTimer = null;
                            ref.read(serverApiClientProvider)?.stopDocumentIndex();
                            if (mounted) {
                              setState(() => _isIndexingDocuments = false);
                            }
                          } else {
                            _activeDocIndexServer?.cancelIndexing();
                          }
                        },
                      ),
                    ],
                  ),
                  if (_docIndexTotal > 0) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _docIndexedCount / _docIndexTotal,
                      backgroundColor: Colors.white10,
                    ),
                  ],
                ],
              ),
            ),
          ] else ...[
            if (_docLastIndexed != null) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      size: 14,
                      color: Color(0xFF34D399),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Last indexed: ${_formatLastIndexed(_docLastIndexed)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF34D399),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Reindex Documents Now'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: paths.isNotEmpty ? _reindexDocuments : null,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Web-Crawl (Website Search) Seed URLs & Indexing Helpers
  // ─────────────────────────────────────────────────────────────

  Future<void> _loadWebsiteMaxPages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt('playground_website_max_pages');
      if (saved != null && saved > 0 && mounted) {
        _websiteMaxPagesCtrl.text = saved.clamp(1, 1000).toString();
      }
    } catch (_) {}
  }

  int _getWebsiteMaxPages() {
    final text = _websiteMaxPagesCtrl.text.trim();
    final parsed = int.tryParse(text);
    if (parsed != null && parsed > 0) {
      return parsed.clamp(1, 1000);
    }
    return DataSourcesSettingsService.instance.websiteIndexMaxPages.clamp(
      1,
      1000,
    );
  }

  void _onWebsiteMaxPagesChanged(String val) {
    final parsed = int.tryParse(val.trim());
    if (parsed != null && parsed > 0) {
      final clamped = parsed.clamp(1, 1000);
      DataSourcesSettingsService.instance.saveWebsiteIndex(
        urls: _getWebsiteUrls().join(', '),
        maxPages: clamped,
        cron: DataSourcesSettingsService.instance.websiteIndexCron,
        lastIndexedAt: _webLastIndexed,
      );
      SharedPreferences.getInstance()
          .then((prefs) {
            prefs.setInt('playground_website_max_pages', clamped);
          })
          .catchError((_) {});
    }
  }

  List<String> _getWebsiteUrls() {
    final raw = DataSourcesSettingsService.instance.websiteIndexUrls;
    return raw
        .split(RegExp(r'[,;\n]'))
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty)
        .toList();
  }

  Future<void> _updateWebsiteUrls(List<String> urls) async {
    final joined = urls.toSet().join(', ');
    final maxPages = _getWebsiteMaxPages();
    await DataSourcesSettingsService.instance.saveWebsiteIndex(
      urls: joined,
      maxPages: maxPages,
      cron: DataSourcesSettingsService.instance.websiteIndexCron,
      lastIndexedAt: _webLastIndexed,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('playground_website_max_pages', maxPages);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  void _addWebsiteUrl() {
    final text = _websiteUrlInputCtrl.text.trim();
    if (text.isEmpty) return;
    String url = text;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    try {
      final parsed = Uri.parse(url);
      if (parsed.host.isEmpty) return;
      final current = _getWebsiteUrls();
      if (!current.contains(url)) {
        _updateWebsiteUrls([...current, url]);
      }
      _websiteUrlInputCtrl.clear();
    } catch (_) {}
  }

  Future<void> _reindexWebsites() async {
    final urls = _getWebsiteUrls();
    if (urls.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least one website URL before crawling.'),
        ),
      );
      return;
    }

    final maxPages = _getWebsiteMaxPages();

    setState(() {
      _isIndexingWebsites = true;
      _webIndexedCount = 0;
      _webIndexTotal = 0;
      _webIndexCurrentUrl = '';
    });

    final server = WebsiteSearchMcpServer();
    _activeWebIndexServer = server;
    server.onIndexProgress = (indexed, total, currentUrl) {
      if (mounted) {
        setState(() {
          _webIndexedCount = indexed;
          _webIndexTotal = total;
          _webIndexCurrentUrl = currentUrl;
        });
      }
    };

    try {
      await server.initialize({
        'websiteUrls': urls.join(', '),
        'maxPages': maxPages,
        'indexingStrategy': 'before_first_run',
      });
      final res = await server.executeTool('reindex_websites', {
        'maxPages': maxPages,
      });
      if (mounted) {
        setState(() {
          _isIndexingWebsites = false;
          _activeWebIndexServer = null;
        });
        if (res.containsKey('error') && res['error'] != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Crawl error: ${res['error']}'),
              backgroundColor: Colors.red,
            ),
          );
        } else {
          final now = DateTime.now();
          setState(() {
            _webLastIndexed = now;
          });
          await DataSourcesSettingsService.instance.saveWebsiteIndex(
            urls: urls.join(', '),
            maxPages: maxPages,
            cron: DataSourcesSettingsService.instance.websiteIndexCron,
            lastIndexedAt: now,
          );
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setInt('playground_website_max_pages', maxPages);
          } catch (_) {}
          final count = res['indexedCount'] ?? res['count'] ?? _webIndexedCount;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '✔ Successfully crawled & indexed $count web page(s) (max $maxPages per site).',
                ),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isIndexingWebsites = false;
          _activeWebIndexServer = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Web-crawl failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _buildWebsiteSearchSection(ThemeData theme) {
    final l = L.of(context);
    final urls = _getWebsiteUrls();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.public, size: 18, color: Color(0xFF06B6D4)),
              const SizedBox(width: 8),
              Text(
                'Indexed Websites / Seed URLs',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF06B6D4),
                ),
              ),
              const Spacer(),
              if (urls.isNotEmpty)
                Text(
                  '${urls.length} site${urls.length > 1 ? 's' : ''}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Seed website URLs and documentation portals crawled into DuckDB for vector/keyword search.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.grey,
                  ),
                ),
              ),
              if (_webLastIndexed != null) ...[
                const SizedBox(width: 8),
                Icon(Icons.schedule, size: 12, color: Colors.grey[400]),
                const SizedBox(width: 4),
                Text(
                  'Last crawled: ${_formatLastIndexed(_webLastIndexed)}',
                  style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),

          // URL chips
          if (urls.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.link_off_outlined, size: 16, color: Colors.grey),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No websites configured. Add URLs below to crawl and index web pages.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: urls.map((u) {
                String label = u;
                try {
                  final parsed = Uri.parse(u);
                  final host = parsed.host;
                  final path = parsed.path.trim();
                  label = (path.isEmpty || path == '/') ? host : '$host$path';
                } catch (_) {}
                return InputChip(
                  avatar: const Icon(
                    Icons.public,
                    size: 15,
                    color: Color(0xFF06B6D4),
                  ),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      label,
                      style: const TextStyle(fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  tooltip: u,
                  deleteIcon: const Icon(Icons.close, size: 14),
                  onDeleted: () {
                    final updated = List<String>.from(urls)..remove(u);
                    _updateWebsiteUrls(updated);
                  },
                );
              }).toList(),
            ),

          const SizedBox(height: 12),

          // Add URL Input field & button
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _websiteUrlInputCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Website URL',
                    hintText: 'https://example.com/docs',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    prefixIcon: Icon(Icons.add_link, size: 18),
                  ),
                  onSubmitted: (_) => _addWebsiteUrl(),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add URL'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
                onPressed: _addWebsiteUrl,
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Max pages to be indexed input field & stepper
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _websiteMaxPagesCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  enabled: !_isIndexingWebsites,
                  decoration: InputDecoration(
                    labelText: l.maxPagesToBeIndexed,
                    hintText: '100',
                    helperText: l.maxPagesCrawledHelper,
                    isDense: true,
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    prefixIcon: const Icon(
                      Icons.format_list_numbered,
                      size: 18,
                    ),
                    suffixIcon: _websiteMaxPagesCtrl.text != '100'
                        ? IconButton(
                            icon: const Icon(Icons.restore, size: 18),
                            tooltip: l.resetToDefaultCount('100'),
                            onPressed: _isIndexingWebsites
                                ? null
                                : () {
                                    _websiteMaxPagesCtrl.text = '100';
                                    _onWebsiteMaxPagesChanged('100');
                                    setState(() {});
                                  },
                          )
                        : null,
                  ),
                  onChanged: (val) {
                    _onWebsiteMaxPagesChanged(val);
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: 42,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withAlpha(120),
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove, size: 16),
                      tooltip: 'Decrease by 25',
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(8),
                      onPressed: _isIndexingWebsites
                          ? null
                          : () {
                              final current = _getWebsiteMaxPages();
                              final newVal = (current - 25).clamp(1, 1000);
                              _websiteMaxPagesCtrl.text = newVal.toString();
                              _onWebsiteMaxPagesChanged(newVal.toString());
                              setState(() {});
                            },
                    ),
                    const SizedBox(
                      height: 20,
                      child: VerticalDivider(width: 1),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add, size: 16),
                      tooltip: 'Increase by 25',
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(8),
                      onPressed: _isIndexingWebsites
                          ? null
                          : () {
                              final current = _getWebsiteMaxPages();
                              final newVal = (current + 25).clamp(1, 1000);
                              _websiteMaxPagesCtrl.text = newVal.toString();
                              _onWebsiteMaxPagesChanged(newVal.toString());
                              setState(() {});
                            },
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Reindex / Live crawl progress bar
          if (_isIndexingWebsites) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFF06B6D4).withAlpha(80),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _webIndexTotal > 0
                              ? 'Crawling $_webIndexedCount / $_webIndexTotal: $_webIndexCurrentUrl'
                              : 'Discovering & crawling web pages...',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        icon: const Icon(
                          Icons.stop,
                          size: 14,
                          color: Colors.redAccent,
                        ),
                        label: const Text(
                          'Stop',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 11,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        ),
                        onPressed: () =>
                            _activeWebIndexServer?.cancelIndexing(),
                      ),
                    ],
                  ),
                  if (_webIndexTotal > 0) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _webIndexedCount / _webIndexTotal,
                      backgroundColor: Colors.white10,
                      valueColor: const AlwaysStoppedAnimation(
                        Color(0xFF06B6D4),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ] else ...[
            if (_webLastIndexed != null) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      size: 14,
                      color: Color(0xFF34D399),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Last crawled: ${_formatLastIndexed(_webLastIndexed)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF34D399),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.travel_explore_outlined, size: 16),
                label: const Text('Crawl & Index Websites Now'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: urls.isNotEmpty ? _reindexWebsites : null,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Tab 0: Agent & Tools Tab
  // ─────────────────────────────────────────────────────────────

  Widget _buildAgentAndToolsTab(ThemeData theme, L l) {
    final isDesktopPlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.macOS);
    final isMobile = !isDesktopPlatform || MediaQuery.sizeOf(context).width < 700;

    const codingToolNames = {
      'fs_read_file',
      'fs_write_file',
      'fs_replace_text',
      'fs_find',
      'fs_list_dir',
      'fs_move_file',
      'fs_delete_file',
      'terminal_exec',
    };

    final isServerMode = ref.watch(serverModeProvider).value?.isRemote ?? false;
    final isLightServer = ref.watch(serverModeProvider).value?.isLightMode == true;
    final serverModeHiddenTypes = <String>{
      if (isServerMode) ...[
        'ps_bridge',
        'chart',
        'gmail',
        'google_calendar',
        'google_drive',
        'pdf',
        if (isLightServer) ...['website_search', 'document'],
      ],
    };
    final serverModeHiddenToolNames = <String>{};
    if (isServerMode) {
      final reg = InternalMcpRegistry();
      for (final s in reg.availableServers) {
        if (serverModeHiddenTypes.contains(s.type)) {
          serverModeHiddenToolNames.addAll(s.toolNames);
        }
      }
    }

    final rawLocalTools = widget.controller.localTools;
    final localTools = isMobile
        ? rawLocalTools.where((t) => !codingToolNames.contains(t.name)).toList()
        : rawLocalTools;

    final mcpTools = widget.controller.mcpManager.availableTools;
    final allAvailableNames = <String>{
      ...localTools
          .where((t) => !serverModeHiddenToolNames.contains(t.name))
          .map((t) => t.name),
      ...mcpTools.map((t) => t.name),
    };
    final activeCount = widget.controller.enabledToolNames
        .where((name) => allAvailableNames.contains(name))
        .length;
    final totalTools = allAvailableNames.length;

    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        // Mode Selector Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _chatMode
                          ? Icons.chat_bubble_outline
                          : Icons.smart_toy_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l.operationMode,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Builder(
                  builder: (ctx) {
                    Widget buildModeButton({
                      required bool isSelected,
                      required IconData icon,
                      required String label,
                      required VoidCallback onTap,
                    }) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? theme.colorScheme.primaryContainer
                            : theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outlineVariant.withValues(
                                  alpha: 0.4,
                                ),
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icon,
                            size: 18,
                            color: isSelected
                                ? theme.colorScheme.onPrimaryContainer
                                : null,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: isSelected
                                    ? theme.colorScheme.onPrimaryContainer
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = isMobile || constraints.maxWidth < 360;
                    if (isNarrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          buildModeButton(
                            isSelected: !_chatMode,
                            icon: Icons.smart_toy_outlined,
                            label: l.agentMode,
                            onTap: () {
                              setState(() {
                                _chatMode = false;
                                widget.controller.chatMode = false;
                              });
                            },
                          ),
                          const SizedBox(height: 8),
                          buildModeButton(
                            isSelected: _chatMode,
                            icon: Icons.chat_bubble_outline,
                            label: l.directChat,
                            onTap: () {
                              setState(() {
                                _chatMode = true;
                                widget.controller.chatMode = true;
                              });
                            },
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(
                          child: buildModeButton(
                            isSelected: !_chatMode,
                            icon: Icons.smart_toy_outlined,
                            label: l.agentMode,
                            onTap: () {
                              setState(() {
                                _chatMode = false;
                                widget.controller.chatMode = false;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: buildModeButton(
                            isSelected: _chatMode,
                            icon: Icons.chat_bubble_outline,
                            label: l.directChat,
                            onTap: () {
                              setState(() {
                                _chatMode = true;
                                widget.controller.chatMode = true;
                              });
                            },
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
                const SizedBox(height: 8),
                Text(
                  _chatMode ? l.directChatDesc : l.agentModeDesc,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // System Prompt Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.edit_note, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.systemPromptPersona,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_systemPromptCtrl.text.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.clear, size: 14),
                        label: const Text(
                          'Clear',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: () {
                          setState(() {
                            _systemPromptCtrl.clear();
                            widget.controller.systemPrompt = '';
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _systemPromptCtrl,
                  maxLines: 5,
                  minLines: 3,
                  onChanged: (val) {
                    widget.controller.systemPrompt = val;
                  },
                  decoration: InputDecoration(
                    hintText: l.assistantSystemPromptHint,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.all(12),
                  ),
                ),
                if ((widget.showSystemPromptTemplates ??
                        widget.controller.showSystemPromptTemplates) &&
                    (widget.systemPromptTemplates ??
                            widget.controller.systemPromptTemplates ??
                            kDefaultSystemPromptTemplates)
                        .isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    l.quickPersonaTemplates,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final tpl
                          in (widget.systemPromptTemplates ??
                              widget.controller.systemPromptTemplates ??
                              kDefaultSystemPromptTemplates))
                        ActionChip(
                          avatar: tpl.icon != null
                              ? Icon(tpl.icon, size: 14)
                              : null,
                          label: Text(
                            tpl.label,
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: () {
                            setState(() {
                              _systemPromptCtrl.text = tpl.prompt;
                              widget.controller.systemPrompt = tpl.prompt;
                            });
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Execution & Session Limits + Agent Capabilities (All Modes — Local & Server)
        CodingSettingsCard(
          controller: widget.controller,
          initiallyExpanded: true,
        ),
        const SizedBox(height: 12),

        // Session & Auto-Save Card - Shown in all modes (desktop & mobile)
        _buildSessionAutoSaveCard(theme, l, isMobile: isMobile),
        const SizedBox(height: 12),

        // Specialized Sub-Agents Card (DelegateTaskTool) - Shown in mobile mode with web_search
        _buildSpecializedSubAgentsCard(theme, l, isMobile: isMobile),
        const SizedBox(height: 12),

        // ── Tools Section Header ──────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.handyman_outlined,
                    color: AppTheme.primaryBlue,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Tools ($activeCount / $totalTools Active)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (totalTools > 0) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        final allNames = <String>{
                          ...localTools
                              .where((t) => !serverModeHiddenToolNames.contains(t.name))
                              .map((t) => t.name),
                          ...mcpTools.map((t) => t.name),
                        };
                        setState(() {
                          TealKitDatabaseStorageDelegate.replaceEnabledTools(
                            widget.controller,
                            allNames,
                            allAvailableNames,
                          );
                        });
                      },
                      child: const Text(
                        'Enable All',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        setState(() {
                          TealKitDatabaseStorageDelegate.replaceEnabledTools(
                            widget.controller,
                            <String>{},
                            allAvailableNames,
                          );
                        });
                      },
                      child: const Text(
                        'Disable All',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (_chatMode) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Text(
              l.toolsBypassedInDirectChat,
              style: TextStyle(
                color: Colors.orange.shade700,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),

        // ── Available Tool Groups (Matching Workflow Editor) ──
        Builder(
          builder: (context) {
            final registry = InternalMcpRegistry();
            final serverInfos = List<InternalMcpInfo>.from(
              registry.availableServers,
            );
            if (isServerMode &&
                !serverInfos.any((server) => server.type == 'py_bridge')) {
              final pyBridge = PyBridgeMcpServer();
              serverInfos.add(
                InternalMcpInfo(
                  type: pyBridge.type,
                  displayName: pyBridge.displayName,
                  description: pyBridge.description,
                  iconName: pyBridge.iconName,
                  initParamSchema: pyBridge.initParamSchema,
                  defaultInitParams: pyBridge.defaultInitParams,
                  defaultSystemPrompt: pyBridge.defaultSystemPrompt,
                  toolCount: pyBridge.tools.length,
                  toolNames: pyBridge.tools.map((tool) => tool.name).toList(),
                ),
              );
            }

            final seenMcpTypes = <String>{};
            final available = serverInfos
                .where(
                  (server) =>
                      seenMcpTypes.add(server.type) &&
                      server.type != 'toolbox' &&
                      server.type != 'traffic' &&
                      !server.type.startsWith('gh_mcp_') &&
                      (!isMobile || server.type != 'coding_tools') &&
                      !serverModeHiddenTypes.contains(server.type),
                )
                .toList()
              ..sort((a, b) => a.displayName.compareTo(b.displayName));

            final toolboxInfo = serverInfos
                .where((s) => s.type == 'toolbox')
                .firstOrNull;

            final allClaimedNames = <String>{
              if (toolboxInfo != null) ...toolboxInfo.toolNames,
            };
            for (final s in available) {
              allClaimedNames.addAll(s.toolNames);
            }
            final unclaimedLocalTools = localTools
                .where((t) => !allClaimedNames.contains(t.name))
                .where((t) => !serverModeHiddenToolNames.contains(t.name))
                .where((t) => !isMobile || !codingToolNames.contains(t.name))
                .toList();

            final isToolboxEnabled = toolboxInfo != null &&
                toolboxInfo.toolNames.any(
                  (name) => widget.controller.enabledToolNames.contains(name),
                );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Toolbox (Matching Workflow Agent Editor: dedicated top selector) ──
                if (toolboxInfo != null)
                  Card(
                    key: const ValueKey('group_tile_toolbox'),
                    margin: const EdgeInsets.only(bottom: 12),
                    child: SwitchListTile(
                      secondary: Icon(
                        Icons.handyman_outlined,
                        color: isToolboxEnabled
                            ? AppTheme.primaryBlue
                            : Colors.grey,
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Toolbox',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isToolboxEnabled ? null : Colors.grey,
                              ),
                            ),
                          ),
                          if (isToolboxEnabled) ...[
                            const SizedBox(width: 4),
                            Chip(
                              label: Text(
                                '${toolboxInfo.toolNames.length} tools',
                                style: const TextStyle(fontSize: 11),
                              ),
                              visualDensity: VisualDensity.compact,
                              backgroundColor: AppTheme.primaryBlue
                                  .withAlpha(25),
                            ),
                          ],
                        ],
                      ),
                      subtitle: const Text(
                        'Time, timezone, location, geocoding, calculator — disable to reduce tool count for small models',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12),
                      ),
                      value: isToolboxEnabled,
                      activeTrackColor: AppTheme.primaryBlue,
                      onChanged: (val) {
                        setState(() {
                          TealKitDatabaseStorageDelegate.setToolsEnabled(
                            widget.controller,
                            toolboxInfo.toolNames,
                            val,
                          );
                        });
                      },
                    ),
                  ),

                // 1. Built-in Internal MCP Groups
                for (final info in available) ...[
                  Builder(
                    builder: (ctx) {
                      final groupToolNames = info.toolNames;
                      final enabledCount = groupToolNames
                          .where(
                            (name) => widget.controller.enabledToolNames
                                .contains(name),
                          )
                          .length;
                      final isGroupEnabled = enabledCount > 0;
                      final isExpanded = _expandedToolGroups.contains(
                        info.type,
                      );

                      return Card(
                        key: ValueKey('group_tile_${info.type}'),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildToolGroupHeader(
                              theme: theme,
                              isMobile: isMobile,
                              icon: _mcpIcon(info.iconName),
                              title: info.displayName,
                              description: info.description,
                              toolCountLabel: groupToolNames.isEmpty
                                  ? null
                                  : (enabledCount == groupToolNames.length
                                        ? '${groupToolNames.length} tools'
                                        : '$enabledCount / ${groupToolNames.length} tools'),
                              isEnabled: isGroupEnabled,
                              isExpanded: isExpanded,
                              onExpandToggle: () {
                                setState(() {
                                  if (isExpanded) {
                                    _expandedToolGroups.remove(info.type);
                                  } else {
                                    _expandedToolGroups.add(info.type);
                                  }
                                });
                              },
                              onToggle: (val) {
                                setState(() {
                                  TealKitDatabaseStorageDelegate.setToolsEnabled(
                                    widget.controller,
                                    groupToolNames,
                                    val,
                                  );
                                });
                              },
                            ),
                            if (isExpanded) ...[
                              const Divider(height: 1),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  12,
                                ),
                                child: Column(
                                  children: [
                                    if (info.type == 'document') ...[
                                      _buildDocumentFolderSection(theme),
                                      const Divider(height: 16),
                                    ],
                                    if (info.type == 'website_search') ...[
                                      _buildWebsiteSearchSection(theme),
                                      const Divider(height: 16),
                                    ],
                                    if (info.type == 'image_generator') ...[
                                      _buildImageGeneratorConfigRow(theme),
                                      const Divider(height: 16),
                                    ],
                                    if (info.type == 'github') ...[
                                      _buildGithubTokenConfigRow(theme),
                                      const Divider(height: 16),
                                    ],
                                    if (info.type == 'ssh') ...[
                                      _buildSshConfigRow(theme),
                                      const Divider(height: 16),
                                    ],
                                    for (final toolName in groupToolNames) ...[
                                      Builder(
                                        builder: (ctx) {
                                          final localTool = localTools
                                              .where((t) => t.name == toolName)
                                              .firstOrNull;
                                          final desc =
                                              localTool?.description ?? '';
                                          return CheckboxListTile(
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                            title: Text(
                                              toolName,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                              ),
                                            ),
                                            subtitle: desc.isNotEmpty
                                                ? Text(
                                                    desc,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                    ),
                                                  )
                                                : null,
                                            value: widget
                                                .controller
                                                .enabledToolNames
                                                .contains(toolName),
                                            onChanged: (val) {
                                              setState(() {
                                                TealKitDatabaseStorageDelegate
                                                    .setToolsEnabled(
                                                      widget.controller,
                                                      [toolName],
                                                      val ?? false,
                                                    );
                                              });
                                            },
                                          );
                                        },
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
                ],

                // 2. Unclaimed Local Tools
                if (unclaimedLocalTools.isNotEmpty) ...[
                  Builder(
                    builder: (ctx) {
                      final enabledCount = unclaimedLocalTools
                          .where(
                            (t) => widget.controller.enabledToolNames.contains(
                              t.name,
                            ),
                          )
                          .length;
                      final isEnabled = enabledCount > 0;
                      final isExpanded = _expandedToolGroups.contains(
                        '__unclaimed__',
                      );

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildToolGroupHeader(
                              theme: theme,
                              isMobile: isMobile,
                              icon: Icons.extension,
                              title: 'Other Local Tools',
                              description:
                                  'Additional standalone workspace and system tools',
                              toolCountLabel:
                                  enabledCount == unclaimedLocalTools.length
                                      ? '${unclaimedLocalTools.length} tools'
                                      : '$enabledCount / ${unclaimedLocalTools.length} tools',
                              isEnabled: isEnabled,
                              isExpanded: isExpanded,
                              onExpandToggle: () {
                                setState(() {
                                  if (isExpanded) {
                                    _expandedToolGroups.remove('__unclaimed__');
                                  } else {
                                    _expandedToolGroups.add('__unclaimed__');
                                  }
                                });
                              },
                              onToggle: (val) {
                                setState(() {
                                  TealKitDatabaseStorageDelegate.setToolsEnabled(
                                    widget.controller,
                                    unclaimedLocalTools.map((t) => t.name),
                                    val,
                                  );
                                });
                              },
                            ),
                            if (isExpanded) ...[
                              const Divider(height: 1),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  12,
                                ),
                                child: Column(
                                  children: [
                                    for (final tool in unclaimedLocalTools)
                                      CheckboxListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(
                                          tool.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        subtitle: Text(
                                          tool.description,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        value: widget
                                            .controller
                                            .enabledToolNames
                                            .contains(tool.name),
                                        onChanged: (val) {
                                          setState(() {
                                            TealKitDatabaseStorageDelegate
                                                .setToolsEnabled(
                                                  widget.controller,
                                                  [tool.name],
                                                  val ?? false,
                                                );
                                          });
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ],

                // 3. Remote MCP Server Tools
                if (mcpTools.isNotEmpty) ...[
                  Builder(
                    builder: (ctx) {
                      final enabledCount = mcpTools
                          .where(
                            (t) => widget.controller.enabledToolNames.contains(
                              t.name,
                            ),
                          )
                          .length;
                      final isEnabled = enabledCount > 0;
                      final isExpanded = _expandedToolGroups.contains(
                        '__mcp_remote__',
                      );

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildToolGroupHeader(
                              theme: theme,
                              isMobile: isMobile,
                              icon: Icons.hub_outlined,
                              title: 'MCP Server Tools',
                              description:
                                  'Tools discovered from connected remote MCP servers',
                              toolCountLabel: enabledCount == mcpTools.length
                                  ? '${mcpTools.length} tools'
                                  : '$enabledCount / ${mcpTools.length} tools',
                              isEnabled: isEnabled,
                              isExpanded: isExpanded,
                              onExpandToggle: () {
                                setState(() {
                                  if (isExpanded) {
                                    _expandedToolGroups.remove(
                                      '__mcp_remote__',
                                    );
                                  } else {
                                    _expandedToolGroups.add('__mcp_remote__');
                                  }
                                });
                              },
                              onToggle: (val) {
                                setState(() {
                                  TealKitDatabaseStorageDelegate.setToolsEnabled(
                                    widget.controller,
                                    mcpTools.map((t) => t.name),
                                    val,
                                  );
                                });
                              },
                            ),
                            if (isExpanded) ...[
                              const Divider(height: 1),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  12,
                                ),
                                child: Column(
                                  children: [
                                    for (final tool in mcpTools)
                                      CheckboxListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(
                                          tool.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        subtitle: tool.description != null
                                            ? Text(
                                                tool.description!,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                ),
                                              )
                                            : null,
                                        value: widget
                                            .controller
                                            .enabledToolNames
                                            .contains(tool.name),
                                        onChanged: (val) {
                                          setState(() {
                                            TealKitDatabaseStorageDelegate
                                                .setToolsEnabled(
                                                  widget.controller,
                                                  [tool.name],
                                                  val ?? false,
                                                );
                                          });
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),

                  // ── Installed GitHub MCP servers ──
                  ...() {
                    final ghServers = _dedupeGithubMcpServers(
                      isServerMode
                          ? _remoteGithubMcpServers
                          : GithubMcpLibraryService.instance.activeServers,
                    );
                    if (ghServers.isEmpty) return <Widget>[];
                    return <Widget>[
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Icon(Icons.hub_outlined, size: 15, color: Colors.teal[700]),
                          const SizedBox(width: 6),
                          Text(
                            'INSTALLED MCP SERVERS',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.teal[800],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Community MCP servers installed from the registry.',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                      const SizedBox(height: 12),
                      ...ghServers.map((def) {
                        final key = 'gh_mcp_${def.id}';
                        final isAdded = widget.controller.enabledToolNames.contains(key);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          color: isAdded
                              ? Colors.teal.withAlpha(18)
                              : Colors.grey.withAlpha(12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: isAdded
                                  ? Colors.teal.withAlpha(100)
                                  : Colors.grey.withAlpha(60),
                            ),
                          ),
                          child: SwitchListTile(
                            dense: true,
                            secondary: Icon(
                              Icons.hub_outlined,
                              color: isAdded ? Colors.teal[700] : Colors.grey,
                              size: 20,
                            ),
                            title: Text(
                              def.displayName,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                color: isAdded ? null : Colors.grey,
                              ),
                            ),
                            subtitle: Text(
                              def.description,
                              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            value: isAdded,
                            activeTrackColor: Colors.teal[700],
                            onChanged: (val) {
                              setState(() {
                                widget.controller.toggleToolEnabled(key, val);
                              });
                            },
                          ),
                        );
                      }),
                    ];
                  }(),

                  // ── Global External MCP servers ──
                  ...() {
                    final externalServers = ExternalToolsSettingsService.instance.selectedServers;
                    if (externalServers.isEmpty) return <Widget>[];
                    return <Widget>[
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Icon(Icons.dns, size: 15, color: Colors.orange[700]),
                          const SizedBox(width: 6),
                          Text(
                            l.externalMcpGlobalTitle,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.orange[800],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l.externalMcpGlobalSubtitle,
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Up to 100 external MCP servers can be selected per task.',
                        style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                      ),
                      const SizedBox(height: 8),
                      ...externalServers.map((server) {
                        final existing = widget.controller.servers.where(
                          (s) => s.url == server.serverUrl,
                        ).firstOrNull;
                        final isSelected = existing != null && existing.enabled;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          color: isSelected
                              ? Colors.orange.withAlpha(25)
                              : Colors.grey.withAlpha(12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: isSelected
                                  ? Colors.orange.withAlpha(100)
                                  : Colors.grey.withAlpha(60),
                            ),
                          ),
                          child: SwitchListTile(
                            dense: true,
                            secondary: Icon(
                              Icons.dns,
                              color: isSelected ? Colors.orange[700] : Colors.grey,
                              size: 20,
                            ),
                            title: Text(
                              server.name ?? server.serverUrl,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                color: isSelected ? null : Colors.grey,
                              ),
                            ),
                            subtitle: Text(
                              server.serverUrl,
                              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            value: isSelected,
                            activeTrackColor: Colors.orange[700],
                            onChanged: (val) {
                              setState(() {
                                if (val) {
                                  if (existing != null) {
                                    widget.controller.toggleServer(existing.id, true);
                                  } else {
                                    widget.controller.addServer(
                                      McpServerConfig(
                                        id: server.serverUrl,
                                        name: server.name ?? 'External MCP',
                                        url: server.serverUrl,
                                        apiKey: server.apiKey,
                                        enabled: true,
                                      ),
                                    );
                                  }
                                } else {
                                  if (existing != null) {
                                    widget.controller.toggleServer(existing.id, false);
                                  }
                                }
                              });
                            },
                          ),
                        );
                      }),
                    ];
                  }(),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () async {
            await _applyPendingCustomLlmIfConfigured();
            if (!context.mounted) return;
            widget.controller.systemPrompt = _systemPromptCtrl.text.trim();
            widget.controller.chatMode = _chatMode;
            if (widget.onClose != null) {
              widget.onClose!();
            } else if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(l.agentSettingsApplied)));
          },
          icon: const Icon(Icons.check),
          label: Text(l.saveAndApplyAgentSettings),
        ),
      ],
    );
  }

  Widget _buildToolGroupHeader({
    required ThemeData theme,
    required bool isMobile,
    required IconData icon,
    required String title,
    required String description,
    required String? toolCountLabel,
    required bool isEnabled,
    required bool isExpanded,
    required VoidCallback onExpandToggle,
    required ValueChanged<bool> onToggle,
  }) {
    if (isMobile) {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onExpandToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: Icon + full-width Tool Name + independent Switch
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    color: isEnabled ? AppTheme.primaryBlue : Colors.grey,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: isEnabled ? null : Colors.grey,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch.adaptive(
                    value: isEnabled,
                    activeTrackColor: AppTheme.primaryBlue,
                    onChanged: onToggle,
                  ),
                ],
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (toolCountLabel != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryBlue.withAlpha(25),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppTheme.primaryBlue.withAlpha(70),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        toolCountLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        isExpanded ? Icons.expand_less : Icons.expand_more,
                        size: 16,
                        color: Colors.grey,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    // Desktop / tablet: tapping anywhere on the header or tools count chip
    // expands/collapses the card; only the Switch toggles enable/disable.
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onExpandToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(
              icon,
              color: isEnabled ? AppTheme.primaryBlue : Colors.grey,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: isEnabled ? null : Colors.grey,
                    ),
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (toolCountLabel != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue.withAlpha(25),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.primaryBlue.withAlpha(70),
                  ),
                ),
                child: Text(
                  toolCountLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            Icon(
              isExpanded ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: Colors.grey,
            ),
            const SizedBox(width: 8),
            Switch.adaptive(
              value: isEnabled,
              activeTrackColor: AppTheme.primaryBlue,
              onChanged: onToggle,
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Specialized Sub-Agents Card (DelegateTaskTool)
  // ─────────────────────────────────────────────────────────────

  // ─────────────────────────────────────────────────────────────
  // Session & Auto-Save Card (All Modes — Desktop & Mobile)
  // ─────────────────────────────────────────────────────────────

  Widget _buildSessionAutoSaveCard(
    ThemeData theme,
    L l, {
    bool isMobile = false,
  }) {
    const orangeColor = Color(0xFFFB923C);
    final sessionService = SessionService.instance;
    final resolvedDir = sessionService.autoSaveDir.isNotEmpty
        ? sessionService.autoSaveDir
        : '${sessionService.resolveSessionsDirectory()} (Default)';

    Widget buildDirectoryActions() => Wrap(
      spacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.folder_open, size: 16),
          label: const Text('Browse...', style: TextStyle(fontSize: 12)),
          onPressed: () async {
            try {
              final selectedUri = await FilePicker.pickDirectory(
                dialogTitle: 'Select Auto-Save Directory',
              );
              final selected = selectedUri == null
                  ? null
                  : (selectedUri.scheme == 'file'
                      ? selectedUri.toFilePath()
                      : selectedUri.toString());
              if (selected != null) {
                await sessionService.updateSettings(
                  autoSaveEnabled: sessionService.autoSaveEnabled,
                  autoSaveDir: selected,
                  autoSavePattern: sessionService.autoSavePattern,
                  promptContinueLastSession:
                      sessionService.promptContinueLastSession,
                  maxSessionSizeMb: sessionService.maxSessionSizeMb,
                  maxSessionTurns: sessionService.maxSessionTurns,
                );
                if (mounted) setState(() {});
              }
            } catch (_) {}
          },
        ),
        if (sessionService.autoSaveDir.isNotEmpty)
          IconButton(
            tooltip: 'Reset to default folder',
            icon: const Icon(Icons.refresh, size: 16),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: () async {
              await sessionService.updateSettings(
                autoSaveEnabled: sessionService.autoSaveEnabled,
                autoSaveDir: '',
                autoSavePattern: sessionService.autoSavePattern,
                promptContinueLastSession:
                    sessionService.promptContinueLastSession,
                maxSessionSizeMb: sessionService.maxSessionSizeMb,
                maxSessionTurns: sessionService.maxSessionTurns,
              );
              if (mounted) setState(() {});
            },
          ),
      ],
    );

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withAlpha(35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(50)),
      ),
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.history_edu_rounded,
                  color: orangeColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Session & Auto-Save',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Save sessions as JSON, continue after restart, and rotate long logs.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),

            // Toggle: Auto-Save
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Auto-save sessions to JSON',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Automatically writes active chat and tool transcript on each turn',
                style: TextStyle(fontSize: 11),
              ),
              value: sessionService.autoSaveEnabled,
              onChanged: (val) async {
                await sessionService.updateSettings(
                  autoSaveEnabled: val,
                  autoSaveDir: sessionService.autoSaveDir,
                  autoSavePattern: sessionService.autoSavePattern,
                  promptContinueLastSession:
                      sessionService.promptContinueLastSession,
                  maxSessionSizeMb: sessionService.maxSessionSizeMb,
                  maxSessionTurns: sessionService.maxSessionTurns,
                );
                if (mounted) setState(() {});
              },
            ),

            // Toggle: Prompt to continue on startup
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Continue last session on startup',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Asks to restore previous context when opening Assistant',
                style: TextStyle(fontSize: 11),
              ),
              value: sessionService.promptContinueLastSession,
              onChanged: (val) async {
                await sessionService.updateSettings(
                  autoSaveEnabled: sessionService.autoSaveEnabled,
                  autoSaveDir: sessionService.autoSaveDir,
                  autoSavePattern: sessionService.autoSavePattern,
                  promptContinueLastSession: val,
                  maxSessionSizeMb: sessionService.maxSessionSizeMb,
                  maxSessionTurns: sessionService.maxSessionTurns,
                );
                if (mounted) setState(() {});
              },
            ),

            const SizedBox(height: 8),

            // Directory layout (stacks cleanly on narrow mobile to avoid overflow)
            if (isMobile) ...[
              const Text(
                'Auto-Save Directory:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                resolvedDir,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: buildDirectoryActions(),
              ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Auto-Save Directory:',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          resolvedDir,
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  buildDirectoryActions(),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecializedSubAgentsCard(
    ThemeData theme,
    L l, {
    bool isMobile = false,
  }) {
    const orangeColor = Color(0xFFF95721);
    final subagentsAsync = ref.watch(subagentsListProvider);

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withAlpha(35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(50)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 14,
              bottom: 6,
            ),
            child: Row(
              children: [
                const Icon(Icons.people_outline, color: orangeColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  subagentsAsync.when(
                    data: (list) {
                      final count = isMobile
                          ? list
                              .where(
                                (s) =>
                                    s.key == 'web_search' ||
                                    s.key == 'web_researcher',
                              )
                              .length
                          : list.length;
                      return 'Specialized Sub-Agents ($count)';
                    },
                    loading: () => 'Specialized Sub-Agents (...)',
                    error: (_, _) => 'Specialized Sub-Agents',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 450;
                final actions = Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(
                        Icons.auto_awesome,
                        size: 14,
                        color: orangeColor,
                      ),
                      label: const Text(
                        'Generate Sample Subagents',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () async {
                        final added = await ref
                            .read(subagentsListProvider.notifier)
                            .generateSamples();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                added > 0
                                    ? 'Generated $added sample sub-agents.'
                                    : 'All sample sub-agents already exist in database.',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: orangeColor,
                      ),
                      icon: const Icon(Icons.add, size: 14),
                      label: const Text(
                        'Add Subagent',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () => _showSubAgentDialog(context, null),
                    ),
                  ],
                );

                if (isNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Subagents available for DelegateTaskTool:',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 8),
                      actions,
                    ],
                  );
                }

                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Subagents available for DelegateTaskTool:',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    actions,
                  ],
                );
              },
            ),
          ),
          subagentsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24.0),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                'Failed to load subagents: $err',
                style: const TextStyle(color: Colors.red),
              ),
            ),
            data: (subagents) {
              final displayedSubagents = isMobile
                  ? subagents
                      .where(
                        (s) =>
                            s.key == 'web_search' ||
                            s.key == 'web_researcher',
                      )
                      .toList()
                  : subagents;

              if (displayedSubagents.isEmpty) {
                return Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withAlpha(
                      40,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.withAlpha(60),
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isMobile
                              ? Icons.travel_explore
                              : Icons.smart_toy_outlined,
                          size: 36,
                          color: orangeColor,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isMobile
                              ? 'No Web Search Sub-Agent Configured'
                              : 'No Specialized Sub-Agents Configured',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: Text(
                            isMobile
                                ? 'Generate the Web Search subagent (web_search) for autonomous online queries.'
                                : 'Click below to generate sample subagents for automated unit testing (unit_tester), '
                                    'git repository audits (git_auditor), technical web research (web_researcher), '
                                    'codebase exploration (code_scout), and embedded firmware (c_analyzer).',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: orangeColor,
                          ),
                          icon: const Icon(Icons.auto_awesome, size: 16),
                          label: Text(
                            isMobile
                                ? 'Generate Web Search Subagent'
                                : 'Generate Sample Subagents',
                          ),
                          onPressed: () => ref
                              .read(subagentsListProvider.notifier)
                              .generateSamples(),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return Column(
                children: displayedSubagents.map((s) {
                  return Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    elevation: 0,
                    color: theme.colorScheme.surfaceContainerHighest.withAlpha(
                      50,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(
                        color: theme.colorScheme.outlineVariant.withAlpha(40),
                      ),
                    ),
                    child: ListTile(
                      leading: const Icon(
                        Icons.smart_toy_outlined,
                        color: orangeColor,
                      ),
                      title: Text(
                        s.key,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        'Model: ${s.model} • Max Turns: ${s.maxTurns}\n${s.description}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      isThreeLine: s.description.isNotEmpty,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            tooltip: 'Edit Subagent',
                            onPressed: () => _showSubAgentDialog(context, s),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: Colors.redAccent,
                            ),
                            tooltip: 'Delete Subagent',
                            onPressed: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: Text('Delete subagent "${s.key}"?'),
                                  content: const Text(
                                    'This action will remove the subagent from the database.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Colors.redAccent,
                                      ),
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                await ref
                                    .read(subagentsListProvider.notifier)
                                    .remove(s.key);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Future<void> _showSubAgentDialog(
    BuildContext context,
    SubAgentDefinition? initial,
  ) async {
    final isEdit = initial != null;
    final keyCtrl = TextEditingController(text: initial?.key ?? '');
    final nameCtrl = TextEditingController(text: initial?.name ?? '');
    final modelCtrl = TextEditingController(text: initial?.model ?? 'default');
    final descCtrl = TextEditingController(text: initial?.description ?? '');
    final promptCtrl = TextEditingController(text: initial?.systemPrompt ?? '');
    final maxTurnsCtrl = TextEditingController(
      text: (initial?.maxTurns ?? 8).toString(),
    );
    List<String> selectedTools = List<String>.from(initial?.tools ?? const []);

    final isDesktopPlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.macOS);
    final isMobile =
        !isDesktopPlatform || MediaQuery.sizeOf(context).width < 700;

    const codingTools = {
      'fs_read_file',
      'fs_write_file',
      'fs_replace_text',
      'terminal_exec',
      'fs_list_dir',
      'fs_find',
      'fs_move_file',
      'fs_delete_file',
    };

    final availableTools = isMobile
        ? [
            'web_search',
            'fetch',
            ...selectedTools.where(
              (t) =>
                  !codingTools.contains(t) &&
                  t != 'web_search' &&
                  t != 'fetch',
            ),
          ]
        : [
            'fs_read_file',
            'fs_write_file',
            'fs_replace_text',
            'terminal_exec',
            'fs_list_dir',
            'fs_find',
            'web_search',
            'fetch',
          ];

    final llmSettings = ref.read(llmSettingsProvider);
    final availableProfiles = llmSettings.profiles;

    String? selectedProfileValue;
    final currentModel = modelCtrl.text.trim();
    if (currentModel == 'default' || currentModel.isEmpty) {
      selectedProfileValue = 'default';
    } else {
      final match = availableProfiles
          .where(
            (p) =>
                p.model == currentModel ||
                p.name == currentModel ||
                p.id == currentModel,
          )
          .firstOrNull;
      if (match != null) {
        selectedProfileValue =
            match.id;
      } else {
        selectedProfileValue = '__custom__';
      }
    }

    String? selectedTemplateKey;

    Future<void> onSave(BuildContext ctx) async {
      final k = keyCtrl.text.trim();
      if (k.isEmpty) return;

      final def = SubAgentDefinition(
        key: k,
        name: nameCtrl.text.trim(),
        description: descCtrl.text.trim(),
        model: modelCtrl.text.trim().isEmpty
            ? 'default'
            : modelCtrl.text.trim(),
        systemPrompt: promptCtrl.text.trim(),
        tools: selectedTools,
        maxTurns: int.tryParse(maxTurnsCtrl.text.trim()) ?? 8,
      );

      await ref.read(subagentsListProvider.notifier).save(def);
      if (ctx.mounted) Navigator.pop(ctx);
    }

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final formContent = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Template Dropdown
              DropdownButtonFormField<String>(
                initialValue: selectedTemplateKey,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Choose Template / Inbuilt Sub-Agent',
                  prefixIcon: Icon(Icons.auto_awesome, size: 18),
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                selectedItemBuilder: (ctx) => [
                  const Text('Custom Sub-Agent', overflow: TextOverflow.ellipsis),
                  ...SubAgentDefinition.predefined.map(
                    (p) => Text('${p.displayName} (${p.key})', overflow: TextOverflow.ellipsis),
                  ),
                ],
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text(
                      'Custom Sub-Agent',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...SubAgentDefinition.predefined.map(
                    (p) => DropdownMenuItem(
                      value: p.key,
                      child: Text(
                        '${p.displayName} (${p.key})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (val) {
                  setDlgState(() {
                    selectedTemplateKey = val;
                    if (val != null) {
                      final tmpl = SubAgentDefinition.predefined
                          .firstWhere((p) => p.key == val);
                      if (!isEdit) keyCtrl.text = tmpl.key;
                      nameCtrl.text = tmpl.name;
                      descCtrl.text = tmpl.description;
                      promptCtrl.text = tmpl.systemPrompt;
                      maxTurnsCtrl.text = tmpl.maxTurns.toString();
                      selectedTools = isMobile
                          ? List<String>.from(
                              tmpl.tools.where((t) => !codingTools.contains(t)),
                            )
                          : List<String>.from(tmpl.tools);
                      if (isMobile && selectedTools.isEmpty) {
                        selectedTools = ['web_search'];
                      }
                    }
                  });
                },
              ),
              const SizedBox(height: 12),

              if (!isEdit) ...[
                TextFormField(
                  controller: keyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Subagent Key (Identifier)',
                    hintText: 'e.g. unit_tester, git_auditor',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
              ],

              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Display Name',
                  hintText: 'e.g. Automated Unit Test Specialist',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),

              DropdownButtonFormField<String>(
                initialValue: selectedProfileValue,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Assignee (LLM Profile)',
                  prefixIcon: Icon(Icons.psychology_outlined, size: 18),
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                selectedItemBuilder: (ctx) => [
                  const Text('Default (Active Model)', overflow: TextOverflow.ellipsis),
                  ...availableProfiles.map((p) {
                    final dName = p.name.trim().isNotEmpty
                        ? p.name.trim()
                        : (p.model.trim().isNotEmpty ? p.model.trim() : p.id);
                    return Text(dName, overflow: TextOverflow.ellipsis);
                  }),
                  const Text('Custom Model Identifier...', overflow: TextOverflow.ellipsis),
                ],
                items: [
                  const DropdownMenuItem(
                    value: 'default',
                    child: Text(
                      'Default (Active Model)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...availableProfiles
                      .where((p) => p.name.trim().isNotEmpty || p.model.trim().isNotEmpty || p.id.isNotEmpty)
                      .map((p) {
                    final val = p.id;
                    final displayName = p.name.trim().isNotEmpty
                        ? p.name.trim()
                        : (p.model.trim().isNotEmpty ? p.model.trim() : p.id);
                    final modelInfo = p.model.trim().isNotEmpty && p.model.trim() != displayName
                        ? ' (${p.model.trim()})'
                        : '';
                    final provInfo = p.provider != tk_llm.LlmProvider.none
                        ? ' [${p.provider.name}]'
                        : '';
                    return DropdownMenuItem(
                      value: val,
                      child: Text(
                        '$displayName$modelInfo$provInfo',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }),
                  const DropdownMenuItem(
                    value: '__custom__',
                    child: Text(
                      'Custom Model Identifier...',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: (val) {
                  setDlgState(() {
                    selectedProfileValue = val;
                    if (val != null && val != '__custom__') {
                      if (val == 'default') {
                        modelCtrl.text = 'default';
                      } else {
                        final prof = availableProfiles
                            .where((p) => p.id == val)
                            .firstOrNull;
                        if (prof != null) {
                          modelCtrl.text = prof.model.isNotEmpty
                              ? prof.model
                              : prof.name;
                        } else {
                          modelCtrl.text = val;
                        }
                      }
                    }
                  });
                },
              ),
              if (selectedProfileValue == '__custom__') ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Custom Model Name',
                    hintText: 'e.g. gemma-4-31b-it, deepseek-coder',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 12),

              TextFormField(
                controller: maxTurnsCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Max Turns',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText:
                      'Brief summary of what this subagent specializes in',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: promptCtrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'System Prompt / Persona',
                  hintText:
                      'Specialized instructions and constraints for this sub-agent...',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),

              const Text(
                'Allowed Tools (Whitelist):',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: availableTools.map((tool) {
                  final isSel = selectedTools.contains(tool);
                  return FilterChip(
                    label: Text(
                      tool,
                      style: const TextStyle(fontSize: 11),
                    ),
                    selected: isSel,
                    onSelected: (sel) {
                      setDlgState(() {
                        if (sel) {
                          selectedTools.add(tool);
                        } else {
                          selectedTools.remove(tool);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],
          );

          if (isMobile) {
            return Dialog.fullscreen(
              child: Scaffold(
                appBar: AppBar(
                  leading: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                  title: Text(
                    isEdit
                        ? 'Edit Sub-Agent: ${initial.key}'
                        : 'Add Subagent Role',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilledButton(
                        onPressed: () => onSave(ctx),
                        child: Text(isEdit ? 'Save' : 'Add'),
                      ),
                    ),
                  ],
                ),
                body: SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16.0),
                    child: formContent,
                  ),
                ),
              ),
            );
          }

          return AlertDialog(
            title: Text(
              isEdit ? 'Edit Sub-Agent: ${initial.key}' : 'Add Subagent Role',
            ),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: formContent,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => onSave(ctx),
                child: const Text('Save Subagent'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Tab 2: MCP Servers Tab
  // ─────────────────────────────────────────────────────────────

  Widget _buildMcpServersTab(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'CONFIGURED MCP SERVERS',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add_link, size: 24),
              tooltip: 'Add / Catalog MCP',
              onPressed: () => RemoteMcpDialog.show(context, widget.controller),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (widget.controller.servers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24.0),
            child: Center(
              child: Text(
                'No HTTP MCP servers configured.',
                style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
              ),
            ),
          )
        else
          ...widget.controller.servers.map((server) {
            final statusColor = server.isOnline == true
                ? Colors.green
                : (server.isOnline == false ? Colors.red : Colors.grey);
            final statusLabel = server.isOnline == true
                ? 'Online'
                : (server.isOnline == false ? 'Offline' : 'Unknown');
            final apiKeyStatus = (server.apiKey ?? '').trim().isNotEmpty
                ? 'API key configured'
                : 'API key missing';

            return Card(
              margin: const EdgeInsets.symmetric(vertical: 6),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Tooltip(
                          message: 'Server Status: $statusLabel',
                          child: Icon(
                            Icons.circle,
                            size: 10,
                            color: statusColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Transform.scale(
                          scale: 0.8,
                          child: Switch(
                            value: server.enabled,
                            onChanged: (val) =>
                                widget.controller.toggleServer(server.id, val),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.list_alt, size: 20),
                          tooltip: 'Discover Tools',
                          onPressed: () => _discoverServerTools(server),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          tooltip: 'Edit Server',
                          onPressed: () => EditMcpServerDialog.show(
                            context,
                            server,
                            widget.controller,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.wifi_tethering, size: 20),
                          tooltip: 'Test Connection',
                          onPressed: () => _testMcpServerConnection(server),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                            size: 20,
                          ),
                          tooltip: 'Remove',
                          onPressed: () =>
                              widget.controller.removeServer(server.id),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      server.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [
                        if (server.description != null &&
                            server.description!.trim().isNotEmpty)
                          server.description!.trim(),
                        '${server.url}${server.mcpEndpoint}',
                        'Cloud MCP - $statusLabel',
                        apiKeyStatus,
                      ].join('\n'),
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.8,
                        ),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

          // ── Installed GitHub MCP servers ──
          ...() {
            final isServerMode = ref.watch(serverModeProvider).value?.isRemote ?? false;
            final ghServers = _dedupeGithubMcpServers(
              isServerMode
                  ? _remoteGithubMcpServers
                  : GithubMcpLibraryService.instance.activeServers,
            );
            if (ghServers.isEmpty) return <Widget>[];
            return <Widget>[
              const SizedBox(height: 24),
              Row(
                children: [
                  Icon(Icons.hub_outlined, size: 16, color: Colors.teal[400]),
                  const SizedBox(width: 8),
                  const Text(
                    'INSTALLED MCP SERVERS',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2DD4BF),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Community MCP servers installed from the registry.',
                style: TextStyle(fontSize: 12, color: Colors.grey[400]),
              ),
              const SizedBox(height: 8),
              ...ghServers.map((def) {
                final key = 'gh_mcp_${def.id}';
                final isAdded = widget.controller.enabledToolNames.contains(key);
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.hub_outlined, size: 16, color: isAdded ? Colors.teal[400] : Colors.grey),
                            const SizedBox(width: 8),
                            Transform.scale(
                              scale: 0.8,
                              child: Switch(
                                value: isAdded,
                                onChanged: (val) {
                                  setState(() {
                                    widget.controller.toggleToolEnabled(key, val);
                                  });
                                },
                              ),
                            ),
                            const Spacer(),
                            Text(
                              def.isInstalled ? 'Installed' : 'Registry',
                              style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          def.displayName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          def.description,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ];
          }(),

          // ── Global External MCP servers (not already in CONFIGURED MCP SERVERS) ──
          ...() {
            String normUrl(String u) => u
                .trim()
                .toLowerCase()
                .replaceAll(RegExp(r'/+$'), '')
                .replaceAll(RegExp(r'/mcp$'), '');
            final configuredNormUrls = widget.controller.servers
                .map((s) => normUrl(s.url))
                .toSet();
            final configuredNames = widget.controller.servers
                .map((s) => s.name.trim().toLowerCase())
                .where((n) => n.isNotEmpty)
                .toSet();
            final externalServers = ExternalToolsSettingsService
                .instance
                .selectedServers
                .where((server) {
                  final nUrl = normUrl(server.serverUrl);
                  final nName = (server.name ?? '').trim().toLowerCase();
                  return !configuredNormUrls.contains(nUrl) &&
                      (nName.isEmpty || !configuredNames.contains(nName));
                })
                .toList();
            if (externalServers.isEmpty) return <Widget>[];
            final l = L.of(context);
            return <Widget>[
              const SizedBox(height: 24),
              Row(
                children: [
                  Icon(Icons.dns, size: 16, color: Colors.orange[400]),
                  const SizedBox(width: 8),
                  Text(
                    l.externalMcpGlobalTitle,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF97316),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                l.externalMcpGlobalSubtitle,
                style: TextStyle(fontSize: 12, color: Colors.grey[400]),
              ),
              const SizedBox(height: 8),
              ...externalServers.map((server) {
                final existing = widget.controller.servers.where(
                  (s) => s.url == server.serverUrl,
                ).firstOrNull;
                final isEnabled = existing != null && existing.enabled;
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.dns, size: 16, color: isEnabled ? Colors.orange[400] : Colors.grey),
                            const SizedBox(width: 8),
                            Transform.scale(
                              scale: 0.8,
                              child: Switch(
                                value: isEnabled,
                                onChanged: (val) {
                                  setState(() {
                                    if (val) {
                                      if (existing != null) {
                                        widget.controller.toggleServer(existing.id, true);
                                      } else {
                                        widget.controller.addServer(
                                          McpServerConfig(
                                            id: server.serverUrl,
                                            name: server.name ?? 'External MCP',
                                            url: server.serverUrl,
                                            apiKey: server.apiKey,
                                            enabled: true,
                                          ),
                                        );
                                      }
                                    } else {
                                      if (existing != null) {
                                        widget.controller.toggleServer(existing.id, false);
                                      }
                                    }
                                  });
                                },
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.wifi_tethering, size: 20),
                              tooltip: 'Test Connection',
                              onPressed: () {
                                final sc = existing ?? McpServerConfig(
                                  id: server.serverUrl,
                                  name: server.name ?? 'External MCP',
                                  url: server.serverUrl,
                                  apiKey: server.apiKey,
                                  enabled: true,
                                );
                                _testMcpServerConnection(sc);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          server.name ?? server.serverUrl,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          server.serverUrl,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ];
          }(),
      ],
    );
  }

  Widget _buildImageGeneratorConfigRow(ThemeData theme) {
    final cfg = widget.controller.imageGenConfig;
    return Row(
      children: [
        const Icon(Icons.image_outlined, size: 18, color: AppTheme.primaryBlue),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Image Generation Model',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              Text(
                cfg.displayLabel,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _showImageGenConfigDialog,
          icon: const Icon(Icons.tune, size: 15),
          label: const Text('Configure'),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
          ),
        ),
      ],
    );
  }

  Future<void> _showImageGenConfigDialog() async {
    final current = widget.controller.imageGenConfig;
    var preset = current.preset;
    var provider = current.provider;
    final modelCtrl = TextEditingController(text: current.model);
    final baseUrlCtrl = TextEditingController(text: current.baseUrl);
    final apiKeyCtrl = TextEditingController(text: current.apiKey);
    var obscureKey = true;

    void applyPreset(String newPreset) {
      preset = newPreset;
      if (newPreset == 'deepinfra_flux') {
        final p = ImageGenConfig.deepInfraFlux(apiKey: apiKeyCtrl.text);
        provider = p.provider;
        modelCtrl.text = p.model;
        baseUrlCtrl.text = p.baseUrl;
      } else if (newPreset == 'gemini_nano_banana') {
        final p = ImageGenConfig.geminiNanoBanana(apiKey: apiKeyCtrl.text);
        provider = p.provider;
        modelCtrl.text = p.model;
        baseUrlCtrl.text = p.baseUrl;
      } else if (newPreset == 'openai_gpt_image') {
        final p = ImageGenConfig.openAiGptImage(apiKey: apiKeyCtrl.text);
        provider = p.provider;
        modelCtrl.text = p.model;
        baseUrlCtrl.text = p.baseUrl;
      } else if (newPreset == 'custom') {
        if (provider == LlmProvider.none) {
          provider = LlmProvider.openaiCompatible;
        }
      } else {
        provider = LlmProvider.none;
        modelCtrl.clear();
        baseUrlCtrl.clear();
      }
    }

    final saved = await showDialog<ImageGenConfig>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isAuto = preset == 'auto';
          final isCustom = preset == 'custom';
          final needsBaseUrl = !isAuto && provider != LlmProvider.gemini;

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.image_outlined, size: 22),
                SizedBox(width: 8),
                Expanded(child: Text('Image Generator Settings')),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: preset,
                      decoration: const InputDecoration(
                        labelText: 'Preset',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'auto',
                          child: Text('Auto (use active/saved LLM profile)'),
                        ),
                        DropdownMenuItem(
                          value: 'deepinfra_flux',
                          child: Text('DeepInfra FLUX-1-schnell'),
                        ),
                        DropdownMenuItem(
                          value: 'gemini_nano_banana',
                          child: Text('Google Gemini (gemini-2.5-flash-image)'),
                        ),
                        DropdownMenuItem(
                          value: 'openai_gpt_image',
                          child: Text('OpenAI (gpt-image-1)'),
                        ),
                        DropdownMenuItem(
                          value: 'custom',
                          child: Text('Custom OpenAI-Compatible / Gemini'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setDialogState(() => applyPreset(v));
                        }
                      },
                    ),
                    if (!isAuto) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: modelCtrl,
                        readOnly: !isCustom,
                        decoration: const InputDecoration(
                          labelText: 'Image Model ID',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (needsBaseUrl) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: baseUrlCtrl,
                          readOnly: !isCustom,
                          decoration: const InputDecoration(
                            labelText: 'Base URL',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: apiKeyCtrl,
                        obscureText: obscureKey,
                        decoration: InputDecoration(
                          labelText: 'Dedicated API Key (optional)',
                          hintText: 'Leave blank to reuse matching LLM profile key',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureKey ? Icons.visibility_off : Icons.visibility,
                            ),
                            onPressed: () =>
                                setDialogState(() => obscureKey = !obscureKey),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop(
                    ImageGenConfig(
                      preset: preset,
                      provider: provider,
                      baseUrl: baseUrlCtrl.text.trim(),
                      model: modelCtrl.text.trim(),
                      apiKey: apiKeyCtrl.text.trim(),
                    ),
                  );
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    modelCtrl.dispose();
    baseUrlCtrl.dispose();
    apiKeyCtrl.dispose();

    if (saved != null && mounted) {
      await widget.controller.updateImageGenConfig(saved);
      setState(() {});
    }
  }

  Widget _buildGithubTokenConfigRow(ThemeData theme) {
    final ds = DataSourcesSettingsService.instance;
    final configured = ds.isGitHubConfigured;
    return Row(
      children: [
        Icon(
          Icons.vpn_key_outlined,
          size: 18,
          color: configured ? AppTheme.success : AppTheme.warning,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'GitHub API Token (Local Storage)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              Text(
                configured
                    ? (ds.githubDefaultOwner.isNotEmpty
                        ? 'Token saved • Default owner: ${ds.githubDefaultOwner}'
                        : 'Personal Access Token saved locally')
                    : 'Not configured (public read-only access until token is saved)',
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _showGithubTokenDialog,
          icon: const Icon(Icons.key, size: 15),
          label: Text(configured ? 'Edit Token' : 'Set Token'),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
          ),
        ),
      ],
    );
  }

  Future<void> _showGithubTokenDialog() async {
    final ds = DataSourcesSettingsService.instance;
    if (!ds.isLoaded) await ds.load();
    if (!mounted) return;

    final tokenCtrl = TextEditingController(text: ds.githubToken);
    final ownerCtrl = TextEditingController(text: ds.githubDefaultOwner);
    var obscure = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.code, size: 22),
              SizedBox(width: 8),
              Expanded(child: Text('GitHub (Built-in API)')),
            ],
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: tokenCtrl,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'GitHub Personal Access Token',
                    hintText: 'ghp_... or github_pat_...',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.vpn_key),
                    suffixIcon: IconButton(
                      icon: Icon(obscure ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setDialogState(() => obscure = !obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ownerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Default Owner / Org (optional)',
                    hintText: 'e.g. your-github-username',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save Locally'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      await ds.saveGitHub(
        token: tokenCtrl.text,
        defaultOwner: ownerCtrl.text,
      );
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('GitHub API token saved locally.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }

    tokenCtrl.dispose();
    ownerCtrl.dispose();
  }

  Widget _buildSshConfigRow(ThemeData theme) {
    final ds = DataSourcesSettingsService.instance;
    final configured = ds.isSshConfigured;
    return Row(
      children: [
        Icon(
          Icons.terminal,
          size: 18,
          color: configured ? AppTheme.success : AppTheme.warning,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SSH / SFTP Server Connection',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              Text(
                configured
                    ? '${ds.sshUsername}@${ds.sshHost}:${ds.sshPort}'
                        '${ds.sshPrivateKey.isNotEmpty ? ' • PEM key' : ''}'
                    : 'Not configured — set host & credentials for SSH/script tools',
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _showSshConfigDialog,
          icon: const Icon(Icons.dns_outlined, size: 15),
          label: Text(configured ? 'Edit SSH' : 'Configure'),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
          ),
        ),
      ],
    );
  }

  Future<void> _showSshConfigDialog() async {
    final ds = DataSourcesSettingsService.instance;
    if (!ds.isLoaded) await ds.load();
    if (!mounted) return;

    final hostCtrl = TextEditingController(text: ds.sshHost);
    final portCtrl = TextEditingController(text: ds.sshPort.toString());
    final userCtrl = TextEditingController(text: ds.sshUsername);
    final passCtrl = TextEditingController(text: ds.sshPassword);
    var privateKeyContent = ds.sshPrivateKey;
    var obscure = true;
    var testing = false;
    String? testMsg;
    bool? testOk;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.terminal, size: 22),
              SizedBox(width: 8),
              Expanded(child: Text('SSH / SFTP Server')),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: hostCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Hostname / IP',
                            hintText: 'e.g. tealkit.dev',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.dns_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 1,
                        child: TextField(
                          controller: portCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Port',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: userCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Username',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passCtrl,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () =>
                            setDialogState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await FilePicker.pickFiles(
                              type: FileType.any,
                            );
                            if (picked.isNotEmpty) {
                              try {
                                final bytes = await picked.first.readAsBytes();
                                final text = utf8.decode(
                                  bytes,
                                  allowMalformed: true,
                                );
                                if (text.trim().isNotEmpty) {
                                  setDialogState(
                                    () => privateKeyContent = text,
                                  );
                                }
                              } catch (_) {}
                            }
                          },
                          icon: const Icon(Icons.key, size: 16),
                          label: Text(
                            privateKeyContent.isNotEmpty
                                ? 'PEM Key Loaded (Replace)'
                                : 'Load Private Key (PEM)...',
                          ),
                        ),
                      ),
                      if (privateKeyContent.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Clear Private Key',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () =>
                              setDialogState(() => privateKeyContent = ''),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: testing
                        ? null
                        : () async {
                            setDialogState(() {
                              testing = true;
                              testMsg = null;
                              testOk = null;
                            });
                            final res = await SshMcpServer.testConnection(
                              host: hostCtrl.text.trim(),
                              port: int.tryParse(portCtrl.text.trim()) ?? 22,
                              username: userCtrl.text.trim(),
                              password: passCtrl.text,
                              privateKey: privateKeyContent,
                            );
                            if (ctx.mounted) {
                              setDialogState(() {
                                testing = false;
                                testOk = res['success'] == true;
                                testMsg = res['message']?.toString();
                              });
                            }
                          },
                    icon: testing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering, size: 16),
                    label: const Text('Test SSH Connection'),
                  ),
                  if (testMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      testMsg!,
                      style: TextStyle(
                        fontSize: 12,
                        color: testOk == true
                            ? AppTheme.success
                            : AppTheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final host = hostCtrl.text.trim();
      final port = int.tryParse(portCtrl.text.trim()) ?? 22;
      final username = userCtrl.text.trim();
      final password = passCtrl.text;

      await ds.saveSsh(
        host: host,
        port: port,
        username: username,
        password: password,
        privateKey: privateKeyContent,
      );

      final isRemote = ref.read(serverModeProvider).value?.isRemote == true;
      if (isRemote) {
        try {
          final api = ref.read(serverApiClientProvider);
          if (api != null) {
            await api.putDataSourcesSettings({
              'ssh': {
                'host': host,
                'port': port,
                'username': username,
                'password': password,
                'private_key': privateKeyContent,
              },
            });
          }
        } catch (_) {}
      }

      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              host.isNotEmpty
                  ? 'SSH server saved ($username@$host:$port).'
                  : 'SSH server cleared.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }

    hostCtrl.dispose();
    portCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
  }
}

class _FieldCache {
  final String model;
  final String apiKey;
  final String baseUrl;

  const _FieldCache({
    required this.model,
    required this.apiKey,
    required this.baseUrl,
  });
}
