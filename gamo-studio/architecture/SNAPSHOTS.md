# GAMO Studio — Snapshots, checkpoints and safe restoration (normative, Step 12)

What a QA checkpoint is, how it is taken, stored, checked, applied and restored, and what it never
touches. Commands are in `COMMANDS.md`; the clock in `CLOCK_CONTRACT.md`; observability in
`OBSERVABILITY.md`. Numbers and runs: `~/Workspace/gamo-studio-artifacts/step12/`.

## 1. Three kinds of persistence, kept apart

| Kind | Whose | Where | Studio |
|---|---|---|---|
| Gameplay save (`progress.json`, `autosave.json` in the reference) | the player's | the game's user folder (`user://`) | never touches the player's real folder. A session runs in a private data home; **that session's copies are part of a checkpoint** (the declared saves at the checkpoint tick) and a load or restore puts them back there — a rewind leaves no save of the abandoned run (review M-6) |
| Preferences (`prefs.cfg`, written by the reference when its menu toggles) | the player's | the game's user folder | never in a checkpoint; survives every load and restore byte for byte, including what the game wrote after the checkpoint (T-SNAP-FILES) |
| QA checkpoint | Studio's | `<studio home>/snapshots/<project>/<namespace>/<name>.snap.json` | takes, stores, applies |

The adapter manifest declares the game's own files (`persistence`: gameplay saves, preferences), so
a reader knows which files are the player's and which a checkpoint carries (the saves, at most 512 KiB of raw bytes, so that a whole checkpoint fits one answer of the 1 MiB wire).
Writes go only into the session's private run folder: the runner refuses when its user folder is not
inside the folder the gateway names. Namespaces separate QA checkpoints (`qa`) from replay starts
(`replay`). A checkpoint made with fixture help stays in `qa` and is marked by its taint
(`header.fixture_controls`, SCENARIOS.md §3); the `fixture` namespace is reserved and unused (Step 18
review F13). Studio never clears a whole store or a browser origin.

## 2. What a checkpoint holds

A document `gamo-studio-snapshot`, format version 2 (checked against `contracts/snapshot.schema.json`
before anything reaches a runtime; a malformed body is `E_SCHEMA` at once, review M-3):

- `header`: kind, project, namespace, name, the session it came from, wall time taken (informative),
  tick, game clock, rate, mode and speed it was taken at, the canonical **state hash** at that tick,
  the runtime, the session's build identity hash and the **build** it requires (source tree hash,
  adapter manifest hash (without what conformance writes), adapter script hash, SDK version and hash, adapter version, engine version).
- `body.game`: the adapter's checkpoint of the game — for the reference: level, tick, the tick the
  level was built at, counters, the seeded **RNG** (seed and state, as strings: 64-bit), the event
  ring, the coins left, **bullets in flight**, the player (position, velocity, dash under way, cooldown,
  dash direction), the open menu, the notice countdown.
- `body.runner`: Studio's pending work — **queued inputs** for later ticks (with their order), the
  **actions held** at the tick, the input sequence (an allocator, not state).
