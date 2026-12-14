// artifact.* (Step 05): list and fetch the files a run produced, verified by hash on every read,
// bounded in size, and confined to the run folder (no traversal, no symlink escape, no swap
// between the check and the open — THREAT_MODEL T-03, T-21).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../../core/errors.mjs';
import { RUN_ID_RE } from '../../core/ids.mjs';
import { openConfined } from '../../core/confined.mjs';
import { describeArtifact } from '../../core/artifacts.mjs';
import { studioHome } from '../../workspace/home.mjs';

const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const RUN = { type: 'string', pattern: RUN_ID_RE.source };
const DESC = { type: 'object', required: ['id', 'sha256', 'bytes', 'path', 'run'], properties: { id: { type: 'string' }, kind: { type: 'string' }, sha256: { type: 'string' }, bytes: { type: 'integer', minimum: 0 }, media_type: { type: 'string' }, path: { type: 'string' }, run: { type: 'string' } } };

function runDir(run, home) {
  const dir = path.join(home, 'runs', run);
  if (!fs.existsSync(path.join(dir, 'manifest.json'))) throw new StudioError('E_SESSION', `no run ${run} in ${home}`, { run });
  return dir;
}

export function register(reg) {
  reg.register({ id: 'artifact.list', version: '1.0.0', capability: 'artifacts', summary: 'Every file under a run\'s artifacts folder with its size and SHA-256',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, errors: ['E_SESSION'], input: obj({ run: RUN }, ['run']),
    output: obj({ run: { type: 'string' }, artifacts: { type: 'array', items: DESC } }, ['run', 'artifacts']), examples: [{ input: { run: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['run'] },
  }, (inp, ctx) => {
    const dir = runDir(inp.run, ctx.home ?? studioHome()); const out = [];
    const walk = (d) => { for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory()) walk(p); else if (e.isFile()) out.push(describeArtifact(p, { runDir: dir, runId: inp.run, kind: path.basename(path.dirname(p)) })); } };
    const a = path.join(dir, 'artifacts'); if (fs.existsSync(a)) walk(a);
    return { run: inp.run, artifacts: out.sort((x, y) => x.path.localeCompare(y.path)) };
  });

  reg.register({ id: 'artifact.get', version: '1.0.0', capability: 'artifacts', summary: 'Fetch one artifact of a run, verified by SHA-256 (against an expected hash when given), bounded in size',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, errors: ['E_SESSION', 'E_PATH', 'E_CHECK_FAILED'],
    input: obj({ run: RUN, path: { type: 'string', minLength: 1, maxLength: 512 }, sha256: { type: 'string', pattern: '^[0-9a-f]{64}$' }, max_bytes: { type: 'integer', minimum: 0, maximum: 4194304 } }, ['run', 'path']),
    output: obj({ artifact: DESC, content_base64: { type: ['string', 'null'] }, too_large: { type: 'boolean' }, local_path: { type: 'string' } }, ['artifact', 'content_base64', 'too_large', 'local_path']),
    examples: [{ input: { run: 'session-20261214T000000000Z-abcdef', path: 'artifacts/frames/frame-1.png' } }],
  }, (inp, ctx) => {
    const dir = runDir(inp.run, ctx.home ?? studioHome()); const { fd, size, target } = openConfined(dir, inp.path);
    try {
      const buf = Buffer.alloc(size); let off = 0; while (off < size) { const n = fs.readSync(fd, buf, off, size - off, off); if (!n) break; off += n; }
      const sha = crypto.createHash('sha256').update(buf).digest('hex');
      const artifact = { ...describeArtifact(target, { runDir: dir, runId: inp.run, kind: path.basename(path.dirname(target)) }), sha256: sha, id: `sha256:${sha}`, bytes: size };
      if (inp.sha256 && inp.sha256 !== sha) throw new StudioError('E_CHECK_FAILED', `artifact ${inp.path} does not have the expected SHA-256`, { expected: inp.sha256, actual: sha });
      const max = inp.max_bytes ?? 262144;
      return { artifact, content_base64: size <= max ? buf.toString('base64') : null, too_large: size > max, local_path: target };
    } finally { fs.closeSync(fd); }
  });
}
