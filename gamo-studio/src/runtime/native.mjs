// A native runtime session (ADR-0003 option B): Godot started from a session copy with the SDK
// runner as its main loop; the runner connects OUT to a per-session loopback port and proves the
// session token. One process group per session (Godot, and xvfb-run + Xvfb when rendered), killed
// as a whole. Requests are answered in order; a request outstanding when the runtime dies fails
// with E_RUNTIME, never hangs.
import net from 'node:net';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { EventEmitter } from 'node:events';
import { gameEnv, killGroup } from '../core/proc.mjs';
import { StudioError } from '../core/errors.mjs';
import { encode, LineDecoder, checkHello, PROTOCOL_VERSION, RUNNER_ERRORS } from '../protocol/wire.mjs';
import { scanLog } from './godot.mjs';

export const RUNNER = fileURLToPath(new URL('../../sdk/godot/studio/runner.gd', import.meta.url));

export class NativeSession extends EventEmitter {
  /**
   * @param {object} o
   * @param {string} o.id session id
   * @param {object} o.run createRun() result (private homes, logs, artifacts)
   * @param {string} o.copyDir session copy (the game's res://)
   * @param {'native-headless'|'native-rendered'} o.runtime
   * @param {string|null} [o.headlessViewport] the window a headless session is given when one is asked for (Step 30: the engine's own is 64x64, so a portrait game was laid out square)
   * @param {object|null} [o.device] core/device.mjs deviceOf(): null for a desktop
   * @param {object} [o.extraEnv] recorded game knobs (fixture knobs only for fixture sessions)
   */
  constructor({ id, run, copyDir, runtime = 'native-headless', extraEnv = {}, viewport = '960x540', headlessViewport = null, helloTimeoutMs = 60000, gameCommit = '', mode = 'realtime', fixedFps = null, adapter = null, device = null }) {
    super();
    Object.assign(this, { id, run, copyDir, runtime, extraEnv, viewport, headlessViewport, helloTimeoutMs, gameCommit, mode, fixedFps, adapter, device });
    this.token = crypto.randomBytes(24).toString('hex');
    this.state = 'new'; this.pending = new Map(); this.nextId = 1; this.events = []; this.rejected = 0; this.malformed = 0; this.hello = null;
  }

  argv() {
    const godot = process.env.GODOT || 'godot';
    // engine-fixed-step and step modes need every engine iteration to be one physics tick (CLOCK_CONTRACT §6)
    const game = ['--path', this.copyDir, ...(this.fixedFps ? ['--fixed-fps', String(this.fixedFps)] : []), '--script', RUNNER];
    if (this.runtime === 'native-headless') return [godot, ['--headless', ...game]];
    const [w, h] = this.viewport.split('x');
    return ['xvfb-run', ['-a', '-s', `-screen 0 ${w}x${h}x24`, godot, '--audio-driver', 'Dummy', '--resolution', this.viewport, ...game]];
  }

