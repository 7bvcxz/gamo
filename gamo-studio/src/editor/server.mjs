// The Web Editor's server (Step 23, architecture/EDITOR.md; ADR-0011): a local HTTP transport over the same gateway the
// CLI uses. It serves the static editor app and forwards every action to the gateway daemon as a registry command — the
// editor has no gameplay, no rendering and no command of its own; each button is a command id with a copyable CLI
// invocation. Trust: it listens on 127.0.0.1 only; every request must name this server's Host (no DNS rebinding); every
// API call carries the session token printed at start (no other page or origin can drive it); writes need the server
// to be started in write mode, and a write to a game session needs that session to be this editor's (started here) or
// attached here on purpose — a session the CLI or another editor owns is read-only to it. Every call is appended to the
// Studio home's command log beside the CLI's, marked `via: editor`.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { callDaemon, daemonInfo } from '../gateway/daemon.mjs';
import { buildRegistry, studioHome } from '../gateway/compose.mjs';

const APP = path.join(path.dirname(fileURLToPath(import.meta.url)), 'app');
const STATIC = { '/': ['index.html', 'text/html; charset=utf-8'], '/index.html': ['index.html', 'text/html; charset=utf-8'], '/app.js': ['app.js', 'text/javascript; charset=utf-8'], '/app.css': ['app.css', 'text/css; charset=utf-8'] };
const OBSERVE = new Set(['read', 'capture']);
const WRITE = new Set(['input', 'control']);
const SECURITY = { 'Content-Security-Policy': "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob: data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'", 'X-Frame-Options': 'DENY', 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer', 'Cache-Control': 'no-store' };
const shq = (s) => `'${String(s).replace(/'/g, "'\\''")}'`;
/** The CLI invocation that does exactly what an editor action did. */
export const cliFor = (id, input) => `gstudio ${id} --json ${shq(JSON.stringify(input ?? {}))}`;

/**
 * Start the editor server. `mode` 'read' (default: observe only) or 'write' (input and control too); `allow` adds other
 * side-effect classes (authoring, fixture…) exactly as the CLI's --allow does. Returns the URL with its token.
 */
export async function startEditor({ home = studioHome(), port = 0, mode = 'read', allow = [], token = crypto.randomBytes(24).toString('hex'), daemon = { call: callDaemon, info: daemonInfo } } = {}) {
  const reg = buildRegistry(); const owned = new Set(); const attached = new Set();
  const classes = new Set([...OBSERVE, ...(mode === 'write' ? WRITE : []), ...allow]);
  const log = (line) => { try { fs.mkdirSync(path.join(home, 'logs'), { recursive: true, mode: 0o700 }); fs.appendFileSync(path.join(home, 'logs', 'commands.ndjson'), `${JSON.stringify(line)}\n`, { mode: 0o600 }); } catch {} };
  const send = (res, code, body, type = 'application/json; charset=utf-8') => { res.writeHead(code, { 'Content-Type': type, ...SECURITY }); res.end(type.startsWith('application/json') ? JSON.stringify(body) : body); };
  const refuse = (res, code, ecode, message, details) => send(res, code, { ok: false, error: { code: ecode, message, ...(details ? { details } : {}) } });
  let server; let actualPort;
  const hostsOk = () => new Set([`127.0.0.1:${actualPort}`, `localhost:${actualPort}`]);
  const tokenOk = (got) => typeof got === 'string' && got.length === token.length && crypto.timingSafeEqual(Buffer.from(got), Buffer.from(token));
  const body = (req) => new Promise((ok, no) => { let n = 0; const chunks = []; req.on('data', (d) => { n += d.length; if (n > 1 << 20) { no(new Error('request too large')); req.destroy(); } else chunks.push(d); }); req.on('end', () => ok(Buffer.concat(chunks).toString('utf8'))); req.on('error', no); });

  async function invoke(id, input) {
    let def; try { def = reg.describe(id); } catch { return { status: 404, env: { ok: false, command: id, error: { code: 'E_UNKNOWN_COMMAND', message: `no command ${id}` } } }; }
    if (!classes.has(def.side_effect)) return { status: 403, env: { ok: false, command: id, error: { code: 'E_PERMISSION', message: `${id} is a ${def.side_effect} command and this editor was started ${mode === 'read' ? 'read-only' : `without --allow ${def.side_effect}`}`, details: { side_effect: def.side_effect, allowed: [...classes] } } } };
    // a write to a game session needs the session to be this editor's (started or attached here)
    const sid = input?.session;
    if (sid && !OBSERVE.has(def.side_effect) && !owned.has(sid) && !attached.has(sid)) return { status: 403, env: { ok: false, command: id, error: { code: 'E_PERMISSION', message: `session ${sid} was not started or attached by this editor: it is read-only here (attach it first, on purpose)`, details: { session: sid } } } };
    if (!daemon.info(home)) return { status: 503, env: { ok: false, command: id, error: { code: 'E_SESSION', message: 'the gateway daemon is not running: start it with `gstudio daemon.start` (the editor and the CLI share its sessions)' } } };
    let env;
    try { env = await daemon.call(id, { input: input ?? {}, allow: [...classes].filter((c) => !OBSERVE.has(c) && !WRITE.has(c)) }, { home, timeoutMs: (def.timeout_ms ?? 600000) + 60000 }); }
    catch (e) { env = { ok: false, command: id, error: { code: 'E_SESSION', message: `the gateway daemon did not answer: ${e.message}` } }; }
    if (env.ok && id === 'session.start' && env.result?.session) owned.add(env.result.session);
    if (id === 'session.stop' && sid) { owned.delete(sid); attached.delete(sid); }
    return { status: 200, env };
  }

  server = http.createServer(async (req, res) => {
    try {
      if (!hostsOk().has(req.headers.host ?? '')) return refuse(res, 421, 'E_PERMISSION', 'this editor answers only to its own host (127.0.0.1 or localhost and its port)');
      const url = new URL(req.url, `http://${req.headers.host}`);
      if (req.method === 'GET' && STATIC[url.pathname]) { const [f, type] = STATIC[url.pathname]; return send(res, 200, fs.readFileSync(path.join(APP, f)), type); }
      if (!url.pathname.startsWith('/api/')) return refuse(res, 404, 'E_PATH', 'not found');
      const origin = req.headers.origin; if (origin && !hostsOk().has(origin.replace(/^http:\/\//, ''))) return refuse(res, 403, 'E_PERMISSION', `requests from ${origin} are refused`);
      if (!tokenOk(req.headers['x-studio-token'])) return refuse(res, 401, 'E_PERMISSION', 'this editor needs its session token (the URL printed when it started)');
      if (url.pathname === '/api/health' && req.method === 'GET') return send(res, 200, { ok: true, mode, classes: [...classes], daemon: daemon.info(home) ? { running: true } : { running: false, hint: 'gstudio daemon.start' }, owned: [...owned], attached: [...attached] });
      if (url.pathname === '/api/commands' && req.method === 'GET') return send(res, 200, { ok: true, commands: reg.list().map((d) => ({ id: d.id, summary: d.summary, side_effect: d.side_effect, stateful: !!d.stateful, input: d.input, example: d.examples?.[0]?.input ?? {}, allowed: classes.has(d.side_effect) })) });
      if (url.pathname === '/api/log' && req.method === 'GET') {
        const f = path.join(home, 'logs', 'commands.ndjson'); const n = Math.min(500, Math.max(1, Number(url.searchParams.get('n') ?? 50)));
        const lines = fs.existsSync(f) ? fs.readFileSync(f, 'utf8').trim().split('\n').filter(Boolean).slice(-n).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean) : [];
        return send(res, 200, { ok: true, lines });
      }
      if (url.pathname === '/api/attach' && req.method === 'POST') {
        if (mode !== 'write') return refuse(res, 403, 'E_PERMISSION', 'attaching a session is a write: start the editor with --write');
        const { session } = JSON.parse(await body(req) || '{}'); if (!/^session-[A-Za-z0-9-]{1,80}$/.test(String(session ?? ''))) return refuse(res, 400, 'E_SCHEMA', 'attach names a session id');
        attached.add(session); log({ at: new Date().toISOString(), command: 'editor.attach', input: { session }, via: 'editor', ok: true });
        return send(res, 200, { ok: true, attached: [...attached] });
      }
      if (url.pathname === '/api/invoke' && req.method === 'POST') {
        let msg; try { msg = JSON.parse(await body(req) || '{}'); } catch { return refuse(res, 400, 'E_SCHEMA', 'the body is JSON: {"id": "<command>", "input": {…}}'); }
        if (typeof msg.id !== 'string' || !/^[a-z][a-z0-9_.]*$/.test(msg.id)) return refuse(res, 400, 'E_SCHEMA', 'id names a registry command');
        const t0 = Date.now(); const { status, env } = await invoke(msg.id, msg.input ?? {});
        log({ at: new Date().toISOString(), command: msg.id, input: msg.input ?? {}, via: 'editor', ok: !!env.ok, ...(env.ok ? {} : { code: env.error?.code }), wall_ms: Date.now() - t0 });
        return send(res, status, { ...env, cli: cliFor(msg.id, msg.input) });
      }
      if (url.pathname === '/api/frame' && req.method === 'GET') {
        const session = url.searchParams.get('session') ?? ''; const { env } = await invoke('capture.frame', { session });
        if (!env.ok) return send(res, 409, env);
        const rel = env.result.path; const file = path.isAbsolute(rel) ? rel : path.join(home, 'runs', session, rel);
        if (!path.resolve(file).startsWith(path.resolve(home) + path.sep) || !fs.existsSync(file)) return refuse(res, 404, 'E_PATH', 'the frame file is not in this Studio home');
        res.writeHead(200, { 'Content-Type': 'image/png', 'X-Studio-Tick': String(env.result.tick ?? ''), ...SECURITY }); return res.end(fs.readFileSync(file));
      }
      return refuse(res, 404, 'E_PATH', 'not found');
    } catch (e) { return refuse(res, 500, 'E_INTERNAL', String(e.message ?? e)); }
  });
  await new Promise((ok) => server.listen(port, '127.0.0.1', ok));
  actualPort = server.address().port;
  return { url: `http://127.0.0.1:${actualPort}/#token=${token}`, port: actualPort, token, mode, classes: [...classes], close: () => new Promise((ok) => server.close(ok)), owned, attached };
}
