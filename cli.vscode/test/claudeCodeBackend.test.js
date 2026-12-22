'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const cp = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {
  ClaudeCodeBackend,
  normalizeClaudeModels,
  createClaudeParserState,
  translateClaudeStreamObject,
  buildClaudeSpawnSpec,
  resolveClaudeExecutableCandidate,
  FALLBACK_CLAUDE_MODELS,
} = require('../out/claudeCodeBackend');

test('normalizeClaudeModels preserves versioned IDs, displayName, and effort capabilities', () => {
  const models = normalizeClaudeModels([
    {
      value: 'claude-opus-4-7',
      displayName: 'Claude Opus 4.7',
      description: 'Most capable model',
      supportsEffort: true,
      supportedEffortLevels: ['low', 'medium', 'high', 'xhigh', 'max'],
    },
    {
      value: 'claude-sonnet-4-6',
      display_name: 'Claude Sonnet 4.6',
      supports_effort: true,
      supported_effort_levels: ['low', 'medium', 'high', 'max'],
    },
    {
      value: 'claude-haiku-4-5-20251001',
      displayName: 'Claude Haiku 4.5',
      supportsEffort: false,
      supportedEffortLevels: [],
    },
  ]);

  assert.equal(models.length, 3);
  assert.equal(models[0].name, 'claude-opus-4-7');
  assert.equal(models[0].displayName, 'Claude Opus 4.7');
  assert.equal(models[0].isDefault, true);
  assert.equal(models[0].supportsEffort, true);
  assert.deepEqual(models[0].supportedEffortLevels, ['low', 'medium', 'high', 'xhigh', 'max']);

  assert.equal(models[1].name, 'claude-sonnet-4-6');
  assert.equal(models[1].displayName, 'Claude Sonnet 4.6');
  assert.equal(models[1].supportsEffort, true);
  assert.deepEqual(models[1].supportedEffortLevels, ['low', 'medium', 'high', 'max']);

  assert.equal(models[2].name, 'claude-haiku-4-5-20251001');
  assert.equal(models[2].supportsEffort, false);
  assert.deepEqual(models[2].supportedEffortLevels, []);
});

test('normalizeClaudeModels falls back to built-in aliases when empty or invalid', () => {
  const models = normalizeClaudeModels([null, {}, { value: '' }]);
  assert.equal(models.length, FALLBACK_CLAUDE_MODELS.length);
  assert.equal(models[0].name, 'default');
});

test('translateClaudeStreamObject handles system/init and control_response initialize models', () => {
  const state = createClaudeParserState();

  const initEvents = translateClaudeStreamObject(
    {
      type: 'system',
      subtype: 'init',
      session_id: 'sess-123',
      model: 'claude-sonnet-4-6',
      tools: ['Read', 'Edit', 'Bash'],
    },
    state
  );

  assert.equal(state.sessionId, 'sess-123');
  assert.equal(state.activeModel, 'claude-sonnet-4-6');
  assert.equal(initEvents.length, 1);
  assert.equal(initEvents[0].event, 'ready');
  assert.equal(initEvents[0].engine, 'claude');
  assert.equal(initEvents[0].toolsCount, 3);
  assert.equal(initEvents[0].ragConfigured, false);

  const modelEvents = translateClaudeStreamObject(
    {
      type: 'control_response',
      response: {
        subtype: 'success',
        request_id: 'init_1',
        response: {
          models: [
            {
              value: 'opus[1m]',
              resolvedModel: 'claude-opus-5-5[1m]',
              displayName: 'Opus (1M context)',
              supportsEffort: true,
              supportedEffortLevels: ['low', 'medium', 'high', 'xhigh', 'max'],
            },
          ],
          account: {
            tokenSource: 'none',
            apiProvider: 'firstParty',
          },
        },
      },
    },
    state
  );

  assert.equal(modelEvents.length, 2);
  assert.equal(modelEvents[0].event, 'models');
  assert.equal(modelEvents[0].models.length, 1);
  assert.equal(modelEvents[0].models[0].name, 'opus[1m]');
  assert.equal(modelEvents[0].models[0].resolvedModel, 'claude-opus-5-5[1m]');
  assert.equal(modelEvents[1].event, 'claude_auth_status');
  assert.equal(modelEvents[1].loggedIn, false);
});

