## #188 / #193: one importer for both Drive packs. Builds `assets/art/pack3.png` + `pack3.json` from the cells listed in
## pack3_spec.json (written by pack3_spec.py, which says what was taken, what was cut out of it and why, and what was refused).
##   python3 tools/art/pack3_spec.py && godot --headless --path . --script res://tools/art/pack3.gd
## Needs the packs in art_src/ (git-ignored; hashes in the output, so another copy of the same files gives the same atlas).
extends SceneTree

const SRC := "res://art_src/"
const OUT := "res://assets/art/"
const SPEC := "res://tools/art/pack3_spec.json"
const PAD := 3
const ATLAS_W := 1024
const DARK_INK := 150              # v02 sheets are opaque paper: ink = dark or saturated (pack_cells.gd)
const SATURATED := 46

var _sheets: Dictionary = {}
var _hash: Dictionary = {}
var _cells: Dictionary = {}         # v03 sheet -> {id: [rect]}


func _initialize() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
	for key: String in spec["sources"]:
		var p: String = ProjectSettings.globalize_path(SRC + String(spec["sources"][key]))
		var im := Image.load_from_file(p)
		if im == null:
			push_error("missing sheet " + p)
			quit(1)
			return
		im.convert(Image.FORMAT_RGBA8)
		_sheets[key] = im
		_hash[key] = FileAccess.get_sha256(p)
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SRC + "gridpack_v03/manifest.json"))
	for a: Dictionary in man["atlases"]:
		var ids: Dictionary = {}
		for s: Dictionary in a["sprites"]:
			ids[s["id"]] = s["rect"]
		var key: String = "v03/" + String(a["file"]).get_basename()
		_cells[key] = {"ids": ids}
		if _hash.has(key) and _hash[key] != a["sha256"]:
			push_error("%s is not the file its manifest describes" % a["file"])
			quit(1)
			return
	var imgs: Array = []
	var meta: Array = []
	for s: Dictionary in spec["sprites"]:
		var r: Dictionary = _cut(s)
		if r.is_empty():
			quit(1)
			return
		imgs.append(r["img"])
		meta.append(r)
	# shelf pack, tallest first, so the page stays small
	var order: Array = range(imgs.size())
	order.sort_custom(func(a: int, b: int) -> bool: return imgs[a].get_height() > imgs[b].get_height() if imgs[a].get_height() != imgs[b].get_height() else a < b)
	var pos: Dictionary = {}
	var x: int = PAD
	var y: int = PAD
	var shelf: int = 0
	for i: int in order:
		var im: Image = imgs[i]
		if x + im.get_width() + PAD > ATLAS_W:
			x = PAD
			y += shelf + PAD
			shelf = 0
		pos[i] = Vector2i(x, y)
		x += im.get_width() + PAD
		shelf = maxi(shelf, im.get_height())
	var H: int = 64
	while H < y + shelf + PAD:
		H += 64
	var atlas := Image.create(ATLAS_W, H, false, Image.FORMAT_RGBA8)
	var sprites: Dictionary = {}
	var pinned: Dictionary = {}          # a pinned group -> its first frame: where the pinned thing belongs, relative to the feet
	for i in imgs.size():
		var im: Image = imgs[i]
		var m: Dictionary = meta[i]
		var s: Dictionary = spec["sprites"][i]
		var o: Vector2i = pos[i]
		atlas.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), o)
		var u: Rect2i = im.get_used_rect()
		var e: Dictionary = {"atlas": "pack3", "rect": [o.x, o.y, im.get_width(), im.get_height()], "anchor": m["at"],
			"content": [o.x + u.position.x, o.y + u.position.y, u.size.x, u.size.y],
			"source": {"sheet": String(spec["sources"][s["src"]]).get_file(), "sha256": _hash[s["src"]], "cell": s.get("cell", s.get("rect")), "resize": s["size"]}}
		if m.has("to"):
			e["to"] = m["to"]
		if m.has("tail"):
			e["tail"] = m["tail"]
		if m.has("pin"):
			e["chest"] = m["pin"]
			var first: Dictionary = meta[pinned.get(s["pin"], i)]
			pinned[s["pin"]] = pinned.get(s["pin"], i)
			e["chest_canonical"] = [snappedf(float(first["pin"][0]) - float(first["at"][0]) + float(m["at"][0]), 0.1), snappedf(float(first["pin"][1]) - float(first["at"][1]) + float(m["at"][1]), 0.1)]
		if s.has("mag"):
			e["mag"] = s["mag"]
		if s.has("why"):
			e["source"]["why"] = s["why"]
		sprites[s["name"]] = e
	atlas.save_png(ProjectSettings.globalize_path(OUT + "pack3.png"))
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT + "pack3.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"atlas": {"file": "assets/art/pack3.png", "size": [ATLAS_W, H]}, "sprites": sprites}, " "))
	f.close()
	print("pack3: %d sprites, atlas %dx%d, %d KB" % [imgs.size(), ATLAS_W, H, FileAccess.get_file_as_bytes(OUT + "pack3.png").size() / 1024])
	quit(0)


