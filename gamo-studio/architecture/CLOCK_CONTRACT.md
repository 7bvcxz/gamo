# GAMO Studio — Clock contract (normative)

This is the precise meaning of game time under Studio. ARCHITECTURE §6 and ADR-0005 summarise it;
where they differ, this file wins. Every rule has one sentence of semantics and the test that
proves it (test IDs are created by the step named in brackets). Written for the Step 02 freeze
after the challenge in `REVIEW_STEP02.md` (findings C-1…C-4, C-10, C-17, C-21).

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
session cannot switch between it and `exact` [07].

## 2. Attach point (C-3)

The runner adds the game's main scene with `process_mode = PROCESS_MODE_DISABLED`, so `_ready`
runs but no node processes; the adapter attaches (switches the game's own driver off, connects
its taps); the runner records the game's own clock value and the initial state hash, then restores
the scene's process mode. If the game's own clock has moved between `_ready` and attach, the
session refuses time commands (`E_SESSION`, `clock_moved_before_attach`).
Test: **T-ADP-ATTACH** — across 5 launches, native and Web, the game counter at attach equals its
post-`_ready` value; a seeded runner that attaches at frame 5 fails [07].

## 3. Holds and pauses (C-1)

- Before each tick the scheduler asks the adapter `hold() -> Array[reason]` (Corn: portrait;
  Momonium: background session; Windup: focus; Popcorn: its pause reasons). A held tick is **not
  due**: no tick runs, and every response reports `held: {reasons}`.
- The manifest lists every `hold_reason` the game has; the frame-loop rule inventory
  (ADAPTER_CONTRACT §4) must contain each of them.
- Studio's own pause (`time.pause`) is a hold with reason `studio`.
- Tests: **T-CLK-HOLD** on the reference (which carries a hold rule): entering the hold at 1x, 10x
  and 20x stops the game tick and every game-time system; the reported reasons match; a seeded
  adapter that ignores `hold()` fails [07]. On Corn: a portrait viewport at 20x leaves `sim.tick`
  unchanged for 300 rendered frames [28].

## 4. Anchor, due ticks and debt

- `due(t_wall) = floor((t_wall − anchor_wall) × rate × num / den) − executed_since_anchor`, with
  speed `num/den`.
- The anchor **re-bases** (anchor_wall := now, executed_since_anchor := 0) on: resume from a hold
  or pause, any speed change, a barrier that ran an engine frame (§5), and re-attach.
- **Debt** = `due − executed` when positive. It is a wall-pacing deficit, not missing ticks: tick
  `n+1` always follows tick `n`. When the anchor re-bases, outstanding debt is reported once as
  `debt_rebased_ticks` and is no longer owed by wall time; no tick is skipped.
- Overrun policy per session: `degrade` (keep running at the achievable rate; effective speed and
  debt in every response) or `fail` (`E_CLOCK_OVERRUN` when debt exceeds the bound).
- Tests: **T-CLK-RATE** (executed ticks = target at 1x/10x/20x on the reference, measured effective
  speed) and **T-CLK-NODROP**: the **game's own** tick or ms counter and the tick stamps on the
  game's events are compared with the scheduler's count; they must agree tick for tick; a seeded
  adapter that skips one tick must fail (the check must not use the scheduler's counter alone —
  LESSONS L-10) [07 provisional, 09 hardened].

## 5. Batches and barriers (C-2)

- A batch is split at every tick that has a scheduled input: the inputs for tick `T` are applied,
  then (for gesture inputs) `Input.flush_buffered_events()` is called, then tick `T` runs. Gestures
  injected with `Input.parse_input_event` are otherwise invisible to per-tick sampling until the
  next frame (measured, `review02_runs/gesture_buffer_probe.txt`).
- `step(n)` returns `{executed, barrier}`; `barrier` ∈ {`scene_change_pending`,
  `deferred_rule_effect`, `hold`}. On a barrier the scheduler ends the batch, runs one engine frame
  (so deferred calls, signals and the scene change resolve), re-attaches if the scene changed
  (ADAPTER_CONTRACT §2), re-bases the anchor, and continues.
- The adapter declares the game paths that use deferred calls or `await` in rule flows (Momonium's
  sale: a new `Simulation` handed off and `reload_current_scene.call_deferred()`,
  `momonium/src/app/main.gd:1160-1173`), and raises `deferred_rule_effect` when one is pending.
- Predicates for `time.advance until …` and `max` runs are evaluated **after every tick**, so the
  stop tick is the same at every speed (C-21).
