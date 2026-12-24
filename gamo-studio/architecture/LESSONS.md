# GAMO Studio — Lessons the repository already paid for

Source: `audit/defect-history.md` (70 catalogued cases `H-001…H-070` with dates, numbers and
evidence pointers; 13 counter-examples `D-1…D-13`), compiled from all 228 issues and the
"실수와 교훈" section of the root `AGENTS.md`. This file is the distilled form: what Studio must
do because of that history, and what it must not do.

The single most important observation: **writing a lesson down did not stop it recurring.**
`pkill -f` killed its own shell four times; the "keep the latest two packs" rule deleted a public
pack again after the lesson was in `AGENTS.md`; `.gdignore`, the chroma reference, cd-relative
paths and `set_process(false)` before entering the tree each repeated (history C.2). Studio's
answer is mechanism — typed commands, gates with negative controls, lints — not more prose.

## 1. Requirements the history imposes (ranked)

Each line: the requirement, the failures behind it, and the step that owns it. Where a
requirement comes from the roadmap's contract and the history only supports part of it, the
"Because of" column says so; nothing here is presented as historical evidence that is not.

| # | Requirement | Because of | Owner |
|---|---|---|---|
| L-01 | **Render-synchronised capture addressed by tick and frame ID**: strictly consecutive sequences (≥10) with gap/duplicate detection, frame hold/step, triggers relative to an input event ("N ms after release") | H-001, H-007, H-008, H-009, H-010, H-011, H-012 | 14 |
| L-02 | **Anchor and direction verified in rendered pixels by something other than the code that placed the sprite**, with per-game landmark definitions and a must-fail fixture | H-001…H-006 | 16 |
| L-03 | **A private storage namespace per run** (user files, backups, settings, browser storage); no test or tool can reach developer or player data | H-013, H-014, H-015; measured again in this step (`BASELINES.md` §2: an unisolated gate wrote to the real Corn user dir, the isolated baseline did not) | 03, 05, 12 |
| L-04 | **Explicit time domains** — game ticks, presentation, wall — with one rounding rule and documented long-frame, hidden-tab and pause behaviour | H-021, H-022, H-023, H-026, H-027, H-028 | 08 |
| L-05 | **Equivalence across frame slicing and across speed** by state hash at matched ticks; waits, caps and budgets expressed in ticks, not seconds or event counts | Slicing, rounding and tick-denominated budgets: H-020, H-023, H-024, H-025. Equivalence *under a speed multiplier* is a requirement of #196; no historical case records such a divergence (no game has run that way yet) | 09, 19 |
| L-06 | **Signal-level oracles with a mandatory negative control**: pixels, audio output samples, post-GC memory; every gate proven to fail on a known-bad build | H-002, H-043, H-061, H-062, H-064 | 14, 21 |
| L-07 | **Environment envelope and tri-state verdicts**: load, memory, renderer with every result; PASS / FAIL / NOT-MEASURED(reason); first attempt preserved; no silent retry, no silent skip | H-029, H-031, H-032, H-033, H-046 | 21 |
| L-08 | **Suite integrity**: engine/script/console errors fail the run; leak warnings are counted and a new one fails; test inventories are discovered, not hand-listed; removed or skipped checks are reported; CI state is read | Errors and inventories: H-058, H-059, H-060, H-070. Leaks: root `AGENTS.md` lessons of 2026-07-21 ("leak 경고도 실패와 동일하게 처리한다") and 2026-11-01 (a suite failed on 343 leaked ObjectDB instances), not in the H-catalogue. At this baseline 84–87 Motorio test logs already leak, a different set per run (`BASELINES.md` §2), so the rule can only be "no new ones" until the game fixes them | 21, 26 |
| L-09 | **Safe reset, snapshot and migration**: write-gate before erase, storage-settled confirmation, fresh-state hash equality, in-memory state cleared on a new game, world-generation fingerprint tied to the schema | H-016, H-017, H-018, H-019, H-020. Kill-and-reopen tests are required by #208, not by a recorded case | 12 |
| L-10 | **A check must not validate a result with the function that produced it** (the general form of L-02 and L-06); the independent QA role does not reuse the implementer's helper | H-002, H-061, H-062 | 16, 20, 21 |
| L-11 | **Asset ingestion gate with provenance**: alpha histogram, background/chroma, cell bounds vs manifest, bleed, seams, baked layers, scale class, blend mode; pack audit (contents, size delta, font coverage) | H-034…H-040 | 15 |
| L-12 | **Render and memory telemetry per layer**, with single-feature A/B: calls *and* objects, redraw counts, GL id creations, heap including backing stores | H-041…H-045 | 11, 21 |
| L-13 | **Release gate on the shipped artifact**: cold open from the bare entry point, `version.json` → pack bytes exist, pack built from the tagged source, "not yet propagated" told apart from "wrong" | H-047…H-051 | 26 |
| L-14 | **Gesture-complete legal input**: a finger is touch + emulated mouse, press + release, sometimes cancel; one gesture must produce one action; both event and polling paths observed; never a direct handler call as proof | H-052…H-057 | 07, 18 |
| L-15 | **Seeded scenarios, seed sweeps and long-horizon legal play**, with the bot's observations verified before its measurements are believed | H-018, H-030, H-032, H-063 | 18, 22 |
| L-16 | **Typed job control and transactional tooling**: PID-scoped kill, per-run log files, exit codes preserved, edits that report their match count, explicit commit scopes | H-065…H-069 | 05, 06 |
| L-17 | **Measurement must not change the thing measured**: capture and telemetry are accounted for, switchable, and never inside a timed input; observation cost is not carried by the product | H-045, D-4 | 11, 14 |

