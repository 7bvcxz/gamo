// Scenario core (Step 18, architecture/SCENARIOS.md): the versioned scenario format, what a run's provenance is
// (natural, accelerated natural, headless simulation, fixture-assisted, synthetic), and the checks of a run.
import fs from 'node:fs';
import path from 'node:path';
import Ajv2020 from 'ajv/dist/2020.js';
import { StudioError } from './errors.mjs';
import { STUDIO_ROOT } from './paths.mjs';
import { eventTick, namedTick } from './replays.mjs';

export const SCENARIO_FORMAT = 'gamo-scenario';
export const SCENARIO_VERSION = 1;
const schema = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'scenario.schema.json'), 'utf8'));
const ajv = new Ajv2020({ allErrors: true, strict: false, allowUnionTypes: true }); const validate = ajv.compile(schema);

/** Schema and meaning: the problems of a scenario document ([] when valid). */
export function scenarioProblems(doc, { startTick = 0 } = {}) {
  const out = [];
  if (!validate(doc)) for (const e of validate.errors) out.push({ code: 'schema', path: e.instancePath, detail: e.message });
  if (out.length) return out;
  // what each kind needs (kept here, not in the contract: the contracts compile in Ajv's strict mode)
  const need = doc.kind === 'play' ? ['start', 'session', 'end', 'inputs', 'assertions'] : ['synthetic'];
  for (const k of need) if (doc[k] === undefined) out.push({ code: 'schema', path: `/${k}`, detail: `a ${doc.kind} scenario has ${k}` });
  if (out.length) return out;
  if (doc.kind === 'play') {
    (doc.inputs ?? []).forEach((i, k) => { if (!!i.action === !!i.gesture) out.push({ code: 'schema', path: `/inputs/${k}`, detail: 'an input is an action or a gesture' }); });
    // input ticks are game ticks; the end bound counts from the start (a checkpoint start is at its own tick: review F9)
    const ticks = (doc.inputs ?? []).map((i) => i.tick); const max = doc.end.max_ticks; const last = startTick + max;
    if (ticks.some((t) => t > last)) out.push({ code: 'input_after_end', path: '/inputs', detail: `an input at tick ${Math.max(...ticks)} comes after the end (start ${startTick} + max_ticks ${max})` });
    if (ticks.some((t) => t <= startTick)) out.push({ code: 'input_before_start', path: '/inputs', detail: `an input at tick ${Math.min(...ticks)} is not after the start at tick ${startTick}: it was already applied` });
    if (!doc.end.until && !(doc.assertions ?? []).length) out.push({ code: 'nothing_checked', path: '/assertions', detail: 'a scenario without an end condition checks something' });
  }
  return out;
}

/** The session a route is played in from its fresh start: what it names of the window and the device, unless the caller names a window. One place for the lab, the gate and the matrix: the gate had one of its own, and dropped the device (Step 34, review M2). */
export const sessionOf = (doc, project, { runtime = 'native-headless', viewport = null, include_dirty = true } = {}) => { const vp = viewport ?? doc.session?.viewport ?? null; const device = doc.session?.device;
  return { project, mode: 'step', include_dirty, runtime, ...(vp ? { viewport: vp } : {}), ...(device ? { device } : {}) }; };

/** A scenario's inputs as input.batch takes them, in the scenario's own order: an action or a gesture, each with its kind and hold. */
export function batchInputs(inputs) {
  return (inputs ?? []).map((i) => ({ ...(i.action ? { action: i.action } : i.gesture), kind: i.kind ?? 'tap', tick: String(i.tick), ...(i.hold_ticks ? { hold_ticks: i.hold_ticks } : {}) }));
}

/**
 * What a run is (ARCHITECTURE: QA gates; Step 18): fixture-assisted when any fixture touched it (its own controls,
 * a start checkpoint or replay that carried them); synthetic when no game ran; a headless simulation when no
 * renderer drew it; accelerated natural play at a speed other than 1x or stepped; natural play otherwise.
 * `earned`: only legal play under the game's own rules counts (natural, accelerated, headless): a fixture-assisted
 * or synthetic result is never counted as earned gameplay.
 */
export function provenanceOf({ synthetic = false, fixtures = [], startFixture = [], runtime = 'native-headless', mode = 'step', speed = '1' }) {
  const reasons = [];
  if (fixtures.length) reasons.push(`fixtures: ${fixtures.join(', ')}`);
  if (startFixture.length) reasons.push(`the start checkpoint carried fixture controls: ${startFixture.join(', ')}`);
  const fixture = reasons.length > 0; const headless = runtime === 'native-headless'; const accelerated = mode === 'step' || String(speed) !== '1';
  const label = synthetic ? 'synthetic-unit' : fixture ? 'fixture-assisted' : headless ? 'headless-simulation' : accelerated ? 'accelerated-natural' : 'natural';
  if (headless && !synthetic) reasons.push('no renderer (headless)');
  if (accelerated && !synthetic) reasons.push(mode === 'step' ? 'stepped as fast as the engine runs' : `at ${speed}x`);
  return { label, earned: !synthetic && !fixture, fixture, synthetic, headless: !synthetic && headless, accelerated: !synthetic && accelerated, reasons };
}

