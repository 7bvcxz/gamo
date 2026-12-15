// Step 16 (#212) acceptance — the Animation Studio in a rendered reference session: Quadrillion Corn's real idle,
// walk and registered idle→walk clips (read-only) drawn by the engine tick by tick, both facings, each of ≥10
// consecutive frames measured in the picture against Corn's own limits; a built strip with distinct frames for
// exact phases and a tool's grip, mirrored about the anchor (passes) and by the cell rule (fails); a
// misregistered and a mirrored strip refused by validation; the CLI's answers equal the registry's.
// Normative: architecture/ANIMATION.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../../src/core/paths.mjs';
import { blank, fill, encodePng, decodePng } from '../../src/core/png.mjs';

const REF = 'gamo-studio-reference-sandbox'; const CORN = 'quadrillion-corn';
const ATLAS = 'quadrillion-corn/assets/art/character.png'; const MAN = 'quadrillion-corn/assets/art/manifest.json';
const home = tmp('gs-an16-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const live = new Set();
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const sha = (f) => crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
const session = async () => { const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, runtime: 'native-rendered', viewport: '640x360' })).session; live.add(sid); ok(await g.invoke('time.advance', { session: sid, ticks: 5 })); return sid; };
const man = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, MAN), 'utf8'));
// Corn's limits: feet on the 232 line within 2 texels (1 game px), height ±6 %; the idle breathes (≤ 2 texels), the walk bounces (≤ 5)
const cornClip = (clip, names, extra = {}) => g.invoke('animation.define', { project: CORN, clip, kind: extra.kind ?? 'idle', facing: 'left', facing_source: 'Corn WorldView.gd flips the sprite when facing right (H-001: the art faces left)', atlas: ATLAS, manifest: MAN, frames: names.map((sprite) => ({ sprite, duration_ticks: extra.ticks ?? 3 })), overwrite: true,
  spec: { anchor_tolerance: 2, height_tolerance: 0.06, bob: extra.bob ?? 2, annotation_uncertainty: 2, turn_jump: 70, turn_reason: 'Corn blends a turn over 0.25 s (WorldView TURN_SECONDS)', ...(extra.spec ?? {}) }, ...(extra.register ? { register: { landmark: 'chest' } } : {}), ...(extra.loop !== undefined ? { loop: extra.loop } : {}) });

test('T-ANIM-RENDER-CORN: Corn\'s idle, walk and chest-registered idle→walk (read-only) drawn by the engine one tick a frame, facing left (the art) and right (its mirror about the anchor): every frame within the limit derived from Corn\'s spec, facing measured from the silhouette, ≥10 consecutive ticks, sheet and slow-motion kept', async () => {
  const before = sha(path.join(REPO_ROOT, ATLAS));
  ok(await cornClip('idle', man.animations['char/idle'].frames));
  ok(await cornClip('walk', man.animations['char/walk_a'].frames, { kind: 'walk', ticks: 2, bob: 5 }));
  ok(await cornClip('idle-to-walk', [...man.animations['char/idle'].frames, ...man.animations['char/walk_a'].frames], { kind: 'transition', ticks: 2, bob: 16, register: true, loop: false }));
  const sid = await session(); const runDir = path.join(home, 'runs', ok(await g.invoke('session.get', { session: sid })).run);
  for (const [clip, face, ticks] of [['idle', 'left', 12], ['idle', 'right', 12], ['walk', 'right', 10], ['idle-to-walk', 'right', 16]]) {
    const r = ok(await g.invoke('animation.capture', { session: sid, project: CORN, clip, face, ticks, scale: 0.5, at: [320, 300] }));
    const bad = r.frames.filter((f) => f.residual === null || f.residual > r.tolerance).map((f) => [f.tick, f.frame_name, f.residual, f.measured?.feet, f.expected.feet]);
    assert.equal(r.ok, true, `${clip} ${face}: residual_max ${r.residual_max} (limit ${r.tolerance}), facing ${r.facing_ok}, phases ${r.phases_ok}; ${JSON.stringify(bad)} ${JSON.stringify(r.frames.map((f) => f.facing))}`);
    assert.equal(r.frames.length, ticks); assert.equal(r.consecutive, true); assert.equal(r.facing_ok, true, `${clip} ${face} drawn ${face === 'left' ? 'as the art' : 'mirrored'}`);
    assert.ok(r.frames.every((f) => f.drawn_frame === f.phase), 'the engine\'s sprite carries the frame the clip names at every tick');
    assert.ok(r.identified >= Math.ceil(r.frames.length / 2) && r.frames.every((f) => f.shown_by_pixels === null || f.shown_by_pixels === f.phase), `the pixels are that frame\'s reference (${r.identified} identified)`);
    for (const f of r.frames) assert.ok(fs.existsSync(path.join(runDir, f.path)));
    assert.ok(fs.existsSync(path.join(runDir, r.sheet)) && fs.existsSync(path.join(runDir, r.manifest)));
    if (r.video) assert.ok(fs.statSync(path.join(runDir, r.video)).size > 0, 'the slow-motion file');
  }
  assert.equal(sha(path.join(REPO_ROOT, ATLAS)), before, 'the game\'s atlas is unchanged');
  assert.equal(spawnSync('git', ['-C', REPO_ROOT, 'status', '--porcelain', '--', 'quadrillion-corn'], { encoding: 'utf8' }).stdout.trim(), '', 'no change in the game');
});

