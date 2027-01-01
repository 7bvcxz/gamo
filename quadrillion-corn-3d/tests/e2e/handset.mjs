// The Web build on a real Android phone over USB: Chrome there opens this computer's own copy, nothing is published.
//   tests/web.sh handset            (ANDROID_SERIAL when there is more than one phone)
// It opens one tab of its own and closes it; the other tabs are never attached to. Turning and unlocking the phone, and putting it back, are the caller's.
// Fingers: the many-fingered play goes in through Chrome's own touch input; one long press comes from Android itself (adb shell input).
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { execFile, execFileSync, spawnSync } from 'node:child_process';
import os from 'node:os';
import { judge, num, TAP, TAPE, listened, fingers, glassOf } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const adb = (...a) => execFileSync('adb', a, { encoding: 'utf8' }).trim();
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };
const server = http.createServer((q, a) => {
  const f = path.join(folder, path.normalize(new URL(q.url, 'http://x').pathname));
  if (!f.startsWith(folder) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { a.writeHead(404); return a.end(); }
  a.writeHead(200, { 'content-type': TYPES[path.extname(f)] ?? 'application/octet-stream', 'cache-control': 'no-store' }); fs.createReadStream(f).pipe(a);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const port = server.address().port, dev = port + 1 > 65535 ? port - 1 : port + 1;
adb('reverse', `tcp:${port}`, `tcp:${port}`);
adb('forward', `tcp:${dev}`, 'localabstract:chrome_devtools_remote');
const tabs = async () => (await fetch(`http://127.0.0.1:${dev}/json`, { signal: AbortSignal.timeout(8000) })).json();      // Chrome's own list, by a line of its own: it answers when the page's does not
const mine = (t) => t.type === 'page' && t.title === 'Quadrillion Corn (3D)' && /^http:\/\/localhost:\d+\/index\.html$/.test(t.url ?? '');
let ws = null, target = null, session = null, ask = null;      // ask: the page is asked something, for the end of a run that failed
/** Where the fields and their doors lie: MAP, or it is asked of the game itself, as fields.mjs does. */
const mapped = () => { if (process.env.MAP) return process.env.MAP; const game = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../..');
  execFileSync('godot', ['--headless', '--path', game, '--script', 'res://tests/play/draw_map.gd', '--', `${out}/map.png`], { env: { ...process.env, XDG_DATA_HOME: path.resolve(out, 'home') }, stdio: 'ignore' }); return `${out}/map.json`; };
/** What stands before the game: a weather alert, a call, the shade. A game under another window is drawn at half the pace (2026-12-31: an alert came down over it twice), and what is measured there says nothing of the game. */
const FOCUS = ['shell', 'dumpsys window displays | grep mCurrentFocus'], stranger = (said) => { const w = said.match(/Window\{\S+ \S+ ([^}]+)\}/)?.[1] ?? ''; return w.startsWith('com.android.chrome/') ? '' : w; };
const KEY = 'user://quadrillion-corn-3d_slot1.json', RULES = JSON.parse(fs.readFileSync(new URL('../../data/rules.json', import.meta.url)));
try {
  const { webSocketDebuggerUrl } = await (await fetch(`http://127.0.0.1:${dev}/json/version`)).json();
  // a run whose line to the phone was cut could not close its tab, and the game in it went on running (2026-12-29: five such tabs slowed the phone down). They are closed here
  for (const t of await tabs()) if (mine(t)) { await fetch(`http://127.0.0.1:${dev}/json/close/${t.id}`).catch(() => null); console.log(`PHONE a tab that an earlier run left open was closed: ${t.url}`); }
  ws = new WebSocket(webSocketDebuggerUrl);
  await new Promise((r, j) => { ws.onopen = r; ws.onerror = () => j(new Error('no DevTools')); });
  let last = 0; const open = new Map(), errors = [];
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id) { const p = open.get(d.id); open.delete(d.id); if (!p) return; d.error ? p[1](new Error(JSON.stringify(d.error))) : p[0](d.result); }
    else if (d.method === 'Runtime.exceptionThrown') errors.push(d.params.exceptionDetails.text);
    else if (d.method === 'Runtime.consoleAPICalled') { const t = d.params.args.map((x) => x.value).join(' '); if (d.params.type === 'error' || /SCRIPT ERROR|^ERROR/.test(t)) errors.push(t); }
  };
  // a page that hangs must end the test, and not leave its tab and its ports behind
  const cdp = (method, params = {}, own = true) => new Promise((r, j) => { const id = ++last; const late = setTimeout(() => { open.delete(id); j(new Error(`the page does not answer: ${method} ${params.expression?.slice(0, 80) ?? ''}`)); }, 20000); open.set(id, [(v) => { clearTimeout(late); r(v); }, (e) => { clearTimeout(late); j(e); }]); ws.send(JSON.stringify({ id, method, params, ...(own && session ? { sessionId: session } : {}) })); });
  const run = async (expression) => { const r = await cdp('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.text); return r.result.value; };
  ask = run;
  target = (await cdp('Target.createTarget', { url: 'about:blank' }, false)).targetId;
  session = (await cdp('Target.attachToTarget', { targetId: target, flatten: true }, false)).sessionId;
  await cdp('Runtime.enable'); await cdp('Page.enable');
  // the phone lies beside somebody: what it is asked to shake is written down and not done. And the page's own signal is listened to, however low the phone is turned
  await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `(${process.env.MUSIC ? TAPE : TAP})(); window.__felt = []; Navigator.prototype.vibrate = function (ms) { window.__felt.push([].concat(ms)[0]); return true; };` });
  // FIXTURE: a browser that refuses the whole glass, as an iPhone's does and a page inside another's page that was not given it
  if (process.env.REFUSE) await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `Element.prototype.requestFullscreen = function () { return Promise.reject(new DOMException('refused: a fixture of the test', 'NotAllowedError')); };` });
  if (process.env.MUTE) await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('user://quadrillion-corn-3d_settings.json', '{"look":1,"sound":false}')` });      // to tell whether a long frame is the sound's
  const heard = () => run(`Promise.race([window.__read(), new Promise((r) => setTimeout(() => r(null), 1500))])`).then((all) => all && all.reduce((a, b) => (b[1] > a[1] ? b : a), [0, 0]).map((v) => +v.toFixed(4)));      // null: the speakers' thread sleeps
  const felt = () => run('window.__felt.splice(0)');
  const url = `http://localhost:${port}/index.html`;
  const shot = (name) => { fs.writeFileSync(`${out}/${name}.png`, execFileSync('adb', ['exec-out', 'screencap', '-p'], { maxBuffer: 1 << 26 })); };
  const flush = async () => { await run(`document.dispatchEvent(new Event('visibilitychange'))`); await wait(200); return run(`JSON.parse(localStorage.getItem('${KEY}') ?? 'null')?.rules ?? null`); };
  const boot = async (after = 0) => { const from = Date.now(); await cdp('Page.navigate', { url });      // after: the tick the save has, or the page would seem to play while it loads
    // the title: fingers through Chrome's own touch input, until the game runs. A release does not say where its buttons are: the places are view/title.gd's.
    // First where the first save is, then on the first of the menu: in this order a finger never lands on the second save, which lies where the menu's first is.
    const tap = async (x, y) => { const p = [{ id: 77, x, y }]; await cdp('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: p }).catch(() => null); await wait(80); await cdp('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: p }).catch(() => null); };
    for (;;) { await wait(700);
      if (process.env.THEME && Date.now() - from < 12000) continue;      // (the theme is put on at the title first)
      const v = await run('[innerWidth, innerHeight]').catch(() => null);
      if (v) { await tap(...(v[1] > v[0] ? [v[0] * (1 - 0.56), v[1] * 0.2] : [v[0] * 0.2, v[1] * 0.56])); }      // held upright the game is on its side: a place (x, y) of the picture is at (1 - y, x) of the page
      await wait(250); const s = await flush().catch(() => null); if (s?.tick > after + 5) return Date.now() - from; if (Date.now() - from > 60000) throw new Error('the game did not start: ' + errors.join(' | '));
      if (v) await tap(v[0] * 0.5, v[1] * 0.5); } };
  // THEME=<id>: the player of this phone has chosen that theme before (their settings say so, as the game itself writes them): the title fetches its pack
  // and puts it on, and a moment is waited for that before a finger chooses the save. A release build says nothing of what it wears: the pictures do.
  if (process.env.THEME) { await cdp('Page.navigate', { url }); await wait(2500);
    await run(`localStorage.setItem('user://quadrillion-corn-3d_settings.json', JSON.stringify({ theme: '${process.env.THEME}' }))`);
    await cdp('Page.navigate', { url }); await wait(14000); shot('theme_title'); }
  const first = await boot();
  const look = () => run(`(() => { const g = document.createElement('canvas').getContext('webgl2'); const x = g.getExtension('WEBGL_debug_renderer_info'); const c = document.querySelector('canvas'); return { w: innerWidth, h: innerHeight, dpr: devicePixelRatio, canvas: [c.width, c.height], card: x ? g.getParameter(x.UNMASKED_RENDERER_WEBGL) : '' }; })()`);
  let page = await look();
  console.log(`PHONE ${adb('shell', 'getprop', 'ro.product.model')}, Android ${adb('shell', 'getprop', 'ro.build.version.release')}, ${JSON.stringify(page)}, playing after ${first} ms`);
  // a phone held upright shows the game on its side (#256): the glass is the lying one's, and every place below is a place of the picture (lib.mjs glassOf)
  let upright, unit, W, H, turn; const measure = () => { const m = glassOf({ width: page.w, height: page.h }); upright = m.held; unit = m.unit; W = m.W; H = m.H; turn = m.turn; }; measure();
  const { put, lift, down } = fingers((type, touchPoints) => cdp('Input.dispatchTouchEvent', { type, touchPoints }), () => unit, () => turn);
  const spot = { strike: () => [W - 130, H - 140], stick: () => [190, H - 200], stop: () => [W / 2, 48], wide: () => [W / 2 + 100, 48] };
  const rows = [];
  const frames = async (what, meanwhile = null) => {
    const counting = run(`new Promise((done) => { const all = []; let last = performance.now(); const from = last; const f = (t) => { all.push(t - last); last = t; t - from < 6000 ? requestAnimationFrame(f) : done(all.slice(2)); }; requestAnimationFrame(f); })`);
    let going = true; counting.finally(() => { going = false; });
    for (let i = 0; meanwhile && going; i++) await meanwhile(i);
    const all = await counting; let t = 0; const at = all.map((d) => [+(t += d).toFixed(0), +d.toFixed(1)]).sort((a, b) => b[1] - a[1]).slice(0, 4);
    const ms = [...all].sort((a, b) => a - b);
    const row = { what, fps: +(1000 * ms.length / ms.reduce((a, b) => a + b, 0)).toFixed(1), p50_ms: +ms[ms.length >> 1].toFixed(1), p95_ms: +ms[Math.floor(ms.length * 0.95)].toFixed(1), max_ms: +ms.at(-1).toFixed(1), longest_at_ms: at };
    row.phone_free_mb = Math.round(+adb('shell', 'grep', 'MemAvailable', '/proc/meminfo').match(/\d+/)[0] / 1024); row.sounds_begun = await run('window.__begun');
    const over = stranger(adb(...FOCUS)); if (over) row.covered_by = over;
    rows.push(row); console.log('PHONE', JSON.stringify(row)); if (over) ok(false, `${over} stood before the game: these frames say nothing of it`);
    if (row.phone_free_mb < 1000) throw new Error(`the phone runs out of memory (${row.phone_free_mb} MB left): stopped before it closes what else is open`);
  };
  // a finger that turns the head to and fro, so that something moves: a still page is drawn less often on this kind of display
  const turning = async (i) => { const x = W * 0.6 + 70 * Math.sin(i / 9); await put(9, x, H * 0.28); await wait(12); };
  let s = await flush();
  if (process.env.FIVE || process.env.PEN) {      // Step 22 (#255): five minutes from a new farm by two thumbs (tests/e2e/five_play.mjs), every frame of them timed, and nothing else in this run
    const { five } = await import('./five_play.mjs');
    const data = JSON.parse(fs.readFileSync(new URL('../../data/rules.json', import.meta.url)));
    await run(`(() => { window.__ft = []; let last = performance.now(); const f = (t) => { window.__ft.push(t - last); last = t; requestAnimationFrame(f); }; requestAnimationFrame(f); })()`);
    const covered = [], began = Date.now(), watch = setInterval(() => execFile('adb', FOCUS, { encoding: 'utf8' }, (e, said) => { const w = e ? '' : stranger(said); if (w) covered.push([Math.round((Date.now() - began) / 1000), w]); }), 20000);
    const got = await five({ put, lift, flush, wait, W, H, data, ok, shot: async (name) => shot(name) }, { seconds: +process.env.FIVE > 1 ? +process.env.FIVE : 300, tool: process.env.TOOL ?? 'rocket', until: process.env.PEN ? 'out' : '' }).finally(() => clearInterval(watch));      // PEN=1 (Step 32, #265): from the title to where the thumbs walk out over the fallen fence, and no further
    const row = (await run('window.__ft')).slice(5), ms = [...row].sort((a, b) => a - b); const q = (f) => +ms[Math.min(ms.length - 1, Math.floor(ms.length * f))].toFixed(1);
    const timed = { frames: ms.length, fps: +(1000 * ms.length / ms.reduce((a, b) => a + b, 0)).toFixed(1), p50_ms: q(0.5), p95_ms: q(0.95), p99_ms: q(0.99), max_ms: +ms.at(-1).toFixed(1), over_34_ms: ms.filter((d) => d > 34).length, over_100_ms: ms.filter((d) => d > 100).length };
    // the same along the clock, half a minute at a time: [seconds from the start, frames a second, those over 34 ms]. What was going on then is in the marks
    const along = []; { let t = 0; for (const d of row) { const i = Math.floor(t / 30000); (along[i] ??= [i * 30, 0, 0])[1]++; if (d > 34) along[i][2]++; t += d; } for (const a of along) if (a) a[1] = +(a[1] / 30).toFixed(1); }
    console.log('PHONE', JSON.stringify({ what: 'along the clock: [s, fps, frames over 34 ms]', along })); timed.along = along;
    ok(!covered.length, `nothing stood before the game while its frames were counted${covered.length ? `: ${JSON.stringify(covered.slice(0, 3))}` : ''}`);
    console.log('PHONE', JSON.stringify({ what: process.env.PEN ? 'the first enclosure by two thumbs, from the title to outside, every frame of it' : `${+process.env.FIVE > 1 ? Math.round(+process.env.FIVE / 60) : 5} minutes by two thumbs, every frame of them`, ...timed }));
    fs.writeFileSync(`${out}/${process.env.PEN ? 'pen' : 'five'}.json`, JSON.stringify({ kind: `REAL PHONE: ${adb('shell', 'getprop', 'ro.product.model')}, Android ${adb('shell', 'getprop', 'ro.build.version.release')}, Chrome, touches through Chrome's own touch input; scripted thumbs, not a person`, page, first_ms: first, frames: timed, ...got }, null, 1));
  }
  if (process.env.LOCK) {      // Step 22: does the page grow while a mouse holds the pointer, on a real phone's graphics? (a headless desktop browser does: lessons/testing.md 2026-12-29)
    // what all of Chrome's processes hold, in MB: the tab's own can not be told from the others by name, and the others stand still meanwhile
    const held = () => adb('shell', 'ps', '-A', '-o', 'RSS,NAME').split('\n').filter((l) => /com\.android\.chrome/.test(l)).reduce((a, l) => a + (+l.trim().split(/\s+/)[0] || 0), 0) / 1024;
    const span = async (what, seconds) => { const from = held(); const t0 = Date.now(); const f0 = await run('window.__n ?? (window.__n = 0, (function f() { window.__n++; requestAnimationFrame(f); })(), 0)'); await wait(seconds * 1000); const f1 = await run('window.__n'); const to = held();
      const row = { what, seconds, chrome_mb_from: Math.round(from), chrome_mb_to: Math.round(to), grew_mb_a_second: +((to - from) / seconds).toFixed(1), fps: +((f1 - f0) / ((Date.now() - t0) / 1000)).toFixed(1), pointer_taken: await run('document.pointerLockElement !== null') }; console.log('PHONE', JSON.stringify(row)); return row; };
    await lift(9); const free = await span('in the game by fingers, the pointer free', 15);
    const v = await run('[innerWidth / 2, innerHeight / 2]');      // a mouse: Chrome's own mouse input, as a mouse joined to the phone would give it
    for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) await cdp('Input.dispatchMouseEvent', { type, x: v[0], y: v[1], button: type === 'mouseMoved' ? 'none' : 'left', buttons: type === 'mousePressed' ? 1 : 0, clickCount: type === 'mouseMoved' ? 0 : 1, pointerType: 'mouse' });
    await wait(800); const took = await run('document.pointerLockElement !== null');
    for (let i = 0; i < 20; i++) { await cdp('Input.dispatchMouseEvent', { type: 'mouseMoved', x: v[0] + 6 * Math.sin(i), y: v[1], button: 'none', pointerType: 'mouse' }); await wait(40); }      // it turns the head a little, as a hand would
    const locked = await span('after a mouse click on the world', 25);
    ok(took, `the mouse click took the pointer on this phone (${took}): without that this says nothing about a taken pointer`);
    ok(locked.grew_mb_a_second < 3 && locked.fps > 50, `with the pointer taken Chrome does not grow: ${locked.grew_mb_a_second} MB a second over 25 s at ${locked.fps} fps (free: ${free.grew_mb_a_second} MB a second at ${free.fps} fps)`);
    shot('lock_01'); fs.writeFileSync(`${out}/lock.json`, JSON.stringify({ kind: 'REAL PHONE, Chrome, a mouse through Chrome\'s own mouse input', free, locked }, null, 1));
  }
  if (process.env.HELD) {      // Step 23 (#256): the phone is held upright, its own turning locked there (the caller did that). REFUSE=1: the browser refuses the whole glass
    const state = () => run(`({ page: [innerWidth, innerHeight], lies: screen.orientation ? screen.orientation.type : null, whole: document.fullscreenElement !== null, said: window.__landscape ?? null })`);
    const head = async () => { await wait(250); const v = await flush(); return [num(v.yaw), num(v.pitch)]; };
    const drag100 = async () => { const y0 = (await head())[0]; await put(7, W * 0.62, H * 0.3); for (let i = 1; i <= 10; i++) { await put(7, W * 0.62 - i * 10, H * 0.3); await wait(16); } await lift(7); return +((await head())[0] - y0).toFixed(3); };
    let st = await state(); rows.push({ what: 'held upright: after a finger chose the save', refuses: !!process.env.REFUSE, ...st }); console.log('PHONE', JSON.stringify(rows.at(-1)));
    if (process.env.REFUSE) {
      ok(st.page[1] > st.page[0] && /^refused/.test(st.said ?? '') && upright, `the browser refused the whole glass (${st.said}): the page stays upright (${st.page}) and the game is on its side`);
      shot('held_01_on_its_side');
      const a0 = await head(); { const [x, y] = spot.stick(); await put(1, x, y); await put(1, x, y - 90); await put(2, ...spot.strike()); }
      for (const from = Date.now(); s.harvested < 1 && Date.now() - from < 60000;) { await wait(300); s = await flush(); }
      const a1 = await head(); ok(s.harvested >= 1 && Math.hypot(a1[0] - a0[0], a1[1] - a0[1]) < 0.001, `two thumbs on the turned glass walk to the corn and cut it; the head does not turn (${s.harvested} plants)`);
      await frames('held upright, the game on its side: two thumbs, cutting'); shot('held_02_two_thumbs');
      // the phone is laid down with both thumbs down
      adb('shell', 'wm', 'user-rotation', 'lock', '1'); await wait(3000); page = await look(); measure(); const a2 = await head(); st = await state();
      ok(!upright && Math.hypot(a2[0] - a1[0], a2[1] - a1[1]) < 0.001, `laid down with both thumbs on it (page ${st.page}, ${st.lies}): nothing is on its side any more, and the head did not jump`);
      const stood = await flush(); await wait(900); const still = await flush(); ok(still.struck_at === stood.struck_at && still.harvested === stood.harvested && still.tick > stood.tick, 'the thumbs that were down hold nothing, and time goes on');
      await lift(1); await lift(2); const lying = await drag100(); ok(Math.abs(lying - 0.42) < 0.03, `lying, a finger dragged by 100 turns the head by ${lying}`); shot('held_03_laid_down');
      await frames('laid down: turning', turning); await lift(9);
      { const [x, y] = spot.stick(); await put(3, x, y); await put(3, x, y - 90); await wait(300); } const a3 = await head();
      adb('shell', 'wm', 'user-rotation', 'lock', '0'); await wait(3000); page = await look(); measure(); const a4 = await head();
      ok(upright && Math.hypot(a4[0] - a3[0], a4[1] - a3[1]) < 0.001, `stood up again with a thumb on the stick: on its side again, and the head did not jump`);
      await lift(3); const held = await drag100(); ok(Math.abs(held - lying) < 0.02, `held upright, the same drag along the picture turns the head by the same (${held})`); shot('held_04_stood_up_again');
      const end_ = await flush(); ok(end_.harvested >= s.harvested && end_.tick > s.tick, 'nothing was begun anew by any of it');
    } else {
      ok(st.said === 'lying' && st.whole && st.page[0] > st.page[1] && /landscape/.test(st.lies ?? ''), `the finger that chose the save laid the whole glass down: the browser turned it (${JSON.stringify(st)})`);
      ok(!upright, 'and nothing is drawn on its side: the page itself lies');
      shot('held_05_laid_down_by_the_browser');
      const a0 = await head(); { const [x, y] = spot.stick(); await put(1, x, y); await put(1, x, y - 90); await put(2, ...spot.strike()); }
      for (const from = Date.now(); s.harvested < 1 && Date.now() - from < 60000;) { await wait(300); s = await flush(); }
      const a1 = await head(); ok(s.harvested >= 1 && Math.hypot(a1[0] - a0[0], a1[1] - a0[1]) < 0.001, `two thumbs walk to the corn and cut it; the head does not turn (${s.harvested} plants)`);
      await frames('the whole glass, laid down by the browser: two thumbs, cutting'); await lift(1); await lift(2);
      // the whole glass is left: the browser stands the page up again, and the game goes on its side without a word
      await run('document.exitFullscreen()'); await wait(3000); page = await look(); measure(); st = await state(); const a2 = await head();
      ok(upright && !st.whole && Math.hypot(a2[0] - a1[0], a2[1] - a1[1]) < 0.001, `the whole glass left: the page stands again (${st.page}), the game is on its side, and the head did not jump`);
      const t = await drag100(); ok(Math.abs(t - 0.42) < 0.03, `there a finger dragged by 100 turns the head by ${t}`); shot('held_06_after_the_whole_glass');
      const end_ = await flush(); ok(end_.harvested >= s.harvested && end_.tick > s.tick, 'nothing was begun anew by any of it');
    }
    fs.writeFileSync(`${out}/held.json`, JSON.stringify({ kind: `REAL PHONE held upright (its turning locked): ${adb('shell', 'getprop', 'ro.product.model')}, Chrome${process.env.REFUSE ? '; FIXTURE: the whole glass refused' : ''}`, rows }, null, 1));
  }
  if (process.env.WORLD) {      // Step 31 (#264): the world of regions on the real phone by two thumbs: the gate, the fence, the map. FIXTURE: the save has the key and stands before the gate (tests/e2e/gate_save.gd); earning it is tests/play/session.gd's
    const home = fs.mkdtempSync(path.join(os.tmpdir(), 'phone-world-'));
    const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/gate_save.gd'], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8' });
    const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
    if (!line) throw new Error('the fixture was not made');
    const text = fs.readFileSync(line.split('\t')[1], 'utf8'); fs.rmSync(home, { recursive: true, force: true });
    const fix = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(text)})` });
    await boot(60000); await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: fix.identifier });
    page = await look(); measure();
    const at = (v) => { const t = String(v.pos.is ?? v.pos).match(/-?[0-9.]+(e-?[0-9]+)?/g).map(Number); return [t[0], t[2]]; };
    const strike = spot.strike(), stick = spot.stick(), jump = [W - 108, H - 312], map = [W - 14 - 92 - 16 - 40, 72 + 46], shut = [W - 92 + 36, 12 + 36];
    s = await flush();
    ok(s.ledger.opened.length === 0 && s.ledger.done.length === 2, `FIXTURE: the farm goes on before the first gate with one key (at ${JSON.stringify(at(s).map((v) => +v.toFixed(1)))})`);
    await frames('before the locked gate, standing'); shot('world_01_before_the_gate');      // (not turning: the gate must still be faced for the tap)
    await put(2, ...strike); await wait(120); await lift(2); await wait(1200);
    s = await flush();
    ok(JSON.stringify(s.ledger.opened) === '["g1"]' && s.ledger.crossed.length === 0, 'the right thumb taps the hand\'s button before the gate: it is open, the key is spent, and it is not yet passed');
    shot('world_02_open');
    await put(1, ...stick); await put(1, stick[0], stick[1] - 90);
    for (const from = Date.now(); s.ledger.crossed.length === 0 && Date.now() - from < 20000;) s = await flush();
    await lift(1); await wait(500); s = await flush();
    ok(JSON.stringify(s.ledger.crossed) === '["g1"]' && at(s)[0] < -48.0, `the left thumb on the stick walks through: the gate is passed, in the Hills (x ${at(s)[0].toFixed(2)})`);
    shot('world_03_in_the_hills');
    await frames('in the Hills behind the gate, turning', turning); await lift(9);
    // aside along the fence, then backwards at it: it holds without the jump button, and is jumped with it
    await put(1, ...stick); await put(1, stick[0] - 90, stick[1]); await wait(1700); await lift(1); await wait(300);
    await put(1, ...stick); await put(1, stick[0], stick[1] + 90); await wait(2200); await lift(1); await wait(300);
    s = await flush(); const held = at(s);
    ok(held[0] < -48.0 - 0.3, `backwards into the low fence without the jump button: it holds (x ${held[0].toFixed(2)})`);
    await put(1, ...stick); await put(1, stick[0], stick[1] - 90); await wait(300); await lift(1); await wait(250);
    s = await flush(); const far = -48.0 - at(s)[0];
    await put(1, ...stick); await put(1, stick[0], stick[1] + 90); await wait(Math.max(0, (far - 1.4) / 4.6 * 1000));
    await put(2, ...jump); await wait(150); shot('world_04_over_the_fence'); await wait(700); await lift(2); await lift(1); await wait(300);
    s = await flush();
    ok(at(s)[0] > -48.0 + 0.3, `backwards at it from ${far.toFixed(2)} m with the right thumb on the jump button: over the fence, in Homestead again (x ${at(s)[0].toFixed(2)})`);
    // the map: its button, and what the thumbs do behind it
    const before = at(s), yaw = num(s.yaw);
    await put(3, ...map); await wait(120); await lift(3); await wait(900); shot('world_05_the_map');
    await put(1, ...stick); await put(1, stick[0], stick[1] - 90); await put(2, W * 0.62, H * 0.5); for (let i = 1; i <= 8; i++) await put(2, W * 0.62 - i * 12, H * 0.5);
    await wait(1200); await lift(2); await lift(1); await wait(300);
    await frames('the map of the whole world open');
    ok(rows.at(-1).fps > 50 && rows.at(-1).p95_ms < 26, `with the map open the phone still draws ${rows.at(-1).fps} frames a second (95 in 100 within ${rows.at(-1).p95_ms} ms): the map is not drawn anew every tick (it was: 12.4 a second, #264)`);
    s = await flush();
    ok(Math.hypot(at(s)[0] - before[0], at(s)[1] - before[1]) < 0.3 && Math.abs(num(s.yaw) - yaw) < 0.0001, 'a tap on the map\'s button opens it; a thumb on the stick and a finger dragged across do nothing to the game behind it');
    await put(4, ...shut); await wait(120); await lift(4); await wait(700); shot('world_06_shut_again');
    await put(1, ...stick); await put(1, stick[0], stick[1] - 90); await wait(1200); await lift(1); await wait(300);
    s = await flush();
    ok(Math.hypot(at(s)[0] - before[0], at(s)[1] - before[1]) > 2.0, `a tap on the map's own button shuts it, and the stick walks again (${Math.hypot(at(s)[0] - before[0], at(s)[1] - before[1]).toFixed(1)} m)`);
    fs.writeFileSync(`${out}/world.json`, JSON.stringify({ kind: `REAL PHONE: ${adb('shell', 'getprop', 'ro.product.model')}, Chrome, touches through Chrome's own touch input; scripted thumbs, not a person. FIXTURE save: the key was not earned in this run`, page, rows }, null, 1));
  }
  if (process.env.ROBOT) {      // Step 42 (#275): the robot bought by a thumb, and what it costs the phone: the same place and the same turning head before it and with it. FIXTURE: before its shed with $410 (tests/e2e/robot_save.gd)
    const farm = (...args) => {
      const home = path.join(out, 'made'); fs.mkdirSync(home, { recursive: true });
      const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/robot_save.gd', '--', ...args], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8' });
      const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
      if (!line) throw new Error('the fixture was not made');
      return fs.readFileSync(line.split('\t')[1], 'utf8');
    };
    const text = farm();
    const fix = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(text)})` });
    await boot(60000);
    page = await look(); measure();
    s = await flush(); ok(!s.robot && num(s.cents) === 41000, `FIXTURE: before the shed with $${num(s.cents) / 100}, no robot yet`);
    await frames('before the shed, without a robot, turning', turning); await lift(9); shot('robot_01_shed');
    await boot(60000); await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: fix.identifier }); await wait(400);      // the farm as it was once more: the head must look at the shed to buy
    await put(2, ...spot.strike()); await wait(130); await lift(2); await wait(600); s = await flush();
    ok(s.robot === true && num(s.cents) === 11000, `one tap of the thumb buys it ($${num(s.cents) / 100} left)`);
    await frames('the robot just bought: it drives out', turning); await lift(9); shot('robot_02_out');
    for (const from = Date.now(); num((s = await flush()).bot.cut) < 2 && Date.now() - from < 60000;) await wait(300);
    await frames('the robot at work, turning', turning); await lift(9); shot('robot_03_at_work');
    for (const from = Date.now(); num((s = await flush()).bot.trips) < 1 && Date.now() - from < 120000;) await wait(500);
    ok(num(s.bot.trips) >= 1 && num(s.bot.brought) >= 20, `nobody presses anything, and it has brought ${num(s.bot.brought)} corn to the machine (${num(s.bot.cut)} cut)`); shot('robot_04_brought');
    const by = farm('beside'), near = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(by)})` });
    await boot(num(JSON.parse(by).rules.tick));      // its own tick: by 60000 the page was looked at while it still loaded await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: near.identifier }); await wait(1500); shot('robot_05_beside');
    s = await flush(); ok(num(s.bot.cargo) >= 9, `FIXTURE: it cuts three metres before the player (${num(s.bot.cargo)} in its crate)`); await frames('the robot cutting three metres off'); shot('robot_06_beside');
    fs.writeFileSync(`${out}/robot.json`, JSON.stringify({ kind: `REAL PHONE: ${adb('shell', 'getprop', 'ro.product.model')}, Chrome; FIXTURE: a farm before the shed with $410`, page, rows }, null, 1));
  }
  if (process.env.DROPS) {      // Step 46 (#279): what 8,000 corn on the ground cost the phone: the same place and the same turning head with them and without, a walk that takes them up, and a rocket. FIXTURE farms (tests/e2e/drops_save.gd)
    const farm = (how) => {
      const home = path.join(out, 'made'); fs.mkdirSync(home, { recursive: true });
      const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/drops_save.gd', '--', how], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8' });
      const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
      if (!line) throw new Error('the fixture was not made');
      return fs.readFileSync(line.split('\t')[1], 'utf8');
    };
    for (const how of ['none', 'much', 'none', 'much']) {
      const fix = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(farm(how))})` });
      await boot(60000); await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: fix.identifier }); page = await look(); measure(); await wait(1500);
      const says = how === 'much' ? '8,000 corn on the ground' : 'the same place, bare';
      await frames(`${says}, turning`, turning); await lift(9); shot(`drops_${how}_1`);
      const had = num((await flush()).corn); { const [x, y] = spot.stick(); await put(1, x, y); await put(1, x, y - 90); }
      await frames(`${says}, walking`); await lift(1); s = await flush();
      if (how === 'much') ok(num(s.corn) - had > 20, `the walk took up ${num(s.corn) - had} corn`); shot(`drops_${how}_2`);
      await put(2, ...spot.strike()); await wait(130); await lift(2); await frames(`${says}, a rocket that leaves and lands`);
    }
    fs.writeFileSync(`${out}/drops.json`, JSON.stringify({ kind: `REAL PHONE: ${adb('shell', 'getprop', 'ro.product.model')}, Chrome; scripted thumbs; FIXTURE farms`, page, rows }, null, 1));
  }
  if (process.env.FLOW) {      // Step 48 (#281): a sale of 500 popcorn and a load of 5,000 corn on the phone, against the same place where nothing moves; and how long after the picture its sound is. FIXTURE farms (tests/e2e/flow_save.gd)
    const farm = (how) => {
      const home = path.join(out, 'made'); fs.mkdirSync(home, { recursive: true });
      const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/flow_save.gd', '--', how], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8' });
      const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
      if (!line) throw new Error('the fixture was not made');
      return fs.readFileSync(line.split('\t')[1], 'utf8');
    };
    // when each sound was begun, and when the frame in which that was done was drawn; what the phone adds after that is its own to say
    const ears = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `window.__starts = []; { const b = AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start = function (...a) { const t = performance.now(), c = this.context; requestAnimationFrame((f) => window.__starts.push([t, f, c.baseLatency || 0, c.outputLatency || 0])); return b.apply(this, a); }; }` });
    for (const [how, n] of [['large', 1], ['large', 2]]) {
      const fix = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(farm(how))})` });
      await boot(60000); await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: fix.identifier }); page = await look(); measure(); await wait(1500);
      await frames(`before the stall, nothing moves (${n})`); let s = await flush(); const had = num(s.cents);
      await run('window.__starts.splice(0)');
      { const [x, y] = spot.stick(); await put(1, x, y); await put(1, x, y - 90); }
      await frames(`walking up to it, and 500 popcorn go over the counter (${n})`); await lift(1); s = await flush();
      ok(num(s.sold) === 500 && num(s.cents) - had >= 500000, `500 popcorn are sold for $${(num(s.cents) - had) / 100}`);
      const starts = await run('window.__starts.splice(0)'), gaps = starts.map(([t, f]) => f - t).sort((a, b) => a - b), last = starts.at(-1) ?? [0, 0, 0, 0];
      const row = { what: `sound against picture (${n})`, sounds: starts.length, frame_after_ms_p50: +(gaps[gaps.length >> 1] ?? 0).toFixed(1), frame_after_ms_p95: +(gaps[Math.floor(gaps.length * 0.95)] ?? 0).toFixed(1), base_latency_ms: Math.round(last[2] * 1000), output_latency_ms: Math.round(last[3] * 1000) };
      rows.push(row); console.log('PHONE', JSON.stringify(row)); shot(`flow_${n}_after`);
      ok(starts.length >= 8 && row.frame_after_ms_p95 < 40, `its sounds are begun in the frame that shows it (${row.frame_after_ms_p95} ms before the next)`);
    }
    await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: ears.identifier });
    fs.writeFileSync(`${out}/flow.json`, JSON.stringify({ kind: `REAL PHONE: ${adb('shell', 'getprop', 'ro.product.model')}, Chrome; scripted thumbs; FIXTURE farms`, page, rows }, null, 1));
  }
  if (process.env.UP) {      // the upgrade page alone, on a phone that has done nothing before it: the farm as it stands behind it, then the page, then the farm again. FIXTURE: every upgrade bought
    const full = JSON.parse(await run(`localStorage.getItem('${KEY}')`)); delete full.sum;
    const fixture = JSON.parse(process.env.UP === '1' ? 'null' : fs.readFileSync(process.env.UP, 'utf8')) ?? RULES;
    full.rules.owned = Object.fromEntries(fixture.upgrades.map((u) => [u.id, u.cents.length])); full.rules.tools = { rake: true, vacuum: true, gun: true, rocket: true };
    const more = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(JSON.stringify(full))})` });
    await boot(full.rules.tick); await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: more.identifier }); page = await look(); measure();
    console.log('PHONE', JSON.stringify({ page }));
    for (const n of [1, 2]) {
      await frames(`the farm, turning (${n})`, turning); await lift(9); await wait(300);
      await put(1, W - 60, 118); await wait(60); await lift(1); await wait(2500);
      await frames(`the upgrade page, a finger on it (${n})`, async (i) => { await put(1, 190 + 60 * Math.sin(i / 9), H - 200); await wait(12); }); await lift(1);
      await frames(`the upgrade page, nothing touched (${n})`); if (n === 1) shot('up_page');
      await put(1, W - 58, 58); await wait(60); await lift(1); await wait(800);
    }
  }
  if (process.env.MUSIC) {      // Step 43 (#276): what the phone's page sends to its speakers, written down on its audio thread, while two thumbs play; then Home, and back. The phone itself is silent: this is before its volume
    const hear = async (what, ms) => { await run('window.__take()'); await wait(ms); const b = Buffer.from(await run('window.__take()'), 'base64'), rate = await run('window.__rate || 44100'); const x = new Int16Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
      const row = { what, ...listened(x, rate) }; rows.push(row); console.log('PHONE', JSON.stringify(row)); fs.writeFileSync(`${out}/music_${rows.length}.s16`, Buffer.from(x.buffer)); return row; };
    await wait(2500); const still = await hear('in the game, standing', 8000);
    { const [x, y] = spot.stick(); await put(1, x, y); await put(1, x, y - 90); await put(2, ...spot.strike()); }
    const busy = await hear('in the game, walking and cutting', 12000); await lift(1); await lift(2);
    ok(still.peak > 0.03 && still.holes + busy.holes === 0, `the music is there and never stops for a moment (${still.holes}, ${busy.holes} holes, the longest ${Math.max(still.longest_ms, busy.longest_ms)} ms)`);
    ok(busy.peak < 0.98 && busy.rms > 0.01, `with the blows and the steps on it nothing clips (peak ${busy.peak})`);
    adb('shell', 'input', 'keyevent', 'KEYCODE_HOME'); await wait(2500); const away = await hear('from Home', 4000).catch(() => null);
    adb('shell', 'monkey', '-p', 'com.android.chrome', '-c', 'android.intent.category.LAUNCHER', '1'); await wait(3500); down.clear(); const back = await hear('back again', 6000);
    if (process.env.MUSIC === 'long') {      // the game's piece twice round and a little more, on the phone: it never stops, and the second round is the first
      const parts = []; await run('window.__take()'); for (let i = 0; i < 470; i += 5) { await wait(5000); parts.push(Buffer.from(await run('window.__take()'), 'base64')); }
      const b = Buffer.concat(parts), rate = await run('window.__rate || 44100'), x = new Int16Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)), n = Math.round(228 * rate);
      let k = -1; const at = Math.floor(rate * 4); for (let d = -600; d <= 600; d++) { let xy = 0, xx = 0, yy = 0; for (let i = 0; i < rate; i += 3) { const a = x[at + i], c = x[at + n + d + i] ?? 0; xy += a * c; xx += a * a; yy += c * c; } k = Math.max(k, xy / Math.sqrt(xx * yy || 1)); }
      const row = { what: 'the game\'s piece, on and on', ...listened(x, rate), rounds: +(x.length / n).toFixed(2), alike: +k.toFixed(3) }; rows.push(row); console.log('PHONE', JSON.stringify(row));
      ok(row.holes === 0 && row.rounds > 2, `${row.rounds} times round without a moment's stop`);
    }
    ok((away === null || away.peak === 0) && back.peak > 0.02 && back.holes === 0, `silent from Home, and there again after it (peak ${away?.peak ?? 'the page sleeps'}, ${back.peak})`);
    await frames('with music, turning', turning); await lift(9);
    fs.writeFileSync(`${out}/music.json`, JSON.stringify({ kind: `REAL PHONE: ${adb('shell', 'getprop', 'ro.product.model')}, Chrome; the page's own signal, the phone silent`, page, rows }, null, 1));
  }
  if (!process.env.UP && !process.env.MUSIC && !process.env.FIVE && !process.env.PEN && !process.env.LOCK && !process.env.HELD && !process.env.WORLD && !process.env.ROBOT && !process.env.DROPS && !process.env.FLOW) {
  await frames('hub, the first seconds, turning', turning); await lift(9);
  shot('01_hub');
  // where the page is on the glass: one touch from Android tells. The glass is as large as Android says, turned with the page
  const glass = adb('shell', 'wm', 'size').match(/(\d+)x(\d+)$/).slice(1).map(Number); if (!upright) glass.reverse();
  let k = 1, off = [0, 0];
  const locate = async () => {
    await run(`(() => { window.__at = null; window.__see ??= (addEventListener('touchstart', (e) => { const t = e.touches[0]; window.__at ??= [t.clientX, t.clientY]; }, { capture: true }), 1); })()`);
    adb('shell', 'input', 'tap', String(Math.round(glass[0] * 0.6)), String(Math.round(glass[1] * 0.45))); await wait(500);
    const at = await run('window.__at'); if (!at) return false;
    k = page.dpr; off = [glass[0] * 0.6 - at[0] * k, glass[1] * 0.45 - at[1] * k]; return true;
  };
  const real = (at) => { const [x, y] = turn ? [turn - at[1], at[0]] : at; return [Math.round(x * unit * k + off[0]), Math.round(y * unit * k + off[1])].map(String); };
  ok(await locate(), `a touch of Android's own arrives in the page (its corner is at ${off.map(Math.round)})`);
  // the whole glass: the button works only for a true touch
  const widen = async () => { adb('shell', 'input', 'tap', ...real(spot.wide())); await wait(2500); page = await look(); measure(); };
  const was_tall = page.h, already = await run('document.fullscreenElement !== null');      // the finger that chose the save asks for it too (#256), and a phone may have given it by then
  await widen();
  ok(await run('document.fullscreenElement !== null') && (already || page.h > was_tall), `${already ? 'the finger that chose the save gave the whole glass' : 'the button gives the whole glass'} (${was_tall} -> ${page.h} high, drawn at ${page.canvas})`);
  ok(await locate(), `and touches arrive there (its corner is at ${off.map(Math.round)})`);
  shot('01_whole');
  await frames('hub, whole glass, turning', turning); await lift(9);
  // walk to the corn and cut two plants with both thumbs. The head is turned back by hand
  for (let i = 0; i < 12 && Math.abs(num((s = await flush()).yaw)) > 0.004; i++) { const by = num(s.yaw) / 0.0042; await put(9, W * 0.6, H * 0.3); await put(9, W * 0.6 + Math.max(-300, Math.min(300, by)), H * 0.3); await lift(9); await wait(250); }
  const straight = num(s.yaw);
  { const [x, y] = spot.stick(); await put(1, x, y); await put(1, x, y - 90); await put(2, ...spot.strike()); }
  for (const from = Date.now(); (s = await flush()).harvested < 2 && Date.now() - from < 30000;) await wait(200);
  shot('02_two_thumbs');
  ok(s.harvested >= 2, `two thumbs walk and cut on the phone (tick ${s.tick}, ${s.harvested} plants)`);
  ok(Math.abs(num(s.yaw) - straight) < 0.001, 'and the head has not turned by itself');
  { const f = await felt(); ok(f.includes(9) && f.includes(16), `each blow and each plant asks the phone to shake (${f})`); }
  await lift(1); await frames('at the edge of the field, cutting'); await lift(2); await wait(1200);
  const was = (await flush()).struck_at;
  const [sx, sy] = real(spot.strike());
  adb('shell', 'input', 'swipe', sx, sy, sx, sy, '2500'); s = await flush();
  ok(s.struck_at > was + 60, `a press of Android's own on the hand strikes on and on (${s.struck_at - was} ticks later)`);
  { // Step 14 (after the press above: this walks away from the corn): both thumbs at work, each event of the browser telling only the finger that moved. A debug build also tells what each event said
    const [x, y] = spot.stick(), [hx, hy] = spot.strike(); const y0 = num((await flush()).yaw), p0 = num((await flush()).pitch); const rows0 = await run('window.__touch_traced ?? 0');
    await put(1, x, y); await put(2, hx, hy);
    for (let i = 0; i < 30; i++) { await put(1, x + 80 * Math.cos(i / 4), y + 80 * Math.sin(i / 4)); await put(2, hx + (i % 2) * 3, hy); }
    await wait(300); s = await flush(); const rest = [num(s.yaw) - y0, num(s.pitch) - p0];
    ok(Math.abs(rest[0]) < 0.002 && Math.abs(rest[1]) < 0.002, `walking thumb circling, striking thumb resting: the head stays (${rest.map((v) => v.toFixed(3))})`);
    for (let i = 1; i <= 20; i++) { await put(1, x + 80 * Math.cos(i / 4), y + 80 * Math.sin(i / 4)); await put(2, hx - i * 5, hy); }
    await wait(300); s = await flush(); const turn = [num(s.yaw) - y0 - rest[0], num(s.pitch) - p0 - rest[1]];
    ok(Math.abs(turn[0] - 0.0042 * 84) < 0.04 && Math.abs(turn[1]) < 0.01, `striking thumb dragged by 100 while walking: the head turns as for one finger, less the slip (${turn.map((v) => v.toFixed(3))}, wanted ${(0.0042 * 84).toFixed(3)})`);
    await lift(2); await lift(1); await wait(300); await flush();
    const n = (await run('window.__touch_traced ?? 0')) - rows0, rows = n ? (await run(`(window.__touch_trace ?? []).slice(-${n})`)).filter((r) => r[1] !== '') : [];
    const wrong = rows.filter((r) => Math.hypot(r[5][0] - (r[4][0] - r[3][0]), r[5][1] - (r[4][1] - r[3][1])) > 1.5);
    console.log('PHONE', JSON.stringify({ what: 'two thumbs, traced', events: rows.length, relative_not_the_fingers_own: wrong.length, largest_such: Math.round(wrong.reduce((a, r) => Math.max(a, Math.hypot(r[5][0], r[5][1])), 0)), examples: wrong.slice(0, 2), yaw_resting: +rest[0].toFixed(4), yaw_dragging: +turn[0].toFixed(4) }));
  }
  const [px, py] = real(spot.stop()); adb('shell', 'input', 'tap', px, py); await wait(400);
  const held = (await flush()).tick; await wait(700);
  ok((await flush()).tick === held, 'and one on the pause button pauses'); shot('03_pause');
  // FIXTURE: before the field of 5,000 of the first region by a changed save, all its corn before the eyes, to measure there. (Until 0.1.10 this was the
  // middle of the field of 10,000: that one is behind three gates now, and a save that has the player inside standing corn is set before the house's door.)
  const world = JSON.parse(fs.readFileSync(mapped())), big = world.fields.find((f) => f.size === 5000 && f.region === 'homestead'), door = world.doors[big.id], first = world.doors.f01, other = world.doors.f03;
  const place = Buffer.alloc(16); place.writeInt32LE(9, 0); place.writeFloatLE(door[0], 4); place.writeFloatLE(0, 8); place.writeFloatLE(door[1], 12);
  const save = JSON.parse(await run(`localStorage.getItem('${KEY}')`)); save.rules.pos = { is: 'fixture', bytes: place.toString('base64') }; delete save.sum;
  const fix = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(JSON.stringify(save))})` });
  await boot(save.rules.tick); await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: fix.identifier });
  page = await look(); measure(); await frames('before 5,000 plants, the first seconds, turning', turning); await lift(9);
  await locate(); await widen(); ok(await run('document.fullscreenElement !== null'), `the whole glass again there (${page.canvas})`); shot('04_before_5000');
  await frames('before 5,000 plants, turning', turning); await lift(9);
  await put(2, ...spot.strike()); await frames('before 5,000 plants, cutting'); await lift(2);
  // FIXTURE: with every tool, at the edge of the first field of 3,000: the vacuum through whole corn, then rockets into it
  const cost = await run(`(() => { const ms = []; for (let i = 0; i < 30; i++) { const t = performance.now(); document.dispatchEvent(new Event('visibilitychange')); ms.push(performance.now() - t); } ms.sort((a, b) => a - b); return { letters: localStorage.getItem('${KEY}').length, p50_ms: +ms[15].toFixed(1), max_ms: +ms[29].toFixed(1) }; })()`);
  rows.push({ what: 'a save, written', ...cost }); console.log('PHONE', JSON.stringify(rows.at(-1)));
  for (const [held, what] of [['vacuum', 'mowing whole corn with the vacuum'], ['rocket', 'rockets into whole corn']]) {
    const tooled = JSON.parse(await run(`localStorage.getItem('${KEY}')`)); delete tooled.sum;
    const from = held === 'vacuum' ? first : [other[0], other[1] + 1.0];      // the vacuum before the first field of 3,000, its corn to the north; the rocket before another whole one (the vacuum has cut a way into the first), a metre back
    const edge = Buffer.alloc(16); edge.writeInt32LE(9, 0); edge.writeFloatLE(from[0], 4); edge.writeFloatLE(from[1], 12);
    Object.assign(tooled.rules, { pos: { is: 'fixture', bytes: edge.toString('base64') }, yaw: { is: 'fixture', bytes: Buffer.concat([Buffer.from([3, 0, 1, 0]), Buffer.alloc(8)]).toString('base64') }, tools: { rake: true, vacuum: true, gun: true, rocket: true }, held, corn: 0, owned: { ...(tooled.rules.owned ?? {}), bag: RULES.upgrades.find((u) => u.id === 'bag').cents.length } });      // and the largest bag, empty: with the first one, full at ten, nothing more is cut (#266)
    const more = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(JSON.stringify(tooled))})` });
    const back = await boot(tooled.rules.tick); await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: more.identifier }); page = await look(); measure();
    s = await flush(); const had = s.harvested; ok(s.held === held, `FIXTURE the ${held} is in the hand (playing again after ${back} ms)`);
    await put(9, W * 0.6, H * 0.3); await lift(9); await wait(300);      // a browser lets sound out when the first finger is lifted, and not before
    await heard(); await felt();
    { const [x, y] = spot.stick(); await put(1, x, y); if (held === 'vacuum') await put(1, x, y - 90); await put(2, ...spot.strike()); }
    await frames(what); shot(`05_${held}`);
    if (held === 'rocket') { const [h, f] = [await heard(), await felt()]; ok(f.some((ms) => ms > 50), `a blast is felt (${f})`); ok(h !== null && h[1] > 0.05 && h[1] < 0.95, `and heard, without clipping (rms and peak ${h})`); } await lift(1); await lift(2); await wait(800); s = await flush();
    ok(s.harvested > had + 40, `${s.harvested - had} plants in six seconds`); rows.at(-1).cut = s.harvested - had;
  }
  { // FIXTURE: every upgrade bought, so that the whole tree is on the glass: the most draw calls of any screen, and nothing else moves there
    const full = JSON.parse(await run(`localStorage.getItem('${KEY}')`)); delete full.sum;
    full.rules.owned = Object.fromEntries(RULES.upgrades.map((u) => [u.id, u.cents.length]));
    const more = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('${KEY}', ${JSON.stringify(JSON.stringify(full))})` });
    await boot(full.rules.tick); await cdp('Page.removeScriptToEvaluateOnNewDocument', { identifier: more.identifier }); page = await look(); measure();
    await put(9, W * 0.6, H * 0.3); await lift(9); await wait(300);
    await put(1, W - 60, 118); await wait(60); await lift(1); await wait(2500); const was = JSON.stringify((await flush()).walked);
    await frames('the upgrade screen, every upgrade bought', async (i) => { await put(1, 190 + 60 * Math.sin(i / 9), H - 200); await wait(12); }); await lift(1); shot('05_upgrades');
    s = await flush(); ok(Object.keys(s.owned).length === Object.keys(full.rules.owned).length && JSON.stringify(s.walked) === was, `FIXTURE the whole tree is open (${Object.keys(s.owned).length} upgrades; a thumb on the stick walks nowhere: ${was})`);
    await put(1, W - 58, 58); await wait(60); await lift(1); await wait(800);
  }
  // the phone's own Home button in the middle of play, eight seconds elsewhere, and back. Nothing here asks the game to save: it has to by itself
  const kept = () => run(`(() => { const r = JSON.parse(localStorage.getItem('${KEY}')).rules; return { tick: r.tick, harvested: r.harvested, corn: r.corn, state: document.visibilityState }; })()`);
  s = await flush(); await wait(1500);
  { const [x, y] = spot.stick(); await put(1, x, y); await put(1, x + 90, y); } await wait(600);
  await heard(); await wait(400); const before = await heard();
  adb('shell', 'input', 'keyevent', 'KEYCODE_HOME'); await wait(3000); const gone = await kept(); await heard(); await wait(5000); const still = await kept(); const away = await heard();
  adb('shell', 'monkey', '-p', 'com.android.chrome', '-c', 'android.intent.category.LAUNCHER', '1'); await wait(2500); down.clear();
  const seen = await run('document.visibilityState'); const woke = await flush(); await wait(1000); const later = await flush(); shot('06_back');
  rows.push({ what: 'Home and back', saved_by_itself_ticks_later: gone.tick - s.tick, ticks_while_away: still.tick - gone.tick, ticks_on_the_way_back: woke.tick - still.tick, ticks_in_the_next_second: later.tick - woke.tick }); console.log('PHONE', JSON.stringify(rows.at(-1)));
  ok(gone.state === 'hidden' && gone.tick > s.tick + 60, 'the game saved by itself when the phone went Home');
  ok(seen === 'visible' && still.tick === gone.tick && woke.tick - still.tick < 60 * 4, 'no time passed while it was away');
  ok(before !== null && before[1] > 0 && (away === null || away[1] === 0), `the farm is heard until then, and not from Home (peak ${before?.[1]}, then ${away === null ? 'the speakers sleep' : away[1]})`);
  ok(woke.harvested === gone.harvested && woke.corn === gone.corn, 'and everything is there');
  }
  ok(errors.length === 0, `no error in the console ${JSON.stringify(errors.slice(0, 3))}`);
  fs.writeFileSync(`${out}/phone.json`, JSON.stringify({ page, first_ms: first, rows }, null, 2));
} catch (e) { ok(false, String(e.stack ?? e));
  try { fs.writeFileSync(`${out}/99_when_it_failed.png`, execFileSync('adb', ['exec-out', 'screencap', '-p'], { maxBuffer: 1 << 26 })); console.log('PHONE in front then:', adb('shell', 'dumpsys', 'window').match(/mCurrentFocus=.*/)?.[0]); } catch {}      // what was on the glass, and whose it was
  // a page that hangs in a loop of its own keeps one processor busy; one that the phone has put to sleep, or whose line to this computer is cut, does not
  try { console.log('PHONE busiest then:', adb('shell', 'top', '-b', '-n', '1', '-m', '12').split('\n').filter((l) => /chrome|sandboxed|CPU/i.test(l)).slice(0, 7).map((l) => l.trim().replace(/\s+/g, ' ')).join(' | ')); } catch {}
  // the phone writes a line for every frame it puts on the glass: whether the game went on drawing while the page said nothing (2026-12-29: it did, at 60 a second)
  try { const drawn = adb('shell', 'logcat', '-d', '-t', '3000', '-v', 'time').split('\n').filter((l) => /gatherBufferInfo/.test(l)); console.log(`PHONE frames put on the glass lately: ${drawn.length}, from ${drawn[0]?.slice(6, 18)} to ${drawn.at(-1)?.slice(6, 18)}`); } catch {}
  try { console.log('PHONE asked again:', await Promise.race([ask('[1 + 1, document.visibilityState, performance.now() | 0]').then(JSON.stringify), new Promise((r) => setTimeout(() => r('still no answer after 8 s'), 8000))])); } catch (e2) { console.log('PHONE asked again:', String(e2)); }
} finally {
  if (session) await new Promise((r) => { ws.send(JSON.stringify({ id: 1e6, sessionId: session, method: 'Storage.clearDataForOrigin', params: { origin: `http://localhost:${port}`, storageTypes: 'all' } })); setTimeout(r, 600); });
  if (target) { ws.send(JSON.stringify({ id: 1e6 + 1, method: 'Target.closeTarget', params: { targetId: target } })); await wait(600); }
  // and once more by Chrome's own list, over a line that is laid anew: the first one may be the one that was cut. What is still open is said, so that no note claims otherwise
  try { adb('forward', `tcp:${dev}`, 'localabstract:chrome_devtools_remote'); const open_still = (await tabs()).filter(mine);
    for (const t of open_still) await fetch(`http://127.0.0.1:${dev}/json/close/${t.id}`).catch(() => null);
    await wait(500); const left = (await tabs()).filter(mine); console.log(left.length ? `PHONE TAB LEFT OPEN: ${left.map((t) => t.url).join(' ')}` : `PHONE no tab of this game is left open${open_still.length ? ` (${open_still.length} had to be closed by Chrome's own list)` : ''}`);
  } catch (e) { console.log(`PHONE TAB LEFT OPEN, perhaps: Chrome's list could not be read (${String(e).slice(0, 80)})`); }
  ws?.close(); adb('reverse', '--remove', `tcp:${port}`); adb('forward', '--remove', `tcp:${dev}`); server.close();
}
end();
