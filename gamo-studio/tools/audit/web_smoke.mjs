// GAMO Studio Step 00 -- read-only browser smoke of the Web builds committed under docs/.
//
//   PLAYWRIGHT_DIR=<dir holding node_modules/playwright> \
//     node web_smoke.mjs <docs-root> <out-dir> [--deadline-ms N] [name ...]
//
// Which folders: with no names, every docs/<name>/ whose version.json names a `pack` (that is
// what a Godot build is; site pages such as docs/doc or docs/404 have none and are skipped).
//
// Per build it serves docs/ from a private loopback port, opens the page in headless Chromium
// and records: when the ENGINE started (Godot prints its version banner to the console -- a
// canvas and a colourful loading screen exist long before that: AGENTS.md 2026-08-08, and the
// first version of this tool made exactly that mistake), whether the page is more than a flat
// colour 1.5 s after that, console and page errors, failed requests, the bytes of the
// distinct files fetched, and every request that tried to leave the machine (aborted, so the
// result describes THIS checkout's build, not the public one). Failed same-origin requests are
// recorded, not judged: the runner's HEAD probe of the pack shows up as ERR_ABORTED here.
//
// Verdict per build -- ALL of: engine banner seen; non-flat page afterwards; no console error;
// no page error; no off-machine request. The process exits 1 if any build fails.
// What the verdict does NOT prove: that the frame is the game's own scene rather than the
// engine's boot splash. A scene that fails to load logs an engine ERROR to the console, which
// fails the run; a scene that loads and draws something wrong does not. contact.jpg is the
// evidence a reviewer looks at. web_smoke_selftest.sh proves the verdict can fail (see README).
// It injects nothing, sends no input and writes only under <out-dir>.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';

import os from 'node:os';
const argv = process.argv.slice(2);
let deadlineMs = 90000;
const di = argv.indexOf('--deadline-ms');
if (di >= 0) { deadlineMs = Number(argv[di + 1]); argv.splice(di, 2); }
const [docsRoot, outDir, ...only] = argv;
if (!docsRoot || !outDir || !(deadlineMs > 0)) { console.error('usage: web_smoke.mjs <docs-root> <out-dir> [--deadline-ms N] [name ...]'); process.exit(2); }
const pwDir = process.env.PLAYWRIGHT_DIR;
if (!pwDir) { console.error('PLAYWRIGHT_DIR is required (a folder with node_modules/playwright)'); process.exit(2); }
const pwRequire = createRequire(path.join(pwDir, 'x.js'));
const { chromium } = pwRequire('playwright');
const pwVersion = pwRequire('playwright/package.json').version;
fs.mkdirSync(outDir, { recursive: true });

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml',
  '.css': 'text/css', '.ico': 'image/x-icon', '.webp': 'image/webp', '.ogg': 'audio/ogg', '.txt': 'text/plain' };
const root = path.resolve(docsRoot);
const server = http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  let file = path.join(root, p);
  if (!file.startsWith(root)) { res.writeHead(403).end(); return; }
  if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, 'index.html');
  if (!fs.existsSync(file)) { res.writeHead(404).end('not found'); return; }
  res.writeHead(200, { 'content-type': MIME[path.extname(file)] || 'application/octet-stream', 'cache-control': 'no-store',
    'content-length': fs.statSync(file).size });
  if (req.method === 'HEAD') { res.end(); return; }   // the runner probes the pack with HEAD; no body for it (the browser still reports the probe as ERR_ABORTED in this harness)
  fs.createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const port = server.address().port;

const isBuild = (n) => { try { return !!JSON.parse(fs.readFileSync(path.join(root, n, 'version.json'), 'utf8')).pack && fs.existsSync(path.join(root, n, 'index.html')); } catch { return false; } };
const names = (only.length ? only : fs.readdirSync(root).filter(isBuild)).sort();
if (!names.length) { console.error('web_smoke.mjs: no Godot build found under ' + root); process.exit(2); }
const loadStart = os.loadavg();
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const probe = await (await browser.newContext()).newPage();   // decodes screenshots; never visits a game

// Distinct colours (5 bits per channel) over the whole screenshot, counted in a 2D canvas.
async function colours(png) {
  return probe.evaluate(async (b64) => {
    const img = new Image(); img.src = 'data:image/png;base64,' + b64; await img.decode();
    const c = document.createElement('canvas'); c.width = img.width; c.height = img.height;
    const g = c.getContext('2d'); g.drawImage(img, 0, 0);
    const d = g.getImageData(0, 0, c.width, c.height).data; const seen = new Set();
    for (let i = 0; i < d.length; i += 4 * 7) seen.add(((d[i] >> 3) << 10) | ((d[i + 1] >> 3) << 5) | (d[i + 2] >> 3));
    return seen.size;
  }, png.toString('base64'));
}

