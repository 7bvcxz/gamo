// Step 17 (#213) acceptance — the reference game's data (data/content.json, data/strings.json), changed through the
// CLI as one transaction: the dash cooldown, the exit's price, the landmark's asset and a block's area; new sessions
// show each change in play, running ones keep what they were built with (and are named), and the revert restores
// the exact bytes and the old play. Refused: dangling references, invalid units, role violations, a stale revision,
// a transaction that fails half-way (rolled back), and authoring without the permission. After a change the game
// still runs tick for tick the same in step mode and at 10x and 20x. The adapter's own migration v1 → v2.
// The repository's data files are restored in `finally` whatever happens. Normative: architecture/CONTENT.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync, spawn } from 'node:child_process';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { faults, canonicalJson } from '../../src/core/content.mjs';
import { decodePng } from '../../src/core/png.mjs';

const REF = 'gamo-studio-reference-sandbox';
const DATA = path.join(STUDIO_ROOT, 'reference', 'sandbox', 'data'); const FILES = ['content.json', 'strings.json'].map((f) => path.join(DATA, f));
const ORIGINAL = FILES.map((f) => fs.readFileSync(f)); const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const restore = () => FILES.forEach((f, i) => { if (Buffer.compare(fs.readFileSync(f), ORIGINAL[i]) !== 0) fs.writeFileSync(f, ORIGINAL[i]); });
const AUTH = { ceiling: ['read', 'capture', 'input', 'control', 'authoring'] };
const LEVEL1 = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
const home = tmp('gs-c17-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { restore(); await g.close(); });
const live = new Set();
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); restore(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio'); const env = { ...process.env, GAMO_STUDIO_HOME: home };
const cli = (args) => JSON.parse(spawnSync(process.execPath, [CLI, ...args, '--ndjson', '--no-log'], { encoding: 'utf8', env, timeout: 60000 }).stdout.trim().split('\n').at(-1));
async function start(extra = {}) { const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra })).session; live.add(sid); return sid; }
const stopS = async (sid) => { live.delete(sid); await g.invoke('session.stop', { session: sid }); };
/** A measure in a session of its own, stopped after (a gateway runs at most 4 live sessions). */
const fresh = async (fn, extra) => { const sid = await start(extra); try { return await fn(sid); } finally { await stopS(sid); } };
const val = async (sid, select) => ok(await g.invoke('state.get', { session: sid, select })).state.value;
/** What the game does with its data: dashes from two presses 12 ticks apart; the route's exit; the block a walk right meets. */
async function play(sid) {
  for (const t of [1, 13]) ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: String(t) }));
  ok(await g.invoke('time.advance', { session: sid, ticks: 30 })); const dashes = await val(sid, 'player.dashes');
  return { dashes };
}
async function route(sid) {
  let t = 1; for (const [a, n] of LEVEL1) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; }
  ok(await g.invoke('time.advance', { session: sid, ticks: 360 }));
  return { level: await val(sid, 'level'), exit: ok(await g.invoke('events.tail', { session: sid, limit: 100 })).events.some((e) => e.kind === 'exit') };
}
async function walkRight(sid) { ok(await g.invoke('input.send', { session: sid, action: 'move_right', kind: 'hold', hold_ticks: 120, tick: '1' })); ok(await g.invoke('time.advance', { session: sid, ticks: 130 })); return Math.round(await val(sid, 'player.x')); }
async function beaconColour(sid) {
  ok(await g.invoke('time.advance', { session: sid, ticks: 3 })); const shot = ok(await g.invoke('capture.screenshot', { session: sid }));
  const run = ok(await g.invoke('session.get', { session: sid })).run; const pic = decodePng(fs.readFileSync(path.join(home, 'runs', run, shot.path)));
  const b = ok(await g.invoke('entity.inspect', { session: sid, id: 'beacon' })).state; const m = shot.metadata.world_to_image; const x = Math.round(m[0] * b.x + m[4]); const y = Math.round(m[3] * b.y + m[5]);
  let magenta = 0; let cyan = 0; for (let dy = -5; dy <= 5; dy++) for (let dx = -5; dx <= 5; dx++) { const o = ((y + dy) * pic.w + (x + dx)) * 4; const [r, gg, bb] = [pic.px[o], pic.px[o + 1], pic.px[o + 2]]; if (r > 200 && gg < 60 && bb > 200) magenta++; if (r < 60 && gg > 200 && bb > 200) cyan++; }
  return magenta > cyan ? 'magenta' : cyan > magenta ? 'cyan' : 'none';
}

