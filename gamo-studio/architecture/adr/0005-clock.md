# ADR-0005 — Universal clock

**Context.** Seven clock designs; one fixed integer tick (Corn), whose production driver caps at
8 ticks per frame and drops the rest; rules that integrate with `dt` in Windup and Motorio;
`Engine.time_scale` is not an acceleration path; Godot caps `_process(delta)` near 0.133 s
(AUDIT F2–F5). #204: integer tick IDs, rational speeds, explicit domains, deterministic stepping,
no hidden ticks; #205: no silent loss, debt or explicit failure, effective speed reported.

**Decision.**
- Game time = integer ticks (`int64`). Each adapter declares one fixed **quantum = the game's own
  base unit** (Corn 1/30 s; Momonium and Popcorn 1 ms — their clocks are integer ms, and Popcorn's
  50 ms is only the factory's internal flow step; Motorio and Windup a fixed `dt`, proposed 1/60 s).
  Faster = more quanta per frame, never a larger quantum. `rate` (quanta per second) = 1/quantum.
  Batching (`advance(k)` for k quanta) is allowed only where the game proves chunk invariance by its
  own tests, named in the manifest.
- Speed = exact rational from the adapter's declared set; `max` for headless.
- Modes: `realtime` (game's own driver; Studio records the tick each input was applied at),
  `exact` (Studio scheduler through the adapter's `step`/`present`, which run the game's own code;
  due ticks from wall time × speed; per-frame budget; debt carried and reported; overrun policy
  `degrade` or `fail`), `step`, `max`, and `engine fixed step` (`--fixed-fps`, for `delta`-driven
  games, spike S2c). **No tick ID is ever skipped**; debt is a wall-pacing deficit, voided only at
  the re-base events of CLOCK_CONTRACT §4 (resume from a hold or pause, speed change) and reported
  when it is. The proof is not a `dropped` counter (0 by construction) but T-CLK-NODROP: the game's
  own counter and its event tick stamps agree with the scheduler tick for tick, with a fault-injected
  control that skips one tick and must fail.
- Domains: game (ticks), presentation (bound to game time or free, per consumer, declared by the
  adapter), wall (monotonic; guards, timeouts, I/O). `Engine.time_scale == 1.0` asserted.
- Inputs and events addressed by `(tick, seq)`; inputs applied before their tick's step.

**Options rejected.** Scaling `delta` or `Engine.time_scale` (loses or coarsens ticks); one
global quantum for all games (changes Windup/Motorio rules); letting each game keep its own
acceleration seam (`dev_advance` variants are coarse and non-equivalent, F6).

**Consequences.** Every adapter must step exactly one quantum through the game's own per-tick code
and must disable the game's own driver in exact mode (and re-disable it after scene changes).
Presentation is in scope at every speed: its logical state at a tick must equal the 1x state at
that tick (T-PRES-PHASE); only the frequency of drawn frames differs, so motion-quality evidence is
taken at 1x or in step mode. Corn needs a seam in its own `Main.gd` (`run_ticks`, `present`) for
**every** runtime — the first draft's "native can step `Sim` directly" skipped its frame-loop rules
(review R-1; spike S2b shows the HUD frozen at "0/100" after 2,533 bypassed ticks).

**Reversibility.** Low once games are adopted (replays depend on quanta); quanta are therefore
frozen per adapter version and recorded in every replay header.

**Status.** accepted with conditions (Step 02 freeze, 2026-12-14; conditions in DECISIONS.md).

**Normative detail (Step 02 freeze).** `CLOCK_CONTRACT.md` defines the attach point, holds and
pauses, anchor re-basing and debt reporting, batch splitting and barriers, gesture flushing,
engine-fixed-step pacing and eligibility, presentation mechanisms and exact-mode `alpha`, I/O
cadence, environment inputs and the precise meaning of "no silent loss", each with its test. Where
this ADR and that file differ, the file wins.

**Conditions (accepted with conditions):** the presentation mechanisms of CLOCK_CONTRACT §7 are
verified on the reference in Step 10 (C-10).
