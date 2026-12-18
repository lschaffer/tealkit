import * as http from 'http';
import * as net from 'net';
import * as crypto from 'crypto';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { EventEmitter } from 'events';
import * as vscode from 'vscode';
import { TealKitDiffManager } from './diffManager';
import { computeWsAcceptKey, encodeWsFrame, decodeWsFrames } from './wsCodec';

interface PendingDiff {
  diffId: string;
  tabName: string;
  oldFilePath: string;
  newFilePath: string;
  proposedContent: string;
  resolve: (result: { accepted: boolean; content: string }) => void;
}

interface SelectionSnapshot {
  text: string;
  filePath: string;
  fileUrl: string;
  selection: {
    start: { line: number; character: number };
    end: { line: number; character: number };
    isEmpty: boolean;
  };
}

const IDE_TOOLS_MANIFEST = [
  {
    name: 'openFile',
    description: 'Open a file in the editor and optionally select text or jump to a line.',
    inputSchema: {
      type: 'object',
      properties: {
        filePath: { type: 'string' },
        preview: { type: 'boolean' },
        startText: { type: 'string' },
        endText: { type: 'string' },
        selectToEndOfLine: { type: 'boolean' },
        makeFrontmost: { type: 'boolean' },
        line: { type: 'number' },
      },
      required: ['filePath'],
    },
  },
  {
    name: 'openDiff',
    description: 'Open a native side-by-side diff view for a proposed file edit and wait for user approval.',
    inputSchema: {
      type: 'object',
      properties: {
        old_file_path: { type: 'string' },
        new_file_path: { type: 'string' },
        new_file_contents: { type: 'string' },
        tab_name: { type: 'string' },
      },
      required: ['old_file_path', 'new_file_contents'],
    },
  },
  {
    name: 'close_tab',
    description: 'Close a diff or editor tab by name.',
    inputSchema: {
      type: 'object',
      properties: { tab_name: { type: 'string' } },
      required: ['tab_name'],
    },
  },
  {
    name: 'closeAllDiffTabs',
    description: 'Close all open diff tabs.',
    inputSchema: { type: 'object', properties: {} },
  },
  {
    name: 'getCurrentSelection',
    description: 'Get the current text selection in the active editor.',
    inputSchema: { type: 'object', properties: {} },
  },
  {
    name: 'getLatestSelection',
    description: 'Get the most recent text selection in the IDE.',
    inputSchema: { type: 'object', properties: {} },
  },
  {
    name: 'getOpenEditors',
    description: 'List currently open editor tabs in the IDE.',
    inputSchema: { type: 'object', properties: {} },
  },
  {
    name: 'getWorkspaceFolders',
    description: 'List workspace folders currently open in the IDE.',
    inputSchema: { type: 'object', properties: {} },
  },
  {
    name: 'getDiagnostics',
    description: 'Get language diagnostics (errors/warnings) from the IDE.',
    inputSchema: {
      type: 'object',
      properties: { uri: { type: 'string' } },
    },
  },
  {
    name: 'checkDocumentDirty',
    description: 'Check whether a document has unsaved changes.',
    inputSchema: {
      type: 'object',
      properties: { filePath: { type: 'string' } },
      required: ['filePath'],
    },
  },
  {
    name: 'saveDocument',
    description: 'Save an open document to disk.',
    inputSchema: {
      type: 'object',
      properties: { filePath: { type: 'string' } },
      required: ['filePath'],
    },
  },
];

/**
 * Phase 2 Native IDE Bridge for Claude Code CLI:
 * Runs a strictly localhost-only (127.0.0.1) RFC 6455 WebSocket + MCP server,
 * publishes `~/.claude/ide/<port>.lock`, validates `x-claude-code-ide-authorization`,
 * and bridges `openDiff`, `openFile`, `getCurrentSelection`, `getOpenEditors`,
 * `getDiagnostics`, and live `selection_changed` notifications.
 */