/** Whether repeated runs are the same: every run ended at the same tick, with the same state hash and the same verdict. */
export function repeatableOf(runs) {
  if (runs.length < 2) return null;
  return runs.every((r) => r.pass === runs[0].pass && r.state_hash === runs[0].state_hash && String(r.end?.tick ?? '') === String(runs[0].end?.tick ?? ''));
}

const cmp = (got, op, want, tol = 0) => {
  switch (op) {
    case '==': return JSON.stringify(got) === JSON.stringify(want);
    case '!=': return JSON.stringify(got) !== JSON.stringify(want);
    case '<': return got < want; case '<=': return got <= want; case '>': return got > want; case '>=': return got >= want;
    case 'near': return typeof got === 'number' && Math.abs(got - want) <= tol;
    default: throw new StudioError('E_SCHEMA', `unknown op ${op}`);
  }
};
const at = (v, p) => p.split('.').reduce((o, k) => (o === undefined || o === null ? undefined : o[k]), v);
const ptr = (v, p) => p.split('/').slice(1).map((t) => t.replace(/~1/g, '/').replace(/~0/g, '~')).reduce((o, k) => (o === undefined || o === null ? undefined : o[k]), v);

/**
 * Check a run's assertions. `facts`: {state (the projection at the end), events (every event of the run, from the
 * recording), entities: {id: state}, files: {user path: parsed JSON | null}, result (a synthetic command's)}.
 * Returns [{assertion, ok, got, detail}].
 */
export function checkAssertions(assertions, facts) {
  // a scenario's ticks are Studio's: the one an event ran at. Only where none of its kind ran, the one that the game stamped on it (what happens between two
  // ticks has the one before, and events.since shows that): never both at once, or two cards in a row would be two events of one tick
  const during = (evs, tick) => { const ran = evs.filter((e) => eventTick(e) === tick); return ran.length ? ran : evs.filter((e) => namedTick(e) === tick); };
  return assertions.map((a) => {
    let ok; let got; let detail;
    if (a.path !== undefined && a.at !== undefined) { got = at(facts.state, a.path); ok = cmp(got, a.op, a.value, a.tolerance); detail = `${a.path} is ${JSON.stringify(got)} at the end`; }
    else if (a.event !== undefined) {
      const kind = facts.events.filter((e) => e.kind === a.event); const evs = a.tick === undefined ? kind : during(kind, a.tick); got = evs.length;
      ok = (a.count === undefined || got === a.count) && (a.min === undefined || got >= a.min) && (a.max === undefined || got <= a.max) && (a.tick === undefined || got > 0);
      detail = `${got} "${a.event}" event${got === 1 ? '' : 's'}${a.tick !== undefined ? ` at tick ${a.tick}` : ''} (ticks ${facts.events.filter((e) => e.kind === a.event).map(namedTick).slice(0, 8).join(', ') || 'none'})`;
    } else if (a.not_event !== undefined) { got = facts.events.filter((e) => e.kind === a.not_event).length; ok = got === 0; detail = `${got} "${a.not_event}" events`; }
    else if (a.entity !== undefined) { got = facts.entities[a.entity]?.[a.field]; ok = cmp(got, a.op, a.value, a.tolerance); detail = `${a.entity}.${a.field} is ${JSON.stringify(got)}`; }
    else if (a.file !== undefined) {
      // a file read is {exists, json, bytes}; a file that exists but is not JSON is said as such (review F10)
      const raw = facts.files[a.file]; const fr = raw && raw.__file ? raw : raw === null || raw === undefined ? { exists: false } : { exists: true, json: raw };
      got = fr.json === undefined ? undefined : ptr(fr.json, a.path); ok = got !== undefined && cmp(got, a.op, a.value, a.tolerance);
      detail = !fr.exists ? `${a.file} does not exist` : fr.json === undefined ? `${a.file} exists but is not JSON (${fr.bytes ?? '?'} bytes)` : `${a.file}${a.path} is ${JSON.stringify(got)}`;
    } else if (a.end !== undefined) { got = facts.end?.[a.end] ?? undefined; ok = got !== undefined && got !== null && cmp(Number(got), a.op, a.value, a.tolerance); detail = `the run's ${a.end} is ${JSON.stringify(got ?? null)}`; }
    else if (a.path !== undefined) { got = ptr(facts.result, a.path); ok = cmp(got, a.op, a.value, a.tolerance); detail = `${a.path} of the answer is ${JSON.stringify(got)}`; }
    else throw new StudioError('E_SCHEMA', `an assertion of no kind: ${JSON.stringify(a)}`);
    return { assertion: a, ok, got: got === undefined ? null : got, detail };
  });
}
