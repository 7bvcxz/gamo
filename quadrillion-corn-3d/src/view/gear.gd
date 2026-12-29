extends RefCounted
## The hands and the tools as shapes: the same tool stands in the house and lies in the hand. A tool points to -z, its grip is at the origin, and it is
## about a metre long. Each has an outline of its own, to be told from afar and from the corner of the eye: a comb, a horn, a box with a barrel, a corncob in a tube.

const Shapes := preload("res://src/view/shapes.gd")
const WOOD := Color("c08a50")
const METAL := Color(0.72, 0.76, 0.80, 0.30)
const DARK := Color(0.24, 0.27, 0.30, 0.65)
const RED := Color(0.80, 0.27, 0.20, 0.50)
const CREAM := Color("fbf0d8")
const YELLOW := Color(1.0, 0.77, 0.23, 0.50)
const GLOVE := Color("dba566")
const CUFF := Color("a86a3a")
const SLEEVE := Color("4478b5")

## How each lies in the hand: smaller and further out than on its stand, so that its end is before the eye and never behind it.
const IN_HAND := {"rake": [1.0, Vector3.ZERO], "vacuum": [0.62, Vector3(-0.02, 0.05, -0.16)], "gun": [0.66, Vector3(-0.01, 0.06, -0.12)], "rocket": [0.60, Vector3(-0.01, 0.085, -0.17)]}

## And on its stand: how large, and how far its nose is up.
const ON_STAND := {"rake": [1.05, 1.25], "vacuum": [1.5, 0.35], "gun": [1.6, 0.25], "rocket": [1.45, 0.45]}

static func mesh(id: String, paint: Material) -> Mesh:
	var s := Shapes.new()
	match id:
		"rake":
			_rake(s)
		"vacuum":
			_vacuum(s)
		"gun":
			_gun(s)
		"rocket":
			_rocket(s)
		_:
			return null
	return s.mesh(paint)

# ---- the hands: a leather glove, its cuff, and the sleeve ----------------------------------------------------------------------

static func _finger(s: RefCounted, at: Vector3, way: Vector3, bend: Vector3, long: Array, thick: float, c: Color) -> void:
	var p := at
	var d := way.normalized()
	var r := thick
	s.lump(p, Vector3.ONE * r * 1.04, 7, 4, c)
	for l: float in long:
		var to := p + d * l
		s.pipe(p, to, r, r * 0.92, 7, c)
		r *= 0.92
		s.lump(to, Vector3.ONE * r * 1.03, 7, 4, c.lightened(0.04))
		p = to
		d = (d + bend).normalized()

static func _arm(s: RefCounted, elbow: Vector3, wrist: Vector3, r: float) -> void:
	var way := (wrist - elbow).normalized()
	s.pipe(elbow, wrist - way * 0.05, r * 1.75, r * 1.16, 12, SLEEVE)
	s.bar(wrist - way * 0.085, wrist - way * 0.045, r * 1.34, r * 1.34, 12, SLEEVE.lightened(0.22))      # the sleeve is turned up
	s.bar(wrist - way * 0.05, wrist + way * 0.035, r * 1.10, r * 1.02, 12, CUFF)
	s.bar(wrist - way * 0.012, wrist + way * 0.006, r * 1.14, r * 1.14, 12, CUFF.lightened(0.30))

static func open_hand() -> RefCounted:
	var s := Shapes.new()
	_arm(s, Vector3(0.06, -0.15, 0.66), Vector3(0.0, 0.0, 0.07), 0.056)
	s.lump(Vector3(0.0, 0.006, -0.045), Vector3(0.078, 0.040, 0.105), 11, 6, GLOVE)
	s.lump(Vector3(-0.045, 0.0, -0.01), Vector3(0.042, 0.036, 0.062), 9, 6, GLOVE.darkened(0.04))
	for i in 4:
		var x := -0.057 + i * 0.038
		_finger(s, Vector3(x, 0.012, -0.130 - 0.010 * (1.5 - absf(i - 1.5))), Vector3(x * 0.9, 0.03, -1.0), Vector3(0, -0.24, 0), [0.042, 0.032, 0.024], 0.0195 - 0.0015 * absf(i - 1.5), GLOVE)
	_finger(s, Vector3(-0.070, 0.0, -0.045), Vector3(-0.75, 0.10, -0.80), Vector3(0.28, -0.05, -0.2), [0.044, 0.036], 0.022, GLOVE)
	for i in 3:                                       # the seams on its back
		s.bar(Vector3(-0.032 + i * 0.032, 0.040, -0.085), Vector3(-0.028 + i * 0.028, 0.044, -0.02), 0.0045, 0.0045, 6, CUFF)
	return s

