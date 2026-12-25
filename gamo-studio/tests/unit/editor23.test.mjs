// Step 23 unit tests: the editor server's rules with a stand-in gateway daemon (no Godot) — the host, origin and token
// gates; read-only and write modes; whose session, run or job a call touches (any key, inside a batch or a job), with
// unknown commands refused; the CLI equivalent of every call as a shell actually reads it, with its --allow; the command
// log in the CLI's replayable shape, grants recorded, the editor's own events apart; the frame read confined and checked.
// The re-review's corrections (Q1–Q5) and the shared policy's (Step 25 review F-1, F-2, F-8): an observer's own quota,
// no write into another's run, no person recorded, overwrite refused for every record, a deep input refused.
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { startEditor, cliFor } from '../../src/editor/server.mjs';
import { SCOPE_OF, OBSERVE_CAPTURES, checkCall, scopeOf } from '../../src/editor/policy.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { evidenceBytes, EVIDENCE_DIRS } from '../../src/core/evidence.mjs';
import { blank, encodePng } from '../../src/core/png.mjs';
import { MAX_JSON_DEPTH } from '../../src/core/wirejson.mjs';

const S = (c) => `session-20261216T000000000Z-${c.repeat(6)}`;
const MINE = S('a'); const OTHER = S('b'); const NEW2 = S('c'); const BATCH_RUN = 'probe-20261216T000000000Z-dddddd';
const home = tmp('gs-ed23-'); const calls = []; let up = true; let frameReply = null; const grantSeenAtCall = [];
const daemon = {
  info: () => (up ? { pid: 1 } : null),
  call: async (id, p) => {
    calls.push({ id, p });
    if (p.input?.busy === true) throw Object.assign(new Error('the gateway holds its 64 connections'), { studioCode: 'E_BUSY' });   // a gateway refusal (callDaemon's)
    if (id === 'session.start') return { ok: true, command: id, request_id: 'req-1', result: { session: MINE } };
    if (id === 'session.restart') return { ok: true, command: id, request_id: 'req-2', result: { session: NEW2 } };
    if (id === 'job.submit') return { ok: true, command: id, request_id: 'req-3', result: { job: 'job-mine' } };
    if (id === 'play.run') return { ok: true, command: id, request_id: 'req-4', result: { run: 'play-mine' } };
    if (id === 'capture.frame') return frameReply ?? { ok: false, command: id, error: { code: 'E_UNSUPPORTED', message: 'no pixels' } };
    if (id === 'daemon.start') return { ok: true, command: id, result: { running: true, sessions: [{ session: OTHER }, OTHER] } };   // the gateway's status: every session
    if (id === 'qa.run') return { ok: true, command: id, result: { run: 'qa-20261216t000000-abcdef', session: OTHER } };   // a 'new' command that names a session it did not create
    if (id === 'workspace.snapshot') return { ok: true, command: id, result: { run: p.input.run ?? 'snapshot-20261216T000000000Z-aaaaaa' } };
    if (id === 'run.create') return { ok: true, command: id, result: { id: 'probe-20261216T000000000Z-aaaaaa', dir: '/x' } };
    if (id === 'team.run.start') return { ok: true, command: id, result: { run: 'team-20261216t000000-aaaaaa' } };
    if (id === 'job.wait') return { ok: true, command: id, result: { job: p.input.job, command: 'session.start', state: 'done', envelope: { ok: true, command: 'session.start', result: { session: S('e') } } } };
    if (id === 'batch.run') { const idMap = {}; for (const st of p.input.steps) if (st.command === 'session.start' && st.result_ids?.session) idMap[st.result_ids.session] = S('d'); return { ok: true, command: id, request_id: 'req-b', result: { id_map: idMap, steps: p.input.steps.map((st, i) => ({ index: i, command: st.command, status: 'passed', request_id: `req-b${i}`, ...(st.command === 'session.start' ? { result_ids: { session: S('d') } } : {}), envelope: { ok: true, command: st.command, request_id: `req-b${i}`, result: st.command === 'session.start' ? { session: S('d') } : st.command === 'run.create' ? { id: BATCH_RUN, dir: '/x' } : {} } })), passed: p.input.steps.length, failed: 0, skipped: 0 } }; }
    if (id === 'content.apply') { const g = fs.existsSync(path.join(home, 'logs', 'grants.ndjson')) ? fs.readFileSync(path.join(home, 'logs', 'grants.ndjson'), 'utf8') : ''; grantSeenAtCall.push(/"command":"content\.apply"/.test(g)); }
    return { ok: true, command: id, request_id: 'req-0', result: {} };
  },
};
const servers = []; after(async () => { for (const s of servers) await s.close(); });
const req = (port, p, { token, host, origin, method = 'GET', body, raw } = {}) => new Promise((ok) => {
  const headers = { Host: host ?? `127.0.0.1:${port}`, ...(token ? { 'X-Studio-Token': token } : {}), ...(origin !== undefined ? { Origin: origin } : {}), ...(body || raw ? { 'Content-Type': 'application/json' } : {}) };
  const r = http.request({ host: '127.0.0.1', port, path: p, method, headers, agent: false }, (res) => { const c = []; res.on('data', (d) => c.push(d)); res.on('end', () => { const b = Buffer.concat(c); let json; try { json = JSON.parse(b.toString()); } catch { json = null; } ok({ status: res.statusCode, headers: res.headers, json, bytes: b }); }); });
  r.on('error', (e) => ok({ status: 0, error: e.message }));
  if (raw !== undefined) r.write(raw); else if (body) r.write(JSON.stringify(body)); r.end();
});
const inv = (ed, id, input) => req(ed.port, '/api/invoke', { token: ed.token, method: 'POST', body: { id, input } });
const lines = (f) => (fs.existsSync(path.join(home, 'logs', f)) ? fs.readFileSync(path.join(home, 'logs', f), 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse) : []);

