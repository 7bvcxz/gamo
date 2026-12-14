// T-SEC-ARGV (THREAT_MODEL T-02): Studio never builds a shell command. Every child process is
// started from an argv array with shell:false; no exec/execSync (which take a shell string).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const files = (dir, out = []) => { for (const e of fs.readdirSync(dir, { withFileTypes: true })) { const p = path.join(dir, e.name); if (e.isDirectory()) files(p, out); else if (/\.(mjs|js)$/.test(e.name)) out.push(p); } return out; };

test('T-SEC-ARGV: no shell strings anywhere in src/ or bin/', () => {
  const bad = [];
  for (const f of [...files(path.join(STUDIO_ROOT, 'src')), ...fs.readdirSync(path.join(STUDIO_ROOT, 'bin')).map((b) => path.join(STUDIO_ROOT, 'bin', b))]) {
    const src = fs.readFileSync(f, 'utf8'); const rel = path.relative(STUDIO_ROOT, f);
    for (const m of src.matchAll(/import\s*\{([^}]*)\}\s*from\s*['"](node:)?child_process['"]/g)) for (const name of m[1].split(',').map((x) => x.trim().split(/\s+as\s+/)[0])) if (name === 'exec' || name === 'execSync') bad.push(`${rel}: imports ${name} (takes a shell string)`);
    if (/child_process['"]\)\.exec(Sync)?\b/.test(src) || /\bcp\.exec(Sync)?\(/.test(src)) bad.push(`${rel}: child_process exec`);
    if (/shell\s*:\s*true/.test(src)) bad.push(`${rel}: shell: true`);
    for (const m of src.matchAll(/\b(spawn|execFile|execFileSync|spawnSync)\(\s*([^,)]+),\s*([^,)]+)/g)) {
      const args = m[3].trim();
      if (!(args.startsWith('[') || /^(args|argv|\[|[a-zA-Z_]+Args)\b/.test(args) || /^[a-z][A-Za-z]*$/.test(args))) bad.push(`${rel}: ${m[0].slice(0, 60)} — argument list is not an array`);
    }
  }
  assert.deepEqual(bad, []);
});

test('NEGATIVE: the check catches a shell string', () => {
  const src = "import { spawn, execSync as run } from 'node:child_process'; run(`godot ${x}`);";
  const names = [...src.matchAll(/import\s*\{([^}]*)\}\s*from\s*['"](node:)?child_process['"]/g)].flatMap((m) => m[1].split(',').map((x) => x.trim().split(/\s+as\s+/)[0]));
  assert.ok(names.includes('execSync'));
});
