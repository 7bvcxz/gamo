extends SceneTree
## The grain of what things are made of (data/looks.json), made from numbers by this project: no photograph and no download.
##   XDG_DATA_HOME=<scratch> godot --headless --path quadrillion-corn-3d --script res://tools/build_matter.gd
## assets/ground/matter.png  one square picture under the other, in the order of `grains`: grey, its mean in the middle, and each repeats without a seam.
## It is imported as a stack of pictures (Texture2DArray), so that a corner says which one it wants. v runs along what grew or was sawn.
const N := 256

func _init() -> void:
	var looks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/looks.json"))
	var all: Array = looks["grains"]
	var out := PackedByteArray()
	for k in all.size():
		var dice := RandomNumberGenerator.new()      # its own: one picture may be changed and the others stay
		dice.seed = 100 + k
		out.append_array(even(call(all[k], dice)))
	var f := Image.create_from_data(N, N * all.size(), false, Image.FORMAT_L8, out)
	print("matter ", N, "x", N * all.size(), " ", error_string(f.save_png("res://assets/ground/matter.png")))
	quit()

## Soft lumps of `across` by `along` to the picture, -0.5 to 0.5; it repeats.
static func lumps(dice: RandomNumberGenerator, across: int, along: int) -> PackedFloat32Array:
	var knots := PackedFloat32Array()
	for i in across * along:
		knots.append(dice.randf() - 0.5)
	var a := PackedFloat32Array()
	a.resize(N * N)
	for y in N:
		var v := float(y) / N * along
		var j := int(v)
		var fy := smoothstep(0.0, 1.0, v - j)
		for x in N:
			var u := float(x) / N * across
			var i := int(u)
			var fx := smoothstep(0.0, 1.0, u - i)
			a[y * N + x] = lerpf(lerpf(knots[j * across + i], knots[j * across + (i + 1) % across], fx), lerpf(knots[(j + 1) % along * across + i], knots[(j + 1) % along * across + (i + 1) % across], fx), fy)
	return a

static func add(to: PackedFloat32Array, what: PackedFloat32Array, much: float) -> void:
	for i in to.size():
		to[i] += what[i] * much

## As dark and as light as a byte can say, with the middle at 127: two in a hundred of the dots may be cut off at either end.
static func even(a: PackedFloat32Array) -> PackedByteArray:
	var sorted := a.duplicate()
	sorted.sort()
	var sum := 0.0
	for x in a:
		sum += x
	var mean := sum / a.size()
	var most := maxf(sorted[int(a.size() * 0.98)] - mean, mean - sorted[int(a.size() * 0.02)])
	var out := PackedByteArray()
	out.resize(a.size())
	for i in a.size():
		out[i] = clampi(roundi(127.5 + (a[i] - mean) / most * 118.0), 0, 255)
	return out

## Rings cut along: lines that wander a little, close in one place and far apart in another, and a knot or two that they go round.
static func wood(dice: RandomNumberGenerator) -> PackedFloat32Array:
	var wander := lumps(dice, 3, 3)
	add(wander, lumps(dice, 7, 5), 0.35)
	var wide := lumps(dice, 9, 2)
	var pores := lumps(dice, 128, 10)
	var a := PackedFloat32Array()
	a.resize(N * N)
	var knots := [[Vector2(0.27, 0.22), 0.055], [Vector2(0.74, 0.71), 0.040]]
	for y in N:
		for x in N:
			var at := Vector2(x, y) / N
			var u := at.x + wander[y * N + x] * 0.085
			var dark := 0.0
			for k: Array in knots:
				var off := at - (k[0] as Vector2)
				off -= off.round()
				var d := Vector2(off.x, off.y * 0.42).length() / float(k[1])
				u += 0.045 * signf(off.x) * exp(-d * d * 0.55)            # the lines go round it
				dark += 1.15 * exp(-pow(d * 1.9, 4.0)) + 0.35 * exp(-pow((d - 0.95) * 5.0, 2.0))
			var ring := fposmod(u * 11.0, 1.0)                            # an early, wide, light part and a late, thin, dark one
			var line := smoothstep(0.0, 0.70, ring) * (1.0 - smoothstep(0.86, 1.0, ring))
			a[y * N + x] = -0.42 * line - dark + 0.55 * wide[y * N + x] + 0.42 * pores[y * N + x]
	return a

## Pits and grains of every size.
static func stone(dice: RandomNumberGenerator) -> PackedFloat32Array:
	var a := lumps(dice, 5, 5)
	for o: Array in [[11, 0.7], [23, 0.55], [47, 0.42], [96, 0.42]]:
		add(a, lumps(dice, o[0], o[0]), o[1])
	for i in 260:                                                       # what broke out of it: dark above, light below, as a hollow is
		var at := Vector2(dice.randf(), dice.randf()) * N
		var r := dice.randf_range(1.6, 5.2)
		for y in range(-int(r) - 1, int(r) + 2):
			for x in range(-int(r) - 1, int(r) + 2):
				var d := Vector2(x, y).length() / r
				if d < 1.0:
					a[posmod(int(at.y) + y, N) * N + posmod(int(at.x) + x, N)] += (0.65 * y / r - 0.28) * (1.0 - d * d)
	return a

