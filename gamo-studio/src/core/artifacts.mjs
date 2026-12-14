// Artifact descriptors (ADR-0004; envelope $defs/artifact): every file a command produces is
// returned as {id, kind, sha256, bytes, media_type, run, path[, tick, frame]} where `path` is
// relative to the run folder and `id` names the content (sha256), so a later read can verify it.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const MEDIA = { '.json': 'application/json', '.png': 'image/png', '.txt': 'text/plain', '.log': 'text/plain', '.html': 'text/html', '.jsonl': 'application/x-ndjson' };

export const mediaType = (file) => MEDIA[path.extname(file)] ?? 'application/octet-stream';

export function describeArtifact(file, { runDir, runId, kind, tick, frame } = {}) {
  const rel = path.relative(runDir, file);
  if (rel.startsWith('..') || path.isAbsolute(rel)) throw new Error(`artifact ${file} is outside its run ${runDir}`);
  const buf = fs.readFileSync(file);
  const sha256 = crypto.createHash('sha256').update(buf).digest('hex');
  return { id: `sha256:${sha256}`, kind, sha256, bytes: buf.length, media_type: MEDIA[path.extname(file)] ?? 'application/octet-stream', run: runId, path: rel.split(path.sep).join('/'),
    ...(tick !== undefined ? { tick } : {}), ...(frame !== undefined ? { frame } : {}) };
}

/** Re-read an artifact and check it is the bytes the descriptor names (write-once, T-ART-IMMUT). */
export function verifyArtifact(desc, runDir) {
  const p = path.join(runDir, desc.path);
  if (!fs.existsSync(p)) return { ok: false, reason: 'missing' };
  const sha = crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');
  return sha === desc.sha256 ? { ok: true } : { ok: false, reason: 'hash mismatch', sha256: sha };
}
