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
