# Step 12 — independent review and resolution

A fresh agent context reviewed Step 12 (`dd8beee8`, reviewed at `83e41f2d`) from its own clean worktree
(unit 124/124, snapshot12 8/8 twice), with 25 probes and 10 mutations (load up to 16 from another job,
swap full beforehand). Archive (99 files, verified 99/99): `~/Workspace/gamo-studio-artifacts/step12/review/`.
Verdict: **not met** — exact continuation, the central acceptance item, broke in two ordinary situations
(B-1, B-2) while the restore answered `exact: true`; the suite passed because its route touched no wall and
never rewound from a coin's spot. The report is appended unedited.

## Resolution

Runs: `~/Workspace/gamo-studio-artifacts/step12/fix12_run*.log`; mutations of the corrections, the
reviewer's ten included: `step12/mutations_fix12.txt`.

| Finding | Fix | Test |
|---|---|---|
| **B-1** a grounded `CharacterBody2D` keeps floor/wall contact state no setter puts back; checkpoints on the floor or in the corner diverged | the reference player is a floating (top-down) body; the adapter refuses a checkpoint while a **grounded** body touches a floor, wall or ceiling, with the reason; SNAPSHOTS §3 states the rule for adapters | `T-SNAP-CONTACT` (floor 58, sliding 120, corner 330: restored and in place, 60 ticks each, against the straight run; a grounded body refused) |
| **B-2** an in-place load kept the physics server's state; a coin collected in the abandoned run was picked up again | every apply rebuilds the scene through the game's own hand-off first (`restore(data, {rebuilt})`), then applies into the new scene | `T-SNAP-PHANTOM` (collect, stand on the spot, rewind: 140 ticks equal, coins collected once) |
| **H-1** presentation compared after the level change; area refusals untested; build fields and backup-vs-version untested | presentation compared per tick right after a restore during the notice fade; bullet-in-target and player-in-exit refusals tested; every build field and "a newer format is never recovered from a backup" in the unit tests | `T-SNAP-PRESENTATION` (36 ticks), `T-SNAP-AREAS`, unit `T-SNAP-COMPAT`, `T-SNAP-MIGRATE` |
| M-1 the restored HUD showed the restore tick, not the checkpoint's | the HUD text is checkpointed and put back as drawn (no refresh at restore) | `T-SNAP-HUD` (rendered: the HUD region pixel-identical) |
| M-2 `exact` rested on the projection hash, which omits RNG state, the event ring, restore-only fields | after every apply a fresh take is compared with the checkpoint's game and runner sections and files (numbers to 12 significant digits; positions bit-exact by the float fingerprint); a mismatch is `E_CHECK_FAILED` and rolled back | `T-SNAP-WHOLE` (a restore that leaves the RNG state behind: refused, rolled back), unit `T-SNAP-COMPARE`. A resealed document with another RNG state is a different valid checkpoint (the checksum detects damage, not intent) and restores exactly to itself |
| M-3 no schema check of the body; a malformed input hung 30 s | `contracts/snapshot.schema.json` checked on every read; the runner checks the body before touching anything (`E_SCHEMA` at once) | `T-SNAP-WHOLE` (refused < 5 s, nothing changed), unit `T-SNAP-SCHEMA` |
| M-4 a load's rollback undid another client's step | the load holds the session's mutation queue for take, apply, check and rollback (`port.exclusive`) | `T-SNAP-RACE` (4 trials: the step's ticks stand) |
| M-5 store guarantees only within one process | a hard link claims a new name (one writer wins), an `O_EXCL` lock file rotates a replaced one (stale locks broken), errors mapped, leftovers listed | unit `T-SNAP-PROCESSES` (8 processes each way) |
| M-6 an in-place rewind left the abandoned run's save files | the declared gameplay saves (≤ 1 MiB) are part of the checkpoint (format 2) and put back in the session's private folder only (the runner refuses another folder); preferences never | `T-SNAP-FILES` |
| M-7 Web persistence limits and durability not documented; Web untested | SNAPSHOTS §8 states IndexedDB's asynchronous flush (the measured H-016 loss), quota and eviction, private windows; a Web checkpoint is loaded in place and restored natively | `T-SNAP-WEB` |
| L-1 full precision changed every answer | full precision only for checkpoint answers | (wire: `_ok(…, full)`) |
| L-2 engine version and runtime recorded but not compared | the engine version is a build field (refused unless allowed); another runtime is allowed and reported `runtime_changed` | unit `T-SNAP-COMPAT`, `T-SNAP-WEB` |
| L-3 recovery preferred an old backup over a complete newer temporary; a backup-only name could be saved over; a damaged file rotated into the backup | a complete temporary newer than the backup is recovered and put in place; a name exists while its file or backup does; a damaged file is dropped, the good backup kept; warnings on restore too | unit `T-SNAP-CRASH` |
| L-4 deep nesting and a huge diff answered `E_INTERNAL` | nesting is `E_SCHEMA`; `snapshot.diff` cuts large leaves and stops before 800 KB | unit `T-SNAP-SCHEMA` |
| L-5 a rewind was impossible while standing in an area | the rollback capture of an in-place load skips the area refusals (no physics step before the rollback) | `T-SNAP-AREAS` |
| L-6 event cursors survived a rewind (also Step 11 delta NEW-3) | event answers carry `timeline`; cursors name it; a pre-apply cursor is refused, a waiting subscription answered `rewound` | `T-SNAP-TIMELINE` |
| L-7 `snapshot.restore` answered less than `load` | `migrated_from`, recovery warnings, `runtime_changed`, `files` | (schema) |
| L-8 preference retention shown only vacuously | the reference writes `user://prefs.cfg` when its menu toggles; the test opens the menu after the checkpoint and checks the file survives the rewind | `T-SNAP-FILES` |


## Delta re-check (same reviewer, at `c2749440`)

Report: `~/Workspace/gamo-studio-artifacts/step12/delta/DELTA.md` (SHA-256
`d6827d34ca38f41dcbad6caaf49c98cf7803834eb9d85ef82dbdac23097d29e8`; archive 132 files, verified).
Verdict: **not met** — 17 of 19 findings resolved, 2 partly (M-3, M-4); one new blocker and one new high.
Runs of the second corrections: `step12/fix12b_run*.log`.

| Delta finding | Fix | Test |
|---|---|---|
| **NEW-1** a mouse or touch hold on a GUI button across a checkpoint lost the next press (the rebuilt button never saw it) | a checkpoint is refused while any button of the scene is held down, for every capture | `T-SNAP-GUI` (mouse and touch: refused while held, taken after) |
| **NEW-2** the L-5 rollback capture lost a pending area contact (the rollback apply rebuilds the scene too) | L-5 reverted: area contacts are refused for every capture, so such a load is refused before anything changes | `T-SNAP-AREAS` (refused from the exit; a failed load while touching a coin leaves the pickup at 166) |
| NEW-3 a level the build lacks looped the rebuild until the session was lost | the adapter refuses a level it does not have; a rebuilt scene asking to be rebuilt again fails at once | `T-SNAP-BOUNDS` (level 3: refused in under 10 s, the session goes on) |
| NEW-4 checkpoints over ~760 KB timed out | the whole take answer is bounded under one answer and refused with its size; save files at most 512 KB | `T-SNAP-BOUNDS` (`big_events`: refused with the size) |
| NEW-5 (M-4) clock controls broke a load half-way | refused while a load holds the session | `T-SNAP-CONTROLS` (resume at 0–40 ms: never half-applied) |
| NEW-6 a stale-lock break raced; the wait blocked up to 10 s | broken by an atomic rename; the wait is at most 2 s | unit `T-SNAP-PROCESSES` |
| NEW-7 the process test could not see its race | a start barrier; with both protections removed it fails (8/8 double wins) | unit `T-SNAP-PROCESSES` |
| NEW-8 an unsorted hand-written queue was refused | queued inputs compared in (tick, seq) order; the 12-digit tolerance is stated (positions are bit-exact by the fingerprint) | unit `T-SNAP-COMPARE` |
| NEW-9 untested: the environment-interval refusal, the private-folder check, short floats | tested | `T-SNAP-EDGES` |
| NEW-10 a load could outlive its 60 s | its steps bounded (10 + 20 + 10 + 15 s) | (code) |
| NEW-11 the rebuild cost unstated | stated: ~57 ms per load on the reference | SNAPSHOTS §6 |
| NEW-12 `replay.seek` applied without the whole-state check or the exclusive hold | fixed in the Step 13 corrections (`9e93e97d`: `applyCheckpoint` under `port.exclusive`) | `T-RPL-CHECKPOINT` |

---

## Delta re-check 2 (same reviewer, at `bda56b92`)

Report: `~/Workspace/gamo-studio-artifacts/step12/delta2/DELTA2.md` (probes and logs beside it, `SHA256SUMS`
verified). Nine of twelve were met. NEW-6 was **not met**: a stale lock planted under two overwriters lost 4
writes in 450 trials, because a late breaker renamed the new writer's live lock away. NEW-9 and NEW-10 were
partial. No blocker or high finding. Verdict: **not met**.

Runs: `step12/fix12c_run1.log` (34/37: T-SNAP-WEB collided with a parallel Web run of mine and passed alone;
EDGES and QUEUED were redesigned), `fix12c_run2.log`, `run3.log`, `run4.log`, `fix12c_p17b.log`. Mutations:
`~/Workspace/gamo-studio-artifacts/mutations_review_corrections.txt` (the `12 …` lines).

