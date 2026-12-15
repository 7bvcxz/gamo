# Step 13 — independent review and resolution

A fresh agent context reviewed Step 13 (`aa528c81`) from its own clean worktree (unit 128/128, replay13
8/8, load about 2), with probes and mutations. Archive (39 files, verified 39/39):
`~/Workspace/gamo-studio-artifacts/step13/review/`. Verdict: **not met** — the tested route replayed
equal, but a replay from a checkpoint applied every input pending at the checkpoint twice (B1), a tick
the scheduler took back was recorded in the wrong order (H1), privileged edits played without the
fixture permission (H2), gestures inside a hold were lost (H3), and reusing a name broke the earlier
replay (H4). The report is appended unedited.

## Resolution

Runs: `~/Workspace/gamo-studio-artifacts/step13/fix13_run*.log`; mutations: `step13/mutations_fix13.txt`.

| Finding | Fix | Test |
|---|---|---|
| **B1** inputs pending at a checkpoint start were applied twice (restored with the checkpoint, scheduled again from the recording) | the recorder notes the inputs queued when a checkpoint start is taken and never records them (the checkpoint carries them; `header.pending_at_start` counts them); a fresh start records them | `T-RPL-CHECKPOINT` (a `mark` pending at 150: once in the recording run, once in the play, once after a rewind; logs equal) |
| **H1** the recorder logged the re-application order after an un-commit | the recording is the input schedule: every input once (by its seq), never taken back, read in tick and seq order; playing the schedule re-creates the take-back deterministically | `T-RPL-UNCOMMIT` (a `mark` at a focus-out tick; a `mark` at the first tick of level 2) |
| **H2** fixture edits played without the permission (from a checkpoint; inside a replay typed normal) | every replay with a fixture entry starts a fixture session, which the gateway refuses to a caller without the permission (both starts now go through the same path); a normal replay with a fixture entry is refused as a document; the runner refuses fixture entries outside a fixture session | `T-RPL-FIXTURE` (both routes refused, the runner's own refusal) |
| **H3** key, mouse and touch inputs inside a hold were lost | gestures wait through a hold as actions do; they are delivered with the pause lifted (a paused Control dropped them); a taken-back mouse or touch press is released far from every control (the button sees a cancelled press, not a click) and a key into the paused input map — the first fix (no release at all) left the button pressed and the re-applied press made no edge, found by the banner-tick test | `T-RPL-INPUT-HOLD` (focus tick, banner tick: action, key, mouse, touch dash once each, at the tick), `T-RPL-UI` |
| **H4** a second recording of a name overwrote the first one's start checkpoint before being refused | a name is claimed at `record.start` (refused unless `overwrite`); each start checkpoint has a name of its own; play and list verify its SHA-256 | `T-RPL-NAMES` |
| M1 a declared sub-path excused its whole field; missing values passed; the profile was today's manifest's | each field is also hashed with its declared paths taken out and that must be equal; declared values must be present in both; the profile and `compare` are stored in the header and used at play | unit `T-RPL-TOLERANCE` |
| M2 fixture entries with their own tick replayed at the wrong tick | replayed with the arguments `control.seed` got (`at` → `tick`) | `T-RPL-FIXTURE` (`skip_tick` at 40 sent at 10) |
| M3 the header held only version strings for the SDK and adapter | `sdk_sha256`, `adapter_manifest_sha256`, `adapter_script_sha256` stored and compared | unit `T-RPL-CONFIG` |
| M4 events read once from a 256-event ring at the end; filtered by the runner tick; counted from the session start | drained by the runner every tick from the seq the recording began at; lost counted from there | `T-RPL-EVENTS` (300 marks, 0 lost, logs equal) |
| M5 `equal: true` with different logs | `equal` needs state, logs (inputs and events), build and end tick; `state_equal` and `log_equal` reported apart | unit `T-RPL-EQUALITY` |
| M6 recording pages over the wire limit | pages bounded in bytes | (runner) |
| M7 ten mutations passed the suite | the checkpoint rewind path, `every`, adapter and SDK differences, the header check on read, unusable status, realtime refusals and `until_tick` are now exercised | `T-RPL-CHECKPOINT`, `T-RPL-EVENTS`, `T-RPL-NAMES`, unit tests |
| L1 `input_levels` called focus a gesture; `mode` always engine-fixed-step | `environment` level; the mode the recording was made in | (header schema) |
| L2 any `type` accepted on read | normal or fixture, body checked | unit `T-RPL-STORE` |
| L3 seek to the start unchecked; past the end ran on | the start tick is checked against the play's start; past the end is refused | `T-RPL-CHECKPOINT` |
| L4 a play kept a live session by default | stopped by default; kept with `keep_session` or `until_tick` | (all plays) |
| L5 inputs recorded after `stopped: limit` | nothing is recorded after the limit; `end_tick` is the limit's | (runner) |
| L6 a switch to realtime during a recording was accepted | refused (`E_SESSION`) | `T-RPL-EVENTS` |
| L7 divergence inputs listed by addressed tick | by the tick they were applied at | unit `T-RPL-COMPARE` |
| L8 tests depended on T-RPL-EQUAL | each test records what it needs | (suite) |
| L9 UI semantics untested | a click beside the button and on a disabled button do not dash; on the enabled button it does | `T-RPL-UI` |

## Delta re-check 2 (same reviewer, at `9e93e97d`)

Report: `~/Workspace/gamo-studio-artifacts/step13/delta2/DELTA.md` (33 files, `SHA256SUMS` verified 33/33).
Every original finding was met except M7 (partial). But the H3 correction broke something (**N1, high**:
a tap could no longer end a hold). Residuals present before the corrections: R1, R2, and the six surviving
mutations of M7 (R3), plus lows. Verdict: **not met**.

Runs: `step13/fix13c_run1.log` (52/55; the 3 were the new tests, fixed in runs 2–4),
`step13/fix13c_run2.log`, `run3.log`, `run4.log` (replay13r 5/5). Mutations:
`~/Workspace/gamo-studio-artifacts/mutations_review_corrections.txt` (the `13 …` lines).

| Finding | Fix | Test |
|---|---|---|
| **N1 (high)** a click or tap could no longer end a hold | the adapter says which gestures end the current hold (`gesture_ends_hold`); those are delivered inside the hold, where the game consumes them; every other gesture still waits through it (H3 kept). The reference's level banner ends on a press on the banner (tap to continue), and the banner records `ended_by` | `T-RPL-R-TAP`: the tap ends the banner at the tick it began, within 1 ms (it ran 750 ms without), and no dash; a click on DASH during the banner still waits and dashes; a recorded tap plays back equal |
| **R1** `record.start` on a running clock put the checkpoint and the recording at different ticks | a running clock is paused, and both are taken holding the session's queue, at one tick; the answer's `start_tick` is that tick | `T-RPL-R-START` (20x: one tick, the play equal) |
| **R2** a control seeded before the start was not in the recording; a seek re-applied fixture entries for any caller | a recording is refused while fixture controls are active (`control.active`); a seek of a fixture replay needs the fixture permission | `T-RPL-R-FIXTURE` |
| **R3 / M7** six mutations survived | each now has a test: the header check on read and the version strings (unit `T-RPL-M7`); `until_tick` (the play is compared up to it, `compared: 30`, and the kept session plays on, as a forward seek does); `events_lost` (two bursts of 151 events in one tick overflow the 256-event ring: the loss is counted and stored); `pending_at_start` (two taps queued = 4 inputs, stored, and the play is equal); a fresh-start seek leaves no extra session running | `T-RPL-R-M7` and unit `T-RPL-M7` |
| low: an un-committed tick's press reaches the game twice; REPLAY.md said a "cancelling release" | the sentence corrected: event-driven code counts both presses; polling code sees one edge on the tick that runs. This is a fidelity limit, stated in REPLAY.md, not fixed | (REPLAY.md §2) |
| low: two sessions could start the same new name | the claim is a lock file naming the recording session; a live owner refuses, a dead one is taken over | `T-RPL-R-NAMES` |
| low: old start checkpoints never removed | an overwritten replay's start checkpoint (and its backup) is removed | `T-RPL-R-NAMES` |

## Delta re-check 3 (at `a33f064e`)

Report: `~/Workspace/gamo-studio-artifacts/step13/delta3/DELTA3.md`. Suites: unit 156/156, `replay13` +
`replay13r` 18/18 in one run (813 s, load 2.1–6.3). The reviewer notes that the earlier "replay13r 5/5"
added up several runs rather than coming from one. Verdict: **not met**.

| Finding | Status |
|---|---|
| N1 tap-to-continue | **met**: action, key, mouse and touch agree at ticks 40 and 338; H3 equivalence is unchanged |
| R1 20x start | **met** |
| R2 fixture replays | **partly**: `control.active` lists only the adapter's controls. Runner-held controls (`skip_tick`, `hold`, `barrier`) set before `record.start` let a recording through labelled `normal` (D2) — **open** (medium) |
| M7 mutations | **met**: 6/6, each in its own worktree |
| D1 a session stopped mid-recording keeps its name locked for the gateway's life; a refused `record.start` leaves its claim file | **open** (medium) |
| L1 the banner-ending tap still reaches `_unhandled_input` (a touch twice) | **open** (low) |
| The double press at a taken-back tick | accepted as a stated limit; now in `RISKS.md` (R-44, owner Step 19) |

Paused here at the owner's request (2026-12-15).

### Delta-3 resolution (resumed 2026-12-15)

| Finding | Fix | Test |
|---|---|---|
| **D1** a session stopped mid-recording kept its name locked | The claim's owner holds it only while it is a running session that is recording | T-RPL-R-NAMES (a stopped recorder's name is taken by the next) |
| D1 low: a refused `record.start` left its claim | The claim is released, if still ours, on every refusal after it: `clock.state` and `clock.pause` included | T-RPL-R-CLAIM-REFUSED (at the level-2 scene change on a 1x clock: refused 3 of 3, `reattaching`; no claim left) |
| **D2** runner-held controls missing from `control.active` | The runner keeps the controls it handles itself (`skip_tick`, `hold`, `barrier`, test hooks) and lists them with the adapter's. Planted ones stay listed. | T-RPL-R-RUNNER-CONTROLS (each refused for recording, carried by a checkpoint, allowed when off) |
| **L1** the banner tap reached `_unhandled_input` | The banner swallows the rest of the tap's gesture until the frame after its release (≤ 2 s). The reference counts pointer presses reaching `_unhandled_input` (`wall.unhandled_pointer_presses`, unhashed). | T-RPL-R-TAP (touch and mouse: 0; a later tap on nothing: ≥ 1) |
| The double press at a held tick | Stated: RISKS R-44 | — |

