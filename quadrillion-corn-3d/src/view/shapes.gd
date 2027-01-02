extends RefCounted
## Solid shapes with a colour in every corner, gathered into one mesh: a building is one draw call and has no texture. Every shape of the game
## is made here from numbers, by this project; there is no model or picture from anywhere else.
## A colour's alpha is how dull it is: 1 is wood and cloth, less shines (paint.gdshader). What is round is smooth from six sides on.
## And every part says what it is made of (of(), the names of data/looks.json): which grain is seen on it close by, and what a theme may put in its place.

const Look := preload("res://src/theme/look.gd")
static var _looks: Dictionary = {}

var _at := PackedVector3Array()
var _normal := PackedVector3Array()
var _colour := PackedColorArray()
var _metres := PackedVector2Array()        # across and along its own piece: where the grain lies
var _which := PackedVector2Array()         # x: the number of its matter
var _now := Vector2.ZERO                   # that of what is added next

static func looks() -> Dictionary:
	if _looks.is_empty():
		_looks = JSON.parse_string(FileAccess.get_file_as_string("res://data/looks.json"))
	return _looks

## What is added from here on is made of this. It says what it was before, for who puts it back.
func of(matter: String) -> String:
	var was: String = (looks()["matters"] as Dictionary).keys()[int(_now.x)]
	var n: int = (looks()["matters"] as Dictionary).keys().find(matter)
	assert(n >= 0, "data/looks.json has no matter " + matter)
	_now = Vector2(maxi(n, 0), 0)
	return was

func _add(p: Vector3, n: Vector3, c: Color, metres: Vector2) -> void:
	_at.append(p)
	_normal.append(n)
	_colour.append(c)
	_metres.append(metres)
	_which.append(_now)

## Where a place of a flat side is, across and along: seen from the side it faces most. Along is up, and on what lies flat it is z.
static func _seen_from(n: Vector3, p: Vector3) -> Vector2:
	var a := n.abs()
	if a.y >= a.x and a.y >= a.z:
		return Vector2(p.x, p.z)
	return Vector2(p.z, p.y) if a.x > a.z else Vector2(p.x, p.y)

func tri(a: Vector3, b: Vector3, c: Vector3, colour: Color, normal := Vector3.ZERO) -> void:
	var faces := (c - a).cross(b - a)
	var n := normal if normal != Vector3.ZERO else faces.normalized()
	for p: Vector3 in [a, b, c] if faces.dot(n) >= 0.0 else [a, c, b]:      # the side with the normal is the side that is seen
		_add(p, n, colour, _seen_from(faces, p))

## Four corners of a piece that is sawn or cut: the grain runs along its longer side, and no two pieces show the same part of it.
func _side(p: Array, metres: Array, colour: Color, n: Vector3) -> void:
	var faces := ((p[2] - p[0]) as Vector3).cross(p[1] - p[0])
	for i: int in ([0, 1, 2, 0, 2, 3] if faces.dot(n) >= 0.0 else [0, 2, 1, 0, 3, 2]):
		_add(p[i], n, colour, metres[i])

static func _own(at: Vector3) -> Vector2:
	return Vector2(fposmod(at.x * 0.731 + at.y * 1.377 + at.z * 0.517, 7.0), fposmod(at.x * 1.193 + at.y * 0.419 + at.z * 0.877, 7.0))

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color, normal := Vector3.ZERO) -> void:
	var n := normal if normal != Vector3.ZERO else (c - a).cross(b - a).normalized()
	var on := _own(a)
	var along := (a.distance_to(d) + b.distance_to(c)) * 0.5
	_side([a, b, c, d], [on, on + Vector2(a.distance_to(b), 0), on + Vector2(d.distance_to(c), along), on + Vector2(0, along)], colour, n)

