// Step 26 acceptance, from a clean clone (a detached worktree of HEAD, its own Studio home). It checks:
// - the reference exported twice from that clean commit: reproducible, verified (hashes, a pack with nothing of
//   Studio, a drawn canvas with no console error on desktop and mobile emulation over local HTTP);
// - its QA gate passed and the release gates checked: it is still not released, because Studio's reference is never
//   public;
// - a seeded failing commit (level 1's exit priced 4) failing its gate, and the failing gate blocking its release;
// - a release and rollback rehearsed in an isolated copy, restoring byte for byte;
// - an independent build of the game with the plain engine and no Studio service, with nothing of Studio in its pack;
// - the deploy script, the site's game discovery and the public catalogue unchanged.
// Nothing is deployed, and the repository's docs/ is never written.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/release-e2e.mjs <out dir>
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-release-e2e-'))); fs.mkdirSync(out, { recursive: true });
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-release-'));
const W = path.join(scratch, 'clone'); const home = path.join(scratch, 'home');
const git = (...a) => spawnSync('git', a, { encoding: 'utf8' });
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? ` — ${JSON.stringify(detail).slice(0, 400)}` : ''}\n`); };
const REF = 'gamo-studio-reference-sandbox'; const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
let cliOf;
const BASE = 'b7e3b6e5';   // before Steps 20–26: the deploy script and the site's discovery as they were
try {
  const head = git('-C', REPO, 'rev-parse', 'HEAD').stdout.trim();
  check(`a clean clone of HEAD (${head.slice(0, 8)})`, git('-C', REPO, 'worktree', 'add', '--detach', W, head).status === 0);
  fs.symlinkSync(path.join(STUDIO, 'node_modules'), path.join(W, 'gamo-studio', 'node_modules'));
  const env = { ...process.env, GAMO_STUDIO_HOME: home };
  cliOf = (id, input = {}) => { const r = spawnSync(process.execPath, [path.join(W, 'gamo-studio', 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson'], { encoding: 'utf8', env, timeout: 1800000 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'NO_OUTPUT', message: r.stderr.slice(-300) } }; } };
  const cli = cliOf;
  check('the gateway starts from the clean clone', cli('daemon.start').ok);
  // ---- what releasing involves
  const ir = cli('build.inspect', { project: REF }); const iw = cli('build.inspect', { project: 'windup' });
  check('build.inspect: the reference is not public (never deployed, never in the catalogue)', ir.ok && ir.result.public === false && ir.result.deploy === null);
  check('build.inspect: a game is public, with the root rules\' deploy and what is deployed now', iw.ok && iw.result.public === true && /deploy-web\.sh windup/.test(iw.result.deploy.how) && iw.result.deploy.deployed?.files > 0, iw.result?.deploy);
  const mx = cli('build.matrix');
  check('build.matrix: every top-level game public, Studio\'s projects not; engine and templates named', mx.ok && mx.result.projects.filter((p) => p.public).every((p) => !p.path.includes('/') && p.path !== 'gamo-studio') && mx.result.projects.some((p) => p.project === REF && !p.public) && !!mx.result.engine.version);
  fs.writeFileSync(path.join(out, 'matrix.json'), JSON.stringify(mx.result, null, 1));
  // ---- two builds of the clean commit: reproducible and verified
  const A = cli('build.export', { project: REF, label: 'acceptance A' }); const B = cli('build.export', { project: REF, label: 'acceptance B' });
  check('build.export from the clean commit: inputs recorded, not dirty, nothing of Studio in the pack', A.ok && A.result.manifest.inputs.dirty === false && A.result.manifest.inputs.commit === head && A.result.manifest.pack.forbidden.length === 0, A.error ?? A.result?.manifest?.inputs);
  const cmp = cli('build.compare', { project: REF, a: A.result.build, b: B.result.build });
  check('two builds of the same inputs are byte-identical (reproducible on this platform)', cmp.ok && cmp.result.same_inputs && cmp.result.same_outputs, cmp.result?.differing ?? cmp.error);
  const V = cli('build.verify', { project: REF, build: A.result.build });
  check('build.verify: hashes, pack, and a drawn canvas without console errors on desktop and mobile', V.ok && V.ok && V.result.ok, V.result?.checks ?? V.error);
  for (const f of ['browser-desktop.png', 'browser-mobile.png']) { const p = path.join(home, 'runs', A.result.build, 'artifacts', f); if (fs.existsSync(p)) fs.copyFileSync(p, path.join(out, f)); }
  // ---- the gates: passed, and still not released (the reference is never public)
  const Q = cli('qa.run', { project: REF, checks: ['release/web-export', 'unit/content-schema', 'regression/economy'], label: 'release acceptance' });
  check('the QA gate of that commit passed, and is release-eligible (clean)', Q.ok && Q.result.gate.status === 'passed' && Q.result.build.release_eligible === true, Q.result?.build ?? Q.error);
  const RV = cli('release.verify', { project: REF, build: A.result.build, qa_run: Q.result.run });
  check('release.verify: every gate passed; not released only because the reference is not public', RV.ok && RV.result.gates_ok === true && RV.result.ready === false && RV.result.blocked_by?.[0] === 'public', RV.result ?? RV.error);
  const noQA = cli('release.verify', { project: REF, build: A.result.build });
  check('release.verify without a QA run blocks (E_CHECK_FAILED)', !noQA.ok && noQA.error.code === 'E_CHECK_FAILED');
  // ---- the version policy and the plan
  const pw = cli('release.plan', { project: 'windup' }); const pm = cli('release.plan', { project: 'windup', bump: 'minor' });
  check('release.plan: a patch bump, the deploy by a person or an authorized session, a rollback; a minor bump needs the owner', pw.ok && pw.result.releasable && /^\d+\.\d+\.\d+$/.test(pw.result.version.next) && /Studio does not deploy/.test(pw.result.deploy.by) && !pm.ok && pm.error.code === 'E_SCHEMA');
  // ---- a seeded failing commit: its gate fails and blocks its release
  const content = path.join(W, 'gamo-studio', 'reference', 'sandbox', 'data', 'content.json'); const doc = JSON.parse(fs.readFileSync(content, 'utf8'));
  doc.levels[0].exit.price_coins = 4; fs.writeFileSync(content, `${JSON.stringify(doc, null, 2)}\n`);
  check('a seeded failing commit (level 1 priced 4), local to the clone', git('-C', W, '-c', 'user.name=studio-acceptance', '-c', 'user.email=acceptance@invalid', 'commit', '-q', '-m', 'seeded: level 1 priced 4', '--', 'gamo-studio/reference/sandbox/data/content.json').status === 0);
  const C = cli('build.export', { project: REF, label: 'seeded' }); const QC = cli('qa.run', { project: REF, checks: ['regression/economy', 'unit/content-schema'], label: 'seeded' });
  const qcr = QC.ok ? QC.result : QC.error?.details;   // a failed gate answers E_CHECK_FAILED with its report
  check('its gate fails (regression/economy)', C.ok && qcr?.gate?.status === 'failed' && qcr.results.some((r) => r.key === 'regression/economy' && r.status === 'failed'), qcr?.gate ?? QC.error);
  const RC = cli('release.verify', { project: REF, build: C.result.build, qa_run: qcr.run });
  check('and its release is blocked by the failing gate (E_CHECK_FAILED, qa-gate named)', !RC.ok && RC.error.code === 'E_CHECK_FAILED' && /qa-gate/.test(RC.error.message), RC.error);
  const mixed = cli('release.verify', { project: REF, build: C.result.build, qa_run: Q.result.run });
  check('a passing gate of another commit does not stand for it', !mixed.ok && /same-commit/.test(mixed.error.message), mixed.error);
  // ---- release and rollback rehearsed in an isolated copy
  const RH = cli('release.rehearse', { project: REF, build: C.result.build, current: A.result.build });
  check('release.rehearse: the candidate differs, and the rollback restores what was deployed byte for byte (docs/ never written)', RH.ok && RH.result.ok && RH.result.steps.find((s) => /candidate/.test(s.step))?.differs === true && RH.result.rollback.restored_identical && RH.result.docs_written === false, RH.result ?? RH.error);
  cli('daemon.stop');
  // ---- an independent build: the plain engine, no Studio service, the game folder as deploy-web.sh exports it (in place,
  // its tests/ there), and the same folder without its export-excluded files (as Studio's session copy has it)
  git('-C', W, 'checkout', '-q', head, '--', 'gamo-studio/reference/sandbox/data/content.json');
  const godot = process.env.GODOT || 'godot'; const { readPck } = await import(pathToFileURL(path.join(W, 'gamo-studio', 'src', 'runtime', 'pck.mjs')).href);
  const plain = (name, dropExcluded) => {
    const dir = path.join(scratch, name); fs.cpSync(path.join(W, 'gamo-studio', 'reference', 'sandbox'), dir, { recursive: true });
    fs.rmSync(path.join(dir, '.godot'), { recursive: true, force: true }); if (dropExcluded) fs.rmSync(path.join(dir, 'tests'), { recursive: true, force: true }); fs.mkdirSync(path.join(dir, 'out'));
    const imp = spawnSync(godot, ['--headless', '--path', dir, '--import'], { encoding: 'utf8', timeout: 600000 });
    const ex = spawnSync(godot, ['--headless', '--path', dir, '--export-release', 'Web', path.join(dir, 'out', 'index.html')], { encoding: 'utf8', timeout: 600000 });
    const f = path.join(dir, 'out', 'index.pck'); return { ok: imp.status === 0 && ex.status === 0 && fs.existsSync(f), file: f, err: (ex.stderr ?? '').slice(-300) };
  };
  const entries = (f) => { const b = fs.readFileSync(f); return readPck(f).entries.map((e) => `${e.path} ${sha(b.subarray(Number(e.offset), Number(e.offset) + Number(e.size)))}`); };
  const studioPck = path.join(home, 'runs', A.result.build, 'artifacts', 'web', 'index.pck');
  const p1 = plain('independent', false); const t1 = p1.ok ? fs.readFileSync(p1.file).toString('latin1') : '';
  check('an independent build of the game folder as it is, with the plain engine and no Studio service: nothing of Studio in its pack', p1.ok && !/gamo-studio|studio\/runner|adapter\.gd/.test(t1), p1.err);
  check('its pack holds the same files, byte for byte and in the same order, as Studio\'s build', p1.ok && JSON.stringify(entries(p1.file)) === JSON.stringify(entries(studioPck)));
  const p2 = plain('independent-excluded', true);
  check('and without the export-excluded files (as Studio\'s copy has it), the pack is byte-identical to Studio\'s', p2.ok && sha(fs.readFileSync(p2.file)) === A.result.manifest.pack.sha256, { independent: p2.ok ? sha(fs.readFileSync(p2.file)) : null, studio: A.result.manifest.pack.sha256, with_tests: p1.ok ? sha(fs.readFileSync(p1.file)) : null });
  // ---- the deploy script, the site's discovery and the public catalogue: unchanged
  check('deploy-web.sh, the site\'s kept-dirs and to-docs are unchanged since before Steps 20–26', git('-C', W, 'diff', '--quiet', BASE, head, '--', 'deploy-web.sh', 'web/scripts/kept-dirs.mjs', 'web/scripts/to-docs.mjs').status === 0);
  const { keptDirs } = await import(pathToFileURL(path.join(W, 'web', 'scripts', 'kept-dirs.mjs')).href);
  const kept = [...keptDirs(W)].sort(); const tops = fs.readdirSync(W, { withFileTypes: true }).filter((e) => e.isDirectory() && fs.existsSync(path.join(W, e.name, 'project.godot'))).map((e) => e.name);
  check('the site\'s game discovery holds every top-level game and nothing of Studio', !kept.includes('gamo-studio') && tops.every((t) => kept.includes(t)) && !fs.existsSync(path.join(W, 'gamo-studio', 'project.godot')), kept);
  check('no Studio folder among the deployed games, no Studio game in the site\'s catalogue', !fs.existsSync(path.join(W, 'docs', 'gamo-studio')) && !/game\(['"]gamo-studio/.test(fs.readFileSync(path.join(W, 'web', 'app', 'page.jsx'), 'utf8')));
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  try { cliOf?.('daemon.stop'); } catch {}
  git('-C', REPO, 'worktree', 'remove', '--force', W);
  fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify({ at: new Date().toISOString(), checks }, null, 1));
  if (process.env.GAMO_STUDIO_KEEP_TMP !== '1') fs.rmSync(scratch, { recursive: true, force: true });
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exitCode = bad ? 1 : 0;
}
