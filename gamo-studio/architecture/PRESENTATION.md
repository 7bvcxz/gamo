# GAMO Studio — Presentation, FX, audio and UI under Studio's clock (normative, Step 10)

How animation, particles, shaders, projectiles, UI notices, sounds and background work behave when
Studio runs game time at another speed, pauses it or steps it — and what is not supported. Time
domains are in `TIME_DOMAINS.md`; the clock in `CLOCK_CONTRACT.md` §7, §11, §12. Numbers are measured
on this host (`~/Workspace/gamo-studio-artifacts/step10/`).

## 1. Why presentation follows ticks in engine-fixed-step

Under engine-fixed-step an engine iteration runs at most one tick with the fixed `dt`
(`--fixed-fps R`). **The scene tree runs — physics phase and idle phase — exactly in the iterations
that run a tick**, and is paused in every other one; the physics server's activity follows the commit
of the next tick, so the query flush (Area2D signals of a tick) lands where it does in an ungated run.
Every consumer that advances with the tree's frames — `AnimationPlayer`/`AnimationTree`/
`AnimatedSprite2D` in either process callback, idle and physics tweens, `CPUParticles2D` with a fixed
seed, `Timer` nodes, a `Camera2D`'s smoothing, nodes moved by `delta` (the projectile) — therefore
advances exactly once per tick by the same `dt`, whatever the speed, and **a frame drawn at the end of
an iteration shows one tick in every consumer**. Their phase at tick T is the 1x phase at T by
construction; no per-consumer binding is needed for an engine-fixed-step game.

Before the Step 10 review the tree's pause followed the *next* tick's commit, so the idle phase of the
iteration that ran tick T advanced only if T+1 was already committed: frames captured while running
showed idle consumers one tick ahead (at 20x 0 of 20 fresh frames matched the paused picture of their
tick; `REVIEW_STEP10.md` B-1). Now every fresh running frame at 1x, 20x and `max` is the paused picture
of its tick (T-PRES-RUNNING).

The claim has conditions, and Studio checks them at attach and before every capture instead of
trusting them: particles have a fixed seed (`use_fixed_seed`); Godot's physics interpolation is off;
GPU particles, which advance in the renderer on drawn frames, are drawn every tick (no `draw_hz` cap,
no skipped frame). Particle nodes are tracked as they enter and leave the tree (an emitter the game
spawns at a dash counts from that moment), and every report reads the live set (Step 10 delta N-3).
`time.state`, `capture.frames` and `session.verdict` report `presentation.exact`
with the reasons (`unseeded_particles`, `physics_interpolation`, `gpu_particles_skipped_draws`,
`restored_particles`, `restored_not_drawn`, `restored_picture`, `realtime`, `adapter_tolerance`), and `time.set` warns (T-PRES-CONDITIONS). This was the CLOCK §7 open item
("verified on the reference in Step 10"): measured — the coin spin is at 25/60 of its loop at tick 25
in step, 1x, 10x, 20x and max, and the rendered frame at tick 30 and at tick 100 (particles, spinning
coins, the shader pulse, the game-time notice, the HUD) is pixel-identical in step, 1x, 10x and 20x
(T-PRES-FRAME-AT-TICK). The explicit mechanisms of CLOCK §7 (manual `advance(dt)`, `custom_step`) are
for games that run in `exact` mode (an adapter-stepped tick, Corn); they are bound through that game's
seams at its adoption.

**After a restore** (Step 29, re-check N1). A checkpoint is the state; the picture is a third thing. The scene is rebuilt and its state
set, and a camera's place, a sprite's frame, a layer's view are set by the game's own frame code, which has not run. Measured: at
the restored tick 227,078 of 230,400 pixels of Motorio were not the run's (a black screen with a lit disc), 223,378 of Corn's; one tick
on 42,617 and 33,464 (a camera that eases started again); in Motorio 29,430 for good (its fog is baked now and then). Nothing said so.
So an adapter that puts the picture back answers `picture: true` from `restore()`, and the runner paints everything again; the
reference and Motorio do (T-SNAP-PICTURE, T-MOT-PICTURE: no pixel clearly apart but for restarted particles), and Corn since Step 35
(corn-picture-35: none in fourteen situations; PILOT_CORN.md §10). For one that does not (Momonium and Popcorn right after the restore), `snapshot.restore` and `snapshot.load` answer `picture: false` with a warning, and every frame, frame set, contact sheet, video and `capture.ticks` carries the reason:
`restored_not_drawn` until a tick has run (the frame is not the picture of its tick: advance one before looking), then
`restored_picture` (what eases went on from the restore: not pixel evidence against a session that was never restored).

