// Content snapshot of the REAL user folders of every discovered project (and Godot's own
// data/config/cache), for proving that a run touched no real save: `sha256 size path` per file,
// sorted. Export templates are skipped (large, read-only for Studio). Usage: node realdirs.mjs > snap.txt
import fs from 'node:fs'; import path from 'node:path'; import crypto from 'node:crypto';
import { discover } from '../../src/workspace/discover.mjs';
import { realUserDirs } from '../../src/workspace/home.mjs';
import { REPO_ROOT } from '../../src/core/paths.mjs';

const lines = [];
const visit = (p) => {
  let st; try { st = fs.lstatSync(p); } catch { return; }
  if (st.isSymbolicLink()) { lines.push(`link ${fs.readlinkSync(p)} ${p}`); return; }
  if (st.isDirectory()) { if (path.basename(p) === 'export_templates') return; for (const n of fs.readdirSync(p).sort()) visit(path.join(p, n)); return; }
  if (st.isFile()) { let h = 'unreadable'; try { h = crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex'); } catch {} lines.push(`${h} ${st.size} ${p}`); }
};
for (const d of realUserDirs(discover(REPO_ROOT).projects)) visit(d);
process.stdout.write(lines.sort().join('\n') + '\n');
