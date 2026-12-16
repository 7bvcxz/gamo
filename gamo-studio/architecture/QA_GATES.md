# GAMO Studio — Quality gates: suites, statuses, regression, performance, audio and defects (normative, Step 21)

A game's quality gate is a set of **suites** of **checks**. Each check cites the requirements it covers, says which
changes select it, and runs through the same commands a user has. A gate run records every check with one of five
statuses, kept apart, and with its evidence. Defects found by a run carry everything needed to reproduce them, and
close only with a root cause and a permanent regression check. Commands: `COMMANDS.md` (`qa.*`). Contract:
`contracts/qa-suite.schema.json`. Tests: `TESTS.md` Step 21. Evidence: `~/Workspace/gamo-studio-artifacts/step21/`.

## 1. Where a gate lives

| File | Where | What |
|---|---|---|
| `requirements.json` | the adapter's `qa` folder (`studio.json` `qa.dir`) | what the game must do: id, text, risk, source |
| `suites/<suite>.json` | same | one suite: its kind and its checks (`contracts/qa-suite.schema.json`) |
| `quarantine.json` | same | quarantined checks: owner, reason, start and expiry |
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
| `content` | `content.validate`, then invariants over the data: `get`, `count`, `sum … of`, `add`, a literal, `times`, per element with `each` | the schema holds and every invariant holds; a missing value fails, never skips |
| `save` | checkpoints (`snapshot.save` at ticks, `snapshot.restore` in a fresh session, both continued); the game's own save carried across a boundary | the restore is exact and continues identically; the carried paths are the same the tick before the save and once loaded |
| `perf` | §6 | every budget holds and nothing regressed against this host's baseline |
| `audio` | §7 | every audio check holds |
| `godot-script` | the game's own test script, headless, in an isolated session copy (excluded files kept, private user dirs) | exit 0, no script or engine error, no leak |
| `export` | the game's Web preset exported from an isolated copy | the export succeeds and the pack holds none of the forbidden paths, under its size and time bounds |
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
| not-run | `E_TIMEOUT` | 6 |

Whatever the status, the full report is in the error's details.

**No silent retries.** A check runs once per run. A rerun is a new run that names the first (`rerun_of`), beside it:
it never overwrites the first, and the first run's gate keeps its verdict.

**Quarantine.** A flaky check can be quarantined with `qa.quarantine.set`:
- by name, with an owner, a reason (10 characters or more) and an expiry at most 30 days after the start;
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
- its evidence: the build (commit, the game's uncommitted paths, `release_eligible`), the scenario and its runs, the
  seed and provenance, the tick, the replay and the failure package, the frames, expected and actual;
- its metrics;
- its artifacts, each with path, size, kind and SHA-256, copied into the run's folder;
- the load at its end.

**What the report adds:** the host (machine, CPU, cores, memory, load at start and end), the gate, the requirements'
statuses, and each suite file's hash.

**Commands:**
- `qa.report --verify` hashes every artifact again and names any that is missing or changed;
- `qa.reproduce` plays a scenario failure back from its package (`scenario.reproduce`), or runs any other check
  again, and says whether the verdict repeats;
- `qa.compare` compares a run with another run (regressed, fixed, unchanged) or with the baseline;
- `qa.baseline.set` keeps a run's passing checks, with their performance figures and the host they were measured on.

## 6. Performance

A `perf` check plays a scenario's legal inputs in a session, by default rendered at 1x. After warm-up ticks it
records `ticks` ticks with the runner's `perf.start`/`perf.stop`.
- **Per frame:** the frame's wall duration.
- **Every 30 frames:** the engine's counters (process and physics time, nodes, objects, draw calls, objects and
  primitives drawn, texture and video memory, static memory).
- **Beside the recording:** the CPU time and peak resident memory of the session's process tree.

**Measured:**
- frame time p50, p95, p99 and max, and FPS at p50 and p5;
- process and physics time p95;
- the most nodes and objects; draw calls and primitives at p95; texture and video MiB;
- CPU in cores; peak, start and end resident memory;
- startup: from the request to a ready session with its inputs scheduled.

**Soak:** an optional run of `soak_ticks` more ticks at max speed, measuring node and memory growth.

**Judged:**
- **Budgets**, each `ok`, exceeded, or unmeasured when the runtime has no such counter (a headless run draws nothing).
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

**Calibration (the reference).** On this host, under a load of about 10 on 16 cores, the spread of onsets around their
median reached 65 ms in the first acceptance run (`step21/home`, runs `qa-20261216t015216-300338` and `…020637-b5bf91`):
the 60 ms first chosen failed the repaired reference. The tolerance is 100 ms, as is the window. A sound 150 ms late
(T-QA-SEEDED, a dash played from a 0.15 s timer) still fails the window. That is the discrimination the check claims; it
cannot see an error under about 100 ms on a loaded host.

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
| verified | fixed | a permanent regression check from a suite manifest that **failed** in a recorded run of the defect's build and **passed** in a recorded run of another commit; by someone other than who fixed it (`E_PERMISSION` otherwise) |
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

## 10. Not done, stated

- **Web runs:** the Web runtime is not a gate runtime here. Audio cannot be recorded there, and a Web perf check needs
  the browser's frame timing (a later step).
- **Real devices:** a phone, a GPU, the Mac. Nothing is measured on hardware this host does not have, and nothing
  claims to be.
- **Human checks:** whether it looks or sounds right needs a person. Human verification is neither faked nor counted.
- **Coverage is declared, not inferred:** a requirement is covered when a check cites it; Studio does not prove the
  check tests it. Mutations of the game (the acceptance's seeded bugs) are how that is shown.
