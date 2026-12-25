// Step 26 corrections (#222, the independent review's F1–F15 and the re-review's N1–N7): the build and release commands
// with an export stood in for (a fake gateway that writes a real Godot pack of the session copy), in a toy repository of
// their own; deploys made by the repository's own deploy-web.sh with a stand-in Godot. Every test names the finding it
// guards; each fails on the code the review found (proved by reverting each fix:
// ~/Workspace/gamo-studio-artifacts/step26fix/mutations.txt, ~/Workspace/gamo-studio-artifacts/step26fix2/mutations.txt).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { writePck, projectBinary } from '../helpers/pck.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';
import { readPck } from '../../src/workspace/pck.mjs';
import { forbiddenIn, parseVersion, readPack, hashTree } from '../../src/features/build/pack.mjs';
import { scanBridges, DECLARED } from '../../src/features/build/bridges.mjs';
import { browserGate } from '../../src/features/build/browser.mjs';
import { appendJournal as chainLine, readJournal } from '../../src/features/build/journal.mjs';
import { excludePredicate } from '../../src/workspace/sessioncopy.mjs';
import { readProject } from '../../src/workspace/godotproject.mjs';
import { removeTree, godotEnv } from '../../tools/acceptance/scratch.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const reg = buildRegistry();
const w = (f, t) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, t); };
const git = (repo, ...a) => execFileSync('git', ['-C', repo, '-c', 'user.name=t', '-c', 'user.email=t@invalid', ...a], { encoding: 'utf8' });
const PROJECT = (name, version) => `config_version=5\n\n[application]\n\nconfig/name="${name}"\n${version ? `config/version="${version}"\n` : ''}config/features=PackedStringArray("4.7")\n`;
const PRESETS = '[preset.0]\n\nname="Web"\nplatform="Web"\nexclude_filter="tests/*"\n';
const REPO = path.dirname(STUDIO_ROOT);
/** The page Godot's export writes, as much of it as deploy-web.sh edits (its engine, its pack, the runner's hooks). */
const SHELL = (size) => ['<!DOCTYPE html>', '<html>', '\t<body>', '\t\t<canvas id="canvas"></canvas>', '\t\t<script src="index.js"></script>', '\t\t<script>',
  `const GODOT_CONFIG = {"args":[],"canvasResizePolicy":2,"executable":"index","fileSizes":{"index.pck":${size},"index.wasm":4},"focusCanvas":true};`,
  'const engine = new Engine(GODOT_CONFIG);', '(function () {', '\tif (false) {', '\t\twindow.location.reload();', '\t} else {', '\t\tengine.startGame({', "\t\t\t'onProgress': function (current, total) {},",
  '\t\t}).then(() => {', "\t\t\tsetStatusMode('hidden');", '\t\t}, displayFailureNotice);', '\t}', '}());', '\t\t</script>', '\t</body>', '</html>', ''].join('\n');

/** A repository with one public game (toy), a nested project (toy/lab) and toy deployed at `deployed`. */
function toyRepo({ version = '0.2.4', deployed = '0.2.3', files = {} } = {}) {
  const repo = tmp('gs-b26-repo-'); const g = path.join(repo, 'toy');
  w(path.join(g, 'project.godot'), PROJECT('Toy', version)); w(path.join(g, 'export_presets.cfg'), PRESETS);
  w(path.join(g, 'scripts', 'main.gd'), 'extends Node\n'); w(path.join(g, 'data', 'content.json'), '{"price": 3}\n'); w(path.join(g, 'tests', 'unit.gd'), 'extends Node\n');
  w(path.join(g, 'lab', 'project.godot'), PROJECT('Toy Lab', '0.0.1')); w(path.join(g, 'lab', 'export_presets.cfg'), PRESETS); w(path.join(g, 'lab', 'main.gd'), 'extends Node\n');
  for (const [f, t] of Object.entries(files)) w(path.join(g, f), t);
  for (const f of ['deploy-web.sh', 'web-index-loader.html', 'web-version.json']) fs.copyFileSync(path.join(REPO, f), path.join(repo, f));   // the root rules' deploy, as it is
  if (deployed) deploy(repo, [{ path: 'scripts/main.gd', data: 'extends Node\n' }, { path: 'project.binary', data: projectBinary({ 'application/config/version': deployed }) }]);
  execFileSync('git', ['init', '-q', repo]); git(repo, 'add', '-A'); git(repo, 'commit', '-q', '-m', 'toy');
  return repo;
}
/** What deploy-web.sh leaves in docs/<game>/: a hashed pack, its page, version.json naming it. */
function deploy(repo, entries, game = 'toy') {
  const d = path.join(repo, 'docs', game); fs.rmSync(d, { recursive: true, force: true });
  const f = path.join(d, 'x.pck'); writePck(f, entries); const name = `game-${sha(fs.readFileSync(f)).slice(0, 12)}`;
  fs.renameSync(f, path.join(d, `${name}.pck`)); w(path.join(d, `${name}.html`), '<html></html>');
  w(path.join(d, 'version.json'), JSON.stringify({ page: 'runner-v2.html', pack: `${name}.pck`, packSize: 1 }));
  return name;
}
function walkFiles(root, rel = '', out = []) {
  for (const e of fs.readdirSync(path.join(root, rel), { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
    const r = rel ? `${rel}/${e.name}` : e.name;
    if (e.isDirectory()) { if (e.name !== '.godot' && !fs.existsSync(path.join(root, r, 'project.godot'))) walkFiles(root, r, out); } else out.push(r);
  }
  return out;
}
/** A gateway that exports by packing the session copy (a nested project skipped, as Godot does). */
function sessions({ extra = [], corrupt = false, html = null } = {}) {
  return {
    importScratch: async () => ({ ok: true }),
    exportWeb: async (_run, copy, web) => {
      fs.mkdirSync(web, { recursive: true });
      const version = /config\/version="([^"]*)"/.exec(fs.readFileSync(path.join(copy, 'project.godot'), 'utf8'))?.[1];
      const entries = walkFiles(copy).filter((f) => f !== 'project.godot' && f !== 'export_presets.cfg').map((f) => ({ path: f, data: fs.readFileSync(path.join(copy, f)) }));
      if (version) entries.push({ path: 'project.binary', data: projectBinary({ 'application/config/version': version }) });
      const pck = path.join(web, 'index.pck'); if (corrupt) fs.writeFileSync(pck, 'not a pack'); else writePck(pck, [...entries, ...extra]);
      w(path.join(web, 'index.html'), html ?? SHELL(fs.statSync(pck).size)); w(path.join(web, 'index.js'), '// engine\n'); w(path.join(web, 'index.wasm'), 'wasm');
      w(path.join(web, 'index.audio.worklet.js'), '// worklet\n'); w(path.join(web, 'index.audio.position.worklet.js'), '// position worklet\n'); w(path.join(web, 'index.png'), 'png');
      return { ok: true, pck };
    },
  };
}
const call = (id, input, c) => reg.invoke(id, input, c);
const journalOf = (home, p = 'toy') => fs.readFileSync(path.join(home, 'builds', p, 'builds.jsonl'), 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l));
/** A line chained the way Studio chains its own (journal.mjs): only the records it names are forged here. */
const appendJournal = (home, line, p = 'toy') => chainLine(path.join(home, 'builds', p, 'builds.jsonl'), line);
const PASSED = { status: 'passed', viewports: ['desktop', 'mobile'].map((v) => ({ viewport: v, ok: true, engine_started: true, drawn: true, running: true, console_errors: [] })) };
/** A passing verification, sealed and journalled as build.verify writes one (Chromium is the browser tests' job). */
function sealVerify(home, build, { browser = PASSED, ok = true, p = 'toy', manifest = null } = {}) {
  const ms = manifest ?? journalOf(home, p).find((l) => l.build === build && l.manifest_sha256 && !l.verify).manifest_sha256;
  const f = path.join(home, 'runs', build, 'artifacts', `verify-${Date.now()}${Math.floor(Math.random() * 900 + 100)}.json`);
  w(f, `${JSON.stringify({ format: 'gamo-build-verify', build, manifest_sha256: ms, ok, full: !!browser, checks: [], browser, verified: new Date().toISOString() }, null, 1)}\n`);
  appendJournal(home, { build, verify: path.basename(f), verify_sha256: sha(fs.readFileSync(f)), ok, full: !!browser }, p);
  return f;
}
let qaN = 0;
/** A gate run sealed as qa.run seals one (report + seal + the journal of runs). */
function sealQa(home, { commit, status = 'passed', eligible = true, p = 'toy', left_out = [] }) {
  const run = `qa-20261216t${String(100000 + (++qaN)).padStart(6, '0')}-abcdef`; const dir = path.join(home, 'qa', p, 'runs', run);
  const body = { format: 'gamo-qa-report', format_version: 1, run, project: p, gate: { status }, ...(left_out ? { left_out } : {}), build: { commit, dirty: [], release_eligible: eligible }, results: [{ key: 'unit/x', status, selected: true, required: true }] };
  const seal = { sha256: sha(canonicalJSON(body)) }; w(path.join(dir, 'report.json'), JSON.stringify({ ...body, seal }));
  fs.appendFileSync(path.join(home, 'qa', p, 'runs.jsonl'), `${JSON.stringify({ run, sha256: seal.sha256 })}\n`);
  return run;
}
const gatesOf = (r) => Object.fromEntries((r.ok ? r.result.gates : r.error.details.gates).map((g) => [g.id, g]));
const failedChecks = (r) => (r.ok ? [] : (r.error.details?.checks ?? []).filter((k) => !k.ok).map((k) => k.id));
/** deploy-web.sh, the repository's own, run in the toy repository with a stand-in Godot whose export writes `web` (edited
 *  first by `edit`, for a deploy that is not the verified build). */
