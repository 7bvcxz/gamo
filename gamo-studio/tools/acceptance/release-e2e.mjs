// Step 26 acceptance, from a clean clone (a detached worktree of HEAD, its own Studio home), as corrected after the
// independent review (F1–F15). It checks:
// - the reference exported twice from that clean commit: reproducible, verified (hashes, a pack with nothing of Studio,
//   bridges, and in Chromium: the engine started, a drawn canvas, frames still running, no console error through the
//   settle window, on desktop and mobile emulation over local HTTP);
// - its QA gate passed, a rollback rehearsed, and the release gates checked: it is still not released, because Studio's
//   reference is never public;
// - F3: a verification without the browser does not count; F1: a dirty build is recorded dirty and blocked against the
//   clean commit's gate, and the default build ignores the worktree;
// - a seeded failing commit (level 1's exit priced 4) failing its gate, and the failing gate blocking its release;
// - F4 and N2: seeded commits whose game quits in _ready, pauses its tree once _ready is done, hangs its main thread four
//   seconds after it starts, and errs three seconds after it starts, fail the browser check — each for its reason;
// - F2: Quadrillion Corn's fixture bridge found and judged by its own rule (DEV_BRIDGE "must be false in any release");
//   every game's bridges reported;
// - F8, N3, N5: a deploy made with deploy-web.sh in the scratch clone (never the repository's docs/), and
//   release.check-deployed holding what it wrote — pack, page, runner, loader, engine, every page — against the verified
//   build, refusing it because release.verify blocked that build, and failing when the deployed game is not that build:
//   a changed data file, and a page script added by an uncommitted export preset;
// - an independent build of the game with the plain engine and no Studio service, with nothing of Studio in its pack,
//   in a Godot environment of its own (F13);
// - the deploy script, the site's game discovery and the public catalogue unchanged.
// Nothing is deployed, the repository's docs/ is never written, and the scratch is removed (F9).
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/release-e2e.mjs <out dir>
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { removeTree, godotEnv } from './scratch.mjs';
import { engineIdentity } from '../../src/workspace/engine.mjs';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-release-e2e-'))); fs.mkdirSync(out, { recursive: true });
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-release-'));
const W = path.join(scratch, 'clone'); const home = path.join(scratch, 'home');
const git = (...a) => spawnSync('git', a, { encoding: 'utf8' });
const gitW = (...a) => git('-C', W, '-c', 'user.name=studio-acceptance', '-c', 'user.email=acceptance@invalid', ...a);
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${new Date().toISOString().slice(11, 19)} ${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? ` — ${JSON.stringify(detail).slice(0, 600)}` : ''}\n`); };
const REF = 'gamo-studio-reference-sandbox'; const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const save = (name, v) => fs.writeFileSync(path.join(out, name), JSON.stringify(v, null, 1));
// every Godot this acceptance starts outside Studio gets HOME and XDG folders of its own (F13)
const genv = godotEnv(path.join(scratch, 'godot-env'), { templatesDir: (() => { try { return engineIdentity().templates_dir; } catch { return null; } })() });
// the person's real user folders of the projects started outside Studio here: never written
const userDir = (name) => path.join(process.env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share'), 'godot', 'app_userdata', name);
const snap = (d) => { const o = []; const walk = (p) => { let st; try { st = fs.lstatSync(p); } catch { return; } o.push(`${path.relative(d, p)} ${st.isDirectory() ? 'd' : st.size} ${st.mtimeMs}`); if (st.isDirectory()) for (const n of fs.readdirSync(p).sort()) walk(path.join(p, n)); }; walk(d); return o.join('\n'); };
const REAL = ['GAMO Studio Reference Sandbox', 'Windup'].map(userDir); const realBefore = REAL.map(snap);
let cliOf;
const BASE = 'b7e3b6e5';   // before Steps 20–26: the deploy script and the site's discovery as they were
const failedGates = (r) => (r.ok ? [] : (r.error?.details?.gates ?? []).filter((g) => !g.ok).map((g) => g.id));
try {
  const head = git('-C', REPO, 'rev-parse', 'HEAD').stdout.trim();
  check(`a clean clone of HEAD (${head.slice(0, 8)})`, git('-C', REPO, 'worktree', 'add', '--detach', W, head).status === 0);
  fs.symlinkSync(path.join(STUDIO, 'node_modules'), path.join(W, 'gamo-studio', 'node_modules'));
  const env = { ...process.env, GAMO_STUDIO_HOME: home };
  cliOf = (id, input = {}) => { const r = spawnSync(process.execPath, [path.join(W, 'gamo-studio', 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson'], { encoding: 'utf8', env, timeout: 1800000 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'NO_OUTPUT', message: r.stderr.slice(-300) } }; } };
  const cli = cliOf;
  check('the gateway starts from the clean clone', cli('daemon.start').ok);
  // ---- what releasing involves
  const ir = cli('build.inspect', { project: REF }); const iw = cli('build.inspect', { project: 'windup' }); const ie = cli('build.inspect', { project: 'momonium-experiments' });
  check('build.inspect: the reference is not public (never deployed, never in the catalogue)', ir.ok && ir.result.public === false && ir.result.deploy === null);
  check('build.inspect: a game is public, with the root rules\' deploy and what is deployed now', iw.ok && iw.result.public === true && /deploy-web\.sh windup/.test(iw.result.deploy.how) && iw.result.deploy.deployed?.files > 0, iw.result?.deploy);
  check('build.inspect: a nested project is not public and is deployed by its own script (F10)', ie.ok && ie.result.public === false && /own script/.test(ie.result.why_not_public) && /tools\/deploy\.sh/.test(ie.result.deploy?.how ?? ''), ie.result ?? ie.error);
  const mx = cli('build.matrix');
  check('build.matrix: every top-level game public, Studio\'s projects not, the nested one listed with its own deploy; engine and templates named', mx.ok && mx.result.projects.filter((p) => p.public).every((p) => !p.path.includes('/') && p.path !== 'gamo-studio') && mx.result.projects.some((p) => p.project === REF && !p.public) && mx.result.projects.some((p) => p.kind === 'nested' && p.deployed_by) && !!mx.result.engine.version);
  save('matrix.json', mx.result);
  // ---- two builds of the clean commit: reproducible and verified
  const A = cli('build.export', { project: REF, label: 'acceptance A' }); const B = cli('build.export', { project: REF, label: 'acceptance B' });
  check('build.export from the clean commit: inputs recorded, not dirty, nothing of Studio in the pack, no bridge', A.ok && A.result.manifest.inputs.dirty === false && A.result.manifest.inputs.commit === head && A.result.manifest.pack.readable && A.result.manifest.pack.forbidden.length === 0 && A.result.manifest.bridges.ok, A.error ?? A.result?.manifest?.inputs);
  const cmp = cli('build.compare', { project: REF, a: A.result.build, b: B.result.build });
  check('two builds of the same inputs are byte-identical (reproducible on this platform)', cmp.ok && cmp.result.same_inputs && cmp.result.same_outputs, cmp.result?.differing ?? cmp.error);
  const V = cli('build.verify', { project: REF, build: A.result.build });
  const vv = V.result?.browser?.viewports ?? [];
  check('build.verify: hashes, pack, bridges, source, and on desktop and mobile the engine started (its WebAssembly instantiated), the canvas drawn and still changing in the second half of the settle window, no error (F4, N2)', V.ok && V.result.ok && V.result.full && vv.length === 2 && vv.every((v) => v.engine_started && v.wasm_instantiated >= 1 && v.drawn && v.running && v.running_by === 'canvas' && v.settle_ms >= 8000 && !v.console_errors.length), V.result?.checks ?? V.error);
  save('verify-A.json', V.result ?? V.error);
  for (const f of ['browser-desktop.png', 'browser-mobile.png', 'browser-desktop-settled.png', 'browser-mobile-settled.png']) { const p = path.join(home, 'runs', A.result.build, 'artifacts', f); if (fs.existsSync(p)) fs.copyFileSync(p, path.join(out, f)); }
  // ---- the gates: passed, and still not released (the reference is never public)
  // a run of three checks passes, and decides no release: this acceptance itself took one for the gate until the final audit (H4)
  const QP = cli('qa.run', { project: REF, checks: ['release/web-export', 'unit/content-schema', 'regression/economy'], label: 'release acceptance, three checks' }); const RP = cli('release.verify', { project: REF, build: A.result.build, qa_run: QP.result?.run });
  check('a passed run of three checks is not the gate: release.verify names what it left out', QP.ok && !RP.ok && failedGates(RP).includes('qa-gate') && /left out [0-9]+ required checks/.test(JSON.stringify(RP.error.details.gates.find((x) => x.id === 'qa-gate'))), RP.error?.details?.gates?.find((x) => x.id === 'qa-gate') ?? RP);
  const Q = cli('qa.run', { project: REF, label: 'release acceptance' });
  check('the whole QA gate of that commit passed, left nothing out, and is release-eligible (clean, its adapter seen live)', Q.ok && Q.result.gate.status === 'passed' && Q.result.left_out.length === 0 && Q.result.build.release_eligible === true, Q.result ? { build: Q.result.build, left_out: Q.result.left_out } : { code: Q.error?.code, why: Q.error?.message });
  const RHA = cli('release.rehearse', { project: REF, build: A.result.build, current: B.result.build });
  const RV = cli('release.verify', { project: REF, build: A.result.build, qa_run: Q.result.run });
  check('release.verify: every gate passed (outputs, verification, pack, bridges, QA, same commit and source, version, rollback); not released only because the reference is not public', RHA.ok && RHA.result.ok && RV.ok && RV.result.gates_ok === true && RV.result.ready === false && RV.result.blocked_by?.[0] === 'public' && ['same-source', 'version', 'rollback', 'bridges'].every((id) => RV.result.gates.some((g) => g.id === id && g.ok)), RV.result ?? RV.error);
  save('release-verify-A.json', RV.result ?? RV.error);
  const noQA = cli('release.verify', { project: REF, build: A.result.build });
  check('release.verify without a QA run blocks (E_CHECK_FAILED)', !noQA.ok && noQA.error.code === 'E_CHECK_FAILED' && failedGates(noQA).join() === 'qa-gate', failedGates(noQA));
  // ---- F3: a verification without the browser does not count toward a release
  const VB = cli('build.verify', { project: REF, build: B.result.build, browser: false });
  cli('release.rehearse', { project: REF, build: B.result.build, current: A.result.build });
  const RB = cli('release.verify', { project: REF, build: B.result.build, qa_run: Q.result.run });
  check('a build verified with browser:false is blocked by build-verified, and by nothing else (F3)', VB.ok && VB.result.ok && VB.result.full === false && !RB.ok && failedGates(RB).join() === 'build-verified' && /browser: false/.test(RB.error.details.gates.find((g) => g.id === 'build-verified').detail), RB.error ?? RB.result);
  // ---- F1: a dirty build is recorded dirty and blocked; the default build ignores the worktree
  const content = path.join(W, 'gamo-studio', 'reference', 'sandbox', 'data', 'content.json'); const doc = JSON.parse(fs.readFileSync(content, 'utf8'));
  const priced4 = (build) => /"price_coins": 4/.test(fs.readFileSync(path.join(home, 'runs', build, 'artifacts', 'web', 'index.pck')).toString('latin1'));
  doc.levels[0].exit.price_coins = 4; fs.writeFileSync(content, `${JSON.stringify(doc, null, 2)}\n`);
  const plainD = cli('build.export', { project: REF, label: 'worktree dirty, default' }); const D = cli('build.export', { project: REF, include_dirty: true, label: 'dirty' });
  gitW('checkout', '-q', '--', 'gamo-studio/reference/sandbox/data/content.json');
  check('with the seeded change uncommitted, the default build is the clean commit (not dirty, not priced 4)', plainD.ok && plainD.result.manifest.inputs.dirty === false && plainD.result.manifest.inputs.source_tree_sha256 === A.result.manifest.inputs.source_tree_sha256 && !priced4(plainD.result.build), plainD.result?.manifest?.inputs ?? plainD.error);
  check('include_dirty copies it and the build is recorded dirty (F1)', D.ok && D.result.manifest.inputs.dirty === true && D.result.manifest.inputs.dirty_detail?.patch_bytes > 0 && priced4(D.result.build), D.result?.manifest?.inputs ?? D.error);
  const VD = cli('build.verify', { project: REF, build: D.result.build }); cli('release.rehearse', { project: REF, build: D.result.build, current: A.result.build });
  const RD = cli('release.verify', { project: REF, build: D.result.build, qa_run: Q.result.run });
  check('the dirty build, verified in the browser, is blocked against the clean commit\'s passed gate by same-commit and same-source only (F1)', VD.ok && VD.result.ok && !RD.ok && failedGates(RD).join() === 'same-commit,same-source', { verify: VD.result?.ok, failed: failedGates(RD) });
  // ---- the version policy and the plan
  const pw = cli('release.plan', { project: 'windup' }); const pm = cli('release.plan', { project: 'windup', bump: 'minor' }); const pa = cli('release.plan', { project: 'windup', bump: 'minor', owner_asked: true });
  check('release.plan: a patch bump, the deploy by a person or an authorized session then release.check-deployed, a rollback; a minor bump needs the owner\'s recorded request (F15)', pw.ok && pw.result.releasable && /^\d+\.\d+\.\d+$/.test(pw.result.version.next) && /Studio does not deploy/.test(pw.result.deploy.by) && pw.result.deploy.steps.some((s) => /release\.check-deployed/.test(s)) && !pm.ok && pm.error.code === 'E_SCHEMA' && !pa.ok && /not a record/.test(pa.error.message), { pw: pw.result?.version, pm: pm.error, pa: pa.error });
  // ---- a seeded failing commit: its gate fails and blocks its release
  doc.levels[0].exit.price_coins = 4; fs.writeFileSync(content, `${JSON.stringify(doc, null, 2)}\n`);
  check('a seeded failing commit (level 1 priced 4), local to the clone', gitW('commit', '-q', '-m', 'seeded: level 1 priced 4', '--', 'gamo-studio/reference/sandbox/data/content.json').status === 0);
  const C = cli('build.export', { project: REF, label: 'seeded' }); const QC = cli('qa.run', { project: REF, checks: ['regression/economy', 'unit/content-schema'], label: 'seeded' });
  const qcr = QC.ok ? QC.result : QC.error?.details;   // a failed gate answers E_CHECK_FAILED with its report
  check('its gate fails (regression/economy)', C.ok && qcr?.gate?.status === 'failed' && qcr.results.some((r) => r.key === 'regression/economy' && r.status === 'failed'), qcr?.gate ?? QC.error);
  const RC = cli('release.verify', { project: REF, build: C.result.build, qa_run: qcr.run });
  check('and its release is blocked by the failing gate (E_CHECK_FAILED, qa-gate named)', !RC.ok && RC.error.code === 'E_CHECK_FAILED' && failedGates(RC).includes('qa-gate'), RC.error);
  const mixed = cli('release.verify', { project: REF, build: C.result.build, qa_run: Q.result.run });
  check('a passing gate of another commit does not stand for it', !mixed.ok && failedGates(mixed).includes('same-commit') && failedGates(mixed).includes('same-source'), failedGates(mixed));
  // ---- release and rollback rehearsed in an isolated copy
  const RH = cli('release.rehearse', { project: REF, build: C.result.build, current: A.result.build });
  check('release.rehearse: the candidate as built differs, and the rollback restores what was deployed byte for byte (docs/ never written)', RH.ok && RH.result.ok && RH.result.steps.find((s) => /candidate/.test(s.step))?.differs === true && RH.result.steps.find((s) => /candidate/.test(s.step))?.as_built === true && RH.result.rollback.restored_identical && RH.result.docs_written === false, RH.result ?? RH.error);
  // ---- F4: games that stop, and that err after they start, from seeded commits of the reference
  const mainGd = path.join(W, 'gamo-studio', 'reference', 'sandbox', 'scripts', 'main.gd');
  const seedMain = (label, insert) => { gitW('checkout', '-q', '--detach', head); const t = fs.readFileSync(mainGd, 'utf8'); fs.writeFileSync(mainGd, t.replace('func _ready() -> void:\n', `func _ready() -> void:\n${insert}`)); return gitW('commit', '-q', '-m', `seeded: ${label}`, '--', 'gamo-studio/reference/sandbox/scripts/main.gd').status === 0; };
  const verifyBrowser = (label) => { const E = cli('build.export', { project: REF, label }); const VV = E.ok ? cli('build.verify', { project: REF, build: E.result.build }) : E; return { E, VV, vs: VV.result?.browser?.viewports ?? [] }; };
  const s1 = seedMain('quits in _ready', '\tget_tree().quit()\n\treturn\n'); const q1 = verifyBrowser('quits in _ready');
  // Godot 4.7's Web build keeps asking for animation frames after get_tree().quit(); the game's own canvas stops (N2)
  check('a game that quits in _ready fails the browser check on both viewports: it stopped (F4, review V6, re-review N2)', s1 && q1.VV.ok && q1.VV.result.ok === false && q1.vs.length === 2 && q1.vs.every((v) => !v.ok && v.engine_started && !v.running && /stopped|not drawn/.test(v.why)), q1.vs.map((v) => ({ why: v.why, frames: v.frames_after_draw })));
  const s1p = seedMain('pauses its tree once _ready is done', '\tget_tree().set_deferred("paused", true)\n'); const q1p = verifyBrowser('paused after _ready');
  check('a game that pauses its tree once _ready is done fails on both viewports: drawn, its loop still asking for frames, the canvas still (re-review N2, B2)', s1p && q1p.VV.ok && q1p.VV.result.ok === false && q1p.vs.length === 2 && q1p.vs.every((v) => !v.ok && v.engine_started && v.drawn && !v.running && /the game stopped/.test(v.why)), q1p.vs.map((v) => ({ why: v.why, frames: v.frames_after_draw, poked: v.poked })));
  const hang = () => { gitW('checkout', '-q', '--detach', head); const t = fs.readFileSync(mainGd, 'utf8'); fs.writeFileSync(mainGd, `${t.replace('func _ready() -> void:\n', 'func _ready() -> void:\n\tget_tree().create_timer(4.0).timeout.connect(_acceptance_hang)\n')}\n\nfunc _acceptance_hang() -> void:\n\twhile true:\n\t\tpass\n`); return gitW('commit', '-q', '-m', 'seeded: hangs 4 s after it starts', '--', 'gamo-studio/reference/sandbox/scripts/main.gd').status === 0; };
  const s1h = hang(); const t1h = Date.now(); const q1h = verifyBrowser('hangs');
  check('a game whose main thread hangs four seconds after it starts fails on both viewports, and the check returns (re-review N2, B5)', s1h && q1h.VV.ok && q1h.VV.result.ok === false && q1h.vs.length === 2 && q1h.vs.every((v) => !v.ok && /stopped responding/.test(v.why)), { s: Math.round((Date.now() - t1h) / 1000), vs: q1h.vs.map((v) => v.why) });
  const s2 = seedMain('errs 3 s after it starts', '\tget_tree().create_timer(3.0).timeout.connect(func() -> void: push_error("acceptance: a late error"))\n'); const q2 = verifyBrowser('late error');
  check('a game that errs three seconds after it starts fails the browser check, the error seen after the first draw (F4, review V3)', s2 && q2.VV.ok && q2.VV.result.ok === false && q2.vs.length === 2 && q2.vs.every((v) => v.engine_started && v.console_errors.some((e) => /a late error/.test(e.text))), q2.vs.map((v) => ({ why: v.why, errors: v.console_errors })));
  save('browser-seeded.json', { quits: q1.vs, paused: q1p.vs, hangs: q1h.vs, late_error: q2.vs });
  gitW('checkout', '-q', '--detach', head);
  // ---- F2: Quadrillion Corn's fixture bridge, judged by its own rule; every game's bridges reported
  const bridges = {};
  for (const g of ['quadrillion-corn', 'popcorn-glory', 'windup', 'momonium', 'momonium-experiments', 'motorio', 'nowhere', REF]) { const I = cli('build.inspect', { project: g }); bridges[g] = I.ok ? I.result.bridges : { error: I.error }; }
  save('bridges.json', bridges);
  const devBridge = (r) => r?.rules?.find((x) => x.const === 'DEV_BRIDGE');
  const ic = bridges['quadrillion-corn']; const rule = devBridge(ic); const fx = ic?.openers?.find((o) => o.id === 'url:qa=fixture');
  check('build.inspect quadrillion-corn finds its ?qa=fixture bridge gated by DEV_BRIDGE, and Defs.gd\'s own rule "must be false in any release" (F2)', !!rule && fx?.gate?.name === 'DEV_BRIDGE' && fx.state === (rule.actual ? 'live' : 'off') && ic.ok === (rule.actual === false), { rule, fx });
  const CE = cli('build.export', { project: 'quadrillion-corn', label: 'corn as committed' });
  const CV = CE.ok ? cli('build.verify', { project: 'quadrillion-corn', build: CE.result.build }) : CE;
  const cb = CV.result?.checks?.find((c) => c.id === 'bridges');
  check(`Corn built from the clean commit (DEV_BRIDGE = ${rule?.actual}): its bridges check ${rule?.actual ? 'fails' : 'passes'} as its rule says, and every other check of the build passes`, CV.ok && cb && cb.ok === (rule.actual === false) && CV.result.checks.filter((c) => c.id !== 'bridges').every((c) => c.ok), CV.result?.checks ?? CV.error);
  const CR = CE.ok ? cli('release.verify', { project: 'quadrillion-corn', build: CE.result.build }) : CE;
  check('and release.verify names the bridges gate when the rule is broken', !CR.ok && failedGates(CR).includes('bridges') === (rule?.actual === true), failedGates(CR));
  const defs = path.join(W, 'quadrillion-corn', 'scripts', 'Defs.gd'); const dt = fs.readFileSync(defs, 'utf8');
  fs.writeFileSync(defs, dt.replace(/const DEV_BRIDGE := (true|false)/, (_m, v) => `const DEV_BRIDGE := ${v === 'true' ? 'false' : 'true'}`));
  const flipped = gitW('commit', '-q', '-m', 'seeded: DEV_BRIDGE flipped', '--', 'quadrillion-corn/scripts/Defs.gd').status === 0;
  const CF = cli('build.export', { project: 'quadrillion-corn', label: 'DEV_BRIDGE flipped' }); const fb = CF.result?.manifest?.bridges;
  check('the same game with DEV_BRIDGE flipped: the opener and the verdict flip with it', flipped && CF.ok && devBridge(fb)?.actual === !rule?.actual && fb.ok === (rule?.actual === true) && fb.openers.find((o) => o.id === 'url:qa=fixture')?.state === (rule?.actual ? 'off' : 'live'), fb?.summary ?? CF.error);
  gitW('checkout', '-q', '--detach', head);
  // ---- F8: what deploy-web.sh writes is not the verified build's file; it is checked again where it was deployed
  const WE = cli('build.export', { project: 'windup', label: 'windup to deploy' });
  const WR = WE.ok ? cli('release.verify', { project: 'windup', build: WE.result.build }) : WE;   // blocked (its ?dev=1, no QA gate): journalled
  const deploy = () => spawnSync('bash', [path.join(W, 'deploy-web.sh'), 'windup'], { cwd: W, encoding: 'utf8', env: { ...genv, GODOT: process.env.GODOT || 'godot' }, timeout: 1200000 });
  const failedChecks = (r) => (r.ok ? [] : (r.error?.details?.checks ?? []).filter((c) => !c.ok).map((c) => c.id));
  const d1 = deploy(); const CD = WE.ok ? cli('release.check-deployed', { project: 'windup', build: WE.result.build }) : WE;
  check('deploy-web.sh in the scratch clone, then release.check-deployed: the deployed pack, version, page, runner, loader, engine and every page are the verified build\'s and it runs in Chromium; it is refused only because release.verify blocked that build (F8, N3, N5)', d1.status === 0 && !WR.ok && failedChecks(CD).join() === 'release-verified' && ['pack-files', 'version', 'page', 'runner', 'loader', 'files', 'engine', 'bridges', 'browser'].every((id) => CD.error?.details?.checks?.some((c) => c.id === id && c.ok)), { failed: failedChecks(CD), checks: CD.error?.details?.checks ?? CD.result ?? CD.error, deploy: d1.stderr?.slice(-400) });
  save('check-deployed.json', CD.result ?? CD.error);
  // the re-review's p9: an uncommitted export preset puts a script on the page that sets the E2E bridge's global from the
  // address; the pack is the same, the page is not (N3)
  const presets = path.join(W, 'windup', 'export_presets.cfg'); const pt = fs.readFileSync(presets, 'utf8');
  fs.writeFileSync(presets, pt.replace(/^html\/head_include="(.*)"$/m, (_m, v) => `html/head_include="${v}<script>if (new URLSearchParams(location.search).has('e2e')) window.WINDUP_E2E = true;</script>"`));
  const dp = deploy(); gitW('checkout', '-q', '--', 'windup/export_presets.cfg');
  const CDP = cli('release.check-deployed', { project: 'windup', build: WE.result.build, browser: false });
  check('a deploy whose page carries a script the verified build did not (an uncommitted head_include): release.check-deployed fails the page, the runner and the bridges, the pack still the same (N3)', dp.status === 0 && ['page', 'runner', 'bridges'].every((id) => failedChecks(CDP).includes(id)) && !failedChecks(CDP).includes('pack-files') && /page:WINDUP_E2E ungated/.test(CDP.error?.details?.checks?.find((c) => c.id === 'bridges')?.detail ?? ''), { failed: failedChecks(CDP), bridges: CDP.error?.details?.checks?.find((c) => c.id === 'bridges')?.detail });
  save('check-deployed-head-include.json', CDP.error ?? CDP.result);
  const bal = path.join(W, 'windup', 'data', 'balance.json'); fs.appendFileSync(bal, '\n');
  const d2 = deploy(); gitW('checkout', '-q', '--', 'windup/data/balance.json');
  const CD2 = cli('release.check-deployed', { project: 'windup', build: WE.result.build, browser: false });
  check('a deploy of a changed game folder is not the verified build: release.check-deployed fails and names the file', d2.status === 0 && !CD2.ok && CD2.error.code === 'E_CHECK_FAILED' && (CD2.error.details.checks.find((c) => c.id === 'pack-files')?.detail?.differ ?? []).includes('data/balance.json'), CD2.error ?? CD2.result);
  cli('daemon.stop');
  // ---- an independent build: the plain engine, no Studio service, the game folder as deploy-web.sh exports it (in place,
  // its tests/ there), and the same folder without its export-excluded files (as Studio's session copy has it)
  gitW('checkout', '-q', '--detach', head);
  const godot = process.env.GODOT || 'godot'; const { readPck } = await import(pathToFileURL(path.join(W, 'gamo-studio', 'src', 'runtime', 'pck.mjs')).href);
  const plain = (name, dropExcluded) => {
    const dir = path.join(scratch, name); fs.cpSync(path.join(W, 'gamo-studio', 'reference', 'sandbox'), dir, { recursive: true });
    fs.rmSync(path.join(dir, '.godot'), { recursive: true, force: true }); if (dropExcluded) fs.rmSync(path.join(dir, 'tests'), { recursive: true, force: true }); fs.mkdirSync(path.join(dir, 'out'));
    const imp = spawnSync(godot, ['--headless', '--path', dir, '--import'], { encoding: 'utf8', timeout: 600000, env: genv });
    const ex = spawnSync(godot, ['--headless', '--path', dir, '--export-release', 'Web', path.join(dir, 'out', 'index.html')], { encoding: 'utf8', timeout: 600000, env: genv });
    const f = path.join(dir, 'out', 'index.pck'); return { ok: imp.status === 0 && ex.status === 0 && fs.existsSync(f), file: f, err: (ex.stderr ?? '').slice(-300) };
  };
  const entries = (f) => { const b = fs.readFileSync(f); return readPck(f).entries.map((e) => `${e.path} ${sha(b.subarray(Number(e.offset), Number(e.offset) + Number(e.size)))}`); };
  const studioPck = path.join(home, 'runs', A.result.build, 'artifacts', 'web', 'index.pck');
  const p1 = plain('independent', false); const t1 = p1.ok ? fs.readFileSync(p1.file).toString('latin1') : '';
  check('an independent build of the game folder as it is, with the plain engine and no Studio service: nothing of Studio in its pack', p1.ok && !/gamo-studio|studio\/runner|adapter\.gd/.test(t1), p1.err);
  check('its pack holds the same files, byte for byte and in the same order, as Studio\'s build', p1.ok && JSON.stringify(entries(p1.file)) === JSON.stringify(entries(studioPck)));
  const p2 = plain('independent-excluded', true);
  check('and without the export-excluded files (as Studio\'s copy has it), the pack is byte-identical to Studio\'s', p2.ok && sha(fs.readFileSync(p2.file)) === A.result.manifest.pack.sha256, { independent: p2.ok ? sha(fs.readFileSync(p2.file)) : null, studio: A.result.manifest.pack.sha256, with_tests: p1.ok ? sha(fs.readFileSync(p1.file)) : null });
  check('every Godot started outside Studio wrote only its own scratch folders, never the person\'s (F13)', fs.existsSync(path.join(genv.XDG_DATA_HOME, 'godot', 'app_userdata', 'GAMO Studio Reference Sandbox')) && REAL.map(snap).every((s, i) => s === realBefore[i]), { scratch_userdata: fs.existsSync(path.join(genv.XDG_DATA_HOME, 'godot', 'app_userdata')) ? fs.readdirSync(path.join(genv.XDG_DATA_HOME, 'godot', 'app_userdata')) : null, real_changed: REAL.filter((d, i) => snap(d) !== realBefore[i]) });
  // ---- the deploy script, the site's discovery and the public catalogue: unchanged
  check('deploy-web.sh, the site\'s kept-dirs and to-docs are unchanged since before Steps 20–26', git('-C', W, 'diff', '--quiet', BASE, head, '--', 'deploy-web.sh', 'web/scripts/kept-dirs.mjs', 'web/scripts/to-docs.mjs').status === 0);
  const { keptDirs } = await import(pathToFileURL(path.join(W, 'web', 'scripts', 'kept-dirs.mjs')).href);
  const kept = [...keptDirs(W)].sort(); const tops = fs.readdirSync(W, { withFileTypes: true }).filter((e) => e.isDirectory() && fs.existsSync(path.join(W, e.name, 'project.godot'))).map((e) => e.name);
  check('the site\'s game discovery holds every top-level game and nothing of Studio', !kept.includes('gamo-studio') && tops.every((t) => kept.includes(t)) && !fs.existsSync(path.join(W, 'gamo-studio', 'project.godot')), kept);
  check('no Studio folder among the deployed games, no Studio game in the site\'s catalogue', !fs.existsSync(path.join(W, 'docs', 'gamo-studio')) && !/game\(['"]gamo-studio/.test(fs.readFileSync(path.join(W, 'web', 'app', 'page.jsx'), 'utf8')));
  check('the repository\'s own docs/ was not written (the deploys went to the scratch clone)', git('-C', REPO, 'status', '--porcelain', '--', 'docs').stdout.trim() === '');
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  try { cliOf?.('daemon.stop'); } catch {}
  git('-C', REPO, 'worktree', 'remove', '--force', W);
  fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify({ at: new Date().toISOString(), checks }, null, 1));
  if (process.env.GAMO_STUDIO_KEEP_TMP !== '1') { try { removeTree(scratch); } catch (e) { check(`the scratch was removed: ${e.message}`, false); } }
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exitCode = bad ? 1 : 0;
}
