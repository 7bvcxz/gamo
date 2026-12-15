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
