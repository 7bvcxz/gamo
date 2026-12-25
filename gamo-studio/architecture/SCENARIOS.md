# GAMO Studio — Scenario Lab: fixtures, legal input and reproducible runs (normative, Step 18)

A scenario is a situation of a game, written down so that anyone, through the CLI alone, can run it
again, get the same answer, and know what kind of run produced that answer. Commands are in `COMMANDS.md`,
the format is in `contracts/scenario.schema.json`, and the runs are in
`~/Workspace/gamo-studio-artifacts/step18/`.

## 1. The library, per game

A game's adapter declares its scenario folder (`studio.json` `scenarios.dir`). The reference has eleven
scenarios in `reference/adapter/scenarios/`:

| Scenario | Situation |
|---|---|
| `movement-collision` | walking right into the level-1 block stops at its face (x 292) |
| `last-item` | the route picks up the third and last coin; the exit opens |
| `full-inventory` | with a full wallet (fixture: 9 coins, the cap from the game's data), the coin touched stays |
| `rare-reward` | the seeded game's first sparkle (an RNG roll) at tick 360, in legal play (a headless run: `headless-simulation`, earned) |
| `rare-reward-forced` | the same sparkle forced at tick 60 by reseeding the RNG (fixture) |
| `save-mid-action` | the tick-600 autosave lands during a dash: the save holds tick 600, and the dash completes (its full six ticks: the player ends at y 276; a dash cut at the save would end at 252) |
| `locked-gate` | walking into the exit without coins: the player stands in the gate (600, 180), the gate is where the route meets it (its x and y), and it stays shut |
| `automation-stress` | a shot every other tick for 300 ticks at 20x: all 150 fired and counted, and the clock keeps up (an effective speed of at least 15x) |
| `completion` | the level-1 route to level 2 |
| `content-valid` | a synthetic check: the game's data is valid (no play) |
| `equivalence-route` | the time-equivalence route (Step 19): 1,210 ticks of legal play through both levels, the menu, dashes, two autosaves and the RNG's sparkles, played in every cell of `timescale.run` |

A Studio home may hold more (`<home>/scenarios/<project>/library/`): the adapter's library comes first.

## 2. The format (version 1)

A scenario has these parts:

- **start:** `fresh` (tick 0), or a QA `checkpoint`.
- **session:** mode, speed, runtime, viewport, device (`desktop` or `touch`, Step 34). A scenario that names a device and starts from a
  checkpoint of another one is refused; one that names none takes the checkpoint's.
- **preconditions:** state checks at the start. If one does not hold, nothing runs (`E_CHECK_FAILED`).
- **fixtures:** test controls, applied after the recording starts and before the first tick.
- **inputs:** legal input only (actions, gestures), addressed to ticks, sent in the order they are written, each with its
  `kind` and `hold_ticks` (Step 29: before, a gesture was always a tap, and went out after every action).
- **end:** an `until` predicate on the game's projection, `max_ticks`, a `wall_deadline_ms` and a
  `stall_ms` watchdog.
- **assertions:** a state path at the end (with `near` and a tolerance); an event's count, minimum,
  maximum or tick; an event's absence; an entity's field; a field of the game's own save file (no `..`; a
  file that exists but is not JSON is said to be so); a field of the run's end (`effective_speed`, `tick`,
  `wall_ms`); or, for a synthetic scenario, a field of a read command's answer.
- **artifacts:** whether the replay is kept always, on failure or never; a checkpoint on failure; a
  picture on failure.

`scenario.validate` checks the format and its meaning: every input after the start and inside the end,
something checked, one start, and each input an action or a gesture. Ticks count from a checkpoint start's own
tick in the library, in validate and in run alike (review F9, delta L-D1). They are Studio's ticks, an event's `tick` in an
assertion too, wherever a load or a reset put the game's own clock (Step 28 regression QA round 5). What happens between two ticks (a command, a
finger on the HUD, a sound that is played late) is stamped by the game with the tick before the one it is recorded at. An assertion's `tick` is the one it ran at; where none of its kind ran
in that tick, the stamp is taken, which is what `events.since` shows (never both at once: two cards on two ticks in a row are one event a tick). The answer names the stamps. A matrix
(`timescale.run`) checks its route's assertions the same way. An input before the start is
refused before any session starts (`E_SCHEMA`, `input_before_start`). A runtime asked to schedule an input in
the past answers `E_TICK_PAST`.

## 3. What a run was — never confused

Every run carries its provenance (`provenanceOf`). The label takes the first that applies:

| Label | When | Earned |
|---|---|---|
| `fixture-assisted` | a fixture of its own, or a start checkpoint taken while a fixture control was on (`header.fixture_controls`) | **no** |
| `synthetic-unit` | no game ran: a command's answer was checked | **no** |
| `headless-simulation` | the game's rules ran with no renderer | yes |
| `accelerated-natural` | rendered, at a speed other than 1x or stepped | yes |
| `natural` | rendered, at 1x, engine-fixed-step | yes |

**No test-only path is counted as earned gameplay.** A fixture-assisted or synthetic result says
`earned: false`, whatever it reached. T-SCN-LIBRARY: the same sparkle is earned at tick 360 in legal play,
and not earned when forced at tick 60.

**Fixture taint is a property of the session, and it is sticky** (review F1). The gateway keeps, for every
session:
- every fixture control it ever took, on or off;
- that it is a fixture session;
- the taint of every checkpoint or replay restored, loaded or played into it.

