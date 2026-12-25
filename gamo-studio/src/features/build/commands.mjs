// build.* and release.* (Step 26, architecture/RELEASE.md; corrected after the independent review): builds made from a
// clean session copy of a commit, in the Studio home, never in the game's folder or docs/. Each build has a sealed
// manifest of its deterministic inputs (commit, dirty or not, source tree, engine, templates, preset) and hashed
// outputs. A build is verified:
// - by its hashes;
// - by its pack (read, or the check fails; nothing of Studio, no test, no adapter);
// - by its bridges (QA, fixture and dev openers, each with its gate: bridges.mjs);
// - in a browser over local HTTP, desktop and mobile emulation (the engine started, a drawn canvas, frames still
//   running after a settle window, no console or page error in it: browser.mjs).
// A release is planned, verified against its gates (the build's sealed verification with the browser, a clean pack and
// bridges, a passed QA gate of the same clean commit and source tree, the patch version, a passed rollback rehearsal) and,
// after a person deploys it, checked again where it was deployed (release.check-deployed): deploy-web.sh re-exports the
// game in place, so what ships is a different artifact from the one verified, and is verified again. Studio never
// deploys: the root rules' deploy (`./deploy-web.sh <game>`, then commit and push) is run by a person or a session
// authorized for it. Builds of Studio's own reference are never public.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../../core/errors.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { canonicalJSON } from '../../core/canonical.mjs';
import { discover } from '../../workspace/discover.mjs';
import { studioHome, createRun } from '../../workspace/home.mjs';
import { makeSessionCopy, excludePredicate } from '../../workspace/sessioncopy.mjs';
import { readProject } from '../../workspace/godotproject.mjs';
import { engineIdentity } from '../../workspace/engine.mjs';
import { adapterPaths } from '../../workspace/conformance.mjs';
import { forbiddenIn, readPack, parseVersion, nextVersion, hashTree } from './pack.mjs';
import { scanBridges, scanDeployedPage } from './bridges.mjs';
import { browserCheck, browserGate, phoneOrientation } from './browser.mjs';
import { journalLines, appendJournal } from './journal.mjs';
import { expectedDeploy, firstDifference } from './deployed.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const BUILD = { type: 'string', pattern: '^build-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$' };
const QARUN = { type: 'string', pattern: '^qa-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const BUMP = { enum: ['patch', 'minor', 'major'] };
const OWNER_REQUEST = { type: 'string', minLength: 8, maxLength: 500, description: 'where the owner asked for a minor or major version (an issue or comment URL, a Decision id): recorded with the plan' };
const REF = 'gamo-studio-reference-sandbox';
/** Manifest format. 3 (re-review): the bridges judged by the scanner that fails closed (N1), the phone orientation the
 *  browser check holds the game in (N2), what the copy differs from a clean clone (N7), and every journal line chained
 *  (N4). Older manifests are refused by build.verify, release.verify, release.rehearse and release.check-deployed:
 *  format 1 recorded every build clean whatever it held (review F1); format 2 judged bridges with a scanner that failed
 *  open. */
const FORMAT = 3;
const OLDER = { 1: 'which recorded every build clean whatever it held', 2: 'whose bridges were judged by the scanner that failed open (re-review N1)' };
const VERIFY_FILE = /^verify-[0-9]{13,16}\.json$/;
const REHEARSE_RUN = /^rehearse-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$/;
const homeOf = (ctx) => ctx.home ?? studioHome();
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const common = { capability: 'build', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_RUNTIME', 'E_SESSION', 'E_CANCELLED'] };
const writeSealed = (f, v) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, `${JSON.stringify(v, null, 1)}\n`); fs.chmodSync(f, 0o444); };

function projectOf(ctx, project) {
  const repo = ctx.repo ?? REPO_ROOT; const p = discover(repo).projects.find((x) => x.id === project);
  if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${project}`);
  const a = adapterPaths(p, repo);
  // a public game is a top-level folder of the repository with a project.godot (the root rules' definition, the one
  // deploy-web.sh and the site's kept-dirs use); Studio's reference and nested experiments are not. A nested project
  // (momonium/experiments) is deployed by its own tools/deploy.sh to docs/<game>-<folder>/ (root AGENTS.md).
  const top = !p.path.includes('/') && p.kind === 'game';
  const nested = p.kind === 'nested' ? path.join(repo, 'docs', p.path.split('/').join('-')) : null;
  return { p, repo, dir: path.join(repo, p.path), public: top, docs: top ? path.join(repo, 'docs', p.path) : null, nestedDocs: nested, adapter: a };
}
const buildsLog = (ctx, project) => path.join(homeOf(ctx), 'builds', project, 'builds.jsonl');
/** The journal's lines, chained (journal.mjs): a re-appended, edited or moved line refuses the whole journal. */
const journal = (ctx, project) => journalLines(buildsLog(ctx, project));
const record = (ctx, project, event) => appendJournal(buildsLog(ctx, project), event);
/**
 * A build's manifest, as build.export recorded it: the journal holds exactly one manifest line for the build (a line
 * appended later for a changed manifest is refused, review F7) and its hash is the file's. `project` refuses another
 * project's build (E_SCHEMA, review F12); `current` refuses a manifest older than FORMAT.
 */
function readBuild(ctx, build, { project = null, current = false } = {}) {
  const dir = path.join(homeOf(ctx), 'runs', build); const f = path.join(dir, 'artifacts', 'build.json');
  if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no build ${build}`);
  const text = fs.readFileSync(f); let m; try { m = JSON.parse(text); } catch { throw new StudioError('E_CHECK_FAILED', `the manifest of ${build} is not JSON`); }
  if (project && m.project !== project) throw new StudioError('E_SCHEMA', `${build} is a build of ${m.project}, not of ${project}`);
  const recs = journal(ctx, m.project).filter((l) => l.build === build && l.manifest_sha256);
  if (recs.length !== 1) throw new StudioError('E_CHECK_FAILED', recs.length ? `the journal records ${recs.length} manifests for ${build}; build.export records one` : `${build} is not in the journal of builds`);
  if (recs[0].manifest_sha256 !== sha(text)) throw new StudioError('E_CHECK_FAILED', `the manifest of ${build} is not the one build.export recorded`);
  if (current && (m.format_version ?? 1) < FORMAT) throw new StudioError('E_CHECK_FAILED', `${build} has a format ${m.format_version ?? 1} manifest, ${OLDER[m.format_version ?? 1] ?? 'an older one'}: build it again`);
  return { dir, m, manifestSha: recs[0].manifest_sha256 };
}
function outputsDiff(now, recorded) {
  const changed = recorded.filter((x) => !now.some((y) => y.path === x.path && y.sha256 === x.sha256 && y.link === x.link)).map((x) => x.path);
  const extra = now.filter((y) => !recorded.some((x) => x.path === y.path)).map((y) => y.path);
  return { same: !changed.length && !extra.length, changed, extra };
}
const shellOf = (web) => { const f = path.join(web, 'index.html'); return fs.existsSync(f) ? fs.readFileSync(f, 'utf8') : ''; };
/** The page a game folder will ship, for build.inspect: its Web preset's custom shell and head include (the default
 *  shell is inside the export templates; a build scans the page it really exported). */
