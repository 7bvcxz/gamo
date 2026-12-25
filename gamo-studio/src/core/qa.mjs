// QA gate core (Step 21, architecture/QA_GATES.md): suite manifests, requirements and their coverage, selection by
// risk, quarantine with an owner and an expiry, the gate's statuses (passed, failed, blocked, not-run, unsupported —
// counted apart, never merged), performance summaries and budgets, the audio analysis (game-time pairing, onsets,
// availability, polyphony, clipping), content invariants (balance), defect records and run comparison. Pure
// functions; the runs are in src/features/qa/commands.mjs.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import Ajv2020 from 'ajv/dist/2020.js';
import { STUDIO_ROOT } from './paths.mjs';

export const SUITE_FORMAT = 'gamo-qa-suite';
export const STATUSES = Object.freeze(['passed', 'failed', 'blocked', 'not-run', 'unsupported']);
export const SUITE_KINDS = Object.freeze(['unit', 'functional', 'real-play', 'visual', 'time', 'save', 'regression', 'performance', 'audio', 'release']);
export const SEVERITIES = Object.freeze(['blocker', 'major', 'minor', 'trivial']);
export const DEFECT_STATUSES = Object.freeze(['open', 'diagnosed', 'fixed', 'verified', 'reopened', 'rejected']);
export const QUARANTINE_MAX_DAYS = 30;
const RANK = Object.freeze({ passed: 0, 'not-run': 1, unsupported: 2, blocked: 3, failed: 4 });
// One error code per gate status, so the exit code tells them apart (ADR-0011): failed 1, unsupported 3, blocked 5, not-run 7.
export const GATE_ERROR = Object.freeze({ failed: 'E_CHECK_FAILED', blocked: 'E_RUNTIME', unsupported: 'E_UNSUPPORTED', 'not-run': 'E_NOT_RUN' });

const schema = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'qa-suite.schema.json'), 'utf8'));
const ajv = new Ajv2020({ allErrors: true, strict: false, allowUnionTypes: true }); const validate = ajv.compile(schema);
const REQ_RE = /^[A-Z][A-Z0-9-]{1,47}$/;
const RISKS = ['low', 'medium', 'high'];

/** The problems of a suite manifest ([] when valid): its schema, unique check ids, requirements that exist. */
export function suiteProblems(doc, { requirements = null } = {}) {
  const out = [];
  if (!validate(doc)) { for (const e of validate.errors) out.push({ code: 'schema', path: e.instancePath, detail: e.message }); return out; }
  const ids = doc.checks.map((c) => c.id); const dup = ids.filter((x, i) => ids.indexOf(x) !== i);
  if (dup.length) out.push({ code: 'duplicate_check', path: '/checks', detail: `check ids are not unique: ${[...new Set(dup)].join(', ')}` });
  if (requirements) doc.checks.forEach((c, i) => c.requirements.forEach((r) => { if (!requirements.has(r)) out.push({ code: 'unknown_requirement', path: `/checks/${i}`, detail: `check ${c.id} cites ${r}, which the requirements file does not list` }); }));
  doc.checks.forEach((c, i) => (c.type === 'save' ? c.with?.moments ?? [] : []).forEach((m) => { if (!(c.with.checkpoints ?? []).includes(m.at)) out.push({ code: 'moment_without_checkpoint', path: `/checks/${i}/with/moments`, detail: `check ${c.id} says what is there at ${m.at}, where it takes no checkpoint` }); }));
  doc.checks.forEach((c, i) => { if (!c.always && !(c.paths ?? []).length && !(c.kinds ?? []).length && !c.risk) out.push({ code: 'never_selected', path: `/checks/${i}`, detail: `check ${c.id} has no always, paths, kinds or risk: no change would select it` }); });
  return out;
}

/** The requirements file: ids, text, risk; unique ids. */
export function requirementsProblems(doc) {
  const out = [];
  if (!doc || doc.format !== 'gamo-qa-requirements' || doc.format_version !== 1 || !Array.isArray(doc.requirements)) return [{ code: 'schema', path: '', detail: 'expected {format: "gamo-qa-requirements", format_version: 1, requirements: [...]}' }];
  const seen = new Set();
  doc.requirements.forEach((r, i) => {
    if (!r || !REQ_RE.test(r.id ?? '')) out.push({ code: 'schema', path: `/requirements/${i}`, detail: `id must match ${REQ_RE}` });
    else if (seen.has(r.id)) out.push({ code: 'duplicate_requirement', path: `/requirements/${i}`, detail: `${r.id} is listed twice` }); else seen.add(r.id);
    if (typeof r?.text !== 'string' || r.text.length < 10) out.push({ code: 'schema', path: `/requirements/${i}`, detail: 'text must say what is required (10 characters or more)' });
    if (r?.risk !== undefined && !RISKS.includes(r.risk)) out.push({ code: 'schema', path: `/requirements/${i}`, detail: `risk is one of ${RISKS.join(', ')}` });
  });
  return out;
}

