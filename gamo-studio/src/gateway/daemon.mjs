// The gateway daemon (ADR-0003): long-lived sessions and jobs behind a Unix domain socket
// ($GAMO_STUDIO_HOME/gateway.sock, mode 0600), JSON-RPC 2.0 over newline-delimited JSON.
//   request   {jsonrpc:"2.0", id, method:<command id>, params:{input, allow, registry_version, stream}}
//   response  {jsonrpc:"2.0", id, result:<envelope>}            (Studio errors live in the envelope)
//   protocol errors: -32700 parse error, -32600 invalid request (the connection stays usable)
//   with params.stream=true, job progress arrives first as notifications {method:"progress", params}
// No TCP listener; the socket's directory and the socket are owner-only.
import net from 'node:net';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from './gateway.mjs';
import { buildRegistry } from './compose.mjs';
import { studioHome, ownHome } from '../workspace/home.mjs';
import { processStart } from '../workspace/lease.mjs';
import { DEFAULT_CEILING, SIDE_EFFECTS } from '../registry/registry.mjs';
import { jsonDeeperThan, MAX_JSON_DEPTH } from '../core/wirejson.mjs';

export const socketPath = (home = studioHome()) => path.join(home, 'gateway.sock');
export const MAX_CONNS = 64;
export const MAX_REQUEST_BYTES = 8 << 20;
/** The connections the front ends (the Web Editor, MCP servers: params.via) may hold together; the rest stay for the CLI (Step 25 review F-5). */
export const CLI_RESERVED_CONNS = 16;
/**
 * A cancel never waits for a connection (Steps 23/25 re-review R-1: a front end's job.cancel was refused E_BUSY when the
 * front ends' share was full, nothing retried it, and the job ran on). A job.cancel is short and frees what it cancels,
 * so it is not counted against the front ends' share, and the daemon accepts this many connections beyond MAX_CONNS that
 * may carry nothing but a job.cancel: a cancel reaches the gateway even when every other connection is taken.
 */
export const CANCEL_CONNS = 8;
const CANCEL = 'job.cancel';
const FRONT_ENDS = new Set(['editor', 'mcp']);
/** A call the gateway itself refused before running it: the Studio code a front end reports (E_BUSY, E_SCHEMA). */
const refusal = (code, message) => Object.assign(new Error(message), { studioCode: code });
export const pidPath = (home = studioHome()) => path.join(home, 'gateway.pid');

/** The live daemon's {pid, start}, or null (a stale pid file whose process is gone counts as none). */
export function daemonInfo(home = studioHome()) {
  try { const d = JSON.parse(fs.readFileSync(pidPath(home), 'utf8')); return processStart(d.pid) === d.start ? d : null; } catch { return null; }
}