test('T-CNT-RUNTIME: cooldown, price, asset and area changed through the CLI as one transaction show in new sessions (not in a running one, which is named); the revert restores the exact bytes and the old play', async () => {
  try {
    const old = await start();   // built before the change: keeps its values
    const nd = await start({ include_dirty: false });   // a copy of the commit (the default): a working-tree change never reaches it
    const base = { dashes: (await fresh(play)).dashes, route: await fresh(route), wall: await fresh(walkRight), beacon: await fresh(beaconColour, { runtime: 'native-rendered', viewport: '640x360' }) };
    assert.deepEqual(base, { dashes: 1, route: { level: 2, exit: true }, wall: 292, beacon: 'magenta' }, 'the data as shipped');
    assert.equal(ok(await g.invoke('entity.inspect', { session: old, id: 'ui:dash' })).state.text, 'DASH');
    const rev = cli(['content.get', '--project', REF]); assert.equal(rev.ok, true, JSON.stringify(rev.error));
    const changes = [{ path: '/player/dash_cooldown_ticks', value: 10, unit: 'ticks' }, { path: '/levels/0/exit/price_coins', value: 4, unit: 'coins' },
      { path: '/landmark/asset', value: 'res://assets/beacon_alt.png' }, { path: '/levels/0/blocks/0/rect', value: [420, 140, 40, 80], unit: 'px' }, { file: 'strings', path: '/strings/dash_button', value: 'GO' }];
    const denied = cli(['content.apply', '--project', REF, '--json', JSON.stringify({ changes, expected_revision: rev.result.revision, reason: 'tuning' })]);
    assert.equal(denied.ok, false); assert.equal(denied.error.code, 'E_PERMISSION', 'authoring needs --allow authoring');
    const dry = cli(['content.apply', '--project', REF, '--json', JSON.stringify({ changes, expected_revision: rev.result.revision, reason: 'tuning' }), '--allow', 'authoring', '--dry-run']);
    assert.equal(dry.ok, true, JSON.stringify(dry.error)); assert.equal(dry.result.applied, false); assert.deepEqual(FILES.map((f) => sha(fs.readFileSync(f))), ORIGINAL.map(sha), 'a dry run changes nothing');
    const ap = cli(['content.apply', '--project', REF, '--json', JSON.stringify({ changes, expected_revision: rev.result.revision, reason: 'tuning' }), '--allow', 'authoring']);
    assert.equal(ap.ok, true, JSON.stringify(ap.error)); assert.equal(ap.result.applied, true); assert.equal(ap.result.files.length, 2, 'both files, one transaction');
    assert.equal(ap.result.takes_effect.reload, 'restart');
    const now = ok(await g.invoke('content.plan', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 10 }] })).takes_effect;
    assert.ok(now.stale_sessions.includes(old), 'a session running since before the change is named as keeping the old values');
    // review M-1: the CLI, in a process of its own, names it too (from the home's session lease), only live sessions of
    // this project, and the session itself is told
    const viaCli = cli(['content.plan', '--project', REF, '--json', JSON.stringify({ changes: [{ path: '/player/dash_cooldown_ticks', value: 10 }] })]);
    assert.equal(viaCli.ok, true, JSON.stringify(viaCli.error)); assert.deepEqual(viaCli.result.takes_effect.stale_sessions.sort(), [old, nd].sort());
    assert.equal(ok(await g.invoke('session.get', { session: old })).content_stale?.transaction, ap.result.transaction, 'the session view says a change came after it');
    assert.equal((await play(old)).dashes, 1, 'and it does: no partial live update');
    // review M-2: the advice, as written — a session started with include_dirty picks the change up at its restart; one
    // started from the commit does not (it would after a commit)
    const how = Object.fromEntries(now.sessions.map((x) => [x.session, x]));
    assert.deepEqual([how[old].include_dirty, how[nd].include_dirty], [true, false]); assert.match(how[nd].picks_up, /committed/);
    // a restart is a new session (a new id) of the same input
    const restart = async (sid) => { live.delete(sid); const r = ok(await g.invoke('session.restart', { session: sid })).session; live.add(r); return r; };
    const old2 = await restart(old); const nd2 = await restart(nd);
    assert.equal((await play(old2)).dashes, 2, 'restarted with include_dirty: the new cooldown');
    assert.equal((await play(nd2)).dashes, 1, 'restarted from the commit: the committed cooldown, as the advice says');
    await stopS(nd2); await stopS(old2);
    const after = { dashes: (await fresh(play)).dashes, route: await fresh(route), wall: await fresh(walkRight), beacon: await fresh(beaconColour, { runtime: 'native-rendered', viewport: '640x360' }) };
    assert.deepEqual(after, { dashes: 2, route: { level: 1, exit: false }, wall: 412, beacon: 'cyan' }, 'every change shows in play');
    assert.equal(await fresh(async (s) => ok(await g.invoke('entity.inspect', { session: s, id: 'ui:dash' })).state.text), 'GO', 'the UI string from strings.json');
    // the revert: the exact bytes, and the old play
    const rv = cli(['content.revert', '--project', REF, '--json', JSON.stringify({ transaction: ap.result.transaction, expected_revision: ap.result.new_revision }), '--allow', 'authoring']);
    assert.equal(rv.ok, true, JSON.stringify(rv.error)); assert.equal(rv.result.new_revision, rev.result.revision);
    assert.deepEqual(FILES.map((f) => sha(fs.readFileSync(f))), ORIGINAL.map(sha), 'byte for byte');
    const back = { dashes: (await fresh(play)).dashes, route: await fresh(route), wall: await fresh(walkRight) };
    assert.deepEqual(back, { dashes: 1, route: { level: 2, exit: true }, wall: 292 });
    const h = ok(await g.invoke('content.history', { project: REF })).entries;
    assert.deepEqual(h.map((e) => [e.kind, e.outcome]), [['apply', 'committed'], ['revert', 'committed']]); assert.equal(h[0].reason, 'tuning'); assert.equal(h[1].reverts, ap.result.transaction);
    // review L-3: the revert's audit carries the op of every change
    const aud = fs.readFileSync(path.join(home, 'content', REF, 'audit.ndjson'), 'utf8').trim().split('\n').map((l) => JSON.parse(l)).filter((a) => a.kind === 'revert');
    assert.ok(aud.length && aud.every((a) => a.changes.every((c) => ['set', 'add', 'remove'].includes(c.op))), JSON.stringify(aud.map((a) => a.changes)));
  } finally { restore(); }
});

