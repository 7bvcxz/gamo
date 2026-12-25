// Step 24 acceptance: the editor modules on the actual reference, in Chromium, with the CLI beside them. A data edit
// per supported family is previewed, applied, seen by the engine and the CLI, and undone to the same bytes; invalid
// data is refused before it can be applied; families the game does not declare are said; assets and animation are
// inspected; entities are drawn over the runtime's frame; ten consecutive frames are shown with their ticks and hashes;
// the layout neither overlaps nor clips at the supported viewports. Writes checks.json and screenshots to <out>.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/editor-modules-e2e.mjs <out dir>
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync, spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';
import { readPng, diffIn } from '../../tests/helpers/png.mjs';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..'); const REPO = path.dirname(STUDIO);
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-mod-e2e-'))); fs.mkdirSync(out, { recursive: true });
const home = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-mod-home-'));
const env = { ...process.env, GAMO_STUDIO_HOME: home };
const cli = (id, input = {}, allow = []) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson', ...(allow.length ? ['--allow', allow.join(',')] : [])], { encoding: 'utf8', env, timeout: 600000 }); return JSON.parse(r.stdout.trim().split('\n').at(-1)); };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? ` — ${JSON.stringify(detail).slice(0, 400)}` : ''}\n`); };
const REF = 'gamo-studio-reference-sandbox';
const DATA = path.join(STUDIO, 'reference', 'sandbox', 'data', 'content.json'); const STRINGS = path.join(STUDIO, 'reference', 'sandbox', 'data', 'strings.json');
const DATA0 = fs.readFileSync(DATA); const STRINGS0 = fs.readFileSync(STRINGS);
function editor(args) {
  const p = spawn(process.execPath, [path.join(STUDIO, 'bin', 'gstudio-editor'), ...args], { env, stdio: ['ignore', 'pipe', 'pipe'] });
  return new Promise((ok, no) => { let b = ''; p.stdout.on('data', (d) => { b += d; const i = b.indexOf('\n'); if (i >= 0) { const j = JSON.parse(b.slice(0, i)); ok({ proc: p, url: j.url, close: () => new Promise((r) => { p.once('exit', r); p.kill('SIGTERM'); }) }); } }); p.once('exit', (c) => no(new Error(`the editor exited ${c}`))); });
}
const playerX = (sid) => Number(cli('state.get', { session: sid, select: 'player.x' }).result?.value ?? cli('state.get', { session: sid }).result.state.player.x);
async function walk(sid) { cli('input.batch', { session: sid, inputs: [{ action: 'move_right', kind: 'hold', tick: String(Number(cli('state.get', { session: sid }).result.tick) + 1), hold_ticks: 30 }] }); const x0 = Number(cli('state.get', { session: sid }).result.state.player.x); cli('time.advance', { session: sid, ticks: 31 }); return Number(cli('state.get', { session: sid }).result.state.player.x) - x0; }

