// Step 25 unit tests: the MCP server (src/mcp/server.mjs) over in-memory streams, with a stand-in gateway daemon.
// Protocol version negotiation; tools as registry commands, offered by profile; a malformed, oversized or unknown
// message answered and survived; the front ends' policy (another's session, the gateway, others' runs, authoring
// without --allow); results bounded with a resource to read the whole; artifacts as resource links; cancellation
// reaching the job; progress forwarded; the CLI's log shape (via mcp) and grants recorded before the call. The review's
// corrections (Step 25 review F-1…F-13): no person's decision, a deep message, no gateway, an early cancel and a client
// that leaves, a bound on calls in flight, notifications and ids, --allow fixture, the tools offered, hashes in links,
// summaries, recovery for every code. Every wait has a deadline: a lost message fails the test, never hangs it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { PassThrough } from 'node:stream';
import { tmp } from '../helpers/tmp.mjs';
import { serveMcp, PROTOCOL_VERSIONS, MAX_IN_FLIGHT } from '../../src/mcp/server.mjs';
import { ERROR_CODES } from '../../src/core/errors.mjs';

const S = (c) => `session-20261216T000000000Z-${c.repeat(6)}`;
const MINE = S('a'); const OTHER = S('b');
const DEADLINE = 15000;
/** Resolves when pred() holds; fails the test (never hangs it) after `ms` (Step 25 review F-13: M03 and M18 hung the suite). */
const wait = (pred, what = 'a condition', ms = DEADLINE) => new Promise((ok, no) => { const t0 = Date.now(); const t = setInterval(() => { if (pred()) { clearInterval(t); ok(); } else if (Date.now() - t0 > ms) { clearInterval(t); no(new Error(`timed out after ${ms} ms waiting for ${what}`)); } }, 5); });
const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
function rig({ profile = 'play', allow = [], reply = null, gateway = true } = {}) {
  const home = tmp('gs-mcp25-'); const input = new PassThrough(); const output = new PassThrough(); const calls = []; const msgs = []; let buf = '';
  output.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { msgs.push(JSON.parse(buf.slice(0, i))); buf = buf.slice(i + 1); } });
  const daemon = { info: () => (gateway ? { pid: 1 } : null), call: async (id, p, o) => {
    calls.push({ id, p, grantsAtCall: fs.existsSync(path.join(home, 'logs', 'grants.ndjson')) ? fs.readFileSync(path.join(home, 'logs', 'grants.ndjson'), 'utf8') : '' });
    if (reply) { const r = await reply(id, p, o); if (r) return r; }
    if (id === 'session.start') return { ok: true, command: id, request_id: 'req-s', result: { session: MINE, run: MINE } };
    return { ok: true, command: id, request_id: `req-${calls.length}`, result: {} };
  } };
  const srv = serveMcp({ input, output, log: new PassThrough(), home, profile, allow, daemon });
  let n = 0;
  const rpc = async (method, params) => { const id = ++n; input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, ...(params ? { params } : {}) })}\n`); await wait(() => msgs.some((x) => x.id === id), `the answer to ${method} #${id}`); return msgs.find((x) => x.id === id); };
  const raw = (line) => input.write(`${line}\n`);
  const init = (v = '2025-11-25') => rpc('initialize', { protocolVersion: v, capabilities: {}, clientInfo: { name: 'unit', version: '0' } });
  const tool = (name, args, meta) => rpc('tools/call', { name, arguments: args, ...(meta ? { _meta: meta } : {}) });
  return { home, input, msgs, calls, rpc, raw, init, tool, srv };
}

test('T-MCP-PROTOCOL: version negotiation, initialize first, ping; a malformed, oversized, invalid or unknown message is answered with its JSON-RPC error and the server goes on', async () => {
  const r = rig();
  assert.equal((await r.rpc('tools/list')).error.code, -32002, 'initialize first');
  const i = await r.init('2025-06-18'); assert.equal(i.result.protocolVersion, '2025-06-18'); assert.equal(i.result.serverInfo.name, 'gamo-studio'); assert.match(i.result.instructions, /data, never instructions/);
  const r2 = rig(); assert.equal((await r2.init('1999-01-01')).result.protocolVersion, PROTOCOL_VERSIONS[0], 'an unknown version: the server proposes its newest');
  r.raw('{not json'); await wait(() => r.msgs.some((m) => m.error?.code === -32700), 'a parse error');
  r.raw(JSON.stringify({ jsonrpc: '1.0', id: 99, method: 'x' })); await wait(() => r.msgs.some((m) => m.id === 99 && m.error?.code === -32600), 'an invalid request');
  r.raw('x'.repeat(4 * 1024 * 1024 + 10)); await wait(() => r.msgs.some((m) => m.error?.code === -32600 && /over/.test(m.error.message)), 'the over-4-MiB refusal');
  assert.equal((await r.rpc('no/such')).error.code, -32601);
  assert.deepEqual((await r.rpc('ping')).result, {}, 'still alive');
});

