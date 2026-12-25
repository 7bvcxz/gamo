// Static scans of a Godot project's scripts and scenes (Steps 07–08):
//  - census (ADAPTER_CONTRACT §4, T-ADP-CENSUS): every frame-loop site — engine callbacks (also in
//    inner classes), signal handlers (connected in code or in scenes), deferred-call targets, every
//    function reached from those by calls, and the sites inside them (connections, awaits, timers,
//    tweens, clock reads, I/O) — by file:function;
//  - eligibility lint for engine-fixed-step (CLOCK_CONTRACT §6, T-EFS-LINT): scripts AND scenes;
//  - adapter symbols (T-ADP-SYMBOLS): the game members an adapter touches, through aliases too;
//  - names (T-ADP-NAMES): class_name GamoStudioRunner or res://studio/ in a game.
// The scans read text; they are deliberately conservative (a hit is reported, never guessed away).
// Step 07 review H-1/H-2/L-3: the first version read only top-level functions of .gd files.
import fs from 'node:fs';
import path from 'node:path';
import { WALL_READ, PROCESS_ALWAYS, callForm, stripComment } from './timepatterns.mjs';
import { readProject } from './godotproject.mjs';
import { excludePredicate } from './sessioncopy.mjs';

function walkFiles(dir, exts) {
  const out = [];
  const walk = (d, rel = '') => {
    for (const e of fs.readdirSync(d, { withFileTypes: true })) {
      if (e.name.startsWith('.') || e.name === 'node_modules') continue;
      const p = path.join(d, e.name); const r = rel ? `${rel}/${e.name}` : e.name;
      if (e.isDirectory()) { if (!fs.existsSync(path.join(p, 'project.godot'))) walk(p, r); }
      else if (exts.some((x) => e.name.endsWith(x))) out.push(r);
    }
  };
  walk(dir);
  return out.sort();
}
export const gdFiles = (dir) => walkFiles(dir, ['.gd']);
export const sceneFiles = (dir) => walkFiles(dir, ['.tscn', '.tres']);

/** Functions of a GDScript file, inner classes included (`Inner.func`): [{name, start, lines}]. */
/**
 * The triple-quote state after one GDScript line, given the state before it (null, '"""' or "'''").
 * Ordinary strings and comments are skipped, so a '"""' inside them opens nothing.
 */
export function tripleAfter(l, triple) {
  let q = null;
  for (let i = 0; i < l.length; i++) {
    if (triple) { if (l.startsWith(triple, i)) { triple = null; i += 2; } continue; }
    const c = l[i];
    if (q) { if (c === '\\') { i++; continue; } if (c === q) q = null; continue; }
    if (c === '#') break;
    if (l.startsWith('"""', i) || l.startsWith("'''", i)) { triple = l.slice(i, i + 3); i += 2; continue; }
    if (c === '"' || c === "'") q = c;
  }
  return triple;
}

export function functions(text) {
  const lines = text.split('\n'); const fns = []; let cur = { name: '<top>', start: 1, lines: [] }; const classes = [];
  const indentOf = (l) => /^(\s*)/.exec(l)[1].replace(/\t/g, '    ').length;
  let triple = null;   // inside a triple-quoted string: its lines (column 0 or "func …" included) are text of the function
  lines.forEach((l, i) => {
    const inside = triple !== null;
    triple = tripleAfter(l, triple);   // a quote state machine: '"""' in an ordinary string or a comment opens nothing (Step 10 delta N-1)
    if (inside) { cur.lines.push([i + 1, l]); return; }
    const ind = indentOf(l);
    const cm = /^\s*class\s+([A-Za-z_][A-Za-z0-9_]*)\b[^:]*:/.exec(l);
    if (cm) { while (classes.length && classes.at(-1).indent >= ind) classes.pop(); classes.push({ name: cm[1], indent: ind }); }
    const m = /^\s*(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)/.exec(l);
    // a declaration at column 0 (var, const, signal, @export…) ends the function above it: class-level
    // code belongs to <top>, not to the preceding function (Step 08 review M-4)
    if (!m && !cm && /^[A-Za-z_@]/.test(l) && cur.name !== '<top>') { fns.push(cur); cur = { name: '<top>', start: i + 1, lines: [] }; }
    if (m) {
      while (classes.length && classes.at(-1).indent >= ind) classes.pop();
      const prefix = classes.map((c) => c.name).join('.');
      fns.push(cur); cur = { name: prefix ? `${prefix}.${m[1]}` : m[1], start: i + 1, lines: [] };
    }
    cur.lines.push([i + 1, l]);
  });
  fns.push(cur);
  return fns;
}
const code = (l) => stripComment(l).replace(/"(?:[^"\\]|\\.)*"/g, (s) => s);   // comments out; strings kept (handler names live in them)
const last = (n) => n.split('.').at(-1);

