// A Web runtime session (ADR-0003 option D, Step 07b): the QA build served on loopback, opened in
// Studio's pinned Chromium; messages travel through page.evaluate (in) and an exposed binding (out).
// The JavaScript side only enqueues: requests execute in the runner's callbacks, as natively.
// Off-machine requests are blocked; the pack actually loaded is hashed (QA contexts, re-review N-9).
//
// Stop during start (Step 07 review H-4): every await in start() is followed by a check of the stop
// flag; stop() rejects the start with E_CANCELLED, closes whatever exists (a browser that appears
// after the stop is closed when its launch returns), and the hello timer is cleared on every path.
// Request ids are random (a page script cannot guess one); the page hands the token over once and
// the runner freezes its holder (review M-4). Game code itself is unsandboxed (THREAT_MODEL T-02).
import { EventEmitter } from 'node:events';
import crypto from 'node:crypto';
import { StudioError } from '../core/errors.mjs';
import { checkHello, PROTOCOL_VERSION, RUNNER_ERRORS } from '../protocol/wire.mjs';
import { serveDir } from './web.mjs';

export class WebSession extends EventEmitter {
  constructor({ id, build, mode = 'realtime', fixedFps = null, viewport = '640x360', testHooks = false, attachFrame = null, gameCommit = '', device = null, helloTimeoutMs = 90000 }) {
    super();
    Object.assign(this, { id, build, mode, fixedFps, viewport, testHooks, attachFrame, gameCommit, device, helloTimeoutMs });
    this.token = crypto.randomBytes(24).toString('hex');
    this.state = 'new'; this.pending = new Map(); this.events = []; this.record = { console_errors: [], page_errors: [], external: [], pck_sha256: null };
    this.pid = null;   // a launched browser exits when its Playwright pipe closes (a killed gateway takes it down)
  }

  #stopped() { return this.state === 'stopping' || this.state === 'stopped'; }
  #check() { if (this.#stopped()) throw new StudioError('E_CANCELLED', `Web session ${this.id} was stopped while starting`); }