export class ClaudeIdeBridge extends EventEmitter {
  private server: http.Server | null = null;
  private sockets = new Set<net.Socket>();
  private port: number | null = null;
  private authToken: string = '';
  private lockFilePath: string | null = null;
  private workspaceFolders: string[] = [];
  private pendingDiffs = new Map<string, PendingDiff>();
  private latestSelection: SelectionSnapshot | null = null;
  private selectionDisposables: vscode.Disposable[] = [];
  private selectionDebounceTimer: NodeJS.Timeout | null = null;

  constructor(private readonly logFn: (line: string) => void = () => {}) {
    super();
  }

  public get activePort(): number | null {
    return this.port;
  }

  public get isRunning(): boolean {
    return this.server !== null && this.port !== null;
  }

  public async start(workspaceDirs: string[]): Promise<number | null> {
    const normalizedDirs = workspaceDirs.filter((d) => !!d && fs.existsSync(d));
    if (normalizedDirs.length > 0) {
      this.workspaceFolders = normalizedDirs;
    }

    if (this.server && this.port) {
      this.writeLockFile();
      return this.port;
    }

    this.cleanStaleLockFiles();
    this.authToken = crypto.randomUUID();

    return new Promise((resolve) => {
      const srv = http.createServer((_req, res) => {
        res.writeHead(426, { 'Content-Type': 'text/plain' });
        res.end('Upgrade Required');
      });

      srv.on('upgrade', (req, socket: net.Socket, head) => {
        this.handleUpgrade(req, socket, head);
      });

      srv.on('error', (err) => {
        this.logFn(`[ClaudeIdeBridge ERROR] ${err.message}`);
        resolve(null);
      });

      srv.listen(0, '127.0.0.1', () => {
        const addr = srv.address();
        if (!addr || typeof addr === 'string') {
          srv.close();
          resolve(null);
          return;
        }
        this.server = srv;
        this.port = addr.port;
        this.writeLockFile();
        this.registerEditorListeners();
        this.logFn(`[ClaudeIdeBridge] Listening on ws://127.0.0.1:${this.port} (lockfile: ${this.lockFilePath})`);
        resolve(this.port);
      });
    });
  }

  public resolveDiffDecision(diffId: string, accepted: boolean, editedContent?: string): void {
    const pending = this.pendingDiffs.get(diffId);
    if (!pending) return;
    this.pendingDiffs.delete(diffId);
    pending.resolve({
      accepted,
      content: editedContent !== undefined ? editedContent : pending.proposedContent,
    });
  }

  public stop(): void {
    if (this.selectionDebounceTimer) {
      clearTimeout(this.selectionDebounceTimer);
      this.selectionDebounceTimer = null;
    }
    for (const d of this.selectionDisposables) {
      try {
        d.dispose();
      } catch (_) {}
    }
    this.selectionDisposables = [];

    for (const [id, pending] of this.pendingDiffs.entries()) {
      this.pendingDiffs.delete(id);
      pending.resolve({ accepted: false, content: '' });
    }

    for (const sock of this.sockets) {
      try {
        sock.write(encodeWsFrame(Buffer.alloc(0), 0x8));
        sock.destroy();
      } catch (_) {}
    }
    this.sockets.clear();

    if (this.server) {
      try {
        this.server.close();
      } catch (_) {}
      this.server = null;
    }
    this.port = null;
    this.removeLockFile();
  }

  public dispose(): void {
    this.stop();
  }

  private isTokenValid(provided: string | string[] | undefined): boolean {
    if (!provided || !this.authToken) return false;
    const val = Array.isArray(provided) ? provided[0] : provided;
    const a = Buffer.from(val.trim(), 'utf8');
    const b = Buffer.from(this.authToken, 'utf8');
    if (a.length !== b.length) return false;
    return crypto.timingSafeEqual(a, b);
  }