const dayMs = 86400000;
const isDate = (s) => typeof s === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s) && !Number.isNaN(Date.parse(`${s}T00:00:00Z`));
/** The quarantine file: every entry names a check that exists, an owner, a reason and an expiry no more than QUARANTINE_MAX_DAYS after it began. */
export function quarantineProblems(doc, { checks = null, now = new Date() } = {}) {
  const out = [];
  if (!doc || doc.format !== 'gamo-qa-quarantine' || doc.format_version !== 1 || !Array.isArray(doc.entries)) return [{ code: 'schema', path: '', detail: 'expected {format: "gamo-qa-quarantine", format_version: 1, entries: [...]}' }];
  const seen = new Set();
  doc.entries.forEach((e, i) => {
    const at = `/entries/${i}`;
    if (typeof e?.check !== 'string' || !/^[a-z0-9][a-z0-9-]*\/[a-z0-9][a-z0-9-]*$/.test(e.check)) { out.push({ code: 'schema', path: at, detail: 'check is "<suite>/<check>"' }); return; }
    if (seen.has(e.check)) out.push({ code: 'duplicate_quarantine', path: at, detail: `${e.check} is quarantined twice` }); seen.add(e.check);
    if (checks && !checks.has(e.check)) out.push({ code: 'unknown_check', path: at, detail: `${e.check} is not a check of any suite` });
    if (typeof e.owner !== 'string' || e.owner.trim().length < 2) out.push({ code: 'no_owner', path: at, detail: 'a quarantine has an owner' });
    if (typeof e.reason !== 'string' || e.reason.trim().length < 10) out.push({ code: 'no_reason', path: at, detail: 'a quarantine says why (10 characters or more)' });
    if (!isDate(e.since) || !isDate(e.expires)) out.push({ code: 'no_expiry', path: at, detail: 'since and expires are dates (YYYY-MM-DD)' });
    else {
      if ((Date.parse(e.expires) - Date.parse(e.since)) / dayMs > QUARANTINE_MAX_DAYS || Date.parse(e.expires) < Date.parse(e.since)) out.push({ code: 'expiry_too_far', path: at, detail: `a quarantine lasts at most ${QUARANTINE_MAX_DAYS} days from its start` });
      // a quarantine starts today or earlier, and ends within 30 days of today: a future start would stretch it (Step 21 review F4)
      const today = Date.parse(`${now.toISOString().slice(0, 10)}T00:00:00Z`);
      if (Date.parse(e.since) > today) out.push({ code: 'future_start', path: at, detail: `a quarantine starts no later than today (${e.since} is in the future)` });
      else if ((Date.parse(e.expires) - today) / dayMs > QUARANTINE_MAX_DAYS && !out.some((x) => x.path === at && x.code === 'expiry_too_far')) out.push({ code: 'expiry_too_far', path: at, detail: `a quarantine ends within ${QUARANTINE_MAX_DAYS} days of today` });
    }
  });
  return out;
}
/** A check's quarantine at a moment: null, or the entry and whether it is still in force (it expires at the end of its day, UTC). */
export function quarantineState(doc, key, now = new Date()) {
  const e = (doc?.entries ?? []).find((x) => x.check === key); if (!e) return null;
  const end = Date.parse(`${e.expires}T23:59:59.999Z`); const start = Date.parse(`${e.since}T00:00:00Z`);
  return { owner: e.owner, reason: e.reason, since: e.since, expires: e.expires, defect: e.defect ?? null, active: now.getTime() >= start && now.getTime() <= end, expired: now.getTime() > end, not_started: now.getTime() < start };
}

/** Requirement → checks; requirements no check covers; checks citing no listed requirement. */
export function coverage(requirements, suites) {
  const by = new Map(requirements.map((r) => [r.id, []])); const unknown = [];
  for (const s of suites) for (const c of s.checks) for (const r of c.requirements) { if (by.has(r)) by.get(r).push(`${s.id}/${c.id}`); else unknown.push({ check: `${s.id}/${c.id}`, requirement: r }); }
  const rows = requirements.map((r) => ({ id: r.id, text: r.text, risk: r.risk ?? null, checks: by.get(r.id) }));
  return { requirements: rows, uncovered: rows.filter((r) => !r.checks.length).map((r) => r.id), unknown, covered: rows.filter((r) => r.checks.length).length, total: rows.length };
}

/** A glob over a game's relative paths: `*` within a segment, `**` across segments, `?` one character. */
export function globMatch(glob, p) {
  let re = '';
  for (let i = 0; i < glob.length; i++) {
    const ch = glob[i];
    if (ch === '*' && glob[i + 1] === '*') { re += '.*'; i += 1; if (glob[i + 1] === '/') i += 1; }
    else if (ch === '*') re += '[^/]*'; else if (ch === '?') re += '[^/]'; else re += ch.replace(/[.+^${}()|[\]\\]/g, '\\$&');
  }
  return new RegExp(`^${re}$`).test(p);
}

