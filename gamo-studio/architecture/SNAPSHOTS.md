# GAMO Studio — Snapshots, checkpoints and safe restoration (normative, Step 12)

What a QA checkpoint is, how it is taken, stored, checked, applied and restored, and what it never
touches. Commands are in `COMMANDS.md`; the clock in `CLOCK_CONTRACT.md`; observability in
`OBSERVABILITY.md`. Numbers and runs: `~/Workspace/gamo-studio-artifacts/step12/`.

## 1. Three kinds of persistence, kept apart

| Kind | Whose | Where | Studio |
|---|---|---|---|
| Gameplay save (`progress.json`, `autosave.json` in the reference) | the player's | the game's user folder (`user://`) | never writes it; a checkpoint never contains it; a session's copy lives in that session's private data home |
| Preferences (`prefs.cfg`) | the player's | the game's user folder | never writes it; survives load and restore byte for byte (T-SNAP-FILES) |
| QA checkpoint | Studio's | `<studio home>/snapshots/<project>/<namespace>/<name>.snap.json` | takes, stores, applies |

The adapter manifest declares the game's own files (`persistence`: gameplay saves, preferences), so
a reader knows which files are the player's. Namespaces separate QA checkpoints (`qa`) from fixtures
(`fixture`, Step 18). Studio never clears a whole store or a browser origin.

## 2. What a checkpoint holds

A document `gamo-studio-snapshot`, format version 1:

- `header`: kind, project, namespace, name, the session it came from, wall time taken (informative),
  tick, game clock, rate, mode and speed it was taken at, the canonical **state hash** at that tick,
  the runtime, the session's build identity hash and the **build** it requires (source tree hash,
  adapter manifest hash, SDK version, adapter version, engine version).
- `body.game`: the adapter's checkpoint of the game — for the reference: level, tick, the tick the
  level was built at, counters, the seeded **RNG** (seed and state, as strings: 64-bit), the event
  ring, the coins left, **bullets in flight**, the player (position, velocity, dash under way, cooldown,
  dash direction), the open menu, the notice countdown.
- `body.runner`: Studio's pending work — **queued inputs** for later ticks (with their order), the
  **actions held** at the tick, the input sequence, a pending environment interval.
- `checksum`: SHA-256 of the canonical JSON of format, version, header and body.

Floats travel at full precision (the runner sends JSON with 17 significant digits), so positions and
velocities round-trip exactly.

**Not in a checkpoint**: wall UI (a toast), sound playback, the game's files, presentation (a
restore derives tick-driven presentation from the tick: coin spins, tweens, shader uniforms, the
notice fade).

## 3. Taking one

`snapshot.save` asks the runner for a checkpoint; the runner takes it at the next **tick boundary
where nothing of the next tick is committed** (the last tick has run, no input of the next is
applied) — while paused, stepping or running at any speed (T-SNAP-EXACT takes one while running at
20x). States a checkpoint cannot represent exactly are **refused with the reason** (`E_UNSUPPORTED`):

- the game's own driver (realtime): no tick boundary;
- a hold (`held: banner`, `held: focus`) or a barrier (a scene change pending, the next level loading);
- a body inside an area whose enter signal would fire again after a restore (the player in the exit
  or a coin, a bullet in the target).

## 4. Storage

- **Atomic**: a temporary file in the same folder is written and fsynced, the old file becomes the one
  **backup** (`.bak`), the new file takes the name by rename, the folder is fsynced. A reader sees the
  old or the new file, never a torn one; six concurrent saves of one name leave a valid file and no
  temporaries (T-SNAP-BACKUP).
- An existing name is replaced only with `overwrite` (else `E_REVISION`).
- **Recovery**: when a checkpoint file is unusable (truncated, corrupt, missing after a crash between
  the two renames), its backup is used and the answer says so (`recovered_from: backup` and a warning);
  `snapshot.list` shows each checkpoint's status (ok, recovered from backup, unusable with the reason).
- **Migration**: older formats are migrated on read through a table of steps (format 0 → 1 adds the
  runner section); the answer names the format it migrated from. A newer format is refused
  (`E_VERSION`).

## 5. Refusals

| File | Code |
|---|---|
| not JSON, truncated, not a snapshot document | `E_SCHEMA` |
| checksum mismatch (one byte changed) | `E_CHECK_FAILED` |
| newer format | `E_VERSION` |
| another game, another tick rate | `E_VERSION` (always) |
| another build (source tree, adapter, SDK) | `E_VERSION`; `allow_build_mismatch` applies it marked `exact: false` |

A refused file changes nothing (T-SNAP-REFUSE checks the state hash).

## 6. Applying one

- **`snapshot.restore`**: a new session of the checkpoint's project — its own run, private data home
  and clock — is started and the checkpoint applied before any tick runs; the session is paused at the
  checkpoint tick. The answer has the state hash, which must equal the checkpoint's (else the session
  is stopped and `E_CHECK_FAILED`). A restored session's files are its own: nothing of the source
  session's user folder is carried.
- **`snapshot.load`**: in place, on a paused session (a running clock or an advance is refused,
  `E_SESSION`). **Transactional**: the state before is checkpointed first; if the apply fails or
  reaches another state hash than the checkpoint's, the state before is applied again and the answer
  is `E_CHECK_FAILED` with `rolled_back: true` (T-SNAP-ROLLBACK: a restore failing halfway, and one
  reaching another state). If the state before cannot be checkpointed (a hold), nothing is applied.
- What an apply sets: the game (through the adapter), the tick and game clock, the anchor, the queued
  inputs, the held actions (pressed without an edge, as at the tick), the presentation driven by the
  tick. Another level is a scene: the adapter asks the runner to rebuild it through the game's own
  hand-off first, and the checkpoint is applied once that scene is attached (T-SNAP-LEVEL: no clock
  jump on the re-attach).

## 7. Exactness, measured

- **Exact continuation**: a checkpoint taken while running at 20x — a dash under way, a bullet in
  flight, inputs queued across the tick — restored into a new session continues with the same state
  hash at each of the next 250 ticks, across the level change, and the same tick-driven presentation
  (T-SNAP-EXACT). In place, a rewind replays the same 200 ticks (T-SNAP-INPLACE). A level-2
  checkpoint restores through the hand-off and continues exactly (T-SNAP-LEVEL).
- **No stale writes**: after a rewind the next autosave is byte-identical to the straight run's
  (T-SNAP-FILES).
- **Not exact, stated**: particles. No engine API sets a particle system to a past simulation state;
  a restore restarts them as if emitting since the level began, and the session reports
  `presentation.exact: false` with `restored_particles` from then on.

## 8. Platforms

- Native (headless and rendered): take, store, load and restore are built and tested.
- Web: the runner takes and applies checkpoints over the same bridge, but `snapshot.restore` starts
  native sessions only, and loading into a Web session is not covered by a test in Step 12. The
  game's own files on the Web live in the browser's IndexedDB for the page's origin; Studio's Web
  sessions use a fresh browser context per session (Step 07), so a checkpoint never reads or clears a
  player's browser storage, and browser storage durability is not something a checkpoint relies on.
