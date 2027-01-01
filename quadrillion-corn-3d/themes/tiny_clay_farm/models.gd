extends RefCounted
## Tiny Clay Farm (#293): the farm as somebody pressed it out of soft clay on a kitchen table. Every thing is a roll, a ball or a slab with its corners rubbed
## round, in the pale colours of a box of clay; nothing is quite even, and a thumb has been everywhere (the profile's grain). Nothing stands elsewhere.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const P := preload("res://themes/parts.gd")
const Robot := preload("res://src/view/robot_view.gd")
const Porter := preload("res://src/view/porter_view.gd")
const Marks := preload("res://src/view/landmarks.gd")
const Fuse := preload("res://src/view/fuse.gd")

const PEACH := Color(0.98, 0.78, 0.66, 0.95)            # (the last number: 1 has no shine)
const PINK := Color(0.95, 0.64, 0.70, 0.95)
const SKY := Color(0.62, 0.82, 0.94, 0.95)
const LEAF := Color(0.58, 0.80, 0.54, 0.95)
const BUTTER := Color(0.99, 0.86, 0.50, 0.95)
const LILAC := Color(0.76, 0.70, 0.92, 0.95)
const CREAM := Color(0.99, 0.95, 0.86, 0.95)
const BROWN := Color(0.64, 0.47, 0.38, 0.95)
const DARK := Color(0.34, 0.28, 0.30, 0.9)
const LIGHT := Color(1.0, 0.95, 0.78)                   # and this shines

static func _new() -> RefCounted:
	var s := Shapes.new()
	s.as_is = true
	s.of("plaster")
	return s

static func _foot(s: RefCounted, from: int, foot := 1.0) -> void:
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, (0.82 + 0.18 * smoothstep(0.0, foot, p.y)) * (0.78 if out.y < -0.3 else 1.0)))

## A ball of clay, a little out of round.
static func _ball(s: RefCounted, at: Vector3, size: Vector3, c: Color, fine := 12, seed := 1) -> void:
	s.knob(at, size, fine, maxi(4, fine * 2 / 3), c, 0.05, seed, 0.0)

## A roll of clay from `a` to `b` with round ends.
static func _roll(s: RefCounted, a: Vector3, b: Vector3, r: float, c: Color, sides := 10) -> void:
	s.bar(a, b, r, r, sides, c)
	s.lump(a, Vector3(r, r, r), sides, 5, c)
	s.lump(b, Vector3(r, r, r), sides, 5, c)

# ---- the yard ----------------------------------------------------------------------------------------------------------------

static func house(_usual: Callable, of: Array) -> RefCounted:
	return _house(of[0], true)

static func house_far(_usual: Callable, of: Array) -> RefCounted:
	return _house(of[0], false)

