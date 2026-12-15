# Step 11 — independent review and resolution (with a check of the Step 10 delta corrections)

A fresh agent context reviewed Step 11 (`32e8110a`, reviewed at `e9e7d281`) from its own clean checkout
(unit 117/117, observe11 + present10r 22/22, slice + clock 30/30), with probes and mutations (load
0.8–4.9, swap full). Archive (61 files, verified 61/61): `~/Workspace/gamo-studio-artifacts/step11/review/`.
Verdicts: **Step 11 met after listed non-blocking corrections** (3 HIGH test gaps, 6 MEDIUM, 10 LOW;
the reviewer notes the two HIGH test gaps could fairly be read as "not met": the properties held when
measured, the tests did not prove them); **Step 10 N-1..N-6 verified with gaps** (N-2 medium, N-4 and
N-5 low). The report is appended unedited.

## Resolution

Runs: `~/Workspace/gamo-studio-artifacts/step11/fix11_run1.log`, `fix11_run2.log`. Mutations of the
corrections, the reviewer's own included: `step11/mutations_fix11.txt`.

| Finding | Fix | Test |
|---|---|---|
| **H-1** the trace was unbounded and `trace.get` failed past the 1 MiB wire limit; `state.get` could not answer over 1 MiB | the trace is a ring of 20,000 rows (a tenth dropped at a time, counted as `lost`); `trace.get` pages (`since`, `limit` ≤ 2,000, `next`, `truncated`); every runner answer is bounded in the runner: `max_bytes` ≤ 900,000, events and entity pages cut under the limit | `T-OBS-TRACE` (25,000 traced ticks read in pages, no gap, drops counted); `T-OBS-LIMITS` |
| **H-2** T-OBS-COST passed with an always-on state hash (−45 %) | the cost is measured against a yardstick in the same run: idle throughput must exceed 1.4× the throughput with one hash per tick (medians of 3 × 60,000 ticks); a 50 Hz reader (now ~100 reads) must keep 80 % | `T-OBS-COST` (idle 48,115 vs one hash per tick 23,415 ticks/s; the reviewer's mutation fails it) |
| **H-3** the static read-only check missed 16 of 19 write forms; a read that disabled the exit passed every test | the lint follows every reference to the game (member chains, node paths, loop variables, lambda parameters, aliases of aliases), adapter helpers called from read functions, mutating methods, game methods not declared a query (`seams[].query`), global mutators; documented as a lint. A behaviour test runs the reference with and without a storm of every read kind between ticks and compares the state hash at every tick through the level change and rendered frames | unit `T-OBS-READONLY (Step 11 review H-3)` (all 19 forms and the exit case); `T-OBS-READONLY-RUN` (the reviewer's exit and coin mutations fail it) |
| M-1 a diff compared a summary or truncated kept read with a full one | kept reads are a separate command `state.keep` (side effect capture) that keeps only full reads, with the select, detail and a checksum; `state.diff` refuses summaries and truncated reads and a state now larger than one answer | `T-OBS-LIMITS` |
| M-2 entity ids were reused after a level change | every entity answer carries the scene `generation` (attach count) and scene; `entity.inspect --generation` answers `found: false, scene_changed: true` across a change | `T-OBS-ROTATE` |
| M-3 a cursor past `last_seq` was accepted and lost events silently | refused (`E_SCHEMA`, with `last_seq`) for `events.since` and `events.subscribe` | `T-OBS-ROTATE` |
| M-4 the masked user folder came back in clear from `session.probe`/`session.start` and in error details | paths in answers are relative to the Studio home (`<studio-home>/…`) or the run; `state.diff` path errors carry only the given path; crash diagnostics name the log within its run | `T-OBS-PRIVATE` (no `$HOME` in probe, start, a path error) |
| M-5 `max_bytes` was not a bound | the runner returns the summary cut to the keys that fit, with `keys_total` and `keys_returned` | `T-OBS-LIMITS` (64, a third and a half of the state: each within its bound) |
| M-6 no cap on subscriptions or kept reads; unbounded page bytes | ≤ 64 pending subscriptions per session (`E_SESSION`); ≤ 500 kept reads or 128 MiB per run; pages cut under the wire limit | `T-OBS-PRIVATE` (the 65th subscription refused) |
| L-1 an absent coin rotation reported as 0 | omitted when no coin is left (and the uniform when unset): `present: false` | `T-OBS-PRIVATE` |
| L-2 paging over a live set skipped entities | `entity.list --after_id`: a cursor in id order | `T-OBS-ROTATE` |
| L-3 `timed_out` on an immediate answer; `next_seq` stuck when everything was lost | `timed_out` only at the deadline with no events and nothing lost; `next_seq` moves to the window | (code; T-OBS-EVENTS) |
| L-4 a tampered or malformed kept file gave `E_INTERNAL` | shape checked (`E_SCHEMA`), checksum checked (`E_CHECK_FAILED`) | `T-OBS-LIMITS` |
| L-5, L-6 a redacted wildcard silently ignored; T-OBS-PROJECTION had no failing case | a redacted wildcard is refused by T-OBS-PROJECTION; unit test with failing cases | unit `T-OBS-PROJECTION (Step 11 review L-5, L-6)` |
| L-7 declared types never compared | the canonical leaves are compared with the projection (exact set); types are declared, documented, not enforced per value (noted) | `T-OBS-DECLARED` |
| L-8 "nothing walks every entity" was not true of the reference | OBSERVABILITY §2 corrected: the runner asks for one page; how the adapter builds it is the adapter's | — |
| L-9 a read during a scene change was refused | deferred until the next scene attaches | `T-OBS-ROTATE` (reads at 1x across the level change: 0 refused) |
| L-10 no read of canonical and presentation values from one tick | `state.get --selects` (≤ 8 paths of one tick) | `T-OBS-ROTATE` |
| Step 10 N-2 gap: a game setting its volume every frame stayed audible with the counter at 0 | a last-priority node re-silences after every node's frame; the counter counts a tick audible at its start or after its frame | present10r `Step 11 review of N-2` (≥ 250 of 300 ticks counted; −80 dB after the frame) |
| Step 10 N-4 gap: `capture.frame` did not count as a first capture | it does, and answers its tick | present10r `Step 11 review of N-4` |
| Step 10 N-5 gaps: helpers and labels | shader TIME is an operand (an operator or bracket beside it) | unit `Step 11 review of N-5` |

The passing evidence of these corrections is `step11/regress_fix11.log` (unit 124/124, integration
118/118 at `83e41f2d`); `fix11_run1.log` and `fix11_run2.log` are the development runs that found what
was then fixed (delta NEW-7).

## Delta re-check (same reviewer, at `83e41f2d`)

Report: `~/Workspace/gamo-studio-artifacts/step11/delta/DELTA.md` (SHA-256
`0fbc2dd5fdf58d82b62cab0bdbe0c4a333bde80997e692c5df3233f8033ffe5f`; archive 50 files, verified 50/50).
Verdicts: **Step 11 met after listed non-blocking corrections; Step 10 gaps verified with gaps.**
Runs of the corrections: `step11/fix11d_run*.log`.

| Delta finding | Fix | Test |
|---|---|---|
| H-1/M-5 partly, NEW-2: bounds counted characters, not bytes (Korean data → `E_INTERNAL`); `events.tail` unbounded; a single huge event blocked its cursor | every bound is UTF-8 bytes (`_bounded`, event pages, the tail); strings are cut on a character boundary; an event over 256 KB travels as a stub `{seq, tick, kind, oversized, bytes}`; the gateway's line decoder counts bytes | `T-OBS-BOUNDS` (150 events of 18 KB and one of 360 KB, Korean), unit `LineDecoder counts bytes` |
| H-2 partly: a cost inside the runner passed T-OBS-COST | the runner times its own two callbacks every iteration (`runtime.inspect.runner_us`, `runner_us_per_iteration`); T-OBS-COST holds the runner's share of an idle iteration to a budget of 0.60 (measured 0.574–0.576; the review's 150-addition loop gives 0.609, 3 runs each) | `T-OBS-COST` |
| H-3 partly, NEW-4: nine write forms still missed (a member cached in `attach`, an alias returned by a helper, `get()`, a ternary, a tween, `call`/`Callable`, a continuation, a dictionary alias, `instance_from_id`); false positives on value copies and container methods named like game functions | the lint taints members the adapter caches from the game anywhere, follows helpers that return a reference and helpers called by name, joins continuations, treats value-typed members as copies and container methods on a member's value as the engine's | unit `T-OBS-READONLY (Step 11 delta H-3, NEW-4)` (10 forms caught, 5 clean cases) |
| L-4 partly: the kept-read checksum lived in the same file | the file's hash is recorded apart from it when kept (`artifacts/state/index.jsonl`) and checked by `state.diff` | `T-OBS-KEEP` |
| L-6 partly: switching the projection check off in conformance passed the unit suite | a unit test runs static conformance on a manifest with a redacted canonical field | unit `T-OBS-PROJECTION in conformance` |
| NEW-1: with no scene attached a read waited forever and was counted every iteration | a read waits for a scene at most 2 s (then `E_SESSION`), at most 256 wait, each is counted once | `T-OBS-BOUNDS` |
| NEW-3: an in-place load reused event seqs silently | event timelines (Step 12 L-6) | `T-SNAP-TIMELINE` |
| NEW-5: the late-frame node was a root child after the game's scene | added as an internal child | `T-OBS-BOUNDS` (`root_children`) |
| NEW-6: `trace.get` past the last row was answered; a dead counter | refused (`E_SCHEMA`); the counter removed (lost is derived from the oldest row) | `T-OBS-BOUNDS` |
| NEW-7: the table cited development runs | the passing evidence is named above | — |
| NEW-8: concurrent keeps passed the quota together | the quota is checked and the read written under one lock per run | `T-OBS-KEEP` (8 at once under a quota of 4) |
| N-2, N-5 LOW residuals (`call_deferred`/tween volume writers heard but counted; `TIME` alone in a concatenated string) | stated, not changed: they are counted (N-2) and the lint reads operands (N-5) | — |

---

## Appended: the reviewer's report (unedited)

SHA-256 of the report file: `ca6c48b0b5a5e73af278bc29cce04cdc7a58bc2a0bb4834e409082b540b48d8f` (archive copy `~/Workspace/gamo-studio-artifacts/step11/review/REVIEW.md`)

# Step 11 (#207) independent review — e9e7d281 (with the Step 10 delta corrections N-1..N-6)

Reviewer: fresh-context agent, 2026-12-15 00:00–00:45 UTC. I did not design or write this work.
Checkouts (all detached, removed at the end): `wt` = e9e7d281 (tests, pristine probes, mutations, each
mutation restored and `git status` clean after), `probe-wt` = e9e7d281 + `probes/probe-tree.patch`
(planted consumers), `base-wt` = cadfec38 (the parent of the Step 11 commit, for the idle-cost
baseline). `GAMO_STUDIO_HOME=…/step11/home`, `GAMO_STUDIO_TEST_TMP=…/step11/tmp`. One Godot job at a
time; no process killed; no real save folder touched. Swap was full (8191/8191 MB) for the whole
session (pre-existing); 1-minute load 0.8–2.8; ~18–19 GB available.

## Verdicts

- **Step 11: met after listed non-blocking corrections.** The acceptance clauses hold where I could
  measure them: input changes state, events and entities; 0 torn reads at 1x, 20x, max and with 8
  reads in flight; isolation across sessions and gateways; idle cost ≈1–2 % against the parent commit.
  But two requirements are not delivered as claimed and must be fixed before #207 closes: the trace is
  an unbounded buffer whose read fails past ~1 MiB (H-1), and the tests that are meant to prove "no
  debug cost when disabled" and "no mutation through read endpoints" pass with both properties broken
  (H-2, H-3). Six MEDIUM and several LOW findings follow.
- **Step 10 delta corrections N-1..N-6: verified with gaps.** N-1, N-3, N-6 verified. N-2 has a MEDIUM
  gap (a game that sets its volume every frame plays at 20x while `audible_unpaced_ticks` says 0);
  N-4 and N-5 have LOW gaps.

## Findings

### HIGH

**H-1. The trace is an unbounded buffer, and reading it fails once it passes the 1 MiB wire limit.
More generally, no runner answer over 1 MiB can arrive, so `max_bytes` above 1 MiB is unusable.**
- Where: `runner.gd:787` appends a row per traced tick, with no cap. `runner.gd:1216-1219`: `trace.get`
  returns every row in one message. `wire.mjs:12`: `MAX_LINE_BYTES = 1 << 20`.
- Probe `limits` (`logs/p_sessions3.json`): `trace.start --every 1`, then 8,000 ticks at max (≈0.16 s).
  `trace.get` → **`E_TIMEOUT` after 25,005 ms**. The gateway counted 2 malformed lines ("line too
  long"), and the rows are lost. T-OBS-COST starts a 6,000-tick trace but never reads it back.
- Same limit, state side: `state.get` accepts `max_bytes` up to 4 MiB (`commands.mjs:40`), but the
  runner sends the whole value before Node summarises it (`commands.mjs:32`). Any value over 1 MiB times
  out instead of being truncated.
- Requirement missed: "bounded buffers, explicit truncation".
- Fix:
  - Make the trace a ring with `oldest`/`lost`, and make `trace.get` paged (`since`, `limit`,
    `truncated`, `next`).
  - Pass `max_bytes` to the runner and summarise there.
  - Cap `max_bytes` below the wire limit, or raise the wire limit for answers.

**H-2. "No debug cost when disabled" is not tested: an always-on per-iteration state hash passes
T-OBS-COST.**
- T-OBS-COST asserts two things: a self-reported counter (`observation_work_ticks`) is 0, and
  throughput is above 600 ticks/s (`observe11.test.mjs:168-171`). Work the code does not count is
  invisible to it.
- Mutation `cost_hash_every_iteration`: `_after_tick()` computes `_adapter.state_hash()` on every
  iteration with nothing observing. **T-OBS-COST passes.** Idle throughput dropped from ~51k to
  **26,732 ticks/s (−45 %)** (`logs/mutations/cost_hash_every_iteration__…T-OBS-COST.log`).
- The property itself holds today. Idle at max, 60,000 ticks, 5 runs per batch, two batches:
  - parent cadfec38: median 52,032 and 51,941 ticks/s;
  - e9e7d281: median 51,123 and 51,477 ticks/s;
  - so ≈1–2 % (`logs/p_cost_idle.json`; two base runs dipped to ~21k under host noise).
- Also, the "50 Hz reader" row reads only 7–8 times during an advance of ~0.12 s (designer and my run).
  Back to back, a reader costs 37–41 % throughput: 30.4–33.3k ticks/s with 13.6–17.2k reads
  (`logs/p_more.json`).
- Fix: compare idle throughput against a recorded baseline (or against the same tree with Step 11
  observation compiled out) with a tolerance. Advance long enough (≥60,000 ticks) that the 50 Hz reader
  actually reads. Keep this mutation as the control.

**H-3. "No mutation through read endpoints" is not enforced. The static check misses common write
forms, and the runtime check sees only the canonical hash at a paused tick.**
- Static (`conformance.mjs:36-53`, `probes/p_static.mjs` → `logs/p_static.json`): **16 of 19** read-time
  writes inside `project()` give no violation:
  - writes through a node path: `game.get_node("Player").position.x = 0`;
  - loop variables (`for c in game.get_children(): c.rotation = 0`), lambda parameters;
  - a helper function in the adapter called from `project()`, and an alias of an alias;
  - `game.get_tree().paused = true`;
  - `set_physics_process(false)`, `move_and_slide()`, `hide()`, `AnimationPlayer.advance()` through a
    node path, `callv`;
  - `Input.action_press`, `Engine.set_meta`, `PhysicsServer2D.set_active`.
  The code comment calls this check "conservative"; it is neither sound nor complete.
- Runtime: T-OBS-READONLY compares `state.hash`, tick and clock around 600 reads at a paused tick. It
  cannot see a presentation or wall write, or a write whose effect shows at a later tick.
- Mutations, each passing every designer test that should catch it:
  - `readonly_exit_disabled_by_entity_read`: `game.get_node("Exit").set_deferred("monitoring", false)`
    in `entity()`, through the declared seam `node:Exit`. Passes unit observe11, unit sdk07 (static
    conformance, symbols) and **all 10** observe11 integration tests.
  - `readonly_coin_hidden_by_presentation_read`: `c.visible = false` in the presentation loop. Passes
    the same tests.
  - (A write through the undeclared `node:Notice` is caught, but only by T-ADP-SYMBOLS.)
- Effect, probe `p_exit` on `probe-wt`: one `entity.inspect exit` leaves the hash unchanged and the
  static check empty. The level is then never completed: `until level == 2` reaches **tick 1000, still
  level 1**; without the read it reaches level 2 at tick 338 (`logs/p_exit.json`).
- Fix:
  - Run read functions under a guard: compare a broader fingerprint (presentation + wall + node
    process flags) before and after each read in a test mode, and advance N ticks after a read storm
    and compare with a run that had no reads (the pattern of my `readonly_running` probe).
  - Make the static check follow adapter-local calls and treat any node-valued expression (`get_node`,
    `$`, loop variables, `get_children()[i]`) as an alias.
  - Document that it is a lint, not a guarantee.

### MEDIUM

**M-1. `state.diff` silently compares a summary or truncated kept read with a full read.**
- A kept read does not record `detail` or `truncated` (`commands.mjs:52`), and the diff reads "now" in
  full (`commands.mjs:78`).
- Probe `diff`: a kept `--detail summary` read and a kept `max_bytes 64` read, each diffed against now
  one tick later, report **10 changes** each. Examples: `player._keys 7 → null`, `player._type "object" →
  null`, `player.cooldown null → 0` (`logs/p_sessions2.json`). Nothing changed except the tick.
- Fix: keep `detail` and `truncated` in the artifact. Refuse to diff a summary or truncated read
  against a full one, or read "now" with the same detail.

**M-2. Entity ids are reused across a level change.**
- Coins are named `Coin%d` from a per-scene `coins_total` (`main.gd:109`), and the hand-off does not
  carry it.
- Probe `levelchange`: `coin:Coin0` at (200,100) in level 1, collected. In level 2 the same id is
  **found: true at (160,260)**, a different coin (`logs/p_sessions1.json`).
- OBSERVABILITY §2 promises only "never reused while it lives". An agent that remembers "coin:Coin0
  collected" is wrong after the level change, and no answer carries a scene generation.
- Fix: put a scene or attach generation in ids (`coin:2:Coin0`), or return `attach_count` and the
  scene in every entity answer and say ids are scoped to it.

**M-3. A cursor beyond `last_seq` is accepted, and the events it skips are lost silently.**
- `commands.mjs:117-120` checks only the session part of a cursor. `events.since` with `seq > last`
  answers `next_seq = seq` with no flag.
- Probe `subs.forged`: cursor `<sid>:999999` while `last_seq` = 0 → `timed_out: true, lost: 0`. After a
  dash, that cursor still gets 0 events, but `events.since` from the real `last_seq` shows
  `["dash","sfx"]`.
- A cursor kept across a session restart (or mistyped) has the same effect.
- Fix: refuse `seq > last_seq` (`E_SCHEMA`, with `last_seq` in the details).

**M-4. The redacted values are readable through another read command of the same session.**
- `session.probe` returns `user_data_dir` in clear (`runner.gd:1681`; also `session.start`,
  `gateway.mjs:222`).
- Probe `redact`: the value contains `$HOME`, and its SHA-256 prefix **equals** the `sha256_12` mask
  that `state.get diagnostic.user_dir` returns (`mask_matches_probe_value: true`).
- Absolute paths under `$HOME` also come back in error details:
  - `state.diff` `E_PATH` (`path`, `resolved`, `roots`);
  - a subscription pending at `session.stop` → `E_RUNTIME` with `log`, `log_tail`, `scan`
    (`native.mjs:132`).
- T-OBS-REDACT checks only the `state.get` answer.
- Fix: route `session.probe`/`session.start` through the same redaction (or drop `user_data_dir`
  there). Make error details repository- or home-relative.

**M-5. `max_bytes` is not a bound.**
- Over the limit, the answer becomes the one-level summary, and the summary has no size limit.
- `max_bytes: 64` returns 267 bytes, `truncated: true` (`logs/p_sessions3.json`).
- A summary of an object with 100,000 keys is 1,477,781 bytes (`logs/p_static.json`). That is over
  `max_bytes` and over the wire limit (see H-1).
- Fix: after summarising, cut keys until the answer fits, and report `keys_total` / `keys_returned`.

**M-6. Some promised bounds have no limit: subscriptions, kept reads, and the size of entity and event
pages.**
- Probe `subs.concurrent`: 300 concurrent `events.subscribe` on one session were all accepted (no cap;
  `runtime.inspect.subscriptions` = 300).
- `state.get --keep` writes a new artifact of up to 4 MiB on every call:
  - it does so under `side_effect: read`, `idempotent: true` (`commands.mjs:37-52`), so a read-only
    ceiling can fill the run folder;
  - neither the count nor the total bytes is capped.
- Entity and event pages are bounded by count only; an event's `data` is unbounded.
- Fix: cap subscriptions per session (`E_SESSION` beyond the cap); give `keep` the `capture` class
  with a per-run quota; add a byte budget to pages.

### LOW

- **L-1. Absent is reported as zero, by the reference adapter itself.** With every coin collected,
  `presentation.coin_rotation` → `present: true, value: 0` (`adapter.gd:65`; `logs/p_more.json`,
  `coins_left: 0`). `pulse_game_time` falls back to `0.0` the same way. Return
  `{"error": …}` / `null` so `present: false` holds.
- **L-2. Paging over a live set skips entities.**
  - Page 1 (`coin`, limit 1) at tick 0 = `coin:Coin0`. Coin0 is then collected.
  - Page 2 at tick 82 = `coin:Coin2`. **Coin1 is never listed** (`logs/p_more.json`).
  - Pages carry `tick` and `total`, so a careful client can notice, but it gets no cursor.
  - Offer an id cursor (`after_id`), or say so in OBSERVABILITY §2.
- **L-3. `timed_out: true` is reported when the answer was immediate because of `lost`.**
  `runner.gd:1642` sets `timed_out` from "no events". Probe: answered in 2 ms with `lost: 47, timed_out:
  true`. A related edge: when the ring is empty but `lost > 0`, `next_seq` stays at `seq`
  (`runner.gd:1614`), so a client would loop on immediate answers. Set
  `next_seq = max(seq, oldest − 1)`.
- **L-4. A tampered or malformed kept file gives `E_INTERNAL`.** Invalid JSON → `E_INTERNAL "Expected
  property name…"`. `select: {}` → `E_INTERNAL "select.startsWith is not a function"`. The content is
  trusted: no hash is checked against the descriptor that `state.get --keep` returned. Validate the
  file and verify its `sha256` (`verifyArtifact` exists).
- **L-5. A wildcard redaction is silently ignored.** The schema allows `redact: true` on `diag2.*`, but
  `redact()` (`projection.mjs:20-30`) matches exact paths only: `redact(proj,'diag2',{a:'/home/x'})` →
  0 redacted. Refuse it in T-OBS-PROJECTION, or implement it.
- **L-6. T-OBS-PROJECTION has no failing case.** Mutation `projection_check_off` (the check always ok):
  **117/117 unit tests pass**.
- **L-7. The "typed" projection is unchecked.** Declared `type`/`unit` are echoed, never compared with
  the value. `presentation.*` and `wall.*` are open subtrees with no per-field type or unit. Entity
  fields have no types. Event `tick` is a JSON number while every other tick is an int64 string.
- **L-8. The reference adapter walks every child to answer one entity page.** `adapter.gd:128-133`:
  `game.get_children()` plus a sort on every page, and `project('all')` filters all children for
  `bullets`. OBSERVABILITY §2 says "nothing walks every entity". Correct the sentence, or show the
  computed-page pattern in the reference.
- **L-9. A read during a scene change is refused, not deferred.** One `E_SESSION "reattaching"` in 703
  reads across the level change (`logs/p_sessions1.json`). There were no timeouts (p99 17 ms, max
  41 ms). Defer it to the attach, as the read deferral already does for the idle phase.
- **L-10.** No single read returns canonical and presentation values together (`all` is canonical only,
  and there is no multi-select). An agent that needs both from one tick must pause. Each answer's
  `tick` makes a mismatch detectable.

### Step 10 delta corrections (N-1..N-6)

| Item | Verdict | Evidence |
|---|---|---|
| N-1 quote-aware split | **verified** | My edge cases keep functions apart: `# """`, `'"""'`, `"\""""`, `r"\"` followed by a real block. A wall read on the closing line of a block is still found (`logs/p_static.json`). Mutation `n1_raw_toggle` (old raw count) is caught by unit N-1. |
| N-2 silence by volume | **verified with a gap (MEDIUM)** | `_hold_silence()` runs only at the start of a tick, and `_bus_audible()` is sampled right after it (`runner.gd:626-627`), so the counter can never see a change the game makes during its tick or idle phase. Planted game (`probe-tree.patch`: `_process` sets bus 0 to 0 dB every frame): at 20x headless, max headless and 20x rendered, the bus was audible at the start of **299 of 300 ticks** (`probe_audible_at_boundary`). In the rendered run the music was playing. Yet `audible_unpaced_ticks: 0` (`logs/p_audio.json`). Only `game_changes_while_silenced: 299` hints at it. Fix: re-silence at the end of the idle phase too (e.g. on `process_frame` or with a last-priority node), and sample audibility there, before the draw and the mix. |
| N-3 live particle tracking | **verified** | `node_added`/`node_removed` connected. Mutation `n3_no_node_added` is caught by present10r N-3 (assertion, not a crash). |
| N-4 first capture is evidence | **verified with a gap (LOW)** | `capture.frame` does not update `_last_captured_tick`, and its answer has no tick. After `capture.frame` at tick 30, `capture.frames` at tick 30 says `first_capture_of_tick: true, fresh_frames: 1` (`logs/p_n4.json`). |
| N-5 shader TIME by syntax | **verified with gaps (LOW)** | These helpers are missed: one returning `"float t = TIME * 2.0;"`, one building shader text over several `+=` lines, and one with `"%s = TIME;" % "COLOR.r"`. UI labels `"TIME LEFT (UV)"`, `"Step TIME: mix (fast)"` and `"COLOR TIME"` are flagged (`logs/p_static.json`). Add `float`/`void`/`;` context, or classify by the function's return use. |
| N-6 dead watchdog call | **verified** | The call is removed and the comment reworded (diff read). The D-6 block test passes in the designer's regression. |

## What holds (checked, not assumed)

- Unit 117/117. slice + clock 30/30 (no regression from the read deferral or the volume-based silence).
  observe11 + present10r **22/22** (`logs/integ1.log`; T-OBS-COST idle 51,216, reader
  51,657, trace 24,108, subscription 49,326 ticks/s; TORN 400 reads, 222 deferred, 0 torn).
  `architecture/COMMANDS.md` regenerates byte-identical. CLI help for the new commands is present.
- Snapshot consistency (probe `torn`, `logs/p_sessions1.json`): 0 torn reads at 1x (240 reads), 20x
  (2,998; 10 deferred), max (613; 304 deferred) and max with 8 reads in flight (136). During the level
  change at 1x, 703 reads saw no timeout. The deferral works.
- Running read-only: a 20x run to tick 500 with 116 concurrent reads gives the same state hash as
  without reads (`readonly_running`).
- Subscriptions: answered 42–45 ms after a 1-tick advance (6/6). 300 concurrent all answered. Stopping
  a session with one pending answers at once (`E_RUNTIME`). A cursor of another session is refused.
- Isolation: a second gateway cannot read the first's session (`E_SESSION`). A cross-session cursor →
  `E_SCHEMA`; a cross-session kept read → `E_PATH`. Events do not cross sessions.
- `state.diff` path traversal (`../../run.json`, `../../../../x.json`) → `E_PATH`. An undeclared select
  in a kept file → `E_UNSUPPORTED`.
- Undeclared paths are refused, and declared-but-absent paths answer `present: false` (except L-1).
  `runtime.inspect`, `session.get`, events and entities contain no `$HOME`.
- The CLI command log records inputs and result ids only, never results.

## Mutations (mine; `logs/mutations/`, each restored, tree clean after)

| Mutation | Test run | Caught? |
|---|---|---|
| state hash every iteration, nothing observing | T-OBS-COST | **no** (idle 26,732 ticks/s) |
| entity read disables the exit (`set_deferred` via `node:Exit`) | unit observe11, unit sdk07, observe11 integration 10/10 | **no** |
| presentation read hides a coin (loop variable) | unit observe11, unit sdk07, T-OBS-READONLY | **no** |
| presentation read shows the Notice (`get_node("Notice")`) | unit observe11 / T-OBS-READONLY: no; sdk07: yes (T-ADP-SYMBOLS, undeclared node) | only incidentally |
| T-OBS-PROJECTION always ok | all unit (117) | **no** |
| `node_added` not connected (N-3) | present10r N-3 | yes |
| triple quotes counted on the raw line (N-1) | unit clock08 N-1 | yes |

## Commands and load

| Run | Result | Load (1-min) |
|---|---|---|
| `bootstrap.sh` (npm ci + doctor) | doctor pass | 1.3 |
| `npm test` | 117/117 (`logs/unit.log`) | 1.2 |
| `node --test --test-concurrency=1 tests/integration/observe11.test.mjs tests/integration/present10r.test.mjs` | 22/22 (`logs/integ1.log`, 00:13–00:21) | 2.0–1.4 |
| `node --test --test-concurrency=1 tests/integration/slice.test.mjs tests/integration/clock.test.mjs` (the read deferral and the audio change touch these paths) | **30/30** (`logs/integ2_slice_clock.log`, 00:25–00:34, 531 s) | 1.1 → 4.9 at the end (another session's load) |
| probes `p_static`, `p_sessions` (levelchange, torn, subs, diff, redact, limits, readonly_running, isolation), `p_more`, `p_cost_idle` (wt and base-wt), `p_n4` (rendered), `p_audio` and `p_exit` (`probe-wt`) | JSON per probe in `logs/` | 0.8–2.8 |
| mutations `probes/mutate.mjs` | table above | 1.5–2.7 |

Swap was full (8191/8191 MB) throughout; it was pre-existing.

Kept: `REVIEW.md`, `probes/` (including `probe-tree.patch`, the planted N-2 volume setter and the exit write), and
`logs/` (every probe's JSON, the test logs, `logs/mutations/` with one log per mutation run). The worktrees and
the scratch `home/` and `tmp/` folders (about 600 MB of session copies) were removed. Checksums: `SHA256SUMS`.

---

## Appended: the delta re-check report (unedited)

SHA-256 of the report file: `0fbc2dd5fdf58d82b62cab0bdbe0c4a333bde80997e692c5df3233f8033ffe5f` (archive copy `~/Workspace/gamo-studio-artifacts/step11/delta/DELTA.md`)

# Step 11 delta re-check — corrections at 83e41f2d (and the Step 10 N-2/N-4/N-5 gaps)

Reviewer: the Step 11 reviewer (same context as `step11/REVIEW.md`), 2026-12-15 01:36–02:10 UTC.
Checkouts, both detached and removed at the end:
- `wt` = 83e41f2d: tests, pristine probes, and mutations (each restored; `git status` clean after).
- `probe-wt` = 83e41f2d + `probes/probe-tree.patch`, which plants:
  - volume writers that run in `_process`, through `call_deferred`, or in a tween (chosen by `PROBE_VOL`);
  - a game that frees its scene on `menu` (`PROBE_UNLOAD`);
  - Korean event data (`PROBE_BIGMARK`), a 1.2 MB Korean string field, and a root-children read;
  - the runner counter `probe_audible_at_boundary`;
  - the music write through a cached member (see H-3).

`GAMO_STUDIO_HOME`/`GAMO_STUDIO_TEST_TMP` were under this folder. I ran one Godot job at a time, killed no
process, and touched no real save folder (no Studio folder appeared under
`~/.local/share/godot/app_userdata`). Swap was full (8188–8191/8191 MB, pre-existing). The 1-minute load
was 1.4–2.1 during the suites and up to 4.5 later (another reviewer's jobs).

I did not review Step 12 (dd8beee8). One Step 12 interaction breaks a Step 11 guarantee (NEW-3).

## Verdicts

- **Step 11: met after listed non-blocking corrections.**
  - All acceptance clauses hold, re-measured:
    - torn reads: 0 at 1x, 20x and max, 8 in flight, and 17,021 `selects` reads;
    - isolation holds;
    - reads across the level change: 0 refused;
    - idle cost: 0 adapter calls;
    - ASCII answers are bounded.
  - Every original finding is resolved or partly resolved.
  - What remains is MEDIUM or LOW:
    - multi-byte answers are not bounded (H-1, M-5);
    - the cost yardstick and the read-only lint each still pass one mutation (H-2, H-3);
    - the scene-change deferral can wait forever (NEW-1);
    - Step 12's in-place load reuses event seqs (NEW-3).
- **Step 10 gaps (N-2, N-4, N-5): verified with gaps.** N-4 is verified. N-2 is verified: the counter now
  reports what the bus did. N-5 is verified for the reviewed cases. Both N-2 and N-5 keep LOW residuals.

## Findings → status → evidence

| Finding | Status | Evidence (logs in `logs/`) |
|---|---|---|
| H-1 trace unbounded; answers over 1 MiB | **PARTLY** | **Holds for ASCII:**<br>• Trace: 25,000 traced ticks leave a ring of 19,000 rows. They read in 10 pages, seq 6,001–25,000, 0 gaps, `lost` 6,000, 250 ms (`p_sessions.json` limits).<br>• No line over the wire limit.<br>**Fails for multi-byte text** (NEW-2): the runner cuts strings and event pages by *characters* (`runner.gd` `_bounded` `substr(0, bound/2)`; `_events_page` `.length()`), not bytes:<br>• a 1.2 MB Korean string field at default `max_bytes` → **`E_INTERNAL` "state.get returned 1200354 bytes; results are bounded to 1048576"**;<br>• `max_bytes 3000` → 4,512 bytes;<br>• Korean event data: `events.since` limit 150 → `E_INTERNAL` (1,127,733 bytes), limit 1000 → `E_INTERNAL` (1,929,978 bytes); `events.tail` limit 1000 → `E_INTERNAL` (`p_planted1.json`, `p_internal.json`).<br>The wire `LineDecoder` counts UTF-16 units, not bytes, so these 1.2–1.9 MB lines pass it and fail later in the registry. |
| H-2 cost test blind | **PARTLY** | **Caught now:** the reviewer's always-on hash, by the adapter read counter (`idle read calls … hashes 60035`).<br>**The throughput yardstick alone would not catch it:** idle 25,500 vs one hash per tick 16,903 = **1.51× > 1.4×**.<br>**A runner-side cost passes:** mutation `cost_runner_busy_loop` (150 GDScript adds per iteration, no adapter call) brings idle to **42,324** vs 49,670 unmutated (−15 %), and **T-OBS-COST passes** (`mutations/cost_runner_busy_loop__…`).<br>The counter is the reference adapter's (`read_counts`); other adapters answer `null`. |
| H-3 read-only lint and runtime test | **PARTLY** | **Caught now:**<br>• all 19 forms of the review (`p_static_delta.json` review19);<br>• the exit and coin mutations, by the unit lint, sdk07 and T-OBS-READONLY-RUN.<br>**Still missed by the lint** (9 of 10 further forms): a node cached in `attach()` and written in a read; an alias returned by a helper; `game.get("player")`; a ternary alias; a tween held in a variable; `Callable(self,"_touch").call()` / `self.call("_touch")`; a line continuation; `instance_from_id`.<br>**Mutation `readonly_music_via_cached_member`** (`_music_ref = scene.music` in attach; `_music_ref.stop()` when `wall` is read):<br>• passes unit observe11 6/6, sdk07 6/6, and T-OBS-READONLY + T-OBS-READONLY-RUN 2/2;<br>• effect, rendered at 1x: music_playing `true,true,true` without it and `false,false,false` with it (`p_music_*.json`).<br>T-OBS-READONLY-RUN compares hashes and 2 frames, so wall/audio writes are invisible to it.<br>**False positives** (NEW-4):<br>• a `Vector2` copy (`var pos = game.player.position; pos.x = …`) is flagged;<br>• engine methods whose names a game also defines are flagged as "game method not declared a query" — `game.events.size()` / `.is_empty()` when the game defines `size`/`is_empty`;<br>• the repository's games define such names: momonium `size, is_empty, has, count, …`; quadrillion-corn `has, count, value, level, snapshot`; popcorn-glory `has, find, …`. |
| M-1 diff of summary/truncated reads | **RESOLVED** | • `state.keep` is capture-class (refused under a `read` ceiling: `E_PERMISSION`) and takes no `detail` (`E_SCHEMA`).<br>• A full kept read diffed one tick later → exactly `["tick"]`. |
| M-2 ids reused after a level change | **RESOLVED** | • Answers carry `generation` and `scene`.<br>• `coin:Coin0` asked with level-1 generation in level 2 → `found:false, scene_changed:true`.<br>• Without `generation`, the old reuse remains (opt-in, documented).<br>• LOW residual: `after_id` takes no generation. |
| M-3 cursor past last_seq | **RESOLVED** (but see NEW-3) | `<sid>:999999` → `E_SCHEMA` for both `events.subscribe` and `events.since`. |
| M-4 private paths | **RESOLVED** | No `$HOME` in `session.probe`, `session.start`, `selects`, a truncated private string (masked), `state.diff` errors, or stop-with-pending-subscription details. `user_data_dir` = `<studio-home>/runs/…`. |
| M-5 max_bytes not a bound | **RESOLVED for ASCII, PARTLY overall** | `all` at 64 → `{}` (2 bytes, `keys_total` given; the 64-byte reserve leaves nothing). Multi-byte: see H-1. |
| M-6 caps | **RESOLVED** | • 300 concurrent subscriptions → 64 accepted, the rest `E_SESSION`.<br>• Keep quota present.<br>• Page cut by characters: see H-1. |
| L-1 absent as zero | **RESOLVED** | `coin_rotation` absent when no coin (T-OBS-PRIVATE; my torn probe sees no zero). |
| L-2 paging skips | **RESOLVED** | `after_id` (T-OBS-ROTATE). |
| L-3 timed_out / next_seq | **RESOLVED** | A stale cursor with a kinds filter → `timed_out:false, lost:47, next_seq:303`. |
| L-4 tampered kept file | **PARTLY** | • Malformed → `E_SCHEMA`; an edited file → `E_CHECK_FAILED`.<br>• But the checksum is stored inside the same file: an edit that recomputes `state_sha256` is **accepted** (`player.x` 12345 shows in the diff, `p_sessions.json` diff).<br>• Verify against the descriptor sha256 returned by `state.keep` instead. |
| L-5 redacted wildcard | **RESOLVED** | `projectionProblems` refuses `diag2.*`. |
| L-6 T-OBS-PROJECTION untested | **PARTLY** | Mutation `projection_check_off` (the `staticConformance` check always ok): **124/124 unit pass**. The new unit test calls `projectionProblems()` directly, so nothing tests that conformance uses it. |
| L-7 types unchecked | accepted (documented, not enforced) | — |
| L-8 doc | **RESOLVED** | OBSERVABILITY §2 corrected. |
| L-9 read during scene change | **RESOLVED for real scene changes; introduced NEW-1** | Level change at 1x: 703 reads, **0 errors**, 1 deferred, max 44 ms. |
| L-10 one-tick multi-read | **RESOLVED** | `selects ['tick','presentation']` at max: 17,021 reads, 0 torn, 0 tick mismatches. |
| N-2 volume writer | **RESOLVED (LOW residual)** | `_process` writer at 20x: `probe_audible_at_boundary` **0** (was 299); the counter says 300.<br>Writers that run after the late node:<br>• `call_deferred`: boundary 300 headless and 300 rendered, counter 299;<br>• a tween: 150 / 150.<br>These are still heard for the rest of each frame, but now counted. The docs' "silenced within the frame" holds for `_process` writers only.<br>Mutation `n2_no_late_node` is caught. |
| N-4 capture.frame | **RESOLVED** | Rendered: `capture.frame` at tick 30 → `first_capture_of_tick:true`; a later `capture.frames` of tick 30 → `false, fresh_frames 0` (`p_n4.json`). |
| N-5 shader TIME | **RESOLVED (LOW residual)** | • The three missed helpers are found, and the three labels are no longer flagged.<br>• Still missed: TIME alone in a string (`c += "TIME"`).<br>• Newly flagged: labels such as `"Best (TIME): %d"` and `"Time: … (TIME)"` (harmless: they need a classification). |

## New findings

**MEDIUM**

- **NEW-1. With no scene attached, a read now waits forever, and the deferral list and its counter grow
  without bound.**
  - Where: `runner.gd:1226` defers every read while `_attached_scene == null`, and re-defers it on every
    iteration.
  - Probe `unload`: a game that frees its scene (and adds none) answered three reads, each `E_TIMEOUT`
    after 10 s. Then:
    - `deferred_reads_pending: 3`;
    - `reads_deferred: 5,262,270` (counted again every iteration);
    - clock commands answer `E_SESSION` "reattaching" at the same moment.
  - Before the fix, these reads got an immediate `E_SESSION`.
  - Fix:
    - defer only while a scene change is pending (`_adapter.barrier()` or a scene that is not ready yet);
    - cap the deferral by time (e.g. 2 s, then `E_SESSION`) and by count;
    - count a read once.
- **NEW-2. Bounds are measured in characters where they must be bytes (H-1, M-5).**
  - `_bounded` cuts strings with `substr(0, bound/2)`, and `_events_page` adds `.length()`.
  - `_events_tail` has no byte bound at all.
  - Korean data, the norm for this repository's games, gives `E_INTERNAL` instead of a truncated answer.
  - A single event larger than ~835 K characters gives a page with 0 events, `next_seq = seq`,
    `truncated: true`: the cursor can never pass it.
  - Fix:
    - measure `to_utf8_buffer().size()` everywhere and cut strings by bytes;
    - bound `_events_tail`;
    - return an oversized single event as a stub (`{seq, kind, oversized: true}`).
- **NEW-3 (Step 12 interaction). An in-place `snapshot.load` rewinds `event_count`, so seqs name
  different events, and a cursor from the abandoned timeline silently skips the new one.**
  - Probe `p_snapseq` (`p_snapseq.json`):
    - after load, `last_seq` is 3; `generation` is unchanged (1 → 1);
    - seqs 4–8 were `mark` events at ticks 6–14 before the load, and are `dash, sfx, mark, …` after it;
    - the cursor 8 from before the load is refused at first (`E_SCHEMA`);
    - once new events pass 8, it is **accepted** and returns seq 9–13 with **`lost: 0`**, skipping the
      new timeline's dash.
  - Fix: give event answers an epoch that a restore bumps, and refuse a cursor whose epoch is old
    (`cursor = <session>:<epoch>:<seq>`). Or restore `event_count` but never reuse seqs.
  - This belongs to the Step 12 review, but it breaks Step 11's "no event lost silently".

**LOW**

- **NEW-4.** Read-only lint false positives (the `Vector2` copy; game function names that shadow engine
  methods; evidence in the H-3 row). These will hit the momonium and quadrillion-corn adapters. Fix:
  treat value-typed members as copies, and flag a game method only when its receiver is a game node, not
  a container returned by a member.
- **NEW-5.** `StudioLateFrame` is a root child after the game's main scene:
  - `root.get_children()` = `["Main", "StudioLateFrame"]`;
  - so `root.get_child(root.get_child_count() - 1) == current_scene` is **false** (`p_planted1.json`);
  - the classic "last root child is the current scene" idiom breaks, but only until the first scene
    change;
  - no game in this repository uses it; run it on the Web once (not checked here).
  - Fix: add it as an internal child (`add_child(n, false, Node.INTERNAL_MODE_BACK)`) so the game never
    sees it.
- **NEW-6.** `trace.get` with `since` past the last row is answered (`next: 999999999`), unlike events
  (M-3). `_trace["lost"]` is written but never read: mutation `trace_lost_not_counted` passes
  T-OBS-TRACE, an equivalent mutation, because `lost` is derived from the oldest seq.
- **NEW-7.** The resolution table cites `fix11_run1.log` (21/28 pass) and `fix11_run2.log` (7/9) as its
  runs. The passing evidence is `regress_fix11.log` (unit 124/124, integration 118/118). My own runs
  confirm 124/124 and 28/28.
- **NEW-8.** The kept-read quota counts files with `readdirSync` before each write, so concurrent
  `state.keep` calls can pass it together. This is bounded by the request rate.

## Mutations (mine; `logs/mutations/`, each restored, tree clean after)

| Mutation | Test | Caught? |
|---|---|---|
| state hash every iteration (review H-2) | T-OBS-COST | yes, by the adapter counter only (yardstick ratio 1.51) |
| runner busy loop, −15 % idle | T-OBS-COST | **no** |
| entity read disables the exit | unit observe11, sdk07, T-OBS-READONLY-RUN | yes (all three) |
| presentation read hides a coin | same | yes (all three) |
| wall read stops music via a member cached at attach | unit observe11, sdk07, T-OBS-READONLY(-RUN) | **no** |
| T-OBS-PROJECTION check always ok in `staticConformance` | all unit (124) | **no** |
| no late node (N-2) | present10r "Step 11 review of N-2" | yes |
| `_seq_known` off (M-3) | T-OBS-ROTATE | yes |
| no deferral during a scene change (L-9) | T-OBS-ROTATE | yes |
| trace drops not counted | T-OBS-TRACE | no (equivalent: the counter is unread) |
| subscription cap off (M-6) | T-OBS-PRIVATE | yes |

## Commands and load

| Run | Result | Load (1-min) |
|---|---|---|
| `bootstrap.sh`; `npm test` | doctor pass; **124/124** (`unit.log`) | 1.4 |
| `node --test --test-concurrency=1 tests/integration/observe11.test.mjs tests/integration/present10r.test.mjs` | **28/28** (`integ1.log`, 01:37–01:42). T-OBS-COST: idle 49,670, one hash per tick 24,425, reader 48,334 (88 reads), subscription 47,164 ticks/s. TORN: 0 of 400. READONLY-RUN: 400 ticks equal. | 2.0 → 2.1 |
| `p_static_delta` (lint, N-5, game names) | `p_static_delta.json` | — |
| `p_sessions_delta` (levelchange, torn, torn_selects, subs, diff, redact, limits, readonly_running, isolation) | `p_sessions.json`, `p_sessions_isolation.json` | ~2 |
| `p_planted` (big_text, big_events, unload, root_children, volume ×4 incl. one rendered), `p_internal`, `p_snapseq`, `p_n4` (rendered), `p_music` (rendered, control and planted) | JSON per probe | 2–4.5 |
| `probes/mutate_delta.mjs` | table above (`mutations.json`, `mutations.err`) | 3.0–4.5 (another reviewer active) |

Not run: `slice` + `clock`. The designer's `regress_fix11.log` covers them (118/118). The Web path of the
late node was not run.

Kept: `DELTA.md`, `probes/` (including `probe-tree.patch`) and `logs/`. Checksums: `SHA256SUMS`. The
worktrees and the scratch `home/` and `tmp/` were removed.
