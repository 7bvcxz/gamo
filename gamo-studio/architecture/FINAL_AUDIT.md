# The final audit (Step 32, #228)

What was asked, what proves it, what was measured, on which commit, what an auditor who had not built it found, and what is left. The Korean
report for the owner is `doc/16-final-report.md`. This is no claim that everything is done: §6 says what is not.

## 1. What was asked, and what proves it

`TRACEABILITY.md` (generated from `traceability.json`, held by **T-TRACE**): the owner's requirements, the contract of every step and every clause of every
step's acceptance, from Step 00 to Step 36 and of this audit, 148 clauses, each with the tests, runs and documents that prove it, and in nineteen of them what is open. A citation says where the
proof is. That it holds is said by the runs of §2, each of the commit it names.

## 2. Measured, and on which commit

Host: AMD Ryzen 7 H 255 (16 threads), 57 GB, Linux 6.8, Godot 4.7 stable, Node 24, Chromium of Playwright 1.64, software GL. **No physical phone and no person was
part of any run.** Evidence, under `~/Workspace/gamo-studio-artifacts/`: `tip4/` (the runs on `2cafa97f`), `tip5/` (`eb0dedd5`), `tip6/` (`81f7d467`), `tip7/` (`a8218a24`), `tip8/` (`2fb96324`), `tip2/` (`08bbd7f0`), `last/` (`2153688d`), `step36/` (one folder a commit), `corn-0.1.14/` (`studio/` of `470b4909`, `studio3/` of `0a4ff14b`), and `step32/` (the mutations, the editor's modules).

Not everything ran on one commit: each whole run before the last found something in Studio's tests or suites (§5), and only what the mend touched ran again. **The SDK and `src/` last changed in `83862b6b`** (Step 36, SDK 0.2.3). After it `0a4ff14b` (Corn 0.1.14) changed Corn's adapter (`adapter.gd`: the screen-shake setting of 0.1.14; `studio.json`: what conforming on 0.1.14 wrote, the `settings` command with `shake` among it; its self-test), Corn's gate (one more unit file of the game), `corn-ab-1x.mjs` (it asks for the self-test's nine checks) and `corn28.test.mjs` (two anchors and an assertion);
the rest since is documents and tests. **`2fb96324` is all of that with this step's five new tests, and the last whole runs are of it** (first rows below); the commit that carries this sentence differs from it by documents only. An older run is of an older commit and says nothing by itself of a later one: between `81f7d467` and `83862b6b` lie changes of the SDK (`runner.gd`, `carry.gd`), of `src/`, of seven of the eight adapters' scripts, and the gates.
What a run is of is in its `loads.txt` or `runs.txt`, with the load of the machine, which another session's video rendering and our own browser gates shared for most of the time.

| Commit | What ran on it | Result |
|---|---|---|
| `2fb96324` (SDK 0.2.3; `tip8/`, a quiet machine: load 0.6 to 2.4 at each start, 2026-12-26 08:09 to 11:07 UTC, one run at a time) | the whole of §2.1 | **15 of 15** |
| | **the eight whole matrices** (`timescale.run`, every cell and both planted faults) | all pass and are release-eligible: 13, 13, 11, 10, 10, 11, 11, 11 cells (Corn, Motorio, Momonium, the Fun Lab, Popcorn & Glory, Windup, Bubble Wrap Empire, Snowball Relay), every cell equal at every tick, both planted faults of each caught. Speeds not reached, none of them advertised, each a limitation in its matrix: Corn 20x on the Web (1.84x), Motorio drawn 20x (17.72x), Bubble Wrap Empire drawn 20x (16.78x), the Fun Lab 20x with every tick recorded (18.76x), Popcorn 4x (3.29x) |
| | unit tests | 436/436 |
| | the static conformance of the sandbox and the eight adapters (13 checks each, the verified source tree among them: no adapter is stale; `tip8/conformance-full.ndjson`) | 9 of 9. Each adapter was conformed live when it last changed (Corn on `0a4ff14b`, the others in Step 36), not again here |
| `0a4ff14b` (Corn 0.1.14; `corn-0.1.14/studio3/`) | unit tests; Corn's gate; `corn-ab-1x`; `corn-picture-35`; `corn-clock-28`; `corn28r5`, `corn35`, `data36` | 431/431; 42/42; 19/19; 65/65; 46/46; 6/6, 4/4, 7/7. **`corn-ab-1x` did not run on Step 36's commits.** On `470b4909` it was 18 of 19: the adapter's self-test was stale since Step 36's first commit, `f2f51104` (it gave a talent that is refused since then, and did not know two names of the interface; a third name is 0.1.14's own), so `main` carried a failing self-test from the push of Step 36 (`31362151`) to `0a4ff14b`, where it was mended |
| `83862b6b` (SDK 0.2.3) | unit tests | 431/431 |
| | what the last answers of Step 36 touch, and what measures a speed: `qa21`, `review30`, `team20`, `adopt30`, `present10`, `observe11`, `timescale19`, `evidence14` | all pass |
| | the gates of the seven games of Step 36, in two runs | 35 of 35. In the first, at load 15, 32: the Fun Lab's 20x was equal at every tick and reached 9.96x; its gate passed whole alone (load 3.4) |
| | Motorio's gate | 41/41. Started once before without a gateway, and `blocked` |
| | Corn's earned route (`corn-earned-28`) and its later segment (`corn-speed-28` B, C) | 18/18; 13/13 |
| | the editor's modules | 66/66 |
| | **the games' matrices: four headless cells of each, in its gate** (stepped, 1x, the game's own speed, max) | equal at every tick. The matrices of the rows below are of SDK 0.2.2; the whole matrices on SDK 0.2.3 are of `2fb96324`, above |
| `f2f51104` | the other 27 integration files; the editor (`editor-e2e`) | all pass; 44/44. `present10` and `observe11` failed there by a speed, beside other work, and pass above |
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