test('T-CNT-REFUSE: dangling references, invalid units, role violations and a stale revision are refused with nothing written; a transaction that fails half-way is rolled back; a hand edit outside Studio is never overwritten', async () => {
  try {
    const rev = ok(await g.invoke('content.get', { project: REF })).revision; const apply = (changes, r = rev, opts = AUTH) => g.invoke('content.apply', { project: REF, changes, expected_revision: r, reason: 'test' }, opts);
    const e1 = err(await apply([{ path: '/levels/0/exit/next', value: 'level-9' }]), 'E_CHECK_FAILED'); assert.ok(e1.details.problems.some((p) => p.code === 'dangling_ref'));
    err(await apply([{ path: '/landmark/asset', value: 'res://assets/nope.png' }]), 'E_CHECK_FAILED');
    assert.equal(err(await apply([{ path: '/player/dash_cooldown_ticks', value: 0.5 }]), 'E_SCHEMA').details.violation, 'unit');
    assert.equal(err(await apply([{ path: '/player/dash_cooldown_ticks', value: 1, unit: 's' }]), 'E_SCHEMA').details.violation, 'unit');
    assert.equal(err(await apply([{ path: '/levels/0/id', value: 'first' }]), 'E_SCHEMA').details.violation, 'role');
    err(await apply([{ path: '/player/dash_cooldown_ticks', value: 10 }], 'f'.repeat(64)), 'E_REVISION');
    assert.deepEqual(FILES.map((f) => sha(fs.readFileSync(f))), ORIGINAL.map(sha), 'nothing written by any refusal');
    // a two-file change whose second file fails to be replaced: the first is put back
    faults.renameFailAt = 1;
    const e2 = err(await apply([{ path: '/player/dash_cooldown_ticks', value: 12 }, { file: 'strings', path: '/strings/coin_toast', value: '+1!' }]), 'E_RUNTIME');
    assert.equal(e2.details.rolled_back, true); assert.equal(e2.details.intact, true);
    assert.deepEqual(FILES.map((f) => sha(fs.readFileSync(f))), ORIGINAL.map(sha), 'both files as they were');
    assert.equal(fs.readdirSync(DATA).filter((n) => n.includes('studio-')).length, 0, 'no temporary left');
    assert.deepEqual(ok(await g.invoke('content.history', { project: REF })).entries.at(-1).outcome, 'rolled_back');
    // an edit by hand (outside Studio): the revision moves, the old one is refused, the local change is reported
    const doc = JSON.parse(ORIGINAL[0]); doc.player.speed_px_s = 200; fs.writeFileSync(FILES[0], canonicalJson(doc));
    const got = ok(await g.invoke('content.get', { project: REF })); assert.notEqual(got.revision, rev);
    // against the committed file (or 'untracked' before the data is committed): never taken for Studio's own write
    const lc = got.local_changes.find((c) => c.file === 'content'); assert.ok(lc && lc.state !== 'changed by Studio', JSON.stringify(got.local_changes));
    err(await apply([{ path: '/player/dash_cooldown_ticks', value: 10 }]), 'E_REVISION');
    assert.equal(JSON.parse(fs.readFileSync(FILES[0], 'utf8')).player.speed_px_s, 200, 'the hand edit is kept');
  } finally { faults.renameFailAt = null; restore(); }
});

