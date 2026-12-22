import * as vscode from 'vscode';
import { EventEmitter } from 'events';
import { TealKitAgentProcess, RpcEvent } from './agentProcess';
import { ClaudeCodeBackend, ClaudeBackendConfig } from './claudeCodeBackend';
import { ClaudeIdeBridge } from './claudeIdeBridge';
import { TealKitYamlConfigManager } from './yamlConfigManager';

export type AgentEngineId = 'tealkit' | 'claude';

/**
 * Unified drop-in manager wrapping both [TealKitAgentProcess] (bundled tealkit.exe)
 * and [ClaudeCodeBackend] (user-installed Claude Code CLI), allowing instant
 * engine switching while keeping each engine's session state independent.
 */
export class AgentBackendManager extends EventEmitter {
  private readonly tealkit: TealKitAgentProcess;
  private readonly claude: ClaudeCodeBackend;
  private readonly ideBridge: ClaudeIdeBridge;
  private readonly folderWatcherDisposable: vscode.Disposable;
  private _activeEngine: AgentEngineId = 'tealkit';
  private _workspaceDir: string = process.cwd();
  private _mode: string = 'code';

  constructor(
    private readonly outputChannel: vscode.OutputChannel,
    extensionPath: string
  ) {
    super();
    this.tealkit = new TealKitAgentProcess(outputChannel, extensionPath);
    const cfg = vscode.workspace.getConfiguration('tealkit');
    const savedEngine = (cfg.get<string>('defaultEngine') || 'tealkit').trim().toLowerCase();
    this._activeEngine = savedEngine === 'claude' ? 'claude' : 'tealkit';

    this.claude = new ClaudeCodeBackend(
      {
        cliPath: cfg.get<string>('claudeCliPath') || '',
        permissionMode: cfg.get<string>('claudePermissionMode') || 'default',
        effort: cfg.get<string>('claudeEffort') || '',
        additionalDirs: cfg.get<string[]>('claudeAdditionalDirs') || [],
        shareTealKitMcp: !!cfg.get<boolean>('claudeShareMcpServers', false),
        autoContinueBackgroundTasks: cfg.get<boolean>('claudeAutoContinueBackgroundTasks', true) !== false,
      },
      (line) => outputChannel.appendLine(line)
    );
    this.claude.setMcpServersProvider(() => TealKitYamlConfigManager.loadMcpConfig().servers);

    this.tealkit.on('rpc_event', (ev: RpcEvent) => {
      if (this._activeEngine !== 'tealkit') return;
      const enriched = { engine: 'tealkit', ...ev };
      this.emit('rpc_event', enriched);
      if (enriched.event) this.emit(enriched.event, enriched);
    });

    this.claude.on('rpc_event', (ev: RpcEvent) => {
      if (this._activeEngine !== 'claude') return;
      const enriched = { engine: 'claude', ...ev };
      this.emit('rpc_event', enriched);
      if (enriched.event) this.emit(enriched.event, enriched);
    });

    this.ideBridge = new ClaudeIdeBridge((line) => outputChannel.appendLine(line));
    this.ideBridge.on('ide_diff_request', (ev: RpcEvent) => {
      if (this._activeEngine !== 'claude') return;
      this.emit('rpc_event', ev);
    });
    this.ideBridge.on('ide_diff_resolved', (ev: RpcEvent) => {
      if (this._activeEngine !== 'claude') return;
      this.emit('rpc_event', ev);
    });

    this.folderWatcherDisposable = vscode.workspace.onDidChangeWorkspaceFolders(() => {
      this.syncTealKitExtraWorkspaceDirs();
    });
  }

  private syncTealKitExtraWorkspaceDirs(): void {
    if (!this.tealkit.active) return;
    const folders = (vscode.workspace.workspaceFolders || []).map((f) => f.uri.fsPath);
    const extra = folders.filter((f) => f.toLowerCase() !== (this._workspaceDir || '').toLowerCase());
    this.tealkit.setExtraWorkspaceDirs(extra);
  }

  public resolveIdeDiffDecision(diffId: string, accepted: boolean): void {
    this.ideBridge.resolveDiffDecision(diffId, accepted);
  }

  private startClaudeWithIdeBridge(workspaceDir: string, mode: string): void {
    const folders = (vscode.workspace.workspaceFolders || []).map((f) => f.uri.fsPath);
    if (folders.length === 0 && workspaceDir) folders.push(workspaceDir);
    this.claude.setExtraWorkspaceDirs(folders.filter((f) => f.toLowerCase() !== workspaceDir.toLowerCase()));
    void this.ideBridge.start(folders).then((port) => {
      this.claude.setIdeBridgePort(port);
      if (this._activeEngine === 'claude') {
        this.claude.start(workspaceDir, mode);
      }
    });
  }

