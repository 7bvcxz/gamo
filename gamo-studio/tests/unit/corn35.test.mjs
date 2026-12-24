// Step 35 (#232): what Corn's adapter leaves out of a picture, and which of the game's symbols it touches to take one.
// - T-CORN-PICTURE-LEFT: every variable that is left out is one the game has, so a renamed one is noticed here and not as a picture that silently is another.
// - T-CORN-PICTURE-SEAMS: every member of the view, its effects, the HUD, the sound and the developer's panel that the picture part names is the game's, and is declared.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const DIR = path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn'); const ad = fs.readFileSync(path.join(DIR, 'adapter.gd'), 'utf8'); const src = (f) => fs.readFileSync(path.join(REPO_ROOT, 'quadrillion-corn', 'scripts', f), 'utf8');
const part = ad.slice(ad.indexOf('# ---- The picture (Step 35')).split(/\n(?=# ---- )/)[0].split('\n').map((l) => l.replace(/#.*$/, '')).join('\n'); assert.ok(part.includes('func _put_picture_back'));
const has = (f, n) => new RegExp(`^\\s*(?:var|func|const|static func) ${n}\\b`, 'm').test(src(f));

test('T-CORN-PICTURE-LEFT: what is left out of the picture is there in the game, by name', () => {
  const left = JSON.parse(/const PICTURE_LEFT := (\{[\s\S]*?\n\})/.exec(part)[1].replace(/,(\s*[}\]])/g, '$1')); const lists = (n) => JSON.parse(new RegExp(`const ${n} := (\\[.*?\\])`).exec(part)[1]);
  assert.deepEqual(Object.keys(left), ['view', 'fx', 'figure', 'hud', 'stick']); for (const [k, f] of [['view', 'WorldView.gd'], ['fx', 'FxLayer.gd'], ['figure', 'WorldView.gd'], ['hud', 'Hud.gd']]) for (const n of left[k]) assert.ok(has(f, n), `${f} has ${n}`);
  for (const n of [...lists('HUD_AGES'), ...lists('HUD_FLASHES')]) assert.ok(has('Hud.gd', n) && left.hud.includes(n), `${n}: wall time, carried as an age and not as it stands`); for (const n of lists('WINDOWS_OWN')) assert.ok(has('Hud.gd', n) && !left.hud.includes(n), `${n}: carried, and the window's own in another one`);
  // what must not be left out: each of these was seen on the screen
  for (const [k, names] of [['view', ['_time', '_swing_left', '_reach_dir', '_turn_comp', '_gait']], ['fx', ['popups', 'flights', 'bounces', 'pops', 'shots', 'hint_kind', '_mach_t']], ['hud', ['panel_open', 'panel_tab', '_notice', 'carry_at', '_money_pulse', '_pulse', 'css_per_px']]]) for (const n of names) assert.ok(!left[k].includes(n), `${n} is carried`);
});

test('T-CORN-PICTURE-SEAMS: what the picture part touches is the game\'s, and is declared', () => {
  const declared = new Set(JSON.parse(fs.readFileSync(path.join(DIR, 'studio.json'), 'utf8')).seams.map((x) => x.symbol)); const FILES = { view: 'WorldView.gd', fx: 'FxLayer.gd', hud: 'Hud.gd', sound: 'Audio.gd', dbg: 'Debug.gd' };
  const ENGINE = new Set(['get', 'set', 'get_children', 'move_child', 'remove_child', 'draw', 'queue_redraw']); const used = [...part.matchAll(/\b(view|fx|hud|sound|dbg)\.([A-Za-z_]\w*)/g)].filter((m) => !ENGINE.has(m[2]) && !(m[1] === 'view' && m[2] === 'fx' && false)); assert.ok(used.length > 40);
  for (const [, who, n] of used) { assert.ok(has(FILES[who], n), `${FILES[who]} has ${n}`); assert.ok(declared.has(n), `${n} (${FILES[who]}) is a declared seam`); }
});