test('T-CNT-SPEEDS: after a change (cooldown 10, the block moved) the game runs tick for tick the same in step mode and at 10x and 20x', async () => {
  try {
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 10 }, { path: '/levels/0/blocks/0/rect', value: [420, 140, 40, 80] }], expected_revision: rev, reason: 'speed test' }, AUTH));
    const run = async (mode, speed) => {
      const sid = await start({ mode });
      let t = 1; for (const [a, n] of LEVEL1) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; }
      for (const k of [20, 32, 44, 90]) ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: String(k) }));
      if (speed) ok(await g.invoke('time.set', { session: sid, speed }));
      ok(await g.invoke('time.advance', { session: sid, until: { path: 'tick', op: '>=', value: 300 }, max_ticks: 400 }));
      const h = ok(await g.invoke('state.hash', { session: sid })); const d = await val(sid, 'player.dashes'); live.delete(sid); await g.invoke('session.stop', { session: sid }); return { tick: h.tick, sha256: h.sha256, dashes: d };
    };
    const step = await run('step'); const x10 = await run('engine-fixed-step', '10'); const x20 = await run('engine-fixed-step', '20');
    assert.equal(step.dashes, 4, 'the faster cooldown lets every press dash');
    assert.deepEqual([x10, x20], [step, step], 'the same state at tick 300 at every speed');
  } finally { restore(); }
});

