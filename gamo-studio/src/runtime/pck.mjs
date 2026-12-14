// Godot PCK reading and the QA-vs-release pack comparison (T-WEB-PACKDIFF; ADR-0003, re-review N-9).
// Format (Godot 4.4+, pack format 3/4): "GDPC", format, engine major/minor/patch, flags, file base
// (u64), directory offset (u64), 16 reserved u32; at the directory: count, then per file: path
// length, path (zero-padded), offset (u64), size (u64), md5 (16 bytes), flags (u32). Flag bit 1
// (value 2) = offsets relative to the file base.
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

/** .godot/uid_cache.bin: path -> uid. */
export function uidCache(buf) {
  const n = buf.readUInt32LE(0); let off = 4; const out = new Map();
  for (let i = 0; i < n; i++) { const id = buf.readBigInt64LE(off); off += 8; const l = buf.readUInt32LE(off); off += 4; out.set(buf.toString('utf8', off, off + l), id.toString()); off += l; }
  return out;
}

/** The global class cache with the GamoStudioRunner entry removed, normalised for comparison. */
function classCacheWithout(text, cls) {
  const t = text.replace(/\r/g, '');
  const entries = t.match(/\{[^{}]*\}/g) ?? [];
  return { text: entries.filter((e) => !e.includes(`&"${cls}"`)).join('\n'), had: entries.some((e) => e.includes(`&"${cls}"`)) };
}

/**
 * QA pack vs release pack from the same session copy: they may differ only under res://studio/,
 * by run/main_loop_type in project.binary, by one GamoStudioRunner entry in the class cache and by
 * res://studio/ uids — compared semantically, never byte for byte. Returns {ok, problems, allowed}.
 */
export function packDiff(qaFile, releaseFile) {
  const qa = readPck(qaFile); const rel = readPck(releaseFile); const problems = []; const allowed = [];
  const q = new Map(qa.entries.map((e) => [e.path, e])); const r = new Map(rel.entries.map((e) => [e.path, e]));
  for (const p of q.keys()) if (!r.has(p)) (p.startsWith('studio/') ? allowed : problems).push(`only in the QA pack: ${p}`);
  for (const p of r.keys()) if (!q.has(p)) problems.push(`only in the release pack: ${p}`);
  for (const [p, e] of q) {
    const o = r.get(p); if (!o || o.md5 === e.md5) continue;
    if (p === 'project.binary') {
      const a = projectSettings(qa.data(p)); const b = projectSettings(rel.data(p));
      const keys = new Set([...a.keys(), ...b.keys()]); const diff = [...keys].filter((k) => a.get(k) !== b.get(k));
      if (diff.length === 1 && diff[0] === 'application/run/main_loop_type') allowed.push('project.binary: run/main_loop_type'); else problems.push(`project.binary differs in ${diff.join(', ')}`);
    } else if (p === '.godot/global_script_class_cache.cfg') {
      const a = classCacheWithout(qa.data(p).toString('utf8'), 'GamoStudioRunner'); const b = classCacheWithout(rel.data(p).toString('utf8'), 'GamoStudioRunner');
      if (a.had && !b.had && a.text === b.text) allowed.push('class cache: + GamoStudioRunner'); else problems.push('the global class cache differs beyond the GamoStudioRunner entry');
    } else if (p === '.godot/uid_cache.bin') {
      const a = uidCache(qa.data(p)); const b = uidCache(rel.data(p));
      const strip = (m) => JSON.stringify([...m].filter(([k]) => !k.startsWith('res://studio/')).sort());
      if (strip(a) === strip(b)) allowed.push('uid cache: + res://studio/ entries'); else problems.push('the uid cache differs beyond res://studio/ entries');
    } else problems.push(`differs: ${p}`);
  }
  return { ok: problems.length === 0, problems, allowed, qa: { files: qa.entries.length }, release: { files: rel.entries.length } };
}
