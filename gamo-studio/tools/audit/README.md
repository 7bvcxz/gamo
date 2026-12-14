# Audit tools (Step 00)

Measurement only. None of them edits a game's source, writes under `docs/`, deploys or sends
input. `export_baseline.sh` exports into a temp folder, and both baseline tools make Godot rewrite
cache files in the checkout they run on (which is why that checkout must be a detached worktree).

| Tool | Measures | Verdict (exit code) |
|---|---|---|
| `baseline.sh <detached-checkout> <empty-out-dir> [project ...]` | Per Godot project: import ×2, editor load, the project's own documented headless suite, under a private `user://`. Counts engine `ERROR:` lines and leak warnings per log. Lists files the run left in the tree and files modified under the REAL user dirs | non-zero if any step or suite fails by the project's own rule, or a real user dir was written. Error and leak counts are an inventory, not a failure |
| `export_baseline.sh <detached-checkout> <empty-out-dir> [project ...]` | Per project: the `Web` preset exported twice into a temp folder; pack size and SHA-256 of both; whether they are identical; whether either equals the pack committed under `docs/` | non-zero if an export fails or produces no pack. "Not identical" and "not the committed pack" are findings, not failures |
| `census.sh <checkout> > census.tsv` | Lines matching time / physics / RNG / persistence / bridge APIs per project, shipped code vs tests+tools | none; the check is `diff` against `architecture/baseline-data/census.tsv` |
| `web_smoke.mjs <docs-root> <out-dir> [--deadline-ms N] [name ...]` | For each Godot build under `docs/` (a folder whose `version.json` names a pack): engine started, page not flat 1.5 s later, console/page errors, bytes transferred, off-machine requests (aborted) | non-zero if any build lacks an engine start or a non-flat page, or has a console error, a page error or an off-machine request |
| `web_smoke_selftest.sh <docs-root> <out-dir>` | That the smoke verdict can fail: an untouched copy passes; a truncated pack, missing engine files, a console error with the engine running, and an off-machine request each fail (the last two for that stated reason) | non-zero if the five do not come out that way |
| `baseline_selftest.sh <detached-checkout> <empty-out-dir>` | That the baseline verdict can fail: a clean run on the smallest project passes; a file deleted or modified under a FAKE real user dir during the run fails; a mistyped project name fails | non-zero if the four do not come out that way |

`PLAYWRIGHT_DIR=<dir holding node_modules/playwright>` is required by the two browser tools and
has no default. The Step 00 run used the install inside the `gamo-popcorn` worktree (Playwright
1.64.1); the version and the directory are written into `web_smoke.json`.

Reproduce the Step 00 baseline:

```bash
G=<repo root>; A=<artifact dir outside the repo>
git -C "$G" worktree add --detach "$A/checkout" 427335f8        # never a working checkout
"$G/gamo-studio/tools/audit/baseline.sh" "$A/checkout" "$A/baseline"          # ~26 min, sequential
"$G/gamo-studio/tools/audit/export_baseline.sh" "$A/checkout" "$A/export"       # ~1 min, after baseline.sh
"$G/gamo-studio/tools/audit/census.sh"   "$A/checkout" > "$A/census.tsv"      # seconds
export PLAYWRIGHT_DIR=<dir with node_modules/playwright>
node "$G/gamo-studio/tools/audit/web_smoke.mjs" "$A/checkout/docs" "$A/web_smoke"
"$G/gamo-studio/tools/audit/web_smoke_selftest.sh" "$A/checkout/docs" "$A/web_smoke_selftest"
D="$G/gamo-studio/architecture/baseline-data"
diff <(cut -f1-3 "$A/baseline/summary.tsv") <(cut -f1-3 "$D/summary.tsv")     # project, step, exit code
diff "$A/census.tsv" "$D/census.tsv"
```

What the tools cannot see (read before trusting a clean result)
- `baseline.sh`: `tree_writes.txt` is `git status`, so writes to ignored paths (`.godot/`,
  `test-results/`) are invisible, and a nested project's changes are also listed under its
  parent. `real_dir_writes.txt` lists files and directories modified under the real user dirs
  during the run by *anyone*; another session playing a game at the same time appears there too.
  A deletion shows as its directory, not as the file. It checks writes, not reads. In
  `engine_errors.tsv` the leak notice is counted under both `engine_errors` and `leaks`. Isolation is by `XDG_*` on Linux; `HOME` and `/tmp` are not redirected.
- `baseline.sh` must run on a detached worktree: `gunslinger/.godot` and `looproom/.godot` are
  tracked, and every import modifies them.
- `export_baseline.sh`: "identical" means two exports in one checkout with its cache, not
  clean-checkout reproducibility; it runs no deploy script, so loaders and hash names are untested.
- `web_smoke.mjs`: the verdict does not prove the frame is the game's own scene (see the header
  of the file), and no selftest case covers "engine up, wrong scene drawn"; `contact.jpg` is what a reviewer looks at. Loopback timings are not player load
  times. No input is sent.
- `census.sh`: regex line counts; its limits are listed in the header of the file.
- Run one heavy tool at a time on this host; the tools record load, but they do not wait for it.
