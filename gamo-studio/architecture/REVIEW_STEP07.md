# Step 07 — independent review and resolution (with the re-check of Step 05)

A fresh agent context reviewed Step 07 (`4b0e2822`, `e5e91c5e` and the gateway parts of
`46648562`) from its own clean checkout of `e5e91c5e`, with 8 probes and 5 mutations, and
re-checked the Step 05 findings. Archive (61 files, `SHA256SUMS` verified 61/61):
`~/Workspace/gamo-studio-artifacts/step07/review/`. Verdicts: **Step 07 not met** (1 BLOCKER,
5 HIGH, 10 MEDIUM, 9 LOW); **Step 05 re-check met after listed non-blocking corrections**.
The Step 08 commit (`59c61366`) had already changed the clock (time.pause/resume/step, an
engine-fixed-step advance ends paused); the fixes below build on it. The report is appended
unedited.

## Resolution — Step 07

| Finding | Fix | Test (fails without the fix) |
|---|---|---|
| **B-1** engine-fixed-step never stopped at the predicate; the stop tick depended on request timing | an engine-fixed-step clock starts paused at tick 0, switching into engine-fixed-step never starts time, and an advance ends paused at exactly its last tick (answered at the end of that iteration) | slice `T-ADP-REATTACH, T-CLK-BARRIER, T-CLK-UNTIL`: a 1 s gap between `time.set` and `time.advance`, and `time.state` 300 ms after the reply equals the reported stop tick (338 in every mode); clock `T-CLK-PAUSE` (nothing runs on its own) |
| **H-1** the eligibility lint missed scenes and common forms; `time.set` bypassed it; the rate check could not fire | the lint reads scenes (`process_mode = 2/3`) and `set_pause`, date reads, numeric process modes; eligibility is decided once per session and every `time.set` mode change is checked against it and the manifest modes; the rate is the adapter's quantum (the `--fixed-fps` Studio launches with) | unit `T-EFS-LINT` (8 script plants, 2 scene plants, the quantum/rate case); slice `T-ADP-ELIGIBLE on time.set` |
| **H-2** the census missed handlers, reached helpers, inner classes, scene connections; the hold-reason check was a tautology | the census follows `connect` targets (also `Callable(self, …)`), deferred-call targets, scene `[connection]` methods, inner-class functions, and every function reached by calls from a callback or handler; each declared hold reason must be named by an inventoried hold/environment site and vice versa | unit `T-ADP-CENSUS` (6 shapes), `hold reasons` (2 plants) |
| **H-3** a gesture at the first tick after a rule-made scene change was lost | measured cause: the exit's Area2D signal is delivered in the NEXT iteration's physics flush, after that tick was committed and its inputs applied. A committed tick that a barrier, hold or environment interval stops is now undone: its action inputs get their inverse event while the tree is held and are queued again for the frame that really runs the tick. While the game holds, only environment inputs (and declared `hold_actions`) are applied. In realtime (the game's own driver) an input that can only be applied after its tick ran is recorded as `input_late` with both ticks (`late_inputs`) | slice `T-INPUT-GESTURE-AT-BARRIER` (taps at 338/339/345 land exactly in step and 20x; realtime is exact or reports the late input) |
| **H-4** stopping a starting Web session timed out, leaked the browser, and crashed the process 90 s later | `WebSession.start` checks a stop flag after every await, closes a browser or server that appears after the stop, clears the hello timer on every path, never leaves an unhandled promise; `stop()` ends a waiting start at once; the daemon logs (not dies on) an unhandled rejection | web `H-4: stopping a Web session while it starts…` (at 0, 300, 700 ms; no browser connected; no unhandled rejection past the hello timer; the heavy slot released) |
| **H-5** three exit-row tests could not fail | T-ADP-DRIFT runs in a private repository: conform → `verified`/PASS, one changed line → `stale`/NOT-MEASURED, conform again → PASS (`session.verdict`, new). T-ADP-ATTACH launches in realtime and engine-fixed-step and reads the attach event's game clock. The reference gained a hold only Studio enforces: the level-2 banner holds game time for 0.75 s of wall time (the game pauses its own tree, which Studio's gate owns under its clock) | slice `T-ADP-DRIFT, session.verdict and the SDK pin`, `T-ADP-ATTACH`, `T-CLK-HOLD (a hold only Studio enforces)` with a control that ignores holds and is caught |
| M-1 drift had no verdict | `session.verdict`: PASS / FAIL / NOT-MEASURED (stale or no adapter, realtime driver) with reasons | the drift test |
| M-2 `adapter.conform` wrote without a re-check, non-atomically | the manifest revision is re-checked right before an atomic write (temp + rename); recording the verified tree in the tracked manifest is the design (it is committed with the adapter) | drift test (conform twice in a private repo) |
| M-3 game-clock motion between ticks was invisible | `hidden_ticks`: any motion of the game's clock in an iteration that ran no tick counts as a mismatch | drift test: a seeded hidden tick → mismatches ≥ 1, hidden_ticks 1, verdict FAIL |
| M-4 game code could read the token and answer requests on the Web | natively the hello is sent before the game's scene exists and the token is then forgotten (`token_held: false` in the probe); on the Web the page hands the token over once, the emit binding is reachable only through a frozen bridge, the runner freezes its entry point, and request ids are random. Game code itself stays unsandboxed (THREAT_MODEL T-02) | slice `T-ADP-ATTACH` (`token_held`), web `M-4, M-9` (no token, no global binding, entry point not replaceable, a forged answer ignored) |
| M-5 the QA cache checked only the pack | every file of a cached build is hashed and checked on a hit; a build is made in a private folder and renamed into place | web `T-WEB-CACHE` (a poisoned `index.html` is rebuilt, not served) |
| M-6 the SDK pin was not enforced | `session.start` refuses an adapter whose `sdk_range` excludes the runner's `SDK_VERSION` (`E_VERSION`); the reference now pins `^0.2.0`; `sdk/README.md` says how a game outside this repository vendors the runner | drift test (`^0.1.0` → `E_VERSION`) |
| M-7 all captured frames were byte-identical; the level drew nothing | the reference draws walls, the exit and spinning coins; captures run while the player moves | slice `T-SLICE-001` and the Web slice: ≥ 5 distinct frames of 10 |
| M-8 unsupported features and headless/Web differences untested | explicit answers: headless `capture.frames`, Web `capture.frame` (`E_UNSUPPORTED`), `exact` mode for the reference (`E_SCHEMA`), Web 20x reported at its measured speed, the Web late-attach knob honoured | web `M-8: unsupported features…` |
| M-9 (05) cap per gateway; Web browsers outside the heavy slot | a session slot in the Studio home's lease (4 per home, whatever the gateway); one live Web browser per host (a `browser` slot in the host lease for the session's life) and its launch takes the heavy slot. Holding the heavy slot for the whole session was tried first and blocked every other session's import for 120 s (measured), so the browser has its own host-wide slot | gateway `Step 07 re-check of H-05-2` (4 + 1 → refused); web `M-4, M-9` (a second Web session refused; the heavy slot free meanwhile) |
| M-10 (05) restart dropped an isolation breach | `session.restart` fails with the stop's `E_CHECK_FAILED` report and starts nothing | gateway `… fails its stop (E_CHECK_FAILED)` (extended) |
| L-1 `E_TICK_PAST` came back as `E_RUNTIME` natively | one runner error list for native and Web (Step 08) | clock `L-1, L-2, L-6` |
| L-2 `until` on a missing field ran to max_ticks | refused up front (`E_SCHEMA`) | same test |
| L-3 adapter symbols missed aliases and node paths | aliases of `game` are followed; `get_node("path")` is a `node:<path>` symbol that needs a seam; members of a declared seam object are covered by it (stated in ADAPTER_CONTRACT) | unit `T-ADP-SYMBOLS` |
| L-4 the game got frames while the session closed | the tree stays paused during shutdown | (read) |
| L-5 no RNG and no autosave in the reference | a seeded RNG draws a sparkle every 60 ticks; an autosave every 600 ticks (game-time cadence) — both in the state hash, so T-LOOP-EQUIV covers them | T-LOOP-EQUIV |
| L-6 no batched inputs | `input.batch` (all or none) | clock `L-1, L-2, L-6` |
| L-7 Progress/TESTS out of date | updated | — |
| L-8 a game whose clock starts non-zero was refused | the clock is read on the scene's `ready` and the attach refuses only motion since then | slice `T-ADP-ATTACH` (fixture `attach_nonzero`: clock 4200, attached cleanly) |
| L-9 the dash cooldown hid a double edge | the gesture test also taps the menu (no cooldown): one toggle per tap | slice `T-INPUT-GESTURE-AT-TICK` |

