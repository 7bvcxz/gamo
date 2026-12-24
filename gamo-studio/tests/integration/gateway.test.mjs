// Step 05 acceptance on this machine (real Godot sessions of the reference sandbox):
// real runtime round trip, independent sessions, interrupted jobs, malformed commands, denied
// fixture/public access, artifact integrity, no orphan process (incl. kill -9 of the daemon).
import { tmp } from '../helpers/tmp.mjs';
import { groupMembers, environOf, listeningTcp, sleep, until } from '../helpers/procs.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import net from 'node:net'; import path from 'node:path';
import { spawnSync, spawn } from 'node:child_process';
import crypto from 'node:crypto';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { NativeSession } from '../../src/runtime/native.mjs';
import { createRun } from '../../src/workspace/home.mjs';
import { importProject, exportWeb } from '../../src/runtime/godot.mjs';
import { ENV_ALLOWLIST } from '../../src/core/proc.mjs';
import { processStart } from '../../src/workspace/lease.mjs';
import { encode } from '../../src/protocol/wire.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const SANDBOX = 'gamo-studio-reference-sandbox';
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
const gws = [];
after(async () => { for (const g of gws) await g.close(); });
function gateway(home = tmp('gs-gw-home-')) { const g = new Gateway({ registry: buildRegistry(), home }); gws.push(g); return g; }
const ok = (env) => { assert.equal(env.ok, true, JSON.stringify(env.error)); return env.result; };
const HOOKS = [{ project: SANDBOX, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] }];   // sessions that may use the runner's `block` stall
function cli(home, args) { const r = spawnSync(process.execPath, [CLI, ...args], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: home } }); let out = null; try { out = JSON.parse(r.stdout); } catch {} return { code: r.status, out, raw: r.stdout + r.stderr, err: r.stderr }; }

test('T-GW-RT: a real round trip to the reference runtime; native p95 <= 20 ms; probe from inside the game; the session uses its private user folder', async (t) => {
  const g = gateway();
  const s = ok(await g.invoke('session.start', { project: SANDBOX }));
  assert.equal(s.state, 'ready'); assert.match(s.user_data_dir, new RegExp(`/runs/${s.session}/env/data/`));
  const ping = ok(await g.invoke('session.ping', { session: s.session, count: 300 }));
  t.diagnostic(`headless ping p50 ${ping.p50_ms} ms, p95 ${ping.p95_ms} ms, max ${ping.max_ms} ms`);
  assert.ok(ping.p95_ms <= 20, `p95 ${ping.p95_ms} ms`);
  const pe = await g.invoke('session.probe', { session: s.session }); const probe = ok(pe);
  assert.equal(pe.env.renderer, `${probe.display_server}/${probe.rendering_driver}`, 'a runtime-bound command names its renderer (review 04 M3)');
  assert.equal(probe.scene, 'res://main.tscn'); assert.equal(probe.display_server, 'headless'); assert.ok(BigInt(probe.frames) > 0n);
  const fsj = JSON.parse(fs.readFileSync(path.join(g.home, 'runs', s.session, 'session.json'), 'utf8'));
  assert.equal(fsj.identity.identity_sha256, s.identity_sha256); assert.equal(fsj.hello.token, '<redacted>');
  const st = ok(await g.invoke('session.stop', { session: s.session }));
  assert.equal(st.state, 'stopped'); assert.deepEqual(st.exit, { code: 0, signal: null });
  assert.equal(st.isolation.own_game_changed, false);
  assert.deepEqual(groupMembers(s.pid), [], 'nothing of the session is left');
});

