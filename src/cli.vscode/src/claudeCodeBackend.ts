import * as cp from 'child_process';
import * as readline from 'readline';
import * as path from 'path';
import * as fs from 'fs';
import * as os from 'os';
import { EventEmitter } from 'events';
import type { RpcEvent } from './agentProcess';

export interface ClaudeModelOption {
  name: string;
  model: string;
  resolvedModel?: string;
  displayName: string;
  provider: string;
  description?: string;
  isDefault?: boolean;
  supportsEffort?: boolean;
  supportedEffortLevels?: string[];
}

export interface ClaudeBackendConfig {
  cliPath: string;
  permissionMode: string; // 'default' | 'auto' | 'acceptEdits' | 'plan'
  effort: string; // '' | 'low' | 'medium' | 'high' | 'xhigh' | 'max'
  model: string; // '' | 'default' | 'sonnet' | 'opus' | 'haiku' | full model id
  additionalDirs: string[];
  shareTealKitMcp?: boolean;
  autoContinueBackgroundTasks?: boolean;
}

export interface ClaudeBackgroundTask {
  taskId: string;
  taskType?: string;
  description: string;
  status: 'running' | 'completed' | 'failed' | 'stopped';
  lastToolName?: string;
  summary?: string;
  outputFile?: string;
  startedAt: number;
  updatedAt: number;
}

export interface TealKitMcpServerSpec {
  name: string;
  command: string;
  args?: string[];
  env?: Record<string, string>;
  enabled?: boolean;
}

/**
 * Converts enabled TealKit `mcp.yaml` servers into Claude Code's `--mcp-config`
 * JSON structure (`{ mcpServers: { name: { command, args, env } } }`), expanding
 * `${VAR}` placeholders from [envLookup] / `process.env`.
 */
export function buildClaudeMcpConfigObject(
  servers: TealKitMcpServerSpec[],
  envLookup: Record<string, string> = {}
): { mcpServers: Record<string, { command: string; args: string[]; env?: Record<string, string> }> } {
  const mcpServers: Record<string, { command: string; args: string[]; env?: Record<string, string> }> = {};
  const expandEnv = (val: string): string =>
    val.replace(/\$\{([^}]+)\}/g, (_m, varName) => {
      const k = String(varName || '').trim();
      return envLookup[k] ?? process.env[k] ?? '';
    });

  for (const s of servers || []) {
    if (!s || s.enabled === false) continue;
    const name = String(s.name || '').trim();
    const rawCmd = String(s.command || '').trim();
    if (!name || !rawCmd) continue;

    let cmd = rawCmd;
    let args = Array.isArray(s.args) ? s.args.map((a) => expandEnv(String(a))) : [];
    // Handle `custom_launch_command` strings like "npx -y @org/pkg" when args[] is empty
    if (args.length === 0 && /\s/.test(rawCmd) && !fs.existsSync(rawCmd)) {
      const parts = rawCmd.match(/(?:[^\s"]+|"[^"]*")+/g) || [rawCmd];
      cmd = parts[0].replace(/^"|"$/g, '');
      args = parts.slice(1).map((p) => expandEnv(p.replace(/^"|"$/g, '')));
    }

    const envOut: Record<string, string> = {};
    if (s.env && typeof s.env === 'object') {
      for (const [k, v] of Object.entries(s.env)) {
        if (k) envOut[k] = expandEnv(String(v ?? ''));
      }
    }

    mcpServers[name] = {
      command: cmd,
      args,
      ...(Object.keys(envOut).length > 0 ? { env: envOut } : {}),
    };
  }
  return { mcpServers };
}

export interface ClaudeRateLimitWindow {
  utilization: number; // 0..1
  resetsAt?: number; // unix epoch seconds
}

export interface ClaudeRateLimitInfo {
  status: string;
  fiveHour?: ClaudeRateLimitWindow;
  sevenDay?: ClaudeRateLimitWindow;
  updatedAt: number;
}

export interface ClaudeParserState {
  sessionId: string | null;
  activeModel: string;
  toolsCount: number;
  isTurnActive: boolean;
  streamedTextInTurn: boolean;
  lastThinkingHeartbeat: number;
  toolNamesById: Map<string, string>;
  pendingControlRequests: Map<string, { toolName: string; input: any; permissionSuggestions?: any[] }>;
  activeBackgroundTasks: Map<string, ClaudeBackgroundTask>;
  notifiedTaskIds: Set<string>;
  models: ClaudeModelOption[];
  loggedIn: boolean | null;
  rateLimit: ClaudeRateLimitInfo | null;
}

export const FALLBACK_CLAUDE_MODELS: ClaudeModelOption[] = [
  {
    name: 'default',
    model: 'default',
    displayName: 'Default (Account Default)',
    provider: 'claude',
    isDefault: true,
    supportsEffort: true,
    supportedEffortLevels: ['low', 'medium', 'high', 'max'],
  },
  {
    name: 'opus',
    model: 'opus',
    displayName: 'Claude Opus (Latest)',
    provider: 'claude',
    supportsEffort: true,
    supportedEffortLevels: ['low', 'medium', 'high', 'xhigh', 'max'],
  },
  {
    name: 'sonnet',
    model: 'sonnet',
    displayName: 'Claude Sonnet (Latest)',
    provider: 'claude',
    supportsEffort: true,
    supportedEffortLevels: ['low', 'medium', 'high', 'max'],
  },
  {
    name: 'haiku',
    model: 'haiku',
    displayName: 'Claude Haiku (Fast)',
    provider: 'claude',
    supportsEffort: false,
    supportedEffortLevels: [],
  },
];

export function createClaudeParserState(): ClaudeParserState {
  return {
    sessionId: null,
    activeModel: 'default',
    toolsCount: 0,
    isTurnActive: false,
    streamedTextInTurn: false,
    lastThinkingHeartbeat: 0,
    toolNamesById: new Map(),
    pendingControlRequests: new Map(),
    activeBackgroundTasks: new Map(),
    notifiedTaskIds: new Set(),
    models: [...FALLBACK_CLAUDE_MODELS],
    loggedIn: null,
    rateLimit: null,
  };
}

function extractXmlTag(xml: string, tag: string): string {
  const re = new RegExp(`<${tag}>([\\s\\S]*?)</${tag}>`, 'i');
  const m = xml.match(re);
  return m ? m[1].trim() : '';
}

function parseTaskNotificationXml(text: string): {
  taskId: string;
  status: 'completed' | 'failed' | 'stopped';
  summary: string;
  outputFile?: string;
} | null {
  if (!text || !text.includes('<task-notification>')) return null;
  const blockMatch = text.match(/<task-notification>([\s\S]*?)<\/task-notification>/i);
  if (!blockMatch) return null;
  const inner = blockMatch[1];
  const taskId = extractXmlTag(inner, 'task-id') || extractXmlTag(inner, 'task_id') || '';
  if (!taskId) return null;
  const rawStatus = (extractXmlTag(inner, 'status') || 'completed').toLowerCase();
  const status: 'completed' | 'failed' | 'stopped' =
    rawStatus === 'failed' || rawStatus === 'error'
      ? 'failed'
      : rawStatus === 'stopped' || rawStatus === 'cancelled' || rawStatus === 'killed'
        ? 'stopped'
        : 'completed';
  const summary = extractXmlTag(inner, 'summary') || extractXmlTag(inner, 'result') || '';
  const outputFile = extractXmlTag(inner, 'output-file') || extractXmlTag(inner, 'output_file') || undefined;
  return { taskId, status, summary, outputFile };
}

export function encodeClaudeProjectSlug(workspaceDir: string): string {
  return String(workspaceDir || '').replace(/[^a-zA-Z0-9]/g, '-');
}

export function parseClaudeSessionMessages(jsonlText: string): {
  title: string;
  messages: Array<{ role: 'user' | 'assistant'; content: string; timestamp?: string }>;
} {
  const messages: Array<{ role: 'user' | 'assistant'; content: string; timestamp?: string }> = [];
  let title = '';
  const lines = jsonlText.split(/\r?\n/);
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || !trimmed.startsWith('{')) continue;
    let obj: any;
    try {
      obj = JSON.parse(trimmed);
    } catch {
      continue;
    }
    if (!obj || obj.isSidechain === true) continue;
    const type = String(obj.type || '');
    if (type !== 'user' && type !== 'assistant') continue;
    const rawContent = obj.message?.content;
    let text = '';
    if (typeof rawContent === 'string') {
      text = rawContent.trim();
    } else if (Array.isArray(rawContent)) {
      const textParts: string[] = [];
      for (const blk of rawContent) {
        if (blk && typeof blk === 'object' && blk.type === 'text' && typeof blk.text === 'string' && blk.text.trim()) {
          textParts.push(blk.text.trim());
        }
      }
      text = textParts.join('\n').trim();
    }
    if (!text) continue;
    if (type === 'user' && !title) {
      title = text.split(/\r?\n/)[0].slice(0, 90);
    }
    messages.push({
      role: type === 'user' ? 'user' : 'assistant',
      content: text,
      timestamp: typeof obj.timestamp === 'string' ? obj.timestamp : undefined,
    });
  }
  return { title, messages };
}

