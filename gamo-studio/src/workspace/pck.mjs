// Godot PCK reading (moved from runtime/pck.mjs in the Step 26 corrections so that the build feature can read a pack and
// its project settings; runtime/pck.mjs re-exports it). Format (Godot 4.4+, pack format 3/4): "GDPC", format, engine
// major/minor/patch, flags, file base (u64), directory offset (u64), 16 reserved u32; at the directory: count, then per
// file: path length, path (zero-padded), offset (u64), size (u64), md5 (16 bytes), flags (u32). Flag bit 1 (value 2) =
// offsets relative to the file base.
import fs from 'node:fs';

export function readPck(file) {
  const b = fs.readFileSync(file);
  if (b.toString('latin1', 0, 4) !== 'GDPC') throw new Error(`${file} is not a Godot pack`);
  const format = b.readUInt32LE(4); const version = [b.readUInt32LE(8), b.readUInt32LE(12), b.readUInt32LE(16)];
  if (format < 3) throw new Error(`pack format ${format} is not supported (Godot 4.4+ packs only)`);
  const flags = b.readUInt32LE(20); const fileBase = Number(b.readBigUInt64LE(24)); let off = Number(b.readBigUInt64LE(32));
  const n = b.readUInt32LE(off); off += 4; const entries = [];
  for (let i = 0; i < n; i++) {
    const len = b.readUInt32LE(off); off += 4; const path = b.toString('utf8', off, off + len).replace(/\0+$/, ''); off += len;
    const o = Number(b.readBigUInt64LE(off)); const size = Number(b.readBigUInt64LE(off + 8)); const md5 = b.toString('hex', off + 16, off + 32); const f = b.readUInt32LE(off + 32); off += 36;
    entries.push({ path, offset: (flags & 2 ? fileBase : 0) + o, size, md5, flags: f });
  }
  const data = (p) => { const e = entries.find((x) => x.path === p); return e ? b.subarray(e.offset, e.offset + e.size) : null; };
  return { format, version: version.join('.'), entries, data };
}

/** project.binary ("ECFG"): key -> raw variant bytes (enough to compare settings exactly). */
export function projectSettings(buf) {
  if (buf.toString('latin1', 0, 4) !== 'ECFG') throw new Error('not a project.binary');
  const n = buf.readUInt32LE(4); let off = 8; const out = new Map();
  for (let i = 0; i < n; i++) { const kl = buf.readUInt32LE(off); off += 4; const k = buf.toString('utf8', off, off + kl); off += kl; const vl = buf.readUInt32LE(off); off += 4; out.set(k, buf.subarray(off, off + vl).toString('hex')); off += vl; }
  return out;
}

/** A project setting's value when it is a String variant (Godot 4: type 4, length, UTF-8 bytes); else null. */
export function settingString(hex) {
  if (!hex) return null; const b = Buffer.from(hex, 'hex'); if (b.length < 8 || b.readUInt32LE(0) !== 4) return null;
  const n = b.readUInt32LE(4); return b.length >= 8 + n ? b.toString('utf8', 8, 8 + n) : null;
}
/** application/config/version of a pack (its project.binary), or null when it has none. */
export function packVersion(file) {
  const p = readPck(file); const bin = p.data('project.binary'); if (!bin) return null;
  return settingString(projectSettings(bin).get('application/config/version'));
}