test('rendered session: an in-engine frame capture becomes a verified artifact; tampering and path escapes are refused', async () => {
  const g = gateway();
  const s = ok(await g.invoke('session.start', { project: SANDBOX, runtime: 'native-rendered', viewport: '640x360' }));
  const cap = await g.invoke('capture.frame', { session: s.session });
  const c = ok(cap); assert.equal(cap.artifacts.length, 1); assert.equal(cap.artifacts[0].sha256, c.sha256); assert.equal(c.width_px, 640);
  const got = ok(await g.invoke('artifact.get', { run: s.session, path: c.path, sha256: c.sha256 }));
  assert.equal(got.artifact.sha256, c.sha256); assert.equal(Buffer.from(got.content_base64, 'base64').subarray(1, 4).toString(), 'PNG');
  const list = ok(await g.invoke('artifact.list', { run: s.session }));
  assert.ok(list.artifacts.some((a) => a.path === c.path && a.sha256 === c.sha256));
  const runDir = path.join(g.home, 'runs', s.session);
  fs.symlinkSync('/etc/hostname', path.join(runDir, 'artifacts', 'frames', 'evil.png'));
  for (const [p, code] of [['../../../etc/passwd', 'E_PATH'], ['/etc/passwd', 'E_PATH'], ['artifacts/frames/evil.png', 'E_PATH'], ['artifacts/frames/none.png', 'E_SESSION']]) assert.equal((await g.invoke('artifact.get', { run: s.session, path: p })).error.code, code, p);
  assert.equal(fs.statSync(path.join(runDir, c.path)).mode & 0o222, 0, 'the frame artifact is read-only');
  fs.chmodSync(path.join(runDir, c.path), 0o644); fs.appendFileSync(path.join(runDir, c.path), 'tampered');   // a same-user process can still chmod
  assert.equal((await g.invoke('artifact.get', { run: s.session, path: c.path, sha256: c.sha256 })).error.code, 'E_CHECK_FAILED');
  ok(await g.invoke('session.stop', { session: s.session }));
  assert.deepEqual(groupMembers(s.pid), [], 'Godot, xvfb-run and Xvfb are gone');
});

test('independent sessions: two at once, separate runs, user folders and processes; requests do not cross; a wrong token is refused', async () => {
  const g = gateway();
  const [a, b] = await Promise.all([g.invoke('session.start', { project: SANDBOX }), g.invoke('session.start', { project: SANDBOX })]).then((es) => es.map(ok));
  assert.notEqual(a.session, b.session); assert.notEqual(a.user_data_dir, b.user_data_dir); assert.notEqual(a.pid, b.pid);
  ok(await g.invoke('session.ping', { session: a.session, count: 50 }));
  const pa = ok(await g.invoke('session.probe', { session: a.session }));
  const pb = ok(await g.invoke('session.probe', { session: b.session }));
  assert.deepEqual([pa.requests, pb.requests], [52, 2], 'each runner saw only its own requests (start probe + test requests)');
  // a rogue local client that knows the port but not the token is refused, and the session still works
  const sess = g.sessions.get(b.session).native;
  const bye = await new Promise((res) => { const c = net.createConnection(sess.port, '127.0.0.1', () => c.write(encode({ type: 'hello', protocol: '1.0', sdk: '0.1.0', token: 'x'.repeat(48), adapter: { id: 'x', version: '0', game_commit: '' }, runtime: 'native-headless' }))); let buf = ''; c.on('data', (d) => (buf += d)); c.on('close', () => res(buf)); });
  assert.ok(bye === '' || /E_PERMISSION|bye/.test(bye), bye); assert.ok(sess.rejected >= 1);
  ok(await g.invoke('session.ping', { session: b.session, count: 5 }));
  await Promise.all([a, b].map((x) => g.invoke('session.stop', { session: x.session })));
});