  async start() {
    this.state = 'starting';
    let timer = null;
    const ready = new Promise((ok, no) => { this.once('ready', ok); this.once('failed', no); });
    ready.catch(() => {});                       // a late `failed` never becomes an unhandled rejection
    try {
      this.server = await serveDir(this.build.dir);
      if (this.#stopped()) { await this.server.close().catch(() => {}); this.#check(); }
      const { chromium, devices } = await import('playwright'); const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
      this.browser = browser;
      if (this.#stopped()) { await browser.close().catch(() => {}); this.#check(); }   // launched after a stop: close it now
      this.browserVersion = browser.version();
      const [w, h] = this.viewport.split('x').map(Number);
      this.context = await browser.newContext({ viewport: { width: w, height: h }, ...(this.device?.kind === 'touch' ? { hasTouch: true, isMobile: true, deviceScaleFactor: this.device.scale, userAgent: devices['Pixel 7'].userAgent } : {}) }); this.#check();
      // fixed_fps is the rate itself (Step 28 part 2): the runner sets the physics rate from it before any game code runs, as it
      // does natively from GAMO_STUDIO_FIXED_FPS — the engine's own --fixed-fps option is not among the arguments a script can read
      const cfg = { session: this.id, mode: this.mode, adapter: this.build.adapter, fixed_fps: this.fixedFps ? Number(this.fixedFps) : false, test_hooks: this.testHooks, game_commit: this.gameCommit, ...(this.attachFrame !== null ? { attach_frame: String(this.attachFrame) } : {}) };
      await this.context.exposeBinding('__gamoStudioEmitNode', (_src, line) => this.#onLine(line)); this.#check();
      await this.context.addInitScript(({ cfg, token, args }) => {
        window.__gamoStudio = cfg; window.__gamoStudioArgs = args;
        let t = token;                                       // handed over once, then gone (review M-4)
        Object.defineProperty(window, '__gamoStudioTakeToken', { value: () => { const x = t; t = null; return x; }, writable: false, configurable: false });
        const emitNode = window.__gamoStudioEmitNode;
        try { delete window.__gamoStudioEmitNode; } catch {}   // only the frozen bridge keeps a reference
        Object.defineProperty(window, '__gamoStudioBridge', { value: Object.freeze({ emit: (line) => emitNode(line) }), writable: false, configurable: false });
      }, { cfg, token: this.token, args: this.fixedFps ? ['--fixed-fps', String(this.fixedFps)] : [] });
      this.page = await this.context.newPage(); this.#check();
      this.page.on('console', (m) => { if (m.type() === 'error') this.record.console_errors.push(m.text().slice(0, 300)); });
      this.page.on('pageerror', (e) => this.record.page_errors.push(String(e.message).slice(0, 300)));
      await this.page.route('**/*', async (r) => {
        // a stop can dispose the request context mid-request: the handler never throws (it would surface
        // as an unhandled error after the session ended; found by the H-4 test stopping during the load)
        try {
          const url = new URL(r.request().url());
          if (url.hostname !== '127.0.0.1') { this.record.external.push(r.request().url()); return await r.abort(); }
          if (url.pathname.endsWith('.pck')) { const resp = await r.fetch(); this.record.pck_sha256 = crypto.createHash('sha256').update(await resp.body()).digest('hex'); return await r.fulfill({ response: resp }); }
          return await r.continue();
        } catch (e) { if (!this.#stopped()) this.record.page_errors.push(`route: ${String(e.message).slice(0, 200)}`); await r.abort().catch(() => {}); }
      });
      this.#check();
      timer = setTimeout(() => this.emit('failed', new StudioError('E_RUNTIME', `no hello from the Web runner within ${this.helloTimeoutMs} ms`, this.diagnostics())), this.helloTimeoutMs);
      this.launch = { argv: ['chromium', `${this.browserVersion}`, 'index.html', ...(this.fixedFps ? ['--fixed-fps', String(this.fixedFps)] : [])], env_keys: [] };
      this.phase = 'loading';
      await this.page.goto(this.server.url + 'index.html'); this.#check();
      this.phase = 'hello';                      // the page loaded; waiting for the runner's hello
      await ready; this.#check();
      return this;
    } catch (e) {
      if (this.#stopped() && !(e instanceof StudioError && e.code === 'E_CANCELLED')) throw new StudioError('E_CANCELLED', `Web session ${this.id} was stopped while starting`);
      throw e;
    } finally { if (timer) clearTimeout(timer); }
  }

  #onLine(line) {
    let m; try { m = JSON.parse(line); } catch { return; }
    if (m.type === 'hello') {
      if (this.hello) return;                                // one hello per session
      const c = checkHello(m, { token: this.token });
      if (!c.ok) { this.emit('failed', new StudioError(c.code, `Web runner hello refused: ${c.reason}`)); return; }
      this.hello = m; this.#post({ type: 'welcome', protocol: PROTOCOL_VERSION, session: this.id, gateway: 'gamo-studio' }); return;
    }
    if (m.type === 'evt') { this.events.push(m); if (this.events.length > 1000) this.events.shift(); if (m.event === 'ready' && this.state === 'starting') { this.state = 'ready'; this.emit('ready'); } this.emit('event', m); return; }
    if (m.type === 'res') {
      const p = this.pending.get(m.id); if (!p) return;      // an unknown id (a guess, a late answer) is ignored
      this.pending.delete(m.id); clearTimeout(p.timer);
      if (m.ok) p.ok(m.result); else p.no(new StudioError(RUNNER_ERRORS.has(m.error?.code) ? m.error.code : 'E_RUNTIME', `runner: ${m.error?.message}`, { runner_error: m.error }));
    }
  }

  #post(msg) { return this.page?.evaluate((l) => window.__gamoStudioRunner.post(l), JSON.stringify(msg)).catch(() => {}); }

  request(cmd, args = {}, { timeoutMs = 10000 } = {}) {
    if (this.state !== 'ready') return Promise.reject(new StudioError('E_SESSION', `session ${this.id} is ${this.state}`, { state: this.state }));
    const id = crypto.randomBytes(12).toString('hex');      // unguessable (review M-4)
    return new Promise((ok, no) => {
      const timer = setTimeout(() => { this.pending.delete(id); no(new StudioError('E_TIMEOUT', `Web runner did not answer ${cmd} within ${timeoutMs} ms`)); }, timeoutMs);
      this.pending.set(id, { ok, no, timer, cmd });
      this.#post({ type: 'req', id, cmd, args });
    });
  }

  diagnostics() { return { session: this.id, state: this.state, browser: this.browserVersion, record: this.record }; }

  async stop() {
    if (this.state === 'stopped') return this.exit;
    const was = this.state; this.state = 'stopping';
    this.emit('failed', new StudioError('E_CANCELLED', `Web session ${this.id} was stopped`));   // a start waiting for the hello ends now
    for (const [, p] of this.pending) { clearTimeout(p.timer); p.no(new StudioError('E_SESSION', 'the session stopped')); }
    this.pending.clear();
    try { await this.page?.unrouteAll({ behavior: 'ignoreErrors' }); } catch {}
    try { await this.browser?.close(); } catch {}
    await this.server?.close().catch(() => {});
    this.state = 'stopped'; this.exit = { code: 0, signal: null, was };
    this.emit('exit', this.exit);
    return this.exit;
  }
}
