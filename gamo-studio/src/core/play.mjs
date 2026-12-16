// Gameplay QA core (Step 22, architecture/GAMEPLAY_QA.md): play policies (what a bot may observe and press), the
// navigation they use (a grid A* over the obstacles the game's own data declares), one decision from one observation,
// and the measures of a run — milestones, time to first action, reward and upgrade, phases and the bottleneck, idle
// work, input burden, stuck episodes and their recovery, resource conservation, throughput, decision latency in game and
// wall time — and the comparison of configurations over common seeds. Pure functions; the runs are in
// src/features/play/commands.mjs. A bot observes through read commands and acts through legal input only.
import fs from 'node:fs';
import path from 'node:path';
import Ajv2020 from 'ajv/dist/2020.js';
import { STUDIO_ROOT } from './paths.mjs';

const schema = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'play-policy.schema.json'), 'utf8'));
const ajv = new Ajv2020({ allErrors: true, strict: false, allowUnionTypes: true }); const validate = ajv.compile(schema);

/** The problems of a policy document ([] when valid). */
export function policyProblems(doc) {
  if (!validate(doc)) return validate.errors.map((e) => ({ code: 'schema', path: e.instancePath, detail: e.message }));
  const out = []; const ids = doc.goals.map((g) => g.id);
  if (new Set(ids).size !== ids.length) out.push({ code: 'duplicate_goal', path: '/goals', detail: 'goal ids are unique' });
  const ms = doc.milestones.map((m) => m.id); if (new Set(ms).size !== ms.length) out.push({ code: 'duplicate_milestone', path: '/milestones', detail: 'milestone ids are unique' });
  return out;
}

const get = (o, p) => p.split('.').reduce((x, k) => (x == null ? undefined : Array.isArray(x) && /^\d+$/.test(k) ? x[Number(k)] : x[k]), o);
const CMP = { '==': (a, b) => a === b, '!=': (a, b) => a !== b, '>=': (a, b) => a >= b, '<=': (a, b) => a <= b, '>': (a, b) => a > b, '<': (a, b) => a < b };
/** A predicate over an observation: a state path, a field of a named entity, or a count of events so far. */
export function holds(p, obs) {
  if (!p) return true;
  if (p.all) return p.all.every((q) => holds(q, obs));
  if (p.any) return p.any.some((q) => holds(q, obs));
  let v;
  if (p.event) v = (obs.events ?? []).filter((e) => e.kind === p.event).length;
  else if (p.entity) v = obs.entities?.[p.entity]?.[p.field];
  else v = get(obs.state ?? {}, p.path);
  return v !== undefined && CMP[p.op](v, p.value);
}