export async function runDaemon({ home = studioHome() } = {}) {
  ownHome(home);
  if (daemonInfo(home)) throw new Error(`a gateway daemon is already running (${pidPath(home)})`);
  const sock = socketPath(home);
  try { fs.unlinkSync(sock); } catch {}
  const registry = buildRegistry();
  const gw = new Gateway({ registry, home });
  const conns = new Set(); let fronts = 0;
  const MAX_BUF = MAX_REQUEST_BYTES;       // bounded (Step 05 review L-05-1)
  const full = () => JSON.stringify({ jsonrpc: '2.0', id: null, error: { code: -32000, message: `the gateway holds its ${MAX_CONNS} connections: wait for a call to answer, then call again`, data: { studio_code: 'E_BUSY' } } }) + '\n';
  const server = net.createServer((c) => {
    if (conns.size >= MAX_CONNS + CANCEL_CONNS) { c.end(full()); return; }
    // past MAX_CONNS, a connection is kept for a cancel (R-1): any other request on it is refused as a full gateway's is,
    // and it does not linger (it holds a slot a cancel may need)
    const cancelOnly = conns.size >= MAX_CONNS;
    if (cancelOnly) c.setTimeout(10000, () => c.destroy());
    conns.add(c); let buf = ''; let bytes = 0; let pending = 0; let front = false;
    // a heartbeat while requests are pending, so a client can tell a slow command from a stopped daemon (L-05-7)
    const beat = setInterval(() => { if (pending > 0 && !c.destroyed) c.write(JSON.stringify({ jsonrpc: '2.0', method: 'alive', params: { pending } }) + '\n'); }, 5000);
    c.on('close', () => { clearInterval(beat); if (front) fronts--; });
    const send = (m) => { if (!c.destroyed) c.write(JSON.stringify(m) + '\n'); };
    c.setEncoding('utf8');   // text by whole characters: one that lies across two chunks became U+FFFD, without a word (AUDIT M3)
    c.on('data', async (d) => {
      buf += d; bytes += Buffer.byteLength(d);
      if (bytes > MAX_BUF && buf.indexOf('\n') < 0) { send({ jsonrpc: '2.0', id: null, error: { code: -32600, message: 'request too large' } }); buf = ''; bytes = 0; c.end(); return; }
      let i;
      while ((i = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, i); buf = buf.slice(i + 1); bytes = Buffer.byteLength(buf); if (!line.trim()) continue;
        let req; try { req = JSON.parse(line); } catch { send({ jsonrpc: '2.0', id: null, error: { code: -32700, message: 'parse error' } }); continue; }
        if (!req || req.jsonrpc !== '2.0' || typeof req.method !== 'string' || (req.params !== undefined && typeof req.params !== 'object')) { send({ jsonrpc: '2.0', id: req?.id ?? null, error: { code: -32600, message: 'invalid request' } }); continue; }
        // a value nested deeper than any input needs overflows the recursive walkers (validation, results): refused unread (Step 25 review F-2)
        if (jsonDeeperThan(req, MAX_JSON_DEPTH + 4)) { send({ jsonrpc: '2.0', id: req.id ?? null, error: { code: -32600, message: `a request nested deeper than ${MAX_JSON_DEPTH} levels`, data: { studio_code: 'E_SCHEMA' } } }); continue; }
        const p = req.params ?? {};
        if (cancelOnly && req.method !== CANCEL) { c.end(full()); return; }
        // the front ends together never take the connections the CLI needs (Step 25 review F-5: one MCP client's parallel
        // calls made the CLI's session.list fail): beyond their share, a front end's call is answered E_BUSY at once.
        // A cancel is not counted and never refused for the share (R-1)
        if (!front && FRONT_ENDS.has(p.via) && req.method !== CANCEL) {
          if (fronts >= MAX_CONNS - CLI_RESERVED_CONNS) { send({ jsonrpc: '2.0', id: req.id, result: { ok: false, command: req.method, error: { code: 'E_BUSY', message: `the Web Editor and MCP servers hold ${fronts} of the gateway's ${MAX_CONNS} connections, and ${CLI_RESERVED_CONNS} stay for the CLI: wait for an earlier call to answer, then call again`, details: { front_end_connections: fronts, max: MAX_CONNS - CLI_RESERVED_CONNS } } } }); c.end(); return; }
          front = true; fronts++;
        }
        const allow = Array.isArray(p.allow) ? p.allow.filter((x) => SIDE_EFFECTS.includes(x)) : [];
        const ctx = { ceiling: [...new Set([...DEFAULT_CEILING, ...allow])], registryVersion: p.registry_version, dryRun: p.dry_run === true };
        if (req.method === 'daemon.stop') { send({ jsonrpc: '2.0', id: req.id, result: await gw.invoke('daemon.status', {}, { ...ctx, daemon: { pid: process.pid, home } }) }); setImmediate(shutdown); continue; }
        pending++;
        const finish = () => { pending--; };
        if (p.stream) {
          const job = gw.submit(req.method, p.input ?? {}, { ...ctx, daemon: { pid: process.pid, home } });
          job.promise.then(finish, finish);
          send({ jsonrpc: '2.0', method: 'progress', params: { request: req.id, job: job.id, seq: '0', message: '__job', data: {} } });   // the job id first, so the client can cancel
          let sent = 0; const flush = () => { while (sent < job.events.length) send({ jsonrpc: '2.0', method: 'progress', params: { request: req.id, job: job.id, ...job.events[sent++] } }); };
          job.listeners = [flush];
          job.promise.then((env) => { flush(); send({ jsonrpc: '2.0', id: req.id, result: env }); });
        } else {
          gw.invoke(req.method, p.input ?? {}, { ...ctx, daemon: { pid: process.pid, home } }).then((env) => { finish(); send({ jsonrpc: '2.0', id: req.id, result: env }); },
            (e) => { finish(); send({ jsonrpc: '2.0', id: req.id, result: { ok: false, command: req.method, error: { code: 'E_INTERNAL', message: String(e?.message ?? e) } } }); });
        }
      }
    });
    c.on('close', () => conns.delete(c)); c.on('error', () => {});
  });
  const old = process.umask(0o177);
  await new Promise((ok, no) => { server.once('error', no); server.listen(sock, ok); });
  process.umask(old);
  fs.chmodSync(sock, 0o600);
  fs.writeFileSync(pidPath(home), JSON.stringify({ pid: process.pid, start: processStart(process.pid), socket: sock, since: new Date().toISOString(), reaped: gw.reaped }));
  let closing = false;
  async function shutdown() {
    if (closing) return; closing = true;
    await gw.close();
    for (const c of conns) c.end();
    server.close(); try { fs.unlinkSync(sock); } catch {} try { fs.unlinkSync(pidPath(home)); } catch {}
    process.exit(0);
  }
  process.on('SIGTERM', shutdown); process.on('SIGINT', shutdown);
  return { server, gateway: gw, socket: sock };
}

