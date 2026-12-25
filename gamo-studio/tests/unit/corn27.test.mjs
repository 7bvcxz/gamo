// Step 27: Quadrillion Corn's adapter against the static adapter contract (ADAPTER_CONTRACT §4–§6, Step 11 read-only).
// The adapter's surface must pass: declared seams only, read functions that write nothing (the telemetry tap reads the
// game's log by reference and never marks it), a projection without masked canonical fields, clean names, hold reasons
// with sites. Step 28 part 1 closed the clock audit (the frame-loop census, the time-domain lint, engine-fixed-step
// eligibility through the clock seam): every check passes, and the test pins that.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { staticConformance } from '../../src/workspace/conformance.mjs';
import { discover } from '../../src/workspace/discover.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const corn = () => discover(REPO_ROOT).projects.find((p) => p.id === 'quadrillion-corn');
const STEP28 = [];   // Step 27 pinned ['T-ADP-CENSUS', 'T-CLK-LINT'] here; Step 28 part 1 classified every site
const failing = (r) => r.checks.filter((c) => !c.ok).map((c) => c.id.split(' ')[0]).sort();

/** A scratch repository: Corn's scripts and scenes (what the scanners read) and a copy of its adapter, mutated. */
function scratchRepo(mutate) {
  const repo = tmp('gs-corn27-'); const game = path.join(REPO_ROOT, 'quadrillion-corn');
  fs.cpSync(game, path.join(repo, 'quadrillion-corn'), { recursive: true, filter: (src) => { const r = path.relative(game, src); return r === '' || !/^(\.godot|assets|art_src|docs|evidence|tests|tools|test-results)(\/|$)/.test(r); } });
  fs.mkdirSync(path.join(repo, 'quadrillion-corn', 'assets', 'art'), { recursive: true }); fs.copyFileSync(path.join(game, 'assets', 'art', 'manifest.json'), path.join(repo, 'quadrillion-corn', 'assets', 'art', 'manifest.json'));      // the data file that its adapter names
  const ad = path.join(repo, 'gamo-studio', 'adapters', 'quadrillion-corn'); fs.mkdirSync(ad, { recursive: true });
  for (const f of ['adapter.gd', 'studio.json', 'content.schema.json']) fs.copyFileSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', f), path.join(ad, f));
  mutate?.(ad);
  return staticConformance({ ...corn() }, repo);
}

test('T-CORN-CONFORM: Corn\'s adapter passes every static check, the clock audit included (Step 28 part 1)', () => {
  const r = staticConformance(corn());
  assert.deepEqual(failing(r), STEP28, JSON.stringify(r.checks.filter((c) => !c.ok && !STEP28.includes(c.id.split(' ')[0])).map((c) => [c.id, c.detail])));
  for (const id of ['T-ADP-CENSUS', 'T-ADP-SYMBOLS', 'T-OBS-READONLY', 'T-OBS-PROJECTION', 'T-ADP-NAMES', 'T-EFS-LINT', 'T-CLK-LINT']) assert.ok(r.checks.find((c) => c.id.startsWith(id))?.ok, id);
  assert.equal(r.ok, true);
  assert.equal(failing(scratchRepo()).join(), STEP28.join(), 'the scratch copy reproduces the same verdict');
});

test('T-CORN-READONLY: marking the game\'s telemetry entries from the tap (the first version did) is a write through a read', () => {
  const r = scratchRepo((ad) => { const f = path.join(ad, 'adapter.gd'); const s = fs.readFileSync(f, 'utf8');
    const o = '\t\tvar k := String(e.get("k", ""))'; assert.equal(s.split(o).length, 2); fs.writeFileSync(f, s.replace(o, '\t\te["_studio_seen"] = true\n' + o)); });
  assert.ok(failing(r).includes('T-OBS-READONLY'), JSON.stringify(failing(r)));
});

