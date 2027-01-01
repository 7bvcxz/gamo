extends StyleBox
## What lies behind words and numbers in a theme that does not have the usual rounded plates (#291): one drawing with a few numbers, in place of a picture for each.
## It is drawn from lines and fills when it is asked for; nothing in it moves, and nothing changes how large a plate is or where the words stand.

@export var fill := Color(0, 0, 0, 0.6)
@export var fill_low := Color(0, 0, 0, 0)  # towards the lower edge; nothing is: the same
@export var line := Color(1, 1, 1, 0)
@export var wide := 1.0
@export var inner := Color(0, 0, 0, 0)     # a second line within the first
@export var inset := 4.0
@export_enum("round", "cut", "notch", "square", "wave") var corner := "round"
@export var radius := 8.0
@export var cut_two := false               # only the upper left and the lower right corner are cut
@export var glow := Color(0, 0, 0, 0)      # round about it
@export var reach := 0.0                   # how far that goes
@export var drop := 0.0                    # and how much lower it lies
@export var screws := Color(0, 0, 0, 0)
@export var bars := Color(0, 0, 0, 0)      # fine lines across, as an old screen has
@export var dash := Color(0, 0, 0, 0)      # a short thick piece of line at two corners
@export var shake := 0.0                   # the outline as a hand draws it: how far it goes astray
@export var twice := false                 # and drawn a second time beside it

func _get_minimum_size() -> Vector2:
	return Vector2.ZERO

static func some(n: int) -> float:
	return ((n * 7919 + 13) * 104729 % 1009) / 1009.0

## The outline of `r`, taken in by `by`.
func outline(r: Rect2, by := 0.0, seed := 0) -> PackedVector2Array:
	r = r.grow(-by)
	var out := PackedVector2Array()
	var c := clampf(radius - by * 0.6, 0.0, minf(r.size.x, r.size.y) * 0.5)
	var ends := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var at: Vector2 = ends[i]
		var into := Vector2(1 if i in [0, 3] else -1, 1 if i in [0, 1] else -1)
		var first := Vector2(0, into.y) if i in [0, 2] else Vector2(into.x, 0)      # (round it as a clock goes)
		var last := Vector2(into.x, 0) if i in [0, 2] else Vector2(0, into.y)
		if c < 0.5 or corner == "square" or (cut_two and i in [1, 3]):
			out.append(at)
		elif corner == "cut":
			out.append(at + first * c)
			out.append(at + last * c)
		elif corner == "notch":
			out.append(at + first * c)
			out.append(at + into * c)
			out.append(at + last * c)
		else:
			for k in 6:
				var a := PI * 0.5 * k / 5.0
				out.append(at + first * c * (1.0 - sin(a)) + last * c * (1.0 - cos(a)))
	if shake > 0.0 or corner == "wave":
		var long := PackedVector2Array()
		for i in out.size():                       # more places on the long sides, each a little beside its line
			var a := out[i]
			var b := out[(i + 1) % out.size()]
			var parts := clampi(roundi(a.distance_to(b) / 26.0), 1, 24)
			var side := (b - a).orthogonal().normalized()
			for k in parts:
				long.append(a.lerp(b, k / float(parts)) + side * shake * (some(seed + i * 31 + k * 7) * 2.0 - 1.0))
		out = long
	return out

## All of it is one set of triangles, and so one draw call as the usual plate is: a line, a screw and a ring of glow for themselves would be one each, and with
## ten plates on the glass that was sixty more in every frame (#291). What was worked out is kept for as long as a plate is of that size.
var _at := PackedVector2Array()
var _hue := PackedColorArray()
var _tri := PackedInt32Array()
var _kept: Dictionary = {}

func _draw(on: RID, r: Rect2) -> void:
	if r.size.x < 2.0 or r.size.y < 2.0:
		return
	if not _kept.has(r):
		if _kept.size() > 16:
			_kept.clear()
		_at = PackedVector2Array()
		_hue = PackedColorArray()
		_tri = PackedInt32Array()
		_work_out(r)
		_kept[r] = [_tri, _at, _hue]
	var k: Array = _kept[r]
	if not (k[0] as PackedInt32Array).is_empty():
		RenderingServer.canvas_item_add_triangle_array(on, k[0], k[1], k[2])

