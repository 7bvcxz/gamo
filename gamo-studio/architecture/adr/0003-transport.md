# ADR-0003 — Transports

**Context.** Two links: gateway ↔ game runtime, and client (CLI, Editor, MCP) ↔ gateway. #201
requires no public control server, explicit handshake, bounded queues, no orphan processes.

**Gateway ↔ runtime options.**
| Option | Native | Web | Notes |
|---|---|---|---|
| A. stdin/stdout of the Godot process | possible | no | `OS.read_string_from_stdin` blocks; needs a thread; engine logs share stdout |
| B. **TCP loopback, game connects out to a per-session port with a token** | yes (spike S1e) | no | non-blocking `StreamPeerTCP` polled per frame; logs stay separate |
| C. WebSocket from the game | yes | yes | adds a server dependency; a game-side network client in QA builds |
| D. **CDP `page.evaluate` into a `JavaScriptBridge` callback** | no | yes | no network from the page; Playwright already drives every Web suite |
| E. HTTP polling | yes | yes | latency, more moving parts |

**Decision.** B for native, D for Web, behind one message protocol (`hello/welcome/req/res/evt`,
newline-delimited JSON, ids, versions — ARCHITECTURE §14). Binary payloads: native SDK writes files
into the session run directory and sends path + SHA-256; the Web SDK cannot write host files, so it
sends bounded base64 chunks and the gateway writes and hashes them. Frames are always read inside
the engine after `frame_post_draw` (never a CDP page screenshot, history H-007).

**Trade-off accepted with D.** Web sessions live in a Playwright-owned browser. A Step 23 "live
preview" of a Web session in the owner's own browser is therefore a view of that page (screencast
or frames), not the owner's browser running the game; option C (WebSocket from the game) would
allow the latter at the cost of a network client in QA builds. Revisit at Step 23 if needed.

**Client ↔ gateway decision.** One-shot CLI commands run the gateway in-process (no daemon needed
for stateless work or for a scripted batch in one process). Long-lived sessions use a daemon on a
Unix domain socket (mode 0600) under the Studio run root, JSON-RPC 2.0. The Editor uses HTTP + WS
on 127.0.0.1 with a per-launch token, a `Host` header check (127.0.0.1/localhost:<port> only,
against DNS rebinding) and an `Origin` check on both HTTP and the WebSocket upgrade. MCP uses stdio. No non-loopback
listener exists in any mode.

**Consequences.** Two runtime bindings to test (conformance suite runs both). The daemon needs
lifecycle commands (`daemon start/stop/status`) and stale-socket handling.

**Reversibility.** High; the protocol is transport-neutral.

**Status.** accepted with conditions (Step 02 freeze, 2026-12-14; conditions in DECISIONS.md).

**Web binding, precisely (Step 02 freeze, C-12).** The JavaScript callback only enqueues; commands
execute in the runner's `_process`, the same execution point as native. Ids travel as strings
(numbers came back as floats in spike S2a). A command may carry a batch of tick-addressed inputs so
one round trip schedules many ticks. Latency targets: native p95 ≤ 20 ms; Web p95 ≤ 80 ms (spike
S2a measured 34–55 ms per `page.evaluate`), to be measured in Step 05/07. QA-vs-shipped check
(T-WEB-PACKDIFF): the QA pack differs from a pack exported from the same session copy without
Studio only under `res://studio/**`, in the `run/main_loop_type` setting, by exactly one added
`GamoStudioRunner` entry in `.godot/global_script_class_cache.cfg` and by `res://studio/` entries in
`.godot/uid_cache.bin` — compared semantically, not by bytes (re-review N-9). The page shell is the
game's own deploy shell where the game has one; QA contexts block non-loopback requests (the deploy
loader would otherwise fall back to `raw.githubusercontent.com` and `version.json`) and record the
hash of the pack actually loaded.

**Gateway topology (C-13).** One host-wide lease file under `$GAMO_STUDIO_HOME` holds the session
registry and heavy-job slots for the in-process gateway and the daemon alike; the SDK runner exits
when its gateway link is lost for 10 s (watchdog); reaping checks process identity (start time and
command line) before killing; Playwright browsers and the QA HTTP server are owned by the session
lease. Test T-GW-ORPHAN: SIGKILL the gateway during a 20x session; within 15 s no Godot, Xvfb or
Chromium process of that session remains; a recycled PID is not killed.

**Conditions (accepted with conditions):** C-12 and C-13 are implemented and tested in Step 05.

## Addendum — Step 05 implementation (2026-12-14)

Implemented in `src/protocol/wire.mjs`, `src/runtime/native.mjs`, `src/gateway/{gateway,daemon,commands}.mjs`,
`src/features/{session,jobs,artifacts}/commands.mjs`, `sdk/godot/studio/runner.gd`; tested by
`tests/integration/gateway.test.mjs`, `tests/unit/{protocol,security}.test.mjs`.

- **Runner.** `sdk/godot/studio/runner.gd` is the main loop (`--script`, outside the game's res://).
  Natively it instances the main scene in `_initialize`; in a Web QA build it adopts `current_scene`
  (CLOCK_CONTRACT §2). It connects out to `127.0.0.1:<port>` with the session token, sends `hello`,
  and answers requests in `_process` (the same point natively and on the Web). Commands in Step 05:
  `ping`, `probe`, `capture.frame` (after `frame_post_draw`, PNG written into the run folder, hash
  returned), `quit`, and `block` (a stall for tests). Watchdog: no gateway link for 10 s → quit.
  The clock and adapters come in Step 07.
- **Sessions.** `session.start` = run folder (id = session id) → session copy of a commit →
  import under the host-wide heavy slot → launch (headless, or `xvfb-run` for rendered) with an
  allowlisted environment and private homes → handshake → probe → identity and `session.json`.
  One process group per session, killed as a whole. Fixture knobs need the `fixture` ceiling. At
  most 4 live sessions per gateway; refused below the toolchain's memory floor. `session.stop`
  checks every game's real user folders (deletions included) and fails only for the session's own.
- **Mutations** to one session are serialized through a bounded queue (32) and bump a revision;
  `expectedRevision` → `E_REVISION`.
- **Jobs.** Any command can run as a job of the gateway (`job.submit`), with progress events
  (`job.events`), a bounded wait (`job.wait`) and `job.cancel` (cancellable commands stop and clean
  up; others run on, as the Step 04 addendum says).
- **Daemon.** `gstudio daemon.start` spawns `bin/gstudio-daemon` detached; it listens on
  `$GAMO_STUDIO_HOME/gateway.sock` (0600), JSON-RPC 2.0 over NDJSON, method = command id,
  `params.stream` → progress notifications before the result. The CLI forwards `stateful` commands
  to the daemon when it runs; otherwise they fail `E_SESSION` with the `daemon.start` hint. On start
  the daemon reaps orphans of dead gateways (pid AND start time).
- **Bounds.** Results ≤ 1 MiB (else an error pointing at artifacts); runner lines ≤ 1 MiB; daemon
  requests ≤ 8 MiB; 200 jobs kept; 1,000 events per session.
- **Measured** (this host, 2026-12-14): headless ping p50 6.9 ms / p95 7.2 ms (the headless main
  loop's frame time); rendered p95 1.6 ms; session processes gone 10.2 s after `kill -9` of the
  daemon. Web sessions (07b) are not built yet; their execution point is the same `_process`.