/** Which checks a change selects, each with why; with no change every check is selected ("the whole gate"). */
export function selectChecks(suites, change = null) {
  const out = [];
  for (const s of suites) for (const c of s.checks) {
    const key = `${s.id}/${c.id}`;
    if (!change) { out.push({ key, suite: s.id, check: c, selected: true, why: 'no change given: the whole gate' }); continue; }
    const why = [];
    if (c.always) why.push('always');
    const hit = (change.paths ?? []).filter((p) => (c.paths ?? []).some((g) => globMatch(g, p))); if (hit.length) why.push(`touches ${hit.slice(0, 3).join(', ')}`);
    const kinds = (change.kinds ?? []).filter((k) => (c.kinds ?? []).includes(k)); if (kinds.length) why.push(`kind ${kinds.join(', ')}`);
    if (c.risk && change.risk && RISKS.indexOf(change.risk) >= RISKS.indexOf(c.risk)) why.push(`risk ${change.risk} ≥ ${c.risk}`);
    out.push({ key, suite: s.id, check: c, selected: why.length > 0, why: why.length ? why.join('; ') : 'not selected: the change touches nothing this check covers' });
  }
  return out;
}

/**
 * The gate from check results ({key, status, required, selected, quarantine}). Only selected, required checks decide
 * it; a failure or block of a check under an active quarantine is listed and does not decide it; an expired
 * quarantine decides like none. The status is the worst present: failed > blocked > unsupported > not-run > passed.
 */
export function gateOf(results) {
  const counts = Object.fromEntries(STATUSES.map((s) => [s, 0])); let notSelected = 0;
  const why = []; const quarantined = []; let worst = null;
  for (const r of results) {
    if (!r.selected) { notSelected += 1; continue; }
    counts[r.status] += 1;
    if (r.required === false) continue;
    const q = r.quarantine;
    if (q?.active && (r.status === 'failed' || r.status === 'blocked')) { quarantined.push({ key: r.key, status: r.status, owner: q.owner, expires: q.expires }); continue; }
    if (q?.expired && r.status !== 'passed') why.push(`${r.key}: its quarantine expired on ${q.expires} (owner ${q.owner})`);
    if (r.status !== 'passed') why.push(`${r.key}: ${r.status}${r.reason ? ` — ${r.reason}` : ''}`);
    if (worst === null || RANK[r.status] > RANK[worst]) worst = r.status;
  }
  if (worst === null) { worst = 'not-run'; why.push('no required check was selected and run'); }
  return { status: worst, counts, not_selected: notSelected, quarantined, why, error_code: worst === 'passed' ? null : GATE_ERROR[worst] };
}

/** A status from a Studio error code: what the environment refused is blocked, what is not supported is unsupported. */
export function statusOfError(code) {
  if (code === 'E_UNSUPPORTED') return 'unsupported';
  if (code === 'E_CHECK_FAILED') return 'failed';
  if (code === 'E_CANCELLED') return 'not-run';
  return 'blocked';
}