function presetPage(dir) {
  const f = path.join(dir, 'export_presets.cfg'); if (!fs.existsSync(f)) return '';
  const t = fs.readFileSync(f, 'utf8'); const n = [...t.matchAll(/^\[preset\.(\d+)\]\s*$([\s\S]*?)(?=^\[)/gm)].find((m) => /^platform="Web"/m.test(m[2]))?.[1]; if (n === undefined) return '';
  const opts = new RegExp(`^\\[preset\\.${n}\\.options\\]\\s*$([\\s\\S]*?)(?=^\\[|(?![\\s\\S]))`, 'm').exec(t)?.[1] ?? '';
  const val = (k) => { const m = new RegExp(`^${k.replace(/\//g, '\\/')}="((?:[^"\\\\]|\\\\.)*)"`, 'm').exec(opts); return m ? m[1].replace(/\\(.)/g, '$1') : ''; };
  const shell = val('html/custom_html_shell'); const file = shell ? path.join(dir, shell.replace(/^res:\/\//, '')) : null;
  // the export fills the shell's placeholders: the engine script is index.js, the head include goes where it is asked for
  const head = val('html/head_include'); const text = file && fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
  return text.includes('$GODOT_HEAD_INCLUDE') ? text.split('$GODOT_URL').join('index.js').split('$GODOT_HEAD_INCLUDE').join(head) : `${text.split('$GODOT_URL').join('index.js')}\n${head}`;
}
/** The phone orientation a game declares (project.godot display/window/handheld/orientation). */
const orientationOf = (dir) => { const f = path.join(dir, 'project.godot'); const m = fs.existsSync(f) ? /^window\/handheld\/orientation=(\d+)/m.exec(fs.readFileSync(f, 'utf8')) : null; return phoneOrientation(m ? Number(m[1]) : null); };
const presetOf = (dir, name = 'Web') => { const info = readProject(dir); return info.exports.find((e) => e.name === name) ?? info.exports.find((e) => e.platform === 'Web') ?? info.exports[0] ?? { exclude_filter: '' }; };

/** The last verification of a build, opened: the journal's line, the sealed record it names, its hash and contents. */
function lastVerification(ctx, project, build, manifestSha, dir) {
  const line = journal(ctx, project).filter((l) => l.build === build && l.verify).at(-1);
  if (!line) return { ok: false, detail: 'never verified (build.verify)' };
  if (!VERIFY_FILE.test(String(line.verify))) return { ok: false, detail: `the journal names ${String(line.verify).slice(0, 80)}, which is not a verification record` };
  const f = path.join(dir, 'artifacts', line.verify);
  if (!fs.existsSync(f)) return { ok: false, detail: `${line.verify}: the sealed record is missing` };
  const text = fs.readFileSync(f);
  if (sha(text) !== line.verify_sha256) return { ok: false, detail: `${line.verify}: the record is not the one build.verify sealed` };
  let rec; try { rec = JSON.parse(text); } catch { return { ok: false, detail: `${line.verify}: not JSON` }; }
  if (rec.build !== build || rec.manifest_sha256 !== manifestSha) return { ok: false, detail: `${line.verify}: a verification of another build or manifest` };
  if (!rec.ok) return { ok: false, detail: `${line.verify}: failed (${(rec.checks ?? []).filter((c) => !c.ok).map((c) => c.id).join(', ')})` };
  const b = browserGate(rec.browser);
  return b.ok ? { ok: true, detail: `${line.verify}: passed, with the browser on desktop and mobile` } : { ok: false, detail: `${line.verify}: ${b.why}` };
}
/** The last rehearsal of a build, opened the same way; for a deployed game it must have saved what is deployed now. */
function lastRehearsal(ctx, o, build) {
  const line = journal(ctx, o.p.id).filter((l) => l.build === build && l.rehearse).at(-1);
  if (!line) return { ok: false, detail: 'no rollback rehearsal (release.rehearse)' };
  if (!REHEARSE_RUN.test(String(line.rehearse))) return { ok: false, detail: 'the journal names something that is not a rehearsal run' };
  const f = path.join(homeOf(ctx), 'runs', line.rehearse, 'artifacts', 'rehearse.json');
  if (!fs.existsSync(f)) return { ok: false, detail: `${line.rehearse}: the sealed record is missing` };
  const text = fs.readFileSync(f); if (sha(text) !== line.rehearse_sha256) return { ok: false, detail: `${line.rehearse}: the record is not the one release.rehearse sealed` };
  let rec; try { rec = JSON.parse(text); } catch { return { ok: false, detail: `${line.rehearse}: not JSON` }; }
  if (rec.build !== build || !rec.ok) return { ok: false, detail: `${line.rehearse}: ${rec.build !== build ? 'a rehearsal of another build' : 'it did not restore what was deployed'}` };
  if (o.public) {
    if (rec.current !== 'docs') return { ok: false, detail: `${line.rehearse}: rehearsed over a build, not over docs/${o.p.path}/ as deployed` };
    const now = sha(canonicalJSON(hashTree(o.docs)));
    if (now !== rec.deployed_sha256) return { ok: false, detail: `${line.rehearse}: docs/${o.p.path}/ changed since the rehearsal saved it; rehearse again` };
  }
  return { ok: true, detail: `${line.rehearse}: the rollback restored what was deployed byte for byte` };
}
function deployedVersion(o) {
  const vj = path.join(o.docs, 'version.json'); if (!fs.existsSync(vj)) return { version: null, error: `no docs/${o.p.path}/version.json` };
  let pack; try { pack = JSON.parse(fs.readFileSync(vj, 'utf8')).pack; } catch { return { version: null, error: 'version.json is not JSON' }; }
  if (!/^game-[0-9a-f]{12}\.pck$/.test(String(pack)) || !fs.existsSync(path.join(o.docs, pack))) return { version: null, error: `version.json names ${String(pack).slice(0, 60)}, which is not a deployed pack` };
  const r = readPack(path.join(o.docs, pack)); return { version: r.version, pack, error: r.readable ? (r.version ? null : 'the deployed pack has no application/config/version') : r.error, read: r };
}
/** Is `v` the deployed version `dv` bumped this way? A patch may be any later one: the root rules bump it with each PUSH, and not every push
 *  deploys (Step 28 release QA round 5: Corn stood at 0.1.13 over a deployed 0.1.12, the plan said 0.1.14 and this gate refused it). */
const bumpedFrom = (dv, v, bump) => (bump === 'major' ? v[0] === dv[0] + 1 && v[1] === 0 : bump === 'minor' ? v[0] === dv[0] && v[1] === dv[1] + 1 : v[0] === dv[0] && v[1] === dv[1] && v[2] > dv[2]);
/** The version a release would ship: the build's must be the deployed one bumped (patch unless the owner asked). */
function versionGate(o, m, { bump = 'patch', owner_request: req = null } = {}) {
  const v = parseVersion(m.inputs.game_version);
  if (!v) return { ok: false, detail: `the build's application/config/version ${m.inputs.game_version ?? '(none)'} is not MAJOR.MINOR[.PATCH]` };
  if (!o.public) return { ok: true, detail: `${v.join('.')}: not a public game, nothing deployed to bump from` };
  if (bump !== 'patch' && !req) return { ok: false, detail: `a ${bump} version needs the owner's request (owner_request)` };
  const d = deployedVersion(o); const dv = parseVersion(d.version);
  if (!dv) return { ok: false, detail: `the deployed version cannot be read: ${d.error ?? d.version}` };
  const want = nextVersion(dv, bump);
  return { ok: bumpedFrom(dv, v, bump), detail: { deployed: dv.join('.'), build: v.join('.'), expected: want.join('.'), or: 'a later patch of it (each push bumps the patch, not every push deploys)', bump, ...(req ? { owner_request: req } : {}) } };
}
/** Pack entries Godot rewrites on export (import metadata, remaps, scenes and resources it may convert, scripts it may
 *  compile, uid sidecars): never compared byte for byte with the source. */
const REWRITTEN = /\.(?:import|remap|tscn|tres|gd|gdshader|uid|godot)$|^\.godot\//;
/**
 * The clean session copy of `commit` (what a QA run of that commit judged), in a temporary folder: its tree's SHA-256,
 * and the build's pack compared with it — every pack file Godot ships verbatim (data, text) must be the same bytes as
 * that tree's file (re-review N4: a manifest rewritten "clean" over a pack built from other files no longer passes).
 */
function cleanTree(ctx, o, commit, preset, pack) {
  const t = path.join(homeOf(ctx), 'tmp'); fs.mkdirSync(t, { recursive: true }); const d = fs.mkdtempSync(path.join(t, 'release-tree-'));
  try {
    const c = makeSessionCopy({ repo: o.repo, gamePath: o.p.path, commit, dest: path.join(d, 'copy'), preset });
    const compared = []; const differ = [];
    for (const e of pack.entries) {
      if (REWRITTEN.test(e.path)) continue; const f = path.join(c.copy_dir, e.path);
      if (!path.resolve(f).startsWith(path.resolve(c.copy_dir) + path.sep) || !fs.existsSync(f) || !fs.statSync(f).isFile()) continue;
      compared.push(e.path); if (sha(fs.readFileSync(f)) !== e.sha256) differ.push(e.path);
    }
    return { sha: c.source_tree_sha256, verbatim: { compared: compared.length, differ } };
  } finally { fs.rmSync(d, { recursive: true, force: true }); }
}

export function register(reg) {
  reg.register({ ...common, id: 'build.inspect', version: '1.1.0', summary: 'What building and releasing a project involves: presets, version, engine, adapter, its QA and fixture bridges with their gates, the deploy target and what is deployed now',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT }, ['project']),
    output: { type: 'object', required: ['project', 'public', 'bridges'], properties: { project: { type: 'string' }, public: { type: 'boolean' }, game_version: { type: ['string', 'null'] }, presets: { type: 'array' }, deploy: { type: ['object', 'null'] }, adapter: { type: 'boolean' }, bridges: { type: 'object' }, engine: { type: 'object' } } },
    examples: [{ input: { project: REF }, cli: `gstudio build.inspect --project ${REF}` }],
  }, (inp, ctx) => {
    const o = projectOf(ctx, inp.project); const info = readProject(o.dir);
    const deployedAt = (d) => (d && fs.existsSync(d) ? { dir: path.relative(o.repo, d), files: fs.readdirSync(d).length, version_json: fs.existsSync(path.join(d, 'version.json')) ? JSON.parse(fs.readFileSync(path.join(d, 'version.json'), 'utf8')) : null } : null);
    const bridges = scanBridges(o.dir, { project: inp.project, excluded: excludePredicate(presetOf(o.dir).exclude_filter), shell: presetPage(o.dir) });
    const parent = o.p.path.split('/')[0];
    const deploy = o.public ? { how: `./deploy-web.sh ${o.p.path} (the root rules), then commit and push main`, target: `docs/${o.p.path}/`, public_url: `https://7bvcxz.github.io/gamo/${o.p.path}/index.html`, deployed: deployedAt(o.docs) }
      : o.nestedDocs ? { how: `${o.p.path}/tools/deploy.sh (its own script; deploy-web.sh deploys only top-level games)`, target: `${path.relative(o.repo, o.nestedDocs)}/`, catalogue: false, deployed: deployedAt(o.nestedDocs) } : null;
    return { project: inp.project, path: o.p.path, public: o.public, game_version: info.version, phone_orientation: orientationOf(o.dir), presets: info.exports, adapter: fs.existsSync(o.adapter.manifest ?? ''), bridges, deploy,
      why_not_public: o.public ? null : o.nestedDocs ? `a nested project of ${parent}: never in the public game catalogue; deployed by its own script, not by deploy-web.sh${deploy.deployed ? '' : ' (not deployed now)'}` : 'Studio\'s own project: never deployed, never in the public game catalogue',
      engine: (() => { try { const e = engineIdentity(); return { version: e.version, templates: e.templates }; } catch { return { version: null }; } })() };
  });

  reg.register({ ...common, id: 'build.export', version: '1.1.0', stateful: true, summary: 'Export a project from a clean session copy of a commit into a build in the Studio home: inputs (dirty or not), hashed outputs, pack and bridges in a sealed manifest',
    side_effect: 'capture', timeout_ms: 1800000, cancellable: true, idempotent: false,
    input: obj({ project: PROJECT, commit: { type: 'string', pattern: '^[A-Za-z0-9_./^~-]{1,80}$', description: 'default HEAD' }, include_dirty: { type: 'boolean', description: 'default false: a clean commit, as a clean clone would build it; true copies uncommitted changes and the build is recorded dirty (never releasable)' }, preset: { type: 'string', pattern: '^[A-Za-z0-9 _-]{1,40}$', description: 'default Web' }, label: { type: 'string', maxLength: 120 } }, ['project']),
    output: { type: 'object', required: ['build', 'manifest'], properties: { build: { type: 'string' }, manifest: { type: 'object' }, pck_sha256: { type: ['string', 'null'] }, ok: { type: 'boolean' } } },
    examples: [{ input: { project: REF }, cli: `gstudio build.export --project ${REF}` }],
  }, async (inp, ctx) => {
    if (!ctx.sessions?.exportWeb) throw new StudioError('E_SESSION', 'an export runs through the gateway: gstudio daemon.start');
    const o = projectOf(ctx, inp.project); const commit = inp.commit ?? 'HEAD'; const preset = inp.preset ?? 'Web';
    const run = createRun({ kind: 'build', home: homeOf(ctx), repo: o.repo, meta: { project: inp.project, commit, preset } });
    const copy = path.join(run.dir, 'copy');
    let c; try { c = makeSessionCopy({ repo: o.repo, gamePath: o.p.path, commit, dest: copy, includeDirty: inp.include_dirty === true, preset }); } catch (e) { throw new StudioError('E_RUNTIME', `the copy of ${o.p.path} at ${commit} failed: ${String(e.message).split('\n')[0]}`); }
    // dirty is what the copy holds, not what was asked: a patch or an untracked file copied (the copy's own record)
    const d = c.source?.dirty ?? null; const dirty = !!(d && (d.patch_bytes > 0 || (d.untracked ?? []).length > 0));
    // what a clean clone would have and the copy does not (links, submodules, export attributes): named, and the build
    // is refused (re-review N7)
    const differs = c.differs_from_clone ?? { links: [], submodules: [], attributes: [] }; const copyOk = !differs.links.length && !differs.submodules.length && !differs.attributes.length;
    const imp = await ctx.sessions.importScratch(run, copy, { signal: ctx.signal }); if (!imp.ok) throw new StudioError('E_RUNTIME', `the import failed: ${imp.first_error ?? `exit ${imp.exit_code}`}`);
    const web = path.join(run.dir, 'artifacts', 'web');
    const t0 = Date.now(); const ex = await ctx.sessions.exportWeb(run, copy, web, { preset, signal: ctx.signal }); const ms = Date.now() - t0;
    if (!ex.ok) throw new StudioError(ex.templates && !ex.templates.ok ? 'E_UNSUPPORTED' : 'E_RUNTIME', `the export failed: ${ex.first_error ?? `exit ${ex.exit_code}`}`);
    const pk = ex.pck ? readPack(ex.pck) : { readable: false, error: 'the export wrote no pack', entries: [], entries_sha256: null };
    const forbidden = forbiddenIn(pk.entries.map((e) => e.path));
    let engine = {}; try { const e = engineIdentity(); engine = { version: e.version, binary_sha256: e.binary_sha256, templates: e.templates }; } catch {}
    const info = readProject(copy);
    const manifest = { format: 'gamo-build', format_version: FORMAT, build: run.id, project: inp.project, path: o.p.path, label: inp.label ?? null,
      inputs: { commit: c.source?.commit ?? commit, dirty, dirty_detail: dirty ? d : null, include_dirty: inp.include_dirty === true, source_tree_sha256: c.source_tree_sha256, engine, preset, game_version: info.version,
        phone_orientation: orientationOf(copy), copy: { method: 'git archive', skipped: c.skipped ?? [], differs_from_clone: differs, ok: copyOk } },
      outputs: hashTree(web), pack: { files: pk.entries.length, readable: pk.readable, error: pk.error, sha256: ex.pck && fs.existsSync(ex.pck) ? sha(fs.readFileSync(ex.pck)) : null, entries_sha256: pk.entries_sha256, forbidden },
      bridges: scanBridges(copy, { project: inp.project, shell: shellOf(web) }),
      public: o.public, export_ms: ms, built: new Date().toISOString(), host: os.hostname() };
    const mf = path.join(run.dir, 'artifacts', 'build.json'); writeSealed(mf, manifest);
    record(ctx, inp.project, { build: run.id, manifest_sha256: sha(fs.readFileSync(mf)), at: manifest.built });
    fs.rmSync(copy, { recursive: true, force: true });
    return { build: run.id, ok: pk.readable && forbidden.length === 0 && copyOk, manifest, pck_sha256: manifest.pack.sha256 };
  });

  reg.register({ ...common, id: 'build.verify', version: '1.1.0', stateful: true, summary: 'Verify a build: outputs, a readable pack with nothing of Studio, gated bridges, and Chromium on desktop and mobile (engine started, drawn, still running, no error); sealed',
    side_effect: 'capture', timeout_ms: 600000, cancellable: true, idempotent: true, input: obj({ project: PROJECT, build: BUILD, browser: { type: 'boolean', description: 'default true; false skips Chromium, and such a verification never counts toward a release' } }, ['project', 'build']),
    output: { type: 'object', required: ['ok', 'checks'], properties: { ok: { type: 'boolean' }, full: { type: 'boolean' }, checks: { type: 'array' }, browser: { type: ['object', 'null'] } } },
    examples: [{ input: { project: REF, build: 'build-20261216T000000000Z-abcdef' } }],
  }, async (inp, ctx) => {
    const { dir, m, manifestSha } = readBuild(ctx, inp.build, { project: inp.project, current: true });
    const web = path.join(dir, 'artifacts', 'web'); const checks = [];
    const od = outputsDiff(hashTree(web), m.outputs);
    checks.push({ id: 'hashes', ok: od.same, detail: od.same ? `${m.outputs.length} files as built` : { changed: od.changed, extra: od.extra } });
    checks.push({ id: 'pack', ok: m.pack.readable === true && m.pack.forbidden.length === 0, detail: !m.pack.readable ? `the pack could not be read: ${m.pack.error}` : m.pack.forbidden.length ? `the pack holds ${m.pack.forbidden.slice(0, 5).join(', ')}` : `${m.pack.files} files, nothing of Studio, no test, no adapter` });
    checks.push({ id: 'bridges', ok: m.bridges.ok === true, detail: m.bridges.summary });
    checks.push({ id: 'version', ok: !!parseVersion(m.inputs.game_version), detail: m.inputs.game_version ?? 'no application/config/version' });
    const cp = m.inputs.copy; const cd = cp?.differs_from_clone ?? {};
    checks.push({ id: 'source', ok: cp?.ok === true, detail: cp?.ok ? 'the session copy holds what a clean clone holds (no link, submodule or export attribute)' : { links: cd.links, submodules: cd.submodules, attributes: cd.attributes } });
    let browser = null;
    if (inp.browser !== false) { browser = await browserCheck(web, path.join(dir, 'artifacts'), { orientation: m.inputs.phone_orientation ?? 'portrait', ...(ctx.testHooks?.browser ?? {}) }); checks.push({ id: 'browser', ok: browser.status === 'passed', detail: browser.status === 'unsupported' ? browser.reason : browser.viewports.map((v) => `${v.viewport}${v.orientation ? ` (${v.orientation})` : ''}: ${v.ok ? `engine started, drawn (${v.colours} colours, ${v.ms_to_draw} ms), still running (the canvas changed ${v.running_by === 'input' ? 'after the poke' : 'in the second half of the window'}), no error in ${v.settle_ms} ms` : v.reasons.join('; ')}`).join('; ') }); }
    const ok = checks.every((c) => c.ok); const rec = { format: 'gamo-build-verify', build: inp.build, manifest_sha256: manifestSha, ok, full: browser !== null, checks, browser, verified: new Date().toISOString() };
    const f = path.join(dir, 'artifacts', `verify-${Date.now()}.json`); writeSealed(f, rec);
    record(ctx, inp.project, { build: inp.build, verify: path.basename(f), verify_sha256: sha(fs.readFileSync(f)), ok, full: rec.full, at: rec.verified });
    return { ok, full: rec.full, checks, browser };
  });

  reg.register({ ...common, id: 'build.compare', version: '1.0.0', summary: 'Compare two builds: the same inputs should give the same outputs; every differing file is named (reproducibility and its limits here)',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, a: BUILD, b: BUILD }, ['project', 'a', 'b']),
    output: { type: 'object', required: ['same_inputs', 'same_outputs'], properties: { same_inputs: { type: 'boolean' }, same_outputs: { type: 'boolean' }, differing: { type: 'array' } } },
    examples: [{ input: { project: REF, a: 'build-20261216T000000000Z-abcdef', b: 'build-20261216T000001000Z-abcdef' } }],
  }, (inp, ctx) => {
    const A = readBuild(ctx, inp.a, { project: inp.project }).m; const B = readBuild(ctx, inp.b, { project: inp.project }).m;
    const sameInputs = canonicalJSON(A.inputs) === canonicalJSON(B.inputs);
    const paths = [...new Set([...A.outputs, ...B.outputs].map((x) => x.path))].sort();
    const differing = paths.filter((p) => A.outputs.find((x) => x.path === p)?.sha256 !== B.outputs.find((x) => x.path === p)?.sha256);
    return { same_inputs: sameInputs, same_outputs: differing.length === 0, differing, inputs: { a: A.inputs, b: B.inputs } };
  });

  reg.register({ ...common, id: 'build.matrix', version: '1.1.0', summary: 'The compatibility matrix of every game and nested project: engine, Web preset and threads, templates, adapter, public or not, how it is deployed and whether it is now',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, input: obj(), output: { type: 'object', required: ['engine', 'projects'], properties: { engine: { type: 'object' }, projects: { type: 'array' } } }, examples: [{ input: {} }],
  }, (_inp, ctx) => {
    const repo = ctx.repo ?? REPO_ROOT; let engine = {}; try { const e = engineIdentity(); engine = { version: e.version, templates: e.templates }; } catch {}
    const projects = discover(repo).projects.filter((p) => ['game', 'studio', 'nested'].includes(p.kind)).map((p) => {
      const dir = path.join(repo, p.path); const info = readProject(dir); const pg = fs.existsSync(path.join(dir, 'project.godot')) ? fs.readFileSync(path.join(dir, 'project.godot'), 'utf8') : '';
      const feat = /config\/features=PackedStringArray\(([^)]*)\)/.exec(pg)?.[1]?.match(/"([0-9]+\.[0-9]+)"/)?.[1] ?? null;
      const presets = fs.existsSync(path.join(dir, 'export_presets.cfg')) ? fs.readFileSync(path.join(dir, 'export_presets.cfg'), 'utf8') : '';
      const web = info.exports.find((x) => x.platform === 'Web');
      const top = !p.path.includes('/') && p.kind === 'game'; const docs = top ? path.join(repo, 'docs', p.path) : p.kind === 'nested' ? path.join(repo, 'docs', p.path.split('/').join('-')) : null;
      return { project: p.id, path: p.path, kind: p.kind, engine_feature: feat, local_engine_matches: !!(feat && engine.version?.startsWith(feat)), web_preset: !!web, thread_support: /variant\/thread_support=true/.test(presets), game_version: info.version,
        adapter: fs.existsSync(adapterPaths(p, repo).manifest ?? ''), public: top, deployed_by: top ? 'deploy-web.sh' : p.kind === 'nested' ? `${p.path}/tools/deploy.sh` : null, deployed: !!(docs && fs.existsSync(docs)), docs: docs ? path.relative(repo, docs) : null };
    });
    return { engine, projects, templates_present: Object.values(engine.templates ?? {}).every(Boolean) };
  });

  reg.register({ ...common, id: 'release.plan', version: '1.1.0', summary: 'What releasing would take: the version policy (patch +0.0.1; minor or major only with the owner\'s recorded request), the gates, the rollback, the deploy and its check',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, build: BUILD, bump: BUMP, owner_request: OWNER_REQUEST, owner_asked: { type: 'boolean', description: 'not a record: minor and major need owner_request (where the owner asked)' } }, ['project']),
    output: { type: 'object', required: ['releasable'], properties: { releasable: { type: 'boolean' }, version: { type: 'object' }, gates: { type: 'array' }, deploy: { type: ['object', 'null'] }, rollback: { type: ['object', 'null'] }, qa_gate: { type: 'object' } } },
    examples: [{ input: { project: REF } }],
  }, async (inp, ctx) => {
    const o = projectOf(ctx, inp.project); const info = readProject(o.dir); const bump = inp.bump ?? 'patch';
    if (bump !== 'patch' && !inp.owner_request) throw new StudioError('E_SCHEMA', `a ${bump} version change needs the owner's explicit request, recorded: name where the owner asked (owner_request)${inp.owner_asked ? '; owner_asked alone is not a record' : ''} (the root rules: patch +0.0.1 otherwise)`);
    const now = parseVersion(info.version); const deployed = o.public && now ? parseVersion(deployedVersion(o).version) : null;
    // the source may be ahead of what is deployed already (pushed, not deployed): that version can go out as it is
    const ahead = !!deployed && bumpedFrom(deployed, now, bump); const next = !now ? null : ahead ? now.join('.') : nextVersion(deployed ?? now, bump).join('.');
    // a source that stands above what this bump gives (a minor above, for a patch) is not brought down to it: no version is lowered, and what stands there was somebody's to ask for
    const above = !!deployed && !!now && !ahead && (() => { const n = parseVersion(next); const i = [0, 1, 2].find((k) => now[k] !== n[k]); return i !== undefined && now[i] > n[i]; })();
    const qd = await ctx.invoke('qa.discover', { project: inp.project });
    const qa_gate = qd.ok ? { declared: true } : { declared: false, why: `${qd.error.code}: ${qd.error.message}`.slice(0, 300) };
    const why = !o.public ? 'Studio\'s reference and nested projects are never released to the public catalogue'
      : !now ? `application/config/version ${info.version === null ? 'is not set' : `${info.version} is not MAJOR.MINOR[.PATCH]`}: the patch policy has nothing to bump`
      : above ? `application/config/version ${info.version} stands above ${next}, the ${bump} bump of the deployed ${deployed.join('.')}: a version is not lowered, and a minor or major one needs the owner's recorded request (bump, owner_request)` : null;
    const gates = [
      { id: 'build-verified', how: 'build.verify of the build: hashes, pack, bridges, version, Chromium desktop and mobile (a verification with browser:false does not count)' },
      { id: 'pack-clean', how: 'the pack read, nothing of Studio, no test, no adapter' },
      { id: 'bridges', how: 'every QA, fixture and dev opener gated, and the game\'s own release rules on its constants met' },
      { id: 'qa-gate', how: `qa.run on the build's commit: every required check of the gate ran and passed${qa_gate.declared ? '' : ` — this project declares no QA gate yet, so its releases are blocked here (${qa_gate.why})`}` },
      { id: 'same-commit', how: 'that QA run judged the build\'s commit, clean, and the build is not dirty' },
      { id: 'same-source', how: 'the build\'s source tree is the clean tree of the QA run\'s commit' },
      { id: 'version', how: above ? why : now ? `application/config/version ${ahead ? `${info.version}, above the deployed ${deployed.join('.')}` : `${info.version} → ${next}`} (${bump}): the build carries the deployed version bumped` : why ?? 'no version' },
      { id: 'rollback', how: `release.rehearse of the build: docs/${o.p.path}/ as deployed now saved, hashed and restored byte for byte` },
    ];
    return { releasable: !why, why_not: why, version: { now: info.version, deployed: deployed ? deployed.join('.') : null, next, bump, ...(inp.owner_request ? { owner_request: inp.owner_request } : {}) }, gates, qa_gate,
      deploy: o.public ? { by: 'a person, or a session the owner authorized; Studio does not deploy',
        steps: [above ? `settle the version first: ${why}` : ahead ? `application/config/version is ${info.version} already, above the deployed ${deployed.join('.')}: it can go out as it is (a push that changes the game bumps the patch again)` : `bump application/config/version to ${next ?? '(set a version first)'} and commit it`, 'build.export that commit (clean)', 'build.verify the build (with the browser)', 'qa.run on that commit', `release.rehearse (docs/${o.p.path}/ as deployed now)`, 'release.verify {build, qa_run}',
          `./deploy-web.sh ${o.p.path}: it re-exports the game in place, so what it writes is a new artifact, not the verified build`, 'release.check-deployed {build}: the deployed pack holds the verified build\'s files byte for byte and its version, and the deployed page runs in Chromium',
          'commit the game and docs/ paths, push main', `check https://7bvcxz.github.io/gamo/${o.p.path}/index.html loads the new pack`] } : null,
      rollback: o.public ? { what: `docs/${o.p.path}/ as deployed now, hashed (release.rehearse); the shared docs/engine/ is content-addressed and not part of it`, restore: 'git revert of the release commit, or the rollback artifact copied back' } : null };
  });

  reg.register({ ...common, id: 'release.verify', version: '1.2.0', stateful: true, summary: 'Is a build releasable? Sealed verification (with the browser), clean pack, gated bridges, QA gate of the same clean commit and tree, version, rollback; the verdict is journalled',
    side_effect: 'capture', timeout_ms: 120000, cancellable: false, idempotent: true, input: obj({ project: PROJECT, build: BUILD, qa_run: QARUN, bump: BUMP, owner_request: OWNER_REQUEST }, ['project', 'build']),
    output: { type: 'object', required: ['ready', 'gates'], properties: { ready: { type: 'boolean' }, gates_ok: { type: 'boolean' }, gates: { type: 'array' }, blocked_by: { type: 'array' }, why: { type: 'string' } } },
    examples: [{ input: { project: REF, build: 'build-20261216T000000000Z-abcdef', qa_run: 'qa-20261216t000000-abcdef' } }],
  }, async (inp, ctx) => {
    const o = projectOf(ctx, inp.project); const { dir, m, manifestSha } = readBuild(ctx, inp.build, { project: inp.project, current: true }); const gates = [];
    const od = outputsDiff(hashTree(path.join(dir, 'artifacts', 'web')), m.outputs);
    gates.push({ id: 'outputs', ok: od.same, detail: od.same ? `${m.outputs.length} files as built` : { changed: od.changed, extra: od.extra } });
    gates.push({ id: 'build-verified', ...lastVerification(ctx, inp.project, inp.build, manifestSha, dir) });
    gates.push({ id: 'pack-clean', ok: m.pack.readable === true && m.pack.forbidden.length === 0, detail: !m.pack.readable ? `the pack could not be read: ${m.pack.error}` : m.pack.forbidden.length ? m.pack.forbidden.slice(0, 5) : 'nothing of Studio, no test, no adapter' });
    gates.push({ id: 'bridges', ok: m.bridges.ok === true, detail: m.bridges.summary });
    if (!inp.qa_run) gates.push({ id: 'qa-gate', ok: false, detail: 'no QA run named (qa_run): a release needs a passed gate of its commit' });
    else {
      const r = await ctx.invoke('qa.report', { project: inp.project, run: inp.qa_run });
      if (!r.ok) gates.push({ id: 'qa-gate', ok: false, detail: `${r.error.code}: ${r.error.message}` });
      else {
        const rep = r.result.report; const qc = rep.build?.commit ?? null; const sameCommit = qc && m.inputs.commit ? qc === m.inputs.commit : null;
        const failed = rep.results.filter((x) => x.selected !== false && x.required !== false && x.status !== 'passed').map((x) => `${x.key}: ${x.status}`);   // the checks the run selected
        const left = rep.left_out ?? null; const passed = rep.gate?.status === 'passed' && !failed.length;
        gates.push({ id: 'qa-gate', ok: passed && left !== null && left.length === 0, detail: !passed ? `${inp.qa_run} ${rep.gate?.status}: ${failed.slice(0, 5).join('; ')}` : left === null ? `${inp.qa_run} does not say what it left out (made before Studio asked): run the gate again` : left.length ? `${inp.qa_run} passed what it ran and left out ${left.length} required checks: ${left.slice(0, 5).join(', ')}${left.length > 5 ? ', …' : ''}` : `${inp.qa_run} passed${rep.uncovered?.length ? ` (no check covers ${rep.uncovered.join(', ')})` : ''}` });
        // the gate judged the commit the build was made from, clean (a gate run on uncommitted files is not release-eligible)
        gates.push({ id: 'same-commit', ok: sameCommit === true && rep.build?.release_eligible === true && m.inputs.dirty === false, detail: { build: m.inputs.commit, qa: qc, qa_release_eligible: rep.build?.release_eligible ?? null, ...(rep.build?.not_eligible ? { qa_not_eligible: rep.build.not_eligible } : {}), build_dirty: m.inputs.dirty } });
        // and the bytes the build was made from are that commit's clean tree, as the QA run's copies were
        let want = null; let err = null; const pack = readPack(path.join(dir, 'artifacts', 'web', 'index.pck'));
        if (qc) { try { want = cleanTree(ctx, o, qc, m.inputs.preset, pack); } catch (e) { err = String(e.message).split('\n')[0]; } }
        gates.push({ id: 'same-source', ok: !!want && want.sha === m.inputs.source_tree_sha256 && pack.readable && want.verbatim.differ.length === 0,
          detail: { build: m.inputs.source_tree_sha256, qa_commit_clean_tree: want?.sha ?? null, pack_files_as_in_that_tree: want?.verbatim ?? null, ...(pack.readable ? {} : { pack: pack.error }), ...(err ? { error: err } : {}) } });
      }
    }
    gates.push({ id: 'version', ...versionGate(o, m, inp) });
    gates.push({ id: 'rollback', ...lastRehearsal(ctx, o, inp.build) });
    // a failing quality gate blocks the release (E_CHECK_FAILED); a project that is not public passes its gates and is
    // still not released — Studio's reference is never public
    const failing = gates.filter((g) => !g.ok);
    // the verdict is journalled: release.check-deployed accepts only a build whose last verdict passed (re-review N5)
    record(ctx, inp.project, { build: inp.build, release_verify: failing.length === 0, failing: failing.map((g) => g.id), qa_run: inp.qa_run ?? null, of_manifest: manifestSha, at: new Date().toISOString() });
    if (failing.length) throw new StudioError('E_CHECK_FAILED', `not releasable: ${failing.map((g) => g.id).join(', ')}`, { gates });
    return { ready: m.public === true, gates_ok: true, gates, ...(m.public ? { next: 'a person or an authorized session runs ./deploy-web.sh, then release.check-deployed' } : { blocked_by: ['public'], why: 'every gate passed, and the project is not public: Studio\'s reference is never released' }) };
  });

  reg.register({ ...common, id: 'release.rehearse', version: '1.1.0', stateful: true, summary: 'A rollback artifact and its restore, rehearsed in an isolated copy: what is deployed saved and hashed, the candidate put in place, restored and proven identical',
    side_effect: 'capture', timeout_ms: 600000, cancellable: true, idempotent: false, input: obj({ project: PROJECT, build: BUILD, current: { ...BUILD, description: 'for a project that is not deployed (the reference): the build that stands for what is deployed now' } }, ['project', 'build']),
    output: { type: 'object', required: ['ok', 'rollback'], properties: { ok: { type: 'boolean' }, rollback: { type: 'object' }, steps: { type: 'array' } } },
    examples: [{ input: { project: REF, build: 'build-20261216T000001000Z-abcdef', current: 'build-20261216T000000000Z-abcdef' } }],
  }, (inp, ctx) => {
    const o = projectOf(ctx, inp.project); const cand = readBuild(ctx, inp.build, { project: inp.project, current: true });
    const from = inp.current ? path.join(readBuild(ctx, inp.current, { project: inp.project }).dir, 'artifacts', 'web') : o.docs;
    if (!from || !fs.existsSync(from)) throw new StudioError('E_PATH', 'nothing deployed to stand for: name current (a build)');
    const run = createRun({ kind: 'rehearse', home: homeOf(ctx), repo: o.repo, meta: { project: inp.project, build: inp.build, current: inp.current ?? 'docs' }, templates: false });
    const site = path.join(run.dir, 'artifacts', 'deployed'); const saved = path.join(run.dir, 'artifacts', 'rollback');
    const copyTree = (a, b) => { fs.mkdirSync(b, { recursive: true }); fs.cpSync(a, b, { recursive: true, dereference: false, verbatimSymlinks: true }); };
    const same = (a, b) => canonicalJSON(a) === canonicalJSON(b); const steps = [];
    const candWeb = path.join(cand.dir, 'artifacts', 'web');
    copyTree(from, site); const before = hashTree(site); steps.push({ step: 'the deployed files, as they are', files: before.length, links: before.filter((x) => x.link).length });
    copyTree(site, saved); const rbFile = path.join(run.dir, 'artifacts', 'rollback.json'); writeSealed(rbFile, { files: hashTree(saved) });
    const sealed = JSON.parse(fs.readFileSync(rbFile, 'utf8')).files;
    steps.push({ step: 'rollback artifact saved and hashed', same: same(sealed, before) });
    fs.rmSync(site, { recursive: true, force: true }); copyTree(candWeb, site); const during = outputsDiff(hashTree(site), cand.m.outputs);
    steps.push({ step: 'the candidate in place, as built', as_built: during.same, ...(during.same ? {} : { changed: during.changed, extra: during.extra }), differs: !same(hashTree(site), before) });
    fs.rmSync(site, { recursive: true, force: true }); copyTree(saved, site);
    ctx.testHooks?.rehearseRestored?.(site);   // tests only: damage the restore to prove the comparison is real
    const after = hashTree(site); const restored = same(after, sealed);
    steps.push({ step: 'rolled back from the artifact', identical: restored });
    const ok = restored && steps[1].same && during.same;
    const rec = { format: 'gamo-rehearse', project: inp.project, build: inp.build, current: inp.current ?? 'docs', deployed_sha256: sha(canonicalJSON(before)), ok, steps, rehearsed: new Date().toISOString(),
      not_rehearsed: 'deploy-web.sh itself: its hashed names, the previous build it keeps, version.json and the shared docs/engine/ (release.check-deployed checks what it wrote)' };
    const rf = path.join(run.dir, 'artifacts', 'rehearse.json'); writeSealed(rf, rec);
    record(ctx, inp.project, { build: inp.build, rehearse: run.id, rehearse_sha256: sha(fs.readFileSync(rf)), ok, at: rec.rehearsed });
    return { ok, rollback: { run: run.id, files: sealed.length, restored_identical: restored }, steps, docs_written: false };
  });

  reg.register({ ...common, id: 'release.check-deployed', version: '1.1.0', summary: 'After deploy-web.sh: is docs/<game>/ the release-verified build? Pack, version, the page, runner, loader and engine it made, other pages scanned for bridges, Chromium; else E_CHECK_FAILED',
    side_effect: 'read', timeout_ms: 600000, cancellable: false, idempotent: true, input: obj({ project: PROJECT, build: BUILD, browser: { type: 'boolean', description: 'default true: open the deployed game-<hash>.html from docs/ over local HTTP, desktop and mobile' } }, ['project', 'build']),
    output: { type: 'object', required: ['ok', 'checks'], properties: { ok: { type: 'boolean' }, checks: { type: 'array' }, deployed: { type: 'object' } } },
    examples: [{ input: { project: 'windup', build: 'build-20261216T000000000Z-abcdef' } }],
  }, async (inp, ctx) => {
    const o = projectOf(ctx, inp.project);
    if (!o.public) throw new StudioError('E_UNSUPPORTED', `${inp.project} is not a public game: deploy-web.sh does not deploy it`);
    const { dir, m, manifestSha } = readBuild(ctx, inp.build, { project: inp.project, current: true });
    const d = deployedVersion(o); if (!d.read) throw new StudioError('E_PATH', `nothing deployed to check: ${d.error}`);
    const web = path.join(dir, 'artifacts', 'web'); const mine = readPack(path.join(web, 'index.pck')); const dep = d.read; const checks = [];
    // the build must be the one release.verify let through, last (re-review N5): a deploy of a blocked build is not checked as a release
    const verdict = journal(ctx, inp.project).filter((l) => l.build === inp.build && l.release_verify !== undefined).at(-1);
    checks.push({ id: 'release-verified', ok: verdict?.release_verify === true && verdict.of_manifest === manifestSha,
      detail: !verdict ? 'release.verify never ran on this build: a deploy is checked only for a build it let through' : verdict.release_verify !== true ? `the last release.verify of this build blocked it (${(verdict.failing ?? []).join(', ')})` : verdict.of_manifest !== manifestSha ? 'release.verify judged another manifest of this build' : `release.verify passed (${verdict.at}${verdict.qa_run ? `, ${verdict.qa_run}` : ''})` });
    const key = (e) => `${e.path} ${e.sha256}`; const a = mine.entries.map(key); const b = dep.entries.map(key);
    const onlyBuild = mine.entries.filter((e) => !dep.entries.some((x) => x.path === e.path)).map((e) => e.path);
    const onlyDep = dep.entries.filter((e) => !mine.entries.some((x) => x.path === e.path)).map((e) => e.path);
    const differ = mine.entries.filter((e) => dep.entries.some((x) => x.path === e.path && x.sha256 !== e.sha256)).map((e) => e.path);
    checks.push({ id: 'pack-files', ok: mine.readable && dep.readable && JSON.stringify(a) === JSON.stringify(b), detail: mine.readable && dep.readable ? (JSON.stringify(a) === JSON.stringify(b) ? `${a.length} files, byte for byte and in order, as the verified build` : { differ, only_in_build: onlyBuild, only_deployed: onlyDep, order_only: !differ.length && !onlyBuild.length && !onlyDep.length }) : `a pack could not be read: ${mine.error ?? dep.error}` });
    checks.push({ id: 'version', ok: !!dep.version && dep.version === m.inputs.game_version, detail: { deployed: dep.version, build: m.inputs.game_version } });
    // the pages deploy-web.sh made, rebuilt from the verified build with its own edits and compared byte for byte (re-review N3)
    const t = path.join(homeOf(ctx), 'tmp'); fs.mkdirSync(t, { recursive: true }); const tmp = fs.mkdtempSync(path.join(t, 'deployed-'));
    const docs = o.docs; const deployedFile = (f) => (fs.existsSync(path.join(docs, f)) ? fs.readFileSync(path.join(docs, f)) : null);
    let exp; try { exp = expectedDeploy({ repo: o.repo, game: o.p.path, web, packName: d.pack, packSize: fs.statSync(path.join(docs, d.pack)).size, tmp }); } finally { fs.rmSync(tmp, { recursive: true, force: true }); }
    const same = (name, want) => { const got = deployedFile(name); return got && want && got.equals(want) ? null : { file: name, ...(got ? firstDifference(String(want ?? ''), String(got)) ?? { bytes: 'differ' } : { missing: true }) }; };
    if (exp.error) for (const id of ['page', 'runner', 'loader', 'files', 'engine']) checks.push({ id, ok: false, detail: `the deploy cannot be rebuilt from the verified build: ${exp.error}` });
    else {
      const pg = same(exp.page, exp.files[exp.page]); checks.push({ id: 'page', ok: !pg, detail: pg ?? `${exp.page}: the verified build's index.html with deploy-web.sh's edits, byte for byte` });
      const rn = same(exp.runner, exp.files[exp.runner]); checks.push({ id: 'runner', ok: !rn, detail: rn ?? `${exp.runner}: deploy-web.sh's runner over that page, byte for byte` });
      const ld = ['index.html', 'version.json'].map((f) => same(f, exp.files[f])).filter(Boolean); checks.push({ id: 'loader', ok: !ld.length, detail: ld.length ? ld : 'index.html and version.json as deploy-web.sh writes them for this pack' });
      const side = Object.keys(exp.files).filter((f) => ![exp.page, exp.runner, 'index.html', 'version.json'].includes(f)); const fd = side.map((f) => same(f, exp.files[f])).filter(Boolean);
      checks.push({ id: 'files', ok: !fd.length, detail: fd.length ? fd : `${side.join(', ') || 'nothing else'} as exported` });
      const eng = Object.entries(exp.engine.parts).map(([part, want]) => { const f = path.join(o.repo, 'docs', 'engine', `${exp.engine.base}.${part}`); return fs.existsSync(f) && fs.readFileSync(f).equals(want) ? null : `docs/engine/${exp.engine.base}.${part}`; }).filter(Boolean);
      checks.push({ id: 'engine', ok: !eng.length, detail: eng.length ? { differ_or_missing: eng } : `docs/engine/${exp.engine.base}.* are the verified build's engine` });
    }
    // every page in the deployed folder scanned for bridges: the game page as the build's page was; every other page (not
    // made by this deploy, the previous build deploy-web.sh keeps among them: it is listed, not judged as this release) for
    // a bridge's global it names
    const globals = { globals: m.bridges.globals_read ?? [], bridgeGlobals: m.bridges.bridge_globals ?? [] };
    const kept = []; const scans = [];
    for (const f of fs.readdirSync(docs).sort()) {
      if (!fs.statSync(path.join(docs, f)).isFile() || !/\.(?:html?|m?js)$/.test(f)) continue;
      if (/^game-[0-9a-f]{12}\.html$/.test(f) && f !== d.pack.replace(/\.pck$/, '.html')) kept.push(f);
      if (f === (exp.runner ?? 'runner-v2.html') || f === 'index.html') continue;   // the root rules' runner and loader: compared above
      scans.push({ file: f, ...scanDeployedPage(fs.readFileSync(path.join(docs, f), 'utf8'), { project: inp.project, name: f, role: f === d.pack.replace(/\.pck$/, '.html') ? 'shell' : 'other', ...globals }) });
    }
    const bad = scans.filter((x) => !x.ok);
    checks.push({ id: 'bridges', ok: !bad.length, detail: bad.length ? bad.map((x) => `${x.file}: ${x.summary}`).join('; ') : { scanned: scans.map((x) => x.file), kept_previous_build: kept } });
    if (inp.browser !== false) {
      const page = `${o.p.path}/${d.pack.replace(/\.pck$/, '.html')}`;
      const br = fs.existsSync(path.join(o.repo, 'docs', page)) ? await browserCheck(path.join(o.repo, 'docs'), null, { page, orientation: m.inputs.phone_orientation ?? 'portrait', ...(ctx.testHooks?.browser ?? {}) }) : { status: 'failed', viewports: [], reason: `no ${page}` };
      checks.push({ id: 'browser', ok: browserGate(br).ok, detail: br.status === 'passed' ? `${page}: engine started, drawn and still running on desktop and mobile, no error` : browserGate(br).why ?? br.reason });
    }
    const ok = checks.every((c) => c.ok); const deployed = { pack: d.pack, version: dep.version, entries_sha256: dep.entries_sha256, build_pack_sha256: m.pack.sha256 };
    if (!ok) throw new StudioError('E_CHECK_FAILED', `docs/${o.p.path}/ is not the verified build: ${checks.filter((c) => !c.ok).map((c) => c.id).join(', ')}`, { checks, deployed });
    return { ok, checks, deployed };
  });
}
