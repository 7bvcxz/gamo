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
import { studioHome } from '../workspace/home.mjs';
import { processStart } from '../workspace/lease.mjs';
import { DEFAULT_CEILING, SIDE_EFFECTS } from '../registry/registry.mjs';

export const socketPath = (home = studioHome()) => path.join(home, 'gateway.sock');
export const pidPath = (home = studioHome()) => path.join(home, 'gateway.pid');

/** The live daemon's {pid, start}, or null (a stale pid file whose process is gone counts as none). */
export function daemonInfo(home = studioHome()) {
  try { const d = JSON.parse(fs.readFileSync(pidPath(home), 'utf8')); return processStart(d.pid) === d.start ? d : null; } catch { return null; }
}

export async function runDaemon({ home = studioHome() } = {}) {
  fs.mkdirSync(home, { recursive: true, mode: 0o700 });
  if (daemonInfo(home)) throw new Error(`a gateway daemon is already running (${pidPath(home)})`);
  const sock = socketPath(home);
  try { fs.unlinkSync(sock); } catch {}
  const registry = buildRegistry();
  const gw = new Gateway({ registry, home });
  const conns = new Set();
  const MAX_CONNS = 64; const MAX_BUF = 8 << 20;       // bounded (Step 05 review L-05-1)
  const server = net.createServer((c) => {
    if (conns.size >= MAX_CONNS) { c.end(JSON.stringify({ jsonrpc: '2.0', id: null, error: { code: -32000, message: `at most ${MAX_CONNS} connections` } }) + '\n'); return; }
    conns.add(c); let buf = ''; let bytes = 0; let pending = 0;
    // a heartbeat while requests are pending, so a client can tell a slow command from a stopped daemon (L-05-7)
    const beat = setInterval(() => { if (pending > 0 && !c.destroyed) c.write(JSON.stringify({ jsonrpc: '2.0', method: 'alive', params: { pending } }) + '\n'); }, 5000);
    c.on('close', () => clearInterval(beat));
    const send = (m) => { if (!c.destroyed) c.write(JSON.stringify(m) + '\n'); };
    c.on('data', async (d) => {
      buf += d.toString('utf8'); bytes += d.length;
      if (bytes > MAX_BUF && buf.indexOf('\n') < 0) { send({ jsonrpc: '2.0', id: null, error: { code: -32600, message: 'request too large' } }); buf = ''; bytes = 0; c.end(); return; }
      let i;
      while ((i = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, i); buf = buf.slice(i + 1); bytes = Buffer.byteLength(buf); if (!line.trim()) continue;
        let req; try { req = JSON.parse(line); } catch { send({ jsonrpc: '2.0', id: null, error: { code: -32700, message: 'parse error' } }); continue; }
        if (!req || req.jsonrpc !== '2.0' || typeof req.method !== 'string' || (req.params !== undefined && typeof req.params !== 'object')) { send({ jsonrpc: '2.0', id: req?.id ?? null, error: { code: -32600, message: 'invalid request' } }); continue; }
        const p = req.params ?? {};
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
          gw.invoke(req.method, p.input ?? {}, { ...ctx, daemon: { pid: process.pid, home } }).then((env) => { finish(); send({ jsonrpc: '2.0', id: req.id, result: env }); });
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
  return new Promise((ok, no) => {
    const c = net.createConnection(socketPath(home)); let buf = ''; const id = `c-${process.pid}-${Date.now()}`;
    const t = setTimeout(() => { c.destroy(); no(new Error(`daemon did not answer ${method} within ${timeoutMs} ms`)); }, timeoutMs);
    // the daemon sends a heartbeat every 5 s while it works: silence means it is stopped or gone (L-05-7)
    let quiet = setTimeout(() => { c.destroy(); no(new Error(`the daemon sent nothing for ${silenceMs} ms (stopped or not responding)`)); }, silenceMs);
    const alive = () => { clearTimeout(quiet); quiet = setTimeout(() => { c.destroy(); no(new Error(`the daemon sent nothing for ${silenceMs} ms (stopped or not responding)`)); }, silenceMs); };
    c.on('connect', () => c.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n'));
    c.on('data', (d) => {
      alive(); buf += d.toString('utf8'); let i;
      while ((i = buf.indexOf('\n')) >= 0) {
        const m = JSON.parse(buf.slice(0, i)); buf = buf.slice(i + 1);
        if (m.method === 'alive') continue;
        if (m.method === 'progress') { onProgress?.(m.params); continue; }
        if (m.id === id) { clearTimeout(t); clearTimeout(quiet); c.end(); if (m.error) no(Object.assign(new Error(m.error.message), { rpc: m.error })); else ok(m.result); }
      }
    });
    c.on('error', (e) => { clearTimeout(t); clearTimeout(quiet); no(e); });
    // the daemon died or closed the connection before answering: fail now, never wait for the timeout
    c.on('close', () => { clearTimeout(t); clearTimeout(quiet); no(new Error(`the daemon closed the connection before answering ${method}`)); });
  });
}