## Long plates with furrows between them that meet and part again.
static func bark(dice: RandomNumberGenerator) -> PackedFloat32Array:
	var wander := lumps(dice, 4, 4)
	add(wander, lumps(dice, 9, 9), 0.4)
	var rough := lumps(dice, 40, 24)
	add(rough, lumps(dice, 96, 48), 0.7)
	var a := PackedFloat32Array()
	a.resize(N * N)
	for y in N:
		for x in N:
			var i := y * N + x
			var u := float(x) / N * 9.0 + wander[i] * 1.05
			var furrow := absf(sin(u * PI))
			var w := float(x) / N * 5.0 - wander[i] * 1.2
			furrow = minf(furrow, absf(sin(w * PI)) * 1.25 + 0.10)
			a[i] = smoothstep(0.0, 0.62, furrow) + rough[i] * 0.42
	return a

## A crown from outside: small leaves over each other, each light at its upper edge, dark in between.
static func leaves(dice: RandomNumberGenerator) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(N * N)
	a.fill(-0.75)
	for layer in 3:
		for i in 440:
			var at := Vector2(dice.randf(), dice.randf()) * N
			var r := dice.randf_range(6.5, 11.0)
			var turn := dice.randf() * TAU
			var own := -0.42 + 0.30 * layer + dice.randf_range(-0.16, 0.16)
			for y in range(-int(r) - 1, int(r) + 2):
				for x in range(-int(r) - 1, int(r) + 2):
					var p := Vector2(x, y).rotated(turn) / r
					var inside := 1.0 - absf(p.y) / maxf(0.02, 0.46 * (1.0 - p.x * p.x))      # pointed at both ends
					if absf(p.x) < 1.0 and inside > 0.0:
						var light := own - 0.22 * y / r - (0.16 if absf(p.y) < 0.05 else 0.0)
						a[posmod(int(at.y) + y, N) * N + posmod(int(at.x) + x, N)] = light - 0.22 * (1.0 - smoothstep(0.0, 0.35, inside))
	return a

## Threads over and under each other.
static func cloth(dice: RandomNumberGenerator) -> PackedFloat32Array:
	const THREADS := 32
	var a := lumps(dice, 6, 6)
	for y in N:
		for x in N:
			var i := int(float(x) / N * THREADS)
			var j := int(float(y) / N * THREADS)
			var u := fposmod(float(x) / N * THREADS, 1.0) - 0.5
			var v := fposmod(float(y) / N * THREADS, 1.0) - 0.5
			var over := (i + j) % 2 == 0
			a[y * N + x] = a[y * N + x] * 0.35 + (cos(u * PI) * 0.8 + cos(v * PI) * 0.2 if over else cos(v * PI) * 0.62 + cos(u * PI) * 0.1)
	return a

## A leaf of corn from above: its rib in the middle of the picture's edge (u = 0), fine veins beside it that run its whole length, some stronger.
static func veins(dice: RandomNumberGenerator) -> PackedFloat32Array:
	var a := lumps(dice, 5, 4)
	add(a, lumps(dice, 40, 5), 0.5)
	for y in N:
		for x in N:
			var u := float(x) / N
			var off := minf(u, 1.0 - u)                      # from the rib, 0.5 is farthest
			var fine := cos(TAU * u * 22.0) * 0.30
			var strong := exp(-pow((fposmod(u * 6.0, 1.0) - 0.5) * 9.0, 2.0)) * 0.55
			a[y * N + x] = a[y * N + x] * 0.5 + fine + strong + 2.2 * exp(-pow(off * 42.0, 2.0)) - 0.9 * exp(-pow((off - 0.045) * 40.0, 2.0))
	return a

## Kernels in rows, four by four to the picture, every second row half a kernel on: each round, with a light spot, and dark between them.
static func kernels(dice: RandomNumberGenerator) -> PackedFloat32Array:
	var own := lumps(dice, 4, 4)
	var a := PackedFloat32Array()
	a.resize(N * N)
	for y in N:
		for x in N:
			var u := float(x) / N * 4.0
			var v := float(y) / N * 4.0 + 0.5 * (int(u) % 2)
			var p := Vector2(fposmod(u, 1.0) - 0.5, fposmod(v, 1.0) - 0.5) * 2.0
			var d := pow(pow(absf(p.x), 2.6) + pow(absf(p.y), 2.6), 1.0 / 2.6)
			a[y * N + x] = 1.0 - 1.5 * smoothstep(0.62, 1.02, d) + 0.35 * exp(-(p - Vector2(-0.25, 0.30)).length_squared() * 7.0) + 0.25 * own[y * N + x]
	return a

## Brushed one way, with a scratch here and there.
static func metal(dice: RandomNumberGenerator) -> PackedFloat32Array:
	var a := lumps(dice, 4, 4)
	add(a, lumps(dice, 5, 90), 0.9)
	add(a, lumps(dice, 9, 180), 0.7)
	for i in 26:
		var at := Vector2(dice.randf(), dice.randf()) * N
		var way := Vector2.from_angle(dice.randf_range(-0.6, 0.6))
		for k in int(dice.randf_range(12.0, 60.0)):
			var p := at + way * k
			a[posmod(int(p.y), N) * N + posmod(int(p.x), N)] += 0.85
	return a
