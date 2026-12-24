// The beginning of an adapter for a game that exists already (Step 31, `game.scaffold`; doc/10-game-integration.md): what can be read from
// the game's files is read, and what only a reader of the game can answer is left open and listed. It never answers for them: the manifest
// it writes claims real time and nothing else, and adapter.conformance goes on failing by name until every function has been classified.
import fs from 'node:fs';
import path from 'node:path';
import { census, efsLint, gdFiles, outsideState } from './gdscan.mjs';
import { timeSites } from './timelint.mjs';
import { readIni, readProject } from './godotproject.mjs';
import { TEMPLATE_DIR, fill } from './template.mjs';

const group = (rows, key) => rows.reduce((m, r) => { const k = key(r); (m.get(k) ?? m.set(k, []).get(k)).push(r); return m; }, new Map());
const cell = (s) => String(s).replace(/\|/g, '\\|');

/** What the game's files say, in the order an adapter asks for it. Nothing here is a judgement. */
export function survey(project, repo) {
  const dir = path.join(repo, project.path); const p = readProject(dir); const by = group(census(dir), (s) => s.where);
  const sites = [...by].map(([where, xs]) => ({ where, line: Math.min(...xs.map((x) => x.line)), kinds: [...new Set(xs.map((x) => x.kind))].sort() })).sort((a, b) => (a.where < b.where ? -1 : 1));
  const text = gdFiles(dir).filter((f) => !/^(tests?|tools|addons)\//.test(f)).map((f) => [f, fs.readFileSync(path.join(dir, f), 'utf8')]);
  const raw = text.some(([, t]) => /\bis\s+InputEvent(Key|MouseButton|ScreenTouch|MouseMotion|ScreenDrag)\b/.test(t));
  const find = (re) => text.flatMap(([f, t]) => t.split('\n').flatMap((l, i) => (!/^\s*#/.test(l) && re.test(l) ? [{ file: f, line: i + 1, text: l.trim().slice(0, 140) }] : [])));
  return { project: p, outside: outsideState(dir), sites, time: timeSites(dir).filter((s) => s.scope !== 'tooling'), efs: efsLint(dir, { rate: p.physics_ticks_per_second }).filter((f) => !/^(tests?|tools|addons)\//.test(f.where)),
    actions: Object.keys(readIni(path.join(dir, 'project.godot'))?.input ?? {}).sort(), files: [...new Set(text.flatMap(([, t]) => [...t.matchAll(/user:\/\/[A-Za-z0-9_.\-/%]+/g)].map((m) => m[0])))].sort(),
    luck: find(/\b(randomize|randi|randf|randi_range|randf_range|randfn|pick_random|shuffle)\s*\(|RandomNumberGenerator\.new\(/), raw, rules_in: ['_physics_process', '_process'].filter((n) => sites.some((s) => s.where.split(':')[1].split('.').at(-1) === n && s.kinds.includes('callback'))) };
}

function page(project, s, sdk) {
  const some = (xs, f, none) => (xs.length ? xs.map(f).join('\n') : none);
  return `# ${s.project.name}: what its adapter still needs

Written by \`gstudio game.scaffold\` (SDK ${sdk}) from the files of \`${project.path}/\`. Sections 1 to 6 are questions: the lists were read by a scanner,
the answers have to be given by somebody who has read the game. Delete this page when \`gstudio adapter.conformance --project ${project.id}\` passes.
The way eight games went before: \`gamo-studio/sdk/README.md\` ("Which shape is the game?") and \`gamo-studio/architecture/ADOPTION.md\`.

## 1. Where is a tick?

Frame callbacks: ${s.rules_in.length ? s.rules_in.map((x) => `\`${x}\``).join(' and ') : 'none'}. The project's physics rate is ${s.project.physics_ticks_per_second} Hz.
Decide where the rules run and declare \`tick_phase\` and \`quantum\`; make \`clock()\` return the game's own count.

## 2. What stops the game's clock?

A menu or a panel that stops the rules is a hold: \`hold()\` names it, and so do \`hold_reasons\` and the inventory. A menu under which frames still run is not.
${some(s.efs.filter((f) => f.rule !== 'wall-clock read'), (f) => `- \`${f.where}\` ${f.rule}: \`${cell(f.line)}\``, 'The scanner found nothing that stands in the way of a fixed step.')}

## 3. What reads another clock?

Each place goes into \`clock_domains\` with its domain (\`architecture/TIME_DOMAINS.md\`).
${some(s.time, (t) => `- \`${t.where}\` line ${t.line}, ${t.rule}: \`${cell(t.text)}\``, 'Nothing: no wall clock, timer, tween or particle was found.')}

## 4. Where does luck come from?

A global generator has to be pinned to the tick (\`before_inputs\`, \`before_tick\`); a seeded one of the game's own belongs in the state.
${some(s.luck, (l) => `- \`${l.file}:${l.line}\` \`${cell(l.text)}\``, 'No generator was found.')}

## 5. What does a player do, and what is kept?

- Actions of the input map: ${s.actions.map((a) => `\`${a}\``).join(', ') || 'none; look for `InputEvent` in the scripts'}. Each thing a player can do becomes a command that calls what the hand calls.${s.raw ? '\n- The game asks for keys, buttons or touches themselves (`is InputEventKey` and the like): play it with `input.gesture`; `input.send` sends actions, which such code does not see.' : ''}
- Files of the player's: ${s.files.map((f) => `\`${f}\``).join(', ') || 'none'}. They go into \`persistence\`; Studio never writes them.
- Outside the scene, where a checkpoint of the scene does not see it: ${s.outside.map((o) => `\`${o.in === 'autoload' ? `autoload ${o.name}` : `${o.in}:${o.name}`}\``).join(', ') || 'nothing: no autoload, no static variable'}. Each goes into \`persistence.outside\` with how it is answered for (\`architecture/ADAPTER_CONTRACT.md\` §7).

## 6. What is each function?

Every row goes into \`frame_loop_inventory\` with one class (rule, hold, presentation, wall-guard, environment, io) and a note that says why.
Until then conformance names them. ${s.sites.length} functions:

| Function | Line | Found as |
|---|---|---|
${s.sites.map((x) => `| \`${x.where}\` | ${x.line} | ${x.kinds.join(', ')} |`).join('\n')}

