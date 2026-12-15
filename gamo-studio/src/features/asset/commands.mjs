// asset.* (Step 15, architecture/ASSETS.md): command-first asset work in Studio's own store — never in a
// game's folder. Originals are imported once, content-addressed and read-only, with their licence and
// provenance; cells are sliced from a fixed grid, given rects or a manifest, validated against a per-game
// cell spec (margins, body size, anchor line, islands, fringe, overlap, opaque paper), packed into atlas
// pages deterministically (padding, extrusion, page limits), exported with Godot import settings and
// imported by Godot to prove it, and previewed at real scale in a rendered session.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../../core/errors.mjs';
import { withMeta } from '../../registry/registry.mjs';
import { describeArtifact } from '../../core/artifacts.mjs';
import { REPO_ROOT, insideRepository } from '../../core/paths.mjs';
import { decodePng, encodePng } from '../../core/png.mjs';
import { alphaStats, paperBackground, margins, islands, fringe, gridRects, crop, dropIslands, checkCell, pack, safeMipLevels, drawScaleFor } from '../../core/assets.mjs';
import { studioHome, createRun, finishRun } from '../../workspace/home.mjs';

const homeOf = (ctx) => ctx.home ?? studioHome();
const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$', description: 'the project the assets are for' };
const NAME = { type: 'string', pattern: '^[a-z0-9][a-z0-9._-]{0,63}$', description: 'an asset set name' };
const PATH = { type: 'string', minLength: 1, maxLength: 512, description: 'a PNG in the repository (relative to its root) or in the Studio home' };
const PX = { type: 'integer', minimum: 0, maximum: 16384, 'x-unit': 'pixels' };
const PAIR = { type: 'array', minItems: 2, maxItems: 2, items: PX };
const GRID = obj({ cols: { type: 'integer', minimum: 1, maximum: 256, 'x-unit': 'cells' }, rows: { type: 'integer', minimum: 1, maximum: 256, 'x-unit': 'cells' }, cell: PAIR, origin: PAIR, spacing: PAIR }, ['cols', 'rows', 'cell']);
const RECTS = { type: 'array', maxItems: 4096, items: obj({ name: NAME, rect: { type: 'array', minItems: 4, maxItems: 4, items: PX } }, ['name', 'rect']) };
const CELLSPEC = obj({ size: PAIR, anchor: PAIR, anchor_tolerance: { type: 'integer', minimum: 0, maximum: 64, 'x-unit': 'pixels' }, body_height: PX, tolerance: { type: 'number', minimum: 0, maximum: 1, 'x-unit': 'ratio' },
  min_margin: { type: 'integer', minimum: 0, maximum: 256, 'x-unit': 'pixels' }, max_fringe: { type: 'number', minimum: 0, maximum: 1, 'x-unit': 'ratio' }, allow_islands: { type: 'boolean' },
  fringe_colour: { type: 'array', minItems: 3, maxItems: 3, items: { type: 'integer', minimum: 0, maximum: 255, 'x-unit': 'channel' } },
  anchor_axes: { enum: ['y', 'xy'], description: 'which anchor coordinates the feet must meet (default xy: the point)' },
  halo_depth: { type: 'integer', minimum: 1, maximum: 32, 'x-unit': 'pixels', description: 'how far inward a light rim is followed to the body it surrounds (default 6): a light sprite with dark detail nearer its edge than this lowers it, or raises max_fringe (Step 15 delta-2)' },
  fills_cell: { type: 'boolean', description: 'the content fills its cell by design (full-cell sprites, seamless tiles): no margin or overlap check' },
  opaque: { type: 'boolean', description: 'an opaque tile: no alpha is expected, so an opaque sheet is not paper' } });
const TAGS = { type: 'array', maxItems: 16, items: { enum: ['top-down', 'preprojected', 'baked-shadow', 'baked-soil', 'fx', 'tile', 'character', 'prop', 'ui', 'placeholder'] } };
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
const now = () => new Date().toISOString();

/** A PNG the caller names: inside the repository or the Studio home, never elsewhere, never through a link out. */
function sourceFile(p, home, ext = '.png') {
  const abs = path.isAbsolute(p) ? path.resolve(p) : path.resolve(REPO_ROOT, p);
  const real = fs.existsSync(abs) ? fs.realpathSync(abs) : abs;
  const inside = [REPO_ROOT, home].some((root) => { const r = fs.realpathSync(root); return real === r || real.startsWith(r + path.sep); });
  if (!inside) throw new StudioError('E_PATH', `${p} is outside the repository and the Studio home`);
  if (!fs.existsSync(real) || !fs.statSync(real).isFile()) throw new StudioError('E_PATH', `no file ${p}`);
  if (!real.toLowerCase().endsWith(ext)) throw new StudioError('E_UNSUPPORTED', ext === '.png' ? `${p}: PNG only (8-bit RGB or RGBA)` : `${p}: a ${ext} file`);
  return real;
}
const rel = (file, home) => (file.startsWith(home + path.sep) ? `<studio-home>/${path.relative(home, file).split(path.sep).join('/')}` : path.relative(REPO_ROOT, file).split(path.sep).join('/'));
/**
 * The asset store of a project, confined (Step 15 review D9): the Studio home is never inside the repository (a
 * store inside a game would be committed with it), and no folder of the store is a link that leads out of it.
 */
