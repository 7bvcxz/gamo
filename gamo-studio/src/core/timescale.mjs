// Time-equivalence core (Step 19, architecture/TIME_EQUIVALENCE.md): the suite format, what a divergence is
// attributed to, whether each dimension was exercised at all, ticks dropped, the release claims a matrix decides,
// and the host context a report records. Pure functions; the runs are in src/features/timescale/commands.mjs.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import Ajv2020 from 'ajv/dist/2020.js';
import { STUDIO_ROOT } from './paths.mjs';
import { compareRuns } from './replays.mjs';
import { PHONE_VIEWPORT } from './device.mjs';
import { bodyDifferences } from './snapshots.mjs';

export const SUITE_FORMAT = 'gamo-timescale-suite';
const schema = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'timescale-suite.schema.json'), 'utf8'));
const ajv = new Ajv2020({ allErrors: true, strict: false, allowUnionTypes: true }); const validate = ajv.compile(schema);

/** The problems of a suite document ([] when valid): its schema, then its meaning (ids, references, ticks). */
export function suiteProblems(doc, { endTick = null } = {}) {
  const out = [];
  if (!validate(doc)) { for (const e of validate.errors) out.push({ code: 'schema', path: e.instancePath, detail: e.message }); return out; }
  const ids = doc.cells.map((c) => c.id); const dup = ids.filter((x, i) => ids.indexOf(x) !== i);
  if (dup.length) out.push({ code: 'duplicate_cell', path: '/cells', detail: `cell ids are not unique: ${[...new Set(dup)].join(', ')}` });
  const known = new Set(ids);
  doc.faults.forEach((f, i) => {
    for (const c of f.cells) if (!known.has(c)) out.push({ code: 'unknown_cell', path: `/faults/${i}`, detail: `fault ${f.id} names no cell ${c}` });
    if (!doc.dimensions[f.dimension]) out.push({ code: 'unknown_dimension', path: `/faults/${i}`, detail: `fault ${f.id} names no dimension ${f.dimension}` });
  });
  doc.release.forEach((r, i) => {
    for (const c of r.cells) if (!known.has(c)) out.push({ code: 'unknown_cell', path: `/release/${i}`, detail: `claim "${r.capability}" names no cell ${c}` });
    if (!r.advertised && !r.limitation) out.push({ code: 'unstated_limitation', path: `/release/${i}`, detail: `claim "${r.capability}" is not advertised and says no limitation` });
  });
  doc.cells.forEach((c, i) => {
    const ats = (c.program ?? []).map((p) => p.at);
    if (ats.some((a, k) => k > 0 && a < ats[k - 1])) out.push({ code: 'program_order', path: `/cells/${i}/program`, detail: `cell ${c.id}: the program's ticks are not in order` });
    if (endTick !== null && ats.some((a) => a >= endTick)) out.push({ code: 'program_after_end', path: `/cells/${i}/program`, detail: `cell ${c.id}: a program step at or after the route's end (${endTick})` });
    (c.program ?? []).forEach((p, k) => {
      const acts = ['mode', 'speed', 'draw_hz', 'pause_ms', 'load_ms', 'save_resume', 'capture_frames'].filter((x) => p[x] !== undefined);
      if (!acts.length) out.push({ code: 'empty_step', path: `/cells/${i}/program/${k}`, detail: `cell ${c.id}: a program step at ${p.at} does nothing` });
      if (p.capture_frames !== undefined && c.runtime !== 'native-rendered') out.push({ code: 'capture_headless', path: `/cells/${i}/program/${k}`, detail: `cell ${c.id}: frames are captured in a rendered session only` });
      if ((p.save_resume || p.load_ms !== undefined) && c.runtime === 'web') out.push({ code: 'web_unsupported', path: `/cells/${i}/program/${k}`, detail: `cell ${c.id}: a save and resume or a load on the Web is not part of this matrix` });
    });
    if (c.cpu === 'one-core-lowest-priority' && c.runtime === 'web') out.push({ code: 'web_unsupported', path: `/cells/${i}`, detail: `cell ${c.id}: the browser's processes are not pinned` });
  });
  if (endTick !== null) for (const p of doc.probes) if (p >= endTick) out.push({ code: 'probe_after_end', path: '/probes', detail: `probe ${p} is at or after the route's end (${endTick}); the end is always a probe` });
  return out;
}