- `body.files`: the game's declared save files at the tick (content, or null when absent); format 1
  checkpoints migrate to `null` (not recorded: an apply leaves the session's files alone).
- `checksum`: SHA-256 of the canonical JSON of format, version, header and body.

Floats in checkpoint payloads travel at full precision (17 significant digits; only checkpoint answers,
review L-1), and the adapter's float fingerprint (the raw bits of positions and velocities) refuses a
lossy round trip.

**Not in a checkpoint**: wall UI (a toast), sound playback, preferences, and what is drawn, as state: no hash and no
comparison looks at it. An adapter puts the picture back or does not, and the answer says which (`picture`, PRESENTATION.md §1): the
reference derives its tick-driven presentation from the tick (coin spins, tweens, shader uniforms, the notice fade; the HUD text is
kept as it was drawn, review M-1); Motorio carries what its frame code had set (`game.picture`: her sprite, the camera's place and
zoom, the fog's bake); Corn carries the variables of its view, effects, figures and HUD (Step 35, PILOT_CORN.md §10).

## 3. Taking one

`snapshot.save` asks the runner for a checkpoint; the runner takes it at the next **tick boundary
where nothing of the next tick is committed** (the last tick has run, no input of the next is
applied) — while paused, stepping or running at any speed (T-SNAP-EXACT takes one while running at
20x). States a checkpoint cannot represent exactly are **refused with the reason** (`E_UNSUPPORTED`):

- the game's own driver (realtime): no tick boundary;
- a hold (`held: banner`, `held: focus`), an environment interval, or a barrier (a scene change
  pending, the next level loading);
- a body inside an area whose enter signal would fire again after a restore (the player in the exit
  or a coin, a bullet in the target) — for every capture, the rollback capture of a load included: the
  rollback apply rebuilds the scene too, so a pending contact would be lost there as well (the first
  correction let the rollback capture skip it; the delta re-check found the pickup two ticks late, NEW-2).
  A load from such a state is refused before anything changes;
- a **GUI control held down** (any button of the scene pressed, not a toggle): its pressed state is the
  GUI's, the rebuilt scene's control never saw the press, and the release would not reach it (delta NEW-1:
  a mouse hold on the DASH button across a checkpoint lost the next dash). A held `TouchScreenButton` (a
  Node2D, not a Control) counts too. The walk covers at most 4096 nodes; past that the checkpoint is refused,
  not guessed. A finger or a mouse button held over a control that is **no button** (a `_gui_input` of the game's own) is
  carried (Step 30): after the apply it is pressed again with the tree standing, so the window's GUI knows which control the press
  began on and gives that one its release, and no control is told of the press. Before, a kettle held down at the checkpoint never
  heard the finger lift and burned (Popcorn & Glory, T-ADOPT-popcorn-glory). A finger remembers whether it began on a control
  (`on_control`) and whether the engine lets it be the mouse too (`is_mouse`: the first that is down, until it lifts); pressed again, one that began on none
  meets none, and a second finger stays no mouse. One that began on a control which is no longer under it is refused: nothing can give that control the
  release (Step 30, found by a random hand; T-CONTROL-UNDER, T-MOMO-SCREEN). T-SNAP-GUI-HELD drives a touch-screen button, a push button and a pressed toggle with real
  input in headless Godot, plus a tree past the limit (delta-3: these had no test);
- a checkpoint **larger than one answer** (900 KB as JSON: one wire line): refused with its size, not lost
  in a timeout (delta NEW-4); the game's save files count at most 512 KB of it;
- a **grounded** `CharacterBody` touching a floor, wall or ceiling: its contact state from the last
  move is engine-internal and has no setter (review B-1). The reference player is a floating
  (top-down) body, for which contact carries no state; T-SNAP-CONTACT checks floor, slide and corner.

## 4. Storage

- **Atomic, also across processes** (review M-5): a temporary file in the same folder is written and
  fsynced. A new name is claimed by a hard link (atomic: one of several writers wins, the others get
  `E_REVISION`); a replaced name is rotated under an `O_EXCL` lock file (a stale lock — its writer gone
  or older than 30 s — is broken): the old file becomes the one **backup** (`.bak`) only when it is a
  usable checkpoint (a damaged file never pushes a good backup out), the new file takes the name by
  rename, the folder is fsynced. Errors are Studio errors, never a raw `ENOENT`. Eight processes
  writing one name: exactly one wins without overwrite, all succeed with it, nothing is left over
  (T-SNAP-PROCESSES).
- A name exists while its file or its backup does; it is replaced only with `overwrite` (else `E_REVISION`).
- A lock holds its writer's token (pid, time, random, the pid's start time). It is broken only when its
  writer's process is gone: its pid no longer exists, or now belongs to another live process with another
  start time (delta-3: a reused pid used to keep a lock forever; T-SNAP-REUSED-PID). Never for its age: a slow live writer is waited for (at most 2 s), then the caller gets `E_REVISION`
  (delta-2 NEW-6). A breaker moves whatever is at the lock's name aside and looks at it. A dead writer's
  lock is dropped. A live lock, which replaced the dead one in between, is put back. Each irreversible step
  of a write (rotating the backup, the final rename) is fenced: it runs only while the lock still holds this
  writer's token. So the race that remains (a lock moved away for an instant) ends in a refusal, never in two
  writers writing. A refusal at the last fence of an overwrite says the old checkpoint is already in its
  backup, which a load of the name recovers from (delta-3; T-SNAP-LOCK-MESSAGE). Evidence: the delta-2 reviewer's probe (two writers, a dead writer's lock planted) lost 4
  writes in 450 trials before and 0 in 300 after (11 refused). T-SNAP-STALE-LOCK drives the exact race step
  by step. T-SNAP-PROCESSES starts its writers together (a start barrier); without the hard link and the
  lock it fails (8 of 8 win).
- **Recovery** (review L-3): when a checkpoint file is unusable (truncated, corrupt, missing after a crash),
  a complete temporary newer than the backup — the checkpoint that was being saved when the crash came
  — is used and put in place (`recovered_from: temporary`); otherwise the backup (`recovered_from: backup`,
  an older checkpoint). Both answers warn, on load and on restore; `snapshot.list` shows each status and
  any leftover temporaries without changing anything. A newer format is never "recovered" from an older
  backup (`E_VERSION`).
- **Migration**: older formats are migrated on read through a table of steps (0 → 1 adds the runner
  section, 1 → 2 adds `files: null`); the answer names the format it migrated from. A newer format is
  refused (`E_VERSION`).

## 5. Refusals

| File | Code |
|---|---|
| not JSON, truncated, not a snapshot document | `E_SCHEMA` |
| checksum mismatch (one byte changed) | `E_CHECK_FAILED` |
| newer format | `E_VERSION` |
| another game, another tick rate | `E_VERSION` (always) |
| another build (source tree, adapter manifest, adapter, SDK, engine version) | `E_VERSION`; `allow_build_mismatch` applies it marked `exact: false` |
| other files of the SDK under the same version | applied; a warning says so (`sdk_changed`) |
| a checkpoint from before Step 32 | `E_VERSION` on `adapter_manifest_sha256`, and the message says why: the hash held what conformance writes, too. `allow_build_mismatch` applies it |
| another runtime of the same build (a Web checkpoint restored natively) | allowed, reported as `runtime_changed` (T-SNAP-WEB) |
| a body the contract refuses (a pending input without a tick, …) or nested too deeply | `E_SCHEMA`, before anything is sent |

A refused file changes nothing (T-SNAP-REFUSE checks the state hash).

- **Another device** (Step 34): what a game decides by its device (a pad on the screen, how large things are, which rules of wall time it has) is in its
  state, so a checkpoint of a touch session is refused in a desktop session, and the other way round, by name (`E_VERSION`); `allow_build_mismatch`
  applies it as not exact. `snapshot.restore` opens the device the checkpoint is of, natively: a checkpoint of a phone emulated by Chromium opens a native touch device. A desktop's checkpoint says nothing of a device, as before.

## 6. Applying one

- **`snapshot.restore`**: a new session of the checkpoint's project — its own run, private data home
  and clock — is started and the checkpoint applied before any tick runs; the session is paused at the
  checkpoint tick. The answer has the state hash, which must equal the checkpoint's (else the session
  is stopped and `E_CHECK_FAILED`). A restored session's files are its own: nothing of the source
  session's user folder is carried.