/**
 * Normalizes a `models` / `supported_models` array from Claude Code's
 * `initialize` control_response into TealKit's shared model dropdown schema.
 */
export function normalizeClaudeModels(rawModels: any[]): ClaudeModelOption[] {
  const out: ClaudeModelOption[] = [];
  for (let i = 0; i < rawModels.length; i++) {
    const m = rawModels[i];
    if (!m || typeof m !== 'object') continue;
    const value = String(m.value || m.id || m.model || m.name || '').trim();
    if (!value) continue;
    const displayName = String(m.displayName || m.display_name || m.label || value).trim();
    const resolvedModel = String(m.resolvedModel || m.resolved_model || '').trim() || undefined;
    const description = m.description ? String(m.description).trim() : undefined;
    const rawLevels = Array.isArray(m.supportedEffortLevels)
      ? m.supportedEffortLevels
      : Array.isArray(m.supported_effort_levels)
        ? m.supported_effort_levels
        : undefined;
    const levels = rawLevels
      ? rawLevels.map((l: any) => String(l).trim()).filter(Boolean)
      : undefined;
    const supportsEffort =
      typeof m.supportsEffort === 'boolean'
        ? m.supportsEffort
        : typeof m.supports_effort === 'boolean'
          ? m.supports_effort
          : (levels ? levels.length > 0 : !value.toLowerCase().includes('haiku'));

    out.push({
      name: value,
      model: resolvedModel || (displayName !== value ? displayName : value),
      resolvedModel,
      displayName,
      provider: 'claude',
      description,
      isDefault: i === 0 || value === 'default',
      supportsEffort,
      supportedEffortLevels: supportsEffort
        ? (levels && levels.length > 0 ? levels : ['low', 'medium', 'high', 'max'])
        : [],
    });
  }
  return out.length > 0 ? out : [...FALLBACK_CLAUDE_MODELS];
}

/**
 * Pure, defensive translator from a single Claude Code `stream-json` NDJSON object
 * to zero or more TealKit WebView `RpcEvent` objects. Unknown event types and
 * subtypes are safely ignored so Claude CLI updates never crash the UI.
 */
