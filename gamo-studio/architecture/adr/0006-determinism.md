# ADR-0006 — Determinism scope, canonical state, replay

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

**Physics.** No current game uses Godot physics (F1); the reference project establishes the
profile for `PhysicsServer2D` stepped at a fixed rate before any game claims it.

**Status.** proposed.