const ENDS := [3, 12, 48]                  # the two faces across x, y and z, for `without`
const BOTTOM := 4
func box(centre: Vector3, size: Vector3, colour: Color, turn := Basis.IDENTITY, without := 0) -> void:      # `without`: the faces nobody can see
	var h := size * 0.5
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			if without & (1 << (axis * 2 + (1 if side > 0.0 else 0))):
				continue
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			if side > 0.0:
				var w := u
				u = v
				v = w
			var o := Vector3(n.x * h.x, n.y * h.y, n.z * h.z)
			var four := [o - u - v, o + u - v, o + u + v, o - u + v]
			_side(four.map(func(p: Vector3) -> Vector3: return centre + turn * p), four.map(func(p: Vector3) -> Vector2: return _along(p, axis, size) + _own(centre)), colour, turn * n)

## A place of a side across `axis` of a piece of that size: x across the grain, y along it, which is where the piece is longest.
static func _along(p: Vector3, axis: int, size: Vector3) -> Vector2:
	var a := (axis + 1) % 3
	var b := (axis + 2) % 3
	return Vector2(p[a], p[b]) if size[b] >= size[a] else Vector2(p[b], p[a])

## A round bar from one place to another, thick `r0` where it begins and `r1` where it ends; closed at both.
func bar(from: Vector3, to: Vector3, r0: float, r1: float, sides: int, colour: Color, colour_end := Color(0, 0, 0, 0)) -> void:
	var along := (to - from).normalized()
	var x := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.UP).normalized()
	var z := x.cross(along)
	var last := colour if colour_end.a == 0.0 else colour_end
	for i in sides:
		var a := x * cos(TAU * i / sides) + z * sin(TAU * i / sides)
		var b := x * cos(TAU * (i + 1) / sides) + z * sin(TAU * (i + 1) / sides)
		var lean := along * (r0 - r1) / maxf(0.0001, from.distance_to(to))      # a cone's side looks up a little
		var na := (a + lean).normalized() if sides > 5 else (a + b).normalized()
		var nb := (b + lean).normalized() if sides > 5 else na
		var m := _round(i, sides, (r0 + r1) * 0.5, from, to)
		_corners([from + a * r0, from + b * r0, to + b * r1], [colour, colour, last], [na, nb, nb], [m[0], m[1], m[2]])
		if r1 > 0.0:
			_corners([from + a * r0, to + b * r1, to + a * r1], [colour, last, last], [na, nb, na], [m[0], m[2], m[3]])
			tri(to, to + a * r1, to + b * r1, last, along)
		tri(from, from + b * r0, from + a * r0, colour, -along)

## A bar open at both ends, for what is seen only from the side.
## `inside`: its wall is seen from within, as the hollow of a tube is.
func pipe(from: Vector3, to: Vector3, r0: float, r1: float, sides: int, colour: Color, inside := false) -> void:
	var along := (to - from).normalized()
	var x := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.UP).normalized()
	var z := x.cross(along)
	for i in sides:
		var a := x * cos(TAU * i / sides) + z * sin(TAU * i / sides)
		var b := x * cos(TAU * (i + 1) / sides) + z * sin(TAU * (i + 1) / sides)
		var out := -1.0 if inside else 1.0
		var flat := (a + b).normalized() * out if sides > 2 else z * (1.0 if i == 0 else -1.0)
		var na := a * out if sides > 5 else flat
		var nb := b * out if sides > 5 else flat
		var m := _round(i, sides, (r0 + r1) * 0.5, from, to)
		_corners([from + a * r0, from + b * r0, to + b * r1], [colour, colour, colour], [na, nb, nb], [m[0], m[1], m[2]])
		_corners([from + a * r0, to + b * r1, to + a * r1], [colour, colour, colour], [na, nb, na], [m[0], m[2], m[3]])

