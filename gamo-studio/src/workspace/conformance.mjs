// Adapter conformance, static part (ADAPTER_CONTRACT §4–§6; Steps 07–08): census vs inventory, seams,
// names, hold reasons, engine-fixed-step eligibility, the time-domain lint. The live part runs
// through commands (adapter.conform).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../core/errors.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../core/paths.mjs';
import { census, unclassified, efsLint, adapterSymbols, namesCheck, ENGINE_API, functions, gdFiles } from './gdscan.mjs';
import { stripComment } from './timepatterns.mjs';
import { timeLint, domainOf } from './timelint.mjs';

export function adapterPaths(project, repo = REPO_ROOT) {
  const dir = project.kind === 'studio' ? path.join(repo, path.dirname(project.path), 'adapter') : path.join(repo === REPO_ROOT ? STUDIO_ROOT : path.join(repo, 'gamo-studio'), 'adapters', project.id);
  return { dir, script: path.join(dir, 'adapter.gd'), manifest: path.join(dir, 'studio.json') };
}

/** The rate Studio launches engine-fixed-step with: the adapter's quantum (CLOCK §6), else the project setting. */
export function quantumRate(manifest, project) {
  const q = manifest?.quantum?.value; return q && q.num > 0 ? q.den / q.num : project.physics_ticks_per_second;
}

/** The efsLint options an adapter's declarations give: its rate, the time domain of a site, and its declared hold sites. */
export function efsOptions(manifest, project) {
  const holds = new Set((manifest?.frame_loop_inventory ?? []).filter((e) => (e.class === 'hold' || e.class === 'environment') && (e.hold_reasons ?? []).length).map((e) => e.where));
  return { rate: quantumRate(manifest, project), domainOf: (w) => domainOf(manifest, w), holdSite: (w) => holds.has(w) };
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
  'propagate_notification', 'notification', 'set_script', 'kill', 'tween_property', 'set_text']);