// ---- navigation: a grid over the arena with the data's obstacles inflated by the player's half size ---------------
/** The blocked cells of a grid: `rects` are [x, y, w, h] (top-left), inflated by `inflate` on every side. */
export function gridOf({ arena = [0, 0, 640, 360], rects = [], cell = 8, inflate = 9 }) {
  const [ax, ay, aw, ah] = arena; const cols = Math.ceil(aw / cell); const rows = Math.ceil(ah / cell); const blocked = new Uint8Array(cols * rows);
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    const x = ax + (c + 0.5) * cell; const y = ay + (r + 0.5) * cell;
    if (x < ax + inflate || y < ay + inflate || x > ax + aw - inflate || y > ay + ah - inflate) { blocked[r * cols + c] = 1; continue; }
    for (const [bx, by, bw, bh] of rects) if (x > bx - inflate && x < bx + bw + inflate && y > by - inflate && y < by + bh + inflate) { blocked[r * cols + c] = 1; break; }
  }
  return { arena, cell, cols, rows, blocked };
}
const cellOf = (g, [x, y]) => [Math.min(g.cols - 1, Math.max(0, Math.floor((x - g.arena[0]) / g.cell))), Math.min(g.rows - 1, Math.max(0, Math.floor((y - g.arena[1]) / g.cell)))];
const centre = (g, [c, r]) => [g.arena[0] + (c + 0.5) * g.cell, g.arena[1] + (r + 0.5) * g.cell];
/** The nearest free cell to a cell (a target inside an inflated obstacle is reached from its edge). */
function freeNear(g, [c, r]) {
  if (!g.blocked[r * g.cols + c]) return [c, r];
  for (let d = 1; d < Math.max(g.cols, g.rows); d++) for (let dr = -d; dr <= d; dr++) for (let dc = -d; dc <= d; dc++) {
    if (Math.max(Math.abs(dr), Math.abs(dc)) !== d) continue; const cc = c + dc; const rr = r + dr;
    if (cc >= 0 && rr >= 0 && cc < g.cols && rr < g.rows && !g.blocked[rr * g.cols + cc]) return [cc, rr];
  }
  return [c, r];
}
/** A* with 8 neighbours (no corner cutting); the path as world points, or null. */
export function findPath(g, from, to) {
  const s = freeNear(g, cellOf(g, from)); const t = freeNear(g, cellOf(g, to)); const key = ([c, r]) => r * g.cols + c;
  const h = ([c, r]) => { const dx = Math.abs(c - t[0]); const dy = Math.abs(r - t[1]); return Math.max(dx, dy) + (Math.SQRT2 - 1) * Math.min(dx, dy); };
  const open = new Map([[key(s), { cell: s, g: 0, f: h(s) }]]); const came = new Map(); const done = new Set();
  while (open.size) {
    let best = null; for (const v of open.values()) if (!best || v.f < best.f) best = v;
    const k = key(best.cell); open.delete(k); done.add(k);
    if (k === key(t)) { const out = [centre(g, best.cell)]; let cur = k; while (came.has(cur)) { cur = came.get(cur); out.unshift(centre(g, [cur % g.cols, Math.floor(cur / g.cols)])); } out[out.length - 1] = to; return out; }
    for (let dr = -1; dr <= 1; dr++) for (let dc = -1; dc <= 1; dc++) {
      if (!dr && !dc) continue; const c = best.cell[0] + dc; const r = best.cell[1] + dr;
      if (c < 0 || r < 0 || c >= g.cols || r >= g.rows || g.blocked[r * g.cols + c]) continue;
      if (dr && dc && (g.blocked[best.cell[1] * g.cols + c] || g.blocked[r * g.cols + best.cell[0]])) continue;
      const nk = r * g.cols + c; if (done.has(nk)) continue;
      const ng = best.g + (dr && dc ? Math.SQRT2 : 1); const cur = open.get(nk);
      if (!cur || ng < cur.g) { open.set(nk, { cell: [c, r], g: ng, f: ng + h([c, r]) }); came.set(nk, k); }
    }
  }
  return null;
}
/** The direction to steer: towards the farthest path point within `lookahead` (straight-line visible on the grid). */
export function steer(path, from, lookahead = 24) {
  if (!path || path.length < 2) return null;
  let aim = path[1]; for (const p of path.slice(1)) { if (Math.hypot(p[0] - from[0], p[1] - from[1]) > lookahead) break; aim = p; }
  const dx = aim[0] - from[0]; const dy = aim[1] - from[1]; const len = Math.hypot(dx, dy); if (len < 1e-6) return null;
  return [dx / len, dy / len];
}
/** A direction as the held actions: horizontal and vertical components above `deadzone` press their action. */
export function actionsFor(dir, movement, deadzone = 0.38) {
  if (!dir) return [];
  const a = movement.actions; const out = [];
  if (dir[0] < -deadzone) out.push(a.left); else if (dir[0] > deadzone) out.push(a.right);
  if (dir[1] < -deadzone) out.push(a.up); else if (dir[1] > deadzone) out.push(a.down);
  return out;
}
/** A small seeded generator (mulberry32): a bot's choices repeat exactly for a seed. */
export function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6D2B79F5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

/**
 * One decision: the first goal whose condition holds, its target (a named entity, or the nearest of a kind), a path on
 * the grid, and the actions to hold until the next decision; plus any extra action (a tap every n decisions while
 * moving). Nothing here writes to the game: the caller schedules the actions as legal input.
 */