| Finding | Fix | Test |
|---|---|---|
| **NEW-6** a late breaker renamed a live lock away; two writers wrote | a lock holds its writer's token; it is broken only when its writer's process is gone, never for its age (a live writer is waited for 2 s, then `E_REVISION`); a breaker moves whatever is at the lock's name aside and puts a live lock back; each irreversible step of a write is fenced (the lock must still hold this writer's token) | unit `T-SNAP-STALE-LOCK` (the exact race step by step; the fence; an hour-old lock of a live writer not broken). The reviewer's probe `p17b` on the new code: 300 trials, **0 lost**, 11 refused (`fix12c_p17b.log`) |
| **NEW-9** the environment-interval refusal and the short-float check passed without their code | the interval is also the runner's own hold reason `environment`, so the generic hold check refused it first; the interval's own check is reached only with the hold control on, and is tested there (and the normal path is tested as `held: environment`); the fade is read over 30 ticks, where full precision shows (0.7999999999999999) | `T-SNAP-EDGES` |
| **NEW-10** a load that answered `E_TIMEOUT` while queued behind a long advance was applied about 30 s later | the session's exclusive hold takes the command's abort signal: a command that ended while it waited never starts its transaction | `T-SNAP-QUEUED` (a 10 M-tick advance, the load times out at 60 s, the advance is cancelled, and the session is not rewound) |
| stale lines in SNAPSHOTS.md (1 MiB, "only one rename succeeds", "answers inside 60 s") | corrected | — |
| low: a queued action without its name loaded as exact | the contract requires `action` on a queued action | unit `T-SNAP-SCHEMA` |
| low: the GUI-hold refusal skipped `TouchScreenButton`s, toggles, and stopped at 4096 nodes | a held `TouchScreenButton` is refused like a button; a scan cut at 4096 nodes refuses (fails closed); a toggle's pressed state is its value, not a hold (stated) | (runner) |

## Delta re-check 3 (at `a33f064e`)

Report: `~/Workspace/gamo-studio-artifacts/step12/delta3/DELTA3.md`. Suites: unit 156/156, `snapshot12` 22/22,
`replay13` 13/13 (load 2.3–6.3). Verdict: **not met**, narrowly. With NEW-10 closed, the reviewer's verdict
would be "met after listed non-blocking corrections".

