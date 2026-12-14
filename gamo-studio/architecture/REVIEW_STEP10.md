# Step 10 — independent review and resolution

A fresh agent context reviewed Step 10 (`d2560f93`) from its own clean checkout (unit 111/111,
`present10` + `clock` 21/21), with probes and mutations (load around 2, swap full; no timing test
failed). Archive (51 files, verified 51/51): `~/Workspace/gamo-studio-artifacts/step10/review/`
(the original under `~/Workspace/gamo-studio-review/step10/`). Verdict: **not met** (1 BLOCKER,
3 HIGH, 7 MEDIUM, 5 LOW). The report is appended unedited.

## Resolution

New tests: `tests/integration/present10r.test.mjs` (one per finding), the M-3 lint case in
`tests/unit/clock08.test.mjs`; present10's frame tests follow the session-wide repeat marking. Runs:
`~/Workspace/gamo-studio-artifacts/step10/fix10_run1.log`, `fix10_run2.log`. Mutations of the fixes:
`step10/mutations_fix10.txt`.

| Finding | Fix | Test |
|---|---|---|
| **B-1** frames captured while running mixed two ticks: idle consumers (coin AnimationPlayer, idle tween, CPU particles) one tick ahead; at 20x 0/20 fresh frames were the paused picture of their tick | the tree is unpaused for an iteration's idle phase exactly when that iteration ran a tick (`_gate`); the physics server's activity follows the commit of the next tick, so the Area2D query flush lands where it did; inputs are still parsed with the tree unpaused before the gate closes (Step 07 N-1) | `B-1`: fresh running frames equal to the paused picture of their tick — 1x 7/7, 20x 12/12, max 12/12; repeats 9/9 equal (fails on the reviewed gate) |
| **H-1** `audio: auto` keyed on the configured speed: step mode ran 248x unmuted | auto plays only at real time (realtime, or engine-fixed-step at exactly 1x outside `time.step`); `audio.audible_unpaced_ticks` counts ticks run with sound on elsewhere | `H-1`: 0 in step mode, `time.step`, 20x, max and 1x; 120 under `play` (the control) |
| **H-2** sound played 0.36 of wall time at 1x (the tree paused between ticks); music/loop policy absent | at 1x the scheduler sleeps until the next due tick (≤ 20 ms), so every iteration runs a tick and pausable players never pause; the reference plays a 2 s music loop; the policy for loops, slow motion and pause is in PRESENTATION §2 and §5 | `H-2`: playback over wall time realtime 0.999, 1x 0.992 (1.068 in the first run), 1/4x under `play` 0.361 (documented; `auto` mutes there) |
| **H-3** CLOCK §7 items (interpolation alpha, T-EVD-ALPHA, a tween in T-PRES-PHASE) dropped without a decision | CLOCK §7 amended with a recorded decision (DECISIONS "Step 10 review"): under engine-fixed-step a frame shows its tick, frames between ticks are repeats with a source frame, physics interpolation is reported; the sub-tick alpha moves to the first `exact`-mode adoption. The reference now has an idle tween (notice fade) and a physics tween (pulse turn) in T-PRES-PHASE | T-PRES-PHASE (`notice_alpha`, `pulse_rotation`), `M-5 and T-EVD-ALPHA` |
| M-1 GPU particles drift with a draw cap | detected at attach and before each capture; skipped draws while GPU particles exist are counted; `presentation.exact` false with `gpu_particles_skipped_draws`; `time.set` warns | `M-1, M-2` |
| M-2 unseeded particles and physics interpolation accepted silently | the same check: reasons `unseeded_particles`, `physics_interpolation`, in `time.state`, `capture.frames`, `session.verdict` | `M-1, M-2` |
| M-3 shader `TIME` in GDScript strings invisible to the lint; the reference declared its TIME glow presentation-game | the lint reads string contents of functions that build shaders (`Shader.new()` or a `shader_type` string), triple-quoted blocks included; `gdscan` no longer ends a function at a column-0 line inside a triple-quoted string; the glow is built in its own function, declared presentation-free | unit `T-CLK-LINT (Step 10 review M-3)`; reference lint lists one `shader_time` site, classified |
| M-4 TIME_DOMAINS and `time.domains` described the old plan (voice cap, `advance(dt)`, "until bound") | both rewritten to what is built (rows for animation and tweens, particles, shader time, interpolation, audio, background jobs; §4 audio policy) | unit `TIME_DOMAINS.md names every … consumer` |
| M-5 repeat marking restarted with every request | the runner tracks the first drawn frame of each tick; every captured frame carries `source_frame`; a repeat is frame ≠ source frame, across requests; `fresh_frames` added | `M-5 and T-EVD-ALPHA` (two captures at one tick: the second repeats the first) |
| M-6 the master-bus mute overwrote the game's own mute and stayed on in realtime | Studio records the game's mute when it mutes and restores it; leaving for realtime applies the policy | `M-6` (test hook `game_mute`) |
| M-7 background jobs only documented | the reference loads level 2 on a worker thread (`scripts/loader.gd`); the adapter reports `deferred_rule_effect` while it loads; the game also skips its tick while changing levels (not observable by the runner: the mutation passes, see below) | `M-7`: exit at 337 and level 2 attached in step, 1x and 20x; realtime: no hidden tick, no clock jump; the barrier mutation fails it |
| L-1 `presentation` empty at tick 0 | the uniform is set to 0 when built, and the adapter reads an unset uniform as 0 (two independent fixes: removing one alone is covered by the other; removing both fails the test) | `L-1` (`until presentation.pulse_game_time >= 0.5` stops at 30) |
| L-2 garbled `_audio_muted` comment | rewritten | — |
| L-3 the "pulse from wall time" mutation was caught by the lint, not by the test | noted; the reviewer's frame-counter variant is caught by T-PRES-PHASE itself | — |
| L-4 overhead is throughput only; no budget driven to its limit | overhead re-measured after the fixes (below); the capture budget is driven past its limit (601 frames → `E_SCHEMA`) | `L-4`, present10 overhead |
| L-5 no slow-motion section | PRESENTATION §5 (slow motion, pause, step) | — |