export function decide(policy, obs, grid, memory, random) {
  const goal = policy.goals.find((g) => holds(g.when, obs)) ?? null;
  const me = [obs.entities?.[policy.player.entity]?.x, obs.entities?.[policy.player.entity]?.y];
  if (!goal || me.some((v) => typeof v !== 'number')) return { goal: goal?.id ?? null, target: null, actions: [], idle: true, why: goal ? 'no player position' : 'no goal holds' };
  let target = null;
  if (goal.target.entity) { const e = obs.entities?.[goal.target.entity]; if (e) target = { id: goal.target.entity, at: [e.x, e.y] }; }
  else {
    const list = (obs.kinds?.[goal.target.entity_kind] ?? []).map((e) => ({ id: e.id, at: [e.x, e.y], d: Math.hypot(e.x - me[0], e.y - me[1]) })).sort((a, b) => a.d - b.d || a.id.localeCompare(b.id));
    // ties and near-ties are broken by the seed: a bot that always takes the same of two equal choices is one bot, not a population
    const near = list.filter((x) => x.d <= (list[0]?.d ?? 0) * (1 + (policy.tie_band ?? 0.05)));
    target = near.length ? near[Math.floor(random() * near.length)] : null;
    // a population, not one bot: with probability `explore` a fresh choice takes any target of the kind (seeded, so a seed is one player)
    if (memory.target && !list.some((x) => x.id === memory.target)) memory.target = null;   // the chosen one is gone: the next choice is fresh (Step 22 review F8)
    if (!memory.target && list.length > 1 && random() < (policy.explore ?? 0)) target = list[Math.floor(random() * list.length)];
    if (memory.target && list.some((x) => x.id === memory.target)) target = list.find((x) => x.id === memory.target);   // keep a chosen target until it is gone
  }
  if (!target) return { goal: goal.id, target: null, actions: [], idle: true, why: 'no target' };
  memory.target = target.id;
  const route = findPath(grid, me, target.at);
  // recovery: a player inside an inflated obstacle (pressed against a wall) first steps out to the nearest free cell; after
  // a stuck decision it follows the very next waypoint with a small dead zone (a corner needs the small component too)
  const [mc, mr] = cellOf(grid, me); const inside = !!grid.blocked[mr * grid.cols + mc];
  const careful = inside || memory.stuck;
  const dir = inside && route ? steer([me, route[0], ...route.slice(1)], me, 1) : steer(route, me, careful ? 8 : (policy.movement.lookahead_px ?? 24));
  const actions = actionsFor(dir, policy.movement, careful ? 0.15 : 0.38);
  const extras = [];
  for (const x of policy.extras ?? []) { memory.n = (memory.n ?? 0); if (actions.length && memory.n % x.every_decisions === x.every_decisions - 1) extras.push({ action: x.action, kind: x.kind ?? 'tap' }); }
  memory.n = (memory.n ?? 0) + 1;
  return { goal: goal.id, target: target.id, target_at: target.at, path_len: route ? pathLength(route) : null, straight: Math.hypot(target.at[0] - me[0], target.at[1] - me[1]), dir, actions, extras, idle: actions.length === 0, why: route ? null : 'no path' };
}
export const pathLength = (p) => p.reduce((s, q, i) => (i ? s + Math.hypot(q[0] - p[i - 1][0], q[1] - p[i - 1][1]) : 0), 0);

// ---- measures -----------------------------------------------------------------------------------------------------
const pct = (v, p) => { const a = v.filter(Number.isFinite).sort((x, y) => x - y); return a.length ? a[Math.min(a.length - 1, Math.max(0, Math.ceil((p / 100) * a.length) - 1))] : null; };
const r2 = (x) => (x === null || x === undefined || !Number.isFinite(x) ? null : Math.round(x * 100) / 100);
/** When each milestone was reached: the first tick its event count or its condition held. */
export function milestonesOf(policy, decisions, events) {
  return policy.milestones.map((m) => {
    let tick = null;
    if (m.event) { const evs = events.filter((e) => e.kind === m.event); const n = m.count ?? 1; if (evs.length >= n) tick = Number(evs[n - 1].tick); }
    else { const d = decisions.find((x) => x.milestones_true?.includes(m.id)); if (d) tick = d.tick; }
    return { id: m.id, title: m.title ?? m.id, tick };
  });
}
/**
 * The measures of a run from its decisions (tick, position, goal, target, actions, wall ms, latency), its events and the
 * policy's declarations. Every measure is a proxy: it says where the time and the presses went, not whether it was fun.
 */
