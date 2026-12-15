# GAMO Studio — Animation Studio: direction, anchors, grip and frame QA (normative, Step 16)

What Studio knows about a game's animated sprites, and how it checks them. It measures the pixels and the
engine's rendered picture, never the placement code: a pivot verified by the function that produced it
verifies nothing (H-002), and a mirror checked only in state is the H-001 class. Commands are in
`COMMANDS.md`. Runs are under `~/Workspace/gamo-studio-artifacts/step16/`.

## 1. A clip

`animation.define` writes `<studio home>/animations/<project>/<clip>.json`. Studio never writes a game.

| Field | Meaning |
|---|---|
| `kind` | `idle`, `walk`, `action` or `transition` (a one-shot into `next`). Loops by default, except a transition or an action. |
| `facing`, `facing_source` | Which way the art faces, declared and **never assumed** (Corn's art faces left; H-001 shipped with docs that assumed right), with where that is known from (required: the game code that flips the sprite, the art brief). Pixels cannot tell which way a body faces, so a wrong declaration is the owner's to catch, and the source makes it checkable. The other direction is drawn as the **mirror proxy** of this one, about the draw anchor (§3). |
| `frames[]` | Each frame has its atlas rect (or a sprite of a manifest such as Corn's `manifest.json`) and a `duration_ticks` (game ticks: 60 a second). Phases come from ticks, not wall time, so 10x and 20x show the same frames at the same ticks. |
| `anchor` | **Ground anchor**: the feet line (y) and the cell's placement x. |
| `draw_anchor` | The point placed on the world position. It is the ground anchor, or the ground anchor shifted by a **visual registration**. `register: {landmark: 'chest'}` is Corn's rule (`Atlas.chest_offset`): the sprite moves by (canonical − chest), so the chest pocket holds across frames while the physical root stays the feet. |
| `chest`, `grip` | Per-frame annotations: a visual landmark, and the **attachment point** where the hand holds a tool. |
| `tool` | An image with its own grip point, drawn with its grip on the frame's grip, mirrored with the body. |
| `spec` | The residual limits (§2) and the declared exceptions. |

The atlas and the tool are recorded with their SHA-256. A changed file is refused (`E_CHECK_FAILED`) until
the clip is defined again.

## 2. Checks from the pixels (`animation.validate`)

| Check | Measures | Fails when |
|---|---|---|
| `anchor` | The feet: the centre of the lowest 6 % band of the visible body. | They are off the ground line by more than `anchor_tolerance` (y; x too with `anchor_axes: 'xy'`). |
| `scale` | Body height. | It differs from the clip's median by more than `height_tolerance` (coherent body scale). |
| `discontinuity` | The alpha centroid against the draw anchor, frame to frame. | It moves more than `bob`, the **declared** motion: a walk bounces and an idle breathes, and both must be declared. A misregistered or mirrored frame jumps. |
| `loop_seam` / `transition_seam` | The same motion, from the last frame to the first, or into `next`'s first frame. | It moves more than `bob`. |
| `turn` | Twice the feet's distance from the draw anchor: how far the feet jump when the frame is drawn the other way. This is the H-001 symptom, a body standing off its root. | It is more than `turn_jump` (default: twice the anchor tolerance). A larger `turn_jump` needs `turn_reason`; Corn declares 70 texels because it blends a turn over 0.25 s. A strip misregistered in **every** frame has no jump between frames, but it is caught here. |
| `flicker` | The share of pixels that change between consecutive frames. | A still clip changes by more than `flicker`. |
| `chest`, `grip` | The annotation. | It is not on the body. |
| `chest_drift` | The chest against the draw anchor (where it lands on screen), frame to frame. | It moves more than `chest_drift`. |
| `annotation` | The chest **found in the pixels**: the first annotated frame's patch, matched by normalised cross-correlation with a sub-pixel peak. | A confident match (score ≥ 0.8) is more than `annotation_uncertainty` + 1 px from the annotation. Weaker matches are reported with `confirmed: null`, never as passes. |

An intentional pose or an occlusion is excused only by an **exception** `{frame, check, reason, max}`,
and only up to `max`: a 2 px lean does not excuse a 30 px jump. `max` is in its check's unit: texels, except
`flicker`, a share of the pixels (0–1), so a flicker `max` above 1 is refused (delta-2 L3). Every check has a size for `max` to bound:
the anchor offset, the height difference, the turn, the motion, the flicker share, the chest drift, the
annotation distance, and for a chest or grip off the body its distance to the body. An exception with a
`max` never excuses a check that has no size (fail closed; delta N3: six checks had none, so their `max` was
ignored). The reason appears in every report, under
`excused`. Nothing is excused silently.

Corn, read-only (T-ANIM-CORN): idle and walk pass at Corn's own limits. Those are feet within 2 texels
(1 game px), height ±6 %, chest annotations ±2 texels (`design/ART_PIPELINE.md`), a declared breath of 2
texels and a declared bounce of 5. The same walk with an idle's breath is caught.

**The chest-anchor issue, reproduced without touching the game (T-ANIM-CORN-CHEST).** Corn's idle→walk
without registration moves the chest 8 texels at `walk_a_0`. That is beyond the 4 texels that two ±2
annotations can explain, and it is the issue Corn's Step 19 fixed. With the chest registration the chest
holds.

## 3. Mirror and placement

A frame drawn at world position `at` with scale `s`:

- **Source facing:** the cell's left edge is at `at.x − draw_anchor.x · s`.
- **Mirrored (correct):** about the draw anchor, the cell's left edge is at `at.x + (draw_anchor.x − w) · s`.
  Every offset from the anchor (feet, grip, chest) changes sign, and the anchor stays put.
- **`rule: 'cell'` (negative fixtures only):** the cell is flipped in place at its unmirrored position. The
  body then moves by `(w − 2·draw_anchor.x) · s`. That is zero only when the anchor is the cell's centre, so
  a test whose anchor is the centre cannot see this defect. Studio's fixture puts the anchor off centre
  (T-ANIM-PHASE-GRIP: 32 px).
- **The tool:** its grip is placed on the frame's grip as drawn (mirrored with the cell), and the tool is
  flipped with the body.

## 4. In the engine (`animation.play`, `animation.capture`)

The runner draws the clip itself: a `Sprite2D` with region, flip and mipmapped linear filtering, on an
internal `CanvasLayer` above the game. The frame for each tick is chosen when the tick runs. This is the
engine's renderer and the game's window stretch, not an imitation preview. `preview.state` is the engine's
**trace** of what it drew: phase, position, flip, region and the tool.

`animation.capture` first draws every frame **still**, in the asked facing and turned: these are the
**reference renders**, made by the same engine. It then advances one tick at a time and captures each
rendered frame, so the frames are consecutive ticks (`consecutive`). That covers a full cycle, at least 10
frames, and frame-step or slow motion of any phase. A flat backdrop (pure green) is drawn under the clip, so
the clip is whatever differs from it, whatever the game draws behind. A capture removes only its own clips;
`animation.stop` takes a played clip off by its id. Each frame is measured in the picture:

| Measure | Against |
|---|---|
| Feet and body height | Where the clip puts them: the draw anchor on `at`, the cell's own measured offsets mirrored about it, × scale × stretch. |
| **Residual limit** | Derived from the clip's spec: `anchor_tolerance` × scale × stretch + 0.5 image pixel of rasterisation. For Corn at 0.5 that is 1.5 px. It is stated in every answer (`tolerance_from`). |
| The frame shown | Three independent answers. The clock names one (`phaseAt`). The engine's sprite carries one (`drawn_frame`, from the region it really holds, never recomputed). The pixels show one (`shown_by_pixels`: the reference render the picture equals). They must agree. A picture equal to two references (identical frames) identifies nothing; at least half the frames must be identified. A picture that matches no reference (`-1`) fails. |
| Facing | The reference the picture equals, asked or turned (`facing_by_pixels`); with a tool too, since the references include it. Also the drawn silhouette's column profile against the source cell's and its mirror's. |
| Grip | The tool's grip marker (magenta) in the picture, against the frame's grip as placed. |

Artifacts in `artifacts/animation/<clip>-<stamp>/`:

- each tick's crop (`frames/tick-<t>.png`, lossless);
- a 1:1 contact sheet (`sheet.png`, the full cycle);
- a slow-motion APNG (`slow.apng`, one frame a tick at `slow_fps`, when ffmpeg is present);
- `animation.json`, with every measurement and each artifact's hash.

## 4a. The game's own sprite (`animation.observe`)

The checks above are of the art and the clip, drawn by Studio. `animation.observe` checks what **the game**
draws. It names a sprite node of the game, a clip of its frames, and the tick the game's animation counts
from. Tick by tick, with the clock still between frames, it checks four things:

- **Timing:** the frame the engine's sprite carries (the capture's own trace of the game's node) is the
  clip's at that tick.
- **Pixels:** the pixels inside the rect the engine drew it in are that frame (a source cell sampled to the
  drawn size). A sprite drawn from another texture matches no frame and fails, never the least-bad one. A
  frame where something drawn later covers the sprite is reported (`covered`), not judged.
- **Place:** the drawn rect's corner is where the game's entity position minus the frame's draw anchor puts
  it.
- **Mirrored:** a sprite drawn facing the other way (`flip_h`, or a transform whose x axis points left) is
  reported per frame (`mirrored`). Its pixels are matched against the clip's frames mirrored, and its place
  is the mirrored placement: about the anchor, so the cell's left edge is (width − anchor x) left of the
  entity. A sprite flipped inside its cell lands |width − 2·anchor x| off and fails on placement alone. That
  is the H-001 symptom in a game's own drawing (delta N1, N2; T-ANIM-OBSERVE-MIRROR: the reference's flag
  landmark, anchored at its pole's foot (2, 12), mirrored about its anchor passes; flipped in its cell it is
  8 px off).
- **A sprite animated by its region** (a sheet drawn through `region_rect`, as Studio's previews are)
  reports frame 0 whatever it draws. Its frame is the clip frame whose rect is the region (delta N4).
- **At speed:** with `natural`, the frames the screen shows at 10x or 20x are checked for timing and pixels
  (T-ANIM-OBSERVE at 20x: a frame every 20 ticks, timing kept).

The reference game's landmark (`Beacon`, an `AnimatedSprite2D`) passes. A clip three ticks off the game's
timing fails, and so does the same sprite judged against the cyan texture.

A game that draws its character with its own `_draw` code (Corn's `WorldView` through `Atlas.gd`) has no
sprite node for the engine to trace. Its adapter has to report what it drew each tick (frame, flip, where)
for `observe` to check its placement code. That is part of Corn's adoption (Step 27); until then Corn's
clips are checked as art (§2) and drawn by Studio (§4), and the placement Corn itself computes is not under
test. This is stated, not implied.

## 5. Acceptance (T-ANIM-*)

| Item | Test |
|---|---|
| A misregistered or mirrored sprite fails | T-ANIM-BAD (unit: one frame shifted, one mirrored, every frame shifted, which is caught as the turn jump) and T-ANIM-REFUSE (built strips); the cell-rule mirror in the engine (T-ANIM-PHASE-GRIP) |
| A good reference passes within limits derived from its spec | T-ANIM-CORN (pixels) and T-ANIM-RENDER-CORN (Corn's idle, walk and registered idle→walk, both facings, drawn by the engine, every frame within the derived limit) |
| Tool grip correct | T-ANIM-PHASE-GRIP (both facings, every frame) |
| Exact time phases | T-ANIM-PHASE-MIRROR (unit); T-ANIM-PHASE-GRIP (durations 3/1/4/2: trace and reference pixels at every tick, also with the tool); T-ANIM-OBSERVE (the game's own sprite, step and 20x) |
| Loop and transition seams | T-ANIM-SEAMS-STOP |
| Corn chest-anchor negative fixture | T-ANIM-CORN-CHEST |
| UI/CLI data parity | T-ANIM-CLI: CLI = registry. The Web Editor (Step 23) calls the same registry. |

## 6. Not done, stated

- The chest-anchor fixture compares **annotations**. Corn's chest pockets were annotated by eye (±2
  texels). The pixels confirm them inside the idle clip (match scores ≥ 0.8), not across idle and walk
  (0.3–0.8), so the 8-texel drift is the annotations' and is reported as such. Annotations moved together
  (all by the same offset) cannot be told apart from correct ones.
- Landmarks other than the feet are found by patch matching inside a clip. Across different poses (Corn's
  idle patch in a walk frame) the match is weak (scores 0.3–0.7), and Studio reports it as unconfirmed
  rather than guessing.
- Facing is measured from silhouettes. A left-right symmetric body cannot be told apart (`null`).
- Corn's 0.25 s turn blend, and any game-side blending between clips, belongs to the game. Studio checks
  clips and their seams, not the game's own transition code (that is a game QA scenario, Step 20 onward).
- The preview draws on a native rendered session. The Web runtime refuses it (`E_UNSUPPORTED`): it loads a
  host file.