function deployWeb(repo, web, { edit = null, game = 'toy' } = {}) {
  const fake = tmp('gs-b26-godot-'); const exp = path.join(fake, 'export'); fs.cpSync(web, exp, { recursive: true }); for (const f of fs.readdirSync(exp)) fs.chmodSync(path.join(exp, f), 0o644);
  edit?.(exp);
  const bin = path.join(fake, 'godot'); fs.writeFileSync(bin, '#!/usr/bin/env bash\ncase " $* " in *" --export-release "*) cp "$FAKE_EXPORT"/* "$(dirname "${@: -1}")/";; esac\nexit 0\n'); fs.chmodSync(bin, 0o755);
  execFileSync('bash', [path.join(repo, 'deploy-web.sh'), game], { cwd: repo, env: { PATH: process.env.PATH, HOME: fake, GODOT: bin, FAKE_EXPORT: exp }, stdio: 'pipe' });
}
/** A build of toy that passes every gate: verified, its QA gate, a rehearsal over docs/toy as deployed. */
async function releasable(repo, home, ses = sessions()) {
  const c = { home, repo, sessions: ses };
  const E = await call('build.export', { project: 'toy' }, c); assert.equal(E.ok, true, JSON.stringify(E.error));
  sealVerify(home, E.result.build);
  const qa = sealQa(home, { commit: git(repo, 'rev-parse', 'HEAD').trim() });
  const R = await call('release.rehearse', { project: 'toy', build: E.result.build }, c); assert.equal(R.result.ok, true, JSON.stringify(R.result ?? R.error));
  return { c, build: E.result.build, qa, manifest: E.result.manifest };
}

test('T-B26-PASS: a clean build that passes every gate is ready; every gate is named', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const { c, build, qa } = await releasable(repo, home);
  const V = await call('release.verify', { project: 'toy', build, qa_run: qa }, c);
  assert.equal(V.ok, true, JSON.stringify(V.error?.details?.gates?.filter((g) => !g.ok)));
  assert.deepEqual(V.result.gates.map((g) => g.id), ['outputs', 'build-verified', 'pack-clean', 'bridges', 'qa-gate', 'same-commit', 'same-source', 'version', 'rollback']);
  assert.equal(V.result.ready, true);
});

test('T-B26-DIRTY (F1): dirty is what the copy holds; a dirty build is never released, and the clean default ignores the worktree', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const c = { home, repo, sessions: sessions() };
  const clean = await call('build.export', { project: 'toy' }, c);
  assert.deepEqual([clean.result.manifest.inputs.dirty, clean.result.manifest.inputs.dirty_detail], [false, null]);
  w(path.join(repo, 'toy', 'data', 'content.json'), '{"price": 4}\n');   // the seeded defect, uncommitted
  const asIs = await call('build.export', { project: 'toy' }, c);        // the default is the clean commit (review M8)
  assert.deepEqual([asIs.result.manifest.inputs.dirty, asIs.result.manifest.inputs.include_dirty, asIs.result.manifest.inputs.source_tree_sha256], [false, false, clean.result.manifest.inputs.source_tree_sha256]);
  const D = await call('build.export', { project: 'toy', include_dirty: true }, c);
  assert.equal(D.result.manifest.inputs.dirty, true, 'a copied patch makes the build dirty');
  assert.ok(D.result.manifest.inputs.dirty_detail.patch_bytes > 0);
  assert.notEqual(D.result.manifest.inputs.source_tree_sha256, clean.result.manifest.inputs.source_tree_sha256);
  git(repo, 'checkout', '--', 'toy/data/content.json'); w(path.join(repo, 'toy', 'data', 'extra.json'), '{}\n');
  const U = await call('build.export', { project: 'toy', include_dirty: true }, c);
  assert.equal(U.result.manifest.inputs.dirty, true, 'an untracked file copied makes it dirty too');
  fs.rmSync(path.join(repo, 'toy', 'data', 'extra.json'));
  const N = await call('build.export', { project: 'toy', include_dirty: true }, c);
  assert.equal(N.result.manifest.inputs.dirty, false, 'include_dirty with nothing uncommitted is the clean tree');
  // the dirty build, verified, against the clean commit's passed QA run: blocked by same-commit and same-source
  sealVerify(home, D.result.build); const qa = sealQa(home, { commit: git(repo, 'rev-parse', 'HEAD').trim() });
  await call('release.rehearse', { project: 'toy', build: D.result.build }, c);
  const RV = await call('release.verify', { project: 'toy', build: D.result.build, qa_run: qa }, c);
  assert.equal(RV.ok, false); assert.equal(RV.error.code, 'E_CHECK_FAILED');
  const g = gatesOf(RV); assert.deepEqual(Object.keys(g).filter((k) => !g[k].ok), ['same-commit', 'same-source']);
  assert.equal(g['same-commit'].detail.build_dirty, true);
});

test('T-B26-SOURCE (F1): a build whose source tree is not the QA run\'s commit\'s clean tree is blocked even when its manifest says clean', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const { c, build } = await releasable(repo, home);
  w(path.join(repo, 'toy', 'data', 'content.json'), '{"price": 4}\n'); git(repo, 'commit', '-q', '-am', 'seeded');
  const qa = sealQa(home, { commit: git(repo, 'rev-parse', 'HEAD').trim() });   // a passed gate of the next commit
  const g = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: qa }, c));
  assert.deepEqual([g['same-commit'].ok, g['same-source'].ok], [false, false]);
  assert.notEqual(g['same-source'].detail.build, g['same-source'].detail.qa_commit_clean_tree);
  // the clean tree of the QA run's commit is recomputed from git, never from the worktree (re-review MD23)
  const r2 = toyRepo(); const home2 = tmp('gs-b26-home-'); const ok = await releasable(r2, home2);
  w(path.join(r2, 'toy', 'data', 'content.json'), '{"price": 4}\n');   // uncommitted, while release.verify runs
  const g2 = gatesOf(await call('release.verify', { project: 'toy', build: ok.build, qa_run: ok.qa }, ok.c));
  assert.equal(g2['same-source'].ok, true, JSON.stringify(g2['same-source'].detail));
});

test('T-B26-FORMAT (F1): a format-1 manifest (which recorded every build clean) is refused by verify and release', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const c = { home, repo, sessions: sessions() };
  const E = await call('build.export', { project: 'toy' }, c); const old = 'build-20261216T000000000Z-a1b2c3';
  const m = { ...E.result.manifest, build: old, format_version: 1 }; const f = path.join(home, 'runs', old, 'artifacts', 'build.json');
  fs.cpSync(path.join(home, 'runs', E.result.build, 'artifacts', 'web'), path.join(home, 'runs', old, 'artifacts', 'web'), { recursive: true });
  w(f, `${JSON.stringify(m, null, 1)}\n`); appendJournal(home, { build: old, manifest_sha256: sha(fs.readFileSync(f)) });
  for (const [id, input] of [['build.verify', { project: 'toy', build: old, browser: false }], ['release.verify', { project: 'toy', build: old }], ['release.rehearse', { project: 'toy', build: old }]]) {
    const r = await call(id, input, c); assert.equal(r.error?.code, 'E_CHECK_FAILED', id); assert.match(r.error.message, /format 1/);
  }
});

test('T-B26-BRIDGES (F2): a release candidate with a live or ungated bridge fails build.verify and release.verify; the game\'s own release rule is checked', async () => {
  const corn = { 'scripts/Defs.gd': '## Must be false in any release candidate.\nconst DEV_BRIDGE := true\nconst FIXTURE_FLAG := "qa=fixture"\n',
    'scripts/main.gd': 'extends Node\nconst Defs = preload("res://scripts/Defs.gd")\nvar url := ""\nfunc _ready() -> void:\n\tif Defs.DEV_BRIDGE:\n\t\turl = str(JavaScriptBridge.eval("location.href", true))\n\tvar fixture := Defs.DEV_BRIDGE and url.contains(Defs.FIXTURE_FLAG)\n' };
  const repo = toyRepo({ files: corn }); const home = tmp('gs-b26-home-'); const { c, build, qa, manifest } = await releasable(repo, home);
  assert.equal(manifest.bridges.ok, false);
  const fx = manifest.bridges.openers.find((o) => o.id === 'url:qa=fixture');
  assert.deepEqual([fx.state, fx.gate.name, fx.gate.value], ['live', 'DEV_BRIDGE', true]);
  assert.equal(manifest.bridges.openers.find((o) => o.kind === 'address').state, 'live', 'the address read is behind DEV_BRIDGE too');
  assert.deepEqual(manifest.bridges.rules.map((r) => [r.const, r.ok]), [['DEV_BRIDGE', false]]);
  const V = await call('build.verify', { project: 'toy', build, browser: false }, c);
  assert.equal(V.result.ok, false); assert.equal(V.result.checks.find((k) => k.id === 'bridges').ok, false);
  sealVerify(home, build);   // even a verification that passed: release.verify reads the manifest's bridges itself
  assert.equal(gatesOf(await call('release.verify', { project: 'toy', build, qa_run: qa }, c)).bridges.ok, false);
  // the same game with DEV_BRIDGE false: the fixture opener is off, the rule holds, the candidate passes
  w(path.join(repo, 'toy', 'scripts', 'Defs.gd'), corn['scripts/Defs.gd'].replace('true', 'false')); w(path.join(repo, 'toy', 'project.godot'), PROJECT('Toy', '0.2.4'));
  git(repo, 'commit', '-q', '-am', 'release candidate');
  const r2 = await releasable(repo, home);
  assert.equal(r2.manifest.bridges.ok, true, r2.manifest.bridges.summary);
  assert.equal(r2.manifest.bridges.openers.find((o) => o.id === 'url:qa=fixture').state, 'off');
  assert.equal(r2.manifest.bridges.openers.find((o) => o.kind === 'address').state, 'off');
  assert.equal((await call('release.verify', { project: 'toy', build: r2.build, qa_run: r2.qa }, r2.c)).ok, true);
});

