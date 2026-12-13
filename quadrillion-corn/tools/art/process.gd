extends SceneTree
## Slices, keys, normalises and packs the supplied sheets into runtime atlases.
## Deterministic: same sources + same spec.json -> byte-identical atlases.
##   godot --headless --path quadrillion-corn --script res://tools/art/process.gd
## Reads tools/art/spec.json (the one source of numbers), writes assets/art/*.png
## and assets/art/manifest.json. Sources are never modified.

const Keying = preload("res://tools/art/keying.gd")
const Tilelib = preload("res://tools/art/tilelib.gd")

var spec: Dictionary
var manifest := {"version": 1, "sprites": {}, "animations": {}, "atlases": {}, "source_report": {}, "notes": []}
var failures: Array = []


func _initialize() -> void:
	spec = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/spec.json"))
	for key in ["character", "corn", "props"]:
		var src: Dictionary = spec["sources"][key]
		var sha: String = FileAccess.get_sha256(_abs(src["file"]))
		if sha != src["sha256"]:
			_fail("source %s changed: sha256 %s != spec %s" % [src["file"], sha, src["sha256"]])
	if failures.is_empty():
		_character()
		_corn()
		_props_and_tiles()
		_placeholder_ground()
		_write_manifest()
	for f in failures:
		printerr("PROCESS FAIL: ", f)
	print("process: %d sprites, %d failures" % [manifest["sprites"].size(), failures.size()])
	quit(1 if failures.size() > 0 else 0)


func _abs(res_rel: String) -> String:
	return ProjectSettings.globalize_path("res://" + res_rel)


func _fail(msg: String) -> void:
	failures.append(msg)


func _load(rel: String) -> Image:
	var img := Image.load_from_file(_abs(rel))
	img.convert(Image.FORMAT_RGBA8)
	return img


func _cell_rect(grid: Dictionary, col: int, row: int) -> Rect2i:
	var xs: Array = grid["lines_x"]
	var ys: Array = grid["lines_y"]
	var inset: int = int(grid["inset"])
	var x0: int = int(ceil(float(xs[col]))) + inset
	var x1: int = int(floor(float(xs[col + 1]))) - inset
	var y0: int = int(ceil(float(ys[row]))) + inset
	var y1: int = int(floor(float(ys[row + 1]))) - inset
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


## One cell of a paper sheet -> keyed RGBA with only its body parts. Returns
## {"rgba", "w", "h", "bbox", "dropped"}.
func _key_cell(sheet: Image, rect: Rect2i, min_share: float, largest_only: bool) -> Dictionary:
	var region: Image = sheet.get_region(rect)
	var w: int = region.get_width()
	var h: int = region.get_height()
	var px: PackedByteArray = region.get_data()
	var bg: PackedByteArray = Keying.background_mask(px, w, h)
	var keyed: PackedByteArray = Keying.key(px, w, h, bg)
	var share: float = 1.0 if largest_only else min_share
	var parts: Dictionary = Keying.keep_bodies(keyed, w, h, share if largest_only else min_share)
	var rgba: PackedByteArray = Keying.bleed_color(parts["rgba"], w, h, 6)
	return {"rgba": rgba, "w": w, "h": h, "bbox": Keying.bbox(rgba, w, h), "dropped": parts["dropped"]}


func _image(rgba: PackedByteArray, w: int, h: int) -> Image:
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)


## Centroid x of the alpha > 128 pixels in a horizontal band of the bbox.
func _band_x(c: Dictionary, from_frac: float, to_frac: float) -> float:
	var bb: Rect2i = c["bbox"]
	var rgba: PackedByteArray = c["rgba"]
	var w: int = c["w"]
	var y0: int = bb.position.y + int(float(bb.size.y) * from_frac)
	var y1: int = bb.position.y + int(float(bb.size.y) * to_frac)
	var sum: float = 0.0
	var n: int = 0
	for y in range(y0, y1):
		for x in range(bb.position.x, bb.end.x):
			if rgba[(y * w + x) * 4 + 3] > 128:
				sum += float(x)
				n += 1
	return sum / float(maxi(n, 1))


