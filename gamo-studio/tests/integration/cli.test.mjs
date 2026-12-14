// Step 06 acceptance from an actual terminal: the CLI runs under a pseudo-terminal (`script`), so
// any prompt, TTY-dependent output or lost Ctrl-C would show. Real daemon, real sessions of the
// reference sandbox: invalid flags, Ctrl-C cancellation, verified files, a vanished gateway.
import { tmp } from '../helpers/tmp.mjs';
import { groupMembers, sleep, until } from '../helpers/procs.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path'; import crypto from 'node:crypto';
import { spawn, spawnSync } from 'node:child_process';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
const SANDBOX = 'gamo-studio-reference-sandbox';
const home = tmp('gs-cli-term-');
const q = (s) => `'${s.replace(/'/g, `'\\''`)}'`;
const cmdline = (args) => [process.execPath, CLI, ...args].map(q).join(' ');
/** Run the CLI inside a pseudo-terminal. Returns {code, text} (stdout and stderr merged by the tty). */
function term(args, { input } = {}) {
  const r = spawnSync('script', ['-qec', cmdline(args), '/dev/null'], { encoding: 'utf8', input, env: { ...process.env, GAMO_STUDIO_HOME: home, TERM: 'xterm' } });
  return { code: r.status, text: r.stdout.replace(/\r/g, '') };
}
/** Start the CLI in a pseudo-terminal and keep a handle (to type Ctrl-C). */
function termAsync(args) {
  const child = spawn('script', ['-qfec', cmdline(args), '/dev/null'], { env: { ...process.env, GAMO_STUDIO_HOME: home, TERM: 'xterm' }, stdio: ['pipe', 'pipe', 'pipe'] });
  const h = { child, text: '', code: null }; live.add(child); child.on('exit', () => live.delete(child)); child.stdout.on('data', (d) => (h.text += d.toString().replace(/\r/g, '')));
  h.done = new Promise((ok) => child.on('exit', (c) => { h.code = c; ok(); }));
  return h;
}
/** The envelope in terminal output: the last JSON value that starts a line and runs to the end (pretty or one line). */
function envelopeIn(text) {
  const t = text.trimEnd(); const starts = [...t.matchAll(/(^|\n)\{/g)].map((m) => m.index + m[1].length);
  for (const i of starts) { try { const v = JSON.parse(t.slice(i)); if (v && typeof v === 'object' && 'ok' in v) return v; } catch {} }
  for (const i of starts.reverse()) { const line = t.slice(i).split('\n')[0]; try { const v = JSON.parse(line); if (v && 'ok' in v) return v; } catch {} }
  throw new Error(`no envelope in terminal output:\n${text.slice(-800)}`);
}
const live = new Set();
after(() => { for (const c of live) c.kill('SIGKILL'); spawnSync(process.execPath, [CLI, 'daemon.stop', '--no-log'], { env: { ...process.env, GAMO_STUDIO_HOME: home } }); });

test('in a terminal: discovery, help and invalid flags behave exactly as in a pipe (no prompt, same exit codes)', () => {
  const list = term(['registry.list', '--ndjson']); assert.equal(list.code, 0); assert.ok(envelopeIn(list.text).result.commands.length > 20);
  const help = term(['help', 'session.start']); assert.equal(help.code, 0); assert.match(help.text, /usage: gstudio session.start --project <string>/);
  for (const [args, code] of [[['session.start'], 2], [['session.start', '--project'], 2], [['registry.list', '--allow', 'everything'], 2], [['nope'], 2], [['run.clean', '--keep-last', '1'], 4]]) {
    const r = term(args); assert.equal(r.code, code, `${args.join(' ')}\n${r.text}`); assert.equal(envelopeIn(r.text).ok, false);
  }
});

test('in a terminal: Ctrl-C cancels a session start in the daemon; nothing of it keeps running', async (t) => {
  assert.equal(term(['daemon.start', '--no-log']).code, 0);
  const h = termAsync(['session.start', '--project', SANDBOX, '--stream', '--no-log']);
  assert.ok(await until(() => /"message":"(import|launch)"/.test(h.text), 60000, 20), h.text);
  h.child.stdin.write('\x03');                 // the terminal's Ctrl-C
  const t0 = Date.now(); await Promise.race([h.done, sleep(60000)]);
  assert.ok(h.code !== null, `the CLI did not exit within 60 s of Ctrl-C:\n${h.text.slice(-1500)}`); t.diagnostic(`exited ${Date.now() - t0} ms after Ctrl-C`);
  const env = envelopeIn(h.text);
  assert.equal(env.error?.code, 'E_CANCELLED', h.text); assert.equal(h.code, 1);
  const sessions = JSON.parse(spawnSync(process.execPath, [CLI, 'daemon.status', '--ndjson', '--no-log'], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: home } }).stdout).result.sessions;
  for (const s of sessions) if (s.pid) assert.ok(await until(() => groupMembers(s.pid).length === 0, 10000), `session ${s.session} still has processes`);
});

test('in a terminal: a captured frame is fetched to a file and verified; a gateway that vanishes mid-command is reported, not hung', async () => {
  const st = term(['session.start', '--project', SANDBOX, '--runtime', 'native-rendered', '--ndjson', '--no-log']); assert.equal(st.code, 0, st.text);
  const sid = envelopeIn(st.text).result.session;
  const cap = envelopeIn(term(['capture.frame', sid, '--ndjson', '--no-log']).text); assert.equal(cap.ok, true, JSON.stringify(cap));
  const file = path.join(home, 'frame.png');
  const got = term(['artifact.get', '--run', sid, '--path', cap.result.path, '--output', file, '--ndjson', '--no-log']);
  assert.equal(got.code, 0, got.text); assert.match(got.text, /verified/);
  const nodir = term(['artifact.get', '--run', sid, '--path', cap.result.path, '--output', path.join(home, 'no', 'such', 'f.png'), '--ndjson', '--no-log']);
  assert.equal(nodir.code, 2, nodir.text); assert.equal(envelopeIn(nodir.text).error.code, 'E_PATH'); assert.ok(!/\n\s+at /.test(nodir.text), 'no stack trace');
  assert.equal(crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'), cap.result.sha256);
  // the daemon is killed while a long command waits on it
  const pid = JSON.parse(fs.readFileSync(path.join(home, 'gateway.pid'), 'utf8')).pid;
  const h = termAsync(['session.ping', sid, '--count', '2000', '--no-log']);
  await sleep(1500); process.kill(pid, 'SIGKILL');
  await Promise.race([h.done, sleep(30000)]); assert.ok(h.code !== null, `the CLI hung after the daemon died:\n${h.text.slice(-1500)}`);
  const env = envelopeIn(h.text); assert.equal(env.error?.code, 'E_SESSION', h.text); assert.match(env.error.message, /daemon did not answer/); assert.equal(h.code, 5);
  const pgid = envelopeIn(st.text).result.pid;
  assert.ok(await until(() => groupMembers(pgid).length === 0, 15000), 'the session died with its gateway (watchdog)');
});

test('Step 06 review: a logged session workflow replays as a batch — the new session id replaces the old one; a failed replay stops the session it started', async () => {
  const r = (args) => term([...args, '--ndjson']);
  assert.equal(r(['daemon.start', '--no-log']).code, 0);
  const st = envelopeIn(r(['session.start', '--project', SANDBOX]).text); assert.equal(st.ok, true, JSON.stringify(st.error));
  const old = st.result.session;
  assert.equal(envelopeIn(r(['session.ping', old, '--count', '3']).text).ok, true);
  assert.equal(envelopeIn(r(['session.stop', old]).text).ok, true);
  const log = fs.readFileSync(path.join(home, 'logs', 'commands.ndjson'), 'utf8').trim().split('\n').map((l) => JSON.parse(l)).filter((l) => ['session.start', 'session.ping', 'session.stop'].includes(l.command) && (l.result_ids?.session === old || l.input.session === old));
  assert.deepEqual(log.map((l) => l.command), ['session.start', 'session.ping', 'session.stop']);
  fs.writeFileSync(path.join(home, 'replay.ndjson'), log.map((l) => JSON.stringify(l)).join('\n') + '\n');
  const rep = envelopeIn(r(['batch', path.join(home, 'replay.ndjson'), '--no-log']).text);
  assert.equal(rep.ok, true, JSON.stringify(rep.error)); assert.equal(rep.result.passed, 3);
  const fresh = rep.result.id_map[old]; assert.ok(fresh && fresh !== old, 'the replay mapped the old session id to its own');
  // a replay that fails after its start: the session it started is stopped
  fs.writeFileSync(path.join(home, 'bad.ndjson'), [JSON.stringify(log[0]), JSON.stringify({ command: 'session.ping', input: { session: old, count: 0 } })].join('\n') + '\n');
  const bad = envelopeIn(r(['batch', path.join(home, 'bad.ndjson'), '--no-log']).text);
  assert.equal(bad.ok, false); assert.equal(bad.error.details.stopped_sessions.length, 1); assert.equal(bad.error.details.stopped_sessions[0].ok, true);
  const out = r(['artifact.get', '--run', fresh, '--path', 'artifacts/x', '--output', path.join(home, 'no', 'such', 'dir', 'f.png')]);
  assert.equal(envelopeIn(out.text).ok, false, 'no stack trace for a bad --output');
  term(['daemon.stop', '--no-log']);
});