const scan = (files, opts = {}) => { const d = tmp('gs-b26-scan-'); for (const [f, t] of Object.entries(files)) w(path.join(d, f), t); return scanBridges(d, opts); };
const opener = (r, id) => r.openers.find((o) => o.id === id);
test('T-B26-SCAN (F2): each kind of opener and gate, as the games write them', () => {
  // Popcorn / Windup: ?dev=1 parsed from location.search, a match arm and a lookup, no guard: ungated
  const pop = scan({ 'web.gd': 'static func search() -> String:\n\treturn str(JavaScriptBridge.eval("location.search"))\n', 'route.gd': 'func parse(q: String) -> Dictionary:\n\tvar out := {"dev": false}\n\tfor k in q.split("&"):\n\t\tmatch k:\n\t\t\t"dev":\n\t\t\t\tout["dev"] = true\n\treturn out\n',
    'bridge.gd': 'func attach() -> void:\n\te2e = bool(JavaScriptBridge.eval("!!window.POPCORN_E2E", true))\nfunc dev_allowed(route: Dictionary) -> bool:\n\treturn e2e or route.get("dev", false)\n' });
  assert.equal(pop.ok, false); assert.equal(opener(pop, 'url:dev').state, 'ungated');
  assert.deepEqual([opener(pop, 'page:POPCORN_E2E').state, opener(pop, 'page:POPCORN_E2E').gate.kind], ['gated', 'page-script']);
  // Momonium: only a window global set by the page before the engine starts
  const momo = scan({ 'web_bridge.gd': 'func attach() -> void:\n\te2e = bool(JavaScriptBridge.eval("!!window.MOMONIUM_E2E", true))\n\tvar t := OS.get_environment("MOMO_CAL")\n' });
  assert.equal(momo.ok, true); assert.equal(opener(momo, 'env:MOMO_CAL').gate.kind, 'environment');
  // ...unless the page's own shell sets it from the address
  const shelled = scan({ 'web_bridge.gd': 'func a() -> void:\n\tvar e := bool(JavaScriptBridge.eval("!!window.MOMONIUM_E2E", true))\n' }, { shell: '<script>if (new URLSearchParams(location.search).has("e2e")) window.MOMONIUM_E2E = true;</script>' });
  assert.equal(opener(shelled, 'page:MOMONIUM_E2E').state, 'ungated');
  // a debug-build guard, an early return on a false constant, and a flag with no address read at all
  const addr = 'func u() -> String:\n\treturn str(JavaScriptBridge.eval("location.search"))\n';
  assert.equal(opener(scan({ 'a.gd': addr, 'b.gd': 'func f(q: Dictionary) -> void:\n\tif OS.is_debug_build():\n\t\tvar d = q.get("dev")\n' }), 'url:dev').state, 'gated');
  const early = scan({ 'a.gd': addr, 'b.gd': 'const QA_BRIDGE := false\nfunc f(q: Dictionary) -> void:\n\tif not QA_BRIDGE:\n\t\treturn\n\tvar d = q.get("qa")\n' });
  assert.deepEqual([opener(early, 'url:qa').state, opener(early, 'url:qa').gate.name], ['off', 'QA_BRIDGE']);
  assert.equal(opener(scan({ 'b.gd': 'func f(args: Dictionary) -> void:\n\tvar d = args.get("dev")\n' }), 'url:dev').gate.kind, 'no-address');
  // a comment, a dictionary entry and an argument are not reads of a flag
  const quiet = scan({ 'a.gd': addr, 'b.gd': '# open it with ?dev=1\nfunc f() -> void:\n\tvar s := {"fixture": true}\n\tsave_now("dev")\n' });
  assert.deepEqual(quiet.openers.map((o) => o.id), ['address:a.gd:2'], 'no flag read; the address read itself is the one opener (N1)');
  // a debug input action any player can press; one no script reads
  const keys = scan({ 'project.godot': '[application]\n\n[input]\n\ndebug_unlock={\n}\ndebug_unused={\n}\nmove_left={\n}\n', 'main.gd': 'func _input(e) -> void:\n\tif e.is_action_pressed("debug_unlock"):\n\t\tunlock_all()\n' });
  assert.deepEqual([opener(keys, 'input:debug_unlock').state, opener(keys, 'input:debug_unused').state, opener(keys, 'input:move_left')], ['ungated', 'gated', undefined]);
  // the game's own rule on a constant is checked even when no opener reads it (and a rule kept is no failure)
  const rule = scan({ 'defs.gd': '## Cheats for the tests. Must be false in any release.\nconst CHEATS := true\n## Must be true in every release.\nconst SAFE := true\n' });
  assert.deepEqual([rule.ok, rule.openers.length, rule.rules.map((r) => [r.const, r.ok])], [false, 0, [['CHEATS', false], ['SAFE', true]]]);
  assert.match(rule.summary, /CHEATS = true/);
  // what does not ship is not scanned: an export-excluded file, a nested project, a .gdignore folder
  const shipped = scan({ 'a.gd': addr, 'tests/t.gd': 'func f(q) -> void:\n\tq.get("dev")\n', 'lab/project.godot': '', 'lab/b.gd': 'func f(q) -> void:\n\tq.get("dev")\n', 'docs/.gdignore': '', 'docs/c.gd': 'func f(q) -> void:\n\tq.get("dev")\n' }, { excluded: (r) => r.startsWith('tests/') });
  assert.deepEqual(shipped.openers.map((o) => o.id), ['address:a.gd:2'], shipped.summary);
});

/** A Corn-shaped game made of exactly the lines Studio's declarations were reviewed with (N1: a declaration names the
 *  read sites it covers and pins every line that touches them). */
function cornLike({ extra = '', debugSays = '## The developer\'s window. READ-ONLY: it observes Sim\n', devBridge = 'false' } = {}) {
  const [addrDecl] = DECLARED['quadrillion-corn'];
  return {
    'scripts/Defs.gd': `## Must be false in any release candidate.\nconst DEV_BRIDGE := ${devBridge}\nconst FIXTURE_FLAG := "qa=fixture"\n`,
    'scripts/Debug.gd': `extends CanvasLayer\n${debugSays}`,
    'scripts/Main.gd': ['extends Node', 'const Defs = preload("res://scripts/Defs.gd")', 'var _url_flags: String = ""', 'var fixture_mode := false', 'func _ready() -> void:',
      '\t_url_flags = _read_url_flags()', '\tfixture_mode = Defs.DEV_BRIDGE and (_url_flags.contains(Defs.FIXTURE_FLAG) or OS.has_environment("QC_FIXTURE"))',
      '\tvar dflag: String = _flag_value("debug")', '\tdbg.setup(self, dflag != "", dflag == "1")', extra, '## The address the page was opened with.', 'func _read_url_flags() -> String:',
      '\tif OS.has_feature("web"):', `\t\t${addrDecl.sites[0]}`, '\treturn " ".join(OS.get_cmdline_user_args())', 'func _flag_value(key: String) -> String:', '\tvar q: String = _url_flags', '\treturn q', ''].join('\n'),
  };
}
test('T-B26-DECLARED (F2, N1): Corn\'s address read and ?debug= view are declared only while every line that touches them is the reviewed one', () => {
  const held = scan(cornLike(), { project: 'quadrillion-corn' });
  assert.equal(held.ok, true, held.summary); assert.deepEqual(held.stale_declarations, []);
  assert.deepEqual([opener(held, 'url:debug').role, held.openers.find((o) => o.kind === 'address').role, opener(held, 'url:qa=fixture').state], ['view', 'enumerated', 'off']);
  // the game no longer says read-only: the view is stale, its opener judged (ungated)
  const says = scan(cornLike({ debugSays: '## It can grant corn now.\n' }), { project: 'quadrillion-corn' });
  assert.deepEqual([opener(says, 'url:debug').role, opener(says, 'url:debug').state, says.ok], ['bridge', 'ungated', false]);
  // the re-review's S12: a second, writing use of ?debug= — not a declared site, and a new line touching what is pinned
  const s12 = scan(cornLike({ extra: '\tif _flag_value("debug") == "rich":\n\t\tsim.corn += 1000000000' }), { project: 'quadrillion-corn' });
  assert.equal(s12.ok, false); assert.equal(opener(s12, 'url:debug').role, 'bridge'); assert.equal(s12.openers.find((o) => o.kind === 'address').role, 'bridge');
  assert.ok(s12.stale_declarations.some((d) => d.covers === 'address' && d.added.some((l) => /rich/.test(l))), JSON.stringify(s12.stale_declarations));
  // any other new use of the address Corn read (a flag outside the flag words): the address read is no longer enumerated
  const more = scan(cornLike({ extra: '\tif _url_flags.contains("godmode"):\n\t\tunlock_all()' }), { project: 'quadrillion-corn' });
  assert.deepEqual([more.ok, more.openers.find((o) => o.kind === 'address').state, more.openers.find((o) => o.kind === 'address').role], [false, 'unknown', 'bridge']);
  // a read of ?debug= at a site the declaration does not name, its pinned lines untouched: not covered
  const site = scan({ ...cornLike(), 'scripts/Other.gd': 'func f(q: Dictionary) -> void:\n\tvar d2 = q.get("debug")\n' }, { project: 'quadrillion-corn' });
  assert.deepEqual([site.ok, opener(site, 'url:debug').role, site.stale_declarations], [false, 'bridge', []]);
  assert.equal(scan(cornLike(), { project: 'popcorn-glory' }).ok, false, 'a declaration is per game');
  assert.equal(scan(cornLike({ devBridge: 'true' }), { project: 'quadrillion-corn' }).ok, false, 'declared or not, the fixture behind a true DEV_BRIDGE is live');
});

