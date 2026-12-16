// build.* and release.* (Step 26, architecture/RELEASE.md): builds made from a clean session copy of a commit, in the
// Studio home, never in the game's folder or docs/. Each build has a manifest of its deterministic inputs (commit, source
// tree, engine, templates, preset) and hashed outputs. A build is verified:
// - by its hashes;
// - by its pack (nothing of Studio, no test, no adapter; fixture hooks reported with their gate);
// - in a browser over local HTTP, desktop and mobile emulation (a drawn canvas, no console error).
// A release is planned, verified against its gates and rehearsed with a rollback, all in isolated copies. Studio never
// deploys: the root rules' deploy (`./deploy-web.sh <game>`, then commit and push) is run by a person or a session
// authorized for it, after `release.verify` says ready. Builds of Studio's own reference are never public.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import crypto from 'node:crypto';
import { StudioError } from '../../core/errors.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { canonicalJSON } from '../../core/canonical.mjs';
import { decodePng } from '../../core/png.mjs';
import { discover } from '../../workspace/discover.mjs';
import { studioHome, createRun } from '../../workspace/home.mjs';
import { makeSessionCopy } from '../../workspace/sessioncopy.mjs';
import { readProject } from '../../workspace/godotproject.mjs';
import { engineIdentity } from '../../workspace/engine.mjs';
import { adapterPaths } from '../../workspace/conformance.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const BUILD = { type: 'string', pattern: '^build-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$' };
const QARUN = { type: 'string', pattern: '^qa-[0-9]{8}t[0-9]{6}-[0-9a-f]{6}$' };
const REF = 'gamo-studio-reference-sandbox';
const homeOf = (ctx) => ctx.home ?? studioHome();
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const common = { capability: 'build', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_RUNTIME', 'E_SESSION', 'E_CANCELLED'] };
// what a release candidate must never carry (a Studio runner or adapter, a game's tests, Studio's own tree)
const FORBID = ['gamo-studio', 'studio/runner', 'adapter.gd', 'res://tests/'];
const writeSealed = (f, v) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, `${JSON.stringify(v, null, 1)}\n`); fs.chmodSync(f, 0o444); };

function projectOf(ctx, project) {
  const repo = ctx.repo ?? REPO_ROOT; const p = discover(repo).projects.find((x) => x.id === project);
  if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${project}`);
  const a = adapterPaths(p, repo);
  // a public game is a top-level folder of the repository with a project.godot (the root rules' definition, the one
  // deploy-web.sh and the site's kept-dirs use); Studio's reference and nested experiments are not
  const top = !p.path.includes('/') && p.kind === 'game';
  return { p, repo, dir: path.join(repo, p.path), public: top, docs: top ? path.join(repo, 'docs', p.path) : null, adapter: a };
}
const buildsLog = (ctx, project) => path.join(homeOf(ctx), 'builds', project, 'builds.jsonl');
function readBuild(ctx, build) {
  const dir = path.join(homeOf(ctx), 'runs', build); const f = path.join(dir, 'artifacts', 'build.json');
  if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no build ${build}`);
  const text = fs.readFileSync(f); const m = JSON.parse(text);
  const log = fs.existsSync(buildsLog(ctx, m.project)) ? fs.readFileSync(buildsLog(ctx, m.project), 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)) : [];
  if (!log.some((l) => l.build === build && l.manifest_sha256 === sha(text))) throw new StudioError('E_CHECK_FAILED', `the manifest of ${build} is not the one build.export recorded`);
  return { dir, m };
}
function hashTree(root) {
  const out = []; const walk = (d) => { for (const e of fs.readdirSync(d, { withFileTypes: true }).sort((x, y) => x.name.localeCompare(y.name))) { const p = path.join(d, e.name); if (e.isDirectory()) walk(p); else if (e.isFile()) { const b = fs.readFileSync(p); out.push({ path: path.relative(root, p).split(path.sep).join('/'), sha256: sha(b), bytes: b.length }); } } };
  if (fs.existsSync(root)) walk(root); return out;
}
/** Scripts that read a Studio/fixture environment knob: present in the pack, inert unless the environment sets them. */
function fixtureHooks(copy) {
  const out = [];
  const walk = (d) => { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory() && !e.name.startsWith('.')) walk(p); else if (e.name.endsWith('.gd')) { const t = fs.readFileSync(p, 'utf8'); for (const m of t.matchAll(/OS\.get_environment\(\s*"([A-Z0-9_]+)"\s*\)/g)) if (/STUDIO|GAMO|FIXTURE/.test(m[1])) out.push({ script: path.relative(copy, p), env: m[1] }); } } };
  if (fs.existsSync(copy)) walk(copy); return out;
}