export function translateClaudeStreamObject(
  obj: any,
  state: ClaudeParserState,
  nowMs: number = Date.now()
): RpcEvent[] {
  if (!obj || typeof obj !== 'object') return [];
  const events: RpcEvent[] = [];
  const type = String(obj.type || '').trim();

  if (typeof obj.session_id === 'string' && obj.session_id.trim()) {
    state.sessionId = obj.session_id.trim();
  }

  switch (type) {
    case 'system': {
      const subtype = String(obj.subtype || '').trim();
      if (subtype === 'init') {
        if (typeof obj.model === 'string' && obj.model.trim()) {
          state.activeModel = obj.model.trim();
        }
        if (Array.isArray(obj.tools)) {
          state.toolsCount = obj.tools.length;
        }
        if (Array.isArray(obj.models) && obj.models.length > 0) {
          state.models = normalizeClaudeModels(obj.models);
          events.push({ event: 'models', engine: 'claude', models: state.models });
        }
        events.push({
          event: 'ready',
          engine: 'claude',
          model: state.activeModel,
          toolsCount: state.toolsCount,
          ragConfigured: false,
          sessionId: state.sessionId,
        });
      } else if (subtype === 'status' && obj.status) {
        events.push({ event: 'log', message: `[Claude] ${String(obj.status)}` });
      } else if (subtype === 'task_started') {
        const taskId = String(obj.task_id || obj.taskId || `bg_${nowMs}`).trim();
        const taskType = String(obj.task_type || obj.taskType || '').trim() || undefined;
        const description = String(obj.description || obj.summary || 'Background task').trim();
        state.notifiedTaskIds.delete(taskId);
        const task: ClaudeBackgroundTask = {
          taskId,
          taskType,
          description,
          status: 'running',
          startedAt: nowMs,
          updatedAt: nowMs,
        };
        state.activeBackgroundTasks.set(taskId, task);
        events.push({
          event: 'background_task_started',
          engine: 'claude',
          taskId,
          taskType,
          description,
          activeTasks: Array.from(state.activeBackgroundTasks.values()),
        });
      } else if (subtype === 'task_progress') {
        const taskId = String(obj.task_id || obj.taskId || '').trim();
        if (taskId) {
          const existing = state.activeBackgroundTasks.get(taskId);
          const description = String(obj.description || existing?.description || 'Background task').trim();
          const lastToolName = String(obj.last_tool_name || obj.lastToolName || existing?.lastToolName || '').trim() || undefined;
          const summary = String(obj.summary || existing?.summary || '').trim() || undefined;
          const updated: ClaudeBackgroundTask = {
            taskId,
            taskType: existing?.taskType || (String(obj.task_type || obj.taskType || '').trim() || undefined),
            description,
            status: 'running',
            lastToolName,
            summary,
            startedAt: existing?.startedAt || nowMs,
            updatedAt: nowMs,
          };
          state.activeBackgroundTasks.set(taskId, updated);
          events.push({
            event: 'background_task_progress',
            engine: 'claude',
            taskId,
            description,
            lastToolName,
            summary,
            activeTasks: Array.from(state.activeBackgroundTasks.values()),
          });
        }
      } else if (subtype === 'task_notification') {
        const taskId = String(obj.task_id || obj.taskId || `bg_${nowMs}`).trim();
        if (!state.notifiedTaskIds.has(taskId)) {
          state.notifiedTaskIds.add(taskId);
          const existing = state.activeBackgroundTasks.get(taskId);
          state.activeBackgroundTasks.delete(taskId);
          const rawStatus = String(obj.status || 'completed').trim().toLowerCase();
          const status: 'completed' | 'failed' | 'stopped' =
            rawStatus === 'failed' || rawStatus === 'error'
              ? 'failed'
              : rawStatus === 'stopped' || rawStatus === 'cancelled' || rawStatus === 'killed'
                ? 'stopped'
                : 'completed';
          const description = String(obj.description || existing?.description || 'Background task').trim();
          const summary = String(obj.summary || obj.result || description).trim();
          const outputFile = String(obj.output_file || obj.outputFile || '').trim() || undefined;
          events.push({
            event: 'background_task_done',
            engine: 'claude',
            taskId,
            taskType: existing?.taskType || (String(obj.task_type || obj.taskType || '').trim() || undefined),
            description,
            status,
            summary,
            outputFile,
            remainingCount: state.activeBackgroundTasks.size,
            activeTasks: Array.from(state.activeBackgroundTasks.values()),
          });
        }
      }
      break;
    }

    case 'control_response': {
      const resp = obj.response?.response ?? obj.response ?? {};
      const rawModels = Array.isArray(resp.models)
        ? resp.models
        : Array.isArray(resp.supported_models)
          ? resp.supported_models
          : Array.isArray(resp.supportedModels)
            ? resp.supportedModels
            : null;
      if (rawModels && rawModels.length > 0) {
        state.models = normalizeClaudeModels(rawModels);
        events.push({ event: 'models', engine: 'claude', models: state.models });
      }
      if (resp.account && typeof resp.account === 'object') {
        const tokenSource = String(resp.account.tokenSource || resp.account.token_source || '').trim().toLowerCase();
        if (tokenSource) {
          state.loggedIn = tokenSource !== 'none';
          events.push({
            event: 'claude_auth_status',
            engine: 'claude',
            loggedIn: state.loggedIn,
            tokenSource,
          });
        }
      }
      break;
    }

    case 'stream_event': {
      const inner = obj.event;
      if (!inner || typeof inner !== 'object') break;
      const innerType = String(inner.type || '');
      if (innerType === 'content_block_delta') {
        const delta = inner.delta;
        if (!delta || typeof delta !== 'object') break;
        if (delta.type === 'text_delta' && typeof delta.text === 'string' && delta.text.length > 0) {
          if (!state.isTurnActive) {
            state.isTurnActive = true;
            events.push({ event: 'start', engine: 'claude' });
          }
          state.streamedTextInTurn = true;
          events.push({ event: 'chunk', text: delta.text });
        } else if (delta.type === 'thinking_delta') {
          if (nowMs - state.lastThinkingHeartbeat >= 4000) {
            state.lastThinkingHeartbeat = nowMs;
            events.push({ event: 'log', message: 'Claude is reasoning...' });
          }
        }
      } else if (innerType === 'content_block_start') {
        const block = inner.content_block;
        if (block && block.type === 'tool_use') {
          const name = String(block.name || 'tool');
          if (block.id) state.toolNamesById.set(String(block.id), name);
          events.push({ event: 'log', message: `Calling tool: ${name}...` });
        }
      }
      break;
    }

    case 'assistant': {
      const msg = obj.message;
      const content = Array.isArray(msg?.content) ? msg.content : [];
      if (typeof msg?.model === 'string' && msg.model.trim()) {
        state.activeModel = msg.model.trim();
      }
      for (const block of content) {
        if (!block || typeof block !== 'object') continue;
        if (block.type === 'text' && typeof block.text === 'string' && block.text.length > 0) {
          // Only emit full assistant text if partial streaming deltas weren't already emitted
          if (!state.streamedTextInTurn) {
            if (!state.isTurnActive) {
              state.isTurnActive = true;
              events.push({ event: 'start', engine: 'claude' });
            }
            events.push({ event: 'chunk', text: block.text });
          }
        } else if (block.type === 'tool_use') {
          const toolName = String(block.name || 'tool');
          const toolId = String(block.id || '');
          if (toolId) state.toolNamesById.set(toolId, toolName);
          const inputSummary = block.input ? JSON.stringify(block.input).slice(0, 180) : '';
          events.push({
            event: 'log',
            message: `Tool: ${toolName}${inputSummary ? ` ${inputSummary}` : ''}`,
          });
        }
      }
      break;
    }

    case 'user': {
      const rawMsgContent = obj.message?.content;
      const emitXmlTaskNotification = (rawText: string) => {
        const parsedNotif = parseTaskNotificationXml(rawText);
        if (!parsedNotif || state.notifiedTaskIds.has(parsedNotif.taskId)) return;
        state.notifiedTaskIds.add(parsedNotif.taskId);
        const existing = state.activeBackgroundTasks.get(parsedNotif.taskId);
        state.activeBackgroundTasks.delete(parsedNotif.taskId);
        const description = existing?.description || parsedNotif.summary || 'Background task';
        events.push({
          event: 'background_task_done',
          engine: 'claude',
          taskId: parsedNotif.taskId,
          taskType: existing?.taskType,
          description,
          status: parsedNotif.status,
          summary: parsedNotif.summary || description,
          outputFile: parsedNotif.outputFile,
          remainingCount: state.activeBackgroundTasks.size,
          activeTasks: Array.from(state.activeBackgroundTasks.values()),
        });
      };

      if (typeof rawMsgContent === 'string') {
        emitXmlTaskNotification(rawMsgContent);
      }
      const content = Array.isArray(rawMsgContent) ? rawMsgContent : [];
      for (const block of content) {
        if (!block || typeof block !== 'object') continue;
        if (block.type === 'text' && typeof block.text === 'string') {
          emitXmlTaskNotification(block.text);
        } else if (block.type === 'tool_result') {
          const toolId = String(block.tool_use_id || '');
          const toolName = state.toolNamesById.get(toolId) || 'tool';
          const isError = block.is_error === true;
          let output = '';
          if (typeof block.content === 'string') {
            output = block.content;
          } else if (Array.isArray(block.content)) {
            output = block.content
              .map((c: any) => (typeof c === 'string' ? c : (c?.text ?? JSON.stringify(c))))
              .join('\n');
          } else if (block.content !== undefined && block.content !== null) {
            output = JSON.stringify(block.content);
          }
          events.push({
            event: 'tool_result',
            tool: toolName,
            toolName,
            success: !isError,
            isError,
            output,
          });
        }
      }
      break;
    }

    case 'control_request': {
      const reqId = String(obj.request_id || `cc_${nowMs}`);
      const req = obj.request || {};
      const subtype = String(req.subtype || '');
      if (subtype === 'can_use_tool') {
        const toolName = String(req.tool_name || req.toolName || 'tool');
        const input = req.input || {};
        const permissionSuggestions = Array.isArray(req.permission_suggestions) ? req.permission_suggestions : undefined;
        state.pendingControlRequests.set(reqId, { toolName, input, permissionSuggestions });
        const risk = inferClaudeToolRisk(toolName);
        events.push({
          event: 'permission_request',
          id: reqId,
          requestId: reqId,
          tool: toolName,
          toolName,
          parameters: input,
          risk,
        });
      }
      break;
    }

    case 'result': {
      const usage = obj.usage || {};
      const inputTokens = Number(usage.input_tokens || 0) + Number(usage.cache_read_input_tokens || 0);
      const outputTokens = Number(usage.output_tokens || 0);
      const costUsd = typeof obj.total_cost_usd === 'number' ? obj.total_cost_usd : undefined;
      if (inputTokens > 0 || outputTokens > 0 || costUsd !== undefined) {
        events.push({
          event: 'usage',
          promptTokens: inputTokens,
          completionTokens: outputTokens,
          totalTokens: inputTokens + outputTokens,
          estimatedCostUsd: costUsd,
          rateDescription: 'Claude Code CLI',
        });
      }
      if (obj.is_error === true && typeof obj.result === 'string' && obj.result.trim()) {
        events.push({ event: 'error', message: obj.result.trim() });
      } else if (!state.streamedTextInTurn && typeof obj.result === 'string' && obj.result.trim()) {
        if (!state.isTurnActive) {
          events.push({ event: 'start', engine: 'claude' });
        }
        events.push({ event: 'chunk', text: obj.result });
      }
      state.isTurnActive = false;
      state.streamedTextInTurn = false;
      events.push({ event: 'done', engine: 'claude', sessionId: state.sessionId });
      break;
    }

    case 'rate_limit_event': {
      const info = obj.rate_limit_info || obj.rateLimitInfo || {};
      const uw = info.unifiedWindows || info.unified_windows || {};
      const fiveRaw = uw.five_hour || uw.fiveHour;
      const sevenRaw = uw.seven_day || uw.sevenDay;
      const rateLimit: ClaudeRateLimitInfo = {
        status: String(info.status || 'allowed'),
        updatedAt: nowMs,
      };
      if (fiveRaw && typeof fiveRaw.utilization === 'number') {
        rateLimit.fiveHour = {
          utilization: fiveRaw.utilization,
          resetsAt: typeof fiveRaw.resetsAt === 'number' ? fiveRaw.resetsAt : (typeof info.resetsAt === 'number' ? info.resetsAt : undefined),
        };
      } else if (info.rateLimitType === 'five_hour' && typeof info.utilization === 'number') {
        rateLimit.fiveHour = {
          utilization: info.utilization,
          resetsAt: typeof info.resetsAt === 'number' ? info.resetsAt : undefined,
        };
      }
      if (sevenRaw && typeof sevenRaw.utilization === 'number') {
        rateLimit.sevenDay = {
          utilization: sevenRaw.utilization,
          resetsAt: typeof sevenRaw.resetsAt === 'number' ? sevenRaw.resetsAt : undefined,
        };
      }
      if (rateLimit.fiveHour || rateLimit.sevenDay) {
        state.rateLimit = rateLimit;
        events.push({ event: 'claude_rate_limit', engine: 'claude', rateLimit });
      }
      break;
    }

    default:
      // Defensive: ignore unknown future event types cleanly.
      break;
  }

  return events;
}

