// content.* (Step 17, architecture/CONTENT.md): a game's canonical data — the files the game itself reads —
// inspected, validated, planned and changed as transactions: one revision over all the files (compare-and-set),
// every file of a change written or none (atomic, rolled back on failure), an undo that restores the exact bytes,
// a dry run, the adapter's own format migrations, an audit log. Authoring needs `--allow authoring`. Studio
// never writes a player's saves and never overwrites an edit it did not make (the revision is checked inside a
// lock right before the write). How a change reaches a running game is the adapter's declaration (`reload`),
// stated in every answer: never a claimed live update.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';
import { StudioError } from '../../core/errors.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { discover } from '../../workspace/discover.mjs';
import { adapterPaths } from '../../workspace/conformance.mjs';
import { withLock } from '../../core/snapshots.mjs';
import { canonicalJson, revisionOf, parsePointer, getAt, schemaAt, validateDocs, applyChanges, diffDocs, faults } from '../../core/content.mjs';
import { studioHome } from '../../workspace/home.mjs';
import { Lease, processStart } from '../../workspace/lease.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const REV = { type: 'string', pattern: '^[0-9a-f]{64}$', description: 'the content revision this change applies to (content.get shows it)' };
const FILE = { type: 'string', pattern: '^[a-z0-9_-]{1,32}$', description: 'a data file the game declares (default: content)' };
const POINTER = { type: 'string', pattern: '^(/[^/]*)*$', maxLength: 512, description: 'a JSON pointer into the file, e.g. /player/dash_cooldown_ticks' };
const CHANGE = obj({ file: FILE, path: POINTER, op: { enum: ['set', 'add', 'remove'] }, value: { 'x-open': 'any JSON value: the game\'s own schema types each field', description: 'the new value (set, add)' }, unit: { type: 'string', maxLength: 16, description: 'the unit the value is in: refused unless it is the field\'s' } }, ['path']);
const CHANGES = { type: 'array', minItems: 1, maxItems: 256, items: CHANGE };
const TX = { type: 'string', pattern: '^tx-[0-9]{8}T[0-9]{6}-[0-9a-f]{6}$' };
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const homeOf = (ctx) => ctx.home ?? studioHome();

function load(ctx, projectId) {
  const repo = ctx.repo ?? REPO_ROOT; const project = discover(repo).projects.find((p) => p.id === projectId);
  if (!project) throw new StudioError('E_UNSUPPORTED', `no project ${projectId}`);
  const a = adapterPaths(project, repo); if (!fs.existsSync(a.manifest)) throw new StudioError('E_UNSUPPORTED', `${projectId} has no adapter`);
  const decl = JSON.parse(fs.readFileSync(a.manifest, 'utf8')).content;
  if (!decl) throw new StudioError('E_UNSUPPORTED', `${projectId}'s adapter declares no data files (studio.json content)`);
  const gameDir = path.join(repo, project.path); const schemaDoc = JSON.parse(fs.readFileSync(path.join(a.dir, decl.schema), 'utf8'));
  const realGame = fs.realpathSync(gameDir);
  const files = Object.fromEntries(Object.entries(decl.files).map(([name, rel]) => {
    const abs = path.resolve(gameDir, rel); if (!abs.startsWith(gameDir + path.sep)) throw new StudioError('E_PATH', `${rel} leaves the game folder`);
    // links resolved: a data folder that is a link out of the game, or a data file that is a link, is refused — a write
    // would leave the game or replace the link (Step 17 review L-5)
    if (fs.existsSync(abs) && fs.lstatSync(abs).isSymbolicLink()) throw new StudioError('E_PATH', `${rel} is a symbolic link: Studio writes only real files of the game`);
    const real = fs.existsSync(abs) ? fs.realpathSync(abs) : abs;
    if (!real.startsWith(realGame + path.sep)) throw new StudioError('E_PATH', `${rel} leads outside the game folder (a link)`);
    return [name, { name, rel, abs }];
  }));
  const read = () => {
    const bytes = {}; const docs = {};
    for (const f of Object.values(files)) { bytes[f.name] = fs.readFileSync(f.abs); try { docs[f.name] = JSON.parse(bytes[f.name].toString('utf8')); } catch (e) { throw new StudioError('E_CHECK_FAILED', `${f.rel} is not JSON: ${e.message}`, { file: f.rel }); } }
    return { bytes, docs, revision: revisionOf(bytes) };
  };
  const dir = path.join(homeOf(ctx), 'content', projectId);
  // the lock and the write-ahead journal live beside the data, not in a Studio home: every writer of these files,
  // from any home, takes the same lock and sees the same journal (Step 17 review M-4: two homes lost writes; H-1)
  const key = sha(Buffer.from(realGame)).slice(0, 16); const lockDir = repoLockDir(repo);
  const L = { repo, project, adapterDir: a.dir, decl, gameDir, schemas: schemaDoc.files, files, read, dir, lockFile: path.join(lockDir, `content-${key}`), journal: path.join(lockDir, `content-${key}.journal.json`) };
  // a dead writer's change is recovered only by a command that writes (apply, revert, migrate, recover), under the lock;
  // a read reports it pending and changes nothing (Step 17 delta N-1: a plain content.get rewrote the game's files)
  L.recovered = null; L.pending_recovery = fs.existsSync(L.journal);
  return L;
}

