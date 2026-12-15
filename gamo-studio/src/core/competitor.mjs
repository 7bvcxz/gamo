// The low-CPU cell's competitor (Step 19, delta N-2): a busy loop on one core that cannot outlive the process that
// started it. Kept out of the feature module, which exports only `register` (T-REG-COV).
import { spawn } from 'node:child_process';

/**
 * A normal-priority busy loop on one core, for the low-CPU cell. It ends by itself when the process that started it dies
 * (it checks every iteration) and after 30 minutes at most, so a harness killed mid-cell leaves nothing running
 * (delta N-2: a SIGKILLed harness left the loop at 98.7% of a core).
 */
export function startCompetitor(core) {
  // its own process group, so stopping it stops the loop too (`timeout` cannot pass a SIGKILL on to its child)
  return spawn('taskset', ['-c', String(core), 'timeout', '1800', 'sh', '-c', 'while kill -0 "$GAMO_STUDIO_WATCH" 2>/dev/null; do :; done'],
    { stdio: 'ignore', detached: true, env: { ...process.env, GAMO_STUDIO_WATCH: String(process.pid) } });
}
/** Stop a competitor and everything it started (its process group). */
export function stopCompetitor(c) {
  try { process.kill(-c.pid, 'SIGKILL'); } catch { try { c.kill('SIGKILL'); } catch { /* already gone */ } }
}