const results = [];
for (const name of names) {
  const r = { name, url: `http://127.0.0.1:${port}/${name}/`, ok: false, why: [], canvas: false, engine: null, painted: false, colours: 0, ms_to_canvas: null,
    ms_to_engine: null, ms_to_paint: null, bytes_transferred: 0,
    console_errors: [], page_errors: [], failed_requests: [], external_requests: [], bytes: 0, requests: 0, final_url: null, frames_differ: null };
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  await page.route('**/*', (route) => {
    const u = new URL(route.request().url());
    if (u.hostname === '127.0.0.1' || u.protocol === 'data:' || u.protocol === 'blob:') return route.continue();
    r.external_requests.push(u.origin + u.pathname); return route.abort();
  });
  let t0 = Date.now();
  page.on('console', (m) => {
    if (m.type() === 'error') r.console_errors.push(m.text().slice(0, 300));
    const banner = /Godot Engine v(\S+)/.exec(m.text());
    if (banner && r.ms_to_engine === null) { r.engine = banner[1]; r.ms_to_engine = Date.now() - t0; }
  });
  page.on('pageerror', (e) => r.page_errors.push(String(e.message).slice(0, 300)));
  page.on('requestfailed', (q) => { if (new URL(q.url()).hostname === '127.0.0.1') r.failed_requests.push(q.method() + ' ' + q.url().replace(/^http:\/\/127\.0\.0\.1:\d+/, '') + ' ' + (q.failure()?.errorText || '')); });
  // Two byte figures. bytes_files: the size of every DISTINCT file the page fetched with GET
  // (Content-Length of each 200 response, once per URL) -- deterministic, the cold-load payload.
  // bytes_transferred: bodies of requests the browser reports as finished -- a lower bound,
  // because the browser sometimes reports the pack request as aborted although the game starts
  // (seen in this harness; the cause was not established). A HEAD probe counts in neither.
  // (The first version summed Content-Length of every response and counted the pack twice.)
  const fileSizes = new Map();
  page.on('response', (s) => { const h = s.headers()['content-length']; if (s.request().method() === 'GET' && s.status() === 200 && h) fileSizes.set(s.url(), Number(h)); });
  const pendingSizes = [];
  page.on('requestfinished', (q) => { r.requests++; pendingSizes.push(q.sizes().then((z) => { r.bytes_transferred += z.responseBodySize; }).catch(() => {})); });
  t0 = Date.now();
  try {
    await page.goto(r.url, { waitUntil: 'domcontentloaded', timeout: 30000 });
    const deadline = t0 + deadlineMs;
    while (Date.now() < deadline) {
      if (!r.canvas && await page.locator('canvas').count().catch(() => 0)) { r.canvas = true; r.ms_to_canvas = Date.now() - t0; }
      if (r.canvas && r.ms_to_engine !== null) {   // pixels count only once the engine itself has started
        const n = await colours(await page.screenshot());
        if (n > 8) { r.painted = true; r.colours = n; r.ms_to_paint = Date.now() - t0; break; }
        r.colours = Math.max(r.colours, n);
      }
      await sleep(500);
    }
    if (r.painted) {
      await sleep(1500);
      const a = await page.screenshot({ path: path.join(outDir, `${name}.png`) });
      await sleep(700);
      const b = await page.screenshot();
      r.frames_differ = !a.equals(b);        // informational: a title screen may legitimately stand still
      r.colours = await colours(a);
      r.painted = r.colours > 8;             // the judged frame is this later one, not the first non-flat one
    } else {
      await page.screenshot({ path: path.join(outDir, `${name}.FAILED.png`) }).catch(() => {});
    }
    r.final_url = page.url().replace(/^http:\/\/127\.0\.0\.1:\d+/, '');
  } catch (e) { r.page_errors.push('harness: ' + String(e.message).slice(0, 300)); }
  r.external_requests = [...new Set(r.external_requests)];
  await Promise.all(pendingSizes);
  delete r.bytes;
  r.bytes_files = [...fileSizes.values()].reduce((a, b) => a + b, 0);
  r.files = fileSizes.size;
  if (r.ms_to_engine === null) r.why.push('engine never started');
  else if (!r.painted) r.why.push('page stayed flat after the engine started');
  if (r.console_errors.length) r.why.push(`${r.console_errors.length} console error(s)`);
  if (r.page_errors.length) r.why.push(`${r.page_errors.length} page error(s)`);
  if (r.external_requests.length) r.why.push(`${r.external_requests.length} off-machine request(s)`);
  r.ok = r.why.length === 0;
  await ctx.close();
  results.push(r);
  console.log(`${r.ok ? 'ok  ' : 'FAIL'}  ${name.padEnd(24)} engine ${r.ms_to_engine ?? '-'} ms  paint ${r.ms_to_paint ?? '-'} ms  colours ${r.colours}  files ${r.files} = ${r.bytes_files} B  console ${r.console_errors.length}  pageerr ${r.page_errors.length}  external ${r.external_requests.length}${r.ok ? '' : '  <- ' + r.why.join('; ')}`);
}
// One reviewable picture of all builds (the full-size PNGs stay in <out-dir>).
{
  const cells = results.filter((x) => x.painted).map((x) => `<figure><img src="data:image/png;base64,${fs.readFileSync(path.join(outDir, x.name + '.png')).toString('base64')}"><figcaption>${x.name} &middot; engine ${x.ms_to_engine} ms</figcaption></figure>`).join('');
  await probe.setViewportSize({ width: 1300, height: 800 });
  await probe.setContent(`<style>body{margin:0;background:#111;font:13px sans-serif;color:#ddd;display:grid;grid-template-columns:repeat(4,1fr);gap:6px;padding:6px}figure{margin:0}img{width:100%;display:block}figcaption{padding:2px 0 4px}</style>${cells}`);
  await probe.screenshot({ path: path.join(outDir, 'contact.jpg'), type: 'jpeg', quality: 72, fullPage: true });
}
fs.writeFileSync(path.join(outDir, 'web_smoke.json'), JSON.stringify({ date: new Date().toISOString(), docsRoot: root,
  command: ['node', 'web_smoke.mjs', ...process.argv.slice(2)], names, viewport: '1280x720@1', deadline_ms: deadlineMs,
  browser: browser.version(), playwright: pwVersion, playwright_dir: pwDir, node: process.version,
  loadavg_start: loadStart, loadavg_end: os.loadavg(), free_mem_mb: Math.round(os.freemem() / 1048576),
  verdict: results.every((x) => x.ok) ? 'PASS' : 'FAIL', results }, null, 1));
await browser.close(); server.close();
process.exit(results.every((x) => x.ok) ? 0 : 1);
