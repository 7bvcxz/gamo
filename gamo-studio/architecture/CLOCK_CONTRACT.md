# GAMO Studio — Clock contract (normative)

This is the precise meaning of game time under Studio. ARCHITECTURE §6 and ADR-0005 summarise it;
where they differ, this file wins. Every rule has one sentence of semantics and the test that
proves it (test IDs are created by the step named in brackets). Written for the Step 02 freeze
after the challenge in `REVIEW_STEP02.md` (findings C-1…C-4, C-10, C-17, C-21) and corrected after
the re-review (N-1, N-2, N-3, N-6, N-7, N-8, N-12).

Terms. **Tick**: one quantum of game time, numbered from 0 (`int64`). **Quantum**: the game's own
base unit, declared by the adapter (Corn 1/30 s; Momonium, Popcorn 1 ms; Motorio, Windup a fixed
`dt`). **rate**: quanta per second = 1/quantum. **Batch**: the ticks the scheduler runs between two
rendered frames. **Barrier**: a condition that ends a batch early. **Hold**: a game-owned reason
not to advance (the game pausing itself). **Pause**: a Studio-owned reason not to advance.

## 1. Modes

| Mode | Who advances game time | Used for |
|---|---|---|
| `realtime` | the game's own driver, untouched | 1x regression, human feel, recording the reference run of T-LOOP-EQUIV |
| `exact` | Studio's scheduler, through the adapter's `step`/`present` (the game's own code, ADAPTER_CONTRACT) | accelerated QA for games with a custom tick |
| `engine-fixed-step` | the engine, launched with `--fixed-fps <rate>`, paced by Studio with pause gating (§6) | games whose rules run in `_process(delta)`/`_physics_process` or use Godot physics |
| `step` | only explicit `time.step` / `time.advance` | inspection, frame evidence |
| `max` | as fast as possible, headless | batch simulation |

A session's mode family is fixed at launch: `engine-fixed-step` is a process-level flag, so a
session cannot switch between it and `exact` [07]. The physics rate follows the launch flag, not the mode: a session launched with
`--fixed-fps R` runs R physics steps a second in every mode, `realtime` included (Step 28, §6; the
part-1 review measured a realtime-fixed Corn session at 30 with a project rate of 60).

## 2. Attach point (C-3; corrected after re-review N-1)

The adapter attaches in the runner's **first `MainLoop` callback** (`_physics_process` or
`_process`, whichever comes first) after the main scene's `_ready`. At that point no node
`_process`/`_physics_process`, deferred call, `await` continuation, `SceneTreeTimer` or autoload
`_process` has run (measured by the re-reviewer, `review02b/probes/attach_out.txt`). The runner
**never changes the game's `process_mode`** (an earlier version of this section added the scene
with `PROCESS_MODE_DISABLED`; that does not stop children with their own mode, a game that sets its
own mode in `_ready` — Popcorn does, `popcorn-glory/app/main.gd:48` — deferred calls, awaits or
timers, and restoring the mode would overwrite the game's own).

Native sessions start the runner with `--script`, so the engine does not add the main scene and the
runner instances it. On a **Web QA build** the runner is `run/main_loop_type`, and the engine adds
`run/main_scene` before `_initialize`: the runner **adopts `current_scene`** and never instances a
second one (spike S2a did, and ran two Corn instances — SPIKES S2a correction).

At attach the runner records the game's own clock value and the initial state hash. If the game's
clock has moved since `_ready`, the session refuses time commands (`E_SESSION`,
`clock_moved_before_attach`).

Test **T-ADP-ATTACH** [07]: across 5 launches, native and Web, the game counter at attach equals its
post-`_ready` value and exactly one game scene exists; a seeded runner that attaches at frame 5
fails; two seeded games — one that sets `PROCESS_MODE_ALWAYS` in `_ready`, one whose `_ready` awaits
`process_frame` before starting its clock — either attach cleanly or are refused, and never tick
unobserved.

## 3. Holds and pauses (C-1; corrected after re-review N-2, N-7)

- Order per tick `T`: (1) apply the inputs and environment inputs addressed to `T` (and flush
  gestures, §5); (2) ask the adapter `hold() -> Array[reason]`; (3) if held, tick `T` does not run —
  its applied inputs stay applied — and the scheduler asks again next frame; otherwise run `T`.
  (Asking before applying would deadlock games whose input ends a hold: Windup's press ends its
  focus pause, `windup/src/app/main.gd:170-176`.)
- Holds come from the game (Corn: portrait; Momonium: background session; Windup: focus; Popcorn:
  its pause reasons); Studio's own `time.pause` is a hold with reason `studio`.
- Every time response reports `held: {reasons, ticks_while_held}`. `ticks_while_held` is the change
  of the **game's own clock** during held intervals and must be 0. It is the observation that makes a
  hold bypass visible: a hold starts and ends at the same tick, so comparing states at equal ticks
  alone cannot see an adapter that ignores it.
