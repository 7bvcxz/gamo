// Replays (Step 13, architecture/REPLAY.md): a checkpoint (a fresh start or a QA checkpoint) plus the inputs
// applied at their ticks, the per-tick canonical hashes with per-field sub-hashes, and the game's events.
// Pure logic: the document, its store (atomic, checksummed, like checkpoints) and the comparison that names
// the first divergence (tick, fields, inputs, events, build).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { canonicalJSON } from './canonical.mjs';
import { StudioError } from './errors.mjs';
import { deviceKind } from './device.mjs';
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
  // the type is checked against the content (Step 13 review H2, L2): a privileged edit cannot travel as normal
  if (!['normal', 'fixture'].includes(rest.type)) throw new StudioError('E_SCHEMA', `${path.basename(file)}: type ${rest.type} (normal or fixture)`);
  if (!Array.isArray(rest.body.inputs) || !Array.isArray(rest.body.ticks)) throw new StudioError('E_SCHEMA', `${path.basename(file)}: the body has no inputs or ticks`);
  if (rest.type === 'normal' && rest.body.inputs.some((e) => e?.kind === 'fixture')) throw new StudioError('E_SCHEMA', `${path.basename(file)} is typed normal but carries privileged edits (fixture entries)`);
  if (rest.type === 'normal' && rest.body.inputs.some((e) => e?.kind === 'game' && e.side_effect === 'fixture')) throw new StudioError('E_SCHEMA', `${path.basename(file)} is typed normal but carries a game fixture command`);
  return rest;
}

/**
 * Recorded inputs in requests the runner takes, in their order: one wire line holds at most 1 MiB (runner MAX_LINE), and a
 * longer one is refused without an id, so the request waited until it timed out (Step 28 gameplay QA D5: the earned route's
 * 18,450 inputs in one line). Each chunk's JSON stays under `maxBytes`; an entry larger than that goes alone.
 */
export function inputChunks(entries, maxBytes = 512 * 1024) {
  const out = []; let cur = []; let used = 0;
  for (const e of entries) {
    const b = Buffer.byteLength(JSON.stringify(e)) + 1;
    if (cur.length && used + b > maxBytes) { out.push(cur); cur = []; used = 0; }
    cur.push(e); used += b;
  }
  if (cur.length) out.push(cur);
  return out;
}

/** The build fields two runs must share to be compared exactly (ARCHITECTURE §6.4). */
export function configDifferences(a, b) {
  const out = [];
  // the tooling's content, not only its version strings (Step 13 review M3)
  for (const k of ['game', 'source_tree_sha256', 'adapter', 'adapter_manifest_sha256', 'adapter_script_sha256', 'sdk', 'sdk_sha256', 'platform']) if (JSON.stringify(a[k]) !== JSON.stringify(b[k])) out.push({ field: k, a: a[k] ?? null, b: b[k] ?? null });
  const [da, db] = [a, b].map((h) => deviceKind(h.display?.device)); if (da !== db) out.push({ field: 'device', a: da, b: db });   // a phone's run and a desktop's (Step 34)
  for (const k of ['quantum', 'engine']) if (canonicalJSON(a[k] ?? null) !== canonicalJSON(b[k] ?? null)) out.push({ field: k, a: a[k] ?? null, b: b[k] ?? null });
  return out;
}

// a game command is its name and arguments (Step 28 gameplay QA D4)
const inputKey = (e) => canonicalJSON({ tick: Number(e.tick), kind: e.kind, action: e.action, pressed: e.pressed, keycode: e.keycode, x: e.x, y: e.y, index: e.index, moved: e.moved, value: e.value, frames: e.frames, rule: e.rule, on: e.on, at: e.at, name: e.name, args: e.args });
/** The Studio tick an event of a recording ran at: `at`, beside the game's own clock, which a load or a reset moves (SDK 0.2.3).
 *  A recording made before has the game's clock alone. */
export const eventTick = (e) => Number(e.at ?? e.tick);
/** The game's stamp moved onto Studio's clock by one offset: what a recording without `at` is cut by (SDK before 0.2.3). Wrong before a jump of the game's clock. */
export const studioStamp = (e, offset) => Number(e.tick) - offset;
/** The Studio tick that the game's stamp names, as `events.since` shows it where the two clocks are one: the tick before `at` for what happened between two ticks. */
export const namedTick = (e) => eventTick(e) - (e.early ? 1 : 0);
const eventKey = (e) => canonicalJSON({ tick: Number(e.tick), kind: e.kind, data: e.data ?? null });

/**
 * Compare a played run with the recorded one. `tolerance` (the adapter's replay profile, stored in the
 * recording's header): {fields: {path: eps}} — a tick whose hash differs only inside declared paths, by at
 * most eps, is within tolerance. Sound (Step 13 review M1): each differing field must also be equal once
 * its declared paths are taken out (`rest` sub-hashes), and every declared value must be present in both.
 * `equal` needs the state (every compared tick), the logs (inputs and events), the build and the end tick.
 */