Mutations (`step10/mutations_fix10.txt`, each restored after its run): the reviewed gate (B-1), the
reviewed audio keying (H-1), the 4 ms pace (H-2), the unconditional bus write (M-6), per-request repeat
marking (M-5), unseeded particles not reported (M-2), GPU skipped draws not counted (M-1), no barrier
while loading (M-7) and both L-1 fixes removed — each fails its test. Not caught: the game ticking
while it loads (M-7's second rule; see above) and one L-1 fix alone (covered by the other).

Overhead after the fixes (present10, one run, load ≈ 2): headless max 52,859 ticks/s, with a per-tick
trace 27,284, rendered `draw_hz` 60 11,811, rendered every frame 960 (reviewer on `d2560f93`: 54,083 /
26,202 / 12,565 / 965) — the gate costs no measurable throughput.

## Delta re-check (same reviewer, on cadfec38)

Verdicts: **Step 10 met after listed non-blocking corrections**; the Step 09 delta corrections
**verified**. Archive (59 files, verified 59/59): `~/Workspace/gamo-studio-artifacts/step10/delta/`. The
reviewer re-ran unit 112/112, present10 + present10r + sched09 29/29, slice + clock 30/30, and probed the
Web path (the threaded load and source frames work there). B-1, H-1, H-2, H-3, M-2, M-3, M-4, M-5, M-7 and
L-1..L-5 resolved (L-4 accepted as partly); M-1 and M-6 partly, because of N-3 and N-2. Corrections:

| Finding | Fix | Test |
|---|---|---|
| **N-1 (MEDIUM)** `'"""'` in an ordinary string or comment opened a triple-quoted block in `gdscan.functions()`, merged the following functions and hid a game-rule wall read from the eligibility lint | `tripleAfter()`: a quote state machine that skips ordinary strings and comments | unit `Step 10 delta N-1` (three openers; functions stay apart; the wall read is attributed to its function) |
| **N-2 (MEDIUM)** a mute or unmute the game made while Studio held the bus was lost; the audible counter read Studio's intent | Studio silences with the master volume (−80 dB) and never writes the game's mute; a volume change the game makes while silenced is kept and silenced again; the counter reads what the bus lets through | present10r `Step 10 delta N-2` (unmute and a volume of 6 dB at 20x: 0 audible ticks, −80 dB, the game's 6 dB recorded; a mute at 20x is the game's at 1x) |
| **N-3 (MEDIUM)** particles scanned only at attach and capture: a GPU emitter spawned between drifted under `draw_hz` while the capture said exact | particle nodes are tracked through `node_added`/`node_removed`; skipped draws count from the moment a GPU emitter exists; reports read the live set | present10r `Step 10 delta N-3` (an emitter planted mid-run without any scan: `gpu_particles_skipped_draws`) |
| N-4 (LOW) the only capture of a paused tick counted as a repeat (no evidence frame) | `first_capture_of_tick` (session-wide); `fresh_frames` counts first captures; PRESENTATION §3 | present10r `Step 10 delta N-4`; present10 T-EVD-CONSEC |
| N-5 (LOW) TIME in a helper returning shader text missed; a "TIME LEFT" label flagged | shader text is recognised by shader syntax around TIME, in any function | unit `T-CLK-LINT (Step 10 review M-3)` extended |
| N-6 (LOW) the post-read watchdog call never fired | removed; the comment says what happens | (D-6 test) |

Mutations of these fixes: `~/Workspace/gamo-studio-artifacts/step10/mutations_nfix.txt`.

The delta report is appended unedited after the review report (SHA-256 `a8d96d733813b8695d019962bd8e25c1a264b2a1f62d2a1ec915dbd80159030c`).

---

## Appended: the reviewer's report (unedited)

SHA-256 of the report file: `706bb2c959a3e93a9c9eed67b0bf96817a917454ec96cae1f8085588c7b64dfa` (archive copy `~/Workspace/gamo-studio-artifacts/step10/review/REVIEW.md`)

# Step 10 (#206) independent review — d2560f93

Reviewer: fresh-context agent, 2026-12-14 20:44–21:10 UTC. I did not write this code. Pristine checkout
`step10/wt` (detached d2560f93); a second detached checkout `step10/probe-wt` held planted probe
consumers (`probes/probe-tree.patch`). Both are removed at the end; everything kept is listed in
`SHA256SUMS`. I ran no Web test, killed no process, and modified neither the designer's worktree nor
the main clone.

## 1. Commands and load

| Run | Command | Load before → after | Result |
|---|---|---|---|
| bootstrap | `gamo-studio/bootstrap.sh` (GAMO_STUDIO_HOME/TEST_TMP under step10/) | 1.96 | doctor pass (`bootstrap.log`) |
| unit | `npm test` | (in `unit.log`) | **111/111** |
| integration | `node --test --test-concurrency=1 tests/integration/present10.test.mjs tests/integration/clock.test.mjs` | 2.38 → 1.88; swap 8191/8191 MB full the whole session; mem avail ~18–19 GB; my probe A ran during the last ~2 min | **21/21** (`integ1.log`) |
| overhead, inside the run | same | as above | 53,414 / 26,267 / 11,914 / 938 ticks/s |
| overhead, alone | `--test-name-pattern="runtime overhead"` | 1.75 → 2.29 | 54,083 / 26,202 / 12,565 / 965 ticks/s (`overhead_alone.log`) |
| mutations | `mutations/run.sh` (one test per mutation, file restored after each; `git status` clean afterwards) | ~2 | 5/5 caught (`mutations/results.txt`) |
| probes | `node probes/p*.mjs` (gateway driven exactly like the tests; rendered sessions under the runtime's Xvfb) | 1.6–5.5 (pB peaked at 5.5) | JSON + log per probe |

Designer's overhead (45,338 / 23,445 / 10,490 / 868) reproduces in shape; my numbers are 15–20 % higher
both inside the suite and alone. No timing assertion failed, so nothing needed a solo rerun
(`T-PRES-SLOWMO-PAUSE`, the only wall-time window, passed inside the full run).

## 2. Requirement and acceptance, clause by clause

"Test fails if broken" = would an existing Step 10 test go red if this property broke (checked by
mutation where marked m1–m5, §5).

| Clause (issue #206) | Verdict | Evidence | Test fails if broken? |
|---|---|---|---|
| **Acc:** actual reference animation, particles, sound event trace at 1/10/20 | MET | coin AnimationPlayer, CPUParticles2D (fixed seed), `sfx` events; T-PRES-PHASE/AUDIO pass in my run | yes (m1, m3, m5) |
| **Acc:** phase parity at matched tick | MET at a *paused* tick; NOT for frames drawn while running | pB: idle tween, physics tween, physics-callback AnimationPlayer, smoothed Camera2D identical at ticks 130/200/260 in step/1x/10x/20x/max/draw_hz 60/mid-run 20→1→10, and at 1280×720; pG: identical across the level change + banner hold. Running: see B-1 | paused: yes (m1, m4). running: **no test** |
| **Acc:** genuine consecutive frames at controlled speed | **NOT MET** | B-1: at 10x/20x/max no running frame equals the picture of the tick it is labelled with (1/19, 0/20, 0/20); at 1x 9 of 10 frames marked repeat show a changed picture. The designer's first run asserted consecutive frames at 10x, failed, and the assertion was moved to `max` (`present10_run1.log`) | no |
| **Acc:** documented unsupported paths | PARTLY | §5 lists sub-tick interpolation, TIME, ALWAYS nodes, pitch. Missing: GPU particles under `draw_hz` (M-1), unseeded particles and physics interpolation (M-2), audio playback gated at ≤1x (H-2), step-mode playback (H-1). Contradicts CLOCK §7 and TIME_DOMAINS (H-3, M-4) | n/a |
| **Acc:** runtime overhead | MET (as throughput) | reproduced, §1. It is throughput of four configurations, not overhead against a baseline (L-4) | asserts only > 600 |
| binding / policy for AnimationPlayer / AnimatedSprite | PARTLY | by construction at paused ticks (coins, my physics-callback player); AnimatedSprite never exercised; running frames one tick ahead (B-1) | paused: yes (m1) |
| tweens | PARTLY | not in the reference; PRESENTATION §2 test column "by construction"; CLOCK §7 T-PRES-PHASE requires "one tween" on the reference. My planted idle and physics tweens hold at paused ticks (pB) | **no test** |
| particles | PARTLY | CPU + fixed seed holds; GPU differs at 20x with `draw_hz` 60 (M-1); unseeded accepted silently (M-2) | CPU: yes (m4) |
| shader time | MET (mechanism) | uniform from the tick + TIME control in FRAME-AT-TICK. Lint cannot see TIME in a GDScript-built shader and the reference declares its TIME glow `presentation-game` (M-3) | yes (control) |
| projectiles | MET | Step 09 T-PHY-PROJECTILE (not re-run by me) | — |
| camera interpolation | PARTLY / NOT for interpolation | no reference camera, no test; my smoothed Camera2D holds at paused ticks (pB); physics interpolation enabled → running frames show the player at a position of no tick (pD) | **no test** |
| game-driven UI notices | MET | "DASH!" 30 ticks; PHASE + SLOWMO pass | yes (PHASE compares `notice_left`) |
| audio triggers | MET | `sfx` event at the tick; trace equal at 1/10/20/20-play/1-mute | yes (m3, m5) |
| music / loop policy | **NOT MET** | nothing in code or docs; a looping AudioStreamPlayer plays 0.359 × wall time at 1x, 0.191 at 1/4x under Studio's per-iteration tree pause, 1.003 in realtime (pF, H-2) | no |
| background jobs | PARTLY | table row points at T-CLK-BARRIER (a deferred scene change); no thread / threaded load in the reference (`grep` finds none) | no |
| at 20x, timestamps and logical phase correct when visual frames are skipped | MET for CPU consumers at a paused tick; NOT for GPU particles | pB `efs 20 draw_hz 60` identical except the GPU variant (M-1) | no (test never sets `draw_hz`) |
| distinguish audio scheduling from playback policy | MET (design) | trigger trace vs `--audio` | yes |
| no overlapping voice storm | PARTLY | `auto` keys on the *configured* speed: step mode (the default and the tests' mode) ran 600 ticks in 40 ms (248x), 20 triggers = 496/s, master not muted; `time.step` at speed 1: 206x unmuted (H-1). No Studio voice cap; TIME_DOMAINS §4 promises one plus a dropped-trigger report (M-4) | no |
| no implied pitch-correct 20x audio | MET | stated; muted | — |
| pause / step / slow-motion semantics | PARTLY | notice lasts 30 ticks at 1/4x (2 s wall) and holds while paused; audio at 1/4x plays 19 % of wall time (H-2) | notice: yes |
| render interpolation from exact tick, frame ID, source frame ID | **NOT MET** | declared unsupported (§5) while CLOCK §7 (normative) still says "alpha … Never a constant" and assigns **T-EVD-ALPHA [10]** to this step; no decision record drops it (H-3). Frames carry frame id + tick; no source frame id; `repeat_of_previous_tick` is a boolean within one request (M-5) | no |
| independent wall-time accessibility/confirmation and I/O | MET (earlier steps) | T-CLK-DOMAIN passes in my clock.test run; T-IO-CADENCE is Step 09 | yes |
| test game events and presentation sampling at the same tick | PARTLY | same tick at paused reads; running frames mix tick T (physics) with T+1 (idle consumers) (B-1) | paused only |
| test speed transitions | PARTLY | no Step 10 presentation test with a transition; my pB transition run is identical; T-CLK-TRANSITION covers state only | no |
| test paused behaviour | MET | FRAME-AT-TICK repeat, SLOWMO pause | yes |
| test saturation budgets | PARTLY | budgets listed in §4; none driven to saturation (voices, capture at 20x, particle count); the overhead test asserts > 600 only | no |
| no frame duplication as evidence | PARTLY | repeats marked within a request; a second capture of the same tick reports its first frame fresh (pH, M-5); repeats can carry a changed picture (B-1) | m2 caught removal of marking |

## 3. Findings

### BLOCKER

**B-1. A frame drawn while the clock runs shows idle-callback presentation one tick ahead of its tick label;
frames marked "repeat" are not the previous picture.**
`sdk/godot/studio/runner.gd:332-345` — the runner's `_process` is the `MainLoop` callback, which Godot
calls *before* the nodes' idle processing and tweens of the same iteration; `_predecide()` there sets
`paused = not will` (`runner.gd:411`) for the **next** tick, so in the iteration that runs tick T the
idle consumers (measured: AnimationPlayer default callback, CPUParticles2D, idle tweens; by the same
order, not measured: AnimatedSprite2D, Timer nodes, Camera2D smoothing) advance once more iff T+1 is
committed. At a paused tick the counts agree (so every test, which
captures only at paused ticks, passes); while running they do not.
- pA2 (max): running frame labelled 52 vs paused 52 differs only in the three coins and the sparks
  (12+12+12+19 px); vs paused 53 the coins are identical and the player/pulse differ — kept as
  `evidence/*.png`, re-derived by `probes/verify_evidence.mjs`.
- pA4: in running frames at 20x and max, idle tween and idle AnimationPlayer are at **T+1**, physics
  tween and physics-callback AnimationPlayer at **T** (8/8 frames each, first 20x frame excepted).
- pA3: fresh frames equal to their tick's paused picture — 1x 10/10, 10x 1/19, 20x 0/20, max 0/20 (the
  picture at a labelled tick depends on speed); 1x: 9 of 10 `repeat_of_previous_tick` frames differ
  from the frame before.
This falsifies PRESENTATION §1 (l.15, "phase at tick T is the 1x phase at T by construction") and §3
(l.42-46, "carries … the tick it shows"; repeats "show the previous tick again") and the acceptance
clause "genuine consecutive frames at controlled speed". No test can fail: T-EVD-CONSEC never compares
a running frame with its tick's paused picture nor a repeat with its predecessor.
*Fix:* make the idle phase of an iteration follow the tick that ran in it (e.g. keep the tree paused
through the iteration's idle/tween phase when no tick ran and unpause for the next tick from a point
after it — or activate only the physics server early for the query flush; the Step 07 N-1 input
constraint must be re-proved), or, at minimum, stamp each captured frame with the presentation tick it
shows, refuse mixed frames as evidence and correct §1/§3. Add a test: a running capture at 1x/20x/max,
each fresh frame equals the paused picture of its tick and each repeat equals its predecessor; it must
fail on d2560f93.

### HIGH

**H-1. `audio: auto` mutes by configured speed, not by the rate ticks actually run.**
`runner.gd:1100-1106`. Step mode and `time.step` run ticks unpaced at speed "1", so they stay unmuted:
pF — step mode 600 ticks in 40.4 ms (247.8x), 20 triggers = **496 triggers/s, `master_muted: false`**;
`time.step` 598 ticks at 206x, unmuted. Step mode is the session default and the mode of every Step 10
test. "No voice storm" is only asserted (the flag), never measured; with `play` it rests on the
reference's own `max_polyphony 4` (`main.gd:215`). *Fix:* under `auto` mute whenever ticks run unpaced
(step mode, `time.step`, `max`) or the effective rate exceeds 1x, and test step mode and `time.step`.

**H-2. Under Studio's clock, audio playback is not wall time at ≤1x (and "music/loop policy" is absent).**
Studio toggles `SceneTree.paused` every iteration; Godot pauses every `AudioStreamPlayer` that cannot
process on each paused iteration. pF, a looping player in the reference: playback/wall = **1.003**
realtime, **0.359** at 1x engine-fixed-step, **0.191** at 1/4x, 0 while paused; `playing` was false in
most samples. PRESENTATION §2 l.36 ("Sound playback: wall time") and §5 ("never … time-stretched") are
false at the speeds where `auto` leaves sound on; a 60 ms beep is chopped across iterations. *Fix:*
decide a playback policy for paused/between-tick iterations (e.g. adapter-declared players in
`PROCESS_MODE_ALWAYS`, or mute at every speed ≠ realtime and say so), document music/loops, and test
playback position vs wall time.

**H-3. Normative contract items assigned to Step 10 silently dropped.**
`CLOCK_CONTRACT.md:178-183` still requires interpolation `alpha` "Never a constant", **T-EVD-ALPHA [10]**
(a step sequence at a virtual 60 fps over a 30 Hz sim) and T-PRES-PHASE with "one tween, one
AnimationPlayer, one particle system" on the reference. Step 10 built neither T-EVD-ALPHA nor a tween,
and PRESENTATION §5 l.68-70 says "alpha is 1" — the "Step 10 result" paragraph (l.171-175) does not
amend these lines and DECISIONS "Step 10 decisions" does not record dropping them. *Fix:* build them, or
amend CLOCK §7 with a recorded decision and mark the requirement phrase unsupported for EFS.

### MEDIUM

**M-1. GPUParticles2D does not follow ticks when frames are skipped.** PRESENTATION §1 l.12-13 lists
`GPUParticles2D` with a fixed seed among by-construction consumers. pB: a planted fixed-seed GPU system
is pixel-identical at ticks 130/200/260 in step, step, 1x, 20x (`draw_hz` 0) but **differs at 20x with
`draw_hz` 60** (all three ticks): GPU particles advance on drawn frames. The suite never sets `draw_hz`
with a capture. *Fix:* state it in §2/§5 or force drawing for GPU-particle games; add the case.

**M-2. Conditions of the by-construction claim are not checked.** Unseeded CPUParticles2D: three
different pictures at tick 100 (step, step, 20x), session start not refused, `time.lint` lists it only
as an unclassified particle site (pD). Physics interpolation (`SceneTree.physics_interpolation`): paused
frames are right, running frames draw the player ~96 px off any tick (pD). *Fix:* lint/adapter check for
`use_fixed_seed` and physics interpolation, or declare them unsupported.

**M-3. Shader TIME in GDScript is invisible to the lint, and the reference mis-declares it.**
`timelint.mjs:41,85` scans `.gdshader`/scene shaders only; the reference's TIME glow is a GDScript string
(`main.gd:209`) inside `_build_presentation`, declared `presentation-game` (`studio.json:84-86`), and
`time.lint` passes with no `shader_time` site (pH). §5 l.71-72 says TIME consumers "are declared
presentation-free". *Fix:* scan shader code in GDScript strings; split the declaration.

**M-4. TIME_DOMAINS and `time.domains` were not updated.** `TIME_DOMAINS.md:84` "Step 10 caps voices per
sound … and reports dropped triggers" (not built); l.44 / `domains.mjs:21` animation mechanism "manual
callback + advance(dt)"; l.46-47 / `domains.mjs:23-24` FX "engine default until bound", "T-EVD-ALPHA
(Step 10)"; `domains.mjs:26` "voices capped (Step 10)". Agents reading `time.domains` get the old plan.

**M-5. Repeat marking is per request.** `evidence/commands.mjs:32` compares only with the previous frame
of the same capture: two captures at one paused tick both report their first frame fresh
(`repeated_frames` 1 each, same picture; pH). No source-frame reference exists.

**M-6. The master-bus mute leaks into game and realtime state.** pF: a game that muted its own master
bus is **unmuted** when Studio goes 20x → 1x (`_apply_audio_policy` writes bus 0 unconditionally);
`time.set --mode realtime` returns before `_apply_audio_policy` (`runner.gd:1064-1070`), so the master
stays muted under the game's own driver (state 300 ms later: realtime, `master_muted: true`). The Web
path calls the same code; untested (no Web test in this step, none run by me).

**M-7. Background jobs are only documented** (PRESENTATION l.38): the reference has no thread or
threaded load; T-CLK-BARRIER exercises a deferred scene change.

### LOW

- **L-1.** `adapter.gd:69` — `float(get_shader_parameter("game_time"))` is null at tick 0: `state.get
  presentation` returns `{}` and `time.advance --until presentation.*` is refused E_SCHEMA "no field"
  at tick 0 (pH).
- **L-2.** `runner.gd:110` — `_audio_muted` carries three unrelated old comments (inputs applied late,
  uncommitted ticks, hidden clock motion).
- **L-3.** `mutations.txt` entry "pulse uniform from wall time" was caught by the eligibility lint at
  session start (E_UNSUPPORTED), not by the phase comparison; my lint-invisible variant (m1, frame
  counter) is caught by T-PRES-PHASE itself, so the claim holds in substance.
- **L-4.** "Runtime overhead" is throughput of four configurations; no baseline isolates what Step 10
  adds (per-iteration pause toggling, projection). No saturation budget is driven to its limit.
- **L-5.** PRESENTATION has no slow-motion section; behaviour at 1/4x (stepwise presentation, gated
  audio) is only implicit.

## 4. What holds (checked, not assumed)

- Paused-tick pixel identity is robust, not lucky: other ticks (130/200/260), 1280×720, a mid-run
  20x→1x→10x change, `draw_hz` 60, idle and physics tweens, a physics-callback AnimationPlayer, a
  smoothed Camera2D (pB); across the level change + banner hold, coin phase equal in all modes (pG; one
  uncommit in every mode, same tick).
- The TIME control genuinely breaks identity; repeats inside one paused capture are marked.
- Trigger traces equal at 1/10/20; `play`/`mute` honoured; SLOWMO window passes.

## 5. Mutations (`mutations/results.txt`, each restored; tree clean afterwards)

| # | Mutation | Test | Result |
|---|---|---|---|
| m1 | pulse uniform from `Engine.get_physics_frames()` (lint-invisible) | T-PRES-PHASE | FAILS (caught) |
| m2 | `repeat = false` (designer's #2) | T-EVD-CONSEC | FAILS (caught) |
| m3 | `auto` never mutes (designer's #1) | T-PRES-AUDIO | FAILS (caught) |
| m4 | sparks `PROCESS_MODE_ALWAYS` (designer's #4) | T-PRES-FRAME-AT-TICK | FAILS (caught) |
| m5 | `auto` mutes only at max | T-PRES-AUDIO | FAILS (caught) |
| — | the existing B-1 behaviour, H-1, H-2, M-1 | all Step 10 tests | pass on d2560f93 (not caught) |

## 6. Not checked

Web path (no Step 10 Web test; instruction); audible output (only playback position and bus state);
exact-mode games (none adopted); T-PHY-PROJECTILE and T-IO-CADENCE (Step 09, not re-run).

## 7. Verdict

**not met** — B-1 fails the acceptance clause "genuine consecutive frames at controlled speed" and the
normative frame-evidence claims, with no test able to see it; H-1..H-3 leave "no voice storm",
"music/loop policy" and "render interpolation" unmet or contradicted by the normative contract.

## 8. Files

`probes/` (scripts, JSON results, logs, `probe-tree.patch`, `png.mjs`), `evidence/` (3 PNGs for B-1),
`mutations/` (script, logs, results), `integ1.log`, `unit.log`, `overhead_alone.log`, `bootstrap.log`;
hashes in `SHA256SUMS`.

---

## Appended: the delta re-check report (unedited)

SHA-256 of the report file: `a8d96d733813b8695d019962bd8e25c1a264b2a1f62d2a1ec915dbd80159030c` (archive copy `~/Workspace/gamo-studio-artifacts/step10/delta/DELTA.md`)

# Delta re-check — Step 10 review corrections (04809b0a) and Step 09 delta corrections, at cadfec38

Reviewer: the Step 10 reviewer (same context as `step10/REVIEW.md`), 2026-12-14 22:45–23:20 UTC.
Clean checkout `step10-delta/wt` (detached cadfec38) for the tests, the pristine probes and the
mutations. A second checkout, `step10-delta/probe-wt`, holds my planted consumers
(`probes/probe-tree.patch`). Both checkouts are removed at the end; GAMO_STUDIO_HOME and
GAMO_STUDIO_TEST_TMP pointed under this folder. I ran one rendered or browser job at a time, killed
no process and touched no real save folder. Another session's `gs-clock` tests (under
`~/Workspace/gamo-studio-home/test-tmp`) were running on the host part of the time.

**Prior-work checks:**
- My report is appended to `REVIEW_STEP10.md` byte-identical (SHA-256 706bb2c9…, `diff` empty).
- The archive copy verifies 51/51.

## Commands and load

| Run | Result | Load (1-min), swap |
|---|---|---|
| `bootstrap.sh`, `npm test` | doctor pass; **112/112** (`unit.log`) | ~1.2; swap 8191/8191 MB full all session, ~19 GB available |
| `node --test --test-concurrency=1 tests/integration/present10.test.mjs present10r.test.mjs sched09.test.mjs` | **29/29** (`integ1.log`, 22:47–22:54) | 1.74 → 1.61 |
| `slice.test.mjs` + `clock.test.mjs` (my addition: the new gate touches input, barrier and hold paths) | **30/30** (`integ2_slice_clock.log`, 23:02–23:13) | 1.89 → 1.51 |
| probes `probes/p*.mjs` (rendered and Web one at a time; headless in between) | JSON + log each | 1.3–4.0 (pR 4.0, pF/pG 3.2) |
| mutations `mutations/` (each restored, tree clean after) | 2/2 caught | ~1.6 |

Overhead after the fixes, in my suite run: 52,641 / 26,331 / 12,756 / 1,044 ticks/s. Before the
fixes it was 54,083 / 26,202 / 12,565 / 965. The gate costs no throughput.

No timing test failed, so none needed a solo rerun.

**Designer's logs, verified (not trusted):**
- `fix10_run1` shows H-2 failing (6/7). `fix10_run2` shows M-7 failing (14/15: the loader made 0 polls).
- `regress_fix10.log` is 87/88: T-ADP-DRIFT failed on the verdict shape. `regress_fix10_slice2.log` is
  15/15 after that assertion was updated.
- `dfix_run1` 29/29, `dfix_regress` 62/62.
- No designer log shows present10 + present10r at 15/15 in one run, as the commit message states.
  `regress_fix10` covers all 15 tests, and my run passed them.

## Step 10 findings → status

| Finding | Status | Evidence |
|---|---|---|
| **B-1** running frames mixed two ticks | **RESOLVED** | See the B-1 notes below. |
| **H-1** `auto` keyed on the configured speed | **RESOLVED** | Step mode: 600 ticks at 224x, 20 triggers (447/s), `master_muted: true`. `time.step` at 1x: 185x, muted (pF). present10r H-1: 0 audible unpaced ticks. Residual: N-2. |
| **H-2** sound 0.36 of wall time at 1x | **RESOLVED** | Playback / wall time: realtime 1.001, 1x 1.009 (`playing` true in 7/7 samples), 1/4x muted, paused 0 (pF); 0.993 in present10r. Cost: see the 1x pace note below. |
| **H-3** contract items dropped | **RESOLVED** | CLOCK §7 amended with a DECISIONS record (sub-tick alpha moves to the first exact-mode adoption). The reference has idle and physics tweens checked by T-PRES-PHASE (`notice_alpha`, `pulse_rotation`). Frames carry `source_frame`. |
| M-1 GPU particles under a draw cap | **PARTLY** | Emitter present at attach (pB2): picture differs, and Studio says so — `exact: false`, `gpu_particles_skipped_draws`, 96 skipped draws, verdict and `time.set` warning. Emitter the game spawns after attach: **not reported** (N-3). |
| M-2 unseeded particles, physics interpolation | **RESOLVED** (same gap as N-3 for later nodes) | Planted by the game at `_ready` (not via the hook), each is reported in the capture and the verdict (pB2). |
| M-3 shader TIME in GDScript invisible to the lint | **RESOLVED** for the reference; new defects | `time.lint` on the reference: one `shader_time` site, classified, ok (pH). The fix introduced N-1; the helper case is missed (N-5). |
| M-4 TIME_DOMAINS / `time.domains` stale | **RESOLVED** | No stale phrase is left (voice cap, `advance(dt)`, "until bound", T-EVD-ALPHA). PRESENTATION §6 states that voice capping is not built. |
| M-5 repeat marking per request | **RESOLVED** | Two captures at one paused tick share `source_frame`, native (pH) and Web (pW: frames 445–449 → source 441). Residual semantics: N-4. |
| M-6 Studio's bus mute leaked | **PARTLY** | A game mute set before Studio mutes survives 20x→1x. Leaving for realtime unmutes (pF). A mute the game changes while Studio holds the bus is lost (N-2). |
| M-7 background jobs only documented | **RESOLVED** | Threaded load of level 2 behind `deferred_rule_effect`. Natively: exit 337 and attach 2 in step, 1x and 20x, with level-2 presentation parity at ticks 400/460 in step, 1x, 10x, 20x (twice) and max (pG); realtime: 2 attaches, no hidden tick, no jump. **Web** (nothreads build, pW): exit 337, attach 2, 1 barrier, 1 poll, hidden 0, jumps 0. |
| L-1 `presentation` empty at tick 0 | **RESOLVED** | Tick 0 reads `pulse_game_time` 0; `until presentation.*` at tick 0 is accepted (pH). |
| L-2 garbled comment | **RESOLVED** | `runner.gd:110` rewritten. |
| L-3 mutation caught by the lint | **RESOLVED** (noted) | — |
| L-4 overhead is throughput only; no budget at its limit | **PARTLY** (accepted) | Overhead re-measured. Only the capture count limit is driven, as a schema refusal. |
| L-5 no slow-motion section | **RESOLVED** | PRESENTATION §5. |

**B-1 notes:**
- pA2 (max): running frames equal the paused picture of their tick, 0 px different. The old 12–14 px in
  the coins and sparks are gone.
- pA3, fresh running frames equal to their tick's paused picture: 1x 9/9, 10x 20/20, 20x 20/20, max
  20/20. Before the fix: 10/10, 1/19, 0/20, 0/20.
- pA3, 1x: 0 of 11 repeats changed picture (before: 9 of 10).
- pA4: idle tween, idle AnimationPlayer, physics tween and physics-callback AnimationPlayer all show
  tick T (20x and max).
- My mutation (gate reverted to `paused = not will`) fails present10r B-1.

**1x pace note (H-2):** read latency at 1x is now p50 16.7 ms / p95 16.8 ms (one tick; ≤ 4 ms
before), 20.4 ms at 1/10x, 2.2 ms paused, 0.8 ms at 20x. It runs 59.8 ticks/s with 0 degraded and
0 re-based (pT). CLOCK §12 declares "a read waits at most one tick". On the Web at 1x there is no
regression: 60 ticks/s, 60 drawn frames/s, ping the same as paused (pW).

**The new gate** (`_gate`, `runner.gd:436`; questions from the request):
- Inputs to event handlers and Area2D flush timing match step mode at step, 1/2x, 1x, 20x and max:
  the same `[tick, kind]` for coins (Area2D), `mark` (`_unhandled_input`) and dash; game clock =
  tick; hidden 0 (pE).
- slice + clock pass 30/30: T-INPUT-EVENT-HANDLERS, T-INPUT-GESTURE-AT-TICK and -AT-BARRIER,
  T-CLK-BARRIER, T-CLK-HOLD, T-LOOP-EQUIV.
- Holds and barriers: one uncommit in every mode; level 2 at the same phase in every mode (pG).
- Realtime: M-7 row; T-LOOP-EQUIV.
- I found no defect in the gate.

## Step 09 delta corrections → status

| Finding | Status | Evidence |
|---|---|---|
| D-1 mode change during an advance | **RESOLVED** | pS: during a paced 1x advance, `--mode step` and `--mode realtime` give `E_SESSION`; a same-mode speed change is accepted; the advance completes 240/240. During a step-mode 200,000-tick advance, `--mode engine-fixed-step` gives `E_SESSION` and the advance completes. The reverse order (realtime pending, then an advance) was tried 25 times: always `E_UNSUPPORTED`, never left unanswered (pR). |
| D-2 pause counted one tick short | **RESOLVED** | pS: 36/36 pauses at 20x, 1/2x and max end an advance with `tick − from_tick = executed_in_request` and `paused_at_tick = tick =` the pause reply. Game clock = tick, hidden 0. |
| D-3 equal-tick order untested | **RESOLVED** | The test exists and passes. The designer's X8 mutation is caught (log). I did not rerun it. |
| D-4 queued advances after a pause | **RESOLVED** | CLOCK §12: "Controls overtake queued requests …". |
| D-5 `debt_bound_ticks` docs and schema | **RESOLVED** | `time/commands.mjs:61` and `COMMANDS.md:751` say "0 = the default, 100 ms …"; `bound_set` and `degraded` are in the output schema. |
| D-6 watchdog untested | **RESOLVED** (LOW note N-6) | The 12 s block test passes. The designer's mutation without the post-request stamp crashes the session (log). |
| G-2 `Callable(other, "m")` untested | **RESOLVED** | My mutation: the census regex restricted to `Callable(self, …)` → T-ADP-CENSUS fails: "scripts/player.gd:_idiom_e not reported". |

## New findings (introduced by the fixes, or left by them)

### MEDIUM

**N-1. The new triple-quote tracking in `gdscan.functions()` merges functions when `"""` appears in an
ordinary string or a comment. This hides wall-clock reads from the eligibility lint.**
- Where: `src/workspace/gdscan.mjs:35-39` counts `"""`/`'''` on the raw line, with no string or
  comment awareness.
- pL: `var s := '"""'` or `# docs use """ blocks` in `a()` folds every later function into `a`, so a
  wall read in `b()` is reported in `a`.
- pL2: with `a()` declared `wall-guard`, `efsLint` misses a game-rule `Time.get_ticks_msec()` in the
  next function: **[] findings**. The control, a plain string, gives `wall-clock read@g.gd:rule_cooldown`.
- Not a problem before the fix: the old `functions()` ignored quotes.
- Fix: track triple quotes with the same string/comment state machine as `timelint.stringsByLine`.
  Test the two cases above.

**N-2. While Studio holds the master bus muted, a change the game makes to its own mute is lost. The
H-1 counter cannot see it.**
- Where: `runner.gd:1221-1233`. The game's mute is recorded only at the moment Studio mutes.
  `_audible_unpaced` (`runner.gd:574`) counts Studio's intent, not the bus.
- pF2 (a): at 20x the game unmutes (test hook `game_mute` off). The bus plays at 20x
  (`bus_muted: false`, one sfx triggered), yet `master_muted: true` and **`audible_unpaced_ticks: 0`**.
- pF2 (b): the game mutes itself at 20x; back at 1x Studio restores its stale record and **unmutes
  the game** (`bus_muted` false).
- A game that applies saved audio settings on a level load at 20x hits (a).
- Fix: each iteration Studio holds the mute, if the bus was unmuted, record the game's new wish and
  re-mute. Count audible ticks from `AudioServer.is_bus_mute(0)`.

**N-3. Conditions are scanned only at attach and at the start of a capture. A GPU emitter the game
spawns later drifts under `draw_hz`, and the capture still answers `exact: true`.**
- Where: `runner.gd:488`, `:656`, `:1066`. Skipped draws count only while `gpu_particles > 0` from the
  last scan.
- pB2: the game adds a fixed-seed GPUParticles2D at its first dash (tick 20) and runs at 20x with
  `draw_hz` 60. The frame at tick 100 differs from step (`fbf78f15…` vs `b111dd63…`).
- Yet `capture.frames` reports `exact: true`, reasons `[]`, `gpu_draw_skipped: 0`. A later
  `session.verdict` turns false only because draws were skipped after the capture's scan.
- The same blind spot holds for unseeded particles that are spawned and freed between scans (not
  probed).
- Fix: follow `SceneTree.node_added`/`node_removed` for particle nodes (cheap) instead of point scans.
  Count every skipped draw and decide at report time.

### LOW

- **N-4.** The only captured picture of a paused tick is a "repeat" (`fresh_frames: 0`): its source is
  the uncaptured frame the advance drew (pH: both frames of both captures are repeats). PRESENTATION
  §3 says "a repeat is never new evidence", so the main evidence pattern (advance to T, capture)
  yields no evidence frame by that rule. present10 now asserts this behaviour. Suggest defining
  "fresh" as the first *captured* frame of a tick, or saying in §3 that a repeat of an uncaptured
  source is the evidence of its tick.
- **N-5.** Lint edges (pL):
  - TIME in a helper that returns shader text without `shader_type` or `Shader.new()` in that function
    is not found: `helper_time` → no site.
  - A UI string "TIME LEFT" in a shader-building function is flagged as `shader_time` (`label_time`).
- **N-6.** The new `_watchdog()` call right after `_read_lines()` (`runner.gd:983`) is effectively a
  no-op: `_last_link_ms` is stamped just before reading and again after every handled request. The
  comment's "a request that blocks longer than the watchdog is judged at once" is therefore not what
  happens. The 12 s test passes because of the post-request stamp. Reword the comment or remove the
  call.

## Mutations (mine; each restored; `git status` clean after)

| Mutation | Test | Result |
|---|---|---|
| `_gate`: `paused = not will` (the reviewed form) | present10r B-1 | FAILS (caught): "1: a repeat differs from the picture of its tick" |
| census `Callable(...)` only for `self` | unit T-ADP-CENSUS | FAILS (caught): `scripts/player.gd:_idiom_e not reported` |

## Verdicts

- **Step 10: met after listed non-blocking corrections**
  - B-1, H-1, H-2 and H-3 are resolved and covered by tests that fail without the fix.
  - N-1, N-2 and N-3 (MEDIUM) and N-4..N-6 (LOW) remain.
- **Step 09 delta corrections: verified**
  - D-1..D-6 and G-2 are resolved, with independent probes (pS, pR) or my own mutation (G-2).
  - N-6 is a comment-level note.

## Kept files

`probes/` (scripts, JSON, logs, `probe-tree.patch`, `png.mjs`), `mutations/` (scripts, logs,
results), `integ1.log`, `integ2_slice_clock.log`, `unit.log`, `bootstrap.log`; hashes in
`SHA256SUMS`.