function store(home, project, { create = true } = {}) {
  if (!/^[a-z0-9][a-z0-9-]{0,63}$/.test(project)) throw new StudioError('E_SCHEMA', `bad project ${project}`);
  // a home that does not exist yet is judged where it would be, then made (Step 15 delta R2: realpath of a missing
  // home was an internal error)
  if (insideRepository(home)) throw new StudioError('E_PATH', 'the Studio home is inside the repository: asset stores are kept outside every game (GAMO_STUDIO_HOME)');
  if (!create && !fs.existsSync(home)) return null;   // a read of a home not made yet: nothing to read, and nothing made (delta-2)
  fs.mkdirSync(home, { recursive: true });
  // the project's store folder itself may not be a link out of the home (delta D9: a linked assets/<project> wrote outside)
  return confined(home, path.join(home, 'assets', project));
}
/** Refuse a store path whose existing part leads outside the home through a link. */
function confined(home, p) {
  const rh = fs.realpathSync(home); let q = p; while (!fs.existsSync(q)) q = path.dirname(q);
  const rq = fs.realpathSync(q); if (rq !== rh && !rq.startsWith(rh + path.sep)) throw new StudioError('E_PATH', `${path.relative(home, p)} leads outside the Studio home (a link)`);
  return p;
}
const setDir = (home, project, name) => confined(home, path.join(store(home, project), 'sets', name));
/** A rect of an image (Step 15 review D7, D8): four whole numbers, a positive size, inside the image. */
function checkRect(name, r, img) {
  if (!Array.isArray(r) || r.length !== 4 || !r.every((v) => Number.isInteger(v) && v >= 0)) throw new StudioError('E_SCHEMA', `${name}: a rect is four whole numbers ≥ 0, not ${JSON.stringify(r)}`);
  if (r[2] < 1 || r[3] < 1) throw new StudioError('E_SCHEMA', `${name}: a rect has a size ≥ 1, not ${r[2]}x${r[3]}`);
  if (r[0] + r[2] > img.w || r[1] + r[3] > img.h) throw new StudioError('E_SCHEMA', `${name}: the rect ${r.join(',')} runs off the ${img.w}x${img.h} image`);
  return r;
}
const readJson = (f, what) => { if (!fs.existsSync(f)) throw new StudioError('E_PATH', `${what} does not exist`); return JSON.parse(fs.readFileSync(f, 'utf8')); };
function writeOnce(file, bytes) { fs.mkdirSync(path.dirname(file), { recursive: true }); if (fs.existsSync(file)) { if (sha(fs.readFileSync(file)) !== sha(bytes)) throw new StudioError('E_CHECK_FAILED', `${path.basename(file)} exists with other content`); return; } fs.writeFileSync(file, bytes, { flag: 'wx' }); fs.chmodSync(file, 0o444); }
function writeJson(file, v) { fs.mkdirSync(path.dirname(file), { recursive: true }); const t = `${JSON.stringify(v, null, 1)}\n`; const tmp = `${file}.tmp-${process.pid}`; fs.writeFileSync(tmp, t); fs.renameSync(tmp, file); return sha(t); }
/** The current version of a set (its provenance record) and the original's image. */
function setVersion(home, project, name, version) {
  const prov = readJson(path.join(setDir(home, project, name), 'provenance.json'), `asset set ${name}`);
  const v = version ? prov.versions.find((x) => x.version === version) : prov.versions.find((x) => x.version === prov.current) ?? prov.versions.at(-1);
  if (!v) throw new StudioError('E_PATH', `asset set ${name} has no version ${version}`);
  const orig = path.join(store(home, project), 'originals', `${v.sha256}.png`);
  const bytes = fs.readFileSync(orig); if (sha(bytes) !== v.sha256) throw new StudioError('E_CHECK_FAILED', `the original of ${name} v${v.version} changed after import`);
  return { prov, v, img: decodePng(bytes), dir: setDir(home, project, name) };
}
/** A per-game asset spec: the adapter's `assets.json` when the project has one (cells by name, gates). */
function projectSpec(project, repo = REPO_ROOT) {
  const root = repo ?? REPO_ROOT;
  const f = project === 'gamo-studio-reference-sandbox' ? path.join(root, 'gamo-studio', 'reference', 'adapter', 'assets.json') : path.join(root, 'gamo-studio', 'adapters', project, 'assets.json');
  return fs.existsSync(f) ? JSON.parse(fs.readFileSync(f, 'utf8')) : null;
}

