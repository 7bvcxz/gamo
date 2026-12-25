// Adapter conformance, static part (ADAPTER_CONTRACT §4–§6; Steps 07–08): census vs inventory, seams,
// names, hold reasons, engine-fixed-step eligibility, the time-domain lint. The live part runs
// through commands (adapter.conform).
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../core/errors.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../core/paths.mjs';
import { census, unclassified, efsLint, adapterSymbols, namesCheck, ENGINE_API, functions, gdFiles, shippedGd, outsideState, madeInPlay } from './gdscan.mjs';
import { stripComment } from './timepatterns.mjs';
import { timeLint, domainOf } from './timelint.mjs';
import { readProject } from './godotproject.mjs';
import { userDirsOf } from './discover.mjs';
import { makeSessionCopy } from './sessioncopy.mjs';
import { codeScripts } from './gamescript.mjs';

export function adapterPaths(project, repo = REPO_ROOT) {
  const dir = project.kind === 'studio' ? path.join(repo, path.dirname(project.path), 'adapter') : path.join(repo === REPO_ROOT ? STUDIO_ROOT : path.join(repo, 'gamo-studio'), 'adapters', project.id);
  return { dir, script: path.join(dir, 'adapter.gd'), manifest: path.join(dir, 'studio.json') };
}

/** The rate Studio launches engine-fixed-step with: the adapter's quantum (CLOCK §6), else the project setting. */
/** The runner and what it brings, as one hash: what a session of any game is run by. */
export function sdkFingerprint(dir = path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio')) {
  const files = fs.readdirSync(dir).filter((f) => f.endsWith('.gd')).sort(); const h = crypto.createHash('sha256');
  for (const f of files) h.update(`${f}\0`).update(fs.readFileSync(path.join(dir, f)));
  return { sha256: h.digest('hex'), files };
}
/** The adapter as one hash: its script, and its manifest without what conformance itself writes into it. */
export const adapterFingerprint = (script, manifest) => crypto.createHash('sha256').update(fs.readFileSync(script)).update('\0').update(said(manifest)).digest('hex');
/** A manifest as one hash, without what conformance writes into it: conforming again is no other adapter (a checkpoint, a recording and a session's identity compare it). */
export const manifestFingerprint = (manifest) => crypto.createHash('sha256').update(said(manifest)).digest('hex');
const said = (manifest) => JSON.stringify(Object.fromEntries(Object.entries(manifest ?? {}).filter(([k]) => !k.startsWith('verified_'))));
/**
 * What of a session is not what conformance saw live (ADAPTER_CONTRACT §6): the game's tree, the adapter, the SDK. Empty: verified. Until the
 * final audit only the game was compared: an adapter that reported wrong points went on being "verified", and its verdict was PASS (AUDIT H2).
 */
export function drift(manifest, { tree, script, sdk = sdkFingerprint().sha256 }) {
  const out = []; if (!tree || manifest?.verified_source_tree_sha256 !== tree) out.push('game');
  if (manifest?.verified_adapter_sha256 !== adapterFingerprint(script, manifest)) out.push('adapter');
  if (manifest?.verified_sdk_sha256 !== sdk) out.push('sdk'); return out;
}
/** Whether the game as a session would copy it now is the tree that was seen live: asked when the commits differ (conformed with uncommitted files that were committed since). */
export const sameTree = (repo, dir, sha256, includeDirty = true) => treeNow(repo, dir, includeDirty) === sha256;
/** The tree that a session would copy now, or null where none can be made. */
export function treeNow(repo, dir, includeDirty = true) {
  const at = fs.mkdtempSync(path.join(os.tmpdir(), 'gs-tree-')); try { return makeSessionCopy({ repo, gamePath: dir, dest: path.join(at, 'copy'), includeDirty }).source_tree_sha256; } catch { return null; } finally { fs.rmSync(at, { recursive: true, force: true }); }
}