export function measure(policy, decisions, events, { endTick, startState = null, endState = null } = {}) {
  const ms = milestonesOf(policy, decisions, events).filter((m) => m.tick !== null).sort((a, b) => a.tick - b.tick);
  const firstAction = decisions.find((d) => d.actions.length || (d.extras ?? []).length);
  const reward = (policy.reward_events ?? []).length ? events.find((e) => policy.reward_events.includes(e.kind)) : null;
  const upgrade = (policy.upgrade_events ?? []).length ? events.find((e) => policy.upgrade_events.includes(e.kind)) : null;
  // phases: from the start (tick 0) to each milestone in turn, and from the last to the end
  const marks = [{ id: 'start', tick: 0 }, ...ms, { id: 'end', tick: endTick }];
  const phases = [];
  for (let i = 1; i < marks.length; i++) {
    const a = marks[i - 1].tick; const b = marks[i].tick; if (b <= a && marks[i].id !== 'end') continue;
    const ds = decisions.filter((d) => d.tick >= a && d.tick < b);
    const stuck = ds.filter((d) => d.stuck).length * (policy.decision_ticks ?? 1);
    const idle = ds.filter((d) => d.idle).length * (policy.decision_ticks ?? 1);
    const noPath = ds.filter((d) => d.why === 'no path').length * (policy.decision_ticks ?? 1);
    const presses = ds.reduce((s, d) => s + d.actions.length + (d.extras ?? []).length, 0);
    const detour = ds.length ? Math.max(...ds.map((d) => (d.path_len && d.straight > 24 ? d.path_len / d.straight : 1))) : 1;
    phases.push({ from: marks[i - 1].id, to: marks[i].id, from_tick: a, to_tick: b, ticks: Math.max(0, b - a), decisions: ds.length, stuck_ticks: stuck, idle_ticks: idle, unreachable_ticks: noPath, presses, detour: r2(detour), goals: [...new Set(ds.map((d) => d.goal).filter(Boolean))] });
  }
  const total = Math.max(1, endTick);
  for (const p of phases) p.share = r2(p.ticks / total);
  const work = phases.filter((p) => p.to !== 'end' || p.ticks > 0);
  const worst = [...work].sort((a, b) => b.ticks - a.ticks)[0] ?? null;
  let bottleneck = null;
  if (worst && worst.share >= (policy.bottleneck_share ?? 0.35)) {
    // a target with no path is not a wait: the level as it is cannot be finished from here (Step 22 review F3)
    const cause = worst.unreachable_ticks > 0.25 * worst.ticks ? 'unreachable' : worst.stuck_ticks > 0.25 * worst.ticks ? 'stuck' : worst.detour >= 1.5 ? 'detour' : worst.idle_ticks > 0.25 * worst.ticks ? 'waiting' : 'distance';
    const advice = { unreachable: 'the bot found no way to its target for much of this phase: the target is walled off — open a way to it (as the data stands, this part cannot be finished)', stuck: 'the bot pressed into an obstacle for much of this phase: open the way or move what it reaches for', detour: 'the way to the target goes around an obstacle: move the target or the obstacle, or open a gap', waiting: 'nothing to do for much of this phase: give the player something to act on, or shorten the wait', distance: 'the target is simply far: bring it closer or speed the player up' }[cause];
    bottleneck = { phase: `${worst.from} → ${worst.to}`, ticks: worst.ticks, share: worst.share, cause, detour: worst.detour, stuck_ticks: worst.stuck_ticks, unreachable_ticks: worst.unreachable_ticks, advice };
  }
  // stuck episodes: consecutive stuck decisions, and how many ticks to the next one that moved
  const episodes = []; let run = null;
  // an episode ends recovered at the first decision that is not stuck and moves; one that ends idle (no path, no target)
  // is given up, not recovered (Step 22 review F3)
  for (const d of decisions) {
    if (d.stuck) { run ??= { from: d.tick, n: 0 }; run.n += 1; }
    else if (run && d.actions.length && !d.idle) { episodes.push({ from: run.from, decisions: run.n, recovered_at: d.tick, ticks: d.tick - run.from }); run = null; }
    else if (run && d.idle) { episodes.push({ from: run.from, decisions: run.n, recovered_at: null, gave_up_at: d.tick, why: d.why ?? null, ticks: d.tick - run.from }); run = null; }
  }
  if (run) episodes.push({ from: run.from, decisions: run.n, recovered_at: null, ticks: endTick - run.from });
  const presses = decisions.reduce((s, d) => s + d.actions.length + (d.extras ?? []).length, 0);
  let longest = 0; let cur = 0; let prev = null;
  for (const d of decisions) { const k = JSON.stringify([...d.actions].sort()); cur = k === prev && d.actions.length ? cur + 1 : d.actions.length ? 1 : 0; prev = k; longest = Math.max(longest, cur); }
  const rewards = events.filter((e) => (policy.reward_events ?? []).includes(e.kind));
  // the endgame: the last phase that ends at a milestone and lasted (Step 22 review F1: the phase after the last
  // milestone is the few ticks before the run notices it is done; in an unfinished run it is the play itself)
  const played = phases.filter((p) => p.ticks > 0);
  const last = [...played].reverse().find((p) => p.to !== 'end') ?? played.at(-1) ?? null;
  const res = (policy.resources ?? []).map((r) => {
    const start = startState ? get(startState, r.path) : null; const end = endState ? get(endState, r.path) : null;
    const gained = events.filter((e) => (r.gain_events ?? []).includes(e.kind)).length * (r.per_event ?? 1);
    const spent = events.filter((e) => (r.spend_events ?? []).includes(e.kind)).length * (r.per_event ?? 1);
    return { path: r.path, start, end, gained, spent, conserved: start !== null && end !== null ? start + gained - spent === end : null };
  });
  const latTicks = decisions.map((d) => d.latency_ticks).filter(Number.isFinite); const wall = decisions.map((d) => d.wall_ms).filter(Number.isFinite);
  return {
    ticks: endTick, decisions: decisions.length, milestones: milestonesOf(policy, decisions, events),
    time_to_first_action: firstAction ? { tick: firstAction.tick, wall_ms: firstAction.wall_at_ms ?? null } : null,
    time_to_first_reward: reward ? { tick: Number(reward.tick), event: reward.kind } : (policy.reward_events ?? []).length ? { tick: null, why: 'no reward in the run' } : { status: 'unsupported', why: 'the policy declares no reward event' },
    time_to_first_upgrade: upgrade ? { tick: Number(upgrade.tick), event: upgrade.kind } : (policy.upgrade_events ?? []).length ? { tick: null, why: 'no upgrade in the run' } : { status: 'unsupported', why: 'the game has no upgrade the policy can name (none declared)' },
    phases, bottleneck,
    idle: { decisions: decisions.filter((d) => d.idle).length, ticks: decisions.filter((d) => d.idle).length * (policy.decision_ticks ?? 1) },
    input_burden: { presses, per_reward: rewards.length ? r2(presses / rewards.length) : null, per_milestone: ms.length ? r2(presses / ms.length) : null, longest_same_input_run: longest },
    recovery: { stuck_episodes: episodes.length, stuck_ticks: episodes.reduce((s, e) => s + e.ticks, 0), unrecovered: episodes.filter((e) => e.recovered_at === null).length, mean_recovery_ticks: episodes.length ? r2(episodes.reduce((s, e) => s + e.ticks, 0) / episodes.length) : 0 },
    resources: res,
    throughput: { rewards_per_1000_ticks: r2((rewards.length * 1000) / total), last_phase: last ? { phase: `${last.from} → ${last.to}`, ticks: last.ticks, rewards_per_1000_ticks: r2((rewards.filter((e) => Number(e.tick) >= last.from_tick && Number(e.tick) < (last.to === 'end' ? Infinity : last.to_tick + 1)).length * 1000) / Math.max(1, last.ticks)) } : null },
    decision_latency: { game_ticks: { min: latTicks.length ? Math.min(...latTicks) : null, p50: pct(latTicks, 50), max: latTicks.length ? Math.max(...latTicks) : null }, wall_ms: { p50: r2(pct(wall, 50)), p95: r2(pct(wall, 95)), max: r2(wall.length ? Math.max(...wall) : null) } },
  };
}