/** Every per-tick projection path the dimensions name: recorded every tick beside the hash. */
export const dimensionPaths = (dims) => [...new Set(Object.values(dims).flatMap((d) => d.paths ?? []))].sort();

const topOf = (p) => p.split('.')[0];
/**
 * Which dimensions a divergence belongs to. `first` is compareRuns' first_divergence (its top-level fields), `rec`
 * and `play` the two recorded ticks there (their `values` for the dimension paths); `events` the first event
 * difference; `whole` the whole-state keys that differ at a probe; `presentation` the presentation paths.
 */
export function attribute(dims, { first = null, rec = null, play = null, event = null, whole = [], presentation = [] } = {}) {
  const out = new Set();
  for (const [name, d] of Object.entries(dims)) {
    for (const p of d.paths ?? []) {
      if (first && rec && play && rec.values?.[p] !== undefined && JSON.stringify(rec.values[p]) !== JSON.stringify(play.values?.[p])) out.add(name);
      // a path whose field was not recorded as values at all is attributed by its top-level field (when values of that
      // field were recorded, they say which paths differ)
      const recorded = Object.keys(rec?.values ?? {}).some((k) => topOf(k) === topOf(p));
      if (first && !recorded && (first.fields ?? []).includes(topOf(p))) out.add(name);
    }
    if (event && (d.events ?? []).some((k) => k === event.recorded?.kind || k === event.played?.kind)) out.add(name);
    for (const w of d.whole ?? []) if (whole.some((x) => x === w || x.startsWith(`${w}.`) || w.startsWith(`${x}.`))) out.add(name);
    for (const p of d.presentation ?? []) if (presentation.includes(p)) out.add(name);
  }
  return [...out].sort();
}

/**
 * Was each dimension exercised by the baseline (an equality of a value that never changed proves nothing)? Counts the
 * distinct values of its paths over the recorded ticks, its events in the log, and its whole-state keys across the probes.
 */
export function exercised(dims, { ticks = [], events = [], probes = [] } = {}) {
  const out = {};
  for (const [name, d] of Object.entries(dims)) {
    const distinct = (d.paths ?? []).map((p) => new Set(ticks.map((t) => JSON.stringify(t.values?.[p] ?? null))).size);
    const evs = events.filter((e) => (d.events ?? []).includes(e.kind)).length;
    const whole = (d.whole ?? []).map((w) => new Set(probes.map((pr) => JSON.stringify(pick(pr.body, w)))).size);
    const pres = (d.presentation ?? []).map((p) => new Set(probes.map((pr) => JSON.stringify(pick(pr.presentation, p)))).size);
    const changes = Math.max(0, ...distinct.map((n) => n - 1), ...whole.map((n) => n - 1), ...pres.map((n) => n - 1));
    out[name] = { distinct_values: Math.max(0, ...distinct, ...whole, ...pres), events: evs, exercised: changes > 0 || evs > 0 };
  }
  return out;
}
export function pick(obj, dotted) {
  return dotted.split('.').reduce((o, k) => (o === undefined || o === null ? undefined : o[k]), obj);
}

/** Ticks the play should have recorded once and did not, or recorded twice (every tick from the start to the end is recorded: `every` 1). */
export function droppedTicks(startTick, endTick, ticks) {
  const seen = new Set(ticks.map((t) => Number(t.tick)));
  const missing = []; for (let t = Number(startTick) + 1; t <= Number(endTick); t++) if (!seen.has(t)) missing.push(t);
  return { expected: Number(endTick) - Number(startTick), recorded: seen.size, dropped: missing.length, first_missing: missing[0] ?? null, duplicates: ticks.length - seen.size };
}

/**
 * What a cell ran must be what the baseline ran (the issue: equal build, config and asset versions): the same source
 * tree, Studio SDK, adapter, and (between native sessions) engine binary; the engine version everywhere (the Web runs
 * its own build of it). Returns the differences (Step 19 review M-4).
 */
