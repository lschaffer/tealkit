import * as vscode from 'vscode';
import * as path from 'path';
import * as fs from 'fs';
import { AgentBackendManager } from './agentBackend';
import { TealKitChatViewProvider } from './chatViewProvider';
import { TealKitDiffManager } from './diffManager';
import { TealKitConfigWatcher } from './configWatcher';
import { TealKitYamlConfigManager } from './yamlConfigManager';

let agentProcess: AgentBackendManager | null = null;
let statusBarItem: vscode.StatusBarItem;
let configWatcher: TealKitConfigWatcher | null = null;

export function activate(context: vscode.ExtensionContext): void {
  const outputChannel = vscode.window.createOutputChannel('TealKit Coder');
  context.subscriptions.push(outputChannel);

  // Register Diff Provider
  const diffManager = TealKitDiffManager.getInstance();
  context.subscriptions.push(
    vscode.workspace.registerTextDocumentContentProvider(TealKitDiffManager.scheme, diffManager)
  );

  // Ensure starter coding skills are seeded into ~/.tealkitcoder/skills
  TealKitYamlConfigManager.ensureStarterSkills(context.extensionPath);

  // Create Agent Backend Manager (supports TealKit CLI & Claude Code CLI engines)
  agentProcess = new AgentBackendManager(outputChannel, context.extensionPath);

  // Status Bar Item
  statusBarItem = vscode.window.createStatusBarItem(vscode.StatusBarAlignment.Right, 100);
  statusBarItem.command = 'tealkit.setMode';
  statusBarItem.text = '$(hubot) TealKit: Ready';
  statusBarItem.tooltip = 'Click to switch TealKit agent mode';
  statusBarItem.show();
  context.subscriptions.push(statusBarItem);

  // Auto-start agent if workspace is open
  const workspaceFolders = vscode.workspace.workspaceFolders;
  const workspaceRoot = workspaceFolders && workspaceFolders.length > 0
    ? workspaceFolders[0].uri.fsPath
    : process.cwd();

  const defaultMode = vscode.workspace.getConfiguration('tealkit').get<string>('defaultMode') || 'code';

  agentProcess.start(workspaceRoot, defaultMode);

  // Listen to status updates to update status bar
  const engineTag = (e: any) => (e?.engine === 'claude' ? 'Claude' : 'TealKit');

  agentProcess.on('ready', (e: any) => {
    statusBarItem.text = `$(hubot) ${engineTag(e)}: ${e.mode || 'code'} [${e.model || 'llm'}]`;
  });

  agentProcess.on('status', (e: any) => {
    statusBarItem.text = `$(hubot) ${engineTag(e)}: ${e.mode || 'code'} [${e.model || 'llm'}]`;
  });

  agentProcess.on('engine_changed', (e: any) => {
    statusBarItem.text = `$(hubot) ${engineTag(e)}: Ready`;
  });

  agentProcess.on('mode_changed', (e: any) => {
    statusBarItem.text = `$(hubot) ${engineTag(e)}: ${e.mode} [${e.model || 'llm'}]`;
  });

  agentProcess.on('model_changed', (e: any) => {
    statusBarItem.text = `$(hubot) ${engineTag(e)}: ${e.mode || 'code'} [${e.model}]`;
  });

  agentProcess.on('rpc_event', (e: any) => {
    if (e.event === 'error' && e.code === 'ENOENT') {
      statusBarItem.text = '$(error) TealKit: CLI Not Found';
      statusBarItem.tooltip = 'Click to configure or install TealKit CLI';
    } else if (e.event === 'background_task_started' || e.event === 'background_task_progress') {
      const count = Array.isArray(e.activeTasks) ? e.activeTasks.length : 1;
      statusBarItem.text = `$(sync~spin) Claude: ${count} bg task${count === 1 ? '' : 's'}`;
      statusBarItem.tooltip = e.description ? `Running in background: ${e.description}` : 'Claude Code background task running';
    } else if (e.event === 'background_task_done') {
      const rem = typeof e.remainingCount === 'number' ? e.remainingCount : 0;
      if (rem > 0) {
        statusBarItem.text = `$(sync~spin) Claude: ${rem} bg task${rem === 1 ? '' : 's'}`;
      } else {
        statusBarItem.text = `$(hubot) Claude: Ready`;
        statusBarItem.tooltip = 'Click to open TealKit Coder AI Assistant';
      }
    }
  });

  context.subscriptions.push(
    vscode.workspace.onDidChangeConfiguration((ev) => {
      if (ev.affectsConfiguration('tealkit.cliPath')) {
        agentProcess?.resetSpawnFailure();
        vscode.commands.executeCommand('tealkit.restart');
      } else if (
        ev.affectsConfiguration('tealkit.claudeCliPath') ||
        ev.affectsConfiguration('tealkit.claudePermissionMode') ||
        ev.affectsConfiguration('tealkit.claudeEffort') ||
        ev.affectsConfiguration('tealkit.claudeAdditionalDirs') ||
        ev.affectsConfiguration('tealkit.claudeShareMcpServers') ||
        ev.affectsConfiguration('tealkit.claudeAutoContinueBackgroundTasks')
      ) {
        const cfg = vscode.workspace.getConfiguration('tealkit');
        agentProcess?.updateClaudeConfig({
          cliPath: cfg.get<string>('claudeCliPath') || '',
          permissionMode: cfg.get<string>('claudePermissionMode') || 'default',
          effort: cfg.get<string>('claudeEffort') || '',
          additionalDirs: cfg.get<string[]>('claudeAdditionalDirs') || [],
          shareTealKitMcp: !!cfg.get<boolean>('claudeShareMcpServers', false),
          autoContinueBackgroundTasks: cfg.get<boolean>('claudeAutoContinueBackgroundTasks', true) !== false,
        });
      }
    })
  );

  // Register Webview View Provider (retainContextWhenHidden keeps active chat & streaming alive when switching sidebars)
  const chatProvider = new TealKitChatViewProvider(context.extensionUri, agentProcess);
  context.subscriptions.push(
    vscode.window.registerWebviewViewProvider(TealKitChatViewProvider.viewType, chatProvider, {
      webviewOptions: { retainContextWhenHidden: true },
    })
  );

  // Setup configuration file watcher
  configWatcher = new TealKitConfigWatcher(workspaceRoot, agentProcess, chatProvider);
  context.subscriptions.push({ dispose: () => configWatcher?.dispose() });

  // Commands
  context.subscriptions.push(
    vscode.commands.registerCommand('tealkit.startAgent', () => {
      vscode.commands.executeCommand('tealkit.chatView.focus');
    })
  );

  context.subscriptions.push(
    vscode.commands.registerCommand('tealkit.newSession', () => {
      agentProcess?.clearSession();
      chatProvider.clearView();
      vscode.window.showInformationMessage('TealKit: Started new chat session.');
    })
  );

  context.subscriptions.push(
    vscode.commands.registerCommand('tealkit.restart', () => {
      outputChannel.appendLine('[TealKit] Restarting agent process...');
      statusBarItem.text = '$(sync~spin) TealKit: Restarting...';
      agentProcess?.resetSpawnFailure();
      agentProcess?.dispose();
      setTimeout(() => {
        agentProcess?.start(workspaceRoot, defaultMode);
        setTimeout(() => {
          agentProcess?.getStatus();
          agentProcess?.listModels();
        }, 500);
        vscode.window.showInformationMessage('TealKit: Agent restarted successfully.');
      }, 300);
    })
  );

  context.subscriptions.push(
    vscode.commands.registerCommand('tealkit.setMode', async () => {
      const mode = await vscode.window.showQuickPick(
        [
          { label: '💻 code', description: 'Implementation & bugfixing with full tool execution' },
          { label: '📐 architect', description: 'Architectural planning, tasks.md drafting (read-only safe)' },
          { label: '💬 ask', description: 'Interactive questions & answers without code changes' },
          { label: '📚 rag', description: 'Knowledge base querying and semantic code search' },
        ],
        { placeHolder: 'Select TealKit Agent Mode' }
      );
      if (mode) {
        const modeKey = mode.label.split(' ')[1];
        agentProcess?.setMode(modeKey);
      }
    })
  );

  context.subscriptions.push(
    vscode.commands.registerCommand('tealkit.selectModel', async () => {
      agentProcess?.listModels();
      vscode.commands.executeCommand('tealkit.chatView.focus');
    })
  );

  context.subscriptions.push(
    vscode.commands.registerCommand('tealkit.openTasks', async () => {
      const tasksPath = path.join(workspaceRoot, 'tasks.md');
      if (!fs.existsSync(tasksPath)) {
        fs.writeFileSync(tasksPath, '# Project Tasks\n\n- [ ] Initial task\n', 'utf-8');
      }
      const doc = await vscode.workspace.openTextDocument(tasksPath);
      await vscode.window.showTextDocument(doc);
    })
  );

  context.subscriptions.push(
    vscode.commands.registerCommand('tealkit.switchEngine', async () => {
      const current = agentProcess?.activeEngine || 'tealkit';
      const claudeInfo = agentProcess?.getClaudeInfo();
      const pick = await vscode.window.showQuickPick(
        [
          {
            label: `$(hubot) TealKit CLI${current === 'tealkit' ? ' (active)' : ''}`,
            description: 'Bundled tealkit.exe — EU providers, local LLMs, MCP, Skills, Memory & RAG',
            engine: 'tealkit' as const,
          },
          {
            label: `$(sparkle) Claude Code CLI${current === 'claude' ? ' (active)' : ''}`,
            description: claudeInfo?.available
              ? `External claude CLI (${claudeInfo.version || claudeInfo.path}) — uses your Claude login`
              : 'Not found on PATH — install @anthropic-ai/claude-code & run claude login',
            engine: 'claude' as const,
          },
        ],
        { placeHolder: 'Select Agent Engine Backend' }
      );
      if (pick) {
        agentProcess?.switchEngine(pick.engine);
        vscode.commands.executeCommand('tealkit.chatView.focus');
      }
    })
  );
}

export function deactivate(): void {
  if (configWatcher) {
    configWatcher.dispose();
    configWatcher = null;
  }
  if (agentProcess) {
    agentProcess.dispose();
    agentProcess = null;
  }
}
