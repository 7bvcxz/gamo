# GAMO Studio — Tests and checks

Every Studio check: what it protects and how to run it. A check added by a step gets a row here
in the same commit. Game suites are listed in each game's own `TESTS.md`; the ones Studio reuses
are in `architecture/CAPABILITY_MATRIX.md` §4.

## Step 00 — audit measurements (read-only)

| Check | Protects | Run | Fails when | Last result (2026-12-14, `427335f8`) |
|---|---|---|---|---|
| `tools/audit/baseline.sh` | The headless state of every game before Studio touches anything; that suites pass with `user://` redirected and nothing is written to the real user dirs; an inventory of engine errors and leaks per log | `tools/audit/baseline.sh <detached-checkout> <empty-out-dir>` | any import/load step or suite fails by the project's own rule, or a file under a real user dir was modified during the run | PASS twice: 33/33 import+load, 10/10 suites, 0 real-dir writes (those two runs listed files only; the reviewer's check included directories); 2 tracked files dirtied (gunslinger, looproom); Motorio 84–87 leaking logs, 3 files with engine errors (inventory) |
| `tools/audit/export_baseline.sh` | Every project still exports to Web from source; whether the export is repeatable and equals the committed pack | `tools/audit/export_baseline.sh <detached-checkout> <empty-out-dir>` | an export fails or produces no pack | PASS: 22/22; all pairs identical; 6 of 11 equal the committed pack; 2 more tracked cache files dirtied |
| `tools/audit/census.sh` | The zero counts behind "no engine physics / AnimationPlayer / particles / shader TIME in any game"; per-game counts of time, RNG, storage and bridge APIs | `tools/audit/census.sh <checkout> \| diff - architecture/baseline-data/census.tsv` | the diff is not empty (the tool itself has no verdict) | reference file committed; re-run by the reviewer in both passes with an empty diff |
| `tools/audit/web_smoke.mjs` | Every Web build committed in `docs/` starts the engine and shows a non-flat page, with no console error, page error or off-machine request | `PLAYWRIGHT_DIR=<dir> node tools/audit/web_smoke.mjs <checkout>/docs <out-dir>` | any of those conditions is not met for any build | PASS: 11/11 |
| `tools/audit/web_smoke_selftest.sh` | That the smoke verdict can fail: engine never starting (two cases), a console error with the engine running, an off-machine request. No case for a page error alone, nor for "engine up, wrong scene" | `PLAYWRIGHT_DIR=<dir> tools/audit/web_smoke_selftest.sh <checkout>/docs <out-dir>` | the untouched copy fails, or any broken copy passes, or the last two fail for another reason | PASS |
| `tools/audit/baseline_selftest.sh` | That the baseline verdict can fail: a real user file deleted or modified during the run (on a fake data home), a mistyped project name | `tools/audit/baseline_selftest.sh <detached-checkout> <empty-out-dir>` | the clean run fails or any of the three bad cases passes | PASS |

Rules for these and every later check
- Run on a detached worktree or a throwaway copy, never on a working checkout.
- One heavy run at a time on this host; the load is recorded with the result (`env.txt`,
  `export_env.txt`, `web_smoke.json`).
- A check that cannot fail is not a check: each gate ships with a control that must fail. The
  smoke and the baseline have one each (the two selftests); `export_baseline.sh` has none (its
  failure path was read, not exercised), and neither selftest covers a failing *suite* — to be
  added when Step 03 turns these into workspace checks.
- Exit code is the verdict; nothing is retried silently; "not measured" is written with its reason.
- What each tool cannot see is listed in `tools/audit/README.md`.

## Step 01–02 — design spikes (throwaway, not checks)

The spikes in `architecture/SPIKES.md` are experiments, not regression checks: they ran once (S1
twice, after the review found its outputs unrecorded), their scripts and outputs are kept with
SHA-256 lists in `~/Workspace/gamo-studio-artifacts/step01/spike01/` and `…/step02/`, and nothing
re-runs them. What they established becomes tests in the steps that build it (CLOCK_CONTRACT,
ADAPTER_CONTRACT, ROADMAP §2): T-LOOP-EQUIV v2, T-ADP-ATTACH, T-ADP-REATTACH, T-CLK-HOLD,
T-CLK-BARRIER, T-PHY-STEP and T-EFS-LINT in Step 07; T-CLK-NODROP provisional in 07, hardened in 09.

## Not yet built
Everything from Step 03 onward (workspace doctor, discovery invariants, registry conformance,
gateway, CLI, reference project, clock, scheduler, …). See `architecture/ROADMAP.md`.