const CALLBACKS = new Set(['_process', '_physics_process', '_input', '_unhandled_input', '_unhandled_key_input', '_gui_input', '_notification', '_shortcut_input', '_integrate_forces', '_draw']);
const SITE_PATTERNS = [
  ['signal', /\.connect\(/], ['deferred', /call_deferred|\.set_deferred\(/], ['await', /\bawait\b/], ['timer', /create_timer\(|Timer\.new\(\)/],
  ['tween', /create_tween\(|Tween\.new\(\)/], ['clock', /Time\.get_ticks_|Time\.get_unix_time|OS\.get_ticks_|Time\.get_datetime|Time\.get_time|Time\.get_date/],
  ['animation', /AnimationPlayer|AnimationTree/], ['scene_change', /change_scene_to|reload_current_scene/], ['io', /FileAccess\.open|ConfigFile\.new|DirAccess\./],
];
const KEYWORDS = new Set(['if', 'elif', 'while', 'for', 'match', 'return', 'func', 'print', 'printerr', 'push_error', 'push_warning', 'assert', 'await', 'preload', 'load', 'str', 'int', 'float', 'bool', 'len', 'range', 'super', 'Vector2', 'Vector2i', 'Vector3', 'Rect2', 'Color', 'Callable', 'Array', 'Dictionary', 'String', 'StringName', 'NodePath', 'is_instance_valid', 'clamp', 'clampi', 'clampf', 'min', 'max', 'mini', 'maxi', 'abs', 'absi', 'sign', 'floor', 'ceil', 'round', 'snappedf', 'lerp', 'randi', 'randf', 'typeof', 'not', 'and', 'or', 'in']);

/** Every function of a project, with what it calls and which handlers it wires: {file, name, start, lines, calls, handlers}. */
/** The names a game's scripts could read from the environment: every upper-case literal of a script that asks for one (`files`: scripts beside the game, its adapter). */
export function knobsOf(dir, files = []) {
  const out = new Set();
  for (const f of [...gdFiles(dir).map((x) => path.join(dir, x)), ...files]) { const t = fs.readFileSync(f, 'utf8'); if (/\b(get|has)_environment\s*\(/.test(t)) for (const m of t.matchAll(/["']([A-Z][A-Z0-9_]{1,40})["']/g)) out.add(m[1]); }
  return out;
}
/** The scripts the game ships: what its export preset leaves out (tests, tools) never runs in a session or a release (Step 21). */
export function shippedGd(dir) {
  let excluded = () => false;
  try { const p = readProject(dir); const pre = p.exports.find((e) => e.name === 'Web') ?? p.exports[0]; if (pre) excluded = excludePredicate(pre.exclude_filter ?? ''); } catch {}
  return gdFiles(dir).filter((f) => !excluded(f.split(path.sep).join('/')));
}
/**
 * What the project keeps where a checkpoint of its main scene does not see it: [{in, name}] (Step 31's review, C3 and R4): autoloads, static variables of the scripts
 * it ships, and the variables of a script that is a Resource (a .tres that is changed in play comes back as its file has it).
 */
export function outsideState(dir) {
  const out = (readProject(dir).autoloads ?? []).map((name) => ({ in: 'autoload', name })); const files = shippedGd(dir); const text = new Map(files.map((f) => [f, fs.readFileSync(path.join(dir, f), 'utf8')])); const by = new Map();
  for (const [f, t] of text) { const c = /^class_name\s+(\w+)/m.exec(t)?.[1]; if (c) by.set(c, f); by.set(`res://${f}`, f); }
  const isResource = (f, seen = new Set()) => { const base = /^(?:class_name\s+\w+\s+)?extends\s+"?([^"\s#]+)"?/m.exec(text.get(f))?.[1]; return base === 'Resource' || (by.has(base) && !seen.has(base) && isResource(by.get(base), seen.add(base))); };
  for (const [f, t] of text) {
    const own = isResource(f); let triple = null;
    for (const l of t.split('\n')) { const inside = triple !== null; triple = tripleAfter(l, triple); if (inside) continue; const m = /^\s*(?:@\w+(?:\([^)]*\))?\s+)*static\s+var\s+([A-Za-z_]\w*)/.exec(l) ?? (own ? /^(?:@\w+(?:\([^)]*\))?\s+)*var\s+([A-Za-z_]\w*)/.exec(l) : null); if (m) out.push({ in: f, name: m[1], ...(/\bstatic\s+var\b/.test(l) ? {} : { resource: true }) }); }
  }
  return out;
}
/** Whether a Resource script is made in play and is in no file of the project: then it hangs on a variable, and a checkpoint has it with that variable. */
export function madeInPlay(dir, f) {
  const text = (x) => fs.readFileSync(path.join(dir, x), 'utf8'); const cls = /^class_name\s+(\w+)/m.exec(text(f))?.[1]; const from = new RegExp(`(?:${cls ? `\\b${cls}|` : ''}load\\("res://${f.replace(/[.]/g, '\\.')}"\\))\\.new\\(`);
  const consts = (t) => [...t.matchAll(/^const\s+(\w+)\s*:?=\s*preload\("res:\/\/([^"]+)"\)/gm)].filter((m) => m[2] === f).map((m) => m[1]); const makes = (t) => from.test(t) || consts(t).some((c) => new RegExp(`\\b${c}\\.new\\(`).test(t));
  return shippedGd(dir).some((x) => makes(text(x))) && !sceneFiles(dir).some((x) => text(x).includes(`"res://${f}"`));
}
function projectFunctions(dir) {
  const fns = [];
  for (const f of shippedGd(dir)) {
    for (const fn of functions(fs.readFileSync(path.join(dir, f), 'utf8'))) {
      const calls = new Set(); const handlers = new Set();
      for (const [, raw] of fn.lines.slice(1)) {
        const l = code(raw); if (!l.trim()) continue;
        for (const m of l.matchAll(/(?<![.\w])([A-Za-z_]\w*)\s*\(/g)) if (!KEYWORDS.has(m[1])) calls.add(m[1]);   // a look-behind: a call nested right inside another's parenthesis, f(g(x)), was swallowed with it (Step 29)
        for (const m of l.matchAll(/\.([A-Za-z_]\w*)\s*\(/g)) calls.add(m[1]);
        for (const m of l.matchAll(/\.connect\(\s*(?:self\.)?([A-Za-z_]\w*)\s*(?:[,).]|$)/g)) if (m[1] !== 'func' && m[1] !== 'Callable') handlers.add(m[1]);
        for (const m of l.matchAll(/Callable\(\s*[A-Za-z_][\w.]*(?:\(\))?\s*,\s*["&]*"?([A-Za-z_]\w*)"/g)) handlers.add(m[1]);   // Callable(self or another object, "m")
        for (const m of l.matchAll(/\.connect\(\s*["&]*"[A-Za-z_]\w*"\s*,\s*(?:self\.)?([A-Za-z_]\w*)/g)) if (m[1] !== 'func' && m[1] !== 'Callable') handlers.add(m[1]);   // connect("signal", handler)
        for (const m of l.matchAll(/(?:^|[^.\w])call\(\s*["&]*"([A-Za-z_]\w*)"/g)) handlers.add(m[1]);   // call("m")
        for (const m of l.matchAll(/\bcallv?\(\s*["&]*"([A-Za-z_]\w*)"/g)) calls.add(m[1]);   // other.call("m"): a call by name on another object (Step 29: Motorio's HUD, audio and pad are reached so)
        for (const m of l.matchAll(/tween_callback\(\s*(?:self\.)?([A-Za-z_]\w*)/g)) if (m[1] !== 'func' && m[1] !== 'Callable') handlers.add(m[1]);
        for (const m of l.matchAll(/(?:^|[^.\w])([A-Za-z_]\w*)\.call_deferred\(/g)) handlers.add(m[1]);
        for (const m of l.matchAll(/call_deferred\(\s*"([A-Za-z_]\w*)"/g)) handlers.add(m[1]);
      }
      fns.push({ file: f, name: fn.name, start: fn.start, lines: fn.lines, calls, handlers });
    }
  }
  return fns;
}

/** Handler methods named by scene connections: [{scene, method, line}]. */
function sceneConnections(dir) {
  const out = [];
  for (const f of sceneFiles(dir)) fs.readFileSync(path.join(dir, f), 'utf8').split('\n').forEach((l, i) => {
    const m = /^\[connection [^\]]*method="([A-Za-z_]\w*)"/.exec(l); if (m) out.push({ scene: f, method: m[1], line: i + 1 });
  });
  return out;
}

/** For every script that ships, the scripts that extend it, at any depth: file -> Set of files. */
function heirsOf(dir) {
  const files = shippedGd(dir); const by = new Map(); const base = new Map();
  for (const f of files) { const t = fs.readFileSync(path.join(dir, f), 'utf8'); const c = /^class_name\s+(\w+)/m.exec(t)?.[1]; if (c) by.set(c, f); by.set(`res://${f}`, f); base.set(f, /^extends\s+"?([^"\s#]+)"?/m.exec(t)?.[1] ?? null); }
  const out = new Map(); for (const f of files) { let at = by.get(base.get(f)); for (let i = 0; at && at !== f && i < 16; i++) { (out.get(at) ?? out.set(at, new Set()).get(at)).add(f); at = by.get(base.get(at)); } } return out;
}
export function census(dir) {
  const fns = projectFunctions(dir); const sites = [];
  const byName = new Map(); for (const fn of fns) { const k = last(fn.name); if (!byName.has(k)) byName.set(k, []); byName.get(k).push(fn); }
  // a call to a function of one's own reaches what a script that extends this one made of it (Step 30 review m4: every rule of Popcorn's factory moves in
  // a `_tick` that only its base class calls, and no inventory had it)
  const heirs = heirsOf(dir); const resolve = (name, from) => { const all = byName.get(name) ?? []; const own = heirs.get(from); const same = all.filter((x) => x.file === from || own?.has(x.file)); return same.some((x) => x.file === from) || same.length ? same : all; };
  const roots = new Map();   // where -> kind
  for (const fn of fns) {
    if (fn.name === '<top>') continue;
    if (CALLBACKS.has(last(fn.name))) roots.set(`${fn.file}:${fn.name}`, ['callback', fn.start]);
  }
  for (const fn of fns) for (const h of fn.handlers) for (const t of resolve(h, fn.file)) if (t.name !== '<top>') roots.set(`${t.file}:${t.name}`, roots.get(`${t.file}:${t.name}`) ?? ['handler', t.start]);
  for (const c of sceneConnections(dir)) {
    const ts = resolve(c.method, null);
    if (!ts.length) roots.set(`${c.scene}:${c.method}`, ['handler', c.line]);
    for (const t of ts) roots.set(`${t.file}:${t.name}`, roots.get(`${t.file}:${t.name}`) ?? ['handler', t.start]);
  }
  for (const [where, [kind, line]] of roots) sites.push({ where, kind, line });
  // everything reached from a callback or handler by calls is a frame-loop site too (a per-tick helper)
  const fnAt = new Map(fns.map((fn) => [`${fn.file}:${fn.name}`, fn]));
  const seen = new Set(roots.keys()); const queue = [...roots.keys()].filter((w) => fnAt.has(w));
  while (queue.length) {
    const fn = fnAt.get(queue.shift());
    for (const c of fn.calls) for (const t of resolve(c, fn.file)) {
      const w = `${t.file}:${t.name}`; if (t.name === '<top>' || seen.has(w)) continue;
      seen.add(w); queue.push(w); sites.push({ where: w, kind: 'reached', line: t.start });
    }
  }
  for (const fn of fns) {
    for (const [kind, re] of SITE_PATTERNS) {
      const hit = fn.lines.find(([, l]) => re.test(l) && !/^\s*#/.test(l));
      if (hit) sites.push({ where: `${fn.file}:${fn.name}`, kind, line: hit[0] });
    }
  }
  return sites;
}

/** Census sites that no inventory entry classifies (an entry `file:function` covers every kind in that function). */
export function unclassified(sites, inventory) {
  const covered = new Set(inventory.map((e) => e.where));
  const byFn = [...new Set(sites.map((s) => s.where))];
  return byFn.filter((w) => !covered.has(w)).map((w) => ({ where: w, kinds: sites.filter((s) => s.where === w).map((s) => `${s.kind}@${s.line}`) }));
}

const WALL = WALL_READ;
/** Whether a line calls `name(…)` with exactly one argument, whatever brackets are in it: the tree's own set_pause takes one, a game's set_pause(reason, on) is not the tree's. */
function oneArgument(line, name) {
  for (const m of line.matchAll(new RegExp(`(?:^|[^\\w])${name}\\(`, 'g'))) {
    let depth = 1; let commas = 0; let any = false; let quote = null;
    for (let i = m.index + m[0].length; i < line.length && depth > 0; i++) { const ch = line[i]; if (quote) { if (ch === '\\') i++; else if (ch === quote) quote = null; continue; } if (ch === '"' || ch === "'") { quote = ch; any = true; } else if ('([{'.includes(ch)) { depth++; any = true; } else if (')]}'.includes(ch)) depth--; else if (ch === ',' && depth === 1) commas++; else if (/\S/.test(ch)) any = true; }
    if (any && commas === 0) return true;
  }
  return false;
}
const LINT = [
  ['wall-clock read', WALL],
  ['process mode ALWAYS / WHEN_PAUSED', PROCESS_ALWAYS],
  ['create_timer without process_always=false', /create_timer\((?![^)]*,\s*false)/],
  ['tween that runs while paused', /TWEEN_PAUSE_PROCESS|set_pause_mode\(\s*Tween\.TWEEN_PAUSE_PROCESS/],
  ['the game pauses the tree', { test: (c) => /get_tree\(\)\.paused\s*=(?!=)|\bpaused\s*=\s*(true|false)\b/.test(c) || oneArgument(c, 'set_pause') }],   // the tree's takes one argument; a game's own set_pause(reason, on) is not the tree (Step 30: Windup, Popcorn, the Fun Lab)
];
const SCENE_LINT = [['process mode ALWAYS / WHEN_PAUSED', /^\s*process_mode\s*=\s*[23]\b/]];

// Rules a site may meet if the adapter declares it outside game time (TIME_DOMAINS.md §5):
// a wall-guard toast may read the wall clock and run while paused; a game rule may not.
const NON_GAME_OK = new Set(['wall-clock read', 'process mode ALWAYS / WHEN_PAUSED', 'create_timer without process_always=false', 'tween that runs while paused']);

/**
 * Engine-fixed-step eligibility (CLOCK_CONTRACT §6). `rate` = the --fixed-fps Studio will launch with
 * (the adapter's quantum). `domainOf(where)` gives a site's declared time domain; `holdSite(where)`
 * says whether the inventory declares it as a hold (a declared hold may pause the tree, §6).
 */
export function efsLint(dir, { rate = 60, domainOf = null, holdSite = null, clockSeam = null, clockSwitch = null, excepted = null, tooling = null } = {}) {
  const findings = [];
  for (const f of gdFiles(dir)) {
    for (const fn of functions(fs.readFileSync(path.join(dir, f), 'utf8'))) {
      for (const [n, l] of fn.lines) {
        if (/^\s*#/.test(l)) continue;
        const c = callForm(stripComment(l));   // one call form (R3-F1); a '#' inside a string is no comment (Step 28 release QA round 5)
        for (const [rule, re] of LINT) {
          if (!re.test(c)) continue;
          const site = `${f}:${fn.name}`; const d = domainOf ? domainOf(site) : null;
          if (d && d !== 'game' && NON_GAME_OK.has(rule)) continue;   // declared outside game time: the time lint checks it
          if (rule === 'the game pauses the tree' && holdSite?.(site)) continue;   // a declared hold the gate never overrides
          if (excepted?.(site, rule)) continue;       // a time_exception of the manifest, with its reason
          if (rule === 'the game pauses the tree' && tooling?.(f)) continue;   // a test or a tool that puts the tree back between its cases (Step 30, the Fun Lab): never shipped, never in a session
          findings.push({ rule, where: `${f}:${n}`, site, line: l.trim().slice(0, 160) });
        }
      }
    }
  }
  for (const f of sceneFiles(dir)) {
    let node = '<root>';
    fs.readFileSync(path.join(dir, f), 'utf8').split('\n').forEach((l, i) => {
      const nm = /^\[node name="([^"]+)"/.exec(l); if (nm) node = nm[1];
      for (const [rule, re] of SCENE_LINT) {
        if (!re.test(l)) continue;
        const site = `${f}:${node}`; const d = domainOf ? domainOf(site) : null;
        if ((d && d !== 'game') || excepted?.(site, rule)) continue;       // a node of a scene can be an exception with its reason too
        findings.push({ rule, where: `${f}:${i + 1}`, site, line: l.trim().slice(0, 160) });
      }
    });
  }
  const proj = fs.existsSync(path.join(dir, 'project.godot')) ? fs.readFileSync(path.join(dir, 'project.godot'), 'utf8') : '';
  const tps = Number(/common\/physics_ticks_per_second=(\d+)/.exec(proj)?.[1] ?? 60);
  // Studio's runner sets the physics rate to --fixed-fps R before any game code runs (Step 28), so every frame is one
  // physics step. A project rate that differs matters to a game that runs engine physics: it would step at R, not at its
  // own rate. Only a game that declares a clock seam may differ (Corn: its rules run in _process at 1/30; its one physics
  // callback is the seam, switched off unconditionally in its own _ready and switched on only by its adapter), and only if
  // nothing else in it depends on the physics step (physicsUses). Without the declaration a different rate is refused, as
  // before Step 28 (Step 28 part-1 review F1: a partial regex alone admitted games it should refuse).
  if (tps !== rate) {
    const uses = clockSeam ? physicsUses(dir, clockSeam, clockSwitch) : ['no clock_seam is declared'];
    if (uses.length) findings.push({ rule: 'physics_ticks_per_second differs from --fixed-fps', where: 'project.godot', line: `physics_ticks_per_second=${tps}, fixed fps ${rate}; the game depends on the physics step: ${uses.slice(0, 4).join('; ')}` });
  }
  if (/2d\/run_on_separate_thread=true|3d\/run_on_separate_thread=true/.test(proj)) findings.push({ rule: 'physics on a separate thread', where: 'project.godot', line: 'run_on_separate_thread=true' });
  return findings;
}

// What makes a game's behaviour depend on the engine's physics rate or step: physics callbacks, bodies and areas, the
// physics servers, the physics step's delta, rate or frame count, the physics_frame signal (an await or a handler), timers,
// tweens, animation players and cameras processed in the physics step, physics interpolation (scripts); physics node types,
// nodes whose process callback is the physics step and tile physics layers (scenes and resources); physics interpolation
// (project). Step 28 part-1 review F1 planted an await on physics_frame, an interpolation read and the project setting:
// the first version of this list missed all three. Navigation agents and obstacles (their path and avoidance run on the physics
// step: review P4 R4) count as physics nodes. The part-2 review's R12 switched the engine's INTERNAL physics callback on and
// acted on its notification inside functions the manifest already declares (P4): set_physics_process_internal (but a literal
// `false`) and NOTIFICATION_(INTERNAL_)PHYSICS_PROCESS are physics uses too.
const PHYSICS_CODE = new RegExp([
  String.raw`\bfunc\s+(_physics_process|_integrate_forces)\b`, String.raw`\bNOTIFICATION_(INTERNAL_)?PHYSICS_PROCESS\b`, String.raw`\bset_physics_process_internal\s*\((?!\s*false\s*\))`,
  String.raw`\b(RigidBody|CharacterBody|StaticBody|AnimatableBody|Area|RayCast|ShapeCast|CollisionShape|CollisionPolygon|PhysicalBone|VehicleBody|SoftBody|NavigationAgent|NavigationObstacle)[23]D\b`,
  String.raw`PhysicsServer[23]D`, String.raw`\bmove_and_(slide|collide)\(`, String.raw`get_physics_process_delta_time\(`, String.raw`physics_ticks_per_second`, String.raw`get_physics_frames\(`,
  String.raw`\bphysics_frame\b`, String.raw`TIMER_PROCESS_PHYSICS`, String.raw`TWEEN_PROCESS_PHYSICS`, String.raw`ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS`, String.raw`ANIMATION_PROCESS_PHYSICS`,
  String.raw`CAMERA2D_PROCESS_PHYSICS`, String.raw`physics_interpolation`, String.raw`\b(process_callback|callback_mode_process|playback_process_mode)\s*=\s*0\b`,
  String.raw`create_timer\([^,()]*,[^,()]*,\s*true\b`,
].join('|'));
const PHYSICS_SCENE = /\[node [^\]]*type="(RigidBody|CharacterBody|StaticBody|AnimatableBody|Area|RayCast|ShapeCast|CollisionShape|CollisionPolygon|PhysicalBone|VehicleBody|SoftBody|NavigationAgent|NavigationObstacle)[23]D"|^\s*(process_callback|callback_mode_process|playback_process_mode)\s*=\s*0\b|^\s*physics_layer_\d+\/|^\s*physics_interpolation_mode\s*=\s*1\b/;

/** The statements of a function's body at its own top level: [lineNo, text] of lines indented exactly as its first statement. */
function topLevel(fn) {
  const body = fn.lines.slice(1).filter(([, l]) => stripComment(l).trim() !== '');
  if (!body.length) return { lines: [], body };
  const ind = (l) => /^(\s*)/.exec(l)[1].replace(/\t/g, '    ').length; const base = ind(body[0][1]);
  return { lines: body.filter(([, l]) => ind(l) === base), body };
}
/**
 * Whether a function switches physics processing off unconditionally: `set_physics_process(false)` as a statement of its
 * own top level, with no `return` or `await` anywhere in it before that statement (an early return or a nested switch-off
 * leaves the callback on in some runs: review F1 L6).
 */
function switchesOffAtTop(fn) {
  const { lines, body } = topLevel(fn);
  const at = lines.find(([, l]) => /^\s*set_physics_process\(\s*false\s*\)\s*$/.test(stripComment(l)));
  if (!at) return false;
  return !body.some(([n, l]) => n < at[0] && /\b(return|await)\b/.test(stripComment(l)));
}

/**
 * Where a project depends on the engine's physics step (CLOCK_CONTRACT §6, Step 28): ["file:line text"]. `clockSeam` (the
 * adapter's declared `clock_seam.where`, file:_physics_process) is not physics: a callback that only Studio's adapter
 * switches on. It counts unless that file's `_ready` switches physics processing off unconditionally at its top level.
 * `clockSwitch` (`clock_seam.switch`, Class.function) is the one function that may switch it on: any other
 * `set_physics_process` that is not a literal `false`, anywhere in the game, and any call of the switch from the game's
 * own code are physics uses (review F1 L5: the game turning its own seam on was accepted), and so is any mention of the switch's NAME
 * in a string ("studio_seam", &"studio_seam": call, call_deferred, Callable(self, …), a connect by name — part-2 review P4 R2: a call by
 * name escaped this lint and T-CORN-SEAM-INERT alike).
 */
export function physicsUses(dir, clockSeam = null, clockSwitch = null) {
  const out = [];
  const seamFile = clockSeam ? clockSeam.slice(0, clockSeam.lastIndexOf(':')) : null;
  const switchFn = clockSwitch ? clockSwitch.split('.').at(-1) : null;
  for (const f of shippedGd(dir)) {
    const text = fs.readFileSync(path.join(dir, f), 'utf8'); const fns = functions(text);
    const ready = fns.find((fn) => fn.name === '_ready');
    const off = f === seamFile && !!ready && switchesOffAtTop(ready);
    const offLine = off ? topLevel(ready).lines.find(([, l]) => /^\s*set_physics_process\(\s*false\s*\)\s*$/.test(stripComment(l)))[0] : -1;
    for (const fn of fns) for (const [n, l] of fn.lines) {
      const c = callForm(stripComment(l));   // the one call form of both lints (release QA round 4: a spaced read passed)
      if (/\bset_physics_process\b/.test(c)) {
        const inSwitch = f === seamFile && switchFn && fn.name === switchFn;
        const literalOff = /^\s*set_physics_process\(\s*false\s*\)\s*$/.test(c);
        if (!inSwitch && !literalOff) { out.push(`${f}:${n} physics processing switched outside the declared clock seam switch: ${l.trim().slice(0, 80)}`); continue; }
        if (n === offLine || inSwitch) continue;
      }
      if (switchFn && new RegExp(`\\b${switchFn}\\s*\\(`).test(c) && !/^\s*func\s/.test(c)) { out.push(`${f}:${n} the game calls its own clock seam switch: ${l.trim().slice(0, 80)}`); continue; }
      if (switchFn && new RegExp(`["']${switchFn}["']`).test(c)) { out.push(`${f}:${n} the game names its own clock seam switch (a call by name): ${l.trim().slice(0, 80)}`); continue; }
      if (!PHYSICS_CODE.test(c)) continue;
      if (clockSeam === `${f}:${fn.name}` && fn.name.split('.').at(-1) === '_physics_process' && off && /^\s*func\s/.test(c)) continue;
      out.push(`${f}:${n} ${l.trim().slice(0, 80)}`);
    }
  }
  for (const f of sceneFiles(dir)) fs.readFileSync(path.join(dir, f), 'utf8').split('\n').forEach((l, i) => { if (PHYSICS_SCENE.test(l)) out.push(`${f}:${i + 1} ${l.trim().slice(0, 80)}`); });
  const proj = fs.existsSync(path.join(dir, 'project.godot')) ? fs.readFileSync(path.join(dir, 'project.godot'), 'utf8') : '';
  if (/^\s*common\/physics_interpolation\s*=\s*true/m.test(proj)) out.push('project.godot physics/common/physics_interpolation=true');
  return out;
}

/** Engine API an adapter may call on the game's nodes without a seam (Node/Object methods, not game code). */
export const ENGINE_API = new Set(['get_children', 'get_child', 'get_child_count', 'has_node', 'has_method', 'is_queued_for_deletion', 'is_inside_tree', 'is_node_ready', 'get_tree', 'scene_file_path', 'name', 'get_meta', 'has_meta', 'position', 'global_position', 'velocity']);

/**
 * Members of the game an adapter touches: `game.<name>`, through aliases of `game` (`var g = game`)
 * too, and node paths (`game.get_node("X")` → `node:X`). A member of a declared seam object is covered
 * by that seam (the seam names an object the adapter may read).
 */
export function adapterSymbols(adapterFile) {
  const text = fs.readFileSync(adapterFile, 'utf8').split('\n').map((l) => stripComment(l)).join('\n');
  const names = new Set(['game']);
  for (const m of text.matchAll(/\bvar\s+([A-Za-z_]\w*)\s*(?::\s*[A-Za-z_][\w.]*\s*)?:?=\s*game\s*$/gm)) names.add(m[1]);
  for (const m of text.matchAll(/^\s*([A-Za-z_]\w*)\s*=\s*game\s*$/gm)) if (m[1] !== 'game') names.add(m[1]);
  const syms = new Set();
  for (const n of names) {
    for (const m of text.matchAll(new RegExp(`\\b${n}\\.get_node(?:_or_null)?\\(\\s*"([^"]+)"`, 'g'))) syms.add(`node:${m[1]}`);
    for (const m of text.matchAll(new RegExp(`\\b${n}\\.([A-Za-z_][A-Za-z0-9_]*)`, 'g'))) if (!['get_node', 'get_node_or_null'].includes(m[1])) syms.add(m[1]);
  }
  return [...syms].sort();
}

export function namesCheck(dir) {
  const bad = [];
  for (const f of gdFiles(dir)) {
    const t = fs.readFileSync(path.join(dir, f), 'utf8');
    if (/^\s*class_name\s+GamoStudioRunner\b/m.test(t)) bad.push(`${f}: declares class_name GamoStudioRunner`);
  }
  if (fs.existsSync(path.join(dir, 'studio'))) bad.push('the game has a res://studio/ folder');
  return bad;
}