/** The repository's shared lock folder: inside git's common directory (shared by every worktree and Studio home). */
function repoLockDir(repo) {
  const r = spawnSync('git', ['-C', repo, 'rev-parse', '--git-common-dir'], { encoding: 'utf8' });
  const common = r.status === 0 ? path.resolve(repo, r.stdout.trim()) : path.join(repo, '.git');
  const d = path.join(common, 'gamo-studio-locks'); fs.mkdirSync(d, { recursive: true }); return d;
}

/** Write a file and make it durable (fsync), so that a journal or a temporary survives the process dying. */
function writeDurable(file, data) { const fd = fs.openSync(file, 'w', 0o644); try { fs.writeSync(fd, data); fs.fsyncSync(fd); } finally { fs.closeSync(fd); } }
function fsyncDir(dir) { try { const fd = fs.openSync(dir, 'r'); try { fs.fsyncSync(fd); } finally { fs.closeSync(fd); } } catch { /* a folder fsync is best effort on some file systems */ } }

/**
 * Finish what a writer that died left (Step 17 review H-1: killed between two renames, one file was changed and the
 * other not, a temporary stayed in the game folder, and nothing noticed). Run under the lock: every file of the
 * journal is put back to its bytes before the change, its temporaries removed, the writer's transaction record marked
 * rolled back (recovered) and the recovery audited. Returns what it did.
 */
function recover(L) {
  if (!fs.existsSync(L.journal)) return null;
  let j; try { j = JSON.parse(fs.readFileSync(L.journal, 'utf8')); } catch { fs.renameSync(L.journal, `${L.journal}.unreadable-${Date.now()}`); return { unreadable: true }; }
  const restored = []; const removed = []; const kept = [];
  for (const f of j.files) {
    if (fs.existsSync(f.tmp)) { fs.unlinkSync(f.tmp); removed.push(path.basename(f.tmp)); }
    const before = Buffer.from(f.before, 'base64'); const now = fs.existsSync(f.abs) ? fs.readFileSync(f.abs) : null; const h = now ? sha(now) : null;
    // put back only what the dead writer put there: a file that holds its bytes. A file still as it was needs nothing; a
    // file changed since (an edit after the crash) is kept and named (Step 17 delta N-1: edits made after a crash were lost)
    if (h === f.after_sha256) { const t = `${f.abs}.studio-recover-${process.pid}`; writeDurable(t, before); fs.renameSync(t, f.abs); restored.push(path.relative(L.repo, f.abs)); }
    else if (h !== f.before_sha256) kept.push(path.relative(L.repo, f.abs));
    fsyncDir(path.dirname(f.abs));
  }
  const rec = { transaction: j.tx, kind: j.kind, outcome: 'rolled_back (recovered)', note: 'the writer died during its transaction: what it had put in place was put back as it was before it; files changed since are kept', restored, temporaries_removed: removed, kept_changed_since: kept };
  if (j.tx_file && fs.existsSync(j.tx_file)) { try { const t = JSON.parse(fs.readFileSync(j.tx_file, 'utf8')); t.state = 'rolled_back'; t.recovered = { at: new Date().toISOString(), restored, temporaries_removed: removed }; writeDurable(j.tx_file, JSON.stringify(t)); } catch { /* a record that cannot be read stays as it is */ } }
  if (j.audit_file) { try { fs.mkdirSync(path.dirname(j.audit_file), { recursive: true }); fs.appendFileSync(j.audit_file, `${JSON.stringify({ at: new Date().toISOString(), ...rec })}\n`); } catch { /* that home is gone */ } }
  if (path.join(L.dir, 'audit.ndjson') !== j.audit_file) audit(L, { ...rec, recovered_for: j.audit_file ? 'another Studio home' : null });
  fs.unlinkSync(L.journal); fsyncDir(path.dirname(L.journal));
  return rec;
}

