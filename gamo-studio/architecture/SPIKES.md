# GAMO Studio — Risk spikes (Steps 01–02)

Throwaway experiments that test the riskiest assumptions of `ARCHITECTURE.md` before anything is
built. Scripts and outputs are kept outside the repository with SHA-256 lists:
`~/Workspace/gamo-studio-artifacts/step01/spike01/` and `…/step02/`. Every spike ran on this host
(Ryzen 7 H 255, Godot 4.7 `5b4e0cb0f`, llvmpipe software GL, headless Chromium 156) on the
detached baseline checkout at `427335f8`; no game file was modified (the Web spike modified a
disposable copy only).

## S1 — External runner (Step 01; outputs re-run and saved 2026-12-14 after review)

Outputs: `step01/spike01/S1a_runner_output.txt`, `S1a_server_output.txt`,
`S1bcd_headless_output.txt`, `S1bcd_rendered_output.txt`.

- S1a: a runner script outside the project is the main loop of unmodified Corn; a helper script
  loads by absolute path; `StreamPeerTCP` connects to a Node server and gets a reply.
- S1b: the game's autoload (`Audio`) and main scene (`Main`) come up under the runner.
- S1c: `main.set_process(false)` then 600 × `sim.step()`: ticks 5 → 605 in 10.3 ms headless,
  12 → 612 in 10.7 ms rendered. **This bypasses Corn's frame-loop rules** (review R-1): it is
  evidence that the engine can be stepped from outside, not of a correct adapter.
- S1d: three PNGs after `frame_post_draw` under Xvfb + llvmpipe. The runner had re-enabled Corn's
  own loop before these frames, so they show capture working, not Studio-driven presentation
  (that is S2b).

## S1f — The game replaces its scene (Step 02, review R-3)

Momonium under a runner that disables the game's driver at frame 10 and lets the game call
`reload_current_scene()` at frame 20. Output: `step02/reload/S1f_output.txt`.

| Runner | After the reload | 20 frames later |
|---|---|---|
| no re-attach | a new `Main` node with `processing=true` | game clock 222 → 361 ms: **the game's own driver runs outside Studio** |
| re-attach on `SceneTree.scene_changed` | same signal fired; driver disabled again | clock stays at 0 |

`SceneTree.scene_changed` exists in Godot 4.7 (checked). The runner must re-attach on it.

## S2a — Web QA build from a shadow project (answers Q1)

Procedure: copy the game without its export-excluded folders (Corn: 7.4 MB, 0.12 s), add
`res://studio/runner.gd` (`class_name StudioRunner extends SceneTree`), make it the main loop,
export the game's own `Web` preset into a temp folder, serve it on a private loopback port, drive
it from Playwright through a `JavaScriptBridge` callback.

| Variant | Result |
|---|---|
| `override.cfg` with `run/main_loop_type="StudioRunner"` | **Does not work for exports.** Native runs from the folder honour it; the exported pack does not contain `override.cfg` and the Web build started with the default main loop (runner never reported ready within 60 s) |
| `run/main_loop_type="StudioRunner"` written into the **shadow copy's** `project.godot` | **Works** as a mechanism: runner ready 1.2 s after navigation; commands round-trip through `page.evaluate` in 35–54 ms; 600 ticks stepped in 17.6 ms inside wasm; an unknown command returned `E_UNKNOWN_COMMAND`; screenshot shows the game. **Correction (re-review N-5):** with `run/main_loop_type` set, the engine itself adds `run/main_scene` before `_initialize`, and this spike's runner instanced a second Corn (`step02/web/runner.gd:10-12`). So two Corn instances ran (both installing their Web hooks and autosaving); `take_clock` stopped only the runner's instance, and the timings above were taken with two instances running. Measured natively on the same start-up path (`review02b/probes/webpath_out.txt`); on the Web inferred. The contract now says the Web runner adopts `current_scene` (CLOCK_CONTRACT §2) |

Decision input: ADR-0002's Web path is confirmed with the second variant. The release build and
the game folder are untouched; the shadow is disposable. Callbacks created with
`JavaScriptBridge.create_callback` cannot return a value to JavaScript, so replies are written to
a page property and read back in the same `evaluate` (synchronous on the no-threads build).

