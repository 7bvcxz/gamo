# GAMO Studio — Progress

One entry per step: what was done, how it was verified, what is next. Newest first.
Order, dependencies and gates: `architecture/ROADMAP.md`.

## Step 01 — Master Architecture, Capability Model and ADRs (#197) — 2026-12-14

**Done**
- `architecture/ARCHITECTURE.md`: principles traced to audit findings, package layout, dependency
  DAG, data ownership, runtime and adapter contract, wire protocol, command model, time model
  (domains, speeds, modes, inputs/events, determinism limits), trust boundaries, non-goals,
  earliest vertical slice with metrics, spikes, a command sequence, unresolved choices Q1–Q8.
- `architecture/adr/0001…0012` (status `proposed`; frozen by the Step 02 gate).
- `architecture/TRACEABILITY.md`: 17 owner requirements and the global contract mapped to
  components and reserved test IDs; gaps listed.

**Verified (spike S1, throwaway, evidence in `~/Workspace/gamo-studio-artifacts/step01/spike01/`)**
- An unmodified game runs with a Studio runner script outside the project as its main loop;
  outside scripts load by absolute path; the game's autoload and main scene come up; TCP loopback
  to a Node server works; the runner disabled Corn's driver and stepped 600 ticks in 10.7 ms
  headless / 11.5 ms rendered; three consecutive rendered frames were captured under Xvfb.

**Not verified**: the Web QA path (Q1), scheduler behaviour under a slow renderer (Q3), physics
determinism (Q5), shadow copy cost (Q6) — Step 02 spikes.

**Next**: Step 02 (#198) independent architecture challenge and design-freeze gate.

## Step 00 — Master Roadmap, Repository Audit and Evidence-Based Baseline (#196) — 2026-12-14

Closed with commit `a9fff4c7`; report: https://github.com/7bvcxz/gamo/issues/196#issuecomment-7699384950

**Done**
- Inventory of every Godot project in the checkout (11) and the two document-only folders.
- Six read-only audits: `architecture/audit/` (Corn, Motorio, Momonium + Fun Lab, Popcorn + Windup,
  small games + shared infrastructure — these five cite `path:line`; and a defect history of 70
  cases citing issue numbers and `AGENTS.md` phrases).
- Synthesis and decisions: `architecture/AUDIT.md` (14 findings, reuse classification, Corn open
  issues assessed per gap, non-goals), `CAPABILITY_MATRIX.md`, `LESSONS.md`, `RISKS.md`,
  `ROADMAP.md`, `SUMMARY_KO.md`.
- Measurement tools under `tools/audit/`: `baseline.sh`, `export_baseline.sh`, `census.sh`,
  `web_smoke.mjs`, and two selftests (`baseline_selftest.sh`, `web_smoke_selftest.sh`).

**Verified (measured at `427335f8`, isolated `user://`, detached worktree)**
- Import ×2 + editor load: 33/33. Headless suites: 10/10 projects pass by their own rule
  (nowhere has none), in two runs. Real user dirs: 0 files changed (tool), 0 files or
  directories changed (reviewer's check, covers deletions).
- Baseline inventory, not a failure: Motorio 84–87 test logs leak at exit; three of its files log
  engine errors, two of them their own violated precondition (`architecture/BASELINES.md` §2).
- Web export from source: 22/22; 6 of 11 packs equal the committed pack.
- Web builds in `docs/`: 11/11 start the engine and draw; 0 console/page errors; the smoke
  verdict fails on four deliberately broken builds; the baseline verdict fails on a deleted or
  modified real file and on a mistyped project name.
- Ten load-bearing claims of the appendices re-read against source by the synthesis author.

**Review**
- By a separate agent context (same model, launched by the author session):
  `architecture/REVIEW_STEP00.md`. 2 blocker, 12 major, 12 minor findings; 346 appendix claims
  sampled, 46 wrong. Both blockers and ten of the twelve majors corrected in full, two majors
  (R-6, R-7) in part with the residual stated: tools fixed and re-run, appendices corrected
  (70 changes, Errata per file), synthesis re-issued after the measurements.
- Second pass by the same reviewer: acceptance "met, with non-blocking residuals"; 1 major and
  13 minor new findings, addressed afterwards and **not** re-reviewed (Part A2 of the review file).
- The first draft of this entry claimed the review before it existed. It should not have.

**Not done / not measured**
- No game's browser suite was run in this step. Corn's gate result (20/20, 7,156 s) is
  historical: same day, pre-commit tree, not isolated.
- No native run with a renderer, no memory or frame-time figure, no Android check.
- Claims marked INFERRED in the appendices are unexecuted.
- Native ↔ Web result equality: unverified for every game.

**Decisions recorded**
- Studio never has `gamo-studio/project.godot`; Studio-owned Godot projects go at depth 3.
- Bulk artifacts live outside the repository (`~/Workspace/gamo-studio-artifacts/`), cited by hash.
- No game file, `docs/` file or deployment was changed.
- Two worktrees were created and are kept: `~/Workspace/gamo-studio-wt` (branch `studio-work`)
  and `~/Workspace/gamo-studio-baseline` (detached at `427335f8`, measurements only; it holds four
  modified tracked `.godot` cache files in gunslinger and looproom, by design never committed).

**Next**
- Step 01 (#197): architecture, capability model, ADRs — derived from `AUDIT.md` §3 and §9.

### Checkpoint
```
Current objective: Step 01 master architecture (design only, throwaway spikes allowed)
Completed: Step 00 audit, baselines, matrix, lessons, risks, roadmap
Important decisions: integer-tick clock owned by Studio with per-game quantum; no Engine.time_scale;
  no attach mechanism that needs an out-of-tree include or an autoload in every game (per-game
  choice is OPEN for Step 01; Corn already has an autoload); snapshot != save; evidence in slow/step mode
Files changed: gamo-studio/** only
Tests run: tools/audit baseline x2 (10/10 suites, 0 real-dir writes), export x2 (22/22), web smoke (11/11), both selftests, census
Known failures / blockers: none for Step 01. Corn #188/#192/#193 stay open (gate for Step 27)
Next actions: read #197 again; ADRs for clock, commands, transport, SDK packaging, state hash
```