/** Per configuration, over common seeds: the mean, min and max of a measure, and the change against a base configuration. */
export function compareConfigs(rows, metric, base = 'base') {
  const by = new Map(); for (const r of rows) { if (!by.has(r.variant)) by.set(r.variant, []); by.get(r.variant).push(r); }
  const pick = (r) => metric.split('.').reduce((x, k) => (x == null ? null : x[k]), r.metrics);
  const seedsOf = (v) => by.get(v).map((r) => r.seed).sort((a, b) => a - b).join(',');
  const out = [];
  for (const [v, rs] of by) {
    const vals = rs.map(pick).filter(Number.isFinite);
    out.push({ variant: v, seeds: rs.map((r) => r.seed), n: vals.length, mean: vals.length ? r2(vals.reduce((a, b) => a + b, 0) / vals.length) : null, min: vals.length ? Math.min(...vals) : null, max: vals.length ? Math.max(...vals) : null });
  }
  const b = out.find((x) => x.variant === base);
  for (const x of out) { x.common_seeds = by.has(base) ? seedsOf(x.variant) === seedsOf(base) : null; x.delta = b && x.mean !== null && b.mean !== null ? r2(x.mean - b.mean) : null; x.change = b && b.mean ? r2((x.mean - b.mean) / b.mean) : null; }
  return out;
}
