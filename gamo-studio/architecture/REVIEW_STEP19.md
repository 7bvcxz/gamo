# Step 19 — independent review and its resolution

Issue #215. Reviewer: a separate agent with its own context and worktree, at `cedd5414`. Report:
`~/Workspace/gamo-studio-artifacts/step19/review/REVIEW.md`, appended unedited below with its SHA-256.

**The reviewer's runs:** unit 184/0; the Step 19 integration 2/2 in 310 s at load 3.2–4.8; the matrix's 16 cells equal on
native headless, rendered and Web; the faults caught; the speeds measured honestly; the visual phase stepped.

**Verdict: met after listed non-blocking corrections.** No high findings; M-1 to M-5 to be corrected before closing.

## Resolution

| Finding | Correction | Test (fails when the correction is removed: `step19/mutations_review_fixes.txt`, 10/10) |
|---|---|---|
| **M-1** the program's changes and the pause were never checked; segments were labelled from the harness's own variables; the pause was a no-op | Every segment records the clock's own mode, speed, draw rate and frames drawn. A clock that is not what the program says fails the cell, as does a measured speed outside half to 1.25 times its request. The pause is a **live phase**: the clock runs freely, a speed change lands while it runs, the pause lands on the running clock and holds, with no tick during it | unit T-TS-REVIEW (a claim of a program that did not happen fails); runs W1 (a speed change not applied: violations "ran at 1, not 20") and W2 (the pause without a running clock); T-TS-MATRIX asserts each segment's clock speed, the live phase and r-20x-fps's frames per tick (1.0, 0.05, 0.007) |
| **M-2** "one slow core" was not slow | The pinned core is shared with a normal-priority busy process the harness starts and stops: 0.55x measured, still equal | run W3; T-TS-MATRIX asserts the slowdown and the competitor |
| **M-3** per-tick physics at 1e-4; level 1 never bit-checked; a probe difference unattributed | `diagnostic.float_fingerprint` (the bits of every position and velocity) is recorded every tick, and every recorded value is compared even where the hash agrees. Every whole-state key belongs to a dimension, and a key none declares is `unattributed`, never dropped. A level-1 probe at 300 | unit T-TS-REVIEW (one ulp found at its tick, attributed to physics; an undeclared key), runs V1, V2 |
| **M-4** the report did not say what it tested | Every session's identity (source tree, SDK, adapter manifest and script, engine version and binary) is recorded and checked against the baseline's; the commit and the uncommitted paths of the game, its adapter and the SDK are reported; a dirty run is not release-eligible | unit T-TS-REVIEW, V3; T-TS-MATRIX asserts the identity and the eligibility rule |
| **M-5** `exercised` did not gate the verdict | `matrixVerdict`: an unexercised dimension fails the matrix, with the route's own checks, the cells, the faults and the claims | unit T-TS-REVIEW, V4 |
| L-1 holds left out of the speeds without saying so | The claims say "outside holds"; `effective_including_holds` is reported | T-TS-MATRIX |
| L-2 documentation errors; duplicate ticks unseen | TIME_EQUIVALENCE.md rewritten (the stepped visual phase, the citations, the largest process's peak, events without sequence numbers); duplicate ticks counted and failing; SCHEDULER.md and TESTS.md corrected | unit T-TS-DROPPED, V6 |
| L-3 the visual phase's pictures compared with nothing | Distinct pictures asserted; a comparison with a reference picture is stated as not built | T-TS-MATRIX |
| L-4 what the faults detect | Stated in §4: wall-time dependence; the timer fault's host dependence (a false failure, never a false pass) | — |
| L-5 the route's own checks never run | Evaluated on the baseline and gating the verdict | run W4; T-TS-MATRIX |
| L-6 no load per cell | Load average at each cell's start and end | — |
| L-7 a swallowed error; not cancellable; no report schema | The error now propagates; the run is cancellable between plays; the report schema is stated as not built | — |
| L-8 manifest speeds not reconciled | Stated (TIME_EQUIVALENCE §7) | — |
| L-9 the recording's cost | Stated in §3, §5 and §6, with the reviewer's figures; the every-iteration limitation reworded | — |

Also found by the regression of `cedd5414`: T-SCN-CLI asserts the scenario library's exact list, and Step 19 added
`equivalence-route`. The list is updated, SCENARIOS.md names the eleventh scenario, and a LESSONS rule is added.

Runs: `step19/run4.log`, 10/10 in one run (load 1.7–2.3).

## Delta re-check (same reviewer, at `33df080d`) — met after listed corrections

Report: `~/Workspace/gamo-studio-artifacts/step19/delta/DELTA.md` (appended below with its SHA-256).
- **M-1 to M-5:** fixed, against the reviewer's own probes:
  - its speed mutation fails the cell;
  - the live phase runs 68 ticks, then none in the 1.5 s pause;
  - one slow core runs at 0.54–0.56x;
  - one ulp is found at its exact tick (101, 871, 900), attributed to physics;
  - an edited adapter makes a run not release-eligible, or another build mid-run;
  - an unexercised dimension fails the matrix.
- **Suites, one run each:** unit 185/0; Step 19 integration 2/2.
- **Two new mediums**, introduced by the corrections, and lows.
- **Verdict: met after listed non-blocking corrections.**

| Finding | Correction | Test (each fails when its correction is removed: `step19/mutations_delta_fixes.txt`, 7/7) |
|---|---|---|
| **N-1** the half-speed floor failed equal rendered cells drawing every iteration under load | `speedProblems`: the floor holds headless and at a capped draw rate; drawing every iteration is measured, not floored (the clock's own speed still catches a change that never happened) | unit T-TS-DELTA |
| **N-2** a SIGKILLed harness left the low-CPU busy loop running | `startCompetitor`: its own process group, stopped as a group (`stopCompetitor`), watching the pid that started it, at most 30 minutes | unit T-TS-DELTA (its parent SIGKILLed: the loop ends; stopped normally: every process of the tree goes) |
| N-3 the dirty check ignored Studio's own code | `src/` and `bin/` are checked too | T-TS-MATRIX (the run-level mutation) |
| N-4 seven checkpoint keys had no dimension | Declared (rng: sparkles; physics: hits, shots, marks; cooldown: dashes_before; scene: hud_refreshes, focus_events); a key no dimension declares **fails the matrix** (`undeclaredKeys`) | unit T-TS-DELTA; T-TS-MATRIX (`why` empty) |
| N-5 `speed.changes` lost the final step phase | A stepped segment is labelled `step` | T-TS-MATRIX (the run-level mutation) |
| R3 the save files dropped from the probe comparison went unseen | A unit case: a save that differs at a probe is unequal, attributed to background | unit T-TS-DELTA |

Runs: `step19/run5.log`, 11/11 in one run (load 0.7–4.6). Also: the mutation runner is now in the repository
(`tools/acceptance/timescale-cells.mjs`). The scratchpad copy was cleared mid-run, which voided two run-level mutations
once; they were rerun.

## Appended: the reviewer's report (unedited)

# Independent review — GAMO Studio Step 19 (#215): Time Scale Equivalence Lab and Accelerated Test Matrix

- Reviewed: commit `cedd5414`, local to `/home/merti/Workspace/gamo-studio-wt` and not pushed. Checked out detached at
  `/home/merti/Workspace/gamo-studio-review/step19/wt`, with `node_modules` symlinked.
- Reviewer: an agent separate from the builder. Nothing in the builder's worktree was written. No commit, push or
  issue comment was made.
- Isolation:
  - `GAMO_STUDIO_HOME=…/step19/home` and `GAMO_STUDIO_TEST_TMP=…/step19/tmp`; the probes used `…/step19/probe-home`.
  - Godot ran only through the Studio's own runners and `tools/dev/godot.sh`.
  - Every probe edit to the review worktree was reverted with `git checkout`, and `git status` was clean after each one.
- Host:
  - AMD Ryzen 7 H 255, 16 cores, 58 GB.
  - Load ranged 1.6–5.4 during the runs. Other sessions were active, and each figure below gives its own load.
  - MemAvailable was 14.6–16.2 GB before every suite.
- Evidence: `logs/`, `probes/` and `SHA256SUMS`, all in this folder.

## Verdict in one paragraph

The lab is real.
- One legal, 1,210-tick route is recorded stepped and replayed in 16 cells on three real runtimes:
  - native headless;
  - native rendered (xvfb-run, Xvfb and Godot);
  - the Web QA build in Chromium (its pack's SHA-256 is in each Web session's identity).
- Each cell is compared with the baseline:
  - tick by tick, by the canonical hash, plus 19 dimension paths;
  - in input and event order;
  - at 4 probes, by whole state: the RNG state, the event ring, the save files and the bit fingerprint of the floats;
  - at the same probes, by presentation.
- My clean run passed (2/2, 310 s).
- The three must-fail faults are caught with the right attribution.
- The advertised 10x and 20x figures are measured from the clock's own running time. They agree with the harness's
  wall clock within 3% once the level-load hold is set aside.
- Unit tests: 184/0.

What is weak is the matrix's proof that its conditions actually happened, and how far some claims reach:
- A mutation that never applies a cell's speed changes and pauses still passes T-TS-MATRIX. The report then still
  names the transitions that never happened.
- The "one slow core" cell is not slow: 19.83x against 19.90x unpinned.
- Per-tick physics is compared at 1e-4, not bit-exactly. A one-ulp divergence was first reported 212 ticks late, and
  one found only at a probe is attributed to no dimension.
- The report carries no identity of the code, engine or build it tested.
- An unexercised dimension does not fail the matrix.

None of these needs a redesign. Each should be corrected, with a test that fails when the correction is removed.

## Commands run

| What | Command (cwd `wt/gamo-studio`, env as above) | Result | Log |
|---|---|---|---|
| Unit, everything | `node --test --test-reporter=spec --test-concurrency=1 "tests/unit/**/*.test.mjs"` | **184/0**, 118.8 s, load 1.68 → 3.36 | `logs/unit_all.log` |
| Integration, Step 19 | `GAMO_STUDIO_KEEP_TMP=1 node --test --test-reporter=spec --test-concurrency=1 --test-timeout=3000000 tests/integration/timescale19.test.mjs` | **2/2**, 309.6 s, load 3.17 → 4.80 (other sessions busy) | `logs/integration_run1.log`, report `logs/integration_run1.report.json` |
| Mutation R1+R2+R3, T-TS-MATRIX | the same, with `--test-name-pattern=T-TS-MATRIX` on the mutated tree (`logs/mut-combined.diff`) | **passes** (1/1, 301.7 s, load 1.63 → 1.78) | `logs/mut-combined-integration.log` |
| Mutation R3, unit | `node --test --test-concurrency=1 tests/unit/timescale19.test.mjs` with the game files dropped from the probe comparison | **passes** 7/7 | `logs/mut-files-unit.log` |
| Builder's U4 and U6, rechecked | `probes/` inline script (anchored replacements) | both FAIL (caught), as the builder reported | `logs/mut-builder-recheck.log` |
| Probe: a matrix run of chosen cells and faults | `node probes/run-suite.mjs <wt/gamo-studio> <probe-home> <suite.json> <out.json> [cells] [faults]` (an in-process `Gateway`, as the tests use, with the fixture ceiling) | see below | `logs/probe-*.log/json` |
| Probe: the recording's own cost | `node probes/rec-cost.mjs <wt/gamo-studio> <probe-home> <runtime> <speed> <draw_hz> <out.json>` | see L-9 | `logs/probe-reccost*.{log,json}` |
| Probe: core functions | `node probes/unit-probes.mjs <wt/gamo-studio> <out.json>` | see findings | `logs/unit-probes.{log,json}` |

Measured in my clean run (`logs/integration_run1.log`). Effective speed is executed ticks over the clock's running
time, which leaves out pauses and holds:

| Cell | Effective | Notes |
|---|---|---|
| h-1x | 0.999 | |
| h-10x | 9.972 | |
| h-20x | 19.904 | |
| h-max | 59.3 | |
| h-transitions | 2.514 | segments 1 / 18.3–19.9 / 9.0–10.5 / 1.0 / 19.8–20.3 / step |
| h-overload | 5.017 | the 400→520 segment 0.644x, 38.6 ticks/s |
| h-lowcpu | 19.839 | pinned to core 15, 20 threads reniced |
| h-save-resume | 13.243 | 20x, then 10x rendered after the restore; `restored_exact` true |
| r-1x | 0.998 | |
| r-20x (60 Hz) | 19.821 | |
| r-20x-every | 13.421 | |
| r-20x-fps | 13.234 | |
| r-visual | 12.151 | 10 frames, ticks 431–440 consecutive, 10 distinct pictures, 18 ms and 7.7 KB a frame |
| w-step | 57 ticks/s | |
| w-20x | 0.997 | |

Faults in the same run:
- **timer:** first divergence at 379 (1x) and 398 (20x), attributed to cooldown;
- **RNG:** first divergence at 60 and 180, attributed to rng;
- **skipped tick:** found at 500, attributed to clock.

Claims: 6 advertised claims pass, and 2 limitations are measured.

## Acceptance, item by item

| # | Item (issue #215) | Judgment | Evidence |
|---|---|---|---|
| 1 | **The full matrix** on actual native headless, native rendered and Web, where supported | **Met** | 16 cells ran: 9 headless, 5 rendered, 2 Web. The rendered process trees are `["xvfb-run","Xvfb","godot"]`. The Web sessions' identity has `display.runtime web` and `pack.sha256 ee1006f6…`. The save and resume crosses runtimes: headless 20x, then rendered 10x. |
| 2 | **Equality** tick by tick in state, event order, RNG, physics, cooldown, animation phase, background production and checkpoint and restore | **Met, with M-3** | Real comparisons: the hash of the canonical projection every tick, 19 path values, input keys, event keys, and the whole state at 360, 600, 900 and 1,210. That whole state covers `game.*` (with `rng_state`, the event ring and `float_fingerprint`), the runner's queue in order, and the save files. Presentation is compared at the same probes. Gaps: per-tick physics is quantized to 1e-4 and is bit-exact only at the probes (M-3); a physics divergence seen only at a probe is attributed to no dimension (M-3); event `seq` is not compared (L-2); the animation phase is compared only at 4 probes (L-3). |
| 3 | **Wall time** excluded from what is compared | **Met** | The per-tick paths are all `canonical` (T-TS-WALL). `project("all")` contains no `wall.*`. The game's `wall` section is skipped in `bodyDifferences`. The runner's clock fields are not compared. Empirically, 1x, 10x, 20x, max, rendered and Web are all equal. |
| 4 | **Faults**: the deliberate timer and RNG faults fail for the right reason | **Met (L-4)** | wall_timer: the first divergence is in `player.cooldown`, two ticks after the dash at 376 (at 1x). wall_rng: the first divergence is at the first sparkle (tick 60) and in `rng_state` at the probes. My probe shows both also diverge against a stepped repetition at the same speed (`logs/probe-faultctl.log`): they detect wall-time nondeterminism, which is enough for "must fail" but not what the document's rationale says. |
| 5 | **Dropped ticks**: none dropped, and a dropped one would be caught | **Met** | Every cell recorded 1,210/1,210 with `game_tick_matches`. `skip_tick` at 500 is caught at exactly 500 (clock). Overrun is `degrade` by default and never drops a tick (runner `_due`). The builder's U4 is confirmed: dropping the check fails T-TS-COMPARE. A tick recorded twice is not seen (L-2). |
| 6 | **Speeds**: effective 10x and 20x measured honestly, or stated as limitations | **Met (M-1, L-1, L-9)** | 10x is 9.97 and 20x is 19.90 headless; rendered at 60 Hz it is 19.82. The segment's clock running time agrees with Node's wall time within 3% (h-20x 360→600, 600→900 and 900→1210: 200/206, 250/256 and 258/264 ms). The limitations are measured: rendered every iteration 13.2–15.2x, and the Web asked for 20x 1.00x. Holds are excluded: L-1. Segment speed labels are the harness's belief: M-1. |
| 7 | **Visual QA** separate from the fast logical phases | **Met (L-3)** | The visual phase steps one tick per picture (`ticks_consecutive` true, 10 distinct pictures) and returns to 20x. The equivalence of r-visual holds. The pictures are only counted, never compared with anything. The document says "1x", but the code steps (L-2). |
| 8 | **The report**: reproducible, machine-readable, with the host and the costs | **Partly met — M-4** | JSON with: the suite and route SHA-256; the host before and after; per-segment wall time, running time, holds and debt; CPU and peak memory of the process tree; capture costs. It has no code, engine or build identity, no session ids and no dirty flag, and the build versions of the cells are neither checked nor recorded (M-4). No report schema (L-7). Peak memory is the largest process, not the tree (L-2). |
| 9 | **Release criteria** are hard | **Met for speed and equality claims (M-5, M-1, M-2)** | `releaseVerdicts` fails an advertised claim on error, inequality, a drop or a speed below `min_effective`. `pass` needs every cell equal, every fault caught and every advertised claim held. The builder's U6 is confirmed. Soft spots: `exercised` does not gate `pass` (M-5); claims about transitions, pauses and low CPU pass without checking that the condition happened (M-1, M-2). |
| 10 | **Coverage** of pause, lag overload, render FPS variability, low CPU, save and resume, and Web limitations | **Partly met (M-1, M-2)** | Lag overload is real: 25 ms a tick, 0.644x, equal. Save and resume is real: across runtimes, exact. The Web limitations are stated, and the schema refuses load, resume and pinning on the Web. **Pause is nominal**: every advance already ends paused, so `pause_ms` is a sleep on a paused clock. **Low CPU is nominal**: 19.83x. Draw-rate changes are applied, but nothing records or asserts that they happened. |

## Findings

### High

None.

### Medium

**M-1 — The program's conditions are never checked to have happened. The report's segment labels and `speed.changes`
are the harness's belief, not the clock's. The pause step is a no-op.**

What happens:
- `playRoute` records each segment's `mode` and `speed` from its own variables (`commands.mjs` l.134) and never from
  the clock's answer. `time.advance` returns `mode`, `speed` and `render` in `_clock_view`.
- Nothing asserts that a transition, a draw-rate change or a pause took effect.
- Every `time.advance` ends with the clock paused at its tick (runner `_finish_advance`). So
  `{at: 602, pause_ms: 1500}` calls `time.pause` on a clock that is already paused and then sleeps. That is the same as
  every other segment boundary. No pause, speed change or draw-rate change ever lands while the clock runs.

Reproduction:
- `python3 probes/mutate.py <wt> speed pause files`, then T-TS-MATRIX → **passes** (`logs/mut-combined-integration.log`).
- h-transitions measured 0.999x over the whole cell.
- The advertised claim "exact equivalence on native headless: every speed, transitions, pauses…" still reads `pass`.
- With `speed` alone and `probes/suite-transitions.json`, the cell is equal and the claim passes
  (`logs/mut-speed-transitions.log`). Every segment was measured at 0.98–1.01x while labelled 20, 10 and `step`, and
  `speed.changes` reports `["1","20","10","1","20","step"]`.

Fix:
- Read each segment's mode, speed, `draw_hz` and `frames_drawn` from the `time.advance` answer or `time.state`.
- Fail the cell (`E_CHECK_FAILED`) when the clock's mode or speed is not the program's.
- Fail it too when a headless segment at ≤ 20x measures outside a band of its request: about ±10% outside holds, or
  only a lower bound.
- Make the pause a real one: `time.resume`, wait, `time.pause` while running, read the tick, continue. Or pause during a
  paced advance and continue from the tick it stopped at.
- Apply one speed change during a running advance.
- In T-TS-MATRIX, assert h-transitions' per-segment speeds and r-20x-fps's frames drawn per segment, the way
  h-overload's `< 19` already does.

**M-2 — The "one slow core" cell is not slow, so the advertised claim "…one slow core…" is not demonstrated.**

What happens:
- h-lowcpu pins to core 15 at nice 19 (verified: `Cpus_allowed_list` 15, 20 of 20 threads reniced).
- On this 16-core host at load 2–5, that core is idle: 19.839x in my matrix run, and 19.834x in
  `logs/probe-lowcpu-plain.log` against h-20x's 19.904x.
- The test checks only that the pinning happened (`pinned_to` matches `/^\d+$/`).

Reproduction:
- With two busy loops at nice 19 on the same core it still ran at 19.03x (`logs/probe-lowcpu-contended.log`).
- Only with a nice-0 competitor did it starve: 0.598x, still **equal**, the claim passing and the 19x limitation
  measured (`logs/probe-lowcpu-starved.log`).
- So the guarantee holds under real starvation, but the reference matrix never exercises it.

Fix:
- Make the condition real: a co-pinned, normal-priority competitor that the harness starts and reaps, or a CPU quota
  (for example a `systemd-run --user -p CPUQuota=` scope, or cgroup `cpu.max`), or the cell at `max`.
- Assert a measured slowdown, as for h-overload, and report the competitor or quota in `cpu_limit`.

**M-3 — Per-tick physics is compared at 1e-4 (about 3–6 float32 ulps), not bit-exactly. Level 1 is never bit-checked.
A physics divergence found only at a probe is attributed to no dimension. The document overclaims.**

What happens:
- `adapter.project("all")` snaps positions and velocities with `snappedf(…, 0.0001)`, and the per-tick hash and values
  are built from it. `Vector2` is float32.
- The bit fingerprint is compared only at the probes.
- The player is reset at the level change (around tick 338), before the first probe at 360. So level-1 positions are
  never compared bit for bit.
- The physics dimension declares no `whole` keys. `game.player`, `game.float_fingerprint`, `game.bullets` and
  `game.coins_left` (also `game.notice_left`, `game.sfx_played` and `game.hud_text`) belong to no dimension
  (`logs/unit-probes.log`, P-U1 and P-U2).
- Against this, TIME_EQUIVALENCE §2 says the per-tick state is "exact", that "its positions are bit-equal across
  runtimes and speeds", and "no tolerance claimed".

Reproduction (`python3 probes/mutate.py <wt> nudge3 nudge2 nudge nudge_big nudge_big2`, `probes/suite-nudge.json`,
`logs/probe-nudge.log`; the exact diff is `logs/probe-nudge.diff`):
- **Positive control:** +1e-3 to `player.x` before tick 101 is caught at 101 [physics].
- **One-ulp nudge (+2e-5) before tick 101:** the first divergence is reported at **313**, 212 ticks late, at the first
  snap boundary it crossed.
- **One-ulp nudge before 871, or before 900:** per tick it is invisible. It is found only at probe 900, with
  `dimensions: []`. So a fault declared as `physics` is "not caught".
- A first attempt with +1e-9 was void: it is below float32 resolution and changed nothing. It is not counted.

Fix:
- Compare per-tick physics bit-exactly: record the float fingerprint, or the raw bits of the player and bullet
  positions, as a per-tick value. It need not be hashed; it can be compared in the values.
- Or declare the 1e-4 resolution as what per-tick equality means, and say that the reported divergence tick can be
  late.
- Add `whole: ["game.player", "game.float_fingerprint", "game.bullets", "game.coins_left"]` to physics, and the other
  unattributed keys to their dimensions.
- Add a probe in level 1 (for example at 300).

**M-4 — The report does not identify what it tested, and equal build versions are neither checked nor recorded.**

What happens:
- The report has the suite and route SHA-256 and the host. It has no repository commit, dirty flag,
  `source_tree_sha256`, engine version, SDK, adapter manifest or Web pack hash, and no session ids. `summary()` leaves
  out `out.sessions`.
- Every session records all of these in its `session.json` identity.
- The issue requires equal config, asset and build versions, but `compareCell` calls `compareRuns` with `header: {}`,
  which disables the replay's config comparison.
- `include_dirty` defaults to true, so a release decision can come from uncommitted code.

Reproduction:
- My nudge probe ran a modified `adapter.gd`, and its report is indistinguishable in provenance from a clean one:
  `grep -c 'dirty\|commit\|source_tree\|identity'` returns 0 in both `logs/probe-nudge.json` and
  `logs/integration_run1.report.json`.

Fix:
- Record per cell the session ids and identity: source tree, engine, SDK and adapter SHA, and the pack SHA for the
  Web.
- Fail the cell when the source, engine, SDK or adapter differ from the baseline's.
- Record the repository commit and the dirty flag.
- Mark a dirty run `release_eligible: false`, or default `include_dirty` to false for `timescale.run`.

**M-5 — `exercised` does not gate the verdict.**

What happens:
- The commit message says each dimension "must be exercised", and TIME_EQUIVALENCE §2 says an unexercised equality
  proves nothing.
- But `pass = baseOk && cells equal && faults caught && advertised claims hold`, and `exercised` is only reported. Only
  the reference's own test asserts it.

Reproduction:
- `probes/suite-faultctl.json` adds a `focus` dimension (`focus_events`, `focus_held`) that the route never moves.
- The run reports `exercised.focus.exercised: false` and **`pass: true`** (`logs/probe-faultctl.log`).

Fix:
- Fail the matrix when a declared dimension is not exercised, or fail every claim whose equality depends on it.
- Unit-test both.

### Low

**L-1 — Holds are left out of every advertised speed, and no wall-inclusive figure is reported.**
- This follows CLOCK_CONTRACT §4, but the claim text never says so.
- h-20x's 1,210 ticks took 1,786 ms of advance wall time in my matrix run, including the 0.75 s level-load hold.
  That is 11.3x end-to-end, against 19.9x claimed. h-10x is 7.2x end-to-end, against 9.97x.
- Fix: say "outside holds" in the claims, and report `effective_including_holds` per cell.

**L-2 — The documentation is inaccurate in several places:**
- The visual phase is described as "1x for 10 captured frames" (§3 and the matrix's `why`), but the code steps.
- §6 cites `step19/full1.json` for "12.5–14.2x" and for the 60 Hz figures "19.87–19.99x". That file has no 60 Hz
  rendered cell, and the other runs measured 14.78x and 15.18x, and I measured 13.2–13.4x.
- §5 says the peak memory is the "whole process tree". It is the largest single process.
- §2 says events are compared as "(tick, sequence, kind, data)". `eventKey` leaves out `seq` (P-U4).
- §2 says every tick is "recorded once". A duplicate tick is not seen (P-U7: `recorded` counts a Set).
- `SCHEDULER.md` still lists 640×360 at 20x, drawing every frame, at 19.98x as supported. Step 19 measures it as a
  limitation.
- `TESTS.md` still says "Not yet built: Steps 19 onward", and its unit row omits T-TS-COMPARE.

**L-3 — The visual phase captures pictures but compares them with nothing.**
- `distinct_pictures` is not asserted, and the animation phase is compared only at 4 probe ticks.
- Fix: assert distinct pictures. Compare the phase's frames with a stepped rendered capture of the same ticks, by hash
  or by a perceptual difference.

**L-4 — The faults detect wall-time nondeterminism, not speed sensitivity, and one depends on the host's step rate.**
- Against a stepped repetition at the same speed, both faults are "caught" (`logs/probe-faultctl.log`: timer at 438,
  RNG at 60). §4's reason for comparing with the faulty stepped recording applies to it as well.
- At 20x, the timer fault is caught because this host steps at about 1,090 ticks a second against 1,200 at 20x. Every
  run diverged at 398.
- A host that steps at about 1,200 ticks a second could miss the timer fault at 20x. The matrix would then fail
  falsely.
- Fix: state this in §4. Or record the fault baseline with a fixed per-tick wall delay that no cell matches.

**L-5 — The route's own checks are not evaluated.**
- `timescale.run` does not check the route's assertions (level 2, two autosaves, at least 4 dashes, at least one
  sparkle) or its precondition.
- A route that stopped reaching level 2 would still pass as long as each dimension changed.

**L-6 — The report records the host only before and after the whole run, not per cell.**
- T-TS-MATRIX's hard ≥ 19x assertions are sensitive to load.
- Fix: record `loadavg` per cell, at start and end, so that a timing failure explains itself.

**L-7 — Robustness gaps in the command:**
- `time.set overrun: 'degrade'` swallows errors (`.catch(() => {})`). This is harmless today, because the default is
  already `degrade`.
- `timescale.run` cannot be cancelled for up to an hour.
- The report has a format and version but no schema in `contracts/`.

**L-8 — The manifest's speeds are not reconciled with the claims.**
- The manifest's `speeds: ["1","10","20","max"]` names no runtime.
- Nothing reconciles them with the matrix's claims, for example the Web 20x limitation.

**L-9 — The matrix's own recording is a large part of what it measures, and that is not reported.**
- The recorder builds the projection 20 times a tick: `project("all")` once, plus once for each of the 19 paths.
- Headless at `max`: 720–758x without the recording, 70–79x with it (`logs/probe-reccost.log`). So h-max's "as fast as
  the engine runs" is really about 60x for the harness.
- Rendered 20x, drawing every iteration: 16.9–18.4x without the recording, 12.8–14.3x with it. So the limitation "bound
  by the host's software GL" is partly the recording.
- Fix: report a calibration run without the recording, or the recording's cost per tick, and reword the h-max cell and
  that limitation.

## Mutation and probe table

| # | Guarantee removed, or condition probed | How | Tests or run | Result |
|---|---|---|---|---|
| R1 | The program's speed and mode changes are applied | `mutate.py speed` | T-TS-MATRIX (combined with R2 and R3); probe-transitions | **passes — not caught** (h-transitions 0.999x; claim "transitions" passes) |
| R2 | The pause step pauses and waits | `mutate.py pause` | T-TS-MATRIX (combined) | **passes — not caught** |
| R3 | Game save files are compared at the probes | `mutate.py files` | unit timescale19 (7/7) and T-TS-MATRIX (combined) | **passes — not caught** |
| B-U4 | Builder's U4: dropped ticks make a cell unequal | anchored replacement | unit timescale19 | fails — caught (confirms the builder) |
| B-U6 | Builder's U6: a claim checks `min_effective` | anchored replacement | unit timescale19 | fails — caught (confirms the builder) |
| P1 | Physics +1e-3 before tick 101 (positive control) | `nudge_big` | probe-nudge | caught at 101 [physics] |
| P2 | Physics +1 ulp before tick 101 | `nudge` | probe-nudge | caught **212 ticks late** (313) |
| P3 | Physics +1 ulp before 871, and before 900 | `nudge` | probe-nudge | unequal at probe 900 only, **`dimensions: []`**, so a physics fault is "not caught" |
| P4 | Low CPU, unloaded / 2 nice-19 competitors / 1 nice-0 competitor | busy loops on the pinned core | probe-lowcpu-* | 19.83x / 19.03x / 0.60x, all equal |
| P5 | Faults against a stepped repetition at the same speed | probe-faultctl | — | both caught (timer at 438, RNG at 60) |
| P6 | A dimension the route never moves | probe-faultctl | — | `exercised: false`, **`pass: true`** |
| P7 | The recording's own cost | rec-cost | — | headless max 720–758x → 70–79x; rendered 20x every iteration 16.9–18.4x → 12.8–14.3x |
| P-U | Core functions | unit-probes | — | physics, bullets, coins and HUD probe keys attributed to nothing; event `seq` not compared; a duplicate tick not seen; an advertised transitions claim passes at 1x |

All the review worktree's edits were reverted after each probe, and `git status` showed only the untracked
`node_modules` symlink.

## What must be corrected before closure

M-1 through M-5, each with a test that fails when the correction is removed:
- **M-1:** segment mode and speed from the clock; assert the transitions and the draw rates; a real pause.
- **M-2:** a low-CPU cell that is measurably slower.
- **M-3:** per-tick physics bits, or the resolution declared; physics `whole` keys.
- **M-4:** code, engine and build identity per cell, checked equal; a dirty flag.
- **M-5:** `exercised` gates the verdict.

L-1 through L-9 are documentation and robustness corrections that can go in the same change.

MET AFTER LISTED NON-BLOCKING CORRECTIONS

SHA-256 of the report file: `09b03898770faadc33465a39a54dbcb07852514d8e6b02cd97e60bfe67b1ead9` (archive `~/Workspace/gamo-studio-artifacts/step19/review/REVIEW.md`).

## Appended: the delta re-check report (unedited)

# Delta re-check — GAMO Studio Step 19 (#215), review corrections at `33df080d`

- Re-checked: local commit `33df080d` ("Step 19 review corrections"), unpushed, in the same repository. It was checked
  out detached at `/home/merti/Workspace/gamo-studio-review/step19-delta/wt`, with `node_modules` symlinked.
- What I checked against: my findings in `../step19/REVIEW.md`, and the Resolution table in
  `gamo-studio/architecture/REVIEW_STEP19.md`.
- Isolation:
  - `GAMO_STUDIO_HOME=…/step19-delta/home` and `GAMO_STUDIO_TEST_TMP=…/step19-delta/tmp`. The probes used
    `…/probe-home` and `…/probe-home-orphan`.
  - Nothing was written in `gamo-studio-wt`.
  - Every probe edit to the review worktree was reverted, and `git status` showed only the `node_modules` symlink each
    time.
  - Every busy loop I started was stopped by PID; `loops left: 0` was checked after each probe.
  - No commit, push, comment or message was made.
- Host: 16 cores, 58 GB. MemAvailable was 15.0–16.2 GB before every suite. Load is given beside each run.
- Evidence: `logs/`, `probes/` and `SHA256SUMS`, all in this folder.

## Verdict in one paragraph

All five medium findings are corrected, and each correction holds against my own probes:
- **M-1:**
  - A speed change that is never applied now fails the cell, with the clock's own speed named.
  - The pause is a real live phase: 68 ticks ran, then 0 during the 1.5 s pause.
  - Removing the live phase fails T-TS-MATRIX.
- **M-2:** the low-CPU cell is really slow, at 0.54–0.56x, and 0.26x with one more competitor. It stays equal.
- **M-3:** a one-ulp physics nudge is now found at its exact tick (101, 871, 900) and attributed to physics, including
  in level 1.
- **M-4:**
  - The report names the commit, the dirty paths and every session's build.
  - An adapter changed mid-run fails the next cell as "another build".
  - A dirty adapter makes a passing run not release-eligible.
- **M-5:** an unexercised dimension fails the matrix.
- **Suites:** unit 185/0 and the Step 19 integration file 2/2, both at load 2.1–2.7.

Two corrections introduced new problems:
- **N-1:** the speed floor (half the request) fails *equivalence* claims on a loaded host. With 8 busy loops (load 5.1–7.5), every rendered cell that draws every iteration stayed **equal** but was failed: "the speed did not take effect", although the clock confirmed 20x. That makes the advertised rendered-equivalence claim, and T-TS-MATRIX, depend on host load.
- **N-2:** the M-2 competitor outlives a killed harness. After SIGKILL of the process running the cell, the busy loop kept running at 98.7% of a core, reparented, with no watchdog. The Godot session has its own watchdog.

Neither is a false pass, and both fixes are small.

## Commands run

| What | Command (cwd `wt/gamo-studio`, env as above) | Result | Log |
|---|---|---|---|
| Unit, everything | `node --test --test-reporter=spec --test-concurrency=1 "tests/unit/**/*.test.mjs"` | **185/0**, 122 s, load 3.12 → 2.68 | `logs/unit_all.log` |
| Integration, Step 19 | `GAMO_STUDIO_KEEP_TMP=1 node --test --test-reporter=spec --test-concurrency=1 --test-timeout=3000000 tests/integration/timescale19.test.mjs` | **2/2**, 333 s, load 2.47 → 2.13 | `logs/integration_run1.log`, `logs/integration_run1.report.json` |
| T-SCN-CLI (the regression's list fix) | `node --test --test-concurrency=1 --test-name-pattern=T-SCN-CLI tests/integration/scenario18.test.mjs` | 1/1 | `logs/scn-cli.log` |
| T-TS-MATRIX under one mutation | `probes/mut-integration.sh pause2 files` (applies `probes/mutate.py <m>`, runs T-TS-MATRIX, restores) | pause2: **fails (caught)**; files: **passes (not caught)** | `logs/mut-{pause2,files}-integration.log` |
| Unit under the files mutation | `node --test --test-concurrency=1 tests/unit/timescale19.test.mjs` | 8/8 pass (not caught) | `logs/mut-files-unit.log` |
| Probes (an in-process `Gateway`, fixture ceiling) | `node probes/run-suite.mjs <wt/gamo-studio> <probe-home> <suite.json> <out.json> [cells] [faults]` | below | `logs/probe-*.{log,json}`, `logs/mut-speed-transitions.*` |
| Core-function probes | `node probes/unit-probes.mjs <wt/gamo-studio> <out.json>` | below | `logs/unit-probes.{log,json}` |
| Host-load, orphan and mid-run identity probes | `probes/rendered-load.sh 8`, `probes/orphan.sh`, `probes/identity-midrun.sh` | below | `logs/probe-rendered-load8.*`, `logs/probe-orphan.log`, `logs/probe-identity-midrun.*` |

Measured in the clean integration run:

| Cell | Effective speed | Notes |
|---|---|---|
| h-1x | 0.999 | |
| h-10x | 9.971 | |
| h-20x | 19.893 | 11.447x with the hold counted in |
| h-max | 54.8 | |
| h-overload | 5.011 | |
| h-lowcpu | **0.553** | the competitor's PID is recorded |
| h-save-resume | 13.237 | |
| r-20x (60 Hz) | 19.865 | |
| r-20x-every | 13.417 | |
| r-20x-fps | 14.942 | frames per tick: 1.003 drawing every iteration, 0.05 at 60 Hz, 0.007 at 10 Hz |
| r-visual | 12.413 | 10 distinct pictures |
| w-20x | 0.997 | |

The rest of the clean run:
- **h-transitions:** 2.444x overall. The clock's speed matched every segment, and the live phase ran 68 ticks in 227 ms with 0 ticks during the pause.
- **Faults:** all caught. The skipped tick is found at 500. The RNG fault is attributed to rng and to `unattributed`.
- **Route checks:** 4 of 4 hold.
- **Identity:** commit `33df080d`, `dirty` false, `release_eligible` true.
- **Margin to the new speed floor:** the closest segment was r-visual 360→430 at 10.65x, 1.065 times the floor of 10x, at load 2.

## The original findings, re-checked

| Finding | Correction verified? | Evidence |
|---|---|---|
| **M-1** the program unverified; the pause a no-op | **Yes** | **Speed mutation**, on the transitions probe: `pass` false, cell violations "the clock ran at speed 1, not 20" and "measured 0.976x for 20x: the speed did not take effect", and the claim fails (`logs/mut-speed-transitions.log`). **pause2**, the live phase removed: T-TS-MATRIX **fails** (`logs/mut-pause2-integration.log`). That is the test's own check, not the harness's verdict; the harness has no way to see that a `pause_ms` step was skipped. **Clean run:** segment `clock_speed` matches every program speed; the live phase ran 68 ticks, then 0 ticks in the 1.5 s pause; r-20x-fps frames per tick show the draw-rate changes. New risk: **N-1**. |
| **M-2** low CPU not slow | **Yes** | **Harness competitor:** 0.553x in the matrix and 0.543x in the probe (against 19.90x unpinned); still equal; competitor stopped after the cell (`logs/probe-lowcpu-plain.log`). **Plus 2 of my loops at nice 19:** 0.557x. **Plus 1 of mine at nice 0:** 0.264x. All equal (`logs/probe-lowcpu-{contended,starved}.log`). New risk: **N-2**. |
| **M-3** per-tick physics at 1e-4; probe differences unattributed | **Yes** | **Nudge probe** (`logs/probe-nudge.log`, exact diff in `logs/probe-nudge.diff`): a one-ulp nudge before tick 101 is found at **101** by `values` in `diagnostic.float_fingerprint`, attributed to physics (it was 313 at `cedd5414`); before 871 it is found at **871** (before only at probe 900, unattributed); before 900 at **900**; the 1e-3 positive control at 101 by the hash. **Unit probe:** the physics keys at a probe are now attributed to physics. Low residual: **N-4**. |
| **M-4** no identity in the report | **Yes, for the game, adapter and SDK** | **Adapter edited before the run:** `dirty` true, `dirty_paths` `[".../reference/adapter/adapter.gd"]`, `release_eligible` false although `pass` is true (`logs/probe-nudge.json`). **Adapter edited mid-run:** the next cell fails with "another build: adapter_script_sha256 b8bbf0bc… (baseline e7d61ee9…)" and the claim fails (`logs/probe-identity-midrun.log`). Low residual: **N-3**, the Studio's own `src/` is not in the dirty check. |
| **M-5** `exercised` not gating | **Yes** | The `focus` dimension never moves: `pass` false, why "dimension focus was never exercised by the route: its equality proves nothing" (`logs/probe-faultctl.log`). |
| L-1 holds | Yes | `effective_including_holds` reported (h-20x 11.447x); the claims say "outside holds". |
| L-2 documentation; duplicate ticks | Yes, mostly | Duplicates are counted and fail (`droppedTicks(...).duplicates` 1 in my unit probe). `SCHEDULER.md` and `TESTS.md` are corrected, and event `seq` is now stated as not compared. Residuals: **N-4**, **N-5**. |
| L-3 the visual phase's pictures | Yes | `distinct_pictures` 10 is asserted. Comparison with a reference picture is stated as not built. |
| L-4 what the faults detect | Stated | The fault probe still catches both faults against a same-speed stepped repetition (timer at 437, RNG at 60), as §4 now says. |
| L-5 the route's own checks | Yes | `route_checks` 4/4 in the report, and they gate the verdict. |
| L-6 load per cell | Yes | `load.start` and `load.end` on every cell. |
| L-7 swallowed error; cancellation | Yes | The `overrun: 'degrade'` call no longer swallows errors; the run is cancellable between plays. |
| L-8, L-9 | Stated | TIME_EQUIVALENCE §3, §5–§7, and the h-max `why`. |
| R3 (my mutation table): the save files dropped from the probe comparison | **Not addressed** | Still not caught: unit 8/8 and T-TS-MATRIX pass with the `files` mutation (`logs/mut-files-{unit,integration}.log`). This was a table entry, not a listed finding. Low (L-R3 below). |

## Regressions and new findings

### Medium

**N-1 — The new speed floor fails equivalence claims on a loaded host, though the cells are equal and the clock
confirms the speed.**

What happens:
- `conform()` fails a cell when a native segment of at least 30 unloaded ticks measures less than half its request.
- That applies to every rendered segment drawing every iteration. Those segments are host-bound by design; TIME_EQUIVALENCE §6 calls them a limitation.
- r-20x-every, r-20x-fps and r-visual all sit in the **advertised** claim "exact equivalence on native rendered".

Reproduction:
- **Command:** `probes/rendered-load.sh 8`, which adds 8 normal-priority busy loops, unpinned, stopped afterwards.
- **Load:** 3.8 at the start, 5.1–7.5 during the cells.
- **Result:**
  - All 4 rendered cells were **equal**.
  - The clock reported speed 20 in every segment, so `clock_speed` matched.
  - r-20x-every, r-20x-fps and r-visual still failed. Their violations read "measured 6.231x … 9.395x for 20x: the speed did not take effect".
  - The claim fails, and `pass` is false (`logs/probe-rendered-load8.log`).
- **No synthetic load needed:** at `cedd5414` under my natural load of 3–5, r-visual 360→430 measured 9.21x and r-20x-fps 900→1210 measured 7.70x (`../step19/logs/integration_run1.report.json`). Both are below today's floor.
- **Margin at load 2:** in today's clean run, the closest segment was 10.65x.
- So T-TS-MATRIX, which asserts `violations: []` for every cell, now fails for host reasons at moderate load.

Fix:
- The `clock_speed` check already catches a program that did not happen (W1, and my speed mutation).
- Keep the speed floor for headless segments, or for segments drawing at a capped rate (`frames_per_tick` well below 1).
- For host-bound segments drawing every iteration, drop the floor or turn it into a reported measurement rather than a cell violation.
- Or base the floor on the cell's own calibration, not the request.
- Add a test that a loaded but equal rendered cell keeps its equivalence claim.

**N-2 — The low-CPU competitor survives the death of the harness, at 100% of a core, with nothing to stop it.**

What happens:
- `lowCpu()` spawns `taskset -c 15 sh -c 'while :; do :; done'` without a lifetime bound.
- It is killed only in `playRoute`'s `finally` block.

Reproduction (`probes/orphan.sh`, `logs/probe-orphan.log`):
- SIGKILL the node process running h-lowcpu, two seconds into the cell. That is what an OOM kill does, and this host has had memory-exhaustion incidents.
- Afterwards, `sh -c while :; do :; done` (pid 2965183) kept running at **98.7% CPU**, reparented to the user manager.
- The Godot session (pid 2965085) also remained, but its runner has a link watchdog and quits without the gateway. The competitor has none.
- I stopped both by PID; 0 processes were left.
- On the normal path, the competitor is stopped: 0 loops were left after each of my 3 low-CPU probes.

Fix — any one of these:
- give the loop a parent-death or lifetime check, for example `sh -c 'p=$PPID; while kill -0 $p 2>/dev/null; do :; done'`, or wrap it in `timeout` with the cell's budget;
- record the competitor in the host lease, the way heavy jobs `track()` their child, so `reapHostLease` stops it;
- put it in a scope that is torn down with the session.

### Low

- **N-3 — `release_eligible` ignores the Studio's own code.**
  - `checkoutDirty` checks only `reference/sandbox`, `reference/adapter` and `sdk`.
  - With `src/core/timescale.mjs` modified so the save files are no longer compared, a passing run reports `dirty` false and **`release_eligible` true** (`logs/probe-harness-dirty.log`).
  - This matches the document's wording ("the game, its adapter and the SDK"), but the comparison code decides the release too.
  - Fix: add `gamo-studio/src` (and `bin`) to the paths checked.
- **N-4 — Seven checkpoint keys belong to no dimension.**
  - The keys: `game.hud_refreshes`, `game.dashes_before`, `game.sparkles`, `game.focus_events`, `game.hits`, `game.shots` and `game.marks` (`logs/unit-probes.log`, D-U1).
  - TIME_EQUIVALENCE §2 says "Every key belongs to a dimension".
  - They are not dropped; they show as `unattributed`. That already happens in the clean run's RNG fault (`game.sparkles`).
  - Cooldown has no `whole` key, so a cooldown difference seen only at a probe is attributed to physics (via `game.player`).
  - Fix: add `game.sparkles` to rng, `game.hits` and `game.shots` to physics, and `game.dashes_before` to cooldown; or reword §2.
- **N-5 — `speed.changes` now reads the clock's speed, which stays "20" in step mode.**
  - So h-transitions' changes end at `["…","20"]` and no longer show the final `step` phase.
  - The segment's `clock_mode` shows it.
  - Fix: use `step` when `clock_mode` is step.
- **L-R3 — Dropping the save files from the probe comparison is still caught by no test.**
  - Unit 8/8 and T-TS-MATRIX pass with that mutation.
  - Fix: a T-TS-COMPARE case where only `files` differ at a probe, expecting unequal and `background`.

## Did anything regress?

Yes, two things, both introduced by the corrections:
- **N-1:** a passing, equal rendered matrix can now fail on host load.
- **N-2:** an unbounded busy loop can be orphaned.

Nothing else regressed:
- the clean matrix passes;
- the faults are still caught with their dimensions;
- the speeds match the earlier runs (h-20x 19.89x, h-10x 9.97x, r-20x 19.87x);
- unit 185/0;
- T-SCN-CLI passes with the scenario list updated.

MET AFTER LISTED NON-BLOCKING CORRECTIONS

SHA-256 of the report file: `f4346825beae8865eb966c231722e0f0d46971c98bd1f710146e2a9eeff44d73` (archive `~/Workspace/gamo-studio-artifacts/step19/delta/DELTA.md`).
