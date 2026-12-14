// Process control (ADR-0008, T-02, T-16): argv arrays only (never a shell), an environment that
// is built explicitly per child (Studio's own process.env is never mutated), output to files,
// a wall timeout, and the whole process group killed on timeout or on request.
import { spawn } from 'node:child_process';
import fs from 'node:fs';

export function runProcess(cmd, args, { cwd, env, stdoutFile, stderrFile, timeoutMs = 600000, onSpawn = null, signal = null } = {}) {
  if (!Array.isArray(args)) throw new TypeError('args must be an array');
  return new Promise((resolve) => {
    const out = stdoutFile ? fs.openSync(stdoutFile, 'w') : 'ignore';
    const err = stderrFile ? fs.openSync(stderrFile, 'w') : (stdoutFile ? out : 'ignore');
    const t0 = Date.now();
    const child = spawn(cmd, args, { cwd, env, stdio: ['ignore', out, err], detached: true, shell: false });
    onSpawn?.(child.pid);
    const onAbort = () => killGroup(child.pid);               // a cancelled job stops its process group
    signal?.addEventListener('abort', onAbort, { once: true });
    let timedOut = false;
    const timer = setTimeout(() => { timedOut = true; killGroup(child.pid); }, timeoutMs);
    child.on('error', (e) => { clearTimeout(timer); resolve({ code: null, signal: null, error: e.message, timedOut, wallMs: Date.now() - t0 }); });
    child.on('exit', (code, sig) => {
      clearTimeout(timer); signal?.removeEventListener('abort', onAbort);
      killGroup(child.pid);                   // reap anything the child left in its group
      for (const fd of new Set([out, err])) if (typeof fd === 'number') fs.closeSync(fd);
      resolve({ code, signal: sig, timedOut, cancelled: !!signal?.aborted, wallMs: Date.now() - t0, pid: child.pid });
    });
  });
}

export function killGroup(pid, signal = 'SIGKILL') {
  if (!pid) return false;
  try { process.kill(-pid, signal); return true; } catch { return false; }
}

/**
 * The environment for a game process (ADAPTER_CONTRACT §7, ADR-0008): an allowlist of the parent's
 * variables (no credentials, no game knobs), then a private HOME and private XDG homes. Game
 * environment knobs (QC_*, MOMONIUM_*) only through `extra`, which the launcher records.
 */
export const ENV_ALLOWLIST = Object.freeze(['PATH', 'LANG', 'LC_ALL', 'TZ', 'DISPLAY', 'XAUTHORITY']);
export function gameEnv(run, extra = {}) {
  const base = {};
  for (const k of ENV_ALLOWLIST) if (process.env[k] !== undefined) base[k] = process.env[k];
  return { ...base, HOME: run.env.home, XDG_DATA_HOME: run.env.data, XDG_CONFIG_HOME: run.env.config, XDG_CACHE_HOME: run.env.cache, ...extra };
}
