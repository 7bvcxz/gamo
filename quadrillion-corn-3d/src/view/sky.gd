extends RefCounted
## The day as a shell of corners round the eye: a blue that pales towards the land, the sun, and three rows of hills with trees on the nearest. All of it is
## worked out once, for a corner and not for a dot of the glass; only the clouds are a picture (tools/build_ground.gd), laid over it by sky.gdshader.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
static var HIGH: Color:
	get: return Look.c(&"sky.high")
static var MIDDLE: Color:
	get: return Look.c(&"sky.middle")
static var LOW: Color:
	get: return Look.c(&"sky.low")
static var GLOW: Color:
	get: return Look.c(&"sky.glow")
static var FAR_HILL: Color:
	get: return Look.c(&"sky.far_hill")
static var MID_HILL: Color:
	get: return Look.c(&"sky.mid_hill")
static var NEAR_HILL: Color:
	get: return Look.c(&"sky.near_hill")
static var MEADOW: Color:
	get: return Look.c(&"sky.meadow")
const ROUND := 36                          # corners round the horizon
const RIDGE := 150                         # and along a ridge
## Sines of the heights at which the shell has its rings: close together where the colour changes fast.
const RINGS := [-0.35, 0.0, 0.06, 0.13, 0.22, 0.34, 0.50, 0.70, 0.90, 1.0]

static func _way(a: float, h: float) -> Vector3:
	var flat := sqrt(maxf(0.0, 1.0 - h * h))
	return Vector3(sin(a) * flat, h, cos(a) * flat)

static func colour(d: Vector3, sun: Vector3) -> Color:
	if d.y <= -0.01:
		return MEADOW
	var c := LOW.lerp(MIDDLE, smoothstep(0.0, 0.20, d.y)).lerp(HIGH, smoothstep(0.14, 0.80, d.y))
	var s := maxf(0.0, d.dot(sun))
	var glow := 0.16 * pow(s, 6.0) + 0.40 * pow(s, 160.0)
	return Color(minf(1.0, c.r + GLOW.r * glow), minf(1.0, c.g + GLOW.g * glow), minf(1.0, c.b + GLOW.b * glow), smoothstep(0.05, 0.22, d.y))      # the alpha: how much of a cloud is seen

static func _rise(a: float, how: Vector3, when: Vector3) -> float:      # whole numbers of waves round the horizon: it closes
	return how.x * sin(a * 3.0 + when.x) + how.y * sin(a * 7.0 + when.y) + how.z * sin(a * 17.0 + when.z)

static func _trees(a: float) -> float:
	return (0.0055 * absf(sin(a * 61.0 + 2.0 * sin(a * 13.0))) + 0.0035 * absf(sin(a * 149.0))) * smoothstep(-0.2, 0.6, sin(a * 5.0 + 1.0) + 0.5 * sin(a * 11.0))

## Something flat that stands at the horizon, for a theme: from the way `a` to the way `b` (turns round the eye), from the height `low` to `high` (sines), before
## the hills if `near` is under 0.98. It pales towards its foot by `air`.
static func board(s: RefCounted, a: float, b: float, low: float, high: float, c: Color, near := 0.975, air := 0.25, high_b := -9.0) -> void:
	var foot := Color(c.lerp(LOW, air), 0.0)
	var top := Color(c, 0.0)
	var p := [_way(a, low) * near, _way(b, low) * near, _way(b, high if high_b < -1.0 else high_b) * near, _way(a, high) * near]
	s._leaf_part([p[0], p[1], p[2]], [foot, foot, top], Vector3.UP)
	s._leaf_part([p[0], p[2], p[3]], [foot, top, top], Vector3.UP)

static func mesh(sun: Vector3, of: Material) -> ArrayMesh:
	var s: RefCounted = Shapes.new()
	s.as_is = true                             # (its colours were asked for by their names, and the alpha says how much of a cloud is seen)
	var four := func(p: Vector3, q: Vector3, r: Vector3, t: Vector3, c: Array) -> void:
		s._leaf_part([p, q, r], [c[0], c[1], c[2]], Vector3.UP)
		s._leaf_part([p, r, t], [c[0], c[2], c[3]], Vector3.UP)
	for i in ROUND:
		var a := TAU * i / ROUND
		var b := TAU * (i + 1) / ROUND
		for k in RINGS.size() - 1:
			var p := _way(a, RINGS[k])
			var q := _way(b, RINGS[k])
			var r := _way(b, RINGS[k + 1])
			var t := _way(a, RINGS[k + 1])
			four.call(p, q, r, t, [colour(p, sun), colour(q, sun), colour(r, sun), colour(t, sun)])
	# the hills, each row a little before the one behind it
	for row: Array in [[FAR_HILL, 0.072, Vector3(0.022, 0.012, 0.004), Vector3(0.6, 2.1, 0.0), 0.995], [MID_HILL, 0.044, Vector3(0.013, 0.010, 0.003), Vector3(3.9, 0.4, 1.0), 0.990], [NEAR_HILL, 0.017, Vector3(0.006, 0.005, 0.001), Vector3(1.2, 5.0, 2.0), 0.985]]:
		var foot := Color((row[0] as Color).lerp(LOW, 0.30), 0.0)      # it pales towards its foot, where the air is thick
		var top := Color(row[0], 0.0)
		var steps := RIDGE * 2 if row[0] == NEAR_HILL else RIDGE
		for i in steps:
			var a := TAU * i / steps
			var b := TAU * (i + 1) / steps
			var ha: float = row[1] + _rise(a, row[2], row[3])
			var hb: float = row[1] + _rise(b, row[2], row[3])
			if row[0] == NEAR_HILL:
				ha += _trees(a)
				hb += _trees(b)
			four.call(_way(a, -0.02) * row[4], _way(b, -0.02) * row[4], _way(b, hb) * row[4], _way(a, ha) * row[4], [foot, foot, top, top])
	s = Look.shape(&"horizon", s)              # (#291) a theme may put something of its own there: roofs, chimneys, towers
	# the sun, and the light round it
	var x := sun.cross(Vector3.UP).normalized()
	var y := x.cross(sun)
	var rings := [[0.0, 1.0], [0.036, 1.0], [0.044, 0.55], [0.085, 0.22], [0.16, 0.0]]
	for i in 28:
		var a := TAU * i / 28.0
		var b := TAU * (i + 1) / 28.0
		for k in rings.size() - 1:
			var at := func(t: float, ring: Array) -> Array:
				var d: Vector3 = (sun + (x * cos(t) + y * sin(t)) * float(ring[0])).normalized()
				return [d * 0.98, Color(colour(d, sun).lerp(Look.c(&"sky.sun"), ring[1]), 1.0 - float(ring[1]))]
			var p: Array = at.call(a, rings[k])
			var q: Array = at.call(b, rings[k])
			var r: Array = at.call(b, rings[k + 1])
			var t: Array = at.call(a, rings[k + 1])
			four.call(p[0], q[0], r[0], t[0], [p[1], q[1], r[1], t[1]])
	return s.mesh(of)