| Finding | Status |
|---|---|
| NEW-6 stale lock | **met**: 300 trials and 200 daemon-like trials, 0 lost writes, no leaked lock |
| NEW-9 untested guards | **met**: both mutations caught by T-SNAP-EDGES |
| NEW-10 timed-out load | **partly**: a load queued behind a long advance is no longer applied. At the deadline edge it still is: released at 59.97 s, it answered `E_TIMEOUT` and was applied. The gateway checks the abort signal only before the transaction (`gateway.mjs:311`) — **open**: re-check after the apply and roll back, or start only if the bounded steps fit |
| A lock naming a pid that a live process reuses is never broken, and no command removes it | **open** (low) |
| The lock-check refusal says "nothing was replaced" although `overwrite` may already have moved the old file to `.bak` | **open** (low) |
| The `TouchScreenButton` and fail-closed GUI checks have no test (2 of the reviewer's 8 mutations survive) | **open** (low) |

Paused here at the owner's request (2026-12-15).

### Delta-3 resolution (resumed 2026-12-15)

| Finding | Fix | Test |
|---|---|---|
| NEW-10 deadline edge | A started checkpoint transaction is past its **commit point**. The registry gives handlers `ctx.critical`. While a critical section is open, a timeout waits for the handler (≤ 120 s) and answers with its real result plus a warning; if it never finishes, `E_TIMEOUT` with `applied: "unknown"`. `Gateway.exclusive` checks the abort signal and enters the section in one synchronous step, and refuses a signal without `ctx.critical` (fail closed). | unit T-SNAP-DEADLINE-EDGE (real Registry and Gateway.exclusive: start 50 ms before the timeout → real result; still queued → `E_TIMEOUT` and never applied; past the grace → `unknown`). Removing any of the three parts fails it. |
| Lock with a reused live pid | The token carries the pid's start time (`/proc`); a live pid with another start time is a different process, so the lock is broken. `processStart` moved to `src/core/procid.mjs` (core imports nothing else). | unit T-SNAP-REUSED-PID (fails without the check) |
| Refusal wording after the move to `.bak` | The last fence's refusal says the old checkpoint is in its backup (`moved_to_backup: true`) and a load recovers from it | unit T-SNAP-LOCK-MESSAGE (fails with the old message) |
| `TouchScreenButton` and fail-closed untested | The walk is a static `held_controls_in(scene, limit)`. A headless Godot fixture drives a touch-screen button, a push button (hovered, then pressed) and a pressed toggle with real input, plus a 5000-node tree | integration T-SNAP-GUI-HELD. Each of the three removals fails it: the touch-screen clause, the fail-closed line, the toggle exclusion. |

## Delta re-check 4 (at `447c747c`)

Report: `~/Workspace/gamo-studio-artifacts/step12/delta4/DELTA4.md`. Verdict: **met after listed non-blocking
corrections**.
- **NEW-10:** the answer matches what happened in all 8 timed trials (59.90–60.10 s).
- **Lows:** the reused pid, the message after the move to `.bak` and the GUI-hold coverage are met.
- **Suites:** unit 170/170, `snapshot12` 23/23, `replay13` 13/13.
- **Mutations:** the reviewer's 6 of 7 caught.

| Low | Correction | Test |
|---|---|---|
| A cancel ignored the critical section (answered `E_CANCELLED` after its grace while the transaction went on) | A cancel inside a critical section waits for it, like a timeout, and answers with the real result. A cancel while still queued answers `E_CANCELLED`, nothing applied | unit T-SNAP-DEADLINE-EDGE (a cancellable command cancelled inside its transaction; caught when removed) |
| The `exclusive` guard untested | Tested directly | the same test (caught when removed) |
| The held-control scan walked only the current scene | The runner walks from the root: the scene and the game's autoloads | T-SNAP-GUI-HELD: a touch-screen button on an autoload-like HUD is found from the root. The walk itself is tested; the call site is one line |

## Appended: the reviewer's report (unedited)

SHA-256 of the report file: `f03eecd71e4cbe4400745e04b2aa0d8682ac924caea2a03737d9a3af579311d1` (archive copy `~/Workspace/gamo-studio-artifacts/step12/review/REVIEW.md`)

# Independent review — GAMO Studio Step 12 (#208): snapshots, checkpoints, save migration, safe restoration

Reviewer: a separate agent context that did not design this work. Commit reviewed: `83e41f2d` (origin/main;
Step 12 itself is `dd8beee8`), in a clean detached worktree
(`/home/merti/Workspace/gamo-studio-review/step12/wt`, removed at the end).
`GAMO_STUDIO_HOME` and `GAMO_STUDIO_TEST_TMP` were under `/home/merti/Workspace/gamo-studio-review/step12/`.
Probes: `probes/`. Outputs: `logs/`. Hashes: `SHA256SUMS`.

## Verdict: **not met**

The central acceptance item, "exact continuation for the reference", fails in two ordinary situations.
In both, the restore answers `exact: true`, and the state hash at the checkpoint tick matches.
The continuation then diverges from the first tick.

- **B-1.** The player is in contact with a wall or the floor.
- **B-2.** An in-place rewind is made while the player stands where a coin from the abandoned run is
  re-created.

The designer's suite passes (8/8, twice) because its route never touches a wall and never rewinds from a
coin's spot. Several test assertions protect less than `TESTS.md` says (H-1).

## Findings

### BLOCKER

**B-1. CharacterBody2D contact state is not in the checkpoint and is not refused. Exactness breaks when
the player touches a wall or the floor.**

Evidence: `probes/p1_contact.mjs` → `logs/p1.out`, and `p1b_contact_detail.mjs` → `logs/p1b.out`.

The route holds `move_down` from tick 1 to 400 and `move_right` from tick 60. The player lands on the
bottom wall at about tick 54, slides right, and is in the bottom-right corner from about tick 325.
Every checkpoint was accepted.

| Checkpoint | Answer on restore | First tick where the hash differs from the straight run |
|---|---|---|
| 58 (on the floor) | `exact: true` | 326 |
| 120 (sliding) | `exact: true` | 333 |
| 330 (in the corner) | `exact: true` | **331, the first tick** |
| In-place load of 120 | `exact: true` | 326 |

At the corner checkpoint (330), the first restored tick differs from the straight run:

| Run at tick 331 | x | y | vx |
|---|---|---|---|
| Straight | 621.9998 | 341.9982 | 0 |
| Restored | 621.9968 | 341.924 | 127.2792 |

Cause: the reference player is a grounded-mode `CharacterBody2D`. Its `move_and_slide` depends on the
previous frame's floor and wall state (`floor_block_on_wall`, floor snapping). That state is
engine-internal: it has no setter, `snapshot()` does not record it (`reference/adapter/adapter.gd:254-280`),
and `unsupported_snapshot_state()` does not check it (`adapter.gd:221-238`).

Confirmed by experiment. With the player set to `MOTION_MODE_FLOATING` (a local edit, reverted), all
four checkpoints continue exactly, both in a new session and in place (`logs/p1_floating.out`).

A wall touch alone, without the floor, restores exactly into new sessions (`logs/p1c.out`).

Fix, either of:
- refuse checkpoints while the body is in contact (`is_on_floor() or is_on_wall() or is_on_ceiling()`,
  or a `test_move` within the safe margin), with a stated reason;
- make the reference a floating-mode body, which suits a top-down game, and say in `ADAPTER_CONTRACT`/
  `SNAPSHOTS.md` that grounded `CharacterBody` state cannot be checkpointed.

Then add a corner and floor checkpoint to T-SNAP-EXACT and T-SNAP-INPLACE.

**B-2. An in-place `snapshot.load` keeps the physics server's state from the abandoned run. The
result is a phantom coin pickup.**

Evidence: `probes/p12_phantom.mjs` → `logs/p12.out`. Also `logs/p1e.out` and the in-place line of
`logs/p1c.out`.

Steps:
1. Checkpoint at tick 20, with the player at about (60, 240).
2. Let the run collect Coin1 and stop on its spot, at (321, 261).
3. `snapshot.load` the tick-20 checkpoint. The answer is `exact: true` and the hash matches.
4. At tick 21 the game records `coin Coin1`, and `coins` becomes 1. The player is about 260 px away.
   The straight run's hash at tick 22 differs.

A new-session `snapshot.restore` of the same checkpoint is exact, because that player starts at
(60, 180).

Cause: `restore()` frees and re-creates the collected coin's `Area2D` at its spot, and sets the kinematic
body's position (`adapter.gd:300-311`) in the live physics space. At the first step, the new area meets
the body where the physics server still has it from the abandoned run, and `body_entered` fires.

This is the natural QA loop: collect, rewind, retry.

Confirmed fix direction. Rebuilding the scene through the existing hand-off on every in-place load (a local
experiment that always takes the `reload` branch, reverted) removes the phantom pickup and makes the hash
equal (`logs/p12_rebuild_experiment.out`). Add this case to T-SNAP-INPLACE.

### HIGH

**H-1. The presentation and refusal claims are not protected by the tests that `TESTS.md` names.**

Mutation runs: `probes/mutate.py` → `logs/mutations_all.jsonl` and `logs/mutations/*.log`. Each mutation
was reverted with `git checkout`.

The following mutations passed when they should have failed:

| Mutation | Test run | Caught? |
|---|---|---|
| M1: `restore_presentation()` returns at once | T-SNAP-EXACT | **not caught** |
| M2: `notice_left` not restored | T-SNAP-EXACT, T-SNAP-INPLACE | **not caught** |
| M10: `built_at_tick` not restored | T-SNAP-EXACT, T-SNAP-LEVEL | **not caught** |
| M3: a bullet in the target is not refused | T-SNAP-UNSUPPORTED, T-SNAP-EXACT | **not caught** |
| M4: the player in the exit is not refused | T-SNAP-UNSUPPORTED, T-SNAP-EXACT | **not caught** |
| M6: `_env_frames_left` not restored | whole file | **not caught** |
| M5: only `source_tree_sha256` compared | unit | **not caught** |
| M9: recovery also on `E_VERSION` | unit | **not caught** |
| M8: no fsync | unit | **not caught** (expected, not testable) |
| M7: held actions not released first | T-SNAP-INPLACE | caught |

Why M1, M2 and M10 pass: T-SNAP-EXACT compares presentation at `s.tick + 250`
(`tests/integration/snapshot12.test.mjs:66`). That is after the level change, so both runs show a freshly
built level 2. The assertion cannot see `restore_presentation`.

The code itself is right in headless step mode. Probe `p2_presentation.mjs` checkpoints during the
notice fade, and the restored presentation equals the straight run at each of 36 ticks
(`logs/p2.out`, 0 diffs).

Fix:
- compare presentation per tick right after the restore, before any level change;
- add a bullet-in-target refusal and a player-in-exit refusal to T-SNAP-UNSUPPORTED (`p8_areas.mjs`
  shows both refusals work);
- add the other build fields to T-SNAP-REFUSE and T-SNAP-COMPAT.

### MEDIUM

**M-1. The restored rendered frame differs from the straight run beyond particles, and only particles
are reported.**

Evidence: `p14_rendered.mjs` → `logs/p14.out`, `logs/p14_imgdiff.out`, `logs/p14_straight_t20.png` and
`logs/p14_restored_t20.png`.

At tick 20, the restored session's HUD reads "tick 15" and the straight run's reads "tick 0". That
accounts for 157 of the 163 differing pixels.

`restore()` calls `game._refresh_hud()` at the checkpoint tick (`adapter.gd:325`). The game itself
refreshes the HUD only on events.

`time.state` reports only `restored_particles`. `capture.frame` answers carry no presentation verdict at
all. `SNAPSHOTS.md:107` ("Not exact, stated: particles") is therefore false.

Fix: checkpoint the HUD text (or the tick of its last refresh) and set it on restore, or report it as a
reason. Put the verdict on frame answers.

**M-2. The `exact` verdict and the `E_CHECK_FAILED` guard rest on the projection hash. That hash omits
checkpointed state: RNG state, the event ring's contents, `notice_left`, `built_at_tick`.**

Evidence: `p7_tamper.mjs` → `logs/p7.out`. Both bodies below were resealed with a valid checksum.

| Body | Load answer | What actually happened |
|---|---|---|
| `rng_state` changed | `exact: true` | The run diverges: 1 sparkle against 0 after 200 ticks |
| Events emptied, `notice_left` 0, `built_at_tick` 7 | `exact: true` | — |

Fix: after the apply, take `snapshot()` again and compare its canonical JSON (game and runner) with the
checkpoint body.

**M-3. There is no schema validation of the checkpoint body.**

Evidence: `logs/p7.out`.
- A `pending_inputs` entry without `tick` stops `_apply_snapshot` with a GDScript error. The gateway
  then waits **30 s** (`runner did not answer snapshot.apply within 30000 ms`) before rolling back.
- A body without `player` fails as `the adapter could not restore the checkpoint: unknown`.

`readDocument` checks only the top-level keys (`src/core/snapshots.mjs:67`). The issue asks for "schema
validation". Validate `header` and `body`, including the runner section, with a JSON schema before
anything is sent to the runtime.

**M-4. `snapshot.load` has no session exclusion between its rollback capture and its apply. A concurrent
client's ticks are silently undone.**

Evidence: `p5_rollback_race.mjs` → `logs/p5.out`. In 6 of 6 trials:
- `time.step` (3 ticks), sent together with a failing load, answered tick 53;
- the load rolled back to tick 50 and answered `rolled_back: true`;
- the session was left at tick 50.

`applyTransactional` takes `before` and applies in two separate runner requests
(`src/features/snapshot/commands.mjs:39-51`). The runner only checks `_step_budget` and `_advance` when the
apply is queued (`runner.gd:1372`). This is one of the "queued event and save races" the issue names.

Fix: hold a per-session mutation lock across take, apply and rollback, or let the runner do
take+apply+rollback as one request at one boundary.

**M-5. The atomic-store guarantees hold only within one process. Two gateways or daemons on one home
break them.**

Evidence: `p6_store_race.mjs` → `logs/p6race.out`, and `p6_store_race_ow.mjs` → `logs/p6race_ow.out`.

- **Saves without `overwrite`:** both writers succeeded in **40 of 40** trials (no `E_REVISION`). In some
  trials no backup was left, so one checkpoint was lost outright.
- **Concurrent overwrites:** in 33 of 40 trials one writer failed with a raw `ENOENT` (not a StudioError)
  and left a `.tmp-` file behind.

Cause: check-then-rename at `snapshots.mjs:40,45-46`, plus the in-process `locked` map
(`commands.mjs:19-25`). `SNAPSHOTS.md:58` ("six concurrent saves … no temporaries") is true only
in-process.

Fix:
- without `overwrite`, use `fs.linkSync(tmp, file)` (EEXIST is atomic);
- with `overwrite`, take an `O_EXCL` lock file;
- map errors to StudioErrors;
- clean up or report stale `.tmp-` files in `snapshot.list`.

**M-6. An in-place rewind leaves the session's game files from the abandoned future. A new-session
restore carries none of them.**

After a rewind to before the exit, the session's `progress.json` still holds the exit save of the
discarded run, while the game's `saves` counter is 0. This is shown by T-SNAP-FILES's own assertion
`load wrote neither the save` (`snapshot12.test.mjs:166`).

A game that reads its save, as motorio does on start or on scene changes, would not continue exactly.
These files sit in the session's **private** data home, not the player's. `SNAPSHOTS.md` §1 treats them
as untouchable "player's files", and never says that a rewind leaves them stale.

Fix: checkpoint and restore the session's private `user://` files (Studio may write its own copy), or
state the limit and refuse loads for games that declare a read-back save.

**M-7. Platform persistence limits and browser durability are asserted away, not documented.**

`SNAPSHOTS.md:113-118` gives one sentence, and says durability "is not something a checkpoint relies on".
It does not cover:
- IndexedDB's asynchronous flush;
- quota and eviction;
- private mode;
- the repository's own measured loss of a save made about 1 s before a reload (`AUDIT.md:342` H-016,
  `BASELINES.md:228`).

The issue asks for both explicitly.

A Web session itself works. `p11_web.mjs` → `logs/p11.out` shows save, in-place load (120 ticks exact)
and a native restore of a Web checkpoint (120 ticks exact). This is untested in the suite.

### LOW

