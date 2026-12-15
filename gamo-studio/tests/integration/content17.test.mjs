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
import { spawnSync } from 'node:child_process';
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
    assert.equal((await play(old)).dashes, 1, 'and it does: no partial live update');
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

test('T-CNT-MIGRATE-SCHEMA: an old-format (v1) data file is brought to v2 by the adapter\'s own migration, to the exact shipped bytes; a dry run shows the plan; the schema lists every field with its role and unit; the CLI\'s answers are the registry\'s', async () => {
  try {
    const v2 = JSON.parse(ORIGINAL[0]); const v1 = structuredClone(v2);
    v1.format_version = 1; const { dash_cooldown_ticks: cd, ...pl } = v1.player; v1.player = { ...pl, dash_cooldown_s: cd / 60 };
    v1.levels = v1.levels.map((l) => { const { price_coins: p, ...ex } = l.exit; return { ...l, exit: { ...ex, coins_needed: p } }; });
    fs.writeFileSync(FILES[0], canonicalJson(v1));
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    const dry = ok(await g.invoke('content.migrate', { project: REF, expected_revision: rev }, { ...AUTH, dryRun: true }));
    assert.equal(dry.applied, false); assert.ok(dry.diff.some((d) => d.path === '/format_version' && d.before === 1 && d.after === 2));
    const m = ok(await g.invoke('content.migrate', { project: REF, expected_revision: rev }, AUTH)); assert.equal(m.applied, true);
    assert.equal(sha(fs.readFileSync(FILES[0])), sha(ORIGINAL[0]), 'v1 → v2 gives the shipped file byte for byte');
    // the schema: every field with its role and unit, and the migration path
    const s = ok(await g.invoke('content.schema', { project: REF }));
    const f = Object.fromEntries(s.fields.map((x) => [`${x.file}:${x.path}`, [x.role, x.unit]]));
    assert.deepEqual(f['content:/player/dash_cooldown_ticks'], ['balance', 'ticks']); assert.deepEqual(f['content:/levels/*/id'], ['id', null]); assert.deepEqual(f['content:/levels/*/blocks/*/rect'], ['area', 'px']);
    assert.deepEqual(s.migrations, { content: ['1 → 2'] }); assert.equal(s.reload, 'restart');
    for (const [cmd, args] of [['content.schema', { project: REF }], ['content.list', { project: REF, kind: 'coins' }], ['content.get', { project: REF, path: '/player' }], ['content.validate', { project: REF }]]) {
      const a = cli([cmd, '--json', JSON.stringify(args)]); assert.equal(a.ok, true, JSON.stringify(a.error)); assert.deepEqual(a.result, ok(await g.invoke(cmd, args)), cmd);
    }
    assert.deepEqual(ok(await g.invoke('content.list', { project: REF, kind: 'coins' })).entities.map((e) => e.id), ['coin-1a', 'coin-1b', 'coin-1c', 'coin-2a', 'coin-2b']);
  } finally { restore(); }
});