/** Serve a folder on 127.0.0.1 (no special headers: what GitHub Pages serves) and load it in Chromium, desktop and mobile. */
async function browserCheck(webDir, outDir) {
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json', '.ico': 'image/x-icon' };
  const server = http.createServer((req, res) => {
    const rel = decodeURIComponent(new URL(req.url, 'http://x').pathname).replace(/^\/+/, '') || 'index.html'; const f = path.resolve(webDir, rel);
    if (!f.startsWith(path.resolve(webDir) + path.sep) || !fs.existsSync(f) || !fs.statSync(f).isFile()) { res.writeHead(404); return res.end(); }
    res.writeHead(200, { 'Content-Type': types[path.extname(f)] ?? 'application/octet-stream' }); res.end(fs.readFileSync(f));
  });
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok)); const url = `http://127.0.0.1:${server.address().port}/index.html`;
  let pw; try { pw = await import('playwright'); } catch (e) { server.close(); return { status: 'unsupported', reason: `no Chromium for Studio: ${e.message}` }; }
  const browser = await pw.chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] }); const out = [];
  try {
    for (const [name, opts] of [['desktop', { viewport: { width: 1280, height: 720 } }], ['mobile', { ...pw.devices['Pixel 7'] }]]) {
      const page = await (await browser.newContext(opts)).newPage(); const errors = [];
      page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text().slice(0, 300)); }); page.on('pageerror', (e) => errors.push(String(e.message).slice(0, 300)));
      const t0 = Date.now(); await page.goto(url); let colours = 0; let png = null;
      while (Date.now() - t0 < 90000) {
        const c = await page.$('canvas'); if (c) { png = await c.screenshot().catch(() => null); if (png) { const img = decodePng(png); const set = new Set(); for (let k = 0; k < img.px.length; k += 16) set.add((img.px[k] << 16) | (img.px[k + 1] << 8) | img.px[k + 2]); colours = set.size; if (colours > 4) break; } }
        await page.waitForTimeout(1000);
      }
      if (png) fs.writeFileSync(path.join(outDir, `browser-${name}.png`), png);
      out.push({ viewport: name, url, drawn: colours > 4, colours, console_errors: errors, ms_to_draw: Date.now() - t0 });
      await page.context().close();
    }
  } finally { await browser.close(); server.close(); }
  return { status: out.every((x) => x.drawn && !x.console_errors.length) ? 'passed' : 'failed', viewports: out };
}

