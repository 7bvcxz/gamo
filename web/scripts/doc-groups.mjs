// The repository's shared documentation groups (issue #229): "QA" and "GAMO STUDIO", each a folder of Markdown files
// in the repository, turned into data the /doc/ page renders. Adding, editing, renaming or removing a page is a change
// to a Markdown file and nothing else: no JSX names a page.
//
//     node scripts/doc-groups.mjs            (run by `npm run build` and `npm run build:pages`)
//
// Writes web/lib/generated/doc-groups.json, and copies the pictures a page shows to web/public/doc-assets/<group>/.
//
// A page is a Markdown file. Its optional metadata is a front-matter block of `key: value` lines:
//
//     ---
//     title: Time scale QA          (default: the first `# ` heading, then the file name)
//     label: Time scale             (the sidebar label; default: the title)
//     order: 40                     (ascending; default 1000, then the label)
//     id: time-scale                (the stable deep-link id, `#<group>-<id>`; default: from the file name)
//     source: gamo-studio/architecture/TIME_EQUIVALENCE.md   (an opted-in canonical document appended below the
//                                    page's own text, with its provenance; repository-relative)
//     generate: lessons-index       (a page generated from the repository: lessons-index | command-index)
//     ---
//
// Files whose name starts with `_` or `.` are not pages (drafts, notes). The site is public, so every published text is
// checked: local absolute paths and e-mail addresses are redacted (and counted), and a link or source that leaves the
// repository is refused. The generated manifest is a build artifact, never edited by hand.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const REPO = path.resolve(HERE, '..', '..');
export const GROUPS = [
  { id: 'qa', title: 'QA', dir: 'qa-docs' },
  { id: 'studio', title: 'GAMO STUDIO', dir: 'gamo-studio/doc' },
];
const GITHUB = 'https://github.com/7bvcxz/gamo/blob/main';
const KEYS = new Set(['title', 'label', 'order', 'id', 'source', 'generate']);
const ID = /^[a-z0-9][a-z0-9-]{0,63}$/;
const IMAGE = /\.(png|jpe?g|gif|webp|svg)$/i;

/**
 * `key: value` front matter, strictly: unknown, empty or repeated keys, a bad order or id, or an unclosed block are
 * problems, not guesses. Windows line endings are read as Unix ones, and a ` # comment` after a value is a comment
 * (review M3, L4: the documented example with comments failed the build; a CRLF file lost its metadata).
 */