test('a rogue hello with the wrong token BEFORE the runner connects is refused with E_PERMISSION; the real runner is then accepted', async () => {
  const run = createRun({ home: tmp('gs-rogue-'), kind: 'test', templates: false });
  const copy = path.join(run.dir, 'copy'); fs.cpSync(path.join(STUDIO_ROOT, 'reference', 'sandbox'), copy, { recursive: true });
  assert.ok((await importProject(run, copy)).ok);
  const s = new NativeSession({ id: 'session-20261214T000000000Z-000001', run, copyDir: copy });
  const started = s.start();
  await until(() => s.port, 5000, 5);
  const reply = await new Promise((res) => { const c = net.createConnection(s.port, '127.0.0.1', () => c.write(encode({ type: 'hello', protocol: '1.0', sdk: '0.1.0', token: 'y'.repeat(48), adapter: { id: 'x', version: '0', game_commit: '' }, runtime: 'native-headless' }))); let buf = ''; c.on('data', (d) => (buf += d)); c.on('close', () => res(buf)); });
  assert.match(reply, /"code":"E_PERMISSION"/);
  await started; assert.equal(s.state, 'ready'); assert.ok((await s.request('ping')).frame);
  await s.stop();
});

test('interrupted work: a cancelled session.start job leaves nothing running; a runtime killed mid-request fails that request with E_RUNTIME', async () => {
  const g = gateway(); const jobs = g.jobPort();
  const j = jobs.submit('session.start', { project: SANDBOX }, {});
  await until(() => [...g.sessions.values()].some((s) => s.native?.pid), 60000, 20);
  const sess = [...g.sessions.values()].at(-1); const pid = sess.native.pid;
  jobs.cancel(j.job);
  const w = await jobs.wait(j.job, 60000);
  assert.equal(w.state, 'cancelled', JSON.stringify(w.envelope?.error));
  assert.ok(await until(() => groupMembers(pid).length === 0, 10000), 'the cancelled launch left processes');
  // kill the runtime while a request is outstanding
  const s = ok(await g.invoke('session.start', ...HOOKS));
  const pending = g.request(s.session, 'block', { ms: 5000 }, { timeoutMs: 15000 });
  await sleep(300); process.kill(s.pid, 'SIGKILL');
  await assert.rejects(pending, (e) => e.code === 'E_RUNTIME');
  assert.ok(await until(() => g.sessions.get(s.session).native.state === 'crashed', 5000), `state ${g.sessions.get(s.session).native.state}`);   // link-lost first, then the exit
  const st = ok(await g.invoke('session.stop', { session: s.session })); assert.equal(st.exit.signal, 'SIGKILL');
  assert.equal((await g.invoke('session.ping', { session: s.session })).error.code, 'E_SESSION');
  // restart after a crash: a fresh session of the same project, from a fresh copy
  assert.equal((await g.invoke('session.restart', { session: s.session })).error.code, 'E_PERMISSION', 'a fixture session restarts only under the fixture ceiling');
  const rs = ok(await g.invoke('session.restart', { session: s.session }, HOOKS[1]));
  assert.notEqual(rs.session, s.session); assert.equal(rs.state, 'ready'); assert.equal(rs.project, SANDBOX);
  ok(await g.invoke('session.ping', { session: rs.session, count: 3 }));
  ok(await g.invoke('session.stop', { session: rs.session }));
});

test('malformed and stalled input: the runner survives garbage lines; a timed-out request does not poison the link; unknown commands fail clearly', async () => {
  const g = gateway();
  const plain = ok(await g.invoke('session.start', { project: SANDBOX }));
  await assert.rejects(g.request(plain.session, 'block', { ms: 10 }), (e) => e.code === 'E_UNKNOWN_COMMAND', 'the stall hook exists only in fixture sessions');
  ok(await g.invoke('session.stop', { session: plain.session }));
  const s = ok(await g.invoke('session.start', ...HOOKS));
  const native = g.sessions.get(s.session).native;
  native.sendRaw('not json at all\n{"no":"type"}\n' + 'x'.repeat(10) + '\n');
  await sleep(200);
  const probe = ok(await g.invoke('session.probe', { session: s.session }));
  assert.equal(probe.malformed, 3); assert.ok(native.malformed >= 1, 'the runner reported them back');
  await assert.rejects(g.request(s.session, 'block', { ms: 1500 }, { timeoutMs: 300 }), (e) => e.code === 'E_TIMEOUT');
  ok(await g.invoke('session.ping', { session: s.session, count: 3 }));
  await assert.rejects(g.request(s.session, 'no.such.command'), (e) => e.code === 'E_UNKNOWN_COMMAND');
  // per-session mutation queue: serialized, revisioned, bounded
  const muts = Array.from({ length: 5 }, () => g.request(s.session, 'ping', {}, { mutation: true, expectedRevision: '0' }).then((r) => r.revision, (e) => e.code));
  assert.deepEqual(await Promise.all(muts), ['1', 'E_REVISION', 'E_REVISION', 'E_REVISION', 'E_REVISION']);
  const flood = await Promise.all(Array.from({ length: 40 }, () => g.request(s.session, 'block', { ms: 5 }, { mutation: true }).then(() => 'ok', (e) => e.code)));
  assert.ok(flood.filter((x) => x === 'E_SESSION').length >= 8 && flood.filter((x) => x === 'ok').length >= 1, flood.join(','));
  ok(await g.invoke('session.stop', { session: s.session }));
});