func _median(values: Array) -> float:
	var v: Array = values.duplicate()
	v.sort()
	return float(v[v.size() / 2])


## Places a keyed cell into `canvas`: one uniform scale, then translated so the
## root (feet) lands on the cell anchor. Returns the placed content rect.
func _place(canvas: Image, c: Dictionary, scale: float, root: Vector2, cell_origin: Vector2i, anchor: Vector2i) -> Rect2i:
	var src: Image = _image(c["rgba"], c["w"], c["h"])
	var nw: int = int(round(float(c["w"]) * scale))
	var nh: int = int(round(float(c["h"]) * scale))
	src.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
	var dst := Vector2i(int(round(float(anchor.x) - root.x * scale)), int(round(float(anchor.y) - root.y * scale)))
	canvas.blend_rect(src, Rect2i(0, 0, nw, nh), cell_origin + dst)
	var bb: Rect2i = c["bbox"]
	return Rect2i(Vector2i(int(round(float(bb.position.x) * scale)), int(round(float(bb.position.y) * scale))) + dst,
		Vector2i(int(round(float(bb.size.x) * scale)), int(round(float(bb.size.y) * scale))))


func _character() -> void:
	var src: Dictionary = spec["sources"]["character"]
	var cell: Dictionary = spec["cells"]["character"]
	var size := Vector2i(int(cell["size"][0]), int(cell["size"][1]))
	var anchor := Vector2i(int(cell["anchor"][0]), int(cell["anchor"][1]))
	var sheet: Image = _load(src["file"])
	var cells: Array = []
	var anims: Dictionary = src["animations"]
	for aname in anims:
		var a: Dictionary = anims[aname]
		for f in int(a["frames"]):
			var c: Dictionary = _key_cell(sheet, _cell_rect(src["grid"], f, int(a["row"])), float(src["min_part_share"]), false)
			c["name"] = "char/%s_%d" % [aname, f]
			c["anim"] = aname
			c["col"] = f
			c["row"] = int(a["row"])
			c["root"] = Vector2(_band_x(c, 0.35, 0.65), float((c["bbox"] as Rect2i).end.y))
			cells.append(c)
	# One uniform scale for the whole sheet, from the idle frames: the same
	# character is the same size in every animation. Drift is reported per frame.
	var idle_h: Array = []
	for c in cells:
		if c["anim"] == src["scale_from"]:
			idle_h.append(float((c["bbox"] as Rect2i).size.y))
	var scale: float = float(cell["body_height"]) / _median(idle_h)
	var cols: int = 4
	var rows: int = 4
	var atlas := Image.create(size.x * cols, size.y * rows, false, Image.FORMAT_RGBA8)
	var heights: Dictionary = {}
	var roots: Dictionary = {}
	for c in cells:
		var origin := Vector2i(int(c["col"]) * size.x, int(c["row"]) * size.y)
		var rect: Rect2i = _place(atlas, c, scale, c["root"], origin, anchor)
		var bb: Rect2i = c["bbox"]
		var ratio: float = float(bb.size.y) / _median(idle_h)
		(heights as Dictionary)[c["name"]] = ratio
		manifest["sprites"][c["name"]] = {
			"atlas": "character", "rect": [origin.x, origin.y, size.x, size.y], "anchor": [anchor.x, anchor.y],
			"content": [rect.position.x + origin.x, rect.position.y + origin.y, rect.size.x, rect.size.y],
			"status": "supplied", "source": src["file"], "src_height_vs_idle": snappedf(ratio, 0.001),
			"dropped_parts": (c["dropped"] as Array).size(),
		}
		# Step 19: the chest-pocket landmark (cell texels) the view registers every frame on
		var lm: Dictionary = (src.get("chest_landmarks", {}) as Dictionary).get("frames", {})
		if lm.has(c["name"]):
			manifest["sprites"][c["name"]]["chest"] = [float(lm[c["name"]][0]), float(lm[c["name"]][1])]
		if rect.position.x < 2 or rect.position.y < 2 or rect.end.x > size.x - 2 or rect.end.y > size.y - 2:
			_fail("%s: content %s touches the cell edge (cell %s)" % [c["name"], rect, size])
		# the drawn content must be inside the cell where it was placed
		if rect.position.x + origin.x < origin.x or rect.end.y > size.y:
			_fail("%s: content outside cell" % c["name"])
	for aname in anims:
		manifest["animations"]["char/" + aname] = {
			"frames": range(int(anims[aname]["frames"])).map(func(i): return "char/%s_%d" % [aname, i]),
			"fps": anims[aname]["fps"], "loop": true,
		}
	manifest["atlases"]["character"] = {"file": "assets/art/character.png", "size": [atlas.get_width(), atlas.get_height()], "mipmaps": true, "filter": "linear_mipmap"}
	manifest["source_report"]["character"] = {"scale": snappedf(scale, 0.0001), "idle_median_height_src": _median(idle_h), "duplicate_poses": _duplicates(cells)}
	atlas.save_png(_abs("assets/art/character.png"))


