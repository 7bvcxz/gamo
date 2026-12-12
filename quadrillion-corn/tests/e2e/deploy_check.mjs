// Deploy test: the stable index.html names a content-addressed pack, and that exact pack (and version.json's pack, and
// the shared engine files the game page needs) is actually served with the size index.html declares.
//   BASE=https://7bvcxz.github.io/gamo/quadrillion-corn/ node tests/e2e/deploy_check.mjs [expectedPackSubstring]
import { BASE } from './lib.mjs';
const base = BASE.endsWith('/') ? BASE : BASE + '/';
const expect = process.argv[2] || '';
const res = []; const ok = (c, w, d = '') => { res.push(c); console.log((c ? 'ok    ' : 'FAIL  ') + w + (d ? '  ' + d : '')); };
const get = async (u, opts) => { const r = await fetch(u, { cache: 'no-store', ...opts }); return r; };
const idx = await (await get(base + 'index.html')).text();
const pack = /"pack",\s*"(game-[0-9a-f]+\.pck)"/.exec(idx)?.[1]; const size = Number(/"size",\s*"(\d+)"/.exec(idx)?.[1]);
ok(!!pack, 'index.html names a content-addressed pack', pack);
if (pack) {
  const r = await get(base + pack, { method: 'HEAD' });
  ok(r.status === 200, 'that exact pack is served (200)', `${r.status}`);
  const buf = r.status === 200 ? Buffer.from(await (await get(base + pack)).arrayBuffer()) : Buffer.alloc(0);
  ok(buf.length === size, 'its size matches what index.html declares', `${buf.length} vs ${size}`);
  if (expect) ok(pack.includes(expect), `it is the expected build (${expect})`, pack);
  const v = await (await get(base + 'version.json')).json();
  const rv = await get(base + v.pack, { method: 'HEAD' });
  ok(rv.status === 200, "version.json's pack is served too (the runner's fallback)", `${v.pack} ${rv.status}`);
  ok(v.pack === pack, 'version.json and index.html agree', `${v.pack} / ${pack}`);
  const page = pack.replace('.pck', '.html');
  const ph = await get(base + page);
  ok(ph.status === 200, 'the game page is served', page);
  const html = await ph.text(); const eng = /\.\.\/engine\/(engine-[0-9a-f]+)/.exec(html)?.[1];
  if (eng) for (const ext of ['js', 'wasm']) { const er = await get(new URL(`../engine/${eng}.${ext}`, base), { method: 'HEAD' }); ok(er.status === 200, `shared engine .${ext} is served`, `${er.status}`); }
}
process.exit(res.every(Boolean) ? 0 : 1);
