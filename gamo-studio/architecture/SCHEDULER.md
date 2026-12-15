# GAMO Studio — Scheduler limits and support matrix (Step 09, measured)

What the scheduler can do on each runtime, with the numbers measured on this host (16 cores, 58 GB,
load 2–4 during the runs; logs in `~/Workspace/gamo-studio-artifacts/step09/`). The rules are in
`CLOCK_CONTRACT.md` §4, §6 and §12. Numbers are measurements, not promises: every answer reports
its own effective speed, debt and drawn frames.

## Support matrix

| Capability | native headless | native rendered (Xvfb, GL Compatibility) | Web (Chromium, QA build) |
|---|---|---|---|
| Exact ticks (engine-fixed-step), no tick dropped | exact | exact | exact (each tick is one browser frame) |
| 1x | 1.0x | 1.0x | **0.75–0.83x** measured (rAF-paced; two runs of the Web slice) |
| 20x at 60 Hz (1,200 ticks/s) | yes: 19.99x measured (T-CLK-RATE) | 640×360: 19.98x drawing every frame (Step 09, no recording, lower load; Step 19 measures it with its per-tick recording as a limitation, 12.5–15.2x: TIME_EQUIVALENCE §6), 19.99x with `draw_hz` 60; **960×540: 15.35x drawing every frame**, 19.99x with `draw_hz` 60 (`step09/rendered_matrix.txt`) | **no**: rAF-bound, 1.0x measured at "20x" (reported, never claimed) |
| 20x at 30 Hz (600 ticks/s) | yes: 600 ticks/s, 19.99x (T-SCHED-30HZ-20X) | yes: 600 ticks/s with 170 frames drawn in 3.0 s (≈57/s), 10.6 ticks a drawn frame | no (as above) |
| `max` | 45,000–59,000 ticks/s (≈750–984x at 60 Hz; T-SCHED-RESPONSIVE, present10 overhead) | 640×360: 1,340 drawing every frame, 12,730 with `draw_hz` 60; 960×540: 973 and 11,887 | one tick per browser frame (≈ the display rate) |
| Reads during a long advance | `time.state` p50 0.2 ms, p95 0.4 ms during a 150,000-tick `max` advance of the reference; a read waits for the tick in progress, so it is bounded by one tick's duration (a 200 ms tick delays it up to 200 ms) | same mechanism | same mechanism (round trip p95 17 ms) |
| Controls during an advance | `time.set` answered in 2 ms and `time.pause` in 8 ms during a 20x advance (sched09 M-1) | same | same |
| Input batches | 10,000 tick-addressed inputs scheduled in 41 ms | same | same |
| Overload | degrade keeps the debt within the bound (default 100 ms of ticks) and never catches up above the requested speed (1,199 ticks/s right after a 2.5 s overload at 20x); fail stops with `E_CLOCK_OVERRUN` at a tick boundary; no tick dropped | same | same |
| Captured frames | none (no renderer) | every iteration during a capture (consecutive frame ids) | every frame (the gateway writes the runner's PNG bytes) |
| Physics stepped by Studio | engine-fixed-step only (one physics step of the fixed dt per iteration) | same | same |
| Adapter-stepped physics (script-level step) | **unsupported**: Godot 4.7 has no `PhysicsServer2D/3D.step` for scripts (`physics_step_api: false`) | same | same |

## Capability levels (issue #205 wording)

- **Exact deterministic**: engine-fixed-step and step mode on the reference — the same ticks, the same
  state hash and the same (tick, seq) events at step, 1x, 10x, 20x and max (T-LOOP-EQUIV, T-CLK-TRANSITION),
  the same projectile hit tick (T-PHY-PROJECTILE: fired at 20, hit at 61 at 60 Hz in every mode; hit at
  41 at 30 Hz in step and at 20x).
- **Tolerance-limited**: none claimed. A game at 30 Hz is a different simulation from the same game at
  60 Hz (the bullet moves 24 px a tick instead of 12, and at 30 Hz it tunnels through the 8 px target
  for one of four firing positions — in step and at 20x alike); Studio compares runs at one rate only.
- **Godot's own catch-up (substeps)**: under the game's own driver at 50 ms a physics step, Godot ran
  8.00 physics steps a frame (the cap `max_physics_steps_per_frame` = 8) and 40 of 120 due steps in 2 s:
  the rest of the time is dropped. Studio's engine-fixed-step never folds steps: one step per iteration.
- **Unsupported**: adapter-stepped Godot physics (no script API); acceleration on the Web (frame-bound);
  `Engine.time_scale` as acceleration (T-CLK-TIMESCALE, T-PHY-PROJECTILE: the bullet tunnels through
  the target at time_scale 20).

## Overload, measured (T-SCHED-OVERLOAD)

- Seeded 25 ms a tick (at most 40 ticks/s), requested 1x, policy `degrade`: 80 ticks ran, game clock 80,
  0 mismatches, 0.65x reported.
- Same load, requested 20x, policy `fail`, bound 30 ticks: tripped at tick 83 (3 ticks into the request,
  58 ticks behind), `E_CLOCK_OVERRUN` "nothing was dropped", clock paused at 83 = game clock. The next
  advance is refused until `time.set --overrun …` resets the policy; a deficit from before the policy
  was set is not counted.
- The game's own driver (realtime, no fixed fps) under 50 ms a tick: 19.9 game ticks a wall second
  instead of 60 — Godot's production lag policy (at most 8 physics steps a frame, the rest dropped)
  loses the time for good. That is why realtime runs are not clock evidence.

## I/O cadence, measured (T-IO-CADENCE)

The reference autosaves every 600 game ticks: 360 writes per game hour at 1x and at 20x; 0.1 and
2.0 writes per wall second.