## Pairs of frames whose silhouettes (alpha masks, aligned at their feet) overlap
## almost completely: a generated sheet often repeats a pose.
func _duplicates(cells: Array) -> Array:
	var dups: Array = []
	for i in cells.size():
		for j in range(i + 1, cells.size()):
			var a: Dictionary = cells[i]
			var b: Dictionary = cells[j]
			var ra: Vector2 = a["root"]
			var rb: Vector2 = b["root"]
			var inter: int = 0
			var uni: int = 0
			for y in range(0, a["h"], 2):
				for x in range(0, a["w"], 2):
					var bx: int = x - int(ra.x) + int(rb.x)
					var by: int = y - int(ra.y) + int(rb.y)
					var ia: bool = a["rgba"][(y * a["w"] + x) * 4 + 3] > 128
					var ib: bool = bx >= 0 and by >= 0 and bx < b["w"] and by < b["h"] and b["rgba"][(by * b["w"] + bx) * 4 + 3] > 128
					if ia and ib: inter += 1
					if ia or ib: uni += 1
			if uni > 0 and float(inter) / float(uni) > 0.97:
				dups.append([a["name"], b["name"], snappedf(float(inter) / float(uni), 0.001)])
	return dups


func _corn() -> void:
	var src: Dictionary = spec["sources"]["corn"]
	var cell: Dictionary = spec["cells"]["corn"]
	var size := Vector2i(int(cell["size"][0]), int(cell["size"][1]))
	var anchor := Vector2i(int(cell["anchor"][0]), int(cell["anchor"][1]))
	var sheet: Image = _load(src["file"])
	var frames: Array = src["frames"]
	var cells: Array = []
	for i in frames.size():
		var fname: String = frames[i]
		var c: Dictionary = _key_cell(sheet, _cell_rect(src["grid"], i % 4, i / 4), float(src["min_part_share"]), (src["largest_only"] as Array).has(fname))
		c["name"] = "corn/" + fname
		c["col"] = i % 4
		c["row"] = i / 4
		var bb: Rect2i = c["bbox"]
		# root: the middle of the dirt mound at the foot, i.e. the lowest band
		c["root"] = Vector2(_band_x(c, 0.88, 1.0), float(bb.end.y))
		cells.append(c)
	var base_h: Array = []
	for c in cells:
		if (src["scale_from"] as Array).has((c["name"] as String).substr(5)):
			base_h.append(float((c["bbox"] as Rect2i).size.y))
	var scale: float = float(cell["body_height"]) / _median(base_h)
	var atlas := Image.create(size.x * 4, size.y * 2, false, Image.FORMAT_RGBA8)
	for c in cells:
		var origin := Vector2i(int(c["col"]) * size.x, int(c["row"]) * size.y)
		var rect: Rect2i = _place(atlas, c, scale, c["root"], origin, anchor)
		manifest["sprites"][c["name"]] = {
			"atlas": "corn", "rect": [origin.x, origin.y, size.x, size.y], "anchor": [anchor.x, anchor.y],
			"content": [rect.position.x + origin.x, rect.position.y + origin.y, rect.size.x, rect.size.y],
			"status": "supplied", "source": src["file"], "dropped_parts": (c["dropped"] as Array).size(),
		}
		if rect.position.x < 1 or rect.position.y < 1 or rect.end.x > size.x - 1 or rect.end.y > size.y - 1:
			_fail("%s: content %s touches the cell edge (cell %s)" % [c["name"], rect, size])
	manifest["atlases"]["corn"] = {"file": "assets/art/corn.png", "size": [atlas.get_width(), atlas.get_height()], "mipmaps": true, "filter": "linear_mipmap"}
	manifest["source_report"]["corn"] = {"scale": snappedf(scale, 0.0001), "plant_median_height_src": _median(base_h)}
	atlas.save_png(_abs("assets/art/corn.png"))


