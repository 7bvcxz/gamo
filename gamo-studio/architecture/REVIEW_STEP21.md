# GAMO Studio — Step 21 independent review (#217)

The reviewer's report is below, unedited. The reviewer worked in a separate context ("separate context, same model
family, launched by the author session", ADR-0012), re-ran the repaired gate (18/18) and the five seeded commits
itself, and verified the five acceptance defects with its own identity. Evidence:
`~/Workspace/gamo-studio-artifacts/step21/review/`.

Verdict: **met after listed non-blocking corrections**. The corrections:

| Finding | Resolution | Guarded by |
|---|---|---|
| F1 audio calibration misattributed | QA_GATES.md §7 rewritten from the recordings: per-tick offsets of −45..+15 ms that repeat run to run, plus a step of about 92 ms, which matches one 4,096-frame chunk of the headless mix (inferred, not read from Godot's source); not load. The window and tolerance are 130 ms (the worst offset plus one step); the margins and the single-sound blind spot (about 145 ms) stated; the 150 ms late dash still fails | T-QA-SEEDED |
| F2 expected/actual empty for scenarios | evidence carries the scenario's assertion and what the run got; the whole failure package (manifest, report, replay, checkpoints) is copied into the run | T-QA-SEEDED-BALANCE |
| F3 reports not sealed | `report.json` is written once, read-only, with its own SHA-256 inside and in `runs.jsonl`; a copied, edited or unjournalled report is refused by every reader (report, compare, baseline, defect runs); the limit is stated | T-QA-STATUSES |
| F4 a future-dated quarantine | a start after today is a problem, an end more than 30 days after today too; an entry is in force only between its start and its end | T-QA-MANIFEST |
| F5 a perf check with nothing measured | a manifest declares at least one budget; when none can be measured the check is `unsupported` | T-QA-PERF |
| F6 memory and frame figures | `rss_mb_peak` is the tree's peak sampled every 250 ms over the window; the process's own high-water mark is `rss_mb_process_hwm`; frames in holds are said to be included | — |
| F7 parallel measurements | perf and audio checks run after the others, one at a time (`ran_alone`) | — |
| F8 a script ignoring its timeout | the check's signal reaches the import and the script; a timeout is `blocked` | — |
| F9 loose verification | the regression is the defect's own check or covers its requirements; the passing run is clean and later than the failing one | T-QA-DEFECT |
| F10 audio blind spots | `max_latency_ms` is required; merged sounds and event-based polyphony stated as limits | — |
| F11 `each` over nothing | fails unless `allow_empty` | T-QA-INVARIANTS |
| F12 not-run as a timeout | `E_NOT_RUN`, exit 7, added to ADR-0011, the envelope contract and the exit table | T-QA-GATE, L1 |
| F13 closure items | Progress and ROADMAP updated at closing | — |
| Mutation gaps | missing artifact in verify, `fps_p5`, the defect rules above now have tests | qa21 tests |

---

# GAMO Studio Step 21 (#217) — independent review

- **Reviewed:** `76072ca6` (implementation) and `db57093b` (corrections after the first acceptance run).
- **Reviewer:** a separate context, the same model family, launched by the author's session (ADR-0012 label).
  Identity used for the defect lifecycle: `{kind: agent, id: step21-reviewer-db57093b, context: ctx-step21-review}`.
- **Method:** I ran the code, not the documents:
  - my own worktree at `db57093b` (`step21/wt`), and a second one (`step21/wt-seed`) checked out at each seeded commit;
  - my own Studio homes (`step21/home`, `step21/home-probe`).
- **Host during the review:** k12, AMD Ryzen 7 H 255 (16 cores), 57 GB. Load 6.6–14, swap full (8/8 GB), ~15.5 GB
  available, 191 GB disk free.

## Verdict

**met after listed non-blocking corrections**

What holds, checked by running it:
- **qa commands.** `qa.discover`, `run`, `report --verify`, `compare`, `baseline.set`, `quarantine.set/clear`,
  `defect.create/update/list` and `reproduce` all exist and work through the in-process gateway.
- **Suites.** All ten suite kinds are declared, and the 14 requirements are covered.
- **Statuses and exit codes.** The five statuses are counted apart. Strict exit codes, seen from the real CLI:
  - failed → 1;
  - blocked (a write command) → 5;
  - nothing selected (not-run) → 6.
- **Reruns.** A rerun is written beside the first run and never over it.
- **Seeded bugs.** The seeded timing, save, anchor and balance bugs each fail their applicable check:
  - in the author's runs;
  - again in mine, one check per seeded commit, plus a whole gate on the anchor seed.
- **The repaired reference** passes:
  - the author's two run-2 gates;
  - my own whole gate (18/18);
  - the five regression checks again.
- **Hardware** is reported truthfully (machine, CPU, cores, memory, renderer `opengl3`). No phone, GPU, Mac or human
  verification is claimed.

None of the findings below invalidates the acceptance. Four medium findings must be corrected before #217 closes:
- **F1:** the audio calibration is misattributed;
- **F2:** expected-vs-actual is empty for scenario failures and their defects;
- **F3:** reports are unsealed, so a forged report verifies a defect;
- **F4:** a future-dated quarantine exceeds the 30-day cap.

They are small, local changes, but F2 and F3 touch requirements named in the issue: defect records with expected vs
actual, and immutable evidence.

## Findings

### F1 — medium — The audio calibration is misattributed: the 65 ms spread is deterministic, not caused by load

**Claim.** `architecture/QA_GATES.md:180-184` says the spread of onsets "under a load of about 10" reached 65 ms, so the
tolerance and window became 100 ms; the check "cannot see an error under about 100 ms on a loaded host".

**What the recordings show:**
- The 880 Hz bursts sit at the same positions in every WAV, to 0.1 ms: 2688.9, 4267.8, 7054.0, 8074.1, 9376.2 and
  10768.0 ms. This holds across 7 runs, 6 of the author's and 1 of mine, over two commits and 1-minute loads of
  6.6–12.
- Only the first coin and the last dash ever move, and then by one step of about 92 ms:
  - first coin at 1110.0 or 1202.3;
  - last dash at 14856.2 or 14948.5.
- The frame-clock times they are compared with vary by about 1 ms between runs. The per-tick errors repeat run to
  run: tick 163 −30 ms, 257 −18, 376 +13, 440 −33, 600 −6.
- Load does not order the results. In the first acceptance:
  - repaired-1 at load 10.2 had a 65.1 ms spread and failed;
  - seeded-b at load **12.0**, the same game for audio, had 35.1 ms and passed.

  The difference is the first coin's ~92 ms step (1202.3 vs 1110.0), not load.
- **Margins are thin:**
  - in run 2 the repaired reference (repaired-1, `qa-20261216t021626-2df256`) passed the 100 ms window with only
    **15 ms** to spare: worst |onset − tick time| 84.9 ms, the last dash after a −92 ms step;
  - the spread reached **70.17 ms** in seeded-d (`qa-20261216t023151-4e4997`), above the "calibrated" 65.
- **The blind spot is wider than stated.** For a single late sound it is 100 ms plus that tick's systematic offset,
  up to about 150 ms, and a 92 ms step can add to it.
- **The check can still go red on a healthy build.** A −92 ms step at tick 440 (−33) would give about −125 ms and
  fail the window.

**Reproduce:**
`node step21/probes/wavlook.mjs <run dir>` for any `audio/sfx` run under:
- `~/Workspace/gamo-studio-artifacts/step21/{home,run2/home}/qa/gamo-studio-reference-sandbox/runs/`;
- my `step21/home/.../qa-20261216t024916-4b8d5c`.

It prints every burst start and its offset from the frame-clock time.

**Expected:**
- §7 says the onset error is systematic and repeatable on this host, with bimodal ~92 ms steps, not load jitter.
- It gives the margin the repaired reference actually has.
- It states the real single-event blind spot.
- Ideally, the cause is found: how the headless mix and recording place a `play()`, and how the first frame is
  mapped.

**Actual:** the calibration is attributed to load, which the evidence refutes. The 150 ms seeded discrimination does
hold.

**Files:** `architecture/QA_GATES.md:180-184`, `reference/adapter/qa/suites/audio.json`, `src/core/qa.mjs:253-277`.

### F2 — medium — For scenario checks, expected vs actual is empty in the evidence and in the defect

**Cause.** `src/features/qa/commands.mjs:145` builds `expected` from `a.path`, `a.op` and `a.value`, and `actual`
from `a.actual`. `scenario.run`'s assertions are shaped `{assertion, ok, got, detail}` (e.g. the package report of
`scn-dash-cooldown-exact-20261216t022123-66f602`).