Lesson for the launcher: the session's `XDG_*` redirect must not be inherited by the Node/
Playwright process — Playwright resolves its browser cache through `XDG_CACHE_HOME` and failed to
launch when it was set (seen in this spike).

Shadow copy cost (copy of export-included files + import cache):

| Game | Export exclude filter | Shadow size | Copy time |
|---|---|---|---|
| quadrillion-corn | tests, tools, evidence, design, art_src, perf, 2 docs | 7.4 MB | 0.12 s |
| popcorn-glory | tests, tools, design, evidence | 3.1 MB | 0.12 s |
| windup | tests, tools, design, evidence | 0.7 MB | 0.10 s |
| momonium | tests, tools, design, web | 52 MB | 0.26 s |
| motorio | docs, tests, tools, test-results | 174 MB (160 MB is the import cache) | 0.44 s |

Answers Q6: negligible; no caching needed for correctness, only to skip a re-export.

## S2b — Exact-mode scheduler under a slow renderer (answers Q3)

Corn, rendered under Xvfb + llvmpipe at 960×540, the runner drives `Sim` with the ADR-0005
scheduler: `due = floor(wall_elapsed × 30 Hz × speed) − executed`; per frame it steps until
`due` is met or an 8 ms slice is used; the rest is debt. Presentation (`view.update`) once per
frame. 10 s of wall time per row; load average ≈ 6.5 on the host during the runs.

| Requested | Per-tick extra cost | Ticks executed | Target | Effective speed | Final debt | Frames | Dropped |
|---|---|---|---|---|---|---|---|
| 1x | 0 | 300 | 300 | 1.00x | 0 | 2,277 | 0 |
| 10x | 0 | 3,000 | 3,000 | 10.00x | 0 | 2,179 | 0 |
| 20x | 0 | 6,000 | 6,000 | 20.00x | 0 | 2,126 | 0 |
| 20x | 2 ms (forced overload) | 2,893 | 6,003 | **9.64x** | **3,110** | 729 | 0 |

Reading it: in the early-game state the scheduler meets 20x exactly with ~210 rendered frames per
second; under forced overload it does **not** drop ticks — it reports a lower effective speed and
a growing debt, which is what "no silent loss" requires. Not measured here: late-game Corn (more
robots and areas), and other games.

Re-run after review with output kept and 10 Studio-driven frames captured at 20x
(`step02/sched/S2b_output.txt`, `frames_20x/`): same pattern (1x/10x/20x exact; overload 9.79x,
debt 3,066, 0 dropped); frames 612–621 consecutive, ticks 1,806 → 2,533 (about 80 ticks per drawn
frame while PNGs were being written).

**Correction (Step 02 challenge, C-7).** An earlier version of this paragraph said these frames
demonstrate review R-1 because Corn's HUD reads "0/100" after 2,533 bypassed ticks. That does not
reproduce: in the challenger's re-run the HUD showed the true game value (2), so the "0/100" in our
frames cannot be attributed to the bypass from these frames (it varied with start-up timing — how
many ticks ran before the takeover; see C-3). The evidence for R-1 is the code (`Main.gd:123-170` runs input gating and event dispatch in
the frame loop) and the challenger's loop-equivalence experiment (`review02_runs/loopeq/`), which
diverged at tick 90 when the scenario opened the panel. The challenger also measured that Corn's
own driver ran 10–11 ticks (dropping 5) before this runner took the clock at frame 5
(`review02_runs/S2b_takeover_start.txt`) — the attach-point defect fixed in CLOCK_CONTRACT §2.

## S2c — Godot physics determinism at a fixed step (answers Q5)

A disposable project (`physics_ticks_per_second = 60`, jitter fix off): 30 rigid circles falling
on a floor, a 3 px rigid bullet at 3,000 px/s with `CCD_MODE_CAST_SHAPE` against a 4 px wall, and
a `CharacterBody2D` using `move_and_slide`. SHA-256 of all body states at physics ticks 60, 300
and 600.

