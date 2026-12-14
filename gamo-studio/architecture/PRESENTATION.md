# GAMO Studio — Presentation, FX, audio and UI under Studio's clock (normative, Step 10)

How animation, particles, shaders, projectiles, UI notices, sounds and background work behave when
Studio runs game time at another speed, pauses it or steps it — and what is not supported. Time
domains are in `TIME_DOMAINS.md`; the clock in `CLOCK_CONTRACT.md` §7, §11, §12. Numbers are measured
on this host (`~/Workspace/gamo-studio-artifacts/step10/`).

## 1. Why presentation follows ticks in engine-fixed-step

Under engine-fixed-step every engine iteration that is not paused is exactly one tick with the fixed
`dt` (`--fixed-fps R`); every other iteration has the scene tree paused. Every consumer that advances
with the tree's frames — `AnimationPlayer`/`AnimationTree`/`AnimatedSprite2D` in the default process
callback, tweens, `CPUParticles2D`/`GPUParticles2D` with a fixed seed, `Timer` nodes, a `Camera2D`'s
smoothing, nodes moved by `delta` (the projectile) — therefore advances exactly once per tick by the
same `dt`, whatever the speed. **Their phase at tick T is the 1x phase at T by construction**; no
per-consumer binding is needed for an engine-fixed-step game. This was the CLOCK §7 open item
("verified on the reference in Step 10"): measured — the coin spin is at 25/60 of its loop at tick 25
in step, 1x, 10x, 20x and max, and the rendered frame at tick 30 and at tick 100 (particles, spinning
coins, the shader pulse, the game-time notice, the HUD) is pixel-identical in step, 1x, 10x and 20x
(T-PRES-FRAME-AT-TICK). The explicit mechanisms of CLOCK §7 (manual `advance(dt)`, `custom_step`) are
for games that run in `exact` mode (an adapter-stepped tick, Corn); they are bound through that game's
seams at its adoption.

## 2. Consumer by consumer

| Consumer | Engine-fixed-step / step | Realtime (the game's driver) | Reference | Test |
|---|---|---|---|---|
| AnimationPlayer, AnimatedSprite | phase = ticks (frames are ticks) | frame time | coin spin | T-PRES-PHASE, T-PRES-FRAME-AT-TICK |
| Tweens (default process mode) | one step per tick | frame time | — | by construction (§1) |
| Particles | per tick with a fixed seed: identical pictures at a tick | frame time | exit sparks (`use_fixed_seed`) | T-PRES-FRAME-AT-TICK |
| Shader time | **only through a uniform set from the tick** (presentation-game); `TIME` is engine time and moves on paused frames (presentation-free) | engine time | exit pulse (`game_time` uniform) vs target glow (`TIME`, the control) | T-PRES-FRAME-AT-TICK control |
| Projectiles | moved by the fixed `dt` once per tick | variable `dt` | bullet, 720 px/s | T-PHY-PROJECTILE |
| Game-driven UI notices | counted in ticks | — | "DASH!" for 30 ticks | T-PRES-PHASE, T-PRES-SLOWMO-PAUSE |
| Accessibility / confirmation UI | wall time (wall-guard), keeps running while paused | wall time | coin toast, level banner | T-CLK-DOMAIN, T-CLK-HOLD |
| Sound triggers | an `sfx` event at the tick | at the tick | coin, dash | T-PRES-AUDIO |
| Sound playback | wall time; **muted above 1x** by default (`audio: auto`), `play` keeps it (sounds overlap), `mute` always | wall time | `AudioStreamPlayer`, `max_polyphony` 4 | T-PRES-AUDIO |
| Camera interpolation, render interpolation | one tick per drawn frame: alpha is 1 | Godot physics interpolation if the game enables it | — | — |
| Background jobs (threads, threaded loading) | a rule that waits for one is a barrier (CLOCK §5) | — | — | T-CLK-BARRIER |

## 3. Frames as evidence

- A captured frame carries its engine frame id and the tick it shows. Frames drawn while no tick ran
  (a paused clock, or iterations between ticks at a speed the engine can outrun) show the previous
  tick again: `capture.frames` marks them `repeat_of_previous_tick` and reports `distinct_ticks` and
  `repeated_frames`; a repeat is never new evidence. A capture never skips a tick between two frames
  (it draws every iteration, and an iteration runs at most one tick).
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

## 5. Unsupported, stated

- Sub-tick render interpolation in engine-fixed-step: each drawn frame is one tick, so there is
  nothing between ticks to interpolate (CLOCK §7 alpha is 1). A 30 Hz game drawn at 60 fps between
  ticks would need `exact` mode with a virtual frame clock (Step 13+ with an adopted game).
- Shader `TIME`, nodes with `PROCESS_MODE_ALWAYS`, and `AudioServer` playback are not game time; they
  are declared presentation-free or wall and are not evidence of game time.
- Pitch-correct or time-stretched audio at any speed other than 1x; recorded audio of an accelerated
  run is not evidence (the trigger trace is).
- On the Web the same rules hold, but speed is bounded by the browser's frame rate (SCHEDULER.md).