  private handleUpgrade(req: http.IncomingMessage, socket: net.Socket, head: Buffer): void {
    const authHeader = req.headers['x-claude-code-ide-authorization'];
    const wsKey = req.headers['sec-websocket-key'];

    if (!this.isTokenValid(authHeader)) {
      socket.write('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n');
      socket.destroy();
      return;
    }

    if (typeof wsKey !== 'string' || !wsKey.trim()) {
      socket.write('HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n');
      socket.destroy();
      return;
    }

    const acceptKey = computeWsAcceptKey(wsKey);
    const protocolHeader = req.headers['sec-websocket-protocol'];
    const selectedProtocol =
      typeof protocolHeader === 'string' && protocolHeader.trim()
        ? protocolHeader.split(',')[0].trim()
        : '';

    const responseLines = [
      'HTTP/1.1 101 Switching Protocols',
      'Upgrade: websocket',
      'Connection: Upgrade',
      `Sec-WebSocket-Accept: ${acceptKey}`,
    ];
    if (selectedProtocol) {
      responseLines.push(`Sec-WebSocket-Protocol: ${selectedProtocol}`);
    }
    socket.write(responseLines.join('\r\n') + '\r\n\r\n');

    this.sockets.add(socket);
    this.logFn('[ClaudeIdeBridge] Claude CLI connected to IDE WebSocket bridge.');

    let rxBuffer: Buffer = head && head.length > 0 ? Buffer.from(head) : Buffer.alloc(0);
    let fragmentedChunks: Buffer[] = [];
    let fragmentedOpcode = 0;

    const processBuffer = () => {
      const { frames, remainder } = decodeWsFrames(rxBuffer);
      rxBuffer = Buffer.from(remainder);

      for (const frame of frames) {
        if (frame.opcode === 0x8) {
          // Close
          try {
            socket.write(encodeWsFrame(Buffer.alloc(0), 0x8));
            socket.end();
          } catch (_) {}
          return;
        }
        if (frame.opcode === 0x9) {
          // Ping -> Pong
          try {
            socket.write(encodeWsFrame(frame.payload, 0xa));
          } catch (_) {}
          continue;
        }
        if (frame.opcode === 0xa) {
          // Pong
          continue;
        }

        if (frame.opcode === 0x0) {
          fragmentedChunks.push(frame.payload);
          if (frame.fin) {
            const full = Buffer.concat(fragmentedChunks);
            fragmentedChunks = [];
            if (fragmentedOpcode === 0x1) {
              void this.handleJsonRpcText(socket, full.toString('utf8'));
            }
            fragmentedOpcode = 0;
          }
        } else if (frame.opcode === 0x1) {
          if (frame.fin) {
            void this.handleJsonRpcText(socket, frame.payload.toString('utf8'));
          } else {
            fragmentedOpcode = 0x1;
            fragmentedChunks = [frame.payload];
          }
        }
      }
    };

    if (rxBuffer.length > 0) {
      processBuffer();
    }

    socket.on('data', (chunk: Buffer) => {
      rxBuffer = Buffer.concat([rxBuffer, chunk]);
      processBuffer();
    });

    socket.on('close', () => {
      this.sockets.delete(socket);
    });

    socket.on('error', () => {
      this.sockets.delete(socket);
    });
  }

  private sendJson(socket: net.Socket, payload: Record<string, any>): void {
    if (socket.destroyed) return;
    try {
      socket.write(encodeWsFrame(JSON.stringify(payload), 0x1));
    } catch (_) {}
  }

  private broadcastNotification(method: string, params: Record<string, any>): void {
    if (this.sockets.size === 0) return;
    const frame = encodeWsFrame(JSON.stringify({ jsonrpc: '2.0', method, params }), 0x1);
    for (const sock of this.sockets) {
      if (!sock.destroyed) {
        try {
          sock.write(frame);
        } catch (_) {}
      }
    }
  }

