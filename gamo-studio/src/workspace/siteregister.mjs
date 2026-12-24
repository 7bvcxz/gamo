// The four places a game is registered on the repository's site, and its document page (root AGENTS.md, "새 게임을 추가하면 사이트에도 같은 커밋에서
// 등록한다"). One missing and nobody finds the game. Planned as edits of the files as they are; nothing is written here.
import fs from 'node:fs';
import path from 'node:path';
import { StudioError } from '../core/errors.mjs';

export const PLACES = Object.freeze({ list: 'web/app/page.jsx', docs: 'web/app/doc/page.jsx', card: 'web/components/content/WhatIsGamo.jsx', redirects: 'web/vercel.json' });
const pageOf = (id) => `web/app/${id}/doc/page.jsx`;
const read = (repo, f) => (fs.existsSync(path.join(repo, f)) ? fs.readFileSync(path.join(repo, f), 'utf8') : null);
const js = (s) => s.replace(/\\/g, '\\\\').replace(/'/g, "\\'");
const html = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/\{/g, '&#123;').replace(/\}/g, '&#125;');

const redirects = (t) => { try { return JSON.parse(t).redirects ?? []; } catch (e) { throw new StudioError('E_CHECK_FAILED', `${PLACES.redirects} cannot be read (${e.message}): mend it first`, { file: PLACES.redirects }); } };

/** Which of the five a game is in now: {list, docs, card, redirects, page}. */
export function registeredIn(repo, id) {
  const out = {}; for (const [k, f] of Object.entries(PLACES)) { const t = read(repo, f); out[k] = t !== null && (k === 'redirects' ? redirects(t).some((r) => r.source === `/${id}`) : t.includes(k === 'docs' ? `site('/${id}/doc/')` : `game('/${id}/`)); }
  return { ...out, page: read(repo, pageOf(id)) !== null };
}

/** Put `add` before the one place `anchor` names; a file that has none, or two, is not edited by guesswork. */
function before(text, anchor, add, file) {
  const at = text.split(anchor).length - 1; if (at !== 1) throw new StudioError('E_CHECK_FAILED', `${file} has ${at} of the place a game is added at (${JSON.stringify(anchor.slice(0, 60))}): add it by hand`, { file });
  return text.replace(anchor, () => add + anchor);
}

/** The files a registration changes: [{path, before, after}] (before null: a new file). A place that has the game already is left alone. */
export function planRegistration(repo, { id, name, blurb, question, approved = '' }) {
  const has = registeredIn(repo, id); const out = []; const edit = (file, f) => { const t = read(repo, file); if (t === null) throw new StudioError('E_CHECK_FAILED', `this checkout has no ${file}`, { file }); out.push({ path: file, before: t, after: f(t) }); };
  if (!has.list) edit(PLACES.list, (t) => before(t, '\n];\n\nfunction Home() {', `\n  {\n    name: '${js(name)}',\n    path: game('/${id}/'),\n    blurb: '${js(blurb)}',\n    extra: [{ href: site('/${id}/doc/'), label: '문서' }],\n  },`, PLACES.list));
  if (!has.docs) edit(PLACES.docs, (t) => { const start = t.indexOf("group: '게임별 문서'"); const end = t.indexOf('\n    ],', start); if (start < 0 || end < 0) throw new StudioError('E_CHECK_FAILED', `${PLACES.docs} has no list of the games' documents: add it by hand`, { file: PLACES.docs }); return `${t.slice(0, end)}\n      { href: site('/${id}/doc/'), label: '${js(name)} →' },${t.slice(end)}`; });
  if (!has.card) edit(PLACES.card, (t) => { const cards = [...t.matchAll(/ {8}<a className="card" href=\{game\('\/[a-z0-9-]+\/[^']*'\)\}>[\s\S]*?<\/a>\n/g)]; const last = cards.at(-1); if (!last) throw new StudioError('E_CHECK_FAILED', `${PLACES.card} has no card of a game: add it by hand`, { file: PLACES.card }); const at = last.index + last[0].length; return `${t.slice(0, at)}        <a className="card" href={game('/${id}/')}>\n          <b>${html(name)}</b>\n          <span>${html(blurb)}</span>\n        </a>\n${t.slice(at)}`; });
  if (!has.redirects) edit(PLACES.redirects, (t) => { const d = JSON.parse(t); const site = d.redirects.find((r) => /^https:\/\/[^/]+\/gamo\/[a-z0-9-]+\/$/.test(r.destination)); if (!site) throw new StudioError('E_CHECK_FAILED', `${PLACES.redirects} has no redirect of a game to follow: add it by hand`, { file: PLACES.redirects }); const base = site.destination.replace(/[a-z0-9-]+\/$/, ''); for (const s of [`/${id}`, `/${id}/`]) d.redirects.push({ source: s, destination: `${base}${id}/`, permanent: false }); return `${JSON.stringify(d, null, 2)}\n`; });
  if (!has.page) out.push({ path: pageOf(id), before: null, after: `'use client';\n\nimport React from 'react';\nimport { game, site } from '../../../lib/links.js';\nimport { DocShell } from '../../../components/DocShell.jsx';\n\n// A prototype's page says what it is trying to find out and what the answer is so far. The design stays in the game's own folder.\n${approved ? `// Approved by the owner: ${approved}\n` : ''}function Question() {\n  return (\n    <>\n      <h2>무엇을 확인하나</h2>\n      <p>${html(question)}</p>\n      <h2>지금까지의 답</h2>\n      <p>아직 없습니다. 사람이 해 본 뒤에 적습니다.</p>\n    </>\n  );\n}\n\nconst NAV = [\n  { group: '${js(name)}', items: [{ id: 'question', label: '무엇을 확인하나', render: () => <Question /> }] },\n  {\n    group: '링크',\n    links: [\n      { href: game('/${id}/'), label: '플레이 →' },\n      { href: site('/doc/'), label: '저장소 문서 →' },\n      { href: site('/'), label: '게임 목록 →' },\n    ],\n  },\n];\n\nexport default function Page() {\n  return <DocShell brand="${name.replace(/"/g, '&quot;')}" subtitle="POC" nav={NAV} home={game('/${id}/')} />;\n}\n` });
  return out;
}