test('T-CORN-SEAMS: a game handler the adapter calls but the manifest does not declare is caught', () => {
  const r = scratchRepo((ad) => { const f = path.join(ad, 'studio.json'); const m = JSON.parse(fs.readFileSync(f, 'utf8')); m.seams = m.seams.filter((x) => x.symbol !== '_on_talent'); fs.writeFileSync(f, JSON.stringify(m)); });
  assert.ok(failing(r).includes('T-ADP-SYMBOLS'), JSON.stringify(failing(r)));
  const q = scratchRepo((ad) => { const f = path.join(ad, 'studio.json'); const m = JSON.parse(fs.readFileSync(f, 'utf8')); for (const x of m.seams) delete x.query; fs.writeFileSync(f, JSON.stringify(m)); });
  assert.ok(failing(q).includes('T-OBS-READONLY'), 'modal_open read in hold() must be a declared query');
});

// ---- the gateway's routing of a game's own commands (compose.mjs), with a recording session port
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { DEFAULT_CEILING } from '../../src/registry/registry.mjs';
const SID = 'session-20261216T000000000Z-abcdef';
function port(project) {
  const calls = { request: [], taint: [] };
  return { calls, sessions: {
    get: (id) => ({ session: id, project }),
    // the gateway's mutation queue answers {result, revision} (gateway.mjs request); the command returns the result
    request: async (id, cmd, args, opts) => { calls.request.push({ id, cmd, args, opts }); return opts?.mutation ? { result: { done: true }, revision: '1' } : { done: true }; },
    addTaint: (id, items) => { calls.taint.push({ id, items }); return items; },
  } };
}

test('T-CORN-ROUTING: a Corn command reaches only a Corn session, through its mutation queue; a fixture taints the session first', async () => {
  const reg = buildRegistry();
  const other = port('gamo-studio-reference-sandbox');
  const r1 = await reg.invoke('game.quadrillion-corn.settings', { session: SID, locale: 'ko' }, { sessions: other.sessions });
  assert.equal(r1.error?.code, 'E_SCHEMA', 'another game\'s session is refused'); assert.equal(other.calls.request.length, 0);
  const corn = port('quadrillion-corn');
  const r2 = await reg.invoke('game.quadrillion-corn.settings', { session: SID, locale: 'ko' }, { sessions: corn.sessions });
  assert.equal(r2.ok, true, JSON.stringify(r2)); assert.deepEqual(r2.result, { done: true }, 'the answer is the adapter\'s, unwrapped from the queue');
  assert.deepEqual(corn.calls.request.map((c) => [c.cmd, c.args, c.opts.mutation]), [['game.command', { name: 'settings', args: { locale: 'ko' }, side_effect: 'input' }, true]]);
  assert.equal(corn.calls.taint.length, 0, 'an ordinary command does not taint');
  const r3 = await reg.invoke('game.quadrillion-corn.load_save', { session: SID, text: '{}' }, { sessions: corn.sessions, ceiling: [...DEFAULT_CEILING, 'fixture'] });
  assert.equal(r3.ok, true, JSON.stringify(r3));
  assert.deepEqual(corn.calls.taint, [{ id: SID, items: ['game.quadrillion-corn.load_save'] }]);
  const noAllow = await reg.invoke('game.quadrillion-corn.reset', { session: SID }, { sessions: corn.sessions });
  assert.equal(noAllow.error?.code, 'E_PERMISSION', 'a fixture needs --allow fixture');
});

test('T-CORN-CLASSES: the eight commands keep their side effects — two fixtures, six inputs', () => {
  const reg = buildRegistry();
  const se = Object.fromEntries(['buy_upgrade', 'tool', 'robot', 'frontier', 'talent', 'settings', 'load_save', 'reset'].map((n) => [n, reg.describe(`game.quadrillion-corn.${n}`).side_effect]));
  assert.deepEqual(se, { buy_upgrade: 'input', tool: 'input', robot: 'input', frontier: 'input', talent: 'input', settings: 'input', load_save: 'fixture', reset: 'fixture' });
});