/** The conformance of a project as it lies in the checkout, without a session: what a gate or a report says it stood on ('none' without an adapter). */
export function conformanceNow(project, repo = REPO_ROOT, includeDirty = true) {
  const a = adapterPaths(project, repo); if (!fs.existsSync(a.script)) return { state: 'none', drift: [], source_tree_sha256: treeNow(repo, project.path, includeDirty) };
  let m = null; try { m = JSON.parse(fs.readFileSync(a.manifest, 'utf8')); } catch { /* no manifest: nothing was verified */ }
  const tree = treeNow(repo, project.path, includeDirty); const d = drift(m, { tree, script: a.script });
  return { state: d.length ? 'stale' : 'verified', drift: d, source_tree_sha256: tree };
}

export function quantumRate(manifest, project) {
  const q = manifest?.quantum?.value; return q && q.num > 0 ? q.den / q.num : project.physics_ticks_per_second;
}

const EFS_RULE = { wall_read: 'wall-clock read', process_always: 'process mode ALWAYS / WHEN_PAUSED', scene_timer: 'create_timer without process_always=false', tree_pause: 'the game pauses the tree' };

/** The efsLint options an adapter's declarations give: its rate, the time domain of a site, and its declared hold sites. */
export function efsOptions(manifest, project, repo = REPO_ROOT) {
  let ships = null; const shipped = (f) => { if (!ships) { try { ships = new Set(shippedGd(path.join(repo, project.path))); } catch { ships = { has: () => true }; } } return ships.has(f); };   // by the export's own filter: a folder of the name `tests` that ships is the game's, and an add-on ships (Step 30 review m6)
  // a documented exception of the time lint is one here too (Step 30): the adapter answers for the site, and says how (Popcorn: a root that runs while paused is put back, a hitch rule is told there was no hitch)
  const excepted = new Set((manifest?.time_exceptions ?? []).map((e) => `${e.where}|${EFS_RULE[e.rule] ?? e.rule}`));
  const holds = new Set((manifest?.frame_loop_inventory ?? []).filter((e) => (e.class === 'hold' || e.class === 'environment') && (e.hold_reasons ?? []).length).map((e) => e.where));
  return { rate: quantumRate(manifest, project), domainOf: (w) => domainOf(manifest, w), holdSite: (w) => holds.has(w), clockSeam: manifest?.clock_seam?.where ?? null,
    clockSwitch: manifest?.clock_seam?.switch ?? null, excepted: (site, rule) => excepted.has(`${site}|${rule}`), tooling: (f) => !shipped(f) };
}

// The adapter functions that answer reads (state.get, state.hash, events.*, entity.*, snapshot.take) and the
// clock queries; adapter helpers they call are checked with them.
const READ_FUNCS = new Set(['project', 'state_hash', 'events_since', 'event_window', 'entities', 'entity', 'entities_after', 'clock', 'hold', 'barrier', 'attached',
  'capabilities', 'snapshot', 'unsupported_snapshot_state', 'float_fingerprint']);
const MUTATORS = new Set(['append', 'append_array', 'erase', 'clear', 'push_back', 'push_front', 'pop_back', 'pop_front', 'pop_at', 'remove_at', 'insert', 'sort', 'sort_custom',
  'shuffle', 'fill', 'resize', 'reverse', 'merge', 'queue_free', 'free', 'add_child', 'remove_child', 'move_child', 'reparent', 'replace_by', 'set', 'set_indexed', 'set_meta',
  'remove_meta', 'set_deferred', 'call', 'callv', 'call_deferred', 'emit_signal', 'emit', 'connect', 'disconnect', 'play', 'stop', 'start', 'pause', 'seek', 'advance', 'restart',
  'hide', 'show', 'set_process', 'set_physics_process', 'set_process_input', 'set_process_unhandled_input', 'set_process_mode', 'move_and_slide', 'move_and_collide',
  'apply_impulse', 'apply_force', 'apply_central_impulse', 'translate', 'rotate', 'look_at', 'set_shader_parameter', 'set_physics_interpolation_mode', 'propagate_call',
  'propagate_notification', 'notification', 'set_script', 'kill', 'tween_property', 'set_text', 'create_tween']);
