# GAMO Studio — Deterministic replay, input recording and divergence diagnostics (normative, Step 13)

A replay is a **checkpoint plus the inputs applied at their ticks** (ARCHITECTURE §7), with the
canonical hash of every tick, so a later run can be compared tick by tick and the first difference
named. Rewind is **restore + replay**; Studio never runs physics backwards. Commands in
`COMMANDS.md`; checkpoints in `SNAPSHOTS.md`; the clock in `CLOCK_CONTRACT.md`. Runs and numbers:
`~/Workspace/gamo-studio-artifacts/step13/`.

## 1. What a replay holds

A document `gamo-studio-replay` (format 1) in `<studio home>/replays/<project>/<name>.replay.json`,
written atomically with a SHA-256 checksum (like a checkpoint):

- `header` — `contracts/replay-header.schema.json`: the game and its commit (dirty or not), the source
  tree hash, the adapter version, the SDK, the engine version and binary hash, the quantum, the
  platform, the session's build identity, its launch and display, the initial data home (empty), the
  **start** (`{fresh: true}` at tick 0 when nothing has set the state yet, or `{snapshot_sha256, snapshot}`:
  a QA checkpoint taken when the
  recording began, kept in the `replay` namespace under a name of its own and verified by its SHA-256 at
  play and in `replay.list`), the inputs it carries (`pending_at_start`), the input levels used, whether
  privileged edits were used (`fixture_assisted`), the clock mode, the **content hashes of the SDK, the
  adapter manifest and the adapter script**, and the comparison profile (`compare`, `tolerance`).
  A game command, a test control or a checkpoint used at tick 0 before the recording began is in none of
  its inputs, so such a recording starts from a checkpoint too (Step 29: it said `fresh`, and differed from
  its first tick when played).
- `type` — `normal`, or `fixture` when a privileged edit (`control.seed`) happened during the
  recording: a fixture replay is labelled, starts a fixture session (refused without the fixture
  permission, from a fresh start or a checkpoint alike), and is never mixed with normal ones — a
  replay typed normal that carries a fixture entry is refused as a document, and the runner refuses
  fixture entries outside a fixture session (review H2). A fixture edit addressed to a tick replays at
  that tick (review M2).
- `body` — `inputs`: **the input schedule** — every input once, at the tick it was addressed to, in
  queue order (tick, then the order it was queued), with the tick it was first applied at (actions,
  key / mouse / touch gestures, focus, fixture edits, and the game's own commands); `ticks`: per tick (or every N), the canonical
  hash (first 16 hex) and a short hash of each top-level field of the canonical projection; `events`:
  the game's events, drained every tick from the seq the recording began at, each with `tick`, the game's own clock, and `at`, Studio's
  tick, and `early: true` where the game stamped it with the tick before (SDK 0.2.3) (≤ 200,000; the ones the
  game's own buffer dropped between two ticks are counted).

**The game's own commands** (`game.<id>.<command>`, a game's manifest `commands`) are inputs of level `game` (Step 28's
gameplay QA, D4: a recording of Corn's earned play held its 18,450 key holds and none of its 107 cards, and played back
diverged at the first card). A command runs between ticks; it is recorded as the first entry of the next tick (seq 0, in
the order the commands happened), with its name, arguments and side effect, and a playback calls it there through the
adapter, before that tick's other inputs. The entry keeps whether the game took it (`done`; Step 28 round 2, D11: a card
the wallet could not pay was recorded, refused again at playback, and the equal playback failed its verdict). A playback
compares the outcome with the recording's: taken then and refused now (or answered with an error), or refused then and
taken now, is counted (`replay_command_failures`) and fails the session's verdict; refused both times is the recording.
A recording made before `done` was kept (Studio `f67043d7`..`96d46c24`) does not say, and a playback treats its commands as
taken: a refusal recorded then fails now — re-record it. A command the game answers with an error is not recorded. When the
scheduler takes the tick back (below), a command already applied stays applied once: it has no inverse event and is never
queued again (D13: it used to abort the take-back and lose the tick's presses). A command whose side effect is `fixture` (a save loaded, a
reset, a new world) sets a state no input made: it is recorded and labelled (the replay is typed `fixture`; a replay typed normal
that carries one is refused as a document), and `replay.play` refuses it with its name and tick — a playback repeats
inputs; play from a checkpoint taken after it. Recorded inputs reach the runner in chunks under its line limit (1 MiB):
one line of 18,450 inputs was refused without an id, and the play timed out (D5).

**The schedule, not the order of delivery** (review H1). The scheduler is deterministic: an input inside
a hold waits for the tick that runs (actions and gestures alike, review H3), and an input of a tick the
scheduler takes back (a focus-out at the same tick) is applied again — except a game command, which stays applied once.
Playing the schedule re-creates
all of that; recording the re-applications instead put a `mark` after a focus-in it had come before.
Inputs applied while the game holds (the focus-in that ends a focus hold) are part of the schedule.
**Inputs pending at a checkpoint start** belong to the checkpoint (it restores them) and are not in the
recording (review B1: they were applied twice).