That taint goes into each checkpoint the session saves (`header.fixture_controls`) and into each replay it
records (typed `fixture`). Restoring, loading or playing tainted state needs the fixture permission, and it
carries the taint into the new session. The run's label reads the taint.

So no route launders help into earned play (T-SCN-LAUNDER):
- a control turned off before the save (`coins`, `rng_seed`);
- a tainted checkpoint restored and saved again;
- a replay recorded from it;
- that replay's own start checkpoint (delta N1: it carried no taint).

`scenario.inspect` predicts the label from the start checkpoint's taint too, and from any fixture, on or
off: a scenario with fixtures runs in a fixture session, whose taint labels the run (delta L-D3).

Fixtures run only in a **fixture session**: an isolated QA build of the session copy, with the test hooks
on and its own private user folder. It starts only for a caller with the fixture permission
(`--allow fixture`). `control.seed` refuses an ordinary session (review F5), and a scenario with fixtures
and a checkpoint start restores into a fixture session. The game shipped to players has no test hooks, and
its control surface refuses every fixture.

## 4. Running

`scenario.run` takes these steps:

1. It starts the session: a fresh one, or the checkpoint restored. It checks the preconditions.
2. It starts recording a replay, applies the fixtures (recorded as fixture entries) and schedules the
   inputs.
3. It advances exactly, tick by tick, until the predicate or `max_ticks`, in bounded advances of about
   30 s of wall time each. The predicate carries across them, so only the scenario's own deadline ends a
   long run (review F7: a 15-minute run used to fail at 590 s). A wall deadline and a watchdog run
   throughout. The watchdog asks the runner directly with a short timeout, and a runner that does not
   answer counts as no progress, so a frozen game is caught within `stall_ms` (review F3). `scenario.run`
   is cancellable. The end reason is said: `until`, `max_ticks`, `deadline`, `stalled`, `cancelled` or
   `error`, with the number of `advances`. A test hook (`GAMO_STUDIO_TEST_CHUNK_S`) shortens an advance, so a
   run of many advances is tested in seconds (T-SCN-DELTA-LOWS).
   - After a deadline or a stall, a runtime that no longer answers is not read: the session is stopped,
     and the report (`end.runtime_unresponsive`) and a package are written all the same. The package says
     why it holds no replay (T-SCN-HANG freezes a real runner).
4. It reads the end state and hash, the entities, the session's own save files (`files.read`: read only,
   only from the session's private folder) and every event of the run (from the recording, not a ring).
5. It checks the assertions. A run passes when it ended by its predicate (if it has one) or its tick
   bound, and every assertion holds.
6. Every report names what produced it (review F6): the session's identity and source tree, whether
   uncommitted files were included, the SDK and adapter, the scenario's own hash, and its start (fresh, or
   the checkpoint's name, tick, sha256 and taint).

`repeat` runs it again: `repeatable` holds when every run ended at the same tick with the same state hash
and verdict (unit T-SCN-REPEATABLE). `scenario.load` puts the start into a session for stepping by hand.
`scenario.report` reads past reports (`<home>/scenarios/<project>/runs/`): one by its run id, a scenario's
newest first, or the newest of each scenario (review F12).

## 5. Failures leave a package; the package reproduces them

A failing run (or any run, with `replay: always`) leaves `<home>/scenarios/<project>/packages/<run>/`:
the scenario, the run's report (its verdicts, end, state hash, identity and start), the replay and its
start checkpoint, a checkpoint of the failure (or why it could not be taken), a picture if rendered, and
`package.json`. The manifest holds every file's hash (the scenario's too) and its own canonical checksum.
A package is self-contained (review F4):
- `scenario.reproduce` checks the checksum and the hashes first.
- It plays the package's own replay and start. If the home already holds a different file of that name,
  the reproduction is refused.
- It puts nothing into the home before a play can start. Without a daemon it is refused with nothing
  written.

T-SCN-PACKAGE tampers with the scenario, with the manifest together with its hashes, and with the home's
copy of the replay. It plays the replay from its start in a new session and checks the scenario's state and
entity assertions again. **Reproduced** means the play equals the recorded run tick for tick **and** every verdict is
the same: the same verdict from a different play is not a reproduction (T-SCN-REGRESSION: with the player
1 px/s faster, the exit still fails, the play diverges at once, and the answer is `reproduced: false`).

T-SCN-REGRESSION injects a regression into the game's data (the exit costs 4 coins; `content.apply`), and
the completion scenario fails. Its package reproduces the failure. After the fix (`content.revert`) the
scenario passes, and the same replay no longer reproduces: it diverges where the exit now opens.

## 6. Not done, stated

- **A seeded start** (the issue's "checkpoint/seed or fresh start") exists only through the `rng_seed` fixture. A
  run that reseeds is fixture-assisted and never earned (`rare-reward-forced`). The game's own seed is fixed in its
  code, so every fresh start is the same seeded start (delta-2).
- `reproduced` reads tick-for-tick equality and the state verdicts together. A package's scenario is hashed, so it
  cannot be edited between the recording and the play; the verdicts-only mutant (SM-D) is therefore stated, not
  tested.
- Assertions at a tick in the middle of a run are written as events at a tick. State at a given tick is
  read at the end, or with a scenario that ends there.
- `scenario.reproduce` re-checks the state and entity assertions on the played session. Event and
  save-file assertions are covered by the play's tick-for-tick equality with the recorded run, not
  re-checked one by one.
- A game's own scenario adapters beyond the reference come with each game's adoption (Steps 27–30).
