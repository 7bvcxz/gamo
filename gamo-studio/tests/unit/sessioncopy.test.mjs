// T-PROV-002 and the session copy rules of ADAPTER_CONTRACT §8, on a throwaway git repository.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { makeSessionCopy, verifySessionCopy, excludePredicate, buildIdentity, normaliseLaunch } from '../../src/workspace/sessioncopy.mjs';

function repo() {
  const r = tmp('gs-repo-'); const g = (...a) => execFileSync('git', ['-C', r, ...a], { stdio: 'pipe' });
  g('init', '-q'); g('config', 'user.email', 't@example.invalid'); g('config', 'user.name', 't');
  const w = (rel, txt) => { fs.mkdirSync(path.dirname(path.join(r, rel)), { recursive: true }); fs.writeFileSync(path.join(r, rel), txt); };
  w('game/project.godot', '[application]\nconfig/name="G"\n');
  w('game/export_presets.cfg', '[preset.0]\nname="Web"\nplatform="Web"\nexclude_filter="tests/*, evidence/*, NOTES.md"\n');
  w('game/scripts/main.gd', 'extends Node\n'); w('game/assets/a.png', 'png'); w('game/tests/t.gd', 'x'); w('game/evidence/big.bin', 'x'.repeat(1000)); w('game/NOTES.md', 'n');
  w('other/project.godot', '[application]\nconfig/name="O"\n');
  fs.symlinkSync('/etc', path.join(r, 'game', 'link-out'));
  w('game/.gitignore', '.godot/\n');
  g('add', '-A'); g('commit', '-q', '-m', 'init');
  w('game/.godot/imported/a.ctex', 'cache');
  return r;
}
const engine = { version: '4.7.stable.official.5b4e0cb0f', binary_sha256: 'a'.repeat(64), templates: {} };

test('export filter semantics: dir/*, exact names, wildcards', () => {
  const ex = excludePredicate('tests/*, *.tmp, NOTES.md');
  assert.ok(ex('tests/a/b.gd')); assert.ok(ex('x.tmp')); assert.ok(ex('NOTES.md'));
  assert.ok(!ex('scripts/tests.gd')); assert.ok(!ex('docs/NOTES.md.bak'));
});

test('copy of a commit: export-included files only, links listed not followed, manifest outside res://', () => {
  const r = repo(); const out = tmp('gs-copy-');
  const c = makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(out, 'a') });
  assert.equal(c.files, 5);       // .gitignore, project.godot, export_presets.cfg, scripts/main.gd, assets/a.png
  for (const gone of ['tests/t.gd', 'evidence/big.bin', 'NOTES.md', 'link-out', '.godot']) assert.ok(!fs.existsSync(path.join(out, 'a', gone)), gone);
  assert.deepEqual(c.skipped, [{ path: 'link-out', reason: 'symlink (not followed)' }]);
  assert.ok(fs.existsSync(path.join(out, 'a.source-manifest')) && !fs.existsSync(path.join(out, 'a', '.source-manifest')));
  assert.equal(c.import_cache.policy, 'reimport');
  assert.ok(!fs.existsSync(path.join(out, 'other')), 'only the game path is materialised');
});

// Step 30: Momonium keeps its page in web/, which its preset leaves out of the pack; the copy had none, and no Web session of it could be built.
test('T-COPY-PAGE: the page a preset names stays in the copy though its filter leaves the folder out; nothing else of the folder does, and another preset\'s page does not', () => {
  const r = repo(); const f = path.join(r, 'game', 'export_presets.cfg'); fs.mkdirSync(path.join(r, 'game', 'web')); for (const n of ['shell.html', 'other.html', 'notes.txt']) fs.writeFileSync(path.join(r, 'game', 'web', n), n);
  fs.writeFileSync(f, '[preset.0]\nname="Web"\nplatform="Web"\nexclude_filter="tests/*, web/*"\n\n[preset.0.options]\nhtml/custom_html_shell="res://web/shell.html"\n\n[preset.1]\nname="Web Tests"\nplatform="Web"\nexclude_filter="web/*"\n\n[preset.1.options]\nhtml/custom_html_shell="res://web/other.html"\n');
  execFileSync('git', ['-C', r, 'add', '-A']); execFileSync('git', ['-C', r, 'commit', '-qm', 'a page']); const out = tmp('gs-copy-'); const pages = (n, o = {}) => { makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(out, n), ...o }); const d = path.join(out, n, 'web'); return fs.existsSync(d) ? fs.readdirSync(d) : []; };
  assert.deepEqual(pages('web'), ['shell.html']); assert.deepEqual(pages('tests', { preset: 'Web Tests' }), ['other.html']);
});