# --- props and tiles ---------------------------------------------------------

## Alpha clean-up for the props sheet, which has real transparency but a yellow
## halo and a near-opaque (250) body: low alpha is dropped, high alpha is made
## opaque, and the colour of what is left at the edge comes from the body.
func _clean_alpha(px: PackedByteArray, w: int, h: int, min_alpha: int) -> PackedByteArray:
	var out: PackedByteArray = px.duplicate()
	for p in w * h:
		var a: int = px[p * 4 + 3]
		if a < min_alpha:
			out[p * 4 + 3] = 0
		elif a >= 240:
			out[p * 4 + 3] = 255
		else:
			out[p * 4 + 3] = int(clampf(float(a - min_alpha) / float(240 - min_alpha), 0.0, 1.0) * 255.0)
	out = Keying.decontaminate(out, w, h, 5)
	var parts: Dictionary = Keying.keep_bodies(out, w, h, 0.002)
	return parts["rgba"]


func _column_runs(rgba: PackedByteArray, w: int, y0: int, y1: int, min_gap: int) -> Array:
	var occupied := PackedByteArray()
	occupied.resize(w)
	for x in w:
		for y in range(y0, y1):
			if rgba[(y * w + x) * 4 + 3] > 24:
				occupied[x] = 1
				break
	var runs: Array = []
	var x: int = 0
	while x < w:
		if occupied[x] == 1:
			var s: int = x
			var gap: int = 0
			var last: int = x
			while x < w and gap < min_gap:
				if occupied[x] == 1:
					last = x
					gap = 0
				else:
					gap += 1
				x += 1
			runs.append(Vector2i(s, last))
		else:
			x += 1
	return runs


