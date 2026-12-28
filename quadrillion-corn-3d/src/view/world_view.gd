extends Node3D
## The world as it is seen. It reads the rules and changes nothing in them. All of it is a picture of one tick: what moves (the hand's swing, a
## falling plant, a flying cob) is worked out from the tick at which it began, so a game that is read back shows what it showed.

const Shapes := preload("res://src/view/shapes.gd")
const CornView := preload("res://src/view/corn_view.gd")
const Goods := preload("res://src/view/goods.gd")
const Gear := preload("res://src/view/gear.gd")
const Bonuses := preload("res://src/view/bonuses.gd")
const Flights := preload("res://src/view/flights.gd")
const MOST_FALLING := 64                  # plants and cobs in the air at once, never more
const FALL_TICKS := 34
const MOST_BITS := 160                    # leaf and kernel in the air at once
const BIT_TICKS := 32
const DRAW_BACK := 14                     # ticks before a blow in which the hand goes back for it
const KICK := 0.007                       # radians the eye nods at a blow, twice that when the plant falls; the aim does not move
const AIMS := 16                          # cells along one side of the picture that tells the shader which plants the next blow strikes
const PULLED := 26                        # leaves in the air on their way into the vacuum
const PULL_TICKS := 22
const INDOORS := 2                        # the layer of what the lamp in the house shines on
const NEAR := 0.2                         # the hand is drawn this much smaller and nearer, so it is before the corn and never in it

var camera: Camera3D = null
var corn: Node3D = null                   # corn_view.gd
var _rules: RefCounted = null
var _hand: Node3D = null
var _open_hand: Node3D = null             # the hand with nothing in it
var _fist: Node3D = null                  # and closed round a grip
var _gear: MeshInstance3D = null          # the tool in the hand
var _gears: Dictionary = {}               # tool -> its shape
var _stands: Dictionary = {}              # tool -> what is seen of it in the house: {tool, shape, price, at}
var _stand_ring: MeshInstance3D = null
var _done: Mesh = null                    # what is on a stand whose tool is the player's
var _cobs: MultiMesh = null
var _stems: MultiMesh = null
var _bits: MultiMesh = null
var _earth: Image = null                  # the ground, a texel a cell
var _ground_of: ImageTexture = null
var _aims: ImageTexture = null            # which plants the next blow strikes, for the shader
var _next: Array = []                     # and the same as their numbers
var _straw: PackedInt32Array = []         # cells cut since the ground was last sent to the card
var _kick := 0.0
var _kettle: MultiMesh = null             # what jumps while it pops
var _lamps: Array[MeshInstance3D] = []
var _tray: MeshInstance3D = null
var _goods: Node3D = null                 # goods.gd
var _badged: Variant = null                # what was given for good when they were drawn last
var _badges: MultiMesh = null             # what each field gives, over its flag
var _flights: Node3D = null                 # flights.gd: what flies and what it is shot at
var _arrow: MeshInstance3D = null
var _rings: Dictionary = {}               # building -> its ring on the ground
var _seen := 0                            # the news already shown
var _was := Vector3.ZERO                  # where the eye was a tick ago
var _is := Vector3.ZERO

func build(rules: RefCounted) -> void:
	_rules = rules
	for c in get_children():
		c.queue_free()
	var paint := Shapes.paint()
	_sky()
	_ground()
	_fence(paint)
	_flags(paint)
	_house(paint)
	_machine(paint)
	_stall(paint)
	_shop(paint)
	corn = CornView.new()
	add_child(corn)
	corn.grow(rules.field)
	camera = Camera3D.new()
	camera.fov = 74.0
	camera.near = 0.05
	camera.far = 220.0
	add_child(camera)
	camera.make_current()
	_make_hand(paint)
	_make_falling(paint)
	_goods = Goods.new()
	add_child(_goods)
	_goods.build(rules, paint, _many, _tray)
	_flights = Flights.new()
	add_child(_flights)
	_flights.build(rules, paint, _many)
	_make_signs(paint)
	resync()

## Everything anew from the rules: after a save or a checkpoint was read.
func resync() -> void:
	_badged = null
	corn.all_changed()
	corn.near(_rules.place(), true)
	corn.refresh(true)
	_straw = []
	for id in _rules.field.cluster_of.size():
		if _rules.field.cluster_of[id] != 0 and _rules.field.hp[id] == 0:
			_straw.append(id)
	_show_straw(true)
	_seen = _rules.news_count
	_is = _rules.eye()
	_was = _is
	show_tick()