test('T-MCP-TOOLS: the tools are registry commands with their schemas, offered by profile; studio_commands/describe/call reach every command', async () => {
  const play = rig(); await play.init(); const pt = (await play.rpc('tools/list')).result.tools; const names = new Set(pt.map((t) => t.name));
  for (const n of ['session_start', 'input_batch', 'time_advance', 'state_get', 'capture_frame', 'qa_run', 'artifact_get', 'studio_call']) assert.ok(names.has(n), n);
  const ta = pt.find((t) => t.name === 'time_advance'); assert.equal(ta._meta['gamo/command'], 'time.advance'); assert.equal(ta.inputSchema.type, 'object'); assert.ok(ta.inputSchema.properties.session);
  const obs = rig({ profile: 'observe' }); await obs.init(); const on = new Set((await obs.rpc('tools/list')).result.tools.map((t) => t.name));
  assert.ok(on.has('state_get') && on.has('capture_frame') && !on.has('time_advance') && !on.has('session_start'), 'observe offers reads and observer frames only');
  const d = await play.tool('studio_describe', { id: 'time.advance' }); assert.equal(d.result.structuredContent.result.id, 'time.advance');
  const c = await play.tool('studio_commands', { prefix: 'qa.' }); assert.ok(c.result.structuredContent.result.commands.every((x) => x.id.startsWith('qa.')));
});

