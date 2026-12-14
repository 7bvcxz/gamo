# Step 03 — independent review and resolution

The review was done by a fresh agent context (same model family; launched by the designer's
session; it did not write the code). It reviewed commits `28aa57f3` and `93a9afd7` from its own
clean checkout, re-ran bootstrap, both suites and the acceptance script, seeded failures and
mutations, and wrote probes. Its archive (report, probes, logs, its acceptance run) is copied to
`~/Workspace/gamo-studio-artifacts/step03/review/` with its own `SHA256SUMS` (verified after
copying).

Verdict: **not met** (BLOCKER 1, HIGH 3, MEDIUM 8, LOW 10). Every finding is resolved below. Each
fix has a test, and each such test was shown to FAIL when that one fix is reverted in a scratch
copy (`~/Workspace/gamo-studio-artifacts/step03/fix_mutations/`: `revert_mutations.py`, its
output `revert_mutations.json` — 14 of 14 caught — and the two integration reverts
`revert_F-M1_old_doctor.txt`, `revert_F-L6_unique_id.txt`).

## Resolution

| Finding | Fix | Test (fails when the fix is reverted) |
|---|---|---|
| F-B1 templates replaceable through the run's link | the linked `export_templates` folder is 0555 too; `verifyRunTemplates` re-hashes the run's templates immediately before every `exportWeb` (refuses on mismatch); provisioning repairs | unit `T-ISO-TPL through a run's own link` (rename, mkdir, unlink, overwrite, create through the link: EACCES; chmod attack caught before export) |
| F-H1 dirty patch silently not applied inside another work tree | `git apply` runs with `GIT_CEILING_DIRECTORIES` = the stage's parent; afterwards every tracked path the patch names must have the working tree's bytes in the copy, or the copy aborts | unit `F-H1` (content checked; destination inside another repository) |
| F-H2 deletion of a whole scanned root missed | `watchRealDirs` records which roots existed; `watchChanges` reports a root that is gone; the watch starts 100 ms early (coarse kernel timestamps — found while fixing: a change in the first milliseconds could carry an earlier mtime) | unit `NEGATIVE (F-H2)` |
| F-H3 I2, I3, I19b, I1b without failing controls | negative trees for I2 (keep-list drift), I3 (a symlinked folder the deploy loop sees), I19b (shared custom dir); I1b removed (could not fail); the `gamo-studio/project.godot` case now asserts I1, I2, I3 and I4 | unit `NEGATIVE (F-H3) …` ×3 |
| F-M1 doctor passes while Playwright has no browser | doctor asks Playwright for `executablePath()` (honours `PLAYWRIGHT_BROWSERS_PATH` and `XDG_CACHE_HOME`), checks the executables and `INSTALLATION_COMPLETE`, reads revisions from `playwright-core/browsers.json` and compares them with the pins | integration `NEGATIVE (F-M1)` (asserts the reason, not only the failure) |
| F-M2 inventory lacks §7 facts | per project: `user_dirs` (real folders, `~`-relative), `deploy` command (root games and nested `tools/deploy.sh`), `env_knobs` and `engine_meta_keys` from a static scan of its scripts; inventory schema `/2` | unit `the inventory carries the §7 facts` |
| F-M3 dangling symlink accepted; `..foo` refused | a dangling link component is refused; containment compares path segments | unit `F-M3` |
| F-M4 acceptance script did not compare the inventories | it extracts both `inventory_sha256` and fails on a difference | acceptance run |
| F-M5 `run.clean` deletes live runs | each run manifest records its owner (pid and start time); live runs are never removed and are listed in `skipped_live` | unit `runs are isolated …` |
| F-M6 tracked dirty files unchecked; stale stage reused | tracked paths named by the patch are stat-checked before and after and compared by content; a leftover stage is removed first and the stage is always cleaned up | unit `F-M6` |
| F-M7 export filter differs from Godot | `?` is one character, matching ignores case (the reviewer's real-export cases) | unit `F-M7` |
| F-M8 identity hashes machine paths | the engine part of identity is version, binary SHA-256 and template hashes only | unit `F-M8` |
| F-L1 empty lock never stale; `null === null` alive | an empty lock older than 2 s is stale; a holder without a start time is never alive | unit `F-L1` |
| F-L2 `serveDir` prefix check and crash on a bad escape | segment containment; malformed escape → 400 | unit `F-L2` |
| F-L3 leaks ignored | Godot steps fail on leak warnings unless the caller passes `allowLeaks` | integration (sandbox export asserts 0 leaks) |
| F-L4 host-dependent integration tests | doctor's memory `warn` is reported, not failed; real-folder changes fail only for the sandbox's own folders or a deleted root, others are reported | integration |
| F-L5 symlinked folders | I3 runs deploy-web.sh's two loop lines with bash (`ROOT` passed in the environment) instead of modelling them | unit `NEGATIVE (F-H3, F-L5)` |
| F-L6 export not reproducible | `unique_id` on the sandbox's node | integration: two session copies, each imported from scratch, export the same pack (without `unique_id`: `42191f2c…` vs `75c220d0…`) |
| F-L7 doctor only warned off Linux | `platform` fails off Linux (isolation depends on Linux facts) | — (one host) |
| F-L8 resource limits not applied | heavy-job admission and the memory check belong to the launcher: recorded for Step 05 (the gateway takes the host-wide heavy slot for imports and checks memory before a session) | Step 05 |
| F-L9 `.gitignore` misses secrets | `.npmrc`, `*.pem`, `*.key`, `id_rsa*`, `id_ed25519*` | — |
| F-L10 discovery limits; id uniqueness | no depth limit; only the root `docs/` is skipped; new invariant I5 (ids unique) | unit `discovery walks without a depth limit…`, `NEGATIVE … I5` |

## Review report (unedited; SHA-256 `9a77d5e9ec7a19564c593500ff93ddb61ab9e524753da467cb9990d32d69808a`)

# Independent review: GAMO Studio Step 03 (#199), commits 28aa57f3 + 93a9afd7

Reviewer: fresh agent context. I did not write this code. Review date: 2026-12-14 (UTC).
Reviewed: a clean detached worktree of `93a9afd7` at
`/home/merti/Workspace/gamo-studio-review/step03/gamo`, created for this review and removed at the end. I did
not use the designer's live worktree. The diff `a5d33b06..93a9afd7` touches only `gamo-studio/`
(47 files; `git diff --stat a5d33b06..93a9afd7 -- . ':!gamo-studio'` is empty).

## Verdict

**Not met.** One exit criterion (T-ISO-TPL) is false as worded: the templates can be replaced
through a run's private home. Three HIGH findings also affect the step's own guarantees, and in
each case the test that should catch the problem does not:
- dirty patches are silently dropped;
- the deletion of a whole scanned real folder is missed;
- the deploy and keep-list invariants have no control test that fails.

All four are small fixes. With F-B1 and F-H1–F-H3 corrected, and their tests shown to fail on
the old code, I would expect "met after listed non-blocking corrections". Everything else in the
acceptance passed when I re-ran it myself. Details are below.

Counts: **BLOCKER 1 · HIGH 3 · MEDIUM 8 · LOW 10**.

## What I ran (all under `/home/merti/Workspace/gamo-studio-review/step03`, `GAMO_STUDIO_HOME=…/step03/home`)

I recorded the load before every heavy run (`runs-log/load_*.txt`, `uptime; free -m`). The load
average stayed between 0.6 and 2.6. MemAvailable stayed around 18–19 GB. Swap was 8187/8191 MB
used the whole time (the host state; see `~/Workspace/tools/memory/STATUS.md`). I ran one heavy
job at a time.

| # | Command | Result |
|---|---|---|
| 0 | `git worktree add --detach …/step03/gamo 93a9afd7` | clean checkout |
| 1 | `gamo-studio/bootstrap.sh` | exit 0; `npm ci --ignore-scripts` added 7 packages; doctor reported 19/19 pass (`runs-log/bootstrap.out`) |
| 2 | `npm test` | 35/35 pass (`runs-log/unit.out`) |
| 3 | `npm run test:integration` with content snapshots of the real user folders (`tools/acceptance/realdirs.mjs`) before and after | 4/4 pass; real folders byte-identical (150 files); no new file under the real `$HOME` from Godot or Chromium (checked `find ~ -newer marker`; only unrelated daemons and the npm log) |
| 4 | `tools/acceptance/clean_checkout.sh 93a9afd7 …/acceptance_93a9afd7` | exit 0; steps identical to the designer's evidence; `real user folders: unchanged (150 files)` |
| 5 | The designer's evidence `…/gamo-studio-artifacts/step03/clean_checkout_93a9afd7/` | `sha256sum -c SHA256SUMS` OK; the steps match my run; the screenshot shows the sandbox (tick counter and square); the inventory hash `98fb7665…` equals mine; the identity `124e6be49e5b` equals mine, from a different checkout path |
| 6 | Mutation: a runtime `SCRIPT ERROR` seeded in `reference/sandbox/main.gd` | the integration test **fails** (`run_headless` exit_code 0, script_errors 1). Godot exiting 0 after a SCRIPT ERROR is caught |
| 7 | Mutation: the sandbox draws nothing | the integration test **fails** (`page is flat (1 colours)`). The Web smoke is not satisfied by the boot splash |
| 8 | Mutation: `gameEnv` leaks the parent `XDG_DATA_HOME`, pointed at a fake "real" home | the integration test **fails** (`a real user folder changed`) |
| 9 | 15 + 5 seeded source mutations against `npm test` (`probes/mutations.py`, `mutations2.py`) | 14 caught. **Not caught:** I2 neutralised, I3 neutralised, I19b neutralised, I1b neutralised, and "dirty patch never applied" (M1 survives harmlessly because I1 still fires) |
| 10 | Probes P1–P4, P8, P15, P17, doctor/XDG, serveDir, export filters vs a real Godot export, stale stage, symlinked game | see findings; outputs are in `probes/*.out` |

## Acceptance clauses and exit criteria

| Clause / criterion | Status | Evidence |
|---|---|---|
| One-command setup and doctor report | MET (with F-M1) | Run 1; `bootstrap.sh` exits with doctor's verdict. Doctor can falsely pass the browser check (F-M1) |
| Pinned toolchain, lockfiles, version | MET | `toolchain.json`; the lockfile has integrity hashes for all 7 packages, all from registry.npmjs.org, no install scripts; `npm ci --ignore-scripts`; `gstudio --version` → 0.1.0. Node is pinned only as `>=22` (tested 24.20.0) |
| Folder layout; .gitignore for large artifacts and secrets | MET (LOW F-L9) | `gamo-studio/.gitignore` covers `.godot`, `node_modules`, runs, artifacts, `.env*`, `*.token`; it does not cover `.npmrc` or keys |
| Cross-platform path handling | PARTLY | `node:path` and `/`-ids are fine. Real-dir and template locations are Linux-only, and doctor only *warns* off Linux (F-L7) |
| Discover root and nested projects via manifest, explicit opt-in, Studio fixtures distinguished from games | MET / PARTLY | 12 projects found = `git ls-files` and `find`; kinds correct; adoption only through `adapters/<id>/studio.json` (mutation M10 caught). The manifest lacks fields that ADAPTER_CONTRACT §7 requires (F-M2) |
| Never a root Studio `project.godot` | MET | I1 plus a negative test (N5 caught) |
| Test deploy discovery, site-build kept dirs, per-game save namespace | **PARTLY** | I2, I3 and I19b run only positively on the real repo; neutralising each one fails no test (F-H3). I19 has a negative test |
| Isolated temp workspaces, per-run ids, cleanup, resource limits | PARTLY | Runs, ids and `run.clean` budgets work. `run.clean` deletes a live run (F-M5); no lease or memory admission is wired into any launcher (F-L8, staged to Step 05 by ROADMAP) |
| No external service or runtime dependency unless justified | MET | ajv (registry), playwright (browser smoke) |
| Tiny reference project under Studio; clean-checkout bootstrap, headless load, local Web export and smoke | MET | Runs 3, 4, 6, 7. The export is not reproducible (F-L6) |
| Deterministic project inventory | MET (acceptance check weak, F-M4) | Same `inventory_sha256` in 5 runs across 2 checkouts. Unit test M5 is caught |
| Reference project builds independently | MET | From a session copy, in a private run |
| Legacy game discovery unaffected | MET | All invariants pass on the real repo; only `gamo-studio/` changed. Drift detection is weaker than claimed (F-H3, F-L5) |
| No real save touched | MET for these runs; detection has a hole | Content snapshots unchanged (runs 3 and 4). `changedSince` misses a deleted scanned root (F-H2) |
| T-PROV-002 | MET as defined; §8 dirty-copy path broken (F-H1) | Unit test passes; identity is equal across my checkout and the designer's |
| T-ISO-CROSS | MET (library level) | `isolation.test.mjs`: a real Godot probe writes into a fake real Motorio dir; the write is reported and attributed |
| T-ISO-HOME | MET | Same test; the `$HOME` write lands in the private home |
| **T-ISO-TPL** "templates cannot be modified through the private home" | **NOT MET** | F-B1 (P3) |
| Discovery invariants unchanged | MET | I1–I4, I19, I19b, S1 pass on the real repo |
| Doctor reports the Godot binary hash, the templates and the Playwright pin | MET (reported, not pinned) | `bootstrap.out` has the binary SHA-256 `f85bbc6b…`, both web template hashes, Playwright 1.64.1, and browser revision 1248, which matches `playwright-core/browsers.json` |

## Findings

### BLOCKER

**F-B1 — T-ISO-TPL is bypassable: the templates can be replaced through a run's private home without chmod.**
`src/workspace/home.mjs:51,64`. Only `toolchain/export_templates/<ver>/` is set to 0555. Its
parent `toolchain/export_templates/` stays 0775, and each run's
`env/data/godot/export_templates` is a symlink to that writable parent. Through the link, a run
can rename `4.7.stable` away and create a new `4.7.stable` with any content. Probe
`probes/p1_p2_p3.mjs` shows this: a direct overwrite gives `EACCES`, but
`rename_and_replace_through_link: succeeded`, and the run then reads
`TAMPERED web_nothreads_release.zip`. The copy is shared by every run in the home, so a concurrent
run's export would also read it. Repair happens only at the next `createRun`. The docstring claim
"a tampered template never reaches the next export unnoticed" (`home.mjs:35`) is therefore false
for any export later in the same run or in a concurrent run.
The unit test's "through a run" part creates the run with `templates: false` and asserts `null`
(`tests/unit/workspace.test.mjs:113-114`), so it never exercises the link.
**Fix:** make the link target itself read-only. Either chmod `toolchain/export_templates` to 0555
too, or link the version dir rather than its parent. Also verify the template hashes immediately
before each export (or after each session) rather than only at provisioning. Extend the test to
rename, unlink and create through the run's link path.

### HIGH

**F-H1 — Dirty session copies silently drop the patch when the destination is inside any git work tree, and no test checks that the patch is applied.**
`src/workspace/sessioncopy.mjs:65` runs `git apply` with `cwd: stage`. Inside an enclosing
repository (for example a home under `gamo-studio/.runs/`, which `gamo-studio/.gitignore`
anticipates), git resolves the patch paths against that repository and ignores them. It exits 0.
Probe `p4_dirty_in_repo.mjs` shows this: outside a repo the copy has `DIRTY EDIT`; inside one the
copy has `committed`, while `patch_sha256` is still recorded. The session tests committed code
while its identity says it includes the user's patch.
The T-PROV-002 dirty test passes for the wrong reason
(`tests/unit/sessioncopy.test.mjs:60-61`): its tree hash changes because of the *untracked* file.
Mutation M12 (patch never applied) passes all tests.
**Fix:** run `git apply` with `GIT_CEILING_DIRECTORIES` set to the stage's parent, or use
`--directory`/`--unsafe-paths` with a git dir of `/dev/null`. Then assert that every path in the
patch's `--numstat` has the working tree's bytes in the copy. Add a test that checks the patched
content, and one with the destination inside a repo.

**F-H2 — The real-dir check misses the deletion of a whole scanned folder (T-01 "incl. deletions", T-ISO-REALDIR).**
`src/workspace/home.mjs:120-128`. `changedSince` lstat()s each root and silently returns when the
root is gone. Corn's custom dir (`~/.local/share/quadrillion-corn`) is itself a root, and so are
`~/.local/share/godot`, `~/.config/godot` and `~/.cache/godot`. `rm -rf` of any of them is
reported as "no change". Probe P1: after the whole fake Corn dir is deleted, `changedSince`
returns `[]`.
The unit test only deletes a file inside a directory (`workspace.test.mjs:73-83`). This is the
function the integration test, and later the Step 05 launcher, rely on. The acceptance script's
content snapshot would catch the deletion; the library check would not.
**Fix:** take an existence (or content) snapshot of every root before the session and compare
after. Add the whole-dir deletion case to the selftest.

**F-H3 — The deploy and site-build invariants have no failing control.**
I neutralised each check in turn (`probes/mutations*.out`):
- I2 (keep-list equals games + nested + engine, `invariants.mjs:33`): no test fails;
- I3 (deploy loop equals games, `:20`): no test fails;
- I19b (distinct custom user dirs, `:43`): no test fails;
- I1b (`:15`): no test fails, and it cannot fail by construction, because `discover` never
  classifies `gamo-studio` as a game.

The issue explicitly asks to "test existing deploy discovery, site build kept dirs and per-game
save namespace". `gamo-studio/TESTS.md` says "A check that cannot fail is not a check". The
negative test for `gamo-studio/project.godot` would trip I2 and I3, but it asserts only `I1*`
(`workspace.test.mjs:43-47`).
**Fix:** add negative trees that fail I2 (a project the keep-list sees and Studio does not, or the
reverse), I3 and I19b. Assert the specific ids. Delete I1b or make it meaningful.

### MEDIUM

- **F-M8 — Build identity embeds absolute machine paths, so it is not a function of content.**
  `src/workspace/engine.mjs:27` returns `binary` and `templates_dir`, and
  `sessioncopy.mjs:132` hashes the whole engine object. Probe P8: with the same binary bytes and
  the same template hashes, a different binary path gives `5d92d93f…` against `d9f654a5…`, and a
  different data home gives `59d0cc8b…`. If the Step 05 launcher computes `engineIdentity` with
  the session env (the private data home), every run gets a different identity. That contradicts
  the point of `normaliseLaunch` (re-review N-10) and §8's list, which names version, binary
  SHA-256 and template hashes, not paths. The error goes in the safe direction (false
  "different", never false "same"), and nothing in Step 03 computes identity from a session env
  yet, which is why this is MEDIUM. The unit T-PROV-002 test uses a synthetic engine without
  paths, so it cannot see this. **Fix:** hash only `{version, binary_sha256, templates}`. Keep the
  paths in the run manifest. Add a test that uses `engineIdentity()` with two different envs.

- **F-M1 — Doctor reports `playwright browsers: pass` while Playwright cannot find a browser.**
  `src/workspace/doctor.mjs:31` looks in `PLAYWRIGHT_BROWSERS_PATH || ~/.cache/ms-playwright`.
  Playwright itself uses `$XDG_CACHE_HOME/ms-playwright` when that variable is set, and
  `bootstrap.sh --install-browsers` installs there. Probe: with `XDG_CACHE_HOME=<empty>`, doctor
  exits 0 with status pass, while `chromium.executablePath()` points at a file that does not exist
  (`probes/p_doctor_xdgcache.out`). Doctor also checks only that the directory exists, not
  Playwright's installation-complete marker.
  **Fix:** ask `playwright-core` for `executablePath()` and the registry location, then check that
  the file exists. Derive the revisions from `browsers.json` instead of duplicating them in
  `toolchain.json`.
- **F-M2 — The project manifest lacks fields that ADAPTER_CONTRACT §7 requires of
  `workspace.inventory`:** the deploy command (`./deploy-web.sh <game>` or the wrapper; for
  example `momonium/experiments/tools/deploy.sh` exists), and the resolved real user-dir path(s)
  (only the custom dir *name* is given). Environment knobs and Engine-meta keys are also absent,
  with no place for them yet (`discover.mjs:34-40`; see `inventory_1.out`). ROADMAP assigns §7 to
  Step 03. **Fix:** add these fields, or record in DECISIONS.md which ones are deferred to the
  adapters of Step 07.
- **F-M3 — `resolveWithin` accepts a dangling symlink that points outside the roots.**
  `src/core/paths.mjs:18-20`. A missing leaf is re-appended without following the link. Probe P2:
  `resolveWithin('dangling', [root])` is accepted, and writing to the returned path creates a file
  *outside* the root. ADR-0008 states this is "implemented in Step 03 … with tests". The test
  claims "refuses … symlink escape" but only covers existing link targets. Separately,
  `rel.startsWith('..')` also refuses legitimate names such as `..foo`. Nothing in Step 03 calls
  this function yet.
  **Fix:** lstat each component and follow links with readlink even when the target is missing,
  or refuse any symlink component. Compare path segments, not a string prefix.
- **F-M4 — `clean_checkout.sh` claims "the inventory twice (it must be identical)" but never
  compares them** (`tools/acceptance/clean_checkout.sh:29-30,42-44`; TESTS.md repeats the claim).
  The hashes did match (`98fb7665…`), but the script's verdict would not change if they did not.
  **Fix:** extract `inventory_sha256` from both outputs and fail on a difference.
- **F-M5 — `run.clean` / `cleanRuns` deletes runs that are in use.** `home.mjs:96-108` consults
  neither the lease nor liveness. Probe P15: a live run with an in-progress artifact is removed by
  `keepLast: 0`. A size budget smaller than the newest run removes the run that was just created.
  **Fix:** skip runs whose holder is alive in the lease (register runs there), or record a pid
  plus start time in each run manifest.
- **F-M6 — "A file changed while copying aborts the copy" is enforced only for untracked files.**
  Tracked dirty files are read by `git diff` (`sessioncopy.mjs:64`) with no before/after check, so
  a tracked file that is being edited can be captured half-written. A `<dest>.stage` left by an
  interrupted copy is also reused: probe `p_stale_stage.mjs` shows a "clean copy of a commit"
  (`dirty: null`) containing `stale_from_interrupted_copy.gd`, which is not in the commit.
  **Fix:** stat the files named by the patch before and after. Refuse an existing stage directory
  (or `rm` it first), and clean the stage up on failure.
- **F-M7 — The session copy's export-filter matching differs from Godot's.**
  `sessioncopy.mjs:20` turns `?` into a regex quantifier and matches case-sensitively. A real
  Godot 4.7 export of a probe project (`p_godot_filter.mjs`) shows Godot excluding `abxc.gd` for
  `ab?c.gd` and `CASE/upper.gd` for `case/*`. Studio keeps both, and it *removes* `ac.gd`, which
  Godot ships. Exact names agree (Godot does not match bare names in subfolders). No current game
  filter uses `?` or relies on case, so today's effect is nil. **Fix:** translate `?` to `.`, match
  case-insensitively, and add the probe's cases as a test against a real export.

### LOW

- **F-L1 — The lease lock never recovers after a crash.** A crash between `openSync('wx')` and
  `writeSync` leaves an empty `lease.json.lock`; `withLock` cannot parse it, never treats it as
  stale, and every acquire throws after 5 s, forever (probe P17). On a host without `/proc`,
  `alive()` is `null === null`, so no holder is ever reaped (`lease.mjs:9-21`). Treat an
  unparseable lock older than a few seconds as stale.
- **F-L2 — `serveDir` has a string-prefix containment check and can crash.** `src/runtime/web.mjs:14-16`
  uses a prefix check: `/..%2fweb-secret/secret.txt` is served from the sibling folder
  `web-secret` (200, probe `p_servedir.out`). A malformed escape (`/%E0%A4%A`) throws an uncaught
  `URIError` that would kill the Studio process, and the request hangs. The server is loopback
  only. Use `path.relative` containment and catch the decode error, answering 400.
- **F-L3 — Godot log scan ignores leaks.** `scanLog` counts "leaked at exit" but `ok` ignores it
  (`src/runtime/godot.mjs:26`). Root AGENTS lessons say to treat leak warnings in tests as
  failures. The sandbox has 0 leaks today; assert that.
- **F-L4 — The integration tests depend on the host.** The doctor test requires `pass`, so a
  memory warning (<3000 MB available) fails it (`tests/integration/workspace.test.mjs:21-24`). The
  real-dir assertion fails on *any* write to the three shared Godot dirs by another session (for
  example `~/.config/godot/editor_settings-4.7.tres` was modified at 13:27 today by something
  outside these runs), whereas ADR-0008 fails a session only for its own game.
- **F-L5 — I3's model of `deploy-web.sh` misses symlinked directories.** It models the bash loop
  with `isDirectory()`, which excludes symlinks; the real `"$ROOT"/*/` glob includes them. Probe
  `p_symlink_game.sh`: bash deploys `alpha, beta`, Studio sees only `alpha`, and no invariant fails
  (kept-dirs shares the blind spot). Run the real loop with bash, or count symlinks.
- **F-L6 — The reference export is not reproducible.** The sandbox `main.tscn` has no `unique_id`
  (root AGENTS lesson 2026-10-25). Two exports of the same source gave different PCKs
  (`b1b1b625…` vs `813cbbb8…`), differing in `node_ids`. The Web pack hash in build identity
  (§8, Steps 05 and 07) will then never repeat. Add `unique_id` before Step 05.
- **F-L7 — Only Linux is really supported, but doctor only warns elsewhere.** `realUserDirs` and
  `realTemplateDir` hard-code the Linux XDG defaults; the lease depends on `/proc`; doctor reports
  only `warn` off Linux, so bootstrap exits 0. Isolation-bearing commands should fail closed on
  unsupported platforms.
- **F-L8 — Resource limits are not applied to heavy jobs.** No launcher path (`runtime/godot.mjs`,
  `runtime/web.mjs`) takes the heavy lease or checks memory; the integration test runs an export
  and a browser unconditionally. Godot logs have no size bound. ROADMAP stages this to Step 05;
  record it there.
- **F-L9 — `.gitignore` misses some secret files.** It covers `.env*` and `*.token` but not
  `.npmrc` (npm tokens; npm is new in this step), `*.pem`, `*.key` or `id_*`.
- **F-L10 — Discovery has unexplained limits.** `discover` stops at depth 4 and skips any folder
  named `docs` at any depth (`discover.mjs:13,16`), not only the root `docs/`. Neither limit is
  documented or reported. A duplicated project id (`alpha/lab` and a top-level `alpha-lab`) is
  only caught incidentally by I2's set comparison (probe `p_ids_filters.out`). Add an explicit
  id-uniqueness invariant.

## What holds up well (checked, not assumed)

- Clean-checkout bootstrap, unit and integration tests, and the acceptance script all reproduce.
- The evidence checksums verify.
- Headless SCRIPT ERROR detection, the flat-page Web smoke and the leaked-env detection each
  **fail** when I seeded the defect.
- No Godot, Chromium or `godot --version` call wrote to the real `~/.local/share/godot`,
  `~/.config/godot`, `~/.cache/godot`, Corn's custom dir or the real `$HOME` during my runs.
- The inventory is deterministic across checkouts.
- Identity is equal across checkout paths on this machine.
- Nothing under `gamo-studio/` is discovered as a game, and nothing changes a game's export.

## Files kept

`probes/` (probe sources and their outputs), `runs-log/` (load records, test outputs, real-dir
snapshots), `acceptance_93a9afd7/` (my run of the acceptance script). Checksums are in
`SHA256SUMS`. The worktree, temporary homes and scratch were removed after the review.