**Reproduce:**
`qa.defect.list {"project":"gamo-studio-reference-sandbox","defect":"qad-20261216t023909-959a12"}` with
`GAMO_STUDIO_HOME=…/step21/run2/home`.

**Expected:** `expected: {event: dash, count: 2}` and `actual: 3` (or its detail).

**Actual:**
- `expected: [{"path":null,"op":null,"value":null}]` and `actual: [null]`;
- the detail survives only in the reason string;
- every failed scenario check has the same problem: completion, last-coin, route-1x-rendered.

**Why the tests miss it.** `T-QA-SEEDED-BALANCE` asserts only `comp.evidence.expected.length > 0`, which an array of
nulls satisfies (`tests/integration/qa21.test.mjs`).

**Related, low:**
- `found.frames` is `[]` for scenario defects;
- for the anchor defect, `found.frames` is the observation JSON, not an image;
- only the package's `package.json` is copied into the run; the replay stays in the home.

### F3 — medium — Gate reports are not sealed: a forged report verifies, and closes a defect

**Cause:**
- `report.json` is written 0664 with no checksum (`commands.mjs:385`).
- `qa.report --verify` re-hashes only the artifacts it lists (`:431`).
- `qa.defect.update` trusts the statuses and commit inside the report (`:550`, `core/qa.mjs:342-348`).

