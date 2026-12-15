// The CLI's only file access (Step 04 delta D1). A front end has no actions of its own: everything
// else goes through the registry. What a CLI process may touch itself is exactly this list, and a
// test pins it (tests/unit/review04.test.mjs H2):
//   readText          read a batch file (or stdin)
//   appendCommandLog  append one line to $GAMO_STUDIO_HOME/logs/commands.ndjson (owner-only)
//   appendGrantLog    append one line to $GAMO_STUDIO_HOME/logs/grants.ndjson for every privileged --allow, even with --no-log
//   writeVerified     write fetched artifact bytes to --output, only when they hash to the descriptor
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { insideRepository } from '../core/paths.mjs';

export function readText(file) { return file === '-' ? fs.readFileSync(0, 'utf8') : fs.readFileSync(file, 'utf8'); }

function appendOwnerOnly(home, name, line) {
  // a Studio home inside the repository would put Studio's logs in a game's folder (Step 15 delta D9): never written
  if (insideRepository(home)) throw new Error('the Studio home is inside the repository: its logs are not written there (GAMO_STUDIO_HOME)');
  const dir = path.join(home, 'logs'); fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  fs.appendFileSync(path.join(dir, name), JSON.stringify(line) + '\n', { mode: 0o600 });
}
export function appendCommandLog(home, line) { try { appendOwnerOnly(home, 'commands.ndjson', line); } catch { /* a convenience: a read-only home never fails a command */ } }
export function appendGrantLog(home, line) { appendOwnerOnly(home, 'grants.ndjson', line); }

/** Returns {ok, sha256, bytes} or {ok:false, reason}; writes nothing unless the hash matches. */
export function writeVerified(file, buf, expectedSha256) {
  const sha = crypto.createHash('sha256').update(buf).digest('hex');
  if (sha !== expectedSha256) return { ok: false, reason: 'hash', sha256: sha };
  try { fs.writeFileSync(file, buf); } catch (e) { return { ok: false, reason: e.code ?? 'write', message: e.message }; }
  return { ok: true, sha256: sha, bytes: buf.length };
}

/** Bytes of an artifact too large to travel in the envelope: read from the path artifact.get named. */
export function readLocal(file) { return fs.readFileSync(file); }