/** A strip of four 64x64 cells, the art facing right: a 16-wide body, feet at y 60, left edge x 10 (anchor x 24: off centre), heights 40/44/48/52, a hand on its right side at the grip (x 28). */
const HEIGHTS = [40, 44, 48, 52];
const grip = (h) => [28, 60 - Math.round(h / 2) + 2];   // off the cell's centre (32) and off the anchor (24): a mirror moves it
function strip(file, { shift = null, mirrorCell = null } = {}) {
  const img = blank(256, 64, [0, 0, 0, 0]);
  HEIGHTS.forEach((h, i) => {
    const x = i * 64 + 10 + (shift?.cell === i ? shift.x : 0);
    fill(img, { x, y: 60 - h, w: 16, h }, [40, 60, 160, 255]); fill(img, { x: x + 4, y: 60 - h, w: 8, h: 6 }, [230, 190, 150, 255]);
    fill(img, { x: x + 16, y: 60 - Math.round(h / 2), w: 4, h: 4 }, [230, 190, 150, 255]);
  });
  if (mirrorCell !== null) { const c = { ...img, px: Buffer.from(img.px) }; for (let y = 0; y < 64; y++) for (let x = 0; x < 64; x++) { const s = (y * 256 + mirrorCell * 64 + (63 - x)) * 4; const d = (y * 256 + mirrorCell * 64 + x) * 4; img.px.set(c.px.subarray(s, s + 4), d); } }
  fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, encodePng(img)); return file;
}
function tool(file) {   // a 24x6 handle with a magenta grip marker centred on (3, 3)
  const img = blank(24, 6, [0, 0, 0, 0]); fill(img, { x: 0, y: 1, w: 24, h: 4 }, [120, 80, 40, 255]); fill(img, { x: 2, y: 2, w: 2, h: 2 }, [255, 0, 255, 255]);
  fs.writeFileSync(file, encodePng(img)); return file;
}
const stripClip = (clip, file, extra = {}) => g.invoke('animation.define', { project: REF, clip, kind: 'action', facing: 'right', facing_source: 'the test strip is drawn facing right', atlas: file, loop: true, overwrite: true,
  frames: HEIGHTS.map((h, i) => ({ rect: [i * 64, 0, 64, 64], anchor: [24, 60], grip: grip(h), duration_ticks: [3, 1, 4, 2][i] })), spec: { anchor_tolerance: 1, height_tolerance: 0.2, bob: 8, turn_jump: 14, turn_reason: 'the fixture body stands 6 texels beside its anchor so that a cell-rule mirror shows' }, ...extra });