Elsewhere Studio's evidence is write-once (0444, `wx`) or checksummed: replays, snapshots, evidence. The global
contract asks for immutable evidence.

**Reproduce** (my probe home):
1. Copy a failing run to `qa-20261216t000001-abcdef`.
2. Edit its `report.json`: `build.commit` to `db57093b…`, and `unit/time-rules` to `passed`.
3. `qa.report --verify` → `{"ok":true,"artifacts":1,"problems":[]}`.
4. `qa.defect.update` on `qad-20261216t025339-9fa732`, status `verified`, with `failing_run` the real run and
   `passing_run` the forged one → **verified**.

**Outputs:** `step21/out/p-verify.json`, `step21/out/p-verified.json`.

**Expected:**
- the report is write-once with its own checksum, or a hash recorded outside it;
- `--verify` checks the report itself;
- defect verification refuses a report whose seal fails.

### F4 — medium — A quarantine that starts in the future lasts longer than 30 days

**Cause:**
- `quarantineProblems` bounds only `expires − since ≤ 30` (`core/qa.mjs:67`).
- `quarantineState` is active whenever `now ≤ expires`, and ignores `since` (`:75`).
- `qa.quarantine.set` stamps `since` = today, but `quarantine.json` is the gate's canonical repository file, and
  `qa.discover` accepts it.

**Reproduce:**
1. In my worktree at `d8dfe68c` (economy broken), write `quarantine.json` with
   `{check: "regression/economy", since: "2029-01-01", expires: "2029-01-31", owner, reason}`.
2. `qa.discover` → `problems: []`, quarantine `active: true`.
3. `qa.run {checks: [regression/economy, unit/content-schema]}` → **gate passed, exit 0**, with economy failed and
   listed under `quarantined`.

Run `qa-20261216t025906-b7a454` in `step21/home-probe`, about 25 months of exemption. Mitigations that exist:
- the build is marked dirty (`release_eligible: false`);
- the entry is listed in the report.

**Expected:**
- `since ≤ today` (a problem otherwise), and active only for `since ≤ now ≤ expires`;
- arguably, `expires ≤ today + 30`.

