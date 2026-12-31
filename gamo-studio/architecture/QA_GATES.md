# GAMO Studio — Quality gates: suites, statuses, regression, performance, audio and defects (normative, Step 21)

A game's quality gate is a set of **suites** of **checks**. Each check cites the requirements it covers, says which
changes select it, and runs through the same commands a user has. A gate run records every check with one of five
statuses, kept apart, and with its evidence. Defects found by a run carry everything needed to reproduce them, and
close only with a root cause and a permanent regression check. Commands: `COMMANDS.md` (`qa.*`). Contract:
`contracts/qa-suite.schema.json`. Tests: `TESTS.md` Step 21. Evidence: `~/Workspace/gamo-studio-artifacts/step21/`.

**When.** A whole gate runs at a batch checkpoint and before a release, not at every step. The root `AGENTS.md`
("검증의 박자") says when, and wins over anything here that reads otherwise. An ordinary step runs the fast lane
(`tools/lane/README.md`), whose statuses are its own: what ran out of time is `timeout` there and `blocked` here (§4),
and passed in neither.

## 1. Where a gate lives

| File | Where | What |
|---|---|---|
| `requirements.json` | the adapter's `qa` folder (`studio.json` `qa.dir`) | what the game must do: id, text, risk, source |
| `suites/<suite>.json` | same | one suite: its kind and its checks (`contracts/qa-suite.schema.json`) |
| `quarantine.json` | same | quarantined checks: owner, reason, start and expiry |
| `lane.json` | same | no suite: which checks a change asks for in the fast lane, and what the batch checkpoint runs (#307) |
| local suites and requirements | `<Studio home>/qa/<project>/` | the same files, for local or experimental checks (as scenarios and timescale suites have) |
| runs, baselines, defects | `<Studio home>/qa/<project>/{runs,baselines,defects}/` | reports and artifacts; this host's baselines; defect records |

`qa.discover` reads all of this, checks it (schema, unique ids, known requirements, a way to be selected, a valid
quarantine), and answers with:
- the suites and checks;
- the coverage: requirement to checks, and the uncovered requirements;
- the quarantine and its revision;
- every problem;
- given a change, which checks it selects and why.

A gate with problems does not run (`E_SCHEMA`).

## 2. Suites and checks

**Ten kinds** of suite: unit, functional, real play, visual, time, save, regression, performance, audio, release.

**What every check declares:**
- `requirements` it covers;
- `required` (default true: it decides the gate);
- selection: `always`, `paths` (globs over the game's files), `kinds`, and `risk` (a change at that risk or higher);
- a `timeout_s`;
- a `type` with its `with`:

| Type | How it runs | Passes when |
|---|---|---|
| `scenario` | `scenario.run` (its runtime, mode, speed, repeat) | the scenario passes, the same in every repeat (or fails, when `expect: fail`) |
| `timescale` | `timescale.run` (some cells; faults off unless the caller allows fixtures) | every cell equals the stepped baseline; a subset of cells does not decide the suite's release claims, and the report says so |
| `animation` | `animation.define` (the clip, into the run's home), then `animation.validate` (pixels) or `animation.observe` (the game's own sprite, tick by tick, in a rendered session at the game's viewport) | the frames, pixels, timing and placement are the clip's |
| `content` | `content.validate`, then invariants over the data: `get`, `count`, `sum … of`, `add`, a literal, `times`, per element with `each` | the schema holds and every invariant holds; a missing value fails, never skips; an `each` over an empty array fails unless `allow_empty` (review F11) |
| `save` | checkpoints (`snapshot.save` at ticks, `snapshot.restore` in a fresh session, both continued); the game's own save carried across a boundary; `moments`, what the state says at a checkpoint | the restore is exact and continues identically; the carried paths are the same the tick before the save and once loaded; the moment that the title names is there |
| `perf` | §6 | every budget holds and nothing regressed against this host's baseline |
| `audio` | §7 | every audio check holds |
| `godot-script` | the game's own test script, headless, in an isolated session copy (excluded files kept, private user dirs), until it quits itself; `timeout_s` bounds it (Step 29: it had a frame limit, and Godot ends a script there with exit 0, so a test that failed later passed). A script error ends the function it happens in, so such a script seldom reaches its `quit()`: it has failed, and is ended five seconds after the error | exit 0, no script or engine error, no leak |
| `export` | the game's Web preset exported from an isolated copy | the export succeeds and the pack holds none of the forbidden paths (one written `res://…` stands at the game's root), under its size and time bounds |
| `command` | one **read** command of the registry | every expected result path holds |

A `save` carry is read twice: the tick before the save (found by a first play), and once the load completes. A save
and a load can finish within one tick, because a scene change is a barrier; reading both after the save would compare
loaded values with themselves.

## 3. Selection and coverage

**Selection.** With no change given, every check is selected. With a change (paths, kinds, risk), a check is selected
by any of the following, and the run records why:
- `always`;
- a path glob it matches;
- a kind it shares;
- a risk at or above its own.

An unselected check is reported as `not-run`, with the reason, and is counted apart (`not_selected`). A rerun
(`rerun_of`) selects exactly the checks that did not pass in the run it names.

**Coverage.** Each requirement's status in a run is the worst of its selected checks, or `not-run` when none was
selected.

## 4. Statuses: never merged

| Status | Meaning |
|---|---|
| passed | the check ran to its end and its verdict holds |
| failed | the check ran to its end and its verdict does not hold: a product defect, or a regression |
| blocked | the check could not finish for reasons outside the game: the runtime failed, a timeout, a host too loaded to measure, a check the gate may not run (a write command) |
| not-run | selected but not run (cancelled), or not selected (counted separately) |
| unsupported | the game, runtime or host does not have what the check needs (pixels in a headless session, no gateway to run a script) |

**The gate.** Its status is the worst status among the selected, required checks: failed > blocked > unsupported >
not-run > passed.
- An optional check is reported and never decides.
- Nothing selected is `not-run`, never `passed`.
- The counts of every status are reported side by side.

**Error and exit code per gate status** (ADR-0011):

| Gate status | Error | Exit code |
|---|---|---|
| passed | — | 0 |
| failed | `E_CHECK_FAILED` | 1 |
| unsupported | `E_UNSUPPORTED` | 3 |
| blocked | `E_RUNTIME` | 5 |
| not-run | `E_NOT_RUN` | 7 (added to ADR-0011 in Step 21: a timeout said the wrong thing; review F12) |

Whatever the status, the full report is in the error's details.

**No silent retries.** A check runs once per run. A rerun is a new run that names the first (`rerun_of`), beside it:
it never overwrites the first, and the first run's gate keeps its verdict.

**Quarantine.** A flaky check can be quarantined with `qa.quarantine.set`:
- by name, with an owner, a reason (10 characters or more) and an expiry at most 30 days after the start;
- starting today or earlier, and ending within 30 days of today: a hand-written entry dated in the future is a problem,
  and an entry is in force only between its start and its end (review F4);
- against the revision of the quarantine file the caller read (`E_REVISION` if it changed);
- dry-runnable, and an authoring command.

What quarantine does:
- the check still runs and is reported with its real status;
- while the quarantine holds, its failure or block is listed under `quarantined` and does not decide the gate;
- once the quarantine has expired, the check decides again and the reason says so;
- `qa.quarantine.clear` ends a quarantine early.

## 5. Evidence and comparison

**What a check's result carries:**
- its status and reason;
- its evidence: the build (commit, what of it is not committed, `conformance`, `release_eligible`), the scenario and its runs, the
  seed and provenance, the tick, the replay and the failure package, the frames, expected and actual;
- its metrics;
- its artifacts, each with path, size, kind and SHA-256, copied into the run's folder;
- the load at its end.

**What the report adds:** the host (machine, CPU, cores, memory, load at start and end), the gate, the requirements'
statuses, and each suite file's hash.

**What a passed gate does not say, the report says** (Step 32, the final audit's H3 to H5 and L3; T-QA-STANDS-ON):
- `left_out`: the required checks of the whole gate that this run did not run, those of suites it was not asked for included;
- `uncovered`: the requirements that no check covers (Motorio's gate has two: `REQ-ANIMATION`, `REQ-WEB-RUNS`);
- `build.conformance`: whether the adapter was seen live on this game with this SDK. On a stale one the checks are judged as they are, with a warning;
- `build.release_eligible`, and `not_eligible` with why it is not: something is not committed (the game, Studio, or the adapter's folder, where the gate itself
  lies), the adapter is stale, or the checkout changed meanwhile. `release.verify` wants it `true` and `left_out` empty;
- `build.moved`: a gate runs check after check on the checkout as it lies, for an hour or more. After every check it is asked again whether what is committed of the
  game, Studio and the adapter's folder, and every uncommitted file there, are what they were before the gate was read, and whether the check's sessions ran that tree
  (`source_trees`) with the adapter and SDK the gate had found; if not, the checks did not judge one build, and the
  run decides no release and verifies no defect, though the change was put back (T-QA-MOVED). The recheck of the final audit had passed a commit with a known bug
  that was mended on disk while the gate ran. Not seen: a file that is changed and put back within one check and is not the game's, the adapter's
  or the SDK's (a scenario, a suite, Studio's own code), and any such change within a check that starts no session itself (`unit`, `web-export`, `command`).

**The report is sealed** (review F3):
- written once and read-only, with the SHA-256 of its canonical body inside it and in the project's journal of runs
  (`runs.jsonl`);
- a report that changed, was copied over another, or is not in the journal is refused wherever it is read:
  `qa.report`, `qa.compare`, `qa.baseline.set`, and a defect's failing or passing run;
- this does not stop someone who rewrites the journal too: git and the audit log are the defence there.

**Measuring checks run alone** (review F7): with `parallel` 2–3, perf and audio checks run after the others, one at a
time, so no other session shares the host while they measure (`ran_alone` in each result).

**Commands:**
- `qa.report --verify` hashes every artifact again and names any that is missing or changed;
- `qa.reproduce` plays a scenario failure back from its package (`scenario.reproduce`), or runs any other check
  again, and says whether the verdict repeats;
- `qa.compare` compares a run with another run (regressed, fixed, unchanged) or with the baseline;
- `qa.baseline.set` keeps a run's passing checks, with their performance figures and the host they were measured on.

## 6. Performance

A `perf` check plays a scenario's legal inputs in a session, by default rendered at 1x. (It, a `save` check and an `audio` check send
them as `scenario.run` does, in the scenario's order, each with its kind and hold: `batchInputs`.) After warm-up ticks it
records `ticks` ticks with the runner's `perf.start`/`perf.stop`.
- **Per frame:** the frame's wall duration.
- **Every 30 frames:** the engine's counters (process and physics time, nodes, objects, draw calls, objects and
  primitives drawn, texture and video memory, static memory).
- **Beside the recording:** the CPU time and peak resident memory of the session's process tree.

**Measured:**
- frame time p50, p95, p99 and max, and FPS at p50 and p5;
- process and physics time p95;
- the most nodes and objects; draw calls and primitives at p95; texture and video MiB;
- CPU in cores; resident memory of the session's process tree at the start and the end of the window, and its peak,
  sampled every 250 ms over the window (`rss_mb_peak`); the largest process's own peak since it started, startup and
  import included, is `rss_mb_process_hwm` (review F6);
- the frame times include every frame of the window, the frames of a hold too (a level hand-off runs 255 short frames
  at one tick on the reference): a mean FPS above the median is that;
- startup: from the request to a ready session with its inputs scheduled.

**Soak:** an optional run of `soak_ticks` more ticks at max speed, measuring node and memory growth.

**Judged:**
- **Budgets**, each `ok`, exceeded, or unmeasured when the runtime has no such counter (a headless run draws nothing).
  A manifest declares at least one; when none could be measured, the check is `unsupported`, not passed (review F5).
- **The baseline.** Compared only when it is of the same machine, CPU, core count, engine, runtime and renderer, and
  both loads are under the bound. A metric that worsens by more than its tolerance (default 25%) is a regression and
  fails the check.
- **The load bound** (default: the core count). A 1-minute load above it **blocks** the check: a measurement of an
  oversubscribed host is not a measurement of the game.

**Startup and export:** the export check records the export's wall time and pack size against its bounds.

## 7. Audio

An `audio` check plays a scenario at 1x (real time, so Studio does not silence the game) and records the mix
(`capture.audio.*`). Beside the recording it records the frames' clock, so each tick's wall time is measured:
- a banner hold or a late clock moves every later sound, and the measured clock follows it;
- an implied 60 Hz clock would not.

The analysis (`audioAnalyze`):

| Check | Holds when |
|---|---|
| pairing | every trigger event (e.g. `coin`) has its sound event (`sfx` with that `sound`) at the same tick, and every sound has its trigger: game time |
| available | each sound is found in the recording near its tick's time at the declared level (a Goertzel level at its tone, or RMS), in 5 ms steps |
| onset timing | with the median offset (the output latency) taken out, every onset is within the tolerance; a sound that starts while the same tone still plays is merged, not timed |
| onset window | every onset is within `max_latency_ms` of its own tick's measured time: a delay every sound shares is invisible to the spread, not to this |
| polyphony | at most `max_polyphony` sounds at once (game time) |
| clipping | no more than the allowed full-scale samples; the peak is reported in dBFS |

**Calibration (the reference), corrected after the independent review (F1).** The first explanation, host load, was
wrong.

**What the recordings show.** The onset errors are systematic and repeat run to run:
- each tick has its own offset from its measured time, −45 to +15 ms on the reference's route (tick 163 −30 ms, 257 −20,
  376 +15, 440 −30, 600 −5);
- the first coin and the last dash sometimes move by one step of about 92 ms. That matches one chunk of the headless
  mix: 4,096 frames at 44.1 kHz is 92.9 ms. The chunk size is inferred from the step, not read from Godot's source;
- load does not order the results. A run at load 12 had a 35 ms spread, one at load 10 had 65 ms: the difference was
  the first coin's step.

**Margins.**
- With 60 ms the repaired reference failed.
- With 100 ms it passed the window by only 15 ms, and a step at a −30 ms tick would have failed a healthy build.

**What it is now.**
- The tolerance and the window are **130 ms**: the worst per-tick offset (45 ms) plus one chunk step (93 ms) fits,
  with the step's sign.
- **It can tell** a sound 150 ms late (T-QA-SEEDED, a dash played from a 0.15 s timer): the dash at tick 376 lands
  about 165 ms from its time.
- **It cannot tell** a single sound late by less than about 130 ms plus that tick's own offset, up to about 145 ms.
- The window is required in a manifest (`max_latency_ms`): without it, a constant tone at the right pitch passed every
  audio check (review F10).

**Blind spots that remain.**
- **Merged sounds:** a sound within its length plus the tolerance of the same sound is merged and is not tested for
  presence on its own.
- **Polyphony** is the game's events against declared lengths, not voices measured in the mix.

**Subjective listening is not measured:** the result says `not-run` and why. Studio claims timing, presence, voices
and clipping, nothing else. Web sessions cannot record audio (EVIDENCE.md §5): the check is `unsupported` there.

## 8. Defects

`qa.defect.create` records a defect from a **failed** check of a recorded run. A blocked check is an environment
problem, not a product defect, and is refused. The record carries, from the run:
- the build and the host;
- the run and the check, with its requirements;
- the seed, the tick, the inputs (the scenario);
- the replay and the failure package;
- the frames and the artifacts;
- the reason, expected and actual;
- severity (blocker, major, minor, trivial) and a history.

`qa.defect.update` moves it:

| To | From | Needs |
|---|---|---|
| diagnosed | open, reopened | a root cause (15 characters or more) |
| fixed | open, diagnosed, reopened | a root cause and the fix commit |
| verified | fixed | a permanent regression check from a suite manifest — the check that found the defect, or one covering its requirements — that **failed** in a recorded run of the defect's build and **passed** in a later, sealed run of another commit with no uncommitted changes; by someone other than who fixed it (`E_PERMISSION` otherwise; review F9) |
| reopened | fixed, verified, rejected | — |
| rejected | open, diagnosed, reopened | a reason |

`qa.defect.list` lists them, open only on request.

## 9. The reference's gate

| Kind | Suite | Checks |
|---|---|---|
| unit | `unit` | the game's own `tests/unit_rules.gd` (left out of the export); static conformance (`adapter.conformance`: no rule reads wall time, every frame-loop site classified, eligible for engine-fixed-step); the data schema |
| functional | `functional` | movement; the dash cooldown, exactly 30 ticks (`dash-cooldown-exact`: presses 15, 29 and 30 ticks after); completion; the locked gate |
| real play | `real-play` | the equivalence route at 1x, rendered |
| visual | `visual` | the beacon observed tick by tick at 640×360 |
| time | `time` | reference-matrix h-step, h-1x, h-20x, h-max |
| save | `save` | checkpoints at 300 and 700 continued to 900; the level change carries coins, shots, hits, sparkles, autosaves |
| regression | `regression` | the economy (each exit payable with the coins the run can have; the wallet holds the price; a coin is worth 1); a save mid-dash; the last coin |
| performance | `performance` | 600 ticks at 1x rendered, then 3,000 at max; budgets for frame time, FPS, CPU, memory, nodes, draw calls, textures, startup and growth |
| audio | `audio` | coin and dash sounds over 900 ticks |
| release | `release` | the Web export, with no Studio, test or adapter file, under 8 MB |

There are 14 requirements, all covered.

## 9a. The other games' gates (Step 36)

Every adopted game has a gate. Motorio's is Step 29's. The other seven hold at least: the game's own tests, static conformance, a new player's first
minutes, the same play at four speeds, a checkpoint that goes on as the play did (not the Fun Lab: it keeps nothing), the data by the game's own loader
where it has any, and a standalone Web export within its size. A runner of many tests takes its suite by `args`.

Each names what nothing in it covers (`REQ-BROWSER`: the game's own browser tests are its own tools'), and in `_why` every test file of the game that it leaves
out: one of Corn's 36 (it measures speed) and two of the Lab's unit files (they compare it with the game in the folder above). Corn's does not speak for the
team gate of #224.

**A speed on a busy host is no verdict.** A cell of a matrix that is equal at every tick and only did not reach the speed asked for is *blocked* and not failed when the
host carried more than it has cores for, as §6 has it for frames. A cell that differs fails, whatever the load.

## 10. Not done, stated

- **Web runs:** the Web runtime is not a gate runtime here. Audio cannot be recorded there, and a Web perf check needs
  the browser's frame timing (a later step).
- **Real devices:** a phone, a GPU, the Mac. Nothing is measured on hardware this host does not have, and nothing
  claims to be.
- **Human checks:** whether it looks or sounds right needs a person. Human verification is neither faked nor counted.
- **Coverage is declared, not inferred:** a requirement is covered when a check cites it; Studio does not prove the
  check tests it. Mutations of the game (the acceptance's seeded bugs) are how that is shown.
