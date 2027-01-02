extends RefCounted
## The hands and the tools as shapes: the same tool stands in the house and lies in the hand. A tool points to -z, its grip is at the origin, and it is
## about a metre long. Each has an outline of its own, to be told from afar and from the corner of the eye: a comb, a horn, a box with a barrel, a corncob in a tube.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
static var WOOD: Color:
	get: return Look.paint(&"gear.wood", Color("c08a50"))
static var METAL: Color:
	get: return Look.paint(&"gear.metal", Color(0.72, 0.76, 0.80, 0.30))
static var DARK: Color:
	get: return Look.paint(&"gear.dark", Color(0.24, 0.27, 0.30, 0.65))
static var RED: Color:
	get: return Look.paint(&"gear.red", Color(0.80, 0.27, 0.20, 0.50))
static var CREAM: Color:
	get: return Look.paint(&"gear.cream", Color("fbf0d8"))
static var YELLOW: Color:
	get: return Look.paint(&"gear.yellow", Color(1.0, 0.77, 0.23, 0.50))
static var GLOVE: Color:
	get: return Look.paint(&"gear.glove", Color(0.86, 0.65, 0.40))
static var CUFF: Color:
	get: return Look.paint(&"gear.cuff", Color("a86a3a"))
static var SLEEVE: Color:
	get: return Look.paint(&"gear.sleeve", Color("4478b5"))

## How each lies in the hand: smaller and further out than on its stand, so that its end is before the eye and never behind it.
const IN_HAND := {"rake": [1.0, Vector3.ZERO], "vacuum": [0.62, Vector3(-0.012, 0.055, -0.098)], "gun": [0.66, Vector3(-0.01, 0.06, -0.12)], "rocket": [0.60, Vector3(-0.01, 0.085, -0.17)],
	"solar_lance": [0.62, Vector3(-0.01, 0.06, -0.14)], "orbit_reapers": [0.66, Vector3(-0.01, 0.05, -0.10)],
	"crescent_scythe": [1.0, Vector3.ZERO], "returning_disc": [0.70, Vector3(-0.01, 0.05, -0.10)], "chain_spark": [0.66, Vector3(-0.01, 0.06, -0.12)],
	"quake_ring": [0.80, Vector3(0.0, 0.02, -0.06)], "harvest_roller": [1.0, Vector3.ZERO], "petal_burst": [0.66, Vector3(-0.01, 0.06, -0.12)]}

## And on its stand: how large, and how far its nose is up.
const ON_STAND := {"rake": [1.05, 1.25], "vacuum": [1.5, 0.35], "gun": [1.6, 0.25], "rocket": [1.45, 0.45], "solar_lance": [1.25, 0.55], "orbit_reapers": [1.5, 0.30],
	"crescent_scythe": [1.05, 1.25], "returning_disc": [1.5, 0.45], "chain_spark": [2.3, 0.30],
	"quake_ring": [1.5, 0.9], "harvest_roller": [1.0, 1.1], "petal_burst": [1.9, 0.30]}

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
		"solar_lance":
			_solar_lance(s)
		"orbit_reapers":
			_orbit_reapers(s)
		"crescent_scythe":
			_crescent_scythe(s)
		"returning_disc":
			_returning_disc(s)
		"chain_spark":
			_chain_spark(s)
		"quake_ring":
			_quake_ring(s)
		"harvest_roller":
			_harvest_roller(s)
		"petal_burst":
			_petal_burst(s)
		_:
			return null
	return Look.shape(StringName("tool_" + id), s).mesh(paint)

# ---- the hand: a leather glove as one skin, its cuff, and the sleeve --------------------------------------------------------------

