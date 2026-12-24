// The gateway (ADR-0003, #201): one dispatcher for every front end. It owns sessions (runtime
// processes started from session copies), jobs (commands running in the background, with progress
// events, wait and cancel), the host-wide lease, and the SessionPort that features use. It never
// runs a shell; every child gets an allowlisted environment with private homes.
import fs from 'node:fs';
import { deviceOf, PHONE_VIEWPORT } from '../core/device.mjs';
import path from 'node:path';
import crypto from 'node:crypto';
import { studioHome, createRun, finishRun, realUserDirs, watchRealDirs, watchChanges, attributeChanges } from '../workspace/home.mjs';
import { discover } from '../workspace/discover.mjs';
import { makeSessionCopy, buildIdentity, normaliseLaunch } from '../workspace/sessioncopy.mjs';
import { efsLint, knobsOf } from '../workspace/gdscan.mjs';
import { efsOptions, quantumRate, adapterPaths, sdkFingerprint, drift, manifestFingerprint } from '../workspace/conformance.mjs';
import { engineIdentity } from '../workspace/engine.mjs';
import { Lease, processStart, withHeavySlot, HeavyBusy, reapHostLease, hostLeaseDir } from '../workspace/lease.mjs';
import { inRange } from '../protocol/wire.mjs';
import { newRunId } from '../core/ids.mjs';
import { StudioError } from '../core/errors.mjs';
import { killGroup, reservedKnob, TEST_KNOBS } from '../core/proc.mjs';
import { REPO_ROOT, STUDIO_ROOT, homeRelative } from '../core/paths.mjs';
import { staleWarning } from '../core/sessionargs.mjs';
import { NativeSession, RUNNER } from '../runtime/native.mjs';
import { WebSession } from '../runtime/websession.mjs';
import { qaBuild } from '../runtime/webqa.mjs';
import { importProject, runHeadless, exportWeb } from '../runtime/godot.mjs';
import { readPck } from '../runtime/pck.mjs';
import { DEFAULT_CEILING } from '../registry/registry.mjs';

const SDK_DIR = path.dirname(RUNNER);
/** The SDK version the runner file declares (the one source of truth: runner.gd SDK_VERSION). */
export const SDK_VERSION = /const SDK_VERSION := "([0-9.]+)"/.exec(fs.readFileSync(RUNNER, 'utf8'))[1];
const MAX_QUEUE = 32;
const MAX_SESSIONS = 4;
export const MAX_RESULT_BYTES = 1 << 20;     // bounded output: bigger results belong in artifacts
const TOOLCHAIN = JSON.parse(fs.readFileSync(new URL('../../toolchain.json', import.meta.url), 'utf8'));
function memAvailableMb() { try { return Math.round(Number(/MemAvailable:\s+(\d+)/.exec(fs.readFileSync('/proc/meminfo', 'utf8'))[1]) / 1024); } catch { return null; } }

/** The adapter of a project, if any: a Studio project's sibling adapter/ folder, or gamo-studio/adapters/<id>/ for a game. */
export function adapterFor(project, repo = REPO_ROOT) {
  const { script, manifest } = adapterPaths(project, repo);   // one rule for where an adapter lives (conformance.mjs)
  if (!fs.existsSync(script)) return null;
  let m = null; try { m = JSON.parse(fs.readFileSync(manifest, 'utf8')); } catch {}
  return { script, script_sha256: crypto.createHash('sha256').update(fs.readFileSync(script)).digest('hex'), manifest_path: manifest, manifest: m, manifest_sha256: fs.existsSync(manifest) ? manifestFingerprint(m) : null };   // what the adapter says; what conform writes into it is no other build (recheck N4)
}

function sdkIdentity() {
  const { sha256, files } = sdkFingerprint(SDK_DIR);
  return { version: SDK_VERSION, sha256, files };
}

/** Mutations that can end a game's hold: they may go ahead of an advance that waits for the end of one. */
const ENDS_A_HOLD = new Set(['env.send', 'input.send', 'input.batch', 'input.gesture', 'game.command']);

export class Gateway {
  constructor({ registry, home = studioHome(), repo = REPO_ROOT, heavyWaitMs = 120000, minMemMb = null, webHelloTimeoutMs = null } = {}) {
    Object.assign(this, { registry, home, repo, heavyWaitMs, minMemMb, webHelloTimeoutMs });
    this.sessions = new Map(); this.jobs = new Map(); this.lease = new Lease(home);
    this.reaped = this.reapOrphans();
  }

