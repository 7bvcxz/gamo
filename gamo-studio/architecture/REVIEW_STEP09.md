# Step 09 — independent review and resolution (with a check of the Step 07/08 corrections)

A fresh agent context reviewed Step 09 (`50b24305` and the scheduler parts of `ba759b8b`) from its own
clean checkout (unit 111/111, integration 42/42), with probes and mutations, and verified the
corrections made after the Step 07 delta re-check and the Step 08 review. Archive (55 files, verified
55/55): `~/Workspace/gamo-studio-artifacts/step09/review/`. Verdicts: **Step 09 not met** (1 BLOCKER,
2 HIGH, 5 MEDIUM, 5 LOW); **Step 07/08 corrections verified with gaps** (G-1..G-4). The report is
appended unedited.

## Resolution

Mutations of the fixes (`~/Workspace/gamo-studio-artifacts/step09/mutations_fix09.txt`): B-1, H-1, H-3 (the test did not finish in 900 s), M-1 and M-5 (after the deterministic hook) each caught.


| Finding | Fix | Test |
|---|---|---|
| **B-1** `degrade` kept an unbounded debt and repaid it in a burst (15,187 ticks/s for 250 ms at a requested 20x) | a bound always exists: the one set with `--debt-bound-ticks`, else 100 ms of ticks at the requested speed (at least 2). Past it, `degrade` drops the backlog of wall pacing (a re-base, counted in `debt_rebased_ticks_total` and `overrun.degraded`), so the clock runs at the achievable rate and never repays more than the bound in a burst. Ticks are never dropped | sched09 `Step 09 review B-1, H-1, M-2` (debt ≤ bound under a 25 ms load at 20x; after the load ends < 1.6× 1,200 ticks/s) |
| **H-1** a tripped `fail` was bypassed by `time.resume` | resume is refused with `E_CLOCK_OVERRUN` until `time.set --overrun` resets the policy | same test |
| **H-3** `input.batch` blocked the runner (O(n² log n): each entry re-sorted the queue; 2,000 taps ≈ 10 s, the watchdog could end the session, a timed-out batch was applied anyway) | inputs are inserted by binary search; the watchdog counts inbound silence (stamped after each request is handled) | sched09 `Step 09 review H-3` (10,000 entries; the batch answers in well under 3 s; reads keep answering; the session runs on) |
| **M-1** pause and speed changes waited behind a running advance (`E_TIMEOUT`, then applied later) | clock controls (`time.set`, `time.pause`, `time.resume`) bypass the per-session mutation queue and act at the next tick boundary; a pause during an advance ends it there (`stopped_by: paused`) | sched09 `Step 09 review M-1` (a speed change and a pause each answered < 1 s during a 20x advance; the advance continues at 1x, then stops at the paused tick) |
| **M-2** `fail` without a bound never tripped | the default bound (B-1) | sched09 `B-1, H-1, M-2` |
| **M-3** acceptance "exact known collision/action result at the same tick" under overload had no test | fire, dash and the bullet hits under a 15 ms load at 20x (degrade and fail) equal step mode, hash included | sched09 `Step 09 review M-3` |
| **M-4** the support matrix omitted measured limits | added: Web 1x 0.75–0.83x, Web at "20x" 1.0x, rendered max with and without `draw_hz`, rendered 20x without `draw_hz` at 640×360, read latency bounded by one tick | SCHEDULER.md |
| **M-5 / G-1** T-CLK-COMMIT could no longer fail (a same-speed `time.set` no longer re-bases) | the storm alternates 5 and 4.99; and because the storm's timing decides whether a re-base lands between a commit and its tick, a test hook (`rebase_window`) now re-bases in exactly that window after every commit | clock `T-CLK-COMMIT` — the pre-Step-08 decision fails it ("dashes at []"); with the storm alone it did not (`step09/mutations_fix09.txt`) |
| L-1 the bullet comment was false at 30 Hz | corrected; a phase sweep shows the 30 Hz bullet tunnels for some firing positions and that step and 20x agree for every position | sched09 `Step 09 review L-1` |
| L-2 `draw_hz` silently ignored on headless and Web | the `time.set` answer warns | (code) |
| L-3 the trip check read the previous iteration's debt | `_check_overrun` computes the current debt first | (code; B-1 test) |
| L-4 substeps not evaluated; capability levels only in prose | Godot's own catch-up measured under the game's driver (steps per frame within `max_physics_steps_per_frame`, the rest dropped); `session.probe` returns the adapter's capability levels | sched09 `Step 09 review L-4` |
| L-5 a garbled comment in the runner | fixed (earlier insertions had moved declaration comments) | — |
| G-2 no test for the four census idioms | each planted in the census unit test | unit `T-ADP-CENSUS` |
| G-3 the M-3 window mutation keyed on wall time is not caught | by design: the window no longer depends on wall time (stated in REVIEW_STEP08) | — |
| G-4 the two L-D2 lint forms not in a fixture | added | unit `T-CLK-LINT` |