- **L-1. Wire precision.** The full-precision wire changed every ordinary answer.

  | Field | Before (`JSON.stringify(msg)`) | After |
  |---|---|---|
  | `presentation.notice_alpha` | `0.8` | `0.7999999999999999` |
  | `coin_rotation` | `1.570796` | `1.5707959999999999` |

  Positions now show `341.92400000000004`. Evidence: `p13_precision.mjs` → `logs/p13_full.out` and
  `logs/p13_pre.out`, with the old `_send` restored for one run.

  The state hash and `until` conditions are evaluated in GDScript and are unaffected. JS-side equality
  with the declared 1e-4 and 1e-6 grid breaks. The change was not needed for the reference: its floats
  are float32, as the designer's own mutation note says.

  Fix: scope full precision to checkpoint payloads (`runner.gd:2016`).

- **L-2. Not all recorded build fields are compared.** `engine_version` and `runtime` are recorded but
  never compared (`snapshots.mjs:94`). A checkpoint from another Godot version or runtime restores as
  `exact: true` (`logs/p10.out` `engine_mismatch`).

- **L-3. Recovery prefers the old backup over an intact newer checkpoint.**
  - A crash between the two renames leaves the new, complete, fsynced checkpoint in `.tmp-…`. Recovery
    loads the old `.bak` instead, and the temp is never reported or cleaned (`logs/p10.out`
    `crash_window`).
  - In that state, a save without `overwrite` succeeds, because the name exists only as its backup.
  - An `overwrite` over a damaged file rotates the damage into `.bak`, and both good versions are lost
    (`overwrite_over_damaged`).
  - Backup recovery silently substitutes an *older* checkpoint with `ok: true` (a warning on `load`; none
    on `restore`).

- **L-4. Some unreadable files surface as internal errors.**
  - A deeply nested body raises `RangeError`: `snapshot.diff` answers `E_INTERNAL`, and `snapshot.list`
    shows `code: null` (`logs/p10.out`).
  - `snapshot.diff` bounds the number of changes but not bytes. A large leaf gives `E_INTERNAL "returned
    62914806 bytes"` (`logs/p10b.out`).

- **L-5. A rewind is impossible from states that are not checkpointable.** While the player stands in the
  closed exit or touches a coin, `snapshot.load` is refused (`E_SESSION`), because the rollback capture is
  refused (`logs/p8.out`).

  For an in-place rollback no physics step runs between the apply and the rollback, so the area refusal
  is not needed there. `SNAPSHOTS.md:91` mentions only holds.

- **L-6. Event cursors survive a rewind with no epoch.** A pre-rewind `events.subscribe` cursor at seq 10
  silently skips the new timeline's events 3–10, which reuse those seq numbers (`logs/p9.out`).

- **L-7. `snapshot.restore`'s answer is thinner than `snapshot.load`'s.** It omits `migrated_from` and the
  backup-recovery warning.

- **L-8. Preference retention is shown only vacuously.** The reference never reads or writes
  `prefs.cfg`: the test creates it by hand (`snapshot12.test.mjs:162`).

## What holds (checked, not assumed)

- **Unit suite:** 124/124 (`logs/unit.log`).
- **`snapshot12` integration suite:** 8/8 twice (`logs/int1.log`, `logs/int2.log`; checkpoint at 146
  both times).
- **Level changes:** a level-2 checkpoint restores through the hand-off, and a save right after the
  restore is accepted with the same hash (no stale hold). In-place loads across the level boundary in
  both directions (2→1 for 250 ticks, 1→2 for 60) continue exactly, with no clock jump (`logs/p3.out`).
- **Held actions:** a `dash` held across the checkpoint makes no spurious edge after a restore (advance
  or step), after an in-place load, or with a load and a step sent together (`logs/p4.out`).
- **Many bullets:** with 14 bullets in flight (40 shots), both a new-session and an in-place
  continuation are exact for 120 ticks (`logs/p15.out`).
- **Presentation:** tick-driven presentation after a restore during the notice fade is exact for 36
  ticks in headless step mode (`logs/p2.out`).
- **Bullet refusal:** a bullet in the target is refused at its overlap tick, and the next tick is
  accepted (`logs/p8.out`).
- **Store refusals:**
  - flipped byte, truncated file, newer format, other game and other build are refused (suite);
  - both the file and its backup damaged gives `E_SCHEMA`;
  - name, namespace and project traversal are refused by pattern.
- **Malformed bodies:** they roll back to the exact prior state and the session survives (`logs/p7.out`).
- **The player's files:** no real user folder of the reference exists after all runs
  (`~/.local/share/godot/app_userdata/` has none). Restored sessions run in private data homes.
- **Web:** checkpoints work on a Web session (`logs/p11.out`).
- **Read-only lint:** it covers `snapshot`, `unsupported_snapshot_state` and `float_fingerprint`
  (`conformance.mjs:31-32`).

## Commands run, results, load

All commands ran with `GAMO_STUDIO_HOME` and `GAMO_STUDIO_TEST_TMP` under
`/home/merti/Workspace/gamo-studio-review/step12/`, at most one rendered or browser job at a time.

| Command | Result | Load (1 min), swap |
|---|---|---|
| `gamo-studio/bootstrap.sh` | doctor pass | 1.76; swap 8191/8191 used (pre-existing) |
| `npm test` | 124/124 | 1.75 → 2.52 |
| `node --test --test-concurrency=1 tests/integration/snapshot12.test.mjs` (×2) | 8/8, 8/8 | 2.40 → 4.75; 3.73 → 2.42 |
| `node probes/p1_contact.mjs` (+ `p1b`, `p1c`, `p1d`, `p1e`, the floating control) | B-1 | about 5 |
| `node probes/p2_presentation.mjs` | 0 diffs | — |
| `node probes/p3_levels.mjs` | holds | 2.5 |
| `node probes/p4_held_edge.mjs` | holds | — |
| `node probes/p5_rollback_race.mjs` | M-4 | — |
| `node probes/p6_store_race*.mjs` | M-5 | — |
| `node probes/p7_tamper.mjs` | M-2, M-3 | — |
| `node probes/p8_areas.mjs` | L-5 | — |
| `node probes/p9_cursor.mjs` | L-6 | — |
| `node probes/p10_store_edges.mjs`, `p10b.mjs` | L-2, L-3, L-4 | — |
| `node probes/p11_web.mjs` (browser) | holds | 4.0 → 4.4 |
| `node probes/p12_phantom.mjs` (+ the rebuild experiment) | B-2 | — |
| `node probes/p13_precision.mjs` (×2, old and new `_send`) | L-1 | — |
| `node probes/p14_rendered.mjs` (rendered) + `godot --headless --script probes/imgdiff/diff.gd` | M-1 | 5.1 → 5.2 |
| `node probes/p15_bullets.mjs` | holds | — |
| `python3 probes/mutate.py` (10 mutations) | 1 caught, 9 not (one expected) | peaks of 13–16 from another job; a mutation that passes under load is still a pass |

Every local edit (the mutations and two experiments) was reverted with `git checkout`. The worktree was
clean before it was removed.


---

## Appended: the delta re-check report (unedited)

SHA-256 of the report file: `d6827d34ca38f41dcbad6caaf49c98cf7803834eb9d85ef82dbdac23097d29e8` (archive copy `~/Workspace/gamo-studio-artifacts/step12/delta/DELTA.md`)

# Delta re-check — GAMO Studio Step 12 (#208) at `c2749440`

Reviewer: the agent context that wrote the Step 12 review (`REVIEW.md`, SHA-256 `f03eecd7…`).

I checked the corrections at `c2749440` in a clean detached worktree
(`/home/merti/Workspace/gamo-studio-review/step12-delta/wt`, removed at the end). `GAMO_STUDIO_HOME` and
`GAMO_STUDIO_TEST_TMP` were under `/home/merti/Workspace/gamo-studio-review/step12-delta/`. I looked at the
Step 11 delta corrections only where they touch Step 12.

- Probes: `probes/`. The first review's probes are repointed at the new worktree; `p16`–`p27` are new.
  The mutation runner is `mutate2.py`.
- Outputs: `logs/`.
- Hashes: `SHA256SUMS`.

## Verdict: **not met**

**What is fixed.** Of the 19 findings, 17 are resolved and 2 partly resolved. None of the first review's
failures reproduces with my original probes:

| First-review failure | Result at `c2749440` |
|---|---|
| Contact checkpoints (floor 58, sliding 120, corner 330, 360; wall 100–200) | Exact, both in a new session and in place |
| Phantom coin pickup after an in-place rewind | Gone |
| HUD region of the rendered frame | Pixel-identical |
| Cross-process save races | 0 double wins, no leftover temporaries |
| Event cursor from before a load | Refused |

The suites pass: unit 135/135, `snapshot12` 17/17, `replay13` 8/8.

**Why it is still not met.**
- **NEW-1 (blocker).** A checkpoint taken while the on-screen DASH button is held by the mouse is accepted
  with `exact: true`. The continuation diverges at the next click, both in a new session and in place.
  The in-place case is new: it comes from the B-2 rebuild. The fix is small: refuse while a GUI control
  is pressed, and add a test.
- **NEW-2 (high).** The L-5 fix (a rewind from an area contact) and the B-2 fix (every apply rebuilds the
  scene) contradict each other. A failed load, rolled back while the player touches a coin, answers
  `rolled_back: true`, but the coin is picked up 2 ticks late.

The rest of the new findings are non-blocking.

## The first review's findings