/** A real game read in place, as build.inspect reads it, with the page it ships (its deployed game page, else none). */
function realGame(dir, project) {
  const root = path.join(REPO, dir); if (!fs.existsSync(path.join(root, 'project.godot'))) return null;
  const preset = readProject(root).exports.find((e) => e.platform === 'Web') ?? { exclude_filter: '' };
  const vj = path.join(REPO, 'docs', project, 'version.json'); let shell = '';
  if (fs.existsSync(vj)) { const pg = path.join(REPO, 'docs', project, JSON.parse(fs.readFileSync(vj, 'utf8')).pack.replace(/\.pck$/, '.html')); if (fs.existsSync(pg)) shell = fs.readFileSync(pg, 'utf8'); }
  return scanBridges(root, { project, excluded: excludePredicate(preset.exclude_filter), shell });
}
test('T-B26-REAL-GAMES (F2, N1): the real games\' bridges are found where they are, read-only; the fail-closed scan keeps every verdict', () => {
  const corn = realGame('quadrillion-corn', 'quadrillion-corn');
  if (corn) {
    const fx = opener(corn, 'url:qa=fixture'); const rule = corn.rules.find((r) => r.const === 'DEV_BRIDGE');
    assert.equal(fx.gate?.name, 'DEV_BRIDGE', 'Corn\'s fixture flag is gated by DEV_BRIDGE');
    assert.equal(fx.state, fx.gate.value ? 'live' : 'off'); assert.equal(rule.ok, rule.actual === false); assert.equal(corn.ok, rule.actual === false, corn.summary);
    assert.deepEqual([opener(corn, 'url:debug')?.role, corn.openers.filter((o) => o.kind === 'address').map((o) => o.role)], ['view', ['enumerated']]);
    assert.deepEqual(corn.stale_declarations, [], 'Studio\'s declarations about Corn still match its code: re-review them when it changes');
  }
  for (const [dir, project] of [['popcorn-glory', 'popcorn-glory'], ['windup', 'windup'], ['momonium/experiments', 'momonium-experiments']]) {
    const g = realGame(dir, project); if (!g) continue;
    assert.equal(opener(g, 'url:dev')?.state, 'ungated', project); assert.equal(g.ok, false, project);
    assert.ok(g.openers.some((o) => o.kind === 'address' && o.state === 'unknown'), `${project}: its address read is an opener of its own`);
  }
  const momo = realGame('momonium', 'momonium');
  if (momo) {
    assert.equal(momo.ok, true, momo.summary); assert.equal(opener(momo, 'page:MOMONIUM_E2E')?.state, 'gated');
    assert.deepEqual(momo.openers.filter((o) => ['address', 'page-address'].includes(o.kind)).map((o) => o.role), momo.page_address_reads.length ? ['feature', 'feature'] : ['feature']);
    assert.deepEqual(momo.stale_declarations, []);
  }
  const motorio = realGame('motorio', 'motorio'); if (motorio) { assert.equal(opener(motorio, 'input:debug_unlock')?.state, 'ungated'); assert.equal(motorio.ok, false); }
  for (const [dir, project] of [['nowhere', 'nowhere'], ['gamo-studio/reference/sandbox', 'gamo-studio-reference-sandbox']]) { const g = realGame(dir, project); if (g) assert.equal(g.ok, true, `${project}: ${g.summary}`); }
});

test('T-B26-PACK (F5): the forbidden paths match what a pack holds (no res:// prefix); an unreadable pack fails, never "0 files, clean"', async () => {
  assert.deepEqual(forbiddenIn(['tests/unit_rules.gdc', 'res://tests/unit_rules.gd.remap', 'studio/runner.gd', 'scripts/adapter.gdc', 'gamo-studio/x.json']).length, 5);
  assert.deepEqual(forbiddenIn(['scripts/main.gdc', 'assets/contests/a.png', '.godot/global_script_class_cache.cfg', 'project.binary']), []);
  assert.equal(readPack('/nonexistent.pck').readable, false);
  const repo = toyRepo(); const home = tmp('gs-b26-home-');
  const T = await call('build.export', { project: 'toy' }, { home, repo, sessions: sessions({ extra: [{ path: 'tests/unit_rules.gdc', data: 'x' }] }) });
  assert.equal(T.result.ok, false); assert.match(T.result.manifest.pack.forbidden[0], /^tests\/unit_rules\.gdc/);
  const VT = await call('build.verify', { project: 'toy', build: T.result.build, browser: false }, { home, repo });
  assert.equal(VT.result.checks.find((k) => k.id === 'pack').ok, false);
  const X = await call('build.export', { project: 'toy' }, { home, repo, sessions: sessions({ corrupt: true }) });
  assert.deepEqual([X.result.ok, X.result.manifest.pack.readable, X.result.manifest.pack.files], [false, false, 0]);
  const VX = await call('build.verify', { project: 'toy', build: X.result.build, browser: false }, { home, repo });
  assert.match(VX.result.checks.find((k) => k.id === 'pack').detail, /could not be read/);
  sealVerify(home, X.result.build);
  assert.equal(gatesOf(await call('release.verify', { project: 'toy', build: X.result.build }, { home, repo }))['pack-clean'].ok, false);
  const suite = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'qa', 'suites', 'release.json'), 'utf8'));
  assert.ok(!JSON.stringify(suite).includes('res://tests/'), 'the reference QA suite forbids what a pack can hold');
});

test('T-B26-RECORD (F3, F7): release.verify opens the sealed verification; browser:false, a forged line, a missing or changed record and a second manifest line do not pass', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const { c, build, qa } = await releasable(repo, home);
  const rv = async () => gatesOf(await call('release.verify', { project: 'toy', build, qa_run: qa }, c));
  const V = await call('build.verify', { project: 'toy', build, browser: false }, c);   // F3: no browser
  assert.deepEqual([V.result.ok, V.result.full], [true, false]);
  assert.match((await rv())['build-verified'].detail, /browser: false/);
  const f = sealVerify(home, build); assert.equal((await rv())['build-verified'].ok, true);
  appendJournal(home, { build, verify: 'verify-forged.json', verify_sha256: 'x', ok: true });   // F7 G1
  assert.match((await rv())['build-verified'].detail, /not a verification record/);
  appendJournal(home, { build, verify: 'verify-1765000000000.json', verify_sha256: 'x', ok: true, full: true });
  assert.match((await rv())['build-verified'].detail, /missing/);
  const g = sealVerify(home, build); fs.chmodSync(g, 0o644); const rec = JSON.parse(fs.readFileSync(g, 'utf8')); rec.browser = null; fs.writeFileSync(g, JSON.stringify(rec));
  assert.match((await rv())['build-verified'].detail, /not the one build.verify sealed/);
  const h = sealVerify(home, build, { browser: { ...PASSED, viewports: PASSED.viewports.slice(0, 1) } });
  assert.match((await rv())['build-verified'].detail, /did not pass on mobile/, 'a desktop-only record (re-review N6: /mobile/ alone also matched the passing detail)');
  sealVerify(home, build, { manifest: 'f'.repeat(64) });   // a record of this build bound to another manifest (re-review MD1)
  assert.match((await rv())['build-verified'].detail, /another build or manifest/);
  fs.rmSync(sealVerify(home, build)); assert.match((await rv())['build-verified'].detail, /missing/);   // G3
  assert.ok(f && h);
  // G4b: the manifest changed, then one line with its new hash appended: two manifest lines for one build
  const mf = path.join(home, 'runs', build, 'artifacts', 'build.json'); fs.chmodSync(mf, 0o644); const m = JSON.parse(fs.readFileSync(mf, 'utf8')); m.label = 'tampered'; fs.writeFileSync(mf, JSON.stringify(m));
  const r = await call('release.verify', { project: 'toy', build, qa_run: qa }, c); assert.equal(r.error.code, 'E_CHECK_FAILED'); assert.match(r.error.message, /not the one build.export recorded/);
  appendJournal(home, { build, manifest_sha256: sha(fs.readFileSync(mf)) });
  assert.match((await call('release.verify', { project: 'toy', build, qa_run: qa }, c)).error.message, /records 2 manifests/);
});

test('T-B26-BROWSERGATE (F3): only a passed browser check on desktop and mobile, with the engine started and frames running, counts', () => {
  assert.equal(browserGate(null).ok, false); assert.equal(browserGate({ status: 'unsupported', reason: 'no chromium' }).ok, false);
  assert.equal(browserGate({ status: 'failed', viewports: [] }).ok, false); assert.equal(browserGate(PASSED).ok, true);
  assert.equal(browserGate({ ...PASSED, viewports: PASSED.viewports.map((v) => ({ ...v, running: false })) }).ok, false);
  assert.equal(browserGate({ ...PASSED, viewports: PASSED.viewports.map((v) => ({ ...v, engine_started: false })) }).ok, false);
});

test('T-B26-QA (F6) and T-B26-LEFT-OUT: no QA run, a failed one, one that left a check out and another commit\'s block the release', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const { c, build } = await releasable(repo, home);
  const head = git(repo, 'rev-parse', 'HEAD').trim();
  const none = gatesOf(await call('release.verify', { project: 'toy', build }, c)); assert.equal(none['qa-gate'].ok, false);
  const failed = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: sealQa(home, { commit: head, status: 'failed' }) }, c)); assert.equal(failed['qa-gate'].ok, false);
  const other = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: sealQa(home, { commit: 'f'.repeat(40) }) }, c)); assert.equal(other['same-commit'].ok, false);
  // a run that left a required check out decides nothing, and one from before Studio wrote that down says so (T-B26-LEFT-OUT, the final audit's H4)
  const part = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: sealQa(home, { commit: head, left_out: ['functional/first-minute'] }) }, c)); assert.equal(part['qa-gate'].ok, false); assert.match(part['qa-gate'].detail, /left out 1 required checks: functional\/first-minute/);
  const old = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: sealQa(home, { commit: head, left_out: null }) }, c)); assert.equal(old['qa-gate'].ok, false); assert.match(old['qa-gate'].detail, /does not say/);
  const dirtyQa = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: sealQa(home, { commit: head, eligible: false }) }, c)); assert.equal(dirtyQa['same-commit'].ok, false);
});

