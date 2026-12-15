# GAMO Studio — Scenario Lab: fixtures, legal input and reproducible runs (normative, Step 18)

A scenario is a situation of a game, written down so that anyone, through the CLI alone, can run it
again, get the same answer, and know what kind of run produced that answer. Commands are in `COMMANDS.md`,
the format is in `contracts/scenario.schema.json`, and the runs are in
`~/Workspace/gamo-studio-artifacts/step18/`.

## 1. The library, per game

A game's adapter declares its scenario folder (`studio.json` `scenarios.dir`). The reference has ten
scenarios in `reference/adapter/scenarios/`:

| Scenario | Situation |
|---|---|
| `movement-collision` | walking right into the level-1 block stops at its face (x 292) |
| `last-item` | the route picks up the third and last coin; the exit opens |
| `full-inventory` | with a full wallet (fixture: 9 coins, the cap from the game's data), the coin touched stays |
| `rare-reward` | the seeded game's first sparkle (an RNG roll) at tick 360, in natural play |
| `rare-reward-forced` | the same sparkle forced at tick 60 by reseeding the RNG (fixture) |
| `save-mid-action` | the tick-600 autosave lands during a dash: the save holds tick 600, and the dash completes |
| `locked-gate` | walking into the exit without coins: the gate stays shut |
| `automation-stress` | a shot every other tick for 300 ticks at 20x: all 150 fired and counted |
| `completion` | the level-1 route to level 2 |
| `content-valid` | a synthetic check: the game's data is valid (no play) |

A Studio home may hold more (`<home>/scenarios/<project>/library/`): the adapter's library comes first.

## 2. The format (version 1)

A scenario has these parts:

- **start:** `fresh` (tick 0), or a QA `checkpoint`.
- **session:** mode, speed, runtime, viewport.
- **preconditions:** state checks at the start. If one does not hold, nothing runs (`E_CHECK_FAILED`).
- **fixtures:** test controls, applied after the recording starts and before the first tick.
- **inputs:** legal input only (actions, gestures), addressed to ticks.
- **end:** an `until` predicate on the game's projection, `max_ticks`, a `wall_deadline_ms` and a
  `stall_ms` watchdog.
- **assertions:** a state path at the end (with `near` and a tolerance); an event's count, minimum,
  maximum or tick; an event's absence; an entity's field; a field of the game's own save file; or, for a
  synthetic scenario, a field of a read command's answer.
- **artifacts:** whether the replay is kept always, on failure or never; a checkpoint on failure; a
  picture on failure.

`scenario.validate` checks the format and its meaning: every input inside the end, something checked, one
start, and each input an action or a gesture.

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
`earned: false`, whatever it reached (T-SCN-LIBRARY: the same sparkle is earned at tick 360 in natural
play and not earned when forced at tick 60). A checkpoint records the controls in force when it was
taken, so fixture help cannot be laundered through a save (T-SCN-TAINT).

Fixtures run only in a **fixture session**: an isolated QA build of the session copy, with the test hooks
on and its own private user folder. It starts only for a caller with the fixture permission
(`--allow fixture`). The game shipped to players has no test hooks, and its control surface refuses every
fixture.

## 4. Running

`scenario.run` takes these steps:

1. It starts the session: a fresh one, or the checkpoint restored. It checks the preconditions.
2. It starts recording a replay, applies the fixtures (recorded as fixture entries) and schedules the
   inputs.
3. It advances exactly, tick by tick, until the predicate or `max_ticks`. It does this under a wall
   deadline and a watchdog that ends the run if no tick runs for `stall_ms`. The end reason is said:
   `until`, `max_ticks`, `deadline` or `stalled`.
4. It reads the end state and hash, the entities, the session's own save files (`files.read`: read only,
   only from the session's private folder) and every event of the run (from the recording, not a ring).
5. It checks the assertions. A run passes when it ended by its predicate (if it has one) or its tick
   bound, and every assertion holds.

`repeat` runs it again: `repeatable` holds when every run ended at the same tick with the same state hash
and verdict. `scenario.load` puts the start into a session for stepping by hand. `scenario.report` reads
past reports (`<home>/scenarios/<project>/runs/`).

## 5. Failures leave a package; the package reproduces them

A failing run (or any run, with `replay: always`) leaves `<home>/scenarios/<project>/packages/<run>/`:
the scenario, the run's report (its verdicts, end and state hash), the replay and its start checkpoint, a
checkpoint of the failure (or why it could not be taken), a picture if rendered, and `package.json` with
every file's hash. A package is self-contained: `scenario.reproduce` reads nothing from the home's run
records. It checks the hashes and puts the replay back in the store. It plays the replay from its start in a new session and checks the scenario's state and
entity assertions again. **Reproduced** means the play equals the recorded run tick for tick **and** every verdict is
the same: the same verdict from a different play is not a reproduction (T-SCN-REGRESSION: with the player
1 px/s faster, the exit still fails, the play diverges at once, and the answer is `reproduced: false`).

T-SCN-REGRESSION injects a regression into the game's data (the exit costs 4 coins; `content.apply`), and
the completion scenario fails. Its package reproduces the failure. After the fix (`content.revert`) the
scenario passes, and the same replay no longer reproduces: it diverges where the exit now opens.

## 6. Not done, stated

- Assertions at a tick in the middle of a run are written as events at a tick. State at a given tick is
  read at the end, or with a scenario that ends there.
- `scenario.reproduce` re-checks the state and entity assertions on the played session. Event and
  save-file assertions are covered by the play's tick-for-tick equality with the recorded run, not
  re-checked one by one.
- A game's own scenario adapters beyond the reference come with each game's adoption (Steps 27–30).
