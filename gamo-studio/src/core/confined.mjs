// Confined file access (ADR-0008, THREAT_MODEL T-03 and T-21): resolve a path against an allowed
// root (traversal and symlink escape refused), open it without following a link at the last step,
// and prove the opened file is the one that was checked (same device and inode).
import fs from 'node:fs';
import { resolveWithin } from './paths.mjs';
import { StudioError } from './errors.mjs';

/** Open `rel` inside `root` without following a link at the last step, and prove the opened file is the checked one. */
export function openConfined(root, rel) {
  let target; try { target = resolveWithin(rel, [root], root); } catch (e) { throw new StudioError('E_PATH', e.message, e.details); }
  let fd;
  try { fd = fs.openSync(target, fs.constants.O_RDONLY | fs.constants.O_NOFOLLOW); }
  catch (e) { if (e.code === 'ELOOP') throw new StudioError('E_PATH', `${rel} is a symbolic link`, { path: rel }); if (e.code === 'ENOENT') throw new StudioError('E_SESSION', `no artifact ${rel}`, { path: rel }); throw e; }
  const st = fs.fstatSync(fd);
  let again; try { again = fs.statSync(resolveWithin(rel, [root], root)); } catch (e) { fs.closeSync(fd); throw new StudioError('E_PATH', `${rel} changed while it was opened`, { path: rel }); }
  if (!st.isFile() || st.ino !== again.ino || st.dev !== again.dev) { fs.closeSync(fd); throw new StudioError('E_PATH', `${rel} is not the file that was checked (swapped or not a regular file)`, { path: rel }); }
  return { fd, size: st.size, target };
}