test('T-B26-VERSION (F8, F15): the build must carry the deployed version bumped; minor and major need the owner\'s recorded request', async () => {
  const repo = toyRepo({ version: '0.2.3' }); const home = tmp('gs-b26-home-'); const { c, build, qa } = await releasable(repo, home);
  const g = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: qa }, c));
  assert.deepEqual([g.version.ok, g.version.detail.expected], [false, '0.2.4'], 'the deployed version itself is not a release');
  w(path.join(repo, 'toy', 'project.godot'), PROJECT('Toy', '0.3.0')); git(repo, 'commit', '-q', '-am', 'minor');
  const r = await releasable(repo, home);
  assert.equal(gatesOf(await call('release.verify', { project: 'toy', build: r.build, qa_run: r.qa }, r.c)).version.ok, false, 'a minor bump is not the default');
  assert.equal(gatesOf(await call('release.verify', { project: 'toy', build: r.build, qa_run: r.qa, bump: 'minor' }, r.c)).version.ok, false, 'not without the owner');
  assert.equal((await call('release.verify', { project: 'toy', build: r.build, qa_run: r.qa, bump: 'minor', owner_request: 'https://github.com/7bvcxz/gamo/issues/1' }, r.c)).ok, true);
  assert.deepEqual([parseVersion('0.1.12-rc'), parseVersion('1.0'), parseVersion('0.1.12')], [null, [1, 0, 0], [0, 1, 12]]);
  const P = (i) => call('release.plan', { project: 'toy', ...i }, { home, repo });
  const up = (await P({})).result; assert.deepEqual([up.version.now, up.version.deployed, up.version.next, up.releasable], ['0.3.0', '0.2.3', '0.2.4', false], 'what the gate would refuse is not planned'); assert.match(up.why_not, /0\.3\.0 stands above 0\.2\.4, the patch bump of the deployed 0\.2\.3.*owner/); assert.match(up.deploy.steps[0], /settle the version first/); assert.match(up.gates.find((x) => x.id === 'version').how, /stands above/);
  assert.equal((await P({ bump: 'minor' })).error.code, 'E_SCHEMA');
  assert.match((await P({ bump: 'major', owner_asked: true })).error.message, /not a record/);
  // pushed twice and never deployed: what the plan names is what the gate takes (Step 28 release QA round 5)
  const twice = toyRepo({ version: '0.2.3' }); w(path.join(twice, 'toy', 'project.godot'), PROJECT('Toy', '0.2.5')); git(twice, 'commit', '-q', '-am', 'two pushes later'); const th = tmp('gs-b26-home-');
  const tp = (await call('release.plan', { project: 'toy' }, { home: th, repo: twice })).result; assert.deepEqual([tp.version.now, tp.version.deployed, tp.version.next], ['0.2.5', '0.2.3', '0.2.5']); assert.match(tp.deploy.steps[0], /0\.2\.5 already, above the deployed 0\.2\.3/);
  const t2 = await releasable(twice, th); assert.equal(gatesOf(await call('release.verify', { project: 'toy', build: t2.build, qa_run: t2.qa }, t2.c)).version.ok, true, 'a later patch is a bump of the deployed one');
  w(path.join(twice, 'toy', 'project.godot'), PROJECT('Toy', '0.2.2')); git(twice, 'commit', '-q', '-am', 'back'); const t3 = await releasable(twice, th);
  assert.equal(gatesOf(await call('release.verify', { project: 'toy', build: t3.build, qa_run: t3.qa }, t3.c)).version.ok, false, 'an earlier one is not');
  // the deployed version itself is no plan, and a minor counts from what is deployed, wherever the source stands
  assert.equal((await call('release.plan', { project: 'toy' }, { home: th, repo: twice })).result.version.next, '0.2.4');
  w(path.join(twice, 'toy', 'project.godot'), PROJECT('Toy', '0.5.0')); const over = (await call('release.plan', { project: 'toy', bump: 'minor', owner_request: 'decision dec-0042' }, { home: th, repo: twice })).result; assert.deepEqual([over.version.next, over.releasable], ['0.3.0', false], 'and nobody is told to lower a version'); assert.doesNotMatch(over.deploy.steps[0], /bump application/);
  w(path.join(twice, 'toy', 'project.godot'), PROJECT('Toy', '0.2.9')); assert.equal((await call('release.plan', { project: 'toy', bump: 'minor', owner_request: 'decision dec-0042' }, { home: th, repo: twice })).result.releasable, true);
  const pm = await P({ bump: 'major', owner_request: 'decision dec-0042' }); assert.deepEqual([pm.result.version.next, pm.result.version.owner_request], ['1.0.0', 'decision dec-0042']);
  assert.equal(pm.result.qa_gate.declared, false);
  for (const [v, why] of [[null, /not set/], ['0.1.12-rc', /not MAJOR/]]) {
    const rp = toyRepo({ version: v }); const p = await call('release.plan', { project: 'toy' }, { home, repo: rp });
    assert.deepEqual([p.result.releasable, p.result.version.next], [false, null]); assert.match(p.result.why_not, why);
  }
});

test('T-B26-ROLLBACK (F8, F14): no rehearsal, a stale one and a damaged restore block; links are kept and counted; the candidate must be as built', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const c = { home, repo, sessions: sessions() };
  const E = await call('build.export', { project: 'toy' }, c); const build = E.result.build; sealVerify(home, build);
  const qa = sealQa(home, { commit: git(repo, 'rev-parse', 'HEAD').trim() });
  const rv = async () => gatesOf(await call('release.verify', { project: 'toy', build, qa_run: qa }, c)).rollback;
  assert.match((await rv()).detail, /no rollback rehearsal/);
  fs.symlinkSync('version.json', path.join(repo, 'docs', 'toy', 'latest.json'));
  const R = await call('release.rehearse', { project: 'toy', build }, c);
  assert.deepEqual([R.result.ok, R.result.steps[0].links], [true, 1]); assert.equal((await rv()).ok, true);
  w(path.join(repo, 'docs', 'toy', 'extra.txt'), 'deployed since'); assert.match((await rv()).detail, /changed since the rehearsal/);
  const bad = await call('release.rehearse', { project: 'toy', build }, { ...c, testHooks: { rehearseRestored: (site) => fs.writeFileSync(path.join(site, 'version.json'), '{}') } });
  assert.deepEqual([bad.result.ok, bad.result.rollback.restored_identical], [false, false]); assert.match((await rv()).detail, /did not restore/);
  const web = path.join(home, 'runs', build, 'artifacts', 'web'); fs.chmodSync(path.join(web, 'index.js'), 0o644); fs.writeFileSync(path.join(web, 'index.js'), '// changed\n');
  const changed = await call('release.rehearse', { project: 'toy', build }, c);
  assert.deepEqual([changed.result.ok, changed.result.steps[2].as_built], [false, false]);
  assert.equal(gatesOf(await call('release.verify', { project: 'toy', build, qa_run: qa }, c)).outputs.ok, false, 'release.verify hashes the outputs again');
  const t = hashTree(path.join(repo, 'docs', 'toy')); assert.deepEqual(t.find((x) => x.path === 'latest.json'), { path: 'latest.json', link: 'version.json' });
  // a public game's rehearsal over a build (not over docs/ as deployed) does not count (re-review MD6)
  const r3 = toyRepo(); const h3 = tmp('gs-b26-home-'); const c3 = { home: h3, repo: r3, sessions: sessions() };
  const A = await call('build.export', { project: 'toy' }, c3); const B = await call('build.export', { project: 'toy' }, c3); sealVerify(h3, A.result.build);
  assert.equal((await call('release.rehearse', { project: 'toy', build: A.result.build, current: B.result.build }, c3)).result.ok, true);
  assert.match(gatesOf(await call('release.verify', { project: 'toy', build: A.result.build, qa_run: sealQa(h3, { commit: git(r3, 'rev-parse', 'HEAD').trim() }) }, c3)).rollback.detail, /rehearsed over a build/);
});

test('T-B26-PROJECT (F12): another project\'s build is refused with E_SCHEMA by release.verify, release.rehearse and build.verify', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const c = { home, repo, sessions: sessions() };
  const E = await call('build.export', { project: 'toy-lab' }, c); assert.equal(E.ok, true, JSON.stringify(E.error));
  for (const id of ['release.verify', 'release.rehearse', 'build.verify', 'release.check-deployed']) { const r = await call(id, { project: 'toy', build: E.result.build }, c); assert.equal(r.error?.code, 'E_SCHEMA', `${id}: ${JSON.stringify(r.error)}`); }
  const RV = await call('release.verify', { project: 'toy-lab', build: E.result.build }, c);   // its own project: gates, and never ready
  assert.equal(RV.error.code, 'E_CHECK_FAILED');
});

