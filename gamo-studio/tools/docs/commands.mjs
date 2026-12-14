// Writes architecture/COMMANDS.md from the registry (docs.commands). Run: npm --prefix gamo-studio run docs
// A unit test fails when the committed file differs from what this produces.
import fs from 'node:fs'; import path from 'node:path';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
const env = await buildRegistry().invoke('docs.commands', {});
if (!env.ok) { process.stderr.write(JSON.stringify(env.error) + '\n'); process.exit(1); }
const out = path.join(STUDIO_ROOT, 'architecture', 'COMMANDS.md');
fs.writeFileSync(out, env.result.markdown);
process.stdout.write(`wrote ${out} (${env.result.markdown.length} bytes)\n`);
