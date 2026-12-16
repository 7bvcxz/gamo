// Step 23 unit tests: the editor server's rules with a stand-in gateway daemon (no Godot) — the host, origin and token
// gates; read-only and write modes; a write to a session this editor neither started nor attached refused; the CLI
// equivalent of every call; the shared command log; the daemon being down said as such.
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import { tmp } from '../helpers/tmp.mjs';
import { startEditor, cliFor } from '../../src/editor/server.mjs';

const home = tmp('gs-ed23-'); const calls = []; let up = true;
const daemon = { info: () => (up ? { pid: 1 } : null), call: async (id, p) => { calls.push({ id, p }); if (id === 'session.start') return { ok: true, command: id, result: { session: 'session-20261216T000000000Z-aaaaaa' } }; return { ok: true, command: id, result: { echo: p.input } }; } };
const servers = []; after(async () => { for (const s of servers) await s.close(); });
const req = (port, p, { token, host, origin, method = 'GET', body } = {}) => new Promise((ok) => {
  const headers = { Host: host ?? `127.0.0.1:${port}`, ...(token ? { 'X-Studio-Token': token } : {}), ...(origin ? { Origin: origin } : {}), ...(body ? { 'Content-Type': 'application/json' } : {}) };
  const r = http.request({ host: '127.0.0.1', port, path: p, method, headers, agent: false }, (res) => { let d = ''; res.on('data', (c) => { d += c; }); res.on('end', () => ok({ status: res.statusCode, headers: res.headers, json: (() => { try { return JSON.parse(d); } catch { return d; } })() })); });
  if (body) r.write(JSON.stringify(body)); r.end();
});

test('T-EDITOR-GATES: only its own host, its own origin and its token reach the API; the app is served with a strict policy', async () => {
  const ed = await startEditor({ home, daemon }); servers.push(ed);
  assert.match(ed.url, /^http:\/\/127\.0\.0\.1:\d+\/#token=[0-9a-f]{48}$/);
  assert.equal((await req(ed.port, '/api/health')).status, 401);
  assert.equal((await req(ed.port, '/api/health', { token: 'f'.repeat(48) })).status, 401);
  assert.equal((await req(ed.port, '/api/health', { token: ed.token, host: 'attacker.example' })).status, 421, 'DNS rebinding: another Host');
  assert.equal((await req(ed.port, '/api/health', { token: ed.token, origin: 'http://attacker.example' })).status, 403);
  assert.equal((await req(ed.port, '/api/health', { token: ed.token, host: `localhost:${ed.port}` })).status, 200, 'localhost is this host too');
  const page = await req(ed.port, '/'); assert.equal(page.status, 200); assert.match(page.headers['content-security-policy'], /default-src 'none'.*frame-ancestors 'none'/); assert.equal(page.headers['x-frame-options'], 'DENY');
  assert.equal((await req(ed.port, '/../../etc/passwd')).status, 404, 'nothing but the app\'s three files');
});

test('T-EDITOR-MODES: read-only refuses writes; write mode allows input and control but only on its own or attached sessions; authoring needs --allow; every answer carries its CLI; the command log is the CLI\'s, marked via editor', async () => {
  const ro = await startEditor({ home, daemon }); servers.push(ro);
  const w = await startEditor({ home, daemon, mode: 'write' }); servers.push(w);
  const inv = (ed, id, input) => req(ed.port, '/api/invoke', { token: ed.token, method: 'POST', body: { id, input } });
  const r1 = await inv(ro, 'time.advance', { session: 'session-x', ticks: 1 }); assert.deepEqual([r1.status, r1.json.error.code], [403, 'E_PERMISSION']);
  assert.equal((await inv(ro, 'state.get', { session: 'session-x' })).json.ok, true, 'reads pass');
  const s = await inv(w, 'session.start', { project: 'p' }); assert.equal(s.json.cli, cliFor('session.start', { project: 'p' }));
  const mine = s.json.result.session;
  assert.equal((await inv(w, 'time.advance', { session: mine, ticks: 1 })).json.ok, true, 'its own session');
  const other = 'session-20261216T000000000Z-bbbbbb';
  assert.equal((await inv(w, 'time.advance', { session: other, ticks: 1 })).json.error.code, 'E_PERMISSION', 'another\'s session');
  assert.equal((await req(ro.port, '/api/attach', { token: ro.token, method: 'POST', body: { session: other } })).status, 403, 'attaching is a write');
  assert.equal((await req(w.port, '/api/attach', { token: w.token, method: 'POST', body: { session: other } })).json.ok, true);
  assert.equal((await inv(w, 'time.advance', { session: other, ticks: 1 })).json.ok, true, 'attached on purpose');
  assert.equal((await inv(w, 'content.apply', { project: 'p' })).json.error.code, 'E_PERMISSION', 'authoring is not in write mode');
  const a = await startEditor({ home, daemon, mode: 'write', allow: ['authoring'] }); servers.push(a);
  await inv(a, 'content.apply', { project: 'p' }); assert.deepEqual(calls.at(-1).p.allow, ['authoring'], 'passed on as the CLI\'s --allow would');
  assert.equal((await inv(w, 'no.such.command', {})).json.error.code, 'E_UNKNOWN_COMMAND');
  const lines = fs.readFileSync(path.join(home, 'logs', 'commands.ndjson'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.ok(lines.some((l) => l.via === 'editor' && l.command === 'time.advance' && l.ok === false && l.code === 'E_PERMISSION'), 'refusals are logged');
  assert.ok(lines.some((l) => l.command === 'editor.attach'), 'an attach is logged');
  up = false; const down = await inv(w, 'state.get', {}); up = true;
  assert.deepEqual([down.status, down.json.error.code], [503, 'E_SESSION']); assert.match(down.json.error.message, /daemon\.start/);
});