export function register(reg) {
  const common = { capability: 'assets', stateful: false, session: 'none', errors: ['E_SCHEMA', 'E_PATH', 'E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_REVISION'] };

  reg.register({ ...common, id: 'asset.inspect', version: '1.0.0', summary: 'Measure a PNG from its pixels: size, real alpha or an opaque paper background, and per cell the content box, transparent margins, islands and edge fringe; never writes',
    side_effect: 'read', timeout_ms: 30000, idempotent: true,
    input: obj({ path: PATH, grid: GRID, rects: RECTS }, ['path']),
    output: { type: 'object', required: ['sha256', 'width_px', 'height_px', 'alpha'], properties: { sha256: { type: 'string' }, width_px: { type: 'integer', 'x-unit': 'pixels' }, height_px: { type: 'integer', 'x-unit': 'pixels' }, alpha: { type: 'object' }, paper: { type: ['object', 'null'] }, cells: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { path: 'quadrillion-corn/assets/art/gridpack/02_tool_icons.png', grid: { cols: 4, rows: 3, cell: [128, 128] } } }],
  }, (inp, ctx) => {
    const f = sourceFile(inp.path, homeOf(ctx)); const bytes = fs.readFileSync(f); const img = decodePng(bytes);
    const rects = inp.rects ? inp.rects.map((r) => ({ name: r.name, rect: checkRect(r.name, r.rect, img) })) : inp.grid ? gridRects(inp.grid, img).map((c) => ({ name: `r${c.row}c${c.col}`, rect: c.rect })) : [];
    return { path: rel(f, homeOf(ctx)), sha256: sha(bytes), width_px: img.w, height_px: img.h, alpha: alphaStats(img), paper: paperBackground(img),
      cells: rects.map((c) => { const m = margins(img, c.rect); const isl = islands(img, c.rect); return { name: c.name, rect: c.rect, content: m?.content ?? null, margins: m ? { left: m.left, top: m.top, right: m.right, bottom: m.bottom } : null, islands: isl.length, fringe: fringe(img, c.rect).ratio }; }) };
  });

  reg.register({ ...common, id: 'asset.import', version: '1.0.0', summary: 'Import a PNG into the Studio asset store: the original kept once, content-addressed and read-only, with licence, author, origin, tags and version',
    side_effect: 'capture', timeout_ms: 30000, idempotent: true,
    input: obj({ project: PROJECT, name: NAME, path: PATH, license: { type: 'string', minLength: 2, maxLength: 120, pattern: '\\S.*\\S', description: 'the licence the asset is used under (e.g. CC0, owner-supplied); required, not blank' },
      author: { type: 'string', maxLength: 120 }, origin: { type: 'string', maxLength: 300, description: 'where it came from (a URL, a pack, a commission)' }, tags: TAGS }, ['project', 'name', 'path', 'license']),
    output: { type: 'object', required: ['name', 'version', 'sha256'], properties: { name: { type: 'string' }, version: { type: 'integer', 'x-unit': 'versions' }, sha256: { type: 'string' }, new_version: { type: 'boolean' }, alpha: { type: 'object' }, paper: { type: ['object', 'null'] } } },
    examples: [{ input: { project: 'quadrillion-corn', name: 'tool-icons', path: 'quadrillion-corn/assets/art/gridpack/02_tool_icons.png', license: 'owner-supplied', origin: 'QC_GridPack_v03.zip' } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const f = sourceFile(inp.path, home); const bytes = fs.readFileSync(f); const h = sha(bytes); const img = decodePng(bytes);
    writeOnce(confined(home, path.join(store(home, inp.project), 'originals', `${h}.png`)), bytes);   // checked before writing (delta D9)
    const pf = path.join(setDir(home, inp.project, inp.name), 'provenance.json');
    const prov = fs.existsSync(pf) ? JSON.parse(fs.readFileSync(pf, 'utf8')) : { name: inp.name, project: inp.project, versions: [] };
    // the same bytes are the same version, also after a revert (A, B, A is v1 again: Step 15 review D11); a licence is
    // never dropped silently: the same bytes under another licence are refused
    const seen = prov.versions.find((x) => x.sha256 === h);
    if (seen && seen.license !== inp.license.trim()) throw new StudioError('E_CHECK_FAILED', `${inp.name} v${seen.version} has these bytes under the licence "${seen.license}", not "${inp.license.trim()}"`, { version: seen.version, license: seen.license });
    const last = prov.versions.at(-1); const fresh = !seen;
    if (fresh) prov.versions.push({ version: (last?.version ?? 0) + 1, sha256: h, source: rel(f, home), license: inp.license.trim(), author: inp.author ?? null, origin: inp.origin ?? null, tags: inp.tags ?? [], imported_at: now(), size: [img.w, img.h], alpha: alphaStats(img), paper: paperBackground(img) });
    const v = seen ?? prov.versions.at(-1); prov.current = v.version;
    writeJson(pf, prov);
    return { name: inp.name, version: v.version, sha256: h, new_version: fresh, alpha: v.alpha, paper: v.paper };
  });

  reg.register({ ...common, id: 'asset.slice', version: '1.0.0', summary: 'Cut an imported asset into cells (a fixed grid, named rects or a manifest), optionally cutting detached islands away; deterministic PNGs with source rects',
    side_effect: 'capture', timeout_ms: 60000, cancellable: false, idempotent: true,
    input: obj({ project: PROJECT, name: NAME, version: { type: 'integer', minimum: 1, 'x-unit': 'versions' }, grid: GRID, rects: RECTS,
      manifest: { ...PATH, description: 'a manifest JSON whose sprites[] carry id (or name) and rect (Corn GridPack and Studio atlas files)' },
      names: { type: 'array', maxItems: 4096, items: NAME, description: 'names for grid cells, row by row' },
      drop_islands_below: { type: 'number', minimum: 0, maximum: 1, 'x-unit': 'ratio', description: 'cut away detached islands smaller than this share of the body (FX, sparks)' } }, ['project', 'name']),
    output: { type: 'object', required: ['cells', 'slice_sha256'], properties: { cells: { type: 'array', items: { type: 'object' } }, slice_sha256: { type: 'string' }, version: { type: 'integer', 'x-unit': 'versions' } } },
    examples: [{ input: { project: 'quadrillion-corn', name: 'tool-icons', grid: { cols: 4, rows: 3, cell: [128, 128] } } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const { v, img, dir } = setVersion(home, inp.project, inp.name, inp.version);
    let rects;
    if (inp.manifest) {
      const m = readJson(sourceFile(inp.manifest, home, '.json'), `manifest ${inp.manifest}`); const list = Array.isArray(m.sprites) ? m.sprites : Object.entries(m.sprites ?? {}).map(([k, s]) => ({ name: k, ...s }));
      rects = list.map((s) => ({ name: String(s.id ?? s.name), rect: s.rect }));
      for (const [i, r] of rects.entries()) if (r.name === 'undefined' || r.name === 'null') throw new StudioError('E_SCHEMA', `manifest sprite ${i} has no id or name`);
    } else if (inp.rects) rects = inp.rects;
    else if (inp.grid) rects = gridRects(inp.grid, img).map((c, i) => ({ name: inp.names?.[i] ?? `r${c.row}c${c.col}`, rect: c.rect }));
    else throw new StudioError('E_SCHEMA', 'give grid, rects or manifest');
    const names = new Set();
    for (const c of rects) {
      if (!/^[a-z0-9][a-z0-9._-]{0,63}$/i.test(c.name)) throw new StudioError('E_SCHEMA', `bad cell name ${c.name}`);
      if (names.has(c.name)) throw new StudioError('E_SCHEMA', `two cells are named ${c.name}`); names.add(c.name);
      checkRect(`cell ${c.name}`, c.rect, img);
    }
    const out = confined(home, path.join(dir, `v${v.version}`, 'cells')); fs.mkdirSync(out, { recursive: true });
    // a new slice replaces the old one whole: cells it does not name are removed (their validation went with them)
    for (const f of fs.readdirSync(out)) if (f.endsWith('.png') && !names.has(f.slice(0, -4))) { fs.chmodSync(path.join(out, f), 0o644); fs.unlinkSync(path.join(out, f)); }
    const cells = [];
    for (const c of rects) {
      const cell = crop(img, c.rect); const dropped = inp.drop_islands_below ? dropIslands(cell, inp.drop_islands_below) : [];
      const png = encodePng(cell); const file = path.join(out, `${c.name}.png`);
      if (fs.existsSync(file) && sha(fs.readFileSync(file)) !== sha(png)) { fs.chmodSync(file, 0o644); fs.unlinkSync(file); }
      writeOnce(file, png);
      cells.push({ name: c.name, source_rect: c.rect, sha256: sha(png), dropped_islands: dropped.map((d) => ({ pixels: d.pixels, rect: d.rect })) });
    }
    const slice = { set: inp.name, version: v.version, source_sha256: v.sha256, drop_islands_below: inp.drop_islands_below ?? null, cells };
    const s = writeJson(path.join(dir, `v${v.version}`, 'slice.json'), slice);
    return { version: v.version, cells, slice_sha256: s };
  });

  reg.register({ ...common, id: 'asset.validate', version: '1.0.0', summary: 'Check sliced cells against a cell spec: margins, body size, anchor, islands, fringe, overlap, opaque paper; write the accepted and rejected candidates with reasons',
    side_effect: 'capture', timeout_ms: 60000, cancellable: false, idempotent: true,
    input: obj({ project: PROJECT, name: NAME, version: { type: 'integer', minimum: 1, 'x-unit': 'versions' }, cell: { type: 'string', pattern: '^[a-z0-9_-]{1,64}$', description: 'a cell kind of the project\'s assets.json' }, spec: CELLSPEC }, ['project', 'name']),
    output: { type: 'object', required: ['accepted', 'rejected'], properties: { accepted: { type: 'array', items: { type: 'string' } }, rejected: { type: 'array', items: { type: 'object' } }, sheet: { type: 'object' }, report: { type: 'string' }, spec: { type: 'object' } } },
    examples: [{ input: { project: 'quadrillion-corn', name: 'tool-icons', spec: { min_margin: 6 } } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const { v, img, dir } = setVersion(home, inp.project, inp.name, inp.version);
    const slice = readJson(path.join(dir, `v${v.version}`, 'slice.json'), `a slice of ${inp.name} v${v.version} (asset.slice first)`);
    const ps = projectSpec(inp.project); const cellSpec = { ...(ps?.gates ?? {}), ...(inp.cell ? ps?.cells?.[inp.cell] ?? {} : {}), ...(inp.spec ?? {}) };
    if (inp.cell && !ps?.cells?.[inp.cell]) throw new StudioError('E_SCHEMA', `the project's asset spec has no cell kind ${inp.cell}`);
    const paper = cellSpec.opaque ? null : paperBackground(img); const accepted = []; const rejected = [];
    for (const c of slice.cells) {
      const cellImg = decodePng(fs.readFileSync(path.join(dir, `v${v.version}`, 'cells', `${c.name}.png`)));
      const r = checkCell(cellImg, [0, 0, cellImg.w, cellImg.h], cellSpec, { source: img, sourceRect: c.source_rect });
      if (paper) r.problems.unshift({ code: 'opaque_background', detail: `the sheet has no real alpha: a flat ${paper.colour.join(',')} background (paper) under every cell` });
      if (r.problems.length) rejected.push({ name: c.name, problems: r.problems, measured: r.measured }); else accepted.push(c.name);
    }
    const sliceSha = sha(fs.readFileSync(path.join(dir, `v${v.version}`, 'slice.json')));
    const report = { set: inp.name, version: v.version, source_sha256: v.sha256, slice_sha256: sliceSha, spec: cellSpec, sheet: { paper, alpha: alphaStats(img) }, accepted, rejected, validated_at: now() };
    writeJson(path.join(dir, `v${v.version}`, 'report.json'), report);
    return { accepted, rejected, sheet: report.sheet, spec: cellSpec, report: rel(path.join(dir, `v${v.version}`, 'report.json'), home) };
  });

  reg.register({ ...common, id: 'asset.pack', version: '1.0.0', summary: 'Pack the accepted cells into atlas pages, deterministically (padding, extrusion, page limit), with each sprite\'s page, rect and source hash and rect',
    side_effect: 'capture', timeout_ms: 120000, cancellable: false, idempotent: true,
    input: obj({ project: PROJECT, name: NAME, version: { type: 'integer', minimum: 1, 'x-unit': 'versions' }, padding: { type: 'integer', minimum: 0, maximum: 64, 'x-unit': 'pixels' }, extrude: { type: 'integer', minimum: 0, maximum: 16, 'x-unit': 'pixels' },
      max_page: { type: 'integer', minimum: 64, maximum: 8192, 'x-unit': 'pixels' }, power_of_two: { type: 'boolean' }, include_rejected: { type: 'boolean', description: 'pack rejected cells too (they stay listed as rejected)' } }, ['project', 'name']),
    output: { type: 'object', required: ['pages', 'sprites', 'atlas_sha256'], properties: { pages: { type: 'array', items: { type: 'object' } }, sprites: { type: 'object' }, atlas_sha256: { type: 'string' }, safe_mip_levels: { type: 'integer', 'x-unit': 'levels' }, excluded: { type: 'array', items: { type: 'string' } } } },
    examples: [{ input: { project: 'quadrillion-corn', name: 'tool-icons', padding: 4, extrude: 1 } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const { v, dir } = setVersion(home, inp.project, inp.name, inp.version);
    const slice = readJson(path.join(dir, `v${v.version}`, 'slice.json'), 'a slice (asset.slice first)');
    const report = readJson(path.join(dir, `v${v.version}`, 'report.json'), 'a validation report (asset.validate first)');
    // the report must be of this slice: a slice made after it was never validated (Step 15 review D1)
    const sliceSha = sha(fs.readFileSync(path.join(dir, `v${v.version}`, 'slice.json')));
    if (report.slice_sha256 !== sliceSha) throw new StudioError('E_CHECK_FAILED', `the cells were sliced again after the last validation: asset.validate them first`, { report_slice: report.slice_sha256 ?? null, slice: sliceSha });
    const valid = new Set([...report.accepted, ...report.rejected.map((r) => r.name)]);
    if (!slice.cells.every((c) => valid.has(c.name))) throw new StudioError('E_CHECK_FAILED', 'the validation does not cover every cell of the slice');
    const rejected = new Set(report.rejected.map((r) => r.name));
    // each cell is the one sliced and validated: a cell file changed since is refused, never packed under the slice's
    // hash (Step 15 delta D11)
    for (const c of slice.cells) {
      const f = path.join(dir, `v${v.version}`, 'cells', `${c.name}.png`);
      if (!fs.existsSync(f) || sha(fs.readFileSync(f)) !== c.sha256) throw new StudioError('E_CHECK_FAILED', `cell ${c.name} changed after it was sliced: asset.slice and asset.validate again`, { cell: c.name });
    }
    const use = slice.cells.filter((c) => inp.include_rejected || !rejected.has(c.name));
    if (!use.length) throw new StudioError('E_SCHEMA', 'no accepted cell to pack');
    const padding = inp.padding ?? 2; const extrude = inp.extrude ?? 0;
    const pages = pack(use.map((c) => ({ name: c.name, img: decodePng(fs.readFileSync(path.join(dir, `v${v.version}`, 'cells', `${c.name}.png`))) })), { padding, extrude, max_page: inp.max_page ?? 2048, power_of_two: inp.power_of_two ?? true });
    const out = confined(home, path.join(dir, `v${v.version}`, 'atlas')); fs.mkdirSync(out, { recursive: true });   // checked before writing (delta D9)
    const sprites = {}; const pageInfo = [];
    for (const p of pages) {
      const png = encodePng(p.img); const file = path.join(out, `${inp.name}-${p.index}.png`);
      if (fs.existsSync(file)) { fs.chmodSync(file, 0o644); fs.unlinkSync(file); }
      writeOnce(file, png); pageInfo.push({ file: path.basename(file), sha256: sha(png), size: [p.width, p.height] });
      for (const s of p.sprites) { const c = slice.cells.find((x) => x.name === s.name); sprites[s.name] = { page: p.index, rect: s.rect, source: { sha256: v.sha256, rect: c.source_rect }, rejected: rejected.has(s.name) }; }
    }
    // pages of an earlier pack that this one no longer has are removed: an atlas folder holds its atlas only (delta D11)
    const keep = new Set(pageInfo.map((p) => p.file));
    for (const f of fs.readdirSync(out)) if (/\.png$/.test(f) && !keep.has(f)) { fs.chmodSync(path.join(out, f), 0o644); fs.unlinkSync(path.join(out, f)); }
    const atlas = { set: inp.name, version: v.version, slice_sha256: sliceSha, padding, extrude, max_page: inp.max_page ?? 2048, safe_mip_levels: safeMipLevels(padding, extrude), pages: pageInfo, sprites };
    const h = writeJson(path.join(out, 'atlas.json'), atlas);
    return { pages: pageInfo, sprites, atlas_sha256: h, safe_mip_levels: atlas.safe_mip_levels, excluded: slice.cells.filter((c) => !use.includes(c)).map((c) => c.name) };
  });

  reg.register({ ...common, id: 'asset.export', version: '2.0.0', summary: 'Export a packed atlas with Godot import settings into Studio\'s folder and import it with Godot in a scratch project as proof; never into a game\'s folder',
    side_effect: 'capture', timeout_ms: 300000, cancellable: false, idempotent: true, errors: [...common.errors, 'E_RUNTIME'],
    input: obj({ project: PROJECT, name: NAME, version: { type: 'integer', minimum: 1, 'x-unit': 'versions' }, mipmaps: { type: 'boolean' } }, ['project', 'name']),   // `filter` is drawing state (CanvasItem), not import: it did nothing and was removed (delta D11)
    output: { type: 'object', required: ['dir', 'imported'], properties: { dir: { type: 'string' }, imported: { type: 'boolean' }, files: { type: 'array', items: { type: 'object' } }, import_log: { type: 'string' } } },
    examples: [{ input: { project: 'quadrillion-corn', name: 'tool-icons', mipmaps: true } }],
  }, async (inp, ctx) => {
    const home = homeOf(ctx); const { v, dir } = setVersion(home, inp.project, inp.name, inp.version);
    const atlas = readJson(path.join(dir, `v${v.version}`, 'atlas', 'atlas.json'), 'an atlas (asset.pack first)');
    if (!ctx.sessions?.importScratch) throw new StudioError('E_UNSUPPORTED', 'asset.export runs Godot\'s importer through the gateway: start it with `gstudio daemon.start`');
    const run = createRun({ kind: 'asset', home, templates: false, meta: { command: 'asset.export', project: inp.project, set: inp.name } });
    try {
    const proj = path.join(run.artifacts, 'import-check'); const out = path.join(proj, 'atlas'); fs.mkdirSync(out, { recursive: true });
    fs.writeFileSync(path.join(proj, 'project.godot'), 'config_version=5\n\n[application]\n\nconfig/name="gamo-studio-asset-import-check"\n');
    const mip = inp.mipmaps ?? true; const files = [];
    for (const p of atlas.pages) {
      fs.copyFileSync(path.join(dir, `v${v.version}`, 'atlas', p.file), path.join(out, p.file));
      // lossless, mipmaps as asked; the settings a game commits beside the PNG (root AGENTS: .import files are reproducible settings)
      fs.writeFileSync(path.join(out, `${p.file}.import`), `[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://atlas/${p.file}"\n\n[params]\n\ncompress/mode=0\ncompress/high_quality=false\ncompress/lossy_quality=0.7\nmipmaps/generate=${mip}\nmipmaps/limit=-1\nprocess/fix_alpha_border=true\nprocess/premult_alpha=false\nprocess/size_limit=0\ndetect_3d/compress_to=0\n`);
      files.push({ file: p.file, sha256: p.sha256 });
    }
    fs.copyFileSync(path.join(dir, `v${v.version}`, 'atlas', 'atlas.json'), path.join(out, 'atlas.json'));
    const imp = await ctx.sessions.importScratch(run, proj);
    const importedDir = path.join(proj, '.godot', 'imported');
    const imported = imp.ok && fs.existsSync(importedDir) && atlas.pages.every((p) => fs.readdirSync(importedDir).some((f) => f.startsWith(p.file) && f.endsWith('.ctex')));
    if (!imported) throw new StudioError('E_RUNTIME', `Godot did not import the atlas: ${imp.first_error ?? `exit ${imp.exit_code}`}`, { log: rel(imp.log, home) });
    return withMeta({ dir: rel(out, home), imported, files, import_log: rel(imp.log, home), mipmaps: mip }, { run: run.id, artifacts: files.map((f) => describeArtifact(path.join(out, f.file), { runDir: run.dir, runId: run.id, kind: 'atlas' })) });
    } finally { finishRun(run.dir); }   // finished whatever happened (Step 15 review D10)
  });

  reg.register({ ...common, id: 'asset.preview', version: '1.0.0', stateful: true, session: 'required', summary: 'Draw a packed sprite in a rendered session at the project\'s draw scale and check the picture: content where and as large as the spec says, transparent margins unchanged',
    side_effect: 'capture', timeout_ms: 60000, cancellable: false, idempotent: false, errors: [...common.errors, 'E_SESSION', 'E_RUNTIME'],
    input: obj({ session: { type: 'string', pattern: '^session-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$' }, project: PROJECT, name: NAME, version: { type: 'integer', minimum: 1, 'x-unit': 'versions' }, sprite: NAME,
      scale: { type: 'number', minimum: 0.05, maximum: 16, 'x-unit': 'ratio', description: 'default: the project\'s draw scale (assets.json), else 1' }, position: { type: 'array', minItems: 2, maxItems: 2, items: { type: 'number', 'x-unit': 'canvas pixels' } }, mipmaps: { type: 'boolean' } }, ['session', 'project', 'name', 'sprite']),
    output: { type: 'object', required: ['match', 'margins_transparent'], properties: { match: { type: 'boolean' }, margins_transparent: { type: 'boolean' }, expected: { type: 'array', items: { type: 'number', 'x-unit': 'image pixels' } }, measured: { type: ['array', 'null'], items: { type: 'number', 'x-unit': 'image pixels' } },
      changed_in_margin: { type: 'integer', 'x-unit': 'pixels' }, scale: { type: 'number', 'x-unit': 'ratio' }, before: { type: 'string' }, after: { type: 'string' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', project: 'gamo-studio-reference-sandbox', name: 'icons', sprite: 'hand', position: [300, 60] } }],
  }, async (inp, ctx) => {
    const home = homeOf(ctx); const { v, dir } = setVersion(home, inp.project, inp.name, inp.version);
    const atlas = readJson(path.join(dir, `v${v.version}`, 'atlas', 'atlas.json'), 'an atlas (asset.pack first)'); const s = atlas.sprites[inp.sprite];
    if (!s) throw new StudioError('E_SCHEMA', `the atlas has no sprite ${inp.sprite}`);
    const cell = decodePng(fs.readFileSync(path.join(dir, `v${v.version}`, 'cells', `${inp.sprite}.png`))); const m = margins(cell, [0, 0, cell.w, cell.h]);
    if (!m) throw new StudioError('E_SCHEMA', `sprite ${inp.sprite} is empty`);
    const scale = drawScaleFor(inp.scale, projectSpec(inp.project, ctx.repo)); const at = inp.position ?? [300, 60];
    const shot = async () => { const e = await ctx.invoke('capture.screenshot', { session: inp.session, scenario: `asset preview ${inp.name} ${inp.sprite}` }); if (!e.ok) throw new StudioError(e.error.code, `capture: ${e.error.message}`, e.error.details); return e.result; };
    const port = ctx.sessions; const runDir = port.runDir(inp.session);
    const before = await shot();
    const page = path.join(dir, `v${v.version}`, 'atlas', atlas.pages[s.page].file);
    let pv; let after;
    try {
      const r = await port.request(inp.session, 'preview.sprite', { file: page, region: s.rect, scale, position: at, mipmaps: inp.mipmaps ?? true }, { mutation: true });
      pv = r.result ?? r; after = await shot();
    } finally { await port.request(inp.session, 'preview.clear', {}, { mutation: true }).catch(() => {}); }   // never left on screen (delta D5)
    const A = decodePng(fs.readFileSync(path.join(runDir, before.path))); const B = decodePng(fs.readFileSync(path.join(runDir, after.path)));
    const st = pv.stretch[0]; const [dx, dy, dw, dh] = pv.drawn_rect;
    // where the content must be: the ASKED position (canvas) and the content's offset and size in the cell, times the
    // draw scale and the window's stretch — never the runner's own report of where it drew (Step 15 review D5)
    const expected = [at[0] * st + m.left * scale * st, at[1] * st + m.top * scale * st, m.content[2] * scale * st, m.content[3] * scale * st];
    let x0 = Infinity; let y0 = Infinity; let x1 = -1; let y1 = -1; let marginChanged = 0;
    const inContent = (x, y) => x >= expected[0] - 1.5 && x < expected[0] + expected[2] + 1.5 && y >= expected[1] - 1.5 && y < expected[1] + expected[3] + 1.5;
    const sx0 = Math.min(dx, at[0] * st) - 2; const sy0 = Math.min(dy, at[1] * st) - 2; const sx1 = Math.max(dx + dw, (at[0] + cell.w * scale) * st) + 2; const sy1 = Math.max(dy + dh, (at[1] + cell.h * scale) * st) + 2;
    for (let y = Math.max(0, Math.floor(sy0)); y < Math.min(A.h, Math.ceil(sy1)); y++) for (let x = Math.max(0, Math.floor(sx0)); x < Math.min(A.w, Math.ceil(sx1)); x++) {
      const o = (y * A.w + x) * 4; const diff = Math.abs(A.px[o] - B.px[o]) + Math.abs(A.px[o + 1] - B.px[o + 1]) + Math.abs(A.px[o + 2] - B.px[o + 2]);
      if (diff > 6) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; if (!inContent(x, y)) marginChanged++; }
    }
    const measured = x1 < 0 ? null : [x0, y0, x1 - x0 + 1, y1 - y0 + 1];
    const near = (a, b, t) => Math.abs(a - b) <= t;
    const match = !!measured && near(measured[0], expected[0], 2) && near(measured[1], expected[1], 2) && near(measured[2], expected[2], 3) && near(measured[3], expected[3], 3);
    return withMeta({ match, margins_transparent: marginChanged === 0, changed_in_margin: marginChanged, expected: expected.map((x) => Number(x.toFixed(2))), measured, scale, before: before.path, after: after.path },
      { session: inp.session, artifacts: [] });
  });

  reg.register({ ...common, id: 'asset.list', version: '1.0.0', summary: 'The asset sets of a project: versions with licence and provenance, and whether each was sliced, validated and packed',
    side_effect: 'read', timeout_ms: 10000, idempotent: true,
    input: obj({ project: PROJECT }, ['project']),
    output: { type: 'object', required: ['sets'], properties: { sets: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: 'quadrillion-corn' } }],
  }, (inp, ctx) => {
    const st = store(homeOf(ctx), inp.project, { create: false }); if (!st) return { sets: [] };
    const d = path.join(st, 'sets'); if (!fs.existsSync(d)) return { sets: [] };
    return { sets: fs.readdirSync(d).sort().map((name) => {
      // a folder that is a link, or has no provenance, is listed as unusable — never read through or skipped silently
      if (fs.lstatSync(path.join(d, name)).isSymbolicLink()) return { name, status: 'unusable', reason: 'a link (the store never follows one)', versions: [] };
      if (!fs.existsSync(path.join(d, name, 'provenance.json'))) return { name, status: 'unusable', reason: 'no provenance.json', versions: [] };
      const prov = readJson(path.join(d, name, 'provenance.json'), name);
      return { name, status: 'ok', current: prov.current ?? prov.versions.at(-1)?.version ?? null, versions: prov.versions.map((v) => { const vd = path.join(d, name, `v${v.version}`); const rep = fs.existsSync(path.join(vd, 'report.json')) ? JSON.parse(fs.readFileSync(path.join(vd, 'report.json'), 'utf8')) : null;
        return { version: v.version, sha256: v.sha256, license: v.license, origin: v.origin, source: v.source, sliced: fs.existsSync(path.join(vd, 'slice.json')), accepted: rep?.accepted.length ?? null, rejected: rep?.rejected.length ?? null, packed: fs.existsSync(path.join(vd, 'atlas', 'atlas.json')),
          // an atlas packed from an earlier slice is stale: the cells were sliced again since (delta D1 remainder)
          atlas: !fs.existsSync(path.join(vd, 'atlas', 'atlas.json')) ? null : (() => { const at = JSON.parse(fs.readFileSync(path.join(vd, 'atlas', 'atlas.json'), 'utf8')); const cur = fs.existsSync(path.join(vd, 'slice.json')) ? sha(fs.readFileSync(path.join(vd, 'slice.json'))) : null; return at.slice_sha256 && at.slice_sha256 === cur ? 'current' : 'stale'; })() }; }) };
    }) };
  });
}