// ---- performance -------------------------------------------------------------------------------------------------
/** The p-th percentile (0–100) of numbers, nearest-rank on a sorted copy. */
export function percentile(values, p) {
  const v = [...values].filter(Number.isFinite).sort((a, b) => a - b); if (!v.length) return null;
  return v[Math.min(v.length - 1, Math.max(0, Math.ceil((p / 100) * v.length) - 1))];
}
const r2 = (x) => (x === null || x === undefined ? null : Math.round(x * 100) / 100);
/** A frame recording (runner perf.stop) and process figures → the metrics a budget or a baseline is judged on. */
export function perfSummary(rec, { cpuMs = null, wallMs = null, rssPeakMb = null, rssStartMb = null, rssEndMb = null, startupMs = null, soak = null } = {}) {
  const frames = (rec.frame_us ?? []).slice(1).map((u) => u / 1000);   // the first frame's duration began before the recording
  const col = (name) => { const i = (rec.counters_columns ?? []).indexOf(name); return i < 0 ? [] : (rec.counters ?? []).map((row) => row[i]); };
  const nodes = col('nodes'); const tex = col('texture_bytes'); const vid = col('video_bytes'); const stat = col('static_bytes');
  const p50 = percentile(frames, 50); const p95 = percentile(frames, 95); const p99 = percentile(frames, 99);
  return {
    frames: frames.length, frames_beyond_bound: rec.frames_beyond_bound ?? 0, wall_ms: wallMs ?? (rec.wall_us ? rec.wall_us / 1000 : null),
    frame_ms_p50: r2(p50), frame_ms_p95: r2(p95), frame_ms_p99: r2(p99), frame_ms_max: r2(frames.length ? Math.max(...frames) : null),
    fps_p50: p50 ? r2(1000 / p50) : null, fps_p5: p95 ? r2(1000 / p95) : null, fps_mean: frames.length ? r2(frames.length / (frames.reduce((a, b) => a + b, 0) / 1000)) : null,
    process_ms_p95: r2((percentile(col('process_us'), 95) ?? 0) / 1000), physics_ms_p95: r2((percentile(col('physics_us'), 95) ?? 0) / 1000),
    nodes_max: nodes.length ? Math.max(...nodes) : null, nodes_last: nodes.at(-1) ?? null, objects_max: col('objects').length ? Math.max(...col('objects')) : null,
    draw_calls_p95: percentile(col('draw_calls'), 95), drawn_objects_p95: percentile(col('drawn_objects'), 95), primitives_p95: percentile(col('primitives'), 95),
    texture_mb: tex.length ? r2(Math.max(...tex) / 1048576) : null, video_mb: vid.length ? r2(Math.max(...vid) / 1048576) : null, static_mb: stat.length ? r2(Math.max(...stat) / 1048576) : null,
    cpu_cores: cpuMs !== null && wallMs ? r2(cpuMs / wallMs) : null, rss_mb_peak: rssPeakMb, rss_mb_start: rssStartMb, rss_mb_end: rssEndMb, startup_ms: startupMs,
    soak: soak ?? null, rendering_driver: rec.rendering_driver ?? null, display_server: rec.display_server ?? null,
  };
}
const BUDGET = {   // budget key → [metric, direction] (max: the metric may not exceed the budget; min: may not fall below)
  frame_ms_p50: ['frame_ms_p50', 'max'], frame_ms_p95: ['frame_ms_p95', 'max'], frame_ms_p99: ['frame_ms_p99', 'max'], fps_p50_min: ['fps_p50', 'min'], fps_p5_min: ['fps_p5', 'min'],
  cpu_cores_max: ['cpu_cores', 'max'], rss_mb_max: ['rss_mb_peak', 'max'], nodes_max: ['nodes_max', 'max'], draw_calls_p95_max: ['draw_calls_p95', 'max'], texture_mb_max: ['texture_mb', 'max'],
  startup_ms_max: ['startup_ms', 'max'], soak_rss_growth_mb_max: ['soak.rss_growth_mb', 'max'], soak_node_growth_max: ['soak.node_growth', 'max'],
};
const metricOf = (s, m) => m.split('.').reduce((o, k) => (o == null ? null : o[k]), s);
/** Each budget against the summary: ok, exceeded, or unmeasured (the metric does not exist in this runtime). */
export function perfVerdict(summary, budgets = {}) {
  const rows = Object.entries(budgets).map(([k, limit]) => {
    const [metric, dir] = BUDGET[k]; const v = metricOf(summary, metric);
    if (v === null || v === undefined) return { budget: k, metric, limit, value: null, ok: null, note: 'unmeasured in this runtime' };
    return { budget: k, metric, limit, value: v, ok: dir === 'max' ? v <= limit : v >= limit };
  });
  // nothing measured is not a pass (Step 21 review F5): the check says unsupported
  return { ok: rows.every((r) => r.ok !== false), measured: rows.filter((r) => r.ok !== null).length, rows };
}
const WORSE_WHEN_HIGHER = ['frame_ms_p50', 'frame_ms_p95', 'frame_ms_p99', 'cpu_cores', 'rss_mb_peak', 'nodes_max', 'draw_calls_p95', 'texture_mb', 'startup_ms'];
const WORSE_WHEN_LOWER = ['fps_p50', 'fps_p5'];
/** The summary against a baseline of the same host: each metric's change, and a regression when it worsens by more than its tolerance (default 25%). */
export function perfCompare(base, cur, tolerance = {}, { comparable = true, why = null } = {}) {
  if (!comparable) return { comparable: false, why, regressions: [], rows: [] };
  const rows = [];
  for (const m of [...WORSE_WHEN_HIGHER, ...WORSE_WHEN_LOWER]) {
    const b = base?.[m]; const c = cur?.[m]; if (!Number.isFinite(b) || !Number.isFinite(c) || b === 0) continue;
    const change = (c - b) / b; const tol = tolerance[m] ?? 0.25; const worse = WORSE_WHEN_HIGHER.includes(m) ? change > tol : -change > tol;
    rows.push({ metric: m, baseline: b, current: c, change: Math.round(change * 1000) / 1000, tolerance: tol, regression: worse });
  }
  return { comparable: true, why: null, regressions: rows.filter((r) => r.regression).map((r) => r.metric), rows };
}
/** What a performance figure is comparable across: the machine, the engine and how it draws. */
export function hostFingerprint({ engine = null, runtime = null, renderingDriver = null } = {}) {
  const cpus = os.cpus();
  return { host: os.hostname(), cpu: cpus[0]?.model ?? null, cores: cpus.length, mem_gb: Math.round(os.totalmem() / 1073741824), engine, runtime, rendering_driver: renderingDriver };
}
export const sameHost = (a, b) => !!a && !!b && ['host', 'cpu', 'cores', 'engine', 'runtime', 'rendering_driver'].every((k) => a[k] === b[k]);
/** Resident memory (MiB) of a process tree now: the sum of VmRSS. */
export function rssNowMb(pids) {
  let kb = 0; for (const p of pids) { try { kb += Number(fs.readFileSync(`/proc/${p}/status`, 'utf8').match(/^VmRSS:\s+(\d+) kB/m)?.[1] ?? 0); } catch {} }
  return Math.round(kb / 1024);
}