**Seeds.** Randomness is part of the start, not of the inputs. A fresh start uses the game's own seed
(the reference seeds its RNG with a constant and its particles with a fixed seed); a checkpoint start
carries the RNG's seed and state (`SNAPSHOTS.md` §2). The RNG's draws are canonical state, so a
different seed shows as a divergence at the first draw.

## 2. Inputs: levels and durations

- **Action** (`input.send`): the game's input action, through its input map.
- **Gesture** (`input.gesture`): a key by name, a mouse click or a touch at a viewport position, through
  the game's own input handling — UI buttons included (the reference's on-screen DASH button).
  Positions are the game's **canvas** coordinates, the ones `entity.inspect` answers; the runner maps
  them through the window's stretch transform (a 640×360 game in a 960×540 window), which the first
  version did not, so its clicks missed the button.
- **A drag** (Step 30, `kind: "drag"` with `to`): a press, a move at every tick in a straight line and at an even pace, and a release
  where it was going, over `hold_ticks` (12 when none are given). A second finger is `index` 1. No hand presses a finger, a pointer or a
  key that is already down: two of Step 30's routes did, and the engine merges the moves of one finger in a frame, so the game's own
  loop and a session disagreed. T-ROUTE-HANDS checks every committed route; T-DRAG-MOVES a swipe and its recording.
