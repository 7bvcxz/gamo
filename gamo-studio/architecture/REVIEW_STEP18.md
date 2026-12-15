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