test('translateClaudeStreamObject streams text deltas without duplicating full assistant text', () => {
  const state = createClaudeParserState();

  const ev1 = translateClaudeStreamObject(
    {
      type: 'stream_event',
      event: {
        type: 'content_block_delta',
        delta: { type: 'text_delta', text: 'Hello ' },
      },
    },
    state,
    1000
  );
  assert.deepEqual(
    ev1.map((e) => e.event),
    ['start', 'chunk']
  );
  assert.equal(ev1[1].text, 'Hello ');

  const ev2 = translateClaudeStreamObject(
    {
      type: 'stream_event',
      event: {
        type: 'content_block_delta',
        delta: { type: 'text_delta', text: 'world!' },
      },
    },
    state,
    1200
  );
  assert.deepEqual(
    ev2.map((e) => e.event),
    ['chunk']
  );

  // Full assistant message arrives after partial streaming — should NOT duplicate text
  const ev3 = translateClaudeStreamObject(
    {
      type: 'assistant',
      message: {
        model: 'claude-opus-4-7',
        content: [{ type: 'text', text: 'Hello world!' }],
      },
    },
    state,
    1500
  );
  assert.equal(ev3.length, 0);

  // Final result emits usage + done and resets turn state
  const ev4 = translateClaudeStreamObject(
    {
      type: 'result',
      session_id: 'sess-123',
      result: 'Hello world!',
      usage: { input_tokens: 100, cache_read_input_tokens: 50, output_tokens: 25 },
      total_cost_usd: 0.0042,
    },
    state,
    2000
  );
  assert.deepEqual(
    ev4.map((e) => e.event),
    ['usage', 'done']
  );
  assert.equal(ev4[0].promptTokens, 150);
  assert.equal(ev4[0].completionTokens, 25);
  assert.equal(ev4[0].estimatedCostUsd, 0.0042);
  assert.equal(state.isTurnActive, false);
  assert.equal(state.streamedTextInTurn, false);
});

test('translateClaudeStreamObject throttles thinking_delta heartbeats', () => {
  const state = createClaudeParserState();

  const ev1 = translateClaudeStreamObject(
    { type: 'stream_event', event: { type: 'content_block_delta', delta: { type: 'thinking_delta', thinking: 'a' } } },
    state,
    5000
  );
  assert.equal(ev1.length, 1);
  assert.equal(ev1[0].event, 'log');

  const ev2 = translateClaudeStreamObject(
    { type: 'stream_event', event: { type: 'content_block_delta', delta: { type: 'thinking_delta', thinking: 'b' } } },
    state,
    6000
  );
  assert.equal(ev2.length, 0);

  const ev3 = translateClaudeStreamObject(
    { type: 'stream_event', event: { type: 'content_block_delta', delta: { type: 'thinking_delta', thinking: 'c' } } },
    state,
    9500
  );
  assert.equal(ev3.length, 1);
});

test('translateClaudeStreamObject maps tool_use, tool_result, and can_use_tool permission_request', () => {
  const state = createClaudeParserState();

  const toolStart = translateClaudeStreamObject(
    {
      type: 'assistant',
      message: {
        content: [
          { type: 'tool_use', id: 'tu_1', name: 'Bash', input: { command: 'npm test' } },
        ],
      },
    },
    state
  );
  assert.equal(toolStart.length, 1);
  assert.equal(toolStart[0].event, 'log');
  assert.match(toolStart[0].message, /Bash/);

  const permEv = translateClaudeStreamObject(
    {
      type: 'control_request',
      request_id: 'req_42',
      request: {
        subtype: 'can_use_tool',
        tool_name: 'Bash',
        input: { command: 'rm -rf dist' },
      },
    },
    state
  );
  assert.equal(permEv.length, 1);
  assert.equal(permEv[0].event, 'permission_request');
  assert.equal(permEv[0].id, 'req_42');
  assert.equal(permEv[0].tool, 'Bash');
  assert.equal(permEv[0].risk, 'execute');
  assert.equal(state.pendingControlRequests.has('req_42'), true);

  const toolRes = translateClaudeStreamObject(
    {
      type: 'user',
      message: {
        content: [
          {
            type: 'tool_result',
            tool_use_id: 'tu_1',
            is_error: false,
            content: [{ type: 'text', text: 'All tests passed' }],
          },
        ],
      },
    },
    state
  );
  assert.equal(toolRes.length, 1);
  assert.equal(toolRes[0].event, 'tool_result');
  assert.equal(toolRes[0].tool, 'Bash');
  assert.equal(toolRes[0].success, true);
  assert.equal(toolRes[0].output, 'All tests passed');
});