Each fix was removed in turn and its test failed: 4 of 4 (`step13/mutations_delta3.txt`). Runs: `step13/fix13d_run1-2.log`.

## Delta re-check 4 (at `447c747c`)

Report: `~/Workspace/gamo-studio-artifacts/step13/delta4/DELTA4.md`.
- **Met:** D1, D2, the double press (R-44) and R1.
- **L1:** met for its own aim, but the fix broke other things (N2 and N3, medium).
- **New:** N4 (low).
- **Verdict:** **not met**.

| Finding | Correction (`4b78f479`) | Test |
|---|---|---|
| **N2** the banner swallowed every pointer on the screen (a second finger on DASH lost) | The banner keeps only its own tap's pointer key (and the twin Godot emulates from it) | T-RPL-R-TAP-POINTERS (a banner tap and a DASH touch at the same tick: 1 dash; a finger resting on the banner while another taps DASH: 1 dash) |
| **N3** the swallow window ended by wall time, so the game depended on the replay's speed | Each key ends at its own release, with no clock involved. `banner.gd:_input` is declared an input rule | T-RPL-R-TAP-POINTERS (recorded at 1x, played stepped: equal) |
| N4 two simultaneous `record.start` on one name both started | A claim's owner is live while its `record.start` is in progress | — |

## Delta re-check 5 (same reviewer, at `5f663dd3`) — MET

Report: `~/Workspace/gamo-studio-artifacts/step13/delta5/DELTA5.md`. Verdict: **met**.
- **Fixed:** N2, N3 and N4.
- **No regression from the fixture-session and taint changes:**
  - D2 still refuses runner controls seeded before the start;
  - a fixture recording is typed `fixture` and needs `--allow fixture` to play;
  - `control.seed` is refused in an ordinary session.
- **Suites, in one run:** unit 177/177; `replay13` + `replay13r` 21/21 (913 s, load 1.8–2.8).
- **The reviewer's note:** a banner `press` sent without a release keeps that finger swallowed until it is released, as a real finger would be. Callers sending `press` also send `release`.

## Appended: the reviewer's report (unedited)

# Independent review: GAMO Studio Step 13 (#209), deterministic replay, input recording and divergence diagnostics

- Commit under review: `aa528c81` (origin/main), in a clean worktree at
  `/home/merti/Workspace/gamo-studio-review/step13/wt` (removed after the review).
- Reviewer: a separate agent context. It did not design this work.
- Date: 2026-12-15.
- Home and test tmp: `/home/merti/Workspace/gamo-studio-review/step13/{home,tmp}`. Both were deleted after the review,
  because they held 445 MB of runs, replays and the 88 MB limit replay. The logs keep every result.
- Probes are in `probes/`, logs in `logs/`, and the mutation tool in `mut/`. Every file has a hash in `SHA256SUMS`.

## Verdict: **not met**

The designed route replays equal, and so do the long, level-2, bullet and menu routes. The 1x/10x/20x, headless,
rendered and seek results all hold for them.

Three things still fail:
- **Mid-run recordings.** A recording made from a checkpoint while any input is in flight does not replay: every pending input is
  applied twice (B1).
- **An un-committed tick.** When the scheduler un-commits a tick, the recorder rewrites the input order. The replay then
  diverges, and the report shows *identical* input logs, so it cannot explain the divergence (H1).
- **The fixture guard.** It can be bypassed in two ways (H2).

Two further problems:
- Keyboard, mouse and touch stop being equivalent to the CLI action whenever the input's tick falls in a hold (H3).
- A refused second recording under an existing name destroys the first replay (H4).

The tolerance profile accepts differences it was never declared for (M1).

Ten mutations survive the whole designer suite (M7).

## Findings

### BLOCKER

**B1. A replay from a checkpoint applies every input that was pending at the checkpoint twice.**

- **Cause.**
  - `snapshot.apply` restores the checkpoint's queue (`runner.gd:542`, `run.pending_inputs`).
  - Those same inputs are applied during the recording, so the recorder logs them too (`runner.gd:1087-1092`).
  - `replay.play` then schedules every recorded entry on top of the restored queue (`replay/commands.mjs:124`). The
    checkpoint seek does the same at `:163`.
  - `replay.rec.start` even returns `pending_inputs` (`runner.gd:1451`), but the gateway discards it (`commands.mjs:70`).
- **Evidence** (`logs/p1.log`, section `pending`):
  - Setup: an `M` key tap scheduled for tick 150, then `record.start` at tick 100, then advance to 200.
  - The play reports `equal:false` at tick 150, fields `["event_count","marks"]`.
  - The game logs a `mark` event with `marks:2`: the press was received twice.
- **Why the test passes.** With idempotent inputs the play claims `equal:true` while `first_input_difference` is not null:
  - `fixperm`: a duplicated `move_up` release at tick 75.
  - `logs/p4.log`: `ckpt play to 130 … input:true`.
  - T-RPL-CHECKPOINT passes only because its duplicated move presses and releases are idempotent. It never checks
    the input log.
- **Step 12 dependency.** None. The Step 12 corrections (scene rebuild, save files, event-cursor timeline) leave the restored
  pending queue as it is, so Step 13 needs its own fix.
- **Fix.** Pick one:
  - (a) At `record.start`, note the seqs pending in the checkpoint and do not record those entries when they are applied.
  - (b) Store them as `body.pending_at_start`, and have play and seek clear the restored queue before scheduling.

  Then:
  - assert `first_input_difference === null` in T-RPL-CHECKPOINT;
  - add a test with a pending event-driven input (`mark`).

### HIGH

**H1. The recorder logs inputs "as applied after un-commit", not as the game received them. A normal recording then
does not replay, and the report shows no input difference.**

- **Cause.** `_uncommit` drops every action, key, mouse or touch entry of the un-committed tick from `_rec.inputs`
  (`runner.gd:765-767`). Those entries are re-logged when they are re-applied, which happens after env and held entries,
  so the stored order is no longer the scheduled order.
