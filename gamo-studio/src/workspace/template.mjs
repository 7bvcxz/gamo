// The new-game template (Step 31, doc/15-new-game.md): what `game.init` writes, planned before anything is written.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../core/errors.mjs';
import { STUDIO_ROOT } from '../core/paths.mjs';

export const TEMPLATE_DIR = path.join(STUDIO_ROOT, 'templates');
export const templateInfo = () => JSON.parse(fs.readFileSync(path.join(TEMPLATE_DIR, 'template.json'), 'utf8'));
const files = (dir, rel = '') => fs.readdirSync(path.join(dir, rel), { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : 1)).flatMap((e) => (e.isDirectory() ? files(dir, path.posix.join(rel, e.name)) : [path.posix.join(rel, e.name)]));
const jsonText = (s) => JSON.stringify(s).slice(1, -1);

/** The text of a template file with its names filled in. A value goes into JSON as JSON text and into anything else as it is. */
export function fill(text, values, file = '') {
  const json = /\.(json|godot|cfg|tscn)(\.tmpl)?$/.test(file);
  return text.replace(/\{\{([a-z_]+)\}\}/g, (all, k) => { if (!(k in values)) throw new StudioError('E_CHECK_FAILED', `the template asks for {{${k}}}, which nothing gives (${file})`); return json ? jsonText(String(values[k])) : String(values[k]); });
}

/**
 * Every file of a new game: [{path (from the repository's root), bytes}], in order. Nothing is written.
 * `values`: id, name, blurb, sdk_version. The game's own files go to <id>/, the adapter to gamo-studio/adapters/<id>/.
 */
export function planGame(values, dir = TEMPLATE_DIR) {
  const v = { template_version: templateInfo().version, ...values }; const out = [];
  for (const [from, to] of [['game', v.id], ['adapter', `gamo-studio/adapters/${v.id}`]]) {
    for (const f of files(path.join(dir, from))) {
      const raw = fs.readFileSync(path.join(dir, from, f)); const tmpl = f.endsWith('.tmpl');
      out.push({ path: path.posix.join(to, fill(tmpl ? f.slice(0, -5) : f, v)), bytes: tmpl ? Buffer.from(fill(raw.toString('utf8'), v, f)) : raw });
    }
  }
  return out;
}

export const describe = (plan) => plan.map((f) => ({ path: f.path, bytes: f.bytes.length, sha256: crypto.createHash('sha256').update(f.bytes).digest('hex') }));

