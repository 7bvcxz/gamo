// Step 26 corrections (#222, the independent review's F1–F15): the build and release commands with an export stood in
// for (a fake gateway that writes a real Godot pack of the session copy), in a toy repository of their own. Every test
// names the finding it guards; each fails on the code the review found (proved by reverting each fix:
// ~/Workspace/gamo-studio-artifacts/step26fix/mutations.txt).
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
import { scanBridges } from '../../src/features/build/bridges.mjs';
import { browserGate } from '../../src/features/build/browser.mjs';
import { removeTree, godotEnv } from '../../tools/acceptance/scratch.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const reg = buildRegistry();
const w = (f, t) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, t); };
const git = (repo, ...a) => execFileSync('git', ['-C', repo, '-c', 'user.name=t', '-c', 'user.email=t@invalid', ...a], { encoding: 'utf8' });
const PROJECT = (name, version) => `config_version=5\n\n[application]\n\nconfig/name="${name}"\n${version ? `config/version="${version}"\n` : ''}config/features=PackedStringArray("4.7")\n`;
const PRESETS = '[preset.0]\n\nname="Web"\nplatform="Web"\nexclude_filter="tests/*"\n';

/** A repository with one public game (toy), a nested project (toy/lab) and toy deployed at `deployed`. */
function toyRepo({ version = '0.2.4', deployed = '0.2.3', files = {} } = {}) {
  const repo = tmp('gs-b26-repo-'); const g = path.join(repo, 'toy');
  w(path.join(g, 'project.godot'), PROJECT('Toy', version)); w(path.join(g, 'export_presets.cfg'), PRESETS);
  w(path.join(g, 'scripts', 'main.gd'), 'extends Node\n'); w(path.join(g, 'data', 'content.json'), '{"price": 3}\n'); w(path.join(g, 'tests', 'unit.gd'), 'extends Node\n');
  w(path.join(g, 'lab', 'project.godot'), PROJECT('Toy Lab', '0.0.1')); w(path.join(g, 'lab', 'export_presets.cfg'), PRESETS); w(path.join(g, 'lab', 'main.gd'), 'extends Node\n');
  for (const [f, t] of Object.entries(files)) w(path.join(g, f), t);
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
function sessions({ extra = [], corrupt = false, html = '<html><body><canvas></canvas></body></html>' } = {}) {
  return {
    importScratch: async () => ({ ok: true }),
    exportWeb: async (_run, copy, web) => {
      fs.mkdirSync(web, { recursive: true });
      const version = /config\/version="([^"]*)"/.exec(fs.readFileSync(path.join(copy, 'project.godot'), 'utf8'))?.[1];
      const entries = walkFiles(copy).filter((f) => f !== 'project.godot' && f !== 'export_presets.cfg').map((f) => ({ path: f, data: fs.readFileSync(path.join(copy, f)) }));
      if (version) entries.push({ path: 'project.binary', data: projectBinary({ 'application/config/version': version }) });
      const pck = path.join(web, 'index.pck'); if (corrupt) fs.writeFileSync(pck, 'not a pack'); else writePck(pck, [...entries, ...extra]);
      w(path.join(web, 'index.html'), html); w(path.join(web, 'index.js'), '// engine\n'); w(path.join(web, 'index.wasm'), 'wasm');
      return { ok: true, pck };
    },
  };
}
const call = (id, input, c) => reg.invoke(id, input, c);
const journalOf = (home, p = 'toy') => fs.readFileSync(path.join(home, 'builds', p, 'builds.jsonl'), 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l));
const appendJournal = (home, line, p = 'toy') => fs.appendFileSync(path.join(home, 'builds', p, 'builds.jsonl'), `${JSON.stringify(line)}\n`);
const PASSED = { status: 'passed', viewports: ['desktop', 'mobile'].map((v) => ({ viewport: v, ok: true, engine_started: true, drawn: true, running: true, console_errors: [] })) };
/** A passing verification, sealed and journalled as build.verify writes one (Chromium is the browser tests' job). */
function sealVerify(home, build, { browser = PASSED, ok = true, p = 'toy' } = {}) {
  const ms = journalOf(home, p).find((l) => l.build === build && l.manifest_sha256).manifest_sha256;
  const f = path.join(home, 'runs', build, 'artifacts', `verify-${Date.now()}${Math.floor(Math.random() * 900 + 100)}.json`);
  w(f, `${JSON.stringify({ format: 'gamo-build-verify', build, manifest_sha256: ms, ok, full: !!browser, checks: [], browser, verified: new Date().toISOString() }, null, 1)}\n`);
  appendJournal(home, { build, verify: path.basename(f), verify_sha256: sha(fs.readFileSync(f)), ok, full: !!browser }, p);
  return f;
}
let qaN = 0;
/** A gate run sealed as qa.run seals one (report + seal + the journal of runs). */
function sealQa(home, { commit, status = 'passed', eligible = true, p = 'toy' }) {
  const run = `qa-20261216t${String(100000 + (++qaN)).padStart(6, '0')}-abcdef`; const dir = path.join(home, 'qa', p, 'runs', run);
  const body = { format: 'gamo-qa-report', format_version: 1, run, project: p, gate: { status }, build: { commit, dirty: [], release_eligible: eligible }, results: [{ key: 'unit/x', status, selected: true, required: true }] };
  const seal = { sha256: sha(canonicalJSON(body)) }; w(path.join(dir, 'report.json'), JSON.stringify({ ...body, seal }));
  fs.appendFileSync(path.join(home, 'qa', p, 'runs.jsonl'), `${JSON.stringify({ run, sha256: seal.sha256 })}\n`);
  return run;
}
const gatesOf = (r) => Object.fromEntries((r.ok ? r.result.gates : r.error.details.gates).map((g) => [g.id, g]));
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
    'scripts/main.gd': 'extends Node\nvar url := ""\nfunc _ready() -> void:\n\turl = str(JavaScriptBridge.eval("location.href", true))\n\tvar fixture := Defs.DEV_BRIDGE and url.contains(Defs.FIXTURE_FLAG)\n' };
  const repo = toyRepo({ files: corn }); const home = tmp('gs-b26-home-'); const { c, build, qa, manifest } = await releasable(repo, home);
  assert.equal(manifest.bridges.ok, false);
  const fx = manifest.bridges.openers.find((o) => o.id === 'url:qa=fixture');
  assert.deepEqual([fx.state, fx.gate.name, fx.gate.value], ['live', 'DEV_BRIDGE', true]);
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
  assert.deepEqual(quiet.openers.map((o) => o.id), []);
  // a debug input action any player can press; one no script reads
  const keys = scan({ 'project.godot': '[application]\n\n[input]\n\ndebug_unlock={\n}\ndebug_unused={\n}\nmove_left={\n}\n', 'main.gd': 'func _input(e) -> void:\n\tif e.is_action_pressed("debug_unlock"):\n\t\tunlock_all()\n' });
  assert.deepEqual([opener(keys, 'input:debug_unlock').state, opener(keys, 'input:debug_unused').state, opener(keys, 'input:move_left')], ['ungated', 'gated', undefined]);
  // the game's own rule on a constant is checked even when no opener reads it (and a rule kept is no failure)
  const rule = scan({ 'defs.gd': '## Cheats for the tests. Must be false in any release.\nconst CHEATS := true\n## Must be true in every release.\nconst SAFE := true\n' });
  assert.deepEqual([rule.ok, rule.openers.length, rule.rules.map((r) => [r.const, r.ok])], [false, 0, [['CHEATS', false], ['SAFE', true]]]);
  assert.match(rule.summary, /CHEATS = true/);
  // what does not ship is not scanned: an export-excluded file, a nested project, a .gdignore folder
  const shipped = scan({ 'a.gd': addr, 'tests/t.gd': 'func f(q) -> void:\n\tq.get("dev")\n', 'lab/project.godot': '', 'lab/b.gd': 'func f(q) -> void:\n\tq.get("dev")\n', 'docs/.gdignore': '', 'docs/c.gd': 'func f(q) -> void:\n\tq.get("dev")\n' }, { excluded: (r) => r.startsWith('tests/') });
  assert.equal(shipped.ok, true, shipped.summary);
});

