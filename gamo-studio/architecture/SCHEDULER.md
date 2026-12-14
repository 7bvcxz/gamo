# GAMO Studio — Scheduler limits and support matrix (Step 09, measured)

What the scheduler can do on each runtime, with the numbers measured on this host (16 cores, 58 GB,
load 2–4 during the runs; logs in `~/Workspace/gamo-studio-artifacts/step09/`). The rules are in
`CLOCK_CONTRACT.md` §4, §6 and §12. Numbers are measurements, not promises: every answer reports
its own effective speed, debt and drawn frames.

## Support matrix

| Capability | native headless | native rendered (Xvfb, GL Compatibility) | Web (Chromium, QA build) |
|---|---|---|---|
| Exact ticks (engine-fixed-step), no tick dropped | exact | exact | exact (each tick is one browser frame) |
| 20x at 60 Hz (1,200 ticks/s) | yes: 19.99x measured (T-CLK-RATE) | yes with `draw_hz` 60 | **no**: rAF-bound, 1.0x measured at "20x" (reported, never claimed) |
| 20x at 30 Hz (600 ticks/s) | yes: 600 ticks/s, 19.99x (T-SCHED-30HZ-20X) | yes: 600 ticks/s with 170 frames drawn in 3.0 s (≈57/s), 10.6 ticks a drawn frame | no (as above) |
| `max` | 59,045 ticks/s (≈984x at 60 Hz; T-SCHED-RESPONSIVE) | bounded by drawing unless `draw_hz` caps it | ≈ the display rate |
| Reads during a long advance | `time.state` p50 0.2 ms, p95 0.4 ms during a 150,000-tick `max` advance | same mechanism | same mechanism (round trip p95 17 ms) |
| Overload | degrade (reported) or fail (`E_CLOCK_OVERRUN` at a tick boundary); no tick dropped | same | same |
| Captured frames | none (no renderer) | every iteration during a capture (consecutive frame ids) | every frame (the gateway writes the runner's PNG bytes) |
| Physics stepped by Studio | engine-fixed-step only (one physics step of the fixed dt per iteration) | same | same |
| Adapter-stepped physics (script-level step) | **unsupported**: Godot 4.7 has no `PhysicsServer2D/3D.step` for scripts (`physics_step_api: false`) | same | same |

## Capability levels (issue #205 wording)

- **Exact deterministic**: engine-fixed-step and step mode on the reference — the same ticks, the same
  state hash and the same (tick, seq) events at step, 1x, 10x, 20x and max (T-LOOP-EQUIV, T-CLK-TRANSITION),
  the same projectile hit tick (T-PHY-PROJECTILE: fired at 20, hit at 61 at 60 Hz in every mode; hit at
  41 at 30 Hz in step and at 20x).
- **Tolerance-limited**: none claimed. A game at 30 Hz is a different simulation from the same game at
  60 Hz (the bullet moves 24 px a tick instead of 12); Studio compares runs at one rate only.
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