## Round a bar and along it. From the back it goes round both ways and meets in front: there is no seam.
static func _round(i: int, sides: int, r: float, from: Vector3, to: Vector3) -> Array:
	var step := TAU * r / sides
	var u0 := step * minf(i, sides - i)
	var u1 := step * minf(i + 1, sides - i - 1)
	if u0 == u1:                                # an odd number of sides: the one in the middle
		u1 += step
	var up := absf(to.y - from.y) > absf(to.x - from.x) + absf(to.z - from.z)
	var v0 := from.y if up else _own(from).y       # what stands on another piece goes on where that one ended
	var v1 := to.y if up else v0 + from.distance_to(to)
	return [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]

func _corners(places: Array, colours: Array, normals: Array, metres: Array = []) -> void:
	var out: Vector3 = normals[0] + normals[1] + normals[2]
	var flip: bool = ((places[2] - places[0]) as Vector3).cross(places[1] - places[0]).dot(out) < 0.0
	for i: int in ([0, 2, 1] if flip else [0, 1, 2]):
		_add(places[i], normals[i], colours[i], metres[i] if not metres.is_empty() else _seen_from(out, places[i]))

## A lump: a ball of `rings` by `sides`, squeezed to `size` (its half axes).
func lump(centre: Vector3, size: Vector3, sides: int, rings: int, colour: Color, turn := Basis.IDENTITY) -> void:
	for r in rings:
		var a0 := PI * r / rings - PI / 2.0
		var a1 := PI * (r + 1) / rings - PI / 2.0
		for s in sides:
			var b0 := TAU * s / sides
			var b1 := TAU * (s + 1) / sides
			var on := func(a: float, b: float) -> Vector3: return Vector3(cos(a) * cos(b), sin(a), cos(a) * sin(b))
			var q := [on.call(a0, b0), on.call(a0, b1), on.call(a1, b1), on.call(a1, b0)]
			var flat: Vector3 = (turn * (((q[0] + q[1] + q[2] + q[3]) as Vector3) / size)).normalized()
			var n := q.map(func(v: Vector3) -> Vector3: return (turn * (v / size)).normalized() if sides > 5 else flat)
			var p := q.map(func(v: Vector3) -> Vector3: return centre + turn * (v * size))
			var u0 := minf(b0, TAU - b0) * (size.x + size.z) * 0.5      # round it both ways from the back, as a bar's
			var u1 := minf(b1, TAU - b1) * (size.x + size.z) * 0.5
			if sides - 1 - s == s:                      # an odd number of them: the one in the middle, as in _round. One side of every cob had no kernels
				u1 += TAU / sides * (size.x + size.z) * 0.5
			var m := [Vector2(u0, a0 * size.y), Vector2(u1, a0 * size.y), Vector2(u1, a1 * size.y), Vector2(u0, a1 * size.y)]
			if r > 0:
				_corners([p[0], p[1], p[2]], [colour, colour, colour], [n[0], n[1], n[2]], [m[0], m[1], m[2]])
			if r < rings - 1:
				_corners([p[0], p[2], p[3]], [colour, colour, colour], [n[0], n[2], n[3]], [m[0], m[2], m[3]])

## Soft hills and hollows of space, -1 to 1: the same for the same place and the same `seed`.
static func uneven(p: Vector3, seed: int) -> float:
	var q := p + Vector3(seed * 1.71, seed * 0.93, seed * 2.37)
	return 0.5 * sin(q.x * 2.1 + 1.3 * sin(q.z * 1.7)) * cos(q.y * 1.9 + 0.7 * sin(q.x * 1.3)) + 0.32 * sin(q.z * 3.7 + q.y * 2.9) * cos(q.x * 4.1) + 0.18 * sin(q.x * 7.3 + q.y * 6.1 - q.z * 6.7)