- **`snapshot.load`**: in place, on a paused session that records no replay (a recording, a running clock or an advance is refused,
  `E_SESSION`). **Transactional and exclusive** (review M-4): the load holds the session's mutation
  queue — a step sent alongside runs before or after it, never in between (T-SNAP-RACE) — and clock
  controls (pause, resume, speed) are refused while it holds it (delta NEW-5, T-SNAP-CONTROLS); its steps
  are bounded (take 10 s, apply 20 s, check 10 s, rollback 15 s), but a load can wait in the session's queue
  behind a long advance. A load whose command ended while it waited (its 60 s timeout, a cancel) never
  starts its transaction (delta-2 NEW-10, T-SNAP-QUEUED). A transaction that has started is past its
  **commit point**: if the command's timeout comes while it runs, the answer waits for it and is its real
  result, with a warning that it finished after its timeout. If it does not finish within 120 s more, the
  answer is `E_TIMEOUT` with `applied: "unknown"`, never "nothing applied" (delta-3 NEW-10, T-SNAP-DEADLINE-EDGE:
  a load released 50 ms before its timeout used to answer `E_TIMEOUT` and apply). So `E_TIMEOUT` without
  `applied: "unknown"` means nothing was applied, then or later. Every session transaction under a
  command passes the command's commit point (`ctx.critical`); one that does not is refused. The state
  before is checkpointed first; if the apply fails or reaches another state than the checkpoint's, the
  state before is applied again and the answer is `E_CHECK_FAILED` with `rolled_back: true`
  (T-SNAP-ROLLBACK). If the state before cannot be checkpointed (a hold), nothing is applied.