const GLOBAL_MUTATORS = /\b(Input\.(action_press|action_release|parse_input_event|warp_mouse|set_mouse_mode|flush_buffered_events|set_\w+)|Engine\.(set_\w+|remove_meta|register_\w+)|PhysicsServer[23]D\.\w*(set|create|free|add|remove|clear)\w*|AudioServer\.(set_\w+|add_bus\w*|remove_bus\w*|move_bus|lock)|ProjectSettings\.(set\w*|save\w*|clear)|RenderingServer\.\w*(set|create|free)\w*|DisplayServer\.(window_set\w*|mouse_set\w*|cursor_set\w*)|OS\.(delay_\w+|set_\w+|execute\w*|create_process|kill|shell_open|move_to_trash)|ResourceSaver\.save|FileAccess\.open|DirAccess\.\w+|ClassDB\.instantiate)\s*\(/;
const strip = (l) => stripComment(l).replace(/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/g, '""');
const CHAIN = String.raw`(?:\.\w+|\[[^\]]*\]|\.\w+\([^()]*\))*`;
// a reference chain: members, indexes and the navigation calls that return a node or a container of the game
// (a copy such as duplicate() or a value such as size() is not a reference)
const NAV = String.raw`(?:\.\w+|\[[^\]]*\]|\.(?:get_node|get_node_or_null|get_child|get_children|get_parent|get_tree|find_child|find_children|get_meta|get_owner|get_viewport|get_world_2d)\([^()]*\))*`;

/**
 * Lines in the adapter's read functions (and the adapter helpers they call) that write to the game: an
 * assignment through any reference to it (a member, a node path, a loop variable, a lambda parameter, an
 * alias of an alias), a mutating method, a call of a game method the manifest does not declare a query
 * (`seams[].query`), or a global mutator (Input, Engine, the servers, OS, files) (Step 11, T-OBS-READONLY).
 * A lint over the adapter's own code, not a guarantee: what an engine method does inside is not read. The
 * runtime test runs the game with and without a storm of reads and compares states and frames.
 */
export function readOnlyViolations(text, { gameFunctions = new Set(), querySeams = new Set() } = {}) {
  const fns = functions(text); const local = new Map(fns.map((f) => [f.name, f]));
  const todo = fns.filter((f) => READ_FUNCS.has(f.name)).map((f) => f.name); const seen = new Set();
  const out = [];
  while (todo.length) {
    const name = todo.pop(); if (seen.has(name)) continue; seen.add(name);
    const fn = local.get(name); if (!fn) continue;
    const code = fn.lines.map(([n, l]) => [n, strip(l), l]);
    for (const [, c] of code) for (const m of c.matchAll(/\b([A-Za-z_]\w*)\s*\(/g)) if (local.has(m[1]) && m[1] !== name && !READ_FUNCS.has(m[1])) todo.push(m[1]);
    const aliases = new Set(['game']);
    for (let pass = 0; pass < 4; pass++) {
      const A = [...aliases].join('|');
      const pure = new RegExp(String.raw`=\s*(?:${A})\b${NAV}\s*(?:as\s+\w+)?\s*$`);
      for (const [, c] of code) {
        const as = /^\s*(?:var\s+)?([A-Za-z_]\w*)\s*(?::[^=]*)?:?=(?!=)/.exec(c); if (as && pure.test(c)) aliases.add(as[1]);
        const fr = new RegExp(String.raw`^\s*for\s+([A-Za-z_]\w*)\b[^:]*\bin\b.*\b(?:${A})\b`).exec(c); if (fr) aliases.add(fr[1]);
        if (new RegExp(String.raw`\b(?:${A})\b`).test(c)) for (const lm of c.matchAll(/\bfunc\s*\(\s*([A-Za-z_]\w*)/g)) aliases.add(lm[1]);
      }
    }
    const A = [...aliases].join('|');
    const assign = new RegExp(String.raw`\b(?:${A})\b${CHAIN}(?:\.\w+|\[[^\]]*\])\s*(?:[-+*/%]?=)(?!=)`);
    const calls = new RegExp(String.raw`\b(?:${A})\b${CHAIN}\.(\w+)\s*\(`, 'g');
    for (const [n, c, raw] of code) {
      let why = null;
      if (assign.test(c)) why = 'assignment';
      else if (GLOBAL_MUTATORS.test(c)) why = 'global mutator';
      else for (const m of c.matchAll(calls)) {
        if (MUTATORS.has(m[1])) { why = `mutating method ${m[1]}`; break; }
        if (gameFunctions.has(m[1]) && !querySeams.has(m[1])) { why = `game method ${m[1]} (not declared a query)`; break; }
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
  const names = namesCheck(gameDir);
  add('T-ADP-NAMES no GamoStudioRunner class and no res://studio/ in the game', names.length === 0, { names });
  // every declared hold reason is raised or ended at an inventoried hold/environment site, and every
  // reason a site names is declared (the first version passed any list once one site existed; review H-2)
  const declared = new Set(m.hold_reasons ?? []);
  const named = new Set((m.frame_loop_inventory ?? []).filter((e) => e.class === 'hold' || e.class === 'environment').flatMap((e) => e.hold_reasons ?? []));
  const missing = [...declared].filter((r) => !named.has(r)); const undeclared = [...named].filter((r) => !declared.has(r));
  add('hold reasons: each declared reason has an inventory site, and each site\'s reason is declared', missing.length === 0 && undeclared.length === 0, { hold_reasons: [...declared], without_site: missing, undeclared });
  if ((m.modes ?? []).some((x) => x === 'engine-fixed-step' || x === 'step')) {
    const lint = efsLint(gameDir, efsOptions(m, project));
    add('T-EFS-LINT the game is eligible for engine-fixed-step', lint.length === 0, { findings: lint });
  }
  const tl = timeLint(gameDir, m);
  add('T-CLK-LINT every time site is declared in a time domain (or a documented exception)', tl.ok, { sites: tl.sites, counts: tl.counts, problems: tl.problems, unused_exceptions: tl.unused_exceptions });
  return { project: project.id, manifest: path.relative(repo, a.manifest), manifest_sha256: crypto.createHash('sha256').update(manifestText).digest('hex'),
    verified_source_tree_sha256: m.verified_source_tree_sha256 ?? null, checks, ok: checks.every((c) => c.ok) };
}