/** Uncommitted edits in the data files that no Studio transaction wrote (git's view): kept, never overwritten blind. */
function localChanges(L) {
  const out = [];
  for (const f of Object.values(L.files)) {
    const rel = path.relative(L.repo, f.abs); const head = spawnSync('git', ['-C', L.repo, 'show', `HEAD:${rel.split(path.sep).join('/')}`], { encoding: 'buffer' });
    const now = fs.readFileSync(f.abs);
    if (head.status !== 0) { out.push({ file: f.name, path: rel, state: 'untracked' }); continue; }
    if (Buffer.compare(head.stdout, now) !== 0) { const mine = lastAfter(L, f.name) === sha(now); out.push({ file: f.name, path: rel, state: mine ? 'changed by Studio' : 'changed outside Studio' }); }
  }
  return out;
}
const txFile = (L, id) => path.join(L.dir, 'tx', `${id}.json`);
// in the order they were made (their time to the millisecond, then the id): ids alone order two of the same second at random (review L-1)
const txs = (L) => (fs.existsSync(path.join(L.dir, 'tx')) ? fs.readdirSync(path.join(L.dir, 'tx')).filter((n) => n.endsWith('.json')).map((n) => JSON.parse(fs.readFileSync(path.join(L.dir, 'tx', n), 'utf8')))
  .sort((a, b) => (a.created_at < b.created_at ? -1 : a.created_at > b.created_at ? 1 : a.id < b.id ? -1 : 1)) : []);
// the bytes the latest committed transaction that touched this file left there (review L-1: the latest of all was asked)
function lastAfter(L, name) { const c = txs(L).filter((t) => t.state === 'committed' && t.files?.[name]); return c.length ? c.at(-1).files[name].after_sha256 ?? null : null; }
const audit = (L, entry) => { fs.mkdirSync(L.dir, { recursive: true }); fs.appendFileSync(path.join(L.dir, 'audit.ndjson'), `${JSON.stringify({ at: new Date().toISOString(), ...entry })}\n`); };

/**
 * The sessions a change leaves stale, from the Studio home's session lease (a CLI process sees the daemon's sessions
 * too; only live ones: review M-1), and how each picks the change up: a copy built with include_dirty at its
 * restart; a copy of the commit (the default) only once the change is committed (review M-2).
 */
function liveSessions(L, ctx) {
  const lease = new Lease(homeOf(ctx));
  return lease.list().filter((h) => h.kind === 'session' && h.alive && h.child && h.project === L.project.id && processStart(h.child.pid) === h.child.start)
    .map((h) => ({ session: h.id, include_dirty: !!h.include_dirty, picks_up: h.include_dirty ? 'at session.restart (its copy is rebuilt from the working tree)' : 'only after the change is committed (it was started from the commit; restart keeps that)' }));
}
const takesEffect = (L, ctx) => {
  const how = { restart: 'when the game builds its scene: a running session keeps the values it was built with. A session started with include_dirty: true picks the change up at session.restart; one started from the commit (the default) only once the change is committed', level: 'at the next level load of a session started with include_dirty: true', live: 'on the next tick of a running session' }[L.decl.reload] ?? L.decl.reload;
  const live = liveSessions(L, ctx);
  return { reload: L.decl.reload, when: how, stale_sessions: L.decl.reload === 'live' ? [] : live.map((x) => x.session), sessions: L.decl.reload === 'live' ? [] : live };
};

/** The plan of a change set: the new documents and bytes, the field diff, the problems, the files that change. */
function plan(L, cur, changes, opts = {}) {
  const { docs, diff } = applyChanges(cur.docs, changes, L.schemas, opts);
  const problems = validateDocs(docs, L.schemas, { gameDir: L.gameDir });
  const after = {}; for (const n of Object.keys(cur.bytes)) after[n] = JSON.stringify(docs[n]) === JSON.stringify(cur.docs[n]) ? cur.bytes[n] : Buffer.from(canonicalJson(docs[n]));
  const files = Object.keys(after).filter((n) => Buffer.compare(after[n], cur.bytes[n]) !== 0).map((n) => ({ file: n, path: path.relative(L.repo, L.files[n].abs).split(path.sep).join('/'), before_sha256: sha(cur.bytes[n]), after_sha256: sha(after[n]) }));
  return { docs, diff, problems, after, files, new_revision: revisionOf(after) };
}

/**
 * Write every changed file or none. The temporaries are made durable first; each file is hashed again right before
 * its rename and the change stops if it moved (a hand edit in the window is never overwritten: review M-4); a failed
 * rename puts the already replaced files back byte for byte. A process that dies here is recovered from the journal.
 */