test('translateClaudeStreamObject handles error results and ignores unknown future event types', () => {
  const state = createClaudeParserState();

  assert.deepEqual(translateClaudeStreamObject({ type: 'future_event_2027', payload: 123 }, state), []);
  assert.deepEqual(translateClaudeStreamObject(null, state), []);

  const errEv = translateClaudeStreamObject(
    {
      type: 'result',
      is_error: true,
      result: 'Authentication expired. Run `claude login`.',
    },
    state
  );
  assert.deepEqual(
    errEv.map((e) => e.event),
    ['error', 'done']
  );
  assert.match(errEv[0].message, /claude login/);
});

test('wsCodec computes RFC 6455 accept key and round-trips masked/unmasked/large frames', () => {
  const { computeWsAcceptKey, encodeWsFrame, decodeWsFrames } = require('../out/wsCodec');

  // RFC 6455 section 1.3 official test vector
  assert.equal(computeWsAcceptKey('dGhlIHNhbXBsZSBub25jZQ=='), 's3pPLMBiTxaQ9kYGzzhZRbK+xOo=');

  // Round-trip small + medium (>126 bytes) frames concatenated with trailing partial frame
  const msg1 = JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping' });
  const msg2 = 'x'.repeat(300);
  const f1 = encodeWsFrame(msg1, 0x1);
  const f2 = encodeWsFrame(msg2, 0x1);
  const partial = f1.subarray(0, 3);
  const decoded = decodeWsFrames(Buffer.concat([f1, f2, partial]));
  assert.equal(decoded.frames.length, 2);
  assert.equal(decoded.frames[0].payload.toString('utf8'), msg1);
  assert.equal(decoded.frames[1].payload.toString('utf8'), msg2);
  assert.equal(decoded.remainder.length, 3);

  // Masked client-to-server frame decoding
  const plain = Buffer.from('{"hello":"claude"}', 'utf8');
  const mask = Buffer.from([0x12, 0x34, 0x56, 0x78]);
  const maskedPayload = Buffer.alloc(plain.length);
  for (let i = 0; i < plain.length; i++) maskedPayload[i] = plain[i] ^ mask[i & 3];
  const clientFrame = Buffer.concat([Buffer.from([0x81, 0x80 | plain.length]), mask, maskedPayload]);
  const decodedMasked = decodeWsFrames(clientFrame);
  assert.equal(decodedMasked.frames.length, 1);
  assert.equal(decodedMasked.frames[0].payload.toString('utf8'), '{"hello":"claude"}');
});

test('translateClaudeStreamObject preserves AskUserQuestion payload and permission_suggestions', () => {
  const state = createClaudeParserState();
  const evs = translateClaudeStreamObject(
    {
      type: 'control_request',
      request_id: 'ask_1',
      request: {
        subtype: 'can_use_tool',
        tool_name: 'AskUserQuestion',
        input: {
          questions: [
            {
              header: 'Dep scope',
              question: 'How far should the dependency updates go?',
              options: [{ label: 'Latest minor/patch (Recommended)', description: 'Safe updates' }],
            },
          ],
        },
        permission_suggestions: [{ type: 'addRules', rules: [{ toolName: 'AskUserQuestion' }] }],
      },
    },
    state
  );
  assert.equal(evs.length, 1);
  assert.equal(evs[0].event, 'permission_request');
  assert.equal(evs[0].tool, 'AskUserQuestion');
  assert.equal(evs[0].parameters.questions.length, 1);
  assert.equal(state.pendingControlRequests.get('ask_1').permissionSuggestions.length, 1);
});

test('translateClaudeStreamObject parses rate_limit_event unifiedWindows for 5h/7d quota bars', () => {
  const state = createClaudeParserState();
  const evs = translateClaudeStreamObject(
    {
      type: 'rate_limit_event',
      rate_limit_info: {
        status: 'allowed',
        resetsAt: 1797627000,
        rateLimitType: 'five_hour',
        unifiedWindows: {
          five_hour: { utilization: 0.09, resetsAt: 1797627000 },
          seven_day: { utilization: 0.01, resetsAt: 1797699600 },
        },
      },
    },
    state,
    12345
  );
  assert.equal(evs.length, 1);
  assert.equal(evs[0].event, 'claude_rate_limit');
  assert.equal(evs[0].rateLimit.fiveHour.utilization, 0.09);
  assert.equal(evs[0].rateLimit.fiveHour.resetsAt, 1797627000);
  assert.equal(evs[0].rateLimit.sevenDay.utilization, 0.01);
  assert.equal(state.rateLimit.fiveHour.utilization, 0.09);
});