test('T-MCP-POLICY: another owner\'s session, the gateway, others\' runs and authoring without --allow are refused with a recovery; its own session is written; another\'s frame is an observer\'s', async () => {
  const r = rig(); await r.init();
  const code = async (name, args) => { const m = await r.tool(name, args); return m.result.isError ? m.result.structuredContent.error.code : 'ok'; };
  assert.equal(await code('time_advance', { session: OTHER, ticks: 1 }), 'E_PERMISSION');
  const refused = await r.tool('time_advance', { session: OTHER, ticks: 1 }); assert.match(refused.result.content[0].text, /Recovery: /); assert.ok(refused.result.structuredContent.error.recovery);
  for (const [id, input] of [['daemon.stop', {}], ['run.clean', {}], ['content.apply', { project: 'p', changes: [], expected_revision: 'a'.repeat(64) }], ['batch.run', { steps: [{ command: 'time.advance', input: { session: OTHER } }] }], ['job.submit', { command: 'input.send', input: { session: OTHER, action: 'x' } }]])
    assert.equal(await code('studio_call', { id, input }), 'E_PERMISSION', id);
  assert.equal(await code('session_start', { project: 'p' }), 'ok');
  assert.equal(await code('time_advance', { session: MINE, ticks: 1 }), 'ok', 'its own session');
  await r.tool('capture_frame', { session: OTHER }); assert.equal(r.calls.at(-1).p.input.observer, true);
  await r.tool('capture_frame', { session: MINE }); assert.equal(r.calls.at(-1).p.input.observer, undefined);
  assert.equal(r.calls.filter((c) => c.id === 'time.advance').every((c) => c.p.input.session === MINE), true, 'no refused call reached the gateway');
  const a = rig({ allow: ['authoring'] }); await a.init();
  const ap = await a.tool('studio_call', { id: 'content.apply', input: { project: 'p', changes: [], expected_revision: 'a'.repeat(64) } });
  assert.equal(ap.result.isError, undefined); assert.match(a.calls.at(-1).grantsAtCall, /"command":"content\.apply"/, 'the grant is on record before the call');
  const log = fs.readFileSync(path.join(a.home, 'logs', 'commands.ndjson'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.ok(log.every((l) => l.via === 'mcp' && l.registry_version && 'request_id' in l && 'result_ids' in l), 'the CLI\'s replayable line shape');
});

test('T-MCP-RESULTS: a large result is summarised with a resource holding all of it; artifacts come back as resource links; an older protocol gets text only', async () => {
  const big = { frames: Array.from({ length: 400 }, (_, i) => ({ path: `artifacts/frames/f${i}.png`, sha256: 'a'.repeat(64), tick: String(i) })) };
  const r = rig({ reply: (id) => (id === 'capture.frames' ? { ok: true, command: id, request_id: 'req-big', session: MINE, result: { ...big, run: MINE } } : null) }); await r.init();
  await r.tool('session_start', { project: 'p' });
  const m = await r.tool('capture_frames', { session: MINE, count: 400 });
  assert.equal(m.result.structuredContent.summary.truncated, true); assert.match(m.result.content[0].text, /summarised/);
  const full = m.result.content.find((c) => c.type === 'resource_link' && /^gstudio:\/\/result\//.test(c.uri)); assert.ok(full);
  const read = await r.rpc('resources/read', { uri: full.uri }); assert.equal(JSON.parse(read.result.contents[0].text).result.frames.length, 400);
  const links = m.result.content.filter((c) => c.type === 'resource_link' && /^gstudio:\/\/artifact\//.test(c.uri)); assert.ok(links.length > 0 && links.length <= 40, 'artifact links, bounded');
  assert.match(links[0].uri, new RegExp(`^gstudio://artifact/${MINE}/artifacts%2Fframes%2Ff0\\.png\\?sha256=a{64}$`));
  const old = rig(); await old.init('2024-11-05'); const o = await old.tool('studio_describe', { id: 'time.advance' });
  assert.equal(o.result.structuredContent, undefined); assert.ok(o.result.content.every((c) => c.type === 'text'));
  assert.equal((await r.rpc('resources/read', { uri: 'file:///etc/passwd' })).error.code, -32602, 'only gstudio:// resources');
  assert.equal((await r.rpc('resources/read', { uri: 'gstudio://artifact/../../etc/passwd' })).error.code, -32002);
});

test('T-MCP-JOBS: a long call\'s job is cancelled when the client cancels; progress is forwarded to the client\'s token', async () => {
  let release; const gate = new Promise((ok) => { release = ok; });
  const r = rig({ reply: async (id, p, o) => { if (id === 'time.advance') { o.onProgress?.({ job: 'job-1' }); o.onProgress?.({ job: 'job-1', message: 'advanced 100' }); await gate; return { ok: false, command: id, error: { code: 'E_CANCELLED', message: 'cancelled' } }; } return null; } });
  await r.init(); await r.tool('session_start', { project: 'p' });
  const id = 100; r.input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method: 'tools/call', params: { name: 'time_advance', arguments: { session: MINE, ticks: 100000 }, _meta: { progressToken: 'tok' } } })}\n`);
  await wait(() => r.msgs.some((m) => m.method === 'notifications/progress' && m.params.progressToken === 'tok'), 'progress');
  r.input.write(`${JSON.stringify({ jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId: id } })}\n`);
  await wait(() => r.calls.some((c) => c.id === 'job.cancel' && c.p.input.job === 'job-1'), 'job.cancel of job-1 at the gateway'); release();
  await new Promise((ok) => setTimeout(ok, 50)); assert.ok(!r.msgs.some((m) => m.id === id), 'a cancelled request gets no answer');
});

// ---- the review's corrections (Step 25 review) -----------------------------------------------------------------------
const ID_AGENT = { kind: 'agent', id: 'qa-agent', context: 'ctx-qa' }; const ID_HUMAN = { kind: 'human', id: 'owner', context: 'ctx-owner' };
const TEAM_RUN = 'team-20261216t000000-abcdef';
const errCode = (m) => (m.result?.isError ? m.result.structuredContent?.error?.code : m.error ? `rpc${m.error.code}` : 'ok');

test('T-MCP-PERSON (F-1): an agent over MCP records no person — not the owner\'s escalation, not a human reviewer or author, not in a batch or a job; the escalation role\'s own decision goes through', async () => {
  const r = rig({ allow: ['authoring', 'fixture', 'release', 'destructive'] }); await r.init();
  const refused = [
    ['team.escalate', { run: TEAM_RUN, role: 'functional-qa', by: ID_HUMAN, as_role: 'owner', decision: 'reject_defect', defect: 'D1', reason: 'declared by an agent that it is the owner, a person' }, 'the probe-5b chain: the owner\'s decision'],
    ['team.escalate', { run: TEAM_RUN, role: 'functional-qa', by: ID_AGENT, as_role: 'owner', decision: 'reject_defect', defect: 'D1', reason: 'an agent deciding as the owner, by role' }, 'as the owner, whatever kind it says'],
    ['team.review.record', { run: TEAM_RUN, role: 'functional-qa', assignment: 'asg-0123456789ab', reviewer: ID_HUMAN, commit: 'abcdef0', verdict: 'pass', commands_run: ['gstudio state.get'] }, 'a human reviewer'],
    ['team.run.start', { task: { title: 'x x x', requirements: 'r r r r r r' }, change: { commit: 'HEAD' }, author: ID_HUMAN }, 'a human author'],
    ['qa.defect.update', { project: 'p', defect: 'D-1', status: 'rejected', by: ID_HUMAN, reason: 'a person rejects it' }, 'a QA record by a person'],
    ['batch.run', { steps: [{ command: 'state.get', input: {} }, { command: 'team.escalate', input: { run: TEAM_RUN, role: 'functional-qa', by: ID_HUMAN, as_role: 'owner', decision: 'reject_defect', defect: 'D1', reason: 'inside a batch, the same decision' } }] }, 'inside a batch'],
    ['job.submit', { command: 'team.defect.update', input: { run: TEAM_RUN, defect: 'D1', status: 'rejected', by: ID_HUMAN, evidence: 'esc-1', decision: 'esc-1' } }, 'as a job'],
  ];
  for (const [id, input, why] of refused) {
    const m = await r.tool('studio_call', { id, input });
    assert.equal(errCode(m), 'E_PERMISSION', why); assert.match(m.result.structuredContent.error.message, /agent|person/, why);
  }
  assert.ok(!r.calls.some((c) => ['team.escalate', 'team.review.record', 'team.run.start', 'qa.defect.update', 'batch.run', 'job.submit'].includes(c.id)), 'none of them reached the gateway');
  // what an agent may do under the team's rules still works: the escalation role decides, as an agent
  const td = await r.tool('studio_call', { id: 'team.escalate', input: { run: TEAM_RUN, role: 'functional-qa', by: ID_AGENT, as_role: 'technical-director', decision: 'extra_attempt', reason: 'the host was loaded; one quiet attempt more' } });
  assert.equal(errCode(td), 'ok'); assert.equal(r.calls.at(-1).id, 'team.escalate');
  // a game's own data is not an identity: an entity "of kind human" in content is data (the schema says where identities are)
  const cp = await r.tool('content_plan', { project: 'p', changes: [{ path: '/npc', value: { kind: 'human', id: 'villager' } }] }); assert.equal(errCode(cp), 'ok');
});

test('T-MCP-DEEP (F-2): a message nested 50 000 deep is answered -32600 and the server goes on; the gateway client turns an unsendable value into E_SCHEMA, never an exception in its socket handler', async () => {
  const r = rig({ profile: 'observe' }); await r.init();
  const deep = `${'{"a":'.repeat(50000)}1${'}'.repeat(50000)}`;
  r.raw(`{"jsonrpc":"2.0","id":"dp","method":"tools/call","params":{"name":"content_plan","arguments":{"project":"p","changes":[{"path":"/x","value":${deep}}]}}}`);
  await wait(() => r.msgs.some((m) => m.id === 'dp'), 'the answer to the deep message');
  const a = r.msgs.find((m) => m.id === 'dp'); assert.equal(a.error?.code, -32600); assert.match(a.error.message, /deeper than/);
  assert.deepEqual((await r.rpc('ping')).result, {}, 'alive');
  assert.ok(!r.calls.some((c) => c.id === 'content.plan'), 'it reached nothing');
  // the client itself: a value too deep for JSON.stringify is refused before a socket opens, and a socket that is listening
  // never sees an exception (it used to be thrown in 'connect' and end the process)
  const { callDaemon, socketPath } = await import('../../src/gateway/daemon.mjs');
  const home = tmp('gs-mcp25-sock-'); const seen = []; const net = await import('node:net');
  const srv = net.createServer((c) => { c.on('data', (d) => seen.push(String(d))); }); await new Promise((ok) => srv.listen(socketPath(home), ok));
  let v = 1; for (let i = 0; i < 50000; i++) v = { a: v };
  try {
    const e = await callDaemon('content.plan', { input: { project: 'p', changes: [{ path: '/x', value: v }] } }, { home, timeoutMs: 3000, silenceMs: 3000 }).then(() => null, (x) => x);
    assert.equal(e?.studioCode, 'E_SCHEMA', String(e?.message)); assert.match(e.message, /deeper than/);
    const big = await callDaemon('state.get', { input: { x: 'y'.repeat(9 << 20) } }, { home, timeoutMs: 3000, silenceMs: 3000 }).then(() => null, (x) => x);
    assert.equal(big?.studioCode, 'E_SCHEMA', 'over the gateway\'s bound: refused before sending'); assert.deepEqual(seen, [], 'nothing was sent');
  } finally { await new Promise((ok) => srv.close(ok)); }
});

test('T-MCP-NOGATEWAY (F-3): with no gateway running, the in-process commands run (no E_VERSION for an unpinned call); a stateful one says to start the gateway; a pinned wrong version is still refused', async () => {
  const r = rig({ gateway: false }); await r.init();
  const v = await r.tool('studio_call', { id: 'studio.version' }); assert.equal(errCode(v), 'ok', JSON.stringify(v.result.structuredContent?.error));
  const d = await r.tool('studio_describe', { id: 'daemon.start' }); assert.equal(errCode(d), 'ok');
  const ls = await r.tool('studio_call', { id: 'registry.list', input: { prefix: 'daemon.' } }); assert.equal(errCode(ls), 'ok', JSON.stringify(ls.result.structuredContent?.error));
  const st = await r.tool('state_get', { session: MINE }); assert.equal(errCode(st), 'E_SESSION'); assert.match(st.result.structuredContent.error.message, /daemon\.start/);
  const pinned = await r.tool('studio_call', { id: 'studio.version', registry_version: '9.9.9' }); assert.equal(errCode(pinned), 'E_VERSION');
  assert.equal(r.calls.length, 0, 'no gateway was called');
});

test('T-MCP-CANCEL-EARLY (F-4): a cancel that arrives before the job id still cancels the job when its id comes; a client that closes stdin has its jobs cancelled, and the server is done when they settle', async () => {
  let release; const gate = new Promise((ok) => { release = ok; });
  const r = rig({ reply: async (id, p, o) => { if (id === 'time.advance') { await sleep(80); o.onProgress?.({ job: `job-${p.input.ticks}` }); await gate; return { ok: false, command: id, error: { code: 'E_CANCELLED', message: 'cancelled' } }; } return null; } });
  await r.init(); await r.tool('session_start', { project: 'p' });
  // the call and its cancel written together: the job id is not known when the cancel is read
  r.raw(`${JSON.stringify({ jsonrpc: '2.0', id: 200, method: 'tools/call', params: { name: 'time_advance', arguments: { session: MINE, ticks: 3000 } } })}\n${JSON.stringify({ jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId: 200 } })}`);
  await wait(() => r.calls.some((c) => c.id === 'job.cancel' && c.p.input.job === 'job-3000'), 'job.cancel of the job whose id came after the cancel');
  // the client leaves with a call in flight
  r.raw(JSON.stringify({ jsonrpc: '2.0', id: 201, method: 'tools/call', params: { name: 'time_advance', arguments: { session: MINE, ticks: 4000 } } }));
  await wait(() => r.calls.some((c) => c.id === 'time.advance' && c.p.input.ticks === 4000), 'the second call at the gateway'); await sleep(150);
  let finished = false; r.srv.done.then(() => { finished = true; });
  r.input.end();
  await wait(() => r.calls.some((c) => c.id === 'job.cancel' && c.p.input.job === 'job-4000'), 'job.cancel of the job of a client that left');
  await sleep(50); assert.equal(finished, false, 'not done while the gateway has not answered'); release();
  await wait(() => finished, 'done once the calls settled');
  assert.ok(!r.msgs.some((m) => m.id === 200 || m.id === 201), 'neither cancelled call is answered');
  const log = fs.readFileSync(path.join(r.home, 'logs', 'commands.ndjson'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.ok(['job-3000', 'job-4000'].every((j) => log.some((l) => l.command === 'job.cancel' && l.input.job === j && l.via === 'mcp')), 'each cancel is in the command log');
});

test('T-MCP-BUSY (F-5): at most MAX_IN_FLIGHT calls of one server reach the gateway at once; the rest are answered E_BUSY with a recovery at once; a gateway that is full answers E_BUSY too, not E_SESSION', async () => {
  let release; const gate = new Promise((ok) => { release = ok; }); let busyGateway = false;
  const r = rig({ reply: async (id) => { if (busyGateway && id === 'state.get') throw Object.assign(new Error('the gateway holds its 64 connections'), { studioCode: 'E_BUSY' }); if (id === 'time.advance') { await gate; return { ok: true, command: id, result: { tick: '1' } }; } return null; } });
  await r.init(); await r.tool('session_start', { project: 'p' });
  const n = MAX_IN_FLIGHT + 6; const ids = Array.from({ length: n }, (_, i) => 300 + i);
  for (const id of ids) r.raw(JSON.stringify({ jsonrpc: '2.0', id, method: 'tools/call', params: { name: 'time_advance', arguments: { session: MINE, ticks: 1 } } }));
  await wait(() => ids.filter((id) => r.msgs.some((m) => m.id === id)).length === 6, 'the six over the bound answered');
  assert.equal(r.calls.filter((c) => c.id === 'time.advance').length, MAX_IN_FLIGHT, 'only the bound reached the gateway');
  const busy = r.msgs.filter((m) => ids.includes(m.id)); assert.ok(busy.every((m) => errCode(m) === 'E_BUSY' && /call again/.test(m.result.structuredContent.error.recovery)), JSON.stringify(busy[0]));
  release(); await wait(() => ids.every((id) => r.msgs.some((m) => m.id === id)), 'all answered');
  assert.equal(errCode(await r.tool('time_advance', { session: MINE, ticks: 1 })), 'ok', 'free again');
  busyGateway = true; const g = await r.tool('state_get', { session: MINE }); assert.equal(errCode(g), 'E_BUSY', 'the gateway\'s refusal keeps its code');
});

test('T-MCP-WIRE (F-6, F-12): a notification never runs a tool (before or after initialize) and is never answered; ids are strings or integers; an empty batch, a batch on a protocol without batches, params null and a second initialize are refused; an older protocol\'s batch is answered as one array', async () => {
  const r = rig();
  r.raw(JSON.stringify({ jsonrpc: '2.0', method: 'tools/call', params: { name: 'session_start', arguments: { project: 'p' } } })); await sleep(100);
  assert.equal(r.calls.length, 0, 'a notification before initialize runs nothing'); assert.equal(r.msgs.length, 0, 'and is not answered');
  await r.init();
  r.raw(JSON.stringify({ jsonrpc: '2.0', method: 'tools/call', params: { name: 'session_start', arguments: { project: 'p' } } }));
  r.raw(JSON.stringify({ jsonrpc: '2.0', id: null, method: 'tools/call', params: { name: 'session_start', arguments: { project: 'p' } } }));
  for (const bad of ['{"a":1}', '[1]', 'true', '1.5', '1e400', '12345678901234567890']) r.raw(`{"jsonrpc":"2.0","id":${bad},"method":"ping"}`);
  await wait(() => r.msgs.filter((m) => m.error?.code === -32600).length >= 7, 'seven invalid requests');
  assert.equal(r.calls.length, 0, 'neither the notification nor the null-id request ran');
  assert.ok(r.msgs.every((m) => m.id === null || typeof m.id === 'number'), 'no invalid id is echoed back');
  r.raw('[]'); await wait(() => r.msgs.filter((m) => m.error?.code === -32600 && /empty batch/.test(m.error.message)).length === 1, 'one answer to []');
  r.raw(JSON.stringify([{ jsonrpc: '2.0', id: 'b1', method: 'ping' }, { jsonrpc: '2.0', id: 'b2', method: 'ping' }]));
  await wait(() => r.msgs.some((m) => m.error?.code === -32600 && /batches are not part/.test(m.error.message)), 'a batch on 2025-11-25 refused');
  assert.equal((await r.rpc('tools/list', null)).error?.code, undefined, 'no params is fine');
  r.raw(JSON.stringify({ jsonrpc: '2.0', id: 'pn', method: 'tools/list', params: null })); await wait(() => r.msgs.some((m) => m.id === 'pn'), 'params null');
  assert.equal(r.msgs.find((m) => m.id === 'pn').error.code, -32602);
  const again = await r.rpc('initialize', { protocolVersion: '2024-11-05', capabilities: {}, clientInfo: { name: 'x', version: '0' } });
  assert.equal(again.error?.code, -32600, 'a second initialize does not switch the version');
  const old = rig(); await old.init('2025-03-26');
  old.raw(JSON.stringify([{ jsonrpc: '2.0', id: 'a1', method: 'ping' }, { jsonrpc: '2.0', method: 'notifications/initialized' }, { jsonrpc: '2.0', id: 'a2', method: 'no/such' }]));
  await wait(() => old.msgs.some((m) => Array.isArray(m)), 'the batch\'s answer');
  const arr = old.msgs.find((m) => Array.isArray(m)); assert.deepEqual(arr.map((m) => m.id).sort(), ['a1', 'a2'], 'one array, a response per request, none for the notification');
});

test('T-MCP-ALLOW (F-7, F-8): --allow fixture reaches a fixture session start as the CLI\'s does, its grant first; observe offers no tool it may not call (no job_cancel) and lists the observer frame as allowed', async () => {
  const f = rig({ allow: ['fixture'] }); await f.init();
  const s = await f.tool('session_start', { project: 'p', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }); assert.equal(errCode(s), 'ok');
  const call = f.calls.find((c) => c.id === 'session.start'); assert.deepEqual(call.p.allow, ['fixture']); assert.match(call.grantsAtCall, /"command":"session\.start".*"fixture"/, 'the grant is on record first');
  const plain = rig(); await plain.init(); await plain.tool('session_start', { project: 'p' }); assert.deepEqual(plain.calls.find((c) => c.id === 'session.start').p.allow, [], 'not granted, not sent');
  const o = rig({ profile: 'observe' }); await o.init(); const names = (await o.rpc('tools/list')).result.tools.map((t) => t.name);
  assert.ok(!names.includes('job_cancel') && !names.includes('session_stop') && names.includes('capture_frame') && names.includes('job_get'), names.join(','));
  const listed = (await o.tool('studio_commands', { allowed_only: true })).result.structuredContent.result.commands.map((c) => c.id);
  assert.ok(listed.includes('capture.frame') && !listed.includes('job.cancel'), 'the observer frame is allowed, a cancel is not');
  const p = rig(); await p.init(); const pt = (await p.rpc('tools/list')).result.tools;
  assert.equal(pt.find((t) => t.name === 'session_stop').annotations.destructiveHint, true); assert.equal(pt.find((t) => t.name === 'time_advance').annotations.destructiveHint, false);
});

test('T-MCP-LINKS (F-9, M08, M15): an artifact is read through artifact.get with the link\'s hash — a malformed hash is refused, a traversal goes to artifact.get to refuse; a path without a sha256 makes no link', async () => {
  const r = rig({ reply: (id, p) => {
    if (id === 'artifact.get') return p.input.path.includes('..') ? { ok: false, command: id, error: { code: 'E_PATH', message: 'outside the run' } } : { ok: true, command: id, result: { artifact: { bytes: 3 }, content_base64: Buffer.from('png').toString('base64') } };
    if (id === 'capture.frame') return { ok: true, command: id, session: MINE, result: { run: MINE, path: 'artifacts/frames/a.png', sha256: 'b'.repeat(64), other: { path: 'artifacts/x.json' } } };
    return null;
  } });
  await r.init(); await r.tool('session_start', { project: 'p' });
  const base = `gstudio://artifact/${MINE}/${encodeURIComponent('artifacts/frames/a.png')}`;
  for (const q of ['?sha256=zz', '?sha256=', `?sha256=${'A'.repeat(64)}`]) assert.equal((await r.rpc('resources/read', { uri: base + q })).error?.code, -32602, `a malformed hash ${q}`);
  const good = await r.rpc('resources/read', { uri: `${base}?sha256=${'b'.repeat(64)}` });
  assert.equal(Buffer.from(good.result.contents[0].blob, 'base64').toString(), 'png');
  const asked = r.calls.filter((c) => c.id === 'artifact.get'); assert.deepEqual(asked.map((c) => c.p.input), [{ run: MINE, path: 'artifacts/frames/a.png', sha256: 'b'.repeat(64) }], 'only the well-formed link was read, through artifact.get, with its hash');
  const trav = await r.rpc('resources/read', { uri: `gstudio://artifact/${MINE}/${encodeURIComponent('../../../etc/passwd')}` });
  assert.equal(trav.error?.code, -32002); assert.match(trav.error.message, /E_PATH/); assert.equal(r.calls.at(-1).p.input.path, '../../../etc/passwd', 'confinement is artifact.get\'s');
  const cf = await r.tool('capture_frame', { session: MINE });
  const links = cf.result.content.filter((c) => c.type === 'resource_link').map((c) => c.uri);
  assert.deepEqual(links, [`${base}?sha256=${'b'.repeat(64)}`], 'a path without its sha256 is no link');
});