function commitFiles(L, entries) {
  const done = [];
  try {
    for (const e of entries) writeDurable(e.tmp, e.after);
    for (const d of new Set(entries.map((e) => path.dirname(e.abs)))) fsyncDir(d);
    entries.forEach((e, i) => {
      if (faults.renameFailAt === i) { faults.renameFailAt = null; throw new Error(`injected fault at file ${i + 1} of ${entries.length}`); }
      if (sha(fs.readFileSync(e.abs)) !== sha(e.before)) throw new StudioError('E_REVISION', `${path.relative(L.repo, e.abs)} changed while the transaction was being written (an edit outside Studio): it is kept`, { file: e.name, hand_edit: true });
      fs.renameSync(e.tmp, e.abs); done.push(e);
    });
    for (const d of new Set(entries.map((e) => path.dirname(e.abs)))) fsyncDir(d);
  } catch (err) {
    const restored = [];
    for (const e of done) { const t = `${e.abs}.studio-restore-${process.pid}`; writeDurable(t, e.before); fs.renameSync(t, e.abs); restored.push({ file: e.name, ok: sha(fs.readFileSync(e.abs)) === sha(e.before) }); }
    for (const e of entries) { try { fs.unlinkSync(e.tmp); } catch { /* renamed already */ } }
    const intact = entries.every((e) => (err?.details?.hand_edit && err.details.file === e.name) || sha(fs.readFileSync(e.abs)) === sha(e.before));
    const code = err instanceof StudioError && err.code === 'E_REVISION' ? 'E_REVISION' : 'E_RUNTIME';
    throw new StudioError(code, `the transaction failed and was rolled back (${err.message}); every file Studio wrote is as it was: ${intact}`, { rolled_back: true, intact, restored, ...(err?.details?.hand_edit ? { hand_edit: err.details.file } : {}) });
  }
}

/**
 * Run a transaction under the data's lock: recover a dead writer's change first, re-check the revision, journal,
 * write, read back, and only then record it committed. A dry run takes no lock and writes nothing (review L-3).
 */
function transact(L, ctx, { kind, expected, reason, build }) {
  const lc = localChanges(L);   // git, before the lock: the lock is held for the write only (review M-4)
  const decide = (cur) => {
    if (cur.revision !== expected) throw new StudioError('E_REVISION', `the data is at revision ${cur.revision}, not ${expected} (${L.recovered ? 'a dead writer\'s change was just put back first' : 'someone changed it'}: read it again)`, { revision: cur.revision, ...(L.recovered ? { recovered: L.recovered } : {}) });
    const p = build(cur);
    if (p.problems.length) throw new StudioError('E_CHECK_FAILED', `the change leaves the data invalid: ${p.problems.slice(0, 3).map((x) => `${x.code} ${x.file}:${x.path} ${x.detail}`).join('; ')}`, { problems: p.problems });
    return { p, out: { revision: cur.revision, new_revision: p.new_revision, diff: p.diff, files: p.files, problems: [], takes_effect: takesEffect(L, ctx), local_changes: lc, ...(L.recovered ? { recovered: L.recovered } : {}) } };
  };
  if (ctx.dryRun) { const { out } = decide(L.read()); return { ...out, dry_run: true, transaction: null, applied: false }; }
  return withLock(L.lockFile, () => {
    const rec0 = recover(L); if (rec0) L.recovered = rec0;
    const cur = L.read(); const { p, out } = decide(cur);
    if (rec0) out.recovered = rec0;
    if (!p.files.length) return { ...out, transaction: null, applied: false, note: 'no file changes' };
    const id = `tx-${new Date().toISOString().replace(/[-:]/g, '').slice(0, 15)}-${crypto.randomBytes(3).toString('hex')}`;
    fs.mkdirSync(path.join(L.dir, 'tx'), { recursive: true });
    const rec = { id, kind, reason: reason ?? null, created_at: new Date().toISOString(), before_revision: cur.revision, after_revision: p.new_revision, diff: p.diff, ...(p.reverts ? { reverts: p.reverts } : {}),
      files: Object.fromEntries(p.files.map((f) => [f.file, { path: f.path, before_sha256: f.before_sha256, after_sha256: f.after_sha256, before: cur.bytes[f.file].toString('base64'), after: p.after[f.file].toString('base64') }])), state: 'prepared' };
    writeDurable(txFile(L, id), JSON.stringify(rec));
    const entries = p.files.map((f) => { const abs = L.files[f.file].abs; return { name: f.file, abs, before: cur.bytes[f.file], after: p.after[f.file], tmp: path.join(path.dirname(abs), `.${path.basename(abs)}.studio-${process.pid}-${crypto.randomBytes(3).toString('hex')}`) }; });
    // the write-ahead journal: what to put back if this process dies before the change is complete (review H-1)
    writeDurable(L.journal, JSON.stringify({ tx: id, kind, tx_file: txFile(L, id), audit_file: path.join(L.dir, 'audit.ndjson'), files: entries.map((e) => ({ abs: e.abs, tmp: e.tmp, before: e.before.toString('base64'), before_sha256: sha(e.before), after_sha256: sha(e.after) })) }));
    fsyncDir(path.dirname(L.journal));
    try { commitFiles(L, entries); } catch (e) {
      fs.unlinkSync(L.journal);
      rec.state = 'rolled_back'; rec.error = e.message; writeDurable(txFile(L, id), JSON.stringify(rec)); audit(L, { transaction: id, kind, outcome: 'rolled_back', reason: reason ?? null, revision: cur.revision, error: e.message }); throw e;
    }
    const now = L.read();
    if (now.revision !== p.new_revision) {
      // written, but read back otherwise: recorded as such, never as committed (review L-3)
      fs.unlinkSync(L.journal); rec.state = 'unverified'; rec.read_back = now.revision; writeDurable(txFile(L, id), JSON.stringify(rec));
      audit(L, { transaction: id, kind, outcome: 'unverified', revision: now.revision, expected: p.new_revision });
      throw new StudioError('E_RUNTIME', `written, but the data reads back at ${now.revision}, not ${p.new_revision}`, { transaction: id });
    }
    rec.state = 'committed'; writeDurable(txFile(L, id), JSON.stringify(rec)); fs.unlinkSync(L.journal); fsyncDir(path.dirname(L.journal));
    audit(L, { transaction: id, kind, outcome: 'committed', reason: reason ?? null, before_revision: cur.revision, after_revision: p.new_revision, files: p.files.map((f) => f.path), changes: p.diff.map((d) => ({ file: d.file, path: d.path, op: d.op, before: d.before, after: d.after })), ...(p.reverts ? { reverts: p.reverts } : {}) });
    // the sessions built before this change are told: their session view shows it (review M-1)
    const lease = new Lease(homeOf(ctx));
    // a revert of the very change that made a session stale puts its data back as it was built: its mark is cleared (delta N-4)
    const holders = new Map(lease.list().map((h) => [h.id, h]));
    for (const s of out.takes_effect.sessions ?? []) {
      const was = holders.get(s.session)?.content_stale;
      if (p.reverts && was?.transaction === p.reverts) lease.update(s.session, { content_stale: null });
      else lease.update(s.session, { content_stale: { transaction: id, revision: p.new_revision, at: rec.created_at, picks_up: s.picks_up } });
    }
    return { ...out, transaction: id, applied: true };
  });
}