test('T-PROV-002: two copies of one commit from different worktrees have equal identity', () => {
  const r = repo(); const wt = tmp('gs-wt-'); fs.rmSync(wt, { recursive: true });
  execFileSync('git', ['-C', r, 'worktree', 'add', '-q', '--detach', wt, 'HEAD']);
  const out = tmp('gs-copy-');
  const a = buildIdentity({ copy: makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(out, 'a') }), engine });
  const b = buildIdentity({ copy: makeSessionCopy({ repo: wt, gamePath: 'game', dest: path.join(out, 'b') }), engine });
  assert.equal(a.identity_sha256, b.identity_sha256);
});

test('T-PROV-002: dirty changes, cache, engine, launch knobs and display each change identity', () => {
  const r = repo(); const out = tmp('gs-copy-');
  const base = makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(out, 'base') });
  const id = (over = {}) => buildIdentity({ copy: base, engine, launch: { argv: ['--headless'], env: {} }, display: { viewport: '960x540', locale: 'en' }, ...over }).identity_sha256;
  const ref = id();
  fs.appendFileSync(path.join(r, 'game', 'scripts', 'main.gd'), '# local edit\n'); fs.writeFileSync(path.join(r, 'game', 'scripts', 'new.gd'), 'x');
  const clean = makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(out, 'clean') });
  assert.equal(clean.source_tree_sha256, base.source_tree_sha256, 'without includeDirty the commit is what is copied');
  const dirty = makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(out, 'dirty'), includeDirty: true });
  assert.notEqual(dirty.source_tree_sha256, base.source_tree_sha256);
  assert.ok(dirty.source.dirty.patch_sha256 && dirty.source.dirty.untracked.some((l) => l.endsWith('game/scripts/new.gd')));
  const cached = makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(out, 'cached'), importCache: 'cache-hashed' });
  assert.ok(cached.import_cache.sha256);
  fs.appendFileSync(path.join(r, 'game', '.godot', 'imported', 'a.ctex'), 'touched');
  const cached2 = makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(out, 'cached2'), importCache: 'cache-hashed' });
  assert.notEqual(cached.import_cache.sha256, cached2.import_cache.sha256, 'a touched import cache changes identity');
  assert.notEqual(id({ engine: { ...engine, binary_sha256: 'b'.repeat(64) } }), ref, 'different Godot binary');
  assert.notEqual(id({ launch: { argv: ['--headless'], env: { QC_FIXTURE: '1' } } }), ref, 'fixture knob');
  assert.notEqual(id({ display: { viewport: '390x844', locale: 'en' } }), ref, 'portrait viewport');
  assert.notEqual(id({ sdk: { version: '0.1.0', sha256: 'c'.repeat(64) } }), id({ sdk: { version: '0.1.0', sha256: 'd'.repeat(64) } }), 'SDK content');
  assert.notEqual(id({ runtime: { display_server: 'headless', rendering_driver: null, browser: null } }), id({ runtime: { display_server: 'x11', rendering_driver: 'opengl3', browser: null } }), 'display server / renderer');
});

test('a file changed while it is being copied aborts the copy', () => {
  const r = repo(); fs.writeFileSync(path.join(r, 'game', 'scripts', 'live.gd'), 'a');
  assert.throws(() => makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(tmp('gs-copy-'), 'x'), includeDirty: true,
    _onRead: (src) => { if (src.endsWith('live.gd')) { const t = new Date(Date.now() + 5000); fs.appendFileSync(src, 'b'); fs.utimesSync(src, t, t); } } }), /changed while copying/);
});

test('verifySessionCopy detects modified and added files in a copy', () => {
  const r = repo(); const out = tmp('gs-copy-'); const d = path.join(out, 'a');
  makeSessionCopy({ repo: r, gamePath: 'game', dest: d });
  assert.equal(verifySessionCopy(d).ok, true);
  fs.appendFileSync(path.join(d, 'assets', 'a.png'), 'tamper'); fs.writeFileSync(path.join(d, 'added.gd'), 'x');
  const v = verifySessionCopy(d);
  assert.deepEqual([v.changed, v.added], [['assets/a.png'], ['added.gd']]);
});

