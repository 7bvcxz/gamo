# ADR-0007 — Evidence

**Decision.**
- Frames are read from the viewport texture after `RenderingServer.frame_post_draw`, tagged with
  `Engine.get_frames_drawn()`, the game tick, run ID, build hash, viewport size and camera
  transform; written as lossless PNG into the session's run directory; hashed. Web frames come
  from the page (CDP screenshot of the canvas) tagged with the frame counter the SDK exposes.
- A requested sequence of N consecutive frames fails if any frame ID is missing or duplicated;
  headless sessions answer `E_UNSUPPORTED` for pixels.
- Artifacts are content-addressed (SHA-256) in `$GAMO_STUDIO_HOME/runs/<run-id>/artifacts/`
  outside the repository, with a manifest; retention by policy and size budget. Only small,
  reviewed evidence is committed.
- Video is optional (ffmpeg present; H.264 decode only in some Chromium builds — history) and
  always labelled as derived from frames.

**Status.** proposed.