### F5 — low — A performance check can pass without measuring anything

- `with_perf.budgets` may be `{}` (no `minProperties`).
- `perfVerdict` returns `ok` when every row is unmeasured (`core/qa.mjs:181`).
- With no baseline yet, the check is `passed`.
- A probe suite with `budgets: {}` passes `qa.discover` with no problem (`step21/out/discover-probe.json`).

**Expected:** at least one measured budget, else `unsupported`.

### F6 — low — The memory and frame figures are not exactly what §6 says

- **Peak memory.** `rss_mb_peak` is the largest single process's `VmHWM` since that process started, so startup and
  import are included (`core/timescale.mjs:212`, used at `commands.mjs:259`). Start and end are sums over the
  process tree. Run `qa-20261216t023438-54760c`: peak 281 MiB < start 296 MiB. §6 says "peak resident memory of the
  session's process tree".
- **Frame times.** They include 255 frames of about 3.5 ms in the level hand-off hold, all at tick 337: mean FPS 79.8
  against p50 61. Defensible, but not stated.

### F7 — low/medium — Parallel runs do not isolate measurements

- With `parallel` 2–3 (`commands.mjs:364-365`), perf and audio checks run beside other Godot sessions.
- The only guard is the 1-minute load average, which lags. Nothing serialises measuring checks.
- QA_GATES.md does not mention parallelism at all.

**Expected:** measuring checks (perf, audio, real play) run alone, or the report says they shared the host.

### F8 — low — A godot-script check ignores its own timeout

- `runScript` is not given the check's abort signal (`commands.mjs:306`, `runtime/godot.mjs:41-42`).
- When `timeout_s` passes, nothing stops the script. Godot's own 600 s limit applies instead.
- A script that times out is reported `failed`, while QA_GATES §4 calls a timeout `blocked`.
- `importScratch` also runs without the signal.

### F9 — low — Defect verification checks less than it could

`defectUpdateProblems` (`core/qa.mjs:338-352`) accepts:
- any existing check as the "regression", not tied to the defect's check or requirements;
- a passing run of a dirty tree, or of any other commit, including one older than the defect;
- any self-declared identity other than the fixer's.

My pure probe gets `[]` problems for a save defect verified with `unit/time-rules`, using a dirty passing run of
another commit (`step21/probes/pure.mjs`). For this acceptance the five verifications are sound (see below), but
the rule is weaker than "a permanent regression of this defect".

### F10 — low — The audio checks have blind spots in their configuration

- **Merged sounds.** A sound within `seconds + onset_tolerance` (about 160 ms) of the same sound is merged and
  excluded from availability. In my probe, a second coin 83 ms after the first that never sounds still passes.
- **Optional window.** `max_latency_ms` is optional in the schema. Without it, a constant 880 Hz hum passes all six
  audio checks (probe). The reference does set it.
- **Polyphony** is computed from game events and declared durations, not measured voices. The reference never
  exceeds 1 of 4 voices, so no run exercises it beyond the unit test.

### F11 — low — An `each` invariant over an empty array passes vacuously

`checked: 0, ok: true` (`core/qa.mjs:311-319`). If the data had no levels, `price-positive` would pass.

### F12 — low — A not-run gate exits with `E_TIMEOUT`

The registry describes `E_TIMEOUT` as "the command did not finish in time" (`core/errors.mjs:8`). The mapping is
documented, but the error's meaning is wrong for "nothing was selected".

### F13 — low — Closure items are pending

At `db57093b`, `Progress.md` has no Step 21 entry, and ROADMAP row 21 is "open". The issue requires both before
closing.

### Observation — statuses after a wall-clock seed

The wall-clock seed (`b080cfa7`) makes the game ineligible for stepping, so 13 runtime checks are `unsupported`. The
gate is still `failed` through `unit/time-rules`. This labelling is consistent with QA_GATES §4 and is honest.

## Mutations

Each mutation was applied alone to my worktree. The named tests ran, the file was restored, and `git status src` was
clean after every batch. Scripts: `step21/probes/mutate.mjs` (unit) and `mutate2.mjs` (integration, `-n` pattern).
I chose mutations the author's Q1–Q20 had not covered.

