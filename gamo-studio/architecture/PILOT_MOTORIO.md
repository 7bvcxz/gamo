# Motorio — the second pilot (Step 29, #225)

Motorio was chosen because it is not Corn. Corn has an integer tick, its rules in one `step()`, its own wall-clock pacer and
holds. Motorio has no tick, no clock of its own and no pause: its body moves in `_physics_process(delta)`, its rules run in
`Main._process(delta)`, everything it shows is painted in `_draw`, its world's seed comes from the machine's entropy, and its
save is not a snapshot. The question of this step is whether Studio fits such a game, or only ever fitted Corn.

**It did not fit, in one place that mattered** (§2.2): the runner's tick ended between the two callbacks, in the middle of a
Motorio tick. That is fixed in the SDK, as something an adapter declares, and Corn runs as before. With it Motorio runs exactly
at step, 1x, 10x, 20x and max (§4).

## 1. The baseline, pinned

| What | Value |
|---|---|
| Game commit audited in Step 00 and unchanged until this step | `567dd486` (1.0.45); no commit touched `motorio/` in between |
| Game commit this step verifies | `11f299f3`, version 1.0.46 (`444e7de5` made three loops faster, §2.4, no behaviour changed; after it only tests changed) |
| Save schema | 13; 11 and 12 are migrated by the game (`SaveMigration.gd`) |
| The game's own suite | 163/163 on 1.0.45, 164/164 on 1.0.46 (`step29/suite-base`, `step29/suite-final`), by its own rule: PASS and no `SCRIPT ERROR` |
| The player's real folder | `~/.local/share/godot/app_userdata/Motorio`, every file hashed before and after every run. The game deletes all 31 save slots on a new run and on a death: no run of it may ever see that folder |

Not one line of the game is there for Studio. There is no seam in it, and a build of it contains nothing of Studio (§4.6).

## 2. What is different, and what it took

### 2.1 The quantum is a frame

One tick is one engine frame of 1/60 s: one physics step and one `_process` of every node. 1/60 is the engine's physics default
and the game ships with it. Studio launches `--fixed-fps 60`; there is no clock seam and no physics rate to change.

The clock is a number the game keeps: `MachineLayer.pulse`, the sum of every frame delta it was given, never reset, on every
screen. `clock()` is that sum in sixtieths. A frame of another length is not one tick in it, so a stretched frame shows as hidden
ticks, not as speed.

There are no holds. On the title and in the settings, frames run and no rule advances: they are screens of the game, not pauses
of its clock, and a key pressed there needs a tick to arrive in.

### 2.2 Where a tick ends (`tick_phase: "idle"`)

The main loop's `_process` runs before any node's `_process`. The runner's boundary was there: read the state, hash it, stop an
advance, take a checkpoint, hand over the next tick's inputs. For rules in the physics step the tick is over by then. For Motorio
it was half done. With an adapter that said nothing about it, the clock was off by one in every tick, a key addressed to tick T
reached the rules of T−1, and a checkpoint would have held half of one tick and half of the next.

`tick_phase: "idle"` moves that boundary behind the last node's `_process` (CLOCK_CONTRACT §6). It is declared by the adapter, not
detected, and physics stays the default. A small fixture game of Motorio's shape carries the proof and the failing control
(`tests/integration/idle29.test.mjs`), so the next such game does not depend on Motorio to show it.

### 2.3 Painting (`draw_gate`)

A headless tick of 1.0.45 cost 4.7 to 6.9 ms, and only 1.0 to 1.7 ms of it was rules; at 1/60, 20x leaves 0.83 ms. The rest was `_draw`:
Godot runs it headless too, for a picture nobody sees. The adapter's `draw_gate` hides the three roots of what is painted while
no frame can be seen (CLOCK_CONTRACT §12).

