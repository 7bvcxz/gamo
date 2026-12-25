// A repository of its own that holds some of the games and their adapters as they lie in this checkout, committed: a test may change a
// game's files there and nowhere else.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { REPO_ROOT } from '../../src/core/paths.mjs';
import { tmp } from './tmp.mjs';

export function gameRepo(games) {
  const repo = tmp('gs-games-'); const git = (cwd, ...a) => execFileSync('git', ['-C', cwd, ...a], { encoding: 'utf8', maxBuffer: 1 << 28 });
  for (const [id, dir] of Object.entries(games)) {
    for (const f of git(REPO_ROOT, 'ls-files', '-co', '--exclude-standard', '-z', '--', dir, `gamo-studio/adapters/${id}`).split('\0').filter(Boolean)) {
      const from = path.join(REPO_ROOT, f); if (!fs.existsSync(from) || !fs.lstatSync(from).isFile()) continue;
      fs.mkdirSync(path.dirname(path.join(repo, f)), { recursive: true }); fs.copyFileSync(from, path.join(repo, f));
    }
  }
  git(repo, 'init', '-q', '-b', 'main'); git(repo, 'config', 'user.email', 'test@example.invalid'); git(repo, 'config', 'user.name', 'test'); git(repo, 'config', 'commit.gpgsign', 'false'); git(repo, 'add', '-A'); git(repo, 'commit', '-q', '-m', 'as they lie here');
  return { repo, git: (...a) => git(repo, ...a) };
}
