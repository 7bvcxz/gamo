# The final audit (Step 32, #228)

What was asked, what proves it, what was measured, on which commit, what an auditor who had not built it found, and what is left. The Korean
report for the owner is `doc/16-final-report.md`. This is no claim that everything is done: §6 says what is not.

## 1. What was asked, and what proves it

`TRACEABILITY.md` (generated from `traceability.json`, held by **T-TRACE**): the owner's requirements, the contract of every step and every clause of every
step's acceptance, 115 clauses, each with the tests, runs and documents that prove it, and what is open in it. A citation says where the proof is. That
it holds today is said by the runs of §2.

## 2. Measured, and on which commit

Host: AMD Ryzen 7 H 255 (16 threads), 57 GB, Linux 6.8, Godot 4.7 stable, Node 24, Chromium of Playwright 1.64, software GL. **No physical phone and no person was
part of any run.** Evidence, under `~/Workspace/gamo-studio-artifacts/`: `tip4/` (the runs on `2cafa97f`), `tip5/` (`eb0dedd5`), `tip6/` (`81f7d467`), `tip2/` (`08bbd7f0`), `last/` (`2153688d`), and `step32/` (the mutations, the editor's modules).

Not everything ran on one commit: each whole run found something in Studio's tests or suites (§5), and only what the mend touched ran again. `81f7d467` is the last commit with code in it.
What a run is of is in its `loads.txt`, with the load of the machine, which another session's video rendering shared for most of the time.

| Commit | What ran on it | Result |
|---|---|---|
| `81f7d467` | the whole of §2.1 | 14 of 15; the fifteenth, a question of the run itself, passes on `a8218a24` (§2.1) |
| | Corn's later segment, checkpoint and reloaded save (`corn-speed-28` B, C) | 13/13 |
| | Corn's earned route to the end of the world (`corn-earned-28`) | 18/18; the last part 20x for twelve minutes at 19.97x |
| | the matrices of Motorio, Bubble Wrap Empire and Momonium, on a quiet machine (load 1 to 3, 2026-12-25 20:20 to 21:16 UTC) | pass, 13, 11 and 11 cells, both planted faults of each caught, release-eligible. Before, beside other work (load 8 to 14; Motorio's and Bubble Wrap Empire's on `2cafa97f`), every cell was equal and the speeds fell short of what the matrices claim |
| `eb0dedd5` | the matrices of Popcorn & Glory and of the Fun Lab | pass |
| `2cafa97f` | unit tests | 416/416 |
| | the matrices of Windup and Snowball Relay | pass |
| | the speeds of the six games of Step 30 | all as in `ADOPTION.md` §3 |
| | Corn: the matrix, 10x and 20x for four minutes each in the heavy state, pictures, the Web (`corn-speed-28` A, D, E, F); 1x beside the plain game (`corn-ab-1x`); the clock (`corn-clock-28`) | pass; 19/19; 46/46 |
| | Motorio's first day at 20x (118,780 ticks) | pass, median 19.98x |
| | a local release from the export to the rollback (`release-e2e`) | 42/42 |
| | the integration tests that had failed, and those of what had changed since | all pass |
| `08bbd7f0` | integration, whole | 326 of 331: two failed by speed beside other work, three had a stale premise (§5); all five pass on `2cafa97f` |
| | the editor (`editor-e2e` 44, `editor-modules-e2e` 61), MCP (41), a new game (33), the phone (11), Corn's picture (65), Corn's pilot (43) | all pass |
| `2153688d` | the adoption of the six games (`adopt-30`) | 89/89 |

### 2.1 From nothing to a verified build (`tools/acceptance/final-32.mjs`)

One run, in a clone of the commit with a home of its own, in 81 commands and seven minutes from nothing to the verified build. 14 of 15 checks passed on `81f7d467`. The fifteenth, step 8, failed by its own question: it wanted three
speeds at least of every game and asked Popcorn & Glory, whose matrix goes to 2x, for 10x and 20x; what had been asked was equal in all eight games. It asks for every speed of the game's matrix since `a8218a24`, and passed
there for the two games to which that asks more. What a person or an agent goes through:

1. the clone is bootstrapped from its lockfile in 2 seconds, and the doctor passes;
2. a game is made from nothing, a second thing is added to it by data, a picture is brought in with its origin on record, and its adapter conforms live;
3. it is played by touch, stepped and at 1x, 10x and 20x: one state in every variable, 10x at 9.997x and 20x at 19.993x;
4. it is paused and goes on; its recording plays back equal at 20x; ten consecutive ticks are drawn and fetched by their hashes;
5. a bug is planted: the gate refuses the build and names the check, and a defect is recorded with its build, tick and inputs;
6. the bug is taken out: the gate passes, and only who found it, not who fixed it, may verify it;
7. a build stands alone and draws in Chromium on desktop and mobile;
8. each of the eight adopted games goes along its own route stepped and at every speed of its matrix, equal at every tick (the speeds were taken as they came beside other work);
9. what it costs is measured (§2.2);
10. the game is taken away: the clone has the games it had, and this checkout and the players' folders are as they were.

### 2.2 What it costs

| | A command line call of its own, median / 95th | Over the daemon, median / 95th |
|---|---|---|
| read the state | 615 / 669 ms | 2.5 / 4.5 ms |
| one tick | 634 / 662 ms | 2.5 / 3.8 ms |
| a tap | 610 / 657 ms | 2.3 / 3.7 ms |
| list the games | 725 / 884 ms | 84 / 96 ms |

Measured in the clone of §2.1 beside other work (load 12 to 14); alone a call takes 0.4 s. Memory: the daemon 400 MB after the matrices of eight games, a session of the new game 124 MB (Corn's endgame peaked at 469 MB). Disk: 19 MB of
installed packages; the run's own home had grown to 751 MB.

Before this step a command line call took about 1.0 s, whatever it asked: every call compiled the schemas of all commands and loaded the browser library. It compiles
its own now, and takes 0.4 s (**T-CLI-LIGHT**). An agent that asks many questions keeps one connection (the daemon, MCP): a few milliseconds each.

## 3. What Studio can do with each game

| Game | Exact, stepped and at every speed | At its speed, headless | A checkpoint | The picture after a restore | The Web | More |
|---|---|---|---|---|---|---|
| Quadrillion Corn | yes | 1x, 10x, 20x | exact | the run's | the native run's states | PILOT_CORN.md |
| Motorio | yes | 1x, 10x, 20x | exact | the run's | the native run's states | PILOT_MOTORIO.md, and a gate of its own |
| Momonium | yes | 1x, 5x, 10x (11.5x at most) | exact | not claimed, and said so | the native run's states | ADOPTION.md |
| Fun Lab | yes | 1x, 10x, 20x | none: it keeps nothing; a run is had again from its inputs | — | the native run's states | ADOPTION.md |
| Popcorn & Glory | yes | 1x, 2x (3.3x at most) | exact | not claimed, and said so | the native run's states | ADOPTION.md |
| Windup | yes | 1x, 10x, 20x | exact | the run's | the native run's states | ADOPTION.md |
| Bubble Wrap Empire | yes | 1x, 10x, 20x | exact | the run's | the native run's states | ADOPTION.md |
| Snowball Relay | yes | 1x, 10x, 20x | exact | the run's | the native run's states | ADOPTION.md |

"Exact" and "at its speed" mean what `ADOPTION.md` §1 says. No game's rendered or Web speed is promised: it is this host's software renderer.

## 4. Supported and not

| | Supported | Not |
|---|---|---|
| Clock | steps, 1x to the speed a game's own frame allows, pause, holds, exact ticks, a deficit that is told | an adapter-stepped mode inside engine physics; `Engine.time_scale`; longer frames |
| Runtimes | native headless, native rendered, Chromium; each also as a phone, emulated (`device`, Step 34) | other browsers; Android and iOS; a real phone |
| State | read, hashed, compared, streamed; checkpoints of seven games, five of them with their own save too | the Fun Lab (it keeps nothing); Momonium's and Popcorn's picture right after a restore, which is said not to be the run's |
| Input | actions, keys, mouse, fingers, drags; recorded and played back tick for tick | a gamepad; a hand on glass |
| Evidence | frames, consecutive frames, video, sound, contact sheets, each with its hash | a judgement of beauty or of fun: that stays a person's |
| Data and settings | the data files of Popcorn & Glory, Windup, Momonium, Corn and the reference, read, changed and undone by a command; every item of the settings screen of every game that has one | a number that stands in a game's code is read and not changed (`ADOPTION.md` §6 says what each game would need) |
| Quality gate | all eight games, the reference, and any game made from the template (Step 36) | each gate names what it covers nothing of; none runs the Web build in a browser (`build.verify` does that) |
| Front ends | the CLI, the Web editor and MCP over one registry | `daemon.stop`, `run.clean` and `game.remove` from the editor or MCP; an agent acting as a person |
| Release | a local export, its verification, a plan, a rehearsal of the rollback | deploying: a person does it |

## 5. Security and recovery

An auditor who had built none of it went over the whole on `2153688d` and over the answers twice (`~/Workspace/gamo-studio-review/step32/AUDIT.md`, `RECHECK.md`; the same model as
the author, in a context of its own). No critical finding; five high, eight medium, eight low; in the first recheck one high (what was left of a high one), three medium, five low; in the second two medium, two low.

| | What was wrong | Now |
|---|---|---|
| H1 | a fixture session's knobs could name another home or program: the reference ran in the real user folder | only names that the game reads; the private homes come last (T-KNOB-RESERVED, T-KNOB-SESSION) |
| H2 | an adapter or an SDK that conformance never saw was `verified`, `PASS` | both are recorded and compared (T-DRIFT-ADAPTER, T-DRIFT-LIVE) |
| H3 | a gate on a stale adapter was green without a word | said, and it decides no release (T-QA-STANDS-ON) |
| H4 | a run of one check passed for the gate | `release.verify` wants every required check and names what was left out (T-B26-LEFT-OUT) |
| H5, N1 | a gate weakened on disk, and a bug mended on disk while the gate ran, were "clean" | the adapter's folder counts, and the checkout is asked again after every check (T-QA-STANDS-ON, T-QA-MOVED) |

The auditor looked at the answers twice (on `dee14447` and `feb81f03`) and said of the second that nothing critical and nothing high was open. What was found then, two medium (an
adapter swapped within one check; warnings that never reached an agent) and two low, was answered on `08bbd7f0` with tests **and not looked at again**. Forty-five answers were taken out
once each: three were missed by their tests, which were sharpened, and all forty-five are noticed (`step32/mutations.log`).

**The last whole run found six more**, all in Studio and none in a game: every row of a recording showed how a dictionary of the game had ended and not how it was in that tick
(Popcorn's matrix called a resumed run "not equal" while every state hash agreed; T-VALUES-THEN); that matrix did not declare four things that its checkpoint holds
(T-TS-WHOLE); Windup's planted fault did not move what it was said to move, and went by; three tests asked for something that was no longer so; three matrices asked for more than their game can do:
Popcorn for 4x, the Fun Lab for 20x and Momonium for 10x while every tick is recorded, all with every cell equal, and Momonium at first for its whole state in a tick in which it cannot
be read (`ADOPTION.md` §3); and Corn's acceptance wanted two checkpoints equal in every leaf, one of which holds, since Step 35, the age of a notice in wall time (every tick's hash was equal). The state hash of every tick,
which decides equality, was right throughout. These answers were made after the audit and are the author's alone.

- **Doors**: the gateway listens on a socket of its owner, the editor on the loopback with a token; both refuse foreign hosts and origins. A privileged grant is on record before the
  call at all three doors. No secret was found in the tree.
- **What happened on the way**: a probe of the auditor, meant to be refused, was not (H1): it made `app_userdata/GAMO Studio Reference Sandbox/` with one log of 174 bytes. No player's file changed.

- **Dependencies**: `ajv` 8.20.0 (MIT) with `fast-deep-equal`, `fast-uri` (BSD-3-Clause), `json-schema-traverse`, `require-from-string` (MIT); `playwright` and
  `playwright-core` 1.64.1 (Apache-2.0), Chromium by its own licences, not redistributed. Pinned by the lockfile. The engine is Godot (MIT). Nothing of these is in a game's build.
- **Recovery**: a stopped or killed daemon leaves no session behind (T-GW-ORPHAN), a half-written checkpoint or journal is told and its backup used (T-SNAP-BACKUP, T-SNAP-CRASH), a
  content change is undone to the byte (`content.revert`), a removed game is moved and not deleted (`game.remove`).

## 6. What is left

In order. "Blocks" means that #228 cannot be closed with it.

1. **#224: done.** The team gate of Corn's independent QA said `fail` (R4-T1, D25) when this was written. The owner allowed a fifth round of reviews; it was run on `241ba4b3`, and seven roles of
   seven pass (2026-12-25, Progress.md).
2. **Numbers in code.** #233 (Step 36) closed what this audit found (M4) as far as Studio reaches: data, settings and a gate for every game. The numbers that stand in the scripts of Motorio, Corn, the Fun Lab,
   Bubble Wrap Empire and Snowball Relay are read by a command and not changed by one: moving them into files changes the game, and is its owner's to decide (`ADOPTION.md` §6).
3. **The owner's to decide**: publishing Motorio 1.0.47 (Corn's public build was allowed on 2026-12-25, for #188, #192 and #193); Motorio's debug keys on the public page (decision 33); `?dev=1` of Windup, Popcorn & Glory and the Fun Lab; who
   approves a game's change that Studio needs (DECISIONS.md, C-15).
4. **Not done**: a real phone, another browser than Chromium, an Android export, a person's play. An hour of the six games of Step 30.
5. **Defects of the games, told and not mended**: Corn's second ear of a golden plant (PILOT_CORN §10); Motorio's walking hint shows arrow keys to a thumb; the cost of Popcorn's and
   Momonium's frames, which bounds their speed.
6. **Small**: `run.clean` does not reach `qa-builds/` and `removed-games/`, which only grow (L8); no drag and drop in the editor's World view.

## 7. Keeping it

- **Versions.** Three numbers that move apart. *Registry* (`registry_version`, 0.2.0): a command's input or answer that breaks a caller moves the minor while it is 0.x, and the major from 1.0 on; a caller that pins another is refused. It moved for the first time in Step 32. *SDK* (`SDK_VERSION`, with every
  adapter's `sdk_range`): a runner that an older adapter could not run under moves the minor while it is 0.x; an adapter outside its range is refused, never guessed at. Any other change of an SDK file makes every adapter `stale` until it is conformed again.
  *Documents* (checkpoints, replays, manifests, builds) carry their format; a new Studio reads the old one or says that it does not.
- **When a game or an adapter changes**: `adapter.conformance`, then `adapter.conform`. Until then its sessions say `stale` and what is another (`drift`), their verdict is
  NOT-MEASURED, and no gate or matrix of it decides a release.
- **When the SDK changes**: the reference's tests, then every adopted game's `T-ADOPT-<game>` and its matrix; Motorio's and Corn's acceptance for what touches the clock. A change
  that is not asked for by a game does not go in.
- **When the engine changes**: BASELINES first (what the engine does by itself), then the clock's own tests; the pins in `package.json` and `doctor` move together.
- **When a check fails**: it is run again alone and on a quiet machine before it is believed, and both runs are kept. An equality that fails is never excused by load.
- **Rolling back**: an adapter is a folder, the SDK is a folder, no game contains either. `git revert` of the commit is the whole procedure.
- **Who**: one session at a time builds and pushes; whoever built a change does not review it (TEAM.md).