- **Minimal reproduction** (`logs/p3b.log`, `minimal mark_focus`):
  - Inputs: `input.send mark` at tick 20, then `env.send focus false frames 3` at 20, then `focus true` at 20.
  - What the game received:
    - `mark` (`marks:1`, via `_unhandled_input`);
    - focus-out, then the un-commit;
    - focus-in;
    - `mark` again (`marks:2`).
  - What the replay stores: focus false, focus true, mark.
  - The play reports `equal:false` at tick 20, `["event_count","marks"]`, with **`first_input_difference: null`**.
  - The same happens with the `M` key in place of the action.
  - The `sametick` probe (`logs/p3.log`) shows the same thing with mouse, touch, key and action at one tick.
- **A second symptom of the same mechanism** (`u-mark`): one `mark` tap at tick 338, the first tick of level 2. The game
  counts it twice (two `mark` events, `marks:2`), but the log holds one press. Here the play happens to be equal,
  because it double-counts too.
- **Root cause, shared with Step 07.** The inverse event cannot undo an effect that an event callback already produced.
- **What is wrong in Step 13.**
  - REPLAY.md §1 says "so the log is what the game received". That is false.
  - The recorder erases the evidence.
- **Fix.** Record entries in schedule order (tick, seq) and let the deterministic scheduler re-create the un-commit. Or log
  the retracted delivery explicitly. Then add T-RPL tests for an input at a focus tick and at the first tick after a scene
  change.

**H2. The fixture guard is bypassable: privileged edits play under the default ceiling.**

- **Route (a): a fixture replay from a checkpoint** (`logs/p1.log`, `fixperm`).
  - Recorded with `--allow fixture`: `control.seed cooldown` plus two dashes 5 ticks apart.
  - Played with the default ceiling, it reports `equal:true`.
  - The same replay with its fixture entry removed diverges at tick 76 (the second dash is missing). So the edit *was*
    applied without the permission.
  - Why: the fresh path needs `fixture_env` (`commands.mjs:114`). The checkpoint path calls `snapshot.restore` with no
    permission check (`:116`).
- **Route (b): a `normal` replay carrying a `fixture` entry** (`smuggle`).
  - The replay's checksum was recomputed after the edit, as T-RPL tests do with `rewrite()`.
  - It plays under the default ceiling, and the cooldown bypass takes effect (`dash`, `dashes:2` at tick 15).
  - `replay.list` shows it as `normal`.
  - Why:
    - `readReplay` never checks type against content (`replays.mjs:32-41`).
    - `_apply_inputs` applies `fixture` entries unconditionally (`runner.gd:1082-1083`).
    - The play's recorder never sets `fixture` for them.
- **Impact.** This breaks the issue's mandatory "no hidden approvals bypass" and REPLAY.md §1 ("needs the fixture permission
  to play").
- **Fix.**
  - `replay.play` and `replay.seek` refuse with E_PERMISSION if the type is `fixture` *or* any entry has kind `fixture`,
    unless the ceiling includes `fixture`, for every kind of start.
  - `readReplay` refuses a `normal` replay that has fixture entries (E_SCHEMA).
  - The runner's `replay.inputs` refuses fixture entries in a session that is not a fixture session.

**H3. Keyboard, mouse and touch are not equivalent to the CLI action when the input's tick falls in a hold.**

- **Cause.** While held, `_apply_inputs` defers only `action` entries (`runner.gd:1056`). Key, mouse and touch entries are
  parsed into a paused tree, and their edge or event callback is lost.
- **Evidence** (`logs/p2.log`):

  | Situation | Action result | Gesture result |
  |---|---|---|
  | Tick 338, first tick of level 2 (banner hold) | `dash` action: dashes 1 | `Space` key: dashes 0 |
  | Tick 338, first tick of level 2 (banner hold) | `mark` action: marks 2 (H1) | `M` key: marks 1 |
  | Tick 40, focus tick | `mark` action: 1, `dash` action: 1 | `M`: 0, `Space`: 0, touch on DASH: 0 |
  | Tick 40 without focus (control) | `mark` action: 1 | `M`: 1 |

- **Test gap.** T-RPL-INPUT-EQUIV tests only tick 60, which has no hold.
- **Fix.** Defer gesture kinds like actions, unless they are declared hold-ending. Add equivalence cases at the banner tick and at the focus tick.

**H4. Reusing a replay name destroys the existing replay, and the damage is not detected.**

- **Cause.**
  - `record.start` from a checkpoint writes `<name>-start` with `overwrite:true` (`commands.mjs:66`), before `record.stop` refuses an existing name with E_REVISION.
  - `replay.play` restores the start checkpoint by name and never compares it with `header.start.snapshot_sha256`.
- **Evidence** (`samename`):
  - Replay `dup` (start at tick 60) played equal.
  - A second session recorded `dup` from tick 120. Its `record.stop` was refused with E_REVISION.
  - After that, `replay.play dup` fails with `E_TICK_PAST … inputs are applied up to 120`, and `replay.list` still says `status: ok`.
- **Fix.**
  - Refuse at `record.start` when the name exists and overwrite is not requested.
  - Write the start checkpoint under a temporary or content-addressed name and promote it at `stop`.
  - Verify `snapshot_sha256` in `play` and `list`.

### MEDIUM

**M1. The tolerance profile is not sound.**

- **A declared sub-path excuses its whole top-level field** (`replays.mjs:69`).
  - With `{player.x: 1000}` declared, differences in `player.vx`, `dash_left` and `cooldown` are accepted.
  - `logs/p6.log`: `replay.compare tola tolb` gives `equal:true, within:30`, for dashes one tick apart.
  - The unit probe `logs/p_compare.log` (`tolerance_masks_undeclared_subfield`) shows the same.
- **A declared path whose value was not recorded, or is null, passes with any difference** (`replays.mjs:70`, undefined ===
  undefined; `p_compare.log`). This covers a profile passed to `replay.compare` but not declared when recording (`event_count`
  in `p6`).
- **The profile is not in the header.**
  - `replay.play` applies the *current* manifest's `tolerance` (`commands.mjs:132`).
  - It ignores `replay.compare: "exact"`. In `p6` a probe declared `compare: exact` plus a profile: the profile's values
    were still recorded (`values: {player.x: …}` in every row), and `:132` applies `tolerance` without reading `compare`.
- **The unit test is weaker than its claim.** T-RPL-TOLERANCE says "nothing else" but never varies an undeclared sub-path.
- **Fix.**
  - Sub-hash each field with its declared paths removed, and require that remainder to be equal.
  - Require values to be present in both runs.
  - Store the profile in the header.
  - Honour `compare`.

**M2. Fixture entries with their own tick replay at the wrong tick.**

- **Cause.** `_seed` stores the requested tick as `at` (`runner.gd:1870`), but `_seed_apply` reads `tick`
  (`runner.gd:1882`, and the same for `time_scale`). The entry's `tick` is the tick it was queued at.
- **Evidence** (`skiptick`): `skip_tick` at 40, sent at 10, gives a fixture replay that diverges at tick 11 on `tick`.
- **Fix.** Replay with `{...e, tick: e.at}`, and add a test.

**M3. Provenance does not cover the tooling content.**

- **What the header stores.** The version strings `sdk` and `adapter` (`commands.mjs:40-41`). The SDK content hash and
  `adapter_manifest_sha256` exist only inside `identity_sha256`, which `configDifferences` does not compare. The adapter
  script is not hashed at all.
- **Evidence** (`logs/p9.log`):
  - Changes made: a comment added to `runner.gd`, and the adapter changed to project `marks*0`, with versions unchanged.
  - Playing `u-mark` reports `config: []` and blames the game (`first: tick 338, ["marks"]`).
- **Fix.**
  - Store `sdk_sha256`, `adapter_manifest_sha256` and an adapter-script hash in the header (and in the schema), and compare them.
  - Store `start.seed` where one exists.

**M4. Events are incomplete for long runs and filtered on the wrong clock.**

- **Pulled only at the end.** Events are taken from the game's 256-entry ring at `record.stop` (`commands.mjs:86`).
  - `long`: 5,600 ticks kept 256 of 771 events (`events_lost:515`, the first kept at game tick 3938).
  - No first event difference can be found in the lost two-thirds.
  - REPLAY.md §5 says events are lost "before the recording read them". In practice the recording reads them only once, at the end.
- **Filtered by runner tick.** The filter `e.tick > start_tick` (`commands.mjs:36`) compares game-tick stamps with the runner tick.
  - `evstart`: a `mark` at the first recorded tick (game tick 100, runner start 100) is missing from the replay's events.
