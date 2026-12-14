# ADR-0005 — Universal clock

**Context.** Seven clock designs; one fixed integer tick (Corn), whose production driver caps at
8 ticks per frame and drops the rest; rules that integrate with `dt` in Windup and Motorio;
`Engine.time_scale` is not an acceleration path; Godot caps `_process(delta)` near 0.133 s
(AUDIT F2–F5). #204: integer tick IDs, rational speeds, explicit domains, deterministic stepping,
no hidden ticks; #205: no silent loss, debt or explicit failure, effective speed reported.

**Decision.**
- Game time = integer ticks (`int64`). Each adapter declares one fixed **quantum** in its own
  units (Corn 1/30 s tick; Motorio and Windup a fixed `dt`, proposed 1/60 s; Momonium and Popcorn
  a fixed number of integer ms, proposed 50 ms for Popcorn = its flow step, 16 ms or 50 ms for
  Momonium — to be measured). Faster = more quanta per frame, never a larger quantum.
- Speed = exact rational from the adapter's declared set; `max` for headless.
- Modes: `realtime` (game's own driver, observed only), `exact` (Studio scheduler: due ticks from
  wall time × speed, per-frame budget, debt carried and reported, overrun policy), `step`, `max`.
- Domains: game (ticks), presentation (bound to game time or free, per consumer, declared by the
  adapter), wall (monotonic; guards, timeouts, I/O). `Engine.time_scale == 1.0` asserted.
- Inputs and events addressed by `(tick, seq)`; inputs applied before their tick's step.

**Options rejected.** Scaling `delta` or `Engine.time_scale` (loses or coarsens ticks); one
global quantum for all games (changes Windup/Motorio rules); letting each game keep its own
acceleration seam (`dev_advance` variants are coarse and non-equivalent, F6).

**Consequences.** Every adapter must be able to step exactly one quantum and must disable the
game's own driver in exact mode. Presentation at high speed is non-authoritative; visual evidence
is taken in step or 1x mode. Corn needs a clock-strategy seam in its own `Main.gd` for Web QA
builds (native runner can already step `Sim` directly — spike S1c).

**Reversibility.** Low once games are adopted (replays depend on quanta); quanta are therefore
frozen per adapter version and recorded in every replay header.

**Status.** proposed.
