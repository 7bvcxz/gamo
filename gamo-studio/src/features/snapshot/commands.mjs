// snapshot.* (Step 12, architecture/SNAPSHOTS.md): QA checkpoints of a running session — taken at a tick
// boundary, written atomically with a checksum and one backup, listed and diffed, applied in place with a
// transactional rollback, or restored into a new isolated session. A checkpoint is not a gameplay save and
// not a preference: those are the player's files and Studio never writes them.
import path from 'node:path';
import { withMeta } from '../../registry/registry.mjs';
import { StudioError } from '../../core/errors.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';
import { snapshotPath, makeDocument, writeSnapshot, loadSnapshot, compatibility, listSnapshots } from '../../core/snapshots.mjs';
import { leaves } from '../../core/projection.mjs';
import { studioHome } from '../../workspace/home.mjs';
const homeOf = (ctx) => ctx.home ?? studioHome();

const common = { capability: 'snapshot', stateful: true, errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED', 'E_SCHEMA', 'E_VERSION', 'E_CHECK_FAILED', 'E_PATH'] };
const NAME = { type: 'string', pattern: '^[a-z0-9][a-z0-9._-]{0,63}$', description: 'checkpoint name (lowercase, digits, . _ -)' };
const NS = { type: 'string', pattern: '^[a-z][a-z0-9_-]{0,31}$', default: 'qa', description: 'namespace: qa (checkpoints) or fixture (Step 18)' };
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$', description: 'project id' };
const EX = 'session-20261214T000000000Z-abcdef';
const locks = new Map();
/** One writer per checkpoint file at a time (two saves of one name never interleave). */
async function locked(key, fn) {
  const prev = locks.get(key) ?? Promise.resolve(); let release;
  const mine = new Promise((r) => { release = r; }); locks.set(key, prev.then(() => mine));
  await prev; try { return await fn(); } finally { release(); if (locks.get(key) === mine) locks.delete(key); }
}

async function take(port, sid) {
  const r = await port.request(sid, 'snapshot.take', {}, { timeoutMs: 15000 });
  return r;
}
const bodyOf = (t) => ({ tick: t.tick, game_clock: t.game_clock, runner: t.runner, game: t.game });
/** Apply a checkpoint body in place; the runner answers with the state hash it reached. */
const apply = (port, sid, body) => port.request(sid, 'snapshot.apply', { snapshot: body }, { mutation: true, timeoutMs: 30000 }).then((r) => r.result ?? r);

/**
 * Apply `doc` to a paused session, or nothing: the state before is taken first; if the apply fails or
 * reaches another state than the checkpoint recorded, the state before is applied again (rollback).
 */
async function applyTransactional(port, sid, doc, exact) {
  let before;
  try { before = await take(port, sid); } catch (e) { throw new StudioError('E_SESSION', `the current state cannot be checkpointed for a rollback, so nothing is applied: ${e.message}`, { cause: e.code }); }
  let res; let failure = null;
  try { res = await apply(port, sid, doc.body); if (exact && res.state_hash !== doc.header.state_hash) failure = { code: 'E_CHECK_FAILED', message: `the restored state hash ${res.state_hash} is not the checkpoint's ${doc.header.state_hash}` }; } catch (e) {
    if (['E_SESSION', 'E_UNSUPPORTED'].includes(e.code)) throw e;   // refused before anything changed (a running clock, realtime): nothing to roll back
    failure = { code: e.code ?? 'E_RUNTIME', message: e.message };
  }
  if (!failure) return res;
  let back;
  try { back = await apply(port, sid, bodyOf(before)); } catch (e) { throw new StudioError('E_CHECK_FAILED', `${failure.message}; the rollback failed too: ${e.message} — stop this session`, { failure, rolled_back: false }); }
  throw new StudioError('E_CHECK_FAILED', `${failure.message}; rolled back to tick ${before.tick}`, { failure, rolled_back: back.state_hash === before.state_hash, tick: before.tick, state_hash: back.state_hash });
}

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
    return locked(file, async () => {
      const t = await take(port, inp.session);
      const header = { kind: 'qa_checkpoint', project: info.project, namespace: ns, name: inp.name, session: inp.session, taken_at: new Date().toISOString(),
        tick: t.tick, game_clock: t.game_clock, rate: t.rate, mode: t.mode, speed: t.speed, state_hash: t.state_hash, runtime: info.runtime, identity_sha256: info.identity_sha256, build: info.build };
      const existed = (await import('node:fs')).existsSync(file);
      const w = writeSnapshot(file, makeDocument(header, bodyOf(t)), { overwrite: !!inp.overwrite });
      return withMeta({ name: inp.name, namespace: ns, path: path.relative(homeOf(ctx), file).split(path.sep).join('/'), tick: t.tick, game_clock: t.game_clock, state_hash: t.state_hash, sha256: w.sha256, bytes: w.bytes, replaced: existed }, sessionMeta(ctx, inp.session, { tick: t.tick }));
    });
  });

  reg.register({ ...common, id: 'snapshot.list', version: '1.0.0', summary: 'The QA checkpoints of a project: name, tick, state hash, status (ok, recovered from its backup, unusable with the reason)',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, session: 'none', input: obj({ project: PROJECT, namespace: NS }, ['project']),
    output: { type: 'object', required: ['snapshots'], properties: { snapshots: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox' } }],
  }, (inp, ctx) => ({ snapshots: listSnapshots(homeOf(ctx), inp.project, inp.namespace ?? 'qa') }));

  reg.register({ ...common, id: 'snapshot.diff', version: '1.0.0', summary: 'What differs between two checkpoints of a project: the game state leaves, the queued inputs and held actions, the header (tick, hash, build)',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, session: 'none',
    input: obj({ project: PROJECT, a: NAME, b: NAME, namespace: NS, limit: { type: 'integer', minimum: 1, maximum: 1000, default: 1000, 'x-unit': 'changes' } }, ['project', 'a', 'b']),
    output: { type: 'object', required: ['changes', 'changed', 'truncated'], properties: { a_tick: TICK, b_tick: TICK, same_state: { type: 'boolean' }, changes: { type: 'array', items: { type: 'object' } }, changed: { type: 'integer', 'x-unit': 'leaves' }, truncated: { type: 'boolean' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', a: 'start', b: 'after-dash' } }],
  }, (inp, ctx) => {
    const ns = inp.namespace ?? 'qa';
    const A = loadSnapshot(snapshotPath(homeOf(ctx), inp.project, ns, inp.a)).doc; const B = loadSnapshot(snapshotPath(homeOf(ctx), inp.project, ns, inp.b)).doc;
    const view = (d) => ({ header: { tick: d.header.tick, state_hash: d.header.state_hash, build: d.header.build }, game: d.body.game, runner: d.body.runner });
    const la = leaves(view(A)); const lb = leaves(view(B)); const changes = [];
    for (const k of new Set([...la.keys(), ...lb.keys()])) { const x = la.get(k); const y = lb.get(k); if (JSON.stringify(x) !== JSON.stringify(y)) changes.push({ path: k, a: x ?? null, b: y ?? null }); }
    changes.sort((p, q) => (p.path < q.path ? -1 : 1)); const limit = inp.limit ?? 1000;
    return { a_tick: A.header.tick, b_tick: B.header.tick, same_state: A.header.state_hash === B.header.state_hash, changes: changes.slice(0, limit), changed: changes.length, truncated: changes.length > limit };
  });

  reg.register({ ...common, id: 'snapshot.load', version: '1.0.0', summary: 'Apply a checkpoint to this (paused) session in place, or nothing: on a failure or a state that is not the checkpoint\'s, the state before is restored',
    side_effect: 'control', timeout_ms: 60000, idempotent: false, session: 'required', cancellable: false,
    input: obj({ session: SID, name: NAME, namespace: NS, allow_build_mismatch: { type: 'boolean', description: 'apply a checkpoint of another build (marked exact: false; no hash check)' } }, ['session', 'name']),
    output: { type: 'object', required: ['tick', 'state_hash', 'exact'], properties: { tick: TICK, game_clock: TICK, state_hash: { type: 'string' }, exact: { type: 'boolean' }, mismatches: { type: 'array', items: { type: 'object' } },
      recovered_from: { type: ['string', 'null'] }, migrated_from: { type: ['integer', 'null'], 'x-unit': 'format version' }, presentation: { type: 'object' } } },
    examples: [{ input: { session: EX, name: 'before-boss' }, cli: 'gstudio snapshot.load <session> --name before-boss' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const info = port.build(inp.session);
    const r = loadSnapshot(snapshotPath(homeOf(ctx), info.project, inp.namespace ?? 'qa', inp.name));
    const c = compatibility(r.doc, info, { allowBuildMismatch: !!inp.allow_build_mismatch });
    const res = await applyTransactional(port, inp.session, r.doc, c.exact);
    return withMeta({ tick: res.tick, game_clock: res.game_clock, state_hash: res.state_hash, exact: c.exact && res.state_hash === r.doc.header.state_hash, mismatches: c.mismatches, recovered_from: r.recovered_from, migrated_from: r.migrated_from, presentation: res.presentation },
      sessionMeta(ctx, inp.session, { tick: res.tick, ...(r.recovered_from ? { warnings: [`the checkpoint file was unusable (${r.primary_error.message}); its backup was loaded`] } : {}) }));
  });

  reg.register({ ...common, id: 'snapshot.restore', version: '1.0.0', summary: 'Start a new isolated session of the checkpoint\'s project and continue from the checkpoint (its own run, data home and clock, paused at the checkpoint tick)',
    side_effect: 'control', timeout_ms: 300000, idempotent: false, session: 'none', cancellable: true, errors: [...common.errors, 'E_PERMISSION', 'E_CANCELLED'],
    input: obj({ project: PROJECT, name: NAME, namespace: NS, runtime: { enum: ['native-headless', 'native-rendered'] }, mode: { enum: ['step', 'engine-fixed-step'], default: 'step' },
      include_dirty: { type: 'boolean' }, viewport: { type: 'string', pattern: '^[0-9]{2,4}x[0-9]{2,4}$' }, allow_build_mismatch: { type: 'boolean' } }, ['project', 'name']),
    output: { type: 'object', required: ['session', 'tick', 'state_hash', 'exact'], properties: { session: SID, tick: TICK, game_clock: TICK, state_hash: { type: 'string' }, exact: { type: 'boolean' },
      mismatches: { type: 'array', items: { type: 'object' } }, recovered_from: { type: ['string', 'null'] }, presentation: { type: 'object' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', name: 'before-boss' } }],
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const ns = inp.namespace ?? 'qa';
    const r = loadSnapshot(snapshotPath(homeOf(ctx), inp.project, ns, inp.name));   // refuse a bad file before starting anything
    if (r.doc.header.project !== inp.project) throw new StudioError('E_VERSION', `the checkpoint is of ${r.doc.header.project}`);
    const s = await port.start({ project: inp.project, mode: inp.mode ?? 'step', ...(inp.runtime ? { runtime: inp.runtime } : {}), ...(inp.include_dirty ? { include_dirty: true } : {}), ...(inp.viewport ? { viewport: inp.viewport } : {}) }, ctx);
    try {
      const info = port.build(s.session);
      const c = compatibility(r.doc, info, { allowBuildMismatch: !!inp.allow_build_mismatch });
      const res = await apply(port, s.session, r.doc.body);
      if (c.exact && res.state_hash !== r.doc.header.state_hash) throw new StudioError('E_CHECK_FAILED', `the restored state hash ${res.state_hash} is not the checkpoint's ${r.doc.header.state_hash}`, { session: s.session });
      return withMeta({ session: s.session, tick: res.tick, game_clock: res.game_clock, state_hash: res.state_hash, exact: c.exact, mismatches: c.mismatches, recovered_from: r.recovered_from, presentation: res.presentation }, { session: s.session, run: s.run });
    } catch (e) { await port.stop(s.session).catch(() => {}); throw e; }
  });
}