| Finding | Status | Evidence |
|---|---|---|
| **B-1** grounded contact | **RESOLVED** | See below |
| **B-2** phantom pickup | **RESOLVED** | See below |
| **H-1** tests weaker than claimed | **RESOLVED** | See below; one new test has the same weakness (NEW-7) |
| M-1 HUD at the restore tick | **RESOLVED** | See below; a LOW residual |
| M-2 hash-only verdict | **RESOLVED** | See below |
| M-3 no body schema | **PARTLY** | See below |
| M-4 load vs another client | **PARTLY** | See below |
| M-5 cross-process store | **RESOLVED** | See below; LOW residuals |
| M-6 stale game files after a rewind | **RESOLVED** for the reference | See below |
| M-7 Web persistence limits | **RESOLVED** | See below |
| L-1 full precision everywhere | **RESOLVED** | See below |
| L-2 engine and runtime not compared | **RESOLVED** | See below |
| L-3 recovery preferred an old backup | **RESOLVED** | See below |
| L-4 deep nesting and huge diffs | **RESOLVED** | See below |
| L-5 no rewind from an area contact | **RESOLVED as asked** | See below; its premise no longer holds (NEW-2) |
| L-6 event cursors across a rewind | **RESOLVED** | See below; a LOW residual |
| L-7 `restore` answers less | **RESOLVED** | Code |
| L-8 vacuous preference test | **RESOLVED** | See below |

**B-1.**
- `p1_contact`, `p1b`, `p1c` all show first-diff `-1`, both in a new session and in place, at every
  contact checkpoint.
- The reference player is now a floating body. A grounded body in contact is refused.
- Mutation R12 (the grounded refusal removed) is caught by T-SNAP-CONTACT.

**B-2.**
- `p12_phantom`: after the rewind, `coins` is 0 and the hash at tick 22 equals the straight run's.
  `p1e` shows the same.
- Mutation R3 (no rebuild in place) is caught by T-SNAP-PHANTOM.
- Cost: an in-place load takes about 57 ms on the reference (8 runs, `p27`).

**H-1.**
- Mutation R1 (presentation not restored) is caught by T-SNAP-PRESENTATION.
- Mutation R2 (the bullet refusal removed) is caught by T-SNAP-AREAS.
- Build fields: R8 is caught by the unit test T-SNAP-COMPAT.
- The new store test does not protect its claim (NEW-7).

**M-1.**
- `p14` and `p14_imgdiff.out`: 6 pixels differ, all at the exit's particles ([599,170]–[608,179]), and
  0 in the HUD line. `restored_particles` is reported.
- Residual (LOW): `capture.frame` answers still carry no presentation verdict.

**M-2.**
- Mutation R4 (no whole-state check) is caught by T-SNAP-WHOLE.
- My earlier "resealed RNG" probe was not a valid test of this finding. A resealed document is a
  different, valid checkpoint, and restoring it exactly is correct. I accept the designer's point.

**M-3.**
- Fixed:
  - the runner section is schema-checked: a pending input without `tick` is refused with `E_SCHEMA` in
    1 ms (`p7`);
  - mutation R11 (no runner body check) is caught.
- Still open:
  - the game section is free-form; a level the build lacks bricks the session (NEW-3);
  - a pending action input without `action` passes both checks and is silently dropped at its tick, with
    `exact: true` (`p23`).

**M-4.**
- Fixed for queued mutations:
  - `p5`: the step's ticks stand in 6 of 6 trials;
  - mutation R5 (the exclusive does not hold) is caught by T-SNAP-RACE.
- Still open: clock controls bypass the exclusive hold (NEW-5).

**M-5.**
- `p6`: 0 of 40 double wins without `overwrite`; with `overwrite`, 80/80 ok and 0 leftover temporaries.
- Residuals: NEW-6 and NEW-7 (LOW).

**M-6.**
- T-SNAP-FILES passes.
- Reference saves up to 700 KB checkpoint and load fine (`p16`).
- The stated 1 MiB bound is not reachable (NEW-4).
- Mutation R10 (the `allowed_root` check removed) is not caught: no test covers that check (LOW).

**M-7.**
- SNAPSHOTS §8 now states the asynchronous flush (with H-016), quota and eviction, and private windows.
- `p11` (Web): an in-place load gives 120 equal ticks, and a native restore of the Web checkpoint gives
  120 equal ticks.

**L-1.**
- `p13`: `notice_alpha` is 0.8 again and `coin_rotation` is 1.570796.
- Mutation R9 (full precision on every answer) is not caught: no test covers this (LOW).

**L-2.**
- `p10`: another engine version gives `E_VERSION`; with `allow_build_mismatch` the result is
  `exact: false`.
- Mutation R8 (engine not compared) is caught.

**L-3.**
- `p10`:
  - a complete temporary is recovered and put in place;
  - a name that exists only as its backup gives `E_REVISION`;
  - a damaged file is dropped and the good backup kept.
- Mutation R7 (no temporary recovery) is caught by T-SNAP-CRASH.

**L-4.**
- Deep nesting is `E_SCHEMA` (`p10`).
- `p27`: a diff against 256 events of 8 KB each answers 435 bytes, with the large leaf cut.

**L-5.**
- `p8`: a rewind from the closed exit is now allowed (`load_from_here: ok`).
- Its premise is now false; see NEW-2.

**L-6.**
- `p9`: a cursor from before the load is refused with `E_SCHEMA` ("rewound … timeline 1").
- Residual (LOW): `events.since` takes no timeline. A seq read before the load answers `[]` from the new
  timeline. The answer carries `timeline: 1`, but nothing is refused (`p22`).

**L-8.** The reference writes `prefs.cfg` on each menu toggle, and T-SNAP-FILES checks that the file
survives the rewind byte for byte.

## New findings

### BLOCKER

**NEW-1. A GUI control's pressed state is neither checkpointed nor refused. A mouse or touch hold on the
on-screen DASH button across a checkpoint diverges, and the restore answers `exact: true`.**

Evidence: `p20_button_hold`. The mouse holds the button from tick 10 to 30 and clicks it again at 70. The
checkpoint is taken at tick 20, while the button is held.

| Run | Dashes at tick 100 | First differing tick |
|---|---|---|
| Straight | 2 | — |
| New-session restore | 1 | 70 |
| In-place load | 1 | 70 |

`p21` separates the input paths with the same pattern: hold across the checkpoint, release, press again.

| Input path | Exact after restore? |
|---|---|
| CLI action | yes |
| Key (`input.gesture` key) | yes |
| Mouse on the button | **no** (1 dash instead of 2) |

Cause, in order:
1. The checkpoint restores `Input` "dash" as pressed (`runner.pressed`).
2. Every apply rebuilds the scene (`adapter.gd:308`), so the new Button never saw the press.
3. At tick 30 the mouse-up reaches a Button that is not pressed, so `button_up` and
   `_on_dash_button_up` never run (`main.gd:396-400`).
4. "dash" stays pressed, so the click at tick 70 makes no edge and no dash.

The in-place case worked before the B-2 rebuild, which kept the same Button node. Step 13's
T-RPL-INPUT-EQUIV says mouse and touch are the keyboard's equals.

Fix:
- `unsupported_snapshot_state` refuses while any `BaseButton` in the scene `is_pressed()` (or
  `game.dash_button.button_pressed`), with the reason;
- add a T-SNAP case for a mouse hold and a touch hold.

### HIGH

