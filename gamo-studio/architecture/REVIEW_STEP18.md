# Step 18 (#214) — independent review and its resolution

Reviewer: a fresh agent, at `e8f8d7d7`. Report: `~/Workspace/gamo-studio-artifacts/step18/review/REVIEW.md`,
with its probes and logs. Verdict: **not met**.
- **High:** F1 (fixture help laundered into earned play through checkpoints) and F2 (runner-held controls
  never reported).
- **Medium:** F3–F7.
- **Low:** F8–F14.
- **Gate:** F15.

## Resolution (`4b78f479`; F2 in `1b14fbf2`)

| Finding | Fix | Test |
|---|---|---|
| **F1** a control turned off before a save, a tainted checkpoint restored and saved again, a replay recorded from it: all came back earned | Fixture taint is a sticky property of the session, kept by the gateway: every control ever taken (on or off), a fixture session, the taint of what was restored, loaded or played in. Checkpoints write it, recordings over it are fixture replays, restoring or loading tainted state needs `--allow fixture` and carries it in, and the run label and `scenario.inspect` read it | T-SCN-LAUNDER (all four routes), T-SCN-TAINT |
| **F2** `skip_tick`, `hold` and `barrier` not in `control.active` | `control.active` lists the runner's own controls (Step 13 delta-3 D2), and the taint covers them | T-RPL-R-RUNNER-CONTROLS |
| **F3** a frozen game was not caught; a deadline then left no report | The watchdog asks the runner directly with a short timeout, so no answer counts as no progress. A runtime that does not answer afterwards is not read; the session is stopped; the report (`runtime_unresponsive`) and a package are written | T-SCN-HANG (`block` freezes a real runner: stalled 2 s after, deadline at 8 s) |
| **F4** reproduce used the home's copy; the scenario unhashed; the manifest unchecksummed | Package format 2: the scenario hashed, a canonical checksum of the manifest. The package's own replay and start play; a different home copy is refused; nothing is written to the home before a play can start | T-SCN-PACKAGE |
| **F5** fixtures ran outside fixture sessions | `control.seed` refuses an ordinary session; a checkpoint start with fixtures restores into a fixture session | T-SCN-LAUNDER |
| **F6** reports named no build, data or start | identity, source tree, `include_dirty`, SDK, adapter, the scenario's sha256 and its start | T-SCN runs (report fields) |
| **F7** a long run failed as an error at 590 s | Bounded advances (~30 s each) with the predicate carried across; `scenario.run` cancellable with a 65 min timeout; the CLI waits as long as the command may run; `error` and `cancelled` declared | T-SCN-LONG-REPORT-VALIDATE |
| F8 save-mid-action, locked-gate, automation-stress did not check their titles | The end y (276) for the dash through the save; the gate's place and the player inside it; an effective speed ≥ 15x (a new end-field assertion) | T-SCN-LIBRARY, unit T-SCN-FORMAT-DELTA |
| F9 inputs before a checkpoint start; `..` paths validated | Counted from the start's tick (`input_before_start`); `E_TICK_PAST` declared; the format refuses `..` | T-SCN-LONG-REPORT-VALIDATE, unit |
| F10 a not-JSON save reported as missing | "exists but is not JSON (n bytes)" | T-SCN-FILES, unit |
| F11 inspect ignored the start's taint | Reads the start checkpoint's header | T-SCN-LAUNDER |
| F12 report did not give the latest of each | Newest of each scenario; a scenario's newest first | T-SCN-LONG-REPORT-VALIDATE |
| F13 documents claimed more | Progress mutation counts, TESTS.md claims, "natural" for a headless run, the snapshot namespace: corrected | — |
| F14 untested guarantees | files.read with another root and `..`; a synthetic write command; `repeatable` false (unit) | T-SCN-FILES, unit T-SCN-REPEATABLE |
| F15 dependencies open | Steps 12–17 are being closed by their own re-checks; Step 18 closes after them | — |

Runs: scenario18 integration 10/10 (`step18/fix18r_run1-3.log`); unit 175/0. The tests that seed controls in
Steps 9–14 were moved to fixture sessions (observe11, replay13, slice, snapshot12, replay13r).

## Delta re-check (same reviewer, at `5f663dd3`) — not met, corrected

Report: `~/Workspace/gamo-studio-artifacts/step18/delta/DELTA.md` (appended below with its SHA-256).
- **Corrected and verified by the reviewer:** F1's four routes, F2, F3, F4, F5, F6, F7, F8, F10, F11 and F12.
  Suites: scenario18 integration 10/10 in one run, unit 177/177.
- **Verdict: not met**, on one high finding (N1), with three lows.

| Finding | Correction | Test (each fails when its correction is removed: `step18/mutations_delta_and_step16_delta2.txt`) |
|---|---|---|
| **N1** (high) the replay's start checkpoint carried no taint, so an ordinary caller restored it, saved it clean, and earned a run made with fixture coins | `replay.record.start` writes the session's taint into its start checkpoint like `snapshot.save`; a restore or load of it then needs the fixture permission and carries the taint | T-SCN-LAUNDER route 5: the start checkpoint's header names `coins`; an ordinary restore is `E_PERMISSION`; with the permission the session carries the taint |
| L-D1 an input inside a checkpoint-start run was refused as after the end (the library counted from 0) | The library, validate and run all count a scenario's ticks from its start checkpoint's tick. An input before the start is refused before any session starts (`E_SCHEMA`, `input_before_start`) | T-SCN-LONG-REPORT-VALIDATE: an input at 45 from a checkpoint at 20 with `max_ticks` 30 runs and passes; one at 5 is refused by validate and run alike |
| L-D2 locked-gate passed with the gate moved sideways | It also asserts the gate's x (600) | T-SCN-LIBRARY with the exit moved to x 640 in the data |
| L-D3 SM-B the label ignoring the session taint | A scenario whose fixtures are all off still runs in a fixture session: the run is fixture-assisted, and inspect and load predict so (they read any fixture, on or off) | T-SCN-DELTA-LOWS |
| L-D3 SM-H the runner accepting `..` | The test requires `E_PATH` from the runner itself | T-SCN-FILES |
| L-D3 SM-R no chunking | A test hook (`GAMO_STUDIO_TEST_CHUNK_S`) shortens an advance; the end reports `advances`. A 2.5 s run at 1x in advances of 1 s takes at least 3 | T-SCN-DELTA-LOWS |
| L-D3 SM-D reproduce ignoring verdicts | Stated, as the reviewer allows: a tick-equal play gives the same state verdicts; T-SCN-REGRESSION's divergent play is `reproduced: false` | — |

The F15 gate (Steps 13 and 16) is now met: Step 13's delta re-check 5 is met, and Step 16's delta re-check 2 is met
after listed non-blocking corrections, which are applied.

## Delta re-check 2 (same reviewer, at `72bad0fa`) — met after listed corrections

Report: `~/Workspace/gamo-studio-artifacts/step18/delta2/DELTA2.md` (appended below with its SHA-256).
- **Fixed:** N1, L-D1, L-D2 and L-D3 (SM-B, SM-H, SM-R).
- **Mutants:** 25 of 26 caught; SM-D, as allowed, survives.
- **Suites, one run each:** scenario18 integration 11/11, unit 177/177.
- **Earlier probes:** the same answers as before.
- **Gate:** F15 closed on the Step 13 and Step 16 reports.
- **Verdict: met after listed non-blocking corrections.**

| Correction | Fix |
|---|---|
| SCENARIOS §6 did not say how a seeded start exists | Stated: only through the `rng_seed` fixture, so fixture-assisted and never earned; the game's own seed makes every fresh start the same seeded start |
| SM-D (reproduced ignoring the verdicts) survives | Stated in SCENARIOS §6: the package's scenario is hashed and cannot be edited between the recording and the play |

## Appended: the reviewer's report (unedited)

# Independent review — GAMO Studio Step 18 (#214): Scenario Lab - Fixtures, Legal Input and Reproducible Runs

- **Reviewer.** A separate agent context that did not build Step 18. Every result here was observed in this review's
  own worktree and Studio homes. Each designer claim cited below was run again here before it was used.
- **Commit under review.** `e8f8d7d7`. Step 18 was built in `f94ed6c8` and amended in `e6263a12`.
- **Worktree.** `/home/merti/Workspace/gamo-studio-review/step18/wt`, detached at `e8f8d7d7`. Its `node_modules` was a
  symlink to the designer's. Both were removed at the end.
- **Studio homes.** All under `/home/merti/Workspace/gamo-studio-review/step18/`:
  - `home` (`GAMO_STUDIO_HOME`) and its `probe-*` sub-homes, for the in-process probes;
  - `home-cli`, `home-repro` and `home-repro-moved`, for the CLI-only probes. Each probe started and stopped its own
    daemon;
  - test temp: `tmp`.
- **Machine.** 58 GB RAM, with swap full (8191/8191 MB) throughout. MemAvailable was 9.9–11.2 GB at every start.
  Load average ranged 1.7–6.2. Other agents' integration suites (snapshot12, replay13, evidence14, content17) ran on
  the host at the same time. Every log starts with `uptime` and `free -m`.
- **Isolation.** Godot ran only as Studio sessions, with private XDG homes under the review homes. No real user
  folder was read or written. No commit, push, GitHub comment or message to another session.

## Verdict

**NOT MET.**

What holds:

- The CLI alone runs every reference scenario repeatably (MET).
- A failure package reproduces an injected regression tick for tick, for a data regression and for a code
  regression, and stops reproducing after the fix (MET).
