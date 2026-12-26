# Every game of the repository, and what Studio can do with it (Step 30, #226)

Two pilots came first (Corn, `PILOT_CORN.md`; Motorio, `PILOT_MOTORIO.md`). This step took the rest. The list is made again from the
repository, not from an older one: every folder with a `project.godot`, nested ones too (`discover`, `gstudio workspace.inventory`), and
every folder of a game that never became a project.

**No line of any of these games was changed.** Everything is in `adapters/<game>/`, in the SDK and in the checks. A build of a game
contains nothing of Studio (§3, column 8).

## 1. The list

| Project | State of the game | In Studio | Clock and speed (headless) | Checkpoint |
|---|---|---|---|---|
| `quadrillion-corn` 0.1.13 | in development | adopted in Steps 27–28 (its team gate passed in the fifth round, #224) | exact; 20x at its speed | exact, with its picture (Step 35) |
| `motorio` 1.0.47 | in development, the main game | adopted in Step 29 | exact; 20x at its speed | exact, with its picture |
| `momonium` 0.85.0 | in development, shipped on Pages | **adopted** | exact; 10x at its speed | exact; the picture is not put back, and says so |
| `momonium/experiments` 0.101.0 (the Fun Lab) | nine small experiments; how they go on is the owner's open decision (`DECISION.md`) | **adopted** (project id `momonium-experiments`) | exact; 20x at its speed | none: the Lab keeps nothing; a run is had again by its inputs |
| `popcorn-glory` 0.48.1 | a release candidate that waits for the owner's word (`RELEASE_CHECKLIST.md`), on Pages | **adopted** | exact; 2x at its speed (§2.4) | exact; the picture is not put back, and says so |
| `windup` 0.12.1 | in development, shipped on Pages | **adopted** | exact; 20x at its speed | exact, with its picture |
| `bubble-wrap-empire` 0.5.0 | an incremental proof of concept (`incre-poc/`), playable | **adopted** | exact; 20x at its speed | exact, with its picture |
| `snowball-relay` 0.5.0 | an incremental proof of concept (`incre-poc/`), playable | **adopted** | exact; 20x at its speed | exact, with its picture |
| `gunslinger` 0.1.0 | dormant: a prototype built to answer one question; no change to it since 2026-08-08 | **not adopted** (§4) | none | none |
| `looproom` 0.1.0 | dormant: a prototype; no change to its game since 2026-08-09 (a commit of 2026-09-01 touched an editor cache in its folder) | **not adopted** (§4) | none | none |
| `nowhere` | dormant: 104 lines, two rooms; no change since 2026-07-16 | **not adopted** (§4) | none | none |
| `incre-poc/`, `motorio-twoshot/` | documents only: a scorecard of proofs of concept, and a goal that was never built | nothing to adopt | — | — |
| `gamo-studio/reference/sandbox`, `tests/fixtures/**` | Studio's own | the reference and the test fixtures | as their tests say | as their tests say |

"Exact" means the same state hash at every tick of the game's route, stepped, at every speed, across speed changes, a pause and lag, and
equal variables at the probes: the game's matrix in `adapters/<game>/timescale/`. Which variables: of Bubble Wrap Empire, Snowball Relay and
Windup every one in the scene; of Momonium and Popcorn every one of the rules, and of the screen those the adapter keeps because a tap depends on
them (the rest of the screen is compared across a restore, §2.3); of the Lab every plain one of the run and its parts, but for the date and
the frames a second in a finished run's record and the two the hit sounds keep. "At its speed" means at least 95% of the
speed asked for, measured (§3). A speed that is exact and not reached is said so by the session itself (`effective_speed`); it is never
made up by longer frames.

## 2. The six adoptions

### 2.1 Bubble Wrap Empire and Snowball Relay

One `Main.gd` that paints itself, over rules that step by the frame's delta. No save. The clock is the sum of the deltas the game keeps
(`_clock`). A checkpoint is the whole scene, every variable and engine property to the bit (the SDK's `carry.gd`). When the browser last vibrated is in no comparison: only a browser that can moves it, and no rule reads it.

- **Snowball lays its controls out in `_draw`.** With the canvas gate closed (nothing is painted headless) they lay as at the last touch:
  Studio could not say where the panel's buttons were. The adapter asks the game to lay them out before a tick when nothing is drawn.
- Two of the first routes pressed a finger that was already down. No hand can do that, and the engine merges the moves of one finger in a
  frame: the game in its own loop and a session disagreed. The routes were corrected, and a test asks it of every route (T-ROUTE-HANDS).

### 2.2 Windup

An atelier of rules (`atelier.gd`) under a scene of dolls, a clock of its own with reasons to stand, a save every few seconds. The clock is
its own, counted on over a restart. The checkpoint is the whole scene, with its picture.

### 2.3 Momonium

The largest: 350 scripts, 1,159 functions in the inventory. The island is a `Simulation`: whole milliseconds and a queue of events, moved
in one place by the frame's delta.

- **Its controls are laid out in deferred calls**, which run after every `_process`. Asked at the end of a tick, a button was where it had
  been before the layout. The SDK has a third tick phase for it, `deferred` (CLOCK_CONTRACT §6).
- **A sale replaces the scene** with another island, whose clock begins at nought. Studio's goes on; the adapter counts from the tick the
  old one ended at. The first version began again and hid 169 ticks; a test sells an island (T-SCENE-CLOCK).
- **In the background it stands**: a hold (`background`). The first frame after it comes back stands too, by the game's own rule; it is a tick,
  and it is counted as one in which the island did not move.
- A checkpoint is the island by its own `save_state` and then every variable of every system (what the save leaves out: the fraction of a
  millisecond, the last minute's income), and what of the screen decides a tap: the selection, the open panel and tab, the schedule, the
  tutorial, the camera, the settings. The rest of the screen is shown again from the island, so the picture is not said to be the run's.
- **A checkpoint asks its screen.** The first version compared named fields, and the review found eight situations in which another game came back
  with every comparison equal, and one after which no checkpoint could be restored at all. Now each checkpoint holds where every control lies and every
  plain variable of every script on the screen; after a restore everything is laid where it lay, the variables are read again, and what is not back refuses it by name. Eighty-three
  names may differ, each with its reason (`PICTURE` in the adapter): clocks of pictures, caches, what the finger last hovered.
- **Speed:** a frame of its interface costs about 1.1 ms on a fresh island, the simulation about 1 µs. So it keeps 10x, and 11.5x is the most there is (§3, column 6).

### 2.4 Popcorn & Glory

Five experiments in one app; the factory is the game. The rules count whole milliseconds and move only by `advance(ms)`.

- **It runs while the tree is paused**, and Studio holds a game between two ticks by pausing the tree. Under Studio's clock the root is an
  ordinary node; under the game's own driver it is as the game made it.
- **After a hitch it counts the wall clock**, not the frame's delta. A frame of a stepped session looks like a hitch. The adapter tells the
  app before every tick that no frame came before, so it takes the delta. Left out, the matrix fails: it is the matrix's planted fault.
- Two taps are judged by wall time: the second tap on restart (2.5 s), and a contest entry just after its list moved (0.6 s). At first such a tap was
  counted against the verdict, and no checkpoint was taken while a restart was asked for; a random hand then found that at 20x the question is never
  taken back, and every later checkpoint was refused. Under Studio's clock both are now counted in ticks, as many as pass in that time at 1x: the
  adapter writes the noted time again before every tick's inputs. A checkpoint carries what is left of them.
- Its screen is asked as Momonium's is (sixty-one names may differ).
- **A kettle held at a checkpoint never heard the finger lift.** The window's GUI remembers which control a press began on; a rebuilt scene
  had no such memory, and the kettle burned. The runner now presses a held finger again after an apply, with the tree standing.
- **Speed:** its view does its work in every frame (customers, goods and their places, whether painted or not); the rules take 0.035 ms. A tick of
  the route takes about 4.7 ms, with or without what the adapter does in it. So it is exact at every speed and keeps 2x; asked for 4x it reaches
  3.1x, and 3.3x is the most there is (§3, column 6). An earlier build of the game had kept 4x, and the claim was taken back when it was measured again. That is the
  game's to change, not Studio's; nothing was changed.

### 2.5 The Fun Lab

A launcher and nine experiments, each run from nothing and kept nowhere. The clock is the run's own play time, and on the launcher the
time its sea has moved, one after the other.

- **No checkpoint**, said with its reason. The Lab has no save, and each experiment makes its picture in the calls that change its level.
  Forcing one would have meant a restore written nine times for runs of three minutes, which a recording gives back in seconds. The SDK had no
  room for a game without checkpoints (recording, playing back and the matrix all took one); now it has.
- **A fresh clone could not be imported cleanly**: the project names its own font, which the engine opens before it has imported it. The
  same happened to Motorio in July. Studio now knows that error from every other and imports again, and judges the second run.
- Focus lost stands it: a hold (`paused`).

## 3. What was verified

`tools/acceptance/adopt-30.mjs <game>` on the committed code, and each game's matrix. Evidence: `~/Workspace/gamo-studio-artifacts/step30/`.

| Game | 1 clock | 2 the engine alone | 3 commands | 4 checkpoints | 5 hold | 6 speed asked for, reached | 7 Web, ticks | 8 build | 9 its tests | the matrix |
|---|---|---|---|---|---|---|---|---|---|---|
| Bubble Wrap Empire | yes | 24 points, 7,200 ticks | 9 pairs | 3 moments | has none | 10x runs at 9.998x, 20x runs at 19.997x, max runs at 308.147x | to 3,000 | yes | yes | 11/11 cells equal, 2/2 faults caught |
| Snowball Relay | yes | 24 points, 7,200 ticks | 10 pairs | 3 moments | has none | 10x runs at 9.998x, 20x runs at 19.997x, max runs at 387.929x | to 3,000 | yes | yes | 11/11 cells equal, 2/2 faults caught |
| Windup | yes | 36 points, 10,800 ticks | 6 pairs | 3 moments | yes | 10x runs at 9.999x, 20x runs at 19.998x, max runs at 157.453x | to 3,000 | yes | yes | 11/11 cells equal, 2/2 faults caught |
| Momonium | yes | 36 points, 10,800 ticks | 7 pairs | 3 moments | yes | 5x runs at 5x, 10x runs at 9.999x, max runs at 11.516x | to 3,000 | yes | yes | 11/11 cells equal, 2/2 faults caught |
| Popcorn & Glory | yes | 30 points, 9,000 ticks | 8 pairs | 3 moments | has none | 2x runs at 1.988x, 4x runs at 3.073x, max runs at 3.288x | to 3,000 | yes | yes | 10/10 cells equal, 2/2 faults caught |
| Fun Lab | yes | 30 points, 9,000 ticks | 8 pairs | 1 moment | yes | 10x runs at 9.999x, 20x runs at 19.997x, max runs at 45.9x | to 3,000 | yes | yes | 10/10 cells equal, 2/2 faults caught |

Columns 1 to 5 and 7 to 9 are of commit `2153688d` (`last/`), column 6 of `2cafa97f` (`tip4/`), the matrices of `2cafa97f` (Snowball Relay, Windup), `eb0dedd5`
(Popcorn & Glory, the Fun Lab; `tip5/`) and `81f7d467` (Bubble Wrap Empire, Momonium; `tip6/`). What came between them, for these six: in the runner a recorded tick's values, a letter that lies across
two reads, and where a captured picture says the world lies in it; Windup's planted fault, what the manifests declare, the matrices, tests. No file of a game.

**All of this table is of SDK 0.2.2.** Step 36 made 0.2.3 of it (`runner.gd`, `carry.gd`) and gave these six adapters a `settings` command. Each was conformed live again, and its gate ran the first minutes, a checkpoint (not the Lab) and four headless cells of its matrix on that code, equal at every tick
(`step36/`). **The whole matrices of all eight games ran on SDK 0.2.3 on 2026-12-26** (`2fb96324`, `tip8/`, a quiet machine): every cell equal, both planted faults of each caught, each release-eligible; the speeds that fall short of a matrix's unadvertised claims are in `FINAL_AUDIT.md` §2, which also says which whole matrix ran on which commit.

**The matrices of Bubble Wrap Empire and Momonium passed whole on a quiet machine** (2026-12-25, `81f7d467`, load 1 to 3 before each; release-eligible), Motorio's with them. The runs before had every cell equal and both
faults caught too, but beside another session's video rendering (load 8 to 14) they were slower than the matrices claim; they are kept beside the new ones (`tip4/`, `tip6/*.before-*`). Drawn and with every tick
recorded, 20x reaches 16.9x in Bubble Wrap Empire and 17.7x in Motorio: limitations, not claims.

- **The matrix** records every tick, which costs time too, so its speeds are lower than those of column 6. On the first quiet run three matrices failed, and what
  they ask for was changed, not how they judge: Popcorn & Glory asked for 4x, which its view does not reach (1.6x to 3.8x while recorded; its speeds are 1x, 2x and max); the Fun Lab
  claimed 20x while every tick is recorded, and its first two experiments go at 16x to 19x then (unrecorded the route runs at 20x: column 6); in both every cell was equal. Momonium was read in one of the twenty ticks
  in which its money swells, where the adapter refuses with the reason: its matrix stopped before the first cell. Run whole for the first time after that (load 5 to 6.5), every cell was equal and both faults were caught, and
  10x with every tick recorded came to 6.25x; the claim was taken back. On a quiet machine (load 1.1, `tip6/momonium.matrix.json`) it is met, at 9.986x: the matrix does not advertise it, though it can do it. The claims of the other two that do not hold stand in their matrices as limitations, with what was measured.
- **1** The clock: 300 stepped ticks are 300 of the game's own, none hidden; the verdict on the verified source tree is PASS.
- **2** The route played in the engine's own loop with no runner in it goes through the session's states (24 to 36 points each).
- **3** Every action command leaves the state its tap or key leaves. For Bubble Wrap Empire and Snowball Relay the comparison leaves out the digest of
  `Main`'s other variables (`rest.main`): among them are the game's own notes of where the finger was and how long it stayed, which a command has not.
- **4** Checkpoints in awkward moments, rewound and restored in a new session, go on as the straight run; a picture claimed is compared in pixels.
- **5** A hold: nothing passes, nothing is caught up.
- **6** The speed, unrecorded, the median of three.
- **7** The Web: the QA build in Chromium goes through the native run's states.
- **8** A standalone build of the committed game holds nothing of Studio and draws in Chromium on desktop and mobile. Three of the six would not pass the
  release gate as they are (§6, `?dev`); the acceptance knows those findings by name, and any other fails it.
- **9** The game's own headless tests on a copy of the commit.
- **10** The player's own folder is as it was. Where this machine has none, the check says so.

And a seeded random hand (`tools/acceptance/random-hand.mjs`): it plays within the rules as it likes, saves in the middle of what it does, and the run that goes on from there has to end
where the straight one did, in place, in a new session, and at speed. On the last code but for two mends (a scene on its way out, a planted fault) 186 such runs of the six games ended equal and none did not; six checkpoints were
refused, each with its reason (five of Momonium, one of Popcorn).

## 4. Not adopted, and why

`gunslinger`, `looproom` and `nowhere` are prototypes that no commit has worked on for more than four months; the step asks that such
games are not grown. An adapter is a promise that has to be kept with every change of the SDK, and here it would serve no work. What they
are worth today was measured (`step30/dormant.txt`):

| | In the pinned engine (4.7) | Its own tests | What an adoption would take |
|---|---|---|---|
| `gunslinger` | imports and runs 600 frames without an error | 7 of 7 files pass | rules in `_process`, no save: the shape of §2.1 |
| `looproom` | imports and runs 600 frames without an error | 10 of 10 files pass | rules in `_process`, no save: the shape of §2.1 |
| `nowhere` | imports and runs 600 frames without an error | it has none | 104 lines, two nodes that move in `_process`: the shape of §2.1 |

If one is taken up again, it is adopted then, by the steps of `sdk/README.md`.

`incre-poc/` holds a report and a scorecard; the two concepts it kept are §2.1's games. `motorio-twoshot/` holds a goal and a vision.
Neither has a project to run.

## 5. What adopting six games changed in Studio

SDK 0.2.2. Every adapter written before keeps working unchanged (`sdk_range` `^0.2.0` and `^0.2.1` include it).

| Change | Asked for by |
|---|---|
| `carry.gd`: a checkpoint of a scene that keeps no save, digests, the event ring | all six |
| `tick_phase: "deferred"` | Momonium |
| a headless session has the window it names, before the scene is made ready | every game that lays itself out by its window |
| `drag`: a finger that moves | Snowball's swipes, Momonium's camera |
| a held finger is pressed again after a restore | Popcorn |
| an `attach()` that fails is told at once | the first wrong seam name |
| recording, playing back and the matrix without checkpoints | the Fun Lab |
| a replay is played in the window it was recorded in | Snowball |
| the import of a project with its own font | the Fun Lab |
| `after_boundary`, time exceptions in both lints, commands checked for registration | Momonium, Popcorn, the Fun Lab |
| `carry.places`/`put`: every control is laid where it lay; `snapshot.prove`: whether a checkpoint can be put back, asked now | Momonium (the re-check) |
| what ends a hold goes ahead of a step that waits for its end (the focus, a tap, the game's command waited behind it for ever) | Windup, the Lab (the re-check) |
| `carry.look`: a checkpoint asks its screen what is back; what cannot be made again is refused at the save | Momonium, Popcorn (the review) |
| a checkpoint names its window, and a restore opens one of that size | every game that lays itself out by its window (the review) |
| a session whose restore failed for good fails its verdict | Momonium (the review) |
| the census follows a call into the scripts that extend the caller's; the pause lint reads any argument, and an add-on that ships | Popcorn's `_tick` (the review) |
| an adapter that cannot list what is asked for is told so, and a list with no kind has every kind (it was empty: "there is nothing here"); a cursor works for an adapter that has none of its own | the random hand, which had played blind |
| the player's folder in a manifest is checked against the project | Popcorn, whose folder was named wrongly (the review) |
| the session copy keeps the HTML page the Web preset names, though its filter leaves the folder out | Momonium, which had no Web session without it |
| a digest asks again of a variable that held nothing at first (it was in no hash, whatever it held later) | found while comparing the Web |

**Rolling back.** An adapter is one folder. Without `adapters/<game>/` the game is as before this step: listed, not adopted. An adapter
that asks for the new SDK says so (`sdk_range: "^0.2.2"`), and an older Studio refuses it with `E_VERSION`; it does not guess.

## 6. Known limits

- The census finds a called function in the caller's own file and in the scripts that extend it first, and does not follow a page's bridge, so some
  functions of Windup, Momonium and the Lab are in no inventory (`Atelier.release`, every experiment's `dev`, …). They were read while adopting.
  Following them would add functions to Motorio's and Corn's inventories too.
- **`?dev=1` on a public page** gives any visitor the game's own test functions, in Windup, Popcorn & Glory and the Fun Lab (`run_config.gd`,
  `bridge.gd`). Their authors put it there on purpose, for tests on the public address. Studio's release gate names it (`bridges: url:dev ungated`)
  and would not pass a release with it. Whether it stays is the owner's to decide; no game was changed. The same three read their own address
  through `JavaScriptBridge`, which the gate cannot follow and says so (`unknown`): each was read, and only routes the page.
- **A checkpoint of Momonium or Popcorn can still turn out not to be restorable**: the screen is shown again and then asked, and what nobody has met yet
  is told at the restore, by name, not at the save. The review and a random hand met some fifteen such moments of Momonium, all answered, and none in their last
  66 (Momonium 29, Popcorn 37). For a checkpoint that matters later there is `snapshot.prove`, which puts it back once in a session of its own.
- In Momonium's very first tick a press reaches the island in the engine's own loop and not in a session (from the second on they agree).
- A checkpoint is refused, with the reason, where the next tick is not the checkpoint's to give back: a button held down (every game), something being
  dragged, a finger down over an open panel, the half second in which the HUD gathers what to tell and its money swells, or the frame in which the game has just come
  back (Momonium); a finger still down on a control that something else has covered since (every game). With the finger up, or when the HUD is done, it is taken: on the busiest
  island tried the longest wait was 17 ticks, and 68 of 600 ticks were refused. How often a random hand meets that is in §3.
- The three routes that were played (`popcorn-glory`, `momonium`, the Lab) are first minutes. Nobody has asked these games about an hour.
- **Numbers that stand in code are read by a command and not changed by one** (Step 36, CONTENT.md §4b). To change them by `content.apply` each game would have to read them
  from a file, which is a change of the game and its owner's to decide:
  - `motorio`: `scripts/Defs.gd` (368 constants) into data files, read before the world is made. `Defs` is also types, colours and pictures: only the balance would move.
  - `bubble-wrap-empire`, `snowball-relay`: `scripts/Sim.gd` (`BASE_COST`, `COST_GROWTH`, the effects), one small file each.
  - the Fun Lab: each experiment's levels stand in its own script, so that one can be thrown away whole. One file per experiment would keep that.
  - `quadrillion-corn`: `scripts/Defs.gd` (105 constants), whose numbers its catalogue test holds against the design (it is in the gate).
  - `popcorn-glory`, `windup`, `momonium`: their balance is in files already; what is left in code is how things look and move.
- Settings are named and set by one command a game (`settings`, Step 36). The Lab's speaker is on an experiment's page, so its command says so on the launcher.
- The six routes are played in one window, 720 by 1280. Another window is another layout; a checkpoint carries its own (SNAPSHOTS §6).
- Rendered speed is the host's (software GL here); nothing is promised about it.