## A lump as it grew or broke: its skin lies up to `rough` of its size farther out or in. `facets`: 0 is soft, 1 is as a broken stone, every side of its own.
func knob(centre: Vector3, size: Vector3, sides: int, rings: int, colour: Color, rough: float, seed: int, facets := 0.0, turn := Basis.IDENTITY) -> void:
	var at: Array = []                         # the places, ring over ring; the first and the last ring are a point each
	for r in rings + 1:
		var a := PI * r / rings - PI / 2.0
		for s in sides:
			var way := Vector3(cos(a) * cos(TAU * s / sides), sin(a), cos(a) * sin(TAU * s / sides))
			if r == 0 or r == rings:
				way = Vector3(0, -1 if r == 0 else 1, 0)
			at.append(centre + turn * (way * size * (1.0 + rough * uneven(way * 1.4 + centre, seed))))
	var soft: Array = []
	soft.resize(at.size())
	soft.fill(Vector3.ZERO)
	var three: Array = []
	for r in rings:
		for s in sides:
			var i := r * sides + s
			var j := r * sides + (s + 1) % sides
			for t: Array in ([[i, j, j + sides]] if r > 0 else []) + ([[i, j + sides, i + sides]] if r < rings - 1 else []):
				var n: Vector3 = ((at[t[2]] - at[t[0]]) as Vector3).cross(at[t[1]] - at[t[0]])
				three.append([t, n.normalized()])
				for k: int in t:
					soft[k] += n
	for r: int in [0, rings]:                  # the two points are one place each
		var sum := Vector3.ZERO
		for s in sides:
			sum += soft[r * sides + s]
		for s in sides:
			soft[r * sides + s] = sum
	for t: Array in three:
		var k: Array = t[0]
		var n := k.map(func(i: int) -> Vector3: return ((soft[i] as Vector3).normalized().lerp(t[1], facets)).normalized())
		_corners([at[k[0]], at[k[1]], at[k[2]]], [colour, colour, colour], n)

## Twigs with leaves that stand out of a crown all round: from inside the outline of the tree they are not seen, and at its edge they are what makes it one.
## Each is a pointed piece seen from both of its sides, in the light of the crown it is on.
func twigs(centre: Vector3, size: Vector3, count: int, long: float, wide: float, dark: Color, light: Color, seed: int, lowest := -0.55) -> void:
	for i in count:
		var up := lerpf(lowest, 0.98, (i + 0.5) / count)
		var a := i * 2.39996 + seed * 0.7
		var way := Vector3(sqrt(1.0 - up * up) * cos(a), up, sqrt(1.0 - up * up) * sin(a))
		var h := hash(i * 131 + seed * 977)
		var from := centre + way * size * 0.93
		var side := way.cross(Vector3.UP if absf(up) < 0.9 else Vector3.RIGHT).normalized().rotated(way, ((h & 255) / 255.0 - 0.5) * 2.4)
		var out := (way + side * (((h >> 8) & 255) / 255.0 - 0.5) * 1.3 + Vector3.DOWN * 0.10).normalized()
		var far := long * (0.7 + 0.6 * ((h >> 16) & 255) / 255.0)
		var c := dark.lerp(light, clampf(0.45 + 0.5 * up + 0.35 * (((h >> 4) & 255) / 255.0 - 0.5), 0.0, 1.0))
		for face: float in [1.0, -1.0]:
			var p := [from - side * wide * 0.5 * face, from + out * far * 0.55 - side * wide * face, from + out * far, from + out * far * 0.5 + side * wide * face, from + side * wide * 0.5 * face]
			for k: Array in [[0, 1, 4], [1, 3, 4], [1, 2, 3]]:
				for m: int in k:
					_add(p[m], way, c, _seen_from(out.cross(side), p[m]))