test('encodeClaudeProjectSlug and parseClaudeSessionMessages parse Claude JSONL history cleanly', () => {
  const { encodeClaudeProjectSlug, parseClaudeSessionMessages } = require('../out/claudeCodeBackend');
  assert.equal(
    encodeClaudeProjectSlug('c:\\projects\\thies\\dluc\\dluc_iot\\iot-docker'),
    'c--projects-thies-dluc-dluc-iot-iot-docker'
  );
  const sampleJsonl = [
    JSON.stringify({ type: 'queue-operation', operation: 'enqueue' }),
    JSON.stringify({
      type: 'user',
      isSidechain: false,
      timestamp: '2026-12-18T16:18:06.388Z',
      message: { role: 'user', content: [{ type: 'text', text: 'check go versions in iotds' }] },
    }),
    JSON.stringify({
      type: 'user',
      isSidechain: false,
      message: { role: 'user', content: [{ type: 'tool_result', tool_use_id: 't1', content: 'go 1.24' }] },
    }),
    JSON.stringify({
      type: 'assistant',
      isSidechain: false,
      message: { role: 'assistant', content: [{ type: 'text', text: 'Go 1.24 is installed.' }] },
    }),
  ].join('\n');

  const parsed = parseClaudeSessionMessages(sampleJsonl);
  assert.equal(parsed.title, 'check go versions in iotds');
  assert.equal(parsed.messages.length, 2);
  assert.equal(parsed.messages[0].role, 'user');
  assert.equal(parsed.messages[1].role, 'assistant');
  assert.equal(parsed.messages[1].content, 'Go 1.24 is installed.');
});

test('buildClaudeMcpConfigObject exports enabled mcp.yaml servers and expands .env placeholders', () => {
  const { buildClaudeMcpConfigObject } = require('../out/claudeCodeBackend');
  const out = buildClaudeMcpConfigObject(
    [
      {
        name: 'github',
        command: 'npx -y @modelcontextprotocol/server-github',
        args: [],
        env: { GITHUB_TOKEN: '${GH_TOK}' },
        enabled: true,
      },
      {
        name: 'disabled_srv',
        command: 'node',
        args: ['srv.js'],
        enabled: false,
      },
    ],
    { GH_TOK: 'secret_123' }
  );

  assert.deepEqual(Object.keys(out.mcpServers), ['github']);
  assert.equal(out.mcpServers.github.command, 'npx');
  assert.deepEqual(out.mcpServers.github.args, ['-y', '@modelcontextprotocol/server-github']);
  assert.equal(out.mcpServers.github.env.GITHUB_TOKEN, 'secret_123');
});