test('denied fixture access and the child environment allowlist', async () => {
  const g = gateway();
  process.env.GITHUB_TOKEN_TEST_CANARY = 'must-not-reach-the-game';
  try {
    assert.equal((await g.invoke('session.start', { project: SANDBOX, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } })).error.code, 'E_PERMISSION');
    const s = ok(await g.invoke('session.start', { project: SANDBOX, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] }));
    const env = environOf(s.pid);
    const allowed = new Set([...ENV_ALLOWLIST, 'HOME', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME', 'GAMO_STUDIO_TEST_HOOKS', 'GAMO_STUDIO_PORT', 'GAMO_STUDIO_TOKEN', 'GAMO_STUDIO_SESSION', 'GAMO_STUDIO_GAME_COMMIT', 'GAMO_STUDIO_MODE', 'GAMO_STUDIO_ADAPTER', 'GAMO_STUDIO_FIXED_FPS']);
    assert.deepEqual(Object.keys(env).filter((k) => !allowed.has(k)), [], 'only allowlisted variables reach the game');
    assert.equal(env.GAMO_STUDIO_TEST_HOOKS, '1'); assert.ok(!('GITHUB_TOKEN_TEST_CANARY' in env));
    assert.ok(env.HOME.startsWith(path.join(g.home, 'runs', s.session)));
    ok(await g.invoke('session.stop', { session: s.session }));
  } finally { delete process.env.GITHUB_TOKEN_TEST_CANARY; }
});

test('heavy-job admission is host-wide: a second gateway waits for the slot another process holds, and gives up with E_SESSION after its bound', async () => {
  const hostDir = tmp('gs-host-lease-'); const prev = process.env.GAMO_STUDIO_HOST_LEASE; process.env.GAMO_STUDIO_HOST_LEASE = hostDir;
  try {
    const { Lease } = await import('../../src/workspace/lease.mjs');
    const holder = spawn('sleep', ['3'], { stdio: 'ignore' });
    new Lease(hostDir).acquire('heavy', 'held-by-another-process', {}, { pid: holder.pid });
    const g1 = gateway(tmp('gs-gw-lease-'));                  // a different Studio home: the slot is host-wide anyway
    const t0 = Date.now(); const s = ok(await g1.invoke('session.start', { project: SANDBOX }));
    assert.ok(Date.now() - t0 >= 2000, `started after ${Date.now() - t0} ms — did not wait for the slot`);
    ok(await g1.invoke('session.stop', { session: s.session }));
    const holder2 = spawn('sleep', ['5'], { stdio: 'ignore' });
    new Lease(hostDir).acquire('heavy', 'held-again', {}, { pid: holder2.pid });
    const g2 = new Gateway({ registry: buildRegistry(), home: tmp('gs-gw-lease2-'), heavyWaitMs: 500 }); gws.push(g2);
    assert.equal((await g2.invoke('session.start', { project: SANDBOX })).error.code, 'E_SESSION');
    holder2.kill();
  } finally { if (prev === undefined) delete process.env.GAMO_STUDIO_HOST_LEASE; else process.env.GAMO_STUDIO_HOST_LEASE = prev; }
});