| Run | Frames per physics tick | Wall time for 600 ticks | Digest at ticks 60 / 300 / 600 |
|---|---|---|---|
| `--fixed-fps 60`, run 1 | 1 | 0.27 s | `8f26bb0a…` / `435a59ba…` / `4dfc790b…` |
| `--fixed-fps 60`, run 2 | 1 | 0.27 s | identical |
| `--fixed-fps 60` + 30 ms stall every 7th tick | 1 | 2.87 s | identical |
| realtime (engine paced) | ≈ 2.4 | 10.2 s | identical |
| realtime + 30 ms stall every 7th tick | ≈ 2.1 | 10.2 s | identical |

Findings:
1. **Godot 2D physics stepped at a fixed `dt` is deterministic on this platform and independent of
   frame pacing** (same digests across five runs with different frame/tick ratios and stalls).
   Cross-platform (wasm) not measured.
2. **`--fixed-fps N` is an engine-supported exact accelerator**: every frame is exactly `1/N` s of
   game time for `_process` *and* `_physics_process`, decoupled from the wall clock; headless it
   ran 600 physics ticks in 0.27 s (≈ 37x). It does **not** change `Time.get_ticks_*` (wall), so
   games that read the wall clock for game time (Corn's accumulator, Gunslinger) still need an
   adapter. For `_process(delta)`-driven games (Motorio, Windup, Bubble, Snowball, Momonium's
   frame driver) it is a candidate exact mode that needs no adapter stepping — to be verified per
   game at adoption against the eligibility lint of CLOCK_CONTRACT §6. Popcorn is not a candidate
   (it sets its own process mode, `popcorn-glory/app/main.gd:48`, and reads the wall clock,
   `:362-366`).
3. The fast bullet passed the 4 px wall in every run, including realtime 1x. **Correction (C-7):**
   the first version attributed this to the step alone. The challenger's control
   (`review02_runs/S2c_ccd_control.txt`) shows the cause is the CCD mode the spike chose:
   `CCD_MODE_CAST_SHAPE` (2) does not stop a 3 px bullet at 3,000 px/s against a 4 px wall,
   `CCD_MODE_CAST_RAY` (1) does, and at 200 and 1,000 px/s no mode tunnels. What stands: at a fixed
   step the outcome is identical across frame pacing, so exact acceleration neither creates nor
   removes tunnelling; which CCD mode a game needs is a game decision, verified on the reference
   (ADR-0006 conditions).

## Archive and independent reproduction (C-7)

Every spike can now be re-run from the archive: S2c's project is complete (`step02/physics/`:
`project.godot`, `main.tscn`, `main.gd`, `README.md` with commands, `S2c_output.txt`); S1 and S2b
outputs are saved; S2a's export and run logs are in the challenger's reproduction
(`step02/review02_runs/S2a_*`, `s2a_*`). The Step 02 challenger, a separate context, re-ran S2c, S2b,
S1f and S2a — using the archived scripts where they were complete and its own reconstructions where
they were not (S2c's scene was missing then) — and reproduced every number (S2c digests identical; S2b
1x/10x/20x exact, overload 9.78x / 3,068 debt vs 9.79x / 3,066; S1f as published; S2a ready
1.19 s, 34–55 ms round trips, 600 ticks in 17.9 ms). Its raw outputs and probe scripts are kept in
`step02/review02_runs/` with their own `SHA256SUMS` (verified after copying). The two qualitative
claims corrected above did not reproduce. The re-reviewer later re-ran S2c from `step02/physics/`
alone and got identical digests. Each spike folder now has a `README.md` with its exact commands
(S1: `step01/spike01/`; S1f: `step02/reload/`; S2b: `step02/sched/`; S2a: `step02/web/`; S2c and the
CCD control: `step02/physics/`).

## Consequences for the design (input to the Step 02 freeze)

- ADR-0002 Web path: confirmed via the shadow `project.godot`; `override.cfg` rejected for exports.
- ADR-0005: add **`--fixed-fps` exact mode** as a second, engine-level way to make "more quanta
  per frame" for `delta`-driven games, alongside adapter stepping; rendered frames at high speed
  are then decimated with `RenderingServer.render_loop_enabled` (not yet spiked).
- ADR-0006 physics: `exact` on the same platform at a fixed step, measured on the spike; to be
  re-measured on the reference project (Step 07) and on wasm (Step 19).
- Launcher: never pass the game's `XDG_*` to Node/Playwright.
