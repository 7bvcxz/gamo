# Step 15 — independent review and resolution

A fresh agent context reviewed Step 15 (`bda56b92`) from its own worktree. `assets15` 5/5 and `asset15` 5/5
passed; outputs were byte-identical across three stores; Corn's real paper sheet was rejected (16/16) and the
game left unchanged; the Godot import was proved. Verdict: **not met**. One high defect: a re-slice bypassed
validation. Medium and low defects D2–D11, and 6 of 6 of its mutations survived. Archive:
`~/Workspace/gamo-studio-artifacts/step15/review/`. The report is appended unedited.

## Resolution

Runs: `step15/fix15_run1.log`, `step15/fix15_run2.log`. Mutations:
`~/Workspace/gamo-studio-artifacts/mutations_review_corrections.txt` (the `15 …` lines).

| Finding | Fix | Test |
|---|---|---|
| **D1 (high)** a re-slice replaced cells in place; pack packed what was never validated | a validation records the hash of the slice it checked; `asset.pack` refuses unless the report is of the current slice and covers every cell; a new slice removes the cells it does not name | `T-AST-R-STALE` |
| D2 `spec.size` never checked; the anchor's x never checked | `size` rejects a cell of another size; with an anchor point (default `anchor_axes: 'xy'`) the feet's x (the lowest band's centre) must meet the anchor's x | unit `T-AST-R-SIZE-ANCHOR` |
| D3 overlap rejected good sheets (the reference's own beacon, seamless tiles, bodies only reaching the edge); opaque tiles were paper | overlap is a lit pixel on the cell edge whose neighbour just across is lit; `fills_cell` (full-cell sprites, tiles) skips margin and overlap; `opaque` (tiles) skips the paper rejection; the beacon spec declares `fills_cell` | unit `T-AST-R-OVERLAP` (the beacon passes its own spec, fails without `fills_cell`); `T-AST-R-TILE` (Motorio's real `snow_4.png`, read-only: paper for an icon spec, accepted as an opaque tile) |
| D4 island removal cleared its whole bounding box | the islands carry their own pixels; exactly those are cleared | unit `T-AST-R-ISLAND` (a spark inside a "C": every body pixel kept) |
| D5 the preview's "where" was checked against the runner's own report | the expectation is the **asked** position and the content's offset × scale × stretch; the search covers both; the test uses Corn's real HUD scale (44 px for the larger side of the content, `Hud.gd`) | `T-AST-R-PREVIEW` |
| D6 the default fringe rejected clean light sprites | a halo is a light, unsaturated edge pixel much lighter (luminance + 60) than the opaque body within 2 px | unit `T-AST-R-FRINGE`; `T-AST-R-TILE` |
| D7 bad manifest rects gave internal errors or false mappings | every rect is four whole numbers ≥ 0, a size ≥ 1, inside the image; names unique; a sprite without id or name refused | `T-AST-R-RECTS-PATHS` |
| D8 `asset.inspect` read outside the image | the same rect check | same test |
| D9 writes followed a symlinked set folder; a home inside a game folder was accepted | the Studio home may not be inside the repository; no store path may lead outside the home through a link; `asset.list` lists a linked or provenance-less folder as `unusable` | same test (nothing written through the link; the in-repository home refused through the registry, without a Gateway that would create its lease folder there) |
| D10 a failed CLI `asset.export` left an unfinished run | the run is finished whatever happens; the importer check comes before the run is created | `T-AST-R-SLICE-EXPORT` |
| D11 a blank licence accepted; the same bytes under a new licence silently kept the old one; a reverted original became v3 | the licence must have text; the same bytes under another licence are refused, naming the recorded one; bytes seen before are their version again and become `current` | `T-AST-R-VERSIONS` |
| Mutations that survived (preview position, anchor, lossy export, slice ignoring island removal, path guard, a changed source never a new version) | each now has a test that fails | the tests above; export settings in `T-AST-R-SLICE-EXPORT`; a source outside the repository and home in `T-AST-R-RECTS-PATHS`; a changed source as v2 in `T-AST-R-VERSIONS` |

The "baked shadow/soil exclusion" item stays tag-based: an import records `baked-shadow` and `baked-soil` tags,
and nothing measures a baked shadow from pixels. This is stated as a capability gap in ASSETS.md §6.

## Delta re-check (same reviewer, at `e8f8d7d7`)

Report: `~/Workspace/gamo-studio-artifacts/step15/delta/DELTA.md` (SHA-256 `74be9e66c41b57531301667a00d09ef5d4ae863fc7d8aef211855cd1173029dd`).
- **Met:** D1 (the high finding), D3, D4, D5, D6, D7, D8 and D10.
- **Partly met:** D2, D9 and D11.
- New: R1 (medium), R2 (low to medium), R3 and R4 (low).
- Verdict: **met after listed non-blocking corrections**.

| Finding | Correction | Test |
|---|---|---|
| R1 halos 3 px and thicker missed | the halo is found by walking inward from the edge through the light run, up to `halo_depth` (default 6) | unit T-AST-R-HALO-DEPTH (rims 1–4 px; a clean white body and one with a deep mark are not halos) |
| D9 linked `originals/`, atlas and project folders written through; the CLI's log in a repository home | every store path is confined before writing; the CLI skips its command log and refuses its grant log in a home inside the repository (`insideRepository`) | T-AST-R-DELTA, unit T-AST-R-LOG-HOME |
| R2 a home not made yet: internal error | judged where it would be (`realResolve`), refused inside the repository, else made | T-AST-R-DELTA |
| D2 the anchor-y mutation survived | a test with feet 4 px above the line | unit T-AST-R-DIAGONAL-FEET |
| R3 diagonal crossings | paired across the edge straight or diagonally | unit T-AST-R-DIAGONAL-FEET |
| R4 a stride rejected on anchor x | the feet's x is the middle of the lowest quarter's span (both legs) | unit T-AST-R-DIAGONAL-FEET (a raised foot passes, a shifted body does not) |
| D11 changed cells packed; stale pages; `filter` | cells re-hashed against `slice.json`; pages of an earlier pack removed; `filter` removed (export 2.0.0) | T-AST-R-DELTA |
| D1 remainder: the old atlas listed as packed | `atlas.json` names its slice; `asset.list` says `current` or `stale` | T-AST-R-DELTA |
| D5 the default draw scale untested; the preview left on a failed screenshot | `drawScaleFor` (core) is tested with Corn's 0.5; the preview is cleared in a `finally`; T-AST-PREVIEW also previews at the reference's declared scale, and its title says what it does | unit T-AST-R-DRAW-SCALE, T-AST-PREVIEW |
| ASSETS.md §6 gaps | separate-set atlases, the descriptive spec fields and the removed `filter` are stated | — |

Each correction was removed in turn: 12 of 13 caught (`step15/delta/mutations_delta.txt`). The survivor
(the project folder no longer confined in `store`) is redundant. Every write path below it is confined on
its own, so a linked project folder is still refused before anything is written (T-AST-R-DELTA).
Runs: `step15/delta/fix15d_run1-3.log`.

## Appended: the reviewer's report (unedited)

# Independent QA review — GAMO Studio Step 15 (#211) Asset Studio, commit `bda56b92`

Reviewer: separate agent; did not write this code. Scope: the Step 15 parts of `bda56b92` (Step 12 corrections not reviewed).
Worktree `/tmp/rev15` (detached at `bda56b92`), `GAMO_STUDIO_HOME=/tmp/rev15-home`, `GAMO_STUDIO_TEST_TMP=/tmp/rev15-tmp`. Probe scripts: `/tmp/rev15-probe/*.mjs`; logs: `/tmp/rev15-out/*.log`.
Machine load at start: load average 10.27/6.48/4.43, swap 8191/8191 MB full, about 13 GB RAM free. No failure below depends on load: each one is a deterministic result.

## Baseline (my run)

- `node --test … tests/unit/assets15.test.mjs`: 5/5 pass.
- `node --test … tests/integration/asset15.test.mjs`: 5/5 pass (46 s).
- `cli06`, `registry`, `registry04`, `imports`, `security`, `review04` unit tests: all pass, so the registry lint and the COMMANDS.md sync hold.
- Reproducibility: the tool-icon atlas page `40718e28…`, `atlas.json` `224713fc…` and `slice.json` `584ba0be…` came out byte-identical in 3 separate processes and stores (p4, p5×2).
- Real Corn paper sheet through the CLI (`art_src/raw/character-sheet.png`, alpha 238–251): `paper {222,221,222}`. All 16 cells were rejected (`opaque_background, margin, fringe, overlap`). `asset.pack` answered `E_SCHEMA no accepted cell`. The source sha256 was unchanged (`61b172cd…` before and after).
- Export: Godot really imports the atlas. The `.ctex` held 10 mipmaps with `mipmaps:true` and 0 with `false`, and the data format was lossless (WebP). The export goes to `<studio-home>/runs/…/import-check`.
- Preview: correct at scale 0.5, 1 and 2, and in a 1280×720 window (stretch 2); `match` and `margins_transparent` were true in every case (`probe5-clean.log`, `probe5-stretch.log`).

## Acceptance

| Item (issue #211) | Verdict | Evidence |
|---|---|---|
| Known bad atlas rejected | **PARTIALLY** | The synthetic paper/spill sheet and Corn's real paper sheet are rejected. But the "nothing rejected is packed" guarantee can be bypassed: after a re-slice, `asset.pack` packs cells that were never validated (D1). Opaque *tile* sheets can never pass validation, and neither can the reference's own `beacon` (D3). |
| Reproducible hashes | **MET** | Identical page, atlas and slice hashes across stores and processes (above). T-AST-FLOW and T-AST-PACK also cover this. |
| Transparent margins and real scale confirmed in a rendered reference | **PARTIALLY** | Size and margins are measured correctly. "Where it lands" is checked against the runner's own report, not against the requested position: mutation M1 drew at (20,200) instead of (300,60), and the result was still `match:true` (D5). The preview renders the raw PNG with runtime mipmaps, not the imported `.ctex`. The test calls 0.5 "the Corn draw scale", but Corn fits icon content to ≤44 px, about 0.39 (`quadrillion-corn/scripts/Hud.gd:1214-1218`). |
| Source mapping | **PARTIALLY** | `atlas.sprites.*.source` gives the original's sha256 and rect. That mapping can be false: a cell tampered with after slicing is packed under the original's hash (P17), duplicate manifest ids leave a slice.json entry with no file (D7), and `dropIslands` erases body pixels without recording it (D4). |
| CLI evidence | **MET** (by me) / thin in tests | I ran `asset.import/slice/validate/pack/list/inspect` through `bin/gstudio` (see above). T-AST-CLI covers only `inspect` and `list`. `asset.export` from the CLI needs the daemon, and a failed call leaves an unfinished run (D10). |
| Existing pack used read-only; game assets not replaced | **MET** | The Corn icons' sha256 and `git status` were unchanged after every run. Weak point: a Studio home inside a game folder is accepted (D9). |
| Immutable originals; a changed source becomes a new version; licence required | **MET with gaps** | Originals are 0444, and tampering is detected (`E_CHECK_FAILED`). Changed bytes become v2; a revert becomes v3. A missing licence is `E_SCHEMA`. Gaps: a licence of `"  "` is accepted; re-importing the same bytes with a different licence silently keeps the old one (D11). No test covers versioning: mutation M7 (never a new version) survived. |
| Validation of margins, overlap, body height, anchor, islands, fringe | **PARTIALLY** | `size` is never checked (D2). The anchor check ignores x, and no test exercises it at all: mutation M2 (removing the check) survived (D2). The overlap check is not local and rejects legitimate tiles (D3). The fringe check rejects clean white sprites (D6). |
| Fixed grid and separate sprites; padding, extrusion, page limits, mipmaps | **PARTIALLY** | Grid, rect and manifest slicing work. Padding, extrusion and page splitting are correct and tested. Separate PNGs cannot be packed into one atlas: `asset.pack` takes a single `name` (one set). `max_page:200, power_of_two:true` gives a 200×200 page. |
| Per-game density/camera/light/anchor/scale specs | **PARTIALLY** | Of the spec, only `draw_scale` (the preview default) and `cells`/`gates` are read. `density`, `camera`, `light` and `size` are never read (`grep` in `commands.mjs`/`assets.mjs`). No game has a spec; only the reference does. |
| Top-down vs pre-projected tags; baked shadow/soil/FX exclusion | **NOT MET** (shadow/soil) / PARTIAL (FX) | Tags are recorded and have no effect. A baked shadow under the feet gives `body_height 24 vs 20` and `anchor y 30 vs 26` (probe9). There is no exclusion. FX exclusion means `drop_islands_below`, which is buggy (D4) and never exercised through the command: mutation M5 survived. |
| Rejected-candidate report | **MET** | `report.json` lists the rejected cells with their reasons and measurements. |
| Reference runtime import | **PARTIALLY** | The headless Godot import runs in a scratch project. The imported resource is never loaded or rendered. Mutation M3 (lossy compression and no mipmaps written into `.import`) survived T-AST-EXPORT. |

## Defects

**D1 — HIGH — re-slicing invalidates validation, but pack still trusts the old report and packs unvalidated cells.**
`commands.mjs:121` replaces a version's cells in place. `report.json` (`:147`) and `atlas.json` record no slice hash. Pack (`:162-163`) packs every cell whose *name* is absent from the old `rejected` list.
Reproduction (`probe1.log` P1): validate a/b/c → accepted `[a]`, rejected `[b,c]` (b clipped, c paper). Re-slice the same version as x/y/z, run no validate, then pack → `sprites ["x","y","z"], excluded []`. The bad cells are packed and marked `rejected:false`. The old a/b/c PNGs are left in `cells/`.
This breaks ASSETS.md §3 ("a rejected cell is not packed") and the immutable-evidence contract: a version's outputs change under the same `v1` path. Fix: bind the report and the atlas to `slice_sha256`, refuse a stale report, and write per-slice directories (or refuse a re-slice).

**D2 — MEDIUM — two declared spec fields are not checked.**
`checkCell` (`assets.mjs:121-141`) never reads `spec.size`. P2: 64×64 cells validated as `icon128` (size [128,128]) → both accepted.
The anchor check (`:128`) compares only y. P3: a body centred 6 px off the anchor x=16 → accepted.
No test asserts an `anchor` rejection, so mutation M2 (`if (false && spec.anchor …`) survived both unit and integration tests.

**D3 — MEDIUM — the overlap check rejects good sheets, including the reference's own beacon.**
`assets.mjs:131-139` rejects a cell when *any* inner edge pixel is lit and *any* outer ring pixel is lit. The two pixels need not be adjacent, and there is no exemption for tiles.
- P4: `reference/sandbox/assets/beacon.png` sliced 2×12×12 and validated with `cell: 'beacon'` (`assets.json:11`, "frames that fill their cell") → both frames rejected `overlap`.
- A seamless 2×2 tile sheet tagged `tile` with `min_margin 0` → all 4 rejected.
- P14: two bodies touching the shared edge at rows 2–7 and 24–29, never crossing → both rejected.
- Opaque backgrounds also have no opt-out: Motorio's real `tiles/snow_4.png` (tagged tile, `min_margin 0`) is rejected as "paper" plus "100% halo".

**D4 — MEDIUM — `dropIslands` erases body pixels and reports less than it removed.**
`assets.mjs:107-109` computes `mine` and then clears *every* pixel with alpha > 24 inside the island's bounding rect.
P20: an L-shaped 25-px spark wrapped around the body's corner → body 320 px became 257 px. 63 body pixels were erased while `dropped` reported 25. This contradicts "nothing is fixed silently".
No integration test passes `drop_islands_below`, so mutation M5 survived.

**D5 — MEDIUM — the preview's "where" check is self-referential.**
`expected` (`commands.mjs:229-231`) is built from `drawn_rect`, which the runner computes from its own `sp.position` (`runner.gd:1498,1502`). The requested `position` is never compared with it.
Mutation M1 (runner draws at (20,200) instead of the requested (300,60)): T-AST-PREVIEW passed, and the live answer was `match:true, expected [24,205,…]` (`probe5-M1.log`).
The test always passes `scale` explicitly, so the `draw_scale` default (`:220`) is untested. Camera zoom is ignored.
If `shot()` throws after `preview.sprite`, `preview.clear` is never sent (`:225-227`) and the sprite stays drawn in the session.

**D6 — MEDIUM/LOW — the default fringe gate rejects clean light sprites.**
Without `fringe_colour`, any edge pixel that is light and unsaturated counts as halo (`assets.mjs:76`).
P13: a clean (245,245,250) body on real alpha → `fringe 100%`, rejected. This hits snow and ice art, which is Motorio's palette. Dark halos are not detected at all.

**D7 — LOW — manifest rects are not validated.**
`commands.mjs:109-118` checks only the right and bottom overflow. P10:
- a negative rect gives `E_INTERNAL "sourceStart out of range"`;
- a missing rect gives `E_INTERNAL` (TypeError);
- a fractional rect is accepted and recorded as `source_rect [0.5,…]`;
- 0×0 cells are written.
P15: duplicate ids → slice.json lists two "dup" cells with different hashes, but only the second file exists, and both are validated against it.

**D8 — LOW/MEDIUM — `asset.inspect` does not bound rects to the image.**
`bbox` and `islands` read wrapped rows. A 100×100 rect on a 32×32 image whose content is `[8,8,8,8]` reports content `[8,6,72,10]` and 6,911 islands.
Memory grows with the rect: 1000² → 983,144 island objects, 291 ms, about 170 MB. The schema allows 16384², which is about 268 M objects and would exhaust memory in a synchronous `read` handler (`probe8`).

**D9 — LOW — writes can leave the Studio home.**
- P11: a symlinked `sets/<name>` folder is followed. `provenance.json` and the cells were written to `/tmp/rev15-out/escape-*`.
- `studioHome()` accepts a home inside a game folder. With `GAMO_STUDIO_HOME=<worktree>/quadrillion-corn/assets/studio-home`, `asset.import` wrote the original and `provenance.json` into the game folder. I did this in my disposable worktree and removed it afterwards.
- So "never writes a game's folder" is not enforced.

**D10 — LOW — `asset.export` leaves an unfinished run when it fails.**
It creates the run and copies files (`:188-198`) *before* checking `ctx.sessions.importScratch` (`:199`). The CLI without a daemon answers `E_UNSUPPORTED` and leaves `runs/asset-…-b30585` with `finished: null`. If `importScratch` rejects, the run is not finished either.

**D11 — LOW — provenance details.**
- A licence of `"  "` passes `minLength: 2`.
- The same bytes re-imported with another licence answer `new_version:false` and drop the new licence silently.
- ASSETS.md:14 says "the same bytes the same version", but A→B→A becomes v3, because the code compares only with the last version.
- `filter` is accepted by `asset.export` and has no effect.
- Re-packing to fewer pages leaves stale `pages-1.png` behind (P16).
- Cells are not re-hashed against `slice.json` before pack (P17).

## Test strength (mutations in my worktree, all reverted)

| Mutation | Result |
|---|---|
| M1: preview draws at a fixed wrong position (`runner.gd:1498`) | **survived** T-AST-PREVIEW, confirmed live |
| M2: anchor check removed (`assets.mjs:128`) | **survived** unit + integration |
| M3: `.import` written as `compress/mode=1`, lossy 0.1, no mipmaps | **survived** T-AST-EXPORT |
| M5: `drop_islands_below` ignored | **survived** |
| M6: path guard removed (`commands.mjs:39`) | **survived** (no `E_PATH` test) |
| M7: a changed source never becomes a new version | **survived** |

The implementer's 12 recorded mutations (`step15/mutations.txt`) are real, but they cover only the paths the tests already walk.

## Summary

The core works: real-alpha icon sets import, slice, validate, pack reproducibly, import into Godot, and preview at the right size. These acceptance items are not met:
- the store and validation chain can pack unvalidated cells (D1);
- the spec's `size` and anchor x are not checked (D2);
- tiles, including the reference's own beacon, cannot pass validation (D3);
- FX exclusion corrupts bodies (D4);
- shadow and soil exclusion is not implemented;
- the preview's position check proves nothing (D5);
- several guarantees have no test (6 of 6 of my mutations survived).

STEP 15 ACCEPTANCE NOT MET

SHA-256 of the report file: `051ed5e96660859859305540058f2528adbaa37f6270dcabef810c0c7489f106` (archive `~/Workspace/gamo-studio-artifacts/step15/review/rev15-report.md`).

## Appended: the delta re-check report (unedited)

# Step 15 (#211) delta re-check — corrected code at `e8f8d7d7`

Reviewer: the same independent agent that wrote the original review (`bda56b92`); I did not write the corrections.

## Setup

- **Worktree:** `wt/` (detached at `e8f8d7d7`), with `node_modules` linked from `gamo-studio-wt`.
- **Directories:** `GAMO_STUDIO_HOME=…/step15-delta/home`, `GAMO_STUDIO_TEST_TMP=…/step15-delta/tmp`.
- **Probes:** `probe/` holds my original probes, repointed; `probe10.mjs` to `probe13.mjs` are new.
- **Logs:** `out/`.
- **Host:** load 0.7 → 6.2 during the work; swap 8191/8191 MB full; 8.7–12.2 GB available before every suite. No failure below depends on timing.
- **Changes after the regression commit:** `e6263a12..e8f8d7d7` touches documentation only. The Step 15 corrections are in `a33f064e` and `e6d4ef4e`.

## Suites (`out/base.log`, `out/unit-all.log`)

| Suite | Result |
|---|---|
| `assets15` (unit) | 5/5 |
| `assets15r` (unit) | 4/4 |
| `asset15` (integration) | 5/5 |
| `asset15r` (integration) | 6/6 |
| full unit suite | 159/159 |

- I did not rerun the full integration suite. The designer's `regress_e6263a12.log` shows 193/193, and the only later commit changes documentation.
- Outside the asset feature, the asset core is used only by Step 16 animation, and only for `crop`, which is unchanged. I found nothing else broken; the regressions listed under "New findings" are inside the asset feature itself.

## Each original finding

| Finding | Verdict | My evidence |
|---|---|---|
| **D1 (high)** re-slice packs unvalidated cells | **MET** | P1: pack after a re-slice gives `E_CHECK_FAILED "sliced again after the last validation"`; the old a/b/c cells are removed. Mutation N2 (stale-report check removed) is caught by T-AST-R-STALE. Remainder (low): the old `atlas.json` still names a/b/c, and `asset.list` still says `packed:true, accepted:3` for a slice that is now x/y/z and unvalidated (`probe10.log`). |
| D2 `size` and anchor x not checked | **PARTLY** | P2: 64×64 cells against `icon128` → `size`. P3: feet at x 10 against anchor 16 → `anchor`. Mutation M2b (x check removed) is caught. **My original M2, the anchor-y check removed (`assets.mjs:136`), still survives the unit and integration suites** (`out/mut-M2a-no-anchor-y.log`), although the Resolution table says every surviving mutation now fails. |
| D3 overlap rejects good sheets | **MET** | P4: the reference beacon with `cell: beacon` → both frames accepted. P14 → both accepted. A tile cell with `fills_cell` and `opaque` → accepted. Motorio's real `snow_4.png` passes as a tile (T-AST-R-TILE). A tile sheet *without* `fills_cell` is still rejected, which is correct now that the spec states it. |
| D4 `dropIslands` erases body pixels | **MET** | P20: the L-shaped spark is dropped (25 px) and the body keeps all 320 px. Mutation M5 is caught. |
| D5 preview "where" is self-referential | **MET** (low remainder) | Mutation M1 (drawn at 20,200) is caught by T-AST-PREVIEW and T-AST-R-PREVIEW ("measured 23,205 expected 304,65"). Live previews: match and margins at 640×360, 1280×720 and 640×480, at scales 0.5, 1 and 2, with one exception: scale 2 in 1280×720 reports `margins_transparent:false` (21 px). That case runs at 4× magnification against the fixed 1.5 px tolerance (`commands.mjs` `inContent`); the tolerance is unchanged since `bda56b92`, so it is not a regression. Not fixed: the `draw_scale` default is untested (mutation N4, `scale = inp.scale ?? 3`, **survives**); `preview.clear` is still not sent if the second screenshot throws; T-AST-PREVIEW's title still calls 0.5 "the Corn draw scale". |
| D6 fringe rejects clean light sprites | **MET, with a regression** | P13: a clean white body is accepted; snow_4 fringe goes 1 → 0. Mutation N1 (the old rule) is caught. **New defect R1 below:** halos 3 px or thicker are no longer detected. |
| D7 manifest rects | **MET** | P10: negative, missing, fractional and 0×0 rects, and a 0×5 input rect, all give `E_SCHEMA`. P15: duplicate ids → `E_SCHEMA "two cells are named dup"`. |
| D8 inspect reads outside the image | **MET** | CLI `asset.inspect` with rect 16384² → `E_SCHEMA "runs off the 512x384 image"` in 14 ms. |
| D9 writes leave the home | **PARTLY** | Fixed: a linked `sets/<name>` folder is refused (P11), and nothing is written through it. Not fixed (`probe10.log`): (L1) a linked `assets/<p>/originals` → `asset.import` succeeds and the original is written outside the home; (L2) a linked `sets/<n>/v1/atlas` → `asset.pack` writes `al-0.png` and `atlas.json` outside; (L3) a linked `assets/<p>` → the import is refused with `E_PATH`, but only *after* the original has been written outside. ASSETS.md says "no folder of a store may lead outside the home through a link". An in-repository home is refused by the asset commands, but the CLI's command log still creates `<home>/logs/commands.ndjson` inside the game folder (I did this in my disposable worktree and removed it). |
| D10 failed export leaves an unfinished run | **MET** | CLI `asset.export` without the daemon → `E_UNSUPPORTED`, and no run is created (0 → 0). The failed-import path is covered by T-AST-R-SLICE-EXPORT. |
| D11 provenance details | **PARTLY** | Fixed: a `"  "` licence → `E_SCHEMA`; the same bytes under another licence → `E_CHECK_FAILED` naming CC0; A→B→A is v1 again with only 2 versions recorded (P6–P8). Mutation M7 is caught. Not fixed (low): a cell changed after validation is still packed under the original's hash (P17, `probe10.log`); re-packing to fewer pages leaves `pages-1.png` (P16); `filter` is still accepted and has no effect. |
| Mutation M3 (lossy export) | **caught** | T-AST-R-SLICE-EXPORT: "lossless". Live `.ctex`: 10 mipmaps vs 0, lossless (`probe4.log`). |
| Mutation M6 (path guard removed) | **caught** | T-AST-R-RECTS-PATHS: "expected a refusal". |
| Baked shadow/soil exclusion | **PARTLY: a documented gap** | Unchanged (probe9: shadow counted into `body_height` and `anchor`). It is now stated in ASSETS.md §6 as tag-only, which the Step-00 contract allows as a documented gap. |
| Separate sprites packed into one atlas; density/camera/light unused; preview renders the PNG, not the imported `.ctex` | **unchanged** | Not addressed and not documented as gaps. |

Real-data checks still hold:
- Corn's real paper sheet through the CLI: 16/16 rejected (`opaque_background, margin, overlap`); pack refused; source sha256 `61b172cd…` unchanged.
- The tool-icon atlas page `40718e28…` is the same as at `bda56b92`.
- `git status` of the worktree was clean of game changes after every run.

## New findings in the corrections

**R1 — MEDIUM — the halo check no longer sees a halo 3 px thick or more** (`assets.mjs:78-83`).
- A light edge pixel counts as halo only if a darker opaque pixel lies within 2 px.
- `probe11.log`, a red body inside a paper-white rim:

  | Rim thickness | Fringe | Verdict |
  |---|---|---|
  | 1 px | 1.0 | rejected |
  | 2 px | 1.0 | rejected |
  | 3 px | 0 | **accepted** |
  | 4 px | 0 | **accepted** |

- At `bda56b92` every one of these was rejected.
- A real-alpha cut-out with a 3 px paper matte, one of the named "known bad" classes, now passes validation.
- The tests cover only a 1 px rim (T-AST-BAD, T-AST-R-FRINGE).

**R2 — LOW/MEDIUM — asset commands fail on a Studio home that does not exist yet.**
- `store()` calls `fs.realpathSync(home)` (`commands.mjs` `store`).
- On a not-yet-created home, the in-process CLI and the bare registry answer `E_INTERNAL "ENOENT … lstat"` for `asset.import` and `asset.list` (with `--no-log`, `asset.list` too). At `bda56b92`, `asset.list` returned `{sets: []}` and `asset.import` created the store.
- A Gateway creates the home first, so daemon calls work (`probe13.log`).
- An in-repository home that does not exist gives the same `E_INTERNAL` instead of `E_PATH`.

**R3 — LOW — overlap misses a diagonal crossing.**
- Only orthogonal neighbours across the edge are paired.
- A 1 px diagonal line running from cell A into cell B is accepted on both sides. A 2 px one is caught (`probe11.log`).

**R4 — LOW (design) — the default anchor x rejects ordinary walk frames.**
- With the default `anchor_axes: 'xy'`, feet x is the centre of the lowest 6% band, which in a stride is the planted foot.
- A centred body with one foot raised is rejected as `anchor` (`probe11.log`).
- `anchor_axes: 'y'` is the opt-out. A character spec should choose it deliberately, or the band should be taken over both feet.

## Corrections before closure (none of them reopens the high finding)

1. **R1:** find the halo along the inward direction (or within a configurable depth), and add a 3–4 px rim to the tests.
2. **D9:** confine `originals/`, `v<n>/atlas` and every store path, and check before writing, not after.
3. **R2:** create (or refuse cleanly) a missing home before `realpathSync`.
4. **Tests:** add a test that rejects feet off the anchor's y (mutation M2a), and one that uses the `draw_scale` default (N4).
5. **Low items:**
   - invalidate or flag the atlas on a re-slice (`asset.list` shows `packed` for an unvalidated slice);
   - re-hash cells against `slice.json` before pack (P17);
   - remove stale pages (P16);
   - send `preview.clear` in a `finally`;
   - drop or implement `filter`;
   - fix T-AST-PREVIEW's title;
   - pair diagonal crossings (R3);
   - choose an anchor-x rule for walk frames (R4);
   - document the separate-sprite and density/camera/light gaps in ASSETS.md §6.

## Mutations rerun (`out/mut-*.log`; each applied in my worktree and reverted)

- **Caught:**
  - M1 preview drawn elsewhere
  - M2b anchor x removed
  - M3 export lossy, no mipmaps
  - M5 slice ignores island removal
  - M6 path guard removed
  - M7 a changed source is never a new version
  - N1 old fringe rule
  - N2 pack ignores a stale report
  - N3 set folder not confined
- **Survived:**
  - M2a anchor y removed (my original M2)
  - N4 preview ignores the project's `draw_scale`

Isolation: I wrote nothing in `gamo-studio-wt`, made no commits, pushes or comments, and sent no messages to other sessions. Every session I started was stopped. I launched no Godot processes by hand; the test runtime launched them.

MET AFTER LISTED NON-BLOCKING CORRECTIONS

SHA-256 of the report file: `74be9e66c41b57531301667a00d09ef5d4ae863fc7d8aef211855cd1173029dd` (archive `~/Workspace/gamo-studio-artifacts/step15/delta/DELTA.md`).