static func _house(data: Dictionary, near: bool) -> RefCounted:
	var s := _new()
	P.walls(data, func(from: Vector3, along: Vector3, long: float, out: Vector3) -> void:
		P.sheet(s, from, along, out, 0.0, long, 0.0, 3.5, 0.17, CREAM)
		for end: Vector3 in [from, from + along * long]:      # a roll where two walls meet behind: the corner was open (#293's review; a wall drawn past its end came through the posts in front, #294's)
			if end.z > 6.0:
				s.bar(end + Vector3(0, 0.0, 0), end + Vector3(0, 3.5, 0), 0.24, 0.22, 8, CREAM)
		P.sheet(s, from, along, -out, 0.0, long, 0.06, 3.5, 0.15, CREAM.darkened(0.07))
		var n := maxi(2, roundi(long / (0.75 if near else 2.2)))      # a row of pebbles along its foot, and a roll under the eaves
		for k in n:
			var at := from + along * long * (k + 0.5) / n + out * 0.16
			s.lump(at + out * 0.06 + Vector3(0, 0.20, 0), Vector3(long / n * 0.52 if absf(along.x) > 0.5 else 0.10, 0.26, 0.10 if absf(along.x) > 0.5 else long / n * 0.52), 7 if near else 5, 4, [LILAC, SKY, PEACH][k % 3])
		s.bar(from + out * 0.17 + Vector3(0, 3.42, 0), from + along * long + out * 0.17 + Vector3(0, 3.42, 0), 0.11, 0.11, 7 if near else 4, PINK))
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return Farm._inside(p, out, c))
	P.room(s, PEACH.darkened(0.06), 1, 0.0, 0.05)
	for x: float in [-6.0, -2.2, 2.2, 6.0]:
		s.bar(Vector3(x, 0.0, 2.46), Vector3(x, 3.5, 2.46), 0.24, 0.20, 10 if near else 6, BUTTER)
		s.lump(Vector3(x, 0.12, 2.46), Vector3(0.34, 0.16, 0.34), 10 if near else 6, 4, PEACH)
	s.bar(Vector3(-6.3, 3.38, 2.40), Vector3(6.3, 3.38, 2.40), 0.24, 0.24, 8, BUTTER)
	for z: float in [4.6, 7.0, 9.4]:
		s.bar(Vector3(-5.8, 3.62, z), Vector3(5.8, 3.62, z), 0.09, 0.09, 6, PEACH)
		if near:
			P.bulb(s, Vector3(0, 3.42, z), 0.16, LIGHT, 8)
			s.of("plaster")
	for x: float in [-4.1, 4.1]:                              # round windows with a fat rim
		s.bar(Vector3(x, 1.98, 2.29), Vector3(x, 1.98, 2.20), 0.78, 0.74, 18 if near else 10, PINK)
		var was: String = s.of("lit")
		s.bar(Vector3(x, 1.98, 2.20), Vector3(x, 1.98, 2.18), 0.58, 0.58, 18 if near else 10, LIGHT)
		s.of(was)
		if near:
			s.bar(Vector3(x - 0.58, 1.98, 2.17), Vector3(x + 0.58, 1.98, 2.17), 0.04, 0.04, 5, PINK)
			s.bar(Vector3(x, 1.40, 2.17), Vector3(x, 2.56, 2.17), 0.04, 0.04, 5, PINK)
	var r := P.roof(data)
	var front := float(r["front"])
	var back := float(r["back"])
	for side: float in [-1.0, 1.0]:                           # the roof: rolls laid side by side, in two colours
		var n := 9 if near else 4
		s.quad(P.on_roof(r, side, 0.0, front, 0.02), P.on_roof(r, side, 0.0, back, 0.02), P.on_roof(r, side, 1.0, back, 0.02), P.on_roof(r, side, 1.0, front, 0.02), PINK.darkened(0.10), P.roof_up(r, side))
		for k in n:
			var a := (k + 0.5) / n
			s.bar(P.on_roof(r, side, a, front - 0.1, 0.10), P.on_roof(r, side, a, back + 0.1, 0.10), 0.30 if near else 0.62, 0.30 if near else 0.62, 6 if near else 4, PINK if k % 2 == 0 else PEACH)
	P.roof_under(s, r, CREAM.darkened(0.10), CREAM, 0.2)
	P.gables(s, CREAM, CREAM.darkened(0.07))
	var ridge := float(r["ridge"])
	s.bar(Vector3(0, ridge + 0.16, front - 0.15), Vector3(0, ridge + 0.16, back + 0.15), 0.30, 0.30, 8, BUTTER)
	s.lump(Vector3(3.3, 5.7, 8.7), Vector3(0.62, 1.5, 0.62), 10 if near else 6, 6, LILAC)      # the chimney, with a puff on it
	s.lump(Vector3(3.3, 7.45, 8.7), Vector3(0.50, 0.40, 0.50), 9 if near else 6, 5, CREAM)
	s.bar(Vector3(0, 4.66, 2.28), Vector3(0, 4.66, 2.16), 0.95, 0.88, 22 if near else 10, SKY)      # the sign: a button with a cob on it
	s.of("cob")
	s.lump(Vector3(0, 4.68, 2.10), Vector3(0.24, 0.56, 0.12), 10 if near else 6, 7 if near else 4, BUTTER)
	s.of("leaf")
	for side: float in [-1.0, 1.0]:
		s.lump(Vector3(side * 0.26, 4.42, 2.12), Vector3(0.16, 0.36, 0.07), 7, 5, LEAF, Basis(Vector3.BACK, -side * 0.5))
	return s