const TOY_BRIDGE = { 'scripts/bridge.gd': 'extends Node\nvar e2e := false\nfunc attach() -> void:\n\te2e = bool(JavaScriptBridge.eval("!!window.TOY_E2E", true))\n' };
test('T-B26-DEPLOYED (F8, N3, N5): release.check-deployed holds what deploy-web.sh wrote — pack, page, runner, loader, engine and every page — against the release-verified build', async () => {
  const repo = toyRepo({ files: TOY_BRIDGE }); const home = tmp('gs-b26-home-'); const { c, build, qa } = await releasable(repo, home);
  const web = path.join(home, 'runs', build, 'artifacts', 'web'); const docs = path.join(repo, 'docs', 'toy');
  const check = (opts = {}) => call('release.check-deployed', { project: 'toy', build, browser: false, ...opts }, c);
  assert.equal((await call('release.verify', { project: 'toy', build, qa_run: qa }, c)).ok, true);   // before the deploy, as RELEASE.md orders it
  deployWeb(repo, web);
  const ok = await check(); assert.equal(ok.ok, true, JSON.stringify(ok.error?.details?.checks?.filter((k) => !k.ok)));
  assert.deepEqual(ok.result.checks.map((k) => k.id), ['release-verified', 'pack-files', 'version', 'page', 'runner', 'loader', 'files', 'engine', 'bridges']);
  // N3: the page carries a script the verified build did not (an uncommitted head_include at deploy time): the page and
  // the runner made from it differ, and the scan finds the bridge's global set from the address
  deployWeb(repo, web, { edit: (e) => { const f = path.join(e, 'index.html'); fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('\t<body>', '\t<head><script>if (new URLSearchParams(location.search).has(\'e2e\')) window.TOY_E2E = true;</script></head>\n\t<body>')); } });
  const head = await check(); assert.deepEqual(failedChecks(head), ['page', 'runner', 'bridges']); assert.match(head.error.details.checks.find((k) => k.id === 'bridges').detail, /page:TOY_E2E ungated/);
  deployWeb(repo, web);
  const tamper = async (file, id, change) => { const f = path.join(repo, 'docs', file); const was = fs.readFileSync(f); fs.writeFileSync(f, change(was)); const r = await check(); fs.writeFileSync(f, was); assert.deepEqual(failedChecks(r), [id], `${file}: ${JSON.stringify(failedChecks(r))}`); return r; };
  await tamper('toy/runner-v2.html', 'runner', (b) => `${b}<!-- -->`);
  await tamper('toy/index.html', 'loader', (b) => String(b).replace('location.replace(target)', 'location.replace(target + "&dev=1")'));
  await tamper('toy/version.json', 'loader', (b) => String(b).replace('"page":"runner-v2.html"', '"page":"runner-v2.html", "x": 1'));
  await tamper('toy/index.png', 'files', () => 'another icon');
  const engineJs = fs.readdirSync(path.join(repo, 'docs', 'engine')).find((f) => /^engine-[0-9a-f]{12}\.js$/.test(f)); await tamper(`engine/${engineJs}`, 'engine', () => '// another engine\n');
  // another page deployed beside the game that names the bridge's global (it can set it on the game in a frame)
  fs.writeFileSync(path.join(docs, 'harness.html'), '<iframe id="g" src="runner-v2.html"></iframe><script>document.getElementById("g").contentWindow.TOY_E2E = true;</script>');
  const harness = await check(); assert.deepEqual(failedChecks(harness), ['bridges']); assert.match(harness.error.details.checks.find((k) => k.id === 'bridges').detail, /harness\.html: other-page:harness\.html:TOY_E2E ungated/);
  fs.rmSync(path.join(docs, 'harness.html'));
  // a page named like the previous build deploy-web.sh keeps is listed, and scanned like any other page
  fs.writeFileSync(path.join(docs, 'game-aaaaaaaaaaaa.html'), '<script>window.TOY_E2E = true;</script>');
  const keptPage = await check(); assert.deepEqual(failedChecks(keptPage), ['bridges']); fs.rmSync(path.join(docs, 'game-aaaaaaaaaaaa.html'));
  assert.ok(ok.result.checks.find((k) => k.id === 'bridges').detail.kept_previous_build.length >= 1, 'the build the toy repository was deployed with is kept, and listed');
  // the pack's files in another order (re-review MD21), its content and its version changed
  const dv = JSON.parse(fs.readFileSync(path.join(docs, 'version.json'), 'utf8')).pack; const pk = path.join(docs, dv);
  const entries = (f) => { const p = readPck(f); const b = fs.readFileSync(f); return p.entries.map((e) => ({ path: e.path, data: b.subarray(e.offset, e.offset + e.size) })); };
  const orig = fs.readFileSync(pk); writePck(pk, entries(pk).reverse());
  const order = await check(); assert.deepEqual(failedChecks(order), ['pack-files']); assert.equal(order.error.details.checks.find((k) => k.id === 'pack-files').detail.order_only, true);
  fs.writeFileSync(pk, orig);
  const repack = (change) => deployWeb(repo, web, { edit: (e) => writePck(path.join(e, 'index.pck'), entries(path.join(e, 'index.pck')).map(change)) });
  repack((x) => (x.path === 'data/content.json' ? { ...x, data: '{"price": 4}\n' } : x));
  const content = await check(); assert.deepEqual(failedChecks(content), ['pack-files']); assert.deepEqual(content.error.details.checks[1].detail.differ, ['data/content.json']);
  repack((x) => (x.path === 'project.binary' ? { ...x, data: projectBinary({ 'application/config/version': '9.9.9' }) } : x));
  assert.deepEqual(failedChecks(await check()), ['pack-files', 'version']);
  // N5: a build release.verify never let through is not checked as a release, however faithful its deploy
  const E2 = await call('build.export', { project: 'toy' }, c); deployWeb(repo, path.join(home, 'runs', E2.result.build, 'artifacts', 'web'));
  const blocked = await call('release.check-deployed', { project: 'toy', build: E2.result.build, browser: false }, c);
  assert.deepEqual(failedChecks(blocked), ['release-verified']); assert.match(blocked.error.details.checks[0].detail, /never ran/);
  // the deployed page in Chromium is part of the check (re-review MD3): the toy page is no game, so it fails there
  deployWeb(repo, web);
  const br = await call('release.check-deployed', { project: 'toy', build }, { ...c, testHooks: { browser: { drawTimeoutMs: 3000, settleMs: 1000, callMs: 3000 } } });
  assert.deepEqual(failedChecks(br), ['browser'], JSON.stringify(br.error?.details?.checks?.filter((k) => !k.ok)));
  assert.doesNotMatch(JSON.stringify(br.error.details.checks.find((k) => k.id === 'browser').detail), /did not start|no Chromium/, 'Chromium ran the page (a browser that did not start fails this gate for another reason)');
  assert.equal((await call('release.check-deployed', { project: 'toy-lab', build }, c)).error.code, 'E_UNSUPPORTED');
});

test('T-B26-INSPECT (N1): build.inspect scans the page the Web preset ships, its placeholders filled as the export fills them', async () => {
  const shell = '<html><head>$GODOT_HEAD_INCLUDE</head><body><script src="$GODOT_URL"></script><script>const t = new URLSearchParams(location.search).get("x");</script></body></html>';
  const repo = toyRepo({ files: { 'web/shell.html': shell, 'export_presets.cfg': `${PRESETS}\n[preset.0.options]\n\nhtml/custom_html_shell="res://web/shell.html"\nhtml/head_include="<script src=\\"https://cdn.example/x.js\\"></script>"\n` } });
  const I = await call('build.inspect', { project: 'toy' }, { repo }); const ids = I.result.bridges.openers.map((o) => o.id);
  assert.ok(ids.includes('page-src:https://cdn.example/x.js') && !ids.some((x) => /GODOT_URL/.test(x)), JSON.stringify(ids));
  assert.ok(ids.some((x) => /^page-address:/.test(x)), 'the custom shell\'s own address read is found');
  assert.equal(I.result.phone_orientation, 'portrait');
});

test('T-B26-MATRIX (F10): a nested project is in the matrix, deployed by its own script; build.inspect says so', async () => {
  const repo = toyRepo(); w(path.join(repo, 'docs', 'toy-lab', 'version.json'), '{}');
  const M = await call('build.matrix', {}, { repo }); const lab = M.result.projects.find((p) => p.project === 'toy-lab');
  assert.deepEqual([lab.kind, lab.public, lab.deployed, lab.deployed_by], ['nested', false, true, 'toy/lab/tools/deploy.sh']);
  const I = await call('build.inspect', { project: 'toy-lab' }, { repo });
  assert.match(I.result.why_not_public, /nested project of toy.*own script/); assert.doesNotMatch(I.result.why_not_public, /never deployed/);
  assert.equal(I.result.deploy.target, 'docs/toy-lab/');
});

test('T-B26-COMPARE (F6): two exports of one commit have the same inputs and outputs', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const c = { home, repo, sessions: sessions() };
  const A = await call('build.export', { project: 'toy' }, c); const B = await call('build.export', { project: 'toy' }, c);
  const C = await call('build.compare', { project: 'toy', a: A.result.build, b: B.result.build }, c);
  assert.deepEqual([C.result.same_inputs, C.result.same_outputs], [true, true]);
});