## The player's hand in one of its poses: "open" (nothing in it), "grip" (round a grip that stands upright in it), "pole" (round the rake's handle).
## The meshes are made by tools/build_hand.gd and read here: one skin without a seam, with its own normals and colours.
static func hand(pose: String, paint: Material) -> Mesh:
	var m: ArrayMesh = (load("res://assets/hand/%s.res" % pose) as ArrayMesh).duplicate()
	var dress: RefCounted = Look.worn()
	if dress.restyles or dress.paints.has(&"gear.glove") or dress.paints.has(&"gear.sleeve"):      # (#289) the skin stays; what it is of has the theme's colours
		var a := m.surface_get_arrays(0)
		var names: Array = (Shapes.looks()["matters"] as Dictionary).keys()
		var colour: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var which: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		for part: Array in [["hide", GLOVE, Color(0.86, 0.65, 0.40)], ["cloth", SLEEVE, Color("4478b5")]]:      # painted anew as much as the paint differs from the one it was made with
			var n := names.find(part[0])
			var much := Color(part[1].r / part[2].r, part[1].g / part[2].g, part[1].b / part[2].b)
			for i in colour.size():
				if int(which[i].x) == n:
					colour[i] = Color(colour[i].r * much.r, colour[i].g * much.g, colour[i].b * much.b, colour[i].a).clamp()
		var is_now: Array = dress.restyle(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], colour, which, names, false, false)
		a[Mesh.ARRAY_VERTEX] = is_now[0]
		a[Mesh.ARRAY_NORMAL] = is_now[1]
		a[Mesh.ARRAY_COLOR] = is_now[2]
		m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, paint)
	return m

## Which pose holds a tool.
const PETALS: Array[Color] = [Color(0.94, 0.54, 0.69, 0.5), Color(1.0, 0.82, 0.25, 0.5), Color(0.56, 0.84, 0.42, 0.5), Color(0.49, 0.78, 0.94, 0.5), Color(0.80, 0.60, 0.92, 0.5)]      # the petals of the petal burst (#299), in the order in which they fly
const HOLDS := {"hand": "open", "rake": "pole", "vacuum": "grip", "gun": "grip", "rocket": "grip", "solar_lance": "grip", "orbit_reapers": "grip", "crescent_scythe": "pole", "returning_disc": "grip", "chain_spark": "grip", "quake_ring": "pole", "harvest_roller": "pole", "petal_burst": "grip"}

# ---- the tools -----------------------------------------------------------------------------------------------------------------

static func _rake(s: RefCounted) -> void:
	s.of("wood")
	s.bar(Vector3(0, -0.12, 0.46), Vector3(0, 0.09, -0.58), 0.023, 0.020, 14, WOOD.darkened(0.08), WOOD.lightened(0.06))
	s.of("enamel")
	s.lump(Vector3(0, -0.12, 0.465), Vector3(0.025, 0.025, 0.018), 10, 5, RED)
	s.of("cloth")
	for z: float in [0.10, 0.16]:
		s.bar(Vector3(0, -0.047 - z * 0.05, z + 0.012), Vector3(0, -0.043 - z * 0.05, z - 0.012), 0.0265, 0.0265, 14, CUFF)
	s.of("metal")
	s.bar(Vector3(0, 0.074, -0.50), Vector3(0, 0.10, -0.65), 0.030, 0.034, 14, METAL)
	for z: float in [-0.53, -0.59]:                   # two rivets hold it to the handle
		s.lump(Vector3(0, 0.112 - z * 0.02, z), Vector3(0.008, 0.006, 0.008), 8, 5, METAL.lightened(0.2))
	for side: float in [-1.0, 1.0]:                   # two stays from the handle to the bar
		s.bar(Vector3(0, 0.082, -0.54), Vector3(side * 0.17, 0.10, -0.66), 0.010, 0.010, 8, METAL)
	s.of("enamel")
	s.block(Vector3(0, 0.10, -0.67), Vector3(0.60, 0.050, 0.044), RED, 0.012)
	s.of("metal")
	for i in 9:
		var x := -0.272 + i * 0.068
		s.bar(Vector3(x, 0.095, -0.685), Vector3(x * 1.06, 0.035, -0.775), 0.0115, 0.0105, 8, METAL)
		s.bar(Vector3(x * 1.06, 0.035, -0.775), Vector3(x * 1.07, -0.075, -0.755), 0.0105, 0.003, 8, METAL)

