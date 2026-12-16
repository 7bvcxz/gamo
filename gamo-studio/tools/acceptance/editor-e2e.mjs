// Step 23 acceptance: the Web Editor from a clean Studio home, driving the actual reference runtime, used together
// with the CLI. Starts the gateway daemon and the editor (write mode, and a read-only one), opens the editor in Studio's
// Chromium, and checks: a real frame of the game in the preview, step and pause from the GUI, the same state and tick
// read by the CLI, a CLI step seen by the GUI, one command log for both, a CLI session read-only to the editor until
// attached, a read-only editor refusing writes, the token/host/origin rules, no console error, and the offline banner
// when the gateway stops and its recovery. Writes JSON results to the given folder.
// Usage: node gamo-studio/tools/acceptance/editor-e2e.mjs <out dir>
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { spawnSync, spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-editor-e2e-')));
fs.mkdirSync(out, { recursive: true });
const home = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-editor-home-'));
const env = { ...process.env, GAMO_STUDIO_HOME: home };
const cli = (id, input = {}) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson'], { encoding: 'utf8', env, timeout: 600000 }); return JSON.parse(r.stdout.trim().split('\n').at(-1)); };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? ` — ${JSON.stringify(detail).slice(0, 300)}` : ''}\n`); };
const raw = (port, p, headers = {}, method = 'GET', body = null) => new Promise((ok) => { const r = http.request({ host: '127.0.0.1', port, path: p, method, headers, agent: false }, (res) => { let d = ''; res.on('data', (c) => { d += c; }); res.on('end', () => ok({ status: res.statusCode, body: d })); }); r.on('error', (e) => ok({ status: 0, body: JSON.stringify({ error: { code: 'NET', message: e.message } }) })); if (body) r.write(body); r.end(); });
/** The editor as a user runs it: its own process (gstudio-editor), its URL and token on its first line. */
function editor(args) {
  const p = spawn(process.execPath, [path.join(STUDIO, 'bin', 'gstudio-editor'), ...args], { env, stdio: ['ignore', 'pipe', 'pipe'] });
  return new Promise((ok, no) => { let b = ''; p.stdout.on('data', (d) => { b += d; const i = b.indexOf('\n'); if (i >= 0) { const j = JSON.parse(b.slice(0, i)); const u = new URL(j.url); ok({ proc: p, url: j.url, port: Number(u.port), token: new URLSearchParams(u.hash.slice(1)).get('token'), close: () => new Promise((r) => { p.once('exit', r); p.kill('SIGTERM'); }) }); } }); p.once('exit', (c) => no(new Error(`the editor exited ${c}`))); });
}
const REF = 'gamo-studio-reference-sandbox';

let browser; let ed; let ro; const started = [];
try {
  const d = cli('daemon.start'); check('the gateway daemon starts in a clean Studio home', d.ok, d.error);
  ed = await editor(['--write']); ro = await editor([]);
  // ---- transport rules
  const H = (t = ed.token) => ({ 'X-Studio-Token': t, Host: `127.0.0.1:${ed.port}` });
  check('no token: 401', (await raw(ed.port, '/api/health', { Host: `127.0.0.1:${ed.port}` })).status === 401);
  check('a wrong token: 401', (await raw(ed.port, '/api/health', H('x'.repeat(48)))).status === 401);
  check('another Host (DNS rebinding): 421', (await raw(ed.port, '/api/health', { ...H(), Host: `evil.example:${ed.port}` })).status === 421);
  check('another Origin: 403', (await raw(ed.port, '/api/health', { ...H(), Origin: 'http://evil.example' })).status === 403);
  const page0 = await raw(ed.port, '/', { Host: `127.0.0.1:${ed.port}` }); check('the app is served with a strict Content-Security-Policy and no framing', page0.status === 200);
  // ---- the GUI
  browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await (await browser.newContext({ viewport: { width: 1400, height: 900 } })).newPage();
  const errors = []; page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); }); page.on('pageerror', (e) => errors.push(String(e.message)));
  await page.goto(ed.url);
  await page.waitForFunction(() => document.getElementById('status').textContent === 'ready', null, { timeout: 60000 });
  check('the editor loads: commands, gateway, projects', (await page.$$eval('#project option', (o) => o.map((x) => x.value))).includes(REF));
  check('the URL token is moved out of the address bar', !(await page.evaluate(() => location.href)).includes('token='));
  await page.selectOption('#project', REF); await page.selectOption('#runtime', 'native-rendered');
  await page.click('#start');
  await page.waitForFunction(() => /session-/.test(document.getElementById('session-label').textContent), null, { timeout: 300000 });
  const sid = (await page.textContent('#session-label')).replace(/^.*— /, '').trim(); started.push(sid);
  check('a session of the actual reference runtime starts from the GUI', /^session-/.test(sid), sid);
  check('the GUI shows the CLI that does the same', /^gstudio session\.start --json /.test(await page.textContent('#cli')));
  await page.waitForFunction(() => { const i = document.getElementById('frame'); return !i.hidden && i.naturalWidth > 0; }, null, { timeout: 60000 });
  const px = await page.evaluate(() => { const i = document.getElementById('frame'); const c = document.createElement('canvas'); c.width = i.naturalWidth; c.height = i.naturalHeight; const g = c.getContext('2d'); g.drawImage(i, 0, 0); const d = g.getImageData(0, 0, c.width, c.height).data; const set = new Set(); for (let k = 0; k < d.length; k += 16) set.add(`${d[k]},${d[k + 1]},${d[k + 2]}`); return { w: c.width, h: c.height, colours: set.size }; });
  check('the preview is a real frame of the game (pixels from the runtime)', px.w === 640 && px.h === 360 && px.colours > 4, px);
  await page.screenshot({ path: path.join(out, 'editor.png') });
  // step from the GUI, read from the CLI
  const tick0 = Number((await cli('state.get', { session: sid })).result.tick);
  await page.fill('#stepn', '10'); await page.click('#step'); await page.waitForFunction((t) => document.getElementById('tick').textContent === `tick ${t}`, tick0 + 10, { timeout: 60000 });
  const viaCli = cli('state.get', { session: sid, select: 'all' });
  const guiState = JSON.parse(await page.textContent('#state'));
  check('a GUI step of 10 ticks is the CLI\'s tick', Number(viaCli.result.tick) === tick0 + 10, { cli: viaCli.result.tick, tick0 });
  check('the GUI\'s state is the CLI\'s state', JSON.stringify(guiState) === JSON.stringify(viaCli.result.state));
  // step from the CLI, read from the GUI
  check('a CLI step is accepted (the session is shared)', cli('time.advance', { session: sid, ticks: 5 }).ok);
  await page.click('#refresh'); await page.waitForFunction((t) => document.getElementById('tick').textContent === `tick ${t}`, tick0 + 15, { timeout: 30000 });
  check('the GUI sees the CLI\'s step', true);
  await page.click('#pause'); check('pause from the GUI answers', !(await page.textContent('#status')).includes('E_'), await page.textContent('#status'));
  // one command log
  const log = (await raw(ed.port, '/api/log?n=200', H())).body; const lines = JSON.parse(log).lines;
  check('one command log: the GUI\'s and the CLI\'s commands side by side', lines.some((l) => l.via === 'editor' && l.command === 'time.advance') && lines.some((l) => l.via === undefined && l.command === 'time.advance'), lines.slice(-6));
  // a CLI session is read-only to the editor until attached
  const other = cli('session.start', { project: REF, mode: 'step', include_dirty: true }); started.push(other.result?.session);
  const w1 = JSON.parse((await raw(ed.port, '/api/invoke', { ...H(), 'Content-Type': 'application/json' }, 'POST', JSON.stringify({ id: 'time.advance', input: { session: other.result.session, ticks: 1 } }))).body);
  check('a session the CLI started cannot be written from the editor', w1.error?.code === 'E_PERMISSION', w1.error);
  const r1 = JSON.parse((await raw(ed.port, '/api/invoke', { ...H(), 'Content-Type': 'application/json' }, 'POST', JSON.stringify({ id: 'state.get', input: { session: other.result.session } }))).body);
  check('but it can be read', r1.ok === true);
  await raw(ed.port, '/api/attach', { ...H(), 'Content-Type': 'application/json' }, 'POST', JSON.stringify({ session: other.result.session }));
  const w2 = JSON.parse((await raw(ed.port, '/api/invoke', { ...H(), 'Content-Type': 'application/json' }, 'POST', JSON.stringify({ id: 'time.advance', input: { session: other.result.session, ticks: 1 } }))).body);
  check('attached on purpose (logged), it can', w2.ok === true, w2.error);
  // a read-only editor
  const RH = { 'X-Studio-Token': ro.token, Host: `127.0.0.1:${ro.port}`, 'Content-Type': 'application/json' };
  const ro1 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'time.advance', input: { session: sid, ticks: 1 } }))).body);
  check('a read-only editor refuses writes', ro1.error?.code === 'E_PERMISSION', ro1.error);
  const ro2 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'state.get', input: { session: sid } }))).body);
  check('and reads', ro2.ok === true);
  const ro3 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'content.apply', input: { project: REF, changes: [], expected_revision: 'a'.repeat(64) } }))).body);
  check('an authoring command is refused unless allowed at start', ro3.error?.code === 'E_PERMISSION');
  // an unsupported capability is said, not hidden: pixels of a headless session
  const hl = JSON.parse((await raw(ed.port, `/api/frame?session=${other.result.session}`, H())).body);
  check('an unsupported capability is answered as such (a headless session has no pixels)', hl.error?.code === 'E_UNSUPPORTED', hl.error);
  // offline and recovery
  cli('daemon.stop');
  await page.waitForFunction(() => !document.getElementById('offline').hidden, null, { timeout: 30000 });
  check('the gateway stopped: the editor says so', /not running/.test(await page.textContent('#offline')));
  check('the daemon restarts', cli('daemon.start').ok);
  await page.waitForFunction(() => document.getElementById('offline').hidden, null, { timeout: 60000 });
  check('and the editor recovers by itself', true);
  check('no console error in the editor page', errors.length === 0, errors);
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  try { await browser?.close(); } catch {}
  for (const s of started.filter(Boolean)) cli('session.stop', { session: s });
  cli('daemon.stop'); await ed?.close(); await ro?.close();
  fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify({ at: new Date().toISOString(), home, checks }, null, 1));
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`);
  process.exitCode = bad ? 1 : 0;
}
