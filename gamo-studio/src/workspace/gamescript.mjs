// A script of an adapter run beside a few files of its game, in a project that holds nothing else (Step 36, CONTENT.md §4a): no
// import, no scene, no autoload, 0.2 s. It is how a game judges its own numbers (content.validate, plan, apply hand it the proposed
// bytes, not the ones on disk) and how the numbers that a game keeps in code are read. It prints one line, `STUDIO_CHECK {json}`.
import fs from 'node:fs';
import path from 'node:path';
import { runProcess, gameEnv } from '../core/proc.mjs';
import { StudioError } from '../core/errors.mjs';

/** A file of the game named by the adapter: a real one, inside the game (no link leads out). */
function own(gameDir, rel) {
  const abs = path.resolve(gameDir, rel); const real = fs.existsSync(abs) ? fs.realpathSync(abs) : null;
  if (!real) throw new StudioError('E_RUNTIME', `the game has no ${rel}, which its adapter's data script needs`, { file: rel });
  if (!real.startsWith(fs.realpathSync(gameDir) + path.sep)) throw new StudioError('E_PATH', `${rel} leaves the game folder`);
  return real;
}

const CLASS = /^\s*(?:@\w+\s+)*class_name\s+(\w+)/m;
/** The scripts of a game that `script` cannot be read without: the classes it names and the scripts it preloads or extends, and theirs. */
export function scriptsOf(gameDir, script) {
  const classes = new Map(); const texts = new Map();
  const walk = (rel) => { for (const e of fs.readdirSync(path.join(gameDir, rel), { withFileTypes: true })) { const r = rel ? `${rel}/${e.name}` : e.name;
    if (e.isDirectory()) { if (!e.name.startsWith('.') && !fs.existsSync(path.join(gameDir, r, 'project.godot'))) walk(r); }
    else if (e.isFile() && e.name.endsWith('.gd')) { const t = fs.readFileSync(path.join(gameDir, r), 'utf8'); texts.set(r, t); const c = CLASS.exec(t)?.[1]; if (c) classes.set(c, r); } } };
  walk(''); const out = []; const open = [script];
  while (open.length) {
    const r = open.pop(); if (out.includes(r)) continue; if (!texts.has(r)) throw new StudioError('E_CHECK_FAILED', `the game has no script ${r}`, { file: r }); out.push(r);
    const code = texts.get(r).replace(/"(?:[^"\\]|\\.)*"|#.*/g, (m) => (/^"res:\/\/.*\.gd"$/.test(m) ? m : m[0] === '#' ? '' : '""'));
    for (const m of code.matchAll(/"res:\/\/([^"]+\.gd)"/g)) if (texts.has(m[1])) open.push(m[1]);
    for (const w of new Set(code.match(/\b[A-Z]\w*\b/g) ?? [])) if (classes.has(w)) open.push(classes.get(w));
  }
  return out;
}
// a constant that is a value and not another script or a picture, or a static variable that is no private one
const HOLDS = /^\s*(?:const\s+\w+[^=\n]*=(?!\s*(?:pre)?load\()|static\s+var\s+[A-Za-z])/m;
/** `content.code` made whole: {name: {script}}, a `folder` being every script under it that has a constant, named by its file (and its folder where two are alike, or a data file has the name). `left` gathers those that no name of 32 characters tells apart. */
export function codeScripts(gameDir, decl, data = [], left = []) {
  const out = {};
  for (const [name, c] of Object.entries(decl ?? {})) {
    if (c.script) { out[name] = { script: c.script }; continue; }
    const found = [];
    const walk = (rel) => { for (const e of fs.readdirSync(path.join(gameDir, rel), { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : 1))) { const r = `${rel}/${e.name}`; if (e.isDirectory()) { if (!fs.existsSync(path.join(gameDir, r, 'project.godot'))) walk(r); } else if (e.isFile() && e.name.endsWith('.gd') && HOLDS.test(fs.readFileSync(path.join(gameDir, r), 'utf8'))) found.push(r); } };
    // a folder that the game has renamed holds nothing: conformance names it (T-ADP-DATA), and what is read elsewhere is read all the same
    if (fs.existsSync(path.join(gameDir, c.folder))) walk(c.folder);
    for (const r of found) { const b = path.basename(r, '.gd').toLowerCase(); const n = data.includes(b) || out[b] || found.some((x) => x !== r && path.basename(x, '.gd').toLowerCase() === b) ? `${path.basename(path.dirname(r)).toLowerCase()}-${b}` : b; if (/^[a-z0-9_-]{1,32}$/.test(n) && !out[n]) out[n] = { script: r }; else left.push(r); }
  }
  return out;
}
/** A script as it is copied here: a picture, a sound or a scene it preloads is not here and is no number, so `null` stands for it. */
const withoutAssets = (text) => text.replace(/\bpreload\(\s*"res:\/\/[^"]+\.(?!gd")\w+"\s*\)/g, 'null');

/**
 * Run `script` (an absolute path) with `needs` (files of the game) and `files` ({rel: bytes}, which win over the game's own).
 * Returns {answer, wall_ms}. A script error is E_CHECK_FAILED with the engine's words (a loader that dies on a proposed file has judged
 * it); that it could not be asked at all is E_RUNTIME, and judges nothing.
 */
export async function runBeside({ gameDir, home, script, needs = [], files = {}, args = [], numbersOnly = false, timeoutMs = 15000 }) {
  const root = path.join(home, 'content', 'small'); fs.mkdirSync(root, { recursive: true }); const dir = fs.mkdtempSync(path.join(root, 'p-'));
  try {
    const p = path.join(dir, 'project'); const env = {}; fs.mkdirSync(path.join(p, '.godot'), { recursive: true });
    for (const k of ['home', 'data', 'config', 'cache']) { env[k] = path.join(dir, k); fs.mkdirSync(env[k]); }
    const put = (rel, bytes) => { const f = path.resolve(p, rel); if (!f.startsWith(p + path.sep)) throw new StudioError('E_PATH', `${rel} leaves the project`); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, bytes); };
    for (const rel of needs) if (!Object.hasOwn(files, rel)) put(rel, numbersOnly ? withoutAssets(fs.readFileSync(own(gameDir, rel), 'utf8')) : fs.readFileSync(own(gameDir, rel)));
    for (const [rel, bytes] of Object.entries(files)) put(rel, bytes);
    put('project.godot', 'config_version=5\n\n[application]\n\nconfig/name="GAMO Studio data script"\n');
    put('studio_check.gd', fs.readFileSync(script));
    // the engine learns a script's class_name from the list that an import writes: written here, since nothing is imported
    const classes = needs.filter((n) => n.endsWith('.gd')).map((n) => ({ n, text: fs.readFileSync(path.join(p, n), 'utf8') })).map(({ n, text }) => ({ n, name: CLASS.exec(text)?.[1], base: /^\s*(?:class_name\s+\w+\s+)?extends\s+(\w+)/m.exec(text)?.[1] ?? 'RefCounted' })).filter((c) => c.name);
    put('.godot/global_script_class_cache.cfg', `list=[${classes.map((c) => `{"base": &"${c.base}", "class": &"${c.name}", "icon": "", "is_abstract": false, "is_tool": false, "language": &"GDScript", "path": "res://${c.n}"}`).join(', ')}]\n`);
    const log = path.join(dir, 'log');
    const r = await runProcess(process.env.GODOT || 'godot', ['--headless', '--path', p, '--script', 'res://studio_check.gd', '--quit-after', '2', ...(args.length ? ['--', ...args] : [])], { env: gameEnv({ env }), stdoutFile: log, timeoutMs });
    const text = fs.existsSync(log) ? fs.readFileSync(log, 'utf8') : ''; const line = text.split('\n').find((l) => l.startsWith('STUDIO_CHECK '));
    // where a picture is `null`, the engine's compiler grumbles at what is asked of it (ERROR: Parameter "method" is null): that is no script error
    const error = text.split('\n').find((l) => (numbersOnly ? /SCRIPT ERROR|Failed to load script/ : /SCRIPT ERROR|^\s*ERROR:/).test(l))?.trim() ?? null;
    // that nothing was judged is no judgement: an engine that cannot start or was stopped, a script that does not end, an answer that is none
    const unasked = (why) => new StudioError('E_RUNTIME', `the game's code could not be asked: ${why}`, { log: text.slice(-2000) });
    if (r.timedOut) throw unasked(`it did not end in ${timeoutMs / 1000} s`); if (r.code === null) throw unasked(r.error ? `the engine did not start (${r.error})` : `the engine was stopped (${r.signal ?? 'a signal'})`);
    if (error) throw new StudioError('E_CHECK_FAILED', `the game's own code fails on this data: ${error}`, { engine_error: error, log: text.slice(-2000) });
    if (!line) throw unasked(`it ended (exit ${r.code}) and said nothing`); if (text.split('\n').filter((l) => l.startsWith('STUDIO_CHECK ')).length > 1) throw unasked('it gave more than one answer');
    let answer; try { answer = JSON.parse(line.slice('STUDIO_CHECK '.length)); } catch (e) { throw unasked(`its answer is not JSON (${e.message})`); }
    return { answer, wall_ms: Math.round(r.wallMs) };
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
}