export function identityProblems(base, cell) {
  const out = [];
  for (const k of ['source_tree_sha256', 'sdk_sha256', 'adapter_manifest_sha256', 'adapter_script_sha256', 'engine_version']) if (base?.[k] !== cell?.[k]) out.push({ key: k, baseline: base?.[k] ?? null, cell: cell?.[k] ?? null });
  if (base?.runtime !== 'web' && cell?.runtime !== 'web' && base?.engine_binary_sha256 !== cell?.engine_binary_sha256) out.push({ key: 'engine_binary_sha256', baseline: base?.engine_binary_sha256 ?? null, cell: cell?.engine_binary_sha256 ?? null });
  return out;
}

/**
 * Whether a segment's measured speed fits what it asked (review M-1): never more than 1.25 times the request; and, where
 * the speed is the host's to give (headless, or rendered with a capped draw rate), at least half of it. Drawing every
 * iteration is bound by the host's renderer and is measured, not floored (delta N-1: false failures under load). Short,
 * loaded or CPU-limited segments, and `max` and step, are measured only.
 */
export function speedProblems({ runtime, drawHz = null, mode, speed, effective, ticks, loaded = false, cpuLimited = false }) {
  const s = Number(speed); const out = [];
  if (mode !== 'engine-fixed-step' || !Number.isFinite(s) || ticks < 30 || effective === null || effective === undefined || loaded || cpuLimited) return out;
  if (effective > s * 1.25) out.push(`measured ${effective}x for ${s}x: faster than asked`);
  const floored = runtime === 'native-headless' || (runtime === 'native-rendered' && drawHz !== null && drawHz > 0);
  if (floored && effective < s * 0.5) out.push(`measured ${effective}x for ${s}x: the speed did not take effect`);
  return out;
}

/** The whole-state keys of a probe body (game.*, the runner's queue, files) that no dimension declares (delta N-4). What is compared by nothing (sound's wall time, the picture beside the state: snapshots.mjs) needs no dimension. */
export function undeclaredKeys(dims, body) {
  const declared = Object.values(dims).flatMap((d) => d.whole ?? []);
  const keys = [...Object.keys(body?.game ?? {}).filter((k) => k !== 'wall' && k !== 'picture').map((k) => `game.${k}`), 'runner.pending_inputs', ...(body?.files ? ['files'] : [])];
  return keys.filter((k) => !declared.some((w) => k === w || k.startsWith(`${w}.`) || w.startsWith(`${k}.`)));
}

/**
 * Whether a matrix decides a release: it passed, on committed code (a checkout git cannot judge, `dirty: null`, is not that),
 * with an adapter that conformance saw live on this game (AUDIT H3).
 */
export const decidesRelease = (pass, identity) => pass === true && identity.dirty === false && identity.conformance === 'verified';

/**
 * The matrix's verdict (Step 19 review M-5: an unexercised dimension did not fail it): the baseline whole and its route's
 * own checks holding, every declared dimension exercised, every cell passing (equal, and run as its program says), every
 * fault caught, every advertised claim holding. `identity` says what was tested. Returns {pass, why, release_eligible}; without an
 * identity no release is decided.
 */
export function matrixVerdict({ baseOk = true, routeChecks = [], exercisedBy = {}, cells = [], faults = [], release = [], undeclared = [], identity = {} }) {
  const why = [];
  for (const k of undeclared) why.push(`whole-state key ${k} belongs to no dimension: declare it, so a difference in it is attributed`);
  if (!baseOk) why.push('the baseline is not whole (a tick dropped or duplicated, or the game\'s tick behind)');
  for (const c of routeChecks.filter((x) => !x.ok)) why.push(`the route's own check fails: ${c.detail}`);
  for (const [d, e] of Object.entries(exercisedBy)) if (!e.exercised) why.push(`dimension ${d} was never exercised by the route: its equality proves nothing`);
  for (const c of cells) if (!c.pass) why.push(`cell ${c.id}: ${c.error ? c.error.code : !c.equal ? 'not equal' : (c.violations ?? []).map((v) => v.detail).join('; ') || 'failed'}`);
  for (const f of faults) if (!f.caught) why.push(`fault ${f.id} was not caught`);
  for (const r of release.filter((x) => x.advertised && !x.holds)) why.push(`claim "${r.capability}" does not hold`);
  return { pass: why.length === 0, why, release_eligible: decidesRelease(why.length === 0, identity) };
}