- Runs are labelled from the clock that actually ran.

Two acceptance criteria fail: **"no test-only path counted as earned gameplay"** and **"distinguishes fixture
provenance"**.

- **F1, F2.** Fixture-made state reaches an `earned: true` scenario result through a start checkpoint, by five
  routes. Every route uses only ordinary Studio commands, and one needs no fixture permission at all.
- **F3.** The stall watchdog does not notice a frozen game. A wall deadline on a frozen game leaves no report and no
  package.
- **F4.** A package is not self-contained: `scenario.reproduce` plays the home's replay-store copy, not the package's
  verified copy. `scenario.json` is in no hash.
- **F5.** Fixtures run outside fixture sessions.
- **F6.** Reports carry no build or source identity.
- **Dependencies.** Steps 12, 13, 14 and 17 are still open (ROADMAP: 12/13 "delta-3 not met", 14 "delta not met",
  17 "review next"). By Step 00's gate rule, Step 18 cannot close before they pass, whatever this review finds.

## Acceptance criteria

| # | Criterion (issue #214) | Result | Evidence (this review) |
|---|---|---|---|
| A1 | The CLI alone runs repeatable, actual reference scenarios | **MET** | `logs/p_cli.log`. Daemon plus `gstudio` only. All 10 library scenarios validated, inspected and run ×3: all pass, `repeatable: true`, one tick and one state hash per scenario (table below). `completion` also ran ×2 in each of four clocks (rendered engine-fixed-step 1x, 20x, rendered stepped, headless 1x). All give hash `de96cbef3f6e…` and tick 338. Without `--allow fixture`, both fixture scenarios are refused with `E_PERMISSION`. Also the designer's suite in this worktree: integration 5/5 (`logs/integ18_run1.log`, 235 s at load ≤ 6.2) and unit 3/3 (`logs/unit18.log`). |
| A2 | Distinguishes fixture provenance | **PARTLY** | Holds for a scenario's own fixtures, and for a start checkpoint saved with a control still on (`L0-run`: fixture-assisted, not earned). Fails for four other start routes (F1), for runner-held controls (F2), and in `scenario.inspect` (F11). |
| A3 | The replay reproduces an injected regression | **MET** (with F4) | `logs/p_reproduce.log`. **Data** regression (exit price 4, `content.apply`): completion fails at `max_ticks` 400; `scenario.reproduce` gives `reproduced: true, equal: true`; after `content.revert` it gives `reproduced: false`, first divergence at tick 338. **Code** regression (`main.gd` `_coins_needed() + 1`, not tested by the designer): the same pattern. **Moved package** (`logs/p_reproduce2.log` R2): the package alone was copied into a fresh home with no run record and an empty replay store, and a daemon was started there. It gives `reproduced: true, equal: true`. |
| A4 | No test-only path counted as earned gameplay | **NOT MET** | F1 and F2: five routes end in `provenance: headless-simulation, earned: true` on fixture-made state. |

### The execution prompt's items

| Item | Result | Evidence |
|---|---|---|
| Versioned format: start (checkpoint / seed / fresh), preconditions, tick-addressed legal input, assertions, end, artifact policy | **PARTLY** | All present (`scenario.schema.json`, format_version 1). Problems: there is no non-fixture "seed" start, and a seed is reachable only through the `rng_seed` fixture. `scenario.validate` passes inputs that the run then refuses (F9). |
| `scenario.list/inspect/validate/load/run/report` | **MET** (low notes) | Each one exercised through the CLI (`p_cli.log`). `load` returns a session at tick 0 with the inputs scheduled. Notes: F11 (inspect), F12 (report). |
| Five labels, kept apart | **PARTLY** | The clock part holds. Rendered engine-fixed-step 1x is `natural`, and its effective speed measured 0.877 (the level load counts). Rendered 20x and rendered stepped are `accelerated-natural`. Headless is `headless-simulation`. Synthetic is `synthetic-unit`, `earned: false`. The fixture part does not hold (F1, F2). |
| Fixtures only in isolated QA builds and saves; no accidental injection of production state | **PARTLY** | A fixture session is private and needs `--allow fixture` (refused without it). But adapter fixtures and runner-held controls run in sessions without test hooks (F5). Checkpoints from fixture sessions go into the shared `qa` namespace, where an ordinary caller restores them (F1 route 3). |
| Scenarios: movement/collision, last item, full inventory, rare reward, save mid-action, locked gate, automation stress, completion | **PARTLY** | All present and passing. Game mutations and the regression runs confirm five of them: full-inventory (G1), the rare-reward pair (G3), the locked gate's price (G4), movement-collision (G6) and completion (R1, R5). Three do not test all their title claims: save-mid-action (G2, G2b), locked-gate (G5) and automation-stress (G7). See F8. |
| Data-driven per-game scenario adapters | **MET** for the reference | `studio.json` `scenarios.dir` and the home library. Other games are deferred to Steps 27–30, as stated. |
| Exact tick advance until a predicate, with a wall deadline and a watchdog | **PARTLY** | The predicate end is exact (ticks 338, 258, 300, 310, 360, 620; repeatable). A deadline ends a game that is still running. The watchdog fails on a frozen game, and so does the deadline's report (F3). Long deadlines: F7. |
| Checkpoint on failure, and a replay package | **PARTLY** | A failed run leaves scenario, report, replay, failure checkpoint (or the reason it is missing), and hashes. The reference's own regression never gets a failure checkpoint: it is refused because the player touches the exit (`R1-package`). Integrity and self-containment: F4. A frozen run leaves nothing: F3. |
| Global contract: source provenance, structured artifacts | **PARTLY** | F6: a report names no build, source tree, scenario-document hash or start-checkpoint identity. |
| Tests including failures; mutations | **PARTLY** | 12 mutants of the guarantees: 4 caught, 8 survive the Step 18 suite (F14). |
| Docs, Progress, TESTS | **PARTLY** | F13: overclaims. |
| Dependencies 09, 11–14, 17 accepted first | **NOT MET** (gate) | #208, #209, #210 and #213 are open. ROADMAP rows 12–14 and 17. |

### A1 detail: the CLI-only runs (`logs/p_cli.log`)

| Scenario (×3, `--allow fixture`) | pass | repeatable | label / earned | end | state hash | effective speed |
|---|---|---|---|---|---|---|
| movement-collision | true | true | headless-simulation / true | max_ticks@130 | c4132652376e | 176, 147, 159 |
| last-item | true | true | headless-simulation / true | until@258 | 71ce2a469d39 | 207, 210, 205 |
| full-inventory | true | true | fixture-assisted / false | max_ticks@120 | 8a313f2b8bec | 160, 162, 165 |
| rare-reward | true | true | headless-simulation / true | until@360 | a0d3f35e2053 | 251, 255, 216 |
| rare-reward-forced | true | true | fixture-assisted / false | until@60 | 67e8a8554762 | 196, 183, 177 |
| save-mid-action | true | true | headless-simulation / true | until@620 | 6795db7682a8 | 232, 248, 252 |
| locked-gate | true | true | headless-simulation / true | until@300 | deb86aebeaee | 210, 213, 204 |
| automation-stress (20x) | true | true | headless-simulation / true | until@310 | 285a7c47de65 | 19.93, 19.93, 19.93 |
| completion | true | true | headless-simulation / true | until@338 | de96cbef3f6e | 7.2, 7.2, 7.2 |
| content-valid | true | true | synthetic-unit / false | answered | — | — |
| completion, rendered engine-fixed-step 1x (×2) | true | true | natural / true | until@338 | de96cbef3f6e | 0.877, 0.877 |
| completion, rendered 20x (×2) | true | true | accelerated-natural / true | until@338 | de96cbef3f6e | 4.18, 4.26 |
| completion, rendered stepped (×2) | true | true | accelerated-natural / true | until@338 | de96cbef3f6e | 4.70, 4.68 |
| completion, headless engine-fixed-step 1x (×2) | true | true | headless-simulation / true | until@338 | de96cbef3f6e | 0.878, 0.877 |

The 1x natural run took 6.43 s on the wall clock for 338 ticks (5.63 s of game time plus the level load), so the
`natural` label is true to the clock.

## Findings

Severity: HIGH breaks an acceptance criterion; MEDIUM breaks a stated guarantee of the step or its docs; LOW is a
gap in coverage or wording.

### F1 — HIGH — Fixture help is laundered into `earned: true` through a start checkpoint

**What fails.** A checkpoint is marked as fixture-tainted only by `header.fixture_controls`. That field is written
only when a control shows in `control.active` at the moment of the save
(`src/features/snapshot/commands.mjs:73-75`). The marker therefore records whether a control is on now. It does not
record whether this state was made with a fixture. Four ordinary routes clear it:

