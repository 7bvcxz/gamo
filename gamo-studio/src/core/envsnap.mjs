// The environment envelope every result carries (LESSONS L-07; Step 02 C-26): load and memory at
// the time of the result, so no verdict is ever read without the conditions it was produced under.
import fs from 'node:fs';
import os from 'node:os';
export function envSnapshot() {
  let mem = null; try { mem = Math.round(Number(/MemAvailable:\s+(\d+)/.exec(fs.readFileSync('/proc/meminfo', 'utf8'))[1]) / 1024); } catch {}
  return { load: os.loadavg().map((x) => Math.round(x * 100) / 100), mem_available_mb: mem };
}