- **Counted from the start of the session.** `events_lost` counts from `seq 0`, including drops before the recording began.
- **Fix.** Take an event-seq cursor at `record.start` and drain incrementally (subscribe, or per page while recording).

**M5. `equal: true` while the logs differ.**

- `equal` is computed only from tick hashes and config (`replays.mjs:84`).
- Cases that still report `equal:true` (`p_compare.log`):
  - `replay.compare` of a 5-tick prefix against the 10-tick replay;
  - an extra input with no state effect;
  - B1's duplicated inputs.

  In each case `first_input_difference` or `first_event_difference` is set.
- **Fix.** Report `state_equal` and `log_equal` separately (or make `equal` require both), and treat different end ticks as a difference.

**M6. `replay.rec.get` pages by 2,000 rows, not by bytes.**

- A 2,000-row page for the reference with a 6-path profile is 1,076,997 bytes (`logs/p7.log`, `wide`).
- That is over the 1 MiB line limit (`wire.mjs:12`) and over the "every answer < 900,000 bytes" invariant (`runner.gd:133`).
- It got through only because `LineReader` checks the limit just on newline-less buffers. A wider game, or a larger profile, will fail `record.stop` again and again.
- **Fix.** Byte-bounded pages.

**M7. The designer's tests do not guard much of what was built.**

- All ten mutations below pass the whole designer suite: unit 4/4 and integration 8/8, in a combined run
  (`logs/mut_combined.log`). The leak mutant was rerun alone with EQUAL and SEEK, 2/2 (`logs/mut_combined2.log`).
- The control `tolerance_values_ignored` is caught (`logs/mut_control.log`).
- Applied by `mut/apply.py` and reverted afterwards.

| Mutation | What it shows |
|---|---|
| `seek_ckpt_branch_throws` | **the checkpoint rewind path is never executed by any test** (a `throw` at its entry) |
| `uncommit_filter_removed` | recorder take-back is untested (cf. H1) |
| `every_ignored` | `every` > 1 is untested |
| `config_ignores_adapter_sdk` | adapter and SDK config differences are untested |
| `read_skips_header_check` | the header schema on read is untested |
| `list_hides_unusable` | the `unusable` status in `replay.list` is untested |
| `seek_fresh_leaks_old_session` | extra live session per rewind; session handling is untested |
| `events_lost_zero` | `events_lost` is untested |
| `rec_start_allows_realtime` | the realtime refusal is untested |
| `play_ignores_until_inputs_filter` | the `until_tick` input filter is untested |

### LOW

- **L1. Header fields that misdescribe the recording.**
  - `input_levels` labels focus as `gesture`, and the schema has no `env` level (`commands.mjs:48`).
  - `header.mode` is always `engine-fixed-step`, even for step recordings (`:46`).
  - `start.seed` is never written.
- **L2. Weak validation on read.** `readReplay` accepts any `type`: a replay typed `banana` is listed as `ok`
  (`p_compare.log`). The body is not validated.
- **L3. Seek gaps.**
  - A seek to tick 0 or to the checkpoint start is not verified (`matches_recording: null`).
  - A seek past the end runs on silently.
  - "Before the start" returns `E_SCHEMA` (`logs/p4.log`).
- **L4. Sessions kept by default.** `replay.play` keeps a live Godot session per play: three default plays left three
  live sessions (`logs/p10.log`). On a shared host the default should be to stop, or the session should have a TTL.
- **L5. What happens after `stopped: limit`.**
  - Inputs are still recorded: a dash at 200,050 is in the replay, hashes end at 200,000, and `end_tick` is 200,100 (`logs/p8.log`).
  - `replay.list` parses and checksums every replay in full: 1.8 s for one 88 MB file.
- **L6. Recording across a switch to realtime.** `rec.start` refuses realtime, but a switch to realtime during a recording
  is accepted silently and recorded (`modes`; it replayed equal here).
- **L7. Divergence report uses the addressed tick.** `first_divergence.recorded_inputs`/`played_inputs` select by `e.tick`,
  not `applied_tick` (`replays.mjs:79`), so a delayed input is listed at the wrong tick.
- **L8. Tests depend on each other.** The integration tests need T-RPL-EQUAL's `route.replay.json`. Run alone, DIVERGE,
  SEEK and PROVENANCE fail with ENOENT, as the designer's own mutations log shows.
- **L9. Untested UI semantics.** A click that misses the button, or one on a covered or disabled button, is not covered; the reference has no such state.

## What holds (checked)

**Test suites**
- `npm test`: unit 128/128 (`logs/unit.log`).
- `replay13`: 8/8 in 157 s, load average about 2.0 (`logs/integ1.log`).

**Speeds and runtimes**
- The 360-tick route is equal with no input or event difference in five plays:
  - step mode;
  - 1x (effective 0.88x);
  - 10x (effective 4.42x);
  - 20x headless (effective 5.69x);
  - 20x rendered (effective 5.62x).
- 3,000 ticks play equal at an effective 19.99x.

**Other routes**
- A 5,600-tick run with 690 fires (bullets) and 11 menu toggles is equal at 20x (17.2x).
- A level-2 checkpoint recording with bullets, menu, dash and moves (all inputs after the start) is equal:
  - in step mode, headless;
  - at 20x rendered (16.6x).
- A recording with speed changes and an 11,572-tick free-running stretch, including a realtime switch, is equal in step mode.
- A checkpoint replay starting just before a coin pickup (tick 161) is equal.
  - At 162, Step 12 refuses the checkpoint ("player touches Coin1"). That is a refusal, not a phantom pickup.

**Seek and rewind** (`logs/p4.log`, `logs/p5.log`)
- On a tick-0 replay, ten seeks (forward, back, repeated, start, end, past the end) all `matches_recording: true` where a
  recording exists.
- Exactly one live session remains afterwards, and a seek on the replaced session is refused.
- On a checkpoint replay, rewinding restores the hash. The rendered frame at tick 130 after the rewind is byte-identical
  to the one from the first pass (`060e2f7c…`), and repeated seeks match.
- A play at a speed stops at `until_tick`.

**Gestures**
- Stretch mapping holds at 1280x720, at 700x500 (letterboxed, rendered) and at 640x360, for both mouse and touch (`logs/p2v.log`).
- Held key and held touch produce the same state as held actions.
- `hold_ms` 500 converts to 30 ticks.

**Store**
- Checksum tampering is refused.
- Names that would traverse are refused.
- The 200,000-tick limit stops hashing and reports `stopped:limit`. That run wrote an 88 MB replay in 5.8 s with Godot at 787 MB.

**Housekeeping**
- No probe process was left running, and the worktree was restored after every mutation.

## Commands run (load in the logs)

| What | Result | Load (1 min) |
|---|---|---|
| `npm test` | 128/128 | 3.4 |
| `node --test --test-concurrency=1 tests/integration/replay13.test.mjs` | 8/8, 157 s | 1.9→2.0 |
| `probes/p_compare.mjs` | compare, tolerance, store logic (no Godot) | — |
| `p1_checkpoint_fixture.mjs` | B1, H2, M2, H4 | ~2.5 |
| `p2_equiv.mjs banner,focus,hold` / `viewport` | H3; the gesture mapping holds | ~2.5 |
| `p3_routes.mjs uncommit,modes,sametick,minimal,long,ckpt20r` | H1; long, level-2 and 20x rendered hold | ~2.5 |
| `p4_seek.mjs`, `p5_speed.mjs` | seeks hold | ~2.5 |
| `p6_tolerance.mjs`, `p7_page.mjs` | M1, M6 (`studio.json` profile edits, restored) | ~2.5 |
| `p8_limit.mjs` | 200k limit holds; L5 | 2.96→5.48 |
| `p9_prov.mjs` | M3 (`runner.gd`/`adapter.gd` edits, restored) | ~2.5 |
| `p10_misc.mjs` | Step 12 coin refusal, M4 event filter, L4 | ~2 |
| `mut/apply.py …` plus unit and integration | 10 survivors, control caught | 2.4–2.9 |

All runs were headless except the rendered plays. Only one Godot job ran at a time. Swap was full (8 GB/8 GB) throughout,
which is the host's standing state.

SHA-256 of the report file: `af21a90280969a6083bde6e86a520f37010788f2665ce12f51f3500709b39ea6` (archive `~/Workspace/gamo-studio-artifacts/step13/review/REVIEW.md`).

## Appended: the second delta re-check report (unedited)