## A skirt of needles or shingles round `axis`: from `inner` at the height `top` out and down to `outer` at `low`, its hem in points.
func skirt(axis: Vector3, top: float, inner: float, low: float, outer: float, points: int, sag: float, dark: Color, light: Color, turn := 0.0) -> void:
	for i in points:
		var a := TAU * i / points + turn
		var b := TAU * (i + 1) / points + turn
		var mid := (a + b) * 0.5
		var on := func(t: float, r: float, y: float) -> Vector3: return axis + Vector3(cos(t) * r, y, sin(t) * r)
		var half := lerpf(inner, outer, 0.52)
		var y := lerpf(top, low, 0.52) + sag
		var up := func(t: float, lift: float) -> Vector3: return Vector3(cos(t), lift, sin(t)).normalized()
		var p := [on.call(a, inner, top), on.call(b, inner, top), on.call(b, half, y), on.call(a, half, y), on.call(b, outer * 0.90, low + 0.10 * (top - low)), on.call(a, outer * 0.90, low + 0.10 * (top - low)), on.call(mid, outer * 1.06, low - 0.04 * (top - low))]
		var c := [dark, dark, dark.lerp(light, 0.45), dark.lerp(light, 0.45), light, light, light.lightened(0.06)]
		var n := [up.call(a, 1.1), up.call(b, 1.1), up.call(b, 0.8), up.call(a, 0.8), up.call(b, 0.45), up.call(a, 0.45), up.call(mid, 0.4)]
		var r := func(k: int) -> Vector2: return Vector2((a if k in [0, 3, 5] else (b if k in [1, 2, 4] else mid)) * outer * 0.6, -(p[k] as Vector3).distance_to(axis + Vector3(0, top, 0)))
		for t: Array in [[0, 1, 2], [0, 2, 3], [3, 2, 4], [3, 4, 5], [5, 4, 6]]:
			_corners([p[t[0]], p[t[1]], p[t[2]]], [c[t[0]], c[t[1]], c[t[2]]], [n[t[0]], n[t[1]], n[t[2]]], [r.call(t[0]), r.call(t[1]), r.call(t[2])])

## A palm's leaf: a rib that rises and hangs, and `pairs` of blades on it that point forward and down. Seen from above and from below.
func frond(from: Vector3, out: Vector3, length: float, width: float, rise: float, droop: float, pairs: int, dark: Color, light: Color) -> void:
	var side := out.cross(Vector3.UP).normalized()
	var on := func(t: float) -> Vector3: return from + out * length * t + Vector3.UP * (rise * t - droop * t * t)
	for i in pairs:
		var t := (i + 0.4) / pairs
		var here: Vector3 = on.call(t)
		var next: Vector3 = on.call(minf(1.0, t + 0.80 / pairs))
		var wide := width * (0.42 + 0.58 * sin(PI * pow(t, 0.75)))
		var c := dark.lerp(light, t)
		for half: float in [-1.0, 1.0]:
			var tip: Vector3 = here + side * half * wide + (next - here).normalized() * wide * 0.75 + Vector3.DOWN * wide * 0.42
			for face: float in [1.0, -1.0]:
				var n := (Vector3.UP * 1.2 + side * half * 0.5).normalized() if face > 0.0 else (Vector3.UP * 0.5 + side * half * 0.3 + out * 0.3).normalized()
				var three := [here, next, tip] if (half > 0.0) == (face > 0.0) else [here, tip, next]
				for p: Vector3 in three:
					_add(p, n, c if p != tip else c.lerp(light, 0.5), Vector2((p - here).dot(side), length * t))

## A leaf that bends over: `steps` pieces from `from` in the direction `out`, up first and then down.
func leaf(from: Vector3, out: Vector3, length: float, width: float, rise: float, droop: float, steps: int, dark: Color, light: Color) -> void:
	var side := out.cross(Vector3.UP).normalized()
	var was := from
	var was_w := width * 0.35
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := from + out * length * t + Vector3.UP * (rise * t - droop * t * t)
		var w := width * (1.0 - t) * 1.5 if t > 0.34 else width
		w = minf(w, width) if i < steps else 0.0
		var n := (Vector3.UP * 1.4 + out * 0.5).normalized()
		var c0 := dark.lerp(light, (t - 1.0 / steps))
		var c1 := dark.lerp(light, t)
		var v0 := length * (t - 1.0 / steps)
		var v1 := length * t
		_leaf_part([was - side * was_w, was + side * was_w, p + side * w], [c0, c0, c1], n, [Vector2(-was_w, v0), Vector2(was_w, v0), Vector2(w, v1)])
		if w > 0.0:
			_leaf_part([was - side * was_w, p + side * w, p - side * w], [c0, c1, c1], n, [Vector2(-was_w, v0), Vector2(w, v1), Vector2(-w, v1)])
		was = p
		was_w = w

