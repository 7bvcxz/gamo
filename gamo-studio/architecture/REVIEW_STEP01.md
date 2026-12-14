# GAMO Studio Step 01 — Review and resolution

- **Part A** — author's resolution of every finding.
- **Part B** — the reviewer's report, unedited (SHA-256 of the original `968311a96631554aff8fdec03d4104192c33ec1e501b688dd5de43229493a730`).

Reviewer: a separate agent context (same model family, launched and briefed by the author session
with the issue text, the owner's requirements and the artifacts). Verdict: "#197's Acceptance is not
met as submitted; met after the corrections; the chosen direction can stay". The corrections below
have **not** been checked by this reviewer again; the Step 02 challenge verifies them.

## Part A — Resolution

| Finding | Sev | Status | Where |
|---|---|---|---|
| R-1 adapter bypasses frame-loop rules; no test could see it | BLOCKER | fixed in design | ARCHITECTURE §1, P1b, §4.3 (adapter must run the game's own per-tick/per-frame code; events tapped not drained; T-LOOP-EQUIV against the game's own driver with a seeded-bypass control); ADR-0002, ADR-0005; RISKS R-35; spike S2b frames now documented as a demonstration of the defect |
| R-2 spike claims overstated / unrecorded | MAJOR | fixed | S1 re-run with outputs saved; S1c and S1d claims narrowed (SPIKES.md, ARCHITECTURE §11); Momonium reload now actually run (S1f) |
| R-3 Momonium reload re-enables the game's driver | MAJOR | fixed | spike S1f confirmed it and confirmed the fix; ARCHITECTURE §4.2 (re-attach on `scene_changed`, time refused while unattached); RISKS R-36; T-ADP-REATTACH |
| R-4 "unmodified game" vs required seams; pack test | MAJOR | fixed | ARCHITECTURE §1, P1, §15; ADR-0002 (seams are the only game change; same behaviour, not same bytes); ADR-0010 (pack check only where Studio changed nothing) |
| R-5 Web binding under-designed | MAJOR | fixed | in-engine capture on Web with base64 chunks (ARCHITECTURE §4.4, ADR-0003, ADR-0007); QA build ≠ shipped build stated (§4.2, RISKS R-37); Web added to the vertical slice (§10) |
| R-6 input levels, wall guards, realtime input | MAJOR | fixed | ARCHITECTURE §6.3; ADR-0013; realtime mode records applied ticks (§6.2) |
| R-7 presentation descoped | MAJOR | fixed | ARCHITECTURE §6.2 "Presentation at speed is in scope"; T-PRES-PHASE; RISKS R-38 |
| R-8 trust boundaries are labels | MAJOR | fixed (with the limit stated) | ARCHITECTURE §8: development row, explicit `--allow`, owner-created release authorization, honest statement that local controls prevent mistakes not malice; existing game debug surfaces named |
| R-9 provenance; in-place runs | MAJOR | fixed in design | session copy + source-tree hash (§4.2, ADR-0002); replay header schema; RISKS R-39; implemented in Step 03 |
| R-10 version negotiation partial; no re-test trigger | MAJOR | fixed in design | ARCHITECTURE §14; `E_VERSION` in ADR-0004 and the envelope schema; ADR-0010 Studio CI path filter + `doctor` pin drift; RISKS R-40 |
| R-11 DAG too coarse | MAJOR | fixed | ARCHITECTURE §3.1 import rules and feature table; T-ARCH-IMPORTS (Step 04) as the proof |
| R-12 migration strategy missing | MAJOR | fixed | ARCHITECTURE §15; ADR-0014 |
| R-13 Popcorn quantum 50 ms | MAJOR | fixed | quantum = the game's own unit (1 ms); batching only with named chunk-invariance tests (§6.2, ADR-0005) |
| R-14 risk register stale | MAJOR | fixed | RISKS R-15 rewritten; R-35…R-40 added |
| m1 ADR sections incomplete | MINOR | fixed | ADR-0007…0012 rewritten with Context/Options/Decision/Consequences/Reversibility |
| m2 int64 rationale | MINOR | fixed | ADR-0004 cites `Num.gd:3-9` |
| m3 `rate` undefined | MINOR | fixed | ARCHITECTURE §6.2, ADR-0005 |
| m4 "debt never dropped" vs degrade; NODROP can't fail | MINOR | fixed | ADR-0005 "never forgiven"; T-CLK-NODROP asserts consecutive executed tick IDs with a fault-injected control |
| m5 slice lacks negative controls; soft 20x; session ids | MINOR | fixed | ARCHITECTURE §10 |
| m6 physics limits; unverified `step` API | MINOR | fixed | ADR-0006 (conditions listed; `PhysicsServer2D.step()` removed); spike S2c |
| m7 settings/saves separation, Studio config | MINOR | fixed | ARCHITECTURE §3.2; ADR-0009 |
| m8 "simulation" package | MINOR | fixed | ARCHITECTURE §3 |
| m9 traceability gaps | MINOR | fixed | TRACEABILITY A-01, C-11…C-13, U-01, U-05, U-17 |
| m10 ADR-0010 mis-citation | MINOR | fixed | ADR-0010 |
| m11 TESTS.md / Progress labels | MINOR | fixed | TESTS.md (spikes are not checks), Progress.md |
| m12 two sources of game commands | MINOR | fixed | ADR-0004 (manifest is the single source; conformance check) |
| m13 Host header / WS origin | MINOR | fixed | ADR-0003, ADR-0008 |
| m14 shared-host false failures | MINOR | fixed | ADR-0008 (scope to the session game's folders; report others as suspect) |
| m15 autoload order; class_name access | MINOR | fixed in design | ARCHITECTURE §4.3 conformance checks |
| m16 Playwright-owned browser vs Editor preview | MINOR | fixed | ADR-0003 trade-off paragraph |
| m17 no topology/trust diagram, no draft schemas | MINOR | fixed | ARCHITECTURE §16; `contracts/*.schema.json` |

## Part B — The reviewer's report (unedited)

# Review of GAMO Studio Step 01 (#197): Master Architecture, Capability Model and ADRs

Commit under review: `687b3f39` on `studio-work`, worktree `/home/merti/Workspace/gamo-studio-wt`.
Date: 2026-12-14.

## 0. Reviewer statement

- **Who.** A separate agent context launched and briefed by the author session. It runs on the same model as the author (Claude Opus 5.5, going by the commit trailer). The brief gave me the requirements and the file paths, not the author's reasoning. This is a separate context. It is not an organisationally independent party.
- **What I read.**
  - `gh issue view 197` and `gh issue view 196`, both read-only.
  - `ARCHITECTURE.md`, `adr/README.md` and ADRs 0001–0012, `TRACEABILITY.md`, `Progress.md` and `TESTS.md`.
  - The evidence base: `AUDIT.md`, `CAPABILITY_MATRIX.md`, `LESSONS.md`, `RISKS.md`, `ROADMAP.md`, `BASELINES.md` §3b, and the `REVIEW_STEP00.md` header. I searched the `audit/*.md` appendices with grep but did not read them in full.
  - The game source needed to check claims: Corn, Momonium, Popcorn, Windup, Motorio and gunslinger, plus the CI workflows and the export presets.
  - The spike folder `~/Workspace/gamo-studio-artifacts/step01/spike01/`. I read all four scripts, checked `SHA256SUMS` (7/7 OK) and looked at `frame_30.png`.
- **What I ran.** Only read-only shell commands: `grep`, `sed`, `find`, `stat`, `du`, `git log/ls-files/show --stat`, `sha256sum -c`, `node --version`, `python3 --version` and two `python3 -c import` probes.
  - **One deviation from the brief:** I ran `godot --version` once, by mistake. It loads no project. Afterwards I checked the Godot data, config and cache dirs: no file changed in that window.
  - I ran no game, no test and no browser. I modified no file outside this scratch folder.
- **What I could not verify.**
  - The spike outputs. They were not retained (R-2).
  - Godot API facts the design relies on: whether autoloads load under `--script`, whether `override.cfg` can set the main loop in an export, and whether `PhysicsServer2D.step` is callable from GDScript in 4.7.
  - Any runtime behaviour of the proposed design.

## 1. Summary

| Severity | Count |
|---|---|
| BLOCKER | 1 |
| MAJOR | 13 |
| MINOR | 17 |

**Verdict on #197 Acceptance: not met as submitted.** It can be met after the corrections below. None of them requires abandoning the chosen direction (external runner for native, shadow QA build for Web, one registry). R-1, however, changes the adapter contract and adds a test class, and R-12 adds a missing section.

## 2. Clause-by-clause verdict (#197 prompt and Acceptance)

| # | Clause | Verdict | Where | Note / finding |
|---|---|---|---|---|
| 1 | Derive architecture from the audit, not an idealised ECS | MET | ARCH §2 (P1–P10 cite F-numbers), §9 | Exceptions: R-13 (quantum misread from the code); R-5(f) (the audit's "bridge-only" option was dropped) |
| 2a | Packages: core, runtime, registry/gateway, CLI, adapters | MET | ARCH §3, §4.3 | — |
| 2b | Package: **simulation** | NOT MET | — | No package, no mapping (m8) |
| 2c | Packages: evidence, QA, editor, MCP, release | MET | ARCH §3 `features/evidence`, `qa`, `release`; `editor/`, `mcp/` | — |
| 3 | Dependency DAG | PARTLY | ARCH §3.1 | Acyclic as drawn at package level. Feature-to-feature edges and port homes are unspecified; editor/gateway ownership is ambiguous (R-11) |
| 4 | Native / Web / headless bridges | PARTLY | ARCH §4.2, §4.4; ADR-0002, 0003 | Native and headless partly spiked; Web unproven and internally inconsistent (R-5) |
| 5 | Project manifest | PARTLY | ADR-0010; ARCH §3 `workspace/ … (manifests)` | Adapter capability fields are listed. No project-manifest schema: game root, preset, deploy command, user-dir name, worktree policy |
| 6 | Standalone export model | PARTLY | ADR-0010; TRACEABILITY U-15 | The pack-unchanged test contradicts the planned seams (R-4); the repeatability citation is wrong (m10) |
| 7 | Authoritative data ownership | MET | ARCH §3.2 | Settings are not treated as a replay input (m7) |
| 8 | Typed commands and state projections | Commands MET; projections PARTLY | ARCH §5, §7; ADR-0004, 0006 | Projections are an outline only: no typing contract and no schema source |
| 9 | Version negotiation | PARTLY | ARCH §4.4; ADR-0004, 0010 | No mismatch behaviour; `E_VERSION` is used but not listed; adapter↔game drift has no trigger (R-10) |
| 10 | Game-specific capabilities | MET | ARCH §4.3; ADR-0004 (`game.<id>.*`), ADR-0010 | Two sources for game commands (m12) |
| 11 | Unsupported behaviour | MET | P7; ADR-0004 `E_UNSUPPORTED`; ADR-0007 headless pixels; T-CAP-UNSUP | — |
| 12 | Per-game isolation | MET (storage) / PARTLY (source) | ADR-0008; P8 | No source provenance or checkout policy for sessions (R-9) |
| 13 | Settings/save separation | PARTLY | ARCH §3.2 single row | m7 |
| 14 | Security | PARTLY | ADR-0008; ARCH §4.4, §8 | Self-assigned ceilings and an undefined release token (R-8); allowlist vs `.godot` writes (R-9); m13, m14 |
| 15 | Migration strategy | **NOT MET** | — | `grep -i migrat` over ARCHITECTURE, ADRs and TRACEABILITY: 0 hits (R-12) |
| 16 | Compare addon/vendor generation vs direct shared code | MET | ADR-0002 options A–D | Missing the bridge-only/mixed option from AUDIT §9 Q2 (R-5f) |
| 17 | ≥2 transport/runtime designs; reversible choice with rationale | MET | ADR-0002 (A–D), ADR-0003 (A–E) | Rationale is thin; the Editor-preview trade-off is not weighed (m16) |
| 18 | Clock domains and exact-tick semantics at API level | PARTLY | ARCH §6; ADR-0005 | Realtime-mode input, wall guards and replay are undefined (R-6); presentation descoped (R-7); reload hole (R-3); m3, m4 |
| 19 | Trace/replay determinism limits for Godot physics | PARTLY | ARCH §6.4; ADR-0006; Q5 | Deferred wholesale; no limits stated; Q5 relies on an API that may not exist (m6) |
| 20 | Trust boundaries: development, fixture, ordinary play, accelerated play, release | PARTLY | ARCH §8 | No "development" row; the release row contradicts the current builds; ceilings are self-assigned (R-8) |
| 21 | Diagrams | MET (minimal) | ARCH §3.1, §12 | No process/topology or trust diagram (m17) |
| 22 | Contracts | PARTLY | ARCH §4.3, §4.4, §5 | Prose only; no draft schemas (m17) |
| 23 | ADRs | PARTLY | `adr/` | 12 exist. 0006–0012 skip their own declared format; 0008/0009/0010/0012 compare no alternatives (m1) |
| 24 | Explicit non-goals | MET | ARCH §9 | — |
| 25 | Earliest vertical slice and acceptance metrics | PARTLY | ARCH §10 | No Web leg (R-5d); no negative controls; the speed metric cannot fail (m5) |
| 26 | No implementation beyond throwaway spikes | MET | `git show --stat 687b3f39` (docs only); spike outside the repo | — |
| A1 | Acceptance: every user requirement mapped to a component and test | PARTLY | TRACEABILITY §1–2 | U-05 "bypass" half has no test that can fail (R-1); U-04 presentation half descoped (R-7); no A-01 row; "source provenance" missing (m9) |
| A2 | Acceptance: no dependency cycle | PARTLY | ARCH §3.1 | Not demonstrable for features (R-11) |
| A3 | Acceptance: no game forced into a generic gameplay engine | MET | P9, §9, per-adapter quantum and presentation | Caveat: fixed-dt exact mode is a different integration regime (R-1b) |
| A4 | Acceptance: unresolved choices and risk mitigations documented | PARTLY | ARCH §13 (Q1–Q8) | `RISKS.md` not updated; R-15 is stale; the design's new risks are unregistered (R-14) |
| C | Mandatory contract: TESTS.md / Progress / roadmap | PARTLY | commit stat | `TESTS.md` untouched (m11); Progress says "Verified" for unretained output (R-2) |

## 3. Findings

### R-1 — BLOCKER — Exact mode bypasses rules that live in the game's driver, and no planned test can catch it

**Location.**
- ARCH §4.3, Corn column: `attach` is "`main.set_process(false)` disables the wall-clock accumulator"; `step` is "`apply inputs; sim.set_move; sim.step()`"; `events()` is "`sim.drain_events()`".
- ADR-0005 Consequences: "native runner can already step `Sim` directly — spike S1c".
- TRACEABILITY U-05.

**Evidence.**
- `quadrillion-corn/scripts/Main.gd:123-180` is not "the accumulator". It is the game's per-frame pipeline:
  - the portrait hold (`_update_portrait()` :130, `_acc = 0.0` :131-132);
  - the per-tick command source `_command()` (:135; body :395-402), which **returns zero movement while a HUD modal is open**;
  - `_dispatch(sim.drain_events())` (:139), which drives the area-change fade, `hud.layout()` and save-on-area-change (:193-196);
  - autosave (:164-166) and the web, reset and dev polling (:161-167).
- `set_process(false)` turns all of it off. The proposed `step` calls `sim.set_move` directly, which skips the modal-zero rule and the portrait hold.
- `Sim.drain_events()` (`Sim.gd:1568`) **clears** the queue. An adapter `events()` that drains it starves `Main._dispatch`, so area-change saves and HUD relayout never happen.
- The adapter therefore has to re-implement `Main._process` in parallel. That is a shadow driver, and it drifts with every game commit.
- (b) Windup and Motorio integrate with the `dt` they are given (AUDIT F2; `windup/src/app/main.gd:252-294`; Motorio `Main.gd:1533`). Exact mode pins 1/60 s (ADR-0005), a regime players never get. Equivalence across Studio speeds says nothing about production behaviour.
- TRACEABILITY U-05 maps "never bypass gameplay rules" to T-CLK-NODROP, T-CLK-OVERRUN and T-SCN-PROVENANCE. T-TL-MATRIX compares Studio-driven runs only with each other. An adapter that bypasses a rule bypasses it identically at 1x, 10x and 20x, so **every planned test passes while the owner's requirement is violated.**

**Required correction.**
1. Add a fidelity rule to the adapter contract: `step(n)` must call the game's own per-tick function (the body of the production loop, extracted as a seam where needed), never a parallel re-implementation. Events must be teed to the game's own consumers, never stolen.
2. Rules that live in the driver (modal hold, portrait hold, focus pause in Windup `main.gd:102,170-174`) must be either honoured or declared `unsupported` in the manifest.
3. Add T-FIDELITY-<game>. With the same tick-addressed inputs, the game's own driver in realtime and Studio's exact mode must give equal canonical hashes at matched ticks. For dt-integrating games, add either a recorded-dt mode (Studio replays the production frame-dt sequence) or a stated limitation that exact-mode verdicts do not cover production `dt`.
4. Add a seeded negative control: an adapter that skips one driver rule must fail T-FIDELITY.
5. Map T-FIDELITY to U-05 and U-13.

### R-2 — MAJOR — Spike results are stated as verified but were not retained, and are broader than what was run

**Location.** ARCH §4.2 ("Spike S1 (§11) showed: …"), §11 S1a–S1e; ADR-0002 Decision; Progress Step 01 "Verified".

**Evidence.**
- The artifact folder holds only `runner.gd`, `runner2.gd`, `helper.gd`, `server.mjs`, three PNGs and `SHA256SUMS`. There is no stdout or log.
- §11 cites "`runner2.gd` output (in this file's history)". `ARCHITECTURE.md` has exactly one commit (`git log -- …ARCHITECTURE.md`), and the string `SPIKE2` appears nowhere in the repository history (`git log --all -S SPIKE2`). So "Audio autoload present", "ticks 5 → 605 in 10.7 ms / 11.5 ms" and "request and reply" (S1e) have no evidence.
- The command lines, `XDG_*` redirection, cwd and Corn commit are not recorded. `gamo-studio-wt/quadrillion-corn` has no `.godot/`, so the spike ran on an unrecorded copy. The real Corn user dir was not modified after 12:30 UTC, which I checked.
- `runner.gd:9` loads `<dir>/sdk/helper.gd`, but `helper.gd` is archived flat. The spike cannot be re-run as archived.
- S1c is overstated. `runner2.gd:25-31` disables Main, steps 600 ticks synchronously and re-enables Main inside the same runner `_process`, so no frame ever ran under Studio's clock. No inputs were applied, events were not drained and presentation was not driven. The PNGs (frames 29–31, captured at `_n` 30–32) were rendered by Corn's own driver after it was re-enabled.
- `runner.gd:14`'s `class_name` check is vacuous (`ClassDB.class_exists("Defs") or ResourceLoader.exists(...)`): it cannot see GDScript globals, and the `or` makes it pass anyway.
- §4.2's "Scene reloads by the game (Momonium) keep working because the runner … holds Studio state" sits inside the "Spike S1 showed" sentence, but Momonium was never run.

**Required correction.**
1. Re-run S1 on a recorded checkout and commit with logged command, environment and stdout, and keep the hashes. Otherwise relabel S1b, S1c and S1e as "observed, output not retained".
2. Restate S1c as "Sim can be stepped from outside the tree". Taking over the clock across frames is not shown.
3. Move the Momonium sentence to open questions (see R-3).
4. Change "Verified" in `Progress.md` accordingly.

### R-3 — MAJOR — Momonium's scene reload re-enables the game's own driver in exact mode, which means hidden ticks

**Location.** ARCH §4.2 (reload claim); ARCH §6 and ADR-0005 (no re-attach rule).

**Evidence.**
- `momonium/src/app/main.gd:1173, 1203, 1208, 1241` call `get_tree().reload_current_scene.call_deferred()`. The calls at 1173 and 1241 are gated on `current_scene == self`, which the runner sets.
- The new `Main` runs `_process` → `sim.advance_seconds(session.step(delta))` (`main.gd:1044-1051`) under its own wall-delta driver until something disables it again. The adapter's `set_process(false)` applied to the old instance.
- The result is unscheduled game time in exact mode (against #204 "no hidden ticks"), stale adapter references, and an undefined snapshot/replay across the handoff (`Engine.set_meta("momonium_handoff")`, `momonium_demo`, :1171, 1201, 1207).

**Required correction.**
- Define the re-attach protocol. The runner detects a `current_scene` change before node processing in that frame, `attach()` is idempotent, the reload is recorded as an event in the command log, and `Engine` meta used for handoff is part of the snapshot.
- Add a spike or test with a seeded failure (a reload without re-attach must be detected as extra ticks).

### R-4 — MAJOR — "Unmodified game" contradicts the seams the design requires; the Corn Web-seam rationale is inconsistent; the pack test cannot be right both ways

**Location.** ARCH §1 ("attaches to an *unmodified* Godot game"); ADR-0002 option D "Game change: none"; ARCH §4.3 last paragraph; ADR-0005 Consequences; TRACEABILITY U-15; `RISKS.md` R-15.

**Evidence.**
- ADR-0002's Decision and ARCH §4.3 put seams into game source.
- `CAPABILITY_MATRIX.md` §3 lists in-game work for:
  - Corn: clock seam, command queue, transport, presentation shim;
  - Popcorn: "studio" pause reason, bridge arm, journal, "adapter under `tools/`";
  - Windup: ignore focus pause, bridge arms, path redirect;
  - Momonium: clock provider, query manifest.
- ADR-0005 says Corn needs a seam "for Web QA builds" while "native runner can already step Sim directly". But ARCH §4.2 makes the same SDK runner the main loop of the Web shadow build, so no Web/native asymmetry follows from the design. The seam actually needed is the per-tick extraction of R-1, on both platforms.
- U-15's T-PACK-UNCHANGED ("export before/after adoption") fails by design whenever a behaviour-preserving seam lands, and is vacuous when none does, since Studio never writes the game folder.
- R-15's mitigation still reads "Adapter in an export-excluded folder", which ADR-0002 rejected.

**Required correction.**
1. Replace "unmodified" with a per-game seam inventory: none / needed / unknown, what each seam is, and its approval path (the game's own rules, open `[질문]` items, the owner).
2. Fix the Corn rationale.
3. Replace T-PACK-UNCHANGED with two checks: the release pack contains no Studio path, and every pack delta is attributable to a listed seam commit whose own suite and T-FIDELITY passed.
4. Update R-15.

### R-5 — MAJOR — The Web binding is under-designed and contradicts the repository's own capture precedent

**Location.** ARCH §4.2 Web, §4.4; ADR-0003 D; ADR-0007; ARCH §10; TRACEABILITY.

**Evidence.**
- (a) ADR-0007 takes Web frames by "CDP screenshot of the canvas tagged with the frame counter the SDK exposes". That reintroduces H-007, a screenshot labelled with a frame it did not show (root `AGENTS.md` 2026-10-30: "스크린샷은 다음에 그려지는 프레임을 찍는다").
  - The repository already solved this. Corn's `tests/e2e/visual_lib.mjs:4-8,16-30` copies the canvas inside the same rAF task in which Godot rendered, tagged by `window.__qc_frame` set in that task (`scripts/Debug.gd:337-338`).
  - `LESSONS.md` §3 names that recorder "Core of the Step 14 capture pipeline".
- (b) ARCH §4.4 says large binary payloads are written by the SDK into the run directory and are "never sent inline", and that "on the Web the same messages travel". A wasm game cannot write the host filesystem, so the path for Web snapshots and frames is undefined.
- (c) The Web QA build is a different artifact from the shipped pack: different main loop, an extra `res://studio/`, edits to `override.cfg` or `project.godot`. Nothing states what Web QA evidence proves about the release build (L-13).
- (d) Web is absent from the earliest vertical slice (§10). TRACEABILITY has no test ID for the Web binding, nor for ADR-0003's "conformance suite runs both". Web is the riskiest binding (Q1 is unproven), and Corn's 1x gate is 18 browser runs.
- (e) The location and cleanup of the shadow project are unspecified. Placed at repository depth 1 or 2, it would be discovered as a game (AUDIT F12).
- (f) AUDIT §9 Q2/Q3 asked whether a bridge-only option should be evaluated: wrapping the three existing `window.<game>.call` bridges. It appears in neither ADR-0002 nor ADR-0003.

**Required correction.**
1. Adopt in-rAF capture for Web, with the frame ID set in the render task.
2. Define Web payload transport: chunked `page.evaluate` or a download path, with hashes.
3. State the fidelity relation between the Web QA build and the release build, plus a check (for example, the same scene and assets hashes).
4. Add a Web leg or a dated Web slice with test IDs.
5. Fix the shadow location under `$GAMO_STUDIO_HOME`.
6. Add bridge-only as an evaluated option.

### R-6 — MAJOR — Legal-input layer, wall-clock guards and realtime-mode input are undefined, so replay is not deterministic

**Location.** ARCH §4.3 `commands()` ("legal input … `buy`, `tool.equip`, `move`"); ARCH §6.2 realtime ("Studio observes only"), §6.3; ADR-0006.

**Evidence.**
- Corn's guards run on wall time:
  - Reset confirmation: `Time.get_ticks_msec() - _conf_opened_msec >= CONFIRM_ARM_MSEC` (`Hud.gd:540`, 450 ms at `:687`).
  - Synthetic-mouse guard: `Hud.gd:498, 507` (750 ms, `Defs.gd:196`).
  - Notices: `Hud.gd:360, 451`.
  - Gunslinger judges reactions on wall ms (`Main.gd:110,128`).
- A UI-level input replayed at 20x or in step mode meets different wall gaps, and the guard decides differently.
- The alternative, semantic handler calls, is exactly what `LESSONS.md` L-14 forbids as proof ("never a direct handler call as proof", H-052…H-057).
- The design picks neither layer.
- Realtime mode is used for 1x regression and human-feel checks, which need input, yet it "observes only". `at_tick` cannot be honoured there, and Motorio has no tick counter at all.

**Required correction.**
1. Give every input command an `input_layer` (gesture/event vs semantic) and a `wall_dependent` flag.
2. Define a replay policy for wall-dependent inputs: paced at recorded wall gaps, or determinism `unsupported`.
3. Define the realtime-mode input contract: how input is injected, what `tick` means for float-dt games, and that realtime runs are not replayable, or replayable only within a stated tolerance.
4. Add a test that a semantic command cannot stand in for a gesture gate.

### R-7 — MAJOR — Presentation is descoped against the owner's "all game-time-dependent systems" requirement without saying so

**Location.** ADR-0005 Consequences ("Presentation at high speed is non-authoritative"); ARCH Q4 default "no view rebinding"; TRACEABILITY U-04.

**Evidence.**
- The owner requires that "All game-time-dependent systems must correctly support accelerated execution, including 10x and 20x."
- AUDIT F5 lists game-time-bound non-rule systems: Windup's music and pictures (they "would retrigger every frame"), Motorio's messages, cutscenes and day/night.
- Corn's autosave cadence counts the frame `_delta` (`Main.gd:164-166`) and stops entirely when the adapter disables `Main`.
- U-04's tests (T-CLK-RATE, T-CLK-EFF, T-TL-MATRIX) address rule ticks only.

**Required correction.**
- Record this as a deviation needing the owner's acceptance, or design the binding.
- Enumerate the game-time-dependent non-rule systems per game (music scheduling, day/night, autosave, offline catch-up, cooldown UI), and give each either a test or an explicit `unsupported` with sign-off.

### R-8 — MAJOR — Trust boundaries are labels: ceilings are self-assigned and the release authorisation is undefined

**Location.** ARCH §5 ("A session is created with a ceiling"), §8; ADR-0008 bullets 5 and 6.

**Evidence.**
- No principal grants the `fixture`, `destructive` or `release` ceilings. Any agent that can start a session can pick them.
- The "explicit authorization token recorded in the run" has no defined issuer or verification. An agent can mint it, which is the "hidden approvals bypass" the mandatory contract forbids.
- #197 names a **development** boundary. ARCH §8 has no such row; "Authoring" is not the same thing as development builds.
- The release-build row ("never contain … fixture code") is false for current builds:
  - Corn ships `DEV_BRIDGE := true` (`Defs.gd:83`) with a URL-gated fixture bridge (`Main.gd` `fixture_mode`).
  - Motorio ships `Engine.time_scale` debug speeds (`Defs.gd:1426`, `Main.gd:4419`; R-17).
- Whether accelerated-play results count as "earned" is unstated.

**Required correction.**
- Define who grants each ceiling, by a mechanism the agent cannot satisfy alone: for example a human-held token outside the agent's writable paths, or the permission system.
- Add the development-build boundary.
- State the policy for game-owned dev and fixture bridges (inventory and report, not "never").
- State the earned status of accelerated runs.

### R-9 — MAJOR — Source provenance and in-place runs: what checkout does a session run, and what is its "build hash"?

**Location.** ARCH §4.2 (`godot --path <game>`), §10 metric; ADR-0002 Consequences; ADR-0006 ("same build hash"); ADR-0008 (allowlist: "game folder read-only").

**Evidence.**
- ADR-0002 admits that Godot writes `.godot/` into the game folder. That contradicts the read-only allowlist and the §10 metric "Writes outside the session run dir and private data home: 0". The metric is unachievable even on the reference project, which writes `reference/sandbox/.godot/`.
- `TESTS.md`'s rule "never on a working checkout" is not carried into the session model.
- Other sessions edit games in shared checkouts (R-25), so an in-place session would race on imports and run uncommitted files.
- "Build hash" is undefined for a run from source.
- The authoring worktree (ADR-0009) is not on the allowlist.
- #197's mandatory contract names "source provenance" for every capability. TRACEABILITY has no row for it.

**Required correction.**
1. Sessions run on a Studio-made detached worktree or copy at a recorded commit, plus a dirty-diff hash, under `$GAMO_STUDIO_HOME`.
2. Define the build hash as {tree hash, dirty hash, Godot version and build, SDK, adapter, preset}.
3. Amend the metric and the allowlist.
4. Add a C-row and a test.

### R-10 — MAJOR — Version negotiation is partial, and adapter drift against the game has no trigger

**Location.** ARCH §4.4 (`hello`/`welcome`); ADR-0004 lines 14-20; ADR-0002 Consequences; ADR-0010.

**Evidence.**
- There is no rule for an SDK/protocol/registry major mismatch at `hello`.
- `E_VERSION` is used (ADR-0004:19-20) but is absent from the stable error list (:14-16).
- The manifest records "the game commit it was verified against", but behaviour when the game's HEAD differs is undefined: refuse, warn, or run conformance.
- Game CI path filters exclude `gamo-studio/**` (`momonium.yml:13`, `popcorn-glory.yml:14`, `windup.yml:12`), and Studio has no CI. So ADR-0002's "conformance test … on every game change the adapter touches" has no trigger.
- There is no compatibility rule for replay logs across adapter versions, and per-command `version` has no selection rule.

**Required correction.**
- Write a negotiation table covering mismatch, compatible-older and newer cases for protocol, registry, SDK, adapter-vs-game commit and replay format.
- Add `E_VERSION` to the error list.
- Define the drift policy (for example, refuse exact or replay modes when the adapter's pinned game tree hash differs, until conformance re-runs).
- Name what runs conformance and when.

### R-11 — MAJOR — The DAG is not specified at the level where cycles can occur

**Location.** ARCH §3, §3.1.

**Evidence.**
- `features/*` is drawn as one node. The rule allows features to call other features "through declared ports (… via their command handlers)", which means dispatch through the gateway at runtime. A→B→A loops (replay↔snapshot↔state, qa↔replay, timelab↔scenario) are not excluded, and the Step 04 import-graph test cannot see them.
- `SessionPort` and `ArtifactPort` have no home package. `features/release` and `features/assets` need process and filesystem access (export, deploy, plan/apply) through ports that are not declared.
- Editor ownership is inconsistent:
  - §3 has `editor/` holding "gateway HTTP/WS transport";
  - §3 also has `gateway/` holding "transports";
  - ADR-0011 has the editor app "served by the gateway".
  If the gateway serves the editor and the editor imports the gateway, that is a cycle.
- `registry/` holds "coverage checks" (§3 line 43), which need knowledge of the front ends, yet `registry` may import only `core`.

**Required correction.**
1. A feature-level DAG listing each feature's allowed callees, and a runtime re-entrancy guard.
2. Port interfaces in `core` (or `registry`), with ports for process and filesystem.
3. Settle who owns the HTTP/WS server.
4. Move the coverage checks to `tests/`.
5. Give the import-graph check a test ID.

### R-12 — MAJOR — No migration strategy

**Location.** Absent. `grep -i migrat` over ARCHITECTURE, ADRs and TRACEABILITY returns 0 hits.

**Evidence.** #197 requires a "migration strategy". Nothing covers:
- the adoption sequence with entry, exit and rollback (un-adoption) criteria per game;
- coexistence with, and deprecation of, existing harnesses: Popcorn's `dev_advance` is used by 23 of 50 specs (AUDIT F6); there are three `window.<game>.call` bridges and Corn's `?qa=fixture`;
- how snapshots and replays relate to each game's save migrations (Corn schema 12, Motorio 13, Momonium 3);
- migration of Studio's own formats: run store, replay header, manifest.

**Required correction.** Add the section. Its rollback rule should mirror ADR-0002's reversibility claim with a concrete procedure.

### R-13 — MAJOR — The proposed Popcorn quantum (50 ms) contradicts P4 and misreads the code

**Location.** ADR-0005 Decision; ARCH §13 Q2 (default 50 ms "= its flow step"); ADR-0005 Reversibility ("Low … quanta frozen").

**Evidence.**
- `FLOW_STEP_MS := 50` exists only in `popcorn-glory/variants/factory/factory_rules.gd:27`.
- Popcorn's clock produces whole milliseconds (`app/active_clock.gd:28-34`; `app/main.gd:367`).
- Its timed mechanics have millisecond windows (`variants/perfect/perfect_rules.gd:47`; AUDIT §7 item 7: a 450 ms window).
- A 50 ms quantum makes Studio's input resolution 50× coarser than production at 1x, a bigger quantum than the game's own, against P4 "never a bigger quantum".
- For Momonium, `advance_to` processes events at their own `at` ms (`src/sim/simulation.gd:124-130`). Rule exactness does not need a coarse quantum; only input resolution changes.

**Required correction.**
- Default to the game's own resolution (1 ms for Popcorn and Momonium), or prove that input-timed outcomes do not change at the chosen quantum, with a must-fail case.
- Correct the "flow step" rationale.

### R-14 — MAJOR — The risk register was not updated; mitigations point to stale entries

**Location.** ARCH §13, last line; `RISKS.md`, which commit `687b3f39` does not touch.

**Evidence.**
- R-15's mitigation contradicts ADR-0002 (see R-4).
- The risks the chosen design introduces are unregistered:
  - the runner main loop is not the production main loop (child order of autoloads vs main scene, close and quit handling; Q7);
  - adapter re-implementation drift (R-1);
  - the Web QA build is not the shipped build (R-5c);
  - shadow import and export cost per session;
  - self-assigned ceilings (R-8);
  - scene-reload re-attach (R-3);
  - daemon lifecycle and stale sockets;
  - CDP coupling of the Web transport (m16).

**Required correction.** Update `RISKS.md` in the step's own commit: new rows, corrected R-15, and owner steps.

### Minor findings

| ID | Location | Finding | Correction |
|---|---|---|---|
| m1 | `adr/README.md` vs ADR-0006…0012 | The declared format is Context · Options · Decision · Consequences · Reversibility · Status. ADRs 0007–0012 have Decision and Status only, plus Rejected in 0011. Security, versioning and authoring compare no alternatives | Complete the sections; the freeze reviewers need the rejected options |
| m2 | ARCH §5; ADR-0004 | The int64-as-string rationale "Corn counts to 10^12+" is a non-sequitur: 10^12 < 2^53 ≈ 9.0×10^15. The better evidence is Corn's own `scripts/Num.gd:3-9`, which already handles values above 2^53 | Cite `Num.gd`; keep the rule |
| m3 | ARCH §6.2 | In `floor(wall_elapsed_µs × rate × num / (den × 10^6))`, `rate` is undefined (ticks/s = 1/quantum?). It is unclear for ms-quantum games | Define it |
| m4 | ADR-0005 title in README ("debt never dropped") vs ARCH §6.2 | "debt never dropped" conflicts with "keeps running at the achievable rate". In Studio-owned modes, `ticks_dropped` is 0 by construction, so T-CLK-NODROP cannot fail, against P10 | Define "debt forgiven" separately. The test should assert executed == requested span with strictly consecutive tick IDs, with a fault-injected control |
| m5 | ARCH §10 | The slice has no negative controls (P10). "≥ 20x measured, or reported shortfall" cannot fail for a Studio-designed reference game. The second `session start` lacks a session ID | A hard 20x target on the reference; seeded faults (a dropped tick, a frame gap, an orphan) |
| m6 | ARCH §6.4, Q5; ADR-0006 | Godot physics limits are deferred wholesale. Known limits could be stated now: same binary and platform; `physics/2d/run_on_separate_thread`; `physics_ticks_per_second`; `max_physics_steps_per_frame`; physics interpolation; body insertion order. Q5's "`PhysicsServer2D.set_active` + `step`": I believe `step` is not script-exposed in Godot 4.x (not verified here) | State the limits; verify the API before listing it as an option; declare Motorio's `_physics_process` (`PlayerActor.gd:247`) under exact mode |
| m7 | ARCH §3.2 | Settings and saves are separated only by "both in the private home". Missing: settings as a replay/snapshot input (locale changes HUD layout and therefore UI-level input positions); initial data-home contents in the replay header; where Studio's own config lives (no `$GAMO_STUDIO_HOME` default); game settings as commands (owner: "detailed configuration") | Add a short section |
| m8 | ARCH §3 | #197's "simulation" package is not named or mapped | Say what it is (SDK scheduler + `timelab` + `scenario` + headless runner?) or why it is a non-goal |
| m9 | TRACEABILITY | No A-01 row for #197's own acceptance. "No dependency cycle" (§3.1 import check) and "no generic engine" have no test IDs. "Source provenance" is absent from the C-rows. U-17 is not in the owner text quoted in my brief (cite its source). U-01 "detailed configuration" has no test of game-settings coverage | Add the rows |
| m10 | ADR-0010 | "(where the game's export is repeatable — `BASELINES.md` §3b)" mis-cites the source. §3b shows 11/11 repeatable in-checkout and 5 differing from the committed pack. Clean-checkout reproducibility is unmeasured, and the rule §3b gives is export-before vs export-after in the same checkout | Correct the citation and the precondition |
| m11 | `TESTS.md`; `Progress.md` | `TESTS.md` was not updated (the contract requires it); the spike checks are not listed. Progress heads the unretained items "Verified" | Add a Step 01 section; relabel |
| m12 | ADR-0004 vs ARCH §4.3 | Game commands come "from the adapter manifest" (static JSON) and from `commands()` (live GDScript): two sources. `registry.describe game.<id>.*` without a session needs the static one | One source, plus a check that they match |
| m13 | ADR-0008, ADR-0003 | The Editor has a token and an origin check but no Host-header check (DNS rebinding), and no rule for the WS origin | Add both |
| m14 | ADR-0008 | "Real user dirs checked after each session; a change fails the session": the host is shared (R-25, R-32), so writes by others cause false failures | Attribute writes (by PID or session), or scope the check |
| m15 | ARCH Q7; `runner2.gd:9-11` | The runner adds the game in `_initialize`, so child order relative to autoloads may differ from production (Corn's `_dispatch` tolerates a null `_audio()`). Access from adapters outside `res://` to game `class_name` globals is untested (`runner.gd:14` is vacuous) | Make both explicit conformance checks |
| m16 | ADR-0003 D | Binding Web sessions to a Playwright-owned browser rules out a Step 23 Editor "actual runtime preview" of a Web session in the user's own browser; option C would allow it. The trade-off is not weighed | State it |
| m17 | ARCH §3.1, §4, §12 | Diagrams and contracts are ASCII and prose. There is no process/topology diagram (gateway, daemon, Godot, browser, shadow), no trust diagram, and no draft JSON Schemas for envelope, `hello`/`welcome`, `studio.json` or the replay header | Add them before the freeze |

Two further points are folded into other findings rather than counted separately:
- ADR-0002's "Popcorn and Windup forbid `../`" is true but scoped. `test_isolation.gd:8` covers only app/core/art/variants and `test_project.gd:32-39` only `res://src`, so neither test applies to a vendored `tools/` copy (fact 3; relevant to R-4 and R-5f).
- The missing `E_VERSION` error code is part of R-10.

## 4. Fact-sampling log (30 claims checked against source at `687b3f39`)

| # | Claim (where) | Verdict | Evidence |
|---|---|---|---|
| 1 | Popcorn forbids autoloads by test (ADR-0002) | TRUE | `popcorn-glory/tests/unit/test_isolation.gd:54-56` |
| 2 | Momonium forbids autoloads by test (ADR-0002) | TRUE | `momonium/tests/unit/test_architecture.gd:29-32` (no `[autoload]` section) |
| 3 | Popcorn and Windup forbid `../` (ADR-0002) | TRUE, scoped | Popcorn `:8,10` only in app/core/art/variants; Windup `test_project.gd:32-39` only `res://src`, needle `res://../` |
| 4 | CI checks out only `<game>/` + `.github/` (ADR-0002) | TRUE | `sparse-checkout` in the 3 workflows (e.g. `windup.yml:32-34`) |
| 5 | Corn already ships an autoload (ADR-0002) | TRUE | `quadrillion-corn/project.godot:25-27` `Audio` |
| 6 | Exports exclude `tests/*` in 10 of 11 (ADR-0002) | TRUE | `export_presets.cfg:11` per project; `nowhere` is `""` |
| 7 | Exports exclude `tools/*` in 6 of 11 (ADR-0002) | TRUE | corn, motorio, momonium, experiments, popcorn, windup |
| 8 | Corn 30 Hz, cap 8 per frame, rest dropped (ADR-0005, ARCH §6.2) | TRUE | `Defs.gd:24-28`; `Main.gd:133-142` |
| 9 | Corn `set_process(false)` "disables the wall-clock accumulator" (ARCH §4.3) | PARTLY | It disables all of `Main._process`, `Main.gd:123-170` (R-1) |
| 10 | Corn step = `sim.set_move; sim.step()` (ARCH §4.3) | UNDERSTATED | The production tick takes its command from `_command()`, which zeroes it under a modal (`Main.gd:135-137, 395-402`) |
| 11 | Corn `events()` = `sim.drain_events()` (ARCH §4.3) | TRUE, but harmful | `Sim.gd:1568` clears the queue, which starves `Main._dispatch` |
| 12 | Popcorn quantum 50 ms "= its flow step" (ADR-0005, Q2) | MISLEADING | Only `variants/factory/factory_rules.gd:27`; the clock is whole ms (`active_clock.gd:28-34`) |
| 13 | Godot caps `_process(delta)` near 0.133 s (ADR-0005) | TRUE (historical) | `popcorn-glory/app/active_clock.gd:16`; root `AGENTS.md` 2026-11-03 |
| 14 | Motorio debug `Engine.time_scale` 1/4/10 shipped (via F3) | TRUE | `motorio/scripts/Defs.gd:1426`; `Main.gd:4419` |
| 15 | Windup sub-steps ≤ 0.25 s; rules take the given `dt` (via F2) | TRUE | `windup/src/core/game_clock.gd:15`; `src/app/main.gd:255-283` |
| 16 | Momonium integer-ms event heap, float remainder × `time_scale` (ADR-0005) | TRUE | `momonium/src/sim/simulation.gd:112-132` |
| 17 | Momonium reloads its scene (ARCH §4.2) | TRUE | `main.gd:1173, 1203, 1208, 1241` |
| 18 | …and the reloads "keep working" under the runner (ARCH §4.2) | UNVERIFIED | Momonium was never run in S1 (R-2, R-3) |
| 19 | No current game uses Godot physics (ARCH §6.4, ADR-0006) | TRUE | grep of shipped `.gd`/`.tscn` for body, area, shape and `PhysicsServer2D`: 0 |
| 20 | "Corn counts to 10^12+" justifies int64 strings (ARCH §5) | TRUE but non-sequitur | `Defs.gd:20` is 10^12, below 2^53; `Num.gd:3-9` is the real reason |
| 21 | popcorn 380 MB, windup 296 MB (ADR-0002, Q6) | TRUE | `du -sh` |
| 22 | gunslinger 9, looproom 17 tracked `.godot` files (ADR-0002) | TRUE | `git ls-files … \| wc -l` |
| 23 | Godot 4.7 `5b4e0cb0f`; Node 24 local / 22 CI; Python 3.12 without Pillow or Playwright (ADR-0001) | TRUE | version outputs; `momonium.yml:107`; import probes |
| 24 | Playwright 1.64.1 (ADR-0001) | TRUE per the appendix | `audit/small-games-and-infrastructure.md:493,498` (lockfiles not re-read) |
| 25 | ffmpeg present (ADR-0007) | TRUE | `~/.local/bin/ffmpeg` |
| 26 | Export byte-identity "where repeatable — BASELINES §3b" (ADR-0010) | MIS-CITED | §3b: 11/11 repeatable in-checkout; 5 ≠ committed |
| 27 | llvmpipe frame p95 45–140 ms (Q3) | TRUE per appendix | Confirmed in `REVIEW_STEP00.md` row 14 |
| 28 | Step 00 reviews recorded unedited (ADR-0012) | TRUE | `REVIEW_STEP00.md` Parts B and C with SHA-256 |
| 29 | S1b/S1c/S1e output "in this file's history" (ARCH §11) | FALSE | One commit; no `SPIKE2` in history; no log in the artifacts |
| 30 | S1d: three consecutive rendered frames 29–31 (ARCH §11) | TRUE, narrower than stated | `SHA256SUMS` OK. I viewed `frame_30.png`: a real Corn frame (field, HUD "Area Corn 2/100", "$0", "FOUNDATION DEV BUILD v0.1.12"), but drawn by Corn's own re-enabled driver (`runner2.gd:31`) |

Supporting counter-evidence I read for R-1, R-6 and R-8:
- Corn: `Hud.gd:540, 687`, `Defs.gd:83, 196`, `Main.gd:130-132, 139, 164-166, 193-196`;
- Windup `main.gd:102, 170-174`;
- gunslinger `Main.gd:110, 128`;
- Corn `tests/e2e/visual_lib.mjs:4-30` and `Debug.gd:337-338`.

## 5. Overall verdict on #197 Acceptance

**Not met as submitted.**

| Acceptance item | Status |
|---|---|
| Every user requirement mapped to a component and test | Fails for U-05: the planned tests cannot detect rule bypass (R-1). U-04 is narrowed to rules without acknowledgement (R-7) |
| No dependency cycle | Cannot be shown for features (R-11) |
| No game forced into a generic gameplay engine | Met |
| Unresolved choices and risk mitigations documented | Q1–Q8 are good, but the risk register is stale and omits the design's own risks (R-14). Migration strategy (prompt) is absent (R-12) |

It becomes **met after the listed corrections**: R-1 (contract amendment and T-FIDELITY), the thirteen MAJORs, and the TESTS.md update. The chosen direction can stand: external runner for native, shadow QA build for Web, one typed registry, an integer-tick clock with per-adapter quanta.
