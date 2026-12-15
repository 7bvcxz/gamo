// A process's identity is its pid AND its start time: a pid alone is reused by the system (Linux /proc).
import fs from 'node:fs';

/** The start time of process `pid` (clock ticks since boot, as a string), or null when it is gone or /proc is absent. */
export function processStart(pid) {
  try { const stat = fs.readFileSync(`/proc/${pid}/stat`, 'utf8'); return stat.slice(stat.lastIndexOf(')') + 2).split(' ')[19]; } catch { return null; }
}
