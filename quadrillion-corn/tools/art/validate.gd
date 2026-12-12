extends RefCounted
## Validates the processed atlases against tools/art/spec.json by reading the
## actual PNGs -- not the processor's own bookkeeping. Prints one line per gate,
## FAIL lines on a violation, and exits non-zero if anything failed.
## A library (RefCounted): tools/art/validate_cli.gd prints it, tests/unit/test_art.gd asserts it.

const Tilelib = preload("res://tools/art/tilelib.gd")

var spec: Dictionary
var manifest: Dictionary
var images: Dictionary = {}
var report: Array = []
var failed: int = 0


func run() -> void:
	spec = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/spec.json"))
	manifest = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/manifest.json"))
	for aname in manifest["atlases"]:
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://" + manifest["atlases"][aname]["file"]))
		img.convert(Image.FORMAT_RGBA8)
		images[aname] = img
		_gate(img.get_width() == int(manifest["atlases"][aname]["size"][0]) and img.get_height() == int(manifest["atlases"][aname]["size"][1]), "atlas %s size matches manifest" % aname)
	_cells()
	_heights()
	_fringe()
	_tiles()
	_labels()


func _gate(ok: bool, what: String, detail: String = "") -> void:
	report.append(("ok    " if ok else "FAIL  ") + what + ((" -- " + detail) if detail != "" else ""))
	if not ok:
		failed += 1


## The alpha bounding box of a rect of an atlas, measured from the pixels.
func _bbox(img: Image, r: Rect2i) -> Rect2i:
	var x0: int = r.end.x
	var y0: int = r.end.y
	var x1: int = -1
	var y1: int = -1
	var d: PackedByteArray = img.get_data()
	var w: int = img.get_width()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if d[(y * w + x) * 4 + 3] > 24:
				x0 = mini(x0, x); x1 = maxi(x1, x)
				y0 = mini(y0, y); y1 = maxi(y1, y)
	return Rect2i() if x1 < 0 else Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


func _cells() -> void:
	var margin: int = int(spec["gates"]["min_transparent_margin"])
	var bad_margin: Array = []
	var bad_foot: Array = []
	var count: int = 0
	for sname in manifest["sprites"]:
		var sp: Dictionary = manifest["sprites"][sname]
		if sp["atlas"] != "character" and sp["atlas"] != "corn":
			continue
		count += 1
		var r: Array = sp["rect"]
		var cell := Rect2i(r[0], r[1], r[2], r[3])
		var bb: Rect2i = _bbox(images[sp["atlas"]], cell)
		var local: Rect2i = Rect2i(bb.position - cell.position, bb.size)
		if local.position.x < margin or local.position.y < margin or local.end.x > cell.size.x - margin or local.end.y > cell.size.y - margin:
			bad_margin.append("%s %s" % [sname, local])
		# feet on the anchor (the processor aligned them; check the pixels agree)
		var anchor_y: int = int(sp["anchor"][1])
		if absi(local.end.y - anchor_y) > 2:
			bad_foot.append("%s bottom %d anchor %d" % [sname, local.end.y, anchor_y])
	_gate(bad_margin.is_empty(), "%d character/corn cells keep a %d px transparent margin (no clipping)" % [count, margin], ", ".join(bad_margin))
	_gate(bad_foot.is_empty(), "feet sit on the anchor line in every cell (+-2 px)", ", ".join(bad_foot))