func _piece(mesh: Mesh, parent: Node = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

# ---- what stands still -------------------------------------------------------------------------------------------------------

func _sky() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("a9d6ee")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfe3f2")
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color("bcdcea")
	env.fog_density = 0.008
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff1d6")
	sun.light_energy = 1.15
	sun.rotation = Vector3(deg_to_rad(-52.0), deg_to_rad(-34.0), 0.0)
	add_child(sun)

## One plane with a texel a cell: earth where corn was planted, grass where it was not.
func _ground() -> void:
	var f: RefCounted = _rules.field
	var g: int = f.grid
	var earth := Color("8a6a43")
	var grass := Color("86ad58")
	var out := PackedByteArray()
	out.resize(g * g * 3)
	for id in g * g:
		var c := grass if f.cluster_of[id] == 0 else earth
		var much := 0.93 + 0.14 * (hash(id) & 255) / 255.0
		out[id * 3] = int(c.r * much * 255.0)
		out[id * 3 + 1] = int(c.g * much * 255.0)
		out[id * 3 + 2] = int(c.b * much * 255.0)
	var m := StandardMaterial3D.new()
	_earth = Image.create_from_data(g, g, false, Image.FORMAT_RGB8, out)
	_ground_of = ImageTexture.create_from_image(_earth)
	m.albedo_texture = _ground_of
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * g * f.cell
	plane.material = m
	_piece(plane)

## Where corn was cut lies straw: the way one has made is seen from afar. The card gets it a few times a second, not for every plant.
func _show_straw(now := false) -> void:
	if _straw.is_empty() or (not now and _rules.tick % 10 != 0):
		return
	var g: int = _rules.field.grid
	for id in _straw:
		_earth.set_pixel(id % g, id / g, Color("d9bd74").darkened(0.12 * (hash(id) & 255) / 255.0))
	_straw = []
	_ground_of.update(_earth)

## The world ends at a fence, and the fence is where one is stopped.
func _fence(paint: Material) -> void:
	const LONG := 3.2
	var half: float = _rules.field.grid * _rules.field.cell * 0.5
	var s := Shapes.new()
	var wood := Color("a9713f")
	s.box(Vector3(0, 0.6, 0), Vector3(0.14, 1.2, 0.14), wood.darkened(0.2))
	for y: float in [0.5, 0.95]:
		s.box(Vector3(LONG * 0.5, y, 0), Vector3(LONG, 0.12, 0.05), wood)
	var mesh := s.mesh(paint)
	var count := ceili(half * 2.0 / LONG)
	for side in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * side)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = count
		for i in count:
			many.set_instance_transform(i, Transform3D(turn, turn * Vector3(-half + i * LONG, 0, half + 0.1)))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

## A flag in the middle of every field, over the corn: the larger the field, the higher and larger. It is what one steers by.
func _flags(paint: Material) -> void:
	var s := Shapes.new()                             # all of them in one mesh
	for k in _rules.field.clusters.size():
		var c: Dictionary = _rules.field.clusters[k]
		var big := sqrt(int(c["size"]) / 3000.0)
		var at := Vector3(float(c["x"]), 0.0, float(c["z"]))
		s.bar(at, at + Vector3(0, 7.0 * big, 0), 0.09, 0.06, 6, Color("7c4f2a"))
		var cloth: Color = {3000: Color("fff3d8"), 5000: Color("36a394"), 7000: Color("7a64c8"), 10000: Color("ffb32e")}.get(int(c["size"]), Color.WHITE)
		for side: float in [-1.0, 1.0]:
			s.tri(at + Vector3(0.05, 7.0 * big, 0), at + Vector3(0.05, 5.2 * big, 0), at + Vector3(2.8 * big, 6.1 * big, 0), cloth, Vector3(0, 0, side))
	_piece(s.mesh(paint))
	var quad := QuadMesh.new()                        # over each flag, what the field gives; on gold when it was given
	var badge := ShaderMaterial.new()
	badge.shader = preload("res://src/view/badge.gdshader")
	var icons: Array[Image] = []
	for stat: String in Bonuses.ICONS:
		var image := (load("res://assets/icons/%s.svg" % Bonuses.ICONS[stat]) as Texture2D).get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.generate_mipmaps()
		icons.append(image)
	var layers := Texture2DArray.new()
	layers.create_from_images(icons)
	badge.set_shader_parameter("icons", layers)
	quad.material = badge
	_badges = MultiMesh.new()
	_badges.transform_format = MultiMesh.TRANSFORM_3D
	_badges.use_custom_data = true
	_badges.mesh = quad
	_badges.instance_count = _rules.field.clusters.size()
	var node := MultiMeshInstance3D.new()
	node.multimesh = _badges
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _show_badges() -> void:
	var newest := -1000                               # they change when a field is done, and stand still otherwise
	for id in _rules.cleared_at:
		newest = maxi(newest, int(_rules.cleared_at[id]))
	if _badged == _rules.lasting and _rules.tick - newest > 41:
		return
	_badged = _rules.lasting.duplicate()
	for k in _rules.field.clusters.size():
		var c: Dictionary = _rules.field.clusters[k]
		var big := sqrt(int(c["size"]) / 3000.0)
		var given: bool = _rules.cleared(k)
		var age: int = _rules.tick - int(_rules.cleared_at.get(c["id"], -1000))
		var wide := 2.6 * big * (1.25 if given else 1.0) * (1.0 + (0.8 * sin(PI * age / 40.0) if given and age < 40 else 0.0))
		_badges.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * wide), Vector3(float(c["x"]), 7.0 * big + 1.5 * big, float(c["z"]))))
		_badges.set_instance_custom_data(k, Color(maxi(0, Bonuses.ICONS.keys().find(_rules.buff(k)["stat"])), 1.0 if given else 0.0, 0.0, 0.0))

