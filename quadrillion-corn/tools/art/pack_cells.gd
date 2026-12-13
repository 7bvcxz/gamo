## Step 20 (#188): cut the v02 composite candidate sheets into individual keyed cells (a STAGING tool, nothing here is runtime art yet).
## The sheets are RGBA but opaque-ish paper backgrounds with soft glow/shadows baked in (measured alpha 1-252), so a cell is the connected
## component of "ink" pixels (saturated or dark) after a small closing; the soft glow and paper are dropped. Output: cells/<sheet>/NN.png,
## index.json (bbox, area, centroid) and contact.png for eyeballing. Run:
##   godot --headless --path . --script res://tools/art/pack_cells.gd -- A
extends SceneTree

const SRC := "res://art_src/new_pack_v02/"

func _initialize() -> void:
	var sheet: String = "A"
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		sheet = args[0]
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC + "QC_AssetPack_v02_%s.png" % sheet))
	if img == null:
		push_error("cannot load sheet " + sheet)
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var px: PackedByteArray = img.get_data()
	var ink := PackedByteArray()
	ink.resize(w * h)
	for i in w * h:
		var r: int = px[i * 4]
		var g: int = px[i * 4 + 1]
		var b: int = px[i * 4 + 2]
		var mx: int = maxi(r, maxi(g, b))
		var mn: int = mini(r, mini(g, b))
		var lum: int = (r * 3 + g * 6 + b) / 10
		ink[i] = 1 if (mx - mn > 46 or lum < 150) else 0
	# closing (dilate then erode, radius 3) so thin outline gaps join; components are found on the dilated mask
	var dil: PackedByteArray = _dilate(ink, w, h, 3)
	var label := PackedInt32Array()
	label.resize(w * h)
	var comps: Array = []
	var stack: Array[int] = []
	for s in w * h:
		if dil[s] == 0 or label[s] != 0:
			continue
		var id: int = comps.size() + 1
		var minx: int = w
		var miny: int = h
		var maxx: int = 0
		var maxy: int = 0
		var area: int = 0
		stack.clear()
		stack.append(s)
		label[s] = id
		while not stack.is_empty():
			var p: int = stack.pop_back()
			var x: int = p % w
			var y: int = p / w
			area += 1
			minx = mini(minx, x)
			maxx = maxi(maxx, x)
			miny = mini(miny, y)
			maxy = maxi(maxy, y)
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var q: int = ny * w + nx
				if dil[q] != 0 and label[q] == 0:
					label[q] = id
					stack.append(q)
		comps.append({"id": id, "bbox": [minx, miny, maxx - minx + 1, maxy - miny + 1], "area": area})
	var dir: String = ProjectSettings.globalize_path(SRC + "cells/" + sheet)
	DirAccess.make_dir_recursive_absolute(dir)
	var index: Array = []
	var kept: Array = []
	for c: Dictionary in comps:
		var bb: Array = c["bbox"]
		if int(bb[2]) < 14 or int(bb[3]) < 14 or int(c["area"]) < 500:
			continue
		kept.append(c)
	# reading order: rows by centre y (tolerance), then x
	kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ay: float = float(a["bbox"][1]) + float(a["bbox"][3]) * 0.5
		var by: float = float(b["bbox"][1]) + float(b["bbox"][3]) * 0.5
		if absf(ay - by) > 40.0:
			return ay < by
		return float(a["bbox"][0]) < float(b["bbox"][0]))
	var n: int = 0
	for c: Dictionary in kept:
		var bb: Array = c["bbox"]
		var bw: int = int(bb[2])
		var bh: int = int(bb[3])
		var out := Image.create(bw, bh, false, Image.FORMAT_RGBA8)
		# exterior = non-ink pixels of this crop reachable from the crop border (4-connected); everything else is the sprite body, so cream sleeves,
		# white highlights and other light interior pixels stay opaque while the paper and glow outside the outline are dropped
		var ext := PackedByteArray()
		ext.resize(bw * bh)
		var st: Array[int] = []
		for x in bw:
			st.append(x)
			st.append((bh - 1) * bw + x)
		for y in bh:
			st.append(y * bw)
			st.append(y * bw + bw - 1)
		while not st.is_empty():
			var q: int = st.pop_back()
			if ext[q] == 1:
				continue
			var qx: int = q % bw
			var qy: int = q / bw
			if ink[(int(bb[1]) + qy) * w + int(bb[0]) + qx] == 1:
				continue
			ext[q] = 1
			if qx > 0: st.append(q - 1)
			if qx < bw - 1: st.append(q + 1)
			if qy > 0: st.append(q - bw)
			if qy < bh - 1: st.append(q + bw)
		for y in bh:
			for x in bw:
				var p: int = (int(bb[1]) + y) * w + int(bb[0]) + x
				if ext[y * bw + x] == 0 and label[p] == int(c["id"]):
					out.set_pixel(x, y, Color8(px[p * 4], px[p * 4 + 1], px[p * 4 + 2], 255))
		out.save_png("%s/%02d.png" % [dir, n])
		index.append({"n": n, "bbox": bb, "area": c["area"]})
		n += 1
	var f := FileAccess.open(dir + "/index.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"sheet": sheet, "size": [w, h], "cells": index}, "  "))
	f.close()
	print("sheet %s: %d components kept (of %d)" % [sheet, n, comps.size()])
	quit(0)


func _dilate(m: PackedByteArray, w: int, h: int, r: int) -> PackedByteArray:
	var tmp := PackedByteArray()
	tmp.resize(w * h)
	for y in h:
		for x in w:
			if m[y * w + x] == 1:
				for dx in range(-r, r + 1):
					var nx: int = x + dx
					if nx >= 0 and nx < w:
						tmp[y * w + nx] = 1
	var out := PackedByteArray()
	out.resize(w * h)
	for y in h:
		for x in w:
			if tmp[y * w + x] == 1:
				for dy in range(-r, r + 1):
					var ny: int = y + dy
					if ny >= 0 and ny < h:
						out[ny * w + x] = 1
	return out


func _near_ink(m: PackedByteArray, w: int, h: int, x: int, y: int, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var nx: int = x + dx
			var ny: int = y + dy
			if nx >= 0 and ny >= 0 and nx < w and ny < h and m[ny * w + nx] == 1:
				return true
	return false
