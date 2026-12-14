// A Web runtime session (ADR-0003 option D, Step 07b): the QA build served on loopback, opened in
// Studio's pinned Chromium; messages travel through page.evaluate (in) and an exposed binding (out).
// The JavaScript side only enqueues: requests execute in the runner's callbacks, as natively.
// Off-machine requests are blocked; the pack actually loaded is hashed (QA contexts, re-review N-9).
import { EventEmitter } from 'node:events';
import crypto from 'node:crypto';
import { chromium } from 'playwright';
import { StudioError } from '../core/errors.mjs';
import { checkHello, PROTOCOL_VERSION } from '../protocol/wire.mjs';
import { serveDir } from './web.mjs';

const ERRS = new Set(['E_SCHEMA', 'E_UNKNOWN_COMMAND', 'E_UNSUPPORTED', 'E_SESSION', 'E_RUNTIME', 'E_PATH', 'E_TIMEOUT', 'E_TICK_PAST']);

export class WebSession extends EventEmitter {
  constructor({ id, build, mode = 'realtime', fixedFps = null, viewport = '640x360', testHooks = false, gameCommit = '', helloTimeoutMs = 90000 }) {
    super();
    Object.assign(this, { id, build, mode, fixedFps, viewport, testHooks, gameCommit, helloTimeoutMs });
    this.token = crypto.randomBytes(24).toString('hex');
    this.state = 'new'; this.pending = new Map(); this.nextId = 1; this.events = []; this.record = { console_errors: [], page_errors: [], external: [], pck_sha256: null };
  }

  async start() {
    this.state = 'starting';
    this.server = await serveDir(this.build.dir);
    this.browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
    this.pid = null;                     // a launched browser exits when its Playwright pipe closes (a killed gateway takes it down)
    this.browserVersion = this.browser.version();
    const [w, h] = this.viewport.split('x').map(Number);
    this.context = await this.browser.newContext({ viewport: { width: w, height: h } });
    const cfg = { token: this.token, session: this.id, mode: this.mode, adapter: this.build.adapter, fixed_fps: !!this.fixedFps, test_hooks: this.testHooks, game_commit: this.gameCommit };
    await this.context.exposeBinding('__gamoStudioEmitNode', (_src, line) => this.#onLine(line));
    await this.context.addInitScript(({ cfg, args }) => {
      window.__gamoStudio = cfg; window.__gamoStudioArgs = args;
      window.__gamoStudioBridge = { emit: (line) => window.__gamoStudioEmitNode(line) };
    }, { cfg, args: this.fixedFps ? ['--fixed-fps', String(this.fixedFps)] : [] });
    this.page = await this.context.newPage();
    this.page.on('console', (m) => { if (m.type() === 'error') this.record.console_errors.push(m.text().slice(0, 300)); });
    this.page.on('pageerror', (e) => this.record.page_errors.push(String(e.message).slice(0, 300)));
    await this.page.route('**/*', async (r) => {
      const url = new URL(r.request().url());
      if (url.hostname !== '127.0.0.1') { this.record.external.push(r.request().url()); return r.abort(); }
      if (url.pathname.endsWith('.pck')) { const resp = await r.fetch(); this.record.pck_sha256 = crypto.createHash('sha256').update(await resp.body()).digest('hex'); return r.fulfill({ response: resp }); }
      return r.continue();
    });
    const ready = new Promise((ok, no) => { this.once('ready', ok); this.once('failed', no); });
    const t = setTimeout(() => this.emit('failed', new StudioError('E_RUNTIME', `no hello from the Web runner within ${this.helloTimeoutMs} ms`, this.diagnostics())), this.helloTimeoutMs);
    this.launch = { argv: ['chromium', `${this.browserVersion}`, 'index.html', ...(this.fixedFps ? ['--fixed-fps', String(this.fixedFps)] : [])], env_keys: [] };
    await this.page.goto(this.server.url + 'index.html');
    try { await ready; } finally { clearTimeout(t); }
    return this;
  }

  #onLine(line) {
    let m; try { m = JSON.parse(line); } catch { return; }
    if (m.type === 'hello') {
      const c = checkHello(m, { token: this.token });
      if (!c.ok) { this.emit('failed', new StudioError(c.code, `Web runner hello refused: ${c.reason}`)); return; }
      this.hello = m; this.#post({ type: 'welcome', protocol: PROTOCOL_VERSION, session: this.id, gateway: 'gamo-studio' }); return;
    }
    if (m.type === 'evt') { this.events.push(m); if (this.events.length > 1000) this.events.shift(); if (m.event === 'ready' && this.state === 'starting') { this.state = 'ready'; this.emit('ready'); } this.emit('event', m); return; }
    if (m.type === 'res') {
      const p = this.pending.get(m.id); if (!p) return;
      this.pending.delete(m.id); clearTimeout(p.timer);
      if (m.ok) p.ok(m.result); else p.no(new StudioError(ERRS.has(m.error?.code) ? m.error.code : 'E_RUNTIME', `runner: ${m.error?.message}`, { runner_error: m.error }));
    }
  }

  #post(msg) { return this.page.evaluate((l) => window.__gamoStudioRunner.post(l), JSON.stringify(msg)).catch(() => {}); }

  request(cmd, args = {}, { timeoutMs = 10000 } = {}) {
    if (this.state !== 'ready') return Promise.reject(new StudioError('E_SESSION', `session ${this.id} is ${this.state}`, { state: this.state }));
    const id = String(this.nextId++);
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
    for (const [, p] of this.pending) { clearTimeout(p.timer); p.no(new StudioError('E_SESSION', 'the session stopped')); }
    this.pending.clear();
    try { await this.browser?.close(); } catch {}
    await this.server?.close().catch(() => {});
    this.state = 'stopped'; this.exit = { code: 0, signal: null, was };
    this.emit('exit', this.exit);
    return this.exit;
  }
}