- A hold or environment input in a replay carries `frames`: how many rendered frames it lasts.
  Inputs addressed to one tick are applied in `seq` order, and after an input with `frames: k` the
  scheduler runs `k` rendered frames (with the tick not advancing if the game is held) before it
  applies the next input of that tick — so a recorded hold start and hold end at the same tick become
  a real interval in which a bypassing adapter would advance the game clock (delta re-check D-1).
  `ticks_while_held` is measured by the game's own clock over that recorded interval, independently
  of what the adapter's `hold()` reports.
- The manifest lists every `hold_reason` (`contracts/studio-manifest.schema.json`), and the
  frame-loop inventory (ADAPTER_CONTRACT §4) contains each of them.
- Tests: **T-CLK-HOLD** [07] on the reference (which carries a hold rule): entering the hold at 1x,
  10x and 20x keeps `ticks_while_held = 0` for the declared frames; the reported reasons match; a
  seeded adapter that ignores `hold()` fails; a seeded input-ends-hold case does not deadlock. On
  Corn [28]: a portrait viewport at 20x keeps `sim.tick` unchanged for 300 rendered frames.

## 4. Anchor, target, due ticks and debt (corrected after re-review N-6)

- `target(t_wall) = floor((t_wall − anchor_wall) × rate × num / den)` for speed `num/den`;
  `due = target − executed_since_anchor`; after a frame's batch, `debt = due − ran` if positive.
- The anchor **re-bases** (anchor_wall := now, executed_since_anchor := 0) **only** on resume from a
  hold or pause and on a speed change. A barrier frame (§5) and a re-attach do not re-base: their
  wall time counts toward the target, so their cost shows up as debt.
- Debt is a **wall-pacing deficit, not missing ticks**: tick `n+1` always follows tick `n`. At a
  re-base, outstanding debt is reported once (`debt_rebased_ticks`) and added to the session's
  cumulative `debt_rebased_ticks_total`; no tick is skipped.
- **Effective speed** = executed ticks ÷ (wall time outside holds and pauses) ÷ rate, over the
  session and over a recent window; both are reported.
- Overrun policy: `degrade` (keep running at the achievable rate; effective speed and debt in every
  response) or `fail` (`E_CLOCK_OVERRUN` when the cumulative deficit — current debt plus
  `debt_rebased_ticks_total` — exceeds the bound).
- Tests: **T-CLK-RATE** (executed ticks = target at 1x/10x/20x on the reference; effective speed
  measured) and **T-CLK-NODROP**: the **game's own** tick or ms counter and the tick stamps on the
  game's events agree with the scheduler tick for tick; a seeded adapter that skips one tick fails
  (the check must not use the scheduler's counter alone — LESSONS L-10) [07 provisional, 09
  hardened].

## 5. Batches and barriers (C-2; corrected after re-review N-8)

- A batch is split at every tick that has a scheduled input: the inputs for tick `T` are applied,
  then (for gesture inputs) `Input.flush_buffered_events()` is called, then the hold query (§3), then
  tick `T` runs. Gestures injected with `Input.parse_input_event` are otherwise invisible to per-tick
  sampling until the next frame (`review02_runs/gesture_buffer_probe.txt`).
- **A tick that carries a gesture input is the last tick of its engine frame.** Edge queries
  (`is_action_just_pressed`, `is_action_just_released`) stay true for the rest of the engine frame
  (same probe), so a later tick in the same batch would see the edge again.
- `step(n)` returns `{executed, barrier}`; `barrier` ∈ {`scene_change_pending`,
  `deferred_rule_effect`, `hold`}. On a barrier the scheduler ends the batch, runs one engine frame
  (so deferred calls, signals and the scene change resolve), re-attaches if the scene changed
  (ADAPTER_CONTRACT §2) and continues; that frame's wall time counts toward the target (§4).
- The adapter declares the game paths that use deferred calls or `await` in rule flows (Momonium's
  sale: a new `Simulation` handed off and `reload_current_scene.call_deferred()`,
  `momonium/src/app/main.gd:1160-1173`), and raises `deferred_rule_effect` when one is pending.
- Predicates for `time.advance until …` and `max` runs are evaluated **after every tick**, so the
  stop tick is the same at every speed (C-21).
- Tests: **T-CLK-BARRIER** (a rule-triggered scene change at tick T inside a 20-tick batch; the state
  at T+k equals the one-tick-per-frame run; a seeded adapter that ignores the barrier fails),
  **T-INPUT-GESTURE-AT-TICK** (a key gesture at tick T inside a batch takes effect exactly at T at
  1x/10x/20x; its reference rule uses `is_action_just_pressed` and must have exactly one effect),
  **T-CLK-UNTIL** (an `until` predicate stops at the same tick at 1x/10x/20x) [07].

## 6. Engine-fixed-step mode (C-4; corrected after re-review N-3)

- Launch: `godot --fixed-fps <R> …` with `physics_ticks_per_second = R`, so every engine frame is
  exactly one physics tick and one `_process` of `1/R` s, independent of wall time (spike S2c).