export function compareRuns(recorded, played, { tolerance = null } = {}) {
  const config = configDifferences(recorded.header ?? {}, played.header ?? {});
  const byTick = new Map(played.ticks.map((t) => [Number(t.tick), t]));
  let compared = 0; let within = 0; let first = null;
  const tol = tolerance?.fields ?? null;
  for (const r of recorded.ticks) {
    const p = byTick.get(Number(r.tick));
    if (!p) { if (Number(r.tick) <= Number(played.end_tick ?? Infinity)) { first ??= { tick: Number(r.tick), fields: [], missing: true }; } continue; }
    compared++;
    if (p.hash === r.hash) continue;
    const fields = Object.keys({ ...r.fields, ...p.fields }).filter((k) => r.fields?.[k] !== p.fields?.[k]).sort();
    if (tol) {
      const declared = Object.keys(tol);
      const covered = (f) => declared.some((d) => d === f || d.startsWith(`${f}.`));
      const restEqual = (f) => declared.includes(f) || (r.rest?.[f] !== undefined && r.rest?.[f] === p.rest?.[f]);
      const valuesOk = declared.every((d) => { const a = r.values?.[d]; const b = p.values?.[d]; return a !== undefined && a !== null && b !== undefined && b !== null && Math.abs(Number(a) - Number(b)) <= tol[d]; });
      if (fields.every((f) => covered(f) && restEqual(f)) && valuesOk) { within++; continue; }
    }
    first = { tick: Number(r.tick), fields }; break;
  }
  const ri = (recorded.inputs ?? []).map(inputKey); const pi = (played.inputs ?? []).map(inputKey);
  let inputAt = -1; for (let i = 0; i < Math.max(ri.length, pi.length); i++) if (ri[i] !== pi[i]) { inputAt = i; break; }
  const re = (recorded.events ?? []).map(eventKey); const pe = (played.events ?? []).map(eventKey);
  let eventAt = -1; for (let i = 0; i < Math.max(re.length, pe.length); i++) if (re[i] !== pe[i]) { eventAt = i; break; }
  if (first) {
    // listed by the tick an input was applied at (a held input lands later than it was addressed: review L7)
    const inputs = (list) => (list ?? []).filter((e) => Number(e.applied_tick ?? e.tick) === first.tick);
    first.recorded_inputs = inputs(recorded.inputs); first.played_inputs = inputs(played.inputs);
    // the diverging tick is Studio's, and so is an event's here (regression QA round 5: after a load none was named)
    const events = (list) => (list ?? []).filter((e) => eventTick(e) === first.tick);
    first.recorded_events = events(recorded.events); first.played_events = events(played.events);
  }
  const endR = recorded.end_tick ?? recorded.ticks.at(-1)?.tick ?? null; const endP = played.end_tick ?? played.ticks.at(-1)?.tick ?? null;
  const sameEnd = endR === null || endP === null || Number(endR) === Number(endP);
  const stateEqual = !first; const logEqual = inputAt < 0 && eventAt < 0;
  return {
    equal: stateEqual && logEqual && config.length === 0 && sameEnd, state_equal: stateEqual, log_equal: logEqual, same_end: sameEnd,
    compared, within_tolerance: within, first_divergence: first,
    first_input_difference: inputAt < 0 ? null : { index: inputAt, recorded: recorded.inputs?.[inputAt] ?? null, played: played.inputs?.[inputAt] ?? null },
    first_event_difference: eventAt < 0 ? null : { index: eventAt, recorded: recorded.events?.[eventAt] ?? null, played: played.events?.[eventAt] ?? null },
    config,
  };
}

/** Two recordings whose ticks never meet: a comparison would call them equal with nothing compared (the review of round 5's answers). One without any tick says nothing of that. */
export const noTickInCommon = (a, b) => { if (!a.ticks.length || !b.ticks.length) return false; const t = new Set(a.ticks.map((x) => Number(x.tick))); return !b.ticks.some((x) => t.has(Number(x.tick))); };

export function listReplays(home, project, validHeader = () => null) {
  const dir = path.join(home, 'replays', project);
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir).filter((f) => f.endsWith('.replay.json')).sort().map((f) => {
    const name = f.slice(0, -'.replay.json'.length);
    try { const d = readReplay(path.join(dir, f), validHeader); return { name, status: 'ok', type: d.type, start_tick: d.body.start_tick, end_tick: d.body.end_tick, inputs: d.body.inputs.length, ticks: d.body.ticks.length }; } catch (e) { return { name, status: 'unusable', error: { code: e.code, message: e.message } }; }
  });
}
