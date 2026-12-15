// The shared doc groups (issue #229), on a fixture repository in a temporary folder: adding, editing and removing a
// Markdown file changes the manifest and the menu with no JSX edit; ids are stable and unique; order, Korean text,
// empty and missing groups, relative links and pictures, opted-in sources and redaction behave. Run: npm test (web/).
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { build, collectGroup, redact, frontMatter, REPO, GROUPS } from '../doc-groups.mjs';

// every temporary folder a test makes is removed when the file ends (review L3: each run left seven behind)
const made = []; after(() => { for (const d of made) fs.rmSync(d, { recursive: true, force: true }); });
const tmpdir = (prefix) => { const d = fs.mkdtempSync(path.join(os.tmpdir(), prefix)); made.push(d); return d; };
function fixture() {
  const repo = tmpdir('doc-groups-');
  fs.mkdirSync(path.join(repo, 'qa-docs'), { recursive: true });
  fs.mkdirSync(path.join(repo, 'web', 'lib', 'generated'), { recursive: true });
  fs.mkdirSync(path.join(repo, 'canon'), { recursive: true });
  fs.writeFileSync(path.join(repo, 'canon', 'RULES.md'), '# Rules\n\nThe canonical text.\n');
  return repo;
}
const G = { id: 'qa', title: 'QA', dir: 'qa-docs' };
const write = (repo, name, text) => fs.writeFileSync(path.join(repo, 'qa-docs', name), text);
const run = (repo, extra = {}) => build({ repo, groups: [G, { id: 'studio', title: 'GAMO STUDIO', dir: 'nowhere' }], out: path.join(repo, 'web', 'lib', 'generated', 'doc-groups.json'), publicDir: path.join(repo, 'web', 'public', 'doc-assets'), ...extra });
const menu = (repo) => JSON.parse(fs.readFileSync(path.join(repo, 'web', 'lib', 'generated', 'doc-groups.json'), 'utf8')).groups[0].pages.map((p) => [p.id, p.label]);

test('adding, editing, renaming and removing a Markdown file is all it takes: the manifest (the menu) follows, in order, with stable ids', () => {
  const repo = fixture();
  write(repo, 'b-second.md', '# Second page\n\nText.\n');
  write(repo, 'a-first.md', '---\norder: 5\n---\n# First page\n');
  assert.deepEqual(run(repo).problems, []);
  assert.deepEqual(menu(repo), [['qa-a-first', 'First page'], ['qa-b-second', 'Second page']], 'order 5 before the default 1000');
  write(repo, 'b-second.md', '---\nlabel: Renamed\norder: 1\n---\n# Second page\n');
  run(repo); assert.deepEqual(menu(repo), [['qa-b-second', 'Renamed'], ['qa-a-first', 'First page']], 'an edit reorders and relabels; the id stays');
  write(repo, 'c-third.md', '# Third\n'); run(repo); assert.equal(menu(repo).length, 3, 'added');
  fs.unlinkSync(path.join(repo, 'qa-docs', 'c-third.md')); run(repo); assert.deepEqual(menu(repo).map((x) => x[0]), ['qa-b-second', 'qa-a-first'], 'removed');
  write(repo, '_draft.md', '# Not yet\n'); run(repo); assert.equal(menu(repo).length, 2, 'a file starting with _ is not a page');
  write(repo, 'z.md', '---\nid: kept-id\n---\n# Moved file\n'); run(repo); assert.ok(menu(repo).some((x) => x[0] === 'qa-kept-id'), 'an id in front matter survives a rename');
});

test('a duplicate id, bad front matter and a bad id are refused with every problem listed, and nothing is written', () => {
  const repo = fixture();
  write(repo, 'one.md', '---\nid: same\n---\n# One\n'); write(repo, 'two.md', '---\nid: same\n---\n# Two\n');
  write(repo, 'three.md', '---\norder: soon\ncolour: red\n---\n# Three\n'); write(repo, 'four.md', '---\nid: Bad Id\n---\n# Four\n');
  write(repo, 'five.md', '---\ntitle: never closed\n# Five\n');
  const { problems } = run(repo);
  assert.deepEqual([...new Set(problems.map((p) => p.code))].sort(), ['bad_id', 'duplicate_id', 'front_matter']);
  assert.ok(problems.some((p) => /unknown key colour/.test(p.detail)) && problems.some((p) => /order is not a number/.test(p.detail)) && problems.some((p) => /never closed/.test(p.detail)));
  assert.equal(fs.existsSync(path.join(repo, 'web', 'lib', 'generated', 'doc-groups.json')), false, 'a broken group writes no manifest');
});