- Tests: **T-CLK-BARRIER** (a rule-triggered scene change at tick T inside a 20-tick batch; the
  state at T+k equals the one-tick-per-frame run; a seeded adapter that ignores the barrier fails),
  **T-INPUT-GESTURE-AT-TICK** (a key gesture at tick T inside a batch takes effect exactly at T at
  1x/10x/20x), **T-CLK-UNTIL** (an `until` predicate stops at the same tick at 1x/10x/20x) [07].

## 6. Engine-fixed-step mode (C-4)

- Launch: `godot --fixed-fps <R> …` with `physics_ticks_per_second = R`, so every engine frame is
  exactly one physics tick and one `_process` of `1/R` s, independent of wall time (spike S2c).
- Pacing: the runner gates the scene tree with `get_tree().paused` (the runner itself runs with
  `PROCESS_MODE_ALWAYS`): it unpauses for the number of frames that are due (§4) and pauses
  otherwise. `Engine.max_fps` does **not** pace this mode (measured: ≈170x regardless of 600/1,200,
  `review02_runs/fixedfps_cap_probe.txt`); pause gating preserves physics digests
  (`engine_fixed_step_probe.txt`).
- `time.step n` = unpause for exactly `n` frames; speed changes and pauses go through the same gate;
  an input for tick `T` is applied before the frame that is tick `T`.
- Eligibility (a lint run at adoption and on every adapter change): no wall-clock read
  (`Time.get_ticks_*`, `Time.get_unix_time*`, OS clocks) in rule paths; `physics_ticks_per_second`
  equals `R`; no `physics/2d/run_on_separate_thread`. Games that read the wall clock for game time
  (Corn, Gunslinger) are not eligible.
- **Adapter-stepped `exact` mode cannot step Godot physics** (Godot 4.7 has no script-level physics
  step, and the engine runs at most `max_physics_steps_per_frame` wall-paced steps per frame). A game
  that uses Godot physics uses `engine-fixed-step`.
- Tests: **T-PHY-STEP** on the reference (chunked stepping with pauses gives the same digests as a
  continuous run at ticks 60/300/600; effective speed reported at 10x/20x), **T-EFS-LINT** (a seeded
  rule-path `Time.get_ticks_msec()` is refused) [07 if the reference uses engine physics, else 09].

## 7. Presentation (C-10)

- Presentation consumers bound to game time get their time from the scheduler, by explicit
  mechanisms per consumer type: `AnimationPlayer.advance(dt)` with the player's process callback set
  to manual; `Tween.custom_step(dt)` on tweens created with `set_process_mode` manual or paused and
  stepped; `GPUParticles2D/CPUParticles2D` via `speed_scale` and `preprocess` (tolerance, declared);
  a global shader parameter for game time instead of `TIME`; `SceneTreeTimer` replaced by
  game-tick timers in the adapter's binding. In `engine-fixed-step` mode all engine-time consumers
  are bound automatically.
- These engine APIs (`AnimationMixer` manual callback mode + `advance`, `Tween.custom_step`,
  particle `speed_scale`/`preprocess`, `RenderingServer.global_shader_parameter_set`) are the
  intended mechanisms; each is verified on the reference project in Step 10 before any adapter
  relies on it, and replaced in this file if it does not behave as stated.
- Everything else is wall time; the adapter's clock-domain inventory lists it, and T-PRES-PHASE is
  declared `unsupported` for it with the reason.
- In `exact` mode the interpolation `alpha` passed to `present` is the scheduler's fractional due
  (`(t_wall − anchor_wall) × rate × speed − floor(…)`), never a constant.
- Tests: **T-PRES-PHASE** on the reference (one tween, one AnimationPlayer, one particle system: the
  logical state at tick T equals the 1x state at T, at 1x/10x/20x) [10]; **T-EVD-ALPHA** (a
  step-mode sequence at a virtual 60 fps over a 30 Hz sim shows sub-tick interpolation; a seeded
  `alpha = 1` fails the consecutive-motion check) [10].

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

1. Tick IDs are consecutive in the game's own counter (T-CLK-NODROP).
2. No due tick is discarded; debt only re-bases at the events listed in §4, and that is reported.
3. Holds stop time for the game exactly as in play (T-CLK-HOLD, T-LOOP-EQUIV v2).
4. Every rule the game runs per tick or per frame runs under Studio (ADAPTER_CONTRACT §4).
5. `realtime` mode may drop ticks (it is the game's production driver); its runs are labelled
   `realtime` and are never used as evidence of equivalence except as the T-LOOP-EQUIV reference,
   where the recorded applied-input ticks make the comparison exact.
