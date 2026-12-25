// snapshot.* (Step 12, architecture/SNAPSHOTS.md): QA checkpoints of a running session — taken at a tick
// boundary, written atomically with a checksum and one backup, listed and diffed, applied in place with a
// transactional rollback, or restored into a new isolated session. A checkpoint is not a gameplay save and
// not a preference: those are the player's files and Studio never writes them.
import fs from 'node:fs';
import path from 'node:path';
import { withMeta, createAjv } from '../../registry/registry.mjs';
import { StudioError } from '../../core/errors.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';
import { snapshotPath, headerOf, makeDocument, writeSnapshot, loadSnapshot, compatibility, listSnapshots, snapshotBody, take, applyCheckpoint, applyTransactional, pictureWarnings, windowOf } from '../../core/snapshots.mjs';
import { deviceInput } from '../../core/device.mjs';
import { leaves } from '../../core/projection.mjs';
import { studioHome } from '../../workspace/home.mjs';
import { STUDIO_ROOT } from '../../core/paths.mjs';
const homeOf = (ctx) => ctx.home ?? studioHome();

/**
 * A checkpoint made with fixture help (its header names the taint) is test state: it may be put into a session only by a
 * caller with the fixture permission, and the session then carries its taint, so what it makes is never earned (Step 18
 * review F1: an ordinary caller restored a tainted checkpoint and saved it again clean).
 */
function carryTaint(port, sid, doc, ctx) {
  const taint = doc.header.fixture_controls ?? [];
  if (!taint.length) return [];
  if (!(ctx.ceiling ?? []).includes('fixture')) throw new StudioError('E_PERMISSION', `checkpoint ${doc.header.name} was made with fixture help (${taint.join(', ')}): putting it into a session needs the fixture permission (--allow fixture)`, { fixture_controls: taint });
  if (sid) port.addTaint?.(sid, taint);
  return taint;
}

const common = { capability: 'snapshot', stateful: true, errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED', 'E_SCHEMA', 'E_VERSION', 'E_CHECK_FAILED', 'E_PATH'] };
const NAME = { type: 'string', pattern: '^[a-z0-9][a-z0-9._-]{0,63}$', description: 'checkpoint name (lowercase, digits, . _ -)' };
const NS = { type: 'string', pattern: '^[a-z][a-z0-9_-]{0,31}$', default: 'qa', description: 'namespace: qa (checkpoints) or fixture (Step 18)' };
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$', description: 'project id' };
const EX = 'session-20261214T000000000Z-abcdef';
const DIFF_MAX_BYTES = 800000;

// the checkpoint document is checked against its contract before anything reaches a runtime (review M-3)
let docCheck = null;
const validDoc = (d) => {
  docCheck ??= createAjv().compile(JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'snapshot.schema.json'), 'utf8')));
  return docCheck(d) ? null : docCheck.errors.slice(0, 5).map((e) => `${e.instancePath || '/'} ${e.message}`).join('; ');
};
const load = (file) => loadSnapshot(file, validDoc);

const recoveryWarning = (r) => (r.recovered_from ? [`the checkpoint file was unusable (${r.primary_error.message}); its ${r.recovered_from === 'temporary' ? 'complete temporary from an interrupted save' : 'backup (an older checkpoint)'} was used`] : []);
const sdkWarning = (c) => (c.sdk_changed ? ['the checkpoint was taken with other files of the SDK (of the same version): its state was compared and is the same, and what the runner does from here may not be'] : []);
const bareWarning = (res) => (res.picture === false ? pictureWarnings(['restored_not_drawn']).map((w) => (res.picture_why ? `${w}. The adapter: ${res.picture_why}` : w)) : []);