## 2. What the history says not to generalise

| # | Counter-lesson | Source |
|---|---|---|
| N-01 | A forced common sprite normalisation made art worse; scale by category, not one rule for every pose | D-1 |
| N-02 | Problems that look alike need different answers (three terrains, three tiling solutions): count before abstracting | D-2 |
| N-03 | "Technically better" art was reverted on the owner's word; automated scores cannot approve replacing established art — show comparisons first | D-3 |
| N-04 | Time policy is a per-game design decision (no offline progress in three games; Popcorn's hold follows the finger). A universal clock hosts policies; it does not impose one, and it never rescales a human-timed window | D-6 |
| N-05 | A schema bump is right in one game and wrong in another (CDN can serve an old build for ten minutes) | D-7 |
| N-06 | Anchors differ by game and by frame, with documented legitimate motion; one landmark definition does not fit all | D-8 |
| N-07 | Filters and thresholds are contextual (NEAREST for tiles, mipmapped linear for minified characters; budgets grow with content) | D-9 |
| N-08 | Neither "retry" nor "skip under load" is a safe blanket policy; both fixed-state and long-session measurements are needed | D-10 |
| N-09 | "Fair" generic scheduling cost −42% sales; order can be part of a game's economy | D-5 |
| N-10 | One function answering two questions broke both; sometimes the same check belongs in two places | D-11 |
| N-11 | Some properties cannot be shown by real play and belong to simulation tests; some traps are only found by a bot that buys like a player. Record which layer proves which property | D-12 |
| N-12 | The shared engine and loader cannot be patched per game (Web audio buffers, bus limits); games mitigate individually | D-13 |

## 3. In-repository precedents worth absorbing rather than reinventing

| Precedent | Where | Use in Studio |
|---|---|---|
| Chunk-independence tests (same world whether time is cut at 16/17/1000/95000 ms) | Momonium `tests/unit/sim/test_simulation.gd`; Popcorn `test_negative46`, `test_factory_rules.gd` | The shape of the Step 19 equivalence suite |
| Strict judge with must-fail fixtures (`--selftest`) | `quadrillion-corn/tests/run.sh` | Every Studio gate ships its negative control |
| Consecutive-frame recorder keyed by `Engine.get_frames_drawn()` in the render task | `quadrillion-corn/tests/e2e/visual_lib.mjs` | Core of the Step 14 capture pipeline |
| Interpolation on/off A/B kept as a permanent fixture | Corn Step 07\* | "The control must be visibly bad" pattern |
| Audio output tap in an AudioWorklet; onset timing via `getOutputTimestamp()` | Momonium `tests/e2e/lib/audio_tap.mjs`, Fun Lab `onset.mjs` | Step 21 audio gate |
| Events carry their own tick | Corn (H-028 fix) | Step 11 event stream contract |
| Pause reasons as a set ("hidden", "focus", "manual") | Popcorn `PopClock`, Windup `GameClock` | Step 08 clock: add a `studio` reason instead of overloading one flag |
| Verdict vocabulary `OK / FAILED / BLOCKED / TIMEOUT / INVALID` | `motorio/tools/agent/body.gd` | Step 04 status envelope |
| Bench hash with the rule "write why the hash changed beside the new hash" | Momonium `tools/bench`, `budgets.json` | Step 19/21 baseline policy |
| Blind play with an independent rater in a sandbox | Windup `tools/blind` | Step 20 role separation, Step 22 |
| Deploy wrappers' guards (publish pack retained, nothing outside the game's folder changed, pack free of `tests/`) | Momonium, Windup, Popcorn `tools/deploy.sh` | Step 26 release gate |

