// Host-wide lease file (ADR-0003 addendum, C-13): one place where every Studio process on this host
// — the in-process gateway of a CLI call and the daemon alike — registers sessions and takes
// heavy-job slots. Atomic by O_EXCL lock file; holders are identified by pid AND process start time
// (from /proc), so a recycled pid is never mistaken for a live holder.
import fs from 'node:fs';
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
