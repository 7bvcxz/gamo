// A content writer in a process of its own (Step 17 review H-1, M-4): applies a change from its own Studio home and
// prints the answer. With a "die at rename N" argument it is killed (SIGKILL, as the OOM killer or a power loss would)
// right before its Nth rename of a game data file — a transaction that never finishes.
// usage: node content_child.mjs <studio root> <home> <expected revision> <changes JSON> [die-at-rename N]
import fs from 'node:fs';
const [,, root, home, rev, changesJson, dieAt] = process.argv;
const { buildRegistry } = await import(`${root}/src/gateway/compose.mjs`);
if (dieAt) {
  const rename = fs.renameSync; let n = 0;
  fs.renameSync = (a, b) => { if (/[/\\]data[/\\](content|strings)\.json$/.test(String(b))) { n += 1; if (n === Number(dieAt)) process.kill(process.pid, 'SIGKILL'); } return rename(a, b); };
}
const r = await buildRegistry().invoke('content.apply', { project: 'gamo-studio-reference-sandbox', changes: JSON.parse(changesJson), expected_revision: rev, reason: 'a child writer' },
  { home, ceiling: ['read', 'capture', 'input', 'control', 'authoring'] });
process.stdout.write(`${JSON.stringify(r)}\n`);