That is only honest if drawing decides nothing. 479 functions are reached from the game's 129 draw functions; what they write is
four caches, each rebuilt from the state (`T-MOT-DRAW-PURE`, which fails on a planted write). The HUD's rectangles, which decide
what a tap hits, are laid out in `HUD._process`. One of them does take something: `MachineLayer._draw_hand_progress` draws two numbers
from the global generator each time a dig is painted, and the next tick's sparks came out different for it. No rule reads them, but
the run was not the same to the bit, and the first version of this page said it was; the independent review measured 33 of 120
probes apart. The generator is pinned again after each picture, before the nodes run (§2.5). With every tick painted the route is now
the unpainted one in every variable: `T-MOT-PAINT`, the matrix cell `r-every`, acceptance part 6.

### 2.4 Three loops in the game (1.0.46)

The rules themselves were still too slow for 20x in a factory, and two thirds of their cost was one habit in three places: asking
each of a world's ~185 frozen cats, every tick, whether it is on a belt, near the fire, or in the warm circle. 1.0.46 asks the
belts and a square around the fire first; the old rules still decide. `sim.tick` in a crowd went from 817 to 75 µs, in a
43-machine belt loop from 1,023 to 287, and a whole frame without painting from 1.9 ms to 0.73 and 0.94. The game's new test runs the old loops, word for word, beside the new ones for 1,800 ticks in five worlds and compares places, order,
offsets to the bit and who woke; four wrong versions of the change fail it. Players get the same saving in every frame.

This is the only change to the game, and it is not needed for exactness: 1.0.45 runs the same ticks, slower.

### 2.5 Entropy (`before_inputs`)

`Main._ready` calls `randomize()`, and a new game's world is `randi()` at the moment it is chosen. The same generator feeds the
camera's shake, the sparks and a jitter inside a `_draw`. So two launches were two worlds, and a world also depended on how many
frames had been painted before the choice.

The adapter pins that one input from outside, as a viewport is pinned: at attach the game's own `_start_run` draws the title's
world again from a fixed seed, and the generator is seeded from the pin and the tick twice in each: before its inputs (what an event
handler draws) and before its nodes run (what a picture drew in between is gone, §2.3). Which world it is
remains the game's draw: a new game chosen at tick 30 is one world, at tick 31 another. The simulation's three private generators
are the game's own and are carried by a checkpoint.

### 2.6 A checkpoint is not a save

A Motorio save keeps durable facts. It leaves out where a cat was walking, every hold in progress, open windows, the phase of the
night and her velocity (until 1.0.47 also what a cat carried, and the generators). A Studio checkpoint is every script variable of the
simulation, the run, the body, the HUD, the pad and the painted layers' clocks, to the bit, with the machines and the crew as
tables (about 90 KB). Beside them it has what is in no variable or is laid out only now and then: whether the touch pad is up,
where every control of the HUD is and for a window of what size. The independent review found the last two missing: a restore was called
exact, and the same click opened the map in one run and not in the other. In a window of the same size the places are
restored to the bit; in another the game lays them out again. Keys are restored as keys: two that hold one direction are two after a
restore.

It also has what is drawn (`game.picture`), apart from the state and in no comparison: her sprite, the camera's zoom and place, the
fog's bake, what the painted ground and the grade were last told. The re-check found the picture after a restore to be neither run's: at the
restored tick 227,078 of 230,400 pixels were others (a black screen with a lit disc), and 29,430 for good, because the fog is baked
again only when the fire's reach has moved by a step. Nothing in the answer said so. It was the same in Corn and older than this step
(§2.7). In nine situations, right after a rewind and a restore, one tick on, one second on and five seconds on, no pixel is clearly
another now, but for what is wall time: the title's cursor and the cold vignette's pulse, 51 pixels in the worst frame
(`T-MOT-PICTURE`, by day and at dusk; `step29/final/picture-after-restore.txt`). The HUD paints 30 times a second and the world layer 24, so right
after a restore either may be a painting newer: 2,624 pixels of the circle of the fire's reach while the camera zooms (second re-check), gone a tick on.