static func _vacuum(s: RefCounted) -> void:
	var teal := Color(0.16, 0.60, 0.55, 0.40)
	s.of("enamel")
	s.lump(Vector3(0, 0.02, 0.15), Vector3(0.128, 0.128, 0.205), 24, 15, teal)
	s.bar(Vector3(0, 0.02, 0.105), Vector3(0, 0.02, 0.145), 0.1325, 0.1325, 24, CREAM)                      # a band, and the grille behind
	s.of("rubber")
	s.bar(Vector3(0, 0.02, 0.30), Vector3(0, 0.02, 0.37), 0.088, 0.066, 20, DARK)
	s.of("metal")
	for i in 5:
		s.box(Vector3(0, -0.018 + i * 0.019, 0.372), Vector3(0.09, 0.007, 0.006), METAL)
	for i in 4:                                       # screws in the band
		var a := TAU * i / 4.0 + 0.785
		s.lump(Vector3(cos(a) * 0.133, 0.02 + sin(a) * 0.133, 0.125), Vector3(0.007, 0.007, 0.007), 6, 4, METAL)
	s.bar(Vector3(0, 0.02, -0.02), Vector3(0, 0.03, -0.36), 0.050, 0.050, 12, Color(0.93, 0.95, 0.95, 0.5))
	s.of("rubber")
	for i in 11:                                      # the hose, ring by ring
		var z := -0.040 - i * 0.027
		s.pipe(Vector3(0, 0.022, z), Vector3(0, 0.022, z - 0.0135), 0.054, 0.064, 16, DARK)
		s.pipe(Vector3(0, 0.022, z - 0.0135), Vector3(0, 0.022, z - 0.027), 0.064, 0.054, 16, DARK.lightened(0.05))
	s.of("metal")
	s.pipe(Vector3(0, 0.03, -0.35), Vector3(0, 0.03, -0.53), 0.056, 0.130, 26, YELLOW)                      # the horn: wide, and hollow
	s.pipe(Vector3(0, 0.03, -0.53), Vector3(0, 0.03, -0.63), 0.130, 0.215, 26, YELLOW)
	s.pipe(Vector3(0, 0.03, -0.63), Vector3(0, 0.03, -0.655), 0.215, 0.222, 26, CREAM)
	s.pipe(Vector3(0, 0.03, -0.655), Vector3(0, 0.03, -0.53), 0.208, 0.120, 26, YELLOW.darkened(0.35), true)
	s.pipe(Vector3(0, 0.03, -0.53), Vector3(0, 0.03, -0.355), 0.120, 0.045, 26, DARK.darkened(0.4), true)
	s.of("rubber")
	s.block(Vector3(0, 0.182, 0.13), Vector3(0.036, 0.034, 0.23), DARK, 0.010)
	for z: float in [0.045, 0.215]:
		s.block(Vector3(0, 0.150, z), Vector3(0.034, 0.055, 0.030), DARK, 0.008)
	s.block(Vector3(0, -0.125, 0.10), Vector3(0.050, 0.17, 0.070), DARK, 0.012)
	s.bar(Vector3(0.105, 0.075, 0.19), Vector3(0.135, 0.092, 0.19), 0.022, 0.022, 10, YELLOW)

static func _gun(s: RefCounted) -> void:
	s.of("enamel")
	s.block(Vector3(0, 0.02, 0.05), Vector3(0.118, 0.136, 0.36), RED, 0.022)
	s.block(Vector3(0, 0.02, 0.05), Vector3(0.126, 0.030, 0.30), CREAM, 0.008)
	s.of("rubber")
	s.block(Vector3(0, -0.13, 0.13), Vector3(0.058, 0.18, 0.082), DARK, 0.014, Basis(Vector3.RIGHT, 0.25))
	s.of("metal")
	for side: float in [-1.0, 1.0]:                   # screws in its sides
		for z: float in [-0.095, 0.195]:
			s.lump(Vector3(side * 0.060, 0.062, z), Vector3(0.004, 0.008, 0.008), 8, 4, METAL)
	s.bar(Vector3(0, -0.055, 0.03), Vector3(0, -0.105, 0.045), 0.010, 0.010, 6, METAL)                      # its trigger, and the guard round it
	s.bar(Vector3(0, -0.055, -0.03), Vector3(0, -0.125, 0.0), 0.008, 0.008, 6, DARK)
	s.bar(Vector3(0, -0.125, 0.0), Vector3(0, -0.125, 0.09), 0.008, 0.008, 6, DARK)
	s.bar(Vector3(0, 0.03, -0.12), Vector3(0, 0.03, -0.42), 0.044, 0.044, 20, METAL)
	for z: float in [-0.19, -0.27, -0.35]:
		s.bar(Vector3(0, 0.03, z), Vector3(0, 0.03, z - 0.022), 0.054, 0.054, 20, RED)
	s.pipe(Vector3(0, 0.03, -0.42), Vector3(0, 0.03, -0.55), 0.050, 0.105, 24, YELLOW)
	s.pipe(Vector3(0, 0.03, -0.55), Vector3(0, 0.03, -0.42), 0.100, 0.038, 24, DARK.darkened(0.4), true)
	preload("res://src/view/farm.gd").bag(s, Vector3(0, 0.085, 0.03), 0.112, 0.185)                         # popcorn on top, in stripes
	s.bar(Vector3(0.052, 0.020, 0.120), Vector3(0.084, 0.020, 0.120), 0.024, 0.019, 8, METAL)             # and a fuse on its right side (#282): a brass nipple, a cord that stands up, a burnt end. Fuse.gd lets it glow while the gun is held
	s.of("cloth")
	var was := Vector3(0.080, 0.020, 0.120)
	for i in 7:
		var t := (i + 1) / 7.0
		var p: Vector3 = _fuse(t)
		s.pipe(was, p, 0.0105, 0.0100, 6, (CREAM.darkened(0.12) if i % 2 == 0 else WOOD) if i < 6 else Color("3a2a22"))
		was = p

