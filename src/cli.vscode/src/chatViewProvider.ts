import * as cp from 'child_process';
import * as fs from 'fs';
import * as os from 'os';
import * as vscode from 'vscode';
import * as path from 'path';
import { RpcEvent } from './agentProcess';
import { AgentBackendManager } from './agentBackend';
import { findNpmCliPath } from './claudeCodeBackend';
import { TealKitDiffManager } from './diffManager';
import {
  TealKitYamlConfigManager,
  LlmProfileItem,
  McpServerItem,
  ServerProfileItem,
  SkillItem,
  MemoryArchiveItem,
} from './yamlConfigManager';

export class TealKitChatViewProvider implements vscode.WebviewViewProvider {
  public static readonly viewType = 'tealkit.chatView';
  private _view?: vscode.WebviewView;
  private _activeSkills: string[] = [];
  private _claudeMissingPromptShown = false;

  constructor(
    private readonly _extensionUri: vscode.Uri,
    private readonly _agent: AgentBackendManager
  ) {
    this.registerAgentListeners();
  }

  public clearView(): void {
    this._view?.webview.postMessage({ type: 'clear' });
  }

  public refreshConfigsFromDisk(kind?: 'config' | 'llm' | 'mcp' | 'server' | 'websearch'): void {
    if (!this._view) return;
    if (!kind || kind === 'config') {
      const config = TealKitYamlConfigManager.loadCliConfig();
      this._view.webview.postMessage({ type: 'cli_config_data', ...config });
    }
    if (!kind || kind === 'llm') {
      const llmConfig = TealKitYamlConfigManager.loadLlmConfig();
      this._view.webview.postMessage({ type: 'llm_config_data', ...llmConfig });
    }
    if (!kind || kind === 'mcp') {
      const mcpConfig = TealKitYamlConfigManager.loadMcpConfig();
      this._view.webview.postMessage({
        type: 'mcp_config_data',
        ...mcpConfig,
        preconfiguredTools: TealKitYamlConfigManager.getPreconfiguredTools(),
      });
    }
    if (!kind || kind === 'websearch') {
      const wsConfig = TealKitYamlConfigManager.loadWebSearchConfig();
      this._view.webview.postMessage({ type: 'web_search_config_data', ...wsConfig });
    }
    if (!kind || kind === 'server') {
      const serverConfig = TealKitYamlConfigManager.loadServerConfig();
      this._view.webview.postMessage({ type: 'server_config_data', ...serverConfig });
      this._agent.listWorkflows();
    }
  }

