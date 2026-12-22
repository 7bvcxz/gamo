# GAMO Studio — Tests and checks

Every Studio check: what it protects and how to run it. A check added by a step gets a row here
in the same commit. Game suites are listed in each game's own `TESTS.md`; the ones Studio reuses
are in `architecture/CAPABILITY_MATRIX.md` §4.

## Step 00 — audit measurements (read-only)

| Check | Protects | Run | Fails when | Last result (2026-12-14, `427335f8`) |
|---|---|---|---|---|
| `tools/audit/baseline.sh` | The headless state of every game before Studio touches anything; that suites pass with `user://` redirected and nothing is written to the real user dirs; an inventory of engine errors and leaks per log | `tools/audit/baseline.sh <detached-checkout> <empty-out-dir>` | any import/load step or suite fails by the project's own rule, or a file under a real user dir was modified during the run | PASS twice: 33/33 import+load, 10/10 suites, 0 real-dir writes (those two runs listed files only; the reviewer's check included directories); 2 tracked files dirtied (gunslinger, looproom); Motorio 84–87 leaking logs, 3 files with engine errors (inventory) |
| `tools/audit/export_baseline.sh` | Every project still exports to Web from source; whether the export is repeatable and equals the committed pack | `tools/audit/export_baseline.sh <detached-checkout> <empty-out-dir>` | an export fails or produces no pack | PASS: 22/22; all pairs identical; 6 of 11 equal the committed pack; 2 more tracked cache files dirtied |
| `tools/audit/census.sh` | The zero counts behind "no engine physics / AnimationPlayer / particles / shader TIME in any game"; per-game counts of time, RNG, storage and bridge APIs | `tools/audit/census.sh <checkout> \| diff - architecture/baseline-data/census.tsv` | the diff is not empty (the tool itself has no verdict) | reference file committed; re-run by the reviewer in both passes with an empty diff |
| `tools/audit/web_smoke.mjs` | Every Web build committed in `docs/` starts the engine and shows a non-flat page, with no console error, page error or off-machine request | `PLAYWRIGHT_DIR=<dir> node tools/audit/web_smoke.mjs <checkout>/docs <out-dir>` | any of those conditions is not met for any build | PASS: 11/11 |
| `tools/audit/web_smoke_selftest.sh` | That the smoke verdict can fail: engine never starting (two cases), a console error with the engine running, an off-machine request. No case for a page error alone, nor for "engine up, wrong scene" | `PLAYWRIGHT_DIR=<dir> tools/audit/web_smoke_selftest.sh <checkout>/docs <out-dir>` | the untouched copy fails, or any broken copy passes, or the last two fail for another reason | PASS |
| `tools/audit/baseline_selftest.sh` | That the baseline verdict can fail: a real user file deleted or modified during the run (on a fake data home), a mistyped project name | `tools/audit/baseline_selftest.sh <detached-checkout> <empty-out-dir>` | the clean run fails or any of the three bad cases passes | PASS |

Rules for these and every later check
- Run on a detached worktree or a throwaway copy, never on a working checkout.
- One heavy run at a time on this host; the load is recorded with the result (`env.txt`,
  `export_env.txt`, `web_smoke.json`).
