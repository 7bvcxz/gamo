#!/usr/bin/env node
/**
 * Checks that every game published in docs/ can still be opened.
 *
 *   node tools/pages/check.mjs                 every published game is whole
 *   node tools/pages/check.mjs windup          and nothing but windup changed since HEAD
 *   node tools/pages/check.mjs --json          the same facts as data, to compare two trees
 *   node tools/pages/check.mjs --root <repo>   another checkout
 *
 * Run it after a deploy script and before the commit. GitHub Pages serves what
 * is in docs/ and says nothing when a file is missing: a game that lost its
 * pack is a page that loads and then stops. Twice a build of something else
 * deleted a published game, so the second form names the game that was meant to
 * change and refuses everything else.
 *
 * "Whole" means: the entry page and version.json are there, the pack exists
 * with the size and the content hash its name promises, the runner and the
 * shared engine files are there, and every local file a page names exists.
 */
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { keptDirs } from './kept-dirs.mjs';

const args = process.argv.slice(2), at = args.indexOf('--root');
const ROOT = resolve(at >= 0 ? args.splice(at, 2)[1] : join(dirname(fileURLToPath(import.meta.url)), '../..')), DOCS = join(ROOT, 'docs');
const json = args.includes('--json'), named = args.filter((a) => !a.startsWith('--'));
const ENGINE = ['js', 'wasm', 'audio.worklet.js', 'audio.position.worklet.js'];

const sums = new Map();
const sha = (file) => { if (!sums.has(file)) sums.set(file, createHash('sha256').update(readFileSync(file)).digest('hex')); return sums.get(file); };
const short = (file) => sha(file).slice(0, 12);

/** Local files an HTML page names in plain attributes. Script-built addresses are not guessed at. */
function local(page) {
  const html = readFileSync(page, 'utf8').replace(/<!--[\s\S]*?-->/g, '').replace(/<script(?![^>]*\bsrc=)[\s\S]*?<\/script>/g, '');
  return [...html.matchAll(/\s(?:src|href)="([^"]+)"/g)].map((m) => m[1].split(/[?#]/)[0]).filter((u) => u && !/^(?:[a-z][\w+.-]*:|\/|\$|{)/i.test(u));
}

function look(game) {
  const dir = join(DOCS, game), wrong = [], file = (name) => join(dir, name), has = (name) => existsSync(file(name));
  const pages = readdirSync(dir).filter((f) => f.endsWith('.html')).sort();
  const facts = { game, version: null, pack: null, engines: [], pages };
  if (!has('index.html')) wrong.push('index.html is missing: the address opens nothing');
  if (!has('version.json')) return { ...facts, wrong: [...wrong, 'version.json is missing'] };
  let v; try { v = JSON.parse(readFileSync(file('version.json'), 'utf8')); } catch { return { ...facts, wrong: [...wrong, 'version.json cannot be read'] }; }
  Object.assign(facts, { version: v.version ?? null, pack: v.pack ?? null });
  if (v.page && !has(v.page)) wrong.push(`${v.page} is missing: version.json names it as the runner`);
  if (!v.pack || !has(v.pack)) wrong.push(`${v.pack ?? 'the pack'} is missing: the game cannot start`);
  else {
    const size = statSync(file(v.pack)).size, hash = v.pack.match(/-([0-9a-f]{12})\.pck$/)?.[1];
    if (v.packSize !== undefined && size !== v.packSize) wrong.push(`${v.pack} is ${size} bytes, version.json says ${v.packSize}`);
    if (hash !== short(file(v.pack))) wrong.push(`${v.pack} does not hold what its name says`);
    if (has('index.html') && !readFileSync(file('index.html'), 'utf8').includes(v.pack)) wrong.push(`index.html does not name ${v.pack}: players keep getting an older build`);
  }
  for (const page of pages) {
    const html = readFileSync(file(page), 'utf8');
    for (const [, exe] of html.matchAll(/"executable":"([^"]+)"/g)) {
      if (!facts.engines.includes(exe)) facts.engines.push(exe);
      const gone = ENGINE.filter((part) => !existsSync(resolve(dir, `${exe}.${part}`)));
      if (gone.length) wrong.push(`${page}: the engine files ${gone.map((p) => `${exe}.${p}`).join(', ')} are missing`);
      else if (!exe.endsWith(short(resolve(dir, `${exe}.wasm`)))) wrong.push(`${page}: ${exe}.wasm does not hold what its name says`);
    }
    for (const url of new Set(local(file(page)))) if (!existsSync(resolve(dir, decodeURI(url)))) wrong.push(`${page} names ${url}, which is missing`);
  }
  if (!facts.engines.length) wrong.push('no page starts the engine');
  return { ...facts, wrong };
}

/** Every path under docs/ that differs from HEAD, new files included. */
function changed() {
  return execFileSync('git', ['-C', ROOT, 'status', '--porcelain=v1', '-z', '--untracked-files=all', '--no-renames', '--', 'docs'], { encoding: 'utf8', maxBuffer: 1 << 28 })
    .split('\0').filter(Boolean).map((l) => ({ how: l.slice(0, 2).trim(), path: l.slice(3) }));
}

const known = keptDirs(ROOT), published = readdirSync(DOCS, { withFileTypes: true }).filter((e) => e.isDirectory() && known.has(e.name) && e.name !== 'engine').map((e) => e.name).sort();
const games = published.map(look), problems = games.flatMap((g) => g.wrong.map((w) => `${g.game}: ${w}`));
// A published game whose source folder is gone is no longer "known", so ask the folders too.
for (const e of readdirSync(DOCS, { withFileTypes: true })) if (e.isDirectory() && !known.has(e.name) && existsSync(join(DOCS, e.name, 'version.json'))) problems.push(`${e.name}: published, but the repository has no such game`);

if (named.length) {
  for (const n of named) if (!published.includes(n)) problems.push(`${n}: not published in docs/`);
  const ours = (p) => named.some((n) => p.startsWith(`docs/${n}/`)), stray = changed().filter(({ how, path }) => !ours(path) && !(path.startsWith('docs/engine/') && how !== 'D'));
  for (const { how, path } of stray.slice(0, 20)) problems.push(`${path}: ${how === 'D' ? 'removed' : 'changed'}, but only ${named.join(', ')} was meant to change`);
  if (stray.length > 20) problems.push(`and ${stray.length - 20} more`);
}

if (json) console.log(JSON.stringify({ games: games.map(({ wrong, ...g }) => ({ ...g, whole: !wrong.length })), problems }, null, 1));
else {
  for (const g of games) console.log(`${g.wrong.length ? '✗' : '✓'} ${g.game.padEnd(22)} ${(g.version ?? '-').padEnd(9)} ${g.pack ?? '-'}  ${g.pages.filter((p) => !/^(index|runner-v2|game-[0-9a-f]+)\.html$/.test(p)).join(' ')}`.trimEnd());
  for (const p of problems) console.error(`  ${p}`);
  console.log(problems.length ? `PAGES: ${problems.length} problems` : `PAGES: ${games.length} games are whole${named.length ? `, only ${named.join(', ')} changed` : ''} (${relative(process.cwd(), DOCS) || DOCS})`);
}
process.exit(problems.length ? 1 : 0);