static func fist() -> RefCounted:
	var s := Shapes.new()
	_arm(s, Vector3(0.13, -0.39, 1.48), Vector3(0.0, -0.03, 0.075), 0.060)      # long: at the end of a sweep its end is not seen
	s.lump(Vector3(0.006, -0.020, -0.015), Vector3(0.068, 0.066, 0.080), 11, 6, GLOVE)
	for i in 4:                                       # the fingers round the grip
		var y := 0.026 - i * 0.030
		_finger(s, Vector3(0.030, y, -0.080 + i * 0.004), Vector3(-1.0, 0.0, -0.25), Vector3(-0.10, 0.0, 0.75), [0.050, 0.034], 0.0185, GLOVE.lightened(0.03 * (i % 2)))
	_finger(s, Vector3(0.030, 0.040, -0.030), Vector3(-0.55, 0.42, -0.75), Vector3(-0.35, -0.25, 0.0), [0.042, 0.032], 0.021, GLOVE.lightened(0.05))
	return s

# ---- the tools -----------------------------------------------------------------------------------------------------------------

static func _rake(s: RefCounted) -> void:
	s.bar(Vector3(0, -0.12, 0.46), Vector3(0, 0.09, -0.58), 0.023, 0.020, 10, WOOD.darkened(0.08), WOOD.lightened(0.06))
	s.lump(Vector3(0, -0.12, 0.465), Vector3(0.025, 0.025, 0.018), 10, 5, RED)
	for z: float in [0.10, 0.16]:
		s.bar(Vector3(0, -0.047 - z * 0.05, z + 0.012), Vector3(0, -0.043 - z * 0.05, z - 0.012), 0.0265, 0.0265, 10, CUFF)
	s.bar(Vector3(0, 0.074, -0.50), Vector3(0, 0.10, -0.65), 0.030, 0.034, 10, METAL)
	for side: float in [-1.0, 1.0]:                   # two stays from the handle to the bar
		s.bar(Vector3(0, 0.082, -0.54), Vector3(side * 0.17, 0.10, -0.66), 0.010, 0.010, 6, METAL)
	s.block(Vector3(0, 0.10, -0.67), Vector3(0.60, 0.050, 0.044), RED, 0.012)
	for i in 9:
		var x := -0.272 + i * 0.068
		s.bar(Vector3(x, 0.095, -0.685), Vector3(x * 1.06, 0.035, -0.775), 0.0115, 0.0105, 6, METAL)
		s.bar(Vector3(x * 1.06, 0.035, -0.775), Vector3(x * 1.07, -0.075, -0.755), 0.0105, 0.003, 6, METAL)

static func _vacuum(s: RefCounted) -> void:
	var teal := Color(0.16, 0.60, 0.55, 0.40)
	s.lump(Vector3(0, 0.02, 0.15), Vector3(0.128, 0.128, 0.205), 16, 10, teal)
	s.bar(Vector3(0, 0.02, 0.105), Vector3(0, 0.02, 0.145), 0.1325, 0.1325, 18, CREAM)                      # a band, and the grille behind
	s.bar(Vector3(0, 0.02, 0.30), Vector3(0, 0.02, 0.37), 0.088, 0.066, 14, DARK)
	for i in 5:
		s.box(Vector3(0, -0.018 + i * 0.019, 0.372), Vector3(0.09, 0.007, 0.006), METAL)
	s.bar(Vector3(0, 0.02, -0.02), Vector3(0, 0.03, -0.36), 0.050, 0.050, 12, Color(0.93, 0.95, 0.95, 0.5))
	for i in 6:                                       # the hose
		s.bar(Vector3(0, 0.022, -0.050 - i * 0.050), Vector3(0, 0.022, -0.075 - i * 0.050), 0.064, 0.064, 12, DARK)
	s.pipe(Vector3(0, 0.03, -0.35), Vector3(0, 0.03, -0.53), 0.056, 0.130, 18, YELLOW)                      # the horn: wide, and hollow
	s.pipe(Vector3(0, 0.03, -0.53), Vector3(0, 0.03, -0.63), 0.130, 0.215, 18, YELLOW)
	s.pipe(Vector3(0, 0.03, -0.63), Vector3(0, 0.03, -0.655), 0.215, 0.222, 18, CREAM)
	s.pipe(Vector3(0, 0.03, -0.655), Vector3(0, 0.03, -0.53), 0.208, 0.120, 18, YELLOW.darkened(0.35), true)
	s.pipe(Vector3(0, 0.03, -0.53), Vector3(0, 0.03, -0.355), 0.120, 0.045, 18, DARK.darkened(0.4), true)
	s.block(Vector3(0, 0.182, 0.13), Vector3(0.036, 0.034, 0.23), DARK, 0.010)
	for z: float in [0.045, 0.215]:
		s.block(Vector3(0, 0.150, z), Vector3(0.034, 0.055, 0.030), DARK, 0.008)
	s.block(Vector3(0, -0.125, 0.10), Vector3(0.050, 0.17, 0.070), DARK, 0.012)
	s.bar(Vector3(0.105, 0.075, 0.19), Vector3(0.135, 0.092, 0.19), 0.022, 0.022, 10, YELLOW)