- **The window** (Step 30): a headless session has the window it names (`viewport`; without one, the engine's own 64 by 64), and a
  replay is played in the window it was recorded in unless another is asked for. A game that lays itself out by its window differed from
  its first tick otherwise.
- **Environment** (`env.send`): focus, with a duration in frames.
- Durations are **ticks**. A wall duration (`hold_ms`) is converted once at the session's rate and
  recorded as ticks (500 ms = 30 ticks at 60 Hz), so a replay is the same at every speed.
- The same game action reached by the CLI action, the Space key, a mouse click and a touch on the
  button gives the same game tick for tick (T-RPL-INPUT-EQUIV), also at a focus tick and at the first
  tick after the level-2 banner hold (T-RPL-INPUT-HOLD); each is recorded at its own level.
- **Gestures and the scheduler** (review H3). A gesture waits through a hold as an action does. It is
  delivered with the tree's pause lifted for the delivery only (between ticks Studio keeps the tree
  paused, and a paused Control drops GUI input). When the scheduler takes back a committed tick (a
  barrier or a hold began), a key is released into the paused tree (the input map takes it, no game
  handler does), and a mouse or touch press is released **far from every control** with the pause
  lifted: the button that took the press sees it cancelled (`button_up`, never the click's `pressed`),
  as when a finger slides off a button; re-applied, the press is a new edge.
- **A press of a taken-back tick reaches the game twice** (measured by the Step 13 delta re-check: a raw
  mouse press at tick 338 reached `_unhandled_input` as press, press, release, and `mark` counted
  `marks: 2`).
  - The press is delivered when the tick is committed. The tick is then taken back because the banner
    hold began. The press is delivered again when the tick finally runs, so polling code (`is_action_just_pressed`
    in a tick) sees exactly one edge on the tick that runs.
  - Event-driven code that counts presses (`_input`, `_unhandled_input`, a press signal) counts both. This
    happens only at a tick a barrier or hold takes back, and it is the same in recording and playing, so
    replays stay equal.
  - It still differs from play without Studio, where the press arrives once. This is a known fidelity
    limit, not hidden. Game logic that counts presses in event handlers should be checked at a tick next
    to a hold (`marks` in the reference does this).
  - A gesture that ends the hold itself is delivered once, inside the hold (§2a).

## 3. Playing

`replay.play` starts a new isolated session (from tick 0, or by restoring the start checkpoint),
queues the recorded inputs at their ticks in their recorded order, runs to the end (or `until_tick`)
in step mode or at a speed, records its own hashes, inputs and events, and compares. The start, the end, `until_tick` and
a seek's tick are Studio's ticks, and a play or seek runs that many of them. A recorded event carries both clocks: `tick`, the
game's own, which is compared, and `at`, Studio's, on which a play is cut (SDK 0.2.3; round 4's R4-T1, round 5's D29: a finger can
reset the game inside a recording, so the two do not differ by one constant). (Step 28 save QA round 3, D18: a play ran until the
game's own `tick` reached the end, and after a load_save or reset re-based the game's clock a recording made from a checkpoint
taken after it ran past its end, or not at all.) An `until_tick` before the start is refused, as a seek's is, and so is a comparison of two
recordings that have no tick in common, up to the cut where there is one (`replay.compare`, `against`): "equal" with nothing compared is no answer. While a recording runs no
checkpoint is put back in the session (`E_SESSION`): it is one run from its start to its end. A game command, or a finger on the HUD, acts between ticks, and the game stamps its events with the tick before
its input (D19); `at` is the tick of the input, so a play cut just before it (`until_tick`) has neither the input nor its events. In a
recording without `at` both sides are cut by the game's stamp, and such a play compares the events through the tick before; `events_through` says which tick. It compares:

- **equal** — every recorded tick hash matches (`state_equal`), the input and event logs match
  (`log_equal`), the build matches and the runs end at the same tick (review M5);
- **first divergence** — the first tick whose hash differs, the top-level fields whose hashes differ,
  the inputs and events recorded and played at that tick (Studio's: `at`; in a recording without it, the
  game's own, which after a load is another: Step 28 regression QA round 5);
- **first input difference** and **first event difference** in the two logs;
- **configuration differences** in the header (source tree, adapter, SDK, platform, quantum, engine).
  Exact replay is promised only for the same build, platform, quantum and adapter (ARCHITECTURE §6.4).

**Speed.** A play at a speed runs the game clock at that speed; holds are wall time and pause ticks.
Measured (run3, load ~2.5): the 360-tick route — which holds for the level-2 banner — reports an
effective 0.88x at 1x, 4.4x at 10x and 5.7x at 20x over the whole advance; 3,000 ticks without a level
change play at 9.996x (10x) and 19.99x (20x), equal (T-RPL-EQUAL asserts ≥ 15x).

**Profiles.** The adapter declares how a game is compared: exact (the reference) or a tolerance
profile (`replay.compare: "tolerance"`, `replay.tolerance.fields: {path: epsilon}` in its manifest),
stored in the recording's header and used at play (not the adapter's profile of the day). A tick whose
hash differs only inside declared paths counts as `within_tolerance` when the declared values are
present in both runs and within epsilon **and** each differing field is equal once its declared paths
are taken out (a `rest` sub-hash): declaring `player.x` excuses nothing else of `player` (review M1).
`replay.compare` takes a profile as input (absent: exact). No adopted game declares one yet; the rule is
unit-tested.

## 4. Seek and rewind

`replay.seek` moves a playing session: forward by running; back by going to the replay's start and
replaying the recorded inputs to the tick. The answer compares the state hash with the recording at
that tick and names the session it answers for:

- a replay **from tick 0** rewinds in a **fresh copy of the session** (same project, runtime, viewport,
  mode; the old session is stopped; the answer's `session` is the new one, `fresh_copy: true`). This is
  exact in everything, particles included: the rendered frame after a rewind is byte-identical to the
  frame the play showed when it first passed that tick (T-RPL-SEEK). An in-place restore was measured
  first and was not: 17 pixels of the dash sparks differed, because no engine API sets a particle system
  to a past state (`SNAPSHOTS.md` §7).
- a replay **from a checkpoint** rewinds **in place** by applying the checkpoint the play began at (its
  state hash is checked); canonical state is exact, particles restart and the session reports
  `presentation.exact: false` with `restored_particles`.

## 5. Limits, stated

- A recording holds at most 200,000 ticks (then stops recording — inputs too — and says
  `stopped: limit`), and 200,000 events.
- A recording does not start over fixture controls in force (delta R2). That covers the adapter's
  controls and the runner's own: `skip_tick`, `hold`, `barrier` and the test hooks. A planted control,
  such as particles or the volume writer, stays in force once set, because turning it off does not remove
  it (delta-3 D2, T-RPL-R-RUNNER-CONTROLS). A checkpoint taken under one carries it in
  `header.fixture_controls`.
- A tap that ends the reference's level banner is the banner's whole gesture. The twin a touch makes (the
  emulated mouse press, or a press delivered again when the held tick runs) and its releases are swallowed
  until the frame after the release, at most 2 s. None of it reaches the game's `_unhandled_input`
  (delta-3 L1, T-RPL-R-TAP: `wall.unhandled_pointer_presses` is 0; a tap on nothing afterwards counts).
- The name claim is held only by a running session that is recording. A session stopped mid-recording
  releases it, and a `record.start` refused anywhere after the claim removes it (delta-3 D1,
  T-RPL-R-NAMES, T-RPL-R-CLAIM-REFUSED).
- A replay name is claimed at `record.start` (refused unless `overwrite`, review H4); a recording cannot
  switch to realtime (review L6); a play stops its session unless `keep_session` or `until_tick`; a seek
  past the end is refused and a seek to the start is checked (review L3).
- Wall UI, sound playback and particles mid-emission are not part of the comparison (they are not
  canonical); a replay from a checkpoint restarts particles (`SNAPSHOTS.md` §7).
- Web sessions are recorded the same way; playing into a Web session is not covered by a test in Step 13.