| Route | Probe and log | What happened |
|---|---|---|
| 1. Turn the control off before the save (`coins`) | `probes/p_launder.mjs`, `logs/p_launder.log` `L1-*` | `control.seed coins on value 9`, then `control.seed coins on:false`. `control.active` goes from `["coins"]` to `[]`, and coins stays at 9. `snapshot.save` writes no `fixture_controls`. A scenario starting from it, with no fixtures, walks through the exit without touching a coin: `pass: true`, `headless-simulation`, **`earned: true`**, exit at tick 265, 0 coin events. |
| 2. The same with `rng_seed` | `L2-*` | The RNG is reseeded to 3 and the control turned off before the save. The "forced" sparkle at tick 60, which `rare-reward-forced` labels fixture-assisted, comes back **`earned: true`**. |
| 3. Restore and save again, as an **ordinary caller** (no `--allow fixture`) | `probes/p_launder2.mjs`, `logs/p_launder2.log` | The T-SCN-TAINT-style checkpoint `tainted-coins` (`fixture_controls: ["coins"]`) is restored. `control.active` is then `[]`, the coins are 9, and it is saved as `relaundered` (`fixture_controls: null`). The same scenario run from it, by an ordinary caller, gives **`earned: true`**. No privileged command is used after the first save. |
| 4. A replay recorded from such a restore | `probes/p_launder3.mjs`, `logs/p_launder3.log` | A replay recorded after restoring `tainted-coins` is typed `normal`, with `header.fixture_assisted: false` and `input_levels: ["action"]`. `replay.play` by an ordinary caller gives `equal: true`. The replay path's own fixture guard (`replay/commands.mjs:61`) only looks at fixture entries. |

Two adapter controls erase themselves once used: `restore_rng` and `restore_corrupt` (`adapter.gd:389-394`). So they are never in `control.active` after they act, by construction; this was read in the code, not run. `restore_rng` moves the RNG state, which is outside the state hash.

The control case behaves as designed: the same checkpoint saved with the control still on is labelled
`fixture-assisted` (`L0-run`). The designer's T-SCN-TAINT covers only that case. Yet TESTS.md says it "Fails when
fixture help laundered through a save" (see F13). The `replay.record.start` refusal message itself tells the caller
to "turn them off (control.seed … on: false) first", which is route 1.

**Why it matters.** The issue's acceptance is "no test-only path counted as earned gameplay". Threat model T-18
(fixture leak, severity H) names exactly this outcome. The design rule (SCENARIOS §3) is that "fixture help cannot
be laundered through a save". It can, in one save (routes 1–2) or in two saves with no privilege (route 3).

**Reproduce.**
```
export GAMO_STUDIO_HOME=…/step18/home
node probes/p_launder.mjs  <wt>/gamo-studio    # L1, L2 (and L3, L4: F2, F5)
node probes/p_launder2.mjs <wt>/gamo-studio    # route 3
node probes/p_launder3.mjs <wt>/gamo-studio    # route 4
```

**Suggested fix.**
1. Make taint a property of the session, kept by the gateway: the set of every control ever accepted (on or off,
   adapter or runner), plus "a fixture environment", plus "restored from a tainted checkpoint or replay".
2. `snapshot.save` writes that set, not `control.active`.
3. `snapshot.restore` and `replay.play` of a tainted checkpoint or replay need `--allow fixture`, and they carry the
   taint into the new session.
4. `replay.record.start` copies the taint into the header (type `fixture`).
5. `scenario.run` reads the taint from the session, not from `control.active`.
6. Add the four routes above as must-fail tests.

### F2 — HIGH — Runner-held test controls (`skip_tick`, `hold`, `barrier`) are never reported, so nothing records them

**What fails.** `control.active` answers from the adapter's `bypass` only (`runner.gd` "control.active" →
`adapter.active_controls()`). `skip_tick`, `hold` and `barrier` are handled by the runner itself, in `_seed_apply`,
and never reach `bypass`. In `L3`, all three were switched on in a session without test hooks. `skip_tick` at
tick 5 really skipped a tick: the game tick was 9 when the runner tick was 10, against 10/10 naturally. `hold` and
`barrier` were on but had nothing to act on in those ten ticks, since the reference holds only at its banner and
its level load. All three were still on when `snapshot.save` ran. Yet `control.active` was `[]` after each seed, and the checkpoint has no
`fixture_controls`. A scenario from it is `headless-simulation`, **`earned: true`** (`L3-run`).

The SCENARIOS doc lists the provenance input "a start checkpoint taken while a fixture control was on". For these
three controls that is never detected, even while they are on.

**Fix.** Report runner-held controls in `control.active` (and in the session taint of F1). Add a test that seeds
each runner-held control and checks the checkpoint header.

### F3 — MEDIUM — A frozen game is not caught by the watchdog, and the deadline then leaves no report or package

**Probe.** `probes/p_watchdog.mjs`. A scenario runs at 1x engine-fixed-step. While it advances, the runner's own
test-hook command `block` (fixture sessions only) freezes the game for 30 s, so no tick runs.

- **`stall` variant** (`stall_ms` 2000, deadline 60 s, `logs/p_watchdog_stall.log`). The watchdog never fired. The
  run ended at the 60 s deadline: `reason: deadline`, tick 1800, `wall_ms` 60022. The game had been frozen for
  30 s, 15 times the stall bound.
  - Cause: `advanceToEnd` (`scenario/commands.mjs:91-94`) only compares ticks from `time.state` answers that
    succeed. A frozen runner does not answer, `s.ok` is false, and the callback returns. A frozen game is the
    case a watchdog exists for.
- **`deadline` variant** (deadline 8 s, `logs/p_watchdog_deadline.log`). The run did not end at 8 s. After the
  abort, the post-advance `state.get` waited for the frozen runner. `scenario.run` returned **`E_TIMEOUT`
  ("state.get exceeded 10000 ms")** 25 s after the freeze began.
  - No report was written to `runs/`, there is no package and no replay, and the session was killed.
  - The issue's "checkpoint on failure and replay package" therefore yields nothing for a hang. SCENARIOS §4 says
    the end reason "is said: until, max_ticks, deadline or stalled"; here it was not.

The designer's T-SCN-DEADLINE "stall" case is a 1/1000x clock, which answers `time.state` normally, so it does not
cover a freeze. TESTS.md says T-SCN-DEADLINE fails for "a run that hangs"; it was never exercised.

**Fix.**
- Count a failed or timed-out `time.state` as no progress, measured from the last tick actually observed.
- On `stalled` or `deadline`, bound every later read by the remaining budget.
- If the runner does not answer, kill the session and still write the report (reason `stalled`/`deadline`,
  `state_hash: null`, "runtime unresponsive") and a package. The replay recorded so far may not be fetchable; then
  say so in the package.
- Test it with `block` during a run.

### F4 — MEDIUM — A package is not self-contained, and part of it is in no hash

Probes: `probes/p_reproduce.mjs` (`logs/p_reproduce.log`) and `probes/p_reproduce2.mjs` (`logs/p_reproduce2.log`).

- **`scenario.reproduce` plays the home's replay-store copy when one exists, not the package's verified copy.** It
  copies the package's replay into the store only `if (!fs.existsSync(rp))` (`scenario/commands.mjs:237`); the same
  holds for the start snapshot at line 239.
  - `R4a`: the store copy is corrupted and the package left intact (its hashes verified). Reproduce fails with
    "replay.play: … is corrupt (checksum mismatch)".
  - `R4b`: the store copy is replaced by a valid, re-checksummed replay whose first input is one tick later.
    Reproduce answers `reproduced: false`, first divergence at tick 1, while the verified package would reproduce.
    `R4c` restores the store copy and gets `reproduced: true`.
  - The answer therefore depends on the home, not on the package. SCENARIOS §5 says "A package is self-contained …
    It checks the hashes and puts the replay back in the store".
- **`scenario.json` is in no hash.** `package.json` lists `report`, `replay`, `start`, `failure` and `picture`, but
  not the scenario (`commands.mjs:138-154`; seen in every package written here). Reproduce re-reads its assertions
  from that unhashed file (line 245). `R3a`: changing the scenario's state check from `level == 2` to `level == 1` raised no integrity error. A genuine reproduction (play `equal: true`) came back as **`reproduced: false`**. SCENARIOS §5 says "`package.json` with every file's
  hash".