test('T-ANIM-PHASE-GRIP: a strip of distinct frames with durations 3/1/4/2 shows, at every tick, the frame the clock names — by the engine\'s trace and by the pixels; a tool drawn on the grip lands on the hand both ways; mirrored by the cell rule (the H-001 defect class) it fails', async () => {
  const f = strip(path.join(home, 'fixtures', 'strip.png')); const t = tool(path.join(home, 'fixtures', 'tool.png'));
  ok(await stripClip('strip', f, { tool: { path: t, rect: [0, 0, 24, 6], grip: [3, 3] } }));
  const sid = await session();
  for (const face of ['right', 'left']) {
    const r = ok(await g.invoke('animation.capture', { session: sid, project: REF, clip: 'strip', face, ticks: 20, scale: 2, at: [320, 250], with_tool: false }));
    assert.equal(r.ok, true, `${face}: ${r.residual_max}/${r.tolerance} ${r.phases_ok} ${r.facing_ok}`);
    assert.deepEqual(r.frames.map((x) => x.shown_by_pixels), r.frames.map((x) => x.phase), `${face}: the pixels show the frame the clock names`);
    assert.deepEqual(r.frames.map((x) => x.phase), [0, 0, 0, 1, 2, 2, 2, 2, 3, 3, 0, 0, 0, 1, 2, 2, 2, 2, 3, 3], 'durations in ticks, exactly');
    const w = ok(await g.invoke('animation.capture', { session: sid, project: REF, clip: 'strip', face, ticks: 10, scale: 2, at: [320, 250] }));
    assert.equal(w.ok, true, `${face} with the tool: grip ${w.grip_max} (limit ${w.tolerance}) ${JSON.stringify(w.frames.map((x) => x.grip?.residual))}`);
    assert.deepEqual(w.frames.map((x) => x.shown_by_pixels), w.frames.map((x) => x.phase), 'with the tool the pixels still name the frame (reference renders include it)');
    assert.ok(w.frames.every((x) => x.facing_by_pixels === 'asked'), 'and the facing');
    assert.ok(w.frames.every((x) => x.grip && x.grip.measured), 'the grip marker is found in every frame');
  }
  const bad = ok(await g.invoke('animation.capture', { session: sid, project: REF, clip: 'strip', face: 'left', rule: 'cell', ticks: 10, scale: 2, at: [320, 250] }));
  assert.equal(bad.ok, false, 'the cell rule draws the mirrored body off its anchor');
  assert.ok(bad.residual_max > 20 && bad.grip_max > 20, `off by (64 − 2·24)·2 = 32 px: residual ${bad.residual_max}, grip ${bad.grip_max}`);
});

test('T-ANIM-REFUSE: a misregistered and a mirrored strip are refused by validation with the frame and the reason; Corn\'s unregistered chest drifts at the idle→walk seam and holds when registered; a changed atlas is refused until defined again', async () => {
  const good = strip(path.join(home, 'fixtures', 'good.png')); ok(await stripClip('good', good));
  assert.equal(ok(await g.invoke('animation.validate', { project: REF, clip: 'good' })).ok, true);
  ok(await stripClip('mis', strip(path.join(home, 'fixtures', 'mis.png'), { shift: { cell: 2, x: 9 } })));
  const m = ok(await g.invoke('animation.validate', { project: REF, clip: 'mis' })); assert.equal(m.ok, false);
  assert.deepEqual(m.frames.map((x) => x.problems.map((p) => p.code)), [[], [], ['discontinuity'], ['discontinuity']]);
  ok(await stripClip('mir', strip(path.join(home, 'fixtures', 'mir.png'), { mirrorCell: 1 })));
  const r = ok(await g.invoke('animation.validate', { project: REF, clip: 'mir' })); assert.equal(r.ok, false); assert.ok(r.frames[1].problems.some((p) => p.code === 'discontinuity'));
  // Corn's chest across idle→walk through the commands: unregistered it drifts past what two ±2-texel annotations explain; registered it holds
  const both = [...man.animations['char/idle'].frames, ...man.animations['char/walk_a'].frames];
  for (const register of [false, true]) {
    ok(await cornClip(register ? 'iw-reg' : 'iw-raw', both, { kind: 'transition', ticks: 2, bob: 16, register, loop: false, spec: { chest_drift: 4 } }));
    const v = ok(await g.invoke('animation.validate', { project: CORN, clip: register ? 'iw-reg' : 'iw-raw' }));
    const drift = v.frames.filter((x) => x.problems.some((p) => p.code === 'chest_drift')).map((x) => x.name);
    assert.deepEqual(drift, register ? [] : ['char/walk_a_0'], `registered ${register}`);
  }
  strip(good, { shift: { cell: 0, x: 1 } });
  const e = await g.invoke('animation.validate', { project: REF, clip: 'good' }); assert.equal(e.ok, false); assert.equal(e.error.code, 'E_CHECK_FAILED');
});