test('translateClaudeStreamObject tracks system task_started, task_progress, task_notification and deduplicates XML', () => {
  const state = createClaudeParserState();

  const startedEvs = translateClaudeStreamObject(
    {
      type: 'system',
      subtype: 'task_started',
      task_id: 'bg-42',
      task_type: 'local_bash',
      description: 'Upgrade Go services in iotvl',
    },
    state,
    1000
  );
  assert.equal(startedEvs.length, 1);
  assert.equal(startedEvs[0].event, 'background_task_started');
  assert.equal(startedEvs[0].taskId, 'bg-42');
  assert.equal(startedEvs[0].activeTasks.length, 1);
  assert.equal(state.activeBackgroundTasks.size, 1);

  const progEvs = translateClaudeStreamObject(
    {
      type: 'system',
      subtype: 'task_progress',
      task_id: 'bg-42',
      last_tool_name: 'Bash',
      summary: 'Building iotvl with Go 1.27.5',
    },
    state,
    2000
  );
  assert.equal(progEvs.length, 1);
  assert.equal(progEvs[0].event, 'background_task_progress');
  assert.equal(progEvs[0].lastToolName, 'Bash');
  assert.equal(progEvs[0].activeTasks[0].summary, 'Building iotvl with Go 1.27.5');

  const doneEvs = translateClaudeStreamObject(
    {
      type: 'system',
      subtype: 'task_notification',
      task_id: 'bg-42',
      status: 'completed',
      summary: 'All 6 Go services upgraded cleanly',
      output_file: 'C:\\temp\\bg-42.log',
    },
    state,
    3000
  );
  assert.equal(doneEvs.length, 1);
  assert.equal(doneEvs[0].event, 'background_task_done');
  assert.equal(doneEvs[0].status, 'completed');
  assert.equal(doneEvs[0].description, 'Upgrade Go services in iotvl');
  assert.equal(doneEvs[0].summary, 'All 6 Go services upgraded cleanly');
  assert.equal(doneEvs[0].outputFile, 'C:\\temp\\bg-42.log');
  assert.equal(doneEvs[0].remainingCount, 0);
  assert.equal(state.activeBackgroundTasks.size, 0);

  // Duplicate XML <task-notification> for same task_id is ignored
  const dupXmlEvs = translateClaudeStreamObject(
    {
      type: 'user',
      message: {
        role: 'user',
        content: '<task-notification><task-id>bg-42</task-id><status>completed</status><summary>dup</summary></task-notification>',
      },
    },
    state,
    3500
  );
  assert.equal(dupXmlEvs.length, 0);

  // Standalone XML <task-notification> for a new task_id emits background_task_done
  const xmlEvs = translateClaudeStreamObject(
    {
      type: 'user',
      message: {
        role: 'user',
        content: [
          {
            type: 'text',
            text: '<task-notification><task-id>bg-99</task-id><status>failed</status><summary>go test failed</summary><output-file>/tmp/bg-99.out</output-file></task-notification>',
          },
        ],
      },
    },
    state,
    4000
  );
  assert.equal(xmlEvs.length, 1);
  assert.equal(xmlEvs[0].event, 'background_task_done');
  assert.equal(xmlEvs[0].taskId, 'bg-99');
  assert.equal(xmlEvs[0].status, 'failed');
  assert.equal(xmlEvs[0].summary, 'go test failed');
  assert.equal(xmlEvs[0].outputFile, '/tmp/bg-99.out');
});

test('buildClaudeSpawnSpec quotes Windows .cmd paths with spaces and passes .exe / POSIX directly', () => {
  const winCmd = buildClaudeSpawnSpec(
    'C:\\Program Files\\nodejs\\claude.cmd',
    ['-p', '--add-dir', 'C:\\My Projects\\app'],
    'win32',
    'C:\\Windows\\System32\\cmd.exe'
  );
  assert.equal(winCmd.command, 'C:\\Windows\\System32\\cmd.exe');
  assert.equal(winCmd.windowsVerbatimArguments, true);
  assert.deepEqual(winCmd.args, [
    '/d',
    '/s',
    '/c',
    '""C:\\Program Files\\nodejs\\claude.cmd" -p --add-dir "C:\\My Projects\\app""',
  ]);

  const winExe = buildClaudeSpawnSpec(
    'C:\\Program Files\\Claude\\claude.exe',
    ['-p'],
    'win32'
  );
  assert.equal(winExe.command, 'C:\\Program Files\\Claude\\claude.exe');
  assert.equal(winExe.windowsVerbatimArguments, undefined);
  assert.deepEqual(winExe.args, ['-p']);

  const posix = buildClaudeSpawnSpec('/usr/local/bin/claude', ['-p'], 'linux');
  assert.equal(posix.command, '/usr/local/bin/claude');
  assert.deepEqual(posix.args, ['-p']);
});