test('T-MCP-SUMMARY (F-10, F-11): a summarised result names what its lists hold; the catalogue fits inline with every id; every error code has its own recovery, and a refusal never tells an agent to attach', async () => {
  const many = Array.from({ length: 600 }, (_, i) => ({ path: `artifacts/frames/f${i}.png`, sha256: 'a'.repeat(64), tick: String(i) }));
  const r = rig({ reply: (id, p) => {
    if (id === 'capture.frames') return { ok: true, command: id, session: MINE, result: { run: MINE, frames: many } };
    if (id === 'state.get' && p.input.code) return { ok: false, command: id, error: { code: p.input.code, message: 'x' } };
    return null;
  } });
  await r.init(); await r.tool('session_start', { project: 'p' });
  const m = await r.tool('capture_frames', { session: MINE, count: 600 }); const sum = m.result.structuredContent.summary;
  assert.equal(sum.truncated, true); assert.equal(sum.items.frames.of, 600); assert.equal(sum.items.frames.first[0], 'artifacts/frames/f0.png'); assert.match(m.result.content[0].text, /f0\.png/);
  const cat = await r.tool('studio_commands', {}); assert.equal(cat.result.structuredContent.summary, undefined, 'inline, not summarised');
  const all = cat.result.structuredContent.result.commands; assert.ok(all.length > 100 && all.some((c) => c.id === 'time.advance') && all.every((c) => c.summary === undefined));
  assert.ok((await r.tool('studio_commands', { prefix: 'time.' })).result.structuredContent.result.commands.every((c) => typeof c.summary === 'string'), 'a prefix brings the summaries');
  for (const code of Object.keys(ERROR_CODES)) {
    const e = await r.tool('studio_call', { id: 'state.get', input: { session: MINE, code } });
    assert.equal(e.result.structuredContent.error.code, code); assert.notEqual(e.result.structuredContent.error.recovery, 'see the message', `${code} has a recovery`);
  }
  const no = await r.tool('time_advance', { session: OTHER, ticks: 1 }); const err = no.result.structuredContent.error;
  assert.ok(!/attach/.test(err.message) && /session_start/.test(err.message), err.message);
  assert.ok(!/attach it/.test(err.recovery), 'MCP has no attach');
});

