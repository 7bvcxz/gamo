// The Web Editor's server (Step 23, architecture/EDITOR.md; ADR-0011): a local HTTP transport over the same gateway the
// CLI uses. It serves the static editor app and forwards every action to the gateway daemon as a registry command — the
// editor has no gameplay, no rendering and no command of its own; each action is a command id with a copyable CLI
// invocation. Trust: it listens on 127.0.0.1 only; every request must name this server's Host (no DNS rebinding); every
// API call carries the token printed at start (no other page or origin can drive it); what a call may touch is decided
// by policy.mjs (read-only observes; a write editor writes only the sessions, runs and jobs it started or attached).
// Every call that reaches the gateway is appended to the Studio home's command log in the CLI's own line shape (so the
// log replays as a batch), marked `via: editor`; privileged grants go to the grant log as the CLI's do; the editor's own
// events (refusals, attaches, start) go to logs/editor.ndjson, which no replay reads.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { callDaemon, daemonInfo } from '../gateway/daemon.mjs';
import { buildRegistry, studioHome } from '../gateway/compose.mjs';
import { DEFAULT_CEILING, REGISTRY_VERSION, ID_RE } from '../registry/registry.mjs';
import { openConfined } from '../core/confined.mjs';
import { insideRepository } from '../core/paths.mjs';
import { jsonDeeperThan, MAX_JSON_DEPTH } from '../core/wirejson.mjs';
import { loggedInput } from '../core/cmdlog.mjs';
import { checkCall, recordResult, privilegedFor, mayOffer, SESSION_ID } from './policy.mjs';