  /** Kill the processes of sessions (and heavy jobs) whose gateway died; identity = pid AND start time AND command line (ADR-0003 C-13). */
  reapOrphans() {
    const dead = [...this.lease.reap(), ...reapHostLease()]; const killed = [];
    for (const h of dead) {
      const c = h.child; if (!c) continue;
      let cmd = ''; try { cmd = fs.readFileSync(`/proc/${c.pid}/cmdline`, 'utf8').replace(/\0/g, ' '); } catch {}
      if (processStart(c.pid) === c.start && (!c.marker || cmd.includes(c.marker))) { killGroup(c.pid); killed.push({ holder: h.id, pid: c.pid }); }
    }
    return killed;
  }

  // ---------------------------------------------------------------- invoke and jobs
  async invoke(id, input, ctx = {}) {
    // the word "stale" is said here, once, for every command: of the session it names, and of those it starts on the way (a replay, a restore, a
    // play run, a capture answered without it: the final audit's recheck, N2)
    const notes = new Set(); const env = await this.registry.invoke(id, input, { ...ctx, notes, sessions: this.port(), jobs: this.jobPort(), home: this.home, repo: this.repo });   // nested calls use the registry's bounded dispatcher
    const named = typeof input?.session === 'string' ? this.sessions.get(input.session)?.drift : null; if (named?.length) notes.add(staleWarning(named));
    if (notes.size && !(env.warnings ?? []).some((w) => /^conformance: stale/.test(w))) env.warnings = [...(env.warnings ?? []), ...notes];
    if (env.ok) {
      const bytes = Buffer.byteLength(JSON.stringify(env.result));
      if (bytes > MAX_RESULT_BYTES) return { ...env, ok: false, result: undefined, artifacts: env.artifacts, error: { code: 'E_INTERNAL', message: `${id} returned ${bytes} bytes; results are bounded to ${MAX_RESULT_BYTES} bytes — large data belongs in artifacts`, details: { bytes, limit: MAX_RESULT_BYTES } } };
    }
    return env;
  }

  submit(id, input, ctx = {}) {
    const jobId = newRunId('job'); const ac = new AbortController();
    const job = { id: jobId, command: id, state: 'running', created: new Date().toISOString(), events: [], envelope: null, ac, waiters: [] };
    const progress = (message, data = {}) => { job.events.push({ seq: String(job.events.length + 1), at: new Date().toISOString(), message, data }); for (const w of job.listeners ?? []) w(job.events.at(-1)); };
    this.jobs.set(jobId, job);
    job.promise = this.invoke(id, input, { ...ctx, signal: ac.signal, progress }).then((env) => {
      job.envelope = env; job.state = env.ok ? 'done' : (env.error.code === 'E_CANCELLED' ? 'cancelled' : 'failed');
      job.finished = new Date().toISOString(); return env;
    });
    if (this.jobs.size > 200) for (const [k, j] of this.jobs) { if (j.state !== 'running') { this.jobs.delete(k); break; } }
    return job;
  }

  jobPort() {
    const view = (j) => ({ job: j.id, command: j.command, state: j.state, created: j.created, ...(j.finished ? { finished: j.finished } : {}), events: j.events.length });
    const get = (id) => { const j = this.jobs.get(id); if (!j) throw new StudioError('E_SESSION', `no job ${id}`, { job: id }); return j; };
    return {
      list: () => [...this.jobs.values()].map(view),
      get: (id) => view(get(id)),
      events: (id, since = 0) => get(id).events.filter((e) => Number(e.seq) > since),
      wait: async (id, timeoutMs) => { const j = get(id); const t = new Promise((ok) => setTimeout(ok, timeoutMs, null)); const env = await Promise.race([j.promise, t]); return { ...view(j), envelope: env ?? null }; },
      cancel: (id) => { const j = get(id); if (j.state === 'running') j.ac.abort(); return view(j); },
      submit: (cmd, input, ctx) => view(this.submit(cmd, input, ctx)),
    };
  }

