// The combined re-review of Steps 23 and 25 (the Web Editor and the MCP server), the findings both front ends share:
// - R-6: a game's own commands (game.<id>.<name>, Step 27, with hyphens in the game's id) reach both front ends' policy
//   and, through a stand-in gateway that runs the real registry over a fake session port, the game command's handler;
// - R-5: the command log keeps a call's input whole only when the call ran (and up to a replayable size); a refused or
//   oversized input is its size and sha256 — in the editor's, the MCP server's and the CLI's lines alike — and a replay
//   refuses such a step instead of running it with some other input.
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { PassThrough } from 'node:stream';
import { tmp } from '../helpers/tmp.mjs';
import { startEditor } from '../../src/editor/server.mjs';
import { serveMcp } from '../../src/mcp/server.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { DEFAULT_CEILING, ID_RE } from '../../src/registry/registry.mjs';
import { loggedInput, LOG_INPUT_MAX_BYTES, LOG_REFUSED_INPUT_MAX_BYTES } from '../../src/core/cmdlog.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const S = (c) => `session-20261216T000000000Z-${c.repeat(6)}`;
const MINE = S('a'); const OTHER = S('b');
const GAME = 'game.quadrillion-corn';
const DEADLINE = 15000;
const wait = (pred, what, ms = DEADLINE) => new Promise((ok, no) => { const t0 = Date.now(); const t = setInterval(() => { if (pred()) { clearInterval(t); ok(); } else if (Date.now() - t0 > ms) { clearInterval(t); no(new Error(`timed out after ${ms} ms waiting for ${what}`)); } }, 5); });
const servers = []; after(async () => { for (const s of servers) await s.close(); });
const lines = (home, f = 'commands.ndjson') => (fs.existsSync(path.join(home, 'logs', f)) ? fs.readFileSync(path.join(home, 'logs', f), 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse) : []);

const reg = buildRegistry();
/** A Corn session as the gateway's session port would show it; what the runner would be asked is recorded. */
function cornPort() {
  const asked = [];
  return { asked, get: (sid) => ({ session: sid, project: 'quadrillion-corn', runtime: 'native-headless', renderer: 'none' }), addTaint: () => {},
    request: async (sid, cmd, args, opts) => { asked.push({ sid, cmd, args, mutation: opts?.mutation === true }); return { result: { applied: args.args }, revision: 1 }; } };
}
/** A stand-in gateway daemon: session.start answers a session; every other call runs the real registry over the port. */
const gatewayOver = (port, home, calls = []) => ({ info: () => ({ pid: 1 }), call: async (id, p) => {
  calls.push({ id, p });
  if (id === 'session.start') return { ok: true, command: id, request_id: 'req-s', result: { session: MINE, run: MINE } };
  return reg.invoke(id, p.input ?? {}, { ceiling: [...DEFAULT_CEILING, ...(p.allow ?? [])], sessions: port, home });
} });

const req = (port, p, { token, method = 'GET', body, raw } = {}) => new Promise((ok) => {
  const headers = { Host: `127.0.0.1:${port}`, ...(token ? { 'X-Studio-Token': token } : {}), ...(body || raw ? { 'Content-Type': 'application/json' } : {}) };
  const r = http.request({ host: '127.0.0.1', port, path: p, method, headers, agent: false }, (res) => { const c = []; res.on('data', (d) => c.push(d)); res.on('end', () => { let json; try { json = JSON.parse(Buffer.concat(c).toString()); } catch { json = null; } ok({ status: res.statusCode, json }); }); });
  r.on('error', (e) => ok({ status: 0, error: e.message })); if (raw !== undefined) r.write(raw); else if (body) r.write(JSON.stringify(body)); r.end();
});
const inv = (ed, id, input) => req(ed.port, '/api/invoke', { token: ed.token, method: 'POST', body: { id, input } });