let browser; let ed; const started = [];
try {
  check('the gateway daemon starts', cli('daemon.start').ok);
  ed = await editor(['--write', '--allow', 'authoring']);
  browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await (await browser.newContext({ viewport: { width: 1400, height: 900 } })).newPage();
  const errors = []; page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); }); page.on('pageerror', (e) => errors.push(String(e.message)));
  await page.goto(ed.url); await page.waitForFunction(() => document.getElementById('status').textContent === 'ready', null, { timeout: 60000 });
  await page.selectOption('#project', REF); await page.selectOption('#runtime', 'native-rendered'); await page.click('#start');
  await page.waitForFunction(() => /session-/.test(document.getElementById('session-label').textContent), null, { timeout: 300000 });
  const sid = (await page.textContent('#session-label')).replace(/^.*— /, '').trim(); started.push(sid);
  const before = await walk(sid); check('baseline: 30 ticks of walking at the shipped speed', Math.abs(before - 90) < 2, before);
  // ---- tools & abilities: the player's speed, previewed, applied, seen by the engine and the CLI, undone
  const mod = async (id) => { await page.click(`#mod-tabs [data-mod="${id}"]`); await page.waitForFunction((m) => document.querySelector(`#mod-tabs [data-mod="${m}"]`).getAttribute('aria-selected') === 'true' && !/loading/.test(document.getElementById('mod-body').textContent) && document.getElementById('mod-body').textContent.trim().length > 20, id, { timeout: 60000 }); await page.waitForTimeout(300); };
  await mod('abilities');
  const speedInput = await page.$('label:text-is("content:/player/speed_px_s")'); const forId = await speedInput.getAttribute('for');
  await page.fill(`#${forId}`, '240'); await page.dispatchEvent(`#${forId}`, 'change');
  await page.click('#plan-abilities'); await page.waitForFunction(() => /"ok": true/.test(document.getElementById('diff-abilities').textContent), null, { timeout: 30000 });
  check('a data edit is previewed with its diff before anything is written', /speed_px_s/.test(await page.textContent('#diff-abilities')) && Buffer.compare(fs.readFileSync(DATA), DATA0) === 0);
  check('the GUI shows the CLI of the preview', /^gstudio content\.plan --json /.test(await page.textContent('#cli')));
  await page.click('#apply-abilities'); await page.waitForFunction(() => /applied/.test(document.getElementById('diff-abilities').textContent), null, { timeout: 30000 });
  check('applied: the CLI reads 240', cli('content.get', { project: REF, path: '/player/speed_px_s' }).result.value === 240);
  const rs = cli('session.restart', { session: sid }); check('the session restarts from a fresh copy to see it (takes effect: restart)', rs.ok, rs.error);
  const sid2 = rs.result?.session ?? sid; started.push(sid2);
  // the CLI restarted it, so it is a new session the editor did not start: the GUI attaches it on purpose (its Attach button) and follows it
  await page.evaluate(async (s) => { await api('/api/attach', { method: 'POST', body: JSON.stringify({ session: s }) }); await health(); select(s); }, sid2);
  const after = await walk(sid2); check('the engine plays the new speed: 30 ticks walk 120 px', Math.abs(after - 120) < 2, after);
  await page.screenshot({ path: path.join(out, 'abilities.png') });
  await page.click('#undo-abilities'); await page.waitForSelector('#confirm-undo-abilities', { timeout: 30000 });
  check('Undo says what it will revert before it does (the module\'s own last apply, its reason and change)', /this module's last apply/.test(await page.textContent('#diff-abilities')) && /speed_px_s\s+180 → 240/.test(await page.textContent('#diff-abilities')) && Buffer.compare(fs.readFileSync(DATA), DATA0) !== 0, await page.textContent('#diff-abilities'));
  await page.click('#confirm-undo-abilities'); await page.waitForFunction(() => /reverted/.test(document.getElementById('diff-abilities').textContent), null, { timeout: 30000 });
  check('undo restores the data file byte for byte', Buffer.compare(fs.readFileSync(DATA), DATA0) === 0);
  const hist = cli('content.history', { project: REF, limit: 5 }).result.entries;
  check('the audit holds the apply and its undo, with their reasons', hist.length >= 2 && hist.some((h) => /edited in the editor/.test(JSON.stringify(h))) && hist.some((h) => /undone in the editor/.test(JSON.stringify(h))), hist.slice(0, 2));
  // ---- world: an invalid rectangle is refused before apply
  await mod('world');
  const rectLabel = await page.$('label:text-is("content:/levels/0/blocks/0/rect")'); const rid = await rectLabel.getAttribute('for');
  await page.fill(`#${rid}`, '[300,0,40,400]'); await page.dispatchEvent(`#${rid}`, 'change'); await page.click('#plan-world');
  await page.waitForFunction(() => /out_of_bounds|leaves the area/.test(document.getElementById('diff-world').textContent), null, { timeout: 30000 });
  check('invalid data is refused at preview, and apply stays disabled', await page.isDisabled('#apply-world'));
  const forced = cli('content.apply', { project: REF, changes: [{ path: '/levels/0/blocks/0/rect', value: [300, 0, 40, 400] }], expected_revision: cli('content.get', { project: REF }).result.revision, reason: 'forced' }, ['authoring']);
  check('and the same change through the CLI is refused too', !forced.ok || forced.result?.ok === false || forced.result?.applied === false, forced.error ?? forced.result?.problems);
  check('the data file is untouched', Buffer.compare(fs.readFileSync(DATA), DATA0) === 0);
  await page.click('#discard-world'); check('the refused edit is discarded, the field shows the data again', (await page.inputValue(`#${rid}`)) === '[300,140,40,80]', await page.inputValue(`#${rid}`));
  const ov = await page.evaluate(() => { const c = document.getElementById('world-ov'); const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i]) n += 1; return n; });
  check('entities and collision rectangles are drawn over the runtime frame', ov > 200, ov);
  // ---- UI & localization: a string, applied and undone
  await mod('ui');
  const toast = await page.$('label:text-is("strings:/strings/coin_toast")'); const tid = await toast.getAttribute('for');
  await page.fill(`#${tid}`, '+1 coin!'); await page.dispatchEvent(`#${tid}`, 'change'); await page.click('#plan-ui');
  await page.waitForFunction(() => /"ok": true/.test(document.getElementById('diff-ui').textContent), null, { timeout: 30000 }); await page.click('#apply-ui');
  await page.waitForFunction(() => /applied/.test(document.getElementById('diff-ui').textContent), null, { timeout: 30000 });
  check('a localized string is changed through the strings file', JSON.parse(fs.readFileSync(STRINGS, 'utf8')).strings.coin_toast === '+1 coin!');
  await page.click('#undo-ui'); await page.waitForSelector('#confirm-undo-ui', { timeout: 30000 }); await page.click('#confirm-undo-ui'); await page.waitForFunction(() => /reverted/.test(document.getElementById('diff-ui').textContent), null, { timeout: 30000 });
  check('and undone byte for byte', Buffer.compare(fs.readFileSync(STRINGS), STRINGS0) === 0);
  // ---- CLI parity the other way: a CLI change is what the module shows
  const rev = cli('content.get', { project: REF }).result.revision;
  const ca = cli('content.apply', { project: REF, changes: [{ path: '/player/dash_ticks', value: 7 }], expected_revision: rev, reason: 'from the CLI' }, ['authoring']);
  await mod('economy'); await mod('abilities');
  const dashVal = await page.inputValue(`#${await (await page.$('label:text-is("content:/player/dash_ticks")')).getAttribute('for')}`);
  check('a change made with the CLI is what the module shows', ca.ok && dashVal === '7', { ok: ca.ok, dashVal });
  cli('content.revert', { project: REF, transaction: ca.result.transaction, expected_revision: cli('content.get', { project: REF }).result.revision, reason: 'test cleanup' }, ['authoring']);
  check('reverted from the CLI, the file is the original again', Buffer.compare(fs.readFileSync(DATA), DATA0) === 0);
  // ---- families the game does not declare are said
  await mod('economy');
  check('economy: undeclared families (upgrades, talents, robots, production) are said, not hidden', /upgrades, talents, robots, production/.test(await page.textContent('#mod-body')));
  await mod('audio'); check('audio: buses and FX timing are said to be undeclared', !!(await page.$('[data-unsupported="audio-buses"]')));
  // a data change takes effect when the game builds its scene: the CLI restarts the session, the GUI attaches and follows it
  let cur = sid2;
  const restartFollow = async () => { const r = cli('session.restart', { session: cur }); started.push(r.result.session); cur = r.result.session; await page.evaluate(async (s) => { await api('/api/attach', { method: 'POST', body: JSON.stringify({ session: s }) }); await health(); select(s); }, cur); return cur; };
  const framePng = (s) => { const f = cli('capture.frame', { session: s }).result; return readPng(path.join(home, 'runs', s, f.path)); };
  const planApply = async (fam, label, value) => {
    const fid = await (await page.$(`label:text-is("${label}")`)).getAttribute('for'); await page.fill(`#${fid}`, value); await page.dispatchEvent(`#${fid}`, 'change');
    await page.click(`#plan-${fam}`); await page.waitForFunction((f) => /"ok": true/.test(document.getElementById(`diff-${f}`).textContent), fam, { timeout: 30000 });
    await page.click(`#apply-${fam}`); await page.waitForFunction((f) => /applied/.test(document.getElementById(`diff-${f}`).textContent), fam, { timeout: 30000 });
  };
  const undo = async (fam) => { await page.click(`#undo-${fam}`); await page.waitForSelector(`#confirm-undo-${fam}`, { timeout: 30000 }); await page.click(`#confirm-undo-${fam}`); await page.waitForFunction((f) => /reverted/.test(document.getElementById(`diff-${f}`).textContent), fam, { timeout: 30000 }); };
  // ---- world: a coin moved in the data is where the engine puts it, and back
  await mod('world'); await planApply('world', 'content:/levels/0/coins/0/at', '[120,300]'); await restartFollow();
  const coin = (cli('entity.list', { session: cur, limit: 200 }).result.items ?? []).find((e) => e.id === 'coin:Coin0');   // the adapter names coins by their index in the level's data: coin-1a is Coin0
  await page.click('#step'); await page.waitForFunction(() => /^time\.advance: /.test(document.getElementById('status').textContent), null, { timeout: 30000 }); check('a session of changed data says so on the status line, as the command line does', /conformance: stale/.test(await page.textContent('#status')), await page.textContent('#status'));
  check('world: a coin moved in the data stands there in the engine', coin && Math.round(coin.summary.x) === 120 && Math.round(coin.summary.y) === 300, coin);
  await mod('world'); await undo('world'); check('world: undone byte for byte', Buffer.compare(fs.readFileSync(DATA), DATA0) === 0);
  // ---- UI: the button's label, rendered by the engine, changed and back
  await restartFollow(); const A = framePng(cur);
  await mod('ui'); await planApply('ui', 'strings:/strings/dash_button', 'BOOST'); await restartFollow(); const B = framePng(cur);
  await mod('ui'); await undo('ui'); await restartFollow(); const C = framePng(cur);
  const BOX = [500, 320, 639, 359]; const dAB = diffIn(A, B, BOX); const dAC = diffIn(A, C, BOX);
  check('UI: the label the data names is drawn differently by the engine, and the same again after undo', dAB > 30 && dAC === 0 && Buffer.compare(fs.readFileSync(STRINGS), STRINGS0) === 0, { dAB, dAC });
  // ---- economy: a coin's value, seen in legal play through the gateway (play.run reads the working data)
  const coinsAt = () => { const r = cli('play.run', { project: REF, policy: 'collector', seed: 2, max_ticks: 70 }); return r.result?.metrics?.resources?.find((x) => x.path === 'coins')?.end; };
  const base = coinsAt(); await mod('economy'); await planApply('economy', 'content:/items/0/value', '2'); const doubled = coinsAt();
  check('economy: a coin worth 2 in the data is worth 2 in play (one coin by tick 70)', base === 1 && doubled === 2, { base, doubled });
  // one module's Undo never reverts another's change (review M-1)
  await mod('ui'); await page.click('#undo-ui'); await page.waitForFunction(() => /nothing of UI and localization to undo/.test(document.getElementById('diff-ui').textContent), null, { timeout: 30000 });
  check('UI\'s Undo does not touch the Economy change', cli('content.get', { project: REF, path: '/items/0/value' }).result.value === 2);
  // after a reload the module finds its change in the history, and says so before reverting it
  await page.reload(); await page.waitForFunction(() => document.getElementById('status').textContent === 'ready', null, { timeout: 60000 });
  await page.selectOption('#project', REF); await page.evaluate((s) => select(s), cur);
  await mod('economy'); await page.click('#undo-economy'); await page.waitForSelector('#confirm-undo-economy', { timeout: 30000 });
  check('after a reload, Economy\'s Undo finds its change in the history and names it', /from the history/.test(await page.textContent('#diff-economy')) && /items\/0\/value\s+1 → 2/.test(await page.textContent('#diff-economy')), await page.textContent('#diff-economy'));
  await page.click('#confirm-undo-economy'); await page.waitForFunction(() => /reverted/.test(document.getElementById('diff-economy').textContent), null, { timeout: 30000 });
  check('economy: undone byte for byte', Buffer.compare(fs.readFileSync(DATA), DATA0) === 0);
  // a value with markup, typed into a field, is text in the preview and nowhere an element (review M-6)
  await mod('ui'); { const fid = await (await page.$('label:text-is("strings:/strings/coin_toast")')).getAttribute('for'); await page.fill(`#${fid}`, '<img src=x id=pwnmod>'); await page.dispatchEvent(`#${fid}`, 'change'); }
  await page.click('#plan-ui'); await page.waitForFunction(() => /pwnmod/.test(document.getElementById('diff-ui').textContent), null, { timeout: 30000 });
  await mod('economy'); await mod('ui');
  check('markup typed into a field stays text (preview, the field after re-render)', !(await page.$('#pwnmod')) && (await page.$$eval('input', (is) => is.some((i) => i.value === '<img src=x id=pwnmod>'))));
  await page.click('#discard-ui');
  // ---- assets: provenance, a grid the checks reject, a pack the engine draws where the spec says
  await mod('assets'); check('assets: the landmark image the data names is inspected (24×12)', /24×12/.test(await page.textContent('#mod-body')));
  const fillA = async (o) => { for (const [k, v] of Object.entries(o)) await page.fill(`#${k}`, v); };
  await fillA({ 'as-name': 'landmark', 'as-license': 'Studio reference (repository)', 'as-origin': 'gamo-studio/reference/sandbox' });
  await page.click('#as-import'); await page.waitForFunction(() => /imported landmark v\d/.test(document.getElementById('status').textContent), null, { timeout: 60000 });
  await page.click('#as-slice'); await page.waitForFunction(() => document.querySelectorAll('#as-cells tr[data-cell]').length === 2, null, { timeout: 60000 });
  await page.click('#as-validate'); await page.waitForFunction(() => /accepted, \d+ rejected/.test(document.getElementById('status').textContent), null, { timeout: 60000 });
  check('assets: the provenance table follows each step (imported, sliced, checked)', /landmark/.test(await page.textContent('#asset-sets')) && /sliced · 0 \/ 2/.test(await page.textContent('#asset-sets')), await page.textContent('#asset-sets'));
  check('assets: each cell keeps the rectangle the slice gave it beside its verdict', /\[12,0,12,12\]/.test(await page.textContent('#as-cells')));
  check('assets: cells that run into each other are rejected, with the reason shown per cell', (await page.$$('#as-cells tr.bad')).length === 2 && /overlap/.test(await page.textContent('#as-cells')));
  await fillA({ 'as-path': 'quadrillion-corn/assets/art/gridpack/02_tool_icons.png', 'as-name': 'tool-icons', 'as-license': 'owner-supplied (read-only test pack)', 'as-origin': 'QC_GridPack_v03.zip via quadrillion-corn', 'as-manifest': 'quadrillion-corn/assets/art/gridpack/tool_icons.json', 'as-cell': 'icon128' });
  await page.click('#as-import'); await page.waitForFunction(() => /imported tool-icons/.test(document.getElementById('status').textContent), null, { timeout: 60000 });
  await page.click('#as-slice'); await page.waitForFunction(() => document.querySelectorAll('#as-cells tr[data-cell]').length === 11, null, { timeout: 60000 });
  await page.click('#as-validate'); await page.waitForFunction(() => /11 accepted, 0 rejected/.test(document.getElementById('status').textContent), null, { timeout: 120000 });
  await page.click('#as-pack'); await page.waitForFunction(() => /packed 11 sprites/.test(document.getElementById('status').textContent), null, { timeout: 120000 });
  await fillA({ 'as-sprite': 'hand', 'as-scale': '0.5', 'as-pos': '[300,60]' }); await page.click('#as-preview');
  await page.waitForFunction(() => document.getElementById('as-verdict') && document.getElementById('as-after')?.naturalWidth > 0, null, { timeout: 120000 });
  const spriteDiff = await page.evaluate(() => {   // the engine's picture differs from the one before it inside the sprite's box, and only a little outside it
    const px = (img) => { const c = document.createElement('canvas'); c.width = img.naturalWidth; c.height = img.naturalHeight; const g = c.getContext('2d'); g.drawImage(img, 0, 0); return g.getImageData(0, 0, c.width, c.height).data; };
    const a = px(document.getElementById('as-before')); const b = px(document.getElementById('as-after')); const [x, y, w, h] = JSON.parse(document.getElementById('as-verdict').dataset.expected).map(Math.round);
    let inside = 0; for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) { const o = (j * 640 + i) * 4; if (a[o] !== b[o] || a[o + 1] !== b[o + 1] || a[o + 2] !== b[o + 2]) inside += 1; }
    return { inside, area: w * h };
  });
  check('assets: the engine\'s "after" picture shows the sprite in its box (it differs from "before" there)', spriteDiff.inside > spriteDiff.area * 0.2, spriteDiff);
  check('assets: a packed sprite drawn by the engine lands where and as large as the spec says, margins untouched', /where and as large as the spec says · margins transparent/.test(await page.textContent('#as-verdict')) && (await page.$eval('#as-after', (i) => i.naturalWidth)) === 640, await page.textContent('#as-verdict'));
  await page.screenshot({ path: path.join(out, 'assets.png'), fullPage: true });
  await mod('assets'); const prov = await page.textContent('#asset-sets');
  check('assets: provenance — each set with its version, licence, origin and source hash', /tool-icons/.test(prov) && /owner-supplied/.test(prov) && /QC_GridPack_v03\.zip/.test(prov) && /landmark/.test(prov) && /11 \/ 0 · packed/.test(prov), prov.slice(0, 300));
  check('assets: the game folder the art came from is untouched', spawnSync('git', ['-C', REPO, 'status', '--porcelain', '--', 'quadrillion-corn'], { encoding: 'utf8' }).stdout.trim() === '');
  // ---- animation: define from the data's draft, the timeline, the pixels, the engine
  await mod('animation');
  const draft = JSON.parse(await page.inputValue('#an-def'));
  check('animation: the draft comes from the game\'s data (the landmark: 2 frames of 12×12)', draft.clip === 'beacon' && draft.frames.length === 2 && draft.frames[1].rect.join() === '12,0,12,12', draft);
  draft.facing_source = 'a symmetric landmark: either way is the same'; await page.fill('#an-def', JSON.stringify(draft, null, 1));
  await page.click('#an-define'); await page.waitForFunction(() => document.querySelectorAll('#an-timeline .anim-frame').length === 2, null, { timeout: 60000 });
  check('animation: the new clip is listed at once', /beacon/.test(await page.textContent('#clips')) && /2 frames · 30 ticks/.test(await page.textContent('#clips')));
  check('animation: the timeline shows each frame\'s ticks and anchor', /15 ticks/.test(await page.textContent('#an-timeline')) && /anchor \[6,6\]/.test(await page.textContent('#an-timeline')));
  await page.click('#an-validate'); await page.waitForFunction(() => !!document.getElementById('an-verdict'), null, { timeout: 60000 });
  check('animation: validation from the pixels answers per frame', /validate: (ok|problems)/.test(await page.textContent('#an-verdict')));
  await page.click('#an-capture'); await page.waitForFunction(() => [...document.querySelectorAll('#an-sheets img.sheet')].filter((i) => i.naturalWidth > 0).length === 2, null, { timeout: 240000 });
  const faces = await page.evaluate(() => { const [a, b] = [...document.querySelectorAll('#an-sheets img.sheet')].map((img) => { const c = document.createElement('canvas'); c.width = img.naturalWidth; c.height = img.naturalHeight; c.getContext('2d').drawImage(img, 0, 0); return { w: c.width, d: c.getContext('2d').getImageData(0, 0, c.width, c.height).data }; }); let diff = 0; if (a.d.length === b.d.length) for (let k = 0; k < a.d.length; k += 4) if (a.d[k] !== b.d[k] || a.d[k + 1] !== b.d[k + 1] || a.d[k + 2] !== b.d[k + 2]) diff += 1; return { w: a.w, same_size: a.d.length === b.d.length, diff }; });
  check('animation: the engine draws the clip in both facings, a contact sheet each (review M-4)', faces.w > 0 && faces.same_size, faces);
  await page.fill('#an-node', 'Beacon');
  await page.click('#an-observe'); await page.waitForFunction(() => !!document.getElementById('an-observed'), null, { timeout: 180000 });
  check('animation: observed in the engine, tick by tick, the frame, pixels and place the clip says', /at every tick/.test(await page.textContent('#an-observed')), await page.textContent('#an-observed'));
  await page.screenshot({ path: path.join(out, 'animation.png'), fullPage: true });
  // ---- the 10-frame evidence viewer
  await mod('qa'); await page.click('#ev-cap');
  await page.waitForFunction(() => document.querySelectorAll('#strip img').length >= 10, null, { timeout: 120000 });
  const strip = await page.$$eval('#strip figcaption', (f) => f.map((x) => Number(x.textContent)));
  const realImgs = await page.$$eval('#strip img', (is) => is.filter((i) => i.naturalWidth === 640).length);
  check('ten consecutive frames of the runtime, each with its tick', strip.length >= 10 && strip.every((t, i) => i === 0 || t === strip[i - 1] + 1) && realImgs >= 10, { strip, realImgs });
  const pics = await page.evaluate(() => { const hash = (img) => { const c = document.createElement('canvas'); c.width = img.naturalWidth; c.height = img.naturalHeight; c.getContext('2d').drawImage(img, 0, 0); const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let h = 0; for (let k = 0; k < d.length; k += 7) h = (h * 31 + d[k]) >>> 0; return h; }; const t = [...document.querySelectorAll('#strip img')].map(hash); return { distinct: new Set(t).size, n: t.length, big_is_first: hash(document.getElementById('ev-big')) === t[0] }; });
  check('the pictures are the ticks\' own: they differ frame to frame, and the large view is the selected one (review M-6)', pics.distinct >= pics.n - 1 && pics.big_is_first, pics);
  check('each frame says its tick, frame id and hash', /tick \d+ · frame id \S+ · [0-9a-f]{12}/.test(await page.textContent('#ev-at')));
  await page.click('#ev-next'); check('stepping through the frames', /frame 2\//.test(await page.textContent('#ev-at')));
  await page.screenshot({ path: path.join(out, 'evidence.png'), fullPage: true });
  // ---- QA: a recorded run's checks and evidence; a scenario's definition, validation and reports (review M-3)
  const qr = cli('qa.run', { project: REF, checks: ['visual/landmark-observed'], label: 'editor modules acceptance' });
  check('a QA run to look at (the landmark observed)', qr.ok && qr.result.gate?.status === 'passed', qr.error ?? qr.result?.gate);
  await mod('qa'); await page.click(`#qa-runs [data-run="${qr.result.run}"]`); await page.waitForSelector('#qa-run-head', { timeout: 30000 });
  check('the run\'s checks and statuses are shown', /passed/.test(await page.textContent('#qa-run')) && /visual\/landmark-observed/.test(await page.textContent('#qa-run')));
  await page.click('#qa-run [data-art]'); await page.waitForSelector('#qa-evidence-text, #qa-evidence-img', { timeout: 30000 });
  check('its evidence opens, hash-checked (qa.artifact)', /"frames"/.test(await page.textContent('#qa-evidence')) && /^gstudio qa\.artifact --json /.test(await page.textContent('#cli')));
  await page.click('#scenarios [data-scenario]'); await page.waitForFunction(() => /"valid"/.test(document.getElementById('scenario-view').textContent), null, { timeout: 30000 });
  check('a scenario shows its definition, its validation and its last reports', /"inputs"/.test(await page.textContent('#scenario-view')) && /"last_reports"/.test(await page.textContent('#scenario-view')));
  await mod('audio'); await page.click(`[data-open-run="${qr.result.run}"]`); await page.waitForSelector('#qa-run-head', { timeout: 30000 });
  check('Audio opens a QA run in the QA module', (await page.textContent('#qa-run-head')).includes(qr.result.run));
  // ---- World: the markers stand on the engine's entities (review M-6)
  await mod('world'); await page.waitForFunction(() => { const c = document.getElementById('world-ov'); return c.getContext('2d').getImageData(0, 0, c.width, c.height).data.some((v, k) => k % 4 === 3 && v > 0); }, null, { timeout: 30000 });
  const ents = (cli('entity.list', { session: cur, limit: 200 }).result.items ?? []).filter((e) => typeof e.summary?.x === 'number' && e.summary.x >= 9 && e.summary.y >= 9 && e.summary.x < 631 && e.summary.y < 351);
  const onEnt = await page.evaluate((es) => { const g = document.getElementById('world-ov').getContext('2d'); return es.map((e) => ({ id: e.id, left: g.getImageData(Math.round(e.summary.x) - 8, Math.round(e.summary.y), 1, 1).data[3] > 0, center: g.getImageData(Math.round(e.summary.x), Math.round(e.summary.y), 1, 1).data[3] })); }, ents);
  check('every entity marker is drawn at the entity\'s position', onEnt.length >= 3 && onEnt.every((x) => x.left), onEnt);
  // ---- and for games of another shape, whose entities say where they are in other words (the final audit's M5): a portrait game on its canvas, a camera over a world
  for (const [id, least] of [['bubble-wrap-empire', 3], ['motorio', 1], ['quadrillion-corn', 1]]) {   // Corn's farmer is in units of its rules: said, and marked nowhere (recheck N3)
    const was = await page.textContent('#session-label'); await page.selectOption('#project', id); await page.click('#start'); await page.waitForFunction((o) => document.getElementById('session-label').textContent !== o, was, { timeout: 300000 }); const s2 = (await page.textContent('#session-label')).replace(/^.*— /, '').trim(); started.push(s2);
    if (id === 'motorio') { const made = [cli('game.motorio.new_world', { session: s2, seed: 4207 }, ['fixture']), cli('game.motorio.situation', { session: s2, name: 'starter_factory' }, ['fixture']), cli('time.advance', { session: s2, ticks: 60 })]; if (made.some((e) => !e.ok)) check('motorio stands in its starter factory', false, made.find((e) => !e.ok).error); }
    await mod('world'); await page.waitForFunction(() => /entities marked|entity.list:/.test(document.getElementById('world-count').textContent), null, { timeout: 60000 }); await page.waitForTimeout(400); await page.locator('.overlay').screenshot({ path: path.join(out, `world-${id}.png`) });
    const said = await page.textContent('#world-count'); const f = cli('capture.frame', { session: s2 }).result; const l = cli('entity.list', { session: s2, limit: 500 }).result; const at = (e) => { const t = f.to_image[l.spaces[e.kind] ?? 'world']; const x = e.summary?.x ?? e.x; const y = e.summary?.y ?? e.y; return [t[0] * x + t[2] * y + t[4], t[1] * x + t[3] * y + t[5]]; };
    const own = l.items.filter((e) => l.spaces[e.kind] === 'rules').length; const inside = l.items.filter((e) => l.spaces[e.kind] !== 'rules' && e.summary?.shown !== false).map((e) => ({ id: e.id, at: at(e) })).filter((e) => e.at[0] >= 9 && e.at[1] >= 1 && e.at[0] < f.width_px - 9 && e.at[1] < f.height_px - 1); const drawn = await page.evaluate((es) => { const c = document.getElementById('world-ov'); const g = c.getContext('2d'); return { size: [c.width, c.height], lost: es.filter((e) => ![-1, 0, 1].some((d) => g.getImageData(Math.round(e.at[0]) - 8 + d, Math.round(e.at[1]), 1, 1).data[3] > 0)).map((e) => e.id) }; }, inside);
    check(`world: ${id}'s entities are marked where they are on its own picture, and the count is told`, inside.length >= least && drawn.lost.length === 0 && drawn.size.join() === [f.width_px, f.height_px].join() && /^[0-9]+ entities marked/.test(said) && !said.startsWith('0 ') && (id !== 'quadrillion-corn' || (own > 0 && said.includes(`${own} in the game's own units`))), { said, inside: inside.length, ...drawn });
  }
  // ---- a game with a thousand numbers (Step 36): found by words, judged by its own loader before anything is written; and numbers that are code, to read
  await page.selectOption('#project', 'momonium'); await mod('data');
  check('a large game: as many fields as can be read, and how many there are', await page.$$eval('#mod-body table.fields tbody tr', (r) => r.length) === 150 && /150 shown of (\d{4}) found/.test(await page.textContent('#found-data')), await page.textContent('#found-data'));
  await page.fill('#find-data', 'momo hire first'); await page.press('#find-data', 'Enter'); await page.waitForFunction(() => document.querySelectorAll('#mod-body table.fields tbody tr').length === 1, null, { timeout: 10000 });
  const preview = async (family, v) => { const f = `#mod-body table.fields tbody input`; await page.fill(f, v); await page.dispatchEvent(f, 'change'); await page.click(`#plan-${family}`); await page.waitForFunction((x) => /"ok"/.test(document.getElementById(`diff-${x}`).textContent), family, { timeout: 30000 }); return JSON.parse(await page.textContent(`#diff-${family}`)); };
  const fine = await preview('data', '25.5'); check('a change is put to the game\'s own loader, and a fraction among whole numbers is told', fine.ok && fine.game_check?.ok === true && /GameData/.test(fine.game_check.by) && /whole/.test(fine.warnings?.[0]?.detail ?? ''), fine);
  await page.screenshot({ path: path.join(out, 'data-momonium.png') }); await page.click('#discard-data');
  await page.selectOption('#project', 'windup'); await mod('data'); await page.evaluate(() => { const l = [...document.querySelectorAll('#mod-body label')].find((x) => x.textContent === 'balance:/dolls/1/cost'); const i = document.getElementById(l.htmlFor); i.value = '50'; i.dispatchEvent(new Event('change')); document.getElementById('plan-data').click(); });
  await page.waitForFunction(() => /"ok"/.test(document.getElementById('diff-data').textContent), null, { timeout: 30000 }); check('what the game refuses is refused in its words, and cannot be applied', /costs must rise/.test(await page.textContent('#diff-data')) && await page.isDisabled('#apply-data'), await page.textContent('#diff-data')); await page.click('#discard-data');
  await page.selectOption('#project', 'motorio'); await mod('code'); await page.waitForFunction(() => /constants of motorio/.test(document.getElementById('code-count').textContent), null, { timeout: 30000 }); await page.selectOption('#code-file', 'defs'); await page.waitForFunction(() => /Defs\.gd/.test(document.getElementById('code-count').textContent), null, { timeout: 30000 }); await page.fill('#code-find', 'day_seconds'); await page.press('#code-find', 'Enter'); await page.waitForFunction(() => document.querySelectorAll('#code-rows tr').length === 1, null, { timeout: 30000 });
  check('the numbers of a game that keeps them in code are read, with where they stand, and nothing there can be edited', /DAY_SECONDS/.test(await page.textContent('#code-rows')) && /motorio\/scripts\/Defs\.gd/.test(await page.textContent('#code-count')) && await page.$$eval('#code-rows input', (i) => i.length) === 0, await page.textContent('#code-rows')); await page.screenshot({ path: path.join(out, 'code-motorio.png') });
  check('and no game\'s data was written', spawnSync('git', ['-C', REPO, 'status', '--porcelain', '--', 'momonium', 'windup', 'motorio'], { encoding: 'utf8' }).stdout.trim() === '');
  await page.selectOption('#project', REF);
  // ---- a project without a data schema: the modules that do not need one still work (review M-2)
  // any game not yet adopted has no adapter and so no data schema (Corn was the example until Step 27 adopted it)
  const unadopted = (cli('capabilities.get', {}).result?.games ?? []).filter((g) => !g.adopted && g.kind !== 'nested').map((g) => g.id);
  const noSchemaProject = await page.$$eval('#project option', (o, u) => o.map((x) => x.value).find((v) => u.includes(v)), unadopted);
  if (noSchemaProject) {
    await page.selectOption('#project', noSchemaProject); await mod('assets');
    check('a game without a data schema: Assets still lists its asset sets', !!(await page.$('#asset-sets')) && !/no data module/.test(await page.textContent('#mod-body')));
    await mod('economy'); check('and its data families say why they have nothing', !!(await page.$('[data-unsupported="schema"]')));
    await page.selectOption('#project', REF);
  } else check('a game without a data schema (not yet adopted) is in the checkout', false, unadopted);
  // ---- layout: no overlap, nothing clipped, nothing wider than the screen — every module, three widths (review M-6, L-1)
  for (const vp of [{ width: 1400, height: 900 }, { width: 1280, height: 800 }, { width: 390, height: 844 }]) for (const m of ['abilities', 'economy', 'world', 'ui', 'assets', 'animation', 'audio', 'qa', 'data', 'code']) {
    await page.setViewportSize(vp); await mod(m);
    const lay = await page.evaluate(() => {
      const rects = [...document.querySelectorAll('main > section')].map((s) => s.getBoundingClientRect());
      let overlap = 0; for (let i = 0; i < rects.length; i++) for (let j = i + 1; j < rects.length; j++) { const a = rects[i]; const b = rects[j]; if (a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 1 && b.top < a.bottom - 1) overlap += 1; }
      const clipped = [...document.querySelectorAll('button, label, select')].filter((e) => e.offsetParent && e.scrollWidth > e.clientWidth + 1).map((e) => e.id || e.textContent.trim().slice(0, 20));
      return { overlap, clipped, page: document.documentElement.scrollWidth, vw: window.innerWidth };
    });
    if (lay.overlap || lay.clipped.length || lay.page > lay.vw + 1) check(`layout of ${m} at ${vp.width}×${vp.height}`, false, lay);
    if (m === 'code' && vp.width === 390) check('every module at 1400, 1280 and 390: no overlap, no clipped control, no sideways scroll', !checks.some((c) => /^layout of /.test(c.name)));
  }
  await page.setViewportSize({ width: 1400, height: 900 });
  check('no console error in the editor page', errors.length === 0, errors);
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  for (const [f, b] of [[DATA, DATA0], [STRINGS, STRINGS0]]) if (Buffer.compare(fs.readFileSync(f), b) !== 0) { fs.writeFileSync(f, b); check(`${path.basename(f)} had to be restored by the harness`, false); }
  try { await browser?.close(); } catch {}
  for (const s of started) cli('session.stop', { session: s });
  cli('daemon.stop'); await ed?.close();
  fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify({ at: new Date().toISOString(), home, checks }, null, 1));
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exitCode = bad ? 1 : 0;
  void REPO;
}