func _house(paint: Material) -> void:
	var s := Shapes.new()
	var wood := Color("a9713f")
	var beam := Color("7c4f2a")
	for w in _rules.data["walls"]:
		var a := Vector2(w["x0"], w["z0"])
		var b := Vector2(w["x1"], w["z1"])
		var along_x := b.x - a.x > b.y - a.y
		s.box(Vector3((a.x + b.x) / 2.0, 1.75, (a.y + b.y) / 2.0), Vector3((b.x - a.x) * (1.0 if along_x else 0.5), 3.5, (b.y - a.y) * (0.5 if along_x else 1.0)), beam)      # behind the joints of the planks
		for i in 6:                                   # planks
			s.box(Vector3((a.x + b.x) / 2.0, 0.3 + i * 0.6, (a.y + b.y) / 2.0), Vector3(b.x - a.x + (0.0 if along_x else 0.04 * (i % 2)), 0.57, b.y - a.y + (0.04 * (i % 2) if along_x else 0.0)), wood.darkened(0.05 * (i % 3)))
	s.box(Vector3(0.0, 0.03, 6.7), Vector3(11.6, 0.06, 8.4), Color("b98a58"))
	for x: float in [-6.0, -2.2, 2.2, 6.0]:
		s.box(Vector3(x, 1.85, 2.5), Vector3(0.36, 3.7, 0.42), beam)
	s.box(Vector3(0.0, 3.35, 2.5), Vector3(12.4, 0.5, 0.36), beam)
	var ridge := 6.4
	for side: float in [-1.0, 1.0]:                   # two slopes of the roof, and the triangles under them
		s.quad(Vector3(side * 7.0, 3.35, 1.4), Vector3(side * 7.0, 3.35, 11.8), Vector3(0.0, ridge, 11.8), Vector3(0.0, ridge, 1.4), Color("b5533c"), Vector3(side * 0.42, 0.9, 0.0).normalized())
		s.quad(Vector3(side * 7.0, 3.35, 1.4), Vector3(0.0, ridge, 1.4), Vector3(0.0, ridge, 11.8), Vector3(side * 7.0, 3.35, 11.8), Color("6d4326"), Vector3(-side * 0.42, -0.9, 0.0).normalized())
	s.tri(Vector3(-6.2, 3.6, 2.45), Vector3(0.0, 6.2, 2.45), Vector3(6.2, 3.6, 2.45), wood.lightened(0.08), Vector3(0, 0, -1))
	for side: float in [-1.0, 1.0]:                   # the back gable is seen from within too
		s.tri(Vector3(-6.2, 3.5, 10.85), Vector3(6.2, 3.5, 10.85), Vector3(0.0, 6.35, 10.85), wood, Vector3(0, 0, side))
	var m := s.mesh(paint)
	_piece(m).layers |= INDOORS

func _spot(id: String) -> Vector3:
	return Vector3(_rules.data[id]["x"], 0.0, _rules.data[id]["z"])

func _machine(paint: Material) -> void:
	var at := _spot("machine")
	var s := Shapes.new()
	var red := Color("d8412f")
	s.box(Vector3(0, 0.45, 0), Vector3(1.9, 0.9, 1.9), red)
	s.box(Vector3(0, 0.94, 0), Vector3(2.0, 0.08, 2.0), Color("f3dfae"))
	for x: float in [-0.88, 0.88]:
		for z: float in [-0.88, 0.88]:
			s.box(Vector3(x, 1.7, z), Vector3(0.12, 1.5, 0.12), Color("f3dfae"))
	s.box(Vector3(0, 2.52, 0), Vector3(2.1, 0.16, 2.1), red)
	s.bar(Vector3(0, 2.6, 0), Vector3(0, 3.1, 0), 0.95, 0.12, 4, Color("f3dfae"), red)
	for z: float in [-0.72, 0.72]:                    # the trough towards the middle of the hub: what waits is seen in it from the corn and from the house
		s.box(Vector3(1.24, 0.82, z), Vector3(0.52, 0.46, 0.06), Color("7c838b"))
	s.box(Vector3(1.49, 0.82, 0), Vector3(0.06, 0.46, 1.5), Color("8c9299"))
	s.box(Vector3(1.24, 0.62, 0), Vector3(0.52, 0.06, 1.44), Color("5e646b"))
	s.bar(Vector3(0, 1.75, 0), Vector3(0, 2.1, 0), 0.34, 0.42, 8, Color("8c9299"))
	_piece(s.mesh(paint)).position = at
	var pop := Shapes.new()
	popcorn_piece(pop, Vector3.ZERO, 0.11)
	_kettle = _many(pop.mesh(Shapes.bright()), 14)
	var heap := Shapes.new()
	for i in 40:
		var a := i * 2.4
		var r := 0.72 * sqrt(i / 40.0)
		popcorn_piece(heap, Vector3(cos(a) * r, 0.30 * (1.0 - r), sin(a) * r), 0.13)
	_tray = _piece(heap.mesh(Shapes.bright()))
	_tray.position = at + Vector3(0, 1.0, 0)
	_lamps = []
	for i in 3:                                       # one lights up for each third of the batch
		var lamp := Shapes.new()
		lamp.lump(Vector3.ZERO, Vector3(0.12, 0.12, 0.12), 8, 5, Color.WHITE)
		var node := _piece(lamp.mesh())
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.material_override = m
		node.position = at + Vector3(1.08, 2.52, -0.5 + i * 0.5)
		_lamps.append(node)

static func popcorn_piece(s: RefCounted, at: Vector3, size: float) -> void:
	for i in 4:
		var a := i * 2.1 + at.x * 7.0
		s.lump(at + Vector3(cos(a), 0.4 * sin(a * 1.7), sin(a)) * size * 0.45, Vector3.ONE * size * 0.55, 5, 3, [Color("fffaf0"), Color("fff0d2"), Color("f0dcb4"), Color("ffd77a")][i])

