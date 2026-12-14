// Static scans of a Godot project's scripts (Step 07):
//  - census (ADAPTER_CONTRACT §4, T-ADP-CENSUS): every frame-loop site — callbacks, signal
//    connections, deferred calls, awaits, timers, tweens, clock reads — with file:function;
//  - eligibility lint for engine-fixed-step (CLOCK_CONTRACT §6, T-EFS-LINT);
//  - adapter symbols (T-ADP-SYMBOLS): the game members an adapter touches;
//  - names (T-ADP-NAMES): class_name GamoStudioRunner or res://studio/ in a game.
// The scans read text; they are deliberately conservative (a hit is reported, never guessed away).
import fs from 'node:fs';
import path from 'node:path';

export function gdFiles(dir) {
  const out = [];
  const walk = (d, rel = '') => {
    for (const e of fs.readdirSync(d, { withFileTypes: true })) {
      if (e.name.startsWith('.') || e.name === 'node_modules') continue;
      const p = path.join(d, e.name); const r = rel ? `${rel}/${e.name}` : e.name;
      if (e.isDirectory()) { if (!fs.existsSync(path.join(p, 'project.godot'))) walk(p, r); }
      else if (e.name.endsWith('.gd')) out.push(r);
    }
  };
  walk(dir);
  return out.sort();
}

/** Split a GDScript file into functions: [{name, start, lines}] (top-level `func` only). */
export function functions(text) {
  const lines = text.split('\n'); const fns = []; let cur = { name: '<top>', start: 1, lines: [] };
  lines.forEach((l, i) => {
    const m = /^(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)/.exec(l);
    if (m) { fns.push(cur); cur = { name: m[1], start: i + 1, lines: [] }; }
    cur.lines.push([i + 1, l]);
  });
  fns.push(cur);
  return fns;
}

const CALLBACKS = new Set(['_process', '_physics_process', '_input', '_unhandled_input', '_unhandled_key_input', '_gui_input', '_notification', '_shortcut_input']);
const SITE_PATTERNS = [
  ['signal', /\.connect\(/], ['deferred', /call_deferred|\.set_deferred\(/], ['await', /\bawait\b/], ['timer', /create_timer\(|Timer\.new\(\)/],
  ['tween', /create_tween\(|Tween\.new\(\)/], ['clock', /Time\.get_ticks_|Time\.get_unix_time|OS\.get_ticks_|Time\.get_datetime|Time\.get_time/],
  ['animation', /AnimationPlayer|AnimationTree/], ['scene_change', /change_scene_to/], ['io', /FileAccess\.open|ConfigFile\.new|DirAccess\./],
];

export function census(dir) {
  const sites = [];
  for (const f of gdFiles(dir)) {
    const text = fs.readFileSync(path.join(dir, f), 'utf8');
    for (const fn of functions(text)) {
      if (CALLBACKS.has(fn.name)) sites.push({ where: `${f}:${fn.name}`, kind: 'callback', line: fn.start });
      for (const [kind, re] of SITE_PATTERNS) {
        const hit = fn.lines.find(([, l]) => re.test(l) && !/^\s*#/.test(l));
        if (hit) sites.push({ where: `${f}:${fn.name}`, kind, line: hit[0] });
      }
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

const LINT = [
  ['wall-clock read', /Time\.get_ticks_|Time\.get_unix_time|OS\.get_ticks_|Time\.get_time_dict_from_system|Time\.get_datetime/],
  ['process mode ALWAYS / WHEN_PAUSED', /PROCESS_MODE_ALWAYS|PROCESS_MODE_WHEN_PAUSED/],
  ['create_timer without process_always=false', /create_timer\((?![^)]*,\s*false)/],
  ['tween that runs while paused', /TWEEN_PAUSE_PROCESS|set_pause_mode\(\s*Tween\.TWEEN_PAUSE_PROCESS/],
  ['the game pauses the tree', /get_tree\(\)\.paused\s*=|\bpaused\s*=\s*(true|false)/],
];

/** Engine-fixed-step eligibility (CLOCK_CONTRACT §6). `rate` = the --fixed-fps Studio will launch with. */
// Rules a site may meet if the adapter declares it outside game time (TIME_DOMAINS.md §5):
// a wall-guard toast may read the wall clock and run while paused; a game rule may not.
const NON_GAME_OK = new Set(['wall-clock read', 'process mode ALWAYS / WHEN_PAUSED', 'create_timer without process_always=false', 'tween that runs while paused']);

export function efsLint(dir, { rate = 60, domainOf = null } = {}) {
  const findings = [];
  for (const f of gdFiles(dir)) {
    for (const fn of functions(fs.readFileSync(path.join(dir, f), 'utf8'))) {
      for (const [n, l] of fn.lines) {
        if (/^\s*#/.test(l)) continue;
        for (const [rule, re] of LINT) {
          if (!re.test(l)) continue;
          const d = domainOf ? domainOf(`${f}:${fn.name}`) : null;
          if (d && d !== 'game' && NON_GAME_OK.has(rule)) continue;   // declared outside game time: the time lint checks it
          findings.push({ rule, where: `${f}:${n}`, site: `${f}:${fn.name}`, line: l.trim().slice(0, 160) });
        }
      }
    }
  }
  const proj = fs.existsSync(path.join(dir, 'project.godot')) ? fs.readFileSync(path.join(dir, 'project.godot'), 'utf8') : '';
  const tps = Number(/common\/physics_ticks_per_second=(\d+)/.exec(proj)?.[1] ?? 60);
  if (tps !== rate) findings.push({ rule: 'physics_ticks_per_second differs from --fixed-fps', where: 'project.godot', line: `physics_ticks_per_second=${tps}, fixed fps ${rate}` });
  if (/2d\/run_on_separate_thread=true|3d\/run_on_separate_thread=true/.test(proj)) findings.push({ rule: 'physics on a separate thread', where: 'project.godot', line: 'run_on_separate_thread=true' });
  return findings;
}

/** Engine API an adapter may call on the game's nodes without a seam (Node/Object methods, not game code). */
export const ENGINE_API = new Set(['get_children', 'get_child', 'get_child_count', 'get_node', 'get_node_or_null', 'has_node', 'is_queued_for_deletion', 'is_inside_tree', 'is_node_ready', 'get_tree', 'scene_file_path', 'name', 'get_meta', 'has_meta', 'position', 'global_position', 'velocity']);

/** Members of the game an adapter touches: `game.<name>` and `game.<name>.…`. */
export function adapterSymbols(adapterFile) {
  const text = fs.readFileSync(adapterFile, 'utf8').split('\n').filter((l) => !/^\s*#/.test(l)).join('\n');
  return [...new Set([...text.matchAll(/\bgame\.([A-Za-z_][A-Za-z0-9_]*)/g)].map((m) => m[1]))].sort();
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