/** Client: one JSON-RPC call to the daemon; resolves with the envelope (progress notifications to onProgress). */
export function callDaemon(method, params = {}, { home = studioHome(), onProgress = null, timeoutMs = 660000, silenceMs = Number(process.env.GAMO_STUDIO_DAEMON_SILENCE_MS) || 30000 } = {}) {
  const id = `c-${process.pid}-${Date.now()}`;
  // serialised before the socket opens: a value that cannot be sent (nested too deep, cyclic, over the daemon's bound) is
  // a rejection, never an exception thrown inside the socket's handler, which ended the whole process (Step 25 review F-2)
  let line;
  try {
    if (jsonDeeperThan(params, MAX_JSON_DEPTH + 2)) throw new Error(`the input nests deeper than ${MAX_JSON_DEPTH} levels`);
    line = `${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`;
  } catch (e) { return Promise.reject(refusal('E_SCHEMA', `${method} cannot be sent to the gateway: ${e.message}`)); }
  if (Buffer.byteLength(line) > MAX_REQUEST_BYTES) return Promise.reject(refusal('E_SCHEMA', `${method}: the request is ${Buffer.byteLength(line)} bytes; the gateway takes at most ${MAX_REQUEST_BYTES}`));
  return new Promise((ok, no) => {
    const c = net.createConnection(socketPath(home)); let buf = '';
    const t = setTimeout(() => { c.destroy(); no(new Error(`daemon did not answer ${method} within ${timeoutMs} ms`)); }, timeoutMs);
    // the daemon sends a heartbeat every 5 s while it works: silence means it is stopped or gone (L-05-7)
    let quiet = setTimeout(() => { c.destroy(); no(new Error(`the daemon sent nothing for ${silenceMs} ms (stopped or not responding)`)); }, silenceMs);
    const alive = () => { clearTimeout(quiet); quiet = setTimeout(() => { c.destroy(); no(new Error(`the daemon sent nothing for ${silenceMs} ms (stopped or not responding)`)); }, silenceMs); };
    c.setEncoding('utf8');
    c.on('connect', () => c.write(line));
    c.on('data', (d) => {
      alive(); buf += d; let i;
      while ((i = buf.indexOf('\n')) >= 0) {
        let m; try { m = JSON.parse(buf.slice(0, i)); } catch { clearTimeout(t); clearTimeout(quiet); c.destroy(); no(new Error(`the daemon sent a line that is not JSON while answering ${method}`)); return; }
        buf = buf.slice(i + 1);
        if (m.method === 'alive') continue;
        // refused before it ran: the connection cap (E_BUSY) or a request the daemon would not read
        if (m.id === null && m.error) { clearTimeout(t); clearTimeout(quiet); c.destroy(); no(refusal(m.error.data?.studio_code ?? 'E_SESSION', m.error.message)); return; }
        if (m.method === 'progress') { onProgress?.(m.params); continue; }
        if (m.id === id) { clearTimeout(t); clearTimeout(quiet); c.end(); if (m.error) no(Object.assign(new Error(m.error.message), { rpc: m.error, ...(m.error.data?.studio_code ? { studioCode: m.error.data.studio_code } : {}) })); else ok(m.result); }
      }
    });
    c.on('error', (e) => { clearTimeout(t); clearTimeout(quiet); no(e); });
    // the daemon died or closed the connection before answering: fail now, never wait for the timeout
    c.on('close', () => { clearTimeout(t); clearTimeout(quiet); no(new Error(`the daemon closed the connection before answering ${method}`)); });
  });
}