func _stall(paint: Material) -> void:
	var at := _spot("stall")
	var s := Shapes.new()
	s.box(Vector3(0, 0.5, 0), Vector3(2.7, 1.0, 1.5), Color("c98d4e"))
	s.box(Vector3(0, 1.04, 0), Vector3(2.9, 0.1, 1.8), Color("e8c287"))
	for x: float in [-1.3, 1.3]:
		s.box(Vector3(x, 1.7, 0.0), Vector3(0.12, 1.5, 0.12), Color("7c4f2a"))
	for i in 7:                                       # the striped roof
		var x := -1.65 + i * 0.47
		var c := Color("2f8f83") if i % 2 == 0 else Color("fff3d8")
		s.quad(Vector3(x, 2.35, -1.25), Vector3(x + 0.47, 2.35, -1.25), Vector3(x + 0.47, 2.85, 0.0), Vector3(x, 2.85, 0.0), c, Vector3(0, 0.93, -0.37))
		s.quad(Vector3(x, 2.85, 0.0), Vector3(x + 0.47, 2.85, 0.0), Vector3(x + 0.47, 2.35, 1.25), Vector3(x, 2.35, 1.25), c, Vector3(0, 0.93, 0.37))
		s.quad(Vector3(x, 2.1, -1.26), Vector3(x + 0.47, 2.1, -1.26), Vector3(x + 0.47, 2.36, -1.26), Vector3(x, 2.36, -1.26), c, Vector3(0, 0, -1))
		s.quad(Vector3(x, 2.1, 1.26), Vector3(x + 0.47, 2.1, 1.26), Vector3(x + 0.47, 2.36, 1.26), Vector3(x, 2.36, 1.26), c, Vector3(0, 0, 1))
	for i in 3:                                       # coins on the counter: this is where money is
		s.bar(Vector3(-0.8 + i * 0.22, 1.09, -0.45), Vector3(-0.8 + i * 0.22, 1.13 + 0.05 * i, -0.45), 0.1, 0.1, 10, Color("ffcf3f"))
	_piece(s.mesh(paint)).position = at

## A stand for each tool, before the back wall of the house: seen from the middle of the hub through the open front.
func _shop(paint: Material) -> void:
	_stands = {}
	var lamp := OmniLight3D.new()                     # the one lamp of the world: under the roof, on what is for sale
	lamp.position = Vector3(0, 3.3, 6.2)
	lamp.omni_range = 10.0
	lamp.omni_attenuation = 0.7
	lamp.light_color = Color("ffe2b0")
	lamp.light_energy = 1.7
	lamp.light_cull_mask = INDOORS                    # not on the grass outside, through the walls
	add_child(lamp)
	var bases := Shapes.new()
	var ring := Shapes.new()                          # one, before the stand that is looked at
	for i in 32:
		var a := Vector3(cos(TAU * i / 32.0), 0, sin(TAU * i / 32.0))
		var b := Vector3(cos(TAU * (i + 1) / 32.0), 0, sin(TAU * (i + 1) / 32.0))
		ring.quad(a * 0.74, b * 0.74, b * 0.84, a * 0.84, Color("ffd23f"), Vector3.UP)
	_stand_ring = _piece(ring.mesh(Shapes.bright()))
	var tick := Shapes.new()                          # it is yours
	tick.box(Vector3(-0.13, 0.0, 0), Vector3(0.10, 0.28, 0.06), Color("8ed66b"), Basis(Vector3.BACK, 0.75))
	tick.box(Vector3(0.10, 0.08, 0), Vector3(0.10, 0.50, 0.06), Color("8ed66b"), Basis(Vector3.BACK, -0.65))
	_done = tick.mesh(Shapes.bright())
	for t: Dictionary in _rules.data["tools"]:
		if not t.has("stand"):
			continue
		var at := Vector3(_rules.stand(t).x, 0.06, _rules.stand(t).y)
		bases.box(at + Vector3(0, 0.28, 0), Vector3(0.86, 0.56, 0.86), Color("7c4f2a"))
		bases.box(at + Vector3(0, 0.60, 0), Vector3(0.96, 0.08, 0.96), Color("e8c287"))
		var price := Label3D.new()
		price.text = preload("res://src/view/hud.gd").money(int(t["cents"]))
		price.font_size = 96
		price.outline_size = 26
		price.pixel_size = 0.0042
		price.outline_modulate = Color(0.12, 0.09, 0.05)
		price.rotation.y = PI
		price.position = at + Vector3(0, 0.30, -0.45)
		add_child(price)
		var shape: Mesh = Gear.mesh(t["id"], paint)
		_stands[t["id"]] = {"tool": _piece(shape), "shape": shape, "price": price, "at": at}
		_stands[t["id"]]["tool"].layers |= INDOORS
	_piece(bases.mesh(paint)).layers |= INDOORS

## What can be paid is bright, what is looked at turns to the player and grows, what is owned is gone from its stand.
func _show_shop() -> void:
	var near: bool = _rules.place().y > -4.0
	var before: String = _rules.offered()
	_stand_ring.visible = before != "" and not _rules.owns(before)
	if before != "":
		_stand_ring.position = _stands[before]["at"] + Vector3(0, 0.02, 0)
	for id: String in _stands:
		var p: Dictionary = _stands[id]
		var mine: bool = _rules.owns(id)
		var can: bool = not mine and _rules.cents >= int(_rules.tool(id)["cents"])
		var it: MeshInstance3D = p["tool"]
		it.position = p["at"] + Vector3(0, 0.98 if mine else 1.30, 0)
		it.mesh = _done if mine else p["shape"]
		(p["price"] as Label3D).visible = not mine and near and before != id      # from close by it is under the aim (hud.gd)
		(p["price"] as Label3D).modulate = Color("ffd23f") if can else Color(0.80, 0.80, 0.76)
		var big := 1.0 + (0.18 if before == id else 0.0) + (0.04 * sin(_rules.tick * 0.09) if can else 0.0)
		it.basis = Basis(Vector3.UP, PI) if mine else (Basis(Vector3.UP, _rules.tick / 60.0 * (1.1 if can else 0.35) + 0.9) * Basis(Vector3.RIGHT, float(Gear.ON_STAND[id][1]))).scaled(Vector3.ONE * big * float(Gear.ON_STAND[id][0]))

# ---- what moves --------------------------------------------------------------------------------------------------------------