## Resolution — Step 05 re-check

| Finding | Status after this commit |
|---|---|
| B-05-1 Web execution point | resolved (the re-check confirmed; mutation M8 caught) |
| H-05-1 stop during start | resolved natively and now on the Web (H-4 above) |
| H-05-2 admission | resolved: the cap is per Studio home across gateways; one Web browser per host (M-9) |
| H-05-3 own-game real-folder write | resolved, and restart no longer drops it (M-10) |

## Verification of the fixes

On this host (load 0.7–2.2, ~13 GB available): unit 111/111; integration slice + clock, web 7/7,
workspace + isolation + gateway + cli 25/25 (one failure on the first run — `session.restart` did not
declare `E_CHECK_FAILED`, so the registry reported `E_INTERNAL`; declared, rerun passes). Logs:
`~/Workspace/gamo-studio-artifacts/step08/fix07_*.log`.

Mutations (`~/Workspace/gamo-studio-artifacts/step08/mutations_fix07.txt`), each reverting one fix:
undo of an aborted commit (H-3), EFS starts running, switching into EFS starts time (B-1), `time.set`
without the eligibility check (H-1), hidden ticks not counted (M-3), no cap across gateways (H-05-2),
no hold gate (H-5), the hello timer not cleared (H-4a), stop not ending a start that waits for its
hello (H-4b) — all caught. A first H-4 mutation (`#check` as a no-op) was not caught because the other
guards cover it; making the H-4 test stop the start while its page loads then exposed a real defect:
the request-route handler threw "Request context disposed" after a stop (fixed: the handler never
throws, routes are removed before the browser closes).

## Delta re-check (same reviewer, at `de9d15b0`)

Verdicts: **Step 07 met after listed non-blocking corrections; Step 05 met after listed non-blocking
corrections.** B-1, H-1, H-3 (polling games), H-5 and all ten mediums resolved (5/5 of the reviewer's
mutations now caught). Archive (81 files, verified 81/81): `~/Workspace/gamo-studio-artifacts/step07/delta/`.
The delta report is appended unedited after the first report. Its new findings and residuals:

| Finding | Fix | Test (mutation log `step08/mutations_delta07.txt`) |
|---|---|---|
| **N-1 (high)** event-driven `_input`/`_unhandled_input` handlers got Studio's inputs only when the tree happened to be unpaused (0/8 at engine-fixed-step 1x; 9 of 10 games use such handlers) | the tree is unpaused before a committed tick's inputs are parsed and paused before an undo parses its inverse events; the reference gains an event-driven rule (`mark`); the reference also hands its event history across the reload | slice `T-INPUT-EVENT-HANDLERS` (4 presses, the same 4 game ticks in the game's own driver, step, 1x and 20x) — the mutation gives `[]` at EFS 1x |
| **N-2 (medium)** a stop during a cold QA build waited for the Web export (13 s on a loaded host; the designer's H-4 test failed there 2/2) | the export gets the abort signal (its process group is killed); the build reports `qa-import`/`qa-export`/`qa-exported` | web `H-4` now measures a cold export first and stops 150 ms into one: the stop must take < 60 % of the remaining export (mutation: 2,166 ms of a 2,285 ms export → fails) |
| **N-3 (medium)** leaving realtime ran one more tick after the reply | the commit the game's driver made is undone when the mode leaves realtime | slice `N-3` (20 switches) — the mutation fails |
| H-2 residual (M-D1): `connect("sig", f)`, `Callable(other, "m")`, `call("m")`, `tween_callback(f)` | followed by the census; the lambda limit is stated in ADAPTER_CONTRACT §4.1 | (census code; the six-shape unit test stays) |
| L-D1 token residuals; the runner can be driven behind the gateway | stated in THREAT_MODEL; `session.verdict` reads the runner's own mode and reports a disagreement | — |
| L-D2 `get_process_frames()`, `set("process_mode", 3)` | linted (frame_counter, process_always) | unit `T-CLK-LINT` |
| L-D3 realtime late inputs merge | by design, reported (`input_late`); stated in CLOCK §11 | — |

The first report follows, then the delta report.

---

## Appended: the reviewer's report (unedited)

SHA-256 of the report file: `e0e597b440ca0c5f50979a6a265842764ada82e86d4d5b5aa9d738c533f559a5`

# Independent review — GAMO Studio Step 07 (#203), and re-check of the Step 05 findings

Reviewer: a fresh agent context that did not write this code. Reviewed tree: `e5e91c5e` (detached
worktree `step07/wt`, removed at the end). Step 07 = `4b0e2822` (native) + `e5e91c5e` (Web) + the
gateway parts of `46648562`. Every finding below was reproduced by a command, probe or mutation kept
in this folder (`probes/`, `evidence/`, `logs/`, `SHA256SUMS`). Line numbers are in `gamo-studio/` at
`e5e91c5e`. Godot 4.7.stable.official.5b4e0cb0f, Node v24.20.0.

## Verdicts

| Step | Verdict |
|---|---|
| **07** (#203) | **not met** — 1 blocker: T-CLK-UNTIL is reported passing at 1x/10x/20x/max, but engine-fixed-step (the only mode with a speed) never stops at the predicate. The stop tick depends on when the request arrives. Also 5 high: the census and the eligibility lint miss 11 of 11 realistic plants, and time.set bypasses the lint. A gesture at the first tick after a barrier is silently lost. Stopping a starting Web session crashes the gateway 90 s later. Three exit-row tests cannot fail (mutations pass). The G-SLICE acceptance itself is shown. |
| **05** (#201) re-check | **met after listed non-blocking corrections** — the BLOCKER (Web execution point) is resolved and its test can fail (mutation M8). H-05-1 is resolved natively but comes back worse on the new Web runtime (H-4 below). H-05-2 is only partly resolved: the cap is still per gateway (two gateways on one home → 5 sessions). H-05-3 is resolved, but `session.restart` swallows the failure. |

## Commands run and host load

| When (UTC) | Command | Result | Load / memory |
|---|---|---|---|
| 17:17 | `gamo-studio/bootstrap.sh` (GAMO_STUDIO_HOME=step07/home) | doctor pass (19 checks) | load 1.34; 13.9 GB available; **swap 8191/8191 MB full** (all run) |
| 17:17 | `npm test` | **103 pass, 0 fail** (28 s) | load 1.1–1.6; 14.2 GB |
| 17:23–17:27 | `node --test --test-concurrency=1 tests/integration/slice.test.mjs tests/integration/web.test.mjs` (KEEP_TMP=1) | **14 pass, 0 fail** (218 s). Effective 1x/9.982x/19.962x. Web p95 17.047 ms, Web 1x = 0.728x | load 1.3 → 2.05; 14.2 → 13.9 GB |
| 17:46–17:48 | `tests/integration/gateway.test.mjs` (Step 05 re-check) | **15 pass, 0 fail** (111 s) | load 2.1 → 4.1; 13.6 GB |
| 17:20–17:52 | probes P1–P8, mutations M1, M2, M6, M7, M8 | see findings | load 0.9–4.1; 13.0–14.3 GB |

The heavy jobs used the real host-wide slot. No process started by this review is left: I checked
`ps` for the descendants of my daemons and for recent `headless_shell` processes. The 41-day-old
`chromium_headless_shell-1148` processes on the host are not mine and were not touched. One note for
honesty: P1's hold-reason case rewrote `reference/adapter/studio.json` for a few milliseconds while
the first integration run was in progress, then restored it (`git status` clean). That can at most
have changed one session's `adapter_manifest_sha256` identity field. It changes no test outcome.

## Step 07 — acceptance clauses and exit-row items

| Clause / exit-row item | Status | Evidence | Would a test fail if broken? |
|---|---|---|---|
| Versioned SDK/adapter contract (lifecycle, capabilities, read projection, input, clock, snapshot hooks, evidence) without inherited gameplay classes | PARTLY | duck-typed `RefCounted` adapter, `runner.gd` SDK 0.2.0, protocol 1.0. **No snapshot hook** at all (manifest: unsupported, Step 12). **Adapter `sdk_range` is never enforced** (M-6) | partly |
| Reference scene: movement, collisions, animation, cooldown, resource event, save isolation | PARTLY | all present in code; saves land in private homes (20 `progress.json` under run homes, none in the real folder). **Walls, coins, exit and the AnimationPlayer's target are invisible**: rendered frames show one square (`evidence/frames/*.png`). No RNG and no autosave, which ROADMAP §2 lists for the reference (L-5) | collisions/cooldown yes; animation no |
| Native/headless and local exported browser through the gateway, same semantics | MET (native), PARTLY (Web) | native = Web state hash at tick 120 (web test). Web speed is rAF-bound (0.728x measured); 10x/20x are native only, documented | yes for hash equality |
| Release-build read/control boundaries | PARTLY | packDiff shows that Studio never reaches a release pack. **The control boundary inside a session is open**: game code reads the token (`get_tree()._token`, `window.__gamoStudio.token`) and can answer Studio's requests on the Web (M-4) | packDiff yes |
| Portable integration + standalone export with pinned SDK documented | PARTLY | `sdk/README.md` says the gateway refuses a runner outside the adapter's range. False: only the gateway's own `^0.2.0` is checked (`protocol/wire.mjs:36-42`). The reference pins `^0.1.0` (`reference/adapter/studio.json:5`) and runs SDK 0.2.0. Nothing says how a game outside this repo vendors/pins the runner | no |
| Conformance tests incl. unsupported features, headless vs Web | PARTLY | only the ALWAYS refusal is tested as E_UNSUPPORTED. Headless `capture.frames`, Web 10x/20x, a Web late-attach knob (accepted and silently ignored, `gateway.mjs:178-179`) and exact mode have no test (M-8) | no |
| **Acceptance**: CLI starts the reference, legal input, reads state, real rendered evidence, safe exit, no production file changed | MET | T-SLICE-001 via the daemon. `git diff 0b33a93e e5e91c5e` touches nothing outside `gamo-studio/`. 0 real-dir changes. Caveat: the 10 frames are byte-identical (M-7) | yes, except frame freshness |
| T-ADP-ATTACH (incl. one Web scene, the two seeded start-up games) | PARTLY | passes. **The 5 launches run in step mode, where the tree is paused from `_initialize`, so the attach point cannot matter.** Mutation M6 attaches in `_process` after the first iteration's node physics: the test still passes. Web: 1 scene, attach at clock 0 (one launch checked) | **no** (M6) |
| T-ADP-REATTACH | MET | attach_count 2, tick = game_clock = 338 at 1x/10x/20x/max | yes |
| T-ADP-NAMES | MET (static) | `namesCheck`, unit test with a plant | yes |
| T-ADP-CENSUS | PARTLY | the single plant shape (a new top-level `_process`) is caught. **4 of 4 realistic rule sites are missed** (H-2) | only for that shape |
| T-ADP-DRIFT | PARTLY | the mechanism works: my real `adapter.conform` recorded the tree → `verified`; one changed line → `stale` + warning (P8). **The suite test asserts only `if (s.conformance === 'stale')`** (`slice.test.mjs:220`); mutation M1 (always `verified`) passes. No verdict command returns NOT-MEASURED. TESTS.md row says "Fails when —" | **no** (M1) |
| T-ADP-SYMBOLS | PARTLY | only `game.<name>` first-level is read; an alias or a nested member escapes (P1) | for that form only |
| T-RUN-EXIT | MET (native headless) | 4 sessions exit 0, 0 errors and 0 leaks. The Web `exit` is always synthesised `{code:0}` | native yes |
| T-CLK-HOLD (`ticks_while_held = 0`, input-ends-hold) | PARTLY | passes, and the seeded ignore-hold is caught through `clock_mismatches`. **`ticks_while_held` cannot become > 0 on the reference: its hold is enforced by the game itself.** M2 removes Studio's hold gate entirely and T-CLK-HOLD and T-LOOP-EQUIV still pass. Input-ends-hold: the focus-in env input at the held tick is applied (D-1 path) | the zero is vacuous (M2) |
| T-CLK-BARRIER | MET (with a gap) | ignoring the barrier is caught. In engine-fixed-step every iteration is one tick, so there is no "20-tick batch". **A gesture at the first tick after the barrier is lost** (H-3) | yes for the bypass |
| T-INPUT-GESTURE-AT-TICK | MET | dash at 10 in all modes. M7 (inputs applied in tick T's own physics callback) → dash at [11], caught. **This confirms designer note 1.** A double edge would be masked by the 30-tick cooldown (L-9) | yes (M7) |
| T-CLK-UNTIL | **NOT MET in engine-fixed-step** (MET in step) | B-1: the clock free-runs. The reported stop tick is 338 only when `time.advance` follows `time.set` within ms. With a 1 s gap it is 1201. By the reply the game is at 389; 300 ms later at 751 (P2c) | passes by timing |
| T-CLK-NODROP (game counter) | PARTLY | 600 ticks at 1x/10x/20x, game clock = tick; the skip-tick control is caught. **`clock_mismatches` is only compared across executed ticks.** P2a: game clock 241 ahead of the scheduler, `clock_mismatches: 0`. Event tick stamps are not compared | yes via final equality |
| T-PHY-STEP and T-EFS-LINT | PARTLY | chunked = continuous digests (projection hash, not a physics digest). "Forced-through ALWAYS/timer makes digests differ" is not tested. Lint: H-1 | lint: one form each |
| T-LOOP-EQUIV v2, a failing control per inventoried rule and per hold | PARTLY | realtime-fixed = step = 1x = 10x = 20x (verified that the reference is unpaced, `--fixed-fps`, designer note 3). 5 controls caught, for the right reasons (I read each path). No control for the menu-toggle rule or the save effect. Scenario coverage is not checked against the inventory. The reference uses Studio's own input injection, so injection defects common to all modes are invisible (H-3) | yes for the 5 |
| 10 consecutive frames with IDs | PARTLY | ids consecutive (825..834). **All 10 frames byte-identical, native and Web** (`evidence/frames/*.sha256`): a frozen or stale capture would pass | ids yes, content no |
| 0 orphans | PARTLY | native T-GW-ORPHAN passes. **Web: kill -9 of the daemon → Chromium gone in 289 ms (P5, sound).** But stop-while-launching leaks the browser until the process dies (H-4) | — |
| 0 real-dir writes | MET | no app_userdata entry newer than the review start; saves in private homes | yes (H-05-3 test) |
| Web 07b: p95 ≤ 80 ms | MET | 17.047 ms | yes |
| T-WEB-CAPTURE | PARTLY | 10 frames written by the gateway from runner bytes, hash-checked; identical content (M-7) | ids/hash yes |
| T-WEB-PACKDIFF | MET | the QA vs release diff is limited to Studio's entries; the SPEED-changed control fails. I checked that the pack md5s are populated (15/15) | yes |
| T-WEB-CACHE | PARTLY | a second session hits. **The cache checks only the `.pck`**: a tampered `index.html` is served on a hit (M-5) | hit yes, integrity no |
| Web execution point (Step 05 BLOCKER) | MET | the callback only appends. M8 (answer inside the callback) → test fails with `emitted 1` | yes (M8) |

## Step 05 re-check

| Finding | Resolution claimed | Status | Evidence |
|---|---|---|---|
| B-05-1 Web execution point | built in 07b | **resolved** | runner `_on_js_post` only enqueues; drained in `_link()` like natively; M8 caught |
| H-05-1 stop during start | stop signal at every phase | **resolved natively; regressed on Web** | gateway test passes. Web (P4d/P4e): stop at 300/700 ms after launch → `session.stop` **E_TIMEOUT after 30 s**, start ends only at the 90-s hello timer. Stop while the browser launches → stop "ok", **browser still connected**, then **the process dies 90 s later** (H-4) |
| H-05-2 admission | starting sessions counted; rendered launch takes the heavy slot | **partly** | one gateway: ≤4 (test). **Two gateways on one home: 4 + 1 = 5 live sessions** (P7a): the frozen row 05 "lease-based admission across two gateways" is still open. Web browsers keep running after the heavy slot is released (`gateway.mjs:186`), unlike `openPage`'s F-L8 rule |
| H-05-3 own-game real-folder write | stop fails E_CHECK_FAILED | **resolved, with a new gap** | test passes. **`session.restart` catches E_CHECK_FAILED and drops it** (`gateway.mjs:229`): restart after a seeded own-game write returns ok with no isolation report (P7b) |

## Findings

### BLOCKER

**B-1 [07] T-CLK-UNTIL is not met in engine-fixed-step: the clock never stops at the predicate, and
the test passes by timing.** In engine-fixed-step the runner runs ticks whenever they are due,
whether or not an advance is pending (`runner.gd:228-230`, `:295`). `_finish_advance` (`:382-389`)
only replies. No `time.pause` exists. P2c (`evidence/p2_native_clock.json`):
- back to back: reported stop tick 338, but the game is at 389 when the reply is read, and at 751
  300 ms later;
- with a 1 s gap between `time.set` and `time.advance`: stop tick **1201**, `executed_in_request: 0`.

`slice.test.mjs:79-86` asserts 338 at efs 1x/10x/20x/max only because the two requests are
milliseconds apart. On a loaded host (AGENTS lesson 2026-11-04) it flakes, and accelerated QA can
never inspect the stop state. **Fix:** in efs, run ticks only while an advance is active (or hold
with reason `studio` when one finishes). Report the stop tick at which the clock actually halted.
Add a control with a deliberate delay between `time.set` and `time.advance`, and `state.get` after
the reply must equal the stop tick.

### HIGH

**H-1 [07] The eligibility lint is blind to scenes and common forms, and `time.set` bypasses it.**
P1 shows 5 of 5 plants missed:
- `process_mode = 3` in `main.tscn`;
- `process_mode = 3` in a script;
- a Timer node with ALWAYS in a scene;
- `Time.get_date_dict_from_system()`;
- `get_tree().set_pause(true)`.

`efsLint` reads only `.gd` files (`gdscan.mjs:75-88`). It runs only in `session.start`
(`gateway.mjs:161-166`); `clock.set` checks only `--fixed-fps` (`runner.gd:629-657`). P2a: the
ALWAYS fixture is refused in step mode at start. Started `realtime` + `fixed_fps` and then switched
by `time.set` to step, it is accepted. Its clock then ran 239 ticks in 500 ms with no advance, ended
241 ticks ahead, and reported `clock_mismatches: 0`. The session view still says `realtime`. The
manifest `modes` check is bypassed the same way. The `tps ≠ rate` rule cannot fire: both values
come from the same `project.godot` (`gateway.mjs:162,170`). **Fix:** scan `.tscn/.tres` too (and
`set_pause`, date reads, numeric modes). Run the lint and the mode check in `time.set` (or keep the
mode family fixed at launch, as CLOCK_CONTRACT §1 says). Count game-clock motion between ticks.

**H-2 [07] The census does not enumerate handlers, targets or reached functions, so a rule escapes
T-ADP-CENSUS.** It is function-granular and top-level only (`gdscan.mjs:26-64`). P1 shows 4 of 4
missed:
- a new body-signal rule handler connected inside the already-inventoried `_build`;
- a per-tick rule in a helper called from `_physics_process`;
- an inner-class `_process`;
- a `[connection]` in a `.tscn` with its handler.

ADAPTER_CONTRACT §4 requires every per-frame poll reached from callbacks, every
deferred/await target and every signal handler. CLOCK_CONTRACT §10.4's "no rule left unclassified"
rests on this. Also the hold-reason check is a tautology (`conformance.mjs:29-30`): with one
`environment` entry, `["focus","portrait","anything_at_all"]` passes (P1). **Fix:** resolve
`connect(callable)` / scene connections / `call_deferred` targets / callees to their functions; scan
scenes; per-reason hold check; plant each shape in the unit test.

**H-3 [07] A gesture addressed to the first tick after a rule-made scene change is silently
dropped, in every mode including the reference.** Inputs for T are parsed in `_predecide` at the end
of the previous iteration (`runner.gd:216-235`). If the next iteration is a barrier frame
(`:284-289`), its just-pressed edge falls on a frame that runs no tick. P6
(`evidence/p6_gesture_barrier.json`): level 2 starts at tick 338 (the save says tick 337). A
`menu` tap at 338 gives no event and `menu_open=false` in step, efs and realtime-fixed. Taps at 339
and 340 land exactly. `input.send` accepted the tap at 338. T-LOOP-EQUIV cannot see this: its
reference run uses the same injection. The same window exists for a hold that starts without an env
input. **Fix:** ask `barrier()`/`hold()` before parsing, or re-inject the tick's gesture edges after
a non-ticking frame; add a GESTURE-AT-BARRIER test.

**H-4 [05/07] Stopping a starting Web session times out, leaks the browser, and crashes the
gateway process 90 s later.** `WebSession.stop` (`websession.mjs:82-92`) closes only a browser that
already exists and emits no `failed`. `start()` keeps going: it launches Chromium after the stop,
and `goto` hits the closed server and throws (`:48`). The 90-s hello timer (`:46`) is never cleared,
so its `failed` later rejects an unawaited promise. The catch's `stop()` returns early because the
state is already `stopped` (`:83`).
- P4d: stop 300/700 ms after launch → `session.stop` **E_TIMEOUT at 30,001 ms**; start E_CANCELLED
  only after 90.4 s.
- P4e (the daemon's code path, no rejection handler; neither `bin/gstudio-daemon` nor `src`
  installs one): stop "ok", `browser_connected_after_stop: true`, then the process **exits 1 at
  +90 s** with "no hello from the Web runner within 90000 ms". In the daemon, that kills every
  session.

**Fix:** a stop flag checked after each await in `start()`; emit `failed`(E_CANCELLED) from
`stop()`; clear the timer in `finally` around the whole start; close a browser that appears after
stop; give the Web runtime the stop-during-launch test the native one has.

**H-5 [07] Three exit-row tests cannot fail on their central claim.**
- M1 (every session `verified`) passes T-ADP-DRIFT.
- M6 (attach after the first iteration's node physics) passes T-ADP-ATTACH.
- M2 (no Studio hold gate at all) passes T-CLK-HOLD and T-LOOP-EQUIV.

`evidence/mutations.txt`. Causes:
- the drift assertion is conditional (`slice.test.mjs:220`) and nothing records and then starts a
  verified session;
- the five launches use step mode (`slice.test.mjs:23,58`), where nothing can run before attach;
- the reference's hold is self-enforced, so `ticks_while_held` stays 0 whatever Studio does.

**Fix:** drift — conform, start (expect `verified`), change a line (expect `stale`); P8 shows this
works. Attach — launch in realtime and assert clock 0 at attach. Hold — a reference hold that
Studio must enforce (a seam-driven hold, or an adapter hold whose clock advances if ticked), so the
contract's observation can fail.

### MEDIUM

- **M-1 [07] Drift has no verdict.** There is no command that returns NOT-MEASURED (T-ADP-DRIFT's
  definition). `stale` is only a warning, and the stale result still returns `ok: true` (P8). The
  test title claims "conformance records the tree, then results are verified", but the test never
  does that.
- **M-2 [07] `adapter.conform` write path:**
  - the revision is checked before a live session of several seconds, then the manifest is
    rewritten without a re-check (`features/adapters/commands.mjs:31,51-53`), so a concurrent edit is
    lost;
  - the write is not atomic;
  - it modifies a tracked file in the checkout.
- **M-3 [07] `clock_mismatches` only compares the clock across executed ticks.** Motion between
  ticks is invisible (P2a: 241 off, 0 reported). Effective speed is since-anchor only, not session +
  window (§4).
- **M-4 [05/07] The token and the binding are open to game code.**
  - Natively, the L-05-4 fix unsets the env, but `get_tree()._token` returns the token (P3).
  - On the Web, `window.__gamoStudio.token` stays in the page (`websession.mjs:33`).
  - Any page script can replace `__gamoStudioRunner.post` and answer requests: the gateway
    accepted a forged `state.hash` of zeros (P4b).

  Game code is "unsandboxed, stated" (THREAT_MODEL T-02), but the resolution table claims L-05-4
  fixed, and nothing marks Web evidence as forgeable.
- **M-5 [07] The QA-build cache verifies only the `.pck`** (`webqa.mjs:37-40`). A poisoned
  `index.html` is served on a hit with no signal (P4c); the `.wasm`/`.js` are unchecked too. Two
  concurrent misses on one key `rmSync` each other's tree (read, not run).
- **M-6 [07] The SDK pin is not enforced.** The adapter's `sdk_range` is ignored; the reference
  declares `^0.1.0` and runs 0.2.0. `sdk/README.md:22-27` states the opposite. The standalone export
  with a pinned SDK is not documented operationally.
- **M-7 [07] Captured evidence cannot show freshness.** All 10 native and all 10 Web frames are
  byte-identical. The reference's walls, coins, exit and animation target draw nothing. No test
  checks content (non-flat, motion between frames).
- **M-8 [07] "Unsupported features, headless vs Web distinctions" are untested.** Uncovered:
  headless `capture.frames`, the Web hello's missing `capture.frame`, Web 10x/20x, exact mode. The
  Web late-attach fixture knob is accepted and silently ignored.
- **M-9 [05] H-05-2 remainder.**
  - The per-gateway cap gives 5 sessions on one home (P7a).
  - Web browsers live outside the heavy slot after start, on a host that has lost its network to
    memory exhaustion.
- **M-10 [05] Restart drops the isolation breach** (P7b, `gateway.mjs:229`).

### LOW

- **L-1** Natively, `E_TICK_PAST` comes back as `E_RUNTIME`: `native.mjs:148` lacks it, while Web
  maps it. Exit code 5 instead of 2 (P2b). No test sends a past tick.
- **L-2** `until` on a missing field runs to `max_ticks` (default 100,000) and returns ok with
  `stopped_by: "ticks"` (P2d). Validate the path up front.
- **L-3** T-ADP-SYMBOLS reads only `game.<x>`. Aliases, nested members and
  `get_node(...).set(...)` (ENGINE_API) pass (P1).
- **L-4** `_shutdown` sets `paused = false` (`runner.gd:770`). The game gets up to 3 unobserved
  frames at quit (read, not run).
- **L-5** The reference has no RNG and no autosave, which ROADMAP §2's frozen dependency text
  requires; no deviation is recorded. There are no per-rule controls for the menu toggle or the
  save. Scenario coverage is not checked against the inventory.
- **L-6** Batched tick inputs (ADR-0003, ROADMAP 05 "batched inputs") are absent: one round trip
  per input.
- **L-7** `Progress.md` was not updated for 07b ("Next: the Web QA build"), against AGENTS.md.
  TESTS.md's T-ADP-DRIFT row says "Fails when —".
- **L-8** The adapter attach refuses on `clock() != 0`, not on "moved since `_ready`"
  (`runner.gd:256`). A game whose clock starts non-zero (a loaded save) is always refused.
- **L-9** The dash's 30-tick cooldown would hide a double edge in GESTURE-AT-TICK. The
  non-cooldown menu toggle would show one.

### Checked and found sound

- T-GW-ORPHAN on the Web: kill -9 of the daemon during a Web session → 7 Chromium processes gone
  in 289 ms; a new daemon reaps cleanly (P5).
- Web QA pack hash = loaded pack hash.
- QA vs release packDiff, with md5s present.
- Native = Web state hash.
- Designer notes:
  - note 1 is confirmed by M7;
  - note 2 is measured at 0.728x;
  - note 3 (`--fixed-fps`, unpaced, the runner's realtime path) is confirmed by reading.
- The 5 T-LOOP-EQUIV controls fail for the reason named.
- Saves go to private homes.
- The real `adapter.conform` path works (P8).

## Kept probes and evidence

| Probe | Shows |
|---|---|
| `probes/p1_static_blindspots.mjs` | H-1, H-2, L-3: 11/11 plants missed (`evidence/p1_static_blindspots.txt`) |
| `probes/p2_native_clock.mjs` | B-1, H-1 bypass, M-3, L-1, L-2 |
| `probes/p3_token_main.gd` | M-4 native token (`evidence/p3_token.txt`) |
| `probes/p4_web.mjs` | M-4 Web token and forged reply, M-5 cache poisoning |
| `probes/p4d_web_stop_starting.mjs`, `probes/p4e_web_stop_crash.mjs` | H-4 (E_TIMEOUT, browser leak, process exit at +90 s) |
| `probes/p5_web_orphans.sh` | Web kill -9 orphans (sound) |
| `probes/p6_gesture_barrier.mjs` | H-3 |
| `probes/p7_step05_recheck.mjs` | M-9, M-10 |
| `probes/p8_conform.mjs` | the drift mechanism works when exercised (M-1 context) |
| `probes/mutate.py`, `probes/run_mutations.sh` | M1, M2, M6 not caught; M7, M8 caught (`evidence/mutations.txt`; the first M7 variant failed for a wrong reason and is marked) |

`SHA256SUMS` covers `REVIEW.md`, `probes/`, `evidence/`, `logs/`. The worktree, run homes and temp
folders were removed after recording.


---

## Appended: the delta re-check report (unedited)

SHA-256 of the report file: `42f7e8452a100f88460302315256120140f71fa9ff0c90cb127656b8108c0c96`

# Delta re-check — GAMO Studio Step 07 (#203) fixes, and the Step 05 rows

Reviewer: the same agent context that wrote the Step 07 review (`REVIEW_STEP07.md`, appended
there). Reviewed tree: `de9d15b0` (fixes), on top of `59c61366` (Step 08). My own detached worktree
`step07-delta/wt` was removed at the end. I re-ran my own probes and mutations; I did not take the
resolution table or the designer's mutation log on trust. Line numbers are in `gamo-studio/` at
`de9d15b0`.

## Verdicts

| Step | Verdict |
|---|---|
| **07** (#203) | **met after listed non-blocking corrections.** The blocker B-1 is resolved. H-1, H-3 (polling games), H-5 and all ten mediums are resolved, shown by probes and by 5/5 mutations that are now caught. Three things must be fixed before closing: (a) the designer's own `H-4` Web test **fails on this host, 2 of 2 runs**, because a stop during a cold-cache QA build waits for the export (13 s); (b) **N-1** (high): Studio's inputs reach event-driven game handlers only by chance in gated modes, and 9 of 10 gamo games use such handlers; (c) **N-3**: switching out of realtime runs one more tick after the reply. H-2 is only partly resolved. |
| **05** (#201) | **met after listed non-blocking corrections.** B-05-1, H-05-2 and H-05-3 are resolved (H-05-3 now also on restart). H-05-1 is resolved natively and on a warm Web cache. A stop during a cold-cache Web QA build still blocks for the export (no leak, no crash). |

## Commands and load

| When (UTC) | Command | Result | Load / memory |
|---|---|---|---|
| 19:07 | `bootstrap.sh`; `npm test` | doctor pass (19); **unit 111/111** | load 0.8–2.7; 15–17 GB available; swap 8191/8191 full |
| 19:10–19:23 | `node --test --test-concurrency=1 tests/integration/slice.test.mjs tests/integration/web.test.mjs tests/integration/gateway.test.mjs` | **35 pass, 1 fail**: `H-4: stopping a Web session while it starts…` → "stop took 7693 ms". Native rates: 0.998x / 9.908x / 19.705x. Web: p95 16.9 ms, 1x = 0.75x | load 2.2 → 2.8; 16.0 GB |
| 19:23 | rerun of that test only (`--test-name-pattern "H-4"`) | **fails again**: "stop took 14951 ms" | load 3.2; 15.6 GB |
| 19:23–19:37 | probes P1b–P11 and Web probes P4, P4d, P4e, P5; then 5 mutations; `clock.test.mjs` `T-CLK-PAUSE` and `L-1, L-2, L-6` | below; clock tests 2/2 | load 1.3–2.8; 15–16 GB |

The other reviewer (Step 08) was active on this host at the same time. Only one of my Web sessions
ran at a time; none of my Web runs was refused for "one browser at a time". No process I started is
left running: the descendants of my daemons were checked by pid and start time, and every probe
process exited. The worktree was clean (`git status`) after every probe that patched it.

## Finding → status

| Finding | Status | Evidence | Can it fail? |
|---|---|---|---|
| **B-1** efs never stopped at `until`; stop tick depended on timing | **RESOLVED** | P2c: stop tick 338 with no gap and with a 1 s gap. Game tick right after the reply: 338; 300 ms later: 338. The test now has the 1 s gap and the halted check | yes: D_B1 (efs runs on its own) → T-CLK-UNTIL fails (stop tick 337 at 10x) |
| **H-1** lint blind to scenes/forms; `time.set` bypass; vacuous rate | **RESOLVED** (small residual) | P1b-A: 5/5 lint plants caught. P2a: the ALWAYS fixture can no longer be switched into step (`E_UNSUPPORTED`). The rate is now the adapter's quantum. Residual (L-D2): `Engine.get_process_frames()` in a rule and `set("process_mode", 3)` are not linted | the designer's H-1 mutation is logged; T-ADP-ELIGIBLE passed for me |
| **H-2** census blind to handlers/helpers/inner classes/scene connections; tautological hold check | **PARTLY** | P1b-A: all 4 of my shapes and the hold-reason plant are caught. P1b-B shows **4 common Godot idioms still escape** (M-D1). One more is caught only by accident: with `player.update_rule()` and a same-named function in `main.gd`, the census reports `main.gd:update_rule`, not the callee | only for the covered shapes |
| **H-3** tap at the first tick after a scene change lost | **RESOLVED for polling games**; **not for event handlers** (N-1) | P6: in step and efs, a tap at 338 → menu at 338; taps at 339/340 exact. In realtime: menu at 339 plus `input_late [[338,339]]` (reported, as designed) | yes: D_H3 (no undo) → menu at 339 instead of 338, caught |
| **H-4** Web stop-while-starting: timeout, leak, crash at +90 s | **PARTLY** | Warm cache: P4d stops at 0/300/700 ms take 80–108 ms, no browser connected, no unhandled rejection; P4e (stop while the browser launches, default 90 s timer) survives 100 s. **Cold cache: the stop waits for the QA export, 12,989 ms** (P10). The export has no abort signal (`webqa.mjs:65`, `godot.mjs:43-47`). The designer's H-4 test fails here 2 of 2 | the designer's test fails on unmodified code here |
| **H-5** three tests could not fail | **RESOLVED** | M1 → drift test fails (`'verified'` ≠ `'stale'`). M2 → the banner hold catches it (`ticks_while_held 633`). M6 → `clock_moved_before_attach (game clock 0 after _ready, 1 at attach)` | yes, all three (`evidence/mutations2.txt`) |
| M-1 no drift verdict | RESOLVED | `session.verdict` PASS / NOT-MEASURED / FAIL in the drift test (private repo) | M1 caught |
| M-2 conform without re-check, non-atomic | RESOLVED | revision re-checked before a temp + rename write (`features/adapters/commands.mjs:57-59`) | read |
| M-3 hidden game-clock motion | RESOLVED | `hidden_ticks` counted as a mismatch in gated modes; the drift test seeds one and gets FAIL. Not counted in realtime, by design | designer mutation logged; test passed for me |
| M-4 token/forgery | **MOSTLY RESOLVED** | Web: the token is not in a page global; the one-shot getter returns `null` a second time; `post` is frozen. A wrapping attempt did not answer `state.hash`. My probe's "b" defect line is a **false positive**: the hash changed because the d2 step had switched the game to realtime; a forged reply would be 64 zeros. Native: `get_tree()._token` and env are empty in `_ready`. Residual L-D1 | web test M-4 passes |
| M-5 cache checked only the pack | RESOLVED | P4c: poisoned `index.html` → `rebuilt (cached files changed)`, not served. The hash record sits next to the files it checks (protects against corruption, not tampering) | test passes |
| M-6 SDK pin | RESOLVED | `^0.1.0` → `E_VERSION` (drift test); the reference pins `^0.2.0`; README documents vendoring | test |
| M-7 identical frames | RESOLVED | 10/10 distinct native and 10/10 Web (`evidence/frames/*.sha256`); walls, exit and coins drawn | test asserts ≥ 5 distinct |
| M-8 unsupported/headless-vs-Web untested | RESOLVED | web `M-8` passes (Web 20x reported as effective 1x) | test |
| M-9 (H-05-2) per-gateway cap; browsers outside a slot | RESOLVED | P7a: gateway A 4 sessions, gateway B → `E_SESSION`. Browser slot is host-wide. After kill -9 of a daemon in a Web session: 0 orphans in 290 ms, and the next Web start succeeds (slot not stuck, P5) | gateway test |
| M-10 restart dropped the breach | RESOLVED | P7b: restart → `E_CHECK_FAILED` with the isolation report | test |
| L-1 E_TICK_PAST natively | RESOLVED | P2b | clock test |
| L-2 until on a missing field | RESOLVED | P2d: `E_SCHEMA` up front | clock test |
| L-3 seams | RESOLVED | P1b-A: alias and `node:Player` reported | unit |
| L-4 shutdown frames | RESOLVED | `runner.gd:1156` `paused = true` | read |
| L-5 RNG, autosave | RESOLVED | seeded RNG (`sparkles`) and a 600-tick autosave, both in the hashed projection | T-LOOP-EQUIV |
| L-6 batched inputs | RESOLVED | `input.batch` | clock test passed |
| L-7 Progress/TESTS | RESOLVED | both updated; the old T-ADP-DRIFT row with "—" remains next to the new one (cosmetic) | — |
| L-8 non-zero start clock | RESOLVED | `attach_nonzero` attaches at 4200 | slice test |
| L-9 double edge hidden by the cooldown | RESOLVED | the gesture test also taps the menu | test |
| **Step 05** B-05-1 | RESOLVED | web execution-point test passes (M8 was caught in the review) | yes |
| Step 05 H-05-1 | **PARTLY** | native resolved. Web warm-cache resolved (P4d/P4e). Cold-cache stop blocks 13 s (P10); no leak or crash | — |
| Step 05 H-05-2 | RESOLVED | P7a, gateway test | yes |
| Step 05 H-05-3 | RESOLVED | gateway test; restart too (P7b) | yes |

## New findings (introduced or exposed by the fixes)

### HIGH

**N-1 [07, pre-existing; the H-3 fix does not cover it] Event-driven input handlers receive
Studio's tick-addressed inputs only when the tree happens to be unpaused at the moment they are
parsed.** `_predecide` applies inputs (`runner.gd:368-371`) before it sets `paused = not will`
(`:373`). Godot skips `_input`/`_unhandled_input` for paused nodes. `_uncommit` parses its inverse
events (`:465-482`) before `_decide_tick` re-pauses (`:411-414, :420-423, :432-435`).

P9 patches the reference with an `_unhandled_input` that logs `menu` events, then taps at ticks
1/10/100/345. Events the handler received, out of 8:

| Driver | Handler received | Polled menu toggles (all modes) |
|---|---|---|
| game's own driver (realtime) | **8/8** | 1, 10, 100, 345 |
| step | **7/8** (the first press is lost) | same |
| engine-fixed-step 1x | **0/8** | same |

P9b (taps at 338/345): in step and efs 20x the handler sees `[338, false]` — a release with no press
— while the polled toggle lands at 338.

A survey of the repo finds `_input`/`_unhandled_input` handlers in 9 of the 10 games, and 4 games
have no polling at all. T-LOOP-EQUIV and every Step 07 input test use the polling reference, so they
cannot see this.

**Fix:** unpause before parsing (set `paused = false` when `will`, then apply), and pause before
`_uncommit` parses. Add an event-driven input rule to the reference and a test that counts handler
events per mode against the game's own driver.

### MEDIUM

- **N-2 [05/07] A stop during a cold-cache Web QA build waits for the export.**
  - `exportWeb` gets no abort signal (`webqa.mjs:65`), so the stop takes 12,989 ms (P10).
  - The same start on a warm cache stops in 309 ms.
  - The designer's H-4 test (bound 6 s) failed in the full run (7,693 ms) and in a rerun of that
    test alone (14,951 ms). The designer's logs show it passing on another run. On this host it
    depends on where the stop lands.

  **Fix:** pass the signal to the export (`runProcess` kills the group). Make the test either always
  hit the export phase or never.
- **N-3 [07, from the B-1/Step 08 pause rules] Switching a realtime session into step or
  engine-fixed-step can run one more tick after the reply that reported where the clock stopped.**
  - Realtime commits the next tick at the end of every iteration (`_predecide`, `runner.gd:333-337`).
  - When `clock.set` is handled in the physics callback, `_decide_tick` still runs that committed
    tick (`run = _committed`, `:441`).
  - P11: 5/12 (step) and 6/12 (efs) switches. Example: reply `paused_at_tick 40425`, then the clock
    reads 40426. No mismatch is reported.

  **Fix:** `_uncommit()` (or drop the commit) when leaving realtime; test with repeated switches.
- **M-D1 [07, H-2 residual] The census still misses common handler and call idioms** (P1b-B):
  - `connect("body_exited", _h)`;
  - `connect(Callable(other_node, "m"))`;
  - `call("m")`;
  - `tween_callback(m)`.

  A lambda rule inside an already-inventoried function inherits that function's class, so a rule
  added there after adoption passes `adapter.conform` (function granularity, by design but unstated
  as a limit).

### LOW

- **L-D1 (M-4 residual; THREAT_MODEL T-02)**
  - An autoload's `_init` runs before the runner and reads the native token from the environment
    (P3b; after the hello the token is single-use).
  - A page script or game code can still *drive* the runner through the frozen `post`. P4-d2: it
    switched the session to realtime behind the gateway; the gateway's view still said `step` and its
    eligibility check never ran.
  - Natively the same is possible through `get_tree()._request`.
- **L-D2 (H-1 residual)** `Engine.get_process_frames()` (it advances on gated frames) and
  `set("process_mode", 3)` are not linted.
- **L-D3** In realtime, an input applied late merges with the next tick's input. A tap at 338 plus
  one at 339 give one toggle; it is reported as `input_late`, and the test accepts it. Reported,
  not silent; any T-LOOP-EQUIV scenario with inputs at a game-ended hold will diverge by design.

## Mutations (mine, at de9d15b0; `evidence/mutations2.txt`)

| Mutation | Test | Result |
|---|---|---|
| M1 every session `verified` | T-ADP-DRIFT | **caught**: `'verified'` ≠ `'stale'` |
| M2 no hold gate | T-CLK-HOLD / T-LOOP-EQUIV | **caught**: banner `while_held 633` |
| M6 attach in `_process` | T-ADP-ATTACH | **caught**: `clock_moved_before_attach (… 1 at attach)` |
| D_H3 no undo of an aborted commit | T-INPUT-GESTURE-AT-BARRIER | **caught**: menu at 339, not 338 |
| D_B1 efs starts/switches running | T-CLK-UNTIL | **caught**: stop tick 337 at 10x |

These agree with the designer's `mutations_fix07.txt` for H-3, B-1 and H-5. That log also records,
honestly, H-4 mutation runs voided by a then-failing unmutated test. Its H-4 lines are "caught"
after the route-handler fix. On this host, though, the unmutated H-4 test fails, so H-4 is not
verified here.

## Kept files

`probes/` contains:
- the probes: `p1b_static.mjs`, `p2_native_clock.mjs`, `p3b_token.mjs` + `p3b_proj/`,
  `p4_web.mjs`, `p4d_web_stop_starting.mjs`, `p4e_web_stop_crash.mjs`, `p5_web_orphans.sh`,
  `p6_gesture_barrier.mjs`, `p7_step05_recheck.mjs`, `p9_event_input.mjs`,
  `p10_web_stop_build.mjs`, `p11_switch_from_realtime.mjs`;
- the harness: `mutate2.py`, `run_mutations2.sh`, `run_integ.sh`, `run_native_probes.sh`,
  `run_web_probes.sh`.

`evidence/` holds each probe's output and load, the mutation logs and the frame hashes. `logs/`
holds bootstrap, unit and integration logs with load. `SHA256SUMS` covers `DELTA.md`, `probes/`,
`evidence/` and `logs/`. The run homes and temp folders were removed.
