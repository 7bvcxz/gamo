// Step 22 review corrections (unit): the endgame throughput measured on the last phase that was played, not the stub
// after it (F1); an unreachable target named as such, and giving up not counted as recovery (F3); explore applying to
// every fresh choice (F8); predicates refused when half or unknown (F9); a data variant applied to own data only —
// never to an object's machinery, a missing path or a file outside the game — and changing the copy's identity (F4,
// review survivors S1 and S4). Run: node --test tests/unit/play22r.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { policyProblems, decide, gridOf, measure, rng } from '../../src/core/play.mjs';
import { makeSessionCopy } from '../../src/workspace/sessioncopy.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const collector = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'play', 'policies', 'collector.json'), 'utf8'));
const mv = (tick, extra = {}) => ({ tick, goal: 'g', actions: ['R'], extras: [], idle: false, stuck: false, ...extra });

test('T-PLAY-R-ENDGAME (F1): the endgame is the last phase that was played to a milestone, not the few ticks after it; its throughput counts its own rewards', () => {
  const pol = { ...collector, decision_ticks: 5 };
  const ms = pol.milestones.map((m) => m.id);
  // every milestone reached; the run notices it is done 2 ticks after the last one
  const decisions = []; for (let t = 0; t < 400; t += 5) decisions.push(mv(t));
  const events = [{ tick: 40, kind: 'coin' }, { tick: 90, kind: 'coin' }, { tick: 150, kind: 'coin' }, { tick: 300, kind: 'coin' }, { tick: 340, kind: 'coin' }];
  const m = measure(pol, decisions, events, { endTick: 400 });
  const reached = m.milestones.filter((x) => x.tick !== null).map((x) => x.id);
  assert.ok(reached.length >= 2, `milestones reached: ${reached} of ${ms}`);
  const lp = m.throughput.last_phase; assert.ok(lp, 'there is an endgame');
  assert.ok(lp.ticks > 10, `the endgame is a phase that lasted, not the stub after the last milestone: ${JSON.stringify(lp)}`);
  assert.doesNotMatch(lp.phase, /→ end$/, 'a finished run\'s endgame ends at a milestone');
});

test('T-PLAY-R-UNREACHABLE (F3): a phase spent with no path to the target is "unreachable" with advice to open a way; a stuck episode that ends in giving up is not a recovery', () => {
  const decisions = [];
  for (let t = 0; t < 30; t += 5) decisions.push(mv(t));
  for (let t = 30; t < 55; t += 5) decisions.push(mv(t, { stuck: true }));
  for (let t = 55; t < 600; t += 5) decisions.push({ tick: t, goal: 'g', actions: [], extras: [], idle: true, stuck: false, why: 'no path' });
  const m = measure({ ...collector, decision_ticks: 5 }, decisions, [{ tick: 20, kind: 'coin' }], { endTick: 600 });
  assert.equal(m.bottleneck?.cause, 'unreachable', JSON.stringify(m.bottleneck)); assert.match(m.bottleneck.advice, /open a way/);
  assert.deepEqual([m.recovery.stuck_episodes, m.recovery.unrecovered], [1, 1], JSON.stringify(m.recovery));
  // a stuck episode followed by a decision that moves is recovered
  const ok = measure({ ...collector, decision_ticks: 5 }, [mv(0), mv(5, { stuck: true }), mv(10, { stuck: true }), mv(15)], [], { endTick: 20 });
  assert.deepEqual([ok.recovery.stuck_episodes, ok.recovery.unrecovered], [1, 0]);
});