test('T-CNT-MIGRATE-SCHEMA: an old-format (v1) data file is brought to the current format (3) by the adapter\'s own migrations; Step 18\'s file (labelled 2) becomes the shipped file byte for byte; a dry run shows the plan; the schema lists every field with its role and unit; the CLI\'s answers are the registry\'s', async () => {
  try {
    const { migrations } = await import(path.join(STUDIO_ROOT, 'reference', 'adapter', 'content.migrations.mjs'));
    const chain = (doc) => { let x = doc; for (const m of migrations.content) if (x.format_version === m.from) x = m.migrate(x); return x; };
    const fx = (n) => JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'content', n), 'utf8'));
    const v2 = fx('content-a33f064e-v2.json'); const v1 = structuredClone(v2);
    v1.format_version = 1; const { dash_cooldown_ticks: cd, ...pl } = v1.player; v1.player = { ...pl, dash_cooldown_s: cd / 60 };
    v1.levels = v1.levels.map((l) => { const { price_coins: p, ...ex } = l.exit; return { ...l, exit: { ...ex, coins_needed: p } }; });
    fs.writeFileSync(FILES[0], canonicalJson(v1));
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    const dry = ok(await g.invoke('content.migrate', { project: REF, expected_revision: rev }, { ...AUTH, dryRun: true }));
    assert.equal(dry.applied, false); assert.ok(dry.diff.some((d) => d.path === '/format_version' && d.before === 1 && d.after === 3));
    const m = ok(await g.invoke('content.migrate', { project: REF, expected_revision: rev }, AUTH)); assert.equal(m.applied, true);
    assert.equal(fs.readFileSync(FILES[0], 'utf8'), canonicalJson(chain(structuredClone(v2))), 'v1 → v3: Step 17\'s data with the game\'s default cap (99)');
    // Step 18's file, labelled 2 but carrying the cap: migrated, it is the shipped file byte for byte (review M-5)
    fs.writeFileSync(FILES[0], canonicalJson(fx('content-f94ed6c8-v2-with-cap.json')));
    const rev2 = ok(await g.invoke('content.get', { project: REF })).revision;
    ok(await g.invoke('content.migrate', { project: REF, expected_revision: rev2 }, AUTH));
    assert.equal(sha(fs.readFileSync(FILES[0])), sha(ORIGINAL[0]), 'Step 18\'s file → the shipped file, byte for byte');
    // the schema: every field with its role and unit, and the migration path
    const s = ok(await g.invoke('content.schema', { project: REF }));
    const f = Object.fromEntries(s.fields.map((x) => [`${x.file}:${x.path}`, [x.role, x.unit]]));
    assert.deepEqual(f['content:/player/dash_cooldown_ticks'], ['balance', 'ticks']); assert.deepEqual(f['content:/levels/*/id'], ['id', null]); assert.deepEqual(f['content:/levels/*/blocks/*/rect'], ['area', 'px']);
    assert.deepEqual(s.migrations, { content: ['1 → 2', '2 → 3'] }); assert.equal(s.reload, 'restart');
    for (const [cmd, args] of [['content.schema', { project: REF }], ['content.list', { project: REF, kind: 'coins' }], ['content.get', { project: REF, path: '/player' }], ['content.validate', { project: REF }]]) {
      const a = cli([cmd, '--json', JSON.stringify(args)]); assert.equal(a.ok, true, JSON.stringify(a.error)); assert.deepEqual(a.result, ok(await g.invoke(cmd, args)), cmd);
    }
    assert.deepEqual(ok(await g.invoke('content.list', { project: REF, kind: 'coins' })).entities.map((e) => e.id), ['coin-1a', 'coin-1b', 'coin-1c', 'coin-2a', 'coin-2b']);
  } finally { restore(); }
});

const CHILD = path.join(STUDIO_ROOT, 'tests', 'fixtures', 'content_child.mjs');
const child = (h, rev, changes, dieAt) => new Promise((resolve) => {
  const p = spawn(process.execPath, [CHILD, STUDIO_ROOT, h, rev, JSON.stringify(changes), ...(dieAt ? [String(dieAt)] : [])], { stdio: ['ignore', 'pipe', 'pipe'] });
  let out = ''; let errOut = ''; p.stdout.on('data', (d) => { out += d; }); p.stderr.on('data', (d) => { errOut += d; });
  p.on('close', (code, signal) => resolve({ code, signal, result: out.trim() ? JSON.parse(out.trim().split('\n').at(-1)) : null, stderr: errOut }));
});
const temps = () => fs.readdirSync(DATA).filter((n) => n.includes('.studio-'));
const auditOf = (h) => { const f = path.join(h, 'content', REF, 'audit.ndjson'); return fs.existsSync(f) ? fs.readFileSync(f, 'utf8').trim().split('\n').map((l) => JSON.parse(l)) : []; };