function mcpRig({ profile = 'play', allow = [], daemon, home = tmp('gs-front-mcp-') }) {
  const input = new PassThrough(); const output = new PassThrough(); const msgs = []; let buf = '';
  output.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { msgs.push(JSON.parse(buf.slice(0, i))); buf = buf.slice(i + 1); } });
  serveMcp({ input, output, log: new PassThrough(), home, profile, allow, daemon });
  let n = 0;
  const rpc = async (method, params) => { const id = ++n; input.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, ...(params ? { params } : {}) })}\n`); await wait(() => msgs.some((x) => x.id === id), `the answer to ${method} #${id}`); return msgs.find((x) => x.id === id); };
  const tool = (name, args) => rpc('tools/call', { name, arguments: args });
  const code = (m) => (m.result?.isError ? m.result.structuredContent.error.code : m.error ? `rpc${m.error.code}` : 'ok');
  return { home, rpc, tool, code, init: () => rpc('initialize', { protocolVersion: '2025-11-25', capabilities: {}, clientInfo: { name: 'unit', version: '0' } }) };
}

test('T-FRONT-GAME-COMMANDS (re-review R-6): a game command (game.quadrillion-corn.*, hyphen and all) is called through the editor and MCP, under their policy — its own session yes, another\'s no, a fixture command only with --allow fixture — and reaches the game\'s handler', async () => {
  const ids = reg.ids().filter((id) => id.startsWith(`${GAME}.`)); assert.ok(ids.length >= 8 && ids.every((id) => ID_RE.test(id)), ids.join(','));
  // ---- the editor
  const home = tmp('gs-front-game-'); const port = cornPort(); const daemon = gatewayOver(port, home);
  const w = await startEditor({ home, daemon, mode: 'write' }); servers.push(w); await inv(w, 'session.start', { project: 'quadrillion-corn' });
  const ok = await inv(w, `${GAME}.settings`, { session: MINE, sound: false });
  assert.equal(ok.status, 200, JSON.stringify(ok.json)); assert.equal(ok.json.ok, true, JSON.stringify(ok.json.error)); assert.deepEqual(ok.json.result, { applied: { sound: false } });
  assert.deepEqual(port.asked.at(-1), { sid: MINE, cmd: 'game.command', args: { name: 'settings', args: { sound: false }, side_effect: 'input' }, mutation: true }, 'the game\'s handler asked its session, through the mutation queue');
  assert.match(ok.json.cli, /^gstudio game\.quadrillion-corn\.settings --json /);
  assert.ok(lines(home).some((l) => l.command === `${GAME}.settings` && l.via === 'editor' && l.ok === true), 'in the command log');
  const before = port.asked.length;
  const other = await inv(w, `${GAME}.settings`, { session: OTHER, sound: true }); assert.deepEqual([other.status, other.json.error.code], [403, 'E_PERMISSION'], 'another\'s session');
  const reset = await inv(w, `${GAME}.reset`, { session: MINE }); assert.deepEqual([reset.status, reset.json.error.code], [403, 'E_PERMISSION'], 'a fixture command without --allow fixture');
  const ro = await startEditor({ home, daemon }); servers.push(ro);
  assert.deepEqual([(await inv(ro, `${GAME}.settings`, { session: MINE })).status], [403], 'read-only: an input command');
  assert.equal(port.asked.length, before, 'no refused call reached the game');
  const f = await startEditor({ home, daemon, mode: 'write', allow: ['fixture'] }); servers.push(f); await inv(f, 'session.start', { project: 'quadrillion-corn' });
  const fr = await inv(f, `${GAME}.reset`, { session: MINE }); assert.equal(fr.json.ok, true, JSON.stringify(fr.json.error)); assert.match(fr.json.cli, /--allow fixture$/);
  const listed = (await req(w.port, '/api/commands', { token: w.token })).json.commands.filter((c) => c.id.startsWith(`${GAME}.`));
  assert.equal(listed.length, ids.length); assert.deepEqual(listed.filter((c) => !c.allowed).map((c) => c.id).sort(), ids.filter((id) => reg.describe(id).side_effect === 'fixture').sort(), 'the write page offers every input command');
  for (const bad of ['Game.quadrillion-corn.settings', 'game..settings', '../game.x.y', 'game.quadrillion corn.settings', 'settings'])
    assert.equal((await inv(w, bad, { session: MINE })).status, 400, `a malformed id is still refused: ${bad}`);
  assert.deepEqual([(await inv(w, 'game.quadrillion-corn', {})).status], [404], 'a well-formed id that names no command: unknown');
  // ---- MCP
  const mport = cornPort(); const m = mcpRig({ daemon: gatewayOver(mport, tmp('gs-front-game-mcp-')) }); await m.init();
  const tools = (await m.rpc('tools/list')).result.tools;
  for (const t of ['studio_call', 'studio_describe']) assert.ok(new RegExp(tools.find((x) => x.name === t).inputSchema.properties.id.pattern).test(`${GAME}.settings`), `${t} advertises an id pattern that takes a game command`);
  await m.tool('session_start', { project: 'quadrillion-corn' });
  const mc = await m.tool('studio_call', { id: `${GAME}.settings`, input: { session: MINE, locale: 'ko' } });
  assert.equal(m.code(mc), 'ok', JSON.stringify(mc.result?.structuredContent?.error)); assert.deepEqual(mport.asked.at(-1).args, { name: 'settings', args: { locale: 'ko' }, side_effect: 'input' });
  assert.equal(m.code(await m.tool('studio_call', { id: `${GAME}.settings`, input: { session: OTHER, locale: 'ko' } })), 'E_PERMISSION', 'another\'s session');
  assert.equal(m.code(await m.tool('studio_call', { id: `${GAME}.reset`, input: { session: MINE } })), 'E_PERMISSION', 'a fixture command without --allow fixture');
  assert.equal(mport.asked.length, 1, 'only the allowed call reached the game');
  const d = await m.tool('studio_describe', { id: `${GAME}.settings` }); assert.equal(d.result.structuredContent.result.id, `${GAME}.settings`);
  const res = await m.rpc('resources/read', { uri: `gstudio://command/${GAME}.settings` }); assert.equal(JSON.parse(res.result.contents[0].text).id, `${GAME}.settings`);
  const o = mcpRig({ profile: 'observe', daemon: gatewayOver(cornPort(), tmp('gs-front-game-obs-')) }); await o.init();
  assert.equal(o.code(await o.tool('studio_call', { id: `${GAME}.settings`, input: { session: MINE } })), 'E_PERMISSION', 'observe: an input command');
});

