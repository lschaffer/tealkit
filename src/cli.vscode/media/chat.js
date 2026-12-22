(function () {
  const vscode = acquireVsCodeApi();

  // Panels and Navigation Tabs
  const tabBtnChat = document.getElementById('tab-btn-chat');
  const tabBtnLlms = document.getElementById('tab-btn-llms');
  const tabBtnMcp = document.getElementById('tab-btn-mcp');
  const tabBtnWebSearch = document.getElementById('tab-btn-websearch');
  const tabBtnSkills = document.getElementById('tab-btn-skills');
  const tabBtnMemory = document.getElementById('tab-btn-memory');
  const tabBtnServer = document.getElementById('tab-btn-server');
  const tabBtnEnv = document.getElementById('tab-btn-env');

  const panelChat = document.getElementById('panel-chat');
  const panelLlms = document.getElementById('panel-llms');
  const panelMcp = document.getElementById('panel-mcp');
  const panelWebSearch = document.getElementById('panel-websearch');
  const panelSkills = document.getElementById('panel-skills');
  const panelMemory = document.getElementById('panel-memory');
  const panelServer = document.getElementById('panel-server');
  const panelEnv = document.getElementById('panel-env');

  // .env Panel Elements
  const envFilePathEl = document.getElementById('env-file-path');
  const openEnvFileBtn = document.getElementById('open-env-file-btn');
  const envFileEditor = document.getElementById('env-file-editor');
  const btnSaveEnv = document.getElementById('btn-save-env');
  const btnReloadEnv = document.getElementById('btn-reload-env');
  const envSaveStatus = document.getElementById('env-save-status');

  // Chat Elements
  const messagesContainer = document.getElementById('messages');
  const promptInput = document.getElementById('prompt-input');
  const queueBtn = document.getElementById('queue-btn');
  const promptQueueTray = document.getElementById('prompt-queue-tray');
  const sendBtn = document.getElementById('send-btn');
  const clearBtn = document.getElementById('clear-btn');
  const tasksBtn = document.getElementById('tasks-btn');
  const attachFileBtn = document.getElementById('attach-file-btn');
  const atFileBtn = document.getElementById('at-file-btn');
  const attachmentsBar = document.getElementById('attachments-bar');
  const atMentionPopup = document.getElementById('at-mention-popup');
  const gearBtn = document.getElementById('gear-btn');
  const cancelBtn = document.getElementById('cancel-btn');
  const modeSelect = document.getElementById('mode-select');
  const modelSelect = document.getElementById('model-select');
  const effortSelect = document.getElementById('effort-select');
  const engineSelect = document.getElementById('engine-select');
  const attachedSkillsBar = document.getElementById('attached-skills-bar');
  const historyBtnEl = document.getElementById('history-btn');
  const tealkitSettingsSection = document.getElementById('tealkit-settings-section');
  const claudeSettingsSection = document.getElementById('claude-settings-section');
  const claudeCliStatusEl = document.getElementById('claude-cli-status');
  const claudeSaveStatusEl = document.getElementById('claude-save-status');
  const claudeCfgCliPath = document.getElementById('claude-cfg-cli-path');
  const claudeCfgPermMode = document.getElementById('claude-cfg-permission-mode');
  const claudeCfgEffort = document.getElementById('claude-cfg-effort');
  const btnSaveClaudeSettings = document.getElementById('btn-save-claude-settings');
  const btnOpenClaudeSettings = document.getElementById('btn-open-claude-settings');
  const btnClaudeAuthLogin = document.getElementById('btn-claude-auth-login');
  const claudeCfgAddDirs = document.getElementById('claude-cfg-add-dirs');
  const btnClaudeCompact = document.getElementById('btn-claude-compact');
  const btnOpenClaudeMd = document.getElementById('btn-open-claude-md');
  const btnOpenClaudeLocalSettings = document.getElementById('btn-open-claude-local-settings');
  const btnRefreshClaudeRules = document.getElementById('btn-refresh-claude-rules');
  const claudeRuleBucket = document.getElementById('claude-rule-bucket');
  const claudeRuleInput = document.getElementById('claude-rule-input');
  const btnAddClaudeRule = document.getElementById('btn-add-claude-rule');
  const claudeRulesListEl = document.getElementById('claude-rules-list');
  const claudeQuotaBadge = document.getElementById('claude-quota-badge');
  const claudeUsageEmpty = document.getElementById('claude-usage-empty');
  const claudeUsageBars = document.getElementById('claude-usage-bars');
  const claudeQuota5hPct = document.getElementById('claude-quota-5h-pct');
  const claudeQuota5hFill = document.getElementById('claude-quota-5h-fill');
  const claudeQuota5hReset = document.getElementById('claude-quota-5h-reset');
  const claudeQuota7dPct = document.getElementById('claude-quota-7d-pct');
  const claudeQuota7dFill = document.getElementById('claude-quota-7d-fill');
  const claudeQuota7dReset = document.getElementById('claude-quota-7d-reset');
  const claudeBannerEl = document.getElementById('claude-banner');
  const statusBadge = document.getElementById('agent-status-badge');

  let activeEngine = 'tealkit';
  let claudeModelsMeta = {};
  let activeClaudeEffort = '';
  let claudeAvailableState = null;
  let claudeLoggedInState = null;
  let claudeRateLimitState = null;
  let claudeRulesState = { allow: [], ask: [], deny: [] };
  const toolsBadge = document.getElementById('tools-badge');
  const tokensBadge = document.getElementById('tokens-badge');
  const activityBar = document.getElementById('activity-indicator');
  const activityText = document.getElementById('activity-text');
  const attachedSkillsChips = document.getElementById('attached-skills-chips');
  const quickAttachBtn = document.getElementById('quick-attach-btn');

  // LLM Panel Elements
  const llmFilePathEl = document.getElementById('llm-file-path');
  const openLlmFileBtn = document.getElementById('open-llm-file-btn');
  const addLlmBtn = document.getElementById('add-llm-btn');
  const refreshLlmBtn = document.getElementById('refresh-llm-btn');
  const llmListEl = document.getElementById('llm-list');
  const llmModal = document.getElementById('llm-modal');
  const llmModalTitle = document.getElementById('llm-modal-title');
  const llmModalClose = document.getElementById('llm-modal-close');
  const llmModalCancel = document.getElementById('llm-modal-cancel');
  const llmModalSave = document.getElementById('llm-modal-save');
  const llmInputName = document.getElementById('llm-input-name');
  const llmInputProvider = document.getElementById('llm-input-provider');
  const llmInputModel = document.getElementById('llm-input-model');
  const llmInputBaseUrl = document.getElementById('llm-input-baseurl');
  const llmInputApiKey = document.getElementById('llm-input-apikey');
  const llmInputDefault = document.getElementById('llm-input-default');
  const llmInputTemp = document.getElementById('llm-input-temp');
  const llmInputMaxTokens = document.getElementById('llm-input-maxtokens');
  const llmInputContextSize = document.getElementById('llm-input-context-size');
  const llmInputTopP = document.getElementById('llm-input-topp');
  const llmInputTopK = document.getElementById('llm-input-topk');
  const llmInputRepeatPenalty = document.getElementById('llm-input-repeat-penalty');
  const llmInputTimeout = document.getElementById('llm-input-timeout');
  const llmInputIsSlm = document.getElementById('llm-input-isslm');
  const llmInputThinking = document.getElementById('llm-input-thinking');
  const llmInputReasoningEffort = document.getElementById('llm-input-reasoning-effort');
  const llmInputStreaming = document.getElementById('llm-input-streaming');
  const toggleApiKeyVisibility = document.getElementById('toggle-apikey-visibility');
  const llmBtnLoadModels = document.getElementById('llm-btn-load-models');
  const llmModelDatalist = document.getElementById('llm-model-datalist');
  const llmModelsStatus = document.getElementById('llm-models-status');
  const llmBtnTestApi = document.getElementById('llm-btn-test-api');
  const llmTestResult = document.getElementById('llm-test-result');

  function clearLlmFeedback() {
    if (llmModelsStatus) {
      llmModelsStatus.textContent = '';
      llmModelsStatus.className = 'hint-status';
    }
    if (llmTestResult) {
      llmTestResult.textContent = '';
      llmTestResult.className = 'test-result-badge';
    }
  }

  // MCP Panel Elements
  const mcpFilePathEl = document.getElementById('mcp-file-path');
  const openMcpFileBtn = document.getElementById('open-mcp-file-btn');
  const addMcpBtn = document.getElementById('add-mcp-btn');
  const refreshMcpBtn = document.getElementById('refresh-mcp-btn');
  const mcpListEl = document.getElementById('mcp-list');
  const mcpModal = document.getElementById('mcp-modal');
  const mcpModalTitle = document.getElementById('mcp-modal-title');
  const mcpModalClose = document.getElementById('mcp-modal-close');
  const mcpModalCancel = document.getElementById('mcp-modal-cancel');
  const mcpModalSave = document.getElementById('mcp-modal-save');
  const mcpInputName = document.getElementById('mcp-input-name');
  const mcpInputCommand = document.getElementById('mcp-input-command');
  const mcpInputArgs = document.getElementById('mcp-input-args');
  const mcpInputEnv = document.getElementById('mcp-input-env');
  const mcpInputEnabled = document.getElementById('mcp-input-enabled');
  const mcpBtnTest = document.getElementById('mcp-btn-test');
  const mcpModalToolsResult = document.getElementById('mcp-modal-tools-result');
  const preconfiguredToolsListEl = document.getElementById('preconfigured-tools-list');

  // Web Search Panel Elements
  const wsFilePathEl = document.getElementById('ws-file-path');
  const openWsFileBtn = document.getElementById('open-ws-file-btn');
  const wsProviderSelect = document.getElementById('ws-provider');
  const wsApiKeyInput = document.getElementById('ws-api-key');
  const toggleWsApiKeyBtn = document.getElementById('toggle-ws-apikey-visibility');
  const wsMaxResultsInput = document.getElementById('ws-max-results');
  const btnSaveWebSearch = document.getElementById('btn-save-websearch');
  const wsSaveStatus = document.getElementById('ws-save-status');

  // Skills Panel Elements
  const skillsDirPathEl = document.getElementById('skills-dir-path');
  const openSkillsFolderBtn = document.getElementById('open-skills-folder-btn');
  const addSkillBtn = document.getElementById('add-skill-btn');
  const refreshSkillsBtn = document.getElementById('refresh-skills-btn');
  const skillsListEl = document.getElementById('skills-list');
  const skillModal = document.getElementById('skill-modal');
  const skillModalClose = document.getElementById('skill-modal-close');
  const skillModalCancel = document.getElementById('skill-modal-cancel');
  const skillModalSave = document.getElementById('skill-modal-save');
  const skillInputName = document.getElementById('skill-input-name');
  const skillInputDesc = document.getElementById('skill-input-desc');
  const skillInputPrompt = document.getElementById('skill-input-prompt');

  // Memory Archive & Session History Elements
  const historyBtn = document.getElementById('history-btn');
  const newSessionBtn = document.getElementById('new-session-btn');
  const memoryNewSessionBtn = document.getElementById('memory-new-session-btn');
  const refreshSessionsBtn = document.getElementById('refresh-sessions-btn');
  const savedSessionsListEl = document.getElementById('saved-sessions-list');
  const sessionHistoryModal = document.getElementById('session-history-modal');
  const sessionHistoryClose = document.getElementById('session-history-close');
  const sessionHistoryCloseBtn = document.getElementById('session-history-close-btn');
  const modalNewSessionBtn = document.getElementById('modal-new-session-btn');
  const modalRefreshSessionsBtn = document.getElementById('modal-refresh-sessions-btn');
  const sessionHistoryListEl = document.getElementById('session-history-list');
  let explicitSessionLoadRequested = false;

  const archiveNowBtn = document.getElementById('archive-now-btn');
  const refreshMemoryBtn = document.getElementById('refresh-memory-btn');
  const memoryListEl = document.getElementById('memory-list');

  // Server Panel Elements
  const serverConfigPathEl = document.getElementById('server-config-path');
  const openServerFileBtn = document.getElementById('open-server-file-btn');
  const addServerBtn = document.getElementById('add-server-btn');
  const refreshServerBtn = document.getElementById('refresh-server-btn');
  const refreshWorkflowsBtn = document.getElementById('refresh-workflows-btn');
  const serverProfilesListEl = document.getElementById('server-profiles-list');
  const workflowsListEl = document.getElementById('workflows-list');
  const serverModal = document.getElementById('server-modal');
  const serverModalTitle = document.getElementById('server-modal-title');
  const serverModalClose = document.getElementById('server-modal-close');
  const serverModalCancel = document.getElementById('server-modal-cancel');
  const serverModalSave = document.getElementById('server-modal-save');
  const serverInputName = document.getElementById('server-input-name');
  const serverInputUrl = document.getElementById('server-input-url');
  const serverInputApiKey = document.getElementById('server-input-apikey');
  const serverInputActive = document.getElementById('server-input-active');
  const serverBtnTest = document.getElementById('server-btn-test');
  const serverModalTestResult = document.getElementById('server-modal-test-result');

  // Settings Panel Elements
  const tabBtnSettings = document.getElementById('tab-btn-settings');
  const panelSettings = document.getElementById('panel-settings');
  const cliConfigPathEl = document.getElementById('cli-config-path');
  const reloadConfigBtn = document.getElementById('reload-config-btn');
  const openConfigFileBtn = document.getElementById('open-config-file-btn');
  const btnSaveCliSettings = document.getElementById('btn-save-cli-settings');
  const cfgSaveStatus = document.getElementById('cfg-save-status');

  const cfgMaxTurns = document.getElementById('cfg-max-turns');
  const cfgMaxSizeMb = document.getElementById('cfg-max-size-mb');
  const cfgMaxSessionFiles = document.getElementById('cfg-max-session-files');
  const cfgMaxReloadMessages = document.getElementById('cfg-max-reload-messages');
  const cfgMaxToolIterations = document.getElementById('cfg-max-tool-iterations');
  const cfgProgressiveTools = document.getElementById('cfg-progressive-tools');
  const cfgAutoSave = document.getElementById('cfg-auto-save');

  const cfgCompressionThreshold = document.getElementById('cfg-compression-threshold');
  const cfgTerminalShell = document.getElementById('cfg-terminal-shell');
  const cfgTerminalShellHint = document.getElementById('cfg-terminal-shell-hint');
  const cfgSubmitKey = document.getElementById('cfg-submit-key');
  const cfgPlanning = document.getElementById('cfg-planning');
  const cfgCompactTools = document.getElementById('cfg-compact-tools');
  const cfgMultiline = document.getElementById('cfg-multiline');
  const cfgAutoPasteImages = document.getElementById('cfg-auto-paste-images');

  const cfgTempDir = document.getElementById('cfg-temp-dir');
  const btnBrowseTempDir = document.getElementById('btn-browse-temp-dir');
  const cfgWorkspaceWhitelistNote = document.getElementById('cfg-workspace-whitelist-note');
  const cfgAllowedFolderInput = document.getElementById('cfg-allowed-folder-input');
  const btnBrowseAllowedFolder = document.getElementById('btn-browse-allowed-folder');
  const cfgAllowedFolderWrite = document.getElementById('cfg-allowed-folder-write');
  const btnAddAllowedFolder = document.getElementById('btn-add-allowed-folder');
  const cfgAllowedFoldersList = document.getElementById('cfg-allowed-folders-list');
  const cfgOutsideWorkspaceAccess = document.getElementById('cfg-outside-workspace-access');
  let allowedFoldersState = [];

  const cfgPermRead = document.getElementById('cfg-perm-read');
  const cfgPermWrite = document.getElementById('cfg-perm-write');
  const cfgPermDelete = document.getElementById('cfg-perm-delete');
  const cfgPermExecute = document.getElementById('cfg-perm-execute');
  const cfgPermNetwork = document.getElementById('cfg-perm-network');

  const cfgRuleBucket = document.getElementById('cfg-rule-bucket');
  const cfgRuleInput = document.getElementById('cfg-rule-input');
  const btnAddCfgRule = document.getElementById('btn-add-cfg-rule');
  const cfgRulesList = document.getElementById('cfg-rules-list');
  let tealkitRulesState = { allow: [], ask: [], deny: [] };

  const cfgHookEvent = document.getElementById('cfg-hook-event');
  const cfgHookMatcher = document.getElementById('cfg-hook-matcher');
  const cfgHookCommand = document.getElementById('cfg-hook-command');
  const btnAddCfgHook = document.getElementById('btn-add-cfg-hook');
  const cfgHooksList = document.getElementById('cfg-hooks-list');
  let tealkitHooksState = { preToolUse: [], postToolUse: [] };

  const cfgRagEnabled = document.getElementById('cfg-rag-enabled');
  const cfgRagDbPath = document.getElementById('cfg-rag-db-path');
  const cfgRagFolders = document.getElementById('cfg-rag-folders');
  const cfgRagWeb = document.getElementById('cfg-rag-web');
  const cfgRagMaxPages = document.getElementById('cfg-rag-max-pages');
  const cfgRagExtensions = document.getElementById('cfg-rag-extensions');
  const cfgRagChunkSize = document.getElementById('cfg-rag-chunk-size');
  const cfgRagChunkOverlap = document.getElementById('cfg-rag-chunk-overlap');
  const cfgRagEmbedProvider = document.getElementById('cfg-rag-embed-provider');
  const cfgRagEmbedModel = document.getElementById('cfg-rag-embed-model');
  const cfgRagEmbedBaseurl = document.getElementById('cfg-rag-embed-baseurl');
  const cfgRagEmbedGpulayers = document.getElementById('cfg-rag-embed-gpulayers');
  const cfgRagEmbedApikey = document.getElementById('cfg-rag-embed-apikey');
  const cfgRagSearchMode = document.getElementById('cfg-rag-search-mode');
  const cfgRagMaxChunks = document.getElementById('cfg-rag-max-chunks');
  const cfgRagMinScore = document.getElementById('cfg-rag-min-score');

  let editingLlmOriginalName = null;
  let editingLlmIndex = -1;
  let editingMcpOriginalName = null;
  let editingServerOriginalName = null;
  const workflowStateMap = {};
  const knownModelsPricing = {};
  let sessionUsage = {
    prompt: 0,
    completion: 0,
    total: 0,
    costUsd: null,
    rateDescription: '',
  };

  function showWebviewWarning(msg) {
    vscode.postMessage({ type: 'show_warning', message: String(msg || '') });
  }

  function formatCompactTokens(n) {
    const val = Number(n) || 0;
    if (val >= 1000000) return `${(val / 1000000).toFixed(2).replace(/\.?0+$/, '')}M`;
    if (val >= 1000) return `${(val / 1000).toFixed(1).replace(/\.0$/, '')}k`;
    return `${val}`;
  }

  function formatUsdCost(cost) {
    if (cost === null || cost === undefined || Number.isNaN(Number(cost))) return '';
    const v = Number(cost);
    if (v === 0) return '$0.00';
    if (v < 0.0001) return `<$0.0001`;
    if (v < 0.01) return `$${v.toFixed(4)}`;
    return `$${v.toFixed(3)}`;
  }

  function parsePricingPerMillion(pricingStr) {
    if (!pricingStr) return null;
    const s = String(pricingStr).trim();
    if (/^free$/i.test(s)) return { inputPerM: 0, outputPerM: 0 };
    const m = s.match(/\$?\s*([0-9]+(?:\.[0-9]+)?)\s*\/\s*\$?\s*([0-9]+(?:\.[0-9]+)?)/);
    if (!m) return null;
    return { inputPerM: parseFloat(m[1]), outputPerM: parseFloat(m[2]) };
  }

  function updateTokensBadge() {
    if (!tokensBadge) return;
    const total = sessionUsage.total || (sessionUsage.prompt + sessionUsage.completion);
    let cost = sessionUsage.costUsd;
    if ((cost === null || cost === undefined) && total > 0) {
      const profileName = activeSelectedProfile || modelSelect?.value || '';
      const pricingStr = knownModelsPricing[profileName];
      const parsed = parsePricingPerMillion(pricingStr);
      if (parsed) {
        cost = (sessionUsage.prompt / 1000000) * parsed.inputPerM +
               (sessionUsage.completion / 1000000) * parsed.outputPerM;
      }
    }
    const costLabel = (cost !== null && cost !== undefined && total > 0) ? ` • ${formatUsdCost(cost)}` : '';
    tokensBadge.textContent = `${formatCompactTokens(total)} tok${costLabel}`;
    const tooltipLines = [
      `Session Tokens: ${total.toLocaleString()} (in: ${sessionUsage.prompt.toLocaleString()}, out: ${sessionUsage.completion.toLocaleString()})`,
    ];
    if (cost !== null && cost !== undefined) {
      tooltipLines.push(`Estimated Cost: ${formatUsdCost(cost)}${sessionUsage.rateDescription ? ` (${sessionUsage.rateDescription})` : ''}`);
    } else {
      tooltipLines.push('Estimated Cost: n/a (no pricing available for active model)');
    }
    tokensBadge.title = tooltipLines.join('\n');
  }

  function resetSessionUsage() {
    sessionUsage = { prompt: 0, completion: 0, total: 0, costUsd: null, rateDescription: '' };
    updateTokensBadge();
  }


  let currentAssistantBubble = null;
  let activeTurnTodoCard = null;
  let isGenerating = false;
  let stagedAttachments = [];
  let atMentionState = { open: false, startIdx: -1, query: '', items: [], activeIdx: 0, timer: null, reqSeq: 0 };
  let diffCounter = 0;
  let activeLlmFilePath = '';
  let activeMcpFilePath = '';
  let activeSkillsDirPath = '';
  let activeServerFilePath = '';
  let currentActiveSkills = [];
  let activeSelectedProfile = '';
  function updateRagModeOption(isRagConfigured) {
    if (!modeSelect) return;
    const ragOpt = modeSelect.querySelector('option[value="rag"]');
    if (!ragOpt) return;
    ragOpt.disabled = !isRagConfigured;
    ragOpt.textContent = isRagConfigured ? '📚 RAG' : '📚 RAG (Not Configured)';
    if (!isRagConfigured && modeSelect.value === 'rag') {
      modeSelect.value = 'code';
    }
  }

  // Signal ready to request models and status
  vscode.postMessage({ type: 'ready_request' });

  // Tab Switching Function
  window.switchTab = function (tabName) {
    const tabs = [tabBtnChat, tabBtnLlms, tabBtnMcp, tabBtnWebSearch, tabBtnSkills, tabBtnMemory, tabBtnServer, tabBtnSettings, tabBtnEnv];
    const panels = [panelChat, panelLlms, panelMcp, panelWebSearch, panelSkills, panelMemory, panelServer, panelSettings, panelEnv];

    tabs.forEach((b) => b && b.classList.remove('active'));
    panels.forEach((p) => p && p.classList.add('hidden'));

    if (tabName === 'chat' && tabBtnChat && panelChat) {
      tabBtnChat.classList.add('active');
      panelChat.classList.remove('hidden');
    } else if (tabName === 'llms' && tabBtnLlms && panelLlms) {
      tabBtnLlms.classList.add('active');
      panelLlms.classList.remove('hidden');
      vscode.postMessage({ type: 'get_llm_config' });
    } else if (tabName === 'mcp' && tabBtnMcp && panelMcp) {
      tabBtnMcp.classList.add('active');
      panelMcp.classList.remove('hidden');
      vscode.postMessage({ type: 'get_mcp_config' });
    } else if (tabName === 'websearch' && tabBtnWebSearch && panelWebSearch) {
      tabBtnWebSearch.classList.add('active');
      panelWebSearch.classList.remove('hidden');
      vscode.postMessage({ type: 'get_web_search_config' });
    } else if (tabName === 'skills' && tabBtnSkills && panelSkills) {
      tabBtnSkills.classList.add('active');
      panelSkills.classList.remove('hidden');
      vscode.postMessage({ type: 'get_skills' });
    } else if (tabName === 'memory' && tabBtnMemory && panelMemory) {
      tabBtnMemory.classList.add('active');
      panelMemory.classList.remove('hidden');
      vscode.postMessage({ type: 'list_sessions' });
      vscode.postMessage({ type: 'get_memory_archives' });
    } else if (tabName === 'server' && tabBtnServer && panelServer) {
      tabBtnServer.classList.add('active');
      panelServer.classList.remove('hidden');
      vscode.postMessage({ type: 'get_server_config' });
    } else if (tabName === 'settings' && tabBtnSettings && panelSettings) {
      tabBtnSettings.classList.add('active');
      panelSettings.classList.remove('hidden');
      if (activeEngine === 'claude') {
        vscode.postMessage({ type: 'get_claude_rules' });
      } else {
        vscode.postMessage({ type: 'get_cli_config' });
      }
    } else if (tabName === 'env' && tabBtnEnv && panelEnv) {
      tabBtnEnv.classList.add('active');
      panelEnv.classList.remove('hidden');
      vscode.postMessage({ type: 'get_env_file' });
    }
  };

  if (tabBtnEnv) tabBtnEnv.addEventListener('click', () => window.switchTab('env'));
  if (openEnvFileBtn) {
    openEnvFileBtn.addEventListener('click', () => {
      const fp = envFilePathEl ? envFilePathEl.textContent.trim() : '';
      if (fp && !fp.startsWith('...')) {
        vscode.postMessage({ type: 'open_file', filePath: fp });
      }
    });
  }
  if (btnReloadEnv) {
    btnReloadEnv.addEventListener('click', () => {
      if (envSaveStatus) {
        envSaveStatus.textContent = '🔄 Reloading .env...';
        envSaveStatus.className = 'hint-status loading';
      }
      vscode.postMessage({ type: 'get_env_file' });
    });
  }
  if (btnSaveEnv && envFileEditor) {
    btnSaveEnv.addEventListener('click', () => {
      if (envSaveStatus) {
        envSaveStatus.textContent = '💾 Saving .env...';
        envSaveStatus.className = 'hint-status loading';
      }
      vscode.postMessage({ type: 'save_env_file', content: envFileEditor.value });
    });
  }

  if (tabBtnChat) tabBtnChat.addEventListener('click', () => window.switchTab('chat'));
  if (tabBtnLlms) tabBtnLlms.addEventListener('click', () => window.switchTab('llms'));
  if (tabBtnMcp) tabBtnMcp.addEventListener('click', () => window.switchTab('mcp'));
  if (tabBtnWebSearch) tabBtnWebSearch.addEventListener('click', () => window.switchTab('websearch'));
  if (tabBtnSkills) tabBtnSkills.addEventListener('click', () => window.switchTab('skills'));

  if (openWsFileBtn) {
    openWsFileBtn.addEventListener('click', () => {
      vscode.postMessage({ type: 'open_web_search_file' });
    });
  }

  if (toggleWsApiKeyBtn && wsApiKeyInput) {
    toggleWsApiKeyBtn.addEventListener('click', () => {
      wsApiKeyInput.type = wsApiKeyInput.type === 'password' ? 'text' : 'password';
    });
  }

  if (btnSaveWebSearch) {
    btnSaveWebSearch.addEventListener('click', () => {
      if (wsSaveStatus) {
        wsSaveStatus.textContent = '💾 Saving web_search.yaml...';
        wsSaveStatus.className = 'hint-status loading';
      }
      vscode.postMessage({
        type: 'save_web_search_config',
        config: {
          provider: wsProviderSelect ? wsProviderSelect.value : 'duckduckgo',
          apiKey: wsApiKeyInput ? wsApiKeyInput.value.trim() : '',
          maxResults: wsMaxResultsInput ? parseInt(wsMaxResultsInput.value, 10) || 15 : 15,
        },
      });
    });
  }

  function populateWebSearchForm(data) {
    if (!data) return;
    if (wsFilePathEl && data.filePath) {
      wsFilePathEl.textContent = data.filePath;
      wsFilePathEl.title = data.filePath;
    }
    if (wsProviderSelect && data.provider) {
      wsProviderSelect.value = data.provider;
    }
    if (wsApiKeyInput && typeof data.apiKey === 'string') {
      wsApiKeyInput.value = data.apiKey;
    }
    if (wsMaxResultsInput && typeof data.maxResults === 'number') {
      wsMaxResultsInput.value = String(data.maxResults);
    }
    if (wsSaveStatus && data.savedAt) {
      wsSaveStatus.textContent = `✔ Saved to web_search.yaml at ${data.savedAt}`;
      wsSaveStatus.className = 'hint-status success';
    }
  }
  if (tabBtnMemory) tabBtnMemory.addEventListener('click', () => window.switchTab('memory'));
  if (tabBtnServer) tabBtnServer.addEventListener('click', () => window.switchTab('server'));

  if (tabBtnSettings) tabBtnSettings.addEventListener('click', () => window.switchTab('settings'));

  if (openConfigFileBtn) {
    openConfigFileBtn.addEventListener('click', () => {
      vscode.postMessage({ type: 'open_config_file' });
    });
  }

  if (reloadConfigBtn) {
    reloadConfigBtn.addEventListener('click', () => {
      if (cfgSaveStatus) {
        cfgSaveStatus.textContent = '🔄 Reloading config.yaml...';
        cfgSaveStatus.className = 'hint-status loading';
      }
      vscode.postMessage({ type: 'get_cli_config' });
    });
  }

  function renderAllowedFoldersList() {
    if (!cfgAllowedFoldersList) return;
    if (!Array.isArray(allowedFoldersState) || allowedFoldersState.length === 0) {
      cfgAllowedFoldersList.innerHTML = '<div class="field-hint">No additional folders configured. Only the active workspace and temp directory are whitelisted.</div>';
      return;
    }
    cfgAllowedFoldersList.innerHTML = allowedFoldersState
      .map((f, idx) => `
        <div class="allowed-folder-row">
          <span class="allowed-folder-icon">📁</span>
          <code class="allowed-folder-path" title="${escapeHtml(f.path)}">${escapeHtml(f.path)}</code>
          <label class="allowed-folder-write-label" title="Allow creating/editing files in this folder">
            <input type="checkbox" class="allowed-folder-write-toggle" data-idx="${idx}" ${f.allowWrite ? 'checked' : ''} />
            <span>Write</span>
          </label>
          <button type="button" class="claude-rule-del allowed-folder-del" data-idx="${idx}" title="Remove folder">✕</button>
        </div>
      `)
      .join('');

    cfgAllowedFoldersList.querySelectorAll('.allowed-folder-write-toggle').forEach((cb) => {
      cb.addEventListener('change', (e) => {
        const idx = Number(cb.getAttribute('data-idx'));
        if (!Number.isNaN(idx) && allowedFoldersState[idx]) {
          allowedFoldersState[idx].allowWrite = !!e.target.checked;
          const config = collectCliSettingsFromForm();
          vscode.postMessage({ type: 'save_cli_config', config, silent: true });
        }
      });
    });

    cfgAllowedFoldersList.querySelectorAll('.allowed-folder-del').forEach((btn) => {
      btn.addEventListener('click', () => {
        const idx = Number(btn.getAttribute('data-idx'));
        if (!Number.isNaN(idx) && allowedFoldersState[idx]) {
          allowedFoldersState.splice(idx, 1);
          renderAllowedFoldersList();
          const config = collectCliSettingsFromForm();
          vscode.postMessage({ type: 'save_cli_config', config, silent: true });
        }
      });
    });
  }

  function addAllowedFolderFromInput() {
    const rawPath = (cfgAllowedFolderInput?.value || '').trim();
    if (!rawPath) return;
    const allowWrite = !!cfgAllowedFolderWrite?.checked;
    const norm = rawPath.toLowerCase().replace(/[\\/]+$/, '');
    const existing = allowedFoldersState.find((f) => String(f.path || '').toLowerCase().replace(/[\\/]+$/, '') === norm);
    if (existing) {
      existing.allowWrite = allowWrite;
    } else {
      allowedFoldersState.push({ path: rawPath, allowWrite });
    }
    if (cfgAllowedFolderInput) cfgAllowedFolderInput.value = '';
    if (cfgAllowedFolderWrite) cfgAllowedFolderWrite.checked = false;
    renderAllowedFoldersList();
    const config = collectCliSettingsFromForm();
    vscode.postMessage({ type: 'save_cli_config', config, silent: true });
  }

  if (btnAddAllowedFolder) {
    btnAddAllowedFolder.addEventListener('click', addAllowedFolderFromInput);
  }
  if (cfgAllowedFolderInput) {
    cfgAllowedFolderInput.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        addAllowedFolderFromInput();
      }
    });
  }
  if (btnBrowseTempDir) {
    btnBrowseTempDir.addEventListener('click', () => {
      vscode.postMessage({ type: 'pick_folder', target: 'temp_dir', initialPath: (cfgTempDir?.value || '').trim() });
    });
  }
  if (btnBrowseAllowedFolder) {
    btnBrowseAllowedFolder.addEventListener('click', () => {
      vscode.postMessage({ type: 'pick_folder', target: 'allowed_folder', initialPath: (cfgAllowedFolderInput?.value || '').trim() });
    });
  }

  function renderTealKitRulesList() {
    if (!cfgRulesList) return;
    const sections = [
      { key: 'allow', label: 'Allow', cls: 'rule-allow' },
      { key: 'ask', label: 'Ask', cls: 'rule-ask' },
      { key: 'deny', label: 'Deny', cls: 'rule-deny' },
    ];
    let total = 0;
    let html = '';
    sections.forEach((sec) => {
      const items = Array.isArray(tealkitRulesState[sec.key]) ? tealkitRulesState[sec.key] : [];
      total += items.length;
      if (items.length === 0) return;
      html += `<div class="claude-rule-group-title">${sec.label} (${items.length})</div>`;
      items.forEach((rule, idx) => {
        html += `
          <div class="claude-rule-row">
            <span class="claude-rule-badge ${sec.cls}">${sec.label}</span>
            <code class="claude-rule-text" title="${escapeHtml(rule)}">${escapeHtml(rule)}</code>
            <button type="button" class="claude-rule-del cfg-rule-del" data-bucket="${sec.key}" data-idx="${idx}" title="Remove rule">✕</button>
          </div>
        `;
      });
    });
    if (total === 0) {
      cfgRulesList.innerHTML = '<div class="field-hint">No granular permission rules configured.</div>';
      return;
    }
    cfgRulesList.innerHTML = html;
    cfgRulesList.querySelectorAll('.cfg-rule-del').forEach((btn) => {
      btn.addEventListener('click', () => {
        const bucket = btn.getAttribute('data-bucket');
        const idx = Number(btn.getAttribute('data-idx'));
        if (bucket && Array.isArray(tealkitRulesState[bucket]) && !Number.isNaN(idx)) {
          tealkitRulesState[bucket].splice(idx, 1);
          renderTealKitRulesList();
          const config = collectCliSettingsFromForm();
          vscode.postMessage({ type: 'save_cli_config', config, silent: true });
        }
      });
    });
  }

  function addTealKitRuleFromInput() {
    const val = (cfgRuleInput?.value || '').trim();
    const bucket = cfgRuleBucket ? cfgRuleBucket.value : 'allow';
    if (!val) return;
    if (!Array.isArray(tealkitRulesState[bucket])) tealkitRulesState[bucket] = [];
    if (!tealkitRulesState[bucket].includes(val)) {
      tealkitRulesState[bucket].push(val);
    }
    if (cfgRuleInput) cfgRuleInput.value = '';
    renderTealKitRulesList();
    const config = collectCliSettingsFromForm();
    vscode.postMessage({ type: 'save_cli_config', config, silent: true });
  }

  if (btnAddCfgRule) btnAddCfgRule.addEventListener('click', addTealKitRuleFromInput);
  if (cfgRuleInput) {
    cfgRuleInput.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        addTealKitRuleFromInput();
      }
    });
  }

  function renderTealKitHooksList() {
    if (!cfgHooksList) return;
    const sections = [
      { key: 'preToolUse', label: 'PreToolUse', cls: 'rule-ask' },
      { key: 'postToolUse', label: 'PostToolUse', cls: 'rule-allow' },
    ];
    let total = 0;
    let html = '';
    sections.forEach((sec) => {
      const items = Array.isArray(tealkitHooksState[sec.key]) ? tealkitHooksState[sec.key] : [];
      total += items.length;
      if (items.length === 0) return;
      html += `<div class="claude-rule-group-title">${sec.label} (${items.length})</div>`;
      items.forEach((hk, idx) => {
        const label = `${hk.matcher || '*'} → ${hk.command}`;
        html += `
          <div class="claude-rule-row">
            <span class="claude-rule-badge ${sec.cls}">${sec.label}</span>
            <code class="claude-rule-text" title="${escapeHtml(label)}">${escapeHtml(label)}</code>
            <button type="button" class="claude-rule-del cfg-hook-del" data-event="${sec.key}" data-idx="${idx}" title="Remove hook">✕</button>
          </div>
        `;
      });
    });
    if (total === 0) {
      cfgHooksList.innerHTML = '<div class="field-hint">No lifecycle hooks configured.</div>';
      return;
    }
    cfgHooksList.innerHTML = html;
    cfgHooksList.querySelectorAll('.cfg-hook-del').forEach((btn) => {
      btn.addEventListener('click', () => {
        const evKey = btn.getAttribute('data-event');
        const idx = Number(btn.getAttribute('data-idx'));
        if (evKey && Array.isArray(tealkitHooksState[evKey]) && !Number.isNaN(idx)) {
          tealkitHooksState[evKey].splice(idx, 1);
          renderTealKitHooksList();
          const config = collectCliSettingsFromForm();
          vscode.postMessage({ type: 'save_cli_config', config, silent: true });
        }
      });
    });
  }

  function addTealKitHookFromInput() {
    const evKey = cfgHookEvent ? cfgHookEvent.value : 'postToolUse';
    const matcher = (cfgHookMatcher?.value || '').trim() || '*';
    const command = (cfgHookCommand?.value || '').trim();
    if (!command) return;
    if (!Array.isArray(tealkitHooksState[evKey])) tealkitHooksState[evKey] = [];
    tealkitHooksState[evKey].push({ matcher, command, timeoutSeconds: 30 });
    if (cfgHookCommand) cfgHookCommand.value = '';
    renderTealKitHooksList();
    const config = collectCliSettingsFromForm();
    vscode.postMessage({ type: 'save_cli_config', config, silent: true });
  }

  if (btnAddCfgHook) btnAddCfgHook.addEventListener('click', addTealKitHookFromInput);
  if (cfgHookCommand) {
    cfgHookCommand.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        addTealKitHookFromInput();
      }
    });
  }

  function collectCliSettingsFromForm() {
    const folders = (cfgRagFolders?.value || '')
      .split(/\r?\n/)
      .map((s) => s.trim())
      .filter(Boolean);
    const web = (cfgRagWeb?.value || '')
      .split(/\r?\n/)
      .map((s) => s.trim())
      .filter(Boolean);
    const fileExtensions = (cfgRagExtensions?.value || '.txt, .md, .pdf, .docx, .csv, .json')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);

    return {
      multiline: !!cfgMultiline?.checked,
      submitKey: cfgSubmitKey?.value || 'enter',
      autoPasteImages: !!cfgAutoPasteImages?.checked,
      planning: !!cfgPlanning?.checked,
      compressionThreshold: parseInt(cfgCompressionThreshold?.value || '4000', 10),
      maxToolIterations: parseInt(cfgMaxToolIterations?.value || '100', 10),
      progressiveTools: cfgProgressiveTools?.value || 'auto',
      terminalShell: (cfgTerminalShell?.value || '').trim(),
      tempDir: (cfgTempDir?.value || '').trim(),
      outsideWorkspaceAccess: cfgOutsideWorkspaceAccess?.value || 'ask',
      allowedFolders: allowedFoldersState.map((f) => ({ path: String(f.path || '').trim(), allowWrite: !!f.allowWrite })).filter((f) => f.path),
      permissionRules: {
        allow: Array.isArray(tealkitRulesState.allow) ? tealkitRulesState.allow.slice() : [],
        ask: Array.isArray(tealkitRulesState.ask) ? tealkitRulesState.ask.slice() : [],
        deny: Array.isArray(tealkitRulesState.deny) ? tealkitRulesState.deny.slice() : [],
      },
      hooks: {
        preToolUse: Array.isArray(tealkitHooksState.preToolUse) ? tealkitHooksState.preToolUse.slice() : [],
        postToolUse: Array.isArray(tealkitHooksState.postToolUse) ? tealkitHooksState.postToolUse.slice() : [],
      },
      compactTools: !!cfgCompactTools?.checked,
      maxTurns: parseInt(cfgMaxTurns?.value || '500', 10),
      maxSizeMb: parseInt(cfgMaxSizeMb?.value || '10', 10),
      maxSessionFiles: Math.min(100, Math.max(1, parseInt(cfgMaxSessionFiles?.value || '10', 10) || 10)),
      maxReloadMessages: Math.min(500, Math.max(10, parseInt(cfgMaxReloadMessages?.value || '100', 10) || 100)),
      autoSave: !!cfgAutoSave?.checked,
      permissions: {
        autoApproveRead: !!cfgPermRead?.checked,
        autoApproveWrite: !!cfgPermWrite?.checked,
        autoApproveDelete: !!cfgPermDelete?.checked,
        autoApproveExecute: !!cfgPermExecute?.checked,
        autoApproveNetwork: !!cfgPermNetwork?.checked,
      },
      rag: {
        enabled: !!cfgRagEnabled?.checked,
        databasePath: (cfgRagDbPath?.value || 'rag_index.db').trim(),
        folders,
        web,
        maxPages: parseInt(cfgRagMaxPages?.value || '50', 10),
        fileExtensions,
        chunkSize: parseInt(cfgRagChunkSize?.value || '1000', 10),
        chunkOverlap: parseInt(cfgRagChunkOverlap?.value || '150', 10),
        embeddingProvider: cfgRagEmbedProvider?.value || 'embedded',
        embeddingModel: (cfgRagEmbedModel?.value || '').trim(),
        embeddingBaseUrl: (cfgRagEmbedBaseurl?.value || '').trim(),
        embeddingGpuLayers: parseInt(cfgRagEmbedGpulayers?.value || '0', 10),
        embeddingApiKey: (cfgRagEmbedApikey?.value || '').trim(),
        searchMode: cfgRagSearchMode?.value || 'hybrid',
        maxChunks: parseInt(cfgRagMaxChunks?.value || '5', 10),
        minScore: parseFloat(cfgRagMinScore?.value || '0.15'),
      },
    };
  }

  function populateCliSettingsForm(data) {
    if (cliConfigPathEl && data.configPath) {
      cliConfigPathEl.textContent = data.configPath;
      cliConfigPathEl.title = data.configPath;
    }
    if (cfgMultiline && typeof data.multiline === 'boolean') cfgMultiline.checked = data.multiline;
    if (cfgSubmitKey && data.submitKey) cfgSubmitKey.value = data.submitKey;
    if (cfgAutoPasteImages && typeof data.autoPasteImages === 'boolean') cfgAutoPasteImages.checked = data.autoPasteImages;

    if (cfgPlanning && typeof data.planning === 'boolean') cfgPlanning.checked = data.planning;
    if (cfgCompressionThreshold && typeof data.compressionThreshold === 'number') cfgCompressionThreshold.value = data.compressionThreshold;
    if (cfgMaxToolIterations && typeof data.maxToolIterations === 'number') cfgMaxToolIterations.value = data.maxToolIterations;
    if (cfgProgressiveTools && data.progressiveTools) cfgProgressiveTools.value = data.progressiveTools;
    if (cfgTerminalShell && typeof data.terminalShell === 'string') cfgTerminalShell.value = data.terminalShell;
    if (cfgTerminalShellHint && typeof data.gitBashDetected === 'boolean') {
      cfgTerminalShellHint.innerHTML = data.gitBashDetected
        ? '✓ <strong>Git Bash detected on Windows</strong> — used automatically when set to <code>git-bash</code> or <code>auto</code>.'
        : 'On Windows, <code>auto</code> uses <code>git-bash</code> if detected in PATH, otherwise falls back to <code>powershell</code>.';
    }
    if (cfgTempDir && typeof data.tempDir === 'string') cfgTempDir.value = data.tempDir;
    if (cfgOutsideWorkspaceAccess && typeof data.outsideWorkspaceAccess === 'string') {
      cfgOutsideWorkspaceAccess.value = data.outsideWorkspaceAccess;
    }
    if (Array.isArray(data.allowedFolders)) {
      allowedFoldersState = data.allowedFolders
        .map((f) => ({ path: String(f?.path || '').trim(), allowWrite: !!f?.allowWrite }))
        .filter((f) => f.path);
      renderAllowedFoldersList();
    }
    if (data.permissionRules && typeof data.permissionRules === 'object') {
      tealkitRulesState = {
        allow: Array.isArray(data.permissionRules.allow) ? data.permissionRules.allow.slice() : [],
        ask: Array.isArray(data.permissionRules.ask) ? data.permissionRules.ask.slice() : [],
        deny: Array.isArray(data.permissionRules.deny) ? data.permissionRules.deny.slice() : [],
      };
      renderTealKitRulesList();
    }
    if (data.hooks && typeof data.hooks === 'object') {
      tealkitHooksState = {
        preToolUse: Array.isArray(data.hooks.preToolUse) ? data.hooks.preToolUse.slice() : [],
        postToolUse: Array.isArray(data.hooks.postToolUse) ? data.hooks.postToolUse.slice() : [],
      };
      renderTealKitHooksList();
    }
    if (cfgWorkspaceWhitelistNote) {
      const ws = data.workspaceDir ? `<code>${escapeHtml(data.workspaceDir)}</code>` : 'Active Project Workspace';
      const td = data.tempDir ? `<code>${escapeHtml(data.tempDir)}</code>` : 'Temporary Directory';
      cfgWorkspaceWhitelistNote.innerHTML = `🛡 ${ws} and ${td} are always whitelisted with Read &amp; Write permissions.`;
    }
    if (cfgCompactTools && typeof data.compactTools === 'boolean') cfgCompactTools.checked = data.compactTools;

    if (cfgMaxTurns && typeof data.maxTurns === 'number') cfgMaxTurns.value = data.maxTurns;
    if (cfgMaxSizeMb && typeof data.maxSizeMb === 'number') cfgMaxSizeMb.value = data.maxSizeMb;
    if (cfgMaxSessionFiles && typeof data.maxSessionFiles === 'number') cfgMaxSessionFiles.value = data.maxSessionFiles;
    if (cfgMaxReloadMessages && typeof data.maxReloadMessages === 'number') cfgMaxReloadMessages.value = data.maxReloadMessages;
    if (cfgAutoSave && typeof data.autoSave === 'boolean') cfgAutoSave.checked = data.autoSave;

    if (data.permissions) {
      if (cfgPermRead && typeof data.permissions.autoApproveRead === 'boolean') cfgPermRead.checked = data.permissions.autoApproveRead;
      if (cfgPermWrite && typeof data.permissions.autoApproveWrite === 'boolean') cfgPermWrite.checked = data.permissions.autoApproveWrite;
      if (cfgPermDelete && typeof data.permissions.autoApproveDelete === 'boolean') cfgPermDelete.checked = data.permissions.autoApproveDelete;
      if (cfgPermExecute && typeof data.permissions.autoApproveExecute === 'boolean') cfgPermExecute.checked = data.permissions.autoApproveExecute;
      if (cfgPermNetwork && typeof data.permissions.autoApproveNetwork === 'boolean') cfgPermNetwork.checked = data.permissions.autoApproveNetwork;
    }

    if (data.rag) {
      const r = data.rag;
      if (cfgRagEnabled && typeof r.enabled === 'boolean') cfgRagEnabled.checked = r.enabled;
      if (cfgRagDbPath && r.databasePath !== undefined) cfgRagDbPath.value = r.databasePath;
      if (cfgRagFolders && Array.isArray(r.folders)) cfgRagFolders.value = r.folders.join('\n');
      if (cfgRagWeb && Array.isArray(r.web)) cfgRagWeb.value = r.web.join('\n');
      if (cfgRagMaxPages && typeof r.maxPages === 'number') cfgRagMaxPages.value = r.maxPages;
      if (cfgRagExtensions && Array.isArray(r.fileExtensions)) cfgRagExtensions.value = r.fileExtensions.join(', ');
      if (cfgRagChunkSize && typeof r.chunkSize === 'number') cfgRagChunkSize.value = r.chunkSize;
      if (cfgRagChunkOverlap && typeof r.chunkOverlap === 'number') cfgRagChunkOverlap.value = r.chunkOverlap;
      if (cfgRagEmbedProvider && r.embeddingProvider) cfgRagEmbedProvider.value = r.embeddingProvider;
      if (cfgRagEmbedModel && r.embeddingModel !== undefined) cfgRagEmbedModel.value = r.embeddingModel;
      if (cfgRagEmbedBaseurl && r.embeddingBaseUrl !== undefined) cfgRagEmbedBaseurl.value = r.embeddingBaseUrl;
      if (cfgRagEmbedGpulayers && typeof r.embeddingGpuLayers === 'number') cfgRagEmbedGpulayers.value = r.embeddingGpuLayers;
      if (cfgRagEmbedApikey && r.embeddingApiKey !== undefined) cfgRagEmbedApikey.value = r.embeddingApiKey;
      if (cfgRagSearchMode && r.searchMode) cfgRagSearchMode.value = r.searchMode;
      if (cfgRagMaxChunks && typeof r.maxChunks === 'number') cfgRagMaxChunks.value = r.maxChunks;
      if (cfgRagMinScore && typeof r.minScore === 'number') cfgRagMinScore.value = r.minScore;
      const isRagOk = !!r.enabled && ((Array.isArray(r.folders) && r.folders.length > 0) || (Array.isArray(r.web) && r.web.length > 0));
      updateRagModeOption(isRagOk);
    }

    if (cfgSaveStatus) {
      cfgSaveStatus.textContent = data.savedAt
        ? `✔ Saved to config.yaml & reloaded (${data.savedAt})`
        : '✔ Synchronized with config.yaml';
      cfgSaveStatus.className = 'hint-status success';
    }
  }

  // Auto-save whenever any TealKit CLI setting input/checkbox/select changes in #tealkit-settings-section
  if (tealkitSettingsSection) {
    const excludedIds = new Set([
      'cfg-allowed-folder-input',
      'cfg-allowed-folder-write',
      'cfg-rule-bucket',
      'cfg-rule-input',
      'cfg-hook-event',
      'cfg-hook-matcher',
      'cfg-hook-command',
    ]);
    const allSettingInputs = tealkitSettingsSection.querySelectorAll('input, select, textarea');
    allSettingInputs.forEach((el) => {
      if (excludedIds.has(el.id)) return;
      el.addEventListener('change', () => {
        const config = collectCliSettingsFromForm();
        vscode.postMessage({ type: 'save_cli_config', config, silent: true });
      });
    });
  }

  if (btnSaveCliSettings) {
    btnSaveCliSettings.addEventListener('click', () => {
      const config = collectCliSettingsFromForm();
      vscode.postMessage({ type: 'save_cli_config', config, silent: false });
      btnSaveCliSettings.textContent = '✓ Saved & Synced!';
      setTimeout(() => {
        if (btnSaveCliSettings) btnSaveCliSettings.textContent = '💾 Save & Sync Settings';
      }, 2000);
    });
  }


  // Quick attach button in Chat tab
  if (quickAttachBtn) {
    quickAttachBtn.addEventListener('click', () => {
      window.switchTab('skills');
    });
  }

  // Restart Agent Button
  const restartAgentBtn = document.getElementById('restart-agent-btn');
  if (restartAgentBtn) {
    restartAgentBtn.addEventListener('click', () => {
      statusBadge.textContent = 'Restarting...';
      statusBadge.className = 'badge';
      vscode.postMessage({ type: 'restart_agent' });
    });
  }

  // Gear Button: switch directly to LLM Settings tab
  if (gearBtn) {
    gearBtn.addEventListener('click', () => {
      window.switchTab('llms');
    });
  }

  // --- Chat Event Listeners ---
  if (queueBtn) {
    queueBtn.addEventListener('click', () => {
      submitPrompt();
    });
  }

  sendBtn.addEventListener('click', () => {
    if (isGenerating) {
      cancelledActiveTurn = true;
      vscode.postMessage({ type: 'cancel' });
      setActivity(false);
      return;
    }
    submitPrompt();
  });

  if (promptInput) {
    promptInput.addEventListener('input', () => {
      updateQueueButtonEnabled();
    });
  }

  function addStagedAttachments(newItems) {
    if (!Array.isArray(newItems) || newItems.length === 0) return;
    newItems.forEach((item) => {
      if (!item) return;
      const key = item.path || item.relativePath || item.name || item.previewDataUrl;
      if (key && stagedAttachments.some((a) => (a.path || a.relativePath || a.name || a.previewDataUrl) === key)) {
        return;
      }
      stagedAttachments.push({
        id: 'att_' + Date.now() + '_' + Math.random().toString(36).slice(2, 7),
        name: item.name || 'attachment',
        path: item.path || '',
        relativePath: item.relativePath || item.path || item.name || '',
        isImage: !!item.isImage,
        mimeType: item.mimeType || 'application/octet-stream',
        sizeBytes: item.sizeBytes || 0,
        previewDataUrl: item.previewDataUrl || item.dataUrl || '',
      });
    });
    renderAttachmentsBar();
  }

  function renderAttachmentsBar() {
    if (!attachmentsBar) return;
    if (stagedAttachments.length === 0) {
      attachmentsBar.innerHTML = '';
      attachmentsBar.classList.add('hidden');
      updateQueueButtonEnabled();
      return;
    }
    attachmentsBar.classList.remove('hidden');
    attachmentsBar.innerHTML = '';
    updateQueueButtonEnabled();
    stagedAttachments.forEach((att, idx) => {
      const chip = document.createElement('div');
      chip.className = 'att-chip';
      chip.title = att.path || att.relativePath || att.name;
      if (att.isImage && att.previewDataUrl) {
        chip.innerHTML = `<img class="att-thumb" src="${att.previewDataUrl}" alt="" /><span class="att-name">${escapeHtml(att.name)}</span>`;
      } else {
        const icon = att.isImage ? '🖼️' : '📄';
        chip.innerHTML = `<span>${icon}</span><span class="att-name">${escapeHtml(att.relativePath || att.name)}</span>`;
      }
      const rmBtn = document.createElement('button');
      rmBtn.className = 'att-remove';
      rmBtn.type = 'button';
      rmBtn.title = 'Remove attachment';
      rmBtn.textContent = '×';
      rmBtn.addEventListener('click', () => {
        stagedAttachments.splice(idx, 1);
        renderAttachmentsBar();
      });
      chip.appendChild(rmBtn);
      attachmentsBar.appendChild(chip);
    });
  }

  function hideAtMentionPopup() {
    atMentionState.open = false;
    atMentionState.items = [];
    atMentionState.activeIdx = 0;
    if (atMentionPopup) {
      atMentionPopup.classList.add('hidden');
      atMentionPopup.innerHTML = '';
    }
  }

  function renderAtMentionPopup() {
    if (!atMentionPopup) return;
    const items = atMentionState.items;
    if (!atMentionState.open) {
      atMentionPopup.classList.add('hidden');
      return;
    }
    atMentionPopup.classList.remove('hidden');
    if (items.length === 0) {
      atMentionPopup.innerHTML = `<div class="at-mention-header"><span>Workspace Files (@${escapeHtml(atMentionState.query)})</span><span>Esc to close</span></div><div class="at-mention-item"><em>No matching workspace files — keep typing path manually</em></div>`;
      return;
    }
    let html = `<div class="at-mention-header"><span>Workspace Files (${items.length})</span><span>↑↓ Enter / Click</span></div>`;
    items.forEach((item, idx) => {
      const activeCls = idx === atMentionState.activeIdx ? ' active' : '';
      const icon = item.isImage ? '🖼️' : '📄';
      html += `<div class="at-mention-item${activeCls}" data-idx="${idx}"><span>${icon}</span><span class="at-mention-path" title="${escapeHtml(item.relativePath)}">${escapeHtml(item.relativePath)}</span></div>`;
    });
    atMentionPopup.innerHTML = html;
    atMentionPopup.querySelectorAll('.at-mention-item[data-idx]').forEach((el) => {
      el.addEventListener('mousedown', (ev) => {
        ev.preventDefault();
        const i = Number(el.getAttribute('data-idx'));
        if (!Number.isNaN(i) && atMentionState.items[i]) {
          selectAtMentionItem(atMentionState.items[i]);
        }
      });
    });
  }

  function selectAtMentionItem(item) {
    const val = promptInput.value;
    const cursor = promptInput.selectionStart ?? val.length;
    const before = val.slice(0, atMentionState.startIdx);
    const after = val.slice(cursor);
    const insertion = `@${item.relativePath} `;
    promptInput.value = before + insertion + after;
    const newPos = before.length + insertion.length;
    promptInput.setSelectionRange(newPos, newPos);
    addStagedAttachments([item]);
    hideAtMentionPopup();
    promptInput.focus();
  }

  function checkAtMentionTrigger() {
    const val = promptInput.value;
    const cursor = promptInput.selectionStart ?? val.length;
    const beforeCursor = val.slice(0, cursor);
    const match = beforeCursor.match(/(^|\s)@([^\s@]*)$/);
    if (!match) {
      hideAtMentionPopup();
      return;
    }
    const query = match[2] || '';
    const startIdx = beforeCursor.length - query.length - 1;
    atMentionState.open = true;
    atMentionState.startIdx = startIdx;
    atMentionState.query = query;
    if (atMentionState.timer) clearTimeout(atMentionState.timer);
    atMentionState.timer = setTimeout(() => {
      const reqId = ++atMentionState.reqSeq;
      vscode.postMessage({ type: 'search_workspace_files', requestId: reqId, query });
    }, 100);
  }

  if (attachFileBtn) {
    attachFileBtn.addEventListener('click', () => {
      vscode.postMessage({ type: 'pick_attachments' });
    });
  }

  if (atFileBtn) {
    atFileBtn.addEventListener('click', () => {
      const val = promptInput.value;
      const pos = promptInput.selectionStart ?? val.length;
      const needSpace = pos > 0 && !/\s$/.test(val.slice(0, pos));
      const ins = (needSpace ? ' ' : '') + '@';
      promptInput.value = val.slice(0, pos) + ins + val.slice(pos);
      const nextPos = pos + ins.length;
      promptInput.setSelectionRange(nextPos, nextPos);
      promptInput.focus();
      checkAtMentionTrigger();
    });
  }

  promptInput.addEventListener('input', checkAtMentionTrigger);

  promptInput.addEventListener('paste', (e) => {
    const dt = e.clipboardData;
    if (dt) {
      const pastedFiles = [];
      if (dt.items && dt.items.length > 0) {
        for (let i = 0; i < dt.items.length; i++) {
          const it = dt.items[i];
          if (it.kind === 'file') {
            const f = it.getAsFile();
            if (f) pastedFiles.push(f);
          }
        }
      } else if (dt.files && dt.files.length > 0) {
        for (let i = 0; i < dt.files.length; i++) {
          pastedFiles.push(dt.files[i]);
        }
      }

      if (pastedFiles.length > 0) {
        e.preventDefault();
        pastedFiles.forEach((f) => {
          const isImg = (f.type && f.type.startsWith('image/')) || /\.(png|jpe?g|webp|gif|bmp)$/i.test(f.name || '');
          const reader = new FileReader();
          reader.onload = () => {
            addStagedAttachments([{
              name: f.name || `pasted_${Date.now()}.png`,
              relativePath: f.name || `pasted_${Date.now()}.png`,
              isImage: isImg,
              mimeType: f.type || (isImg ? 'image/png' : 'application/octet-stream'),
              sizeBytes: f.size || 0,
              previewDataUrl: typeof reader.result === 'string' ? reader.result : '',
            }]);
          };
          reader.readAsDataURL(f);
        });
        return;
      }

      const plainText = dt.getData('text/plain');
      if (!plainText) {
        // On Windows/VS Code webview, Explorer-copied files or OS clipboard images may omit clipboardData text/files.
        vscode.postMessage({ type: 'paste_from_clipboard' });
      }
    } else {
      vscode.postMessage({ type: 'paste_from_clipboard' });
    }
  });

  promptInput.addEventListener('keydown', (e) => {
    if (atMentionState.open && atMentionState.items.length > 0) {
      if (e.key === 'ArrowDown') {
        e.preventDefault();
        atMentionState.activeIdx = (atMentionState.activeIdx + 1) % atMentionState.items.length;
        renderAtMentionPopup();
        return;
      }
      if (e.key === 'ArrowUp') {
        e.preventDefault();
        atMentionState.activeIdx = (atMentionState.activeIdx - 1 + atMentionState.items.length) % atMentionState.items.length;
        renderAtMentionPopup();
        return;
      }
      if (e.key === 'Tab' || (e.key === 'Enter' && !e.ctrlKey && !e.metaKey)) {
        e.preventDefault();
        selectAtMentionItem(atMentionState.items[atMentionState.activeIdx]);
        return;
      }
      if (e.key === 'Escape') {
        e.preventDefault();
        hideAtMentionPopup();
        return;
      }
    } else if (atMentionState.open && e.key === 'Escape') {
      e.preventDefault();
      hideAtMentionPopup();
      return;
    }

    if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) {
      e.preventDefault();
      submitPrompt();
    }
  });

  clearBtn.addEventListener('click', () => {
    promptQueue = [];
    renderPromptQueueTray();
    vscode.postMessage({ type: 'clear' });
    messagesContainer.innerHTML = '';
    currentAssistantBubble = null;
  });

  function startNewChatSession() {
    promptQueue = [];
    renderPromptQueueTray();
    vscode.postMessage({ type: 'new_session' });
    messagesContainer.innerHTML = '';
    currentAssistantBubble = null;
    setActivity(false);
    if (sessionHistoryModal) sessionHistoryModal.classList.add('hidden');
    window.switchTab('chat');
  }

  if (newSessionBtn) {
    newSessionBtn.addEventListener('click', startNewChatSession);
  }
  if (memoryNewSessionBtn) {
    memoryNewSessionBtn.addEventListener('click', startNewChatSession);
  }
  if (modalNewSessionBtn) {
    modalNewSessionBtn.addEventListener('click', startNewChatSession);
  }

  if (historyBtn) {
    historyBtn.addEventListener('click', () => {
      if (sessionHistoryModal) {
        sessionHistoryModal.classList.remove('hidden');
      }
      vscode.postMessage({ type: 'list_sessions' });
    });
  }
  if (sessionHistoryClose) {
    sessionHistoryClose.addEventListener('click', () => sessionHistoryModal.classList.add('hidden'));
  }
  if (sessionHistoryCloseBtn) {
    sessionHistoryCloseBtn.addEventListener('click', () => sessionHistoryModal.classList.add('hidden'));
  }
  if (refreshSessionsBtn) {
    refreshSessionsBtn.addEventListener('click', () => vscode.postMessage({ type: 'list_sessions' }));
  }
  if (modalRefreshSessionsBtn) {
    modalRefreshSessionsBtn.addEventListener('click', () => vscode.postMessage({ type: 'list_sessions' }));
  }

  function renderRestoredSessionMessages(messages, isTurnActive, forceReplace) {
    if (!Array.isArray(messages)) return;
    const hasExistingMessages = messagesContainer.querySelectorAll('.message, .tool-card').length > 0;
    if (hasExistingMessages && !forceReplace) {
      if (isTurnActive && !isGenerating) {
        setActivity(true, 'Agent is processing...');
      }
      return;
    }

    if (messages.length === 0 && !forceReplace) {
      return;
    }

    messagesContainer.innerHTML = '';
    currentAssistantBubble = null;

    messages.forEach((m) => {
      const role = m.role || '';
      const content = m.content || '';
      if (role === 'user') {
        if (content) {
          appendUserMessage(content);
          currentAssistantBubble = null;
        }
      } else if (role === 'tool') {
        renderToolCard({
          tool: m.toolName || 'tool',
          output: content,
        });
        currentAssistantBubble = null;
      } else if (role === 'assistant') {
        if (Array.isArray(m.toolCalls) && m.toolCalls.length > 0 && !content) {
          // Tool call invocation turn; tool result cards follow
        } else if (content) {
          currentAssistantBubble = null;
          const bubble = getOrCreateAssistantBubble();
          bubble.innerHTML = formatSimpleMarkdown(content);
          currentAssistantBubble = null;
        }
      }
    });

    if (isTurnActive) {
      setActivity(true, 'Agent is processing...');
    } else {
      setActivity(false);
    }
    scrollToBottom();
  }

  function renderSessionsIntoContainer(container, sessions, activeSessionId) {
    if (!container) return;
    if (!sessions || sessions.length === 0) {
      container.innerHTML = '<div class="empty-state">No saved chat sessions found in .tealkit/sessions yet. Sessions are saved automatically after each prompt turn.</div>';
      return;
    }
    container.innerHTML = '';
    sessions.forEach((s) => {
      const isAct = s.isActive || (activeSessionId && s.id === activeSessionId);
      const card = document.createElement('div');
      card.className = `config-card ${isAct ? 'is-default' : ''}`;
      const rawTime = s.updatedAt || s.createdAt || '';
      const d = new Date(rawTime);
      const timeStr = isNaN(d.getTime()) ? rawTime : d.toLocaleString();
      const title = s.title || s.id || 'Chat Session';
      const turns = s.turnCount || s.messageCount || 0;

      card.innerHTML = `
        <div class="card-title-row">
          <div class="card-title-left">
            <span class="card-name">💬 ${escapeHtml(title)}</span>
            ${isAct ? '<span class="card-badge default">ACTIVE</span>' : ''}
            <span class="card-badge">${turns} turns</span>
          </div>
        </div>
        <div class="card-details">
          <div class="card-row"><span class="card-label">Updated:</span><span class="card-val">${escapeHtml(timeStr)}</span></div>
          <div class="card-row"><span class="card-label">File:</span><span class="card-val">${escapeHtml(s.fileName || s.id || '')}</span></div>
        </div>
        <div class="card-actions">
          <button class="card-action-btn clone-btn load-session-btn" data-path="${escapeHtml(s.path)}">▶ Load / Continue</button>
          <button class="card-action-btn open-session-btn" data-path="${escapeHtml(s.path)}">📄 Open JSON</button>
          <button class="card-action-btn delete delete-session-btn" data-path="${escapeHtml(s.path)}">🗑 Delete</button>
        </div>
      `;

      card.querySelector('.load-session-btn').addEventListener('click', () => {
        explicitSessionLoadRequested = true;
        vscode.postMessage({ type: 'load_session', path: s.path });
        if (sessionHistoryModal) sessionHistoryModal.classList.add('hidden');
        window.switchTab('chat');
      });

      card.querySelector('.open-session-btn').addEventListener('click', () => {
        vscode.postMessage({ type: 'open_file', filePath: s.path });
      });

      card.querySelector('.delete-session-btn').addEventListener('click', () => {
        vscode.postMessage({ type: 'delete_session', path: s.path, title });
      });

      container.appendChild(card);
    });
  }

  function renderSavedSessionsList(sessions, activeSessionId) {
    renderSessionsIntoContainer(sessionHistoryListEl, sessions, activeSessionId);
    renderSessionsIntoContainer(savedSessionsListEl, sessions, activeSessionId);
  }

  tasksBtn.addEventListener('click', () => {
    vscode.postMessage({ type: 'open_tasks' });
  });

  cancelBtn.addEventListener('click', () => {
    cancelledActiveTurn = true;
    vscode.postMessage({ type: 'cancel' });
    setActivity(false);
  });

  modeSelect.addEventListener('change', (e) => {
    vscode.postMessage({ type: 'set_mode', mode: e.target.value });
  });

  function updateEffortDropdownForModel(modelId) {
    if (!effortSelect) return;
    if (activeEngine !== 'claude') {
      effortSelect.classList.add('hidden');
      return;
    }
    const meta = claudeModelsMeta[modelId];
    if (meta && meta.supportsEffort === false) {
      effortSelect.classList.add('hidden');
      return;
    }
    const levels = (meta && Array.isArray(meta.supportedEffortLevels) && meta.supportedEffortLevels.length > 0)
      ? meta.supportedEffortLevels
      : ['low', 'medium', 'high', 'max'];
    effortSelect.innerHTML = '';
    const defOpt = document.createElement('option');
    defOpt.value = '';
    defOpt.textContent = 'Effort: Default';
    effortSelect.appendChild(defOpt);
    levels.forEach((lvl) => {
      const opt = document.createElement('option');
      opt.value = lvl;
      opt.textContent = `Effort: ${lvl}`;
      if (activeClaudeEffort === lvl) opt.selected = true;
      effortSelect.appendChild(opt);
    });
    if (!levels.includes(activeClaudeEffort)) {
      effortSelect.value = '';
    }
    effortSelect.classList.remove('hidden');
  }

  function renderClaudeBanner() {
    if (!claudeBannerEl) return;
    if (activeEngine !== 'claude') {
      claudeBannerEl.classList.add('hidden');
      claudeBannerEl.innerHTML = '';
      return;
    }
    if (claudeAvailableState === false) {
      claudeBannerEl.className = 'claude-status-banner error';
      claudeBannerEl.innerHTML = `
        <div><strong>⚠️ Claude Code CLI not found</strong> — Install with <code>npm install -g @anthropic-ai/claude-code</code>, run <code>claude auth login</code>, or set the executable path in Settings.</div>
        <div class="claude-banner-actions">
          <button type="button" class="primary-btn-sm" onclick="window.claudeInstallCli()">⬇ Install Claude CLI</button>
          <button type="button" class="mini-btn" onclick="window.switchTab('settings')">⚙ Claude Settings</button>
          <button type="button" class="mini-btn" onclick="vscodeRestartAgent()">🔄 Retry</button>
          <button type="button" class="mini-btn" onclick="window.switchEngineFromBanner('tealkit')">← Switch to TealKit</button>
        </div>
      `;
      updateStatusBadge('error', 'CLI Not Found');
      return;
    }
    if (claudeLoggedInState === false) {
      claudeBannerEl.className = 'claude-status-banner';
      claudeBannerEl.innerHTML = `
        <div><strong>🔑 Claude Code CLI is not signed in.</strong> Claude Desktop sign-in is separate from the <code>claude</code> CLI — sign in once via <code>claude auth login</code>, then click Reconnect.</div>
        <div class="claude-banner-actions">
          <button type="button" class="primary-btn-sm" onclick="window.claudeAuthLogin()">🔑 Sign in (claude auth login)</button>
          <button type="button" class="mini-btn" onclick="vscodeRestartAgent()">🔄 Reconnect</button>
          <button type="button" class="mini-btn" onclick="window.switchEngineFromBanner('tealkit')">← Switch to TealKit</button>
        </div>
      `;
      updateStatusBadge('error', 'Login Required');
      return;
    }
    claudeBannerEl.classList.add('hidden');
    claudeBannerEl.innerHTML = '';
  }

  window.claudeAuthLogin = function () {
    vscode.postMessage({ type: 'claude_auth_login' });
  };

  window.claudeInstallCli = function () {
    vscode.postMessage({ type: 'claude_install_cli' });
  };

  window.switchEngineFromBanner = function (target) {
    if (engineSelect) engineSelect.value = target;
    activeSelectedProfile = '';
    applyEngineUi(target);
    updateStatusBadge('connecting', 'Connecting...');
    vscode.postMessage({ type: 'switch_engine', engine: target });
  };

  function formatResetTime(epochSec, includeDay) {
    if (!epochSec || typeof epochSec !== 'number') return '';
    const d = new Date(epochSec * 1000);
    if (Number.isNaN(d.getTime())) return '';
    const timeStr = d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    if (!includeDay) return timeStr;
    const dayStr = d.toLocaleDateString([], { weekday: 'short' });
    return `${dayStr} ${timeStr}`;
  }

  function renderClaudeQuotaUi() {
    const rl = claudeRateLimitState;
    const isClaude = activeEngine === 'claude';
    if (claudeQuotaBadge) {
      if (!isClaude || !rl || (!rl.fiveHour && !rl.sevenDay)) {
        claudeQuotaBadge.classList.add('hidden');
      } else {
        const fhPct = rl.fiveHour ? Math.round(Math.max(0, Math.min(1, rl.fiveHour.utilization)) * 100) : null;
        const sdPct = rl.sevenDay ? Math.round(Math.max(0, Math.min(1, rl.sevenDay.utilization)) * 100) : null;
        const fhReset = rl.fiveHour?.resetsAt ? formatResetTime(rl.fiveHour.resetsAt, false) : '';
        const sdReset = rl.sevenDay?.resetsAt ? formatResetTime(rl.sevenDay.resetsAt, true) : '';

        if (fhPct !== null) {
          claudeQuotaBadge.textContent = `⚡ 5h: ${fhPct}%${fhReset ? ` · ${fhReset}` : ''}`;
        } else if (sdPct !== null) {
          claudeQuotaBadge.textContent = `⚡ 7d: ${sdPct}%`;
        }
        claudeQuotaBadge.className = 'badge-mini quota-badge';
        if ((fhPct ?? 0) >= 90 || (sdPct ?? 0) >= 90) claudeQuotaBadge.classList.add('quota-danger');
        else if ((fhPct ?? 0) >= 70 || (sdPct ?? 0) >= 70) claudeQuotaBadge.classList.add('quota-warn');

        const tips = ['Claude Code Quota Usage (click for details):'];
        if (fhPct !== null) tips.push(`• 5-Hour Window: ${fhPct}%${fhReset ? ` (resets ${fhReset})` : ''}`);
        if (sdPct !== null) tips.push(`• 7-Day Window: ${sdPct}%${sdReset ? ` (resets ${sdReset})` : ''}`);
        claudeQuotaBadge.title = tips.join('\n');
      }
    }

    if (claudeUsageEmpty && claudeUsageBars) {
      if (!rl || (!rl.fiveHour && !rl.sevenDay)) {
        claudeUsageEmpty.classList.remove('hidden');
        claudeUsageBars.classList.add('hidden');
      } else {
        claudeUsageEmpty.classList.add('hidden');
        claudeUsageBars.classList.remove('hidden');
        const fhPct = rl.fiveHour ? Math.round(Math.max(0, Math.min(1, rl.fiveHour.utilization)) * 100) : 0;
        const sdPct = rl.sevenDay ? Math.round(Math.max(0, Math.min(1, rl.sevenDay.utilization)) * 100) : 0;
        const fhReset = rl.fiveHour?.resetsAt ? formatResetTime(rl.fiveHour.resetsAt, false) : '';
        const sdReset = rl.sevenDay?.resetsAt ? formatResetTime(rl.sevenDay.resetsAt, true) : '';
        if (claudeQuota5hPct) claudeQuota5hPct.textContent = `${fhPct}%`;
        if (claudeQuota5hFill) {
          claudeQuota5hFill.style.width = `${fhPct}%`;
          claudeQuota5hFill.className = `quota-bar-fill${fhPct >= 90 ? ' danger' : fhPct >= 70 ? ' warn' : ''}`;
        }
        if (claudeQuota5hReset) claudeQuota5hReset.textContent = fhReset ? `Resets at ${fhReset}` : '';
        if (claudeQuota7dPct) claudeQuota7dPct.textContent = `${sdPct}%`;
        if (claudeQuota7dFill) {
          claudeQuota7dFill.style.width = `${sdPct}%`;
          claudeQuota7dFill.className = `quota-bar-fill${sdPct >= 90 ? ' danger' : sdPct >= 70 ? ' warn' : ''}`;
        }
        if (claudeQuota7dReset) claudeQuota7dReset.textContent = sdReset ? `Resets ${sdReset}` : '';
      }
    }
  }

  function renderClaudeRulesList() {
    if (!claudeRulesListEl) return;
    const sections = [
      { key: 'allow', label: 'Allow', cls: 'rule-allow' },
      { key: 'ask', label: 'Ask', cls: 'rule-ask' },
      { key: 'deny', label: 'Deny', cls: 'rule-deny' },
    ];
    let total = 0;
    let html = '';
    sections.forEach((sec) => {
      const items = Array.isArray(claudeRulesState[sec.key]) ? claudeRulesState[sec.key] : [];
      total += items.length;
      if (items.length === 0) return;
      html += `<div class="claude-rule-group-title">${sec.label} (${items.length})</div>`;
      items.forEach((rule, idx) => {
        html += `
          <div class="claude-rule-row">
            <span class="claude-rule-badge ${sec.cls}">${sec.label}</span>
            <code class="claude-rule-text" title="${escapeHtml(rule)}">${escapeHtml(rule)}</code>
            <button type="button" class="claude-rule-del" data-bucket="${sec.key}" data-idx="${idx}" title="Remove rule">✕</button>
          </div>
        `;
      });
    });
    if (total === 0) {
      claudeRulesListEl.innerHTML = '<div class="field-hint">No project permission rules yet in <code>.claude/settings.local.json</code>.</div>';
      return;
    }
    claudeRulesListEl.innerHTML = html;
    claudeRulesListEl.querySelectorAll('.claude-rule-del').forEach((btn) => {
      btn.addEventListener('click', () => {
        const bucket = btn.getAttribute('data-bucket');
        const idx = Number(btn.getAttribute('data-idx'));
        if (bucket && Array.isArray(claudeRulesState[bucket]) && !Number.isNaN(idx)) {
          claudeRulesState[bucket].splice(idx, 1);
          vscode.postMessage({
            type: 'save_claude_rules',
            allow: claudeRulesState.allow,
            ask: claudeRulesState.ask,
            deny: claudeRulesState.deny,
          });
        }
      });
    });
  }

  if (claudeQuotaBadge) {
    claudeQuotaBadge.addEventListener('click', () => {
      if (activeEngine === 'claude') window.switchTab('settings');
    });
  }

  if (btnClaudeCompact) {
    btnClaudeCompact.addEventListener('click', () => {
      window.switchTab('chat');
      window.sendQuickPrompt('/compact');
    });
  }

  if (btnOpenClaudeMd) {
    btnOpenClaudeMd.addEventListener('click', () => {
      vscode.postMessage({ type: 'open_claude_md' });
    });
  }

  if (btnOpenClaudeLocalSettings) {
    btnOpenClaudeLocalSettings.addEventListener('click', () => {
      vscode.postMessage({ type: 'open_claude_local_settings' });
    });
  }

  if (btnRefreshClaudeRules) {
    btnRefreshClaudeRules.addEventListener('click', () => {
      vscode.postMessage({ type: 'get_claude_rules' });
    });
  }

  function addClaudeRuleFromInput() {
    const val = claudeRuleInput ? claudeRuleInput.value.trim() : '';
    const bucket = claudeRuleBucket ? claudeRuleBucket.value : 'allow';
    if (!val) return;
    if (!Array.isArray(claudeRulesState[bucket])) claudeRulesState[bucket] = [];
    if (!claudeRulesState[bucket].includes(val)) {
      claudeRulesState[bucket].push(val);
    }
    if (claudeRuleInput) claudeRuleInput.value = '';
    vscode.postMessage({
      type: 'save_claude_rules',
      allow: claudeRulesState.allow,
      ask: claudeRulesState.ask,
      deny: claudeRulesState.deny,
    });
  }

  if (btnAddClaudeRule) {
    btnAddClaudeRule.addEventListener('click', addClaudeRuleFromInput);
  }
  if (claudeRuleInput) {
    claudeRuleInput.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        addClaudeRuleFromInput();
      }
    });
  }

  function applyEngineUi(engine, payload) {
    activeEngine = engine === 'claude' ? 'claude' : 'tealkit';
    if (engineSelect && engineSelect.value !== activeEngine) {
      engineSelect.value = activeEngine;
    }
    const isClaude = activeEngine === 'claude';

    // Hide TealKit-only tabs in Claude Code mode
    const tealkitOnlyTabs = [tabBtnLlms, tabBtnMcp, tabBtnWebSearch, tabBtnSkills, tabBtnMemory, tabBtnServer, tabBtnEnv];
    tealkitOnlyTabs.forEach((btn) => {
      if (!btn) return;
      if (isClaude) btn.classList.add('hidden');
      else btn.classList.remove('hidden');
    });

    // If user is currently on a hidden tab, switch to Chat
    if (isClaude) {
      const activeTab = document.querySelector('.tab-btn.active');
      if (activeTab && activeTab.classList.contains('hidden')) {
        window.switchTab('chat');
      }
    }

    if (attachedSkillsBar) attachedSkillsBar.classList.toggle('hidden', isClaude);
    // Keep Session History button visible in BOTH TealKit and Claude Code modes
    if (historyBtnEl) {
      historyBtnEl.classList.remove('hidden');
      historyBtnEl.title = isClaude
        ? 'Claude Session History (~/.claude/projects) — Resume past Claude sessions'
        : 'Session History (Load / Continue saved sessions)';
    }
    const historyTitleEl = sessionHistoryModal?.querySelector('.modal-header h3');
    if (historyTitleEl) {
      historyTitleEl.textContent = isClaude
        ? '🕒 Claude Session History (~/.claude/projects)'
        : '🕒 Session History (.tealkit/sessions)';
    }
    if (tealkitSettingsSection) tealkitSettingsSection.classList.toggle('hidden', isClaude);
    if (claudeSettingsSection) claudeSettingsSection.classList.toggle('hidden', !isClaude);

    // Hide RAG mode option in Claude Code mode
    if (modeSelect) {
      const ragOpt = modeSelect.querySelector('option[value="rag"]');
      if (ragOpt) ragOpt.hidden = isClaude;
      if (isClaude && modeSelect.value === 'rag') modeSelect.value = 'ask';
    }

    if (promptInput) {
      promptInput.placeholder = isClaude
        ? 'Ask Claude Code, type @ for files, /compact, or Ctrl+V to paste image... (Ctrl+Enter to send)'
        : 'Ask TealKit, type @ for files, Ctrl+V to paste image, or /plan... (Ctrl+Enter to send)';
    }

    if (payload) {
      if (typeof payload.claudeAvailable === 'boolean') {
        claudeAvailableState = payload.claudeAvailable;
      }
      if (typeof payload.claudeLoggedIn === 'boolean') {
        claudeLoggedInState = payload.claudeLoggedIn;
      }
      if (payload.claudeRateLimit) {
        claudeRateLimitState = payload.claudeRateLimit;
      }
      if (payload.claudeConfig) {
        activeClaudeEffort = payload.claudeConfig.effort || '';
        if (claudeCfgCliPath) claudeCfgCliPath.value = payload.claudeConfig.cliPath || '';
        if (claudeCfgPermMode) claudeCfgPermMode.value = payload.claudeConfig.permissionMode || 'default';
        if (claudeCfgEffort) claudeCfgEffort.value = activeClaudeEffort;
        if (claudeCfgAddDirs) {
          const dirs = Array.isArray(payload.claudeConfig.additionalDirs) ? payload.claudeConfig.additionalDirs : [];
          claudeCfgAddDirs.value = dirs.join('\n');
        }
        const claudeCfgShareMcpEl = document.getElementById('claude-cfg-share-mcp');
        if (claudeCfgShareMcpEl && typeof payload.claudeConfig.shareTealKitMcp === 'boolean') {
          claudeCfgShareMcpEl.checked = payload.claudeConfig.shareTealKitMcp;
        }
        const claudeCfgAutoContEl = document.getElementById('claude-cfg-auto-continue-bg');
        if (claudeCfgAutoContEl) {
          claudeCfgAutoContEl.checked = payload.claudeConfig.autoContinueBackgroundTasks !== false;
        }
      }
      if (claudeCliStatusEl) {
        if (payload.claudeAvailable) {
          const ver = payload.claudeVersion ? ` (${payload.claudeVersion})` : '';
          const authTag = claudeLoggedInState === false ? ' • ⚠ Not signed in' : '';
          claudeCliStatusEl.textContent = `✓ Found: ${payload.claudePath || 'claude'}${ver}${authTag}`;
        } else {
          claudeCliStatusEl.textContent = '⚠ Not found on PATH — install @anthropic-ai/claude-code & run claude auth login';
        }
      }
    }

    if (isClaude) {
      updateEffortDropdownForModel(modelSelect ? modelSelect.value : '');
    } else {
      if (effortSelect) effortSelect.classList.add('hidden');
      updateActiveBackgroundTasks([]);
    }
    renderClaudeBanner();
    renderClaudeQuotaUi();
  }

  if (engineSelect) {
    engineSelect.addEventListener('change', (e) => {
      const target = e.target.value === 'claude' ? 'claude' : 'tealkit';
      activeSelectedProfile = '';
      if (modelSelect) {
        modelSelect.innerHTML = `<option value="">${target === 'claude' ? '(Loading Claude models...)' : '(Loading models...)'}</option>`;
      }
      if (target === 'claude') {
        claudeLoggedInState = null;
      }
      applyEngineUi(target);
      updateStatusBadge('connecting', 'Connecting...');
      vscode.postMessage({ type: 'switch_engine', engine: target });
    });
  }

  if (btnClaudeAuthLogin) {
    btnClaudeAuthLogin.addEventListener('click', () => {
      vscode.postMessage({ type: 'claude_auth_login' });
    });
  }

  if (effortSelect) {
    effortSelect.addEventListener('change', (e) => {
      activeClaudeEffort = e.target.value || '';
      if (claudeCfgEffort) claudeCfgEffort.value = activeClaudeEffort;
      vscode.postMessage({ type: 'set_effort', effort: activeClaudeEffort });
    });
  }

  if (btnSaveClaudeSettings) {
    btnSaveClaudeSettings.addEventListener('click', () => {
      const cliPath = claudeCfgCliPath ? claudeCfgCliPath.value.trim() : '';
      const permissionMode = claudeCfgPermMode ? claudeCfgPermMode.value : 'default';
      const effort = claudeCfgEffort ? claudeCfgEffort.value : '';
      const additionalDirs = (claudeCfgAddDirs ? claudeCfgAddDirs.value : '')
        .split(/\r?\n/)
        .map((s) => s.trim())
        .filter(Boolean);
      const claudeCfgShareMcpEl = document.getElementById('claude-cfg-share-mcp');
      const shareTealKitMcp = claudeCfgShareMcpEl ? !!claudeCfgShareMcpEl.checked : false;
      const claudeCfgAutoContEl = document.getElementById('claude-cfg-auto-continue-bg');
      const autoContinueBackgroundTasks = claudeCfgAutoContEl ? !!claudeCfgAutoContEl.checked : true;
      activeClaudeEffort = effort;
      if (effortSelect) effortSelect.value = effort;
      vscode.postMessage({
        type: 'save_claude_settings',
        cliPath,
        permissionMode,
        effort,
        additionalDirs,
        shareTealKitMcp,
        autoContinueBackgroundTasks,
      });
    });
  }

  if (btnOpenClaudeSettings) {
    btnOpenClaudeSettings.addEventListener('click', () => {
      vscode.postMessage({ type: 'open_claude_settings_file' });
    });
  }

  modelSelect.addEventListener('change', (e) => {
    activeSelectedProfile = e.target.value;
    if (activeEngine === 'claude') {
      updateEffortDropdownForModel(e.target.value);
    }
    vscode.postMessage({ type: 'set_model', model: e.target.value });
  });

  window.sendQuickPrompt = function (text) {
    promptInput.value = text;
    promptInput.focus();
    if (!text.endsWith(' ')) {
      submitPrompt();
    }
  };

  window.openTasksFile = function () {
    vscode.postMessage({ type: 'open_tasks' });
  };

  // ── Antigravity-Style Prompt Queue ──────────────────────────
  let promptQueue = [];
  let cancelledActiveTurn = false;

  function updateQueueButtonEnabled() {
    if (!queueBtn) return;
    const hasContent = !!(promptInput && promptInput.value.trim()) || stagedAttachments.length > 0;
    queueBtn.disabled = !hasContent;
  }

  function renderPromptQueueTray() {
    if (!promptQueueTray) return;
    if (promptQueue.length === 0) {
      promptQueueTray.innerHTML = '';
      promptQueueTray.classList.add('hidden');
      return;
    }
    promptQueueTray.classList.remove('hidden');
    promptQueueTray.innerHTML = '';

    const header = document.createElement('div');
    header.className = 'pq-header';
    const title = document.createElement('span');
    title.className = 'pq-title';
    title.textContent = `⏳ Queued (${promptQueue.length})`;
    const clearAllBtn = document.createElement('button');
    clearAllBtn.type = 'button';
    clearAllBtn.className = 'pq-clear-btn';
    clearAllBtn.textContent = 'Clear';
    clearAllBtn.title = 'Clear all queued prompts';
    clearAllBtn.addEventListener('click', () => {
      promptQueue = [];
      renderPromptQueueTray();
    });
    header.appendChild(title);
    header.appendChild(clearAllBtn);
    promptQueueTray.appendChild(header);

    const list = document.createElement('div');
    list.className = 'pq-list';

    promptQueue.forEach((item, idx) => {
      const row = document.createElement('div');
      row.className = 'pq-item';

      const num = document.createElement('span');
      num.className = 'pq-index';
      num.textContent = String(idx + 1);

      const preview = document.createElement('span');
      preview.className = 'pq-text';
      preview.textContent = item.text.replace(/\s+/g, ' ').trim();
      preview.title = item.text;

      row.appendChild(num);
      row.appendChild(preview);

      if (item.sentAttachments && item.sentAttachments.length > 0) {
        const attBadge = document.createElement('span');
        attBadge.className = 'pq-att-badge';
        attBadge.textContent = `📎${item.sentAttachments.length}`;
        attBadge.title = `${item.sentAttachments.length} attachment(s)`;
        row.appendChild(attBadge);
      }

      const actions = document.createElement('div');
      actions.className = 'pq-actions';

      const steerBtn = document.createElement('button');
      steerBtn.type = 'button';
      steerBtn.className = 'pq-btn pq-steer-btn';
      steerBtn.textContent = '→';
      steerBtn.title = isGenerating
        ? 'Send immediately to working engine'
        : 'Send now';
      steerBtn.addEventListener('click', () => {
        const [picked] = promptQueue.splice(idx, 1);
        renderPromptQueueTray();
        if (picked) {
          dispatchPromptPayload(picked, isGenerating);
        }
      });

      const upBtn = document.createElement('button');
      upBtn.type = 'button';
      upBtn.className = 'pq-btn';
      upBtn.textContent = '↑';
      upBtn.title = 'Move up';
      upBtn.disabled = idx === 0;
      upBtn.addEventListener('click', () => {
        if (idx <= 0) return;
        const tmp = promptQueue[idx - 1];
        promptQueue[idx - 1] = promptQueue[idx];
        promptQueue[idx] = tmp;
        renderPromptQueueTray();
      });

      const downBtn = document.createElement('button');
      downBtn.type = 'button';
      downBtn.className = 'pq-btn';
      downBtn.textContent = '↓';
      downBtn.title = 'Move down';
      downBtn.disabled = idx === promptQueue.length - 1;
      downBtn.addEventListener('click', () => {
        if (idx >= promptQueue.length - 1) return;
        const tmp = promptQueue[idx + 1];
        promptQueue[idx + 1] = promptQueue[idx];
        promptQueue[idx] = tmp;
        renderPromptQueueTray();
      });

      const removeBtn = document.createElement('button');
      removeBtn.type = 'button';
      removeBtn.className = 'pq-btn pq-remove-btn';
      removeBtn.textContent = '✕';
      removeBtn.title = 'Remove from queue';
      removeBtn.addEventListener('click', () => {
        promptQueue.splice(idx, 1);
        renderPromptQueueTray();
      });

      actions.appendChild(steerBtn);
      actions.appendChild(upBtn);
      actions.appendChild(downBtn);
      actions.appendChild(removeBtn);
      row.appendChild(actions);
      list.appendChild(row);
    });

    promptQueueTray.appendChild(list);
  }

  function dispatchPromptPayload(item, isSteer) {
    if (!item) return;
    if (isSteer && isGenerating) {
      appendUserMessage(`↪ ${item.text}`, item.sentAttachments || []);
      vscode.postMessage({
        type: 'steer_prompt',
        text: item.text,
        images: item.images || [],
        attachments: item.attachments || [],
        contextFiles: item.contextFiles || [],
      });
      updateActivityStep('↪ Sending immediate follow-up to agent...');
      return;
    }

    cancelledActiveTurn = false;
    appendUserMessage(item.text, item.sentAttachments || []);
    activeTurnTodoCard = null;
    vscode.postMessage({
      type: 'prompt',
      text: item.text,
      images: item.images || [],
      attachments: item.attachments || [],
      contextFiles: item.contextFiles || [],
    });
    setActivity(true, 'Agent thinking...');
  }

  function submitPrompt() {
    const raw = promptInput.value.trim();
    if (!raw && stagedAttachments.length === 0) return;
    hideAtMentionPopup();

    // Handle slash commands in input
    if (raw === '/archive') {
      promptInput.value = '';
      updateQueueButtonEnabled();
      vscode.postMessage({ type: 'archive_memory' });
      appendUserMessage('/archive');
      return;
    }

    if (raw.startsWith('/skill attach ')) {
      const sName = raw.substring(14).trim();
      promptInput.value = '';
      updateQueueButtonEnabled();
      vscode.postMessage({ type: 'attach_skill', name: sName });
      appendUserMessage(raw);
      return;
    }

    if (raw.startsWith('/skill detach ')) {
      const sName = raw.substring(14).trim();
      promptInput.value = '';
      updateQueueButtonEnabled();
      vscode.postMessage({ type: 'detach_skill', name: sName });
      appendUserMessage(raw);
      return;
    }

    if (raw === '/skills') {
      promptInput.value = '';
      updateQueueButtonEnabled();
      window.switchTab('skills');
      return;
    }

    const promptText = raw || 'Please analyze the attached item(s).';
    const sentAttachments = stagedAttachments.slice();
    const images = [];
    const attachmentsPayload = [];
    const contextFilesSet = new Set();

    sentAttachments.forEach((att) => {
      if (att.isImage) {
        if (att.previewDataUrl) {
          images.push({
            name: att.name,
            mimeType: att.mimeType || 'image/png',
            dataUrl: att.previewDataUrl,
            path: att.path || undefined,
          });
        } else if (att.path) {
          images.push(att.path);
        }
      } else {
        if (att.path) {
          attachmentsPayload.push({ name: att.name, path: att.path, mimeType: att.mimeType });
          contextFilesSet.add(att.path);
        } else if (att.previewDataUrl) {
          attachmentsPayload.push({
            name: att.name,
            mimeType: att.mimeType || 'text/plain',
            dataUrl: att.previewDataUrl,
          });
        }
      }
    });

    // Also include manual @path tokens typed in the prompt
    const atMatches = promptText.matchAll(/(?:^|\s)@([^\s@]+)/g);
    for (const m of atMatches) {
      if (m[1]) contextFilesSet.add(m[1]);
    }

    const payloadItem = {
      id: 'pq_' + Date.now() + '_' + Math.random().toString(36).slice(2, 6),
      text: promptText,
      sentAttachments,
      images,
      attachments: attachmentsPayload,
      contextFiles: Array.from(contextFilesSet),
    };

    promptInput.value = '';
    stagedAttachments = [];
    renderAttachmentsBar();
    updateQueueButtonEnabled();

    if (isGenerating) {
      promptQueue.push(payloadItem);
      renderPromptQueueTray();
      return;
    }

    dispatchPromptPayload(payloadItem, false);
  }

  let activityTimer = null;
  let turnStartTime = 0;
  let stepStartTime = 0;
  let baseActivityText = '';
  let waitingForApproval = false;
  let lastTurnToolCount = 0;
  let lastChunkUiUpdate = 0;

  function formatDurationSec(totalSec) {
    const s = Math.max(0, Math.floor(totalSec));
    if (s < 60) return `${s}s`;
    const mins = Math.floor(s / 60);
    const rem = s % 60;
    return `${mins}m ${rem}s`;
  }

  function updateStatusBadge(state, label) {
    if (!statusBadge) return;
    if (state === 'working') {
      statusBadge.textContent = label || 'Working...';
      statusBadge.className = 'badge working';
    } else if (state === 'connecting') {
      statusBadge.textContent = label || 'Connecting...';
      statusBadge.className = 'badge';
    } else if (state === 'approval') {
      statusBadge.textContent = label || 'Approval Needed';
      statusBadge.className = 'badge approval';
    } else if (state === 'error') {
      statusBadge.textContent = label || 'Disconnected';
      statusBadge.className = 'badge error';
    } else {
      statusBadge.textContent = label || 'Ready';
      statusBadge.className = 'badge ready';
    }
  }

  function updateSendButtonState(running) {
    if (!sendBtn) return;
    if (running) {
      sendBtn.textContent = '⏹ Stop';
      sendBtn.classList.add('stop-mode');
      sendBtn.title = 'Stop current agent run (keeps queued prompts)';
      if (queueBtn) {
        queueBtn.classList.remove('hidden');
        updateQueueButtonEnabled();
      }
      if (promptInput) {
        promptInput.placeholder = 'Add a follow-up to the queue while agent is working... (Ctrl+Enter to queue)';
      }
    } else {
      sendBtn.textContent = 'Send ↵';
      sendBtn.classList.remove('stop-mode');
      sendBtn.title = 'Send prompt (Ctrl+Enter)';
      if (queueBtn) {
        queueBtn.classList.add('hidden');
      }
      if (promptInput) {
        promptInput.placeholder = activeEngine === 'claude'
          ? 'Ask Claude Code, type @ for files, /compact, or Ctrl+V to paste image... (Ctrl+Enter to send)'
          : 'Ask TealKit, type @ for files, Ctrl+V to paste image, or /plan... (Ctrl+Enter to send)';
      }
    }
    if (promptQueue.length > 0) {
      renderPromptQueueTray();
    }
  }

  function renderActivityLine() {
    if (!isGenerating) return;
    const now = Date.now();
    const totalSec = Math.floor((now - turnStartTime) / 1000);
    const stepSec = Math.floor((now - stepStartTime) / 1000);
    activityBar.classList.remove('waiting-approval', 'stalled');
    if (waitingForApproval) {
      activityBar.classList.add('waiting-approval');
      activityText.innerText = `⏸ ${baseActivityText} (${formatDurationSec(stepSec)})`;
    } else if (stepSec >= 90) {
      activityBar.classList.add('stalled');
      activityText.innerText = `⚠️ ${baseActivityText} — waiting on LLM provider (step ${formatDurationSec(stepSec)} • total ${formatDurationSec(totalSec)})`;
    } else if (totalSec > stepSec + 2) {
      activityText.innerText = `${baseActivityText} (step ${formatDurationSec(stepSec)} • total ${formatDurationSec(totalSec)})`;
    } else {
      activityText.innerText = `${baseActivityText} (${formatDurationSec(totalSec)})`;
    }
  }

  function updateActivityStep(text, opts = {}) {
    if (!isGenerating) return;
    baseActivityText = text || baseActivityText || 'Agent thinking...';
    stepStartTime = Date.now();
    if (typeof opts.waitingApproval === 'boolean') {
      waitingForApproval = opts.waitingApproval;
      updateStatusBadge(waitingForApproval ? 'approval' : 'working');
    }
    renderActivityLine();
  }

  function setActivity(active, text, opts = {}) {
    const wasGenerating = isGenerating;
    isGenerating = active;
    waitingForApproval = active && !!opts.waitingApproval;
    if (activityTimer) {
      clearInterval(activityTimer);
      activityTimer = null;
    }
    updateSendButtonState(active);
    if (active) {
      activityBar.classList.remove('hidden');
      baseActivityText = text || 'Agent thinking...';
      const now = Date.now();
      if (!wasGenerating || opts.resetTurn) {
        turnStartTime = now;
        lastTurnToolCount = 0;
      }
      stepStartTime = now;
      updateStatusBadge(waitingForApproval ? 'approval' : 'working');
      renderActivityLine();
      activityTimer = setInterval(renderActivityLine, 1000);
    } else {
      activityBar.classList.add('hidden');
      activityBar.classList.remove('waiting-approval', 'stalled');
      if (!opts.keepBadge) {
        updateStatusBadge('ready');
      }
    }
  }

  // Clipboard copy helper
  window.copyToClipboard = function (text, btn) {
    if (!text) return;
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(() => showCopied(btn)).catch(() => fallbackCopy(text, btn));
    } else {
      fallbackCopy(text, btn);
    }
  };

  function fallbackCopy(text, btn) {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    try {
      document.execCommand('copy');
      showCopied(btn);
    } catch (_) {}
    document.body.removeChild(ta);
  }

  function showCopied(btn) {
    if (!btn) return;
    const original = btn.innerHTML;
    btn.innerHTML = `✓ <span>Copied!</span>`;
    btn.classList.add('copied');
    setTimeout(() => {
      btn.innerHTML = original;
      btn.classList.remove('copied');
    }, 1800);
  }

  const COPY_SVG = `<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>`;
  const EXPORT_SVG = `<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path><polyline points="7 10 12 15 17 10"></polyline><line x1="12" y1="15" x2="12" y2="3"></line></svg>`;

  function createCopyButton(getTextFn, label = 'Copy') {
    const btn = document.createElement('button');
    btn.className = 'msg-copy-btn';
    btn.title = 'Copy to clipboard';
    btn.innerHTML = `${COPY_SVG}<span>${escapeHtml(label)}</span>`;
    btn.addEventListener('click', (e) => {
      e.stopPropagation();
      const text = getTextFn();
      if (!text) return;
      window.copyToClipboard(text, btn);
    });
    return btn;
  }

  function createExportButton(getTextFn, label = 'Export .md/.txt') {
    const btn = document.createElement('button');
    btn.className = 'msg-copy-btn';
    btn.title = 'Export response as Markdown (.md) or Text (.txt)';
    btn.innerHTML = `${EXPORT_SVG}<span>${escapeHtml(label)}</span>`;
    btn.addEventListener('click', (e) => {
      e.stopPropagation();
      const text = getTextFn();
      if (!text) return;
      vscode.postMessage({ type: 'export_message', content: text });
    });
    return btn;
  }

  function appendUserMessage(text, attachedItems = []) {
    const msgDiv = document.createElement('div');
    msgDiv.className = 'message user';
    const bubble = document.createElement('div');
    bubble.className = 'bubble';
    bubble.innerHTML = escapeHtml(text);

    if (Array.isArray(attachedItems) && attachedItems.length > 0) {
      const attWrap = document.createElement('div');
      attWrap.className = 'msg-attachments';
      attachedItems.forEach((att) => {
        if (att.isImage && att.previewDataUrl) {
          const img = document.createElement('img');
          img.className = 'msg-att-thumb';
          img.src = att.previewDataUrl;
          img.alt = att.name || 'image';
          img.title = att.name || 'image';
          attWrap.appendChild(img);
        } else {
          const chip = document.createElement('span');
          chip.className = 'msg-att-chip';
          chip.textContent = `${att.isImage ? '🖼️' : '📄'} ${att.relativePath || att.name}`;
          attWrap.appendChild(chip);
        }
      });
      bubble.appendChild(attWrap);
    }

    msgDiv.appendChild(bubble);

    const footer = document.createElement('div');
    footer.className = 'msg-footer';
    const copyBtn = createCopyButton(() => text, 'Copy');
    footer.appendChild(copyBtn);
    msgDiv.appendChild(footer);

    messagesContainer.appendChild(msgDiv);
    scrollToBottom();
  }

  function getOrCreateAssistantBubble() {
    if (!currentAssistantBubble) {
      const msgDiv = document.createElement('div');
      msgDiv.className = 'message assistant';
      const bubble = document.createElement('div');
      bubble.className = 'bubble';
      msgDiv.appendChild(bubble);

      const footer = document.createElement('div');
      footer.className = 'msg-footer';
      const getContent = () => bubble.dataset.rawMarkdown || bubble.innerText || bubble.textContent || '';
      const copyBtn = createCopyButton(getContent, 'Copy');
      const exportBtn = createExportButton(getContent, 'Export');
      footer.appendChild(copyBtn);
      footer.appendChild(exportBtn);
      msgDiv.appendChild(footer);

      messagesContainer.appendChild(msgDiv);
      currentAssistantBubble = bubble;
    }
    return currentAssistantBubble;
  }

  function escapeHtml(str) {
    if (str === null || str === undefined) return '';
    const p = document.createElement('p');
    p.textContent = String(str);
    return p.innerHTML;
  }

  function formatSimpleMarkdown(text) {
    let html = escapeHtml(text);
    html = html.replace(/\*\*(.*?)\*\*/g, '<strong>$1</strong>');
    html = html.replace(/`([^`]+)`/g, '<code>$1</code>');
    html = html.replace(/\n/g, '<br/>');
    return html;
  }

  function scrollToBottom() {
    messagesContainer.scrollTop = messagesContainer.scrollHeight;
  }

  function updateAttachedSkillsChips(skills) {
    currentActiveSkills = skills || [];
    if (!attachedSkillsChips) return;

    if (currentActiveSkills.length === 0) {
      attachedSkillsChips.innerHTML = '<span class="no-skills-text">(none attached)</span>';
      return;
    }

    attachedSkillsChips.innerHTML = '';
    currentActiveSkills.forEach((s) => {
      const chip = document.createElement('span');
      chip.className = 'skill-chip';
      chip.innerHTML = `🧩 ${escapeHtml(s)} <span class="skill-chip-remove" title="Detach skill">✕</span>`;
      chip.querySelector('.skill-chip-remove').addEventListener('click', (e) => {
        e.stopPropagation();
        vscode.postMessage({ type: 'detach_skill', name: s });
      });
      attachedSkillsChips.appendChild(chip);
    });
  }

  // --- LLM Panel Logic ---
  openLlmFileBtn.addEventListener('click', () => {
    if (activeLlmFilePath) {
      vscode.postMessage({ type: 'open_file', filePath: activeLlmFilePath });
    }
  });

  refreshLlmBtn.addEventListener('click', () => {
    vscode.postMessage({ type: 'get_llm_config' });
  });

  addLlmBtn.addEventListener('click', () => {
    editingLlmOriginalName = null;
    editingLlmIndex = -1;
    llmModalTitle.textContent = 'Add LLM Profile';
    llmInputName.value = '';
    llmInputName.disabled = false;
    llmInputProvider.value = 'openai_compatible';
    llmInputModel.value = '';
    llmInputBaseUrl.value = '';
    llmInputApiKey.value = '';
    llmInputDefault.checked = false;
    if (llmInputTemp) llmInputTemp.value = '0.2';
    if (llmInputMaxTokens) llmInputMaxTokens.value = '0';
    if (llmInputContextSize) llmInputContextSize.value = '';
    if (llmInputTopP) llmInputTopP.value = '';
    if (llmInputTopK) llmInputTopK.value = '';
    if (llmInputRepeatPenalty) llmInputRepeatPenalty.value = '';
    if (llmInputTimeout) llmInputTimeout.value = '';
    if (llmInputIsSlm) llmInputIsSlm.checked = false;
    if (llmInputThinking) llmInputThinking.checked = false;
    if (llmInputReasoningEffort) llmInputReasoningEffort.value = '';
    if (llmInputStreaming) llmInputStreaming.checked = false;
    clearLlmFeedback();
    llmModal.classList.remove('hidden');
  });

  function defaultBaseUrlForProvider(p) {
    switch ((p || '').toLowerCase()) {
      case 'hetzner': return 'https://inference.hetzner.com/v1';
      case 'melious': return 'https://api.melious.ai/v1';
      case 'mistral': return 'https://api.mistral.ai/v1';
      case 'openai': return 'https://api.openai.com/v1';
      case 'anthropic':
      case 'claude': return 'https://api.anthropic.com';
      case 'gemini': return 'https://generativelanguage.googleapis.com/v1beta';
      case 'deepseek': return 'https://api.deepseek.com/v1';
      case 'groq': return 'https://api.groq.com/openai/v1';
      case 'ollama':
      case 'openai_compatible':
      case 'custom':
      default: return '';
    }
  }

  if (llmInputProvider) {
    llmInputProvider.addEventListener('change', () => {
      const p = llmInputProvider.value;
      if (llmInputModel) llmInputModel.value = '';
      if (llmModelDatalist) llmModelDatalist.innerHTML = '';
      clearLlmFeedback();
      const defUrl = defaultBaseUrlForProvider(p);
      if (llmInputBaseUrl) {
        llmInputBaseUrl.value = defUrl;
        llmInputBaseUrl.placeholder = defUrl || 'e.g. https://api.example.com/v1 or http://localhost:11434';
      }
    });
  }

  if (llmBtnLoadModels) {
    llmBtnLoadModels.addEventListener('click', () => {
      llmModelsStatus.textContent = 'Fetching available models from provider...';
      llmModelsStatus.className = 'hint-status loading';
      vscode.postMessage({
        type: 'fetch_provider_models',
        provider: llmInputProvider.value,
        baseUrl: llmInputBaseUrl.value.trim(),
        apiKey: llmInputApiKey.value.trim(),
      });
    });
  }

  if (llmBtnTestApi) {
    llmBtnTestApi.addEventListener('click', () => {
      llmTestResult.textContent = 'Connecting...';
      llmTestResult.className = 'test-result-badge testing';
      vscode.postMessage({
        type: 'test_llm_api',
        provider: llmInputProvider.value,
        model: llmInputModel.value.trim(),
        baseUrl: llmInputBaseUrl.value.trim(),
        apiKey: llmInputApiKey.value.trim(),
      });
    });
  }

  llmModalClose.addEventListener('click', () => {
    editingLlmOriginalName = null;
    editingLlmIndex = -1;
    llmModal.classList.add('hidden');
  });
  llmModalCancel.addEventListener('click', () => {
    editingLlmOriginalName = null;
    editingLlmIndex = -1;
    llmModal.classList.add('hidden');
  });

  toggleApiKeyVisibility.addEventListener('click', () => {
    if (llmInputApiKey.type === 'password') {
      llmInputApiKey.type = 'text';
      toggleApiKeyVisibility.textContent = '🔒';
    } else {
      llmInputApiKey.type = 'password';
      toggleApiKeyVisibility.textContent = '👁';
    }
  });

  llmModalSave.addEventListener('click', () => {
    const name = llmInputName.value.trim();
    const provider = llmInputProvider.value;
    const model = llmInputModel.value.trim();
    const baseUrl = llmInputBaseUrl.value.trim();
    const apiKey = llmInputApiKey.value.trim();
    const isDefault = llmInputDefault.checked;

    if (!name || !model) {
      showWebviewWarning('Profile Name and Model ID are required.');
      return;
    }

    const tempVal = llmInputTemp && llmInputTemp.value ? parseFloat(llmInputTemp.value) : undefined;
    const maxTokensVal = llmInputMaxTokens && llmInputMaxTokens.value !== '' ? parseInt(llmInputMaxTokens.value, 10) : undefined;
    const ctxVal = llmInputContextSize && llmInputContextSize.value ? parseInt(llmInputContextSize.value, 10) : undefined;
    const topPVal = llmInputTopP && llmInputTopP.value ? parseFloat(llmInputTopP.value) : undefined;
    const topKVal = llmInputTopK && llmInputTopK.value ? parseInt(llmInputTopK.value, 10) : undefined;
    const repeatVal = llmInputRepeatPenalty && llmInputRepeatPenalty.value ? parseFloat(llmInputRepeatPenalty.value) : undefined;
    const timeoutVal = llmInputTimeout && llmInputTimeout.value ? parseInt(llmInputTimeout.value, 10) : undefined;
    const isSlmVal = llmInputIsSlm ? !!llmInputIsSlm.checked : undefined;
    const thinkingVal = llmInputThinking ? !!llmInputThinking.checked : undefined;
    const reasoningEffortVal = llmInputReasoningEffort && llmInputReasoningEffort.value ? llmInputReasoningEffort.value.trim() : undefined;
    const streamingVal = llmInputStreaming ? !!llmInputStreaming.checked : undefined;

    vscode.postMessage({
      type: 'save_llm_profile',
      originalName: editingLlmOriginalName || undefined,
      originalIndex: editingLlmIndex >= 0 ? editingLlmIndex : undefined,
      profile: {
        name,
        provider,
        model,
        baseUrl: baseUrl || undefined,
        apiKey: apiKey || undefined,
        temperature: tempVal,
        maxTokens: maxTokensVal,
        contextSize: ctxVal,
        topP: topPVal,
        topK: topKVal,
        repeatPenalty: repeatVal,
        timeoutSeconds: timeoutVal,
        reasoningEffort: reasoningEffortVal,
        isSlm: isSlmVal,
        thinking: thinkingVal,
        useStreaming: streamingVal,
      },
      isDefault,
    });

    editingLlmOriginalName = null;
    editingLlmIndex = -1;
    llmModal.classList.add('hidden');
  });

  function renderLlmList(data) {
    activeLlmFilePath = data.filePath || '';
    llmFilePathEl.textContent = activeLlmFilePath || '(not resolved)';
    llmFilePathEl.title = activeLlmFilePath;

    const profiles = data.profiles || [];
    const defaultModel = data.defaultModel || '';

    if (profiles.length > 0) {
      const currentSelected = activeSelectedProfile || modelSelect.value;
      modelSelect.innerHTML = '';
      profiles.forEach((p) => {
        const opt = document.createElement('option');
        opt.value = p.name;
        const badge = p.ctxAndPricing ? ` [${p.ctxAndPricing}]` : '';
        opt.textContent = `${p.name} (${p.model || p.provider}${badge})`;
        if (p.name === defaultModel || (!defaultModel && p.name === currentSelected)) {
          opt.selected = true;
        }
        modelSelect.appendChild(opt);
      });
      if (defaultModel) {
        modelSelect.value = (currentSelected && profiles.some(p => p.name === currentSelected)) ? currentSelected : defaultModel;
        activeSelectedProfile = modelSelect.value;
      } else if (currentSelected && profiles.some(p => p.name === currentSelected)) {
        modelSelect.value = currentSelected;
      }
    }

    if (profiles.length === 0) {
      llmListEl.innerHTML = '<div class="empty-state">No LLM profiles configured yet. Click "+ Add Profile" above.</div>';
      return;
    }

    llmListEl.innerHTML = '';
    profiles.forEach((p, idx) => {
      if (p.pricing || p.ctxAndPricing) {
        knownModelsPricing[p.name] = p.pricing || p.ctxAndPricing;
      }
      const isDef = p.name === defaultModel || p.isDefault === true;
      const card = document.createElement('div');
      card.className = `config-card ${isDef ? 'is-default' : ''}`;

      const keyDisplay = p.apiKey ? '•••••••• (stored)' : 'From ENV or blank';

      card.innerHTML = `
        <div class="card-title-row">
          <div class="card-title-left">
            <span class="card-name">${escapeHtml(p.name)}</span>
            <span class="card-badge">${escapeHtml(p.provider)}</span>
            ${isDef ? '<span class="card-badge default">DEFAULT</span>' : ''}
            ${p.ctxAndPricing ? `<span class="card-badge ctx-badge">${escapeHtml(p.ctxAndPricing)}</span>` : ''}
          </div>
        </div>
        <div class="card-details">
          <div class="card-row"><span class="card-label">Model:</span><span class="card-val">${escapeHtml(p.model)}</span></div>
          ${p.baseUrl ? `<div class="card-row"><span class="card-label">Base URL:</span><span class="card-val">${escapeHtml(p.baseUrl)}</span></div>` : ''}
          <div class="card-row"><span class="card-label">API Key:</span><span class="card-val">${escapeHtml(keyDisplay)}</span></div>
          <div class="card-row"><span class="card-label">Specs:</span><span class="card-val">${p.ctxAndPricing ? `<strong>[${escapeHtml(p.ctxAndPricing)}]</strong> ` : ''}(temp: ${p.temperature ?? 0.2}, max_tokens: ${p.maxTokens ?? 8192}${p.contextSize ? `, ctx: ${p.contextSize}` : ''}${p.timeoutSeconds ? `, timeout: ${p.timeoutSeconds}s` : ''}${p.reasoningEffort ? `, effort: ${escapeHtml(p.reasoningEffort)}` : ''}${p.isSlm ? ', SLM' : ''}${p.thinking ? ', Thinking' : ''}${p.useStreaming ? ', Stream' : ''})</span></div>
        </div>
        <div class="card-actions">
          ${!isDef ? `<button class="card-action-btn set-default-btn" data-name="${escapeHtml(p.name)}">Set Default</button>` : ''}
          <button class="card-action-btn edit-btn" data-name="${escapeHtml(p.name)}">Edit</button>
          <button class="card-action-btn clone-btn" data-name="${escapeHtml(p.name)}">Clone</button>
          <button class="card-action-btn delete delete-btn" data-name="${escapeHtml(p.name)}">Delete</button>
        </div>
      `;

      const setDefaultBtn = card.querySelector('.set-default-btn');
      if (setDefaultBtn) {
        setDefaultBtn.addEventListener('click', () => {
          vscode.postMessage({ type: 'set_default_llm_profile', name: p.name });
        });
      }

      card.querySelector('.edit-btn').addEventListener('click', () => {
        editingLlmOriginalName = p.name;
        editingLlmIndex = idx;
        llmModalTitle.textContent = `Edit Profile: ${p.name}`;
        llmInputName.value = p.name;
        llmInputName.disabled = false;
        llmInputProvider.value = p.provider || 'openai_compatible';
        llmInputModel.value = p.model || '';
        llmInputBaseUrl.value = p.baseUrl || '';
        llmInputApiKey.value = p.apiKey || '';
        llmInputDefault.checked = isDef;
        if (llmInputTemp) llmInputTemp.value = p.temperature !== undefined ? p.temperature : 0.2;
        if (llmInputMaxTokens) llmInputMaxTokens.value = p.maxTokens !== undefined ? p.maxTokens : 8192;
        if (llmInputContextSize) llmInputContextSize.value = p.contextSize || '';
        if (llmInputTopP) llmInputTopP.value = p.topP !== undefined ? p.topP : '';
        if (llmInputTopK) llmInputTopK.value = p.topK !== undefined ? p.topK : '';
        if (llmInputRepeatPenalty) llmInputRepeatPenalty.value = p.repeatPenalty !== undefined ? p.repeatPenalty : '';
        if (llmInputTimeout) llmInputTimeout.value = p.timeoutSeconds !== undefined ? p.timeoutSeconds : '';
        if (llmInputIsSlm) llmInputIsSlm.checked = !!p.isSlm;
        if (llmInputThinking) llmInputThinking.checked = !!p.thinking;
        if (llmInputReasoningEffort) llmInputReasoningEffort.value = p.reasoningEffort || '';
        if (llmInputStreaming) llmInputStreaming.checked = !!p.useStreaming;
        clearLlmFeedback();
        llmModal.classList.remove('hidden');
      });

      card.querySelector('.clone-btn').addEventListener('click', () => {
        editingLlmOriginalName = null;
        editingLlmIndex = -1;
        llmModalTitle.textContent = `Clone Profile: ${p.name}`;
        llmInputName.value = `${p.name}_copy`;
        llmInputName.disabled = false;
        llmInputProvider.value = p.provider || 'openai_compatible';
        llmInputModel.value = p.model || '';
        llmInputBaseUrl.value = p.baseUrl || '';
        llmInputApiKey.value = p.apiKey || '';
        llmInputDefault.checked = false;
        if (llmInputTemp) llmInputTemp.value = p.temperature !== undefined ? p.temperature : 0.2;
        if (llmInputMaxTokens) llmInputMaxTokens.value = p.maxTokens !== undefined ? p.maxTokens : 8192;
        if (llmInputContextSize) llmInputContextSize.value = p.contextSize || '';
        if (llmInputTopP) llmInputTopP.value = p.topP !== undefined ? p.topP : '';
        if (llmInputTopK) llmInputTopK.value = p.topK !== undefined ? p.topK : '';
        if (llmInputRepeatPenalty) llmInputRepeatPenalty.value = p.repeatPenalty !== undefined ? p.repeatPenalty : '';
        if (llmInputTimeout) llmInputTimeout.value = p.timeoutSeconds !== undefined ? p.timeoutSeconds : '';
        if (llmInputIsSlm) llmInputIsSlm.checked = !!p.isSlm;
        if (llmInputThinking) llmInputThinking.checked = !!p.thinking;
        if (llmInputReasoningEffort) llmInputReasoningEffort.value = p.reasoningEffort || '';
        if (llmInputStreaming) llmInputStreaming.checked = !!p.useStreaming;
        clearLlmFeedback();
        llmModal.classList.remove('hidden');
      });

      card.querySelector('.delete-btn').addEventListener('click', () => {
        vscode.postMessage({ type: 'delete_llm_profile', name: p.name });
      });

      llmListEl.appendChild(card);
    });
  }

  // --- MCP Panel Logic ---
  function parseMcpModalInputs() {
    const name = (mcpInputName?.value || '').trim() || 'test-server';
    const command = (mcpInputCommand?.value || '').trim();
    const argsRaw = (mcpInputArgs?.value || '').trim();
    const envRaw = (mcpInputEnv?.value || '').trim();
    const enabled = !!mcpInputEnabled?.checked;
    const args = argsRaw ? argsRaw.split(/\s+/).filter(Boolean) : [];
    let env = {};
    if (envRaw) {
      try {
        env = JSON.parse(envRaw);
      } catch (_) {
        envRaw.split('\n').forEach((line) => {
          const eq = line.indexOf('=');
          if (eq > 0) {
            env[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
          }
        });
      }
    }
    return { name, command, args, env, enabled };
  }

  function renderMcpToolsResultBox(container, result) {
    if (!container) return;
    container.classList.remove('hidden');
    if (!result.success) {
      container.innerHTML = `<div style="color: #f87171; font-weight: 500;">✖ ${escapeHtml(result.error || 'Failed to connect to MCP server')}</div>`;
      return;
    }
    const tools = result.tools || [];
    if (tools.length === 0) {
      container.innerHTML = `<div style="color: #4ade80;">✔ Connected to server (0 tools reported).</div>`;
      return;
    }
    let html = `<div class="mcp-tools-header"><span>✔ Discovered ${tools.length} Tool${tools.length === 1 ? '' : 's'}</span></div>`;
    tools.forEach((t) => {
      html += `
        <div class="mcp-tool-item">
          <div class="mcp-tool-item-name">🔧 ${escapeHtml(t.name)}</div>
          ${t.description ? `<div class="mcp-tool-item-desc">${escapeHtml(t.description)}</div>` : ''}
        </div>
      `;
    });
    container.innerHTML = html;
  }

  openMcpFileBtn.addEventListener('click', () => {
    if (activeMcpFilePath) {
      vscode.postMessage({ type: 'open_file', filePath: activeMcpFilePath });
    }
  });

  refreshMcpBtn.addEventListener('click', () => {
    vscode.postMessage({ type: 'get_mcp_config' });
  });

  addMcpBtn.addEventListener('click', () => {
    editingMcpOriginalName = null;
    mcpModalTitle.textContent = 'Add MCP Server';
    mcpInputName.value = '';
    mcpInputName.disabled = false;
    mcpInputCommand.value = 'npx';
    mcpInputArgs.value = '';
    mcpInputEnv.value = '';
    mcpInputEnabled.checked = true;
    if (mcpModalToolsResult) {
      mcpModalToolsResult.innerHTML = '';
      mcpModalToolsResult.classList.add('hidden');
    }
    mcpModal.classList.remove('hidden');
  });

  if (mcpBtnTest) {
    mcpBtnTest.addEventListener('click', () => {
      const server = parseMcpModalInputs();
      if (!server.command) {
        showWebviewWarning('Command is required to test MCP server.');
        return;
      }
      if (mcpModalToolsResult) {
        mcpModalToolsResult.classList.remove('hidden');
        mcpModalToolsResult.innerHTML = '<div style="color: #38bdf8;">🔄 Spawning MCP server & querying tools/list...</div>';
      }
      vscode.postMessage({
        type: 'test_mcp_server',
        fromModal: true,
        server,
      });
    });
  }

  mcpModalClose.addEventListener('click', () => mcpModal.classList.add('hidden'));
  mcpModalCancel.addEventListener('click', () => mcpModal.classList.add('hidden'));

  mcpModalSave.addEventListener('click', () => {
    const server = parseMcpModalInputs();
    if (!mcpInputName.value.trim() || !server.command) {
      showWebviewWarning('Server Name and Command are required.');
      return;
    }

    vscode.postMessage({
      type: 'save_mcp_server',
      originalName: editingMcpOriginalName || undefined,
      server,
    });

    mcpModal.classList.add('hidden');
  });

  function renderPreconfiguredToolsList(tools) {
    if (!preconfiguredToolsListEl) return;
    if (!Array.isArray(tools) || tools.length === 0) {
      preconfiguredToolsListEl.innerHTML = '<div class="empty-state">No built-in tools listed.</div>';
      return;
    }
    preconfiguredToolsListEl.innerHTML = '';
    tools.forEach((t) => {
      const card = document.createElement('div');
      card.className = 'config-card';
      card.innerHTML = `
        <div class="card-title-row">
          <div class="card-title-left">
            <span class="card-name">🧰 ${escapeHtml(t.name)}</span>
          </div>
          <span class="badge-default">PRECONFIGURED</span>
        </div>
        <div class="card-details">
          <div class="card-row"><span class="card-label">Category:</span><span class="card-val">${escapeHtml(t.category || 'Built-in')} (${escapeHtml(t.risk || 'read')})</span></div>
          <div class="card-row"><span class="card-val">${escapeHtml(t.description || '')}</span></div>
        </div>
        ${t.configurableTab ? `<div class="card-actions"><button class="card-action-btn ws-config-jump-btn">⚙ Configure</button></div>` : ''}
      `;
      const jumpBtn = card.querySelector('.ws-config-jump-btn');
      if (jumpBtn) {
        jumpBtn.addEventListener('click', () => window.switchTab(t.configurableTab));
      }
      preconfiguredToolsListEl.appendChild(card);
    });
  }

  function renderMcpList(data) {
    activeMcpFilePath = data.filePath || '';
    mcpFilePathEl.textContent = activeMcpFilePath || '(not resolved)';
    mcpFilePathEl.title = activeMcpFilePath;
    if (Array.isArray(data.preconfiguredTools)) {
      renderPreconfiguredToolsList(data.preconfiguredTools);
    }

    const servers = data.servers || [];
    if (servers.length === 0) {
      mcpListEl.innerHTML = '<div class="empty-state">No external MCP servers configured yet. Click "+ Add Server" above.</div>';
      return;
    }

    mcpListEl.innerHTML = '';
    servers.forEach((s) => {
      const card = document.createElement('div');
      card.className = 'config-card';

      const envKeys = Object.keys(s.env || {});
      const envSummary = envKeys.length > 0 ? envKeys.join(', ') : 'None';
      const argsSummary = (s.args || []).join(' ') || '(no args)';
      const safeId = s.name.replace(/[^a-zA-Z0-9_-]/g, '_');

      card.innerHTML = `
        <div class="card-title-row">
          <div class="card-title-left">
            <span class="card-name">${escapeHtml(s.name)}</span>
          </div>
          <label class="switch" title="Toggle active status">
            <input type="checkbox" class="mcp-toggle" ${s.enabled ? 'checked' : ''} data-name="${escapeHtml(s.name)}">
            <span class="slider"></span>
          </label>
        </div>
        <div class="card-details">
          <div class="card-row"><span class="card-label">Command:</span><span class="card-val">${escapeHtml(s.command)}</span></div>
          <div class="card-row"><span class="card-label">Args:</span><span class="card-val">${escapeHtml(argsSummary)}</span></div>
          <div class="card-row"><span class="card-label">Env:</span><span class="card-val">${escapeHtml(envSummary)}</span></div>
        </div>
        <div class="card-actions">
          <button class="card-action-btn clone-btn test-mcp-btn" data-name="${escapeHtml(s.name)}">🔍 Test / Show Tools</button>
          <button class="card-action-btn edit-mcp-btn" data-name="${escapeHtml(s.name)}">Edit</button>
          <button class="card-action-btn delete delete-mcp-btn" data-name="${escapeHtml(s.name)}">Delete</button>
        </div>
        <div id="mcp-card-tools-${safeId}" class="mcp-card-tools hidden"></div>
      `;

      card.querySelector('.mcp-toggle').addEventListener('change', (e) => {
        vscode.postMessage({
          type: 'toggle_mcp_server',
          name: s.name,
          enabled: e.target.checked,
        });
      });

      card.querySelector('.test-mcp-btn').addEventListener('click', () => {
        const toolsBox = card.querySelector(`#mcp-card-tools-${safeId}`);
        if (toolsBox) {
          toolsBox.classList.remove('hidden');
          toolsBox.innerHTML = '<div style="color: #38bdf8;">🔄 Launching MCP server & querying tools...</div>';
        }
        vscode.postMessage({
          type: 'test_mcp_server',
          fromModal: false,
          server: s,
        });
      });

      card.querySelector('.edit-mcp-btn').addEventListener('click', () => {
        editingMcpOriginalName = s.name;
        mcpModalTitle.textContent = `Edit MCP Server: ${s.name}`;
        mcpInputName.value = s.name;
        mcpInputName.disabled = false;
        mcpInputCommand.value = s.command || '';
        mcpInputArgs.value = (s.args || []).join(' ');
        mcpInputEnv.value = s.env ? JSON.stringify(s.env, null, 2) : '';
        mcpInputEnabled.checked = s.enabled !== false;
        if (mcpModalToolsResult) {
          mcpModalToolsResult.innerHTML = '';
          mcpModalToolsResult.classList.add('hidden');
        }
        mcpModal.classList.remove('hidden');
      });

      card.querySelector('.delete-mcp-btn').addEventListener('click', () => {
        vscode.postMessage({ type: 'delete_mcp_server', name: s.name });
      });

      mcpListEl.appendChild(card);
    });
  }

  // --- Skills Panel Logic (pic2) ---
  if (openSkillsFolderBtn) {
    openSkillsFolderBtn.addEventListener('click', () => {
      if (activeSkillsDirPath) {
        vscode.postMessage({ type: 'open_file', filePath: activeSkillsDirPath });
      }
    });
  }

  if (refreshSkillsBtn) {
    refreshSkillsBtn.addEventListener('click', () => {
      vscode.postMessage({ type: 'get_skills' });
    });
  }

  if (addSkillBtn) {
    addSkillBtn.addEventListener('click', () => {
      skillInputName.value = '';
      skillInputDesc.value = '';
      skillInputPrompt.value = '';
      skillModal.classList.remove('hidden');
    });
  }

  if (skillModalClose) skillModalClose.addEventListener('click', () => skillModal.classList.add('hidden'));
  if (skillModalCancel) skillModalCancel.addEventListener('click', () => skillModal.classList.add('hidden'));

  if (skillModalSave) {
    skillModalSave.addEventListener('click', () => {
      const name = skillInputName.value.trim();
      const desc = skillInputDesc.value.trim();
      const prompt = skillInputPrompt.value.trim();

      if (!name) {
        showWebviewWarning('Skill name is required.');
        return;
      }

      const content = `---
name: ${name}
description: ${desc}
version: 1.0.0
system_prompt: |
  ${prompt.replace(/\n/g, '\n  ')}
---
`;

      vscode.postMessage({ type: 'save_skill', name, content });
      skillModal.classList.add('hidden');
    });
  }

  function renderSkillsList(data) {
    activeSkillsDirPath = data.directory || '';
    if (skillsDirPathEl) {
      skillsDirPathEl.textContent = activeSkillsDirPath || '(not resolved)';
      skillsDirPathEl.title = activeSkillsDirPath;
    }

    const skills = data.skills || [];
    const active = data.activeSkills || currentActiveSkills || [];
    updateAttachedSkillsChips(active);

    if (!skillsListEl) return;

    if (skills.length === 0) {
      skillsListEl.innerHTML = '<div class="empty-state">No skills found. Click "+ New Skill" above.</div>';
      return;
    }

    skillsListEl.innerHTML = '';
    skills.forEach((s) => {
      const isAtt = active.includes(s.name);
      const card = document.createElement('div');
      card.className = `config-card ${isAtt ? 'is-default' : ''}`;

      card.innerHTML = `
        <div class="card-title-row">
          <div class="card-title-left">
            <span class="card-name">🧩 ${escapeHtml(s.name)}</span>
            ${isAtt ? '<span class="card-badge attached">ATTACHED</span>' : '<span class="card-badge">Available</span>'}
          </div>
        </div>
        <div class="skill-desc">${escapeHtml(s.description || '(no description)')}</div>
        <div class="card-actions">
          ${
            isAtt
              ? `<button class="card-action-btn detach-skill-btn" style="color: #f87171;" data-name="${escapeHtml(s.name)}">✕ Detach</button>`
              : `<button class="card-action-btn attach-skill-btn" style="color: #34d399;" data-name="${escapeHtml(s.name)}">➕ Attach to Session</button>`
          }
          <button class="card-action-btn open-skill-btn" data-path="${escapeHtml(s.path)}">📄 Open in Editor</button>
        </div>
      `;

      const attachBtn = card.querySelector('.attach-skill-btn');
      if (attachBtn) {
        attachBtn.addEventListener('click', () => {
          vscode.postMessage({ type: 'attach_skill', name: s.name });
        });
      }

      const detachBtn = card.querySelector('.detach-skill-btn');
      if (detachBtn) {
        detachBtn.addEventListener('click', () => {
          vscode.postMessage({ type: 'detach_skill', name: s.name });
        });
      }

      const openBtn = card.querySelector('.open-skill-btn');
      if (openBtn) {
        openBtn.addEventListener('click', () => {
          vscode.postMessage({ type: 'open_file', filePath: s.path });
        });
      }

      skillsListEl.appendChild(card);
    });
  }

  // --- Memory Archive Panel Logic (pic1) ---
  if (archiveNowBtn) {
    archiveNowBtn.addEventListener('click', () => {
      vscode.postMessage({ type: 'archive_memory' });
    });
  }

  if (refreshMemoryBtn) {
    refreshMemoryBtn.addEventListener('click', () => {
      vscode.postMessage({ type: 'get_memory_archives' });
    });
  }

  function renderMemoryArchives(archives) {
    if (!memoryListEl) return;

    if (!archives || archives.length === 0) {
      memoryListEl.innerHTML = '<div class="empty-state">No archived memories yet. Active sessions are automatically archived or click "🧠 Archive Now" above.</div>';
      return;
    }

    memoryListEl.innerHTML = '';
    archives.forEach((a) => {
      const card = document.createElement('div');
      card.className = 'memory-card';

      const d = new Date(a.timestamp);
      const timeStr = isNaN(d.getTime()) ? a.timestamp : d.toLocaleString();

      card.innerHTML = `
        <div class="memory-card-header">
          <span class="memory-id">🧠 ${escapeHtml(a.archiveId)}</span>
          <span class="memory-turns-badge">${a.turnCount} turns</span>
        </div>
        <div class="card-details">
          <div class="card-row"><span class="card-label">Saved:</span><span class="card-val">${escapeHtml(timeStr)}</span></div>
        </div>
        <div class="card-actions">
          <button class="card-action-btn open-memory-btn" data-path="${escapeHtml(a.path)}">📄 Open Archive</button>
          <button class="card-action-btn danger-btn delete-memory-btn" data-path="${escapeHtml(a.path)}" title="Delete this memory archive file">🗑 Delete</button>
        </div>
      `;

      card.querySelector('.open-memory-btn').addEventListener('click', () => {
        vscode.postMessage({ type: 'open_file', filePath: a.path });
      });

      card.querySelector('.delete-memory-btn').addEventListener('click', () => {
        vscode.postMessage({ type: 'delete_memory_archive', filePath: a.path });
      });

      memoryListEl.appendChild(card);
    });
  }

  // --- Server Panel Logic ---
  if (openServerFileBtn) {
    openServerFileBtn.addEventListener('click', () => {
      if (activeServerFilePath) {
        vscode.postMessage({ type: 'open_file', filePath: activeServerFilePath });
      }
    });
  }

  if (refreshServerBtn) {
    refreshServerBtn.addEventListener('click', () => {
      vscode.postMessage({ type: 'get_server_config' });
    });
  }

  if (refreshWorkflowsBtn) {
    refreshWorkflowsBtn.addEventListener('click', () => {
      vscode.postMessage({ type: 'list_workflows' });
    });
  }

  if (addServerBtn) {
    addServerBtn.addEventListener('click', () => {
      editingServerOriginalName = null;
      if (serverModalTitle) serverModalTitle.textContent = 'Add Server Profile';
      serverInputName.value = '';
      serverInputName.disabled = false;
      serverInputUrl.value = 'http://localhost:7771';
      serverInputApiKey.value = '';
      serverInputActive.checked = true;
      if (serverModalTestResult) {
        serverModalTestResult.textContent = '';
        serverModalTestResult.className = 'test-result-badge';
      }
      serverModal.classList.remove('hidden');
    });
  }

  if (serverBtnTest) {
    serverBtnTest.addEventListener('click', () => {
      const url = (serverInputUrl?.value || '').trim();
      const apiKey = (serverInputApiKey?.value || '').trim();
      const name = (serverInputName?.value || '').trim();
      if (!url) {
        showWebviewWarning('Server URL is required.');
        return;
      }
      if (serverModalTestResult) {
        serverModalTestResult.textContent = '🔄 Testing connection...';
        serverModalTestResult.className = 'test-result-badge testing';
      }
      vscode.postMessage({
        type: 'test_server_connection',
        fromModal: true,
        name,
        url,
        apiKey,
      });
    });
  }

  if (serverModalClose) serverModalClose.addEventListener('click', () => serverModal.classList.add('hidden'));
  if (serverModalCancel) serverModalCancel.addEventListener('click', () => serverModal.classList.add('hidden'));

  if (serverModalSave) {
    serverModalSave.addEventListener('click', () => {
      const name = serverInputName.value.trim();
      const url = serverInputUrl.value.trim();
      const apiKey = serverInputApiKey.value.trim();
      const isActive = serverInputActive.checked;

      if (!name || !url) {
        showWebviewWarning('Server name and URL are required.');
        return;
      }

      vscode.postMessage({
        type: 'save_server_profile',
        originalName: editingServerOriginalName || undefined,
        profile: { name, url, apiKey, isActive },
      });

      serverModal.classList.add('hidden');
    });
  }

  function renderServerProfiles(data) {
    activeServerFilePath = data.filePath || '';
    if (serverConfigPathEl) {
      serverConfigPathEl.textContent = activeServerFilePath || '(not resolved)';
      serverConfigPathEl.title = activeServerFilePath;
    }

    const profiles = data.profiles || [];
    if (!serverProfilesListEl) return;

    if (profiles.length === 0) {
      serverProfilesListEl.innerHTML = '<div class="empty-state">No servers configured in server.yaml.</div>';
      return;
    }

    serverProfilesListEl.innerHTML = '';
    profiles.forEach((p) => {
      const card = document.createElement('div');
      card.className = `config-card ${p.isActive ? 'is-default' : ''}`;
      const safeId = p.name.replace(/[^a-zA-Z0-9_-]/g, '_');

      card.innerHTML = `
        <div class="card-title-row">
          <div class="card-title-left">
            <span class="card-name">☁️ ${escapeHtml(p.name)}</span>
            ${p.isActive ? '<span class="card-badge default">ACTIVE</span>' : ''}
          </div>
        </div>
        <div class="card-details">
          <div class="card-row"><span class="card-label">URL:</span><span class="card-val">${escapeHtml(p.url)}</span></div>
          <div class="card-row"><span class="card-label">API Key:</span><span class="card-val">${p.apiKey ? '••••••••' : '(none)'}</span></div>
        </div>
        <div id="srv-test-status-${safeId}" class="server-card-status hidden"></div>
        <div class="card-actions">
          ${!p.isActive ? `<button class="card-action-btn set-active-server-btn" data-name="${escapeHtml(p.name)}">Set Active</button>` : ''}
          <button class="card-action-btn clone-btn test-server-btn" data-name="${escapeHtml(p.name)}">🔌 Test</button>
          <button class="card-action-btn edit-server-btn" data-name="${escapeHtml(p.name)}">Edit</button>
          <button class="card-action-btn delete delete-server-btn" data-name="${escapeHtml(p.name)}">Delete</button>
        </div>
      `;

      const setActBtn = card.querySelector('.set-active-server-btn');
      if (setActBtn) {
        setActBtn.addEventListener('click', () => {
          vscode.postMessage({ type: 'activate_server_profile', name: p.name });
        });
      }

      card.querySelector('.test-server-btn').addEventListener('click', () => {
        const statusEl = card.querySelector(`#srv-test-status-${safeId}`);
        if (statusEl) {
          statusEl.className = 'server-card-status testing';
          statusEl.textContent = '🔄 Testing connection...';
        }
        vscode.postMessage({
          type: 'test_server_connection',
          fromModal: false,
          name: p.name,
          url: p.url,
          apiKey: p.apiKey,
        });
      });

      card.querySelector('.edit-server-btn').addEventListener('click', () => {
        editingServerOriginalName = p.name;
        if (serverModalTitle) serverModalTitle.textContent = `Edit Server Profile: ${p.name}`;
        serverInputName.value = p.name;
        serverInputName.disabled = false;
        serverInputUrl.value = p.url || '';
        serverInputApiKey.value = p.apiKey || '';
        serverInputActive.checked = !!p.isActive;
        if (serverModalTestResult) {
          serverModalTestResult.textContent = '';
          serverModalTestResult.className = 'test-result-badge';
        }
        serverModal.classList.remove('hidden');
      });

      card.querySelector('.delete-server-btn').addEventListener('click', () => {
        vscode.postMessage({ type: 'delete_server_profile', name: p.name });
      });

      serverProfilesListEl.appendChild(card);
    });
  }

  function startWorkflowPolling(wfId) {
    if (!workflowStateMap[wfId]) workflowStateMap[wfId] = {};
    if (workflowStateMap[wfId].pollTimer) {
      clearInterval(workflowStateMap[wfId].pollTimer);
    }
    workflowStateMap[wfId].pollTimer = setInterval(() => {
      vscode.postMessage({ type: 'get_workflow_status', id: wfId });
    }, 2500);
  }

  function stopWorkflowPolling(wfId) {
    if (workflowStateMap[wfId] && workflowStateMap[wfId].pollTimer) {
      clearInterval(workflowStateMap[wfId].pollTimer);
      workflowStateMap[wfId].pollTimer = null;
    }
  }

  function updateWorkflowStatusUI(wfId, stateObj) {
    const badgeEl = document.getElementById(`wf-status-badge-${wfId}`);
    const stopBtn = document.getElementById(`wf-stop-btn-${wfId}`);
    const runBtn = document.getElementById(`wf-run-btn-${wfId}`);
    if (!badgeEl) return;

    if (stateObj.running) {
      badgeEl.className = 'wf-status-badge running';
      badgeEl.textContent = stateObj.runId ? `🔄 RUNNING (${stateObj.runId.slice(0, 8)})` : '🔄 RUNNING...';
      if (stopBtn) stopBtn.classList.remove('hidden');
      if (runBtn) runBtn.disabled = true;
    } else {
      if (stopBtn) stopBtn.classList.add('hidden');
      if (runBtn) runBtn.disabled = false;
      if (stateObj.cancelled) {
        badgeEl.className = 'wf-status-badge failed';
        badgeEl.textContent = '⏹ CANCELLED';
      } else if (stateObj.latestLog) {
        const log = stateObj.latestLog;
        const st = String(log.status || '').toLowerCase();
        const isErr = st.includes('fail') || st.includes('error') || log.success === false;
        badgeEl.className = `wf-status-badge ${isErr ? 'failed' : 'completed'}`;
        const timeStr = log.completed_at || log.started_at || log.timestamp || '';
        const shortTime = timeStr ? ` • ${new Date(timeStr).toLocaleTimeString()}` : '';
        badgeEl.textContent = isErr ? `✖ FAILED${shortTime}` : `✔ COMPLETED${shortTime}`;
      } else if (stateObj.error) {
        badgeEl.className = 'wf-status-badge failed';
        badgeEl.textContent = '✖ ERROR';
      } else {
        badgeEl.className = 'wf-status-badge idle';
        badgeEl.textContent = 'IDLE';
      }
    }
  }

  function renderWorkflowLogsBox(wfId, ev) {
    const box = document.getElementById(`wf-logs-box-${wfId}`);
    if (!box) return;
    box.classList.remove('hidden');

    if (ev.error) {
      box.innerHTML = `<div style="color: #f87171;">✖ ${escapeHtml(ev.error)}</div>`;
      return;
    }

    const parts = [];
    if (ev.output && typeof ev.output === 'object' && Object.keys(ev.output).length > 0 && !ev.output.error) {
      const outText = ev.output.output || ev.output.result || ev.output.content || JSON.stringify(ev.output, null, 2);
      parts.push(`=== Latest Output ===\n${typeof outText === 'string' ? outText : JSON.stringify(outText, null, 2)}`);
    }
    if (ev.logs && typeof ev.logs === 'object') {
      const list = ev.logs.logs || ev.logs.executions || ev.logs.items || (Array.isArray(ev.logs) ? ev.logs : null);
      if (Array.isArray(list) && list.length > 0) {
        const formattedLogs = list.slice(0, 10).map((entry, idx) => {
          if (typeof entry === 'string') return entry;
          const ts = entry.timestamp || entry.started_at || entry.created_at || `#${idx + 1}`;
          const st = entry.status || (entry.success === false ? 'FAILED' : 'OK');
          const msg = entry.output || entry.result || entry.message || entry.logs || JSON.stringify(entry, null, 2);
          return `[${ts}] (${st})\n${typeof msg === 'string' ? msg : JSON.stringify(msg, null, 2)}`;
        }).join('\n----------------------------------------\n');
        parts.push(`=== Execution Logs (${list.length}) ===\n${formattedLogs}`);
      } else if (!ev.logs.error && Object.keys(ev.logs).length > 0) {
        parts.push(`=== Execution Logs ===\n${JSON.stringify(ev.logs, null, 2)}`);
      }
    }

    const combinedText = parts.length > 0 ? parts.join('\n\n') : 'No execution logs or output recorded yet for this workflow.';

    box.innerHTML = `
      <div class="wf-logs-header">
        <span>📋 Workflow Execution Logs & Output</span>
        <div style="display: flex; gap: 4px;">
          <button class="card-action-btn wf-logs-copy-btn">Copy</button>
          <button class="card-action-btn wf-logs-refresh-btn">🔄</button>
          <button class="card-action-btn wf-logs-close-btn">✕</button>
        </div>
      </div>
      <pre class="wf-logs-pre">${escapeHtml(combinedText)}</pre>
    `;

    const copyBtn = box.querySelector('.wf-logs-copy-btn');
    if (copyBtn) {
      copyBtn.addEventListener('click', () => window.copyToClipboard(combinedText, copyBtn));
    }
    const refBtn = box.querySelector('.wf-logs-refresh-btn');
    if (refBtn) {
      refBtn.addEventListener('click', () => {
        vscode.postMessage({ type: 'get_workflow_logs', id: wfId });
      });
    }
    const closeBtn = box.querySelector('.wf-logs-close-btn');
    if (closeBtn) {
      closeBtn.addEventListener('click', () => box.classList.add('hidden'));
    }
  }

  function renderWorkflowsList(workflows) {
    if (!workflowsListEl) return;

    if (!workflows || workflows.length === 0) {
      workflowsListEl.innerHTML = '<div class="empty-state">No remote workflows found on server or server offline.</div>';
      return;
    }

    workflowsListEl.innerHTML = '';
    workflows.forEach((w) => {
      const card = document.createElement('div');
      card.className = 'workflow-card';

      card.innerHTML = `
        <div class="workflow-header">
          <span class="workflow-name">⚡ ${escapeHtml(w.name)}</span>
          <div style="display: flex; align-items: center; gap: 6px;">
            <span id="wf-status-badge-${escapeHtml(w.id)}" class="wf-status-badge idle">IDLE</span>
            <span class="workflow-badge ${w.enabled ? 'enabled' : 'disabled'}">${w.enabled ? 'ENABLED' : 'DISABLED'}</span>
          </div>
        </div>
        <div class="card-details">
          <div class="card-row"><span class="card-label">ID:</span><span class="card-val">${escapeHtml(w.id)}</span></div>
          ${w.schedule ? `<div class="card-row"><span class="card-label">Schedule:</span><span class="card-val">${escapeHtml(JSON.stringify(w.schedule))}</span></div>` : ''}
          <div class="card-row"><span class="card-label">Agents:</span><span class="card-val">${w.agentsCount || 1}</span></div>
        </div>
        <div class="card-actions" style="flex-wrap: wrap;">
          <button id="wf-logs-btn-${escapeHtml(w.id)}" class="card-action-btn">📋 Fetch Logs</button>
          <button id="wf-status-btn-${escapeHtml(w.id)}" class="card-action-btn" title="Check Run Status">🔄 Status</button>
          <button id="wf-stop-btn-${escapeHtml(w.id)}" class="card-action-btn delete hidden">⏹ Stop</button>
          <button id="wf-run-btn-${escapeHtml(w.id)}" class="run-wf-btn" data-id="${escapeHtml(w.id)}" data-name="${escapeHtml(w.name)}">▶ Run Workflow</button>
        </div>
        <div id="wf-logs-box-${escapeHtml(w.id)}" class="wf-logs-box hidden"></div>
      `;

      card.querySelector(`#wf-run-btn-${w.id}`).addEventListener('click', () => {
        if (!workflowStateMap[w.id]) workflowStateMap[w.id] = {};
        workflowStateMap[w.id].running = true;
        workflowStateMap[w.id].triggeredByUser = true;
        updateWorkflowStatusUI(w.id, { running: true });
        vscode.postMessage({ type: 'run_workflow', id: w.id, name: w.name });
        startWorkflowPolling(w.id);
      });

      card.querySelector(`#wf-stop-btn-${w.id}`).addEventListener('click', () => {
        vscode.postMessage({ type: 'cancel_workflow', id: w.id });
      });

      card.querySelector(`#wf-status-btn-${w.id}`).addEventListener('click', () => {
        vscode.postMessage({ type: 'get_workflow_status', id: w.id });
      });

      card.querySelector(`#wf-logs-btn-${w.id}`).addEventListener('click', () => {
        const box = document.getElementById(`wf-logs-box-${w.id}`);
        if (box) {
          box.classList.remove('hidden');
          box.innerHTML = '<div style="color: #38bdf8;">🔄 Fetching workflow execution logs & output...</div>';
        }
        vscode.postMessage({ type: 'get_workflow_logs', id: w.id });
      });

      workflowsListEl.appendChild(card);

      // Query initial status from server
      vscode.postMessage({ type: 'get_workflow_status', id: w.id });
    });
  }

  // --- Handle messages from VS Code extension ---
  window.addEventListener('message', (event) => {
    const message = event.data;

    if (message.type === 'diff_applied') {
      const card = document.getElementById(`diff-card-${message.id}`);
      if (card) {
        card.classList.add('applied');
        card.querySelector('.diff-actions').innerHTML = '<span style="color: #34d399; font-weight: 500;">✔ Changes Applied</span>';
      }
      return;
    }

    if (message.type === 'clear') {
      messagesContainer.innerHTML = '';
      currentAssistantBubble = null;
      setActivity(false);
      return;
    }

    if (message.type === 'fetch_provider_models_result') {
      if (message.success && Array.isArray(message.models)) {
        llmModelDatalist.innerHTML = '';
        message.models.forEach((m) => {
          const opt = document.createElement('option');
          opt.value = m;
          llmModelDatalist.appendChild(opt);
        });
        llmModelsStatus.textContent = `\u2714 Loaded ${message.models.length} models. Type or select from dropdown list.`;
        llmModelsStatus.className = 'hint-status success';
        if (!llmInputModel.value && message.models.length > 0) {
          llmInputModel.value = message.models[0];
        }
      } else {
        llmModelsStatus.textContent = `\u2716 ${message.error || 'Failed to load models'}`;
        llmModelsStatus.className = 'hint-status error';
      }
      return;
    }

    if (message.type === 'test_llm_api_result') {
      if (message.success) {
        llmTestResult.textContent = `\u2714 ${message.message}`;
        llmTestResult.className = 'test-result-badge success';
      } else {
        llmTestResult.textContent = `\u2716 ${message.message}`;
        llmTestResult.className = 'test-result-badge error';
      }
      return;
    }

    if (message.type === 'llm_config_data') {
      renderLlmList(message);
      return;
    }

    if (message.type === 'mcp_config_data') {
      renderMcpList(message);
      return;
    }

    if (message.type === 'web_search_config_data') {
      populateWebSearchForm(message);
      return;
    }

    if (message.type === 'env_file_data') {
      if (envFilePathEl && message.filePath) {
        envFilePathEl.textContent = message.filePath;
      }
      if (envFileEditor && typeof message.content === 'string') {
        envFileEditor.value = message.content;
      }
      if (envSaveStatus) {
        if (message.error) {
          envSaveStatus.textContent = `✖ Failed: ${message.error}`;
          envSaveStatus.className = 'hint-status error';
        } else if (message.savedAt) {
          envSaveStatus.textContent = `✔ Saved .env at ${message.savedAt}`;
          envSaveStatus.className = 'hint-status success';
        } else {
          envSaveStatus.textContent = '';
          envSaveStatus.className = 'hint-status';
        }
      }
      return;
    }

    if (message.type === 'skills_data') {
      renderSkillsList(message);
      return;
    }

    if (message.type === 'skills_changed') {
      updateAttachedSkillsChips(message.activeSkills);
      return;
    }

    if (message.type === 'memory_archives_data') {
      renderMemoryArchives(message.archives);
      return;
    }

    if (message.type === 'server_config_data') {
      renderServerProfiles(message);
      return;
    }

    if (message.type === 'test_mcp_server_result') {
      if (message.fromModal && mcpModalToolsResult) {
        renderMcpToolsResultBox(mcpModalToolsResult, message);
      }
      if (message.serverName) {
        const safeId = message.serverName.replace(/[^a-zA-Z0-9_-]/g, '_');
        const cardBox = document.getElementById(`mcp-card-tools-${safeId}`);
        if (cardBox) {
          renderMcpToolsResultBox(cardBox, message);
        }
      }
      return;
    }

    if (message.type === 'test_server_connection_result') {
      if (message.fromModal && serverModalTestResult) {
        serverModalTestResult.textContent = `${message.success ? '✔' : '✖'} ${message.message}`;
        serverModalTestResult.className = `test-result-badge ${message.success ? 'success' : 'error'}`;
      }
      if (message.profileName) {
        const safeId = message.profileName.replace(/[^a-zA-Z0-9_-]/g, '_');
        const statusEl = document.getElementById(`srv-test-status-${safeId}`);
        if (statusEl) {
          statusEl.className = `server-card-status ${message.success ? 'success' : 'error'}`;
          statusEl.textContent = `${message.success ? '✔' : '✖'} ${message.message}`;
        }
      }
      return;
    }

    if (message.type === 'cli_config_data') {
      populateCliSettingsForm(message);
      return;
    }

    if (message.type === 'folder_picked' && message.path) {
      if (message.target === 'temp_dir' && cfgTempDir) {
        cfgTempDir.value = message.path;
        const config = collectCliSettingsFromForm();
        vscode.postMessage({ type: 'save_cli_config', config, silent: true });
      } else if (message.target === 'allowed_folder' && cfgAllowedFolderInput) {
        cfgAllowedFolderInput.value = message.path;
        addAllowedFolderFromInput();
      }
      return;
    }

    if (message.type === 'engine_state') {
      applyEngineUi(message.engine, message);
      return;
    }

    if (message.type === 'claude_settings_saved') {
      applyEngineUi(message.engine || activeEngine, message);
      if (claudeSaveStatusEl) {
        claudeSaveStatusEl.textContent = '✓ Claude Code settings saved & applied.';
        claudeSaveStatusEl.className = 'hint-status success';
        setTimeout(() => {
          if (claudeSaveStatusEl) claudeSaveStatusEl.textContent = '';
        }, 3000);
      }
      return;
    }

    if (message.type === 'claude_rules_data') {
      claudeRulesState = {
        allow: Array.isArray(message.allow) ? message.allow.slice() : [],
        ask: Array.isArray(message.ask) ? message.ask.slice() : [],
        deny: Array.isArray(message.deny) ? message.deny.slice() : [],
      };
      renderClaudeRulesList();
      if (message.savedAt && claudeSaveStatusEl) {
        claudeSaveStatusEl.textContent = `✓ Saved permission rules to .claude/settings.local.json (${message.savedAt})`;
        claudeSaveStatusEl.className = 'hint-status success';
      }
      return;
    }

    if (message.type === 'attachments_picked' || message.type === 'clipboard_attachments') {
      addStagedAttachments(message.items || []);
      promptInput.focus();
      return;
    }

    if (message.type === 'workspace_files_result') {
      if (atMentionState.open && message.requestId === atMentionState.reqSeq) {
        atMentionState.items = Array.isArray(message.files) ? message.files : [];
        atMentionState.activeIdx = 0;
        renderAtMentionPopup();
      }
      return;
    }

    if (message.type !== 'agent_event') return;
    const ev = message.event;

    switch (ev.event) {
      case 'engine_changed':
        applyEngineUi(ev.engine, ev);
        break;

      case 'claude_auth_status':
        claudeLoggedInState = !!ev.loggedIn;
        renderClaudeBanner();
        if (claudeLoggedInState && activeEngine === 'claude' && !isGenerating) {
          updateStatusBadge('ready');
        }
        break;

      case 'claude_rate_limit':
        if (ev.rateLimit) {
          claudeRateLimitState = ev.rateLimit;
          renderClaudeQuotaUi();
        }
        break;

      case 'ready':
      case 'status':
        if (ev.engine) applyEngineUi(ev.engine);
        if (ev.effort !== undefined && activeEngine === 'claude') {
          activeClaudeEffort = String(ev.effort || '');
          if (effortSelect && effortSelect.value !== activeClaudeEffort) {
            effortSelect.value = activeClaudeEffort;
          }
        }
        if (!isGenerating) {
          if (activeEngine === 'claude' && claudeLoggedInState === false) {
            updateStatusBadge('error', 'Login Required');
          } else if (activeEngine === 'claude' && claudeAvailableState === false) {
            updateStatusBadge('error', 'CLI Not Found');
          } else {
            updateStatusBadge('ready');
          }
        }
        if (ev.toolsCount !== undefined && toolsBadge) {
          toolsBadge.textContent = `${ev.toolsCount} tools`;
        }
        if (typeof ev.ragConfigured === 'boolean') updateRagModeOption(ev.ragConfigured);
        if (ev.mode) modeSelect.value = ev.mode;
        if (ev.model && modelSelect.value !== ev.model) {
          activeSelectedProfile = ev.model;
          if (Array.from(modelSelect.options).some(o => o.value === ev.model)) modelSelect.value = ev.model;
        }
        if (ev.resolvedLlmFile) {
          activeLlmFilePath = ev.resolvedLlmFile;
          llmFilePathEl.textContent = activeLlmFilePath;
          llmFilePathEl.title = activeLlmFilePath;
        }
        if (ev.activeSkills) {
          updateAttachedSkillsChips(ev.activeSkills);
        }
        if (ev.usage) {
          sessionUsage.prompt = Number(ev.usage.promptTokens || 0);
          sessionUsage.completion = Number(ev.usage.completionTokens || 0);
          sessionUsage.total = Number(ev.usage.totalTokens || (sessionUsage.prompt + sessionUsage.completion));
          if (ev.usage.estimatedCostUsd !== undefined) {
            sessionUsage.costUsd = Number(ev.usage.estimatedCostUsd);
          }
          if (ev.usage.rateDescription) {
            sessionUsage.rateDescription = String(ev.usage.rateDescription);
          }
          updateTokensBadge();
        }
        if (Array.isArray(ev.backgroundTasks)) {
          updateActiveBackgroundTasks(ev.backgroundTasks);
        }
        if (Array.isArray(ev.history) && ev.history.length > 0) {
          renderRestoredSessionMessages(ev.history, !!ev.isTurnActive, false);
        } else if (ev.isTurnActive && !isGenerating) {
          setActivity(true, 'Agent is processing...');
        }
        break;

      case 'session_loaded': {
        const force = explicitSessionLoadRequested;
        explicitSessionLoadRequested = false;
        renderRestoredSessionMessages(ev.messages || [], !!ev.isTurnActive, force);
        vscode.postMessage({ type: 'list_sessions' });
        break;
      }

      case 'sessions_list': {
        renderSavedSessionsList(ev.sessions || [], ev.activeSessionId);
        break;
      }

      case 'session_saved': {
        vscode.postMessage({ type: 'list_sessions' });
        break;
      }

      case 'models':
        if (ev.models && Array.isArray(ev.models)) {
          modelSelect.innerHTML = '';
          let matched = false;
          if (ev.engine === 'claude' || activeEngine === 'claude') {
            claudeModelsMeta = {};
          }
          ev.models.forEach((m) => {
            if (m.pricing || m.ctxAndPricing) {
              knownModelsPricing[m.name] = m.pricing || m.ctxAndPricing;
            }
            if (ev.engine === 'claude' || activeEngine === 'claude') {
              claudeModelsMeta[m.name] = m;
            }
            const opt = document.createElement('option');
            opt.value = m.name;
            if (ev.engine === 'claude' || activeEngine === 'claude') {
              const versionTag = m.resolvedModel || (m.displayName !== m.name ? m.name : '');
              opt.textContent = versionTag && m.displayName && !m.displayName.includes(versionTag)
                ? `${m.displayName} (${versionTag})`
                : (m.displayName || m.name);
              if (m.description) opt.title = m.description;
            } else {
              const badge = m.ctxAndPricing ? ` [${m.ctxAndPricing}]` : '';
              opt.textContent = `${m.name} (${m.model || m.provider}${badge})`;
            }
            if ((activeSelectedProfile && m.name === activeSelectedProfile) || (!activeSelectedProfile && m.isDefault)) {
              opt.selected = true;
              matched = true;
            }
            modelSelect.appendChild(opt);
          });
          if (!matched && ev.models.length > 0) {
            const fallback = ev.models.find((m) => m.isDefault) || ev.models[0];
            modelSelect.value = fallback.name;
            activeSelectedProfile = fallback.name;
            vscode.postMessage({ type: 'set_model', model: fallback.name });
          } else if (modelSelect.value) {
            activeSelectedProfile = modelSelect.value;
          }
          if (ev.engine === 'claude' || activeEngine === 'claude') {
            updateEffortDropdownForModel(modelSelect.value);
          }
        }
        break;

      


      case 'skills_changed':
        if (ev.activeSkills) {
          updateAttachedSkillsChips(ev.activeSkills);
        }
        if (ev.usage) {
          sessionUsage.prompt = Number(ev.usage.promptTokens || 0);
          sessionUsage.completion = Number(ev.usage.completionTokens || 0);
          sessionUsage.total = Number(ev.usage.totalTokens || (sessionUsage.prompt + sessionUsage.completion));
          if (ev.usage.estimatedCostUsd !== undefined) {
            sessionUsage.costUsd = Number(ev.usage.estimatedCostUsd);
          }
          if (ev.usage.rateDescription) {
            sessionUsage.rateDescription = String(ev.usage.rateDescription);
          }
          updateTokensBadge();
        }
        break;

      case 'context_compressed': {
        const bubble = getOrCreateAssistantBubble();
        bubble.innerHTML += `<div style="font-size: 11px; color: #a5b4fc; margin: 4px 0;">⚡ [Context Compressed] ${ev.originalTokens} → ${ev.compressedTokens} tokens (${ev.compressedTurnCount} turns archived into Episodic Memory)</div>`;
        if (isGenerating) {
          updateActivityStep('Context compressed — resuming agent...', { waitingApproval: false });
        }
        scrollToBottom();
        break;
      }

      case 'memory_retrieved': {
        const bubble = getOrCreateAssistantBubble();
        bubble.innerHTML += `<div style="font-size: 11px; color: #c084fc; margin: 4px 0;">🧠 [Episodic Memory] Recalled ${ev.recalledTurnCount} historical turns (Archive: ${escapeHtml(ev.archiveId || '')})</div>`;
        scrollToBottom();
        break;
      }

      case 'memory_archived': {
        vscode.postMessage({ type: 'get_memory_archives' });
        break;
      }

      case 'workflows':
        renderWorkflowsList(ev.workflows);
        break;

      case 'workflow_run_started': {
        if (ev.workflowId) {
          if (!workflowStateMap[ev.workflowId]) workflowStateMap[ev.workflowId] = {};
          workflowStateMap[ev.workflowId].running = true;
          workflowStateMap[ev.workflowId].runId = ev.runId;
          updateWorkflowStatusUI(ev.workflowId, { running: true, runId: ev.runId });
          startWorkflowPolling(ev.workflowId);
        }
        break;
      }

      case 'workflow_status': {
        if (ev.workflowId) {
          const wfId = ev.workflowId;
          const prev = workflowStateMap[wfId] || {};
          const wasRunning = !!prev.running;
          prev.running = !!ev.running;
          updateWorkflowStatusUI(wfId, ev);
          if (!ev.running) {
            stopWorkflowPolling(wfId);
            if (wasRunning && prev.triggeredByUser) {
              prev.triggeredByUser = false;
              vscode.postMessage({ type: 'get_workflow_logs', id: wfId });
            }
          }
        }
        break;
      }

      case 'workflow_logs': {
        if (ev.workflowId) {
          renderWorkflowLogsBox(ev.workflowId, ev);
        }
        break;
      }

      case 'mode_changed':
        if (typeof ev.ragConfigured === 'boolean') updateRagModeOption(ev.ragConfigured);
        modeSelect.value = ev.mode;
        break;
      case 'config_reloaded':
        if (typeof ev.ragConfigured === 'boolean') updateRagModeOption(ev.ragConfigured);
        if (ev.mode) modeSelect.value = ev.mode;
        break;
      case 'permissions_updated':
        if (cfgPermRead && typeof ev.autoApproveRead === 'boolean') cfgPermRead.checked = ev.autoApproveRead;
        if (cfgPermWrite && typeof ev.autoApproveWrite === 'boolean') cfgPermWrite.checked = ev.autoApproveWrite;
        if (cfgPermExecute && typeof ev.autoApproveExecute === 'boolean') cfgPermExecute.checked = ev.autoApproveExecute;
        if (cfgPermNetwork && typeof ev.autoApproveNetwork === 'boolean') cfgPermNetwork.checked = ev.autoApproveNetwork;
        break;

      case 'model_changed':
        const targetProfile = ev.profile || ev.model;
        if (targetProfile) {
          activeSelectedProfile = targetProfile;
          if (Array.from(modelSelect.options).some(o => o.value === targetProfile)) {
            modelSelect.value = targetProfile;
          }
        }
        break;

      case 'log':
        if (ev.message && isGenerating) {
          const line = String(ev.message).split(/\r?\n/)[0].slice(0, 120);
          updateActivityStep(line, { waitingApproval: false });
        }
        break;

      case 'start': {
        setActivity(true, 'Agent thinking...', { resetTurn: true });
        currentAssistantBubble = null;
        activeTurnTodoCard = null;
        if (ev.id) {
          const userMsgs = messagesContainer.querySelectorAll('.message.user');
          if (userMsgs.length > 0) {
            userMsgs[userMsgs.length - 1].dataset.turnId = String(ev.id);
          }
        }
        break;
      }

      case 'turn_rewound': {
        setActivity(false);
        if (Array.isArray(ev.messages)) {
          renderRestoredSessionMessages(ev.messages, false, true);
        }
        const restored = Array.isArray(ev.restoredFiles) ? ev.restoredFiles : [];
        const deleted = Array.isArray(ev.deletedFiles) ? ev.deletedFiles : [];
        const summaryParts = [];
        if (restored.length > 0) summaryParts.push(`restored ${restored.length} file(s)`);
        if (deleted.length > 0) summaryParts.push(`removed ${deleted.length} created file(s)`);
        const note = summaryParts.length > 0 ? summaryParts.join(', ') : 'conversation rolled back';
        const bubble = getOrCreateAssistantBubble();
        bubble.innerHTML = `<div style="font-size: 11.5px; color: #34d399;">↩ Rewound to checkpoint: ${escapeHtml(note)}.</div>`;
        currentAssistantBubble = null;
        scrollToBottom();
        if (!cancelledActiveTurn && promptQueue.length > 0) {
          const nextQueued = promptQueue.shift();
          renderPromptQueueTray();
          setTimeout(() => {
            if (!isGenerating && nextQueued) {
              dispatchPromptPayload(nextQueued, false);
            }
          }, 60);
        }
        cancelledActiveTurn = false;
        break;
      }

      case 'plan':
        renderTodoPlanCard(ev.plan, ev.tasksFile || 'tasks.md');
        currentAssistantBubble = null;
        break;

      case 'chunk': {
        const bubble = getOrCreateAssistantBubble();
        bubble.dataset.rawMarkdown = (bubble.dataset.rawMarkdown || '') + (ev.text || '');
        bubble.innerHTML += formatSimpleMarkdown(ev.text || '');
        if (isGenerating) {
          const now = Date.now();
          if (now - lastChunkUiUpdate > 600 || baseActivityText !== 'Streaming response...') {
            lastChunkUiUpdate = now;
            updateActivityStep('Streaming response...', { waitingApproval: false });
          } else {
            stepStartTime = now;
          }
        }
        scrollToBottom();
        break;
      }

      case 'tool_result':
        lastTurnToolCount++;
        renderToolCard(ev);
        currentAssistantBubble = null;
        if (isGenerating) {
          updateActivityStep(`Tool ${ev.tool || 'call'} completed — agent thinking...`, { waitingApproval: false });
        }
        break;

      case 'diff':
        renderDiffCard(ev);
        break;

      case 'subagent_start':
        renderSubAgentCard(ev);
        setActivity(true, `Sub-agent ${ev.subagent} executing...`);
        break;

      case 'subagent_done':
        setActivity(true, 'Synthesizing sub-agent results...');
        break;

      case 'background_task_started':
      case 'background_task_progress':
        if (Array.isArray(ev.activeTasks)) {
          updateActiveBackgroundTasks(ev.activeTasks);
        }
        break;

      case 'background_task_done':
        updateActiveBackgroundTasks(Array.isArray(ev.activeTasks) ? ev.activeTasks : []);
        renderBackgroundTaskDoneCard(ev);
        break;

      case 'permission_request':
        renderPermissionCard(ev);
        if ((ev.tool || ev.toolName) === 'AskUserQuestion') {
          setActivity(true, 'Waiting for your answer...', { waitingApproval: true });
        } else {
          setActivity(true, `Waiting for approval: ${ev.tool || ev.toolName || 'tool'}`, { waitingApproval: true });
        }
        break;

      case 'ide_diff_request':
        renderIdeDiffApprovalCard(ev);
        setActivity(true, `Reviewing diff: ${ev.tabName || ev.filePath || 'file'}`, { waitingApproval: true });
        break;

      case 'ide_diff_resolved': {
        const existingCard = ev.diffId ? document.getElementById(`ide-diff-${ev.diffId}`) : null;
        if (existingCard) existingCard.remove();
        break;
      }

      case 'process_closed': {
        const wasBusy = isGenerating;
        updateActiveBackgroundTasks([]);
        setActivity(false, '', { keepBadge: true });
        updateStatusBadge('error', 'Disconnected');
        if (wasBusy) {
          const errBubble = getOrCreateAssistantBubble();
          errBubble.innerHTML += `
            <div class="error-card">
              <div><strong>⚠️ Agent process disconnected</strong> (exit code ${escapeHtml(String(ev.code ?? 'unknown'))}). Send a prompt or click Restart to resume.</div>
              <div style="display:flex; gap:6px; flex-wrap:wrap; margin-top:6px;">
                <button class="error-action-btn" onclick="vscodeRestartAgent()">🔄 Restart Agent</button>
              </div>
            </div>
          `;
          currentAssistantBubble = null;
          scrollToBottom();
        }
        break;
      }

      case 'error': {
        setActivity(false, '', { keepBadge: true });
        const errBubble = getOrCreateAssistantBubble();
        const msg = ev.message || 'Unknown error occurred.';
        const isClaudeEngine = ev.engine === 'claude' || activeEngine === 'claude';
        const isClaudeLoginErr = isClaudeEngine && (ev.code === 'CLAUDE_AUTH' || /not logged in|please run.*\/?login|claude login/i.test(msg));
        const isClaudeMissing = ev.code === 'CLAUDE_NOT_FOUND' || (isClaudeEngine && /not found/i.test(msg));
        const isAuthError = !isClaudeEngine && (msg.includes('AuthenticationException') || msg.includes('API key') || msg.includes('401') || msg.includes('Unauthorized'));
        const isCliMissing = !isClaudeEngine && (ev.code === 'ENOENT' || msg.includes('ENOENT') || msg.includes('not found'));

        if (isClaudeMissing) {
          claudeAvailableState = false;
          renderClaudeBanner();
        } else if (isClaudeLoginErr) {
          claudeLoggedInState = false;
          renderClaudeBanner();
        } else if (isCliMissing && statusBadge) {
          statusBadge.textContent = 'CLI Not Found';
          statusBadge.className = 'badge error';
        } else {
          updateStatusBadge('ready');
        }

        let actionButtonsHtml = '';
        if (isClaudeLoginErr) {
          actionButtonsHtml = `
            <div style="display:flex; gap:6px; flex-wrap:wrap; margin-top:6px;">
              <button class="error-action-btn" onclick="window.claudeAuthLogin()">🔑 Sign in (claude auth login)</button>
              <button class="error-action-btn" onclick="vscodeRestartAgent()">🔄 Reconnect</button>
              <button class="error-action-btn" onclick="window.switchEngineFromBanner('tealkit')">← Switch to TealKit</button>
            </div>`;
        } else if (isClaudeMissing) {
          actionButtonsHtml = `
            <div style="display:flex; gap:6px; flex-wrap:wrap; margin-top:6px;">
              <button class="error-action-btn" onclick="window.claudeInstallCli()">⬇ Install Claude CLI</button>
              <button class="error-action-btn" onclick="window.switchTab('settings')">⚙ Claude Settings</button>
              <button class="error-action-btn" onclick="vscodeRestartAgent()">🔄 Retry</button>
              <button class="error-action-btn" onclick="window.switchEngineFromBanner('tealkit')">← Switch to TealKit</button>
            </div>`;
        } else if (isCliMissing) {
          actionButtonsHtml = `
            <div style="display:flex; gap:6px; flex-wrap:wrap; margin-top:6px;">
              <button class="error-action-btn" onclick="vscodeOpenCliSettings()">⚙ Set tealkit.cliPath</button>
              <button class="error-action-btn" onclick="vscodeRestartAgent()">🔄 Retry</button>
            </div>`;
        } else if (isAuthError) {
          actionButtonsHtml = `<button class="error-action-btn" onclick="window.switchTab('llms')">⚙ Open LLM Settings to configure API Key</button>`;
        }

        let errorHtml = `
          <div class="error-card">
            <div><strong>⚠️ Agent Error:</strong> ${escapeHtml(msg)}</div>
            ${actionButtonsHtml}
          </div>
        `;
        errBubble.innerHTML += errorHtml;
        if (ev.checkpoint && ev.checkpoint.turnId && activeEngine !== 'claude') {
          const cpTurnId = String(ev.checkpoint.turnId);
          const cpFiles = Array.isArray(ev.checkpoint.files) ? ev.checkpoint.files.length : 0;
          const userMsgEl = Array.from(messagesContainer.querySelectorAll('.message.user')).find(
            (el) => el.dataset.turnId === cpTurnId
          );
          const uFooter = userMsgEl?.querySelector('.msg-footer');
          if (uFooter && !uFooter.querySelector('.msg-rewind-btn')) {
            const rwBtn = document.createElement('button');
            rwBtn.className = 'msg-copy-btn msg-rewind-btn';
            rwBtn.title = cpFiles > 0
              ? `Rewind conversation and restore ${cpFiles} file(s) modified in this turn`
              : 'Rewind conversation back to before this turn';
            rwBtn.innerHTML = `<span>↩ Rewind${cpFiles > 0 ? ` (${cpFiles})` : ''}</span>`;
            rwBtn.addEventListener('click', (e) => {
              e.stopPropagation();
              vscode.postMessage({ type: 'rewind_turn', turnId: cpTurnId });
            });
            uFooter.appendChild(rwBtn);
          }
        }
        currentAssistantBubble = null;
        scrollToBottom();
        if (!cancelledActiveTurn && promptQueue.length > 0) {
          const nextQueued = promptQueue.shift();
          renderPromptQueueTray();
          setTimeout(() => {
            if (!isGenerating && nextQueued) {
              dispatchPromptPayload(nextQueued, false);
            }
          }, 60);
        }
        cancelledActiveTurn = false;
        break;
      }

      case 'cancelled':
        updateActiveBackgroundTasks([]);
        setActivity(false);
        currentAssistantBubble = null;
        break;

      case 'usage':
        if (ev.sessionTotalTokens !== undefined) {
          sessionUsage.prompt = Number(ev.sessionPromptTokens || 0);
          sessionUsage.completion = Number(ev.sessionCompletionTokens || 0);
          sessionUsage.total = Number(ev.sessionTotalTokens || 0);
        } else {
          sessionUsage.prompt += Number(ev.promptTokens || 0);
          sessionUsage.completion += Number(ev.completionTokens || 0);
          sessionUsage.total = sessionUsage.prompt + sessionUsage.completion;
        }
        if (ev.estimatedCostUsd !== undefined && ev.estimatedCostUsd !== null) {
          sessionUsage.costUsd = Number(ev.estimatedCostUsd);
        }
        if (ev.rateDescription) {
          sessionUsage.rateDescription = String(ev.rateDescription);
        }
        updateTokensBadge();
        break;

      case 'session_cleared':
        promptQueue = [];
        renderPromptQueueTray();
        messagesContainer.innerHTML = '';
        currentAssistantBubble = null;
        updateActiveBackgroundTasks([]);
        setActivity(false);
        resetSessionUsage();
        break;

      case 'steer_injected':
        updateActivityStep('↪ Steer injected into active turn...');
        break;

      case 'done': {
        const hadTools = lastTurnToolCount > 0;
        setActivity(false);
        if (ev.usage) {
          sessionUsage.prompt = Number(ev.usage.promptTokens || sessionUsage.prompt);
          sessionUsage.completion = Number(ev.usage.completionTokens || sessionUsage.completion);
          sessionUsage.total = Number(ev.usage.totalTokens || (sessionUsage.prompt + sessionUsage.completion));
          if (ev.usage.estimatedCostUsd !== undefined && ev.usage.estimatedCostUsd !== null) {
            sessionUsage.costUsd = Number(ev.usage.estimatedCostUsd);
          }
          if (ev.usage.rateDescription) {
            sessionUsage.rateDescription = String(ev.usage.rateDescription);
          }
          updateTokensBadge();
        }
        if (ev.response && (!currentAssistantBubble || !currentAssistantBubble.innerText.trim())) {
          const bubble = getOrCreateAssistantBubble();
          bubble.dataset.rawMarkdown = ev.response;
          bubble.innerHTML = formatSimpleMarkdown(ev.response);
        }
        if (currentAssistantBubble) {
          const rawFinal = (currentAssistantBubble.dataset.rawMarkdown || currentAssistantBubble.innerText || '').trim();
          const looksTruncated =
            rawFinal.length > 0 &&
            ((rawFinal.length <= 60 && !/[.!?`\]"')]$/.test(rawFinal)) ||
              (hadTools && rawFinal.length <= 25));
          if (looksTruncated) {
            const footer = currentAssistantBubble.parentElement?.querySelector('.msg-footer');
            if (footer && !footer.querySelector('.msg-continue-btn')) {
              const contBtn = document.createElement('button');
              contBtn.className = 'msg-copy-btn msg-continue-btn';
              contBtn.title = 'Response appears truncated — click to continue';
              contBtn.innerHTML = '<span>▶ Continue</span>';
              contBtn.addEventListener('click', (e) => {
                e.stopPropagation();
                window.sendQuickPrompt('continue');
              });
              footer.appendChild(contBtn);
            }
          }
        }
        if (ev.checkpoint && ev.checkpoint.turnId && activeEngine !== 'claude') {
          const cpTurnId = String(ev.checkpoint.turnId);
          const cpFiles = Array.isArray(ev.checkpoint.files) ? ev.checkpoint.files.length : 0;
          const userMsgEl = Array.from(messagesContainer.querySelectorAll('.message.user')).find(
            (el) => el.dataset.turnId === cpTurnId
          );
          const uFooter = userMsgEl?.querySelector('.msg-footer');
          if (uFooter && !uFooter.querySelector('.msg-rewind-btn')) {
            const rwBtn = document.createElement('button');
            rwBtn.className = 'msg-copy-btn msg-rewind-btn';
            rwBtn.title = cpFiles > 0
              ? `Rewind conversation and restore ${cpFiles} file(s) modified in this turn`
              : 'Rewind conversation back to before this turn';
            rwBtn.innerHTML = `<span>↩ Rewind${cpFiles > 0 ? ` (${cpFiles})` : ''}</span>`;
            rwBtn.addEventListener('click', (e) => {
              e.stopPropagation();
              vscode.postMessage({ type: 'rewind_turn', turnId: cpTurnId });
            });
            uFooter.appendChild(rwBtn);
          }
        }
        currentAssistantBubble = null;
        scrollToBottom();
        if (!cancelledActiveTurn && promptQueue.length > 0) {
          const nextQueued = promptQueue.shift();
          renderPromptQueueTray();
          setTimeout(() => {
            if (!isGenerating && nextQueued) {
              dispatchPromptPayload(nextQueued, false);
            }
          }, 60);
        }
        cancelledActiveTurn = false;
        break;
      }
    }
  });

  window.vscodeOpenCliSettings = function () {
    vscode.postMessage({ type: 'open_settings' });
  };

  window.vscodeRestartAgent = function () {
    if (statusBadge) {
      statusBadge.textContent = 'Restarting...';
      statusBadge.className = 'badge';
    }
    vscode.postMessage({ type: 'restart_agent' });
  };

  function renderTodoPlanCard(plan, tasksFileName) {
    const steps = Array.isArray(plan?.steps) ? plan.steps : [];
    if (steps.length === 0) return;

    const doneCount = steps.filter((s) => s.status === 'completed').length;
    const card = activeTurnTodoCard || document.createElement('details');
    const isNew = !activeTurnTodoCard;
    if (isNew) {
      card.className = 'tool-card todo-card';
      card.open = true;
      activeTurnTodoCard = card;
    }

    const itemsHtml = steps.map((s) => {
      const st = String(s.status || 'pending');
      const box = st === 'completed' ? '[x]' : st === 'in_progress' ? '[-]' : st === 'cancelled' ? '[~]' : '[ ]';
      return `<div class="todo-item todo-${escapeHtml(st)}"><span class="todo-box">${box}</span><span class="todo-text">${escapeHtml(s.description || s.id || '')}</span></div>`;
    }).join('');

    card.innerHTML = `
      <summary class="tool-summary">
        <span>📋</span>
        <span class="tool-name">write_todos (${escapeHtml(tasksFileName || 'tasks.md')})</span>
        <span class="tool-duration">${doneCount}/${steps.length} done</span>
      </summary>
      <div class="todo-list">${itemsHtml}</div>
      <div class="todo-footer">
        <button type="button" class="mini-chip-btn" onclick="openTasksFile()">📄 Open ${escapeHtml(tasksFileName || 'tasks.md')}</button>
      </div>
    `;

    if (isNew) {
      messagesContainer.appendChild(card);
    }
    scrollToBottom();
  }

  function renderToolCard(ev) {
    const card = document.createElement('details');
    card.className = 'tool-card';
    const outputStr = typeof ev.output === 'object' ? JSON.stringify(ev.output, null, 2) : String(ev.output || '(no output)');
    card.innerHTML = `
      <summary class="tool-summary">
        <span>🔧</span>
        <span class="tool-name">${escapeHtml(ev.tool || 'tool')}</span>
        <span class="tool-duration">completed</span>
      </summary>
      <div class="tool-details-box">
        <div style="display: flex; justify-content: flex-end; padding: 4px 6px;">
          <button class="msg-copy-btn tool-copy-btn" title="Copy output">
            ${COPY_SVG}<span>Copy Output</span>
          </button>
        </div>
        <div class="tool-details">${escapeHtml(outputStr)}</div>
      </div>
    `;
    const copyBtn = card.querySelector('.tool-copy-btn');
    if (copyBtn) {
      copyBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        window.copyToClipboard(outputStr, copyBtn);
      });
    }
    messagesContainer.appendChild(card);
    scrollToBottom();
  }

  function renderDiffCard(ev) {
    diffCounter++;
    const cardId = `diff-${diffCounter}`;
    const card = document.createElement('div');
    card.className = 'diff-card';
    card.id = `diff-card-${cardId}`;

    const fileName = ev.path ? ev.path.split(/[\\/]/).pop() : 'modified_file';
    card.innerHTML = `
      <div class="diff-header">
        <span class="diff-title">🔀 ${escapeHtml(fileName)}</span>
      </div>
      <div style="font-size: 11px; color: var(--vscode-descriptionForeground);">
        File updated: <code>${escapeHtml(ev.path || '')}</code>
      </div>
      <div class="diff-actions">
        <button class="btn-review" id="review-${cardId}">🔀 Review Diff</button>
        <button class="btn-reject" id="reject-${cardId}">Dismiss</button>
      </div>
    `;
    messagesContainer.appendChild(card);
    scrollToBottom();

    document.getElementById(`review-${cardId}`).addEventListener('click', () => {
      vscode.postMessage({
        type: 'review_diff',
        path: ev.path,
        original: ev.original !== undefined ? ev.original : '',
        modified: ev.modified !== undefined ? ev.modified : '',
      });
    });

    document.getElementById(`reject-${cardId}`).addEventListener('click', () => {
      card.remove();
    });
  }

  let activeBgTasks = [];
  const bgTasksBar = document.getElementById('bg-tasks-bar');

  function updateActiveBackgroundTasks(tasks) {
    activeBgTasks = Array.isArray(tasks) ? tasks : [];
    renderBackgroundTasksBar();
  }

  function renderBackgroundTasksBar() {
    if (!bgTasksBar) return;
    if (!activeBgTasks || activeBgTasks.length === 0) {
      bgTasksBar.classList.add('hidden');
      bgTasksBar.innerHTML = '';
      return;
    }
    const itemsHtml = activeBgTasks.map((t) => {
      const desc = escapeHtml(String(t.description || t.taskId || 'Background task'));
      const toolTag = t.lastToolName ? ` <span class="bg-task-tool">${escapeHtml(String(t.lastToolName))}</span>` : '';
      const summary = t.summary && t.summary !== t.description
        ? `<div class="bg-task-summary">${escapeHtml(String(t.summary).slice(0, 140))}</div>`
        : '';
      return `
        <div class="bg-task-item">
          <div class="bg-task-row">
            <span class="bg-task-dot"></span>
            <span class="bg-task-desc">${desc}${toolTag}</span>
          </div>
          ${summary}
        </div>
      `;
    }).join('');
    bgTasksBar.innerHTML = `
      <div class="bg-tasks-header">
        <span>⏳ Background ${activeBgTasks.length === 1 ? 'Task' : `Tasks (${activeBgTasks.length})`} Running</span>
      </div>
      <div class="bg-tasks-list">${itemsHtml}</div>
    `;
    bgTasksBar.classList.remove('hidden');
  }

  function renderBackgroundTaskDoneCard(ev) {
    const status = String(ev.status || 'completed').toLowerCase();
    const icon = status === 'failed' ? '❌' : status === 'stopped' ? '⏹' : '✅';
    const statusLabel = status === 'failed' ? 'Failed' : status === 'stopped' ? 'Stopped' : 'Completed';
    const desc = String(ev.description || ev.taskId || 'Background task');
    const summary = String(ev.summary || '');
    const showSummary = summary && summary !== desc;

    const card = document.createElement('div');
    card.className = `bg-task-done-card bg-task-${escapeHtml(status)}`;
    card.innerHTML = `
      <div class="bg-task-done-header">
        <span>${icon} <strong>Background task ${escapeHtml(statusLabel)}</strong>: ${escapeHtml(desc)}</span>
      </div>
      ${showSummary ? `<div class="bg-task-done-summary">${escapeHtml(summary.slice(0, 300))}</div>` : ''}
      <div class="bg-task-done-actions">
        <button type="button" class="mini-chip-btn bg-task-continue-btn">▶ Continue with Results</button>
        ${ev.outputFile ? '<button type="button" class="mini-chip-btn bg-task-open-out-btn">📄 Open Output</button>' : ''}
      </div>
    `;

    const contBtn = card.querySelector('.bg-task-continue-btn');
    if (contBtn) {
      contBtn.addEventListener('click', () => {
        window.sendQuickPrompt(
          `Background task ${ev.taskId || ''} finished (${status}). Please review the results and continue.`
        );
      });
    }
    const openBtn = card.querySelector('.bg-task-open-out-btn');
    if (openBtn && ev.outputFile) {
      openBtn.addEventListener('click', () => {
        vscode.postMessage({ type: 'open_file', filePath: String(ev.outputFile) });
      });
    }

    messagesContainer.appendChild(card);
    currentAssistantBubble = null;
    scrollToBottom();
  }

  function renderSubAgentCard(ev) {
    const card = document.createElement('div');
    card.className = 'subagent-card';
    card.innerHTML = `
      <span class="subagent-badge">Sub-Agent</span>
      <span class="subagent-title"><strong>${escapeHtml(ev.subagent)}</strong>: ${escapeHtml(ev.task || 'Delegated task')}</span>
    `;
    messagesContainer.appendChild(card);
    scrollToBottom();
  }

  function renderAskUserQuestionCard(req, reqId, paramsObj) {
    const questions = Array.isArray(paramsObj.questions) ? paramsObj.questions : [];
    const card = document.createElement('div');
    card.className = 'approval-card ask-question-card';

    let bodyHtml = '';
    questions.forEach((q, qIdx) => {
      const qText = String(q.question || '');
      const header = q.header ? `<span class="ask-q-header">${escapeHtml(q.header)}</span>` : '';
      const isMulti = !!q.multiSelect;
      const inputType = isMulti ? 'checkbox' : 'radio';
      const opts = Array.isArray(q.options) ? q.options : [];
      const optsHtml = opts.map((opt, oIdx) => {
        const label = String(opt.label || opt.value || '');
        const desc = opt.description ? `<div class="ask-opt-desc">${escapeHtml(opt.description)}</div>` : '';
        const checked = !isMulti && oIdx === 0 ? 'checked' : '';
        return `
          <label class="ask-opt-row">
            <input type="${inputType}" name="ask-${escapeHtml(reqId)}-${qIdx}" value="${escapeHtml(label)}" ${checked} />
            <div class="ask-opt-text">
              <div class="ask-opt-label">${escapeHtml(label)}</div>
              ${desc}
            </div>
          </label>
        `;
      }).join('');

      bodyHtml += `
        <div class="ask-q-block" data-qidx="${qIdx}">
          <div class="ask-q-title">${header}<span>${escapeHtml(qText)}</span></div>
          <div class="ask-opts-list">${optsHtml}</div>
          <input type="text" class="ask-other-input" data-qidx="${qIdx}" placeholder="Or type a custom answer (optional)..." />
        </div>
      `;
    });

    card.innerHTML = `
      <div class="approval-header">
        <span class="approval-icon">❓</span>
        <span class="approval-title">${activeEngine === 'claude' ? 'Claude Question' : 'TealKit Question'}</span>
        <span class="approval-risk risk-read">INPUT</span>
      </div>
      <div class="approval-body ask-q-body">${bodyHtml}</div>
      <div class="approval-actions">
        <button type="button" class="btn-approve" id="ask-submit-${escapeHtml(reqId)}">✓ Submit Answers</button>
        <button type="button" class="btn-reject" id="ask-cancel-${escapeHtml(reqId)}">✕ Dismiss (Answer in Chat)</button>
      </div>
    `;
    messagesContainer.appendChild(card);
    currentAssistantBubble = null;
    scrollToBottom();

    const submitBtn = document.getElementById(`ask-submit-${reqId}`);
    if (submitBtn) {
      submitBtn.addEventListener('click', () => {
        const answers = {};
        const summaryLines = [];
        questions.forEach((q, qIdx) => {
          const qText = String(q.question || '');
          const otherInput = card.querySelector(`.ask-other-input[data-qidx="${qIdx}"]`);
          const customVal = otherInput ? otherInput.value.trim() : '';
          let answerVal = customVal;
          if (!answerVal) {
            const checkedEls = Array.from(card.querySelectorAll(`input[name="ask-${reqId}-${qIdx}"]:checked`));
            answerVal = checkedEls.map((el) => el.value).join(', ');
          }
          if (!answerVal && Array.isArray(q.options) && q.options[0]) {
            answerVal = String(q.options[0].label || '');
          }
          answers[qText] = answerVal;
          summaryLines.push(`${q.header || `Q${qIdx + 1}`}: ${answerVal}`);
        });

        const updatedInput = { ...paramsObj, answers };
        vscode.postMessage({
          type: 'permission_response',
          id: reqId,
          approved: true,
          tool: 'AskUserQuestion',
          updatedInput,
        });
        card.innerHTML = `
          <div class="approval-header">
            <span class="approval-icon">✓</span>
            <span class="approval-title">Answered Claude Question</span>
          </div>
          <div class="approval-body" style="font-size: 11.5px; color: var(--vscode-descriptionForeground);">
            ${summaryLines.map((l) => `<div>• ${escapeHtml(l)}</div>`).join('')}
          </div>
        `;
        if (isGenerating && document.querySelectorAll('.approval-card .btn-approve').length === 0) {
          updateActivityStep('Submitted answer — Claude continuing...', { waitingApproval: false });
        }
      });
    }

    const cancelBtnEl = document.getElementById(`ask-cancel-${reqId}`);
    if (cancelBtnEl) {
      cancelBtnEl.addEventListener('click', () => {
        vscode.postMessage({
          type: 'permission_response',
          id: reqId,
          approved: false,
          tool: 'AskUserQuestion',
        });
        card.remove();
        if (isGenerating && document.querySelectorAll('.approval-card .btn-approve').length === 0) {
          updateActivityStep('Dismissed question — resuming...', { waitingApproval: false });
        }
      });
    }
  }

  function renderIdeDiffApprovalCard(ev) {
    const diffId = String(ev.diffId || `d_${Date.now()}`);
    const existing = document.getElementById(`ide-diff-${diffId}`);
    if (existing) existing.remove();
    const card = document.createElement('div');
    card.className = 'approval-card ide-diff-card';
    card.id = `ide-diff-${diffId}`;
    const fileLabel = ev.tabName || ev.filePath || 'Proposed Edit';
    card.innerHTML = `
      <div class="approval-header">
        <span class="approval-icon">🔀</span>
        <span class="approval-title">Review Native IDE Diff</span>
        <span class="approval-risk risk-write">DIFF</span>
      </div>
      <div class="approval-body">
        <div class="approval-row"><strong>File:</strong> <code>${escapeHtml(fileLabel)}</code></div>
        <div style="font-size: 11px; color: var(--vscode-descriptionForeground);">Inspect the side-by-side diff in your IDE editor, then accept or reject the edit below.</div>
      </div>
      <div class="approval-actions">
        <button type="button" class="btn-approve" id="ide-diff-accept-${escapeHtml(diffId)}">✓ Accept &amp; Save</button>
        <button type="button" class="btn-reject" id="ide-diff-reject-${escapeHtml(diffId)}">✕ Reject Diff</button>
      </div>
    `;
    messagesContainer.appendChild(card);
    currentAssistantBubble = null;
    scrollToBottom();

    const acceptBtn = document.getElementById(`ide-diff-accept-${diffId}`);
    if (acceptBtn) {
      acceptBtn.addEventListener('click', () => {
        vscode.postMessage({ type: 'ide_diff_decision', diffId, accepted: true });
        card.remove();
        if (isGenerating) updateActivityStep('Accepted diff — Claude continuing...', { waitingApproval: false });
      });
    }
    const rejectBtn = document.getElementById(`ide-diff-reject-${diffId}`);
    if (rejectBtn) {
      rejectBtn.addEventListener('click', () => {
        vscode.postMessage({ type: 'ide_diff_decision', diffId, accepted: false });
        card.remove();
        if (isGenerating) updateActivityStep('Rejected diff — Claude continuing...', { waitingApproval: false });
      });
    }
  }

  function renderPermissionCard(req) {
    const reqId = req.requestId || req.id;
    const toolName = req.tool || req.toolName || 'tool';
    const paramsObj = (req.parameters && typeof req.parameters === 'object') ? req.parameters : {};

    if (toolName === 'AskUserQuestion' && Array.isArray(paramsObj.questions) && paramsObj.questions.length > 0) {
      renderAskUserQuestionCard(req, reqId, paramsObj);
      return;
    }

    const card = document.createElement('div');
    card.className = 'approval-card';
    const paramsStr = typeof req.parameters === 'object' ? JSON.stringify(req.parameters, null, 2) : String(req.parameters || '{}');
    const isFileWrite =
      toolName === 'fs_write_file' ||
      toolName === 'fs_replace_text' ||
      toolName === 'Edit' ||
      toolName === 'Write' ||
      toolName === 'MultiEdit' ||
      !!req.diff;
    const diffTargetPath = (req.diff && req.diff.path) || paramsObj.path || paramsObj.file_path || '';
    card.innerHTML = `
      <div class="approval-header">
        <span class="approval-icon">⚠️</span>
        <span class="approval-title">Tool Approval Required</span>
        <span class="approval-risk risk-${escapeHtml(req.risk || 'execute')}">${escapeHtml(req.risk || 'execute')}</span>
      </div>
      <div class="approval-body">
        <div class="approval-row"><strong>Tool:</strong> <code>${escapeHtml(toolName)}</code></div>
        ${diffTargetPath ? `<div class="approval-row"><strong>File:</strong> <code>${escapeHtml(diffTargetPath)}</code></div>` : ''}
        <div class="approval-row"><strong>Parameters:</strong></div>
        <pre class="approval-params">${escapeHtml(paramsStr)}</pre>
      </div>
      <div class="approval-actions">
        ${isFileWrite ? `<button class="btn-review" id="showdiff-${reqId}">🔀 Show Diff</button>` : ''}
        <button class="btn-approve" id="approve-${reqId}">✓ Approve</button>
        <button class="btn-always" id="always-${reqId}">⚡ Always Allow</button>
        <button class="btn-reject" id="reject-${reqId}">✕ Reject</button>
      </div>
    `;
    messagesContainer.appendChild(card);
    currentAssistantBubble = null;
    scrollToBottom();

    const showDiffBtn = document.getElementById(`showdiff-${reqId}`);
    if (showDiffBtn) {
      showDiffBtn.addEventListener('click', () => {
        vscode.postMessage({
          type: 'review_diff',
          path: diffTargetPath,
          original: req.diff ? req.diff.original : undefined,
          modified: req.diff ? req.diff.modified : undefined,
          tool: toolName,
          parameters: paramsObj,
        });
      });
    }

    function resumeAfterApproval(actionLabel) {
      if (isGenerating && document.querySelectorAll('.approval-card').length === 0) {
        updateActivityStep(actionLabel, { waitingApproval: false });
      }
    }

    const approveBtn = document.getElementById(`approve-${reqId}`);
    if (approveBtn) {
      approveBtn.addEventListener('click', () => {
        vscode.postMessage({ type: 'permission_response', id: reqId, approved: true });
        card.remove();
        resumeAfterApproval(`Approved ${toolName} — executing...`);
      });
    }

    const alwaysBtn = document.getElementById(`always-${reqId}`);
    if (alwaysBtn) {
      alwaysBtn.addEventListener('click', () => {
        vscode.postMessage({ type: 'permission_response', id: reqId, approved: true, always: true, tool: toolName, risk: req.risk || 'execute' });
        card.remove();
        document.querySelectorAll('.approval-card').forEach((otherCard) => {
          const otherApprove = otherCard.querySelector('.btn-approve');
          if (otherApprove) otherApprove.click();
        });
        card.remove();
        resumeAfterApproval(`Always allowed ${toolName} — executing...`);
      });
    }

    const rejectBtn = document.getElementById(`reject-${reqId}`);
    if (rejectBtn) {
      rejectBtn.addEventListener('click', () => {
        vscode.postMessage({ type: 'permission_response', id: reqId, approved: false });
        card.remove();
        resumeAfterApproval(`Rejected ${toolName} — resuming agent...`);
      });
    }
  }
})();