A restore rebuilds the scene and sets all of it. It is refused while something flies into her hands (its landing
is a function the game holds, at most a second and a half), while a finger is on the pad, and while a slider is dragged.

The save files hold a date (`saved_at`), so two equal runs write different files. The manifest names that text
(`persistence.wall_text`), and the lab compares the files without it and with everything else.

### 2.7 What else assumed Corn

Smaller places where Studio had only ever met one kind of game, each found by running this one, each with a test:

- **A recording begun at tick 0 said it began fresh**, whatever had been done to the session before. A world built or a save loaded by a
  command at tick 0 was in none of its inputs, so it played back unequal from the first tick. It starts from a checkpoint now.
- **Entity ids**: a grid game names a thing by its cell (`machine:8,-2`). `entity.list` gave such ids out; `entity.inspect` and the
  page cursor refused them.
- **A held gesture became a tap** when a scenario or the lab sent it (Corn's routes hold actions, never keys).
- **The census lost calls** nested in another call's parenthesis, and calls by name on another object: 55 functions here, 3 in Corn.
- **A replay header refused `rate_hz`** in the quantum, which a manifest may write.

The independent review found two more, both older than this step and both every game's, and they are fixed in the SDK:

- **A request to a running clock could meet half of the next tick.** The next tick's inputs are in the game before the iteration that runs it,
  and a game that acts in its event handler has begun it: 229 of 704 reads held the next tick's key, and a command ran after keys it
  was recorded before, so that recording did not play back. What reads or changes the game now has one place, between two ticks
  (OBSERVABILITY §3; `T-BETWEEN-TICKS`).
- **A checkpoint knew which actions were held, not by which keys** (`T-SNAP-TWO-KEYS`).

And its re-check one more, with one found while answering it:

- **A restored session's frames were taken for the run's** (PRESENTATION §1). An adapter now says whether it puts the picture back; the
  reference and Motorio do, and Corn's since Step 35. One that does not has its frames after a restore carry the reason and a warning (`T-SNAP-PICTURE`).
- **A gate could pass a game's test that would have failed.** A `godot-script` check gave the script a number of frames, and Godot ends a
  script at its frame limit with exit 0. The script now runs until it ends itself, and time bounds it (`T-QA-SCRIPT-END`). The fifteen
  checks this game had all ended by themselves; no verdict changes.

## 3. The physics profile

Motorio has no engine physics: no body, no area, no server call. Its collision tests an 18 px box against 16 px cells, and its
transport is numbers on belt cells. The profile is about the length of a frame.

- **Exact at 1/60 s**, whatever the speed: 10x and 20x are more frames, never longer ones.
- **Across frame lengths: tolerance, not equality.** Timers drop what is left over when they fire, a belt hands on at most one
  item a frame, and a blocked step is dropped whole. Measured on the game's own code (`adapters/motorio/tools/dt_probe.gd`,
  `step29/dt-probe.txt`):

| Frame length | Belt, items a minute | Splitter, items a minute | Ran through a wall two cells thick (of 100) | Stops short of a wall by at most |
|---|---|---|---|---|
| 1/60 s | 47.5 | 225 | 0 | 1.0 px |
| 2/60 s | 47.5 | 225 | 0 | 2.8 px |
| 10/60 s | 43.0 | 180 | 0 | 29.4 px |
| 20/60 s | 40.5 | 180.5 | 14 | 58.7 px |

- **20x by a longer frame is blocked, not offered.** The game's own debug speed (F2) is `Engine.time_scale`, and it is live in the
  shipped game. Studio never sends it; if it is pressed, the runner stops the clock (`E_CLOCK_GUARD`) and the verdict fails. The
  manifest says `time_scale: unsupported`.
- **What a 60 Hz player sees is this.** A player on another refresh rate plays with other frame lengths; that is the game as
  shipped and is not changed here.

## 4. Results

Evidence: `~/Workspace/gamo-studio-artifacts/step29/`. Every run is of the committed game in sessions of its own user folder.