func _heights() -> void:
	var tol: float = float(spec["gates"]["max_height_deviation"])
	var by_anim: Dictionary = {}
	for sname in manifest["sprites"]:
		var sp: Dictionary = manifest["sprites"][sname]
		if sp["atlas"] != "character":
			continue
		var anim: String = (sname as String).split("/")[1].rsplit("_", true, 1)[0]
		var r: Array = sp["rect"]
		var bb: Rect2i = _bbox(images["character"], Rect2i(r[0], r[1], r[2], r[3]))
		if not by_anim.has(anim):
			by_anim[anim] = []
		by_anim[anim].append({"name": sname, "h": bb.size.y})
	var worst: float = 0.0
	var worst_name: String = ""
	var exempt: Array = spec["sources"]["character"].get("height_exempt", [])
	for anim in by_anim:
		var hs: Array = []
		for e in by_anim[anim]:
			hs.append(float(e["h"]))
		hs.sort()
		var med: float = hs[hs.size() / 2]
		for e in by_anim[anim]:
			if exempt.has(e["name"]):
				continue
			var dev: float = absf(float(e["h"]) - med) / med
			if dev > worst:
				worst = dev
				worst_name = e["name"]
	_gate(worst <= tol, "frame heights stay within %d%% of their animation's median (worst %.1f%% %s)" % [int(tol * 100.0), worst * 100.0, worst_name])
	# cross-animation: the idle median is the sheet scale by construction; every
	# animation's median must be close to it, or the character changes size.
	var idle: Array = []
	for e in by_anim["idle"]:
		idle.append(float(e["h"]))
	idle.sort()
	var idle_med: float = idle[idle.size() / 2]
	var cross_worst: float = 0.0
	var cross_name: String = ""
	for anim in by_anim:
		var hs2: Array = []
		for e in by_anim[anim]:
			hs2.append(float(e["h"]))
		hs2.sort()
		var dev2: float = absf(hs2[hs2.size() / 2] - idle_med) / idle_med
		if dev2 > cross_worst:
			cross_worst = dev2
			cross_name = anim
	_gate(cross_worst <= tol, "every animation is the same size as idle (worst %.1f%% %s)" % [cross_worst * 100.0, cross_name])


## Edge pixels (0 < alpha < 255 next to transparency) that look like leftover
## paper: light and nearly neutral. The share must stay small.
func _fringe() -> void:
	var limit: float = float(spec["gates"]["max_edge_fringe"])
	for aname in ["character", "corn", "props"]:
		var img: Image = images[aname]
		var d: PackedByteArray = img.get_data()
		var w: int = img.get_width()
		var h: int = img.get_height()
		var edge: int = 0
		var paper: int = 0
		var yellow: int = 0
		for y in range(1, h - 1):
			for x in range(1, w - 1):
				var i: int = (y * w + x) * 4
				var a: int = d[i + 3]
				if a < 24 or a == 255:
					continue
				edge += 1
				var r: int = d[i]
				var g: int = d[i + 1]
				var b: int = d[i + 2]
				var hi: int = maxi(r, maxi(g, b))
				var lo: int = mini(r, mini(g, b))
				if hi > 205 and float(hi - lo) < 0.12 * float(hi):
					paper += 1
		var share: float = float(paper) / float(maxi(edge, 1))
		_gate(share <= limit, "%s: light-neutral (paper-like) share of %d edge pixels is %.1f%% (limit %.0f%%)" % [aname, edge, share * 100.0, limit * 100.0])


func _tile_pixels(sname: String) -> Image:
	var sp: Dictionary = manifest["sprites"][sname]
	var r: Array = sp["rect"]
	return images["ground"].get_region(Rect2i(r[0], r[1], r[2], r[3]))