- Pacing: the runner is the main loop, so its callbacks run whether or not the tree is paused. It
  gates the scene tree with `get_tree().paused`: it unpauses for exactly the frames that are due (§4)
  and pauses otherwise, and it **sleeps** between due frames instead of spinning (under
  `--fixed-fps` an ungated loop runs as fast as it can). `Engine.max_fps` does not pace this mode
  (measured headless ≈170x at `max_fps` 600 and 1,200, `review02_runs/engine_fixed_step_probe.txt`);
  pause gating preserves physics digests (same file, headless).
- **What pause gating does not stop** (measured, `review02b/probes/efs_gating_out.txt`): a default
  `SceneTreeTimer` (process_always) fired at physics tick 19 instead of 31, and a
  `PROCESS_MODE_ALWAYS` node got 197 process calls instead of 119. Inferred, not measured: shader
  `TIME` and the AudioServer also advance per gated frame. A game that pauses the tree itself would
  be unpaused by the gate.
- `time.step n` = unpause for exactly `n` frames; speed changes and pauses go through the same gate;
  an input for tick `T` is applied before the frame that is tick `T`.
- **Eligibility** (a lint at adoption and on every adapter change) refuses, in rule paths: wall-clock
  reads (`Time.get_ticks_*`, `Time.get_unix_time*`, OS clocks); nodes with `PROCESS_MODE_ALWAYS` or
  `PROCESS_MODE_WHEN_PAUSED`; `create_timer` without `process_always = false`; tweens with
  `TWEEN_PAUSE_PROCESS`; game writes to `SceneTree.paused` (unless declared as a hold reason the gate
  never overrides); `physics_ticks_per_second ≠ R`; `physics/2d/run_on_separate_thread`. Corn and
  Gunslinger (wall-clock game time) and Popcorn (`main.gd:48` sets its own process mode; wall read
  at `:362-366`) are not eligible.
- **Amended at Step 28 (part 1): the physics rate and a game's clock seam.** The runner sets
  `Engine.physics_ticks_per_second` to the launch rate R in `_initialize`, before any game code runs
  (`session.probe` reports the project's rate as `physics_rate_project` when it differs), so every
  engine frame is exactly one physics step: under `--fixed-fps 30` a project rate of 60 ran two
  physics steps per frame (measured: 119 physics callbacks in 60 frames), and the runner decided two
  ticks per frame. A project rate other than R is refused **unless** the adapter declares a **clock
  seam** and nothing in the game depends on the physics step. A game whose rules run in its own frame
  loop may take its ticks from this mode through that seam: a `_physics_process` that runs one tick
  per physics step, switched off in the game's own `_ready` as shipped and switched on only by its
  adapter, declared in the manifest as `clock_seam` (`where`, `switch`, `reason`). The declared seam is
  not engine physics only when (amended after the part-1 review, F1):
  - its file's `_ready` switches physics processing off **unconditionally**: `set_physics_process(false)`
    as a statement of `_ready`'s own top level, with no `return` or `await` before it;
  - no other `set_physics_process` in the game passes anything but a literal `false`, except inside the
    declared `switch` function, and no game code calls that switch — **by name either** (amended at
    Step 28 part 3, the part-2 review's P4 R2): a string naming the switch (`call("studio_seam", …)`,
    `call_deferred(&"studio_seam", …)`, `Callable(self, "studio_seam")`) counts as a call;
  - nothing else depends on the physics step (`gdscan.mjs` `physicsUses`): physics callbacks, bodies and
    areas, the physics servers, the physics delta, rate or frame count, the `physics_frame` signal (an
    `await` or a handler), timers, tweens, animation players and cameras processed in the physics step
    (in scripts and in scenes), tile physics layers, physics interpolation (a read of its fraction, a
    node mode, the project setting); and (part 3, P4 R12 and R4) the engine's **internal** physics step —
    `set_physics_process_internal` with anything but a literal `false`, `NOTIFICATION_PHYSICS_PROCESS`
    and `NOTIFICATION_INTERNAL_PHYSICS_PROCESS` — and navigation agents and obstacles (their path and
    avoidance run on the physics step).

  Without a declared seam a project rate other than R is refused as before Step 28. The review planted
  each of these in a copy of Corn; the first version accepted five of them (`corn28.test.mjs`
  T-EFS-PHYSRATE-PLANTS), the part-1 correction five of the part-2 review's (R1, R2, R4, R12; all
  refused since part 3, the same test, and T-CORN-SEAM-INERT for the shipped game).

  **What the lint cannot see** (stated at part 3; round 5's D41 added one): it reads GDScript text and scene files, a line at a time: a read broken over
  two lines (at its dot, or before its parenthesis after a backslash) passes, and so do
  `(Time).get_ticks_msec()`, `Time.call("get_ticks_msec")`, a method kept in a variable (`var f = Engine.get_physics_frames`) and `.callv(Array())`. (What follows a `#` inside a string
  was hidden from the lints; every one of them reads past it now, T-LINT-HASH.) It does not
  see (a) an engine class not on its list whose built-in processing runs on the physics step — it names
  the physics bodies, areas, casts, shapes, joints' bones, vehicles, soft bodies, navigation agents and
  obstacles, and the process-callback properties of timers, tweens, animation players and trees and
  cameras; a node type outside these that processes internally on the physics step would pass;
  (b) C# or GDExtension code; (c) a call built at run time from pieces (`call("studio_" + "seam")`,
  `str_to_var`, an expression evaluated from data), including a clock or frame-rate read through an alias of the
  singleton (`var e = Engine; e.get_frames_per_second()`, Step 28 round-2 D12 — the enum spelling
  `Performance.Monitor.TIME_FPS`, a space before the parenthesis or around the member dot, and a method reference
  `.call()`/`.callv([…])` are found: every line is read in one call form, `callForm`). It also over-refuses harmlessly: the word
  `physics_frame` in a string is refused (review P4 R7). The runtime checks are the backstop for all
  three: the pinned 1x A/B (`corn-ab-1x`: the production path against Step 27's hashes) and the
  time-equivalence matrix (a rule on the physics step diverges at another speed; the part-2 review's
  M-A, a wall-time rule hidden in a declared wall-guard function, was caught there at tick 98). Corn (quantum 1/30, project rate 60,
  no engine physics) is eligible on these terms: its own pacer reads the wall clock only in
  `Main._realtime_ticks`, which never runs under Studio's clock (PILOT_CORN.md §2.1). The adapter
  learns the runner's mode at attach (`ctx.mode`) and on every change (`clock_mode(mode)`,
  ADAPTER_CONTRACT §2); in realtime the game's own driver stays untouched (§1).