test('T-B26-DECLARED (F2): Corn\'s ?debug= view is declared only while its source still says read-only', () => {
  const files = { 'scripts/Main.gd': 'func _ready() -> void:\n\tvar u := str(JavaScriptBridge.eval("location.href"))\n\tvar d := _flag_value("debug")\n', 'scripts/Debug.gd': 'extends CanvasLayer\n## The developer\'s window. READ-ONLY: it observes Sim\n' };
  const held = scan(files, { project: 'quadrillion-corn' });
  assert.deepEqual([opener(held, 'url:debug').role, held.ok], ['view', true]);
  const stale = scan({ ...files, 'scripts/Debug.gd': 'extends CanvasLayer\n## It can grant corn now.\n' }, { project: 'quadrillion-corn' });
  assert.deepEqual([opener(stale, 'url:debug').role, stale.ok, stale.stale_declarations.length], ['bridge', false, 1]);
  assert.equal(scan(files, { project: 'popcorn-glory' }).ok, false, 'a declaration is per game');
});

test('T-B26-REAL-GAMES (F2): the real games\' bridges are found where they are, read-only', () => {
  const repo = path.dirname(STUDIO_ROOT); const ex = (g) => (r) => /^(tests|tools|design|evidence|web|art_src|perf|docs)\//.test(r) || ['TESTS.md', 'README.md'].includes(r);
  const at = (g) => fs.existsSync(path.join(repo, g, 'project.godot'));
  if (at('quadrillion-corn')) {
    const corn = scanBridges(path.join(repo, 'quadrillion-corn'), { project: 'quadrillion-corn', excluded: ex() });
    const fx = opener(corn, 'url:qa=fixture'); const rule = corn.rules.find((r) => r.const === 'DEV_BRIDGE');
    assert.equal(fx.gate?.name, 'DEV_BRIDGE', 'Corn\'s fixture flag is gated by DEV_BRIDGE');
    assert.equal(fx.state, fx.gate.value ? 'live' : 'off'); assert.equal(rule.ok, rule.actual === false); assert.equal(corn.ok, rule.actual === false);
    assert.equal(opener(corn, 'url:debug')?.role, 'view');
  }
  if (at('popcorn-glory')) assert.equal(opener(scanBridges(path.join(repo, 'popcorn-glory'), { excluded: ex() }), 'url:dev')?.state, 'ungated');
  if (at('windup')) assert.equal(opener(scanBridges(path.join(repo, 'windup'), { excluded: ex() }), 'url:dev')?.state, 'ungated');
  if (at('momonium')) assert.equal(opener(scanBridges(path.join(repo, 'momonium'), { excluded: ex() }), 'page:MOMONIUM_E2E')?.state, 'gated');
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
  assert.match((await rv())['build-verified'].detail, /mobile/);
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

test('T-B26-QA (F6): no QA run, a failed one and another commit\'s block the release', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const { c, build } = await releasable(repo, home);
  const head = git(repo, 'rev-parse', 'HEAD').trim();
  const none = gatesOf(await call('release.verify', { project: 'toy', build }, c)); assert.equal(none['qa-gate'].ok, false);
  const failed = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: sealQa(home, { commit: head, status: 'failed' }) }, c)); assert.equal(failed['qa-gate'].ok, false);
  const other = gatesOf(await call('release.verify', { project: 'toy', build, qa_run: sealQa(home, { commit: 'f'.repeat(40) }) }, c)); assert.equal(other['same-commit'].ok, false);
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
  assert.equal((await P({})).result.version.next, '0.3.1'); assert.equal((await P({ bump: 'minor' })).error.code, 'E_SCHEMA');
  assert.match((await P({ bump: 'major', owner_asked: true })).error.message, /not a record/);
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
});