// ---- audio -------------------------------------------------------------------------------------------------------
/** A 16-bit PCM WAV → mono samples in [-1, 1], the rate, and the raw extremes (for clipping). */
export function readWav(buf) {
  if (buf.toString('ascii', 0, 4) !== 'RIFF' || buf.toString('ascii', 8, 12) !== 'WAVE') throw new Error('not a RIFF/WAVE file');
  let off = 12; let fmt = null; let data = null;
  while (off + 8 <= buf.length) {
    const id = buf.toString('ascii', off, off + 4); const size = buf.readUInt32LE(off + 4); const body = off + 8;
    if (id === 'fmt ') fmt = { format: buf.readUInt16LE(body), channels: buf.readUInt16LE(body + 2), rate: buf.readUInt32LE(body + 4), bits: buf.readUInt16LE(body + 14) };
    else if (id === 'data') data = { start: body, size: Math.min(size, buf.length - body) };
    off = body + size + (size % 2);
  }
  if (!fmt || !data) throw new Error('a WAV needs fmt and data chunks');
  if (fmt.format !== 1 || fmt.bits !== 16) throw new Error(`only 16-bit PCM is read (format ${fmt.format}, ${fmt.bits} bits)`);
  const frames = Math.floor(data.size / (2 * fmt.channels)); const mono = new Float32Array(frames); let clipped = 0; let peak = 0;
  for (let i = 0; i < frames; i++) {
    let sum = 0;
    for (let ch = 0; ch < fmt.channels; ch++) { const v = buf.readInt16LE(data.start + 2 * (i * fmt.channels + ch)); if (v >= 32767 || v <= -32768) clipped += 1; peak = Math.max(peak, Math.abs(v)); sum += v; }
    mono[i] = sum / fmt.channels / 32768;
  }
  return { rate: fmt.rate, channels: fmt.channels, frames, samples: mono, clipped_samples: clipped, peak: peak / 32768 };
}
/** The amplitude of one tone in a window (Goertzel), as a fraction of full scale. */
export function toneLevel(x, rate, hz, start, len) {
  const s = Math.max(0, start); const n = Math.min(len, x.length - s); if (n <= 8) return 0;
  const k = (2 * Math.PI * hz) / rate; const c = 2 * Math.cos(k); let s1 = 0; let s2 = 0;
  for (let i = 0; i < n; i++) { const s0 = x[s + i] + c * s1 - s2; s2 = s1; s1 = s0; }
  return (2 * Math.sqrt(Math.max(0, s1 * s1 + s2 * s2 - c * s1 * s2))) / n;
}
const rmsLevel = (x, start, len) => { const s = Math.max(0, start); const n = Math.min(len, x.length - s); if (n <= 0) return 0; let a = 0; for (let i = 0; i < n; i++) a += x[s + i] * x[s + i]; return Math.sqrt(a / n) * Math.SQRT2; };
/**
 * The audio of a run against its events. In game time: every trigger has its sound at the same tick, every sound a
 * trigger. In the recording (wall time, at 1x): each sound's onset is found near the time its tick implies; the
 * median offset is the output latency, and each onset's distance from it is the timing error; a sound with no onset
 * or too low a level is unavailable; polyphony is the most sounds the game had playing at once; clipping counts
 * full-scale samples. Subjective quality is not measured here: that needs a listener.
 */