func _make_hand(paint: Material) -> void:
	_hand = Node3D.new()
	_hand.scale = Vector3.ONE * NEAR
	camera.add_child(_hand)
	var s := Shapes.new()
	var skin := Color("eab68b")
	s.bar(Vector3(0.05, -0.12, 0.62), Vector3(0.0, 0.0, 0.10), 0.095, 0.07, 8, Color("3e74b8"))
	s.bar(Vector3(0.0, 0.0, 0.12), Vector3(0.0, 0.01, 0.0), 0.058, 0.06, 8, skin)
	s.lump(Vector3(0.0, 0.01, -0.07), Vector3(0.075, 0.04, 0.10), 8, 5, skin)
	for i in 4:
		var x := -0.055 + i * 0.037
		s.bar(Vector3(x, 0.012, -0.14), Vector3(x * 1.1, 0.002, -0.215 - 0.012 * (1.5 - absf(i - 1.5))), 0.019, 0.015, 6, skin)
	s.bar(Vector3(-0.065, 0.0, -0.04), Vector3(-0.12, 0.02, -0.12), 0.022, 0.017, 6, skin)
	_open_hand = _piece(s.mesh(paint), _hand)
	var f := Shapes.new()
	f.bar(Vector3(0.12, -0.36, 1.45), Vector3(0.0, -0.03, 0.10), 0.13, 0.07, 8, Color("3e74b8"))      # long: at the end of a sweep its end is not seen
	f.bar(Vector3(0.0, -0.03, 0.12), Vector3(0.0, -0.02, 0.03), 0.058, 0.06, 8, skin)
	f.lump(Vector3(0.0, -0.02, -0.02), Vector3(0.07, 0.065, 0.075), 8, 6, skin)
	for i in 4:                                       # the fingers round the grip
		f.lump(Vector3(-0.045, 0.015 - i * 0.026, -0.075 + i * 0.004), Vector3(0.042, 0.017, 0.026), 6, 4, skin.darkened(0.06))
	_fist = _piece(f.mesh(paint), _hand)
	_gears = {}
	for id: String in _stands:
		_gears[id] = _stands[id]["shape"]
	_gear = _piece(null, _hand)
	for part: MeshInstance3D in [_open_hand, _fist, _gear]:
		part.layers |= INDOORS

func _make_falling(paint: Material) -> void:
	var cob := Shapes.new()
	cob.lump(Vector3.ZERO, Vector3(0.06, 0.17, 0.06), 8, 6, Color("ffcf3f"))
	cob.leaf(Vector3(0.0, -0.14, 0.0), Vector3(1, 0, 0), 0.10, 0.05, 0.16, 0.0, 2, Color("5f9a3a"), Color("9ccb57"))
	cob.leaf(Vector3(0.0, -0.14, 0.0), Vector3(-1, 0, 0), 0.10, 0.05, 0.16, 0.0, 2, Color("5f9a3a"), Color("9ccb57"))
	_cobs = _many(cob.mesh(paint))
	_stems = _many(CornView.corn_mesh(paint))
	var bit := Shapes.new()
	bit.quad(Vector3(-0.035, 0, -0.07), Vector3(0.035, 0, -0.05), Vector3(0.03, 0.012, 0.07), Vector3(-0.03, 0.012, 0.05), Color.WHITE, Vector3.UP)
	bit.quad(Vector3(-0.035, 0, -0.07), Vector3(0.035, 0, -0.05), Vector3(0.03, 0.012, 0.07), Vector3(-0.03, 0.012, 0.05), Color.WHITE, Vector3.DOWN)
	_bits = _many(bit.mesh(paint), MOST_BITS + PULLED, true)

func _many(mesh: Mesh, most := MOST_FALLING, coloured := false) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = coloured
	m.mesh = mesh
	m.instance_count = most
	m.visible_instance_count = 0
	m.custom_aabb = AABB(Vector3(-400, -10, -400), Vector3(800, 40, 800))
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return m

func _make_signs(_paint: Material) -> void:
	var s := Shapes.new()
	s.bar(Vector3(0, 0.45, 0), Vector3(0, 0.0, 0), 0.32, 0.0, 4, Color("ffd23f"))
	s.box(Vector3(0, 0.72, 0), Vector3(0.2, 0.5, 0.2), Color("ffd23f"))
	var bright := Shapes.bright()
	_arrow = _piece(s.mesh(bright))
	for id: String in ["machine", "stall"]:
		var ring := Shapes.new()
		var r := float(_rules.data[id]["zone_m"])
		for i in 48:
			var a := Vector3(cos(TAU * i / 48.0), 0, sin(TAU * i / 48.0))
			var b := Vector3(cos(TAU * (i + 1) / 48.0), 0, sin(TAU * (i + 1) / 48.0))
			ring.quad(a * (r - 0.12), b * (r - 0.12), b * r, a * r, Color("fff3c4"), Vector3.UP)
		_rings[id] = _piece(ring.mesh(bright))
		_rings[id].position = _spot(id) + Vector3(0, 0.03, 0)

## Which building has something to do for the player now, or "".
func wanted() -> String:
	if _rules.popcorn > 0:
		return "stall"
	if _rules.tray > 0 or _rules.corn >= _rules.value("machine.corn"):
		return "machine"
	return "house" if _rules.tempts() else ""

## The picture of the tick that has just been.
func show_tick() -> void:
	for n in _rules.news:
		if int(n["seq"]) > _seen and String(n["kind"]) == "harvested":
			corn.fell(int(n["plant"]))
			_straw.append(int(n["plant"]))
	_seen = _rules.news_count
	corn.near(_rules.place())
	corn.refresh()
	_was = _is
	_is = _rules.eye()
	_show_blows()
	_show_falling()
	_show_bits()
	_show_straw()
	_show_hub()
	_show_badges()
	_flights.show_tick()
	_show_hand()