## 7. Then

1. \`gstudio adapter.conformance --project ${project.id}\` until it passes; commit; \`gstudio adapter.conform\` sees it live.
2. A scenario that plays the first minutes with a player's inputs, a time-equivalence matrix over it, both planted faults caught.
3. A checkpoint (\`ctx["carry"]\`), compared by its state and by its picture with the run that went on; what it does not carry it asks about (\`carry.look\`). Then a random hand:
   \`node gamo-studio/tools/acceptance/random-hand.mjs ${project.id} 1,2,3\` ends where the straight run did from wherever it was saved.
4. \`gstudio game.doctor --game ${project.id}\` for what is still missing.
`;
}

/** The files of the scaffold: [{path, bytes}], nothing written. */
export function planScaffold(project, repo, sdk) {
  const s = survey(project, repo); const at = `gamo-studio/adapters/${project.id}`; const name = s.project.name ?? project.id; const none = (reason) => ({ level: 'unsupported', reason });
  const manifest = { schema: 'gamo-studio.adapter/1', game: project.id, adapter_version: '0.1.0', sdk_range: `^${sdk}`, verified_game_commit: '0'.repeat(40), quantum: { unit: 'dt', value: { num: 1, den: s.project.physics_ticks_per_second }, rate_hz: s.project.physics_ticks_per_second },
    modes: ['realtime'], speeds: ['1'], speeds_by_runtime: { 'native-headless': [], 'native-rendered': [], web: [] },
    capabilities: { engine_fixed_step: none('nobody has said yet where a tick of this game is (SCAFFOLD.md §1)'), exact_step: none('the adapter-stepped exact mode is not built (CLOCK_CONTRACT §7)'), time_scale: none('Studio never scales time'), snapshot: none('nobody has said yet what this game\'s state is (SCAFFOLD.md §7)') },
    clock_domains: [], commands: [], seams: ['get_property_list', 'get'].map((symbol) => ({ file: (s.project.main_scene ?? '').replace('res://', ''), symbol, purpose: 'every variable of the main scene by its name, until the ones that matter have been named', query: true })), hold_reasons: [], user_dirs: [s.project.custom_user_dir ? `~/.local/share/${s.project.custom_user_dir}` : `~/.local/share/godot/app_userdata/${name.replace(/[:*?"<>|/\\]/g, '')}`], frame_loop_inventory: [],
    projection: { version: '1.0.0', fields: [{ path: 'vars', type: 'object', class: 'diagnostic' }], entities: [] } };
  const script = fill(fs.readFileSync(path.join(TEMPLATE_DIR, 'scaffold', 'adapter.gd.tmpl'), 'utf8'), { name }, 'adapter.gd');
  return { survey: s, files: [{ path: `${at}/SCAFFOLD.md`, bytes: Buffer.from(page(project, s, sdk)) }, { path: `${at}/adapter.gd`, bytes: Buffer.from(script) }, { path: `${at}/studio.json`, bytes: Buffer.from(`${JSON.stringify(manifest, null, 2)}\n`) }] };
}