func _props_and_tiles() -> void:
	var src: Dictionary = spec["sources"]["props"]
	var sheet: Image = _load(src["file"])
	var w: int = sheet.get_width()
	var h: int = sheet.get_height()
	var rgba: PackedByteArray = _clean_alpha(sheet.get_data(), w, h, int(src["min_alpha"]))
	var split: int = int(src["split_y"])
	var pad: int = int(spec["cells"]["prop_padding"])
	# --- props: house, crate, tree, left to right ---
	var names: Array = ["house", "crate", "tree"]
	var runs: Array = _column_runs(rgba, w, 0, split, 24)
	if runs.size() != 3:
		_fail("props: expected 3 objects in the top band, found %d" % runs.size())
		return
	var packed: Array = []
	var shelf_w: int = 1024
	var x_cursor: int = pad
	var y_cursor: int = pad
	var row_h: int = 0
	var sprites: Array = []
	for i in 3:
		var run: Vector2i = runs[i]
		var region := Image.create(run.y - run.x + 1, split, false, Image.FORMAT_RGBA8)
		region.blit_rect(_image(rgba, w, h), Rect2i(run.x, 0, run.y - run.x + 1, split), Vector2i.ZERO)
		var rp: PackedByteArray = region.get_data()
		var bb: Rect2i = Keying.bbox(rp, region.get_width(), region.get_height())
		var crop: Image = region.get_region(bb)
		var s: float = float(src["prop_scale"][names[i]])
		crop.resize(int(round(crop.get_width() * s)), int(round(crop.get_height() * s)), Image.INTERPOLATE_LANCZOS)
		sprites.append({"name": names[i], "img": crop})
	for sp in sprites:
		var im: Image = sp["img"]
		if x_cursor + im.get_width() + pad > shelf_w:
			x_cursor = pad
			y_cursor += row_h + pad
			row_h = 0
		sp["pos"] = Vector2i(x_cursor, y_cursor)
		x_cursor += im.get_width() + pad
		row_h = maxi(row_h, im.get_height())
	var atlas_h: int = y_cursor + row_h + pad
	var atlas := Image.create(shelf_w, atlas_h, false, Image.FORMAT_RGBA8)
	for sp in sprites:
		var im: Image = sp["img"]
		var pos: Vector2i = sp["pos"]
		atlas.blend_rect(im, Rect2i(0, 0, im.get_width(), im.get_height()), pos)
		manifest["sprites"]["prop/" + sp["name"]] = {
			"atlas": "props", "rect": [pos.x, pos.y, im.get_width(), im.get_height()],
			# ground contact: the middle of the bottom edge of the baked grass base
			"anchor": [im.get_width() / 2, im.get_height() - 6],
			"content": [pos.x, pos.y, im.get_width(), im.get_height()],
			"status": "supplied", "source": src["file"],
			"note": "a small grass island is baked under the object; judged against the field in Step 04",
		}
	manifest["atlases"]["props"] = {"file": "assets/art/props.png", "size": [atlas.get_width(), atlas.get_height()], "mipmaps": true, "filter": "linear_mipmap"}
	atlas.save_png(_abs("assets/art/props.png"))
	# --- ground tiles: the bottom band ---
	var tiles: Array = src["tiles"]
	var truns: Array = _column_runs(rgba, w, split, h, 8)
	if truns.size() != tiles.size():
		_fail("tiles: expected %d, found %d runs" % [tiles.size(), truns.size()])
		return
	var tsize: int = int(spec["cells"]["ground"]["size"][0])
	var tpad: int = int(spec["cells"]["ground"]["padding"])
	var cellpx: int = tsize + tpad * 2
	var cols: int = 3
	var total: int = tiles.size() + (spec["placeholders"]["ground"] as Array).size()
	var rows: int = int(ceil(float(total) / float(cols)))
	var tatlas := Image.create(cols * cellpx, rows * cellpx, false, Image.FORMAT_RGBA8)
	var full: Image = _image(rgba, w, h)
	var resized: Array = []
	var meta: Array = []
	for i in tiles.size():
		var run: Vector2i = truns[i]
		var region: Image = full.get_region(Rect2i(run.x, split, run.y - run.x + 1, h - split))
		var bb: Rect2i = Keying.bbox(region.get_data(), region.get_width(), region.get_height())
		var inset: int = _solid_inset(region, bb)
		var sq: Rect2i = Rect2i(bb.position + Vector2i(inset, inset), bb.size - Vector2i(inset * 2, inset * 2))
		var side: int = mini(sq.size.x, sq.size.y)
		sq = Rect2i(sq.position + (sq.size - Vector2i(side, side)) / 2, Vector2i(side, side))
		var tile: Image = region.get_region(sq)
		tile.resize(tsize, tsize, Image.INTERPOLATE_LANCZOS)
		tile.convert(Image.FORMAT_RGBA8)
		resized.append(tile)
		meta.append({"side": sq.size, "inset": inset, "exits_before": {}})
	# Align every path exit to one canonical centre and width (the medians over all
	# exits): the supplied tiles were painted one by one and their paths jog by up
	# to ~20% of a tile where two meet. A fade-out displacement moves only the
	# stretch near the edge; the manifest records what was moved.
	var edges: Dictionary = src["tile_edges"]
	var centres: Array = []
	var widths: Array = []
	for i in tiles.size():
		for side in ["N", "E", "S", "W"]:
			if (edges[tiles[i]] as String).contains(side):
				var exit_runs: Array = Tilelib.path_runs(resized[i], side)
				if exit_runs.size() == 1:
					centres.append(float(exit_runs[0][0] + exit_runs[0][1]) * 0.5)
					widths.append(float(exit_runs[0][1] - exit_runs[0][0] + 1))
					meta[i]["exits_before"][side] = [exit_runs[0][0], exit_runs[0][1]]
				else:
					_fail("tile %s side %s: expected one path run, found %d" % [tiles[i], side, exit_runs.size()])
	var canon_c: float = _median(centres)
	var canon_w: float = _median(widths)
	manifest["source_report"]["ground"] = {"canonical_exit_centre": canon_c, "canonical_exit_width": canon_w, "exits": centres.size()}
	for i in tiles.size():
		var t: Image = resized[i]
		# two rounds, re-measuring each exit on the image as it is now: an exit
		# moved in round one can nudge its neighbour on the same tile
		for _round in 2:
			for side in meta[i]["exits_before"]:
				var cur: Array = Tilelib.path_runs(t, side)
				if cur.size() == 1:
					t = Tilelib.align_exit(t, side, cur[0], canon_c, canon_w, float(tsize) * 0.45)
		_put_tile(tatlas, t, i, cols, cellpx, tpad, tsize)
		manifest["sprites"]["ground/" + tiles[i]] = {
			"atlas": "ground", "rect": [(i % cols) * cellpx + tpad, (i / cols) * cellpx + tpad, tsize, tsize],
			"anchor": [tsize / 2, tsize / 2], "status": "supplied", "source": src["file"],
			"source_square_px": meta[i]["side"], "solid_inset_px": meta[i]["inset"],
			"exits_before_alignment": meta[i]["exits_before"],
			"note": "path exits aligned to a common centre and width (tools/art/tilelib.gd)",
		}
	manifest["atlases"]["ground"] = {"file": "assets/art/ground.png", "size": [tatlas.get_width(), tatlas.get_height()], "mipmaps": true, "filter": "linear_mipmap", "padding": tpad}
	manifest["_ground_atlas_cols"] = cols
	_ground_atlas = tatlas
	_ground_next = tiles.size()
	_ground_cols = cols
	_ground_cell = cellpx
	_ground_pad = tpad


