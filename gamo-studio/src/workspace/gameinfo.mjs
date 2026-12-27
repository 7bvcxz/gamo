// The two files that say what a game is to a person (root AGENTS.md, "새 게임"): game.toml holds its name and one sentence, ABOUT.md the
// question it is there to answer. HeyDive reads both from main and shows the game from them; a game without them still appears there, on
// hold and under its folder's name. Both lie in the game's own folder and neither is part of the game: Godot takes in no .toml and no .md,
// and a session copy leaves them out (sessioncopy.mjs), so registering a game does not make it another game than the one that was verified.
import fs from 'node:fs';
import path from 'node:path';
import { StudioError } from '../core/errors.mjs';

export const INFO_FILES = Object.freeze({ facts: 'game.toml', page: 'ABOUT.md' });
const read = (repo, f) => (fs.existsSync(path.join(repo, f)) ? fs.readFileSync(path.join(repo, f), 'utf8') : null);
/** A TOML basic string: what JSON writes, and DEL, which JSON leaves as it is. */
const toml = (s) => JSON.stringify(s).replace(/\u007f/g, '\\u007f');
/** Words as words: nothing in them becomes a heading, a list, a link or a tag. */
const md = (s) => s.replace(/[\\`*_[\]<>|#]/g, '\\$&').replace(/^(\s*)([-+]|\d+[.)])(?=\s)/, (_m, a, b) => `${a}${b.slice(0, -1)}\\${b.slice(-1)}`);

/** Which of the two a game has: {facts, page}. A game.toml without a name or a sentence is no registration. */
export function registeredIn(repo, dir) {
  const t = read(repo, `${dir}/${INFO_FILES.facts}`); const says = (k) => new RegExp(`^${k} *= *"(?:[^"\\\\]|\\\\.)+"`, 'm').test(t.split(/^\[/m)[0]);
  return { facts: t !== null && says('name') && says('blurb'), page: read(repo, `${dir}/${INFO_FILES.page}`) !== null };
}

/** The files a registration writes: [{path, before, after}]. One that is there is left alone; a game.toml that says less than it must is mended by hand. */
export function planRegistration(repo, { id, name, blurb, question, approved = '' }) {
  const has = registeredIn(repo, id); const out = []; const facts = `${id}/${INFO_FILES.facts}`;
  if (!has.facts) {
    if (read(repo, facts) !== null) throw new StudioError('E_CHECK_FAILED', `${facts} is there without a name and a blurb: add them by hand`, { file: facts });
    out.push({ path: facts, before: null, after: `name = ${toml(name)}\nblurb = ${toml(blurb)}\n` });
  }
  if (!has.page) out.push({ path: `${id}/${INFO_FILES.page}`, before: null, after: `# ${md(name)}\n\n${md(blurb)}\n\n## 무엇을 확인하나\n\n${md(question)}\n\n## 지금까지의 답\n\n아직 없습니다. 사람이 해 본 뒤에 적습니다.\n${approved ? `\n## 승인\n\n소유자가 승인한 곳: ${/^https?:/.test(approved) ? approved.replace(/^(\S+)(.*)$/, (_m, u, rest) => `<${u}>${md(rest)}`) : md(approved)}\n` : ''}` });
  return out;
}