## 2. Consumer by consumer

| Consumer | Engine-fixed-step / step | Realtime (the game's driver) | Reference | Test |
|---|---|---|---|---|
| AnimationPlayer, AnimatedSprite | phase = ticks (frames are ticks) | frame time | coin spin | T-PRES-PHASE, T-PRES-FRAME-AT-TICK |
| Tweens (idle and physics process) | one step per tick | frame time | notice fade (idle, 30 ticks), pulse turn (physics) | T-PRES-PHASE, T-PRES-RUNNING |
| CPU particles | per tick with a fixed seed: identical pictures at a tick | frame time | exit sparks (`use_fixed_seed`) | T-PRES-FRAME-AT-TICK, T-PRES-RUNNING |
| GPU particles | per drawn frame: exact only when every frame is drawn; with `draw_hz` they drift (reported) | frame time | — (planted by a test hook) | T-PRES-CONDITIONS |
| Unseeded particles | a different picture every run: reported, never evidence | frame time | — (planted) | T-PRES-CONDITIONS |
| Shader time | **only through a uniform set from the tick** (presentation-game); `TIME` is engine time and moves on paused frames (presentation-free) | engine time | exit pulse (`game_time` uniform) vs target glow (`TIME`, the control) | T-PRES-FRAME-AT-TICK control |
| Projectiles | moved by the fixed `dt` once per tick | variable `dt` | bullet, 720 px/s | T-PHY-PROJECTILE |
| Game-driven UI notices | counted in ticks | — | "DASH!" for 30 ticks | T-PRES-PHASE, T-PRES-SLOWMO-PAUSE |
| Accessibility / confirmation UI | wall time (wall-guard), keeps running while paused | wall time | coin toast, level banner | T-CLK-DOMAIN, T-CLK-HOLD |
| Sound triggers | an `sfx` event at the tick | at the tick | coin, dash | T-PRES-AUDIO |
| Sound playback | wall time; under `auto` heard **only at real time** (1x outside `time.step`); muted in step mode, `time.step`, `max` and every other speed; `play` keeps it (overlapping above 1x, chopped below), `mute` always; the game's own mute is kept | wall time | `AudioStreamPlayer`, `max_polyphony` 4 | T-PRES-AUDIO, T-PRES-AUDIO-UNPACED, T-PRES-MUTE |
| Music and loops | wall time: at 1x every iteration runs a tick, so the loop plays continuously (playback over wall time 0.9–1.1) | wall time | a 2 s loop that starts at the first dash | T-PRES-MUSIC |
| Camera interpolation, render interpolation | a drawn frame shows its tick; frames between ticks are repeats with a `source_frame` (CLOCK §7 as amended) | Godot physics interpolation if the game enables it | — | T-EVD-ALPHA, T-PRES-CONDITIONS |
| Background jobs (threads, threaded loading) | wall time; a rule that waits for one is a barrier (`deferred_rule_effect`), so the tick a level begins is the same at every speed | wall time | level 2 loaded on a worker thread (`scripts/loader.gd`, `PROCESS_MODE_ALWAYS`, wall-operational) | T-PRES-JOB, T-CLK-BARRIER |

## 3. Frames as evidence

- A captured frame carries its engine frame id, the tick it shows and its **source frame**: the first
  drawn frame of the session that showed that tick. Frames drawn while no tick ran (a paused clock,
  iterations between ticks at a speed the engine can outrun, slow motion) are repeats
  (`repeat_of_previous_tick`, frame ≠ source frame) — also across separate capture requests — and show
  the picture of their source frame; `capture.frames` reports `distinct_ticks`, `repeated_frames` and
  `fresh_frames`. **The evidence of a tick is its first captured frame** (`first_capture_of_tick`,
  session-wide, for `capture.frame` and `capture.frames` alike): advancing to tick T and capturing once
  gives one evidence frame of T, although the advance drew T first (that drawn frame is its
  `source_frame`); a later capture of T is a repeat and is never new evidence (Step 10 delta N-4). A capture never skips a tick between two frames (it
  draws every iteration, and an iteration runs at most one tick).
- Frames captured while the clock runs are pictures of their tick: each fresh frame equals the paused
  picture of its tick, and each repeat equals it too (T-PRES-RUNNING at 1x, 20x and `max`).
- At `max` every captured frame is the next tick (ten frames, ten ticks, ten pictures). At 10x, frames
  drawn between due ticks repeat (T-EVD-CONSEC).
- A frame captured at a paused tick is a picture of that tick: the same tick gives the same picture at
  every speed, unless presentation-free consumers (shader `TIME`, nodes running while paused) are
  visible — then two frames of the same tick differ (the control).

## 4. Saturation and overhead, measured (`tests/integration/present10.test.mjs`)

| Run (reference, 6,000 ticks at `max`) | ticks per wall second |
|---|---|
| headless | 45,338 |
| headless with a per-tick trace (state hash every tick) | 23,445 (the trace halves throughput) |
| rendered, `draw_hz` 60 | 10,490 |
| rendered, every frame drawn | 868 (a capture draws every frame: a capture at 20x of a 60 Hz game cannot keep 1,200 ticks/s) |

Budgets in force: at most one tick per engine iteration; drawn frames per wall second capped by
`draw_hz`; playback muted above 1x (20 times the triggers per wall second would otherwise overlap);
`max_polyphony` per player in the reference; captures limited to 600 frames per request.

## 5. Slow motion and pause

- **Below 1x** ticks are spaced in wall time. Frames drawn between them repeat the last tick
  (stepwise presentation, no interpolation); game-time notices last their ticks (30 ticks at 1/4x are
  2 s of wall time, T-PRES-SLOWMO-PAUSE). The tree is paused between ticks, so pausable sound would
  stop and resume with it: under `auto` it is muted; under `play` it is heard only during tick
  iterations (measured in T-PRES-MUSIC).
- **Paused**, game time and every consumer of it are frozen: a paused frame is the picture of its
  tick. Presentation-free consumers (shader `TIME`, nodes in `PROCESS_MODE_ALWAYS`) and wall-guard UI
  keep running, and pausable sound pauses with the tree. A game that wants music through its pause
  plays it from a `PROCESS_MODE_ALWAYS` player and declares it wall time.
- **Step** (`time.step`, step mode) runs ticks as fast as the engine can; sound is muted under `auto`.

## 6. Unsupported, stated

- Sub-tick render interpolation in engine-fixed-step: each drawn frame is one tick, so there is
  nothing between ticks to interpolate (CLOCK §7 as amended after the Step 10 review). A 30 Hz game
  drawn at 60 fps between ticks needs `exact` mode with a virtual frame clock (the first `exact`-mode
  adoption, ROADMAP Steps 27–30). Godot's physics interpolation is reported, never claimed.
- GPU particles with a draw cap or skipped frames, unseeded particles: reported (§1), not evidence.
- Shader `TIME`, nodes with `PROCESS_MODE_ALWAYS`, and `AudioServer` playback are not game time; they
  are declared presentation-free or wall and are not evidence of game time.
- Pitch-correct or time-stretched audio at any speed other than 1x; recorded audio of an accelerated
  run is not evidence (the trigger trace is).
- On the Web the same rules hold, but speed is bounded by the browser's frame rate (SCHEDULER.md).
- Voice capping and dropped-trigger reports: not built; `auto` keeps sound off wherever voices could
  pile up, and `audible_unpaced_ticks` proves it.
