// A test-side PNG reader (8-bit RGB/RGBA, non-interlaced), written apart from Studio's own code so a
// test that checks pixels does not trust what it checks.
import fs from 'node:fs';
import zlib from 'node:zlib';
export function readPng(file) {
  const b = fs.readFileSync(file); let p = 8; let w; let h; let ct; const idat = [];
  while (p < b.length) { const len = b.readUInt32BE(p); const type = b.toString('ascii', p + 4, p + 8); const d = b.subarray(p + 8, p + 8 + len);
    if (type === 'IHDR') { w = d.readUInt32BE(0); h = d.readUInt32BE(4); ct = d[9]; }
    if (type === 'IDAT') idat.push(d); p += 12 + len; }
  const bpp = ct === 6 ? 4 : 3; const raw = zlib.inflateSync(Buffer.concat(idat)); const stride = w * bpp; const px = Buffer.alloc(w * h * 4); let prev = Buffer.alloc(stride);
  for (let y = 0; y < h; y++) { const f = raw[y * (stride + 1)]; const line = Buffer.from(raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1)));
    for (let x = 0; x < stride; x++) { const a = x >= bpp ? line[x - bpp] : 0; const up = prev[x]; const c = x >= bpp ? prev[x - bpp] : 0; let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += up; else if (f === 3) v += (a + up) >> 1; else if (f === 4) { const q = a + up - c; const pa = Math.abs(q - a); const pb = Math.abs(q - up); const pc = Math.abs(q - c); v += pa <= pb && pa <= pc ? a : pb <= pc ? up : c; }
      line[x] = v & 255; }
    for (let x = 0; x < w; x++) { const o = (y * w + x) * 4; px[o] = line[x * bpp]; px[o + 1] = line[x * bpp + 1]; px[o + 2] = line[x * bpp + 2]; px[o + 3] = bpp === 4 ? line[x * bpp + 3] : 255; }
    prev = line; }
  return { w, h, px };
}
/** Pixels a person would see differ (the three channels apart by more than `by` in all). */
export function clearlyApart(a, b, by = 24) {
  if (a.w !== b.w || a.h !== b.h) return a.w * a.h; let n = 0;
  for (let o = 0; o < a.px.length; o += 4) if (Math.abs(a.px[o] - b.px[o]) + Math.abs(a.px[o + 1] - b.px[o + 1]) + Math.abs(a.px[o + 2] - b.px[o + 2]) > by) n++;
  return n;
}
/** Pixels that differ between two images inside a box [x0, y0, x1, y1] (inclusive). */
export function diffIn(a, b, [x0, y0, x1, y1]) {
  let n = 0;
  for (let y = y0; y <= Math.min(y1, a.h - 1); y++) for (let x = x0; x <= Math.min(x1, a.w - 1); x++) { const o = (y * a.w + x) * 4; if (a.px[o] !== b.px[o] || a.px[o + 1] !== b.px[o + 1] || a.px[o + 2] !== b.px[o + 2]) n++; }
  return n;
}
