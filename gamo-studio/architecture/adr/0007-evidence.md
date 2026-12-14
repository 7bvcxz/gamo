# ADR-0007 — Evidence

**Context.** Visual defects in this repository were found by eyes, late, because evidence was taken
at moments unrelated to the claim: a screenshot of a later frame, stills that miss sub-second
motion, thumbnails too small to judge (history H-007…H-012, LESSONS L-01, L-17).

**Options.**
| Option | For | Against |
|---|---|---|
| A. Page/window screenshots by the test driver (status quo in most suites) | simple | the captured frame is the next presented one, not the queried one (H-007); no frame or tick ID |
| B. **In-engine capture after `RenderingServer.frame_post_draw`**, tagged with `Engine.get_frames_drawn()` and the tick (Corn's `visual_lib.mjs` already does this in the render task) | the exact drawn frame; consecutive IDs checkable | costs a GPU→CPU read per frame (S2b: saving PNGs slowed frames enough to sample every ~80th tick at 20x) |
| C. Video recording | shows motion to a human | lossy, no IDs, codec availability varies by Chromium build (history) |

**Decision.** B for all evidence; C only as a derived, labelled convenience. Frames are written
lossless (PNG), hashed, and stored content-addressed in `$GAMO_STUDIO_HOME/runs/<run-id>/artifacts/`
with a manifest; Web frames come back as base64 chunks (ADR-0003). A request for N consecutive
frames fails on any missing or duplicated frame ID; headless sessions answer `E_UNSUPPORTED` for
pixels. Only small reviewed evidence is committed.

**Consequences.** Capture slows rendering; sequences for motion evidence are taken at 1x or in
step mode, where every tick is drawn. Retention needs a size budget (Step 14).

**Reversibility.** High (storage layout and capture call are internal).

**Status.** accepted with conditions (Step 02 freeze, 2026-12-14; conditions in DECISIONS.md).
