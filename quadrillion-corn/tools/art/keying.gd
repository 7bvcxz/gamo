extends RefCounted
## Background removal and alpha cleanup for the supplied sheets.
##
## The character and corn sheets are RGBA files with NO transparency: every pixel
## has alpha ~245-250 and the "background" is near-white paper with grey cell
## rules and a soft grey ground shadow baked in. Alpha-based cutting would do
## nothing, so the matte is built from colour: paper is flooded from the cell
## border through light neutral pixels only (the outline stops the flood), then
## the edge pixels get a proper alpha and the paper colour is taken out of them.
##
## Working format: PackedByteArray RGBA8, row-major, w*h*4.

# Paper (and the soft ground shadow baked onto it) = bright enough and nearly
# neutral, judged by saturation (chroma / brightness) so a warm-grey shadow
# (189,174,162) counts but boots, hair, denim, straw and corn (saturation 0.3+)
# do not. The flood runs from the cell border only, so an enclosed cream shirt
# (saturation 0.13) is never reached: the outline stops it.
const PAPER_MIN_BRIGHT := 100
const PAPER_MAX_SAT := 0.17


static func is_paper(px: PackedByteArray, i: int) -> bool:
	var r: int = px[i]
	var g: int = px[i + 1]
	var b: int = px[i + 2]
	var hi: int = maxi(r, maxi(g, b))
	var lo: int = mini(r, mini(g, b))
	return hi >= PAPER_MIN_BRIGHT and float(hi - lo) <= PAPER_MAX_SAT * float(hi) + 3.0


