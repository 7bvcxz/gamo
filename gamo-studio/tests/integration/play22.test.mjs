// Step 22 (#218) — gameplay QA on the reference: a fresh, legal-input play through both levels, measured; the same play
// replayed at 1x, 10x and 20x is the same game tick by tick; a play paused, inspected and resumed; balance over common
// seeds — a seeded bottleneck (a tall wall) found with its cause, a tuning compared before and after, the numbers
// repeating exactly, an invalid variant refused before it runs. Normative: GAMEPLAY_QA.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const home = tmp('gs-p22-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)?.slice(0, 1500)); return e.result; };
const DATA = path.join(STUDIO_ROOT, 'reference', 'sandbox', 'data', 'content.json'); const DATA0 = fs.readFileSync(DATA);
const WALL = { id: 'tall-wall', note: 'level 1\'s block from y 20 to 320: the coins beyond it are reached round its foot', changes: [{ path: '/levels/0/blocks/0/rect', value: [300, 20, 40, 300] }] };
const TUNED = { id: 'gap-wall', note: 'the same wall with a gap: it stops at y 200', changes: [{ path: '/levels/0/blocks/0/rect', value: [300, 20, 40, 180] }] };
let base = null;

test('T-PLAY-RUN: a fresh reference play through legal input only reaches every milestone through both levels; it is measured, labelled earned, keeps a replay, and states what it cannot claim', async () => {
  const r = ok(await g.invoke('play.run', { project: REF, policy: 'collector', seed: 2 })); base = r;
  assert.equal(r.done, true, r.reason); assert.ok(r.metrics.milestones.every((m) => m.tick !== null), JSON.stringify(r.metrics.milestones));
  assert.deepEqual([r.provenance.fixtures, r.provenance.earned, r.provenance.mode], [false, true, 'step']);
  assert.ok(r.replay?.name && r.replay.inputs > 0);
  const legal = new Set(['move_left', 'move_right', 'move_up', 'move_down', 'dash']);
  const decisions = fs.readFileSync(path.join(home, 'play', REF, 'runs', r.run, 'decisions.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.ok(decisions.every((d) => [...d.actions, ...d.extras.map((x) => x.action)].every((a) => legal.has(a))), 'only the policy\'s legal actions');
  assert.ok(decisions.every((d) => d.effect_tick === d.tick + 1), 'every decision takes effect on the next tick (stepped: the clock waits)');
  assert.equal(r.metrics.time_to_first_upgrade.status, 'unsupported'); assert.ok(r.metrics.time_to_first_reward.tick > 0 && r.metrics.time_to_first_action.tick === 0);
  assert.equal(r.metrics.resources[0].conserved, true); assert.equal(r.metrics.recovery.unrecovered, 0);
  assert.equal(r.human_playtest.status, 'not-run'); assert.equal(r.judgment.status, 'not-run');
  assert.ok(r.metrics.decision_latency.wall_ms.p50 > 0 && r.metrics.decision_latency.game_ticks.max === 1);
});

test('T-PLAY-REPLAY: the recorded play, replayed from a fresh session at 1x, 10x and 20x, is the same game tick by tick (state, inputs and events)', async () => {
  assert.ok(base, 'needs T-PLAY-RUN');
  const r = ok(await g.invoke('play.replay', { project: REF, run: base.run, speeds: ['1', '10', '20'] }));
  assert.equal(r.equal, true); assert.deepEqual(r.speeds.map((s) => [s.speed, s.equal, s.compared === base.ticks]), [['1', true, true], ['10', true, true], ['20', true, true]]);
});

test('T-PLAY-PAUSE: a running play is paused between decisions (no tick runs), inspected with its last decisions and the game\'s state, and resumed to its end', async () => {
  const running = g.invoke('play.run', { project: REF, policy: 'collector', seed: 3 });
  let run = null;
  for (let i = 0; i < 600 && !run; i++) {
    await new Promise((r) => setTimeout(r, 100));
    const act = fs.readdirSync(path.join(home, 'play', REF, 'runs')).filter((n) => n !== base?.run).sort().at(-1);   // the new play's folder appears when it starts
    if (act) { const e = await g.invoke('play.inspect', { project: REF, run: act }); if (e.ok && e.result.running && e.result.tick > 30) run = act; }
  }
  assert.ok(run, 'the play was seen running');
  ok(await g.invoke('play.pause', { run }));
  await new Promise((r) => setTimeout(r, 400)); const a = ok(await g.invoke('play.inspect', { project: REF, run }));
  await new Promise((r) => setTimeout(r, 800)); const b = ok(await g.invoke('play.inspect', { project: REF, run }));
  assert.equal(a.paused, true); assert.equal(a.tick, b.tick, 'no tick ran while paused'); assert.ok(a.decisions.length > 0 && a.state && typeof a.state.level === 'number');
  ok(await g.invoke('play.resume', { run }));
  const done = ok(await running); assert.equal(done.run, run); assert.equal(done.done, true);
  assert.equal((await g.invoke('play.pause', { run })).error.code, 'E_SESSION', 'a finished play cannot be paused');
});

test('T-PLAY-BALANCE: over common seeds a seeded bottleneck (a tall wall) is found with its cause and advice; a tuning is compared before and after; the numbers repeat exactly; an invalid variant is refused before it runs; differing seeds are not compared', async () => {
  const s1 = ok(await g.invoke('balance.simulate', { project: REF, policy: 'collector', seeds: [1, 2], variants: [WALL, TUNED] }));
  assert.equal(s1.bottlenecks.base, null, 'the shipped data has no bottleneck');
  assert.equal(s1.bottlenecks['tall-wall'].cause, 'detour'); assert.match(s1.bottlenecks['tall-wall'].phase, /exit-1-open|first-coin/); assert.equal(s1.bottlenecks['tall-wall'].in_runs, 2);
  const t = Object.fromEntries(s1.table.ticks.map((x) => [x.variant, x]));
  assert.ok(t['tall-wall'].delta > 50, `the wall costs time: ${JSON.stringify(t)}`); assert.ok(t['gap-wall'].mean < t['tall-wall'].mean, 'the tuning recovers some');
  assert.ok(s1.rows.every((r) => r.done), 'every run completes');
  const c = ok(await g.invoke('balance.compare', { project: REF, a: s1.simulation, variant_a: 'tall-wall', variant_b: 'gap-wall' }));
  assert.ok(c.rows.find((r) => r.measure === 'ticks').delta < 0, 'after the tuning, fewer ticks');
  const s2 = ok(await g.invoke('balance.simulate', { project: REF, policy: 'collector', seeds: [1, 2], variants: [WALL, TUNED] }));
  assert.deepEqual(s2.rows.map((r) => [r.variant, r.seed, r.ticks, r.metrics.input_burden.presses]), s1.rows.map((r) => [r.variant, r.seed, r.ticks, r.metrics.input_burden.presses]), 'the same seeds, the same numbers');
  assert.equal((await g.invoke('balance.simulate', { project: REF, policy: 'collector', seeds: [1], variants: [{ id: 'outside', changes: [{ path: '/levels/0/blocks/0/rect', value: [300, 0, 40, 400] }] }] })).error.code, 'E_SCHEMA');
  const s3 = ok(await g.invoke('balance.simulate', { project: REF, policy: 'collector', seeds: [3] }));
  assert.equal((await g.invoke('balance.compare', { project: REF, a: s1.simulation, b: s3.simulation })).error.code, 'E_SCHEMA');
  assert.equal(Buffer.compare(fs.readFileSync(DATA), DATA0), 0, 'the repository\'s data is never written: variants live in session copies');
});