  // ---------------------------------------------------------------- sessions
  port() {
    return {
      start: (input, ctx) => this.startSession(input, ctx),
      stop: (id) => this.stopSession(id),
      restart: (id, ctx) => this.restartSession(id, ctx),
      list: () => [...this.sessions.values()].map((s) => this.view(s)),
      get: (id) => this.view(this.#session(id)),
      request: (id, cmd, args, opts) => this.request(id, cmd, args, opts),
      exclusive: (id, fn, opts) => this.exclusive(id, fn, opts),
      taint: (id) => [...this.#session(id).taint].sort(),
      // a restore that failed and could not be undone: what the session holds from then on is no run's (Step 30 review C1: its verdict went on saying PASS)
      breakSession: (id, why) => { const s = this.#session(id); s.broken ??= String(why).slice(0, 400); return s.broken; }, brokenBy: (id) => this.#session(id).broken ?? null,
      addTaint: (id, items) => { const s = this.#session(id); for (const x of items ?? []) s.taint.add(String(x)); return [...s.taint].sort(); },
      isFixture: (id) => !!this.#session(id).fixture,
      checkMode: (id, mode) => this.checkMode(this.#session(id), mode),
      speeds: (id) => this.#session(id).adapter?.manifest?.speeds ?? null,
      // the speeds verified on this session's runtime (part-2 review P5): manifest speeds_by_runtime[runtime], else speeds
      verifiedSpeeds: (id) => { const s = this.#session(id); const m = s.adapter?.manifest; if (!m) return null; return m.speeds_by_runtime ? (m.speeds_by_runtime[s.runtime] ?? []).map(String) : (m.speeds ?? null); },
      capabilities: (id) => this.#session(id).adapter?.manifest?.capabilities ?? null,
      projection: (id) => this.#session(id).adapter?.manifest?.projection ?? null,
      identity: (id) => this.#session(id).identity ?? null,
      manifest: (id) => this.#session(id).adapter?.manifest ?? null,
      // Godot's importer on a scratch project of Studio's (asset.export's proof, Step 15); features do not import the runtime layer
      importScratch: (run, dir, opts = {}) => importProject(run, dir, { signal: opts.signal ?? null }),
      // a game's own test script and its Web export in an isolated copy, and the files of a pack (qa.run, Step 21)
      runScript: (run, dir, opts) => runHeadless(run, dir, opts),   // opts.signal stops it at the check's timeout
      exportWeb: (run, dir, out, opts) => exportWeb(run, dir, out, opts),
      packFiles: (file) => readPck(file).entries.map((e) => e.path),
      adapterHashes: (id) => { const a = this.#session(id).adapter; return a ? { manifest_sha256: a.manifest_sha256 ?? null, script_sha256: a.script_sha256 ?? null } : null; },
      // what a checkpoint records about the build and what a restore checks against (Step 12)
      build: (id) => { const s = this.#session(id); return { project: s.project.id, rate: s.rate ?? null, runtime: s.runtime, device: s.device ?? null, identity_sha256: s.identity?.identity_sha256 ?? null,
        build: { source_tree_sha256: s.copy?.source_tree_sha256 ?? null, adapter_manifest_sha256: s.adapter?.manifest_sha256 ?? null, sdk_version: s.identity?.sdk?.version ?? null, adapter_script_sha256: s.adapter?.script_sha256 ?? null, sdk_sha256: s.identity?.sdk?.sha256 ?? null,
          adapter_version: s.adapter?.manifest?.adapter_version ?? null, engine_version: s.identity?.engine?.version ?? null } }; },
      setMode: (id, mode) => { this.#session(id).mode = mode; },
      runDir: (id) => this.#session(id).run.dir,
    };
  }

  #session(id) { const s = this.sessions.get(id); if (!s) throw new StudioError('E_SESSION', `no session ${id}`, { session: id, known: [...this.sessions.keys()] }); return s; }

  view(s) {
    return { session: s.id, project: s.project.id, runtime: s.runtime, mode: s.mode ?? 'realtime', conformance: s.conformance ?? 'none', ...(s.drift?.length ? { drift: s.drift } : {}), renderer: s.renderer ?? 'none', state: s.native?.state ?? s.state, run: s.run.id, revision: String(s.revision),
      pid: s.native?.pid ?? null, started: s.started, identity_sha256: s.identity?.identity_sha256 ?? null, queue: s.queueLength, exit: s.native?.exit ?? null,
      // a data change made since this session's copy was built, if any (content.apply marks it: Step 17 review M-1)
      content_stale: this.lease.list().find((h) => h.id === s.id)?.content_stale ?? null,
      fixture: !!s.fixture, taint: [...(s.taint ?? [])].sort(), ...(s.device ? { device: s.device } : {}) };
  }

  async #heavy(name, fn, signal) {
    try { return await withHeavySlot(name, fn, { waitMs: this.heavyWaitMs, signal, minMemMb: this.minMemMb ?? TOOLCHAIN.memory.min_available_mb_for_heavy_job, marker: this.home }); }
    catch (e) { if (e instanceof HeavyBusy) throw new StudioError('E_SESSION', e.message, e.details); throw e; }
  }

  async startSession(input, ctx = {}) {
    const { project: pid, runtime = 'native-headless', commit = 'HEAD', include_dirty = false, fixture_env = {}, mode = 'realtime', fixed_fps = false } = input;
    const device = deviceOf(input, runtime); const viewport = input.viewport ?? (device ? PHONE_VIEWPORT : '960x540');
    const ceiling = ctx.ceiling ?? DEFAULT_CEILING;
    if (Object.keys(fixture_env).length && !ceiling.includes('fixture')) throw new StudioError('E_PERMISSION', 'fixture environment knobs make this a fixture session; request it explicitly (--allow fixture)', { fixture_env: Object.keys(fixture_env) });
    // a knob is the game's own: never a home, a path, a library or a display (AUDIT H1: XDG_DATA_HOME led a session to the player's saves, PATH to another program)
    const reserved = Object.keys(fixture_env).filter(reservedKnob);
    if (reserved.length) throw new StudioError('E_PERMISSION', `${reserved.join(', ')}: the system's, the engine's or Studio's own; a fixture session sets only what the game itself reads`, { fixture_env: reserved });
    // sessions still starting count too, so concurrent starts cannot pass the cap (Step 05 review)
    if ([...this.sessions.values()].filter((x) => ['starting', 'ready'].includes(x.state) && !['stopped', 'crashed'].includes(x.native?.state)).length >= MAX_SESSIONS) throw new StudioError('E_SESSION', `at most ${MAX_SESSIONS} live sessions per gateway`);
    // resource limit (review F-L8): this host has lost its network to memory exhaustion before
    const mem = memAvailableMb(); const need = this.minMemMb ?? TOOLCHAIN.memory.min_available_mb_for_heavy_job;
    if (mem !== null && mem < need) throw new StudioError('E_SESSION', `only ${mem} MB of memory available; a session needs ${need} MB (toolchain.json)`, { available_mb: mem, required_mb: need });
    const project = discover(this.repo).projects.find((p) => p.id === pid);
    if (!project) throw new StudioError('E_UNSUPPORTED', `no project ${pid} in this checkout`, { project: pid });
    if (project.kind === 'unexpected') throw new StudioError('E_UNSUPPORTED', `${pid} is at an unexpected depth; not started`);
    const progress = ctx.progress ?? (() => {});
    const id = newRunId('session');
    const run = createRun({ home: this.home, kind: 'session', repo: this.repo, id, meta: { session: id, project: pid, runtime } });   // the session id IS its run id
    // the cap holds for every gateway on this Studio home, not only this one (Step 07 re-check of H-05-2):
    // a session slot in the home's lease, taken before any work and released on every exit path
    // the project and whether the copy carries uncommitted files: what content.* reads to name the sessions a data change
    // leaves stale, from the CLI as from the daemon (Step 17 review M-1)
    const slot = this.lease.acquire('session', id, { run: id, project: pid, include_dirty: !!input.include_dirty }, { limit: MAX_SESSIONS });
    if (!slot.ok) { finishRun(run.dir); throw new StudioError('E_SESSION', `at most ${MAX_SESSIONS} live sessions per Studio home (${slot.busy.length} held: ${slot.busy.map((h) => h.id).join(', ')})`, { held: slot.busy.map((h) => h.id) }); }
    const s = { id, project, runtime, run, input: { ...input }, revision: 0n, queueLength: 0, chain: Promise.resolve(), state: 'starting', started: new Date().toISOString(), watch: watchRealDirs(realUserDirs(discover(this.repo).projects)),
      // a fixture session (any fixture environment knob) and the session's fixture taint: every test control it ever took,
      // on or off, and the taint of what was restored or played into it. Sticky: what this session makes is never earned
      // gameplay once anything here is set (Step 18 review F1: a control turned off before a save laundered its help)
      fixture: Object.keys(fixture_env).length > 0, taint: new Set(Object.keys(fixture_env).length ? ['fixture-session'] : []) };
    this.sessions.set(id, s);
    // session.stop during the start stops it (Step 05 review): every phase boundary checks this signal
    const stopper = new AbortController(); s.stopStart = () => stopper.abort(new StudioError('E_CANCELLED', `session ${id} was stopped while starting`));
    const signal = ctx.signal ? AbortSignal.any([ctx.signal, stopper.signal]) : stopper.signal;
    let done; s.startDone = new Promise((ok) => { done = ok; });
    try {
      progress('copy', { commit, include_dirty });
      const copyDir = path.join(run.dir, 'copy');
      // a variant reaches here resolved by session.start to the game's declared data files (repo_file); it is applied
      // only to those, inside the game's own folder (Step 22 review F4)
      let variant = null;
      if (input.content_variant?.length) {
        variant = input.content_variant.map((c) => {
          const rel = typeof c.repo_file === 'string' ? path.relative(project.path, c.repo_file) : null;
          if (!rel || rel.startsWith('..') || path.isAbsolute(rel)) throw new StudioError('E_SCHEMA', `a variant change must name a data file the game declares (got ${c.file ?? c.repo_file ?? 'none'})`);
          return { file: rel, path: c.path, value: c.value };
        });
      }
      try { s.copy = makeSessionCopy({ repo: this.repo, gamePath: project.path, commit, dest: copyDir, includeDirty: include_dirty, variant }); }
      catch (e) { throw new StudioError('E_RUNTIME', `session copy of ${project.path} at ${commit} failed: ${String(e.message).split('\n')[0]}`, { commit, include_dirty }); }
      signal.throwIfAborted();
      const strangers = Object.keys(fixture_env).filter((k) => !TEST_KNOBS.includes(k));
      if (strangers.length) { const known = knobsOf(copyDir, [adapterPaths(project, this.repo).script].filter((f) => fs.existsSync(f))); const no = strangers.filter((k) => !known.has(k)); if (no.length) throw new StudioError('E_UNSUPPORTED', `${pid} reads no ${no.join(', ')} from the environment`, { fixture_env: no, known: [...known].sort().slice(0, 40) }); }
      if (runtime !== 'web') {
        progress('import', {});
        const imp = await this.#heavy(`import-${id}`, (track) => importProject(run, copyDir, { heavy: false, signal, onSpawn: track }), signal);
        signal.throwIfAborted();
        if (!imp.ok) throw new StudioError('E_RUNTIME', `import of the session copy failed: ${imp.first_error ?? 'exit ' + imp.exit_code}`, imp);
      }
      progress('launch', { runtime });
      const adapter = adapterFor(project, this.repo);
      // the SDK pin (sdk/README.md): an adapter declares the SDK versions it was written for (review M-6)
      if (adapter?.manifest?.sdk_range && !inRange(SDK_VERSION, adapter.manifest.sdk_range)) throw new StudioError('E_VERSION', `the ${pid} adapter declares sdk_range ${adapter.manifest.sdk_range}; this Studio's SDK is ${SDK_VERSION}`, { sdk: SDK_VERSION, sdk_range: adapter.manifest.sdk_range });
      // eligibility is decided once per session, whatever mode it starts in, and every later mode change is checked
      // against it (time.set used to bypass the lint; review H-1). A declared wall-guard site is not a game rule.
      s.efs = adapter ? efsLint(copyDir, efsOptions(adapter.manifest, project, this.repo)) : null;
      this.checkMode(s, mode, adapter);
      s.mode = mode; s.adapter = adapter;
      // drift (ADAPTER_CONTRACT §6): one game, one adapter and one SDK were seen live together; another of any of them makes every result "stale"
      s.drift = adapter ? drift(adapter.manifest, { tree: s.copy.source_tree_sha256, script: adapter.script }) : [];
      s.conformance = !adapter ? 'none' : s.drift.length ? 'stale' : 'verified'; if (s.drift.length) ctx.notes?.add(staleWarning(s.drift));
      const fixedFps = mode === 'realtime' && !fixed_fps ? null : quantumRate(adapter?.manifest, project);   // the adapter's quantum (CLOCK §6)
      s.rate = quantumRate(adapter?.manifest, project);
      if (runtime === 'web') {
        // the Web QA build: the session copy + res://studio/ + main_loop_type; cached by identity (T-WEB-CACHE)
        progress('qa-build', {});
        try { s.build = await qaBuild({ home: this.home, run, copyDir, sourceTreeSha256: s.copy.source_tree_sha256, runnerFile: RUNNER, adapterFile: adapter?.script ?? null, engine: engineIdentity(), signal, progress }); }
        catch (e) { throw new StudioError('E_RUNTIME', `Web QA build failed: ${e.message}`, e.details); }
        signal.throwIfAborted();
        const extra = Object.keys(fixture_env);
        if (extra.some((k) => k !== 'GAMO_STUDIO_TEST_HOOKS' && k !== 'GAMO_STUDIO_TEST_ATTACH_FRAME')) throw new StudioError('E_UNSUPPORTED', 'Web sessions take no game environment knobs (a page has no environment)', { fixture_env: extra });
        // one live Web browser on this host at a time, for the session's whole life (review M-9: this host has
        // lost its network to memory exhaustion before); its launch also takes the heavy slot, like a rendered
        // launch. A separate 'browser' kind, so a live Web session does not block imports of other sessions.
        const hostLease = new Lease(hostLeaseDir());
        const br = hostLease.acquire('browser', `web-${id}`, { what: 'web session browser', home: this.home }, { limit: 1 });
        if (!br.ok) throw new StudioError('E_SESSION', `a Web session is already running on this host (${br.busy.map((h) => h.id).join(', ')}); one browser at a time`, { busy: br.busy.map((h) => h.id) });
        s.heavyRelease = () => { try { hostLease.release(`web-${id}`); } catch {} };
        s.native = new WebSession({ id, build: s.build, mode, fixedFps, viewport, testHooks: fixture_env.GAMO_STUDIO_TEST_HOOKS === '1', attachFrame: fixture_env.GAMO_STUDIO_TEST_ATTACH_FRAME ?? null, gameCommit: s.copy.source.commit, device, ...(this.webHelloTimeoutMs ? { helloTimeoutMs: this.webHelloTimeoutMs } : {}) });
      } else {
        s.native = new NativeSession({ id, run, copyDir, runtime, viewport, headlessViewport: input.viewport ?? (device ? viewport : null), device, extraEnv: fixture_env, gameCommit: s.copy.source.commit, mode, fixedFps, adapter: adapter?.script ?? null });
      }
      const abort = () => s.native.stop({ graceMs: 0 });
      signal.addEventListener('abort', abort, { once: true });
      // a rendered launch (Xvfb + renderer start-up) is a heavy job until the runner is ready (Step 05 review)
      try { if (runtime !== 'native-headless') await this.#heavy(`launch-${id}`, () => s.native.start(), signal); else await s.native.start(); }
      finally { signal.removeEventListener('abort', abort); }
      signal.throwIfAborted();
      if (s.native.pid) this.lease.update(id, { child: { pid: s.native.pid, start: processStart(s.native.pid), marker: run.dir } });
      const probe = await s.native.request('probe');
      s.renderer = `${probe.display_server}/${probe.rendering_driver}`; s.device = device;
      if (device && probe.touchscreen !== true) throw new StudioError('E_RUNTIME', 'a touch device was asked for, and the game would be told that it has no touchscreen', { runtime });
      s.identity = buildIdentity({ copy: s.copy, engine: engineIdentity(), sdk: sdkIdentity(), adapterManifestSha256: s.adapter?.manifest_sha256 ?? null,
        launch: normaliseLaunch(s.native.launch.argv, fixture_env, { '<run>': run.dir, '<sdk>': SDK_DIR }),
        display: { viewport: runtime === 'native-rendered' || device ? viewport : runtime === 'native-headless' ? input.viewport ?? null : null, runtime, ...(device ? { device } : {}) },
        runtime: { display_server: probe.display_server, rendering_driver: probe.rendering_driver, browser: runtime === 'web' ? { name: 'chromium', version: s.native.browserVersion } : null },
        pack: runtime === 'web' ? { sha256: s.build.pck_sha256, loaded_sha256: s.native.record.pck_sha256, shell: 'default (args from the page)' } : null });
      if (runtime === 'web' && s.native.record.pck_sha256 !== s.build.pck_sha256) throw new StudioError('E_RUNTIME', 'the page loaded a pack that is not the QA build', { built: s.build.pck_sha256, loaded: s.native.record.pck_sha256 });
      // privileged grants are recorded with the session (review L9): the caller's ceiling and the fixture knobs
      fs.writeFileSync(path.join(run.dir, 'session.json'), JSON.stringify({ session: id, project: pid, identity: s.identity, launch: s.native.launch, hello: { ...s.native.hello, token: '<redacted>' }, probe,
        grants: { ceiling: ctx.ceiling ?? DEFAULT_CEILING, fixture_env: Object.keys(fixture_env) } }, null, 1));
      s.state = 'ready'; s.native.on('exit', () => { s.state = s.native.state; this.lease.release(id); s.heavyRelease?.(); });
      progress('ready', { pid: s.native.pid }); done();
      return { ...this.view(s), ...(s.build ? { qa_build: { key: s.build.key, cache: s.build.cache, pck_sha256: s.build.pck_sha256 } } : {}), user_data_dir: homeRelative(probe.user_data_dir, this.home), display_server: probe.display_server, source: s.copy.source.commit, source_tree_sha256: s.copy.source_tree_sha256 };
    } catch (e) {
      await s.native?.stop({ graceMs: 0 }).catch(() => {});
      this.lease.release(id); s.heavyRelease?.(); s.state = stopper.signal.aborted ? 'stopped' : 'failed'; finishRun(run.dir); done();
      if (e?.name === 'AbortError' || signal.aborted) throw new StudioError('E_CANCELLED', `session.start ${stopper.signal.aborted ? 'stopped' : 'cancelled'} during ${s.native ? 'launch' : 'preparation'}; nothing left running`, { session: id, run: run.id });
      throw e;
    }
  }

  async stopSession(id) {
    const s = this.#session(id);
    if (s.state === 'starting') { s.stopStart(); await s.startDone; }   // a start in progress is stopped, then reported
    const exit = s.native ? await s.native.stop() : null;
    this.lease.release(id); s.heavyRelease?.();
    // isolation check (ADAPTER_CONTRACT §7): every game's real user dirs, changes since the session started
    const projects = discover(this.repo).projects;
    const changed = attributeChanges(watchChanges(s.watch), projects);
    const own = changed.filter((c) => c.project === s.project.id);
    s.state = 'stopped'; finishRun(s.run.dir);
    const res = { ...this.view(s), exit, isolation: { suspect: changed, own_game_changed: own.length > 0 } };
    // the session's own game wrote to its REAL user folder: the session is stopped, and the stop fails (Step 05 review)
    if (own.length) throw new StudioError('E_CHECK_FAILED', `isolation broken: ${s.project.id} changed its real user folder during the session (${own.map((c) => c.path).join(', ')})`, res);
    return res;
  }

  async restartSession(id, ctx) {
    // an isolation breach found by the stop fails the restart (with the stop's report) instead of being dropped (review M-10)
    const s = this.#session(id); await this.stopSession(id);
    return this.startSession(s.input, ctx);           // the same project, runtime, viewport, commit, mode and fixture knobs (Step 05 review)
  }

  /** May this session run in `mode`? The adapter, its manifest modes and the engine-fixed-step eligibility decide (review H-1). */
  checkMode(s, mode, adapter = s.adapter) {
    if (mode === 'realtime') return;
    const pid = s.project.id;
    if (!adapter) throw new StudioError('E_UNSUPPORTED', `${pid} has no adapter, so only realtime sessions are possible (adoption: Steps 27–30)`, { project: pid, mode });
    if (adapter.manifest && !(adapter.manifest.modes ?? []).includes(mode)) throw new StudioError('E_UNSUPPORTED', `the ${pid} adapter does not offer ${mode} (manifest modes: ${(adapter.manifest.modes ?? []).join(', ')})`, { mode });
    if (s.efs?.length) throw new StudioError('E_UNSUPPORTED', `${pid} is not eligible for ${mode} (CLOCK_CONTRACT §6): ${s.efs.map((f) => `${f.rule} at ${f.where}`).join('; ')}`, { findings: s.efs });
  }

  /** One request to the runner. Mutations are serialized per session through a bounded queue and bump the revision. */
  request(id, cmd, args = {}, { mutation = false, control = false, expectedRevision, timeoutMs = 10000 } = {}) {
    const s = this.#session(id);
    if (!s.native || s.native.state !== 'ready') return Promise.reject(new StudioError('E_SESSION', `session ${id} is ${s.native?.state ?? s.state}`, this.view(s)));
    if (!mutation) return s.native.request(cmd, args, { timeoutMs });
    // clock controls (pause, resume, speed) act at the next tick boundary even while an advance runs: they
    // do not wait behind it in the mutation queue (Step 09 review M-1); they still count as a revision
    // while a checkpoint load holds the session, a clock control would act inside its transaction (Step 12 delta NEW-5)
    if (control && s.exclusive) return Promise.reject(new StudioError('E_SESSION', `session ${id} is applying a checkpoint; send ${cmd} after it answers`, { exclusive: s.exclusive }));
    if (control && expectedRevision === undefined) return s.native.request(cmd, args, { timeoutMs }).then((r) => { s.revision += 1n; return { result: r, revision: String(s.revision) }; });
    if (s.queueLength >= MAX_QUEUE) return Promise.reject(new StudioError('E_SESSION', `session ${id} has ${MAX_QUEUE} mutations queued; try again later`, { queue: s.queueLength }));
    s.queueLength++; const me = { cmd }; const line = (s.line ??= []); line.push(me);
    const run = async () => {
      try {
        if (expectedRevision !== undefined && String(s.revision) !== String(expectedRevision)) throw new StudioError('E_REVISION', `session ${id} is at revision ${s.revision}, not ${expectedRevision}`, { revision: String(s.revision), expected: String(expectedRevision) });
        const r = await s.native.request(cmd, args, { timeoutMs });
        s.revision += 1n; return { result: r, revision: String(s.revision) };
      } finally { s.queueLength--; line.splice(line.indexOf(me), 1); }
    };
    // What is sent while the game holds can be what ends the hold: a focus given back, a tap on the pause card, a game's own command. Behind an advance that waits
    // for exactly that it would wait for ever (Step 30's re-check: the step had not answered after 100 s). It keeps its place in the queue, and goes ahead of
    // advances once the runner says that the game is held; of nothing else (a checkpoint's load, an input sent before it), and never while ticks run.
    let begun = null; const once = () => (begun ??= run()); const waits = s.queueLength > 1 && ENDS_A_HOLD.has(cmd);
    const p = s.chain.then(once, once); s.chain = p.catch(() => {}); if (!waits) return p;
    const ahead = async () => {
      for (let ms = 60; !begun; ms = Math.min(ms * 1.5, 500)) {
        await new Promise((r) => setTimeout(r, ms)); if (begun || line.slice(0, line.indexOf(me)).some((e) => e.cmd !== 'clock.advance')) continue;
        const st = await s.native.request('clock.state', {}, { timeoutMs: 5000 }).catch(() => null); if (!st && s.native?.state !== 'ready') return p;   // no answer (a scene changes): asked again
        if (!begun && st?.held?.reasons?.some((r) => r !== 'environment')) return once();   // the frames of an env.send end by themselves, and nothing sent ends them
      }
      return p;
    };
    return Promise.race([p, ahead()]);
  }

  /**
   * Run `fn(direct)` holding the session's mutation queue (Step 12 review M-4): no other mutation of the
   * session runs until it returns. `direct(cmd, args, opts)` talks to the runner without queueing (a
   * mutation still bumps the revision). Clock controls (pause, resume, speed) are refused while it runs.
   * `critical` (the registry's ctx.critical): once `fn` starts, the command is past its commit point. Its timeout
   * then waits for `fn` and reports what really happened, instead of answering E_TIMEOUT over a transaction that
   * goes on to apply (Step 12 delta-3 NEW-10: a load released at 59.97 s answered E_TIMEOUT and was applied).
   */
  exclusive(id, fn, { signal, critical } = {}) {
    // fail closed: a command's transaction without its commit point would bring NEW-10 back silently
    if (signal && typeof critical !== 'function') return Promise.reject(new StudioError('E_INTERNAL', 'a session transaction under a command\'s signal must pass the command\'s ctx.critical (its commit point)'));
    const s = this.#session(id);
    if (s.queueLength >= MAX_QUEUE) return Promise.reject(new StudioError('E_SESSION', `session ${id} has ${MAX_QUEUE} mutations queued; try again later`, { queue: s.queueLength }));
    s.queueLength++; const me = { cmd: 'exclusive' }; const line = (s.line ??= []); line.push(me); const left = () => { s.queueLength--; line.splice(line.indexOf(me), 1); };
    const direct = (cmd, args = {}, { mutation = false, timeoutMs = 10000 } = {}) => {
      if (!s.native || s.native.state !== 'ready') return Promise.reject(new StudioError('E_SESSION', `session ${id} is ${s.native?.state ?? s.state}`, this.view(s)));
      return s.native.request(cmd, args, { timeoutMs }).then((r) => { if (mutation) s.revision += 1n; return r; });
    };
    // a command that ended while it waited in the queue (its timeout, a cancel) never starts its transaction: a load
    // answered E_TIMEOUT is never applied later (Step 12 delta-2 NEW-10)
    const run = async () => {
      if (signal?.aborted) { left(); throw new StudioError(signal.reason?.code === 'E_CANCELLED' ? 'E_CANCELLED' : 'E_TIMEOUT', `the command ended while it waited for session ${id} (an advance or another mutation ran first): nothing was applied`, { session: id, applied: false }); }
      // checked and entered in the same synchronous step: no timer can fire in between
      const leave = typeof critical === 'function' ? critical(`session ${id}: a checkpoint transaction`) : null;
      s.exclusive = 'checkpoint'; try { return await fn(direct); } finally { s.exclusive = null; left(); leave?.(); }
    };
    const p = s.chain.then(run, run); s.chain = p.catch(() => {}); return p;
  }

  async close() {
    for (const s of this.sessions.values()) if (s.native && !['stopped', 'crashed'].includes(s.native.state)) await this.stopSession(s.id).catch(() => {});
  }
}