test('T-FRONT-LOG-BOUND (re-review R-5): the command log keeps an input whole only when the call ran (up to 1 MiB); a refused or oversized input is its size and sha256 — editor, MCP and CLI alike, the editor\'s refusals too — and a replay refuses such a step', () => {
  const sha = (v) => crypto.createHash('sha256').update(JSON.stringify(v)).digest('hex');
  // the rule's edges
  const pad = (n) => ({ x: 'y'.repeat(n - '{"x":""}'.length) });
  assert.deepEqual(loggedInput(pad(LOG_REFUSED_INPUT_MAX_BYTES), { ok: false, error: { code: 'E_SCHEMA' } }), { input: pad(LOG_REFUSED_INPUT_MAX_BYTES) }, 'a small refused input: whole');
  const r1 = loggedInput(pad(LOG_REFUSED_INPUT_MAX_BYTES + 1), { ok: false, error: { code: 'E_SCHEMA' } });
  assert.deepEqual(r1, { input: {}, input_omitted: { bytes: LOG_REFUSED_INPUT_MAX_BYTES + 1, sha256: sha(pad(LOG_REFUSED_INPUT_MAX_BYTES + 1)), reason: r1.input_omitted.reason } }); assert.match(r1.input_omitted.reason, /refused before it ran \(E_SCHEMA\)/);
  for (const code of ['E_VERSION', 'E_UNKNOWN_COMMAND', 'E_PERMISSION', 'E_BUSY']) assert.ok(loggedInput(pad(5000), { ok: false, error: { code } }).input_omitted, code);
  assert.deepEqual(loggedInput(pad(5000), { ok: false, error: { code: 'E_RUNTIME' } }), { input: pad(5000) }, 'a call that ran and failed: whole');
  assert.deepEqual(loggedInput(pad(LOG_INPUT_MAX_BYTES), { ok: true }), { input: pad(LOG_INPUT_MAX_BYTES) }, 'a call that ran: whole up to the bound');
  assert.match(loggedInput(pad(LOG_INPUT_MAX_BYTES + 1), { ok: true }).input_omitted.reason, /over 1048576 bytes/);
});