export function audioAnalyze({ wav, events, eventKind = 'sfx', sounds, startTick, tickHz = 60, speed = 1, wallOf = null, maxPolyphony = null, onsetToleranceMs = 60, maxLatencyMs = null, minLevel = 0.05, maxClipped = 0, searchMs = [-150, 600] }) {
  const ev = events.map((e) => ({ tick: Number(e.tick), kind: e.kind, data: e.data ?? {} }));
  const sfx = ev.filter((e) => e.kind === eventKind && sounds[e.data.sound]);
  const pairing = [];
  for (const [name, cfg] of Object.entries(sounds)) {
    const trig = ev.filter((e) => e.kind === cfg.trigger).map((e) => e.tick); const played = sfx.filter((e) => e.data.sound === name).map((e) => e.tick);
    const missing = trig.filter((t) => !played.includes(t)); const unprompted = played.filter((t) => !trig.includes(t));
    pairing.push({ sound: name, trigger: cfg.trigger, triggers: trig.length, played: played.length, missing_at: missing, unprompted_at: unprompted, ok: !missing.length && !unprompted.length });
  }
  const x = wav.samples; const rate = wav.rate; const hop = Math.round(rate * 0.005); const win = Math.round(rate * 0.01);
  const levelAt = (cfg, i) => (cfg.hz ? toneLevel(x, rate, cfg.hz, i, win) : rmsLevel(x, i, win));
  const onsets = [];
  for (const e of sfx) {
    // when the tick ran, in the recording's time: measured (wallOf, from the frames' clock: holds and a late clock included), else implied by the rate
    const cfg = sounds[e.data.sound]; const expectedMs = wallOf ? wallOf(e.tick) : ((e.tick - startTick) / tickHz / Number(speed)) * 1000;
    if (expectedMs === null || expectedMs === undefined) { onsets.push({ tick: e.tick, sound: e.data.sound, expected_ms: null, onset_ms: null, level: 0, outside: true }); continue; }
    const from = Math.round(((expectedMs + searchMs[0]) / 1000) * rate); const to = Math.round(((expectedMs + searchMs[1]) / 1000) * rate);
    let at = null; let lvl = 0;
    for (let i = Math.max(0, from); i < Math.min(x.length - win, to); i += hop) { const l = levelAt(cfg, i); if (l >= minLevel) { at = i; lvl = l; break; } }
    let peak = lvl; if (at !== null) { const end = at + Math.round((cfg.seconds ?? 0.05) * rate); for (let i = at; i < Math.min(x.length - win, end); i += hop) peak = Math.max(peak, levelAt(cfg, i)); }
    onsets.push({ tick: e.tick, sound: e.data.sound, expected_ms: r2(expectedMs), onset_ms: at === null ? null : r2((at / rate) * 1000), level: r2(peak * 1000) / 1000 });
  }
  // a sound that starts while the same tone still plays cannot show its own onset: it is merged, not timed
  const sorted = onsets.filter((o) => o.expected_ms !== null).sort((a, b) => a.expected_ms - b.expected_ms);
  for (let i = 1; i < sorted.length; i++) {
    const prev = sorted[i - 1]; const len = ((sounds[prev.sound]?.seconds ?? 0.05) * 1000) / Number(speed);
    if (sorted[i].sound === prev.sound && sorted[i].expected_ms - prev.expected_ms < len + onsetToleranceMs) sorted[i].merged = true;
  }
  const timed = onsets.filter((o) => o.onset_ms !== null && !o.merged); const offsets = timed.map((o) => o.onset_ms - o.expected_ms);
  const latency = percentile(offsets, 50);
  for (const o of timed) o.error_ms = r2(o.onset_ms - o.expected_ms - latency);
  const late = timed.filter((o) => Math.abs(o.error_ms) > onsetToleranceMs);
  // the spread alone cannot see a delay every sound shares (the median takes it): each onset is also bounded from its tick's own time
  const outside = maxLatencyMs === null ? [] : timed.filter((o) => Math.abs(o.onset_ms - o.expected_ms) > maxLatencyMs);
  const unavailable = onsets.filter((o) => !o.merged && !o.outside && o.onset_ms === null);
  // polyphony: how many sounds the game had playing at once (game time), against the voices it allows
  let poly = 0; const spans = sfx.map((e) => [e.tick, e.tick + Math.max(1, Math.round((sounds[e.data.sound].seconds ?? 0.05) * tickHz))]);
  for (const [a] of spans) poly = Math.max(poly, spans.filter(([s, t]) => s <= a && a < t).length);
  const checks = [
    { id: 'pairing', ok: pairing.every((p) => p.ok), detail: pairing.filter((p) => !p.ok).map((p) => `${p.sound}: ${p.missing_at.length} trigger(s) without the sound, ${p.unprompted_at.length} sound(s) without the trigger`).join('; ') || 'every trigger sounds at its tick' },
    { id: 'available', ok: sfx.length > 0 && !unavailable.length && !onsets.some((o) => o.outside), detail: sfx.length ? `${onsets.length - unavailable.length - onsets.filter((o) => o.outside).length}/${onsets.length} sounds found in the recording at level ≥ ${minLevel}${onsets.some((o) => o.outside) ? ` (${onsets.filter((o) => o.outside).length} outside the timed frames)` : ''}` : 'no sound event in the run' },
    { id: 'onset_timing', ok: !late.length && timed.length > 0, detail: `${timed.length} timed onsets, latency ${r2(latency)} ms, worst error ${r2(timed.length ? Math.max(...timed.map((o) => Math.abs(o.error_ms))) : null)} ms (tolerance ${onsetToleranceMs} ms)` },
    { id: 'onset_window', ok: maxLatencyMs === null || (timed.length > 0 && !outside.length), detail: maxLatencyMs === null ? 'not bounded (no max_latency_ms)' : `${timed.length - outside.length}/${timed.length} onsets within ${maxLatencyMs} ms of their tick's time${outside.length ? ` (worst ${r2(Math.max(...outside.map((o) => Math.abs(o.onset_ms - o.expected_ms))))} ms)` : ''}` },
    { id: 'polyphony', ok: maxPolyphony === null || poly <= maxPolyphony, detail: `at most ${poly} sounds at once${maxPolyphony === null ? '' : ` (allowed ${maxPolyphony})`}` },
    { id: 'clipping', ok: wav.clipped_samples <= maxClipped, detail: `${wav.clipped_samples} full-scale samples, peak ${r2(wav.peak > 0 ? 20 * Math.log10(wav.peak) : -Infinity)} dBFS` },
  ];
  return { ok: checks.every((c) => c.ok), checks, pairing, onsets, latency_ms: r2(latency), polyphony: poly, clipped_samples: wav.clipped_samples, peak: r2(wav.peak * 1000) / 1000, seconds: r2(wav.frames / rate),
    subjective: { status: 'not-run', why: 'whether it sounds right needs a person listening; Studio measures timing, presence, voices and clipping, and claims nothing else' } };
}