**NEW-2. A rollback from an area contact is not exact. The L-5 premise ("no physics step runs between the
apply and the rollback") no longer holds, because the rollback apply rebuilds the scene too.**

Evidence: `p19_rollback_contact` and `p19b`. The setup is the designer's route at tick 165, where the
player touches Coin1 and the pickup is pending. A `restore_fail` load answers
`E_CHECK_FAILED, rolled_back: true`.

| Run | Coin pickup event |
|---|---|
| Same route, no load | tick 165 |
| After the rollback | tick 167 |

The hash first differs at tick 166. The end state agrees again (coins 2).

The fresh scene loses the pending contact: the new area meets the player one step later. `SNAPSHOTS.md` §3
still states the old rationale.

Fix, either of:
- refuse area contacts in the rollback capture again (that is, revert L-5 and document it);
- carry the pending contact through the rebuild.

Add the case to T-SNAP-AREAS: a failed load while touching, then N ticks compared with a run without the
load.

### MEDIUM

**NEW-3. A game section naming a level the build lacks makes an endless rebuild loop and bricks the
session.**

Evidence: `p22`, with `game.level: 3` resealed (another build with `allow_build_mismatch` reaches the same
state).
- `snapshot.load` answers after **30 s**: "runner did not answer snapshot.apply … the rollback failed too:
  reattaching … stop this session".
- After that, every command, including `time.state` 3 s later, is `E_SESSION reattaching`.

Cause: `restore()` asks for `reload` whenever `level != game.level` (`adapter.gd:308-312`). Level 3 maps to
`main.tscn`, which is level 1, which asks to reload again. The runner never bounds this
(`runner.gd:637-642`).

Fix: when `restore(…, {rebuilt: true})` asks to reload again, fail at once with `E_CHECK_FAILED`. Also
validate the adapter's game section against an adapter-declared schema.

**NEW-4. The 1 MiB bound on save files is larger than the 1 MiB wire line can carry. Checkpoints over
about 760 KB hang for 15 s and end in `E_TIMEOUT`.**

Evidence: `p16`.

| Saves in the session | `snapshot.save` result |
|---|---|
| 500 KB | 684,529 bytes, ok |
| 700 KB | 957,597 bytes, ok |
| 800 KB | `E_TIMEOUT` "runner did not answer snapshot.take within 15000 ms" after 15.0 s |
| 1000 KB | same |
| Step 11's `big_events` ring | same |

The take answer, base64 plus state, is longer than `MAX_LINE_BYTES` = 1 MiB (`wire.mjs:12`), so the
gateway drops it. `GAME_FILES_MAX_BYTES` is 1048576 (`runner.gd:554`), and `SNAPSHOTS.md` §1 says
"at most 1 MiB". The same limit applies to the apply request (`runner.gd:28`).

Fix: bound the whole take answer under the line (about 700 KB of saves) and refuse with a reason, or send
large checkpoints in pages or as a file.

**NEW-5 (the M-4 residual). Clock controls bypass the exclusive hold. A `time.resume` during a load breaks
the transaction.**

Evidence: `p26`, in engine-fixed-step mode with the clock paused.

| `time.resume` sent after | Load answer | Session afterwards |
|---|---|---|
| 0 ms | refused, `E_SESSION` (nothing applied) | unchanged |
| 10 ms | `E_CHECK_FAILED`, "the rollback failed too … rolled_back=false" | at tick 38: neither the state before (65) nor the checkpoint (30) |
| 30 ms or more | ok | clock resumes after the load |

`gateway.mjs` says this outright ("Clock controls … are not queued and may still act"). `SNAPSHOTS.md` §6
claims the load is "transactional and exclusive".

Fix: refuse clock controls while an exclusive section is open, or let the runner refuse a resume while
a checkpoint transaction is pending.

### LOW

- **NEW-6. Lock-file edges in the store.**
  - Breaking a stale lock races. With a dead writer's lock planted, 2 of 200 concurrent overwrites failed
    with `E_RUNTIME ENOENT` (`p17b`): two writers both broke the lock and both entered.
  - `withLock` busy-waits with `Atomics.wait` for up to 10 s (`snapshots.mjs:50`), blocking a daemon's
    event loop for every session.
- **NEW-7. T-SNAP-PROCESSES starts its writers with no barrier, so it cannot see the race it names.**
  - Removing both protections (the lock and `linkSync`; mutation R6c) still passes the test.
  - Under the same mutation, my barrier probe gives 29/40 double wins (`p6race_under_R6c.out`).
  - Removing either protection alone (R6, R6b) is also uncaught. That is expected: each protection
    covers the other.
- **NEW-8. The whole-state check's edges.**
  - It compares arrays in order, so a hand-written or fixture checkpoint whose pending inputs are not
    sorted is refused with "runner.pending_inputs differs" (`p23`).
  - The 12-digit tolerance is load-bearing for the reference: mutation R14, an exact comparison, fails
    T-SNAP-EXACT, LEVEL and INPLACE on `game.events`, whose event data floats land 1 ulp off. It would
    also hide a 1-ulp error in a float64 game value that the fingerprint does not cover. The reference
    has no such value.
- **NEW-9. Gaps the designer's mutations did not cover.**

  | Mutation | Check removed | Caught? |
  |---|---|---|
  | R13 | the new environment-interval refusal | no (the whole file passes) |
  | R10 | the `allowed_root` check | no |
  | R9 | L-1, full precision on every answer | no |

- **NEW-10. A load can outlive its 60 s command timeout while still holding the session.** The worst case
  is take 15 s + apply 30 s + check 15 s + rollback 30 s. The client then gets `E_TIMEOUT` with
  `handler_stopped: false`.
- **NEW-11. Every apply now rebuilds the level.** On the reference this costs about 57 ms per load; a
  restore takes about 3.5 s, mostly the session start. On a large game it would be a full level reload
  per load or seek. SNAPSHOTS does not state the cost.
- **NEW-12. `replay.seek` applies with neither the whole-state check nor the exclusive hold**
  (`replay/commands.mjs:161`).

## The designer's mutations, re-run

I re-ran equivalents of the designer's clean run from `mutations_fix12.txt` independently, on my own
worktree. Every result matches theirs. I added mutations for L-1, L-2, L-3, M-5 and the environment
interval, and an exact-number comparison.

| Result | Mutations |
|---|---|
| **Caught (10)** | R1 presentation, R2 bullet refusal, R3 no rebuild, R4 no whole check, R5 exclusive off, R7 no temporary recovery, R8 engine not compared, R11 no runner body check, R12 grounded refusal, R14 exact numbers |
| **Not caught (6)** | R6 and R6b (each protection alone: expected), R6c (both protections: NEW-7), R9, R10, R13 (NEW-9) |

Each mutation was reverted with `git checkout`, and the tree was clean after each batch. No probe ran from
the worktree while a mutation was applied.

## Commands, results, load

All runs used the private home and temp folders above. Swap was full beforehand: 8188–8191 of 8191 MB,
pre-existing.

| Command | Result | Load (1 min) |
|---|---|---|
| `gamo-studio/bootstrap.sh` | doctor pass | — |
| `npm test` | 135/135 | 0.79 → 1.43 |
| `node --test --test-concurrency=1 tests/integration/snapshot12.test.mjs` | 17/17 | 1.43 → 1.63 |
| `… tests/integration/replay13.test.mjs` | 8/8 | 1.63 → 1.70 |
| `probes/run_headless.sh`: `p1`, `p1b`, `p1c`, `p12`, `p1e`, `p2`, `p3`, `p4`, `p5`, `p7`, `p8`, `p9`, `p13`, `p15` | B-1, B-2, M-2, M-3 partly, M-4 queued, L-1, L-5 and L-6 checked; holds re-checked | 1.6 → 3.5 |
| `p6` (×2), `p17`, `p17b` (store races), `p10` (store edges) | M-5, L-2, L-3, L-4; NEW-6 | — |
| `p16` | NEW-4 | 1.7 |
| `p22` | NEW-3 | 1.3 → 1.4 |
| `p26` | NEW-5 | — |
| `p19`, `p19b` | NEW-2 | — |
| `p20`, `p21` | NEW-1 | — |
| `p14` (rendered) + `godot --headless --script probes/imgdiff/diff.gd` | M-1 | 1.3 → 1.2 |
| `p11` (browser) | M-7 | 1.2 → 2.8 |
| `p23`, `p27` | M-3 residual; NEW-8; cost; L-4 | — |
| `python3 probes/mutate2.py …` (16 mutations, about 9 min) | 10 caught | 2.9 at start |

At most one rendered or browser job ran at a time. I started and stopped every session myself, and no
process of mine was left running. No real save folder was touched: the reference has none under
`~/.local/share/godot/app_userdata/`.

## Appended: the second delta re-check report (unedited)

# Second delta re-check — GAMO Studio Step 12 (#208) at `bda56b92`

**DELTA NOT MET.**

| Finding | Status |
|---|---|
| NEW-1 | MET |
| NEW-2 | MET |
| NEW-3 | MET |
| NEW-4 | MET |
| NEW-5 | MET |
| NEW-6 | **NOT MET** |
| NEW-7 | MET |
| NEW-8 | MET |
| NEW-9 | **PARTIALLY** |
| NEW-10 | **PARTIALLY** |
| NEW-11 | MET |
| NEW-12 | MET |

No blocker or high finding remains. Everything still open is medium or low. Fixed, Step 12 would be "met
after listed non-blocking corrections".

## How I checked

- Reviewer: the agent context that wrote `REVIEW.md` and `DELTA.md`.
- Worktree: `/tmp/gs-s12d2`, detached at `bda56b92`, added from `~/Workspace/gamo-studio-wt`. Its
  `node_modules` was a symlink to `~/Workspace/gamo-studio-wt/gamo-studio/node_modules`. The worktree is
  removed.
- Home and temp: under `/home/merti/Workspace/gamo-studio-review/step12-delta2/`.
- Probes: `probes/`. Outputs: `logs/`.
- The `DELTA.md` appended in `REVIEW_STEP12.md` is byte-identical to mine (`diff` exit 0).

## Suites

The host was shared with another regression run (asset15).

| Suite | Result | Load (1 min) |
|---|---|---|
| `npm test` | 141/141 | 3.6 → 5.9 |
| `snapshot12` | 21/21 | 5.9 → 6.0 |
| `replay13` | 13/13 | 6.0 → 4.7 |

## Per finding

| Finding | Status | Evidence |
|---|---|---|
| NEW-1 GUI hold | **MET** | `p20`: the save at tick 20 with the mouse on the button gives `E_UNSUPPORTED` "a GUI control is held (DashButton)". `p21`: the action and key holds are still exact, both in a new session and in place; the mouse hold is refused. S1 (refusal off) is caught by T-SNAP-GUI. |
| NEW-2 rollback from contact | **MET** | `p19b`: a load while touching Coin1 gives `E_SESSION`, and the next 40 ticks equal the run without the load (coin at 165 in both). S2 (rollback skips areas again) is caught by T-SNAP-AREAS. |
| NEW-3 unknown level | **MET** | `p22`: level 3 gives `E_CHECK_FAILED` "…level 3.0; this build has levels 1 and 2" in 58 ms, rolled back; `time.step` works afterwards. S6 alone and S7 alone are not caught; S6+S7 together are caught, as the designer states. |
| NEW-4 size bound | **MET** | `p16`: saves of 700, 800 and 1000 KB are refused in 3–5 ms ("larger than 524288 bytes"); `big_events` is refused with "3068787 bytes, more than one answer carries (900000)"; 500 KB is ok. S3 is caught by T-SNAP-BOUNDS. |
| NEW-5 controls | **MET** | `p26`: `time.resume` sent 0–50 ms into a load gives `E_SESSION`, every load is exact, and the session stays at tick 30. S4 is caught by T-SNAP-CONTROLS. |
| NEW-6 stale lock | **NOT MET** | See below. |
| NEW-7 process test | **MET** | R6c (no lock, copy instead of link) is now caught by T-SNAP-PROCESSES. |
| NEW-8 order | **MET** | `p23`: an unsorted pending list loads with `exact: true`. S5 (no sort) is caught by T-SNAP-COMPARE. |
| NEW-9 untested guards | **PARTIALLY** | See below. |
| NEW-10 60 s bound | **PARTIALLY** | See below. |
| NEW-11 cost stated | **MET** | `SNAPSHOTS.md` §6 says "~57 ms per load on the reference". |
| NEW-12 `replay.seek` | **MET** | `replay/commands.mjs:202-203`: `clock.set` first, then `applyCheckpoint` under `port.exclusive`. `replay13` passes 13/13. |

### NEW-6: a stale lock is still broken by two writers at once

Probe `p17b`/`p17c`: a dead writer's lock is planted, then two overwriters race, over 450 trials.

| Outcome | Trials |
|---|---|
| Both writers answer ok, but one checkpoint is in neither the file nor the backup (a silent lost write) | 4 |
| One writer fails with `E_RUNTIME` ENOENT | 1 |

The rename does not stop the race (`snapshots.mjs:48-50`):
1. Writer B judges the lock stale from the content it read earlier.
2. Writer A has meanwhile broken it and taken a fresh lock.
3. B's `renameSync(lock, mine)` then renames A's fresh lock away, and both writers proceed.

No test plants a stale lock, so this path is never exercised. For comparison, at `c2749440` my probe gave
2 errors and 0 silent losses in 200 writes. The rewrite replaced reported errors with silent losses.

Fix: after the rename, read `mine` and check it is the lock judged stale (pid, time and a nonce); if it is
not, the lock was fresh and must be put back. Add a stale-lock race to T-SNAP-PROCESSES.

### NEW-9: two of the three guards are still untested

R10 (the private-folder check removed) is caught by T-SNAP-EDGES. Two mutations still pass T-SNAP-EDGES:

| Mutation | Why the test misses it |
|---|---|
| R13, the `_env_frames_left` refusal removed | the test also accepts "held: focus", and the focus hold still refuses |
| R9, `_ok(…, full := true)` | its short-float check uses a value that is short at either precision |

Under R9, my `p13` gives `notice_alpha` 0.7999999999999999, against 0.8 with the commit as built.

### NEW-10: a timed-out load is still applied later

The steps are bounded (10 + 20 + 10 + 15 s), but the wait in the session queue is not.

Probe `p28`: a `snapshot.load` queued behind a 4-million-tick `time.advance`.
- The load answers `E_TIMEOUT` at 60,003 ms, with `handler_stopped: false`.
- The advance ends at 91.8 s.
- The checkpoint is then applied anyway: the tick goes from 4,000,010 to 10.

A command reported as failed takes effect about 30 s after its answer. `SNAPSHOTS.md` §6 says "it answers
inside its 60 s". This existed at `c2749440` and is not fixed.

Fix: check the command's signal or deadline when the exclusive section starts, and apply nothing after
the answer has gone.

## What the corrections broke or left stale

- **L-5 is reverted on purpose.** A rewind from a contact state is refused again: from the closed exit,
  `snapshot.load` gives `E_SESSION` (`p8`). `SNAPSHOTS.md` §3 states it.
- **NEW-6.** The rewrite did not fix the race, and silent lost writes now appear (above).
- **Stale documentation:**
  - `SNAPSHOTS.md:16` still says "the saves, at most 1 MiB" (the bound is now 512 KB);
  - §4 says "only one rename succeeds" (false, above);
  - §6 says the load "answers inside its 60 s" (false when queued, above).
- **An M-3 residual remains (low).** A pending action input without `action` passes the schema and the
  runner's check, and is silently dropped at its tick, with `exact: true` (`p23`).
- **New generality gaps (low, not the reference).** `_held_controls` skips toggle buttons and
  non-`BaseButton` controls such as `TouchScreenButton`, and stops after 4096 nodes.

## Still holding

The first review's failures stay fixed (`p1`, `p12`, `p4`, `p5`, `p9`, `p15`):
- contact checkpoints: first difference −1 at all four, both in a new session and in place;
- no phantom pickup;
- held action and key edges;
- the step race;
- timeline cursors;
- bullets.

## Mutations

Each mutation was reverted with `git checkout`; the tree was clean after each batch. No probe ran from the
worktree while a mutation was applied. The host load during the batch was 4.4–5.0, from the other run.

| Result | Mutations |
|---|---|
| **Caught (8)** | S1, S2, S3, S4, S5, S6+S7 together, R6c, R10 |
| **Not caught, as expected** | S6 alone and S7 alone (each guard covers the other); R6 and R6b (single store protections) |
| **Not caught, gaps** | R9, R13 (NEW-9) |

SHA-256 of the report file: `3b34ea006c3cac2bc48e514e8f66ab5bb72e2a88f59b4de556160777c1b87a50` (archive `~/Workspace/gamo-studio-artifacts/step12/delta2/DELTA2.md`).

## Appended: the delta re-check 3 report (unedited)

# Third delta re-check — GAMO Studio Step 12 (#208) at `a33f064e`

**DELTA NOT MET.**

| Finding | Status |
|---|---|
| NEW-6 | MET |
| NEW-9 | MET |
| NEW-10 | **PARTIALLY** |
| Stale `SNAPSHOTS.md` lines | MET, except one sentence (NEW-10) |
| Low: a queued action without its name | MET |
| Low: GUI-hold coverage | MET, untested |

The one item left open is narrow and low severity. A load that reaches the front of the session queue
during the last ~50 ms before its 60 s deadline answers `E_TIMEOUT` and is applied anyway. Everything
else is met, and nothing the earlier rounds fixed has regressed. With NEW-10 closed, Step 12 would be
"met after listed non-blocking corrections".

## How I checked

- Reviewer: the agent context that wrote `REVIEW.md`, `DELTA.md` and `DELTA2.md`.
- Worktree: `/tmp/gs-s12d3`, detached at `a33f064e`, added from `~/Workspace/gamo-studio-wt`. Its
  `node_modules` was a symlink to the one in `~/Workspace/gamo-studio-wt/gamo-studio/`. The worktree is
  removed.
- Home and temp: under `/home/merti/Workspace/gamo-studio-review/step12-delta3/`.
- The `DELTA2.md` appended in `REVIEW_STEP12.md` is byte-identical to mine, with the SHA-256 line
  (`3b34ea00…`) after it.
- `mutations_review_corrections.txt` did not exist when I looked, so I ran my own mutations.

## Suites

Swap was full (8191 MB) throughout; the other runs on the host were active.

| Suite | Result | Load (1 min) |
|---|---|---|
| `npm test` | 156/156 | 2.3 → 5.3 |
| `snapshot12` | 22/22 | 5.3 → 6.3 |
| `replay13` | 13/13 | 6.3 → 2.3 |

## Per finding

### NEW-6 (stale lock): MET

| Probe | Trials | Lost writes | Refused | Other |
|---|---|---|---|---|
| `p17b`, a dead writer's lock planted, two overwriters | 300 | **0** | 7, at the fence ("the write lock was taken away") | — |
| `p29`, the same with writers that stay alive after writing, as a daemon does | 200 | **0** | 4 (`E_REVISION`) | 0 leaked live locks; a third writer was never blocked; no `.lock`, `.broken-` or `.tmp-` files left |

The round-2 code lost 4 writes in 450 trials. Mutations T1 (the fence made a no-op) and T2 (no put-back
after a late break) are both caught by T-SNAP-STALE-LOCK.

Residuals (low):
- **A lock whose pid now belongs to a live process is never broken.** Probe `p30`: a lock naming pid 1
  makes every save of that name wait 2.05 s and then fail with `E_REVISION` ("…pid 1"), three times out
  of three. This is the stated trade-off (never break a lock for its age), but after pid reuse the name
  stays blocked until someone deletes the `.lock` file by hand, and no Studio command does that.
- **The fence refusal says "nothing was replaced", which is not always true.** With `overwrite`, the
  second fence runs after the old file has already been rotated into `.bak`.

### NEW-9 (untested guards): MET

| Mutation | Result |
|---|---|
| R13, the environment-interval refusal removed | caught by T-SNAP-EDGES |
| R9, full precision on every answer | caught by T-SNAP-EDGES |

`p13`: `notice_alpha` is 0.8 again.

### NEW-10 (timed-out load applied later): PARTIALLY

**The reported case is fixed.** Probe `p28`: a load queued behind a 4-million-tick advance answers
`E_TIMEOUT` at 60,007 ms. The advance ends at 90.3 s, and the session stays at tick 4,000,010: nothing is
applied later. Mutation T4 (the queue's abort check removed) is caught by T-SNAP-QUEUED.

**The deadline edge is not.** Probe `p31` queues the load behind a paced advance in engine-fixed-step
mode at 1x, which gives deterministic wall time. Load was 1.6–2.5 during the run.

| Queue reaches the load at (after it was sent) | Load answer | Applied? |
|---|---|---|
| 59.82 s | ok, 59,875 ms | yes |
| 59.92 s | ok, 59,976 ms | yes |
| 59.97 s | **`E_TIMEOUT`, 60,001 ms** | **yes, tick 10** |
| 60.00 s | **`E_TIMEOUT`, 60,000 ms** | **yes, tick 10** |

The cause: `exclusive()` looks at the abort signal only once, when the transaction starts
(`gateway.mjs:311`). A transaction that starts just before the deadline runs past it, the registry
answers `E_TIMEOUT`, and the apply still happens. `SNAPSHOTS.md` §6 says "the answer `E_TIMEOUT` means
nothing was applied, then or later", which is false in this window.

Fix, either of:
- start the transaction only when the command has more time left than its bounded steps;
- check the signal again after the apply, and roll back before answering if the deadline has passed.

### The stale lines in `SNAPSHOTS.md`: MET

The 1 MiB line now says 512 KiB, and §4 describes the new lock. §6 is rewritten, but its new sentence is
the one that is false at the edge (NEW-10 above).

### Low: a queued action without its name: MET

`p23` and `p22`: `E_SCHEMA` in 1 ms, naming `/body/runner/pending_inputs/N` and the required property
`action`. Mutation T5 is caught by T-SNAP-SCHEMA.

### Low: GUI-hold coverage: MET in code, untested

- `_held_controls` now checks `TouchScreenButton` and fails closed past 4096 nodes. Toggle buttons are
  excluded, and `SNAPSHOTS.md` says so.
- Neither change is tested: T8 (the `TouchScreenButton` clause removed) and T9 (fail-closed removed) both
  pass T-SNAP-GUI. The reference game has no `TouchScreenButton`. The resolution table lists no test
  for them.

## Nothing broken

All the earlier fixes still hold:
- `p1`: contact checkpoints exact (first difference −1 at all four, in a new session and in place);
- `p12`: no phantom pickup;
- `p20`, `p21`: a held DASH button is refused; held actions and keys stay exact;
- `p22`: level 3 is refused in 57 ms and the session goes on;
- `p16`: the size bounds are enforced in 3–17 ms with the reason;
- `p26`: clock controls are refused during a load.

## Mutations

Each mutation was reverted with `git checkout`, and the tree was clean afterwards. No probe ran while a
mutation was applied. Load during the batch was 1.6–5.1.

| Result | Mutations |
|---|---|
| **Caught (6)** | R9, R13, T1, T2, T4, T5 |
| **Not caught (2)** | T8, T9 (no test exists; low) |

SHA-256 of the report file: `6fd2b34e066db81b4e273086945f443b581879ca802d500c3f85f071977ced92` (archive `~/Workspace/gamo-studio-artifacts/step12/delta3/DELTA3.md`).

## Appended: the delta re-check 4 report (unedited)

# Fourth delta re-check — GAMO Studio Step 12 (#208) at `447c747c`

**Verdict: MET AFTER LISTED NON-BLOCKING CORRECTIONS.**

All of my delta-3 findings are met:

| Delta-3 finding | Fixed in | Status |
|---|---|---|
| NEW-10, the deadline edge | `ca6b03d5` | **MET** |
| A lock held by a reused live pid | `7d755912` | **MET** |
| The refusal message after the move to `.bak` | `7d755912` | **MET** |
| GUI-hold coverage untested | `7d755912` | **MET** |

Nothing regressed: the suites pass and every earlier probe still holds. The three items left at the end
are low severity, and none affects the reference game's checkpoints.

## How I checked

- Reviewer: the agent context that wrote `REVIEW.md` and `DELTA.md` through `DELTA3.md`.
- Worktree: `/home/merti/Workspace/gamo-studio-review/step12-delta4/wt`, detached at `447c747c`. Its
  `node_modules` was a symlink to `~/Workspace/gamo-studio-wt/gamo-studio/node_modules`. The worktree is
  removed.
- `GAMO_STUDIO_HOME` and `GAMO_STUDIO_TEST_TMP` were under the same folder.
- I made no direct Godot calls. Godot ran only inside the suites' and the probes' Studio sessions, which
  have private homes.
- The `DELTA3.md` appended in `REVIEW_STEP12.md` is byte-identical to mine, with its SHA-256 line
  (`6fd2b34e…`) after it.

## Suites

Each suite started with at least 4000 MB available; swap was full beforehand (8191 MB).

| Suite | Result | Load (1 min) | Available at start |
|---|---|---|---|
| `npm test` | 170/170 | 2.2 → 4.7 | 10.8 GB |
| `snapshot12` | 23/23 | 4.7 → 3.1 | 10.2 GB |
| `replay13` | 13/13 | 3.1 → 3.6 | 11.6 GB |

There were no timing failures, so nothing needed a rerun alone.

## NEW-10: the deadline probe, re-run (`p31`)

The probe queues a load behind a paced advance in engine-fixed-step mode at 1x, timed to release the load
at a chosen moment before or after its 60 s deadline. Load was 2.3–3.8.

| Load released at (after it was sent) | Answer | Warning | Applied? |
|---|---|---|---|
| 59.90 s | ok, 59,975 ms | — | yes |
| 59.95 s | ok, 60,026 ms | "reached its 60000 ms timeout inside … a checkpoint transaction … real result" | yes |
| 59.97 s | ok, 60,040 ms | same | yes |
| 59.98 s | ok, 60,057 ms | same | yes |
| 59.99 s | ok, 60,060 ms | same | yes |
| 60.00 s | `E_TIMEOUT`, 60,004 ms | — | **no** |
| 60.02 s | `E_TIMEOUT`, 60,004 ms | — | **no** |
| 60.10 s | `E_TIMEOUT`, 60,007 ms | — | **no** |

The answer now always matches what happened. It is ok when the load ran, and `E_TIMEOUT` only when the
load never started. At `a33f064e`, the 59.97 s and 60.00 s cases answered `E_TIMEOUT` and were applied.

This matches `SNAPSHOTS.md` §6: "`E_TIMEOUT` without `applied: "unknown"` means nothing was applied,
then or later".

`p28` (a load queued behind a 4-million-tick advance) still answers `E_TIMEOUT` at 60 s and is never
applied: the session stays at tick 4,000,010.

## The lows

**A lock held by a reused live pid: MET.** Probe `p30b` plants locks that name pid 1, which is always
alive.

| Lock planted | Result |
|---|---|
| New format, with a different start time (a reused pid) | broken; the write succeeds in 3 ms |
| New format, with pid 1's real start time (13), so the writer really is alive | waited for, then `E_REVISION` after 2.05 s |
| Old format, with no start time | waited for, then `E_REVISION` (stated: a lock from before start times were recorded has none) |

The stale-lock race probes still lose nothing:

| Probe | Trials | Lost writes | Leaked locks | Refusals |
|---|---|---|---|---|
| `p17b` | 200 | 0 | — | 4 |
| `p29` (writers stay alive after writing) | 100 | 0 | 0 | 4 |

**The refusal message after the move to `.bak`: MET.** T-SNAP-LOCK-MESSAGE covers it, and mutation U4
(the old message restored) is caught.

**GUI-hold coverage: MET.** T-SNAP-GUI-HELD drives a real `TouchScreenButton`, a push button and a
pressed toggle in headless Godot, plus a 5000-node tree. Mutations U5 (the `TouchScreenButton` clause
removed) and U6 (fail-closed removed) are both caught.

## Nothing regressed

Probes re-run on `447c747c` (load 2.5–3.7):

| Probe | Checks | Result |
|---|---|---|
| `p1` | contact checkpoints | first difference −1 at all four, in a new session and in place |
| `p12` | phantom pickup | none; the hashes match |
| `p20`, `p21` | held DASH button; held action and key | the button is refused; action and key are exact |
| `p22` | a queued action without a name; level 3 | `E_SCHEMA`; level 3 refused in 58 ms and the session goes on |
| `p16` | size bounds | enforced, with the reason |
| `p26` | clock controls during a load | refused |
| `p23` | an unsorted queue | exact |
| `p13` | short floats | `notice_alpha` 0.8 |
| `p5` | a step racing a load | the step's ticks stand |

## Mutations

Each was reverted with `git checkout`, and the tree was clean afterwards. Load during the run was about 3.

| Mutation | Test | Caught? |
|---|---|---|
| U1, no critical entry in `exclusive` | T-SNAP-DEADLINE-EDGE | yes |
| U2, no critical wait in the registry | T-SNAP-DEADLINE-EDGE | yes |
| U3, no start-time check | T-SNAP-REUSED-PID | yes |
| U4, the old refusal message | T-SNAP-LOCK-MESSAGE | yes |
| U5, `TouchScreenButton` clause removed | T-SNAP-GUI-HELD | yes |
| U6, fail-closed removed | T-SNAP-GUI-HELD | yes |
| U7, `exclusive` accepts a signal without `ctx.critical` | — | **no** |

U7 is a guard for future call sites; every current call site passes `ctx.critical`.

## Listed non-blocking corrections (all low)

1. **A cancel ignores the critical section.** In `registry.mjs:220-225`, a cancel arriving while a
   transaction is in its critical section waits 5 s; if the handler has not finished, the answer is
   `E_CANCELLED` while the transaction goes on. This affects the cancellable commands: `snapshot.restore`
   and the two cancellable replay commands (`replay.play`, `replay.seek`). With a normal apply (about
   100 ms) the result comes back in time; only a slow or stuck runner exposes it. Fix: honour
   `critical.size` on the cancel path as on the timeout path.
2. **The `exclusive` fail-closed guard is untested.** Add a unit test that calls `exclusive` with a
   signal and no `critical`.
3. **The held-control scan only walks `current_scene`.** A HUD in an autoload, or under the root next to
   the scene, is not checked. This does not affect the reference game. Say so in `SNAPSHOTS.md`, or walk
   the root's children.

MET AFTER LISTED NON-BLOCKING CORRECTIONS

SHA-256 of the report file: `8fd9566d48a69ee7ec5556d8d536983b0caa305c8cbc1617c32f4ee75cd415d9` (archive `~/Workspace/gamo-studio-artifacts/step12/delta4/DELTA4.md`).