# Step 13 (#209): delta re-check of the corrections in 9e93e97d

- **Reviewer.** The same separate agent context that wrote `../REVIEW.md`, working in its own worktree at
  `delta/wt` (9e93e97d). For comparison it also used `delta/old/wt` (aa528c81).
- **Folders.**
  - Home and test tmp: `delta/{home,tmp}`. Both were deleted at the end; the logs keep the results.
  - Probes: `delta/probes`. Logs: `delta/logs`. Mutations: `delta/mut`.
  - Every kept file has a hash in `delta/SHA256SUMS`.
- **Load.** Other sessions were running full integration suites at the same time. Load ran from 2 to 8, and swap was full (8 GB/8 GB).
- **Editing.** Nothing in `~/Workspace/gamo-studio-wt` was edited. Every probe edit and mutation in my own worktree was reverted.

## Suites (my runs)
- **Unit:** 136/136 (`logs/unit.log`).
- **`replay13` integration:** 13/13 in 596 s, load 5→8 (`logs/integ.log`).
- **A single test alone:** `--test-name-pattern T-RPL-CHECKPOINT` runs by itself (`logs/mut_ckpt.log`). This is the evidence for L8.

## Per finding

| Finding | Status | Evidence |
|---|---|---|
| **B1** pending inputs applied twice | **MET** | See (1) below. |
| **H1** recorder reordered un-committed inputs | **MET** | `logs/d1a.log`, `h1`: all four cases are `equal/state_equal/log_equal` true. See (2). |
| **H2** fixture edits without permission | **MET** (both routes) | `logs/d1b.log`, `h2`. See (3); residual R2 below. |
| **H3** gestures lost inside a hold | **MET** for the equivalence | `logs/d1c.log`. See (4). The fix introduced N1 (below). |
| **H4** name reuse destroyed a replay | **MET** | `logs/d1b.log`, `h4`. See (5). |
| M1 tolerance unsound | **MET** | See (6). |
| M2 fixture `at` tick | **MET** | `skip_tick` at 40 sent at 10 now plays equal (`logs/d2a.log`, `skip`). |
| M3 tooling content hashes | **MET** | See (7). |
| M4 events | **MET** | See (8). |
| M5 `equal` with different logs | **MET** | `replay.compare` of a 10-tick replay against its 5-tick prefix gives `equal:false, state_equal:true, log_equal:false, same_end:false`, in both directions. |
| M6 page bytes | **MET** | See (9). |
| M7 surviving mutations | **PARTIALLY** | See R3. |
| L1 | MET | A focus recording gives `input_levels: ["action","environment"]` and `mode: "step"`. |
| L2 | MET | The unknown type and the normal-with-fixture case are both refused. |
| L3 | MET | A seek to the start tick checks against `t0` (matches). A seek past the end gives `E_SCHEMA`. |
| L4 | MET | A default play returns `session: null`; one live session remains after `until_tick`. |
| L5 | MET (by code) | The recorder appends only while `stopped == ""` (`runner.gd:1226`), and the limit sets `end_tick` (`:1244-1246`). |
| L6 | MET | `time.set realtime` while recording is refused with `E_SESSION`. |
| L7 | MET | The divergence lists select by `applied_tick` (`replays.mjs:92`). |
| L8 | MET | A single test runs alone (`logs/mut_ckpt.log`). |
| L9 | MET | Covered by T-RPL-UI, which passes. |

Details for the main rows:

1. **B1.**
   - Setup: an `M` tap pending at 150, a `mark` at 160 and a `move_right` hold crossing a checkpoint start at 100.
   - The replay records `inputs: []` with `pending_at_start: 5`.
   - The play is equal in step mode, and at 20x up to 155.
   - Seek forward, back to 120, then forward to 200: all match, with `marks` 2, the same as in the original run (`logs/d1a.log`, `b1`).
   - The mutation that throws in the checkpoint rewind branch now fails T-RPL-CHECKPOINT (`logs/mut_ckpt.log`).
   - There is a residual, R1.
2. **H1.** The four cases:
   - `mark` plus focus-out/in at tick 20;
   - `M` plus focus;
   - mouse, action, key, touch and focus all at tick 20;
   - mark, `M` and touch at tick 338.
3. **H2.**
   - A checkpoint fixture replay played with the default ceiling gives `E_PERMISSION`. With `fixture` it is equal.
   - A normal replay carrying a fixture entry gives `E_SCHEMA`, and `replay.list` shows it as `unusable`.
   - An honestly typed fixture replay played with the default ceiling gives `E_PERMISSION`.
4. **H3.** The Space key, a mouse click and a touch on the DASH button each give exactly the action's result, at the same tick:
   - at the focus tick 40;
   - at banner tick 338 (dash at 338);
   - at tick 339.
5. **H4.**
   - The second `record.start` is refused with `E_REVISION`, and the first replay still plays equal.
   - After one byte changed in the start checkpoint, play gives `E_CHECK_FAILED` and the list shows `unusable`.
6. **M1.** At runtime, with `studio.json` declaring `compare: tolerance` and `player.x: 1000` (`logs/d2c.log`):
   - The header stores the profile.
   - Dashes one tick apart now diverge at 50 on `["event_count","player"]`, where before they were `equal:true`.
   - An undeclared `event_count` is not excused.

   A pure-logic probe (`logs/d_unit.log`) confirms the rule:
   - only `x` within epsilon is accepted;
   - `x` within epsilon but the rest of `player` different is a divergence;
   - `x` too far is a divergence.
7. **M3.**
   - Changes made: a comment appended to `runner.gd`, and the adapter changed to project `marks*0`, with versions unchanged.
   - The play now reports `config: ["adapter_script_sha256","sdk_sha256"]` (`logs/d2b.log`).
8. **M4.**
   - 5,600 ticks with 687 fires: 1,404 events, 0 lost, with contiguous seqs 1–1404 and no duplicates. It plays equal at 20x.
   - A `mark` at the first recorded tick (game tick 100) is now in the events (`logs/d2a.log`, `events`).
9. **M6.** With a 6-path profile, 4,100 ticks and 1,330 fires, measured on the gateway: tick pages of 883,524 / 883,500 / 556,909 bytes, all under 900,000. Godot's default and full-precision JSON were the same size (`delta/jsonprobe`).

## NEW defect introduced by the corrections

**N1 (HIGH): a click or tap can no longer end a hold.** This is a regression caused by the H3 fix.

- **Cause.** Gestures now wait through every hold (`runner.gd:1190`). Actions have an escape: an adapter can declare `hold_actions`. Gestures have none.
- **Effect.** A tap-to-continue or click-to-resume hold (a pause screen or dismiss card that the player ends with a touch, common in mobile games) cannot be ended by a gesture.
- **Evidence** (`logs/d4.log`). I instrumented the reference banner in both worktrees as tap-to-continue: a 20 s timeout, ended by any mouse press in `_input`, using `mut/banner_patch.py`.

  | Commit | Touch or click at tick 338 | No input |
  |---|---|---|
  | aa528c81 | the advance took 0.06 s | 20 s |
  | 9e93e97d | the advance took 20.02 s, waiting for the timeout | 20 s |

  A hold that has no timeout would never end.
- **Fix.** Let the adapter declare which holds a gesture may end (a `hold_gestures` or hold-reason list, the counterpart of `hold_actions`), deliver those gestures while held, and add a tap-to-continue test.

## Residuals (not introduced by the corrections; present in aa528c81 too, found in this pass)

**R1 (MEDIUM): `record.start` on a running clock separates the start checkpoint from the recording.**

- **Cause.** `snapshot.take` and `replay.rec.start` are two separate requests, and nothing pauses the clock between them.
- **Evidence** (`logs/d1a.log` `b1race`, `logs/d1b.log` `race2`). In engine-fixed-step at 20x:
  - First run: the checkpoint is at tick 900, the recording starts at 904, and the answer said 898.
  - Second run: the checkpoint is at 1805 and the recording at 1859.
  - The second play is `equal:false`:
    - its event log begins at 1805 instead of 1860;
    - a tick is "missing" at 3021, because `max_ticks` is computed from `body.start_tick` and not from the checkpoint tick.
- **Fix.** Take the checkpoint and start recording at the same tick boundary (pause first, or do both inside the runner), and use one start tick throughout.

**R2 (MEDIUM): fixture labelling still has two gaps.**