func _cut(s: Dictionary) -> Dictionary:
	var sheet: Image = _sheets[s["src"]]
	var ra: Array
	if s.has("rect"):
		ra = s["rect"]
	else:
		if not _cells.has(s["src"]) or not _cells[s["src"]]["ids"].has(s["cell"]):
			push_error("%s: no cell %s in %s" % [s["name"], s.get("cell"), s["src"]])
			return {}
		ra = _cells[s["src"]]["ids"][s["cell"]]
	var r := Rect2i(int(ra[0]), int(ra[1]), int(ra[2]), int(ra[3]))
	var im: Image = sheet.get_region(r)
	if String(s["src"]).begins_with("v02/"):
		_key_paper(im)
	for p: PackedVector2Array in _polys(s.get("cut", []), r.position):
		_erase(im, p, true)
	for p: PackedVector2Array in _polys(s.get("keep", []), r.position):
		_erase(im, p, false)
	if String(s["src"]).begins_with("v02/"):
		_defringe(im)
		_largest_only(im)
	for q: Array in s.get("paint", []):
		var c := Color8(int(q[0][0]), int(q[0][1]), int(q[0][2]))
		for p: PackedVector2Array in _polys([q[1]], r.position):
			_fill(im, p, c)
	# trim to the content, then resize with colour weighted by alpha: a plain resize mixes the colour of invisible pixels into the edge
	var used: Rect2i = im.get_used_rect()
	im = im.get_region(used)
	var k: float = float(s["size"])
	var margin: int = 0 if s.get("opaque_edges", false) else 2
	var w: int = maxi(1, int(round(used.size.x * k)))
	var h: int = maxi(1, int(round(used.size.y * k)))
	im.premultiply_alpha()
	im.resize(w, h, Image.INTERPOLATE_LANCZOS if k < 1.0 else Image.INTERPOLATE_CUBIC)
	_unpremultiply(im)
	var out := Image.create(w + margin * 2, h + margin * 2, false, Image.FORMAT_RGBA8)
	out.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(margin, margin))
	_bleed(out)
	var res: Dictionary = {"img": out}
	if s.has("pin"):
		res["pin"] = _corn_centre(out)
	for q: String in ["at", "to", "tail"]:
		if s.has(q):
			var v: Vector2 = (Vector2(float(s[q][0]), float(s[q][1])) - Vector2(r.position) - Vector2(used.position)) * Vector2(float(w) / used.size.x, float(h) / used.size.y)
			res[q] = [snappedf(v.x + margin, 0.1), snappedf(v.y + margin, 0.1)]
	return res


## What is left of the paper's glow on the outside of the outline: pale pixels that touch nothing. Two rounds, because the glow is two wide.
func _defringe(im: Image) -> void:
	for round_i in 2:
		var src: Image = im.duplicate()
		for y in im.get_height():
			for x in im.get_width():
				var c: Color = src.get_pixel(x, y)
				if c.a == 0.0 or minf(c.r, minf(c.g, c.b)) < 0.5:
					continue
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n := Vector2i(x, y) + d
					if n.x < 0 or n.y < 0 or n.x >= im.get_width() or n.y >= im.get_height() or src.get_pixelv(n).a == 0.0:
						im.set_pixel(x, y, Color(0, 0, 0, 0))
						break


func _fill(im: Image, poly: PackedVector2Array, c: Color) -> void:
	for y in im.get_height():
		for x in im.get_width():
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly):
				im.set_pixel(x, y, c)


func _polys(list: Array, o: Vector2i) -> Array:
	var out: Array = []
	for p: Array in list:
		var v := PackedVector2Array()
		for q: Array in p:
			v.append(Vector2(float(q[0]) - o.x, float(q[1]) - o.y))
		out.append(v)
	return out


func _erase(im: Image, poly: PackedVector2Array, inside: bool) -> void:
	for y in im.get_height():
		for x in im.get_width():
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), poly) == inside:
				im.set_pixel(x, y, Color(0, 0, 0, 0))