- A check that cannot fail is not a check: each gate ships with a control that must fail. The
  smoke and the baseline have one each (the two selftests); `export_baseline.sh` has none (its
  failure path was read, not exercised), and neither selftest covers a failing *suite*. (Step 03's
  workspace checks replace them for Studio's own use; the Step 00 tools stay as the baseline record.)
- Exit code is the verdict; nothing is retried silently; "not measured" is written with its reason.
- What each tool cannot see is listed in `tools/audit/README.md`.

## Step 01–02 — design spikes (throwaway, not checks)

The spikes in `architecture/SPIKES.md` are experiments, not regression checks: they ran once (S1
twice, after the review found its outputs unrecorded), their scripts and outputs are kept with
SHA-256 lists in `~/Workspace/gamo-studio-artifacts/step01/spike01/` and `…/step02/`, and nothing
re-runs them. What they established becomes tests in the steps that build it (CLOCK_CONTRACT,
ADAPTER_CONTRACT, ROADMAP §2): T-LOOP-EQUIV v2, T-ADP-ATTACH, T-ADP-REATTACH, T-CLK-HOLD,
T-CLK-BARRIER, T-PHY-STEP and T-EFS-LINT in Step 07; T-CLK-NODROP provisional in 07, hardened in 09.

## Step 03 — workspace, toolchain, discovery and isolation

Run: `npm --prefix gamo-studio test` (unit, synthetic trees and throwaway git repositories; seconds)
and `npm --prefix gamo-studio run test:integration` (real Godot and Chromium on this machine; one
heavy job; about 15 s). Temporary folders go under `$GAMO_STUDIO_TEST_TMP` (else the OS temp dir)
and are removed at exit unless `GAMO_STUDIO_KEEP_TMP=1`. The whole step is accepted from a clean
checkout by `tools/acceptance/clean_checkout.sh <commit> <out-dir>`.

| Test (file) | Protects | Fails when |
|---|---|---|
| `doctor: every check passes` (integration/workspace) | `gstudio doctor` reports platform (fails off Linux), Node, Godot version **and binary SHA-256**, Web template hashes, the Playwright pin and the browser executables Playwright itself resolves (revisions from `playwright-core/browsers.json`), xvfb, Studio home, memory, and every discovery invariant | any check is not `pass` (a memory `warn` is host state: reported, not failed) |
| `NEGATIVE (F-M1)` (integration/workspace) | doctor fails the browser check when Playwright would look in an empty cache, for that reason | doctor passes, or fails for another reason |
| `discovery: the real repository satisfies every invariant` (integration/workspace) | I1 no Studio project at the top; I2 the site build's keep-list (imported from `web/scripts/kept-dirs.mjs`) equals games + nested + engine; I3 deploy-web.sh's loop, **run by bash**, equals the discovered games; I3b deploy-web.sh still has that loop; I4 no project at an unexpected depth; I5 ids unique; I19/I19b distinct `config/name` and custom user dirs (per-game save namespace); S1 Studio projects named "GAMO Studio …" | any invariant fails on the real checkout |
| NEGATIVE invariants (unit/workspace) | each invariant has a tree that fails it: a `gamo-studio/project.godot` (I1, I2, I3, I4), keep-list drift (I2), a symlinked folder the deploy loop sees (I3), a rewritten deploy loop (I3b), a project deeper inside a game (I4), a duplicated id (I5), duplicate names and a shared custom dir (I19, I19b), a misnamed Studio project (S1) | a bad tree passes |
| inventory (unit/workspace) | same tree → same `inventory_sha256`, at any path; a renamed project changes it; no depth limit, only the root `docs/` skipped; per project the §7 facts: real user folders, deploy command, env knobs, Engine meta keys | hashes differ for equal trees or match for different ones; a fact is missing |
| adoption opt-in (unit/workspace) | a game is adopted only with `gamo-studio/adapters/<id>/studio.json`; Studio projects never | any other project is reported adopted |
| runs, cleanup, size budget (unit/workspace) | run ids unique and sortable; private `HOME`/`XDG_*` per run; credential-like variables never reach the child env; Studio's own env untouched; `run.clean` removes only run folders, by count or oldest-first to a size budget, **never a run whose owner is alive** | any of these |
| T-ISO-TPL (unit/workspace) | export templates are a read-only Studio copy; through a run's own link nothing can be renamed, created, removed or overwritten; a same-user chmod+write is caught by the hash check before every export and repaired at the next provisioning; the machine's own templates are untouched | a write through the link succeeds, or tampering reaches an export |
| real-folder watch (unit/workspace) | a modified, created or deleted file — and a deleted whole root — is reported; the watch starts 100 ms early (coarse kernel timestamps) | a change is missed |
| T-ISO-HOME, T-ISO-CROSS (integration/isolation) | a real Godot process writing via `$HOME` lands in the run's private home; a write into ANOTHER game's user dir (on a fake real data home) is found and attributed to that game | the write reaches the real home, or the cross write is missed |
| T-PROV-002 (unit/sessioncopy) | two copies of one commit from different worktrees have equal identity; dirty patch, touched import cache, another Godot binary, a fixture knob, a portrait viewport, SDK content, display server/renderer each change it; identity holds engine content only, never paths; session paths are normalised out of the launch record; a file (tracked or untracked) changed while copying aborts the copy; a tampered copy is detected | any of these |
| session copy rules (unit/sessioncopy) | only export-included files are copied, with Godot's filter semantics (`?`, case-insensitive); the dirty patch is applied and verified by content, also inside another git work tree; a stale stage is never reused; symlinks are listed, never followed; the manifest is written outside `res://` | an excluded file, an unapplied patch, a stale file, a followed link or a manifest inside the copy |
| reference sandbox (integration/workspace) | `reference/sandbox` (depth 3, "GAMO Studio Reference Sandbox") builds on its own from a session copy: clean import, editor load, 120 headless frames, Web export with 0 leaks, **the same pack from a second copy imported from scratch**, browser smoke (engine 4.7 up, > 8 colours, no console/page error, no off-machine request); Godot's user folder appears in the private data home; the sandbox's own real folders never change | any step fails, the page is flat, the packs differ, or a real folder of the sandbox changes |
| lease (unit/lease, unit/core) | heavy-job slots are host-wide and exclusive across processes; dead or pid-recycled holders are reaped; an empty lock left by a crash is stale after 2 s | two holders of one slot, or a dead holder or empty lock blocks |
| core (unit/core) | canonical JSON; path allowlist (traversal, symlink escape and dangling links refused, segment containment); run-id shape; the loopback file server confines by segment and answers a malformed escape with 400 | any of these |
| `tools/acceptance/clean_checkout.sh` | the step from a clean checkout: `bootstrap.sh` (npm ci from the lockfile + doctor), unit, integration, the inventory twice (**compared**), run commands incl. a `destructive` command refused without `--allow`, and a content-hash snapshot of every real user folder before and after | a step exits non-zero, the inventories differ, or the real folders changed |
| review fixes (`~/Workspace/gamo-studio-artifacts/step03/fix_mutations/revert_mutations.py`) | each Step 03 review fix has a test that fails when that fix alone is reverted (14 of 14) | a revert passes its test |

## Step 04 — typed command registry, schemas and capability discovery

Run with the unit suite (`npm --prefix gamo-studio test`). Rules: ADR-0004 and its Step 04 addendum.

| Test (file) | Protects | Fails when |
|---|---|---|
| T-REG-SCHEMA (unit/registry04, unit/registry) | every definition is well-formed and its examples validate; `lintDefinition` refuses open inputs, numbers without units, unrevisioned authoring, session commands without `E_SESSION`, long commands silent on cancellation; malformed definitions, bad examples, duplicates and unknown error codes are refused at registration | a bad definition registers |
| T-REG-COV (unit/registry04, unit/imports) | front ends import only gateway/registry/core (T-ARCH-IMPORTS, no cycles); every feature module exports only `register` and is wired; every command has a declared capability and every capability a command; every CLI alias resolves | an action exists outside the registry |
| T-REG-VERSION (unit/registry04) | the compatibility matrix (same major; 0.x same minor; ≥1.0 registry minor ≥ client minor); mismatches are `E_VERSION`, CLI exit 2 | a mismatch is accepted or a compatible client refused |
| T-REG-INT64 (unit/registry04, unit/registry) | int64 at both limits round-trips in-process and through the real CLI process; overflow, `-0`, leading zeros, JSON numbers are refused; an unsafe integer literal or `1e400` in `--json` is `E_SCHEMA`, never rounded; contracts compile in Ajv strict mode with the int64 range enforced | a value changes on the wire or is silently rounded |
| wire safety (unit/registry04) | a result holding a non-finite or unsafe number is `E_INTERNAL` | it is emitted as `null` or a rounded number |
| errors and exit codes (unit/registry04, unit/registry) | every failure is an envelope with a stable code; every code has an explicit exit code | a code without an exit code, or a non-envelope failure |
| cancellation (unit/registry04, unit/registry) | cancellable commands stop with `E_CANCELLED`; others refuse the cancel with a warning; timeouts state whether the handler was stopped | a command is reported cancelled while it runs on |
| game support (unit/registry04) | adapter manifests (fixture) are validated; adopted games list `game.<id>.*` commands, session-bound, with closed schemas and the default ceiling; an invalid manifest registers nothing and is reported; no real game is adopted yet | a command from a bad manifest, an unbounded game command, or a faked game result |
| structured CLI output (unit/registry04) | every CLI outcome — success, unknown command, schema error, unknown flag, permission, unsupported — is one JSON envelope on stdout carrying the environment, with the ADR-0011 exit code | anything else on stdout or a wrong exit code |
| artifacts (unit/registry04) | `workspace.snapshot` writes hashed, write-once artifacts into a run, descriptors validate against the envelope, the envelope names the run, a changed artifact no longer verifies | an artifact can be overwritten or changed unnoticed |
| frozen contract fields (unit/registry04) | the manifest requires `hold_reasons`, `user_dirs`, `frame_loop_inventory`, a rational quantum; the replay header requires engine, quantum, launch, display | a frozen field is dropped |
| review findings (unit/review04) | every Step 04 review rule on its own: manifests that fail registration register nothing; front ends hold no actions (the CLI's file access is the five functions of `src/cli/io.mjs`); strict number grammars and input wire checks; level fixes a game command's side effect; lint loopholes closed; cancel keeps finished work; renderer in every envelope; nested calls bounded by ceiling, class and depth; undeclared codes are defects; descriptors pinned; exit-code table; strict contract compile | a rule is removed or weakened |

## Step 05 — gateway, runtime sessions and job control

Run: unit (`npm --prefix gamo-studio test`: `unit/protocol`, `unit/security`) and
`node --test --test-concurrency=1 tests/integration/gateway.test.mjs` (real Godot sessions of the
reference sandbox, headless and under Xvfb; about 80 s; one heavy job). Rules: ADR-0003 and its
Step 05 addendum.

| Test (file) | Protects | Fails when |
|---|---|---|
| handshake (unit/protocol) | `hello` must carry the session token (constant-time compare), a protocol 1.x and an SDK inside the gateway's range; anything else is refused with a code | a wrong token, version or shape is welcomed |
| framing (unit/protocol) | NDJSON lines split across chunks reassemble; garbage, typeless and oversized lines are reported, never thrown | a malformed line throws or is delivered |
| bounded output, memory admission (unit/protocol) | a result above 1 MiB becomes an error pointing at artifacts; a session is refused when the host has less memory than `toolchain.json` requires | an unbounded result or a session on a starved host |
| T-SEC-ARGV (unit/security) | no `exec`/`execSync` import, no `shell: true`, every spawn takes an argv array — in `src/` and `bin/` | a shell string appears |
| T-GW-RT (integration/gateway) | a real round trip to the reference runtime: native headless ping p95 ≤ 20 ms (measured ≈ 7 ms), a probe from inside the game, the private user folder, identity recorded, the token redacted on disk, a clean stop, no process left | latency, facts or cleanup wrong |
| frame capture and artifacts (integration/gateway) | a rendered session captures a frame inside the engine after `frame_post_draw`; the PNG's hash from the runner equals the file's; `artifact.get` verifies it, refuses traversal, absolute paths and a symlink escape (E_PATH), and a tampered file (E_CHECK_FAILED); Godot, xvfb-run and Xvfb are gone after stop | any of these |
| independent sessions (integration/gateway) | two sessions at once: separate runs, user folders, processes; each runner sees only its own requests; a rogue client with the port but not the token is refused — also when it arrives BEFORE the runner | cross-talk or a rogue link accepted |
| interrupted work (integration/gateway) | a cancelled `session.start` job is `cancelled` and leaves no process; a runtime killed mid-request fails that request with `E_RUNTIME` (never hangs), the session is `crashed`, `session.restart` starts a fresh one | a hang, a leftover process, or a wrong state |
| malformed and stalled input (integration/gateway) | the runner survives garbage lines and counts them; a timed-out request does not poison the link; unknown runner commands fail clearly; mutations are serialized and revisioned (`E_REVISION`) and the per-session queue is bounded (`E_SESSION`) | any of these |
| fixture access and env allowlist (integration/gateway) | fixture knobs without `--allow fixture` are `E_PERMISSION`; with it, the game's `/proc/<pid>/environ` holds only allowlisted variables, the private homes, the session variables and the knob — a canary credential never arrives | an extra variable reaches the game |
| heavy-job admission (integration/gateway) | the import waits for a heavy slot another process holds (host-wide lease) and gives up with `E_SESSION` after its bound | two heavy jobs at once, or an endless wait |
| reaping (integration/gateway) | a lease entry of a dead gateway never kills an unrelated process with a recycled pid (identity = pid AND start time) | the innocent process is killed |
| the daemon, T-GW-ORPHAN (integration/gateway) | owner-only socket (0600), no non-loopback listener; JSON-RPC parse/invalid errors keep the connection usable; `--stream` delivers the start's progress (copy, import, launch, ready) before the result; jobs via the CLI (submit, wait, list); after `kill -9` of the daemon every process of a rendered session (Godot, xvfb-run, Xvfb) is gone within 15 s (measured ≈ 10.2 s, the runner's watchdog); the CLI then answers `E_SESSION` with the `daemon.start` hint; a new daemon starts | anything survives, or the client hangs |
| the runner never ships (integration/gateway) | a Web export of the reference project contains no SDK path, runner name or session variable | Studio code reaches a shipped pack |
| review fixes (integration/gateway) | a stop during the start stops it; concurrent starts cannot pass the cap; restart keeps viewport/commit/knobs; a session whose own game writes its real folder fails its stop (`E_CHECK_FAILED`); `artifact.get` serves only `artifacts/`, refuses hard links, streams big files; a stopped daemon is reported after the silence bound | any of these |

## Step 06 — CLI: complete machine-readable control surface

Run: unit (`unit/cli06`) and `node --test --test-concurrency=1 tests/integration/cli.test.mjs`
(the CLI inside a pseudo-terminal via `script`, with a real daemon and sessions; about 25 s).
Rules: ADR-0011 and its Step 06 addendum. The command reference `architecture/COMMANDS.md` is
generated: `npm --prefix gamo-studio run docs`.

| Test (file) | Protects | Fails when |
|---|---|---|
| generated help (unit/cli06) | `gstudio help <id>` / `<id> --help` are built from the definition: every input flag, every CLI example, side effect, `--allow` hint; `gstudio help` lists every command; no command → usage, exit 2 | help disagrees with the registry |
| T-CLI-DOCS (unit/cli06) | `architecture/COMMANDS.md` equals what the registry generates | the reference is stale or hand-edited |
| T-PARITY-CLI (unit/cli06) | every read command example returns the same envelope through the CLI process as in-process (minus request id, timing, environment) — later commands join automatically | a front end diverges from the registry |
| invalid input (unit/cli06, integration/cli) | unknown flags, missing values, bad numbers, unknown `--allow` classes, malformed `--json`, a missing batch file, an id without a dot: one JSON envelope, exit 2 — in a pipe and in a terminal; no stack trace, no prompt | anything else |
| `--ndjson` (unit/cli06) | one line, the same envelope as the pretty default | more lines or a different envelope |
| dry runs (unit/cli06) | `--dry-run` on a command that supports it changes nothing; on one that does not it is refused `E_UNSUPPORTED` and nothing runs; authoring, destructive and release commands must support it (registration rule) | a dry run changes something or runs for real |
| batches (unit/cli06) | `gstudio batch <file|->` runs NDJSON steps in order; `stop` and `continue` policies; a time budget skips what it cannot start; no nested batch; a step cannot raise the caller's ceiling; a failed batch exits 1 with the per-step report | order, policy, budget or permission wrong |
| command log and replay (unit/cli06) | every invocation is appended to `$GAMO_STUDIO_HOME/logs/commands.ndjson`; the log replays as a batch with the same results | a command is not logged or does not replay |
| no machine paths (unit/cli06) | no `/home/…`, `/tmp/…` or user name in Studio code | a hard-coded path appears |
| terminal: Ctrl-C (integration/cli) | Ctrl-C typed into the terminal during `session.start` cancels the job in the daemon: envelope `E_CANCELLED`, exit 1, no process of it left | the CLI dies without an envelope or something keeps running |
| terminal: verified files, vanished gateway (integration/cli) | `artifact.get --output` writes the frame only after its bytes hash to the descriptor; when the daemon is killed mid-command the CLI answers `E_SESSION` ("the daemon closed the connection"), exit 5, at once; the session dies with its gateway | a hang, an unverified file, or a survivor |
| review fixes (unit/cli06, integration/cli) | batch budget bounds each step; logged dry runs stay dry; batch reports stay within the result bound; a replayed session log maps old ids to new and stops what a failed replay started; `--output` errors, `--ndjson` on parse errors and repeated keys are envelopes | any of these |

## Step 07 — SDK, adapter and reference vertical slice

Run: unit (`unit/sdk07`) and `node --test --test-concurrency=1 tests/integration/slice.test.mjs tests/integration/web.test.mjs`
(real Godot sessions of the reference slice — headless, rendered and Web; about 5 minutes). Integration guide: `sdk/README.md`.

| Test | Protects | Fails when |
|---|---|---|
| T-SLICE-001 / G-SLICE (integration/slice) | through the CLI and the daemon: start the reference game, legal input at a tick, state read back (x = 240 after 60 ticks), 10 consecutive rendered frames captured in the engine, a frame fetched and verified, a clean exit, no process left, no game file changed | any step |
| T-ADP-ATTACH | five launches attach once at game clock 0 with one scene; a late attach is refused (`clock_moved_before_attach`); an ALWAYS-mode game is refused by the lint; an awaiting game attaches cleanly | an unobserved tick |
| T-ADP-REATTACH, T-CLK-BARRIER, T-CLK-UNTIL | the rule-made scene change re-attaches before the next tick; `until level == 2` stops at tick 338 in step, 1x, 10x, 20x and max; ignoring the barrier is caught | a different stop tick or an unnoticed barrier bypass |
| T-INPUT-GESTURE-AT-TICK | a dash tap at tick 10 takes effect once, at 10, in every mode (the second tap is inside the cooldown) | an edge on another tick, or twice |
| T-CLK-NODROP, T-CLK-RATE | the game's own clock equals the scheduler tick after 600 ticks at 1x/10x/20x (effective 1.0x, 9.98x, 19.96x measured); a seeded skipped tick is caught | a mismatch, or a skip goes unnoticed |
| T-CLK-HOLD | a 120-frame focus hold: `ticks_while_held = 0` at 1x/10x/20x; the input that ends the hold does not deadlock; ignoring holds is caught | game time moves while held |
| T-LOOP-EQUIV v2 | the game's own driver (realtime-fixed) and the scheduler at step, 1x, 10x, 20x give equal observations (tick, game clock, state hash) over a scenario with every rule and a hold; the controls modal, cooldown, dispatch, hold and barrier each fail | a mode differs, or a control passes |
| T-PHY-STEP | continuous and chunked stepping with pauses give equal digests at ticks 60, 300, 600 | a digest differs |
| T-RUN-EXIT | four sessions exit 0 with no engine error or leak | an error or leak in a log |
| T-ADP-DRIFT, adapter.conform | an unverified tree labels results `conformance: stale`; static and live conformance pass; a dry run records nothing; a wrong revision is `E_REVISION` | — |
| static conformance (unit/sdk07) | census fully classified (a planted rule is caught); each lint pattern refused; adapter seams; names; the SDK declares only `GamoStudioRunner` | a planted defect passes |
| Web slice / 07b (integration/web) | the QA build in Chromium: one game scene (the runner adopts the engine's), attach at clock 0, p95 round trip ≤ 80 ms (17 ms measured), the same state hash as natively after the same inputs, 10 consecutive frames written by the gateway from the runner's PNG bytes, no console or page error, no off-machine request, the loaded pack = the QA build | any of these |
| T-WEB-CACHE (integration/web) | a second Web session of the same source reuses the QA build | a rebuild |
| T-WEB-PACKDIFF (integration/web) | the QA pack and a release export of the same session copy differ only by `res://studio/**`, `run/main_loop_type`, one class-cache entry and `res://studio/` uids; a changed game file in the QA project is caught | an unexplained difference passes |
| Web execution point (integration/web; Step 05 BLOCKER) | `window.__gamoStudioRunner.post` returns without answering: the JavaScript callback only enqueues, the runner answers from its own frame | an answer inside the JavaScript call |
| **Added after the Step 07 review** (`architecture/REVIEW_STEP07.md`) | | |
| T-CLK-UNTIL with a gap (slice) | a 1 s gap between `time.set` and `time.advance`; the clock halts at the reported stop tick (338) in every mode | a free-running clock (B-1) |
| T-INPUT-GESTURE-AT-BARRIER (slice) | taps at 338/339/345 (the first tick of level 2 after the scene change and the banner hold) land exactly in step and 20x; realtime is exact or reports `input_late` | the edge lost in the barrier frame (H-3) |
| T-CLK-HOLD, banner (slice) | the level-2 banner holds game time 0.75 s of wall time: no tick between show and hide in step, 1x, 20x and realtime; ignoring holds is caught | Studio's hold gate removed (H-5) |
| T-ADP-ATTACH (slice, changed) | realtime and engine-fixed-step launches attach at game clock 0; the runner holds no token after its hello; a game starting at clock 4200 attaches cleanly | a late attach in realtime (M6) |
| T-ADP-DRIFT + session.verdict + SDK pin (slice, changed) | private repository: conform → verified/PASS; a changed line → stale/NOT-MEASURED; conform → PASS; realtime NOT-MEASURED; a hidden tick FAILs; `sdk_range ^0.1.0` → `E_VERSION` | every session `verified` (M1) |
| T-ADP-ELIGIBLE (slice) | an ineligible game started in realtime cannot be switched into step or engine-fixed-step | `time.set` bypassing the lint (H-1) |
| T-ADP-CENSUS, hold reasons, T-EFS-LINT, T-ADP-SYMBOLS (unit/sdk07, changed) | 6 census shapes, 2 hold-reason plants, 10 lint plants in scripts and scenes, aliases and node paths | the plants of the review (11 of 11 missed before) |
| Web stop while starting (web) | stop at 0/300/700 ms, while the page loads and while the start waits for the hello: answers within 6 s (the hello timer is 12 s), no browser connected, no unhandled rejection after the timer, heavy slot released | H-4 (mutations H-4a, H-4b) |
| Web token, bridge, one browser (web) | no token in the page; no global binding; the entry point cannot be replaced; a forged answer is ignored; a second Web session on the host is refused while one lives, and the heavy slot stays free | M-4, M-9 |
| T-WEB-CACHE (web, changed) | a poisoned cached `index.html` is rebuilt, never served | M-5 |
| unsupported / headless vs Web (web) | headless `capture.frames`, Web `capture.frame`, `exact` mode, Web 20x reported as measured, the Web late-attach knob honoured | M-8 |
| session cap per home, restart breach (gateway) | 4 + 1 sessions across two gateways → the fifth refused; restart after an own-game write → `E_CHECK_FAILED` | H-05-2, M-10 |
| L-1, L-2, L-6 (clock) | past tick → `E_TICK_PAST` natively; `until` on a missing field → `E_SCHEMA`; `input.batch` all or none | — |
| **Added after the Step 07 delta re-check** (mutations `step08/mutations_delta07.txt`) | | |
| T-INPUT-EVENT-HANDLERS (slice) | a game handling input in `_unhandled_input` receives each press once, at the same game tick, in its own driver, step, 1x, 20x (events continue across the reload) | inputs parsed while the tree is paused (N-1: 0/8 at EFS 1x) |
| N-3 (slice) | 20 switches out of realtime: no tick after the reply | the driver's commit kept |
| H-4 cold export (web) | a stop 150 ms into a measured cold export takes < 60 % of the rest of it | the export ignoring the stop (N-2) |


## Step 08 — Universal game clock and explicit time domains

Run: unit (`unit/clock08`) and `node --test --test-concurrency=1 tests/integration/clock.test.mjs`
(real Godot sessions of the reference; about 2 minutes). Normative: `architecture/TIME_DOMAINS.md`,
`architecture/CLOCK_CONTRACT.md` §11. Mutations that each of these catches:
`~/Workspace/gamo-studio-artifacts/step08/mutations.txt`.

| Test | Protects | Fails when |
|---|---|---|
| speed grammar (unit/clock08) | N, N/D, decimals, max, pause; reduced; ≤ 10,000; 1/1000x–1000x | a malformed or out-of-range speed is accepted |
| exact target, reference scheduler (unit/clock08) | the split int64 formula = BigInt wherever it fits int64 (float is not); no drift over a simulated day at 1/3x; pause runs and owes nothing; resume and speed changes never catch up | any difference |
| T-CLK-LINT (unit/clock08) | every lint rule finds its seeded site (scripts, scenes, shaders; not comments or comparisons); undeclared, misdeclared and forbidden sites fail; reasoned exceptions pass; an exception that matches nothing fails; the reference passes | a planted defect passes |
| TIME_DOMAINS.md (unit/clock08) | the document names every domain and consumer of `time.domains` | the two drift apart |
| T-CLK-ACCUM (integration/clock) | the runner's own `target_ticks` and `parse_speed` equal `clock.mjs` on 3,000 vectors incl. int64 extremes; the float formula is wrong on some (control) | the float formula (mutation: 139 of 3011 differ) |
| T-CLK-RATE | exact tick counts (scheduler and the game's own counter) at 1/4, 1, 2, 5, 10, 20x and max; effective speed within 10 %; an advance ends paused at its last tick; the §4 identity at 20x | an advance that keeps running (mutation) |
| T-CLK-PAUSE | pause at a final boundary; no tick and no debt while paused while the engine keeps iterating; step runs exact ticks and stays paused; resume never catches up; no pause in realtime; no step while running | resume without re-base (mutation: 1,875 ticks in 252 ms) |
| T-CLK-TRANSITION, T-CLK-ORDER | speed changes (1, 20, 1/2, 10, 5) and pauses during holds and dashes give the step-mode hash and the same (tick, seq) events at tick 400 | any difference |
| T-CLK-COMMIT | a re-base right after a committed tick never drops its input edge: 10 dashes under hundreds of `time.set` | the pre-Step-08 decision (mutation: no dash at all) |
| T-CLK-DOMAIN, T-CLK-SYSTIME | the wall-guard toast lasts 1.5 s of wall time at 1x (≈90 ticks) and 20x (≈1,800 ticks) and hides while paused at the paused tick; the dash cooldown is 30 ticks at both; the game's system clock is the host's | the toast or the cooldown follows the wrong clock |
| T-CLK-TIMESCALE | `Engine.time_scale = 20` keeps ~60 game ticks per wall second and moves 20× per tick: a different outcome than exact 20x (x 292 vs 150) | time_scale gives the exact outcome (then TIME_DOMAINS.md §1 rule 3 is wrong) |
| T-CLK-GUARD | a time_scale change under engine-fixed-step is recorded with its tick and refuses/fails the advance (`E_CLOCK_GUARD`); undone, the run continues; an unseeded run records none | the guard switched off (mutation) |
| restart | a restarted session starts at tick 0 = game clock 0, attached once | a tick before attach |
| **Added after the Step 08 review** (`architecture/REVIEW_STEP08.md`; mutations `step08/mutations_fix08.txt`) | | |
| Step 08 review H-1 | 25 advances from a running clock at max: `tick − from_tick = executed_in_request = 10` | a tick before the request counted |
| Step 08 review H-2 | 10 hidden ticks while running at 20x are all counted; a 3-tick clock jump across the reload → `reattach_jumps 1, hidden 3`; the verdict fails | hidden time absorbed by a tick or a re-attach |
| Step 08 review M-1 | a game-side `time_scale` change after tick 30 during an advance → `E_CLOCK_GUARD`, clock at 30 (EFS and step); a free-running clock pauses | the guard acting only before an advance |
| Step 08 review M-2 | storms of `time.set` at 1x (same speed; 1 ↔ 0.99) still run 50–66 ticks/s | a dropped or doubled partial tick |
| Step 08 review M-3 | segment, window and session effective speed hold after a pause; step idle counted apart; the wall buckets add up | decaying or inflated figures |

## Step 09 — Fixed-tick scheduler, physics, input timing and no-loss acceleration

Run: `node --test --test-concurrency=1 tests/integration/sched09.test.mjs` (real Godot sessions of the
reference and of a 30 Hz variant made in a private repository; about 3 minutes; the rendered case needs
Xvfb). Normative: `CLOCK_CONTRACT.md` §12; measured limits and the support matrix: `architecture/SCHEDULER.md`.

| Test | Protects | Fails when |
|---|---|---|
| T-SCHED-30HZ-20X | the 30 Hz reference at 20x: 600 ticks a wall second headless and rendered; rendered draws ~60 frames a second (~10 ticks a drawn frame); every tick the game's own (0 mismatches, 0 hidden) | ticks/s < 540, drawing every iteration, a skipped tick |
| T-SCHED-OVERLOAD | a seeded 25 ms tick: degrade runs every tick and reports ~0.65x; fail trips at a boundary with `E_CLOCK_OVERRUN` ("nothing was dropped"), counts only the deficit after the policy was set, refuses the next advance until reset; realtime under load loses time (19.9 ticks/s) | a dropped tick, a fail that does not stop, a stale deficit counted |
| T-PHY-PROJECTILE | a 720 px/s bullet hits the 8 px target at the same tick in step, 1x, 10x, 20x, max (61 at 60 Hz) and at 30 Hz (41, step = 20x); time_scale 20 tunnels through it | a different hit tick, or time_scale hitting |
| T-SCHED-RESPONSIVE | `time.state` answered during a 150,000-tick max advance (p95 measured < 100 ms); no script-level physics step in Godot 4.7 | reads blocked by an advance |
| T-IO-CADENCE | autosaves per game hour equal at 1x and 20x; ~20x the writes per wall second | a wall-time cadence |
| **Added after the Step 09 review** (`architecture/REVIEW_STEP09.md`) | | |
| Step 09 review B-1, H-1, M-2 | degrade keeps the debt within the bound and runs 1,199 ticks/s right after a 2.5 s overload at 20x (no burst); a tripped fail refuses resume; fail without a bound trips at the default | a catch-up burst (15,187 ticks/s before) |
| Step 09 review H-3 | 10,000 inputs in one batch answered in 41 ms; reads answered; the session runs on | O(n² log n) scheduling (minutes) |
| Step 09 review M-1 | during a 20x advance `time.set` (2 ms) and `time.pause` (8 ms) act at a tick boundary; the advance continues at 1x, then stops `paused` | controls queued behind the advance |
| Step 09 review M-3 | fire, dash and bullet hits under a 15 ms load at 20x (degrade, fail) equal step mode with the hash | an overload-only change of outcome |
| Step 09 review L-1 | the 30 Hz bullet tunnels at one of four firing positions; step = 20x for each | — |
| Step 09 review L-4 | Godot's catch-up under the game's driver: 8.00 steps a frame (cap 8), the rest dropped; the probe returns capability levels | — |
| **Added after the Step 09 delta re-check** | | |
| Step 09 delta D-1, D-2 | a mode change (step, realtime) during a running advance is refused with `E_SESSION` and the advance completes; 20 advances ended by a pause each count every tick (`tick − from_tick = executed_in_request`) | an advance left unanswered by a mode change; a pause counting one tick short |
| Step 09 delta D-3 | two `menu` taps on consecutive ticks give two toggles (send and batch) | equal-tick inputs reordered (the second tap lost) |
| Step 09 delta D-6 | a request handled for 12 s does not end the session (watchdog 10 s) | the time spent answering counted as a lost link |

## Step 10 — Time-aware animation, FX, audio, UI and background systems

Run: `node --test --test-concurrency=1 tests/integration/present10.test.mjs tests/integration/present10r.test.mjs` (headless and rendered
sessions of the reference; about 3 minutes; needs Xvfb). Normative: `architecture/PRESENTATION.md`.

| Test | Protects | Fails when |
|---|---|---|
| T-PRES-PHASE | coin spin phase, the game-time notice, the shader pulse uniform and the sound triggers equal at ticks 25/75/130 in step, 1x, 10x, 20x, max | a consumer on wall or frame time |
| T-PRES-FRAME-AT-TICK | the rendered frame at ticks 30 and 100 is pixel-identical in step, 1x, 10x, 20x; a paused tick draws the same picture twice (marked a repeat); control: a shader `TIME` glow changes while the tick does not | any presentation not bound to ticks |
| T-EVD-CONSEC | a capture never skips a tick between frames; at max 10 frames = 10 ticks = 10 pictures; at 10x repeats are marked; paused captures are all repeats | frame duplication counted as evidence |
| T-PRES-AUDIO | the trigger trace is the same at 1x, 10x, 20x; playback muted above 1x (auto), `play` and `mute` honoured | a voice storm, or triggers lost with the sound |
| T-PRES-SLOWMO-PAUSE | at 1/4x the 30-tick notice lasts ~2 s of wall time; paused, it keeps its tick | a notice on wall time |
| runtime overhead | measured max ticks/s headless, with a per-tick trace, rendered with `draw_hz` 60 and drawing every frame (all > 600) | — |
| **Added after the Step 10 review** (`tests/integration/present10r.test.mjs`, `architecture/REVIEW_STEP10.md`) | | |
| T-PRES-RUNNING (`B-1`) | frames captured while running at 1x, 20x and max are each the paused picture of their tick (fresh 7/7, 12/12, 12/12); repeats equal their source | idle consumers drawn a tick ahead of physics (the reviewed gate) |
| T-EVD-ALPHA (`M-5 and T-EVD-ALPHA`, CLOCK §7 as amended) | at 1/2x every frame between ticks is a repeat with the picture of its `source_frame`, across two capture requests | repeat marking per request; sub-tick drawing claimed as a new tick |
| T-PRES-CONDITIONS (`M-1, M-2`) | a planted unseeded emitter, physics interpolation, GPU particles under a draw cap are reported in `capture.frames`, `session.verdict` and `time.set` warnings | a broken by-construction claim accepted silently |
| T-PRES-AUDIO-UNPACED (`H-1`) | under `auto` no tick runs with sound on away from real time: step mode, `time.step`, 20x, max, 1x all 0; `play` counts 120 | step mode or `time.step` audible at hundreds of x |
| T-PRES-MUSIC (`H-2`) | the music loop's playback over wall time: realtime 0.999, 1x 0.992 (0.9–1.1); 1/4x under `play` 0.361; auto mutes 1/4x | sound chopped by the tree's pause between ticks at 1x |
| T-PRES-MUTE (`M-6`) | the game's own master-bus mute survives Studio's 20x → 1x; realtime gets the sound back | Studio overwriting the game's mute, or a mute left on in realtime |
| T-PRES-JOB (`M-7`) | level 2 is loaded on a worker thread; exit at 337 and level 2 attached in step, 1x, 20x; realtime without clock jumps | ticks run while the barrier should hold (no `deferred_rule_effect`) |
| `L-1`, `L-4` | `presentation` readable at tick 0; a capture of 601 frames refused | an empty projection at tick 0; an unenforced budget |
| T-CLK-LINT (Step 10 review M-3, unit) | shader `TIME` in GDScript strings (also triple-quoted) is a site; `game_time`, a "TIME LEFT" label, a comment are not; a helper returning shader text is a site; a "TIME LEFT" label in a shader-building function is not | a string shader's engine time missed by the lint |
| **Added after the Step 10 delta re-check** | | |
| Step 10 delta N-1 (unit) | `'"""'` in an ordinary string or comment opens no block: functions stay apart, a wall read is attributed to its own function | merged functions hiding a game-rule wall read |
| Step 10 delta N-2 | while Studio holds the sound off, the game's unmute and a 6 dB volume at 20x: 0 audible ticks, −80 dB held, 6 dB recorded; a mute at 20x is the game's at 1x | the game's mute overwritten or lost |
| Step 10 delta N-3 | a GPU emitter planted mid-run under `draw_hz` 30, with no scan: the capture reports `gpu_particles_skipped_draws` | an emitter between scans called exact |
| Step 10 delta N-4 | the first capture of a paused tick is its evidence frame (`first_capture_of_tick`); a second capture is not | a paused tick with no evidence frame |

## Step 11 — State inspection, telemetry and event observability

Run: `node --test --test-concurrency=1 tests/integration/observe11.test.mjs` (headless sessions of the
reference; about 2 minutes) and `node --test tests/unit/observe11.test.mjs`. Normative:
`architecture/OBSERVABILITY.md`. Mutations: `~/Workspace/gamo-studio-artifacts/step11/mutations.txt`.

| Test | Protects | Fails when |
|---|---|---|
| T-OBS-INPUT | a move and a dash on the reference change `player.x` and `player.dashes` (state.diff from a `state.keep` read), a `dash` event at tick 10, and the player entity agrees with state.get | reads that do not reflect input |
| T-OBS-DECLARED | undeclared paths refused (`E_UNSUPPORTED`); a declared-but-absent path is `present: false`; class, type, unit stated; the canonical leaves of `all` equal the declared canonical fields | absent read as zero; a projection that drifts from the game |
| T-OBS-REDACT | the save path and the user folder are masked with a 12-hex hash; nothing of `$HOME` leaks | a private value in an answer |
| T-OBS-ENTITY | stable ids and totals (6 at start); pages; a collected coin `found: false`; a bullet with `vx` 720; undeclared kind and limit 1,001 refused | unstable ids, unbounded pages |
| T-OBS-EVENTS | the 256-event ring: `lost` = events no longer held; pages of 50 cover the window once in order; kind filter; tail | silent truncation, gaps or repeats |
| T-OBS-SUBSCRIBE | a long poll answered by the runtime within 3 s of the event; empty at its deadline; cursor continues; another session's cursor refused; events never cross sessions | polling-only delivery; cross-session leaks |
| T-OBS-TORN | 400 reads at `max`, 0 torn: the idle-phase coin spin and the physics-phase shader uniform match the tick of every read (161 reads deferred to the next boundary) | a read answered between a tick's physics and idle phases |
| T-OBS-READONLY | 600 reads of every kind at a paused tick: hash, tick and game clock unchanged; static check of the adapter's read functions (unit) | mutation through a read endpoint |
| T-OBS-COST | measured against a yardstick in the same run (medians of 3 × 60,000 ticks at max): idle 48,115 ticks/s > 1.4 × one state hash per tick (23,415); a 50 Hz reader (98 reads) 43,105 (> 80 % of idle); per-tick work counter 0 idle and with the reader | per-tick debug cost when nothing observes (an always-on hash fails it) |
| T-OBS-LIMITS | selector depth 9 refused; `max_bytes` 64 → the summary, `truncated: true`; 63 refused; a kept read of another session cannot be diffed (`E_PATH`) | unbounded answers; cross-session artifacts |
| unit T-OBS-DECLARED / T-OBS-REDACT / T-OBS-READONLY | the projection rules and the static read-only check (aliases, node references, copies) | — |
| **Added after the Step 11 review** (`architecture/REVIEW_STEP11.md`) | | |
| T-OBS-TRACE | 25,000 traced ticks: the ring keeps the newest (18,001–20,000 rows), counts the dropped ones, pages of 2,000 without gaps | an unbounded trace that cannot be read |
| T-OBS-ROTATE | ids scoped to a scene generation (`scene_changed` after the level change); a cursor past the last event refused; `after_id` pages a live set; 0 reads refused across a level change at 1x; `selects` answers several paths of one tick | reused ids taken for the same entity; silent event loss; refused reads |
| T-OBS-PRIVATE | no `$HOME` in session start/probe or a path error; the 65th pending subscription refused; no coin left → `coin_rotation` absent | private paths in answers; unbounded subscriptions; absent read as zero |
| T-OBS-READONLY-RUN | the reference with a storm of every read kind between ticks equals the run without: the state hash at every tick through the level change and two rendered frames | a read that changes the game later or only in presentation |
| unit T-OBS-READONLY (H-3), T-OBS-PROJECTION (L-5, L-6) | the 19 write forms of the review and a read disabling the exit are caught; a redacted wildcard or canonical field refused | a lint that misses writes; a projection check with no failing case |
| present10r Step 11 review of N-2, N-4; unit of N-5 | a game setting its volume every frame is re-silenced within the frame and counted; `capture.frame` is a first capture; shader TIME as an operand in helpers, not labels | — |

Step 11 delta corrections (`architecture/REVIEW_STEP11.md`, runs `step11/fix11d_run*.log`):

| Test | Protects | Fails when |
|---|---|---|
| T-OBS-BOUNDS | Korean event data (150 × 18 KB and one 360 KB event) answered under the wire limit by `events.since` and `events.tail`; the oversized event is a stub a cursor passes; root's last child is the game's scene; `trace.get` past its last row refused; with no scene, a read ends at 2 s with `E_SESSION`, counted once | character-counted bounds; a read waiting forever; the late node visible to the game |
| T-OBS-KEEP | a kept read edited with its inner checksum recomputed is refused; 8 concurrent keeps under a quota of 4 keep exactly 3 more | a checksum only inside the file; a quota checked outside a lock |
| T-OBS-COST (runner share) | the runner's share of an idle iteration at `max` ≤ 0.60 (measured 0.574–0.576) | a cost inside the runner (150 additions per iteration: 0.609) |
| unit T-OBS-READONLY (delta), T-OBS-PROJECTION in conformance, LineDecoder bytes | 10 further write forms caught, 5 clean forms not flagged; the conformance wiring of the projection check; byte-counted lines and split characters | — |

## Step 12 — Snapshots, checkpoints and safe restoration

Run: `node --test --test-concurrency=1 tests/integration/snapshot12.test.mjs` (headless sessions of the
reference; about 3 minutes) and `node --test tests/unit/snapshot12.test.mjs`. Normative:
`architecture/SNAPSHOTS.md`. Mutations: `~/Workspace/gamo-studio-artifacts/step12/mutations.txt`.

| Test | Protects | Fails when |
|---|---|---|
| T-SNAP-EXACT | a checkpoint taken while running at 20x, restored into a new isolated session, continues with the same state hash at each of the next 250 ticks (across the level change) and the same tick-driven presentation; particles reported `restored_particles` | lost queued inputs, held actions, RNG, float precision |
| T-SNAP-LEVEL | a checkpoint requested during the level-2 banner hold is refused (`held: banner`); a level-2 checkpoint restores through the game's hand-off, continues 120 ticks exactly, no clock jump | a hold captured; a level rebuilt wrongly |
| T-SNAP-INPLACE | `snapshot.load` rewinds to a checkpoint with bullets in flight and replays the same 200 ticks; a checkpoint mid-dash restores and continues; a running clock is refused (`E_SESSION`) | entities collected in the rewound run not re-created; a load under a running clock |
| T-SNAP-ROLLBACK | a restore failing halfway and one reaching another state are rolled back: hash and tick as before | a half-applied checkpoint left in place |
| T-SNAP-REFUSE | flipped byte `E_CHECK_FAILED`, truncated `E_SCHEMA`, newer format / other game / other build `E_VERSION`; a refused file changes nothing; `allow_build_mismatch` applies as `exact: false`; `snapshot.list` statuses | a corrupt or foreign checkpoint applied |
| T-SNAP-BACKUP | overwrite keeps the previous as backup; a damaged file loads from the backup with a warning; 6 concurrent saves of one name leave a valid file and no temporaries; an existing name without overwrite `E_REVISION` | lost previous checkpoint; torn files |
| T-SNAP-FILES | the game's declared saves are part of the checkpoint: a rewind removes the abandoned run's save; preferences the game wrote after the checkpoint survive byte for byte; the autosave and exit save after a rewind equal the straight run's; a restore puts the checkpoint's save in the new session and no preference of the source; real user folders untouched | stale saves after a rewind; preferences rolled back; files of another session |
| T-SNAP-CONTACT | checkpoints on the floor (58), sliding (120) and in the corner (330) continue exactly for 60 ticks, restored and in place; a grounded body in contact is refused | engine contact state not carried (review B-1) |
| T-SNAP-PHANTOM | collect a coin, stand on its spot, rewind in place: 140 ticks equal, the coin collected once | physics-server state of the abandoned run (review B-2) |
| T-SNAP-PRESENTATION | presentation equal to the straight run at each of 36 ticks right after a restore during the notice fade | restore_presentation, notice, build tick not restored (review H-1) |
| T-SNAP-WHOLE | a restore that leaves the RNG state behind is refused by the whole-state check and rolled back; a malformed pending input is `E_SCHEMA` in under 5 s, nothing changed | an `exact` verdict that rests on the projection hash alone; a hang on a bad body |
| T-SNAP-RACE | a step sent with a failing load: its ticks stand (4 trials) | a rollback undoing another client's work |
| T-SNAP-AREAS | a bullet in the target and the player in the exit refused with the reason; a load from the exit refused before anything changes; a failed load while touching a coin leaves the pickup at 166 | area refusals unexercised; a lost pending contact (delta NEW-2) |
| T-SNAP-TIMELINE | a cursor from before an in-place load refused; a subscription across it answered `rewound`; new cursors name the timeline | events skipped silently after a rewind |
| T-SNAP-HUD | rendered: the HUD region of the restored frame equals the straight run's | presentation restored at the wrong tick |
| T-SNAP-WEB | a Web checkpoint: in place 120 ticks exact; restored natively (runtime_changed) 120 ticks exact | Web untested |
| T-SNAP-GUI | a mouse hold and a touch hold on the DASH button refuse a checkpoint ("a GUI control is held"); after the release it is taken | a held control's state lost by the rebuild (delta NEW-1) |
| T-SNAP-BOUNDS | a checkpoint naming level 3 refused in under 10 s, the session goes on; a checkpoint larger than one answer refused with its size | an endless rebuild loop; a timeout instead of a reason (NEW-3, NEW-4) |
| T-SNAP-CONTROLS | `time.resume` 0–40 ms into a load: refused while the load holds the session, never a half-applied state | a clock control breaking the transaction (NEW-5) |
| T-SNAP-EDGES | an environment interval refused; an apply outside the private folder refused, nothing applied; ordinary answers keep short floats | untested refusals (NEW-9) |
| T-SNAP-UNSUPPORTED | realtime refused (no tick boundary); a focus hold refused (`held: …`); the session goes on | an unrepresentable state captured |
| unit T-SNAP-STORE / T-SNAP-MIGRATE / T-SNAP-COMPAT / T-SNAP-CRASH / T-SNAP-SCHEMA / T-SNAP-COMPARE / T-SNAP-PROCESSES | read back exact (floats), corrupt/truncated detection, one backup and recovery; formats 0 and 1 migrated, a newer format never recovered from a backup; every build field incl. the engine, another runtime reported; a complete temporary recovered and put in place, a damaged file never pushes out the backup; nesting and contract refusals; the whole-state comparison; eight processes per name | — |

## Step 13 — Deterministic replay, input recording and divergence diagnostics

Run: `node --test --test-concurrency=1 tests/integration/replay13.test.mjs` (headless and one rendered
session of the reference) and `node --test tests/unit/replay13.test.mjs`. Normative:
`architecture/REPLAY.md`. Runs and mutations: `~/Workspace/gamo-studio-artifacts/step13/`.

| Test | Protects | Fails when |
|---|---|---|
| T-RPL-EQUAL | a recorded run of the reference (held moves, a dash, a key gesture, the level change) plays back equal — every tick hash, input and event — in step mode and at 1x, 10x and 20x | a speed dropping or reordering inputs; a recorder missing inputs |
| T-RPL-DIVERGE | one input moved by a tick: the first divergence names tick 250, the `player` field, the dash recorded there and missing in the play; first input and first event differences | divergence reported late, without fields, or not at all |
| T-RPL-SEEK | seek forward runs on; seek back (fresh copy for a tick-0 replay) gives the recorded hash and a byte-identical rendered frame at the tick; seek to an earlier tick too | an in-place rewind that leaves particles different; a rewind that does not match the recording |
| T-RPL-ENV | a recorded focus-out/in replays equal; against the run without it the first divergence is at the focus tick and the first input difference is the focus | inputs applied while held not recorded (the replay waits forever) |
| T-RPL-INPUT-EQUIV | a dash by the CLI action, the Space key, a mouse click and a touch on the on-screen DASH button: the same game tick for tick, each recorded at its own level; `hold_ms` 500 = 30 ticks | gesture positions not mapped through the stretch transform; wall durations recorded as wall time |
| T-RPL-FIXTURE | a recording with a privileged edit is `fixture`, refused without the fixture permission from a fresh start and from a checkpoint, equal with it; a normal replay carrying a fixture entry refused; the runner refuses fixture entries outside a fixture session; a `skip_tick` addressed to tick 40 replays there | privileged edits played without permission (review H2); fixture entries at the wrong tick (M2) |
| T-RPL-PROVENANCE | source tree, engine binary, adapter, SDK, identity in the header; one changed byte `E_CHECK_FAILED`; another build reported as a configuration difference (`equal: false`, no tick divergence) | a tampered replay played; a build change hidden |
| T-RPL-CHECKPOINT | a recording started at tick 100 begins from a start checkpoint of its own; a `mark` pending at that checkpoint lands once (recording, play, after a rewind) and is not in the recording; the play is equal in state and logs; a seek back runs the checkpoint path; past the end refused; the start tick checked | inputs pending at a checkpoint applied twice (review B1); an unexercised rewind path |
| T-RPL-UNCOMMIT | a `mark` at a tick taken back by a focus-out, and one at the first tick of level 2, replay equal in state and logs | a recording of the re-application order (review H1) |
| T-RPL-INPUT-HOLD | at a focus tick and at the banner tick, the action, Space, a click and a touch on DASH each dash once, at the tick | gestures lost in a hold or a take-back (review H3) |
| T-RPL-NAMES | a name is refused at `record.start` when it exists; the first replay stays playable; a changed start checkpoint is `unusable` in the list and `E_CHECK_FAILED` at play | a reused name breaking a replay (review H4) |
| T-RPL-EVENTS | 300 marks over 900 ticks: every event kept, none lost, logs equal; `every: 3` records 10 of 30 ticks; realtime refused to a recording | events read once from a 256-event ring (review M4); `every` and realtime untested |
| T-RPL-UI | a click beside the button and on a disabled button do not dash; on the enabled one it does | UI semantics untested (review L9) |
| unit T-RPL-EQUALITY / T-RPL-TOLERANCE (sound) / T-RPL-CONFIG (tooling) / T-RPL-STORE (type) | equal needs state, logs, build and end tick; an undeclared sub-path and a missing value are not excused; SDK and adapter content hashes compared; a normal replay with a fixture entry and an unknown type refused | — |
| unit T-RPL-COMPARE / T-RPL-TOLERANCE / T-RPL-CONFIG / T-RPL-STORE | first divergence with fields and inputs; tolerance profile (declared fields within epsilon only; exact by default; a missing tick is a divergence); configuration differences; checksum, header validation, names | — |

## Step 14 — Capture and evidence: screenshots, frames, video, audio, traces

Run: `node --test --test-concurrency=1 tests/integration/evidence14.test.mjs` (rendered and Web sessions of
the reference; ffmpeg for independent decoding and video). Normative: `architecture/EVIDENCE.md`. Runs and
mutations: `~/Workspace/gamo-studio-artifacts/step14/`.

| Test | Protects | Fails when |
|---|---|---|
| T-EVD-HEADLESS | screenshot, frames and video refused on a headless session ("draws nothing"), nothing written; `capture.capabilities` per runtime (headless audio yes, Web audio no) | a blank picture passed off as evidence |
| T-EVD-LANDMARK | 12 consecutive real frames of a 640×360 game in a 960×540 window: the landmark's magenta (decoded by ffmpeg) within 1.5 px of where the game's rule and the frame's transform put it, moving 3 canvas px a tick; complete, no gap; manifest with game, scenario, identity, DPR, window state; the landmark's texture and animation named | a wrong transform; missing metadata |
| T-EVD-OCCLUSION | the landmark under the DASH button is `covered_by: ["DashButton"]`; in the open it is not | occlusion unreported |
| T-EVD-GAPS | a planted missed frame and a planted failed read are reported (gap of 1, one failed frame with no file, 9 pictures for 9 reads); the same capture without faults is complete | gaps filled, failures substituted |
| T-EVD-SPEED | at 20x with 60 Hz drawing the frames the screen showed are ticks apart (≥ 5 per frame) and say so; the default capture draws every tick; `capture.ticks` draws ticks 100–110 of a replay one by one at the recorded state, the landmark moving 3 px a tick | skipped phases invisible |
| T-EVD-SHEET | a contact sheet's first cell is pixel-identical to the first frame (decoded independently); cells list their frames | a lossy or misplaced sheet |
| T-EVD-VIDEO | an ffv1 video of 30 frames decodes to exactly the PNG frame set (frame checksums); VP9 says lossy; no encoder → refused with the reason | a lossy video called lossless; a missing encoder hidden |
| T-EVD-AUDIO | the game's mix: silent before any sound, the dash at 1x, the mix at 10x while Studio silences the game (`studio_silenced`), wall-time timing stated | a recording of the fader's output; silence passed off as a recording |
| T-EVD-CLI-WEB | the CLI captures the native window and the Web canvas; `artifact.get` returns each verified by hash; the landmark is in both pictures; no machine path or user name in the manifests; Web audio refused | — |
| T-EVD-REDACT-BUDGET | a redacted box is black and listed, the unredacted picture not kept; paired state equals `state.hash` at the frame's tick; past the evidence budget a capture is refused | — |

## Step 15 — Asset Studio: fixed grid, atlas, import and provenance

Run: `node --test --test-concurrency=1 tests/integration/asset15.test.mjs` and `node --test
tests/unit/assets15.test.mjs`. Normative: `architecture/ASSETS.md`. Runs and mutations:
`~/Workspace/gamo-studio-artifacts/step15/`.

| Test | Protects | Fails when |
|---|---|---|
| T-AST-FLOW | the Corn tool icons (read-only) imported with licence and provenance, sliced from their manifest (11), accepted by the `icon128` spec, packed to the same bytes twice and in a fresh store; each sprite maps to its source hash and rect; the original read-only; the game's file unchanged | non-deterministic output; lost provenance; a game file touched |
| T-AST-REJECT | an opaque-paper sheet: every cell rejected (`opaque_background`), nothing packable; the same on real alpha: the spilling cells rejected (`overlap`, `margin`), only the clean one packed | a bad atlas accepted |
| T-AST-EXPORT | the exported atlas (lossless, mipmaps) imported by Godot in a scratch project; the game untouched | an export that does not import |
| T-AST-PREVIEW | three icons drawn at half scale in a rendered 640×360 reference: content where and as large as the spec says (±2–3 px), margins leave the background unchanged | wrong scale; opaque margins |
| T-AST-CLI | `asset.inspect` and `asset.list` through the CLI | — |
| unit T-AST-GOOD / BAD / ISLANDS / PACK / CORN | each check on sheets built pixel by pixel; packing deterministic in any input order, padding kept, edges extruded, pages split at the limit, an oversized sprite refused; the Corn icons as their manifest says | — |

## Step 16 — Animation Studio: direction, anchors, grip and frame QA

Run: `node --test --test-concurrency=1 tests/integration/animation16.test.mjs` and `node --test
tests/unit/animation16.test.mjs`. Normative: `architecture/ANIMATION.md`. Runs and mutations:
`~/Workspace/gamo-studio-artifacts/step16/` (13/13 caught).

| Test | Protects | Fails when |
|---|---|---|
| T-ANIM-RENDER-CORN | Corn's idle, walk and chest-registered idle→walk (read-only), drawn by the engine one tick a frame at draw scale 0.5, facing left (the art) and right (its mirror): every frame's feet and height within the limit derived from Corn's spec (2 image px), the facing measured from the silhouette, the engine's phase = the clock's at every tick, ≥10 consecutive ticks, sheet and slow-motion kept; the game untouched | a mirror placed off its anchor; facing inverted; a frame drawn at the wrong tick |
| T-ANIM-PHASE-GRIP | a built strip (distinct heights, anchor off centre, durations 3/1/4/2): at every tick the trace and the pixels show the frame the clock names; a tool lands its grip on the hand both ways; the cell-rule mirror (H-001 class) fails by 32 px | phase off by a tick; mirror not about the anchor; tool grip not mirrored |
| T-ANIM-REFUSE | a misregistered and a mirrored strip refused with the frame and reason; Corn's unregistered chest drifts at the idle→walk seam, registered it holds (through the commands); a changed atlas refused | a bad clip accepted; registration not applied |
| T-ANIM-CLI | `animation.list/inspect/validate` through the CLI = the registry | parity lost |
| unit T-ANIM-CORN / CORN-CHEST / BAD / PHASE-MIRROR | Corn at its own limits (a walk's bounce caught unless declared); the chest-anchor negative fixture; a misregistered, mirrored, low-feet and flickering strip; excused frames keep their reason; exact phases (loop and one-shot); placement rules; facing; a moved chest annotation caught by the pixels | — |

## Review corrections, Steps 12–16 (2026-12-15)

Each test fails if its correction is reverted. Mutations:
`~/Workspace/gamo-studio-artifacts/mutations_review_corrections.txt`. Resolution tables in
`architecture/REVIEW_STEP12.md` … `REVIEW_STEP16.md`.

| Test | Protects |
|---|---|
| unit `T-SNAP-STALE-LOCK` | a dead writer's lock is broken; a late breaker puts a live lock back; a lock taken away mid-write refuses at the fence; a live writer's old lock is never broken (Step 12 NEW-6) |
| `T-SNAP-EDGES` (rewritten), `T-SNAP-QUEUED` | the environment interval's own refusal (hold control on) and as the hold `environment`; full-precision floats only in checkpoints; a load that timed out in the queue is never applied (NEW-9, NEW-10) |
| `replay13r`: `T-RPL-R-TAP`, `-START`, `-FIXTURE`, `-M7`, `-NAMES`; unit `T-RPL-M7` | a tap ends the banner hold inside it, a click on DASH still waits; one tick for a start on a running clock; no recording over active fixture controls, a fixture seek needs the permission; `until_tick`, lost events, `pending_at_start`, a fresh seek leaving no session; the name claim is a lock; old start checkpoints removed; the header check on read; version strings compared (Step 13 delta-2) |
| `evidence14r`: `T-EVD-R-TICKS`, `-OCCLUSION`, `-SLOW`, `-BUDGET`, `-SHEET-GET-REPEATS`; unit `T-EVD-R-EVENTS`, `T-EVD-R-CANCEL` (an unfinished set swept after the next accepted capture, delta-2 R1), `T-EVD-R-MEDIA` (audio and video media types, R2) | nothing compared is no match; occlusion by draw order; slow captures refused, timed-out ones cancelled and removed; the budget is hard and home-wide; incomplete sheets say so; `artifact.get` checks the recorded hash; repeats across a failed read; paired events of the captured ticks only, all pages, errors not swallowed (Step 14 review) |
| `asset15r`: `T-AST-R-STALE`, `-RECTS-PATHS`, `-VERSIONS`, `-SLICE-EXPORT`, `-PREVIEW`, `-TILE`; unit `assets15r` | a re-slice is validated before packing; rect and path confinement; licence and versions; island removal, lossless export, a failed export finished; the preview where it was asked, at Corn's real HUD scale; Motorio's opaque snow tile; size and anchor x; overlap across the edge; island pixels only; halos (Step 15 review) |
| `animation16` (delta-2): `T-ANIM-DELTA2` | a mirror by a negative x scale observed mirrored; a sprite animated by its region read by the region it draws; a flicker `max` above 1 refused (L1–L3) |
| `animation16`: `T-ANIM-OBSERVE`, `T-ANIM-SEAMS-STOP`, and the reworked `T-ANIM-RENDER-CORN` / `T-ANIM-PHASE-GRIP`; unit additions in `T-ANIM-BAD` | the game's own sprite checked tick by tick and at 20x; seams and stop; frame and facing from reference renders, with a tool too; the turn jump; size-bounded exceptions (Step 16 review) |

## Step 17 — Game data, transactional config and content authoring

Run: `node --test --test-concurrency=1 tests/integration/content17.test.mjs` and `node --test
tests/unit/content17.test.mjs`. Normative: `architecture/CONTENT.md`. Runs and mutations:
`~/Workspace/gamo-studio-artifacts/step17/`. The integration tests change the reference's real data files
and restore their bytes in `finally`.

| Test | Protects | Fails when |
|---|---|---|
| T-CNT-RUNTIME | cooldown 30→10, exit price 3→4, landmark asset → cyan, block 1 → x 420, DASH → "GO", changed through the CLI as one two-file transaction (refused without `--allow authoring`; a dry run writes nothing); new sessions show every change in play, a running one keeps its values and is named; the revert gives the exact bytes and the old play; the audit log | a change not seen in play; a claimed live update; an inexact revert |
| T-CNT-REFUSE | dangling reference, missing asset, wrong unit, non-whole ticks, an id edited, a stale revision: refused, nothing written; a two-file change failing at its second file rolled back (both files intact, no temporary, audit `rolled_back`); a hand edit outside Studio moves the revision, is reported, and is never overwritten | data written past a check; a half-written change |
| T-CNT-SPEEDS | after a change, the same state hash at tick 300 in step mode and at 10x and 20x | the data breaks the time contract |
| T-CNT-MIGRATE-SCHEMA | v1 → v2 by the adapter's migration to the shipped bytes; the dry-run plan; the schema's roles and units; CLI = registry for schema/list/get/validate | a lossy migration; parity lost |
| unit T-CNT-CORE-* | canonical text and the revision; roles, units and paths; references, assets, duplicates, bounds; diffs and pointers | — |
| T-CNT-CRASH | review H-1, delta N-1: a writer killed between its renames; a read changes nothing and reports a pending recovery; an edit made after the crash is kept; the next write, from another home, puts back only what the dead writer put there and audits it in both homes | a read that rewrites files, or a recovery that loses later edits |
| T-CNT-TWO-HOMES / T-CNT-PRICE / T-CNT-DATA-FOLLOWED / T-CNT-LINKS-DRYRUN | review M-4, M-6, M-3, L-5, L-3: one commit from two homes racing; the exit's price alone; the game follows the data it is validated against; a data file that is a link refused; a dry run writes nothing | a lost write; a price, item or speed the game ignores |
| T-CNT-LOCAL-REVERTS / T-CNT-DATA-FOLLOWED2 | delta R03, R07, R08, R11, R12, N-4: "changed by Studio" against "changed outside Studio"; a revert over a later change refused, one revert per transaction; a session's stale mark cleared when its change is reverted; the exit's place and the player's speed from the data | a wrong local-change state, a double revert, a game that ignores the data |
| unit T-CNT-CORE-DELTA | delta N-2, N-3, R01, R02: `next: null` refused; a level's scene must declare that level; a `..` asset path refused; a coin above the arena out of bounds | data that validates and breaks the game |

## Step 18 — Scenario Lab: fixtures, legal input and reproducible runs

Run: `node --test --test-concurrency=1 tests/integration/scenario18.test.mjs` and `node --test
tests/unit/scenario18.test.mjs`. Normative: `architecture/SCENARIOS.md`. Runs and mutations:
`~/Workspace/gamo-studio-artifacts/step18/`. T-SCN-REGRESSION changes the reference's data file and
restores its bytes.

| Test | Protects | Fails when |
|---|---|---|
| T-SCN-CLI | the CLI alone: the library listed; completion run twice (same tick 338, hash, verdict: `repeatable`); a fixture scenario refused without `--allow fixture`, run with it as fixture-assisted, not earned; reports | a run that does not repeat; a fixture without the permission |
| T-SCN-LIBRARY | all ten reference scenarios pass with their labels: the sparkle earned at 360 in legal (headless) play, not earned when forced at 60; synthetic checks synthetic; rendered at 1x natural, at 20x accelerated, with the same verdict and state | a wrong label; a scenario that no longer holds |
| T-SCN-TAINT | a checkpoint saved with a fixture control on records it; an ordinary caller cannot start from it; a run from it is fixture-assisted; a failed precondition runs nothing; `scenario.load` gives the start with its inputs scheduled | a checkpoint taken with a control on read as clean |
| T-SCN-DEADLINE | a run past its wall deadline and a run whose clock runs too slowly to tick end with that reason and fail | a slow run that passes without its end |
| T-SCN-LAUNDER | review F1, F5: a control turned off before the save (coins, rng_seed), a tainted checkpoint restored and saved again, and a replay recorded from it all stay fixture-assisted; ordinary callers are refused; an ordinary session takes no fixture control | fixture help laundered into earned play |
| T-SCN-HANG | review F3: a game frozen by the runner during a run is caught by the stall watchdog within its bound, or ended by the deadline; a report and a package are written either way, and the session is stopped | a hang that ends without a report, or only at the deadline |
| T-SCN-PACKAGE | review F4: a changed scenario, a manifest edited with its hashes, and a different home copy of the replay are refused; without a daemon nothing is put into the home | a package whose answer depends on the home, or an edit that goes unseen |
| T-SCN-FILES | review F10, F14: `files.read` refuses another root and a `..` path; a save that is not JSON is said so; a synthetic scenario naming a write command is refused | a read outside the session's folder, or a misleading file verdict |
| T-SCN-LONG-REPORT-VALIDATE | review F7, F9, F12: a run in bounded advances carries its predicate across them; a cancelled run ends as cancelled; the report gives the newest of each scenario; an input before a checkpoint start is refused by validate and run (`E_TICK_PAST`) | a long run that fails as an error, or an input in the past that fails as an internal error |
| T-SCN-DELTA-LOWS | delta L-D3: a 1x run in advances shortened by the test hook takes at least 3 (SM-R); a scenario whose fixtures are all off is fixture-assisted, and predicted so (SM-B). With T-SCN-LAUNDER route 5 (the replay's start checkpoint carries the taint, N1), T-SCN-FILES (`E_PATH` from the runner, SM-H) and T-SCN-LONG-REPORT-VALIDATE (an input inside a checkpoint-start run, L-D1) | a long run in one advance; a fixture session labelled earned; a laundered replay start |
| T-SCN-REGRESSION | a regression injected into the data fails completion; the package reproduces it tick for tick; after the fix the scenario passes and the replay diverges near the exit tick | a failure that cannot be reproduced |
| unit T-SCN-REPEATABLE / FORMAT-DELTA | `repeatable` false on another hash, tick or verdict; inputs at or before a checkpoint start; `..` save paths; a not-JSON save; an end field | a repetition called repeatable, or a misleading verdict |
| unit T-SCN-FORMAT / PROVENANCE / CHECKS | the library valid and complete; broken scenarios refused with the reason; every label and `earned`; every kind of check | — |

## Step 19 — Time equivalence: the accelerated test matrix

Run: `node --test --test-concurrency=1 tests/integration/timescale19.test.mjs` (about five minutes: it plays the
1,210-tick route in the baseline, 16 cells and 7 fault plays) and `node --test tests/unit/timescale19.test.mjs`. Normative:
`architecture/TIME_EQUIVALENCE.md`. Reports and logs: `~/Workspace/gamo-studio-artifacts/step19/`.

| Test | Protects | Fails when |
|---|---|---|
| T-TS-MATRIX | the reference matrix: each cell is equal to the stepped baseline tick by tick, in event order, and in whole state and presentation at the probes. The cells: headless step, 1x, 10x, 20x and max; speed changes and a pause; an overload; one slow core; a save at 20x resumed rendered at 10x; rendered at 1x and 20x (at 60 Hz, and every iteration); changing draw rates; a visual phase; the Web stepped and at 20x. Nothing is dropped, every dimension is exercised, the faulty timer, faulty RNG and a skipped tick each diverge with their attribution, the advertised claims pass, and the Web and every-iteration limitations are measured. The report carries the host, the hashes and every measurement | a cell differs or drops a tick; a fault passes as equal; a claimed speed is not measured or falls short; a limitation is claimed |
| T-TS-CLI | `timescale.list` and `timescale.inspect` through the CLI; a run that seeds fixture controls refused without `--allow fixture`, no session started | the CLI disagrees with the registry; a fixture seeded without permission |
| unit T-TS-SUITE / WALL / ATTRIBUTE / EXERCISED / DROPPED / RELEASE / COMPARE / REVIEW | the suite format and meaning (unknown cells, faults and dimensions; program order; steps and probes past the route; capture headless; Web limits); every per-tick path canonical, never wall or presentation; attribution by values, field, event, whole state and presentation; an unmoved dimension not exercised; dropped ticks counted; release verdicts (unequal, dropped, slow, unmeasured, not run, error; limitations); the comparator (whole state, presentation, queue order, dropped and behind ticks); review corrections: a one-ulp difference found at its tick by the recorded bits, unattributed whole-state keys, build identity, the exercised gate, a program that did not happen failing its claims | a suite that cannot run validates; wall time compared as state; a claim passed without its measurement |

## Step 11\* (#229) — The shared QA and GAMO STUDIO documentation groups

Run: `cd web && npm test` (the generator, on a fixture repository), then build both targets (`npm run build`,
`npm run build:pages`), serve each over HTTP, and run `node gamo-studio/tools/acceptance/doc-groups-browser.cjs <base> <out>`.
Evidence: `~/Workspace/gamo-studio-artifacts/step11s/`.

| Test | Protects | Fails when |
|---|---|---|
| `web/scripts/test/doc-groups.test.mjs` (9; run by every site build) | adding, editing, renaming and removing a Markdown file changes the manifest (the menu) with no JSX edit; review corrections: CRLF, comments, empty and repeated keys, links inside code kept, dead anchors, linked pages out of the folder and folders named `*.md`, failing generators and sources, stale pictures removed, the label tie-break, the requirement column, the 13 counter-examples, the link rule (`lib/link-target.mjs`: no `javascript:`, `data:` or `//` links); order and stable ids; duplicate ids, bad front matter and bad ids refused with nothing written; Korean UTF-8 with a BOM; empty and missing groups; relative links (a sibling or another group's page → its deep link, a repository file → GitHub, a picture beside the page → copied) and refusals (out of the repository, `javascript:`, missing, a picture elsewhere); opted-in sources with provenance, refused outside the repository or through a symlink; redaction of local paths and e-mail; the repository's own groups build (all 70 catalogued cases indexed); `page.jsx` names no page | a page needs a JSX edit; a duplicate id or an unsafe link is published; a local path reaches the public site |
| `doc-groups-browser.cjs` (25 checks, recorded one by one, on each target: the Vercel and Pages builds and the live sites) | desktop and mobile: the groups in order, 7 and 10 pages and the 9 game links; clicking into a Korean page, **on screen** on a phone; the generated command index; back and forward; a reloaded deep link (70 cases, 13 counter-examples); a cross-group link; links to sources; **every** page free of local paths, e-mail and sideways scroll; the mobile sidebar; **all nine** game doc sites open, switch a section and go back; no console error, page error or failed request | a deep link, history or rendering breaks; a tapped page is off screen; an existing doc site is lost |

## Step 20 — The AI development team: roles, independent QA and orchestration

Run: `node --test tests/unit/team20.test.mjs tests/unit/team20d3.test.mjs tests/unit/team20d4.test.mjs tests/unit/team20d5.test.mjs tests/unit/team20d6.test.mjs tests/unit/team20d7.test.mjs tests/unit/team20d8.test.mjs tests/unit/team20d9.test.mjs` and `node --test --test-concurrency=1 tests/integration/team20.test.mjs`.
The delta-3 to delta-7 unit files build a scratch git repository for each case (an amend, a rebase, a merged branch, a
docs commit on a failing one, a fix on a later build) and run the commands in process; the integration file uses fixed
commits of the history, never HEAD.
Normative: `architecture/TEAM.md`. Evidence of the independent review of a broken change: `~/Workspace/gamo-studio-artifacts/step20/`.

| Test | Protects | Fails when |
|---|---|---|
| unit T-TEAM-ROLES | the 19 contracts are valid (2 leads, 7 builders, 9 independent QA, a release manager); a QA role that sees the author's notes, writes, or is not independent is refused | a contract lets QA see the author or change the work |
| unit T-TEAM-SELECT | roles follow paths, kinds and risk; functional and regression QA for every non-trivial change; none for a trivial one, saying why; no builder selected | every role forced on a typo, or a risky change under-reviewed |
| unit T-TEAM-PACKET | an independent packet has the requirements, the build and the artifacts, never the author's notes | QA is handed the author's conclusions |
| unit T-TEAM-REVIEW | self-review refused by identity or context; unselected role, over budget, no commands, a defect without a reproduction refused; a fix verified only by someone other than its author | the author passes its own gate |
| unit T-TEAM-GATE | unmet without an independent review (never pass); fail with an open blocking defect; unmet for a review of an older commit; pass only when every independent role passed the commit under review and blocking defects are verified; trivial passes | a gate passes on a missing or stale review |
| unit T-TEAM-TRIVIAL-CHECKED | trivial is checked against the commit's files (docs only, low risk, prose paths, never normative ones); `GOAL.md`, `CLAUDE.local.md`, `AGENTS.override.md`, `Agents.md`, `GEMINI.md`, `.github/` and `.claude/` files, READMEs, a `CREDITS.md` a test reads, test reports and decision memos are never trivial, nor `.md` under `e2e/`, `__tests__/`, `testdata/`, `test-data/`, `levels/` or named as a prompt; the files a commit changes raise the risk (high paths, two games) | the author calls a code change or an instruction file trivial and passes its own gate (review H-1, delta-3 R-8, delta-4 N-9) |
| unit T-TEAM-ANCESTRY | a trivial run is refused while an ancestor has an unfinished run its line has not passed over: the parent, a grandparent, a merged branch's commit, an amended copy with the same tree; `team.select` says the same; a fresh reviewed run of the docs commit is refused and the failing run moves there instead; the failing run moved to a later build and passed there covers; a trivial pass covers nothing; a trivial run is not moved onto such a build | a docs commit on top of a failing one passes the build that holds the failure (delta-3 R-1, delta-4 N-4) |
| unit T-TEAM-SAME-CHANGE | an amend (same tree) and a rebase (same patch) of a failing commit are refused a clean run; superseding across the amend carries the blocker; `team.build.update` cannot move a run onto a commit under review (or its tree); an edited and then a deleted failing record block their commit and are listed by `team.runs {commit}`; a record nobody can attribute blocks every start; a start that died after marking leaves the old run unfinished and supersedable | an amend, a rebase, a tampered record or another run gives a failing commit a clean run (delta-3 R-2) |
| unit T-TEAM-JOURNAL | a write appends its journal line before the record is renamed in; a dead writer's write (journal ahead, its temporary file there) is completed; a rollback is still refused; a reader and a start in another process during a live write wait for it — the read succeeds, the start is refused, one run; a torn journal line stands alone and is skipped | an honest concurrent read is refused as tampering, a concurrent start opens a second run, or a torn line bricks a run (delta-3 R-3) |
| unit T-TEAM-LEGACY | a record with no checksum and no revision, never journaled, reads as `legacy`, never passes (a forged trivial pass is unmet), is never stamped by an ordinary write, holds its commit, and is superseded; a no-checksum record with a revision is refused; a checksum the journal never saw is refused | one forged file passes a commit (delta-3 R-6, delta-2 NEW-4) |
| unit T-TEAM-CARRY | superseding keeps the roles (a smaller declaration drops none), the attempts and the grants; a superseded run takes no more records; a third grant is refused, and the budget refusal then says the last verdict stands; a decision about an upheld defect is refused; a trivial run never supersedes a failed verdict | supersede resets a spent budget or drops a failing role; inert decisions are recorded (delta-3 R-7, R-10) |
| unit T-TEAM-GUARDS | a `base` is never the commit itself; a new build must descend from the run's base and is measured from it (a docs commit on top of code loses trivial); a non-trivial run is re-selected on a new build; `E_REVISION` is declared | the delta-2 re-review's surviving mutations R01, R04–R06, R13 |
| unit T-TEAM-SCALE | 2,000 runs and a 20,000-line journal: `team.run.start` (clean, refused, trivial refused by ancestry) and `team.runs` (all, of a commit) within their declared timeouts, in process and in a fresh process; the numbers are printed | every record read parses the whole journal (delta-3 R-5: 27 s at delta-2) |
| unit T-LOCK-UNPARSABLE | an empty or garbage lock is waited for while fresh (then `E_REVISION`) and broken once five seconds old | a lock left by a dead writer blocks forever, or a writer between open and write loses its lock (delta-2 NEW-6) |
| unit T-TEAM-PER-BUILD | a run fails on F, moves to its fix G and passes there: a docs child of F is not trivial (`team.select` the same), naming the run and G; `team.runs {commit: F}` says `earlier`, `fail`, passed on G, and `{commit: G}` says `pass`; F and a build on it get no fresh run; the docs child of G is trivial | a pass on the fix clears the broken commit it started on (delta-4 N-1) |
| unit T-TEAM-PATCH-ANCESTRY | a cherry-pick of a failing commit, and a `git rebase` of it with a docs commit, under a docs commit are not trivial (matched by patch; `team.select` the same); `team.runs {commit}` finds the copy by its patch; the moved main without the copy stays trivial | a routine rebase launders a failing change (delta-4 N-2) |
| unit T-TEAM-DESCENDANT | a fresh run on a descendant of a failing commit is refused, naming the run to move; another run is not moved onto it; the failing run moves there with its roles and open blocker; a descendant's run started before the ancestor's, passing, does not cover the ancestor | a small commit on top starts clean, selected from its own diff, and its pass covers the failure (delta-4 N-4) |
| unit T-TEAM-SUPERSEDE-VALID | a start killed after marking, then a legacy-shaped file forged at the successor's name: the marked run still holds its commit (trivial child refused, no clean start, `team.runs` shows the mark as `superseded_mark`), takes records, and is superseded again; `team.select` trivial refuses the commit's own unfinished run and a record nobody can attribute | one forged file releases a failing run; `team.select` says trivial where a start is refused (delta-4 N-3, N-10) |
| unit T-TEAM-BUSY | a writer that holds a run's lock past the wait: a start and `team.runs` answer `E_REVISION` (try again); once written, the run holds its commit | a busy lock is reported as a change outside `team.*` (delta-4 N-6) |
| unit T-TEAM-CARRY-SANE | a forged legacy record carrying `-50`, `1.5` and `"many"` attempts and `-3` grants is superseded: nothing is carried, and the budget is three | a forged record gives a role back its budget (delta-4 N-7) |
| unit T-TEAM-FACTS | 300 runs with no tree or patch (delta-2's records): a start computes one patch id (its own) and one file list per commit; a commit with a colliding file list adds one; a held parent is found with no patch id | every start diffs every run's commit (delta-4 N-5: 8 s at 1,067 real commits) |
| unit T-TEAM-PINS | a supersede across a rebase (same patch) is allowed and carries the blocker; a second supersede carries both runs' attempts; `team.build.update` is refused while a record nobody can attribute is in the home | the delta-3 re-review's unguarded mutations X12, X07, X05 |
| unit T-TEAM-SELF-PASS | the delta-4 re-review's B1: a second developer's commit on top of an open run is refused, its refusal names no move into that run (only building on the held build's parent, or waiting — each carried out and accepted), and its `team.build.update` of that run is `E_PERMISSION`; an identity that put a build under review (by context too), or authored a run it superseded, is refused as a reviewer, as a verifier and as an escalation decider; an identity that reviewed the run does not move it | a developer passes its own change through another author's run (delta-5 P-1) |
| unit T-TEAM-BACKPORT | a fix backported to a release branch: every remedy the refusal names (move, supersede, build on the passed build, build on the copy's parent) is accepted, for the author and for another identity (no move); after the backport passes, main still takes trivial and new runs; a run moved off a passing build keeps it `passed`; a backport whose fix differs is continued by the author from the copy's parent | a pass on the backport un-covers main; a named remedy is refused (delta-5 P-2) |
| unit T-TEAM-OLD-SNAPSHOT | a revert used as a first fix holds no hotfix branch of the release; a revert or an empty commit under review holds no sibling and not its parent; an amend, F's snapshot under another parent (delta-3's C5) and a squash stay held | a tree an old commit shares blocks branches that never held the change, or a copy of the failing snapshot escapes (delta-5 P-2) |
| unit T-TEAM-DEMO-SHAPE | the acceptance demo's shape (a legacy run whose fix reverted to its base's tree, regression QA blocked): main after the base starts runs and trivial ones; the demo's builds stay held; a run of the base does not supersede it; the refusal of a build on the broken commit names only an accepted remedy | the demo freezes every later commit of main (delta-5 P-2) |
| unit T-TEAM-ZERO-CONTEXT | a failing commit rebased onto a base that edited a line three lines away is the same patch (trivial child refused, `team.runs` `copy`/`fail`, no clean start, supersede carries B1); a record's delta-4 three-line patch id is not read as a zero-context one | a routine rebase launders a failing change (delta-5 P-3) |
| unit T-TEAM-RUNS-COPY | a rebased and a cherry-picked copy of the passing fix: `team.runs` says `copy`, `unmet`; a copy of the failed build `copy`, `fail`; the fix itself `current`, `pass` | `team.runs` says pass for a tree nobody reviewed (delta-5 P-4) |
| unit T-TEAM-PINS5 | a copy of F merged after the fix is held; a cherry-pick of a passed run's broken build is held; an amend of the passing build covers; a three-run supersede chain's pass covers; a superseded run's earlier build is held; an edited record holds its commit's child; a legacy "trivial" record holds its earlier build | the delta-4 re-review's unguarded mutations Y01, Y12, Y08, Y10, Y07, Y09, Y03 |
| unit T-TEAM-PINS-STORE | a writer whose lock was lost writes no journal line and leaves no temporary file; a journal replaced by a larger file is parsed from its start; a removed record blocks its own commits, not unrelated starts; `team.build.update` waits for the start lock (`E_REVISION` while held) | the delta-3 re-review's unguarded mutations X03, X04, X13, X14 |
| unit T-TEAM-LATE-FAIL | a run passes on its fix G and its author moves it on: a late failing review of G (a packet taken before the move), a blocker found on G, B1 reopened naming no build or G — in either order of the move and the review — withdraw the pass on G: `team.runs {G}` says `fail`, a docs child of G is refused, a run on G does not start clean (the author is told to move the line there, which carries the blocker), no refusal names G to build on; a reopen naming a later build, a defect found on a later build and a re-review before the pass withdraw nothing | a build found broken after the run left it keeps its pass, and the tool steers developers onto it (delta-6 Q-1) |
| unit T-TEAM-CLAIMS | the re-review's E3: dev2's refused start of F2 is recorded; after dev1 moves its run onto F3 (which holds F2), dev2 is refused as reviewer, verifier and escalation decider; while the run held only F1 dev2 reviewed it; in the two-developer flow dev1 reviews dev2's run | a second developer passes its own unreviewed commit inside another author's run (delta-6 Q-2) |
| unit T-TEAM-COPY-AUTHOR | the re-review's E4: the author of a passed change is refused as a reviewer of its backport (by patch) and of its snapshot on another parent (by tree); when the backport's run came first, the author's refused start of F is the claim | a developer passes its own change's backport (delta-6 Q-3) |
| unit T-TEAM-BASE-EXEMPT | the re-review's E2: X inside a change (base B) with the failing build Z's tree is held (docs child, `team.select`, a fresh run), `team.runs {X}` is `copy`/`fail`, a start of X "already reviews"; the base itself stays exempt; a run moved onto a backport and reverted there to the release's base holds nothing on a hotfix branch of the release | the failing code escapes where it was written (delta-6 Q-4) |
| unit T-TEAM-RUNS-TREE | `team.runs` of a trivial run's tree on another parent, and of a passing build's tree on another parent (whose own diff selects other roles), is `copy`/`unmet`; an amend is `current`/`pass`; G's tree recreated on a copy of the failing commit is `copy` and held | `team.runs` hands a pass to a diff nobody reviewed (delta-6 Q-5) |
| unit T-TEAM-WAIT-CHECKED | the re-review's E6: a merge of the failing commit into the line's fix is not told to `wait` (after the line passes it is still held); every remedy named is accepted | a `wait` remedy refused after waiting (delta-6 Q-6) |
| unit T-TEAM-PINS6 | a reviewed tree recreated on a copy of the failing commit inherits no cover; a legacy record's `passed` mark covers nothing; a legacy record lends no patch and no authorship; a builder a pre-delta-5 record knows only by `by` is not independent; an identity that verified a fix does not move the run; a three-run supersede chain carries the first run's builder; the failing snapshot on another parent "already reviews" | the delta-5 re-review's surviving mutations Z01, Z04, Z06, Z07, Z08, Z10, Z11, and D6-M19 |
| unit T-TEAM-LATE-SUPERSEDED | the delta-6 re-review's S1/S1b/S1c: after a supersede (by the release manager, by the author, by a rebased run; over a chain of two), a late failing review of G answering the superseded run's packet and a reopen of B1 verified on G are recorded there, withdraw G (`team.runs {G}` fail, docs child refused, dev2 on H not told to build on G) and reach the line's run (its gate fails on L1/B1); a late blocked review withdraws G as unmet and carries nothing; a review landing between the supersede's mark and its new record is carried by the start; every refusal names where the record goes (R1's packet on R2 names R1; a pass, a packet, a rejection on R1 name R2) | a supersede shuts out the evidence that withdraws a pass, or a refusal sends a reviewer to a run that cannot take it (delta-7 S-1) |
| unit T-TEAM-LEARNED | S2a, S2b: the author's (dev2's) passes of a run whose change holds its commit stop counting once its start of that commit tells the record (gate unmet, `learned_authors` with the build); a reviewer's start of a change it reviewed is refused; a verification and an escalation decision by such an identity no longer resolve a blocker; a pass the run left that relied on it is withdrawn, one whose change did not hold the commit stands; a move teaches the record too; the two-developer flow learns nothing | a gate passed by an identity the record knows built the change (delta-7 S-2) |
| unit T-TEAM-FOLDED | S5a, S5b: the author of a change and its fix is refused on their squash backport; dev2 on a run that folded its claimed commit in with `reset --soft`; an identity whose diff edits the same file with other lines, or adds only a blank line, is independent | a squash passes one's own change (delta-7 S-3) |
| unit T-TEAM-CLAIMS-CLOSED | a claim is a journal line (no claims file to remove); a delta-6 `claims.jsonl` is still read; one that cannot be read refuses independent acts until it is gone; S10: while the author's passed run cannot be read, every review of its backport is refused (`E_CHECK_FAILED`), restored the author is `E_PERMISSION`; a damaged run that holds nothing of the change refuses nothing | a removed or unreadable claim or record silently lends no authorship (delta-7 S-4) |
| unit T-TEAM-MOVE-BACK | S9: a run moved back onto G and failing there gives G one state everywhere (`passed_builds` [], `team.runs` current/fail, docs child refused, no `build_on G`); passing G again and leaving it marks it again | two views of one commit disagree (delta-7 S-5) |
| unit T-TEAM-PINS7 | the delta-6 re-review's survivors: L1 fixed but never verified keeps G withdrawn (M7-01); a carried B1 reopened withdraws G (M7-02); a late blocked review withdraws G in the holds (M7-03, -11); an `E_CHECK_FAILED` refusal is a claim (M7-05); another run's earlier build and its builders lend authorship (M7-06, -07); a claim is matched by tree on another parent (M7-08b); a copy of a withdrawn build is `fail` (M7-09); under the fold rule, a claimed commit in `base..build` whose line the change rewrote, and an author's patch copy whose line the backport rewrote, still make their builders not independent (D6-M15, D6-M16) | a rule no test pinned |
| unit T-TEAM-FOREIGN-COMMITS | a journaled run on a commit the repository does not have, first in the home: a docs child of a cherry-pick of a failing commit is still refused (matched by patch), and a backport by move is accepted | a commit missing from the repository shifts a batch's file lists and hides a held copy (found while verifying delta-7) |
| unit T-TEAM-LINE-JUDGED | a re-review by supersede of the same commit (K10) or of an amend (K10b) that fails it, the role passing it again while the blocker found there is open, a fix verified there reopened while the carry fails, a blocked re-review, and a late fail on a superseded run recorded after the line's pass: every view says the build is not passed (team.runs one state and `state`, team.gate of each run, a docs child refused, a second developer refused and never told to build on it); a later pass of that role restores it, and so does a blocker carried and verified there; a command's returned gate is the line's; a fresh run of another line holds the build by its own holds and moves onto its fix, and no row of the first line says pass for it (`line_gate` keeps its pass) | a pass that a later failure in its line did not withdraw (delta-8 T-1) |
| unit T-TEAM-LINE-PROPERTY | 14 random histories (seeded; `GAMO_TEAM_PROPERTY_SEEDS`, `GAMO_TEAM_PROPERTY_FIRST`) of reviews, kept packets answered late, moves, supersedes of the same commit and of an amend, fixes and reopens, against an oracle the test keeps from the accepted steps: no view says pass for a build its line knows is broken, after every step | any path that still treats a known-broken build as passed (delta-8 T-1) |
| unit T-TEAM-START-COST | the processes a start by an identity that acted on 10 and on 60 runs starts, accepted and refused, differ by at most 4; the batched ranges equal `git rev-list base..build` on a history with merges, a missing build and a missing base | a start whose git work grows with its caller's history (delta-8 T-3) |
| unit T-TEAM-PART-BACKPORT | one commit of the author's two-commit run backported alone (K1), a second developer's commit cherry-picked into another's run (K1b), one of a commit's two lines carried by hand (K2), and one line of a four-line commit inside a change whose other commit adds four lines of the release manager's own, so that only that commit compared alone is a part (K2b, delta-9: the carried rule reads K2's change whole): its builder is refused, an identity that built none of it is not; a whole snapshot (a root commit) is no source of parts, but its copy by patch still is | a part of a change not followed: its author reviews it (delta-8 T-2) |
| unit T-TEAM-SAME-INSTANT | a claim and a run of the reviewer's commit landing while its review is written abandon the write and the review is refused; a review landing while the reviewer's start is written is learned by the start | an act and a start in the same instant that never see each other (delta-8 T-4) |
| unit T-TEAM-DAMAGED-LEARNS | a start (refused, and refused for another reason) while the run it should learn about is damaged, or does not read at all: restored, that run no longer counts the identity's passes | a damaged record that hides what the record learns (delta-8 T-5) |
| unit T-TEAM-REFUSED-MOVE | a second developer's refused move of its commit into another's run is a claim (`via: team.build.update`): it does not review that run once the commit is in it, and its earlier passes of a backport of that commit stop counting | a refused move that teaches nothing (delta-8 T-6) |
| unit T-TEAM-PINS8 | the delta-7 re-review's survivors: a supersede learns from its carried authors (M8-01); a fold re-indented (M8-04); a superseded run takes a mark (M8-09); garbage nothing attributes refuses a review (M8-11); a reviewer of an earlier build does not start the change (M8-12); the window carry adds what the line lacks (M8-21) and a reopen (M8-29); a damaged run asked about every commit (M8-22); a move learns with its base (M8-23) | a rule no test pinned |
| unit T-TEAM-LINES-REPORTED | R1 passed G; a fresh run of G in another line fails it with a blocker: `team.gate` R1 says `fail` naming that line (`line_state` pass), lists G under `contested_passes` not `passed_builds`, and gives `commit_state` `fail`; `team.runs` (every row, and of G) and a review's returned gate say the same; a blocked review there makes it `unmet`; a run that has recorded nothing contradicts nothing (`commit_state` `unmet`); the holds are unchanged: the failing line moves onto its fix and passes, whose docs child is trivial | a line's gate says pass for a build another line knows is broken (delta-9 V-1) |
| unit T-TEAM-MOVE-GATE | a move back onto a build the line has since failed (a late fail on the superseded run) returns `fail`, the gate `team.gate` reports; a move onto a new build returns its `unmet` | `team.build.update` returns its run's own pass (delta-9 V-4) |
| unit T-TEAM-LINE-DIFF-SCOPE | an identity that reviewed 20 five-commit changes, each rewriting a large file and adding a row to TESTS.md, starts a commit that touches only TESTS.md: every line diff names TESTS.md alone and holds no line of the large file; refused, its checks, remedies and learning share one line diff; a line diff git cannot finish (ENOBUFS) refuses the review (`E_CHECK_FAILED`) | a start that diffs whole multi-commit changes inside the start lock, twice on a refusal, or reads a failed comparison as "nothing in common" (delta-9 V-2) |
| unit T-TEAM-CARRIED-PART | the author of X+Y on the release manager's one-commit backport of X with a version bump (`cherry-pick -n`), on F's line carried beside the release manager's (also in a file whose name git quotes), on its only line beside two of the carrier's, on one of three lines beside the carrier's lines in another file, on two of six lines among four of the carrier's: `E_PERMISSION` ×3; the backport passed before the author's run existed loses those passes when the author starts (refused, learned); independent: an identity that built none of it, a developer who changed the same line differently, a shared `pass`, and one line diluted on both sides (the stated limit) | a part of a change carried with the carrier's own lines in one commit, reviewed by its author (delta-9 V-3) |
| unit T-TEAM-PINS9 | the delta-8 re-review's survivors: a tie of review times counts the one that is not a pass (Q9-01); a last pass that no longer counts withdraws G (Q9-03); a rejection that no longer counts (Q9-05); a reopen naming G with the carry failing (Q9-06); a verification by an identity since learned to have built G (Q9-07); an unreadable run of G keeps `team.runs {G}` unmet (Q9-08); a gate the home could not confirm after the write is reported unmet (Q9-09); a refused `E_SCHEMA` move is a claim (Q9-35); no remedy names a build another line holds (Q9-40) | a rule no test pinned |
| T-TEAM-FLOW | the whole run through the CLI on fixed commits (`753fbae2`, then `4ef37b16`; the roles the gate reports after the new build): packet without author notes; self-review (also with the id in another case) refused; a review without its assignment, with another role's, of another commit or a spent one refused; a pass holding a blocker refused; the author's rejection refused; a defect fixed on a new commit; verification by the author, without an assignment, with the old commit's, or on the old commit refused; verified and re-reviewed, then pass | the CLI path bypasses a rule |
| T-TEAM-TRIVIAL-ROLES | a docs-only commit of the history passes with no role; a trivial run moved to a later non-prose build loses trivial and gets roles (before other runs hold that build's ancestry); a fixed code commit (`753fbae2`) called trivial is refused, also with a later base or any base; declared as README only, its files still raise the risk and select roles; trivial without a commit refused | trivial or the risk taken on the author's word (review H-1, delta-2 NEW-1, NEW-2) |
| T-TEAM-CONCURRENT | every independent role records at once, one with a blocker: every review and the blocker are kept and the gate fails; a record edited, stripped of its checksum, rolled back or copied over another is refused (`E_CHECK_FAILED`); four starts of one commit at once make one run | lost updates turn a failed gate into a pass (review H-3, delta-2 NEW-4, NEW-5) |
| T-TEAM-ESCALATE | an escalation decision only by the role's `escalates_to` (an agent is never the owner), never the author, about the role's own defects; a rejection quotes it; a second run of a commit with an unfinished run is refused; superseding only by a run of the same commit, once, carrying the open blocker and the attempts already spent; three attempts, then at most two more by decision, a third grant refused | a spent budget or a clean restart launders a failure (review M-3, delta-2 NEW-3, NEW-10, delta-3 R-7, R-10) |
| T-TEAM-SUPERSEDE | a superseded run no longer holds its commit: once the run that superseded it passes, a new run of the commit may start | a commit stays blocked forever after a supersede (delta-2 N05) |
| T-TEAM-TRIVIAL-ANCESTRY | on real commits: a failing run of `ce710f97`, then a trivial run of its docs-only child `cc84ff05c3` is refused, naming the parent's run; no run of the child is opened; then the run moves to `f75fe585`, its blocker is fixed and verified there and every role passes — `cc84ff05c3` is still refused, and `team.runs {commit: ce710f97}` says `earlier`, `fail`, passed on `f75fe585` | a trivial pass for the build that ships a failing change, also after the run passed on a later build (delta-3 R-1, delta-4 N-1) |

## Step 21 — Quality gate, regression, performance, audio and defect lifecycle

Run: `node --test tests/unit/qa21.test.mjs` and `node --test --test-concurrency=1 tests/integration/qa21.test.mjs`.
Normative: `architecture/QA_GATES.md`. Acceptance (seeded bugs and the repaired reference, the whole gate):
`~/Workspace/gamo-studio-artifacts/step21/`.

| Test | Protects | Fails when |
|---|---|---|
| unit T-QA-MANIFEST | suite schema and meaning (unique checks, known requirements, selectable, typed `with`); requirements and quarantine files (owner, reason, expiry ≤ 30 days) | a malformed gate runs, or a quarantine without an owner or an end |
| unit T-QA-COVERAGE-SELECT | requirement → checks, uncovered named; selection by paths, kinds, risk with why | a requirement silently untested; a check selected for no reason |
| unit T-QA-GATE | the five statuses counted apart; the worst decides; optional and unselected never decide; quarantine active vs expired; one exit code per status | blocked or unsupported reported as passed or failed; a rerun or quarantine hides a failure |
| unit T-QA-PERF | frame percentiles, FPS, counters, CPU, memory; budgets ok/exceeded/unmeasured; baseline regression beyond tolerance; another host not comparable | a slow frame averaged away; a baseline of another machine judged |
| unit T-QA-AUDIO | synthetic recordings: latency removed; a late, missing, unprompted, polyphonic, clipped or too-quiet sound each fails its own check; measured tick times follow a hold | a sound check that passes silence, or fails a hold |
| unit T-QA-INVARIANTS | get, count, sum, add, each over the data; a missing value fails | a balance rule skipped because a value is absent |
| unit T-QA-DEFECT | the lifecycle: root cause, fix commit, verification only with a regression check failing on the defect's build and passing on another commit, not by the fixer | a defect closed without proof |
| unit T-QA-COMPARE | regressed, fixed, unchanged between runs | — |
| T-QA-DISCOVER | the reference's ten suites, one per kind, 14 requirements covered; selection for a change; a local suite citing an unknown requirement is a problem and the gate does not run | — |
| T-QA-SEEDED-BALANCE | the reference's data with level 1 costing 4 coins: regression/economy and functional/completion fail with their evidence (the invariant, the failure package); restored, both pass; compare names them fixed | a balance bug passes the gate |
| T-QA-SEEDED | timing per frame (a `_process` that also counts the cooldown down): functional/dash-cooldown and unit/time-rules fail; timing on the wall clock: unit/time-rules fails; the level hand-off dropping hits: save/level-carry fails (hits 1 → 0); the beacon 3 px off its anchor: visual/landmark-observed fails (placement); the dash sound 150 ms late: audio/sfx fails its onset window; each restored passes | a bug class slips past the gate that claims it |
| T-QA-STATUSES | a local suite with one check of each status: passed, failed, blocked (a write command), unsupported (pixels headless), optional failed, not selected; each gate status's error; report re-hashed and a changed artifact named; a rerun beside the first; a defect from the failure (not from a blocked check), its fix and refused verifications | statuses merged; evidence altered unseen; a rerun overwrites |
| T-QA-QUARANTINE | revision, expiry and reason enforced; a dry run writes nothing; a quarantined failure reported and not deciding; cleared, it decides | — |
| T-QA-PERF-AUDIO-SCRIPT | rendered frame times, CPU, memory, nodes, draw calls, soak growth; a load over the bound blocks; the mix's sounds all checked; the game's own unit script passes and a missing one fails; a baseline compared on the same host | — |

## Step 22 — Gameplay QA, autonomous legal play and balance

Run: `node --test tests/unit/play22.test.mjs tests/unit/play22r.test.mjs` and `node --test --test-concurrency=1 tests/integration/play22.test.mjs`.
Normative: `architecture/GAMEPLAY_QA.md`.

| Test | Protects | Fails when |
|---|---|---|
| unit T-PLAY-POLICY | the reference policy is valid; no field outside the contract (no teleport); predicates on state, entities, event counts | a policy can ask for something a player cannot do |
| unit T-PLAY-NAV | the grid blocks the data's obstacles inflated by the player; A* goes round a wall through its gap, never through it; no way through a wall without a gap; steering into held actions; a seed is one sequence | a bot walks through walls or freezes at corners |
| unit T-PLAY-DECIDE | first goal whose condition holds and its target; idle when there is no player; a player in a wall steps out first; seeds explore differently | — |
| unit T-PLAY-MEASURE | milestones, time to first action/reward, upgrade unsupported; the bottleneck and its cause (detour, stuck) with advice, none below the share; stuck episodes; presses; resources conserved or not; latency | a measure that hides where the time went |
| unit T-PLAY-COMPARE | mean/min/max and the change against the base; differing seeds said | — |
| T-PLAY-RUN | a fresh legal-input play through both levels: every milestone, only the policy's actions, effect on the next tick, earned, a replay, the stated gaps | the bot cheats or stalls |
| T-PLAY-REPLAY | the play replayed at 1x, 10x, 20x: equal on every tick | speed changes the game |
| T-PLAY-PAUSE | paused between decisions with no tick running, inspected, resumed to its end; a finished play cannot be paused | — |
| T-PLAY-BALANCE | the tall-wall bottleneck found (detour, in every run, none on the base); the tuning compared; the same seeds give the same numbers; an invalid variant refused; differing seeds not compared; the repository's data unchanged | a balance claim that does not repeat |
| unit T-PLAY-R-ENDGAME (review F1) | the endgame throughput is measured on the last phase played to a milestone, not the stub after it | a finished run's endgame reads 0 or noise |
| unit T-PLAY-R-UNREACHABLE (review F3) | a phase spent with no path to the target is the cause "unreachable", with advice to open a way; giving up is not a recovery | an unwinnable level is advised as a pacing problem |
| unit T-PLAY-R-EXPLORE (review F8) | explore applies to every fresh choice, not only the first | seeds collapse into one route after the first coin |
| unit T-PLAY-R-PREDICATE (review F9) | a half, empty or unknown-field predicate is refused by the contract | a schema-valid policy crashes a run |
| unit T-PLAY-R-VARIANT-COPY (review F4, survivors S1, S4) | a variant changes own data only: a prototype, a constructor, a length, a missing path, a file outside the game are refused, and the process is untouched; a variant copy has its own tree hash | a variant pollutes the daemon or poses as the shipped game |
| T-PLAY-R (review F4, F5, F6, S2) | `session.start` validates a variant (prototype, length, undeclared file, out of bounds refused); the strings file is swept by its logical name; a variant play is not replayed; another player or another limit is not compared, and the compared policy is named | — |
| T-PLAY-R-INSPECT-CLI (review F2) | a running play is inspected from the CLI through the daemon where it runs | the CLI cannot see a running play |

## Step 23 — Web Editor shell

Run:
- `node --test tests/unit/editor23.test.mjs tests/unit/front2325.test.mjs` (the second: what the editor and MCP share, Steps 23/25 re-review)
- `node --test tests/integration/parity23.test.mjs`
- the browser acceptance: `node tools/acceptance/editor-e2e.mjs <out>`

Normative: `architecture/EDITOR.md`.

| Test | Protects | Fails when |
|---|---|---|
| unit T-EDITOR-GATES | Only its own host (421), only its own origin (403, `null` and empty included), the token compared as bytes (401). Malformed JSON gives 400, an oversized body 413. The app's strict CSP and no framing | another page or origin drives the editor; a bad request crashes it |
| unit T-EDITOR-POLICY | Every non-read command is classified, and an unknown one is refused. Read-only allows reads and observation captures only. A write editor writes only sessions, play runs and jobs it started or attached: under any key, inside a batch or a job; a remapped id only under fail-policy stop. daemon.stop and run.clean are refused. The page's allowed list is the policy's | the GUI writes another owner's session, or a read-only editor changes records |
| unit T-EDITOR-CLI-LOG | The shown CLI, as `sh` parses it, gives the same argv (quotes, `$`, backticks), with `--allow` when needed. Grants are recorded at start and before each privileged call. The command log holds only registry commands in the CLI's replayable shape, with a batch logged as its steps. Refusals and attaches go to `editor.ndjson` | a copied CLI is a different call; a replay re-runs a refused write |
| unit T-EDITOR-FRAME | The preview frame is a logged `capture.frame` with its CLI. It is read only inside the session's run, never through a link, and only when the hash matches. A command error is an answer, not a 409 | the preview serves a file outside the run or a swapped file |
| unit T-EDITOR-RECORDS | A write editor writes into no run it did not make (`workspace.snapshot {run}`, `qa.reproduce {run}`, `team.run.start {supersedes}`, also in a batch) and into its own it does — one it made directly, one its batch step made, its own or an attached session's run (Steps 23/25 re-review R-8); no person is recorded (kind human, the owner's decision, in a job too); `overwrite` is refused for recordings (start and stop), clips and checkpoints; an input nested 30 000 deep is 400, and the bound is exact: 100 levels served, 101 refused; the read-only page offers no cancel | another owner's run gets the editor's records, its own batch's or session's run is refused, an agent holding the token records a person, a record is replaced, a deep body gives a 500 |
| unit T-EDITOR-OBSERVER-QUOTA | Through `capture.frame` itself: observer frames are refused at their own quota per run, never skip it; the owner's captures still run, held to the owner's own budget; observers stop first at the home's total | a read-only editor uses up the owner's evidence budget (re-review Q1), or looks without bound |
| unit T-EDITOR-OBSERVER-BURST | Through `capture.frame`, parallel observer frames: 40 at once on a fresh run write exactly the quota's 5; 10 at once at the quota less one frame write 1; frames that fit still run in parallel; two runs at once at the home's observer share less one frame write 1 | a burst passes one quota check together (Steps 23/25 re-review R-3: 40 frames wrote 1.78× the quota) |
| unit T-FRONT-GAME-COMMANDS (`front2325.test.mjs`) | `game.quadrillion-corn.*` through the editor and MCP over a stand-in gateway that runs the real registry and a fake Corn session: its own session's call reaches the game's handler (through the mutation queue), another's session and a fixture command without `--allow fixture` are refused, read-only and observe refuse an input command; the page lists them; MCP's `studio_call`/`studio_describe` id patterns and `gstudio://command/…` take the id; a malformed id is still 400 | a game command cannot be called from a front end, or slips past its policy (re-review R-6) |
| unit T-FRONT-LOG-BOUND (`front2325.test.mjs`, two tests) | The log rule's edges (`core/cmdlog.mjs`): a call refused before it ran keeps at most 1 KiB of input, one that ran 1 MiB; past that the line holds `input_omitted {bytes, sha256, reason}`. A 900 KB refused input adds under 1 KiB to the editor's, MCP's and the CLI's `commands.ndjson` and to `editor.ndjson`; a replay fails such a step E_SCHEMA by name and replays the rest | one agent fills the disk through refused calls (re-review R-5), or a replay runs an omitted step with some other input |
| integration T-PARITY-CLI-EDITOR | On the actual reference runtime: the same program through CLI and editor gives the same state; one read gives the same envelope; an invalid call gets the same refusal; the shown CLI run by a shell gives the editor's envelope | the two front ends diverge |
| acceptance editor-e2e (Chromium, 44 checks) | The real runtime from the GUI, a real frame, GUI and CLI with the same tick and state both ways, Resume and Pause seen by the CLI, the shown CLI run by a shell, Capture logged, one log, cross-session writes refused by every route, the read-only editor, an observer refused at its own quota while the owner captures on, a crashed session shown as crashed after Capture, markup as text, keyboard tabs, 390 px, offline and recovery, no console error | — |

## Step 24 — Editor modules

Run:
- `node --test tests/unit/editor24.test.mjs tests/unit/qa24.test.mjs`
- the browser acceptance: `node tools/acceptance/editor-modules-e2e.mjs <out>`

Normative: `architecture/EDITOR.md` §5.

| Test | Protects | Fails when |
|---|---|---|
| unit T-EDITOR-MODULES-COMMANDS | Every command the page calls or labels is in the registry; every non-read one is classified by the editor policy; the modules use the commands of their families | a GUI-only operation appears, or a module calls something the policy does not know |
| unit T-EDITOR-MODULES-NO-OWN-IO | The modules reach nothing but the editor's API; no inline style attribute anywhere in the page | the page grows its own I/O, or a CSP violation appears |
| unit T-QA-ARTIFACT | `qa.artifact` returns only a file the sealed report lists, confined to the run (a listed path out of it and a link are refused), hash-checked (a changed file is refused) | the QA viewer shows a file the run did not record, or a changed one |
| acceptance editor-modules-e2e (Chromium, actual reference, 57 checks) | Each supported family edited through the GUI, seen by the engine or legal play and the CLI, and undone byte for byte after its confirmation. Also: one module's Undo never reverts another's; after a reload Undo finds the change in the history; markup stays text; invalid data refused; a no-schema project still has Assets. Pixel checks: the asset "after" differs from "before" in the sprite box, the evidence frames differ tick to tick, the markers land on the entities. Animation drawn by the engine in both facings; QA runs, checks and evidence and scenarios opened. Layout of every module at 1400, 1280 and 390 px; no console error | — |

## Step 25 — MCP adapter

Run:
- `node --test tests/unit/mcp25.test.mjs tests/unit/front2325.test.mjs`
- the protocol acceptance with the official SDK client: `node tools/acceptance/mcp-e2e.mjs <out>` (needs the SDK in `$GAMO_STUDIO_MCP_CLIENT`)
- the agent test: `node tools/acceptance/mcp-agent.mjs <out> [model]` (runs a model: `claude -p`, bounded by `--max-budget-usd`)

Normative: `architecture/MCP.md`.

| Test | Protects | Fails when |
|---|---|---|
| unit T-MCP-PROTOCOL | Version negotiation, including an unknown one; initialize first; ping; malformed, oversized, invalid and unknown messages answered with their JSON-RPC errors, and the server goes on | a client's bad line kills the server, or a version is misnegotiated |
| unit T-MCP-TOOLS | Tools are registry commands with their schemas and examples; the observe profile offers no input or control; studio_commands, studio_describe and studio_call reach every command | a tool diverges from its command |
| unit T-MCP-POLICY | Refused, with a recovery: another owner's session; daemon.stop; run.clean; authoring without --allow; writes inside a batch or a job. Its own session is written; another's frame is an observer's; the grant is on record before the call; the log keeps the CLI's line shape | an agent writes what it did not start, or a privileged call goes unrecorded |
| unit T-MCP-RESULTS | A large result is summarised, with a resource holding all of it; artifacts come back as bounded resource links; an older protocol gets text only; only gstudio:// resources are read | an agent's context floods, or a resource outside Studio is read |
| unit T-MCP-JOBS | A client's cancel reaches the gateway job, and the cancelled request is not answered; progress reaches the client's token | a cancelled call keeps running |
| unit T-MCP-PERSON | No person through MCP: the probe-5b escalation as the owner (human or not), a human reviewer or author, a QA record by a person, in a batch or a job — refused before the gateway; the escalation role's agent decision goes through; a game's own "kind human" data is data | an agent records the owner's decision (review F-1) |
| unit T-MCP-DEEP | A 50 000-deep message: -32600, the server alive; the bound is exact (a named tool's arguments 102 levels deep read, 103 refused); `callDaemon` refuses an unsendable value (too deep, over 8 MiB) as E_SCHEMA before it connects | one message kills the server (review F-2) |
| unit T-MCP-NOGATEWAY | Without a gateway, in-process commands run without E_VERSION; a stateful one says to start the gateway; a pinned wrong version is still refused | the advised recovery cannot work (review F-3) |
| unit T-MCP-CANCEL-EARLY | A cancel that came before the job id cancels the job when it comes; stdin closed: every job in flight cancelled, done when they settle; the cancels logged | a cancelled or orphaned job runs to its end (review F-4) |
| unit T-MCP-BUSY | At most MAX_IN_FLIGHT (16) calls reach the gateway; the rest E_BUSY with a recovery, at once; a full gateway is E_BUSY | one client takes the gateway from the CLI (review F-5) |
| unit T-MCP-WIRE | Notifications run nothing (before and after initialize) and are not answered; ids are strings or integers; `[]`, a modern-protocol batch, params null, a second initialize refused; an older protocol's batch answered as one array | a notification has side effects, or invalid messages reach stdout (review F-6, F-12) |
| unit T-MCP-ALLOW | `--allow fixture` reaches a fixture session start with its grant first; observe offers no job_cancel or session_stop, and lists the observer frame as allowed; destructive hints | the CLI's --allow differs, or a tool is offered that is always refused (review F-7, F-8) |
| unit T-MCP-LINKS | A malformed link hash is -32602; reads go through artifact.get with the hash (a traversal is artifact.get's to refuse); a path without a sha256 makes no link | an unchecked or unconfined read (review F-9, M08, M15) |
| unit T-MCP-SUMMARY | A summary names its lists' items; the catalogue is inline with every id; every error code has a recovery; no "attach" for MCP | an agent cannot act on a summary or a recovery (review F-10, F-11) |
| unit T-MCP-RUNS | Another's run is not written (snapshot, reproduction, supersession); its own is — made directly, made by its batch step, its own session's run (Steps 23/25 re-review R-8) | the shared policy's run rule (re-review Q2–Q4) |
| unit T-GATEWAY-SHARE | On a real daemon: the front ends hold at most 48 connections and the CLI gets through; a full gateway is E_BUSY to the client; a 50 000-deep request is -32600 and the daemon goes on, and the bound is exact (an input 102 levels deep read, 103 refused). Since the re-review: a front end's `job.cancel` reaches the gateway with the share full, and with all 64 connections held (a connection kept for cancels, which carries nothing else) (R-1); an in-process `daemon.start` asking as MCP is in the front ends' share (E_BUSY there) while the CLI's gets through, and a full gateway is E_BUSY to `daemon.start` and `daemon.status`, not E_INTERNAL (R-4) | the CLI is starved, a full gateway looks like a dead one, a cancel is lost, or the agent's status call takes the CLI's connections |
| unit T-MCP-CANCEL-BUSY | A cancel answered E_BUSY is sent again until it gets through (logged with its attempts); one that never does is told to the client (`notifications/message`, level error, with a `job_cancel` recovery), logged `ok: false` and in `mcp.ndjson`; a client that leaves while the gateway is full still has its job cancelled before `done` | a cancel is dropped silently and the job runs on (Steps 23/25 re-review R-1) |
| unit T-MCP-DUP-ID | A request under the id of a call still in flight is -32600 and runs nothing; the first call's job is still cancelled by `notifications/cancelled` and at EOF (string and integer ids) | a duplicate orphans the first call (re-review R-2) |
| unit T-MCP-DAEMON-START | With a gateway, `daemon.start` goes through it as `via: mcp` (never in-process); a full gateway answers E_BUSY with its recovery; without one it runs in-process as a front end | the agent's status call takes the CLI's connections, or a full gateway reads as a defect (re-review R-4) |
| unit T-MCP-OBSERVE-NOGATEWAY | Without a gateway, the observe profile's E_SESSION says to ask the person running the server and names no `daemon.start` call (which it is refused); the play profile's says to call it | an agent is told to make a call it may not make (re-review R-7) |
| acceptance mcp-e2e (official SDK client, actual reference, 41 checks) | Start, input, time, state, capture (a resource read back, its hash matching), QA, artifacts; CLI output equivalence for state.get and events.since; production mutations, others' sessions, traversal, a raw `__proto__` key, huge strings and instruction-like text refused, with the server alive; structured E_VERSION and E_SCHEMA recovery; cancellation stopping the clock; the observe profile; the log. Since the review: no gateway and `daemon.start` through MCP, the probe-5b chain refused on the real gateway, a 50 000-deep message, an early cancel and a client that leaves, 24 parallel calls | — |
| acceptance mcp-agent (Claude Code headless, 10 checks) | An AI agent with only this server finishes a plain-words task. Its reported session, player x (the CLI's for the same inputs), frame hash (a PNG in its run) and QA gate are true, and every call was an MCP tool | — |

## Step 26 — Build, CI and release gates

Run:
- the unit tests: `GAMO_STUDIO_TEST_TMP=<dir> npm test` (`tests/unit/build26.test.mjs`, `tests/unit/build26browser.test.mjs`)
- the acceptance from a clean clone (commit first: it builds HEAD): `GAMO_STUDIO_TEST_TMP=<dir> node tools/acceptance/release-e2e.mjs <out>`
- CI, locally as in `.github/workflows/gamo-studio.yml`: `GAMO_STUDIO_HOME=<scratch> tools/ci/ci.sh [--release]`

Normative: `architecture/RELEASE.md`. The corrections after the independent review (F1–F15) and the proof that each
test fails on the reviewed code (every fix reverted in turn, and the review's eight mutations):
`~/Workspace/gamo-studio-artifacts/step26fix/mutations.txt`. The re-review's corrections (N1–N7), each fix reverted in
turn and the re-review's surviving mutations: `~/Workspace/gamo-studio-artifacts/step26fix2/mutations.txt`.

| Test | Protects | Fails when |
|---|---|---|
| unit T-B26-PASS | a clean, verified, QA-gated, rehearsed build with the version bumped is ready; the nine gates named in order | a gate is missing or a releasable build is blocked |
| unit T-B26-DIRTY, T-B26-SOURCE, T-B26-FORMAT (F1) | `dirty` is what the copy holds (a patch, an untracked file; not `include_dirty` alone); the default build ignores the worktree; a dirty build, and a build whose tree is not the QA run's commit's clean tree, is blocked (`same-commit`, `same-source`); format-1 manifests refused | a dirty build is recorded clean or released (review G5, M8) |
| unit T-B26-BRIDGES, T-B26-SCAN, T-B26-DECLARED, T-B26-REAL-GAMES (F2, N1) | every opener kind and gate as the games write them (Corn's const-gated `?qa=fixture`, Popcorn's and Windup's `?dev=1`, Momonium's page global, a shell setting it from the address, debug-build and early-return guards, debug input actions); the game's own "must be false in any release" rule; what does not ship not scanned; Corn's address read and `?debug=` view, and Momonium's `?demo=` and `?t0=`, declared only while their sites and every pinned line are the reviewed ones; the real games read in place with the pages they ship, each verdict kept (Corn, Popcorn, Windup, the Fun Lab, Motorio fail; Momonium, nowhere, the reference pass) | a live or ungated bridge passes, the rule is ignored, or a declaration covers a changed line |
| unit T-B26-INSPECT (N1) | `build.inspect` scans the Web preset's custom shell with `$GODOT_URL` and `$GODOT_HEAD_INCLUDE` filled as the export fills them: a foreign script in the head include and the shell's address read are found, the engine placeholder is not taken for a foreign script | Momonium's inspect fails on its own shell, or a shell is not scanned |
| unit T-B26-FAILCLOSED (N1) | the re-review's sixteen synthetic open bridges (S1–S12) each block for their own reason: early return polarity, `not`, `or`, `else`, `get_interface("location")`, `cheats=1`, `godmode`, `&dev=1`, a flag in a var, an ambiguous constant, `window["X"]`, `Object.assign`, `globalThis`, engine arguments from the query, a ternary's else arm, a second use of Corn's `?debug=`; closed controls pass; one guarded read does not gate another (MD9); `has_feature("web")` and `not is_debug_build()` are no guards (MD10); a qualifier is resolved by its preload; De Morgan on an early return; a page that sets a bridge for every player; a script from elsewhere | the scanner reports an open bridge gated |
| unit T-B26-PACK (F5) | forbidden paths match pack paths (no `res://`); an unreadable pack fails export, verify and release; the reference QA suite forbids `tests/` | a pack with the game's tests passes (review p4) |
| unit T-B26-RECORD, T-B26-BROWSERGATE (F3, F7) | `browser: false`, a forged journal line, a missing, changed, desktop-only (named: "did not pass on mobile") or another manifest's record, a changed manifest and a second manifest line do not pass `build-verified` | review G1–G4b, re-review MD1, MD17 |
| unit T-B26-CHAIN, T-B26-VERBATIM (N4) | the journal is chained: an older passing line appended again, an earlier line edited and a line moved refuse the whole journal, which is not extended; a legacy prefix is ignored, an unchained line after the chain refused; a dirty build's manifest and last line rewritten clean fails `same-source` on the pack's verbatim files | re-review R1, R3 |
| unit T-B26-SOURCECOPY (N7) | a committed link, an `export-ignore` attribute and a submodule are named in `inputs.copy.differs_from_clone` and refuse the build (`source` check); a changed submodule with `include_dirty` does not crash | re-review p8 |
| unit T-B26-BROWSER-RUNS/LATE/NOTGAME/STOPS/INPUT/HANG (F4, N2) | Chromium, against pages that fetch and instantiate a WebAssembly module and a pack: a running game passes on desktop and mobile by its canvas; a still title passes by a key; an error or a throw after the first frame, a canvas painted with no engine, Godot's banner with no engine (B4), a canvas never drawn, a game paused after its first frames whose loop still asks for frames (B2), one that quits, a still screen that ignores the poke, and a main thread that hangs (B5, the check returns) fail | review V3–V6, re-review B1–B5 |
| unit T-B26-BROWSER-NOLAUNCH | a Chromium that does not start (an executable that is not there) is `unsupported` with "Chromium for Studio did not start", the served folder's server is closed (`process.getActiveResourcesInfo`), and the release gate fails naming it; T-B26-DEPLOYED also checks that its failing browser gate ran the page | a launch failure thrown past the server: the test file never exits, `release.check-deployed` answers E_INTERNAL (found 2026-12-16 with `XDG_CACHE_HOME` redirected) |
| unit T-B26-QA, T-B26-VERSION, T-B26-ROLLBACK, T-B26-SOURCE (F1, F6, F8, F14, F15) | no, failed, another commit's or a not-eligible QA run blocks; the build must carry the deployed version bumped (minor/major with `owner_request`); no, stale or damaged rehearsal blocks, a public game's rehearsal over a build does not count (MD6), links kept, the candidate as built; the QA commit's clean tree ignores the worktree (MD23) | a gate is advisory |
| unit T-B26-DEPLOYED (F8, N3, N5) | with the repository's own deploy-web.sh and a stand-in Godot: a faithful deploy of a release-verified build passes every check; a page script added at deploy time fails the page, the runner and the bridges; a changed runner, loader, `version.json`, icon or engine file fails its check; another page naming the bridge's global, and a page named like the kept previous build, fail the bridges; the pack in another order (MD21), with other content or another version fails `pack-files`; a build release.verify never let through fails `release-verified`; the deployed page runs in Chromium (MD3) | a deploy that is not the verified build, or not a released one, passes |
| unit T-B26-PROJECT, T-B26-MATRIX, T-B26-COMPARE (F10, F12) | another project's build is `E_SCHEMA` everywhere; a nested project in the matrix, deployed by its own script; reproducible inputs | review G6, the matrix omission |
| unit T-B26-SCRATCH (F9, F11, F13) | write-once trees removed; a Godot started by the acceptance or `ci.sh` gets its own HOME/XDG folders; `ci.sh` removes its own home; the workflow reads only | the acceptance exits 1 after passing, or writes the person's Godot folders |
| acceptance release-e2e (clean clone of HEAD, actual engine) | Inspect (nested deployed by its own script) and matrix. Two builds byte-identical; verified with the engine started (its WebAssembly instantiated), the canvas still changing in the settle window's second half and no error on desktop and mobile. A passed QA gate, a rehearsal, release.verify passing all gates and not releasing the reference; no QA run blocks at qa-gate alone. browser:false blocks at build-verified alone (F3). The default build ignores the worktree; include_dirty is recorded dirty and blocked at same-commit and same-source alone (F1). The version policy. A seeded failing commit blocked; another commit's gate does not stand for it. The rollback. Games that quit in _ready, pause their tree after _ready, hang 4 s in and err 3 s in fail the browser, each for its reason (F4, N2). Corn's bridge judged by its rule, the verdict flipping with DEV_BRIDGE (F2). deploy-web.sh windup in the scratch clone checked by release.check-deployed — every comparison passing, refused at release-verified alone (N5); an uncommitted preset script failing the page, the runner and the bridges (N3); a changed folder's deploy failing it (F8). The plain-engine builds in scratch XDG folders, the person's untouched (F13). deploy-web.sh and the site's discovery unchanged; the repository's docs/ unwritten; the scratch removed (F9) | a failing gate lets a release through, a build is not reproducible, Studio leaks into a pack or the catalogue, a deploy is not the verified build |
| unit (registry) T-CLI-DOCS, T-REG-COV and the import rules | the build and release commands' definitions, errors and layering (`commands.mjs` exports only `register`; the helpers are `pack.mjs`, `bridges.mjs`, `browser.mjs`) | — |

## Step 27 — Quadrillion Corn pilot

Run, from the repository root (both copy the committed game; the checkout is never opened by the engine):
- the pilot: `GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-pilot-e2e.mjs <out>`
- 1x and visuals: `GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-ab-1x.mjs <out> [--perf-runs 3]`
- the game's own tests at the baseline, in a `git archive` copy, with the user folder redirected (every engine start, `--import` included, writes the game's user folder; Godot's logs there rotate at five): `XDG_DATA_HOME=<scratch> tests/run.sh`

Normative: `architecture/PILOT_CORN.md`.

| Test | Protects | Fails when |
|---|---|---|
| acceptance corn-pilot-e2e (actual game, rendered, its own folders hashed) | Discovery: adopted, eight commands, clocks it cannot give stated with reasons. A rendered session: new game, legal input moves the player, the game's own events, entities, frames (en and ko). Refusals: an empty wallet and an unknown upgrade. Asset import of the committed atlas. The idle clip validated at Corn's limits; the same clip without its declared turn fails. The clip captured in the session. A draft of the art manifest runs only in its own session; apply and revert in a clean clone restore the same bytes. Old save (schema 11, legacy sickle) migrates; a newer schema is refused; fixtures need --allow fixture. Reset. A later-stage save played by the game's rules: upgrade, tool, robot, Frontier crew, talent, each in the event log, money exact at $10^12. Another game's session is refused. No real user folder or game file changed. | a command does not reach the game's handler; the projection, events or frames are wrong; a draft or fixture touches the repository or a real user folder |
| acceptance corn-ab-1x (copies; controls) | The adapter self-test (5/5). Four 1,800-tick walks with the clock pinned, every read called every frame: the whole persisted state is identical plain and with the adapter at 300/900/1,800, and the last frames are pixel-identical (the bound is the controls' pixel difference). Studio's first capture against the plain game at the capture's `game_clock`: no pixel differs outside the player's sprite. 1x within 0.5 %, measured by the game's own counters, plain, with the adapter and in Studio, with 0 dropped ticks. The real Corn folders are unchanged. | the adapter changes a rule, a pixel or the clock (the review's planted square and a 2 % skew are caught); Studio's frame is not the game's |
| unit corn27 (T-CORN-CONFORM, -READONLY, -SEAMS, -ROUTING, -CLASSES) | Corn's static conformance: the surface passes (and, since Step 28 part 1, the clock audit too). A write through a read or an undeclared handler is caught. A Corn command reaches only a Corn session, through its mutation queue (the answer unwrapped); a fixture taints the session first and needs --allow fixture. The eight side effects: two fixtures, six inputs. | the routing, the queue or the taint is dropped; a fixture is declared as input |
| adapter self-test (`adapters/quadrillion-corn/tools/adapter_selftest.gd`, run by corn-ab-1x) | On the actual game: entity paging in the list's own order; one tap per scene; the talent's `done`; a log turnover reported as a gap; every read leaves the persisted state alone | the Step 27 review's defects return (the committed adapter of `40fdfb70` fails 4 and errors on the fifth) |
| unit (registry04, editor23) | Corn is the only adopted game; every game command is classified for the front ends (`scopeOf`) | a game is adopted without its step; a game command bypasses the policy |

## Step 28 part 1 — Corn's clock audit and clock seam

Run, from the repository root (the committed game, copied; the checkout is never opened by the engine):
- the clock: `GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-clock-28.mjs <out>`
- 1x, visuals and the seam's walks: `corn-ab-1x.mjs` (above); the pilot: `corn-pilot-e2e.mjs` (above)
- live conformance, which records the verified source tree: `gstudio adapter.conform --project quadrillion-corn --expected-revision <manifest sha256> --allow authoring`
- the game's own tests, including `test_studio_seam.gd`: `XDG_DATA_HOME=<scratch> XDG_CONFIG_HOME=<scratch> XDG_CACHE_HOME=<scratch> tests/run.sh` in a `git archive` copy

Normative: `architecture/PILOT_CORN.md` §2.1–§2.3, `CLOCK_CONTRACT.md` §6 (amended).

| Test | Protects | Fails when |
|---|---|---|
| unit corn28 T-CORN-SEAM-INERT | as shipped nothing calls `Main.studio_seam` and only it writes `studio_clock`/`tick_clock`; `_ready` switches the seam's physics step off; no other `set_physics_process` and no other physics-step hook in the game's scripts (part 2, review F3); the pacer keeps its wall read, its 8-tick cap, its hold and its dropped count; the seam ticks the same statements behind the same hold | the game's code can switch the seam on (the review's M2 passed the first version), or the shipped clock changed |
| unit corn28 T-EFS-PHYSRATE | Corn is eligible at 30 with a project rate of 60: no engine physics, its one physics callback the declared and switched-off seam | the seam undeclared, not switched off in `_ready`, or a physics body planted is accepted |
| unit corn28 T-CORN-AUDIT | the census and the time lint are enforced on Corn: a planted per-tick helper, a wall read in the tick, a dropped inventory entry each fail | the audit is decorative |
| unit corn28 T-CORN-MANIFEST-28 | the manifest contract takes `clock_seam` and `file:Class.function`; Corn offers realtime, engine-fixed-step and step; the unsupported capabilities give reasons; one domain per site | a domain is silently overridden by a duplicate site |
| unit corn28 T-ANIM-BACKDROP-STRETCH | `animation.capture` crops only the pixels its backdrop covers whole (`core/animation.mjs` `backdropBox`): at Corn's 4/3 stretch the old crop's edge row was the game behind it (e2e-1: residual 217 px on all 12 frames); at an integer stretch the box is unchanged | a capture at a fractional stretch measures the game's pixels as the body |
| unit corn27 T-CORN-CONFORM (updated) | every static check passes, the census, the time lint and T-EFS-LINT included | a site is added without its class or domain |
| adapter self-test (7 checks) | adds: the mode says who ticks (realtime off, step on, back off with the pacer restarted); one physics step is one tick; the open panel holds exactly when the game's rule says (`UPGRADE_PANEL_PAUSES`, false in v0.1.13) and `hold()` agrees; 300 events in one frame all reach the adapter through the sink, in order, without a gap; the fallback log's turnover is still a gap | the seam or the sink regresses |
| acceptance corn-ab-1x (updated) | adds: the plain production path reaches Step 27's hashes; the same walk twice through the seam reaches the pinned production run's persisted state at 300/900/1,800, with the same events; two seam walks end on the same picture; a step-mode Studio session advanced to tick 60 draws the plain game's frame there outside the player's sprite | the seam runs other rules than the pacer, or Studio's step clock draws something else |
| acceptance corn-clock-28 | a headless step session: launched at 30 physics steps a second (project 60), the seam on; `time.advance` exact at 300/900/1,800 (tick = game clock, no mismatch, no hidden tick, no drop); a 30-frame focus hold runs no tick; no event-log gap; the same input twice gives the same state hash; engine-fixed-step at 1x (and, as a part 2 preview, 10x and 20x) reaches the same hashes; a portrait window at 20x runs no tick for 10 s; realtime is the game's own pacer; the real Corn folders unchanged | the clock skips, doubles or hides a tick; a run is not repeatable; a speed changes an outcome; a hold leaks |
| acceptance corn-pilot-e2e (updated) | capabilities say engine-fixed-step `exact`; `animation.capture` is still refused in realtime, and runs in a step-mode session (12 consecutive ticks, the capture's own verdict) | a clock claim is not backed by a session |
| Corn `tests/unit/test_studio_seam.gd` (23 checks) | in the game itself: off as shipped and the pacer ticks; on: 30 physics steps = 30 ticks, `_process` runs none and replays no stall, the sink sees every event, the drawn position is the tick's, the cosmetic clock is the tick; a portrait window holds between ticks (`size_changed`) and releases; off: the pacer restarts from now; the same input twice gives the same persisted state | the seam drifts from the shipped rules |

### Step 28 part 2: the part-1 review's corrections (#224)

The review: `~/Workspace/gamo-studio-review/step28p1/REVIEW.md`. Each correction's test was run on the reverted fix
(`~/Workspace/gamo-studio-artifacts/step28/part2/mutations.txt`).

| Test | Protects | Fails when |
|---|---|---|
| unit corn28 T-EFS-PHYSRATE-PLANTS (F1) | a project rate other than the quantum's is refused without a declared clock seam, and with one whenever anything else depends on the physics step: each of the review's plants in a copy of Corn (an `await` on `physics_frame`, a physics-processed Timer, tween or AnimationPlayer, a `physics_frame` handler, the game switching its own seam on or calling its switch, a conditional switch-off or an early return before it, the interpolation fraction, the project's physics interpolation, a physics body) | a physics-step dependency is admitted (the first lint accepted L1, L5, L6, L7, L8) |
| unit corn28 T-CONFORM-GAME-COMMIT (F9) | `adapter.conform` records the last commit that changed the game at the commit it ran on, a commit holding the same game tree | a branch's HEAD is recorded again |
| acceptance corn-clock-28 section 5 (F2, F5, F6, F7) | a Corn session's mode changed mid-session (realtime ↔ step ↔ engine-fixed-step, while running too): every Studio-clock segment exact and the seam on; after the realtime segments the verdict PASS (re-based, realtime mismatches apart); a save loaded idle and at 20x, and a reset: declared re-bases, no hidden tick, no jump, PASS; the verdict reports `adapter_tolerance` | the runner's mode hook is removed (M5: game Δ 8 for tick Δ 50), a realtime segment fails the session, a fixture reload or reset counts as hidden time, or the declared tolerance is reported as exact |
| acceptance corn-ab-1x, events (F4) | the sink's stream equals the game's own telemetry log tick by tick and kind by kind, no log turnover, 71 events, in every adapter walk (realtime and the seam) | the sink drops a kind (M3: 53 against the log's 71; the old check compared the sink with itself) |
| reference integration clock.test.mjs (rerun on the changed runner) | the scheduler's contract on the reference (T-CLK-*) | the re-base or the presentation binding changed the reference's clock |

### Step 28 part 2: Corn at 1x, 10x and 20x (#224)

Run, from the repository root (the committed game, copied; the checkout is never opened by the engine):
- the whole of part 2: `GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-speed-28.mjs <out> [--only A,B,C,D,E,F] [--long-s 240]`
  (A runs `gstudio timescale.run --project quadrillion-corn --suite corn-matrix --allow fixture`; F needs
  `PLAYWRIGHT_BROWSERS_PATH`)
- the route again (deterministic): `QC_NO_SAVE=1 XDG_*=<scratch> godot --headless --audio-driver Dummy --fixed-fps 30 --path <copy> --script gamo-studio/adapters/quadrillion-corn/tools/route_gen.gd -- <out.json> <abs adapter.gd>`

Normative: `architecture/PILOT_CORN.md` §9, `TIME_EQUIVALENCE.md` (the lab), `SNAPSHOTS.md` (checkpoints),
`TIME_DOMAINS.md` §4 (wall-guarded input), `CLOCK_CONTRACT.md` §11 (declared re-bases).

| Test | Protects | Fails when |
|---|---|---|
| unit corn28 T-CORN-MANIFEST-28 (updated) | Corn's checkpoints are declared `exact` with what is carried and what is left out (each audit field named); the presentation binding is `tolerance` in the manifest and in the adapter; the route and the matrix exist | a capability is claimed without its reason, or the runtime and the manifest disagree |
| adapter self-test (8 checks) | adds: the wall-guarded input paths are a mouse after a touch and a press into the reset confirmation, and nothing else | a wall-timed input path goes unnamed |
| acceptance corn-clock-28 section 6 | under Studio's clock a mouse gesture after a touch is delivered, counted (`wall_guarded_inputs`) and fails the verdict with the reason; one pointer kind alone is neither | a speed-dependent input outcome passes as evidence |
| acceptance corn-speed-28 A (the matrix, `timescale/corn-matrix.json`) | the natural route — the tutorial, its gate, the first farm, a sale, the first golden ear, keys only — stepped and at 1x, 10x, 20x, max, through transitions, a live pause, overload, save and resume, rendered at 1x and 20x and in stepped visual phases: equal tick by tick (hash, ledger, golden, position values), event by event, in whole state at the probes (the checkpoint: the save and every other variable); faults `wall-pacer` and `skipped-tick` caught; claims decided from measured speeds | a speed changes an outcome, a tick is dropped, or a claim is not measured |
| acceptance corn-speed-28 B | the later fixture (labelled), the pad walk, robots, Frontier, upgrades and a talent at fixed ticks through the game's handlers, 3,600 ticks at step, 1x, 10x and 20x: `replay.compare` equal over every tick, inputs and events; the whole checkpoint at the end equal (`snapshot.diff`); the ledger at 600/1,800/3,600; nothing dropped, hidden or mismatched | a fixture-assisted segment (hand-set money pays every purchase: not an earned progression — corrected at part 3, review P1; the earned one is corn-earned-28) diverges with the speed |
| acceptance corn-speed-28 C | a 20x checkpoint at 1,800 restored in a new session ends in the stepped state; the game's own save reloaded under Studio's clock equals the game loading that file in a fresh session; a reset gives a fresh game's projection and next 600 ticks; what a save leaves out and what a reset leaks are listed | a restore is not exact, a reload under Studio differs from the game's own load, or a reset is not a new game |
| acceptance corn-speed-28 D | a long session (robots and the Frontier at work) at 10x and 20x: no tick dropped by the game, none hidden, no mismatch; effective speed, CPU and memory measured; **since part 3 the speed gates**: at least 9.5x and 19x over the run (review P5: the line was hard-coded to pass) | a long run loses a tick, or does not hold the declared speed in the heavy state |
| acceptance corn-speed-28 E | stepped one tick a picture: the tool's swings (12), walking (12, ticks 4,211–4,222 inside a key hold: the player moves at every step, ≥ 0.8 tiles, 12 distinct pictures — part 3, review P2), the golden ear revealed and picked up (24), consecutive; 1/4x running: 12 fresh consecutive ticks (24 frames since part 3: a quiet host draws some ticks twice); tick 1000 reached at 1x and 20x draws the stepped picture of tick 1000 | frames are not consecutive ticks, a speed draws another picture of the same tick, or the "walking" frames show a player standing still (the part-2 phase at 200–211 did) |
| acceptance corn-speed-28 F | a Corn Web QA session under Studio's step clock: the seam on in the browser, every advance exact, the same state hashes as native | the Web runs another clock (found: the physics rate was not set on the Web) |

### Step 28 part 3: the part-2 review's corrections, the earned progression and the endgame run (#224)

The review: `~/Workspace/gamo-studio-review/step28p2/REVIEW.md` (P1–P11). Each code fix's test was run on the old code
(`~/Workspace/gamo-studio-artifacts/step28/part3/mutations.txt`). Run, from the repository root:
- the earned progression and the endgame: `GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/corn-earned-28.mjs <out> [--only G,H] [--speeds step,1x,10x,20x] [--route <a route file it wrote>]`
  (generates the route from the committed game and generator first, about 15 minutes; `--route` reuses one only when its
  generator, adapter and game tree are this checkout's);
- the route alone: `ROUTE_GOAL=earned ROUTE_ENDGAME=1 QC_NO_SAVE=1 XDG_*=<scratch> godot --headless --audio-driver Dummy --fixed-fps 30 --path <copy> --script gamo-studio/adapters/quadrillion-corn/tools/route_gen.gd -- <out.json> <abs adapter.gd>`.

| Test | Protects | Fails when |
|---|---|---|
| unit corn28 T-EFS-PHYSRATE-PLANTS (P4, extended) | adds the review's R1, R2, R2b, R4 and R12: the engine's internal physics step (`set_physics_process_internal`, `NOTIFICATION_(INTERNAL_)PHYSICS_PROCESS`, also inside functions the manifest declares), the seam switch called by name (`call("studio_seam", …)`, `&"studio_seam"`), a navigation agent | a physics-step dependency is admitted (the part-2 lint accepted all five) |
| unit corn28 T-CORN-SEAM-INERT (P4, extended) | the shipped game names `studio_seam` in no string and uses no internal physics step | a by-name switch or an internal physics hook is planted (the part-2 test passed R2 and R12) |
| unit corn28 T-TIME-VERIFIED-RUNTIME (P5) | `time.set` answers `speed_verified` for the session's runtime (`speeds_by_runtime`): Corn's 10x, 20x and max true on native headless only; rendered 20x and 10x, Web 20x and 1x false, with the reason; a manifest without the field keeps its `speeds` everywhere | a rendered or Web session at 20x answers verified (the part-2 code did) |
| unit corn28 T-CORN-CKPT-SKIP (P8) | a Corn checkpoint leaves out exactly the documented variables (object references, the event list, the chunk cache) and carries every counter a save leaves out | a variable is dropped from the checkpoint (the review's M-B2, `swings`, passed every test) |
| acceptance corn-clock-28 section 5 (P9) | each declared re-base is checked against the clock its fixture states (`clock_rebase_to`: a load the save's tick, a reset 0); 5c: a reset fixture that moves the clock by itself (the fixture-only `reset_ticks` control, the review's M-C) is counted — 3 hidden ticks, an off-target re-base — and the verdict FAILs | a re-base trusts a clock the fixture did not state (the part-2 runner passed M-C) |
| acceptance corn-speed-28 A (P5) | the manifest's verified speeds are this run's release decision: every non-1x speed it verifies on a runtime is an advertised claim that holds, and no unclaimed speed is verified | the matrix stops holding 20x while the manifest still says 20, or the manifest verifies a speed the run did not claim |
| acceptance corn-earned-28 G (P1) | the earned route (route_gen.gd `earned`: keys and the game's card handlers, earned money only — the tutorial, farm_1 played, sold, upgrades, tools, robots, robot upgrades, talents, farm_1 cleared, farm_2, a Frontier crew) replayed from a fresh session at step, 1x, 10x and 20x: every card taken at its tick; `replay.compare` equal over every tick, input and event; the whole checkpoint at the end equal; the ledger and state hash at every 6,000 ticks; the generator's own state hashes; nothing dropped, hidden or mismatched; each speed held while running | a speed changes an earned outcome (a purchase refused, a hash, an event), a tick is lost, or a speed is not measured |
| acceptance corn-earned-28 H (P1) | the aggregate endgame: the 20x session continues at 20x to the world's completion (`world_complete`; every farm cleared, the Frontier's 10^12 ears) with nothing set: every card taken, the generator's state hash at every 30,000 ticks and at the end; no tick dropped, hidden or mismatched; the effective rate over the running time, CPU and resident memory measured | the endgame diverges from its stepped generation, loses a tick, or does not hold 20x |

### Step 28: the independent QA's corrections (team run `team-20261217t040005-e026d7`)

| Test | Protects | Fails when |
|---|---|---|
| unit corn28 T-CORN-CKPT-FILES (save QA D1) | a Corn checkpoint carries every file of the save the game could bring progress back from: `persistence.gameplay_saves` holds `Defs.SAVE_FILE` with each of `SaveStore.RECOVERY_SUFFIXES` (read from the game's source; `.bak`, the loader's fallback, among them); no preference is a save | the manifest lists only the main save (the shipped manifest of `1d4544ec`: fails on `.bak`) |
| acceptance corn-clock-28 section 7 (save QA D1) | a checkpoint at 2,000 ticks carries the save (1,800) and its `.bak` (900) as bytes and the other recovery files as absent; after 2,000 more ticks and planted `.tmp`/`.erased`, a rewind (`snapshot.load`) and a restore (`snapshot.restore`) hold exactly the checkpoint's files; the same damaged save recovers the same game (the `.bak`, tick 900, the same state hash) in both | the old manifest: 5 of 8 checks fail (the rewound session keeps the abandoned run's `.bak`, the restored one has none) |
| acceptance corn-clock-28 section 7 (load_save's stated clock) | `game.quadrillion-corn.load_save` states the clock the game's own loader reaches (`SaveStore.load_file`, read-only): the save's tick, the `.bak`'s when the game recovers it (900, not the damaged text's 1,800), 0 when it refuses both; both sessions' verdicts PASS | the old adapter stated the text's tick: both verdicts FAIL with 900 and 2,700 hidden ticks |
| unit timescale19 T-TS-WHOLE-FINE (time QA D2) | a whole-state key whose fields the dimensions declare is compared field by field (`refineWhole`), so a difference is attributed to the dimension owning that field; a field no dimension names keeps the key, unattributed; Corn's `game.main`: `_save_t` and `_saved_area` background, `_fade_t` progression, `cmd_now` movement (also through `compareCell`) | the old corn-matrix (game.main under movement: `_save_t` attributed to movement), or compareCell without the refinement |
| acceptance corn-speed-28 E slow label (time QA D3) | the 1/4x capture's repeats are counted as they happened: of the first tick, and drawn twice while running | (a label; checked on the QA's recorded run: 5 = 1 + 4, where the old label said all 5 were of the paused tick) |
| acceptance corn-clock-28 section 8 (gameplay QA D4) | a card bought through `game.quadrillion-corn.buy_upgrade` at 4,198 is recorded as an input of level `game` at 4,199, before that tick's keys; the recording (normal, levels action and game) plays back equal at step and at 10x; a recording with a reset (a game fixture command) is typed fixture, the command labelled, and `replay.play` refuses it with its name and tick | the old code: 4 of 4 fail (no game input recorded; playback diverges at 4,199 in economy; the reset replays unrefused) |
| unit replay13 T-RPL-GAMECMD (gameplay QA D4, D5) | a game input is compared by its name and arguments; a replay typed normal carrying a game fixture command is refused as a document; recorded inputs are chunked under the runner's 1 MiB line (18,450 inputs, every one once, in order; an oversized entry alone) | the input key without name and args (two different cards compare equal), the document check removed, or no `inputChunks` |
| unit corn27 T-CORN-ROUTING, front2325 T-FRONT-GAME-COMMANDS (updated) | a game command reaches the runner with its side effect (the class a replay records) | the wire arguments change |
| acceptance corn-earned-28 G playback (gameplay QA D4, D5) | the stepped earned recording holds every card as a game input at the tick after its call, and `replay.play` plays its 18,000+ inputs back from a fresh session equal | a card missing from the recording, or the inputs refused as one line |
| acceptance corn-speed-28 E and corn-matrix r-visual walking (gameplay QA D6) | the stepped walking phase is 3,200–3,211, the walk to the gate with both keys held (moving every tick, 1.74 tiles): the player is seen walking | (the phase at 4,211–4,222 passed the movement checks with the player behind the seller's crate) |
| unit corn28 T-CORN-AUDIT-FPS (functional QA D8) | a frame-rate read deciding a rule in Corn's tick (`Engine.get_frames_per_second()`, `Performance.get_monitor` of `TIME_FPS`, `TIME_PROCESS`, or 0 by number) is a wall read: not eligible for engine-fixed-step; a node-count monitor is not time; Corn's two diagnostic `TIME_PROCESS` reads are declared wall-operational | the old `WALL_READ` (the QA's variant passed both lints and diverged at 20x) |
| integration slice T-ADP-DRIFT (updated, regression QA D10) | `session.verdict` of a verified step session is exactly PASS with no reasons, the presentation exact, no re-base and no realtime mismatch (`rebases: 0, realtime_mismatches: 0`, added by Step 28 part 2) | the verdict gains or loses a field without the test saying so |
| unit corn28 T-CORN-AUDIT-FPS (updated, round-2 functional QA D12) | the frame-rate reads are found however they are spelled in GDScript text: through the enum (`Performance.Monitor.TIME_FPS`), with a space before the parenthesis, as a method reference (`Engine.get_frames_per_second.call()`); an alias of the singleton is stated as unseen (CLOCK_CONTRACT §6) | the `WALL_READ` of `96d46c24` (the enum spelling passed both lints and diverged at 20x: `step28/qa/fix-d11-d12/d12-before.log`) |
| unit corn28 T-CORN-AUDIT-SPACING (round 3: functional QA R3-F1, time QA D17) | a time-relevant call is found however it is spaced or called: `Engine.get_physics_frames ()`, `get_process_frames ()`, `get_frames_drawn ()`, `.call()` and `.callv([…])` method references (`Performance.get_monitor.call(0)`, `.callv([0])`) and `OS.delay_msec (1)` in Corn's tick are refused by the time lint (`callForm` normalises the line before every pattern of both lints); every project's lint counts are unchanged | the lints of `9ef7ce41` (a space before the parenthesis or a `.callv` passed both lints: `fix-r3/r3f1-before.log`, `d17-before.log`) |
| unit corn28 T-CORN-SLOW-LABEL (time QA D3, reopened in rounds 2 and 3) | the slow capture's repeats are named from the frames (`tools/acceptance/repeats.mjs`): the first frame (its tick already drawn before the capture began — round 3: not the paused tick), the first tick drawn again, ticks drawn twice while running — on the QA's recorded capture 1, 1 and 5 | round 2's label ("1 of the first tick, 6 while running": `fix-d11-d12/d3-before-oldlabel.log`) and round 3's ("the paused tick shown as the capture began": `fix-r3/d3r3-before.log`) |
| acceptance corn-clock-28 section 8 (round-2 D11 = D14 = D15, D13; round-3 D16, D18, D19; the playback verdicts read) | a card refused while recording ($0) is recorded with `done: false` and plays back refused again: equal, no failure, verdict PASS; the same recording saying it was taken fails (one failure, verdict FAIL); a toggling game command (the talent card at 4,570: taken twice it is forgotten again) and a focus interval at the same tick play back equal at step and 10x with the tick un-committed (D16: the check used an idempotent settings command, so a runner that took it twice passed); after a reset at 1,000 and a damaged load at 2,000 (the game's clock re-based to 0 and 900) a recording from a checkpoint taken after it plays back equal over exactly its 100 ticks and seeks land on Studio's tick (D18); a play cut at 4,198, the tick before a recorded card, is equal with its events compared through 4,197 (D19); every playback's verdict is read (`keep_session`) | the runner of `96d46c24` (8/10: the refused card's playback FAIL, the command-and-focus playback unequal: `c8-reverted.log`) |
| integration replay13 T-RPL-VERDICT-MODE (time QA round 2) | a playback at 10x kept with `keep_session` records its mode with the gateway: the verdict does not call it a switch outside time.set | `replay.play` setting the runner's clock without telling the gateway (every kept playback at a speed was NOT-MEASURED) |

## Step 29 — Motorio pilot (#225)

Motorio's rules run in `_process(delta)`; the SDK (0.2.1) had to learn where such a game's tick ends. `architecture/PILOT_MOTORIO.md`.
Run, from `gamo-studio/`:
- unit: `node --test tests/unit/motorio29.test.mjs`; the fixture game: `node --test tests/integration/idle29.test.mjs`;
- acceptance, in sessions of the committed game: `GAMO_STUDIO_TEST_TMP=<dir> node tools/acceptance/motorio-29.mjs <out> [--only 1,…,13] [--dirty]`;
- the matrix: `gstudio timescale.run --project motorio --suite motorio-matrix --allow fixture` (about 25 minutes);
- the routes again: `adapters/motorio/tools/route_gen.gd` on a scratch copy (its header has the command); what a longer frame does: `adapters/motorio/tools/dt_probe.gd`.

| Test | Protects | Fails when |
|---|---|---|
| unit motorio29 T-MOT-CONFORM | Motorio's adapter passes every static check, with 1,042 functions classified one by one (no note copied), no hold, no clock seam; four things broken one at a time each fail the check that is for them | a function appears that nobody classified, a rule reads the wall clock, a read writes, a seam is not declared |
| unit motorio29 T-ADP-CENSUS-CALLS | the census follows a call nested inside another's parenthesis and `other.call("name")` | the scanner loses them again: 55 of Motorio's functions and 3 of Corn's were in no list before Step 29 |
| unit motorio29 T-TICK-PHASE | the manifest and the adapter say the same tick phase; a game whose tick ends with `_process` polls no `is_action_just_*` there | they disagree, or such a game is accepted: Godot does not show it an input delivered at the idle boundary, and every tap would be lost |
| unit motorio29 T-MOT-DRAW-PURE | what the game's draw functions reach writes four caches and nothing else, so a frame that is not painted changes nothing | a rule moves into a `_draw` (a planted write in the HUD is caught) |
| unit motorio29 T-MOT-NO-TIME-SCALE | `Engine.time_scale` is written only in the two declared places and advertised as unsupported; the game has no engine physics | another writer appears, or the manifest stops saying so |
| unit motorio29 T-SCN-BATCH, T-MOT-ROUTES | a scenario's held gesture stays held, in the scenario's order; Motorio's routes are keys only, from a fresh start, with no fixture | a held key becomes a tap (it did), or a route is helped |
| unit motorio29 T-TSM-WALL-TEXT | the lab compares save files without the text declared wall time, and with everything else | a card's date makes two equal runs differ, or the mask hides another field |
| unit motorio29 T-RPL-QUANTUM | a replay header takes every quantum a manifest may write | a manifest with `rate_hz` cannot record a replay (it could not) |
| integration idle29 T-TICK-IDLE | a fixture game of Motorio's shape: exact at step, 1x, 20x and max; a key of tick 10 first down in the tenth frame; a checkpoint holds whole ticks | the boundary goes back between the two callbacks (the control: the clock is off in every tick, the key arrives in frame 9) |
| integration idle29 T-DRAW-GATE | headless paints nothing and has the same state; rendered at a draw rate paints the frames it draws; a capture shows its own tick | `_draw` runs for frames nobody sees, or the gate shows an old picture |
| integration idle29 T-ENTROPY-PIN, T-BATCH-GESTURE | what a key press draws from the global generator is the tick's, in every session; a batch with one bad entry takes nothing | a new game's world depends on what was drawn or painted before it |
| integration idle29 T-RPL-NOT-FRESH | tick 0 is a fresh start only while nothing has set the state: a recording begun after a command at tick 0 starts from a checkpoint and plays back equal | the old rule comes back: such a recording said `fresh` and differed from its first tick when played |
| integration idle29 T-ENT-GRID-IDS | an id `entity.list` gives out is an id `entity.inspect` and the `after_id` cursor take, for things named by a negative cell too | the id's schema shuts out a grid game's names again (`machine:8,-2` was refused) |
| acceptance motorio-29 | PILOT_MOTORIO.md §4, part by part: the clock, the fresh route, old saves, checkpoints in awkward moments, a replay with commands, belts and collision at speed, a night, the blocked F2 speed, commands against their keys, the measured speed, the first day at 20x, the Web, a standalone build | any of them stops holding |
| matrix motorio-matrix | the fresh route at step, 1x, 10x, 20x, max, through speed changes, a pause, overload, save and resume, rendered too: every tick, event and variable equal; two faults caught | the game's state depends on the speed anywhere |
| the game's `test_frozen_scan_same_answer` | 1.0.46's faster loops answer what the old ones answered (`motorio/TESTS.md`) | the shortcut skips a cat it should ask |

## Not yet built
Step 28's independent QA (the Step 20 team gate) — under way (team run `team-20261217t040005-e026d7`). See `architecture/ROADMAP.md`.
