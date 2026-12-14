# Step 08 — independent review and resolution

A fresh agent context reviewed Step 08 (`59c61366` and the clock parts of `de9d15b0`) from its own
clean checkout, with probes and 6 mutations. Archive (41 files, `SHA256SUMS` verified 41/41):
`~/Workspace/gamo-studio-artifacts/step08/review/`. Verdict: **met after listed non-blocking
corrections** (0 BLOCKER, 2 HIGH, 4 MEDIUM, 5 LOW). The reviewer asked for H-1 and H-2 to be fixed
with tests that fail on the reviewed code before Step 09 builds on the clock; Step 09 (`50b24305`)
was committed before the report arrived, and the fixes below land on top of it. The report is
appended unedited.

## Resolution

| Finding | Fix | Test (fails on the reviewed code; mutation log `step08/mutations_fix08.txt`) |
|---|---|---|
| **H-1** an advance from a running clock counted a tick that ran before the request | only ticks with `_executed > start_tick` count | clock `Step 08 review H-1` (25 advances at max: `tick − from_tick = executed = 10`) — the mutation "count every tick" fails |
| **H-2** hidden game time missed while running and across a reload | counted before each tick (since the end of the last iteration), inside a tick (more than one), and at a re-attach (`reattach_jumps`); the verdict also compares the game's clock movement with the scheduled ticks. The full regression then showed the re-attach check firing under the game's own driver (the old scene ticks once more in the barrier frame and the hand-off drops it): there the expectation is the clock at attach plus the counted ticks | clock `Step 08 review H-2` (10 hidden ticks at 20x → 10; a 3-tick jump across the level reload → `reattach_jumps 1, hidden 3`) — the mutation fails with "hidden 1" |
| **M-1** the guard: a running clock kept running, the in-flight path untested, stale `paused_at_tick`, one more tick in step mode, `max_fps` claim | any off knob under Studio's clock stops time at that boundary: the committed tick is undone, a running advance fails, an engine-fixed-step clock pauses at the tick; the knobs are read before game code runs; `max_fps` is stated as not guarded (it does not pace engine-fixed-step) and the audit sentence corrected | clock `Step 08 review M-1` (a game-side change after tick 30 during an advance: `E_CLOCK_GUARD` "tick 30", clock at 30 in EFS and step; free-running: pauses) — both guard mutations fail |
| **M-2** re-bases dropped the partial tick; same-speed `time.set` re-based | no re-base when mode and speed are unchanged; a speed change carries the phase (and a committed tick's share is not counted twice — the first fix doubled the rate to 116 ticks/s, found by the same test) | clock `Step 08 review M-2` (storms of `time.set` at 1x: 59.9 and 59.2 ticks/s, bound 50–66) — the mutation runs 0 ticks/s |
| **M-3** effective speed misleading and untested | segment and window over running time; step idle is `idle_ms`; `running + paused + held + idle = attached` | clock `Step 08 review M-3` (after a 20x advance and a 1.5 s pause all three are 17–21; step idle 2 s → session > 20x) — mutations ×3 and "idle as running" fail; a variant keying the window on wall time is not caught because the window no longer depends on wall time at all (by design) |
| **M-4** time-lint false negatives | frame counters, `set("time_scale")` and aliases, `await RenderingServer.frame_*_draw`, inline scene shaders, VideoStreamPlayer, `process_mode = 3` and `set("process_mode", 3)` in scripts; class-level lines to `<top>`; comments stripped outside strings; one pattern list for both lints | unit `T-CLK-LINT` (each form planted) |
| L-1 stale audit | regenerated | — |
| L-2 "7 mutations each caught" | wrong: 5 of 7 caught (the first COMMIT mutation was not faithful, the "no guard on advance" one was redundant — and was a real gap, M-1). Corrected in Progress | — |
| L-3 T-CLK-SYSTIME reads Studio's clock | stated: the runner reads `Time.get_unix_time_from_system()` inside the game process, the same engine call game code makes; the claim is "the engine's system clock is the host's" | — |
| L-4 `max` not a capability | `max` needs the adapter's manifest `speeds`; other speeds are marked `speed_verified: false`; on the Web the answer warns that at most one tick runs per frame | (code) |
| L-5 a test title promised a schema check | the test now validates the reference manifest against the schema (and a too-short exception reason fails) | unit |

---

## Appended: the reviewer's report (unedited)

SHA-256 of the report file: `e92b3cd584259457b79fd505e014dc664f33e7394ccc9f7dbe8721d3f5e56ba3`

# Independent review — GAMO Studio Step 08 (#204), "Universal Game Clock and Explicit Time Domains"

Reviewer: independent (did not write this code). Reviewed: `origin/main` = `de9d15b0` (Step 08 = `59c61366`
plus the clock parts of the Step 07 review fixes in `de9d15b0`). Own detached checkout
`/home/merti/Workspace/gamo-studio-review/step08/wt` (removed at the end; recreate with
`git -C ~/Workspace/gamo worktree add --detach <dir> de9d15b0` to rerun the probes). Node v24.20.0, Godot
4.7.stable.official.5b4e0cb0f, native headless only. The Web suite was not run (one browser per host;
another reviewer is on Step 07).

## 1. Commands run and load

`GAMO_STUDIO_HOME=…/step08/home GAMO_STUDIO_TEST_TMP=…/step08/tmp` for every run. Load is `uptime` /
`free -m` before → after (files in `logs/`). Swap was 8191/8191 MB used host-wide before I started
(pre-existing, see `~/Workspace/tools/memory/STATUS.md`); available memory stayed ≈15.5–16.9 GB.

| Run | Result | Load 1-min before → after |
|---|---|---|
| `gamo-studio/bootstrap.sh` | doctor exit 0 | 1.32 → 1.45 |
| `npm test` (unit) | 111 / 111 pass | 1.45 → 2.58 |
| `node --test --test-concurrency=1 tests/integration/clock.test.mjs tests/integration/slice.test.mjs` | 23 / 23 pass (493 s) | 1.88 → 1.95 |
| `probes/clockprobe.mjs advance_free pause_final segment stepwall` | see §4 | 1.87 → 2.11 |
| `probes/clockprobe.mjs storm guard_free hidden_free` | see §4 | 1.94 → 1.66 |
| `probes/gameprobe.mjs reload_jump time_scale_inflight max_fps` (env-guarded hooks in my checkout's `main.gd`, reverted after; `cmp` with the original = equal) | see §4 | 2.87 → 2.18 |
| `mutations/run.sh` × 6 (each: apply, `--test-name-pattern` on clock.test, `git checkout` back) | see §5 | 1.89–2.56 |
| `probes/lintprobe.mjs`, `probes/auditcheck.mjs` (pure JS) | see §4 | — |

No timing assertion failed, so no `--test-name-pattern` reruns were needed. T-CLK-TIMESCALE diagnostic on
this host: 60.2 game ticks per wall second, player.x 291.98 vs exact-20x 150 (doc: 60.8, 292).

## 2. Requirement and acceptance table

| # | Requirement / acceptance phrase | Status | Evidence | Would a test fail if broken? |
|---|---|---|---|---|
| 1 | Authoritative fixed-step clock, integer tick IDs, configured rate | MET | `_executed` int64; rate = `physics_ticks_per_second` (`--fixed-fps R`); T-CLK-NODROP/RATE pass | yes (NODROP's seeded skip; T-CLK-RATE game counter) |
| 2 | Exact rational / validated speed: pause, slow, 1x, 2x, 5x, 10x, 20x, max **as capability** | PARTLY | grammar identical in `clock.mjs` and `runner.gd parse_speed` (T-CLK-ACCUM 20 speeds; the gateway only ever sends the reduced `sp.text`); 0 → `time.pause`. "max as capability": the manifest `speeds` list is never consulted (L-4) | grammar yes (designer's float/limit mutations); capability no |
| 3 | Deterministic step/advance | PARTLY | from a paused clock exact (T-CLK-RATE, -PAUSE). From a free-running clock at `max`, 12/25 `time.advance 10` ran 9 ticks after the request while answering `executed_in_request: "10"` (**H-1**) | no — no test advances from a running clock |
| 4 | Event ordering | MET | T-CLK-ORDER: same `(tick, seq, kind)` list as step mode | yes (M2 caught via its overshoot guard) |
| 5 | Explicit game / presentation / wall-monotonic time; clock selection for simulation, physics, AI, cooldown, timers, animation, FX, audio triggers, UI modal, autosave cadence vs durability, QA timeout, metrics, networking | MET (definition) | TIME_DOMAINS.md §1–§2 has a row for each named consumer; `domains.mjs` = doc (unit test). Most consumer tests are Step 09/10 and say so | doc/table drift yes; behaviour of most consumers deferred |
| 6 | Separate policy: audio pitch/time-stretch; UI accessibility/confirmation timers | MET | TIME_DOMAINS §4; toast 1.5 s wall at 1x/20x/paused (T-CLK-DOMAIN) | yes: M5 (toast on frames) fails "1x: the toast lasted 363 ms". Audio is policy only (Step 10) |
| 7 | Never alter actual system time | MET | no code path touches system time; T-CLK-SYSTIME compares `unix_ms` with the host | only if the whole process clock were skewed (L-3) |
| 8 | Commands inspect/set/pause/resume/step/advance with tick, requested/effective speed, debt, simulated and wall elapsed | PARTLY | all present (`time.state` = inspect). Effective speed is misleading in the main flow (**M-3**) | no — M3 (segment and session ×3) and M6 survive every clock test |
| 9 | Audit direct wall time / Timer / Tween / `Engine.time_scale` misuse | PARTLY | `time.lint --all` + `architecture/audit/time-domains.md`; lint false negatives (**M-4**); audit doc stale and one claim false (L-1, M-1e) | planted-site unit tests only for the rules that exist |
| 10 | SDK guard / lint with documented exceptions | PARTLY | upfront refusal works and is tested; free-running EFS not paused, in-flight path untested, stale `paused_at_tick`, a tick after the error (**M-1**); exceptions with reasons work (unit) | upfront: yes; in-flight: no (M1 survives) |
| A1 | Deterministic pause/resume and speed transitions | MET | T-CLK-PAUSE, -TRANSITION, -COMMIT pass; probe `pause_final`: 30/30 pauses at max were final (`time.state` 50 ms later = `paused_at_tick`) | yes (M2, M4 caught; designer's no-re-base-on-resume caught) |
| A2 | Fractional accumulator correctness | PARTLY | exact inside a segment (ACCUM 3,000 vectors; BigInt model over a day at 1/3x). Every re-base discards the fractional progress and does not report it: 233 same-speed `time.set` in 2 s → 1 tick instead of 120 (**M-2**) | inside a segment yes (float mutation); across re-bases no |
| A3 | Exact tick counts at 1/10/20x | MET | T-CLK-RATE: 90/900/1800 exact, game counter equal, effective 0.997/9.988/19.988 (this run) | yes |
| A4 | No hidden ticks on pause/reload | PARTLY | pause: MET (1 s pause, tick and game clock unchanged; seeded hidden tick while paused counted, slice test). Restart: MET (new process). Scene reload: a 3-tick clock jump across the level-1→2 reload is not counted. Running at 20x: 10/10 seeded hidden ticks absorbed (**H-2**) | pause yes; reload/running no |
| A5 | Clock domain tests | MET | T-CLK-DOMAIN (M5 caught), T-CLK-LINT (unit), domain-table test | yes |
| A6 | No claim that `Engine.time_scale` alone works | MET | TIME_DOMAINS §1 rule 3; T-CLK-TIMESCALE reproduced (60.2 ticks/s, different outcome) | yes (asserts ≤ 90 ticks/s and a different x) |

## 3. Findings (ranked)

### HIGH

**H-1 — `time.advance` from a free-running clock counts a tick that ran before the request.**
`sdk/godot/studio/runner.gd:300-307` (`_process`: `_link()` then `_after_tick()`), `:545`
(`_advance["done"] += 1` whenever `_tick_ran`), `:1015` (`start_tick = _executed`). A request read by the
`_process` link of an iteration whose physics callback already ran tick T gets `from_tick = T` and then
counts T as its first tick. Shown: `probes/clockprobe.mjs advance_free` — at `max`, 12 of 25
`resume → advance 10` ended at `from_tick + 9` with `executed_in_request: "10"`
(e.g. from 5182 → tick 5191, `paused_at_tick` 5191); at 20x 0/25 (the pacing sleep moves arrivals into the
physics link). The contract (CLOCK §11 "an exact amount of game time") and the answer's own fields disagree.
Fix: count only ticks with `_executed > start_tick` (or clear `_tick_ran` when an advance is armed after the
physics callback); test: resume at `max` and assert `tick − request.from_tick == executed_in_request == N` over
≥ 20 advances.

**H-2 — Hidden game time is detected only in iterations that run no tick, and never across a re-attach.**
`runner.gd:447` reads `_clock_before` at the start of the tick, so any clock motion since `_last_clock`
(a node running while paused, a timer, a seeded hidden tick) is absorbed into the tick; `:531` counts hidden
motion only when `not _tick_ran`; `:401` resets `_last_clock` on every attach without comparing.
Shown: `clockprobe.mjs hidden_free` — 10 seeded `hidden_tick` while free-running: at 20x
`hidden_ticks 0, clock_mismatches 0`, game_clock − tick = 10 (320 vs 310); at max `hidden 0, mismatches 7`
(3 lost). `gameprobe.mjs reload_jump` (my checkout only: `tick += 3` in level 2's `_ready`, env-guarded):
tick 458, game_clock 461, hidden 0, mismatches 0, no verdict failure reason (control run 458/458). The only
hidden-tick test (`slice.test.mjs:322-326`) seeds while paused, the one case that works. The verdict can
say PASS while the game's clock and the scheduler disagree — the backstop CLOCK §11 "Hidden ticks"
promises does not hold under acceleration or reload.
Fix: before running a tick compare `clock()` with `_last_clock` and count the difference; on re-attach
compare with the clock seen when the barrier started (or record `reattach_clock_delta` and fail the
verdict); have the verdict check `game_clock − clock_at_attach == executed` where no hand-off is declared;
tests at 20x and across the level reload.

### MEDIUM

**M-1 — The SDK guard does less than TIME_DOMAINS §6 says, and its running-advance path is untested.**
(a) `TIME_DOMAINS.md:132` "in engine-fixed-step the clock pauses at the next boundary"; `runner.gd:281` acts
only when an advance is in flight. `guard_free`: after `time_scale = 2` the resumed clock kept running
(tick 18 → 78 → 138, `paused: false`); only the record and the verdict reason remain.
(b) Mutation M1 (disable the `:281` branch) passes T-CLK-GUARD: the test only covers the upfront refusal.
(c) After an in-flight failure from a paused clock, `:285` skips the update (`if not _studio_paused`), so
`time.state` reports `paused_at_tick: "0"` at tick 30 (`gameprobe time_scale_inflight`, EFS).
(d) In step mode the committed tick 31 runs after the `E_CLOCK_GUARD` answer that says "seen at tick 30".
(e) `Engine.max_fps` is not watched (`max_fps` probe: `violations 0`), while `architecture/audit/time-domains.md:50`
(and `tools/audit/time_domains.mjs:28`) says "the runtime guard tolerates only outside Studio's clock
(realtime sessions record it)". It did not change pacing headless (600 ticks at 20x in 501 ms).
(f, minor) the guard base is taken after the game's `_ready` (`:271-273`), so a knob set in `_ready` is the
"launch" value (`max_physics_steps_per_frame`) or shows `violations 0` with `off: "time_scale"`.
Fix: pause on any `off` knob in EFS, set `paused_at_tick`, uncommit the committed tick; test the in-flight
path with a game-side change at a tick; correct the audit sentence or watch `max_fps`.

**M-2 — A re-base drops the fractional progress toward the next tick without reporting it, and a same-speed
`time.set` (declared `idempotent: true`, `src/features/time/commands.mjs:53`) re-bases anyway.**
`runner.gd:948` re-bases on every `clock.set`; `:515-522` sets the anchor to now. `clockprobe storm`: at 1x,
233 `time.set speed 1` in 2 s → 1 tick (control 120), `debt_rebased_ticks_total 0`; at 1/4x one set every
50 ms → 0 ticks (control 30). Any client polling `time.set`, or a hold that toggles often, slows or stops the
clock silently. T-CLK-COMMIT uses 5x, where a re-base every ~4 ms + RTT still leaves ticks due.
Fix: no re-base when mode and speed are unchanged; carry the fractional remainder into the new anchor (or
report it as debt); extend T-CLK-COMMIT to 1x.

**M-3 — Effective speed is misleading in the default flow and unverified.**
`runner.gd:630`: the segment ends at `_pause_us` only if the pause began after the anchor, so after an advance
from a paused clock (every engine-fixed-step advance: sessions start paused) it decays while paused —
19.96 in the answer, 3.99 two seconds later (`clockprobe segment`). `:259`: the window is not sampled while
`_studio_paused`, so `effective_speed_window` is 0 in every advance from a paused clock. `:640`: the window
divides by `now`, so it decays while paused (19.92 → 2.61), contrary to "last second of running time"
(`TIME_DOMAINS.md:67`). `:258`: step-mode idle counts as running (`stepwall`: 2 s idle, then a 60-tick
advance at 653x → `effective_speed_session 0.484`, `running_ms 2067`). Mutations M3 (segment and session ×3)
and M6 (window samples while paused) pass every T-CLK test. Fix: end segment and window at the last running
instant, sample during paced advances, account step-mode idle apart, assert the three values.

**M-4 — Time-lint false negatives.** `src/workspace/timelint.mjs:16-37`. `probes/lintprobe.mjs` plants eight
uses in a file declared `game`; missed: `process_mode = 3` in a script (the EFS lint, `gdscan.mjs:135`,
does catch it — the two lints disagree), `Engine.get_physics_frames()` and `get_tree().get_frame()` (frame
counters keep advancing while Studio pauses), `Engine.set("time_scale", …)` and an aliased
`e.time_scale = …` (the runtime guard would see these), `await RenderingServer.frame_post_draw`, a wall
read after a `"#"` in a string; an inline `Shader` with `TIME` in a `.tscn` and a `VideoStreamPlayer` are
not sites; a class-level `var x := Time.get_ticks_msec()` is attributed to the preceding function
(`_ready`). `probes/auditcheck.mjs`: frame counters exist in popcorn-glory (13 sites), quadrillion-corn
(`FxLayer.gd:291` and Debug) and momonium (debug), none in the audit. Fix: add rules for frame counters,
numeric/`set_process_mode` forms, `set("time_scale")`, signal awaits and `sub_resource type="Shader"` code;
attribute class-level lines to `<top>`; one pattern list shared with the EFS lint.

### LOW

- **L-1** `architecture/audit/time-domains.md` was generated at `e5e91c5e`; at the reviewed HEAD the
  reference row is wall_read 6 / process_always 2 / tree_pause 2 (document: 3 / 1 / 0) and the "notable"
  table lacks the banner. Regenerate at the reviewed commit.
- **L-2** Commit message and `Progress.md:36` say "7 mutations each caught"; `mutations.txt` has 7 lines of
  which 2 are "NOT caught" (the first COMMIT variant, "no guard on advance"). The latter matches M1 here.
- **L-3** T-CLK-SYSTIME reads `unix_ms` from the runner's `_clock_view`, not from game code; the title
  "the game sees the host's clock" holds only because they share a process. Reword or read it via the adapter.
- **L-4** "max as capability": the manifest `speeds` (`["1","10","20","max"]`) is only listed
  (`compose.mjs:67`); `time.set` accepts any speed (T-CLK-RATE itself uses 1/4, 2, 5). On the Web `max` is one
  tick per rAF frame (≈ ≤1x, consistent with `sdk/README.md:86`, checked from the code: at most one tick per
  engine iteration), and the answer does not say so.
- **L-5** `tests/unit/clock08.test.mjs`: the test titled "… the manifest schema accepts them" validates no schema.

### Checked and found sound

Speed grammar and reduction (gateway and runner identical; bounds 1/1000x–1000x; parts ≤ 10,000; 0 and
"0.0" → pause; leading zeros, `1/0`, `1e3` refused); `target_ticks` split formula exact on 3,000 vectors incl.
int64 extremes (the domain note "rate ≤ 10^4" holds for the launch rate); pause finality (`pause_final`
30/30 at max; M4 caught); resume never catches up (designer mutation reproduced by the test's bound);
T-CLK-TIMESCALE's measurement; the toast measures wall time independently of its hiding mechanism (M5).
Not reviewed: Web behaviour at run time (by instruction), Step 07-only parts of `de9d15b0`.

## 4. Probes (reviewer-written, kept)

- `probes/clockprobe.mjs` → `probes/probe1.out`, `probes/probe2.out`
- `probes/gameprobe.mjs` → `probes/probe3.out` (needs the three env-guarded hooks: `probes/main.gd.orig` is the
  unmodified file; the hooks were `tick += 3` after the hand-off when `GS_PROBE=reload_jump`, and
  `Engine.time_scale = 2.0` / `Engine.max_fps = 10` at tick 30 for `time_scale` / `max_fps`)
- `probes/lintprobe.mjs` + `probes/lintfix/` → `probes/lintprobe.out`; `probes/auditcheck.mjs` → `probes/auditcheck.out`

## 5. Mutations (my checkout; each reverted; `mutations/*.log`)

| Mutation | Tests run | Result |
|---|---|---|
| M1 disable the running-advance guard branch (`runner.gd:281`) | T-CLK-GUARD | **not caught** |
| M2 no re-base on `clock.set` | T-CLK-RATE/PAUSE/TRANSITION/COMMIT | caught (TRANSITION: "overshot: paused at 533") |
| M3 `effective_speed` and `effective_speed_session` × 3 | all 8 T-CLK tests | **not caught** |
| M4 answer `time.pause` immediately (not at the boundary) | T-CLK-PAUSE/TRANSITION/DOMAIN | caught ("no tick ran while paused") |
| M5 toast hides after 90 frames, not 1.5 s of wall time | T-CLK-DOMAIN | caught ("1x: the toast lasted 363 ms") |
| M6 effective-speed window also samples while paused | T-CLK-RATE/PAUSE | **not caught** |

## 6. Verdict

**Met after listed non-blocking corrections.** The clock arithmetic, grammar, pause/resume/step semantics
from a paused clock, the domain model and the time_scale evidence hold and are tested. Before Step 09 builds
on it, fix H-1 and H-2 with tests that fail on today's code (both are narrow — an advance from a running
clock; game time outside ticks while running or across a reload — but they break "deterministic advance" and
the "no hidden ticks" backstop), and M-1…M-4 with the listed tests; correct L-1/L-2.
