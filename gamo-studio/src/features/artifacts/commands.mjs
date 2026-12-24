// artifact.* (Step 05): list and fetch the files a run produced, verified by hash on every read,
// bounded in size, and confined to the run folder (no traversal, no symlink escape, no swap
// between the check and the open — THREAT_MODEL T-03, T-21).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../../core/errors.mjs';
import { RUN_ID_RE } from '../../core/ids.mjs';
import { openConfined } from '../../core/confined.mjs';
import { describeArtifact, mediaType } from '../../core/artifacts.mjs';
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
    output: obj({ artifact: DESC, content_base64: { type: ['string', 'null'] }, too_large: { type: 'boolean' }, local_path: { type: 'string' }, verified_by: { enum: ['caller', 'manifest', null], description: 'the hash the file was checked against: the caller\'s, or the one its capture recorded (Step 14 review L1); null when neither exists' } }, ['artifact', 'content_base64', 'too_large', 'local_path']),
    examples: [{ input: { run: 'session-20261214T000000000Z-abcdef', path: 'artifacts/frames/frame-1.png' } }],
  }, (inp, ctx) => {
    // only the run's artifacts/ folder is served; read through ONE file descriptor (no second open by
    // path), hashed in chunks, content only up to max_bytes; hard links are refused (Step 05 review)
    const dir = runDir(inp.run, ctx.home ?? studioHome());
    const rel = path.posix.normalize(String(inp.path));   // where it leads, not how it begins: artifacts/../session.json was served (AUDIT M2)
    if (!rel.startsWith('artifacts/') || rel.includes('\\')) throw new StudioError('E_PATH', `only files under artifacts/ are served (got ${inp.path})`, { path: inp.path });
    const { fd, size, target } = openConfined(path.join(dir, 'artifacts'), rel.slice('artifacts/'.length));   // confined to artifacts/, by where a link leads too
    try {
      const st = fs.fstatSync(fd);
      if (st.nlink > 1) throw new StudioError('E_PATH', `${rel} has ${st.nlink} hard links; artifacts are single files`, { path: rel });
      const max = inp.max_bytes ?? 262144; const h = crypto.createHash('sha256'); const chunk = Buffer.alloc(1 << 20);
      let off = 0; const keep = size <= max ? Buffer.alloc(size) : null;
      while (off < size) { const n = fs.readSync(fd, chunk, 0, Math.min(chunk.length, size - off), off); if (!n) break; h.update(chunk.subarray(0, n)); if (keep) chunk.copy(keep, off, 0, n); off += n; }
      const sha = h.digest('hex');
      if (inp.sha256 && inp.sha256 !== sha) throw new StudioError('E_CHECK_FAILED', `artifact ${rel} does not have the expected SHA-256`, { expected: inp.sha256, actual: sha });
      // without a hash from the caller, the hash the capture recorded is the check (Step 14 review L1): a frame set's or
      // a screenshot's manifest beside the file lists it; a file a manifest lists with another hash is refused
      let verifiedBy = inp.sha256 ? 'caller' : null;
      if (!inp.sha256) {
        for (const m of [path.join(path.dirname(target), 'manifest.json'), path.join(path.dirname(target), `${path.basename(target, path.extname(target))}.json`)]) {
          if (!fs.existsSync(m) || path.resolve(m) === path.resolve(target)) continue;
          let doc; try { doc = JSON.parse(fs.readFileSync(m, 'utf8')); } catch { continue; }
          const listed = [...(doc.frames ?? []), ...(doc.artifacts ?? []), doc].find((e) => e && typeof e === 'object' && e.path === rel && typeof e.sha256 === 'string');
          if (!listed) continue;
          if (listed.sha256 !== sha) throw new StudioError('E_CHECK_FAILED', `artifact ${rel} changed after it was captured (its manifest records ${listed.sha256})`, { expected: listed.sha256, actual: sha, manifest: path.relative(dir, m) });
          verifiedBy = 'manifest'; break;
        }
      }
      const artifact = { id: `sha256:${sha}`, kind: path.basename(path.dirname(target)), sha256: sha, bytes: off, media_type: mediaType(target), run: inp.run, path: rel };
      return { artifact, content_base64: keep ? keep.toString('base64') : null, too_large: !keep, local_path: target, verified_by: verifiedBy };
    } finally { fs.closeSync(fd); }
  });
}
