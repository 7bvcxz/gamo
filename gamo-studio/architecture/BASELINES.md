# GAMO Studio — Baselines (Step 00)

The reference state of every project before Studio touches anything. A later step that claims
"no regression" compares against this file and `baseline-data/`.

- **Commit:** `427335f8b2c2e1a64b88c78c92c386a4c1d4e0c5` (`origin/main`, 2026-12-14)
- **Host:** AMD Ryzen 7 H 255 (16 threads), 58,017 MiB RAM, Linux 6.8.0-138, Godot
  `4.7.stable.official.5b4e0cb0f`, Node v24.20.0, Playwright 1.64.1 (from the `gamo-popcorn`
  worktree's install; recorded in `web_smoke.json`), Chromium 156.0.8078.4 headless with software
  GL — **not a phone, not a GPU**
- **Checkout used:** the detached worktree `~/Workspace/gamo-studio-baseline` (after the runs it
  carried four modified tracked files, all Godot caches of gunslinger and looproom, described in §2
  and §3b). It was removed on 2026-12-17 when the workspace was tidied; the same checkout is
  `git worktree add --detach <path> 427335f8`
- **Isolation:** `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` redirected into the artifact
  folder. After the run the real folders were searched for files modified during it:
  **0 files** under `~/.local/share/godot`, `~/.config/godot`, `~/.cache/godot` and
  `~/.local/share/quadrillion-corn` (`baseline-data/env.txt`, `real_dir_writes.txt`). The tool
  version of these two runs listed files only, so by itself it could not have seen a deletion;
  the reviewer searched the same folders for files **and directories** modified in both run
  windows and found none, which covers deletions. The tool now includes directories and has a
  negative control (`baseline_selftest.txt`). It checks writes, not reads, and it cannot tell
  another session's writes from the tool's.
- **Bulk artifacts** (about 90 MB: logs of both runs, screenshots, exported packs, selftests) are
  outside the repository at `~/Workspace/gamo-studio-artifacts/step00/`; they are hashed in
  `baseline-data/artifacts.sha256` (paths relative to that folder).

Kinds of statement used below, as defined in `AUDIT.md` §1: **measured** (run in this step on the
audited commit, isolated, result files kept), **historical** (reported earlier by the game's own
log or issue, not re-run here), **not measured**.

## 1. Summary

| Check | Result | Kind |
|---|---|---|
| Import ×2 + editor load, 11 projects | 33 / 33 exit 0, 0 `SCRIPT ERROR` lines; run twice | measured |
| Each project's own headless suite, 10 projects (nowhere has none) | 10 / 10 pass **by each project's own rule**, in both runs. Motorio's logs carry engine `ERROR:` lines and leak warnings that its rule does not count (§2) | measured |
| Real user directories written by the run | 0 files (tool, run 2); 0 files or directories in both run windows (reviewer's check) | measured |
| Tree left clean by the runs | **No**: the headless baseline modifies 2 tracked files (gunslinger, looproom `.godot/editor/filesystem_cache10`), the export 2 more (`.godot/exported/133200997/file_cache` in the same two projects) | measured |
| Web export from source, 11 projects, twice each | 22 / 22 exports succeed, 0 engine errors; each pair byte-identical; 6 of 11 equal the committed pack (§3b) | measured |
| Web build committed in `docs/`, 11 builds, served locally | 11 / 11: engine started, non-flat page, 0 console errors, 0 page errors, 0 off-machine requests | measured |
| The tools' verdicts can fail | smoke: untouched copy passes; truncated pack, missing engine, a console error with the engine running, and an off-machine request each fail. Baseline: clean run passes; a deleted or modified file under a (fake) real user dir and a mistyped project name each fail | measured (`web_smoke_selftest.txt`, `baseline_selftest.txt`) |
| Corn full playability gate (unit + deploy check + 18 browser runs) | 20 / 20 entries pass, 7,156 s | **historical** (§4) |
| Other games' browser suites; native runs with a renderer; memory; frame time | — | not measured (§4) |

## 2. Headless baseline per project (measured, two runs)

The command per project is the one its own documentation gives; `tools/audit/baseline.sh` adds
isolation, timing, the log and the counts. Run 1: 10:01–10:27 UTC (first version of the tool).
Run 2: 11:03–11:29 UTC (corrected tool; it is the run the files `summary.tsv`, `env.txt`,
`engine_errors.tsv` describe; run 1 is kept as `summary_run1.tsv`, `env_run1.txt`). Load average
1.2–3.1 in both; swap 7.6 (run 1) to 8.1 (run 2) of 8.2 GB used, i.e. the machine was not busy
but had almost no free swap.

| Project | Version | Suite command | Result (same in both runs) | Suite seconds, run 1 / run 2 |
|---|---|---|---|---|
| quadrillion-corn | 0.1.12 | `tests/run.sh` | 36 / 36 (35 unit files + boot of the main scene for 120 frames) | 62 / 63 |
| motorio | 1.0.45 | `godot --headless --script res://tests/test_*.gd`, one process per file | 163 / 163 files exit 0 without `SCRIPT ERROR` | 473 / 478 |
| momonium | 0.85.0 | `tools/check.sh` (import, editor load, unit + integration) | 891 cases, 0 failed, 133,986 checks, 128 files | 139 / 140 |
| momonium/experiments | 0.101.0 | `tools/check.sh` | 163 cases, 0 failed, 27,340 checks, 29 files | 31 / 32 |
| popcorn-glory | 0.48.1 | `tools/check.sh` (+ its render check) | 354 cases, 0 failed, 24,130 checks, 31 files | 736 / 730 |
| windup | 0.12.1 | `tools/check.sh` (+ smoke) | 75 cases, 0 failed, 665 checks, 19 files; smoke `ok: true` | 26 / 27 |
| bubble-wrap-empire | 0.5.0 | `--script res://tests/test_sim.gd` | pass (`FAILS: 0`) | 1 / <1 |
| snowball-relay | 0.5.0 | `--script res://tests/test_sim.gd` | pass | <1 / 1 |
| gunslinger | 0.1.0 | `tests/test_*.gd`, one process per file | 7 / 7 files | 1 / 2 |
| looproom | 0.1.0 | `tests/test_*.gd`, one process per file | 10 / 10 files | 2 / 2 |
| nowhere | — | none documented | import and editor load only | — |

**Which rule the verdict uses.** Each project passes by its own rule: its script's exit code, and
for the one-process-per-file games exit code 0 with no `SCRIPT ERROR` in the log (Motorio's
documented rule, `motorio/TESTS.md`). Engine `ERROR:` lines and leak warnings are **counted, not
judged**. By the stricter rule the root `AGENTS.md` and `LESSONS.md` L-08 state ("errors and leak
warnings are failures") Motorio's suite is not clean, and that is its state at the baseline:

| Motorio, of 163 test logs | Run 1 | Run 2 | Stable between runs? |
|---|---|---|---|
| with a leak warning at exit ("resources still in use at exit" / "ObjectDB instances were leaked") | 87 | 84 | No: 9 files only in run 1, 6 only in run 2 (the warning is timing-dependent) |
| with an engine `ERROR:` line other than the leak line | 3 | 3 | Yes, same files and counts |
| → `test_machine_registry_ports_valid` | 28 × `Rect2i size is negative` | 28 | yes |
| → `test_assembler` | 9 × the file's own precondition guard ("이 파일은 기지가 원점에 있다고 가정한다": the base is not at the origin) | 9 | yes |
| → `test_wire` | 6 × the same guard | 6 | yes |

`test_assembler.gd` and `test_wire.gd` therefore report that their own premise is violated at
`427335f8` and still exit 0 (`motorio/tests/test_assembler.gd:593-594`). Per-file counts for run 2
are in `baseline-data/engine_errors.tsv`; a later run can be compared with it, and for leaks the
comparison has to allow the run-to-run variation shown above. In that file the two count columns
overlap: Godot prints the leak notice as an `ERROR:` line, so it is counted under both (the table
above separates them). No other project's suite log has an
engine `ERROR:` line or a leak warning in run 2. In run 1 only, the first import of the Fun Lab on
the clean checkout logged a font-cache miss (`ERROR: Failed loading resource … ui_ko.otf`, four
lines) and exited 0; with the import cache present (run 2) it does not occur.

Other observations:

- **The suites pass with `user://` redirected, and the redirect contained the writes** (0 files
  in the real folders). For contrast: the Corn gate of 04:23 UTC, run without the redirect, left
  engine logs in the real `~/.local/share/quadrillion-corn/logs/` at 04:24:52–04:24:54 UTC, the
  end of its unit stage. Corn uses a custom user dir (`quadrillion-corn/project.godot:14-15`); the
  XDG redirect covers it.
- **Two projects cannot be imported without dirtying git**: `gunslinger/.godot/` (9 files) and
  `looproom/.godot/` (17 files) are tracked; after run 1 one file in each was modified
  (`baseline-data/tree_writes.txt`; run 2 started from a restored checkout and shows the same
  two). `tree_writes.txt` does not see writes to ignored paths.
- Popcorn's suite took 736 s and 730 s here; its own history records 540–560 s
  (`AGENTS.md` 2026-11-20) and 698 s (`popcorn-glory/RELEASE_CHECKLIST.md:48`). Any timeout must
  carry that spread (history H-070).

## 3. Builds

### 3a. The Web builds committed in `docs/`, run in a browser (measured)

`tools/audit/web_smoke.mjs`, no names given (it finds the 11 folders whose `version.json` names a
pack), viewport 1280×720 at DPR 1, each build in a fresh browser context, served from a private
loopback port, requests leaving the machine aborted. Run quoted: 11:36 UTC, load average 6.9 at
start and 9.8 at end (the smoke itself raises it), all in `baseline-data/web_smoke.json`.

"Engine" is the time until Godot's own version banner appears on the console. "Frame" is the
first page screenshot after that with more than a flat colour; the verdict uses a screenshot
taken 1.5 s later. "Files" are the distinct files fetched with GET and their total size.

| Build | Pack (from `version.json`) | Pack bytes | Engine ms | Frame ms | Files, bytes | Console / page errors | Source stamp |
|---|---|---|---|---|---|---|---|
| quadrillion-corn | `game-f5554455fcae.pck` | 3,234,036 | 304 | 1,697 | 6 files, 43,055,662 | 0 / 0 | none |
| motorio | `game-870a62381d40.pck` | 3,756,972 | 307 | 2,759 | 6 files, 43,578,580 | 0 / 0 | none |
| momonium | `game-74df3e034a6c.pck` | 9,087,920 | 370 | 2,613 | 6 files, 48,963,084 | 0 / 0 | `4f7427c69fbc`, 0.85.0 |
| momonium-experiments | `lab-6a98af2e8ae3.pck` | 2,704,900 | 314 | 1,853 | 5 files, 42,521,108 | 0 / 0 | `65f34c52cdaf`, 0.101.0 |
| popcorn-glory | `game-a0c5dc788068.pck` | 1,007,040 | 286 | 1,026 | 5 files, 40,823,313 | 0 / 0 | `ab57311ac800`, 0.48.1 |
| windup | `game-845a35d66b25.pck` | 245,912 | 296 | 1,413 | 6 files, 40,067,562 | 0 / 0 | none |
| bubble-wrap-empire | `game-716086ee20a3.pck` | 41,040 | 381 | 1,262 | 6 files, 39,862,666 | 0 / 0 | none |
| snowball-relay | `game-aa51074c508b.pck` | 38,688 | 288 | 993 | 6 files, 39,860,306 | 0 / 0 | none |
| gunslinger | `game-79cebe37fa16.pck` | 9,536 | 312 | 891 | 6 files, 39,831,144 | 0 / 0 | none |
| looproom | `game-00cc9a31fac6.pck` | 59,836 | 320 | 952 | 6 files, 39,881,442 | 0 / 0 | none |
| nowhere | `game-82bdaa4012af.pck` | 7,264 | 288 | 809 | 6 files, 39,828,866 | 0 / 0 | none |

All eleven report engine `4.7.stable.official.5b4e0cb0f`. Picture of the eleven judged frames:
`baseline-data/web_smoke_contact.jpg`; each shows the game's own first screen (looked at by the
author, and by the reviewer in its second pass).

What these numbers are and are not:

- Loopback, warm disk, no network: the builds **start and draw**, and the byte column is the
  cold-load payload (39,789,154 bytes of every load are the shared engine's `.js` and `.wasm`).
  They are not player load times. "Frame ms" has the 500 ms resolution of the poll.
- No input was sent: a boot baseline, not a play baseline.
- **The verdict's limit:** it requires the engine banner, a non-flat page 1.5 s later, and no
  console error, page error or off-machine request. It does not prove that the frame is the
  game's scene and not an engine splash; a scene that fails to load logs an engine error and
  fails the run, a scene that loads and draws wrongly does not. The contact sheet covers that
  gap for this run. `web_smoke_selftest.sh` shows the verdict fails on a truncated pack and on
  missing engine files (engine never starts), on a console error while the engine runs, and on
  an off-machine request. No control exists for "engine up, wrong scene drawn".
- **Unexplained, recorded:** on the nine runner-shape builds the runner's `HEAD` probe of the
  pack (`runner-v2.html:143`) is reported by the browser as `ERR_ABORTED`, and in some runs the
  `GET` of the pack as well (motorio and quadrillion-corn in the quoted run; windup in the run
  before), while the game starts normally. The cause was not established. Same-origin failed
  requests are recorded in `web_smoke.json` and are not part of the verdict. The byte column
  counts each distinct file once from its response header, so it does not depend on this.
- The first two versions of this tool were wrong in ways the review and a look at the numbers
  caught: version one judged a loading screen as a game frame ("painted in 180 ms"); version two
  summed `Content-Length` of every response and counted the pack twice. Their outputs are kept
  in the artifact folder (`web_smoke/`, `web_smoke_r2/`, `web_smoke_r3/`) and are not quoted.

### 3b. Export from source (measured)

`tools/audit/export_baseline.sh`: the `Web` preset of each project exported twice into a temp
folder (never `docs/`), 11:30 UTC, load 1.7–2.1, after the import cache existed.
Data: `baseline-data/export.tsv`.

| Project | Exports | Pack bytes | Two exports identical | Equals the committed pack |
|---|---|---|---|---|
| quadrillion-corn | 2 / 2 | 3,234,036 | yes | **no** (same size) |
| motorio | 2 / 2 | 3,756,972 | yes | **no** (same size) |
| momonium | 2 / 2 | 9,087,920 | yes | yes |
| momonium/experiments | 2 / 2 | 2,704,900 | yes | yes |
| popcorn-glory | 2 / 2 | 1,007,040 | yes | yes |
| windup | 2 / 2 | 245,912 | yes | yes |
| bubble-wrap-empire | 2 / 2 | 41,040 | yes | **no** (same size) |
| snowball-relay | 2 / 2 | 38,688 | yes | **no** (same size) |
| gunslinger | 2 / 2 | 9,536 | yes | yes |
| looproom | 2 / 2 | 59,836 | yes | yes |
| nowhere | 2 / 2 | 7,264 | yes | **no** (same size) |

Reading it:

- Every project still exports from source at `427335f8` with no engine error (22 / 22).
- "Two exports identical" is repeatability **inside one checkout with its cache**, which Godot
  is known to give (`AGENTS.md` 2026-10-25); it is not clean-checkout reproducibility.
- For five projects the pack exported here has the committed pack's size and different bytes.
  This tool cannot tell why (scene ids without `unique_id`, another cache state, other source).
  The consequence is practical: for those five, "the adapter did not change the pack" cannot be
  checked by comparing with the committed pack; it has to be export-before against export-after
  in the same checkout. For the other six a plain hash comparison works today.
- No post-processing (hash naming, loader, runner) was exercised: `deploy-web.sh` and the
  wrappers were not run.
- The export itself modified two more tracked cache files (`.godot/exported/133200997/file_cache`
  in gunslinger and looproom; `baseline-data/export_tree_writes.txt`).

## 4. Browser/E2E suites and other runtime measurements

| Project | Suite | Status in Step 00 | Last known result |
|---|---|---|---|
| quadrillion-corn | `tests/playability_gate.sh`: headless unit run, deploy check, 18 browser runs (20 entries) | **historical**: run 2026-12-14 04:23 UTC by the same session, before this step, on the then-uncommitted tree that became `427335f8`; **not isolated** (it wrote engine logs to the real user dir); load average 8.7 at its start, not recorded afterwards; only its 1.8 KB summary log is kept (hash in `artifacts.sha256`) | 20 / 20 PASS, 7,156 s |
| quadrillion-corn | `play_reset.mjs` against the public build | historical (#195 report) | 339 / 339 |
| quadrillion-corn | `tests/e2e/save.mjs` (not part of the gate) | historical (`quadrillion-corn/QA_AND_DEBUG.md:18`) | 21 / 22 — console error `Parse JSON failed` in the damaged-save scenario; cause unresolved |
| momonium | 83 Playwright specs | not measured | historical: 292 pass / 0 fail / 32 skip (2026-11-04, its own report) |
| momonium/experiments | 16 specs × 3 projects | not measured | historical: 125 / 7 / 39 at load ≈37, the 7 passing on rerun (#124) |
| popcorn-glory | 50 Playwright specs | not measured | historical, in its own issue reports (#159–#161) |
| windup | Playwright specs | not measured | historical, in #113 |
| bubble-wrap-empire, snowball-relay | node scripts | not measured | historical, in #166 |
| motorio | none committed | — | browser checks exist only as named manual procedures in `motorio/TESTS.md` |

Not measured for any game in this step: a native run with a renderer (only headless suites and
the Web boot); memory or frame time per game; a play session with input in the browser; native
↔ Web result equality; the Android presets of Momonium and Popcorn.

The browser suites become the 1x regression gate of each game at its pilot or adoption step
(27–30), where they are run isolated and recorded; they are not inherited as passed from this
table. Corn's gate in particular has to be re-measured isolated before it is used as the
baseline of goal S1.

## 5. Known defects and limitations at the baseline

"Read" = documented by the game or read in its code; "Inferred" = reasoning from code in this
audit, not executed; "Measured" = seen in this step's runs.

| Project | Item | Kind | Source |
|---|---|---|---|
| quadrillion-corn | Issues #188, #192, #193 open and partial (art not replaced, no 10-frame verification of robots/popcorn/tool tiers, no formal late-game performance baseline, content gaps) | Read | `audit/quadrillion-corn.md` §13.1–13.3 |
| quadrillion-corn | `save.mjs` console error; IndexedDB can lose a save made ~1–3 s before reload; `play_upgrades`, `play_equipment`, `step07star` unstable under host load | Read | §13.4 |
| quadrillion-corn | In-place reset keeps `swings`, `_full_notice`, `proc_cd` and other counters; migration note lost on real load; off-area robot drops accumulate in the view; `state_hash()` coarse / possibly order-sensitive | **Inferred** | §13.5 |
| quadrillion-corn | Driver caps at 8 ticks/frame and drops the rest; `dropped_ticks` mixes stalls, hidden-tab time and start-up | Read | §3.1 |
| quadrillion-corn | The gate and the unit suite write to the real user dir unless the caller redirects it (`QC_NO_SAVE` stops saves, not engine logs or settings) | Measured / Read | §2 above; §8 |
| motorio | 84–87 test logs leak at exit; `test_assembler`, `test_wire` print their own violated precondition and pass; `test_machine_registry_ports_valid` logs 28 engine errors | **Measured** | §2 above |
| motorio | Save is lossy (ore, RNG states, cat mid-haul item); game over wipes all 31 slots; debug keys (incl. `Engine.time_scale` 1/4/10) ship to players; rates depend on frame rate | Read / Inferred | `audit/motorio.md` §3, §8, §13 |
| motorio | Root `AGENTS.md` lines 54–57, 61, 79–80 describe mechanics absent from the code; stale tool `tools/trace_scenario.gd`; open `[질문]` design items | Read | §13 |
| momonium | Frozen since 2026-11-03; E2E not in CI; bench hash outside the suite; stale header docs | Read | `audit/momonium.md` §13 |
| momonium/experiments | Decision memo unapproved; clock is float and chunk-dependent; first import on a clean checkout logs a font-cache error | Read / Measured | §15; §2 above |
| popcorn-glory | Waits on owner decisions; session log omits command arguments; saves drop an in-flight hold; doc drift on the clock cap | Read | `audit/popcorn-glory-and-windup.md` A13 |
| windup | Suite rewrites the real save; focus loss pauses; rules integrate with the given `dt`; the "corrupt saves" robustness test corrupts a file the scene does not load; two render-object budgets documented | Read / Inferred | B8, B10, B13 and Errata |
| gunslinger, looproom | Tracked `.godot/` files; no verdict recorded; idle | Measured / Read | §2 above; `audit/small-games-and-infrastructure.md` A4–A5 |
| nowhere | No tests, no version; its preset excludes nothing from the pack | Read | A6 |
| bubble-wrap-empire, motorio, nowhere, quadrillion-corn, snowball-relay | Exported pack ≠ committed pack at equal size | **Measured** | §3b |
| shared | `deploy-web.sh` with an unknown game prints its success line and exits 1 having built nothing; it discards import errors and deletes before export; Playwright is resolved from another worktree or by symlink by five projects; no CI for seven projects (quadrillion-corn, motorio and the five small ones); eight of eleven `version.json` files carry no source commit | Read | Part B and Errata |

## 6. How a later step uses this file

1. Before changing a game, re-run `baseline.sh` and `export_baseline.sh` for that game at the
   then-current commit and record the new row beside this one (a baseline moves only by a
   recorded decision).
2. After the change, the same commands must give the same result: same verdicts, no new file in
   `engine_errors.tsv` beyond the known leak variation, the pack unchanged by the rule of §3b.
   The game's browser gate (§4) is then run isolated and recorded.
3. A result taken at high load is labelled with its load; a rerun is reported beside the first
   result, never instead of it (this file keeps both headless runs for that reason).