test('T-B26-PROJECT (F12): another project\'s build is refused with E_SCHEMA by release.verify, release.rehearse and build.verify', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const c = { home, repo, sessions: sessions() };
  const E = await call('build.export', { project: 'toy-lab' }, c); assert.equal(E.ok, true, JSON.stringify(E.error));
  for (const id of ['release.verify', 'release.rehearse', 'build.verify', 'release.check-deployed']) { const r = await call(id, { project: 'toy', build: E.result.build }, c); assert.equal(r.error?.code, 'E_SCHEMA', `${id}: ${JSON.stringify(r.error)}`); }
  const RV = await call('release.verify', { project: 'toy-lab', build: E.result.build }, c);   // its own project: gates, and never ready
  assert.equal(RV.error.code, 'E_CHECK_FAILED');
});

test('T-B26-DEPLOYED (F8): release.check-deployed compares what deploy-web.sh wrote with the verified build', async () => {
  const repo = toyRepo(); const home = tmp('gs-b26-home-'); const c = { home, repo, sessions: sessions() };
  const E = await call('build.export', { project: 'toy' }, c); const build = E.result.build;
  const mine = readPck(path.join(home, 'runs', build, 'artifacts', 'web', 'index.pck')); const b = fs.readFileSync(path.join(home, 'runs', build, 'artifacts', 'web', 'index.pck'));
  const entries = mine.entries.map((e) => ({ path: e.path, data: b.subarray(e.offset, e.offset + e.size) }));
  deploy(repo, entries);
  const ok = await call('release.check-deployed', { project: 'toy', build, browser: false }, c); assert.equal(ok.ok, true, JSON.stringify(ok.error));
  deploy(repo, entries.map((e) => (e.path === 'data/content.json' ? { ...e, data: '{"price": 4}\n' } : e)));
  const bad = await call('release.check-deployed', { project: 'toy', build, browser: false }, c);
  assert.equal(bad.error.code, 'E_CHECK_FAILED'); assert.deepEqual(bad.error.details.checks[0].detail.differ, ['data/content.json']);
  deploy(repo, entries.map((e) => (e.path === 'project.binary' ? { ...e, data: projectBinary({ 'application/config/version': '9.9.9' }) } : e)));
  const ver = await call('release.check-deployed', { project: 'toy', build, browser: false }, c); assert.ok(ver.error.details.checks.find((k) => k.id === 'version').ok === false);
  assert.equal((await call('release.check-deployed', { project: 'toy-lab', build }, c)).error.code, 'E_UNSUPPORTED');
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