## 4. Lessons Studio's own development paid for

- **2026-12-15, Step 12 corrections — a mutation run is a lock on the files it mutates.** A background
  script applied each mutation to a source file, ran a test and wrote the original back. While it ran,
  I started a hand mutation of `adapter.gd`, backed the file up and restored the backup. The backup was
  taken while the script had one of its own mutations applied. Three things followed. Its log said "not
  caught" for mutations its own tests catch. It said "caught" for the wrong reason (a whole-state
  check the script had disabled at that moment). And a probe of mine reported `exact: true` for a
  restore that was not exact. Nothing was committed from it. The log is kept as
  `step12/mutations_fix12_contaminated.txt`, beside the clean rerun. **Rule:** while a mutation run is
  active in a worktree, nothing else writes that worktree's source — not a hand mutation, not a fix.
  Read an unfinished log as unfinished: the log ends with the run's closing `uptime`, so a log without
  it is still being written.
- **2026-12-15, Step 14 delta — a test file that does not parse is one line among hundreds.** I renamed a
  test's title after its last run and put an unescaped apostrophe in a single-quoted string. The full
  regression reported `✖ tests/integration/evidence14r.test.mjs` once, while 255 other lines said `✔`. The
  file's five tests never ran, and nothing else said so. It was caught only by reading every `✖` line.
  **Rule:** after any edit to a test file, run `node --check` on it before calling the change verified. A
  regression summary counts failing files as well as failing tests (`grep -c "^✖ tests/"`).
- **2026-12-15, Step 18 — a label from the declaration is not evidence of what ran.** `scenario.run`
  started every session in step mode and only set the speed. An "engine-fixed-step at 1x" scenario
  therefore ran stepped, and was still labelled `natural`, because the label came from the scenario's
  own declaration. Caught by a stall test that should have stalled and did not. **Rule:** provenance is
  read from the system as it ran (`time.state`), never from the request.
- **2026-12-15, Steps 13 and 16 deltas — targeted tests before a commit are not the unit suite.** Two
  commits added game code that the adapter's manifest did not declare: a new frame-loop function, and three
  members the adapter reads. Each fix was proven by its own tests and mutations, and the census and seam
  tests went red unseen until the next unit run. The unit suite takes about a minute. **Rule:** run
  `npm test` (the whole unit suite) before every commit, besides the targeted tests. A change to the
  reference game or its adapter also needs its `studio.json` declarations in the same commit.

- **2026-12-15: a test that writes the game's data shares the worktree with every other test.** The Step 16
  animation test applies a landmark change to the reference's `content.json`. I started it while a Step 18
  run was going in the same worktree, which can give a session another source tree mid-test. Stopping it
  then left the change in place, because its `finally` revert never ran. **Rule:** a test that writes the
  reference's data runs alone in its worktree, like a mutation run. After stopping one, check
  `git status -- reference/sandbox/data` and restore it before anything else runs.

- **2026-12-15: adding to shared data breaks the tests that list it, and a targeted run of the new feature does not
  see them.** Step 19 added a scenario (`equivalence-route`) to the reference's library. Its own runs passed,
  including T-SCN-LIBRARY, which plays every scenario. T-SCN-CLI asserts the library's exact list and failed in the
  next full regression. **Rule:** a change that adds to a library, a manifest or a registry runs the whole suite of
  every feature that reads it, not only the new feature's tests (`grep -rl` the directory or the list's name in
  `tests/`).

- **2026-12-15: a process started under `timeout` cannot be SIGKILLed through `timeout`.** Step 19's low-CPU
  competitor ran `taskset … timeout … sh -c '<loop>'`. Killing the returned pid stops `timeout`, which cannot pass a
  SIGKILL on, so the loop would have run until its watch noticed. The first version had no watch at all: a SIGKILLed
  harness left the loop at 98.7% of a core (delta N-2). **Rule:** a helper process Studio starts runs in its own
  process group, is stopped as a group, watches the pid that started it, and has a hard lifetime. A test kills the
  parent and checks that the whole tree is gone.