func _show_blows() -> void:
	var gust := PackedVector4Array()
	var to := PackedVector4Array()
	var done := -1
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age > 60 or gust.size() == 4:
			break
		if String(n["kind"]) in ["hit", "harvested"] and int(n["tick"]) != done:      # one gust for all that one blow struck
			done = int(n["tick"])
			var at: Vector2 = _rules.field.centre(int(n["first"]))
			var way := Vector2(-sin(float(n["yaw"])), -cos(float(n["yaw"])))
			match String(n["by"]):
				"rake":                               # sideways, the way the rake goes
					at += way * 0.8
					gust.append(Vector4(at.x, at.y, age / 60.0, 2.6))
					to.append(Vector4(way.y, -way.x, 1.2, 0.0))
				"vacuum":                             # and towards the mouth
					at += way * 1.8
					gust.append(Vector4(at.x, at.y, age / 60.0, 4.4))
					to.append(Vector4(-way.x, -way.y, 1.1, 0.0))
				"rocket":
					at += way * 2.4
					gust.append(Vector4(at.x, at.y, age / 60.0, 8.0))
					to.append(Vector4(way.x, way.y, 1.7, 0.0))
				_:
					way = (at - _rules.place()).normalized()
					gust.append(Vector4(at.x, at.y, age / 60.0, 1.3))
					to.append(Vector4(way.x, way.y, 0.9, 0.0))
	while gust.size() < 4:
		gust.append(Vector4(0, 0, 99, 1))
		to.append(Vector4.ZERO)
	var m: ShaderMaterial = corn.material
	m.set_shader_parameter("now", _rules.tick / 60.0)
	(corn.far as ShaderMaterial).set_shader_parameter("now", _rules.tick / 60.0)
	m.set_shader_parameter("body", _rules.place())
	m.set_shader_parameter("gust", gust)
	m.set_shader_parameter("gust_to", to)
	_show_aims(m)

## The plants that the next blow strikes are lit: exactly those, by the rules' own list, so the shape of a tool is seen before it is used.
func _show_aims(m: ShaderMaterial) -> void:
	var next: Array = _rules.targets()
	if next == _next and _aims != null:
		return
	_next = next
	var g: int = _rules.field.grid
	var corner := Vector2i(next[0] % g, next[0] / g) - Vector2i.ONE * (AIMS / 2) if not next.is_empty() else Vector2i(-99999, -99999)
	var dots := PackedByteArray()
	dots.resize(AIMS * AIMS)
	for id: int in next:
		var on := Vector2i(id % g, id / g) - corner
		if on.x >= 0 and on.y >= 0 and on.x < AIMS and on.y < AIMS:
			dots[on.y * AIMS + on.x] = 255
	var image := Image.create_from_data(AIMS, AIMS, false, Image.FORMAT_R8, dots)
	if _aims == null:
		_aims = ImageTexture.create_from_image(image)
	else:
		_aims.update(image)
	m.set_shader_parameter("aims", _aims)
	m.set_shader_parameter("aims_at", corner - Vector2i.ONE * (g / 2))

func _show_falling() -> void:
	var count := 0
	var f: Vector2 = _rules.ahead()
	var mouth := _mouth()
	var bag: Vector3 = _rules.eye() + Vector3(f.x * 0.42 - f.y * 0.16, -0.62, f.y * 0.42 + f.x * 0.16)      # below the hand: no cob flies through the eye
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age >= FALL_TICKS or count == MOST_FALLING:
			break
		if String(n["kind"]) != "harvested":
			continue
		var t := float(age) / FALL_TICKS
		var stood := CornView.stand(_rules.field, int(n["plant"]))
		var way: Vector3 = stood.origin - Vector3(_rules.pos.x, 0, _rules.pos.z)
		way.y = 0.0
		way = way.normalized() if way.length() > 0.01 else Vector3.FORWARD
		var over := Basis(way.cross(Vector3.UP).normalized(), -1.5 * minf(1.0, t * 1.6) * minf(1.0, t * 1.6))
		_stems.set_instance_transform(count, Transform3D((over * stood.basis).scaled(Vector3.ONE * (1.0 - smoothstep(0.7, 1.0, t))), stood.origin))
		var from := stood.origin + Vector3(0, 1.25, 0)
		var pulled := String(n["by"]) == "vacuum"
		var place := from.lerp(mouth if pulled else bag, t * t if pulled else smoothstep(0.25, 1.0, t)) + Vector3(0, (0.12 if pulled else (2.6 if String(n["by"]) == "rocket" else 0.42)) * sin(PI * minf(1.0, t * 1.15)), 0)
		_cobs.set_instance_transform(count, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), t * 9.0).scaled(Vector3.ONE * lerpf(1.15, 0.30, smoothstep(0.2, 0.9, t)) * clampf((place.distance_to(_rules.eye()) - 0.15) / 0.95, 0.12, 1.0)), place))
		count += 1
	_stems.visible_instance_count = count
	_cobs.visible_instance_count = count

