// Temporary directories for tests. They are created under $GAMO_STUDIO_TEST_TMP (else the OS temp
// dir) and removed when the test process exits, unless GAMO_STUDIO_KEEP_TMP=1 (to keep evidence).
// Read-only trees (provisioned templates are 0555/0444) are made writable before removal.
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';

const made = [];
export function tmp(prefix) {
  const base = process.env.GAMO_STUDIO_TEST_TMP || os.tmpdir();
  fs.mkdirSync(base, { recursive: true });
  const d = fs.mkdtempSync(path.join(base, prefix));
  made.push(d); return d;
}
function writable(p) {
  let st; try { st = fs.lstatSync(p); } catch { return; }
  if (st.isSymbolicLink()) return;
  if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) writable(path.join(p, n)); }
}
process.on('exit', () => {
  if (process.env.GAMO_STUDIO_KEEP_TMP === '1') return;
  for (const d of made) { try { writable(d); fs.rmSync(d, { recursive: true, force: true }); } catch {} }
});