- **`package.json` has no checksum of its own.** Editing `report.json` alone is caught (`R3b`: "the package's report
  changed after it was written"). Editing `report.json` together with its hash in `package.json` is not (`R3c`: no error; `equal: true`, yet **`reproduced: false`**). The architecture says forging is not defended against. A canonical checksum like the replay's
  still turns an edit into a detected corruption.
- **A side effect of a failed reproduce.** In a home without a daemon (`R2` in `p_reproduce.log`), reproduce failed
  with `E_SESSION`, but only after it had copied the replay into that home's store.

**Fix.**
- Hash `scenario.json`, and give `package.json` a canonical self-checksum.
- Have reproduce play from the package. Copy it to a temporary name, or refuse if the store copy's bytes differ
  from the package's.
- Do nothing to the home until the play can start.
- Add tamper tests: the scenario, the store copy, and the manifest.

### F5 — MEDIUM — Fixtures run outside fixture sessions

SCENARIOS §3 says "Fixtures run only in a fixture session: an isolated QA build … with the test hooks on". In
`L4`, a session was started **without** `fixture_env`: `session.json` grants show `fixture_env: []`. It accepted
`control.seed coins value 7`, and coins became 7.

- The adapter's Step 18 controls (`seed_bypass` `coins`, `rng_seed`) and the runner's default branch check no
  `_test_hooks`, unlike `rebase_window`, `game_mute`, `load` and the other hook-only controls in `runner.gd`.
- The runner-held `skip_tick`, `hold` and `barrier` need no hooks either (`L3`).
- For a scenario with a checkpoint start, `prepare` restores with `snapshot.restore` and never asks for a fixture
  session, so its fixtures always run in a session without hooks.
- The only barrier is the `fixture` ceiling on `control.seed`. Mutant SM-F, which never requests a fixture session,
  **survives** T-SCN-CLI and T-SCN-LIBRARY (`logs/p_mutate.txt`). Without `--allow fixture` the refusal still comes,
  from `control.seed`'s ceiling instead of from the fixture session.

**Fix.**
- Refuse `control.seed` in a session that is not a fixture session (in the gateway, or by checking `_test_hooks`
  in the runner and the adapter).
- Start checkpoint-start scenarios that have fixtures as fixture sessions.
- Add a test that a session without hooks refuses `coins`.

### F6 — MEDIUM — A run report says nothing about which build, data or start produced it

A report has only `run, scenario, title, project, pass, provenance, end, assertions, preconditions, state_hash,
wall_ms, package, replay, session` (seen in `home/probe-launder/scenarios/…/runs/*.json`). It lacks:

- the source commit and source-tree hash, and the dirty flag (`include_dirty` defaults to **true**);
- the adapter, SDK and engine identity;
- the hash of the scenario document;
- the start checkpoint's name and sha256.

Passing runs keep no replay by default (`on_failure`), so an `earned: true` report cannot be tied to any build. Run `completion` with the regression applied through `content.apply` and again with
it reverted: the two reports differ only in verdict and state hash, and neither names the data revision. The Global contract names "source provenance" for every capability.

**Fix.** Put the session identity (`identity_sha256`, `source_tree_sha256`, dirty), the scenario sha256 and the
start checkpoint's sha256 into each report and each package.

### F7 — MEDIUM — The format allows wall deadlines that a run cannot honour, and a long run ends in an undeclared "error"

`probes/p_longdeadline.mjs`, `logs/p_longdeadline.log`. A valid scenario: 54,000 ticks at 1x (15 min), with
`wall_deadline_ms` 900000. The schema allows up to 3,600,000.

- It ended after **590 s** with `end.reason: "error"` and `E_TIMEOUT` "runner did not answer clock.advance within
  590000 ms", `pass: false`.
- `time.advance` times out at 600 s, and the runner request at 590 s. `scenario.run` itself times out at 30 min, and
  it is not cancellable.
- So any run longer than about 10 min fails as an error, whatever its deadline. `error` is not one of the end
  reasons SCENARIOS §4 lists (`until`, `max_ticks`, `deadline`, `stalled`).

Long natural-play soak runs are a normal QA case.

**Fix.**
- Advance in bounded chunks, carrying `until` across chunks, so only the scenario's deadline ends a run.
- Or cap `wall_deadline_ms` in the schema at what the run can do.
- Declare `error` as an end reason.
- Make `scenario.run` cancellable.

### F8 — LOW — Three reference scenarios do not test every claim in their titles

Probe `probes/p_gamemut.mjs` (`logs/p_gamemut.log`) changes the game one way at a time in the review worktree, runs
the scenario that should catch it, and restores the game.

| Game mutation | Scenario | Result | What it shows |
|---|---|---|---|
| G1: the wallet cap ignored | full-inventory | **fails** (coin picked, coins 10) | full-inventory depends on the data cap ✓ |
| G2: the autosave cancels the dash (`player.dash_left = 0` in `_autosave`) | save-mid-action | **passes** (hash `3ea7…` ≠ baseline `6795…`) | "the dash goes on" is not checked: `dash_left == 0` and `dashes == 1` hold either way |
| G2b: `dash_ticks` 6 → 1 (the dash is over before the save at 600) | save-mid-action | **passes** | "the save lands in the middle of a dash" is not checked either |
| G3: the sparkle scripted at tick 360, no RNG | rare-reward / rare-reward-forced | passes / **fails** | rare-reward alone cannot tell RNG from a script. The pair can: the forced one depends on the seed ✓ |
| G4: the gate ignores its price | locked-gate | **fails** (exit event, level 2) | ✓ |
| G5: the exit moved off the route (data `exit.at` y 320) | locked-gate | **passes**, with the identical state hash `deb86aebeaee` | "walking into the exit" is not checked: only `player.x ≥ 585`. In the real game the player does end inside the gate (600,180), but nothing asserts contact |
| G6: the block removed (data) | movement-collision | **fails** (x 420) | ✓ |
| G7: the game takes 3 ms per tick, so 20x cannot keep up | automation-stress | **passes**, effective speed 4.66x | "the clock keeps up" in its title is not asserted |
| G8: an unseeded `randi()` changes `marks` | completion ×3 | `repeatable: **false**`, three hashes | the real `repeatable` check works (its tests never show it false: SM-E) ✓ |

**Fix.**
- save-mid-action: assert the player's end position, which carries the dash's 54 px, and that the dash began
  before and ended after tick 600 (`dash` at 598 with `dash_ticks` ≥ 3, read from the data).
- locked-gate: assert `player.y` inside the gate as well, or emit and assert a "gate refused" event.
- automation-stress: assert `end.effective_speed ≥ ~19`. The format can't do that yet; add an end-field assertion.

### F9 — LOW — `scenario.validate` passes inputs and paths that the run refuses

- **An input before a checkpoint start's tick.** A scenario starting from a checkpoint at tick 2, with an input at
  tick 1, validates `ok: true`. The run fails with **`E_INTERNAL` "scenario.run failed with E_TICK_PAST, which it
  does not declare (a Studio defect)"** (`logs/p_validate_pastinput.log`). The registry itself calls that a defect.
  Validate also compares absolute input ticks with `max_ticks`, which is relative for a checkpoint start.
- **`..` file paths.** `files-dotdot` and `files-deep` (`user://../…`) validate `ok: true`, and the runner refuses
  them at run time with `E_PATH` (`logs/p_files.log`).

**Fix.**
- Validate inputs against the checkpoint's tick, and give the end bound its meaning relative to that start.
- Declare `E_TICK_PAST` on `scenario.run`.
- Reject `..` in the schema's `file` pattern.

### F10 — LOW — A save file that exists but is not JSON is reported as "does not exist"

`files-prefs2` (`logs/p_files.log`): the menu tap writes `user://prefs.cfg` (a ConfigFile; on disk in the session's
private folder, first line `[ui]`). The assertion detail says **"user://prefs.cfg does not exist"**. A corrupt JSON
save would be described the same way. (`files.read` itself held: `..` is refused, and `user:///etc/hostname`
resolves inside the user folder and is "does not exist".)

**Fix.** Report "exists, not JSON (n bytes)" separately from a missing file.

### F11 — LOW — `scenario.inspect` predicts `earned: true` for a run that will be fixture-assisted

`L0-inspect`: for a scenario whose start checkpoint carries `fixture_controls: ["coins"]`, inspect says
`headless-simulation, earned: true`. The run from it says `fixture-assisted, earned: false`. Inspect ignores the
start (`scenario/commands.mjs:178`).

**Fix.** Read the start checkpoint's header in inspect (once F1's taint exists, read that).

### F12 — LOW — `scenario.report` does not give "the latest of each scenario"

Its summary says "one by its run id, or the latest of each scenario". It actually returns the last N reports by
file name (`scn-<id>-<stamp>`, sorted). With `limit: 2` over five scenarios, the answer was the two alphabetically
last (`relaundered-exit`, then `tainted-exit` from 6 minutes earlier), not one per scenario and not the newest first.

**Fix.** Group by scenario and take the newest of each, ordered by time, or reword the summary.

### F13 — LOW — Documents and evidence that claim more than the behaviour

- **`Progress.md`** says "Mutations: `step18/mutations.txt` (12 caught of 14)". The file has **12** mutations:
  10 caught, 2 not caught (`grep -c "NOT caught"` = 2). The survivors re-run (`mutations_survivors_rerun.txt`,
  4/4) was made on "c817f2f2+ uncommitted", not on a commit.
- **`TESTS.md`**:
  - T-SCN-TAINT "Fails when: fixture help laundered through a save". It only covers a save taken with the control
    on; F1 launders it in one or two saves.
  - T-SCN-DEADLINE "Fails when: a run that hangs". A hang was never exercised, and it yields no report (F3).
- **`SCENARIOS.md`**:
  - §1 and §3, and the T-SCN-LIBRARY title, say the sparkle is "earned at tick 360 in **natural** play". That run is
    headless and its label is `headless-simulation`; the test asserts that label. It uses the label's name for a
    run that carries a different label.
  - §3: "Fixtures run only in a fixture session". F5 shows otherwise.
  - §3: "fixture help cannot be laundered through a save". F1 shows otherwise.
  - §5: "`package.json` with every file's hash"; F4 shows `scenario.json` has none.
  - §5: "A package is self-contained". F4 shows reproduce uses the store copy.
- **`SNAPSHOTS.md` §1** reserves the snapshot namespace `fixture` for Step 18 fixtures. Step 18 does not use it:
  fixture-session checkpoints go into `qa`.
- **The completion comment on #214** ("픽스처 도움을 세이브로 세탁할 수 없습니다", i.e. fixture help cannot be
  laundered through a save) repeats the T-SCN-TAINT claim (F1).

### F14 — LOW — Mutation testing: 8 of 12 mutants of the guarantees survive the Step 18 suite

Each mutant changes one line in the review worktree. The relevant Step 18 integration test(s) are run with
`--test-name-pattern`, and the file is restored with `git checkout` (`probes/p_mutate.py`; `logs/p_mutate.txt`, the
full output of each run in `logs/p_mutate.txt.SM-*.out`). The load average was 2.4–3.7 throughout, and the worktree
was clean afterwards (`logs/chain.log`).