## Where the fuse runs: out of the side and up, to the end that burns (fuse.gd END).
static func _fuse(t: float) -> Vector3:
	return Vector3(0.080, 0.020, 0.120).bezier_interpolate(Vector3(0.140, 0.018, 0.125), Vector3(0.172, 0.030, 0.118), preload("res://src/view/fuse.gd").END, t)

## The solar lance (#297): a long dark tube with brass rings, a pane that drinks the sun on its back, and a yellow glass at its point. Told from the
## rocket's fat tube by how long and thin it is, and from the gun by its pane.
static func _solar_lance(s: RefCounted) -> void:
	var violet := Color(0.36, 0.27, 0.50, 0.55)
	s.of("enamel")
	s.pipe(Vector3(0, 0.04, 0.34), Vector3(0, 0.04, -0.62), 0.046, 0.038, 18, violet)
	s.of("rubber")
	s.block(Vector3(0, -0.10, 0.10), Vector3(0.054, 0.18, 0.076), DARK, 0.014, Basis(Vector3.RIGHT, 0.22))
	s.of("metal")
	for z: float in [0.30, 0.02, -0.26, -0.54]:       # brass rings
		s.pipe(Vector3(0, 0.04, z), Vector3(0, 0.04, z - 0.04), 0.056, 0.054, 18, YELLOW)
	s.pipe(Vector3(0, 0.04, 0.34), Vector3(0, 0.04, 0.40), 0.050, 0.030, 14, METAL)
	s.of("enamel")
	s.block(Vector3(0, 0.125, -0.12), Vector3(0.20, 0.012, 0.34), DARK.darkened(0.25), 0.004, Basis(Vector3.RIGHT, 0.10))      # the pane, and its cells
	for i in 3:
		for side: float in [-1.0, 1.0]:
			s.block(Vector3(side * 0.048, 0.134 + 0.010 * (1 - i), -0.12 + (i - 1) * 0.105), Vector3(0.082, 0.006, 0.090), Color(0.20, 0.32, 0.55, 0.7), 0.003, Basis(Vector3.RIGHT, 0.10))
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.06, 0.075, -0.12), Vector3(side * 0.07, 0.118, -0.12), 0.008, 0.008, 6, METAL)
	s.of("enamel")
	s.pipe(Vector3(0, 0.04, -0.62), Vector3(0, 0.04, -0.70), 0.040, 0.070, 18, YELLOW)                  # the glass at its point: a cup, and a bright stone in it
	s.pipe(Vector3(0, 0.04, -0.70), Vector3(0, 0.04, -0.62), 0.066, 0.020, 18, CREAM, true)
	s.lump(Vector3(0, 0.04, -0.665), Vector3(0.026, 0.026, 0.030), 10, 6, YELLOW.lightened(0.5))

