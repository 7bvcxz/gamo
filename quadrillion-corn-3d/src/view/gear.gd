extends RefCounted
## The tools as shapes: the same one stands in the house and lies in the hand. A tool points to -z, its grip is at the origin, and it is about a
## metre long. Each has an outline of its own, to be told from afar and from the corner of the eye: a comb, a horn, a box with a barrel, a corncob in a tube.

const Shapes := preload("res://src/view/shapes.gd")
const WOOD := Color("b57a43")
const METAL := Color("9aa3ab")
const DARK := Color("4a5058")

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

static func _rake(s: RefCounted) -> void:
	s.bar(Vector3(0, -0.10, 0.42), Vector3(0, 0.10, -0.62), 0.024, 0.021, 8, WOOD)
	s.bar(Vector3(0, 0.08, -0.52), Vector3(0, 0.10, -0.64), 0.034, 0.034, 8, Color("d8412f"))
	s.box(Vector3(0, 0.10, -0.66), Vector3(0.58, 0.045, 0.05), Color("d8412f"))
	for i in 8:
		var x := -0.265 + i * 0.0757
		s.bar(Vector3(x, 0.10, -0.67), Vector3(x * 1.06, 0.02, -0.76), 0.013, 0.012, 5, METAL)
		s.bar(Vector3(x * 1.06, 0.02, -0.76), Vector3(x * 1.06, -0.07, -0.74), 0.012, 0.004, 5, METAL)

static func _vacuum(s: RefCounted) -> void:
	var teal := Color("2f9e92")
	s.lump(Vector3(0, 0.02, 0.14), Vector3(0.13, 0.13, 0.20), 12, 7, teal)
	s.bar(Vector3(0, 0.02, 0.30), Vector3(0, 0.02, 0.36), 0.085, 0.06, 10, DARK)
	s.bar(Vector3(0, 0.02, -0.02), Vector3(0, 0.03, -0.34), 0.055, 0.055, 10, Color("e9eef0"))
	for i in 4:
		s.bar(Vector3(0, 0.02, -0.06 - i * 0.07), Vector3(0, 0.02, -0.085 - i * 0.07), 0.066, 0.066, 10, DARK)
	s.pipe(Vector3(0, 0.03, -0.34), Vector3(0, 0.03, -0.62), 0.055, 0.21, 12, Color("ffc53a"))       # the horn: wide, and hollow
	s.pipe(Vector3(0, 0.03, -0.62), Vector3(0, 0.03, -0.345), 0.205, 0.045, 12, DARK, true)
	s.box(Vector3(0, 0.17, 0.12), Vector3(0.035, 0.05, 0.22), DARK)
	s.box(Vector3(0, -0.12, 0.10), Vector3(0.05, 0.16, 0.07), DARK)

static func _gun(s: RefCounted) -> void:
	var red := Color("d8412f")
	var cream := Color("fff3d8")
	s.box(Vector3(0, 0.02, 0.04), Vector3(0.12, 0.14, 0.36), red)
	s.box(Vector3(0, -0.12, 0.12), Vector3(0.06, 0.17, 0.08), DARK, Basis(Vector3.RIGHT, 0.25))
	s.bar(Vector3(0, 0.03, -0.14), Vector3(0, 0.03, -0.42), 0.045, 0.045, 10, METAL)
	s.pipe(Vector3(0, 0.03, -0.42), Vector3(0, 0.03, -0.54), 0.05, 0.10, 12, Color("ffc53a"))
	s.pipe(Vector3(0, 0.03, -0.54), Vector3(0, 0.03, -0.42), 0.097, 0.04, 12, DARK, true)
	for i in 8:                                            # the box of popcorn on top, in stripes
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		var c := cream if i % 2 == 0 else red
		var low := func(t: float) -> Vector3: return Vector3(cos(t) * 0.075, 0.09, sin(t) * 0.075 + 0.02)
		var high := func(t: float) -> Vector3: return Vector3(cos(t) * 0.115, 0.27, sin(t) * 0.115 + 0.02)
		s.quad(low.call(a), low.call(b), high.call(b), high.call(a), c, Vector3(cos((a + b) * 0.5), -0.2, sin((a + b) * 0.5)).normalized())
	for i in 7:
		var a := i * 2.4
		s.lump(Vector3(cos(a) * 0.065, 0.285 + 0.02 * (i % 3), sin(a) * 0.065 + 0.02), Vector3.ONE * 0.05, 6, 4, [Color("fffaf0"), Color("fff0d2"), Color("ffe39a")][i % 3])

static func _rocket(s: RefCounted) -> void:
	var green := Color("5d7d3a")
	s.pipe(Vector3(0, 0.08, 0.46), Vector3(0, 0.08, -0.40), 0.115, 0.115, 12, green)
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.46), 0.112, 0.112, 12, DARK, true)
	for z: float in [0.44, 0.10, -0.38]:
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z - 0.06), 0.13, 0.13, 12, green.darkened(0.35))
	s.box(Vector3(0, -0.12, 0.22), Vector3(0.05, 0.25, 0.07), DARK)
	s.box(Vector3(0, 0.23, -0.06), Vector3(0.03, 0.07, 0.12), DARK)
	s.lump(Vector3(0, 0.08, -0.46), Vector3(0.088, 0.088, 0.26), 10, 8, Color("ffcf3f"))                 # what it fires is a corncob
	for i in 5:
		var a := TAU * i / 5.0
		s.leaf(Vector3(cos(a) * 0.07, 0.08 + sin(a) * 0.07, -0.34), Vector3(cos(a), sin(a), 0.0), 0.10, 0.06, 0.0, 0.0, 2, green, Color("9ccb57"))
