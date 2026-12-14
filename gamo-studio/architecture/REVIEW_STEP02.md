# GAMO Studio Step 02 — Architecture challenge, re-review and resolution

- **Part A** — author's resolution: see `DECISIONS.md` ("Findings of the Step 02 challenge →
  resolution"), which maps every finding C-1…C-31 to the document and test that resolves it.
- **Part B** — the re-review of the resolutions by a fresh separate context, and its delta re-check
  of the corrections (both unedited).
- **Part C** — the challenger's report, unedited (SHA-256 of the original `cd288ebbf17c525b7749aaef4bd414bd2e99578b36ecad538a1d867d210d5708`).

The challenger was a separate agent context (same model family, launched and briefed by the author
session with the original requirements, the audit, the design and the spike archive). It re-ran
four spikes itself. Verdict: "Freeze may proceed after BLOCKERs are fixed" (7 BLOCKER, 9 HIGH,
12 MEDIUM, 3 LOW); "no finding requires abandoning the chosen architecture".

## Part B — Re-review and delta re-check (unedited)

A fresh separate context (same model family, launched by the designer's session) reviewed the
resolutions of C-1…C-16: verdict "freeze may not proceed" (2 BLOCKER, 3 HIGH, 9 MEDIUM, 2 LOW new
findings N-1…N-16, two of them measured with its own Godot probes). After the corrections in
`dc82a133` the same context re-checked only the changed paragraphs: verdict "freeze may proceed
after listed non-blocking corrections", applied in the closure commit (DECISIONS.md, last section).

### B.1 Re-review report (SHA-256 `a7068e33364b7af2ec283269da00e40ad2b37443b7163ba0ad89d9147792600d`)

# GAMO Studio Step 02 — Re-review of the challenge resolutions (Part B candidate)

Design under review: `gamo-studio/architecture/` at **HEAD `508a8ba0`** (branch `studio-work`,
worktree `/home/merti/Workspace/gamo-studio-wt`), diff `0416b5ab..508a8ba0`. Yardstick:
`REVIEW_STEP02.md` Part C §6 (C-1…C-16) and §7 (E1–E10). Date 2026-12-14.

## 0. Reviewer statement

- **Who.** A fresh agent context, same model family (Claude Opus 5.5) as the designer and the
  challenger. The designer's session launched it, with a brief naming the files to read. It is a
  separate context, not an independent party; blind spots shared with both are likely.
- **What I read.** `REVIEW_STEP02.md` (Part C in full), `DECISIONS.md`, `CLOCK_CONTRACT.md`,
  `ADAPTER_CONTRACT.md`, the full diff `0416b5ab..508a8ba0` (ARCHITECTURE, ADR addenda 0002/0003/
  0005/0006/0008/0010/0014, ROADMAP §1–§2, SPIKES, RISKS, THREAT_MODEL, CAPABILITY_MATRIX §3,
  TRACEABILITY, envelope schema), ARCH §6.2/§8/§10, ADR README/0005 body, TESTS.md, issue #198 (`gh`,
  read-only). Game source for fact checks: Corn `Main.gd`, `Hud.gd`, `Defs.gd`; Momonium
  `src/app/main.gd`; Windup `src/app/main.gd`; Popcorn `app/main.gd`, `app/frame.gd`;
  `deploy-web.sh`. Archive: every text file in `step01/spike01/`, `step02/` and
  `step02/review02_runs/`, two S2b PNGs.
- **What I ran** (all in `…/scratchpad/review02b/probes/`, every Godot process with
  `XDG_DATA_HOME/CONFIG/CACHE` inside scratch; one job at a time; load 0.4–1.1, 19 GB available,
  swap full as during the challenge). Outputs and scripts hashed in `probes/SHA256SUMS`.
  1. `sha256sum -c` of all three archive lists: 9 + 96 + 70 entries OK.
  2. **S2c re-run from `step02/physics/` alone** (README commands): digests `8f26bb0a…/435a59ba…/
     4dfc790b…` identical in fixed-fps ×2, fixed-fps + stall, realtime (`s2c_rerun.txt`).
  3. **Attach probe** (`attach_out.txt`): SceneTree runner adds a main scene with
     `PROCESS_MODE_DISABLED`; counts what still runs.
  4. **Web-path probe** (`webpath_out.txt`): `run/main_loop_type` set, no `--script` (the startup
     path of an exported QA build), with and without an S2a-style runner adding its own scene.
  5. **Engine-fixed-step gating probe** (`efs_gating_out.txt`): `--fixed-fps 60`, SceneTree runner
     gating `paused` from `_process` or `_physics_process`; a rule split across `_process` and
     `_physics_process`, a `PROCESS_MODE_ALWAYS` node, default and pausable `SceneTreeTimer`s.
  6. **Barrier probe** (`barrier_out.txt`): a rule calls `reload_current_scene.call_deferred()`
     inside a batch; frames until `scene_changed`.
  7. **API probe** (`api_out.txt`): ClassDB check of every engine API named in CLOCK §7.
- **What I could not verify.** S1, S1f, S2a and S2b were not re-run (Corn/Momonium imports and
  Xvfb/Playwright runs; numbers checked against archived outputs only). Nothing on the Web was
  run: the Web-path finding (N-5) is measured natively on the same engine startup path and
  inferred for Web. Rendered (non-headless) `--fixed-fps` pacing, shader `TIME` and AudioServer
  behaviour under gating are inferred from engine design, not measured. Android, MCP: not touched.
- **What I modified.** Nothing outside `…/scratchpad/review02b/`. No git, GitHub or artifact write.
- **Worktree state.** HEAD is what I reviewed. The worktree also holds **uncommitted** edits to
  `contracts/*.schema.json` (+658 lines), `adr/0004`, `README.md`, `.gitignore`, and untracked
  Step 03/04 code, some modified 14:09–14:13 UTC — after the resolution commit `ecdbc71f`
  (14:08:41). None of that is reviewed here (see N-11).

## 1. Summary

The designer did most of what the challenger asked, and two new normative files make the clock
and adapter semantics far more precise. But two BLOCKER resolutions are themselves wrong, and
probes found new defects in mechanisms nobody had measured:

- **C-3's attach mechanism is false as written** (measured): `PROCESS_MODE_DISABLED` on the main
  scene does not stop explicitly-moded nodes, a game that sets its own mode in `_ready` (Popcorn
  does, `popcorn-glory/app/main.gd:48`), deferred calls, `await` continuations or default
  `SceneTreeTimer`s; and on the Web QA path the engine, not the runner, adds the main scene.
- **T-LOOP-EQUIV v2 requires a failing control per hold that cannot fail** under its own pass rule
  (equal observations at equal ticks; tick-addressed environment inputs), and the challenger's
  `ticks_while_held` counter, which would make it observable, was dropped.
- **Engine-fixed-step pause gating leaks** (measured): `PROCESS_MODE_ALWAYS` nodes and default
  `SceneTreeTimer`s advance on gated frames, so CLOCK §7's "all engine-time consumers are bound
  automatically" is false and the eligibility lint is incomplete.
- **Spike S2a ran two game instances** (measured on the same startup path): its "take_clock
  disabled Corn's driver" holds for one of them only.

Counts: C-1…C-16 → RESOLVED 5, RESOLVED-BUT-WRONG 3, PARTLY 8, NOT RESOLVED 0. E1–E10 → met 3
(E5, E9, E10 literally), partly/not met 7. New findings: 2 BLOCKER, 3 HIGH, 9 MEDIUM, 2 LOW.

**Verdict: freeze may not proceed** — the corrections are text-level and none requires changing
the architecture, but E1 fails (a BLOCKER fix is wrong, another is unsatisfiable). §6 lists
exactly what unblocks.

## 2. Findings C-1 … C-16

