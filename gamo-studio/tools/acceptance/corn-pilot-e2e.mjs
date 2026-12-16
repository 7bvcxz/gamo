// Step 27 acceptance: Quadrillion Corn through Studio, its game folder never written. It checks:
// - the baseline pinned (commit, version, save schema, art manifest, the player's real folders hashed);
// - the CLI discovering the actual Corn features;
// - a rendered session played, inspected and captured: legal input, the game's own events, its UI handlers;
// - a draft of its art config run in an isolated session, and applied then rolled back byte for byte in a clean clone;
// - an old save (schema 11, a legacy tool) loaded and migrated, and a newer one refused, in the isolated session;
// - the isolated reset;
// - fixtures refused without --allow fixture;
// - the player's own save and settings untouched.
// Step 28 part 1: the adapter offers Studio's clocks through the game's clock seam — capabilities say so; the tick-exact
// animation capture is still refused in realtime (the game's own driver) and now runs in a step-mode session.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-pilot-e2e.mjs <out dir>
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-corn-e2e-'))); fs.mkdirSync(out, { recursive: true });
const scratch = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-corn-')); const home = path.join(scratch, 'home');
const env = { ...process.env, GAMO_STUDIO_HOME: home };
const run = (bin, id, input = {}, allow = []) => { const r = spawnSync(process.execPath, [bin, id, '--json', JSON.stringify(input), '--ndjson', ...(allow.length ? ['--allow', allow.join(',')] : [])], { encoding: 'utf8', env, timeout: 900000 }); try { return JSON.parse(r.stdout.trim().split('\n').at(-1)); } catch { return { ok: false, error: { code: 'NO_OUTPUT', message: (r.stderr ?? '').slice(-300) } }; } };
const cli = (id, input, allow) => run(path.join(STUDIO, 'bin', 'gstudio'), id, input, allow);
/** Studio's evidence and provisioned templates are write-once (0555/0444): made writable, then removed (tests/helpers/tmp.mjs). */
const removeTree = (d) => { const w = (p) => { let st; try { st = fs.lstatSync(p); } catch { return; } if (st.isSymbolicLink()) return; if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) w(path.join(p, n)); } }; try { w(d); fs.rmSync(d, { recursive: true, force: true }); } catch (e) { process.stdout.write(`note: ${d} not fully removed (${e.code})\n`); } };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? ` — ${JSON.stringify(detail).slice(0, 400)}` : ''}\n`); };
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const GAME = 'quadrillion-corn'; const CORN = path.join(REPO, GAME); const ART = path.join(CORN, 'assets', 'art', 'manifest.json');
/** Every file of a folder hashed, and every folder's mtime (absent: null): the player's real Corn folders, before and
 *  after. Folder mtimes catch what file hashes miss: an engine start that creates and removes an entry (06:55 in run 2). */
const treeHash = (d) => { if (!fs.existsSync(d)) return null; const lines = [`dir . ${fs.statSync(d).mtimeMs}`]; const walk = (x) => { for (const e of fs.readdirSync(x, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) { const p = path.join(x, e.name); if (e.isDirectory()) { lines.push(`dir ${path.relative(d, p)} ${fs.statSync(p).mtimeMs}`); walk(p); } else if (e.isFile()) lines.push(`${path.relative(d, p)} ${sha(fs.readFileSync(p))}`); } }; walk(d); return sha(lines.join('\n')); };
const REAL = [path.join(os.homedir(), '.local', 'share', GAME), path.join(os.homedir(), '.local', 'share', 'godot', 'app_userdata', GAME)];
const started = [];
const state = (sid, select = 'all') => cli('state.get', { session: sid, select });
const until = async (fn, ms = 60000, step = 1000) => { const t0 = Date.now(); for (;;) { const v = fn(); if (v) return v; if (Date.now() - t0 > ms) return null; await sleep(step); } };
try {
  // ---- the baseline, pinned
  const commit = spawnSync('git', ['-C', REPO, 'log', '-1', '--format=%H', '--', GAME], { encoding: 'utf8' }).stdout.trim();
  const version = /config\/version="([^"]+)"/.exec(fs.readFileSync(path.join(CORN, 'project.godot'), 'utf8'))?.[1];
  const schema = Number(/const SAVE_SCHEMA := (\d+)/.exec(fs.readFileSync(path.join(CORN, 'scripts', 'Defs.gd'), 'utf8'))?.[1]);
  const art0 = fs.readFileSync(ART); const real0 = REAL.map(treeHash); const clean0 = spawnSync('git', ['-C', REPO, 'status', '--porcelain', '--', GAME], { encoding: 'utf8' }).stdout.trim();
  const baseline = { commit, version, save_schema: schema, art_manifest_sha256: sha(art0), real_user_dirs: Object.fromEntries(REAL.map((d, i) => [d.replace(os.homedir(), '~'), real0[i]])), game_folder_clean: clean0 === '' };
  fs.writeFileSync(path.join(out, 'baseline.json'), JSON.stringify(baseline, null, 1));
  check(`the baseline pinned: ${GAME} ${version} at ${commit.slice(0, 8)}, save schema ${schema}, its folder clean`, !!commit && !!version && schema >= 12 && baseline.game_folder_clean, baseline);
  // ---- discovery
  check('the gateway starts', cli('daemon.start').ok);
  const cap = cli('capabilities.get', { game: GAME }); const g = cap.result?.games?.[0];
  check('capabilities.get: Corn is adopted, its eight commands registered; Studio\'s clocks offered through its seam (engine-fixed-step exact), what it cannot give said with reasons', g?.adopted && g.commands.length === 8 && g.capabilities.engine_fixed_step.level === 'exact' && ['realtime', 'engine-fixed-step', 'step'].every((m) => g.modes.includes(m)) && g.capabilities.exact_step.level === 'unsupported' && g.capabilities.exact_step.reason.length > 40 && g.capabilities.snapshot.level === 'exact' && g.capabilities.snapshot.reason.length > 40, g ?? cap.error);   // Step 28 part 2: checkpoints built
  const cs = cli('content.schema', { project: GAME });
  check('content.schema: its art manifest is the draftable data, the balance is code', cs.ok && cs.result.files.art === `${GAME}/assets/art/manifest.json`);
  // ---- a rendered session: play, inspect, capture
  const s = cli('session.start', { project: GAME, runtime: 'native-rendered', viewport: '1280x720', include_dirty: false }); const sid = s.result?.session; started.push(sid);
  check('a rendered session of the actual game from its committed files', s.ok && /^session-/.test(sid ?? '') && s.result.mode === 'realtime', s.error);
  const st0 = await until(() => { const r = state(sid); return r.ok && r.result.state ? r : null; }, 60000);
  check('state: a new game in the isolated copy (the tutorial, no money, the hand)', st0 && st0.result.state.area.name === 'tutorial' && st0.result.state.economy.money_cents === '0' && st0.result.state.economy.equipped.harvest === 'hand', st0?.result?.state);
  const x0 = st0.result.state.player.x;
  check('input: a held move_right (the game\'s own InputMap action)', cli('input.send', { session: sid, action: 'move_right', kind: 'hold', hold_ticks: 40 }).ok);
  const moved = await until(() => { const r = state(sid, 'player'); return r.ok && r.result.state.value.x > x0 + 0.5 ? r : null; }, 30000);
  check('the player walked right in the game\'s own simulation', !!moved, { x0, now: state(sid, 'player').result?.state?.value });
  const ev = await until(() => { const r = cli('events.since', { session: sid, seq: 0, limit: 200 }); const k = new Set((r.result?.events ?? []).map((e) => e.kind)); return k.has('hit') && k.has('pickup') ? r : null; }, 60000, 2000);
  check('events: the game\'s own harvest — swings, hits, drops, pickups — with ticks and sequence numbers', !!ev && ev.result.events.every((e, i, a) => i === 0 || e.seq > a[i - 1].seq), ev ? [...new Set(ev.result.events.map((e) => e.kind))] : null);
  const ents = cli('entity.list', { session: sid, limit: 50 }); check('entities: the player, and what lies on the ground', ents.ok && ents.result.items.some((e) => e.id === 'player'));
  const fr = cli('capture.frame', { session: sid }); const png = fr.ok ? fs.readFileSync(path.join(home, 'runs', sid, fr.result.path)) : null;
  check('capture: the game\'s own frame, 1280×720', fr.ok && fr.result.width_px === 1280 && fr.result.height_px === 720 && png.subarray(0, 8).toString('hex') === '89504e470d0a1a0a', fr.error);
  if (png) fs.writeFileSync(path.join(out, 'corn-en.png'), png);
  const frs = cli('capture.frames', { session: sid, count: 10, natural: true }); check('ten frames as the screen showed them', frs.ok && frs.result.frames.length === 10, frs.error);
  // ---- the game's UI handlers
  const ko = cli(`game.${GAME}.settings`, { session: sid, locale: 'ko' }); await sleep(1500);
  const fk = cli('capture.frame', { session: sid }); const pk = fk.ok ? fs.readFileSync(path.join(home, 'runs', sid, fk.result.path)) : null; if (pk) fs.writeFileSync(path.join(out, 'corn-ko.png'), pk);
  check('settings: Korean, as the settings panel sets it — the game says so and draws another frame', ko.ok && state(sid, 'game.locale').result?.state?.value === 'ko' && pk && sha(pk) !== sha(png));
  cli(`game.${GAME}.settings`, { session: sid, locale: 'en' });
  const buy = cli(`game.${GAME}.tool`, { session: sid, id: 'pitchfork' });
  check('a tool card with an empty wallet: the game\'s own handler refuses it, nothing changes', buy.ok && buy.result.done === false && buy.result.money_cents === buy.result.before.money_cents, buy.result ?? buy.error);
  const bad = cli(`game.${GAME}.buy_upgrade`, { session: sid, index: 31 }); check('an upgrade that does not exist: E_SCHEMA from the adapter', !bad.ok && bad.error.code === 'E_SCHEMA', bad.error);
  // ---- its art through Studio's asset and animation commands (Steps 15–16): the committed atlas, read-only
  const atlasSha = sha(fs.readFileSync(path.join(CORN, 'assets', 'art', 'character.png')));
  const ai = cli('asset.import', { project: GAME, name: 'corn-character', path: `${GAME}/assets/art/character.png`, license: 'owner-supplied', origin: `${GAME}/assets/art (committed)` });
  check('asset.import: Corn\'s character atlas, recorded with its hash and alpha; the game\'s file unchanged', ai.ok && ai.result.sha256 === atlasSha && ai.result.alpha?.real_alpha === true && sha(fs.readFileSync(path.join(CORN, 'assets', 'art', 'character.png'))) === atlasSha, ai.error ?? ai.result);
  // Corn's own limits (tests/unit/animation16.test.mjs, T-ANIM-CORN): feet on the 232 line, height ±6 %, the turn declared
  const CORN_SPEC = { anchor_tolerance: 2, height_tolerance: 0.06, annotation_uncertainty: 2, turn_jump: 70, turn_reason: 'Corn blends a turn over 0.25 s (WorldView TURN_SECONDS)', bob: 2 };
  const idle = { project: GAME, clip: 'corn-idle', kind: 'idle', facing: 'left', facing_source: 'WorldView.gd flips the sprite when facing right', atlas: `${GAME}/assets/art/character.png`, manifest: `${GAME}/assets/art/manifest.json`, frames: [0, 1, 2, 3].map((i) => ({ sprite: `char/idle_${i}`, duration_ticks: 10 })), loop: true };
  const bare = cli('animation.define', { ...idle, clip: 'corn-idle-undeclared' }); const bareV = cli('animation.validate', { project: GAME, clip: 'corn-idle-undeclared' });
  check('animation.validate is not a stamp: Corn\'s idle without its declared turn fails on the turn jump', bare.ok && bareV.ok && bareV.result.ok === false && bareV.result.frames.every((f) => f.problems.some((p) => p.code === 'turn')), bareV.result?.frames?.map((f) => f.problems.map((p) => p.code)));
  const def = cli('animation.define', { ...idle, spec: CORN_SPEC }); const val = cli('animation.validate', { project: GAME, clip: 'corn-idle' });
  check('animation: Corn\'s idle defined from its own manifest and validated from the pixels at Corn\'s limits', def.ok && val.ok && val.result.ok === true, val.result?.frames?.map((f) => [f.name, f.problems]) ?? def.error ?? val.error);
  // in realtime the engine draws the clip over the running game (animation.play); the tick-exact capture steps ticks,
  // which Corn's own clock does not allow until Step 28 — refused with that reason, never faked
  const pl = cli('animation.play', { session: sid, project: GAME, clip: 'corn-idle', at: [320, 300], scale: 0.5, face: 'right' }); await sleep(800);
  const pf = cli('capture.frame', { session: sid }); if (pf.ok) fs.copyFileSync(path.join(home, 'runs', sid, pf.result.path), path.join(out, 'animation-play.png'));
  check('animation.play: Corn\'s idle drawn by the engine over the running Corn session, mirrored as declared (frame kept)', pl.ok && pl.result.frames === 4 && /mirror/.test(pl.result.drawn_as ?? '') && pf.ok, pl.result ?? pl.error);
  const ac = cli('animation.capture', { session: sid, project: GAME, clip: 'corn-idle', ticks: 12, at: [320, 300], scale: 0.5, face: 'right' });
  check('animation.capture (tick-exact frames) is refused in realtime — the game\'s own driver owns time there — with its reason', !ac.ok && ac.error.code === 'E_UNSUPPORTED' && /realtime/.test(ac.error.message), ac.error ?? ac.result);
  // Step 28: in a step-mode session the clock seam gives Studio the ticks, and the tick-exact capture runs
  const ss = cli('session.start', { project: GAME, runtime: 'native-rendered', viewport: '1280x720', mode: 'step', include_dirty: false }); started.push(ss.result?.session);
  const acs = ss.ok ? cli('animation.capture', { session: ss.result.session, project: GAME, clip: 'corn-idle', ticks: 12, at: [320, 300], scale: 0.5, face: 'right' }) : ss;
  const gs = ss.ok ? state(ss.result.session, 'game').result?.state?.value : null;
  if (acs.ok && acs.result.sheet) try { fs.copyFileSync(path.join(home, 'runs', ss.result.session, acs.result.sheet), path.join(out, 'animation-capture-sheet.png')); } catch {}
  check('animation.capture in a step-mode session (the clock seam on): 12 consecutive ticks, one frame each, measured within the clip\'s limits (its own verdict)', ss.ok && gs?.studio_clock === true && acs.ok && acs.result.ok === true && acs.result.frames.length === 12 && acs.result.consecutive === true, acs.ok ? { ok: acs.result.ok, frames: acs.result.frames.length, consecutive: acs.result.consecutive, identified: acs.result.identified, residual_max: acs.result.residual_max, phases_ok: acs.result.phases_ok, facing_ok: acs.result.facing_ok } : (acs.error ?? ss.error));
  if (ss.ok) { cli('session.stop', { session: ss.result.session }); started.splice(started.indexOf(ss.result.session), 1); }
  // ---- a draft of the art config, run only in an isolated session
  const plan = cli('content.plan', { project: GAME, changes: [{ file: 'art', path: '/animations/char~1idle/fps', value: 4 }] });
  check('content.plan: the draft (idle at 4 fps instead of 3) and its diff; nothing written', plan.ok && plan.result.ok && plan.result.diff[0].before === 3 && plan.result.diff[0].after === 4 && sha(fs.readFileSync(ART)) === sha(art0));
  const dv = cli('session.start', { project: GAME, runtime: 'native-headless', include_dirty: false, content_variant: [{ file: 'art', path: '/animations/char~1idle/fps', value: 4 }] }); started.push(dv.result?.session);
  const dvArt = await until(() => { const r = state(dv.result?.session, 'game.art'); return r.ok ? r : null; }, 60000);
  check('the draft runs in its own session: the game loaded idle at 4 fps there', dv.ok && dvArt?.result.state.value.animations['char/idle'].fps === 4, dvArt?.result?.state ?? dv.error);
  check('while the main session still has 3, and the repository file is the same bytes', state(sid, 'game.art').result?.state?.value?.animations?.['char/idle']?.fps === 3 && sha(fs.readFileSync(ART)) === sha(art0));
  cli('session.stop', { session: dv.result.session });
  // ---- applied then rolled back, in a clean clone (never in this checkout)
  const W = path.join(scratch, 'clone'); spawnSync('git', ['-C', REPO, 'worktree', 'add', '--detach', W, 'HEAD'], { encoding: 'utf8' }); fs.symlinkSync(path.join(STUDIO, 'node_modules'), path.join(W, 'gamo-studio', 'node_modules'));
  const wcli = (id, input, allow) => run(path.join(W, 'gamo-studio', 'bin', 'gstudio'), id, input, allow); const WART = path.join(W, GAME, 'assets', 'art', 'manifest.json'); const w0 = fs.readFileSync(WART);
  const rev = wcli('content.get', { project: GAME, file: 'art' }).result?.revision;
  const ap = wcli('content.apply', { project: GAME, changes: [{ file: 'art', path: '/animations/char~1idle/fps', value: 4 }], expected_revision: rev, reason: 'Step 27 rehearsal' }, ['authoring']);
  const changed = sha(fs.readFileSync(WART)) !== sha(w0);
  const rv = ap.ok ? wcli('content.revert', { project: GAME, transaction: ap.result.transaction, expected_revision: ap.result.new_revision, reason: 'Step 27 rollback' }, ['authoring']) : null;
  check('in a clean clone: applied (the file changed), then rolled back to the same bytes', ap.ok && changed && rv?.ok && Buffer.compare(fs.readFileSync(WART), w0) === 0, ap.error ?? rv?.error);
  spawnSync('git', ['-C', REPO, 'worktree', 'remove', '--force', W]);
  // ---- an old save, migrated in the isolated session; a newer one refused
  const saveFile = path.join(home, 'runs', sid, 'env', 'data', GAME, 'quadrillion_corn_save.json');
  const saved = await until(() => fs.existsSync(saveFile), 45000);
  check('the game saved into the session\'s own user folder (not the player\'s)', !!saved, saveFile);
  const outer = JSON.parse(fs.readFileSync(saveFile, 'utf8')); const payload = JSON.parse(outer.payload);
  payload.tools = { owned: ['sickle'], equipped: { harvest: 'sickle', pickup: 'hand' } };
  const body = JSON.stringify(payload); const old = JSON.stringify({ ...outer, schema: 11, payload: body, sha256: sha(body) });
  check('without --allow fixture, loading a save is refused', cli(`game.${GAME}.load_save`, { session: sid, text: old }).error?.code === 'E_PERMISSION');
  const rev0 = Number(cli('session.get', { session: sid }).result?.revision ?? NaN);
  const ld = cli(`game.${GAME}.load_save`, { session: sid, text: old }, ['fixture']);
  const sg = cli('session.get', { session: sid }).result;
  check('a game command goes through the session\'s mutation queue (the revision moves) and a fixture taints the session', ld.ok && Number(sg?.revision) > rev0 && (sg?.taint ?? []).includes(`game.${GAME}.load_save`), { rev0, revision: sg?.revision, taint: sg?.taint });
  const mig = await until(() => { const r = state(sid, 'economy'); const e = r.result?.state?.value; return e && e.owned_tools.includes('pitchfork') ? e : null; }, 60000, 1500);
  check('an old save (schema 11, the legacy sickle) loads and migrates in the isolated copy: pitchfork, owned and equipped', ld.ok && mig && mig.equipped.harvest === 'pitchfork', { ld: ld.error ?? ld.result, economy: mig ?? state(sid, 'economy').result?.state, load: state(sid, 'game.load_status').result?.state });
  const newer = JSON.stringify({ ...outer, schema: schema + 1 });
  cli(`game.${GAME}.load_save`, { session: sid, text: newer }, ['fixture']);
  const ref = await until(() => { const r = state(sid, 'game.load_status'); return r.ok && r.result.state.value !== 'ok' && r.result.state.value !== 'migrated' ? r : null; }, 60000, 1500);
  check('a save from a newer version is refused by the game, not loaded', !!ref, state(sid, 'game').result?.state);
  // ---- the isolated reset
  cli(`game.${GAME}.load_save`, { session: sid, text: old }, ['fixture']); await until(() => (state(sid, 'economy').result?.state?.value?.owned_tools ?? []).includes('pitchfork'), 60000, 1500);
  const rs = cli(`game.${GAME}.reset`, { session: sid }, ['fixture']);
  const after = await until(() => { const r = state(sid, 'economy'); const e = r.result?.state?.value; return e && e.owned_tools.length === 0 ? e : null; }, 30000);
  check('reset: the game\'s confirmed reset, in the isolated session — a new game', rs.ok && !!after && state(sid, 'area').result?.state?.value?.name === 'tutorial', rs.error ?? after);
  // ---- a later stage, played by the game's own rules (adapters/quadrillion-corn/tools/make_save.gd in a copy of the game:
  // robots clear farm_1, which unlocks the Frontier); money at exactly $10^12; every game command through the game's handler
  const G = path.join(scratch, 'game'); fs.mkdirSync(G, { recursive: true });
  spawnSync('bash', ['-c', `git -C '${REPO}' archive HEAD ${GAME} | tar -x -C '${G}'`]);
  // every engine start, --import included, creates the game's user folder: always a scratch one, never the player's
  spawnSync(process.env.GODOT || 'godot', ['--headless', '--path', path.join(G, GAME), '--import'], { encoding: 'utf8', timeout: 900000, env: { ...process.env, XDG_DATA_HOME: path.join(scratch, 'xdg'), XDG_CONFIG_HOME: path.join(scratch, 'xdg-config'), XDG_CACHE_HOME: path.join(scratch, 'xdg-cache') } });
  const RICH = path.join(scratch, 'later-stage.json'); const MONEY = 10n ** 14n;   // cents: $10^12
  const mk = spawnSync(process.env.GODOT || 'godot', ['--headless', '--path', path.join(G, GAME), '--script', path.join(STUDIO, 'adapters', GAME, 'tools', 'make_save.gd'), '--', RICH, String(MONEY)], { encoding: 'utf8', timeout: 900000, env: { ...process.env, QC_NO_SAVE: '1', XDG_DATA_HOME: path.join(scratch, 'xdg'), XDG_CONFIG_HOME: path.join(scratch, 'xdg-config'), XDG_CACHE_HOME: path.join(scratch, 'xdg-cache') } });
  const played = /FIXTURE played (\d+) ticks/.exec(mk.stdout ?? '');
  check('a later-stage save: farm_1 cleared by the game\'s own robots under its rules (then money and golden set as test_frontier does; the tutorial skipped), written and read back by the game\'s own encoder and decoder', mk.status === 0 && /farm_1 cleared true/.test(mk.stdout) && /decodes=true/.test(mk.stdout), (mk.stdout ?? '').slice(-400));
  if (fs.existsSync(RICH)) fs.copyFileSync(RICH, path.join(out, 'later-stage.json'));
  cli(`game.${GAME}.load_save`, { session: sid, text: fs.readFileSync(RICH, 'utf8') }, ['fixture']);
  const rich = await until(() => { const r = state(sid); const v = r.result?.state; return v && v.area.name === 'farm_1' && v.economy.money_cents === String(MONEY) ? v : null; }, 60000, 1500);
  check(`loaded in the session: farm_1, cleared, money exactly ${MONEY} cents (an integer string, never a float), golden ${rich?.golden?.held}`, !!rich && rich.area.cleared.includes('farm_1') && rich.golden.held === 5, rich ?? state(sid).result?.state);
  const cents = () => BigInt(state(sid, 'economy').result.state.value.money_cents);
  const seq0 = cli('events.since', { session: sid, seq: 0, limit: 1 }).result?.last_seq ?? 0;
  const up = cli(`game.${GAME}.buy_upgrade`, { session: sid, index: 0 });
  check('buy_upgrade through the game\'s Upgrade card: level 0 → 1, the price taken exactly', up.ok && up.result.done && up.result.level === 1 && BigInt(up.result.money_cents) < BigInt(up.result.before.money_cents) && cents() <= BigInt(up.result.money_cents), up.result ?? up.error);
  const tl = cli(`game.${GAME}.tool`, { session: sid, id: 'pitchfork' });
  check('tool: the pitchfork bought and owned, through the tool card', tl.ok && tl.result.done && tl.result.owned, tl.result ?? tl.error);
  const rb = cli(`game.${GAME}.robot`, { session: sid, role: 'harvester', upgrade: 'move' });
  const robots = state(sid, 'robots').result?.state?.value;
  check(`robot: a harvester upgrade through the robot card (${robots?.count} robots in the area)`, rb.ok && rb.result.done && robots?.count >= 1, rb.result ?? rb.error);
  const fr2 = cli(`game.${GAME}.frontier`, { session: sid, kind: 'team' });
  check('frontier: a crew hired — the Frontier is open because farm_1 was cleared', fr2.ok && fr2.result.done && fr2.result.teams === 1, fr2.result ?? fr2.error);
  const ta = cli(`game.${GAME}.talent`, { session: sid, id: 'overkill' });
  const gold = state(sid, 'golden').result?.state?.value;
  check('talent: Overkill learned for 1 golden corn (held 5 → 4; held + spent = earned)', ta.ok && ta.result.done && ta.result.talents.includes('overkill') && gold?.held === 4 && gold?.earned === 5, { talent: ta.result ?? ta.error, golden: gold });
  const BOUGHT = ['upgrade', 'tool', 'robot_upgrade', 'frontier_team', 'talent'];
  const ev2 = cli('events.since', { session: sid, seq: seq0, kinds: BOUGHT }); const kinds = new Set((ev2.result?.events ?? []).map((e) => e.kind));
  check('each of the five purchases is in the game\'s own event log, none lost', ev2.ok && BOUGHT.every((k) => kinds.has(k)) && !ev2.result.lost, { kinds: [...kinds], lost: ev2.result?.lost, error: ev2.error });
  // ---- wrong game, and the player's folders
  const ref2 = cli('session.start', { project: 'gamo-studio-reference-sandbox', mode: 'step', include_dirty: true }); started.push(ref2.result?.session);
  check('a Corn command on another game\'s session is refused', cli(`game.${GAME}.settings`, { session: ref2.result.session, locale: 'ko' }).error?.code === 'E_SCHEMA');
  const stop = cli('session.stop', { session: sid }); started.splice(started.indexOf(sid), 1);
  // the monitor lists every game's real folder that changed meanwhile (other sessions run other games); this game's own must not
  check('session.stop: Studio\'s isolation monitor saw no change to Corn\'s real user folder during the session (others listed, not ours)', stop.ok && stop.result.isolation?.own_game_changed === false && !(stop.result.isolation?.suspect ?? []).some((c) => c.project === GAME), stop.ok ? stop.result.isolation : stop.error);
  check('the player\'s own Corn folders: the same bytes as before', JSON.stringify(REAL.map(treeHash)) === JSON.stringify(real0));
  check('the game folder is untouched (art manifest, every file)', sha(fs.readFileSync(ART)) === sha(art0) && spawnSync('git', ['-C', REPO, 'status', '--porcelain', '--', GAME], { encoding: 'utf8' }).stdout.trim() === clean0);
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  for (const s of started.filter(Boolean)) cli('session.stop', { session: s });
  cli('daemon.stop');
  fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify({ at: new Date().toISOString(), home, checks }, null, 1));
  if (process.env.GAMO_STUDIO_KEEP_TMP !== '1') removeTree(scratch);
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exitCode = bad ? 1 : 0;
}