test('resolveClaudeExecutableCandidate resolves directories to binaries and never returns a directory', () => {
  const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'tealkit claude dir test '));
  try {
    const emptyDir = path.join(tmpRoot, 'empty folder');
    fs.mkdirSync(emptyDir, { recursive: true });
    const emptyRes = resolveClaudeExecutableCandidate(emptyDir, 'win32');
    assert.equal(emptyRes.executable, null);
    assert.equal(emptyRes.isDirectoryWithoutBinary, true);

    const nvmDir = path.join(tmpRoot, 'nvm v26.12.1');
    fs.mkdirSync(nvmDir, { recursive: true });
    const cmdFile = path.join(nvmDir, 'claude.cmd');
    fs.writeFileSync(cmdFile, '@echo off\r\necho claude-test-ok %*\r\n', 'utf8');

    // Directory path resolves cleanly to claude.cmd
    const dirRes = resolveClaudeExecutableCandidate(nvmDir, 'win32');
    assert.equal(dirRes.executable, cmdFile);
    assert.equal(dirRes.isDirectoryWithoutBinary, false);

    // Quoted path strips quotes and resolves cleanly
    const quotedRes = resolveClaudeExecutableCandidate(`"${cmdFile}"`, 'win32');
    assert.equal(quotedRes.executable, cmdFile);

    // When claude.exe also exists in the same folder, it takes priority over claude.cmd
    const exeFile = path.join(nvmDir, 'claude.exe');
    fs.writeFileSync(exeFile, 'stub', 'utf8');
    const exeRes = resolveClaudeExecutableCandidate(nvmDir, 'win32');
    assert.equal(exeRes.executable, exeFile);
  } finally {
    fs.rmSync(tmpRoot, { recursive: true, force: true });
  }
});

test('buildClaudeSpawnSpec actually executes a .cmd file inside a directory with spaces on Windows', async () => {
  if (process.platform !== 'win32') return;
  const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'tealkit Program Files test '));
  try {
    const cmdFile = path.join(tmpRoot, 'claude.cmd');
    fs.writeFileSync(cmdFile, '@echo off\r\necho CLAUDE_SPACE_OK %*\r\n', 'utf8');

    const spec = buildClaudeSpawnSpec(cmdFile, ['--version', '--add-dir', 'C:\\My Folder\\sub']);
    const output = await new Promise((resolve, reject) => {
      const child = cp.spawn(spec.command, spec.args, {
        shell: false,
        windowsVerbatimArguments: spec.windowsVerbatimArguments,
        stdio: ['ignore', 'pipe', 'pipe'],
      });
      let out = '';
      let err = '';
      child.stdout.on('data', (d) => { out += d.toString(); });
      child.stderr.on('data', (d) => { err += d.toString(); });
      child.on('error', reject);
      child.on('close', (code) => {
        if (code !== 0) reject(new Error(`exit ${code}: ${err}`));
        else resolve(out.trim());
      });
    });

    assert.match(output, /CLAUDE_SPACE_OK/);
    assert.match(output, /--version/);
    assert.match(output, /C:\\My Folder\\sub/);
  } finally {
    fs.rmSync(tmpRoot, { recursive: true, force: true });
  }
});

test('respondPermission never emits updatedPermissions for AskUserQuestion even with always=true', () => {
  const backend = new ClaudeCodeBackend({}, () => {});
  const written = [];
  backend.writeStdin = (payload) => written.push(payload);
  backend.state.pendingControlRequests.set('ask_99', {
    toolName: 'AskUserQuestion',
    input: { questions: [{ question: 'Pick one?' }] },
    permissionSuggestions: [{ type: 'addRules', rules: [{ toolName: 'AskUserQuestion' }] }],
  });

  backend.respondPermission('ask_99', true, true, {
    questions: [{ question: 'Pick one?' }],
    answers: { 'Pick one?': 'Option A' },
  });

  assert.equal(written.length, 1);
  const body = written[0].response.response;
  assert.equal(body.behavior, 'allow');
  assert.deepEqual(body.updatedInput.answers, { 'Pick one?': 'Option A' });
  assert.equal(body.updatedPermissions, undefined);
});

test('steerPrompt injects mid-turn user message without resetting turn state or emitting duplicate start', () => {
  const backend = new ClaudeCodeBackend({}, () => {});
  const written = [];
  const events = [];
  backend.proc = {};
  backend.isRunning = true;
  backend.state.isTurnActive = true;
  backend.writeStdin = (payload) => written.push(payload);
  backend.on('rpc_event', (ev) => events.push(ev));

  const steered = backend.steerPrompt('Actually skip tests and run lint first', {
    contextFiles: ['src/app.ts'],
  });

  assert.equal(steered, true);
  assert.equal(written.length, 1);
  assert.equal(written[0].type, 'user');
  assert.match(written[0].message.content[0].text, /@src\/app\.ts/);
  assert.match(written[0].message.content[0].text, /Actually skip tests/);
  assert.equal(events.some((e) => e.event === 'start'), false);
  assert.equal(events.some((e) => e.event === 'steer_injected'), true);
});