test('T-PROV-002: session paths are normalised out of the launch record, so identity does not depend on the run folder', () => {
  const a = normaliseLaunch(['--path', '/h/runs/run-1/copy', '--script', '/s/sdk/runner.gd'], { XDG_DATA_HOME: '/h/runs/run-1/env/data', QC_NO_SAVE: '1' }, { '<run>': '/h/runs/run-1', '<sdk>': '/s/sdk' });
  const b = normaliseLaunch(['--path', '/h/runs/run-2/copy', '--script', '/t/sdk/runner.gd'], { QC_NO_SAVE: '1', XDG_DATA_HOME: '/h/runs/run-2/env/data' }, { '<run>': '/h/runs/run-2', '<sdk>': '/t/sdk' });
  assert.deepEqual(a, b);
  assert.deepEqual(a.argv, ['--path', '<run>/copy', '--script', '<sdk>/runner.gd']);
  const c = normaliseLaunch(['--path', '/h/runs/run-3/copy'], { QC_FIXTURE: '1' }, { '<run>': '/h/runs/run-3' });
  assert.notDeepEqual(c.env, normaliseLaunch(['--path', '/h/runs/run-3/copy'], {}, { '<run>': '/h/runs/run-3' }).env, 'a fixture knob still changes the record');
});

test('F-H1: the dirty patch is really applied — checked by content — also when the destination is inside another git work tree', () => {
  const r = repo();
  fs.appendFileSync(path.join(r, 'game', 'scripts', 'main.gd'), '# DIRTY EDIT\n');
  fs.rmSync(path.join(r, 'game', 'assets', 'a.png'));
  const outer = tmp('gs-outer-repo-'); execFileSync('git', ['-C', outer, 'init', '-q']);
  for (const base of [tmp('gs-copy-'), path.join(outer, '.runs')]) {
    fs.mkdirSync(base, { recursive: true });
    const c = makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(base, 'x'), includeDirty: true });
    assert.match(fs.readFileSync(path.join(base, 'x', 'scripts', 'main.gd'), 'utf8'), /DIRTY EDIT/, base);
    assert.ok(!fs.existsSync(path.join(base, 'x', 'assets', 'a.png')), 'a deletion in the working tree is applied');
    assert.ok(c.source.dirty.patch_sha256);
  }
});

test('F-M6: a TRACKED file changed while it is copied aborts the copy; a stale stage is never reused', () => {
  const r = repo(); fs.appendFileSync(path.join(r, 'game', 'scripts', 'main.gd'), '# edit\n');
  assert.throws(() => makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(tmp('gs-copy-'), 'x'), includeDirty: true,
    _onRead: (src) => { if (src.endsWith('main.gd')) { const t = new Date(Date.now() + 5000); fs.appendFileSync(src, 'more'); fs.utimesSync(src, t, t); } } }), /changed while copying/);
  const out = tmp('gs-copy-'); const dest = path.join(out, 'y');
  fs.mkdirSync(path.join(`${dest}.stage`, 'game'), { recursive: true }); fs.writeFileSync(path.join(`${dest}.stage`, 'game', 'stale_from_interrupted_copy.gd'), 'x');
  makeSessionCopy({ repo: r, gamePath: 'game', dest });
  assert.ok(!fs.existsSync(path.join(dest, 'stale_from_interrupted_copy.gd'))); assert.ok(!fs.existsSync(`${dest}.stage`));
});

test('F-M7: export filters match like Godot 4.7 (`?` is one character, case is ignored); checked against a real export by the reviewer', () => {
  const ex = excludePredicate('ab?c.gd, case/*');
  assert.ok(ex('abxc.gd')); assert.ok(!ex('ac.gd')); assert.ok(ex('CASE/upper.gd')); assert.ok(!ex('sub/abxc.gd'), 'bare names do not match in subfolders');
});

test('F-M8: build identity depends on engine CONTENT (version and hashes), not on where the binary or templates are', () => {
  const r = repo(); const copy = makeSessionCopy({ repo: r, gamePath: 'game', dest: path.join(tmp('gs-copy-'), 'x') });
  const e1 = { version: '4.7', binary: '/usr/bin/godot', binary_sha256: 'a'.repeat(64), templates_dir: '/home/u/.local/share/godot/export_templates/4.7.stable', templates: { t: 'b'.repeat(64) } };
  const e2 = { ...e1, binary: '/opt/x/godot', templates_dir: '/runs/r/env/data/godot/export_templates/4.7.stable' };
  assert.equal(buildIdentity({ copy, engine: e1 }).identity_sha256, buildIdentity({ copy, engine: e2 }).identity_sha256);
  assert.notEqual(buildIdentity({ copy, engine: e1 }).identity_sha256, buildIdentity({ copy, engine: { ...e1, templates: { t: 'c'.repeat(64) } } }).identity_sha256);
});