## The orbit reapers (#297) as they are carried: a short grip with a red hub, and three curved blades folded to it. When they are set going the blades
## are round the player and not here (world_view.gd): `reaper` is one of them.
static func _orbit_reapers(s: RefCounted) -> void:
	s.of("rubber")
	s.block(Vector3(0, -0.09, 0.06), Vector3(0.056, 0.20, 0.070), DARK, 0.014, Basis(Vector3.RIGHT, 0.18))
	s.of("metal")
	s.bar(Vector3(0, 0.0, 0.06), Vector3(0, 0.05, -0.16), 0.022, 0.020, 10, METAL)
	s.of("enamel")
	s.pipe(Vector3(0, 0.03, -0.16), Vector3(0, 0.09, -0.16), 0.105, 0.105, 22, RED)
	s.pipe(Vector3(0, 0.09, -0.16), Vector3(0, 0.105, -0.16), 0.105, 0.060, 22, RED.darkened(0.25))
	s.lump(Vector3(0, 0.108, -0.16), Vector3(0.040, 0.014, 0.040), 10, 5, YELLOW)
	s.of("metal")
	for i in 3:
		var turn := Basis(Vector3.UP, TAU * i / 3.0 + 0.4)
		_blade(s, Vector3(0, 0.06, -0.16), turn, 0.11, 0.30)

## The quake ring (#299): a short heavy tamper — a thick wooden shaft with a crossbar to hold, and at its lower end a broad iron foot ringed in
## yellow: what is struck on the ground.
static func _quake_ring(s: RefCounted) -> void:
	s.of("wood")
	s.bar(Vector3(0, 0, 0.22), Vector3(0, 0, -0.62), 0.026, 0.026, 8, WOOD)
	s.bar(Vector3(-0.16, 0, 0.16), Vector3(0.16, 0, 0.16), 0.018, 0.018, 8, WOOD)
	s.of("metal")
	s.pipe(Vector3(0, 0, -0.60), Vector3(0, 0, -0.74), 0.13, 0.15, 14, DARK)
	s.pipe(Vector3(0, 0, -0.74), Vector3(0, 0, -0.745), 0.15, 0.0, 14, METAL)
	s.pipe(Vector3(0, 0, -0.60), Vector3(0, 0, -0.595), 0.13, 0.03, 14, DARK)
	s.of("enamel")
	s.pipe(Vector3(0, 0, -0.665), Vector3(0, 0, -0.705), 0.156, 0.160, 14, YELLOW)

## The harvest roller (#299): a long handle with a fork at its end. The drum it pushes is the farm's to draw (arsenal_view.gd): it rolls on the ground
## before the feet, and not in the hand.
static func _harvest_roller(s: RefCounted) -> void:
	s.of("wood")
	s.bar(Vector3(0, 0, 0.26), Vector3(0, 0, -0.80), 0.020, 0.018, 8, WOOD)
	s.of("metal")
	s.pipe(Vector3(0, 0, -0.76), Vector3(0, 0, -0.84), 0.028, 0.026, 8, DARK)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(0, 0, -0.82), Vector3(side * 0.20, 0, -0.98), 0.014, 0.012, 6, METAL)
		s.bar(Vector3(side * 0.20, 0, -0.98), Vector3(side * 0.20, 0, -1.12), 0.012, 0.012, 6, METAL)
	s.of("enamel")
	s.lump(Vector3(0, 0.012, -0.82), Vector3(0.040, 0.022, 0.040), 8, 4, RED)

## The drum of the roller, a metre wide and lying along x, with four ribs that show that it turns: scaled to the lane's width where it is drawn.
static func drum(paint: Material) -> Mesh:
	var s := Shapes.new()
	s.of("enamel")
	s.pipe(Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), 0.24, 0.24, 14, RED)
	s.pipe(Vector3(-0.5, 0, 0), Vector3(-0.505, 0, 0), 0.24, 0.0, 14, DARK)
	s.pipe(Vector3(0.5, 0, 0), Vector3(0.505, 0, 0), 0.24, 0.0, 14, DARK)
	for i in 4:
		var out := Basis(Vector3.RIGHT, TAU * i / 4.0) * Vector3(0, 0.25, 0)
		s.box(out, Vector3(0.96, 0.05, 0.07), YELLOW, Basis(Vector3.RIGHT, TAU * i / 4.0))
	return Look.shape(&"roller_drum", s).mesh(paint)

