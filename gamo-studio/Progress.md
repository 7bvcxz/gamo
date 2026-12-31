# GAMO Studio — Progress

One entry per step: what was done, how it was verified, what is next. Newest first.
Order, dependencies and gates: `architecture/ROADMAP.md`.

## Step 37 — a fast lane for every step, and a count of what waits for the checkpoint (#307) — 2026-12-31, **open**

- **One rule**, the owner's: how much is verified when stands in the root `AGENTS.md` ("검증의 박자") and nowhere else. A step is checked near what it changed, within two minutes; everything runs at a
  batch checkpoint after 15 to 20 steps; nothing is published without a green one. The shared QA pages, the Studio's documents and Corn 3D's test list point there now. No check was taken away.
- **The lane** (`tools/lane/lane.py`; how to use it: `tools/lane/README.md`) chooses by what changed, runs on a read-only copy of one exact tree, and calls nothing passed that ran out of time, could not run or
  wrote an engine's error. What it did not run is in the step's record with a reason, and the next checkpoint owes it. At 18 steps a checkpoint is due; at 20, or after a red one, the next step is refused.
- **Every adopted game** has its checks in `adapters/<game>/qa/lane.json` (nine), and the template writes one (1.1.0). A game without one gets the import, a start and the tests that name what changed. No line of any game was changed.
- **The team** has a twentieth role, the documentation writer. A reviewer's packet names a command that takes a copy of the commit; it named a worktree before. `tools/steps/took.py` tells the helpers' time and the lane's own parts beside the
  session's table, and adds neither to it.
- **On record** (`tools/lane/records/quadrillion-corn-3d/`, as committed in `a8590167`): the lanes of Corn 3D's Steps 45 to 50, run by their developer after the fact, all six on `b52fd875` with each step's own commits named. All six passed, in
  44, 114, 103, 109, 113 and 92 s of 120, with 9 to 24 checks run and 35 to 45 put off. All six began from an import kept from before, so none of them measures a new one. Two runs before them did not pass and are told in the records: Step 45's was
  asked for a browser test that is none (`web:page`), Step 47's ran out of time at 114 s with six checks unfinished or not begun.