test('T-B26-SCRATCH (F9, F13): the acceptance removes write-once trees and gives a Godot it starts its own user folders', () => {
  const d = tmp('gs-b26-scratch-'); const t = path.join(d, 'home', 'toolchain', 'export_templates', '4.7.stable'); w(path.join(t, 'web.zip'), 'z');
  fs.chmodSync(path.join(t, 'web.zip'), 0o444); fs.chmodSync(t, 0o555); fs.chmodSync(path.dirname(t), 0o555);
  removeTree(path.join(d, 'home')); assert.equal(fs.existsSync(path.join(d, 'home')), false);
  const tpl = path.join(d, 'tpl', '4.7.stable'); w(path.join(tpl, 'version.txt'), '4.7.stable');
  const env = godotEnv(path.join(d, 'godot'), { templatesDir: tpl, base: { PATH: '/usr/bin', HOME: '/home/someone' } });
  for (const k of ['HOME', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME']) assert.ok(env[k].startsWith(path.join(d, 'godot')), k);
  assert.equal(fs.realpathSync(path.join(env.XDG_DATA_HOME, 'godot', 'export_templates', '4.7.stable')), fs.realpathSync(tpl));
  const src = fs.readFileSync(path.join(STUDIO_ROOT, 'tools', 'acceptance', 'release-e2e.mjs'), 'utf8');
  assert.ok(!/fs\.rmSync\(scratch/.test(src) && /removeTree\(scratch\)/.test(src), 'the acceptance removes its scratch with removeTree');
  assert.ok(!/spawnSync\(godot, \[[^\]]*\], \{ encoding: 'utf8', timeout: 600000 \}\)/.test(src) && /env: genv/.test(src), 'every Godot the acceptance starts gets the scratch environment');
  const ci = fs.readFileSync(path.join(STUDIO_ROOT, 'tools', 'ci', 'ci.sh'), 'utf8');
  assert.match(ci, /export XDG_DATA_HOME="\$GENV\/data" XDG_CONFIG_HOME="\$GENV\/config" XDG_CACHE_HOME="\$GENV\/cache"/, 'ci.sh scopes every Godot it starts');
  assert.match(ci, /chmod -R u\+w "\$OWN_HOME".*rm -rf "\$OWN_HOME"/, 'ci.sh removes the home it made (F11)');
  assert.match(fs.readFileSync(path.join(STUDIO_ROOT, '..', '.github', 'workflows', 'gamo-studio.yml'), 'utf8'), /\npermissions:\n {2}contents: read\n/, 'the workflow asks for read only (F11)');
});

// ---- the re-review (N1): the scanner fails closed. The re-review's sixteen synthetic open bridges (its probe p5, S1–S12)
// each block, each for its own reason; the controls that are really closed pass.
const ADDR = 'static func search() -> String:\n\treturn str(JavaScriptBridge.eval("location.search", true))\n';
const ADDR_GATED = 'const Defs = preload("res://defs.gd")\nstatic func search() -> String:\n\tif Defs.DEV_BRIDGE:\n\t\treturn str(JavaScriptBridge.eval("location.search", true))\n\treturn ""\n';
const states = (r) => Object.fromEntries(r.openers.map((o) => [o.id, o.state]));
test('T-B26-FAILCLOSED (N1): the re-review\'s sixteen open bridges block; a gate counts only where the read cannot run without it', () => {
  const E2E = { 'main.gd': 'func _ready() -> void:\n\tif bool(JavaScriptBridge.eval("!!window.GAME_E2E", true)):\n\t\topen_e2e()\n' };
  const cases = [
    // [id, files, scan options, the openers' states that must hold]
    ['S1 early return on a false constant runs the read', { 'web.gd': ADDR_GATED, 'defs.gd': 'const SHIPPING := false\nconst DEV_BRIDGE := false\n', 'main.gd': 'const Defs = preload("res://defs.gd")\nfunc _dev() -> void:\n\tif Defs.SHIPPING:\n\t\treturn\n\tif Web.search().contains("dev=1"):\n\t\topen_dev()\n' }, {}, { 'url:dev=1': 'live' }],
    ['S2 `not CONST and`', { 'web.gd': ADDR, 'defs.gd': 'const RELEASE_BUILD := false\n', 'main.gd': 'func _ready() -> void:\n\tif not Defs.RELEASE_BUILD and Web.search().contains("dev=1"):\n\t\topen_dev()\n' }, {}, { 'url:dev=1': 'live' }],
    ['S3 `or CONST`', { 'web.gd': ADDR, 'defs.gd': 'const VERBOSE_HUD := false\n', 'main.gd': 'func _ready() -> void:\n\tif Web.search().contains("dev=1") or Defs.VERBOSE_HUD:\n\t\topen_dev()\n' }, {}, { 'url:dev=1': 'ungated' }],
    ['S3b `CONST and X or read`: the or binds last', { 'web.gd': ADDR, 'defs.gd': 'const DEV_BRIDGE := false\n', 'main.gd': 'func _ready() -> void:\n\tif Defs.DEV_BRIDGE and Web.ready() or Web.search().contains("dev=1"):\n\t\topen_dev()\n' }, {}, { 'url:dev=1': 'ungated' }],
    ['S4 the else of a false constant', { 'web.gd': ADDR, 'defs.gd': 'const LEGACY_UI := false\n', 'main.gd': 'func _ready() -> void:\n\tif Defs.LEGACY_UI:\n\t\tbuild_legacy()\n\telse:\n\t\tif Web.search().contains("dev=1"):\n\t\t\topen_dev()\n' }, {}, { 'url:dev=1': 'live' }],
    ['S5 get_interface("location")', { 'web.gd': 'static func search() -> String:\n\tvar loc: JavaScriptObject = JavaScriptBridge.get_interface("location")\n\treturn str(loc.search)\n', 'main.gd': 'func _ready() -> void:\n\tif Web.search().contains("dev=1"):\n\t\topen_dev()\n' }, {}, { 'address:web.gd:2': 'unknown', 'url:dev=1': 'ungated' }],
    ['S6 cheats=1', { 'web.gd': ADDR, 'main.gd': 'func _ready() -> void:\n\tif Web.search().contains("cheats=1"):\n\t\tunlock_all()\n' }, {}, { 'url:cheats=1': 'ungated', 'address:web.gd:2': 'unknown' }],
    ['S6b godmode (no flag word)', { 'web.gd': ADDR, 'main.gd': 'func _ready() -> void:\n\tif Web.search().contains("godmode"):\n\t\tunlock_all()\n' }, {}, { 'address:web.gd:2': 'unknown' }],
    ['S6c &dev=1', { 'web.gd': ADDR, 'main.gd': 'func _ready() -> void:\n\tif Web.search().contains("&dev=1"):\n\t\topen_dev()\n' }, {}, { 'url:dev=1': 'ungated' }],
    ['S7 a flag name in a var', { 'web.gd': ADDR, 'main.gd': 'var dev_key := "dev"\nfunc _ready() -> void:\n\tvar q := Web.params()\n\tif q.get(dev_key) == "1":\n\t\topen_dev()\n' }, {}, { 'address:web.gd:2': 'unknown' }],
    ['S8 one name, two constants, the qualifier naming neither', { 'web.gd': ADDR, 'defs.gd': 'const DEV_BRIDGE := true\n', 'zz_tool.gd': 'const DEV_BRIDGE := false\n', 'main.gd': 'func _ready() -> void:\n\tif Defs.DEV_BRIDGE and Web.search().contains("qa=fixture"):\n\t\topen_fixture()\n' }, {}, { 'url:qa=fixture': 'ungated' }],
    ['S9 window["X"] = in the shell', E2E, { shell: '<script>window["GAME_E2E"] = new URLSearchParams(location.search).has("e2e");</script>' }, { 'page:GAME_E2E': 'ungated' }],
    ['S9b Object.assign(window, {X})', E2E, { shell: '<script>Object.assign(window, {GAME_E2E: location.search.includes("e2e")});</script>' }, { 'page:GAME_E2E': 'ungated', 'page-computed:index.html:1': 'unknown' }],
    ['S9c globalThis.X =', E2E, { shell: '<script>globalThis.GAME_E2E = location.search.includes("e2e");</script>' }, { 'page:GAME_E2E': 'ungated' }],
    ['S10 the query string as engine arguments', { 'main.gd': 'func _ready() -> void:\n\tif OS.get_cmdline_user_args().has("--dev"):\n\t\topen_dev()\n' }, { shell: '<script>const args = location.search.slice(1).split("&").map((a) => "--" + a); engine.startGame({args: ["--"].concat(args)});</script>' }, { 'url:dev': 'ungated', 'page-address:index.html:1': 'unknown' }],
    ['S11 the else arm of a ternary', { 'web.gd': ADDR, 'defs.gd': 'const LOCKED := false\n', 'main.gd': 'func _ready() -> void:\n\tvar dev: bool = false if Defs.LOCKED else Web.search().contains("dev=1")\n\tif dev:\n\t\topen_dev()\n' }, {}, { 'url:dev=1': 'live' }],
    ['S12 Corn: a second, writing use of ?debug=', { 'scripts/web.gd': ADDR, 'scripts/Debug.gd': '## READ-ONLY: it observes Sim, the views and the HUD and writes none of them.\n', 'scripts/Main.gd': 'func _ready() -> void:\n\tvar dflag: String = _flag_value("debug")\n\tdbg.setup(self, dflag != "", dflag == "1")\n\tif _flag_value("debug") == "rich":\n\t\tsim.corn += 1000000000\n' }, { project: 'quadrillion-corn' }, { 'url:debug': 'ungated' }],
  ];
  for (const [id, files, opts, want] of cases) {
    const r = scan(files, opts); assert.equal(r.ok, false, `${id}: an open bridge passed (${r.summary})`);
    for (const [o, st] of Object.entries(want)) assert.equal(states(r)[o], st, `${id}: ${o} (${JSON.stringify(states(r))})`);
  }
  // closed: the address read and the flag both behind a false constant; the early return on a true one; a command-line
  // flag with nothing reading the address
  assert.equal(scan({ 'web.gd': ADDR_GATED, 'defs.gd': 'const DEV_BRIDGE := false\n', 'main.gd': 'const Defs = preload("res://defs.gd")\nfunc _ready() -> void:\n\tif Defs.DEV_BRIDGE and Web.search().contains("dev=1"):\n\t\topen_dev()\n' }).ok, true);
  const s1b = scan({ 'web.gd': ADDR_GATED, 'defs.gd': 'const SHIPPING := true\nconst DEV_BRIDGE := false\n', 'main.gd': 'const Defs = preload("res://defs.gd")\nfunc _dev() -> void:\n\tif Defs.SHIPPING:\n\t\treturn\n\tif Web.search().contains("dev=1"):\n\t\topen_dev()\n' });
  assert.deepEqual([s1b.ok, states(s1b)['url:dev=1']], [true, 'off']);
  assert.equal(scan({ 'main.gd': 'func _ready() -> void:\n\tif OS.get_cmdline_user_args().has("--dev"):\n\t\topen_dev()\n' }).ok, true);
  // fail closed: a flag behind a false constant, but the address read itself ungated — the read is an opener of its own
  const c1 = scan({ 'web.gd': ADDR, 'defs.gd': 'const DEV_BRIDGE := false\n', 'main.gd': 'func _ready() -> void:\n\tif Defs.DEV_BRIDGE and Web.search().contains("dev=1"):\n\t\topen_dev()\n' });
  assert.deepEqual([c1.ok, states(c1)['url:dev=1'], states(c1)['address:web.gd:2']], [false, 'off', 'unknown']);
  // the qualifier resolved where it points (a preload alias), not by the last file scanned
  assert.equal(states(scan({ 'web.gd': ADDR, 'defs.gd': 'const DEV_BRIDGE := true\n', 'zz.gd': 'const DEV_BRIDGE := false\n', 'main.gd': 'const Defs = preload("res://defs.gd")\nfunc _ready() -> void:\n\tif Defs.DEV_BRIDGE and Web.search().contains("qa=fixture"):\n\t\topen_fixture()\n' }))['url:qa=fixture'], 'live');
  // one guarded read does not gate the flag's other, unguarded read (re-review MD9); has_feature("web") is no debug guard (MD10)
  assert.equal(states(scan({ 'web.gd': ADDR, 'main.gd': 'func _ready() -> void:\n\tif OS.is_debug_build() and Web.search().contains("dev"):\n\t\tpass\n\tif Web.search().contains("dev"):\n\t\topen_dev()\n' }))['url:dev'], 'ungated');
  assert.equal(states(scan({ 'web.gd': ADDR, 'main.gd': 'func _ready() -> void:\n\tif OS.has_feature("web"):\n\t\tvar d = Web.params().get("dev")\n' }))['url:dev'], 'ungated');
  assert.equal(states(scan({ 'web.gd': ADDR, 'main.gd': 'func _ready() -> void:\n\tif not OS.is_debug_build():\n\t\tvar d = Web.params().get("dev")\n' }))['url:dev'], 'ungated', 'a negated debug check runs the read in a release build');
  // De Morgan on an early return: `if A or B: return` leaves the read under not A and not B
  assert.equal(states(scan({ 'web.gd': ADDR_GATED, 'defs.gd': 'const DEV_BRIDGE := false\nconst OPEN := false\n', 'main.gd': 'const Defs = preload("res://defs.gd")\nfunc _dev() -> void:\n\tif Defs.DEV_BRIDGE or not Defs.OPEN:\n\t\treturn\n\tvar d = Web.params().get("dev")\n' }))['url:dev'], 'off');
  // a page that sets a bridge's global for every player (no address read) is live
  assert.equal(states(scan(E2E, { shell: '<script>window.GAME_E2E = true;</script>' }))['page:GAME_E2E'], 'live');
  // a script the page loads from elsewhere cannot be read: unknown
  assert.equal(states(scan(E2E, { shell: '<script src="index.js"></script><script src="https://cdn.example/x.js"></script>' }))['page-src:https://cdn.example/x.js'], 'unknown');
});

// ---- the re-review (N4): the journal is chained; a replayed, edited or moved line is refused. Checksums, not
// authentication: what is refused is said, and so is what is not (RELEASE.md §2.5).
test('T-B26-CHAIN (N4): a passing line appended again, an edited line and a line out of order break the journal', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const { c, build, qa } = await releasable(repo, home);
  const file = path.join(home, 'builds', 'toy', 'builds.jsonl'); const rv = () => call('release.verify', { project: 'toy', build, qa_run: qa }, c);
  assert.equal((await rv()).ok, true);
  const good = fs.readFileSync(file, 'utf8'); const passing = good.split('\n').find((l) => l && JSON.parse(l).verify);
  await call('build.verify', { project: 'toy', build, browser: false }, c);   // a newer verification, which does not count
  assert.equal(gatesOf(await rv())['build-verified'].ok, false);
  fs.appendFileSync(file, `${passing}\n`);   // the re-review's R1: the older passing line again, verbatim
  const replay = await rv(); assert.equal(replay.error.code, 'E_CHECK_FAILED'); assert.match(replay.error.message, /broken at line \d+: sequence number/);
  fs.writeFileSync(file, good.replace(/"ok":true/, '"ok":false'));   // an earlier line edited in place
  assert.match((await rv()).error.message, /broken at line \d+: it does not follow/);
  const ls = good.split('\n').filter(Boolean); fs.writeFileSync(file, `${[ls[1], ls[0], ...ls.slice(2)].join('\n')}\n`);   // moved
  assert.match((await rv()).error.message, /broken at line 1/);
  assert.equal((await call('build.export', { project: 'toy' }, c)).error.code, 'E_CHECK_FAILED', 'a broken journal is not extended');
  fs.writeFileSync(file, `{"build":"legacy","manifest_sha256":"x"}\n${good}`);   // lines from before the chain, first: ignored
  assert.equal((await rv()).ok, true);
  fs.appendFileSync(file, '{"build":"x","verify":"verify-1.json"}\n');   // an unchained line after the chain: refused
  assert.match(readJournal(file).broken.why, /without a sequence number/);
});

// ---- the re-review (N4, R3): a dirty build's manifest rewritten clean, its journal line rewritten in place — the pack
// still carries the seeded change, and same-source compares the pack's verbatim files with the QA commit's tree
test('T-B26-VERBATIM (N4): a manifest rewritten clean over a pack built from other files fails same-source', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const c = { home, repo, sessions: sessions() };
  const A = await call('build.export', { project: 'toy' }, c);
  w(path.join(repo, 'toy', 'data', 'content.json'), '{"price": 4}\n');
  const D = await call('build.export', { project: 'toy', include_dirty: true }, c); git(repo, 'checkout', '--', 'toy/data/content.json');
  const mf = path.join(home, 'runs', D.result.build, 'artifacts', 'build.json'); fs.chmodSync(mf, 0o644);
  const m = JSON.parse(fs.readFileSync(mf, 'utf8')); m.inputs.dirty = false; m.inputs.dirty_detail = null; m.inputs.include_dirty = false; m.inputs.source_tree_sha256 = A.result.manifest.inputs.source_tree_sha256;
  fs.writeFileSync(mf, `${JSON.stringify(m, null, 1)}\n`);
  const file = path.join(home, 'builds', 'toy', 'builds.jsonl'); const ls = fs.readFileSync(file, 'utf8').split('\n').filter(Boolean); const last = JSON.parse(ls.at(-1));
  ls[ls.length - 1] = JSON.stringify({ ...last, manifest_sha256: sha(fs.readFileSync(mf)) }); fs.writeFileSync(file, `${ls.join('\n')}\n`);   // the last line: the chain still holds
  sealVerify(home, D.result.build); const qa = sealQa(home, { commit: git(repo, 'rev-parse', 'HEAD').trim() });
  await call('release.rehearse', { project: 'toy', build: D.result.build }, c);
  const g = gatesOf(await call('release.verify', { project: 'toy', build: D.result.build, qa_run: qa }, c));
  assert.deepEqual(Object.keys(g).filter((k) => !g[k].ok), ['same-source']);
  assert.deepEqual(g['same-source'].detail.pack_files_as_in_that_tree.differ, ['data/content.json']);
  assert.ok(g['same-source'].detail.pack_files_as_in_that_tree.compared >= 1);
});

