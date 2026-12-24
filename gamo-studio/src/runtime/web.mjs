// Web runtime basics (Step 03): a private loopback static server and a browser launched from
// Studio's pinned Playwright, in a fresh context, with off-machine requests aborted. The browser
// process gets Studio's own environment, never a game's private XDG homes (SPIKES S2a lesson).
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { acquireHeavy } from '../workspace/lease.mjs';

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json' };

export async function serveDir(root) {
  const base = fs.realpathSync(root);
  const srv = http.createServer((req, res) => {
    let p; try { p = decodeURIComponent(new URL(req.url, 'http://x').pathname); } catch { res.writeHead(400).end(); return; }   // malformed escape: 400, never a crash (F-L2)
    let f = path.join(base, p);
    const rel = path.relative(base, f);
    if (rel.split(path.sep)[0] === '..' || path.isAbsolute(rel)) { res.writeHead(403).end(); return; }   // segment containment, not a string prefix (F-L2)
    if (fs.existsSync(f) && fs.statSync(f).isDirectory()) f = path.join(f, 'index.html');
    if (!fs.existsSync(f)) { res.writeHead(404).end(); return; }
    res.writeHead(200, { 'content-type': MIME[path.extname(f)] || 'application/octet-stream', 'cache-control': 'no-store', 'content-length': fs.statSync(f).size });
    if (req.method === 'HEAD') { res.end(); return; }
    fs.createReadStream(f).pipe(res);
  });
  await new Promise((ok) => srv.listen(0, '127.0.0.1', ok));
  return { url: `http://127.0.0.1:${srv.address().port}/`, close: () => new Promise((ok) => srv.close(ok)) };
}

export async function openPage(url, { viewport = { width: 640, height: 360 } } = {}) {
  const release = await acquireHeavy('browser');          // a browser is a heavy job until it is closed (F-L8)
  let browser;
  try { const { chromium } = await import('playwright');     // only when a browser is wanted: it is a fifth of a second for every other command (Step 32)
    browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] }); } catch (e) { release(); throw e; }
  const ctx = await browser.newContext({ viewport });
  const page = await ctx.newPage();
  const record = { console_errors: [], page_errors: [], external: [], engine: null };
  page.on('console', (m) => { if (m.type() === 'error') record.console_errors.push(m.text()); const b = /Godot Engine v(\S+)/.exec(m.text()); if (b) record.engine = b[1]; });
  page.on('pageerror', (e) => record.page_errors.push(String(e.message)));
  await page.route('**/*', (r) => (new URL(r.request().url()).hostname === '127.0.0.1' ? r.continue() : (record.external.push(r.request().url()), r.abort())));
  await page.goto(url);
  return { browser, page, record, close: async () => { try { await browser.close(); } finally { release(); } } };
}

/** Distinct colours in a PNG buffer, counted in the page itself (no image library needed). */
export async function distinctColours(page, png) {
  return page.evaluate(async (b64) => {
    const img = new Image(); img.src = 'data:image/png;base64,' + b64; await img.decode();
    const c = document.createElement('canvas'); c.width = img.width; c.height = img.height;
    const g = c.getContext('2d'); g.drawImage(img, 0, 0); const d = g.getImageData(0, 0, c.width, c.height).data; const s = new Set();
    for (let i = 0; i < d.length; i += 28) s.add(((d[i] >> 3) << 10) | ((d[i + 1] >> 3) << 5) | (d[i + 2] >> 3));
    return s.size;
  }, png.toString('base64'));
}