- **Tick phase: where a tick ends** (Step 29, SDK 0.2.1). One iteration of the engine is: the main loop's
  `_physics_process`, every node's `_physics_process`, the main loop's `_process`, every node's `_process`, deferred
  calls, drawing (measured; `step29/`). Until Step 29 the runner's tick boundary (the state read, the hash, `until`,
  checkpoints, the next tick's inputs) was in the main loop's `_process`: after the physics step, **before** the nodes'
  `_process`. That is the end of a tick for a game whose rules run in the physics step (the reference, Corn's seam). For a
  game whose rules run in `_process(delta)` (Motorio) it is the middle of one: its clock had not moved, a hash was half a
  tick old, a checkpoint tore the tick in two and a key addressed to tick T reached the rules of tick T−1. An adapter
  declares which it is, in the manifest (`tick_phase`) and in `capabilities()`:
  - `physics` (the default): as before.
  - `idle`: the boundary runs after the last node's `_process` (a node of the runner's with the last priority). One tick is
    then one physics step and one `_process` of every node, whole.
  - `deferred` (Step 30, SDK 0.2.2): the boundary is itself a deferred call, made by that last node, so what the nodes put off to
    the end of the frame (`call_deferred`, `set_deferred`) has run before it, and what that puts off in turn, three deep (**T-LATE-BOUNDARY**).
    A call put off a fourth time runs after the boundary. For a game that lays its controls out in such calls:
    asked where a button is under `idle`, it answered with the place before the layout (Momonium). **T-DEFERRED-LAYOUT**.
  Everything else in this contract is unchanged. Its cost to every game, asked for or not, with everything else Step 29 added to
  the runner: about 0.8 µs a tick at `max` (the reference, headless: 46,100 ticks/s before, 44,500 after, means of three alternating
  runs each; the runs of one side lie as far apart; `step29/regress/overhead-ab2.log`).
  **Limit:** `Input.is_action_just_pressed`/`_released` polled in `_process`
  does not see an input delivered at the idle boundary (Godot stamps the edge with the frame it was parsed in; the physics
  step of the next tick does see it, and events reach their handlers). A game that polls edges there is refused under `idle`
  (T-TICK-PHASE, `conformance.mjs`). **A second limit:** deferred calls, `SceneTreeTimer`s and tweens run after every node's `_process`,
  so after this boundary (measured by the Step 29 review: `until later >= 72` on a value a deferred call sets stopped at tick
  73). "Whole" above means the nodes' callbacks. The same check refuses a game under `idle` when it finds one of them in the code
  (`call_deferred`, `set_deferred`, a timer, a tween, a connection made `CONNECT_DEFERRED`); it does not see a deferred connection
  written in a scene file or as a number, nor `queue_free()`, whose node is gone after the boundary. `deferred` moves the boundary
  behind deferred calls (Step 30); timers and tweens still run after it. One that only moves a picture is named in the manifest's
  `after_boundary` with that reason; any other is refused. Tests: **T-TICK-IDLE** (a fixture game, with the old boundary as the failing control),
  **T-TICK-PHASE**.
- **Adapter-stepped `exact` mode cannot step Godot physics** (Godot 4.7 has no script-level physics
  step; the engine runs at most `max_physics_steps_per_frame` wall-paced steps per frame). A game that
  uses Godot physics uses this mode. **Decided now: the reference project uses engine physics**, so
  this mode is built and tested in Step 07.
- Tests: **T-PHY-STEP** [07] on the reference: chunked stepping with pauses gives the same digests as
  a continuous run at ticks 60/300/600; effective speed reported at 10x/20x; a seeded default
  `SceneTreeTimer` and a seeded `ALWAYS` node in rule paths are refused by the lint and, if forced
  through, make the digest comparison fail. **T-EFS-LINT** [07]: a seeded rule-path
  `Time.get_ticks_msec()` is refused.

