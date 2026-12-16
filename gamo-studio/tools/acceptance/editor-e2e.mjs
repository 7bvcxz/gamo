// Step 23 acceptance: the Web Editor from a clean Studio home, driving the actual reference runtime, used together
// with the CLI. Starts the gateway daemon and the editor (write mode, and a read-only one), opens the editor in Studio's
// Chromium, and checks: a real frame of the game in the preview, step and pause from the GUI, the same state and tick
// read by the CLI, a CLI step seen by the GUI, one command log for both, a CLI session read-only to the editor until
// attached — directly, inside a batch, as a job, or by stopping the gateway —, a read-only editor refusing writes and
// record-changing captures, the token/host/origin rules, run and pause from the GUI seen by the CLI, every GUI action in
// the shared log with a CLI a shell can run, markup in log lines shown as text, a phone-width layout, keyboard tabs, no
// console error, and the offline banner when the gateway stops and its recovery. Also (Step 23 re-review Q1, Q5): an
// observer's frames refused at their own small quota while the owner's capture still runs, and a crashed session shown
// as crashed after a Capture fails. Writes JSON results to the given folder.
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
// a small observer quota for this home (about 17 of the reference's frames), so the acceptance reaches it (re-review Q1)
const OBSERVER_QUOTA = 120000;
const env = { ...process.env, GAMO_STUDIO_HOME: home, GAMO_STUDIO_OBSERVER_MAX_BYTES: String(OBSERVER_QUOTA) };
const cli = (id, input = {}) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson'], { encoding: 'utf8', env, timeout: 600000 }); return JSON.parse(r.stdout.trim().split('\n').at(-1)); };
/** A CLI line as the editor shows it, run by a shell. */
const shell = (line) => { const r = spawnSync('sh', ['-c', `${line.replace(/^gstudio /, `${JSON.stringify(process.execPath)} ${JSON.stringify(path.join(STUDIO, 'bin', 'gstudio'))} `)} --ndjson`], { encoding: 'utf8', env, timeout: 600000 }); return JSON.parse(r.stdout.trim().split('\n').at(-1)); };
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
  check('Origin null: 403', (await raw(ed.port, '/api/health', { ...H(), Origin: 'null' })).status === 403);
  const page0 = await new Promise((ok) => http.get({ host: '127.0.0.1', port: ed.port, path: '/', headers: { Host: `127.0.0.1:${ed.port}` }, agent: false }, (res) => { res.resume(); res.on('end', () => ok(res.headers)); }));
  check('the app is served with a strict Content-Security-Policy and no framing', /default-src 'none'/.test(page0['content-security-policy']) && /frame-ancestors 'none'/.test(page0['content-security-policy']) && page0['x-frame-options'] === 'DENY', page0);
  // ---- the GUI
  browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await (await browser.newContext({ viewport: { width: 1400, height: 900 } })).newPage();
  const errors = []; page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); }); page.on('pageerror', (e) => errors.push(String(e.message)));
  await page.goto(ed.url);
  await page.waitForFunction(() => document.getElementById('status').textContent === 'ready', null, { timeout: 60000 });
  check('the editor loads: commands, gateway, projects', (await page.$$eval('#project option', (o) => o.map((x) => x.value))).includes(REF));
  check('the URL token is moved out of the address bar', !(await page.evaluate(() => location.href)).includes('token='));
  await page.selectOption('#project', REF); await page.selectOption('#runtime', 'native-rendered'); await page.selectOption('#clockmode', 'engine-fixed-step');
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
  // run and pause from the GUI, seen by the CLI
  await page.click('#resume'); await page.waitForFunction(() => /time\.resume: ok/.test(document.getElementById('status').textContent), null, { timeout: 30000 });
  const q0 = Number(cli('time.state', { session: sid }).result.tick); await new Promise((r) => setTimeout(r, 1500)); const q1 = cli('time.state', { session: sid }).result;
  check('Resume from the GUI runs the game (the CLI sees the ticks go)', q1.paused === false && Number(q1.tick) > q0, { q0, q1: { tick: q1.tick, paused: q1.paused } });
  await page.click('#pause'); await page.waitForFunction(() => /time\.pause: ok/.test(document.getElementById('status').textContent), null, { timeout: 30000 });
  const p0 = cli('time.state', { session: sid }).result; await new Promise((r) => setTimeout(r, 1000)); const p1 = cli('time.state', { session: sid }).result;
  check('Pause from the GUI stops it (the CLI sees it paused, the tick still)', p0.paused === true && p1.tick === p0.tick, { p0: p0.tick, p1: p1.tick, paused: p0.paused });
  // the shown CLI, run by a shell, does what the GUI did
  await page.fill('#stepn', '4'); await page.click('#step'); await page.waitForFunction(() => /time\.advance: ok/.test(document.getElementById('status').textContent), null, { timeout: 30000 });
  const shown = await page.textContent('#cli'); const before = Number(cli('time.state', { session: sid }).result.tick); const viaShell = shell(shown);
  check('the CLI the GUI shows, run by a shell, advances the same session the same way', viaShell.ok && Number(viaShell.result.tick) === before + 4, { shown, before, after: viaShell.result?.tick });
  // the preview's capture is a logged command with its CLI
  await page.click('#capture'); await page.waitForFunction(() => /capture\.frame: tick/.test(document.getElementById('status').textContent), null, { timeout: 60000 });
  check('Capture shows its CLI', /^gstudio capture\.frame --json /.test(await page.textContent('#cli')), await page.textContent('#cli'));
  // one command log
  const log = (await raw(ed.port, '/api/log?n=400', H())).body; const lines = JSON.parse(log).lines;
  const ed1 = new Set(lines.filter((l) => l.via === 'editor').map((l) => l.command));
  check('one command log: every GUI action (start, step, resume, pause, capture, read) beside the CLI\'s, in the CLI\'s line shape', ['session.start', 'time.advance', 'time.resume', 'time.pause', 'capture.frame', 'state.get'].every((c) => ed1.has(c)) && lines.some((l) => l.via === undefined && l.command === 'time.advance')
    && lines.filter((l) => l.via === 'editor').every((l) => l.registry_version && 'request_id' in l && 'result_ids' in l), { editor: [...ed1], last: lines.slice(-3) });
  // a CLI session is read-only to the editor until attached
  const other = cli('session.start', { project: REF, mode: 'step', include_dirty: true }); started.push(other.result?.session);
  const w1 = JSON.parse((await raw(ed.port, '/api/invoke', { ...H(), 'Content-Type': 'application/json' }, 'POST', JSON.stringify({ id: 'time.advance', input: { session: other.result.session, ticks: 1 } }))).body);
  check('a session the CLI started cannot be written from the editor', w1.error?.code === 'E_PERMISSION', w1.error);
  const r1 = JSON.parse((await raw(ed.port, '/api/invoke', { ...H(), 'Content-Type': 'application/json' }, 'POST', JSON.stringify({ id: 'state.get', input: { session: other.result.session } }))).body);
  check('but it can be read', r1.ok === true);
  await raw(ed.port, '/api/attach', { ...H(), 'Content-Type': 'application/json' }, 'POST', JSON.stringify({ session: other.result.session }));
  const w2 = JSON.parse((await raw(ed.port, '/api/invoke', { ...H(), 'Content-Type': 'application/json' }, 'POST', JSON.stringify({ id: 'time.advance', input: { session: other.result.session, ticks: 1 } }))).body);
  check('attached on purpose (logged), it can', w2.ok === true, w2.error);
  // the same write by other routes: inside a batch, as a job, by stopping the gateway
  const third = cli('session.start', { project: REF, mode: 'step', include_dirty: true }); started.push(third.result?.session); const T = third.result.session;
  const inv = async (port, h, id, input) => JSON.parse((await raw(port, '/api/invoke', h, 'POST', JSON.stringify({ id, input }))).body);
  const WH = { ...H(), 'Content-Type': 'application/json' };
  const b1 = await inv(ed.port, WH, 'batch.run', { steps: [{ command: 'time.advance', input: { session: T, ticks: 7 } }] });
  const j1 = await inv(ed.port, WH, 'job.submit', { command: 'time.advance', input: { session: T, ticks: 3 } });
  const d1 = await inv(ed.port, WH, 'daemon.stop', {});
  check('another\'s session cannot be written inside a batch, as a job, or by stopping the gateway', [b1, j1, d1].every((x) => x.error?.code === 'E_PERMISSION') && cli('time.state', { session: T }).result.tick === '0', [b1.error, j1.error, d1.error]);
  const b2 = await inv(ed.port, WH, 'batch.run', { steps: [{ command: 'time.advance', input: { session: sid, ticks: 2 } }, { command: 'state.get', input: { session: T } }] });
  check('a batch on its own session (reading another) runs', b2.ok === true, b2.error);
  // a read-only editor
  const RH = { 'X-Studio-Token': ro.token, Host: `127.0.0.1:${ro.port}`, 'Content-Type': 'application/json' };
  const ro1 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'time.advance', input: { session: sid, ticks: 1 } }))).body);
  check('a read-only editor refuses writes', ro1.error?.code === 'E_PERMISSION', ro1.error);
  const ro2 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'state.get', input: { session: sid } }))).body);
  check('and reads', ro2.ok === true);
  const ro3 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'content.apply', input: { project: REF, changes: [], expected_revision: 'a'.repeat(64) } }))).body);
  check('an authoring command is refused unless allowed at start', ro3.error?.code === 'E_PERMISSION');
  cli('snapshot.save', { session: sid, name: 'cli-checkpoint' });
  const ro4 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'snapshot.save', input: { session: sid, name: 'cli-checkpoint', overwrite: true } }))).body);
  const ro5 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'replay.record.start', input: { session: sid } }))).body);
  const ro6 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'capture.frame', input: { session: sid } }))).body);
  check('a read-only editor refuses record-changing captures (a checkpoint overwrite, a recorder) but observes', ro4.error?.code === 'E_PERMISSION' && ro5.error?.code === 'E_PERMISSION' && ro6.ok === true, [ro4.error, ro5.error, ro6.error]);
  // an observer's frame is never the owner's evidence: the owner's own capture of the same tick is still the first
  cli('time.advance', { session: sid, ticks: 1 });
  const ob = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'capture.frame', input: { session: sid } }))).body);
  const own = cli('capture.frame', { session: sid });
  check('the read-only editor\'s frame is an observer\'s: the owner\'s capture of that tick is still its first (evidence)', ob.ok && ob.result.observer === true && ob.result.first_capture_of_tick === false && own.result?.first_capture_of_tick === true && own.result.tick === ob.result.tick, { ob: ob.result, own: own.result });
  const ro7 = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'capture.frames', input: { session: sid, count: 30 } }))).body);
  check('and it runs no multi-frame capture on another\'s session (that paces and blocks the owner)', ro7.error?.code === 'E_PERMISSION', ro7.error);
  // re-review Q1: the observer's frames have their own quota; at it only the observer is refused, the owner captures on
  let looks = 0; let stop = null;
  for (let i = 0; i < 80 && !stop; i++) { const o = JSON.parse((await raw(ro.port, '/api/invoke', RH, 'POST', JSON.stringify({ id: 'capture.frame', input: { session: sid } }))).body); if (o.ok) looks++; else stop = o.error; }
  const ownAfter = cli('capture.frame', { session: sid }); const guiAfter = JSON.parse((await raw(ed.port, '/api/invoke', WH, 'POST', JSON.stringify({ id: 'capture.frame', input: { session: sid } }))).body);
  check('an observer is refused at its own quota of frames; the owner\'s captures (CLI and GUI) still run', stop?.code === 'E_SESSION' && /observer frames of this run/.test(stop.message) && looks > 3 && ownAfter.ok && ownAfter.result.observer === false && guiAfter.ok && guiAfter.result.observer === false,
    { looks, stop, own: ownAfter.error ?? ownAfter.result?.tick, gui: guiAfter.error ?? guiAfter.result?.tick });
  // an unsupported capability is said, not hidden: pixels of a headless session
  const hl = JSON.parse((await raw(ed.port, `/api/frame?session=${other.result.session}`, H())).body);
  check('an unsupported capability is answered as such (a headless session has no pixels)', hl.error?.code === 'E_UNSUPPORTED', hl.error);
  // a session that crashes shows as crashed in the list after a Capture fails (re-review F11, Q5 E15: that reload had no test)
  {
    const cr = cli('session.start', { project: REF, runtime: 'native-headless', mode: 'step', include_dirty: true }); started.push(cr.result?.session); const CS = cr.result.session;
    const cp = await (await browser.newContext({ viewport: { width: 1400, height: 900 } })).newPage(); cp.on('console', (m) => { if (m.type() === 'error') errors.push(`crash page: ${m.text()}`); }); cp.on('pageerror', (e) => errors.push(`crash page: ${e.message}`));
    await cp.goto(ed.url); await cp.waitForFunction(() => document.getElementById('status').textContent === 'ready', null, { timeout: 60000 });
    const row = () => cp.locator('#sessions li', { hasText: CS.slice(0, 22) }).first().textContent();
    await cp.locator('#sessions button', { hasText: CS.slice(0, 22) }).first().click();
    await cp.waitForFunction((s) => document.getElementById('session-label').textContent.includes(s), CS, { timeout: 30000 });
    const before = await row();
    process.kill(Number(cr.result.pid), 'SIGKILL');   // the game process of a session this acceptance started
    for (let i = 0; i < 40 && cli('session.get', { session: CS }).result?.state !== 'crashed'; i++) await new Promise((r) => setTimeout(r, 250));
    await cp.click('#capture');
    const shown = await cp.waitForFunction((s) => [...document.querySelectorAll('#sessions li')].some((li) => li.textContent.includes(s) && /crashed/.test(li.textContent)), CS.slice(0, 22), { timeout: 15000 }).then(() => true, () => false);
    check('a session that crashed shows as crashed in the list once a Capture fails', /ready/.test(before) && shown, { before, after: await row(), status: await cp.textContent('#status') });
    await cp.close();
  }
  // markup in a log line (the CLI logs an unknown id as typed) is shown as text
  spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), '<a href=https://example.invalid/ id=pwnlink>re-enter your token</a>'], { env, encoding: 'utf8' });
  await page.click('#tab-log'); await page.click('#reload-log'); await page.waitForFunction(() => document.getElementById('log').children.length > 0, null, { timeout: 30000 });
  check('markup in the command log is text, not elements', !(await page.$('#pwnlink')) && /<a href=https:\/\/example\.invalid/.test(await page.textContent('#log')));
  check('the log view shows the shell command that reads the same file', /^tail -n 80 /.test(await page.textContent('#cli')));
  // keyboard tabs
  await page.focus('#tab-log'); await page.keyboard.press('ArrowRight');
  check('tabs move with the arrow keys', (await page.getAttribute('#tab-events', 'aria-selected')) === 'true' && !(await page.isHidden('#pane-events')));
  // a read-only editor's page disables what it may not do
  const rop = await (await browser.newContext({ viewport: { width: 1400, height: 900 } })).newPage(); await rop.goto(ro.url);
  await rop.waitForFunction(() => document.getElementById('status').textContent === 'ready', null, { timeout: 60000 });
  check('in a read-only editor the write buttons are disabled with the reason (Stop, Step, Start)', await rop.isDisabled('#step') && await rop.isDisabled('#start') && (await rop.$$eval('#sessions button[data-command="session.stop"]', (b) => b.length > 0 && b.every((x) => x.disabled))));
  await rop.close();
  // a phone-width page is one column, nothing wider than the screen
  const ph = await (await browser.newContext({ viewport: { width: 390, height: 844 }, isMobile: true })).newPage(); await ph.goto(ed.url.replace(/#token=.*/, '') + `#token=${ed.token}`);
  await ph.waitForFunction(() => document.getElementById('status').textContent === 'ready', null, { timeout: 60000 });
  const pw = await ph.evaluate(() => document.documentElement.scrollWidth); await ph.screenshot({ path: path.join(out, 'phone.png'), fullPage: true }); await ph.close();
  check('at 390 px the page is no wider than the screen', pw <= 391, pw);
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
