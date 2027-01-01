<!--
Provenance (GAMO Studio Step 00, issue #196)
- Subject: defect and process-failure history.
- Produced 2026-12-14 by a separate read-only audit agent (Claude Fable 5.2 subagent, own context) against
  commit 427335f8. The agent ran no game, test, export or server; it read source, docs and GitHub issues.
- Claims marked INFERRED are reasoning from code, not observation. Measured baselines are in ../BASELINES.md.
- Corrected on 2026-12-14 after the review by a separate agent context (../REVIEW_STEP00.md); every change is listed in the Errata section at the end of this file.
- Synthesis and decisions: ../AUDIT.md.
- Line numbers refer to commit 427335f8 and will drift.
-->

# GAMO repository — evidence-based history of defects and process failures

Input to the GAMO Studio baseline audit. Compiled 2026-12-14, read-only.

**Sources actually read**
- GitHub `7bvcxz/gamo`: all 228 issues listed; completion-report comments read for #65, #76, #79, #80, #113, #117, #124, #158, #159, #161, #166, #173, #184, #186, #187, #188, #192, #193, #194, #195 (others by title only).
- `/home/merti/Workspace/gamo-studio-wt/AGENTS.md` (611 lines), section "실수와 교훈" (line 158 onward, ~300 dated entries, 2026-07-20 … 2026-12-13), read in full.
- Spot confirmation: `quadrillion-corn/design/QA_AND_DEBUG.md` §6, `popcorn-glory/TESTS.md`, `motorio/TESTS.md`, `momonium/PROGRESS.md`.

**Conventions.** "AGENTS <date>" plus a `g:`-prefixed quoted Korean phrase = the lesson entry of that date; the phrase is a literal substring to `grep -F` in AGENTS.md (all phrases were machine-checked against the file). Numbers are quoted from the sources; "(unverified)" marks anything inferred. Issue bodies are rewritten mid-run (see A.3), so the completion comments are treated as the record.

This appendix cites issue numbers and grep-able AGENTS.md phrases rather than `file:line` (only the Errata table at the end names lines), and a "Detected:" clause that names no source is the compiler's reading of the cited report or lesson, not a quoted fact.

---

## A. Issue inventory

### A.1 By game

| Game / series | Issue numbers | Count | Closed | Open | Closed between |
|---|---|---|---|---|---|
| momonium Steps 01–93 (`[momonium-stepNN]`, issue # = step #) | #1–#93 | 93 | 93 | 0 | 2026-10-25 … 2026-11-02 |
| windup Steps 01–12 | #94–97, #102–105, #109, #111–113 | 12 | 12 | 0 | 2026-11-03 |
| popcorn-glory Steps 01–12 | #98–101, #106–108, #110, #114–117 | 12 | 12 | 0 | 2026-11-03 … 11-04 |
| momonium Steps 94–101 (Fun Lab C+/E+ tracks) | #118–#125 | 8 | 8 | 0 | 2026-11-03 … 11-04 |
| popcorn-glory Steps 13–48 (issue # = step + 113) | #126–#161 | 36 | 36 | 0 | 2026-11-16 … 11-22 |
| incre POCs (snowball-relay, bubble-wrap-empire) Steps 01–05 | #162–#166 | 5 | 5 | 0 | 2026-11-25 |
| quadrillion-corn Steps 01–18 (#167–184), 04\* (#185), 07\* (#186), 19–27 (#187–195) | #167–#195 | 29 | 26 | 3 | 2026-12-12 … 12-14 |
| gamo-studio Steps 00–32 | #196–#228 | 33 | 0 | 33 | — |
| motorio, gunslinger, looproom, nowhere | none | 0 | — | — | history only in AGENTS.md (motorio 2026-07-20 … 09-29; gunslinger 08-07/08; looproom 08-09; nothing recorded for nowhere) |

Total 228 (192 closed, 36 open). No labels are used on any issue.

### A.2 Currently open game issues (from their latest completion-report comments)

- **#188 quadrillion-corn Step-20, Google Drive asset integration** — partial, build v0.1.4 (commit `94f82f12`, report 2026-12-13). Integrated: Drive `QC_AssetPack_v02_A.png` → 80 cells → `pack2` atlas with per-sprite provenance; robots (3 roles × empty/loaded), popcorn machine idle/running, seasoning machine. `test_art` 153 pass, Playability Gate all pass. **Unmet:** fence/gate, 4-direction farmer, tools, basket, trees, decorations and ground not replaced (the pack's ground is pre-projected isometric tiles, unusable in the top-down ground shader); popcorn "running" frame is drawn in FxLayer and can cover the player; **no 10-consecutive-frame verification for robots or popcorn processing**. Tracked together with #193.
- **#192 quadrillion-corn Step-24, spectacle / balance / full visual gate** — partial, v0.1.8 (`1656c616`), public verified at v0.1.10 (`play_tools` 62/62). Done: throughput-curve tool and tool re-pricing, `test_tool_adversarial` (35 checks, incl. equal state hash over two identical runs). Full gate once: 16 pass / 1 fail (`play_equipment` reload check failed twice at load ≈12; passes alone). **Unmet:** optional camera shake + reduced motion, per-tool SFX, golden-discovery VFX review and pre-harvest-cue check, before/after sheets and formal 10-frame sheets for every tool (only Step 23 `fx_demo` frames exist), re-verification of three talent builds and of direction / chest anchor, off-screen robot counts, formal p95/memory; late tools still pay back in hundreds of minutes at upgrade level 0; no human or real-device test.
- **#193 quadrillion-corn Step-25, fixed-grid pack + in-game scale** — partial, v0.1.9–0.1.10 (`c1a7ab91` / `443e6cb1`). Adopted only `02_tool_icons.png` (11 cells of 128×128, `check_gridpack.gd` 11/11: SHA-256, cell bounds vs manifest within 1–2 px, transparent margin ≥7, no bleed). Gate once: 16/17 (`play_upgrades` bought 2 of 3 at load ≈11–13; 58/58 alone). **Unmet:** handheld/large tool world sprites (grip point, direction and baked FX not annotated; must be reconciled with the Step 19 chest anchor), character pose candidates (basket baked in, direction unverified), crop states (baked soil), robots/factory/logistics/buildings/props/FX sheets not verified or integrated; world-scale validation and 10-frame sequences cover UI icons only; no real device.

### A.3 Process observations from the issue stream
- Prompts change while running: #173's second comment replaces "wait for approval before Step 08" with a continuous-run contract; #188 and #193 received follow-up comments that append Steps 21–24 and 26–27; #192's body carries a "latest owner clarification (2026-12-13)" block.
- The quadrillion-corn reports do not all state the same measurement limits. Of the nine read here (out of 29 issues), only #184 and #186 give the full set: headless Chromium with software GL, a shared host at load 10+, no real handset, no human evaluation, HeyDive registration pending owner approval. #173 lacks the load figure; #187 and #195 lack the human-evaluation line; #192 says "no human fun score, no handset test" and gives a load figure only for the suite that failed; #193 says "no handset test" and likewise gives a load figure only for its failed suite; #194 says only "no handset test"; #188's report states none of them (comment texts re-read 2026-12-14).
- #187 was opened because the **owner** found mirrored/misanchored characters on the public build after Steps 01–18 had closed green.

### A.4 GAMO Studio roadmap (listed only, not analysed) — all OPEN
#196 Step-00 Master Roadmap/Audit · #197 Step-01 Architecture & ADRs · #198 Step-02 Architecture Challenge · #199 Step-03 Workspace/Toolchain/Isolation · #200 Step-04 Typed Command Registry · #201 Step-05 Command Gateway/Sessions/Job Control · #202 Step-06 CLI First · #203 Step-07 Godot Runtime SDK · #204 Step-08 Universal Game Clock · #205 Step-09 Fixed-Tick Scheduler/No-Loss Acceleration · #206 Step-10 Time-Aware Animation/FX/Audio/UI · #207 Step-11 State Inspection/Telemetry · #208 Step-12 Snapshot/Checkpoint/Save Migration · #209 Step-13 Deterministic Replay · #210 Step-14 Capture and Evidence Pipeline · #211 Step-15 Asset Studio · #212 Step-16 Animation Studio · #213 Step-17 Game Data/Transactional Config · #214 Step-18 Scenario Lab · #215 Step-19 Time Scale Equivalence Lab · #216 Step-20 AI Team/Independent QA Roles · #217 Step-21 Quality Gate/Defect Lifecycle · #218 Step-22 Gameplay QA/Balance Studio · #219 Step-23 Web Editor Shell · #220 Step-24 Editor Modules · #221 Step-25 MCP Adapter · #222 Step-26 Build/CI/Release Gates · #223 Step-27 Quadrillion Corn Pilot (baseline) · #224 Step-28 Quadrillion Corn Pilot (clock, 20x) · #225 Step-29 Motorio Pilot · #226 Step-30 Remaining Games · #227 Step-31 New Game Template · #228 Step-32 Final Audit.

---

## B. Defect / failure catalogue (70 cases)

Each block: what happened → how detected → root cause → fix → evidence.

### B.1 Visual direction, mirroring, anchor drift

- **H-001** · 2026-12-13 · quadrillion-corn — Character faced the wrong way and the mirrored sprite was drawn 64 game px to the right of its feet; idle/walk flickered at 60 Hz. BEFORE harness: 38/71 checks, right-facing mirror 0/11, residuals 3–14 px. All unit tests were green.
  Detected: owner on the public build, then a 10-frame pixel harness. Cause: sheet art faces left while docs/code assumed right; `draw_texture_rect_region` with negative width keeps `position` as the left edge. Fix: mirrored-foot unit test, chest-pocket landmark registration (physics root unchanged), 0.25 s turn blend; residual after: idle 0.03–0.12 px RMS, walk 0.1–0.5.
  Evidence: #187 report; AGENTS 2026-12-13 g:"좌우가 반대로 보인다는 보고는".
- **H-002** · 2026-10-30 · momonium — Working Momo teleported by up to 56 px (3/4 of its 72 px height) on the pickaxe-hit frame; also chop 41, water 33, hammer 25–34 px. A second source: 5×5 sheet cells centred the head, leaving feet 0.4–1.9 px off, doubled when mirrored.
  Detected: owner's eye, after two steps of passing tests. Cause: pivot = centre of the lowest 6 % band of cream pixels, which rock dust, water highlights, sparks and the axe blade entered; `test_momo_work` asserted pivot == `feet_point(image)`, the function that produced it. Fix: root from an independent two-feet measurement, per-frame declared exceptions, tests that fail on the old measurement, on-screen `anchor76` E2E.
  Evidence: #76 report; AGENTS 2026-10-30 g:"결과를 만든 함수로 결과를 검사하면".
- **H-003** · 2026-08-19 (and 2026-07-21) · motorio — Indoors Grim walked right while facing left, and moved faster than outdoors (3.4 cells/s); earlier, turning left made the sprite jump because the foot anchor X was not mirrored with `flip_h`.
  Detected: by eye; no position assertion can see facing. Cause: the flip rule was re-typed for a second screen as `facing.x > 0` (outdoor rule: `flip_h = input.x < 0`, sheet drawn facing east). Fix: one predicate compared across both places; later the room became a place on the same world grid so there is one implementation.
  Evidence: AGENTS 2026-08-19 g:"같은 규칙을 두 번째 화면에서 다시 쓰면 반대로 쓴다"; 2026-07-21 g:"좌우 반전된 스프라이트의 발 기준점 X를 반전하지 않아".
- **H-004** · 2026-08-14 · motorio — (a) A carried frozen-cat ice block, drawn ahead of travel at world size, erased the carrier; walking north it covered the head ("9 px of a 32 px character" remained). (b) Aligning four freeze stages by hat centroid produced a phantom "cat moved 115 px", and the "correction" pushed early frames down.
  Detected: owner ("1·2번째 이미지가 내려가 있다") and enlarged viewing. Cause: carried objects reused the small-cat draw rule; the centroid was measured through thick ice where one row of red pixels survived. Re-measured hat top: 94–106 px over the clip (12 px, 1.9 %) — no alignment was needed. Related: quadrillion-corn's reach hand was hidden by plants until given its own z (2026-12-12).
  Evidence: AGENTS 2026-08-14 g:"들고 있는 것이 든 사람을 지우면 안 된다", g:"가려진 것을 통해 잰 값은 가려진 것을 잰다".
- **H-005** · 2026-08-09 / 2026-08-22 · motorio — Mining clips rendered the character 20 % smaller or 17 % larger than other clips; later north-facing mining was 15 % smaller (side 64 px vs back 54 px).
  Detected: measurement of source heights (walk/idle/run 480–492 px, mining 434/530/558). Cause: normalisation fits "the longest contiguous row span", which includes a pickaxe raised overhead; in the second case the generator simply drew her smaller in that clip. Fix: fixed per-character height only when the measurement includes a tool (`carries_tool`); the north sheet rescaled about the feet outside the pipeline. See D-1 for the over-correction.
  Evidence: AGENTS 2026-08-09 g:"머리 위로 든 곡괭이는 손에 이어져 있어"; 2026-08-22 g:"정규화가 지켜 주는 것과 지켜 줄 수 없는 것을 구분한다".
- **H-006** · 2026-11-18 · popcorn-glory (Step 41, #154) — Customer walk sway by node rotation (±0.07 rad about the feet origin) moved the measured foot point 11 px (half a head).
  Detected: renderer-based `tools/sprite_audit.gd` measuring the lowest opaque row per frame. Cause: rotating about the origin tilts the base so a corner becomes the lowest point. Fix: skew instead of rotation (0.5 px).
  Evidence: AGENTS 2026-11-18 g:"발 둘레로 돌리는 것은 발을 붙잡지 않는다".

### B.2 Frame-evidence problems

- **H-007** · 2026-10-30 · momonium — Four screenshots labelled `dig_1` showed `dig_0`: a 0.1 s frame had passed between the query and the capture.
  Detected: reviewing evidence images. Cause: a screenshot captures the next presented frame, not the queried one. Fix: hold the frame (`dev_hold_momo`) before capture.
  Evidence: AGENTS 2026-10-30 g:"지금 무슨 장인가".
- **H-008** · 2026-11-03 · windup (Step 12, #113) — Feedback animations of 0.9 s and 0.7 s (4°) passed every test, yet three blind AI sessions still reported "the counter dropped suddenly" / "did nothing".
  Detected: blind screenshot-only players (one screenshot per tens of commands). Cause: sub-second animation never lands in a still. Fix: 2.2 s glow and half-rise; verify a single still 0.45 s after the click before running blind sessions ("suddenly dropped" 0/3 afterwards).
  Evidence: #113 report; AGENTS 2026-11-03 g:"스크린샷으로 보는 블라인드 AI는 1초도 안 되는 애니메이션을 보지 못한다".
- **H-009** · 2026-11-22 · popcorn-glory (Steps 44/47, #157/#160) — A rejection cue timed from press start (1.6 s) was already off when a blind player released a 1.8 s hold: 19 of 72 holds "silently swallowed".
  Detected: fresh blind AI over 20 minutes; the test only looked 0.4 s after a 0.1 s tap. Fix: dim the ring before pressing; keep the cue during the hold and 2 s after release (19 → 3).
  Evidence: AGENTS 2026-11-22 g:"누름이 거절됐다는 단서를".
- **H-010** · 2026-12-12 · quadrillion-corn (Step 07\*, #186) — Owner: "the character seems to teleport". Per-frame drawn displacement ÷ (speed × frame time) was 0.00–1.49 at a median 42 fps (640×360) and 0.58–1.79 at 26 fps (1280×720).
  Detected: owner report, then a per-frame trace of the *drawn* position. Cause: 30 Hz fixed-step state rendered without interpolation; state, collision and hash tests cannot see it. Fix: `prev_pos` + `render_pos(alpha)` → ratio 0.99–1.01; history cleared on zone change/load/reset; interpolation on/off A/B kept as a fixture.
  Evidence: #186 report; AGENTS 2026-12-12 g:"고정 스텝 시뮬레이션을 보간 없이 그리면".
- **H-011** · 2026-12-13 / 2026-08-17 · quadrillion-corn, motorio — Animation state derived from ticks/time instead of rendered travel: (a) idle/walk alternated every 60 Hz frame because "moved this tick" chose the state; (b) running sideways looked like a double image: 14 fps holds a pose 71 ms while the body moves 10 world px (19 screen px at max zoom).
  Detected: (a) the 10-consecutive-frame harness, which only accepts strictly consecutive `Engine.get_frames_drawn()` IDs captured in the render task — this is what the lesson says (AGENTS 2026-12-13 g:"잡은 것은 10연속 렌더 프레임을"); the committed BEFORE report of that harness (`quadrillion-corn/evidence/step19/before/report.json`) records a walk-state change in only one of ten sequences (`walk_diag_right_down`, "state changes 1"; the other nine say 0), so the detector is the lesson's statement, not confirmed by that evidence; (b) silhouette autocorrelation showing a single image. Fix: gait from rendered distance (+0.12 s hold); frames chosen from distance travelled.
  Evidence: #187 report; `quadrillion-corn/design/QA_AND_DEBUG.md` §6; AGENTS 2026-08-17 g:"포즈를 시간으로 붙잡고 있던 것".
- **H-012** · 2026-08-08 · motorio — A 4-second generated "idle" clip was judged "standing still" from 48 thumbnails of 130 px; it was walking on the spot throughout.
  Detected: owner watching the video. Cause: contact-sheet scale hid the boots; a shared prompt fragment ("walking on the spot") contradicted the idle prompt. Fix: inspect the body part that defines the motion at magnification; keep shared prompt fragments motion-neutral.
  Evidence: AGENTS 2026-08-08 g:"생성 클립이 요청한 동작인지 확인할 때 축소된 대조표로 보지 않는다".

### B.3 Save / persistence races and isolation

- **H-013** · 2026-09-29 · motorio — A zoom test left the game scale saved at the minimum (0.6), failing `test_settings` later in alphabetical order; a capture tool wrote 0.6 into the **user's real settings file**.
  Detected: only when the suite ran in a copy with a separate user folder (the usual wrapper restored settings afterwards). Cause: a setter that persists, called from tests/tools. Fix: restore on exit; run occasionally without the restoring wrapper.
  Evidence: AGENTS 2026-09-29 g:"설정을 저장하는 setter를 부르는 테스트와 도구는 끝날 때 설정을 되돌린다".
- **H-014** · 2026-10-26 (and 2026-07-31) · momonium, motorio — `test_device` deleted the save but not `<save>.bak`; locally it kept passing by loading a weeks-old island and failed only in clean CI ("건물 2개") after push. Earlier, `Main._ready()` auto-loaded the save left by `test_save` into `test_build`.
  Detected: CI after push. Fix: delete save and backup together; run the suite in a worktree with a different `config/name` before pushing.
  Evidence: AGENTS 2026-10-26 g:"세이브가 없을 때 읽는 백업"; 2026-07-31 g:"저장 파일을 자동으로 불러오기 때문에".
- **H-015** · 2026-12-12 · quadrillion-corn (Step 07, #173) — The corrupt-save E2E reported "normal load": the hidden-tab checkpoint save overwrote the corrupted file before reload. Unit tests could also read or leave the developer's save.
  Detected: the E2E's own contradictory result. Fix: `QC_NO_SAVE=1` from the runner; a save-blocking dev flag while the corrupt fixture is in place.
  Evidence: #173 report; AGENTS 2026-12-12 g:"테스트가 개발자의 세이브를 읽거나 남기지 않게 한다".
- **H-016** · 2026-12-12 / 2026-12-14 · quadrillion-corn — Browser IndexedDB persists `user://` seconds late: reloading 1.5 s after blur lost the last write; #195 still records "a save within ~1 s before reload can be lost" and one engine log "Failed to save IDB file system" during a delete race.
  Detected: save E2E. Fix: documented as a residual risk; test waits lengthened; reset shows "new game" only after the key is confirmed gone from IndexedDB (6 s timeout → localized failure notice).
  Evidence: #173 and #195 reports.
- **H-017** · 2026-11-19 · popcorn-glory (Step 45, #158) — From Step 22 the 44-machine factory and its save were erased by **one tap** on restart, for 22 steps.
  Detected: Step 45 persistence audit. Cause: the "first tap arms" guard was keyed to `has_auto` (a shop feature the factory lacks), not to "a save exists"; no factory E2E erased a save. Fix: arming follows the registry's `save`; the old factory stays in `.bak` for 10 minutes of new play.
  Evidence: #158 report; AGENTS 2026-11-19 g:"'다시 시작은 두 번'이라는 보호가 무엇에 걸려 있는지 본다".
- **H-018** · 2026-09-01 · motorio — Adding iron veins to world generation put ore under already-placed belts, frozen cats and debris in existing saves (26 of seeds 0–299); load succeeded without error.
  Detected: checking seeds 0–299 against a save. Cause: `ore` is not saved; load regenerates the world from the seed and re-applies machines. Fix: bump `SAVE_SCHEMA` on any world-generation change.
  Evidence: AGENTS 2026-09-01 g:"세계 생성에 무언가를 더하면 진행 중인 세이브의 땅이 바뀐다".
- **H-019** · 2026-09-27 · motorio — Choosing "new game" from inside the shelter or at dawn drew the new world's ground as a black circle: `indoors` and `room_fade` survived.
  Detected: a capture tool that chains several scenes in one instance; unit tests always start from a clean Main. Fix: clear location/presentation state in both world-creation entry points.
  Evidence: AGENTS 2026-09-27 g:"새 게임은 옛 게임의 '어디에 있었나'를 물려받으면 안 된다".
- **H-020** · 2026-10-26 / 2026-11-17 · momonium, popcorn-glory — Save round-trips changed values: data-copied `wood: 10.0` came back as `10`; an accumulated popularity of 54.20000000000006 came back as 54.2000000000001, able to shift the next customer's arrival.
  Detected: "save mid-run → same island/shop" tests. Fix: store state in the type the save restores; keep accumulating decimals as integers of a small unit.
  Evidence: AGENTS 2026-10-26 g:"데이터 JSON의 숫자는 float이고, 세이브에서 되살린 값은 int다"; 2026-11-17 g:"결정적이어야 하는 소수는 저장할 때 정수로 적는다".

### B.4 Clock, speed and time inconsistencies

- **H-021** · 2026-11-03 · popcorn-glory (Step 09, #114) — A blind player held for 1.98 s; the game judged 1.16 s ("undercooked"). Blocking the main thread 0.8 s: wall 1,389 ms, game clock 625 ms.
  Detected: blind session, then a deliberate stalled-frame browser check (`stall09`). Cause: Godot 4.7 caps `_process(delta)` at about 0.133 s per frame (`max_physics_steps_per_frame` 8 × 1/60); raising the game's own 0.25 s cap did nothing. Fix: time human-synchronised input with `Time.get_ticks_usec()`; pause hidden tabs separately.
  Evidence: AGENTS 2026-11-03 g:"한 프레임에 약 0.133초".
- **H-022** · 2026-11-03 · popcorn-glory — The fix for H-021, `max(delta, wall-measured frame)` every frame, made the game clock run at 1.04× wall time; holds were judged 4 % long.
  Detected: the "game clock rate" column of the evaluation tool in the Step 10 blind log. Fix: switch clocks only when one is clearly wrong (wall ≥ 50 ms longer); verify the ratio over 20 s in the browser (1.0007 / 0.9993).
  Evidence: AGENTS 2026-11-03 g:"잡음이 있는 두 측정 중 큰 쪽을 매번 고르면".
- **H-023** · 2026-11-01 · momonium (Step 84) — A 10.4167 s stage is scheduled at 10417 ms by the game (`int(round())`) but tests and the E2E `rules` query waited `int(s × 1000)` = 10416 ms: 20 unrelated-looking failures ("no money", "0 sales"). 22 test sites; the upgrade-construction timer in the game also truncated.
  Detected: suite after the multiplier change (the earlier 31.25 s value was an integer in ms). Fix: one rounding rule everywhere.
  Evidence: AGENTS 2026-11-01 g:"초를 밀리초로 바꿀 때".
- **H-024** · 2026-10-28 / 2026-11-01 · momonium (Steps 69, 78, 80) — Each pace change silently under-ran fixed waits: `mail.spec` waited 2 s × 30 while ten field stages now took ~2 min; Step 78 (×5) broke 30 unit/integration files and 5 E2E specs; two steps later the full checkpoint found 5 more (real-time `timeout: 10_000`, a `\d s left` regex, a demo world pre-run of 30 min).
  Detected: full E2E checkpoints one to two steps late. Fix: grep wait loops/timeouts when changing speed; waits end on a condition.
  Evidence: AGENTS 2026-10-28 g:"속도를 바꾼 step의 포커스 E2E에는"; 2026-11-01 g:"페이스를 바꾼 step에서".
- **H-025** · 2026-10-26 · momonium (Step 50) — After the 5-second field made events ~15× denser, an 8-hour absence was credited as 2.5 h (4 Momos) or 0.7 h (9 Momos): offline catch-up stops at 40,000 events. Determinism tests passed.
  Detected: while chasing a 48-hour calendar timestamp. Fix: re-derive every count-denominated ceiling when pace changes; guard performance per event (136 → 39 µs), not per total.
  Evidence: AGENTS 2026-10-26 g:"시뮬레이션을 빠르게 만들면 '이벤트 개수'로 적힌 천장이 모두 조용히 줄어든다".
- **H-026** · 2026-08-10 / 2026-09-27 / 2026-08-20 · motorio — Harness time ≠ game time, three ways: (a) hand-ticking a node while awaiting `process_frame` double-ticked it (a 3 s sequence measured 2.45 s); (b) "wait 60 frames" under Xvfb was far less than a second, so a "waking up" shot captured early dawn; (c) a measurement taken 1.5 s after a 600-cell teleport with 10× speed left on read brightness 0.1 and cost 30 minutes chasing a non-existent render bug.
  Fix: synchronous loops with one tick source; `Engine.max_fps = 60` in capture tools; wait for stability and restore speed before measuring.
  Evidence: AGENTS 2026-08-10 g:"3초짜리 연출이 2.45초로 측정됐고"; 2026-09-27 g:"몇 프레임 기다린다"; 2026-08-20 g:"순간이동 직후의 화면은 목적지가 아니라 이동 중이다".
- **H-027** · 2026-11-01 · momonium (Step 79, #79) — "No progress while the tab is hidden" could not be measured: Playwright Chromium never reports `visibilityState === "hidden"` (bringToFront, new tab, removed backgrounding flags, CDP minimise and freeze all failed; 60 fps throughout).
  Fix: init script that sets hidden, fires `visibilitychange`, and withholds rAF callbacks until visible (first frame carries the whole gap); `Date.now` wrapped; the spec is proven to fail on the old build (0.78: 20 s hidden → island advanced 21.6 s; 0.79: 1.5 s).
  Evidence: #79 report; AGENTS 2026-11-01 g:"이 머신의 Playwright Chromium은 페이지를 숨김".
- **H-028** · 2026-12-12 · quadrillion-corn — A fixed 5-tick contact delay was measured as 5, 6, 4: the debug log stamped `sim.tick` at frame end.
  Detected: fixed-delay E2E, worse on slow frames. Fix: events carry their own tick; tick rules asserted on event ticks and re-checked with CPU throttled 16× (12 fps).
  Evidence: AGENTS 2026-12-12 g:"이벤트 로그의 시각은 이벤트가 일어난 틱이어야 한다".

### B.5 Flaky tests and machine-load failures

- **H-029** · 2026-11-04 · momonium Fun Lab (Step 100, #124) — Public full E2E: 125 pass / 7 fail / 39 skip. Load average ≈37 and swap full (8 GB/8 GB) from other sessions, an Android emulator and Gradle. Four failures were Pages pack downloads ending in 'network error', three were FPS-ratio checks; `--last-failed` rerun at load ≈14: 7/7. A 30-minute sim tool looked hung ("2 min CPU, 76 min wall"; 45 s on rerun).
  Fix: record `uptime`/`free -m` with every long run; report first and rerun results side by side; write long tool output to files.
  Evidence: #124 report; AGENTS 2026-11-04 g:"전체 E2E 체크포인트는 머신이 붐빌 때".
- **H-030** · 2026-09-27 / 2026-08-02 · motorio — `test_village`, `test_multitile_collision`, `test_crowd` each went red once from random worlds (e.g. ore under the sign in 14 of 600 seeds); `test_tiles` failed about 1 run in 10.
  Fix: sweep hundreds of seeds in one process to find the failing world, then test it on the previous commit; fixed seeds where a premise is needed.
  Evidence: AGENTS 2026-09-27 g:"다시 돌리지 말고 시드를 훑는다"; 2026-08-02 g:"가끔 실패하는 테스트는 없는 테스트보다 나쁘다".
- **H-031** · 2026-11-21 · popcorn-glory (Steps 33–46, #159) — "If load < 6, desktop 44-machine FPS > 20" was skipped on every run for five steps while FPS had fallen 19 → 14.5 at Step 41; first judged at load 4.7 in Step 46: 13.8, fail.
  Fix: skipped means "not measured (reason)" in the report; a floor that runs at any load; the threshold change after failure recorded as decision D-69.
  Evidence: #159 report; AGENTS 2026-11-21 g:"'부하가 높으면 건너뛴다'는 검사는".
- **H-032** · 2026-11-19 · popcorn-glory — `flavors34` failed once at load 11–12 ("cocoa sales 0") and passed on retry — but time was game time; the cocoa coater never ran in 12.5 minutes. A headless sweep (40 seeds × 4 release habits) reproduced starvation in 2 of 40. Related: `craft35` passed on retry because it counted a lucky event (2026-11-17).
  Fix: before blaming load, read what game time did in the failed run and perturb the load-sensitive input headlessly.
  Evidence: AGENTS 2026-11-19 g:"부하 아래에서 한 번 실패하고 다시 돌리면 통과하는 스펙이 늘 부하 탓은 아니다".
- **H-033** · 2026-12-12 / 12-13 · quadrillion-corn — Timing E2E run beside the unit suite (load 7.7) saw frame ratios 0.67/1.35; Step 24/25 gates ended 16/17 at load ≈11–13 (reload-state check, purchase-count check) and passed alone; #187's `play_farm` reload check was relaxed with the cause "supported only by the relaxed check passing".
  Fix: run timing suites alone; thresholds as p5/p95 + outlier ratio, while still asserting that the control (interpolation off) is rough.
  Evidence: #187, #192, #193 reports; AGENTS 2026-12-12 g:"타이밍을 재는 e2e가 도는 동안".

### B.6 Art / asset ingestion

- **H-034** · 2026-08-06 / 2026-08-09 · motorio — A cat reference supplied as transparent RGBA made the video model invent a dull grey-green background; chroma keying failed and background blobs flickered behind the character. Repeated three days later by passing the raw original instead of the prepared 512×512 pure-green reference ($0.224 per regeneration).
  Fix: references share mode and background (0,255,0); check corner pixels of the reference and of the first output frame.
  Evidence: AGENTS 2026-08-06 g:"영상 생성 레퍼런스 이미지의 배경은 결과물의 배경을 결정한다".
- **H-035** · 2026-12-12 · quadrillion-corn — Supplied RGBA sheets had alpha 238–251 on every pixel with baked white paper, grey cell lines and warm shadows; alpha-based cutting cut nothing. Path tiles drawn one at a time mismatched by up to 21 % at joints.
  Detected: alpha histogram; a joint centre-line/width test. Fix: saturation-ratio flood fill from cell borders, edge alpha recomputation.
  Evidence: AGENTS 2026-12-12 g:"RGBA PNG가 투명하다는 보장은 없다".
- **H-036** · 2026-09-29 / 2026-11-02 · motorio, momonium Fun Lab — 22 report JPGs inside the Godot project were imported and exported: PCK 3.7 MB → 7.7 MB. Repeated in a nested project with a 39 KB JSON and JPG `.import` files, found by `strings pack | grep compare`.
  Fix: `.gdignore` with any non-game folder; compare PCK size per build; grep the pack for the folder name.
  Evidence: AGENTS 2026-09-29 g:"Godot 프로젝트 폴더 안에 둔 문서용 그림은 게임과 함께 배포된다"; 2026-11-02 g:"교훈(2026-09-29)을 중첩 프로젝트에서 다시 밟았다".
- **H-037** · 2026-08-03 · motorio — First mobile load took minutes: `NotoSansCJK-Regular.ttc` (19 MB) made up 16.3 MB of the 18.2 MB PCK (90 %).
  Fix: subset from the source's character set (19 MB → 90 KB) plus a test that every non-ASCII source character is in the font. (quadrillion-corn Step 26 reused the pattern: ~100 KB Noto Sans KR subset, PCK +79,376 B.)
  Evidence: AGENTS 2026-08-03 g:"모바일 첫 접속이 몇 분 걸리는 원인이"; #194 report.
- **H-038** · 2026-08-17 / 2026-08-06 · motorio — Project-wide NEAREST on minified characters (one source pixel = 0.30–1.07 screen px) made silhouette width wobble 0.70 px (linear 0.18 px), seen as jitter and jagged outlines. Korean UI on a scaled Control lost strokes ("저장할" read as "서상알"); the font `.import` held out-of-range enum values (hinting 3, subpixel 4).
  Fix: per-node `LINEAR_WITH_MIPMAPS` with mipmaps generated (tiles stay NEAREST); MSDF for scaled text.
  Evidence: AGENTS 2026-08-17 g:"NEAREST는 확대에서 옳고 축소에서 틀리다"; 2026-08-06 g:"스케일된 Control 위의 텍스트는".
- **H-039** · 2026-12-13 · quadrillion-corn (#188, #193) — Generated composite packs were "candidate sheets, not validated atlases": measured alpha ranges on sheets A–F were 1–252, 97–251, 73–251, 7–251, 222–251, 0–254; ground tiles pre-projected to isometric; crop states with baked soil; handheld tools without grip/direction annotation. Result: from pack A, robots and two machines were integrated; from GridPack v03 (20 atlases, 214 candidates) only 11 UI icons were adopted; two issues stay open.
  Fix so far: manifest hash + cell-bound + margin + bleed validation (`check_gridpack.gd`), provenance JSON per sprite, primitives kept as fallback.
  Evidence: #188 body and report; #193 report.
- **H-040** · 2026-11-17 · popcorn-glory (Step 33, #146) — Baking machine icons into a transparent `SubViewport` cut draw calls 529 → 145 but turned 45 % white plates grey.
  Detected: side-by-side capture. Cause: the baked texture is premultiplied alpha, blended again with normal mix. Fix: `BLEND_MODE_PREMULT_ALPHA` on the node drawing it; vector overlays moved to a child node.
  Evidence: AGENTS 2026-11-17 g:"premultiplied alpha다".

### B.7 GPU / memory / performance

- **H-041** · 2026-11-02 / 2026-11-03 · momonium Fun Lab, windup — Per-cell `draw_line(..., true)` gave a 5×5 field ≈1,900 render objects and FPS 30 → 21 over 3 minutes; one `draw_multiline` → 873 objects, 27.4 fps. But `draw_multiline` counts one object per segment (windup 440 → 770), and antialiased multiline raised objects from 500 to 2,200–2,950 (623–703 with antialias off).
  Detected: "FPS after 3 min ≥ x % of start" E2E, then a `RenderingServer.get_rendering_info` dev query with layers hidden one at a time. Lesson: measure calls *and* objects on every batching change.
  Evidence: AGENTS 2026-11-02 g:"한 줄이 한 객체가 아니다"; 2026-11-03 g:"선분마다 센다".
- **H-042** · 2026-11-21 · popcorn-glory (Step 46, #159) — JS heap after forced GC grew ~20 MB/min at 44 machines (gate 2 MB/min; +139 MB in 5 minutes).
  Detected: `perf46` table, then V8 sampling heap profiler → `_emscripten_glGenBuffers`/`glGenVertexArrays`/`glFenceSync`. Cause: Emscripten never reuses GL ids; each redrawn polygon creates two buffers and a VAO; 828–1,364 creations per frame at 44 machines in the #159 report (830–1,200 in the AGENTS lesson) came from needless redraws (two writers fighting over one fill value, etc.). Fix: redraw only on change (82 per frame, −90 %, AGENTS lesson), then bake repeated shapes (52 per frame left, −94 %, #159 report), `dev_draws` + GL-creation counters, headless `test_redraw46`.
  Evidence: #159 report; AGENTS 2026-11-21 g:"웹에서 다시 그린 다각형은 GL 번호를 영영 남긴다".
- **H-043** · 2026-11-04 · popcorn-glory (Step 12, #117) — Every press retained ~27 MB of decoded audio (404 MB after 15 presses; build 0.12.0: +580 MB in one minute) while the "heap does not grow" check stayed flat.
  Cause: `loop()` compared the player's *copy* of a stream to the *original*, so it restarted a new copy every heating frame (≈1,400 "plays"/min); `performance.memory` is bucketed (exactly 53.5 MB) and counts JS heap only. Fix: CDP `Runtime.getHeapUsage` incl. `backingStorageSize` after forced GC; the new check proven to fail on the old build.
  Evidence: #117 report; AGENTS 2026-11-04 g:"오디오 샘플로 새는 메모리를 보지 못한다".
- **H-044** · 2026-11-18 · popcorn-glory (Step 40, #153) — A background layer redrawn 0 times/min still raised render objects 1,100 → 1,650 and dropped FPS 16.4 → 14.6: Compatibility resends every canvas item's command list each frame.
  Fix: bake with `Image.fill_rect` into one texture at screen scale (1,300 objects).
  Evidence: AGENTS 2026-11-18 g:"한 번만 그리는 층도 공짜가 아니다".
- **H-045** · 2026-12-12 · quadrillion-corn — A build believed to cull drew all 3,000 plants every time (`built_items` = 3000): the world AABB of the rotated screen was 57×41 units. Separately, `_publish()` built ~10 KB strings at 10 Hz in normal play for a debug API nobody was reading.
  Fix: cull by projected chunk rectangles, amortise band rebuilds (35 ms hitch → 2–3 ms); publish observation only under `?debug=`/`?qa=fixture`.
  Evidence: AGENTS 2026-12-12 g:"회전된 화면의 월드 AABB는 화면보다 훨씬 크다", g:"측정 도구가 만드는 부하를 제품이 지게 두지 않는다".
- **H-046** · 2026-07-21 (motorio) and host notes — Too many high-resolution captures in one mobile WebGL session stalled Chromium's GPU process; a minimap rescanned 1,000+ group nodes every frame. The shared host itself (K12) "has lost its network from memory exhaustion"; popcorn's browser stage waits when free memory < 5 GB and reports SKIPPED(memory) after 10 minutes; `popcorn-glory/TESTS.md` also records that the load average is at times 20–67 with swap full (g:"스왑이 꽉 찬 때가 있다") — an occasional state, not a documented normal.
  Evidence: AGENTS 2026-07-21 g:"고해상도 연속 캡처를 너무 많이 수행해", g:"미니맵이 매 프레임 1,000개 이상의 그룹 노드를"; `popcorn-glory/TESTS.md` g:"K12는 메모리 고갈로 네트워크가 끊긴 적이 있다".

### B.8 Deployment and caching

- **H-047** · 2026-07-20 · motorio — Old builds kept loading for ~10 minutes from the Pages cache; a time query on `version.json` was ignored by the CDN; switching to the GitHub Contents API later became a prohibition (60 unauthenticated requests/hour/IP → 403 → game does not open); a pre-deploy probe of the new hash cached a 404.
  Fix: content-hashed engine/PCK/HTML, PCK name and size written into the fixed `index.html`, resolver chain without `api.github.com`.
  Evidence: AGENTS 2026-07-20 g:"GitHub Pages의 약 10분 브라우저 캐시 때문에", g:"Pages CDN은 쿼리를 무시하고"; AGENTS "배포" section.
- **H-048** · 2026-08-08 · site build (all games) — `to-docs.mjs`'s hand-written keep list deleted, in turn, `sprite-ref`, the shared `engine` (all four games stopped opening) and the new game `gunslinger`; each deletion was committed because the build "succeeded". Same day: the engine wasm was duplicated per game — identical bytes at four URLs, 10 MB re-downloaded per game.
  Fix: derive kept directories from "top-level dirs containing `project.godot`"; a single `docs/engine/`.
  Evidence: AGENTS 2026-08-08 g:"무엇을 남길지 손으로 적은 목록은 반드시 낡는다", g:"엔진 wasm이 게임 폴더마다 복제되고 있었다".
- **H-049** · 2026-08-11 · site (Vercel) — No deploy for 7 hours and two pushes: `ignoreCommand` compared only `HEAD^..HEAD`, and the last commit of every push touches only `docs/` (17 of the last 60 commits). Push, tree and local build all looked fine.
  Evidence: AGENTS 2026-08-11 g:"Vercel 사이트가 7시간 두 번의 push 동안 배포되지 않았다".
- **H-050** · 2026-08-10 / 2026-11-25 / 2026-12-12 · deploy-web "keep the latest two packs" — (a) a build exported with a tampered value (SSR 100 % instead of 0.5 %) for visual checking stayed in `docs/` as the fallback PCK (game not named in the entry; gacha context suggests motorio — unverified); (b) repeated deploys within a step deleted the pack the public index pointed to and kept intermediate test packs (incre POCs; quadrillion-corn pushed such a commit and restored it minutes later in `ee19d8d1`, "the trap was already in AGENTS.md").
  Fix: check that `version.json`'s pack exists after deploy; unlink tampered packs; verify artifacts, not sources.
  Evidence: AGENTS 2026-08-10 g:"확인을 위해 값을 조작한"; 2026-11-25 g:"이미 공개된 팩이 지워지고 중간 테스트 팩이 남는다"; #173, #166 reports.
- **H-051** · 2026-11-22 · popcorn-glory (Step 48, #161) — The shipping game (the factory) was unreachable from the bare URL and from the Android app: `listed: false` set in Step 16 "until its flow is real" was never reverted, while for 31 steps every test and blind session opened `#factory` directly.
  Detected: first screen of the debug APK on a real S23. Fix: factory first on the chooser (D-71); temporary hide flags get a test that fails once the release condition is true; the release matrix opens the shipped form cold.
  Evidence: #161 report; AGENTS 2026-11-22 g:"X가 될 때까지 숨긴다".

### B.9 Input

- **H-052** · 2026-11-02 · momonium Fun Lab (Step 86) — A press-mode button fired twice per finger: with `emulate_mouse_from_touch` one touch yields a `ScreenTouch` and a mouse copy (device −1).
  Detected: an integration test sending a real touch via `Input.parse_input_event` ("presses 2"); earlier tests called `press_action()` directly. Fix: accept one path only.
  Evidence: AGENTS 2026-11-02 g:"터치 하나에 두 번 눌린다".
- **H-053** · 2026-11-01 · momonium (Step 82) — One tap on the dim layer of the reset confirmation closed both it and the Settings panel beneath: touch press, mouse press, touch release, mouse release; the first dismissed the top layer, the rest reached the lower one. (Same test: `push_input` positions are canvas, not window, coordinates.)
  Fix: dismiss only on release of a press that started on that surface.
  Evidence: AGENTS 2026-11-01 g:"같은 탭의 나머지가 아래 창에 닿는다".
- **H-054** · 2026-09-27 / 2026-08-22 · motorio — Releasing Z after a hold action was treated as a tap on whatever had just appeared in front (the workbench opened after unpacking the kit); in the shelter the Z *press* was routed to the room but the *release* called the outdoor verb chain ("땅과 얼어붙었다").
  Detected: tests sending real `InputEventKey` press + release. Fix: mark the hold as "used" every progressing frame; `_primary_action()` checks room and windows itself.
  Evidence: AGENTS 2026-09-27 g:"Z를 누르고 있어 무언가를 한 뒤 떼면"; 2026-08-22 g:"키를 누르는 경로와 떼는 경로가 서로 다른 곳으로 갈 수 있다".
- **H-055** · 2026-08-13 · motorio — With the build list open (keys consumed and marked handled) Grim still walked: movement is polled with `Input.get_action_strength()`. A whole-frame "pixels changed" check would have passed a no-op fix; camera travel was measured instead, with a control (−8 px without the list, 0 px with it).
  Fix: one `modal_open` predicate blocking both event and polling paths, separate from simulation locks.
  Evidence: AGENTS 2026-08-13 g:"폴링을 막지 못한다".
- **H-056** · 2026-08-13 (and 2026-07-22) · motorio — On phones the pickaxe could not mine: the pad sent press without release while the game said "hold Z". Tap-only mobile checks never see holds; earlier, a nested `if event.pressed` kept releases from ending touches and mobile tests used `mouse.click()`.
  Fix: CDP `Input.dispatchTouchEvent` touchStart/touchEnd; first distinguish "touch missed" from "game wrong" by the pad's lit state.
  Evidence: AGENTS 2026-08-13 g:"모바일 검사는 탭만으로 끝내지 않는다".
- **H-057** · 2026-11-25 · snowball-relay / bubble-wrap-empire (#162–#166) — Godot Web delivers `touchcancel` as an ordinary release (`canceled` not set): cancelled touches counted as actions, and a single-gesture input that lost its `touchend` blocked all later input. Also the tap confirming a reset was counted as the first touch of the new session.
  Fix: count `touchcancel`/`blur`/hidden in static JS; new touch replaces a stale gesture; self-cancel after 8 s.
  Evidence: AGENTS 2026-11-25 g:"취소된 터치가 한 번의 동작으로 세어졌다"; #166 report.

### B.10 Test-harness self-deception

- **H-058** · 2026-09-27 · motorio — Four test files printed PASS together with SCRIPT ERROR for up to four weeks: a GDScript runtime error aborts only that function. Reviving them raised `ok` lines 31→37, 55→71, 55→63; the skipped part of `test_iron` was the entire fabricator/generator flow. One cause: `build()`'s bool was not asserted.
  Fix: a file with any SCRIPT ERROR counts as failed (`motorio/TESTS.md` summary loop).
  Evidence: AGENTS 2026-09-27 g:"PASS와 SCRIPT ERROR는 한 파일에 같이 찍히고".
- **H-059** · 2026-08-03 · motorio — Belts did not move at all before the first generator (`capacity / draw = 0 / 0.1`); every belt test first called a `_power(sim)` helper.
  Detected: not stated in the entry (presumably play — unverified). Fix: tests for the path without the setup guarantee (pre-unlock, no power, zero resources).
  Evidence: AGENTS 2026-08-03 g:"벨트가 초반에 한 칸도 움직이지 않는 버그를 기존 테스트 전부가 놓쳤다".
- **H-060** · 2026-08-13 · motorio — A new `test_belt.gd` overwrote the existing file of that name (the guard for H-059); the suite stayed all-PASS. Only clue: the file count did not increase.
  Evidence: AGENTS 2026-08-13 g:"새 테스트 파일을 만들 때 그 이름이 비었는지 확인한다".
- **H-061** · 2026-10-27 · momonium (Step 65, #65) — The public web build was silent for 26 versions while audio tests passed: they checked that `play()` was called. Output RMS was 0.00000.
  Cause: buses created at runtime with `AudioServer.add_bus()` do not exist in Godot 4.7 web's sample graph. Fix: buses declared in `default_bus_layout.tres` (RMS 0.11); an AudioWorklet output tap; the spec proven to fail on public 0.64.
  Evidence: #65 report; AGENTS 2026-10-27 g:"소리 없는 공개 빌드가 스물여섯 버전을 통과했다".
- **H-062** · 2026-12-12 · quadrillion-corn — A shimmer gate ("silhouette energy variation < 1.5 %") passed — and so did the deliberately bad nearest-filter control at 0.5 %.
  Fix: limit 0.15 % plus "control must shimmer ≥ 2×"; audio audit likewise must reject clipping and seam fixtures.
  Evidence: AGENTS 2026-12-12 g:"대조군이 통과하는 게이트는 아무것도 지키지 않는다".
- **H-063** · 2026-12-12 / 2026-11-25 · quadrillion-corn, incre POCs — The first 10-minute real play earned $50 with 76 % walking: debug `nearby.plants` listed the nearest 8 *including cut stumps*, blinding the bot ($150, 16 % walking after the fix). In the POCs a bot pressed unaffordable upgrade buttons 340 times (input ratio 27 % → 8.5 %).
  Lesson: when a balance measurement looks bad, verify what the instrument sees first.
  Evidence: AGENTS 2026-12-12 g:"쓸모없어진 것(벤 그루터기)이 목록을 채워"; 2026-11-25 entry; #166 report.
- **H-064** · 2026-10-25 / 2026-11-03 / 2026-12-12 · momonium, popcorn-glory, quadrillion-corn — State-level suites green while the picture was wrong: a `return` in `fragment()` gave an all-white sky with 522 tests passing; a "fix" for a misattributed warning turned every sprite into a white square (62 tests passing); a shared draw helper resetting `draw_set_transform` drew a giant machine in the corner (33 passing); cut plants stayed standing on screen because a band cache keyed by chunk list skipped updates.
  Detected: an Xvfb capture (the white sky, AGENTS 2026-10-25; the giant machine, AGENTS 2026-11-03 g:"여러 곳에서 부르는 그리기 함수가") and a look at a Step 09 screenshot (the standing plants, AGENTS 2026-12-12). How the white squares were first noticed is not recorded. The browser pixel check (gold 0 / white 2,601) was not the detector: it was added after the fix and shown to fail on a build with the bug put back (AGENTS 2026-11-03 g:"버그를 되살린 빌드에서").
  Evidence: AGENTS 2026-10-25 g:"헤드리스 테스트는 셰이더를 컴파일하지 않는다"; 2026-11-03 g:"경고 하나를 잘못된 원인으로"; 2026-12-12 g:"낡은 그림을 그리는 결함은".

### B.11 Process and tooling

- **H-065** · 2026-08-10, 2026-12-12 (three entries) · tooling — `pkill -f <pattern>` killed its own shell (exit 144, following commands silently not run) because the pattern matched the shell's command line; the `[x]` trick fails when a later command in the same call contains the full string. Once this nearly validated an un-bumped build; once two runs wrote into one log file.
  Fix: `pgrep` in one call, `kill <pid>` in another; unique log file per run.
  Evidence: AGENTS 2026-08-10 g:"가 자기 자신을 죽였다"; 2026-12-12 g:"을 세 번째로 밟았다".
- **H-066** · 2026-11-01 / 2026-11-04 · tooling — `cmd | tee file | head -8` truncated the saved pace table (SIGPIPE), noticed only when merging tables; `| grep | cut` buffering hid a long tool's progress.
  Evidence: AGENTS 2026-11-01 g:"는 파일을 잘라 먹는다"; 2026-11-04 entry.
- **H-067** · 2026-08-06 (twice), 2026-08-13 · tooling — `cd web && npm run build && … docs/site-assets/…` resolved cleanup against `web/docs/…` and deleted nothing; stale bundles kept referencing old assets. Later, `cd` persisting between calls made a script path fail, and a `grep` filter turned the failure into "no output = success".
  Evidence: AGENTS 2026-08-06 g:"상대 경로를 이어 붙여"; 2026-08-13 g:"지켜서 또 당했다".
- **H-068** · 2026-10-26 / 2026-11-25 · momonium, incre POCs — `git rm`/`git mv` stage immediately: an unrelated `git add image && git commit` also committed the deletion of the sky renderer, shader and textures and was pushed; `main` source was broken (the public pack was older and unaffected). `git add <folder>` committed 18 `.godot/` cache files for two steps.
  Fix: `git commit -- <paths>` or read `git diff --cached --stat`; `.gitignore` from the first commit of a new project.
  Evidence: AGENTS 2026-10-26 g:"은 그 순간 스테이징한다"; 2026-11-25 g:"캐시 18개를 두 step 동안 커밋했다".
- **H-069** · 2026-08-12 / 2026-08-09 · tooling — Silent-success edits: a failed `python … assert` followed by `; git commit && git push` shipped code without three release notes; `str.replace()` with no match rewrote the file unchanged and printed "ok" (a constants block vanished in looproom).
  Fix: edit and commit in separate calls; `assert s.count(old) == 1` per anchor.
  Evidence: AGENTS 2026-08-12 g:"릴리스 노트 세 개가 조용히 빠져 있었다"; 2026-08-09 g:"매치가 없어도 조용히 성공한다".
- **H-070** · 2026-11-20 (and 2026-08-31) · popcorn-glory, motorio — CI was red for four pushes from Step 43 (suite 540–560 s locally vs a 600 s SIGKILL on slower runners; nobody looked) and the "full" browser bundle used a hand-written list that ran none of the specs added after Step 43. In motorio, with no CI, `test_pickaxe` stayed red for nine days and four releases after an intentional `MINE_FPS` 5 → 10 change.
  Fix: `gh run list` after push; time limit ≈3× current; spec list generated from the folder, omissions named with reasons.
  Evidence: #159 report; AGENTS 2026-11-20 g:"push한 뒤 CI의 결과를 본다"; 2026-08-31 g:"아흐레·네 릴리스 동안".
- **H-071** · 2026-12-29 · quadrillion-corn-3d — A looping sound was told `stream_paused = false` in every tick. With the Web's sample playback each such call copies the whole sound into a new `AudioBuffer` and starts it over: 60 copies a second, up to 2 GB in desktop Chromium; on a real Galaxy S23 the page died some ten seconds after the first touch and Android closed the apps behind it. Headless, Linux and a browser test that measured loudness all passed.
  Detected: the handset run hung, twice; `Inspector.targetCrashed` and the phone's `am_proc_died` list named it. Fix: write the flag only when it changes. Regression: `tests/e2e/sound.mjs` counts `AudioBufferSourceNode.start` while the player stands still (72 and 96 in three seconds before, 0 after); `handset.mjs` records the phone's free memory and stops itself below 1 GB.
  Evidence: #244; lessons/web.md 2026-12-29.
- **H-072** · 2026-12-29 · quadrillion-corn-3d — A warm-up that draws every effect once at the start did not reach one of them: the effect's own update set its visible count back to 0 in the same tick. Its shader was linked at the first harvest instead: one frame of 150 ms on a Galaxy S23.
  Detected: longest frame per phase on the phone, then a CPU profile of that frame (`getProgramParameter`). Fix: warm up with copies the game never touches. Regression: `tests/e2e/ready.mjs` counts `linkProgram` after loading (5 before, 0 after, with four tools).
  Evidence: #244; lessons/web.md 2026-12-29.
- **H-073** · 2026-12-29 · quadrillion-corn-3d — On a phone, walking with the left thumb while the right thumb struck made the head jump by half a turn. The Web build's `InputEventScreenDrag.relative` is measured from another finger's place whenever only one of several fingers moved; the game turned the head by it. Single-finger tests, a headless test that passed its own `relative`, and a two-thumb browser test whose striking thumb never moved all passed. A second defect hid the first in the browser tests: fingers "lifted" by leaving them out of a CDP `touchMove` stayed down.
  Detected: the owner's five minutes on a phone. Reproduced with a per-finger trace: 98 of 101 events wrong on a real Galaxy S23 (largest 1,268 canvas units), head off by −1.48 rad pitch in desktop Chromium. Fix: turn the head by each finger's own consecutive positions, one finger owning the head at a time. Regression: `tests/test_controls.gd` `thumbs()` feeds a wrong `relative` throughout (12 of 16 checks fail on the old code); `tests/e2e/thumbs.mjs` moves fingers in turn.
  Evidence: #247; lessons/web.md and lessons/testing.md 2026-12-29.
- **H-074** · 2026-12-29 · quadrillion-corn-3d — For as long as the last game had run, the mouse did not turn the head in a new one. After the pointer is taken its motion is ignored for six ticks, kept in the scene as "until tick N" of the rules' clock; a new game begins at tick 0 and the scene's N was the old game's. No player saw it: every way into a new game takes the pointer again, which writes N anew. A test that went into a new game with the pointer already taken stood still for 40 s, in 2 runs of 13.
  Detected: a rendered play that failed "now and then" over two steps and was rerun to green both times, reported as "cause not found". Found by recording the game's state at the failure and repeating the play on a copy of the tree (2 of 13 failed; in 4 of the 8 instrumented passes the head was deaf for up to 17 s). After the fix: 0 of 8, and no deaf walk.
  Evidence: #255; lessons/gameplay.md and lessons/testing.md 2026-12-29; regression `quadrillion-corn-3d/tests/test_shop.gd` ("the mouse turns the head in it at once"), which fails when the fix is taken out.
- **H-075** · 2026-12-29 · quadrillion-corn-3d (the tooling of every Godot game here) — Tests on a real phone failed five times in eight with "the page does not answer" and were taken for a game that hangs. On a machine with an Android SDK, a Godot that runs as an editor (`--editor`, `--import`, `--export-…`, headless too) stops the machine's one adb server when it ends (editor setting `export/android/shutdown_adb_on_exit`, on by default): every `adb forward` and `adb reverse` is cut, for every session. The game's own `tests/play.sh` imports before each play, so phone tests failed whenever other tests ran beside them. A second defect made it worse and a third hid it: a run whose line was cut could not close its Chrome tab, the game in it went on, five such tabs slowed the phone; and the note written to the shared phone's state file said "own tab removed" regardless.
  Detected: a five-minute play on a Galaxy S23 that stopped twice at different places. Told apart from a hang by the phone's own log, which has a line for every frame composed: 60 a second all through the 27 s in which the page "did not answer". Cause shown by experiment (the server's process is gone after an import, an export, an editor run: 3 of 3; it lives with the setting off: 3 of 3).
  Evidence: #255; lessons/testing.md 2026-12-29; `quadrillion-corn-3d/tests/godot_cfg.sh` (a copy of the editor settings with the setting off) and `tests/adb_kept.sh` (fails when a run stops the server; `PROVE=1` shows it failing). NOT fixed at the source: the repository's `deploy-web.sh` and GAMO Studio's own Godot launches (`src/runtime/godot.mjs`: import, editor load, export) still stop the server unless called with that config.
- **H-076** · 2026-12-30 · quadrillion-corn-3d — Who came down on the top of a low fence was thrown up to 6.67 m over the ground at 24 m/s, with the hands off. The overlap of body and fence was resolved in one tick (0.40 m), and the velocity was then worked out again as "place after less place before, over the tick", which is right for what a wall takes away and wrong for a push: the correction became speed.
  Detected: by the owner, playing. The fence tests of the step that built the fences asked who gets over it and who does not, and never how fast one leaves it. Measured before the fix by 136 landings at three speeds and three angles.
  Evidence: #270; lessons/gameplay.md 2026-12-30; regression `quadrillion-corn-3d/tests/test_walk.gd` (tops, everywhere), which fails with 6.19 m when the old rules are put back.
- **H-077** · 2026-12-30 · quadrillion-corn-3d — Every plant of a field was drawn in glowing green, magenta or black as soon as each was given numbers of its own (`MultiMesh.use_custom_data`) to say how hurt it is. In the Compatibility renderer of Godot 4.7 an instance's custom data was taken for its colour where the instances had no colours. With `use_colors` on as well, and white sent, the numbers and the colours are both right.
  Detected: by looking at the first rendered picture, before it was committed. The headless tests passed: they read back the numbers that were sent, and those were right.
  Evidence: #271; lessons/godot.md 2026-12-30; regression `quadrillion-corn-3d/tests/play/hurt_frames.gd` (how yellow a plant is in each state, from four distances) and the browser's pictures of `tests/e2e/hurt.mjs`.
- **H-078** · 2026-12-30 · quadrillion-corn-3d — One press did two things. The press that took a tool from its stand, or turned a key in a gate, stayed down and was read again in the next tick as "strike": a rocket went off in the house, or into the gate that was just falling. It had always been so; as long as a strike needed a plant in reach nothing came of it, and it showed only when a tool could be fired at nothing. The rule that uses a press now says so, and the press counts for nothing more until it is let go.
  Detected: by asking of the new tool what every other press does, before it was committed; the first gate's by a test that failed (a strike 180 ticks after the turn, the button still down).
  Evidence: #272; lessons/gameplay.md 2026-12-30; regressions `quadrillion-corn-3d/tests/test_rocket.gd` (screen) and `tests/test_pen.gd` (key), each of which fails when its line is taken out.
- **H-079** · 2026-12-31 · quadrillion-corn-3d — The arrow at the rim of the screen led to a place that could not be reached. After a field was wholly cut it pointed at the nearest field with corn, and that could be one behind a gate that was still locked: the player was sent along a fence. The arrow asked where there is work, and not where there is work one can get to. It now asks the rule that opens the land (`open_land`).
  Detected: while taking the floating markers out of the world, by asking of every marker that stayed what it says when a gate is locked.
  Evidence: #273; lessons/gameplay.md 2026-12-31; regression `quadrillion-corn-3d/tests/test_gates.gd`, which fails when the question is taken out again.
- **H-080** · 2026-12-31 · quadrillion-corn-3d — A page that stood still was drawn 60 times a second. The page of upgrades asked for a redraw in every tick, whether or not anything on it had changed; each circle and smooth line is made anew for the graphics card each time. On a real S23 the page showed 50 to 62 frames a second, and 26 to 30 in front of a whole field, where the farm itself shows 118. It had been so since the page was made, the public 0.1.11 included, and no frame test had stayed on the page. It now compares what its drawing reads with the last time (`_looks()`), and only what glows is drawn in every tick: 60 to 89.
  Detected: by measuring two builds on the same cooled phone and asking why both were slow on one screen.
  Evidence: #275; lessons/godot.md 2026-12-31; regression `quadrillion-corn-3d/tests/test_still.gd`, which counts 60 drawings in 60 ticks when the comparison is taken out.
- **H-081** · 2026-12-31 · quadrillion-corn-3d — The last ten corn could not be used up. The machine takes corn by tens. Since a robot carries corn too, what is over could lie in two places, seven in its crate and three in the bag: each kept its own remainder for ever, and the last popcorn of a farm was never made. Every tick's sum was right all the same, so no check of the sums saw it. The robot now brings its remainder too when it has no more to cut, and the bag makes up what is missing in the machine.
  Detected: by a player that decides by dice and plays eight farms to the last of 62,100 plants, asked at the end what is left and where: four of the eight had ten corn over.
  Evidence: #275, #277; lessons/gameplay.md 2026-12-31; regression `quadrillion-corn-3d/tests/test_robot.gd` (the_last_ten).
- **H-082** · 2026-12-31 · quadrillion-corn-3d — A key pressed for a page was taken by the world. Space on the big button of the pause page went on, and the player jumped; Space or the key of harvesting held on the title did the same in the first tick of the game. The page ate the press, but the world asks each tick whether the key is down, and it was. Running had been mended for this alone (#270), and the other two keys had not. Now each held key counts only when it went down on the world itself, and a page, a pause or another window lets it go. In the same way an action that waited for its new key went on waiting after the mouse pressed something else, and Tab became that key.
  Detected: by walking the pause page with keys alone, and then by a second reader who held each key across every change of page.
  Evidence: #277; lessons/godot.md 2026-12-31; regression `quadrillion-corn-3d/tests/test_title.gd`: seven of its checks fail on the build before.
- **H-083** · 2026-12-31 · quadrillion-corn-3d — A touch that the system took back bought an upgrade. Godot's web build listens to `touchcancel` with the same code as `touchend`, so the game is told that the finger was let go; `InputEventScreenTouch.canceled` is never set there. While a button acts on the landing, or asks again, nobody notices. Once one short tap spends money, a notification drawer pulled down, a palm or an edge gesture spends it. The headless test of the cancelled touch passed, because the engine's own event does carry the flag; a real browser with a real `touchcancel` failed. The page now tells the game itself, before the engine does.
  Detected: by a real browser sent a real `touchcancel`, after the headless test of the same case had passed.
  Evidence: #278; lessons/web.md 2026-12-31; regression `quadrillion-corn-3d/tests/e2e/tree.mjs`, which fails on the build before.
- **H-084** · 2027-01-01 · quadrillion-corn-3d — A sound that is opened while the game runs never goes round. `AudioStreamWAV.load_from_buffer` gives a stream without a loop, because the loop is a setting of the import and not of the file. The wind and the motors of a downloaded theme sounded once and ended; no error was written, and every test that asked whether the theme's own sound was worn passed. A sound of a pack now takes the loop of the usual one of its name, and a test compares the two for every sound (it fails on the reader before the change).
  Detected: by listening for the second turn of a theme's wind in a test that waited longer than the sound is.
  Evidence: #291; lessons/godot.md 2027-01-01; regression `quadrillion-corn-3d/tests/test_dresses.gd` (sounds), which fails on the pack reader before.
- **H-085** · 2027-01-01 · quadrillion-corn-3d — A measurement that ignored what it was asked to measure. The sitting that counts draw calls took no notice of the theme it was given and measured the usual one twice, with the word PASSED. What told it was that two different themes had the same triangles to the last one. Worn for real, each theme's plates cost up to 65 draw calls more than the limit allowed, since every line, screw and glow was a command of its own. The sitting now fails unless the theme is worn, and a plate is one command.
  Detected: by two themes whose triangles were the same to the last one.
  Evidence: #291; lessons/testing.md 2027-01-01; `quadrillion-corn-3d/tests/play/profile.gd` says in its first line which theme it measured, and fails if it is not the one asked for.
- **H-086** · 2027-01-01 · quadrillion-corn-3d — A value that is in the resource and not in the exported game. A list written as `@export var x: PackedStringArray = []` is read right in the editor and in every headless test; the export, which turns the text resource into a binary one, writes it empty (Godot 4.7, seen in the pack itself; why was not found). Since Step 56 no theme had its own way of lighting in a browser, and nobody saw it; the first finished theme could not be worn there at all. Written as `:= PackedStringArray()` it is kept. The mended build was the same as before at first: the export keeps what it converted in `.godot/exported` and does not notice that the script of a resource is another. Every build of the game now begins without that folder.
  Detected: by the browser check of the first finished theme, which refused to wear it; then by reading the exported pack itself.
  Evidence: #291; lessons/godot.md and lessons/web.md 2027-01-01; regression `quadrillion-corn-3d/tests/test_theme.gd` (no `@export … Packed…Array = [` in src), and `tests/web.sh themes` on an exported build.
- **H-087** · 2027-01-01 · quadrillion-corn-3d — A loudness that was measured before the file was made. The builder of a theme's music printed the peak of what it handed to the encoder, and that number went into the profile; the game leaves room for its other sounds by it. An Ogg file decodes up to 18% over what went in (0.351 for a declared 0.298), so five themes and the usual one promised less than they play. Nothing clipped in the films, and the worst case works out just over full scale. The builder now decodes what it wrote and prints that, and the pack check measures every piece again.
  Detected: by an independent reviewer who decoded the pieces with the engine and compared them with the profiles.
  Evidence: #291 (review), #292; lessons/testing.md 2027-01-01; regression `quadrillion-corn-3d/tools/build_pack.py --check`, which named nine pieces of five themes on the profiles before.

- **H-088** · 2027-01-01 · GAMO Studio / quadrillion-corn-3d — A checkpoint that grew past one answer and nobody was told for sixteen Steps. A checkpoint carries every variable of the rules as base64 of the engine's bytes; the game got a second table of a byte a plant (what lies on the ground, 331,776 bytes), and the checkpoint became 995 KB where one answer carries 900 KB: every save suite and the time matrix were refused as unsupported. The per-Step lane did not run them.
  Repair: the carrier writes a value of 4 KB or more pressed together (zstd, marked by a length before a colon, which no base64 has), and reads both forms; the same checkpoint is under 100 KB.
  Evidence: #295; regression `gamo-studio/tests/fixtures/carry/carry_test.gd` (a row of 300,000 plants: 400,012 characters with the carrier of before), and the game's `tools/gate.sh save time`.

- **H-089** · 2027-01-01 · quadrillion-corn-3d — A release whose new feature did not work where it is played. The game fetches a theme's pack with the engine's HTTPRequest. GitHub Pages sends such a file with content-encoding gzip; the browser unpacks it and the answer's header still says gzip, so the engine tried to unpack it once more, failed, and the usual theme stayed. Every browser check, four batch checkpoints and the phone measurement ran against local servers that send files plain.
  Detected: by opening the public address with a real browser after the deploy (tests/e2e/live.mjs), within minutes of 0.1.13 going out.
  Repair: accept_gzip off for that request; the test servers send packs as Pages does; a live check after every deploy that uses a feature and reads the console.
  Evidence: #295; lessons/web.md 2027-01-01; regression `tests/web.sh themes` (fails on the fetch of before: "its one file is fetched and it is worn").

---

## C. Synthesis

### C.1 Root pattern per category, and the Studio capability that addresses it

1. **Direction / mirroring / anchors (H-001…006).** Facing and anchors lived as prose conventions and per-call arithmetic; they were verified by state or by the function that placed the sprite, never by rendered pixels, and re-implemented per screen. Every case was found by a human eye or by a late pixel measurement. *Studio:* per-asset declared facing and landmarks (feet root, chest, grip) with provenance; an anchor/direction check that locates landmarks in rendered frames independently of placement code (NCC or silhouette), across mirror × scale × state transitions, with a must-fail fixture; declared per-frame exceptions.
2. **Frame evidence (H-007…012).** Evidence was taken at times unrelated to the claim: a later frame, a still that misses sub-second motion, a cue measured from press instead of release, thumbnails too small to judge. *Studio:* tick- and frame-ID-addressed capture in the render task, strictly consecutive sequences (≥10) with gap detection, hold/step-frame control, capture triggers expressed relative to input events ("N ms after release"), and a drawn-position trace per frame to compare against simulation.
3. **Save / persistence (H-013…020).** Tests and tools shared the developer's `user://`, backups and browser storage; destructive flows were guarded by an unrelated condition; world state derived from seed + code drifted under saves; JSON round-trips changed types. *Studio:* isolated per-run storage namespace (files, `.bak/.tmp`, localStorage/IndexedDB keys), storage-settled barriers before reload, snapshot/restore that is byte-stable across a round-trip, world-generation fingerprint tied to schema, kill-and-reopen tests, reset verified as `state hash == fresh sim` with a save-write gate.
4. **Clock / speed (H-021…028).** Several undeclared clocks (engine delta with a hidden 0.133 s cap, wall clock, sim ticks, test waits, visibility) were mixed; conversions and ceilings were tuned for one pace. *Studio:* explicit time domains with one conversion rule; events stamped with their own tick; tick-denominated waits and budgets; state-hash comparison at matched ticks across 1×/10×/20× and across frame-slicing; scripted long-frame and hidden-tab scenarios as first-class fixtures. In-repo precedents to absorb: popcorn `test_negative46` (ticks cut at 7/49/51/333/2,500 ms give a byte-identical factory, #159), quadrillion-corn `stress18.gd` (2 simulated hours in 50.1 s wall, 144×, zero invariant failures, #184) and equal state hashes over two identical runs (#192).
5. **Flakiness / load (H-029…033).** One shared, often saturated host; random worlds; "skip when busy" and "retry until green" both hid real regressions, while real load failures cost reruns. *Studio:* every verdict carries its environment envelope (load, free memory, swap, renderer, concurrent jobs) and is PASS / FAIL / NOT-MEASURED(reason); first attempt is never overwritten; seed sweeps and input-timing perturbation are built-in triage tools; admission control for timing-sensitive jobs.
6. **Asset ingestion (H-034…040).** Assumptions about incoming art (transparent, centred, same scale, clean cells, right projection, right blend) were checked by eye, late; non-game files leaked into packs. *Studio:* an ingestion gate (alpha histogram, background/chroma, cell bounds vs manifest, bleed, seam continuity, baked-layer flags, scale by category), provenance hashes, filter/mipmap policy per usage, and a pack audit (contents diff, size delta, font coverage).
7. **GPU / memory / performance (H-041…046).** Costs were invisible in headless tests and wrongly guessed: object counts vs draw calls, redraw-driven GL id growth, audio buffers outside the JS heap, culling that did not cull, instrumentation that loaded the product. *Studio:* per-layer render telemetry (calls, objects, redraws, GL creations), forced-GC heap + backing-store slopes, single-feature A/B runs, and memory-aware job scheduling on the host.
8. **Deployment / caching (H-047…051).** "Push succeeded" was mistaken for "players get the new, correct, reachable build": CDN lag, stale or deleted packs, hand-kept lists, a deploy filter that looked at one commit, a hidden entry point. *Studio:* a release gate that opens the shipped artifact cold from the bare URL/app, checks `version.json` → pack bytes, derives keep/publish lists, flags packs not built from the tagged source, and distinguishes "not yet propagated" from "wrong".
9. **Input (H-052…057).** A finger is several events (touch + emulated mouse, press + release, cancel); handlers treated them independently or tests injected a single synthetic call. *Studio:* legal-input scenarios that send complete gesture sequences (tap, hold, cancel, multi-touch) through the real pipeline, with assertions "one gesture → one action", layer-ordered routing, and both event and polling paths observed.
10. **Harness self-deception (H-058…064).** Checks that could not fail: same-function oracles, PASS beside errors, setup that pre-solves the bug, call-log oracles, gates the bad control passes, instruments that mis-observe. *Studio:* every gate registered with a negative control that must fail; engine/script/console errors and leaks fail the run; test inventory tracked (added/removed/skipped); output-signal oracles (pixels, audio samples); independent QA role that does not reuse the implementer's helper.
11. **Process / tooling (H-065…070).** Shell-level ambiguity (pattern kills, pipes, relative paths, implicit staging, chained commands) produced silent no-ops that looked like success, and CI results went unread. *Studio:* typed job control (PID handles, per-run logs, exit codes preserved), absolute workspace-rooted paths, transactional edits that report match counts, and CI/gate status surfaced as part of "done".

### C.2 Recurrence despite documentation

Written lessons did not stop repeats; the log says so itself (AGENTS 2026-08-06 g:"규칙을 적는 것으로는 안 고쳐진다", 2026-08-07 g:"규칙을 읽는 것과 지키는 것은 다르다"). Repeats on record: `pkill -f` self-kill four times (H-065); "keep latest two packs" deleting a public pack repeatedly (incre POC steps, then quadrillion-corn Step 07 after the lesson was already written; H-050); `.gdignore` twice (H-036); chroma reference twice (H-034); cd-relative paths three times (H-067); `set_process(false)` before entering the tree three times (2026-10-26 twice, 2026-10-30; AGENTS 2026-10-26 g:"이미 적어 둔 함정을 하루 만에 다시 밟았다"); GDScript `:=` inference errors at least five times in 2026-07/08. Implication: Studio has to enforce these mechanically (typed commands, gates, lints) rather than add documentation.

### C.3 Top-15 requirements the history imposes on Studio (ranked)

1. **Render-synchronised, frame-ID-addressed capture** with consecutive-sequence guarantees, frame hold/step, and input-relative triggers. ← H-001, H-007, H-008, H-009, H-010, H-011, H-012
2. **Pixel-level anchor and direction verification independent of placement code**, with per-game landmark definitions and must-fail fixtures. ← H-001, H-002, H-003, H-004, H-005, H-006
3. **Isolated per-run storage namespace** (user files, backups, browser storage, settings) so no test or tool touches developer or player data. ← H-013, H-014, H-015, H-019
4. **Explicit time domains** (sim tick, render, wall clock for human-timed input, hidden/paused) with a single rounding rule and documented long-frame behaviour. ← H-021, H-022, H-023, H-026, H-027, H-028
5. **Speed/slicing equivalence checks**: state hash at matched ticks across speeds and frame cuts; all waits, caps and budgets in ticks. ← H-023, H-024, H-025, H-020
6. **Signal-level oracles with mandatory negative controls** (rendered pixels, audio output, post-GC memory), each proven to fail on a known-bad build. ← H-002, H-043, H-061, H-062, H-064
7. **Environment envelope and tri-state verdicts** (PASS / FAIL / NOT-MEASURED), first-attempt preservation, load-aware scheduling. ← H-029, H-031, H-032, H-033, H-046
8. **Suite integrity**: errors/leaks fail the run, inventories are discovered not hand-listed, removed or skipped checks are reported, CI state is read. ← H-058, H-059, H-060, H-070
9. **Safe reset, snapshot and migration**: write-gate before erase, storage-settled confirmation, fresh-state hash equality, world-gen fingerprint ↔ schema, kill tests. ← H-016, H-017, H-018, H-019, H-020
10. **Asset ingestion gate with provenance** (alpha, cells, seams, scale class, baked layers, blend mode) and pack audit. ← H-034, H-035, H-036, H-037, H-038, H-039, H-040
11. **Render and memory telemetry per layer** with single-feature A/B. ← H-041, H-042, H-043, H-044, H-045
12. **Release gate on the shipped artifact** (cold open from bare entry point, pack existence and origin, propagation vs failure). ← H-047, H-048, H-049, H-050, H-051
13. **Gesture-complete legal input** (touch/mouse duplication, hold/release, cancel, layered modals; no direct handler calls as proof). ← H-052, H-053, H-054, H-055, H-056, H-057
14. **Seeded scenarios, seed sweeps and long-horizon legal-play runs** with verified observations for bots. ← H-030, H-032, H-063, H-018 (and the hours-late livelock of quadrillion-corn Step 17, AGENTS 2026-12-12 g:"라이브락")
15. **Typed job control and transactional tooling** (PID-scoped kill, per-run logs, no silent no-op edits, explicit commit scopes). ← H-065, H-066, H-067, H-068, H-069

---

## D. Evidence against over-generalising (Studio must respect these)

- **D-1 A forced common normalisation made art worse.** After H-005 the "one height per character" rule was applied to every clip; the generator does not draw a character at the same size per clip (Grim 480–492, cat 573–640), and telling a 640 px standing cat it was 595 made it 7.5 % bigger than the walking cat. The rule was narrowed to clips whose measurement includes a tool. #193 repeats it: "never normalize every pose independently", but scale by category. (AGENTS 2026-08-09 g:"모든** 동작에 적용한 것은 잘못이었다")
- **D-2 Three terrains, three answers.** Ore, rock and snow looked like one auto-tiling problem; ore clusters (15 cells, median 2) never use an interior tile, rock needed 47-blob, snow was a continuity problem. (AGENTS 2026-08-13 g:"오토타일링이 필요한지는 지형을 세어 보고 정한다")
- **D-3 Technically better ≠ accepted.** Re-made terrain tiles (seams gone, outlines added) were reverted on the owner's "전에 것이 훨씬 좋다". Automated quality scores cannot approve replacing established art; show comparisons first. (AGENTS 2026-08-13)
- **D-4 Measurement changed the result.** Capturing a screenshot 0.3 s before release stretched holds by +240–500 ms of game time and made a blind player call the game "random"; a 10 Hz debug publisher loaded normal play (H-045); CDP latency makes bot input longer than a human's (#166). Capture and telemetry must be accounted for, switchable, and never inside a timed input. (AGENTS 2026-11-03 g:"그 캡처가 재려던 시간을 바꾼다")
- **D-5 "Fair" generic scheduling hurt the game.** A fully fair "longest-waiting first" coater order cost −42 % sales versus −12 % for a targeted starvation rule; a reservation rule that protected the hand stalled the factory. Order is part of the economy. (AGENTS 2026-11-19)
- **D-6 Time policy is a per-game design decision.** momonium removed offline/background progress (#79), popcorn and quadrillion-corn have none by design, while press duration in popcorn must follow the wall clock (H-021). A universal clock must host these policies, not impose one; acceleration must not rescale human-timed windows.
- **D-7 Schema bumps are not universally right.** motorio bumps the schema on world-gen changes (H-018); popcorn Step 45 deliberately did *not* bump (D-67) because the CDN can serve an old build for 10 minutes and old builds start a new game over a rejected save.
- **D-8 Anchors differ by game and by frame.** momonium's root is the point between the feet with documented legitimate motion (harvest bend 26 px head, stoke step 5.5 px, sow hop 5.8 px; `sow_3` has no planted foot); quadrillion-corn registers a chest-pocket landmark while the physics root is untouched and judges only in an unoccluded fixture (occluded numbers are reference; up/down have no art, so direction is not judged). A labelled torso proxy for back-facing poses is an instruction in #187 (the prompt comment of 2026-12-13T01:55Z: "register the corresponding anatomical torso point and explicitly label the proxy"), not something the game does: nothing in its code or docs mentions one.
- **D-9 Filtering and thresholds are contextual.** NEAREST is right for 1:1 tiles and wrong for minified characters (H-038). Desktop FPS on software WebGL is a record, the gate is a real S23 (popcorn D-69); a fixed object budget (windup 420) was already exceeded by the baseline from stage 4 because the number grows with content.
- **D-10 Neither "retry" nor "skip under load" is a safe blanket policy** (H-031, H-032); and a fixed-state "matched" scenario passed an input-economy bar that 10-minute sessions refuted (burst advantage 4.2× and 10×) — both kinds of measurement are needed (AGENTS 2026-11-25).
- **D-11 One function answering two questions broke both.** `night_level()` returning 0 indoors made the room's window show morning at night; splitting `sky_night()` and then delegating the override check removed the dawn sequence — "같은 검사를 두 곳에 두는 것이 맞는 경우가 있다". Likewise, ice and debris are deliberately absent from the cat path grid while other structures must be present. (AGENTS 2026-08-22, 2026-08-23)
- **D-12 Some properties cannot be shown by real play, and fixtures miss player-ordered states.** "Sells while standing still" never occurs in live play (sale happens on arrival) and belongs to a simulation test; conversely, hour-long sims of hand-arranged factories missed three traps that a buy-as-a-player bot found in 90 minutes. Studio should record which layer proves which property. (AGENTS 2026-12-12, 2026-11-18)
- **D-13 The shared engine and loader cannot be patched per game.** Godot 4.7 web duplicates an AudioBuffer per play, has no bus limiter in sample playback, and ignores runtime-added buses; games mitigate individually (voice-sum budgets, declared bus layouts). Shared loader text was left untouched because several games use it (#194).

---

## Errata (applied 2026-12-14 after review by a separate agent context)

Source of the corrections: `../REVIEW_STEP00.md` (findings R-13, R-14, R-26; sampling log 3.6). Every row was re-checked against the issue comments (`gh issue view <n> --repo 7bvcxz/gamo --comments`, read on 2026-12-14) and the checkout at `427335f8`; nothing was run. "Old line" is the line in this file before the correction. This table is the one place in the appendix that names `file:line`.

| # | Review item | Where (section / old line) | Was | Now | Verified against |
|---|---|---|---|---|---|
| 0 | task instruction | header comment, line 7 | "Reproduced here unedited except for this header." | "Corrected on 2026-12-14 after the review by a separate agent context …"; the pointer to `../AUDIT.md` kept on its own line | — |
| 1 | R-14 (first bullet) | "Conventions", after old line 20 | no statement about citation form | one sentence added: issue numbers and grep-able phrases, not `file:line`; an unsourced "Detected:" clause is the compiler's reading | grep of this file for `path:line` patterns (none before this table) |
| 2 | R-13, 3.6 row 66 (agent only: upheld) | A.3, line 50 | "Every quadrillion-corn report states the same measurement limits …" | not every report: of the nine read, only #184 and #186 give the full set; #173, #187, #195 lack one item each; #192, #193, #194 state only part of it; #188 gives none | comment texts of #173, #184, #186, #187, #188, #192, #193, #194, #195. The review named #188, #192, #193, #194; #173, #187 and #195 are incomplete as well |
| 3 | 3.6 row 12 (drift), R-26 | H-010, line 94 | ratios "at ~40 fps and … at 26 fps" | "at a median 42 fps (640×360) and … at 26 fps (1280×720)" | #186 report: "0.00~1.49(640×360, 중앙값 42 fps)·0.58~1.79(1280×720, 26 fps)" |
| 4 | R-13, 3.6 rows 13–14 (unverifiable) | H-011 "Detected", line 98 | "(a) the 10-consecutive-frame harness" with no source | the source is named (the 2026-12-13 lesson) and the limit stated: the committed BEFORE report shows a walk-state change in one of ten sequences only | `AGENTS.md:159`; `quadrillion-corn/evidence/step19/before/report.json` (`results[].what`: nine "state changes 0", one "state changes 1") |
| 5 | 3.6 row 44 (drift), R-26 | H-042, line 206 | "830–1,200 creations per frame"; "bake repeated shapes (82 per frame)" | 828–1,364 in the #159 report (830–1,200 in the AGENTS lesson); 82 per frame after the redraw fix (AGENTS), 52 per frame at the end (#159) | #159 report: "프레임당 828–1,364개", "프레임당 52개(−94%)"; `AGENTS.md:214`: "830–1200개", "고친 뒤 82개(−90%)" |
| 6 | R-13, 3.6 row 47 | H-046, line 217 | "host load 20–67 with full swap is documented as normal" | recorded as happening at times, not as normal | `popcorn-glory/TESTS.md:27`: "부하 평균이 20–67, 스왑이 꽉 찬 때가 있다" |
| 7 | R-13, 3.6 row 61 | H-064 "Detected", line 278 | "one Xvfb capture, a browser pixel check (gold 0 / white 2,601), the owner's or agent's eye on a screenshot" | Xvfb captures (sky, giant machine) and a look at a screenshot (standing plants); how the white squares were noticed is not recorded; the pixel check was added after the fix and shown to fail on a build with the bug put back | `AGENTS.md:402` (sky), `:362` (giant machine), `:168` (standing plants), `:363` (white squares and the later pixel check) |
| 8 | R-13, 3.6 row 77 (agent only: upheld) | D-8, line 351 | quadrillion-corn "labels a torso proxy for back views" | that is an instruction in a #187 prompt comment, not something the game does | #187 comment of 2026-12-13T01:55:00Z; `git grep -i -e torso -e proxy -- quadrillion-corn` returns nothing |
| 9 | R-14, 3.6 rows 4, 9, 23 (unverifiable) | H-003, H-007, H-018 "Detected", lines 71, 86, 122 | "by eye"; "reviewing evidence images"; "checking seeds 0–299 against a save" | unchanged; not verified: the cited lessons state what went wrong but not how it was noticed. Covered by the new Conventions sentence | `AGENTS.md` entries of 2026-08-19, 2026-10-30, 2026-09-01 read |

Review claims not upheld: none. One was widened (row 2).