// ---- content invariants (balance) ------------------------------------------------------------------------------
const getPath = (doc, p) => (p === '' ? doc : p.split('.').reduce((o, k) => (o == null ? undefined : Array.isArray(o) && /^\d+$/.test(k) ? o[Number(k)] : o[k]), doc));
/** One operand of an invariant, read from a content document (or one element of it). */
export function operand(doc, op) {
  let v;
  if ('value' in op) v = op.value;
  else if ('get' in op) v = getPath(doc, op.get);
  else if ('count' in op) { const a = getPath(doc, op.count); v = Array.isArray(a) ? a.length : undefined; }
  else if ('sum' in op) { const a = getPath(doc, op.sum); v = Array.isArray(a) ? a.reduce((t, e) => t + Number(getPath(e, op.of) ?? NaN), 0) : undefined; }
  else if ('add' in op) { const parts = op.add.map((x) => operand(doc, x)); const bad = parts.find((x) => x.error); if (bad) return bad; v = parts.reduce((t, x) => t + x.value, 0); }
  if (typeof v !== 'number' || !Number.isFinite(v)) return { value: null, error: `${JSON.stringify(op)} is not a number here` };
  return { value: v * (op.times ?? 1) };
}
const cmp = { '==': (a, b) => a === b, '!=': (a, b) => a !== b, '>=': (a, b) => a >= b, '<=': (a, b) => a <= b, '>': (a, b) => a > b, '<': (a, b) => a < b };
/** Every invariant over the content: for `each`, once per element; a missing value fails (it is not skipped). */
export function contentInvariants(doc, invariants = []) {
  return invariants.map((inv) => {
    const scopes = inv.each ? (Array.isArray(getPath(doc, inv.each)) ? getPath(doc, inv.each).map((e, i) => ({ at: `${inv.each}.${i}`, doc: e })) : null) : [{ at: '', doc }];
    if (!scopes) return { id: inv.id, title: inv.title ?? null, ok: false, failures: [{ at: inv.each, detail: `${inv.each} is not an array` }] };
    if (!scopes.length && !inv.allow_empty) return { id: inv.id, title: inv.title ?? null, ok: false, checked: 0, failures: [{ at: inv.each, detail: `${inv.each} is empty: a rule over each of nothing proves nothing (allow_empty to accept it)` }] };
    const failures = [];
    for (const s of scopes) {
      const l = operand(s.doc, inv.left); const r = operand(s.doc, inv.right);
      if (l.error || r.error) { failures.push({ at: s.at, detail: l.error ?? r.error }); continue; }
      if (!cmp[inv.op](l.value, r.value)) failures.push({ at: s.at, left: l.value, op: inv.op, right: r.value, detail: `${l.value} ${inv.op} ${r.value} is false` });
    }
    return { id: inv.id, title: inv.title ?? null, ok: !failures.length, checked: scopes.length, failures };
  });
}

// ---- defects -----------------------------------------------------------------------------------------------------
const sameWho = (a, b) => !!a && !!b && (a.id === b.id || (!!a.context && a.context === b.context));
/**
 * Whether a defect update is allowed. diagnosed and fixed need a root cause; fixed needs the fix commit; verified
 * needs a permanent regression check that failed on the defect's build and passed on another commit, both in
 * recorded gate runs, and someone other than the one who fixed it; rejected needs a reason.
 */
export function defectUpdateProblems(defect, up, { runOf = () => null, checkExists = () => false, requirementsOf = null } = {}) {
  const out = []; const from = defect.status; const to = up.status;
  const allowed = { open: ['diagnosed', 'fixed', 'rejected'], diagnosed: ['fixed', 'rejected'], fixed: ['verified', 'reopened'], verified: ['reopened'], reopened: ['diagnosed', 'fixed', 'rejected'], rejected: ['reopened'] };
  if (!allowed[from]?.includes(to)) out.push({ code: 'transition', detail: `a defect goes from ${from} to ${(allowed[from] ?? []).join(' or ') || 'nothing'}, not ${to}` });
  const root = up.root_cause ?? defect.root_cause;
  if (['diagnosed', 'fixed'].includes(to) && (typeof root !== 'string' || root.trim().length < 15)) out.push({ code: 'no_root_cause', detail: 'a diagnosis or a fix states the root cause (15 characters or more)' });
  if (to === 'fixed' && !/^[0-9a-f]{7,40}$/.test(up.fix_commit ?? '')) out.push({ code: 'no_fix_commit', detail: 'a fix names its commit' });
  if (to === 'rejected' && (typeof up.reason !== 'string' || up.reason.trim().length < 10)) out.push({ code: 'no_reason', detail: 'a rejection says why' });
  if (to === 'verified') {
    const rg = up.regression;
    if (!rg?.check || !checkExists(rg.check)) out.push({ code: 'no_regression', detail: 'verification names a permanent regression check that exists in a suite manifest' });
    else if (defect.found?.check && rg.check !== defect.found.check && !(defect.found.requirements ?? []).some((q) => (requirementsOf?.(rg.check) ?? []).includes(q))) out.push({ code: 'regression_unrelated', detail: `${rg.check} is neither the check that found the defect (${defect.found.check}) nor one covering its requirements` });
    else {
      const bad = runOf(rg.failing_run); const good = runOf(rg.passing_run);
      const st = (run) => run?.results?.find((r) => r.key === rg.check)?.status;
      let badOk = true;
      if (!bad || st(bad) !== 'failed') { badOk = false; out.push({ code: 'regression_not_failing', detail: `the regression check ${rg.check} must have failed in run ${rg.failing_run ?? '(none)'}` }); }
      else if (defect.found?.build?.commit && bad.build?.commit !== defect.found.build.commit) { badOk = false; out.push({ code: 'regression_wrong_build', detail: `run ${rg.failing_run} is of ${bad.build?.commit}, not the defect's build ${defect.found.build.commit}` }); }
      if (!good || st(good) !== 'passed') out.push({ code: 'regression_not_passing', detail: `the regression check ${rg.check} must have passed in run ${rg.passing_run ?? '(none)'}` });
      else if ((good.build?.dirty ?? []).length || good.build?.moved) out.push({ code: 'regression_dirty', detail: `run ${rg.passing_run} ran on uncommitted code (${[...(good.build.dirty ?? []), ...(good.build.moved?.what ?? [])].slice(0, 3).join(', ')}): a fix is proven on a commit` });
      else if (bad && Date.parse(good.started) < Date.parse(bad.started)) out.push({ code: 'regression_older', detail: `the passing run ${rg.passing_run} is older than the failing one: it proves nothing about the fix` });
      else if (badOk && good.build?.commit === bad.build?.commit) out.push({ code: 'regression_same_build', detail: 'the passing run is of the same commit as the failing one: nothing was fixed between them' });
    }
    const fixer = (defect.history ?? []).filter((h) => h.status === 'fixed').at(-1)?.by;
    if (sameWho(up.by, fixer)) out.push({ code: 'self_verification', detail: 'the fix is verified by someone other than who fixed it' });
  }
  return out;
}

