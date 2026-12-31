# GAMO Studio — Roadmap

Single source for the order, dependencies and checkpoint state of the Studio program.
Updated at the end of every step. Issue bodies are re-read at the start of each step
(they have been rewritten mid-run in this repository before); when a body changes, the
row here changes in the same commit.

- Repository: `7bvcxz/gamo` · Studio root: `gamo-studio/` · Roadmap issues: #196–#228
- Baseline commit for the audit: `427335f8` (2026-12-14)
- State legend: `open` · `in progress` · `in review` · `blocked (reason)` · `closed <sha>`

## 1. Steps

Phases: **A** design · **B** foundation (workspace, registry, gateway, CLI, SDK) · **C** time ·
**D** observation, snapshot, replay, evidence · **E** authoring (assets, animation, data) ·
**F** scenario and QA · **G** surfaces and release (editor, MCP, build) · **H** pilots ·
**I** adoption · **J** final audit.

| Step | Issue | Title | Phase | Depends on (as written in the issue) | State |
|---|---|---|---|---|---|
| 00 | [#196](https://github.com/7bvcxz/gamo/issues/196) | Master Roadmap, Repository Audit and Evidence-Based Baseline | A | — | closed `a9fff4c7` (2026-12-14) |
| 01 | [#197](https://github.com/7bvcxz/gamo/issues/197) | Master Architecture, Capability Model and ADRs | A | 00 | closed at the freeze commit (2026-12-14) |
| 02 | [#198](https://github.com/7bvcxz/gamo/issues/198) | Independent Architecture Challenge and Design Freeze Gate | A | 01 | closed at the freeze commit (2026-12-14); G-DESIGN passed |
| 03 | [#199](https://github.com/7bvcxz/gamo/issues/199) | Studio Workspace, Toolchain, Project Discovery and Isolation | B | 02 | closed (2026-12-14) |
| 04 | [#200](https://github.com/7bvcxz/gamo/issues/200) | Typed Command Registry, Schemas and Capability Discovery | B | 03 | closed (2026-12-14) |
| 05 | [#201](https://github.com/7bvcxz/gamo/issues/201) | Command Gateway, Runtime Sessions and Secure Job Control | B | 04 | closed |
| 06 | [#202](https://github.com/7bvcxz/gamo/issues/202) | CLI First - Complete Machine-Readable Control Surface | B | 04–05 | closed (2026-12-14) |
| 07 | [#203](https://github.com/7bvcxz/gamo/issues/203) | Godot Runtime SDK, Adapters and Reference Vertical Slice | B | 03–06 | closed |
| 08 | [#204](https://github.com/7bvcxz/gamo/issues/204) | Universal Game Clock and Explicit Time Domains | C | 01–02, 07 | closed |
| 09 | [#205](https://github.com/7bvcxz/gamo/issues/205) | Fixed-Tick Scheduler, Physics, Input Timing and No-Loss Acceleration | C | 07–08 | closed (2026-12-15; met after corrections `cadfec38`, verified) |
| 10 | [#206](https://github.com/7bvcxz/gamo/issues/206) | Time-Aware Animation, FX, Audio, UI and Background Systems | C | 08–09 | closed (met after listed non-blocking corrections; residuals stated) |
| 11 | [#207](https://github.com/7bvcxz/gamo/issues/207) | State Inspection, Telemetry and Event Observability | D | 05, 07–10 | closed (met after listed non-blocking corrections; delta corrections in c2749440) |
| 11\* | [#229](https://github.com/7bvcxz/gamo/issues/229) | Shared QA Knowledge Base and GAMO Studio Documentation Portal (supplement) | — | none (dependency-neutral; opened 2026-12-14) | closed (2026-12-16; review met after listed corrections, applied; pushed `b7e3b6e5`; live 25/25 on both sites) |
| 12 | [#208](https://github.com/7bvcxz/gamo/issues/208) | Snapshot, Checkpoint, Save Migration and Safe Restoration | D | 08–11 | closed (2026-12-15; delta-4 met after listed corrections, applied in `d84daacf`; pushed `a2f698b1`) |
| 13 | [#209](https://github.com/7bvcxz/gamo/issues/209) | Deterministic Replay, Input Recording and Divergence Diagnostics | D | 09, 11–12 | closed (2026-12-15; delta-5 **met** at `5f663dd3`; pushed `a2f698b1`) |
| 14 | [#210](https://github.com/7bvcxz/gamo/issues/210) | Capture and Evidence Pipeline - Screenshots, Frames, Video, Trace | D | 10–13 | closed (2026-12-15; delta-2 met after listed corrections, applied in `5f663dd3`; pushed `a2f698b1`) |
| 15 | [#211](https://github.com/7bvcxz/gamo/issues/211) | Asset Studio - Fixed Grid, Atlas, Import and Provenance | E | 04, 06, 14 | closed (2026-12-15; delta met after listed corrections, applied in `8fe1a293`; pushed `a2f698b1`) |
| 16 | [#212](https://github.com/7bvcxz/gamo/issues/212) | Animation Studio - Direction, Anchors, Grip and Frame QA | E | 10, 14–15 | closed (2026-12-15; delta-2 met after listed corrections, applied in `72bad0fa`; pushed `187896ce`) |
| 17 | [#213](https://github.com/7bvcxz/gamo/issues/213) | Game Data, Transactional Config and Content Authoring | E | 04–07, 11–12, 15–16 | closed (2026-12-15; delta met after listed corrections; N-1–N-3 fixed in `2906d53c`; pushed `a2f698b1`) |
| 18 | [#214](https://github.com/7bvcxz/gamo/issues/214) | Scenario Lab - Fixtures, Legal Input and Reproducible Runs | F | 09, 11–14, 17 | closed (2026-12-15; delta-2 met after listed corrections at `72bad0fa`, lows stated in `e65f07e8`; pushed `187896ce`) |
| 19 | [#215](https://github.com/7bvcxz/gamo/issues/215) | Time Scale Equivalence Lab and Accelerated Test Matrix | F | 08–14, 18 | closed (2026-12-16; review and delta met after listed corrections, all applied; pushed `b7e3b6e5`) |
| 20 | [#216](https://github.com/7bvcxz/gamo/issues/216) | AI Development Team, Independent QA Roles and Orchestration | F | 02, 04–06, 14, 18–19 | **closed** 2026-12-16 (nine independent review rounds; the last, of delta-8 `22ecc9b4`, met after non-blocking V-1–V-5, corrected in delta-9 `b7fc9a72`…`b19a9a28`; unit 337/337, team integration 6/6; every running mutant caught) |
| 21 | [#217](https://github.com/7bvcxz/gamo/issues/217) | Quality Gate, Regression, Performance, Audio and Defect Lifecycle | F | 14, 16, 18–20 | **closed** 2026-12-16 (`76072ca6`, `db57093b`, `fbb808a4`; gate 18/18 ×3) |
| 22 | [#218](https://github.com/7bvcxz/gamo/issues/218) | Gameplay QA, Autonomous Legal Play and Balance Studio | F | 17–21 | **closed** 2026-12-16 (`75adbc2a`, corrections `07f347b2`) |
| 23 | [#219](https://github.com/7bvcxz/gamo/issues/219) | Web Editor Shell - Command Parity and Actual Runtime Preview | G | 05–07, 11, 14, 17–18, 21 | **closed** 2026-12-16 (`2683f11d`; three re-reviews; Q1–Q6 fixed `f5a351d3`…`4af2fc81`; combined re-review met after R-1…R-8, fixed `b2774881`, `c25abcdc`; editor-e2e 44/44) |
| 24 | [#220](https://github.com/7bvcxz/gamo/issues/220) | Editor Modules - Assets, Animation, World, Tools, Balance, Audio and FX | G | 15–18, 22–23 | **closed** 2026-12-16 (`366a4b3e`, corrections `e4c5f2f3`, check `404191c5`; editor-modules-e2e 57/57) |
| 25 | [#221](https://github.com/7bvcxz/gamo/issues/221) | MCP Adapter, Automation Contracts and Agent Developer Experience | G | 04–06, 20–24 | **closed** 2026-12-16 (`b06d9aeb`; review not met → F-1…F-15 fixed `f5a351d3`…`4af2fc81`; re-review met after R-1…R-8, fixed `b2774881`, `c25abcdc`; mcp-e2e 41/41) |
| 26 | [#222](https://github.com/7bvcxz/gamo/issues/222) | Build, CI, Release Gates and Standalone Game Compatibility | G | 03–07, 19–21, 25 | **closed** 2026-12-16 (`834245c4`, `d14e227c`, `118c2a7e`; review not met → F1–F15 fixed `b8b05f69`…`129292de`; re-review met after N1–N7 → fixed `623a90c8`, `c7ba2072`; acceptance 41/41) |
| 27 | [#223](https://github.com/7bvcxz/gamo/issues/223) | Quadrillion Corn Pilot - Baseline, Adapter and Command Coverage | H | 00, 07–26 + Corn blockers | **closed** 2026-12-16 (`ca31407a`, `40fdfb70`, corrections `c69f85e6`; review met after corrections, all applied; e2e 42/42, 1x A/B 11/11; game folder untouched; full migration is Step 28) |
| 28 | [#224](https://github.com/7bvcxz/gamo/issues/224) | Quadrillion Corn Pilot - Universal Clock, 20x Play and Independent QA | H | 27, 19–22, 26 | **closed** 2026-12-25: part 1 (clock audit, seam, Corn 0.1.13) and part 2 (the part-1 review's corrections; the time-equivalence matrix on a natural route, 10x/20x verified on native headless; checkpoints; later progression, save/reload/reset, long sessions, rendered and Web evidence; PILOT_CORN §9) and part 3 (the part-2 review's corrections P1–P11; an earned progression at step/1x/10x/20x and the aggregate endgame to the world's completion at 20x, nothing set; speeds verified per runtime; PILOT_CORN §9.10–9.11) built; the independent QA, through Step 20's team gate, in five rounds (the fifth allowed by the owner): seven roles of seven pass on `241ba4b3` |
| 29 | [#225](https://github.com/7bvcxz/gamo/issues/225) | Motorio Pilot - Physics, Survival, Automation and Cross-Game Proof | H | 28, 19–26 | **closed** 2026-12-23: the matrix over 17,302 ticks of a natural route equal at every speed, 10x and 20x verified headless, the quality gate 37/37, Corn unchanged; the adapter says where its tick ends (SDK 0.2.1); three review rounds, every finding answered; PILOT_MOTORIO.md. Left over: #230, #231, #232 |
| 30 | [#226](https://github.com/7bvcxz/gamo/issues/226) | Remaining Games - Inventory-Driven Sequential Adoption | I | 28–29 | **closed** 2026-12-26 (built, reviewed and pushed 2026-12-25; its last matrices passed on a quiet machine). Every folder with a project on a list made from the repository; six games adopted without a line of them changed, exact at every speed (four at 20x, Momonium at 10x, Popcorn at 2x), three dormant prototypes not, with the reason; SDK 0.2.2; four looks of a reviewer; ADOPTION.md |
| 31 | [#227](https://github.com/7bvcxz/gamo/issues/227) | New Game Template, SDK Documentation and Adoption Workflow | I | 28–30, 26 | **closed** 2026-12-25: `game.init`, `scaffold`, `doctor`, `register`, `remove`; a game made from an empty directory, played, judged, exported and taken away; three looks of a reviewer; `doc/15-new-game.md` |
| 32 | [#228](https://github.com/7bvcxz/gamo/issues/228) | Final Independent Studio Audit, Performance and Release Readiness | J | 00–31 | **closed** 2026-12-26 (the last whole runs on `2fb96324`: from nothing to a verified build 15/15, the eight whole matrices on SDK 0.2.3, unit 436/436; FINAL_AUDIT §2) |
| 33 | [#230](https://github.com/7bvcxz/gamo/issues/230) | Motorio - Defects Found While Piloting | — | 29 | **closed** 2026-12-25: nine defects gone (Motorio 1.0.47, not deployed); the debug keys of the public page are decision 33, the owner's |
| 34 | [#231](https://github.com/7bvcxz/gamo/issues/231) | Touch Sessions - Phone Input, Layout and Wall-Clock Rules under Studio | — | 07, 29, 30 | **closed** 2026-12-25: a session can be a phone, emulated; no real phone was tried; two looks of a reviewer |
| 35 | [#232](https://github.com/7bvcxz/gamo/issues/232) | Quadrillion Corn - The Picture After a Restore | — | 28, 29 | **closed** 2026-12-25: a checkpoint brings its picture back; fourteen situations compared in pixels; two looks of a reviewer; PILOT_CORN §10 |
| 36 | [#233](https://github.com/7bvcxz/gamo/issues/233) | Game Data, Settings and a Quality Gate by Command for the Remaining Games | — | 17, 21, 24, 26, 30, 32 | **closed** 2026-12-26: the data of three more games by command, the settings of every game that has a screen for them, a quality gate for each of the seven games that had none; numbers in code are read, not changed (ADOPTION §6); and the answers to the fifth round of #224 (SDK 0.2.3). Two reviewers, five looks |
| 37 | [#307](https://github.com/7bvcxz/gamo/issues/307) | K12-Only Fast Development Lane - Parallel Agents, 2-Minute Feature QA and Batch Gates | — | 20, 21, 36 | **in review** (`a8590167`, 2026-12-31): one rule of how much is verified when (the root `AGENTS.md`, "검증의 박자"); `tools/lane` with a manifest for each of the nine adapters and in the template; a twentieth role. The independent QA found that a broken build could pass; repaired, each with a check (`gamo-studio/Progress.md`) |

The numeric order is a valid topological order of the dependency lists above (checked:
every dependency number is lower than the step that names it), so the default execution
order is 00 → 32; 33 to 35 came out of the work on 29 and were done before 32. Issue creation time is not used for ordering.

## 2. Dependency shape

```
A  00 ─ 01 ─ 02  (design freeze gate: nothing below starts before 02 passes)
B            └─ 03 ─ 04 ─ 05 ─ 06 ─ 07  (reference vertical slice: CLI drives a real runtime)
C                                 └─ 08 ─ 09 ─ 10         (clock, scheduler, presentation time)
D                                           └─ 11 ─ 12 ─ 13 ─ 14   (state, snapshot, replay, evidence)
E                                                          ├─ 15 ─ 16      (assets, animation)
E                                                          └────────┴─ 17  (data/config)
F                                                                      └─ 18 ─ 19 ─ 20 ─ 21 ─ 22
G                                                                                      └─ 23 ─ 24 ─ 25 ─ 26
H   Corn blockers (#188/#192/#193 rechecked) ──────────────────────────────────────────────── 27 ─ 28 ─ 29
I                                                                                                   └─ 30 ─ 31
J                                                                                                        └─ 32
```

Hard gates (a later step may not start until the gate has verified technical acceptance):

| Gate | After | What must be true |
|---|---|---|
| G-DESIGN | 02 | Independent review findings resolved or explicitly deferred; clock and command semantics unambiguous; risk spikes reproducible |
| G-SLICE | 07 | CLI starts the Studio reference game, sends legal input, reads state, captures a real rendered frame; no game file changed |
| G-TIME | 10 | Exact tick counts at 1x/10x/20x on the reference; no silent tick loss; presentation phase parity at matched ticks |
| G-REPLAY | 14 | Checkpoint + tick-indexed input replays to an equal canonical state; first-divergence report works; ≥10 consecutive real frames with frame IDs |
| G-QA | 22 | Seeded bugs (timing, save, anchor, balance) fail the applicable gate; independent QA context is real, not self-review |
| G-RELEASE | 26 | Clean-clone reference export; existing game discovery, deploy and site build unchanged |
| G-CORN | 28 | Corn passes its own regression at 1x and exact parity at supported speeds; no production save touched |
| G-CROSS | 29 | Motorio passes with the same SDK version; Corn still passes |

Scope notes from the audit (they do not change the steps, they say where each can be proven):

- **Step 09 (physics), Step 10 (AnimationPlayer, particles, shader time):** no existing game has a
  physics body, an `AnimationPlayer`, a particle node or a shader that reads `TIME`
  (`AUDIT.md` F1). These capabilities can be built and proven only on the Studio reference
  project (Step 07); for the existing games the capability manifest will say "not applicable".
- **Step 29 (Motorio "physics"):** Motorio's collision and transport are hand-written grid code
  with one `_physics_process` callback; the step's physics profile reduces to "exact at a pinned
  `dt`, tolerance across `dt`", and its 20x question to tick multiplication, not engine physics.

### Steps 03–07: implementation dependency graph and exit criteria (Step 02 freeze, C-6)

Adopted from the Step 02 challenge (`REVIEW_STEP02.md` §7). Each step builds what its exit criteria
need; a metric is never assigned to a step whose mechanism is built later.

```
03 Workspace: project manifest + build identity + session copy from a commit (ADAPTER_CONTRACT §7–8),
   private homes incl. HOME, read-only template provisioning, real-dir scan of all games,
   host lease file (used by 05), discovery invariants
04 Registry  (needs 03 for project ids): definition schema, envelope v1 (C-26), int64 range,
   error list, coverage + import-graph tests, call-depth guard spec
05 Gateway + runtime (needs 03, 04): one admission lease for in-process and daemon, SDK watchdog,
   PID-identity reaping, child env allowlist, protocol hello/version, Web binding (enqueue-only
   callback, string ids, batched inputs)
06 CLI (needs 04, 05)
07 SDK + reference slice (needs 03–06): attach before first frame, scheduler core implementing
   CLOCK_CONTRACT §2–§5 (provisional; 08/09 harden), adapter conformance (T-ADP-ATTACH,
   T-ADP-REATTACH, T-ADP-NAMES, T-ADP-DRIFT), reference game with ≥3 frame-loop rules, a hold, a
   rule-triggered scene change, RNG, autosave and engine physics in engine-fixed-step mode (decided
   at the freeze: the reference uses engine physics),
   T-LOOP-EQUIV v2 with provisional canonical hash and applied-input recording; native first, Web as
   07b with an in-engine capture spike first
→ 08 clock domains (presentation mechanisms) → 09 scheduler/physics hardening (I/O cadence, stop
  granularity, 20x hard target) → 11 state/hash (hardened) → 13 replay incl. environment inputs
```

| Step | Exit criteria (in addition to the issue's Acceptance) |
|---|---|
| 03 | T-PROV-002; T-ISO-CROSS; T-ISO-HOME; T-ISO-TPL; discovery invariants unchanged; `doctor` reports the Godot binary hash, templates and the Playwright pin |
| 04 | strict schema compile; T-REG-INT64 incl. range and `"-0"`; T-ARCH-IMPORTS; the envelope carries the run id and the environment (load, memory, renderer); manifest schema has `hold_reasons`, `user_dirs`, `frame_loop_inventory`, rational quantum; replay header requires engine, rational quantum, `launch`, `display` |
| 05 | T-GW-ORPHAN (kill -9 of the gateway); lease-based admission across two gateways; child env allowlist test; native round trip p95 ≤ 20 ms; Web execution point is the runner's `_process` |
| 06 | generated help equals the registry; exit codes per ADR-0011 |
| 07 | T-ADP-ATTACH (incl. one game scene on Web, the two seeded start-up games); T-ADP-REATTACH; T-ADP-NAMES; T-ADP-CENSUS; T-ADP-DRIFT; T-ADP-SYMBOLS; T-RUN-EXIT; T-CLK-HOLD (`ticks_while_held = 0`, input-ends-hold); T-CLK-BARRIER; T-INPUT-GESTURE-AT-TICK; T-CLK-UNTIL; T-CLK-NODROP (game counter); T-PHY-STEP and T-EFS-LINT (the reference uses engine physics); T-LOOP-EQUIV v2 with a failing control per inventoried rule **and per hold**; 10 consecutive frames with IDs; 0 orphans; 0 real-dir writes. Native required; Web (07b) passes — incl. Web round trip p95 ≤ 80 ms, T-WEB-CAPTURE, T-WEB-PACKDIFF and T-WEB-CACHE — or is reported as an open gate, never as passed |

The vertical-slice metrics in ARCHITECTURE §10 that need later mechanisms are assigned here: the
hard 20x target and T-CLK-RATE hardening → Step 09; native-vs-Web hash equality → Step 19;
replay-based equivalence beyond T-LOOP-EQUIV → Step 13.

## 3. Blocked-work rule

If a step is blocked: the issue stays open, the blocker and its evidence are recorded in the
issue and in the State column here, and only work that cannot invalidate the blocked gate
proceeds (for example Studio-only tooling while a game pilot waits). Nothing is reported as
complete on the strength of a later step.

## 4. Quadrillion Corn migration blockers (rechecked at Step 00, to be rechecked at Step 27)

These three issues were OPEN at planning time and are still OPEN at `427335f8`. They are not
inherited as passed. Detail and source quotes: `architecture/audit/quadrillion-corn.md` §13.

| Issue | State at Step 00 | Blocks Studio migration? |
|---|---|---|
| [#188](https://github.com/7bvcxz/gamo/issues/188) Step 20 — asset integration / art quality | open, partial | See AUDIT §6 — assessed per gap, not per issue |
| [#192](https://github.com/7bvcxz/gamo/issues/192) Step 24 — spectacle, balance, visual gate | open, partial | idem |
| [#193](https://github.com/7bvcxz/gamo/issues/193) Step 25 — fixed-grid asset pack | open, partial | idem |

Studio-only steps (00–26) do not depend on them. Steps 27–28 do: before migration each
remaining acceptance item is either completed under its own issue or recorded as a
limitation that is independent of the adapter, clock and save work.

## 5. Measurable goals (baseline → target)

Baselines come from `BASELINES.md` and carry its labels (measured in Step 00, or historical);
targets are commitments to measure, and a target that the hardware cannot sustain is reported as
a limitation, never as met. **What was reached, with a verdict for each: `FINAL_AUDIT.md` §2.3** (Step 32).
The last column names the steps that built it.

| # | Area | Baseline at Step 00 | Target | Verified in |
|---|---|---|---|---|
| S1 | Speed | Corn full playability gate: **7,156 s (119 min)** wall for 20 entries (headless unit run, deploy check, 18 browser runs), everything at 1x. *Historical*: run 2026-12-14 04:23 UTC on the pre-commit tree, not isolated, load 8.7 at start. To be re-measured isolated at Step 27 | Logic/progression suites driven at exact-tick ≥10x effective on the same hardware; visual suites stay at 1x/step. Report requested vs effective speed | 19, 28 |
| S2 | Speed | A 30 Hz game at 20x needs 600 ticks/s; Corn's frame loop caps at 8 ticks/frame and drops the rest (audit) | 600 ticks/s measured on the reference with 0 dropped QA ticks, or an explicit measured limit | 09, 19 |
| S3 | Speed | Reproducing a defect = re-running a 2–17 min browser suite and hoping for the same timing | One command replays a recorded run to the failing tick | 13, 21 |
| Q1 | Quality | Visual claims are checked by per-game ad-hoc frame recorders (Corn `visual_lib.mjs`, Momonium anchors) | Every visual claim cites ≥10 consecutive real frames with run/tick/frame IDs and hashes | 14, 16 |
| Q2 | Quality | At least one shipped check validated a result with the function that produced it (LESSONS L-10) | Landmark/anchor checks are independent of placement code; seeded misregistration fails | 16, 21 |
| R1 | Reliability | 3 Corn suites reported failing under load and passing alone (`play_equipment`, `play_upgrades`, `step07star`: #191, #192, #193); Fun Lab checkpoint 125 pass / 7 fail / 39 skip → the 7 pass on rerun (#124) | In Studio-owned suites: 0 assertions on a wall-time band where the claim is about game time; every quarantined test has an owner and an expiry; a rerun is reported beside the first result, 0 silent retries | 19, 21 |
| R2 | Reliability | Game tests write to the real `user://` of the developer unless each suite remembers to isolate | 0 writes outside a per-run namespace (enforced, not remembered) | 03, 05, 12 |
| A1 | Autonomy | Capabilities are reachable only through per-game surfaces of four kinds: 3 call-shaped Web bridges (Momonium, Popcorn, Windup; `dev_*` gated), 3 state-string publishers (Corn with a `?qa=fixture` command string, Bubble, Snowball), debug keys (Motorio F-keys), and tool scripts | 100% of public Studio actions map to a registry command (coverage check fails otherwise); CLI/Editor/MCP parity | 04, 06, 23, 25 |
| A2 | Autonomy | Independent review depends on the developer remembering to ask | Developers cannot approve their own gate; reviewer identity/context recorded | 20 |
| M1 | Maintenance | No shared code between games: the headless runner framework exists as 4 copies plus 2 other styles; Playwright is resolved 4 different ways (`AUDIT.md` F10) | Exactly 1 SDK version pinned per adopted game; no shared gameplay base class; each adopted game still exports with no Studio service running and an unchanged pack hash for unchanged source | 07, 26, 27–30 |
| M2 | Maintenance | Deploy discovery = "top-level folder with project.godot" | Unchanged; Studio never adds a top-level `project.godot`; verified by test | 03, 26 |

Priority order when goals conflict: correctness of evidence → no regression in existing games
(saves, exports, 1x behaviour) → determinism and exact ticks → developer/agent speed → breadth
of editor surface.

## 6. Global contract (applies to every step; source: #196)

1. **Command First.** Every supported action and setting is a typed registry command with
   input/output schema, structured result and retrievable artifacts. CLI, Web Editor and MCP
   call the same gateway. No GUI-only action.
2. **Explicit time domains.** Game time (integer ticks), presentation time, wall/operational
   time. `Engine.time_scale` alone is never the answer.
3. **Exact ticks in QA.** Accelerated QA never silently drops ticks or bypasses gameplay
   rules; it reports requested and effective speed, debt and drops.
4. **1x/10x/20x equivalence** is measured at matched ticks, with exact equality for discrete
   authoritative state and declared tolerances elsewhere.
5. **Capability-based adapters.** A game declares what it supports; unsupported is an honest
   answer; no game is forced into a generic gameplay engine.
6. **Immutable evidence and independent QA.** Real runtime, real frames, hashes; self-review
   is never called independent.
7. **Scoped writes and isolated saves.** No production save touched; no external deployment,
   spending, credential exposure or HeyDive registration without authorization.
8. **Root rules apply** (`AGENTS.md`): relevant files only, no force-push, verify before push (how much, and when: its "검증의 박자"),
   Korean completion report on the exact issue, close only when acceptance is verified.
9. **Autonomy with a record.** Reversible decisions need no routine human approval; each is
   logged as a draft or an ADR. Unresolved `[질문]` items in a game's design documents,
   irreversible actions and safety blockers are honoured, not decided.
10. **Test-first, with negatives.** Real runtime or browser evidence; a test that must fail for
    every gate; "unsupported" reported honestly instead of approximated.
11. **Independent review before closing.** A reviewer in a separate context gets the
    requirements and the artifacts, not the author's conclusions. If no separate reviewer is
    available the gate is reported unmet. Self-review is never called independent.
12. **Bounded work.** No huge unbounded tasks, no unrelated refactors, no Studio public release
    and no HeyDive registration by default. `Progress.md`, `TESTS.md` and this file are updated
    in the step's own commit.

## 7. Checkpoint log

| Date | Step | Commit | Result |
|---|---|---|---|
| 2026-12-14 | 00 | `a9fff4c7` | Audit, baselines, capability matrix, lessons, risks, roadmap; reviewed twice by a separate agent context (pass 1: 2 blocker, 12 major, 12 minor; pass 2: acceptance met with non-blocking residuals, 1 major and 13 minor new). Resolution status per finding, including what stays partly or open: `REVIEW_STEP00.md` |
| 2026-12-14 | 01–02 | freeze commit | Architecture, 14 ADRs, clock and adapter contracts, spikes; Step 01 review (1 blocker), Step 02 challenge (7 blockers, 9 high), re-review (2 blockers), delta re-check: freeze may proceed |
| 2026-12-14 | 03 | `3f3cecc2`, `e2f7c464` | Workspace, toolchain, discovery, isolation, reference sandbox; review 1 blocker / 3 high, delta: met after corrections |