test('T-CNT-CRASH (review H-1; delta N-1): a writer killed between its two renames leaves one file changed and a temporary; a read changes nothing and says a recovery is pending; an edit made after the crash is kept; the next write, from another Studio home, puts back only what the dead writer put there, removes the temporary, marks its transaction and audits it in both homes', async () => {
  try {
    const childHome = tmp('gs-c17-child-'); const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    const r = await child(childHome, rev, [{ path: '/player/dash_cooldown_ticks', value: 13 }, { file: 'strings', path: '/strings/coin_toast', value: '+1!' }], 2);
    assert.equal(r.signal, 'SIGKILL', r.stderr);
    assert.deepEqual(FILES.map((f, i) => Buffer.compare(fs.readFileSync(f), ORIGINAL[i]) !== 0), [true, false], 'killed between the renames: content.json changed, strings.json not');
    assert.equal(temps().length, 1, 'its temporary is left in the game folder');
    // a read: pending, nothing written
    const half = fs.readFileSync(FILES[0]); const got = ok(await g.invoke('content.get', { project: REF }));
    assert.equal(got.pending_recovery, true); assert.equal(Buffer.compare(fs.readFileSync(FILES[0]), half), 0, 'a read changes no file');
    // an edit made after the crash, in the file the dead writer never replaced
    const s2 = JSON.parse(ORIGINAL[1]); s2.strings.dash_button = 'RUN'; const edited = canonicalJson(s2); fs.writeFileSync(FILES[1], edited);
    // the next write recovers first; its revision is then not the one read, so it is refused and says what was put back
    const e = err(await g.invoke('content.apply', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 12 }], expected_revision: got.revision, reason: 'after the crash' }, AUTH), 'E_REVISION');
    assert.equal(e.details.recovered?.outcome, 'rolled_back (recovered)', JSON.stringify(e.details));
    assert.equal(sha(fs.readFileSync(FILES[0])), sha(ORIGINAL[0]), 'what the dead writer put there is put back');
    assert.equal(fs.readFileSync(FILES[1], 'utf8'), edited, 'the edit made after the crash is kept');
    assert.ok(e.details.recovered.kept_changed_since.some((p) => p.endsWith('strings.json')), 'and named');
    assert.deepEqual(temps(), [], 'no temporary left');
    const txDir = path.join(childHome, 'content', REF, 'tx'); const rec = JSON.parse(fs.readFileSync(path.join(txDir, fs.readdirSync(txDir)[0]), 'utf8'));
    assert.deepEqual([rec.state, !!rec.recovered], ['rolled_back', true], 'the writer\'s record says what happened to it');
    assert.ok(auditOf(childHome).some((a) => a.outcome === 'rolled_back (recovered)'), 'the writer\'s home audits it');
    assert.ok(auditOf(home).some((a) => a.outcome === 'rolled_back (recovered)'), 'and so does the home that recovered it');
    // read again, the change applies
    const rev2 = ok(await g.invoke('content.get', { project: REF })).revision;
    assert.equal(ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 12 }], expected_revision: rev2, reason: 'after the recovery' }, AUTH)).applied, true);
  } finally { restore(); }
});