## 7. Presentation (C-10; corrected after re-review N-3, N-12)

- Presentation consumers bound to game time get their time from the scheduler, by explicit
  mechanisms per consumer type: `AnimationPlayer`/`AnimationTree` with the manual process callback
  and `advance(dt)`; tweens paused and driven by `custom_step(dt)`; `GPUParticles2D/CPUParticles2D`
  via `speed_scale` and `preprocess` (tolerance, declared); a global shader parameter for game time
  instead of `TIME`; game-tick timers in place of `SceneTreeTimer`. Binding consumers the **game**
  creates (its tweens, timers, players) needs a seam per consumer, listed in that game's adoption.
  Engine-fixed-step mode does **not** bind engine-time consumers automatically (§6).
- These engine APIs are the intended mechanisms; each is verified on the reference project in
  Step 10 before any adapter relies on it, and replaced in this file if it does not behave as stated.
  **Step 10 result** (`PRESENTATION.md`): under engine-fixed-step none of them is needed — every
  unpaused iteration is one tick with the fixed `dt`, so frame-driven consumers follow ticks by
  construction (measured: the same rendered frame at a tick in step, 1x, 10x and 20x). The explicit
  mechanisms remain the plan for `exact`-mode games and are bound at their adoption; shader time is
  game time only through a uniform set from the tick.
- Everything else is wall time; the adapter's clock-domain inventory lists it, and T-PRES-PHASE is
  declared `unsupported` for it with the reason.
- Interpolation `alpha` (**amended after the Step 10 review, H-3**; DECISIONS "Step 10 review"):
  - **engine-fixed-step and step** (every mode built so far): a drawn frame shows the state after the
    tick it is labelled with, in every consumer (the tree runs only in iterations that run a tick,
    PRESENTATION.md §1). There is no sub-tick interpolation: a frame drawn between two ticks shows the
    earlier tick again and is reported as a repeat with the `source_frame` that first showed it. A game
    that enables Godot's physics interpolation draws positions between ticks from frame timing; Studio
    reports it (`presentation.exact: false`, reason `physics_interpolation`) instead of claiming it.
  - **`exact` mode** (an adapter-stepped tick; first adopter Corn): `alpha = clamp(target_real −
    executed, 0, 1)` where `target_real` is the unfloored target (1 when behind); in a step sequence
    alpha comes from the sequence's virtual frame clock. Never a constant. Built and tested with the
    first `exact`-mode adoption (ROADMAP Steps 27–30), not before: no game or fixture of Studio runs
    `exact` mode today.
- Tests: **T-PRES-PHASE** [10] on the reference (an idle tween, a physics tween, an AnimationPlayer, a
  particle system, a shader uniform: the logical state at tick T equals the 1x state at T, at
  1x/10x/20x/max); **T-PRES-RUNNING** [10 review] (frames captured while running are the paused
  picture of their tick); **T-EVD-ALPHA** [10, as amended] (at 1/2x every frame between ticks is a
  repeat with the picture of its source frame; a planted physics interpolation is reported). The
  original T-EVD-ALPHA (sub-tick interpolation at a virtual 60 fps over a 30 Hz sim, a seeded constant
  alpha failing) moves to the first `exact`-mode adoption.

## 8. I/O cadence (C-17)

Each adapter classifies every periodic write (autosave, checkpoint saves) as game-time or wall-time
cadence. Game-time cadence at 20x means 20 times the writes per wall second; the run reports writes
and bytes per wall second and per game hour. Test: **T-IO-CADENCE** (Corn at 20x with saves on
reports effective speed and write count; with a game-time cadence, writes per game hour are equal
at 1x and 20x) [09, 28].

## 9. Environment inputs (C-11)