## 1 where the pixel is background reachable from the border through paper.
static func background_mask(px: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var bg := PackedByteArray()
	bg.resize(w * h)
	var stack := PackedInt32Array()
	for x in w:
		stack.append(x)
		stack.append((h - 1) * w + x)
	for y in h:
		stack.append(y * w)
		stack.append(y * w + w - 1)
	while stack.size() > 0:
		var p: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if bg[p] == 1 or not is_paper(px, p * 4):
			continue
		bg[p] = 1
		var x: int = p % w
		var y: int = p / w
		if x > 0: stack.append(p - 1)
		if x < w - 1: stack.append(p + 1)
		if y > 0: stack.append(p - w)
		if y < h - 1: stack.append(p + w)
	return bg


## Returns RGBA with real alpha. Foreground pixels touching the background get
## an alpha from how far they sit from the local paper colour, and their colour
## is replaced by the nearest interior colour -- that is what removes the white
## halo a plain threshold leaves.
static func key(px: PackedByteArray, w: int, h: int, bg: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * h * 4)
	# distance (Chebyshev, capped at 3) of each foreground pixel to the background,
	# by a breadth-first sweep out from the background's edge: cost follows the
	# outline, not the area.
	var near := PackedByteArray()
	near.resize(w * h)
	near.fill(99)
	var frontier := PackedInt32Array()
	for p in w * h:
		if bg[p] == 1:
			frontier.append(p)
	for level in range(1, 4):
		var nxt := PackedInt32Array()
		for p in frontier:
			var x: int = p % w
			var y: int = p / w
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var xx: int = x + dx
					var yy: int = y + dy
					if xx < 0 or yy < 0 or xx >= w or yy >= h:
						continue
					var q: int = yy * w + xx
					if bg[q] == 0 and near[q] == 99:
						near[q] = level
						nxt.append(q)
		frontier = nxt
	for y in h:
		for x in w:
			var p: int = y * w + x
			var i: int = p * 4
			if bg[p] == 1:
				continue
			if near[p] == 99:
				out[i] = px[i]; out[i + 1] = px[i + 1]; out[i + 2] = px[i + 2]; out[i + 3] = 255
				continue
			# an edge pixel: local paper colour and the nearest interior colour
			var paper := Vector3.ZERO
			var pn: int = 0
			var core := Vector3.ZERO
			var cn: int = 0
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					var xx: int = x + dx
					var yy: int = y + dy
					if xx < 0 or yy < 0 or xx >= w or yy >= h:
						continue
					var q: int = yy * w + xx
					if bg[q] == 1:
						paper += Vector3(px[q * 4], px[q * 4 + 1], px[q * 4 + 2]); pn += 1
					elif near[q] == 99 or near[q] >= 3:
						core += Vector3(px[q * 4], px[q * 4 + 1], px[q * 4 + 2]); cn += 1
			if pn == 0 or cn == 0:
				out[i] = px[i]; out[i + 1] = px[i + 1]; out[i + 2] = px[i + 2]; out[i + 3] = 255
				continue
			paper /= float(pn)
			core /= float(cn)
			var pv := Vector3(px[i], px[i + 1], px[i + 2])
			var axis: Vector3 = core - paper
			var len2: float = axis.length_squared()
			var a: float = 1.0
			if len2 > 1.0:
				a = clampf((pv - paper).dot(axis) / len2, 0.0, 1.0)
			if a > 0.92:
				a = 1.0
			elif a < 0.08:
				a = 0.0
			out[i] = int(core.x); out[i + 1] = int(core.y); out[i + 2] = int(core.z); out[i + 3] = int(round(a * 255.0))
	return out


## Connected components of alpha > 24. Returns {"label": PackedInt32Array, "areas": Array[int]} (label 0 = none).
static func components(rgba: PackedByteArray, w: int, h: int) -> Dictionary:
	var label := PackedInt32Array()
	label.resize(w * h)
	var areas: Array = [0]
	var next: int = 1
	for s in w * h:
		if label[s] != 0 or rgba[s * 4 + 3] <= 24:
			continue
		var stack := PackedInt32Array([s])
		label[s] = next
		var n: int = 0
		while stack.size() > 0:
			var p: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			n += 1
			var x: int = p % w
			var y: int = p / w
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var xx: int = x + dx
					var yy: int = y + dy
					if xx < 0 or yy < 0 or xx >= w or yy >= h:
						continue
					var q: int = yy * w + xx
					if label[q] == 0 and rgba[q * 4 + 3] > 24:
						label[q] = next
						stack.append(q)
		areas.append(n)
		next += 1
	return {"label": label, "areas": areas}


## Drops every component smaller than `min_share` of the largest one (sparkles,
## swing marks, specks). Returns {"rgba": cleaned, "dropped": [areas], "kept": n}.
static func keep_bodies(rgba: PackedByteArray, w: int, h: int, min_share: float) -> Dictionary:
	var c: Dictionary = components(rgba, w, h)
	var areas: Array = c["areas"]
	var label: PackedInt32Array = c["label"]
	var biggest: int = 0
	for k in range(1, areas.size()):
		biggest = maxi(biggest, int(areas[k]))
	var out: PackedByteArray = rgba.duplicate()
	var dropped: Array = []
	var kept: int = 0
	for k in range(1, areas.size()):
		if float(areas[k]) < float(biggest) * min_share:
			dropped.append(areas[k])
	for p in w * h:
		var l: int = label[p]
		if l != 0 and float(areas[l]) < float(biggest) * min_share:
			out[p * 4 + 3] = 0
	for k in range(1, areas.size()):
		if float(areas[k]) >= float(biggest) * min_share:
			kept += 1
	return {"rgba": out, "dropped": dropped, "kept": kept}


## Tight bounding box of alpha > 24 as Rect2i (size 0 if empty).
static func bbox(rgba: PackedByteArray, w: int, h: int) -> Rect2i:
	var x0: int = w
	var y0: int = h
	var x1: int = -1
	var y1: int = -1
	for y in h:
		for x in w:
			if rgba[(y * w + x) * 4 + 3] > 24:
				x0 = mini(x0, x); x1 = maxi(x1, x)
				y0 = mini(y0, y); y1 = maxi(y1, y)
	if x1 < 0:
		return Rect2i()
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


## Fills the RGB of fully transparent pixels from the nearest visible pixel (up to
## `radius` px away), so a filter or a resize never averages in black.
static func bleed_color(rgba: PackedByteArray, w: int, h: int, radius: int) -> PackedByteArray:
	var out: PackedByteArray = rgba.duplicate()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var frontier := PackedInt32Array()
	for p in w * h:
		if rgba[p * 4 + 3] > 24:
			seen[p] = 1
			frontier.append(p)
	for _level in radius:
		var nxt := PackedInt32Array()
		for p in frontier:
			var x: int = p % w
			var y: int = p / w
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var xx: int = x + d.x
				var yy: int = y + d.y
				if xx < 0 or yy < 0 or xx >= w or yy >= h:
					continue
				var q: int = yy * w + xx
				if seen[q] == 0:
					seen[q] = 1
					out[q * 4] = out[p * 4]; out[q * 4 + 1] = out[p * 4 + 1]; out[q * 4 + 2] = out[p * 4 + 2]
					nxt.append(q)
		frontier = nxt
	return out


## Replaces the colour of semi-transparent edge pixels (a < 255) with the colour of
## the nearest fully opaque pixel within `radius`. This is what removes a coloured
## halo (the yellow fringe on the props sheet) without touching the shape.
static func decontaminate(rgba: PackedByteArray, w: int, h: int, radius: int) -> PackedByteArray:
	var out: PackedByteArray = rgba.duplicate()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var frontier := PackedInt32Array()
	for p in w * h:
		if rgba[p * 4 + 3] == 255:
			seen[p] = 1
			frontier.append(p)
	for _level in radius:
		var nxt := PackedInt32Array()
		for p in frontier:
			var x: int = p % w
			var y: int = p / w
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var xx: int = x + d.x
				var yy: int = y + d.y
				if xx < 0 or yy < 0 or xx >= w or yy >= h:
					continue
				var q: int = yy * w + xx
				if seen[q] == 0:
					seen[q] = 1
					if rgba[q * 4 + 3] > 0:
						out[q * 4] = out[p * 4]; out[q * 4 + 1] = out[p * 4 + 1]; out[q * 4 + 2] = out[p * 4 + 2]
					nxt.append(q)
		frontier = nxt
	return out