test('a recycled pid is never killed by reaping: identity is pid AND start time', async () => {
  const home = tmp('gs-reap-'); const g = gateway(home);
  const innocent = spawn('sleep', ['30'], { stdio: 'ignore', detached: true });
  const lease = JSON.parse(fs.existsSync(path.join(home, 'lease.json')) ? fs.readFileSync(path.join(home, 'lease.json'), 'utf8') : '{"holders":[]}');
  lease.holders.push({ kind: 'session', id: 'dead-owner', pid: 999999, start: '1', child: { pid: innocent.pid, start: String(Number(processStart(innocent.pid)) - 7) } });
  fs.writeFileSync(path.join(home, 'lease.json'), JSON.stringify(lease));
  const killed = g.reapOrphans();
  assert.deepEqual(killed, []); assert.ok(processStart(innocent.pid), 'the unrelated process is alive');
  innocent.kill();
});

test('the daemon: owner-only socket, no non-loopback listener, JSON-RPC errors keep the connection usable, and kill -9 of the daemon leaves no session process (T-GW-ORPHAN)', async (t) => {
  const home = tmp('gs-daemon-');
  ok(cli(home, ['daemon.start']).out);
  const st = cli(home, ['daemon.status']).out.result; assert.equal(st.running, true);
  assert.equal(fs.statSync(path.join(home, 'gateway.sock')).mode & 0o777, 0o600);
  const s = cli(home, ['session.start', '--project', SANDBOX, '--runtime', 'native-rendered', '--stream']);
  assert.equal(s.code, 0, s.raw); const sid = s.out.result.session; const pgid = s.out.result.pid;
  // progress streaming: the daemon pushed the start's stages before the result
  const stages = s.err.trim().split('\n').filter(Boolean).map((l) => JSON.parse(l).message);
  assert.deepEqual(stages, ['copy', 'import', 'launch', 'ready']);
  // jobs through the CLI: submit, follow, wait
  const j = cli(home, ['job.submit', '--json', JSON.stringify({ command: 'session.ping', input: { session: sid, count: 20 } })]);
  assert.equal(j.code, 0, j.raw); const job = j.out.result.job;
  const w = cli(home, ['job.wait', '--job', job, '--timeout-ms', '30000']);
  assert.equal(w.out.result.state, 'done', w.raw); assert.equal(w.out.result.envelope.result.count, 20);
  assert.equal(cli(home, ['job.list']).out.result.jobs.some((x) => x.job === job), true);
  const ping = cli(home, ['session.ping', sid, '--count', '100']).out.result; t.diagnostic(`rendered ping via daemon+CLI: p95 ${ping.p95_ms} ms (runner side)`);
  const listen = [...listeningTcp(st.pid)];
  assert.ok(listen.every((l) => l.address === '127.0.0.1'), JSON.stringify(listen));
  // raw JSON-RPC: garbage, an invalid request, then a valid one on the same connection
  const lines = await new Promise((res) => {
    const c = net.createConnection(path.join(home, 'gateway.sock')); let buf = ''; const got = [];
    c.on('connect', () => c.write('garbage\n{"jsonrpc":"2.0"}\n{"jsonrpc":"2.0","id":7,"method":"registry.list","params":{}}\n'));
    c.on('data', (d) => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { got.push(JSON.parse(buf.slice(0, i))); buf = buf.slice(i + 1); } if (got.length === 3) { c.end(); res(got); } });
  });
  assert.deepEqual(lines.map((m) => m.error?.code ?? (m.result?.ok ? 'ok' : 'x')), [-32700, -32600, 'ok']);
  assert.ok(groupMembers(pgid).length >= 2, 'Godot under xvfb-run with Xvfb');
  process.kill(st.pid, 'SIGKILL');
  const t0 = Date.now(); const gone = await until(() => groupMembers(pgid).length === 0, 15000, 250);
  t.diagnostic(`after kill -9 of the daemon: session processes gone in ${Date.now() - t0} ms`);
  assert.ok(gone, `still running after 15 s: ${JSON.stringify(groupMembers(pgid))}`);
  // the session is gone with its gateway: the CLI says so (no daemon -> in-process -> E_SESSION, exit 5, with the hint)
  const lost = cli(home, ['session.ping', sid]);
  assert.equal(lost.code, 5, lost.raw); assert.equal(lost.out.error.code, 'E_SESSION'); assert.match(lost.out.error.message, /daemon\.start/);
  const again = cli(home, ['daemon.start']); assert.equal(again.code, 0, again.raw);
  const stop = cli(home, ['daemon.stop']); assert.equal(stop.code, 0, stop.raw); assert.equal(stop.out.result.running, false);
});

