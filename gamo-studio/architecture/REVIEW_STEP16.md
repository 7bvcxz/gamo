# Step 16 — independent review and resolution

A fresh agent context reviewed Step 16 (`8c0c796e`) from its own worktree. Unit 4/4 and integration 4/4
passed, and the rendered artifacts were real. Verdict: **not met**. The main finding (high): the checks
compared Studio's own drawing (its GDScript placement) with Studio's own model, so a Corn regression of the
H-001 kind would pass. The trace and the chest fixture were circular, H-001's real symptoms passed,
exceptions excused anything, and the seams were untested. Archive:
`~/Workspace/gamo-studio-artifacts/step16/review/`. The report is appended unedited.

## Resolution

Runs: `step16/fix16_run1.log`, `step16/fix16_run2.log` (integration 6/6). Mutations:
`~/Workspace/gamo-studio-artifacts/mutations_review_corrections.txt` (the `16 …` lines).

| Finding | Fix | Test |
|---|---|---|
| **1 (high)** the capture checked Studio's own placement against Studio's model; the game's drawing was never under test | `animation.observe` checks **the game's** sprite. The frame the engine's sprite of the game carries each tick is compared with the clip's timing. The pixels in the rect the engine drew it in are compared with the clip's frames (no nearest-match: a frame that does not match is a failure). The rect is compared with the game entity's position minus the draw anchor. At 20x, timing and pixels are checked on the frames the screen shows. Corn draws with its own `_draw` (no sprite node to trace): its adapter must report what it drew, which is Corn's adoption (Step 27). Until then Corn's own placement code is **not** under test, stated in ANIMATION.md §4a | `T-ANIM-OBSERVE` (the reference's landmark, which the game draws: step and 20x pass; a clip 3 ticks off and the cyan texture fail) |
| **2** the "engine trace" recomputed the phase with the formula; pixel identity was null for Corn; null counted as a pass | the trace reports the frame the sprite really holds (`drawn_frame`, from its region); the pixels are matched with **reference renders** of every frame (asked and turned) drawn still by the same engine; at least half the frames must be identified; a picture matching no reference fails | `T-ANIM-RENDER-CORN` (Corn: drawn frame = clock's, and the pixels identify the frames); `T-ANIM-PHASE-GRIP`; mutation "engine phase one tick late" |
| **3** the chest fixture was circular | stated: the drift is the annotations' (by eye, ±2 texels), confirmed by the pixels inside the idle clip, not across idle and walk; reported per frame (`landmark.confirmed`); ANIMATION.md §6 | unit `T-ANIM-CORN-CHEST` (also a moved annotation caught where the pixels are sure) |
| **4** H-001's real failures passed: Studio's mirror control on Corn (anchor = cell centre), a wrong declared facing, a strip misregistered by 20 px in every frame (feet 56 px apart between facings) | the **turn** check: the feet may not jump more than `turn_jump` when drawn the other way (Corn declares 70 texels with its reason, the 0.25 s turn blend); a strip misregistered in every frame is caught; the facing is a declaration that must cite its source (`facing_source`), since pixels cannot tell which way a body faces | unit `T-ANIM-BAD` (every frame shifted: turn); `T-ANIM-REFUSE` |
| **5** an exception excused a jump of any size | exceptions carry `max` (required); beyond it the check fails | unit `T-ANIM-BAD` (a 7 px jump against a 2 px lean) |
| **6** the loop and transition seams were untested | tested: a transition into a clip that starts off its seam, and a loop whose last frame jumps back | `T-ANIM-SEAMS-STOP` |
| **7** annotations only relative | stated (ANIMATION.md §6): moving all annotations by one offset cannot be told from correct ones without a ground truth | — |
| **8** the limit was twice Corn's spec; no stop; a tool disabled the facing and frame checks | the limit is `anchor_tolerance` × scale × stretch + 0.5 px (1.5 px for Corn); `animation.stop` by id, and a capture removes only its own clips; with a tool, the frame and facing come from the references (which include the tool) | `T-ANIM-PHASE-GRIP` (with the tool: every frame identified, facing asked); `T-ANIM-SEAMS-STOP` (stop) |

Not done, stated: Corn's own placement (`Atlas.dst`, the chest offset, the turn blend) is not exercised until
its adapter reports its draws (Step 27). A wrong facing declaration is caught only through its cited source.
The tick-by-tick checks run at step speed; at 10x and 20x, the frames the screen shows are checked (game
sprites through `observe --natural`).

## Delta re-check (same reviewer, at `e8f8d7d7`)

Report: `~/Workspace/gamo-studio-artifacts/step16/delta/DELTA.md` (SHA-256 `df0937046f5dd1a2cd1e31bf12d1a047eb46a1a522c907c580fb5a077f54d2c2`).
- **Met:** findings 2, 6 and 8.
- **Partly met:** findings 1 and 4, plus 3 and 7, which are stated limits.
- New: N1 (medium-high), N2 and N3 (medium), N4 (low).
- Verdict: **not met**.

| Finding | Fix | Test |
|---|---|---|
| **N1** `observe` ignores mirroring | The runner reports `flip_h` and `mirrored` (a flip, or a negative x axis). `observe` matches against the mirrored frames and places by the mirrored anchor. The reference's landmark can now be an asymmetric flag (content `landmark.asset`, and the optional `landmark.anchor`, both data), drawn mirrored by the test controls `beacon_mirror` (about its anchor) and `beacon_mirror_cell` (inside its cell) | T-ANIM-OBSERVE-MIRROR (plain: ok; mirrored about the anchor: ok, every frame matched mirrored; flipped in the cell: timing and pixels ok, placement 8 px off) |
| **N2** no negative placement test | the cell-rule case above | the same test fails when placement is forced to pass |
| **N3** `max` bounded three checks | Every check has a size. The predicate `excusedBy` never excuses an unsized check under a max. | unit T-ANIM-EXCEPTION-SIZES (feet 12 texels off: not excused by 0.5, excused by 13; a grip off the body; the predicate directly) |
| **N4** region-animated sprites read as frame 0 | The runner reports `region_rect`; `drawnFrameOf` matches it to the clip's frame rects | unit T-ANIM-REGION-FRAME |
| Finding 4 rest: a wrong declared facing passes; Corn's turn jump of 70 is loose; the mirror control | Stated: facing is a declaration that pixels cannot verify in general, so it is recorded with its source for audit. Corn's 70 texels is Corn's own declared turn blend. Corn's own draw path is Step 27's (ANIMATION.md §4a) | — |

Each fix was removed in turn and its test failed: 7 of 7 (`step16/delta/mutations_delta.txt`, with the fail-closed predicate rerun after it was exported). Runs: `step16/delta/fix16d_run1-2.log`.

## Delta re-check 2 (same reviewer, at `d84daacf`) — met after listed corrections

Report: `~/Workspace/gamo-studio-artifacts/step16/delta2/DELTA2.md` (appended below with its SHA-256).
- **Met:** N1 (mirroring in `observe`, for engine sprites), N2 and N3. N4 is met at function level.
- **No regression from Step 16.** The four snapshot failures the reviewer saw belong to Steps 12, 13 and 18's
  taint rule; their tests were corrected in `a2f698b1`.
- **Verdict: met after listed non-blocking corrections.**

| Correction | Fix | Test (fails when the fix is removed) |
|---|---|---|
| L1 the runner's `region_rect` had no end-to-end test | A test control draws the landmark as a `Sprite2D` animated by its region (`beacon_region`) | T-ANIM-DELTA2: observed by the region it draws, both frames, on time |
| L2 a mirror by a negative x scale was untested | A test control mirrors the landmark by `scale.x = -1` (`beacon_mirror_scale`) | T-ANIM-DELTA2: observed mirrored, and it passes |
| L3 a flicker exception's `max` was declared in texels, but is a share | Its unit is stated; a flicker `max` above 1 is refused | T-ANIM-DELTA2 |
| L4 UI/CLI parity (3 of 8 animation commands through the CLI) | Stated: the Web editor is Step 23, whose parity gate covers it | — |
| L5 a doc comment above the wrong function | Moved | — |
| Finding 4's rest (declared facing, Corn's turn jump, Corn's draw path) | Stated, as before: recorded with its source; Corn's draw path is checked at its adoption (Step 27) | — |

## Appended: the reviewer's report (unedited)

# Independent QA review: GAMO Studio Step 16 (#212), commit `8c0c796e`

Reviewer: a separate agent. I did not write this code. The review ran in a detached worktree `/tmp/rev16` with `GAMO_STUDIO_HOME=/tmp/rev16-home` and `GAMO_STUDIO_TEST_TMP=/tmp/rev16-tmp`. Machine load at the start was 9.56, with swap full (8191/8191 MB). No test failed, so load did not affect any result below. Paths are relative to `gamo-studio/`.

## Reproduction of the implementer's claims

| Command | Result |
|---|---|
| `node --test … tests/unit/animation16.test.mjs` | 4/4 pass |
| `node --test … tests/integration/animation16.test.mjs` | 4/4 pass, 61 s |

The artifacts are real:
- Corn `idle-to-walk` facing right: the 1:1 `sheet.png` shows 16 consecutive ticks of the mirrored art (basket on the left, facing right).
- Each capture also wrote `slow.apng` and `animation.json`.

From the capture manifests:
- **Corn residuals:** 0.03–1.0 px against a limit of 2 px.
- **Strip residuals:** 0 against a limit of 3 px.
- **Cell rule:** fails at 32 px, for both feet and grip.

**However, `shown_by_pixels` was `null` for all 24 Corn idle frames in both facings.**

## Probes I wrote

The probe script is `tests/probe16.mjs` in my worktree; it is now deleted. Its log was `/tmp/rev16-tmp/probe1.log`.

| Probe | Result |
|---|---|
| A. Corn idle, `face: right, rule: 'cell'` (Studio's own "H-001 class" negative control) | **`ok: true`**, residual_max 1 / limit 2. Corn's anchor is at the cell centre (128 of 256), so `(w − 2·a)·s = 0`. |
| B. Same rule on the chest-registered idle→walk | fails at 4.85 px. This comes only from the chest shift. |
| H. Corn idle declared `facing: 'right'` (the art faces left, which is H-001's root cause), captured `face: right` | **`ok: true`**, facing `same`, flip false. The character is drawn facing left and passes. |
| F. Strip with every frame misregistered by +20 px in x (feet 14 texels off the anchor x) | validate **`ok: true`**; capture facing left **`ok: true`**. At the same `at`, the feet are drawn at x 348 facing right and 292 facing left: **56 px apart**. |
| E. A 30 px jump excused by `reason: 'a small 2 px lean'` | validate **`ok: true`**. |
| D. Chest landmarks on Corn's walk frames | NCC scores 0.63–0.79, all `confirmed: null`. `walk_a_0`, where the drift fixture fires, is 0.69 and unconfirmed. |
| Chest annotations on all four idle frames shifted +6 texels | **`ok: true`**, and every frame reports `confirmed: true`. |
| C. Strip played, then `time.set engine-fixed-step` at 10 and 20, paused `time.advance` of 37/23/41 ticks, then screenshot | The drawn body height matched `phaseAt` for all six samples (94/102/78 px for phases 2/3/0). Correct, but no test in the suite covers this. |

## Mutations (in my worktree, reverted)

| Mutation | Result |
|---|---|
| Runner draws the body +1 px in x | T-ANIM-RENDER-CORN **passes** |
| Runner draws the body +2 px in x | Corn idle **left passes**; idle right fails at 2.46 against 2 |
| Runner draws the previous tick's frame; the trace still reports the current phase | Corn idle left and right **pass**. Caught only at the walk and by T-ANIM-PHASE-GRIP. |
| `loop_seam` check disabled (`src/core/animation.mjs:95`) | All unit tests and REFUSE/CLI **pass**. The render tests never call validate. |
| `transition_seam` / `next` check disabled (`animation.mjs:96`) | All tests **pass**. `next` is not exercised anywhere. |
| Flicker threshold disabled | caught (unit) |

## Acceptance items

| Item | Verdict | Evidence |
|---|---|---|
| Deliberately misregistered or mirrored sprite fails | **PARTIALLY** | Per-frame-inconsistent misregistration and a single mirrored cell fail (T-ANIM-BAD, T-ANIM-REFUSE). The cell rule fails, but only on an off-centre fixture. These pass: the same rule on Corn (A); a wrong declared facing (H); a uniform x misregistration that puts the feet 56 px apart between facings (F). Corn's actual H-001 rule (left edge `at.x + anchor.x·s` with negative width, `quadrillion-corn/scripts/Atlas.gd:52-55`) is not modelled at all. |
| Good reference passes limits derived from its spec | **PARTIALLY** | It passes. The limit is derived as `max(1, anchor_tolerance·scale·stretch) + 1` (`src/features/animation/commands.mjs:173`), which is 2 px: twice Corn's 1-game-px spec. A 1 px drift passes, and a 2 px drift passes one facing. |
| Tool grip correct | **MET (limited)** | Strip, both facings: grip residual 0; it fails at 16–32 px when mis-mirrored. The tool and marker are Studio's own synthetic ones. The grip annotation is checked only as "within 3 px of any body pixel" (`animation.mjs:73`, `onBody`). No game tool is tested. |
| Exact time phases | **PARTIALLY** | Durations 3/1/4/2 are exact by pixels at 1-tick steps. Phases at 10x/20x are correct in my probe C, but only stated in ANIMATION.md §1, never tested. For Corn the only "frame shown" evidence is the trace, which recomputes the phase (defect 2). |
| Corn chest-anchor negative fixture, without mutating the game | **PARTIALLY** | The game is untouched (sha256 and `git status` clean). The drift comes from the manifest's declared chest numbers, not from pixels (`walk_a_0` is unconfirmed, D). The "registered: holds" result is zero by algebra (defect 3). |
| UI/CLI data parity | **NOT MET** (UI) / PARTIALLY (CLI) | No UI exists; "The Web Editor (Step 23) calls the same registry" (`architecture/ANIMATION.md:101`) is a forward claim. CLI = registry is tested only for list/inspect/validate (3 of 6 commands). |
| (body) "Integrate engine rendering and state trace, not imitation preview" | **NOT MET** | See defect 1. |

## Defects

1. **High: the preview imitates the game's placement, so Corn regressions are invisible.**
   - `sdk/godot/studio/runner.gd:1602-1632` (`_place_animation`) re-implements placement, mirroring and timing in a Studio `Sprite2D`. Corn draws through `Atlas.dst` with a negative-width rect, `chest_offset`, a 0.25 s turn blend (`quadrillion-corn/scripts/WorldView.gd:1039-1058`), an idle at 3 Hz of `_time`, and a walk driven by distance (`_gait / STRIDE_UNITS`, `WorldView.gd:1018,1037`).
   - `capture` checks only that Studio's GDScript agrees with Studio's JS model of the same placement (`commands.mjs:188`).
   - Scenario: reverting `Atlas.gd:55` to the H-001 code, inverting `_flip`, or a 60 Hz idle flicker would all leave every Step 16 check green.
   - The "walk" tested uses an invented 2 ticks per frame. Corn's walk has no such timing.

2. **Medium-high: the "engine trace" reports a recomputed phase, not what was drawn.**
   - `_anim_state` returns `"phase": _anim_phase(a)` (`runner.gd:1577`), recomputed from `_executed` with the same formula as `phaseAt`. The `region` actually drawn is in the trace, but `capture` never compares it.
   - `phases_ok` treats `shown_by_pixels === null` as a pass (`commands.mjs:217`), and Corn idle is null at every frame.
   - Scenario: the lag mutation drew every idle frame one tick late and both idle captures still passed with `phase_matches_engine: true`.

3. **Medium: the chest-anchor fixture is circular.**
   - `chest_drift` uses `f.chest − draw_anchor` (`animation.mjs:81`). With registration, `draw_anchor = anchor + chest − canonical` (`commands.mjs:93`), so the drift is `canonical − anchor`: identically 0. "Registered, it holds" cannot fail for any pixels.
   - Unregistered, the 8.1 texels is the difference of two manifest annotations. The pixels never confirm it, because the walk-frame scores are under 0.8.
   - `capture` never measures the chest in the rendered picture.

4. **Medium: H-001's real failure modes are not covered.**
   - The default `anchor_axes: 'y'` (`animation.mjs:69`) ignores x.
   - The facing check (`commands.mjs:197`, `animation.mjs:113`) compares the drawn silhouette with the source cell. It proves a flip happened, not that the character faces the commanded way.
   - The negative control `rule: 'cell'` is blind on Corn's centred anchor (A).
   - Result: a wrong declared facing (H) and a mirrored body far off its feet (F, 56 px) pass. Both are H-001 symptoms.

5. **Medium: exceptions have no bound.** An exception excuses any magnitude (`animation.mjs:58,67`). In probe E, a 30 px jump was excused by "a small 2 px lean". The issue asks for intentional motion to be tolerated "only with explicit evidence"; a free-text reason of at least 8 characters is not evidence. `animation.validate` also accepts a call-time `spec` (`commands.mjs:130`) that can loosen `bob` to 256 or add exceptions.

6. **Medium: seams are untested.** Disabling `loop_seam` or `transition_seam` (`animation.mjs:95-96`) breaks no test. `next` is never exercised, so transition support rests on code that no test checks.

7. **Medium: annotation confirmation is relative only.**
   - The template is the first annotated frame's patch around its own annotation (`animation.mjs:85`). That frame confirms itself (score 1, off 0).
   - A uniform +6 texel error on every chest annotation passes, and every frame is labelled `confirmed: true`.

8. **Low: the residual limit is loose.** It is twice the spec (defect table above) and floored at 1 px. The height residual reuses `anchor_tolerance` instead of `height_tolerance`.

9. **Low: `animation.play` has no stop command.** A capture's `finally` calls `preview.clear` (`commands.mjs:208`, `runner.gd:1921`), which removes every preview, including clips started by an earlier `animation.play`.

10. **Low: a capture with a tool disables the facing and frame-shown checks** (`commands.mjs:193,197`). `facing_ok: null` counts as ok (`commands.mjs:220`).

What holds up:
- Pixel measurement of the engine's rendered frames.
- 10+ consecutive ticks, a 1:1 sheet, an APNG, and a hashed manifest.
- Phases exact by pixels on the distinct-height strip.
- Grip mirroring on the synthetic tool.
- Atlas and tool sha256 refusal.
- Game files untouched.

## Cleanup

The runner and `animation.mjs` mutations were reverted. The probe file was removed and the worktree deleted. Nothing was committed, pushed or posted.

STEP 16 ACCEPTANCE NOT MET

SHA-256 of the report file: `7f2d04687ac789f4ca21cef132f5aa5e57081dd61343c9b60e4c5e3e07fa897a` (archive `~/Workspace/gamo-studio-artifacts/step16/review/rev16-report.md`).

## Appended: the delta re-check report (unedited)

# Step 16 (#212) delta re-check at `e8f8d7d7` (corrections in `a33f064e`)

The reviewer is the same independent agent that wrote the original report (`8c0c796e`); it did not write the corrections.

## Setup

**Worktree:** `wt/` at `e8f8d7d7`, with `node_modules` symlinked. The worktree has since been removed.

**Environment:**
- `GAMO_STUDIO_HOME=…/step16-delta/home`
- `GAMO_STUDIO_TEST_TMP=…/step16-delta/tmp`

Godot ran only through the gateway's sessions (`tools/dev/godot.sh` private homes). No user save folder was touched.

**Load:** before every suite, `free -m` showed 10.0–10.9 GB available, swap 8191/8191 MB, load 2–4. The per-run records are in `logs/env-suite.txt` and `logs/mutations-env.txt`. No timing-sensitive test failed.

**Logs:** all under `logs/`. The probes are `probe/probe.mjs` and `probe/probe2.mjs`. The mutation harness is `probe/mut.sh`; it restores the backed-up file after each run.

## Suites (my runs)

| Suite | Result |
|---|---|
| `tests/unit/animation16.test.mjs` | 4/4 |
| `tests/integration/animation16.test.mjs` | 6/6 (RENDER-CORN, PHASE-GRIP, REFUSE, CLI, OBSERVE, SEAMS-STOP) |
| `tests/unit/*.test.mjs` (all) | 159/159 |
| `evidence14`, `evidence14r`, `asset15`, `asset15r` (integration; they share the runner's capture, visuals and preview code changed here) | 26/26 |

The designer's full regression (`regress_e6263a12.log`: unit 159/159, integration 193/193) is at `e6263a12`. `e6263a12..e8f8d7d7` changes only four `architecture/*.md` files, so it carries over.

Capture manifests from my integration run:

| Capture | Limit | Residuals | Frames identified |
|---|---|---|---|
| Corn idle, left and right | 1.5 px | 0.5–1.0 | 12/12; `drawn_frame` = `phase` = `shown_by_pixels` at every tick |
| Corn idle→walk (registered) | 1.5 px | — | 16/16 |
| Corn walk | 1.5 px | — | 10/10 |
| Strip, cell rule | — | 32 px | 10/10, fails on residual |

Beacon `observe`:
- Step speed: 40 ticks, ok.
- Origin +3: timing fails.
- Cyan texture: pixels −1 (distance 510).
- 20x natural: ok.

## Findings

| # | Finding | Verdict | My evidence |
|---|---|---|---|
| 1 (high) | The game's own drawing was not under test | **PARTLY** | See 1a–1d below. |
| 2 | Trace recomputed; null counted as a pass | **MET** | See 2 below. |
| 3 | Chest fixture circular | **PARTLY** (stated, not fixed; non-blocking) | ANIMATION.md §6 now says the drift is the annotations'. The "registered: holds" assertion is still zero by algebra: `chest − (anchor + chest − canonical)`. It is now described accurately. |
| 4 | H-001's real failures passed | **PARTLY** | See 4a–4e below. |
| 5 | Exceptions excused any size | **PARTLY** | See 5 below. |
| 6 | Seams untested | **MET** | Disabling `loop_seam` → T-ANIM-SEAMS-STOP **caught** ("looped, 52 → 40 px tall"). Disabling `transition_seam` → **caught**. `next` is exercised. |
| 7 | Annotations relative only | **PARTLY** (stated in §6, not fixed; non-blocking) | No change in behaviour. My earlier probe (all four idle chests +6 texels → ok, "confirmed") still applies by construction (`animation.mjs:89`, template from the first annotated frame). |
| 8 | Limit 2× spec; no stop; a tool disabled the checks | **MET** | See 8 below. |

### 1. The game's own drawing

**1a. What now exists.** `animation.observe` (`commands.mjs:253-315`) traces a game node's engine frame and pixels. It is tested on the reference game's `Beacon`: a 2-frame, 12×12, symmetric `AnimatedSprite2D`. It passes at step speed and at 20x, and fails on a 3-tick origin offset and on a wrong texture.

**1b. Corn is still not under test.** ANIMATION.md §4a states this and defers it to Step 27. My probe A is unchanged: Corn idle with `rule: 'cell'` gives `ok: true`, residual 1/1.5. That is correct for a centred anchor; Corn's real H-001 rule is still not modelled.

**1c. New: `observe` has no mirror semantics.**
- `_visuals` reports no `flip_h` (`runner.gd:1794-1798`).
- Pixels are compared against **unflipped** cells (`commands.mjs:290`).
- The placement formula `p − draw_anchor` is the unmirrored one (`commands.mjs:301`).
- Measured with `observe`'s own comparison (`probe2.mjs`): Corn `idle_0` drawn mirrored, correctly, scores **223.0**, against `MATCH_MAX` 24 (unmirrored: 3.0). A game's correctly mirrored sprite would therefore fail as "a sprite drawn from another texture" (`by_pixels: -1`).
- The direction check of this step cannot be applied to any game's own drawing.
- This is not stated in §4a.

**1d. New: the placement check has no negative control.** Mutation `placementOk` → `true` (`commands.mjs:308`): T-ANIM-OBSERVE **passes** (NOT caught).

### 2. The trace and null frames

- `drawn_frame` is read from the region the sprite holds (`runner.gd:1622-1630`).
- `phases_ok` requires `drawn_frame === phase`, and requires at least half the frames to be identified by pixels (`commands.mjs:240-241`).
- Corn now identifies 12/12, 16/16 and 10/10.
- My lag mutation (the runner draws the previous tick's frame) is now **caught** on Corn idle left ("idle left … phases false"); before the corrections it passed.
- Caveat (informational): the reference renders are drawn by the same runner path. Pixel identification and `facing_by_pixels` prove "live = still", not that the placement is right. The cell-rule capture is identified 10/10 with facing `asked`, and fails only on its 32 px residual. Placement rests on the residual against the JS model and on the silhouette, as before.

### 4. H-001's real failures

**4a. Fixed for anchored clips.** A strip misregistered +20 px in every frame now fails `validate` with `turn` on all four frames (probe F1). Removing the turn check → unit T-ANIM-BAD **caught**.

**4b. Capture still passes the same strip.** Probe F2: ok, residual 0. The turn check lives only in `validate`. That is acceptable only if `validate` is the gate.

**4c. A wrong declared facing still passes.** Probe H: Corn idle declared `facing: right`, `facing_source: "probe: a wrong declaration with a plausible-looking source"`. `define` accepts it, and the capture facing right gives **`ok: true`** (silhouette `same`, references `asked`). This is stated as the owner's to catch. `facing_source` is unchecked free text.

**4d. Corn's declared `turn_jump` 70 makes the check loose for Corn.** Probe G: Corn idle and walk re-anchored at x 88 or 108, which is 20 and 40 texels, or 10 and 20 game px, off the manifest's 128. Both still pass `validate`. Only x ≥ 131 is caught (walk `turn`). The check can only see uniform misregistration in clips whose feet sit on their anchor.

**4e. Studio's mirror control on Corn is unchanged.** See 1b.

### 5. Exception sizes

**Fixed for three checks.** `max` is required by the command schema: an exception without it is refused with E_SCHEMA (probe E3). A 30 px jump with an exception of `max: 2` now fails (E1). Removing the bound → T-ANIM-BAD **caught**.

**Not fixed for the other six.** `add()` passes a size only for `scale`, `turn` and `discontinuity`. For `anchor`, `flicker`, `chest`, `grip`, `chest_drift` and `annotation` the size is `undefined`, and `excused()` then ignores `max` (`animation.mjs:59`; call sites `:71, :77, :78, :83, :87, :94`). Probe E2, through `animation.define`/`validate`: every frame's feet sit 12 texels off the declared ground line, excused by `anchor` exceptions with `max: 0.5` ("a tiny 0.5 px sink"). Result: **`ok: true`**, 4 excused. ANIMATION.md §2's promise ("only up to `max`") is false for six of nine checks.

### 8. Limit, stop and tool

- The limit is `anchor_tolerance·scale·stretch + 0.5` = 1.5 px for Corn (`commands.mjs:236`).
- Mutation runner +2 px → **caught** (idle left 1.75 > 1.5); before the corrections it passed one facing. Runner +1 px still passes; that is Corn's own 1-game-px spec, so this is acceptable.
- `animation.stop` by id, and a capture removing only its own clips, are tested (SEAMS-STOP).
- With the tool, the frame and facing are asserted from the references (PHASE-GRIP).

## New findings in the corrections

| Id | Severity | Finding |
|---|---|---|
| N1 | medium-high | `observe` ignores mirroring (1c). A correctly mirrored game sprite fails on its pixels (223 vs 24), and its placement would be computed unmirrored. This is the direction half of the step, on the game's own drawing. |
| N2 | medium | `observe`'s placement check is never shown to fail (1d). Every gate needs a negative control (Step-00 contract). |
| N3 | medium | `max` is ignored for six checks (5). The correction is claimed in the Resolution table but holds only for `discontinuity`, `scale` and `turn`. |
| N4 | low | `observe` reads a `Sprite2D`'s `frame` (`runner.gd:1798`, the hframes/vframes index). A region-animated `Sprite2D` (how Studio's own preview animates) always reports 0, so `observe`'s timing check cannot follow it. Not stated. |

## Acceptance items, re-assessed

| Item | Verdict |
|---|---|
| A misregistered or mirrored sprite fails | **PARTLY**. Studio-drawn clips are now covered for uniform misregistration (anchored feet). A wrong facing passes (stated). A mirrored **game** sprite cannot be judged (N1). Corn's own placement is not under test (stated, Step 27). |
| A good reference passes limits derived from its spec | **MET**: 1.5 px = 1 game px + 0.5, and a 2 px drift is caught. |
| Tool grip correct | **MET** (synthetic tool, both facings, frame and facing identified with the tool). |
| Exact time phases | **MET**. Strip pixels at every tick; Corn 100 % identified by its region and pixels; `observe` at 20x on Beacon. |
| Corn chest-anchor negative fixture | **PARTLY**: from the annotations, now stated as such. |
| UI/CLI data parity | **PARTLY**, unchanged. CLI = registry is tested for list, inspect and validate only; there is no UI ("Web Editor (Step 23)", ANIMATION.md:131). |

## Did the corrections break anything?

Nothing I ran broke: unit 159/159, Step 16 integration 6/6, and evidence and asset integration 26/26. Every mutation and probe was reverted. `git status` of the worktree was clean except for the `node_modules` symlink before removal.

## What would make it MET

1. **N1:** `observe` traces `flip_h` (and an offset or scale sign) and compares pixels against the mirrored cell when the sprite is flipped. Placement uses the mirrored formula. Add a test with a flipped game sprite, correct (passes) and placed by a wrong rule (fails).
2. **N2:** a negative placement fixture for `observe`, such as an entity reported one cell off, that must fail.
3. **N3:** pass a size for every excusable check, or refuse `max` where no size exists. Add a test in which an `anchor` exception smaller than the offset fails.

Corn's own draw path (Step 27) can stay deferred, since it is stated, if the owner accepts that deferral for #212.

NOT MET

SHA-256 of the report file: `df0937046f5dd1a2cd1e31bf12d1a047eb46a1a522c907c580fb5a077f54d2c2` (archive `~/Workspace/gamo-studio-artifacts/step16/delta/DELTA.md`).

## Appended: the delta re-check 2 report (unedited)

# Step 16 (#212) delta re-check 2 at local `d84daacf` (Step 16 changes in `87bc8493` and `005ce652`)

The reviewer is the same independent agent as for the review and delta 1. It did not write the corrections.

## Setup

**Worktree:** `wt/` at `d84daacf`, with `node_modules` symlinked. The worktree has since been removed.

**Environment:**
- `GAMO_STUDIO_HOME=…/step16-delta2/home`
- `GAMO_STUDIO_TEST_TMP=…/step16-delta2/tmp`

Godot ran only through the gateway's sessions (`tools/dev/godot.sh` private homes).

**Data files:** T-ANIM-OBSERVE-MIRROR changes the reference's content (`landmark.asset`, `landmark.anchor`) through `content.apply` and reverts it in `finally`. `git status` in the worktree was clean (only the `node_modules` symlink) after every run.

**Load:** before every suite, `free -m` showed 9.9–11.1 GB available, swap 8191/8191 MB, load 3.7–4.3 (`logs/env.txt`).

## Suites (my runs)

| Suite | Result |
|---|---|
| `tests/unit/animation16.test.mjs` | 6/6 (adds T-ANIM-EXCEPTION-SIZES, T-ANIM-REGION-FRAME) |
| `tests/integration/animation16.test.mjs` | 7/7 (adds T-ANIM-OBSERVE-MIRROR) |
| `tests/unit/*.test.mjs` | 175/175 |
| `tests/integration/*.test.mjs` (all) | 206/210. The 4 failures are T-SNAP-ROLLBACK, -WHOLE, -RACE and -BOUNDS, all E_PERMISSION and none in Step 16 (see below). All 7 T-ANIM and all T-ADP tests pass. |

T-ANIM-OBSERVE-MIRROR manifests (the reference's flag, anchor (2, 12)):

| Case | ok | Timing | Pixels | Placement | Mirrored frames | Residual |
|---|---|---|---|---|---|---|
| plain | ✓ | ✓ | ✓ | ✓ | 0/20 | 0 |
| mirrored about the anchor | ✓ | ✓ | ✓ | ✓ | 20/20 | 0 |
| flipped in the cell | ✗ | ✓ | ✓ | ✗ | — | **8 px** at every frame |

The pixel distance was 0 in all three cases.

## Delta-1 findings

| # | Verdict | Evidence |
|---|---|---|
| N1 `observe` ignores mirroring | **MET** (engine sprites) | See N1 below. |
| N2 placement never shown to fail | **MET** | My mutation (placement check replaced with `true`, `commands.mjs`) → T-ANIM-OBSERVE-MIRROR **caught**: "flipped inside its cell: the pixels and timing are right, the place is not". Before this delta the same mutation passed. |
| N3 `max` ignored for six checks | **MET** | My probe through `animation.define`/`validate`, feet 12 texels off the ground line in every frame: `anchor` exceptions with `max 0.5` give **`ok: false`** (anchor problem on all 4 frames, 0 excused). With `max 13`: `ok: true`, 4 excused. Every `add()` now passes a size. `excusedBy` (`animation.mjs:87`) fails closed for an unsized check under a `max`. Low remainder: L3. |
| N4 region-animated sprite reads frame 0 | **MET (function level)** | `drawnFrameOf` matches `region_rect` to the clip's rects (unit T-ANIM-REGION-FRAME). The runner side is not exercised end to end: L1. |

### N1 in detail

- The runner reports `flip_h` and `mirrored` (`runner.gd:1826`). `observe` matches a mirrored sprite against `mirrorImage` of every cell (`commands.mjs:280,293`) and places it at `place − (width − anchor x)` (`commands.mjs:306`).
- On paper, this placement equals Corn's `Atlas.dst(flip=true)`: left edge `at.x + (anchor.x − width)·scale`. With the chest registration it also equals `at + chest_offset` mirrored. When Corn's adapter reports its draws (Step 27), the model will match Corn's code.
- **My mirrored Corn frame**, drawn at 0.5 over a flat backdrop, measured with `observe`'s own `sadScaled` (taken verbatim from `commands.mjs`) and `MATCH_MAX` 24:

  | Frame | Against its own mirrored cell | Nearest other mirrored frame | Against the unmirrored cell (old path) |
  |---|---|---|---|
  | `idle_0` | **2.5** | 33.7 | 223.0 |
  | `walk_a_2` | **2.5** | 95.0 | 234.0 |

  A correctly mirrored game frame is now identified uniquely.

### Finding 4's remainder

Stated in REVIEW_STEP16.md and ANIMATION.md §4a:
- The declared facing.
- Corn's declared turn blend of 70 texels.
- Corn's own draw path, which is Step 27's.

These are not re-measured. My delta-1 probes H and G still apply as written, as stated limits.

## Mutations at `d84daacf`

The harness is `probe/mut.sh`, which restores the files after each run.

| Mutation | Result |
|---|---|
| `observe` placement forced to pass | **caught** (T-ANIM-OBSERVE-MIRROR) |
| Runner does not report `region_rect` (`runner.gd:1830` → `pass`) | **passes** all Step 16 unit and integration tests (L1) |
| Runner's `mirrored` ignores a negative x scale (`= fh`) | **passes** T-ANIM-OBSERVE and -MIRROR (L2) |

The designer's removal runs (`step16/delta/mutations_delta.txt`): 7/7 caught after the fail-closed rerun.

## Remaining items (all low, non-blocking)

**L1. N4's runner side has no end-to-end test.** No integration test observes a region-animated sprite, so dropping `region_rect` from the runner breaks nothing.

**L2. Untested negative-scale mirror path.** The "negative x axis" half of the `mirrored` rule is untested (only `flip_h` is). A game that turns its sprite with `scale.x = -1` relies on an unexercised line.

**L3. The `max` unit is wrong for `flicker`.** The exception schema declares `max` in texels (`commands.mjs:33`), but the flicker size is a share of pixels. In my probe, a flicker exception "max 0.5" excused 2.3 % changes, and would excuse up to 50 %. The unit should be per check (texels, ratio).

**L4. UI/CLI parity is unchanged.** CLI = registry is tested for list, inspect and validate only, of now eight commands. There is no UI yet (ANIMATION.md: "Web Editor (Step 23)"). The owner should accept the deferral, or the CLI test should cover define, play, stop, capture and observe.

**L5. Cosmetic.** The JSDoc "Is a point inside the body" (`animation.mjs:33`) now sits above `distanceToBody`, not above `onBody` (`:61`).

**Owner-acceptance items, stated:**
- Corn's own draw path is deferred to Step 27.
- A facing is a declaration, recorded with its source.
- Corn's 70-texel turn tolerance.

## Did anything else regress?

**Nothing in Step 16 regressed.**
- Unit 175/175.
- All Step 16 integration tests pass, including in the full run.
- The adapter conformance tests (T-ADP-*) pass. They had failed at `87bc8493` until `005ce652` declared the new seams.
- My Step 16 mutations and probes were all reverted, and `git status` was clean.

**The tree at `d84daacf` does have a regression outside Step 16: four snapshot tests fail.**
- The tests are T-SNAP-ROLLBACK, -WHOLE, -RACE and -BOUNDS (`tests/integration/snapshot12.test.mjs:114, 261, 278, 359`).
- They fail every time with `E_PERMISSION`: "checkpoint … was made with fixture help (fixture-session): putting it into a session needs the fixture permission".
- The full run was at load 3.1 with 10.5 GB available. I reran the file alone at load 1.0 with 12.2 GB available (`logs/snapshot12-rerun.log`): the same 4 of 23 fail, so this is not timing.
- **Cause:** the refusal at `src/features/snapshot/commands.mjs:24` was added by `4b78f479` (Step 18 corrections / Step 13 delta-4). These four tests save a checkpoint in a fixture session and load it without the fixture ceiling.
- The designer's own `regress_4b78f479.log` shows the same failures. Their `rerun_regress4b78_fails.log` shows the four passing at a later commit, `9042c54d`, which I did not check.
- This belongs to Steps 12, 13 and 18, not to #212.

## Verdict

Every blocking item from delta 1 (N1, N2, N3) is fixed and verified by my own runs and mutations. What remains is L1–L5 and the stated owner-acceptance items.

MET AFTER LISTED NON-BLOCKING CORRECTIONS

SHA-256 of the report file: `a0ce17b9ac7670ab8518631ee5327e4bb957136d750da80ed47412966f9d5bff` (archive `/home/merti/Workspace/gamo-studio-artifacts/step16/delta2/DELTA2.md`).