/** The SDK this checkout has (sdk/godot/studio/runner.gd): what a new adapter asks for. */
export const sdkVersion = () => /const SDK_VERSION := "([0-9.]+)"/.exec(fs.readFileSync(path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio', 'runner.gd'), 'utf8'))[1];

/** Whether `^a.b.c` takes version v (the range every adapter declares: same major, and same minor while the major is 0). */
export function sdkInRange(v, range) {
  const m = /^\^([0-9]+)\.([0-9]+)\.([0-9]+)$/.exec(range ?? ''); const x = /^([0-9]+)\.([0-9]+)\.([0-9]+)$/.exec(v ?? ''); if (!m || !x) return false; const [a, b, c] = m.slice(1).map(Number); const [p, q, r] = x.slice(1).map(Number);
  return p === a && (a === 0 ? q === b && r >= c : q > b || (q === b && r >= c));
}

const LINK = /\b(?:https?|wss?):\/\/[^\s"'<>)\]]+/g;
// name = "value" in the forms the files here have: GDScript's :=, a type between, JSON, an ini row; a value of a key has letters and digits and is no path or name of a
// file; keys that are known by their own look, and a password in an address
const NAMED = /((?:api[_-]?key|secret|token|password|passwd|credential)[a-z0-9_-]*)["']?\s*(?::\s*[A-Za-z]\w*\s*)?(?::=|[:=])\s*&?("{1,3}|'{1,3})([A-Za-z0-9_\-+/.=]{12,})\2/gi;
const ROW = /^\s*(?:export\s+)?[A-Z0-9_]*(?:API_?KEY|SECRET|TOKEN|PASSWORD)[A-Z0-9_]*\s*=\s*([A-Za-z0-9_\-./+=]{8,})\s*$/;
const KNOWN = /\bBearer\s+[A-Za-z0-9_\-.=+/]{16,}|\b(?:sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[A-Z0-9]{16}|AIza[A-Za-z0-9_-]{30,})\b|-----BEGIN [A-Z ]*PRIVATE KEY-----|\bX-Api-Key["'\]]*\s*[:=]\s*["']?[A-Za-z0-9_\-]{12,}|:\/\/[^\s/:@"']+:[^\s/:@"']{4,}@/i;
// letters and digits, and no file, no path of the engine, and no name made of words and short numbers (golden_token_01); a word alone where the name says password and nothing more
const FILE = /\.(gd|tscn|scn|tres|res|json|cfg|ini|png|jpe?g|webp|svg|ogg|wav|mp3|ttf|otf|woff2?|txt|md|csv|html?|m?js|css|gdshader|import|po|translation|zip|pck)$/i; const words = (v) => v.split(/[_\-./]/).every((w) => /^([A-Za-z]{2,}\d{0,3}|\d{1,3}|)$/.test(w)) && /[_\-./]/.test(v);
const keyValue = (v, name = '') => !FILE.test(v) && !/^(res|user):/.test(v) && !words(v) && ((/[0-9]/.test(v) && /[A-Za-z]/.test(v)) || (/(password|passwd)$/i.test(name) && !/passw/i.test(v)));
const looksLikeKey = (l, file) => KNOWN.test(l) || [...l.matchAll(NAMED)].some((m) => keyValue(m[3], m[1])) || (/(^|\/)\.env|\.(env|ini|cfg|sh|toml|ya?ml)$/.test(file) && ROW.test(l));
const lines = (dir, f) => fs.readFileSync(path.join(dir, f), 'utf8').split('\n');
function textFiles(dir, ext, skip) {
  const out = []; const walk = (rel) => { for (const e of fs.readdirSync(path.join(dir, rel), { withFileTypes: true })) { const f = path.posix.join(rel, e.name);
    if (e.isDirectory()) { if (!['.godot', '.git', 'node_modules'].includes(e.name) && !fs.existsSync(path.join(dir, f, 'project.godot')) && !skip(e.name, f)) walk(f); continue; } if (e.isFile() && ext.test(e.name) && fs.statSync(path.join(dir, f)).size <= 4e6) out.push(f); } };
  walk(''); return out;
}
/** Addresses in the files a game ships (scripts, data, scenes, presets): a new game has none. [{file, line, what}] */
export function endpointsIn(dir) {
  const out = []; for (const f of textFiles(dir, /\.(gd|json|cfg|tscn|tres|godot|html|csv|js|txt|ini|gdshader)$/, (n, f) => n.startsWith('.') || ['tests', 'tools', 'design', 'evidence'].includes(n) || fs.existsSync(path.join(dir, f, '.gdignore')))) if (!/(^|\/)(OFL|LICEN[CS]E|COPYING|CREDITS|NOTICE)[^/]*$/i.test(f)) lines(dir, f).forEach((l, i) => { const text = f.endsWith('.gd') ? l.replace(/^\s*#.*/, '') : l; for (const m of text.matchAll(LINK)) if (!/^https?:\/\/(www\.w3\.org|localhost|127\.0\.0\.1)/.test(m[0])) out.push({ file: f, line: i + 1, what: m[0].slice(0, 120) }); });
  return out;
}
/** What looks like a key or a password in any text file of the folder, tests and tools too: the repository is public, whatever a build ships. Its text is never returned. [{file, line}] */
export function keysIn(dir) {
  const out = []; for (const f of textFiles(dir, /(\.(gd|json|cfg|tscn|tres|godot|html|csv|js|mjs|cjs|ts|py|sh|txt|ini|gdshader|cs|toml|ya?ml|md|env|pem|key)|^\.env(\..*)?|^id_(rsa|dsa|ecdsa|ed25519))$/, () => false)) lines(dir, f).forEach((l, i) => { if (looksLikeKey(l, f) && !/not a key/.test(l)) out.push({ file: f, line: i + 1 }); }); return out;
}
