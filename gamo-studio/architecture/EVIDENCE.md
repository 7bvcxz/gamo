# GAMO Studio — Capture and evidence: screenshots, frames, video, audio, traces (normative, Step 14)

What a picture, a frame set, a video or a recording is evidence of, how it is taken, what it says
about itself, and what it is not. Commands are in `COMMANDS.md`; presentation in `PRESENTATION.md`;
replays in `REPLAY.md`. Runs and numbers: `~/Workspace/gamo-studio-artifacts/step14/`.

## 1. Pictures are read inside the engine, after the frame is drawn

Every picture is the viewport's texture read in `RenderingServer.frame_post_draw` — the frame the
engine just drew, at its resolution — never a screen grab, never composed or interpolated. A native
window's texture is not affected by other windows covering it; the Web canvas is the same texture,
sent to the gateway as bytes. **A headless session draws nothing**: every visual capture refuses with
that reason (`E_UNSUPPORTED`) and writes nothing; audio can still be recorded there (§5).

| Command | Gives |
|---|---|
| `capture.screenshot` | the next drawn frame as a PNG, with its metadata (below); optional `redact` boxes |
| `capture.frames` | N consecutive drawn frames (≤ 600 per request) and a `manifest.json`; `with_state` pairs each frame with the canonical state hash and the last event of its tick, and the events over the set, the first frame's tick with them. `capture.ticks` looks at the tick before its first, so every tick has its own. `capture.frames` begins on a tick that has run: what the game stamped with the tick before it (a command, a finger on the HUD, a sound played late, the reference's coins) is not among its first tick's |
| `capture.contact_sheet` | a frame set laid out 1:1 in one lossless PNG grid; the cells listed with their frames and ticks |
| `capture.video` | a frame set encoded by an encoder on this machine (ffv1 or APNG lossless; VP9 or H.264 lossy, said so); the frame set is kept beside it |
| `capture.audio.start` / `.stop` | the game's mix as a WAV (native) |
| `capture.ticks` | every tick of a range drawn from a stored replay, one frame per tick in step mode |
| `capture.capabilities` | what each runtime can give on this machine, the encoder and the budget |
| `capture.fault` | test-only (fixture sessions): make the next capture miss or fail to read given frames |

## 2. What a picture is of

Each frame (and screenshot) carries: the run, session, game, build identity, scenario label (the set's
`captured_at` is when its manifest was written, not a per-frame wall time: a frame's identity is its tick
and frame id); the engine frame id, the source frame (the first drawn frame that showed its tick), the tick and
the game clock; whether it is the first captured picture of its tick (the evidence of that tick); the
**transforms**: `canvas_transform` (the 2D camera), `stretch_transform` (canvas to window pixels: the
input transform a click goes through), `world_to_image` and `ui_to_image`; the viewport, content and
window sizes; the **device pixel ratio** (on the Web, the page's `devicePixelRatio`); the window's state
(minimised, focused); the **visuals on screen**: every textured sprite, animated sprite and playing
animation of the scene (≤ 64) with its node, source texture (resource path, atlas region), animation and
frame, its rectangle in the image, whether it is on screen, and **what is drawn over it**
(`covered_by`: a sprite under the DASH button is not visible evidence of itself). Covering is decided by
draw order: canvas layer, absolute z, then tree order. Only a painting Control, a `Polygon2D` or a sprite
drawn **after** the sprite, whose box overlaps it, counts. A backdrop below covers nothing. This is a box
test, not a pixel test (Step 14 review M2). The presentation
verdict (PRESENTATION §1); the SHA-256 of the file. Paths in manifests are relative to the run.

## 3. What a set says about itself — never filled in

- **Gaps**: drawn frames the capture did not read (frame ids not consecutive) are listed with their
  size; nothing is put in their place.
- **Failed reads**: a frame whose texture gave no image is listed as failed, with no file; it is never
  replaced by its neighbour.
- **Repeated pictures**: a picture byte-identical to the previous one is reported with the ticks between
  them (a still scene repeats legitimately).
- **Ticks versus frames**: a capture draws every iteration by default, so its frames show consecutive
  ticks (and slow a fast run down while it captures). `natural: true` keeps the session's draw rate
  (`time.set --draw-hz`): the frames the screen showed — at 20x with 60 Hz drawing, about 20 ticks
  apart. Each frame says `ticks_since_previous`; the set says `elapsed_ticks`, `drawn_frames`,
  `ticks_without_frame` and the ticks per frame. The phases between are not in the pictures —
  `capture.ticks` draws them one tick at a time from a replay (in step mode, each tick's state checked
  against the recording; T-EVD-SPEED).
- `complete` is true only with no gap and no failure; a video is refused for an incomplete set (it would
  hide the hole).

The gap and failure reports are tested by planting both (`capture.fault`, T-EVD-GAPS) with the same
capture complete as the control.

## 4. Video

Encoded by `ffmpeg` when one is found (`GAMO_STUDIO_FFMPEG` or the PATH; `capture.capabilities` names its
version and codecs), never downloaded or installed by Studio. ffv1 and APNG are lossless (T-EVD-VIDEO:
every decoded frame's checksum equals its PNG's); VP9 and H.264 are labelled lossy. The playback rate is
the caller's: video time is not game time unless one tick is drawn per frame at the tick rate (the
sidecar lists each frame's tick). A video carries no sound. Without an encoder the command says why and
the frame set remains the evidence. Bounded: 600 frames per video, 512 MiB.

## 5. Audio

Native sessions: an `AudioEffectRecord` added last on the master bus records the game's mix **before the
master fader** — Studio silences a game with that fader outside real time (PRESENTATION §4), so the
recording holds what the game played even when the player would not have heard it; the answer says so
(`studio_silenced`). It is wall-time audio: the mixer runs on the audio clock, not on ticks; at speeds
other than 1x sounds overlap or stretch as they played. Headless sessions mix too (the dummy driver
runs). In step mode the scene tree is paused between ticks and the game's players pause with it, so
a step-mode recording holds only what plays while ticks run; recordings are meant for a running clock
(T-EVD-AUDIO: silent before any sound, the dash at 1x, the mix at 10x while silenced). Bounded by
`max_seconds` (≤ 600). **Web: not supported** — Godot plays Web sounds as browser
samples that bypass bus effects; the command says so.

## 6. Disk, retention, redaction

- **Budget**: a run holds at most 2 GiB of evidence (frames, screenshots, video, audio, sheets;
  `GAMO_STUDIO_EVIDENCE_MAX_BYTES` sets it), and the Studio home at most 20 GiB over all runs
  (`GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES`). Past either, every capture (`capture.frame` too) is refused with
  the numbers. Inside a capture the bound is hard: the runner stops a frame set at the budget left (pictures
  and their manifest lines) and the set says `stopped` and `complete: false` (Step 14 review M4).
  - A video, a contact sheet or an audio recording is not bounded while it is made: it is encoded or
    written whole. It is measured when written. One that would end the run over its budget is removed,
    and the command is refused saying so; a video's frame set and manifest are kept (delta N3,
    T-EVD-R-BUDGET-AFTER). So at rest a run never holds more than its budget, to within one frame: a frame set
    stops at the frame that reaches it (delta-2 R3).