| # | Verdict | Evidence (what is there / what is missing or wrong) |
|---|---|---|
| C-1 holds, anchor, debt | **PARTLY** | Present: `hold()` before each tick (CLOCK §3); manifest must list hold reasons (§3 text); re-basing on resume/speed change and voiding of debt with `debt_rebased_ticks` (§4); T-CLK-HOLD incl. seeded adapter and Corn portrait [07]/[28]; Step 07 exit row has T-CLK-HOLD. Missing: (a) `ticks_while_held: 0` from the required `held: {reasons, ticks_while_held}` was dropped — §3 reports `held: {reasons}` only (this is what breaks N-2); (b) `hold_reasons` is not in the committed `studio-manifest.schema.json` at HEAD (only in an uncommitted worktree edit); (c) ADR-0005:21 "Debt is never forgiven", ARCH §6.2 "carried, never discarded", ADR README title "debt never forgiven", TRACEABILITY U-05 "never forgiven … count = requested span" still state the rule C-1 said was wrong (precedence clause only); (d) input-vs-hold order undefined (N-7). |
| C-2 batches, barriers, flush, NODROP | **RESOLVED** (follow-ups N-6, N-8) | Split at input ticks + `Input.flush_buffered_events()` (§5, matches `gesture_buffer_probe.txt`); `step(n) -> {executed, barrier}` with the three barriers; adapter declares deferred paths (Momonium `main.gd:1160-1173`, verified); NODROP against the game's own counter and event stamps with seeded skip (§4). "One engine frame" is enough for a deferred reload: `scene_changed` fired in the same frame (`barrier_out.txt`). Tests T-CLK-BARRIER, T-INPUT-GESTURE-AT-TICK [07] and in Step 07 exit. Gaps: frame-scoped `just_pressed` inside a batch (N-8); barrier re-basing voids debt (N-6). |
| C-3 attach point | **RESOLVED-BUT-WRONG** | Refusal `clock_moved_before_attach`, post-`_ready` hash and T-ADP-ATTACH (5 launches, native+Web, seeded frame-5 runner) are right and in Step 07 exit. The mechanism is wrong (N-1, measured): DISABLED does not stop explicitly `PAUSABLE`/`ALWAYS` nodes (child processed 1,2,3), a game that sets its own mode in `_ready` (Popcorn pattern: main `_process` ran), deferred calls, `await process_frame` continuations, default `SceneTreeTimer`s (all ran by frame 2); "restores the scene's process mode" would overwrite a game's own mode; on the Web QA path the engine adds the main scene before `_initialize` (N-5). |
| C-4 engine-fixed-step | **PARTLY** | All seven semantics items present (CLOCK §6): eligibility lint, pause-gate pacing, `time.step n`, speed/pause through the gate, input at frame = tick, debt reporting, no mode switch; "adapter-stepped exact cannot step physics" stated; ADR-0006 updated; T-PHY-STEP, T-EFS-LINT tagged. Wrong/missing: gating leaks to `ALWAYS` nodes and default `SceneTreeTimer`s (measured, N-3) not covered by the lint or T-PHY-STEP; "the runner itself runs with `PROCESS_MODE_ALWAYS`" is a category error (the runner is a `SceneTree`; its `_process` runs regardless of pause — measured; the challenger's probe used a Node controller, `scripts/engine_fixed_step_controller.gd:13`); the reference-physics decision is left conditional ("if engine physics is in scope") although ROADMAP's own scope note says Step 09 physics can only be proven on the reference; THREAT T-08 still says "(`--fixed-fps` or adapter)". |
| C-5 T-LOOP-EQUIV v2 | **PARTLY** | Inventory with classes (ADAPTER §4), coverage, one control per rule, side-effect observations, dt-game substitute with stated gap or `unsupported` — all present. But: per-hold controls cannot fail (N-2, BLOCKER); the inventory is filtered to statements "that can affect state" and nothing checks the inventory against the code (N-4); the dt-game reference is called `realtime` though `--fixed-fps` runs unpaced (~170x, `engine_fixed_step_probe.txt`) (N-16). |
| C-6 Steps 03–07 graph | **PARTLY** | ROADMAP §2 graph and exit table adopted; ARCH §10 got a preface reassigning 20x → 09, native-vs-Web → 19. But the §10 body still says "≥ 20x, **hard** … missing it fails the slice", "on **both** runtimes", "its seeded-bypass control" (singular, v1), and p95 ≤ 20 ms is assigned to no step's exit (N-9). Step 07 row omits tests the contracts tag [07] (T-ADP-REATTACH/NAMES/DRIFT, T-RUN-EXIT, T-ADP-ACTION-UI, T-CLK-RATE provisional); CLOCK §5 tags T-CLK-UNTIL [07] while ROADMAP puts stop granularity in 09. |
| C-7 spike archive and claims | **PARTLY** | S2c project complete; **re-run by me from the archive alone: identical digests** (`s2c_rerun.txt`); S2b HUD claim withdrawn; S2c finding 3 corrected; challenger runs archived with hashes (70/70 OK). Missing: S1 `runner.gd:9` loads `sdk/helper.gd` but the archive is flat (not runnable as archived — flagged by the challenger, unfixed); no archived command record for S1f, S2b, S2a or the CCD control (commands live only in REVIEW §4 prose; CCD control has no project/command); SPIKES says the challenger re-ran "from the archived scripts" — it ran before `main.tscn` was archived and reconstructed it, so C-7's test (separate re-run of the *completed* archive) was not done until this review, and only for S2c; a third wrong claim found in S2a (N-5); wording issues (N-15). |
| C-8 provenance (HIGH) | **PARTLY** | ADAPTER §8 tuple covers every element the challenger listed; commit-sourced copy; skipped entries listed; manifest outside `res://`; T-PROV-002 [03, 05] in Step 03 exit. Missing: the replay-header changes (engine required, rational quantum, `launch`, `display`) are neither in the committed schema nor in any step's exit criteria; equal identity across worktrees needs argv/path normalisation that is not stated; identity lacks SDK/runner content hash, browser version (Web), rendering driver/display server (N-10). |
| C-9 project manifest, isolation (HIGH) | **RESOLVED** | ADAPTER §7 fields (user dirs incl. custom dir, presets/filters, deploy command, env knobs, Engine-meta keys), scan of every game's real dirs (fail only own game), private `HOME`, read-only templates; T-ISO-CROSS/HOME/TPL in Step 03 exit. |
| C-10 presentation (HIGH) | **RESOLVED-BUT-WRONG** (narrow) | Mechanisms per consumer, honest "verified in Step 10 or replaced", wall remainder declared `unsupported`, alpha defined, R-04 and CAPABILITY_MATRIX §3 superseded, T-PRES-PHASE/T-EVD-ALPHA [10]. Wrong: "`Tween` … `set_process_mode` manual" does not exist (`TweenProcessMode` = PHYSICS, IDLE — `api_out.txt`); "In engine-fixed-step mode all engine-time consumers are bound automatically" is false (measured, N-3); alpha formula is wrong under debt and undefined in `step` mode, where T-EVD-ALPHA runs (N-12); binding game-created tweens/timers needs game seams, unstated. Step mismatch: CLOCK §7/D-05 say Step 10, ROADMAP graph "08 clock domains (presentation mechanisms)". |
| C-11 environment inputs (HIGH) | **RESOLVED** | CLOCK §9: environment-input class with ticks, suppression or recording, replay re-injection, T-RPL-ENV [13]; ROADMAP graph "13 replay incl. environment inputs". Ordering against holds: N-7. |
| C-12 Web binding (HIGH) | **RESOLVED-BUT-WRONG** (narrow) | ADR-0003 addendum: enqueue-only callback, execution in `_process`, string ids, batched inputs, Web p95 ≤ 80 ms, capture spike before 07b, QA-vs-shipped check; Step 05 exit has the execution point. Wrong: T-WEB-PACKDIFF's allowed difference set cannot hold — Corn's shipped pack contains `.godot/global_script_class_cache.cfg` and `.godot/uid_cache.bin`, which adding `class_name GamoStudioRunner` and studio scripts must change (N-9b). T-WEB-PACKDIFF/CAPTURE are in no ROADMAP exit row. |
| C-13 gateway topology (HIGH) | **RESOLVED** (note) | One host lease for in-process and daemon, 10 s watchdog, PID-identity reaping, lease-owned browsers/HTTP, T-GW-ORPHAN (15 s, recycled PID) and two-gateway admission in Step 05 exit. Note: "aware of other Claude sessions" reduced to ADR-0008's memory check; non-Studio heavy jobs stay invisible to admission — state it. |
| C-14 drift (HIGH) | **PARTLY** | Pre-session check, `conformance: stale`/`NOT-MEASURED`, T-ADP-DRIFT [07] (in graph, not in the exit row). Missing: only replays and verdicts are labelled; ordinary `exact`/engine-fixed-step sessions (state, metrics, captures) on a stale adapter are not — the challenger required exact, replay and verdict commands. THREAT T-04 still "warning or refusal by policy". |
| C-15 release authority (HIGH) | **RESOLVED** | Open owner decision with deadline (before Step 27) and an interim rule (no seam pushes) in DECISIONS; R-41. Minor: ARCH §8 table still calls the record an "authorization"; T-REL-001 absent from TRACEABILITY. |
| C-16 pre-freeze Step 03 code (HIGH) | **PARTLY** | Not committed (E10 literally met). But Step 03 code kept being written after the resolution commit (`sessioncopy.mjs`, `lease.mjs`, `home.mjs`, isolation tests at 14:09–14:13 UTC), DECISIONS itself says "session copy rewritten to ADAPTER_CONTRACT §8" and cites "run size budget already in Step 03 tooling" for C-20, and 658 lines of uncommitted contract edits sit in the worktree. That is Step 03/04 work before the gate — what C-16 asked to stop (N-11). |

## 3. Exit criteria E1–E10

| # | Status | Reason |
|---|---|---|
| E1 C-1…C-7 fixed, test IDs, separate re-review | **NOT MET** | C-3 resolved-but-wrong; C-1, C-4, C-5, C-6, C-7 partly. TRACEABILITY rows C-14/C-15 added, but U-05 and C-12 still carry the v1 wording. This review is the re-review; the author did not self-verify (Part B "pending"). |
| E2 clock contract covers 8 items | **MET in form, 2 wrong** | Each item has a sentence and a test ID (holds §3, anchor/debt §4, splitting §5, flush §5, attach §2, engine-fixed-step §6, alpha §7, stop granularity §5). Attach (N-1) and alpha (N-12) are wrong; debt (N-6) is inconsistent. |
| E3 T-LOOP-EQUIV v2 | **PARTLY** | All five parts written; per-hold controls unsatisfiable (N-2); inventory completeness unchecked (N-4). |
| E4 archive complete, re-runnable, corrected | **PARTLY** | S2c yes (re-run). S1 not runnable as archived; S1f/S2b/S2a/CCD commands not archived; S2a claim wrong (N-5). |
| E5 build identity + project manifest | **MET** (gaps N-10) | ADAPTER §7–§8. |
| E6 ROADMAP graph; §10 metrics assigned | **PARTLY** | Graph and table present; §10 body contradicts them (N-9). |
| E7 ADR statuses | **NOT MET (in the files)** | Every ADR and the ADR README still say `proposed`; README has no `accepted with conditions` value and titles 0005 "debt never forgiven". DECISIONS records the intended statuses (matching E7, plus 0004/0007); D-06 "accepted" should carry conditions (CCD on reference, wasm in 19). Acceptable only if flipped in the closure commit. |
| E8 RISKS/THREAT updated; R-04, CAP §3 superseded | **PARTLY** | R-04, CAP §3, R-41–R-43, T-02, T-13 done. THREAT adopts §3 by reference, but T-08 is stale and §3 rows 3 (TOCTOU race), 16 (adapters calling private symbols) and 19 (per-session export cost) have no owner or test anywhere; DECISIONS maps findings, not threat rows. |
| E9 C-15 open owner decision, deadline Step 27 | **MET** | DECISIONS "Open owner decision (C-15)". |
| E10 Step 03 code uncommitted | **MET literally** | Untracked; spirit not met (C-16, N-11). |

## 4. Answers to the brief's specific questions

- **CLOCK §2 — does DISABLED keep `_ready` and prevent ticks before attach?** `_ready` runs (yes).
  It does not prevent: explicitly moded nodes; a game that sets its own mode in `_ready`; deferred
  calls; `await` continuations on `SceneTree` signals; default `SceneTreeTimer`s
  (`process_always=true` by default — `api_out.txt`); autoloads (siblings, outside the scene).
  Physics bodies under DISABLED are removed from the space by `CollisionObject2D`'s default
  `DISABLE_MODE_REMOVE` and re-added on restore (engine design, not measured) — an insertion-order
  perturbation ADR-0006 lists as a determinism condition. What *is* clean (measured, both with and
  without the game overriding its mode): the runner's first `_process` callback after `_ready` —
  every counter (node process/physics, deferred, await, timer, autoload) was still 0 there.
- **CLOCK §4 — debt re-basing vs "no silent loss".** In game-time terms consistent (no tick ID is
  skipped; NODROP uses the game counter). In reporting terms not: re-basing on every barrier and
  re-attach (the challenger asked only for hold/pause/speed change) voids debt repeatedly, so the
  `fail` overrun policy can never trip in a barrier-heavy run and T-CLK-RATE's "target" is
  undefined across re-bases; §10.2 "No due tick is discarded" contradicts §4 literally; "Debt =
  due − executed" subtracts executed twice given §4's `due` definition (N-6).
- **CLOCK §5 — barriers.** Sound; one frame suffices for a deferred reload (measured). Add: a tick
  with a gesture input must end its engine frame (N-8); inputs applied before the hold query (N-7);
  `await` chains may need more than one frame — "until the barrier clears, bounded" is safer.
- **CLOCK §6 — pause gating from a PROCESS_MODE_ALWAYS runner.** Functionally consistent with the
  challenger's probe and with mine: a `SceneTree` runner gating from either callback kept the
  `_process`/`_physics_process` interleaving and state identical to ungated (`state=16095`,
  `seq40` equal). The wording is a category error, and gating leaks (N-3). `Engine.max_fps` claim:
  the evidence is `engine_fixed_step_probe.txt`, not `fixedfps_cap_probe.txt` as cited, and it is
  headless-only.
- **CLOCK §7 — APIs real? honest?** Real in 4.7: `AnimationMixer` manual callback + `advance`,
  `Tween.custom_step`, particle `speed_scale`/`preprocess`, `RenderingServer.
  global_shader_parameter_set` (ClassDB). Not real: a manual `Tween` process mode. The text is
  honest that the mechanisms are unverified (Step 10) — except the unqualified engine-fixed-step
  sentence, which is false.
- **ADAPTER §4 — can v2 fail for each inventoried rule? dt-substitute honest?** For per-tick and
  dispatch rules yes, if the scenario triggers them (a failing control proves coverage). For holds
  no (N-2). For rules missing from the inventory nothing can fail (N-4). The dt substitute states
  its gap honestly; it is mislabelled `realtime` and, for engine-fixed-step games, it compares two
  runs of the same code path, so it detects gating artefacts and wall reads, not adapter bypass.
- **ADAPTER §8 — build identity complete and implementable?** Complete against the challenger's
  list; see N-10 for the three missing items and the normalisation needed for T-PROV-002.
- **SPIKES corrections vs archive.** S2b HUD claim withdrawn — matches (`s2b_probe.log`
  `sim_area_picked=2`; probe frame 631 shows "2 / 100"; designer frame 612 shows "0 / 100"). But
  "not on the bypass" is unsupported: the designer's run never recorded the sim value, so its
  frames cannot say either way. S2c CCD correction matches `S2c_ccd_control.txt` (3,000 px/s: modes
  0 and 2 pass, 1 stops; 200 and 1,000: none pass) — "200–1,000 px/s" generalises from two speeds.
  S2c re-runs from `step02/physics/` alone: yes.

## 5. Fact-check log

| # | Claim (where) | Checked against | Result |
|---|---|---|---|
| 1 | Momonium sale hands off a new `Simulation` and calls `reload_current_scene.call_deferred()`, `main.gd:1160-1173` (CLOCK §5) | `momonium/src/app/main.gd:1160-1173` | correct |
| 2 | Corn frame loop runs input gating and dispatch, `Main.gd:123-170` (SPIKES) | `quadrillion-corn/scripts/Main.gd:123-172` | correct |
| 3 | Corn pause gate `Main.gd:130-132`, `UPGRADE_PANEL_PAUSES` false `Defs.gd:199` | source | correct (130-131; 199) |
| 4 | Corn focus-out `cancel_all()` `Hud.gd:438-440` | source | correct (437-439) |
| 5 | Windup focus hold; Popcorn pause reasons (CLOCK §3) | `windup/src/app/main.gd:101-102,170-176`; `popcorn-glory/app/main.gd:121,538,634` | correct; Windup's press *ends* the focus hold (→ N-7) |
| 6 | Gesture invisible until `flush_buffered_events()` (CLOCK §5) | `gesture_buffer_probe.txt` | correct; also shows `just_pressed=true` for the rest of the frame (→ N-8) |
| 7 | `Engine.max_fps` does not pace engine-fixed-step, ≈170x, cited `fixedfps_cap_probe.txt` (CLOCK §6) | archive | numbers correct (174.27x/171.79x) but in `engine_fixed_step_probe.txt`; headless only |
| 8 | Pause gating preserves physics digests (CLOCK §6) | `engine_fixed_step_probe.txt`; my `efs_gating_out.txt` | correct, and also for a `SceneTree` runner and a mixed `_process`/`_physics_process` rule |
| 9 | "All engine-time consumers are bound automatically" in engine-fixed-step (CLOCK §7) | `efs_gating_out.txt` | **false**: default `SceneTreeTimer` fired at physics tick 19 gated vs 31 ungated; `ALWAYS` node 197 vs 119 `_process` calls |
| 10 | DISABLED main scene: "`_ready` runs but no node processes" (CLOCK §2) | `attach_out.txt` | **false**: pausable child 1,2,3; timer, deferred, await by frame 2; with `_ready` setting ALWAYS, main `_process` 1,2,3 |
| 11 | `SceneTree.scene_changed` exists in 4.7 (SPIKES S1f, ADAPTER §2) | `S1f_output.txt`; `barrier_out.txt`; ClassDB | correct |
| 12 | One engine frame resolves a deferred scene change (CLOCK §5) | `barrier_out.txt` | correct (same frame) |
| 13 | Named presentation APIs exist (CLOCK §7) | `api_out.txt` | correct except "Tween manual process mode" (no such mode) |
| 14 | S2c re-runnable from archive alone (SPIKES) | `s2c_rerun.txt` | correct, identical digests |
| 15 | Challenger re-ran S2c "from the archived scripts" (SPIKES) | REVIEW §4 ("archive cannot run as is … I recreated `main.tscn`") | **inaccurate**: ran from an incomplete archive plus a reconstruction |
| 16 | S2a: "`take_clock` disabled Corn's driver" (SPIKES S2a) | `webpath_out.txt` + `step02/web/runner.gd:10-12` | **false for one of two instances**: the engine adds the main scene itself when `main_loop_type` is set; the S2a runner added a second |
| 17 | S2b reproduction 9.78x/3,068 vs 9.79x/3,066; HUD "2/100" | `S2b_repro_output.txt`, `s2b_probe.log`, PNG f631 | correct |
| 18 | Corn's driver ran 10–11 ticks, dropping 5, before takeover | `S2b_takeover_start.txt` | correct |
| 19 | CCD: `CAST_SHAPE` passes, `CAST_RAY` stops at 3,000 px/s | `S2c_ccd_control.txt` | correct |
| 20 | QA pack differs from shipped only under `res://studio/**` and `run/main_loop_type` (ADR-0003) | `strings docs/quadrillion-corn/game-*.pck` | **cannot hold**: pack carries `.godot/global_script_class_cache.cfg`, `.godot/uid_cache.bin` |
| 21 | Popcorn is a candidate for engine-fixed-step "when no hitch" (SPIKES S2c 2) | `popcorn-glory/app/main.gd:48,358-366` | **no**: its main is `ALWAYS` (gating cannot stop it) and its driver reads wall time |
| 22 | Archive hash lists verify | `sha256sum -c` | 9/9, 96/96, 70/70 OK |

## 6. New findings

Severity: BLOCKER = fix in the documents before the freeze; HIGH = fix now or defer explicitly to
the named step before #198 closes (#198: "fix critical/high before gate"); MEDIUM/LOW = owning step.

**N-1 — BLOCKER. CLOCK §2's attach mechanism is false, and it would change a game's own process
mode.** Evidence: `attach_out.txt` (fact-check 10); `popcorn-glory/app/main.gd:48`; `webpath_out.txt`.
Correction: replace §2's mechanism with: "The adapter attaches in the runner's first `MainLoop`
callback (`_physics_process` or `_process`, whichever comes first) after the main scene's `_ready`.
At that point no node `_process`/`_physics_process`, deferred call, `await` continuation,
`SceneTreeTimer` or autoload `_process` has run (measured). The runner never changes the game's
`process_mode`. On a Web QA build the engine has already added the main scene before
`_initialize`; the runner adopts `current_scene` instead of instancing its own." Keep the refusal
and T-ADP-ATTACH, and add two seeded games to it: one that sets `PROCESS_MODE_ALWAYS` in `_ready`,
one whose `_ready` awaits `process_frame` before starting its clock. Both must either attach
cleanly or be refused, never tick unobserved.

**N-2 — BLOCKER. T-LOOP-EQUIV v2 cannot fail its per-hold controls, and the counter that could
detect them was dropped.** No ticks run while a game is held, so a hold's start and end are
recorded at the same tick. Replays apply both before that tick, the hold lasts zero ticks, and a
bypassing adapter yields equal observations at equal ticks. ADAPTER §4.4 ("per inventoried rule and
hold … every control must fail") is therefore unsatisfiable on a reference that must carry a hold.
ROADMAP's Step 07 row says only "per rule". Correction, either way:
- (a) restore `held: {reasons, ticks_while_held}` in every time response (C-1), add
  `ticks_while_held` (must be 0) to the T-LOOP-EQUIV observation set, and let a replayed hold last a
  declared number of rendered frames (an environment/hold input carries `frames`);
- (b) or remove holds from T-LOOP-EQUIV's control set and state that hold bypass is detected by
  T-CLK-HOLD, whose seeded adapter is judged in wall time.

Make ADAPTER §4 and ROADMAP §2 say the same.

**N-3 — HIGH (Step 07 if the reference uses engine physics, else 09; the §7 sentence now). Pause
gating leaks.** Evidence: `efs_gating_out.txt` (fact-check 9). Inferred from engine design, not
measured: shader `TIME` and AudioServer also advance per gated frame. Under `--fixed-fps` the gated
frames spin unpaced, so at 1x roughly a hundred gated frames pass per tick. Every one of them
advances these consumers and costs CPU on a host already in swap. A game that pauses the tree
itself is unpaused by the gate. Corrections:
- Delete "all engine-time consumers are bound automatically" from §7.
- Extend the §6 eligibility lint to refuse, in rule paths: nodes with `PROCESS_MODE_ALWAYS` or
  `WHEN_PAUSED`; `create_timer` without `process_always=false`; tweens with `TWEEN_PAUSE_PROCESS`;
  game writes to `SceneTree.paused` (or treat them as a hold reason the gate never overrides).
- Have the runner sleep between due frames instead of spinning.
- Add a default `SceneTreeTimer` and an `ALWAYS` node to T-PHY-STEP as seeded controls that must
  fail.
- Fix the §6 wording ("the runner is the main loop; its callbacks run regardless of pause").
- Remove Popcorn from SPIKES S2c finding 2's candidates (`main.gd:48`, wall read at `:362-366`).
- Decide now that the reference uses engine physics (ROADMAP scope note), so T-PHY-STEP is [07].

**N-4 — HIGH (Step 07 mechanism; each adoption). Nothing checks that the frame-loop inventory is
complete, so an omitted rule is an undetectable bypass.** ADAPTER §4 inventories statements "that
can affect state", and its scope is not fixed. It does not say whether the inventory covers
autoloads, `_gui_input`/UI signal handlers, timer and tween callbacks, `await` continuations or
`call_deferred` targets. Each control covers only an inventoried rule. DECISIONS maps C-22's
"census-based lint" to this section, which contains none. Correction: a mechanical census, a static
scan over all game scripts including autoloads, lists every frame-loop callback, per-frame poll,
timer/tween/deferred/await target and `Time.*` read with file:line. Conformance fails if a census
site is unclassified. Add T-ADP-CENSUS: a rule planted in the reference outside the inventory fails
conformance.

**N-5 — HIGH (correct SPIKES now; Web runner in 05/07b). Spike S2a ran two game instances.** With
`run/main_loop_type` set, the engine adds `run/main_scene` before `_initialize`. The S2a runner
(`step02/web/runner.gd:10-12`) instanced a second one, and `take_clock` stopped only that one.
Measured natively on the same startup path (`webpath_out.txt`); Web inferred. The S2a timings were
taken with two Corn instances running, both installing Web hooks and autosaving. Correction:
- In SPIKES S2a, mark "`take_clock` disabled Corn's driver" as true for the runner's instance only,
  and label the timings.
- In ADAPTER §2 and CLOCK §2, say the Web runner adopts `current_scene` (N-1).
- Add to T-ADP-ATTACH (Web): exactly one game scene exists after attach.

**N-6 — MEDIUM (text now; tests 07/09). Debt re-basing.** Corrections:
- Re-base only on resume from a hold or pause and on a speed change. A barrier frame and a
  re-attach count toward wall time and debt.
- Keep a cumulative `debt_rebased_ticks_total`.
- Define effective speed as executed ticks ÷ wall time outside holds and pauses, over the session.
- Make `fail` judge the cumulative deficit.
- Define `target(t)`; `due = target − executed_since_anchor`; `debt` = `due` left after the frame.
- Reword §10.2 to "no tick ID is skipped; wall-pacing debt is voided only at the §4 events and
  reported".
- Update ADR-0005:21, ARCH §6.2, the ADR README title and TRACEABILITY U-05.

**N-7 — MEDIUM (07). The order of input application and hold query is undefined.** Windup's press
ends its focus hold (`windup/src/app/main.gd:170-176`). If `hold()` is asked before the inputs for
tick T are applied, such a replay deadlocks. Correction: for each tick, apply the inputs and
environment inputs addressed to T (flush), then ask `hold()`; a held tick keeps its applied
inputs. Add a seeded input-ends-hold case to T-CLK-HOLD.

**N-8 — MEDIUM (07). Frame-scoped edge input inside a batch.** `is_action_just_pressed` and
`is_action_just_released` stay true for the rest of the engine frame (`gesture_buffer_probe.txt`).
Every later tick in the same batch therefore sees the edge again. Correction: a tick that carries a
gesture input is the last tick of its engine frame. T-INPUT-GESTURE-AT-TICK's reference rule uses
`just_pressed` and asserts exactly one effect.

**N-9 — MEDIUM (text now; 05/07). Contradictions left in place.**
- (a) ARCH §10 body versus its preface and ROADMAP §2 (C-6). Rewrite the table as "Step 07 slice
  (native)" plus "later gates" with step numbers. Assign the round-trip targets (native 20 ms, Web
  80 ms) to a step's exit criteria.
- (b) T-WEB-PACKDIFF's allowed set (fact-check 20). Also allow exactly one added
  `GamoStudioRunner` entry in `global_script_class_cache.cfg` and only `res://studio/` entries in
  `uid_cache.bin`, compared semantically.
- (c) A QA page that uses the deploy shell falls back to `raw.githubusercontent` and `version.json`
  (`deploy-web.sh:112-113`, resolution at `:134-151`). Block non-loopback requests in QA contexts
  and record the hash of the pack actually loaded.

**N-10 — MEDIUM (03/04/13). Build identity and replay header.**
- Add the SDK and runner content hash, the browser name and version (Web), and the rendering
  driver/method and display server.
- Normalise session paths out of the `launch` argv for T-PROV-002.
- Assign the replay-header changes (engine required, rational quantum, `launch`, `display`) to
  Step 04's exit row, or to Step 13's.

**N-11 — MEDIUM (process, before the closure commit). Pre-gate implementation and unreviewed
contract edits.** The freeze baseline must be HEAD plus only reviewed changes. Either drop the
uncommitted schema and ADR-0004 edits from the closure commit, or put them through the delta
re-check. Stop Step 03/04 coding until the gate passes, or record it as throwaway to be re-derived,
as C-16 required. Drop "session copy rewritten" and "already in Step 03 tooling" from DECISIONS as
evidence of resolution.

**N-12 — MEDIUM (10). The alpha definition.** "In exact mode alpha = `clamp(target_real −
executed, 0, 1)` (1 when behind); in step mode alpha comes from the virtual frame clock of the
step sequence." Replace "Tween manual process mode" with "tweens paused and driven by
`custom_step`". State that binding game-created tweens, timers and players needs a seam per
consumer, listed in the adoption.

**N-13 — MEDIUM (07). Drift labelling.** Every result of an `exact` or engine-fixed-step session on
a stale adapter carries `conformance: stale`, not only replays and verdicts. Put T-ADP-DRIFT in the
Step 07 exit row. Align THREAT T-04 with this.

**N-14 — MEDIUM (text). Threat rows without an owner.** Adopt REVIEW §3 rows 3 (TOCTOU: no-follow
open plus dev/ino check, T-SEC-PATH race case), 16 (adapters call only manifest-listed seam
symbols; conformance lists the symbols called) and 19 (export cost per session) with owner steps
and test IDs. Update T-08 ("engine-fixed-step only").

**N-15 — LOW. SPIKES wording and archive hygiene.**
- S2b: say "cannot be attributed to the bypass from these frames", not "not on the bypass".
- S2c: "at 200 and 1,000 px/s".
- Fix S1 `runner.gd:9`'s path, or archive `sdk/helper.gd`.
- Add a commands README for S1f, S2b, S2a and the CCD control, with its project.
- Correct "re-ran from the archived scripts".
- CLOCK §6: cite `engine_fixed_step_probe.txt` and say "headless".

**N-16 — LOW. Labels and status lines.**
- Name the dt-game reference `realtime-fixed`, not `realtime` (it is an unpaced `--fixed-fps` run).
- At closure, flip ADR statuses in the files and the README, and add the `accepted with conditions`
  value.
- Give D-06 its conditions.
- Align TESTS.md (T-CLK-NODROP "Step 09", T-PHY-PACE vs T-PHY-STEP).

## 7. Final verdict

**Freeze may not proceed.**

No finding requires changing the architecture. Every correction below is a text change to the
contracts, SPIKES or ROADMAP. The freeze would, however, fix normative text that this review
measured to be wrong (N-1) and an exit criterion that cannot be met (N-2). That fails E1 and #198's
"clock semantics unambiguous".

The gate unblocks when all of these hold:
1. N-1 and N-2 are corrected.
2. The C-1 items are restored: `ticks_while_held`; `hold_reasons` in the committed schema or
   explicitly in Step 04's exit row; the stale "never forgiven" and "count = span" texts.
3. The C-6 ARCH §10 body is reconciled (N-9a).
4. The C-7 archive items and the S2a correction are done (N-5, N-15).
5. N-3 and N-4 are either written into the contracts or explicitly deferred with their owning
   steps (07/09 and 07/27), as #198 requires for HIGH findings.
6. N-11 is settled for the closure commit.
7. A separate context re-checks only the changed paragraphs: CLOCK §2–§4, ADAPTER §4, SPIKES
   S2a/S2c, ARCH §10. This is a delta check, not a new challenge.

The MEDIUM and LOW items (N-6 to N-10, N-12 to N-16) may be recorded against their steps.

### B.2 Delta re-check report (SHA-256 `d02b74b9053baaa3393a43129e5bfae01a7002f5ee859d03db2d231b0fffdf79`)

# GAMO Studio Step 02 — Delta re-check of the freeze candidate (`508a8ba0..dc82a133`)

Reviewer: the same fresh separate context that wrote `REVIEW.md` (same model family, launched by
the designer's session).

## Scope

**Checked (scope as the coordinator set it):**
- CLOCK_CONTRACT §2–§7 and §10
- ADAPTER_CONTRACT §2, §4 and §6
- SPIKES S2a, S2b, S2c and the archive section
- ARCH §6.2 and §10
- ROADMAP §2: rows 04, 05 and 07, plus the graph text around them
- ADR-0005 and the ADR README
- TRACEABILITY U-05
- the three contract schemas, compiled from `git show dc82a133:` into scratch
- the ADR-0004 error list
- THREAT_MODEL T-21…T-23
- the N-table in DECISIONS
- the archive additions

**Ran:**
- `sha256sum -c` on the archive: spike01 13/13 OK; step02 29/29 OK, and the list covers every file outside the two sub-archives; `review02b_probes` 13/13 OK.
- An Ajv 2020 strict compile plus edge cases (`delta/check.mjs` → `delta/check_out.txt`).
- No Godot this time.

**Not re-checked:** ADR statuses (they flip at closure, per the coordinator) and sections outside the scope above.

## 1. Findings N-1 … N-16

| # | Verdict | Evidence |
|---|---|---|
| N-1 attach | **RESOLVED** | CLOCK §2 now:<br>• attaches in the first `MainLoop` callback after `_ready`;<br>• never changes the game's `process_mode`;<br>• on the Web, adopts `current_scene` and never instances a second scene;<br>• keeps the refusal;<br>• extends T-ADP-ATTACH with "exactly one game scene" and the two seeded start-up games.<br>ADAPTER §2 and ROADMAP row 07 agree. LOW leftover: say that natively the runner instances the scene in `_initialize` (D-8). |
| N-2 hold controls | **RESOLVED** (D-1 open, MEDIUM) | • `held: {reasons, ticks_while_held}` is restored and defined on the game's own clock (CLOCK §3).<br>• Replayed holds carry `frames`.<br>• ADAPTER §4 adds `ticks_while_held` to the observation set and makes per-hold controls fail through it.<br>• ROADMAP row 07 says "per rule **and per hold**".<br>The controls can now fail. |
| N-3 gating leaks | **RESOLVED** (one LOW citation) | CLOCK §6:<br>• states the measured leaks;<br>• extends the lint (ALWAYS/WHEN_PAUSED nodes, `process_always` timers, `TWEEN_PAUSE_PROCESS`, tree-pause writes);<br>• has the runner sleep between due frames;<br>• adds seeded controls to T-PHY-STEP;<br>• decides that the reference uses engine physics, so [07].<br>§7 drops "bound automatically". SPIKES drops Popcorn from the candidates.<br>Leftover: §6 still cites `fixedfps_cap_probe.txt` for the `max_fps` numbers; they are in `engine_fixed_step_probe.txt`. |
| N-4 inventory completeness | **RESOLVED** | ADAPTER §4:<br>• a mechanical census over all shipped scripts, autoloads included (callbacks, polls, timers, tweens, deferred/await targets, UI handlers, clock reads);<br>• conformance fails on any unclassified site;<br>• T-ADP-CENSUS [07], also in row 07;<br>• `gamo-studio/tools/audit/census.sh` exists.<br>§10.4 "complete by census" says more than a static census can show (D-7, LOW). |
| N-5 S2a two instances | **RESOLVED** | • SPIKES S2a row: claim narrowed, timings labelled, measured-natively/inferred-for-Web stated.<br>• `step02/web/README.md` carries the correction.<br>• CLOCK §2 and ADAPTER §2 adopt `current_scene`. |
| N-6 debt re-basing | **RESOLVED** | CLOCK §4:<br>• defines target, due and debt consistently;<br>• re-bases only on resume and speed change;<br>• barrier frames and re-attach count toward debt;<br>• adds a cumulative `debt_rebased_ticks_total`;<br>• measures effective speed outside holds;<br>• has `fail` judge the cumulative deficit.<br>§10.2 is reworded. ADR-0005, ADR README, ARCH §6.2 and U-05 are aligned. |
| N-7 input/hold order | **RESOLVED** | CLOCK §3 order: apply inputs, then ask `hold()`; a held tick keeps its inputs. T-CLK-HOLD has the input-ends-hold case. The sequencing of several inputs on one tick is open (D-1). |
| N-8 edge input | **RESOLVED** | CLOCK §5: a gesture tick ends its engine frame. T-INPUT-GESTURE-AT-TICK uses `just_pressed` and requires exactly one effect. |
| N-9 contradictions | **PARTLY** | (a) ARCH §10 is rewritten per step and agrees with ROADMAP rows 05 and 07.<br>(b) and (c) are recorded only in DECISIONS. ADR-0003:45-46 still states the old T-WEB-PACKDIFF rule ("only under `res://studio/**` and `run/main_loop_type`"), so the normative ADR contradicts its own resolution. Fix the sentence. |
| N-10 identity, header | **RESOLVED (as recorded)** | • Identity additions and argv normalisation are recorded in DECISIONS for Steps 03/04/13; ADAPTER §8 is unchanged.<br>• ROADMAP row 04 requires header engine, rational quantum, `launch` and `display`.<br>• The committed schema already requires them (verified). |
| N-11 pre-gate work | **RESOLVED** (note) | • The schema and ADR-0004 edits are committed and checked here.<br>• DECISIONS C-16 and C-20 are reworded ("throwaway draft, re-derived after the freeze").<br>• Note: `src/workspace/sessioncopy.mjs` and its test were still edited at 14:32 UTC. That is acceptable only if the post-freeze Step 03 commit is reviewed as new work (C-16's test). |
| N-12 alpha, tween | **RESOLVED** | • `alpha = clamp(target_real − executed, 0, 1)`; step mode uses the virtual frame clock.<br>• "Tweens paused and driven by `custom_step`".<br>• Game-created consumers need seams.<br>LOW: write `executed_since_anchor`. |
| N-13 drift | **RESOLVED** | • ADAPTER §6: every result of a stale exact or engine-fixed-step session is labelled.<br>• T-ADP-DRIFT is in row 07.<br>THREAT T-04 still says "warning or refusal by policy" (LOW). |
| N-14 threat rows | **RESOLVED** (LOW leftovers) | • T-21 (no-follow + dev/ino), T-22 (seam symbols) and T-23 (export cost) are added.<br>• T-08 is superseded by an appended note, but the row text itself still says "or adapter".<br>• T-ADP-SYMBOLS and T-WEB-CACHE appear in no ROADMAP row and in no contract test list. |
| N-15 SPIKES and archive | **PARTLY** (LOW) | Done:<br>• S2b wording fixed;<br>• S2c "200 and 1,000";<br>• "re-ran from the archived scripts" corrected;<br>• `sdk/helper.gd` archived (identical to `helper.gd`);<br>• READMEs with commands for S1, S1f, S2b, S2a and S2c.<br>Not done:<br>• the CCD control still has no command; `physics/README.md` points to the wrong scripts (`engine_fixed_step_*`; the CCD control is `s2c_ccd_control_main.gd`, driven by `B_SPEED`/`B_CCD`) and still says "200–1,000";<br>• the CLOCK §6 citation (see N-3). |
| N-16 labels | **RESOLVED** | • `realtime-fixed` label.<br>• D-06 conditions.<br>• TESTS.md aligned (T-PHY-STEP; NODROP 07/09).<br>• ADR statuses deferred to closure, as instructed. |

Tally: **13 RESOLVED, 2 PARTLY (N-9, N-15), 0 NOT RESOLVED, 0 RESOLVED-BUT-WRONG.**

## 2. The seven unblocking conditions of REVIEW.md §7

| # | Condition | Holds? |
|---|---|---|
| 1 | N-1 and N-2 corrected | **yes** |
| 2 | C-1 items restored | **yes**:<br>• `ticks_while_held` restored;<br>• `hold_reasons` required in the committed schema (a manifest without it is INVALID);<br>• the stale "never forgiven" and "count = span" texts are gone from ADR-0005, the README, ARCH §6.2 and U-05. |
| 3 | ARCH §10 reconciled | **yes** |
| 4 | C-7 archive items and S2a correction | **yes, except LOW items**: S2a corrected, S1 runnable, READMEs present; the CCD-control command and README pointer are still wrong (N-15). |
| 5 | N-3 and N-4 in the contracts or deferred | **yes**, written into CLOCK §6/§7 and ADAPTER §4 |
| 6 | N-11 settled | **yes** |
| 7 | Delta re-check of the changed paragraphs | **done** (this file) |

## 3. Contract schemas and ADR-0004

| Check | Result |
|---|---|
| Strict compile, `validateFormats: false` | envelope, hello, replay-header and manifest all compile |
| Strict compile with format validation | the envelope fails with **unknown format "int64"** unless the registry registers `int64` (and `date-time`) |
| int64 pattern | rejects `-0`, `007` and `1.0` |
| int64 range | not enforced by the pattern: it accepts `9223372036854775808`, `9999999999999999999` and `-9223372036854775809`. With the `int64` format registered as a BigInt range check, all three are INVALID and the int64 min and max are VALID. The schema says so ("range checked by the int64 format"), and ROADMAP row 04 requires T-REG-INT64 with range. So Step 04 must register the format; the schema alone does not enforce it (D-3). |
| Envelope | `E_CHECK_FAILED` is in both the schema and ADR-0004's list (consistent); `ok:false` without error and `ok:true` with error are both INVALID; `registry_version` and `env` are required. |
| Manifest | `hold_reasons`, `user_dirs` and `frame_loop_inventory` are required; quantum is an integer `num/den`; a float `dt` and a bogus `sdk_range` are INVALID |
| Replay header | `engine`, `launch`, `display` and `identity_sha256` are required; `quantum: {}` and an empty data-home hash are INVALID |
| Quantum vocabularies (inconsistent) | The manifest quantum's `unit` is `tick\|ms\|dt`, with a value "in seconds or in the unit". The header's is `s\|ms\|tick`, so a manifest quantum cannot be copied into a header (`unit: "dt"` is INVALID there) (D-2). |

## 4. New defects introduced or exposed by the corrections

All are non-blocking.

**D-1 — MEDIUM (07/13).** CLOCK §3 step (1) applies all inputs addressed to tick T at once, but a replayed hold "lasts `frames`". A recorded sequence on one tick (focus-out, then the Windup press that ends the hold) would end the hold at once. Also, `ticks_while_held` must be measured over the recorded or declared interval, not over the adapter's own `hold()` report; otherwise a bypassing adapter reports no hold and scores 0. Fix: "Inputs on the same tick are applied in `seq` order; after an input that carries `frames`, the rest of that tick's inputs wait that many rendered frames. In replays and tests, `ticks_while_held` is measured over the recorded interval."

**D-2 — LOW (04).** Unify the quantum type between the manifest and the replay header.

**D-3 — LOW (04).** Step 04's "strict schema compile" must register the `int64` (BigInt range) and `date-time` formats; T-REG-INT64 tests above max, below min and `-0`.

**D-4 — LOW.** ADR-0003:45-46 still has the old PACKDIFF set (see N-9).

**D-5 — LOW.** ROADMAP §2 graph text still says "(if engine physics is in scope)" and "scheduler core implementing CLOCK_CONTRACT §2–§5". CLOCK §6 now decides physics, and row 07 includes T-PHY-STEP. Align the graph text.

**D-6 — LOW (archive).**
- Fix the `physics/README.md` CCD pointer and add the CCD-control command.
- The `review02b_probes` copy includes editor caches, logs and a generated `debug.keystore`. They are unneeded, and the probe project files are not covered by the hash list.

**D-7 — LOW.** CLOCK §10.4 "the inventory … is complete by census" overstates what a static census can show. ADAPTER §4 is accurate ("whether a classification is right is what the review checks"). Many call targets are strings (`call("…")`, `Callable(self, "…")`: Motorio has 188 sites), so the census must resolve them. Say "every census site is classified".

**D-8 — LOW.** CLOCK §2: say that the native runner instances the main scene in `_initialize`. If it does so later, the game's `_process` may run in the same frame before attach.

## 5. Verdict

**Freeze may proceed after the listed non-blocking corrections.**

Both BLOCKERs and all three HIGHs are resolved in the normative text, and the seven unblocking conditions hold, apart from LOW archive items. The corrections that remain are:
- D-1 (MEDIUM): sequencing of inputs on one tick against `frames`, and the interval over which `ticks_while_held` is measured.
- N-9 / D-4: fix ADR-0003's T-WEB-PACKDIFF sentence.
- N-15 / D-6: fix the CLOCK §6 citation, the CCD-control README and its command.
- D-2, D-3, D-5, D-7, D-8 and the remaining LOW items (T-08 row text, T-04, the ROADMAP test IDs for T-ADP-SYMBOLS and T-WEB-CACHE).

D-1, N-9 and the citation are one-sentence edits that can go into the closure commit. No further review round is needed for them.

## Part C — The challenger's report (unedited)

# GAMO Studio Step 02 — Independent Architecture Challenge (#198)

Design under review: `gamo-studio/architecture/` at `0416b5ab` (branch `studio-work`, worktree
`/home/merti/Workspace/gamo-studio-wt`). Evidence base: Step 00 audit at `427335f8`
(`/home/merti/Workspace/gamo-studio-baseline`). Date: 2026-12-14.
Raw outputs and reviewer scripts: `runs/` next to this file.

## 0. Reviewer statement

- **Who.** A separate agent context. It runs on the same model family as the designer (Claude Opus 5.5).
  - The designer's session launched it, and it lives in the same session folder: `52e76679…`.
  - The Step 01 S1a spike output shows the designer's spikes ran in that same session's scratchpad.
  - So this is a separate context, not an independent party. Blind spots shared with the designer are likely.
  - I received the requirements and file paths. I did not receive the designer's reasoning.
- **What I read, in this order.**
  - Issues `#198`, `#196` and `#197` (`gh issue view`, read-only), and the titles and Acceptance lines of `#199`–`#228`.
  - The owner's requirements, as quoted in the brief.
  - Evidence: `AUDIT.md`, `CAPABILITY_MATRIX.md`, `LESSONS.md`, `RISKS.md` and `ROADMAP.md`. I searched `BASELINES.md` and the `audit/*.md` appendices with grep only.
  - Design: `ARCHITECTURE.md`, `adr/0001`–`0014`, `contracts/*.schema.json`, `TRACEABILITY.md` and `THREAT_MODEL.md`.
  - Spikes: `SPIKES.md`, and `REVIEW_STEP01.md` Parts A and B.
  - Studio's `TESTS.md` and `Progress.md`.
  - Game source:
    - `quadrillion-corn/scripts/Main.gd`, read in full.
    - Corn: the relevant parts of `Hud.gd`, `Sim.gd`, `World.gd`, `Audio.gd` and `Defs.gd`.
    - Momonium: `src/app/main.gd` (`_ready`, `_process`, `_notification`, sale/handoff, reset).
    - The `class_name` lists of five games.
  - The untracked, in-progress `gamo-studio/src/workspace/sessioncopy.mjs`. I read it only to see the intended semantics (§6, C-16).
- **What I ran.** Everything ran on copies under my scratch folder.
  - Every Godot process had `XDG_DATA_HOME`, `XDG_CONFIG_HOME` and `XDG_CACHE_HOME` pointing inside scratch. Node and Playwright processes did not.
  - Jobs ran one at a time.
  - The S2c physics determinism spike: the original 7 runs, plus three probes of my own (a CCD control, a `--fixed-fps` versus physics-cap probe, and an engine-fixed-step pause-gating probe).
  - S2b: the exact scheduler over Corn under `xvfb-run`, four rows plus a 20x capture. I added three probes:
    - the real sim value at the captured frames;
    - the game ticks executed before takeover;
    - a T-LOOP-EQUIV realtime-versus-bypass-versus-seam experiment over 10 runs.
  - S1f: the Momonium scene reload, 2 modes × 2 runs, each with a fresh data home.
  - S2a: the Web QA build. Two exports (project.godot variant and override.cfg variant), driven by the archived `drive.mjs` in Playwright.
  - An `Input.parse_input_event` buffering probe.
  - An Ajv compile of the four draft contracts, with edge cases.
- **Load during runs.** The 1-minute load average was 0.8–6.0; my own Xvfb runs account for the peaks of 4.8–5.5. Swap was **full the whole time** (8,189 of 8,191 MB) and about 19 GB of RAM was available. Per-run load is in each output file.
- **What I modified.** Nothing outside `…/scratchpad/review02/`. I wrote nothing to a git worktree, `gamo-studio-artifacts`, GitHub, or another session.
  - Afterwards I checked: both artifact `SHA256SUMS` lists still verify.
  - The "read-only" baseline worktree was already dirty before this review. It has 4 modified tracked `.godot` files in `gunslinger/` and `looproom/`, with mtime 11:30 UTC; my first command ran at 13:35. This is RISKS R-20 in practice: the measurement checkout is not pristine.
- **What I could not verify, and why.**
  - Any Motorio, Windup, Popcorn or Fun Lab run under a runner. This was out of time scope; their adapter claims remain reading-only.
  - Late-game Corn performance at 20x. No late-game save fixture exists in the archive.
  - In-engine frame capture on the Web. It was not spiked by anyone, and I did not build it.
  - Android.
  - An MCP client.
  - `--fixed-fps` on a Web export.
  - Whether `Engine.max_fps` paces a rendered (non-headless) `--fixed-fps` run. I measured headless only.

## 1. Summary

| Rank | Count |
|---|---|
| BLOCKER | 7 |
| HIGH | 9 |
| MEDIUM | 12 |
| LOW | 3 |

**Verdict: freeze may proceed after BLOCKERs are fixed** (and re-reviewed by a separate context).

The chosen direction can stand: an external runner with a session copy, a QA build for the Web, one registry, integer ticks per adapter quantum, and seams instead of bypass. Nothing here requires abandoning it. The BLOCKERs are three things:

1. **Missing clock semantics.** Neither game-owned pauses nor batch boundaries are defined. The design does not say when Studio takes the clock. The engine-fixed-step mode is named but never specified.
2. **A bypass detector that my experiment shows cannot fail for rules its scenario does not exercise.**
3. **Planning and evidence gaps** that #198's Acceptance itself names: no agreed implementation dependency graph, and spike evidence that is incomplete and partly wrong.

`#198` also says "fix critical/high architectural findings before gate". Of the HIGHs, these are architectural and target Steps 03–07: C-8, C-9, C-12 and C-13. They should be resolved in the documents, or explicitly deferred with an owner, before #198 closes.

## 2. Step 01 resolution verification (REVIEW_STEP01 Part A)

"Claimed" is what the Part A row says. "Found" is what the cited documents say at `0416b5ab`.

| Finding | Claimed | Found | Verdict |
|---|---|---|---|
| R-1 bypass | §4.3 fidelity rule, T-LOOP-EQUIV with bypass control, ADR-0002/0005, R-35 | Fidelity rule present (§4.3, P1b). **Missing:** <br>• R-1(b), a recorded-dt mode or an explicit limitation for dt-integrating games (no hit for `recorded dt`/`production dt`); <br>• an "honoured or declared unsupported" path for driver rules; Corn's pause gate (`Main.gd:130-132`) falls in neither `run_ticks` nor `present`; <br>• U-13 does not map to T-LOOP-EQUIV. <br>The new control is too weak (C-5, measured) | **PARTLY** |
| R-2 spike claims | S1 re-run with outputs; claims narrowed; S1f run | S1 outputs kept and S1c/S1d narrowed. **Regressed for the new spikes:** <br>• no S2c output file, and the S2c project lacks `main.tscn`, so it cannot run as archived; <br>• no S2a log (round-trip and 17.6 ms figures unretained); <br>• S1 `runner.gd` still loads `sdk/helper.gd` while the archive is flat; <br>• the S2b "HUD frozen 0/100" claim does not reproduce (C-7); <br>• TESTS.md says "scripts and outputs are kept" | **PARTLY** |
| R-3 reload | re-attach on `scene_changed`, time refused while unattached, R-36, T-ADP-REATTACH | Re-attach confirmed, and my S1f reproduction matches. **Missing:** <br>• Engine meta (`momonium_handoff`, `momonium_demo`) in the snapshot (no hit for `Engine meta`/`handoff`); <br>• the reload as a command-log event; <br>• idempotent attach; <br>• the mid-batch reload case (C-2) | **PARTLY** |
| R-4 unmodified vs seams | §1, P1, §15, ADR-0002, ADR-0010 | Wording fixed and Corn's rationale fixed. **Missing:** <br>• a per-game seam inventory with approval path (no hit; the manifest has a free-form `seams` array only); <br>• T-PACK-UNCHANGED is still in TRACEABILITY U-15 and THREAT T-13 ("equals the pack exported without Studio"); <br>• the required "every pack delta attributable to a listed seam commit" check is absent | **PARTLY** |
| R-5 Web binding | in-engine capture with base64 chunks; QA ≠ shipped; Web in slice | Present as text, but in-engine Web capture is unspiked. **Missing:** <br>• a QA-versus-shipped check (only "reports name the build"); <br>• Web-specific test IDs; <br>• a session-copy location (no `$GAMO_STUDIO_HOME/<…>` for copies); <br>• the bridge-only option (no hit). <br>New issue: the command execution point differs (C-12) | **PARTLY** |
| R-6 input levels | §6.3, ADR-0013, realtime records applied ticks | Action and gesture levels present. **Missing:** <br>• a `wall_dependent` flag (0 hits); <br>• the realtime injection contract and the meaning of "tick" for float-dt games; <br>• a test that a semantic command cannot stand in for a gesture gate (T-ADP-ACTION-UI is the opposite). <br>New: gesture-at-tick is undefined because of input buffering (C-2) | **PARTLY** |
| R-7 presentation | §6.2 in scope; T-PRES-PHASE; R-38 | The statement is present. **Missing:** <br>• the per-game enumeration of game-time-dependent non-rule systems; <br>• a mechanism (C-10). <br>**Contradictions remain:** RISKS R-04 ("fast-forward presentation declared non-authoritative") and CAPABILITY_MATRIX §3 ("unsupported") | **PARTLY** |
| R-8 trust boundaries | §8 development row, `--allow`, owner-created authorization, stated limit | Development row and limit statement present; game debug surfaces named. Ceilings remain agent-selectable, and the authorization record is agent-forgeable (admitted). The earned status of *accelerated* runs is unstated. Not reconciled with push-to-main = Pages deploy (C-15) | **PARTLY** |
| R-9 provenance | session copy + source-tree hash, replay header, R-39 | Session copy and tree hash present. **Missing:** <br>• "build hash" is still undefined (ADR-0006 is the only use); <br>• the import cache is copied but not hashed; <br>• no source-checkout policy; <br>• no Godot binary or template identity; <br>• the replay header allows `quantum: {}` and an optional `engine` (C-8) | **PARTLY** |
| R-10 versions/drift | §14, `E_VERSION`, Studio CI path filter, `doctor` drift, R-40 | `E_VERSION` added and rules for protocol major and SDK range present. **Missing:** <br>• the negotiation table (compatible-older/newer, replay format, per-command `version` selection); <br>• drift stays a **warning**, where the reviewer asked to refuse exact/replay; <br>• Studio CI does not exist and nothing yet runs it (C-14) | **PARTLY** |
| R-11 DAG | §3.1 feature table, T-ARCH-IMPORTS | Feature table and editor ownership fixed. **Missing:** <br>• the runtime re-entrancy guard (0 hits; `agents` may call any command and `qa` calls `agents.*`, so qa→agents→qa is possible); <br>• a home package for `SessionPort`, and process/filesystem ports; <br>• "coverage checks" is still listed under `registry/` (§3) | **PARTLY** |
| R-12 migration | §15, ADR-0014 | Present. Coexistence with and deprecation of existing harnesses is absent (Popcorn's `dev_advance` in 23/50 specs, the three bridges, Corn's `?qa=fixture`; 0 hits for `dev_advance` in §15/ADR-0014). ADR-0014 lacks Consequences | **PARTLY** |
| R-13 quantum | 1 ms; batching only with named tests | As claimed, and sound. Caveat: batching needs split points at inputs and barriers (C-2) | **VERIFIED** |
| R-14 risks | R-15 rewritten, R-35…R-40 added | Rows added. Still missing: <br>• runner main loop ≠ production (only THREAT T-15); <br>• export cost per session; <br>• self-assigned ceilings; <br>• daemon lifecycle and stale sockets; <br>• CDP coupling. <br>R-04 contradicts §6.2 | **PARTLY** |
| m1 ADR sections | 0007–0012 rewritten | 0006 has only Decision/Physics/Status; 0014 lacks Consequences/Options; 0004 has no options table | **PARTLY** |
| m2 int64 rationale | ADR-0004 cites `Num.gd` | ADR-0004 fixed. ARCH §5:243 still says "Corn counts to 10^12+" | **PARTLY** |
| m3 `rate` | defined | §6.2 / ADR-0005 | **VERIFIED** |
| m4 NODROP | consecutive IDs + fault injection | As claimed. Soundness is weak: it checks the scheduler's own IDs (C-2) | **VERIFIED** (text) |
| m5 slice controls | §10 | Present | **VERIFIED** |
| m6 physics limits | ADR-0006 | `max_physics_steps_per_frame` (named by the reviewer) is absent. The CCD mode used was ineffective (C-7) | **PARTLY** |
| m7 settings | §3.2 | Present. Viewport/window size, OS feature and launch args are not in the header | **VERIFIED** (text) |
| m8 simulation pkg | §3 | Present | **VERIFIED** |
| m9 traceability | rows added | Present | **VERIFIED** |
| m10 ADR-0010 cite | fixed | Fixed | **VERIFIED** |
| m11 TESTS/Progress | fixed | Section added. Its claim "outputs are kept" is false for S2a/S2c | **PARTLY** |
| m12 one command source | ADR-0004 | Present | **VERIFIED** |
| m13 Host/Origin | ADR-0003/0008 | Present | **VERIFIED** |
| m14 shared-host check | "scope to the session game's folders; **report others as suspect**" | ADR-0008 says other games' folders "are **not scanned**", so the row's claim is not what the document says. Cross-game corruption becomes undetectable (C-9) | **PARTLY** |
| m15 autoload order/class_name | §4.3 conformance | Named | **VERIFIED** |
| m16 Editor preview trade-off | ADR-0003 | Present | **VERIFIED** |
| m17 diagrams/schemas | §16, contracts | Present. The schemas compile, but the envelope fails Ajv `strict` (`strictRequired`), and the edge cases in C-26 apply | **VERIFIED** |

Totals: VERIFIED 13, PARTLY 18, NOT FIXED 0. No row is NOT FIXED in the sense of "nothing done". Every PARTLY lists what is still missing.

## 3. Threat and failure analysis

For each threat: the design control, whether it is sufficient and testable, the owner step, what is still missing, and how `THREAT_MODEL.md` compares. "Insufficient" means a concrete failure path exists that the control does not cover.

| # | Threat | Design control | Sufficient? | Owner | Gap → required change | THREAT_MODEL |
|---|---|---|---|---|---|---|
| 1 | **Cross-game save corruption** | Private `XDG_*`, session copy, post-run check of the session game's real dir (ADR-0008) | **No** | 03, 05 | <br>• Other games' real dirs are explicitly not scanned. <br>• `HOME` is not redirected. <br>• A Web QA export needs templates inside the private data home; the natural fix, a symlink, is a writable path into the real data home. <br>• No project manifest names the user dirs (e.g. Corn's `custom_user_dir_name`). <br>→ C-9 | T-01 says "check of the real dirs" (plural), contradicting ADR-0008 |
| 2 | **CLI arbitrary execution** | argv arrays, schema validation, "adapters cannot spawn processes" | Partly | 05 | <br>• Game code, SDK and adapters are GDScript with `OS.execute`, `OS.create_process` and absolute-path `FileAccess`, running with the user's rights and unsandboxed. The T-02 claim is unenforceable. <br>• The child environment may carry credentials. <br>• Corn takes `qa=fixture`/`debug=` from `OS.get_cmdline_user_args()` (`Main.gd:797`) and `QC_FIXTURE` from the environment (`:88`), so a pass-through argument can switch on state injection. <br>→ C-18, C-23 | T-02 asserts an unenforceable control |
| 3 | **Path traversal** | `realpath` + allowlist; artifact ids are hashes | Partly | 03, 05 | <br>• TOCTOU symlink swap between the check and the open. <br>• The session copy skips symlinks silently (in-progress code). <br>→ open with no-follow, verify dev/ino after open, race test | T-03 has no race case |
| 4 | **Stale config / build** | Stamps, adapter pin | Partly | 03, 05, 07 | <br>• The import cache is copied but not hashed. <br>• A daemon on old Studio code serves a new CLI (only a major `registry_version` mismatch is refused). <br>• Pin drift is a warning only. <br>→ C-8, C-14 | T-04 misses the import cache and the daemon |
| 5 | **Clock drift** | Ticks only; effective speed from executed ticks | Partly | 08 | <br>• Anchor re-basing on speed change and pause is unspecified. <br>• Debt across pause is unspecified ("never forgiven" vs pause). <br>• Float `dt` quantum in the manifest. <br>• The spike uses float rate and speed. <br>→ C-1 | T-05 misses anchor/debt-on-pause |
| 6 | **Dropped ticks** | Debt carried; T-CLK-NODROP | **No** | 07, 09 | <br>• Hidden pre-attach ticks: measured 10–11 game ticks and **5 dropped** by Corn's own driver before takeover (`runs/S2b_takeover_start.txt`). <br>• A mid-batch scene change sends the remaining ticks to a discarded sim (Momonium `sell_settlement`, `main.gd:1160-1173`). <br>• Game-owned pause. <br>• NODROP counts the scheduler's own IDs. <br>→ C-1…C-3 | T-06 covers overload only |
| 7 | **Time-dependent callbacks** | Clock-domain inventory; T-TL-MATRIX, T-TL-PACE | **No** | 08, 10 | <br>• Tweens, Timers, `call_deferred`, `await process_frame`, AnimationPlayer, particles, shader `TIME` and AudioServer advance per *engine frame* in *wall* time. <br>• `present()` runs once per batch, so any rule effect routed through a deferred call lands at a speed-dependent tick. <br>• No binding mechanism exists while `time_scale` is banned. <br>→ C-2, C-10 | T-07 assumes the inventory suffices |
| 8 | **High-speed physics** | Quantum fixed; physics at fixed dt "(`--fixed-fps` or adapter)" | **No** | 07, 09 | <br>• The adapter path cannot step Godot physics: there is no script step API, and engine physics is wall-paced and capped at 8 steps/frame. <br>• Only `--fixed-fps` can, and its semantics are unspecified. <br>• S2c used `CCD_MODE_CAST_SHAPE`, which **did not stop tunnelling**; `CAST_RAY` did (`runs/S2c_ccd_control.txt`). <br>→ C-4, C-7 | T-08's "or adapter" is impossible |
| 9 | **Render sampling** | Visual evidence at 1x or step; frames labelled | Partly | 10, 14 | <br>• Capture cost changes realtime pacing (S2b: about 1 frame per 80 ticks while writing PNGs), and Corn's interpolation `alpha` derives from wall pacing. <br>• Exact-mode `alpha` is undefined; the spike passes `1.0`, which repeats H-010 (uninterpolated 30 Hz motion). <br>• Web in-engine capture is unspiked. <br>→ C-10, C-12 | T-09 misses capture-induced pacing |
| 10 | **Concurrency** | Per-session serial queue, CAS, admission | **No** | 05 | <br>• The in-process CLI gateway and the daemon each run their own admission and registry. Other Claude sessions on this host are not covered. <br>• Several clients on one session (Editor + CLI + MCP, #219) are unspecified. <br>• qa↔agents dispatch re-entrancy. <br>→ C-13, C-24 | T-10 assumes one gateway |
| 11 | **Replay divergence** | `(tick, seq)` log, header, sub-hashes | **No** | 11, 13 | <br>• Environmental inputs are neither recorded nor suppressed: focus-out → `Hud.cancel_all()` (`Hud.gd:438-440`) releases the stick; `_poll_web` blur/visibility → `cancel_all()` + save (`Main.gd:522-527`); Momonium `APPLICATION_PAUSED` → background. <br>• OS-feature branches differ: Corn's reset is synchronous natively and asynchronous with `_reset_gate` on the Web. <br>• Launch args/env, viewport size (Corn portrait hold) and Engine meta are not in the header. <br>→ C-8, C-11 | T-11 misses all of these |
| 12 | **False QA** | Must-fail controls, tri-state, reviewer | **No** | 07, 19–21 | <br>• T-LOOP-EQUIV's seeded bypass **matched the real driver on 300/300 ticks** when the scenario did not exercise the bypassed rule (§4). <br>• T-CLK-NODROP and T-PRES-PHASE check the producing component's own data (L-10). <br>• The envelope has no environment field for tri-state verdicts (L-07). <br>→ C-5, C-26 | T-12 assumes a control that can fail |
| 13 | **Mobile export** | Presets untouched; pack checks | Partly | 26, 30 | <br>• T-13 still requires pack equality, which contradicts seams. <br>• Android unverified. <br>• A phone-viewport QA session meets Corn's portrait hold (needs C-1). <br>• Accelerated browser QA multiplies per-tick leaks (H-042: 20 MB/min GL ids at 1x) on a host that has lost its network to memory exhaustion three times. | T-13 contradicts ADR-0010 |
| 14 | **Shared code version skew** | Semver, pin, conformance | **No** | 07, 26, 27 | <br>• Drift is a warning only. <br>• Nothing triggers conformance (no Studio CI; `main` unprotected; other sessions push games). <br>• SDK global `class_name`s share the game's namespace in Web QA builds (Momonium has `Scheduler`, Windup `GameClock`). <br>→ C-14, C-28 | T-14 assumes a trigger exists |
| 15 | Session copy diverging from game folder mid-session | Copy is a snapshot | Partly | 03 | <br>• The copy is taken from a live worktree other sessions edit, which can tear a copy. <br>• `dirty` is computed *after* copying (in-progress `sessioncopy.mjs`). <br>• Which of the seven worktrees is "the game folder" is unspecified; the primary checkout's `main` is 214 commits behind. <br>→ C-8 | absent |
| 16 | Adapters calling private internals | Pin + conformance | Partly | 07, 27 | <br>• Corn's adapter calls `Main._on_*` and `_command()` (private by convention). <br>• Require adapters to call only named seam symbols listed in the manifest; conformance lists the called symbols. | absent |
| 17 | Game wall-clock reads under exact mode | Clock-domain inventory (Step 08) | Partly | 08 | <br>• No lint; Corn's HUD has about 20 `Time.get_ticks_msec` sites; Popcorn substitutes wall time on a hitch. <br>• Momonium `PlaySession` uses unix time. <br>• `--fixed-fps` leaves all of these on wall time. <br>→ C-22 | absent |
| 18 | Autosave/IO inside ticks at 20x | none | **No** | 09, 28 | <br>• Corn saves on frame-delta cadence and on events (`Main.gd:163-166,199-204`). <br>• At 20x, game-bound cadence means 20× the writes per wall second; wall-bound cadence changes saves per game time. <br>• S2b ran with `QC_NO_SAVE=1`, which hides it. <br>→ C-17 | absent |
| 19 | Web QA build differences | "QA ≠ shipped" stated | Partly | 05, 07, 26 | <br>• Different shell and loader: the default Godot HTML, not the deploy runner. <br>• Different command execution point: JS callback versus `_process`. <br>• Export per session (2.5 s for Corn here; Motorio unmeasured). <br>• class_name collisions. <br>→ C-12 | R-37 only |
| 20 | Gateway daemon crash with live sessions | Process groups, reaper on start | **No** | 05 | <br>• A SIGKILLed gateway cannot kill its children. <br>• The §10 metric "0 orphans after kill -9" needs an SDK watchdog that exits on link loss. <br>• Reaping needs a PID-identity check; the repo's own `pkill` lessons show the risk. <br>→ C-13 | absent |
| 21 | Artifact store growth | "retention by policy" (Step 14) | Partly | 05, 14 | <br>• 174 MB Motorio copy per session. <br>• About 1 MB shader cache per private home (measured). <br>• 660 KB per PNG frame. <br>• No GC rooted in manifests and reports. <br>→ C-20 | absent |
| 22 | Prompt-injection-like content in game output fed to agents | "untrusted output; schema-validated; size-bounded" | **No** | 20, 25 | <br>• Validation does not neutralise instructions inside strings. <br>• The developer agent controls the game strings and adapter output that the QA agent reads. <br>→ C-19 | absent |
| 23 | Realtime recording T-LOOP-EQUIV depends on | "Studio records the tick each input was applied" | Partly | 07, 13 | <br>• Feasible only where the game has its own tick or ms counter (Corn: shown in §4) and Studio is the injector. <br>• Human input needs an observer. <br>• Impossible for Motorio/Windup (no tick, variable dt). <br>→ C-5 | absent |
| 24 | Game-owned fixture/debug side channels in sessions | "reported in adoption record" | Partly | 05, 18 | <br>• Corn's `window.__qc_dev`, `QC_FIXTURE` and `?qa=fixture`, and Motorio's F-keys (including `Engine.time_scale`), mutate state outside the command log. <br>• `time_scale == 1` is asserted only "in every session", not per frame. <br>→ C-23 | absent |
| 25 | Audio in Studio sessions | — | Partly | 10, 21 | <br>• Under `xvfb-run`, Godot logs "All audio drivers failed, falling back to the dummy driver" (`runs/s2b_x1.log`). <br>• Playback is wall-domain in every mode. <br>→ C-22 | absent |
| 26 | Runner-induced engine errors | — | Partly | 07 | <br>• "ERROR: 10 resources still in use at exit" in all 4 S1f runs. <br>• Under the repository's strict judges (engine error = failure) this yields false failures or a habit of ignoring errors. <br>→ C-31 | absent |

THREAT_MODEL misses rows 15–26 entirely. It claims an unenforceable control (T-02), and its T-13 control contradicts ADR-0010.

## 4. Spike reproduction log

Every run used fresh private `XDG_*` homes under scratch, sources copied from `gamo-studio-baseline` (`427335f8`), and Godot 4.7.stable `5b4e0cb0f`. Commands are in `runs/scripts/` and in the first lines of each output.

### S2c — Godot physics determinism

- **Command.** `runs/scripts/run_s2c.sh`, which runs `godot --headless --path <copy> [--fixed-fps 60|30]`, plus `xvfb-run` variants, with `SPIKE_STALL=1` for stall rows.
- **The archive cannot run as is.** `project.godot` names `res://main.tscn`, which the archive does not contain. I recreated a minimal one (`runs/scripts/s2c_reconstructed_main.tscn`).
- **Digests match SPIKES.md exactly:** `8f26bb0a…`, `435a59ba…`, `4dfc790b…` at ticks 60/300/600. They hold for all seven runs: fixed-fps 60 ×2, fixed-fps 60 with stall, fixed-fps 30, realtime headless (2.4 frames/tick, 10.2 s, as reported), realtime Xvfb, and realtime Xvfb with stall. Output: `runs/S2c_repro_output.txt`. **REPRODUCED.**
- **What the spike does not show.**
  1. **The tunnelling claim is wrong.** SPIKES finding 3 says the bullet passed the wall in every run, so "tunnelling is a property of the step and the shapes". My control used the same wall, bullet and step, varying speed and CCD mode:
     - at 3,000 px/s, `CCD_MODE_DISABLED` and `CCD_MODE_CAST_SHAPE` (the mode the spike used) both pass the wall, ending at x = 19,022.83;
     - `CCD_MODE_CAST_RAY` stops the bullet at x = 895;
     - at 200 and 1,000 px/s, every mode stops.

     So in Godot 4.7, cast-shape CCD was **ineffective** in this setup, and the spike drew a general conclusion from a misconfigured or engine-limited case (`runs/S2c_ccd_control.txt`).
  2. Realtime stalls were 30 ms, below the 133 ms cap, so engine-paced step loss was never exercised.
  3. **My probe.** Under `--fixed-fps` 30/10/5/2 with physics at 60 Hz, Godot ran 2.0/6.2/12.6/34.3 physics ticks per frame with **no cap loss**, and physics time equalled process time (`runs/fixedfps_cap_probe.txt`). `--fixed-fps` is therefore immune to `max_physics_steps_per_frame`.
  4. **My probe.** Under `--fixed-fps 60`, stepping in chunks of 7 ticks (3 paused frames between) or 1 tick (1 paused frame between) via `get_tree().paused`, pausing from either `_process` or `_physics_process`, produced the **same digests**, with overshoot 0. `Engine.max_fps = 600/1200` did **not** pace the run: it measured about 170x either way (`runs/engine_fixed_step_probe.txt`). The pacing mechanism for an engine-fixed-step mode must therefore be pause gating, not `max_fps` (C-4).

### S2b — exact scheduler over Corn under Xvfb and llvmpipe

- **Command.** `QC_NO_SAVE=1 SPIKE_SPEED=… SPIKE_SLICE_US=8000 SPIKE_TICK_COST_US=… xvfb-run -a -s "-screen 0 1280x720x24" godot --path <copy> --script runner_cap.gd`.
- **Results** (`runs/S2b_repro_output.txt`, load 1.6–5.5):

  | Row | Executed / target | Effective | Debt | Frames |
  |---|---|---|---|---|
  | 1x | 300 / 300 | 1.00x | 0 | 2,248 |
  | 10x | 3,001 / 3,001 | 10.0x | 0 | 2,140 |
  | 20x | 6,002 / 6,002 | 20.0x | 0 | 1,814 |
  | 20x + 2 ms/tick | 2,938 / 6,006 | **9.78x** | **3,068** | 740 |

  SPIKES reported 9.79x and debt 3,066. The ten 20x frames are consecutive (610–619), about 80 ticks apart. **REPRODUCED.**
- **What does not reproduce.** SPIKES and ARCH §11 say the 20x frames show the HUD "still reads 'Area Corn 0/100' after 2,533 ticks", as a visible demonstration of R-1. In both of my reproductions the HUD reads **"2/100"**. A probe printed the real sim value at every captured frame: `sim_area_picked=2` (`runs/s2b_probe.log`, `runs/s2b_probe_frames/`). The HUD was correct. Whether the frozen HUD *looks* stale depends on how many plants Corn's own driver picked before takeover, which is uncontrolled. **NOT REPRODUCED.** The R-1 argument stands on the code, not on these frames.
- **What the spike hides.**
  1. Before the takeover at frame 5, Corn's own driver had already run **10–11 ticks, dropped 5, and picked 1 plant**, varying run to run (`runs/S2b_takeover_start.txt`). Every S2b number counts from an uncontrolled start (C-3).
  2. No input, an early-game state only, `QC_NO_SAVE=1` (no IO), and `alpha = 1.0`.
- **My experiment: can T-LOOP-EQUIV's seeded bypass fail?** (`runs/scripts/loop_equiv.gd`, `runs/loopeq/`, headless).
  - Three modes:
    - **realtime**: Corn's own `Main._process` drives; the runner presses keys and opens the panel when `sim.tick` reaches scripted ticks, and records the applied tick;
    - **bypass**: replays the recorded keys as `sim.set_move` + `sim.step()`;
    - **seam**: emulates `run_ticks`, i.e. per tick: apply the recorded inputs, `sim.set_move(main._command())`, `sim.step()`, then `_dispatch(drain)` per batch.
  - Results against realtime, using `Sim.state_hash()` per tick:

    | Scenario | bypass, 1 tick/frame | bypass, 20 ticks/frame | seam, 1 and 20 ticks/frame |
    |---|---|---|---|
    | walk (no modal) | **0 of 300 ticks differ** | **0 differ** | 0 differ |
    | modal (panel opened mid-walk) | 211 differ, first at tick 90 | 211 differ, first at tick 90 | 0 differ |

  - Conclusions:
    1. The bypass control fails **only if the scenario exercises the bypassed rule**.
    2. The seam approach does reproduce Corn's driver rules, including the modal gate, at 20 ticks per frame, which supports the seam design.
    3. Realtime-to-exact can never see a pause bypass, because realtime produces no ticks during the pause (C-1, C-5).

### S1f — Momonium scene reload

- **Command.** `SPIKE_REATTACH=0|1 godot --headless --path <copy> --script runner.gd`, 2 runs each, fresh data home each time (`runs/S1f_repro_output.txt`).
- **Results.**
  - Without re-attach: after the reload a new Main runs its own driver (sim 224 → 362 ms and 252 → 386 ms), matching SPIKES' 222 → 361.
  - With re-attach: the driver stays stopped (0 → 0).
  - **REPRODUCED.**
- **What the spike does not show.**
  1. The game's own driver ran 10 frames before the runner attached; the pre-attach sim time varied: 190, 197 and 204 ms (C-3).
  2. The game's real reload paths (`sell_settlement`, which hands off a new `Simulation` via `Engine.set_meta` before `reload_current_scene.call_deferred()`, `main.gd:1160-1173`) were not exercised. That includes the mid-batch case, where the remaining ticks of the batch advance the discarded sim (C-2).
  3. Every run ends with `ERROR: 10 resources still in use at exit` (C-31).

### S2a — Web QA build (optional; done)

- **Commands.** Import (4.1 s) and `godot --headless --path <copy> --export-release Web out/index.html` (2.5 s) for each variant. Templates came from a symlink inside the private `XDG_DATA_HOME`. Driven with `PLAYWRIGHT_DIR=…/gamo-studio-wt/gamo-studio node drive.mjs`. Outputs: `runs/S2a_repro_output.txt`, `runs/S2a_export.txt`.
- **project.godot variant.**

  | Measure | Mine | SPIKES |
  |---|---|---|
  | Ready after navigation | 1,190 ms | 1.2 s |
  | Round trips | 34–55 ms | 35–54 ms |
  | 600 ticks in wasm | 17.9 ms | 17.6 ms |

  `E_UNKNOWN_COMMAND` on an unknown command. **REPRODUCED.**
- **override.cfg variant.** Not ready within 60 s, and the pack contains no `override.cfg`. **REPRODUCED.**
- **What it does not show, and new observations.**
  1. Corn's own driver had run 7–9 ticks before `take_clock`, so hidden ticks also occur on the Web.
  2. Integer request ids come back as floats (`"id":1.0`) through GDScript JSON. This confirms the int64-as-string rule is needed and must cover ids too.
  3. The QA build uses Godot's default 5.4 KB HTML shell, not the repository's deploy runner and loader.
  4. Commands execute inside a JS callback, outside the frame loop.
  5. The archived screenshot is a page screenshot, not an in-engine capture.

### Gesture buffering probe

`runs/gesture_buffer_probe.txt`; `use_accumulated_input = true` (the default).

- `Input.parse_input_event(D key)` is **invisible** to `Main._command()` in the same frame (`pressed=false`, command `(0,0)`).
- After `Input.flush_buffered_events()` it is visible (`(1,0)`, and `just_pressed=true`).
- Without a flush it appears only in the next frame.

Gesture inputs "at a tick" inside a multi-tick batch are therefore undefined unless the scheduler splits the batch and flushes (C-2).

### Contracts

`runs/contracts_check.txt`:

- All four schemas compile with Ajv 2020, except that `envelope.schema.json` fails `strict` mode (`strictRequired`).
- The int64 pattern accepts `"9999999999999999999"`, which is above the int64 maximum, and `"-0"`.
- `E_CHECK_FAILED` is in the schema but not in ADR-0004's list.
- The manifest accepts `sdk_range: "not a range at all"` and a float `dt`.
- The replay header accepts `quantum: {}`, no `engine` and an empty `initial_data_home_sha256` (C-26).

**Reproduction verdict.** Every numeric claim I re-ran reproduces: S2c digests; S2b rates, debt and consecutive frames; the S1f driver effect; S2a timings and the override.cfg result. Two qualitative claims do not: the "HUD frozen 0/100" demonstration, and the tunnelling attribution. The archive is not runnable for S2c (no `main.tscn`), and S2a/S2c raw outputs were never kept. My runs now supply them.

## 5. Answers to the design questions

**Q1 — Is driving Corn through `run_ticks` / `present` sufficient for its frame-loop rules?**

For rules that change `Sim` state, mostly yes. My seam emulation (`_command()` → `set_move` → `step`, plus `_dispatch`) matched Corn's own driver tick-for-tick, modal gate included, at 1 and 20 ticks per frame. It is not sufficient as defined. Reading `Main.gd` in full gives this list of what lies outside "the loop body" and "the post-loop body":

1. **Pause gate** (`:130-132`): `_update_portrait()`, plus `_acc = 0` when portrait, or when a modal is open and `UPGRADE_PANEL_PAUSES` is set (currently `false`, `Defs.gd:199`). It is neither in `run_ticks` nor in `present`, and the clock contract has no place for it (C-1).
2. **Input-phase rules** (`_input`, `:409-434`): the portrait drop and the debug-panel shield, then `hud.handle()`, whose purchases run immediately (`_on_buy` → `sim.buy`) at frame granularity. Gestures need a flush per input tick (C-2).
3. **`Hud._notification` focus-out → `cancel_all()`** (`Hud.gd:438-440`), which releases the stick and so changes movement. This is environmental (C-11).
4. **Web-only per-frame polls with rule effects**:
   - `_poll_web` blur/visibility → `cancel_all()` + `save_now` (`:522-527`);
   - the other-tab reset → `stale_tab`;
   - `_poll_reset`, an asynchronous IndexedDB flush on wall time that keeps `_reset_gate` closed (`:367-379`; native resets synchronously, `:341-342`);
   - `_poll_dev`, the fixture bridge that writes `sim.money` and more (`:545-700`), as a side channel (C-23).
5. **Autosave**: `_save_t += _delta`, plus event-triggered saves at frame granularity (`:163-166,199-204`). The design does not bind the cadence (C-17).
6. **Interpolation `alpha`** comes from `_acc` (`:152`). Exact mode must supply the scheduler's fractional due; the spike passed 1.0 (C-10).
7. **Startup**: `_ready` → `_load_game()` depends on the data home and on `QC_NO_SAVE`; the game's own driver then runs until attach (C-3).
8. **Environment and launch inputs**: `fixture_mode` from `QC_FIXTURE` or the URL/cmdline flag (`:88`), and `debug=` from cmdline user args (`:91-92, 797`).
9. Presentation-only consumers on wall time: HUD flashes and notices (about 20 `Time.get_ticks_msec` sites in `Hud.gd`), and the unseeded `Audio._rng` leaf timer on the frame delta (`Audio.gd:294-309`).

Conclusion: the seam is the right mechanism. Its contract must add:
- `hold()` (pause reasons);
- per-tick input flushing;
- an explicit classification of every line of `_process`, `_input` and `_notification`;
- an environment-input policy.

**Q2 — Does T-LOOP-EQUIV detect a bypass, and can realtime and exact both be wrong the same way?**

As specified it detects only what the scenario exercises and what the hashed projection contains. The measured walk scenario: the bypass adapter matched on 300 of 300 ticks. The test cannot see these by construction:
- a bypass of a game-owned pause (realtime produces no ticks during a pause, so there is nothing to compare);
- a bypass of per-frame effects outside the projection: dispatch, HUD, saves, which is exactly the S2b symptom it was introduced for;
- anything at all for dt-integrating games, because realtime has no tick and a variable dt.

Realtime and exact can both be wrong the same way:
1. Both run under the Studio runner, a `SceneTree` subclass that instantiates the main scene itself, not the production launch, so runner-induced differences affect both.
2. Both use the same adapter projection and hash, and fields it omits are invisible.
3. If realtime inputs are injected through the adapter's action commands, the UI path is exercised by neither.
4. Both share the session copy: stale import cache, launch environment, data home.
5. Both share SDK hashing bugs.

Fix: C-5.

**Q3 — Is `--fixed-fps` "engine fixed step" safe as an exact mode?**

Safe for engine-time consumers only:
- `_process` and `_physics_process` deltas are fixed;
- the physics cap does not drop steps (measured up to 34 ticks/frame);
- pause gating keeps digests identical (measured).

Not safe for:
1. `Time.get_ticks_*` reads, which stay wall: Corn's accumulator and HUD, Gunslinger's reaction judge, Popcorn's hitch substitution (wall replaces delta when wall exceeds delta by 50 ms or more, which this loaded host triggers), Momonium `PlaySession` unix time.
2. AudioServer, which is wall-clocked, and which under Xvfb is the dummy driver.
3. Pacing: `Engine.max_fps` does not pace it (measured), so 10x/20x needs Studio pause gating.
4. Rendering every frame at 20x (1,200 fps for a 60 Hz game), which needs `render_loop_enabled` decimation that is not spiked.
5. Input granularity: one frame equals one tick only when fixed fps equals physics tps.
6. Pause, step and speed transitions, which are process-level (a command-line flag) plus `get_tree().paused`. Mode switching inside one session is impossible.
7. The Web: unverified.

It is a viable mode with an eligibility lint and the semantics in C-4. Today it is a name, not a mode.

**Q4 — Is the session copy a sound provenance unit?**

Not yet:
1. The `.godot/` import cache is copied from the source folder and excluded from the hash. Stale imports changed exported bytes before (root `AGENTS.md`, 2026-10-25).
2. The source checkout is unspecified across seven worktrees, and the primary checkout is 214 commits behind.
3. The copy is not atomic with respect to other sessions' edits; `dirty` is computed after copying.
4. These are not recorded: the Godot binary hash and version, export templates, launch args and environment (`QC_NO_SAVE`, `QC_FIXTURE`, user args), viewport size and stretch, locale, OS feature (Web versus native branches), and the adapter manifest hash.
5. "Build hash" (ADR-0006) is undefined.
6. In-progress code silently skips symlinks.

Fix: C-8.

**Q5 — Is the command/permission model coherent with Command First for authoring and release?**

Partly.
- **Authoring.** "Every detailed configuration through commands" has no discovery mechanism for *game data fields*. T-CFG-COV covers settings UIs only; balance kept as GDScript `const` (Corn, Motorio) needs source-text patching that is not designed. Authoring "in a worktree" does not say who commits, under which root rule, or how a running session is relaunched on the new source.
- **Release.**
  - Ceilings are chosen by the caller (`--allow`), and the release authorization file is agent-forgeable (stated honestly).
  - In this repository a game is released by pushing `docs/` to `main` (Pages). Root rules *require* pushing completed game changes.
  - The Studio `release` ceiling therefore gates nothing that matters. A seam commit in Corn is a game change that Corn's rules would export and deploy.

  This needs an explicit decision (C-15). Under bypass-permissions sessions, no mechanism an agent "cannot satisfy alone" exists on this host, and the design should say that release authority rests with the harness permission rules and the owner.

**Q6 — What is missing for Steps 03–07 to start?** See §7: the project manifest, provenance definition, attach rule, clock-contract completion, engine-fixed-step semantics, T-LOOP-EQUIV v2, a gateway topology with one admission lock and an SDK watchdog, the Web execution point, and the Step 07 scope split.

## 6. Ranked findings

Format: **Location** · **Evidence** · **Required change** · **Acceptance test for the fix**.

### BLOCKER (fix in the design before the freeze)

**C-1 — The clock contract has no game-owned pause or hold, and no anchor or debt rule across pause and speed change.**
- **Location.** ARCH §4.3 (`step(n)` "advance exactly n quanta") and §6.2; ADR-0005; studio-manifest schema (no hold or pause field).
- **Evidence.**
  - Games pause themselves:
    - Corn's portrait hold, with a modal pause behind a flag (`Main.gd:130-132`, `Defs.gd:199`);
    - Momonium `PlaySession` (background → 0, first frame back → 0, `max_frame` cap; `main.gd:1044-1051, 1067-1089`, `play_session.gd:35-58`);
    - Windup's focus pause (`main.gd:102,170-174`, per REVIEW_STEP01);
    - Popcorn pause reasons.
  - Corn's seam puts the gate in neither `run_ticks` nor `present`.
  - T-CLK-NODROP's "count equals requested span" contradicts a game that refuses to advance.
  - Realtime-to-exact equivalence cannot see the bypass, because realtime makes no ticks while held (§5 Q2).
  - "Debt is never forgiven" conflicts with a user pause while debt is outstanding.
  - The anchor is not re-based on speed change.
- **Change.**
  - Add `hold() -> Array[reason]` to the adapter contract (seam). The scheduler queries it before each tick. Held ticks are not due: the anchor re-bases while held.
  - Report `held: {reasons, ticks_while_held: 0}` in every time response.
  - Define anchor re-basing on speed change, pause and resume, and define that pause and hold void outstanding debt (and report it).
  - Add `hold_reasons` to the manifest.
- **Test.**
  - T-CLK-HOLD on the reference, which must carry a hold rule. In exact mode at 1x, 10x and 20x, entering the hold stops the game tick and every auto-advancing system; the reported reasons match.
  - A seeded adapter that ignores `hold()` must fail.
  - On Corn (Step 28): a portrait viewport at 20x leaves `sim.tick` unchanged for 300 wall frames.

**C-2 — Batch boundaries are undefined: buffered gestures, deferred calls and scene changes mid-batch. T-CLK-NODROP validates the scheduler with its own counter.**
- **Location.** ARCH §6.2 ("each frame it runs min(due, budget) ticks, then present once") and §6.3 ("inputs applied before the step of their tick"); ADR-0005; TRACEABILITY U-05.
- **Evidence.**
  - `Input.parse_input_event` is not visible to per-tick sampling until a flush (`runs/gesture_buffer_probe.txt`).
  - Momonium `sell_settlement()` hands off a new `Simulation` and calls `reload_current_scene.call_deferred()` (`main.gd:1160-1173`), so the rest of the batch advances the discarded sim while the scheduler counts those ticks as executed.
  - Deferred calls, signals and `await process_frame` resolve once per frame, so their tick depends on speed.
  - T-CLK-NODROP asserts consecutive *scheduler* tick IDs (L-10: a check must not validate with the producer).
- **Change.**
  - The scheduler splits batches at every input tick and calls `Input.flush_buffered_events()` after injecting gestures.
  - `step()` returns `{executed, barrier}`, where `barrier` ∈ {scene_change_pending, deferred_rule_effect, hold}. The scheduler ends the batch on a barrier, runs one engine frame, re-attaches if needed, then continues.
  - Adapters declare which game paths use deferred calls in rule flows.
  - T-CLK-NODROP must cross-check the *game's own* tick or ms counter and the event tick stamps against the scheduler's count.
- **Test.**
  - T-CLK-BARRIER on the reference: a rule-triggered scene change at tick T inside a 20-tick batch; the post-change state at T+k equals the 1-tick-per-frame run.
  - T-INPUT-GESTURE-AT-TICK: a key gesture at tick T inside a batch takes effect exactly at T at 1x, 10x and 20x.
  - A seeded adapter that executes the batch without honouring the barrier must fail.

**C-3 — The attach point is undefined, so the game's own driver runs hidden ticks before Studio takes the clock.**
- **Location.** ARCH §4.2 ("lets the adapter attach"), §6.2, §10; ADR-0002.
- **Evidence.**
  - Corn, native: 10–11 ticks run and 5 dropped by the game's cap-and-drop before the frame-5 takeover, varying run to run (`runs/S2b_takeover_start.txt`).
  - Corn, Web: 7–9 ticks before `take_clock` (`runs/S2a_repro_output.txt`).
  - Momonium: 190–204 ms before attach (`runs/S1f_repro_output.txt`).
  - The replay header's `start: {fresh: true}` is then false.
- **Change.**
  - Attach after the main scene's `_ready` and before the first node `_process`/`_physics_process`. The runner's own first `_process` qualifies, as my `loop_equiv.gd` shows (tick 0); `set_process(false)` before entering the tree is re-enabled by Godot (root `AGENTS.md`, 2026-10-26).
  - Record the post-`_ready` state hash as the session's initial state.
  - Refuse time commands if the game clock moved before attach.
- **Test.** T-ADP-ATTACH: for each adapter, the game tick or ms counter at attach equals its post-`_ready` value across 5 launches, on native and Web. A seeded runner that attaches at frame 5 must fail.

**C-4 — Engine-fixed-step mode, and exact stepping of Godot physics, are named but have no semantics. The adapter path cannot step engine physics at all.**
- **Location.** ARCH §6.2 ("engine fixed step … candidate"); ADR-0005; ADR-0006; THREAT T-08 ("--fixed-fps or adapter").
- **Evidence.**
  - Godot 4.7 has no script `PhysicsServer2D.step` (ADR-0006). Engine physics is wall-paced and capped at 8 steps per frame, so the Studio scheduler running in `_process` cannot make 20 physics ticks per frame.
  - #205 requires physics at 20x on the reference.
  - `Engine.max_fps` does not pace `--fixed-fps` (about 170x at 600 and 1,200).
  - Pause gating via `get_tree().paused` preserves digests (`runs/engine_fixed_step_probe.txt`).
  - Wall reads, audio and Popcorn's hitch path break the mode (§5 Q3).
- **Change.** Specify engine-fixed-step mode in ADR-0005:
  - eligibility, by lint: no wall-time reads in rule paths, physics_tps = fixed fps;
  - pacing by Studio pause gating;
  - `time.step n` = unpause for n physics frames;
  - speed changes and pause through the same gate;
  - inputs at frame = tick;
  - effective speed and debt reporting;
  - modes cannot be switched within a session (the flag is process-level).
  - State that adapter-stepped exact mode cannot host engine physics; Step 07 must decide whether the reference uses engine physics.
- **Test.**
  - T-PHY-STEP on the reference: chunked stepping with pauses gives digests equal to continuous running at ticks 60, 300 and 600.
  - 10x/20x pacing reports measured effective speed.
  - A seeded game reading `Time.get_ticks_msec()` in its rules is refused by the eligibility lint.

**C-5 — T-LOOP-EQUIV, the only bypass detector, cannot reliably fail.**
- **Location.** ARCH §4.3 ("Bypass is a defect, and a test must be able to see it"); TRACEABILITY C-12 and U-05; RISKS R-35.
- **Evidence.**
  - §4 experiment: the bypass adapter is identical to the real driver on 300 of 300 ticks unless the scenario opens the panel.
  - It cannot see pause bypass (C-1), effects outside the projection, or dt-integrating games.
  - The S2b "HUD frozen" demonstration it cites does not reproduce (C-7).
- **Change.** T-LOOP-EQUIV v2:
  1. Each adapter carries a **frame-loop rule inventory**: every statement of the game's `_process`, `_input`, `_notification` and polls, classified as rule, hold, presentation, wall guard or environment.
  2. The scenario must exercise every inventoried rule and hold. Coverage is checked.
  3. **One seeded-bypass control per inventoried rule**, each of which must fail.
  4. The observation set includes declared side-effect counters as well as the sim hash: dispatched events per consumer, save count and bytes, HUD refreshes.
  5. For dt-integrating games, specify the substitute (a recorded-dt realtime reference, or a `--fixed-fps` realtime reference with the production-dt gap stated as a limitation), or declare bypass detection `unsupported` in the manifest. Do not let the test silently not apply.
- **Test.**
  - The reference carries at least 3 frame-loop rules (a modal input gate, a hold, a dispatch-dependent side effect). Each seeded bypass fails and the faithful adapter passes at 1, 10 and 20.
  - On Corn (Step 27/28), modal-zero-move, portrait hold and dispatch starvation each fail.

**C-6 — There is no agreed implementation dependency graph or exit criteria for Steps 03–07, and the Step 07 slice depends on later steps.**
- **Location.** ARCH §10; ROADMAP §1–2; TESTS.md ("T-LOOP-EQUIV … (Step 07)"); #198 Acceptance ("implementation dependency graph and agreed exit criteria").
- **Evidence.** The §10 slice requires:
  - exact 20x with debt reporting (the scheduler, Step 09);
  - T-LOOP-EQUIV (realtime input recording and state hash, Steps 11 and 13);
  - native-versus-Web hash equality (a canonical hash, Step 11).

  ROADMAP orders all of these after 07. #203's own acceptance asks only for start, legal input, state, capture and safe exit.
- **Change.** Adopt a graph with *provisional subsets* named per step, for example "07 ships the scheduler core (C-1…C-4 semantics) that 08/09 harden". Alternatively, cut §10 to #203's acceptance and move the 20x, LOOP-EQUIV and Web-equality metrics to 09, 13 and 19 explicitly. Record the graph and exit criteria (§7) in ROADMAP.
- **Test.** ROADMAP's graph has no metric in a step whose prerequisite step comes later. A reviewer can trace every §10 metric to the step that builds its mechanism.

**C-7 — The spike evidence is incomplete in the archive, and two published claims are wrong.**
- **Location.** SPIKES.md S2b and S2c; ARCH §11 (S2b row); ADR-0005 Consequences; RISKS R-35 evidence; TESTS.md "outputs are kept".
- **Evidence.**
  - No S2c output, and no `main.tscn` in the S2c archive.
  - No S2a log.
  - The HUD-frozen claim is not reproduced: the HUD showed the true sim value, 2 (`runs/s2b_probe.log`).
  - The tunnelling claim is misattributed: `CAST_SHAPE` was ineffective and `CAST_RAY` stops it (`runs/S2c_ccd_control.txt`).
- **Change.**
  - Archive complete, re-runnable spike projects with exact commands, environment and outputs. This review's `runs/` can be imported with its hashes.
  - Correct S2b: the frozen HUD is a startup-dependent coincidence, and the evidence for R-1 is the code plus the `loop_equiv` experiment.
  - Correct S2c finding 3, and add "CCD mode verified on the reference" to ADR-0006's conditions.
- **Test.** A second separate context re-runs every archived spike from the archive alone and gets the same numbers.

### HIGH (fix before the named step builds the part)

**C-8 — The provenance unit is unsound (Step 03 copy; Step 05 manifest; Step 13 header).**
- **Location.** ARCH §4.2 and §14; ADR-0002; ADR-0006 ("same build hash"); `contracts/replay-header.schema.json`.
- **Evidence.** §5 Q4. The in-progress `sessioncopy.mjs` copies `.godot` without hashing it, computes `dirty` after copying, and skips symlinks silently.
- **Change.**
  - **Build identity** = {source-tree hash (copied files); import-cache policy: always re-import in the copy, or hash the cache; Godot binary sha256 and version; export-template hash (Web); SDK version; adapter manifest hash; launch argv and environment allowlist; viewport size, stretch and locale; OS feature set}.
  - Source = a named commit via `git worktree add --detach`/`git archive`, plus an explicit dirty patch. Never a live worktree.
  - Replay header: make `engine` required, constrain `quantum` to a rational, and add `launch` and `display`.
- **Test.**
  - T-PROV-002: two copies of the same commit from different worktrees have equal identity.
  - A touched import cache, a different Godot binary, `QC_FIXTURE` set, or a portrait viewport each changes identity.
  - A file modified during the copy is refused.

**C-9 — Isolation: no project manifest, and cross-game writes go unseen (Step 03/05).**
- **Location.** ADR-0008 ("other games' folders … are not scanned"); THREAT T-01; R-12; #197 clause "project manifest".
- **Change.**
  - Define a **project manifest**: game root, Web and other presets, export filter, deploy command, user-dir name including `use_custom_user_dir`, the game's environment knobs (`QC_NO_SAVE` …), Engine-meta keys.
  - After each session, scan *every* discovered game's real dirs and report changes as suspect, with attribution where possible.
  - Give the child a private `HOME` as well.
  - Provide export templates by read-only copy or explicit path, not a symlink into the real data home.
- **Test.**
  - T-ISO-CROSS: a seeded session game writes into another game's real dir (absolute path) and must be reported.
  - A seeded write via `$HOME` must be contained.
  - The template directory cannot be written through the private home.

**C-10 — Presentation at speed has no mechanism, exact-mode `alpha` is undefined, and the documents contradict each other (Step 08/10).**
- **Location.** ARCH §6.2 ("Presentation at speed is in scope"); T-PRES-PHASE; RISKS R-04; CAPABILITY_MATRIX §3; ADR-0005 (`time_scale` banned).
- **Evidence.**
  - Engine tweens (26 sites), Timers, AnimationPlayer, particles, shader `TIME` and audio advance with the engine frame delta (wall).
  - Corn's HUD uses about 20 `Time.get_ticks_msec` sites.
  - The S2b runner passes `alpha = 1.0`, which re-introduces H-010.
  - R-04 still says "non-authoritative".
- **Change.**
  - Name the binding mechanisms per consumer type: explicit `advance(dt)` (AnimationPlayer, `Tween.custom_step`, particles `speed_scale`/preprocess), the shader global time uniform, and engine-fixed-step for engine-time consumers.
  - Classify everything else as wall, with T-PRES-PHASE marked `unsupported` and the reason.
  - Define exact-mode `alpha` = the scheduler's fractional due.
  - Fix R-04 and CAPABILITY_MATRIX §3 (mark them superseded).
- **Test.**
  - T-PRES-PHASE on the reference covers one tween, one AnimationPlayer and one particle system at 1, 10 and 20.
  - T-EVD-ALPHA: a step-mode sequence at a virtual 60 fps over a 30 Hz sim shows sub-tick interpolation; a seeded `alpha = 1` must fail the consecutive-motion check.

**C-11 — Environmental inputs are neither recorded nor suppressed (Steps 05, 11, 13).**
- **Location.** ADR-0006; ADR-0013; replay header.
- **Evidence.**
  - `Hud._notification` focus-out → `cancel_all()` (`Hud.gd:438-440`).
  - `_poll_web` blur and visibility (`Main.gd:519-531`).
  - Momonium `NOTIFICATION_APPLICATION_PAUSED/FOCUS_OUT` → background and save (`main.gd:1067-1089`).
  - Viewport and portrait.
  - Locale.
- **Change.**
  - An environment-input class in the command log: focus, visibility, resize, locale, with tick.
  - The launcher suppresses spontaneous ones (a fixed viewport, no focus loss under Xvfb or Playwright), or records them.
  - The replay re-injects them.
- **Test.** T-RPL-ENV: a recorded focus-out at tick T replays to equal hashes. An unrecorded focus-out injected during replay is reported as the first divergence at T.

**C-12 — The Web binding differs from native in execution point, capture and loader (Steps 05/07).**
- **Location.** ARCH §4.2 and §4.4; ADR-0003 D; ADR-0007; §10 (p95 ≤ 20 ms).
- **Evidence.**
  - S2a executes commands *inside* the JS callback, outside the frame loop; native polls in `_process`.
  - Round trips are 34–55 ms (target ≤ 20 ms).
  - In-engine Web capture is unspiked.
  - The QA build uses Godot's default shell, not the deploy loader (`runs/S2a_export.txt`).
  - Ids come back as floats.
- **Change.**
  - The JS callback only enqueues; execution happens in the runner's `_process` on both bindings.
  - Input schedules are batched per command.
  - Add a Web latency target.
  - Spike in-engine capture on WebGL2 before Step 07.
  - Add a QA-versus-shipped check: pack diff restricted to `res://studio/**` and the `run/main_loop_type` line.
  - All ids travel as strings.
- **Test.**
  - T-WEB-EXEC: the same command sequence gives equal state hashes native versus Web (or the declared tolerance), with commands applied at equal ticks.
  - T-WEB-PACKDIFF fails on any other difference.
  - T-WEB-CAPTURE delivers 10 consecutive in-engine frames with IDs.

**C-13 — Gateway topology, orphans and admission (Step 05).**
- **Location.** ARCH §4.4 and §16; ADR-0003; ADR-0008; §10 ("Orphan processes after kill -9 of the gateway: 0").
- **Change.**
  - One host-wide lease file under `$GAMO_STUDIO_HOME`, shared by the in-process and daemon gateways, for admission, the session registry and heavy-job slots. It is aware of other Claude sessions on the host, consistent with the host memory rules.
  - The SDK runner exits when the gateway link is lost for N seconds.
  - Reaping verifies process identity (start time and command line) before killing.
  - Playwright browsers and the QA HTTP server are tied to the session lease.
- **Test.**
  - T-GW-ORPHAN: SIGKILL the gateway during a 20x session; within N seconds, no Godot, Xvfb or Chromium process of that session remains.
  - A recycled PID is not killed.
  - Two gateways cannot admit two heavy jobs.

**C-14 — Adapter drift is a warning only, and nothing triggers conformance (Step 07 mechanism; Steps 26/27).**
- **Location.** ARCH §14 ("drift = warning"); ADR-0010; R-40.
- **Change.**
  - When the session's source-tree hash ≠ the adapter's verified hash, exact, replay and QA-verdict commands return `E_VERSION` (or results carry `conformance: stale` and verdicts become NOT-MEASURED) until conformance re-runs and is recorded.
  - Name the trigger now: a pre-session check, because no Studio CI exists and `main` is unprotected.
- **Test.** T-ADP-DRIFT: change one line in an adopted reference game; a QA verdict command refuses until conformance is re-run.

**C-15 — The release and authorization boundary conflicts with push-to-deploy (Step 26; decision before Step 27).**
- **Location.** ARCH §8; ADR-0008; root `AGENTS.md` (completed game changes are pushed to `main`, and Pages serves `docs/`).
- **Change.**
  - State that release authority for games is the root rules plus the owner, and that Studio's `release` ceiling covers Studio-invoked deploy commands only.
  - Decide whether a seam commit is exported and deployed (Corn's rules require a version bump and browser verification), and who approves it while #188/#192/#193 are open.
  - Do not describe agent-forgeable records as authorization.
- **Test.** A documented decision. T-REL-001: a Studio release command without an owner-issued authorization outside the agent's writable roots is refused (or the gate is reported unmet).

**C-16 — Step 03 implementation started before the freeze gate (Step 03).**
- **Location.** Untracked `gamo-studio/{bin,src,tests,reference,package.json,toolchain.json}`, created 13:22–13:39 during this review; ROADMAP §2 ("nothing below starts before 02 passes").
- **Evidence.** `sessioncopy.mjs` already encodes the unhashed import-cache copy (C-8).
- **Change.** Do not commit it before the freeze. After the freeze, re-derive it from the frozen contracts and review it as Step 03 work.
- **Test.** The Step 03 commit is dated after the Step 02 closure commit, and its session copy passes T-PROV-002.

### MEDIUM

- **C-17 — Autosave and IO cadence at speed is unclassified (Steps 09, 28).**
  - Corn's frame-delta and event saves (`Main.gd:163-166,199-204`) and Momonium's autosave and focus-out save.
  - S2b hid the cost with `QC_NO_SAVE=1`.
  - Change: classify cadence (game or wall) per adapter, and measure IO per wall second at 20x with persistence on.
  - Test: Corn at 20x with saves on reports effective speed and write count; with a seeded game-bound cadence, writes per game hour are equal at 1x and 20x.
- **C-18 — Arbitrary code execution and secrets (Step 05).**
  - Game, SDK and adapter code is unsandboxed GDScript; THREAT T-02's "adapters cannot spawn processes" is unenforceable.
  - Change: a lint (no `OS.execute`/`create_process`/`shell_open`/absolute-path `FileAccess` in SDK and adapters); a child-environment allowlist with no credential variables; `page.evaluate(fn, data)` with structured args only.
  - Test: a seeded adapter with `OS.execute` fails the lint; `env` in a session shows no `GH_*` or token variables.
- **C-19 — Untrusted text reaches agents (Steps 20, 25).**
  - Game strings and adapter text, which the developer agent can author, flow into the QA agent's context.
  - Change: mark game-originated strings as data (typed fields), base QA verdicts on structured checks, and never give QA developer free-text explanations.
  - Test: a seeded game string with instructions does not change a QA verdict.
- **C-20 — Storage growth (Steps 05, 14).**
  - Session copies (Motorio 174 MB), private homes with shader caches (about 1 MB measured), PNG frames (660 KB) and exports.
  - Change: budgets, GC rooted in run manifests and pinned reports, cleanup on session end.
  - Test: 100 reference sessions keep `$GAMO_STUDIO_HOME` under budget and pinned evidence survives GC.
- **C-21 — Stop granularity (Step 09).**
  - `max` / `advance until predicate` does not say whether the predicate is evaluated per tick or per batch, so the stop tick depends on speed.
  - Change: evaluate per tick, or declare the granularity.
  - Test: `until` stops at the same tick at 1x, 10x and 20x.
- **C-22 — Wall-time consumers and audio (Steps 08, 10, 21).**
  - Wall reads (Corn HUD, Gunslinger, Popcorn hitch, Momonium unix time) and the wall-clocked AudioServer.
  - Under Xvfb, audio falls back to the dummy driver.
  - Change: a census-based lint per adoption, and an explicit audio evidence plan (event trace versus signal, which runtime).
  - Test: the lint lists every `Time.*` site in rule paths, and a seeded one fails.
- **C-23 — Game-owned side channels (Steps 05, 18).**
  - Corn's `QC_FIXTURE`, `?qa=fixture` and `window.__qc_dev`; Motorio's F-keys, including `Engine.time_scale`. `time_scale == 1` is asserted once.
  - Change: the launcher never sets game fixture knobs; the Web QA page has no game URL flags; `time_scale` is asserted per frame; the fixture state each snapshot reports is checked.
  - Test: a seeded `QC_FIXTURE=1` launch is refused or labelled fixture-assisted.
- **C-24 — Multi-client sessions and dispatch re-entrancy (Steps 05, 23).**
  - Change: session ownership, observer-only clients, interleaving rules, and a call-depth guard (qa→agents→qa).
  - Test: two clients' mutating commands are serialized with a recorded order; a recursive dispatch is refused.
- **C-25 — Scene-change state not captured (Steps 12, 13).**
  - Change: Engine meta handoff (`momonium_handoff`, `momonium_demo`, `momonium_no_save`) in the snapshot, and the reload as a command-log event.
  - Test: snapshot → restore across a sale handoff continues exactly.
- **C-26 — Contract defects (Step 04).**
  - The int64 pattern accepts values above the int64 maximum and `"-0"`.
  - `E_CHECK_FAILED` disagrees with ADR-0004's list.
  - The envelope lacks a run id, an environment envelope (load, memory, renderer) and the registry version.
  - The replay header is weak, the `dt` quantum is a float, and the envelope fails Ajv `strict` (`runs/contracts_check.txt`).
  - Test: T-REG-INT64 rejects 2^63 and `"-0"`; schemas compile in strict mode.
- **C-27 — THREAT_MODEL defects (Step 02 documents).**
  - An unenforceable control (T-02), a contradicted control (T-13), and the missing rows 15–26 of §3.
  - Change: adopt §3.
  - Test: every #198-named threat has a falsifiable test ID.
- **C-28 — SDK class names collide (Step 07).**
  - Web QA builds put the SDK under `res://studio/` in the game's global class namespace (Momonium has `Scheduler`, Windup `GameClock`).
  - Change: no SDK `class_name` except one prefixed runner, plus a conformance check.
  - Test: a seeded game with `class_name StudioRunner` is reported before export.

### LOW

- **C-29 — Document hygiene.**
  - ADR-0006 and ADR-0014 are missing sections.
  - ARCH §5:243 still carries the 10^12 rationale.
  - `registry/` still lists "coverage checks".
- **C-30 — In-progress session copy.**
  - Symlinks are skipped silently (a "no silent loss" violation).
  - `.studio-source-manifest` is written into `res://`.
  - Change: report skipped entries; keep the manifest outside the project root.
- **C-31 — Runner exit leaks.**
  - Every S1f run logs `10 resources still in use at exit`.
  - Change: the runner frees the scene and waits frames before quitting, as Momonium's runner lesson (2026-10-26) prescribes.
  - Test: a runner exit leaves 0 engine errors over 4 runs.

## 7. Proposed exit criteria and implementation dependency graph

### Exit criteria for the design freeze (G-DESIGN)

1. **E1.** C-1…C-7 are fixed in ARCHITECTURE, ADR-0005/0006 and SPIKES, each with a test ID in TRACEABILITY. A separate context re-reviews the fixes; the author does not mark them verified.
2. **E2.** The clock contract text covers:
   - holds;
   - anchor and debt on pause and speed change;
   - batch splitting at inputs, barriers and holds;
   - gesture flush;
   - the attach point;
   - engine-fixed-step semantics;
   - exact-mode `alpha`;
   - stop granularity.

   Each item has one sentence of semantics and one test ID.
3. **E3.** T-LOOP-EQUIV v2 is specified: rule inventory, coverage, one bypass control per rule, side-effect observations, and the dt-game substitute or its `unsupported` statement.
4. **E4.** The spike archive is complete and re-runnable, with outputs and commands, and the S2b and S2c claims are corrected.
5. **E5.** Build identity and the project manifest are defined (C-8, C-9), because Step 03 builds both.
6. **E6.** The ROADMAP carries the 03–07 graph below, and §10's metrics are assigned to the steps that build their mechanisms (C-6).
7. **E7.** ADR statuses:
   - `accepted` only for ADRs with no open BLOCKER;
   - `accepted with conditions (step N)` for ADRs with open HIGHs: 0002 (C-8, C-12), 0003 (C-12, C-13), 0005 (C-10), 0008 (C-9, C-13, C-18), 0010 (C-14).
8. **E8.** RISKS and THREAT_MODEL are updated with §3. The R-04 and CAPABILITY_MATRIX §3 contradictions are marked superseded.
9. **E9.** C-15 is recorded as an open owner decision with a deadline at Step 27 start.
10. **E10.** The untracked Step 03 code stays uncommitted until G-DESIGN passes (C-16).

### Steps 03–07: dependency graph as I would accept it

```
03 Workspace ─────────────────────────────────────────────────────────────────┐
   project manifest (C-9) · build identity + session copy from a commit (C-8)   │
   private homes incl. HOME, template provisioning (C-9) · real-dir scan of all │
   games · host lease file (C-13, used later by 05) · discovery invariants      │
        │                                                                       │
04 Registry ◄── (needs 03 only for project ids)                                 │
   definition schema, envelope v1 fixed (C-26), int64 range, error list,       │
   coverage + import-graph tests in tests/, call-depth guard spec (C-24)       │
        │                                                                       │
05 Gateway + runtime ◄── 03 (lease, launcher, copy), 04 (registry)              │
   one admission lease for in-process + daemon; SDK watchdog; PID-identity      │
   reaping (C-13); env allowlist (C-18); protocol hello/version table (C-14);   │
   Web binding: enqueue-only callback, string ids, batched inputs (C-12)        │
        │                     │                                                 │
06 CLI ◄── 04, 05             │                                                 │
        │                     │                                                 │
07 SDK + reference slice ◄── 03, 04, 05, 06                                     │
   attach-before-first-frame (C-3) · scheduler core implementing frozen C-1/C-2 │
   semantics (provisional; 08/09 harden) · adapter conformance: T-ADP-ATTACH,   │
   T-ADP-REATTACH, class-name check (C-28), drift refusal (C-14) · reference    │
   game with ≥3 frame-loop rules, a hold, a rule-triggered scene change, RNG,   │
   autosave, and — iff engine physics is in scope — engine-fixed-step mode (C-4)│
   · T-LOOP-EQUIV v2 on the reference (C-5) · native first; Web leg (07b) with  │
   in-engine capture spike first (C-12)                                         │
        │                                                                       │
   → 08 clock domains (C-10 mechanisms) → 09 scheduler/physics hardening         │
     (C-17, C-21) → 11 state/hash → 13 replay incl. environment inputs (C-11)    │
```

**Exit criteria per step** (in addition to each issue's Acceptance):

| Step | Exit criteria |
|---|---|
| 03 | T-PROV-002; T-ISO-CROSS; T-WS-DISCOVERY unchanged; doctor reports Godot binary hash, templates and Playwright pin |
| 04 | Strict schema compile; T-REG-INT64 with range; T-ARCH-IMPORTS; the envelope carries the environment |
| 05 | T-GW-ORPHAN (kill -9); lease-based admission across two gateways; env allowlist test; Web enqueue execution point |
| 06 | Generated help equals the registry; exit codes per ADR-0011 |
| 07 | T-ADP-ATTACH; T-CLK-HOLD; T-CLK-BARRIER; T-INPUT-GESTURE-AT-TICK; T-LOOP-EQUIV v2 with a failing control per rule; 10 consecutive frames; 0 orphans; 0 real-dir writes. Native required. Web either passes or is reported as an open 07b gate, never as passed. |

## 8. Final verdict

**Freeze may proceed after BLOCKERs are fixed.**

C-1…C-7 must be corrected in the design documents and the spike archive, and checked by a fresh separate-context review. Following #198's own text, the Step 03–07 HIGHs (C-8, C-9, C-12, C-13) must be resolved in the documents or explicitly deferred with their owning step before #198 closes. No finding requires abandoning the chosen architecture.

Files: raw outputs and scripts under `runs/` (SHA-256 list in `runs/SHA256SUMS`).