  async start() {
    this.state = 'starting';
    this.server = net.createServer({ pauseOnConnect: false }, (sock) => this.#onConnection(sock));
    await new Promise((ok, no) => { this.server.once('error', no); this.server.listen(0, '127.0.0.1', ok); });
    this.port = this.server.address().port;
    const env = gameEnv(this.run, { ...this.extraEnv, GAMO_STUDIO_PORT: String(this.port), GAMO_STUDIO_TOKEN: this.token, GAMO_STUDIO_SESSION: this.id, GAMO_STUDIO_GAME_COMMIT: this.gameCommit,
      GAMO_STUDIO_MODE: this.mode, ...(this.adapter ? { GAMO_STUDIO_ADAPTER: this.adapter } : {}), ...(this.runtime === 'native-headless' && this.headlessViewport ? { GAMO_STUDIO_VIEWPORT: this.headlessViewport } : {}), ...(this.device?.kind === 'touch' ? { GAMO_STUDIO_DEVICE: 'touch' } : {}), ...(this.fixedFps ? { GAMO_STUDIO_FIXED_FPS: String(this.fixedFps) } : {}) });
    const [cmd, args] = this.argv();
    this.launch = { argv: [cmd, ...args], env_keys: Object.keys(env).sort() };
    this.logFile = path.join(this.run.logs, `session-${this.id}.log`);
    const out = fs.openSync(this.logFile, 'a');
    this.child = spawn(cmd, args, { env, stdio: ['ignore', out, out], detached: true, shell: false });
    fs.closeSync(out);
    this.pid = this.child.pid;
    this.child.on('exit', (code, signal) => this.#onExit(code, signal));
    const ready = new Promise((ok, no) => { this.once('ready', ok); this.once('failed', no); });
    const timer = setTimeout(() => this.emit('failed', new StudioError('E_RUNTIME', `no hello from the runner within ${this.helloTimeoutMs} ms`, this.diagnostics())), this.helloTimeoutMs);
    try { await ready; } finally { clearTimeout(timer); }
    return this;
  }

  #onConnection(sock) {
    if (this.sock) { this.rejected++; sock.destroy(); return; }       // one link per session
    const dec = new LineDecoder((m) => this.#onMessage(m, sock), (bad) => { this.malformed++; this.emit('malformed', bad); });
    let authed = false;
    const helloTimer = setTimeout(() => { if (!authed) { this.rejected++; sock.destroy(); } }, 5000);
    sock.on('data', (d) => dec.push(d));
    sock.on('close', () => { clearTimeout(helloTimer); if (this.sock === sock) this.#onLinkLost(); });
    sock.on('error', () => {});
    sock._studioAuth = (ok) => { authed = ok; clearTimeout(helloTimer); };
  }

  #onMessage(m, sock) {
    if (!this.sock || this.sock !== sock) {
      if (m.type !== 'hello') { this.rejected++; sock.destroy(); return; }
      const c = checkHello(m, { token: this.token });
      if (!c.ok) { this.rejected++; sock._studioAuth(false); sock.write(encode({ type: 'bye', code: c.code, reason: c.reason })); sock.destroy(); this.emit('rejected', c); return; }
      sock._studioAuth(true); this.sock = sock; this.hello = m;
      sock.write(encode({ type: 'welcome', protocol: PROTOCOL_VERSION, session: this.id, gateway: 'gamo-studio' }));
      return;
    }
    if (m.type === 'evt') {
      this.events.push(m); if (this.events.length > 1000) this.events.shift();
      if (m.event === 'ready' && this.state === 'starting') { this.state = 'ready'; this.emit('ready'); }
      this.emit('event', m); return;
    }
    if (m.type === 'res') {
      if (m.id === null || m.id === undefined) { this.malformed++; this.emit('malformed', { reason: 'runner reported a malformed message', error: m.error }); return; }
      const p = this.pending.get(m.id); if (!p) return;
      this.pending.delete(m.id); clearTimeout(p.timer);
      if (m.ok) p.ok(m.result); else p.no(new StudioError(RUNNER_ERRORS.has(m.error?.code) ? m.error.code : 'E_RUNTIME', `runner: ${m.error?.message}`, { runner_error: m.error }));
    }
  }

  /** Send one request; resolves with the runner's result. */
  request(cmd, args = {}, { timeoutMs = 10000 } = {}) {
    if (this.state !== 'ready') return Promise.reject(new StudioError('E_SESSION', `session ${this.id} is ${this.state}`, { state: this.state }));
    const id = String(this.nextId++);
    return new Promise((ok, no) => {
      const timer = setTimeout(() => { this.pending.delete(id); no(new StudioError('E_TIMEOUT', `runner did not answer ${cmd} within ${timeoutMs} ms`, { cmd, timeout_ms: timeoutMs })); }, timeoutMs);
      this.pending.set(id, { ok, no, timer, cmd });
      this.sock.write(encode({ type: 'req', id, cmd, args }));
    });
  }

  /** Raw line to the runner (tests: malformed input must not break the link). */
  sendRaw(text) { this.sock?.write(text); }

  #failPending(reason) {
    for (const [id, p] of this.pending) { clearTimeout(p.timer); p.no(new StudioError('E_RUNTIME', `${reason} while ${p.cmd} was outstanding`, this.diagnostics())); }
    this.pending.clear();
  }
  #onLinkLost() { this.sock = null; if (this.state === 'ready') { this.state = 'link-lost'; this.#failPending('the runner link closed'); this.emit('link-lost'); } }
  #onExit(code, signal) {
    killGroup(this.pid);                                   // xvfb-run's Xvfb and anything else in the group
    this.exit = { code, signal };
    const expected = this.state === 'stopping';
    this.state = expected ? 'stopped' : 'crashed';
    this.#failPending('the runtime exited');
    this.server?.close();
    if (!expected) this.emit('failed', new StudioError('E_RUNTIME', `runtime exited (code ${code}, signal ${signal}) in state starting`, this.diagnostics()));
    else if (this.wasStarting) this.emit('failed', new StudioError('E_CANCELLED', 'the session was stopped before its runner said hello'));   // unblocks start() at once (Step 05 review L-05-6)
    this.emit('exit', this.exit);
  }

  diagnostics() {
    let tail = ''; try { tail = fs.readFileSync(this.logFile, 'utf8').split('\n').slice(-15).join('\n'); } catch {}
    // the log is named within its run, not by an absolute path (answers never carry the machine's home folder; Step 11 review M-4)
    const scan = this.logFile ? scanLog(this.logFile) : null;
    return { session: this.id, state: this.state, pid: this.pid, exit: this.exit ?? null, log: this.logFile ? `logs/${path.basename(this.logFile)}` : null, log_tail: tail, scan: scan ? { ...scan, log: undefined } : null };
  }

  /** Ask the runner to quit, then kill the process group if it has not exited within graceMs. */
  async stop({ graceMs = 3000 } = {}) {
    if (this.state === 'stopped' || this.state === 'crashed') { this.server?.close(); return this.exit; }
    const exited = new Promise((ok) => (this.exit ? ok() : this.once('exit', ok)));
    const wasReady = this.state === 'ready';
    this.wasStarting = this.state === 'starting' || this.state === 'new';
    this.state = 'stopping';
    if (wasReady && this.sock) this.sock.write(encode({ type: 'req', id: 'quit', cmd: 'quit', args: {} }));
    const t = setTimeout(() => killGroup(this.pid, 'SIGKILL'), wasReady ? graceMs : 0);
    await exited; clearTimeout(t); this.server?.close();
    return this.exit;
  }
}