| # | Mutation | Tests run | Result |
|---|---|---|---|
| R1 | `each` over a non-array passes | unit qa21 | **missed** |
| R2 | sounds outside the timed frames count as available | unit qa21 | **missed** |
| R3 | onset window doubled | unit qa21 | caught (T-QA-AUDIO) |
| R4 | carry: a path absent before and after holds | integration T-QA-SEEDED | **missed** |
| R5 | carry: the save need not be pending at T−1 | integration T-QA-SEEDED | **missed** |
| R6 | verify: a passing run of the same commit accepted | unit qa21 | caught (T-QA-DEFECT) |
| R7 | verify: a failing run of another build accepted | unit qa21 | caught (T-QA-DEFECT) |
| R8 | the build is always release-eligible | integration T-QA-STATUSES | **missed** |
| R9 | `--verify` ignores a missing artifact | integration T-QA-STATUSES | **missed** (only "changed" is tested) |
| R10 | scenario repeats need not agree | unit qa21 (no integration test uses `repeat`) | **missed** |
| R11 | E_UNSUPPORTED reported as blocked | unit qa21 | caught (T-QA-GATE) |
| R12 | risk never selects | unit qa21 | caught (T-QA-COVERAGE-SELECT) |
| R13 | a requirement with no selected check is passed | integration T-QA-STATUSES | **missed** |
| R14 | a baseline of another renderer is comparable | unit qa21 | **missed** |
| R15 | a quarantine of an unknown check is accepted | unit qa21 | caught (T-QA-MANIFEST) |
| R16 | a blocked check becomes a defect | unit qa21 / integration T-QA-STATUSES | missed by unit / caught by integration |
| R17 | `fps_p5` from the median frame | unit qa21 | **missed** |
| R18 | every onset after the first of its sound merged | unit qa21 | caught (T-QA-AUDIO) |
| R19 | the regression check need not exist in a suite | unit qa21 | caught (T-QA-DEFECT) |
| R20 | a baseline compared under a load above the bound | integration T-QA-PERF-AUDIO-SCRIPT | **missed** |
| R21 | a timescale subset: the claim lines decide | unit qa21 (no integration test uses `cells`) | **missed** |
| R22 | a scenario expected to fail passes when it passes | unit qa21 (no test uses `expect: fail`) | **missed** |

**Did the integration "missed" results really run?** R5 was re-run alone with the output kept
(`step21/r5check.log`): `tests 1, pass 1`. The pattern ran the test, and the test passed under the mutation.

**Summary:**
- **Caught:** 9 of 22 (R3, R6, R7, R11, R12, R15, R16, R18, R19).
- **Missed:** 13. The misses cluster in `commands.mjs` executors and in rarely used options: `repeat`, `cells`,
  `expect: fail`, a missing artifact, renderer comparability, requirement not-run, the save carry's guards.
- **The defects themselves are not affected.** None of these misses would let a seeded bug pass in this acceptance.
  The seeded runs exercise the main paths, and I re-ran them. Each miss is a test gap, recommended as a correction.

## The defect lifecycle — my verifications

For each of the five defects in `run2/home`, I confirmed four things:
1. The author's failing run is of the seeded commit, clean (`dirty: []`), with the regression check `failed`.
2. The passing run `qa-20261216t023438-54760c` (repaired-2) is of `db57093b`, clean, with the check `passed`.
3. Both reports' artifacts re-hash clean (`qa.report --verify`), and the reports' mtimes match the end of each run in
   `run2-acceptance.log` (no later edits). I checked this because of F3.
4. **I reproduced both verdicts myself.** In my home, each seeded commit in my own worktree failed the check, and
   `db57093b` passed all five (run `qa-20261216t025356-b71942`).

I then verified each one with the reviewer identity. All five were accepted (status `verified`):