### 4.1 The same ticks at every speed

The matrix (`motorio-matrix`, `adapters/motorio/timescale/`) plays the fresh route, 17,302 ticks from the title to the first cat at
the first mining post, and compares every tick, event and, at seven probes, every variable with the stepped run. One run of all of
it on the clean commit `226a9ffc`, load 1 to 3 (`step29/final/matrix.log`): it passes and is release-eligible.

| Cell | Equal on every tick | Effective speed, every tick recorded |
|---|---|---|
| headless, step | the baseline | |
| headless, 1x · 10x · 20x · max | yes | 1.0x · 10.0x · 19.4x · 20.0x |
| headless, speeds changed on the way · overloaded on one core · saved and resumed | yes | |
| rendered, 1x · 10x · 20x | yes | 1.0x · 9.9x · 15.2x |
| rendered at max with every tick painted | yes | 1.6x |
| rendered 10x with slow phases captured | yes | 9.9x |
| fault: cold taken by the wall clock | caught, at tick 2 | |
| fault: one tick skipped at 5,000 | caught, at tick 5,000 | |

The margin over the bar for 20x (19x) is thin while every tick is recorded: recording costs a third of a tick. Two runs before this one failed,
each with every cell equal. On `ca4ebe74` (`matrix-ca4ebe74-failed.log`) a checkpoint restored into another window was refused for where its
controls were, and 20x measured 11.6x, then 18.7x when repeated; the first was fixed, the recorder made cheaper, and the 11.6x did not come back
and is not explained. On `14a11404` (`final/matrix-14a11404-failed.log`) the matrix asked which dimension the checkpoint's picture belongs to,
which nothing compares (fixed in `226a9ffc`), and 20x measured 18.7x beside two other jobs. **A speed is a promise about a quiet machine:** at a
load of 26 to 45 the crowd ran at 9.7x when asked for 20 (`final/motorio-29.log`), with the same states.

The longest run is the first day (§4.2): 118,780 ticks at 20x, median 20.0x, least 19.5x.

**How fast is bounded by the game, not by the clock.** 20x leaves a tick 833 µs. Outdoors, with nothing painted, the game takes 730 to
940 of them on this machine. A crowd of eight cats runs at 19.8x when asked for 20 (22.6x at max), medians of three.
**A belt loop of 43 machines does not hold 20x: 17.1x, and 16 to 17.6x in earlier runs.** Its states are the stepped run's all the same, and
the session says what it owes (`effective_speed`, `debt_ticks`). (Since Motorio 1.0.47, Step 33: 19.8x, one run, `tip4/motorio-29-10_11.log`.) On a loaded machine 20x is less: a second process at full load on another core
cost the recorded run a tenth. Rendered 20x (15.2x here, software GL) and the Web are not claimed at their speed.

### 4.2 Actual play