  public get activeEngine(): AgentEngineId {
    return this._activeEngine;
  }

  public get active(): boolean {
    return this._activeEngine === 'claude' ? this.claude.active : this.tealkit.active;
  }

  public findCliPath(): string | null {
    return this.tealkit.findCliPath();
  }

  public getClaudeInfo(): {
    available: boolean;
    path: string | null;
    version: string | null;
    loggedIn: boolean | null;
    rateLimit: any;
    npmAvailable: boolean;
    npmPath: string | null;
  } {
    return this.claude.getDetectedInfo();
  }

  public getClaudeConfig(): ClaudeBackendConfig {
    return this.claude.getConfig();
  }

  public async getEngineStatePayload(): Promise<Record<string, any>> {
    const version = await this.claude.probeVersion();
    const info = this.claude.getDetectedInfo();
    return {
      engine: this._activeEngine,
      claudeAvailable: info.available,
      claudePath: info.path || '',
      claudeVersion: version || info.version || '',
      claudeNpmAvailable: info.npmAvailable,
      claudeNpmPath: info.npmPath || '',
      ...(typeof info.loggedIn === 'boolean' ? { claudeLoggedIn: info.loggedIn } : {}),
      ...(info.rateLimit ? { claudeRateLimit: info.rateLimit } : {}),
      claudeConfig: this.claude.getConfig(),
    };
  }

  public start(workspaceDir: string, initialMode: string = 'code'): void {
    this._workspaceDir = workspaceDir;
    this._mode = initialMode;
    if (this._activeEngine === 'claude') {
      this.startClaudeWithIdeBridge(workspaceDir, initialMode);
    } else {
      this.tealkit.start(workspaceDir, initialMode);
      this.syncTealKitExtraWorkspaceDirs();
    }
  }

  public switchEngine(target: AgentEngineId): void {
    const next: AgentEngineId = target === 'claude' ? 'claude' : 'tealkit';
    if (next === this._activeEngine && this.active) {
      this.getStatus();
      return;
    }

    this.outputChannel.appendLine(`[TealKit] Switching active engine: ${this._activeEngine} -> ${next}`);

    // Cancel any active turn on the outgoing engine without erasing its saved session
    if (this._activeEngine === 'tealkit' && this.tealkit.active) {
      this.tealkit.cancel();
    } else if (this._activeEngine === 'claude' && this.claude.active) {
      this.claude.dispose();
    }

    this._activeEngine = next;

    const info = this.claude.getDetectedInfo();
    const changeEvt: RpcEvent = {
      event: 'engine_changed',
      engine: this._activeEngine,
      claudeAvailable: info.available,
      claudePath: info.path || '',
      claudeVersion: info.version || '',
      ...(typeof info.loggedIn === 'boolean' ? { claudeLoggedIn: info.loggedIn } : {}),
      claudeConfig: this.claude.getConfig(),
    };
    this.emit('rpc_event', changeEvt);
    this.emit('engine_changed', changeEvt);

    if (next === 'claude') {
      this.startClaudeWithIdeBridge(this._workspaceDir, this._mode);
    } else {
      this.ideBridge.stop();
      this.claude.setIdeBridgePort(null);
      if (!this.tealkit.active) {
        this.tealkit.start(this._workspaceDir, this._mode);
        this.syncTealKitExtraWorkspaceDirs();
      } else {
        this.syncTealKitExtraWorkspaceDirs();
        this.tealkit.getStatus();
        this.tealkit.listModels();
      }
    }
  }

  public updateClaudeConfig(partial: Partial<ClaudeBackendConfig>): void {
    this.claude.updateConfig(partial, this._activeEngine === 'claude');
    const info = this.claude.getDetectedInfo();
    const evt: RpcEvent = {
      event: 'engine_changed',
      engine: this._activeEngine,
      claudeAvailable: info.available,
      claudePath: info.path || '',
      claudeVersion: info.version || '',
      claudeConfig: this.claude.getConfig(),
    };
    this.emit('rpc_event', evt);
    this.emit('engine_changed', evt);
  }

  public setEffort(effort: string): void {
    if (this._activeEngine === 'claude') {
      this.claude.setEffort(effort);
    }
  }

  public resetSpawnFailure(): void {
    this.tealkit.resetSpawnFailure();
  }

