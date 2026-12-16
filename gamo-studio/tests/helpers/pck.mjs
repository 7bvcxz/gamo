// A minimal Godot pack writer for tests (the format src/workspace/pck.mjs reads: GDPC format 3, offsets relative to the
// file base) and a project.binary with String settings — enough to stand for an export in the build and release tests.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const pad4 = (n) => (n + 3) & ~3;
/** project.binary ("ECFG") holding String settings: { 'application/config/version': '0.2.3' }. */
export function projectBinary(settings) {
  const parts = [Buffer.from('ECFG'), u32(Object.keys(settings).length)];
  for (const [k, v] of Object.entries(settings)) {
    const kb = Buffer.from(k, 'utf8'); const vb = Buffer.from(String(v), 'utf8'); const val = Buffer.concat([u32(4), u32(vb.length), vb, Buffer.alloc(pad4(vb.length) - vb.length)]);
    parts.push(u32(kb.length), kb, u32(val.length), val);
  }
  return Buffer.concat(parts);
}
function u32(n) { const b = Buffer.alloc(4); b.writeUInt32LE(n); return b; }
function u64(n) { const b = Buffer.alloc(8); b.writeBigUInt64LE(BigInt(n)); return b; }
/** Write a pack of `entries` [{path, data}] to `file`. */
export function writePck(file, entries) {
  const header = 4 + 4 * 5 + 8 + 8 + 64; let off = 0; const blobs = []; const dir = [u32(entries.length)];
  for (const e of entries) {
    const data = Buffer.from(e.data); const p = Buffer.from(e.path, 'utf8'); const plen = pad4(p.length + 1);
    dir.push(u32(plen), Buffer.concat([p, Buffer.alloc(plen - p.length)]), u64(off), u64(data.length), crypto.createHash('md5').update(data).digest(), u32(0));
    blobs.push(data); off += data.length;
  }
  const body = Buffer.concat(blobs);
  const head = Buffer.concat([Buffer.from('GDPC'), u32(3), u32(4), u32(7), u32(0), u32(2), u64(header), u64(header + body.length), Buffer.alloc(64)]);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.concat([head, body, ...dir]));
}
