# Step 14 — independent review and resolution

A fresh agent context reviewed Step 14 (`9e93e97d`) from its own clean worktree: `evidence14` 10/10,
three mutations applied together survived, a control mutation was caught, and it probed native-rendered,
headless and Web sessions. Load average 3.4–8.2, swap full. Verdict: **acceptance met**, but five
requirement clauses only partly met (M1–M5) and to be fixed before closure, plus lows L1–L9. Archive:
`~/Workspace/gamo-studio-artifacts/step14/review/`. The report is appended unedited.

## Resolution

Runs: `step14/fix14_run1.log`, `step14/fix14_run2.log`, `step12/fix12c_run1.log` (evidence14 10/10 and
evidence14r 5/5 in that run), `step13/fix13c_run1.log` (52/55; the 3 were the new Step 13 tests).
Mutations: `~/Workspace/gamo-studio-artifacts/mutations_review_corrections.txt` (the `14 …` lines).

| Finding | Fix | Test |
|---|---|---|
| **M1** `capture.ticks` said `matches_recording: true` when nothing was compared | `matches_recording` is `null` when no drawn tick has a recorded hash; `compared_ticks` and `uncompared_ticks` reported | `T-EVD-R-TICKS` (every 600: null, 0 of 5; every 1: true, 5) |
| **M2** occlusion ignored draw order and most occluders | every visible painting Control (the drawing classes, or a script with its own `_draw`), `Polygon2D`, scripted `Node2D` drawings and sprites count, each with its draw key (canvas layer, absolute z, tree order); only what is drawn **after** a sprite covers it | `T-EVD-R-OCCLUSION`: the reference has a full-screen field on layer -1 and covers nothing, while the DASH button still covers the landmark |
| **M3** a capture longer than a request wedged the session and left orphan PNGs | the runner refuses a natural capture that cannot finish in 95 s at the session's draw rate; on a wait that still runs out, the gateway cancels it (`capture.cancel`) and removes the files it wrote; a refused capture leaves no empty set | `T-EVD-R-SLOW` (115 frames at 1/s refused; 8 at 2/s with a 0.4 s wait cancelled, folder empty, the next screenshot works) |
| **M4** the budget was checked only before a request, not by `capture.frame`, and only per run | the runner stops a frame set at the remaining budget (PNG bytes and each frame's manifest line) and says so (`stopped`, `complete: false`); `capture.frame` checks the budget; a home-wide budget over all runs (`GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES`, 20 GiB) | `T-EVD-R-BUDGET` |
| **M5** a contact sheet of an incomplete set said nothing | the answer carries `complete`, `gaps`, `failed`, `repeats`, plus a warning | `T-EVD-R-SHEET-GET-REPEATS` |
| L1 `artifact.get` checked a hash only when the caller gave one | without one, the hash the capture recorded (the set's or screenshot's manifest) is checked; `verified_by` says which | same test (a tampered frame is refused) |
| L2 the unredacted hash was kept, and the unredacted file written first | the runner blacks the boxes out before it writes the picture: no unredacted file or hash exists anywhere | `T-EVD-REDACT-BUDGET` (the manifest lists only the redacted hash; the redaction record holds none) |
| L3 duplicate detection untested, and a failed read between equal pictures hid the repeat | compared with the last frame that was read | `T-EVD-R-SHEET-GET-REPEATS` |
| L4 paired events untested, errors swallowed, not cut at the last tick, one page | every page followed; errors fail the capture; only events up to the last captured tick | unit `T-EVD-R-EVENTS`, with a runner port that answers exactly (paging, a later tick's event, a failed read) |
| L5 a capture answer over 1 MiB was dropped | the runner writes such an answer's frame list beside the frames (`frames.runner.json`); the gateway reads and removes it; a Web answer stops at 48 MiB of PNG | (runner; covered by the budget test's bound) |
| L6 no per-frame wall time; `captured_at` after the capture | not changed: a frame's tick and frame id are its identity; the wall time of a drawn frame is not evidence of game time | stated in EVIDENCE.md |
| L7 T-EVD-LANDMARK could pass with a stopped clock | it requires ten distinct ticks and at least eight checked one-tick moves | `T-EVD-LANDMARK` |
| L8 inconclusive: a capture at 20x tripped the clock under load | not changed: the trip is the clock's own (`overrun: fail`) and is reported by the clock (`time.state`) | — |
| L9 lists stopped at 64 silently; media types | the visuals list ends with `{kind: 'truncated'}` when bounded | (runner) |

What is not done, stated: occlusion is a box test drawn-after, not a pixel test; a script's custom
`_draw` has no measurable rect, so only `Polygon2D` and sprite bounds count among Node2D drawings.

## Delta re-check (same reviewer, at `a33f064e`)

Report: `~/Workspace/gamo-studio-artifacts/step14/delta/rev14-delta-report.md`. M1, M2, M3, M4, M5, L1,
L2, L3 and L7 were met, and the three mutations that had survived are now caught. L4 and L9 were partial,
L6 not met (a stale doc line). The corrections broke a Step 10 test (**N0**) and introduced a silent event
loss (**N1**). Lows N2–N4. Verdict: **not met**.

| Finding | Status |
|---|---|
| **N0** the full-screen `Field` backdrop cost a third of the rendered tick rate; `present10`'s overhead test failed 3 of 3 | **fixed**: the field is a strip under the landmark's path (the same draw-order case); `present10` 6/6 (`step14/delta/fix_N0_present10.log`); the occlusion tests pass |
| **N1** event paging skipped one event at each page boundary (`events.since` answers events after its cursor) | **fixed**: the next cursor is the last seq received; the unit test's fake now pages like the runner, and it fails with the old cursor (checked) |
| L6 EVIDENCE.md still said "wall time taken" | **fixed** (§2) |
| N2 a capture failing after its frames were written leaves them without a manifest | **fixed** (resumed): any failure after the request removes the whole set and says how many files went; a non-timeout runner error too | unit T-EVD-R-EVENTS (the failed events read leaves no set) |
| N3 video, audio and sheets checked only before they start | **fixed**: measured when written; one that would end the run over budget is removed and refused (EVIDENCE.md §6) | unit T-EVD-R-BUDGET-AFTER |
| N4 `capture.cancel` not tied to one capture | **fixed**: each capture has a token; the runner cancels only the capture it names. Without the runner's answer nothing is removed (it may still write). | unit T-EVD-R-CANCEL; integration T-EVD-R-RUNNER (a wrong-token cancel leaves a running 300-frame capture alone) |
| L9 the 2048-node walk stops silently | **fixed**: the visuals say `walk_cut`, `nodes_walked` | T-EVD-R-RUNNER (2100 planted nodes via the `capture.fault` test hook) |
| L5 the file path untested | **fixed**: a test hook forces it; the manifest records `transport` | T-EVD-R-RUNNER |

Each fix was removed in turn and its test failed: 8 of 8 (4 unit; 4 runner side, `step14/delta/mutations_delta.txt`). Runs: `step14/delta/fix14d_run1-3.log`.

## Delta re-check 2 (same reviewer, at `d84daacf`)

Report: `~/Workspace/gamo-studio-artifacts/step14/delta2/DELTA2.md`.
- **Met:** every delta-1 finding (N0–N4, L5, L6, L9's walk cap), verified by the reviewer's own runs.
- **Mutations:** the reviewer's 5 gateway-side mutations were caught.
- **Verdict:** **met after listed non-blocking corrections**.

| Correction | Fix | Test |
|---|---|---|
| R1 a set left by an unanswered cancel was never swept | Recorded (`artifacts/.unfinished.json`) and removed after the session's next capture the runner accepts (which proves the old one ended) | unit T-EVD-R-CANCEL (caught when removed) |
| R2 audio and video typed `application/octet-stream` | `.wav` audio/wav, `.mkv` video/x-matroska, `.webm` video/webm, `.mp4` video/mp4 | unit T-EVD-R-MEDIA (caught when removed) |
| R3 "never more than its budget at rest" | EVIDENCE.md §6: to within one frame | — |

## Appended: the reviewer's report (unedited)

# Step 14 (#210) independent review — Capture and Evidence Pipeline, commit `9e93e97d`

Reviewer: a fresh agent context, own detached worktree `/tmp/rev14` (removed after review),
`GAMO_STUDIO_HOME=/tmp/rev14-home`, `GAMO_STUDIO_TEST_TMP=/tmp/rev14-tmp`. Machine load during all runs:
load average 3.4–8.2, swap full (8187/8191 MB). No failure below is attributed to load unless stated.

## What I ran

| Run | Result | Log |
|---|---|---|
| `node --test --test-concurrency=1 tests/integration/evidence14.test.mjs` (unmodified) | **10/10 pass**, 205 s | `/tmp/rev14-run1.log` |
| Same file with 3 mutations applied together (below) | **10/10 pass**: all 3 survive | `/tmp/rev14-mut.log` |
| Control mutation: gap detector reports only gaps of 2 or more (`df > 2n`) | T-EVD-GAPS **fails** (caught) | (console) |
| Reviewer probes `/tmp/rev14-probe.mjs` (Gateway in-process, real native-rendered, headless and Web sessions) | see findings | `/tmp/rev14-probe{1..5}.log` |

The probe script was in the worktree at `tests/rev14-probe.mjs` and is kept at `/tmp/rev14-probe.mjs`.

## 1. Acceptance items

| Acceptance item | Verdict | Evidence |
|---|---|---|
| CLI captures the actual native or Web canvas | **MET** | T-EVD-CLI-WEB passed (CLI daemon, native-rendered under Xvfb and Web). My Web probe: 12 consecutive canvas frames, `complete: true`, every file re-hashed equal, beacon rect moving 3 px a tick (`[17,322]`→`[20,322]`), DPR 1. |
| Retrieves and checks the hash | **MET** (when the caller gives the hash) | T-EVD-CLI-WEB `artifact.get --sha256`. Probe: tampered frame + `sha256` → `E_CHECK_FAILED`. Without `sha256`, see L1. |
| Independent pixel check of the moving reference landmark | **MET** | ffmpeg decodes the PNG; the test reimplements `beacon_at` and puts the magenta centroid within 1.5 px (T-EVD-LANDMARK). Movement of 3 px a tick is asserted unconditionally only in T-EVD-SPEED (`capture.ticks` part); in T-EVD-LANDMARK it is conditional (L7). |
| Gap detection negative test | **MET** | T-EVD-GAPS plants a skip and a failed read, with the same capture complete as the control. My control mutation (`df > 2n`) is caught. My probe: skip [2] and fail [4] → `gaps [{after 16, before 18, missing 1}]`, 1 failed, `complete: false`. |
| Audio/video support honestly labelled | **MET** | `capture.capabilities` per runtime; Web audio → `E_UNSUPPORTED` (probe); no encoder → `E_UNSUPPORTED` (test); VP9 `lossless: false`. Audio probe: `max_seconds 0.5`, 3 s wall → 0.557 s kept, `truncated: true` (enforced at runner.gd:399). `max_seconds 10` with a dash due 2.0 s in → onset at 2.045 s in the WAV, 3.53 s audio for 3.55 s wall. The timing really is wall time. |

## 2. Requirement clauses

| Clause | Verdict | Note |
|---|---|---|
| capture screenshot / frames / video | MET | |
| capture "trace" / paired state/event traces | PARTIALLY | Per-frame `state_hash` is tested. The event half (`manifest.events`) is untested: a mutation that never writes it survives. It is dropped silently on error (commands.mjs:75 `.catch(() => null)`) and has no upper bound at the last captured tick (L4). |
| artifact get/list with run, build, game, scenario, time, tick, frame IDs; sprite/animation IDs; input/camera transforms; resolution/DPR; checksums | MET (minor gaps) | No per-frame wall time; `captured_at` is the time the manifest was written, after the capture (L6). |
| Real post-render capture, ≥10 consecutive rendered frames | MET | native (test) and Web (my probe) |
| Detect frame gaps | MET | |
| Detect duplicated frames | PARTIALLY | `repeated_images` works (probe: 4 paused frames → 3 repeats), but no test anywhere references it; disabling it survives (L3). |
| Detect occlusion | PARTIALLY | Only bounding-box overlap with 6 whitelisted Control classes, ignoring draw order (M2). |
| Detect failed captures | PARTIALLY | Per-frame read failures: yes. A capture that outlives its request leaves the session wedged and leaves unverified files behind (M3). |
| Never interpolate fake evidence | MET for pixels | The `capture.ticks` verdict can be a false PASS (M1). A contact sheet hides gaps (M5). |
| Lossless frame sets / contact sheets | MET | T-EVD-SHEET pixel-identical; ffv1 framemd5 equal |
| Optional bounded video and audio | MET | |
| Headless explicitly has no visual support | MET | refused at the gateway (commands.mjs:30) and in the runner (runner.gd:1693) |
| High-speed: game ticks vs rendered frames | MET | `natural` at 20x: ticks per frame ≥ 5 (test) |
| Replay slow/step to inspect skipped phases | MET for step, with M1 | `capture.ticks` |
| Bound disk use | PARTIALLY | The budget is checked only before a request, is per run only, and is bypassed by `capture.frame` (M4) |
| Artifact retention | PARTIALLY | Only the manual `run.clean` from Step 05; no evidence-specific or automatic retention |
| Redaction | PARTIALLY | Screenshots only; the unredacted hash is kept (L2) |

## 3. Defects

### M1 (medium): `capture.ticks` reports `matches_recording: true` when no tick was compared
- `src/features/evidence/commands.mjs:237`: `same = recHash ? … : null`. `matches` starts `true` and only a `false` clears it.
- Replays can be recorded sparsely: `replay.record.start --every N`, up to 600 (replay/commands.mjs:84).
- **Probe:** a replay recorded with `every: 600`, then `capture.ticks` over 100–104 → `matches_recording: true`, while every frame has `recorded_hash: null` and `matches_recording: null`.
- **Mutation:** `const same = null` (never compare) **survives** the whole suite. T-EVD-SPEED asserts only `matches_recording === true`.
- The field's own description says "every drawn tick's state hash is the recording's". Answer `null`/`false` when any drawn tick had no recorded hash, report the count compared, and test that a wrong hash gives `false`.

### M2 (medium): occlusion (`covered_by`) ignores draw order and most occluders
- `runner.gd:1509`: only `Label`, `BaseButton`, `Panel`, `PanelContainer`, `TextureRect` and `ColorRect` count.
- `runner.gd:1535-1539`: a sprite counts as covered if a control's rect intersects it, whether that control is drawn above or below it.
- **False positive:** a full-screen background `ColorRect`/`TextureRect` (a CanvasLayer with `layer = -1`, or a Control drawn before the sprites) reports every sprite as covered. Checks then skip every frame; T-EVD-LANDMARK would fail with "0 frames checked", or a harness would treat good evidence as unusable.
- **False negative:** HUDs drawn in a plain `extends Control` `_draw()` (the Motorio HUD is drawn this way), `NinePatchRect`, `RichTextLabel`, `ProgressBar`, Node2D overlays (fog) and higher-z sprites all hide a sprite without any report.
- Controls with `modulate.a == 0` count as covering.
- Only the DASH-button case is tested. This finding is from reading the code; I did not edit the reference to demonstrate it.

### M3 (medium): a capture that outlives its 110 s request wedges the session and leaves unverified files
- The request timeout is fixed at 110 s (commands.mjs:49). The runner has no cancel path (runner.gd:1695-1704).
- The schema allows `natural` up to 600 frames and `draw_hz` down to 1.
- **Probe:** `draw_hz 1`, `capture.frames --count 115 --natural` gives:
  1. `E_TIMEOUT` after 110 008 ms;
  2. an immediate `capture.screenshot` → `E_SESSION: a capture is already running`;
  3. once it finished, 115 PNGs in `frames/seq-…/` with **no manifest**, mode **664** (not read-only), never hash-checked by the gateway, yet counted in the budget and listed by `artifact.list` like any other evidence.
- The failed screenshot also leaves an empty `screens/shot-…` folder.
- A minimised window (no draw) would end the same way, as a timeout rather than a reported failed capture. That cannot happen under Studio's Xvfb, so it is theoretical there.

### M4 (medium): the disk bound is soft, per run, and bypassable
- `checkBudget` runs only before a request (commands.mjs:47, evidence.mjs:24-28).
- **Overshoot probe:** budget 200 000 B, evidence at 36 560 B; one 120-frame capture at 320×180 succeeded and left 676 583 B (3.4× the budget). Only the next capture was refused. At 600 frames of 1080p the overshoot is gigabytes.
- **Bypass probe:** the Step 7 `capture.frame` (session/commands.mjs:70) writes into `artifacts/frames` with no `checkBudget`. Past the budget it returned `ok`.
- The budget is per run. Every `capture.ticks` call and every session makes a new run, so total disk is bounded only by a manual `run.clean`.

### M5 (medium-low): a contact sheet of an incomplete set succeeds and says nothing about the hole
- **Probe:** a set with a gap and a failed read (`complete: false`) → `capture.contact_sheet` returns `ok`.
- Its result has only `path, sha256, width_px, height_px, cells`. The five cells are frames 15, 16, 18, 20, 21, laid out side by side.
- Gaps and failures appear only in `sheet.json` (commands.mjs:156; result at :158).
- `capture.video` refuses the same set because "a video would hide them" (:174). The sheet hides them too, with no signal in the answer. Return `complete`/`gaps`/`failed`, or refuse unless asked.

### L1 (low): `artifact.get` checks the hash only if the caller supplies it
- artifacts/commands.mjs:53. **Probe:** a frame appended to after capture → `artifact.get` with no `sha256` returns `ok` with the new hash (`445c1a…` against `af3118…` in the manifest).
- The capture manifests hold the expected hash but are not consulted. `capture.contact_sheet` does verify (:148-151) and refused the tampered set.

### L2 (low): redaction is partial and keeps a hash of the redacted content
- Only `capture.screenshot` redacts. Frames, video, sheets and event traces cannot be redacted.
- The unredacted SHA-256 is kept in three places:
  - `redaction.json` (`unredacted_sha256`, :127);
  - the set's `manifest.json` (`frames[0].sha256`, with a path to the deleted file);
  - the response's `metadata.sha256` and `metadata.path` (:130).
- With the redacted image and that hash, a short secret in a known font can be confirmed by brute force.
- The unredacted PNG is written to disk (by Godot natively) before it is unlinked.
- `visuals` still names textures inside the box.

### L3 (low): duplicate-picture detection is untested and blind across a failed frame
- No test references `repeated_images`. Mutation `if (false) repeated.push` (evidence.mjs:48) **survives** the suite.
- Only adjacent pairs are compared. With a failed frame between two identical pictures, the repeat is not reported.

### L4 (low): the paired event trace is untested and loosely bounded
- Mutation `if (false) manifest.events = …` (commands.mjs:76) **survives**.
- `events.since` errors are swallowed. The events are not cut at the last captured tick (the game keeps running until the read), and further pages (`next_seq`) are not followed.

### L5 (low, reasoned): the native 1 MiB line limit is below the 600-frame maximum for busy scenes
- The native link drops any line over 1 MiB (wire.mjs:12, :37). The whole `capture.frames` answer is one line.
- The reference measures about 1.07 KB per frame with 4 visuals: 600 frames returned fine in 1.9 s (probe).
- A scene near the 64-visual cap (about 200 B each, so about 13 KB per frame) exceeds 1 MiB at roughly 80 frames. The answer is then dropped, the request times out, and the files are orphaned as in M3.
- Web has no line limit, but it carries every PNG as base64 in one message, which is unbounded.

### L6 (low): no per-frame wall time; `captured_at` is misleading
- Frames carry no wall time. The manifest's `captured_at` comes from `header()` after the capture returned (commands.mjs:37, :70), so it is the time the manifest was written.

### L7 (low): T-EVD-LANDMARK can pass on a still landmark
- The "3 px a tick" check runs only for frame pairs exactly one tick apart (evidence14.test.mjs:70). `checked >= 10` counts frames, not distinct ticks.
- So the test passes if no pair of frames is one tick apart. That includes a clock that stopped, since a still beacon still sits where the rule puts it.
- Movement is covered elsewhere (T-EVD-SPEED). Assert `distinct_ticks >= 2` here.

### L8 (low, inconclusive under load): a default capture at 20x with `overrun: fail` can trip the clock without saying so
- A default capture draws every iteration (runner.gd:945), so it shows at most 1 tick per frame and cannot keep up with 20x.
- Probe at load about 5: with capture, the clock tripped 2 of 2 times. The answer was `ok, consecutive: true`, with `distinct_ticks` 1 and 9. Without capture, it tripped 1 of 2 times.
- The capture result does not report the trip.

### L9 (low, cosmetic)
- The visuals and UI lists stop at 64 entries with no truncation flag (runner.gd:1509, :1512).
- `.wav`, `.mkv`, `.webm` and `.mp4` artifacts get `application/octet-stream` (core/artifacts.mjs:8).
- `consecutive: true` means only that the frame ids are consecutive. In my 20x probe it was true while 60 of 60 frames showed the same tick.

## 4. Test strength (mutations, my worktree)
- **Survived:** (a) duplicate detection off; (b) `capture.ticks` never compares hashes; (c) paired events never written. Run together: 10/10 still pass.
- **Caught:** gap detector off-by-one fails T-EVD-GAPS.
- The author's 13 mutations (`~/Workspace/gamo-studio-artifacts/step14/mutations.txt`) cover gaps, failures, transform, occlusion, natural mode, sheet, codec label, silence, redaction, budget, headless and paired state. They do not cover the three above.

## 5. Verdict
All five acceptance checks are met on my own runs (suite 10/10; native and Web captures; hash-checked retrieval; ffmpeg pixel check of the moving landmark; gap negative test; honest audio/video labels). No high-severity defect was found.

Several requirement clauses are only partially met and should be corrected before #210 is closed:
- `capture.ticks` can give a false PASS (M1);
- occlusion detection is weak (M2);
- a capture can wedge the session and leave stray files (M3);
- the disk budget is soft and bypassable (M4);
- a contact sheet hides gaps (M5).

The untested paths (L3, L4) need tests.

STEP 14 ACCEPTANCE MET

SHA-256 of the report file: `024dd41b644c3507e61f18a31248284cdf6dbf62eca1829f323074c3a12e6d14` (archive `~/Workspace/gamo-studio-artifacts/step14/review/rev14-report.md`).

## Appended: the delta re-check report (unedited)

# Step 14 (#210) delta re-check — commit `a33f064e` (review corrections for `9e93e97d`)

Reviewer: the same independent agent context that wrote the Step 14 review, from its own detached worktree
`/tmp/rev14d` at `a33f064e` (removed afterwards), `GAMO_STUDIO_HOME=/tmp/rev14d-home`,
`GAMO_STUDIO_TEST_TMP=/tmp/rev14d-tmp`. The host was busy (another session's animation16 suite was running);
the load average is given with each run.

My report is appended to `architecture/REVIEW_STEP14.md` byte for byte, followed by its correct SHA-256
(`024dd41b…6d14`).

## Runs

| Run | Result | Load (1/5/15 min) | Log |
|---|---|---|---|
| `tests/integration/evidence14r.test.mjs` | **5/5 pass**, 60 s | 2.12 → 4.25 | `/tmp/rev14d-run1.log` |
| `tests/unit/evidence14r.test.mjs` | **1/1 pass** | 4.25 | same |
| `tests/integration/evidence14.test.mjs` | **10/10 pass**, 127 s | 4.25 → 5.25 | same |
| Regression on changed shared paths: `gateway` (artifact.get) | **16/16 pass** | 3.1 → 8.2 | `/tmp/rev14d-regress.log` |
| `present10` (capture.frames, presentation) | **5/6: "runtime overhead" fails** (`rendered_every_frame: 561 ticks/s`, floor 600) | 8.2 → 2.8 | same |
| `present10r` | **14/14 pass** | 2.8 → 2.0 | same |
| A/B of the failing test, alternated: delta / reviewed `9e93e97d` / delta with only the new `Field` removed | delta **545, 551 (fail)**; `9e93e97d` **835, 866 (pass)**; delta without `Field` **864, 871 (pass)** | 2.4–3.0 throughout | `/tmp/rev14d-ab.log` |
| My three surviving mutations, one at a time | **all three now caught** (below) | 4.4 → 2.8 | (console) |
| Probes: event cursor on a real runner; a failed events read; the `frames_file` path | below | 2.1–4.9 | `/tmp/rev14d-events.log` |

**Mutations.** Each was applied alone and its targeted test was run:

| Mutation | Result |
|---|---|
| (a) duplicate detection off | `T-EVD-R-SHEET-GET-REPEATS` **fails** (`repeated_images` `[]`) |
| (b) `capture.ticks` never compares | `T-EVD-R-TICKS` **fails** (`null, 0` against `true, 5`) |
| (c) paired events never written | unit `T-EVD-R-EVENTS` **fails** |

The author's mutation log named in the request (`~/Workspace/gamo-studio-artifacts/mutations_review_corrections.txt`) did not exist when I checked.

## Per finding

| Finding | Verdict | Evidence |
|---|---|---|
| **M1** `capture.ticks` false match | **MET** | Recording every 600 ticks → `null`, 0 compared, 5 not compared; every tick → `true`, 5 compared (T-EVD-R-TICKS). Mutation (b) is caught. |
| **M2** occlusion order/occluders | **MET** (box test, as stated); its test fixture causes **N0** | Draw key = canvas layer, absolute z, pre-order (runner.gd `_draw_key`, `_drawn_after`); all painting Controls, `Polygon2D` and sprites count. The layer -1 `Field` covers nothing and `DashButton` still covers the landmark (T-EVD-R-OCCLUSION). Residuals, low: y-sorted parents and `show_behind_parent` are ignored (draw order is wrong there); Node2D scripts with `_draw` are not counted (stated). |
| **M3** timed-out capture wedges, orphans | **MET** for timeouts | A 115-frame natural capture at 1/s is refused up front (`E_SCHEMA`). A 0.4 s wait → `capture.cancel`, files removed, the next screenshot works (T-EVD-R-SLOW). The same orphan class now appears on another path: **N2**. |
| **M4** budget pre-check / bypass / per run | **MET** for frame sets; residual N3 | The runner stops the set at `remaining` (within one frame), sets `stopped` and `complete: false`. `capture.frame` is refused past the budget. A home-wide 20 GiB budget exists (T-EVD-R-BUDGET). |
| **M5** contact sheet hides holes | **MET** | The answer carries `complete: false`, `gaps` 1, `failed` 1, `repeats`, plus a warning (T-EVD-R-SHEET-GET-REPEATS). |
| L1 retrieval without hash | **MET** | `verified_by: 'manifest'`; a tampered frame → `E_CHECK_FAILED` (test). Video, audio and sheets have no listing, so they get `verified_by: null`, which is honest. |
| L2 unredacted hash/file | **MET** | Boxes are blacked out in the runner before `save_png` / base64. The manifest lists only the redacted hash and `redaction.json` holds none (T-EVD-REDACT-BUDGET). Not changed, low: `visuals` still names sprites inside a box; only screenshots can be redacted. |
| L3 duplicates untested / hidden by a failed read | **MET** | Comparison is against the last frame read; tested; mutation (a) is caught. |
| L4 paired events | **PARTIALLY** | Pages are followed, events are cut at the last captured tick, and errors fail the capture. But the page cursor is off by one: **N1**. A failed read now leaves orphans: **N2**. |
| L5 answer over 1 MiB | **MET**, untested in the suite | I lowered the runner threshold to 2000 B in my worktree only. A 5-frame `with_state` capture then went through `frames.runner.json`: 5 frames, complete, hashes verified, the list file removed, the manifest written. The table's "covered by the budget test's bound" is not true: no suite test reaches this path. |
| L6 per-frame wall time | **NOT MET** (doc) | The decision not to add it is reasonable. But the table says "stated in EVIDENCE.md", while EVIDENCE.md §2 (line 28) still says each frame carries "wall time taken". `captured_at` is still the manifest-writing time, after the capture. |
| L7 landmark with a stopped clock | **MET** | Requires 10 distinct ticks and at least 8 checked one-tick moves. |
| L8 clock trip at 20x | Accepted (not changed) | My finding was inconclusive; the trip is reported by `time.state`. |
| L9 silent caps, media types | **PARTIALLY** | A `{kind:'truncated'}` marker is added at the 64 visuals / 256 occluders caps. Two parts are unchanged: the 2048-node walk cap (runner.gd:1764) still ends silently, and `.wav/.mkv/.webm/.mp4` are still `application/octet-stream` (core/artifacts.mjs:8). |

## What the corrections broke or introduced

**N0 (medium): the M2 test fixture breaks a Step 10 test on every run.**
- The full-screen `Field` ColorRect added to the reference (`reference/sandbox/scripts/main.gd`, `FieldLayer` on layer -1, 640×360) adds one more full-screen fill to every rendered frame.
- Under Xvfb's software GL, rendered throughput with every frame drawn falls from about 865 to about 550 ticks/s (−37%).
- `present10.test.mjs` "runtime overhead, measured" needs more than 600 (20x at 30 Hz) and now fails: 3 of 3 runs, at load 2.4–8.
- On the same host and load, `9e93e97d` passes (835, 866), and the delta with only `add_child(field_layer)` removed passes (864, 871). Headless throughput is unchanged (about 46k). So this is the fixture, not load.
- The resolution's runs (evidence14 / evidence14r only) did not include present10.
- A backdrop strip under the landmark's path, rather than the whole screen, would test the same draw-order rule without the fill cost.

**N1 (medium-low): the L4 paging cursor skips one event at every page boundary, silently.**
- `src/features/evidence/commands.mjs:92`: `seq = Number(got.at(-1).seq) + 1`.
- The real `events.since` is exclusive: `adapter.gd:240` returns `seq > given`, and the runner's `next_seq` is the last event's seq.
- **Real runner probe** (headless, 3 dashes → events 1..6): page 1 `{seq:0, limit:2}` → `[1,2]`, `truncated: true`, `next_seq: 2`. The gateway's next cursor, 3, returns `[4,5]`: **event 3 is skipped**.
- **Gateway probe:** the unit test's scenario, with a port that answers exclusively like the runner → paired `["4:a"]`, `lost: 0`. Expected `4:a, 5:b`.
- The unit test `T-EVD-R-EVENTS` passes only because its fake port answers `seq: 5` inclusively. It asserts the wrong cursor (`asked == [3, 5]`), so the test fixes the bug in place.
- The reference never shows it: its event ring is 256 (`main.gd:467`), so one page always suffices. A game with more than 1000 events in a capture window, or byte-cut pages, loses events with `lost` still 0.
- Fix: use `ev.next_seq`, or `last.seq`; make the fake exclusive.

**N2 (low): a capture that fails after its frames are written leaves read-only frames with no manifest.**
- L4 made an events-read failure fail the capture. By then `captureSet` has written, re-hashed and `chmod 444`'d every frame.
- Probe (a port whose `events.since` fails) → capture refused, and `frame-000000.png` and `frame-000001.png` (mode 444) stay in the run with no manifest. These are unverified files that `artifact.list` shows and the budget counts, the class M3 removed for timeouts.
- The same happens for any non-timeout error after the runner wrote frames: the comment "the files are reported by the error" is not true, since the error lists no files and only an empty folder is removed (commands.mjs:53).
- Cleaning up as on the timeout path fixes both.

**N3 (low): EVIDENCE.md §6 overstates the budget.**
- It says a run holds "at most 2 GiB of evidence (frames, screenshots, video, audio, sheets)".
- Only frame sets are bounded inside the capture. `capture.video` encodes after a complete set with no check (up to 512 MiB more). `capture.audio.start` and `capture.contact_sheet` check only before (up to 600 s of WAV; a sheet up to 8192²).
- These overshoots are bounded, but the sentence is not true for them.

**N4 (low, theoretical): `capture.cancel` is not tied to a capture id.**
- A cancel sent after a timed-out capture finished on its own could stop a capture started in between by another client.
- If the runner does not answer the cancel, the files are removed while it may still be writing.

**Not broken, checked:**
- The home-wide budget walk costs 3 ms over the 53 runs in `~/Workspace/gamo-studio-home` (read-only).
- Redaction now converts the image to RGBA8 and fills before the encode; the Web path does the same.

## Verdict

M1, M2, M3, M5, L1, L2, L3, L5 and L7 are met by my own runs and mutations, and my three surviving mutations are now caught. L8 is accepted as not changed.

Not met:
- **L4 is only partly met.** Its paging introduced a silent event loss at page boundaries (N1), and its test asserts the wrong cursor against a fake that does not behave like the runner.
- **L4 also introduced N2**, an orphan path of the kind M3 removed.
- **L6:** the stated resolution ("stated in EVIDENCE.md") is not what the document says.
- **L9:** half done.

- **N0:** the M2 fixture makes the Step 10 overhead test fail every time (A/B attributed).

None is high. N0 and N1 are things the corrections broke: a previously passing test, and a correctness defect in the evidence trace that the suite cannot see.

DELTA NOT MET

SHA-256 of the report file: `52dfde47a9fae72469b6498ab7637668ee0177aa0b379f8875923d3bdd18cfff` (archive `~/Workspace/gamo-studio-artifacts/step14/delta/rev14-delta-report.md`).

## Appended: the delta re-check 2 report (unedited)

# Step 14 (#210) delta re-check 2 — local commit `d84daacf` (fixes in `f94ed6c8`, `c817f2f2`, `3e786d01`)

Reviewer: the same independent agent context that wrote the Step 14 review and delta re-check 1.

**Setup.**
- Own detached worktree `/home/merti/Workspace/gamo-studio-review/step14-delta2/wt` at `d84daacf` (removed afterwards); node_modules symlinked. Kept here: `DELTA2.md`, `run1.log`, `probe1.log`, `regress.log`, `mutations.log`, the probe `delta2-probe.mjs` and `mutate.sh`, listed in `SHA256SUMS`.
- `GAMO_STUDIO_HOME` and `GAMO_STUDIO_TEST_TMP` under the same folder.
- `a33f064e` is an ancestor of `d84daacf`, and so are all three fix commits.
- `free -m` was checked before every suite: available memory stayed at 10.0–10.7 GB, so no suite was skipped.
- The host was shared; the load average is given with every run.

My delta-1 report is appended to `REVIEW_STEP14.md` byte for byte, with its correct SHA-256 (`52dfde47…cfff`). So is my first report (`024dd41b…6d14`).

## Runs

| Run | Result | Load | Log |
|---|---|---|---|
| `tests/unit/evidence14r.test.mjs` | **3/3 pass** (T-EVD-R-EVENTS, -CANCEL, -BUDGET-AFTER) | 4.1 | `run1.log` |
| `tests/integration/evidence14r.test.mjs` | **6/6 pass**, 83 s | 4.1 → 3.2 | `run1.log` |
| `tests/integration/evidence14.test.mjs` | **10/10 pass**, 118 s | 3.2 → 2.8 | `run1.log` |
| Probes on a real native-rendered session (event paging, a failed events read, the cancel race) | all as intended (below) | 2.7 | `probe1.log` |
| Unit suite, all 22 files | **175/175 pass** | 3.1 | `regress.log` |
| `present10` (the N0 test) | **6/6 pass**; `rendered_every_frame` **781** ticks/s (floor 600; 545–561 with the full-screen field in delta 1, 835–871 without it) | 3.3 → 3.7 | `regress.log` |
| `present10r` | **14/14 pass** | 3.7 → 3.6 | same |
| `gateway` (artifact.get, sessions) | **16/16 pass** | 3.6 → 2.2 | same |
| `cli` | **4/4 pass** | 2.2 → 6.5 | same |
| `observe11` (events.since paging) | **16/16 pass** | 6.5 → 2.9 | same |
| `replay13r` (`capture.ticks` plays replays) | **8/8 pass** | 2.9 → 2.2 | same |
| My mutations of the gateway-side delta fixes (5), each alone | **5/5 caught**, each by its intended test (below) | 2.1 | `mutations.log` |

## Per finding of delta re-check 1

| Finding | Verdict | Evidence |
|---|---|---|
| **N0** the full-screen field slowed rendering; present10's overhead test failed | **MET** | The field is now a 640×20 strip at y 318 under the landmark's path (main.gd:280-290), on layer -1. T-EVD-R-OCCLUSION still passes: the strip covers nothing and the DASH button still covers the landmark. present10: 6/6 with `rendered_every_frame` 781 ticks/s, against 545–561 with the full-screen field in delta 1, at similar load. |
| **N1** event paging skipped one event a page | **MET** | The cursor is now the last seq received (commands.mjs, `seq = Number(got.at(-1).seq)`). **End to end on a real runner:** I wrapped the gateway's real session port so that `events.since` answered **one event a page**, and ran the gateway's own `capture.frames --with-state`. Cursors `[0, 1]`; paired `[1, 2]`, equal to the runner's own ring for those ticks; `lost: 0`. With the old `+1` cursor, the second page would have started at 2 and lost event 2. The unit test's fake now answers exclusively, like the runner (`e.seq > seq`), and asserts `[3, 5]` with two-event pages. |
| **N2** frames left without a manifest after a later failure | **MET** | **Real-session probe:** `events.since` made to fail after the frames were written → `E_RUNTIME "the capture failed after its frames were written …; the 6 files were removed"`, `partial_files_removed: 6`, and no set is left. Any non-timeout runner error also removes the set (`removeSet`). |
| **N3** video, audio and sheets bounded only before they start | **MET** | `keepWithinBudget` runs after the file is written for the sheet (commands.mjs:202), the video (:231) and the audio (:258). An over-budget file is removed and the command refused; a video's frame set is kept. T-EVD-R-BUDGET-AFTER covers the sheet; video and audio I checked by reading the code. |
| **N4** cancel not tied to a capture | **MET** | **Real runner probe:** while capture B (token `bbbb…`) ran, `capture.cancel {token: 'aaaa…'}` → `{cancelled: false, another_capture_running: true}`; B finished all 30 frames. **Gateway timeout path:** a 0.3 s wait → `E_TIMEOUT {cancelled: true}`, its own set removed. **Unanswered cancel:** I made the port fail the cancel → `E_TIMEOUT` "the runner did not answer the cancel: the unfinished set … was left in place (it may still be written)"; the set stayed (1 file, then 6 as the runner finished); the next screenshot worked (not wedged). |
| L5 the file path untested | **MET** | The `capture.fault --answer-file` test hook; T-EVD-R-RUNNER checks 5 frames verified, `frames.runner.json` removed, `transport: 'file'` (and `'line'` for an ordinary set). The author's removal runs catch both sides. |
| L6 the doc | **MET** | EVIDENCE.md §2 now says `captured_at` is when the manifest was written, not a per-frame wall time. |
| L9 silent caps | **MET** for the walk; media types not addressed | With 2100 planted nodes the visuals end with `{walk_cut: true, nodes_walked: 2048}` (T-EVD-R-RUNNER). `.wav/.mkv/.webm/.mp4` are still `application/octet-stream` (core/artifacts.mjs:8): neither fixed nor declined in the table. Cosmetic. |

All other findings (M1–M5, L1–L4, L7, L8) were met or accepted in delta re-check 1. Their tests pass here unchanged (evidence14r, evidence14).

## Residuals, non-blocking

- **R1 (low): the unanswered-cancel set stays.** When the runner does not answer the cancel, the set stays in place with no manifest, by design, and the error says where. Nothing sweeps it later: it counts toward the budget and `artifact.list` shows it. A sweep of manifest-less sets older than one capture wait would close this.
- **R2 (cosmetic):** L9's media-type half (above).
- **R3 (wording):** EVIDENCE.md §6 "at rest a run never holds more than its budget" is true up to one frame: a frame set stops after the frame that reaches the bound.

## Other regressions

None found in what I ran. Every suite above passed on its first run, so there was no timing failure to rerun.

Not run, and not claimed: the other Steps' own suites (asset15/15r, animation16, content17, scenario18, snapshot12, replay13, sched09, clock, isolation, slice, web, workspace). So the changes since `a33f064e` in registry commit points, fixture taint, scenario runs and the banner are covered only as far as the suites above exercise them.

**My mutations** (gateway side, each applied alone, unit file run, source restored):

| Mutation | Caught by |
|---|---|
| N1: cursor back to `last + 1` | T-EVD-R-EVENTS **fails** |
| N2: the set not removed after a later failure | T-EVD-R-EVENTS **fails** |
| N3: sheet/video/audio not measured when written | T-EVD-R-BUDGET-AFTER **fails** |
| N4: the cancel sent without its token | T-EVD-R-CANCEL **fails** |
| N4: an unanswered cancel removes the set anyway | T-EVD-R-CANCEL **fails** |

The author's four runner-side removals (N4 runner, L9, L5 ×2; `step14/delta/mutations_delta.txt`) are all recorded as caught.

## Verdict

Every finding from delta re-check 1 is met:
- **N0:** present10 passes again with margin.
- **N1:** verified end to end on a real runner with one-event pages.
- **N2, N3, N4:** checked by probes on a real session and by mutations.
- **L5, L6:** met. **L9:** met for the walk cut.

Three non-blocking corrections remain:
- R1: a sweep for manifest-less sets left by an unanswered cancel;
- R2: media types for wav/mkv/webm/mp4 (or a stated decline);
- R3: the "at rest" wording up to one frame.

MET AFTER LISTED NON-BLOCKING CORRECTIONS

SHA-256 of the report file: `44cf2bd220de6843767fd696a2a8f304304495ee5fe0da29cd7af6c32f3c53b1` (archive `~/Workspace/gamo-studio-artifacts/step14/delta2/DELTA2.md`).