  public sendCommand(action: string, payload: Record<string, any> = {}): void {
    if (this._activeEngine === 'tealkit') {
      this.tealkit.sendCommand(action, payload);
    }
  }

  public sendPrompt(
    text: string,
    imagesOrOptions: any[] | { images?: any[]; attachments?: any[]; contextFiles?: string[] } = []
  ): void {
    if (this._activeEngine === 'claude') {
      const opts = Array.isArray(imagesOrOptions) ? { images: imagesOrOptions } : imagesOrOptions;
      this.claude.sendPrompt(text, opts);
    } else {
      this.tealkit.sendPrompt(text, imagesOrOptions);
    }
  }

  public steerPrompt(
    text: string,
    imagesOrOptions: any[] | { images?: any[]; attachments?: any[]; contextFiles?: string[] } = []
  ): void {
    if (this._activeEngine === 'claude') {
      const opts = Array.isArray(imagesOrOptions) ? { images: imagesOrOptions } : imagesOrOptions;
      this.claude.steerPrompt(text, opts);
    } else {
      this.tealkit.steerPrompt(text, imagesOrOptions);
    }
  }

  public cancel(): void {
    if (this._activeEngine === 'claude') {
      this.claude.cancel();
    } else {
      this.tealkit.cancel();
    }
  }

  public clearSession(): void {
    if (this._activeEngine === 'claude') {
      this.claude.clearSession();
    } else {
      this.tealkit.clearSession();
    }
  }

  public getSessionHistory(): void {
    if (this._activeEngine === 'tealkit') this.tealkit.getSessionHistory();
  }

  public listSessions(): void {
    if (this._activeEngine === 'claude') this.claude.listSessions();
    else this.tealkit.listSessions();
  }

  public loadSession(filePath: string): void {
    if (this._activeEngine === 'claude') this.claude.loadSession(filePath);
    else this.tealkit.loadSession(filePath);
  }

  public deleteSession(filePath: string): void {
    if (this._activeEngine === 'claude') this.claude.deleteSession(filePath);
    else this.tealkit.deleteSession(filePath);
  }

  public setMode(mode: string): void {
    this._mode = mode;
    if (this._activeEngine === 'claude') {
      this.claude.setMode(mode);
    } else {
      this.tealkit.setMode(mode);
    }
  }

  public setModel(model: string): void {
    if (this._activeEngine === 'claude') {
      this.claude.setModel(model);
    } else {
      this.tealkit.setModel(model);
    }
  }

  public respondPermission(
    id: string,
    approved: boolean,
    always: boolean = false,
    tool?: string,
    risk?: string,
    updatedInput?: any
  ): void {
    if (this._activeEngine === 'claude') {
      this.claude.respondPermission(id, approved, always, updatedInput);
    } else {
      this.tealkit.respondPermission(id, approved, always, tool, risk, updatedInput);
    }
  }

  public rewindTurn(turnId: string): void {
    if (this._activeEngine === 'tealkit') {
      this.tealkit.rewindTurn(turnId);
    }
  }

  public listCheckpoints(): void {
    if (this._activeEngine === 'tealkit') {
      this.tealkit.listCheckpoints();
    }
  }

  public getStatus(): void {
    if (this._activeEngine === 'claude') {
      this.claude.getStatus();
    } else {
      this.tealkit.getStatus();
    }
  }

  public listModels(): void {
    if (this._activeEngine === 'claude') {
      this.claude.listModels();
    } else {
      this.tealkit.listModels();
    }
  }

  public listSkills(): void {
    if (this._activeEngine === 'tealkit') this.tealkit.listSkills();
  }

  public attachSkill(name: string): void {
    if (this._activeEngine === 'tealkit') this.tealkit.attachSkill(name);
  }

  public detachSkill(name: string): void {
    if (this._activeEngine === 'tealkit') this.tealkit.detachSkill(name);
  }

  public archiveMemory(): void {
    if (this._activeEngine === 'tealkit') this.tealkit.archiveMemory();
  }

  public listWorkflows(): void {
    if (this._activeEngine === 'tealkit') this.tealkit.listWorkflows();
  }

  public runWorkflow(workflowId: string): void {
    if (this._activeEngine === 'tealkit') this.tealkit.runWorkflow(workflowId);
  }

  public listMcpTools(): void {
    if (this._activeEngine === 'tealkit') this.tealkit.listMcpTools();
  }

  public dispose(): void {
    this.folderWatcherDisposable.dispose();
    this.ideBridge.dispose();
    this.tealkit.dispose();
    this.claude.dispose();
  }
}
