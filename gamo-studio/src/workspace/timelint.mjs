// Time-domain lint and audit (Step 08; TIME_DOMAINS.md §5). Finds every place a game reads or
// drives time — wall clocks, engine time knobs, SceneTreeTimers, Timer nodes, tweens, animation,
// particles, audio, shader TIME, frame awaits, nodes that run while paused — and checks each
// against the adapter's declarations: `clock_domains` (where → domain) and `time_exceptions`
// (where + rule + reason). Without an adapter it is an audit: findings and counts only.
import fs from 'node:fs';
import path from 'node:path';
import { gdFiles, functions } from './gdscan.mjs';
import { WALL_READ, PROCESS_ALWAYS, TIME_SCALE_WRITE, FRAME_COUNTER, FRAME_AWAIT, stripComment, callForm } from './timepatterns.mjs';

const WALL = ['wall-guard', 'wall-operational', 'presentation-free'];
const PRESENTATION_OR_WALL = ['presentation-game', 'presentation-free', 'wall-guard', 'wall-operational'];
const ANY = ['game', ...PRESENTATION_OR_WALL];

// [rule, regex, need, allowed domains, why]
export const GD_RULES = [
  ['wall_read', WALL_READ, 'classify', WALL, 'a wall clock read: never game time'],
  ['frame_counter', FRAME_COUNTER, 'classify', PRESENTATION_OR_WALL, 'an engine frame counter keeps advancing while Studio pauses game time: never game time'],
  ['time_scale_write', TIME_SCALE_WRITE, 'forbid', [], 'Engine.time_scale scales delta, not ticks: it is not acceleration and breaks Studio\'s clock'],
  ['engine_rate_write', /Engine\.(physics_ticks_per_second|max_physics_steps_per_frame|max_fps)\s*=(?!=)|Engine\.set_(physics_ticks_per_second|max_physics_steps_per_frame|max_fps)\(/, 'forbid', [], 'changes the engine\'s tick or frame pacing behind the scheduler'],
  ['os_delay', /OS\.delay_(msec|usec)\(/, 'forbid', [], 'blocks the frame in wall time'],
  ['scene_timer', /create_timer\(/, 'classify', ANY, 'a SceneTreeTimer counts frame delta; with process_always (the default) it runs while paused'],
  ['timer_node', /Timer\.new\(\)/, 'classify', ANY, 'a Timer node counts frame delta'],
  ['tween', /create_tween\(|Tween\.new\(\)/, 'classify', ANY, 'a tween runs on frame time unless bound (Step 10)'],
  ['animation', /AnimationPlayer|AnimationTree|AnimatedSprite[23]D/, 'classify', ANY, 'animation runs on frame time unless bound (Step 10)'],
  ['particles', /GPUParticles[23]D|CPUParticles[23]D/, 'classify', PRESENTATION_OR_WALL, 'particles run on frame time'],
  ['audio', /AudioStreamPlayer|pitch_scale/, 'classify', ANY, 'audio playback runs in wall time; triggers belong to game time'],
  ['frame_await', FRAME_AWAIT, 'classify', ANY, 'an await resumes on a frame, not a tick'],
  ['process_always', PROCESS_ALWAYS, 'classify', PRESENTATION_OR_WALL, 'runs while the tree is paused: it cannot be game time'],
  ['video', /VideoStreamPlayer/, 'classify', PRESENTATION_OR_WALL, 'video plays in wall time'],
  ['tree_pause', /get_tree\(\)\.paused\s*=(?!=)/, 'classify', ['game'], 'the game pauses the tree: a hold, declared with hold_reasons'],
];
const TSCN_RULES = [
  ['timer_node', /\[node [^\]]*type="Timer"/, 'classify', ANY, 'a Timer node counts frame delta'],
  ['animation', /\[node [^\]]*type="(AnimationPlayer|AnimationTree|AnimatedSprite[23]D)"/, 'classify', ANY, 'animation runs on frame time unless bound'],
  ['particles', /\[node [^\]]*type="(GPU|CPU)Particles[23]D"/, 'classify', PRESENTATION_OR_WALL, 'particles run on frame time'],
  ['audio', /\[node [^\]]*type="AudioStreamPlayer(2D|3D)?"/, 'classify', ANY, 'audio playback runs in wall time'],
  ['process_always', /^\s*process_mode\s*=\s*[23]\b/, 'classify', PRESENTATION_OR_WALL, 'runs while the tree is paused'],
  ['video', /\[node [^\]]*type="VideoStreamPlayer"/, 'classify', PRESENTATION_OR_WALL, 'video plays in wall time'],
];
const SHADER_RULES = [['shader_time', /\bTIME\b/, 'classify', ['presentation-free', 'presentation-game'], 'shader TIME is engine time']];

function files(dir, exts) {
  const out = [];
  const walk = (d, rel = '') => {
    for (const e of fs.readdirSync(d, { withFileTypes: true })) {
      if (e.name.startsWith('.') || e.name === 'node_modules') continue;
      const p = path.join(d, e.name); const r = rel ? `${rel}/${e.name}` : e.name;
      if (e.isDirectory()) { if (!fs.existsSync(path.join(p, 'project.godot')) && !fs.existsSync(path.join(p, '.gdignore'))) walk(p, r); }
      else if (exts.some((x) => e.name.endsWith(x))) out.push(r);
    }
  };
  walk(dir);
  return out.sort();
}

/**
 * The string contents of each line of a function, with triple-quoted strings followed across lines
 * (a line wholly inside one is marked `inside`). Comments outside strings are ignored.
 */
function stringsByLine(lines) {
  const out = []; let triple = null; let cur = '';
  for (const l of lines) {
    const strs = []; let q = null; let inside = triple !== null;
    for (let i = 0; i < l.length; i++) {
      if (triple) { if (l.startsWith(triple, i)) { strs.push(cur); cur = ''; triple = null; i += 2; inside = false; continue; } cur += l[i]; continue; }
      const c = l[i];
      if (q) { if (c === '\\') { cur += l[i + 1] ?? ''; i++; continue; } if (c === q) { strs.push(cur); cur = ''; q = null; continue; } cur += c; continue; }
      if (c === '#') break;
      if (l.startsWith('"""', i) || l.startsWith("'''", i)) { triple = l.slice(i, i + 3); i += 2; continue; }
      if (c === '"' || c === "'") q = c;
    }
    if (q) { strs.push(cur); cur = ''; }
    if (triple && cur) { strs.push(cur); cur = ''; }
    const r = strs; r.inside = inside && triple !== null; out.push(r);
  }
  return out;
}

// TIME used as a shader operand: an operator or a bracket beside it ("sin(TIME", "= TIME;", "TIME * 2"); a UI label
// ("TIME LEFT (UV)", "Step TIME: mix") has none (Step 11 review of N-5)
const TIME_OPERAND = /[=(*+\-/,]\s*TIME\b|\bTIME\s*[*+\-/);,]/;

/** Test and tool scripts are counted apart from the game's own code in an audit. */
export const scopeOf = (f) => (/^(tests?|tools|addons)\//.test(f)   /* not experiments/: a nested project has its own project.godot and is not in this scan; the Fun Lab ships a folder of that name (Step 30) */ ? 'tooling' : 'game');

/** Every time-relevant site of a project: [{rule, where, line, text, need, allowed, why}]. */
export function timeSites(dir) {
  const out = [];
  const strip = stripComment;
  for (const f of gdFiles(dir)) {
    for (const fn of functions(fs.readFileSync(path.join(dir, f), 'utf8'))) {
      // shader code written in GDScript strings (Shader.new() + .code, or a "shader_type" literal): its
      // TIME is engine time like a .gdshader's (Step 10 review M-3)
      const strs = stringsByLine(fn.lines.map(([, l]) => l));
      const shaderFn = fn.lines.some(([, l]) => /Shader\.new\(\)/.test(strip(l))) || strs.some((xs) => xs.some((x) => /\bshader_type\b/.test(x)));
      for (const [i, [n, l]] of fn.lines.entries()) {
        // shader text: TIME with shader syntax around it (a helper that returns shader code is found too); in a
        // function that builds a shader, TIME in a line of its code; a UI label "TIME LEFT" is neither (delta N-5)
        if (strs[i].some((x) => TIME_OPERAND.test(x) || (shaderFn && strs[i].inside && /\bTIME\b/.test(x)))) out.push({ rule: 'shader_time', where: `${f}:${fn.name}`, line: n, text: l.trim().slice(0, 160), need: 'classify', allowed: ['presentation-free', 'presentation-game'], why: 'shader TIME (in a GDScript string) is engine time', scope: scopeOf(f) });
        if (strs[i].inside) continue;   // a line of a triple-quoted string is text, not code
        const code = callForm(strip(l)); if (!code.trim()) continue;   // one call form (R3-F1)
        for (const [rule, re, need, allowed, why] of GD_RULES) if (re.test(code)) out.push({ rule, where: `${f}:${fn.name}`, line: n, text: l.trim().slice(0, 160), need, allowed, why, scope: scopeOf(f) });
      }
    }
  }
  for (const f of files(dir, ['.tscn', '.tres'])) {
    let node = '<root>'; let shader = false;
    fs.readFileSync(path.join(dir, f), 'utf8').split('\n').forEach((l, i) => {
      const nm = /^\[node name="([^"]+)"/.exec(l); if (nm) node = nm[1];
      if (/^\[/.test(l)) shader = /^\[sub_resource [^\]]*type="Shader"/.test(l);
      // a shader written inline in a scene: its TIME is engine time like a .gdshader's
      if (shader && /\bTIME\b/.test(l.replace(/\/\/.*$/, ''))) out.push({ rule: 'shader_time', where: `${f}:Shader`, line: i + 1, text: l.trim().slice(0, 160), need: 'classify', allowed: ['presentation-free', 'presentation-game'], why: 'shader TIME is engine time', scope: scopeOf(f) });
      for (const [rule, re, need, allowed, why] of TSCN_RULES) if (re.test(l)) out.push({ rule, where: `${f}:${node}`, line: i + 1, text: l.trim().slice(0, 160), need, allowed, why, scope: scopeOf(f) });
    });
  }
  for (const f of files(dir, ['.gdshader', '.gdshaderinc'])) {
    fs.readFileSync(path.join(dir, f), 'utf8').split('\n').forEach((l, i) => {
      const code = l.replace(/\/\/.*$/, '');
      for (const [rule, re, need, allowed, why] of SHADER_RULES) if (re.test(code)) out.push({ rule, where: `${f}:*`, line: i + 1, text: l.trim().slice(0, 160), need, allowed, why, scope: scopeOf(f) });
    });
  }
  return out;
}

const norm = (w) => String(w ?? '').replace(/^(\S+)\s+(\S+)$/, '$1:$2');
/** The declaration that covers a site: exact `file:function`, or `file:*`. */
function lookup(map, where) { return map.get(where) ?? map.get(`${where.split(':')[0]}:*`); }

/**
 * Check the sites against a manifest ({clock_domains, time_exceptions}); without one, audit.
 * Each finding gets status classified | exception | unclassified | misclassified | forbidden.
 */
export function timeLint(dir, manifest = null) {
  const sites = timeSites(dir);
  const domains = new Map((manifest?.clock_domains ?? []).filter((d) => d.where).map((d) => [norm(d.where), d.domain]));
  const exceptions = new Map();
  for (const e of manifest?.time_exceptions ?? []) exceptions.set(`${norm(e.where)}|${e.rule}`, e);
  const findings = sites.map((s) => {
    const ex = exceptions.get(`${s.where}|${s.rule}`) ?? exceptions.get(`${s.where.split(':')[0]}:*|${s.rule}`);
    if (ex) return { ...s, status: 'exception', reason: ex.reason };
    if (s.need === 'forbid') return { ...s, status: manifest ? 'forbidden' : 'found' };
    const d = lookup(domains, s.where);
    if (!d) return { ...s, status: manifest ? 'unclassified' : 'found' };
    return { ...s, domain: d, status: s.allowed.includes(d) ? 'classified' : 'misclassified' };
  });
  const bad = findings.filter((f) => ['unclassified', 'misclassified', 'forbidden'].includes(f.status));
  const counts = {}; const countsGame = {};
  for (const f of findings) { counts[f.rule] = (counts[f.rule] ?? 0) + 1; if (f.scope === 'game') countsGame[f.rule] = (countsGame[f.rule] ?? 0) + 1; }
  const unusedExceptions = [...exceptions.values()].filter((e) => !findings.some((f) => f.status === 'exception' && f.reason === e.reason));
  return { mode: manifest ? 'lint' : 'audit', ok: manifest ? bad.length === 0 && unusedExceptions.length === 0 : null, sites: findings.length, counts, counts_game: countsGame, problems: bad, unused_exceptions: unusedExceptions, findings };
}

/** The domain an EFS-lint finding's site is declared in (used to accept classified wall reads). */
export function domainOf(manifest, where) {
  const domains = new Map((manifest?.clock_domains ?? []).filter((d) => d.where).map((d) => [norm(d.where), d.domain]));
  return lookup(domains, where) ?? null;
}
