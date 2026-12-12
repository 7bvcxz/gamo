extends SceneTree
## Inventory of the supplied art: hashes, sizes, whether the alpha is REAL, whether
## a checkerboard/paper is baked into the pixels, and where the cell grid is.
## Writes art_src/inventory.json. The downloads are never modified.
##   godot --headless --path quadrillion-corn --script res://tools/art/inventory.gd

const FILES := [
	["art_src/reference/gameplay-01-early-farm.png", "gameplay reference"],
	["art_src/reference/gameplay-02-mid-farm.png", "gameplay reference"],
	["art_src/reference/gameplay-03-late-popcorn.png", "gameplay reference"],
	["art_src/raw/character-sheet.png", "sheet"],
	["art_src/raw/corn-sheet.png", "sheet"],
	["art_src/raw/props-tiles-sheet.png", "sheet"],
]

func _initialize() -> void:
	var out: Array = []
	for row in FILES:
		var path: String = "res://" + row[0]
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		img.convert(Image.FORMAT_RGBA8)
		var d: PackedByteArray = img.get_data()
		var w: int = img.get_width()
		var h: int = img.get_height()
		var a_hist := {"0": 0, "1-239": 0, "240-254": 0, "255": 0}
		var amin: int = 255
		var amax: int = 0
		for i in range(3, d.size(), 4 * 5):
			var a: int = d[i]
			amin = mini(amin, a)
			amax = maxi(amax, a)
			if a == 0: a_hist["0"] += 1
			elif a < 240: a_hist["1-239"] += 1
			elif a < 255: a_hist["240-254"] += 1
			else: a_hist["255"] += 1
		var info := {
			"file": row[0], "role": row[1], "size": [w, h],
			"sha256": FileAccess.get_sha256(ProjectSettings.globalize_path(path)),
			"alpha_min": amin, "alpha_max": amax, "alpha_hist_sampled": a_hist,
		}
		# Real alpha = a meaningful share of fully transparent pixels. An "RGBA"
		# sheet whose alpha is 240-254 everywhere is opaque paper, not transparency.
		var total: int = 0
		for k in a_hist: total += int(a_hist[k])
		info["has_real_transparency"] = float(a_hist["0"]) / float(total) > 0.05
		if row[1] == "sheet":
			info["grid"] = _grid(d, w, h)
		out.append(info)
		print(JSON.stringify(info))
	var f := FileAccess.open(ProjectSettings.globalize_path("res://art_src/inventory.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	quit(0)

# Cell-gutter positions: columns/rows that are (almost) entirely a flat light
# neutral. Returns the line centres per axis; the caller derives the cell grid.
func _grid(d: PackedByteArray, w: int, h: int) -> Dictionary:
	var xs := _lines(d, w, h, true)
	var ys := _lines(d, w, h, false)
	return {"vertical_lines": xs, "horizontal_lines": ys}

func _is_paper(d: PackedByteArray, i: int) -> bool:
	var a: int = d[i + 3]
	if a == 0:
		return true
	var r: int = d[i]
	var g: int = d[i + 1]
	var b: int = d[i + 2]
	return minf(r, minf(g, b)) > 195 and maxi(r, maxi(g, b)) - mini(r, mini(g, b)) < 14

func _lines(d: PackedByteArray, w: int, h: int, vertical: bool) -> Array:
	var n: int = w if vertical else h
	var m: int = h if vertical else w
	var flat: PackedFloat32Array = PackedFloat32Array()
	flat.resize(n)
	var dark: PackedFloat32Array = PackedFloat32Array()
	dark.resize(n)
	for k in n:
		var paper: int = 0
		var line: int = 0
		for j in range(0, m, 2):
			var i: int = ((j * w + k) if vertical else (k * w + j)) * 4
			if _is_paper(d, i):
				paper += 1
				var lum: int = (d[i] + d[i + 1] + d[i + 2]) / 3
				if lum < 232:
					line += 1
		flat[k] = float(paper) / float(m / 2)
		dark[k] = float(line) / float(m / 2)
	# A gutter is a run where almost everything is paper and most of it is the
	# slightly darker rule colour.
	var found: Array = []
	var k: int = 0
	while k < n:
		if dark[k] > 0.8:
			var s: int = k
			while k < n and dark[k] > 0.8:
				k += 1
			found.append(float(s + k - 1) * 0.5)
		k += 1
	return found
