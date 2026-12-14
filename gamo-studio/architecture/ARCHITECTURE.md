# GAMO Studio — Master Architecture (Step 01, issue #197)

Status: **draft for the Step 02 design-freeze review; revised after the Step 01 review (`REVIEW_STEP01.md`).** Decisions are recorded as ADRs in
`adr/`; each is reversible until Step 02 freezes it. Derived from `AUDIT.md` (findings F1–F14),
`LESSONS.md`, `RISKS.md` and the spikes in §11. Requirement-to-component-to-test mapping:
`TRACEABILITY.md`.

## 1. What Studio is, in one paragraph

Studio is a **Node.js toolchain plus a small GDScript SDK** that attaches to a Godot game from the
outside. Every capability is a typed command in one registry. A gateway dispatches commands to
feature modules and to live game sessions. A game session is a real Godot process (native,
headless or rendered) or a real browser page (Web) running a **session copy** of the game's
source, started by Studio with a private data home and driven by a Studio-owned integer-tick
clock **through the game's own per-tick and per-frame code**, reached by a thin per-game adapter.
The CLI, the local Web Editor and the MCP server are three front ends on the same gateway. Games
never import Studio and keep building, testing and deploying exactly as today. A game may need a
small, behaviour-preserving **seam** in its own source where its frame loop fuses the clock with
its rules (Corn's `Main._process`); such a seam is an ordinary game change, owned and tested by
the game, and it is the only kind of game change adoption makes.

## 2. Principles (each traced to evidence)

| # | Principle | Because |
|---|---|---|
| P1 | **Attach from outside; never require a game to import Studio.** Seams in a game's own source are allowed, behaviour-preserving and game-owned | Games forbid autoloads / `../` / other names by test (F11); CI checks out one game folder (F11); spike S1 shows an external runner works |
| P1b | **Drive the game through its own per-tick and per-frame code, never around it.** A rule that lives in the frame loop (input gating under a modal, pause on portrait, event dispatch) must run under Studio exactly as in play | Review R-1; spike S2b's bypass froze Corn's HUD at "0/100" after 2,533 ticks (`SPIKES.md`) |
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
    registry/    command definitions, JSON Schema validation, capability model (coverage and
                 import-graph checks live in tests/)
    workspace/   project discovery (manifests), toolchain doctor, run directories, isolation, limits
    runtime/     session launchers: native (godot --script), rendered (xvfb), web (Playwright); supervision
    protocol/    Studio <-> SDK wire protocol (JSON lines over TCP; JS bridge on Web); versions
    features/
      time/        clock commands (inspect/set/pause/resume/step/advance) -> SDK
      simulation/  headless batch runs: N ticks / until a predicate at max speed, many seeds,
                   aggregate results (the engine of timelab, balance and gameplay QA); the
                   stepping itself is the SDK scheduler + adapter, never a re-implementation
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
  sdk/godot/studio/          GDScript SDK, versioned: runner, protocol client, clock & scheduler
                             ("simulation" in #197's package list: the only code that advances game
                             time under Studio), input queue, capture, snapshot hooks, adapter interface
  adapters/<game>/           per-game adapter (GDScript) + studio.json capability manifest
  reference/sandbox/         reference game (project.godot at depth 3) — Step 07
  tests/                     Studio's own tests (node:test, GDScript tests, browser tests)
  architecture/              this document, ADRs, audit, baselines, roadmap
  tools/audit/               Step 00 measurement tools
```

### 3.1 Dependency DAG (no cycles)

```
core  <-  registry  <-  protocol
  ^          ^            ^
  |          |            |
workspace <- runtime -----+            (runtime: launchers + SDK link; imports protocol, workspace)
  ^          ^
  |          |
features/*  (import core, registry, workspace only; reach a session ONLY through the SessionPort
  ^          interface passed in their handler context; never import runtime or gateway)
  |
gateway  (composition root: imports features, runtime, protocol; implements SessionPort)
  ^
cli, mcp, editor-server  (import gateway only; editor-server serves the static editor app)
```

Feature-to-feature use is by **command**, not by import: a feature that needs another feature
invokes it through the dispatcher in its context (e.g. `timelab` runs `scenario.run` and
`replay.compare` as commands). Allowed static imports between features are listed explicitly:

| Feature | May import | Uses (by command) |
|---|---|---|
| time, state, events, snapshot, evidence, assets, content | core, registry, workspace | — |
| replay | + `snapshot` schema module | `snapshot.*`, `state.hash` |
| simulation | core, registry, workspace | `time.*`, `state.*`, `snapshot.*` |
| animation | + `assets` schema module | `evidence.capture` |
| scenario | core, registry, workspace | `time.*`, `input.*`, `state.*`, `snapshot.*`, `evidence.*` |
| timelab | core, registry, workspace | `simulation.*`, `scenario.*`, `replay.*`, `state.*` |
| agents | core, registry, workspace | any command, under its role's permission ceiling |
| qa | core, registry, workspace | `scenario.*`, `timelab.*`, `evidence.*`, `replay.*`, `agents.*` |
| release | core, registry, workspace | `qa.*`, `evidence.*` |

"Schema module" = the JSON schema and pure helpers of a feature, no handlers. The web editor
is two parts: `editor/app` (static client: no Node imports) and `editor/server` (an HTTP/WS
transport over the gateway, same layer as `cli` and `mcp`). An import-graph test (Step 04)
fails on any edge not allowed above; it is the proof of "no cycle", the diagram is not.

- The GDScript SDK imports nothing from any game; adapters import the SDK and call into the game
  they adapt; no game imports either.

### 3.2 Ownership of data

| Data | Authoritative owner | Studio's role |
|---|---|---|
| Game rules, balance tables, assets, saves format | The game's own source (`<game>/…`) | Reads; authoring writes go through transactional plans in a worktree (ADR-0009) |
| Live game state | The running game process | Reads a **projection** declared by the adapter; never a shadow model (#207) |
| Player saves and settings | The game, in its `user://` | Never touched; Studio sessions get a private data home |
| Session's initial data home | Studio (empty by default, or a declared fixture save/settings set copied in) | Its hash is in the run manifest and the replay header: settings such as locale or UI scale change layout, hence gesture positions |
| Game settings during a session | The game (language, volume, UI scale…) | Changed only through game commands (action level), recorded as replay inputs; never by editing a settings file |
| Studio's own configuration | `$GAMO_STUDIO_HOME/config.json` (default home `$XDG_STATE_HOME/gamo-studio`, overridable by `GAMO_STUDIO_HOME`; on this host set it on `~/Workspace`, the large disk) and the pinned `gamo-studio/toolchain.json` | `doctor` reports both |
| QA snapshots/checkpoints | Studio (artifact store) | Created by adapter hooks; separate from player saves (F8) |
| Command definitions, schemas | `gamo-studio/src/registry` | Single source for CLI/Editor/MCP and generated docs |
| Capability manifests | `gamo-studio/adapters/<game>/studio.json` | Declares what the adapter supports, with levels |
| Evidence and run artifacts | Artifact store outside the repo (`$GAMO_STUDIO_HOME/runs/<run-id>/`) | Content-addressed (SHA-256), retained by policy; small reviewed evidence may be committed |
| Decisions | `architecture/adr/` (Studio), root `server/` Decisions API (games, unchanged) | — |

## 4. Runtime model

Normative detail: `ADAPTER_CONTRACT.md` (lifecycle, rule inventory, T-LOOP-EQUIV v2, drift,
project manifest, build identity). Where this section and that file differ, the file wins.

### 4.1 Session

A **session** = one game process or page, one private data home, one adapter, one clock, one
event log, one permission set. Session lifecycle: `requested → starting → handshake → ready →
(running | paused | stepping) → stopping → stopped | crashed`. A session has a run ID
(`run-<utc>-<random>`), a session token, and a run directory holding logs, artifacts and the
command log (which is also the replay input).

### 4.2 How a game is attached (ADR-0002)

- **Session copy.** Every session runs a disposable copy of the game's export-included files plus
  its import cache (measured: 0.1–0.44 s, 0.7–174 MB per game, `SPIKES.md` S2a). The game folder
  is therefore read-only to Studio; Godot's `.godot/` writes land in the copy; provenance is
  exact: the run records the game's git commit and dirty flag **and a source-tree hash** (SHA-256
  over the sorted list of `path` + SHA-256 of every copied file, excluding `.godot/`). A Web QA
  build additionally records its exported pack's SHA-256.
- **Native (headless or rendered):** `godot --path <session copy> --script <studio>/sdk/godot/studio/runner.gd`
  with `XDG_*` redirected and `GAMO_STUDIO_*` environment (port, token, adapter path). The runner
  is the `MainLoop` (a `SceneTree` subclass outside the project). It loads the adapter by absolute
  path, instantiates the game's main scene as `current_scene`, and lets the adapter attach.
  Spike S1: scripts outside `res://` load; the game's autoloads still load (Corn's `Audio`); the
  main scene instantiates; TCP loopback works; rendered frames can be captured after
  `frame_post_draw` under Xvfb.
- **Scene changes.** A game may replace its own scene (Momonium reloads it,
  `momonium/src/app/main.gd:1173,1203,1208,1241`). The new scene brings back the game's own
  driver; spike S1f measured its clock advancing 139 ms of game time in 20 frames outside
  Studio's control. The runner therefore listens to `SceneTree.scene_changed` and re-attaches the
  adapter before the next frame; with that, the same spike showed the driver disabled again. Time
  commands are refused (`E_SESSION`, state `reattaching`) while no adapter is attached.
- **Web:** a **QA build** exported from the session copy with the SDK and adapter added under
  `res://studio/` and `run/main_loop_type="StudioRunner"` written into the copy's
  `project.godot` (spike S2a: `override.cfg` is not honoured by exports; the edited copy is).
  Served from a private loopback port, opened by Playwright in a fresh context. Commands travel by
  CDP `page.evaluate` into a `JavaScriptBridge` callback. The QA build is **not** the shipped
  build — it is the shipped project plus the runner; claims about the shipped build come from the
  release gate (Step 26), which runs the game's own build untouched.

### 4.3 Adapter contract (per game, thin)

An adapter is a GDScript class implementing a small interface; every method is optional and its
absence is declared in the manifest:

| Method | Purpose | Rule | Corn, after its seam |
|---|---|---|---|
| `attach(game_root, ctx)` | find the game's objects; switch the game's own driver off | called again after every `scene_changed` | `main.set_process(false)` |
| `quantum()` | the game's base time unit | the game's own unit, never larger (ADR-0005) | 1 tick = 1/30 s |
| `step(n)` | advance exactly `n` quanta | **must run the game's own per-tick code path**, the same one its frame loop runs per tick: input sampling and gating, the rule step, the game's own event dispatch | `main.run_ticks(n)` — the body of today's tick loop plus `_dispatch`, extracted by a behaviour-preserving seam |
| `present(dt, alpha)` | run the game's own per-frame code after a batch | the same per-frame path as in play, with `dt` from the presentation clock | `main.present(dt, alpha)` — today's post-loop body (view, HUD, autosave timer, polls) |
| `commands()` | game commands (action level), with schemas and side-effect class | an action command calls the function the player's UI handler calls, not the rule object behind it | `buy`, `tool.equip`, … via `Main._on_*` |
| `project(selector)` | state projection | read-only; stable IDs; declared fields | `Sim` ledger, player, robots |
| `snapshot()` / `restore(s)` | exact in-memory capture | everything needed for exact continuation | beyond the lossy save |
| `observe_events()` | events with their ticks | **taps** the game's event stream; never consumes a queue the game needs | a listener on `_dispatch`, not a second `drain_events()` |
| `determinism()` | declared profile per subsystem | exact / tolerance / unsupported | — |

**Bypass is a defect, and a test must be able to see it.** Comparing Studio-driven runs only
with each other cannot detect an adapter that skips the game's frame-loop rules (they would all
agree). The conformance suite therefore includes **T-LOOP-EQUIV**: a run under the game's *own*
driver (`realtime` mode) records the tick at which each input was applied; the same inputs
replayed at those ticks in `exact` mode at 1x, 10x and 20x must give the same state hash at the
same ticks. A seeded bypass adapter (one that calls the rule object directly) must make the test
fail — that is its negative control.

The conformance suite also checks what spike S1 did not prove (review m15): that the game's
autoloads come before its main scene in the tree exactly as in a normal launch, and that an
adapter outside `res://` can reach the game's `class_name` globals it uses.

The adapter is version-pinned to the game commit it was verified on; the conformance suite runs
on every adoption, on every SDK change, and on every change to an adopted game (Studio CI path
filter, ADR-0010).

### 4.4 Wire protocol (ADR-0003)

Gateway ↔ SDK: newline-delimited JSON over a TCP loopback connection that the **game opens** to
the gateway's per-session port, authenticated by the session token in the first message.
Messages: `hello {sdk_version, adapter, capabilities}` → `welcome {protocol, session}`; then
`req {id, cmd, args}` / `res {id, ok, result|error}` / `evt {seq, tick, type, data}`. Binary
payloads (frames): natively the SDK writes them into the session's run directory and sends path +
SHA-256; on the Web, wasm cannot write host files, so the SDK returns them in base64 chunks
(bounded size per message) and the gateway writes and hashes them. Either way the frame is read
**inside the engine** after `frame_post_draw` with its frame ID and tick — never a CDP page
screenshot taken at an unrelated moment (history H-007). On the Web the messages travel through
`page.evaluate` and a JS queue (spike S2a: 35–54 ms per round trip).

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
- Integers that can exceed 2^53 travel as decimal strings in fields typed `int64` (ticks are int64
  by contract; Corn already keeps ledger values beyond 2^53 in its own number type,
  `quadrillion-corn/scripts/Num.gd:3-9`); schemas mark them; the CLI prints them unchanged.
- Units are explicit in field names or schema (`_ms`, `_ticks`, `_px`); non-finite numbers are
  rejected.
- Discovery: `registry.list`, `registry.describe <id>` (schemas, examples), `capabilities`
  (Studio + per-game manifest merged), `doctor`. Docs are generated from the registry.
- Coverage: a test fails if any Studio action in any front end is not a registry command.

## 6. Time model (ADR-0005)

Normative detail: `CLOCK_CONTRACT.md` (attach point, holds, anchor and debt, batches and barriers,
engine-fixed-step, presentation mechanisms, I/O cadence, environment inputs). Where this section
and that file differ, the file wins.

### 6.1 Domains

| Domain | Unit | Moves when | Used for |
|---|---|---|---|
| **Game** | integer tick (`int64`), fixed quantum per game | only when the scheduler steps the adapter | rules, physics, AI, cooldowns, timers, production, events, autosave cadence *if the game ties it to play time*, replay |
| **Presentation** | seconds (float), derived | after each batch: either from game time (`ticks × quantum`, bound) or from wall time (free), per consumer as the adapter declares | animation, FX, camera, interpolation, UI motion, audio playback |
| **Wall / operational** | monotonic µs | always | timeouts, watchdogs, I/O, confirm guards, notice reading time, storage settling, metrics |

`Engine.time_scale` must be 1.0 in every Studio session (asserted). Studio never alters system time.

### 6.2 Quantum, speeds and modes

- **Quantum = the game's own base time unit, never larger**: Corn 1 tick (1/30 s); Popcorn and
  Momonium 1 ms (their clocks are integer milliseconds; Popcorn's 50 ms is only the factory's
  internal flow step); Windup and Motorio one fixed `dt` (proposed 1/60 s, their engine default
  and their tests' most common step). An adapter may execute `k` quanta in one call (`advance(k)`)
  **only** where the game itself proves chunk invariance by test (Momonium: 16/17/1000/95000 ms;
  Popcorn: 3/16/17/50/1000 ms) and the manifest names that test; otherwise it steps one quantum
  at a time. Batching is an optimisation with evidence, never a change of quantum.
- Speed is a rational `num/den` (exact), from the capability set the adapter declares:
  `0` (pause), `1/4`, `1/2`, `1`, `2`, `5`, `10`, `20`, `max`.
- **realtime** — the game's own driver runs (production behaviour, including Corn's
  cap-and-drop). Studio observes, and records the tick at which each input was applied, so a
  realtime run can be replayed in exact mode (T-LOOP-EQUIV). Used for 1x regression, human-feel
  checks and loop-equivalence.
- **exact** — Studio's scheduler drives through the adapter: target ticks since the anchor =
  `floor(wall_elapsed_µs × rate × num / (den × 10^6))`, where `rate` = quanta per second =
  1/quantum (Corn 30; a 1 ms game 1000; a 1/60 s game 60); each frame it runs `min(due, budget)`
  ticks (`budget` bounded by a per-frame time slice), then `present` once. The rest is **debt**:
  carried, never discarded, always reported. If debt exceeds a bound, the policy is either
  `degrade` (keep running at the achievable rate; effective speed and debt in every response) or
  `fail` (`E_CLOCK_OVERRUN`). Debt is not loss: every due tick still runs, later; the game-time
  result of a run does not depend on it — only the wall time it takes (spike S2b: forced
  overload gave 9.6x effective with 3,110 ticks of debt and 0 dropped).
- **step** — ticks only on `time.step n` / `time.advance until …`.
- **max** — as fast as possible (headless), stopping at a target tick or predicate with a wall
  deadline.
- **engine fixed step** (`godot --fixed-fps N`) — every frame is exactly `1/N` s for `_process`
  and `_physics_process`, decoupled from the wall clock (spike S2c). A candidate exact mode for
  games whose rules run on `delta` (Motorio, Windup, the incremental POCs) without adapter
  stepping; it does not change `Time.get_ticks_*`, so games that read the wall clock for game
  time (Corn's accumulator, Gunslinger) cannot use it. Used only where an adapter declares it
  and T-LOOP-EQUIV passes.
- Reported always: `tick`, requested speed, effective speed over a window, debt, ticks executed,
  ticks dropped (must be 0 outside realtime), frames rendered, wall elapsed.

**Presentation at speed is in scope, not descoped.** The owner requires all game-time-dependent
systems to be correct at 10x and 20x. For presentation that means: its *logical* state —
animation phase, FX lifetime, camera target, scheduled audio events — at a given tick equals its
state at that tick in a 1x run (T-PRES-PHASE, Step 10). What cannot be equal is how often frames
are *drawn*: at 20x a 60 fps display samples every 10th tick at best (spike S2b sampled every
~80th while writing PNGs). Visual *motion quality* evidence is therefore taken at 1x or in step
mode with consecutive frame IDs; phase correctness at speed is proven from state, not pixels.
Corn's presentation today reads engine `delta` and wall msec (Step 00 audit §3.3), so Corn needs
its presentation bound to game time before it can claim this (Steps 10, 28).

### 6.3 Inputs and events at the API level

- **Two input levels, recorded as such.** *Action* commands call the function the player's UI
  handler calls (Corn `Main._on_buy`), never the rule object behind it, so the game's own checks
  run. *Gesture* commands inject `InputEvent`s (key, mouse, touch with press/release/cancel)
  through `Input.parse_input_event` at a tick, exercising the UI itself. A replay records which
  level each input used.
- Every input has `at_tick` (default: next tick) and a session-wide `seq`; inputs are applied
  before the step of their tick, in `(at_tick, seq)` order; inputs addressed to a past tick are
  refused (`E_TICK_PAST`).
- Held inputs are explicit press/release pairs with ticks.
- **Wall-domain UI guards are not game rules.** A confirmation guard measured in wall ms (Corn's
  450 ms reset guard) protects a human from a double tap; it is not part of the simulation. Under
  acceleration a gesture-level replay through such a flow is only valid at 1x (its wall timing is
  part of what is being tested); action-level commands do not pass through it by definition, and
  the command's side-effect class (`destructive` for reset) is what guards it in Studio.
  Classifying each time consumer as rule, presentation or wall guard is the clock-domain
  inventory each adapter carries (Step 08).
- Events carry the tick at which they occurred and a seq; the adapter taps them (never drains a
  queue the game reads).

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
| Development | developer agent, owner | edit Studio and game source in a worktree; run tests; commit by root rules | push unverified work; edit another session's worktree; bypass review |
| Release build | players | play | contain Studio SDK, adapters or runner (Studio adds none) |
| Ordinary play session (`input` ceiling) | QA agent, human | legal input (action or gesture), read, capture | inject state; count anything but legal input as earned play |
| Accelerated play (`control` ceiling) | QA agent | the above + time control | change rules; drop ticks silently |
| Fixture session (`fixture` ceiling) | QA agent | privileged state injection | have its results counted as earned; run on a player save |
| Authoring (`authoring` ceiling) | developer agent | dry-run, plan, apply, revert data changes in a worktree | write outside the declared game paths; bypass revision checks |
| Release operations (`release` ceiling) | release manager | build, verify, and deploy **only with an authorization record the owner created for that release** | run without the gate passing; spend; register on HeyDive |

How ceilings are enforced, and what that is worth: a session's ceiling is fixed when it is
created; `fixture`, `destructive`, `authoring` and `release` must be requested explicitly
(`--allow <class>`) and are recorded in the run manifest; `release` additionally needs an
authorization record (`$GAMO_STUDIO_HOME/authorizations/<release-id>.json`) that names the game,
version and commit and is created by the owner's own command. On a single-user machine any local
process with the user's rights can forge or bypass these, so they **prevent mistakes and make
every privileged action visible in the record; they are not a defence against a malicious local
agent.** The defence against that is the separate-context review and the owner.

Existing game debug surfaces in release builds — Corn's `?qa=fixture` bridge, Motorio's debug
keys including `Engine.time_scale` — are the games' own, already shipped, and out of Studio's
control. Studio adds none, reports them in each game's adoption record, and its release gate
checks packs for Studio paths only.

## 9. Non-goals

No ECS, no engine wrapper, no shared gameplay classes; no `Engine.time_scale` acceleration; no
single presentation policy imposed on all games; no autoload or out-of-tree include required in
any game; no replacement of `deploy-web.sh` or the per-game wrappers; no public control server;
no generic "legal move" enumerator; no pixel-driven input at accelerated speed for human-timed
mechanics; no automatic approval of replacing established art; no Studio public release, HeyDive
registration or external spending by default.

## 10. Earliest vertical slice and acceptance metrics

Which step builds and gates each metric below is fixed in ROADMAP §2 (Step 02 freeze): Step 07
must meet its exit criteria there; the hard 20x target is hardened in Step 09, native-vs-Web hash
equality is Step 19.

The first end-to-end slice (Step 07) proves the architecture on the reference game before any
real game is touched — on **both** runtimes, native and Web, since the Web path differs in
transport, capture and persistence:

```
gstudio session start reference --mode headless --speed 20     -> ready, sdk/adapter versions
gstudio time advance 600 --session s1                           -> tick 600, dropped 0, effective speed
gstudio input send move --at-tick 610 --x 1 --y 0 --session s1
gstudio state get --select player --session s1                  -> position, cooldowns, hash
gstudio session start reference --mode rendered ; capture frames --count 10   -> 10 consecutive frame IDs, PNG hashes
gstudio session stop --session s1                               -> no orphan process
gstudio session start reference --runtime web --speed 20        -> QA build from the session copy, same commands,
                                                                   same state hash at the same ticks as native (or
                                                                   a measured, declared tolerance)
```

Session ids above are returned by `session start` (`s1`, `s2` are placeholders); every later command
names one.

| Metric (vertical slice) | Target |
|---|---|
| Ticks executed vs requested at 1x/10x/20x in exact mode | equal; dropped = 0 |
| Effective speed at 20x on this host, reference game | **≥ 20x, hard**: the reference game is Studio's own and small; missing it fails the slice |
| Command round trip (gateway ↔ SDK, loopback) | p95 ≤ 20 ms (measured, not assumed) |
| Consecutive captured frames | 10 of 10 with consecutive frame IDs |
| Orphan processes after stop / after kill -9 of the gateway | 0 |
| Writes outside the session run dir and private data home (real user dirs checked, game folder untouched) | 0 |
| Same inputs at the same ticks, native vs Web | equal state hash, or a declared tolerance with the measured difference |
| T-LOOP-EQUIV on the reference game, incl. its seeded-bypass control | passes; control fails |
| Negative controls of the slice | a seeded skipped tick fails T-CLK-NODROP; a seeded frame gap fails the consecutive-frame check; a seeded orphan process fails the orphan check; a write planted in the real user dir fails the isolation check |

## 11. Spikes (throwaway; outputs kept)

Details, tables and artifact hashes: `SPIKES.md`. Outputs were re-run and saved as text after the
Step 01 review found the first ones unrecorded (`step01/spike01/S1*_output.txt`,
`step02/*/S*_output.txt`).

| ID | Question | Result |
|---|---|---|
| S1a | Runner script outside the project as the main loop; outside scripts by absolute path; TCP loopback | yes |
| S1b | Game's autoloads and main scene come up under the runner | yes (Corn: `Audio` autoload, `Main`) |
| S1c | Runner can take the clock | yes: `set_process(false)` + 600 × `sim.step()` in 10.3–11.5 ms — **but this bypasses Corn's frame-loop rules** (review R-1); the design now requires a seam (§4.3) |
| S1d | Rendered capture after `frame_post_draw` under Xvfb | yes; note the three S1 frames were drawn by Corn's **own** loop (the runner re-enabled it); Studio-driven capture is S2b |
| S1f | Game reloads its scene (Momonium) | the reloaded scene's own driver runs unless the runner re-attaches on `scene_changed`; with re-attach it stays stopped |
| S2a | Web QA build from a session copy | works with the copy's `project.godot` edited; `override.cfg` ignored by exports |
| S2b | Exact scheduler under llvmpipe; Studio-driven capture | 1x/10x/20x met exactly; forced overload → 9.6–9.8x effective, debt carried, 0 dropped; 10 consecutive Studio-driven frames at 20x (frame IDs 612–621) — whose HUD still reads "0/100" after 2,533 ticks because the bypassing runner never ran Corn's per-frame HUD path: a visible demonstration of R-1 |
| S2c | Godot physics at a fixed step | deterministic across 5 runs with different frame pacing; `--fixed-fps` runs it decoupled from wall time |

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
| Q1 | Web QA build: how does the runner become the main loop of an export? | override.cfg; edit the copy's `project.godot`; second pack | **decided by spike S2a**: edit the session copy's `project.godot`; `override.cfg` is ignored by exports | 02 (done) |
| Q2 | Quantum for Momonium and Popcorn | 1 ms, 16 ms, 50 ms | **decided**: 1 ms, the games' own unit; batching `advance(k)` allowed only with the games' chunk-invariance tests named in the manifest (§6.2) | 08 |
| Q3 | Exact-mode per-frame budget under a slow renderer (llvmpipe frame p95 45–140 ms) | fixed tick budget; time slice; adaptive | time slice 8 ms per frame, debt carried | 02 spike, 09 |
| Q4 | Minimum presentation binding each pilot needs for evidence runs | bind all view `_process` to game time; capture only in step/1x | capture in step/1x; no view rebinding | 10 |
| Q5 | Godot `PhysicsServer2D` determinism at a fixed step | engine-paced; `--fixed-fps` | spike S2c: deterministic on this platform at a fixed step under both; `exact` on native, `tolerance` on wasm until Step 19 measures it | 09, 19 |
| Q6 | Session copy cost | — | **measured** (S2a): 0.10–0.44 s and 0.7–174 MB per game when only export-included files and the import cache are copied; no caching needed | 02 (done) |
| Q7 | Does any game depend on being the main scene or on the default `SceneTree` main loop? | audit per game at adoption | conformance test per adapter | 07, 27–30 |
| Q8 | Daemon vs in-process for multi-command agent workflows | always daemon; in-process + batch scripts | both: in-process for one-shot and batch, daemon for live sessions | 05 |

Risk mitigations for these questions are tracked in `RISKS.md` (R-01…R-05, R-10, R-15, R-34).

## 14. Version negotiation

On connect the SDK sends `hello {protocol: "1.x", sdk: semver, adapter: {id, version, game_commit}}`.
The gateway answers `welcome` if the protocol major matches and the adapter's declared SDK range
contains the SDK version; otherwise it closes the session with `E_VERSION` and both versions in
the details. Clients may send `registry_version` with any command; a major mismatch is
`E_VERSION`. Every run manifest records CLI, registry, protocol, SDK and adapter versions, the
game commit, dirty flag and source-tree hash. `doctor` reports, per adopted game, whether the
adapter's pinned game commit still equals the game's current commit (drift = warning; the
conformance suite must be re-run).

## 15. Migration strategy

Four different things migrate; each has an owner and a rule.

1. **Adopting a game (game → Studio).** Per game, in its own pilot/adoption step: (a) pin a
   baseline (BASELINES-style headless, export and browser gate, isolated); (b) write the adapter
   and manifest outside the game; (c) if the game's frame loop fuses clock and rules, add the seam
   in the game's own source as a behaviour-preserving change, verified by the game's own suites
   and browser gate before and after, plus the exported pack compared with the rule of
   BASELINES §3b (a seam changes the pack; the check is "same behaviour", not "same bytes");
   (d) conformance suite incl. T-LOOP-EQUIV; (e) record what is unsupported. Rollback: delete the
   adapter (the game does not depend on it) and revert the seam commit; the game's release path
   never involved Studio.
2. **Player saves.** Unchanged ownership: each game keeps its own schema and migrations. Studio
   only loads old saves in isolated session copies to prove compatibility (T-SAVE-OLD-<game>); it
   never writes a player save.
3. **Studio's own data.** Snapshots, replays, run manifests, the registry and capability
   manifests carry a schema version. Readers accept the current major and the previous one;
   older majors are refused with `E_VERSION` and a pointer to an explicit `gstudio migrate …`
   command that writes a new file next to the old one (never in place). Replays across a change
   of quantum or adapter major are not migrated: they are re-recorded.
4. **SDK/protocol upgrades across adopted games.** Semver; an SDK major bump requires every
   adopted adapter to pass its conformance suite before the bump is committed; adapters move one
   game at a time, each in its own commit, so a failing game can stay on the previous SDK
   (adapters pin a range).

## 16. Process topology and trust (diagram)

```
 owner / agent ──► cli ─┐                         (all on 127.0.0.1 or a 0600 Unix socket)
 owner browser ─► editor/server (Host+Origin+token) ─┐
 MCP client ──stdio──► mcp ─┐                        │
                            ▼                        ▼
                    gateway (in-process, or daemon on $GAMO_STUDIO_HOME/run/gateway.sock 0600)
                      │  registry · permissions/ceilings · jobs · artifact store (write-once, sha256)
                      │
        ┌─────────────┴──────────────────────────────┐
        ▼                                            ▼
  launcher: session copy of <game> + private XDG     launcher: session copy → QA export → private
  godot --path <copy> --script studio/runner.gd      loopback http server → Playwright (fresh context,
        │  TCP 127.0.0.1:<per-session port>, token   off-machine requests aborted)
        ▼                                                   │  CDP page.evaluate ↔ JavaScriptBridge
  [SceneTree = StudioRunner] ── adapter ── game scene        ▼
                                                     [StudioRunner in wasm] ── adapter ── game scene

 Trust: everything right of the gateway is untrusted output (game code, page): its replies are
 schema-validated and size-bounded; it receives no host paths except its own run directory (native)
 and no network beyond the loopback link.
```

Draft contracts for the freeze review (JSON Schema, 2020-12): `contracts/envelope.schema.json`,
`contracts/hello.schema.json`, `contracts/studio-manifest.schema.json`,
`contracts/replay-header.schema.json`. They become the registry's base schemas in Step 04.