var _ground_atlas: Image
var _ground_next: int = 0
var _ground_cols: int = 3
var _ground_cell: int = 0
var _ground_pad: int = 0


## The smallest inset (px) at which the whole border ring of the tile is opaque:
## the supplied tiles have ragged, semi-transparent corners that must not be tiled.
func _solid_inset(region: Image, bb: Rect2i) -> int:
	var rp: PackedByteArray = region.get_data()
	var rw: int = region.get_width()
	for inset in range(0, 60):
		var x0: int = bb.position.x + inset
		var y0: int = bb.position.y + inset
		var x1: int = bb.end.x - inset - 1
		var y1: int = bb.end.y - inset - 1
		var clean: bool = true
		for x in range(x0, x1 + 1):
			if rp[(y0 * rw + x) * 4 + 3] < 250 or rp[(y1 * rw + x) * 4 + 3] < 250:
				clean = false
				break
		if clean:
			for y in range(y0, y1 + 1):
				if rp[(y * rw + x0) * 4 + 3] < 250 or rp[(y * rw + x1) * 4 + 3] < 250:
					clean = false
					break
		if clean:
			return inset
	_fail("tile has no solid square within 60 px")
	return 0


## A tile into the ground atlas with `pad` px of edge extrusion on every side.
func _put_tile(atlas: Image, tile: Image, index: int, cols: int, cellpx: int, pad: int, size: int) -> void:
	var ox: int = (index % cols) * cellpx
	var oy: int = (index / cols) * cellpx
	atlas.blit_rect(tile, Rect2i(0, 0, size, size), Vector2i(ox + pad, oy + pad))
	for k in pad:
		# edges
		atlas.blit_rect(tile, Rect2i(0, 0, 1, size), Vector2i(ox + k, oy + pad))
		atlas.blit_rect(tile, Rect2i(size - 1, 0, 1, size), Vector2i(ox + pad + size + k, oy + pad))
		atlas.blit_rect(tile, Rect2i(0, 0, size, 1), Vector2i(ox + pad, oy + k))
		atlas.blit_rect(tile, Rect2i(0, size - 1, size, 1), Vector2i(ox + pad, oy + pad + size + k))
	# corners
	for ky in pad:
		for kx in pad:
			atlas.set_pixel(ox + kx, oy + ky, tile.get_pixel(0, 0))
			atlas.set_pixel(ox + pad + size + kx, oy + ky, tile.get_pixel(size - 1, 0))
			atlas.set_pixel(ox + kx, oy + pad + size + ky, tile.get_pixel(0, size - 1))
			atlas.set_pixel(ox + pad + size + kx, oy + pad + size + ky, tile.get_pixel(size - 1, size - 1))