- **Gap 1: an edit made before the recording starts is not labelled.** In a fresh recording at tick 0, made after `control.seed cooldown`, the replay is stored as `normal` with `fixture_assisted:false` (2 dashes). Its play diverges at tick 11 (`logs/d1b.log`, `preseed`). The runner knows which bypasses are active, so `record.start` should label the replay fixture or refuse.
- **Gap 2: seek re-applies fixture entries without checking the caller's permission.**
  - Setup: a fixture checkpoint replay played with permission and kept with `until_tick`.
  - A caller with the default ceiling then seeks back. The fixture entries are re-applied through `replay.inputs` (`commands.mjs:205`), and the answer matches.
  - The fresh-start path refuses the same caller, through `restart` and `fixture_env`.

**R3 (MEDIUM): M7, partially.** Six mutations survive all 18 `replay13` tests (unit 5/5 and integration 13/13) in a combined run (`logs/mut_survivors.log`). Two of them are things the resolution table says are now exercised.

| Mutation | What it shows |
|---|---|
| `read_skips_header_check` | the table says the header check on read is now exercised; it is not |
| `play_ignores_until_inputs_filter` | the table says `until_tick` is now exercised; this filter is not |
| `events_lost_zero` | T-RPL-EVENTS asserts `events_lost === 0`, so forcing 0 passes |
| `config_ignores_version_strings` | the adapter and SDK version strings are not compared by any test |
| `seek_fresh_leaks_session` | a fresh-start seek that leaves an extra session alive is not detected |
| `pending_at_start_zero` | `pending_at_start` is never checked |

`seek_ckpt_branch_throws` is now caught.

**LOW**
- **An un-committed tick's press is still delivered twice** (Step 07).
  - Action, key, mouse and touch alike: `mark` gives `marks:2` at tick 338.
  - With an instrumented `_unhandled_input`, a raw mouse press at 338 is received as press, press, release (`logs/d3.log`).
  - Replays are consistent and the input levels are equivalent, but REPLAY.md's sentence that a game "would see that cancelling release" is wrong: what reaches `_unhandled_input` is a second press.
- **A name claim is not a lock.** Two sessions can both `record.start` the same new name. The second `record.stop` gets `E_REVISION`, and its recording is lost (`h4 twin`).
- **Old start checkpoints are never removed.** An overwritten replay's earlier start checkpoint, or an abandoned recording's, stays on disk under its unique name; nothing in `replay/commands.mjs` deletes it.

## Verdict

All five of the original BLOCKER and HIGH findings, and M1–M6, are fixed and verified by running them. The corrections introduced
one HIGH regression (N1: a tap or click cannot end a hold). R1 is a checkpoint-start race that the B1 area still has, and
M7 is only partly met.

**DELTA NOT MET**

SHA-256 of the report file: `3cd90ebf502f4311e462d87d6595b3c81b5152076a9d518fafdb9a488c16a392` (archive `~/Workspace/gamo-studio-artifacts/step13/delta2/DELTA.md`).

## Appended: the delta re-check 3 report (unedited)

# Step 13 (#209): delta re-check 3 of the corrections in a33f064e

- **Reviewer.** The same separate agent context that wrote `../REVIEW.md` and `../delta/DELTA.md`.
- **Worktrees.**
  - `delta3/wt` at a33f064e, with home and test tmp in `delta3/{home,tmp}`.
  - Mutations ran in a second worktree, `delta3/mwt`, with its own `mhome` and `mtmp`, so they never touched a running probe.
- **Editing.** Nothing in `~/Workspace/gamo-studio-wt` or `~/Workspace/gamo-studio-regress` was edited, and every probe
  edit and mutation was reverted.
- **Load.** The host was busy: load ran from 1.3 to 6.3, and swap was full throughout.
- **Kept files.** Logs are in `delta3/logs`, probes in `delta3/probes` and `delta3/mprobes`, and mutation tools in
  `delta3/mut`. Hashes are in `delta3/SHA256SUMS`.

## The record in REVIEW_STEP13.md
Both appended reports are byte-identical to my files:
- `REVIEW.md`: `af21a902…`, 0 diff lines.
- `DELTA.md`: `3cd90ebf…`, 0 diff lines.

The designer's `fix13c_run4.log` shows `pass 1`, so "replay13r 5/5" is a sum over runs 2–4, not one run. My own single run
is below.

## Suites (my runs)
- **Unit:** 156/156 (`logs/unit.log`).
- **`replay13` + `replay13r` in one run:** 18/18 in 813 s, load 2.1→6.3 (`logs/integ.log`, `logs/suites.log`).

## Per finding

| Finding | Status | Evidence (mine) |
|---|---|---|
| **N1** a tap or click could not end a hold | **MET** | See (1). |
| H3 equivalence with tap-to-continue | **holds** | See (2). |
| **R1** checkpoint and recording at different ticks | **MET** | See (3). |
| **R2** controls seeded before the start; seek permission | **PARTIALLY** | See (4). |
| **R3/M7** six surviving mutations | **MET** | See (5). |
| low: double press, documented | **MET** (accurate) | See (6). |
| low: two sessions record the same name | **MET** for two live sessions (T-RPL-R-NAMES passes) | New defect D1 below. |
| low: old start checkpoints left on disk | **MET** | T-RPL-R-NAMES passes in my run. |

Details for the main rows:

1. **N1** (`logs/d5a.log`, tap matrix; the route, input at tick 338).
   - With no input the banner ends by `time` after 0.776 s.
   - A touch on the banner (282,170) ends it as `tap` in 0.060 s, and a mouse click in 0.061 s, with no dash.
   - A held touch on the banner also ends it.
   - A touch on that spot at tick 300 does nothing.
   - A recorded banner tap plus a DASH touch replays equal in step mode, and at 20x rendered.
2. **H3 equivalence with tap-to-continue.**
   - At 338, the DASH action, Space, a mouse click and a touch on DASH each give `dashes 1, ended_by time`.
   - A banner tap combined with a DASH touch, or with the DASH action, gives `ended_by tap, dashes 1`.
   - The equivalence matrix (`logs/d5a.log`, `h3`) is identical across action, key, mouse and touch, at the focus tick 40
     (`d1`; `m1` for `mark`) and at 338 (`d1`; `m2` for `mark`).
   - Tap-to-continue breaks no equivalence that I could find. See also L1.
3. **R1** (`logs/d5b.log`, `r1`).
   - On a clock running at 20x, with a `mark` on every tick, the answer, the checkpoint and the body all say tick 1806, and
     the first event is at 1806. The play is equal (compared 1205).
   - After the start the clock runs again: 1806 became 2168 within 300 ms.
   - A paused engine-fixed-step clock stays paused (before `[true,50]`, after `[true,50]`).
4. **R2.**
   - **Seek permission: met.** T-RPL-R-FIXTURE passes.
   - **Seeded controls: met only for the adapter's own.** `control.active` returns only the adapter's `bypass` dictionary
     (`adapter.gd:30-36`; `runner.gd:2273-2275`). The runner's own controls are not reported (D2).
5. **R3/M7.** Each mutation was run alone in `mwt`:
   - `read_skips_header_check` and `config_ignores_version_strings` are caught by unit T-RPL-M7 (`logs/mut_unit.log`).
   - `events_lost_zero`, `play_ignores_until_inputs_filter`, `seek_fresh_leaks_session` and `pending_at_start_zero` are
     each caught by T-RPL-R-M7 (`logs/mut_integ.log`, 17–87 s each, load 1.3→4.0).
6. **Double press.** REPLAY.md §2 now states the double press accurately.

## The two design decisions
- **`until_tick`: agreed.**
  - The play is compared only up to `until_tick`, and the recorded inputs are filtered to that tick. A mutation that
    removes the filter is now caught.
  - The kept session keeps its later inputs queued. A forward seek needs them, and the clock does not run on by itself:
    step mode waits, and a play at a speed pauses at the end.
- **The double press: acceptable for Step 13 as a stated limit.**
  - Record and play are the same, and every input level is affected alike (`mark` counts 2 at tick 338 for both the action
    and the `M` key).
  - The cause is the scheduler's take-back (Step 07).
  - It is recorded only in Progress.md's "known limits" and REPLAY.md §2. It belongs in `RISKS.md` with an owning step,
    because it makes a Studio run differ from real play.

## Defects remaining or introduced

**D1 (MEDIUM, new): a recording session that is stopped keeps the name locked.**