static func machine(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	P.pod(s, Vector2(0.94, 0.94), 0.0, 0.84, 0.34, SKY, 1.0, 5)
	P.pod(s, Vector2(1.02, 1.02), 0.80, 0.98, 0.38, CREAM, 1.0, 5)
	_foot(s, 0, 0.6)
	for i in 4:                                               # buttons pressed into its sides
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		for k in 3:
			s.lump(turn * Vector3(-0.36 + 0.36 * k, 0.44, 0.94), Vector3(0.11, 0.11, 0.05), 8, 5, [PINK, BUTTER, LEAF][k])
	for x: float in [-0.90, 0.90]:
		for z: float in [-0.90, 0.90]:
			s.bar(Vector3(x * 0.68, 0.95, z * 0.68), Vector3(x * 0.68, 2.50, z * 0.68), 0.075, 0.065, 8, CREAM)      # (under the cap, which is 1.02 wide)
	s.lump(Vector3(0, 2.66, 0), Vector3(1.02, 0.62, 1.02), 16, 8, PINK)      # a cap like a mushroom's, with dots, and a cherry on it (no wider than this: the three lamps hang at 1.08)
	for k in 6:
		var a := TAU * k / 6.0
		s.lump(Vector3(cos(a) * 0.62, 3.10, sin(a) * 0.62), Vector3(0.13, 0.07, 0.13), 7, 4, CREAM)
	_ball(s, Vector3(0, 3.36, 0), Vector3(0.24, 0.24, 0.24), Color(0.90, 0.36, 0.42, 0.8), 10, 3)
	s.bar(Vector3(0, 2.40, 0), Vector3(0, 2.06, 0), 0.03, 0.03, 5, BROWN)
	_ball(s, Vector3(0, 1.88, 0), Vector3(0.36, 0.22, 0.36), BUTTER, 12, 5)      # the kettle
	for z: float in [-0.74, 0.74]:                            # the trough
		s.block(Vector3(1.24, 0.82, z), Vector3(0.56, 0.48, 0.13), PEACH, 0.06)
	s.block(Vector3(1.50, 0.82, 0), Vector3(0.13, 0.48, 1.58), PEACH, 0.06)
	s.box(Vector3(1.24, 0.62, 0), Vector3(0.52, 0.08, 1.44), PEACH.darkened(0.12))
	return s

static func stall(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	P.pod(s, Vector2(1.36, 0.76), 0.0, 0.94, 0.34, PEACH, 1.0, 5)
	P.pod(s, Vector2(1.46, 0.86), 0.92, 1.05, 0.38, CREAM, 1.0, 5)
	_foot(s, 0, 0.6)
	for side: float in [-1.0, 1.0]:                           # what goes in and what comes out, pressed into both sides
		for i in 4:
			var a := i * TAU / 3.0 + 0.4
			var r := 0.10 if i < 3 else 0.0
			s.lump(Vector3(-0.56 + cos(a) * r, 0.50 + sin(a) * r, side * 0.77), Vector3(0.10, 0.10, 0.05), 8, 5, CREAM.lightened(0.3))
		s.bar(Vector3(0.56, 0.50, side * 0.74), Vector3(0.56, 0.50, side * 0.80), 0.20, 0.18, 14, BUTTER)
	for x: float in [-1.26, 1.26]:
		s.bar(Vector3(x, 1.03, 0), Vector3(x, 2.40, 0), 0.08, 0.07, 8, CREAM)
	s.lump(Vector3(0, 2.38, 0), Vector3(1.85, 0.62, 1.35), 16, 8, LILAC)      # a cap again, a flat one
	for k in 7:
		var a := TAU * k / 7.0
		s.lump(Vector3(cos(a) * 1.15, 2.74, sin(a) * 0.82), Vector3(0.16, 0.08, 0.16), 7, 4, CREAM)
	s.bar(Vector3(0, 2.9, 0), Vector3(0, 3.24, 0), 0.04, 0.04, 6, BROWN)
	s.bar(Vector3(0, 3.62, -0.07), Vector3(0, 3.62, 0.07), 0.40, 0.40, 18, BUTTER)      # the coin
	for side: float in [-1.0, 1.0]:
		s.lump(Vector3(0, 3.62, side * 0.07), Vector3(0.26, 0.26, 0.04), 12, 4, BUTTER.lightened(0.2))
	for i in 3:
		var at := Vector3(0.34 + i * 0.38, 1.05, 0.0)
		s.pipe(at, at + Vector3(0, 0.28, 0), 0.12, 0.16, 10, [PINK, SKY, LEAF][i])
		s.of("plain")
		for k in 5:
			Farm.popcorn(s, at + Vector3(cos(k * 2.4) * 0.065, 0.31 + 0.03 * (k % 2), sin(k * 2.4) * 0.065), 0.09, 2)
		s.of("plaster")
	return s

# ---- what is held: toys ------------------------------------------------------------------------------------------------------

static func tool_rake(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	_roll(s, Vector3(0, -0.12, 0.46), Vector3(0, 0.09, -0.60), 0.028, PEACH)
	s.bar(Vector3(0, -0.075, 0.245), Vector3(0, -0.034, 0.045), 0.034, 0.034, 10, SKY)
	_roll(s, Vector3(-0.29, 0.095, -0.665), Vector3(0.29, 0.095, -0.665), 0.034, PINK)
	for i in 7:
		var x := -0.27 + i * 0.09
		s.bar(Vector3(x, 0.08, -0.675), Vector3(x, -0.07, -0.745), 0.020, 0.013, 7, BUTTER)
		s.lump(Vector3(x, -0.075, -0.748), Vector3(0.016, 0.016, 0.016), 6, 4, BUTTER)
	return s

static func tool_vacuum(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	_ball(s, Vector3(0, 0.02, 0.17), Vector3(0.135, 0.13, 0.17), SKY, 14, 2)
	s.bar(Vector3(0, 0.02, 0.19), Vector3(0, 0.02, 0.15), 0.142, 0.142, 14, CREAM)
	for i in 5:                                               # a hose of five rings, as far as the horn
		s.lump(Vector3(0, 0.024, -0.03 - 0.075 * i), Vector3(0.066, 0.066, 0.045), 10, 5, PEACH if i % 2 == 0 else CREAM)
	s.pipe(Vector3(0, 0.028, -0.33), Vector3(0, 0.03, -0.655), 0.07, 0.205, 16, PINK)
	s.pipe(Vector3(0, 0.03, -0.654), Vector3(0, 0.028, -0.34), 0.185, 0.05, 16, PINK.darkened(0.28), true)
	for k in 16:                                              # its lip is a roll
		var a := TAU * k / 16.0
		s.lump(Vector3(cos(a) * 0.200, 0.03 + sin(a) * 0.200, -0.655), Vector3(0.042, 0.042, 0.024), 6, 4, CREAM)
	_roll(s, Vector3(0, -0.06, 0.12), Vector3(0, -0.20, 0.15), 0.034, BUTTER)
	return s

static func tool_gun(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	_ball(s, Vector3(0, 0.01, 0.06), Vector3(0.075, 0.085, 0.20), LILAC, 12, 4)
	_roll(s, Vector3(0, -0.05, 0.12), Vector3(0, -0.21, 0.17), 0.036, PEACH)
	s.bar(Vector3(0, 0.03, -0.08), Vector3(0, 0.03, -0.46), 0.046, 0.040, 12, BUTTER)
	for k in 12:
		var a := TAU * k / 12.0
		s.lump(Vector3(cos(a) * 0.060, 0.03 + sin(a) * 0.060, -0.47), Vector3(0.026, 0.026, 0.026), 6, 4, PINK)
	s.pipe(Vector3(0, 0.03, -0.475), Vector3(0, 0.03, -0.40), 0.040, 0.03, 12, DARK, true)
	s.bar(Vector3(0, -0.04, 0.03), Vector3(0, -0.10, 0.045), 0.012, 0.012, 6, PINK)
	s.pipe(Vector3(0, 0.075, 0.03), Vector3(0, 0.215, 0.03), 0.045, 0.108, 12, SKY)      # a cup pressed onto it
	s.pipe(Vector3(0, 0.215, 0.03), Vector3(0, 0.10, 0.03), 0.094, 0.03, 12, SKY.darkened(0.2), true)
	s.of("plain")
	for i in 7:
		var a := i * TAU / 7.0
		Farm.popcorn(s, Vector3(cos(a) * 0.056, 0.222, 0.03 + sin(a) * 0.056), 0.048, 2)
	Farm.popcorn(s, Vector3(0, 0.252, 0.03), 0.06, 3)
	s.of("plaster")                                           # a thin roll on its right, to the end that burns (fuse.gd)
	var was := Vector3(0.055, 0.02, 0.12)
	for i in 6:
		var p := Vector3(0.055, 0.02, 0.12).bezier_interpolate(Vector3(0.14, 0.018, 0.125), Vector3(0.172, 0.03, 0.118), Fuse.END, (i + 1) / 6.0)
		s.pipe(was, p, 0.011, 0.011, 5, CREAM if i % 2 == 0 else PINK)
		was = p
	return s

static func tool_rocket(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.pipe(Vector3(0, 0.08, 0.47), Vector3(0, 0.08, -0.40), 0.116, 0.116, 14, LILAC)
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.47), 0.100, 0.100, 14, DARK, true)
	s.bar(Vector3(0, 0.08, 0.455), Vector3(0, 0.08, 0.47), 0.116, 0.116, 14, LILAC.darkened(0.06))
	s.lump(Vector3(0, 0.08, 0.47), Vector3(0.116, 0.116, 0.05), 14, 5, LILAC.darkened(0.06))
	for z: float in [0.30, -0.36]:
		for k in 14:
			var a := TAU * k / 14.0
			s.lump(Vector3(cos(a) * 0.118, 0.08 + sin(a) * 0.118, z), Vector3(0.034, 0.034, 0.030), 6, 4, BUTTER if z > 0.0 else PINK)
	_roll(s, Vector3(0, -0.03, 0.22), Vector3(0, -0.24, 0.22), 0.036, PEACH)
	_roll(s, Vector3(0, -0.03, -0.12), Vector3(0, -0.19, -0.12), 0.032, PEACH)
	s.lump(Vector3(0, 0.235, -0.16), Vector3(0.03, 0.05, 0.03), 7, 5, SKY)
	s.of("cob")
	s.lump(Vector3(0, 0.08, -0.46), Vector3(0.082, 0.082, 0.255), 12, 9, BUTTER)
	return s

# ---- who works: wind-up toys ---------------------------------------------------------------------------------------------------

static func robot_hull(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	P.pod(s, Vector2(0.25, 0.37), 0.13, 0.34, 0.13, SKY, 1.0, 4)
	for side: float in [-1.0, 1.0]:
		s.lump(Vector3(side * 0.13, 0.27, -0.372), Vector3(0.05, 0.05, 0.03), 8, 5, BUTTER)
	s.lump(Vector3(0, 0.27, 0.374), Vector3(0.07, 0.05, 0.03), 8, 5, PINK)
	return s

static func robot_crate(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	var c := Vector3(0, 0.45, 0.24)
	s.box(c + Vector3(0, -0.085, 0), Vector3(0.46, 0.03, 0.36), PEACH.darkened(0.1))
	for side: float in [-1.0, 1.0]:
		s.block(c + Vector3(side * 0.226, 0.012, 0), Vector3(0.04, 0.21, 0.40), PEACH, 0.02)
		s.block(c + Vector3(0, 0.012, side * 0.182), Vector3(0.47, 0.21, 0.04), PEACH, 0.02)
	return s

static func robot_head(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.bar(Vector3(0, 0.335, -0.09), Vector3(0, 0.44, -0.09), 0.06, 0.06, 8, CREAM)
	_ball(s, Vector3(0, 0.555, -0.10), Vector3(0.225, 0.165, 0.17), CREAM, 14, 6)
	for side: float in [-1.0, 1.0]:                           # cheeks, and ears like buttons
		s.lump(Vector3(side * 0.135, 0.50, -0.235), Vector3(0.035, 0.025, 0.012), 7, 4, PINK)
		s.lump(Vector3(side * 0.225, 0.56, -0.10), Vector3(0.03, 0.06, 0.06), 8, 5, SKY)
	s.bar(Vector3(0, 0.70, -0.08), Vector3(0, 0.80, -0.08), 0.012, 0.012, 5, BROWN)
	_ball(s, Vector3(0, 0.82, -0.08), Vector3(0.035, 0.035, 0.035), Color(0.90, 0.36, 0.42, 0.8), 8, 9)
	return s

static func robot_eyes(_usual: Callable, of: Array) -> RefCounted:
	var s := _new()
	var plain: bool = not of.is_empty() and of[0]
	for side: float in [-1.0, 1.0]:
		var at := Robot.EYES + Vector3(side * 0.085, 0.024, 0.0)
		s.of("lit")
		s.lump(at, Vector3(0.040, 0.040, 0.014), 6 if plain else 12, 4 if plain else 6, Color(1, 1, 1))
		s.of("plaster")
		s.lump(at + Vector3(0, -0.004, -0.012), Vector3(0.020, 0.020, 0.008), 6 if plain else 10, 4, DARK)
	return s

static func robot_wheel(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	s.lump(Vector3.ZERO, Vector3(0.062, Robot.WHEEL, Robot.WHEEL), 14, 7, BROWN)
	for side: float in [-1.0, 1.0]:
		s.lump(Vector3(side * 0.05, 0, 0), Vector3(0.022, 0.06, 0.06), 10, 4, BUTTER)
	return s

static func porter_body(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	_ball(s, Vector3(0, 0.33, 0.02), Vector3(0.215, 0.20, 0.215), PEACH, 14, 8)
	for k in 3:
		s.lump(Vector3(0, 0.40 - 0.07 * k, -0.19 - 0.012 * (1 - absi(k - 1))), Vector3(0.028, 0.028, 0.016), 7, 4, CREAM)
	s.bar(Vector3(-0.20, Porter.WHEEL, 0.03), Vector3(0.20, Porter.WHEEL, 0.03), 0.035, 0.035, 8, BROWN)
	s.lump(Vector3(0, 0.055, 0.20), Vector3(0.05, 0.055, 0.05), 8, 6, BROWN)
	return s

static func porter_top(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	_ball(s, Vector3(0, 0.69, -0.02), Vector3(0.19, 0.135, 0.145), CREAM, 14, 10)      # (its eyes are at 0.71: porter_view.gd, FACE)
	for side: float in [-1.0, 1.0]:
		s.lump(Vector3(side * 0.115, 0.655, -0.14), Vector3(0.03, 0.022, 0.012), 7, 4, PINK)
	s.pipe(Vector3(0, 0.765, 0), Vector3(0, Porter.RIM, 0), 0.15, 0.203, 14, LEAF)
	s.pipe(Vector3(0, Porter.RIM, 0), Vector3(0, 0.775, 0), 0.188, 0.14, 14, LEAF.darkened(0.2), true)
	s.bar(Vector3(0, 0.765, 0), Vector3(0, 0.79, 0), 0.15, 0.15, 12, LEAF.darkened(0.15))
	for k in 14:
		var a := TAU * k / 14.0
		s.lump(Vector3(cos(a) * 0.198, Porter.RIM - 0.006, sin(a) * 0.198), Vector3(0.030, 0.022, 0.030), 6, 4, CREAM)
	return s

# ---- what stands in the fields -----------------------------------------------------------------------------------------------

static func oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.0, int(of[0]) if not of.is_empty() else 0)

static func great_oak(_usual: Callable, of: Array) -> RefCounted:
	return _tree(1.75, int(of[0]) if not of.is_empty() else 0)

static func _tree(big: float, level: int) -> RefCounted:
	var s := _new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 3.0, 0) * big, 0.40 * big, 0.24 * big, [10, 6, 5][level], BROWN)
	var from: int = s.corners()
	s.of("leaves")
	var crown := [[Vector3(0.0, 4.0, 0.0), 1.75, 0], [Vector3(1.42, 3.15, 0.5), 1.05, 1], [Vector3(-1.38, 3.3, -0.55), 1.10, 2], [Vector3(-0.2, 5.4, 0.1), 1.0, 1]]
	var leaf := [LEAF, Color(0.70, 0.86, 0.56, 0.95), Color(0.50, 0.74, 0.56, 0.95)]
	for c: Array in crown if level < 2 else crown.slice(0, 1):
		var r: float = float(c[1]) * big * (1.0 if level < 2 else 1.14)
		s.knob(c[0] * big, Vector3(r, r * 0.92, r), [14, 8, 6][level], [8, 5, 4][level], leaf[c[2]], 0.06, int(c[1] * 13), 0.0)
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, 0.74 + 0.30 * smoothstep(-0.9, 0.7, out.y)))
	if level == 0:
		s.of("plaster")
		for i in 6:
			var a := i * 2.4
			s.lump(Vector3(cos(a) * 1.45, 3.3 + 0.5 * sin(i * 1.7), sin(a) * 1.45) * big, Vector3(0.14, 0.14, 0.14) * big, 7, 5, PINK)
	return s

static func pine(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 1.5, 0), 0.26, 0.20, [8, 6, 4][level], BROWN)
	s.of("needles")
	var from: int = s.corners()
	for i in 3:
		var t := i / 3.0
		s.lump(Vector3(0, lerpf(2.3, 6.1, t), 0), Vector3(lerpf(1.55, 0.72, t), lerpf(1.25, 1.15, t), lerpf(1.55, 0.72, t)), [12, 8, 6][level], [7, 5, 4][level], [Color(0.44, 0.70, 0.60, 0.95), Color(0.50, 0.76, 0.62, 0.95), Color(0.58, 0.82, 0.66, 0.95)][i])
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color: return P.dim(c, 0.76 + 0.28 * smoothstep(-0.8, 0.7, out.y)))
	return s

static func boulder(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	s.of("stone")
	s.knob(Vector3(0, 0.48, 0), Vector3(1.24, 1.18, 1.12), [14, 8, 6][level], [8, 5, 4][level], LILAC.darkened(0.08), 0.07, 4, 0.0, Basis(Vector3.UP, 0.4))
	if level < 2:
		s.knob(Vector3(0.74, 0.18, 0.50), Vector3(0.64, 0.56, 0.60), [10, 7][level], [6, 4][level], SKY.darkened(0.10), 0.07, 7, 0.0)
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return P.dim(c, 0.78 + 0.24 * smoothstep(-0.1, 1.1, p.y)))
	return s

static func windmill(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [16, 10, 7][level]
	s.bar(Vector3(0, -1.2, 0), Vector3(0, 6.2, 0), 2.22, 1.40, round, CREAM)
	s.lump(Vector3(0, 6.2, 0), Vector3(1.75, 1.60, 1.75), round, [8, 5, 4][level], PINK)
	s.bar(Vector3(0, Marks.AXLE.y, 0.8), Vector3(0, Marks.AXLE.y, 2.0), 0.26, 0.22, 8, BROWN)
	if level < 2:
		for k in 4:
			s.bar(Vector3(0, 0.9 + 1.25 * k, 0), Vector3(0, 1.1 + 1.25 * k, 0), lerpf(2.22, 1.40, (2.1 + 1.25 * k) / 7.4) + 0.05, lerpf(2.22, 1.40, (2.3 + 1.25 * k) / 7.4) + 0.05, round, [SKY, BUTTER, LEAF, LILAC][k])
	return s

static func sails(_usual: Callable, _of: Array) -> RefCounted:
	var s := _new()
	for i in 4:
		var turn := Basis(Vector3.BACK, PI * 0.5 * i + 0.3)
		s.bar(turn * Vector3(0, 0.2, 0), turn * Vector3(0, Marks.ARM - 1.6, 0), 0.10, 0.08, 6, BROWN)
		s.lump(turn * Vector3(0, Marks.ARM - 1.55, 0), Vector3(0.78, 1.55, 0.10), 10, 6, [BUTTER, SKY, PEACH, LEAF][i], turn)
	_ball(s, Vector3(0, 0, 0.12), Vector3(0.36, 0.36, 0.30), PINK, 10, 2)
	return s

static func lighthouse(_usual: Callable, of: Array) -> RefCounted:
	var level := int(of[0]) if not of.is_empty() else 0
	var s := _new()
	var round: int = [16, 10, 7][level]
	var bands := 6 if level < 2 else 2                         # fat rings, one on the other
	for k in bands:
		var y0 := lerpf(-1.6, 11.15, k / float(bands))
		var y1 := lerpf(-1.6, 11.15, (k + 1) / float(bands))
		var r0 := lerpf(2.34, 1.30, k / float(bands))
		s.bar(Vector3(0, y0, 0), Vector3(0, y1, 0), r0, r0 - 0.12, round, PINK if k % 2 == 0 else CREAM)
	var was: String = s.of("lit")
	s.bar(Vector3(0, 11.15, 0), Vector3(0, 12.95, 0), 1.15, 1.15, round, LIGHT)
	s.of(was)
	s.lump(Vector3(0, 12.95, 0), Vector3(1.55, 1.30, 1.55), round, [8, 5, 4][level], SKY)
	if level < 2:
		s.bar(Vector3(0, 11.0, 0), Vector3(0, 11.2, 0), 1.45, 1.45, round, BUTTER)
		_ball(s, Vector3(0, 14.4, 0), Vector3(0.28, 0.28, 0.28), Color(0.90, 0.36, 0.42, 0.8), 8, 3)
	return s

static func fence(_usual: Callable, of: Array) -> RefCounted:
	var long := float(of[0]) if not of.is_empty() else 3.2
	var s := _new()
	s.bar(Vector3(0, -0.02, 0), Vector3(0, 1.30, 0), 0.10, 0.085, 7, PEACH)
	s.lump(Vector3(0, 1.32, 0), Vector3(0.12, 0.12, 0.12), 7, 4, [PINK, SKY, BUTTER, LEAF][int(long * 7.0) % 4])
	for y: float in [0.45, 0.95]:
		s.pipe(Vector3(0, y, 0), Vector3(long, y, 0), 0.045, 0.045, 5, CREAM.darkened(0.05))
	return s