test('T-PLAY-R-EXPLORE (F8): when the chosen target is gone, the next choice is fresh — explore applies to it, so seeds stay different players after the first coin', () => {
  const pol = { ...collector, explore: 1, tie_band: 0 };
  const goal = pol.goals.find((g) => g.target?.entity_kind); assert.ok(goal, 'the collector chooses among a kind');
  const kind = goal.target.entity_kind; const grid = gridOf({ arena: [0, 0, 640, 360], rects: [], cell: 8, inflate: 9 });
  const obs = (ids) => ({ state: { level: 1, coins: 0 }, events: [], entities: { [pol.player.entity]: { x: 20, y: 20 }, exit: { x: 600, y: 180, open: false }, ...Object.fromEntries(ids.map((id, i) => [id, { x: 100 + 100 * i, y: 100 }])) }, kinds: { [kind]: ids.map((id, i) => ({ id, x: 100 + 100 * i, y: 100 })) } });
  // with explore 1 every fresh choice may take any coin: the second choice is not always the nearest one left
  let notNearest = 0;
  for (let seed = 1; seed <= 16; seed++) {
    const memory = {}; const random = rng(seed);
    decide(pol, obs(['a', 'b', 'c', 'd']), grid, memory, random);
    const first = memory.target; const left = ['a', 'b', 'c', 'd'].filter((x) => x !== first);
    decide(pol, obs(left), grid, memory, random);   // the first one was collected
    assert.ok(left.includes(memory.target), `a coin that is there: ${memory.target}`);
    if (memory.target !== left[0]) notNearest += 1;   // left[0] is the nearest (x grows with the index)
  }
  assert.ok(notNearest >= 3, `explore applied to the second choice in ${notNearest}/16 seeds`);
});

test('T-PLAY-R-PREDICATE (F9): a half predicate, an empty one or one with an unknown field is refused by the contract, not crashed on in a run', () => {
  const g0 = collector.goals[0];
  for (const bad of [{ path: 'level' }, {}, { path: 'level', op: '==', value: 1, teleport: [0, 0] }, { event: 'coin', op: '~', value: 1 }, { all: [] }]) {
    assert.ok(policyProblems({ ...collector, done: bad }).length, `done ${JSON.stringify(bad)}`);
    assert.ok(policyProblems({ ...collector, goals: [{ ...g0, when: bad }, ...collector.goals.slice(1)] }).length, `when ${JSON.stringify(bad)}`);
  }
  assert.deepEqual(policyProblems(collector), [], 'the reference policy still passes');
});

function gameRepo() {
  const r = tmp('gs-p22r-'); const g = (...a) => execFileSync('git', ['-C', r, ...a], { stdio: 'pipe' });
  g('init', '-q'); g('config', 'user.email', 't@example.invalid'); g('config', 'user.name', 't');
  const w = (rel, txt) => { fs.mkdirSync(path.dirname(path.join(r, rel)), { recursive: true }); fs.writeFileSync(path.join(r, rel), txt); };
  w('game/project.godot', '[application]\nconfig/name="G"\n'); w('game/export_presets.cfg', '[preset.0]\nname="Web"\nplatform="Web"\nexclude_filter=""\n');
  w('game/data/content.json', JSON.stringify({ player: { speed: 180 }, levels: [{ id: 'l1' }, { id: 'l2' }] }));
  w('package.json', '{"name":"outside"}');
  g('add', '-A'); g('commit', '-q', '-m', 'init');
  return r;
}

test('T-PLAY-R-VARIANT-COPY (F4, S1, S4): a variant changes own data only — never an object\'s machinery, a missing path or a file outside the game — and the copy it makes is a different build', () => {
  const repo = gameRepo(); let n = 0; const copy = (variant) => makeSessionCopy({ repo, gamePath: 'game', commit: 'HEAD', dest: path.join(tmp('gs-p22r-c-'), `c${n++}`), variant });
  const plain = copy(null); const varied = copy([{ file: 'data/content.json', path: '/player/speed', value: 240 }]);
  assert.notEqual(varied.source_tree_sha256 ?? varied.tree?.sha256, plain.source_tree_sha256 ?? plain.tree?.sha256, 'the variant\'s identity is not the shipped game\'s');
  const before = Object.prototype.toString;
  for (const [variant, why] of [
    [[{ file: 'data/content.json', path: '/__proto__/toString', value: 5 }], 'a prototype'],
    [[{ file: 'data/content.json', path: '/constructor/name', value: 5 }], 'a constructor'],
    [[{ file: 'data/content.json', path: '/levels/length', value: 0 }], 'an array\'s length'],
    [[{ file: 'data/content.json', path: '/player/nope', value: 1 }], 'a path that does not exist'],
    [[{ file: '../package.json', path: '/name', value: 'x' }], 'a file outside the game'],
  ]) assert.throws(() => copy(variant), /variant/, why);
  assert.equal(Object.prototype.toString, before, 'the process\'s own objects are untouched'); assert.equal(typeof ({}).toString, 'function');
  assert.equal(JSON.parse(fs.readFileSync(path.join(repo, 'package.json'), 'utf8')).name, 'outside');
});
