// animation.* (Step 16, architecture/ANIMATION.md): clips defined over an atlas — frame durations in game
// ticks, the art's facing, a ground anchor (the feet line), a draw anchor (the ground anchor or a visual
// registration such as Corn's chest pocket), attachment points (a tool's grip) — inspected and validated from
// the pixels independently of what the clip declares; played in a rendered session where the engine draws
// them, tick by tick; and captured frame by frame with every frame measured in the rendered picture against
// where the clip puts it (feet, height, facing, the frame shown at the tick, the tool on the hand), beside the
// engine's own trace of what it drew.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { StudioError } from '../../core/errors.mjs';
import { withMeta } from '../../registry/registry.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { SID, obj, sessionPort } from '../../core/sessionargs.mjs';
import { decodePng, encodePng } from '../../core/png.mjs';
import { crop } from '../../core/assets.mjs';
import { describeArtifact } from '../../core/artifacts.mjs';
import { checkBudget, contactSheet, findFfmpeg, VIDEO_CODECS } from '../../core/evidence.mjs';
import { bodyOf, validateClip, phaseAt, columnProfile, facing, mirrorImage, drawnFrameOf, backdropBox } from '../../core/animation.mjs';
import { studioHome } from '../../workspace/home.mjs';

const homeOf = (ctx) => ctx.home ?? studioHome();
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const CLIP = { type: 'string', pattern: '^[a-z0-9][a-z0-9._-]{0,63}$', description: 'a clip name' };
const PATH = { type: 'string', minLength: 1, maxLength: 512, description: 'a file in the repository (relative to its root) or under the Studio home' };
const PX = { type: 'number', minimum: -16384, maximum: 16384, 'x-unit': 'texels' };
const PT = { type: 'array', minItems: 2, maxItems: 2, items: PX };
const RECT = { type: 'array', minItems: 4, maxItems: 4, items: { type: 'integer', minimum: 0, maximum: 16384, 'x-unit': 'texels' } };
const FRAME = obj({ sprite: { type: 'string', maxLength: 128, description: 'a sprite of the manifest (its rect, anchor, chest)' }, rect: RECT, anchor: { ...PT, description: 'the ground anchor: the feet line (y) and the cell\'s placement x' },
  chest: { ...PT, description: 'a visual landmark (Corn\'s chest pocket)' }, grip: { ...PT, description: 'where the hand holds a tool' }, duration_ticks: { type: 'integer', minimum: 1, maximum: 6000, 'x-unit': 'ticks' } });
const EXCEPTION = obj({ frame: { type: 'string', maxLength: 128 }, check: { enum: ['anchor', 'scale', 'discontinuity', 'flicker', 'chest', 'chest_drift', 'grip', 'annotation', 'turn'] }, reason: { type: 'string', minLength: 8, maxLength: 300, description: 'the declared pose or occlusion: kept in every report' },
  max: { type: 'number', minimum: 0, maximum: 4096, 'x-unit': 'texels', description: 'the largest deviation the exception excuses (a 2 px lean does not excuse a 30 px jump). In the unit of its check: texels, except `flicker`, a share of the pixels (0–1)' } }, ['frame', 'check', 'reason', 'max']);
const SPEC = obj({
  anchor_tolerance: { type: 'number', minimum: 0, maximum: 64, 'x-unit': 'texels' }, anchor_axes: { enum: ['y', 'xy'] }, height_tolerance: { type: 'number', minimum: 0, maximum: 1, 'x-unit': 'ratio' },
  bob: { type: 'number', minimum: 0, maximum: 256, 'x-unit': 'texels', description: 'how far the body may move against the draw anchor between frames (declared motion: a walk bounces)' },
  flicker: { type: 'number', minimum: 0, maximum: 1, 'x-unit': 'ratio', description: 'a still clip: the share of pixels allowed to change between frames' },
  chest_drift: { type: 'number', minimum: 0, maximum: 256, 'x-unit': 'texels' }, annotation_uncertainty: { type: 'number', minimum: 0, maximum: 64, 'x-unit': 'texels' },
  turn_jump: { type: 'number', minimum: 0, maximum: 4096, 'x-unit': 'texels', description: 'how far the feet may move when the clip is drawn the other way (default: twice the anchor tolerance); more needs turn_reason' },
  turn_reason: { type: 'string', minLength: 8, maxLength: 300, description: 'why the game tolerates that turn jump (e.g. it blends turns)' },
  exceptions: { type: 'array', maxItems: 256, items: EXCEPTION },
  loop: { type: 'boolean', description: 'check the seam from the last frame back to the first (a validation may ask it of a clip defined one-shot)' } });
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const stamp = () => `${new Date().toISOString().replace(/[-:.]/g, '').slice(0, 15)}-${process.hrtime.bigint() % 1000000n}`;
const CHROMA = [0, 255, 0]; const MARKER = [255, 0, 255];
const MATCH_MAX = 24;   // mean RGB difference (of 765) at which a drawn picture still IS a frame (filtering, rounding); beyond: no frame