// ---- the re-review (N7): the copy is `git archive`, not a clone; what it lacks is named and refuses the build
test('T-B26-SOURCECOPY (N7): a committed link, an export attribute and a submodule are named, and the build is refused; a dirty submodule does not crash', async () => {
  const link = toyRepo(); fs.symlinkSync('content.json', path.join(link, 'toy', 'data', 'alias.json')); git(link, 'add', '-A'); git(link, 'commit', '-q', '-m', 'link');
  const home = tmp('gs-b26-home-'); const L = await call('build.export', { project: 'toy' }, { home, repo: link, sessions: sessions() });
  assert.equal(L.result.ok, false); assert.deepEqual(L.result.manifest.inputs.copy.differs_from_clone.links, ['data/alias.json']);
  assert.deepEqual(L.result.manifest.inputs.copy.skipped, [{ path: 'data/alias.json', reason: 'symlink (not followed)' }]);
  const VL = await call('build.verify', { project: 'toy', build: L.result.build, browser: false }, { home, repo: link });
  assert.equal(VL.result.checks.find((k) => k.id === 'source').ok, false);
  const attr = toyRepo(); w(path.join(attr, 'toy', '.gitattributes'), 'data/secret.json export-ignore\n'); w(path.join(attr, 'toy', 'data', 'secret.json'), '{}\n'); git(attr, 'add', '-A'); git(attr, 'commit', '-q', '-m', 'attr');
  const A = await call('build.export', { project: 'toy' }, { home, repo: attr, sessions: sessions() });
  assert.equal(A.result.ok, false); assert.deepEqual(A.result.manifest.inputs.copy.differs_from_clone.attributes.map((x) => x.file), ['toy/.gitattributes']);
  const sub = toyRepo(); const lib = tmp('gs-b26-lib-'); execFileSync('git', ['init', '-q', lib]); w(path.join(lib, 'lib.gd'), 'extends Node\n'); git(lib, 'add', '-A'); git(lib, 'commit', '-q', '-m', 'lib');
  git(sub, '-c', 'protocol.file.allow=always', 'submodule', 'add', '-q', lib, 'toy/addons/lib'); git(sub, 'commit', '-q', '-m', 'submodule');
  w(path.join(sub, 'toy', 'addons', 'lib', 'lib.gd'), 'extends Node2D\n');   // a changed submodule working tree
  const S = await call('build.export', { project: 'toy', include_dirty: true }, { home, repo: sub, sessions: sessions() });
  assert.equal(S.ok, true, JSON.stringify(S.error)); assert.equal(S.result.ok, false); assert.deepEqual(S.result.manifest.inputs.copy.differs_from_clone.submodules, ['toy/addons/lib']);
  const clean = await call('build.export', { project: 'toy' }, { home, repo: toyRepo(), sessions: sessions() });
  assert.deepEqual([clean.result.ok, clean.result.manifest.inputs.copy.ok], [true, true]);
});