  public resolveWebviewView(
    webviewView: vscode.WebviewView,
    _context: vscode.WebviewViewResolveContext,
    _token: vscode.CancellationToken
  ): void {
    this._view = webviewView;

    webviewView.webview.options = {
      enableScripts: true,
      localResourceRoots: [this._extensionUri],
    };

    webviewView.webview.html = this._getHtmlForWebview(webviewView.webview);

    webviewView.webview.onDidReceiveMessage(async (message: any) => {
      switch (message.type) {
        case 'prompt':
          this._agent.sendPrompt(message.text, {
            images: Array.isArray(message.images) ? message.images : [],
            attachments: Array.isArray(message.attachments) ? message.attachments : [],
            contextFiles: Array.isArray(message.contextFiles) ? message.contextFiles : [],
          });
          break;
        case 'steer_prompt':
          this._agent.steerPrompt(message.text, {
            images: Array.isArray(message.images) ? message.images : [],
            attachments: Array.isArray(message.attachments) ? message.attachments : [],
            contextFiles: Array.isArray(message.contextFiles) ? message.contextFiles : [],
          });
          break;
        case 'pick_attachments': {
          const picked = await this.pickAttachmentFiles();
          if (picked.length > 0) {
            this._view?.webview.postMessage({
              type: 'attachments_picked',
              items: picked,
            });
          }
          break;
        }
        case 'search_workspace_files': {
          const files = await this.searchWorkspaceFiles(String(message.query || ''));
          this._view?.webview.postMessage({
            type: 'workspace_files_result',
            requestId: message.requestId,
            query: String(message.query || ''),
            files,
          });
          break;
        }
        case 'paste_from_clipboard': {
          const items = await this.readOsClipboardItems();
          this._view?.webview.postMessage({
            type: 'clipboard_attachments',
            items,
          });
          break;
        }
        case 'cancel':
          this._agent.cancel();
          break;
        case 'clear':
          this._agent.clearSession();
          break;
        case 'set_mode':
          this._agent.setMode(message.mode);
          break;
        case 'set_model':
          this._agent.setModel(message.model);
          break;
        case 'set_effort': {
          const effort = String(message.effort ?? '');
          this._agent.setEffort(effort);
          await vscode.workspace.getConfiguration('tealkit').update(
            'claudeEffort',
            effort,
            vscode.ConfigurationTarget.Global
          );
          break;
        }
        case 'switch_engine': {
          const targetEngine = message.engine === 'claude' ? 'claude' : 'tealkit';
          if (targetEngine === 'claude') {
            this._claudeMissingPromptShown = false;
          }
          this._agent.switchEngine(targetEngine);
          await vscode.workspace.getConfiguration('tealkit').update(
            'defaultEngine',
            targetEngine,
            vscode.ConfigurationTarget.Global
          );
          const state = await this._agent.getEngineStatePayload();
          this._view?.webview.postMessage({ type: 'engine_state', ...state });
          break;
        }
        case 'save_claude_settings': {
          this._claudeMissingPromptShown = false;
          const cfg = vscode.workspace.getConfiguration('tealkit');
          const cliPath = String(message.cliPath ?? '').trim();
          const permissionMode = String(message.permissionMode || 'default');
          const effort = String(message.effort ?? '');
          const additionalDirs: string[] = Array.isArray(message.additionalDirs)
            ? message.additionalDirs.map((d: any) => String(d || '').trim()).filter(Boolean)
            : [];
          const shareTealKitMcp = !!message.shareTealKitMcp;
          const autoContinueBackgroundTasks = message.autoContinueBackgroundTasks !== false;
          await cfg.update('claudeCliPath', cliPath, vscode.ConfigurationTarget.Global);
          await cfg.update('claudePermissionMode', permissionMode, vscode.ConfigurationTarget.Global);
          await cfg.update('claudeEffort', effort, vscode.ConfigurationTarget.Global);
          await cfg.update('claudeAdditionalDirs', additionalDirs, vscode.ConfigurationTarget.Global);
          await cfg.update('claudeShareMcpServers', shareTealKitMcp, vscode.ConfigurationTarget.Global);
          await cfg.update('claudeAutoContinueBackgroundTasks', autoContinueBackgroundTasks, vscode.ConfigurationTarget.Global);
          this._agent.updateClaudeConfig({ cliPath, permissionMode, effort, additionalDirs, shareTealKitMcp, autoContinueBackgroundTasks });
          const state = await this._agent.getEngineStatePayload();
          this._view?.webview.postMessage({ type: 'engine_state', ...state });
          this._view?.webview.postMessage({ type: 'claude_settings_saved', ...state });
          break;
        }
        case 'get_claude_rules': {
          const wsRoot = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath || process.cwd();
          const rules = this.loadClaudePermissionRules(wsRoot);
          this._view?.webview.postMessage({ type: 'claude_rules_data', ...rules });
          break;
        }
        case 'save_claude_rules': {
          const wsRoot = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath || process.cwd();
          const saved = this.saveClaudePermissionRules(wsRoot, {
            allow: Array.isArray(message.allow) ? message.allow : [],
            ask: Array.isArray(message.ask) ? message.ask : [],
            deny: Array.isArray(message.deny) ? message.deny : [],
          });
          this._view?.webview.postMessage({ type: 'claude_rules_data', ...saved, savedAt: new Date().toLocaleTimeString() });
          break;
        }
        case 'open_claude_local_settings': {
          const wsRoot = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath || process.cwd();
          const localDir = path.join(wsRoot, '.claude');
          const localFile = path.join(localDir, 'settings.local.json');
          try {
            if (!fs.existsSync(localDir)) fs.mkdirSync(localDir, { recursive: true });
            if (!fs.existsSync(localFile)) fs.writeFileSync(localFile, JSON.stringify({ permissions: { allow: [], ask: [], deny: [] } }, null, 2) + '\n', 'utf-8');
            const doc = await vscode.workspace.openTextDocument(vscode.Uri.file(localFile));
            await vscode.window.showTextDocument(doc);
          } catch (e: any) {
            vscode.window.showErrorMessage(`Could not open .claude/settings.local.json: ${e.message}`);
          }
          break;
        }
        case 'open_claude_md': {
          const wsRoot = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath || process.cwd();
          const claudeMd = path.join(wsRoot, 'CLAUDE.md');
          try {
            if (!fs.existsSync(claudeMd)) {
              fs.writeFileSync(claudeMd, '# Project Guidelines for Claude Code\n\n- Build & test commands:\n- Architecture notes:\n', 'utf-8');
            }
            const doc = await vscode.workspace.openTextDocument(vscode.Uri.file(claudeMd));
            await vscode.window.showTextDocument(doc);
          } catch (e: any) {
            vscode.window.showErrorMessage(`Could not open CLAUDE.md: ${e.message}`);
          }
          break;
        }
        case 'open_claude_settings_file': {
          const claudeDir = path.join(os.homedir(), '.claude');
          const settingsFile = path.join(claudeDir, 'settings.json');
          try {
            if (!fs.existsSync(claudeDir)) fs.mkdirSync(claudeDir, { recursive: true });
            if (!fs.existsSync(settingsFile)) fs.writeFileSync(settingsFile, '{}\n', 'utf-8');
            const doc = await vscode.workspace.openTextDocument(vscode.Uri.file(settingsFile));
            await vscode.window.showTextDocument(doc);
          } catch (e: any) {
            vscode.window.showErrorMessage(`Could not open ~/.claude/settings.json: ${e.message}`);
          }
          break;
        }
        case 'claude_install_cli': {
          await this.promptOrInstallClaudeCli(true);
          break;
        }
        case 'claude_auth_login': {
          const info = this._agent.getClaudeInfo();
          if (process.platform === 'win32') {
            const escaped = (info.path || 'claude').replace(/'/g, "''");
            const psCmd = info.path
              ? `& '${escaped}' auth login`
              : 'claude auth login';
            const term = vscode.window.createTerminal({
              name: 'Claude Code Login',
              shellPath: 'powershell.exe',
              shellArgs: ['-NoExit', '-Command', psCmd],
            });
            term.show(true);
          } else {
            const term = vscode.window.createTerminal({ name: 'Claude Code Login' });
            term.show(true);
            const cmd = info.path ? `"${info.path}" auth login` : 'claude auth login';
            term.sendText(cmd, true);
          }
          vscode.window.showInformationMessage(
            'Complete Claude Code sign-in in the terminal/browser, then click 🔄 Reconnect in TealKit Coder.'
          );
          break;
        }
        case 'permission_response':
          this._agent.respondPermission(
            message.id,
            message.approved,
            message.always,
            message.tool,
            message.risk,
            message.updatedInput
          );
          break;
        case 'ide_diff_decision':
          if (message.diffId) {
            this._agent.resolveIdeDiffDecision(String(message.diffId), !!message.accepted);
          }
          break;
        case 'rewind_turn':
          if (message.turnId) {
            const confirmRewind = await vscode.window.showWarningMessage(
              'Rewind files and conversation back to before this turn? Modified files will be restored and newly created files deleted.',
              { modal: true },
              'Rewind'
            );
            if (confirmRewind === 'Rewind') {
              this._agent.rewindTurn(String(message.turnId));
            }
          }
          break;
        case 'list_checkpoints':
          this._agent.listCheckpoints();
          break;
        case 'apply_diff':
          if (message.path && message.modified !== undefined) {
            const success = await TealKitDiffManager.getInstance().applyDiff(message.path, message.modified);
            if (success) {
              this._view?.webview.postMessage({
                type: 'diff_applied',
                path: message.path,
                id: message.id,
              });
            }
          }
          break;
        case 'review_diff': {
          const targetPath = message.path || message.parameters?.path || message.parameters?.file_path;
          if (targetPath) {
            const wsRoot = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath || '';
            const absPath = path.isAbsolute(targetPath)
              ? targetPath
              : path.join(wsRoot, targetPath);
            let originalContent: string = message.original;
            if (originalContent === undefined || originalContent === null) {
              try {
                originalContent = fs.existsSync(absPath) ? fs.readFileSync(absPath, 'utf-8') : '';
              } catch (_) {
                originalContent = '';
              }
            }
            let modifiedContent: string | undefined = message.modified;
            if ((modifiedContent === undefined || modifiedContent === null) && message.parameters) {
              const params = message.parameters;
              const tool = String(message.tool || '');
              if (tool === 'fs_write_file' || tool === 'Write' || params.content !== undefined) {
                modifiedContent = String(params.content ?? '');
              } else if (tool === 'fs_replace_text' || tool === 'Edit') {
                const target = params.target ?? params.old_string ?? params.old_text ?? params.search;
                const replacement = params.replacement ?? params.new_string ?? params.new_text ?? params.replace;
                if (typeof target === 'string' && typeof replacement === 'string' && target.length > 0) {
                  modifiedContent = params.replace_all === true
                    ? originalContent.split(target).join(replacement)
                    : originalContent.replace(target, replacement);
                } else {
                  modifiedContent = originalContent;
                }
              } else if (tool === 'MultiEdit' && Array.isArray(params.edits)) {
                let acc = originalContent;
                for (const ed of params.edits) {
                  if (typeof ed?.old_string === 'string' && typeof ed?.new_string === 'string' && ed.old_string.length > 0) {
                    acc = ed.replace_all === true ? acc.split(ed.old_string).join(ed.new_string) : acc.replace(ed.old_string, ed.new_string);
                  }
                }
                modifiedContent = acc;
              }
            }
            if (modifiedContent !== undefined && modifiedContent !== null) {
              await TealKitDiffManager.getInstance().showDiff(targetPath, originalContent, modifiedContent);
            } else {
              vscode.window.showWarningMessage(`No proposed content available to diff for ${targetPath}.`);
            }
          }
          break;
        }
        case 'show_warning':
          if (message.message) {
            vscode.window.showWarningMessage(String(message.message));
          }
          break;
        case 'export_message': {
          const content = String(message.content ?? '');
          if (!content.trim()) break;
          const wsRoot = vscode.workspace.workspaceFolders?.[0]?.uri;
          const ts = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
          const defaultUri = wsRoot
            ? vscode.Uri.joinPath(wsRoot, `tealkit_report_${ts}.md`)
            : undefined;
          const uri = await vscode.window.showSaveDialog({
            defaultUri,
            saveLabel: 'Export Response',
            filters: {
              'Markdown (*.md)': ['md'],
              'Plain Text (*.txt)': ['txt'],
            },
          });
          if (uri) {
            await vscode.workspace.fs.writeFile(uri, Buffer.from(content, 'utf8'));
            const openAction = await vscode.window.showInformationMessage(
              `Exported response to ${path.basename(uri.fsPath)}`,
              'Open File'
            );
            if (openAction === 'Open File') {
              const doc = await vscode.workspace.openTextDocument(uri);
              await vscode.window.showTextDocument(doc);
            }
          }
          break;
        }
        case 'open_tasks':
          vscode.commands.executeCommand('tealkit.openTasks');
          break;
        case 'open_settings':
          vscode.commands.executeCommand('workbench.action.openSettings', 'tealkit');
          break;
        case 'restart_agent':
          this._claudeMissingPromptShown = false;
          vscode.commands.executeCommand('tealkit.restart');
          break;
        case 'get_cli_config': {
          const config = TealKitYamlConfigManager.loadCliConfig();
          this._view?.webview.postMessage({
            type: 'cli_config_data',
            ...config,
            workspaceDir: vscode.workspace.workspaceFolders?.[0]?.uri.fsPath || '',
            gitBashDetected: !!TealKitYamlConfigManager.detectGitBashOnWindows(),
          });
          break;
        }
        case 'save_cli_config': {
          if (message.config) {
            TealKitYamlConfigManager.saveCliConfig(message.config);
            this._agent.sendCommand('reload_config');
            const updated = TealKitYamlConfigManager.loadCliConfig();
            this._view?.webview.postMessage({
              type: 'cli_config_data',
              ...updated,
              workspaceDir: vscode.workspace.workspaceFolders?.[0]?.uri.fsPath || '',
              gitBashDetected: !!TealKitYamlConfigManager.detectGitBashOnWindows(),
              savedAt: new Date().toLocaleTimeString(),
            });
            if (!message.silent) {
              vscode.window.showInformationMessage('TealKit Coder settings saved & reloaded.');
            }
          }
          break;
        }
        case 'pick_folder': {
          const defaultUri = (typeof message.initialPath === 'string' && message.initialPath.trim() && fs.existsSync(message.initialPath.trim()))
            ? vscode.Uri.file(message.initialPath.trim())
            : vscode.workspace.workspaceFolders?.[0]?.uri;
          const picked = await vscode.window.showOpenDialog({
            canSelectFolders: true,
            canSelectFiles: false,
            canSelectMany: false,
            defaultUri,
            openLabel: 'Select Folder',
          });
          if (picked && picked.length > 0) {
            this._view?.webview.postMessage({
              type: 'folder_picked',
              target: message.target || 'allowed_folder',
              path: picked[0].fsPath,
            });
          }
          break;
        }
        case 'open_config_file': {
          const cfgPath = TealKitYamlConfigManager.getCliConfigPath();
          if (cfgPath) {
            try {
              const doc = await vscode.workspace.openTextDocument(vscode.Uri.file(cfgPath));
              await vscode.window.showTextDocument(doc);
            } catch (e: any) {
              vscode.window.showErrorMessage(`Could not open config file: ${e.message}`);
            }
          }
          break;
        }
        case 'ready_request': {
          const engineState = await this._agent.getEngineStatePayload();
          this._view?.webview.postMessage({ type: 'engine_state', ...engineState });
          this._agent.getStatus();
          this._agent.listModels();
          this._agent.listSkills();
          this._agent.getSessionHistory();
          this._agent.listSessions();
          const cliCfg = TealKitYamlConfigManager.loadCliConfig();
          this._view?.webview.postMessage({
            type: 'cli_config_data',
            ...cliCfg,
            workspaceDir: vscode.workspace.workspaceFolders?.[0]?.uri.fsPath || '',
            gitBashDetected: !!TealKitYamlConfigManager.detectGitBashOnWindows(),
          });
          break;
        }
        case 'get_session_history': {
          this._agent.getSessionHistory();
          break;
        }
        case 'list_sessions': {
          this._agent.listSessions();
          break;
        }
        case 'load_session': {
          if (message.path) {
            this._agent.loadSession(message.path);
          }
          break;
        }
        case 'delete_session': {
          if (message.path) {
            const label = message.title || path.basename(message.path);
            const confirmChoice = await vscode.window.showWarningMessage(
              `Delete saved session "${label}"?`,
              { modal: true },
              'Delete'
            );
            if (confirmChoice === 'Delete') {
              this._agent.deleteSession(message.path);
            }
          }
          break;
        }
        case 'new_session': {
          this._agent.clearSession();
          this._agent.listSessions();
          break;
        }

        // LLM YAML Config Management
        case 'get_llm_config': {
          const config = TealKitYamlConfigManager.loadLlmConfig();
          this._view?.webview.postMessage({
            type: 'llm_config_data',
            ...config,
          });
          break;
        }
        case 'save_llm_profile': {
          if (message.profile) {
            TealKitYamlConfigManager.saveLlmProfile(
              message.profile,
              message.isDefault,
              message.originalName,
              message.originalIndex
            );
            const config = TealKitYamlConfigManager.loadLlmConfig();
            this._agent.sendCommand('reload_config');
            this._agent.listModels();
            if (message.isDefault || config.defaultModel === message.profile.name || config.profiles.length === 1) {
              this._agent.setModel(message.profile.name);
            }
            this._view?.webview.postMessage({
              type: 'llm_config_data',
              ...config,
            });
            vscode.window.showInformationMessage(`Saved LLM profile: ${message.profile.name}`);
          }
          break;
        }
        case 'delete_llm_profile': {
          if (message.name) {
            const confirmChoice = await vscode.window.showWarningMessage(
              `Delete LLM profile "${message.name}"?`,
              { modal: true },
              'Delete'
            );
            if (confirmChoice !== 'Delete') break;
            TealKitYamlConfigManager.deleteLlmProfile(message.name);
            this._agent.sendCommand('reload_config');
            this._agent.listModels();
            const config = TealKitYamlConfigManager.loadLlmConfig();
            this._view?.webview.postMessage({
              type: 'llm_config_data',
              ...config,
            });
            vscode.window.showInformationMessage(`Deleted LLM profile: ${message.name}`);
          }
          break;
        }
        case 'test_llm_api': {
          const { provider, model, baseUrl, apiKey } = message;
          const result = await this.testLlmApiConnection(provider, model, baseUrl, apiKey);
          this._view?.webview.postMessage({
            type: 'test_llm_api_result',
            ...result,
          });
          break;
        }
        case 'fetch_provider_models': {
          const { provider, baseUrl, apiKey } = message;
          const result = await this.fetchProviderModelsList(provider, baseUrl, apiKey);
          this._view?.webview.postMessage({
            type: 'fetch_provider_models_result',
            ...result,
          });
          break;
        }
        case 'set_default_llm_profile': {
          if (message.name) {
            TealKitYamlConfigManager.setDefaultLlmProfile(message.name);
            this._agent.listModels();
            this._agent.setModel(message.name);
            const config = TealKitYamlConfigManager.loadLlmConfig();
            this._view?.webview.postMessage({
              type: 'llm_config_data',
              ...config,
            });
          }
          break;
        }

        // MCP YAML Config Management
        case 'get_mcp_config': {
          const config = TealKitYamlConfigManager.loadMcpConfig();
          this._view?.webview.postMessage({
            type: 'mcp_config_data',
            ...config,
            preconfiguredTools: TealKitYamlConfigManager.getPreconfiguredTools(),
          });
          break;
        }
        case 'get_web_search_config': {
          const wsConfig = TealKitYamlConfigManager.loadWebSearchConfig();
          this._view?.webview.postMessage({
            type: 'web_search_config_data',
            ...wsConfig,
          });
          break;
        }
        case 'save_web_search_config': {
          if (message.config) {
            const saved = TealKitYamlConfigManager.saveWebSearchConfig(message.config);
            this._view?.webview.postMessage({
              type: 'web_search_config_data',
              ...saved,
              savedAt: new Date().toLocaleTimeString(),
            });
            vscode.window.showInformationMessage(`Saved Web Search settings (${saved.provider}).`);
          }
          break;
        }
        case 'open_web_search_file': {
          const wsPath = TealKitYamlConfigManager.getWebSearchConfigPath();
          if (!fs.existsSync(wsPath)) {
            TealKitYamlConfigManager.saveWebSearchConfig({ provider: 'duckduckgo', apiKey: '', maxResults: 15 });
          }
          try {
            const doc = await vscode.workspace.openTextDocument(vscode.Uri.file(wsPath));
            await vscode.window.showTextDocument(doc);
          } catch (e: any) {
            vscode.window.showErrorMessage(`Could not open web_search.yaml: ${e.message}`);
          }
          break;
        }
        case 'save_mcp_server': {
          if (message.server) {
            TealKitYamlConfigManager.saveMcpServer(message.server, message.originalName);
            this._agent.sendCommand('reload_mcp');
            const config = TealKitYamlConfigManager.loadMcpConfig();
            this._view?.webview.postMessage({
              type: 'mcp_config_data',
              ...config,
            });
            vscode.window.showInformationMessage(`Saved MCP server: ${message.server.name}`);
          }
          break;
        }
        case 'delete_mcp_server': {
          if (message.name) {
            const confirmChoice = await vscode.window.showWarningMessage(
              `Delete MCP server "${message.name}"?`,
              { modal: true },
              'Delete'
            );
            if (confirmChoice !== 'Delete') break;
            TealKitYamlConfigManager.deleteMcpServer(message.name);
            this._agent.sendCommand('reload_mcp');
            const config = TealKitYamlConfigManager.loadMcpConfig();
            this._view?.webview.postMessage({
              type: 'mcp_config_data',
              ...config,
            });
            vscode.window.showInformationMessage(`Deleted MCP server: ${message.name}`);
          }
          break;
        }
        case 'toggle_mcp_server': {
          if (message.name !== undefined && message.enabled !== undefined) {
            TealKitYamlConfigManager.toggleMcpServer(message.name, message.enabled);
            this._agent.sendCommand('reload_mcp');
            const config = TealKitYamlConfigManager.loadMcpConfig();
            this._view?.webview.postMessage({
              type: 'mcp_config_data',
              ...config,
            });
          }
          break;
        }
        case 'test_mcp_server': {
          if (message.server) {
            const res = await this.testMcpServerTools(message.server);
            this._view?.webview.postMessage({
              type: 'test_mcp_server_result',
              serverName: message.server.name,
              fromModal: !!message.fromModal,
              ...res,
            });
          }
          break;
        }

        // Skills Management
        case 'get_skills': {
          const skillsData = TealKitYamlConfigManager.loadSkillsList(this._activeSkills);
          this._view?.webview.postMessage({
            type: 'skills_data',
            ...skillsData,
            activeSkills: this._activeSkills,
          });
          this._agent.listSkills();
          break;
        }
        case 'attach_skill': {
          if (message.name) {
            if (!this._activeSkills.includes(message.name)) {
              this._activeSkills.push(message.name);
            }
            this._agent.attachSkill(message.name);
            const skillsData = TealKitYamlConfigManager.loadSkillsList(this._activeSkills);
            this._view?.webview.postMessage({
              type: 'skills_data',
              ...skillsData,
              activeSkills: this._activeSkills,
            });
            vscode.window.showInformationMessage(`Attached skill: ${message.name}`);
          }
          break;
        }
        case 'detach_skill': {
          if (message.name) {
            this._activeSkills = this._activeSkills.filter((s) => s !== message.name);
            this._agent.detachSkill(message.name);
            const skillsData = TealKitYamlConfigManager.loadSkillsList(this._activeSkills);
            this._view?.webview.postMessage({
              type: 'skills_data',
              ...skillsData,
              activeSkills: this._activeSkills,
            });
            vscode.window.showInformationMessage(`Detached skill: ${message.name}`);
          }
          break;
        }
        case 'save_skill': {
          if (message.name && message.content) {
            TealKitYamlConfigManager.saveSkillFile(message.name, message.content);
            const skillsData = TealKitYamlConfigManager.loadSkillsList(this._activeSkills);
            this._view?.webview.postMessage({
              type: 'skills_data',
              ...skillsData,
              activeSkills: this._activeSkills,
            });
            vscode.window.showInformationMessage(`Saved skill: ${message.name}`);
          }
          break;
        }

        // .env Variables Management
        case 'get_env_file': {
          const envPath = path.join(os.homedir(), '.tealkitcoder', '.env');
          let content = '';
          try {
            if (fs.existsSync(envPath)) {
              content = fs.readFileSync(envPath, 'utf8');
            }
          } catch (_) {}
          this._view?.webview.postMessage({
            type: 'env_file_data',
            filePath: envPath,
            content,
          });
          break;
        }
        case 'save_env_file': {
          const envDir = path.join(os.homedir(), '.tealkitcoder');
          const envPath = path.join(envDir, '.env');
          try {
            if (!fs.existsSync(envDir)) fs.mkdirSync(envDir, { recursive: true });
            const content = typeof message.content === 'string' ? message.content : '';
            fs.writeFileSync(envPath, content, 'utf8');
            const now = new Date();
            const savedAt = now.toTimeString().slice(0, 8);
            this._view?.webview.postMessage({
              type: 'env_file_data',
              filePath: envPath,
              content,
              savedAt,
            });
          } catch (e: any) {
            this._view?.webview.postMessage({
              type: 'env_file_data',
              filePath: envPath,
              error: e?.message || String(e),
            });
          }
          break;
        }

        // Memory Archive Management
        case 'archive_memory': {
          this._agent.archiveMemory();
          break;
        }
        case 'get_memory_archives': {
          const archives = TealKitYamlConfigManager.loadMemoryArchives();
          this._view?.webview.postMessage({
            type: 'memory_archives_data',
            archives,
          });
          break;
        }
        case 'delete_memory_archive': {
          if (typeof message.filePath === 'string' && message.filePath.trim()) {
            const name = path.basename(message.filePath);
            const choice = await vscode.window.showWarningMessage(
              `Delete episodic memory archive "${name}"?`,
              { modal: true },
              'Delete'
            );
            if (choice === 'Delete') {
              TealKitYamlConfigManager.deleteMemoryArchive(message.filePath);
              const archives = TealKitYamlConfigManager.loadMemoryArchives();
              this._view?.webview.postMessage({
                type: 'memory_archives_data',
                archives,
              });
            }
          }
          break;
        }

        // Server & Scheduled Workflows
        case 'get_server_config': {
          const serverConfig = TealKitYamlConfigManager.loadServerConfig();
          this._view?.webview.postMessage({
            type: 'server_config_data',
            ...serverConfig,
          });
          this._agent.listWorkflows();
          break;
        }
        case 'save_server_profile': {
          if (message.profile) {
            TealKitYamlConfigManager.saveServerProfile(message.profile, message.originalName);
            const serverConfig = TealKitYamlConfigManager.loadServerConfig();
            this._view?.webview.postMessage({
              type: 'server_config_data',
              ...serverConfig,
            });
            this._agent.listWorkflows();
            vscode.window.showInformationMessage(`Saved server profile: ${message.profile.name}`);
          }
          break;
        }
        case 'delete_server_profile': {
          if (message.name) {
            const confirmChoice = await vscode.window.showWarningMessage(
              `Delete server profile "${message.name}"?`,
              { modal: true },
              'Delete'
            );
            if (confirmChoice !== 'Delete') break;
            TealKitYamlConfigManager.deleteServerProfile(message.name);
            const serverConfig = TealKitYamlConfigManager.loadServerConfig();
            this._view?.webview.postMessage({
              type: 'server_config_data',
              ...serverConfig,
            });
            this._agent.listWorkflows();
          }
          break;
        }
        case 'activate_server_profile': {
          if (message.name) {
            TealKitYamlConfigManager.activateServerProfile(message.name);
            const serverConfig = TealKitYamlConfigManager.loadServerConfig();
            this._view?.webview.postMessage({
              type: 'server_config_data',
              ...serverConfig,
            });
            this._agent.listWorkflows();
          }
          break;
        }
        case 'test_server_connection': {
          const res = await this.testServerConnection(message.url, message.apiKey);
          this._view?.webview.postMessage({
            type: 'test_server_connection_result',
            profileName: message.name || '',
            fromModal: !!message.fromModal,
            ...res,
          });
          break;
        }
        case 'list_workflows': {
          this._agent.listWorkflows();
          break;
        }
        case 'run_workflow': {
          if (message.id) {
            this._agent.runWorkflow(message.id);
            vscode.window.showInformationMessage(`Triggered workflow: ${message.name || message.id}`);
          }
          break;
        }
        case 'get_workflow_status': {
          if (message.id) {
            this._agent.sendCommand('get_workflow_status', { workflowId: message.id });
          }
          break;
        }
        case 'get_workflow_logs': {
          if (message.id) {
            this._agent.sendCommand('get_workflow_logs', { workflowId: message.id });
          }
          break;
        }
        case 'cancel_workflow': {
          if (message.id) {
            this._agent.sendCommand('cancel_workflow', { workflowId: message.id });
          }
          break;
        }

        // Open config file directly in VS Code editor
        case 'open_file': {
          if (message.filePath) {
            try {
              const doc = await vscode.workspace.openTextDocument(vscode.Uri.file(message.filePath));
              await vscode.window.showTextDocument(doc);
            } catch (e: any) {
              vscode.window.showErrorMessage(`Could not open file: ${e.message}`);
            }
          }
          break;
        }
      }
    });
  }

  private registerAgentListeners(): void {
    this._agent.on('rpc_event', (event: RpcEvent) => {
      this._view?.webview.postMessage({
        type: 'agent_event',
        event: event,
      });

      if (event.event === 'skills_changed' && event.activeSkills) {
        this._activeSkills = event.activeSkills;
        this._view?.webview.postMessage({
          type: 'skills_changed',
          activeSkills: this._activeSkills,
        });
      }

      if ((event.event === 'ready' || event.event === 'status') && event.activeSkills) {
        this._activeSkills = event.activeSkills;
      }

      if (event.event === 'memory_archived') {
        const archives = TealKitYamlConfigManager.loadMemoryArchives();
        this._view?.webview.postMessage({
          type: 'memory_archives_data',
          archives,
        });
      }

      // Prompt to install Claude Code CLI when missing (once per engine switch / retry)
      if (event.event === 'error' && event.code === 'CLAUDE_NOT_FOUND' && !this._claudeMissingPromptShown) {
        this._claudeMissingPromptShown = true;
        void this.promptOrInstallClaudeCli(false);
      }

      // Host notification when a Claude background agent/command finishes
      if (event.event === 'background_task_done') {
        const status = String(event.status || 'completed');
        const label = String(event.summary || event.description || event.taskId || 'Background task').slice(0, 140);
        const msg = `Claude background task ${status}: ${label}`;
        const autoCont = this._agent.getClaudeConfig().autoContinueBackgroundTasks !== false;
        const buttons = autoCont ? ['Focus TealKit'] : ['Focus TealKit', 'Continue'];
        const showFn = status === 'failed' || status === 'stopped'
          ? vscode.window.showWarningMessage
          : vscode.window.showInformationMessage;
        void showFn(msg, ...buttons).then((choice) => {
          if (choice === 'Focus TealKit' || choice === 'Continue') {
            void vscode.commands.executeCommand('tealkit.chatView.focus');
          }
          if (choice === 'Continue') {
            this._agent.sendPrompt(
              `Background task ${event.taskId || ''} finished (${status}). Please review the results and continue.`
            );
          }
        });
      }

      // Optionally auto-open native diff editor if configured
      if (event.event === 'diff' && event.path && event.modified !== undefined) {
        const autoPreview = vscode.workspace.getConfiguration('tealkit').get<boolean>('autoPreviewDiff', true);
        if (autoPreview) {
          TealKitDiffManager.getInstance().showDiff(event.path, event.original ?? '', event.modified);
        }
      }
    });
  }

  public postMessage(msg: any): void {
    this._view?.webview.postMessage(msg);
  }

  private async promptOrInstallClaudeCli(fromUserClick: boolean): Promise<void> {
    const npmPath = findNpmCliPath();
    if (npmPath) {
      const choice = fromUserClick
        ? await vscode.window.showWarningMessage(
            `Claude Code CLI was not found on PATH.\n\nNode.js / npm was detected (${npmPath}).\nDo you want TealKit Coder to install @anthropic-ai/claude-code globally now?\n\nCommand: npm install -g @anthropic-ai/claude-code`,
            { modal: true },
            'Install with npm',
            'Open Settings'
          )
        : await vscode.window.showWarningMessage(
            'Claude Code CLI was not found. Node.js/npm is installed — would you like to install @anthropic-ai/claude-code globally now?',
            'Install with npm',
            'Open Settings',
            'Switch to TealKit'
          );

      if (choice === 'Install with npm') {
        if (process.platform === 'win32') {
          const escapedNpm = npmPath.replace(/'/g, "''");
          const psCmd = `& '${escapedNpm}' install -g @anthropic-ai/claude-code; Write-Host ''; Write-Host 'Next step: run claude auth login, then click Retry in TealKit Coder.' -ForegroundColor Green`;
          const term = vscode.window.createTerminal({
            name: 'Install Claude Code CLI',
            shellPath: 'powershell.exe',
            shellArgs: ['-NoExit', '-Command', psCmd],
          });
          term.show(true);
        } else {
          const term = vscode.window.createTerminal({ name: 'Install Claude Code CLI' });
          term.show(true);
          term.sendText(`"${npmPath}" install -g @anthropic-ai/claude-code`, true);
        }
        void vscode.window.showInformationMessage(
          'Installing @anthropic-ai/claude-code in the terminal. Once finished, run `claude auth login` and click 🔄 Retry in TealKit Coder.'
        );
      } else if (choice === 'Open Settings') {
        void vscode.commands.executeCommand('workbench.action.openSettings', 'tealkit.claudeCliPath');
      } else if (choice === 'Switch to TealKit') {
        this._agent.switchEngine('tealkit');
        await vscode.workspace.getConfiguration('tealkit').update(
          'defaultEngine',
          'tealkit',
          vscode.ConfigurationTarget.Global
        );
        const state = await this._agent.getEngineStatePayload();
        this._view?.webview.postMessage({ type: 'engine_state', ...state });
      }
      return;
    }

    const nativeCmd = process.platform === 'win32'
      ? 'irm https://claude.ai/install.ps1 | iex'
      : 'curl -fsSL https://claude.ai/install.sh | bash';
    const guideMsg =
      `Claude Code CLI and Node.js (npm) were not found on this machine.\n\n` +
      `To install Claude Code, use either:\n` +
      `• Native installer: ${nativeCmd}\n` +
      `• Or install Node.js (https://nodejs.org) and run: npm install -g @anthropic-ai/claude-code\n\n` +
      `After installing, run "claude auth login" and click Retry in TealKit Coder.`;

    const choice = await vscode.window.showWarningMessage(
      guideMsg,
      { modal: fromUserClick },
      'Copy Install Command',
      'Open Install Guide',
      'Switch to TealKit'
    );
    if (choice === 'Copy Install Command') {
      await vscode.env.clipboard.writeText(nativeCmd);
      void vscode.window.showInformationMessage(`Copied to clipboard: ${nativeCmd}`);
    } else if (choice === 'Open Install Guide') {
      void vscode.env.openExternal(vscode.Uri.parse('https://docs.anthropic.com/en/docs/claude-code/setup'));
    } else if (choice === 'Switch to TealKit') {
      this._agent.switchEngine('tealkit');
      await vscode.workspace.getConfiguration('tealkit').update(
        'defaultEngine',
        'tealkit',
        vscode.ConfigurationTarget.Global
      );
      const state = await this._agent.getEngineStatePayload();
      this._view?.webview.postMessage({ type: 'engine_state', ...state });
    }
  }

  private getImageMime(ext: string): string | null {
    switch (ext.toLowerCase()) {
      case '.png': return 'image/png';
      case '.jpg':
      case '.jpeg': return 'image/jpeg';
      case '.webp': return 'image/webp';
      case '.gif': return 'image/gif';
      case '.bmp': return 'image/bmp';
      default: return null;
    }
  }

  private toAttachmentDescriptor(fsPath: string): any | null {
    try {
      if (!fs.existsSync(fsPath)) return null;
      const stat = fs.statSync(fsPath);
      if (!stat.isFile()) return null;
      const wsRoot = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath;
      let rel = fsPath;
      if (wsRoot) {
        const candidate = path.relative(wsRoot, fsPath);
        if (!candidate.startsWith('..') && !path.isAbsolute(candidate)) {
          rel = candidate.replace(/\\/g, '/');
        }
      }
      const ext = path.extname(fsPath);
      const imgMime = this.getImageMime(ext);
      let previewDataUrl: string | undefined;
      if (imgMime && stat.size <= 10 * 1024 * 1024) {
        const b64 = fs.readFileSync(fsPath).toString('base64');
        previewDataUrl = `data:${imgMime};base64,${b64}`;
      }
      return {
        name: path.basename(fsPath),
        path: fsPath,
        relativePath: rel,
        isImage: !!imgMime,
        mimeType: imgMime || 'application/octet-stream',
        sizeBytes: stat.size,
        previewDataUrl,
      };
    } catch (_) {
      return null;
    }
  }

  private async pickAttachmentFiles(): Promise<any[]> {
    const uris = await vscode.window.showOpenDialog({
      canSelectMany: true,
      canSelectFiles: true,
      canSelectFolders: false,
      defaultUri: vscode.workspace.workspaceFolders?.[0]?.uri,
      openLabel: 'Attach to TealKit Prompt',
      filters: {
        'Images & Workspace Files': ['png', 'jpg', 'jpeg', 'webp', 'gif', 'txt', 'md', 'dart', 'ts', 'tsx', 'js', 'jsx', 'json', 'yaml', 'yml', 'py', 'cs', 'html', 'css', 'sql', 'xml', 'pdf', 'csv'],
        'Images': ['png', 'jpg', 'jpeg', 'webp', 'gif'],
        'All Files': ['*'],
      },
    });
    if (!uris || uris.length === 0) return [];
    const results: any[] = [];
    for (const uri of uris) {
      const desc = this.toAttachmentDescriptor(uri.fsPath);
      if (desc) results.push(desc);
    }
    return results;
  }

  private async searchWorkspaceFiles(query: string): Promise<Array<{ name: string; relativePath: string; path: string; isImage: boolean }>> {
    const wsFolder = vscode.workspace.workspaceFolders?.[0];
    if (!wsFolder) return [];
    const uris = await vscode.workspace.findFiles(
      '**/*',
      '{**/node_modules/**,**/.git/**,**/build/**,**/.dart_tool/**,**/dist/**,**/out/**,**/.idea/**}',
      600
    );
    const q = query.trim().toLowerCase().replace(/\\/g, '/');
    const items = uris.map((u) => {
      const rel = path.relative(wsFolder.uri.fsPath, u.fsPath).replace(/\\/g, '/');
      const name = path.basename(rel);
      const isImage = !!this.getImageMime(path.extname(rel));
      return { name, relativePath: rel, path: u.fsPath, isImage };
    });

    const filtered = q
      ? items.filter((it) => it.relativePath.toLowerCase().includes(q) || it.name.toLowerCase().includes(q))
      : items;

    filtered.sort((a, b) => {
      if (q) {
        const aStarts = a.name.toLowerCase().startsWith(q) ? 0 : 1;
        const bStarts = b.name.toLowerCase().startsWith(q) ? 0 : 1;
        if (aStarts !== bStarts) return aStarts - bStarts;
        const aNameHit = a.name.toLowerCase().includes(q) ? 0 : 1;
        const bNameHit = b.name.toLowerCase().includes(q) ? 0 : 1;
        if (aNameHit !== bNameHit) return aNameHit - bNameHit;
      }
      return a.relativePath.localeCompare(b.relativePath);
    });

    return filtered.slice(0, 30);
  }

  private async readOsClipboardItems(): Promise<any[]> {
    const results: any[] = [];
    if (process.platform === 'win32') {
      const tmpDir = path.join(os.homedir(), '.tealkitcoder', 'temp');
      if (!fs.existsSync(tmpDir)) {
        fs.mkdirSync(tmpDir, { recursive: true });
      }
      const imgOut = path.join(tmpDir, `clip_${Date.now()}.png`);
      const escapedOut = imgOut.replace(/'/g, "''");
      const psScript = [
        'Add-Type -AssemblyName System.Windows.Forms;',
        '$img = [System.Windows.Forms.Clipboard]::GetImage();',
        'if ($img) {',
        `  $img.Save('${escapedOut}', [System.Drawing.Imaging.ImageFormat]::Png);`,
        `  Write-Output "CLIP_IMAGE:${escapedOut}";`,
        '  exit 0;',
        '}',
        '$files = [System.Windows.Forms.Clipboard]::GetFileDropList();',
        'if ($files -and $files.Count -gt 0) {',
        '  foreach ($f in $files) { Write-Output ("CLIP_FILE:" + $f) }',
        '  exit 0;',
        '}',
      ].join('\n');

      await new Promise<void>((resolve) => {
        cp.execFile(
          'powershell.exe',
          ['-NoProfile', '-NonInteractive', '-Command', psScript],
          { timeout: 5000 },
          (_err, stdout) => {
            const lines = String(stdout || '').split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
            for (const line of lines) {
              if (line.startsWith('CLIP_IMAGE:')) {
                const p = line.substring('CLIP_IMAGE:'.length);
                const desc = this.toAttachmentDescriptor(p);
                if (desc) results.push(desc);
              } else if (line.startsWith('CLIP_FILE:')) {
                const p = line.substring('CLIP_FILE:'.length);
                const desc = this.toAttachmentDescriptor(p);
                if (desc) results.push(desc);
              }
            }
            resolve();
          }
        );
      });
    } else if (process.platform === 'darwin') {
      const tmpDir = path.join(os.homedir(), '.tealkitcoder', 'temp');
      if (!fs.existsSync(tmpDir)) fs.mkdirSync(tmpDir, { recursive: true });
      const imgOut = path.join(tmpDir, `clip_${Date.now()}.png`);
      await new Promise<void>((resolve) => {
        cp.execFile('pngpaste', [imgOut], { timeout: 3000 }, (err) => {
          if (!err) {
            const desc = this.toAttachmentDescriptor(imgOut);
            if (desc) results.push(desc);
          }
          resolve();
        });
      });
    } else {
      const tmpDir = path.join(os.homedir(), '.tealkitcoder', 'temp');
      if (!fs.existsSync(tmpDir)) fs.mkdirSync(tmpDir, { recursive: true });
      const imgOut = path.join(tmpDir, `clip_${Date.now()}.png`);
      await new Promise<void>((resolve) => {
        cp.exec(
          `(wl-paste --type image/png > "${imgOut}" 2>/dev/null) || (xclip -selection clipboard -t image/png -o > "${imgOut}" 2>/dev/null)`,
          { timeout: 3000 },
          (err) => {
            if (!err && fs.existsSync(imgOut) && fs.statSync(imgOut).size > 0) {
              const desc = this.toAttachmentDescriptor(imgOut);
              if (desc) results.push(desc);
            }
            resolve();
          }
        );
      });
    }
    return results;
  }

  private resolveApiKey(provider?: string, rawApiKey?: string): string {
    const envMap: Record<string, string> = {};
    const homeDir = os.homedir();
    const envFiles = [path.join(homeDir, '.tealkitcoder', '.env')];
    const ws = vscode.workspace.workspaceFolders?.[0]?.uri.fsPath;
    if (ws) {
      envFiles.push(path.join(ws, '.tealkit', '.env'), path.join(ws, '.env'));
    }
    for (const ef of envFiles) {
      if (!fs.existsSync(ef)) continue;
      try {
        for (const rawLine of fs.readFileSync(ef, 'utf8').split(/\r?\n/)) {
          const line = rawLine.trim();
          if (!line || line.startsWith('#')) continue;
          const eq = line.indexOf('=');
          if (eq <= 0) continue;
          const k = line.slice(0, eq).trim();
          const v = line.slice(eq + 1).trim().replace(/^["']|["']$/g, '');
          if (k) envMap[k] = v;
        }
      } catch (_) {}
    }

    const lookup = (varName: string): string =>
      (envMap[varName] || process.env[varName] || '').trim();

    const trimmed = (rawApiKey || '').trim();
    const placeholder = trimmed.match(/^\$\{([^}]+)\}$/);
    if (placeholder) {
      return lookup(placeholder[1].trim());
    }
    if (trimmed) return trimmed;

    const p = (provider || '').toLowerCase();
    const fallbackMap: Record<string, string> = {
      hetzner: 'HETZNER_API_KEY',
      melious: 'MELIOUS_API_KEY',
      mistral: 'MISTRAL_API_KEY',
      openai: 'OPENAI_API_KEY',
      anthropic: 'ANTHROPIC_API_KEY',
      claude: 'ANTHROPIC_API_KEY',
      gemini: 'GEMINI_API_KEY',
      deepseek: 'DEEPSEEK_API_KEY',
      groq: 'GROQ_API_KEY',
    };
    return fallbackMap[p] ? lookup(fallbackMap[p]) : '';
  }

  private async testLlmApiConnection(
    provider?: string,
    model?: string,
    baseUrl?: string,
    apiKey?: string
  ): Promise<{ success: boolean; latencyMs?: number; message: string }> {
    const startTime = Date.now();
    try {
      const p = (provider || 'openai_compatible').toLowerCase();
      const effectiveBase = (baseUrl || '').trim().replace(/\/+$/, '');
      const key = this.resolveApiKey(p, apiKey);

      if (p === 'ollama') {
        const url = effectiveBase || 'http://localhost:11434';
        const res = await fetch(`${url}/api/tags`, { signal: AbortSignal.timeout(8000) });
        const latencyMs = Date.now() - startTime;
        if (res.ok) {
          return { success: true, latencyMs, message: `Connected to Ollama (${latencyMs}ms)` };
        } else {
          return { success: false, message: `Ollama returned HTTP ${res.status}: ${res.statusText}` };
        }
      }

      if (p === 'anthropic' || p === 'claude') {
        const base = effectiveBase || 'https://api.anthropic.com';
        const url = base.endsWith('/v1') ? `${base}/messages` : `${base}/v1/messages`;
        const res = await fetch(url, {
          method: 'POST',
          headers: {
            'content-type': 'application/json',
            'x-api-key': key,
            'anthropic-version': '2023-06-01',
          },
          body: JSON.stringify({
            model: model || 'claude-sonnet-4-6',
            max_tokens: 1,
            messages: [{ role: 'user', content: 'hi' }],
          }),
          signal: AbortSignal.timeout(10000),
        });
        const latencyMs = Date.now() - startTime;
        if (res.ok) {
          return { success: true, latencyMs, message: `Connected to Anthropic (${latencyMs}ms)` };
        } else {
          const errText = await res.text().catch(() => '');
          return { success: false, message: `Anthropic HTTP ${res.status}: ${errText.substring(0, 150)}` };
        }
      }

      if (p === 'gemini') {
        const base = effectiveBase || 'https://generativelanguage.googleapis.com/v1beta';
        const res = await fetch(`${base}/models`, {
          headers: key ? { 'x-goog-api-key': key } : {},
          signal: AbortSignal.timeout(10000),
        });
        const latencyMs = Date.now() - startTime;
        if (res.ok) {
          return { success: true, latencyMs, message: `Connected to Google Gemini (${latencyMs}ms)` };
        } else {
          const errText = await res.text().catch(() => '');
          return { success: false, message: `Gemini HTTP ${res.status}: ${errText.substring(0, 150)}` };
        }
      }

      // OpenAI-compatible / DeepSeek / Mistral / Groq
      let endpoint = effectiveBase;
      if (!endpoint) {
        if (p === 'hetzner') endpoint = 'https://inference.hetzner.com/v1';
        else if (p === 'melious') endpoint = 'https://api.melious.ai/v1';
        else if (p === 'deepseek') endpoint = 'https://api.deepseek.com/v1';
        else if (p === 'mistral') endpoint = 'https://api.mistral.ai/v1';
        else if (p === 'groq') endpoint = 'https://api.groq.com/openai/v1';
        else endpoint = 'https://api.openai.com/v1';
      }

      let chatUrl = endpoint;
      if (!chatUrl.endsWith('/chat/completions')) {
        chatUrl = `${chatUrl}/chat/completions`;
      }

      const headers: Record<string, string> = {
        'content-type': 'application/json',
      };
      if (key) {
        headers['Authorization'] = `Bearer ${key}`;
      }

      const testModel = model || 'gpt-4o-mini';
      const res = await fetch(chatUrl, {
        method: 'POST',
        headers,
        body: JSON.stringify({
          model: testModel,
          messages: [{ role: 'user', content: 'hi' }],
          max_tokens: 1,
        }),
        signal: AbortSignal.timeout(12000),
      });

      const latencyMs = Date.now() - startTime;
      if (res.ok) {
        return { success: true, latencyMs, message: `Connected successfully (${latencyMs}ms)` };
      } else {
        const body = await res.text().catch(() => '');
        let errMsg = `HTTP ${res.status}: ${res.statusText}`;
        try {
          const parsed = JSON.parse(body);
          if (parsed.error?.message) errMsg += ` - ${parsed.error.message}`;
          else if (parsed.message) errMsg += ` - ${parsed.message}`;
        } catch (_) {
          if (body) errMsg += ` - ${body.substring(0, 120)}`;
        }
        return { success: false, message: errMsg };
      }
    } catch (e: any) {
      return { success: false, message: e.name === 'TimeoutError' ? 'Connection timed out (12s)' : e.message };
    }
  }

  private async fetchProviderModelsList(
    provider?: string,
    baseUrl?: string,
    apiKey?: string
  ): Promise<{ success: boolean; models?: string[]; error?: string }> {
    try {
      const p = (provider || 'openai_compatible').toLowerCase();
      const effectiveBase = (baseUrl || '').trim().replace(/\/+$/, '');
      const key = this.resolveApiKey(p, apiKey);

      if (p === 'ollama') {
        const url = effectiveBase || 'http://localhost:11434';
        const res = await fetch(`${url}/api/tags`, { signal: AbortSignal.timeout(8000) });
        if (!res.ok) throw new Error(`Ollama returned HTTP ${res.status}`);
        const data: any = await res.json();
        const models = (data.models || []).map((m: any) => m.name || m.model).filter(Boolean);
        return { success: true, models };
      }

      if (p === 'gemini') {
        const base = effectiveBase || 'https://generativelanguage.googleapis.com/v1beta';
        const res = await fetch(`${base}/models`, {
          headers: key ? { 'x-goog-api-key': key } : {},
          signal: AbortSignal.timeout(10000),
        });
        if (!res.ok) throw new Error(`Gemini returned HTTP ${res.status}`);
        const data: any = await res.json();
        const models = (data.models || [])
          .map((m: any) => String(m.name || '').replace(/^models\//, ''))
          .filter(Boolean);
        return { success: true, models };
      }

      if (p === 'anthropic' || p === 'claude') {
        const base = effectiveBase || 'https://api.anthropic.com';
        const url = base.endsWith('/v1') ? `${base}/models` : `${base}/v1/models`;
        const res = await fetch(url, {
          headers: {
            'anthropic-version': '2023-06-01',
            ...(key ? { 'x-api-key': key } : {}),
          },
          signal: AbortSignal.timeout(10000),
        });
        if (!res.ok) throw new Error(`Anthropic returned HTTP ${res.status}`);
        const data: any = await res.json();
        const models = (data.data || []).map((m: any) => m.id).filter(Boolean);
        return { success: true, models };
      }

      let modelsUrl = effectiveBase;
      if (!modelsUrl) {
        if (p === 'hetzner') modelsUrl = 'https://inference.hetzner.com/v1';
        else if (p === 'melious') modelsUrl = 'https://api.melious.ai/v1';
        else if (p === 'deepseek') modelsUrl = 'https://api.deepseek.com/v1';
        else if (p === 'mistral') modelsUrl = 'https://api.mistral.ai/v1';
        else if (p === 'groq') modelsUrl = 'https://api.groq.com/openai/v1';
        else modelsUrl = 'https://api.openai.com/v1';
      }

      modelsUrl = modelsUrl.replace(/\/chat\/completions$/, '');
      if (!modelsUrl.endsWith('/models')) {
        modelsUrl = `${modelsUrl}/models`;
      }

      const headers: Record<string, string> = {};
      if (key) {
        headers['Authorization'] = `Bearer ${key}`;
      }

      const res = await fetch(modelsUrl, { headers, signal: AbortSignal.timeout(10000) });
      if (!res.ok) {
        const errText = await res.text().catch(() => '');
        throw new Error(`HTTP ${res.status}: ${errText.substring(0, 120)}`);
      }

      const data: any = await res.json();
      let models: string[] = [];
      if (Array.isArray(data.data)) {
        models = data.data.map((m: any) => m.id).filter(Boolean);
      } else if (Array.isArray(data)) {
        models = data.map((m: any) => m.id || m.name).filter(Boolean);
      } else if (Array.isArray(data.models)) {
        models = data.models.map((m: any) => m.id || m.name).filter(Boolean);
      }

      models.sort();
      return { success: true, models };
    } catch (e: any) {
      return { success: false, error: e.name === 'TimeoutError' ? 'Timeout fetching models' : e.message };
    }
  }

  private async testServerConnection(
    rawUrl?: string,
    rawApiKey?: string
  ): Promise<{ success: boolean; latencyMs?: number; workflowsCount?: number; message: string }> {
    const startTime = Date.now();
    const baseUrl = (rawUrl || '').trim().replace(/\/+$/, '');
    if (!baseUrl) {
      return { success: false, message: 'Server URL is required.' };
    }
    try {
      const headers: Record<string, string> = { 'Content-Type': 'application/json' };
      const apiKey = (rawApiKey || '').trim();
      if (apiKey) {
        headers['Authorization'] = `Bearer ${apiKey}`;
      }
      const healthRes = await fetch(`${baseUrl}/health`, {
        headers,
        signal: AbortSignal.timeout(8000),
      });
      if (!healthRes.ok) {
        return {
          success: false,
          message: `Health check failed (HTTP ${healthRes.status}: ${healthRes.statusText})`,
        };
      }
      let workflowsCount: number | undefined;
      try {
        const tasksRes = await fetch(`${baseUrl}/api/v1/tasks`, {
          headers,
          signal: AbortSignal.timeout(8000),
        });
        if (tasksRes.ok) {
          const data: any = await tasksRes.json();
          if (Array.isArray(data?.tasks)) {
            workflowsCount = data.tasks.length;
          }
        } else if (tasksRes.status === 401 || tasksRes.status === 403) {
          return {
            success: false,
            message: `Server reachable, but API key rejected (HTTP ${tasksRes.status})`,
          };
        }
      } catch (_) {}
      const latencyMs = Date.now() - startTime;
      const wfInfo = workflowsCount !== undefined ? `, ${workflowsCount} workflows available` : '';
      return {
        success: true,
        latencyMs,
        workflowsCount,
        message: `Connected (${latencyMs}ms${wfInfo})`,
      };
    } catch (e: any) {
      return {
        success: false,
        message: e.name === 'TimeoutError' ? 'Connection timed out (8s)' : `Connection failed: ${e.message}`,
      };
    }
  }

  private async testMcpServerTools(
    server: McpServerItem
  ): Promise<{ success: boolean; tools?: Array<{ name: string; description: string }>; error?: string }> {
    return new Promise((resolve) => {
      try {
        const rawCmd = (server.command || '').trim();
        if (!rawCmd) {
          resolve({ success: false, error: 'Command is empty.' });
          return;
        }
        const cmdParts = rawCmd.split(/\s+/).filter(Boolean);
        const exe = cmdParts[0];
        const extraArgs = cmdParts.slice(1);
        const allArgs = [...extraArgs, ...(server.args || [])];

        const childEnv: Record<string, string> = {};
        for (const [k, v] of Object.entries(process.env)) {
          if (v !== undefined) childEnv[k] = v;
        }
        if (server.env && typeof server.env === 'object') {
          for (const [k, v] of Object.entries(server.env)) {
            if (v !== undefined && v !== null && String(v).trim() !== '') {
              childEnv[k] = String(v);
            }
          }
        }

        const proc = cp.spawn(exe, allArgs, {
          env: childEnv,
          shell: true,
          stdio: ['pipe', 'pipe', 'pipe'],
        });

        let resolved = false;
        let stderrBuf = '';
        let stdoutBuf = '';

        const finish = (res: { success: boolean; tools?: Array<{ name: string; description: string }>; error?: string }) => {
          if (resolved) return;
          resolved = true;
          clearTimeout(timer);
          try {
            proc.kill();
          } catch (_) {}
          resolve(res);
        };

        const timer = setTimeout(() => {
          finish({
            success: false,
            error: `Timed out after 15s waiting for MCP tools list.${stderrBuf ? ' Stderr: ' + stderrBuf.trim().slice(0, 200) : ''}`,
          });
        }, 15000);

        proc.on('error', (err) => {
          finish({ success: false, error: `Failed to spawn process: ${err.message}` });
        });

        proc.stderr.on('data', (chunk: Buffer) => {
          stderrBuf += chunk.toString();
        });

        proc.stdout.on('data', (chunk: Buffer) => {
          stdoutBuf += chunk.toString();
          const lines = stdoutBuf.split(/\r?\n/);
          stdoutBuf = lines.pop() || '';
          for (const line of lines) {
            const trimmed = line.trim();
            if (!trimmed.startsWith('{')) continue;
            try {
              const msg = JSON.parse(trimmed);
              if (msg.id === 1 && msg.result) {
                const initNotif = JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n';
                const listReq = JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list', params: {} }) + '\n';
                proc.stdin.write(initNotif + listReq);
              } else if (msg.id === 2 && msg.result) {
                const rawTools = Array.isArray(msg.result.tools) ? msg.result.tools : [];
                const tools = rawTools.map((t: any) => ({
                  name: String(t.name || ''),
                  description: String(t.description || ''),
                }));
                finish({ success: true, tools });
              } else if (msg.error) {
                finish({ success: false, error: msg.error.message || JSON.stringify(msg.error) });
              }
            } catch (_) {}
          }
        });

        proc.on('close', (code) => {
          if (!resolved) {
            finish({
              success: false,
              error: `Process exited (code ${code}) before returning tools.${stderrBuf ? ' ' + stderrBuf.trim().slice(0, 200) : ''}`,
            });
          }
        });

        const initReq =
          JSON.stringify({
            jsonrpc: '2.0',
            id: 1,
            method: 'initialize',
            params: {
              protocolVersion: '2024-11-05',
              capabilities: {},
              clientInfo: { name: 'tealkit-vscode', version: '0.1.4' },
            },
          }) + '\n';
        proc.stdin.write(initReq);
      } catch (e: any) {
        resolve({ success: false, error: e.message || String(e) });
      }
    });
  }

  private loadClaudePermissionRules(wsRoot: string): {
    filePath: string;
    allow: string[];
    ask: string[];
    deny: string[];
  } {
    const filePath = path.join(wsRoot, '.claude', 'settings.local.json');
    let allow: string[] = [];
    let ask: string[] = [];
    let deny: string[] = [];
    try {
      if (fs.existsSync(filePath)) {
        const parsed = JSON.parse(fs.readFileSync(filePath, 'utf-8'));
        const perms = parsed?.permissions || {};
        if (Array.isArray(perms.allow)) allow = perms.allow.map((s: any) => String(s)).filter(Boolean);
        if (Array.isArray(perms.ask)) ask = perms.ask.map((s: any) => String(s)).filter(Boolean);
        if (Array.isArray(perms.deny)) deny = perms.deny.map((s: any) => String(s)).filter(Boolean);
      }
    } catch (_) {}
    return { filePath, allow, ask, deny };
  }

  private saveClaudePermissionRules(
    wsRoot: string,
    rules: { allow: string[]; ask: string[]; deny: string[] }
  ): { filePath: string; allow: string[]; ask: string[]; deny: string[] } {
    const dir = path.join(wsRoot, '.claude');
    const filePath = path.join(dir, 'settings.local.json');
    let existing: Record<string, any> = {};
    try {
      if (fs.existsSync(filePath)) {
        const parsed = JSON.parse(fs.readFileSync(filePath, 'utf-8'));
        if (parsed && typeof parsed === 'object') existing = parsed;
      }
    } catch (_) {}

    const clean = (arr: any[]) =>
      Array.from(new Set((Array.isArray(arr) ? arr : []).map((s) => String(s || '').trim()).filter(Boolean)));
    const allow = clean(rules.allow);
    const ask = clean(rules.ask);
    const deny = clean(rules.deny);

    existing.permissions = {
      ...(existing.permissions && typeof existing.permissions === 'object' ? existing.permissions : {}),
      allow,
      ask,
      deny,
    };
    try {
      if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
      fs.writeFileSync(filePath, JSON.stringify(existing, null, 2) + '\n', 'utf-8');
    } catch (_) {}
    return { filePath, allow, ask, deny };
  }

  private _getHtmlForWebview(webview: vscode.Webview): string {
    const scriptUri = webview.asWebviewUri(vscode.Uri.joinPath(this._extensionUri, 'media', 'chat.js'));
    const styleUri = webview.asWebviewUri(vscode.Uri.joinPath(this._extensionUri, 'media', 'chat.css'));

    return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>TealKit Agent</title>
  <link rel="stylesheet" href="${styleUri}">
</head>
<body>
  <div class="tealkit-container">
    <!-- Header / Status Bar -->
    <div class="header">
      <div class="status-row">
        <div class="brand">
          <span class="brand-dot"></span>
          <span class="agent-title">TealKit Coder</span>
          <select id="engine-select" class="engine-select" title="Switch Agent Engine (TealKit CLI or user-installed Claude Code CLI)">
            <option value="tealkit">🦆 TealKit</option>
            <option value="claude">✦ Claude Code</option>
          </select>
        </div>
        <div class="header-badges">
          <span id="claude-quota-badge" class="badge-mini quota-badge hidden" title="Claude Code Rate-Limit Quota"></span>
          <span id="tokens-badge" class="badge-mini tokens-badge" title="Session Tokens &amp; Estimated Cost">0 tok</span>
          <span id="tools-badge" class="badge-mini" title="Active Tools">0 tools</span>
          <span id="agent-status-badge" class="badge">Connecting...</span>
          <button id="restart-agent-btn" class="gear-btn" title="Restart Agent Process">🔄</button>
          
        </div>
      </div>

      <!-- Navigation Tabs -->
      <div class="tabs-nav">
        <button id="tab-btn-chat" class="tab-btn active" data-tab="chat">💬 Chat</button>
        <button id="tab-btn-llms" class="tab-btn" data-tab="llms">🤖 LLMs</button>
        <button id="tab-btn-mcp" class="tab-btn" data-tab="mcp">🔌 MCP Tools</button>
        <button id="tab-btn-websearch" class="tab-btn" data-tab="websearch">🔍 Web Search</button>
        <button id="tab-btn-skills" class="tab-btn" data-tab="skills">🧩 Skills</button>
        <button id="tab-btn-memory" class="tab-btn" data-tab="memory">🧠 Memory</button>
        <button id="tab-btn-server" class="tab-btn" data-tab="server">☁️ Server</button>
        <button id="tab-btn-settings" class="tab-btn" data-tab="settings">⚙ Settings</button>
        <button id="tab-btn-env" class="tab-btn" data-tab="env">🔑 .env</button>
      </div>
    </div>

    <!-- TAB 1: Chat View -->
    <div id="panel-chat" class="tab-panel active">
      <div class="controls-row">
        <select id="mode-select" class="dropdown mode-select" title="Agent Mode">
          <option value="code">💻 Code</option>
          <option value="architect">📐 Architect / Plan</option>
          <option value="ask">💬 Ask</option>
          <option value="rag">📚 RAG</option>
        </select>
        <select id="model-select" class="dropdown model-select" title="LLM Profile / Model">
          <option value="">(Loading models...)</option>
        </select>
        <select id="effort-select" class="dropdown effort-select hidden" title="Reasoning Effort (--effort)">
          <option value="">Effort: Default</option>
        </select>
      </div>

      <!-- Attached Skills Bar in Chat -->
      <div id="attached-skills-bar" class="attached-skills-bar">
        <span class="attached-label">Skills:</span>
        <div id="attached-skills-chips" class="attached-skills-chips">
          <span class="no-skills-text">(none attached)</span>
        </div>
        <button id="quick-attach-btn" class="mini-chip-btn" title="Attach Skill to session">+ Attach</button>
      </div>

      <!-- Pinned Claude Code CLI status / login banner -->
      <div id="claude-banner" class="claude-status-banner hidden"></div>

      <!-- Message Thread -->
      <div id="messages" class="messages-container">
        <div class="welcome-box">
          <h4>👋 Welcome to TealKit Coder</h4>
          <p>Your workspace coding agent is ready. Ask questions, build features, run tests, or plan implementations.</p>
          <div class="quick-actions">
            <button class="quick-btn" onclick="sendQuickPrompt('/plan ')">📐 /plan</button>
            <button class="quick-btn" onclick="sendQuickPrompt('Check project structure and tasks')">🔍 Inspect</button>
            <button class="quick-btn" onclick="openTasksFile()">📋 tasks.md</button>
          </div>
        </div>
      </div>

      <!-- Active Background Tasks Indicator (Claude Code subagents / background shells) -->
      <div id="bg-tasks-bar" class="bg-tasks-bar hidden"></div>

      <!-- Active Sub-Agent / Tool Indicator -->
      <div id="activity-indicator" class="activity-bar hidden">
        <div class="spinner"></div>
        <span id="activity-text">Agent is thinking...</span>
        <button id="cancel-btn" class="cancel-btn" title="Cancel operation">✕ Cancel</button>
      </div>

      <!-- Antigravity-Style Queued Prompts Tray -->
      <div id="prompt-queue-tray" class="prompt-queue-tray hidden"></div>

      <!-- Input Footer -->
      <div class="input-area">
        <div id="at-mention-popup" class="at-mention-popup hidden"></div>
        <div id="attachments-bar" class="attachments-bar hidden"></div>
        <div class="textarea-container">
          <textarea id="prompt-input" rows="2" placeholder="Ask TealKit, type @ for files, Ctrl+V to paste image, or /plan... (Ctrl+Enter to send)"></textarea>
        </div>
        <div class="input-actions">
          <div class="input-left">
            <button id="attach-file-btn" class="icon-btn" title="Attach File or Image">📎</button>
            <button id="at-file-btn" class="icon-btn" title="Mention Workspace File (@)">@</button>
            <button id="new-session-btn" class="icon-btn" title="New Session (Start fresh chat)">➕</button>
            <button id="history-btn" class="icon-btn" title="Session History (Load / Continue saved sessions)">🕒</button>
            <button id="clear-btn" class="icon-btn" title="Clear Session">🧹</button>
            <button id="tasks-btn" class="icon-btn" title="Open tasks.md">📋</button>
          </div>
          <div class="input-right">
            <button id="queue-btn" class="queue-btn hidden" title="Add prompt to queue while agent is working (Ctrl+Enter)">+ Queue</button>
            <button id="send-btn" class="send-btn">Send ↵</button>
          </div>
        </div>
      </div>
    </div>

    <!-- TAB 2: LLM Configuration Panel -->
    <div id="panel-llms" class="tab-panel hidden">
      <div class="config-banner">
        <div class="config-path-box">
          <span class="config-label">Source:</span>
          <span id="llm-file-path" class="config-path" title="Config file path">loading...</span>
        </div>
        <button id="open-llm-file-btn" class="mini-btn" title="Open in VS Code Editor">📄 Open</button>
      </div>

      <div class="panel-actions-bar">
        <span class="panel-section-title">Configured LLM Profiles</span>
        <div class="panel-btn-group">
          <button id="add-llm-btn" class="primary-btn-sm">+ Add Profile</button>
          <button id="refresh-llm-btn" class="icon-btn-sm" title="Refresh">🔄</button>
        </div>
      </div>

      <div id="llm-list" class="cards-list">
        <div class="loading-state">Loading LLM profiles...</div>
      </div>
    </div>

    <!-- TAB 3: MCP Servers Panel -->
    <div id="panel-mcp" class="tab-panel hidden">
      <div class="config-banner">
        <div class="config-path-box">
          <span class="config-label">Source:</span>
          <span id="mcp-file-path" class="config-path" title="Config file path">loading...</span>
        </div>
        <button id="open-mcp-file-btn" class="mini-btn" title="Open in VS Code Editor">📄 Open</button>
      </div>

      <div class="panel-actions-bar">
        <span class="panel-section-title">External MCP Servers</span>
        <div class="panel-btn-group">
          <button id="add-mcp-btn" class="primary-btn-sm">+ Add Server</button>
          <button id="refresh-mcp-btn" class="icon-btn-sm" title="Refresh">🔄</button>
        </div>
      </div>

      <div id="mcp-list" class="cards-list">
        <div class="loading-state">Loading MCP servers...</div>
      </div>

      <div class="panel-actions-bar" style="margin-top: 14px;">
        <span class="panel-section-title">Preconfigured Built-in Tools</span>
      </div>
      <div id="preconfigured-tools-list" class="cards-list">
        <div class="loading-state">Loading built-in tools...</div>
      </div>
    </div>

    <!-- TAB: Web Search Configuration (web_search.yaml) -->
    <div id="panel-websearch" class="tab-panel hidden">
      <div class="config-banner">
        <div class="config-path-box">
          <span class="config-label">web_search.yaml:</span>
          <span id="ws-file-path" class="config-path" title="web_search.yaml path">loading...</span>
        </div>
        <button id="open-ws-file-btn" class="mini-btn" title="Open web_search.yaml in VS Code Editor">📄 Open</button>
      </div>

      <div class="settings-form-container">
        <div id="ws-save-status" class="hint-status" style="margin-bottom: 4px;"></div>

        <div class="settings-section-card">
          <div class="section-card-title">Search Provider (<code>web_search.yaml</code>)</div>
          <p class="memory-desc" style="margin-bottom: 10px;">
            Configures the built-in <code>web_search</code> tool. Supports <code>\${ENV_VAR}</code> placeholders from <code>~/.tealkitcoder/.env</code> (or system environment). DuckDuckGo works without an API key.
          </p>
          <div class="form-group">
            <label for="ws-provider">Provider</label>
            <select id="ws-provider">
              <option value="duckduckgo">duckduckgo (Free, no key required)</option>
              <option value="serpapi">serpapi (Google Search via SerpApi)</option>
              <option value="serper">serper (Google Search via Serper.dev)</option>
              <option value="auto">auto (Use API key if set, else DuckDuckGo)</option>
            </select>
          </div>
          <div class="form-group">
            <label for="ws-api-key">API Key (or <code>\${SERP_API_KEY}</code>)</label>
            <div class="input-with-eye">
              <input type="password" id="ws-api-key" placeholder="\${SERP_API_KEY} or paste key" />
              <button type="button" id="toggle-ws-apikey-visibility" class="eye-btn" title="Toggle visibility">👁</button>
            </div>
          </div>
          <div class="form-group">
            <label for="ws-max-results">Max Results (1 - 20)</label>
            <input type="number" id="ws-max-results" min="1" max="20" value="15" />
          </div>
          <div style="padding-top: 6px;">
            <button id="btn-save-websearch" class="primary-btn" style="width: 100%;">💾 Save Web Search Config</button>
          </div>
        </div>
      </div>
    </div>

    <!-- TAB 4: Skills Panel (pic2) -->
    <div id="panel-skills" class="tab-panel hidden">
      <div class="config-banner">
        <div class="config-path-box">
          <span class="config-label">Skills Dir:</span>
          <span id="skills-dir-path" class="config-path" title="Skills folder">loading...</span>
        </div>
        <button id="open-skills-folder-btn" class="mini-btn" title="Open folder">📁 Open</button>
      </div>

      <div class="panel-actions-bar">
        <span class="panel-section-title">Available Agent Skills</span>
        <div class="panel-btn-group">
          <button id="add-skill-btn" class="primary-btn-sm">+ New Skill</button>
          <button id="refresh-skills-btn" class="icon-btn-sm" title="Refresh">🔄</button>
        </div>
      </div>

      <div id="skills-list" class="cards-list">
        <div class="loading-state">Loading skills...</div>
      </div>
    </div>

    <!-- TAB 5: Memory Archive Panel (pic1) -->
    <div id="panel-memory" class="tab-panel hidden">
      <div class="memory-header-box">
        <div class="memory-title-row">
          <span class="memory-icon">🧠</span>
          <span class="memory-heading">Memory Archive</span>
        </div>
        <p class="memory-desc">
          Past conversation turns are automatically compressed into episodic memory. The agent can recall past architecture decisions and solutions via <code>retrieve_memory</code>.
        </p>
      </div>

      <div class="panel-actions-bar">
        <span class="panel-section-title">Saved Chat Sessions (.tealkit/sessions)</span>
        <div class="panel-btn-group">
          <button id="memory-new-session-btn" class="primary-btn-sm" title="Start a new chat session">+ New Session</button>
          <button id="refresh-sessions-btn" class="icon-btn-sm" title="Refresh Sessions">🔄</button>
        </div>
      </div>

      <div id="saved-sessions-list" class="cards-list" style="max-height: 240px; overflow-y: auto; flex-shrink: 0; margin-bottom: 12px;">
        <div class="loading-state">Loading saved chat sessions...</div>
      </div>

      <div class="panel-actions-bar">
        <span class="panel-section-title">Archived Episodic Memories</span>
        <div class="panel-btn-group">
          <button id="archive-now-btn" class="primary-btn-sm" title="Archive active turns now">🧠 Archive Now</button>
          <button id="refresh-memory-btn" class="icon-btn-sm" title="Refresh">🔄</button>
        </div>
      </div>

      <div id="memory-list" class="cards-list">
        <div class="loading-state">Loading memory archives...</div>
      </div>
    </div>

    <!-- TAB 6: Server & Scheduled Workflows Panel -->
    <div id="panel-server" class="tab-panel hidden">
      <div class="config-banner">
        <div class="config-path-box">
          <span class="config-label">server.yaml:</span>
          <span id="server-config-path" class="config-path">loading...</span>
        </div>
        <button id="open-server-file-btn" class="mini-btn" title="Open server.yaml">📄 Open</button>
      </div>

      <div class="panel-actions-bar">
        <span class="panel-section-title">TealKit Server Profiles</span>
        <div class="panel-btn-group">
          <button id="add-server-btn" class="primary-btn-sm">+ Add Profile</button>
          <button id="refresh-server-btn" class="icon-btn-sm" title="Refresh">🔄</button>
        </div>
      </div>

      <div id="server-profiles-list" class="cards-list">
        <div class="loading-state">Loading server profiles...</div>
      </div>

      <div class="panel-actions-bar" style="margin-top: 14px;">
        <span class="panel-section-title">Remote Scheduled Workflows</span>
        <button id="refresh-workflows-btn" class="icon-btn-sm" title="Refresh Workflows">🔄</button>
      </div>

      <div id="workflows-list" class="cards-list">
        <div class="loading-state">Loading workflows from server...</div>
      </div>
    </div>

    <!-- TAB 7: Generic CLI Settings Panel -->
    <div id="panel-settings" class="tab-panel hidden">
      <!-- Claude Code Engine Settings (shown only when Claude Code engine is active) -->
      <div id="claude-settings-section" class="settings-form-container hidden">
        <div class="config-banner">
          <div class="config-path-box">
            <span class="config-label">Engine:</span>
            <span id="claude-cli-status" class="config-path">Detecting Claude Code CLI...</span>
          </div>
          <button id="btn-open-claude-settings" class="mini-btn" title="Open ~/.claude/settings.json">📄 ~/.claude/settings.json</button>
        </div>
        <div id="claude-save-status" class="hint-status" style="margin-bottom: 4px;"></div>

        <div class="settings-section-card" id="claude-usage-card">
          <div class="section-card-title">Claude Usage Limits (Pro / Max)</div>
          <div id="claude-usage-empty" class="field-hint">Send a prompt in Claude Code mode to display live 5-hour &amp; 7-day quota usage.</div>
          <div id="claude-usage-bars" class="hidden">
            <div class="quota-row">
              <div class="quota-row-head">
                <span>5-Hour Session Window</span>
                <span id="claude-quota-5h-pct">0%</span>
              </div>
              <div class="quota-bar-track"><div id="claude-quota-5h-fill" class="quota-bar-fill" style="width: 0%;"></div></div>
              <div id="claude-quota-5h-reset" class="field-hint"></div>
            </div>
            <div class="quota-row" style="margin-top: 8px;">
              <div class="quota-row-head">
                <span>Weekly Limit (7 Days)</span>
                <span id="claude-quota-7d-pct">0%</span>
              </div>
              <div class="quota-bar-track"><div id="claude-quota-7d-fill" class="quota-bar-fill" style="width: 0%;"></div></div>
              <div id="claude-quota-7d-reset" class="field-hint"></div>
            </div>
          </div>
        </div>

        <div class="settings-section-card">
          <div class="section-card-title">Claude Code CLI Settings</div>
          <div class="form-group">
            <label for="claude-cfg-cli-path">Claude CLI Executable Path (optional)</label>
            <input type="text" id="claude-cfg-cli-path" placeholder="Auto-detect 'claude' on PATH" />
            <div class="field-hint">Uses your locally installed Claude Code CLI and existing <code>claude auth login</code> session. Leave empty to auto-detect.</div>
          </div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="claude-cfg-permission-mode">Permission Mode (<code>--permission-mode</code>)</label>
              <select id="claude-cfg-permission-mode">
                <option value="default">default (Ask on edits &amp; commands)</option>
                <option value="auto">auto (Auto-approve safe actions, guard risky ones)</option>
                <option value="acceptEdits">acceptEdits (Auto-accept file edits)</option>
                <option value="plan">plan (Read-only planning)</option>
              </select>
            </div>
            <div class="form-group">
              <label for="claude-cfg-effort">Default Reasoning Effort (<code>--effort</code>)</label>
              <select id="claude-cfg-effort">
                <option value="">Model Default</option>
                <option value="low">low</option>
                <option value="medium">medium</option>
                <option value="high">high</option>
                <option value="xhigh">xhigh</option>
                <option value="max">max</option>
              </select>
            </div>
          </div>
          <div class="form-group">
            <label for="claude-cfg-add-dirs">Additional Allowed Directories (<code>--add-dir</code>, one per line)</label>
            <textarea id="claude-cfg-add-dirs" rows="2" placeholder="C:\projects\shared-lib&#10;C:\projects\sibling-repo"></textarea>
            <div class="field-hint">VS Code multi-root folders are forwarded automatically. Add sibling project folders here so Claude can read/edit across repositories.</div>
          </div>
          <div class="form-group-checkbox" style="margin-top: 6px;">
            <label>
              <input type="checkbox" id="claude-cfg-share-mcp" />
              <span>Use TealKit MCP Servers (<code>mcp.yaml</code>) in Claude Code (<code>--mcp-config</code>)</span>
            </label>
            <div class="field-hint" style="margin-left: 22px;">Forwards enabled MCP servers from TealKit's <code>mcp.yaml</code> (with <code>.env</code> variable expansion) to Claude Code alongside Claude's own MCP config.</div>
          </div>
          <div class="form-group-checkbox" style="margin-top: 6px;">
            <label>
              <input type="checkbox" id="claude-cfg-auto-continue-bg" checked />
              <span>Auto-continue when background tasks finish while idle</span>
            </label>
            <div class="field-hint" style="margin-left: 22px;">Automatically notifies and resumes Claude Code if all background shells/agents finish while the chat is idle.</div>
          </div>
          <div style="display: flex; gap: 6px; flex-wrap: wrap; margin-top: 6px;">
            <button type="button" id="btn-claude-compact" class="mini-btn" title="Compact current Claude conversation to free context &amp; save quota">🗜 /compact Context</button>
            <button type="button" id="btn-open-claude-md" class="mini-btn" title="Open or create project CLAUDE.md memory instructions">📄 CLAUDE.md</button>
            <button type="button" id="btn-open-claude-local-settings" class="mini-btn" title="Open .claude/settings.local.json">📄 .claude/settings.local.json</button>
          </div>
        </div>

        <div class="settings-section-card">
          <div class="section-card-title" style="display:flex; justify-content:space-between; align-items:center;">
            <span>Permission Rules (<code>.claude/settings.local.json</code>)</span>
            <button type="button" id="btn-refresh-claude-rules" class="icon-btn-sm" title="Reload rules">🔄</button>
          </div>
          <div class="field-hint">Fine-grained Claude tool patterns, e.g. <code>Read(//c/projects/shared/**)</code>, <code>Bash(git status:*)</code>, <code>WebFetch</code>.</div>
          <div class="claude-rule-add-row">
            <select id="claude-rule-bucket" class="dropdown" style="flex:0 0 82px;">
              <option value="allow">Allow</option>
              <option value="ask">Ask</option>
              <option value="deny">Deny</option>
            </select>
            <input type="text" id="claude-rule-input" placeholder="e.g. Bash(dotnet test:*) or Read(//c/projects/**)" style="flex:1;" />
            <button type="button" id="btn-add-claude-rule" class="primary-btn-sm">+ Add</button>
          </div>
          <div id="claude-rules-list" class="claude-rules-list">
            <div class="field-hint">Loading permission rules...</div>
          </div>
        </div>

        <div style="display: flex; gap: 6px; flex-wrap: wrap; padding: 6px 0;">
          <button id="btn-save-claude-settings" class="primary-btn" style="flex: 1;">💾 Save Claude Settings</button>
          <button id="btn-claude-auth-login" class="secondary-btn" title="Launch 'claude auth login' in a terminal to sign in to Claude Code CLI">🔑 Sign in (claude auth login)</button>
        </div>
      </div>

      <!-- TealKit CLI Settings (shown when TealKit engine is active) -->
      <div id="tealkit-settings-section">
      <div class="config-banner">
        <div class="config-path-box">
          <span class="config-label">config.yaml:</span>
          <span id="cli-config-path" class="config-path">loading...</span>
        </div>
        <div style="display: flex; gap: 4px;">
          <button id="reload-config-btn" class="mini-btn" title="Reload config.yaml from disk">🔄 Reload</button>
          <button id="open-config-file-btn" class="mini-btn" title="Open config.yaml">📄 Open</button>
        </div>
      </div>

      <div class="settings-form-container">
        <div id="cfg-save-status" class="hint-status" style="margin-bottom: 4px;"></div>

        <div class="settings-section-card">
          <div class="section-card-title">Execution & Session Limits</div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="cfg-max-turns">Max Session Turns</label>
              <input type="number" id="cfg-max-turns" min="1" max="5000" value="500" />
            </div>
            <div class="form-group">
              <label for="cfg-max-size-mb">Max Session Size (MB)</label>
              <input type="number" id="cfg-max-size-mb" min="1" max="500" value="10" />
            </div>
          </div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="cfg-max-session-files">Max Session Files (1–100)</label>
              <input type="number" id="cfg-max-session-files" min="1" max="100" value="10" />
            </div>
            <div class="form-group">
              <label for="cfg-max-reload-messages">Max Reload Messages (10–500)</label>
              <input type="number" id="cfg-max-reload-messages" min="10" max="500" value="100" />
            </div>
          </div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="cfg-max-tool-iterations">Max Tool Iterations</label>
              <input type="number" id="cfg-max-tool-iterations" min="1" max="500" value="100" />
            </div>
            <div class="form-group">
              <label for="cfg-progressive-tools">Progressive Tool Discovery</label>
              <select id="cfg-progressive-tools">
                <option value="auto">auto</option>
                <option value="on">on</option>
                <option value="off">off</option>
              </select>
            </div>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-auto-save" checked />
              <span>Auto-Save Session History (<code>session.auto_save</code>)</span>
            </label>
          </div>
        </div>

        <div class="settings-section-card">
          <div class="section-card-title">Context, Planning & Prompt</div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="cfg-compression-threshold">Compression Threshold (tokens)</label>
              <input type="number" id="cfg-compression-threshold" min="500" max="100000" step="500" value="4000" />
            </div>
            <div class="form-group">
              <label for="cfg-submit-key">CLI Submit Key</label>
              <select id="cfg-submit-key">
                <option value="enter">enter</option>
                <option value="ctrl-enter">ctrl-enter</option>
                <option value="double-enter">double-enter</option>
              </select>
            </div>
          </div>
          <div class="form-group">
            <label for="cfg-terminal-shell">Default Terminal Shell (<code>agent.terminal_shell</code>)</label>
            <input type="text" id="cfg-terminal-shell" list="cfg-terminal-shell-list" placeholder="auto, git-bash, powershell, pwsh, cmd, bash, zsh, sh, or custom path" />
            <datalist id="cfg-terminal-shell-list">
              <option value="auto"></option>
              <option value="git-bash"></option>
              <option value="powershell"></option>
              <option value="pwsh"></option>
              <option value="cmd"></option>
              <option value="bash"></option>
              <option value="zsh"></option>
              <option value="sh"></option>
            </datalist>
            <div id="cfg-terminal-shell-hint" class="field-hint">On Windows, <code>auto</code> automatically selects <code>git-bash</code> when Git Bash is detected in PATH (falling back to <code>powershell</code>).</div>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-planning" checked />
              <span>Enable Planning Phase (<code>agent.planning</code>)</span>
            </label>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-compact-tools" checked />
              <span>Compact Tool Schemas (<code>compact_tools</code>)</span>
            </label>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-multiline" />
              <span>Multiline CLI Prompt Input (<code>prompt.multiline</code>)</span>
            </label>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-auto-paste-images" checked />
              <span>Auto-Paste Clipboard Images (<code>prompt.auto_paste_images</code>)</span>
            </label>
          </div>
        </div>

        <div class="settings-section-card">
          <div class="section-card-title">Workspace Folders &amp; Scratch Directory</div>
          <div class="form-group">
            <label for="cfg-temp-dir">Temporary / Scratch Directory (Outside Git, <code>temp_dir</code>)</label>
            <div class="input-with-browse">
              <input type="text" id="cfg-temp-dir" placeholder="C:\temp\tealkit (Windows) or /tmp/tealkit" />
              <button type="button" id="btn-browse-temp-dir" class="mini-btn" title="Browse for scratch directory">📂 Browse</button>
            </div>
            <div class="field-hint">Temporary scripts, logs, and scratch files are directed here to keep your Git workspace clean (automatically whitelisted Read &amp; Write).</div>
          </div>

          <div class="form-group" style="margin-top: 10px;">
            <label>Allowed Workspace Folders &amp; Discovery Scoping (<code>allowed_folders</code>)</label>
            <div id="cfg-workspace-whitelist-note" class="whitelist-note">Active Project Workspace and Temporary Directory are always whitelisted with Read &amp; Write permissions.</div>
            <div class="allowed-folder-add-row">
              <input type="text" id="cfg-allowed-folder-input" placeholder="e.g. C:\projects\shared-lib" style="flex: 1;" />
              <button type="button" id="btn-browse-allowed-folder" class="mini-btn" title="Browse folder">📂</button>
              <label class="allowed-folder-write-label" title="Allow creating/editing files in this folder">
                <input type="checkbox" id="cfg-allowed-folder-write" />
                <span>Write</span>
              </label>
              <button type="button" id="btn-add-allowed-folder" class="primary-btn-sm">+ Add</button>
            </div>
            <div id="cfg-allowed-folders-list" class="allowed-folders-list">
              <div class="field-hint">No additional folders configured.</div>
            </div>
          </div>

          <div class="form-group" style="margin-top: 8px;">
            <label for="cfg-outside-workspace-access">Access Outside Workspace Directory (<code>outside_workspace_access</code>)</label>
            <select id="cfg-outside-workspace-access">
              <option value="ask">Ask before access (Default)</option>
              <option value="deny">Always deny outside allowed folders</option>
              <option value="allow">Allow access outside workspace</option>
            </select>
            <div class="field-hint">Policy when the agent attempts to access paths outside the active workspace, scratch directory, and configured allowed folders.</div>
          </div>
        </div>

        <div class="settings-section-card">
          <div class="section-card-title">Tool Auto-Approval Checks</div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-perm-read" checked />
              <span>Auto-Approve Read Tools (<code>permissions.auto_approve_read</code>)</span>
            </label>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-perm-write" />
              <span>Auto-Approve Write / File Edit Tools (<code>permissions.auto_approve_write</code>)</span>
            </label>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-perm-delete" />
              <span>Auto-Approve File Delete Tools (<code>permissions.auto_approve_delete</code>)</span>
            </label>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-perm-execute" />
              <span>Auto-Approve Terminal Execution (<code>permissions.auto_approve_execute</code>)</span>
            </label>
          </div>
          <div class="form-group-checkbox">
            <label>
              <input type="checkbox" id="cfg-perm-network" />
              <span>Auto-Approve Network / Web Tools (<code>permissions.auto_approve_network</code>)</span>
            </label>
          </div>
        </div>

        <div class="settings-section-card">
          <div class="section-card-title">Granular Permission Rules (<code>permission_rules</code>)</div>
          <div class="field-hint">Per-command &amp; per-path patterns (<code>deny</code> &gt; <code>ask</code> &gt; <code>allow</code>), e.g. <code>terminal_exec(git status:*)</code>, <code>terminal_exec(rm -rf:*)</code>, <code>fs_write_file(*.g.dart)</code>.</div>
          <div class="claude-rule-add-row">
            <select id="cfg-rule-bucket" class="dropdown" style="flex:0 0 82px;">
              <option value="allow">Allow</option>
              <option value="ask">Ask</option>
              <option value="deny">Deny</option>
            </select>
            <input type="text" id="cfg-rule-input" placeholder="e.g. terminal_exec(dotnet test:*)" style="flex:1;" />
            <button type="button" id="btn-add-cfg-rule" class="primary-btn-sm">+ Add</button>
          </div>
          <div id="cfg-rules-list" class="claude-rules-list">
            <div class="field-hint">No granular permission rules configured.</div>
          </div>
        </div>

        <div class="settings-section-card">
          <div class="section-card-title">Lifecycle Hooks (<code>PreToolUse</code> / <code>PostToolUse</code>)</div>
          <div class="field-hint">Run shell commands before or after tools (env: <code>TEALKIT_TOOL_NAME</code>, <code>TEALKIT_TOOL_PATH</code>, <code>TEALKIT_TOOL_COMMAND</code>). Exit code <code>2</code> on <code>PreToolUse</code> blocks the tool call.</div>
          <div class="allowed-folder-add-row" style="flex-wrap: wrap;">
            <select id="cfg-hook-event" class="dropdown" style="flex:0 0 112px;">
              <option value="postToolUse">PostToolUse</option>
              <option value="preToolUse">PreToolUse</option>
            </select>
            <input type="text" id="cfg-hook-matcher" placeholder="Matcher e.g. fs_write_file|fs_replace_text" style="flex:1; min-width: 130px;" />
          </div>
          <div class="allowed-folder-add-row">
            <input type="text" id="cfg-hook-command" placeholder="Command e.g. dart format %TEALKIT_TOOL_PATH%" style="flex:1;" />
            <button type="button" id="btn-add-cfg-hook" class="primary-btn-sm">+ Add Hook</button>
          </div>
          <div id="cfg-hooks-list" class="claude-rules-list">
            <div class="field-hint">No lifecycle hooks configured.</div>
          </div>
        </div>

        <div class="settings-section-card">
          <div class="section-card-title">RAG (Retrieval-Augmented Generation) Settings</div>
          <div class="form-group-checkbox" style="margin-bottom: 8px;">
            <label>
              <input type="checkbox" id="cfg-rag-enabled" checked />
              <span>Enable Local RAG Indexing & Search (<code>rag.enabled</code>)</span>
            </label>
          </div>
          <div class="form-group">
            <label for="cfg-rag-db-path">Index Database Path</label>
            <input type="text" id="cfg-rag-db-path" placeholder="rag_index.db" />
          </div>
          <div class="form-group">
            <label for="cfg-rag-folders">Folder Sources (one path per line)</label>
            <textarea id="cfg-rag-folders" rows="2" placeholder="Leave empty or add local documentation directories..."></textarea>
          </div>
          <div class="form-group">
            <label for="cfg-rag-web">Web Sources (one URL per line)</label>
            <textarea id="cfg-rag-web" rows="2" placeholder="Leave empty or add documentation URLs..."></textarea>
          </div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="cfg-rag-max-pages">Max Crawl Pages</label>
              <input type="number" id="cfg-rag-max-pages" min="1" max="1000" value="50" />
            </div>
            <div class="form-group">
              <label for="cfg-rag-extensions">File Extensions (comma-sep)</label>
              <input type="text" id="cfg-rag-extensions" value=".txt, .md, .pdf, .docx, .csv, .json" />
            </div>
          </div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="cfg-rag-chunk-size">Chunk Size</label>
              <input type="number" id="cfg-rag-chunk-size" min="100" max="8000" step="50" value="1000" />
            </div>
            <div class="form-group">
              <label for="cfg-rag-chunk-overlap">Chunk Overlap</label>
              <input type="number" id="cfg-rag-chunk-overlap" min="0" max="2000" step="25" value="150" />
            </div>
          </div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="cfg-rag-embed-provider">Embedding Provider</label>
              <select id="cfg-rag-embed-provider">
                <option value="embedded">embedded</option>
                <option value="openai_compatible">openai_compatible</option>
                <option value="ollama">ollama</option>
                <option value="gemini">gemini</option>
                <option value="mistral">mistral</option>
              </select>
            </div>
            <div class="form-group">
              <label for="cfg-rag-embed-model">Embedding Model</label>
              <input type="text" id="cfg-rag-embed-model" placeholder="nomic-embed-text-v1.5.Q4_K_M.gguf" />
            </div>
          </div>
          <div class="form-row-2col">
            <div class="form-group">
              <label for="cfg-rag-embed-baseurl">Embedding Base URL</label>
              <input type="text" id="cfg-rag-embed-baseurl" placeholder="http://localhost:11434" />
            </div>
            <div class="form-group">
              <label for="cfg-rag-embed-gpulayers">Embedding GPU Layers</label>
              <input type="number" id="cfg-rag-embed-gpulayers" min="0" max="128" value="0" />
            </div>
          </div>
          <div class="form-group">
            <label for="cfg-rag-embed-apikey">Embedding API Key (optional)</label>
            <input type="password" id="cfg-rag-embed-apikey" placeholder="Leave blank if not required" />
          </div>
          <div class="form-row-3col">
            <div class="form-group">
              <label for="cfg-rag-search-mode">Search Mode</label>
              <select id="cfg-rag-search-mode">
                <option value="hybrid">hybrid</option>
                <option value="fts">fts</option>
                <option value="semantic">semantic</option>
              </select>
            </div>
            <div class="form-group">
              <label for="cfg-rag-max-chunks">Max Chunks</label>
              <input type="number" id="cfg-rag-max-chunks" min="1" max="50" value="5" />
            </div>
            <div class="form-group">
              <label for="cfg-rag-min-score">Min Score</label>
              <input type="number" id="cfg-rag-min-score" min="0" max="1" step="0.05" value="0.15" />
            </div>
          </div>
        </div>

        <div style="padding: 6px 0;">
          <button id="btn-save-cli-settings" class="primary-btn" style="width: 100%;">💾 Save & Sync Settings</button>
        </div>
      </div>
      </div>
    </div>

    <!-- TAB 8: .env Variables Editor Panel -->
    <div id="panel-env" class="tab-panel hidden">
      <div class="config-banner">
        <div class="config-path-box">
          <span class="config-label">SOURCE:</span>
          <span id="env-file-path" class="config-path">...loading</span>
        </div>
        <button id="open-env-file-btn" class="secondary-btn" title="Open .env in VS Code Editor">📄 Open</button>
      </div>

      <div class="section-header" style="margin-bottom: 6px;">
        <h3>Environment Variables (.env)</h3>
        <div class="action-group">
          <button id="btn-reload-env" class="icon-btn" title="Reload .env from disk">🔄</button>
        </div>
      </div>
      <div class="hint-status" style="margin-bottom: 10px; opacity: 0.85;">
        Modified <code>\${...}</code> variables take effect immediately for Load Models / Test API when saved (click Refresh in the header to reload into the running CLI engine).
      </div>

      <div class="form-group">
        <textarea
          id="env-file-editor"
          rows="16"
          spellcheck="false"
          placeholder="HETZNER_API_KEY=...&#10;MELIOUS_API_KEY=...&#10;MISTRAL_API_KEY=...&#10;OPENAI_API_KEY=...&#10;ANTHROPIC_API_KEY=...&#10;GEMINI_API_KEY=...&#10;DEEPSEEK_API_KEY=..."
          style="width: 100%; font-family: var(--vscode-editor-font-family, monospace); font-size: 12px; line-height: 1.5; resize: vertical; padding: 10px; background: var(--vscode-input-background); color: var(--vscode-input-foreground); border: 1px solid var(--vscode-input-border); border-radius: 6px;"
        ></textarea>
      </div>

      <div style="display: flex; align-items: center; gap: 10px; padding: 6px 0;">
        <button id="btn-save-env" class="primary-btn" style="flex: 1;">💾 Save .env</button>
      </div>
      <div id="env-save-status" class="hint-status"></div>
    </div>
  </div>

  <!-- LLM Modal Dialog -->
  <div id="llm-modal" class="modal-overlay hidden">
    <div class="modal-content">
      <div class="modal-header">
        <h3 id="llm-modal-title">Configure LLM Profile</h3>
        <button id="llm-modal-close" class="close-btn">✕</button>
      </div>
      <div class="modal-body">
        <div class="form-group">
          <label for="llm-input-name">Profile Name *</label>
          <input type="text" id="llm-input-name" placeholder="e.g. deepinfra_qwen3-coder" />
        </div>
        <div class="form-group">
          <label for="llm-input-provider">Provider</label>
          <select id="llm-input-provider">
            <option value="hetzner">🇪🇺 Hetzner AI</option>
            <option value="melious">🇪🇺 Melious AI</option>
            <option value="mistral">🇪🇺 Mistral AI</option>
            <option value="openai_compatible">OpenAI-compatible</option>
            <option value="gemini">Google Gemini</option>
            <option value="openai">OpenAI</option>
            <option value="anthropic">Anthropic Claude</option>
            <option value="ollama">Ollama (local)</option>
            <option value="deepseek">DeepSeek</option>
            <option value="groq">Groq</option>
            <option value="custom">Custom</option>
          </select>
        </div>
        <div class="form-group">
          <div class="label-with-action">
            <label for="llm-input-model">Model ID *</label>
            <button type="button" id="llm-btn-load-models" class="mini-action-btn" title="Query provider models list">&#128269; Load Models</button>
          </div>
          <input type="text" id="llm-input-model" list="llm-model-datalist" placeholder="e.g. Qwen/Qwen2.5-Coder-32B-Instruct" />
          <datalist id="llm-model-datalist"></datalist>
          <div id="llm-models-status" class="hint-status"></div>
        </div>
        <div class="form-group">
          <label for="llm-input-baseurl">Base URL (optional)</label>
          <input type="text" id="llm-input-baseurl" placeholder="e.g. https://inference.hetzner.com/v1 or https://api.melious.ai/v1" />
        </div>
        <div class="form-group">
          <label for="llm-input-apikey">API Key (optional if in ENV)</label>
          <div class="input-with-eye">
            <input type="password" id="llm-input-apikey" placeholder="Enter API Key or leave blank" />
            <button type="button" id="toggle-apikey-visibility" class="eye-btn" title="Toggle visibility">👁</button>
          </div>
        </div>
        <div class="form-row-2col">
          <div class="form-group">
            <label for="llm-input-temp">Temperature</label>
            <input type="number" id="llm-input-temp" step="0.05" min="0" max="2" placeholder="0.2" />
          </div>
          <div class="form-group">
            <label for="llm-input-maxtokens" title="Maximum output (completion) tokens per response. 0 = provider/model default (max_tokens omitted; Claude falls back to 4096).">Max Output Tokens</label>
            <input type="number" id="llm-input-maxtokens" step="256" min="0" max="2000000" placeholder="0 (provider default)" />
          </div>
        </div>
        <div class="form-row-3col">
          <div class="form-group">
            <label for="llm-input-context-size">Context Size</label>
            <input type="number" id="llm-input-context-size" step="1024" placeholder="e.g. 131072" />
          </div>
          <div class="form-group">
            <label for="llm-input-topp">Top P</label>
            <input type="number" id="llm-input-topp" step="0.05" min="0" max="1" placeholder="0.95" />
          </div>
          <div class="form-group">
            <label for="llm-input-topk">Top K</label>
            <input type="number" id="llm-input-topk" step="1" min="1" max="200" placeholder="40" />
          </div>
        </div>
        <div class="form-row-2col">
          <div class="form-group">
            <label for="llm-input-repeat-penalty">Repeat Penalty</label>
            <input type="number" id="llm-input-repeat-penalty" step="0.05" min="0" max="2" placeholder="1.0" />
          </div>
          <div class="form-group">
            <label for="llm-input-timeout">Request Timeout (sec)</label>
            <input type="number" id="llm-input-timeout" step="30" min="10" max="7200" placeholder="180" />
          </div>
        </div>
        <div class="form-group checkbox-group">
          <input type="checkbox" id="llm-input-isslm" />
          <label for="llm-input-isslm">SLM Mode (Optimize prompts for smaller models)</label>
        </div>
        <div class="form-group checkbox-group">
          <input type="checkbox" id="llm-input-thinking" />
          <label for="llm-input-thinking">Thinking / Reasoning Mode</label>
        </div>
        <div class="form-group">
          <label for="llm-input-reasoning-effort">Reasoning Effort</label>
          <select id="llm-input-reasoning-effort">
            <option value="">Default (Auto)</option>
            <option value="none">none</option>
            <option value="minimal">minimal</option>
            <option value="low">low</option>
            <option value="medium">medium</option>
            <option value="high">high</option>
            <option value="xhigh">xhigh</option>
            <option value="max">max</option>
          </select>
        </div>
        <div class="form-group checkbox-group">
          <input type="checkbox" id="llm-input-streaming" />
          <label for="llm-input-streaming">Use Streaming Responses</label>
        </div>
        <div class="form-group checkbox-group">
          <input type="checkbox" id="llm-input-default" />
          <label for="llm-input-default">Set as default model</label>
        </div>
        <div id="llm-test-result" class="test-result-badge"></div>
      </div>
      <div class="modal-footer">
        <button type="button" id="llm-btn-test-api" class="secondary-btn">🔌 Test API</button>
        <button id="llm-modal-cancel" class="secondary-btn">Cancel</button>
        <button id="llm-modal-save" class="primary-btn">Save Profile</button>
      </div>
    </div>
  </div>

  <!-- MCP Modal Dialog -->
  <div id="mcp-modal" class="modal-overlay hidden">
    <div class="modal-content">
      <div class="modal-header">
        <h3 id="mcp-modal-title">Configure MCP Server</h3>
        <button id="mcp-modal-close" class="close-btn">✕</button>
      </div>
      <div class="modal-body">
        <div class="form-group">
          <label for="mcp-input-name">Server Name *</label>
          <input type="text" id="mcp-input-name" placeholder="e.g. filesystem" />
        </div>
        <div class="form-group">
          <label for="mcp-input-command">Command *</label>
          <input type="text" id="mcp-input-command" placeholder="e.g. npx, uvx, node, docker" />
        </div>
        <div class="form-group">
          <label for="mcp-input-args">Arguments (space separated)</label>
          <input type="text" id="mcp-input-args" placeholder="-y @modelcontextprotocol/server-filesystem c:/projects" />
        </div>
        <div class="form-group">
          <label for="mcp-input-env">Environment Variables (JSON)</label>
          <textarea id="mcp-input-env" rows="3" placeholder='{"API_KEY": "xxx"}'></textarea>
        </div>
        <div class="form-group checkbox-group">
          <input type="checkbox" id="mcp-input-enabled" checked />
          <label for="mcp-input-enabled">Enabled</label>
        </div>
        <div id="mcp-modal-tools-result" class="mcp-tools-preview hidden"></div>
      </div>
      <div class="modal-footer">
        <button type="button" id="mcp-btn-test" class="secondary-btn" title="Spawn MCP server and list its tools">🔍 Test / Show Tools</button>
        <button id="mcp-modal-cancel" class="secondary-btn">Cancel</button>
        <button id="mcp-modal-save" class="primary-btn">Save Server</button>
      </div>
    </div>
  </div>

  <!-- Skill Modal Dialog -->
  <div id="skill-modal" class="modal-overlay hidden">
    <div class="modal-content">
      <div class="modal-header">
        <h3 id="skill-modal-title">Create New Skill</h3>
        <button id="skill-modal-close" class="close-btn">✕</button>
      </div>
      <div class="modal-body">
        <div class="form-group">
          <label for="skill-input-name">Skill Name *</label>
          <input type="text" id="skill-input-name" placeholder="e.g. dotnet-engineer-skill" />
        </div>
        <div class="form-group">
          <label for="skill-input-desc">Description</label>
          <input type="text" id="skill-input-desc" placeholder="Brief description of the skill" />
        </div>
        <div class="form-group">
          <label for="skill-input-prompt">System Prompt / Instructions</label>
          <textarea id="skill-input-prompt" rows="5" placeholder="You are an expert engineer..."></textarea>
        </div>
      </div>
      <div class="modal-footer">
        <button id="skill-modal-cancel" class="secondary-btn">Cancel</button>
        <button id="skill-modal-save" class="primary-btn">Save Skill</button>
      </div>
    </div>
  </div>

  <!-- Server Profile Modal Dialog -->
  <div id="server-modal" class="modal-overlay hidden">
    <div class="modal-content">
      <div class="modal-header">
        <h3 id="server-modal-title">Configure Server Profile</h3>
        <button id="server-modal-close" class="close-btn">✕</button>
      </div>
      <div class="modal-body">
        <div class="form-group">
          <label for="server-input-name">Profile Name *</label>
          <input type="text" id="server-input-name" placeholder="e.g. Local Server" />
        </div>
        <div class="form-group">
          <label for="server-input-url">Server URL *</label>
          <input type="text" id="server-input-url" placeholder="http://localhost:7771" />
        </div>
        <div class="form-group">
          <label for="server-input-apikey">API Key (optional)</label>
          <input type="password" id="server-input-apikey" placeholder="Enter API Key" />
        </div>
        <div class="form-group checkbox-group">
          <input type="checkbox" id="server-input-active" checked />
          <label for="server-input-active">Set as active server</label>
        </div>
        <div id="server-modal-test-result" class="test-result-badge"></div>
      </div>
      <div class="modal-footer">
        <button type="button" id="server-btn-test" class="secondary-btn">🔌 Test Connection</button>
        <button id="server-modal-cancel" class="secondary-btn">Cancel</button>
        <button id="server-modal-save" class="primary-btn">Save Profile</button>
      </div>
    </div>
  </div>

  <!-- Session History Modal Dialog -->
  <div id="session-history-modal" class="modal-overlay hidden">
    <div class="modal-content">
      <div class="modal-header">
        <h3>🕒 Session History (.tealkit/sessions)</h3>
        <button id="session-history-close" class="close-btn">✕</button>
      </div>
      <div class="modal-body">
        <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px;">
          <span style="font-size: 11px; color: var(--vscode-descriptionForeground);">Auto-saved sessions can be resumed at any time.</span>
          <div style="display: flex; gap: 6px;">
            <button type="button" id="modal-new-session-btn" class="primary-btn-sm">+ New Session</button>
            <button type="button" id="modal-refresh-sessions-btn" class="icon-btn-sm" title="Refresh">🔄</button>
          </div>
        </div>
        <div id="session-history-list" class="cards-list" style="max-height: 340px; overflow-y: auto;">
          <div class="loading-state">Loading sessions...</div>
        </div>
      </div>
      <div class="modal-footer">
        <button id="session-history-close-btn" class="secondary-btn">Close</button>
      </div>
    </div>
  </div>

  <script src="${scriptUri}"></script>
</body>
</html>`;
  }
}