test('T-CNT-LOCAL-REVERTS (review R03, R07, R08; delta N-4): Studio\'s own writes are "changed by Studio", a hand edit is "changed outside Studio"; a revert over a later change is refused, and a transaction is reverted once; a session made stale by a change is cleared when that change is reverted', async () => {
  try {
    const sid = await start();
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    const a = ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 11 }], expected_revision: rev, reason: 'change a' }, AUTH));
    const lc = ok(await g.invoke('content.get', { project: REF })).local_changes.find((x) => x.file === 'content');
    assert.equal(lc.state, 'changed by Studio');
    assert.equal(ok(await g.invoke('session.get', { session: sid })).content_stale?.transaction, a.transaction);
    const b = ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 12 }], expected_revision: a.new_revision, reason: 'change b' }, AUTH));
    err(await g.invoke('content.revert', { project: REF, transaction: a.transaction, expected_revision: b.new_revision }, AUTH), 'E_REVISION');
    const rb = ok(await g.invoke('content.revert', { project: REF, transaction: b.transaction, expected_revision: b.new_revision }, AUTH));
    assert.match(err(await g.invoke('content.revert', { project: REF, transaction: b.transaction, expected_revision: rb.new_revision }, AUTH), 'E_CHECK_FAILED').message, /already reverted/);
    const ra = ok(await g.invoke('content.revert', { project: REF, transaction: a.transaction, expected_revision: rb.new_revision }, AUTH));
    assert.equal(ra.new_revision, rev, 'back to what the session was built with');
    // the session was last marked by b's revert (a change after a); reverting a, whose mark it no longer carries, marks it again
    // — so clear it the direct way: a change and its own revert
    const c = ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 14 }], expected_revision: ra.new_revision, reason: 'change c' }, AUTH));
    assert.equal(ok(await g.invoke('session.get', { session: sid })).content_stale?.transaction, c.transaction);
    ok(await g.invoke('content.revert', { project: REF, transaction: c.transaction, expected_revision: c.new_revision }, AUTH));
    assert.equal(ok(await g.invoke('session.get', { session: sid })).content_stale, null, 'its own change reverted: the session is as built');
    restore(); const d = JSON.parse(ORIGINAL[0]); d.player.speed_px_s = 199; fs.writeFileSync(FILES[0], canonicalJson(d));
    assert.equal(ok(await g.invoke('content.get', { project: REF })).local_changes.find((x) => x.file === 'content').state, 'changed outside Studio');
  } finally { restore(); }
});

test('T-CNT-DATA-FOLLOWED2 (review R11, R12): the exit\'s place and the player\'s speed come from the data — a moved exit is where the data says, a faster player covers more ground', async () => {
  try {
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    const before = await fresh(async (sid) => { ok(await g.invoke('input.send', { session: sid, action: 'move_right', kind: 'hold', hold_ticks: 30, tick: '1' })); ok(await g.invoke('time.advance', { session: sid, ticks: 35 })); return val(sid, 'player.x'); });
    ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/levels/0/exit/at', value: [600, 120] }, { path: '/player/speed_px_s', value: 240 }], expected_revision: rev, reason: 'place and speed' }, AUTH));
    const r = await fresh(async (sid) => { const ex = ok(await g.invoke('entity.inspect', { session: sid, id: 'exit' })).state;
      ok(await g.invoke('input.send', { session: sid, action: 'move_right', kind: 'hold', hold_ticks: 30, tick: '1' })); ok(await g.invoke('time.advance', { session: sid, ticks: 35 })); return { exit_y: ex.y, x: await val(sid, 'player.x') }; });
    assert.equal(r.exit_y, 120, 'the exit is where the data puts it');
    assert.ok(Math.abs((r.x - 60) - (before - 60) * 240 / 180) < 1.5, `30 ticks at 240 px/s instead of 180: ${before} → ${r.x}`);
  } finally { restore(); }
});

test('T-CNT-TWO-HOMES (review M-4): two writers from two Studio homes on one checkout, racing on one revision, give one commit and one refusal, every round; a hand edit saved after the in-lock read and before the rename is kept, and the change refused', async () => {
  try {
    for (let round = 0; round < 3; round++) {
      const rev = ok(await g.invoke('content.get', { project: REF })).revision;
      const [a, b] = await Promise.all([child(tmp('gs-c17-ha-'), rev, [{ path: '/player/dash_cooldown_ticks', value: 100 + round }]), child(tmp('gs-c17-hb-'), rev, [{ path: '/player/dash_cooldown_ticks', value: 200 + round }])]);
      const res = [a.result, b.result]; const okd = res.filter((x) => x?.ok); const refused = res.filter((x) => x && !x.ok);
      assert.equal(okd.length, 1, `round ${round}: one commit (${JSON.stringify(res.map((x) => x?.ok ? 'ok' : x?.error?.code))})`);
      assert.deepEqual(refused.map((x) => x.error.code), ['E_REVISION'], `round ${round}: the other refused`);
      const now = JSON.parse(fs.readFileSync(FILES[0], 'utf8')).player.dash_cooldown_ticks;
      assert.equal(now, okd[0] === a.result ? 100 + round : 200 + round, 'the data is the committed writer\'s'); restore();
    }
    // the window: a hand edit lands after Studio read the data under its lock, right before the temporary is made
    const rev = ok(await g.invoke('content.get', { project: REF })).revision; const open = fs.openSync;
    fs.openSync = (f, ...rest) => { if (String(f).includes('.content.json.studio-')) { fs.openSync = open; const d = JSON.parse(fs.readFileSync(FILES[0], 'utf8')); d.player.speed_px_s = 199; fs.writeFileSync(FILES[0], canonicalJson(d)); } return open(f, ...rest); };
    let e; try { e = await g.invoke('content.apply', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 11 }, { file: 'strings', path: '/strings/coin_toast', value: '+1!' }], expected_revision: rev, reason: 'window' }, AUTH); } finally { fs.openSync = open; }
    assert.deepEqual([e.ok, e.error?.code, e.error?.details?.hand_edit], [false, 'E_REVISION', 'content'], JSON.stringify(e.error));
    assert.equal(JSON.parse(fs.readFileSync(FILES[0], 'utf8')).player.speed_px_s, 199, 'the hand edit is kept');
    assert.equal(sha(fs.readFileSync(FILES[1])), sha(ORIGINAL[1]), 'and the other file is as it was');
  } finally { restore(); }
});

