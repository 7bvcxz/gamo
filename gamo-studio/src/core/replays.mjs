// Replays (Step 13, architecture/REPLAY.md): a checkpoint (a fresh start or a QA checkpoint) plus the inputs
// applied at their ticks, the per-tick canonical hashes with per-field sub-hashes, and the game's events.
// Pure logic: the document, its store (atomic, checksummed, like checkpoints) and the comparison that names
// the first divergence (tick, fields, inputs, events, build).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { canonicalJSON } from './canonical.mjs';
import { StudioError } from './errors.mjs';
import { writeSnapshot } from './snapshots.mjs';

export const REPLAY_FORMAT = 'gamo-studio-replay';
export const REPLAY_VERSION = 1;
const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');
// the header is checked against contracts/replay-header.schema.json by a validator the caller passes
// (core does not import the registry's Ajv): (header) => null | 'what is wrong'

export function replayPath(home, project, name) {
  if (!/^[a-z0-9][a-z0-9-]{0,63}$/.test(project)) throw new StudioError('E_SCHEMA', `bad project id ${project}`);
  if (!/^[a-z0-9][a-z0-9._-]{0,63}$/.test(name)) throw new StudioError('E_SCHEMA', `bad replay name ${name}`);
  return path.join(home, 'replays', project, `${name}.replay.json`);
}

/** A replay document: type normal or fixture (privileged edits), header per contracts/replay-header.schema.json. */
export function makeReplay(header, type, body, validHeader = () => null) {
  const bad = validHeader(header); if (bad) throw new StudioError('E_SCHEMA', `replay header: ${bad}`);
  const doc = { format: REPLAY_FORMAT, format_version: REPLAY_VERSION, type, header, body };
  return { ...doc, checksum: { algorithm: 'sha256', value: sha(canonicalJSON(doc)) } };
}
export const writeReplay = (file, doc, opts) => writeSnapshot(file, doc, opts);

export function readReplay(file, validHeader = () => null) {
  let d;
  try { d = JSON.parse(fs.readFileSync(file, 'utf8')); } catch (e) { throw new StudioError(e.code === 'ENOENT' ? 'E_PATH' : 'E_SCHEMA', `${path.basename(file)}: ${e.code === 'ENOENT' ? 'no such replay' : `not a replay (${e.message})`}`, { name: path.basename(file) }); }
  if (!d || d.format !== REPLAY_FORMAT || !d.header || !d.body || !d.checksum) throw new StudioError('E_SCHEMA', `${path.basename(file)} is not a ${REPLAY_FORMAT} document`);
  if (d.format_version > REPLAY_VERSION) throw new StudioError('E_VERSION', `replay format ${d.format_version}; this Studio reads up to ${REPLAY_VERSION}`);
  const { checksum, ...rest } = d;
  if (sha(canonicalJSON(rest)) !== checksum.value) throw new StudioError('E_CHECK_FAILED', `${path.basename(file)} is corrupt (checksum mismatch)`);
  const bad = validHeader(rest.header); if (bad) throw new StudioError('E_SCHEMA', `replay header: ${bad}`);
  return rest;
}

/** The build fields two runs must share to be compared exactly (ARCHITECTURE §6.4). */
export function configDifferences(a, b) {
  const out = [];
  for (const k of ['game', 'source_tree_sha256', 'adapter', 'sdk', 'platform']) if (JSON.stringify(a[k]) !== JSON.stringify(b[k])) out.push({ field: k, a: a[k] ?? null, b: b[k] ?? null });
  for (const k of ['quantum', 'engine']) if (canonicalJSON(a[k] ?? null) !== canonicalJSON(b[k] ?? null)) out.push({ field: k, a: a[k] ?? null, b: b[k] ?? null });
  return out;
}

const inputKey = (e) => canonicalJSON({ tick: Number(e.tick), kind: e.kind, action: e.action, pressed: e.pressed, keycode: e.keycode, x: e.x, y: e.y, index: e.index, value: e.value, frames: e.frames, rule: e.rule, on: e.on });
const eventKey = (e) => canonicalJSON({ tick: Number(e.tick), kind: e.kind, data: e.data ?? null });

/**
 * Compare a played run with the recorded one. `tolerance` (the adapter's replay profile): {fields: {path: eps}}
 * — a tick whose hash differs only in declared fields, by at most eps, is within tolerance, not a divergence.
 */
export function compareRuns(recorded, played, { tolerance = null } = {}) {
  const config = configDifferences(recorded.header ?? {}, played.header ?? {});
  const byTick = new Map(played.ticks.map((t) => [Number(t.tick), t]));
  let compared = 0; let within = 0; let first = null;
  for (const r of recorded.ticks) {
    const p = byTick.get(Number(r.tick));
    if (!p) { if (Number(r.tick) <= Number(played.end_tick ?? Infinity)) { first ??= { tick: Number(r.tick), fields: [], missing: true }; } continue; }
    compared++;
    if (p.hash === r.hash) continue;
    const fields = Object.keys({ ...r.fields, ...p.fields }).filter((k) => r.fields?.[k] !== p.fields?.[k]).sort();
    const tol = tolerance?.fields ?? null;
    if (tol && fields.every((f) => Object.keys(tol).some((path) => path === f || path.startsWith(`${f}.`))) && Object.entries(tol).every(([path, eps]) => {
      const a = r.values?.[path]; const b = p.values?.[path]; return a === undefined || b === undefined ? a === b : Math.abs(Number(a) - Number(b)) <= eps;
    })) { within++; continue; }
    first = { tick: Number(r.tick), fields }; break;
  }
  const ri = (recorded.inputs ?? []).map(inputKey); const pi = (played.inputs ?? []).map(inputKey);
  let inputAt = -1; for (let i = 0; i < Math.max(ri.length, pi.length); i++) if (ri[i] !== pi[i]) { inputAt = i; break; }
  const re = (recorded.events ?? []).map(eventKey); const pe = (played.events ?? []).map(eventKey);
  let eventAt = -1; for (let i = 0; i < Math.max(re.length, pe.length); i++) if (re[i] !== pe[i]) { eventAt = i; break; }
  if (first) {
    const at = (list) => (list ?? []).filter((e) => Number(e.tick) === first.tick);
    first.recorded_inputs = at(recorded.inputs); first.played_inputs = at(played.inputs);
    first.recorded_events = at(recorded.events); first.played_events = at(played.events);
  }
  return {
    equal: !first && config.length === 0, compared, within_tolerance: within, first_divergence: first,
    first_input_difference: inputAt < 0 ? null : { index: inputAt, recorded: recorded.inputs?.[inputAt] ?? null, played: played.inputs?.[inputAt] ?? null },
    first_event_difference: eventAt < 0 ? null : { index: eventAt, recorded: recorded.events?.[eventAt] ?? null, played: played.events?.[eventAt] ?? null },
    config,
  };
}

export function listReplays(home, project, validHeader = () => null) {
  const dir = path.join(home, 'replays', project);
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir).filter((f) => f.endsWith('.replay.json')).sort().map((f) => {
    const name = f.slice(0, -'.replay.json'.length);
    try { const d = readReplay(path.join(dir, f), validHeader); return { name, status: 'ok', type: d.type, start_tick: d.body.start_tick, end_tick: d.body.end_tick, inputs: d.body.inputs.length, ticks: d.body.ticks.length }; } catch (e) { return { name, status: 'unusable', error: { code: e.code, message: e.message } }; }
  });
}
