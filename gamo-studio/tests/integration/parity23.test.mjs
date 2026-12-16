// T-PARITY-CLI-EDITOR (ADR-0011, TRACEABILITY U-03; Step 23): the same command through the CLI and through the Web
// Editor gives the same envelope and the same resulting state — on the actual reference runtime, through one gateway
// daemon. Two headless sessions of the reference: the CLI drives one, the editor the other, with the same inputs; their
// states are compared field for field. A read of one session through both front ends gives the same envelope. An
// invalid call is refused with the same code and message by both. The CLI invocation the editor shows, run by a shell,
// returns the envelope the editor returned.
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import http from 'node:http';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { tmp } from '../helpers/tmp.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { startEditor } from '../../src/editor/server.mjs';

const run = promisify(execFile);
const home = tmp('gs-parity23-'); const ENV = { ...process.env, GAMO_STUDIO_HOME: home };
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio'); const REF = 'gamo-studio-reference-sandbox';
/** The CLI as a separate process (async: the editor in this process keeps answering). */
async function cli(id, input = {}) { const r = await run(process.execPath, [CLI, id, '--json', JSON.stringify(input), '--ndjson'], { env: ENV, timeout: 600000 }).catch((e) => e); return JSON.parse(String(r.stdout).trim().split('\n').at(-1)); }
async function shell(line) { const r = await run('sh', ['-c', line.replace(/^gstudio /, `${JSON.stringify(process.execPath)} ${JSON.stringify(CLI)} `) + ' --ndjson'], { env: ENV, timeout: 600000 }).catch((e) => e); return JSON.parse(String(r.stdout).trim().split('\n').at(-1)); }
let ed; const started = [];
const editor = (id, input) => new Promise((ok, no) => {
  const body = JSON.stringify({ id, input });
  const r = http.request({ host: '127.0.0.1', port: ed.port, path: '/api/invoke', method: 'POST', agent: false, headers: { Host: `127.0.0.1:${ed.port}`, 'X-Studio-Token': ed.token, 'Content-Type': 'application/json' } }, (res) => { let d = ''; res.on('data', (c) => { d += c; }); res.on('end', () => { try { ok(JSON.parse(d)); } catch (e) { no(e); } }); });
  r.on('error', no); r.end(body);
});
const norm = (e) => { const { request_id, timing, env, cli: _c, ...rest } = e; return rest; };
after(async () => { for (const s of started) await cli('session.stop', { session: s }); await cli('daemon.stop'); await ed?.close(); });

test('T-PARITY-CLI-EDITOR: CLI and Editor give the same envelope and the same resulting state for the same commands on the actual reference runtime', async () => {
  assert.equal((await cli('daemon.start')).ok, true);
  ed = await startEditor({ home, mode: 'write' });
  const viaCli = (await cli('session.start', { project: REF, mode: 'step', include_dirty: true })).result.session; started.push(viaCli);
  const viaEd = (await editor('session.start', { project: REF, mode: 'step', include_dirty: true })).result.session; started.push(viaEd);
  assert.match(viaEd, /^session-/);
  // the same program on each: a held input and 30 ticks, then 5 more
  for (const [front, sid] of [[cli, viaCli], [editor, viaEd]]) {
    const a = await front('input.batch', { session: sid, inputs: [{ action: 'move_right', kind: 'hold', tick: '1', hold_ticks: 20 }] }); assert.equal(a.ok, true, JSON.stringify(a.error));
    const b = await front('time.advance', { session: sid, ticks: 30 }); assert.equal(b.ok, true, JSON.stringify(b.error)); assert.equal(b.result.tick, '30');
    assert.equal((await front('time.advance', { session: sid, ticks: 5 })).result.tick, '35');
  }
  const sc = await cli('state.get', { session: viaCli, select: 'all' }); const se = await editor('state.get', { session: viaEd, select: 'all' });
  assert.equal(sc.result.tick, se.result.tick); assert.deepEqual(se.result.state, sc.result.state, 'the same resulting state');
  assert.ok(sc.result.state.player.x > 100, `the input moved the player (${sc.result.state.player.x})`);
  // one read, both front ends: the same envelope
  const r1 = await cli('state.get', { session: viaEd, select: 'all' }); const r2 = await editor('state.get', { session: viaEd, select: 'all' });
  assert.deepEqual(norm(r2), norm(r1));
  // the same refusal from the command itself
  const e1 = await cli('time.advance', { session: viaEd, ticks: 0 }); const e2 = await editor('time.advance', { session: viaEd, ticks: 0 });
  assert.equal(e1.ok, false); assert.deepEqual([e2.error.code, e2.error.message], [e1.error.code, e1.error.message]);
  // the CLI the editor shows, as a shell runs it, is the same call
  const shown = await editor('entity.list', { session: viaEd, limit: 50 }); const again = await shell(shown.cli);
  assert.deepEqual(norm(again), norm(shown));
  const step = await editor('time.advance', { session: viaEd, ticks: 3 }); assert.equal(step.result.tick, '38');
  assert.equal((await shell(step.cli)).result.tick, '41', 'the shown CLI advanced the same session');
});