export function register(reg) {
  reg.register({ ...common, id: 'build.inspect', version: '1.0.0', summary: 'What building and releasing a project involves: export presets, version, engine, Studio adapter, public deploy target and what is deployed now',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT }, ['project']),
    output: { type: 'object', required: ['project', 'public'], properties: { project: { type: 'string' }, public: { type: 'boolean' }, game_version: { type: ['string', 'null'] }, presets: { type: 'array' }, deploy: { type: ['object', 'null'] }, adapter: { type: 'boolean' }, fixture_hooks: { type: 'array' }, engine: { type: 'object' } } },
    examples: [{ input: { project: REF }, cli: `gstudio build.inspect --project ${REF}` }],
  }, (inp, ctx) => {
    const o = projectOf(ctx, inp.project); const info = readProject(o.dir);
    const deployed = o.docs && fs.existsSync(o.docs) ? { dir: path.relative(o.repo, o.docs), files: fs.readdirSync(o.docs).length, version_json: fs.existsSync(path.join(o.docs, 'version.json')) ? JSON.parse(fs.readFileSync(path.join(o.docs, 'version.json'), 'utf8')) : null } : null;
    return { project: inp.project, path: o.p.path, public: o.public, game_version: info.version, presets: info.exports, adapter: fs.existsSync(o.adapter.manifest ?? ''), fixture_hooks: fixtureHooks(o.dir),
      deploy: o.public ? { how: `./deploy-web.sh ${o.p.path} (the root rules), then commit and push main`, target: `docs/${o.p.path}/`, public_url: `https://7bvcxz.github.io/gamo/${o.p.path}/index.html`, deployed } : null,
      why_not_public: o.public ? null : 'not a top-level game folder of the repository: never deployed, never in the public game catalogue', engine: (() => { try { const e = engineIdentity(); return { version: e.version, templates: e.templates }; } catch { return { version: null }; } })() };
  });

  reg.register({ ...common, id: 'build.export', version: '1.0.0', stateful: true, summary: 'Export a project from a clean session copy of a commit into a build in the Studio home: its inputs and hashed outputs in a sealed manifest; the game folder and docs/ untouched',
    side_effect: 'capture', timeout_ms: 1800000, cancellable: true, idempotent: false,
    input: obj({ project: PROJECT, commit: { type: 'string', pattern: '^[A-Za-z0-9_./^~-]{1,80}$', description: 'default HEAD' }, include_dirty: { type: 'boolean', description: 'default false: a clean commit, as a clean clone would build it' }, preset: { type: 'string', pattern: '^[A-Za-z0-9 _-]{1,40}$', description: 'default Web' }, label: { type: 'string', maxLength: 120 } }, ['project']),
    output: { type: 'object', required: ['build', 'manifest'], properties: { build: { type: 'string' }, manifest: { type: 'object' }, pck_sha256: { type: ['string', 'null'] }, ok: { type: 'boolean' } } },
    examples: [{ input: { project: REF }, cli: `gstudio build.export --project ${REF}` }],
  }, async (inp, ctx) => {
    if (!ctx.sessions?.exportWeb) throw new StudioError('E_SESSION', 'an export runs through the gateway: gstudio daemon.start');
    const o = projectOf(ctx, inp.project); const commit = inp.commit ?? 'HEAD'; const preset = inp.preset ?? 'Web';
    const run = createRun({ kind: 'build', home: homeOf(ctx), repo: o.repo, meta: { project: inp.project, commit, preset } });
    const copy = path.join(run.dir, 'copy');
    let c; try { c = makeSessionCopy({ repo: o.repo, gamePath: o.p.path, commit, dest: copy, includeDirty: inp.include_dirty === true }); } catch (e) { throw new StudioError('E_RUNTIME', `the copy of ${o.p.path} at ${commit} failed: ${String(e.message).split('\n')[0]}`); }
    const imp = await ctx.sessions.importScratch(run, copy, { signal: ctx.signal }); if (!imp.ok) throw new StudioError('E_RUNTIME', `the import failed: ${imp.first_error ?? `exit ${imp.exit_code}`}`);
    const web = path.join(run.dir, 'artifacts', 'web');
    const t0 = Date.now(); const ex = await ctx.sessions.exportWeb(run, copy, web, { preset, signal: ctx.signal }); const ms = Date.now() - t0;
    if (!ex.ok) throw new StudioError(ex.templates && !ex.templates.ok ? 'E_UNSUPPORTED' : 'E_RUNTIME', `the export failed: ${ex.first_error ?? `exit ${ex.exit_code}`}`);
    let pack = []; try { pack = ctx.sessions.packFiles(ex.pck); } catch {}
    const forbidden = pack.filter((p) => FORBID.some((f) => p.includes(f)));
    let engine = {}; try { const e = engineIdentity(); engine = { version: e.version, binary_sha256: e.binary_sha256, templates: e.templates }; } catch {}
    const info = readProject(copy);
    const manifest = { format: 'gamo-build', format_version: 1, build: run.id, project: inp.project, path: o.p.path, label: inp.label ?? null,
      inputs: { commit: c.source?.commit ?? commit, dirty: (c.source?.dirty ?? []).length > 0, include_dirty: inp.include_dirty === true, source_tree_sha256: c.source_tree_sha256, engine, preset, game_version: info.version },
      outputs: hashTree(web), pack: { files: pack.length, forbidden, sha256: ex.pck ? sha(fs.readFileSync(ex.pck)) : null }, fixture_hooks: fixtureHooks(copy),
      public: o.public, export_ms: ms, built: new Date().toISOString(), host: os.hostname() };
    const mf = path.join(run.dir, 'artifacts', 'build.json'); writeSealed(mf, manifest);
    fs.mkdirSync(path.dirname(buildsLog(ctx, inp.project)), { recursive: true }); fs.appendFileSync(buildsLog(ctx, inp.project), `${JSON.stringify({ build: run.id, manifest_sha256: sha(fs.readFileSync(mf)), at: manifest.built })}\n`);
    fs.rmSync(copy, { recursive: true, force: true });
    return { build: run.id, ok: forbidden.length === 0, manifest, pck_sha256: manifest.pack.sha256 };
  });

  reg.register({ ...common, id: 'build.verify', version: '1.0.0', stateful: true, summary: 'Verify a build: outputs against its manifest, a pack with nothing of Studio, fixture hooks and their gate, and Chromium over local HTTP on desktop and mobile (a drawn canvas, no console error)',
    side_effect: 'capture', timeout_ms: 600000, cancellable: true, idempotent: true, input: obj({ project: PROJECT, build: BUILD, browser: { type: 'boolean', description: 'default true' } }, ['project', 'build']),
    output: { type: 'object', required: ['ok', 'checks'], properties: { ok: { type: 'boolean' }, checks: { type: 'array' }, browser: { type: ['object', 'null'] } } },
    examples: [{ input: { project: REF, build: 'build-20261216T000000000Z-abcdef' } }],
  }, async (inp, ctx) => {
    const { dir, m } = readBuild(ctx, inp.build); if (m.project !== inp.project) throw new StudioError('E_SCHEMA', `${inp.build} is a build of ${m.project}`);
    const web = path.join(dir, 'artifacts', 'web'); const now = hashTree(web); const checks = [];
    const changed = m.outputs.filter((x) => !now.some((y) => y.path === x.path && y.sha256 === x.sha256)).map((x) => x.path); const extra = now.filter((y) => !m.outputs.some((x) => x.path === y.path)).map((y) => y.path);
    checks.push({ id: 'hashes', ok: !changed.length && !extra.length, detail: changed.length || extra.length ? { changed, extra } : `${m.outputs.length} files as built` });
    checks.push({ id: 'pack', ok: m.pack.forbidden.length === 0, detail: m.pack.forbidden.length ? `the pack holds ${m.pack.forbidden.slice(0, 5).join(', ')}` : `${m.pack.files} files, nothing of Studio, no test, no adapter` });
    checks.push({ id: 'fixture-hooks', ok: true, detail: m.fixture_hooks.length ? `${m.fixture_hooks.length} hook(s) read an environment variable (${[...new Set(m.fixture_hooks.map((h) => h.env))].join(', ')}): inert in a browser, where no environment is set` : 'none' });
    checks.push({ id: 'version', ok: !!m.inputs.game_version, detail: m.inputs.game_version ?? 'no application/config/version' });
    let browser = null;
    if (inp.browser !== false) { browser = await browserCheck(web, path.join(dir, 'artifacts')); checks.push({ id: 'browser', ok: browser.status === 'passed', detail: browser.status === 'unsupported' ? browser.reason : browser.viewports.map((v) => `${v.viewport}: ${v.drawn ? `drawn (${v.colours} colours, ${v.ms_to_draw} ms)` : 'NOT drawn'}${v.console_errors.length ? `, ${v.console_errors.length} console error(s)` : ''}`).join('; ') }); }
    const ok = checks.every((c) => c.ok); const rec = { build: inp.build, ok, checks, browser, verified: new Date().toISOString() };
    const f = path.join(dir, 'artifacts', `verify-${Date.now()}.json`); writeSealed(f, rec);
    fs.appendFileSync(buildsLog(ctx, inp.project), `${JSON.stringify({ build: inp.build, verify: path.basename(f), verify_sha256: sha(fs.readFileSync(f)), ok, at: rec.verified })}\n`);
    return { ok, checks, browser };
  });

  reg.register({ ...common, id: 'build.compare', version: '1.0.0', summary: 'Compare two builds: the same inputs should give the same outputs; every differing file is named (reproducibility and its limits here)',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT, a: BUILD, b: BUILD }, ['project', 'a', 'b']),
    output: { type: 'object', required: ['same_inputs', 'same_outputs'], properties: { same_inputs: { type: 'boolean' }, same_outputs: { type: 'boolean' }, differing: { type: 'array' } } },
    examples: [{ input: { project: REF, a: 'build-20261216T000000000Z-abcdef', b: 'build-20261216T000001000Z-abcdef' } }],
  }, (inp, ctx) => {
    const A = readBuild(ctx, inp.a).m; const B = readBuild(ctx, inp.b).m;
    const sameInputs = canonicalJSON(A.inputs) === canonicalJSON(B.inputs);
    const paths = [...new Set([...A.outputs, ...B.outputs].map((x) => x.path))].sort();
    const differing = paths.filter((p) => A.outputs.find((x) => x.path === p)?.sha256 !== B.outputs.find((x) => x.path === p)?.sha256);
    return { same_inputs: sameInputs, same_outputs: differing.length === 0, differing, inputs: { a: A.inputs, b: B.inputs } };
  });

  reg.register({ ...common, id: 'build.matrix', version: '1.0.0', summary: 'The compatibility matrix of every game: engine version, Web preset and threads, local engine and templates, Studio adapter, public deploy target',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, input: obj(), output: { type: 'object', required: ['engine', 'projects'], properties: { engine: { type: 'object' }, projects: { type: 'array' } } }, examples: [{ input: {} }],
  }, (_inp, ctx) => {
    const repo = ctx.repo ?? REPO_ROOT; let engine = {}; try { const e = engineIdentity(); engine = { version: e.version, templates: e.templates }; } catch {}
    const projects = discover(repo).projects.filter((p) => p.kind === 'game' || p.kind === 'studio').map((p) => {
      const dir = path.join(repo, p.path); const info = readProject(dir); const pg = fs.existsSync(path.join(dir, 'project.godot')) ? fs.readFileSync(path.join(dir, 'project.godot'), 'utf8') : '';
      const feat = /config\/features=PackedStringArray\(([^)]*)\)/.exec(pg)?.[1]?.match(/"([0-9]+\.[0-9]+)"/)?.[1] ?? null;
      const presets = fs.existsSync(path.join(dir, 'export_presets.cfg')) ? fs.readFileSync(path.join(dir, 'export_presets.cfg'), 'utf8') : '';
      const web = info.exports.find((x) => x.platform === 'Web');
      const top = !p.path.includes('/') && p.kind === 'game';
      return { project: p.id, path: p.path, kind: p.kind, engine_feature: feat, local_engine_matches: !!(feat && engine.version?.startsWith(feat)), web_preset: !!web, thread_support: /variant\/thread_support=true/.test(presets), game_version: info.version,
        adapter: fs.existsSync(adapterPaths(p, repo).manifest ?? ''), public: top, deployed: top && fs.existsSync(path.join(repo, 'docs', p.path)) };
    });
    return { engine, projects, templates_present: Object.values(engine.templates ?? {}).every(Boolean) };
  });

  reg.register({ ...common, id: 'release.plan', version: '1.0.0', summary: 'What releasing a build would take: the version policy (patch +0.0.1; minor or major when the owner asks), the gates, the rollback, and the deploy a person runs (Studio never deploys)',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, build: BUILD, bump: { enum: ['patch', 'minor', 'major'] }, owner_asked: { type: 'boolean', description: 'minor and major need the owner\'s explicit request' } }, ['project']),
    output: { type: 'object', required: ['releasable'], properties: { releasable: { type: 'boolean' }, version: { type: 'object' }, gates: { type: 'array' }, deploy: { type: ['object', 'null'] }, rollback: { type: ['object', 'null'] } } },
    examples: [{ input: { project: REF } }],
  }, (inp, ctx) => {
    const o = projectOf(ctx, inp.project); const info = readProject(o.dir); const bump = inp.bump ?? 'patch';
    if (bump !== 'patch' && !inp.owner_asked) throw new StudioError('E_SCHEMA', `a ${bump} version change needs the owner's explicit request (the root rules: patch +0.0.1 otherwise)`);
    const v = String(info.version ?? '0.0.0').split('.').map((x) => Number(x) || 0); const next = bump === 'major' ? [v[0] + 1, 0, 0] : bump === 'minor' ? [v[0], v[1] + 1, 0] : [v[0], v[1], (v[2] ?? 0) + 1];
    const gates = [
      { id: 'qa-gate', how: 'qa.run on the build\'s commit: every required check passed (qa.report)' },
      { id: 'build-verified', how: 'build.verify of the build: hashes, pack, browser desktop and mobile' },
      { id: 'version', how: `project.godot application/config/version ${info.version} → ${next.join('.')} (${bump})` },
      { id: 'rollback', how: 'release.rehearse: the deployed files saved and restored byte for byte in an isolated copy' },
    ];
    return { releasable: o.public, why_not: o.public ? null : 'Studio\'s reference and nested projects are never released to the public catalogue', version: { now: info.version, next: next.join('.'), bump },
      gates, deploy: o.public ? { by: 'a person, or a session the owner authorized; Studio does not deploy', steps: [`bump application/config/version to ${next.join('.')}`, `./deploy-web.sh ${o.p.path}`, 'commit the game and docs/ paths, push main', `check ${`https://7bvcxz.github.io/gamo/${o.p.path}/index.html`} loads the new pack`] } : null,
      rollback: o.public ? { what: `docs/${o.p.path}/ as deployed now, hashed (release.rehearse)`, restore: 'git revert of the release commit, or the rollback artifact copied back' } : null };
  });

  reg.register({ ...common, id: 'release.verify', version: '1.0.0', summary: 'Is a build releasable? Its manifest, its last verification and a passed QA gate of the same clean commit; any failing gate blocks (E_CHECK_FAILED)',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, build: BUILD, qa_run: QARUN }, ['project', 'build']),
    output: { type: 'object', required: ['ready', 'gates'], properties: { ready: { type: 'boolean' }, gates_ok: { type: 'boolean' }, gates: { type: 'array' }, blocked_by: { type: 'array' }, why: { type: 'string' } } },
    examples: [{ input: { project: REF, build: 'build-20261216T000000000Z-abcdef', qa_run: 'qa-20261216t000000-abcdef' } }],
  }, async (inp, ctx) => {
    const { m } = readBuild(ctx, inp.build); const gates = [];
    const log = fs.readFileSync(buildsLog(ctx, inp.project), 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)).filter((l) => l.build === inp.build && l.verify);
    const last = log.at(-1); gates.push({ id: 'build-verified', ok: !!last?.ok, detail: last ? `${last.verify}: ${last.ok ? 'passed' : 'failed'}` : 'never verified (build.verify)' });
    gates.push({ id: 'pack-clean', ok: m.pack.forbidden.length === 0, detail: m.pack.forbidden.length ? m.pack.forbidden.slice(0, 5) : 'nothing of Studio' });
    if (!inp.qa_run) gates.push({ id: 'qa-gate', ok: false, detail: 'no QA run named (qa_run): a release needs a passed gate of its commit' });
    else {
      const r = await ctx.invoke('qa.report', { project: inp.project, run: inp.qa_run });
      if (!r.ok) gates.push({ id: 'qa-gate', ok: false, detail: `${r.error.code}: ${r.error.message}` });
      else {
        const rep = r.result.report; const qc = rep.build?.commit ?? null; const sameCommit = qc && m.inputs.commit ? qc === m.inputs.commit : null;
        const failed = rep.results.filter((x) => x.selected !== false && x.required !== false && x.status !== 'passed').map((x) => `${x.key}: ${x.status}`);   // the checks the run selected
        gates.push({ id: 'qa-gate', ok: rep.gate?.status === 'passed' && failed.length === 0, detail: rep.gate?.status === 'passed' ? `${inp.qa_run} passed` : `${inp.qa_run} ${rep.gate?.status}: ${failed.slice(0, 5).join('; ')}` });
        // the gate judged the commit the build was made from, clean (a gate run on uncommitted files is not release-eligible)
        gates.push({ id: 'same-commit', ok: sameCommit === true && rep.build?.release_eligible !== false && !m.inputs.dirty, detail: { build: m.inputs.commit, qa: qc, qa_release_eligible: rep.build?.release_eligible ?? null, build_dirty: m.inputs.dirty } });
      }
    }
    // a failing quality gate blocks the release (E_CHECK_FAILED); a project that is not public passes its gates and is
    // still not released — Studio's reference is never public
    const failing = gates.filter((g) => !g.ok);
    if (failing.length) throw new StudioError('E_CHECK_FAILED', `not releasable: ${failing.map((g) => g.id).join(', ')}`, { gates });
    return { ready: m.public, gates_ok: true, gates, ...(m.public ? {} : { blocked_by: ['public'], why: 'every gate passed, and the project is not public: Studio\'s reference is never released' }) };
  });

  reg.register({ ...common, id: 'release.rehearse', version: '1.0.0', stateful: true, summary: 'Rehearse a release and its rollback in an isolated copy: save what is deployed (hashed), put the candidate in place, restore and prove it identical; docs/ is never written',
    side_effect: 'capture', timeout_ms: 600000, cancellable: true, idempotent: false, input: obj({ project: PROJECT, build: BUILD, current: { ...BUILD, description: 'for a project that is not deployed (the reference): the build that stands for what is deployed now' } }, ['project', 'build']),
    output: { type: 'object', required: ['ok', 'rollback'], properties: { ok: { type: 'boolean' }, rollback: { type: 'object' }, steps: { type: 'array' } } },
    examples: [{ input: { project: REF, build: 'build-20261216T000001000Z-abcdef', current: 'build-20261216T000000000Z-abcdef' } }],
  }, (inp, ctx) => {
    const o = projectOf(ctx, inp.project); const cand = readBuild(ctx, inp.build);
    const from = inp.current ? path.join(readBuild(ctx, inp.current).dir, 'artifacts', 'web') : o.docs;
    if (!from || !fs.existsSync(from)) throw new StudioError('E_PATH', 'nothing deployed to stand for: name current (a build)');
    const run = createRun({ kind: 'rehearse', home: homeOf(ctx), repo: o.repo, meta: { project: inp.project, build: inp.build, current: inp.current ?? 'docs' }, templates: false });
    const site = path.join(run.dir, 'artifacts', 'deployed'); const saved = path.join(run.dir, 'artifacts', 'rollback');
    const copyTree = (a, b) => { fs.mkdirSync(b, { recursive: true }); fs.cpSync(a, b, { recursive: true, dereference: false, verbatimSymlinks: true }); };
    const steps = [];
    copyTree(from, site); const before = hashTree(site); steps.push({ step: 'the deployed files, as they are', files: before.length });
    copyTree(site, saved); const rb = hashTree(saved); writeSealed(path.join(run.dir, 'artifacts', 'rollback.json'), { files: rb });
    steps.push({ step: 'rollback artifact saved and hashed', same: canonicalJSON(rb) === canonicalJSON(before) });
    fs.rmSync(site, { recursive: true, force: true }); copyTree(path.join(cand.dir, 'artifacts', 'web'), site); const during = hashTree(site);
    steps.push({ step: 'the candidate in place', files: during.length, differs: canonicalJSON(during) !== canonicalJSON(before) });
    fs.rmSync(site, { recursive: true, force: true }); copyTree(saved, site); const after = hashTree(site);
    const restored = canonicalJSON(after) === canonicalJSON(before); steps.push({ step: 'rolled back from the artifact', identical: restored });
    return { ok: restored && steps[1].same, rollback: { run: run.id, files: rb.length, restored_identical: restored }, steps, docs_written: false };
  });
}