| Mutant | Test(s) run | Result |
|---|---|---|
| SM-A `snapshot.save` never writes `fixture_controls` | T-SCN-TAINT | caught |
| SM-B the run ignores `control.active` | CLI, LIBRARY, TAINT | **survives** (redundant today: nothing but the scenario's own fixtures can be active) |
| SM-C reproduce skips the package hash check | REGRESSION | **survives** (no tamper test) |
| SM-D `reproduced = play.equal` (verdicts ignored) | REGRESSION | **survives**. The designer's "different play, same verdict" case tests the other half |
| SM-E `repeatable` always true | CLI | **survives**. No test shows `repeatable: false`; the real code does say false (G8) |
| SM-F no fixture session ever requested | CLI, LIBRARY | **survives** (F5) |
| SM-G `files.read` does not check the private root | LIBRARY | **survives** (no negative test) |
| SM-H `files.read` accepts `..` | LIBRARY | **survives** (no negative test). Other suites that share `_read_game_files`, such as snapshot12, were not run |
| SM-I a synthetic scenario may run a non-read command | LIBRARY | **survives** (no negative test) |
| SM-J the stall watchdog never fires | DEADLINE | caught |
| SM-K the label ignores the start checkpoint | TAINT | caught |
| SM-L a failure keeps no replay | REGRESSION | caught |

**Fix.** Add the negative tests named in F1–F5, and add three more:

- a tampered package;
- `files.read` with a foreign root and with `..`;
- a synthetic scenario naming a write command.

### F15 — gate — Dependencies not accepted

Step 18 depends on 09, 11–14 and 17. #208 (12), #209 (13), #210 (14) and #213 (17) are open. ROADMAP:

- 12 and 13: "delta-3 not met … paused";
- 14: "delta not met";
- 17: "review next".

Step 00's global rule is "Proceed only after dependencies have verified technical acceptance". Several findings
here sit on those dependencies: F1 route 4 is in the replay path (13), and F1 route 3 and F4 are in
checkpoint/restore (12). They are reported here because Step 18's own claims depend on them.

## What held (tried and not broken)

- **Legal input only.** Scenario inputs are actions (`input.batch`; the runner refuses an action not in the
  InputMap) or gestures (key, mouse, touch, through the game's own input handling). The schema gives a scenario no
  other way to act. Neither the reference game nor the runner has a debug key. Fixtures are a separate, labelled
  list. A fixture entry with `on: false` changes no state in any control (checked in `_seed_apply` and
  `seed_bypass`).
- **The permission boundary for a scenario's own fixtures.** Both fixture scenarios are refused without
  `--allow fixture` (CLI, `p_cli.log`).
- **Synthetic scenarios** run only read commands (`registry.describe`; an unknown command is refused). They are
  `synthetic-unit, earned: false`.
- **Labels follow the clock.**
  - A rendered `--mode step` run is `accelerated-natural`, never `natural`.
  - `natural` happened only for rendered engine-fixed-step at 1x, whose measured effective speed was 0.877. The
    remainder is the level-2 load: 338 ticks took 6.43 s.
  - The state hash is the same in every clock.
- **Repeatability.** Every scenario ×3, and the four clocks for completion (`p_cli.log`). A game with an unseeded
  RNG is reported `repeatable: false` (G8).
- **The deadline on a running game** (designer's T-SCN-DEADLINE, re-run) and the 1/1000x stall case.
- **`files.read`** stays inside the session's user folder: `..` is refused with `E_PATH`, and
  `user:///etc/hostname` resolves inside it (`p_files.log`).
- **Regression reproduction** for data and code regressions, with divergence after the fix (`p_reproduce.log`
  R1/R5).
- **Tampering `report.json` alone** is detected (`R3b`).
- **A moved package** reproduces from the package alone, in a fresh home with an empty replay store and no run
  record (`R2`).

## The designer's evidence against this review

The designer's files as read (sha256):

- `step18/run4.log`: `f45827e8…`
- `step18/mutations.txt`: `ffb1e949…`
- `step18/mutations_survivors_rerun.txt`: `eda4e9b9…`
- `regress_e6263a12.log`: `248dbaf4…`

All are under `~/Workspace/gamo-studio-artifacts/`.

| Claim | This review |
|---|---|
| `run4.log`: integration 5/5, unit 3/3 | Reproduced: 5/5 in 235 s at load ≤ 6.2 (`logs/integ18_run1.log`); 3/3 (`logs/unit18.log`). |
| Completion run twice: tick 338, same hash | Reproduced ×3 and in four clocks: hash `de96cbef3f6e…`. |
| Fixture refused without `--allow fixture`, then labelled fixture-assisted | Reproduced. But other routes reach earned (F1, F2). |
| Sparkle earned at 360, forced at 60 not earned | Reproduced (headless, not "natural": F13). The forced state launders to earned (F1 route 2). |
| Deadline and stall end runs | Reproduced for a running and a slow clock. Not for a frozen game (F3). |
| Injected regression reproduced; diverges after the fix | Reproduced (data and code). |
| "Removed run records → still reproduces from the package" | Reproduced, also moved to a fresh home (`R2`). But reproduce plays the home's replay-store copy when there is one, and `scenario.json` is unhashed (F4). |
| Mutations "12 caught of 14" | The file shows 10 of 12 (F13). This review: 12 mutants, 4 caught, 8 survivors (F14). |
| `regress_e6263a12.log`: unit 159/159, integration 193/193 | The full integration suite (40 min) was not re-run: the host's swap was full and other agents' suites were running. The unit suite in this worktree: **159/159** (`logs/unit_all.log`). |

## Probes and logs (all under `/home/merti/Workspace/gamo-studio-review/step18/`; hashes in `SHA256SUMS`)

| Probe | Log | What it checks |
|---|---|---|
| — (designer's tests) | `logs/unit18.log`, `logs/integ18_run1.log` | `tests/unit/scenario18.test.mjs`, `tests/integration/scenario18.test.mjs` |
| `probes/p_cli.sh` | `logs/p_cli.log` | A1: CLI only, daemon, every scenario ×3, four clocks, refusals, report, load |
| `probes/p_launder.mjs` | `logs/p_launder.log` | F1 routes 1–2, F2 (L3), F5 (L4), F11 (L0-inspect) |
| `probes/p_launder2.mjs` | `logs/p_launder2.log` | F1 route 3 (restore and re-save, ordinary caller) |
| `probes/p_launder3.mjs` | `logs/p_launder3.log` | F1 route 4 (replay typed normal) |
| `probes/p_watchdog.mjs` | `logs/p_watchdog_stall.log`, `logs/p_watchdog_deadline.log` | F3 |
| `probes/p_reproduce.mjs`, `probes/p_reproduce2.mjs` | `logs/p_reproduce.log`, `logs/p_reproduce2.log` | A3, F4 |
| `probes/p_gamemut.mjs` | `logs/p_gamemut.log` | F8, and `repeatable` under nondeterminism |
| `probes/p_files.mjs`, `probes/p_files2.mjs` | `logs/p_files.log` | `files.read` confinement, F9 paths, F10 |
| `probes/p_pastinput.mjs` | `logs/p_validate_pastinput.log` | F9 |
| `probes/p_longdeadline.mjs` | `logs/p_longdeadline.log` | F7 |
| `probes/p_mutate.py` | `logs/p_mutate.txt` (+ `.SM-*.out`) | F14 |
| `probes/chain.sh` | `logs/chain.log` | sequencing of the probes that edit the worktree, with memory checks |

## Cleanup

`probes/finish.sh` does the following:

1. Stops any review daemon still running.
2. Counts the Godot processes left under the review directory; the count must be 0.
3. Removes the `node_modules` symlink, then removes the review worktree with `git worktree remove`.
4. Writes `SHA256SUMS` over `probes/`, `logs/` and this file.

The Studio homes (`home*`, `tmp`) are kept with the probes' run records. The designer's worktree
`/home/merti/Workspace/gamo-studio-wt` was never written: everything ran in the review worktree, and its only
changes were the probes' and mutants' edits, each restored (`git status` was clean apart from the symlink).


SHA-256 of the report file: `2b47547a3971c447e670bdfa9f990b49e20f165669a3a518cb2db598b274363d` (archive `~/Workspace/gamo-studio-artifacts/step18/review/REVIEW.md`).

## Appended: the delta re-check report (unedited)

# Delta re-check — GAMO Studio Step 18 (#214) at `5f663dd3`

- **Reviewer.** The same separate agent context that wrote the first review (`../step18/REVIEW.md`). Every result
  here was observed in this re-check's own worktree and homes. It covers the corrections in `4b78f479` (F1, F3–F14)
  and `1b14fbf2` (F2).
- **Worktree.** `/home/merti/Workspace/gamo-studio-review/step18-delta/wt`, detached at `5f663dd3` (local, not
  pushed). Its `node_modules` was a symlink to the designer's; the lock file is byte-identical. Both the symlink and
  the worktree were removed at the end.
- **Homes.** `step18-delta/home` (`GAMO_STUDIO_HOME`) and its `probe-*` sub-homes. Plus `home-repro`,
  `home-repro-moved` and `home-long` for the CLI probes, each with its own daemon that the probe starts and stops.
  `GAMO_STUDIO_TEST_TMP` is `step18-delta/tmp`.
- **Machine.** Swap full (8191/8191 MB) throughout. MemAvailable was 10.1–11.2 GB at every start, and load average
  1.5–2.9. Every log starts with `uptime` and `free -m`.
- **Isolation.** Godot ran only as Studio sessions with private homes. The designer's worktree was never written.
  The reference's data and `main.gd` were restored by every probe that changed them; `git status` was clean after
  each step (`logs/chain.log`). No commit, push, comment or message.

## Verdict

**NOT MET** — one acceptance criterion still fails, through one remaining route.

- **Corrected and verified.** F2–F8 and F10–F12 hold against the same probes as the first review, plus a single
  run of the Step 18 suite (10/10) and the unit suite (177/177). Package integrity, the frozen-game watchdog, long
  runs, report identity and the library scenarios now behave as claimed.
- **Partly corrected.**
  - F9: inputs counted from a checkpoint start are still refused when inside the run (L-D1).
  - F14: 4 of 23 mutants survive (L-D3).
  - F13: the documents are corrected, but one new sentence is contradicted by N1.
  - F8: one residual, the gate's x (L-D2).
- **F1 is mostly corrected.** All four routes of the first review now stay fixture-assisted, and an ordinary caller
  is refused.
- **One route the first review did not try still launders fixture help into `earned: true`: N1 (HIGH).**
  1. `replay.record.start` in a tainted session writes its start checkpoint in the `replay` namespace **without the
     taint**.
  2. An ordinary caller restores it, with no `--allow fixture`, and saves it into `qa` clean.
  3. A scenario from that checkpoint goes through the exit with fixture coins, labelled `headless-simulation`,
     `earned: true`.
  - This breaks "no test-only path counted as earned gameplay", and SCENARIOS §3's new sentence "So no route
    launders help into earned play".
- **The F15 gate also still stands.** By the coordinator's message, the Step 13 and Step 16 re-checks are still
  running.

## Each finding at `5f663dd3`

| # | First review | Now | Evidence (this re-check) |
|---|---|---|---|
| F1 | HIGH: fixture help laundered through a start checkpoint, by four routes | **Corrected for the four routes; a fifth remains (N1, below)** | `logs/dp_launder.log`. Route 1 (`coins` off before the save) and route 2 (`rng_seed`): the checkpoint carries `["coins","fixture-session"]` and `["fixture-session","rng_seed"]` although `control.active` was `[]`. The run from it is refused for an ordinary caller (`E_PERMISSION`); with `--allow fixture` it is `fixture-assisted, earned: false`. Route 3: restoring as an ordinary caller is refused; restored with the permission, the session's taint is `["coins","fixture-session"]` and a new save keeps it. Route 4: the recording is typed `fixture` with `fixture_controls`, and `replay.play` by an ordinary caller is refused. |
| F2 | HIGH: `skip_tick`, `hold`, `barrier` unreported | **Corrected** | `D5-runner-held`: `control.active` lists each runner-held control as it is set, and the checkpoint carries `["barrier","fixture-session","hold","skip_tick"]`. |
| F3 | MEDIUM: a frozen game not caught; a deadline then left nothing | **Corrected** | `logs/dp_watchdog_*.log`, a 30 s freeze. Stall bound 2 s: `stalled`, `stopped_after_ms` 3503. Deadline 8 s: `deadline`, `stopped_after_ms` 8001. Both have `runtime_unresponsive: true` and write a report and a format-2 package (scenario, report, `replay_missing` with its reason); the session is stopped. The command returns 5 s after the stop (the stopped advance's grace), plus the frozen session's stop. Designer's T-SCN-HANG: stall at 8 s of run and 18 s in all; deadline at 13 s and 22 s (`logs/integ18.log`). |
| F4 | MEDIUM: the home's replay copy decided the answer; the scenario unhashed; the manifest unchecked | **Corrected** | `logs/dp_reproduce.log`, `logs/dp_reproduce2.log`. A tampered `scenario.json` gives `E_CHECK_FAILED` "scenario changed". `report.json` with its hash edited gives "manifest … checksum does not match". A corrupt or different valid home copy gives "the home already holds a different …replay.json". The moved package, in a fresh home with a daemon: `reproduced: true`. With no daemon: `E_SESSION` and no `replays/` written. Data and code regressions reproduce and stop reproducing after the fix (divergence at tick 338). |
| F5 | MEDIUM: fixtures outside fixture sessions | **Corrected** | `D5-ordinary-session`: `control.seed coins` and `skip_tick` in an ordinary session are refused (`E_PERMISSION`). The T-SCN-LAUNDER checkpoint-start scenarios with fixtures run in fixture sessions. |
| F6 | MEDIUM: no build or source in reports | **Corrected** | Every report and package report has `identity` (identity, source tree, `include_dirty`, SDK, adapter manifest, runtime), `scenario_sha256` and `start` (checkpoint, namespace, tick, sha256, taint). Seen in `dp_launder.log` (`start`) and the stall package. |
| F7 | MEDIUM: a run over ~10 min failed as `error` at 590 s | **Corrected** | `logs/dp_longcli.log`, **through the CLI and the daemon**: a 12-min run at 1x under a 15-min deadline ends `max_ticks` at 43200, `wall_ms` 720433, effective 0.999, pass. The CLI took 729 s. |
| F8 | LOW: three library scenarios did not test their titles | **Corrected** (one residual, L-D2) | `logs/dp_gamemut.log`. G2 (the autosave cancels the dash) now fails ("player.y is 252"); so do G2b (dash over before the save, "246"), G5 (the gate moved down, "exit.y is 320") and G7 (too slow for 20x, "effective_speed is 4.664"). G1, G3 (the pair), G4 and G6 are still caught; G8 still gives `repeatable: false`. |
| F9 | LOW: validate passed inputs the run refused | **Partly corrected** (L-D1) | `logs/dp_pastinput.log`. An input before the checkpoint start: validate says `input_before_start` and run says `E_TICK_PAST`, now declared. But an input inside the run counted from a checkpoint start is falsely refused, by validate and by run (L-D1). `..` save paths are refused by the format (`dp_files.log`). |
| F10 | LOW: a non-JSON save said "does not exist" | **Corrected** | `dp_files.log`: "user://prefs.cfg exists but is not JSON (21 bytes)". |
| F11 | LOW: inspect ignored the start's taint | **Corrected** for tainted checkpoints | `D6-inspect`: `fixture-assisted, earned: false`. (`N1-inspect` predicts earned, because N1's checkpoint carries no taint at all.) |
| F12 | LOW: report gave the last N by file name | **Corrected** | Designer's T-SCN-LONG-REPORT-VALIDATE passes here (`integ18.log`); the code groups by scenario, newest first. |
| F13 | LOW: documents overclaimed | **Corrected**, except one new claim (N1) | `Progress.md` now says 12 mutations, 10 caught. TESTS.md describes T-SCN-TAINT, T-SCN-DEADLINE and the new tests accurately. SCENARIOS uses "legal play". SNAPSHOTS says the `fixture` namespace is unused. SCENARIOS §3 now says "So no route launders help into earned play", which N1 contradicts. |
| F14 | LOW: 8 survivors of 12 mutants | **Mostly corrected** | 23 mutants (the first review's 12 re-anchored, plus 11 on the corrections): 19 caught, 4 survive (table below). Of the first 12, the survivors fell from 8 to 3 (SM-B, SM-D, SM-H). |
| F15 | gate: dependencies open | **Still open** | By the coordinator: Step 13 and Step 16 re-checks still running. Not verified here. |

## New findings

### N1 — HIGH — The replay's start checkpoint carries no taint: fixture help is still laundered into `earned: true`

**What happens** (`probes/dp_launder.mjs`, `logs/dp_launder.log`, `D4-recorded` and `N1-*`):

1. A fixture-tainted session records a replay. Its taint is `coins, fixture-session`: it was restored from `off-coins`
   with the permission.
2. Because the recording does not start at tick 0, `replay.record.start` writes a start checkpoint
   `from-tainted-start-28240597` in the `replay` namespace (`kind: replay_start`).
3. The replay itself is correctly typed `fixture` with `fixture_controls`. The start checkpoint's header has
   **no `fixture_controls`** (`start_checkpoint_fixture_controls: null`): it is written at `replay/commands.mjs`
   line 133, which does not read the session taint.
4. An **ordinary caller** (ceiling without `fixture`) restores it with
   `snapshot.restore --namespace replay --name from-tainted-start-28240597`.
   - `carryTaint` finds nothing to refuse.
   - The new session has coins 9 at tick 2 and taint `[]`.
5. The same ordinary caller saves it as `qa/via-replay-start`: `fixture_controls: null`.
6. A scenario from `via-replay-start` with no fixtures walks through the exit without touching a coin: `pass: true`,
   **`headless-simulation`, `earned: true`**. `scenario.inspect` predicts the same.

The same untainted checkpoint also travels in failure packages. A run from a checkpoint start keeps the replay's
start as `start.snap.json`, and `scenario.reproduce` places it back into the `replay` namespace. A restore of it
then follows steps 4–6. (This package path was read in the code, `scenario/commands.mjs` runOnce and reproduce's `place`; it was not run.)

**Why it matters.**
- It is the first review's F1, route 3, through the one snapshot writer that was not changed. `makeDocument` has two
  callers; `snapshot.save` writes the taint and the replay start does not.
- It breaks the acceptance "no test-only path counted as earned gameplay", and the new SCENARIOS §3 sentence "So no
  route launders help into earned play".
- T-SCN-LAUNDER's route 4 checks the replay but not its start checkpoint.

**Fix.**
- `replay.record.start` writes the session taint into its start checkpoint's header (`fixture_controls`).
- `snapshot.restore` and `snapshot.load` of the `replay` namespace then refuse and carry it like any other.
- Extend T-SCN-LAUNDER route 4: restore the recorded replay's start checkpoint as an ordinary caller (expect
  `E_PERMISSION`), and as a fixture caller check the session taint.
- One line of code and one test. But until it is in, the acceptance criterion does not hold.

### L-D1 — LOW — An input inside a checkpoint-start run is refused as "after the end"

`logs/dp_pastinput.log`, `late-input-inside`: the checkpoint is at tick 2 and `max_ticks` is 30, so the run covers
ticks 3–32. An input at tick 31 is refused:

- validate: `input_after_end` "an input at tick 31 comes after the end (start 0 + max_ticks 30)";
- run: `E_SCHEMA` "scenario late-input-inside is not valid".

**Cause.** `library()` computes each scenario's problems once with `scenarioProblems(doc)`, that is, start 0.
`scenario.validate` reuses those whenever there are any. `loadScenario` refuses the run on them. The start-relative
check in validate is therefore reached only when the start-0 check already passed.

**Effect.** A checkpoint start at tick T with inputs needs `max_ticks ≥` its last input's absolute tick, for example
a checkpoint at tick 600 with `max_ticks` 100 cannot have inputs. Raising `max_ticks` (with `until`) works around it.

**Fix.** Compute the library entry's problems with the start checkpoint's tick (or defer the tick checks to
validate and run, which know the start). Add the "inside from the start" case to T-SCN-FORMAT-DELTA.

### L-D2 — LOW — locked-gate checks the gate's y but not its x

`probes/dp_gate_x.mjs`, `logs/dp_gate_x.log`: the gate moved sideways in the data, to x 640 and to x 700. The player
ends at (600,180), and the 16 px body no longer reaches the 20 px gate. **locked-gate passes** both times:
`exit.y is 180`, `player.x is 600`, `player.y is 180`, no exit event.

The correction catches a gate moved down (G5), but "walking into the exit" is still not asserted as contact.

**Fix.** Also assert `exit.x == 600`, or the player's distance to the gate. Better still, have the game emit a
"gate refused" event when the player touches a closed gate, and assert that event.

### L-D3 — LOW — Four of the 23 mutants survive the Step 18 suite

| Mutant | Test(s) | Why it survives |
|---|---|---|
| SM-B the run label ignores the session taint and the active controls | TAINT, LAUNDER | Redundant in every tested case: the start checkpoint's own taint (`startFixture`) labels the same runs. A case where only the session taint applies (a fixture session whose only fixtures are `on: false`) is not tested. |
| SM-D `reproduced = play.equal` (verdicts ignored) | REGRESSION, PACKAGE | `same` is never the deciding half in a test. A tick-equal play gives the same state verdicts. |
| SM-H the runner's `files.read` accepts `..` | FILES | The test accepts a `..` read that returns nothing, so it passes whether or not the runner refuses. The scenario format refuses `..` first, so the runner check is a second guard. |
| SM-R one advance for the whole run (no chunks) | LONG-REPORT-VALIDATE | Its 50,000-tick run is stepped and lasts seconds, inside one advance's 600 s timeout. F7's real case (a run of over ten minutes) is shown only by this re-check's `dp_longcli` (12 min, passed). |

All 23 runs are in `logs/dp_mutate.txt`, with each run's output in `logs/dp_mutate.txt.SM-*.out`. Load was
1.7–2.6, and the worktree was restored after each (`git status` clean).

The 19 caught are SM-A, C, E, F, G, I, J, K, L, M, N, O, P, Q, S, T, U, V and W. They cover:
- the taint written, carried and refused;
- control.seed refused in an ordinary session;
- the package hashes and manifest checksum, and the home copy refused;
- the watchdog asking the runner itself, and the unresponsive path;
- validate counting from the start;
- inspect reading the start's taint;
- the fixture-session taint.

**Fix.**
- SM-B: a test with a fixture session whose fixtures are all `on: false`, which must be labelled fixture-assisted.
- SM-H: assert `E_PATH` for `..` at the runner.
- SM-R: run an engine-fixed-step scenario longer than one chunk at a slow speed. Give the chunk size a test hook, so
  it does not take ten minutes.
- SM-D: optional (state verdicts follow from tick equality).

## The designer's notes on the regression of `4b78f479`

The coordinator reported two test-only changes committed after `5f663dd3`:

- four snapshot12 tests now need the fixture caller;
- the wait for the session in T-SCN-HANG was lengthened.

Neither changes the behaviour reviewed here. snapshot12 was not run in this re-check. The four tests failing with
`E_PERMISSION` when they load fixture-session checkpoints is consistent with the new taint rule.

T-SCN-HANG passed in this re-check's single run of the suite (stall: run 8.0 s, 18.3 s in all; deadline: 13.0 s,
22.3 s in all), at load 1.5–2.9. The longer wait was not needed here, but under load it is plausible.

## Runs

| What | Result | Log |
|---|---|---|
| Step 18 integration suite, one run | **10/10** in 8 min 49 s, load ≤ 2.9 | `logs/integ18.log` |
| Unit suite, all | **177/177** | `logs/unit_all.log` |
| F1, F2, F5, F11 routes and N1 | as above | `logs/dp_launder.log` |
| Frozen game: stall and deadline | corrected | `logs/dp_watchdog_stall.log`, `logs/dp_watchdog_deadline.log` |
| Packages and reproduce | corrected | `logs/dp_reproduce.log`, `logs/dp_reproduce2.log` |
| 12-min run through the CLI | corrected | `logs/dp_longcli.log` |
| Library vs game mutations | corrected; L-D2 | `logs/dp_gamemut.log`, `logs/dp_gate_x.log` |
| files.read and validate | corrected; L-D1 | `logs/dp_files.log`, `logs/dp_pastinput.log` |
| 23 mutants | 19 caught | `logs/dp_mutate.txt` |
| Order and clean worktree | — | `logs/chain.log` |

Probes are in `probes/`, and hashes of the probes, logs and this file are in `SHA256SUMS`.

## What would make it MET

1. **N1 (blocking).** Write the session taint into the replay's start checkpoint (`replay/commands.mjs:133`). Then
   `snapshot.restore`/`snapshot.load` of the `replay` namespace refuse and carry the taint like `qa`. Add the start
   checkpoint to T-SCN-LAUNDER route 4.
2. **F15 (gate).** The Step 13 and Step 16 re-checks pass.
3. **Non-blocking:**
   - L-D1: start-relative tick checks in the library entries;
   - L-D2: the gate's x, or contact;
   - L-D3: tests for the four survivors.

After (1) and (2), with (3) listed, this re-check would read **MET AFTER LISTED NON-BLOCKING CORRECTIONS**.

## Cleanup

`probes/finish.sh`:

1. stops any review daemon still running;
2. checks that no Godot process of this re-check is left;
3. removes the `node_modules` symlink, then the worktree;
4. writes `SHA256SUMS`.

The homes are kept, with their run records.


SHA-256 of the report file: `3160c7b179577b9d3869c375fda340169cf791f4b698bd54b8a9e602423c8546` (archive `/home/merti/Workspace/gamo-studio-artifacts/step18/delta/DELTA.md`).

## Appended: the delta re-check 2 report (unedited)

# Delta re-check 2 — GAMO Studio Step 18 (#214) at `72bad0fa`

- **Reviewer.** The same separate agent context as the first review (`../step18/REVIEW.md`) and delta re-check 1
  (`../step18-delta/DELTA.md`). It verifies the corrections of the delta-1 findings, N1 and L-D1–L-D3, in
  `72bad0fa`, which also carries the coordinator's test-only commit `a2f698b1`. It then re-runs the earlier probes
  to check for regressions. Every result is from this re-check's own runs.
- **Worktree.** `/home/merti/Workspace/gamo-studio-review/step18-delta2/wt`, detached at `72bad0fa` (local, not
  pushed). Its `node_modules` was a symlink to the designer's, with a byte-identical lock file. The symlink and the
  worktree were removed at the end.
- **Homes.** `step18-delta2/home` (`GAMO_STUDIO_HOME`, with `probe-*` sub-homes), `home-repro`,
  `home-repro-moved` and `home-long` (the CLI probes' daemons, each started and stopped by its probe).
  `GAMO_STUDIO_TEST_TMP` is `step18-delta2/tmp`.
- **Machine.** Swap full throughout. MemAvailable was 12.3–15.6 GB at every start, and load average 1.5–3.4. Every
  log starts with `uptime` and `free -m`.
- **Isolation.** Godot ran only as Studio sessions with private homes. The designer's worktree was never written.
  The reference's data and `main.gd` were restored after every probe, and `git status` was clean after each step
  (`logs/chain.log`). No commit, push, comment or message.

## Verdict

**MET AFTER LISTED NON-BLOCKING CORRECTIONS.**

The delta-1 findings are corrected and verified at `72bad0fa`:

- **N1, the remaining laundering route.** The replay's start checkpoint now carries the taint, and an ordinary
  caller's restore of it is refused.
- **L-D1, L-D2 and L-D3.** All three are fixed as claimed.

Nothing that held at `5f663dd3` regressed:

- the scenario18 integration suite: 11/11 in one run;
- the unit suite: 177/177;
- every earlier probe gives the same answer.

Mutation testing: of 26 mutants (the 23 of delta 1 plus three on the delta corrections), 25 are caught. The one
survivor is SM-D, which was stated as allowed.

With the corrections above, all four acceptance criteria of #214 now hold on this re-check's evidence:

1. The CLI alone runs repeatable reference scenarios.
2. Fixture provenance is distinguished on every route tried: the four routes of the first review, the runner-held
   controls, a fixture session with its fixtures off, and the replay start.
3. A replay reproduces an injected regression.
4. No test-only path is counted as earned.

The F15 gate is reported closed by the coordinator. I did not re-verify the Step 12–17 re-checks myself.

The non-blocking corrections (none of them affects an acceptance criterion):

1. **SCENARIOS §6 should state the seed start.** The issue's format item reads "initial checkpoint/seed or fresh
   start". A seeded start exists only as the `rng_seed` fixture, so any seeded run is fixture-assisted, never
   earned. A legal seed start would need a seam in the game (the reference seeds its RNG with a constant). The
   first review noted this in its execution-prompt table; it is not yet stated in §6.
2. **SM-D survives** (`reproduced` ignoring the state verdicts). It was stated and accepted. Tick-for-tick equality
   already implies the same state verdicts; a test with a scenario edited between record and play would kill it.

## The delta-1 findings at `72bad0fa`

| Finding (delta 1) | Correction claimed | Now | Evidence (this re-check) |
|---|---|---|---|
| **N1** HIGH: the replay's start checkpoint carried no taint, so an ordinary caller restored it, saved it clean and earned a run | `replay.record.start` writes the session taint into its start checkpoint | **Corrected** | `logs/dp_launder.log`, `D4-recorded`: the start checkpoint `from-tainted-start-43e3d364` (`kind: replay_start`) now has `fixture_controls: ["coins","fixture-session"]`. `N1-restore replay start (ordinary caller)`: **`E_PERMISSION`** "made with fixture help (coins, fixture-session) … needs the fixture permission". The route ends there: no clean checkpoint, no earned run. |
| **L-D1** LOW: an input inside a checkpoint-start run was refused as after the end | `problemsOf`: library, validate and run count from the start's tick | **Corrected** | `logs/dp_pastinput.log`. `late-input-inside` (checkpoint at tick 2, `max_ticks` 30, input at tick 31): validate `ok: true`, run `pass: true`, `max_ticks` at tick 32. `past-input` (input at tick 1): validate gives `input_before_start`; run gives `E_SCHEMA` before any session starts. |
| **L-D2** LOW: locked-gate passed with the gate moved sideways | `exit.x == 600` asserted | **Corrected** | `logs/dp_gate_x.log`: gate at x 640 gives `pass: false` ("exit.x is 640"); at x 700, "exit.x is 700". Data restored. |
| **L-D3** LOW: 4 surviving mutants (SM-B, SM-D, SM-H, SM-R) | SM-B: inspect and load read every fixture and the session taint (T-SCN-DELTA-LOWS). SM-H: the runner's `E_PATH` required. SM-R: chunk test hook and `advances` (T-SCN-DELTA-LOWS). SM-D: stated. | (mutation table below) | `logs/dp_mutate.txt` |
| **F15** gate | Step 13 delta-5 MET; Step 16 delta-2 met after corrections (applied); Steps 12, 14, 15, 17 met after corrections (applied) | **Reported closed** (not re-verified here) | By the coordinator's message and the ROADMAP rows at `72bad0fa`. |

## Regression check: the earlier probes and the suites at `72bad0fa`

| What | Result | Same as delta 1? | Log |
|---|---|---|---|
| scenario18 integration, one run | **11/11** (adds T-SCN-DELTA-LOWS) in about 9 min, load ≤ 3.4 | yes (+1 test) | `logs/integ18.log` |
| Unit suite | **177/177** | yes | `logs/unit_all.log` |
| F1 routes 1–4, F2, F5, F11 | all still refused or fixture-assisted | yes | `logs/dp_launder.log` |
| F3 frozen game | stall: `stalled`, `stopped_after_ms` 3503; deadline: `deadline` 8001; both `runtime_unresponsive`, report and package | yes | `logs/dp_watchdog_*.log` |
| F4 packages and reproduce | every tamper and every different home copy refused; moved package reproduces; data and code regressions reproduce and diverge after the fix (tick 338) | yes | `logs/dp_reproduce*.log` |
| F7 a 12-min run through the CLI | `max_ticks` 43200, 720 s, effective 0.999, **24 advances** | yes (now shows the advances) | `logs/dp_longcli.log` |
| F8 library vs game mutations | G1, G2, G2b, G3 (pair), G4, G5, G6, G7 caught; G8 `repeatable: false` | yes | `logs/dp_gamemut.log` |
| F10 and files.read | non-JSON reported as such; `..` refused by the format | yes | `logs/dp_files.log` |

In T-SCN-HANG the run's session was ready after 5.4 s and 3.6 s (fixture sessions). The stall ended 8.0 s into the
run, which includes the stopped advance's 5 s grace, and 13.2 s in all; the deadline at 13.0 s and 18.1 s. This
matches the coordinator's note that a fixture session's start can exceed the old 10 s wait under load.

**Nothing else regressed in the scope of Step 18.**

- `72bad0fa` also changes the reference game and adapter for Step 16 (`beacon_region` and `beacon_mirror_scale`
  test controls). T-SCN-LIBRARY still passes: all ten scenarios, each with its label. The baseline state hashes of locked-gate, save-mid-action and automation-stress (`deb86aebeaee`, `6795db7682a8`, `285a7c47de65`) are the same as at `5f663dd3`.
- Not run here: the other integration suites (snapshot12, animation16, …). The coordinator's own regression covers
  them.

## Mutation testing at `72bad0fa` (`logs/dp_mutate.txt`, each run's output in `logs/dp_mutate.txt.SM-*.out`)

Each mutant changes one line in the review worktree. The relevant Step 18 tests run by name, then `git checkout`
restores the file; the worktree was clean afterwards. Load was 1.4–2.9.

**Caught: 25 of 26.**

- **The delta-1 survivors.**
  - SM-B: the label ignores the session taint and the active controls; caught by T-SCN-DELTA-LOWS, a scenario whose
    fixtures are all off.
  - SM-H: the runner accepts `..`; T-SCN-FILES now requires `E_PATH`.
  - SM-R: one advance for the whole run; T-SCN-DELTA-LOWS requires at least 3 advances with the chunk hook.
- **Three new mutants of the delta corrections.**
  - SM-X: the replay start checkpoint carries no taint; caught by T-SCN-LAUNDER route 5.
  - SM-Y: inspect counts only fixtures that are on; caught by T-SCN-DELTA-LOWS.
  - SM-Z: the chunk test hook is ignored; caught by T-SCN-DELTA-LOWS.
- **SM-U, re-anchored.** The library and validate count ticks from 0, with `problemsOf` ignoring the start; caught
  by T-SCN-LONG-REPORT-VALIDATE.
- **All the others,** caught as at `5f663dd3`: SM-A, C, E, F, G, I, J, K, L, M, N, O, P, Q, S, T, V and W.

**Surviving: 1.** SM-D, "reproduce ignores the verdicts" (REGRESSION and PACKAGE). It is stated and accepted:
non-blocking correction 2.

These results match the designer's own (`mutations_delta_and_step16_delta2.txt`): N1, L-D1, SM-B, SM-H, SM-R and
L-D2 were each caught. The designer's first two L-D2 lines are void, as the file itself says. This re-check's
`dp_gate_x` is the evidence for L-D2.

## Probes and logs (under `/home/merti/Workspace/gamo-studio-review/step18-delta2/`; hashes in `SHA256SUMS`)

| Probe | Log | What it checks |
|---|---|---|
| — (the designer's suites) | `logs/integ18.log`, `logs/unit_all.log` | scenario18 integration (one run), unit (one run) |
| `probes/dp_launder.mjs` | `logs/dp_launder.log` | N1 and F1 routes 1–4, F2, F5, F11 |
| `probes/dp_pastinput.mjs` | `logs/dp_pastinput.log` | L-D1 (past-input, late-input-inside) |
| `probes/dp_gate_x.mjs` | `logs/dp_gate_x.log` | L-D2 (gate at x 640 and 700; data restored) |
| `probes/dp_mutate.py` | `logs/dp_mutate.txt` | the 26 mutants |
| `probes/dp_watchdog.mjs` | `logs/dp_watchdog_stall.log`, `logs/dp_watchdog_deadline.log` | F3 regression |
| `probes/dp_reproduce.mjs`, `probes/dp_reproduce2.mjs` | `logs/dp_reproduce.log`, `logs/dp_reproduce2.log` | F4 regression and the injected regressions |
| `probes/dp_longcli.sh` | `logs/dp_longcli.log` | F7 regression (12 min through the CLI) |
| `probes/dp_gamemut.mjs` | `logs/dp_gamemut.log` | F8 regression |
| `probes/dp_files.mjs` | `logs/dp_files.log` | F10 and files.read regression |
| `probes/chain.sh` | `logs/chain.log` | order, memory checks, a clean worktree after each step |

## Cleanup

`probes/finish.sh`:

1. stops any review daemon;
2. checks that no Godot process of this re-check is left;
3. removes the `node_modules` symlink, then the worktree;
4. writes `SHA256SUMS`.

The homes are kept, with their run records.


SHA-256 of the report file: `4c7e639f2799054e02c53a13535f9dde7fb93689c775c76c0c2b989fecb84a11` (archive `~/Workspace/gamo-studio-artifacts/step18/delta2/DELTA2.md`).