- **What "the checkpoint's state" means** (review M-2): the state hash covers the projection only, so
  after an apply the runner is asked for a fresh checkpoint and its game and runner sections and the
  game's files are compared with the checkpoint's (numbers to 12 significant digits: Godot's JSON reader
  can land one unit in the last place away; positions are compared bit-exactly by the float
  fingerprint). A restore that leaves the RNG state behind is refused and rolled back (T-SNAP-WHOLE).
  The game's wall-time section (`game.wall`: sound playback) is put back best-effort and not compared.
  The checksum detects damage, not intent: a document edited and resealed is a different, valid
  checkpoint, and restoring it exactly is correct.
- A checkpoint may say where the window put the game's controls (`game.layout`, ADAPTER_CONTRACT §2, Step 29). Restored into a window
  of another size the game lays them out again: the state is the checkpoint's (`exact: true`), the places are not, and the answer
  says so (`window_changed: {checkpoint, session}`), since a click at the same place may meet another control.
- Every checkpoint says which window it was taken in (`window`, Step 30 review M2). A restore that names no `viewport` opens one of that size, so a
  route's tap meets the control it met; one that names another is told `window_changed`. In place (`snapshot.load`) the session's own window stays, and
  the answer says the same when it is another. A checkpoint of an older Studio has no window and is opened as before. **T-RESTORE-WINDOW**.
- Whether a checkpoint can be put back is known when it has been. `snapshot.prove` does it once, in a session of its own that is stopped after, and says what is
  not back; it is for a checkpoint that will be needed later, and for an adapter that shows its screen again instead of carrying it (Step 30, **T-PROVE**).
- An apply that failed, and whose rollback failed too, leaves a session that is no run at all. It answers what it is asked, its verdict is `FAIL` with
  the reason, and it stays so (`session.verdict`, Step 30 review C1; **T-BROKEN-SESSION**).
- After every apply Studio takes the state once more and compares it with the checkpoint, section by section; what differs refuses the apply by name.
  The adapter's `picture` section is in no comparison of states: it is what the adapter itself asks about its screen (ADAPTER_CONTRACT §2, `carry.look`).
- What an apply sets: the game (through the adapter), the tick and game clock, the anchor, the queued
  inputs, what the inputs hold down (`runner.down`: the keys, mouse buttons and actions, pressed again by the same events in
  their order with no edge and with no node of the game seeing one, Step 29: two keys can hold one action, and a
  checkpoint that knew only the action let go of both; then any other action found pressed), the presentation driven by the
  tick, the game's save files. **Every apply rebuilds the scene first** (review B-2): the adapter asks
  the runner to rebuild the level through the game's own hand-off, and the checkpoint is applied once
  that scene is attached. A scene that ran on from the checkpoint keeps physics-server state no setter
  rewinds — the player standing on the spot of a coin collected in the abandoned run picked it up again
  after an in-place rewind (T-SNAP-PHANTOM). No clock jump on the re-attach (T-SNAP-LEVEL). The cost: about
  57 ms per load on the reference (a level reload; a large game pays its own level-load time per load or
  seek). A rebuilt scene that asks to be rebuilt again fails at once (a checkpoint naming a level the build
  lacks used to loop until the session was lost; delta NEW-3).
- **A new timeline** (review L-6): event seqs after the checkpoint are reused by the new run. Event
  answers carry `timeline` (applies so far); a cursor names it (`session:seq@timeline`); a cursor from
  before an apply is refused, and a subscription waiting across one is answered `rewound: true`
  (T-SNAP-TIMELINE).

## 7. Exactness, measured

- **Exact continuation**: a checkpoint taken while running at 20x — a dash under way, a bullet in
  flight, inputs queued across the tick — restored into a new session continues with the same state
  hash at each of the next 250 ticks, across the level change, and the same tick-driven presentation
  (T-SNAP-EXACT). In place, a rewind replays the same 200 ticks (T-SNAP-INPLACE). A level-2
  checkpoint restores through the hand-off and continues exactly (T-SNAP-LEVEL).
- **No stale writes**: after a rewind the next autosave is byte-identical to the straight run's
  (T-SNAP-FILES).