const clipFile = (home, project, clip) => path.join(home, 'animations', project, `${clip}.json`);
function file(p, home, ext) {
  const abs = path.isAbsolute(p) ? path.resolve(p) : path.resolve(REPO_ROOT, p); const real = fs.existsSync(abs) ? fs.realpathSync(abs) : abs;
  if (![REPO_ROOT, home].some((r) => { const rr = fs.existsSync(r) ? fs.realpathSync(r) : r; return real === rr || real.startsWith(rr + path.sep); })) throw new StudioError('E_PATH', `${p} is outside the repository and the Studio home`);
  if (!fs.existsSync(real) || !fs.statSync(real).isFile()) throw new StudioError('E_PATH', `no file ${p}`);
  if (!real.toLowerCase().endsWith(ext)) throw new StudioError('E_UNSUPPORTED', `${p}: a ${ext} file`);
  return real;
}
const stored = (home, p) => { const rh = fs.realpathSync(home); return p.startsWith(rh + path.sep) ? `<studio-home>/${path.relative(rh, p).split(path.sep).join('/')}` : path.relative(REPO_ROOT, p).split(path.sep).join('/'); };
const resolveStored = (home, p) => (p.startsWith('<studio-home>/') ? path.join(home, p.slice('<studio-home>/'.length)) : path.resolve(REPO_ROOT, p));
function loadClip(home, project, clip) {
  const f = clipFile(home, project, clip); if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no clip ${clip} in ${project} (animation.define)`);
  const c = JSON.parse(fs.readFileSync(f, 'utf8')); const atlas = resolveStored(home, c.atlas.path); const bytes = fs.readFileSync(atlas);
  if (sha(bytes) !== c.atlas.sha256) throw new StudioError('E_CHECK_FAILED', `the atlas of ${clip} changed since it was defined (${c.atlas.path}): define it again`);
  let tool = null;
  if (c.tool) { const tf = resolveStored(home, c.tool.path); const tb = fs.readFileSync(tf); if (sha(tb) !== c.tool.sha256) throw new StudioError('E_CHECK_FAILED', `the tool of ${clip} changed since it was defined`); tool = { ...c.tool, file: tf }; }
  return { c, img: decodePng(bytes), atlasFile: atlas, tool };
}
const framesFor = (c, img) => c.frames.map((f) => ({ name: f.name, img: crop(img, f.rect), anchor: f.anchor, draw_anchor: f.draw_anchor, chest: f.chest, grip: f.grip }));

export function register(reg) {
  const common = { capability: 'animation', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED'] };

  reg.register({ ...common, id: 'animation.define', version: '1.0.0', stateful: false, session: 'none', summary: 'Define a clip over an atlas: kind, the art\'s facing, frames with durations in game ticks, ground/draw anchors, chest and grip points, a tool, residual limits',
    side_effect: 'capture', timeout_ms: 20000, idempotent: true,
    input: obj({ project: PROJECT, clip: CLIP, kind: { enum: ['idle', 'walk', 'action', 'transition'] }, facing: { enum: ['left', 'right'], description: 'which way the art faces: the other direction is drawn as its mirror (a proxy), never assumed' },
      facing_source: { type: 'string', minLength: 8, maxLength: 300, description: 'where the facing is known from (the game code that flips it, the art brief): pixels cannot tell which way a body faces' },
      atlas: PATH, manifest: { ...PATH, description: 'a manifest JSON whose sprites carry rect, anchor, chest (Quadrillion Corn\'s; a Studio atlas.json)' },
      frames: { type: 'array', minItems: 1, maxItems: 512, items: FRAME }, loop: { type: 'boolean', description: 'default: true except for a transition and an action' },
      register: obj({ landmark: { enum: ['chest'] }, canonical: { ...PT, description: 'where the landmark is held in every frame (default: the manifest\'s runtime.chest_canonical)' } }, ['landmark']),
      next: { ...CLIP, description: 'the clip that follows (a transition\'s target): animation.validate checks the seam' }, spec: SPEC, overwrite: { type: 'boolean' },
      tool: obj({ path: PATH, rect: RECT, grip: PT }, ['path', 'rect', 'grip']) }, ['project', 'clip', 'kind', 'facing', 'facing_source', 'atlas', 'frames']),
    output: { type: 'object', required: ['clip', 'frames'], properties: { clip: { type: 'string' }, frames: { type: 'integer', 'x-unit': 'frames' }, ticks: { type: 'integer', 'x-unit': 'ticks' }, atlas_sha256: { type: 'string' }, registered: { type: ['string', 'null'] } } },
    examples: [{ input: { project: 'quadrillion-corn', clip: 'idle', kind: 'idle', facing: 'left', facing_source: 'WorldView.gd flips the sprite when facing right', atlas: 'quadrillion-corn/assets/art/character.png', manifest: 'quadrillion-corn/assets/art/manifest.json', frames: [{ sprite: 'char/idle_0', duration_ticks: 20 }] } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const f = clipFile(home, inp.project, inp.clip);
    if (inp.spec?.turn_jump !== undefined && inp.spec.turn_jump > 2 * (inp.spec.anchor_tolerance ?? 2) && !inp.spec.turn_reason) throw new StudioError('E_SCHEMA', `a turn jump of ${inp.spec.turn_jump} texels needs its reason (spec.turn_reason)`);
    if (fs.existsSync(f) && !inp.overwrite) throw new StudioError('E_SCHEMA', `clip ${inp.clip} exists (overwrite: true replaces it)`);
    const atlas = file(inp.atlas, home, '.png'); const man = inp.manifest ? JSON.parse(fs.readFileSync(file(inp.manifest, home, '.json'), 'utf8')) : null;
    const sprites = man ? (Array.isArray(man.sprites) ? Object.fromEntries(man.sprites.map((s) => [s.id ?? s.name, s])) : man.sprites ?? {}) : {};
    const canonical = inp.register ? (inp.register.canonical ?? man?.runtime?.chest_canonical) : null;
    if (inp.register && !canonical) throw new StudioError('E_SCHEMA', 'a chest registration needs its canonical point (register.canonical or the manifest\'s runtime.chest_canonical)');
    const img = decodePng(fs.readFileSync(atlas));
    const frames = inp.frames.map((fr, i) => {
      const s = fr.sprite ? sprites[fr.sprite] : null; if (fr.sprite && !s) throw new StudioError('E_SCHEMA', `frame ${i}: the manifest has no sprite ${fr.sprite}`);
      const rect = fr.rect ?? s?.rect; if (!rect) throw new StudioError('E_SCHEMA', `frame ${i}: a rect or a sprite of the manifest`);
      if (rect[0] + rect[2] > img.w || rect[1] + rect[3] > img.h) throw new StudioError('E_SCHEMA', `frame ${i}: the rect ${rect} leaves the ${img.w}x${img.h} atlas`);
      const anchor = fr.anchor ?? s?.anchor; if (!anchor) throw new StudioError('E_SCHEMA', `frame ${i}: a ground anchor (declared or in the manifest)`);
      const chest = fr.chest ?? s?.chest ?? null;
      if (inp.register && !chest) throw new StudioError('E_SCHEMA', `frame ${i}: a chest registration needs every frame's chest point`);
      // Corn's rule (Atlas.chest_offset): the sprite moves by (canonical − chest), so the point placed on the world
      // position is the anchor shifted by (chest − canonical); the ground anchor stays the feet line
      const draw = inp.register ? [anchor[0] + chest[0] - canonical[0], anchor[1] + chest[1] - canonical[1]] : anchor;
      return { name: fr.sprite ?? `f${i}`, rect, anchor, draw_anchor: draw, chest, grip: fr.grip ?? s?.grip ?? null, duration_ticks: fr.duration_ticks ?? 1 };
    });
    const names = new Set(frames.map((fr) => fr.name));
    for (const e of inp.spec?.exceptions ?? []) {
      if (!names.has(e.frame)) throw new StudioError('E_SCHEMA', `exception for ${e.frame}: the clip has no such frame`);
      // a share is at most 1 (Step 16 delta-2 L3: a flicker max read as texels excused half the pixels changing)
      if (e.check === 'flicker' && e.max > 1) throw new StudioError('E_SCHEMA', `exception for ${e.frame}: a flicker max is a share of the pixels (0–1), not ${e.max}`);
    }
    const loop = inp.loop ?? !['transition', 'action'].includes(inp.kind);
    const toolFile = inp.tool ? file(inp.tool.path, home, '.png') : null;
    const doc = { format: 'gamo-studio-animation', format_version: 1, clip: inp.clip, project: inp.project, kind: inp.kind, facing: inp.facing, facing_source: inp.facing_source, loop, next: inp.next ?? null,
      atlas: { path: stored(home, atlas), sha256: sha(fs.readFileSync(atlas)), size: [img.w, img.h] }, register: inp.register ? { landmark: 'chest', canonical } : null, frames, spec: inp.spec ?? {},
      tool: toolFile ? { path: stored(home, toolFile), sha256: sha(fs.readFileSync(toolFile)), rect: inp.tool.rect, grip: inp.tool.grip } : null };
    fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, `${JSON.stringify(doc, null, 1)}\n`);
    return { clip: inp.clip, frames: frames.length, ticks: frames.reduce((t, x) => t + x.duration_ticks, 0), atlas_sha256: doc.atlas.sha256, registered: doc.register ? 'chest' : null };
  });

  reg.register({ ...common, id: 'animation.list', version: '1.0.0', stateful: false, session: 'none', summary: 'List a project\'s clips: kind, facing, frames, ticks, loop, registration, the clip that follows',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ project: PROJECT }, ['project']),
    output: { type: 'object', required: ['clips'], properties: { clips: { type: 'array', items: { type: 'object' } } } }, examples: [{ input: { project: 'quadrillion-corn' } }],
  }, (inp, ctx) => {
    const dir = path.join(homeOf(ctx), 'animations', inp.project); if (!fs.existsSync(dir)) return { clips: [] };
    return { clips: fs.readdirSync(dir).filter((n) => n.endsWith('.json')).sort().map((n) => { const c = JSON.parse(fs.readFileSync(path.join(dir, n), 'utf8')); return { clip: c.clip, kind: c.kind, facing: c.facing, frames: c.frames.length, ticks: c.frames.reduce((t, x) => t + x.duration_ticks, 0), loop: c.loop, registered: c.register?.landmark ?? null, next: c.next, tool: !!c.tool }; }) };
  });

  reg.register({ ...common, id: 'animation.inspect', version: '1.0.0', stateful: false, session: 'none', summary: 'Measure every frame of a clip from its pixels — content box, height, centroid, feet — beside what the clip declares (anchors, chest, grip, durations)',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, input: obj({ project: PROJECT, clip: CLIP }, ['project', 'clip']),
    output: { type: 'object', required: ['frames'], properties: { frames: { type: 'array', items: { type: 'object' } }, ticks: { type: 'integer', 'x-unit': 'ticks' }, facing: { type: 'string' }, kind: { type: 'string' } } },
    examples: [{ input: { project: 'quadrillion-corn', clip: 'idle' } }],
  }, (inp, ctx) => {
    const { c, img } = loadClip(homeOf(ctx), inp.project, inp.clip);
    return { kind: c.kind, facing: c.facing, loop: c.loop, ticks: c.frames.reduce((t, x) => t + x.duration_ticks, 0),
      frames: c.frames.map((f) => ({ name: f.name, duration_ticks: f.duration_ticks, declared: { rect: f.rect, anchor: f.anchor, draw_anchor: f.draw_anchor, chest: f.chest, grip: f.grip }, measured: bodyOf(crop(img, f.rect)) })) };
  });

  reg.register({ ...common, id: 'animation.validate', version: '1.0.0', stateful: false, session: 'none', summary: 'Check a clip from its pixels: feet on the ground anchor, body height, motion within the declared bob, flicker, chest and grip landmarks, loop and transition seams',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, input: obj({ project: PROJECT, clip: CLIP, spec: SPEC }, ['project', 'clip']),
    output: { type: 'object', required: ['ok', 'frames'], properties: { ok: { type: 'boolean' }, frames: { type: 'array', items: { type: 'object' } }, problems: { type: 'array', items: { type: 'object' } }, excused: { type: 'array', items: { type: 'object' } }, spec: { type: 'object' }, median_height: { type: 'integer', 'x-unit': 'texels' } } },
    examples: [{ input: { project: 'quadrillion-corn', clip: 'idle' } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const { c, img } = loadClip(home, inp.project, inp.clip); const spec = { loop: c.loop, ...c.spec, ...(inp.spec ?? {}) };
    if (c.next) { const n = loadClip(home, inp.project, c.next); const f0 = n.c.frames[0]; spec.seam = { name: `${c.next}/${f0.name}`, img: crop(n.img, f0.rect), anchor: f0.anchor, draw_anchor: f0.draw_anchor }; }
    const r = validateClip(framesFor(c, img), spec); delete spec.seam;
    return { ok: r.ok, frames: r.frames.map(({ measured, ...rest }) => rest), problems: r.problems, excused: r.frames.flatMap((f) => (f.excused ?? []).map((e) => ({ frame: f.name, ...e }))), spec, median_height: r.median_height };
  });

  const PLAY = { session: SID, project: PROJECT, clip: CLIP, at: { ...PT, 'x-unit': 'canvas pixels', description: 'where the draw anchor lands (the game\'s canvas)' }, scale: { type: 'number', minimum: 0.05, maximum: 16, 'x-unit': 'ratio', description: 'the draw scale (Corn: 0.5)' },
    face: { enum: ['left', 'right'], description: 'the direction to show: the art\'s own, or its mirror about the draw anchor (a proxy)' },
    rule: { enum: ['anchor', 'cell'], description: 'how a mirror is placed: about the draw anchor (correct, default); `cell` flips the cell in place at its unmirrored position — the H-001 defect class, for negative fixtures' },
    with_tool: { type: 'boolean' } };
  const playArgs = (c, atlasFile, tool, inp, start, backdrop) => ({ file: atlasFile, frames: c.frames.map((f) => ({ region: f.rect, anchor: f.draw_anchor, grip: f.grip ?? undefined, duration: f.duration_ticks })), at: inp.at ?? [320, 300], scale: inp.scale ?? 1,
    mirror: (inp.face ?? c.facing) !== c.facing, rule: inp.rule ?? 'anchor', loop: c.loop, start_tick: start, ...(backdrop ? { backdrop } : {}), ...(tool && inp.with_tool !== false ? { tool: { file: tool.file, region: tool.rect, grip: tool.grip } } : {}) });

  reg.register({ ...common, id: 'animation.play', version: '1.0.0', stateful: true, session: 'required', summary: 'Play a clip in a rendered session above the game, frame by frame on game ticks (the engine draws it); the other direction as a mirror about the draw anchor; a tool on its grip',
    side_effect: 'capture', timeout_ms: 20000, idempotent: false, errors: [...common.errors, 'E_SESSION', 'E_RUNTIME'], input: obj(PLAY, ['session', 'project', 'clip']),
    output: { type: 'object', required: ['id', 'start_tick', 'drawn_as'], properties: { id: { type: 'integer', 'x-unit': 'clip id', description: 'animation.stop takes it off' }, start_tick: { type: 'string' }, frames: { type: 'integer', 'x-unit': 'frames' }, drawn_as: { type: 'string' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', project: 'quadrillion-corn', clip: 'idle', at: [320, 300], scale: 0.5, face: 'right' } }],
  }, async (inp, ctx) => {
    const home = homeOf(ctx); const { c, atlasFile, tool } = loadClip(home, inp.project, inp.clip); const port = sessionPort(ctx);
    const t = Number((await port.request(inp.session, 'clock.state')).tick);
    const r = await port.request(inp.session, 'preview.animation', playArgs(c, atlasFile, tool, inp, t + 1), { mutation: true }); const res = r.result ?? r;
    return withMeta({ id: res.id, start_tick: res.start_tick, frames: res.frames, drawn_as: (inp.face ?? c.facing) === c.facing ? `the art (${c.facing})` : `a mirror of the ${c.facing}-facing art about the draw anchor` }, { session: inp.session });
  });

  reg.register({ ...common, id: 'animation.stop', version: '1.0.0', stateful: true, session: 'required', summary: 'Take a played clip off the screen (its id from animation.play), or every clip Studio plays in the session',
    side_effect: 'capture', timeout_ms: 10000, idempotent: true, errors: [...common.errors, 'E_SESSION', 'E_RUNTIME'], input: obj({ session: SID, id: { type: 'integer', minimum: 1, 'x-unit': 'clip id', description: 'the clip animation.play answered; omitted: all' } }, ['session']),
    output: { type: 'object', required: ['removed'], properties: { removed: { type: 'integer', 'x-unit': 'clips' } } }, examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', id: 1 } }],
  }, async (inp, ctx) => { const r = await sessionPort(ctx).request(inp.session, 'preview.remove', { id: inp.id ?? -1 }, { mutation: true }); return withMeta({ removed: (r.result ?? r).removed }, { session: inp.session }); });

  reg.register({ ...common, id: 'animation.capture', version: '1.1.0', stateful: true, session: 'required', summary: 'Play a clip in the engine, one tick a frame (≥10, a full cycle): each frame measured — feet, height, frame and facing (pixels vs reference renders), grip — against the clip and the engine trace',
    side_effect: 'capture', timeout_ms: 600000, cancellable: false, idempotent: false, artifacts: ['frame', 'sheet', 'video', 'manifest'], errors: [...common.errors, 'E_SESSION', 'E_RUNTIME'],
    input: obj({ ...PLAY, ticks: { type: 'integer', minimum: 1, maximum: 600, 'x-unit': 'ticks', description: 'ticks to capture, one rendered frame each (default: one full cycle, at least 10)' },
      slow_fps: { type: 'integer', minimum: 1, maximum: 60, 'x-unit': 'frames per second', description: 'the slow-motion file\'s rate (one frame a tick; default 6): needs ffmpeg, else the frames and the sheet only' } }, ['session', 'project', 'clip']),
    output: { type: 'object', required: ['ok', 'frames', 'tolerance'], properties: { ok: { type: 'boolean' }, frames: { type: 'array', items: { type: 'object' } }, residual_max: { type: ['number', 'null'], 'x-unit': 'image pixels' }, grip_max: { type: ['number', 'null'], 'x-unit': 'image pixels' },
      tolerance: { type: 'number', 'x-unit': 'image pixels' }, tolerance_from: { type: 'string' }, phases_ok: { type: 'boolean' }, facing_ok: { type: ['boolean', 'null'] }, identified: { type: 'integer', 'x-unit': 'frames' }, consecutive: { type: 'boolean' }, dir: { type: 'string' }, sheet: { type: 'string' }, references: { type: 'string' }, video: { type: ['string', 'null'] }, manifest: { type: 'string' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', project: 'quadrillion-corn', clip: 'idle', ticks: 12, at: [320, 300], scale: 0.5, face: 'right' } }],
  }, async (inp, ctx) => {
    const home = homeOf(ctx); const { c, img, atlasFile, tool } = loadClip(home, inp.project, inp.clip); const port = sessionPort(ctx); const runDir = port.runDir(inp.session); checkBudget(runDir);
    const scale = inp.scale ?? 1; const at = inp.at ?? [320, 300]; const asked = inp.face ?? c.facing; const mirror = asked !== c.facing; const sx = mirror ? -1 : 1; const withTool = !!(tool && inp.with_tool !== false);
    // a flat backdrop under the clip: the clip is what differs from it, whatever the game draws behind
    const maxW = Math.max(...c.frames.map((f) => f.rect[2])); const maxH = Math.max(...c.frames.map((f) => f.rect[3])); const pad = 8;
    const bx = Math.floor(at[0] - maxW * scale - pad); const by = Math.floor(at[1] - maxH * scale * 1.2 - pad); const bw = Math.ceil(2 * maxW * scale + 2 * pad); const bh = Math.ceil(maxH * scale * 2.4 + 2 * pad);
    const backdrop = { rect: [bx, by, bw, bh], color: CHROMA };
    const shot = async (what) => { const e = await ctx.invoke('capture.screenshot', { session: inp.session, scenario: `animation ${inp.clip} ${what}` }); if (!e.ok) throw new StudioError(e.error.code, `capture: ${e.error.message}`, e.error.details); return e.result; };
    const durations = c.frames.map((f) => f.duration_ticks); const cycle = durations.reduce((a, b) => a + b, 0); const n = inp.ticks ?? Math.max(10, cycle);
    const cells = c.frames.map((f) => { const cell = crop(img, f.rect); const body = bodyOf(cell); return { f, body, profile: body ? columnProfile(cell, body.content) : null }; });
    const dir = path.join(runDir, 'artifacts', 'animation', `${inp.clip}-${stamp()}`); fs.mkdirSync(path.join(dir, 'frames'), { recursive: true }); fs.mkdirSync(path.join(dir, 'references'));
    const mine = []; let st = 1; let box = null; const refs = []; const frames = []; const files = [];
    const remove = async () => { for (const id of mine.splice(0)) await port.request(inp.session, 'preview.remove', { id }, { mutation: true }).catch(() => {}); };
    try {
      // the references: every frame drawn still, as asked and the other way, by the same engine; what a tick shows is the
      // reference it equals in its pixels (never a formula: Step 16 review)
      for (const face of [false, true]) for (let k = 0; k < c.frames.length; k++) {
        const pr = await port.request(inp.session, 'preview.animation', { ...playArgs(c, atlasFile, tool, { ...inp, face: face ? (asked === 'left' ? 'right' : 'left') : asked }, 0, backdrop), hold: k }, { mutation: true });
        const r = pr.result ?? pr; mine.push(r.id); st = r.stretch[0];
        const sh = await shot(`reference ${k}${face ? ' turned' : ''}`); const pic = decodePng(fs.readFileSync(path.join(runDir, sh.path)));
        // only the pixels the backdrop covers whole (backdropBox: at Corn's 4/3 stretch an edge row was the game's; Step 28)
        if (!box) { box = backdropBox([bx, by, bw, bh], st, pic.w, pic.h); if (box[2] <= 0 || box[3] <= 0) throw new StudioError('E_SCHEMA', `the clip at ${at} is outside the ${pic.w}x${pic.h} picture`); }
        const cr = crop(pic, box); const rf = path.join(dir, 'references', `${face ? 'turned' : 'asked'}-${k}.png`); fs.writeFileSync(rf, encodePng(cr));
        refs.push({ frame: k, turned: face, img: cr, path: rf }); await remove();
      }
      const t0 = Number((await port.request(inp.session, 'clock.state')).tick); const start = t0 + 1;
      const pr = await port.request(inp.session, 'preview.animation', playArgs(c, atlasFile, tool, inp, start, backdrop), { mutation: true }); mine.push((pr.result ?? pr).id);
      for (let i = 0; i < n; i++) {
        await port.request(inp.session, 'clock.advance', { ticks: 1 }, { mutation: true, timeoutMs: 30000 });
        const sh = await shot(mirror ? 'mirrored' : 'source');
        const trace = ((await port.request(inp.session, 'preview.state')).animations ?? []).find((a) => a.id === mine.at(-1)) ?? null;
        const pic = decodePng(fs.readFileSync(path.join(runDir, sh.path))); const cr = crop(pic, box);
        const k = phaseAt(Number(sh.tick), start, durations, c.loop); const { f: fr, body, profile } = cells[k];
        const m = measure(pic, box, withTool);
        const exp = { feet: [(at[0] + sx * (body.feet[0] - fr.draw_anchor[0]) * scale) * st, (at[1] + (body.feet[1] - fr.draw_anchor[1]) * scale) * st], height: body.height * scale * st };
        const res = m.body ? { feet: [m.body.feet[0] - exp.feet[0], m.body.feet[1] - exp.feet[1]], height: withTool ? null : m.body.height - exp.height } : null;
        const residual = res ? Math.max(Math.abs(res.feet[0]), Math.abs(res.feet[1]), Math.abs(res.height ?? 0)) : Infinity;
        // which reference the picture is: the frame shown and the way it faces, from the pixels
        const sads = refs.map((r) => ({ r, d: sad(cr, r.img) })).sort((a, b) => a.d - b.d);
        const best = sads[0]; const twin = sads.find((x) => x.r !== best.r && x.d - best.d <= Math.max(1, best.d * 0.02));
        const same = twin && twin.r.frame === best.r.frame;   // the turned reference equals the asked one: a symmetric body
        const none = best.d > MATCH_MAX;                      // a picture no reference is: something else was drawn
        const shown = none ? -1 : twin && !same ? null : best.r.frame; const facing = none || twin ? null : (best.r.turned ? 'turned' : 'asked');
        const face = m.body && !withTool ? facing2(pic, m, profile) : null;
        let grip = null;
        if (withTool && fr.grip) {
          const want = [(at[0] + sx * (fr.grip[0] - fr.draw_anchor[0]) * scale) * st, (at[1] + (fr.grip[1] - fr.draw_anchor[1]) * scale) * st];
          grip = { measured: m.marker, expected: want.map((v) => Number(v.toFixed(2))), residual: m.marker ? Number(Math.hypot(m.marker[0] - want[0], m.marker[1] - want[1]).toFixed(2)) : null };
        }
        const out = path.join(dir, 'frames', `tick-${sh.tick}.png`); fs.writeFileSync(out, encodePng(cr)); files.push(out);
        frames.push({ tick: sh.tick, frame: sh.frame, phase: k, frame_name: fr.name, engine: trace, drawn_frame: trace?.drawn_frame ?? null, shown_by_pixels: shown, facing_by_pixels: facing, pixel_distance: best.d,
          measured: m.body ? { feet: m.body.feet.map((v) => Number(v.toFixed(2))), height: m.body.height, box: m.body.box } : null, expected: { feet: exp.feet.map((v) => Number(v.toFixed(2))), height: Number(exp.height.toFixed(2)) },
          residual: Number.isFinite(residual) ? Number(residual.toFixed(2)) : null, facing: face, grip, path: path.relative(runDir, out).split(path.sep).join('/') });
      }
    } finally { await remove(); }
    const sheetFile = path.join(dir, 'sheet.png'); fs.writeFileSync(sheetFile, contactSheet(files, { columns: Math.min(12, files.length), gap: 2 }).png);
    const refSheet = path.join(dir, 'references.png'); fs.writeFileSync(refSheet, contactSheet(refs.map((r) => r.path), { columns: c.frames.length, gap: 2 }).png);
    let video = null; const ff = findFfmpeg();
    if (ff?.codecs.apng) {
      fs.mkdirSync(path.join(dir, 'seq')); files.forEach((f, i) => fs.copyFileSync(f, path.join(dir, 'seq', `f-${String(i).padStart(6, '0')}.png`)));
      const vf = path.join(dir, 'slow.apng'); const r = spawnSync(ff.path, ['-hide_banner', '-loglevel', 'error', '-framerate', String(inp.slow_fps ?? 6), '-i', path.join(dir, 'seq', 'f-%06d.png'), ...VIDEO_CODECS.apng.args, '-f', 'apng', vf], { encoding: 'utf8', timeout: 120000 });
      fs.rmSync(path.join(dir, 'seq'), { recursive: true, force: true }); if (r.status === 0) video = vf;
    }
    // the limit, from the clip's own spec: its anchor tolerance in texels at this scale and stretch, plus half an image pixel of rasterisation
    const tol = Number((Math.max(0.5, (c.spec.anchor_tolerance ?? 2) * scale * st) + 0.5).toFixed(2));
    const residualMax = Math.max(...frames.map((x) => x.residual ?? Infinity)); const grips = frames.filter((x) => x.grip); const gripMax = grips.length ? Math.max(...grips.map((x) => x.grip.residual ?? Infinity)) : null;
    // the frame shown: the engine's sprite carries it (its region) AND the pixels are its reference; a picture equal to two
    // frames' references (identical frames) identifies nothing and is counted apart, never as a pass
    const identified = frames.filter((x) => x.shown_by_pixels !== null).length;
    const phasesOk = frames.every((x) => x.drawn_frame === x.phase && (x.shown_by_pixels === null || x.shown_by_pixels === x.phase)) && identified >= Math.ceil(frames.length / 2);
    const faced = frames.filter((x) => x.facing_by_pixels); const facingOk = faced.length ? faced.every((x) => x.facing_by_pixels === 'asked') && frames.filter((x) => x.facing?.facing).every((x) => x.facing.facing === (mirror ? 'mirrored' : 'same')) : null;
    const ticks = frames.map((x) => Number(x.tick)); const consecutive = ticks.every((t, i) => i === 0 || t === ticks[i - 1] + 1);
    const ok = residualMax <= tol && (gripMax === null || gripMax <= tol) && phasesOk && facingOk !== false && consecutive;
    const rel = (p) => path.relative(runDir, p).split(path.sep).join('/'); const runId = path.basename(runDir); const manifest = path.join(dir, 'animation.json');
    fs.writeFileSync(manifest, `${JSON.stringify({ format: 'gamo-studio-animation-capture', format_version: 2, drawer: 'studio', clip: inp.clip, project: inp.project, kind: c.kind, facing: c.facing, shown: asked, mirrored: mirror, rule: inp.rule ?? 'anchor', scale, at, stretch: st, durations, box, tolerance: tol, ok, identified, frames,
      artifacts: [...files.map((f) => describeArtifact(f, { runDir, runId, kind: 'frame' })), ...refs.map((r) => describeArtifact(r.path, { runDir, runId, kind: 'frame' })), describeArtifact(sheetFile, { runDir, runId, kind: 'sheet' }), describeArtifact(refSheet, { runDir, runId, kind: 'sheet' }), ...(video ? [describeArtifact(video, { runDir, runId, kind: 'video' })] : [])] }, null, 1)}\n`);
    return withMeta({ ok, frames, residual_max: Number.isFinite(residualMax) ? Number(residualMax.toFixed(2)) : null, grip_max: gripMax === null ? null : Number.isFinite(gripMax) ? Number(gripMax.toFixed(2)) : null, tolerance: tol,
      tolerance_from: `anchor_tolerance ${c.spec.anchor_tolerance ?? 2} texels × scale ${scale} × stretch ${st} + 0.5 px of rasterisation`, phases_ok: phasesOk, facing_ok: facingOk, identified, consecutive,
      dir: rel(dir), sheet: rel(sheetFile), references: rel(refSheet), video: video ? rel(video) : null, manifest: rel(manifest) }, { session: inp.session });
  });

  reg.register({ ...common, id: 'animation.observe', version: '1.0.0', stateful: true, session: 'required', summary: 'Check the game\'s own animated sprite tick by tick: the frame the engine draws (its trace), its pixels against the clip\'s frames, its timing against the clip\'s ticks, where it is drawn',
    side_effect: 'capture', timeout_ms: 600000, cancellable: false, idempotent: false, artifacts: ['frame', 'manifest'], errors: [...common.errors, 'E_SESSION', 'E_RUNTIME'],
    input: obj({ session: SID, project: PROJECT, clip: CLIP, node: { type: 'string', pattern: '^[A-Za-z0-9_/.-]{1,200}$', description: 'the game\'s sprite node (its path in the scene, as the capture lists it)' },
      origin_tick: { type: 'integer', minimum: 0, 'x-unit': 'ticks', description: 'the tick the game\'s animation counts from (its phase 0); default 0' },
      entity: { type: 'string', maxLength: 128, description: 'the adapter entity whose x, y is the sprite\'s draw anchor in the world (default: none, the drawn rect is not placed)' },
      ticks: { type: 'integer', minimum: 1, maximum: 600, 'x-unit': 'frames' }, natural: { type: 'boolean', description: 'capture the frames the screen shows at the session\'s speed (ticks apart at 10x/20x) instead of every tick' } }, ['session', 'project', 'clip', 'node']),
    output: { type: 'object', required: ['ok', 'frames'], properties: { ok: { type: 'boolean' }, frames: { type: 'array', items: { type: 'object' } }, timing_ok: { type: 'boolean' }, pixels_ok: { type: 'boolean' }, placement_ok: { type: ['boolean', 'null'] }, ticks_per_frame: { type: ['object', 'null'] }, manifest: { type: 'string' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', project: 'gamo-studio-reference-sandbox', clip: 'beacon', node: 'Beacon', entity: 'beacon', ticks: 40 } }],
  }, async (inp, ctx) => {
    const home = homeOf(ctx); const { c, img } = loadClip(home, inp.project, inp.clip); const port = sessionPort(ctx); const runDir = port.runDir(inp.session);
    // tick by tick (the clock still between frames: the entity's place is the frame's), or the frames the screen shows at
    // the session's speed (natural: ticks apart at 10x/20x; timing and pixels only)
    const shots = [];
    if (inp.natural) {
      const e = await ctx.invoke('capture.frames', { session: inp.session, count: inp.ticks ?? 40, natural: true, scenario: `animation.observe ${inp.clip} on ${inp.node}` });
      if (!e.ok) throw new StudioError(e.error.code, `capture: ${e.error.message}`, e.error.details);
      for (const f of e.result.frames) shots.push({ f, entity: null }); shots.analysis = e.result.analysis;
    } else {
      for (let i = 0; i < (inp.ticks ?? 40); i++) {
        await port.request(inp.session, 'clock.advance', { ticks: 1 }, { mutation: true, timeoutMs: 30000 });
        const e = await ctx.invoke('capture.screenshot', { session: inp.session, scenario: `animation.observe ${inp.clip} on ${inp.node}` });
        if (!e.ok) throw new StudioError(e.error.code, `capture: ${e.error.message}`, e.error.details);
        const en = inp.entity ? await ctx.invoke('entity.inspect', { session: inp.session, id: inp.entity }) : null;
        shots.push({ f: { ...e.result.metadata, path: e.result.path, tick: e.result.tick }, entity: en?.ok ? en.result.state : null });
      }
    }
    const durations = c.frames.map((f) => f.duration_ticks); const origin = inp.origin_tick ?? 0; const frames = [];
    const cellsImg = c.frames.map((f) => crop(img, f.rect)); const cellsMirrored = cellsImg.map(mirrorImage);
    for (const { f, entity } of shots) {
      if (f.failed) { frames.push({ tick: f.tick, failed: true }); continue; }
      const v = (f.visuals ?? []).find((x) => x.node === inp.node);
      const k = phaseAt(Number(f.tick), origin, durations, c.loop);
      // drawn facing the other way (a flip, or a negative scale): its pixels are the clip's mirrored, and it is placed
      // mirrored about its anchor (Step 16 delta N1: a mirrored game sprite scored as another texture)
      const mirrored = !!v?.mirrored;
      if (!v || !v.rect) { frames.push({ tick: f.tick, phase: k, drawn: null, problem: `the game drew no ${inp.node}` }); continue; }
      const pic = decodePng(fs.readFileSync(path.join(runDir, f.path)));
      // the pixels inside the rect the engine drew the sprite in, matched against every frame of the clip (scaled to it)
      const r = v.rect.map((x) => Math.round(x)); const x0 = Math.max(0, r[0]); const y0 = Math.max(0, r[1]);
      const inside = crop(pic, [x0, y0, Math.max(1, Math.min(r[2], pic.w - x0)), Math.max(1, Math.min(r[3], pic.h - y0))]);
      const d = (mirrored ? cellsMirrored : cellsImg).map((ci, j) => ({ j, d: sadScaled(inside, ci) })).sort((a, b) => a.d - b.d);
      // the nearest frame is only an answer when it really matches (mean RGB difference ≤ MATCH_MAX): a sprite drawn from
      // another texture matches no frame (-1), never the least bad one
      // a frame where something drawn later covers the sprite (the capture's covered_by) is no evidence of its pixels:
      // reported, not judged
      const covered = (v.covered_by ?? []).length > 0;
      const byPixels = covered ? null : d[0].d > MATCH_MAX ? -1 : d.length > 1 && d[1].d - d[0].d <= Math.max(1, d[0].d * 0.02) ? null : d[0].j;
      let placed = null;
      if (entity) {
        // where the clip says the cell is drawn: the entity's world position minus the frame's draw anchor, through the frame's transform
        const fr = c.frames[k]; const m = f.world_to_image; const p = { x: m[0] * entity.x + m[2] * entity.y + m[4], y: m[1] * entity.x + m[3] * entity.y + m[5] };
        // mirrored about the anchor, the cell's left edge is (width − anchor x) left of the place (the anchor rule); a sprite
        // flipped inside its cell (the cell rule) lands |width − 2·anchor x| away and fails here
        const ax = mirrored ? fr.rect[2] - fr.draw_anchor[0] : fr.draw_anchor[0];
        const want = [p.x - ax * m[0], p.y - fr.draw_anchor[1] * m[3]];
        placed = { drawn: [v.rect[0], v.rect[1]], expected: want.map((x) => Number(x.toFixed(2))), residual: Number(Math.hypot(v.rect[0] - want[0], v.rect[1] - want[1]).toFixed(2)) };
      }
      frames.push({ tick: f.tick, phase: k, drawn: drawnFrameOf(v, c.frames), mirrored, by_pixels: byPixels, pixel_distance: Number(d[0].d.toFixed(2)), texture: v.texture, rect: v.rect, placed, covered, covered_by: v.covered_by });
    }
    const seen = frames.filter((x) => !x.failed && x.drawn !== null);
    const timingOk = seen.length > 0 && seen.every((x) => x.drawn === x.phase); const pixelsOk = seen.every((x) => x.by_pixels === null || x.by_pixels === x.drawn) && seen.filter((x) => x.by_pixels !== null).length >= Math.ceil(seen.length / 2);
    const placedFrames = seen.filter((x) => x.placed); const placementOk = placedFrames.length ? placedFrames.every((x) => x.placed.residual <= 1.5) : null;
    const ok = timingOk && pixelsOk && placementOk !== false && seen.length === frames.length;
    void durations;
    const manifest = path.join(runDir, 'artifacts', 'animation', `observe-${inp.clip}-${stamp()}.json`); fs.mkdirSync(path.dirname(manifest), { recursive: true });
    fs.writeFileSync(manifest, `${JSON.stringify({ format: 'gamo-studio-animation-observe', format_version: 1, clip: inp.clip, node: inp.node, origin_tick: origin, durations, ok, timing_ok: timingOk, pixels_ok: pixelsOk, placement_ok: placementOk, frames }, null, 1)}\n`);
    const tpf = shots.analysis?.ticks_per_frame ?? null;
    return withMeta({ ok, frames, timing_ok: timingOk, pixels_ok: pixelsOk, placement_ok: placementOk, ticks_per_frame: tpf, manifest: path.relative(runDir, manifest).split(path.sep).join('/') }, { session: inp.session });
  });
}

/** Mean absolute difference of two pictures of one size (RGB). */
function sad(a, b) {
  if (a.w !== b.w || a.h !== b.h) return Infinity; let d = 0;
  for (let i = 0; i < a.w * a.h; i++) { const o = i * 4; d += Math.abs(a.px[o] - b.px[o]) + Math.abs(a.px[o + 1] - b.px[o + 1]) + Math.abs(a.px[o + 2] - b.px[o + 2]); }
  return d / (a.w * a.h);
}
/** The difference of a drawn sprite and a source cell, the cell sampled (nearest) at the drawn size; transparent cell pixels are not compared. */
function sadScaled(drawn, cell) {
  let d = 0; let n = 0;
  for (let y = 0; y < drawn.h; y++) for (let x = 0; x < drawn.w; x++) {
    const cx = Math.min(cell.w - 1, Math.floor((x + 0.5) * cell.w / drawn.w)); const cy = Math.min(cell.h - 1, Math.floor((y + 0.5) * cell.h / drawn.h)); const co = (cy * cell.w + cx) * 4;
    if (cell.px[co + 3] < 128) continue; const o = (y * drawn.w + x) * 4; d += Math.abs(drawn.px[o] - cell.px[co]) + Math.abs(drawn.px[o + 1] - cell.px[co + 1]) + Math.abs(drawn.px[o + 2] - cell.px[co + 2]); n++;
  }
  return n ? d / n : Infinity;
}
/** The silhouette facing of a measured body against its source profile. */
const facing2 = (pic, m, profile) => facing(columnProfile(pic, m.body.box, 64, { mask: m.mask }), profile);

/**
 * The clip in a rendered picture: the pixels inside the backdrop box that are not the backdrop colour (the
 * body, and the tool when drawn), their box, height and feet (the lowest 6 % band's centre); the tool's grip
 * marker (magenta) is reported apart and left out of the body.
 */
function measure(pic, [x0, y0, w, h], withTool) {
  const near = (o, rgb, t) => Math.abs(pic.px[o] - rgb[0]) + Math.abs(pic.px[o + 1] - rgb[1]) + Math.abs(pic.px[o + 2] - rgb[2]) < t;
  const x1 = Math.min(pic.w, x0 + w); const y1 = Math.min(pic.h, y0 + h);
  const isMarker = (o) => withTool && near(o, MARKER, 120);
  const inBody = (x, y) => { const o = (y * pic.w + x) * 4; return !near(o, CHROMA, 90) && !isMarker(o); };
  let bx0 = Infinity; let by0 = Infinity; let bx1 = -1; let by1 = -1; let mx = 0; let my = 0; let mn = 0;
  for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) {
    const o = (y * pic.w + x) * 4;
    if (isMarker(o)) { mx += x + 0.5; my += y + 0.5; mn++; continue; }
    if (near(o, CHROMA, 90)) continue;
    if (x < bx0) bx0 = x; if (x > bx1) bx1 = x; if (y < by0) by0 = y; if (y > by1) by1 = y;
  }
  const marker = mn ? [Number((mx / mn).toFixed(2)), Number((my / mn).toFixed(2))] : null;
  if (bx1 < 0) return { body: null, marker, mask: inBody };
  const height = by1 - by0 + 1; const band = Math.max(1, Math.round(height * 0.06)); let fx = 0; let fn = 0;
  for (let y = by1 - band + 1; y <= by1; y++) for (let x = bx0; x <= bx1; x++) if (inBody(x, y)) { fx += x + 0.5; fn++; }
  return { body: { box: [bx0, by0, bx1 - bx0 + 1, height], height, feet: [fx / fn, by1 + 1] }, marker, mask: inBody };
}