- **2026-12-15: "run the suite before every commit" is not enough when the commit does not wait for it.** A command
  ran `npm test`, printed `fail 1`, and went on to `git commit` in the same line (`d96160e5`). The failure was a
  feature module exporting helpers (T-REG-COV). **Rule:** chain the commit on the suite's exit code
  (`npm test && git commit …`), or read the result in one call and commit in the next.

- **2026-12-16: a planted defect's commit message is part of what the reviewer sees.** Step 20's acceptance gave an
  independent QA agent a packet that withheld the author's notes, but the build it reviewed was a commit whose subject
  said "deliberately broken"; the agent saw it while creating its worktree and disclosed it. Its verdict rested on
  measurements, so the run stands, but the packet's withholding was undone by `git log`. **Rule:** a commit put under
  independent review carries a neutral subject that states the change, not its purpose or its flaws; anything that
  would hint at the answer goes in the author's notes, which the packet withholds.

- **2026-12-16: a flag that exempts a change from review must be checked against the change, not taken from whoever
  sets it.** Step 20's `trivial: true` skipped every independent role on the author's word; the independent review
  passed a high-risk code commit through its own gate with it (H-1). The same review found the author could reject the
  QA's blocker and so pass the gate (H-2). **Rule:** any input that lowers a gate's bar (trivial, rejected, waived,
  quarantined) is either verified from the artifact itself (the commit's diff) or decided by someone other than the
  author, on the record.

- **2026-12-16: a JSON record that several commands read, change and write needs a lock, even when each command is
  quick.** Step 20's team run records were rewritten without one; in two of four races a QA's failing review and its
  blocker disappeared and every caller got `ok: true` (H-3). The repository already had a lock (`withLock`). **Rule:**
  every read-modify-write of a shared record goes through `withLock`, and a test fires the writers at once and counts
  what survived.

- **2026-12-16: a pass that exempts a change from review vouches only for what it examined.** Step 20 checked a
  trivial change against its own diff, and the delta-2 re-review passed, with no review, the build that shipped a
  failing commit: one docs commit on top of it (R-1). The check was right about the diff and silent about everything
  the build contained. **Rule:** say what an exemption vouches for, and refuse it while anything it does not vouch for
  (here, an ancestor with an unfinished review) is open; treat a damaged or missing record of that review as open, not
  as absent (R-2).

- **2026-12-16: an integrity check that spans two files needs an order of writes and a reader that knows the window.**
  Delta-2 added a journal behind each run record but wrote the record first and the journal second, with readers that
  took no lock: honest reads were refused as tampering, a start skipped the run being written and opened a second one,
  and a torn journal line bricked a run (R-3). **Rule:** write the evidence first (journal), then the thing it vouches
  for (rename); a reader that sees the evidence ahead waits under the writer's lock before calling it tampering; a dead
  writer's half-done write is completed or ignored explicitly; and a test holds a write half-done while another
  process reads.


- **2026-12-16: a verdict belongs to the build it was given on, not to the run that gave it.** Delta-3 let a passed run
  vouch for every commit it had reviewed: a run failed on F, moved to its fix G and passed there, and then F's docs-only
  child — which holds F without G — passed as trivial, and `team.runs {commit: F}` said F passed (delta-3 re-review
  N-1). It was the ordinary fix flow, not an attack. **Rule:** key an acceptance by the build (commit or tree) it was
  given on; every other build a run touched stays open until a build that holds it and what the run passed with it is in
  the ancestry; and a view of one commit reports that commit's state, not the run's.
- **2026-12-16: one definition of "the same change", used by every rule.** `team.run.start` matched a rebase by patch;
  the ancestry check and `team.runs` matched by commit or tree, so a routine rebase with a docs commit on top passed
  with no review (N-2). It had been stated as a limit, for cost; the cost was the wrong diff — a patch id for every
  commit (9.7 s over this repository) where the files each commit changes (0.11 s) rule out almost every pair first, as
  git's own `--cherry-pick` does. **Rule:** when two checks define the same relation differently, the weaker one is the
  hole: make it one function; and measure the cheap prefilter before calling a check too expensive.
- **2026-12-16: a pointer between two records is trusted only when the other end checks and points back.** A run
  marked `superseded_by` a successor that a killed start never wrote was released by one file forged at that name
  (N-3); a forged legacy record could also lend a false patch id to a commit another run held. **Rule:** a link counts
  only when its target is a record the journal saw and names the source in return; facts are read only from records
  that check.

- **2026-12-23, Step 29: a state that is equal to the bit is not a picture that is equal.** Every comparison of a restored session with the
  one that went on said "equal", in Corn for a whole step and in Motorio through its first review, because every comparison looked at the
  state. The reviewer looked at the screen: 227,078 of 230,400 pixels of Motorio were another picture at the restored tick, and its fog
  stayed another one for good. **Rule:** a claim about a restore, a rewind or a speed names what was compared. When people will look at the
  result, compare pixels too: at the tick, one tick on and some seconds on.
- **2026-12-23, Step 29: a second pilot is worth it for what does not fit.** Nothing of Corn's adoption showed that the runner's tick ended
  between the engine's two callbacks, because Corn has an integer tick of its own. The first game whose rules run in `_process(delta)` had
  every hash taken in the middle of a tick. **Rule:** a mechanism proved on one game is proved for that shape of game. Say which shape, and
  choose the next game because it is another one.
- **2026-12-23, Step 29: a speed measured beside other work measures the other work.** The same commit ran a crowd at 9.7x at a load of 26 to
  45 and at 19.8x at a load of 2, with equal states both times. **Rule:** a speed check waits for a quiet machine and writes the load beside
  every number; the failed run stays beside the repeated one; equality is never excused by load, because it does not depend on it.

- **2026-12-23, Step 30: eight adopted games find what two could not.** Two pilots had left the SDK with a clock, a checkpoint and a matrix that
  passed for both. Six more games found a finger nobody pressed again after a restore, a window of 64 by 64 pixels in every headless session,
  a scene whose list and dictionary were one before a checkpoint and two after it, and a game with a page of its own that could not be
  opened on the Web. Each looked like a defect of the game until the game's own loop was run beside the session. **Rule:** an adoption compares
  with the game run by the engine alone (`plain_play.gd`), first; only what differs there is Studio's.
- **2026-12-23, Step 30: "nothing yet" is not "not part of it".** The digest of a script's other variables was asked once which of them hold
  plain values, at the first tick. One that held nothing then was left out for good, so a choice made a minute later was in no state hash, and no
  matrix could have noticed. **Rule:** what a hash leaves out is named, with its reason. A test sets every kind of value it skips and sees
  the hash move.
- **2026-12-23, Step 30: a restore compared by the fields one named finds what one thought of.** Momonium's checkpoints were compared by the hash, by every
  variable of the island and by the view's named fields, in three situations, and all were equal. The independent review found eight situations,
  by hand and by a random hand, where another game came back: a tutorial step, a tile asked for once, a schedule open. None was in a named field, so every
  comparison said "equal", and after the first Momo's stroll no checkpoint could be restored at all, though each had been saved without a word.
  **Rule:** what is not carried is asked about whole (`carry.look`), and what may differ is named, not what must be equal. A checkpoint that cannot be put
  back is refused when it is saved. Situations are chosen by a seeded hand as well as by the author.
- **2026-12-23, Step 30: a test nobody has seen fail is a sentence.** Seventeen of twenty-three changes the review took out were noticed by no test, among
  them one whose test was said to guard it. Written again, one of the new tests still passed without its change: the move it was about had never been in the
  game when the tick was taken back. **Rule:** every answer to a finding is taken out once in a worktree of its own, and the test named for it is seen to
  fail; the list is kept beside the evidence (`step30/mutations.log`).
- **2026-12-23, Step 30: an empty answer is taken for "there is nothing".** The first random hand asked each game what lies on its screen, was told "0" by six
  adapters that wanted a kind named, and tapped about for an hour with every run passing. Nobody would have noticed; a script of mine that needed one
  button did. **Rule:** a question an adapter cannot answer is an error, never an empty list; and a tool that measures says how much of what it was
  meant to do it did ("on what is listed: 41 of 93").
- **2026-12-23, Step 30: two jobs of one's own are "another session" too.** Four tests of Step 29 failed because my own Web comparison held the one
  browser and my own acceptance run held the processor. **Rule:** what needs the browser or the clock runs alone, one line in one queue; what is
  only read or compared may run beside it.
