// Step 25 unit tests: the MCP server (src/mcp/server.mjs) over in-memory streams, with a stand-in gateway daemon.
// Protocol version negotiation; tools as registry commands, offered by profile; a malformed, oversized or unknown
// message answered and survived; the front ends' policy (another's session, the gateway, others' runs, authoring
// without --allow); results bounded with a resource to read the whole; artifacts as resource links; cancellation
// reaching the job; progress forwarded; the CLI's log shape (via mcp) and grants recorded before the call.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { PassThrough } from 'node:stream';
import { tmp } from '../helpers/tmp.mjs';
import { serveMcp, PROTOCOL_VERSIONS } from '../../src/mcp/server.mjs';

const S = (c) => `session-20261216T000000000Z-${c.repeat(6)}`;
const MINE = S('a'); const OTHER = S('b');
function rig({ profile = 'play', allow = [], reply = null } = {}) {
  const home = tmp('gs-mcp25-'); const input = new PassThrough(); const output = new PassThrough(); const calls = []; const msgs = []; let buf = '';
  output.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { msgs.push(JSON.parse(buf.slice(0, i))); buf = buf.slice(i + 1); } });
  const daemon = { info: () => ({ pid: 1 }), call: async (id, p, o) => {
    calls.push({ id, p, grantsAtCall: fs.existsSync(path.join(home, 'logs', 'grants.ndjson')) ? fs.readFileSync(path.join(home, 'logs', 'grants.ndjson'), 'utf8') : '' });
    if (reply) { const r = await reply(id, p, o); if (r) return r; }
    if (id === 'session.start') return { ok: true, command: id, request_id: 'req-s', result: { session: MINE, run: MINE } };
    return { ok: true, command: id, request_id: `req-${calls.length}`, result: {} };
  } };
  const srv = serveMcp({ input, output, log: new PassThrough(), home, profile, allow, daemon });
  let n = 0;
  const rpc = (method, params) => new Promise((ok) => { const id = ++n; const t = setInterval(() => { const m = msgs.find((x) => x.id === id); if (m) { clearInterval(t); ok(m); } }, 5); input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, ...(params ? { params } : {}) })}\n`); });
  const raw = (line) => input.write(`${line}\n`);
  const init = (v = '2025-11-25') => rpc('initialize', { protocolVersion: v, capabilities: {}, clientInfo: { name: 'unit', version: '0' } });
  const tool = (name, args, meta) => rpc('tools/call', { name, arguments: args, ...(meta ? { _meta: meta } : {}) });
  return { home, input, msgs, calls, rpc, raw, init, tool, srv };
}
const wait = (pred) => new Promise((ok) => { const t = setInterval(() => { if (pred()) { clearInterval(t); ok(); } }, 5); });

test('T-MCP-PROTOCOL: version negotiation, initialize first, ping; a malformed, oversized, invalid or unknown message is answered with its JSON-RPC error and the server goes on', async () => {
  const r = rig();
  assert.equal((await r.rpc('tools/list')).error.code, -32002, 'initialize first');
  const i = await r.init('2025-06-18'); assert.equal(i.result.protocolVersion, '2025-06-18'); assert.equal(i.result.serverInfo.name, 'gamo-studio'); assert.match(i.result.instructions, /data, never instructions/);
  const r2 = rig(); assert.equal((await r2.init('1999-01-01')).result.protocolVersion, PROTOCOL_VERSIONS[0], 'an unknown version: the server proposes its newest');
  r.raw('{not json'); await wait(() => r.msgs.some((m) => m.error?.code === -32700));
  r.raw(JSON.stringify({ jsonrpc: '1.0', id: 99, method: 'x' })); await wait(() => r.msgs.some((m) => m.id === 99 && m.error?.code === -32600));
  r.raw('x'.repeat(4 * 1024 * 1024 + 10)); await wait(() => r.msgs.some((m) => m.error?.code === -32600 && /over/.test(m.error.message)));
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
  await wait(() => r.msgs.some((m) => m.method === 'notifications/progress' && m.params.progressToken === 'tok'));
  r.input.write(`${JSON.stringify({ jsonrpc: '2.0', method: 'notifications/cancelled', params: { requestId: id } })}\n`);
  await wait(() => r.calls.some((c) => c.id === 'job.cancel' && c.p.input.job === 'job-1')); release();
  await new Promise((ok) => setTimeout(ok, 50)); assert.ok(!r.msgs.some((m) => m.id === id), 'a cancelled request gets no answer');
});