/**
 * The release claims: an advertised claim passes when each of its cells ran, is equal to the baseline, dropped
 * nothing, and (with min_effective) measured at least that effective speed. A claim that is not advertised is a
 * measured limitation: reported, never claimed, and never a failure of the matrix.
 */
export function releaseVerdicts(claims, cells) {
  const byId = new Map(cells.map((c) => [c.id, c]));
  return claims.map((r) => {
    const why = [];
    for (const id of r.cells) {
      const c = byId.get(id);
      if (!c || c.skipped) { why.push(`${id}: not run${c?.skipped ? ` (${c.skipped})` : ''}`); continue; }
      if (c.error) { why.push(`${id}: ${c.error.code ?? 'error'}`); continue; }
      if (!c.equal) why.push(`${id}: not equal to the baseline${c.first_divergence ? ` (first divergence at tick ${c.first_divergence.tick}: ${(c.dimensions ?? []).join(', ') || 'unattributed'})` : ''}`);
      if (c.ticks?.dropped) why.push(`${id}: ${c.ticks.dropped} ticks dropped`);
      for (const v of c.violations ?? []) why.push(`${id}: ${v.detail}`);
      if (r.min_effective !== undefined) {
        const e = c.speed?.effective;
        if (typeof e !== 'number') why.push(`${id}: no measured effective speed`);
        else if (e < r.min_effective) why.push(`${id}: measured ${e.toFixed(2)}x, below ${r.min_effective}x`);
      }
    }
    const holds = why.length === 0;
    return { capability: r.capability, advertised: r.advertised, cells: r.cells, min_effective: r.min_effective ?? null, holds,
      verdict: r.advertised ? (holds ? 'pass' : 'fail') : (holds ? 'met (not advertised)' : 'limitation'), why, limitation: r.limitation ?? null };
  });
}

/** The host a matrix ran on (its numbers are this host's, not a promise). */
export function hostContext() {
  const cpus = os.cpus();
  return { cpu_model: cpus[0]?.model ?? 'unknown', cores: cpus.length, mem_total_mb: Math.round(os.totalmem() / 1048576), mem_free_mb: Math.round(os.freemem() / 1048576),
    mem_available_mb: memAvailable(), load: os.loadavg().map((x) => Number(x.toFixed(2))), platform: `${os.platform()} ${os.release()}`, node: process.version };
}
function memAvailable() {
  try { const m = fs.readFileSync('/proc/meminfo', 'utf8').match(/^MemAvailable:\s+(\d+) kB/m); return m ? Math.round(Number(m[1]) / 1024) : null; } catch { return null; }
}

/** A process and every process under it (a rendered session is xvfb-run, Xvfb and Godot), from /proc. */
export function processTree(pid) {
  if (!pid) return [];
  const parent = new Map();
  for (const d of fs.readdirSync('/proc')) {
    if (!/^\d+$/.test(d)) continue;
    try { const s = fs.readFileSync(`/proc/${d}/stat`, 'utf8'); parent.set(Number(d), Number(s.slice(s.lastIndexOf(')') + 2).split(' ')[1])); } catch {}
  }
  const out = [Number(pid)]; for (let i = 0; i < out.length; i++) for (const [c, p] of parent) if (p === out[i] && !out.includes(c)) out.push(c);
  return out.filter((p) => parent.has(p));
}
/** CPU time (ms, user + system, every thread) and peak resident memory (MB) of a process tree: the sum over its processes, the largest one's peak. */
export function procStats(pid) {
  const tree = processTree(pid); if (!tree.length) return null;
  let cpu = 0; let peak = 0; let peakSum = 0; const procs = [];
  for (const p of tree) {
    try {
      const stat = fs.readFileSync(`/proc/${p}/stat`, 'utf8'); const f = stat.slice(stat.lastIndexOf(')') + 2).split(' ');
      const ms = ((Number(f[11]) + Number(f[12])) * 1000) / 100;   // USER_HZ on Linux
      const st = fs.readFileSync(`/proc/${p}/status`, 'utf8'); const hwm = Number(st.match(/^VmHWM:\s+(\d+) kB/m)?.[1] ?? 0) / 1024;
      cpu += ms; peak = Math.max(peak, hwm); peakSum += hwm; procs.push({ pid: p, name: stat.slice(stat.indexOf('(') + 1, stat.lastIndexOf(')')), cpu_ms: ms, peak_rss_mb: Math.round(hwm) });
    } catch {}
  }
  return { cpu_ms: cpu, peak_rss_mb: Math.round(peak), peak_rss_mb_sum: Math.round(peakSum), processes: procs };
}

