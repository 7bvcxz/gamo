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