const PLAN_OUT = { type: 'object', required: ['revision', 'diff'], properties: { revision: { type: 'string' }, new_revision: { type: 'string' }, diff: { type: 'array', items: { type: 'object' } }, files: { type: 'array', items: { type: 'object' } },
  problems: { type: 'array', items: { type: 'object' } }, ok: { type: 'boolean' }, takes_effect: { type: 'object' }, local_changes: { type: 'array', items: { type: 'object' } }, transaction: { type: ['string', 'null'] }, applied: { type: 'boolean' }, dry_run: { type: 'boolean' }, note: { type: 'string' } } };

export function register(reg) {
  const common = { capability: 'content', session: 'none', stateful: false, errors: ['E_SCHEMA', 'E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_PATH'] };
  const REF = 'gamo-studio-reference-sandbox';

  reg.register({ ...common, id: 'content.schema', version: '1.0.0', summary: 'The game\'s data files and every field: role (id, format, balance, area, asset, ref, text), unit, reference target, asset kind and bounds; how a change reaches a running game',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT }, ['project']),
    output: { type: 'object', required: ['files', 'fields', 'reload'], properties: { files: { type: 'object' }, fields: { type: 'array', items: { type: 'object' } }, reload: { type: 'string' }, schemas: { type: 'object' }, migrations: { type: 'object' } } },
    examples: [{ input: { project: REF }, cli: `gstudio content.schema --project ${REF}` }],
  }, async (inp, ctx) => {
    const L = load(ctx, inp.project); const fields = [];
    const walk = (s, file, tokens) => { if (!s) return; const r = s.$ref ? { ...L.schemas[file].$defs?.[s.$ref.split('/').pop()], ...s } : s;
      if (r['x-role']) fields.push({ file, path: `/${tokens.join('/')}`, role: r['x-role'], unit: r['x-unit'] ?? null, ref: r['x-ref'] ?? null, asset: r['x-asset'] ?? null, bounds: r['x-bounds'] ?? null, type: r.type ?? (r.const !== undefined ? 'const' : null) });
      for (const [k, v] of Object.entries(r.properties ?? {})) walk(v, file, [...tokens, k]); if (r.items) walk(r.items, file, [...tokens, '*']); };
    for (const [f, s] of Object.entries(L.schemas)) walk(s, f, []);
    const mig = L.decl.migrations ? (await import(pathToFileURL(path.join(L.adapterDir, L.decl.migrations)).href)).migrations : {};
    return { files: Object.fromEntries(Object.values(L.files).map((f) => [f.name, path.relative(L.repo, f.abs).split(path.sep).join('/')])), reload: L.decl.reload, fields, schemas: L.schemas,
      migrations: Object.fromEntries(Object.entries(mig).map(([f, steps]) => [f, steps.map((s) => `${s.from} → ${s.to}`)])) };
  });

  reg.register({ ...common, id: 'content.list', version: '1.0.0', summary: 'List the entities of the game\'s data: every object with an id, its kind (where it sits) and its path',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, kind: { type: 'string', maxLength: 64 } }, ['project']),
    output: { type: 'object', required: ['revision', 'entities'], properties: { revision: { type: 'string' }, entities: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF }, cli: `gstudio content.list --project ${REF}` }, { input: { project: REF, kind: 'coins' } }],
  }, (inp, ctx) => {
    const L = load(ctx, inp.project); const cur = L.read(); const out = [];
    const go = (v, file, tokens, kind) => { if (Array.isArray(v)) v.forEach((e, i) => go(e, file, [...tokens, String(i)], kind)); else if (v && typeof v === 'object') { if (typeof v.id === 'string' && schemaAt(L.schemas[file], [...tokens, 'id']).node?.['x-role'] === 'id') out.push({ id: v.id, kind, file, path: `/${tokens.join('/')}` }); for (const [k, x] of Object.entries(v)) if (x && typeof x === 'object') go(x, file, [...tokens, k], k); } };
    for (const [f, d] of Object.entries(cur.docs)) go(d, f, [], f);
    return { revision: cur.revision, entities: inp.kind ? out.filter((e) => e.kind === inp.kind) : out };
  });

  reg.register({ ...common, id: 'content.get', version: '1.0.0', summary: 'Read the game\'s data (a file, or one field by JSON pointer) with the revision to change it against, its role and unit, and whether the files are canonical and committed',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, file: FILE, path: POINTER }, ['project']),
    output: { type: 'object', required: ['revision'], properties: { revision: { type: 'string' }, value: {}, role: { type: ['string', 'null'] }, unit: { type: ['string', 'null'] }, files: { type: 'object' }, local_changes: { type: 'array', items: { type: 'object' } },
      pending_recovery: { type: 'boolean', description: 'a writer died during a transaction: the next apply, revert or migrate puts back what it wrote first (a read changes nothing: Step 17 delta N-1)' } } },
    examples: [{ input: { project: REF, path: '/player/dash_cooldown_ticks' }, cli: `gstudio content.get --project ${REF} --path /player/dash_cooldown_ticks` }],
  }, (inp, ctx) => {
    const L = load(ctx, inp.project); const cur = L.read(); const file = inp.file ?? 'content';
    if (!cur.docs[file]) throw new StudioError('E_SCHEMA', `no data file ${file} (${Object.keys(cur.docs).join(', ')})`);
    const tokens = parsePointer(inp.path ?? ''); const value = getAt(cur.docs[file], tokens);
    if (value === undefined) throw new StudioError('E_SCHEMA', `nothing at ${file}:${inp.path}`);
    const node = schemaAt(L.schemas[file], tokens).node ?? {};
    return { revision: cur.revision, file, path: inp.path ?? '', value, role: node['x-role'] ?? null, unit: node['x-unit'] ?? null,
      files: Object.fromEntries(Object.entries(cur.bytes).map(([n, b]) => [n, { sha256: sha(b), canonical: b.toString('utf8') === canonicalJson(cur.docs[n]) }])), local_changes: localChanges(L), ...(L.pending_recovery ? { pending_recovery: true } : {}) };
  });

  reg.register({ ...common, id: 'content.validate', version: '1.0.0', summary: 'Check the game\'s data — as it is, or with proposed changes — against its schema: types and ranges, unique ids, references, assets present, areas in bounds',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, changes: CHANGES }, ['project']),
    output: { type: 'object', required: ['ok', 'problems', 'revision'], properties: { ok: { type: 'boolean' }, problems: { type: 'array', items: { type: 'object' } }, revision: { type: 'string' } } },
    examples: [{ input: { project: REF }, cli: `gstudio content.validate --project ${REF}` }],
  }, (inp, ctx) => {
    const L = load(ctx, inp.project); const cur = L.read();
    const problems = inp.changes ? plan(L, cur, inp.changes).problems : validateDocs(cur.docs, L.schemas, { gameDir: L.gameDir });
    return { ok: problems.length === 0, problems, revision: cur.revision };
  });

  reg.register({ ...common, id: 'content.diff', version: '1.0.0', summary: 'Field-by-field difference: proposed changes against the data, or the data against the committed files (HEAD), or a transaction\'s before and after',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, changes: CHANGES, against: { enum: ['HEAD'] }, transaction: TX }, ['project']),
    output: { type: 'object', required: ['diff'], properties: { diff: { type: 'array', items: { type: 'object' } }, revision: { type: 'string' } } },
    examples: [{ input: { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 10 }] } }, { input: { project: REF, against: 'HEAD' } }],
  }, (inp, ctx) => {
    const L = load(ctx, inp.project); const cur = L.read();
    if ([inp.changes, inp.against, inp.transaction].filter(Boolean).length !== 1) throw new StudioError('E_SCHEMA', 'one of changes, against or transaction');
    if (inp.changes) return { revision: cur.revision, diff: plan(L, cur, inp.changes).diff };
    if (inp.transaction) { const f = txFile(L, inp.transaction); if (!fs.existsSync(f)) throw new StudioError('E_SCHEMA', `no transaction ${inp.transaction}`); const t = JSON.parse(fs.readFileSync(f, 'utf8'));
      const dec = (k) => Object.fromEntries(Object.entries(t.files).map(([n, x]) => [n, JSON.parse(Buffer.from(x[k], 'base64').toString('utf8'))])); return { revision: cur.revision, diff: diffDocs(dec('before'), dec('after')) }; }
    const head = {}; for (const f of Object.values(L.files)) { const r = spawnSync('git', ['-C', L.repo, 'show', `HEAD:${path.relative(L.repo, f.abs).split(path.sep).join('/')}`], { encoding: 'utf8' }); head[f.name] = r.status === 0 ? JSON.parse(r.stdout) : null; }
    return { revision: cur.revision, diff: diffDocs(head, cur.docs) };
  });

  reg.register({ ...common, id: 'content.plan', version: '1.0.0', summary: 'Plan changes without writing: the field diff, the problems, the files and their new hashes, the new revision, how the change reaches a running game',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, changes: CHANGES, expected_revision: REV }, ['project', 'changes']),
    output: PLAN_OUT, examples: [{ input: { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 10, unit: 'ticks' }] } }],
  }, (inp, ctx) => {
    const L = load(ctx, inp.project); const cur = L.read(); const p = plan(L, cur, inp.changes);
    const stale = inp.expected_revision && inp.expected_revision !== cur.revision;
    return { ok: p.problems.length === 0 && !stale, revision: cur.revision, new_revision: p.new_revision, diff: p.diff, files: p.files,
      problems: stale ? [...p.problems, { code: 'stale_revision', file: '', path: '', detail: `the data is at ${cur.revision}, not ${inp.expected_revision}` }] : p.problems, takes_effect: takesEffect(L, ctx), local_changes: localChanges(L) };
  });

  const AUTH = { ...common, side_effect: 'authoring', revisioned: true, dry_run: true, idempotent: false, timeout_ms: 30000, errors: [...common.errors, 'E_REVISION', 'E_RUNTIME'] };
  reg.register({ ...AUTH, id: 'content.apply', version: '1.0.0', summary: 'Change the game\'s data as one transaction: all files or none, against the revision you read; recorded for undo and in the audit log; says when the game sees it',
    input: obj({ project: PROJECT, changes: CHANGES, expected_revision: REV, reason: { type: 'string', minLength: 3, maxLength: 300 } }, ['project', 'changes', 'expected_revision']),
    output: PLAN_OUT, examples: [{ input: { project: REF, changes: [{ path: '/player/dash_cooldown_ticks', value: 10, unit: 'ticks' }], expected_revision: 'a'.repeat(64), reason: 'faster dash' }, cli: `gstudio content.apply --project ${REF} --json '{"changes":[{"path":"/player/dash_cooldown_ticks","value":10}]}' --expected-revision <rev> --allow authoring` }],
  }, (inp, ctx) => { const L = load(ctx, inp.project); return transact(L, ctx, { kind: 'apply', expected: inp.expected_revision, reason: inp.reason, build: (cur) => plan(L, cur, inp.changes) }); });

  reg.register({ ...AUTH, id: 'content.revert', version: '1.0.0', summary: 'Undo a committed transaction: the files get back their exact bytes, as one new transaction; refused if the data changed since (revert the later ones first)',
    input: obj({ project: PROJECT, transaction: TX, expected_revision: REV, reason: { type: 'string', minLength: 3, maxLength: 300 } }, ['project', 'transaction', 'expected_revision']),
    output: PLAN_OUT, examples: [{ input: { project: REF, transaction: 'tx-20261215T050000-abcdef', expected_revision: 'a'.repeat(64) } }],
  }, (inp, ctx) => {
    const L = load(ctx, inp.project); const f = txFile(L, inp.transaction); if (!fs.existsSync(f)) throw new StudioError('E_SCHEMA', `no transaction ${inp.transaction}`);
    const t = JSON.parse(fs.readFileSync(f, 'utf8'));
    if (t.state !== 'committed') throw new StudioError('E_CHECK_FAILED', `${inp.transaction} is ${t.state}: only a committed transaction can be reverted`);
    const later = txs(L).filter((x) => x.state === 'committed' && x.reverts === t.id); if (later.length) throw new StudioError('E_CHECK_FAILED', `${t.id} was already reverted by ${later[0].id}`);
    return transact(L, ctx, { kind: 'revert', expected: inp.expected_revision, reason: inp.reason ?? `revert ${t.id}`, build: (cur) => {
      if (cur.revision !== t.after_revision) throw new StudioError('E_REVISION', `the data changed after ${t.id} (it is at ${cur.revision}, ${t.id} left ${t.after_revision}): revert the later transactions first`, { revision: cur.revision, later: txs(L).filter((x) => x.state === 'committed' && x.created_at > t.created_at).map((x) => x.id) });
      const after = { ...cur.bytes }; for (const [n, x] of Object.entries(t.files)) after[n] = Buffer.from(x.before, 'base64');
      const docs = Object.fromEntries(Object.entries(after).map(([n, b]) => [n, JSON.parse(b.toString('utf8'))]));
      const files = Object.entries(t.files).map(([n, x]) => ({ file: n, path: x.path, before_sha256: sha(cur.bytes[n]), after_sha256: x.before_sha256 }));
      return { docs, diff: diffDocs(cur.docs, docs), problems: validateDocs(docs, L.schemas, { gameDir: L.gameDir }), after, files, new_revision: revisionOf(after), reverts: t.id };
    } });
  });

  reg.register({ ...AUTH, id: 'content.migrate', version: '1.0.0', summary: 'Bring a data file to its current format with the adapter\'s own migrations, as one transaction (dry run: the plan)',
    input: obj({ project: PROJECT, file: FILE, expected_revision: REV, reason: { type: 'string', minLength: 3, maxLength: 300 } }, ['project', 'expected_revision']),
    output: PLAN_OUT, examples: [{ input: { project: REF, expected_revision: 'a'.repeat(64) } }],
  }, async (inp, ctx) => {
    const L = load(ctx, inp.project); const file = inp.file ?? 'content';
    if (!L.decl.migrations) throw new StudioError('E_UNSUPPORTED', `${inp.project} declares no migrations`);
    const steps = ((await import(pathToFileURL(path.join(L.adapterDir, L.decl.migrations)).href)).migrations ?? {})[file] ?? [];
    const target = L.schemas[file]?.properties?.format_version?.const;
    return transact(L, ctx, { kind: 'migrate', expected: inp.expected_revision, reason: inp.reason ?? `migrate ${file} to ${target}`, build: (cur) => {
      let doc = cur.docs[file]; const from = doc.format_version; const path_ = [];
      while (doc.format_version !== target) { const s = steps.find((x) => x.from === doc.format_version); if (!s) throw new StudioError('E_UNSUPPORTED', `no migration of ${file} from format ${doc.format_version} (to ${target})`); try { doc = s.migrate(doc); } catch (e) { throw new StudioError('E_CHECK_FAILED', `the ${s.from} → ${s.to} migration of ${file} refuses this file: ${e.message}`, { from: s.from, to: s.to }); } path_.push(`${s.from} → ${s.to}`); }
      const docs = { ...cur.docs, [file]: doc }; const after = { ...cur.bytes, [file]: from === target ? cur.bytes[file] : Buffer.from(canonicalJson(doc)) };
      const files = from === target ? [] : [{ file, path: path.relative(L.repo, L.files[file].abs).split(path.sep).join('/'), before_sha256: sha(cur.bytes[file]), after_sha256: sha(after[file]) }];
      return { docs, diff: diffDocs(cur.docs, docs), problems: validateDocs(docs, L.schemas, { gameDir: L.gameDir }), after, files, new_revision: revisionOf(after), migrations: path_ };
    } });
  });

  reg.register({ ...common, id: 'content.history', version: '1.0.0', summary: 'The audit log of a project\'s data: every transaction (apply, revert, migrate) with its reason, revisions, files, changes and outcome, newest last',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, limit: { type: 'integer', minimum: 1, maximum: 1000, 'x-unit': 'entries' } }, ['project']),
    output: { type: 'object', required: ['entries'], properties: { entries: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: REF, limit: 20 }, cli: `gstudio content.history --project ${REF}` }],
  }, (inp, ctx) => {
    const L = load(ctx, inp.project); const f = path.join(L.dir, 'audit.ndjson');
    const entries = fs.existsSync(f) ? fs.readFileSync(f, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)) : [];
    return { entries: entries.slice(-(inp.limit ?? 100)) };
  });
}