## Procedural stand-ins: periodic noise, so they tile by construction. Labelled
## `placeholder` in the manifest -- they are not supplied art.
func _placeholder_ground() -> void:
	var pal: Dictionary = spec["palette"]
	var tsize: int = int(spec["cells"]["ground"]["size"][0])
	var kinds := {"grass": [Color(pal["grass"]), 0.07], "soil": [Color(pal["soil"]), 0.08]}
	var idx: int = _ground_next
	for kname in spec["placeholders"]["ground"]:
		var base: Color = kinds[kname][0]
		var amp: float = kinds[kname][1]
		var tile := Image.create(tsize, tsize, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 1234 + idx
		# two octaves of periodic value noise (lattice wraps, so the tile repeats
		# seamlessly) plus a fine speckle: reads as grass/soil, not as a pattern
		var lat1: Array = []
		var lat2: Array = []
		for k in 8 * 8:
			lat1.append(rng.randf())
		for k in 16 * 16:
			lat2.append(rng.randf())
		for y in tsize:
			for x in tsize:
				var n: float = 0.6 * _vnoise(lat1, 8, float(x) / float(tsize), float(y) / float(tsize)) + 0.4 * _vnoise(lat2, 16, float(x) / float(tsize), float(y) / float(tsize))
				n = (n - 0.5) * 2.0 + rng.randf_range(-0.18, 0.18)
				tile.set_pixel(x, y, Color(base.r + n * amp, base.g + n * amp, base.b + n * amp * 0.6, 1.0))
		_put_tile(_ground_atlas, tile, idx, _ground_cols, _ground_cell, _ground_pad, tsize)
		manifest["sprites"]["ground/" + kname] = {
			"atlas": "ground", "rect": [(idx % _ground_cols) * _ground_cell + _ground_pad, (idx / _ground_cols) * _ground_cell + _ground_pad, tsize, tsize],
			"anchor": [tsize / 2, tsize / 2], "status": "placeholder",
			"note": "procedural periodic noise; the supplied sheets have no plain %s tile" % kname,
		}
		idx += 1
	_ground_atlas.save_png(_abs("assets/art/ground.png"))


## Periodic bilinear value noise on an n x n lattice; (u, v) in [0, 1).
func _vnoise(lat: Array, n: int, u: float, v: float) -> float:
	var fx: float = u * float(n)
	var fy: float = v * float(n)
	var x0: int = int(floor(fx)) % n
	var y0: int = int(floor(fy)) % n
	var x1: int = (x0 + 1) % n
	var y1: int = (y0 + 1) % n
	var tx: float = fx - floor(fx)
	var ty: float = fy - floor(fy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a: float = lerpf(float(lat[y0 * n + x0]), float(lat[y0 * n + x1]), tx)
	var b: float = lerpf(float(lat[y1 * n + x0]), float(lat[y1 * n + x1]), tx)
	return lerpf(a, b, ty)


func _write_manifest() -> void:
	manifest["notes"] = [
		"Sprites with status 'placeholder' are NOT supplied art.",
		"Characters face one direction only (three-quarter, right). No eight-way art exists.",
		"The carried basket with corn is part of the character body in the supplied art.",
	]
	manifest["spec_version"] = spec["version"]
	# the runtime never reads tools/ (it is not exported): what it needs from the
	# spec travels in the manifest, regenerated with every run
	manifest["runtime"] = {"camera": spec["camera"], "density": spec["density"], "draw_scale": spec["draw_scale"], "ground": spec["cells"]["ground"], "palette": spec["palette"], "world": spec["world"],
		"chest_canonical": spec["sources"]["character"]["chest_landmarks"]["canonical"]}
	var f := FileAccess.open(_abs("assets/art/manifest.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(manifest, "  "))
	f.close()