static func _gun(s: RefCounted) -> void:
	s.block(Vector3(0, 0.02, 0.05), Vector3(0.118, 0.136, 0.36), RED, 0.022)
	s.block(Vector3(0, 0.02, 0.05), Vector3(0.126, 0.030, 0.30), CREAM, 0.008)
	s.block(Vector3(0, -0.13, 0.13), Vector3(0.058, 0.18, 0.082), DARK, 0.014, Basis(Vector3.RIGHT, 0.25))
	s.bar(Vector3(0, -0.055, 0.03), Vector3(0, -0.105, 0.045), 0.010, 0.010, 6, METAL)                      # its trigger, and the guard round it
	s.bar(Vector3(0, -0.055, -0.03), Vector3(0, -0.125, 0.0), 0.008, 0.008, 6, DARK)
	s.bar(Vector3(0, -0.125, 0.0), Vector3(0, -0.125, 0.09), 0.008, 0.008, 6, DARK)
	s.bar(Vector3(0, 0.03, -0.12), Vector3(0, 0.03, -0.42), 0.044, 0.044, 14, METAL)
	for z: float in [-0.19, -0.27, -0.35]:
		s.bar(Vector3(0, 0.03, z), Vector3(0, 0.03, z - 0.022), 0.054, 0.054, 14, RED)
	s.pipe(Vector3(0, 0.03, -0.42), Vector3(0, 0.03, -0.55), 0.050, 0.105, 18, YELLOW)
	s.pipe(Vector3(0, 0.03, -0.55), Vector3(0, 0.03, -0.42), 0.100, 0.038, 18, DARK.darkened(0.4), true)
	preload("res://src/view/farm.gd").bag(s, Vector3(0, 0.085, 0.03), 0.112, 0.185)                         # popcorn on top, in stripes

static func _rocket(s: RefCounted) -> void:
	var green := Color(0.40, 0.53, 0.27, 0.65)
	s.pipe(Vector3(0, 0.08, 0.46), Vector3(0, 0.08, -0.40), 0.113, 0.113, 18, green)
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.46), 0.104, 0.104, 18, DARK.darkened(0.3), true)
	for z: float in [0.47, 0.10, -0.36]:              # bands, and the rim at either end
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z - 0.055), 0.127, 0.127, 18, YELLOW if z > 0.4 else green.darkened(0.38))
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z + 0.001), 0.127, 0.104, 18, green.darkened(0.38))
	s.pipe(Vector3(0, 0.08, -0.12), Vector3(0, 0.08, -0.16), 0.1155, 0.1155, 18, CREAM)
	s.block(Vector3(0, -0.12, 0.22), Vector3(0.050, 0.25, 0.070), DARK, 0.012)
	s.block(Vector3(0, -0.09, -0.12), Vector3(0.046, 0.19, 0.060), DARK, 0.012)
	s.block(Vector3(0, 0.225, -0.06), Vector3(0.030, 0.060, 0.13), DARK, 0.008)
	s.bar(Vector3(0, 0.255, -0.115), Vector3(0, 0.285, -0.115), 0.007, 0.007, 6, YELLOW)
	s.lump(Vector3(0, 0.08, -0.46), Vector3(0.082, 0.082, 0.255), 12, 9, Color("eda91f"))                    # what it fires is a corncob
	for ring in 5:
		var z := -0.46 - 0.03 - ring * 0.044
		var r := 0.084 * sqrt(maxf(0.02, 1.0 - pow((z + 0.46) / 0.255, 2.0)))
		for i in 9:
			var a := TAU * (i + 0.5 * (ring % 2)) / 9.0
			s.lump(Vector3(cos(a) * r, 0.08 + sin(a) * r, z), Vector3(0.024, 0.024, 0.022), 5, 3, Color(1.0, 0.82, 0.27, 0.7))
	for i in 6:
		var a := TAU * i / 6.0
		s.leaf(Vector3(cos(a) * 0.075, 0.08 + sin(a) * 0.075, -0.36), Vector3(cos(a), sin(a), -0.9).normalized(), 0.13, 0.058, 0.0, 0.0, 2, Color("4f8a34"), Color("9ccb57"))