export function register(reg) {
  reg.register({ ...common, id: 'snapshot.save', version: '1.0.0', summary: 'Take a QA checkpoint of a session at the next tick boundary (game state, RNG, entities, queued inputs, held actions, build) and write it atomically with a checksum',
    side_effect: 'capture', timeout_ms: 20000, idempotent: false, session: 'required', errors: [...common.errors, 'E_REVISION'],
    input: obj({ session: SID, name: NAME, namespace: NS, overwrite: { type: 'boolean', description: 'replace an existing checkpoint of that name (the old one is kept as its backup)' } }, ['session', 'name']),
    output: { type: 'object', required: ['name', 'tick', 'state_hash'], properties: { name: { type: 'string' }, namespace: { type: 'string' }, path: { type: 'string' }, tick: TICK, game_clock: TICK, state_hash: { type: 'string' },
      sha256: { type: 'string' }, bytes: { type: 'integer', 'x-unit': 'bytes' }, replaced: { type: 'boolean' } } },
    examples: [{ input: { session: EX, name: 'before-boss' }, cli: 'gstudio snapshot.save <session> --name before-boss' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const info = port.build(inp.session); const ns = inp.namespace ?? 'qa';
    const file = snapshotPath(homeOf(ctx), info.project, ns, inp.name);
    const t = await take((c, a, o) => port.request(inp.session, c, a, o), port.manifest(inp.session));
    const header = headerOf(t, info, { kind: 'qa_checkpoint', project: info.project, namespace: ns, name: inp.name, session: inp.session });
    // the session's fixture taint (every control it ever took, on or off, and what was restored into it) and the controls
    // in force now: what starts from this checkpoint is fixture-assisted, never earned (Step 18; review F1: the controls
    // in force alone were cleared by turning a control off before the save)
    const active = (await port.request(inp.session, 'control.active', {}).catch(() => ({ active: [] }))).active ?? [];
    const taint = [...new Set([...active, ...(port.taint?.(inp.session) ?? [])])].sort();
    if (taint.length) header.fixture_controls = taint;
    const existed = fs.existsSync(file) || fs.existsSync(`${file}.bak`);
    const body = snapshotBody(t); const missing = body.game?.picture?.missing ?? null;   // an adapter that could not take the picture says why (Step 35); the state is a checkpoint without it
    const w = writeSnapshot(file, makeDocument(header, body), { overwrite: !!inp.overwrite });
    return withMeta({ name: inp.name, namespace: ns, path: path.relative(homeOf(ctx), file).split(path.sep).join('/'), tick: t.tick, game_clock: t.game_clock, state_hash: t.state_hash, sha256: w.sha256, bytes: w.bytes, replaced: existed,
      files: Object.keys(t.files ?? {}) }, sessionMeta(ctx, inp.session, { tick: t.tick, ...(missing ? { warnings: [`the checkpoint is taken without its picture: ${missing}. Its state is whole; a restore will say that what is drawn is another`] } : {}) }));
  });

  reg.register({ ...common, id: 'snapshot.list', version: '1.0.0', summary: 'The QA checkpoints of a project: name, tick, state hash, status (ok, recovered from its backup, unusable with the reason)',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, session: 'none', input: obj({ project: PROJECT, namespace: NS }, ['project']),
    output: { type: 'object', required: ['snapshots'], properties: { snapshots: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox' } }],
  }, (inp, ctx) => ({ snapshots: listSnapshots(homeOf(ctx), inp.project, inp.namespace ?? 'qa', validDoc) }));

  reg.register({ ...common, id: 'snapshot.diff', version: '1.0.0', summary: 'What differs between two checkpoints of a project: the game state leaves, the queued inputs and held actions, the header (tick, hash, build)',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, session: 'none',
    input: obj({ project: PROJECT, a: NAME, b: NAME, namespace: NS, limit: { type: 'integer', minimum: 1, maximum: 1000, default: 1000, 'x-unit': 'changes' } }, ['project', 'a', 'b']),
    output: { type: 'object', required: ['changes', 'changed', 'truncated'], properties: { a_tick: TICK, b_tick: TICK, same_state: { type: 'boolean' }, changes: { type: 'array', items: { type: 'object' } }, changed: { type: 'integer', 'x-unit': 'leaves' }, truncated: { type: 'boolean' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', a: 'start', b: 'after-dash' } }],
  }, (inp, ctx) => {
    const ns = inp.namespace ?? 'qa';
    const A = load(snapshotPath(homeOf(ctx), inp.project, ns, inp.a)).doc; const B = load(snapshotPath(homeOf(ctx), inp.project, ns, inp.b)).doc;
    const view = (d) => ({ header: { tick: d.header.tick, state_hash: d.header.state_hash, build: d.header.build }, game: d.body.game, runner: d.body.runner });
    const la = leaves(view(A)); const lb = leaves(view(B)); const changes = [];
    for (const k of new Set([...la.keys(), ...lb.keys()])) { const x = la.get(k); const y = lb.get(k); if (JSON.stringify(x) !== JSON.stringify(y)) changes.push({ path: k, a: x ?? null, b: y ?? null }); }
    changes.sort((p, q) => (p.path < q.path ? -1 : 1)); const limit = inp.limit ?? 1000;
    // bounded in bytes too (review L-4): a large leaf is cut, and the page ends before the answer would pass the bound
    const out = []; let bytes = 0;
    for (const c of changes.slice(0, limit)) {
      const cut = (v) => { const t = JSON.stringify(v ?? null); return t.length > 4096 ? { truncated: true, bytes: Buffer.byteLength(t), head: t.slice(0, 256) } : v; };
      const row = { path: c.path, a: cut(c.a), b: cut(c.b) }; const n = Buffer.byteLength(JSON.stringify(row));
      if (bytes + n > DIFF_MAX_BYTES) break; bytes += n; out.push(row);
    }
    return { a_tick: A.header.tick, b_tick: B.header.tick, same_state: A.header.state_hash === B.header.state_hash, changes: out, changed: changes.length, truncated: out.length < changes.length };
  });

  reg.register({ ...common, errors: [...common.errors, 'E_PERMISSION'], id: 'snapshot.load', version: '1.2.0', summary: 'Apply a checkpoint to this (paused) session in place, or nothing: on a failure or a state that is not the checkpoint\'s, the state before is restored',
    side_effect: 'control', timeout_ms: 60000, idempotent: false, session: 'required', cancellable: false,
    input: obj({ session: SID, name: NAME, namespace: NS, allow_build_mismatch: { type: 'boolean', description: 'apply a checkpoint of another build (marked exact: false; no hash check)' } }, ['session', 'name']),
    output: { type: 'object', required: ['tick', 'state_hash', 'exact'], properties: { tick: TICK, game_clock: TICK, state_hash: { type: 'string' }, exact: { type: 'boolean' }, mismatches: { type: 'array', items: { type: 'object' } },
      recovered_from: { type: ['string', 'null'] }, migrated_from: { type: ['integer', 'null'], 'x-unit': 'format version' }, runtime_changed: { type: ['object', 'null'] }, window_changed: { type: ['object', 'null'], description: 'the checkpoint is of a window of another size: the game laid its controls out again in this one, so a click at the same place may meet another control (Step 29)' },
      files: { type: ['array', 'null'], items: { type: 'string' }, description: 'the game\'s save files put back as they were at the checkpoint tick (null: the checkpoint did not record them)' }, timeline: { type: ['integer', 'null'], 'x-unit': 'applies' }, picture: { type: ['boolean', 'null'], description: 'what is drawn at this tick is what was drawn at the checkpoint\'s, and what eases goes on from where it was (the adapter puts it back; PRESENTATION.md §1). false: the state is the checkpoint\'s and the picture is not, until a tick has run; frames say so (Step 29)' }, picture_why: { type: ['string', 'null'], description: 'why the picture is not the checkpoint\'s, where the adapter says it (Step 35)' }, presentation: { type: 'object' } } },
    examples: [{ input: { session: EX, name: 'before-boss' }, cli: 'gstudio snapshot.load <session> --name before-boss' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const info = port.build(inp.session);
    const r = load(snapshotPath(homeOf(ctx), info.project, inp.namespace ?? 'qa', inp.name));
    carryTaint(port, null, r.doc, ctx);   // may it be applied at all
    const c = compatibility(r.doc, info, { allowBuildMismatch: !!inp.allow_build_mismatch });
    const res = await applyTransactional(port, inp.session, r.doc, c.exact, { signal: ctx.signal, critical: ctx.critical });
    carryTaint(port, inp.session, r.doc, ctx);   // it is in the session now; one that was refused leaves no mark (a clean recording was called a fixture's)
    return withMeta({ tick: res.tick, game_clock: res.game_clock, state_hash: res.state_hash, exact: c.exact && res.state_hash === r.doc.header.state_hash, mismatches: c.mismatches, runtime_changed: c.runtime_changed, window_changed: res.window_changed ?? null, recovered_from: r.recovered_from, migrated_from: r.migrated_from,
      files: r.doc.body.files ? Object.keys(r.doc.body.files) : null, timeline: res.timeline ?? null, picture: res.picture ?? null, picture_why: res.picture_why || null, presentation: res.presentation },
      sessionMeta(ctx, inp.session, { tick: res.tick, warnings: [...recoveryWarning(r), ...sdkWarning(c), ...bareWarning(res)] }));
  });

  reg.register({ ...common, id: 'snapshot.restore', version: '1.2.0', summary: 'Start a new isolated session of the checkpoint\'s project and continue from the checkpoint (its own run, data home and clock, paused at the checkpoint tick)',
    side_effect: 'control', timeout_ms: 300000, idempotent: false, session: 'none', cancellable: true, errors: [...common.errors, 'E_PERMISSION', 'E_CANCELLED'],
    input: obj({ project: PROJECT, name: NAME, namespace: NS, runtime: { enum: ['native-headless', 'native-rendered'] }, mode: { enum: ['step', 'engine-fixed-step'], default: 'step' },
      include_dirty: { type: 'boolean' }, viewport: { type: 'string', pattern: '^[0-9]{2,4}x[0-9]{2,4}$' }, allow_build_mismatch: { type: 'boolean' },
      fixture_env: { type: 'object', additionalProperties: { type: 'string' }, propertyNames: { pattern: '^[A-Z][A-Z0-9_]{1,40}$' }, description: 'restore into a fixture session (with --allow fixture): what a scenario with fixtures and a checkpoint start needs' } }, ['project', 'name']),
    output: { type: 'object', required: ['session', 'tick', 'state_hash', 'exact'], properties: { session: SID, tick: TICK, game_clock: TICK, state_hash: { type: 'string' }, exact: { type: 'boolean' },
      mismatches: { type: 'array', items: { type: 'object' } }, recovered_from: { type: ['string', 'null'] }, migrated_from: { type: ['integer', 'null'], 'x-unit': 'format version' },
      runtime_changed: { type: ['object', 'null'] }, window_changed: { type: ['object', 'null'], description: 'the checkpoint is of a window of another size: the game laid its controls out again in this one, so a click at the same place may meet another control (Step 29)' }, files: { type: ['array', 'null'], items: { type: 'string' } }, picture: { type: ['boolean', 'null'], description: 'what is drawn at this tick is what was drawn at the checkpoint\'s, and what eases goes on from where it was (the adapter puts it back; PRESENTATION.md §1). false: the state is the checkpoint\'s and the picture is not, until a tick has run; frames say so (Step 29)' }, picture_why: { type: ['string', 'null'], description: 'why the picture is not the checkpoint\'s, where the adapter says it (Step 35)' }, presentation: { type: 'object' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', name: 'before-boss' } }],
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const ns = inp.namespace ?? 'qa';
    const r = load(snapshotPath(homeOf(ctx), inp.project, ns, inp.name));   // refuse a bad file before starting anything
    if (r.doc.header.project !== inp.project) throw new StudioError('E_VERSION', `the checkpoint is of ${r.doc.header.project}`);
    carryTaint(port, null, r.doc, ctx);   // refused before anything starts
    const s = await port.start({ project: inp.project, mode: inp.mode ?? 'step', ...(inp.runtime ? { runtime: inp.runtime } : {}), ...(inp.include_dirty ? { include_dirty: true } : {}), ...(inp.viewport ?? windowOf(r.doc) ? { viewport: inp.viewport ?? windowOf(r.doc) } : {}), ...deviceInput(r.doc.header.device),
      ...(inp.fixture_env ? { fixture_env: inp.fixture_env } : {}) }, ctx);
    try {
      carryTaint(port, s.session, r.doc, ctx);
      const info = port.build(s.session);
      const c = compatibility(r.doc, info, { allowBuildMismatch: !!inp.allow_build_mismatch });
      const { res, failure } = await port.exclusive(s.session, (send) => applyCheckpoint(send, port.manifest(s.session), port.runDir(s.session), r.doc.body, c.exact ? r.doc.header.state_hash : null, r.doc.header.window ?? null), { signal: ctx.signal, critical: ctx.critical });
      if (failure) throw new StudioError('E_CHECK_FAILED', failure.message, { session: s.session, differs: failure.differs ?? null, values: failure.values ?? null });
      return withMeta({ session: s.session, tick: res.tick, game_clock: res.game_clock, state_hash: res.state_hash, exact: c.exact, mismatches: c.mismatches, runtime_changed: c.runtime_changed, window_changed: res.window_changed ?? null, recovered_from: r.recovered_from, migrated_from: r.migrated_from,
        files: r.doc.body.files ? Object.keys(r.doc.body.files) : null, picture: res.picture ?? null, picture_why: res.picture_why || null, presentation: res.presentation }, { session: s.session, run: s.run, ...(r.recovered_from || res.picture === false || c.sdk_changed ? { warnings: [...recoveryWarning(r), ...sdkWarning(c), ...bareWarning(res)] } : {}) });
    } catch (e) { await port.stop(s.session).catch(() => {}); throw e; }
  });

  // A checkpoint is taken by what an adapter knows of its game; whether it can be put back is known when it has been (Step 30's re-check: Momonium took several
  // that it could not). For one that matters later, this is asked now.
  reg.register({ ...common, id: 'snapshot.prove', version: '1.0.0', summary: 'Put a checkpoint back once in a session of its own, which is then stopped: whether it can be, and if not, what is not back',
    side_effect: 'control', timeout_ms: 300000, idempotent: true, session: 'none', cancellable: true, errors: [...common.errors, 'E_PERMISSION', 'E_CANCELLED'],
    input: obj({ project: PROJECT, name: NAME, namespace: NS, include_dirty: { type: 'boolean' } }, ['project', 'name']),
    output: { type: 'object', required: ['name', 'proved'], properties: { name: { type: 'string' }, tick: { type: ['string', 'null'] }, proved: { type: 'boolean' }, exact: { type: ['boolean', 'null'] }, why: { type: ['string', 'null'], description: 'what is not back, by name' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', name: 'before-boss' } }],
  }, async (inp, ctx) => {
    const r = await ctx.invoke('snapshot.restore', { project: inp.project, name: inp.name, ...(inp.namespace ? { namespace: inp.namespace } : {}), ...(inp.include_dirty ? { include_dirty: true } : {}) });
    if (r.ok) { await sessionPort(ctx).stop(r.result.session).catch(() => {}); return withMeta({ name: inp.name, tick: r.result.tick, proved: true, exact: r.result.exact, why: null }, r.warnings?.length ? { warnings: r.warnings } : {}); }
    if (r.error.code !== 'E_CHECK_FAILED') throw new StudioError(r.error.code, r.error.message, r.error.details);      // nothing was learned of the checkpoint
    return { name: inp.name, tick: null, proved: false, exact: null, why: r.error.message };
  });
}