## The petal burst (#299): a short green stem in the hand that opens into a cup of five petals in five colours, a yellow heart in it.
static func _petal_burst(s: RefCounted) -> void:
	s.of("rubber")
	s.block(Vector3(0, -0.10, 0.08), Vector3(0.054, 0.20, 0.070), DARK, 0.014, Basis(Vector3.RIGHT, 0.2))
	s.of("enamel")
	s.bar(Vector3(0, 0.0, 0.08), Vector3(0, 0.03, -0.26), 0.026, 0.034, 10, Color(0.36, 0.62, 0.30, 0.5))
	s.lump(Vector3(0, 0.03, -0.30), Vector3(0.05, 0.05, 0.05), 10, 5, YELLOW)
	for i in 5:
		var turn := Basis(Vector3.FORWARD, TAU * i / 5.0)
		var tip: Vector3 = Vector3(0, 0.03, -0.30) + turn * Vector3(0, 0.15, -0.16)
		var left: Vector3 = Vector3(0, 0.03, -0.30) + turn * Vector3(-0.07, 0.07, -0.06)
		var right: Vector3 = Vector3(0, 0.03, -0.30) + turn * Vector3(0.07, 0.07, -0.06)
		var root := Vector3(0, 0.03, -0.27)
		var c: Color = PETALS[i]
		for pair: Array in [[root, left, tip], [root, tip, right]]:
			s.tri(pair[0], pair[1], pair[2], c)
			s.tri(pair[2], pair[1], pair[0], c.darkened(0.25))

## The crescent scythe (#298): a long handle like the rake's, and at its end one broad blade bent like a young moon, lying flat. Told from the rake by
## the blade: one curve where the rake has a row of teeth.
static func _crescent_scythe(s: RefCounted) -> void:
	s.of("wood")
	s.bar(Vector3(0, 0, 0.26), Vector3(0, 0, -0.98), 0.020, 0.018, 8, WOOD)
	s.of("metal")
	s.pipe(Vector3(0, 0, -0.92), Vector3(0, 0, -1.02), 0.028, 0.026, 8, DARK)
	const R := 0.46                                   # the blade: a young moon lying flat across the handle's end, its horns to the sides and back to the holder
	var c := Vector3(0, 0.0, -0.62)
	var was_out := Vector3.ZERO
	var was_in := Vector3.ZERO
	var was_edge := Vector3.ZERO
	for i in 15:
		var a := deg_to_rad(lerpf(-96.0, 96.0, i / 14.0))
		var ray := Vector3(sin(a), 0, -cos(a))
		var w := 0.19 * pow(cos(a * 90.0 / 96.0), 0.7) + 0.004
		var out := c + ray * R
		var edge := c + ray * (R - 0.035)
		var inn := c + ray * (R - w)
		if i > 0:
			for up: float in [1.0, -1.0]:                 # seen from above and from below
				var lift := Vector3(0, 0.004 * up, 0)
				if up > 0.0:
					s.quad(was_in + lift, was_edge + lift, edge + lift, inn + lift, METAL, Vector3.UP)
					s.quad(was_edge + lift, was_out, out, edge + lift, CREAM, Vector3.UP)      # the ground edge, bright
				else:
					s.quad(inn + lift, edge + lift, was_edge + lift, was_in + lift, METAL.darkened(0.3), Vector3.DOWN)
					s.quad(edge + lift, out, was_out, was_edge + lift, METAL, Vector3.DOWN)
		was_out = out
		was_in = inn
		was_edge = edge
	s.lump(Vector3(0, 0.012, -0.98), Vector3(0.045, 0.022, 0.045), 8, 4, RED)
	s.of("wood")
	s.bar(Vector3(-0.05, -0.02, -0.25), Vector3(-0.05, -0.12, -0.25), 0.016, 0.016, 6, WOOD)      # the short grip a scythe has on its handle

## The returning disc (#298): a flat wheel with a yellow rim and teeth round it, a red boss in its middle, on a short grip. `disc` is the wheel alone, as it flies.
static func _returning_disc(s: RefCounted) -> void:
	_disc_grip(s)
	_wheel(s, Vector3(0, 0.05, -0.26), 0.20)