## The paper of a v02 sheet: everything that is not ink and can be reached from the border of the cut. A pocket the flood cannot reach stays (glass, highlights), so a sprite has no hole that is not in the drawing.
func _key_paper(im: Image) -> void:
	var w: int = im.get_width()
	var h: int = im.get_height()
	var open := PackedByteArray()
	open.resize(w * h)
	for y in h:
		for x in w:
			var c: Color = im.get_pixel(x, y)
			var mx: int = int(maxf(c.r, maxf(c.g, c.b)) * 255.0)
			var mn: int = int(minf(c.r, minf(c.g, c.b)) * 255.0)
			var lum: int = int((c.r * 3.0 + c.g * 6.0 + c.b) * 25.5)
			var paper: bool = not (mx - mn > SATURATED or lum < DARK_INK)
			open[y * w + x] = 1 if paper else 0
	# the outline is one or two pixels wide and has gaps; paper may only flow where its whole 3x3 neighbourhood is paper, then grows back by one
	var core := PackedByteArray()
	core.resize(w * h)
	for y in h:
		for x in w:
			var ok: int = 1
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx: int = x + dx
					var ny: int = y + dy
					if nx >= 0 and ny >= 0 and nx < w and ny < h and open[ny * w + nx] == 0:
						ok = 0
			core[y * w + x] = ok
	var ext := PackedByteArray()
	ext.resize(w * h)
	var st: Array[int] = []
	for x in w:
		st.append(x)
		st.append((h - 1) * w + x)
	for y in h:
		st.append(y * w)
		st.append(y * w + w - 1)
	while not st.is_empty():
		var q: int = st.pop_back()
		if ext[q] == 1 or core[q] == 0:
			continue
		ext[q] = 1
		var qx: int = q % w
		var qy: int = q / w
		if qx > 0: st.append(q - 1)
		if qx < w - 1: st.append(q + 1)
		if qy > 0: st.append(q - w)
		if qy < h - 1: st.append(q + w)
	for y in h:
		for x in w:
			var gone: bool = ext[y * w + x] == 1
			if not gone and open[y * w + x] == 1:
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and ny >= 0 and nx < w and ny < h and ext[ny * w + nx] == 1:
						gone = true
						break
			var c2: Color = im.get_pixel(x, y)
			im.set_pixel(x, y, Color(0, 0, 0, 0) if gone else Color(c2.r, c2.g, c2.b, 1.0))


## A rectangle cut out of a composite sheet can hold crumbs of the neighbours: only the largest connected piece is the sprite.
func _largest_only(im: Image) -> void:
	var w: int = im.get_width()
	var h: int = im.get_height()
	var id := PackedInt32Array()
	id.resize(w * h)
	var best: int = 0
	var best_n: int = 0
	var n_id: int = 0
	for s0 in w * h:
		if id[s0] != 0 or im.get_pixel(s0 % w, s0 / w).a == 0.0:
			continue
		n_id += 1
		var n: int = 0
		var st: Array[int] = [s0]
		id[s0] = n_id
		while not st.is_empty():
			var q: int = st.pop_back()
			n += 1
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = q % w + d.x
				var ny: int = q / w + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and id[ny * w + nx] == 0 and im.get_pixel(nx, ny).a > 0.0:
					id[ny * w + nx] = n_id
					st.append(ny * w + nx)
		if n > best_n:
			best_n = n
			best = n_id
	for q in w * h:
		if id[q] != 0 and id[q] != best:
			im.set_pixel(q % w, q / w, Color(0, 0, 0, 0))


## The middle of the corn in the farmer's basket, by its colour: the hat's straw has far more blue in it.
func _corn_centre(im: Image) -> Array:
	var sum := Vector2.ZERO
	var n: int = 0
	for y in im.get_height():
		for x in im.get_width():
			var c: Color = im.get_pixel(x, y)
			if c.a > 0.9 and c.r > 0.85 and c.g > 0.55 and c.b < 0.22:
				sum += Vector2(x + 0.5, y + 0.5)
				n += 1
	assert(n > 60)
	return [snappedf(sum.x / n, 0.1), snappedf(sum.y / n, 0.1)]


func _unpremultiply(im: Image) -> void:
	for y in im.get_height():
		for x in im.get_width():
			var c: Color = im.get_pixel(x, y)
			if c.a < 0.03:
				im.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				im.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))


## Invisible pixels next to the sprite take the neighbouring colour (alpha stays 0), so filtering and mipmaps pull in no dark edge.
func _bleed(im: Image) -> void:
	for pass_i in 3:
		var src: Image = im.duplicate()
		for y in im.get_height():
			for x in im.get_width():
				var c0: Color = src.get_pixel(x, y)
				if c0.a > 0.0 or c0.r + c0.g + c0.b > 0.0:
					continue
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and ny >= 0 and nx < im.get_width() and ny < im.get_height():
						var c: Color = src.get_pixel(nx, ny)
						if c.a > 0.0 or c.r + c.g + c.b > 0.0:
							im.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
							break