func _work_out(r: Rect2) -> void:
	if reach > 0.0 and glow.a > 0.0:
		for i in 4:
			_field(outline(Rect2(r.position + Vector2(0, drop), r.size).grow(reach * (i + 1) / 4.0)), Color(glow, glow.a * 0.25), Color(glow, glow.a * 0.25), r)
	if fill.a > 0.0:
		_field(outline(r, 0.0), fill, fill_low if fill_low.a > 0.0 else fill, r)
	if bars.a > 0.0:
		var y := r.position.y + 3.0
		while y < r.end.y - 3.0:
			var take := maxf(0.0, radius - minf(y - r.position.y, r.end.y - y)) if corner != "square" else 0.0
			_line(Vector2(r.position.x + take + 1.0, y), Vector2(r.end.x - take - 1.0, y), bars, 1.0, 0.0)
			y += 4.0
	if line.a > 0.0 and wide > 0.0:
		_round(outline(r, wide * 0.5, 0), line, wide)
		if twice:
			_round(outline(r, wide * 0.5 + 1.5, 400), Color(line, line.a * 0.45), wide * 0.6)
	if inner.a > 0.0:
		_round(outline(r, inset), inner, 1.0)
	if dash.a > 0.0:
		var far := minf(26.0, r.size.x * 0.3)
		var c := minf(radius, minf(r.size.x, r.size.y) * 0.5)
		for k: Array in [[Vector2(r.position.x + c, r.position.y), Vector2(far, 0)], [Vector2(r.end.x - c, r.end.y), Vector2(-far, 0)]]:
			_line(k[0], k[0] + k[1], dash, maxf(2.0, wide * 2.0))
	if screws.a > 0.0 and r.size.x > 44.0 and r.size.y > 34.0:
		for p: Vector2 in [r.position + Vector2(8, 8), Vector2(r.end.x - 8, r.position.y + 8), r.end - Vector2(8, 8), Vector2(r.position.x + 8, r.end.y - 8)]:
			var ring := PackedVector2Array()
			for i in 10:
				ring.append(p + Vector2.from_angle(TAU * i / 10.0) * 2.4)
			_field(ring, screws, screws, r)
			_round(ring, screws, 0.5)
			_line(p + Vector2(-1.7, 1.2), p + Vector2(1.7, -1.2), Color(0, 0, 0, screws.a * 0.8), 1.0)

func _corner(p: Vector2, c: Color) -> int:
	_at.append(p)
	_hue.append(c)
	return _at.size() - 1

func _three(a: int, b: int, c: int) -> void:
	_tri.append(a)
	_tri.append(b)
	_tri.append(c)

## What is within an outline: from its middle, which sees all of every outline there is here.
func _field(edge: PackedVector2Array, high: Color, low: Color, r: Rect2) -> void:
	var middle := Vector2.ZERO
	for p in edge:
		middle += p / edge.size()
	var how := func(p: Vector2) -> Color: return high.lerp(low, clampf((p.y - r.position.y) / r.size.y, 0.0, 1.0))
	var hub := _corner(middle, how.call(middle))
	var first := _at.size()
	for p in edge:
		_corner(p, how.call(p))
	for i in edge.size():
		_three(hub, first + i, first + (i + 1) % edge.size())

const SOFT := 0.6                          # pixels over which a line's edge fades: nothing else smooths it

## A line all the way round. Where it turns it is as wide as along the sides.
func _round(edge: PackedVector2Array, c: Color, w: float) -> void:
	var n := edge.size()
	var first := _at.size()
	for i in n:
		var a := (edge[i] - edge[(i + n - 1) % n]).normalized().orthogonal()
		var b := (edge[(i + 1) % n] - edge[i]).normalized().orthogonal()
		var out := (a + b).normalized() if (a + b).length() > 0.01 else b
		out /= maxf(0.5, out.dot(b))
		for far: float in [-w * 0.5 - SOFT * 0.5, -w * 0.5 + SOFT * 0.5, w * 0.5 - SOFT * 0.5, w * 0.5 + SOFT * 0.5]:
			_corner(edge[i] + out * far, c if absf(far) < w * 0.5 else Color(c, 0.0))
	for i in n:
		_across(first + i * 4, first + (i + 1) % n * 4)

func _line(a: Vector2, b: Vector2, c: Color, w: float, soft := SOFT) -> void:
	var out := (b - a).normalized().orthogonal()
	var first := _at.size()
	for p: Vector2 in [a, b]:
		for far: float in [-w * 0.5 - soft * 0.5, -w * 0.5 + soft * 0.5, w * 0.5 - soft * 0.5, w * 0.5 + soft * 0.5]:
			_corner(p + out * far, c if absf(far) <= w * 0.5 else Color(c, 0.0))
	_across(first, first + 4)

func _across(a: int, b: int) -> void:
	for k in 3:
		_three(a + k, a + k + 1, b + k)
		_three(a + k + 1, b + k + 1, b + k)