- **Cause.** The claim check counts every session in `port.list()` as live (`replay/commands.mjs`, record.start:
  `new Set(port.list().map(x => x.session))`). A stopped session stays in that list with state `stopped`.
- **Evidence** (`logs/d5b.log`, `claim`):
  - Session A ran `record.start lk`, then `session.stop`.
  - A new session B's `record.start lk` gets `E_REVISION lk is being recorded by <A>`, and `session.list` shows A as `stopped`.
  - The name is unusable for the lifetime of the gateway.
- **A related LOW, also new: a refused `record.start` leaves its claim behind.**
  - `clock.state` and `clock.pause` run before the `try` that removes the claim.
  - `logs/d5b.log`: a start during the level-2 scene change was refused with `E_SESSION … reattaching`, and `claim_left: true`.
- **Fix.**
  - Count only sessions whose state is not `stopped` or `crashed`.
  - Take the claim inside the `try`, or move `st0` and `clock.pause` inside it.

**D2 (MEDIUM, R2 not finished): fixture controls held by the runner are not refused at `record.start`.**

- **Which controls.** `control.seed` rules handled by the runner itself never reach `active_controls()`:
  - `skip_tick`;
  - `hold` and `barrier`;
  - `rebase_window` and `load`;
  - `time_scale`, `game_mute` and `game_volume`;
  - the planted nodes.
- **Evidence** (`logs/d5b.log`, `r2`). Each control was seeded with `fixture` before a fresh recording. In every case the
  recording was allowed and labelled `normal`:

  | Seeded before the start | What the play did |
  |---|---|
  | `skip_tick` at 20 | diverged at tick 20, on `tick` |
  | `barrier` | diverged at 338 (level, player, …) |
  | `hold`, with a focus-out at 10 and a focus-in at 30 | waited 590 s, then failed with `E_TIMEOUT` |

- **Fix.** `control.active` should also report the runner's own controls (`_ignore_hold`, `_ignore_barrier`,
  `_seed_skip_tick >= 0`, `_seed_rebase_window`, `_load_us > 0`, a pending or applied `time_scale`, audio overrides and
  planted nodes). Alternatively, refuse to record any session in which `control.seed` is on and not turned off.

**L1 (LOW): the tap that ends the banner still reaches the game's own event code.**