## Leaf flies at every blow, and kernels when the plant falls. Where each bit is follows from the plant, its own number and its age.
func _show_bits() -> void:
	var count := 0
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age >= BIT_TICKS or count >= MOST_BITS:
			break
		var falls := String(n["kind"]) == "harvested"
		if not falls and String(n["kind"]) != "hit":
			continue
		var t := age / 60.0
		var at: Vector2 = _rules.field.centre(int(n["plant"]))
		var way: Vector2 = (at - _rules.place()).normalized()
		for b in mini(clampi(MOST_BITS / 2 / int(n["of"]), 2, 18 if falls else 7), MOST_BITS - count):      # many struck at once share them
			var h := hash(int(n["plant"]) * 97 + b * 13 + int(n["tick"]))
			var x := (h & 255) / 255.0 - 0.5
			var y := ((h >> 8) & 255) / 255.0
			var z := ((h >> 16) & 255) / 255.0 - 0.5
			var go := Vector3(way.x * 1.1 + x * 1.9, 0.8 + 1.7 * y, way.y * 1.1 + z * 1.9)      # away from the player more than to them
			if String(n["by"]) == "rake":             # along with the sweep
				go += Vector3(cos(float(n["yaw"])), 0.0, -sin(float(n["yaw"]))) * -2.2
			var here := Vector3(at.x + x * 0.2, 1.05 + 0.45 * y, at.y + z * 0.2) + go * t + Vector3(0, -4.2 * t * t, 0)
			here.y = maxf(here.y, 0.03)
			var small := (1.0 - smoothstep(0.6, 1.0, float(age) / BIT_TICKS)) * clampf((here.distance_to(_is) - 0.45) / 1.3, 0.0, 1.0)      # none fills the eye
			_bits.set_instance_transform(count, Transform3D(Basis(Vector3(x, 0.4, z).normalized(), t * (9.0 + 14.0 * y) + b).scaled(Vector3.ONE * small * (0.45 + 0.5 * y)), here))
			_bits.set_instance_color(count, Color("ffcf3f") if falls and b % 3 == 0 else Color("6fae3d").lightened(0.25 * y))
			count += 1
	_bits.visible_instance_count = _show_pull(count)

## While the vacuum runs, leaves leave the plants it will strike next and fly into its mouth, turning as they go: which way it pulls, from where, and
## how wide. Each leaf's place follows from the tick and its own number; there are never more than PULLED.
func _show_pull(count: int) -> int:
	if _rules.held != "vacuum" or not _rules.holding or _next.is_empty():
		return count
	var mouth := _mouth()
	for s in mini(PULLED, MOST_BITS + PULLED - count):
		var at: int = _rules.tick + s * PULL_TICKS / PULLED
		var h := hash(at / PULL_TICKS * 131 + s * 17)
		var t := float(at % PULL_TICKS) / PULL_TICKS
		var id: int = _next[h % _next.size()]
		var from: Vector2 = _rules.field.centre(id)
		var way := Vector3(from.x, 0.7 + 1.1 * ((h >> 8) & 255) / 255.0, from.y)
		var round := Basis((mouth - way).normalized(), t * 7.0 + s) * Vector3(0.0, 0.30 * (1.0 - t), 0.0)
		var big := smoothstep(0.0, 0.25, t) * (1.0 - 0.75 * t) * 0.9
		_bits.set_instance_transform(count, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), t * 11.0 + s).scaled(Vector3.ONE * big), way.lerp(mouth, t * t) + round))
		_bits.set_instance_color(count, Color("8fc653") if s % 4 != 0 else Color("e8d48a"))
		count += 1
	return count

## Where the mouth of the vacuum is in the world, a little before the eye.
func _mouth() -> Vector3:
	return _rules.eye() + Basis.from_euler(Vector3(_rules.pitch, _rules.yaw, 0.0)) * Vector3(0.16, -0.22, -0.95)

func _show_hub() -> void:
	var pops: bool = _rules.popping_until != 0
	var left := float(_rules.popping_until - _rules.tick) / float(_rules.value("machine.ticks")) if pops else 0.0
	var jumps := 0
	if pops:
		for i in 14:
			var t := fposmod(_rules.tick / 60.0 * (1.6 + 0.13 * i) + i * 0.37, 1.0)
			var a := i * 2.4
			if float(i) / 14.0 >= (1.0 - left) * 1.4:
				break
			_kettle.set_instance_transform(i, Transform3D(Basis(), _spot("machine") + Vector3(0, 1.25, 0) + Vector3(cos(a) * (0.15 + 0.5 * t), 0.75 * 4.0 * t * (1.0 - t), sin(a) * (0.15 + 0.5 * t))))
			jumps += 1
	_kettle.visible_instance_count = jumps
	for i in 3:
		var on: bool = pops and (1.0 - left) * 3.0 >= i or _rules.tray > 0
		(_lamps[i].material_override as StandardMaterial3D).albedo_color = Color("ffe066") if on else Color("6b4a3a")
	_goods.show_tick()
	_show_shop()
	var to := wanted()
	_arrow.visible = to != ""
	if to != "":
		_arrow.position = _spot(to) + Vector3(0, (4.1 if to == "house" else 3.5) + 0.18 * sin(_rules.tick / 60.0 * 5.0), 0)
		_arrow.rotation.y = _rules.tick / 60.0 * 1.5
	for id in _rings:
		_rings[id].visible = id == to