test('the runner never ships: a Web export of the reference project contains no Studio SDK path or session variable', async () => {
  const run = createRun({ home: tmp('gs-pack-'), kind: 'test' });
  const copy = path.join(run.dir, 'copy'); fs.cpSync(path.join(STUDIO_ROOT, 'reference', 'sandbox'), copy, { recursive: true });
  assert.ok((await importProject(run, copy)).ok);
  const e = await exportWeb(run, copy, path.join(run.dir, 'web')); assert.ok(e.ok, JSON.stringify(e));
  const pck = fs.readFileSync(e.pck).toString('latin1');
  for (const needle of ['GAMO_STUDIO_TOKEN', 'sdk/godot/studio', 'StudioRunner', 'runner.gd']) assert.ok(!pck.includes(needle), needle);
});

test('Step 05 review: a stop during the start stops it; concurrent starts cannot pass the session cap; restart keeps the settings', async () => {
  const g = gateway();
  const starting = g.invoke('session.start', { project: SANDBOX });
  await until(() => [...g.sessions.values()].some((x) => x.state === 'starting'), 10000, 5);
  const sid = [...g.sessions.keys()].at(-1);
  const st = await g.invoke('session.stop', { session: sid }); assert.equal(st.ok, true, JSON.stringify(st.error)); assert.equal(st.result.state, 'stopped');
  const res = await starting; assert.equal(res.ok, false); assert.equal(res.error.code, 'E_CANCELLED');
  assert.equal(g.sessions.get(sid).native?.state ?? 'never', g.sessions.get(sid).native ? 'stopped' : 'never');
  const many = await Promise.all(Array.from({ length: 6 }, () => g.invoke('session.start', { project: SANDBOX })));
  const up = many.filter((e) => e.ok); assert.ok(up.length <= 4, `${up.length} sessions came up`); assert.ok(many.some((e) => e.error?.code === 'E_SESSION'));
  await Promise.all(up.map((e) => g.invoke('session.stop', { session: e.result.session })));
  const r = ok(await g.invoke('session.start', { project: SANDBOX, runtime: 'native-rendered', viewport: '640x360' }));
  const rr = ok(await g.invoke('session.restart', { session: r.session }));
  const cap = ok(await g.invoke('capture.frame', { session: rr.session })); assert.equal(cap.width_px, 640, 'the viewport survived the restart');
  ok(await g.invoke('session.stop', { session: rr.session }));
});

test('Step 05 review: a session whose own game changes its real user folder fails its stop (E_CHECK_FAILED) after stopping', async () => {
  const fakeReal = tmp('gs-fake-real-'); const keep = process.env.XDG_DATA_HOME; process.env.XDG_DATA_HOME = fakeReal;
  try {
    const own = path.join(fakeReal, 'godot', 'app_userdata', 'GAMO Studio Reference Sandbox'); fs.mkdirSync(own, { recursive: true });
    const g = gateway(); const s = ok(await g.invoke('session.start', { project: SANDBOX }));
    fs.writeFileSync(path.join(own, 'save.json'), '{}');           // what a leaking game would do
    const st = await g.invoke('session.stop', { session: s.session });
    assert.equal(st.error?.code, 'E_CHECK_FAILED'); assert.equal(st.error.details.isolation.own_game_changed, true); assert.equal(st.error.details.state, 'stopped');
    // restart after the same breach fails with the stop's report instead of dropping it (Step 07 review M-10)
    const s2 = ok(await g.invoke('session.start', { project: SANDBOX }));
    fs.writeFileSync(path.join(own, 'save2.json'), '{}');
    const rr = await g.invoke('session.restart', { session: s2.session });
    assert.equal(rr.error?.code, 'E_CHECK_FAILED'); assert.equal(rr.error.details.isolation.own_game_changed, true);
    assert.equal([...g.sessions.values()].filter((x) => x.state === 'ready').length, 0, 'no new session was started');
  } finally { if (keep === undefined) delete process.env.XDG_DATA_HOME; else process.env.XDG_DATA_HOME = keep; }
});