- **Evidence** (`mwt`, with `main.gd`'s `_unhandled_input` instrumented to log every pointer event; `logs/d6.log`):

  | Input | What `_unhandled_input` received |
  |---|---|
  | A banner tap at 338 | MouseButton press, ScreenTouch press, ScreenTouch press again, then the releases |
  | A banner click at 338 | MouseButton press and release |
  | A tap on the same spot at tick 300 | MouseButton press, ScreenTouch press, and the releases |

- **Why it matters.** In real play the banner's `accept_event()` would keep the game from seeing the tap.
  - Under Studio the game sees it, and sees the touch press twice. This is the take-back re-delivery of the stated limit,
    applied to a press the GUI consumed.
  - The reference polls `dash`, so T-RPL-R-TAP ("no dash") cannot see this.
  - A game that taps to shoot would shoot when the banner is dismissed.
- **Fix.** None needed beyond stating it. Either document it with the double-press limit, or deliver a hold-ending gesture
  only in the held path, never again at commit.

## Verdict

N1, R1, M7 and the "two live sessions" and "old start checkpoints" lows are fixed, and tap-to-continue keeps the H3
equivalence. Still open:
- R2 is only partly fixed (D2): a runner-level control seeded before the start gives a `normal` replay that diverges or
  hangs for 590 s.
- The new name lock never releases a stopped session's claim within the gateway (D1).

**DELTA NOT MET**

SHA-256 of the report file: `ef2d9c1684779d6202f286b742c3a3bbd2cb6940f2602b90efd862d80c54f7ad` (archive `~/Workspace/gamo-studio-artifacts/step13/delta3/DELTA3.md`).

## Appended: the delta re-check 4 report (unedited)

# Step 13 (#209): delta re-check 4 of the corrections in 447c747c (1b14fbf2 + 005ce652)

- **Reviewer.** The same separate agent context that wrote REVIEW.md, DELTA.md and DELTA3.md.
- **Worktree.** `step13-delta4/wt` at 447c747c, with `node_modules` symlinked. Home and test tmp were under `step13-delta4/`
  and were deleted at the end.
- **Godot.** It was started only by the gateway, inside each session's private homes. `tools/dev/godot.sh` was not needed.
- **Editing.** Nothing in `gamo-studio-wt` was written, and there were no commits, pushes or messages.
- **Before each suite.** I ran `free -m`; at least 10,100 MB was available every time. I used `--test-concurrency=1`.
- **Kept files.** Logs are in `logs/` and probes in `probes/`. Hashes are in `SHA256SUMS`.

## The record
The DELTA3.md appended to REVIEW_STEP13.md is byte-identical to mine: 0 diff lines, SHA-256 `ef2d9c16…`.

## Suites (my runs)
- **Unit:** 170/170, with 10.9 GB available at load 2.2 (`logs/unit.log`).
- **`replay13` + `replay13r`:** 20/20 in 832 s, at load 2.9–4.8 with 10–11 GB available (`logs/integ.log`, `logs/suites.log`).
  - Included: T-RPL-R-RUNNER-CONTROLS, T-RPL-R-CLAIM-REFUSED, the extended T-RPL-R-NAMES and the extended T-RPL-R-TAP.
- **Timing failures:** none.

## Per finding

| Finding | Status | Evidence (mine) |
|---|---|---|
| **D1** a stopped recorder kept the name locked | **MET** | See (1). |
| D1 low: a refused start left its claim | **MET** | See (2). |
| low (from DELTA 2): two sessions could record one name | **PARTIALLY** | Sequential starts: met (T-RPL-R-NAMES). Concurrent starts: not met (N4 below). |
| **D2** controls held by the runner | **MET** | See (3). |
| **L1** the banner tap reached `_unhandled_input` | **MET for its own aim; it introduces N2 and N3** | See (4). |
| The double press | **MET** | RISKS.md R-44 (Step 19). |
| R1, rerun | **MET** | See (5). |

Details:

1. **D1.**
   - A recording session stopped without `record.stop` no longer holds the name: the next session's `record.start lk`
     started (`logs/d7.log`, claimrace).
   - The code counts an owner as live only if it is neither `stopped` nor `crashed` and is recording.
2. **The refused start.** A start during the level-2 scene change on a 1x clock is refused with `E_SESSION … reattaching`,
   and now `claim_left: false` (`logs/d5.log`, r1).
3. **D2.** Each of `skip_tick`, `hold` and `barrier`, seeded before the start, is now refused:
   `E_SESSION fixture controls are active (skip_tick | hold | barrier)` (`logs/d5.log`, r2). Before, the plays diverged or hung for 590 s.
4. **L1.** In the tap matrix at 338, both a banner touch and a banner click end the hold as `tap` in 0.061 s, with
   `unhandled_pointer_presses: 0` (`logs/d5.log`, `logs/d7.log`).
5. **R1** (`logs/d5.log`, r1).
   - At 20x the answer, the checkpoint and the body all say 1804, and the play is equal (compared 1206).
   - The clock runs again afterwards: 1804 became 2166 within 300 ms.
   - A paused clock stays paused (`[true,50]` before and after).

## Regressions introduced by the L1 correction

### N2 (MEDIUM): the swallow window takes other pointer input, so touch and mouse are no longer equivalent to the action there

`banner.gd:_input` marks *every* pointer event as handled, for the whole viewport, until the frame after the release of
the tap (at most 2 s). That includes a second finger and other controls such as DASH. `logs/d7.log`, swallow matrix (route,
inputs as named):

| Case | dashes | At a33f064e |
|---|---|---|
| banner tap at 338 + touch on DASH (second finger) at 338 | **0** | 1 |
| banner tap at 338 + `dash` action at 338 | 1 | 1 |
| banner click at 338 + click on DASH at 339 | **0** | — |
| finger resting on the banner (hold 60 from 338) + touch on DASH at 345 | **0** | — |
| finger resting on the banner + `dash` action at 345 | 1 | — |
| no banner tap, touch on DASH at 345 | 1 | — |

The d5 tap matrix confirms the first row: `banner_and_dash_touch` is now 0 dashes, where at a33f064e it was 1.

In real play a second finger on DASH dashes: the GUI routes it to the button and the banner never sees it.

### N3 (MEDIUM, blocking): the reference now depends on wall time, so one recording replays differently at different speeds

The swallow window ends by wall time (`SWALLOW_MAX_MS` 2000), and it decides whether a game input lands.

- **Recording** (`logs/d7.log`, wallspeed). Recorded at 1x:
  - a finger rests on the banner for 180 ticks from tick 338;
  - a second finger touches DASH at tick 488, 2.5 s of wall time later.
  - Result: the 2 s window has expired, so the touch dashes (`dashes: 1`).
- **Plays of that recording.**
  - At 1x: `equal: true`.
  - In step mode: `equal: false`, with the first divergence at tick 488 (`event_count`, `player`) and the recorded `dash`
    event missing. The window is still open in a fast run, so the touch is swallowed.
- **Why it counts.** It breaks Step 13's acceptance ("equal canonical state at 1x/10x/20x and headless") for the
  reference, using normal inputs only.
- **Why Studio's checks miss it.** `studio.json` declares `banner.gd:_input` as `presentation` (005ce652), but it is an
  input rule that changes game state.
- **Fix** (in `banner.gd`):
  - Swallow only the tap's own gesture: its touch index and the emulated twin of that one pointer, matched by index or
    position, never other pointers or controls.
  - End the window by frames or ticks, never by wall milliseconds.
  - Declare the site as an input rule.

  Then add the wallspeed case (1x recording against a step play) and the second-finger DASH case to T-RPL-R-TAP.

## A remaining low

**N4 (LOW): the name claim is not atomic under concurrency.**

- **Evidence.** Two concurrent `record.start lk2`-style calls on two sessions (`Promise.all`, `logs/d7.log`, claimrace,
  name `race`) both started. At stop the first wrote its replay and the second got `E_REVISION`, so its recording is lost.
- **Cause.** The owner counts as live only once it is in `recording`, which is set at the end of `record.start`. A second
  claimant arriving during the first's checkpoint treats the fresh claim as stale and takes it.
- **Fix.** Count an owner as live while it is a running session mid-`record.start` (a pending set), or compare the
  claim's age with a start timeout.

## Nothing else regressed
- Both full suites are green.
- R1, D2, N1 (the tap ends the hold) and H3 for single inputs (action, Space, mouse and touch on DASH at 338: one dash
  each) hold.
- A recorded tap replays equal in step mode and at 20x rendered.
- In `logs/d5.log` the `claim` section failed only because my probe reused the name `lk`, which d7 had written. This is not
  a finding; d7's claimrace covers that case.

## Verdict line
D1, D2 and R-44 are met. The L1 swallow fixed the tap leak but broke multi-touch equivalence (N2) and made the reference
speed-dependent (N3, blocking for the acceptance). The claim race (N4) is low.

NOT MET

SHA-256 of the report file: `1de0acdfa055baca5c91d072390cc9d30d1d9088bb88fbe9b1a2cc06e4c02247` (archive `~/Workspace/gamo-studio-artifacts/step13/delta4/DELTA4.md`).

## Appended: the delta re-check 5 report (unedited)

# Step 13 (#209): delta re-check 5 of the corrections in 5f663dd3 (4b78f479)

- **Reviewer.** The same separate agent context that wrote REVIEW.md, DELTA.md, DELTA3.md and DELTA4.md.
- **Worktree.** `step13-delta5/wt` at 5f663dd3, with `node_modules` symlinked. Home and test tmp were under `step13-delta5/`
  and were deleted at the end.
- **Godot.** It was started only by the gateway, inside each session's private homes.
- **Editing.** Nothing in `gamo-studio-wt` was written, and there were no commits, pushes or messages.
- **Before each suite and probe.** I ran `free -m`; at least 10,600 MB was available every time. I used `--test-concurrency=1`.
- **Kept files.** Logs are in `logs/` and probes in `probes/`. Hashes are in `SHA256SUMS`.

## The record
The DELTA4.md appended to REVIEW_STEP13.md is byte-identical to mine: 0 diff lines, SHA-256 `1de0acdf…`.

## Suites (my runs)
- **Unit:** 177/177, at load 2.6 with 11.0 GB available (`logs/unit.log`).
- **`replay13` + `replay13r`:** 21/21 in 913 s, at load 1.8–2.8 with 10.7 GB available (`logs/integ.log`, `logs/suites.log`).
  - Included: the new T-RPL-R-TAP-POINTERS, and T-RPL-R-RUNNER-CONTROLS now in fixture sessions.
- **Timing failures:** none.

## Per finding

| Finding | Status | Evidence (mine) |
|---|---|---|
| **N2** the swallow window took other pointer input | **MET** | See (1). |
| **N3** the reference depended on wall time | **MET** | See (2). |
| **N4** simultaneous `record.start` on one name | **MET** | See (3). |

1. **N2.** The swallow matrix (`logs/d7.log`; the route, inputs as named) gives 1 dash in every case where a real player would dash:

   | Case | Result |
   |---|---|
   | banner tap + DASH touch with finger 1, same tick | **1 dash** (0 at 447c747c) |
   | finger resting on the banner + DASH touch with finger 1 at 345 | **1 dash** (0 before) |
   | banner click + DASH click at 339 | **1 dash** (0 before) |
   | banner touch + DASH mouse click, same tick (a real mouse is not the touch's emulated twin) | 1 dash |
   | banner click + DASH touch with finger 0 at 339 | 1 dash |
   | banner tap with finger 0, then DASH with finger 0 at 345, after the tap's release | 1 dash |
   | banner tap alone | 0 dashes, `unhandled_pointer_presses` 0 (L1 still holds) |
   | a later tap on nothing | `unhandled_pointer_presses` 2 (the touch and its mouse twin reach the game) |

   The d5 tap matrix (`logs/d5.log`) agrees:
   - `banner_and_dash_touch` is back to 1 dash.
   - Every single-input row is unchanged from DELTA3 and DELTA4.
   - A recorded banner tap with a DASH touch replays equal in step mode and at 20x rendered.
2. **N3** (`logs/d7.log`, wallspeed).
   - Recorded at 1x: a finger resting on the banner for 180 ticks from 338, and a second finger on DASH at 488. The touch
     dashes, and 338→540 took 3.42 s of wall time.
   - Played in step mode: `equal: true` (compared 540). Before, it diverged at 488.
   - Played at 1x: equal.
   - `banner.gd` no longer reads a clock, and `banner.gd:_input` is declared `rule` in studio.json.
3. **N4** (`logs/d7.log`, claimrace).
   - Two simultaneous `record.start race` calls (`Promise.all`): one started, the other got `E_REVISION`, and the started
     one was written.
   - A stopped recorder still releases the name; the next session starts, in both d7 and d5.

## Did fixture sessions and the sticky taint break earlier findings? No.

- **D2** (`logs/d5.log`, r2). In a fixture session, `skip_tick`, `hold` and `barrier` seeded before the start are each still
  refused with `E_SESSION fixture controls are active (…)`.
- **Labelling** (`logs/d5.log`, taint).
  - A control turned off before the start lets the recording begin, and the replay is typed `fixture` with
    `fixture_controls: ["fixture-session","skip_tick"]`.
  - Playing it with the default ceiling gives `E_PERMISSION`; with `fixture` it is equal.
  - A checkpoint recording from a fixture session behaves the same way.
  - In an ordinary session `control.seed` is now refused (`E_PERMISSION`), and its recordings are `normal` and play equal
    for everyone.
- **R1** (`logs/d5.log`, r1).
  - At 20x the answer, the checkpoint and the body all start at tick 1805, and the play is equal.
  - A paused clock stays paused.
  - A refused start leaves no claim.
- **B1, H1, H2, H3, H4, M1–M7 and the earlier R/D items** are all covered by the 21 green integration tests and 177 unit tests.

## Observation (not a defect)
- **A press with no release.** A banner `press` with no release keeps finger 0's later press swallowed until that finger's
  release: a DASH touch with finger 0 at 360 gave 0 dashes. Physically a finger cannot press again without releasing first,
  so this matches real input. A Studio caller who sends `press` should also send `release`.

## Verdict line
N2, N3 and N4 are met. Moving to fixture sessions and the taint broke none of the earlier findings, and nothing else
regressed.

MET

SHA-256 of the report file: `b188e681791d3c684c24105168e01c4aa4faa34ebe16354cb5929b2d389ec698` (archive `~/Workspace/gamo-studio-artifacts/step13/delta5/DELTA5.md`).