test('T-FRONT-LOG-BOUND, through the front ends: a 900 KB refused input adds a line of under 1 KiB to the editor\'s, the MCP server\'s and the CLI\'s log, and to the editor\'s refusal log; a replay of such a line runs nothing', async () => {
  const big = 'y'.repeat(900 * 1024); const small = (l) => Buffer.byteLength(JSON.stringify(l)) < 1024;
  // the editor: E_SCHEMA from the registry (content.get takes no such key), and its own policy refusal
  const home = tmp('gs-front-log-'); const port = cornPort(); const w = await startEditor({ home, daemon: gatewayOver(port, home), mode: 'write' }); servers.push(w);
  const e = await inv(w, 'content.get', { project: 'gamo-studio-reference-sandbox', x: big }); assert.equal(e.json.error.code, 'E_SCHEMA');
  const el = lines(home).filter((l) => l.command === 'content.get'); assert.equal(el.length, 1);
  assert.ok(small(el[0]) && el[0].input_omitted.bytes > 900 * 1024 && /^[0-9a-f]{64}$/.test(el[0].input_omitted.sha256), JSON.stringify(el[0]).slice(0, 300));
  const pe = await inv(w, 'time.advance', { session: OTHER, ticks: 1, note: big }); assert.equal(pe.json.error.code, 'E_PERMISSION');
  const ref = lines(home, 'editor.ndjson').filter((l) => l.event === 'refused' && l.command === 'time.advance'); assert.equal(ref.length, 1); assert.ok(small(ref[0]) && ref[0].input_omitted, 'the editor\'s refusal log is bounded too');
  await inv(w, 'time.advance', { session: OTHER, ticks: 1 }); assert.equal(lines(home, 'editor.ndjson').filter((l) => l.event === 'refused').at(-1).input.session, OTHER, 'a small refusal is kept whole');
  // MCP
  const m = mcpRig({ daemon: gatewayOver(cornPort(), tmp('gs-front-log-gw-')) }); await m.init();
  assert.equal(m.code(await m.tool('content_get', { project: 'gamo-studio-reference-sandbox', x: big })), 'E_SCHEMA');
  const ml = lines(m.home).filter((l) => l.command === 'content.get'); assert.equal(ml.length, 1); assert.ok(small(ml[0]) && ml[0].via === 'mcp' && ml[0].input_omitted.bytes > 900 * 1024, JSON.stringify(ml[0]).slice(0, 300));
  // the CLI (the same line shape, the same rule)
  const ch = tmp('gs-front-log-cli-'); const cli = spawnSync(process.execPath, [path.join(STUDIO_ROOT, 'bin', 'gstudio'), 'registry.list', '--json', JSON.stringify({ x: 'y'.repeat(4000) })], { env: { ...process.env, GAMO_STUDIO_HOME: ch }, encoding: 'utf8', timeout: 60000 });
  assert.notEqual(cli.status, 0); const cl = lines(ch); assert.equal(cl.length, 1); assert.equal(cl[0].code, 'E_SCHEMA'); assert.ok(small(cl[0]) && cl[0].input_omitted.bytes > 4000);
  // a replay: the omitted step fails E_SCHEMA by name and does not run (registry.list would pass with any other input)
  const replay = await reg.invoke('batch.run', { steps: [cl[0], { command: 'registry.list', input: { prefix: 'run.' } }], fail_policy: 'continue' });
  const steps = replay.ok ? replay.result.steps : replay.error.details.steps;
  assert.deepEqual([steps[0].status, steps[0].code], ['failed', 'E_SCHEMA']); assert.match(steps[0].message, /cannot be replayed/); assert.equal(steps[1].status, 'passed', 'the rest of the log replays');
});
