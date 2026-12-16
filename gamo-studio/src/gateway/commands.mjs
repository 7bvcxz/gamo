// daemon.* (Step 05): the gateway daemon's lifecycle as commands. They run in the calling process:
// daemon.start spawns bin/gstudio-daemon detached (logs to $GAMO_STUDIO_HOME/gateway.log) and
// waits for its socket; daemon.status reads the pid file and asks the daemon; daemon.stop asks it
// to stop every session and exit.
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { studioHome } from '../workspace/home.mjs';
import { STUDIO_ROOT } from '../core/paths.mjs';
import { StudioError } from '../core/errors.mjs';
import { ENV_ALLOWLIST } from '../core/proc.mjs';
import { daemonInfo, callDaemon, socketPath } from './daemon.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const STATUS = obj({ running: { type: 'boolean' }, pid: { type: ['integer', 'null'], 'x-unit': 'pid' }, socket: { type: 'string' }, home: { type: 'string' }, sessions: { type: 'array' }, jobs: { type: 'array' }, log: { type: 'string' } }, ['running', 'socket', 'home']);

const FRONT_ENDS = new Set(['editor', 'mcp']);
async function status(ctx) {
  const home = studioHome(); const info = daemonInfo(home); const base = { running: !!info, pid: info?.pid ?? null, socket: socketPath(home), home, log: path.join(home, 'gateway.log') };
  if (ctx.daemon && ctx.sessions) return { ...base, running: true, pid: process.pid, sessions: ctx.sessions.list(), jobs: ctx.jobs.list() };
  if (!info) return base;
  // a front end that runs this in its own process (MCP's daemon.start) asks as itself: its call is in the front ends'
  // share, never one of the connections kept for the CLI; and a full gateway is E_BUSY, a declared code — not a
  // "Studio defect" (Steps 23/25 re-review R-4)
  const via = FRONT_ENDS.has(ctx.via) ? { via: ctx.via } : {};
  let env;
  try { env = await callDaemon('daemon.status', via, { home, timeoutMs: 10000 }); }
  catch (e) { if (e.studioCode === 'E_BUSY') throw new StudioError('E_BUSY', e.message); throw e; }
  if (!env.ok && env.error?.code === 'E_BUSY') throw new StudioError('E_BUSY', env.error.message, env.error.details);
  return env.ok ? env.result : base;
}

export function register(reg) {
  reg.register({ id: 'daemon.start', version: '1.0.0', capability: 'gateway', summary: 'Start the gateway daemon that holds sessions and jobs (Unix socket, owner-only); no-op if running',
    side_effect: 'control', timeout_ms: 20000, idempotent: true, input: obj(), output: STATUS, examples: [{ input: {}, cli: 'gstudio daemon.start' }], errors: ['E_RUNTIME', 'E_BUSY'],
  }, async (_i, ctx) => {
    if (ctx.daemon || daemonInfo()) return status(ctx);
    const home = studioHome(); fs.mkdirSync(home, { recursive: true, mode: 0o700 });
    const log = fs.openSync(path.join(home, 'gateway.log'), 'a');
    // the evidence budgets are the daemon's to apply (captures run there): their knobs go with it, or they set nothing
    const env = {}; for (const k of [...ENV_ALLOWLIST, 'HOME', 'GODOT', 'GAMO_STUDIO_HOME', 'PLAYWRIGHT_BROWSERS_PATH', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME', 'XDG_STATE_HOME',
      'GAMO_STUDIO_EVIDENCE_MAX_BYTES', 'GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES', 'GAMO_STUDIO_OBSERVER_MAX_BYTES']) if (process.env[k] !== undefined) env[k] = process.env[k];
    env.GAMO_STUDIO_HOME = home;
    const child = spawn(process.execPath, [path.join(STUDIO_ROOT, 'bin', 'gstudio-daemon')], { detached: true, stdio: ['ignore', log, log], env, shell: false });
    child.unref(); fs.closeSync(log);
    const t0 = Date.now();
    while (Date.now() - t0 < 15000) { if (daemonInfo(home) && fs.existsSync(socketPath(home))) return status({ via: ctx.via }); await new Promise((ok) => setTimeout(ok, 100)); }
    throw new StudioError('E_RUNTIME', 'the daemon did not come up within 15 s', { log: path.join(home, 'gateway.log') });
  });
  reg.register({ id: 'daemon.status', version: '1.0.0', capability: 'gateway', summary: 'Whether the gateway daemon runs, its pid and socket, and its sessions and jobs',
    side_effect: 'read', timeout_ms: 15000, idempotent: true, input: obj(), output: STATUS, examples: [{ input: {}, cli: 'gstudio daemon.status' }], errors: ['E_BUSY'],
  }, (_i, ctx) => status(ctx));
  reg.register({ id: 'daemon.stop', version: '1.0.0', capability: 'gateway', summary: 'Stop every session of the gateway daemon and the daemon itself',
    side_effect: 'control', timeout_ms: 60000, cancellable: false, idempotent: true, input: obj(), output: STATUS, examples: [{ input: {}, cli: 'gstudio daemon.stop' }],
  }, async () => {
    const home = studioHome(); const info = daemonInfo(home);
    if (!info) return { running: false, pid: null, socket: socketPath(home), home };
    await callDaemon('daemon.stop', {}, { home, timeoutMs: 50000 });
    const t0 = Date.now(); while (daemonInfo(home) && Date.now() - t0 < 45000) await new Promise((ok) => setTimeout(ok, 100));
    return { running: !!daemonInfo(home), pid: info.pid, socket: socketPath(home), home };
  });
}