test('Korean text in UTF-8 (with a BOM) keeps its title and body; an empty and a missing group are shown as such', () => {
  const repo = fixture();
  write(repo, 'ko.md', '﻿# 시간 배속 QA\n\n1배·10배·20배가 **같은 게임**이어야 한다.\n');
  const { manifest, problems } = run(repo); assert.deepEqual(problems, []);
  const p = manifest.groups[0].pages[0]; assert.equal(p.title, '시간 배속 QA'); assert.match(p.body, /같은 게임/); assert.equal(p.id, 'qa-ko');
  assert.deepEqual([manifest.groups[1].pages, manifest.groups[1].note], [[], 'nowhere does not exist yet'], 'a missing group is empty and says so');
  fs.mkdirSync(path.join(repo, 'empty')); assert.deepEqual(collectGroup({ id: 'e', title: 'E', dir: 'empty' }, { repo }).pages, []);
});

test('relative links and pictures: a sibling page becomes its deep link, a repository file its GitHub page, a picture beside the page is copied; a link out of the repository, a javascript: URL, a missing file and a picture elsewhere are refused', () => {
  const repo = fixture();
  fs.writeFileSync(path.join(repo, 'qa-docs', 'pic.png'), Buffer.from([0x89, 0x50, 0x4e, 0x47]));
  write(repo, 'target.md', '---\nid: tgt\n---\n# Target\n');
  write(repo, 'links.md', '# Links\n\n[sibling](target.md) [rules](../canon/RULES.md#x) [site](/motorio/) [web](https://example.com)\n\n![shot](pic.png)\n');
  const { manifest, problems } = run(repo); assert.deepEqual(problems, []);
  const body = manifest.groups[0].pages.find((p) => p.slug === 'links').body;
  assert.match(body, /\[sibling\]\(#qa-tgt\)/); assert.match(body, /\[rules\]\(https:\/\/github\.com\/7bvcxz\/gamo\/blob\/main\/canon\/RULES\.md#x\)/);
  assert.match(body, /\[site\]\(\/motorio\/\)/); assert.match(body, /!\[shot\]\(\/doc-assets\/qa\/pic\.png\)/);
  assert.ok(fs.existsSync(path.join(repo, 'web', 'public', 'doc-assets', 'qa', 'pic.png')), 'the picture is copied beside the site');
  write(repo, 'bad.md', '# Bad\n\n[out](../../../etc/passwd) [js](javascript:alert(1)) [gone](nope.md) ![far](../canon/x.png)\n');
  const codes = run(repo).problems.map((p) => p.code).sort();
  assert.deepEqual(codes, ['missing_link', 'unsafe_image', 'unsafe_link', 'unsafe_link']);
});

test('an opted-in canonical source is published as it is, under its provenance; a source outside the repository or through a link out of it is refused', () => {
  const repo = fixture();
  write(repo, 'src.md', '---\nsource: canon/RULES.md\n---\n# Rules, published\n\nWhy it is here.\n');
  const { manifest, problems } = run(repo); assert.deepEqual(problems, []);
  const p = manifest.groups[0].pages[0]; assert.match(p.body, /> Source: \[canon\/RULES\.md\]/); assert.match(p.body, /## Rules/, 'its headings one level down'); assert.deepEqual(p.sources, ['canon/RULES.md']);
  write(repo, 'src.md', '---\nsource: ../outside.md\n---\n# X\n'); assert.equal(run(repo).problems[0].code, 'unsafe_source');
  const outside = tmpdir('doc-groups-out-'); fs.writeFileSync(path.join(outside, 'secret.md'), '# Secret\n');
  fs.symlinkSync(path.join(outside, 'secret.md'), path.join(repo, 'canon', 'link.md'));
  write(repo, 'src.md', '---\nsource: canon/link.md\n---\n# X\n'); assert.equal(run(repo).problems[0].code, 'unsafe_source', 'a link that leads out of the repository');
});

test('a public page never shows a local absolute path or an e-mail address: they are redacted and counted', () => {
  const r = redact('Logs in /home/someone/Workspace/x.log and ~/Workspace/gamo-studio-artifacts/step19/run2.log; mail me@example.com; see AGENTS.md.');
  assert.equal(r.redactions, 3); assert.doesNotMatch(r.text, /\/home\/|~\/|example\.com/); assert.match(r.text, /AGENTS\.md/);
  assert.deepEqual(frontMatter('no front matter', 'f').meta, {});
});

test('the repository\'s own groups build without a problem: QA and GAMO STUDIO have their pages, every id unique, nothing local published', () => {
  const { manifest, problems } = build({ write: false });
  assert.deepEqual(problems, []);
  assert.deepEqual(manifest.groups.map((g) => g.title), GROUPS.map((g) => g.title));
  for (const g of manifest.groups) {
    assert.ok(g.pages.length >= 5, `${g.title}: ${g.pages.length} pages`);
    assert.equal(new Set(g.pages.map((p) => p.id)).size, g.pages.length);
    for (const p of g.pages) { assert.doesNotMatch(p.body, /\/home\/[a-z]|~\/Workspace/, `${p.id}: no local path`); assert.ok(p.body.length > 200, `${p.id} has content`); }
  }
  const lessons = manifest.groups[0].pages.find((p) => p.sources.includes('gamo-studio/architecture/audit/defect-history.md'));
  assert.ok(lessons && (lessons.body.match(/^\| H-\d{3} \|/gm) ?? []).length === 70, 'the lessons index lists all 70 catalogued cases');
  assert.ok(REPO.endsWith(path.sep + 'gamo') || fs.existsSync(path.join(REPO, 'AGENTS.md')));
});

test('a link to a page of the other group stays in the site; the /doc/ page names no page (the menu comes from the manifest)', async () => {
  const repo = fixture(); fs.mkdirSync(path.join(repo, 'studio-docs'));
  fs.writeFileSync(path.join(repo, 'studio-docs', 'tool.md'), '---\nid: the-tool\n---\n# Tool\n');
  write(repo, 'x.md', '# X\n\n[the tool](../studio-docs/tool.md)\n');
  const { manifest, problems } = build({ repo, groups: [G, { id: 'studio', title: 'GAMO STUDIO', dir: 'studio-docs' }], write: false });
  assert.deepEqual(problems, []); assert.match(manifest.groups[0].pages[0].body, /\[the tool\]\(#studio-the-tool\)/);
  const page = fs.readFileSync(path.join(REPO, 'web', 'app', 'doc', 'page.jsx'), 'utf8');
  const real = build({ write: false }).manifest.groups.flatMap((g) => g.pages);
  for (const p of real) assert.ok(!page.includes(p.slug) && !page.includes(p.file), `page.jsx names ${p.file}: a page must come from the manifest only`);
  assert.match(page, /doc-groups\.json/);
});

test('review corrections (#229): bad metadata values, comments and Windows line endings; links inside code left alone; dead anchors; linked and folder pages; generators and sources that fail; stale pictures removed; the requirement column and the counter-examples; the link rule', async () => {
  const repo = fixture();
  write(repo, 'crlf.md', '---\r\nid: crlf-page\r\norder: 3\r\n---\r\n# CRLF\r\n');
  write(repo, 'comments.md', '---\norder: 40            # a comment\nid: with-comments   # another\n---\n# Comments\n\nWrite `[x](02-lessons.md)` and [real](comments.md).\n\n```\n[also code](nope.md)\n```\n');
  let r = run(repo); assert.deepEqual(r.problems, []);
  const pg = (slug) => r.manifest.groups[0].pages.find((x) => x.slug === slug);
  assert.ok(pg('crlf-page'), 'a CRLF file keeps its metadata'); assert.equal(pg('crlf-page').order, 3);
  assert.equal(pg('with-comments').order, 40, 'a trailing comment is a comment');
  assert.match(pg('with-comments').body, /`\[x\]\(02-lessons\.md\)`/, 'a link inside code is left as written'); assert.match(pg('with-comments').body, /\[also code\]\(nope\.md\)/);
  assert.match(pg('with-comments').body, /\[real\]\(#qa-with-comments\)/);
  write(repo, 'empty.md', '---\norder:\ntitle: x\ntitle: y\n---\n# E\n'); write(repo, 'anchor.md', '# A\n\n[dead](#nowhere) [live](#qa-with-comments)\n');
  write(repo, 'gen.md', '---\ngenerate: nothing\n---\n# G\n'); write(repo, 'src.md', '---\nsource: canon/missing.md\n---\n# S\n');
  write(repo, 'pic.md', '# P\n\n![gone](gone.png)\n'); write(repo, '1 bad name!.md', '# B\n');
  fs.writeFileSync(path.join(repo, 'canon', 'withlink.md'), '# W\n\n[out](../../../etc/passwd)\n'); write(repo, 'src2.md', '---\nsource: canon/withlink.md\n---\n# S2\n');
  const codes = run(repo).problems.map((x) => `${x.code}:${x.file}`).sort();
  for (const want of ['dead_anchor:anchor.md', 'front_matter:empty.md', 'missing_image:pic.md', 'missing_source:src.md', 'unknown_generator:gen.md', 'unsafe_link:src2.md']) assert.ok(codes.includes(want), `${want} in ${codes}`);
  assert.equal(codes.filter((c) => c === 'front_matter:empty.md').length, 2, 'an empty value and a repeated key');
  assert.ok(!codes.some((c) => c.startsWith('bad_id:1 bad')), 'a file name with spaces still gives an id'); 
  for (const f of ['empty.md', 'anchor.md', 'gen.md', 'src.md', 'pic.md', 'src2.md', '1 bad name!.md']) fs.unlinkSync(path.join(repo, 'qa-docs', f));
  write(repo, '한글.md', '# 한글 이름\n'); assert.ok(run(repo).problems.some((x) => x.code === 'bad_id' && x.file === '한글.md'), 'a file name with no usable id is refused with a reason'); fs.unlinkSync(path.join(repo, 'qa-docs', '한글.md'));
  // a page that is a link out of the folder, and a folder named *.md
  const outside = tmpdir('doc-groups-out-'); fs.writeFileSync(path.join(outside, 'secret.md'), '# Secret\n');
  fs.symlinkSync(path.join(outside, 'secret.md'), path.join(repo, 'qa-docs', 'leak.md')); fs.mkdirSync(path.join(repo, 'qa-docs', 'folder.md'));
  r = run(repo); assert.deepEqual(r.problems.map((x) => `${x.code}:${x.file}`), ['unsafe_page:leak.md'], 'a linked page out of the folder is refused; a folder is not a page');
  fs.unlinkSync(path.join(repo, 'qa-docs', 'leak.md'));
  // the label tie-break, and stale pictures removed from the site
  write(repo, 'b.md', '---\norder: 7\nlabel: Bravo\n---\n# B\n'); write(repo, 'a.md', '---\norder: 7\nlabel: Alpha\n---\n# A\n');
  fs.writeFileSync(path.join(repo, 'qa-docs', 'shot.png'), Buffer.from([1])); write(repo, 'shown.md', '# Shown\n\n![s](shot.png)\n');
  r = run(repo); assert.deepEqual(r.problems, []); const labels = r.manifest.groups[0].pages.map((x) => x.label);
  assert.ok(labels.indexOf('Alpha') < labels.indexOf('Bravo'), 'the same order: by label');
  const pic = path.join(repo, 'web', 'public', 'doc-assets', 'qa', 'shot.png'); assert.ok(fs.existsSync(pic));
  fs.unlinkSync(path.join(repo, 'qa-docs', 'shown.md')); run(repo); assert.equal(fs.existsSync(pic), false, 'a picture no page shows is gone from the site');
  // an edit's body change reaches the manifest
  write(repo, 'a.md', '---\norder: 7\nlabel: Alpha\n---\n# A\n\nNew text.\n'); assert.match(run(repo).manifest.groups[0].pages.find((x) => x.label === 'Alpha').body, /New text\./);
  // the real repository: the requirement column, the counter-examples, every command
  const real = build({ write: false }).manifest;
  const lessons = real.groups[0].pages.find((x) => x.slug === 'lessons');
  assert.match(lessons.body, /^\| H-001 \| 2026-12-13 \| quadrillion-corn \| [^|]+ \| L-01 \(Step 14\), L-02 \(Step 16\) \|$/m, 'each case with the requirement that answers it');
  assert.equal((lessons.body.match(/^\| D-\d+ \|/gm) ?? []).length, 13, 'the 13 counter-examples');
  const cmds = real.groups[1].pages.find((x) => x.slug === 'commands');
  assert.ok((cmds.body.match(/^\| `[a-z]/gm) ?? []).length >= 100, 'the command index is not empty');
  const { linkTarget } = await import('../../lib/link-target.mjs');
  assert.equal(linkTarget('javascript:alert(1)'), null); assert.equal(linkTarget('data:text/html,x'), null); assert.equal(linkTarget('//evil.example/x'), null);
  assert.deepEqual(linkTarget('#qa-lessons'), { href: '#qa-lessons', external: false }); assert.deepEqual(linkTarget('/motorio/', (p) => `/gamo${p}`), { href: '/gamo/motorio/', external: false });
  assert.equal(linkTarget('https://github.com/7bvcxz/gamo').external, true); assert.equal(linkTarget('relative.md'), null);
});