- **Bounded waits**: a natural capture that cannot be drawn in 95 s at the session's draw rate is refused
  before it starts. A wait that still runs out cancels the capture in the runner, by the capture's own
  token: a late cancel never stops a capture another client started in between (delta N4).
  - When the runner confirms the cancel, the files it wrote are removed (review M3).
  - When it does not answer, nothing is removed, because it may still be writing. The error names the
    unfinished set, which has no manifest and is not evidence. The set is recorded, and the session's next
    capture that the runner accepts removes it: the runner refuses a second capture while one runs, so
    accepting one proves the old one ended (delta-2 R1).
- **No set without its manifest**: a capture that fails after the runner wrote frames, for a failed events
  read or any other error, removes the whole set and says how many files it removed (delta N2).
- A frame list too large for one wire line is written beside the frames and read from there, then removed.
  The manifest says which way it came (`transport: line | file`; review L5; T-EVD-R-RUNNER drives the file
  path through a test hook).
- A frame's `visuals` stop at their bounds and say so: 64 items, and a walk of 2048 nodes. A larger scene
  gives `{kind: truncated, walk_cut: true, nodes_walked: 2048}`; what was not reached is neither listed nor
  checked for cover (delta L9).
- **Retention**: runs are deleted by age, count or size budget with `run.clean`; evidence lives in its
  run and goes with it.
- **Redaction**: `capture.screenshot --redact` blacks the boxes out **in the engine**, before the picture
  is written. No unredacted file, and no hash of the unredacted pixels, exists anywhere (review L2).
  Manifests carry run-relative paths, no machine path or user name (T-EVD-CLI-WEB).
- **Retrieval**: `artifact.get` checks a file against the caller's hash, or, without one, against the hash
  its capture recorded in the manifest beside it (`verified_by`: review L1). A contact sheet of an
  incomplete set says so (`complete`, `gaps`, `failed`: review M5). `capture.ticks` calls a drawn tick a
  match only when the recording has a hash for it (`compared_ticks`; `null` when none: review M1).

## 7. Independent checks

The tests check pictures with an independent decoder (ffmpeg), not Studio's PNG code: the reference's
landmark (a 12×12 magenta sprite from `res://assets/beacon.png`, placed from the tick by the game's own
rule) is found in the pixels within 1.5 px of where that rule and the frame's transform put it, in a
640×360 game drawn in a 960×540 window, and moves 3 canvas pixels a tick (T-EVD-LANDMARK). The CLI captures
the native window and the Web canvas and fetches them verified by hash (T-EVD-CLI-WEB).