## A long leaf as corn has them: folded along its rib, one half in the light and one in its own shade, up first and then over.
func blade(from: Vector3, out: Vector3, length: float, width: float, rise: float, droop: float, steps: int, dark: Color, light: Color, rib: Color) -> void:
	var side := out.cross(Vector3.UP).normalized()
	var was := from
	var was_w := width * 0.45
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := from + out * length * t + Vector3.UP * (rise * t - droop * t * t)
		var w := 0.0 if i == steps else width * (1.0 if t < 0.5 else 0.80)
		var c0 := dark.lerp(light, t - 1.0 / steps)
		var c1 := dark.lerp(light, t)
		for half: float in [-1.0, 1.0]:
			var n := (Vector3.UP * 1.3 + out * 0.35 + side * 0.55 * half).normalized()
			var a0 := c0 if half > 0.0 else c0.darkened(0.16)
			var a1 := c1 if half > 0.0 else c1.darkened(0.16)
			var up := Vector3.UP * 0.35                       # the edges stand up from the rib
			var v0 := length * (t - 1.0 / steps)
			var v1 := length * t
			_leaf_part([was, was + side * half * was_w + up * was_w, p], [rib, a0, rib.lerp(light, t)], n, [Vector2(0, v0), Vector2(half * was_w, v0), Vector2(0, v1)])
			if w > 0.0:
				_leaf_part([was + side * half * was_w + up * was_w, p + side * half * w + up * w, p], [a0, a1, rib.lerp(light, t)], n, [Vector2(half * was_w, v0), Vector2(half * w, v1), Vector2(0, v1)])
		was = p
		was_w = w

func _leaf_part(places: Array, colours: Array, normal: Vector3, metres: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) -> void:      # metres: from the rib, and from where it grows
	for i in 3:
		_add(places[i], normal, colours[i], metres[i])

## All of another shape, moved: what stands still and is of one material is one mesh.
func join(other: RefCounted, at: Vector3, turn := Basis.IDENTITY) -> void:
	for p: Vector3 in other._at:
		_at.append(turn * p + at)
	if turn == Basis.IDENTITY:
		_normal.append_array(other._normal)
	else:
		for n: Vector3 in other._normal:
			_normal.append(turn * n)
	_colour.append_array(other._colour)
	_metres.append_array(other._metres)
	_which.append_array(other._which)

func corners() -> int:
	return _at.size()

## The light that never moves, put into the colours of what was added since corner `from`: `how` (place, normal, colour) -> colour. The dark under
## an eave, in a corner and near the ground costs nothing when it is drawn.
func shade(from: int, how: Callable) -> void:
	for i in range(from, _at.size()):
		_colour[i] = how.call(_at[i], _normal[i], _colour[i])

## What light goes through is lit as if it lay open to the sky, more so the more `much` is.
func to_the_sky(from: int, much: float) -> void:
	for i in range(from, _normal.size()):
		_normal[i] = (_normal[i] + Vector3.UP * much).normalized()