| Defect | Seed | Regression check | Author failing run | My failing run |
|---|---|---|---|---|
| `qad-20261216t023907-dbf83f` | wall-clock dash (`b080cfa7`) | `unit/time-rules` | `qa-20261216t021945-f9be04` | `qa-20261216t025324-1284d1` |
| `qad-20261216t023909-959a12` | cooldown per frame (`441ff218`) | `functional/dash-cooldown` | `qa-20261216t022056-163a56` | `qa-20261216t025325-68414a` |
| `qad-20261216t023911-ce856d` | hand-off drops hits (`721f5c80`) | `save/level-carry` | `qa-20261216t022431-5755f3` | `qa-20261216t025332-920f2a` |
| `qad-20261216t023913-8ba368` | beacon 3 px off (`1aec23b9`) | `visual/landmark-observed` | `qa-20261216t022809-68d61c` | `qa-20261216t025345-159e2d` |
| `qad-20261216t023915-3eeffd` | exit costs 4 coins (`d8dfe68c`) | `regression/economy` | `qa-20261216t023151-4e4997` | `qa-20261216t025354-397d47` |

**Notes:**
- `qad-…959a12` was verified because its regression proof is sound, but its record has the empty expected/actual of
  F2.
- The "fix" commit `db57093b` is the parent of each seed; that is how a seeded acceptance works. F9 notes that the
  rule would also accept an unrelated older commit.

## Commands run

All from `/home/merti/Workspace/gamo-studio-review/step21`, with `GAMO_STUDIO_TEST_TMP=…/step21/tmp`.

**Setup:**
```
git -C ~/Workspace/gamo-studio-wt worktree add --detach step21/wt db57093b   (+ node_modules symlink)
git -C ~/Workspace/gamo-studio-wt worktree add --detach step21/wt-seed b080cfa7   (then checkout of each seed)
```

**Suites:**
```
cd wt/gamo-studio && node --test --test-concurrency=1 "tests/unit/**/*.test.mjs"
  → 200/0 (183 s; unit.log)
cd wt/gamo-studio && node --test --test-concurrency=1 tests/integration/qa21.test.mjs
  → 6/6 (137 s, load 11.9→7.2; integ.log)
```

**Gates** (`GAMO_STUDIO_HOME=step21/home`):
```
node tools/acceptance/qa-run.mjs qa.run '{"project":"gamo-studio-reference-sandbox","label":"review-repaired-full"}' out/repaired-full.json
  → passed 18/18, qa-20261216t024916-4b8d5c, load 6.6–8.0 (runs.log)
probes/seeded.sh full   → each seed fails its check; repaired passes all five; the whole gate on 1aec23b9 fails only
                          visual/landmark-observed (17/1, qa-20261216t025422-0ec261) (seeded.log)
```

**CLI exit codes** (`GAMO_STUDIO_HOME=step21/home-probe`):
```
bin/gstudio qa.run --project … --checks unit/time-rules     → exit 1 (on b080cfa7)
bin/gstudio qa.run --json '{…"suites":["time"],"change":{"paths":["docs/x.md"],"kinds":["docs"],"risk":"low"}}' → exit 6
bin/gstudio qa.run --project … --checks probe/writes        → exit 5
```

**Probes and verification:**
- `probes/pure.mjs`: edge cases of the pure functions (F4, F5, F9, F10, F11).
- `probes/wavlook.mjs <run>` over eight audio runs (F1).
- The forged-report probe (F3) and the future-quarantine probe (F4). The quarantine file in `wt-seed` was restored
  with `git checkout`.
- `qa.report --verify` on the author's six defect runs: all `ok: true`.
- `qa.defect.update … "status":"verified"` five times against `run2/home`. These were my only writes outside
  `step21/`.
- Mutations: `probes/mutate.mjs` (R1–R22, unit) and `probes/mutate2.mjs R4 R5 R8 R9 R13 R16 R20` (integration).

**Cleanup:**
- Both review worktrees are removed (`git worktree remove`), and `step21/tmp` is deleted.
- The session working copies in `step21/home/runs` (293 MB) are deleted.
- `step21/home/qa`, `step21/home/scenarios` and `step21/home-probe` are kept as evidence.
- The probe scripts import from the removed worktree. To run them again, re-create it at `db57093b`.
