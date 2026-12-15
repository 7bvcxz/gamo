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