## A box with its edges cut off: what is held or touched has no knife's edge, and the cut catches the light.
func block(centre: Vector3, size: Vector3, colour: Color, cut := 0.02, turn := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var c := minf(cut, minf(h.x, minf(h.y, h.z)) * 0.9)
	var light := colour.lightened(0.16)
	light.a = colour.a
	for axis in 3:
		var a := (axis + 1) % 3
		var b := (axis + 2) % 3
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var p := func(u: float, v: float) -> Vector3:
				var o := Vector3.ZERO
				o[axis] = side * h[axis]
				o[a] = u * (h[a] - c)
				o[b] = v * (h[b] - c)
				return o
			var four := [p.call(-1, -1), p.call(1, -1), p.call(1, 1), p.call(-1, 1)]
			_side(four.map(func(o: Vector3) -> Vector3: return centre + turn * o), four.map(func(o: Vector3) -> Vector2: return _along(o, axis, size) + _own(centre)), colour, turn * n)
		for u: float in [-1.0, 1.0]:                  # the four edges along this axis
			for v: float in [-1.0, 1.0]:
				var e := func(end: float, on_a: bool) -> Vector3:
					var o := Vector3.ZERO
					o[axis] = end * (h[axis] - c)
					o[a] = u * (h[a] if on_a else h[a] - c)
					o[b] = v * (h[b] - c if on_a else h[b])
					return o
				var n := Vector3.ZERO
				n[a] = u
				n[b] = v
				var four := [e.call(-1, true), e.call(1, true), e.call(1, false), e.call(-1, false)]
				_side(four.map(func(o: Vector3) -> Vector3: return centre + turn * o), four.map(func(o: Vector3) -> Vector2: return _along(o, a, size) + _own(centre)), light, turn * n.normalized())

## Here a theme that has no shape of its own for this one changes how it looks: its colours by what each part is of, and how it is cut (src/theme/dress.gd).
var own_alpha := false                     # the alpha is not how dull it is
var as_is := false                         # all of it is the theme's already
func mesh(material: Material = null) -> ArrayMesh:
	if Look.worn().restyles and not as_is:
		var is_now: Array = Look.worn().restyle(_at.duplicate(), _normal.duplicate(), _colour.duplicate(), _which, (looks()["matters"] as Dictionary).keys(), own_alpha)
		return _mesh(material, is_now[0], is_now[1], is_now[2])
	return _mesh(material, _at, _normal, _colour)

func _mesh(material: Material, at: PackedVector3Array, normal: PackedVector3Array, colour: PackedColorArray) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = at
	a[Mesh.ARRAY_NORMAL] = normal
	a[Mesh.ARRAY_COLOR] = colour
	if not material is BaseMaterial3D:             # what is bright has no grain
		a[Mesh.ARRAY_TEX_UV] = _metres
		a[Mesh.ARRAY_TEX_UV2] = _which
	var loose := ArrayMesh.new()
	loose.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var tool := SurfaceTool.new()                  # corners that are the same are sent once
	tool.create_from(loose, 0)
	tool.index()
	var m := tool.commit()
	if material != null:
		m.surface_set_material(0, material)
	return m

## The one material of everything that is not corn: the corner's colour in the light.
## The same without light: small bright things (popcorn, coins, signs) would be grey on the side away from the sun.
static func bright() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

static func paint(outside := false) -> ShaderMaterial:
	var m := Look.material("paint_out" if outside else "paint")
	m.set_shader_parameter("above", Look.c(&"air.above"))
	m.set_shader_parameter("below", Look.c(&"air.below"))
	dress(m)
	return m

## The grains and how each matter shows its own (matter.gdshaderinc).
static func dress(m: ShaderMaterial) -> void:
	var all := PackedVector4Array()
	var grains: Array = looks()["grains"]
	var matters: Dictionary = Look.worn().matters(looks()["matters"])
	for id: String in matters:
		var k: Dictionary = matters[id]
		all.append(Vector4(grains.find(k["grain"]), k["across_m"], k["along_m"], k["much"]))
	all.resize(24)
	m.set_shader_parameter("grains", Look.picture("matter"))
	m.set_shader_parameter("matters", all)