---

## Appended: the reviewer's report (unedited)

SHA-256 of the report file: `bcadf7a606d4c9974b6d2ed6a72ab32691d26435191ed8523dfaa1cacb7d845e`

# Independent review — GAMO Studio Step 09 (#205), and verification of the Step 07/08 corrections

Reviewer: independent; I did not write this code. Reviewed: `ba759b8b` (= `origin/main`). Step 09 is
`50b24305`, and the Step 07/08 corrections are `ba759b8b`. I used my own detached checkouts under
`/home/merti/Workspace/gamo-studio-review/step09/`: `wt` for the suites and probes, `wt-mut` for
mutations. Both were removed at the end; recreate one with
`git -C ~/Workspace/gamo worktree add --detach <dir> ba759b8b`. Node v24.20.0, Godot
4.7.stable.official.5b4e0cb0f. Line numbers are in `gamo-studio/` at `ba759b8b`.

I took nothing on trust: not the designer's numbers, not the resolution tables, not the mutation logs.
Every row below cites my own run unless it says "designer's log" or "read" (code reading only).

## 1. Verdicts

**Step 09 (#205): not met.**

What holds, and is well tested:
- No tick was dropped under any load I tried. The game's clock equalled the scheduler tick in every run.
- Step mode, 1x–20x, max and 25/60 ms overload all gave the same action ticks, the same collision tick and
  the same state hash.
- Every iteration runs one physics step of the fixed dt.
- The 30 Hz reference at 20x runs 600 ticks/s while drawing about 57 frames/s.
- The measured numbers in SCHEDULER.md reproduce within 2 %.

What fails is the overload clause:
- **B-1**: the default `degrade` keeps unbounded debt and repays it in a burst at about 12x the requested
  rate.
- **H-1**: `time.resume` bypasses a tripped `fail` policy.
- **H-3**: a schema-legal `input.batch` blocks the runner for tens of seconds. It answers `E_TIMEOUT` but
  is still applied, and in one run the runner's own watchdog ended the session.
- **M-3**: the acceptance clause "overloaded test demonstrates … exact known collision/action result"
  has no test. The behaviour holds in my probe.

**Step 07/08 corrections (`ba759b8b`): verified with gaps.**

Every row is fixed in code and its test passes. Mutations: 7 of my 8 were caught. The 8th exposed gap G-1.

Gaps:
- **G-1**: the M-2 fix left T-CLK-COMMIT unable to catch the bug it was written for.
- **G-2**: no test covers the four census idioms of M-D1.
- **G-3**: M-3's window-over-wall-time mutation is not caught. The designer states this is by design.
- **G-4**: L-D2's two lint forms match the patterns but are not in a unit fixture.

## 2. Commands and load

Every run used `GAMO_STUDIO_HOME=…/step09/home` (mutations: `home-mut`) and
`GAMO_STUDIO_TEST_TMP=…/step09/tmp`.

Host conditions:
- Swap was 8191/8191 MB used for the whole session. This was pre-existing (see `~/Workspace/tools/memory/STATUS.md`).
- Available memory was 17.9–19.2 GB.
- The designer's own suite was running at times: the heavy lease showed their `gamo-studio-home` imports and
  Web browser.

| UTC | Command | Result | Load (1 min) |
|---|---|---|---|
| 20:16 | `gamo-studio/bootstrap.sh` | doctor `ok: true`, exit 0 (`evidence/bootstrap.txt`) | 1.4 |
| 20:17 | `npm test` | unit **111/111** (`evidence/unit.txt`) | 1.6 |
| 20:17–20:31 | `node --test --test-concurrency=1 tests/integration/sched09.test.mjs tests/integration/clock.test.mjs tests/integration/slice.test.mjs tests/integration/web.test.mjs` (rendered case under Xvfb via `xvfb-run`) | **42/42 pass**, 840 s (`evidence/integration.txt`, `load_integration.txt`) | 2.1 → 4.4 |
| 20:23–20:42 | probes A, B, C (+C2–C4), D, E, F, G, H (§6) | below | 1.1–3.1 |
| 20:36–20:41 | 9 runner mutations (`probes/run_mutations.sh`) and 2 Web export mutations (`probes/run_mutation_web.sh`), each in `wt-mut`, reverted after (tree clean) | §5 | 1.0–2.5 |

No timing assertion failed, so no timing rerun was needed. One probe result depended on load, and I report
both runs (H-3): a 2000-tap batch took 9.96 s alone and more than 10 s with concurrent reads.

The only processes I stopped were my own: one probe of mine spun after its session had died
(`pc2_batch.mjs`, pid 1628413). The designer's concurrent session was not touched.

## 3. Requirement and acceptance table (issue #205)

The last column answers: would a test fail if this were broken?

| # | Requirement / acceptance phrase | Status | Evidence | Would a test fail? |
|---|---|---|---|---|
| R1 | Bounded scheduler for normal real-time, exact QA ticks, rendered accelerated and headless max modes | PARTLY | All modes exist and run (realtime, EFS/step, rendered with `draw_hz`, max). "Bounded" fails: `degrade` debt is unbounded (B-1) | modes yes; bound no |
| R2 | Preserve fixed dt and stable ordering | MET | Probe D: physics frames = iterations (3603/3603 rendered at 20x; 604/604 headless). Probe A5: same events and hash under overload. T-CLK-ORDER passes | yes (T-CLK-ORDER, T-PHY-STEP) |
| R3 | Never multiply the physics step | MET | `--fixed-fps` gives one step per iteration (D1). `Engine.time_scale` is guarded (T-CLK-GUARD). Probe E: Godot 4.7 `PhysicsServer2D/3D` bind no `step`; only `PhysicsServer2DExtension._step` (a custom-server virtual) exists | yes (T-CLK-GUARD, T-CLK-TIMESCALE) |
| R4 | … or silently drop ticks in QA | MET | tick = game clock in every probe (A1–A5, C4, D1–D4) and in every suite run | yes: MS4 (drop a tick when behind) caught |
| R5 | When overloaded, retain bounded debt/backpressure or stop with explicit failure | **NOT MET** | `degrade` (default): debt 3,465 after 3 s, repaid at 15,187 ticks/s (B-1). `fail`: stops at a boundary, but `time.resume` runs on unbounded (H-1). `fail` without a bound never stops (M-2) | `fail` trip: yes (MS1, MS3 caught); bound, burst and bypass: no |
| R6 | Report actual speed rather than target | MET | effective speed per segment, window, session and request. The Web warns. During B-1's burst the window honestly reported 63–78x | yes (T-CLK-RATE, OVERLOAD degrade band) |
| R7 | Distinguish normal production lag policy | MET | realtime under 50 ms a tick: 19.9 ticks/s (this run). CLOCK §12; `session.verdict` NOT-MEASURED for realtime | yes (`perS < 30`) |
| R8 | Godot native physics: evaluate manual stepping/substeps and actual engine constraints via tests | PARTLY | Manual stepping: probed, and the probe is right (E). Engine constraints: 8 steps a frame, time_scale tunnelling. **Substeps** (physics at k × the game rate): not evaluated anywhere (L-4) | `physics_step_api` asserted; substeps no |
| R9 | Capability levels exact deterministic / tolerance-limited / unsupported; no fabricated equivalence | PARTLY | Levels stated in SCHEDULER.md, and no tolerance claim. Two matrix cells and one row were never measured (M-4). Levels exist only in prose, not in `session.probe` or the manifest | prose only |
| R10 | Tick-addressed input transitions and actions | MET | T-INPUT-GESTURE-*, T-INPUT-EVENT-HANDLERS pass. A5: dashes at 10/50/90/130 under 25 and 60 ms ticks | yes, except the re-base path (G-1) |
| R11 | Collisions / fast projectiles / no tunnelling | MET (equivalence); doc wrong | T-PHY-PROJECTILE: 61 at 60 Hz in all modes, 41 at 30 Hz. B1: speed switched 1x→20x→1/4→max mid-flight, still hit at 61. B2: a 30 Hz bullet fired 6 px further right **tunnels**, in step and at 20x alike (L-1) | yes for the tested phase |
| R12 | Speed switch mid-action | PARTLY | Free-running switches mid-dash (T-CLK-TRANSITION) and mid-flight (B1) are exact. During a `time.advance` a switch is impossible: it is queued, answered `E_TIMEOUT`, then applied when the advance ends (M-1) | free-running yes |
| R13 | RNG / event sequencing | MET | T-CLK-ORDER, T-LOOP-EQUIV pass. A5: same hash (seeded sparkles included) at 0.656x and 0.276x effective | yes |
| R14 | Workload / burst budgets | **NOT MET** | No budget is defined. `input.batch` at 2,000 of its 10,000 allowed taps blocks the runner ≥10 s (H-3). The debt repayment burst is unbounded (B-1). A 10 M-tick `max` advance cancels in 42 ms at a boundary (C4: good) | no |
| R15 | Responsiveness while advancing | PARTLY | Reads during a max advance: p50 0.3 ms, p95 0.4 ms (reproduced). With a 200 ms tick: 200 ms (C3). Fully blocked by a batch (H-3). Control commands wait behind an advance (M-1) | reads at max yes |
| R16 | Exact simulation step vs actual rendered frame step distinct | MET | `render.frames_drawn` / `iterations` / `tick`. D1: 175 drawn vs 3,600 ticks | yes: MS2 (draw every iteration) caught |
| A1 | 30 Hz at 20x = 600 ticks/s (60 fps ≈ 10 ticks/frame), measured on the reference | MET | 600 ticks/s headless and rendered; 170 frames drawn in 3.0 s (56.7/s), 10.59 ticks/frame. Same numbers as SCHEDULER.md | yes (MS2) |
| A2 | Overloaded test: no missing ticks | MET | T-SCHED-OVERLOAD; A1–A5 | yes (MS1, MS4) |
| A3 | Overloaded test: exact known collision/action result at the same tick | **PARTLY** | Holds: A5 gives fire 20, hit 57, dashes 10/50/90/130, the same hash as step mode at 25 and 60 ms a tick. But T-SCHED-OVERLOAD checks no action or collision (M-3) | **no** |
| A4 | Honest measured limits | PARTLY | Every listed number reproduces (§3a). Omissions and unmeasured cells: M-4 | numbers: diagnostics only |
| A5 | Native / browser / headless support matrix | PARTLY | Exists (SCHEDULER.md). Gaps: M-4 | — |

### 3a. SCHEDULER.md numbers against my runs

| Claim | Mine | OK? |
|---|---|---|
| 60 Hz 20x headless 19.99x | 19.992x (slice NODROP/RATE) | ✓ |
| 30 Hz 20x: 600 ticks/s headless and rendered; 170 frames in 3.0 s; 10.6 ticks/frame | 600 / 600; 170; 10.59 | ✓ |
| rendered 60 Hz 20x "yes with draw_hz 60" (no number) | 1,200 ticks/s, 58.3 drawn/s, 20.6 ticks/frame. Also 19.89x **without** `draw_hz` at 640×360 (1,194 drawn/s) | ✓, unquantified |
| `max` 59,045 ticks/s headless | 57,780 (963x) | ✓ (−2 %) |
| rendered `max` "bounded by drawing unless draw_hz caps it" (no number) | 1,443 ticks/s at `draw_hz` 0; 13,133 at `draw_hz` 60 (probe G) | ✓, unmeasured in the doc |
| reads p50 0.2 / p95 0.4 ms during max | 0.3 / 0.4 | ✓ (cheap tick only: C3) |
| Web round trip p95 17 ms; Web "20x" = 1.0x | 16.98 ms; 1x | ✓ |
| Web at 1x (not in the matrix) | **0.75x** (designer's own web test diagnostic, this run) | omitted |
| overload degrade 0.65x; fail tripped at 83, 58 behind | 0.656x (A5); 83, 58 | ✓ |
| realtime 19.9 ticks/s | 19.9 | ✓ |
| autosave 360/game hour; 0.1 and 2.0 writes per wall s | 360/360; 0.1 / 1.999 | ✓ (one save versus four) |

## 4. Step 07 delta and Step 08 corrections — verification

| Row | Status | Evidence (mine unless marked) | Can its test fail? |
|---|---|---|---|
| 07 **N-1** event-driven handlers | RESOLVED | slice T-INPUT-EVENT-HANDLERS passes. MV2 (parse before unpausing) → `engine-fixed-step 1: []` | yes |
| 07 **N-2** stop during a cold Web export | RESOLVED | web H-4 passes. My MW1 (export without the signal) is **caught 2/2**: "a stop 150 ms into a 2284 ms export took 2175 ms". The designer's log shows the same mutation passing twice, then caught; those earlier lines predate the rewritten test | yes |
| 07 **N-3** leaving realtime ran a tick | RESOLVED | slice N-3 passes. MV3 → "a tick ran after the reply" | yes |
| 07 M-D1 census idioms | RESOLVED, **gap G-2** | Probe F: `connect("sig", f)`, `Callable(other, "m")`, `call("m")`, `tween_callback(f)` all found; an unreferenced function is not. No unit test plants these four forms (`grep` of `tests/unit`) | **no** |
| 07 L-D1 token / runner driven behind the gateway | RESOLVED (stated) | THREAT_MODEL.md:67. The verdict compares the runner's mode with the gateway's (`features/session/commands.mjs:89-92`) | read |
| 07 L-D2 `get_process_frames`, `set("process_mode", 3)` | RESOLVED, **gap G-4** | Both match `timepatterns.mjs`, as does `set_process_mode(3)` (`evidence/pf_lint_ld2.txt`). The unit fixture has neither form | partly |
| 07 L-D3 realtime late inputs | RESOLVED (stated) | CLOCK §11 "Realtime records late inputs" | read |
| 08 **H-1** advance counted a prior tick | RESOLVED | clock H-1 test passes (25/25); `runner.gd:650`. Designer's log: mutation caught (not re-run by me) | designer's log |
| 08 **H-2** hidden time while running / across reload | RESOLVED | MV4 (no pre-tick check) → "hidden 1" for 10 seeded. Re-attach check at `runner.gd:438-447` | yes |
| 08 M-1 guard | RESOLVED | test passes. Designer's log: three mutations caught (not re-run) | designer's log |
| 08 **M-2** re-base dropped the partial tick | RESOLVED, **regression G-1** | Storm at 1x: 59.9 / 59.2 ticks/s. But T-CLK-COMMIT now storms the *same* speed (`clock.test.mjs:159`), which no longer re-bases. MV1b reintroduces Step 08's bug: a re-base discards a committed tick whose inputs are already parsed. **T-CLK-COMMIT, T-CLK-TRANSITION and M-2 all pass.** Probe H shows the mutation is real: with re-basing changes 5 ↔ 4.99, the dash at tick 20 is lost (9 of 10 dashes); unmutated, 10 of 10. MV1 (discard every commit) is caught only by M-2's rate (0 ticks/s) | **no** for the property |
| 08 M-3 effective speed | RESOLVED, **gap G-3** | test passes. Designer's log: the window-over-wall-time mutation is not caught (argued by design) | partly |
| 08 M-4 lint false negatives | RESOLVED | unit T-CLK-LINT asserts each form (`clock08.test.mjs:72-81`) | yes |
| 08 L-1 stale audit | RESOLVED | Regenerating at `ba759b8b` gives a byte-identical body (`evidence/audit_regen_diff.txt` empty) | — |
| 08 L-2 mutation count | RESOLVED | Progress.md:65 "5 of 7 caught" | — |
| 08 L-3 SYSTIME wording | RESOLVED | The test title now says "the engine's system clock in the game process is the host's" | — |
| 08 L-4 `max` as capability | RESOLVED | Probe G: manifest speeds `[1,10,20]` → `max` is `E_UNSUPPORTED`; `3` runs with `speed_verified: false` | code (no test) |
| 08 L-5 schema check | RESOLVED | `clock08.test.mjs:109-116` validates with Ajv; a short reason fails | yes |

## 5. Findings

### BLOCKER

**B-1 — `degrade` (the default policy) keeps unbounded debt and repays it in a burst.**

This contradicts both the issue ("retain bounded debt/backpressure") and CLOCK §4/§12 ("keep running at the
achievable rate").

Code: `runner.gd:604-610` (`_due` has no cap), `:392-397` (a tick is due whenever `_due > 0`), `:707-713`
(`_pace` sleeps only when ahead).

Shown by probe A3:
- 20x free-running under a seeded 25 ms tick: `debt_ticks` 3,465 after 3 s. It grows linearly without limit.
- The moment the load ended, the clock ran **15,187 ticks/s** for about 250 ms. That is 12.7 times the
  1,200 ticks/s requested.
- `effective_speed_window` read 63–78x for one second, then settled at 20x.
- A long overload therefore turns into a catch-up run of up to the engine maximum (≈ 960x here), lasting
  as long as the deficit. A requested 20x silently becomes several hundred x.
- No tick is dropped (good). But the deficit is never bounded or reported as voided, and the user gets no
  speed they asked for.

Fix: in `degrade`, cap the debt. Past `debt_bound_ticks`, or a default such as one second of ticks, re-base
and add the excess to `debt_rebased_ticks_total` (§10.2 already requires every voiding to be reported).
State it in CLOCK §4. Test: after the load ends, ticks/s stays within about 10 % of the requested rate
within 100 ms, and the debt never exceeds the cap.

### HIGH

**H-1 — A tripped `fail` policy is bypassed by `time.resume`.**

Code:
- `runner.gd:974-981`: `clock.resume` does not check `_overrun_tripped`.
- `:551`: `_check_overrun` returns at once once tripped.
- Only `_clock_advance` refuses (`:1153`).

Shown by probe A1:
- Tripped at tick 3: `E_CLOCK_OVERRUN`, paused at 3. This is correct.
- Then `time.resume` with no reset: 2 s later the clock was at tick 82, `debt_ticks` 2,294, policy still
  `fail`, `tripped_at_tick 3`. The clock ran on with no bound and no error.
- `time.step` was refused, as documented.
- A2 (after a reset): a free-running `fail` clock does stop at a boundary (tick 87). The only notice is a
  runner `overrun` event; nothing reaches a request.

Fix: refuse `clock.resume` with `E_CLOCK_OVERRUN` while tripped, or re-arm the check on resume. Test: trip,
then resume, and assert a refusal or a stop within the bound.

**H-3 — `input.batch` blocks the runner. It answers `E_TIMEOUT` while still applying the batch, and can end
the session.**

Code:
- `_input_batch` calls `_schedule` once per entry (`runner.gd:1204`).
- `_schedule` re-sorts the whole queue each time with a GDScript lambda (`:813-817`), so a batch costs
  O(n² log n).
- `_last_link_ms` is stamped before a request is handled (`:867`). `_watchdog` (`:882-887`) then sees the
  handling time as link silence.

Measured, taps of `dash` (two entries each; the schema allows 10,000 inputs), runner blocked for:

| Taps | Blocked for |
|---|---|
| 500 | 0.48 s (a concurrent read waited 467 ms) |
| 1,000 | 2.16 s |
| 1,500 | 6.3 s |
| 2,000 | 9.96 s alone; more than 10 s with concurrent reads |
| 3,000 | about 24.6 s |

What else happened:
- At 2,000 taps with concurrent reads, the batch and every concurrent read returned `E_TIMEOUT` (C1).
- In one 2,000-tap run the runner logged "watchdog: no gateway link for 10000 ms; quitting" and the session
  died (`evidence/pc2_watchdog_session.log`). Whether it dies depends on which callback's link read the
  request.
- At 3,000 taps the batch was answered `E_TIMEOUT` (`handler_stopped: false`). About 24.6 s after it was
  sent, `pending_inputs` was 6000: the "all or none" batch had been applied after the client was told it
  timed out.
- At the schema maximum the runner would be blocked for minutes (extrapolated, not run).

Fix:
- Append the whole plan and sort once, or merge two sorted lists.
- Refresh `_last_link_ms` after handling, or base the watchdog on inbound silence.
- Bound per-iteration work.
- Test at the schema maximum with concurrent reads (p95 bound) and an unchanged session.

### MEDIUM

**M-1 — Control commands cannot act during a running advance.**

They are queued behind it, time out, and then apply anyway.
- `gateway.mjs:261-274` serializes mutations.
- `time.set --speed 1`, sent 1 s into a 15 s 20x advance, answered `E_TIMEOUT` ("time.set exceeded
  10000 ms", `handler_stopped: false`). After the advance the session speed was `1` (C2, pc3).
- `time.pause` waited until the advance ended.
- Only cancellation works (C4: 42 ms, stopped at a boundary, tick = game clock).
- So "speed switch mid-action" is impossible inside an advance, and the eventual effect surprises the
  caller.

Fix: answer queued controls with an explicit "queued behind time.advance" error, or let pause/stop and
speed changes bypass the queue at a tick boundary. Document it in CLOCK §12.

**M-2 — `--overrun fail` without `--debt-bound-ticks` silently never trips** (`runner.gd:551`
`_debt_bound <= 0`).

Probe A4: 120 ticks under load, `debt_ticks` 3,495, no error and no warning in the `time.set` answer.

Fix: require a bound with `fail` (`E_SCHEMA`), or warn and default it.

**M-3 — Acceptance A3 has no test.**

T-SCHED-OVERLOAD (`sched09.test.mjs:52-82`) checks counts, `paused` and errors only; it checks no action or
collision under overload. The behaviour is right (A5), but an overload-only outcome change would pass.

Fix: fire and dash in the overload test (degrade and fail), and compare the event ticks and the hash with
step mode.

**M-4 — The support matrix is not complete about its limits** (SCHEDULER.md:12-17).
- Web at 1x achieves **0.75x**: measured by the designer's own `web.test.mjs:46` diagnostic, absent from the
  matrix.
- Rendered `max` and Web `max` are qualitative, never measured. I measured rendered `max`: 1,443 ticks/s, or
  13,133 with `draw_hz` 60.
- "20x at 60 Hz rendered: yes with `draw_hz` 60" has no number. At 640×360, 20x also works without
  `draw_hz` (19.89x, 1,194 drawn/s), so the cell implies a dependency it did not measure.
- "Reads … p95 0.4 ms" holds for a cheap tick only. A read waits for the current tick: 200 ms at a 200 ms
  tick (C3).

Fix: add the measured numbers and the conditions.

**M-5 (= G-1) — T-CLK-COMMIT can no longer fail for the bug it guards** (`clock.test.mjs:149-166`).

Since the M-2 fix, a same-speed `time.set` does not re-base, and the test only storms speed `5`. MV1b
(discard a committed tick that carries inputs at a re-base) passes all three clock tests, yet loses a dash
under re-basing changes (probe H).

Fix: alternate `5` and `4.99`, as the M-2 test does.

### LOW

- **L-1** The comment at `reference/sandbox/scripts/bullet.gd:2-5` ("cannot pass the strip without
  overlapping it") is false at 30 Hz. The bullet moves 24 px a tick against a 16 px overlap window. Probe
  B2: at 30 Hz the player one tick to the right fires at x 66, and the bullet tunnels in step and at 20x
  alike (k = 1; k = 0, 2, 3 hit). Studio's equivalence holds, but the 30 Hz "hit at 41" is a phase
  accident. Add a tunnel phase and a phase sweep to T-PHY-PROJECTILE.
- **L-2** `draw_hz` is accepted and echoed in `render.draw_hz` on headless (probe D4: 60, 0 frames drawn) and
  on the Web (`runner.gd:574` returns), with no warning.
- **L-3** The trip check runs one iteration late. `_check_overrun` reads the `_debt` that the previous
  iteration's `_due` computed (order in `_predecide`, `runner.gd:356-397`), so bound 30 tripped at 58.
  Reported honestly in the message, but CLOCK §12 implies it trips at the bound.
- **L-4** Substeps were not evaluated (R8). The capability levels exist only in prose, not in
  `session.probe` or the manifest.
- **L-5** `runner.gd:108`: a garbled comment ("realtime only: inputs applied after…") is attached to
  `_frames_skipped`.

### Checked and found sound

- The fail trip happens before any commit, so nothing is dropped: tick = game clock and
  `paused_at_tick = tripped_at_tick` (A1, test).
- The bound's baseline excludes the earlier deficit (MS3 caught).
- No trip while paused, in step mode or at max (code; A2).
- Holds re-base stale debt exactly once (read).
- Captures at 20x give 20 consecutive drawn frames with ticks and distinct hashes (D3).
- One physics step per iteration in all runtimes measured (D1, D4).
- Probe E shows Godot 4.7 has no script-level physics step.
- Cancelling a 10 M-tick advance (C4).
- I/O cadence by game ticks.
- The realtime production lag measurement.

## 6. Probes, mutations and evidence (kept)

`probes/`:
- `lib.mjs` and `lib_mut.mjs` (gateway on `wt` / `wt-mut`)
- `pa_overrun.mjs` (A1–A5)
- `pb_projectile.mjs` (B1–B2)
- `pc_responsive.mjs` (C1–C4), `pc2_batch.mjs`, `pc3_batch.mjs`, `pc4_batch3000.mjs`
- `pd_render.mjs` (D1–D4)
- `pe_physapi/probe.gd` + `project.godot` (E)
- `pf_census/` (F)
- `pg_misc.mjs` (G)
- `ph_commit.mjs` (H)
- `mutate.py` and `run_mutations.sh` (MS1–MS4, MV1, MV1b, MV2–MV4)
- `run_mutation_web.sh` (MW1)
- `run_integration.sh`

`evidence/` has one output file per probe (each with `uptime` before and after) and:
- `integration.txt`, `unit.txt`, `bootstrap.txt`, `load_*.txt`
- `mutations_all.txt`, `mutations_web.txt`, `mut_*.log`
- `pc2_watchdog_session.log`
- `audit_regen_diff.txt` (empty = identical)
- `pf_lint_ld2.txt`

`SHA256SUMS` covers `REVIEW.md`, `probes/` and `evidence/`.

Mutations, each applied in `wt-mut` and reverted (`git status` clean after):

| Mutation | Test | Result |
|---|---|---|
| MS1 `_check_overrun` disabled | T-SCHED-OVERLOAD | caught |
| MS2 draw every iteration | T-SCHED-30HZ-20X | caught ("1801 frames drawn") |
| MS3 count the deficit from before the policy | T-SCHED-OVERLOAD | caught |
| MS4 drop a tick when behind | T-SCHED-OVERLOAD | caught ("every tick ran and was the game's own") |
| MV1 re-base discards every commit | COMMIT / TRANSITION / M-2 | caught by M-2 only (0 ticks/s) |
| **MV1b** re-base discards a commit that carries inputs | COMMIT / TRANSITION / M-2 | **not caught** (G-1; probe H: dash 20 lost) |
| MV2 N-1 inputs parsed while paused | T-INPUT-EVENT-HANDLERS | caught |
| MV3 N-3 realtime commit kept | N-3 | caught |
| MV4 H-2 no pre-tick hidden check | Step 08 H-2 | caught |
| MW1 N-2 export without the stop signal (×2) | web H-4 | caught 2/2 |