const GLOBAL_MUTATORS = /\b(Input\.(action_press|action_release|parse_input_event|warp_mouse|set_mouse_mode|flush_buffered_events|set_\w+)|Engine\.(set_\w+|remove_meta|register_\w+)|PhysicsServer[23]D\.\w*(set|create|free|add|remove|clear)\w*|AudioServer\.(set_\w+|add_bus\w*|remove_bus\w*|move_bus|lock)|ProjectSettings\.(set\w*|save\w*|clear)|RenderingServer\.\w*(set|create|free)\w*|DisplayServer\.(window_set\w*|mouse_set\w*|cursor_set\w*)|OS\.(delay_\w+|set_\w+|execute\w*|create_process|kill|shell_open|move_to_trash)|ResourceSaver\.save|FileAccess\.open|DirAccess\.\w+|ClassDB\.instantiate)\s*\(/;
const strip = (l) => stripComment(l).replace(/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/g, '""');
const CHAIN = String.raw`(?:\.\w+|\[[^\]]*\]|\.\w+\([^()]*\))*`;
// a reference chain: members, indexes and the navigation calls that return a node or a container of the game
// (a copy such as duplicate() or a value such as size() is not a reference)
const NAV = String.raw`(?:\.\w+|\[[^\]]*\]|\.(?:get_node|get_node_or_null|get_child|get_children|get_parent|get_tree|find_child|find_children|get_meta|get_owner|get_viewport|get_world_2d)\([^()]*\))*`;

// value-typed members: reading one gives a copy (Vector2, Color, Transform2D, String, numbers), never a
// reference to the game (Step 11 delta NEW-4: `var pos = game.player.position; pos.x = …` is not a write)
const VALUE_PROPS = new Set(['position', 'global_position', 'velocity', 'rotation', 'global_rotation', 'rotation_degrees', 'scale', 'global_scale', 'skew', 'size', 'modulate',
  'self_modulate', 'color', 'text', 'frame', 'frame_progress', 'transform', 'global_transform', 'offset', 'region_rect', 'z_index', 'visible', 'name', 'x', 'y']);
// engine container methods: a game function of the same name is not what a member's container calls (NEW-4)
const CONTAINER_METHODS = new Set(['size', 'is_empty', 'has', 'has_all', 'count', 'find', 'rfind', 'keys', 'values', 'get', 'front', 'back', 'duplicate', 'hash', 'slice', 'filter', 'map', 'any', 'all', 'min', 'max', 'begins_with', 'ends_with', 'length', 'contains']);

/** A function's lines with continuations (a trailing backslash) joined, comments and strings stripped. */
function codeOf(fn) {
  const out = [];
  for (const [n, l] of fn.lines) {
    const c = strip(l);
    if (out.length && out.at(-1).cont) { const prev = out.at(-1); prev.c = prev.c.replace(/\s*\\\s*$/, '') + c.trim(); prev.raw += ` ${l.trim()}`; prev.cont = /\\\s*$/.test(c); continue; }
    out.push({ n, c, raw: l, cont: /\\\s*$/.test(c) });
  }
  return out.map(({ n, c, raw }) => [n, c, raw]);
}
const esc = (x) => x.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/**
 * Lines in the adapter's read functions (and the adapter helpers they call, also by name through
 * `call`/`Callable`) that write to the game: an assignment through any reference to it (a member, a node
 * path, a loop variable, a lambda parameter, an alias of an alias, a ternary, `get(…)`, a helper that
 * returns one, a member the adapter cached from the game in any function), a mutating method, a call of a
 * game method the manifest does not declare a query (`seams[].query`), a global mutator (Input, Engine,
 * the servers, OS, files) or an unchecked reference (`instance_from_id`) (Step 11, T-OBS-READONLY; delta
 * H-3). A lint over the adapter's own code, not a guarantee: what an engine method does inside is not read.
 * The runtime test runs the game with and without a storm of reads and compares states, frames and wall state.
 */
export function readOnlyViolations(text, { gameFunctions = new Set(), querySeams = new Set() } = {}) {
  const fns = functions(text); const local = new Map(fns.map((f) => [f.name, f]));
  const members = new Set([...text.matchAll(/^var\s+([A-Za-z_]\w*)/gm)].map((m) => m[1]));
  const code = new Map(fns.map((f) => [f.name, codeOf(f)]));
  const params = (f) => (/\(([^)]*)\)/.exec(f.lines[0]?.[1] ?? '')?.[1] ?? '').split(',').map((x) => x.split(/[:=]/)[0].trim()).filter(Boolean);
  // references to the game reachable from a set of names (identifiers) and alias-returning helpers
  const pattern = (names, calls) => {
    const parts = [];
    if (names.size) parts.push(String.raw`\b(?:${[...names].map(esc).join('|')})\b`);
    if (calls.size) parts.push(String.raw`\b(?:${[...calls].map(esc).join('|')})\s*\([^()]*\)`);
    return parts.length ? `(?:${parts.join('|')})` : '(?!x)x';
  };
  const NAVG = String.raw`(?:\.\w+|\[[^\]]*\]|\.(?:get_node|get_node_or_null|get_child|get_children|get_parent|get_tree|find_child|find_children|get_meta|get_owner|get_viewport|get_world_2d|get)\([^()]*\))*`;
  const isCopy = (rhs) => { const last = /\.(\w+)\s*(?:as\s+\w+)?\s*$/.exec(rhs.replace(/\s+if\b[\s\S]*$/, '')); return (last && VALUE_PROPS.has(last[1])) || /\.duplicate\([^()]*\)\s*$/.test(rhs); };
  const aliasesIn = (lines, seed, calls) => {
    const aliases = new Set(seed);
    for (let pass = 0; pass < 5; pass++) {
      const P = pattern(aliases, calls);
      const pure = new RegExp(String.raw`=\s*(${P}${NAVG})\s*(?:as\s+\w+)?\s*(?:$|if\b)`);
      const tern = new RegExp(String.raw`\belse\s+(${P}${NAVG})\s*$`);
      for (const [, c] of lines) {
        const as = /^\s*(?:var\s+)?([A-Za-z_]\w*)\s*(?::[^=]*)?:?=(?!=)\s*(.*)$/.exec(c);
        if (as) { const m = pure.exec(c) ?? tern.exec(c); if (m && !isCopy(m[1])) aliases.add(as[1]); }
        const fr = new RegExp(String.raw`^\s*for\s+([A-Za-z_]\w*)\b[^:]*\bin\b.*${P}`).exec(c); if (fr) aliases.add(fr[1]);
        if (new RegExp(P).test(c)) for (const lm of c.matchAll(/\bfunc\s*\(\s*([A-Za-z_]\w*)/g)) aliases.add(lm[1]);
      }
    }
    return aliases;
  };
  // members the adapter caches from the game anywhere (attach included: its scene parameter is the game),
  // and helpers whose return value is a reference to it
  const globalNames = new Set(['game']); const aliasCalls = new Set();
  for (let pass = 0; pass < 4; pass++) {
    for (const f of fns) {
      const seed = new Set(globalNames); if (f.name === 'attach') params(f).slice(0, 1).forEach((x) => seed.add(x));
      const al = aliasesIn(code.get(f.name), seed, aliasCalls); const P = pattern(al, aliasCalls);
      for (const [, c] of code.get(f.name)) {
        const as = /^\s*(?:self\.)?([A-Za-z_]\w*)\s*=(?!=)\s*(.*)$/.exec(c);
        if (as && members.has(as[1]) && new RegExp(String.raw`^${P}${NAVG}\s*(?:as\s+\w+)?\s*$`).test(as[2].trim()) && !isCopy(as[2])) globalNames.add(as[1]);
        const rt = /^\s*return\s+(.*)$/.exec(c);
        if (rt && new RegExp(String.raw`^${P}${NAVG}\s*(?:as\s+\w+)?\s*$`).test(rt[1].trim()) && !isCopy(rt[1])) aliasCalls.add(f.name);
      }
    }
  }
  const todo = fns.filter((f) => READ_FUNCS.has(f.name)).map((f) => f.name); const seen = new Set();
  const out = [];
  while (todo.length) {
    const name = todo.pop(); if (seen.has(name)) continue; seen.add(name);
    const lines = code.get(name); if (!lines) continue;
    for (const [, c, raw] of lines) {
      for (const m of c.matchAll(/\b([A-Za-z_]\w*)\s*\(/g)) if (local.has(m[1]) && m[1] !== name && !READ_FUNCS.has(m[1])) todo.push(m[1]);
      // a helper reached by name: call("f"), call_deferred("f"), Callable(self, "f")
      for (const m of raw.matchAll(/\b(?:call|call_deferred|callv)\s*\(\s*["'](\w+)["']|Callable\s*\(\s*self\s*,\s*["'](\w+)["']/g)) { const f = m[1] ?? m[2]; if (local.has(f) && !READ_FUNCS.has(f)) todo.push(f); }
    }
    const aliases = aliasesIn(lines, globalNames, aliasCalls); const P = pattern(aliases, aliasCalls);
    const assign = new RegExp(String.raw`${P}${CHAIN}(?:\.\w+|\[[^\]]*\])\s*(?:[-+*/%]?=)(?!=)`);
    const calls = new RegExp(String.raw`${P}(${CHAIN})\.(\w+)\s*\(`, 'g');
    for (const [n, c, raw] of lines) {
      let why = null;
      if (assign.test(c)) why = 'assignment';
      else if (GLOBAL_MUTATORS.test(c)) why = 'global mutator';
      else if (/\binstance_from_id\s*\(/.test(c)) why = 'an unchecked reference (instance_from_id)';
      else for (const m of c.matchAll(calls)) {
        const method = m[2]; const chain = m[1];
        if (MUTATORS.has(method)) { why = `mutating method ${method}`; break; }
        // a container method on a member's value (game.events.size()) is the engine's, whatever the game names its functions
        const onMember = /\.\w+$/.test(chain) || /\[[^\]]*\]$/.test(chain);
        if (gameFunctions.has(method) && !querySeams.has(method) && !(onMember && CONTAINER_METHODS.has(method))) { why = `game method ${method} (not declared a query)`; break; }
      }
      if (why) out.push({ function: name, line: n, why, text: raw.trim().slice(0, 160) });
    }
  }
  return out.sort((x, y) => x.line - y.line);
}

/** What a projection may not declare (Step 11 review L-5, L-6): a redacted canonical field, a redacted wildcard. */
export function projectionProblems(proj) {
  const out = [];
  for (const f of proj?.fields ?? []) {
    if (f.redact && f.class === 'canonical') out.push({ path: f.path, problem: 'redacted and canonical' });
    if (f.redact && f.path.endsWith('.*')) out.push({ path: f.path, problem: 'a wildcard cannot be redacted: declare each private leaf' });
  }
  return out;
}

/**
 * The tick phase (Step 29, CLOCK_CONTRACT §6). The runner takes it from the adapter's capabilities(); the manifest is what
 * people and lints read, so both must say it. Under `idle` the next tick's inputs are delivered after the last _process: a key
 * event reaches its handler, a held key and a physics-step poll see it in its tick, but Input.is_action_just_pressed (or
 * _released) polled in _process does not (Godot stamps the press with the frame it was parsed in; measured, tests/unit/
 * motorio29). Such a game would lose every tap, so it is refused: an event handler or the physics step instead.
 * And the engine runs deferred calls, scene-tree timers and tweens after every node's _process, so after that boundary (measured,
 * review F10): what they do to the game is in no hash of the tick that asked for it, and a checkpoint loses it. Refused too, under
 * `idle` only: a game that needs one there wants its boundary somewhere this SDK does not have yet.
 */
export function tickPhaseProblems(manifest, adapterText, gameDir) {
  const out = []; const said = manifest.tick_phase ?? 'physics';
  const code = adapterText.split('\n').map(stripComment).join('\n');
  const has = /["']tick_phase["']\s*:/.test(code); const late = said === 'idle' || said === 'deferred'; const same = new RegExp(`["']tick_phase["']\\s*:[^,}]*["']${said}["']`).test(code);
  if (late && !same) out.push(`the manifest says tick_phase ${said}, the adapter's capabilities() does not`);
  if (!late && has) out.push(`the adapter's capabilities() gives a tick_phase, the manifest says ${said}`);
  if (!late) return out;
  // under `deferred` the boundary comes after the deferred calls of the frame: only scene timers and tweens run after it
  const AFTER = said === 'deferred' ? /\b(create_timer|create_tween)\s*\(/ : /\b(call_deferred|set_deferred|call_deferred_thread_group|create_timer|create_tween)\s*\(|\bCONNECT_DEFERRED\b/;
  // what runs after the boundary and may: named with its reason (Step 30, `after_boundary`), and none named that is not there
  const may = new Map((manifest.after_boundary ?? []).map((e) => [e.where, false]));
  for (const f of gdFiles(gameDir).filter((x) => !/^(tests|tools)\//.test(x))) {
    for (const fn of functions(fs.readFileSync(path.join(gameDir, f), 'utf8'))) {
      for (const [n, l] of fn.lines) { const c = stripComment(l); if (AFTER.test(c)) { if (may.has(`${f}:${fn.name}`)) may.set(`${f}:${fn.name}`, true); else out.push(`${f}:${n} ${fn.name} runs something after the tick's boundary: ${l.trim().slice(0, 100)}`); } }
      if (fn.name.split('.').at(-1) === '_physics_process') continue;
      for (const [n, l] of fn.lines) if (/\bis_action_just_(pressed|released)\s*\(/.test(stripComment(l))) out.push(`${f}:${n} ${fn.name} polls an edge outside the physics step: ${l.trim().slice(0, 100)}`);
    }
  }
  for (const [w, used] of may) if (!used) out.push(`after_boundary names ${w}, where nothing is deferred`);
  return out;
}

export function staticConformance(project, repo = REPO_ROOT) {
  const a = adapterPaths(project, repo); const gameDir = path.join(repo, project.path);
  if (!fs.existsSync(a.script) || !fs.existsSync(a.manifest)) throw new StudioError('E_UNSUPPORTED', `${project.id} has no adapter (expected ${path.relative(repo, a.script)})`);
  const manifestText = fs.readFileSync(a.manifest, 'utf8'); const m = JSON.parse(manifestText);
  const checks = [];
  const add = (id, ok, detail) => checks.push({ id, ok, detail });
  const sites = census(gameDir);
  const un = unclassified(sites, m.frame_loop_inventory ?? []);
  add('T-ADP-CENSUS every frame-loop site (callbacks, handlers, deferred targets, reached functions) is classified by the inventory', un.length === 0, { sites: sites.length, unclassified: un });
  const seams = new Set((m.seams ?? []).map((x) => x.symbol).filter(Boolean));
  const outside = adapterSymbols(a.script).filter((sym) => !seams.has(sym) && !ENGINE_API.has(sym));
  add('T-ADP-SYMBOLS the adapter touches only declared seams', outside.length === 0, { outside });
  const gameFunctions = new Set(); for (const f of gdFiles(gameDir)) for (const fn of functions(fs.readFileSync(path.join(gameDir, f), 'utf8'))) gameFunctions.add(fn.name.split('.').at(-1));
  const querySeams = new Set((m.seams ?? []).filter((x) => x.query).map((x) => x.symbol));
  const ro = readOnlyViolations(fs.readFileSync(a.script, 'utf8'), { gameFunctions, querySeams });
  add('T-OBS-READONLY the adapter\'s read functions change nothing on the game (Step 11: no mutation through read endpoints)', ro.length === 0, { violations: ro });
  if (m.projection) {
    add('T-OBS-PROJECTION redacted fields are leaves and never canonical (a private value cannot be part of the state hash; a wildcard cannot be masked)', projectionProblems(m.projection).length === 0, { problems: projectionProblems(m.projection) });
  }
  // what is kept outside the scene is in no checkpoint of the scene: each is answered for, and none is answered for that is not there (Step 31's review, C3)
  const kept = outsideState(gameDir); const said = (m.persistence?.outside ?? []).flatMap((r) => r.names.map((name) => ({ in: r.in, name }))); const key = (x) => `${x.in}:${x.name}`; const has = new Set(said.map(key)); const there = new Set(kept.map(key));
  const open = kept.map(key).filter((k) => !has.has(k)); const gone = [...has].filter((k) => !there.has(k));
  // carried means that the adapter does it: it names the node, or whose variable it is and the variable, as one is reached (.name, "name"): a word somewhere in its text is not that
  const code = fs.readFileSync(a.script, 'utf8').split('\n').map((l) => stripComment(l)).join('\n'); const whose = (f) => { const c = fs.existsSync(path.join(gameDir, f)) ? /^class_name\s+(\w+)/m.exec(fs.readFileSync(path.join(gameDir, f), 'utf8'))?.[1] : null; return code.includes(f) || (c && new RegExp(`\\b${c}\\b`).test(code)); };
  const unnamed = (m.persistence?.outside ?? []).filter((r) => r.how === 'carried').flatMap((r) => r.names.filter((n) => !(r.in === 'autoload' ? code.includes(`/root/${n}`) : whose(r.in) && new RegExp(`\\.${n}\\b|"${n}"`).test(code))).map((n) => `${r.in}:${n}`));
  const notInScene = (m.persistence?.outside ?? []).filter((r) => r.how === 'scene' && !(r.in !== 'autoload' && fs.existsSync(path.join(gameDir, r.in)) && madeInPlay(gameDir, r.in) && kept.some((k) => k.in === r.in && k.resource) && r.names.every((n) => kept.some((k) => k.in === r.in && k.name === n && k.resource)) && /\bcarry\b/i.test(code))).map((r) => r.in);
  add('T-ADP-OUTSIDE every autoload, static variable and variable of a Resource script is answered for (persistence.outside): a checkpoint of the scene does not see them', open.length === 0 && gone.length === 0 && unnamed.length === 0 && notInScene.length === 0, { found: kept.length, unanswered: open, not_there: gone, carried_by_nobody: unnamed, ...(notInScene.length ? { not_of_the_scene: notInScene } : {}) });
  // what the data commands are told to read, to write and to ask is there (Step 36): a script that the game renamed is missed here and not at the first question
  if (m.content) {
    const c = m.content; const isFile = (d, f) => fs.existsSync(path.join(d, f)) && fs.statSync(path.join(d, f)).isFile(); const lost = [];
    for (const f of Object.values(c.files ?? {})) if (!isFile(gameDir, f)) lost.push(`${project.path}/${f}`); else try { JSON.parse(fs.readFileSync(path.join(gameDir, f), 'utf8')); } catch (e) { lost.push(`${project.path}/${f}: ${e.message}`); }
    for (const f of [c.schema, c.migrations, c.check?.script].filter(Boolean)) if (!isFile(a.dir, f)) lost.push(`the adapter's ${f}`);
    for (const f of c.check?.needs ?? []) if (!isFile(gameDir, f)) lost.push(`${project.path}/${f}`);
    for (const [n, x] of Object.entries(c.code ?? {})) if (x.script ? !isFile(gameDir, x.script) : !fs.existsSync(path.join(gameDir, x.folder)) || !Object.keys(codeScripts(gameDir, { [n]: x })).length) lost.push(`${project.path}/${x.script ?? `${x.folder} (no script with a constant)`}`);
    codeScripts(gameDir, c.code, Object.keys(c.files ?? {}), lost);
    add('T-ADP-DATA the data files, the schema, the judge and the scripts that content names are there', lost.length === 0, { missing: lost });
  }
  const names = namesCheck(gameDir);
  add('T-ADP-NAMES no GamoStudioRunner class and no res://studio/ in the game', names.length === 0, { names });
  // the player's own folder, which nothing may touch: named wrongly, every check that it was left alone looks at a folder that is not there (Step 30 review m5)
  const own = project.kind === 'studio' ? [] : userDirsOf(readProject(gameDir)); const left = own.filter((d) => !(m.user_dirs ?? []).includes(d));
  add('T-ADP-USERDIR the player\'s folder the manifest names is the one the game has', left.length === 0, { user_dirs: m.user_dirs ?? [], missing: left });
  // every declared hold reason is raised or ended at an inventoried hold/environment site, and every
  // reason a site names is declared (the first version passed any list once one site existed; review H-2)
  const declared = new Set(m.hold_reasons ?? []);
  const named = new Set((m.frame_loop_inventory ?? []).filter((e) => e.class === 'hold' || e.class === 'environment').flatMap((e) => e.hold_reasons ?? []));
  const missing = [...declared].filter((r) => !named.has(r)); const undeclared = [...named].filter((r) => !declared.has(r));
  add('hold reasons: each declared reason has an inventory site, and each site\'s reason is declared', missing.length === 0 && undeclared.length === 0, { hold_reasons: [...declared], without_site: missing, undeclared });
  const tp = tickPhaseProblems(m, fs.readFileSync(a.script, 'utf8'), gameDir);
  add('T-TICK-PHASE the manifest and the adapter say the same tick phase, and a game whose tick ends with _process polls no edge there and runs nothing after it', tp.length === 0, { tick_phase: m.tick_phase ?? 'physics', problems: tp });
  if ((m.modes ?? []).some((x) => x === 'engine-fixed-step' || x === 'step')) {
    const lint = efsLint(gameDir, efsOptions(m, project, repo));
    add('T-EFS-LINT the game is eligible for engine-fixed-step', lint.length === 0, { findings: lint });
  }
  const tl = timeLint(gameDir, m);
  add('T-CLK-LINT every time site is declared in a time domain (or a documented exception)', tl.ok, { sites: tl.sites, counts: tl.counts, problems: tl.problems, unused_exceptions: tl.unused_exceptions });
  return { project: project.id, manifest: path.relative(repo, a.manifest), manifest_sha256: crypto.createHash('sha256').update(manifestText).digest('hex'),
    verified_source_tree_sha256: m.verified_source_tree_sha256 ?? null, checks, ok: checks.every((c) => c.ok) };
}

/**
 * The commit a verified game tree came from: the last commit that changed the game's folder at the commit conform ran on (the
 * session's source). Not the repository's HEAD (Step 28 part-1 review F9: HEAD was a commit on a local branch, which a fresh
 * clone of main cannot resolve; the game's last commit is the same on a branch that only changed Studio, and is what a
 * cherry-pick of the game's change re-creates). The tree hash, not this commit, is what sessions key on.
 */
export function gameCommitAt(repo, commit, gamePath) {
  const r = spawnSync('git', ['-C', repo, 'log', '-1', '--format=%H', commit, '--', gamePath], { encoding: 'utf8' });
  const c = r.status === 0 ? r.stdout.trim() : '';
  return /^[0-9a-f]{40}$/.test(c) ? c : commit;
}
