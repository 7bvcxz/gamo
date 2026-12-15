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

---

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
