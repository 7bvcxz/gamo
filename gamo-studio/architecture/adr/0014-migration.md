# ADR-0014 — Migration strategy

**Context.** #197 requires a migration strategy; four different things migrate: games into Studio,
player saves, Studio's own data, and the SDK across adopted games.

**Decision.** ARCHITECTURE §15: adoption per game with a pinned baseline, adapter outside the game,
behaviour-preserving seams only, conformance incl. T-LOOP-EQUIV, rollback by deleting the adapter and
reverting the seam; player saves stay owned by each game and are only loaded in isolated copies;
Studio data carries schema versions, readers accept current and previous major, explicit `migrate`
commands write new files next to old ones; replays are re-recorded, not migrated, across a quantum or
adapter-major change; SDK majors move one game at a time.

**Options rejected.** Big-bang adoption of all games (one failure blocks all); in-place rewriting of
Studio data (loses the evidence the old version produced); migrating replays across quanta (they
would claim an equivalence nobody measured).

**Reversibility.** High per game.

**Status.** accepted (Step 02 freeze, 2026-12-14).

**Consequences.** Each adoption is its own step with its own rollback; Studio data formats need a
reader for the previous major; old replays become evidence of their time, not inputs to new runs.