Two routes, by the keyboard only, from the title, with no fixture: `earned`. They were generated outside Studio (`route_gen.gd`: the
game's own planner, with keys for hands) and played back in sessions; the states are the generator's.

- **fresh-play**: 4.8 minutes, 599 inputs: the case, the fire, the hut, the pickaxe, the first stones, a cat thawed and put to work.
- **first-day**: 33 minutes, 5,016 inputs, to the second morning: eight mining posts, a generator, belts, six cats, dusk, the night in the hut.

### 4.3 1x is still the game

`plain_play.gd` plays both routes in the engine's own loop with no runner of Studio in it. The states of 1.0.45 and of 1.0.46 are the
same at every 600th tick of both (29 and 198 points, every variable of the run in the hash), and at all 49 points where the sessions'
traces hold one they are the sessions' (`step29/ab-1x/`). The first version of the tool added the scene in mid-frame, so its first tick
had no physics step and her idle clock stood one frame behind for good; the re-check found that at every point. What this does not say: a player's frames are
as long as their display makes them; here, as in the sessions, each is 1/60 s.

### 4.4 Situations

Each stepped and at 20x, the whole fingerprint compared (`tools/acceptance/motorio-29.mjs`, parts 3 to 9):

- saves of schema 11 and 12, migrated by the game, ten minutes on from each; a save of a schema it does not know, refused;
- three minutes each of a belt loop, a line that spills and a crowd; two minutes of sprinting at walls and machines: never inside one;
- a night: carried home, the door, the morning;
- checkpoints with a cat in her arms and a key held, with a window open, and indoors at night: rewound in place and restored in a
  new session at 20x, the run goes on to the bit; refused while a thing is flying into her hands;
- a recording of keys, holds and commands, played back equal at step, 10x and 20x;
- all fifteen commands against the keys they stand for, in nineteen pairs: every named field the same. Left out are digests of what the
  keys themselves move: for `settings`, `save_slot` and `load_slot` the rest of the run, the clock and the settings' page (the keys walk through a
  menu), for `load_gun` her body's (the age of the prompt over her head). `interact` and `hold` are the touch pad's Z,
  which acts when it is pressed; the keyboard's acts when it is let go, unless it dug: a tap by key is the command one tick later;
- F2 pressed: the clock stops with `E_CLOCK_GUARD`.

### 4.5 The Web

The QA build in Chromium reaches the native run's state every 600 ticks to 4,800 (the first cat at work), stepped and asked for 20x. It runs
one tick a browser frame: 0.88 to 0.97x whatever is asked. No speed is claimed there.

### 4.6 A build without Studio

Exported from the commit as a player gets it: nothing of Studio in the pack; the engine starts and draws in Chromium, desktop and phone-sized
(emulated: no phone was used). Built twice, 325 of 326 packed files are the same bytes; the other is `Main.tscn`, whose nodes have no
fixed ids, so Godot writes random ones on every export.

**The release gate refuses the game** for its bridges: three of its own debug actions (`debug_speed`, `debug_unlock`, `debug_scenario`)
answer any player's key in the shipped game. That is older than Studio and is the owner's to decide. A second reason was this step's: the
game declared no quality gate, which alone blocks a release, and this page did not say so. It declares one now (`adapters/motorio/qa`,
eight suites, §4.7).

### 4.7 The quality gate

`qa.run motorio` on the clean commit `226a9ffc`: **passed, 37 of 37 checks in 26 minutes, release-eligible** (`final/gate.json`), at a load of 5 to 18.
Eight suites: 29 of the game's own test files and the adapter's conformance (unit), the first minutes stepped (functional) and at 1x in a rendered
session (real play), the first day at 20x (regression), the matrix's headless cells (time), a checkpoint gone on with (save), frame times and a
soak (performance), a standalone export (release). It is a gate, not a release: the release gate still names the three debug keys above.