  private async handleJsonRpcText(socket: net.Socket, text: string): Promise<void> {
    let msg: any;
    try {
      msg = JSON.parse(text);
    } catch (_) {
      return;
    }
    if (!msg || typeof msg !== 'object') return;

    const id = msg.id;
    const method = String(msg.method || '');
    const params = msg.params || {};

    // Notifications (no id) require no response
    if (id === undefined || id === null) {
      return;
    }

    try {
      if (method === 'initialize') {
        this.sendJson(socket, {
          jsonrpc: '2.0',
          id,
          result: {
            protocolVersion: params.protocolVersion || '2024-11-05',
            capabilities: {
              tools: { listChanged: false },
            },
            serverInfo: {
              name: 'tealkit-coder-vscode',
              version: '1.0.0',
            },
          },
        });
        return;
      }

      if (method === 'ping') {
        this.sendJson(socket, { jsonrpc: '2.0', id, result: {} });
        return;
      }

      if (method === 'tools/list') {
        this.sendJson(socket, {
          jsonrpc: '2.0',
          id,
          result: { tools: IDE_TOOLS_MANIFEST },
        });
        return;
      }

      if (method === 'tools/call') {
        const toolName = String(params.name || '');
        const args = params.arguments || {};
        const content = await this.executeIdeTool(toolName, args);
        this.sendJson(socket, {
          jsonrpc: '2.0',
          id,
          result: { content },
        });
        return;
      }

      this.sendJson(socket, {
        jsonrpc: '2.0',
        id,
        error: { code: -32601, message: `Method not found: ${method}` },
      });
    } catch (e: any) {
      this.sendJson(socket, {
        jsonrpc: '2.0',
        id,
        error: { code: -32000, message: e?.message || String(e) },
      });
    }
  }

