// Host-wide lease file (ADR-0003 addendum, C-13): one place where every Studio process on this host
// — the in-process gateway of a CLI call and the daemon alike — registers sessions and takes
// heavy-job slots. Atomic by O_EXCL lock file; holders are identified by pid AND process start time
// (from /proc), so a recycled pid is never mistaken for a live holder.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

export function processStart(pid) {
  try { const stat = fs.readFileSync(`/proc/${pid}/stat`, 'utf8'); return stat.slice(stat.lastIndexOf(')') + 2).split(' ')[19]; } catch { return null; }
}
const alive = (h) => !!(h && h.start && processStart(h.pid) === h.start);    // no /proc: never "alive by null === null" (F-L1)

function withLock(file, fn, { timeoutMs = 5000 } = {}) {
  const lock = `${file}.lock`; const t0 = Date.now();
  for (;;) {
    try { const fd = fs.openSync(lock, 'wx'); fs.writeSync(fd, JSON.stringify({ pid: process.pid, start: processStart(process.pid) })); fs.closeSync(fd); break; }
    catch (e) {
      if (e.code !== 'EEXIST') throw e;
      let h = null; try { h = JSON.parse(fs.readFileSync(lock, 'utf8')); } catch {}
      if (h && !alive(h)) { try { fs.unlinkSync(lock); } catch {} continue; }       // stale lock of a dead process
      // a lock that never got its content (crash between create and write) is stale after 2 s (F-L1)
      if (!h) { let age = 0; try { age = Date.now() - fs.statSync(lock).mtimeMs; } catch {} if (age > 2000) { try { fs.unlinkSync(lock); } catch {} continue; } }
      if (Date.now() - t0 > timeoutMs) throw new Error(`lease lock busy: ${lock}`);
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 20);
    }
  }
  try { return fn(); } finally { try { fs.unlinkSync(lock); } catch {} }
}

export class Lease {
  constructor(home, { heavySlots = 1 } = {}) { this.file = path.join(home, 'lease.json'); this.heavySlots = heavySlots; fs.mkdirSync(home, { recursive: true }); }
  #read() { try { return JSON.parse(fs.readFileSync(this.file, 'utf8')); } catch { return { holders: [] }; } }
  #write(d) { const tmp = `${this.file}.tmp-${process.pid}`; fs.writeFileSync(tmp, JSON.stringify(d, null, 1)); fs.renameSync(tmp, this.file); }
  /** Drop entries whose process is gone; returns what was reaped (for reporting). */
  reap() { return withLock(this.file, () => { const d = this.#read(); const dead = d.holders.filter((h) => !alive(h)); d.holders = d.holders.filter(alive); this.#write(d); return dead; }); }
  /** Take a slot of `kind` ('heavy' is limited to heavySlots host-wide; 'session' is unlimited). */
  acquire(kind, id, meta = {}, { pid = process.pid } = {}) {
    return withLock(this.file, () => {
      const d = this.#read(); d.holders = d.holders.filter(alive);
      if (kind === 'heavy' && d.holders.filter((h) => h.kind === 'heavy').length >= this.heavySlots) return { ok: false, busy: d.holders.filter((h) => h.kind === 'heavy') };
      const h = { kind, id, pid, start: processStart(pid), since: new Date().toISOString(), ...meta };
      d.holders.push(h); this.#write(d); return { ok: true, holder: h };
    });
  }
  release(id) { return withLock(this.file, () => { const d = this.#read(); const before = d.holders.length; d.holders = d.holders.filter((h) => h.id !== id); this.#write(d); return before - d.holders.length; }); }
  list() { return this.#read().holders.map((h) => ({ ...h, alive: alive(h) })); }
}

/**
 * The host-wide heavy-job slot (ADR-0003 C-13, THREAT_MODEL T-17, Step 03 review F-L8): Godot imports
 * and exports, rendered sessions' launches and browsers take it, so a machine that has lost its
 * network to memory exhaustion before runs one heavy job at a time — whatever GAMO_STUDIO_HOME each
 * caller uses. It lives in a fixed Studio-owned folder (overridable for tests) and also refuses to
 * start below a free-memory floor.
 */
export function hostLeaseDir(env = process.env) { return env.GAMO_STUDIO_HOST_LEASE || path.join(os.homedir(), '.local', 'state', 'gamo-studio-host'); }
export function memAvailableMb() { try { return Math.round(Number(/MemAvailable:\s+(\d+)/.exec(fs.readFileSync('/proc/meminfo', 'utf8'))[1]) / 1024); } catch { return null; } }
export class HeavyBusy extends Error { constructor(m, d) { super(m); this.details = d; } }
/** Wait for the host-wide heavy slot; resolves with a release function. */
export async function acquireHeavy(name, { waitMs = 600000, signal = null, minMemMb = 3000, stepMs = 250 } = {}) {
  const mem = memAvailableMb();
  if (mem !== null && mem < minMemMb) throw new HeavyBusy(`only ${mem} MB of memory available; heavy jobs need ${minMemMb} MB`, { available_mb: mem, required_mb: minMemMb });
  const lease = new Lease(hostLeaseDir()); const t0 = Date.now(); const id = `${name}-${process.pid}-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;
  for (;;) {
    const r = lease.acquire('heavy', id, { what: name });
    if (r.ok) { let done = false; return () => { if (!done) { done = true; lease.release(id); } }; }
    if (signal?.aborted) throw signal.reason ?? new Error('aborted while waiting for the heavy-job slot');
    if (Date.now() - t0 > waitMs) throw new HeavyBusy(`no heavy-job slot within ${waitMs} ms`, { busy: r.busy });
    await new Promise((ok) => setTimeout(ok, stepMs));
  }
}
export async function withHeavySlot(name, fn, opts = {}) {
  const release = await acquireHeavy(name, opts);
  try { return await fn(); } finally { release(); }
}