## The hand goes back a moment before the next blow, is at the plant in the tick of the blow, and comes home. It goes to where that plant is, also
## when it stands beside the middle of the picture.
func _show_hand() -> void:
	_open_hand.visible = _rules.held == "hand"
	_fist.visible = not _open_hand.visible
	_gear.visible = _gears.has(_rules.held)
	if _gear.visible:
		_gear.mesh = _gears[_rules.held]
		_gear.scale = Vector3.ONE * float(Gear.IN_HAND[_rules.held][0])
		_gear.position = Gear.IN_HAND[_rules.held][1]
	var since: int = _rules.tick - _rules.struck_at
	var till: int = _rules.ready_at - _rules.tick
	var out := 1.0 - smoothstep(0.0, 16.0, since) if since >= 0 and since < 16 else 0.0
	var back := 0.0
	if _rules.holding and since > 16 and till >= 0 and till < DRAW_BACK and not _next.is_empty():
		back = smoothstep(0.0, 1.0, 1.0 - till / float(DRAW_BACK))
	var bob := Vector3(sin(_rules.walked * 2.6) * 0.012, -absf(cos(_rules.walked * 2.6)) * 0.016, 0.0)
	var rest := Vector3(0.24, -0.23, -0.52) + bob
	var to := Vector3(0.06, -0.10, -0.80)
	var hit := _last_blow()
	if hit >= 0 and out > 0.0:
		var at: Vector2 = _rules.field.centre(hit)
		var seen: Vector3 = Basis.from_euler(Vector3(_rules.pitch, _rules.yaw, 0.0)).inverse() * (Vector3(at.x, clampf(_rules.eye().y + tan(_rules.pitch) * at.distance_to(_rules.place()), 0.8, 1.7), at.y) - _rules.eye())
		if seen.z < -0.1:
			to = (seen.normalized() * 0.80).clamp(Vector3(-0.42, -0.34, -0.80), Vector3(0.42, 0.24, -0.55)) + Vector3(0.03, -0.05, 0.0)
	var drawn := 1.0                                  # a tool that was just taken comes up from below
	for i in range(_rules.news.size() - 1, maxi(-1, _rules.news.size() - 12), -1):
		if String(_rules.news[i]["kind"]) == "held":
			drawn = smoothstep(0.0, float(_rules.data["house"]["draw_ticks"]) + 4.0, _rules.tick - int(_rules.news[i]["tick"]))
			break
	_hand.position = (rest.lerp(to, out) + back * Vector3(0.05, 0.03, 0.13) + Vector3(0.04, -0.42, 0.05) * (1.0 - drawn)) * NEAR
	_hand.rotation = Vector3(0.10 + 0.25 * out + 0.30 * back, 0.18 + 0.45 * out - 0.25 * back, -0.15 - 0.9 * out + 0.15 * back)
	if _rules.held == "rake" and since >= 0 and since < 26:      # from right to left through all that it strikes, low, and back over it
		var t := since / 26.0
		var go := smoothstep(0.0, 0.42, t)
		var home := smoothstep(0.55, 1.0, t)
		var side := lerpf(0.52, -0.42, go)
		_hand.position = Vector3(side, -0.20 - 0.05 * sin(PI * go), -0.72).lerp(rest, home) * NEAR
		_hand.rotation = Vector3(-0.10, lerpf(-0.75, 0.85, go), lerpf(-0.35, 0.30, go)).lerp(Vector3(0.10, 0.18, -0.15), home)
	elif _rules.held == "vacuum":                              # it does not strike: it shakes while it pulls, and jumps a little at each gulp
		var runs: bool = _rules.holding and not _next.is_empty()
		var shake := Vector3(sin(_rules.tick * 2.1), cos(_rules.tick * 2.7), 0.0) * (0.006 if runs else 0.0)
		_hand.position = (rest + Vector3(-0.05, 0.01, 0.05 * out) + shake + Vector3(0.04, -0.42, 0.05) * (1.0 - drawn)) * NEAR
		_hand.rotation = Vector3(0.06 + 0.10 * out, 0.10, -0.06)
	elif _rules.held in ["gun", "rocket"]:                      # a jolt back and up, and the gun goes down while it is loaded
		var jolt := 0.0 if since < 0 else exp(-since / (3.0 if _rules.held == "gun" else 9.0)) * (0.5 if _rules.held == "gun" else 1.0)
		var fills := sin(PI * clampf(till / float(_rules.value("gun.load_ticks")), 0.0, 1.0)) if _rules.held == "gun" and since > till and _last("armed") < 60 else 0.0
		_hand.position = (rest + Vector3(-0.03, 0.03 * jolt - 0.16 * fills, 0.16 * jolt) + Vector3(0.04, -0.42, 0.05) * (1.0 - drawn)) * NEAR
		_hand.rotation = Vector3(0.05 + 0.30 * jolt - 0.55 * fills, 0.10, -0.04 + 0.25 * fills)
	var fell: bool = hit >= 0 and _rules.field.hp[hit] == 0
	_kick = KICK * (2.0 if fell else 1.0) * sin(PI * minf(1.0, since / 9.0)) if since >= 0 and since < 9 else 0.0

## Ticks since the last news of a kind, as far as the news of the last second go.
func _last(kind: String) -> int:
	for i in range(_rules.news.size() - 1, -1, -1):
		var age: int = _rules.tick - int(_rules.news[i]["tick"])
		if age > 60:
			break
		if String(_rules.news[i]["kind"]) == kind:
			return age
	return 1000

## The plant that the last blow was aimed at, while the news still has it.
func _last_blow() -> int:
	for i in range(_rules.news.size() - 1, maxi(-1, _rules.news.size() - 9), -1):
		if String(_rules.news[i]["kind"]) in ["hit", "harvested"]:
			return int(_rules.news[i]["first"])
	return -1

## The eye between two ticks. `part` is how far the next one is, `turn` what the player has turned since the last one.
func look(part: float, turn: Vector2) -> void:
	camera.position = _was.lerp(_is, part)
	var shaken: float = _flights.shake                  # the picture only: where one aims stays where it was
	camera.rotation = Vector3(clampf(_rules.pitch + turn.y - _kick + shaken * sin(_rules.tick * 1.9), -1.5, 1.5), _rules.yaw + turn.x, shaken * 0.8 * sin(_rules.tick * 2.3))
	var shape := get_viewport().get_visible_rect().size      # upright, the width is what one needs to see
	camera.keep_aspect = Camera3D.KEEP_WIDTH if shape.y > shape.x else Camera3D.KEEP_HEIGHT
	camera.fov = 64.0 if shape.y > shape.x else 74.0