One run, in a clone of the commit with a home of its own, in 81 commands and five minutes (315 s; 401 s beside other work) from nothing to the verified build. **15 of 15 checks pass on `2fb96324`**, on a quiet machine (load 2.4 at its start, 1.8 at its end). On `81f7d467` it was 14 of 15: the fifteenth, step 8, failed by its own question: it wanted three
speeds at least of every game and asked Popcorn & Glory, whose matrix goes to 2x, for 10x and 20x; what had been asked was equal in all eight games. It asks for every speed of the game's matrix since `a8218a24`, and passed
there for the two games to which that asks more. What a person or an agent goes through:

1. the clone is bootstrapped from its lockfile in 1 to 2 seconds, and the doctor passes;
2. a game is made from nothing, a second thing is added to it by data, a picture is brought in with its origin on record, and its adapter conforms live;
3. it is played by touch, stepped and at 1x, 10x and 20x: one state in every variable, 10x at 9.998x and 20x at 19.994x;
4. it is paused and goes on; its recording plays back equal at 20x; ten consecutive ticks are drawn and fetched by their hashes;
5. a bug is planted: the gate refuses the build and names the check, and a defect is recorded with its build, tick and inputs;
6. the bug is taken out: the gate passes, and only who found it, not who fixed it, may verify it;
7. a build stands alone and draws in Chromium on desktop and mobile;
8. each of the eight adopted games goes along its own route stepped and at every speed of its matrix, equal at every tick (on `2fb96324` at load 0.5 to 1.4: every asked speed reached but the Fun Lab's 20x with every tick recorded, 18.77x);
9. what it costs is measured (§2.2);
10. the game is taken away: the clone has the games it had, and this checkout and the players' folders are as they were.

### 2.2 What it costs

| | A command line call of its own, median / 95th | Over the daemon, median / 95th |
|---|---|---|
| read the state | 422 / 437 ms | 2.3 / 2.8 ms |
| one tick | 428 / 447 ms | 2.4 / 2.8 ms |
| a tap | 419 / 436 ms | 2.2 / 2.6 ms |
| list the games | 484 / 507 ms | 57 / 62 ms |

Measured in the clone of §2.1 on `2fb96324`, on a quiet machine (load 2.4 at the run's start, 1.8 at its end; 20 calls of a process of its own, 100 over the daemon). Memory: the daemon 350 MB after the cells of eight games, a session of the new game 126 MB (Corn's endgame peaked at 469 MB). Disk: 19 MB of
installed packages; the run's own home had grown to 816 MB. Beside other work (load 12 to 14, `81f7d467`, `tip6/`) a call of its own took 610 to 725 ms at the median, one over the daemon 2.3 to 2.5 ms (84 ms for the list), with 400 MB and 124 MB.

Before this step a command line call took about 1.0 s, whatever it asked: every call compiled the schemas of all commands and loaded the browser library. It compiles
its own now, and takes 0.42 s alone (the table above; **T-CLI-LIGHT** holds what is loaded, not the time; no run of the 1.0 s is kept). An agent that asks many questions keeps one connection (the daemon, MCP): a few milliseconds each.

### 2.3 Against the start: the eleven goals

`ROADMAP.md` §5 set them at Step 00, with what was found then (`BASELINES.md`; the numbers of S1 and R1 are historical, not measured by Studio). What was reached is read from the runs named here; paths are below `~/Workspace/gamo-studio-artifacts/`,
and the tests cited pass on `f2f51104` or `83862b6b` (`step36/`). **Met** is the whole target. **Met with a limit** says what of the target is not reached. Three are met, eight are met with a limit; none is unmet, and none was left unmeasured.

| Goal | At the start | Target | Reached | Evidence | Verdict |
|---|---|---|---|---|---|
| S1 speed of the suites | Corn's browser gate: 7,156 s for 20 entries, all at 1x | rules and progression at 10x or more, exact to the tick; what is looked at stays at 1x or stepped | Studio plays Corn's earned progression (67,925 ticks, 37.7 minutes of play), equal at every tick, in 2,264 s at 1x, 227 s at 10x (9.995x) and 113 s at 20x (19.986x); with its 102 stops 2,472, 406 and 293 s. Motorio's first day (118,780 ticks): median 19.98x. **Corn's own gate is no faster**: all of it is still at 1x, none of its suites was moved to Studio's clock, and it took 7,330, 7,940 and 7,343 s, each time beside other work (load 13 to 26) and with failures. Popcorn & Glory keeps 2x | `step36/83862b6b/corn-earned-28.log`; `tip4/motorio-29-10_11.log`; `step00/corn_playability_gate_20261214.log`, `step28/qa/regression-qa/` (two), `corn-0.1.14/playability.txt` | met with a limit |
| S2 600 ticks a second | Corn's loop does 8 ticks a frame at most and drops the rest | 600 ticks a second on the reference with none dropped, or a measured limit | 1,800 of 1,800 ticks in 3.0 s, headless and drawn (172 pictures), each the game's own (load 12). The limits, measured: the Web goes at 1.0x when asked for 20x; with every tick painted 959 ticks a second on a quiet machine, 416 and 454 on a busy one | T-SCHED-30HZ-20X, T-SCHED-OVERLOAD: `step36/f2f51104/sched09.log`; `step36/83862b6b-quiet/timescale19.log`, `present10.log`; `step36/f2f51104/present10.log` | met |
| S3 a defect again | run a browser suite of 2 to 17 minutes again and hope for the same timing | one command plays a recorded run to the tick that fails | `scenario.reproduce` plays a failed run's package back and says whether it fails the same way; `replay.play` stops at a tick (`until_tick`) and names the first tick that differs. It needs a run that Studio recorded: a failure in a game's own browser suite is still run again | T-SCN-REGRESSION, T-RPL-DIVERGE, T-RPL-SEEK: `step36/f2f51104/scenario18.log`, `replay13.log` | met |
| Q1 what is seen | each game had a frame recorder of its own | every visual claim cites ten or more consecutive real frames, with run, tick, frame and hash | what moves is shown so for the reference, for the new game (10 ticks, each fetched by its hash), for Corn and for Motorio (12, 12 and 24 ticks each). **Not every claim is**: a restored picture is judged at four ticks a situation, no movement is claimed of the six games of Step 30, and no gate of the eight games looks at consecutive frames | T-EVD-CONSEC, T-EVD-GAPS; `tip6/final-32.log`, `tip4/corn-speed-28.log`, `tip6/motorio.matrix.json`, `tip2/corn-picture-35.log` | met with a limit |
| Q2 checks that stand apart | a shipped check judged a result by the function that had made it | landmarks and anchors are checked apart from the code that places; a planted misregistration fails | the drawn pixels are asked, and a decoder that is not Studio's; a frame shifted, one mirrored and a landmark 3 pixels off are refused, and pass when mended. That is the reference's sprite and Corn's clips as art: Studio observes no sprite that an adopted game places itself (`ANIMATION.md` §4) | T-ANIM-BAD, T-ANIM-OBSERVE-MIRROR, T-EVD-LANDMARK, T-QA-SEEDED: `step36/f2f51104/animation16.log`, `step36/83862b6b/qa21.log`, `step36/83862b6b-quiet/evidence14.log` | met with a limit |
| R1 tests that hold under load | three Corn suites failed under load and passed alone; seven of the Fun Lab's as well | in Studio's suites no claim on game time is judged by a band of wall time; a quarantine has an owner and an end; a rerun stands beside the first run | what a game did is judged by ticks and states. The wall clock judges a speed, a cost, what belongs to it (a toast, a guard) and time limits; one test has a band beside its ticks (T-PRES-SLOWMO-PAUSE: 30 ticks at a quarter speed in 1.7 to 2.6 s). All nine quarantines are empty. **A busy machine still fails Studio's checks of speed**: at load 12 to 15 `present10` twice, T-OBS-COST once and the Fun Lab's gate once (9.96x of 20x, equal at every tick); all passed when they ran again, and both runs are kept. The games' own browser suites are as they were: 2, 6 and 3 of Corn's 20 entries failed beside other work | T-QA-QUARANTINE, T-QA-STATUSES, T-QA-CELLS; `step36/README.md` and the `runs.txt` beside it | met with a limit |
| R2 where runs write | a game's tests write into the player's real folders unless each remembers not to | nothing outside a run's own folder, enforced and not remembered | every child of Studio gets private homes, put last; the real folders are compared after every session, and a change fails it. **It was got through once**: on 2026-12-24 a probe of the auditor's left a folder with one log of 174 bytes (§5, H1). Closed by a rule and two tests; nothing was found there since. The games' own suites, started by their own scripts, write where they did | T-ISO-HOME, T-ISO-CROSS, T-KNOB-RESERVED, T-KNOB-SESSION; `tip6/final-32.log` (10), `step36/83862b6b/corn-earned-28.log` | met with a limit |
| A1 all by command | four kinds of surface, each a game's own | every public action of Studio is a command, or a check fails; the CLI, the editor and MCP alike | 238 commands; a feature that is not wired fails a test; the CLI and the editor give one answer and one state, and MCP reaches every command. Three are of the CLI alone and say why. The numbers in the code of five games are read and not changed (§6) | T-REG-COV, T-PARITY-CLI-EDITOR, T-MCP-TOOLS: `step36/83862b6b/unit.log`, `step36/f2f51104/parity23.log`; `step36/83862b6b/editor-modules-e2e.log`; `tip2/mcp-e2e.log` | met with a limit |
| A2 a second pair of eyes | a review depends on the developer remembering to ask | nobody passes his own work; who reviewed, and in which context, is on record | the team gate is `unmet` without an independent review and refuses the author's; who mended a defect may not verify it. Corn's passed so, seven roles of seven. Studio records the context that it is told and cannot prove it; every reviewer was the author's own model; the other steps' reviews were asked for by hand | T-TEAM-GATE, T-TEAM-SELF-PASS, T-MCP-PERSON; `tip6/final-32.log` (6), `step28/qa/gate-final-r5.json`; `TEAM.md` §8 | met with a limit |
| M1 one SDK, free games | the test runner stood in four copies, Playwright was found in four ways | one SDK version for every adopted game; no base class shared by games; a game exports without Studio running, and the same source gives the same pack | all eight adapters stand on one SDK (0.2.3), outside the games; no line of the six games of Step 30 changed. **The same pack is shown for two**: Windup by its own deploy script and the Fun Lab in Studio's build have the hashes of Step 00. Studio's builds of Momonium, Popcorn & Glory, Windup, Bubble Wrap Empire and Snowball Relay have the size of Step 00's packs and another hash; why is known for the reference (`RELEASE.md` §4) and was not looked for in these. The games' own suites keep their runners and their Playwright | `adapters/*/studio.json` (`verified_sdk_sha256`), `git diff 427335f8`; `tip4/release-e2e/check-deployed.json`, `last/*/results.json`, `baseline-data/export.tsv` | met with a limit |
| M2 how a game is found | a game is a folder at the top with a `project.godot` | the same; Studio never puts one there; held by a test | `deploy-web.sh`, `to-docs.mjs` and `kept-dirs.mjs` are as at Step 00; the rules of the discovery are asked of the real repository, and each has a tree that fails it. A game that `game.init` is asked to make is a game, and is found as one | `tests/unit/workspace.test.mjs` (I1 to I19), `step36/f2f51104/workspace.log`, `tip4/release-e2e.log` | met |

In short: what Studio plays by itself is fast, exact and can be played again. What has to be waited for before Corn is released is as long as at the start, and still fails beside other work.

## 3. What Studio can do with each game

| Game | Exact, stepped and at every speed | At its speed, headless | A checkpoint | The picture after a restore | The Web | More |
|---|---|---|---|---|---|---|
| Quadrillion Corn | yes | 1x, 10x, 20x | exact | the run's | the native run's states | PILOT_CORN.md |
| Motorio | yes | 1x, 10x, 20x | exact | the run's | the native run's states | PILOT_MOTORIO.md |
| Momonium | yes | 1x, 5x, 10x (11.5x at most) | exact | not claimed, and said so | the native run's states | ADOPTION.md |
| Fun Lab | yes | 1x, 10x, 20x | none: it keeps nothing; a run is had again from its inputs | — | the native run's states | ADOPTION.md |
| Popcorn & Glory | yes | 1x, 2x (3.3x at most) | exact | not claimed, and said so | the native run's states | ADOPTION.md |
| Windup | yes | 1x, 10x, 20x | exact | the run's | the native run's states | ADOPTION.md |
| Bubble Wrap Empire | yes | 1x, 10x, 20x | exact | the run's | the native run's states | ADOPTION.md |
| Snowball Relay | yes | 1x, 10x, 20x | exact | the run's | the native run's states | ADOPTION.md |

Every one of the eight has a quality gate of its own (`QA_GATES.md` §9a). "Exact" and "at its speed" mean what `ADOPTION.md` §1 says. No game's rendered or Web speed is promised: it is this host's software renderer.

## 4. Supported and not

| | Supported | Not |
|---|---|---|
| Clock | steps, 1x to the speed a game's own frame allows, pause, holds, exact ticks, a deficit that is told | an adapter-stepped mode inside engine physics; `Engine.time_scale`; longer frames |
| Runtimes | native headless, native rendered, Chromium; each also as a phone, emulated (`device`, Step 34) | other browsers; Android and iOS; a real phone |
| State | read, hashed, compared, streamed; checkpoints of seven games, five of them with their own save too | the Fun Lab (it keeps nothing); Momonium's and Popcorn's picture right after a restore, which is said not to be the run's |
| Input | actions, keys, mouse, fingers, drags; recorded and played back tick for tick | a gamepad; a hand on glass |
| Evidence | frames, consecutive frames, video, sound, contact sheets, each with its hash | a judgement of beauty or of fun: that stays a person's |
| Data and settings | the data files of Popcorn & Glory, Windup, Momonium, Corn and the reference, read, changed and undone by a command; every item of the settings screen of every game that has one | a number that stands in a game's code is read and not changed (`ADOPTION.md` §6 says what each game would need) |
| Quality gate | all eight games, the reference, and any game made from the template (Step 36) | each gate names the requirements that it covers nothing of; none runs the Web build in a browser (`build.verify` does that); none looks at movement in drawn frames, and only Motorio's says so |
| Front ends | the CLI, the Web editor and MCP over one registry | `daemon.stop`, `run.clean` and `game.remove` from the editor or MCP; an agent acting as a person |
| Release | a local export, its verification, a plan, a rehearsal of the rollback | deploying: a person does it |

## 5. Security and recovery

An auditor who had built none of it went over the whole on `2153688d` and over the answers twice (`~/Workspace/gamo-studio-review/step32/AUDIT.md`, `RECHECK.md`; the same model as
the author, in a context of its own). No critical finding; five high, eight medium, eight low; in the first recheck one high (what was left of a high one), three medium, five low; in the second two medium, two low. A last look, on `31362151`
(`FINAL.md` beside them): nothing critical, nothing high, three medium, six low.

| | What was wrong | Now |
|---|---|---|
| H1 | a fixture session's knobs could name another home or program: the reference ran in the real user folder | only names that the game reads; the private homes come last (T-KNOB-RESERVED, T-KNOB-SESSION) |
| H2 | an adapter or an SDK that conformance never saw was `verified`, `PASS` | both are recorded and compared (T-DRIFT-ADAPTER, T-DRIFT-LIVE) |
| H3 | a gate on a stale adapter was green without a word | said, and it decides no release (T-QA-STANDS-ON) |
| H4 | a run of one check passed for the gate | `release.verify` wants every required check and names what was left out (T-B26-LEFT-OUT) |
| H5, N1 | a gate weakened on disk, and a bug mended on disk while the gate ran, were "clean" | the adapter's folder counts, and the checkout is asked again after every check (T-QA-STANDS-ON, T-QA-MOVED) |

The auditor looked at the answers twice (on `dee14447` and `feb81f03`) and said of the second that nothing critical and nothing high was open. What was found then, two medium (an
adapter swapped within one check; warnings that never reached an agent) and two low, was answered on `08bbd7f0`. Forty-five answers were taken out
once each: three were missed by their tests, which were sharpened, and all forty-five are noticed (`step32/mutations.log`).

**The last look** went over what nobody had seen till then: those four answers, what the whole run before the last found (below) and the last points of Step 36. All are right, and no real fault was excused by asking for less. Four parts of the answers
were held by no test: they are now, and each was taken out once and its test seen to fail (`step32/mutations-final.log`; T-QA-FIRST-LOOK, T-QA-WATCHED, T-QA-EACH-WRONG, T-SNAP-PROVE-WARNS, T-SNAP-OLD-WORDS). The other findings were about these documents and
about runs that were missing. What was written in answer to that look is the author's, and nobody has looked at it since.

**The whole run before the last found six more** (the last, on `2fb96324`, found nothing new), all in Studio and none in a game: every row of a recording showed how a dictionary of the game had ended and not how it was in that tick
(Popcorn's matrix called a resumed run "not equal" while every state hash agreed; T-VALUES-THEN); that matrix did not declare four things that its checkpoint holds
(T-TS-WHOLE); Windup's planted fault did not move what it was said to move, and went by; three tests asked for something that was no longer so; two matrices asked for more than their game can do:
Popcorn for 4x, and the Fun Lab for 20x while every tick is recorded, both with every cell equal; Momonium's asked at first for its whole state in a tick in which it cannot
be read (`ADOPTION.md` §3); and Corn's acceptance wanted two checkpoints equal in every leaf, three of which can hold wall time since Step 35 (every tick's hash was equal). The state hash of every tick,
which decides equality, was right throughout.

- **Momonium at 10x with every tick recorded** was called more than it can do as well, after a run at load 5 to 6.5 (6.25x). On a quiet machine it does it: 9.986x (load 1.1, `tip6/momonium.matrix.json`, "met (not advertised)"). The matrix does not advertise it, and says why in the words
  of that time; what is promised is 10x unrecorded.
- **What Corn's comparison leaves out** is three leaves of the picture, none of them in the state's hash. `game.picture.ages` holds five values of wall time: when she last touched the screen, when the question about the reset opened, until when the notice stands, which cards flash
  and which tools flash. The other two are the notice's text and the HUD's redraw key. **The first two of the five can decide a press** (a mouse is dropped for 750 ms after a touch; the reset takes no press for 450 ms). In the run that failed only the notice's age differed. A
  difference in another would pass that comparison unseen; such a press itself is counted, and fails the verdict (the adapter's `wall_guarded_input`; `corn-clock-28` shows it for the mouse after a touch).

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
5. **Defects of the games, told and not mended**: a new game of Corn's made by its reset keeps 17 variables of the old one, and the "full basket" signal can stay silent for as long as the old game lasted (PILOT_CORN §9.5); Motorio's walking hint shows arrow keys to a thumb; the cost of Popcorn's and
   Momonium's frames, which bounds their speed.
6. **Studio's CI has never run on GitHub.** The workflow is there (`.github/workflows/gamo-studio.yml`: on pull requests that touch `gamo-studio/`, and by hand), and 0 runs of it are on record. Everything said here was run on this one machine; the last run of `tools/ci/ci.sh` on
   record is of Step 26. Starting it is an action outside, and the owner's.
7. **Small**: `run.clean` does not reach `qa-builds/` and `removed-games/`, which only grow (L8); no drag and drop in the editor's World view.

## 7. Keeping it

- **Versions.** Three numbers that move apart. *Registry* (`registry_version`, 0.2.1): a command's input or answer that breaks a caller moves the minor while it is 0.x, and the major from 1.0 on; a caller that pins another is refused. It moved for the first time in Step 32 (0.2.0); 0.2.1 is Step 36's, which adds and refuses nothing that worked. *SDK* (`SDK_VERSION`, 0.2.3, with every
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