const APP = path.join(path.dirname(fileURLToPath(import.meta.url)), 'app');
const STATIC = { '/': ['index.html', 'text/html; charset=utf-8'], '/index.html': ['index.html', 'text/html; charset=utf-8'], '/app.js': ['app.js', 'text/javascript; charset=utf-8'], '/timeline.js': ['timeline.js', 'text/javascript; charset=utf-8'], '/app.css': ['app.css', 'text/css; charset=utf-8'], '/modules.js': ['modules.js', 'text/javascript; charset=utf-8'] };
const SECURITY = { 'Content-Security-Policy': "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob: data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'", 'X-Frame-Options': 'DENY', 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer', 'Cache-Control': 'no-store' };
const MAX_BODY = 1 << 20;
const shq = (s) => `'${String(s).replace(/'/g, "'\\''")}'`;
/** The CLI invocation that does exactly what an editor action did, with the --allow it needs (the CLI refuses it without). */
export const cliFor = (id, input, allow = []) => `gstudio ${id} --json ${shq(JSON.stringify(input ?? {}))}${allow.length ? ` --allow ${allow.join(',')}` : ''}`;
// the CLI's two log files, appended exactly as the CLI appends them (src/cli/io.mjs; a front end may not import another)
function appendOwnerOnly(home, name, line) {
  if (insideRepository(home)) throw new Error('the Studio home is inside the repository: its logs are not written there (GAMO_STUDIO_HOME)');
  const dir = path.join(home, 'logs'); fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  fs.appendFileSync(path.join(dir, name), JSON.stringify(line) + '\n', { mode: 0o600 });
}
const appendCommandLog = (home, line) => { try { appendOwnerOnly(home, 'commands.ndjson', line); } catch { /* a convenience, as in the CLI */ } };
const appendGrantLog = (home, line) => appendOwnerOnly(home, 'grants.ndjson', line);
const resultIds = (env) => { const r = env?.ok && env.result && typeof env.result === 'object' ? env.result : {}; const ids = {}; for (const k of ['session', 'run', 'job', 'id']) if (typeof r[k] === 'string') ids[k] = r[k]; return ids; };

/**
 * Start the editor server. `mode` 'read' (default: read and observe) or 'write'; `allow` adds side-effect classes
 * (authoring, fixture…) exactly as the CLI's --allow does. Returns the URL with its token.
 */
export async function startEditor({ home = studioHome(), port = 0, mode = 'read', allow = [], token = crypto.randomBytes(24).toString('hex'), daemon = { call: callDaemon, info: daemonInfo } } = {}) {
  const reg = buildRegistry();
  const who = { mode, attach: true, classes: new Set(['read', ...(mode === 'write' ? DEFAULT_CEILING : []), ...allow]), owned: new Set(), attached: new Set(), jobs: new Set(), jobCommands: new Map(), playRuns: new Set(), runs: new Set(), records: new Set() };
  const editorLog = (line) => { try { appendOwnerOnly(home, 'editor.ndjson', { at: new Date().toISOString(), pid: process.pid, ...line }); } catch {} };
  // the input whole when the call ran; its size and digest when it was refused before running or is too large (R-5)
  const commandLog = (id, input, env, extra = {}) => appendCommandLog(home, { at: new Date().toISOString(), command: id, ...loggedInput(input, env), allow: privilegedFor(reg, id, input, allow), registry_version: REGISTRY_VERSION,
    ok: !!env.ok, code: env.ok ? null : env.error?.code ?? null, request_id: env.request_id ?? null, result_ids: resultIds(env), via: 'editor', ...extra });
  const send = (res, code, body, type = 'application/json; charset=utf-8', extra = {}) => { res.writeHead(code, { 'Content-Type': type, ...SECURITY, ...extra }); res.end(type.startsWith('application/json') ? JSON.stringify(body) : body); };
  const refuse = (res, code, ecode, message, details) => send(res, code, { ok: false, error: { code: ecode, message, ...(details ? { details } : {}) } });
  let actualPort;
  const hostsOk = () => new Set([`127.0.0.1:${actualPort}`, `localhost:${actualPort}`]);
  const tokenOk = (got) => { if (typeof got !== 'string') return false; const a = Buffer.from(got); const b = Buffer.from(token); return a.length === b.length && crypto.timingSafeEqual(a, b); };
  class TooLarge extends Error {}
  const body = (req) => new Promise((ok, no) => { let n = 0; const chunks = []; req.on('data', (d) => { n += d.length; if (n > MAX_BODY) { no(new TooLarge()); req.pause(); } else chunks.push(d); }); req.on('end', () => ok(Buffer.concat(chunks).toString('utf8'))); req.on('error', no); });
  const json = async (req) => { const t = await body(req); try { return t ? JSON.parse(t) : {}; } catch { return undefined; } };

  /** One call: the policy, the grant record, the gateway, the command log. Returns {status, env, cli}. */
  async function invoke(id, input) {
    // a frame of a session this editor does not own is an observer's: never the owner's evidence of its tick (Step 23
    // re-review N4). The call says so, and so does the CLI line shown for it.
    if (id === 'capture.frame' && typeof input?.session === 'string' && !who.owned.has(input.session) && !who.attached.has(input.session)) input = { ...input, observer: true };
    const priv = privilegedFor(reg, id, input, allow); const cli = cliFor(id, input, priv);
    const no = checkCall(reg, id, input, who);
    if (no) { editorLog({ event: 'refused', command: id, ...loggedInput(input, { ok: false, error: no }), code: no.code, message: no.message }); return { status: no.code === 'E_UNKNOWN_COMMAND' ? 404 : 403, env: { ok: false, command: id, error: no }, cli }; }
    if (!daemon.info(home)) return { status: 503, env: { ok: false, command: id, error: { code: 'E_SESSION', message: 'the gateway daemon is not running: start it with `gstudio daemon.start` (the editor and the CLI share its sessions)' } }, cli };
    // every privileged grant is recorded before it is used, as the CLI does; no record, no call
    if (priv.length) { try { appendGrantLog(home, { at: new Date().toISOString(), command: id, allow: priv, via: 'editor', pid: process.pid }); } catch (e) { return { status: 500, env: { ok: false, command: id, error: { code: 'E_PATH', message: `privileged grants must be recorded and the grant log cannot be written: ${e.code ?? e.message}` } }, cli }; } }
    let env; const def = reg.describe(id);
    try { env = await daemon.call(id, { input: input ?? {}, allow: priv, via: 'editor' }, { home, timeoutMs: (def.timeout_ms ?? 600000) + 60000 }); }
    catch (e) { env = { ok: false, command: id, error: e.studioCode ? { code: e.studioCode, message: e.message } : { code: 'E_SESSION', message: `the gateway daemon did not answer: ${e.message}` } }; }
    recordResult(id, input, env, who);
    // the log replays as a batch: a batch is logged as its steps (a batch cannot run a batch), each with the ids it made
    if (id === 'batch.run') {
      const steps = env.result?.steps ?? env.error?.details?.steps;
      // each step as the batch ran it: with the ids its earlier steps made, not the ids the request named (Step 23
      // re-review N3: a replay of the request's ids would write sessions the batch never touched)
      // the map as it stood when each step ran: built from the steps before it (Step 23 re-review P4)
      const idMap = {};
      const remap = (v) => (typeof v === 'string' ? (Object.hasOwn(idMap, v) ? idMap[v] : v) : Array.isArray(v) ? v.map(remap) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, remap(x)])) : v);
      if (Array.isArray(steps)) {
        for (const s of [...steps].sort((a, b) => a.index - b.index)) {
          if (s.status !== 'skipped') commandLog(s.command, remap(input.steps?.[s.index]?.input ?? {}), s.envelope ?? { ok: s.status === 'passed', error: { code: s.code ?? null }, request_id: s.request_id ?? null }, { in_batch: env.request_id ?? null });
          for (const [k, old] of Object.entries(input.steps?.[s.index]?.result_ids ?? {})) { const now = s.result_ids?.[k]; if (now && now !== old) idMap[old] = now; }
        }
      }
      else editorLog({ event: 'batch-not-run', ...loggedInput(input, env), code: env.error?.code ?? null, message: env.error?.message ?? null });
    } else commandLog(id, input, env);
    return { status: 200, env, cli };
  }

  const server = http.createServer(async (req, res) => {
    try {
      if (!hostsOk().has(req.headers.host ?? '')) return refuse(res, 421, 'E_PERMISSION', 'this editor answers only to its own host (127.0.0.1 or localhost and its port)');
      const url = new URL(req.url, `http://${req.headers.host}`);
      if (req.method === 'GET' && STATIC[url.pathname]) { const [f, type] = STATIC[url.pathname]; return send(res, 200, fs.readFileSync(path.join(APP, f)), type); }
      if (!url.pathname.startsWith('/api/')) return refuse(res, 404, 'E_PATH', 'not found');
      const origin = req.headers.origin; if (origin !== undefined && !hostsOk().has(origin.replace(/^http:\/\//, ''))) return refuse(res, 403, 'E_PERMISSION', `requests from ${origin} are refused`);
      if (!tokenOk(req.headers['x-studio-token'])) return refuse(res, 401, 'E_PERMISSION', 'this editor needs its session token (the URL printed when it started)');
      if (url.pathname === '/api/health' && req.method === 'GET') return send(res, 200, { ok: true, mode, classes: [...who.classes], daemon: daemon.info(home) ? { running: true } : { running: false, hint: 'gstudio daemon.start' }, owned: [...who.owned], attached: [...who.attached] });
      if (url.pathname === '/api/commands' && req.method === 'GET') return send(res, 200, { ok: true, commands: reg.list().map((d0) => { const d = reg.describe(d0.id); return { id: d.id, summary: d.summary, side_effect: d.side_effect, stateful: !!d.stateful, input: d.input, example: d.examples?.[0]?.input ?? {}, allowed: mayOffer(reg, d.id, who) }; }) });
      if (url.pathname === '/api/log' && req.method === 'GET') {
        // the command log as `tail -n N <studio home>/logs/commands.ndjson` shows it
        const f = path.join(home, 'logs', 'commands.ndjson'); const n = Math.min(500, Math.max(1, Number(url.searchParams.get('n') ?? 50) || 50));
        const lines = fs.existsSync(f) ? fs.readFileSync(f, 'utf8').trim().split('\n').filter(Boolean).slice(-n).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean) : [];
        return send(res, 200, { ok: true, lines, cli: `tail -n ${n} ${shq(f)}` });
      }
      if (url.pathname === '/api/attach' && req.method === 'POST') {
        // an editor permission, not a command: the CLI has no session ownership, so there is nothing to replay
        if (mode !== 'write') return refuse(res, 403, 'E_PERMISSION', 'attaching a session is a write: start the editor with --write');
        const m = await json(req); if (m === undefined) return refuse(res, 400, 'E_SCHEMA', 'the body is JSON: {"session": "<id>"}');
        if (!SESSION_ID.test(String(m.session ?? ''))) return refuse(res, 400, 'E_SCHEMA', 'attach names a session id');
        who.attached.add(m.session); editorLog({ event: 'attached', session: m.session });
        return send(res, 200, { ok: true, attached: [...who.attached], note: 'an editor permission (recorded in logs/editor.ndjson); the CLI needs none' });
      }
      if (url.pathname === '/api/invoke' && req.method === 'POST') {
        const msg = await json(req); if (msg === undefined || !msg || typeof msg !== 'object') return refuse(res, 400, 'E_SCHEMA', 'the body is JSON: {"id": "<command>", "input": {…}}');
        // the registry's own id shape: a game's commands have its id in theirs, hyphens and all (game.quadrillion-corn.settings;
        // Steps 23/25 re-review R-6: the editor refused every one of them)
        if (typeof msg.id !== 'string' || !ID_RE.test(msg.id)) return refuse(res, 400, 'E_SCHEMA', 'id names a registry command');
        // an input is an object, as the CLI's --json is (Step 23 re-review N7: anything else would be logged and poison a replay)
        if (msg.input !== undefined && (msg.input === null || typeof msg.input !== 'object' || Array.isArray(msg.input))) return refuse(res, 400, 'E_SCHEMA', 'input is a JSON object');
        // nested deeper than any input needs: the recursive walkers (the CLI line, the policy) would overflow (Step 25 review F-2)
        if (jsonDeeperThan(msg.input ?? {}, MAX_JSON_DEPTH)) return refuse(res, 400, 'E_SCHEMA', `the input nests deeper than ${MAX_JSON_DEPTH} levels`);
        const { status, env, cli } = await invoke(msg.id, msg.input ?? {});
        return send(res, status, { ...env, cli });
      }
      if (url.pathname === '/api/frame' && req.method === 'GET') {
        // capture.frame like any call (policy, log, CLI); the picture read confined to the session's run, no link
        // followed, and checked against the hash the runtime reported
        const session = url.searchParams.get('session') ?? ''; const { status, env, cli } = await invoke('capture.frame', { session });
        if (!env.ok) return send(res, status === 200 ? 200 : status, { ...env, cli });
        let o; try { o = openConfined(path.join(home, 'runs', session), env.result.path); } catch (e) { return send(res, 200, { ok: false, command: 'capture.frame', error: { code: 'E_PATH', message: `the frame is not a file of this session's run: ${e.message}` }, cli }); }
        let buf; try { buf = Buffer.alloc(o.size); fs.readSync(o.fd, buf, 0, o.size, 0); } finally { fs.closeSync(o.fd); }
        const sha = crypto.createHash('sha256').update(buf).digest('hex');
        if (env.result.sha256 && sha !== env.result.sha256) return send(res, 200, { ok: false, command: 'capture.frame', error: { code: 'E_CHECK_FAILED', message: 'the frame file does not hash to what the runtime reported', details: { expected: env.result.sha256, actual: sha } }, cli });
        return send(res, 200, buf, 'image/png', { 'X-Studio-Tick': String(env.result.tick ?? ''), 'X-Studio-To-Image': JSON.stringify(env.result.to_image ?? null), 'X-Studio-CLI': encodeURIComponent(cli) });
      }
      return refuse(res, 404, 'E_PATH', 'not found');
    } catch (e) {
      if (e instanceof TooLarge) { res.writeHead(413, { 'Content-Type': 'application/json; charset=utf-8', Connection: 'close', ...SECURITY }); return res.end(JSON.stringify({ ok: false, error: { code: 'E_SCHEMA', message: `the request is larger than ${MAX_BODY} bytes` } })); }
      return refuse(res, 500, 'E_INTERNAL', String(e.message ?? e));
    }
  });
  await new Promise((ok) => server.listen(port, '127.0.0.1', ok));
  actualPort = server.address().port;
  editorLog({ event: 'started', mode, allow, port: actualPort });
  if (allow.some((c) => !DEFAULT_CEILING.includes(c))) appendGrantLog(home, { at: new Date().toISOString(), command: 'editor.start', allow: allow.filter((c) => !DEFAULT_CEILING.includes(c)), via: 'editor', pid: process.pid });
  return { url: `http://127.0.0.1:${actualPort}/#token=${token}`, port: actualPort, token, mode, classes: [...who.classes], close: () => new Promise((ok) => server.close(ok)), who };
}
