# GAMO Studio — Master Architecture (Step 01, issue #197)

Status: **draft for the Step 02 design-freeze review.** Decisions are recorded as ADRs in
`adr/`; each is reversible until Step 02 freezes it. Derived from `AUDIT.md` (findings F1–F14),
`LESSONS.md`, `RISKS.md` and the spikes in §11. Requirement-to-component-to-test mapping:
`TRACEABILITY.md`.

## 1. What Studio is, in one paragraph

Studio is a **Node.js toolchain plus a small GDScript SDK** that attaches to an *unmodified*
Godot game from the outside. Every capability is a typed command in one registry. A gateway
dispatches commands to feature modules and to live game sessions. A game session is a real Godot
process (native, headless or rendered) or a real browser page (Web), started by Studio with a
private data home, driven by a Studio-owned integer-tick clock through a thin per-game adapter.
The CLI, the local Web Editor and the MCP server are three front ends on the same gateway. Games
stay independent: they build, test and deploy exactly as today, and they never import Studio.

## 2. Principles (each traced to evidence)

| # | Principle | Because |
|---|---|---|
| P1 | **Attach from outside; never require a game to import Studio.** | Games forbid autoloads / `../` / other names by test (F11); CI checks out one game folder (F11); spike S1 shows an external runner works |
| P2 | **One registry; every action is a command; front ends are thin.** | #196 Command First; F7 (five ad-hoc surfaces today) |
| P3 | **Studio owns time in QA; the game owns time in production.** | Seven clock designs (F2); production 1x behaviour must not regress (#224, #225) |
| P4 | **More quanta per frame, never a bigger quantum.** | Rules integrate with `dt` in Windup and Motorio (F2) |
| P5 | **No silent loss.** Ticks, frames, errors and skipped checks are counted and reported. | Corn drops ticks (F4); history H-031, H-058 |
| P6 | **Evidence is real and addressed**: post-draw frames with frame IDs and tick IDs; headless has no pixels. | History H-007…H-012 (L-01) |
| P7 | **Capabilities are declared, and "unsupported" is an answer.** | Five state-ownership shapes, varying determinism (CAPABILITY_MATRIX §3) |
| P8 | **Isolation is enforced by the launcher**, not remembered by suites. | F9; measured in Step 00 |
| P9 | **No shared gameplay code, no ECS, no engine wrapper.** | #196; AUDIT §7 |
| P10 | **Every gate has a negative control.** | History H-061, H-062; Step 00 selftests |

## 3. Components and package boundaries

All Studio-owned code lives under `gamo-studio/`. Studio-owned Godot projects sit at depth 3.

```
gamo-studio/
  bin/gstudio                 CLI entry point (Node, no build step)
  package.json + lockfile     pinned Node dependencies (Step 03)
  src/
    core/        ids, errors, envelope, canonical JSON, int64 wire format, sha256, artifact store, logging
    registry/    command definitions, JSON Schema validation, capability model, coverage checks
    workspace/   project discovery (manifests), toolchain doctor, run directories, isolation, limits
    runtime/     session launchers: native (godot --script), rendered (xvfb), web (Playwright); supervision
    protocol/    Studio <-> SDK wire protocol (JSON lines over TCP; JS bridge on Web); versions
    features/
      time/        clock commands (inspect/set/pause/resume/step/advance) -> SDK
      state/       projections, entity queries, diff, canonical hash
      events/      event tail/subscribe, traces
      snapshot/    snapshot/checkpoint save/load/diff/restore
      replay/      record/play/seek/compare, divergence report
      evidence/    capture screenshot/frames/video/trace, contact sheets, gap detection
      assets/      asset studio (Step 15)
      animation/   animation studio (Step 16)
      content/     game data, transactional config (Step 17)
      scenario/    scenario lab (Step 18)
      timelab/     1/10/20x equivalence lab (Step 19)
      agents/      role contracts, orchestration (Step 20)
      qa/          gates, suites, defects, perf/audio (Step 21), gameplay QA & balance (Step 22)
      release/     build/export/verify/release-plan (Step 26)
    gateway/     composition root: dispatcher, sessions, jobs, permissions, streaming, transports
    cli/         argument parsing generated from the registry; output formatting; exit codes
    editor/      local Web Editor (static app + gateway HTTP/WS transport) (Steps 23–24)
    mcp/         MCP stdio server over the registry (Step 25)
  sdk/godot/studio/          GDScript SDK, versioned: runner, protocol client, clock & scheduler,
                             input queue, capture, snapshot hooks, adapter base interface
  adapters/<game>/           per-game adapter (GDScript) + studio.json capability manifest
  reference/sandbox/         reference game (project.godot at depth 3) — Step 07
  tests/                     Studio's own tests (node:test, GDScript tests, browser tests)
  architecture/              this document, ADRs, audit, baselines, roadmap
  tools/audit/               Step 00 measurement tools
```

### 3.1 Dependency DAG (no cycles)

```
                 core
                  │
              registry ───────────────┐
                  │                   │
   ┌──────────────┼─────────────┐     │
workspace     protocol       features/* (register command handlers;
   │              │            receive a SessionPort/ArtifactPort via context —
runtime ──────────┘            they never import gateway or runtime)
   │                              │
   └────────────► gateway ◄───────┘   (composition root: wires features to runtime)
                    │
          ┌─────────┼──────────┐
         cli      editor      mcp
```

Rules, enforced by a test from Step 04 on (import graph check):
- `core` imports nothing from Studio. `registry` imports only `core`.
- `features/*` import `core`, `registry`, and other features only through declared ports
  (e.g. `timelab` uses `scenario`, `replay`, `state` via their command handlers, not internals).
- Only `gateway` imports `runtime`; only front ends import `gateway`.
- The GDScript SDK imports nothing from any game; adapters import the SDK and read the game they
  adapt; no game imports either.

### 3.2 Ownership of data

| Data | Authoritative owner | Studio's role |
|---|---|---|
| Game rules, balance tables, assets, saves format | The game's own source (`<game>/…`) | Reads; authoring writes go through transactional plans in a worktree (ADR-0009) |
| Live game state | The running game process | Reads a **projection** declared by the adapter; never a shadow model (#207) |
| Player saves and settings | The game, in its `user://` | Never touched; Studio sessions get a private data home |
| QA snapshots/checkpoints | Studio (artifact store) | Created by adapter hooks; separate from player saves (F8) |
| Command definitions, schemas | `gamo-studio/src/registry` | Single source for CLI/Editor/MCP and generated docs |
| Capability manifests | `gamo-studio/adapters/<game>/studio.json` | Declares what the adapter supports, with levels |
| Evidence and run artifacts | Artifact store outside the repo (`$GAMO_STUDIO_HOME/runs/<run-id>/`) | Content-addressed (SHA-256), retained by policy; small reviewed evidence may be committed |
| Decisions | `architecture/adr/` (Studio), root `server/` Decisions API (games, unchanged) | — |

## 4. Runtime model

### 4.1 Session

A **session** = one game process or page, one private data home, one adapter, one clock, one
event log, one permission set. Session lifecycle: `requested → starting → handshake → ready →
(running | paused | stepping) → stopping → stopped | crashed`. A session has a run ID
(`run-<utc>-<random>`), a session token, and a run directory holding logs, artifacts and the
command log (which is also the replay input).

### 4.2 How a game is attached (ADR-0002)

- **Native (headless or rendered):** `godot --path <game> --script <studio>/sdk/godot/studio/runner.gd`
  with `XDG_*` redirected and `GAMO_STUDIO_*` environment (port, token, adapter path). The runner
  is the `MainLoop` (a `SceneTree` subclass outside the project). It loads the adapter by absolute
  path, instantiates the game's main scene as `current_scene`, and drives it. Spike S1 (§11)
  showed: scripts outside `res://` load; the game's autoloads still load (Corn's `Audio`); the
  game's main scene instantiates; TCP loopback works; rendered frames can be captured after
  `frame_post_draw` under Xvfb. Scene reloads by the game (Momonium) keep working because the
  runner, not the scene, holds Studio state.
- **Web:** a **QA build** exported from a disposable *shadow project* (a copy of the game with the
  SDK and adapter added under `res://studio/` and the runner set as the main loop through
  `override.cfg`), served from a private loopback port, opened by Playwright in a fresh context.
  Commands travel by CDP `page.evaluate` into a `JavaScriptBridge` callback; no network from the
  game. The release build is never touched. (Unproven: whether `override.cfg` can set the main
  loop in an export — Step 02 spike; fallback: the shadow's `project.godot` is edited directly.)

### 4.3 Adapter contract (per game, thin)

An adapter is a GDScript class implementing a small interface; every method is optional and its
absence is declared in the manifest:

| Method | Purpose | Example (Corn) |
|---|---|---|
| `attach(game_root, ctx)` | find the game's objects; take over its driver | `main.set_process(false)` disables the wall-clock accumulator |
| `quantum()` | the game's fixed step in its own units | 1 tick = 1/30 s |
| `step(n)` | advance exactly `n` quanta, applying queued inputs at their ticks | `n ×` (`apply inputs`; `sim.set_move`; `sim.step()`) |
| `present(alpha, dt)` | update presentation after a batch (interpolation alpha, presentation dt) | `view.update`, `fx.update`, `hud.refresh` |
| `commands()` | game-specific command handlers (legal input, fixtures, authoring) with schemas | `buy`, `tool.equip`, `move`, … |
| `project(selector)` | state projection (stable IDs, units, declared fields) | `Sim` ledger, player, robots |
| `snapshot()` / `restore(s)` | exact in-memory capture | field capture beyond the lossy save |
| `events()` | drain game events with their ticks | `sim.drain_events()` |
| `determinism()` | declared profile per subsystem | exact / tolerance / unsupported |

The adapter may call into game internals; it is version-pinned to the game's commit and tested by
the conformance suite on every adoption. If a game needs a seam (Corn's clock strategy, #224),
the seam is added to the game's own source, behaviour-preserving at 1x, tested by the game's own
suite — never Studio code inside the game.

### 4.4 Wire protocol (ADR-0003)

Gateway ↔ SDK: newline-delimited JSON over a TCP loopback connection that the **game opens** to
the gateway's per-session port, authenticated by the session token in the first message.
Messages: `hello {sdk_version, adapter, capabilities}` → `welcome {protocol, session}`; then
`req {id, cmd, args}` / `res {id, ok, result|error}` / `evt {seq, tick, type, data}`. Large
binary payloads (frames) are written by the SDK into the session's run directory and referenced
by path + SHA-256, never sent inline. On the Web the same messages travel through
`page.evaluate` and a JS queue.

Client ↔ gateway: one-shot CLI commands run the gateway in-process. Sessions that outlive one
command use a local daemon on a Unix domain socket (mode 0600) in the Studio run root, JSON-RPC
2.0 framing, same envelopes. The Editor uses HTTP + WebSocket on 127.0.0.1 with a per-launch
token; MCP uses stdio. No listener on a non-loopback interface, ever.

## 5. Command model (ADR-0004)

- A command definition: `id` (`domain.verb`, e.g. `session.start`, `time.advance`,
  `capture.frames`), `version`, `summary`, `input` and `output` JSON Schemas, `examples`,
  `side_effect` class, `permission`, `requires` (capabilities), `timeout_ms`, `cancellable`,
  `idempotent`, `revisioned` (CAS), `errors` (stable codes), `artifacts` (kinds produced).
- Side-effect classes, also the permission tiers: `read`, `input` (legal player input),
  `control` (time, session lifecycle), `capture`, `authoring` (writes source data; dry-run first),
  `fixture` (privileged state injection; labelled; never counted as earned), `destructive`,
  `release`. A session is created with a ceiling; a call above it is refused (`E_PERMISSION`).
- Envelope (every result, every front end):
  `{ok, command, request_id, session?, tick?, result | error{code, message, details}, artifacts[], warnings[], timing{started, wall_ms}}`.
- Integers that can exceed 2^53 (ticks, ledgers — Corn counts to 10^12+) travel as decimal
  strings in fields typed `int64`; schemas mark them; the CLI prints them unchanged.
- Units are explicit in field names or schema (`_ms`, `_ticks`, `_px`); non-finite numbers are
  rejected.
- Discovery: `registry.list`, `registry.describe <id>` (schemas, examples), `capabilities`
  (Studio + per-game manifest merged), `doctor`. Docs are generated from the registry.
- Coverage: a test fails if any Studio action in any front end is not a registry command.

## 6. Time model (ADR-0005)

### 6.1 Domains

| Domain | Unit | Moves when | Used for |
|---|---|---|---|
| **Game** | integer tick (`int64`), fixed quantum per game | only when the scheduler steps the adapter | rules, physics, AI, cooldowns, timers, production, events, autosave cadence *if the game ties it to play time*, replay |
| **Presentation** | seconds (float), derived | after each batch: either from game time (`ticks × quantum`, bound) or from wall time (free), per consumer as the adapter declares | animation, FX, camera, interpolation, UI motion, audio playback |
| **Wall / operational** | monotonic µs | always | timeouts, watchdogs, I/O, confirm guards, notice reading time, storage settling, metrics |

`Engine.time_scale` must be 1.0 in every Studio session (asserted). Studio never alters system time.

### 6.2 Speeds and modes

- Speed is a rational `num/den` (exact), from the capability set the adapter declares:
  `0` (pause), `1/4`, `1/2`, `1`, `2`, `5`, `10`, `20`, `max`.
- **realtime** — the game's own driver runs (production behaviour, including Corn's
  cap-and-drop). Studio observes only. Used for 1x regression and human-feel checks.
- **exact** — Studio's scheduler drives: target ticks since the anchor =
  `floor(wall_elapsed_µs × rate × num / (den × 10^6))`; each frame it runs `min(due, budget)`
  ticks, where `budget` is bounded by a per-frame time slice; the rest is **debt**, carried, never
  dropped. If debt exceeds a bound, the session reports `lagging` and, by policy, either keeps
  running at the achievable rate (reported as effective speed) or stops with `E_CLOCK_OVERRUN`.
- **step** — ticks only on `time.step n` / `time.advance until …`.
- **max** — as fast as possible (headless), stopping at a target tick or predicate with a wall
  deadline.
- Reported always: `tick`, requested speed, effective speed over a window, debt, ticks executed,
  ticks dropped (must be 0 outside realtime), frames rendered, wall elapsed.

### 6.3 Inputs and events at the API level

- Every input command has `at_tick` (default: next tick) and a session-wide `seq`. Inputs are
  applied before the step of their tick, in `(at_tick, seq)` order. Inputs addressed to a past
  tick are refused (`E_TICK_PAST`).
- Held inputs are explicit (`press`/`release` pairs with ticks); durations are in ticks for game
  semantics and in wall ms only for wall-domain checks (human-feel gates run at 1x realtime).
- Events carry the tick at which they occurred and a seq; drained per batch.

### 6.4 Determinism limits

Exact replay is promised only for the same build, platform, quantum and adapter version, and
only for subsystems the adapter declares `exact`. Floats are hashed as produced on that platform;
native ↔ Web equality is tolerance-limited until measured (Step 19). Godot engine physics
(`PhysicsServer2D`) is not used by any current game (F1); its determinism profile is established
on the reference project only (Steps 07, 09) and declared there.

## 7. State, snapshot, replay, evidence (outline; detailed in Steps 11–14)

- **Projection** — adapter returns typed data with stable IDs; absent ≠ zero; selectors and
  pagination; bounded size.
- **Canonical hash** — SHA-256 over canonical JSON (sorted keys, int64 as strings, floats in the
  game's own textual form), per subsystem and overall; wall-clock and presentation fields excluded
  by declaration.
- **Snapshot** — adapter capture of everything needed for exact continuation (incl. RNG states,
  pending scheduled work), plus build/config/asset hashes; separate from player saves.
- **Replay** — checkpoint + command log (`(tick, seq, command)`); rewind = restore + replay;
  first divergence = first tick whose sub-hash differs, with the input/event at that tick.
- **Evidence** — frames captured after `frame_post_draw` with `Engine.get_frames_drawn()` and the
  game tick; consecutive sequences checked for gaps and duplicates; headless sessions report
  "no pixels"; video is optional and labelled.

## 8. Trust boundaries

| Context | Who | May do | Never |
|---|---|---|---|
| Release build | players | play | contain Studio SDK, adapters or fixture code |
| Ordinary play session (Studio, `input` ceiling) | QA agent, human | legal input, read, capture | inject state; results count as earned play |
| Accelerated play (Studio, `control` ceiling) | QA agent | the above + time control | change rules; drop ticks silently |
| Fixture session (`fixture` ceiling) | QA agent | privileged state injection | have its results counted as earned; run on a player save |
| Authoring (`authoring` ceiling) | developer agent | dry-run, plan, apply, revert data changes in a worktree | write outside the declared game paths; bypass revision checks |
| Release operations (`release` ceiling) | release manager, with explicit authorization | build, verify, deploy | run without the gate passing; spend; register on HeyDive |

## 9. Non-goals

No ECS, no engine wrapper, no shared gameplay classes; no `Engine.time_scale` acceleration; no
single presentation policy imposed on all games; no autoload or out-of-tree include required in
any game; no replacement of `deploy-web.sh` or the per-game wrappers; no public control server;
no generic "legal move" enumerator; no pixel-driven input at accelerated speed for human-timed
mechanics; no automatic approval of replacing established art; no Studio public release, HeyDive
registration or external spending by default.

## 10. Earliest vertical slice and acceptance metrics

The first end-to-end slice (Step 07) proves the architecture on the reference game before any
real game is touched:

```
gstudio session start reference --mode headless --speed 20     -> ready, sdk/adapter versions
gstudio time advance 600 --session s1                           -> tick 600, dropped 0, effective speed
gstudio input send move --at-tick 610 --x 1 --y 0 --session s1
gstudio state get --select player --session s1                  -> position, cooldowns, hash
gstudio session start reference --mode rendered ; capture frames --count 10   -> 10 consecutive frame IDs, PNG hashes
gstudio session stop --session s1                               -> no orphan process
```

| Metric (vertical slice) | Target |
|---|---|
| Ticks executed vs requested at 1x/10x/20x in exact mode | equal; dropped = 0 |
| Effective speed at 20x on this host, reference game | ≥ 20x measured, or reported shortfall |
| Command round trip (gateway ↔ SDK, loopback) | p95 ≤ 20 ms (measured, not assumed) |
| Consecutive captured frames | 10 of 10 with consecutive frame IDs |
| Orphan processes after stop / after kill -9 of the gateway | 0 |
| Writes outside the session run dir and private data home | 0 |

## 11. Spikes run for this step (throwaway; evidence kept)

| ID | Question | Result | Evidence |
|---|---|---|---|
| S1a | Can a script outside the project be the main loop of an unmodified game, and load other scripts by absolute path? | Yes (`godot --headless --path quadrillion-corn --script /abs/runner.gd`; helper loaded by absolute path) | `~/Workspace/gamo-studio-artifacts/step01/spike01/runner.gd`, `SHA256SUMS` |
| S1b | Does the game's main scene and its autoloads come up under that runner? | Yes: `Audio` autoload present, `Main` instantiated, Corn's `sim.tick` advancing | `runner2.gd` output (in this file's history) |
| S1c | Can the runner take over the clock? | Yes: `main.set_process(false)` then 600 × `sim.step()` = ticks 5 → 605 in 10.7 ms headless, 11.5 ms rendered (≈ 55,000 ticks/s, i.e. ~90 times the 600 ticks/s that 20x needs, for this early-game state) | same |
| S1d | Real rendered capture without modifying the game? | Yes under Xvfb + llvmpipe (`gl_compatibility`): 3 consecutive frames after `frame_post_draw` saved as PNG with `Engine.get_frames_drawn()` IDs 29–31; headless reports no frames | `frame_29.png`…`frame_31.png` |
| S1e | TCP loopback from the game to a Node server? | Yes: `StreamPeerTCP` polled in `_process`, request and reply | `server.mjs`, `runner.gd` |

Open questions carried to the Step 02 spikes: Web QA build via shadow project and `override.cfg`
main-loop override; exact-mode scheduler under a slow renderer (debt behaviour); determinism of
Godot physics on the reference project; cost of the shadow copy for the largest games; whether
any game reads the main loop type or `current_scene` in a way the runner breaks.

## 12. One command, end to end (sequence)

```
agent/CLI            gateway (in-process or daemon)        session runtime (godot + SDK runner)   adapter
   │ time.advance {session:s1, ticks:600}                                                         
   │──────────────────►│ validate schema, permission (control ≤ ceiling), session state           
   │                   │ req {id:42, cmd:"time.advance", args:{ticks:"600"}} ── TCP loopback ──►│   
   │                   │                                     │ scheduler: step(1) × 600           │
   │                   │                                     │   apply inputs at (tick,seq) ─────►│ step(1)
   │                   │                                     │   drain events (tick-stamped) ◄────│
   │                   │◄── evt {seq, tick, type, data} … ───│                                    
   │                   │◄── res {id:42, ok, result:{tick:"600", executed:600, dropped:0, wall_ms}}
   │◄──────────────────│ envelope {ok, command, request_id, session, tick, result, artifacts:[], timing}
   │ exit 0, JSON on stdout                                                                      
```

## 13. Unresolved choices (decided in Step 02 or later, with the mitigation until then)

| # | Question | Options | Default until decided | Decided in |
|---|---|---|---|---|
| Q1 | Web QA build: can `override.cfg` (or a project-setting override) make the SDK runner the main loop of an exported shadow project? | override.cfg; edit the shadow's `project.godot`; second pack loaded at start | edit the shadow's `project.godot` (always possible: it is a disposable copy) | 02 spike |
| Q2 | Quantum for Momonium (integer-ms event scheduler) and Popcorn (integer ms, 50 ms flow step) | 1 ms, 16 ms, 50 ms | 50 ms for Popcorn (its flow step); Momonium measured at adoption | 08 (contract), 30 (values) |
| Q3 | Exact-mode per-frame budget under a slow renderer (llvmpipe frame p95 45–140 ms) | fixed tick budget; time slice; adaptive | time slice 8 ms per frame, debt carried | 02 spike, 09 |
| Q4 | Minimum presentation binding each pilot needs for evidence runs | bind all view `_process` to game time; capture only in step/1x | capture in step/1x; no view rebinding | 10 |
| Q5 | Godot `PhysicsServer2D` determinism at a fixed manual step | manual stepping via `PhysicsServer2D.set_active` + `step`; engine-driven fixed `physics_ticks_per_second` | treated as `tolerance` until measured | 02 spike, 09 |
| Q6 | Shadow copy cost for large games (popcorn 380 MB, windup 296 MB incl. evidence) | copy only export-included files; rsync with hard-link-free copy; cache by source hash | copy export-included files, cache by source hash | 02 spike, 07 |
| Q7 | Does any game depend on being the main scene or on the default `SceneTree` main loop? | audit per game at adoption | conformance test per adapter | 07, 27–30 |
| Q8 | Daemon vs in-process for multi-command agent workflows | always daemon; in-process + batch scripts | both: in-process for one-shot and batch, daemon for live sessions | 05 |

Risk mitigations for these questions are tracked in `RISKS.md` (R-01…R-05, R-10, R-15, R-34).