/**
 * The whole-state keys that differ, as finely as the dimensions declare them (Step 28 time QA D2). bodyDifferences names a
 * top-level key (`game.main`); when dimensions declare keys inside it (`game.main._save_t`), each of those is compared and
 * the ones that differ replace it, so a difference is attributed to the dimension that owns that field and no other. The
 * key itself stays when its other fields (no dimension names them) differ too: it is then attributed by prefix and named
 * unattributed. Numbers are compared as bodyDifferences compares them (12 significant digits).
 */
export function refineWhole(dims, keys, a, b) {
  const declared = Object.values(dims).flatMap((d) => d.whole ?? []);
  const norm = (v) => (typeof v === 'number' ? Number(v.toPrecision(12)) : Array.isArray(v) ? v.map(norm) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).sort(([x], [y]) => (x < y ? -1 : x > y ? 1 : 0)).map(([k, x]) => [k, norm(x)])) : v);
  const same = (x, y) => JSON.stringify(norm(x ?? null)) === JSON.stringify(norm(y ?? null));
  return keys.flatMap((k) => {
    const subs = declared.filter((w) => w.startsWith(`${k}.`)); if (!subs.length) return [k];
    const out = subs.filter((w) => !same(pick(a, w), pick(b, w)));
    // the fields no dimension names: the key without its declared children (one level down; deeper ones are compared above)
    const rest = (v) => { if (!v || typeof v !== 'object' || Array.isArray(v)) return v; const c = { ...v }; for (const w of subs) { const t = w.slice(k.length + 1); if (!t.includes('.')) delete c[t]; } return c; };
    return !same(rest(pick(a, k)), rest(pick(b, k))) || !out.length ? [k, ...out] : out;
  });
}

/** A checkpoint's save files with what the manifest declares wall time (persistence.wall_text) taken out; without a declaration, as they are. By bytes: only a file that holds the text is changed, and nothing but the text in it. */
export function maskFiles(files, wallText = []) {
  if (!files || !wallText.length) return files;
  const res = wallText.map((w) => new RegExp(w.match, 'g'));
  return Object.fromEntries(Object.entries(files).map(([k, v]) => [k, typeof v === 'string' ? res.reduce((t, re) => t.replace(re, '<wall time>'), Buffer.from(v, 'base64').toString('latin1')) : v]));
}

/** The window and the device a route is played in, in one cell. A finger's place is a place in one window: a touch route has the window it names, or a phone's, in every cell; a desktop's route has the two it always had (Step 34, review m7). */
export function cellSession(cell, route) {
  const runtime = cell.runtime ?? 'native-headless'; const device = route?.session?.device; const viewport = cell.viewport ?? (device === 'touch' ? route.session.viewport ?? PHONE_VIEWPORT : runtime === 'native-rendered' ? '640x360' : undefined);
  return { runtime, viewport, device: device ?? null };
}