function inferClaudeToolRisk(toolName: string): string {
  const lower = toolName.toLowerCase();
  if (lower.includes('bash') || lower.includes('shell') || lower.includes('exec')) return 'execute';
  if (lower.includes('delete') || lower.includes('remove')) return 'delete';
  if (lower.includes('write') || lower.includes('edit') || lower.includes('notebook')) return 'write';
  if (lower.includes('web') || lower.includes('fetch')) return 'network';
  return 'read';
}

export function quoteWindowsCmdArg(arg: string): string {
  if (arg === '') return '""';
  if (!/[\s"&|<>^()%!]/.test(arg)) return arg;
  return `"${arg.replace(/"/g, '\\"')}"`;
}

export interface ClaudeSpawnSpec {
  command: string;
  args: string[];
  windowsVerbatimArguments?: boolean;
}

/**
 * Builds spawn arguments that safely execute Windows `.cmd`/`.bat` wrappers even
 * when `cliPath` or arguments contain spaces (e.g. `C:\Program Files\nodejs\claude.cmd`).
 * Node's `{ shell: true }` passes `cliPath` unquoted to `cmd.exe`, causing
 * `C:\Program Files\...` to split at the space (`"C:\Program" is not recognized`).
 */
export function buildClaudeSpawnSpec(
  cliPath: string,
  args: string[],
  platform: NodeJS.Platform = process.platform,
  comSpec: string = process.env.ComSpec || 'cmd.exe'
): ClaudeSpawnSpec {
  const isWinScript = platform === 'win32' && /\.(cmd|bat)$/i.test(cliPath);
  if (!isWinScript) {
    return { command: cliPath, args };
  }
  const cmdLine = [quoteWindowsCmdArg(cliPath), ...args.map(quoteWindowsCmdArg)].join(' ');
  return {
    command: comSpec,
    args: ['/d', '/s', '/c', `"${cmdLine}"`],
    windowsVerbatimArguments: true,
  };
}

function stripOuterQuotes(raw: string): string {
  const trimmed = (raw || '').trim();
  if (trimmed.length >= 2) {
    if ((trimmed.startsWith('"') && trimmed.endsWith('"')) || (trimmed.startsWith("'") && trimmed.endsWith("'"))) {
      return trimmed.slice(1, -1).trim();
    }
  }
  return trimmed;
}

function isExistingFile(p: string): boolean {
  try {
    return fs.existsSync(p) && fs.statSync(p).isFile();
  } catch (_) {
    return false;
  }
}

function isExistingDirectory(p: string): boolean {
  try {
    return fs.existsSync(p) && fs.statSync(p).isDirectory();
  } catch (_) {
    return false;
  }
}

export function preferNativeWindowsClaudeBinary(filePath: string, platform: NodeJS.Platform = process.platform): string {
  if (platform !== 'win32') return filePath;
  if (!/\.(cmd|bat)$/i.test(filePath)) return filePath;
  const dir = path.dirname(filePath);
  const nativeExe = path.join(dir, 'node_modules', '@anthropic-ai', 'claude-code', 'bin', 'claude.exe');
  if (isExistingFile(nativeExe)) {
    return nativeExe;
  }
  return filePath;
}

/**
 * Resolves a user-configured path (file OR directory) into an executable file path.
 * Never returns a directory path (which would cause `spawn ... ENOENT`).
 */
export function resolveClaudeExecutableCandidate(
  rawPath: string,
  platform: NodeJS.Platform = process.platform
): { executable: string | null; isDirectoryWithoutBinary: boolean } {
  const cleaned = stripOuterQuotes(rawPath);
  if (!cleaned) return { executable: null, isDirectoryWithoutBinary: false };

  if (isExistingFile(cleaned)) {
    return {
      executable: preferNativeWindowsClaudeBinary(cleaned, platform),
      isDirectoryWithoutBinary: false,
    };
  }

  if (isExistingDirectory(cleaned)) {
    const isWin = platform === 'win32';
    const relCandidates = isWin
      ? [
          'claude.exe',
          'claude.cmd',
          'claude.bat',
          path.join('bin', 'claude.exe'),
          path.join('bin', 'claude.cmd'),
          path.join('node_modules', '@anthropic-ai', 'claude-code', 'bin', 'claude.exe'),
        ]
      : ['claude', path.join('bin', 'claude')];

    for (const rel of relCandidates) {
      const candidate = path.join(cleaned, rel);
      if (isExistingFile(candidate)) {
        return {
          executable: preferNativeWindowsClaudeBinary(candidate, platform),
          isDirectoryWithoutBinary: false,
        };
      }
    }
    return { executable: null, isDirectoryWithoutBinary: true };
  }

  return { executable: null, isDirectoryWithoutBinary: false };
}

/**
 * Detects whether `npm` is installed on the machine so the IDE can offer a one-click
 * global install of `@anthropic-ai/claude-code` when Claude CLI is missing.
 */
export function findNpmCliPath(
  platform: NodeJS.Platform = process.platform,
  env: NodeJS.ProcessEnv = process.env
): string | null {
  const isWin = platform === 'win32';
  const pathEnv = env.PATH || env.Path || '';
  const sep = isWin ? ';' : ':';
  const exts = isWin ? ['.cmd', '.exe', '.bat'] : [''];

  for (const rawDir of pathEnv.split(sep)) {
    const dir = stripOuterQuotes(rawDir);
    if (!dir) continue;
    for (const ext of exts) {
      const candidate = path.join(dir, `npm${ext}`);
      if (isExistingFile(candidate)) return candidate;
    }
  }

  if (isWin) {
    const pf = env.ProgramFiles || 'C:\\Program Files';
    const pf86 = env['ProgramFiles(x86)'] || 'C:\\Program Files (x86)';
    const nvmSymlink = stripOuterQuotes(env.NVM_SYMLINK || '');
    const appData = env.APPDATA || '';
    const candidates = [
      ...(nvmSymlink ? [path.join(nvmSymlink, 'npm.cmd'), path.join(nvmSymlink, 'npm.exe')] : []),
      path.join(pf, 'nodejs', 'npm.cmd'),
      path.join(pf, 'nodejs', 'npm.exe'),
      path.join(pf86, 'nodejs', 'npm.cmd'),
      ...(appData ? [path.join(appData, 'npm', 'npm.cmd')] : []),
    ];
    for (const c of candidates) {
      if (isExistingFile(c)) return c;
    }
  } else {
    for (const c of ['/usr/local/bin/npm', '/opt/homebrew/bin/npm', '/usr/bin/npm']) {
      if (isExistingFile(c)) return c;
    }
  }

  return null;
}

export class ClaudeCodeBackend extends EventEmitter {
  private proc: cp.ChildProcessWithoutNullStreams | null = null;
  private rl: readline.Interface | null = null;
  private isRunning = false;
  private workspaceDir: string = process.cwd();
  private mode: string = 'code';
  private config: ClaudeBackendConfig;
  private state: ClaudeParserState = createClaudeParserState();
  private detectedPath: string | null = null;
  private detectedVersion: string | null = null;
  private ideBridgePort: number | null = null;
  private extraWorkspaceDirs: string[] = [];
  private mcpServersProvider: (() => TealKitMcpServerSpec[]) | null = null;
  private tempMcpConfigPath: string | null = null;
  private autoContinueTimer: NodeJS.Timeout | null = null;
  private pendingCompletedTasks: Array<{ taskId: string; status: string; description: string; summary: string }> = [];
  private readonly logFn: (line: string) => void;

  constructor(
    initialConfig: Partial<ClaudeBackendConfig>,
    logFn: (line: string) => void
  ) {
    super();
    this.logFn = logFn;
    this.config = {
      cliPath: initialConfig.cliPath || '',
      permissionMode: initialConfig.permissionMode || 'default',
      effort: initialConfig.effort || '',
      model: initialConfig.model || '',
      additionalDirs: Array.isArray(initialConfig.additionalDirs) ? initialConfig.additionalDirs : [],
      shareTealKitMcp: !!initialConfig.shareTealKitMcp,
      autoContinueBackgroundTasks: initialConfig.autoContinueBackgroundTasks !== false,
    };
  }

  private cancelAutoContinueTimer(): void {
    if (this.autoContinueTimer) {
      clearTimeout(this.autoContinueTimer);
      this.autoContinueTimer = null;
    }
  }

  private scheduleIdleAutoContinue(): void {
    this.cancelAutoContinueTimer();
    if (this.config.autoContinueBackgroundTasks === false) return;
    if (!this.isRunning || this.state.isTurnActive || this.state.activeBackgroundTasks.size > 0) return;
    if (this.pendingCompletedTasks.length === 0) return;

    this.autoContinueTimer = setTimeout(() => {
      this.autoContinueTimer = null;
      if (!this.isRunning || this.state.isTurnActive || this.state.activeBackgroundTasks.size > 0) {
        return;
      }
      if (this.pendingCompletedTasks.length === 0) return;
      const finished = this.pendingCompletedTasks.splice(0, this.pendingCompletedTasks.length);
      const summaryLines = finished.map((t) => {
        const desc = t.description && t.description !== t.summary ? `${t.description}: ${t.summary}` : (t.summary || t.description || t.taskId);
        return `- Task ${t.taskId} (${t.status}): ${desc}`;
      });
      const prompt = `[Background task notification]\n${summaryLines.join('\n')}\n\nAll background tasks have finished. Please review their outputs and continue.`;
      this.logFn(`[ClaudeCode] Auto-continuing idle session after ${finished.length} background task(s) finished.`);
      this.emitEvent({
        event: 'log',
        engine: 'claude',
        message: `Background task finished — resuming Claude automatically...`,
      });
      this.sendPrompt(prompt);
    }, 2500);
  }

  public setMcpServersProvider(provider: (() => TealKitMcpServerSpec[]) | null): void {
    this.mcpServersProvider = provider;
  }

  private loadDotEnvMap(): Record<string, string> {
    const out: Record<string, string> = {};
    const files = [
      path.join(os.homedir(), '.tealkitcoder', '.env'),
      path.join(this.workspaceDir, '.tealkit', '.env'),
      path.join(this.workspaceDir, '.env'),
    ];
    for (const f of files) {
      try {
        if (!fs.existsSync(f)) continue;
        for (const rawLine of fs.readFileSync(f, 'utf-8').split(/\r?\n/)) {
          const line = rawLine.trim();
          if (!line || line.startsWith('#')) continue;
          const eq = line.indexOf('=');
          if (eq <= 0) continue;
          const k = line.slice(0, eq).trim();
          const v = line.slice(eq + 1).trim().replace(/^["']|["']$/g, '');
          if (k) out[k] = v;
        }
      } catch (_) {}
    }
    return out;
  }

  private cleanupTempMcpConfig(): void {
    if (this.tempMcpConfigPath) {
      try {
        if (fs.existsSync(this.tempMcpConfigPath)) fs.unlinkSync(this.tempMcpConfigPath);
      } catch (_) {}
      this.tempMcpConfigPath = null;
    }
  }

  private detectGitBashPathOnWindows(): string | null {
    if (process.platform !== 'win32') return null;
    const rawPath = process.env.PATH || process.env.Path || '';
    const candidates: string[] = [];
    for (const rawDir of rawPath.split(';')) {
      const dir = rawDir.trim().replace(/^"+|"+$/g, '');
      if (!dir) continue;
      const lower = dir.toLowerCase();
      if (lower.includes('system32') || lower.includes('windowsapps')) continue;

      const gitBashExe = path.join(dir, 'git-bash.exe');
      if (fs.existsSync(gitBashExe)) {
        candidates.push(path.join(dir, 'bin', 'bash.exe'), path.join(dir, 'usr', 'bin', 'bash.exe'));
      }
      const bashExe = path.join(dir, 'bash.exe');
      if (lower.includes('git') && fs.existsSync(bashExe)) {
        candidates.push(bashExe);
      }
      const gitExe = path.join(dir, 'git.exe');
      if (fs.existsSync(gitExe)) {
        const parent = path.dirname(dir);
        candidates.push(path.join(parent, 'bin', 'bash.exe'), path.join(parent, 'usr', 'bin', 'bash.exe'));
      }
    }
    const pf = process.env.ProgramFiles || 'C:\\Program Files';
    const pf86 = process.env['ProgramFiles(x86)'] || 'C:\\Program Files (x86)';
    const localAppData = process.env.LOCALAPPDATA || '';
    candidates.push(
      path.join(pf, 'Git', 'bin', 'bash.exe'),
      path.join(pf, 'Git', 'usr', 'bin', 'bash.exe'),
      path.join(pf86, 'Git', 'bin', 'bash.exe'),
      path.join(pf86, 'Git', 'usr', 'bin', 'bash.exe')
    );
    if (localAppData) {
      candidates.push(
        path.join(localAppData, 'Programs', 'Git', 'bin', 'bash.exe'),
        path.join(localAppData, 'Programs', 'Git', 'usr', 'bin', 'bash.exe')
      );
    }
    for (const c of candidates) {
      try {
        if (fs.existsSync(c)) return c;
      } catch (_) {}
    }
    return null;
  }

  private writeSharedMcpConfigIfEnabled(): string | null {
    this.cleanupTempMcpConfig();
    if (!this.config.shareTealKitMcp || !this.mcpServersProvider) return null;
    try {
      const servers = this.mcpServersProvider() || [];
      const payload = buildClaudeMcpConfigObject(servers, this.loadDotEnvMap());
      const count = Object.keys(payload.mcpServers).length;
      if (count === 0) return null;
      const tmpPath = path.join(os.tmpdir(), `tealkit-claude-mcp-${process.pid}-${Date.now()}.json`);
      fs.writeFileSync(tmpPath, JSON.stringify(payload, null, 2), 'utf-8');
      this.tempMcpConfigPath = tmpPath;
      this.logFn(`[ClaudeCode] Forwarding ${count} enabled TealKit MCP server(s) via --mcp-config`);
      return tmpPath;
    } catch (e: any) {
      this.logFn(`[ClaudeCode] Failed to build --mcp-config from mcp.yaml: ${e?.message || e}`);
      return null;
    }
  }

  public setExtraWorkspaceDirs(dirs: string[]): void {
    this.extraWorkspaceDirs = Array.isArray(dirs) ? dirs.filter(Boolean) : [];
  }

  public get active(): boolean {
    return this.isRunning;
  }

  public setIdeBridgePort(port: number | null): void {
    this.ideBridgePort = port;
  }

  public get currentSessionId(): string | null {
    return this.state.sessionId;
  }

  public getConfig(): ClaudeBackendConfig {
    return { ...this.config };
  }

  public getDetectedInfo(): {
    available: boolean;
    path: string | null;
    version: string | null;
    loggedIn: boolean | null;
    rateLimit: ClaudeRateLimitInfo | null;
    npmAvailable: boolean;
    npmPath: string | null;
  } {
    const resolved = this.findClaudeCliPath();
    const npmPath = findNpmCliPath();
    return {
      available: !!resolved,
      path: resolved,
      version: this.detectedVersion,
      loggedIn: this.state.loggedIn,
      rateLimit: this.state.rateLimit,
      npmAvailable: !!npmPath,
      npmPath,
    };
  }

  public updateConfig(partial: Partial<ClaudeBackendConfig>, restartIfRunning: boolean = true): void {
    const prevDirs = JSON.stringify(this.config.additionalDirs || []);
    const nextDirs = partial.additionalDirs !== undefined ? JSON.stringify(partial.additionalDirs) : prevDirs;
    const changed =
      (partial.cliPath !== undefined && partial.cliPath !== this.config.cliPath) ||
      (partial.permissionMode !== undefined && partial.permissionMode !== this.config.permissionMode) ||
      (partial.effort !== undefined && partial.effort !== this.config.effort) ||
      (partial.model !== undefined && partial.model !== this.config.model) ||
      (partial.shareTealKitMcp !== undefined && !!partial.shareTealKitMcp !== !!this.config.shareTealKitMcp) ||
      nextDirs !== prevDirs;

    this.config = { ...this.config, ...partial };
    this.detectedPath = null;

    if (changed && restartIfRunning && this.isRunning) {
      this.start(this.workspaceDir, this.mode);
    }
  }

  public findClaudeCliPath(): string | null {
    const configured = stripOuterQuotes(this.config.cliPath || '');
    if (configured) {
      const resolved = resolveClaudeExecutableCandidate(configured);
      if (resolved.executable) {
        this.detectedPath = resolved.executable;
        return resolved.executable;
      }
      if (resolved.isDirectoryWithoutBinary) {
        this.logFn(
          `[ClaudeCode] Configured path "${configured}" is a directory that does not contain claude.exe / claude.cmd — falling back to auto-detection.`
        );
      } else {
        this.logFn(
          `[ClaudeCode] Configured path "${configured}" was not found — falling back to auto-detection.`
        );
      }
    }

    const isWin = process.platform === 'win32';
    const home = os.homedir();
    const appData = process.env.APPDATA || path.join(home, 'AppData', 'Roaming');
    const localAppData = process.env.LOCALAPPDATA || path.join(home, 'AppData', 'Local');
    const pf = process.env.ProgramFiles || 'C:\\Program Files';
    const nvmSymlink = stripOuterQuotes(process.env.NVM_SYMLINK || '');

    const candidates = isWin
      ? [
          path.join(home, '.local', 'bin', 'claude.exe'),
          path.join(appData, 'npm', 'claude.cmd'),
          path.join(appData, 'npm', 'claude.exe'),
          path.join(localAppData, 'Programs', 'claude', 'claude.exe'),
          path.join(home, '.claude', 'local', 'claude.exe'),
          ...(nvmSymlink ? [path.join(nvmSymlink, 'claude.exe'), path.join(nvmSymlink, 'claude.cmd')] : []),
          path.join(pf, 'nodejs', 'claude.exe'),
          path.join(pf, 'nodejs', 'claude.cmd'),
        ]
      : [
          path.join(home, '.local', 'bin', 'claude'),
          '/usr/local/bin/claude',
          '/opt/homebrew/bin/claude',
          path.join(home, '.claude', 'local', 'claude'),
        ];

    for (const c of candidates) {
      if (isExistingFile(c)) {
        const finalPath = preferNativeWindowsClaudeBinary(c);
        this.detectedPath = finalPath;
        return finalPath;
      }
    }

    // Fallback: search PATH (stripping quotes around entries)
    const pathEnv = process.env.PATH || process.env.Path || '';
    const sep = isWin ? ';' : ':';
    const exts = isWin ? ['.exe', '.cmd', '.bat'] : [''];
    for (const rawDir of pathEnv.split(sep)) {
      const dir = stripOuterQuotes(rawDir);
      if (!dir) continue;
      for (const ext of exts) {
        const candidate = path.join(dir, `claude${ext}`);
        if (isExistingFile(candidate)) {
          const finalPath = preferNativeWindowsClaudeBinary(candidate);
          this.detectedPath = finalPath;
          return finalPath;
        }
      }
    }

    return null;
  }

  public async probeVersion(): Promise<string | null> {
    const bin = this.findClaudeCliPath();
    if (!bin) {
      this.detectedVersion = null;
      return null;
    }
    return new Promise((resolve) => {
      const spec = buildClaudeSpawnSpec(bin, ['--version']);
      const child = cp.spawn(spec.command, spec.args, {
        shell: false,
        windowsVerbatimArguments: spec.windowsVerbatimArguments,
        stdio: ['ignore', 'pipe', 'ignore'],
      });
      let stdout = '';
      let settled = false;
      const finish = () => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        if (stdout.trim()) {
          this.detectedVersion = stdout.trim().split(/\r?\n/)[0].trim();
        }
        resolve(this.detectedVersion);
      };
      const timer = setTimeout(() => {
        try { child.kill(); } catch (_) {}
        finish();
      }, 5000);
      child.stdout?.on('data', (d: Buffer) => { stdout += d.toString(); });
      child.on('error', finish);
      child.on('close', finish);
    });
  }

  private effectivePermissionMode(): string {
    if (this.mode === 'architect' || this.mode === 'ask') {
      return 'plan';
    }
    return this.config.permissionMode || 'default';
  }

  public start(workspaceDir: string, initialMode: string = 'code'): void {
    this.stopProcessOnly();
    this.workspaceDir = workspaceDir || process.cwd();
    this.mode = initialMode || 'code';

    const cliPath = this.findClaudeCliPath();
    if (!cliPath) {
      this.isRunning = false;
      const npmPath = findNpmCliPath();
      const configured = stripOuterQuotes(this.config.cliPath || '');
      const configuredHint = configured
        ? ` (configured path "${configured}" did not contain a claude executable)`
        : '';
      const msg = npmPath
        ? `Claude Code CLI (\`claude\`) was not found on PATH${configuredHint}. Node.js/npm was detected — click "Install Claude CLI" or run \`npm install -g @anthropic-ai/claude-code\`, then run \`claude auth login\`.`
        : `Claude Code CLI (\`claude\`) was not found on PATH${configuredHint}. Install Node.js (https://nodejs.org) and run \`npm install -g @anthropic-ai/claude-code\`, or install via Anthropic's native installer, then run \`claude auth login\`.`;
      this.logFn(`[ClaudeCode ERROR] ${msg}`);
      this.emitEvent({
        event: 'error',
        engine: 'claude',
        code: 'CLAUDE_NOT_FOUND',
        message: msg,
        npmAvailable: !!npmPath,
        npmPath: npmPath || '',
      });
      this.emitEvent({
        event: 'models',
        engine: 'claude',
        models: this.state.models,
      });
      return;
    }

    const args: string[] = [
      '-p',
      '--input-format',
      'stream-json',
      '--output-format',
      'stream-json',
      '--include-partial-messages',
      '--verbose',
      '--permission-prompt-tool',
      'stdio',
      '--permission-mode',
      this.effectivePermissionMode(),
    ];

    if (this.config.model && this.config.model !== 'default') {
      args.push('--model', this.config.model);
    }
    if (this.config.effort) {
      args.push('--effort', this.config.effort);
    }
    if (this.ideBridgePort) {
      args.push('--ide');
    }
    const mcpCfgFile = this.writeSharedMcpConfigIfEnabled();
    if (mcpCfgFile) {
      args.push('--mcp-config', mcpCfgFile);
    }
    const seenDirs = new Set<string>([path.resolve(this.workspaceDir).toLowerCase()]);
    for (const rawDir of [...this.extraWorkspaceDirs, ...(this.config.additionalDirs || [])]) {
      const trimmed = String(rawDir || '').trim();
      if (!trimmed) continue;
      const abs = path.isAbsolute(trimmed) ? trimmed : path.resolve(this.workspaceDir, trimmed);
      const key = abs.toLowerCase();
      if (!seenDirs.has(key) && fs.existsSync(abs)) {
        seenDirs.add(key);
        args.push('--add-dir', abs);
      }
    }
    if (this.state.sessionId) {
      args.push('--resume', this.state.sessionId);
    }

    const env: NodeJS.ProcessEnv = { ...process.env };
    if (this.config.effort) {
      env.CLAUDE_CODE_EFFORT_LEVEL = this.config.effort;
    }
    if (this.ideBridgePort) {
      env.CLAUDE_CODE_SSE_PORT = String(this.ideBridgePort);
      env.ENABLE_IDE_INTEGRATION = 'true';
    }
    if (process.platform === 'win32' && !(env.CLAUDE_CODE_GIT_BASH_PATH || '').trim()) {
      const detectedBash = this.detectGitBashPathOnWindows();
      if (detectedBash) {
        env.CLAUDE_CODE_GIT_BASH_PATH = detectedBash;
      }
    }

    const spec = buildClaudeSpawnSpec(cliPath, args);
    this.logFn(`[ClaudeCode] Launching: ${cliPath} ${args.join(' ')}`);

    try {
      const child = cp.spawn(spec.command, spec.args, {
        cwd: this.workspaceDir,
        env,
        shell: false,
        windowsVerbatimArguments: spec.windowsVerbatimArguments,
        stdio: ['pipe', 'pipe', 'pipe'],
      });

      this.proc = child;
      this.isRunning = true;

      this.rl = readline.createInterface({
        input: child.stdout,
        crlfDelay: Infinity,
      });

      this.rl.on('line', (line: string) => {
        if (this.proc !== child) return;
        const trimmed = line.trim();
        if (!trimmed) return;
        if (!trimmed.startsWith('{')) {
          this.logFn(`[ClaudeCode RAW] ${trimmed}`);
          return;
        }
        try {
          const parsed = JSON.parse(trimmed);
          const mapped = translateClaudeStreamObject(parsed, this.state);
          for (const ev of mapped) {
            if (ev.event === 'start' || ev.event === 'chunk') {
              // Claude woke up on its own — cancel any pending auto-continue nudge
              this.cancelAutoContinueTimer();
              this.pendingCompletedTasks = [];
            } else if (ev.event === 'background_task_started') {
              this.cancelAutoContinueTimer();
            } else if (ev.event === 'background_task_done') {
              this.pendingCompletedTasks.push({
                taskId: String(ev.taskId || ''),
                status: String(ev.status || 'completed'),
                description: String(ev.description || ''),
                summary: String(ev.summary || ''),
              });
              this.scheduleIdleAutoContinue();
            } else if (ev.event === 'done') {
              // If a background task finished right before `result`, give Claude a moment then resume if still pending
              if (this.pendingCompletedTasks.length > 0 && this.state.activeBackgroundTasks.size === 0) {
                this.scheduleIdleAutoContinue();
              }
            }
            this.emitEvent(ev);
          }
        } catch (_) {
          this.logFn(`[ClaudeCode MALFORMED] ${trimmed.slice(0, 200)}`);
        }
      });

      child.stderr.on('data', (buf: Buffer) => {
        if (this.proc !== child) return;
        const text = buf.toString();
        this.logFn(`[ClaudeCode STDERR] ${text}`);
        if (/not logged in|authentication|unauthorized|please run.*login/i.test(text)) {
          this.emitEvent({
            event: 'error',
            engine: 'claude',
            code: 'CLAUDE_AUTH',
            message: `Claude Code authentication error: ${text.trim()} (run \`claude login\` in a terminal)`,
          });
        }
      });

      child.on('close', (code) => {
        if (this.proc !== child) return;
        this.cancelAutoContinueTimer();
        this.pendingCompletedTasks = [];
        this.state.activeBackgroundTasks.clear();
        this.isRunning = false;
        this.proc = null;
        this.state.isTurnActive = false;
        this.logFn(`[ClaudeCode] Process exited with code ${code}`);
        this.emitEvent({ event: 'process_closed', engine: 'claude', code });
      });

      child.on('error', (err: any) => {
        if (this.proc !== child) return;
        this.isRunning = false;
        this.proc = null;
        this.logFn(`[ClaudeCode ERROR] ${err.message}`);
        this.emitEvent({
          event: 'error',
          engine: 'claude',
          code: err?.code || 'SPAWN_ERROR',
          message: `Failed to start Claude Code CLI: ${err.message}`,
        });
      });

      // Emit initial status & fallback models immediately while initialize handshake runs
      this.emitEvent({
        event: 'ready',
        engine: 'claude',
        mode: this.mode,
        model: this.config.model || this.state.activeModel || 'default',
        effort: this.config.effort,
        toolsCount: this.state.toolsCount,
        ragConfigured: false,
      });
      this.emitEvent({
        event: 'models',
        engine: 'claude',
        models: this.state.models,
      });

      // Send initialize control_request so Claude CLI returns live versioned models & effort capabilities
      this.writeStdin({
        type: 'control_request',
        request_id: `init_${Date.now()}`,
        request: { subtype: 'initialize' },
      });

      void this.probeVersion();
    } catch (e: any) {
      this.isRunning = false;
      this.emitEvent({
        event: 'error',
        engine: 'claude',
        message: `Failed to spawn Claude Code CLI: ${e.message}`,
      });
    }
  }

  private buildUserContentBlocks(
    text: string,
    options: { images?: any[]; attachments?: any[]; contextFiles?: string[] } = {}
  ): any[] {
    const contentBlocks: any[] = [];
    let fullText = text || '';

    if (Array.isArray(options.contextFiles) && options.contextFiles.length > 0) {
      const refs = options.contextFiles.map((f) => `@${f}`).join(' ');
      fullText = `${refs}\n\n${fullText}`;
    }

    if (fullText.trim()) {
      contentBlocks.push({ type: 'text', text: fullText });
    }

    const allImages = [
      ...(Array.isArray(options.images) ? options.images : []),
      ...(Array.isArray(options.attachments)
        ? options.attachments.filter((a: any) => String(a?.mimeType || '').startsWith('image/'))
        : []),
    ];

    for (const img of allImages) {
      const rawData = String(img?.dataUrl || img?.base64 || img?.data || '');
      if (!rawData) continue;
      const cleaned = rawData.replace(/^data:[^;]+;base64,/, '');
      const mediaType = String(img?.mimeType || 'image/png');
      contentBlocks.push({
        type: 'image',
        source: { type: 'base64', media_type: mediaType, data: cleaned },
      });
    }
    return contentBlocks;
  }

  public sendPrompt(
    text: string,
    options: { images?: any[]; attachments?: any[]; contextFiles?: string[] } = {}
  ): void {
    if (!this.proc || !this.isRunning) {
      this.start(this.workspaceDir, this.mode);
      if (!this.proc || !this.isRunning) return;
    }

    const contentBlocks = this.buildUserContentBlocks(text, options);
    if (contentBlocks.length === 0) return;

    this.cancelAutoContinueTimer();
    this.pendingCompletedTasks = [];
    this.state.isTurnActive = true;
    this.state.streamedTextInTurn = false;
    this.emitEvent({ event: 'start', engine: 'claude' });

    this.writeStdin({
      type: 'user',
      message: {
        role: 'user',
        content: contentBlocks,
      },
    });
  }

  /**
   * Injects an immediate follow-up user message into an actively running Claude Code
   * `stream-json` turn without resetting turn state or emitting a duplicate `start` event.
   * Falls back to `sendPrompt()` if Claude is currently idle.
   */
  public steerPrompt(
    text: string,
    options: { images?: any[]; attachments?: any[]; contextFiles?: string[] } = {}
  ): boolean {
    if (!this.proc || !this.isRunning || !this.state.isTurnActive) {
      this.sendPrompt(text, options);
      return false;
    }

    const contentBlocks = this.buildUserContentBlocks(text, options);
    if (contentBlocks.length === 0) return false;

    this.cancelAutoContinueTimer();
    this.writeStdin({
      type: 'user',
      message: {
        role: 'user',
        content: contentBlocks,
      },
    });
    this.emitEvent({
      event: 'steer_injected',
      engine: 'claude',
      message: text,
    });
    return true;
  }

  public respondPermission(id: string, approved: boolean, always: boolean = false, updatedInput?: any): void {
    const pending = this.state.pendingControlRequests.get(id);
    this.state.pendingControlRequests.delete(id);

    // Never auto-allow AskUserQuestion via updatedPermissions — Claude Code CLI requires
    // interactive answers in updatedInput.answers for every AskUserQuestion turn.
    const isAskUserQuestion =
      (pending?.toolName || '').toLowerCase() === 'askuserquestion';
    const allowAlways = always && !isAskUserQuestion;

    const updatedPerms =
      allowAlways && pending
        ? (pending.permissionSuggestions && pending.permissionSuggestions.length > 0
            ? pending.permissionSuggestions
            : pending.toolName
              ? [{ type: 'addRules', rules: [{ toolName: pending.toolName }], behavior: 'allow', destination: 'session' }]
              : undefined)
        : undefined;

    const responseBody: any = approved
      ? {
          behavior: 'allow',
          updatedInput: updatedInput !== undefined && updatedInput !== null ? updatedInput : (pending?.input ?? {}),
          ...(updatedPerms ? { updatedPermissions: updatedPerms } : {}),
        }
      : {
          behavior: 'deny',
          message: 'Denied by user in TealKit Coder.',
        };

    this.writeStdin({
      type: 'control_response',
      response: {
        subtype: 'success',
        request_id: id,
        response: responseBody,
      },
    });
  }

  public setMode(mode: string): void {
    const normalized = mode === 'rag' ? 'ask' : mode;
    this.mode = normalized;
    this.emitEvent({
      event: 'mode_changed',
      engine: 'claude',
      mode: this.mode,
      model: this.config.model || this.state.activeModel || 'default',
    });
    if (this.isRunning) {
      this.start(this.workspaceDir, this.mode);
    }
  }

  public setModel(model: string): void {
    this.config.model = model;
    this.state.activeModel = model || 'default';
    this.emitEvent({
      event: 'model_changed',
      engine: 'claude',
      mode: this.mode,
      model: this.state.activeModel,
    });
    if (this.isRunning) {
      this.start(this.workspaceDir, this.mode);
    }
  }

  public setEffort(effort: string): void {
    this.config.effort = effort;
    if (this.isRunning) {
      this.start(this.workspaceDir, this.mode);
    }
  }

  public getStatus(): void {
    this.emitEvent({
      event: 'status',
      engine: 'claude',
      mode: this.mode,
      model: this.config.model || this.state.activeModel || 'default',
      effort: this.config.effort,
      toolsCount: this.state.toolsCount,
      ragConfigured: false,
      isTurnActive: this.state.isTurnActive,
      backgroundTasks: Array.from(this.state.activeBackgroundTasks.values()),
    });
    this.emitEvent({
      event: 'models',
      engine: 'claude',
      models: this.state.models,
    });
  }

  public listModels(): void {
    this.emitEvent({
      event: 'models',
      engine: 'claude',
      models: this.state.models,
    });
  }

  private resolveClaudeProjectSessionDir(): string | null {
    const projectsRoot = path.join(os.homedir(), '.claude', 'projects');
    if (!fs.existsSync(projectsRoot)) return null;
    const expectedSlug = encodeClaudeProjectSlug(this.workspaceDir).toLowerCase();
    try {
      const entries = fs.readdirSync(projectsRoot, { withFileTypes: true });
      for (const e of entries) {
        if (e.isDirectory() && e.name.toLowerCase() === expectedSlug) {
          return path.join(projectsRoot, e.name);
        }
      }
    } catch (_) {}
    return null;
  }

  public listSessions(): void {
    const sessions: Array<{
      id: string;
      path: string;
      title: string;
      updatedAt: string;
      messageCount: number;
      sizeBytes: number;
      engine: string;
    }> = [];
    const dir = this.resolveClaudeProjectSessionDir();
    if (dir) {
      try {
        const files = fs
          .readdirSync(dir)
          .filter((f) => f.endsWith('.jsonl'))
          .map((f) => {
            const full = path.join(dir, f);
            const stat = fs.statSync(full);
            return { name: f, full, stat };
          })
          .sort((a, b) => b.stat.mtimeMs - a.stat.mtimeMs)
          .slice(0, 30);

        for (const f of files) {
          const id = f.name.replace(/\.jsonl$/i, '');
          try {
            const raw = fs.readFileSync(f.full, 'utf8');
            const parsed = parseClaudeSessionMessages(raw);
            if (parsed.messages.length === 0) continue;
            sessions.push({
              id,
              path: f.full,
              title: parsed.title || `Claude Session ${id.slice(0, 8)}`,
              updatedAt: f.stat.mtime.toISOString(),
              messageCount: parsed.messages.length,
              sizeBytes: f.stat.size,
              engine: 'claude',
            });
          } catch (_) {}
        }
      } catch (_) {}
    }
    this.emitEvent({
      event: 'sessions_list',
      engine: 'claude',
      sessions,
      activeSessionId: this.state.sessionId,
    });
  }

  public loadSession(filePath: string): void {
    if (!filePath || !fs.existsSync(filePath)) return;
    try {
      const raw = fs.readFileSync(filePath, 'utf8');
      const parsed = parseClaudeSessionMessages(raw);
      const sessionId = path.basename(filePath, path.extname(filePath));
      this.state.sessionId = sessionId;
      this.emitEvent({
        event: 'session_loaded',
        engine: 'claude',
        sessionId,
        messages: parsed.messages.slice(-100),
        isTurnActive: false,
      });
      this.start(this.workspaceDir, this.mode);
    } catch (e: any) {
      this.emitEvent({
        event: 'error',
        engine: 'claude',
        message: `Failed to resume Claude session: ${e.message}`,
      });
    }
  }

  public deleteSession(filePath: string): void {
    const projectsRoot = path.resolve(path.join(os.homedir(), '.claude', 'projects')).toLowerCase();
    const resolved = path.resolve(filePath || '');
    if (resolved.toLowerCase().startsWith(projectsRoot) && fs.existsSync(resolved)) {
      try {
        fs.unlinkSync(resolved);
      } catch (_) {}
    }
    this.listSessions();
  }

  public cancel(): void {
    if (this.proc && this.isRunning) {
      // Interrupt active turn cleanly and restart process with --resume so session survives
      this.state.isTurnActive = false;
      this.state.streamedTextInTurn = false;
      this.stopProcessOnly();
      this.emitEvent({ event: 'cancelled', engine: 'claude' });
      this.start(this.workspaceDir, this.mode);
    }
  }

  public clearSession(): void {
    this.state = createClaudeParserState();
    this.emitEvent({ event: 'session_cleared', engine: 'claude' });
    if (this.isRunning) {
      this.start(this.workspaceDir, this.mode);
    }
  }

  private writeStdin(payload: Record<string, any>): void {
    if (!this.proc || !this.isRunning) return;
    try {
      this.proc.stdin.write(JSON.stringify(payload) + '\n');
    } catch (e: any) {
      this.logFn(`[ClaudeCode STDIN ERROR] ${e.message}`);
    }
  }

  private emitEvent(ev: RpcEvent): void {
    this.emit('rpc_event', ev);
    if (ev.event) {
      this.emit(ev.event, ev);
    }
  }

  private stopProcessOnly(): void {
    this.cancelAutoContinueTimer();
    this.pendingCompletedTasks = [];
    this.state.activeBackgroundTasks.clear();
    if (this.rl) {
      try {
        this.rl.close();
      } catch (_) {}
      this.rl = null;
    }
    if (this.proc) {
      const old = this.proc;
      this.proc = null;
      try {
        old.stdin.end();
      } catch (_) {}
      try {
        old.kill();
      } catch (_) {}
    }
    this.isRunning = false;
  }

  public dispose(): void {
    this.stopProcessOnly();
    this.cleanupTempMcpConfig();
  }
}
