# Steps 05 and 06 — independent review and resolution

A fresh agent context (same model family; launched by the designer's session) reviewed both steps
from its own clean checkout of `0b33a93e`: unit 96/96, integration 19/19, probes that each exit 1
when they show their defect, guard-removal mutations. Archive: `~/Workspace/gamo-studio-artifacts/step05_06/review/`
(verified copy). Verdicts: **Step 05 not met** (1 BLOCKER, 3 HIGH, 6 MEDIUM, 7 LOW); **Step 06 met
after listed non-blocking corrections** (1 HIGH, 5 MEDIUM, 3 LOW). Fixes landed in the commit after
Step 07 part 1 (`4b0e2822`) because they touch the same files; unit 103 and integration 34 pass.

## Resolution — Step 05

| Finding | Fix | Test |
|---|---|---|
| BLOCKER: no Web execution point | built in Step 07 (Web QA build: the runner is the main loop, a JavaScriptBridge callback only enqueues, requests run in the runner's `_process` exactly as natively) — see the Step 07 report | Step 07 Web tests |
| HIGH: stop during start replied "stopped" but the game came up | a start checks a stop signal at every phase; `session.stop` on a starting session stops it, waits, then reports | gateway `Step 05 review: a stop during the start…` |
| HIGH: concurrent starts passed the 4-session cap; rendered launches took no heavy slot | starting sessions count; a rendered launch holds the host heavy slot until the runner is ready | same test (6 concurrent → ≤ 4 up) |
| HIGH: a session whose own game wrote its real user folder stopped "ok" | the stop completes, then fails `E_CHECK_FAILED` with the isolation report | gateway `… fails its stop (E_CHECK_FAILED)` |
| MEDIUM: artifact.get re-read by path; loaded whole files; served anything in the run and hard links | one descriptor, hashed in chunks, content only up to `max_bytes`; only `artifacts/`; hard links refused | gateway `artifact.get serves only artifacts/…` |
| MEDIUM: restart dropped viewport, commit, fixture knobs | restart reuses the original input (a fixture session needs the fixture ceiling again) | restart asserts the 640×360 viewport; fixture restart refused without the ceiling |
| MEDIUM: an import of a killed daemon kept running | heavy jobs record their child (pid, start time, command-line marker) in the host lease; reaping kills a dead holder's child after checking all three | reaping test |
| MEDIUM: threat-model tests named but missing | THREAT_MODEL now maps each test id to the test that implements it | — |
| L-05-1 unlimited connections and buffers | at most 64 connections; 8 MiB per connection counted in bytes | — |
| L-05-2 reaping without the command line | pid + start time + command-line marker | reaping test |
| L-05-3 home and logs world-readable | home, run folders 0700; logs 0600 | — |
| L-05-4 `block` hook in every session; token readable by the game | `block` only with `GAMO_STUDIO_TEST_HOOKS=1` (a fixture knob); the runner unsets the token after reading it | malformed test asserts `block` is absent in a plain session |
| L-05-5 "the runner never ships" did not test a QA pack | replaced in Step 07 by the QA-pack vs release-pack comparison | Step 07 Web tests |
| L-05-6 cancel during import/launch did not stop it | the import process gets the abort signal; a stop before the hello unblocks the start at once | interrupted-work test |
| L-05-7 a stopped daemon was waited on for minutes | the daemon sends a heartbeat every 5 s while it works; the CLI gives up after 30 s of silence (`GAMO_STUDIO_DAEMON_SILENCE_MS`) | gateway `a stopped (SIGSTOP) daemon is reported…` |

## Resolution — Step 06

| Finding | Fix | Test |
|---|---|---|
| HIGH: a replayed session log failed on the old id and left the new session running | the command log records the ids each result created; a batch maps old ids to the replay's ids in later steps; a failed batch stops the sessions it started (unless `keep_sessions`) | cli `a logged session workflow replays as a batch…` |
| MEDIUM: the 1 MiB bound depended on the route | the bound is in the registry (every route); batch reports keep envelopes up to 64 KiB inline | cli06 `results stay inside the bound` |
| MEDIUM: help and COMMANDS.md did not mention `--output`, `--stream`, `--no-log` | the generated reference header lists every common option | T-CLI-DOCS |
| MEDIUM: a logged `--dry-run` replayed as a real run | a step's `dry_run` is honoured | cli06 |
| MEDIUM: CLI parity covered only read commands outside the daemon | the replay test drives stateful commands through the daemon and compares results; the read-command parity stays | cli |
| MEDIUM: the batch budget only stopped new steps | each step gets the remaining budget as an abort signal; a batch over budget fails | cli06 |
| L-06-1 `--output` into a missing folder crashed | `E_PATH` envelope | cli terminal test |
| L-06-2 parse errors ignored `--ndjson` | honoured | cli06 |
| L-06-3 `--prefix` and `--json` override each other | `E_SCHEMA` in both orders | cli06 |

## Review report (unedited; SHA-256 `cb66fae63fdcd557996577c2f9997403ad1673f9ac922afcb535ab7506421726`)

# Independent review — GAMO Studio Steps 05 (#201) and 06 (#202)

Reviewer: a fresh agent context that did not write this code. Reviewed tree: `0b33a93e` (detached
worktree `gamo-studio-review/step0506/gamo`, removed at the end). Step 05 = `15c7426c` plus the
gateway parts of `e2f7c464`; Step 06 = `b110a095` plus the CLI parts of `e2f7c464`.
Every finding below was reproduced by a command or probe in this folder. Line numbers are in
`gamo-studio/` at `0b33a93e`.

## Verdicts

| Step | Verdict |
|---|---|
| **05** (#201) | **not met** — 1 blocker: the frozen exit-row item "Web execution point is the runner's `_process`" has no implementation and the runner contradicts it; plus 3 high (stop-during-start, admission bypass, own-game isolation never fails) |
| **06** (#202) | **met after listed non-blocking corrections** — the core acceptance (discover, execute, fetch verified files and handle errors from the command line alone) is shown; H-06-1 (log replay of a session workflow leaks a session) and the MEDIUM items must be corrected before closing |

## Commands run and host load

| When (UTC) | Command | Result | Load / memory at the time |
|---|---|---|---|
| 16:20 | `gamo-studio/bootstrap.sh` (GAMO_STUDIO_HOME=…/step0506/home) | doctor ok | load 17.9; 7.8 GB available |
| 16:20 | `npm test` | **96 pass, 0 fail** (17 s) | load 14.0; 7.4 GB available; **swap 8191/8191 MB full** |
| 16:20–16:23 | `npm run test:integration` | **19 pass, 0 fail** (166 s); headless ping p95 7.137 ms; rendered p95 1.922 ms; kill -9 → processes gone in 10,440 ms | load 16.4 → 5.4; 7.0 → 6.3 GB available; swap full |
| 16:35 | mutation run 1 (`evidence/mut1.txt`) | 18/18 pass with 3 guards removed | load 10.8 |
| 16:37 | mutation run 2 (`evidence/mut2.txt`) | T-GW-ORPHAN fails without the watchdog (as it should) | — |
| 16:26–16:45 | probes P1–P9, D2–D8 below | see findings | load 3–14; 12–13 GB available |

Full logs: `logs/unit.log`, `logs/integ.log`, `logs/*.load.txt`. Heavy jobs used the real host-wide
slot (`~/.local/state/gamo-studio-host`, empty after the review). No process started by this review
is left (checked with `ps` for `step0506`); one orphan created by mutation run 2 (watchdog disabled
on purpose) was killed by its process group after checking its `--script` path was this checkout.

## Step 05 — clause / exit-row table

| Clause or exit-row item | Status | Evidence | Would a test fail if broken? |
|---|---|---|---|
| Real reference runtime round trip | MET | T-GW-RT passes; ping/probe/capture from inside Godot | yes |
| Independent sessions, no cross-talk | MET | request counts 52/2; separate runs, homes, pids | yes |
| Interrupted jobs | PARTLY | cancel during launch OK (test); **stop during start leaves the game running (H-05-1)**; cancel during import does not stop the import (L-05-6) | stop-during-start: no test |
| Malformed commands | MET | runner and daemon survive garbage; P8: 9 malformed JSON-RPC shapes, 200,000-deep nesting, a 9 MiB line — daemon answers after each | yes (runner/daemon tests) |
| Denied fixture / public access | MET (native) / PARTLY | fixture knobs need `fixture` ceiling (test); listeners 127.0.0.1 + 0600 socket (test + `ss`); "fixture bridge in production export" test cannot fail (L-05-5) | partly |
| Artifact integrity | PARTLY | hash on read, 0444, tamper → E_CHECK_FAILED (test); **second read by path follows a swapped symlink (M-05-1); hardlinks and whole-run root (M-05-4); memory unbounded (M-05-2)** | race case: **no** (mutation 1) |
| No orphan process | PARTLY | T-GW-ORPHAN passes (10.4 s); **import child not in the lease (M-05-5)**; game started after a "stopped" reply (H-05-1) | yes for the session group (mutation 2) |
| Least privilege, explicit roots, no shell | MET / PARTLY | argv only (T-SEC-ARGV); env allowlist verified in `/proc/<pid>/environ` of a daemon-started rendered session (`evidence/d_environ.txt`); artifact root is the whole run (M-05-4); T-SEC-INJECT absent | env: yes (canary) |
| Per-session serialized mutation / revision | PARTLY | queue (32) and E_REVISION work through `Gateway.request`; **no registered command uses `mutation: true`** — every session's revision is always "0"; start/stop/restart are not serialized (H-05-1) | queue bound: yes |
| Bounded queues / timeouts / output | PARTLY | 1 MiB result bound only in the daemon path (M-06-1); daemon connections unbounded (L-05-1); request timeouts OK | — |
| Concurrent sessions, crash/restart | PARTLY | crash → E_RUNTIME, restart works; **restart drops viewport/commit/fixture knobs (M-05-3)** | no |
| Exit row: T-GW-ORPHAN (kill -9 of the gateway) | MET | test passes; fails with watchdog disabled (mutation 2); recycled pid test passes | yes |
| Exit row: lease-based admission across two gateways | PARTLY | heavy slot is host-wide and lease-based (test); **session admission is per gateway, in memory, and bypassable: 6 of 6 concurrent starts ready with a cap of 4 (H-05-2)** | cap: **no** (mutation 1) |
| Exit row: child env allowlist test | MET | canary test; own `/proc` check | yes |
| Exit row: native round trip p95 ≤ 20 ms | MET | 7.137 ms headless, 1.922 ms rendered, under load 14–16 | yes |
| Exit row: Web execution point is the runner's `_process` | **NOT MET** | no Web binding anywhere (B-05-1) | no test exists |

## Step 06 — clause / exit-row table

| Clause or exit-row item | Status | Evidence |
|---|---|---|
| CLI over the shared registry and gateway | MET | every invocation is one registry command; stateful → daemon job |
| Generated help, shell-friendly usage | MET / PARTLY | help from definitions (test fails when a property is dropped — mutation checked); **CLI-level options `--output`, `--stream`, `--no-log` are in no help or COMMANDS.md (M-06-2)** |
| `--json` / NDJSON to stdout, diagnostics to stderr | MET / LOW gaps | parse errors ignore `--ndjson` (L-06-2) |
| Stable exit codes (ADR-0011) | MET with a gap | table matches ADR; an uncaught exception path exits 1 with a stack trace (L-06-1) |
| capabilities / schema / doctor | MET | `capabilities.get`, `registry.describe/export`, `doctor.run` |
| session start/stop/list, jobs status/wait/cancel, artifacts list/get | MET | integration tests in a pty; own runs |
| Batch with bounded timeout and explicit fail policy | PARTLY | stop/continue policies tested; **budget is a start deadline, not a bound (M-06-5)**; daemon batch above 1 MiB loses its report (M-06-1) |
| No hardcoded absolute paths, no prompts | MET | test + pty runs |
| Deterministic JSON sequences, replayable logs | PARTLY | stateless logs replay; **a session workflow does not replay and leaks a session (H-06-1)**; a logged CLI dry run replays for real (M-06-3, latent) |
| Dry run for authoring/release | PARTLY | registry refuses `--dry-run` where unsupported (test); replay drops it (M-06-3); no authoring/release command exists yet |
| Docs generated from schema | MET | T-CLI-DOCS fails on a stale file; header omits CLI options (M-06-2) |
| CLI parity contract for later commands | PARTLY | T-PARITY-CLI covers read, non-stateful examples only (M-06-4) |
| Integration tests from a real terminal: invalid flags, disconnection, cancellation, artifacts | MET | `script` pty; Ctrl-C → E_CANCELLED, nothing left; daemon killed → E_SESSION exit 5 |
| Acceptance: agent discovers and executes reference functionality, gets verified files, handles errors without GUI | MET (with M-06-2) | `help`, `registry.list`, `session.*`, `capture.frame`, `artifact.get --sha256` |
| Exit row: generated help equals the registry | MET | unit test, mutation fails it |
| Exit row: exit codes per ADR-0011 | MET (L-06-1) | `EXIT_CODES` = ADR table |

## Findings

### BLOCKER

**B-05-1 [05] The exit-row item "Web execution point is the runner's `_process`" is not built, and
the runner as written would quit on the Web.** There is no Web binding: no `JavaScriptBridge`
callback, no enqueue/drain, no Web runtime in `src/runtime/` (grep finds none). `runner.gd:33-50`
reads the port and token from `OS.get_environment` and uses `StreamPeerTCP`; in a Web QA build the
environment is empty, so `_initialize` reaches `quit(4)` (`runner.gd:48`) before any `_process`.
The comment at `runner.gd:7,10` and the ADR-0003 addendum ("their execution point is the same
`_process`") assert what no code or test shows. ROADMAP §2 row 05 is frozen; ADR-0003 says "C-12 and
C-13 are implemented and tested in Step 05"; ROADMAP's dependency list puts "Web binding
(enqueue-only callback, string ids, batched inputs)" in 05. No deferral is recorded (DECISIONS lists
C-12 as "Steps 05/07" without moving this item). **Fix:** either implement the enqueue-only callback
drained in `_process` with a Web runner branch (no env/TCP) and a browser test that a request
executes in `_process`, or record an owner-visible deferral of this item to 07b (DECISIONS +
ROADMAP row) and report it as an open gate; in both cases correct the runner's Web comments.

### HIGH

**H-05-1 [05] `session.stop` of a starting session says "stopped" but the game launches anyway.**
`stopSession` (`gateway/gateway.mjs:166-176`) does not coordinate with a `startSession` in progress
(`:113-157`): with no `s.native` yet it marks the session stopped and finishes the run, and the start
continues. Probe P2/P3 (`probes/p2_sessions.mjs`, `evidence/p2_sessions.json`): stop reply
`"stopped"`, start job `"done"`, session state afterwards `"ready"`, Godot pid alive, run manifest
`finished` set while it runs. **Fix:** a per-session lifecycle lock; stop of a starting session
aborts the start (its AbortController) and waits for it; test: stop during copy, import and launch →
no process, state stopped.

**H-05-2 [05] Session admission is per gateway, in memory, and bypassed by concurrent starts.** The
cap counts only sessions that already have `s.native` (`gateway.mjs:117`), so starts that are still
copying/importing are invisible: 6 concurrent `session.start` against `MAX_SESSIONS = 4` → **6 ready**
(P2). The memory floor is read once per start before the copy (`:119-120`), so all six pass it
together. Sessions are not counted host-wide in the lease ("one admission lease for in-process and
daemon"); rendered launches do not take the heavy slot although `workspace/lease.mjs:52` says they
do (`gateway.mjs:136` wraps only the import). Mutation 1 (cap → 1000): all tests still pass. On a
host that has lost its network to memory exhaustion three times this is the T-17 risk. **Fix:**
reserve the slot synchronously on entry (count `starting`), keep a host-wide session count in the
lease, take the heavy slot for rendered launches as documented; test N+2 concurrent starts.

**H-05-3 [05] `session.stop` never fails for a change in the session game's own real user folder.**
ADR-0003 addendum and ADAPTER_CONTRACT §7 / ADR-0008: "fails only for the session's own". The
handler only adds a warning (`features/session/commands.mjs:38`). P9 (`probes/p9_isolation_fail.mjs`,
real XDG homes redirected into the review folder): a write into the sandbox's (redirected) real
`app_userdata` during the session → `own_game_changed: true`, **`ok: true`, exit 0**. No negative test.
**Fix:** after stopping, return `E_CHECK_FAILED` (declare it) with the isolation report; test with a
seeded write.

**H-06-1 [06] Replaying a command log of a session workflow leaks a session.** A log of
`session.start` → `session.ping <sid>` → `session.stop <sid>` replayed with `gstudio batch` starts a
**new** session, fails on the old id (`E_SESSION`), stops (policy `stop`) and leaves the new session
running (`evidence/d5_replay.json`: step 0 started `session-…18e46a`; `session.list` afterwards showed it `ready` with a live pid; this review then stopped it). Logs carry
literal ids and the batch has no way to bind a step's result into a later step, so the reference
functionality's sequences are not replayable, and a failed replay does not clean up what it started.
**Fix:** step references (e.g. `{"$step":0,"path":"/result/session"}`) or an id map applied on
replay, and compensation on stop (stop sessions the batch started); test: the replay ends with 0
sessions started by it.

### MEDIUM

**M-05-1 [05] `artifact.get` re-reads the file by path after the confined open (T-21).**
`features/artifacts/commands.mjs:44` calls `describeArtifact(target)`, which does
`fs.readFileSync(file)` (`core/artifacts.mjs:13`) — a second open that follows symlinks. P5
(`probes/p5_artifact_paths.mjs`, a swap made at a fixed point inside the handler's own fd read):
the gateway opened `scratch/p5/outside/secret.txt`. The returned bytes still come from the fd (no
leak), but a FIFO there blocks the daemon's event loop and a device such as `/dev/zero` grows memory
without bound. The T-SEC-PATH race test does not exist: mutation 1 removed `O_NOFOLLOW` and the inode
check (`core/confined.mjs:12-16`) and all 18 tests passed. **Fix:** describe from the buffer already
read; add a race test that fails on the mutated code.

**M-05-2 [05] Artifact reads are unbounded in memory.** `artifact.get` allocates the whole file
(`commands.mjs:42`) and `describeArtifact` reads it again, whatever `max_bytes` is; `artifact.list`
reads every file. 300 MB sparse file, `--max-bytes 1024`: **max RSS 701 MB**; `artifact.list`: 397 MB;
baseline CLI 90 MB (`evidence/p7_time.txt`). Later artifacts (videos, traces) will be larger.
**Fix:** stream the hash from the fd; read content only up to `max_bytes`; refuse above a size limit.

**M-05-3 [05] `session.restart` drops the session's configuration.** `restartSession` restarts with
`{project, runtime}` only (`gateway.mjs:180`): P4 — a 640×360 rendered session restarts at
**960×540** (capture width 640 → 960; identity `display.viewport` changes); `commit`,
`include_dirty` and `fixture_env` are dropped the same way. **Fix:** keep the start input on the
session and restart from it (re-checking the ceiling for fixture knobs).

**M-05-4 [05] Confinement root is the whole run, and hardlinks are served.** `artifact.get` reads
any file under the run folder — `manifest.json`, `env/home/*` (the game's private home), `logs/`,
`copy/` (P6b; `evidence/p6b_manifest_get.json`: `manifest.json` returned, `kind` = the run id).
A file outside the run hard-linked into `artifacts/` is listed and returned (P6: `nlink 2`, content
`OUTSIDE-THE-RUN`). **Fix:** root = `<run>/artifacts` (or an explicit list), refuse `nlink > 1`.

**M-05-5 [05] Children the lease does not track.** `kill -9` of the daemon during `import`
(`evidence/d6.txt`): `godot --headless --import` is reparented and keeps running until it finishes by
itself (sandbox: within 10 s; a large game: its whole import); it is not in `lease.json`
(`evidence/d6_h3_lease_after_kill.json`), and the heavy slot it ran under is freed with the dead
daemon (the holder pid is the daemon), so a second heavy job can start beside it. A game whose main
thread hangs never runs the watchdog; it is reaped only at the next daemon start (CLI calls never
construct a Gateway, so they never reap). **Fix:** record import/export children (pid + start) in the
lease and reap them; make the child the heavy-slot holder.

**M-05-6 [05] Threat-model tests are missing or unnamed.** THREAT_MODEL names T-SEC-INJECT (no test),
T-SEC-PATH race case (none — M-05-1), T-GW-SERIAL, T-GW-ADMIT, T-SEC-LISTEN, T-GW-ISO (behaviour
partly tested under other names; IDs absent from tests and TESTS.md). The one-link-per-session rule
(`runtime/native.mjs:65`) is untested (mutation 1 removed it; all pass). **Fix:** add the named tests
and a NEGATIVE for each guard.

**M-06-1 [05/06] The result bound depends on the front end.** `MAX_RESULT_BYTES` is applied only in
`Gateway.invoke` (`gateway.mjs:57`); the CLI's in-process path calls `reg.invoke` (`cli/main.mjs:145`).
In-process: a batch of `protocol.echo` returns **1,573,560 bytes, exit 0**; `artifact.list` of 6,000
files **1,829,476 bytes**. The same batch through the daemon returns **`E_INTERNAL`, exit 10** ("a
Studio defect") with no step report — after its `run.create` step had already run
(`evidence/d4_batch.json`). **Fix:** bound results in the registry for every front end; bound batch
reports (per-step status/code, truncated envelopes) so a batch never loses its report.

**M-06-2 [06] Help and COMMANDS.md omit the CLI-level options.** `--output` (artifact.get), `--stream`
and `--no-log` appear in no per-command help (`cli/help.mjs:36`) and not in `COMMANDS.md`
(`evidence/help_artifact_get.txt`: 0 matches). "Obtain verified files from the command alone"
therefore needs knowledge outside the help (or decoding `content_base64` by hand). **Fix:** generate
the options line from `CLI_FLAGS` (`main.mjs:22`) with per-command applicability, and test that every
flag the parser accepts appears in help.

**M-06-3 [06] A logged CLI `--dry-run` replays for real.** The log line carries `dry_run: true` at the
top level (`main.mjs` `appendLog`); `batch.run` ignores unknown step keys (`batch/commands.mjs:8`)
and runs each step with the batch's own `ctx.dryRun`. P1 (`probes/p1_dryrun_replay.mjs`, real batch
feature, a release-class command honouring `ctx.dryRun`): direct `{dry:true}`, replay `{dry:false}`,
**"REAL RELEASE"**. Today only `batch.run` reads `ctx.dryRun` (`run.clean` uses an input field and
replays correctly — checked), so this is latent until the first authoring/release command.
**Fix:** honour a per-step `dry_run` (or refuse steps that carry one); test.

**M-06-4 [06] The parity contract has blind spots.** T-PARITY-CLI compares only read, non-stateful,
session-free examples (`tests/unit/cli06.test.mjs:125`). The daemon path, error envelopes,
control/capture commands, dry runs and bounded output are outside it — M-06-1 passes every test.
**Fix:** compare daemon vs in-process for every command example with a stub session port, including
failures.

**M-06-5 [06] The batch budget is a start deadline, not a bound.** `batch/commands.mjs:25,30` only
skips steps not yet started: `--timeout-ms 1` with a 495 ms step → `ok`, exit 0
(`evidence/budget.json`). A running step can exceed the budget by its own timeout (up to 600 s).
**Fix:** abort cancellable steps at the deadline and report `E_TIMEOUT`.

### LOW

- **L-05-1 [05]** Daemon connections are unlimited and each may buffer 8 MiB (`daemon.mjs:34,38`;
  counted in UTF-16 units, not bytes): 40 idle connections × 7 MiB → daemon RSS 253 → 658 MB, not
  returned (`evidence/p8_rpc.json`). Same-user only. Cap connections and per-connection buffer.
- **L-05-2 [05]** Reaping checks pid + start time (`gateway.mjs:47`); ADR-0003 C-13 says start time
  **and command line**.
- **L-05-3 [05]** The Studio home and `logs/commands.ndjson` are created with umask defaults (0775 /
  0664, also the real `~/.local/state/gamo-studio`), contrary to `daemon.mjs:7` ("the socket's
  directory … owner-only"); the socket itself is 0600.
- **L-05-4 [05]** The runner keeps a `block` test hook (30 s stall, `runner.gd:147`) in every session,
  and the session token stays in the game's environment (readable by game code); unset it after
  reading.
- **L-05-5 [05]** "The runner never ships" exports a plain `fs.cpSync` copy of the sandbox
  (`gateway.test.mjs:221`), not a session copy or a QA pack, so it cannot fail for the regression it
  names; the Web QA pack (where the runner is packed under `res://studio/**`) does not exist yet.
- **L-05-6 [05]** Cancel during import does not stop the import (`importProject` gets no signal); a
  cancel during launch leaves the handler waiting for the 60 s hello timeout (`native.mjs:119`:
  `stopping` suppresses `failed`), so `handler_stopped` is false.
- **L-05-7 [05]** The CLI has no liveness bound on the daemon: with the daemon SIGSTOPped,
  `session.list` was still waiting at 20 s (`evidence/d8.txt`; default 660 s, `daemon.mjs:79`).
- **L-06-1 [06]** `artifact.get --output` into a missing directory: uncaught `ENOENT`, stack trace,
  no envelope, exit 1 (`main.mjs:103`; `evidence/output_enoent.txt`).
- **L-06-2 [06]** Parse errors before argument parsing ignore `--ndjson` (22-line pretty envelope).
- **L-06-3 [06]** `--prefix run. --json '{"prefix":"job."}'` silently overrides; the reverse order is
  refused as "given twice".

### Checked and found sound

Token handshake (constant-time compare after a fixed-length check; a wrong token before the runner
is refused and the runner is then accepted; another local user cannot read `/proc/<pid>/environ`);
second authenticated link refused (by code, untested); loopback-only listeners and the 0600 socket
(`ss`); stale socket/pid handling (kill -9 then `daemon.start`); two daemons started together on one
home — 26 staggered trials, never two live daemons (`evidence/d2_sweep.txt`); malformed and deep
JSON-RPC; Ctrl-C in a pty (their test); env allowlist on Godot, xvfb-run and Xvfb; kill -9 of Godot
and of the daemon (rendered group gone by the watchdog); replay refuses a step recorded with a wider
`--allow`.

## Kept probes and evidence

`probes/` (P1 `p1_dryrun_replay.mjs`, P2–P4 `p2_sessions.mjs`, P5–P6 `p5_artifact_paths.mjs`,
P8 `p8_daemon_rpc.mjs`, P9 `p9_isolation_fail.mjs`, and their NDJSON inputs), `evidence/`, `logs/`.
Each probe exits 1 when it shows its defect. Hashes in `SHA256SUMS` (`sha256sum -c SHA256SUMS` from
this folder).
