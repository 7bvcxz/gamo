# GAMO Studio — Asset Studio: fixed grid, atlas, import and provenance (normative, Step 15)

What Studio does with a game's pictures, from the pixels: imports them once with their licence and
provenance, slices them, checks every cell against the game's asset spec, packs atlases
deterministically, exports them with Godot import settings (and imports them, as proof), and previews
them at real scale in a rendered session. Commands in `COMMANDS.md`; evidence in `EVIDENCE.md`. Runs:
`~/Workspace/gamo-studio-artifacts/step15/`.

## 1. Where things live — never in a game's folder

| What | Where | Rule |
|---|---|---|
| Originals | `<studio home>/assets/<project>/originals/<sha256>.png` | content-addressed, written once, read-only (0444); the source file in the repository is only read |
| Provenance | `…/sets/<name>/provenance.json` | per version: SHA-256, source path, **licence (required)**, author, origin, tags, size, alpha, paper; a changed original is a new version, the same bytes the same version |
| Cells | `…/sets/<name>/v<n>/cells/*.png`, `slice.json` | each cell's source rect and hash, the islands cut away |
| Report | `…/v<n>/report.json` | the spec used; accepted cells; **rejected candidates with their reasons and measurements** |
| Atlas | `…/v<n>/atlas/<name>-<page>.png`, `atlas.json` | each sprite's page, rect and source (original hash and rect); padding, extrusion, safe mip levels |
| Export | a run's `artifacts/import-check/` | the atlas, its `.import` settings and Godot's import of them |

Studio never writes a game's assets: an export is proved by importing it in a scratch Godot project; a
game takes it by its own decision (an authoring step, Step 17).

## 2. The per-game asset spec

An adapter may declare `assets.json` beside `studio.json` (`reference/adapter/assets.json`): density
(texels per game pixel), draw scale, viewport, camera (projection and view: top-down or pre-projected),
light (and whether shadows may be baked), the gates for every cell (`min_margin`, `max_fringe`), and cell
kinds: `size`, `anchor` (the feet point in the cell), `anchor_tolerance`, `body_height`, `tolerance`,
`allow_islands`, `fringe_colour`. `asset.validate --cell <kind>` uses one; a spec given inline overrides.
Tags on an import (`top-down`, `preprojected`, `baked-shadow`, `baked-soil`, `fx`, `tile`, …) are recorded
with the version.

## 3. What is checked, from the pixels

| Check | Rejects |
|---|---|
| **Opaque background** | a sheet with no transparent pixel whose border is one light flat colour ("paper": Corn's supplied sheets were RGBA with alpha 238–251 on white) — every cell of it |
| **Size** | a cell of another size than the spec's `size` |
| **Margin** | content closer to the cell edge than `min_margin` (clipped, or no room for filtering); skipped for `fills_cell` |
| **Overlap** | a lit pixel on the cell edge whose neighbour just across the edge is lit too: a body running into the next cell. Two bodies that only reach the shared edge at different places are not an overlap; `fills_cell` (full-cell sprites, seamless tiles) skips it |
| **Body height** | the content height off `body_height` by more than `tolerance` |
| **Anchor** | the feet off the anchor by more than `anchor_tolerance`: the content bottom on the anchor's y, and the lowest band's centre on its x (`anchor_axes: 'y'` for a line only) |
| **Islands** | detached groups beside the body (FX, sparks, debris) unless `allow_islands`; `asset.slice --drop-islands-below` cuts away those smaller than a share of the body |
| **Fringe** | more than `max_fringe` of the edge pixels a halo. A halo is the declared key colour, or a light, unsaturated pixel much lighter (luminance + 60) than the opaque body beside it. A clean white sprite has none |
| **Opaque paper** | a sheet with no real alpha on a light flat border; skipped for `opaque` tiles, where no alpha is expected |

Every rejection names the cell, the check and the numbers. Nothing is fixed silently: a rejected cell is
not packed unless `include_rejected`, and the report keeps it. A report records the hash of the slice it
checked. `asset.pack` refuses a report of an older slice, or one that does not cover every cell, so cells
sliced again are validated before they are packed (Step 15 review D1).

Rects (grid, named or from a manifest) are four whole numbers ≥ 0 with a size ≥ 1, inside the image, and
names are unique; anything else is a schema error (D7, D8). The Studio home may not be inside the
repository, and no folder of a store may lead outside the home through a link (D9). A licence must have
text. The same bytes under another licence are refused. Bytes imported before are their old version again,
and become `current` (D11).

## 4. Atlas packing

Deterministic: sprites sorted by height, width and name; shelves as wide as a near-square power-of-two
page; `padding` transparent pixels between sprites; `extrude` copies each sprite's edge pixels outward
(tiles, and mipmaps without bleeding); pages of at most `max_page` a side; a sprite larger than a page is
refused. `safe_mip_levels` says how many mip levels the padding protects. The same input gives the same
bytes (T-AST-PACK: whatever the input order; T-AST-FLOW: twice, and in a fresh store).

## 5. Export, import and real scale

`asset.export` writes the pages with `.import` settings (lossless, mipmaps as asked, alpha border fix) and
runs Godot's importer on them in a scratch project: the answer says whether every page imported.
`asset.preview` shows a packed sprite in a rendered session of the reference at the project's draw scale
and checks the picture: the content is where and as large as `content × scale × the window's stretch`
says, and the transparent margins really are transparent — the pixels of the margin are the game's own
background, unchanged from the frame before the preview (T-AST-PREVIEW).

## 6. Not done, stated

- No generation and no paid service: Studio measures and packs what it is given.
- PNG only (8-bit RGB or RGBA); other formats are refused.
- Sprites are not trimmed or rotated in the atlas (the rect is the cell): exact cells keep anchors simple.
- A game takes an export by its own decision (Step 17); Studio does not write into a game.
- Baked shadows and baked soil are recorded as **tags** of an import (`baked-shadow`, `baked-soil`); no check
  measures a baked shadow from the pixels.