test('T-ANIM-CLI: the CLI\'s list, inspect and validate answers are the registry\'s (one command architecture)', async () => {
  if (!fs.existsSync(path.join(home, 'animations', CORN, 'idle.json'))) ok(await cornClip('idle', man.animations['char/idle'].frames));
  const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio'); const env = { ...process.env, GAMO_STUDIO_HOME: home };
  const cli = (args) => JSON.parse(spawnSync(process.execPath, [CLI, ...args, '--ndjson', '--no-log'], { encoding: 'utf8', env }).stdout.trim().split('\n').at(-1));
  for (const [cmd, args] of [['animation.list', { project: CORN }], ['animation.inspect', { project: CORN, clip: 'idle' }], ['animation.validate', { project: CORN, clip: 'idle' }]]) {
    const a = cli([cmd, '--json', JSON.stringify(args)]); const b = await g.invoke(cmd, args);
    assert.equal(a.ok, true, JSON.stringify(a.error)); assert.deepEqual(a.result, b.result, cmd);
  }
  const v = ok(await g.invoke('animation.validate', { project: CORN, clip: 'idle' })); assert.equal(v.ok, true, JSON.stringify(v.frames.map((f) => f.problems)));
  assert.ok(decodePng(fs.readFileSync(path.join(REPO_ROOT, ATLAS))).w === 1024);
});

test('T-ANIM-OBSERVE: the game\'s own landmark (an AnimatedSprite2D the game draws) checked tick by tick — the frame its engine draws is the clip\'s at that tick, its pixels are that frame, it is where the game\'s entity says; at 20x the frames the screen shows keep the timing; a wrong origin and a wrong texture fail', async () => {
  const B = 'gamo-studio/reference/sandbox/assets/beacon.png';
  const beacon = (clip, atlas) => g.invoke('animation.define', { project: REF, clip, kind: 'idle', facing: 'right', facing_source: 'a symmetric landmark: either way is the same', atlas, overwrite: true,
    frames: [{ rect: [0, 0, 12, 12], anchor: [6, 6], duration_ticks: 15 }, { rect: [12, 0, 12, 12], anchor: [6, 6], duration_ticks: 15 }], spec: { anchor_tolerance: 0, bob: 0, height_tolerance: 1 } });
  ok(await beacon('beacon', B)); ok(await beacon('beacon-alt', 'gamo-studio/reference/sandbox/assets/beacon_alt.png'));
  const sid = await session();
  const o = ok(await g.invoke('animation.observe', { session: sid, project: REF, clip: 'beacon', node: 'Beacon', entity: 'beacon', ticks: 40 }));
  assert.equal(o.ok, true, JSON.stringify(o.frames.filter((f) => f.drawn !== f.phase || (f.by_pixels !== null && f.by_pixels !== f.drawn) || (f.placed && f.placed.residual > 1.5)).slice(0, 3)));
  assert.ok(new Set(o.frames.map((f) => f.drawn)).size === 2, 'both frames seen'); assert.ok(o.frames.every((f) => f.placed), 'placed every tick');
  // a game whose animation ran 3 ticks off its clip: caught as timing
  const off = ok(await g.invoke('animation.observe', { session: sid, project: REF, clip: 'beacon', node: 'Beacon', ticks: 20, origin_tick: 3 }));
  assert.equal(off.timing_ok, false);
  // the same sprite drawn from another texture (the cyan landmark): caught by its pixels
  const alt = ok(await g.invoke('animation.observe', { session: sid, project: REF, clip: 'beacon-alt', node: 'Beacon', ticks: 10 }));
  assert.deepEqual([alt.ok, alt.pixels_ok, alt.timing_ok], [false, false, true], 'the timing is right, the pixels are not this clip\'s'); assert.ok(alt.frames.every((f) => f.by_pixels === -1), 'no frame of the cyan clip matches');
  await g.invoke('session.stop', { session: sid }); live.delete(sid);
  const fast = ok(await g.invoke('session.start', { project: REF, mode: 'engine-fixed-step', include_dirty: true, runtime: 'native-rendered', viewport: '640x360' })).session; live.add(fast);
  ok(await g.invoke('time.set', { session: fast, speed: '20', draw_hz: 60 })); ok(await g.invoke('time.resume', { session: fast }));
  const f20 = ok(await g.invoke('animation.observe', { session: fast, project: REF, clip: 'beacon', node: 'Beacon', ticks: 20, natural: true }));
  ok(await g.invoke('time.pause', { session: fast }));
  assert.ok(f20.ticks_per_frame.mean >= 5, `at 20x the screen shows a frame every ${f20.ticks_per_frame.mean} ticks`);
  assert.deepEqual([f20.timing_ok, f20.pixels_ok], [true, true], JSON.stringify(f20.frames.slice(0, 4)));
});

