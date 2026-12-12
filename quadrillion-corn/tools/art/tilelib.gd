extends RefCounted
## Path detection and exit alignment for the top-down ground tiles. Shared by the
## processor (to align) and the validator (to check) so they cannot disagree.

## Is this pixel the path colour? (warm tan: red high, red > green > blue.)
static func is_path(c: Color) -> bool:
	return c.r > 0.70 and c.r - c.b > 0.22 and c.g > 0.50 and c.g < c.r


## Runs of path pixels along one edge line of a square tile -> [[start, end], ...].
## Cobbles and grass blades make the raw classification ragged, so gaps up to 9 px
## are bridged and anything shorter than 14 px (a flower, a stone) is not a path.
static func path_runs(tile: Image, side: String) -> Array:
	var n: int = tile.get_width()
	var raw: Array = []
	var start: int = -1
	for k in range(n + 1):
		var on: bool = false
		if k < n:
			var c: Color
			match side:
				"N": c = tile.get_pixel(k, 2)
				"S": c = tile.get_pixel(k, n - 3)
				"W": c = tile.get_pixel(2, k)
				_: c = tile.get_pixel(n - 3, k)
			on = is_path(c)
		if on and start < 0:
			start = k
		elif not on and start >= 0:
			raw.append([start, k - 1])
			start = -1
	var merged: Array = []
	for r in raw:
		if merged.size() > 0 and int(r[0]) - int(merged[merged.size() - 1][1]) <= 9:
			merged[merged.size() - 1][1] = r[1]
		else:
			merged.append([r[0], r[1]])
	var runs: Array = []
	for m in merged:
		if int(m[1]) - int(m[0]) + 1 >= 14:
			runs.append(m)
	return runs


static func _bilinear(img: Image, x: float, y: float) -> Color:
	var n: int = img.get_width()
	var fx: float = clampf(x, 0.0, float(n - 1))
	var fy: float = clampf(y, 0.0, float(n - 1))
	var x0: int = int(floor(fx))
	var y0: int = int(floor(fy))
	var x1: int = mini(x0 + 1, n - 1)
	var y1: int = mini(y0 + 1, n - 1)
	var tx: float = fx - float(x0)
	var ty: float = fy - float(y0)
	var top: Color = img.get_pixel(x0, y0).lerp(img.get_pixel(x1, y0), tx)
	var bot: Color = img.get_pixel(x0, y1).lerp(img.get_pixel(x1, y1), tx)
	return top.lerp(bot, ty)


## Moves the path exit on `side` to centre `target_c` and width `target_w`, by a
## displacement that is full strength at the tile edge and fades to nothing at
## `reach` px in. The middle of the tile is untouched. `run` = the current exit.
static func align_exit(tile: Image, side: String, run: Array, target_c: float, target_w: float, reach: float) -> Image:
	var n: int = tile.get_width()
	var out: Image = tile.duplicate()
	var c: float = float(int(run[0]) + int(run[1])) * 0.5
	var w: float = float(int(run[1]) - int(run[0]) + 1)
	for depth in range(0, int(reach)):
		var t: float = float(depth) / reach
		var f: float = 1.0 - t * t * (3.0 - 2.0 * t)   # 1 at the edge, 0 at reach
		for k in n:
			# k runs along the edge; depth goes inward
			# also fade along the edge, so an exit's displacement stays near the
			# exit and does not shear the other path leaving the same tile
			var u: float = clampf(absf(float(k) - target_c) / (1.5 * target_w), 0.0, 1.0)
			var fa: float = f * (1.0 - u * u * (3.0 - 2.0 * u))
			var src_k: float = lerpf(float(k), c + (float(k) - target_c) * (w / target_w), fa)
			match side:
				"N": out.set_pixel(k, depth, _bilinear(tile, src_k, float(depth)))
				"S": out.set_pixel(k, n - 1 - depth, _bilinear(tile, src_k, float(n - 1 - depth)))
				"W": out.set_pixel(depth, k, _bilinear(tile, float(depth), src_k))
				_: out.set_pixel(n - 1 - depth, k, _bilinear(tile, float(n - 1 - depth), src_k))
	return out