func _tiles() -> void:
	var edges: Dictionary = spec["sources"]["props"]["tile_edges"]
	var cmax: float = float(spec["gates"]["path_center_max_px"])
	var wmax: float = float(spec["gates"]["path_width_max_px"])
	var seam_max: float = float(spec["gates"]["tile_seam_max_delta"])
	var tiles: Dictionary = {}
	for t in edges:
		tiles[t] = _tile_pixels("ground/" + t)
	# 1. the edge declaration matches the pixels: a declared path side has exactly
	#    one path run, an undeclared side has none.
	var decl_bad: Array = []
	var by_side: Dictionary = {}
	for t in edges:
		for side in ["N", "E", "S", "W"]:
			var runs: Array = Tilelib.path_runs(tiles[t], side)
			var declared: bool = (edges[t] as String).contains(side)
			if declared != (runs.size() == 1):
				decl_bad.append("%s %s runs=%d" % [t, side, runs.size()])
			if declared and runs.size() == 1:
				by_side["%s:%s" % [t, side]] = runs[0]
	_gate(decl_bad.is_empty(), "path tiles: declared exits match the pixels (every path side has one path run)", ", ".join(decl_bad))
	# 2. every declared path exit lines up with every other path exit on the
	#    opposite side: centre and width within a few px, else the path jogs.
	var c_worst: float = 0.0
	var w_worst: float = 0.0
	var pairs: int = 0
	for ta in edges:
		for tb in edges:
			for pair in [["E", "W"], ["S", "N"]]:
				var ka: String = "%s:%s" % [ta, pair[0]]
				var kb: String = "%s:%s" % [tb, pair[1]]
				if by_side.has(ka) and by_side.has(kb):
					var ra: Array = by_side[ka]
					var rb: Array = by_side[kb]
					c_worst = maxf(c_worst, absf(float(ra[0] + ra[1]) * 0.5 - float(rb[0] + rb[1]) * 0.5))
					w_worst = maxf(w_worst, absf(float(ra[1] - ra[0]) - float(rb[1] - rb[0])))
					pairs += 1
	_gate(c_worst <= cmax, "path centre lines meet across %d tile joins (worst %.1f px, limit %.0f)" % [pairs, c_worst, cmax])
	_gate(w_worst <= wmax, "path widths agree across the same joins (worst %.1f px, limit %.0f)" % [w_worst, wmax])
	# 3. grass-to-grass joins: mean colour step across the seam line.
	var worst_seam: float = 0.0
	var seam_pair: String = ""
	var all_names: Array = edges.keys()
	all_names.append_array(["grass", "soil"])
	for ta in all_names:
		for tb in all_names:
			if ta == "soil" and tb != "soil":
				continue
			if tb == "soil" and ta != "soil":
				continue
			var ia: Image = tiles[ta] if tiles.has(ta) else _tile_pixels("ground/" + ta)
			var ib: Image = tiles[tb] if tiles.has(tb) else _tile_pixels("ground/" + tb)
			var n: int = ia.get_width()
			# A's east edge meets B's west edge; compare only the non-path rows.
			var sum: float = 0.0
			var cnt: int = 0
			for y in n:
				var ca: Color = ia.get_pixel(n - 1, y)
				var cb: Color = ib.get_pixel(0, y)
				if Tilelib.is_path(ca) or Tilelib.is_path(cb):
					continue
				sum += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0 * 255.0
				cnt += 1
			if cnt > 0 and sum / float(cnt) > worst_seam:
				worst_seam = sum / float(cnt)
				seam_pair = "%s|%s" % [ta, tb]
	_gate(worst_seam <= seam_max, "ground joins: worst mean colour step across a grass/soil seam %.1f/255 (%s), limit %.0f" % [worst_seam, seam_pair, seam_max])
	# 4. a tile repeated against itself must be seamless in the strict sense: the
	#    wrap-around step is no bigger than the tile's own column-to-column noise.
	for t in ["grass", "soil"]:
		var im: Image = _tile_pixels("ground/" + t)
		var n2: int = im.get_width()
		var wrap: float = 0.0
		var inner: float = 0.0
		for y in n2:
			var a: Color = im.get_pixel(n2 - 1, y)
			var b: Color = im.get_pixel(0, y)
			wrap += absf(a.g - b.g)
			var c1: Color = im.get_pixel(n2 / 2, y)
			var c2: Color = im.get_pixel(n2 / 2 + 1, y)
			inner += absf(c1.g - c2.g)
		_gate(wrap <= inner * 2.0 + 0.5, "%s tiles seamlessly against itself (wrap step %.2f vs interior step %.2f)" % [t, wrap, inner])


func _labels() -> void:
	var placeholders: int = 0
	var unlabeled: Array = []
	for sname in manifest["sprites"]:
		var st: String = manifest["sprites"][sname].get("status", "")
		if st != "supplied" and st != "placeholder":
			unlabeled.append(sname)
		if st == "placeholder":
			placeholders += 1
	_gate(unlabeled.is_empty(), "every sprite is labelled supplied or placeholder (%d placeholders)" % placeholders, ", ".join(unlabeled))