/** Two gate runs, check by check: what regressed, what was fixed, what still fails. */
export function compareReports(a, b) {
  const ka = new Map((a.results ?? []).map((r) => [r.key, r])); const kb = new Map((b.results ?? []).map((r) => [r.key, r]));
  const rows = [...new Set([...ka.keys(), ...kb.keys()])].sort().map((key) => {
    const x = ka.get(key)?.status ?? 'absent'; const y = kb.get(key)?.status ?? 'absent';
    const change = x === y ? 'same' : x === 'passed' && y !== 'passed' ? 'regressed' : x !== 'passed' && y === 'passed' ? 'fixed' : 'changed';
    return { key, from: x, to: y, change };
  });
  return { from: { run: a.run, commit: a.build?.commit ?? null, gate: a.gate?.status }, to: { run: b.run, commit: b.build?.commit ?? null, gate: b.gate?.status }, rows,
    regressed: rows.filter((r) => r.change === 'regressed').map((r) => r.key), fixed: rows.filter((r) => r.change === 'fixed').map((r) => r.key) };
}

/** What a test script wrote about its failure: its lines that say so, else its last ones (AUDIT L4: "exit 1, 0 script error(s):" and nothing more). */
export function whatItSaid(text) {
  if (text === null) return 'its log could not be read'; const l = text.split('\n').map((x) => x.replace(/\x1b\[[0-9;]*m/g, '').trim()).filter(Boolean);
  const bad = l.filter((x) => /\bnot ok\b|\bFAIL(?:ED|URE)?\b|✗|✖|\bassert/i.test(x) && !/\b0 (?:failed|failures)\b/i.test(x)); return (bad.length ? bad.slice(0, 3) : l.slice(-2)).join(' | ').slice(0, 400);
}

const TOO_SLOW = /the speed did not take effect$/;
/**
 * What a matrix's cells say for a gate. A cell whose states are the baseline's and whose clock only did not reach the speed asked for has not
 * diverged; and where the host carried more than it has cores for, that is no measurement of the game (§6 has it so for frames): blocked, not failed.
 */
export function judgeCells({ cells = [], why = [], partial = false, baseOk = true, pass = false, cores }) {
  // a subset of cells decides its cells (and the baseline and the route's checks), not release claims that need the cells it skipped
  const bad = cells.filter((x) => x.equal === false || x.pass === false); const slow = bad.filter((x) => x.equal === true && (x.violations ?? []).length > 0 && x.violations.every((v) => TOO_SLOW.test(v.detail)));
  const loaded = slow.filter((x) => Math.max(x.load?.start?.[0] ?? 0, x.load?.end?.[0] ?? 0) > cores); const rest = why.filter((x) => !(partial && /^claim "/.test(x)) && !bad.some((c) => x.startsWith(`cell ${c.id}: `)));
  if (partial ? baseOk && !bad.length && !rest.length : pass) return { status: 'passed', reason: null };
  const of = (x) => (x.equal === false ? `${x.id} diverged${x.first_divergence?.tick !== undefined ? ` at tick ${x.first_divergence.tick}` : ''}` : slow.includes(x) ? `${x.id}: equal at every tick, but ${x.violations[0].detail}${loaded.includes(x) ? ` (load ${Math.max(x.load.start[0], x.load.end[0])} on ${cores} cores: no measurement)` : ''}` : `${x.id}: ${x.error?.code ?? (x.violations ?? []).map((v) => v.detail).join(', ') ?? 'failed'}`);
  const onlyLoad = bad.length > 0 && bad.length === loaded.length && baseOk && !rest.filter((x) => !/^claim "/.test(x)).length;
  return { status: onlyLoad ? 'blocked' : 'failed', reason: [...bad.map(of), ...rest].slice(0, 6).join('; ') };
}

/**
 * The paths of a pack that a gate forbids. A pattern is a part of a path wherever it stands; one written `res://…` stands at the game's root (a game's own
 * assets/…/tools/ is not its tools/). Pack paths have no res:// of their own (Godot 4.7; Step 26 review F5).
 */
export const forbiddenIn = (paths, patterns = []) => paths.filter((p) => patterns.some((s) => (String(s).startsWith('res://') ? p.startsWith(s.slice(6)) : p.includes(s))));