**Two of the 37 had not played the fresh route** (found in Step 36, #233): the save check and the frame times sent every held key as a tap, so the first checkpoint stood on the title screen. Mended there; both
pass on the route as it is written, and the save check now proves the two moments it names (she digs at 1,480, a frozen cat is in her arms at 3,300). The other 35 played what they say.

## 5. Coverage

| Area | Through Studio | Status |
|---|---|---|
| Ordinary input | `input.send`, `input.gesture`, `input.batch`: the movement actions, every key, clicks and touches | covered; tick-addressed; held keys stay held |
| Meaningful actions | 15 commands: title, skip_opening, interact, hold, demolish, rotate, meter, tool, load_gun, window, fire, machine, settings, save_slot, load_slot. Each calls what the key, the tap or the pad calls | covered; each is compared with its keys (acceptance part 9) |
| Situations | 4 fixtures: new_world (a named seed), load_save, situation (the game's own F-key builders), set_day_clock | covered; they taint the session and never count as earned |
| State | the canonical projection: run, body, base, economy, factory, crew, loose items, ice, world, generators, windows, view (the pad, the scales, the settings' page); digests cover every variable of every machine and cat, and, one each, every other variable of the run, the simulation, her body and the HUD | covered. Not in the hash: the painted layers' own timers and the effects, and what is large and counted instead (the seams, what is explored); both are in `game.fingerprint` and compared at the matrix's probes |
| Entities | player, machines, cats, items, drops, ice, wreckage, ore, HUD controls (where a tap lands) | covered |
| Events | the simulation's twelve signals and every line of the play log (`said`) | covered |
| Checkpoints, replays | §2.6 | covered |
| Research, box makers, smelters, collision-layer block traits | named in `AGENTS.md` | not in this game's code (the audit, §13): nothing to adopt |
| The slot machine (gacha) | off in the shipped game (`Defs.GACHA_ENABLED`) | not offered |
| Balance as data | the game's numbers are GDScript constants | not covered by design, as for Corn |
| Quality gate | eight suites (`qa.run`): 33 of the game's 169 test files, the routes, the matrix, checkpoints, performance, the export | covered, but for two requirements that say so: clips that animate as drawn (no clip is defined for the checks yet), and the Web build running (the gate exports it; acceptance part 12 runs it) |
| A touch device | the game shows its pad from the start, scales differently and sorts echoes of a tap by the wall clock (750 ms) only on one | covered since Step 34: `session.start --device touch`, native and on a phone emulated by Chromium; the opening is played with thumbs alone, the 750 ms rule is met, counted and fails the verdict (`tools/acceptance/touch-34.mjs`). No real phone was used |
| Presentation | everything that follows the frame delta is exact, after a restore too; four HUD pulses and all sound are wall time | declared (`tolerance`) |

## 6. Adopting the next game of this shape

What the second adoption took, in the order that worked:

1. Copy the committed game into scratch and time one frame, rules and painting apart. It decides the rest.
2. Find which callback the rules run in: `tick_phase`. Find a number the game already keeps that moves with every frame: `clock()`.
3. List what reads the wall clock, the global generator, the frame rate and the viewport. Declare the first, pin the second, fix
   the frame length, fix the viewport.
4. Take the census (`adapter.conformance`) and have every function read and classified; then check the classes mechanically (who
   writes what a presentation function writes, and who reads it).
5. Write the projection with digests of everything that moves by itself. A run that is wrong shows in a digest first.
6. Run one busy situation at step and at 20x. If the hashes agree, go on; if not, the first unequal field names the reason.
7. Checkpoint, rewind, restore, in the worst moments the game has. Compare the state, a click and the pixels.
8. A route by legal input from the first screen: that is what the matrix plays.

## 7. What the audit found in the game (not changed here)

Reading every function, and the review's clicks, turned up defects of the game itself. None touches this step's results. They are issue #230 (Step 33),
with the one that matters reproduced. **All but the debug keys were mended in 1.0.47** (Step 33): both doors into a run go through one list
(`Main._forget_the_moment`), and `tests/test_into_a_run.gd` compares every plain variable with a game just started. The debug keys are the owner's
decision (#33 of the decisions). They are kept here as what an audit finds:

- **Loading a save from inside the hut leaves the keys in the hut.** `load_game` and `confirm_slot` never clear `room_open`. She
  stands outside, and B, 2, R, X and Z-to-build do nothing until the title or the day's end. Reproduced in a session
  (`step29/defect-room-open.txt`).
- `Sim.story_enabled`, once set by an old save, stays set for the next new game: the same seed then gives another world.
- `shelter_age` survives a new run and a load, so after one hut the next game's second task comes without its wait; `build_dir` survives too.
- On the settings' guide page a click where a slider was last laid out still moves it (found by the review: `HUD.slider_at` tests the sliders on
  every page), so the size of the HUD changes under a click on a picture of a keyboard.
- A cat saved while carrying loses what it carried; the three generators start over on a load.
- The save list opens 31 files in every redraw while it is on screen.
- Its debug keys are live in the shipped game, and `Main.tscn` has no fixed node ids (§4.6).