test('T-ANIM-SEAMS-STOP: a loop whose last frame jumps back and a transition whose next clip starts off its seam are caught; a played clip is taken off by its id', async () => {
  const good = strip(path.join(home, 'fixtures', 'seam.png'));
  const shifted = strip(path.join(home, 'fixtures', 'seam-next.png'), { shift: { cell: 0, x: 12 } });
  ok(await stripClip('intro', good, { kind: 'transition', loop: false, next: 'outro' }));
  ok(await g.invoke('animation.define', { project: REF, clip: 'outro', kind: 'idle', facing: 'right', facing_source: 'the test strip is drawn facing right', atlas: shifted, overwrite: true, frames: [{ rect: [0, 0, 64, 64], anchor: [24, 60] }], spec: { bob: 8, height_tolerance: 0.5, turn_jump: 40, turn_reason: 'a test fixture standing off its anchor' } }));
  const t = ok(await g.invoke('animation.validate', { project: REF, clip: 'intro' })); assert.ok(t.problems.some((p) => p.code === 'transition_seam'), JSON.stringify(t.problems));
  ok(await g.invoke('animation.define', { project: REF, clip: 'outro', kind: 'idle', facing: 'right', facing_source: 'the test strip is drawn facing right', atlas: good, overwrite: true, frames: [{ rect: [0, 0, 64, 64], anchor: [24, 60] }], spec: { bob: 8 } }));
  assert.ok(!ok(await g.invoke('animation.validate', { project: REF, clip: 'intro' })).problems.some((p) => p.code === 'transition_seam'), 'joined: no seam');
  const loop = ok(await g.invoke('animation.validate', { project: REF, clip: 'intro', spec: { loop: true, bob: 5 } }));
  assert.ok(loop.problems.some((p) => p.code === 'loop_seam'), 'looped, 52 → 40 px tall: the body jumps 6 px back');
  const sid = await session(); const pl = ok(await g.invoke('animation.play', { session: sid, project: REF, clip: 'intro', at: [320, 250] }));
  assert.equal(ok(await g.invoke('animation.stop', { session: sid, id: pl.id })).removed, 1); assert.equal(ok(await g.invoke('animation.stop', { session: sid, id: pl.id })).removed, 0);
});

test('T-ANIM-OBSERVE-MIRROR (delta N1, N2): the game\'s own asymmetric landmark drawn facing the other way — mirrored about its anchor it passes (its pixels are the clip\'s mirrored, its place the mirrored placement); flipped inside its cell it fails on placement alone', async () => {
  const AUTH = { ceiling: ['read', 'capture', 'input', 'control', 'authoring', 'fixture'] };
  const rev = ok(await g.invoke('content.get', { project: REF })).revision;
  // the landmark becomes a flag on a pole (art facing right), its place the pole's foot (2, 12): an off-centre anchor
  const tx = ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/landmark/asset', value: 'res://assets/flag.png' }, { path: '/landmark/anchor', value: [2, 12] }], expected_revision: rev, reason: 'the mirror test (Step 16 delta)' }, AUTH));
  try {
    ok(await g.invoke('animation.define', { project: REF, clip: 'flag', kind: 'idle', facing: 'right', facing_source: 'the flag points right in assets/flag.png', atlas: 'gamo-studio/reference/sandbox/assets/flag.png', overwrite: true,
      frames: [{ rect: [0, 0, 12, 12], anchor: [2, 12], duration_ticks: 15 }, { rect: [12, 0, 12, 12], anchor: [2, 12], duration_ticks: 15 }],
      spec: { anchor_tolerance: 1, bob: 0, height_tolerance: 1, turn_jump: 9, turn_reason: 'an opaque cell: its lowest band is the whole bottom row, not the pole' } }));
    const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, runtime: 'native-rendered', viewport: '640x360', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, AUTH)).session; live.add(sid);
    const look = (ticks) => g.invoke('animation.observe', { session: sid, project: REF, clip: 'flag', node: 'Beacon', entity: 'beacon', ticks }).then(ok);
    const plain = await look(20);
    assert.equal(plain.ok, true, JSON.stringify(plain.frames.slice(0, 2))); assert.ok(plain.frames.every((f) => f.mirrored === false));
    ok(await g.invoke('control.seed', { session: sid, rule: 'beacon_mirror', on: true }, AUTH));
    const turned = await look(20);
    assert.equal(turned.ok, true, `mirrored about its anchor it is the clip, drawn the other way: ${JSON.stringify(turned.frames.slice(0, 2))}`);
    assert.ok(turned.frames.every((f) => f.mirrored === true && f.by_pixels === f.drawn), 'matched against the mirrored frames');
    assert.ok(turned.frames.every((f) => f.placed && f.placed.residual <= 1.5));
    ok(await g.invoke('control.seed', { session: sid, rule: 'beacon_mirror_cell', on: true }, AUTH));
    const wrong = await look(20);
    assert.deepEqual([wrong.ok, wrong.timing_ok, wrong.pixels_ok, wrong.placement_ok], [false, true, true, false], 'flipped inside its cell: the pixels and timing are right, the place is not');
    assert.ok(wrong.frames.every((f) => Math.abs(f.placed.residual - 8) < 1), `the anchor jumped |12 − 2·2| = 8 px: ${wrong.frames[0].placed.residual}`);
    await g.invoke('session.stop', { session: sid }); live.delete(sid);
  } finally {
    ok(await g.invoke('content.revert', { project: REF, transaction: tx.transaction, expected_revision: tx.new_revision }, AUTH));
  }
});

