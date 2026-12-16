// Step 22 unit tests: the gameplay core (src/core/play.mjs) — policies, the grid and its A*, steering into held actions,
// one decision, the measures (milestones, phases, the bottleneck and its cause, stuck episodes, input burden, resources,
// decision latency) and the comparison of configurations over common seeds. Run: node --test tests/unit/play22.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { policyProblems, holds, gridOf, findPath, steer, actionsFor, decide, measure, compareConfigs, rng, pathLength } from '../../src/core/play.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const collector = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'play', 'policies', 'collector.json'), 'utf8'));
const MOVE = { actions: { left: 'L', right: 'R', up: 'U', down: 'D' } };

test('T-PLAY-POLICY: the reference policy is valid; a policy without movement, with an unknown field or duplicate goals is refused; predicates read state, entities and event counts', () => {
  assert.deepEqual(policyProblems(collector), []);
  assert.ok(policyProblems({ ...collector, movement: undefined }).length);
  assert.ok(policyProblems({ ...collector, teleport: true }).some((p) => p.code === 'schema'), 'no field outside the contract (no teleport, no injection)');
  assert.ok(policyProblems({ ...collector, goals: [collector.goals[0], collector.goals[0]] }).some((p) => p.code === 'duplicate_goal'));
  const obs = { state: { level: 2 }, entities: { exit: { open: true } }, events: [{ kind: 'coin' }, { kind: 'coin' }] };
  assert.ok(holds({ path: 'level', op: '==', value: 2 }, obs) && holds({ entity: 'exit', field: 'open', op: '==', value: true }, obs) && holds({ event: 'coin', op: '>=', value: 2 }, obs));
  assert.ok(!holds({ event: 'exit', op: '>=', value: 1 }, obs) && holds({ all: [{ path: 'level', op: '>', value: 1 }, { event: 'coin', op: '==', value: 2 }] }, obs));
});

test('T-PLAY-NAV: the grid blocks the data\'s obstacles inflated by the player; A* goes around a wall through its gap, never through it; steering becomes held actions', () => {
  const g = gridOf({ arena: [0, 0, 640, 360], rects: [[300, 20, 40, 300]], cell: 8, inflate: 10 });
  const p = findPath(g, [60, 180], [440, 100]);
  assert.ok(p, 'a way exists below the wall');
  assert.ok(p.every(([x, y]) => !(x > 290 && x < 350 && y > 10 && y < 330)), 'no point inside the inflated wall');
  assert.ok(Math.max(...p.map(([, y]) => y)) > 330, 'it goes under the wall');
  assert.ok(pathLength(p) / Math.hypot(380, 80) > 1.5, 'a detour');
  assert.equal(findPath(gridOf({ rects: [[300, 0, 40, 360]], inflate: 10 }), [60, 180], [440, 100]), null, 'a wall with no gap has no way');
  assert.deepEqual(actionsFor(steer([[0, 0], [10, 0]], [0, 0]), MOVE), ['R']);
  assert.deepEqual(actionsFor([0.7, -0.7], MOVE), ['R', 'U']); assert.deepEqual(actionsFor([0.95, 0.2], MOVE), ['R']); assert.deepEqual(actionsFor([0.95, 0.2], MOVE, 0.15), ['R', 'D'], 'a small dead zone keeps the small component');
  const a = rng(7); const b = rng(7); assert.deepEqual([a(), a(), a()], [b(), b(), b()], 'a seed is one sequence');
});

test('T-PLAY-DECIDE: a decision takes the first goal whose condition holds and its target, holds the actions toward it, and nothing writes to the game; a player pressed into a wall steps out first', () => {
  const g = gridOf({ rects: [[300, 140, 40, 80]], inflate: 10 });
  const obs = (open, coins) => ({ state: { level: 1 }, entities: { player: { x: 60, y: 180 }, exit: { x: 600, y: 180, open } }, kinds: { coin: coins }, events: [] });
  const d = decide({ ...collector, explore: 0 }, obs(false, [{ id: 'coin:A', x: 200, y: 100 }, { id: 'coin:B', x: 440, y: 100 }]), g, {}, rng(1));
  assert.deepEqual([d.goal, d.target], ['collect', 'coin:A']); assert.ok(d.actions.includes('move_right') && d.actions.includes('move_up'));
  const e = decide({ ...collector, explore: 0 }, obs(true, []), g, {}, rng(1)); assert.deepEqual([e.goal, e.target], ['leave', 'exit']); assert.deepEqual(e.actions, ['move_right']);
  const none = decide({ ...collector, explore: 0 }, { ...obs(false, []), entities: { exit: { open: false } } }, g, {}, rng(1)); assert.equal(none.idle, true, 'no player position: idle, said');
  const stuck = decide({ ...collector, explore: 0 }, { ...obs(false, [{ id: 'coin:B', x: 440, y: 100 }]), entities: { player: { x: 292, y: 180 }, exit: { open: false } } }, g, { stuck: true }, rng(1));
  assert.ok(stuck.actions.includes('move_left'), `out of the wall first: ${stuck.actions}`);
  // explore: seeds choose differently when they may
  const picks = new Set([1, 2, 3, 4, 5, 6, 7, 8].map((s) => decide({ ...collector, explore: 0.5 }, obs(false, [{ id: 'coin:A', x: 200, y: 100 }, { id: 'coin:B', x: 440, y: 100 }]), g, {}, rng(s)).target));
  assert.equal(picks.size, 2, 'some seeds explore');
});

