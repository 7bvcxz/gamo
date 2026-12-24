// game.* (Step 31, doc/15-new-game.md): a new game from the template, what a game still lacks, its registration on the site, and a
// throwaway taken away again. These commands write into the checkout and into nothing else: they do not commit, push, deploy or register
// anywhere outside it. What is written is planned first; a dry run shows the plan.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import os from 'node:os';
import { spawnSync } from 'node:child_process';
import { StudioError } from '../../core/errors.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { discover } from '../../workspace/discover.mjs';
import { studioHome } from '../../workspace/home.mjs';
import { staticConformance, adapterPaths } from '../../workspace/conformance.mjs';
import { readManifest, commandDefs, registrationProblem } from '../../registry/manifests.mjs';
import { planGame, describe, templateInfo, sdkVersion, sdkInRange, endpointsIn, keysIn } from '../../workspace/template.mjs';
import { planRegistration, registeredIn } from '../../workspace/siteregister.mjs';
import { planScaffold } from '../../workspace/scaffold.mjs';
import { makeSessionCopy } from '../../workspace/sessioncopy.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const ID = { type: 'string', pattern: '^[a-z][a-z0-9-]{1,39}$', description: 'the folder, the address and the Studio id: small letters, digits and hyphens' }; const REV = { type: 'string', pattern: '^[0-9a-f]{64}$' };
const NAME = { type: 'string', pattern: '^(?![ .])(?!.*[\\u0000-\\u001f\\u007f])[^"\\\\/\\r\\n\\t{}<>|:*?]{0,59}[^"\\\\/\\r\\n\\t{}<>|:*? .]$', description: 'the name a player reads; it also names the folder of the player\'s saves, so it begins and ends with neither a blank nor a dot (the engine drops them)' }; const LINE = { type: 'string', minLength: 1, maxLength: 200, pattern: '^[^\\r\\n{}]+$' };
const FILES = { type: 'array', items: obj({ path: { type: 'string' }, bytes: { type: 'integer', 'x-unit': 'bytes' }, sha256: { type: 'string' } }, ['path', 'bytes', 'sha256']) };
const sha = (s) => crypto.createHash('sha256').update(s).digest('hex'); const git = (repo, ...a) => spawnSync('git', ['-C', repo, ...a], { encoding: 'utf8' });
const repoOf = (ctx) => ctx.repo ?? REPO_ROOT; const common = { capability: 'games', cancellable: false, errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_REVISION'] };
const AUTH = { ...common, side_effect: 'authoring', revisioned: true, dry_run: true, idempotent: false, timeout_ms: 60000 };

/** The project, or why there is none. */
function gameOf(repo, id) { const p = discover(repo).projects.find((x) => x.id === id && (x.kind === 'game' || x.kind === 'nested')); if (!p) throw new StudioError('E_UNSUPPORTED', `this checkout has no game ${id}`, { game: id }); return p; }

/** What of a game has changed since a commit: 'same', 'unknown' (no such commit here) or which files. Tests and tools count too: they are in the tree a session hashes. */
function changedSince(repo, commit, dir) {
  if (git(repo, 'cat-file', '-e', `${commit}^{commit}`).status !== 0) return 'unknown'; const d = git(repo, 'diff', '--name-only', commit, '--', dir).stdout.split('\n').filter(Boolean); const n = git(repo, 'ls-files', '--others', '--exclude-standard', '--', dir).stdout.split('\n').filter(Boolean);
  const all = [...new Set([...d, ...n])]; return all.length ? `${all.slice(0, 3).join(', ')}${all.length > 3 ? ` and ${all.length - 3} more` : ''}` : 'same';
}

/** Whether the game as a session would copy it now is the tree that was seen live: asked when the commits differ (conformed with uncommitted files that were committed since). */
function sameTree(repo, dir, sha256, includeDirty = true) {
  const at = fs.mkdtempSync(path.join(os.tmpdir(), 'gs-tree-')); try { return makeSessionCopy({ repo, gamePath: dir, dest: path.join(at, 'copy'), includeDirty }).source_tree_sha256 === sha256; } catch { return false; } finally { fs.rmSync(at, { recursive: true, force: true }); }
}

/** Why a game may not be made under this id and name, or null. */
function taken(repo, id, name, projects) {
  const top = fs.readdirSync(repo).find((x) => x.toLowerCase() === id); if (top) return `the checkout already has ${top}/`;
  for (const f of [`gamo-studio/adapters/${id}`, `docs/${id}`, `web/app/${id}`]) if (fs.existsSync(path.join(repo, f))) return `${f}/ is there already: a game of that id was here`;
  const same = projects.find((p) => (p.name ?? '').toLowerCase() === name.toLowerCase()); return same ? `${same.id} is called ${same.name}: two games of one name share the folder of the player's saves` : null;
}

const STAGE = '.gamo-studio-new-'; const alive = (pid) => { try { process.kill(pid, 0); return true; } catch (e) { return e.code === 'EPERM'; } };
/** One writer of new games at a time in a checkout; what a writer that died has left is cleared away. */
function alone(repo, fn) {
  const lock = path.join(repo, `${STAGE}lock`); const take = () => { try { fs.writeFileSync(lock, String(process.pid), { flag: 'wx' }); return true; } catch (e) { if (e.code !== 'EEXIST') throw e; return false; } };
  if (!take()) { const pid = Number(fs.readFileSync(lock, 'utf8')); if (pid && pid !== process.pid && alive(pid)) throw new StudioError('E_REVISION', `another game is being made in this checkout (process ${pid}): ask again; if that is not a Studio command, remove ${STAGE}lock`, { pid }); fs.rmSync(lock, { force: true }); if (!take()) throw new StudioError('E_REVISION', 'another game is being made in this checkout: ask again'); }
  try { for (const d of fs.readdirSync(repo)) { const m = /^\.gamo-studio-new-(\d+)-[0-9a-f]+$/.exec(d); if (m && !alive(Number(m[1]))) fs.rmSync(path.join(repo, d), { recursive: true, force: true }); } return fn(); } finally { fs.rmSync(lock, { force: true }); }
}
/** Whether a file of the checkout really lies in it: no link on the way leads out, and it is no link itself. */
function inside(repo, f) {
  const root = fs.realpathSync(repo); const full = path.join(repo, f); try { if (fs.lstatSync(full).isSymbolicLink()) return false; } catch {}
  let d = path.dirname(full); let rest = path.dirname(f); while (!fs.existsSync(d)) { d = path.dirname(d); rest = path.dirname(rest); } return fs.realpathSync(d) === path.join(root, rest);
}

/** Write a plan of new files, all of them or none: each folder is made beside its place and moved into it. */
function writeNew(repo, plan, roots) {
  const mark = `${STAGE}${process.pid}-${crypto.randomBytes(3).toString('hex')}`; const stage = path.join(repo, mark); const moved = [];
  try {
    for (const f of plan) { const t = path.join(stage, f.path); fs.mkdirSync(path.dirname(t), { recursive: true }); fs.writeFileSync(t, f.bytes, { flag: 'wx' }); }
    for (const r of roots) { const to = path.join(repo, r); if (fs.existsSync(to)) throw new StudioError('E_PATH', `${r}/ appeared meanwhile`); fs.mkdirSync(path.dirname(to), { recursive: true }); if (fs.realpathSync(path.dirname(to)) !== path.join(fs.realpathSync(repo), path.dirname(r))) throw new StudioError('E_PATH', `${path.dirname(r)} leads out of the checkout`); fs.renameSync(path.join(stage, r), to); moved.push(to); }
  } catch (e) { for (const m of moved) fs.rmSync(m, { recursive: true, force: true }); throw e; } finally { fs.rmSync(stage, { recursive: true, force: true }); }
}

/** The site's files, all of them or none: written beside their places first, then moved in; what was moved is put back when one cannot be. */
function writeAll(repo, plan) {
  const tmp = (f) => `${path.join(repo, f.path)}.tmp-${process.pid}`; const made = []; const done = [];
  try {
    for (const f of plan) { const d = path.dirname(path.join(repo, f.path)); const top = fs.mkdirSync(d, { recursive: true }); if (top) made.push(top); fs.writeFileSync(tmp(f), f.after); }
    for (const f of plan) { fs.renameSync(tmp(f), path.join(repo, f.path)); done.push(f); }
  } catch (e) {
    for (const f of done) { if (f.before === null) fs.rmSync(path.join(repo, f.path), { force: true }); else fs.writeFileSync(path.join(repo, f.path), f.before); } for (const f of plan) try { fs.rmSync(tmp(f), { force: true }); } catch {} for (const d of made) fs.rmSync(d, { recursive: true, force: true });
    throw new StudioError('E_PATH', `the site could not be written (${e.code ?? ''} ${e.path ?? e.message}): nothing was changed`, { path: e.path ?? null });
  }
}

export function register(reg) {
  reg.register({ ...AUTH, id: 'game.init', version: '1.0.0', summary: 'Make a new game from the template: its folder, its Studio adapter, a scenario, a matrix and a quality gate; nothing is committed, deployed or registered',
    input: obj({ id: ID, name: NAME, blurb: { ...LINE, description: 'one sentence: what the player does and what happens' }, expected_revision: { ...REV, description: 'inventory_sha256 of workspace.inventory: the games as they were when this one was thought of' } }, ['id', 'name', 'expected_revision']),
    output: obj({ game: { type: 'string' }, template: { type: 'string' }, sdk: { type: 'string' }, files: FILES, written: { type: 'boolean' }, next: { type: 'array', items: { type: 'string' } } }, ['game', 'files', 'written', 'next']),
    examples: [{ input: { id: 'paper-boat', name: 'Paper Boat', blurb: 'Tap the water and the boat goes.', expected_revision: 'a'.repeat(64) }, cli: 'gstudio game.init --id paper-boat --name "Paper Boat" --expected-revision <sha256> --allow authoring --dry-run' }],
  }, (inp, ctx) => {
    const repo = repoOf(ctx); const inv = discover(repo);
    if (inv.inventory_sha256 !== inp.expected_revision) throw new StudioError('E_REVISION', `the games of this checkout are at ${inv.inventory_sha256}, not ${inp.expected_revision}`, { revision: inv.inventory_sha256 });
    const free = (projects) => { const no = taken(repo, inp.id, inp.name, projects); if (no) throw new StudioError('E_PATH', `no game ${inp.id}: ${no}`, { id: inp.id }); }; free(inv.projects);
    const plan = planGame({ id: inp.id, name: inp.name, blurb: inp.blurb ?? '아직 한 문장이 없다. FUN_FIRST.md의 첫 칸부터 채운다.', sdk_version: sdkVersion() }); if (!ctx.dryRun) alone(repo, () => { free(discover(repo).projects); writeNew(repo, plan, [inp.id, `gamo-studio/adapters/${inp.id}`]); });
    return { game: inp.id, template: templateInfo().version, sdk: sdkVersion(), files: describe(plan), written: !ctx.dryRun, next: [`godot --headless --path ${inp.id} --import`, `git add ${inp.id} gamo-studio/adapters/${inp.id} && git commit`, `gstudio adapter.conformance --project ${inp.id}   (its manifest_sha256 is the next command's revision)`, `gstudio adapter.conform --project ${inp.id} --expected-revision <sha256> --allow authoring`, `git commit gamo-studio/adapters/${inp.id} -m …   (the live check is written into studio.json)`, `gstudio game.doctor --game ${inp.id}`] };
  });

  reg.register({ ...AUTH, id: 'game.scaffold', version: '1.0.0', summary: 'Begin an adapter for a game that exists already: a manifest that claims nothing yet, a script that only watches, a page of what is still to be answered; the game is not touched',
    input: obj({ game: { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' }, expected_revision: { ...REV, description: 'inventory_sha256 of workspace.inventory' } }, ['game', 'expected_revision']),
    output: obj({ game: { type: 'string' }, files: FILES, written: { type: 'boolean' }, found: obj({ functions: { type: 'integer', 'x-unit': 'count' }, other_clocks: { type: 'integer', 'x-unit': 'count' }, luck: { type: 'integer', 'x-unit': 'count' }, in_the_way: { type: 'integer', 'x-unit': 'count' }, actions: { type: 'array', items: { type: 'string' } }, player_files: { type: 'array', items: { type: 'string' } } }), next: { type: 'array', items: { type: 'string' } } }, ['game', 'files', 'written', 'found', 'next']),
    examples: [{ input: { game: 'gunslinger', expected_revision: 'a'.repeat(64) }, cli: 'gstudio game.scaffold --game gunslinger --expected-revision <sha256> --allow authoring --dry-run' }],
  }, (inp, ctx) => {
    const repo = repoOf(ctx); const inv = discover(repo); if (inv.inventory_sha256 !== inp.expected_revision) throw new StudioError('E_REVISION', `the games of this checkout are at ${inv.inventory_sha256}, not ${inp.expected_revision}`, { revision: inv.inventory_sha256 });
    const p = gameOf(repo, inp.game); const at = `gamo-studio/adapters/${p.id}`; if (fs.existsSync(path.join(repo, at))) throw new StudioError('E_PATH', `${at}/ is there already: game.doctor says what it lacks`, { game: p.id });
    const { files, survey: s } = planScaffold(p, repo, sdkVersion()); if (!ctx.dryRun) alone(repo, () => writeNew(repo, files, [at]));
    return { game: p.id, files: describe(files), written: !ctx.dryRun, found: { functions: s.sites.length, other_clocks: s.time.length, luck: s.luck.length, in_the_way: s.efs.length, actions: s.actions, player_files: s.files }, next: [`read ${at}/SCAFFOLD.md: six questions, in order`, `gstudio adapter.conformance --project ${p.id}   (fails by name until they are answered)`, `gstudio game.doctor --game ${p.id}`] };
  });

  reg.register({ ...common, id: 'game.doctor', version: '1.0.0', summary: 'What a game has and what it still lacks: project, export, tests, adapter, SDK, scenarios, gate, addresses and keys, registration', side_effect: 'read', idempotent: true, timeout_ms: 120000,
    input: obj({ game: { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' } }, ['game']),
    output: obj({ game: { type: 'string' }, status: { enum: ['ready', 'unfinished', 'broken'] }, checks: { type: 'array', items: obj({ id: { type: 'string' }, status: { enum: ['ok', 'missing', 'broken', 'note'] }, says: { type: 'string' }, fix: { type: 'string' } }, ['id', 'status', 'says']) }, registered: { type: 'object' }, sdk: { type: 'string' } }, ['game', 'status', 'checks']),
    examples: [{ input: { game: 'motorio' }, cli: 'gstudio game.doctor --game motorio' }],
  }, (inp, ctx) => {
    const repo = repoOf(ctx); const p = gameOf(repo, inp.game); const dir = path.join(repo, p.path); const checks = []; const say = (id, status, says, fix) => checks.push({ id, status, says, ...(fix ? { fix } : {}) }); const has = (f) => fs.existsSync(path.join(dir, f));
    const scene = p.main_scene?.replace('res://', ''); say('project', p.name && scene && has(scene) ? 'ok' : 'broken', p.name ? `${p.name} ${p.version ?? '(no version)'}, ${scene ? `opens ${scene}${has(scene) ? '' : ', which is not there'}` : 'has no main scene'}` : 'project.godot names no game', 'project.godot: config/name, config/version, run/main_scene');
    const web = p.exports.find((e) => e.name === 'Web'); say('export', web ? (/tests\//.test(web.exclude_filter) || !has('tests') ? 'ok' : 'missing') : 'missing', web ? `a Web preset that leaves out ${web.exclude_filter || 'nothing'}` : 'no Web preset: deploy-web.sh skips the game', web ? 'export_presets.cfg: exclude_filter "tests/*,tools/*"' : 'export_presets.cfg: a preset named Web');
    const tests = has('tests') ? fs.readdirSync(path.join(dir, 'tests'), { recursive: true }).filter((f) => /test_[^/]*\.gd$/.test(String(f))).length : 0; say('tests', tests ? 'ok' : 'missing', `${tests} test files of its own`, 'tests/test_<what>.gd, a script that ends itself with quit(failures)');
    const ends = endpointsIn(dir); say('addresses', ends.length ? 'note' : 'ok', ends.length ? `${ends.length} in what the game ships: ${ends.slice(0, 3).map((e) => `${e.file}:${e.line} ${e.what}`).join('; ')}` : 'no address in what the game ships');
    const keys = keysIn(dir); say('keys', keys.length ? 'broken' : 'ok', keys.length ? `${keys.length} places look like a key or a password (not shown): ${keys.slice(0, 5).map((e) => `${e.file}:${e.line}`).join(', ')}` : 'nothing that looks like a key in the text files of the folder', 'if it is one: take it out of the file and of the history before anything is pushed, and make a new one, for this repository is public. If it is none: "not a key" anywhere on its line');
    const a = adapterPaths(p, repo); if (!fs.existsSync(a.manifest)) say('adapter', 'missing', 'Studio cannot read this game', `gstudio game.scaffold --game ${p.id} begins one; then doc/10-game-integration.md`);
    else {
      const read = readManifest(a.manifest, p.id); const m = read.manifest; const no = read.error ?? registrationProblem(commandDefs(p.id, m)); say('manifest', no ? 'broken' : 'ok', no ?? `${m.commands.length} commands, ${m.frame_loop_inventory.length} functions classified`);
      if (m) {
        const v = sdkVersion(); const fits = sdkInRange(v, m.sdk_range); say('sdk', fits ? 'ok' : 'broken', `it asks for ${m.sdk_range}; this Studio has ${v}`, 'read sdk/README.md for what changed, then the range and adapter.conform');
        const r = staticConformance(p, repo); const bad = r.checks.filter((c) => !c.ok); say('conformance', bad.length ? 'broken' : 'ok', bad.length ? `${bad.length} of ${r.checks.length} static checks fail: ${bad.map((c) => c.id.split(' ')[0]).join(', ')}` : `${r.checks.length} static checks hold`, `gstudio adapter.conformance --project ${p.id}`);
        const at = m.verified_game_commit?.slice(0, 8); const quick = !m.verified_source_tree_sha256 ? null : changedSince(repo, m.verified_game_commit, p.path); const since = quick === null || quick === 'same' || !sameTree(repo, p.path, m.verified_source_tree_sha256) ? quick : 'same';
        const committed = since && !['same', 'unknown'].includes(since) && sameTree(repo, p.path, m.verified_source_tree_sha256, false);   // a session starts from the commit: that one was seen, and what lies beside it was not
        say('verified', since === 'same' ? 'ok' : 'missing', committed ? `a live session was seen on this game as it is committed; what is changed since and not committed was not (${since}): a session has it only with include_dirty, and says NOT-MEASURED` : since === null ? 'no live session has been seen yet' : since === 'same' ? `a live session was seen on this game (commit ${at})` : since === 'unknown' ? `a live session was seen on commit ${at}, which this checkout does not have: whether the game is still that one is not known` : `a live session was seen on commit ${at}, and the game has changed since (${since}): its sessions say NOT-MEASURED`, `gstudio adapter.conform --project ${p.id}, then commit studio.json`);
        const count = (d) => { const x = d ? path.join(path.dirname(a.manifest), d) : null; return x && fs.existsSync(x) ? fs.readdirSync(x).filter((f) => f.endsWith('.json')).length : 0; };
        const sc = count(m.scenarios?.dir); say('scenarios', sc ? 'ok' : 'missing', `${sc} routes through the game`, 'adapters/<game>/scenarios/'); const ts = count(m.timescale?.dir); say('time', ts ? 'ok' : 'missing', `${ts} time-equivalence matrices`, 'adapters/<game>/timescale/');
        const qa = m.qa?.dir ? count(`${m.qa.dir}/suites`) : 0; say('gate', qa ? 'ok' : 'missing', qa ? `${qa} suites of a quality gate (gstudio qa.discover)` : 'no quality gate', 'adapters/<game>/qa/');
      }
    }
    const registered = registeredIn(repo, p.path); const n = Object.values(registered).filter(Boolean).length; say('registration', n === 5 ? 'ok' : 'note', n === 5 ? 'the site knows it in all five places' : n ? `the site knows it in ${n} of five places: ${Object.entries(registered).filter(([, x]) => !x).map(([k]) => k).join(', ')} missing` : 'the site does not know it; that is right until the owner approves it', 'gstudio game.register');
    if (!has('FUN_FIRST.md') && has('README.md') && /GAMO Studio의 템플릿/.test(fs.readFileSync(path.join(dir, 'README.md'), 'utf8'))) say('fun-first', 'missing', 'FUN_FIRST.md is gone: what the player does, what happens and why again is written nowhere', 'templates/game/FUN_FIRST.md.tmpl');
    if (has('FUN_FIRST.md')) { const empty = (fs.readFileSync(path.join(dir, 'FUN_FIRST.md'), 'utf8').match(/^- (플레이어가|그때|그래서).*: *$/gm) ?? []).length; say('fun-first', empty ? 'missing' : 'ok', empty ? `${empty} of the three sentences of FUN_FIRST.md are empty` : 'what the player does, what happens and why again: written', 'FUN_FIRST.md §1'); }
    return { game: p.id, status: checks.some((c) => c.status === 'broken') ? 'broken' : checks.some((c) => c.status === 'missing') ? 'unfinished' : 'ready', checks, registered, sdk: sdkVersion() };
  });

  // of what is there and of what would be written: another text is another revision
  const siteRev = (plan) => sha(JSON.stringify(plan.map((f) => [f.path, f.before === null ? null : sha(f.before), sha(f.after)])));
  reg.register({ ...AUTH, id: 'game.register', version: '1.0.0', summary: 'Register an approved game on the repository\'s site: the list, the documents, the card, the redirects and its page; run it dry first for the revision', input: obj({ game: ID, name: NAME, blurb: LINE, question: { ...LINE, description: 'what this game is there to find out: the first line of its page' }, approved: { type: 'string', maxLength: 500, pattern: '^(https?://[^\\s]+|(#|결정 #|Decision #)[0-9]+)( [^\\r\\n\\u2028\\u2029]*)?$', description: 'where the owner approved it: the address of an issue or a comment, #<issue>, or Decision #<number>. It is written into the game\'s page. Studio does not approve games, and does not look whether the place says so' }, expected_revision: { ...REV, description: 'revision of the dry run; any 64 zeros for the dry run itself' } }, ['game', 'name', 'blurb', 'question', 'approved', 'expected_revision']),
    output: obj({ game: { type: 'string' }, revision: REV, changes: { type: 'array', items: obj({ path: { type: 'string' }, new_file: { type: 'boolean' }, added: { type: 'array', items: { type: 'string' } } }, ['path', 'new_file', 'added']) }, written: { type: 'boolean' }, approved: { type: 'string' }, next: { type: 'array', items: { type: 'string' } } }, ['game', 'revision', 'changes', 'written']),
    examples: [{ input: { game: 'paper-boat', name: 'Paper Boat', blurb: '물을 누르면 배가 갑니다.', question: '누르는 것이 즐거운가?', approved: 'https://github.com/owner/repo/issues/1#issuecomment-1', expected_revision: '0'.repeat(64) }, cli: 'gstudio game.register --game paper-boat … --allow authoring --dry-run' }],
  }, (inp, ctx) => {
    const repo = repoOf(ctx); const p = gameOf(repo, inp.game); if (p.kind !== 'game') throw new StudioError('E_UNSUPPORTED', `${p.id} is a part of ${p.path.split('/')[0]}: it has no place of its own on the site`);
    const plan = planRegistration(repo, { id: p.id, name: inp.name, blurb: inp.blurb, question: inp.question, approved: inp.approved }); const revision = siteRev(plan); const out = plan.find((f) => !inside(repo, f.path)); if (out) throw new StudioError('E_PATH', `${out.path} leads out of the checkout: nothing was written`, { path: out.path });
    if (!ctx.dryRun) alone(repo, () => { const now = siteRev(planRegistration(repo, { id: p.id, name: inp.name, blurb: inp.blurb, question: inp.question, approved: inp.approved })); if (now !== inp.expected_revision) throw new StudioError('E_REVISION', `the site's files are at ${now}, not ${inp.expected_revision}`, { revision: now }); writeAll(repo, plan); });
    const added = (f) => { const old = new Set((f.before ?? '').split('\n')); return f.after.split('\n').filter((l) => l.trim() && !old.has(l)).slice(0, 40); };
    return { game: p.id, revision, changes: plan.map((f) => ({ path: f.path, new_file: f.before === null, added: added(f) })), written: !ctx.dryRun, approved: inp.approved, next: plan.length === 0 ? ['nothing to do: the site has it in all five places. Its words are changed there by hand'] : ['npm --prefix web run build   (the site still builds)', 'commit it with the game; the deploy and any registration outside this repository are the owner\'s'] };
  });

  reg.register({ ...common, id: 'game.remove', version: '1.0.0', summary: 'Take a throwaway game away again (its folder, its adapter, its page): moved into the Studio home, never deleted; refused for a game that a remote branch has or had, or that was deployed or registered', side_effect: 'destructive', dry_run: true, idempotent: false, timeout_ms: 60000,
    input: obj({ game: ID, confirm: { type: 'string', description: 'the game\'s id again' } }, ['game', 'confirm']), output: obj({ game: { type: 'string' }, moved: { type: 'array', items: { type: 'string' } }, to: { type: 'string' }, written: { type: 'boolean' } }, ['game', 'moved', 'to', 'written']),
    examples: [{ input: { game: 'paper-boat', confirm: 'paper-boat' }, cli: 'gstudio game.remove --game paper-boat --confirm paper-boat --allow destructive --dry-run' }],
  }, (inp, ctx) => {
    // what a removal that died between its folders has left is finished: an adapter of a game that is nowhere, or the page this Studio made for one
    const repo = repoOf(ctx); const known = discover(repo).projects.find((x) => x.id === inp.game); const page = path.join(repo, 'web', 'app', inp.game, 'doc', 'page.jsx');
    const rests = !known && (fs.existsSync(path.join(repo, 'gamo-studio', 'adapters', inp.game, 'studio.json')) || (fs.existsSync(page) && fs.readFileSync(page, 'utf8').includes(`game('/${inp.game}/')`))); const p = rests ? { id: inp.game, path: inp.game, kind: 'game' } : gameOf(repo, inp.game);
    if (inp.confirm !== inp.game) throw new StudioError('E_SCHEMA', `confirm says ${inp.confirm}, not ${inp.game}`); if (p.kind !== 'game') throw new StudioError('E_UNSUPPORTED', `${p.id} is a part of another game`);
    const places = [p.path, `gamo-studio/adapters/${p.id}`, `web/app/${p.id}`]; for (const ref of git(repo, 'for-each-ref', '--format=%(refname)', 'refs/remotes').stdout.split('\n').filter((r) => r && !r.endsWith('/HEAD'))) if (git(repo, 'ls-tree', '-d', ref, '--', ...places).stdout.trim()) throw new StudioError('E_UNSUPPORTED', `${p.id} is in ${ref}: a game that was pushed is not Studio's to take away`, { ref });
    const was = git(repo, 'log', '--remotes', '-1', '--format=%h', '--', ...places).stdout.trim(); if (was) throw new StudioError('E_UNSUPPORTED', `${p.id} was pushed (commit ${was} of a remote branch): not Studio's to take away`, { commit: was });
    if (fs.existsSync(path.join(repo, 'docs', p.id))) throw new StudioError('E_UNSUPPORTED', `${p.id} was deployed (docs/${p.id})`); const reg5 = registeredIn(repo, p.id); const still = ['list', 'docs', 'card', 'redirects'].filter((k) => reg5[k]); if (still.length) throw new StudioError('E_UNSUPPORTED', `${p.id} is registered on the site (${still.join(', ')}): take that back first`, { registered: reg5 });
    const what = places.filter((f) => fs.existsSync(path.join(repo, f))); const to = path.join(ctx.home ?? studioHome(), 'removed-games', `${p.id}-${new Date().toISOString().replace(/[-:.]/g, '')}`);
    // all copies first: what dies in between leaves a game, or a rest that is asked to be removed again
    if (!ctx.dryRun) { for (const f of what) { const t = path.join(to, f); fs.mkdirSync(path.dirname(t), { recursive: true }); fs.cpSync(path.join(repo, f), t, { recursive: true, errorOnExist: true, verbatimSymlinks: true }); } for (const f of what) fs.rmSync(path.join(repo, f), { recursive: true }); }
    return { game: p.id, moved: what, to, written: !ctx.dryRun };
  });
}