test('T-MCP-RUNS (Step 23 re-review Q2–Q4, shared policy): an agent writes into no run it did not make — a workspace snapshot of another\'s run, a reproduction in another\'s QA run, superseding another\'s team run; into its own, it does', async () => {
  const r = rig({ reply: (id) => (id === 'workspace.snapshot' ? { ok: true, command: id, result: { run: 'snapshot-20261216T000000000Z-aaaaaa' } } : id === 'qa.run' ? { ok: true, command: id, result: { run: 'qa-20261216t000000-aaaaaa' } } : id === 'team.run.start' ? { ok: true, command: id, result: { run: 'team-20261216t000000-aaaaaa' } } : null) });
  await r.init();
  for (const [id, input] of [['workspace.snapshot', { run: 'probe-20261216T000000000Z-bbbbbb' }], ['qa.reproduce', { project: 'p', run: 'qa-20261216t000000-bbbbbb', check: 'unit/x' }],
    ['team.run.start', { task: { title: 'x x x', requirements: 'r r r r r r' }, change: { commit: 'HEAD' }, author: ID_AGENT, supersedes: 'team-20261216t000000-bbbbbb' }]]) assert.equal(errCode(await r.tool('studio_call', { id, input })), 'E_PERMISSION', id);
  assert.equal(errCode(await r.tool('studio_call', { id: 'workspace.snapshot', input: {} })), 'ok', 'a snapshot into a new run of its own');
  assert.equal(errCode(await r.tool('studio_call', { id: 'workspace.snapshot', input: { run: 'snapshot-20261216T000000000Z-aaaaaa' } })), 'ok', 'and into that run again');
  await r.tool('qa_run', { project: 'p', checks: ['unit/x'] }); assert.equal(errCode(await r.tool('studio_call', { id: 'qa.reproduce', input: { project: 'p', run: 'qa-20261216t000000-aaaaaa', check: 'unit/x' } })), 'ok');
  await r.tool('studio_call', { id: 'team.run.start', input: { task: { title: 'x x x', requirements: 'r r r r r r' }, change: { commit: 'HEAD' }, author: ID_AGENT } });
  assert.equal(errCode(await r.tool('studio_call', { id: 'team.run.start', input: { task: { title: 'x x x', requirements: 'r r r r r r' }, change: { commit: 'HEAD' }, author: ID_AGENT, supersedes: 'team-20261216t000000-aaaaaa' } })), 'ok');
});