const dec = (tick, extra = {}) => ({ tick, latency_ticks: 1, wall_ms: 5, actions: ['R'], extras: [], idle: false, goal: 'collect', path_len: 100, straight: 90, ...extra });
test('T-PLAY-MEASURE: milestones and time to first action, reward and upgrade (unsupported when the game has none); the longest phase is the bottleneck with its cause — detour, stuck, waiting or distance — and advice; stuck episodes and recovery; presses; resources conserved; latency', () => {
  const pol = { ...collector };
  const decisions = [dec(0), dec(6), dec(12, { stuck: true }), dec(18, { stuck: true }), dec(24), dec(30, { path_len: 400, straight: 100 }), dec(36, { path_len: 400, straight: 100 }), dec(42, { idle: true, actions: [] })];
  const events = [{ tick: 10, kind: 'coin' }, { tick: 14, kind: 'coin' }, { tick: 16, kind: 'coin' }, { tick: 40, kind: 'exit' }];
  const m = measure(pol, decisions, events, { endTick: 48, startState: { coins: 0 }, endState: { coins: 3 } });
  assert.deepEqual(m.milestones.map((x) => [x.id, x.tick]), [['first-coin', 10], ['exit-1-open', 16], ['level-2', 40], ['exit-2-open', null], ['round-done', null]]);
  assert.deepEqual([m.time_to_first_action.tick, m.time_to_first_reward.tick], [0, 10]); assert.equal(m.time_to_first_upgrade.status, 'unsupported');
  assert.equal(m.bottleneck.phase, 'exit-1-open → level-2'); assert.equal(m.bottleneck.cause, 'detour'); assert.match(m.bottleneck.advice, /move the target or the obstacle/);
  assert.deepEqual([m.recovery.stuck_episodes, m.recovery.stuck_ticks, m.recovery.unrecovered], [1, 12, 0]);
  assert.equal(m.input_burden.presses, 7); assert.equal(m.idle.decisions, 1); assert.deepEqual(m.resources, [{ path: 'coins', start: 0, end: 3, gained: 3, spent: 0, conserved: true }]);
  assert.equal(measure(pol, decisions, events, { endTick: 48, startState: { coins: 0 }, endState: { coins: 2 } }).resources[0].conserved, false, 'a coin lost is not conserved');
  assert.deepEqual(m.decision_latency.game_ticks, { min: 1, p50: 1, max: 1 });
  const stuckRun = measure(pol, [dec(0), ...[6, 12, 18, 24, 30].map((t) => dec(t, { stuck: true }))], [{ tick: 3, kind: 'coin' }], { endTick: 36 });
  assert.equal(stuckRun.bottleneck.cause, 'stuck'); assert.equal(stuckRun.recovery.unrecovered, 1);
  assert.equal(measure({ ...pol, bottleneck_share: 0.9 }, decisions, events, { endTick: 48 }).bottleneck, null, 'below the share, no bottleneck is claimed');
});

test('T-PLAY-COMPARE: configurations over common seeds — mean, min, max and the change against the base; differing seeds are said', () => {
  const rows = [{ variant: 'base', seed: 1, metrics: { t: 100 } }, { variant: 'base', seed: 2, metrics: { t: 120 } }, { variant: 'wall', seed: 1, metrics: { t: 150 } }, { variant: 'wall', seed: 2, metrics: { t: 170 } }, { variant: 'odd', seed: 3, metrics: { t: 90 } }];
  const c = Object.fromEntries(compareConfigs(rows, 't').map((x) => [x.variant, x]));
  assert.deepEqual([c.base.mean, c.wall.mean, c.wall.delta, c.wall.change, c.wall.common_seeds, c.odd.common_seeds], [110, 160, 50, 0.45, true, false]);
});