static func _disc_grip(s: RefCounted) -> void:
	s.of("rubber")
	s.block(Vector3(0, -0.09, 0.08), Vector3(0.054, 0.20, 0.070), DARK, 0.014, Basis(Vector3.RIGHT, 0.18))
	s.of("metal")
	s.bar(Vector3(0, 0.0, 0.08), Vector3(0, 0.03, -0.10), 0.020, 0.018, 8, METAL)
	s.pipe(Vector3(0, 0.03, -0.10), Vector3(0, 0.05, -0.14), 0.030, 0.034, 8, YELLOW)

## What is left in the hand while the disc is out: the grip and its empty cup.
static func disc_thrown(paint: Material) -> Mesh:
	var s := Shapes.new()
	_disc_grip(s)
	return Look.shape(&"disc_grip", s).mesh(paint)

static func _wheel(s: RefCounted, at: Vector3, r: float) -> void:
	s.of("metal")
	s.pipe(at + Vector3(0, -0.012, 0), at + Vector3(0, 0.012, 0), r * 0.86, r * 0.86, 24, METAL)
	s.pipe(at + Vector3(0, 0.012, 0), at + Vector3(0, 0.013, 0), r * 0.86, 0.0, 24, METAL)
	s.pipe(at + Vector3(0, -0.012, 0), at + Vector3(0, -0.013, 0), r * 0.86, 0.0, 24, METAL.darkened(0.25))
	s.of("enamel")
	s.pipe(at + Vector3(0, -0.016, 0), at + Vector3(0, 0.016, 0), r, r, 24, YELLOW)
	s.pipe(at + Vector3(0, 0.016, 0), at + Vector3(0, 0.017, 0), r, r * 0.84, 24, YELLOW)
	s.lump(at + Vector3(0, 0.018, 0), Vector3(r * 0.30, 0.014, r * 0.30), 10, 4, RED)
	s.of("metal")
	for i in 8:                                       # teeth
		var turn := Basis(Vector3.UP, TAU * i / 8.0)
		s.tri(at + turn * Vector3(r, 0, -0.05 * r * 4.0), at + turn * Vector3(r * 1.22, 0, 0.02), at + turn * Vector3(r, 0, 0.05 * r * 4.0), DARK, Vector3.UP)
		s.tri(at + turn * Vector3(r, 0, 0.05 * r * 4.0), at + turn * Vector3(r * 1.22, 0, 0.02), at + turn * Vector3(r, 0, -0.05 * r * 4.0), DARK, Vector3.DOWN)

## The wheel as it flies, a metre across: arsenal_view.gd lays it where the rules have it, turning.
static func disc(paint: Material) -> Mesh:
	var s := Shapes.new()
	_wheel(s, Vector3.ZERO, 0.70)
	return Look.shape(&"disc_flying", s).mesh(paint)

## The chain spark (#298): a short violet box with a coil of copper round its barrel and two brass prongs at its mouth, between which the spark begins.
static func _chain_spark(s: RefCounted) -> void:
	var violet := Color(0.36, 0.27, 0.50, 0.55)
	s.of("enamel")
	s.block(Vector3(0, 0.03, 0.04), Vector3(0.10, 0.12, 0.30), violet, 0.02)
	s.of("rubber")
	s.block(Vector3(0, -0.11, 0.10), Vector3(0.054, 0.18, 0.076), DARK, 0.014, Basis(Vector3.RIGHT, 0.22))
	s.of("metal")
	s.bar(Vector3(0, 0.03, -0.10), Vector3(0, 0.03, -0.40), 0.030, 0.028, 12, METAL)
	for i in 6:                                       # the coil
		s.pipe(Vector3(0, 0.03, -0.14 - i * 0.04), Vector3(0, 0.03, -0.16 - i * 0.04), 0.046, 0.046, 12, WOOD)
	for side: float in [-1.0, 1.0]:                   # the prongs, and a bright bead on each
		s.bar(Vector3(side * 0.03, 0.03, -0.40), Vector3(side * 0.07, 0.03, -0.54), 0.010, 0.008, 6, YELLOW)
		s.lump(Vector3(side * 0.07, 0.03, -0.55), Vector3(0.018, 0.018, 0.018), 8, 4, CREAM)