- **Contact and coins**: checkpoints on the floor, sliding and in the corner continue exactly (in a new
  session and in place, T-SNAP-CONTACT); a rewind after a pickup does not pick up again (T-SNAP-PHANTOM).
- **Presentation right after a restore**: equal to the straight run at each of 36 ticks during the
  notice fade (T-SNAP-PRESENTATION); the HUD region of the rendered frame is pixel-identical (T-SNAP-HUD); the whole frame at the
  restored tick and one on is the straight run's but for the emitter's restarted sparks, and an adapter that does not put the
  picture back is said to in the answer and in every frame (T-SNAP-PICTURE).
- **Not exact, stated**: particles. No engine API sets a particle system to a past simulation state;
  a restore restarts them as if emitting since the level began, and the session reports
  `presentation.exact: false` with `restored_particles` from then on.

## 8. Platforms and persistence limits

- Native (headless and rendered): take, store, load and restore are built and tested. The store is a
  folder of files: atomic rename and fsync on Linux filesystems; the guarantees hold across processes
  on one machine (lock file, hard link), not across machines sharing a network folder.
- Web (review M-7): the runner takes and applies checkpoints over the same bridge; a Web checkpoint is
  loaded in place (120 ticks exact) and restored natively, reported as another runtime (T-SNAP-WEB).
  `snapshot.restore` starts native sessions. The game's own files on the Web live in the browser's
  IndexedDB for the page's origin, with these limits, stated:
  - **asynchronous flush**: Godot writes `user://` to IndexedDB after the file is closed, not when it
    is; a reload within about a second can lose the last save — this repository measured exactly that
    (`architecture/AUDIT.md` H-016, `architecture/BASELINES.md` quadrillion-corn);
  - **quota and eviction**: the browser may refuse writes over the origin's quota and may evict
    "best-effort" storage under pressure; nothing asks for persistent storage;
  - **private windows** keep IndexedDB for the window's life only.
  Studio's Web sessions use a fresh browser context per session (Step 07): a checkpoint reads and writes
  the session's own IndexedDB copy of the game's saves, never a player's browser storage, and never clears
  an origin. A checkpoint carries the saves itself, so its exactness does not depend on IndexedDB having
  flushed.

## 9. Adopted games: Quadrillion Corn (Step 28 part 2)

Corn's game state is GDScript objects (`Sim`, `Robots`, `Frontier`, `World`), not engine physics, and its save holds by
design less than its state (a load starts the harvest and pickup schedulers fresh). Its checkpoint is therefore:
- `save`: the game's own save text at the tick (`SaveStore.encode`, the format a player's file has);
- `sim`, `robots`, `frontier`, `world`: every other script variable of those objects, each as `var_to_bytes` in base64
  (exact: ints, floats, vectors, packed arrays); the World's chunk cache (`_cache`, `_lru`, `chunks_built`) is left out —
  rebuilt on demand from the area's seed and the carried cut sets — and so are the object references between them;
- `main`: Main's autosave timer, last saved area, area fade and last command; when a panel is open, `modal` (which one, on
  which tab: a tap means something else under it, so it is state and compared), and `developer` when the developer's panel is;
- `picture` (Step 35): what the frame code had set, compared with nothing: the camera, the effects in flight, the two
  figures, the ears in the order they lie, the HUD, wall time as an age. It never costs the checkpoint: one that cannot be
  taken is written as `missing`, with why, and one that cannot be put back answers `picture: false` (PILOT_CORN.md §10).

A restore writes the save text into the session's own save file and asks for a rebuild: the new scene's `Main._ready` loads
it through the game's loader and migrations, as a player's load does; the rebuilt scene then gets every carried variable,
and the picture last. Refused with the reason: a pointer held on the HUD, the portrait hold (an open panel is carried), the dev bridge driving the
stick, a reload or a reset's flush in progress, a tick's events not dispatched yet, a variable holding an object. Whole-state comparison is by these keys; the matrix's dimensions declare each
(`adapters/quadrillion-corn/timescale/corn-matrix.json`). Measured: a checkpoint of route tick 3,300 is 28.6 KB, 12.1 KB of it the picture (Step 28 QA round 5, D43; 14.6 KB before
Step 35); restored in a
new session and loaded in place it continues with the same state hash; one taken at 20x with robots and the Frontier at
work, restored and stepped, ends in the stepped run's whole state (PILOT_CORN.md §9).