- **Not on record**: a lane of any other game, a batch checkpoint, a comparison with what a step cost before (#272, #277). Nothing is claimed of them here.
- **Independent QA** (another agent, on `a8590167`, in a clone of its own; 2026-12-31): **the lane could call a broken build passed, and so could the checkpoint.** Of the 19 rows of its report 4 failed, 2 were in doubt (a killed lane left processes; a damaged build was never made anew) and 3 were not run. A shot that cost no corn passed,
  corn on the ground that was never drawn passed, a deleted picture passed with a used import; a checkpoint could be of a folder that somebody wrote in, `--resume` could take a pass from before a failure, and a step verified while a checkpoint ran was lost.
  Repaired by the developer, each with a case in `lane.py --check` or a check of the game: the names in the whole function that a change stands in choose tests, and a slow check no longer pushes out what runs beside it (that second cause was found only when the
  repaired lane still missed the shot); nothing imported is kept of a file that is gone; `drawn()` in Corn 3D's plays counts the points of a thing in the picture; a test that was taken away, a key of the manifest that nobody reads and a revision without the
  step's commit are `blocked`; what a stopped lane began ends with it. The four defects of the report that had passed were tried again and fail now, each in a check that is about it. **The reviewer has not seen the repairs**, and did not run: a hand-over
  in this repository, a part of a real game's checkpoint, the Studio's own suite. (The developer ran that suite afterwards: 435 of 436 unit tests passed. The one that did not, T-CLI-DOCS, was older than this step: Corn 3D's commands had never been written into `architecture/COMMANDS.md`. They are now.)
- **What the repair showed at once**: all of Corn 3D's headless tests, run for once, had three red ones since Step 51 (`test_workers`, `test_edges`, `test_pacing`): the tests did not know the second robot. Step 51 had been committed with its own checks only; its lane had not been run yet.
- **Open**: the browser tests of Corn, Momonium, the Fun Lab and Popcorn Glory open the build in `docs/`. Their checkpoint runs them only when that build is not older than the game, and is `blocked` otherwise: deploy, commit without pushing, run it.
  Snowball Relay's and Bubble Wrap Empire's browser scripts judge nothing, so no checkpoint has them. The deploy scripts do not read the records: that a release follows a green checkpoint is a rule, not a lock.
- **Next**: Corn 3D's steps go on in the lane. Its first checkpoint is planned at Step 62 (#295).

## Step 36 — data, settings and a gate for every game (#233) — 2026-12-26

- **Numbers.** Popcorn & Glory, Windup and Momonium: every value of their data files is read, planned, changed and undone by `content.*`, and by the editor. A schema leaves to the file what it
  does not say (`x-by-data`), a hand-made layout keeps every byte but the changed one's, and the game's own loader is asked about the proposed bytes before anything is written.
  The numbers that stand in code are read, in all eight games (`content.code`: constants and static variables, by the engine, in 0.2 s); to change one is to change the game, and `ADOPTION.md` §6
  says what each would need. No line of any game was changed.
- **Settings.** One command a game, `settings`: it says what every item of the screen is and sets any of them by name, through the control that a finger moves.
- **Gates.** Seven games have one: their own tests, conformance, the first minutes, four speeds, a checkpoint, the data, the export. Each names what it leaves out and what it covers nothing of.
- **Found on the way**: Popcorn's matrix failed for its own list since the random hand's answers (four things that its checkpoint holds belonged to no dimension); a game's script never had
  more than ten minutes, whatever its check said; a slow clock on a busy host was called "diverged"; a command whose adapter died was "done"; an export was said to hold no test and nobody looked.
- **Found by the last run itself**, after the reviews: three gates were refused (Momonium, Bubble Wrap Empire, Snowball Relay). A gate's save, speed and sound checks sent every held key and finger of a scenario as a tap since
  Step 21, and refused a drag; `scenario.run` had been mended in Step 29, this second copy of the same rule had not. **Four more checks had passed on a play that was not the scenario**: the save checks of Motorio, Windup and
  Popcorn & Glory, and Motorio's frame times (its first checkpoint stood on the title screen). There is one rule now (`batchInputs`), and all of them pass on the plays as they are written.
  Two acceptance scripts of this step failed by their own premise (a walk that met no corn in one half; a number looked for in the wrong script) and were mended.
- **A third review**, of those last changes alone (`step36-r5/LASTFIX.md`): they may be pushed; four minor findings and six trivial. Answered: three save checks named moments that their ticks did not have (two more were doubtful), so a check can say
  what the state holds there (`moments`) and fails without it, and the ticks stand where the moments are; a check whose inputs are refused stops its session (after four, no check could start); the new test compares every
  input's kind, place and order with the same inputs sent by hand. Six answers taken out one by one, six noticed; the reviewer took out nine, nine noticed, and found one more title of that kind (Corn's basket was empty
  at 3,300; it is full at 4,180) and four trivial points, answered and not looked at again. Left as they are: a stored baseline does not name its scenario; a very long list of drags may pass the runner's line limit.
- **Independent review** (a fresh context, `~/Workspace/gamo-studio-review/step36/REVIEW.md`): one critical (a removal could not be undone), six major (three older tests red, two gates silent about
  what they left out, "every number is read" was not true, Motorio's least size refused, tests not looked for in a pack), seventeen minor. RECHECK: all closed but for five that the answers had brought, two of them major by the reviewer's
  rule (a renamed folder of numbers broke conformance and every data command, N1; `COMMANDS.md` was not made again, N2; a unit test was red for each) and three minor. Answered with tests; the last look of #228 went over the two major ones, and both are closed. Forty-five answers taken out one by one, forty-five noticed.
- **The 24 findings of Step 28's fifth round** (D28 to D51, #224) are answered here, SDK 0.2.3. An event of a recording carries Studio's tick beside the game's own clock, and frame sets, cuts, divergences, scenarios and the
  editor's timeline go by it. A second reviewer looked at those answers three times (`step36-r5/REVIEW.md`, `RECHECK.md`): one major (`talent respec`, a command's own example, was refused for an unknown name), then nothing above
  minor, then three trivial points. The last three were answered with tests and not looked at again. Found with them, older than all of this: the SDK's event ring named its oldest event otherwise than the runner reads it, so six games
  said `lost: 0` whatever had rotated out; every adapter's live conformance asks for it now.
- **Verified**, with the commit and the load of each run beside it (`~/Workspace/gamo-studio-artifacts/step36/`; the last code commit is `83862b6b`):
  - On `83862b6b`: unit 431/431; `qa21` 9/9, `review30` 48/48, `team20` 6/6, `adopt30` 13/13, `present10` 6/6, `observe11` 16/16, `timescale19` 2/2, `evidence14` 10/10; the editor's modules in a browser 66/66; Corn's earned route
    18/18 and its later speeds 13/13 (10x 9.99, 20x 19.98, equal at every tick). The other integration files (27 more) and `editor-e2e` (44/44) ran on `f2f51104`, `corn-clock-28` (46/46) on `a0ac7c68`; what lies between touches the gate's checks and two scripts.
  - The gates of the seven games: 35 checks of 35, in two runs. The first, beside a browser gate of ours (load 15), had 32: the Fun Lab's 20x cell was equal at every tick and reached 9.96x, under half of what was asked, and a gate calls that failed below one
    load for each core. Alone (load 3.4) its gate passed whole, 5 of 5. Motorio's gate: 41 checks of 41 (load 1.2 to 4.7). Before that it had been started once without a gateway, by our own script, and said so: blocked, not passed.
  - `present10` had failed twice on `f2f51104` at load 12 to 13 (416 and 454 ticks a second drawn, 600 asked). On a quiet machine the main branch and this step were run three times each, in turn: six of six pass, so it was the machine.

## Step 30 closed — the last matrices on a quiet machine (#226) — 2026-12-26

- The matrices of Motorio (13 cells), Bubble Wrap Empire (11) and Momonium (11) passed whole on `81f7d467`, one after the other, between 20:20 and 21:16 UTC on 2026-12-25, at a load of 1 to 3 before each: every state equal at
  every tick, every claimed speed held, both planted faults of each caught, release-eligible. No code of Studio's or of a game's lay between that commit and `20d54943`. Reports: `~/Workspace/gamo-studio-artifacts/tip6/`
  (SHA-256 `9cb5f639b911a14b…`, `4d192ba9c6bfae63…`, `062f9afb9d9a27c5…`), beside the runs that a busy machine had failed.
- They had waited a day for a load under 4: a waiter tried each three times and ran none while another session's renders went on. Nothing in the matrices was changed for it.

## Step 28, round 5 — Corn's independent QA passes (#224) — 2026-12-25, **closed**

- The team gate says `pass`: seven roles of seven on `241ba4b3`, each in a context of its own, no finding above minor. Four rounds had ended in `fail`; the owner allowed this one more
  ("응 모두 허용해줘.", 2026-12-25). What the fourth had found (D22 to D27, one of them major: after a load that raised the game's clock no playback was equal) is mended, and seen to be so by its own reversal.
- **Run by the reviewers on that commit**: Studio's unit suite 416/416 and integration 328 of 332; Corn's tests 37/37; corn-clock-28 46/46, corn-ab-1x 19/19, corn-pilot-e2e 43/43, corn-picture-35 65/65; 9.98x and 19.95x, and
  9 of 9 playbacks equal (three each at 10x, 20x and max, 12,000 ticks a time). The four: three are the host's (load 8 to 46; a rerun or round 4's build shows it), one was the reviewer's own folder.
- **Corn's two browser gates did not pass whole on this host** (load 13 to 38): Foundation 11 of 13 suites, Playability 14 of 20. The game they ran is byte for byte the one of round 4, so nothing here changed it. Most read
  a save before the browser had stored it, and pass when they wait; a frame-time budget and the cost of the debug telemetry want a quiet machine; the walk on a slow phone screen was not settled. They are run again for Corn 0.1.14 (#188, #192, #193).
- **24 findings (D28 to D51), 9 minor and 15 trivial.** They are answered in Step 36 (#233).
- Evidence: `~/Workspace/gamo-studio-artifacts/step28/qa/` (a review and its record for each role in `<role>/r5/`; `gate-final-r5.json`).

## Step 32 — the final audit (#228) — 2026-12-25, **closed** 2026-12-26

- **Closed on the last whole runs, on `2fb96324` on a quiet machine** (2026-12-26 08:09 to 11:07 UTC, load 0.6 to 2.4 at each start, one run at a time; `~/Workspace/gamo-studio-artifacts/tip8/`): from nothing to a verified build **15 of 15**
  (`tools/acceptance/final-32.mjs`, 81 commands, 315 s); **the eight whole matrices on SDK 0.2.3 all pass**, every cell equal at every tick, both planted faults of each caught, each release-eligible; unit 436/436; the static conformance of the sandbox and the eight adapters (no adapter stale).
  Five speeds fall short and none is advertised: Corn 20x on the Web 1.84x, Motorio drawn 20x 17.72x, Bubble Wrap Empire drawn 20x 16.78x, the Fun Lab 20x with every tick recorded 18.76x, Popcorn 4x 3.29x.
- **The last look** (`~/Workspace/gamo-studio-review/step32/FINAL.md`): no critical or high finding open; its four conditions are met: this run on the new `main`, the comparison with the start (FINAL_AUDIT §2.3: of ROADMAP §5's eleven goals three met, eight met with a limit),
  the untrue sentences of the documents corrected, and the eight whole matrices on SDK 0.2.3. Five tests hold what the last answers had left unheld; six removals, six noticed. What was written in answer to that look was not looked at again.
- **Told and not hidden**: `corn-ab-1x` did not run on Step 36's commits, and Corn's adapter self-test was stale since Step 36's first commit (`f2f51104`; on `main` from the push of `31362151`) until `0a4ff14b` (mended there, 19/19). CI has never run on GitHub. No phone and no person was part of any run.
- **Left to the owner** (FINAL_AUDIT §6, `doc/16-final-report.md`): the numbers that stand in code, Motorio 1.0.47's publication, Motorio's debug keys on the public page and `?dev=1` of three games, who approves a game's change that Studio needs, starting CI on GitHub. Not done: a real phone, another browser, an Android export, a person's play.

- **#228 stayed open** for Step 28's team gate (#224), which said `fail`. It passes since 2026-12-25 (the entry above).
- What was asked and what proves it: `architecture/TRACEABILITY.md`, generated and held by T-TRACE. What was measured on one commit, what was found and what is left:
  `architecture/FINAL_AUDIT.md`; for the owner, in Korean: `doc/16-final-report.md`.
- **From nothing to a verified build** in one run from the command line: `tools/acceptance/final-32.mjs`. The editor and MCP have acceptances of their own (`editor-e2e`, `editor-modules-e2e`, `mcp-e2e`).
- **A command line call takes 0.4 s, not 1.0 s** (it compiles its own schema and no longer loads the browser library).
- **The audit** (a fresh context, `~/Workspace/gamo-studio-review/step32/`): no critical finding, five high, eight medium, eight low; then two rechecks. The high ones had one shape: the
  word "verified" covered more than had been looked at (a changed adapter or SDK, a gate of one check, a gate weakened on disk or mended while it ran), and a fixture could name the player's real
  folder. All closed; the last four answers (two medium, two low) were looked at by the last look (above). Registry 0.2.0. Forty-five answers taken out one by one, forty-five noticed.
- **The whole run before the last** found six more in Studio, none in a game: a recording's rows showed how a dictionary had ended and not how it was in their tick (Popcorn's matrix, T-VALUES-THEN), four
  undeclared parts of Popcorn's checkpoint (T-TS-WHOLE), a planted fault of Windup's that moved nothing it was said to move, three tests with a stale premise, and three matrices that asked for what
  their game cannot do: Popcorn for 4x, the Fun Lab for 20x with every tick recorded, and Momonium for its whole state in a tick in which the money swells. They ask for what fits now; the claims that do not hold stand as limitations.
  (Momonium's 10x with every tick recorded was taken back too, after a run at load 5 to 6.5. That was wrong: on a quiet machine it does 9.986x.)
  And Corn's own acceptance wanted two checkpoints equal in every leaf, three of which can hold wall time since Step 35: five times and ages (her last touch, the opening of the reset's question, the notice, the flashes of cards and of tools),
  the notice's text and the HUD's redraw key. The first two of the five can decide a press.
- **Verified at that time** (2026-12-25; the closing runs above came after): FINAL_AUDIT §2, which says of every run which commit it is of. Unit 416/416; integration 326 of 331 on `08bbd7f0`, the five passed after the mends; from nothing to a verified build
  14 of 15 (`tools/acceptance/final-32.mjs` asked Popcorn & Glory for speeds that it does not have; asked rightly it passes on `a8218a24`) on `81f7d467`, the last commit with code in it at the time (Step 36 changed code after it). Not passed whole beside other work: the matrices of Momonium, Motorio and Bubble Wrap Empire (every cell equal, every planted fault caught, too slow at load 8 to 14); they passed whole on a quiet machine afterwards (`tip6/`, and again in `tip8/`).
- New issue: #233 (Step 36), data, settings and a quality gate by command for the remaining games.

## Step 35 — Corn's picture after a restore (#232) — 2026-12-25

- A restored Corn was the right game under the wrong picture: 223,187 of 230,400 pixels at the restored tick. Its checkpoint now carries what the frame code had set
  (`game.picture`, compared with nothing), and the restore answers `picture: true`. Not a line of the game was changed.
- Fourteen situations, each compared with the run that went on at the restored tick, one and two ticks and five seconds later: no pixel clearly another (PILOT_CORN §10, which also names what
  is left). `picture: true` is said only after what is back was read again and compared; a picture that is lost never costs the state, and is told with why.
- A checkpoint can be taken with a panel open; which one it is is part of the state now.
- **Independent review** (a fresh context, `~/Workspace/gamo-studio-review/step35/`): REVIEW (4 major, 8 minor: a broken picture called true, a HUD variable that stopped every checkpoint, a test left failing, the basket's count),
  RECHECK (all four closed; two new, both a true picture called false: a session older than a hundred seconds, ears in a field she had left). Answered with tests; those two were not looked at again.
- **A defect of the game, found by the comparison and left to it**: of the two ears of a golden plant one is not drawn until the area is loaded again (PILOT_CORN §10).
- **Verified**: `corn-picture-35` 65/65 and `corn-pilot-e2e` 43/43 on `08bbd7f0`; on `2cafa97f` Corn's matrix whole (13 cells equal, two planted faults caught, 20x at 19.996x), the 1x
  comparison with the plain game 19/19, and `corn35` 4/4. The step's own commit is `ae5e6d89`.

## Step 34 — a session that is a phone (#231) — 2026-12-25

- `session.start` takes a `device`: in the browser a phone emulated by Chromium (touch, a phone's screen, scale and user agent), natively an engine that is told
  before the game starts that it has a touch screen. It is part of what a session, a recording and a checkpoint say they are; one that names none is what it was.
- Two fingers at once are sent by tick: Motorio is played from its title to the fire with the stick and the buttons alone, stepped and at speed, with one result.
- The rule that drops a mouse within 750 ms of a touch was met for the first time: it is counted, and the verdict fails, because the wall clock decided it.
- **Not a phone.** Everything here is emulated. No hand on glass was tried, and the documents say so.
- **Independent review** (a fresh context, `~/Workspace/gamo-studio-review/step34/`): REVIEW (3 major, 8 minor), the two in the code: the start of a recording made on a phone called itself a desktop's; a scenario's device was dropped
  without a word. RECHECK: both closed, one new minor finding (a hand blamed for an order that the runner had changed), answered with a test and not looked at again. The third was the Web's proof, below.
  Eighteen parts taken out one by one, eighteen noticed.
- **Verified**: `touch-34` 11/11 on `a3f8c9ef` (a local commit of the joined tree, not on `main`) (`step34/touch-34/`, with a picture of the phone): the opening ends in one state on a native touch device and on the emulated phone. Asked for 20x the Web
  stays exact and runs at 0.2x beside other work: no speed is promised there. Again 11/11 on `08bbd7f0`; `touch34` 7/7 on `2cafa97f`. The step's own commit is `babd7b12`.
- Seen on the way, the game's own: Motorio's hint for walking shows the arrow keys to a thumb.

## Step 33 — the defects of Motorio found while piloting it (#230) — 2026-12-25

- **Nine defects, each gone from the game** (1.0.47; not deployed, that is the owner's): a load out of the hut left the hut's keys on; a story switch, the
  shelter's age and the build direction of one run reached the next; a save forgot what she carried and where the generators of chance stood, so a loaded
  run drew other numbers; thirty-one files opened at every redraw of the settings; a click on the guide moved a slider; one scene without ids, so that
  no two builds were the same; an idle frame that did its work twice; tests that ended with a sound playing.
- Every defect a player can meet has a test that fails on the old code. The idle frame's test compares answers, which were right before too, and the
  sounds are held by every test's own exit: both said, not hidden.
- Old saves (schemas 11, 12, 13) load to the same run. The schema stays 13: the new fields are read when they are there.
- **Independent review** (a fresh context, `~/Workspace/gamo-studio-review/step33/REVIEW.md`): all nine gone; one major found beside them (a save written in the hut brought
  the whole crew back idle) and six minor, answered with tests; the answers were not looked at again by the reviewer.
- The debug keys that a player of the public page can press are the owner's to decide: decision 33 on the decisions page.
- **Verified**: the game's own tests 169/169 without a `SCRIPT ERROR` and `motorio-29` 30/30 (`~/Workspace/gamo-studio-artifacts/step33/`), before the steps were joined; no file of the game has changed since
  (`e6e59ad9`). On `2cafa97f`: the whole first day at 20x (118,780 ticks, median 19.98x), and `motorio29` 4/4.

## Step 31 — a new game from nothing, and back out (#227) — 2026-12-25

- **`game.init`** writes a small game that is whole: rules without a screen, a save that says what it keeps, its own test, an adapter, a route, a matrix and a quality gate; or it writes
  nothing. `game.scaffold` begins an adapter for a game that exists and says what is open, `game.doctor` names what is missing and what is broken, `game.register` plans the site's
  five places, `game.remove` takes a throwaway away whole and refuses what others have. The page to begin with: `doc/15-new-game.md`.
- **Two questions every adapter answers now.** What a game keeps outside its scene (an autoload, a static variable, a resource that changes) is in no checkpoint, so each is answered for by name
  (`persistence.outside`, T-ADP-OUTSIDE); and two sessions that are given nothing have to be the same game, or a recording cannot be played back. All eight adopted games answer both.
- **Independent review** (a fresh context, `~/Workspace/gamo-studio-review/step31/`): REVIEW (3 critical, 6 major, 16 minor), RECHECK (R1–R4, r1–r8), RECHECK2 (nothing open as reported; three new, two of them
  made by the answers: a player's points lost when their variable became a fraction, a game that would not start where the browser refuses to store, a used thing that came back). All answered with tests;
  the last three were not looked at again. 48 parts taken out one by one, 48 noticed.
- **Verified**: `new-game-31` 33/33 on `a3f8c9ef` (a local commit of the joined tree, not on `main`) (`step31/new-game-31/`): from an empty directory by data, by an adapter's code, from the command line and in the
  editor; exact at 1x, 10x and 20x; recorded, judged, exported twice the same; played in a browser, with a closed tab and with storage refused; taken away without a trace.

## Step 30 — the remaining games, one after another (#226) — 2026-12-24

- **Every folder with a project is on a list made from the repository** (`workspace.inventory`), with its state, what Studio can do with it and what was measured:
  `architecture/ADOPTION.md`. Six games were adopted: Bubble Wrap Empire, Snowball Relay, Windup, Popcorn & Glory, Momonium and its Fun Lab. Gunslinger, Looproom
  and Nowhere are dormant prototypes; they are not adopted, with the reason and what was measured of them. **No line of any of these games was changed**, nothing was deployed.
- **SDK 0.2.2**: `carry.gd` (a checkpoint of a scene that keeps no save, and what of a screen has to be back after one), a tick that ends after the frame's deferred calls
  (`tick_phase: "deferred"`), a finger that moves, games that keep nothing, a session in the window it names. Adapters written before run unchanged.
- **What each can do** (ADOPTION §1, §3): all six exact at every speed asked for on their routes. At their speed: four of them 20x, Momonium 10x, Popcorn 2x; the last
  two pay for their own frame's work, which is theirs to change. Five have checkpoints that are exact; the Lab keeps nothing and says so.
- **Independent review** (a fresh context, `~/Workspace/gamo-studio-review/step30/REVIEW.md`): "not met yet". One critical (after a Momo's first stroll Momonium's checkpoints
  were saved without a word and none could be restored), four major, ten minor. All answered; each answer was taken out once and the test named for it seen to fail
  (34 of 34, `step30/mutations.log`).
- **A random hand** (`tools/acceptance/random-hand.mjs`), written because of that review, then found six more: a restart asked for once at 20x made every later checkpoint
  of Popcorn impossible (its two rules of wall time are counted in ticks now); two panels opened by two fingers; a finger pressed again on a panel that had opened under it; a
  second finger that became the mouse; a button that forgot it was held; a restore that failed after it had been applied and was reported as "refused before anything changed".
  On this tree: 186 runs played on after a restore were equal, none was not, and six checkpoints were refused with the reason.
- **Verified** on clean commits (`~/Workspace/gamo-studio-artifacts/`, loads in each `loads.txt`): the six adoptions 89/89 on `2153688d` (`last/`); on `2cafa97f` the speed of each at a low load (2 to 7), `adopt30` 13/13
  and `review30` 48/48 (`tip4/`). The matrices, with the commit each is of: ADOPTION §3. The step's own commit is `28edcc41`.
- Next: Step 31 (#227), the new game template.

## Step 29 — Motorio, the second pilot (#225) — 2026-12-23

- Motorio was chosen because it is not Corn: no integer tick, rules in `Main._process(delta)`, everything painted in `_draw`, a world seeded by
  the machine's entropy, a save that is not a snapshot. What it took and what was measured: `architecture/PILOT_MOTORIO.md`.
- **One thing of the architecture did not fit**: the runner's tick ended between the two callbacks, in the middle of a tick of such a game. An
  adapter now says where its tick ends (`tick_phase`, SDK 0.2.1; CLOCK_CONTRACT §6). Corn and the reference run as before.
- Also new: a canvas gate (nobody pays for pictures nobody sees), a generator pinned to the tick, checkpoints that carry the picture or say
  that they do not, a game's own test scripts judged when they end themselves (one that failed after its frame limit passed a gate before).
- **The game**: 1.0.46, three loops of its scan made faster with the same answers; fourteen of its tests end without a leaking sound. Not one line
  is there for Studio. Nothing was deployed. Defects found in the game while reading it are an issue of their own (PILOT_MOTORIO §7).
- **Verified** on the clean commit `226a9ffc` (integration, the game's tests and the pictures on `14a11404`, one function of the lab earlier;
  `~/Workspace/gamo-studio-artifacts/step29/final/`, loads in `loads.txt`):
  - the matrix: 17,302 ticks of a natural route equal at every tick, event and variable, stepped, at 1x, 10x, 20x and max, through speed changes, a pause,
    lag, save and resume, rendered too; both planted faults caught; 10x at 10.0x, 20x at 19.4x;
  - `motorio-29` 38/38 (two of them speeds, measured again on a quiet machine: the crowd 19.8x at 20x, the first day 20.0x); the quality gate 37/37, release-eligible; the game's own tests 164/164;
  - Studio: unit 361/361, integration 254/254; Corn unchanged: `corn-clock-28` 44/44, `corn-ab-1x` 19/19, `corn-pilot-e2e` 43/43, `corn-speed-28` 51/51, its own tests 37/37;
  - the player's real Motorio folder unchanged, hashed before and after every run.
- **Speeds are a promise about a quiet machine.** Beside another session's renders (load 26–45) 20x ran at 9.7x, with the same states. Both the failed
  and the repeated runs are kept.
- **Independent review** (a fresh context, `~/Workspace/gamo-studio-review/step29/`): REVIEW (F1–F15), RECHECK (13 closed, N1–N9 new), RECHECK2 (N1–N9 closed;
  P1–P5, none of them major). P1 (a test that dies of a script error was "blocked" after ten minutes; it is "failed", with the error, after five
  seconds), P2 (a video, a contact sheet and `capture.ticks` say when the picture is not the run's), P4 (a dusk scene) and P5 are answered here; P3
  (conformance passes a manifest the gateway refuses) is answered by Step 30's T-ADP-COMMANDS.
- After those answers: unit 361/361; the six integration files they touch 60/64 beside other browsers at a load of 24 to 34, and the four again on a
  quiet machine 4/4 (`step29/final/last/`). The reference's T-TS-MATRIX, too, failed once at a load of 54 (18.97x) and passed when repeated.
- **New issues**: #230 (Step 33, Motorio's own defects), #231 (Step 34, touch sessions), #232 (Step 35, Corn's picture after a restore)
- Next: Step 30 (#226), the remaining games.

## Step 28 part 3 — the part-2 review's corrections; Corn's earned progression and the aggregate endgame (#224) — 2026-12-16

- Part 3 of Step 28, on branch `s28p3` from main `4e046164`. **Not done: the independent QA** (Step 20's team gate), which Step 20
  (#216, closed 2026-12-16) now allows; #224 stays open for it. The game is not changed: Corn stays 0.1.13 (`6112cc23`).
- **The part-2 review's corrections** (`~/Workspace/gamo-studio-review/step28p2/REVIEW.md`, P1–P11; PILOT_CORN.md §9.11;
  each code fix's test run on the old code: `~/Workspace/gamo-studio-artifacts/step28/part3/mutations.txt`):
  - P1: an earned progression — keys and the game's own card handlers, earned money only — from a fresh game through farm_1
    cleared to farm_2 and a Frontier crew (67,925 ticks), at step, 1x, 10x and 20x; and an aggregate endgame continued from
    it at 20x to the world's completion (515,598 ticks, 4.8 game hours): `tools/route_gen.gd` `earned`, `corn-earned-28`
    (PILOT_CORN §9.10). The fixture segment is no longer called earned; "built all of them" corrected.
  - P2: the stepped walking frames are taken inside a key hold and must show the player moving.
  - P3: the reset defect reported in full (17 variables `Sim.adopt` keeps; the full-basket signal silenced up to the old
    game's length; the Shockwave and Finale timing); not fixed — the owner's call.
  - P4: the lint refuses the internal physics step, a navigation agent and the seam switch named in a string; its limits are
    stated (CLOCK_CONTRACT §6).
  - P5: `speed_verified` per runtime (`speeds_by_runtime`); D's sustained line gates; A ties the manifest to the release.
  - P6: citations name main's commits (`part3/commit-map.txt`). P7: seam purposes. P8: the checkpoint's skip list pinned.
  - P9: a declared re-base must reach the clock its fixture states. P10, P11: stated.
- **Verified** (the final runs, committed and clean, in a detached worktree, one suite at a time, scratch XDG folders;
  `~/Workspace/gamo-studio-artifacts/step28/part3/final/`, loads in `loads.txt`; load 7–24, swap full, other sessions' runs
  alongside; code `db7d58cc`, `613a27d7` for the matrix text and a unit test, `70ed697a` for E's frame count):
  - `corn-earned-28` 17/17: G — the earned part (67,925 ticks, 107 cards, 9,225 holds) at step, 1x (1.000x), 10x (9.994x) and
    20x (19.52x): every card done, `replay.compare` equal over 67,925 ticks and 15,442 events, the whole end checkpoint equal,
    the generator's hashes matched, 0 dropped/hidden/mismatched; H — the endgame at 20x to `world_complete` (447,718 more ticks,
    4.15 game hours; 19.98x while running, 14.0x over the wall with its stops; 53 % of a core; 468 MB flat; 0 dropped, hidden or
    mismatched; every farm cleared, 8 crews at fleet 13, $573 billion);
  - `corn-speed-28` 51/51 on `70ed697a` (the host quiet, load 1–8): the matrix passes and is release-eligible (h-10x 9.998x, h-20x 19.997x), the manifest's verified speeds match its release decision, D sustained 10.00x and 20.00x in the heavy state (now gating), E's walking frames move at every step;
  - `corn-clock-28` 29/29 (with the P9 checks), `corn-ab-1x` 19/19 (Step 27's hashes), `corn-pilot-e2e` 43/43;
  - Studio unit 333/333; the reference integration tests the runner touches 40/40; Corn's own `tests/run.sh` 37/37;
  - the player's real Corn folders unchanged.
- Next: Step 28's independent QA through Step 20's team gate (#216 closed); then Step 29 (Motorio).

## Step 26 follow-up — a Chromium that does not start is no browser check (found in Step 20's on-main run) — 2026-12-16

- Found: the unit suite on the combined tree sat 3 h after its last passing line. The run redirected `XDG_CACHE_HOME`
  (the rule for every Godot start), so Playwright looked for its browsers there and could not launch. `browserCheck`
  launched outside its `try`: the failure was thrown past the served folder's server, `release.check-deployed` answered
  E_INTERNAL, and the test files with an open server never exited.
- Fixed (`203089c8`, `a5eb9173`): a launch that fails returns `unsupported` ("Chromium for Studio did not start: …") and
  closes the server; `browserGate` fails the release naming it. T-B26-BROWSER-NOLAUNCH fails with the guard removed
  ("browserCheck threw instead: browserType.launch: Failed to launch chromium…"); T-B26-DEPLOYED now checks that its
  failing browser gate ran the page. Root AGENTS.md: give `PLAYWRIGHT_BROWSERS_PATH` when redirecting the XDG folders.
- Also: eight orphaned processes from earlier Studio test runs (a `godot` at 408 % CPU for 24 h, daemons from 17–20 h
  ago, a two-day-old test child) were found while diagnosing and stopped; they had been inflating every load figure.


## Step 28 part 2 — Corn at 1x, 10x and 20x; the part-1 review's corrections (#224) — 2026-12-16

- Part 2 of Step 28, on branch `s28p2` from `d6f2edc2`. **Not done: the independent QA** (Step 20's team gate): Step 20
  (#216) is open, so #224 stays open for it. The game is not changed: Corn stays 0.1.13 (`6112cc23`).
- **The part-1 review's corrections** (`~/Workspace/gamo-studio-review/step28p1/REVIEW.md`; each test run on the reverted
  fix: `~/Workspace/gamo-studio-artifacts/step28/part2/mutations.txt`):
  - F1: the engine-fixed-step lint refuses a project rate other than R without a declared clock seam, and with one every
    physics-step dependency (the review's plants and more: T-EFS-PHYSRATE-PLANTS; the old lint accepted seven of them).
  - F2, F5, F6, F7: mode changes mid-session are exact (corn-clock-28 section 5); leaving realtime re-bases the
    tick↔clock relation and sets realtime mismatches apart; `load_save` and `reset` declare re-bases (CLOCK §11); the
    runtime reports the declared presentation tolerance.
  - F3: T-CORN-SEAM-INERT fails when the game switches its seam on. F4: the sink against the game's own telemetry log,
    71 events (corn-ab-1x). F9: `adapter.conform` records the game's last commit; re-run, it records `6112cc23` (main).
- **Part 2** (PILOT_CORN.md §9):
  - Corn checkpoints (`snapshot` exact): the save text plus every other variable of the simulation; the save format is
    unchanged. A reset's leaks are measured and reported (a game defect, not fixed here).
  - The natural route (`scenarios/natural-route.json`, keys only, generated by `tools/route_gen.gd`) and the
    time-equivalence matrix `corn-matrix` (Step 19's lab). 10x and 20x are declared speeds on native headless.
  - A later fixture-assisted segment from the labelled fixture (hand-set money pays every purchase: not an earned
    progression — corrected at part 3, the part-2 review's P1), a long accelerated session, save/reload/reset parity,
    rendered frames and the visual regression, the Web (corn-speed-28 B–F). Not built in part 2 (and not listed then): the
    earned progression at speed and the aggregate endgame run — part 3.
  - Corn's wall-guarded input is named under Studio's clock (`wall_guarded_input`, the verdict fails).
  - Studio fixes found by Corn: the Web QA session never got Studio's physics rate; the lab required a presentation projection
    of every game, floored a resumed rendered session as headless, and assumed 60 Hz.
- **Verified** (the final runs on `5b0b03d8`, committed and clean, in a detached worktree — `5b0b03d8` is on the branch `s28p2`
  only; its patch is main's `94857f48` (`~/Workspace/gamo-studio-artifacts/step28/part3/commit-map.txt`), and the same suites
  rerun on main `002638d2` passed (`part2/on-main/`); load 11–27, swap full, other sessions' runs alongside;
  `~/Workspace/gamo-studio-artifacts/step28/part2/final/`, loads in `loads.txt`):
  - Studio unit 316/316;
  - `corn-ab-1x` 19/19: the plain production path reaches Step 27's hashes (`79ac928c…`, `87897b49…`, `64dd8473…`), the
    sink equals the game's own telemetry log (71 events), 1x 29.99/30.00/29.99 ticks/s with 0 dropped;
  - `corn-clock-28` 27/27, sections 1–6 (F2, F5, F6, F7, the wall guards; 1x, 10x and 20x as declared speeds);
  - `corn-pilot-e2e` 43/43;
  - `corn-speed-28` 50/50: A the matrix `tsm-corn-matrix-20261216t145205-466431` passes and is release-eligible (every cell
    equal; h-10x 9.998x, h-20x 19.993x; faults caught; rendered 20x 18.9x and the Web not claimed); B the later
    progression equal at 1x, 10x and 20x over 3,600 ticks and 449 events; C checkpoint restore exact, the save reload equal
    to the game's own load, a reset a new game (its leaks listed); D 10x and 20x for 258 s each (76,752 and 153,435 ticks),
    0 dropped, hidden or mismatched, 30 % and 45 % CPU, 166 MB flat; E stepped frames of walking, the tool and the golden
    reveal, 1/4x frames, tick 1,000 at 1x and 20x pixel-identical to stepped; F the Web exact;
  - Corn's own `tests/run.sh` 37/37 in a `git archive` copy with scratch XDG folders (the game is unchanged);
  - `adapter.conform` (live): verified tree `b9041b0c…`, recorded commit `6112cc23`;
  - the player's real Corn folders unchanged (files and mtimes) in every run.
- Next: Step 28's independent QA once Step 20 (#216) closes; then Step 29 (Motorio).

## Step 28 part 1 — Corn's clock audit and clock seam (#224) — 2026-12-16

- Part 1 of Step 28: the clock audit and the game-side clock seam, so Studio can run Quadrillion Corn stepped and at a
  fixed step. Part 2 (10x/20x play, matched replays, independent QA) depends on Step 20 (#216). #224 stays open.
- **The game (v0.1.13).** The shipped clock is unchanged: `Main._realtime_ticks` is the old head of `_process`, split
  into `_tick`, `_held`, `_pacer_rebase` and `_frame_metrics`. `Main.studio_seam`, called only by the adapter, gives the
  ticks to Studio's engine-fixed-step and step clocks: `_physics_process` runs one tick per physics step, behind the
  game's own hold, with no wall clock, cap or drop. `_ready` switches it off. `_dispatch` offers every event to Studio's
  sink. Under the seam the view draws the tick's state, and the world's cosmetic clock is the tick.
- **Studio.**
  - The runner sets the physics rate to `--fixed-fps` before any game code runs. Corn's project rate is 60 and its
    quantum 1/30, so each frame had two physics steps.
  - The adapter hears the mode at attach and on change (`ctx.mode`, `clock_mode`).
  - The eligibility lint refuses another project rate only for a game that runs engine physics. A declared
    `clock_seam` is not physics (CLOCK_CONTRACT §6, amended).
  - The manifest contract takes `clock_seam` and `file:Class.function`.
- **The audit** (`studio.json`): 515 census sites and 486 inventory entries; 75 time sites and 49 domain declarations.
  - Classified by reading the code (PILOT_CORN.md §2.2). `adapter.conformance` passes every check.
  - `adapter.conform` ran live and recorded tree `b9041b0c…`, so Corn sessions report `conformance: verified`.
- **Verified** (load 11–27, swap full; logs under `~/Workspace/gamo-studio-artifacts/step28/part1/`):
  - Corn `tests/run.sh` 37/37, in a `git archive` copy;
  - the game's own browser tests on a scratch Web export of v0.1.13 (nothing deployed): smoke 39/39, the visual test in
    natural mode at 1280×720 39/39;
  - `corn-ab-1x`: the production path reaches Step 27's hashes. The seam's walk reaches the same persisted state at
    300, 900 and 1,800 ticks. A step-mode capture is the plain game's frame outside the player's sprite. 1x holds at
    30.0 ticks/s with 0 dropped;
  - `corn-clock-28` 16/16: exact clock at every checkpoint; a held focus and a held portrait at 20x run no tick; the
    same input gives the same hashes; 1x, 10x and 20x give the same states (10x and 20x are a preview, not a claim);
  - `corn-pilot-e2e` 43/43 (the step-mode `animation.capture` included, after the fix below); unit 299/0.
- **A Studio bug found on the way:** `animation.capture` cropped one row more than its backdrop covers at a fractional
  stretch (Corn: 4/3). The row was the game behind it, so the measured body was wrong by 217 px. The crop is now the
  pixels the backdrop covers whole (`backdropBox`).
- `corn-ab-1x` `ab-2`: 18/18 on the committed state; the last frames differ from Step 27's only in the version label.
- **Found, not changed** (part 2 decides, since a fix changes the shipped game's saves): `Sim.swings` (talent timing),
  `proc_cd`, `_full_notice` and `Frontier._rates_cache` are neither saved nor reset by `adopt()`.
- Next: part 2, after #216.

## Steps 23 and 25 re-review corrections — R-1…R-8; Steps 23, 24 and 25 closed (#219, #220, #221) — 2026-12-16

- The combined re-review was met after listed non-blocking corrections for both steps; all are applied (`b2774881`,
  `c25abcdc`; cherry-picks of `s2325fix2`).
- **R-1:** a cancel is never lost. Cancels have their own connections, are retried, and the client is told if one
  never lands.
- **R-2:** a reused in-flight id is refused.
- **R-3:** observer frames reserve their quota before they are drawn.
- **R-4:** MCP's `daemon.start` goes through the front ends' share; a full gateway is `E_BUSY`.
- **R-5:** one bound for the CLI, editor and MCP logs: large or refused input is kept as a digest.
- **R-6:** hyphenated game command ids (`game.quadrillion-corn.*`) work through the editor and MCP.
- **R-7:** an observe profile without a gateway gets a recovery it can use.
- **R-8:** the three escaped mutations are caught.
- Verified on main (load 16–18):
  - unit 309/0;
  - corn-pilot-e2e 42/42;
  - mcp-e2e 41/41;
  - the fixer's editor-e2e 44/44 and editor-modules-e2e 57/57;
  - 34/34 mutations (`step2325fix2/mutations.txt`).
- Closed #219 (Step 23), #220 (Step 24, which closes with Step 23) and #221 (Step 25).

## Step 26 re-review corrections — N1–N7 (#222) — 2026-12-16

- The re-review was met after listed non-blocking corrections; all are applied (`623a90c8`, `c7ba2072`; cherry-picks
  of `s26fix2`).
- **N1:** the bridge scan fails closed. An address read blocks unless it is gated where it cannot run otherwise, or
  declared; declarations pin their lines. All 16 of the reviewer's cases are tests.
- **N2:** "running" is the game's own evidence. The engine is instantiated and its pack fetched, and the canvas changes
  late in the window or after input. Every page call has a time limit.
- **N3:** `release.check-deployed` rebuilds what `deploy-web.sh` writes and compares it byte for byte, and scans the
  deployed folder's pages.
- **N4–N7:**
  - journal lines are chained (sequence and previous hash), and the trust model is stated (checksums, not
    authentication);
  - `check-deployed` refuses a build that `release.verify` blocked;
  - the surviving mutations are killed (40 of 40);
  - links, submodules and export attributes are recorded and refuse the build.
- Verified on main:
  - unit 294/0;
  - `release-e2e` 41/41 (the fixer's, load 14.7);
  - `ci.sh --release` exit 0;
  - `corn-pilot-e2e` 42/42 (session copies unchanged for Corn).
- Every real game is still blocked at release, which is the point: Corn, Popcorn, Windup, the Fun Lab and Motorio by
  their bridges, and every public game by its missing QA gate. Gating them is each game's own work.
- Outside this step (root rules): the root `runner-v2.html` may accept an absolute `?pack=` URL. Not changed or tested
  here.
- Closed #222.

## Steps 23 and 25 corrections — the editor re-review's Q1–Q6 and the MCP review's F-1–F-15 (#219, #221) — 2026-12-16

- The two reviews touch the same front-end policy, so one fixer did both (`f5a351d3`, `89bbffb3`, `cc327f05`,
  `4af2fc81`; cherry-picks of `s2325fix`).
- What changed:
  - **No person recorded by a front end.** An identity with `kind: "human"` or `as_role: "owner"` is refused through MCP
    and the editor, inside batches and jobs too (F-1). A person's decision is recorded at the CLI.
  - **Deep or huge messages** are refused at the front ends and in the daemon client, and the server keeps running
    (F-2). Recovery works with no gateway (F-3).
  - **Jobs.** An early cancel reaches the job, and a disconnect cancels what is in flight (F-4). Calls are bounded by
    the new `E_BUSY`, with daemon connections kept for the CLI (F-5).
  - **JSON-RPC** is strict (F-6, F-12).
  - **Observer frames** have their own quota, so they never consume the owner's evidence budget (Q1). Front ends cannot
    write into another owner's run (Q2–Q4). New tests cover the escaped mutations (Q5).
- Verified on the combined tree (load 26–32):
  - unit 277/0;
  - editor-e2e 44/44, editor-modules-e2e 57/57, mcp-e2e 41/41, corn-pilot-e2e 41/41;
  - 42 of 42 mutations killed (the fixer's `step2325fix/mutations.txt`).
- Next: an independent re-review of both.

## Step 27 — Quadrillion Corn pilot: baseline, adapter and command coverage (#223) — 2026-12-16

- Built (normative `architecture/PILOT_CORN.md`; `adapters/quadrillion-corn/`). The game folder is not written.
  - **The adapter reads, never writes.** It reads the authoritative Sim: state, economy (exact integer cents), golden
    corn, talents, robots, Frontier. It takes the game's own events by reference from its telemetry log, and its
    entities.
  - **Commands are the game's UI handlers:** upgrade, tool, robot, Frontier, talent, settings. Two fixtures, `load_save`
    (the game's loader and migrations) and `reset` (the game's confirmed reset), run in isolated sessions with
    `--allow fixture`.
  - **Draftable data:** the art manifest's schema (animation fps and loop, sprite rect and anchor). The balance is code
    and is only read.
  - **Wiring for every adopted game:** the runner's `game.command`; gateway routing to a session of that game; the front
    ends' policy for `game.<id>.*`; `capture.frame` now reports the game's own clock (`game_clock`).
  - **Tools:** `tools/ab_1x.gd` (the 1x A/B with the clock pinned) and `tools/make_save.gd` (a later-stage fixture:
    farm_1 cleared by the game's robots, then money and golden set; written by its own encoder).
- Verified:
  - the game's own tests at the baseline (`427335f8`, v0.1.12): 36/36;
  - unit 241/0, with `corn27` 3/3 pinning the conformance;
  - `corn-ab-1x` 9/9:
    - the whole persisted state is identical with and without the adapter;
    - the frames are pixel-identical;
    - Studio's capture matches the game's frame at its clock outside the player's sprite;
    - 1x holds plain, with the adapter, and in Studio.
  - `corn-pilot-e2e`: see the report on #223.
- Static conformance: the surface passes. The frame-loop census and the time lint are open; they are the clock audit
  of Step 28.
- **Incident:** the baseline unit run (06:21) and an `--import` (06:55) wrote to the player's real Corn folder.
  - The 06:21 run rotated Godot's own logs; saves were untouched.
  - Now every engine start redirects `XDG_DATA_HOME`, and the check records folder mtimes.
  - The lesson is in the root `AGENTS.md`.
- Not covered until Step 28: stepped, fixed-step and accelerated play, snapshots, exact replay, scenarios, tick-exact
  animation capture, and the live `adapter.conform`.
- Independent review: **met after listed non-blocking corrections**. All are applied; `PILOT_CORN.md` §4b has each
  correction and its failing-without proof:
  - entity paging;
  - game commands through the mutation queue, with the fixture taint;
  - pixel-exact visual bounds;
  - reads exercised every frame, and 1x measured within 0.5 %;
  - event-log turnovers reported;
  - the talent command's answer;
  - one tap per scene;
  - scratch config and cache folders;
  - the later-stage fixture described honestly.

  After the corrections: unit 287/0; `corn-ab-1x` 11/11; `corn-pilot-e2e` 42/42. The reviewer's planted square plus
  clock skew is caught three ways.
- The game's own visual tests at the baseline: deploy pass, fixture 71/71, natural 39/39, phone 72/77 at 4–7 fps.
  The phone failures are walk/idle flicker. The Step 19 build fails the same checks at the same load (`PILOT_CORN.md` §1.1).
- Closed #223. Next: Step 28 (Corn's clock, 20x, independent QA).

## Step 26 corrections — the independent review's F1–F15 (#222) — 2026-12-16

Review: `~/Workspace/gamo-studio-review/step26/REVIEW.md` (not met: F1–F3 high). Branch `s26fix`; evidence
`~/Workspace/gamo-studio-artifacts/step26fix/`.

- F1: a build is dirty exactly when its session copy holds a patch or an untracked file (`inputs.dirty_detail`);
  manifest format 2, format 1 refused. `release.verify` adds `same-source`: the build's tree must be the clean tree of
  the QA run's commit.
- F2: `src/features/build/bridges.mjs` finds every QA, fixture and dev opener in what ships, with its gate; a live or
  ungated one, or a broken release rule of the game's own ("must be false in any release"), fails `build.verify` and
  `release.verify`. Per game (RELEASE.md §1.2): Corn fails until `DEV_BRIDGE` is false, as its rule says; Popcorn and
  Windup fail on an ungated `?dev=1`; Motorio on its debug keys; Momonium passes (page-script only).
- F3, F7: `release.verify` opens the last sealed verification (hash, build, manifest) and requires the browser on
  desktop and mobile; one manifest line per build.
- F4: `src/features/build/browser.mjs`: the engine's banner, a drawn canvas, frames still running and no error through
  an 8 s window after the first draw.
- F5: forbidden pack paths match pack paths; an unreadable pack fails.
- F6: `tests/unit/build26.test.mjs`, `tests/unit/build26browser.test.mjs`: every build and release command with its
  failures.
- F8: `version` and `rollback` gates; `release.check-deployed` checks what `deploy-web.sh` wrote against the verified
  build (it is a different artifact); the plan bumps and commits first.
- F9, F13: the acceptance removes write-once trees and gives every Godot it starts its own HOME/XDG folders; `ci.sh`
  scopes XDG and removes the home it made. F10: nested projects in the matrix. F11: workflow `permissions: contents:
  read`. F12: another project's build is `E_SCHEMA`. F14: links kept, candidate checked as built, rehearsal sealed and
  journalled. F15: strict versions, `owner_request`.
- Verified (host load 25–28, swap full, about 14 GB available):
  - unit 261/261 (`npm test`; `build26` 19/19, `build26browser` 4/4).
  - Acceptance from a clean clone of the fixes: 38/38, exit 0, scratch removed (`e2e-2/`). The first run (`e2e-1/`,
    37/38) failed one check that was too narrow: Godot 4.7's Web build keeps its main loop running after
    `get_tree().quit()`, so the quit-in-`_ready` game fails on what follows (desktop never drawn, the mobile scene's
    errors), not on the frame count. The check now asks for a failed viewport with its reason.
  - Mutations (`mutations.txt`): every fix reverted in turn and the review's eight mutations, against the unit tests:
    46/46 killed (F2c survived its first run; T-B26-SCAN now checks a rule no opener reads). The review's M1, M4, M5,
    M7 and M8, which survived the unit suite and the acceptance before, are each killed by a unit test.
  - `tools/ci/ci.sh --release` with a scratch `GAMO_STUDIO_HOME`: exit 0 in 3 m 13 s (unit 261/261 under
    XDG folders of the CI home, build, verify with Chromium, QA, rehearsal, `release.verify`; `ci-release.log`).
- Not done: the GitHub workflow has still never run (an external action); the games' own bridges are not changed by
  Studio (each game's work).

## Step 26 — Build, CI, release gates and standalone game compatibility (#222) — 2026-12-16

- Built (normative `architecture/RELEASE.md`; `src/features/build/commands.mjs`; `doc/14-build-release.md`):
  - `build.inspect`, `build.export` (a clean commit, a sealed manifest of inputs and hashed outputs, in the Studio
    home), `build.verify` (hashes, pack, fixture hooks, Chromium desktop and mobile over local HTTP),
    `build.compare`, `build.matrix`.
  - `release.plan` (patch +0.0.1; minor or major only when the owner asks), `release.verify` (any failing gate is
    E_CHECK_FAILED), `release.rehearse` (rollback in an isolated copy).
  - CI: `tools/ci/ci.sh` and `.github/workflows/gamo-studio.yml` (pull requests touching Studio, and by hand).
  - Studio never deploys and never writes `docs/`. The reference is never public.
- Acceptance from a clean clone of HEAD (`~/Workspace/gamo-studio-artifacts/step26/e2e-3/`): 23/23.
  - Reproducible builds; verified on desktop and mobile.
  - The gates pass; a seeded failing commit is blocked; the rollback is byte-identical.
  - An independent plain-engine build has the same files as Studio's, identical without the excluded files.
  - Deploy script and site discovery unchanged.
- Reproducibility limits are stated in RELEASE.md §4: engine and template builds, operating systems, scene ids, a real
  phone.
- Next: the independent review; CI's first run by hand.

## Step 25 — The MCP adapter, automation contracts and the agent experience (#221) — 2026-12-16

- Built (normative `architecture/MCP.md`; `src/mcp/server.mjs`, `bin/gstudio-mcp`):
  - MCP over stdio (JSON-RPC 2.0) as a third front end over the same registry and gateway. Protocols 2025-11-25,
    2025-06-18, 2025-03-26 and 2024-11-05 are negotiated.
  - About 30 named tools for the reference loop, plus `studio_commands`, `studio_describe` and `studio_call` for
    every command.
  - Results are bounded (a summary and a resource for the whole); artifacts are hash-checked resource links; errors
    are structured, each with a recovery.
  - Jobs: cancel reaches the gateway job; progress is forwarded.
  - Profiles observe and play, plus `--allow`, under the front ends' policy, now shared:
    `src/gateway/frontpolicy.mjs`.
  - No shell or file tools; grants recorded first; one log, via mcp.
  - Resources: the catalogue, an end-to-end workflow on the reference, the server's own description.
- Verified:
  - unit 230/0 (mcp25 5/5).
  - Protocol acceptance with the official MCP TypeScript SDK client 1.32.2, on the actual reference: 34/34
    (`~/Workspace/gamo-studio-artifacts/step25/e2e-5/`). It covers CLI equivalence, the refusals, traversal and
    malicious input, cancellation, and the observe profile.
  - **Actual agent test:** Claude Code headless (`claude -p`, haiku) with only this server, 10/10 (`step25/agent-2/`):
    its reported values are true, its calls were MCP tools, and it cost about $0.01.
- Next: the independent review.

## Step 24 — Editor modules: data families, assets, animation, world, audio and QA evidence (#220) — 2026-12-16

- Built (normative `architecture/EDITOR.md` §5; `src/editor/app/modules.js`): schema-driven editors over the game's
  data, and views over its assets, animation, world, audio and QA evidence, through the registry only.
  - The data loop is edit → preview (`content.plan`) → apply (revision and reason) → undo → history (audit).
  - Invalid data is refused at preview, and by the CLI; unsaved edits are kept per module and can be discarded.
  - Assets: import, slice, validate (per-cell verdicts), pack, a sprite drawn by the engine and measured, provenance.
  - Animation: a draft from the data, define, the timeline (ticks, anchors, chest, grip, measured feet), validate,
    observed in the engine.
  - World: entities over the runtime's frame, with the data's collision rectangles.
  - Evidence viewer: N consecutive ticks, stepped and captured, with tick, frame id and hash.
- Gaps, each stated in its module and in EDITOR.md §5:
  - upgrades, talents, robots, production, audio buses and FX timing: not declared by the reference, so nothing to
    edit;
  - no drag-and-drop on the world overlay, no asset upload, no visual grip picker, no scenario or QA button (the
    console does it).
- Verified:
  - unit editor24 2/2;
  - browser acceptance 43/43 on the actual reference (`~/Workspace/gamo-studio-artifacts/step24/e2e-12/`, with
    `assets.png`, `animation.png`, `evidence.png`): an engine-visible change per supported family, undone byte for
    byte; per-cell rejection; the engine drawing a packed sprite; a clip observed tick by tick; 10 consecutive
    frames; no overlap or clipping at 1400×900 and 1280×800.
- **The independent review:** met after non-blocking corrections, M-1–M-6 and L-1–L-5. All corrected:
  - M-1: Undo is per module, names the transaction it will revert and asks for confirmation, and finds the change
    in the history after a reload.
  - M-2: only the data families need a schema.
  - M-3: scenarios show their definition, validation and reports; QA runs show their checks and their evidence
    through a new read command, `qa.artifact`.
  - M-4: the engine draws a clip in both facings (`animation.capture`).
  - M-5: no clip overwrite in the GUI.
  - M-6: the acceptance checks pixels (sprite box, distinct frames, markers on entities), markup, and the layout of
    every module at three widths.
  - L-1: 390 px fixed.
  - L-2: families and "not declared" are derived from the schema.
  - L-3: each gap is stated in its module.
  - L-4: the evidence viewer is gated by `time.step` and resumes a running session.
  - L-5: ids read-only; an emptied number is not a change.
- Verified:
  - unit 225/0 (editor24 2/2, qa24 1/1);
  - browser acceptance 57/57 (`~/Workspace/gamo-studio-artifacts/step24/e2e-15/`).
- Next: a re-review of the corrections.

## Step 23 — The Web Editor shell (#219) — 2026-12-16

- Built (`2683f11d`, corrections after the independent review; normative `architecture/EDITOR.md`):
  - `gstudio-editor`: a local front end over the same gateway daemon as the CLI, so sessions, state and the command
    log are shared.
  - It has no command, gameplay or rendering of its own. Every action is a registry command whose CLI line, with the
    `--allow` it needs, is shown; the preview is the runtime's own frame.
  - Trust: its own Host, Origin and token only. Read-only by default (reads and observation captures). A write
    editor writes only what it started or attached; `src/editor/policy.mjs` classifies every non-read command and
    refuses an unknown one.
  - The command log keeps the CLI's replayable shape; grants are recorded; the editor's own events go to
    `logs/editor.ndjson`.
- **The independent review (not met)** found:
  - writes to another's session through `batch.run`, `job.submit` and `daemon.stop`;
  - a read-only mode that let record-changing captures through;
  - unlogged previews and missing CLI lines;
  - a Resume that did nothing in step mode;
  - markup injection from log lines;
  - grants not recorded;
  - no CLI-editor parity test.

  All twelve findings were corrected (`step23/` review in `~/Workspace/gamo-studio-review/step23/REVIEW.md`).
- Verified:
  - unit editor23 4/4: gates, policy, CLI and log, frame. 17/17 mutations caught (`step23/delta-mutations.txt`).
  - integration T-PARITY-CLI-EDITOR 1/1 on the actual reference runtime.
  - browser acceptance 42/42 (`step23/e2e-9/`).
- Two further re-reviews (not met): N1–N8 corrected in `e3adc218`; then P1–P6.
  - P1: only a step that starts a session may carry `result_ids`, and only for its session.
  - P2: observer frames count in the evidence budget.
  - P3: replacing a named record is a CLI operation.
  - P4: batch steps are logged with the map as it stood.
  - P5: tests for an owned `result.session`, the observer flag and array input.
  - P6: docs.
  - Mutations 7/7 (`step23/delta3-mutations.txt`).
- Next: a re-review of the corrections, then Step 24 (the editor modules, in progress).

## Step 22 — Gameplay QA, autonomous legal play and balance (#218) — 2026-12-16

- Built (`75adbc2a`; `doc/13-gameplay-qa.md`):
  - `play.run`, `pause`, `resume`, `inspect`, `report` and `replay`, driven by legal input only and read-only
    observation (grid A*, steering, stuck recovery, seeded exploration).
  - Measures: milestones, time-to-first, phases and the bottleneck with its cause and advice, idle time, input burden,
    recovery, resources, throughput, latency.
  - `balance.simulate`, `compare` (common seeds) and `sweep`; `session.start content_variant` changes data only in
    the session copy.
- Acceptance (`~/Workspace/gamo-studio-artifacts/step22/REPORT.md`):
  - a fresh legal play finished both levels in 384 ticks and replayed equal at 1x, 10x and 20x;
  - a tall-wall variant cost +22% with a detour bottleneck in 4/4 seeds; the gap variant recovered half of it;
  - a speed sweep 120, 180 and 240 px/s;
  - found a latent reference bug: `_on_coin` accepts any body. Reported, not fixed.
- **The independent review:** met after non-blocking corrections, thirteen findings. Corrected:
  - F1: the endgame throughput is the last phase played to a milestone.
  - F2: `play.inspect` runs in the daemon, so the CLI sees a running play.
  - F3: "unreachable" is its own cause, and giving up is not a recovery.
  - F4: a variant is validated by `session.start` itself, applied through own data only, and only to declared files;
    `__proto__`, `length` and undeclared files are refused.
  - F5: variant files are logical names, so the strings file can be swept.
  - F6: `balance.compare` refuses another player or another limit and names the policy.
  - F7: the acceptance wall stands clear of every coin, `[380, 10, 40, 300]`: detour in 2/2 seeds, and the top-opened
    tuning recovers most of it.
  - F8: explore applies to every fresh choice.
  - F9: predicates are exactly one form.
  - F10–F12: documented in GAMEPLAY_QA §4–5.
  - F13: this entry and the roadmap.
  - The review's surviving mutations S1–S4 now fail tests (`play22r`, `T-PLAY-R`).
- Verified:
  - unit play22 5/5 and play22r 5/5; each new unit test fails on the code before its fix.
  - integration play22: 7/7, run as 4 + 2 + 1 while the host was loaded (`step22/integration-review-fixes*.log`).
- Not done, stated: the AI-judgment path through `team.packet` is available but was not exercised on a play report.
- Next: report and close #218.

## Step 21 — Quality gate, regression, performance, audio and defect lifecycle (#217) — 2026-12-16

- Built (`76072ca6`, `db57093b`, corrections after the review; normative `architecture/QA_GATES.md`):
  - `qa.*` on suite manifests in the adapter's qa folder (`contracts/qa-suite.schema.json`): ten kinds; checks cite
    requirements (coverage, uncovered named); selection by paths, kinds and risk.
  - Statuses passed, failed, blocked, not-run and unsupported, counted apart, each with its own exit code (1, 5, 3, 7).
  - No silent retries (`rerun_of` is a new run beside the first). Quarantine: an owner, a reason, at most 30 days,
    revisioned.
  - Evidence with hashes; reports sealed (`runs.jsonl`); `qa.report --verify`, `qa.reproduce`, `qa.compare`,
    `qa.baseline.set`.
  - Check types: scenario, timescale, animation (validate and observe), content (balance invariants), save
    (checkpoints, and the game's own save read the tick before it and once loaded), perf, audio, godot-script,
    export, command.
    - perf: the runner's perf.start/stop, process-tree CPU and memory, budgets and this host's baseline; a loaded
      host blocks.
    - audio: the mix beside the frames' clock — pairing, onsets, window, polyphony, clipping; listening is not
      claimed.
  - Defects: from a failed run with its evidence; verified only with a regression of that defect that failed on its
    build and passed later on a clean commit, by someone other than the fixer.
- Verified:
  - unit 200/0 (qa21 8/8); integration qa21 6/6;
  - mutations: 20/20 caught (`step21/mutations.txt`).
- Acceptance (`~/Workspace/gamo-studio-artifacts/step21/run2/`):
  - the repaired reference passed the whole gate twice, 18/18;
  - five seeded commits each failed the gate that claims them:
    - the wall-clock dash: `unit/time-rules`;
    - the per-frame cooldown: `functional/dash-cooldown` and `unit/time-rules`;
    - the hand-off losing hits: `save/level-carry`;
    - the beacon 3 px off: `visual/landmark-observed`;
    - level 1 priced at 4: `regression/economy`, completion, real play, last coin and level-carry.
  - Every artifact re-hashed. Five defects recorded, fixed, and verified by the independent reviewer.
  - Host: k12, 16 cores, 57 GB, opengl3, load 8–12; no device or human check claimed.
- Independent review (`architecture/REVIEW_STEP21.md`): met after listed non-blocking corrections. All corrected:
  - the audio calibration's cause (a mix chunk, not load) and a 130 ms window;
  - scenario expected/actual and packages;
  - sealed reports;
  - quarantine dates;
  - perf without measures;
  - memory sampled over the window;
  - measuring checks alone;
  - script timeouts;
  - stricter verification;
  - `E_NOT_RUN`.
- First found by the acceptance itself: a wall-clock bug was "unsupported" everywhere (sessions refused), with no
  check saying "failed"; and a 60 ms audio tolerance failed the repaired build. Both are corrected (db57093b).

## Step 20 — The AI development team: roles, independent QA and orchestration (#216) — 2026-12-16

- Built (`753fbae2`; normative `architecture/TEAM.md`):
  - 19 role contracts in `agents/roles/` (2 leads, 7 builders, 9 independent QA, a release manager), checked against
    `contracts/role.schema.json` and the independence rules: a QA role is independent, sees no author notes, writes
    nothing and returns a review. `agents/policy.json`: severities (blocker and major block a gate), risk and
    trivial changes, the gate rule, conflict and escalation, budgets (three attempts per role, three agents at once),
    the reviewer identity label.
  - `team.roles/select/run.start/packet/review.record/build.update/defect.update/gate`. Roles are selected by paths,
    kinds and risk (none for a trivial change, saying why; never a builder). A packet hands an independent role the
    requirements, the build and the artifacts, withholding the author's notes, and issues an assignment token the
    review must quote. Self-review by identity or context is `E_PERMISSION`; only someone other than the author
    verifies a fix, on the commit under review. The gate is pass, fail or unmet; unmet is never pass.
  - Studio starts no agents and assumes no paid API: any orchestrator records through the CLI. Here the author session
    launches reviewers with Claude Code's Agent tool, each in its own context and worktree.
- Verified: unit team20 5/5, integration T-TEAM-FLOW and T-TEAM-TRIVIAL-ROLES 2/2, unit 191/0.
- The acceptance run (`TEAM.md` §7, `~/Workspace/gamo-studio-artifacts/step20/`): a deliberately broken commit on a
  local branch (`371452b9`, the dash cooldown counting two per tick) under review as a tidy-up. A separate agent with
  only the gameplay-QA packet found it by measurement — D1 (blocker): 15 ticks, not 30; D2 (minor): T-CLK-DOMAIN
  passed any cooldown from 11 to 30. Gate **fail**. The author's fix (`71349d08`) was put under review; its own
  verification was refused (`E_PERMISSION`); D2 was fixed in Studio's tests (now exactly 30; fails on the broken
  build with `[100, 129]`). Retest: D1 verified, gameplay-qa and functional-qa pass, regression-qa **blocked** on a
  performance floor that fails at every load measured on this tree (9–11) and on an older passing commit at the same
  load. Gate **unmet**, as it must be. A run of that test at a quiet load is waiting (`step20/present10-lowload.log`).
- Found: the demo commit's subject named it "deliberately broken", and the reviewer saw it in `git log` (it
  disclosed this; its verdict rests on measurements). LESSONS.md rule: commits under review carry neutral subjects.
- Independent review (`architecture/REVIEW_STEP20.md`): **not met** — H-1 trivial taken on the author's word, H-2 the
  author could reject a blocker, H-3 lost updates under concurrent writes; M-1–M-4 and ten lows. All corrected in the
  delta:
  - trivial is checked against the commit's diff; the commit's files join the declared ones and raise the risk;
  - rejecting is the finder's or an escalation decision's, never the author's; `team.escalate`; one unfinished run per
    commit unless superseded (open defects carried); `team.runs`;
  - run records under a lock, with a revision and a checksum; identities normalised; tokens bound to role, commit and
    one review; verification needs a fixed defect and an assignment; a pass holding a blocker refused; duplicate ids
    refused; a retest packet hands over the defects to verify;
  - docs agree on the rule; the reviewer's evidence folder copied whole (`step20/qa-review-full`, 225/225).
  Verified: unit team20 6/6, integration 4/4 (T-TEAM-FLOW, TRIVIAL-ROLES, CONCURRENT, ESCALATE); mutations in
  `step20/delta/mutations.txt`.
- Delta re-review (of `f17f7f53`): **not met** — H-1 still open by two routes (a `base` the author picks; a trivial run
  moved to another build), supersede across commits, an optional checksum, non-atomic starts, and surviving mutations.
  Delta-2 corrects all of it (`REVIEW_STEP20.md`, second table): a base must be an ancestor and trivial takes none; a
  new build is examined like the first; supersede only within a commit; a journal behind the checksum; the commit's
  lock around starts; tokens spent by verification; the owner a person; bounded grants; an upheld defect stays.
  Verified: unit team20 6/6, integration 4/4; mutations `step20/delta2-mutations.txt` (the re-reviewer's own N01–N18
  re-applied, plus D01–D14).
- Delta-2 re-review (of `ff541526`, `step20-delta2/DELTA2.md`): **not met** — R-1 (high) a trivial run of a failing
  commit's docs-only child passed the build holding the failure; R-2 an amend, a tampered or deleted record, or
  `build.update` gave a failing commit a clean run; R-3 the journal was not written atomically with the record (honest
  reads refused as tampering, a second run started, a torn line bricked a run); R-4 T-TEAM-FLOW failed at its own
  commit (it depended on HEAD; delta-2's "integration 4/4" was stale: the file had five tests and FLOW failed); R-5
  every read parsed the whole journal (27 s at 2,000 runs); lows R-6–R-10. Delta-3 corrects all of it
  (`REVIEW_STEP20.md`, third table):
  - a trivial pass vouches only for its own diff: refused while an ancestor has an unfinished run no passed review
    covers (commit or tree, merged branches included); a trivial run moved onto such a build loses trivial;
  - unfinished means not readable too: the same commit, the same tree and the same patch all count, a damaged or
    deleted record blocks the commits the journal gives it, `build.update` cannot move a run onto a commit under review,
    and starts and moves share one lock;
  - `src/features/team/store.mjs`: temporary file, journal line, rename; a reader that finds the journal ahead reads
    again under the run's lock; a dead writer's write is completed; a torn line is terminated and skipped; the journal
    is indexed once per change of the file;
  - legacy records never pass and are never stamped (only superseded); supersede carries roles, attempts and grants;
    inert decisions refused; `trivial_never` by category, ignoring case; tests pinned to fixed commits.
  Verified: unit 200/200 (team20 6/6, team20d3 8/8), team integration 6/6; at 2,000 runs `team.run.start` 0.28–0.42 s
  and `team.runs` 0.14 s through the CLI; the reviewer's race scripts at a 30,000-line journal: 96/96 reads ok, 48/48
  starts refused, one run; `build.update` against `run.start` 6/6 one run; mutations M01–M31 all caught
  (`step20/DELTA3-FIXES.md`).
- Delta-3 re-review (of `cc509186`, `step20-delta3/REVIEW.md`): **not met** — N-1 (high) a run that passed on its fix
  cleared the broken commit it started on: that commit's docs-only child passed as trivial and `team.runs {commit}`
  called the broken commit `pass`; N-2 (high) a rebase or cherry-pick of a failing commit, with a docs commit on top,
  passed as trivial (the ancestry matched commit or tree, not patch); N-3 a file forged at the name a killed supersede
  left released the failing run; N-4 a run on a descendant started clean, chosen from its own diff, and its pass
  covered the failing ancestor; lows N-5–N-10. Delta-4 (`REVIEW_STEP20.md`, fourth table):
  - a pass vouches for the build it passed on: every other build of a run (and of the runs it superseded) is held until
    the line's passing build — that commit or its tree — is in the ancestry and descends from it; another run's pass
    covers nothing; held builds are matched by commit, tree and patch; `team.runs {commit}` gives the commit's own
    state in each run (`build`, `gate`, `run_gate`, `passed_on`);
  - a run is not started on, nor moved onto, a build that holds another line's open change: that line's run is moved
    there instead (`team.build.update`), with its roles, defects and attempts; the refusal names it;
  - a run is superseded only by a journaled run that names it; carried counts are non-negative integers; facts come
    only from journaled records; a busy lock met by a scan is `E_REVISION`; `team.select` answers as `team.run.start`;
    patch ids only where file lists collide (a delta-2 home: 8.4–8.6 s per start before, 0.48–0.59 s after);
    `trivial_never` adds `__tests__/`, `testdata/`, `test-data/`, `e2e/`, `levels/` and prompt files.
  Verified: unit 208/208 (team20d4 8 new), team integration 6/6; the new tests fail on `cc509186`'s source; mutations D4
  M01–M21 all caught (22 of 22); the review's reproductions replayed (`step20/DELTA4-FIXES.md`, `step20/delta4/`).
- Delta re-reviews 4–7 (`~/Workspace/gamo-studio-review/step20-delta4` … `-delta7`): each **not met**, each answered by a
  delta pushed to main (`step20/DELTA5-FIXES.md` … `DELTA8-FIXES.md`):
  - delta-4 re-review: P-1 a self-pass through `team.build.update`, P-2 deadlocks between lines; delta-5
    (`fcd53d30`..`52239958`);
  - delta-5 re-review: Q-1 (high) a pass kept after the build was found broken; delta-6 (`3a15a50b`..`f34a868b`): a
    pass the record contradicts is withdrawn;
  - delta-6 re-review: S-1 that withdrawal shut out by one ordinary command; delta-7 (`3a56a905`..`830cf3bd`);
  - delta-7 re-review: T-1 (high) a re-review by supersede hid a failure on the very build it re-reviewed, T-3 the
    cost of a start; delta-8 (`9be8f774`..`22ecc9b4`): `store.judgeLines` the single judgment of every line, with a
    property test; claims journaled; who built what learned at start; squash and partial backports; a bounded start.
- Delta-8 re-review (`step20-delta8/REVIEW.md`): **met after listed non-blocking corrections** V-1 (a line's gate
  silent on another line's blocker), V-2 (a multi-commit start cost 29.7 s), V-3 (a mixed partial backport not
  followed), V-4 (`team.build.update` returned its run's own gate), V-5 (surviving mutations). Delta-9
  (`step20/DELTA9-FIXES.md`) corrects all five: `team.gate` and `team.runs` report what every line knows of a build
  (`commit_state`, `contested_passes`); line diffs limited to the files each comparison reads (a refused start
  3,526 → 927 ms and 59.8 → 0.6 MB at 10 × 45-commit changes; 2,652 ms at 1,000); the carried rule (a source's lines
  carried in a commit with lines of the carrier's own); `team.build.update` returns `team.gate`'s answer. The five new
  tests fail on `22ecc9b4`'s code (4) or pin behaviour the Q9 mutations kill (1); the coordinator added K2b to
  T-TEAM-PART-BACKPORT when the final mutation run left D8-M25 alive (the carried rule had made K2 pass without each
  commit's own comparison).
- Verified on the combined tree (`a5eb9173`, main `4e046164` + delta-9 + the Step 26 follow-up below): unit
  **337/337** (`step20/delta9-on-main-3.log`, load 6–10), team integration **6/6** (`delta9-on-main-int.log`).
  Mutations on the final source: every mutant that runs is caught (82 of 84; D8-M10/M11 run re-anchored as M10r/M11r,
  caught; `step20/delta9/mutations.txt`). The reviewers' scripts replayed against it: `step20/DELTA9-FIXES.md`.
- The acceptance run's own gate stays **unmet**, as recorded: regression-qa is blocked on `present10`'s runtime-overhead
  floor (600 ticks/s; 484–531 at load 9–11), which has not been run at a quiet load on `71349d08`. That is the honest
  unmet gate the issue asks for, not a pass.
- **Closed** 2026-12-16 (#216).

## Step 11\* — Shared QA knowledge base and the GAMO Studio documentation portal (#229) — 2026-12-15

- Built: two groups on the repository's `/doc/` page, **QA** and **GAMO STUDIO**, from Markdown in `qa-docs/`
  (repository root) and `gamo-studio/doc/`.
  - `web/scripts/doc-groups.mjs` builds `web/lib/generated/doc-groups.json` before every site build (Vercel and
    Pages) and in `npm run dev`. Its features:
    - optional front matter: title, label, order, id, an opted-in canonical `source`, `generate`;
    - stable namespaced ids (`#qa-…`, `#studio-…`), with duplicates, bad metadata and unsafe links or sources
      refused;
    - relative links resolved: pages to deep links, repository files to GitHub, pictures copied;
    - local paths and e-mail redacted and counted.
  - Two pages are generated from the repository:
    - the lessons index: all 70 catalogued cases of `audit/defect-history.md`, with the Studio requirement and owning
      Step from `LESSONS.md`;
    - the command index: 119 commands, from the registry-generated `COMMANDS.md` (first written here and in the
      commit as 120: corrected after the review).
  - The roadmap page publishes `ROADMAP.md` as it is.
  - `Markdown.jsx` gained links (hash, site, external; anything else is text). `DocShell` now follows `hashchange`,
    so back and forward work on every doc site. START, REFERENCE, the per-game docs and LINKS are unchanged.
  - Content:
    - QA, 7 pages: overview and standards, lessons, visual and animation, gameplay and balance, time scale,
      performance and audio, the save/regression/release checklist. They include the worked case H-001 (Quadrillion
      Corn's mirrored character → Studio check `T-ANIM-OBSERVE-MIRROR`, verified on the reference, pending on Corn)
      and the add/edit/delete workflow.
    - GAMO STUDIO, 10 pages: overview, architecture and ADRs, roadmap, commands, clock and replay, SDK and adapters,
      assets and animation, QA and scenarios, the editor and MCP (planned), game integration (planned).
  - Root `AGENTS.md`: one rule — reusable lessons go to the shared QA, with the source paths and workflow.
- Verified:
  - `web` tests 8/8 (fixture repository);
  - both builds pass;
  - the browser check, 27/27 on the Vercel build and 27/27 on the Pages build (`/gamo/` base), desktop and mobile;
  - every game export folder in `docs/` unchanged, the same file counts and bytes (`step11s/docs_games_*.txt`).
- Found, not changed (another game's content): two existing Pages chunks from Motorio's design and decision
  documents (commit `69bc4060`) show a `~/Workspace/download/…` path.
- Pushed in `187896ce`; both public sites served the groups by 22:20 UTC. The browser check passed 27/27 on
  `gam0.vercel.app` and 27/27 on `7bvcxz.github.io/gamo` (`step11s/live-*`).
- Independent review (`architecture/REVIEW_STEP11s.md`): met after listed corrections. All four mediums and the lows
  are corrected:
  - the phone shows the chosen page;
  - linked pages that lead out of the folder are refused;
  - the authoring guide works as written: comments, links inside code;
  - no overclaims;
  - front-matter edge cases, wider redaction, the 13 counter-examples, a safe link rule;
  - the tests clean up and run with every build;
  - a stronger browser check: 25 checks, every page, all nine game doc sites.
  Verified: web tests 9/9, the Vercel build's browser check 25/25 (`step11s/vercel2`).

## Step 19 — Time equivalence lab and the accelerated test matrix (#215) — 2026-12-15

- Built:
  - `timescale.list/inspect/run/report` and a versioned suite format (`contracts/timescale-suite.schema.json`). A
    route (a legal, fresh-start scenario of fixed length) is recorded once, stepped. Every cell plays its recorded
    inputs and is compared:
    - tick by tick (the hash, and values of the named dimension paths);
    - in input and event order;
    - at probe ticks, by whole state (the RNG state, event ring and save files the hash does not cover) and by
      presentation (the animation phase);
    - by its tick count (nothing dropped, the game's tick equal to the scheduler's).
  - Divergences are attributed to dimensions. Each dimension is checked as exercised by the baseline.
  - Cells' clock programs at game ticks:
    - speed and mode changes, pauses and draw rates;
    - seeded load (named, left out of the compared input log);
    - a save resumed in another runtime;
    - a stepped visual phase (one tick, one picture);
    - one core at the lowest priority (`taskset` and `renice` over the session's process tree).
  - Measured per segment: the speed (executed ticks over the clock's running time outside pauses and holds), holds,
    debt, ticks, wall and game time, CPU and peak memory of the process tree, and capture costs. The host is recorded
    before and after.
  - Faults that must fail:
    - a wall-clock timer and a wall-clock RNG in the reference adapter (`wall_timer`, `wall_rng`), compared with the
      same faulty game recorded stepped;
    - a skipped tick, compared with the clean baseline.
  - Release claims are decided from the matrix: advertised claims must pass; limitations are measured, never
    claimed.
  - The reference matrix:
    - route `equivalence-route`, 1,210 ticks, nine dimensions;
    - 16 cells across headless, rendered (Xvfb) and Web;
    - 3 faults and 8 claims (6 advertised, 2 measured limitations).
  - `architecture/TIME_EQUIVALENCE.md`.
- Verified: `step19/run3.log` passed 9/9 in one run (integration 2/2, unit 7/7; load 1.6–2.4). `run2.log` had the
  same matrix, all passing, but the test failed on its own summary read (`program` missing from the run's per-cell
  summary, added). Measured in the runs:
  - every cell is equal, with 1,210 of 1,210 ticks and nothing dropped;
  - measured speeds: 20x headless 19.88x, 10x 9.97x, max 55–61x; 20x rendered at a 60 Hz draw 19.87x; one slow core
    19.6–19.7x; 25 ms of load 5.0x;
  - limitations: rendered 20x drawing every iteration 12.5–15.2x; the Web asked for 20x 1.00x;
  - all three faults are caught (timer at 378/398 → cooldown; RNG → rng; the skipped tick at exactly 500 → clock);
  - every advertised claim passes.
  - Mutations, each guarantee removed in turn: core 10/10 (`step19/mutations_unit.txt`) and runs 4/4
    (`step19/mutations_integration.txt`).
- Found while building it:
  - A request's own speed counts only since its anchor, which a hold's end moves, so it read 5.7x for a 20x run.
  - Rendered 20x holds only at a display-rate draw.
  - A free-running 1x capture draws more frames than ticks.
  - Advancing to a game tick hides a skipped tick.
  - The pending-input queue's sequence numbers depend on the order of sending, not on state.
- Independent review (`REVIEW_STEP19.md`): met after listed corrections, no high findings. M-1 to M-5 are corrected
  (`timescale` review corrections), and each correction was removed in turn and caught, 10/10
  (`step19/mutations_review_fixes.txt`). `run4.log` 10/10 in one run. The changes:
  - **Program checks:** segments are read from the clock, and the pause is a live phase.
  - **Low CPU:** a real competitor on the pinned core makes the cell slower: 0.55x.
  - **Physics:** bit-exact every tick through the float fingerprint.
  - **Identity:** each cell's build identity is checked, and the dirty paths are reported.
  - **Exercised gate:** an unexercised dimension fails the matrix, and so do the route's own checks.
- The regression of `cedd5414` found T-SCN-CLI failing on the library's exact list (the new route); fixed.
- Delta re-check: met after listed corrections. Two mediums came from the corrections, both now fixed:
  - N-1: the speed floor failed rendered cells drawing every iteration under load;
  - N-2: a killed harness left its busy loop running.
  The lows are fixed too: N-3 (dirty check), N-4 (keys, now gating), N-5 (step label) and R3 (save files). Each fix
  was removed in turn and caught, 7/7 (`step19/mutations_delta_fixes.txt`). `run5.log` 11/11 in one run.
- Next: the regression of the corrected HEAD, push, close.

## Independent reviews closed: Steps 12–18 — 2026-12-15

Each Step was re-checked by its own reviewer, an agent separate from the builder, until the verdict was met or met after
listed non-blocking corrections. Every listed correction was then applied, and its test failed when the correction was
removed. Reports are appended unedited to `architecture/REVIEW_STEP12–18.md` and archived in
`~/Workspace/gamo-studio-artifacts/step1N/`.

| Step | Final verdict | Corrections | Pushed |
|---|---|---|---|
| 12 Snapshots | delta-4: met after listed corrections | `d84daacf` (a cancel waits for the commit point; held controls from the root) | `a2f698b1` |
| 13 Replay | delta-5: **met** | `4b78f479` (the banner keeps only its own pointer; a claim's owner is live while it starts) | `a2f698b1` |
| 14 Evidence | delta-2: met after listed corrections | `5f663dd3` (unfinished sets swept, media types, the budget's frame) | `a2f698b1` |
| 15 Assets | delta: met after listed corrections | `8fe1a293` | `a2f698b1` |
| 16 Animation | delta-2: met after listed corrections | `72bad0fa` (region-animated and scale-mirrored sprites observed; flicker `max` a share) | next push |
| 17 Content | delta: met after listed corrections, N-1–N-3 fixed first | `2906d53c` (recovery keeps later edits and only writes recover; `next` is a level; a level's scene declares it) | `a2f698b1` |
| 18 Scenarios | delta-2: met after listed corrections | `72bad0fa` (the replay's start checkpoint carries the taint; ticks from the start; the gate's x; three mutants), `e65f07e8` | next push |

- Verified before the push, on the regression of `a2f698b1` (`regress_a2f698b1.log`):
  - unit 177/0 and integration 212/0 over 21 files, one run each, load 2.3–3.7;
  - the regression before it (`4b78f479`) had six failures, all reported with their rerun:
    - four snapshot tests loaded fixture checkpoints without the permission (the new taint rule): the tests were fixed;
    - T-SCN-HANG waited too short for a fixture session: the test was fixed;
    - Web H-4 took 8.1 s at load 3.6–4.0 and passed alone at 1.7.
- Mutation evidence for each correction:
  - `step17/mutations_delta_fixes.txt` (7/7);
  - `step18/mutations_delta_and_step16_delta2.txt` (10/10, with two runs voided because no daemon had started, and their rerun);
  - Step 14 R1/R2 (2/2, in its commit).
- Next: Step 19, then the regression of that HEAD, which closes 16 and 18.

## Step 18 — Scenario Lab: fixtures, legal input and reproducible runs (#214) — 2026-12-15

- Built:
  - A versioned scenario format (`contracts/scenario.schema.json`): start (fresh or a QA checkpoint),
    preconditions, fixtures, tick-addressed legal inputs, an end (predicate, tick bound, wall deadline,
    stall watchdog), assertions (state, events, entities, the game's own save files, a read command's
    answer) and an artifact policy.
  - `scenario.list/inspect/validate/load/run/report/reproduce`.
  - Every run is labelled: natural, accelerated-natural, headless-simulation, fixture-assisted or
    synthetic-unit, from the clock as it really ran. Only legal play is `earned`. A QA checkpoint records
    the fixture controls in force, so fixture help is not laundered through a save.
  - A failing run leaves a package (replay, start, failure checkpoint or why not, report) that
    `scenario.reproduce` plays back.
  - The reference's library has 10 scenarios, data-driven in its adapter (`scenarios.dir`).
  - The game gained a coin cap from its data (`player.wallet_max`, full inventory), and the adapter test
    controls `coins` and `rng_seed`, plus the runner's read-only `files.read`.
  - `architecture/SCENARIOS.md`.
- Verified: unit 3/3, integration 5/5 (`step18/run3.log`; after the regression's fixes, `run4.log`).
  - The CLI alone runs the library; completion is repeatable (same tick 338 and hash).
  - A fixture scenario is refused without `--allow fixture` and labelled fixture-assisted, not earned.
  - The sparkle is earned at tick 360 and not earned when forced at 60.
  - A deadline and a stall end runs.
  - An injected data regression fails completion; its package reproduces the failure tick for tick, and
    after the fix the replay diverges near the exit tick.
  - Mutations: `step18/mutations.txt` holds 12, of which 10 were caught and 2 survived. (This line first said
    "12 caught of 14", which was wrong: Step 18 review F13.) The two survivors, the Step 17 exit-price
    survivor and a check of the package-only reproduction were then caught after strengthening, on an
    uncommitted tree after `c817f2f2` (`step18/mutations_survivors_rerun.txt`, 4/4).
- The regression of the Step 18 commit (`regress_f94ed6c8.log`: unit 159/0, integration 187/2) found two broken
  tests:
  - `evidence14r` did not parse (a quote in a renamed title).
  - `T-WEB-PACKDIFF`'s control edit matched nothing once Step 17 made the speed data, so it passed for the wrong
    reason; it now asserts that the edit applies.
  - Both are fixed and re-run.
- Found by the mutation run: a package did not carry the report it claimed. `scenario.reproduce` read the verdicts
  from the home's run records (unhashed, absent once the package moves). The package now holds `report.json`.
  A play that differs but gives the same verdict is tested as not reproduced.
- Found and fixed while building it: an engine-fixed-step scenario ran stepped, and its label came from
  the declaration.
- Also in this commit: the Step 14 delta re-check's N0 (a full-screen backdrop slowed rendering: now a
  strip) and N1 (event paging skipped an event per page).
- Paused here at the owner's request (2026-12-15); the hourly schedule is stopped.

## Step 17 — Game data, transactional config and content authoring (#213) — 2026-12-15

- Built: the reference game reads its data from `data/content.json` and `data/strings.json` (player
  balance, items, levels with coins, blocks and exits, the landmark asset, the UI words) when it builds a
  scene. Behaviour as shipped is unchanged: every earlier suite passes on it.
  - The adapter declares the files, an annotated schema (roles: id, format, balance, area, asset, ref,
    text; units; typed references; assets; bounds), its own v1 → v2 migration, and `reload: restart`.
  - `content.schema/list/get/validate/diff/plan/apply/revert/migrate/history`.
  - One revision over all files (compare-and-set inside a lock); all files or none, with a rollback that
    restores the exact bytes; undo as a new transaction; dry run; `--allow authoring`; an audit log; hand
    edits never overwritten.
  - `architecture/CONTENT.md`.
- Verified: unit 4/4, integration 4/4 (`step17/run1.log`, `run2.log`).
  - Every change shows in a new session's play (dashes 1→2, no exit with price 4, the cyan landmark in
    the picture, the wall at 412, "GO").
  - A running session keeps its values and is named.
  - The revert is byte-exact.
  - 1/10/20x equal after a change.
  - Mutations: `step17/mutations.txt` (13: 12 caught; the survivor, "the game ignores the exit price", is caught by
    T-SCN-REGRESSION). After the review, 17 corrections, each removed in turn and caught (`step17/mutations_review_fixes.txt`).
- Next: independent review.

## Review corrections: Step 12 delta-2, Step 13 delta-2, Step 14/15/16 reviews — 2026-12-15

- Reviews:
  - **Step 12 delta-2: not met.** A stale-lock race lost 4 writes in 450; NEW-9 and NEW-10 were partial.
  - **Step 13 delta-2: not met.** N1 (high): a tap could not end a hold. Also R1, R2, and M7 partial.
  - **Step 14: acceptance met**, with M1–M5 to fix first.
  - **Step 15: not met.** D1 (high): a re-slice bypassed validation.
  - **Step 16: not met.** The capture checked Studio's own drawing, not the game's.
- Corrected, each with a test that fails without it (TESTS.md, "Review corrections"):
  - a fenced lock token;
  - the exclusive hold aborted with its command;
  - gestures that end a hold, declared by the adapter (tap to continue on the reference banner);
  - one-tick recording starts;
  - fixture guards;
  - hard and home-wide evidence budgets, cancelled captures, occlusion by draw order, redaction in the
    engine;
  - slice-bound validation, rect and path confinement, versions and licences, halos;
  - `animation.observe` of the game's own sprite, reference-render identity, the turn jump, bounded
    exceptions.
- Verified so far: unit 152/152.
  - Targeted suites: replay13r 5/5, snapshot12 23/23 (incl. 3 redesigned), evidence14 10/10, evidence14r 5/5,
    asset15 5/5, asset15r 6/6, animation16 6/6.
  - The full regression and the 50-mutation run are in `regress_corrections_12to16.log` and
    `mutations_review_corrections.txt` (results below when done).
- Known limits, stated:
  - Corn's own placement code is not under test until its adapter reports its draws (Step 27).
  - A press of a taken-back tick reaches event-driven game code twice.
- Next: delta re-checks by the same reviewers.

## Step 16 — Animation Studio: direction, anchors, grip and frame QA (#212) — 2026-12-15

- Built: `animation.define`, `list`, `inspect`, `validate`, `play`, `capture`.
  - A clip declares its kind (idle, walk, action, transition into `next`), the art's facing (the other
    direction is its mirror proxy about the draw anchor), frames with durations in game ticks, a ground
    anchor (the feet line), a draw anchor (or Corn's chest registration), chest and grip points, a tool,
    and residual limits with reasoned exceptions.
  - Validation reads the pixels, not the declarations: feet, height, motion against the declared bob,
    flicker, loop and transition seams, annotations on the body, and the chest found by patch matching.
  - The runner draws the clip itself (`preview.animation`, `preview.state` as its trace).
    `animation.capture` measures every tick's rendered frame against the clip: feet, height, facing from
    the silhouette, the frame shown (by the trace and by the pixels), and the tool's grip. It keeps the
    crops, a 1:1 sheet, a slow-motion APNG and a hashed manifest.
  - `architecture/ANIMATION.md`.
- Verified: unit 4/4 and integration 4/4 (`step16/run3.log` and later runs); mutations 13/13 caught.
  - Corn's real idle, walk and registered idle→walk (read-only), drawn by the engine in both facings,
    stay within the limit derived from Corn's spec.
  - Corn's chest-anchor issue is reproduced as a negative fixture.
  - The cell-rule mirror fails by 32 px.
  - Phases are exact for durations 3/1/4/2.
- Next: independent review.

## Step 15 — Asset Studio: fixed grid, atlas, import and provenance (#211) — 2026-12-15

- Built: `asset.inspect`, `asset.import` (an immutable, content-addressed original with licence, author,
  origin, tags and versions; the source file only read), `asset.slice` (a fixed grid, named rects or a
  manifest; islands cut away on request), `asset.validate` (the project's `assets.json` cell spec or an
  inline one: margins, body height, anchor, islands, fringe, overlap, opaque paper; a report of accepted
  and rejected candidates with reasons), `asset.pack` (deterministic shelves, padding, extrusion, page
  limits, safe mip levels; each sprite mapped to its source hash and rect), `asset.export` (`.import`
  settings, imported by Godot in a scratch project), `asset.preview` (a sprite at real scale in a rendered
  session, its position, size and transparent margins checked against the frame before), `asset.list`.
  Studio never writes a game's assets. `architecture/ASSETS.md`.
- Verified: `tests/integration/asset15.test.mjs` 5/5 and unit `assets15` 5/5. The repository's Quadrillion
  Corn tool icons were used read-only (11 accepted, as their own manifest says; byte-identical outputs
  twice and in a fresh store; the game's file unchanged). A known-bad atlas was rejected cell by cell.
  Mutations: `step15/mutations.txt`. Next: independent review.

## Step 12 delta corrections (#208) — 2026-12-15

- Delta re-check: **not met** (NEW-1 a held GUI button lost across a checkpoint; NEW-2 the L-5 rollback
  capture lost a pending contact; 3 medium, 7 low).
- Corrected:
  - a checkpoint is refused while a GUI control is held;
  - area contacts are refused for every capture (L-5 reverted);
  - a level the build lacks fails at once;
  - checkpoints are bounded under one answer;
  - clock controls are refused during a load;
  - a stale lock is broken by an atomic rename, with a 2 s wait;
  - the process test has a start barrier;
  - queued inputs are compared in order;
  - a load's steps are bounded.
- Verified: snapshot12 21/21; mutations `step12/mutations_fix12b.txt`. `architecture/REVIEW_STEP12.md`.

## Step 14 — Capture and evidence (#210) — 2026-12-15

- Built: `capture.screenshot`, `capture.frames` 1.2 (manifest; paired state; `natural` keeps the draw rate),
  `capture.contact_sheet` (lossless grid), `capture.video` (ffv1/APNG lossless, VP9/H.264 lossy, with the
  encoder found on the machine; refused for an incomplete set), `capture.audio.start/stop` (the game's mix
  before Studio's fader, native), `capture.ticks` (every tick of a range from a replay, step by step),
  `capture.capabilities`, `capture.fault` (test-only). Every frame says what it is of: run, build, game,
  scenario, tick, frame ids, world/UI-to-image transforms, sizes, DPR, window state, the sprites and
  animations on screen with the UI covering them. Gaps and failed reads are reported, never filled; ticks
  versus drawn frames are counted. A run's evidence has a 2 GiB budget; screenshots can be redacted. The
  reference gained a moving landmark (a textured AnimatedSprite2D placed from the tick).
  `architecture/EVIDENCE.md`.
- Verified: `tests/integration/evidence14.test.mjs` 10/10 (pixels checked with ffmpeg as an independent
  decoder; the CLI captures the native window and the Web canvas, verified by hash); together with
  replay13, snapshot12 and observe11: 55/56 then the one fixed (`step14/combined_run1.log`, `run4.log`).
  Gaps, stated: Web audio is not recordable; video carries no sound. Next: independent review.

## Step 13 review corrections (#209) — 2026-12-15

- Review: **not met** (B1 inputs pending at a checkpoint start applied twice; H1 a take-back recorded in
  the wrong order; H2 privileged edits playable without the permission; H3 gestures lost in holds; H4 a
  reused name broke the earlier replay; 7 medium, 9 low). Corrected: the recording is the input schedule
  (each input once; the checkpoint's pending inputs excluded); fixture replays start fixture sessions from
  any start, normal replays cannot carry fixture entries, the runner refuses them elsewhere; gestures wait
  through holds and a taken-back click is released far from every control; names claimed at start, start
  checkpoints verified by hash; a sound tolerance profile stored in the header; tooling content hashes;
  events drained every tick; equality of logs; byte-bounded pages; seek limits; plays stop their sessions.
  `architecture/REVIEW_STEP13.md`.
- Verified: replay13 13/13 (`step13/fix13_run*.log`, `step14/combined_run1.log`), unit 136; mutations
  `step13/mutations_fix13.txt`.

## Step 12 review corrections (#208) — 2026-12-15

- Review: **not met** (B-1 a checkpoint against a wall or floor diverged; B-2 an in-place rewind picked
  up a coin collected in the abandoned run; H-1 tests weaker than TESTS.md said; 7 medium, 8 low).
  Corrected: a floating reference player and a refusal for grounded bodies in contact; every apply
  rebuilds the scene through the game's hand-off; a whole-state check after every apply; a schema for
  checkpoints and a body check in the runner; loads hold the session; a store safe across processes
  (hard link, lock file) with recovery from a complete temporary; the game's save files in checkpoints
  (format 2); event timelines; the HUD as drawn; full precision only for checkpoints; the engine
  version compared; Web persistence limits stated and a Web checkpoint tested.
  `architecture/REVIEW_STEP12.md`.
- Verified: `tests/integration/snapshot12.test.mjs` 17/17 and `replay13` 8/8 together (fix12_run5),
  unit 134/134; mutations in `step12/mutations_fix12.txt` (a first mutation run overlapped a manual
  edit and is kept apart as not evidence: LESSONS.md §4).

## Step 13 — Deterministic replay, input recording and divergence diagnostics (#209) — 2026-12-15

- Built: replays as a start (fresh, or a QA checkpoint kept beside the replay) plus every input as the
  game received it, at its tick (actions, key / mouse / touch gestures through the game's own input
  handling, focus, fixture edits), the canonical hash of every tick with per-field sub-hashes, and the
  game's events; stored atomically with a checksum and a provenance header (source tree, adapter, SDK,
  engine binary, quantum, platform, identity). `replay.record.start/stop`, `replay.list`, `replay.play`
  (new isolated session, step mode or a speed, headless or rendered), `replay.seek` (forward by running,
  back by a fresh copy for a tick-0 replay or an in-place restore for a checkpoint replay, then replay),
  `replay.compare` (first divergence: tick, fields, inputs and events there; first input and event
  differences; build differences; exact or a tolerance profile), `input.gesture`. Privileged edits make
  a labelled `fixture` replay that needs the fixture permission. The reference gained an on-screen DASH
  button (`ui:dash`). `architecture/REPLAY.md`.
- Found while building: inputs applied during a hold were not recorded (a focus replay waited forever);
  gesture positions were not mapped through the window's stretch (clicks missed the button); an in-place
  rewind left 17 pixels of particles different (so tick-0 replays rewind in a fresh copy).
- Verified: `tests/integration/replay13.test.mjs` 8/8 (run4, 131 s, load 3.4; equal at step, 1x, 10x,
  20x headless and 20x rendered; 3,000 ticks at 19.99x), unit 128/128; mutations
  `~/Workspace/gamo-studio-artifacts/step13/mutations.txt`. Gaps, stated: playing into a Web session is
  not tested; no adopted game declares a tolerance profile yet. Next: independent review.

## Step 11 review corrections (#207) — 2026-12-15

- Review: met after listed non-blocking corrections (H-1 unbounded trace and answers over the wire limit,
  H-2 a cost test an always-on hash passed, H-3 a read-only lint that missed 16 of 19 write forms;
  6 medium, 10 low); the Step 10 N-fixes verified with gaps. Corrected: a paged trace ring, runner-side
  bounds on every answer, a same-run cost yardstick, a lint that follows every reference plus a
  with/without-reads behaviour test, `state.keep`, scene generations, refused cursors, home-relative
  paths, caps, an id cursor, deferred reads during scene changes, multi-select, and the N-2/N-4/N-5
  gaps. `architecture/REVIEW_STEP11.md`.

## Step 12 — Snapshots, checkpoints and safe restoration (#208) — 2026-12-15

- Built: QA checkpoints (`snapshot.save/list/diff/load/restore`): a versioned, checksummed document
  (game state through the adapter's `snapshot()/restore()`, the runner's queued inputs and held actions,
  build identity), taken at a tick boundary with nothing committed (also while running), refused with the
  reason in states it cannot represent (holds, barriers, area overlaps, realtime); an atomic store with
  one backup, recovery, migration (format 0 → 1); in-place load with a transactional rollback; restore
  into a new isolated session; another level rebuilt through the game's own hand-off. The reference gained
  restore seams (spawn_coin, spawn_bullet, restore_presentation, end_banner_now, built_at_tick). The
  runner sends JSON at full precision. `architecture/SNAPSHOTS.md`.
- Verified: `tests/integration/snapshot12.test.mjs` 8/8, unit 4 (see TESTS.md). Not exact, stated:
  particles restart after a restore (`restored_particles`). Next: independent review.

## Step 10 delta re-check (#206) — 2026-12-14

- Same reviewer on cadfec38: Step 10 **met after listed non-blocking corrections**; Step 09 delta
  corrections **verified** (#205 closed). Corrected: N-1 triple quotes in strings/comments (gdscan),
  N-2 Studio silences with the volume and never writes the game's mute, N-3 particles tracked as they
  enter the tree, N-4 the first capture of a tick is its evidence, N-5 shader text by syntax, N-6 the
  dead watchdog call removed. `architecture/REVIEW_STEP10.md`.

## Step 11 — State inspection, telemetry and event observability (#207) — 2026-12-14

- Built: a typed, versioned projection declared by the adapter (`studio.json` → `projection`: fields
  with type, unit and class canonical/presentation/wall/diagnostic, redaction, entity kinds, event
  kinds); `state.get` 1.1 (declared paths only, present: false for absent, summary, max_bytes, keep),
  `state.schema`, `state.diff`, `entity.list`/`entity.inspect` (stable ids, pages, totals),
  `events.since` 1.1 (pages, kinds, lost), `events.tail`, `events.subscribe` (a long poll answered by
  the runtime), `runtime.inspect`; reads deferred to the tick boundary (no torn reads); static
  read-only check of the adapter's read functions; `architecture/OBSERVABILITY.md`.
- Verified: `tests/integration/observe11.test.mjs` 10/10, unit 116 (see TESTS.md). Next: independent
  review.

## Step 09 delta re-check (#205) — 2026-12-14

- Same reviewer on 56326820: **met after listed non-blocking corrections**. Corrected: D-1 a mode change
  during an advance is refused (was: the advance never answered); D-2 a pause counts the committed tick
  (was: one tick short, 30/30); D-3 equal-tick order tested; D-4 stated in CLOCK §12; D-5 docs and
  schema; D-6 watchdog tested; G-2 the other-object Callable planted. `architecture/REVIEW_STEP09.md`.

## Step 10 review corrections (#206) — 2026-12-14

- Review: not met (B-1 running frames mixed two ticks — idle consumers a tick ahead; H-1 auto audio keyed
  on configured speed, step mode audible at 248x; H-2 sound 0.36 of wall time at 1x; H-3 CLOCK §7 items
  dropped without a decision; 7 medium, 5 low). All resolved: the tree runs its idle phase exactly in
  tick iterations; auto audio plays only at real time and 1x iterations each run a tick; CLOCK §7
  amended with a recorded decision; presentation conditions checked and reported; source frames across
  captures; shader TIME in GDScript strings linted; the reference gained an idle and a physics tween, a
  music loop and a threaded level load. `architecture/REVIEW_STEP10.md`.
- Next: independent delta re-check of Step 10 (same reviewer), then #206 closes if met; Step 11.

## Step 09 review corrections (#205) — 2026-12-14

- Review: not met (B-1 unbounded degrade debt repaid in a 15,187 ticks/s burst; H-1 resume bypassed a
  tripped fail; H-3 large input batches blocked the runner; 5 medium, 5 low) and the Step 07/08
  corrections verified with gaps. All fixed: a debt bound always exists (degrade drops the backlog past
  it, fail stops at it), resume refused after a trip, inputs inserted by binary search, clock controls
  act during an advance, overload outcome test, phase sweep at 30 Hz, Godot substeps measured,
  capability levels in the probe, the commit storm re-bases again. `architecture/REVIEW_STEP09.md`.
- Next: delta re-check of Step 09 by the same reviewer; the Step 10 review is running.

## Step 10 — Time-aware animation, FX, audio, UI and background systems (#206) — 2026-12-14

- Built: the reference gains fixed-seed particles, a game-time shader pulse (uniform from the tick), a
  shader-`TIME` glow as the control, a 30-tick game-time notice and sound triggers; the audio playback
  policy (`time.set --audio auto|mute|play`, auto mutes above 1x); captured frames carry their tick
  and mark repeats (`ticks_consecutive`, `distinct_ticks`, `repeated_frames`); `architecture/PRESENTATION.md`.
- Measured: under engine-fixed-step presentation follows ticks by construction — the rendered frame at
  ticks 30 and 100 is pixel-identical in step, 1x, 10x and 20x; the TIME glow breaks it (control);
  overhead: 45,338 ticks/s headless, 23,445 with a per-tick trace, 10,490 rendered at draw_hz 60, 868
  rendered drawing every frame.
- Closed: #201 (Step 05), #203 (Step 07), #204 (Step 08) with Korean reports; Step 09 review running.
- Next: independent review of Step 10, then Step 11.

## Steps 07 and 08 — review corrections — 2026-12-14

- Step 08 review (`architecture/REVIEW_STEP08.md`): met after listed non-blocking corrections (2 high,
  4 medium, 5 low) — all applied: an advance counts only its own ticks, hidden time is caught before
  and inside ticks and across a reload, the guard stops a running clock, `time.set` keeps the partial
  tick, effective speed counts running time only, the lint covers frame counters, aliases, inline
  shaders and more.
- Step 07 delta re-check (`architecture/REVIEW_STEP07.md`): Step 07 and Step 05 met after listed
  non-blocking corrections — all applied: event-driven input handlers now get every input (N-1),
  leaving realtime runs no extra tick (N-3), a stop during a cold Web export kills it (N-2).
- Each fix has a test that fails when the fix is reverted (mutation logs in
  `~/Workspace/gamo-studio-artifacts/step08/mutations_fix08.txt` and `mutations_delta07.txt`).

## Step 09 — Fixed-tick scheduler, physics, input timing and no-loss acceleration (#205) — 2026-12-14

- Built: overrun policy (`degrade` / `fail` with a debt bound, `E_CLOCK_OVERRUN` at a tick boundary,
  "nothing was dropped"); seeded workload control; rendered acceleration with `draw_hz` (simulation
  steps and drawn frames reported apart); a fast projectile and a thin target in the reference; the
  probe reports that Godot 4.7 has no script-level physics step; `architecture/SCHEDULER.md` (support
  matrix with measured numbers); CLOCK_CONTRACT §12.
- Measured: the 30 Hz reference at 20x runs 600 ticks/s headless and rendered (rendered: 170 frames
  drawn in 3.0 s, 10.6 ticks a drawn frame); max 59,045 ticks/s; reads during a max advance p95 0.4 ms;
  projectile hit at the same tick in every mode, tunnelling at time_scale 20; realtime under load
  loses time (19.9 ticks/s of 60).
- Found and fixed while building it: a fail policy counted a deficit from before it was set (tripped
  while paused, then let the advance run unbounded); a paced advance from a paused clock reported
  `paused: true` while running.
- Next: commit, independent review of Step 09 (after the Step 07 delta re-check and the Step 08 review).

## Step 07 review fixes (#203, re-check of #201) — 2026-12-14

- Independent review of Step 07: **not met** (B-1 free-running engine-fixed-step clock, H-1 lint blind
  to scenes and bypassed by `time.set`, H-2 census blind to handlers/helpers/inner classes/scene
  connections, H-3 a tap at the first tick after a scene change lost, H-4 Web stop-while-starting
  crash, H-5 three tests that could not fail; 10 medium, 9 low). Step 05 re-check: met after
  corrections. Every finding is fixed or answered: `architecture/REVIEW_STEP07.md` (resolution table,
  the report appended unedited, archive verified 61/61).
- Notable: the H-3 cause was measured with a runner trace — the exit's Area2D signal arrives in the
  next iteration's physics flush, after tick 338 was committed; committed ticks that a barrier or
  hold stops are now undone and re-applied. Realtime reports late inputs instead of hiding them.
- New: `session.verdict`, `input.batch`, the level-2 banner hold (a hold only Studio enforces), level
  art, seeded RNG, game-time autosave, per-home session cap, one Web browser per host.
- Next: delta re-check of Step 07 by the same reviewer, then the Step 08 review.

## Step 08 — Universal game clock and explicit time domains (#204) — 2026-12-14

- Built: exact rational speeds (1/1000x–1000x, decimals, `max`; 0 is a pause) with integer target
  arithmetic shared by gateway and runner; `time.pause`/`resume`/`step` (pause at a final tick
  boundary, resume re-bases, step runs exact ticks and stays paused); an engine-fixed-step advance
  ends paused at its last tick; the committed-tick rule (a re-base never drops a committed tick's
  input edge — a Step 07 defect found while building this); every clock answer reports game,
  requested/effective (segment, window, session) and wall time, debt and guards.
- Time domains: `architecture/TIME_DOMAINS.md` (game, presentation-game, presentation-free,
  wall-guard, wall-operational; 21 consumers incl. audio playback and accessibility policy),
  `gstudio time.domains`; the time-domain lint `gstudio time.lint` (part of adapter conformance)
  with documented exceptions; the audit of every game `architecture/audit/time-domains.md`
  (Motorio's debug speed is `Engine.time_scale`); the SDK guard (`E_CLOCK_GUARD`).
- The reference gained a wall-guard toast (1.5 s of wall time: ~90 ticks at 1x, ~1,800 at 20x).
- Verified: unit 110, integration clock 9 + slice 10 (+ web 4 earlier in the day) on this host;
  mutations: 5 of 7 caught — corrected after the Step 08 review: the first COMMIT mutation was not
  faithful (redone, caught) and "no guard on advance" was not caught (a real gap, fixed as review M-1)
  (`~/Workspace/gamo-studio-artifacts/step08/mutations.txt`).
  `Engine.time_scale = 20` measured: 60.8 game ticks per wall second, a different outcome.
- Next: independent review of Steps 07 and 08, then Step 09 (scheduler hardening).

## Steps 04–07 — 2026-12-14 (status at this commit)

- **Step 04 (#200) typed command registry** — closed with this commit. Review: met after
  non-blocking corrections (0 blocker, 4 high); delta re-check: met after corrections, applied.
  `architecture/REVIEW_STEP04.md`.
- **Step 06 (#202) CLI** — closed with this commit. Review: met after corrections (1 high), applied.
  `architecture/REVIEW_STEP05_06.md`.
- **Step 05 (#201) gateway** — review: not met (BLOCKER: no Web execution point; 3 high). The highs
  and all other findings are fixed here; the Web binding is built in Step 07 and closes Step 05.
- **Step 07 (#203)** — part 1 (native) done: SDK runner with the clock scheduler, the reference slice,
  its adapter, conformance; all native acceptance tests pass. Next: the Web QA build and binding
  (07b), then the independent review.

Verified: unit 103, integration 34 (workspace, isolation, gateway, cli, slice), on this host.


## Step 03 — Studio Workspace, Toolchain, Project Discovery and Isolation (#199) — 2026-12-14

**Done**: `bootstrap.sh` (npm ci from the lockfile + doctor) and `gstudio doctor` (Godot version and
binary hash, Web template hashes, the browser executables Playwright resolves, discovery invariants);
discovery of every project with a deterministic inventory carrying user folders, deploy command,
env knobs and Engine meta keys; explicit adoption opt-in (`gamo-studio/adapters/<id>/studio.json`);
invariants I1–I5, I19, I19b, S1 tied to the repository's own deploy loop (run by bash) and the site
build's `keptDirs`; runs with private HOME/XDG homes, owner-aware cleanup and size budgets; read-only,
hash-verified export templates; session copies from a named commit with build identity; a host-wide
heavy slot with a memory floor; the reference sandbox (`reference/sandbox`, "GAMO Studio Reference
Sandbox") with a reproducible Web export.

**Verified**: clean-checkout acceptance (`tools/acceptance/clean_checkout.sh`) at `3f3cecc2`:
bootstrap, unit, integration, the inventory twice (equal), real user folders unchanged (150 files);
unit 96 and integration 19 at `e2f7c464`. Independent review (not met: 1 blocker, 3 high), fixes
with revert-proven tests (14/14), delta re-check: met after non-blocking corrections, applied.
`architecture/REVIEW_STEP03.md`.

**Next**: Steps 04–06 reviews and closure, then Step 07.


## Step 02 — Independent Architecture Challenge and Design Freeze Gate (#198) — 2026-12-14

**Done**
- Challenge by a separate context with the original requirements, audit, design and spike archive;
  it re-ran four spikes itself (all numbers reproduced): 7 BLOCKER, 9 HIGH, 12 MEDIUM, 3 LOW.
- Resolutions written as two normative contracts — `architecture/CLOCK_CONTRACT.md` (attach point,
  holds with `ticks_while_held`, anchor/debt, batches and barriers, gesture flush and edges,
  engine-fixed-step with its measured leaks and eligibility lint, presentation mechanisms and alpha,
  I/O cadence, environment inputs, "no silent loss") and `architecture/ADAPTER_CONTRACT.md`
  (lifecycle, mechanical census, T-LOOP-EQUIV v2 with a failing control per rule and per hold,
  naming, drift, project manifest, build identity) — plus `DECISIONS.md` (decision log, design
  baseline, finding → resolution), the Steps 03–07 dependency graph and exit criteria (ROADMAP §2),
  strict contract schemas, ADR addenda, threat and risk updates.
- Re-review by a fresh separate context (2 BLOCKER: the attach mechanism was false; hold controls
  could never fail — both measured), corrected; delta re-check: freeze may proceed; closure
  corrections applied. ADRs frozen: 6 accepted, 8 accepted with conditions.
- Spike archive completed with commands; two wrong spike claims corrected; S2a found to have run
  two game instances.

**Open owner decision**: C-15 — who approves deploying a seam commit to a game while that game's own
issues are open (deadline: before Step 27). Until then seams stay on a branch.

**Next**: Step 03 (#199). The pre-gate Step 03/04 drafts in the worktree are reviewed as new work.


## Step 01 — Master Architecture, Capability Model and ADRs (#197) — 2026-12-14 (closed with Step 02)

**Done**
- `architecture/ARCHITECTURE.md`: principles, package layout incl. "simulation", import-level
  dependency rules with a feature table, data ownership incl. settings and Studio config, runtime
  model (session copy, external runner, scene-change re-attach, Web QA build), adapter contract
  (drive the game through its own per-tick/per-frame code; T-LOOP-EQUIV with a bypass control),
  wire protocol, command model, time model (quantum = the game's own unit, modes incl. engine
  fixed step, debt never forgiven, presentation correctness at speed, two input levels, wall
  guards), trust boundaries with their enforcement limits, non-goals, vertical slice (native and
  Web, hard 20x on the reference, negative controls), spikes, version negotiation, migration
  strategy, topology/trust diagram, unresolved choices.
- `architecture/adr/0001…0014` (proposed), `architecture/contracts/*.schema.json` (draft envelope,
  hello, adapter manifest, replay header; compile with Ajv 2020), `architecture/TRACEABILITY.md`.

**Review (separate context)**: `architecture/REVIEW_STEP01.md` — 1 blocker (the first draft let an
adapter bypass the game's frame-loop rules, undetectably), 13 major, 17 minor; all addressed in the
documents; the corrections are verified by the Step 02 challenge, not by a second Step 01 pass.

**Spikes run (throwaway; outputs kept)**: S1 (external runner), S1f (scene reload), S2a (Web QA
build), S2b (scheduler under llvmpipe, Studio-driven capture), S2c (physics) — `architecture/SPIKES.md`.

**Next**: Step 02 (#198) — independent challenge and design freeze.

## Step 00 — Master Roadmap, Repository Audit and Evidence-Based Baseline (#196) — 2026-12-14

Closed with commit `a9fff4c7`; report: https://github.com/7bvcxz/gamo/issues/196#issuecomment-7699384950

**Done**
- Inventory of every Godot project in the checkout (11) and the two document-only folders.
- Six read-only audits: `architecture/audit/` (Corn, Motorio, Momonium + Fun Lab, Popcorn + Windup,
  small games + shared infrastructure — these five cite `path:line`; and a defect history of 70
  cases citing issue numbers and `AGENTS.md` phrases).
- Synthesis and decisions: `architecture/AUDIT.md` (14 findings, reuse classification, Corn open
  issues assessed per gap, non-goals), `CAPABILITY_MATRIX.md`, `LESSONS.md`, `RISKS.md`,
  `ROADMAP.md`, `SUMMARY_KO.md`.
- Measurement tools under `tools/audit/`: `baseline.sh`, `export_baseline.sh`, `census.sh`,
  `web_smoke.mjs`, and two selftests (`baseline_selftest.sh`, `web_smoke_selftest.sh`).

**Verified (measured at `427335f8`, isolated `user://`, detached worktree)**
- Import ×2 + editor load: 33/33. Headless suites: 10/10 projects pass by their own rule
  (nowhere has none), in two runs. Real user dirs: 0 files changed (tool), 0 files or
  directories changed (reviewer's check, covers deletions).
- Baseline inventory, not a failure: Motorio 84–87 test logs leak at exit; three of its files log
  engine errors, two of them their own violated precondition (`architecture/BASELINES.md` §2).
- Web export from source: 22/22; 6 of 11 packs equal the committed pack.
- Web builds in `docs/`: 11/11 start the engine and draw; 0 console/page errors; the smoke
  verdict fails on four deliberately broken builds; the baseline verdict fails on a deleted or
  modified real file and on a mistyped project name.
- Ten load-bearing claims of the appendices re-read against source by the synthesis author.

**Review**
- By a separate agent context (same model, launched by the author session):
  `architecture/REVIEW_STEP00.md`. 2 blocker, 12 major, 12 minor findings; 346 appendix claims
  sampled, 46 wrong. Both blockers and ten of the twelve majors corrected in full, two majors
  (R-6, R-7) in part with the residual stated: tools fixed and re-run, appendices corrected
  (70 changes, Errata per file), synthesis re-issued after the measurements.
- Second pass by the same reviewer: acceptance "met, with non-blocking residuals"; 1 major and
  13 minor new findings, addressed afterwards and **not** re-reviewed (Part A2 of the review file).
- The first draft of this entry claimed the review before it existed. It should not have.

**Not done / not measured**
- No game's browser suite was run in this step. Corn's gate result (20/20, 7,156 s) is
  historical: same day, pre-commit tree, not isolated.
- No native run with a renderer, no memory or frame-time figure, no Android check.
- Claims marked INFERRED in the appendices are unexecuted.
- Native ↔ Web result equality: unverified for every game.

**Decisions recorded**
- Studio never has `gamo-studio/project.godot`; Studio-owned Godot projects go at depth 3.
- Bulk artifacts live outside the repository (`~/Workspace/gamo-studio-artifacts/`), cited by hash.
- No game file, `docs/` file or deployment was changed.
- Two worktrees were created and are kept: `~/Workspace/gamo-studio-wt` (branch `studio-work`)
  and `~/Workspace/gamo-studio-baseline` (detached at `427335f8`, measurements only; it holds four
  modified tracked `.godot` cache files in gunslinger and looproom, by design never committed).

**Next**
- Step 01 (#197): architecture, capability model, ADRs — derived from `AUDIT.md` §3 and §9.

### Checkpoint
```
Current objective: Step 01 master architecture (design only, throwaway spikes allowed)
Completed: Step 00 audit, baselines, matrix, lessons, risks, roadmap
Important decisions: integer-tick clock owned by Studio with per-game quantum; no Engine.time_scale;
  no attach mechanism that needs an out-of-tree include or an autoload in every game (per-game
  choice is OPEN for Step 01; Corn already has an autoload); snapshot != save; evidence in slow/step mode
Files changed: gamo-studio/** only
Tests run: tools/audit baseline x2 (10/10 suites, 0 real-dir writes), export x2 (22/22), web smoke (11/11), both selftests, census
Known failures / blockers: none for Step 01. Corn #188/#192/#193 stay open (gate for Step 27)
Next actions: read #197 again; ADRs for clock, commands, transport, SDK packaging, state hash
```