test('T-CNT-PRICE (review M-6): the exit\'s price on its own — the route collects its three coins and reaches the exit, which stays shut at a price of 4', async () => {
  try {
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/levels/0/exit/price_coins', value: 4, unit: 'coins' }], expected_revision: rev, reason: 'price only' }, AUTH));
    const r = await fresh(async (sid) => { const x = await route(sid); return { ...x, coins: await val(sid, 'coins'), at_exit: (await val(sid, 'player.x')) > 580 }; });
    assert.deepEqual(r, { level: 1, exit: false, coins: 3, at_exit: true }, 'three coins at the exit, and it does not open');
  } finally { restore(); }
});

test('T-CNT-DATA-FOLLOWED (review M-3): the game follows the data it is validated against — a coin of another item is worth that item\'s value, and the exit leads to the level its `next` names (level 1 again)', async () => {
  try {
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/items/-', op: 'add', value: { id: 'gem', value: 5 } }, { path: '/levels/0/coins/0/item', value: 'gem' }, { path: '/levels/0/exit/next', value: 'level-1' }], expected_revision: rev, reason: 'the data followed' }, AUTH));
    const r = await fresh(async (sid) => { const x = await route(sid); const ev = ok(await g.invoke('events.tail', { session: sid, limit: 200 })).events; return { ...x, coin_totals: ev.filter((e) => e.kind === 'coin').map((e) => e.data.coins) }; });
    assert.deepEqual(r.coin_totals, [5, 6, 7], 'the gem is worth 5, the coins 1');
    assert.deepEqual([r.exit, r.level], [true, 1], 'the exit leads to level-1 (main.tscn), not to level 2');
  } finally { restore(); }
});

test('T-CNT-LINKS-DRYRUN (review L-5, L-3): a data file that is a link is refused (a write would replace it or leave the game); a dry run writes nothing in the Studio home', async () => {
  const away = path.join(tmp('gs-c17-away-'), 'strings.json'); fs.writeFileSync(away, ORIGINAL[1]);
  try {
    fs.unlinkSync(FILES[1]); fs.symlinkSync(away, FILES[1]);
    assert.match(err(await g.invoke('content.get', { project: REF }), 'E_PATH').message, /symbolic link/);
  } finally { if (fs.lstatSync(FILES[1]).isSymbolicLink()) fs.unlinkSync(FILES[1]); fs.writeFileSync(FILES[1], ORIGINAL[1]); }
  const h2 = tmp('gs-c17-dry-'); const reg = buildRegistry();
  const rev = ok(await reg.invoke('content.get', { project: REF }, { home: h2 })).revision;
  const d = ok(await reg.invoke('content.apply', { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 9 }], expected_revision: rev, reason: 'dry' }, { home: h2, ceiling: AUTH.ceiling, dryRun: true }));
  assert.equal(d.applied, false); assert.equal(fs.existsSync(path.join(h2, 'content')), false, 'no transaction folder, no lock in the home');
  assert.deepEqual(FILES.map((f) => sha(fs.readFileSync(f))), ORIGINAL.map(sha));
});