test('T-ANIM-DELTA2 (Step 16 delta-2 L1, L2, L3): the landmark mirrored by a negative x scale is observed mirrored and passes; drawn as a Sprite2D animated by its region it is read by the region it draws (both frames, on time); a flicker exception\'s max is a share, so 2 is refused', async () => {
  const AUTH = { ceiling: ['read', 'capture', 'input', 'control', 'authoring', 'fixture'] };
  const flicker = await g.invoke('animation.define', { project: REF, clip: 'flag-flicker', kind: 'idle', facing: 'right', facing_source: 'the flag points right', atlas: 'gamo-studio/reference/sandbox/assets/flag.png', overwrite: true,
    frames: [{ rect: [0, 0, 12, 12], anchor: [2, 12], duration_ticks: 15 }, { rect: [12, 0, 12, 12], anchor: [2, 12], duration_ticks: 15 }],
    spec: { flicker: 0.01, exceptions: [{ frame: 'f1', check: 'flicker', reason: 'a flag in the wind changes', max: 2 }] } }, AUTH);
  assert.equal(flicker.ok ? null : flicker.error.code, 'E_SCHEMA', JSON.stringify(flicker.ok ? flicker.result : flicker.error));
  assert.match(flicker.error.message, /share of the pixels/);
  const rev = ok(await g.invoke('content.get', { project: REF })).revision;
  const tx = ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/landmark/asset', value: 'res://assets/flag.png' }, { path: '/landmark/anchor', value: [2, 12] }], expected_revision: rev, reason: 'the delta-2 test (Step 16)' }, AUTH));
  try {
    ok(await g.invoke('animation.define', { project: REF, clip: 'flag', kind: 'idle', facing: 'right', facing_source: 'the flag points right in assets/flag.png', atlas: 'gamo-studio/reference/sandbox/assets/flag.png', overwrite: true,
      frames: [{ rect: [0, 0, 12, 12], anchor: [2, 12], duration_ticks: 15 }, { rect: [12, 0, 12, 12], anchor: [2, 12], duration_ticks: 15 }],
      spec: { anchor_tolerance: 1, bob: 0, height_tolerance: 1, turn_jump: 9, turn_reason: 'an opaque cell: its lowest band is the whole bottom row, not the pole' } }));
    const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, runtime: 'native-rendered', viewport: '640x360', fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, AUTH)).session; live.add(sid);
    const look = (node, ticks) => g.invoke('animation.observe', { session: sid, project: REF, clip: 'flag', node, entity: 'beacon', ticks }).then(ok);
    // L2: a negative x scale is a mirror too
    ok(await g.invoke('control.seed', { session: sid, rule: 'beacon_mirror_scale', on: true }, AUTH));
    const sc = await look('Beacon', 40);
    assert.equal(sc.ok, true, `mirrored by its scale: ${JSON.stringify(sc.frames.slice(0, 2))}`);
    assert.ok(sc.frames.every((f) => f.mirrored === true && f.by_pixels === f.drawn), 'observed mirrored, matched against the mirrored frames');
    // L1: a sprite animated by its region is read by the region it draws
    ok(await g.invoke('control.seed', { session: sid, rule: 'beacon_region', on: true }, AUTH));
    const rg = await look('BeaconRegion', 40);
    assert.equal(rg.ok, true, `animated by its region: ${JSON.stringify(rg.frames.slice(0, 3))}`);
    assert.equal(new Set(rg.frames.map((f) => f.drawn)).size, 2, 'both frames, read from the region it draws');
    await g.invoke('session.stop', { session: sid }); live.delete(sid);
  } finally {
    ok(await g.invoke('content.revert', { project: REF, transaction: tx.transaction, expected_revision: tx.new_revision }, AUTH));
  }
});
