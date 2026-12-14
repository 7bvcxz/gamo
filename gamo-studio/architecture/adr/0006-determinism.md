# ADR-0006 — Determinism scope, canonical state, replay

**Context.** Every game in the repository already claims some determinism (Momonium and Popcorn test
chunk invariance; Corn has a state hash), but the claims differ in scope, hash quality and platform
(AUDIT F2, F8; Momonium bench 32-bit hash). Replay and equivalence need one definition.

**Decision.**
- Exact replay is claimed only for: same build hash, same platform class (native x86-64 /
  wasm), same quantum and adapter version, and only for subsystems the adapter declares `exact`.
  Everything else is `tolerance` (with a declared metric and bound) or `unsupported`.
- Canonical state: the adapter projection serialised as canonical JSON (UTF-8, sorted keys, no
  whitespace, int64 as decimal strings, floats in Godot's own `var_to_str` form) hashed with
  SHA-256, overall and per declared subsystem. Wall-clock, presentation and diagnostic fields
  are excluded by declaration, never by guess.
- Replay = snapshot (or fresh start + seed) + command log of `(tick, seq, command, args)`;
  rewind = restore + replay; divergence = first tick with a differing sub-hash, reported with the
  inputs and events at that tick.
- Fixture commands are recorded in the log as a separate class; a replay containing them is
  labelled "fixture-assisted".

**Rejected.** Comparing screenshots as the state oracle (renderer-dependent); 32-bit string hashes
(Momonium bench, F-appendix); the player save as the snapshot (lossy in every game, F8).

**Physics.** No current game uses Godot physics bodies (F1); Motorio's player moves in one
`_physics_process` callback with hand-written collision (`motorio/scripts/PlayerActor.gd:247`), which
exact mode steps at the pinned `dt`. For Godot physics proper, spike S2c measured identical state
digests across five runs with different frame pacing at a fixed `physics_ticks_per_second` on this
platform. Known conditions for that result, to be kept in the reference project and declared by any
game that uses physics: same binary and platform; `physics_ticks_per_second` fixed and part of the
quantum; `physics/2d/run_on_separate_thread` off; physics interpolation off or presentation-only;
`physics_jitter_fix = 0`; deterministic body insertion order; a CCD mode verified for the game's
fastest body against its thinnest collider (spike S2c's `CCD_MODE_CAST_SHAPE` let a 3 px bullet at
3,000 px/s through a 4 px wall in every run; `CCD_MODE_CAST_RAY` stopped it — challenger control
run). Godot physics is stepped only in engine-fixed-step mode (CLOCK_CONTRACT §6). wasm equality:
unmeasured (Step 19).
Godot 4.7 does not expose a script-level `PhysicsServer2D.step()` that this design relies on
(the first draft listed it as an option without checking; it is removed).

**Status.** accepted with conditions (Step 02 freeze, 2026-12-14; conditions in DECISIONS.md).

**Consequences.** Adapters must declare a level per subsystem; a replay is only comparable to runs
with an equal header (`contracts/replay-header.schema.json`); cross-platform claims wait for Step 19.

**Reversibility.** Medium (hash format is versioned).