test('Step 07 re-check of H-05-2: the session cap holds for every gateway on one Studio home (4 + 1 → refused), and frees with a stop', async () => {
  const home = tmp('gs-cap-home-');
  const a = new Gateway({ registry: buildRegistry(), home }); const b = new Gateway({ registry: buildRegistry(), home }); gws.push(a, b);
  const started = [];
  for (let i = 0; i < 4; i++) started.push(ok(await a.invoke('session.start', { project: SANDBOX })).session);
  const fifth = await b.invoke('session.start', { project: SANDBOX });
  assert.equal(fifth.ok, false); assert.equal(fifth.error.code, 'E_SESSION'); assert.match(fifth.error.message, /per Studio home/);
  ok(await a.invoke('session.stop', { session: started.pop() }));
  const now = ok(await b.invoke('session.start', { project: SANDBOX }));
  ok(await b.invoke('session.stop', { session: now.session }));
  for (const sid of started) ok(await a.invoke('session.stop', { session: sid }));
});

test('Step 05 review: artifact.get serves only artifacts/, refuses hard links, and streams big files without loading them', async () => {
  const g = gateway(); const s = ok(await g.invoke('session.start', { project: SANDBOX })); ok(await g.invoke('session.stop', { session: s.session }));
  const runDir = path.join(g.home, 'runs', s.session); const art = path.join(runDir, 'artifacts');
  fs.writeFileSync(path.join(art, 'big.bin'), Buffer.alloc(5 << 20, 7));
  const big = ok(await g.invoke('artifact.get', { run: s.session, path: 'artifacts/big.bin', max_bytes: 1024 }));
  assert.deepEqual([big.too_large, big.content_base64, big.artifact.bytes], [true, null, 5 << 20]);
  assert.equal(big.artifact.sha256, crypto.createHash('sha256').update(Buffer.alloc(5 << 20, 7)).digest('hex'));
  assert.equal((await g.invoke('artifact.get', { run: s.session, path: 'session.json' })).error.code, 'E_PATH', 'outside artifacts/');
  fs.linkSync(path.join(runDir, 'manifest.json'), path.join(art, 'hard.json'));
  assert.equal((await g.invoke('artifact.get', { run: s.session, path: 'artifacts/hard.json' })).error.code, 'E_PATH', 'a hard link');
});

test('Step 05 review: a stopped (SIGSTOP) daemon is reported by the CLI after its silence bound, not waited on for minutes', async () => {
  const home = tmp('gs-daemon-stop-');
  ok(cli(home, ['daemon.start']).out);
  const pid = JSON.parse(fs.readFileSync(path.join(home, 'gateway.pid'), 'utf8')).pid;
  process.kill(pid, 'SIGSTOP');
  try {
    const t0 = Date.now();
    const r = spawnSync(process.execPath, [CLI, 'session.list', '--no-log'], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: home, GAMO_STUDIO_DAEMON_SILENCE_MS: '3000' }, timeout: 30000 });
    assert.ok(Date.now() - t0 < 15000, `took ${Date.now() - t0} ms`); assert.equal(r.status, 5, r.stdout); assert.match(JSON.parse(r.stdout).error.message, /sent nothing/);
  } finally { process.kill(pid, 'SIGCONT'); cli(home, ['daemon.stop']); }
});