## One curved blade, from a place `near` metres out of `middle` to `far` metres, lying flat: a quarter of a moon in one piece, broad at its root and thin
## at its point, with a dark edge where it cuts so that it is seen on pale ground too.
static func _blade(s: RefCounted, middle: Vector3, turn: Basis, near: float, far: float) -> void:
	const STEPS := 7
	var back: Array[Vector3] = []
	var front: Array[Vector3] = []
	var edge: Array[Vector3] = []
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var out := lerpf(near, far, t)
		var at := Basis(Vector3.UP, -0.75 * t) * Vector3(out, 0, 0)
		var next := Basis(Vector3.UP, -0.75 * minf(1.0, t + 0.02)) * Vector3(lerpf(near, far, minf(1.0, t + 0.02)), 0, 0)
		var along := (next - at).normalized() if t < 1.0 else (at - Basis(Vector3.UP, -0.75 * (t - 0.02)) * Vector3(lerpf(near, far, t - 0.02), 0, 0)).normalized()
		var side := along.cross(Vector3.UP) * lerpf(0.30, 0.03, t) * (far - near)
		back.append(middle + turn * (at - side * 0.35))
		front.append(middle + turn * (at + side))
		edge.append(middle + turn * (at + side * 1.28))
	for i in STEPS:
		s.quad(back[i], front[i], front[i + 1], back[i + 1], METAL, Vector3.UP)
		s.quad(front[i], back[i], back[i + 1], front[i + 1], METAL.darkened(0.25), Vector3.DOWN)
		s.quad(front[i], edge[i], edge[i + 1], front[i + 1], DARK, Vector3.UP)
		s.quad(edge[i], front[i], front[i + 1], edge[i + 1], DARK, Vector3.DOWN)

## The ring that goes round the player, a metre to the blades' points: three blades in one piece, laid and turned by arsenal_view.gd.
static func reaper_ring(paint: Material) -> Mesh:
	var s := Shapes.new()
	s.of("metal")
	for i in 3:
		_blade(s, Vector3.ZERO, Basis(Vector3.UP, TAU * i / 3.0), 0.40, 1.0)
	return Look.shape(&"reaper_blade", s).mesh(paint)

static func _rocket(s: RefCounted) -> void:
	var green := Color(0.40, 0.53, 0.27, 0.65)
	s.of("enamel")
	s.pipe(Vector3(0, 0.08, 0.46), Vector3(0, 0.08, -0.40), 0.113, 0.113, 28, green)
	s.pipe(Vector3(0, 0.08, -0.40), Vector3(0, 0.08, 0.471), 0.104, 0.104, 28, DARK.darkened(0.3), true)      # to the rim: a finger short of it one saw the field between the two
	for z: float in [0.47, 0.10, -0.36]:              # bands, and the rim at either end
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z - 0.055), 0.127, 0.127, 28, YELLOW if z > 0.4 else green.darkened(0.38))
		s.pipe(Vector3(0, 0.08, z), Vector3(0, 0.08, z + 0.001), 0.127, 0.104, 28, green.darkened(0.38))
	s.pipe(Vector3(0, 0.08, -0.12), Vector3(0, 0.08, -0.16), 0.1155, 0.1155, 28, CREAM)
	s.of("metal")
	for z: float in [0.443, 0.073, -0.387]:           # and bolts in the bands
		for i in 6:
			var a := TAU * i / 6.0 + 0.5
			s.lump(Vector3(cos(a) * 0.127, 0.08 + sin(a) * 0.127, z), Vector3(0.008, 0.008, 0.008), 6, 4, METAL)
	s.of("rubber")
	s.block(Vector3(0, -0.12, 0.22), Vector3(0.050, 0.25, 0.070), DARK, 0.012)
	s.block(Vector3(0, -0.09, -0.12), Vector3(0.046, 0.19, 0.060), DARK, 0.012)
	s.block(Vector3(0, 0.225, -0.06), Vector3(0.030, 0.060, 0.13), DARK, 0.008)
	s.bar(Vector3(0, 0.255, -0.115), Vector3(0, 0.285, -0.115), 0.007, 0.007, 6, YELLOW)
	s.of("plain")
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