export function frontMatter(text0, file) {
  const problems = []; const text = text0.replace(/\r\n/g, '\n');
  if (!text.startsWith('---\n')) return { meta: {}, body: text, problems };
  const end = text.startsWith('---\n---') ? 3 : text.indexOf('\n---', 3);
  if (end < 0) return { meta: {}, body: text, problems: [{ file, code: 'front_matter', detail: 'a front-matter block that is never closed' }] };
  const meta = {};
  for (const raw of text.slice(4, Math.max(4, end)).split('\n')) {
    const line = raw.replace(/\s+#.*$/, '');
    if (!line.trim() || line.trim().startsWith('#')) continue;
    const m = line.match(/^([a-z_]+):\s*(.*?)\s*$/);
    if (!m) { problems.push({ file, code: 'front_matter', detail: `not a "key: value" line: ${line.slice(0, 60)}` }); continue; }
    if (!KEYS.has(m[1])) { problems.push({ file, code: 'front_matter', detail: `unknown key ${m[1]} (known: ${[...KEYS].join(', ')})` }); continue; }
    if (m[1] in meta) { problems.push({ file, code: 'front_matter', detail: `key ${m[1]} given twice` }); continue; }
    const v = m[2].replace(/^["']|["']$/g, '');
    if (v === '') { problems.push({ file, code: 'front_matter', detail: `key ${m[1]} has no value` }); continue; }
    meta[m[1]] = v;
  }
  if (meta.order !== undefined) { const n = Number(meta.order); if (!Number.isFinite(n)) problems.push({ file, code: 'front_matter', detail: `order is not a number: ${meta.order}` }); else meta.order = n; }
  if (meta.id !== undefined && !ID.test(meta.id)) problems.push({ file, code: 'bad_id', detail: `id ${meta.id} is not lowercase letters, digits and dashes` });
  return { meta, body: text.slice(end + 4).replace(/^\n/, ''), problems };
}

/** Apply `fn` to the text outside code (fenced blocks and inline code spans), leaving code exactly as written (review M3). */
export function outsideCode(text, fn) {
  return text.split(/(```[\s\S]*?```|`[^`\n]*`)/g).map((part, i) => (i % 2 ? part : fn(part))).join('');
}

/**
 * What a public page must not say: local absolute paths (a home folder with or without a path after it, /root, /tmp, a
 * Windows user folder, `~/…`) and e-mail addresses, replaced and counted (review L5: the patterns were narrower than the
 * rule). A backstop: the pages are written not to contain them.
 */
export function redact(text) {
  let count = 0; const hit = (r) => () => { count++; return r; };
  const out = text
    .replace(/(?<![A-Za-z0-9._/~-])(?:\/home\/[A-Za-z0-9._-]+|\/Users\/[A-Za-z0-9._-]+|\/root|\/tmp|~)(?:\/[^\s`'")\]|,;]*)?(?![A-Za-z0-9._-])/g, (m) => (m === '~' ? m : hit('(local path)')()))
    .replace(/[A-Za-z]:\\Users\\[^\s`'")\]|,;]*/g, hit('(local path)'))
    .replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/g, hit('(e-mail)'));
  return { text: out, redactions: count };
}

/** A repository path that stays inside the repository (no absolute path, no `..` out of it, no link out of it). */
export function insideRepo(rel, repo = REPO) {
  if (!rel || path.isAbsolute(rel) || rel.includes('\0')) return null;
  const abs = path.resolve(repo, rel);
  if (abs !== repo && !abs.startsWith(repo + path.sep)) return null;
  try { const real = fs.realpathSync(abs); if (real !== repo && !real.startsWith(fs.realpathSync(repo) + path.sep)) return null; } catch { /* missing: the caller says so */ }
  return abs;
}

/**
 * Relative links and pictures, resolved at build time so the renderer stays small:
 * - `[t](other.md)` or `[t](other.md#x)` of the same group → `#<group>-<its id>`;
 * - `[t](path)` to another repository file → its GitHub page; a link out of the repository is refused;
 * - `![c](pic.png)` next to the page → copied to /doc-assets/<group>/ and shown from there.
 */
export function resolveLinks(body, { fileAbs, group, idOf, repo = REPO, assets, pageIds = new Map(), knownIds = null }) {
  const problems = [];
  const dir = path.dirname(fileAbs);
  const out = outsideCode(body, (seg) => seg.replace(/(!?)\[([^\]]*)\]\(([^)\s]+)\)/g, (all, bang, text, href) => {
    // an in-page anchor names a page of the site: a heading has no anchor here, so `#section` would be dead (review L8)
    if (href.startsWith('#')) { if (knownIds && !knownIds.has(href.slice(1))) problems.push({ code: 'dead_anchor', detail: `${href} is no page of the site` }); return all; }
    if (/^(https?:|mailto:)/.test(href)) return all;
    if (/^[a-z]+:/i.test(href)) { problems.push({ code: 'unsafe_link', detail: `a ${href.split(':')[0]}: link` }); return text; }
    if (href.startsWith('/')) return all;   // a site path
    const [p, frag] = href.split('#');
    const abs = path.resolve(dir, p); const rel = path.relative(repo, abs);
    if (!insideRepo(rel, repo)) { problems.push({ code: 'unsafe_link', detail: `${href} leaves the repository` }); return text; }
    if (bang) {
      if (!IMAGE.test(p) || !abs.startsWith(dir + path.sep)) { problems.push({ code: 'unsafe_image', detail: `${href}: a picture is a file beside the page` }); return text; }
      if (!fs.existsSync(abs)) { problems.push({ code: 'missing_image', detail: `${href} does not exist` }); return text; }
      const name = path.relative(dir, abs).split(path.sep).join('/'); assets?.push({ from: abs, to: `${group}/${name}` });
      return `![${text}](/doc-assets/${group}/${name})`;
    }
    if (p.endsWith('.md') && path.dirname(abs) === dir && idOf.has(path.basename(abs))) return `[${text}](#${group}-${idOf.get(path.basename(abs))})`;
    if (p.endsWith('.md') && pageIds.has(abs)) return `[${text}](#${pageIds.get(abs)})`;   // a page of another group
    if (!fs.existsSync(abs)) { problems.push({ code: 'missing_link', detail: `${href} does not exist` }); return text; }
    return `[${text}](${GITHUB}/${rel.split(path.sep).join('/')}${frag ? `#${frag}` : ''})`;
  }));
  return { body: out, problems };
}

/** Every page of every group, by file: its deep-link id (so a link to a page of another group stays in the site). */
export function pageIdsOf(groups, repo = REPO) {
  const out = new Map();
  for (const g of groups) {
    const dirAbs = path.join(repo, g.dir); if (!fs.existsSync(dirAbs)) continue;
    for (const f of fs.readdirSync(dirAbs).filter((x) => x.endsWith('.md') && !x.startsWith('_') && !x.startsWith('.'))) {
      let text; try { if (!fs.statSync(path.join(dirAbs, f)).isFile()) continue; text = fs.readFileSync(path.join(dirAbs, f), 'utf8'); } catch { continue; }   // a folder or a dead link is not a page
      const fm = frontMatter(text.replace(/^\uFEFF/, ''), f);
      const id = fm.meta.id ?? f.replace(/\.md$/, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 64);
      out.set(path.join(dirAbs, f), `${g.id}-${id}`);
    }
  }
  return out;
}

/** One group: its pages in order, or the problems that stop the build (a duplicate id, an unsafe source, bad metadata). */
export function collectGroup(group, { repo = REPO, generators = GENERATORS, pageIds = new Map(), knownIds = null } = {}) {
  const dirAbs = path.join(repo, group.dir); const problems = []; const assets = [];
  if (!fs.existsSync(dirAbs)) return { group, pages: [], problems, assets, note: `${group.dir} does not exist yet` };
  // a page is a file of the group's folder: a folder named *.md is not one, and a link is followed only within the folder
  // (review M2: a linked page was published from wherever it pointed)
  const realDir = fs.realpathSync(dirAbs);
  const files = fs.readdirSync(dirAbs).filter((f) => f.endsWith('.md') && !f.startsWith('_') && !f.startsWith('.')).sort().filter((f) => {
    const abs = path.join(dirAbs, f); let st; try { st = fs.statSync(abs); } catch { problems.push({ file: f, code: 'unsafe_page', detail: 'a link that leads nowhere' }); return false; }
    if (!st.isFile()) return false;
    if (fs.lstatSync(abs).isSymbolicLink() && !fs.realpathSync(abs).startsWith(realDir + path.sep)) { problems.push({ file: f, code: 'unsafe_page', detail: 'a link that leads out of the group\'s folder' }); return false; }
    return true;
  });
  const parsed = files.map((f) => {
    const text = fs.readFileSync(path.join(dirAbs, f), 'utf8');
    const fm = frontMatter(text.replace(/^﻿/, ''), f); problems.push(...fm.problems);
    const heading = (fm.body.match(/^#\s+(.+)$/m) || [])[1]?.trim();
    const id = fm.meta.id ?? f.replace(/\.md$/, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 64);
    if (!ID.test(id)) problems.push({ file: f, code: 'bad_id', detail: `the file name gives no usable id (${id}); give one in front matter` });
    const title = fm.meta.title ?? heading ?? f.replace(/\.md$/, '');
    return { file: f, id, title, label: fm.meta.label ?? title, order: typeof fm.meta.order === 'number' ? fm.meta.order : 1000, meta: fm.meta, body: fm.body };
  });
  const seen = new Map();
  for (const p of parsed) { if (seen.has(p.id)) problems.push({ file: p.file, code: 'duplicate_id', detail: `id ${p.id} is also ${seen.get(p.id)}'s` }); else seen.set(p.id, p.file); }
  const idOf = new Map(parsed.map((p) => [p.file, p.id]));
  const pages = [];
  for (const p of parsed) {
    let body = p.body; const provenance = [];
    if (p.meta.generate) {
      const gen = generators[p.meta.generate];
      if (!gen) problems.push({ file: p.file, code: 'unknown_generator', detail: `generate: ${p.meta.generate} (known: ${Object.keys(generators).join(', ')})` });
      else { const g = gen({ repo }); body = `${body.trimEnd()}\n\n${g.text}`; provenance.push(...g.sources); }
    }
    if (p.meta.source) {
      const abs = insideRepo(p.meta.source, repo);
      if (!abs) problems.push({ file: p.file, code: 'unsafe_source', detail: `source ${p.meta.source} is not a path inside the repository` });
      else if (!fs.existsSync(abs) || !abs.endsWith('.md')) problems.push({ file: p.file, code: 'missing_source', detail: `source ${p.meta.source} is not a Markdown file of the repository` });
      else {
        // the canonical document as it is, under its own provenance line; its headings move one level down
        const src = fs.readFileSync(abs, 'utf8').replace(/^<!--[\s\S]*?-->\s*/, '').replace(/^(#+)\s/gm, '#$1 ');
        const r = resolveLinks(src, { fileAbs: abs, group: group.id, idOf: new Map(), repo, assets });
        problems.push(...r.problems.map((x) => ({ file: p.file, ...x, detail: `in its source: ${x.detail}` })));
        body = `${body.trimEnd()}\n\n> Source: [${p.meta.source}](${GITHUB}/${p.meta.source}) — published as it is in the repository.\n\n${r.body}`;
        provenance.push(p.meta.source);
      }
    }
    const r = resolveLinks(body, { fileAbs: path.join(dirAbs, p.file), group: group.id, idOf, repo, assets, pageIds, knownIds });
    problems.push(...r.problems.map((x) => ({ file: p.file, ...x })));
    // `\*` is Markdown for a literal asterisk; the site's renderer has no escapes, so it is unescaped here (review L6)
    const red = redact(outsideCode(r.body, (seg) => seg.replace(/\\\*/g, '*')));
    pages.push({ id: `${group.id}-${p.id}`, slug: p.id, file: `${group.dir}/${p.file}`, title: p.title, label: p.label, order: p.order, sources: provenance, redactions: red.redactions, body: red.text });
  }
  pages.sort((a, b) => a.order - b.order || a.label.localeCompare(b.label, 'en'));
  return { group, pages, problems, assets };
}

// ---- pages generated from the repository ----------------------------------------------------------------------------

/** The shared lessons index: every catalogued case (H-NNN) with its date, game and summary, the Studio requirement that
 *  answers it (LESSONS.md L-NN) and the Step that owns it. Generated from the two canonical files, never copied. */
function lessonsIndex({ repo }) {
  const hist = fs.readFileSync(path.join(repo, 'gamo-studio/architecture/audit/defect-history.md'), 'utf8');
  const lessons = fs.readFileSync(path.join(repo, 'gamo-studio/architecture/LESSONS.md'), 'utf8');
  const answers = new Map();
  for (const row of lessons.split('\n').filter((l) => /^\| L-\d+ \|/.test(l))) {
    const cells = row.split('|').map((c) => c.trim()); const lid = cells[1]; const owner = cells[cells.length - 2];
    for (const h of (cells[3].match(/H-\d{3}(?:…H-\d{3})?/g) ?? [])) {
      const [a, b] = h.split('…').map((x) => Number(x.slice(2))); for (let n = a; n <= (b ?? a); n++) { const k = `H-${String(n).padStart(3, '0')}`; answers.set(k, [...(answers.get(k) ?? []), `${lid} (Step ${owner})`]); }
    }
  }
  const rows = [];
  for (const m of hist.matchAll(/^- \*\*(H-\d{3})\*\* · (.+?) — (.+)$/gm)) {
    // "date · game — what happened"; a few entries name several dates or fold the game into the date
    const parts = m[2].split(' · '); const date = parts[0].trim(); const game = parts.slice(1).join(' · ').trim() || '(in the entry)';
    const summary = m[3].replace(/\|/g, '/').replace(/\\\*/g, '*').replace(/(^|[^*])\*([^*\s][^*]*?)\*(?!\*)/g, '$1$2').split('. ')[0].slice(0, 220);
    rows.push(`| ${m[1]} | ${date.replace(/\|/g, '/')} | ${game.replace(/\|/g, '/')} | ${summary} | ${(answers.get(m[1]) ?? ['—']).join(', ')} |`);
  }
  // the counter-examples (§D): what stops a lesson from being over-generalised into a shared rule (review L2)
  const counter = [];
  for (const m of hist.matchAll(/^- \*\*(D-\d+) ([^*]+)\*\* (.+)$/gm)) counter.push(`| ${m[1]} | ${m[2].trim().replace(/\|/g, '/')} | ${m[3].replace(/\|/g, '/').replace(/\\\*/g, '*').replace(/(^|[^*])\*([^*\s][^*]*?)\*(?!\*)/g, '$1$2').split('. ')[0].slice(0, 240)} |`);
  const text = `| ID | Date | Game | What happened (from the catalogue) | Answered by (Studio requirement, owning Step) |\n|---|---|---|---|---|\n${rows.join('\n')}\n\n` +
    `${rows.length} catalogued cases, generated from [defect-history.md](${GITHUB}/gamo-studio/architecture/audit/defect-history.md) (the cases, with their evidence pointers) and [LESSONS.md](${GITHUB}/gamo-studio/architecture/LESSONS.md) (the requirements). The full entry of each case — its numbers, its cause where it was verified, and the grep-able source — is in the catalogue. Whether a lesson already has a verified Studio check is said in its requirement's owning Step (its review file); a worked case like H-001 above shows all of it.\n\n` +
    `## 일반화하면 안 되는 반례 (생성됨)\n\n공유 규칙으로 만들기 전에 이 반례들에 비춰 본다: 한 게임에서 옳았던 것이 다른 게임에서는 틀렸다.\n\n| ID | 반례 | 요약 (카탈로그 §D) |\n|---|---|---|\n${counter.join('\n')}\n\n${counter.length} counter-examples, generated from the catalogue's §D.`;
  return { text, sources: ['gamo-studio/architecture/audit/defect-history.md', 'gamo-studio/architecture/LESSONS.md'] };
}

/** The Studio command index: every registered command with its capability, side effect and summary, read from the
 *  registry's own generated reference (architecture/COMMANDS.md), so it cannot list a command that does not exist. */
function commandIndex({ repo }) {
  const ref = fs.readFileSync(path.join(repo, 'gamo-studio/architecture/COMMANDS.md'), 'utf8');
  const rows = [];
  for (const m of ref.matchAll(/^### `([a-z0-9_.]+)` \(v([0-9.]+)\)\s*\n+([^\n]+)\n/gm)) rows.push(`| \`${m[1]}\` | ${m[2]} | ${m[3].replace(/\|/g, '/').slice(0, 200)} |`);
  const text = rows.length
    ? `| Command | Version | Summary |\n|---|---|---|\n${rows.join('\n')}\n\n${rows.length} commands, read from [COMMANDS.md](${GITHUB}/gamo-studio/architecture/COMMANDS.md), which the registry generates (\`npm run docs\` in \`gamo-studio/\`). Inputs, outputs, errors and examples of each are there.`
    : `The registry's reference is at ${GITHUB}/gamo-studio/architecture/COMMANDS.md.`;
  return { text, sources: ['gamo-studio/architecture/COMMANDS.md'] };
}
export const GENERATORS = { 'lessons-index': lessonsIndex, 'command-index': commandIndex };

/** Every group, the manifest and the pictures; problems stop the build with every one of them listed. */
export function build({ repo = REPO, out = path.join(repo, 'web', 'lib', 'generated', 'doc-groups.json'), publicDir = path.join(repo, 'web', 'public', 'doc-assets'), groups = GROUPS, write = true } = {}) {
  const pageIds = pageIdsOf(groups, repo); const knownIds = new Set(pageIds.values());
  const results = groups.map((g) => collectGroup(g, { repo, pageIds, knownIds }));
  const problems = results.flatMap((r) => r.problems.map((p) => ({ group: r.group.id, ...p })));
  const manifest = { groups: results.map((r) => ({ id: r.group.id, title: r.group.title, dir: r.group.dir, note: r.note ?? null, pages: r.pages })) };
  if (write && !problems.length) {
    fs.mkdirSync(path.dirname(out), { recursive: true }); fs.writeFileSync(out, `${JSON.stringify(manifest, null, 1)}\n`);
    fs.rmSync(publicDir, { recursive: true, force: true });
    for (const a of results.flatMap((r) => r.assets)) { const to = path.join(publicDir, a.to); fs.mkdirSync(path.dirname(to), { recursive: true }); fs.copyFileSync(a.from, to); }
  }
  return { manifest, problems };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const { manifest, problems } = build();
  if (problems.length) {
    for (const p of problems) console.error(`doc-groups: ${p.group}/${p.file ?? ''}: ${p.code}: ${p.detail}`);
    process.exit(1);
  }
  for (const g of manifest.groups) console.log(`doc-groups: ${g.title}: ${g.pages.length} pages${g.pages.some((p) => p.redactions) ? ` (${g.pages.reduce((n, p) => n + p.redactions, 0)} redactions)` : ''}`);
}