Focus, visibility, viewport size/orientation and locale change game state in several games
(Corn's focus-out cancels input and saves; Momonium backgrounds and saves). They are an
**environment-input class** in the command log, with ticks. The launcher fixes the viewport and
suppresses spontaneous focus/visibility changes (Xvfb, Playwright); anything that happens anyway is
recorded; a replay re-injects them. Test: **T-RPL-ENV** (a recorded focus-out at tick T replays to
equal hashes; an unrecorded one injected during replay is the first divergence at T) [13].

## 10. What "no silent loss" means, precisely

1. No tick ID is skipped: the game's own counter is consecutive (T-CLK-NODROP).
2. Wall-pacing debt is voided only at the re-base events of §4, and every voiding is reported.
3. Holds stop game time exactly as in play, observed as `ticks_while_held = 0` (T-CLK-HOLD,
   T-LOOP-EQUIV v2).
4. Every rule the game runs per tick or per frame runs under Studio; every census site of the game
   is classified (ADAPTER_CONTRACT §4) — the census guarantees no site is left unclassified, the
   adoption review checks that the classification is right.
5. `realtime` mode may drop ticks (it is the game's production driver); its runs are labelled
   `realtime` and are never used as evidence of equivalence except as the T-LOOP-EQUIV reference,
   where the recorded applied-input ticks make the comparison exact.

## 11. Step 08 hardening: the commands, exact arithmetic and the committed tick

Added at Step 08 (#204); where §4–§6 said less, this section is normative. Time domains around the
game clock are in `TIME_DOMAINS.md`.

- **Commands.** `time.state` (inspect), `time.set` (mode and speed), `time.pause`, `time.resume`,
  `time.step` and `time.advance`; every answer carries the tick, the game's own clock, requested and
  effective speed (segment, window, session), debt, simulated time (game seconds as a reduced
  rational) and wall time (running, paused, held), and the guard state (TIME_DOMAINS.md §3).
- **Speed** is a reduced rational `num/den` with numerator and denominator ≤ 10,000, between 1/1000x
  and 1000x, written `N`, `N/D` or as a decimal (`0.25` = 1/4); or `max` (one tick per engine
  iteration, as fast as the engine runs). Speed 0 is not a speed: it is `time.pause`. The gateway
  (`src/core/clock.mjs` `parseSpeed`) and the runner (`parse_speed`) accept exactly the same
  grammar (T-CLK-ACCUM compares them).
- **Exact target.** `target = floor(elapsed_us × rate × num / (den × 10^6))` is computed in integers
  (`target_ticks`: `(e / D) × R + ((e mod D) × R) / D` with `R = rate·num`, `D = den·10^6`), exact
  wherever the result fits int64 — a session of decades. Floating point is wrong on ~4.6 % of random
  vectors (T-CLK-ACCUM: 139 of 3011), so it is never used.
- **The committed tick.** At the end of iteration N the runner decides whether iteration N+1 runs a
  tick, and if so applies that tick's inputs (CLOCK §5, the gesture probe). That decision is final:
  iteration N+1 runs the committed tick even if a re-base (a speed change, a resume) happens in
  between — the re-base makes it the new anchor's first tick. Before Step 08 a re-base between the
  two discarded the decision and the tick ran later, after its just-pressed edge had passed: under a
  storm of `time.set` every dash was lost (T-CLK-COMMIT, revert-proven).
- **Pause** (`time.pause`) is a Studio pause, not a hold: it takes effect at the next tick boundary
  (a tick already committed still runs) and is answered at the end of that iteration with
  `paused_at_tick`, which is final. While paused no tick runs and no debt accrues; the engine keeps
  iterating (wall-guard nodes such as an accessibility toast keep their wall time). Pause is offered
  in engine-fixed-step and step modes; in realtime the game's own driver owns time (`E_UNSUPPORTED`).
- **Resume** re-bases the anchor: the paused interval is never caught up (T-CLK-PAUSE; without the
  re-base 1,875 ticks ran in the first 252 ms).
- **Advance** (`time.advance N | until`) runs at the session speed and **ends paused at exactly its
  last tick** in engine-fixed-step (`paused_at_tick` = `tick`), answered at the end of the iteration
  of its last tick; an advance started from a paused clock re-bases first. In step mode it runs as
  fast as the engine can. `until` that already holds is answered at once with `until_met_at_tick`.
  **Step** (`time.step N`) runs exactly N ticks as fast as the engine can and stays paused; it needs
  a paused clock or step mode (`E_SESSION` otherwise). A free-running clock is `time.resume`.
- **Guard.** `Engine.time_scale`, the physics rate and `max_physics_steps_per_frame` belong to
  Studio under its clock (TIME_DOMAINS.md §6, `E_CLOCK_GUARD`).
- **Engine-fixed-step starts paused** (Step 07 review B-1): a session launched in engine-fixed-step
  is paused at tick 0, and switching into engine-fixed-step from step or realtime pauses at the
  current tick. Time runs only through `time.advance`, `time.step` or `time.resume`; a delay between
  two requests never changes where an advance stops.
- **An aborted commit is undone** (Step 07 review H-3). An Area2D signal of tick T is delivered in the
  next iteration's physics flush — after the runner committed tick T+1 and applied its inputs. If that
  flush starts a barrier or a hold (a scene change, a game pause), tick T+1 does not run in that
  iteration: the runner then parses the inverse of each action it applied (the tree is held, so no
  node sees it) and queues the inputs again; they are applied once more in the iteration before T+1
  really runs. While the game holds, only environment inputs and the adapter's `hold_actions` are
  applied (they are what can end a hold); `_applied_through` stays at the last tick that ran, so
  inputs for the held tick are still accepted.
- **Realtime records late inputs.** The game's own driver may run a tick before Studio could apply
  its inputs (it ends its own hold and ticks in the next frame). Such an input is applied as soon as
  possible and recorded as an `input_late` event with the tick it was addressed to and the tick it
  was applied for (`late_inputs` in the clock view) — never silently. Step and engine-fixed-step
  have no late inputs.
- **Hidden ticks** (Step 07 review M-3, Step 08 review H-2): motion of the game's own clock that no
  scheduled tick explains is counted (`hidden_ticks`) and is a clock mismatch — in an iteration that
  ran no tick, before a tick (since the end of the last iteration), inside a tick (more than one), and
  across a re-attach (`reattach_jumps`: the new scene's clock must be where the scheduler left it —
  the last clock seen under Studio's clock; under the game's own driver, the clock at attach plus the
  counted ticks, because the old scene ticks once more in the barrier frame and its hand-off drops
  that tick, measured by the full regression).
  `session.verdict` also fails when the game's clock moved by a different amount than the scheduled
  ticks since attach.
- **Declared re-bases** (Step 28 part 2, the part-1 review's F5 and F6). The relation between the
  scheduler's tick and the game's clock (`game_clock_at_attach`: the game's clock at scheduler tick 0)
  moves only by declaration, each counted (`rebases`, `rebase_last`, a `clock_rebase` event) and never
  hidden time:
  - **leaving realtime**: in realtime every engine iteration counts as a tick, which is the reference's
    driver (one tick per physics step) but not a driver that paces its ticks on the wall clock (Corn:
    30 a wall second while the engine iterates uncapped). The realtime segment is never evidence
    (§10.5): its mismatches move to `realtime_mismatches`, and the relation is re-based from the game's
    clock when the Studio clock takes over;
  - **a fixture the session asked for that moves the game's clock**: the adapter's command answers
    `clock_rebase` (Corn: `load_save`, whose reloaded scene starts at the save's tick, re-based at its
    re-attach; `reset`, re-based at once, a tick of the same iteration judged against the clock it
    reached before the reset).
  - **A fixture states the clock it re-bases to** (Step 28 part 3, the part-2 review's P9): its answer
    carries `clock_rebase_to` (Corn: `reset` 0, `load_save` the tick in the save's payload). The runner
    compares the game's clock with it — at once for a reset, at the re-attach for a reload — and a
    different clock is counted: one mismatch, the difference as hidden ticks, `rebases_off_target`, a
    `clock_rebase_mismatch` event, so the verdict fails. `rebase_last.expected` names the stated clock. Under Studio's clock
    only: in realtime the reloaded game's own pacer may tick before the re-attach, and realtime is never evidence (§10.5).
    The review's M-C (an adapter whose reset also ran three ticks) was re-based to 3 with the verdict PASS;
    corn-clock-28 §5 now plants it (the adapter's fixture-only `reset_ticks` control) and requires FAIL.
    A fixture that states no clock is re-based to whatever the game's clock is, as before: the trust is
    then the adapter's. Not changed (P9's second note): a reload the session asked for re-bases at the next
    re-attach; if that reload never re-attaches, the flag stays set — the adapter's barrier holds every
    tick until a re-attach, so no tick can run in between, and the first re-attach is then re-based.

  Every tick after a re-base must again move the clock by exactly one; `session.verdict` reports the
  re-bases and is PASS when nothing else was counted. A re-attach the session did not ask for, a clock
  that moves inside or between ticks, stays a mismatch.
- **A switch to realtime taken back** before it happened (`time.set realtime` then another mode before
  the iteration ended) does not switch later, and keeps an engine-fixed-step clock paused.
- **An advance counts only its own ticks** (Step 08 review H-1): a tick that ran in the iteration
  before the request was read is not the request's; `tick − request.from_tick = executed_in_request`.
- **A same-mode, same-speed `time.set` does not re-base** (it is idempotent); a speed change carries the
  partial tick in progress to the new speed instead of dropping it (Step 08 review M-2: a storm of
  `time.set` at 1x ran 1 tick in 2 s before; now ~60 a second).
- **Effective speed counts running time only** (Step 08 review M-3): the segment and the one-second
  window are measured over running wall time, so a pause or hold neither counts nor decays them; step
  mode with nothing to run is `idle` (`wall.idle_ms`), not running. `running + paused + held + idle` is
  the attached time.
- **Event-driven input** (Step 07 delta N-1): the tree is unpaused before a committed tick's inputs are
  parsed and paused before an undo parses its inverse events, so `_input`/`_unhandled_input` handlers
  receive exactly what polling sees. Leaving realtime drops the commit the game's driver made (N-3).
- **`max` is a capability** the adapter declares in its manifest `speeds`; other speeds run and are
  marked `speed_verified: false` when the adapter was not verified at them; on the Web the answer
  warns that at most one tick runs per browser frame.
- Tests (all on the reference, `tests/integration/clock.test.mjs`): **T-CLK-ACCUM**, **T-CLK-RATE**
  (exact counts at 1/4, 1, 2, 5, 10, 20x and max; effective speed within 10 %), **T-CLK-PAUSE**,
  **T-CLK-TRANSITION** and **T-CLK-ORDER** (speed changes and pauses mid-action give the step-mode
  hash and the same (tick, seq) events), **T-CLK-COMMIT**, **T-CLK-DOMAIN**, **T-CLK-SYSTIME**,
  **T-CLK-TIMESCALE**, **T-CLK-GUARD**, restart from tick 0; unit: the speed grammar, the BigInt
  model (`simulate`: no drift over a simulated day at 1/3x), T-CLK-LINT.

## 12. Step 09: the bounded scheduler, overload and rendered acceleration

Added at Step 09 (#205). Measured numbers live in `architecture/SCHEDULER.md`.

- **One tick per engine iteration, never a bigger step.** Under engine-fixed-step every iteration is
  exactly one physics step of the fixed `dt` (`--fixed-fps R`). Acceleration is more iterations per
  wall second, never a larger `dt` and never several physics steps folded into one: Godot 4.7 has no
  script-level physics step (`physics_step_api: false` in `session.probe`), so adapter-stepped
  physics is **unsupported**, and `Engine.time_scale` (a larger `dt`) changes outcomes (a 720 px/s
  bullet tunnels through an 8 px target; T-PHY-PROJECTILE).
- **Overload.** When the engine cannot run the due ticks (a slow tick, a loaded host), the ticks
  still run one after another — none is dropped — and the deficit is wall pacing: `debt_ticks`,
  `debt_rebased_ticks_total`, effective speed (segment, window, session, per request). The policy is
  set with `time.set --overrun degrade|fail --debt-bound-ticks N`; a bound always exists (default:
  100 ms of ticks at the requested speed, at least 2). `degrade` (default) keeps the debt within the
  bound by dropping the backlog of wall pacing past it (counted in `debt_rebased_ticks_total` and
  `overrun.degraded`): the clock runs at the achievable rate and never repays an overload in a burst
  above the requested speed (Step 09 review B-1). `fail` stops the clock at a tick boundary when the
  cumulative deficit since the policy was set passes the bound and fails the running advance with
  `E_CLOCK_OVERRUN` ("nothing was dropped"), recording `overrun.tripped_at_tick` = `paused_at_tick`;
  `time.advance`, `time.step` and `time.resume` are then refused until `time.set --overrun` resets it.
- **Controls during an advance.** `time.set`, `time.pause` and `time.resume` do not wait behind a
  running advance: they act at the next tick boundary (a speed change applies to the running advance;
  a pause ends it with `stopped_by: paused`, every tick it ran counted). A **mode** change is refused
  with `E_SESSION` while an advance runs (it would leave the advance unanswered; Step 09 delta D-1).
  Controls overtake queued requests: a pause ends the running advance only — an advance queued behind
  it then runs from the paused clock, as any `time.advance` on a paused clock does (delta D-4). Reads
  are answered between ticks, so a read waits at most one tick (a 200 ms tick delays a read by up to
  200 ms). Inputs and game commands wait behind a running advance, in the order they were sent. Behind
  one that stands because the game **holds** (any reason but the frames of an `env.send`, which end by
  themselves), what can end the hold goes ahead of the advances (a focus, a tap, the game's own command;
  Step 30, **T-WAY-OUT**), in the order it was sent and ahead of nothing else (**T-LINE-ORDER**): it
  would wait for itself otherwise.
- **Production lag policy is different and is not QA.** The game's own driver (realtime) lets Godot
  run at most `max_physics_steps_per_frame` (8) physics steps a frame and drops the rest of the
  elapsed time: under load, game time falls behind wall time for good (measured in T-SCHED-OVERLOAD).
  Realtime runs are labelled and never used as clock evidence (§10.5, `session.verdict`).
- **Rendered acceleration.** A rendered session at high speed draws at most `draw_hz` frames per wall
  second (`time.set --draw-hz 60`; `RenderingServer.render_loop_enabled` per iteration); simulation
  steps and drawn frames are distinct and both are reported (`render.frames_drawn`,
  `render.frames_skipped`, `render.iterations`). A capture draws every iteration (its frames are
  consecutive) and therefore runs at the draw rate. Frames from a fast run are presentation at a tick,
  not evidence of the ticks in between (THREAT T-09).
- **The canvas gate** (Step 29). `render_loop_enabled` stops the renderer, not the game: every `CanvasItem` that asked for a
  redraw still runs its `_draw`, headless included. A game that paints itself in `_draw` pays for pictures nobody sees
  (Motorio: about 4 of 5.6 ms a tick). An adapter with `draw_gate(open)` (ADAPTER_CONTRACT §2) is told when no frame can be
  seen — always in a headless session, between drawn frames under `draw_hz` — and holds its canvas back; it is opened in the
  iteration whose frame is drawn, which repaints all of it from that tick's state. `render.canvas_open` and
  `render.canvas_gated_ticks` report it. On the Web a `draw_hz` now takes effect too (still at most one tick a browser frame).
  Test: **T-DRAW-GATE**.
- **Responsiveness.** The runner answers reads in every iteration; a long advance at `max` does not
  block `time.state` or `session.ping` (they bypass the per-session mutation queue).
- **I/O cadence (§8).** The reference autosaves every 600 game ticks (game-time cadence): the same
  writes per game hour at 1x and 20x, about 20 times the writes per wall second (T-IO-CADENCE).
- Tests: `tests/integration/sched09.test.mjs` — T-SCHED-30HZ-20X, T-SCHED-OVERLOAD, T-PHY-PROJECTILE,
  T-SCHED-RESPONSIVE, T-IO-CADENCE.