test('T-EDITOR-GATES: only its own host, its own origin and its token reach the API; malformed requests are 400/413, never 500; the app is served with a strict policy', async () => {
  const ed = await startEditor({ home, daemon }); servers.push(ed);
  assert.match(ed.url, /^http:\/\/127\.0\.0\.1:\d+\/#token=[0-9a-f]{48}$/);
  assert.equal((await req(ed.port, '/api/health')).status, 401);
  assert.equal((await req(ed.port, '/api/health', { token: 'f'.repeat(48) })).status, 401);
  assert.equal((await req(ed.port, '/api/health', { token: 'é'.repeat(48) })).status, 401, 'a token of the right length in other bytes');
  assert.equal((await req(ed.port, '/api/health', { token: ed.token, host: 'attacker.example' })).status, 421, 'DNS rebinding: another Host');
  for (const origin of ['http://attacker.example', 'null', '', `https://127.0.0.1:${ed.port}`]) assert.equal((await req(ed.port, '/api/health', { token: ed.token, origin })).status, 403, `Origin ${JSON.stringify(origin)}`);
  assert.equal((await req(ed.port, '/api/health', { token: ed.token, origin: `http://127.0.0.1:${ed.port}` })).status, 200, 'its own origin');
  assert.equal((await req(ed.port, '/api/health', { token: ed.token, host: `localhost:${ed.port}` })).status, 200, 'localhost is this host too');
  const page = await req(ed.port, '/'); assert.equal(page.status, 200);
  assert.match(page.headers['content-security-policy'], /default-src 'none'.*script-src 'self'.*frame-ancestors 'none'/); assert.equal(page.headers['x-frame-options'], 'DENY'); assert.equal(page.headers['referrer-policy'], 'no-referrer');
  assert.equal((await req(ed.port, '/../../etc/passwd')).status, 404, 'nothing but the app\'s files');
  assert.equal((await req(ed.port, '/api/invoke', { token: ed.token, method: 'POST', raw: '{"id":' })).status, 400);
  const w = await startEditor({ home, daemon, mode: 'write' }); servers.push(w);
  assert.equal((await req(w.port, '/api/attach', { token: w.token, method: 'POST', raw: '{not json' })).status, 400);
  assert.equal((await req(w.port, '/api/invoke', { token: w.token, method: 'POST', raw: `{"id":"state.get","input":{"x":"${'a'.repeat(1.5 * (1 << 20))}"}}` })).status, 413);
});

test('T-EDITOR-POLICY: every command that is not a read is classified (an unknown one is refused); read-only observes and nothing else; a write editor writes only what it started or attached — under any key, inside a batch or a job — and never the gateway itself', async () => {
  const reg = buildRegistry();
  const unclassified = reg.list().map((d) => reg.describe(d.id)).filter((d) => d.side_effect !== 'read' && !scopeOf(d.id)).map((d) => d.id);
  assert.deepEqual(unclassified, [], 'a new command must be classified in src/editor/policy.mjs');
  const fake = { describe: (id) => (id === 'new.writer' ? { id, side_effect: 'control' } : reg.describe(id)) };
  const whoW = { mode: 'write', classes: new Set(['read', 'capture', 'input', 'control']), owned: new Set(), attached: new Set(), jobs: new Set(), playRuns: new Set() };
  assert.equal(checkCall(fake, 'new.writer', {}, whoW)?.code, 'E_PERMISSION', 'fail closed');

  const ro = await startEditor({ home, daemon }); servers.push(ro);
  // 'ok' = the editor let it through to the gateway (the stand-in answers capture.frame as unsupported: still through)
  const code = async (ed, id, input) => { const e = (await inv(ed, id, input)).json.error?.code; return !e || e === 'E_UNSUPPORTED' ? 'ok' : e; };
  for (const [id, input] of [['time.advance', { session: OTHER, ticks: 1 }], ['input.send', { session: OTHER, action: 'x' }], ['snapshot.save', { session: OTHER, name: 'n', overwrite: true }],
    ['replay.record.start', { session: OTHER }], ['capture.audio.start', { session: OTHER }], ['state.keep', { session: OTHER }], ['qa.baseline.set', { project: 'p', run: 'r' }],
    ['qa.defect.update', { project: 'p', defect: 'd', status: 'fixed' }], ['animation.define', { project: 'p', clip: 'c' }], ['batch.run', { steps: [{ command: 'state.get' }] }], ['daemon.stop', {}]]) assert.equal(await code(ro, id, input), 'E_PERMISSION', `read-only: ${id}`);
  for (const id of OBSERVE_CAPTURES) assert.equal(await code(ro, id, { session: OTHER }), 'ok', `read-only observes: ${id}`);
  assert.equal(calls.at(-1).p.input.observer, true, 'as an observer: never the owner\'s evidence (re-review N4)');
  for (const id of ['capture.frames', 'capture.screenshot', 'capture.video']) assert.equal(await code(ro, id, { session: OTHER }), 'E_PERMISSION', `read-only does not run ${id} on another's session (it paces and blocks the owner)`);
  assert.equal(await code(ro, 'state.get', { session: OTHER }), 'ok');

  const w = await startEditor({ home, daemon, mode: 'write' }); servers.push(w);
  assert.equal((await inv(w, 'session.start', { project: 'p' })).json.result.session, MINE);
  for (const [id, input, why] of [
    ['time.advance', { session: OTHER, ticks: 1 }, 'directly'],
    ['batch.run', { steps: [{ command: 'time.advance', input: { session: OTHER, ticks: 7 } }] }, 'inside a batch'],
    ['batch.run', { steps: [{ command: 'input.send', input: { session: OTHER, action: 'move_right' } }, { command: 'time.advance', input: { session: MINE } }] }, 'input inside a batch'],
    ['job.submit', { command: 'time.advance', input: { session: OTHER, ticks: 3 } }, 'as a job'],
    ['job.submit', { command: 'batch.run', input: { steps: [{ command: 'time.advance', input: { session: OTHER } }] } }, 'a batch in a job'],
    ['snapshot.save', { session: OTHER, name: 'cli-checkpoint', overwrite: true }, 'a capture that writes another\'s session'],
    ['scenario.load', { project: 'p', id: 's', extra: { nested: [OTHER] } }, 'a session under another key'],
    ['daemon.stop', {}, 'the gateway itself'], ['run.clean', {}, 'others\' runs'],
    ['job.cancel', { job: 'job-theirs' }, 'another\'s job'], ['play.pause', { run: 'play-theirs' }, 'another\'s play run'],
    ['batch.run', { steps: [{ command: 'daemon.stop' }] }, 'daemon.stop in a batch'],
    ['batch.run', { fail_policy: 'continue', steps: [{ command: 'session.start', input: { project: 'p' }, result_ids: { session: OTHER } }, { command: 'time.advance', input: { session: OTHER } }] }, 'a remapped id under fail_policy continue (a failed start would leave the old id)'],
    ['batch.run', { steps: [{ command: 'run.create', input: { kind: 'probe' }, result_ids: { session: OTHER } }, { command: 'time.advance', input: { session: OTHER, ticks: 6 } }] }, 'a remap claimed for a step that starts no session (re-review N2)'],
    ['capture.frames', { session: OTHER, count: 240 }, 'many frames of another\'s session (it changes its pacing)'],
    ['snapshot.save', { session: MINE, name: 'cli-checkpoint', overwrite: true }, 'replacing a checkpoint it did not make (re-review N5)'],
  ]) assert.equal(await code(w, id, input), 'E_PERMISSION', `write editor, ${why}: ${id}`);
  for (const [id, input, why] of [
    ['time.advance', { session: MINE, ticks: 1 }, 'its own session'],
    ['batch.run', { steps: [{ command: 'time.advance', input: { session: MINE, ticks: 1 } }, { command: 'state.get', input: { session: OTHER } }] }, 'a batch on its own session (reading another is fine)'],
    ['batch.run', { steps: [{ command: 'session.start', input: { project: 'p' }, result_ids: { session: OTHER } }, { command: 'time.advance', input: { session: OTHER } }] }, 'a replayed log: the id an earlier step started is remapped to the batch\'s own'],
    ['capture.frame', { session: OTHER }, 'observing another'],
    ['job.submit', { command: 'time.advance', input: { session: MINE } }, 'a job on its own session'],
    ['job.cancel', { job: 'job-mine' }, 'its own job'],
    ['play.run', { project: 'p', policy: 'x' }, 'a play run'], ['play.pause', { run: 'play-mine' }, 'its own play run'],
    ['session.restart', { session: MINE }, 'its own restart'], ['time.advance', { session: NEW2 }, 'the restarted session is its own too'],
    ['time.advance', { session: S('d') }, 'a session its batch started'],
  ]) assert.equal(await code(w, id, input), 'ok', `write editor, ${why}: ${id}`);
  // re-review N1: the gateway's status lists every session; asking for it grants none
  assert.equal(await code(w, 'daemon.start', {}), 'ok'); assert.equal(await code(w, 'time.advance', { session: OTHER, ticks: 1 }), 'E_PERMISSION', 'daemon.start\'s status grants nothing');
  // a session a submitted job started is its own once the job is read (re-review N8)
  assert.equal(await code(w, 'job.submit', { command: 'session.start', input: { project: 'p' } }), 'ok'); assert.equal(await code(w, 'job.wait', { job: 'job-mine' }), 'ok');
  assert.equal(await code(w, 'time.advance', { session: S('e'), ticks: 1 }), 'ok', 'the session its job started');
  // replacing a named record is a CLI operation, even one this editor made (re-review P3: the CLI may have replaced it since)
  assert.equal(await code(w, 'snapshot.save', { session: MINE, name: 'mine' }), 'ok'); assert.equal(await code(w, 'snapshot.save', { session: MINE, name: 'mine', overwrite: true }), 'E_PERMISSION');
  // re-review P1: only a step that starts a session may carry result_ids, and only for its session
  for (const steps of [
    [{ command: 'state.get', input: { session: OTHER }, result_ids: { session: 'placeholder' } }, { command: 'time.advance', input: { session: 'placeholder', ticks: 3 } }],
    [{ command: 'session.start', input: { project: 'p' }, result_ids: { session: S('g'), job: 'job-x' } }],
    [{ command: 'job.list', input: {}, result_ids: { job: 'job-mine' } }, { command: 'job.cancel', input: { job: 'job-mine' } }],
  ]) assert.equal(await code(w, 'batch.run', { steps }), 'E_PERMISSION', JSON.stringify(steps).slice(0, 120));
  // a command that names a session it did not create grants nothing (re-review P5, D19)
  assert.equal(await code(w, 'qa.run', { project: 'p' }), 'ok'); assert.equal(await code(w, 'time.advance', { session: OTHER, ticks: 1 }), 'E_PERMISSION', 'a session named in a qa.run answer is not its own');
  // the observer flag opens nothing but a frame (re-review P5, D11)
  assert.equal(await code(ro, 'time.advance', { session: OTHER, ticks: 1, observer: true }), 'E_PERMISSION');
  assert.equal(await code(ro, 'capture.frames', { session: OTHER, count: 2, observer: true }), 'E_PERMISSION');
  assert.equal((await req(w.port, '/api/invoke', { token: w.token, method: 'POST', body: { id: 'state.get', input: ['session-x'] } })).status, 400, 'an array input (re-review P5, D17)');
  // a frame of another's session from a write editor is an observer's too
  assert.equal(await code(w, 'capture.frame', { session: OTHER }), 'ok'); assert.equal(calls.at(-1).p.input.observer, true);
  assert.equal(await code(w, 'capture.frame', { session: MINE }), 'ok'); assert.equal(calls.at(-1).p.input.observer, undefined, 'its own session: the owner\'s evidence');
  assert.equal((await req(w.port, '/api/invoke', { token: w.token, method: 'POST', body: { id: 'state.get', input: 'session-x' } })).status, 400, 'an input that is not an object (re-review N7)');
  assert.equal((await req(ro.port, '/api/attach', { token: ro.token, method: 'POST', body: { session: OTHER } })).status, 403, 'attaching is a write');
  assert.equal((await req(w.port, '/api/attach', { token: w.token, method: 'POST', body: { session: OTHER } })).json.ok, true);
  assert.equal(await code(w, 'time.advance', { session: OTHER, ticks: 1 }), 'ok', 'attached on purpose');
  assert.equal(await code(w, 'content.apply', { project: 'p' }), 'E_PERMISSION', 'authoring is not in write mode');
  assert.equal((await inv(w, 'no.such.command', {})).json.error.code, 'E_UNKNOWN_COMMAND');
  // the commands the page lists as allowed are the ones the policy passes
  const cmds = (await req(ro.port, '/api/commands', { token: ro.token })).json.commands; const allowed = new Set(cmds.filter((c) => c.allowed).map((c) => c.id));
  assert.ok(allowed.has('state.get') && allowed.has('capture.frame') && !allowed.has('time.advance') && !allowed.has('input.send') && !allowed.has('snapshot.save') && !allowed.has('daemon.stop'), 'the read-only page offers reads and observation only');
  up = false; const down = await inv(w, 'state.get', {}); up = true;
  assert.deepEqual([down.status, down.json.error.code], [503, 'E_SESSION']); assert.match(down.json.error.message, /daemon\.start/);
});

test('T-EDITOR-CLI-LOG: the shown CLI is what a shell runs (quotes and all) with the --allow it needs; privileged grants are recorded before the call; the command log holds only registry commands in the CLI\'s replayable shape (a batch as its steps); refusals and attaches go to the editor\'s own log', async () => {
  const input = { session: MINE, note: "it's \"quoted\" $HOME `x` \\ ; | &", n: [1, { a: null }] };
  const argv = JSON.parse(spawnSync('sh', ['-c', cliFor('time.advance', input).replace(/^gstudio /, `${JSON.stringify(process.execPath)} -e 'console.log(JSON.stringify(process.argv.slice(1)))' `)], { encoding: 'utf8' }).stdout);
  assert.deepEqual(argv, ['time.advance', '--json', JSON.stringify(input)], 'the shell gives the CLI exactly this input');
  const a = await startEditor({ home, daemon, mode: 'write', allow: ['authoring'] }); servers.push(a);
  const before = calls.length; const r = await inv(a, 'content.apply', { project: 'p', changes: [], expected_revision: 'x'.repeat(64) });
  assert.match(r.json.cli, / --allow authoring$/, 'without it the CLI refuses the same call');
  assert.deepEqual(calls[before].p.allow, ['authoring']);
  assert.deepEqual(grantSeenAtCall, [true], 'the grant was on record before the call reached the gateway');
  const g = lines('grants.ndjson'); assert.ok(g.some((l) => l.command === 'editor.start' && l.allow.includes('authoring')) && g.some((l) => l.command === 'content.apply' && l.via === 'editor' && l.allow.includes('authoring')), 'grants recorded');
  const b = await inv(a, 'batch.run', { steps: [{ command: 'session.start', input: { project: 'p' } }, { command: 'state.get', input: {} }] }); assert.equal(b.json.ok, true);
  // a replayed log's batch: the remapped step is logged as it ran, on the new session (re-review N3)
  const OLD = S('f'); const rb = await inv(a, 'batch.run', { steps: [{ command: 'session.start', input: { project: 'p' }, result_ids: { session: OLD } }, { command: 'time.advance', input: { session: OLD, ticks: 5 } }] });
  assert.equal(rb.json.ok, true, JSON.stringify(rb.json.error));
  // re-review P4: a step that ran before the map changed is logged with its own ids (MINE is aliased only from step 1 on)
  await inv(a, 'session.start', { project: 'p' });
  const logBefore = lines('commands.ndjson').length;
  const rc = await inv(a, 'batch.run', { steps: [{ command: 'time.advance', input: { session: MINE, ticks: 1 } }, { command: 'session.start', input: { project: 'p' }, result_ids: { session: MINE } }, { command: 'time.advance', input: { session: MINE, ticks: 2 } }] });
  assert.equal(rc.json.ok, true, JSON.stringify(rc.json.error));
  const seq = lines('commands.ndjson').slice(logBefore).filter((l) => l.command === 'time.advance').map((l) => l.input.session);
  assert.deepEqual(seq, [MINE, S('d')], 'each step with the map as it stood when it ran');
  const reg = buildRegistry(); const log = lines('commands.ndjson');
  for (const l of log) { assert.doesNotThrow(() => reg.describe(l.command), `${l.command} is a registry command`); assert.notEqual(l.command, 'batch.run'); for (const k of ['at', 'input', 'allow', 'registry_version', 'ok', 'request_id', 'result_ids']) assert.ok(k in l, `${l.command}: ${k}`); }
  assert.ok(log.some((l) => l.command === 'session.start' && l.in_batch === 'req-b' && l.result_ids.session === S('d')), 'a batch is logged as its steps, with the ids they made');
  assert.ok(log.some((l) => l.command === 'time.advance' && l.in_batch && l.input.session === S('d')) && !log.some((l) => l.input?.session === OLD), 'the remapped step is logged on the session it ran on, never the old id');
  assert.ok(!log.some((l) => l.ok === false && l.code === 'E_PERMISSION'), 'refusals never reached the gateway: not in the replayable log');
  // a refusal and an attach of this test's own (re-review Q5: this check used to lean on T-EDITOR-POLICY's)
  const evBefore = lines('editor.ndjson').length; const LOGGED = S('9');
  assert.equal((await inv(a, 'time.advance', { session: LOGGED, ticks: 1 })).json.error.code, 'E_PERMISSION');
  assert.equal((await req(a.port, '/api/attach', { token: a.token, method: 'POST', body: { session: LOGGED } })).json.ok, true);
  const ev = lines('editor.ndjson').slice(evBefore); assert.ok(ev.some((l) => l.event === 'refused' && l.code === 'E_PERMISSION' && l.input?.session === LOGGED) && ev.some((l) => l.event === 'attached' && l.session === LOGGED), 'they are in the editor\'s own log');
  assert.ok(!lines('commands.ndjson').some((l) => l.input?.session === LOGGED && l.command === 'time.advance' && l.ok === false), 'the refusal is not in the replayable log');
});

test('T-EDITOR-FRAME: the preview\'s capture.frame is a logged call with its CLI; the picture is read only inside the session\'s run, never through a link, and only when it hashes to what the runtime said', async () => {
  const w = await startEditor({ home, daemon, mode: 'write' }); servers.push(w);
  const run = path.join(home, 'runs', OTHER, 'artifacts'); fs.mkdirSync(run, { recursive: true }); const png = Buffer.from('89504e470d0a1a0a0000', 'hex');
  fs.writeFileSync(path.join(run, 'f.png'), png); const sha = crypto.createHash('sha256').update(png).digest('hex');
  fs.writeFileSync(path.join(home, 'secret.txt'), 'outside'); fs.symlinkSync(path.join(home, 'secret.txt'), path.join(run, 'link.png'));
  const get = () => req(w.port, `/api/frame?session=${OTHER}`, { token: w.token });
  frameReply = { ok: true, command: 'capture.frame', request_id: 'req-f', result: { path: 'artifacts/f.png', sha256: sha, tick: '7' } };
  const ok = await get(); assert.equal(ok.headers['content-type'], 'image/png'); assert.deepEqual(ok.bytes, png); assert.equal(ok.headers['x-studio-tick'], '7');
  assert.match(decodeURIComponent(ok.headers['x-studio-cli']), /^gstudio capture\.frame --json /);
  assert.ok(lines('commands.ndjson').some((l) => l.command === 'capture.frame' && l.via === 'editor' && l.request_id === 'req-f'), 'logged like any call');
  frameReply = { ok: true, command: 'capture.frame', result: { path: 'artifacts/f.png', sha256: 'f'.repeat(64), tick: '7' } }; assert.equal((await get()).json.error.code, 'E_CHECK_FAILED');
  frameReply = { ok: true, command: 'capture.frame', result: { path: '../../secret.txt', sha256: sha, tick: '7' } }; assert.equal((await get()).json.error.code, 'E_PATH', 'outside the run');
  frameReply = { ok: true, command: 'capture.frame', result: { path: 'artifacts/link.png', sha256: sha, tick: '7' } }; assert.equal((await get()).json.error.code, 'E_PATH', 'a link');
  // an observer's frames are on disk in the home's total, but not in the owner's evidence (re-review Q1; T-EDITOR-OBSERVER-QUOTA)
  const obs = path.join(home, 'runs', OTHER, 'artifacts', 'observer'); fs.mkdirSync(obs, { recursive: true }); const b0 = evidenceBytes(path.join(home, 'runs', OTHER)); const a0 = evidenceBytes(path.join(home, 'runs', OTHER), EVIDENCE_DIRS);
  fs.writeFileSync(path.join(obs, 'o.png'), Buffer.alloc(1000)); assert.equal(evidenceBytes(path.join(home, 'runs', OTHER)) - b0, 0); assert.equal(evidenceBytes(path.join(home, 'runs', OTHER), EVIDENCE_DIRS) - a0, 1000);
  frameReply = null; const un = await get(); assert.deepEqual([un.status, un.json.error.code], [200, 'E_UNSUPPORTED'], 'a command error is an answer, not a transport failure');
});

test('T-EDITOR-RECORDS (re-review Q2–Q5, Step 25 review F-1/F-2/F-8, re-review R-8): a write editor writes into no run it did not make — and into one its batch step made, or its own or an attached session\'s, it does — records no person, replaces no named record of any kind; an input past the documented depth is 400; the read-only page offers no cancel', async () => {
  const w = await startEditor({ home, daemon, mode: 'write' }); servers.push(w);
  const code = async (ed, id, input) => { const r = await inv(ed, id, input); const e = r.json?.error?.code; return r.status === 400 ? 400 : !e || e === 'E_UNSUPPORTED' ? 'ok' : e; };
  const THEIRS = { probe: 'probe-20261216T000000000Z-bbbbbb', qa: 'qa-20261216t000000-bbbbbb', team: 'team-20261216t000000-bbbbbb' };
  const ID_AGENT = { kind: 'agent', id: 'qa-agent', context: 'ctx-qa' }; const ID_HUMAN = { kind: 'human', id: 'owner', context: 'ctx-owner' };
  const task = { title: 'x x x', requirements: 'r r r r r r' };
  // Q2–Q4: another owner's run is not written: a workspace snapshot, a reproduction, a supersession
  for (const [id, input, why] of [
    ['workspace.snapshot', { run: THEIRS.probe }, 'Q2: a workspace snapshot into a run the CLI created'],
    ['qa.reproduce', { project: 'p', run: THEIRS.qa, check: 'unit/x' }, 'Q4: a reproduction into another\'s QA run'],
    ['team.run.start', { task, change: { commit: 'HEAD' }, author: ID_AGENT, supersedes: THEIRS.team }, 'Q3: superseding another\'s team run'],
    ['batch.run', { steps: [{ command: 'workspace.snapshot', input: { run: THEIRS.probe } }] }, 'Q2 inside a batch'],
  ]) assert.equal(await code(w, id, input), 'E_PERMISSION', why);
  assert.equal(await code(w, 'workspace.snapshot', {}), 'ok', 'a snapshot makes a run of its own'); assert.equal(await code(w, 'workspace.snapshot', { run: 'snapshot-20261216T000000000Z-aaaaaa' }), 'ok', 'and writes into it again');
  assert.equal(await code(w, 'run.create', { kind: 'probe' }), 'ok'); assert.equal(await code(w, 'workspace.snapshot', { run: 'probe-20261216T000000000Z-aaaaaa' }), 'ok', 'a run it created');
  assert.equal(await code(w, 'qa.run', { project: 'p' }), 'ok'); assert.equal(await code(w, 'qa.reproduce', { project: 'p', run: 'qa-20261216t000000-abcdef', check: 'unit/x' }), 'ok', 'a reproduction of its own QA run');
  assert.equal(await code(w, 'team.run.start', { task, change: { commit: 'HEAD' }, author: ID_AGENT }), 'ok'); assert.equal(await code(w, 'team.run.start', { task, change: { commit: 'HEAD' }, author: ID_AGENT, supersedes: 'team-20261216t000000-aaaaaa' }), 'ok', 'superseding its own');
  // F-1: no person, here either: the editor's API cannot tell a person from a program holding the token
  for (const [id, input] of [['team.escalate', { run: THEIRS.team, role: 'functional-qa', by: ID_HUMAN, as_role: 'owner', decision: 'reject_defect', defect: 'D1', reason: 'the owner decides, through the editor' }],
    ['team.review.record', { run: THEIRS.team, role: 'functional-qa', reviewer: ID_HUMAN, commit: 'abcdef0', verdict: 'pass', commands_run: ['x x'] }],
    ['job.submit', { command: 'qa.defect.update', input: { project: 'p', defect: 'D-1', status: 'rejected', by: ID_HUMAN } }]]) assert.equal(await code(w, id, input), 'E_PERMISSION', `a person, ${id}`);
  assert.equal(await code(w, 'team.escalate', { run: THEIRS.team, role: 'functional-qa', by: ID_AGENT, as_role: 'technical-director', decision: 'extra_attempt', reason: 'the escalation role decides, as an agent' }), 'ok');
  // Q5/E6: overwrite is refused for every named record, not only checkpoints (an editor allowed authoring, so the class passes)
  const a = await startEditor({ home, daemon, mode: 'write', allow: ['authoring'] }); servers.push(a); await inv(a, 'session.start', { project: 'p' });
  for (const [id, input] of [['replay.record.start', { session: MINE, name: 'rec', overwrite: true }], ['replay.record.stop', { session: MINE, overwrite: true }], ['animation.define', { project: 'p', clip: 'c', overwrite: true }], ['snapshot.save', { session: MINE, name: 'n', overwrite: true }]])
    assert.equal(await code(a, id, input), 'E_PERMISSION', `${id} with overwrite`);
  assert.equal(await code(a, 'replay.record.start', { session: MINE, name: 'rec' }), 'ok', 'without overwrite, its own session');
  // re-review R-8 (its mutations R1, R2): a run its batch step made is its own, as one made directly is; so is the run of a
  // session it started, or attached
  assert.equal(await code(w, 'workspace.snapshot', { run: BATCH_RUN }), 'E_PERMISSION', 'not its own before its batch made it');
  assert.equal(await code(w, 'batch.run', { steps: [{ command: 'run.create', input: { kind: 'probe' } }] }), 'ok');
  assert.equal(await code(w, 'workspace.snapshot', { run: BATCH_RUN }), 'ok', 'a run its batch step made');
  await inv(w, 'session.start', { project: 'p' }); assert.equal(await code(w, 'workspace.snapshot', { run: MINE }), 'ok', 'its own session\'s run');
  assert.equal(await code(w, 'workspace.snapshot', { run: S('8') }), 'E_PERMISSION', 'another\'s session\'s run');
  assert.equal((await req(w.port, '/api/attach', { token: w.token, method: 'POST', body: { session: S('8') } })).json.ok, true);
  assert.equal(await code(w, 'workspace.snapshot', { run: S('8') }), 'ok', 'the run of a session it attached');
  // F-2: an input nested deeper than any command takes is a 400, not a 500
  const deep = await req(w.port, '/api/invoke', { token: w.token, method: 'POST', raw: `{"id":"state.get","input":${JSON.stringify({ x: 1 }).slice(0, -1)},"y":${'['.repeat(30000)}${']'.repeat(30000)}}}` });
  assert.equal(deep.status, 400); assert.equal(deep.json.error.code, 'E_SCHEMA');
  // and the bound is the documented one (re-review R-8): an input MAX_JSON_DEPTH deep is served, one level more is 400
  const nested = (k) => `${'{"a":'.repeat(k - 1)}{}${'}'.repeat(k - 1)}`;
  const at = await req(w.port, '/api/invoke', { token: w.token, method: 'POST', raw: `{"id":"state.get","input":${nested(MAX_JSON_DEPTH)}}` }); assert.equal(at.status, 200, JSON.stringify(at.json?.error));
  const past = await req(w.port, '/api/invoke', { token: w.token, method: 'POST', raw: `{"id":"state.get","input":${nested(MAX_JSON_DEPTH + 1)}}` }); assert.equal(past.status, 400);
  assert.equal((await req(w.port, '/api/health', { token: w.token })).status, 200, 'and the editor goes on');
  // a full gateway is E_BUSY (nothing ran), not "the gateway did not answer" (Step 25 review F-5)
  const busy = await inv(w, 'state.get', { busy: true }); assert.equal(busy.json.error.code, 'E_BUSY'); assert.equal(calls.at(-1).p.via, 'editor', 'the editor names itself to the gateway (its share of connections)');
  // F-8: the read-only page offers no cancel (it may not use one)
  const ro = await startEditor({ home, daemon }); servers.push(ro);
  const cmds = (await req(ro.port, '/api/commands', { token: ro.token })).json.commands; const allowed = new Set(cmds.filter((c) => c.allowed).map((c) => c.id));
  assert.ok(!allowed.has('job.cancel') && !allowed.has('play.pause') && allowed.has('capture.frame'), 'read-only: no job.cancel, no play.pause');
  const wc = new Set((await req(w.port, '/api/commands', { token: w.token })).json.commands.filter((c) => c.allowed).map((c) => c.id)); assert.ok(wc.has('job.cancel') && wc.has('play.pause'), 'a write editor does');
});

test('T-EDITOR-OBSERVER-QUOTA (re-review Q1, E14): an observer\'s frames have their own quota per run and are refused at it; the owner\'s capture still runs, its budget untouched by them', async () => {
  const SID = S('7'); const h = tmp('gs-ed23-q1-'); const runDir = path.join(h, 'runs', SID); fs.mkdirSync(runDir, { recursive: true }); fs.writeFileSync(path.join(runDir, 'manifest.json'), '{}');
  let n = 0;
  const port = { get: () => ({ session: SID, runtime: 'native-rendered', renderer: 'gl_compatibility' }), runDir: () => runDir,
    async request(sid, cmd, args) { if (cmd !== 'capture.frame') throw new Error(cmd); const b = encodePng(blank(32, 32, [n++ % 255, 7, 9, 255])); fs.writeFileSync(args.path, b); return { frame: String(n), tick: String(n), sha256: crypto.createHash('sha256').update(b).digest('hex'), width: 32, height: 32, first_capture_of_tick: true }; } };
  const reg = buildRegistry(); const frame = (observer) => reg.invoke('capture.frame', { session: SID, ...(observer ? { observer: true } : {}) }, { sessions: port, home: h });
  const one = await frame(false); assert.equal(one.ok, true, JSON.stringify(one.error)); const per = fs.statSync(path.join(runDir, one.result.path)).size;
  const keep = { o: process.env.GAMO_STUDIO_OBSERVER_MAX_BYTES, e: process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES };
  process.env.GAMO_STUDIO_OBSERVER_MAX_BYTES = String(per * 5); process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES = String(per * 4);
  try {
    let looks = 0; let refused = null;
    for (let i = 0; i < 40 && !refused; i++) { const r = await frame(true); if (r.ok) { looks++; assert.equal(r.result.observer, true); } else refused = r.error; }
    assert.ok(refused, 'the observer is refused at its quota (it does not skip the check)'); assert.equal(refused.code, 'E_SESSION'); assert.match(refused.message, /observer frames of this run/);
    assert.equal(looks, 5, 'exactly its quota of frames'); assert.ok(evidenceBytes(runDir, ['observer']) > per * 4, 'the observer holds more than the owner\'s whole budget');
    const own = await frame(false); assert.equal(own.ok, true, `the owner's capture still runs: ${JSON.stringify(own.error)}`); assert.equal(own.result.observer, false);
    const own2 = await frame(false); const own3 = await frame(false); assert.equal(own2.ok && own3.ok, true);
    const over = await frame(false); assert.equal(over.ok, false, 'the owner is still held to its own budget'); assert.match(over.error.message, /its budget is/);
  } finally { for (const [k, v] of [['GAMO_STUDIO_OBSERVER_MAX_BYTES', keep.o], ['GAMO_STUDIO_EVIDENCE_MAX_BYTES', keep.e]]) if (v === undefined) delete process.env[k]; else process.env[k] = v; }
  // the home's total: observers stop first, at 90 %, so owners keep the rest
  const keepT = process.env.GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES; const total = evidenceBytes(runDir, EVIDENCE_DIRS);
  process.env.GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES = String(Math.ceil(total / 0.95));
  try { const o = await frame(true); assert.equal(o.ok, false); assert.match(o.error.message, /observers stop at/); const w2 = await frame(false); assert.equal(w2.ok, true, JSON.stringify(w2.error)); }
  finally { if (keepT === undefined) delete process.env.GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES; else process.env.GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES = keepT; }
});

test('T-EDITOR-OBSERVER-BURST (re-review R-3): a burst of parallel observer frames is held to the quota — every frame in flight holds a reservation — on a fresh run, at the quota less one frame, and at the home\'s observer share across runs', async () => {
  const h = tmp('gs-ed23-r3-'); const runOf = (sid) => path.join(h, 'runs', sid);
  const A = S('3'); const B = S('4'); const C = S('5'); const D = S('6');
  for (const sid of [A, B, C, D]) { fs.mkdirSync(runOf(sid), { recursive: true }); fs.writeFileSync(path.join(runOf(sid), 'manifest.json'), '{}'); }
  // one picture for every frame, so each is exactly `per` bytes; the runner answers after a delay, so the calls overlap
  const png = encodePng(blank(32, 32, [9, 7, 9, 255])); const sha = crypto.createHash('sha256').update(png).digest('hex'); const per = png.length; let n = 0; let peak = 0; let flying = 0;
  const port = { get: (sid) => ({ session: sid, runtime: 'native-rendered', renderer: 'gl_compatibility' }), runDir: (sid) => runOf(sid),
    async request(sid, cmd, args) { if (cmd !== 'capture.frame') throw new Error(cmd); flying++; peak = Math.max(peak, flying); await new Promise((ok) => setTimeout(ok, 15)); fs.writeFileSync(args.path, png); flying--; n++; return { frame: String(n), tick: String(n), sha256: sha, width: 32, height: 32, first_capture_of_tick: true }; } };
  const reg = buildRegistry(); const look = (sid) => reg.invoke('capture.frame', { session: sid, observer: true }, { sessions: port, home: h });
  const burst = async (sid, count) => { const rs = await Promise.all(Array.from({ length: count }, () => look(sid))); const bad = rs.filter((r) => !r.ok); assert.ok(bad.every((r) => r.error.code === 'E_SESSION'), JSON.stringify(bad[0]?.error)); return { ok: rs.length - bad.length, refused: bad }; };
  const keep = { o: process.env.GAMO_STUDIO_OBSERVER_MAX_BYTES, t: process.env.GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES };
  process.env.GAMO_STUDIO_OBSERVER_MAX_BYTES = String(per * 5);
  try {
    // a fresh run, 40 at once (the review's probe: all 40 were written, 1.78× the quota)
    const a = await burst(A, 40);
    assert.equal(a.ok, 5, 'exactly the quota\'s frames'); assert.equal(evidenceBytes(runOf(A), ['observer']), per * 5); assert.match(a.refused[0].error.message, /observer frames of this run/);
    // at the quota less one frame: of 10 at once, one
    for (let i = 0; i < 4; i++) assert.equal((await look(B)).ok, true);
    const b = await burst(B, 10); assert.equal(b.ok, 1, 'the one frame that fits'); assert.equal(evidenceBytes(runOf(B), ['observer']), per * 5);
    // once sized, frames that fit run in parallel (the reservation does not serialise them)
    process.env.GAMO_STUDIO_OBSERVER_MAX_BYTES = String(per * 20); peak = 0;
    const c = await burst(C, 1); assert.equal(c.ok, 1); const c2 = await burst(C, 8); assert.equal(c2.ok, 8); assert.ok(peak > 1, `frames that fit were taken in parallel (peak ${peak})`);
    // the home's observer share (90 % of its total): with room for one frame, two runs' frames at once write one
    const total = evidenceBytes(runOf(A), EVIDENCE_DIRS) + evidenceBytes(runOf(B), EVIDENCE_DIRS) + evidenceBytes(runOf(C), EVIDENCE_DIRS);
    process.env.GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES = String(Math.ceil((total + per) / 0.9));
    const both = await Promise.all([burst(C, 5), burst(D, 5)]);
    assert.equal(both[0].ok + both[1].ok, 1, `one frame fits the share: ${both.map((x) => x.ok)}`);
    assert.ok([...both[0].refused, ...both[1].refused].some((r) => /observers stop at/.test(r.error.message)));
  } finally { for (const [k, v] of [['GAMO_STUDIO_OBSERVER_MAX_BYTES', keep.o], ['GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES', keep.t]]) if (v === undefined) delete process.env[k]; else process.env[k] = v; }
});

test('T-EDT-TIMELINE (the review of Step 28 round 5\'s answers): the timeline places an event on Studio\'s clock, wherever a load or a reset put the game\'s own; one look takes every page of what is new, and the page gets the script', async () => {
  const at = (f) => fs.readFileSync(new URL(`../../src/editor/app/${f}`, import.meta.url), 'utf8'); const { placeEvents, lookAtEvents } = new Function(`${at('timeline.js')}; return { placeEvents, lookAtEvents };`)();
  const places = (ticks, look) => placeEvents(ticks.map((tick) => ({ tick })), look).map((e) => e.at);
  assert.deepEqual(places([69, 163], { tick: '200', game_clock: '200', since: 0 }), [69, 163], 'one clock');
  assert.deepEqual(places([1907, 1984], { tick: '293', game_clock: '1993', since: 200 }), [207, 284], 'a load raised the game\'s clock (they lay at 3,892 of a bar 600 wide)');
  assert.deepEqual(places([90, 100], { tick: '1100', game_clock: '100', since: 1000 }), [1090, 1100], 'a reset set it back');
  assert.deepEqual(places([195, 1903], { tick: '205', game_clock: '1905', since: 190 }), [190, 203], 'one from before the load, in the same look: not outside the ticks since the last look');
  assert.deepEqual(places([110], { tick: '110', game_clock: '110', since: 900 }), [110], 'a checkpoint put Studio\'s tick back'); assert.deepEqual(places([5], { tick: '9', game_clock: null, since: 0 }), [5]);
  const page = at('index.html'); assert.ok(page.indexOf('/timeline.js') > 0 && page.indexOf('/timeline.js') < page.indexOf('/app.js'), 'the page loads it before what uses it'); assert.match(at('app.js'), /await lookAtEvents\(run, state, /);
  // a session that ran to 4,640 before anybody looked, 700 events: two pages, one look; then a reset, and a second look
  const all = Array.from({ length: 700 }, (_, k) => ({ seq: k + 1, tick: 100 + k * 6 })); let clock = { tick: '4640', game_clock: '4640' }; const asked = [];
  const run = async (id, input) => { asked.push(id); if (id === 'time.state') return { ok: true, result: clock }; const page = all.filter((e) => e.seq > input.seq).slice(0, input.limit); return { ok: true, result: { events: page, next_seq: page.at(-1)?.seq ?? input.seq, truncated: all.at(-1).seq > (page.at(-1)?.seq ?? input.seq) } }; };
  const state = { session: 's', seq: 0, seen: 0, events: [] }; assert.equal(await lookAtEvents(run, state, '4640'), 4640); assert.deepEqual([state.events.length, state.seq, state.events.every((e) => e.at === e.tick), asked], [700, 700, true, ['events.since', 'events.since', 'time.state']], 'none stands at the edge for having come second');
  all.push({ seq: 701, tick: 30 }); clock = { tick: '4700', game_clock: '50' }; await lookAtEvents(run, state, '4700'); assert.equal(state.events.at(-1).at, 4680, 'placed by the clocks of the second look'); assert.equal(await lookAtEvents(async () => ({ ok: false }), state, '4701'), null);
  // a look that breaks off on its second page takes nothing, and the next one has it all; one that ends after another session was chosen, or after another look, is dropped
  for (let k = 0; k < 600; k++) all.push({ seq: 702 + k, tick: 60 }); let n = 0; const had = [state.seq, state.events.length];
  assert.equal(await lookAtEvents(async (id, x) => (++n === 2 ? { ok: false } : run(id, x)), state, '4710'), null); assert.deepEqual([state.seq, state.events.length], had);
  const other = { ...state, events: [] }; assert.equal(await lookAtEvents(async (id, x) => { if (id === 'time.state') { other.session = 'another'; other.seq = 0; } return run(id, x); }, other, '4710'), null); assert.deepEqual([other.seq, other.events], [0, []]);
  await Promise.all([lookAtEvents(run, state, '4710'), lookAtEvents(run, state, '4710')]); assert.deepEqual([state.seq, state.events.length], [1301, 1301], 'two looks at once: each event once');
  // every script that the page asks for is handed out
  const ed = await startEditor({ home, daemon }); servers.push(ed); for (const [, src] of page.matchAll(/<script src="([^"]+)"/g)) { const r = await req(ed.port, src); assert.deepEqual([src, r.status, r.headers['content-type']], [src, 200, 'text/javascript; charset=utf-8']); }
});