/** One cell against the baseline: tick by tick (hash and dimension paths), event and input order, and the whole state and presentation at every probe. */
export function compareCell(suite, base, play, { wallText = [] } = {}) {
  if (wallText.length) {
    const masked = (r) => ({ ...r, probes: r.probes.map((p) => ({ ...p, body: { ...p.body, files: maskFiles(p.body?.files, wallText) } })) });
    base = masked(base); play = masked(play);
  }
  const cmp = compareRuns({ ...base.recording, header: {} }, { ...play.recording, header: {} });
  const probes = base.probes.map((bp) => {
    const pp = play.probes.find((x) => x.tick === bp.tick);
    if (!pp) return { tick: bp.tick, missing: true };
    // the runner section's clock fields are the cell's (its mode and speed), not state: compared are its queue and the game's.
    // The queue is the same inputs in the same (tick, seq) order; the seq numbers themselves only order inputs and are
    // allocated in the order they were sent (a scenario's list, a recording's entries), so they are not compared
    const queue = (b) => [...(b.runner?.pending_inputs ?? [])].sort((x, y) => Number(x.tick) - Number(y.tick) || Number(x.seq ?? 0) - Number(y.seq ?? 0)).map(({ seq, ...rest }) => { void seq; return rest; });
    const whole = refineWhole(suite.dimensions, bodyDifferences({ game: bp.body.game, runner: { pending_inputs: queue(bp.body) }, files: bp.body.files }, { game: pp.body.game, runner: { pending_inputs: queue(pp.body) }, files: pp.body.files }), bp.body, pp.body);
    const presPaths = Object.values(suite.dimensions).flatMap((d) => d.presentation ?? []);
    const pres = presPaths.filter((p) => JSON.stringify(pick(bp.presentation, p) ?? null) !== JSON.stringify(pick(pp.presentation, p) ?? null));
    const short = (v) => { const t = JSON.stringify(v ?? null); return t.length > 400 ? `${t.slice(0, 400)}…` : t; };
    const detail = whole.slice(0, 4).map((k) => ({ key: k, baseline: short(pick({ game: bp.body.game, runner: bp.body.runner, files: bp.body.files }, k)), cell: short(pick({ game: pp.body.game, runner: pp.body.runner, files: pp.body.files }, k)) }));
    return { tick: bp.tick, state_hash_equal: bp.state_hash === pp.state_hash, whole_state_differs: whole, presentation_differs: pres, ...(detail.length ? { whole_state_detail: detail } : {}) };
  });
  const firstProbe = probes.find((p) => p.missing || !p.state_hash_equal || p.whole_state_differs.length || p.presentation_differs.length) ?? null;
  // the dimension paths' recorded values, every tick, compared even where the hash agrees (Step 19 review M-3: the hash is
  // built from a projection that snaps positions to 1e-4; the float fingerprint path carries their bits)
  const byTick = new Map(play.recording.ticks.map((t) => [Number(t.tick), t]));
  let valueDiff = null;
  for (const r of base.recording.ticks) {
    const p = byTick.get(Number(r.tick)); if (!p || !r.values) continue;
    const paths = Object.keys(r.values).filter((k) => JSON.stringify(r.values[k] ?? null) !== JSON.stringify(p.values?.[k] ?? null));
    if (paths.length) { valueDiff = { tick: Number(r.tick), fields: paths, by: 'values' }; break; }
  }
  if (valueDiff && (!cmp.first_divergence || valueDiff.tick < cmp.first_divergence.tick)) { cmp.first_divergence = valueDiff; cmp.state_equal = false; cmp.equal = false; }
  const at = cmp.first_divergence?.tick;
  const rec = at !== undefined ? base.recording.ticks.find((t) => Number(t.tick) === at) : null; const pl = at !== undefined ? play.recording.ticks.find((t) => Number(t.tick) === at) : null;
  const dims = attribute(suite.dimensions, { first: cmp.first_divergence, rec, play: pl, event: cmp.first_event_difference,
    whole: firstProbe?.whole_state_differs ?? [], presentation: firstProbe?.presentation_differs ?? [] });
  // a whole-state key no dimension declares is still a difference, named as unattributed, never dropped
  if (firstProbe) {
    const declared = Object.values(suite.dimensions).flatMap((d) => d.whole ?? []);
    // a key only its children are declared for, differing in its other fields (refineWhole kept it), is unattributed too
    if ((firstProbe.whole_state_differs ?? []).some((k) => !declared.some((w) => k === w || k.startsWith(`${w}.`)))) dims.push('unattributed');
  }
  const equal = cmp.equal && !firstProbe && !play.ticks.dropped && !play.ticks.duplicates && play.ticks.game_tick_matches;
  return { equal, ticks_compared: cmp.compared, state_equal: cmp.state_equal, log_equal: cmp.log_equal, first_divergence: cmp.first_divergence ? { tick: cmp.first_divergence.tick, fields: cmp.first_divergence.fields, missing: cmp.first_divergence.missing ?? false, by: cmp.first_divergence.by ?? 'hash' } : null,
    first_event_difference: cmp.first_event_difference, first_input_difference: cmp.first_input_difference, probes, first_probe_difference: firstProbe ? firstProbe.tick : null, dimensions: dims };
}