  private async executeIdeTool(
    name: string,
    args: Record<string, any>
  ): Promise<Array<{ type: 'text'; text: string }>> {
    switch (name) {
      case 'openFile': {
        const filePath = String(args.filePath || '');
        if (!filePath) return [{ type: 'text', text: JSON.stringify({ success: false, error: 'Missing filePath' }) }];
        const uri = vscode.Uri.file(filePath);
        const doc = await vscode.workspace.openTextDocument(uri);
        const editor = await vscode.window.showTextDocument(doc, {
          preview: args.preview === true,
          preserveFocus: args.makeFrontmost === false,
        });
        if (typeof args.line === 'number' && args.line > 0) {
          const lineIdx = Math.min(Math.max(0, args.line - 1), Math.max(0, doc.lineCount - 1));
          const pos = new vscode.Position(lineIdx, 0);
          editor.selection = new vscode.Selection(pos, pos);
          editor.revealRange(new vscode.Range(pos, pos), vscode.TextEditorRevealType.InCenter);
        } else if (typeof args.startText === 'string' && args.startText.length > 0) {
          const full = doc.getText();
          const startIdx = full.indexOf(args.startText);
          if (startIdx >= 0) {
            const startPos = doc.positionAt(startIdx);
            let endPos = doc.positionAt(startIdx + args.startText.length);
            if (typeof args.endText === 'string' && args.endText.length > 0) {
              const endIdx = full.indexOf(args.endText, startIdx);
              if (endIdx >= 0) {
                endPos = doc.positionAt(endIdx + args.endText.length);
              }
            }
            editor.selection = new vscode.Selection(startPos, endPos);
            editor.revealRange(new vscode.Range(startPos, endPos), vscode.TextEditorRevealType.InCenter);
          }
        }
        return [{ type: 'text', text: JSON.stringify({ success: true, filePath }) }];
      }

      case 'openDiff': {
        const oldPath = String(args.old_file_path || '');
        const newPath = String(args.new_file_path || oldPath);
        const newContents = String(args.new_file_contents ?? '');
        const tabName = String(args.tab_name || path.basename(oldPath || newPath || 'diff'));
        const diffId = `diff_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;

        let originalContent = '';
        if (oldPath && fs.existsSync(oldPath)) {
          try {
            originalContent = fs.readFileSync(oldPath, 'utf8');
          } catch (_) {}
        }

        await TealKitDiffManager.getInstance().showDiff(oldPath || newPath, originalContent, newContents);

        const decisionPromise = new Promise<{ accepted: boolean; content: string }>((resolve) => {
          this.pendingDiffs.set(diffId, {
            diffId,
            tabName,
            oldFilePath: oldPath,
            newFilePath: newPath,
            proposedContent: newContents,
            resolve,
          });
        });

        this.emit('ide_diff_request', {
          event: 'ide_diff_request',
          engine: 'claude',
          diffId,
          tabName,
          filePath: oldPath || newPath,
        });

        // Also offer a convenient VS Code notification banner for quick Accept / Reject
        void vscode.window
          .showInformationMessage(`Claude Code proposed changes to ${tabName}`, 'Accept & Save', 'Reject')
          .then((choice) => {
            if (!this.pendingDiffs.has(diffId)) return;
            if (choice === 'Accept & Save') {
              this.resolveDiffDecision(diffId, true, newContents);
              this.emit('ide_diff_resolved', { event: 'ide_diff_resolved', engine: 'claude', diffId });
            } else if (choice === 'Reject') {
              this.resolveDiffDecision(diffId, false);
              this.emit('ide_diff_resolved', { event: 'ide_diff_resolved', engine: 'claude', diffId });
            }
          });

        const decision = await decisionPromise;
        if (decision.accepted) {
          const targetPath = newPath || oldPath;
          if (targetPath) {
            const dir = path.dirname(targetPath);
            if (dir && !fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
            fs.writeFileSync(targetPath, decision.content, 'utf8');
          }
          return [
            { type: 'text', text: 'FILE_SAVED' },
            { type: 'text', text: decision.content },
          ];
        }
        return [
          { type: 'text', text: 'DIFF_REJECTED' },
          { type: 'text', text: tabName },
        ];
      }

      case 'close_tab': {
        const tabName = String(args.tab_name || '');
        for (const [id, p] of this.pendingDiffs.entries()) {
          if (!tabName || p.tabName === tabName) {
            this.resolveDiffDecision(id, false);
            this.emit('ide_diff_resolved', { event: 'ide_diff_resolved', engine: 'claude', diffId: id });
          }
        }
        return [{ type: 'text', text: 'TAB_CLOSED' }];
      }

      case 'closeAllDiffTabs': {
        for (const id of Array.from(this.pendingDiffs.keys())) {
          this.resolveDiffDecision(id, false);
          this.emit('ide_diff_resolved', { event: 'ide_diff_resolved', engine: 'claude', diffId: id });
        }
        return [{ type: 'text', text: 'CLOSED_ALL_DIFF_TABS' }];
      }

      case 'getCurrentSelection': {
        const snap = this.captureActiveSelection();
        if (!snap) {
          return [{ type: 'text', text: JSON.stringify({ success: false, message: 'No active editor' }) }];
        }
        return [{ type: 'text', text: JSON.stringify({ success: true, ...snap }) }];
      }

      case 'getLatestSelection': {
        const snap = this.captureActiveSelection() || this.latestSelection;
        if (!snap) {
          return [{ type: 'text', text: JSON.stringify({ success: false, message: 'No selection available' }) }];
        }
        return [{ type: 'text', text: JSON.stringify({ success: true, ...snap }) }];
      }

      case 'getOpenEditors': {
        const tabs: any[] = [];
        for (const group of vscode.window.tabGroups.all) {
          for (const tab of group.tabs) {
            const input: any = tab.input;
            const uri: vscode.Uri | undefined = input?.uri;
            if (uri && uri.scheme === 'file') {
              tabs.push({
                uri: uri.toString(),
                filePath: uri.fsPath,
                label: tab.label,
                isActive: tab.isActive,
                isDirty: tab.isDirty,
              });
            }
          }
        }
        return [{ type: 'text', text: JSON.stringify({ tabs }) }];
      }

      case 'getWorkspaceFolders': {
        const folders = (vscode.workspace.workspaceFolders || []).map((f) => ({
          name: f.name,
          uri: f.uri.toString(),
          path: f.uri.fsPath,
        }));
        return [{ type: 'text', text: JSON.stringify({ success: true, folders }) }];
      }

      case 'getDiagnostics': {
        const filterUri = args.uri ? String(args.uri) : '';
        const items: any[] = [];
        const all = vscode.languages.getDiagnostics();
        for (const [uri, diags] of all) {
          if (filterUri && uri.toString() !== filterUri && uri.fsPath !== filterUri) continue;
          if (diags.length === 0) continue;
          items.push({
            uri: uri.toString(),
            filePath: uri.fsPath,
            diagnostics: diags.map((d) => ({
              message: d.message,
              severity: vscode.DiagnosticSeverity[d.severity],
              source: d.source || '',
              range: {
                start: { line: d.range.start.line, character: d.range.start.character },
                end: { line: d.range.end.line, character: d.range.end.character },
              },
            })),
          });
        }
        return [{ type: 'text', text: JSON.stringify(items) }];
      }

      case 'checkDocumentDirty': {
        const fp = String(args.filePath || '');
        const doc = vscode.workspace.textDocuments.find((d) => d.uri.fsPath.toLowerCase() === fp.toLowerCase());
        return [{ type: 'text', text: JSON.stringify({ isDirty: !!doc?.isDirty, filePath: fp }) }];
      }

      case 'saveDocument': {
        const fp = String(args.filePath || '');
        const doc = vscode.workspace.textDocuments.find((d) => d.uri.fsPath.toLowerCase() === fp.toLowerCase());
        const saved = doc ? await doc.save() : false;
        return [{ type: 'text', text: JSON.stringify({ success: saved, filePath: fp }) }];
      }

      default:
        return [{ type: 'text', text: JSON.stringify({ error: `Unknown IDE tool: ${name}` }) }];
    }
  }

  private captureActiveSelection(): SelectionSnapshot | null {
    const editor = vscode.window.activeTextEditor;
    if (!editor || editor.document.uri.scheme !== 'file') return null;
    const sel = editor.selection;
    const snap: SelectionSnapshot = {
      text: editor.document.getText(sel),
      filePath: editor.document.uri.fsPath,
      fileUrl: editor.document.uri.toString(),
      selection: {
        start: { line: sel.start.line, character: sel.start.character },
        end: { line: sel.end.line, character: sel.end.character },
        isEmpty: sel.isEmpty,
      },
    };
    this.latestSelection = snap;
    return snap;
  }

  private registerEditorListeners(): void {
    const scheduleBroadcast = () => {
      if (this.selectionDebounceTimer) clearTimeout(this.selectionDebounceTimer);
      this.selectionDebounceTimer = setTimeout(() => {
        const snap = this.captureActiveSelection();
        if (snap) {
          this.broadcastNotification('selection_changed', snap);
        }
      }, 250);
    };

    this.selectionDisposables.push(
      vscode.window.onDidChangeTextEditorSelection(() => scheduleBroadcast()),
      vscode.window.onDidChangeActiveTextEditor(() => scheduleBroadcast())
    );
  }

  private writeLockFile(): void {
    if (!this.port) return;
    try {
      const ideDir = path.join(os.homedir(), '.claude', 'ide');
      if (!fs.existsSync(ideDir)) fs.mkdirSync(ideDir, { recursive: true });
      const lockPath = path.join(ideDir, `${this.port}.lock`);
      const payload = {
        pid: process.pid,
        workspaceFolders: this.workspaceFolders,
        ideName: 'Visual Studio Code',
        transport: 'ws',
        runningInWindows: process.platform === 'win32',
        authToken: this.authToken,
      };
      fs.writeFileSync(lockPath, JSON.stringify(payload, null, 2), 'utf8');
      this.lockFilePath = lockPath;
    } catch (e: any) {
      this.logFn(`[ClaudeIdeBridge] Could not write lockfile: ${e.message}`);
    }
  }

  private removeLockFile(): void {
    if (this.lockFilePath) {
      try {
        if (fs.existsSync(this.lockFilePath)) fs.unlinkSync(this.lockFilePath);
      } catch (_) {}
      this.lockFilePath = null;
    }
  }

  private cleanStaleLockFiles(): void {
    try {
      const ideDir = path.join(os.homedir(), '.claude', 'ide');
      if (!fs.existsSync(ideDir)) return;
      for (const file of fs.readdirSync(ideDir)) {
        if (!file.endsWith('.lock')) continue;
        const full = path.join(ideDir, file);
        try {
          const parsed = JSON.parse(fs.readFileSync(full, 'utf8'));
          const pid = Number(parsed?.pid);
          if (pid && pid !== process.pid) {
            try {
              process.kill(pid, 0);
            } catch (err: any) {
              if (err?.code === 'ESRCH') {
                fs.unlinkSync(full);
              }
            }
          }
        } catch (_) {}
      }
    } catch (_) {}
  }
}