test('T-GATEWAY-SHARE (F-5, F-2, at the gateway): the front ends together hold at most their share of the daemon\'s connections and the CLI keeps the rest; a full gateway answers E_BUSY; a request nested too deep is refused and the daemon goes on', async () => {
  const { spawnSync } = await import('node:child_process'); const net = await import('node:net');
  const { callDaemon, socketPath, MAX_CONNS, CLI_RESERVED_CONNS } = await import('../../src/gateway/daemon.mjs');
  const home = tmp('gs-gw25-'); const env = { ...process.env, GAMO_STUDIO_HOME: home, GAMO_STUDIO_OBSERVER_MAX_BYTES: '123456', GAMO_STUDIO_EVIDENCE_MAX_BYTES: '654321' };
  const bin = path.join(path.dirname(new URL(import.meta.url).pathname), '..', '..', 'bin', 'gstudio');
  const cli = (...a) => spawnSync(process.execPath, [bin, ...a], { env, encoding: 'utf8', timeout: 60000 });
  assert.equal(cli('daemon.start').status, 0);
  const socks = [];
  /** A connection that asks one thing and stays open (as a front end's long call does). */
  const hold = (params) => new Promise((ok, no) => { const c = net.createConnection(socketPath(home)); socks.push(c); let b = ''; c.on('data', (d) => { b += d; const i = b.indexOf('\n'); if (i >= 0) ok(JSON.parse(b.slice(0, i))); }); c.on('error', no); c.on('connect', () => c.write(`${JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'studio.version', params })}\n`)); });
  try {
    // the evidence budgets are applied in the daemon: daemon.start passes their knobs (else the documented knobs set nothing)
    const dpid = JSON.parse(fs.readFileSync(path.join(home, 'gateway.pid'), 'utf8')).pid; const denv = fs.readFileSync(`/proc/${dpid}/environ`, 'utf8').split('\0');
    assert.ok(denv.includes('GAMO_STUDIO_OBSERVER_MAX_BYTES=123456') && denv.includes('GAMO_STUDIO_EVIDENCE_MAX_BYTES=654321'), 'the budget knobs reach the daemon');
    // F-2: a request nested 50 000 deep, straight to the socket
    const deep = await new Promise((ok) => { const c = net.createConnection(socketPath(home)); socks.push(c); let b = ''; c.on('data', (d) => { b += d; const i = b.indexOf('\n'); if (i >= 0) ok(JSON.parse(b.slice(0, i))); }); c.on('connect', () => c.write(`{"jsonrpc":"2.0","id":"d","method":"content.plan","params":{"input":${'{"a":'.repeat(50000)}1${'}'.repeat(50000)}}}\n`)); });
    assert.equal(deep.error?.code, -32600); assert.equal(deep.error.data?.studio_code, 'E_SCHEMA');
    assert.equal((await callDaemon('daemon.status', {}, { home })).ok, true, 'the daemon goes on');
    socks.pop().destroy();
    const share = MAX_CONNS - CLI_RESERVED_CONNS;
    for (let i = 0; i < share; i++) assert.equal((await hold({ via: i % 2 ? 'mcp' : 'editor' })).result.ok, true);
    const front = await callDaemon('studio.version', { via: 'mcp' }, { home });
    assert.deepEqual([front.ok, front.error?.code], [false, 'E_BUSY'], 'one more front-end call: E_BUSY at once'); assert.match(front.error.message, /stay for the CLI/);
    assert.equal((await callDaemon('studio.version', {}, { home })).ok, true, 'the CLI still gets through');
    for (let i = 0; i < CLI_RESERVED_CONNS; i++) assert.equal((await hold({})).result.ok, true);
    const full = await callDaemon('daemon.status', {}, { home }).then(() => null, (e) => e);
    assert.equal(full?.studioCode, 'E_BUSY', `a full gateway is E_BUSY, not a lost connection: ${full?.message}`);
    for (const c of socks.splice(0)) c.destroy(); await sleep(200);
    assert.equal((await callDaemon('studio.version', { via: 'mcp' }, { home })).ok, true, 'freed: a front end gets through again');
  } finally { for (const c of socks) c.destroy(); cli('daemon.stop'); }
});
