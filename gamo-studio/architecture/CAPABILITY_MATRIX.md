# GAMO Studio — Capability Matrix (Step 00 baseline)

What each project has today, and what level a Studio adapter can honestly be expected to reach.
Audited commit `427335f8`. Sources: the appendix named in the last column (each cell there cites
`path:line`), `baseline-data/census.tsv`, and `BASELINES.md` for anything marked *measured*.

Legend — **●** present and usable as is · **◐** present with the stated gap · **○** absent ·
**—** not applicable. Appendix shorthand: QC = `audit/quadrillion-corn.md`, MO = `audit/motorio.md`,
MM = `audit/momonium.md` (Fun Lab: §15), PW = `audit/popcorn-glory-and-windup.md`
(A = Popcorn, B = Windup), SI = `audit/small-games-and-infrastructure.md`.

How to trace a cell: the Source column names an appendix section; that section carries the
`path:line`. It is two hops, on purpose (one place to correct). Where the column says
"AUDIT Fn", the finding in `AUDIT.md` lists the code lines directly. Cells are read from code
unless marked *measured*; the appendices were corrected after review (their Errata sections).

## 1. What exists today — the six larger projects

| Capability | quadrillion-corn | motorio | momonium | Fun Lab | popcorn-glory | windup | Source |
|---|---|---|---|---|---|---|---|
| Authoritative state apart from views | ● `Sim` | ◐ split over `Sim`, `Main`, `PlayerActor` | ● `Simulation` (layering tested) | ◐ experiment = rules + drawing | ● `PopRules` | ● `Atelier` | QC§2, MO§2, MM§2/§15, PW A2/B2 |
| Game time unit | integer ticks, 30 Hz | float, engine frame delta | integer ms, event heap | float seconds | integer ms (flow in 50 ms steps) | float seconds | AUDIT F2 |
| Rules independent of step size | ● (fixed tick) | ○ overflow-dropping timers | ● tested at 16/17/1000/95000 ms | ○ | ● tested at 3/16/17/50/1000 ms (one inferred edge) | ○ rules integrate with the given `dt`; held turns lost at coarse steps (INFERRED) | QC§3.2, MO§3.3, MM§3.1, PW A3/B3 |
| Frame driver | wall-usec accumulator, cap 8, drops | `_process(delta)` + `_physics_process` | float remainder × `time_scale`, 0.5 s frame cap | `min(delta, 0.25) × time_scale` | delta, wall on a hitch, 1 s cap | delta in ≤0.25 s sub-steps | AUDIT F2 |
| Acceleration / stepping seam today | ◐ headless `Sim.step()` only | ◐ `Engine.time_scale` 1/4/10 (inexact); harness steps with fixed `dt` | ● `dev_advance_ms`, `advance_ms` | ◐ `dev_time_scale` ≤ 10, `dev_advance` | ● `dev_advance` (`clock.add_ms`) | ◐ `dev_advance` (coarse steps) | AUDIT F6 |
| Engine physics bodies / areas | — none | — none | — none | — none | — none | — none | census (0 call sites) |
| Rule RNG | — none | ◐ 3 seeded streams, state **not** saved | ● 1 seeded stream, state saved | ◐ fixed seeds (literal or computed), not saved; the audio RNG is never seeded | ● 6 seeded streams, states saved | — none | QC§5, MO§5, MM§5/§15, PW A5/B5 |
| Command choke point | ◐ `Sim` calls return a result (`buy`, `buy_tool`, `equip`, `unequip`, `learn`, `forget` → bool; `respec` → int); the `Main._on_*` handlers the HUD uses return void and discard it | ○ 56 raw key branches in `Main.gd` (◐ `tools/agent/body.gd` verbs) | ◐ `sim.execute`, 23 types; some mutations bypass it | ○ one button + raw taps | ● `rules.execute` behind `on_command` | ◐ `press/release/…`, results synthesised | AUDIT F7 |
| Remote bridge | ◐ Web only: `window.__qc` state + `?qa=fixture` string, no ack | ○ | ◐ Web only: `call(name, json)`, 76 untyped queries | ◐ `window.funlab`, read/dev split, also headless | ◐ `window.popcorn.call` | ◐ `window.windup.call` | AUDIT F7 |
| State read-out | ● `snapshot()` + `Debug.block()` schema 1 | ◐ `to_save`, `machine_debug` (no transport) | ● `sim.snapshot()`, 49 read queries | ● `state()`, `LabSession` | ● `state()`, `debug_state` | ● `state()` | appendices §7 |
| Events stamped in game time | ● events carry their tick | ◐ signals + play log (speed-dependent) | ◐ bus has no seq or time | ● session lines in active ms | ● `{t, type, data}` | ◐ `t` rounded; inputs/refusals missing | appendices §7 |
| Player save | ● JSON schema 12, atomic, migrations 1–12 | ◐ ConfigFile schema 13, 31 slots, direct write | ● schema 3, checksum, `.tmp/.bak` | ○ (one record in localStorage) | ● checksummed, factory + stand only | ◐ normalising restore | AUDIT F8 |
| Save usable as an exact snapshot | ○ transients dropped | ○ lossy (ore, RNG, transients) | ◐ world only | ○ | ◐ at quiescent points only | ○ | AUDIT F8 |
| Storage isolation built into tests | ◐ `QC_NO_SAVE` (settings not covered) | ○ suite wipes real saves | ◐ deletes save + `.bak`; worktree trick | — nothing to isolate | ◐ save prefix, `?seed` | ○ suite rewrites the real save (path is injectable) | AUDIT F9 |
| Headless suite (*measured* pass by the game's own rule, isolated) | ● 36 files | ● 163 files (84–87 logs leak at exit, 3 files log engine errors — counted, not judged) | ● 891 cases | ● 163 cases | ● 354 cases | ● 75 cases + smoke | BASELINES §2 |
| Browser suite | ● 18 browser runs in the gate (+ unit + deploy check = 20 entries) | ○ none committed | ● 83 Playwright specs | ● 16 specs × 3 projects | ● 50 specs | ● | appendices §10 |
| Consecutive-frame visual harness | ● `visual_lib.mjs` (frame IDs in the render task) | ○ (capture tools, not sequences) | ◐ frame hold + anchor E2E | ○ | ◐ renderer-based sprite audit | ◐ window recording | appendices §10 |
| Audio output measured as signal | ◐ `audio.mjs` | ◐ audio scene report (levels) | ● AudioWorklet tap | ● onset timing | ● tap, peaks, RMS | ◐ footage with sound | appendices §9–10 |
| Legal-play bot | ● `play.mjs`, `EconomyBot` | ● `tools/agent` (mind/body/nav) | ● `AutoPlayer`, pace bot | ◐ scripted players | ● `tools/sim` | ◐ smoke run | appendices §10 |
| Blind-play harness | ○ | ○ | ● `tools/blind_playtest` | ○ | ● `tools/blind` | ● `tools/blind`, sandboxed, independent rater | PW, MM §10 |
| CI | ○ | ○ | ● | ● | ● (+ weekly) | ● | SI B8 |
| Deploy shape | runner | runner | runner + splash | own page | own page, no runner | runner + variants | SI B3 |
| Balance data form | GDScript `const` | GDScript `const` | JSON | in code | JSON | JSON + variants | appendices §2 |

## 2. What exists today — the five small projects

| Capability | bubble-wrap-empire | snowball-relay | gunslinger | looproom | nowhere | Source |
|---|---|---|---|---|---|---|
| State owner | ● pure `Sim.gd` | ● pure `Sim.gd` | ○ all in `Main.gd` | ○ `Main.gd` + static rooms | ○ `Main.gd` + `Player.gd` | SI A0 |
| Clock | frame delta clamped 0.1 s, sliced 0.05 s | same | frame delta **and wall-clock ms** | frame delta, unclamped | frame delta | SI A0 |
| Rule RNG | ● seeded | ● seeded | ○ unseeded | — none | ○ unseeded | SI A0 |
| Save | ○ | ○ | ○ | ○ | ○ | SI A0 |
| State bridge | ◐ `window.__bubble` JSON string | ◐ `window.__snow` | ○ | ○ | ○ | SI A1–A2 |
| Headless tests (*measured*) | ● 1 file passes | ● 1 file passes | ● 7 files pass | ● 10 files pass | ○ none | BASELINES §2 |
| Browser scripts | ● 10 files | ● 9 files | ○ | ○ | ○ | SI A0 |
| Lifecycle | POC, "Iterate", no human verdict | same | finished POC, idle | finished POC, idle | first prototype | SI A0, A3 |
| Tracked `.godot/` files | no | no | **yes (9)** | **yes (17)** | no | SI B12 H9; *measured* in `tree_writes.txt` |

## 3. Expected level under a Studio adapter

> Superseded in part (Step 02 freeze, C-10): the "Presentation equivalence when accelerated"
> column reflects the Step 00 view. The requirement is now CLOCK_CONTRACT §7 — presentation bound to
> game time must have equal logical state at equal ticks at every speed (T-PRES-PHASE), with the
> unsupported remainder declared per adapter. The cells below are the *current* expectation before
> that work, not the target.

Levels as defined by the roadmap: **exact** (deterministic, same build and platform) ·
**tolerance** (measured tolerance, reasons stated) · **unsupported** (honest refusal). These are
expectations derived from reading code; Steps 19 and 27–30 replace them with measurements.

| Game | Exact-tick 10x/20x of the rules | Command replay | Snapshot / restore | Presentation equivalence when accelerated | Main work the adapter needs |
|---|---|---|---|---|---|
| quadrillion-corn | **exact** once the driver seam exists; today's driver tops out at 8 × fps ticks/s and drops | exact per platform from a fresh `Sim` (recorder to build) | adapter field capture (save is lossy) | unsupported → evidence in slow/step mode | clock strategy seam in `Main.gd`, tick-addressed command queue, transport, presentation-clock shim |
| motorio | **exact at a pinned `dt` (1/60 s)**, unproven; tolerance across `dt`; `time_scale` 20x unsupported | exact at pinned `dt` via `touch_direction` (unproven) | adapter capture incl. 3 RNG states; save is lossy | tolerance (HUD wall pulses, FX callbacks) | disable own processing and step both callbacks; pin `dt`; snapshot; storage sandbox; legal/fixture split |
| momonium | **exact**; one call site (`main.gd:1051`) | exact, not built; bypassing mutations must be journalled | world exact via `save_state/from_save`; presentation unsupported | tolerance (rigs on real delta, wall gaps) | clock provider, non-Web transport, query manifest, adapter outside the reloading scene |
| Fun Lab | **tolerance** (dt-chunk dependent) | tolerance | unsupported (no restore) | tolerance | only if the owner decides its future (decision memo unapproved) |
| popcorn-glory | **exact** in a fixed quantum via `clock.add_ms` | exact for A/B/C; factory needs command payloads journalled | exact at quiescent points; mid-hold unsupported without additions | unsupported when accelerated; feel/latency gates are 1x wall-clock only | "studio" pause reason, one bridge arm for commands, journal, adapter under `tools/` |
| windup | **exact at one fixed tick** (N × `advance(1/60)`); tolerance across step sizes | exact from an adapter journal; unsupported from telemetry | adapter field capture (save normalises) | state exact (views run on game time); pixels tolerance; audio must be gated | fixed-tick stepping, ignore focus pause, press/release bridge arms, path redirect |
| bubble-wrap-empire, snowball-relay | **exact** by calling `sim.step` N times (delta clamp defeats scaling) | likely exact (seeded, event queue) | serialise live objects (no save exists) | tolerance | small; good early fixtures for the adapter contract |
| gunslinger | tolerance; needs an injected clock (reactions judged on wall ms) | unsupported as is | none | — | document as archived unless revived |
| looproom | possible (no RNG) | possible | none | — | document as archived unless revived |
| nowhere | unsupported | unsupported | none | — | document as archived |

Cross-platform (native ↔ Web/wasm) equality is **unverified for every game**; treat as tolerance
until Step 19 measures it.

## 4. Existing tests Studio can reuse, and how

"Reuse" here means: run unchanged, through a Studio launcher that supplies isolation and records
the environment. All headless rows were run that way in this step and passed (`BASELINES.md` §2).

| Asset | Reuse as | Condition |
|---|---|---|
| Every game's headless suite (`tests/run.sh`, `tools/check.sh`, per-file `test_*.gd`) | The per-game **regression gate** after any adapter change | Private `XDG_DATA_HOME`/`XDG_CONFIG_HOME` per run (shown sufficient); detached worktree for gunslinger/looproom |
| Corn `tests/playability_gate.sh` (unit + deploy check + 18 browser runs; 7,156 s in the last, historical run) | Corn's 1x acceptance gate for Steps 27–28; the reference for goal S1 | Run alone, isolated (it writes to the real user dir as shipped); record load |
| Momonium / Popcorn / Windup Playwright suites | 1x browser regression for Step 30 | Their own `npm ci`; not in CI today |
| Corn `run.sh --selftest`, `tests/fixtures/bad_*.gd` | Template for "every gate has a must-fail control" | — |
| Chunk-independence tests (Momonium, Popcorn) | Seed of the Step 19 equivalence suite for those games | Add the Studio quantum to the cut list |
| Corn `visual_lib.mjs` recorder | Core of Step 14 consecutive-frame capture | Generalise the per-game frame hook |
| `audio_tap.mjs`, `onset.mjs` | Step 21 audio signal gate | — |
| `motorio/tools/agent/body.gd` | Starting vocabulary for Motorio's legal commands and the stepping pattern | Split legal vs fixture; replace three direct writes |
| Corn `tools/qa/stress18.gd`, Momonium `tools/bench` | Long-horizon and hash-stability precedents | Hash must become canonical (RISKS R-09) |
| Wrappers `momonium|windup|popcorn-glory/tools/deploy.sh` guards | Step 26 release gate checks | Wrap, do not replace |
| Release verification tools: `momonium/tools/verify_pages.sh`, `verify_release.sh`, `check_release.py`; `quadrillion-corn/tests/e2e/deploy_check.mjs`; `windup/tools/verify.sh` | Step 26: "the published pack is the built pack", pack contents, public version check | Read their assumptions first (each is written for one game's deploy shape) |

Not reusable as proof (useful as scenarios only): direct handler calls standing in for input
(history H-052, H-055), suites whose setup helper pre-solves the bug (H-059), and anything timed
in wall seconds where the claim is about game time (H-024, H-033).

Reuse caveats found while reading the tests (read from code, not executed):
- Windup's "corrupt saves start fresh" robustness test corrupts `user://windup_save.json` while
  the scene it starts loads `user://windup_save_c.json`, so it does not exercise the corrupt path
  (`audit/popcorn-glory-and-windup.md`, Errata).
- Motorio's `test_assembler.gd` and `test_wire.gd` print their own precondition error ("this
  file assumes the base is at the origin") and still exit 0 (`BASELINES.md` §2).
- The Fun Lab and Windup browser suites run on a `node_modules` symlink into Momonium's install
  (`momonium/experiments/tools/e2e.sh:9-11`, `windup/tools/e2e.sh:12-15`): three projects depend
  on one install.
