extends RefCounted
## Solid shapes with a colour in every corner, gathered into one mesh: a building is one draw call and has no texture. Every shape of the game
## is made here from numbers, by this project; there is no model or picture from anywhere else.
## A colour's alpha is how dull it is: 1 is wood and cloth, less shines (paint.gdshader). What is round is smooth from six sides on.

var _at := PackedVector3Array()
var _normal := PackedVector3Array()
var _colour := PackedColorArray()

func tri(a: Vector3, b: Vector3, c: Vector3, colour: Color, normal := Vector3.ZERO) -> void:
	var faces := (c - a).cross(b - a)
	var n := normal if normal != Vector3.ZERO else faces.normalized()
	for p: Vector3 in [a, b, c] if faces.dot(n) >= 0.0 else [a, c, b]:      # the side with the normal is the side that is seen
		_at.append(p)
		_normal.append(n)
		_colour.append(colour)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color, normal := Vector3.ZERO) -> void:
	tri(a, b, c, colour, normal)
	tri(a, c, d, colour, normal)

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
			quad(centre + turn * (o - u - v), centre + turn * (o + u - v), centre + turn * (o + u + v), centre + turn * (o - u + v), colour, turn * n)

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
		_corners([from + a * r0, from + b * r0, to + b * r1], [colour, colour, last], [na, nb, nb])
		if r1 > 0.0:
			_corners([from + a * r0, to + b * r1, to + a * r1], [colour, last, last], [na, nb, na])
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
		_corners([from + a * r0, from + b * r0, to + b * r1], [colour, colour, colour], [na, nb, nb])
		_corners([from + a * r0, to + b * r1, to + a * r1], [colour, colour, colour], [na, nb, na])

func _corners(places: Array, colours: Array, normals: Array) -> void:
	var out: Vector3 = normals[0] + normals[1] + normals[2]
	var flip: bool = ((places[2] - places[0]) as Vector3).cross(places[1] - places[0]).dot(out) < 0.0
	for i: int in ([0, 2, 1] if flip else [0, 1, 2]):
		_at.append(places[i])
		_normal.append(normals[i])
		_colour.append(colours[i])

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
			if r > 0:
				_corners([p[0], p[1], p[2]], [colour, colour, colour], [n[0], n[1], n[2]])
			if r < rings - 1:
				_corners([p[0], p[2], p[3]], [colour, colour, colour], [n[0], n[2], n[3]])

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
		_leaf_part([was - side * was_w, was + side * was_w, p + side * w], [c0, c0, c1], n)
		if w > 0.0:
			_leaf_part([was - side * was_w, p + side * w, p - side * w], [c0, c1, c1], n)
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
			_leaf_part([was, was + side * half * was_w + up * was_w, p], [rib, a0, rib.lerp(light, t)], n)
			if w > 0.0:
				_leaf_part([was + side * half * was_w + up * was_w, p + side * half * w + up * w, p], [a0, a1, rib.lerp(light, t)], n)
		was = p
		was_w = w

func _leaf_part(places: Array, colours: Array, normal: Vector3) -> void:
	for i in 3:
		_at.append(places[i])
		_normal.append(normal)
		_colour.append(colours[i])

## All of another shape, moved: what stands still and is of one material is one mesh.
func join(other: RefCounted, at: Vector3) -> void:
	for p: Vector3 in other._at:
		_at.append(p + at)
	_normal.append_array(other._normal)
	_colour.append_array(other._colour)

func corners() -> int:
	return _at.size()

## The light that never moves, put into the colours of what was added since corner `from`: `how` (place, normal, colour) -> colour. The dark under
## an eave, in a corner and near the ground costs nothing when it is drawn.
func shade(from: int, how: Callable) -> void:
	for i in range(from, _at.size()):
		_colour[i] = how.call(_at[i], _normal[i], _colour[i])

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
				return centre + turn * o
			quad(p.call(-1, -1), p.call(1, -1), p.call(1, 1), p.call(-1, 1), colour, turn * n)
		for u: float in [-1.0, 1.0]:                  # the four edges along this axis
			for v: float in [-1.0, 1.0]:
				var e := func(end: float, on_a: bool) -> Vector3:
					var o := Vector3.ZERO
					o[axis] = end * (h[axis] - c)
					o[a] = u * (h[a] if on_a else h[a] - c)
					o[b] = v * (h[b] - c if on_a else h[b])
					return centre + turn * o
				var n := Vector3.ZERO
				n[a] = u
				n[b] = v
				quad(e.call(-1, true), e.call(1, true), e.call(1, false), e.call(-1, false), light, turn * n.normalized())

func mesh(material: Material = null) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _at
	a[Mesh.ARRAY_NORMAL] = _normal
	a[Mesh.ARRAY_COLOR] = _colour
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
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/view/paint_out.gdshader") if outside else preload("res://src/view/paint.gdshader")
	return m
