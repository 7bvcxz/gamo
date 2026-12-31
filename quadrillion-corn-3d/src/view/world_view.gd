extends Node3D
## The world as it is seen. It reads the rules and changes nothing in them. All of it is a picture of one tick: what moves (the hand's swing, a
## falling plant, a flying cob) is worked out from the tick at which it began, so a game that is read back shows what it showed.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const Heaven := preload("res://src/view/sky.gd")
const CornView := preload("res://src/view/corn_view.gd")
const Goods := preload("res://src/view/goods.gd")
const Gear := preload("res://src/view/gear.gd")
const Bonuses := preload("res://src/view/bonuses.gd")
const Words := preload("res://src/words.gd")
const Flights := preload("res://src/view/flights.gd")
const Fences := preload("res://src/view/fences.gd")
const Pen := preload("res://src/view/pen.gd")
const Landmarks := preload("res://src/view/landmarks.gd")
const Water := preload("res://src/view/water.gd")
const MOST_FALLING := 128                 # plants and cobs in the air at once, never more
const FALL_TICKS := 34
const LATE := 9.0                          # ticks at most that a plant falls after the blow: a burst and a rake reach one after the other (#272)
const MOST_BITS := 160                    # leaf and kernel in the air at once
const BIT_TICKS := 32
const DRAW_BACK := 14                     # ticks before a blow in which the hand goes back for it
const KICK := 0.007                       # radians the eye nods at a blow, twice that when the plant falls; the aim does not move
const MISTS := 40                        # soft clouds in the air
const ROLL := PI * 0.5                    # the rolled eye: the top of the picture at the right edge of an upright glass (a phone turned to the left)
const WARM := 4                          # frames in which what is not seen yet is drawn all the same
const TUFTS := 760                      # of grass in the yard
const FLOWERS := 110
const GRASS_TO := 48.0                   # metres from the middle of the yard at which nobody can tell it any more
const STUBS := 256                        # cut stalks that are drawn, round the player
const STUB_CELLS := 9
const AIMS := 16                          # cells along one side of the picture that tells the shader which plants the next blow strikes
const PULLED := 26                        # leaves in the air on their way into the vacuum
const PULL_TICKS := 22
const REGION_GRASS := [Color("86ab50"), Color("8aad4e"), Color("74ad52"), Color("97a257"), Color("9db458")]      # outside the world, Homestead (warm), the Hills (lush), the Ridge (dry), the Coast (sunny)
const ROCK := Color("8f8b80")
const SAND := Color("dcc793")
const BED := Color("9aa58a")
const GROUND_CHUNK := 36                  # squares of the ground's lattice along one side of a piece of ground that is drawn, or not, as a whole
const GRASS := Color("86ab50")
const EARTH := Color("7d5b3a")
const STRAW := Color("e6cb80")
const INDOORS := 2                        # the layer of what the lamp in the house shines on
const NEAR := 0.2                         # the hand is drawn this much smaller and nearer, so it is before the corn and never in it
const YARD_EDGE := 0.03                    # the part of the yard's picture, on each side, in which it goes over into the fields (ground.gdshader)

var camera: Camera3D = null
var lens: Camera3D = null                 # the same eye rolled a quarter, for a glass that is held upright and shows the game on its side (turn())
var sideways := false                     # the picture is drawn on its side: main.gd says so
var to_glass := Transform2D.IDENTITY      # from a place of the screen to the same place of the glass the player sees (main.gd: the inverse of its layer's)
var corn: Node3D = null                   # corn_view.gd
var _rules: RefCounted = null
var _hand: Node3D = null
var _glove: MeshInstance3D = null         # the player's hand: one of these two
var _hands: Dictionary = {}               # pose -> its mesh (gear.gd `hand`)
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
var _lamps: MultiMesh = null
var _maker: MeshInstance3D = null         # the popcorn maker: it shakes while it pops
var _tray: MeshInstance3D = null
var _goods: Node3D = null                 # goods.gd
var _badged: Variant = null                # what was given for good when they were drawn last
var _badges: MultiMesh = null             # what each field gives, over its flag
var _flights: Node3D = null                 # flights.gd: what flies and what it is shot at
var _arrow: MeshInstance3D = null
var _day: Array[Node] = []                # the sky and the sun
var _upright := false                     # the glass is higher than wide
var _mist: MultiMesh = null
var _all_many: Array[MultiMesh] = []      # every mesh that is drawn many times
var _warm := 0                            # frames of the warming up that are left
var _copies: Array[Node3D] = []
var _grass: ShaderMaterial = null
var _stubble: MultiMesh = null
var _stood := Vector2i(-1, -1)            # the cell for which the stubble was laid
var _stubbed := -1                        # and how much had been cut then
var _rings: Dictionary = {}               # building -> its ring on the ground
var landmarks: Node3D = null              # landmarks.gd: the trees and large rocks of the world of regions (#262)
var water: MeshInstance3D = null          # water.gd: the sea and the creek
var fences: Node3D = null                 # fences.gd: the fences and gates of the world of regions (#259); null in the world of two rings
var pen: Node3D = null                    # pen.gd: the enclosure a new farm begins in (#265); null where there is none
var _key_sign: Sprite3D = null            # a key over the gate that the key in the pocket opens (the world of regions, #258)
var decks := 0                            # triangles of the bridges' decks: for a test
var ground_pieces := 0                    # of the ground of the world of regions: how many are drawn, and of how many triangles: for a test and the profile
var ground_triangles := 0
var badges_shown: Array = []              # which picture is over each flag, and whether on gold, as it was last sent to the card: for a test
var flags_mark := 0                       # one number for every corner and colour of the flags, for the same test
var flags_mesh: Mesh = null               # the flags of all fields (and the stall): for a test that asks whether anything of a gift is in them
var _found_at: Dictionary = {}            # field -> the tick its gift became known, while the news has it: for the badge's nod
var _seen := 0                            # the news already shown
var _was := Vector3.ZERO                  # where the eye was a tick ago
var _is := Vector3.ZERO

func build(rules: RefCounted) -> void:
	_rules = rules
	for c in get_children():
		if not c in _day:
			c.queue_free()
	_all_many = []
	_copies = []
	_warm = WARM
	var paint := Shapes.paint()
	var outside := Shapes.paint(true)     # cheaper: the machine and the stall fill much of the first picture
	outside.render_priority = -10
	paint.render_priority = -10           # what hides other things is drawn before them, and what others hide after: buildings, corn, the ground, the sky
	if _day.is_empty():
		_sky()                             # once: it knows nothing of the rules
	_ground()
	_fence(outside)
	_flags(outside)
	_house(paint)
	_machine(outside)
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
	lens = Camera3D.new()
	lens.near = camera.near
	lens.far = camera.far
	lens.rotation.z = ROLL
	camera.add_child(lens)
	if sideways:
		lens.make_current()
	_make_hand(paint)
	_make_falling(paint)
	_goods = Goods.new()
	add_child(_goods)
	_goods.build(rules, paint, _many, _tray)
	_make_mist()
	_flights = Flights.new()
	add_child(_flights)
	_flights.build(rules, paint, _many)
	_make_signs(paint)
	_make_grass()
	resync()

## Everything anew from the rules: after a save or a checkpoint was read.
func resync() -> void:
	_badged = null
	_found_at = {}
	_stubbed = -1
	corn.all_changed()
	corn.near(_rules.place(), true)
	corn.refresh(true, _rules.tick)
	_straw = []
	for id in _rules.field.cluster_of.size():
		if _rules.field.cluster_of[id] != 0 and _rules.field.hp[id] == 0:
			_straw.append(id)
	_show_straw(true)
	_seen = _rules.news_count
	_is = _rules.eye()
	_was = _is
	if fences != null:
		fences.resync()
	if pen != null:
		pen.resync()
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
	env.background_color = Heaven.MEADOW
	var day := ShaderMaterial.new()
	day.shader = preload("res://src/view/sky.gdshader")
	day.set_shader_parameter("clouds", preload("res://assets/ground/clouds.png"))
	day.render_priority = Material.RENDER_PRIORITY_MAX            # last of what is solid: only where nothing stands before it
	var shell := _piece(Heaven.mesh(Farm.to_sun(), day))
	shell.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
	shell.layers |= INDOORS
	_day.append(shell)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfe3f2")
	env.ambient_light_energy = 0.60
	env.fog_enabled = true
	env.fog_light_color = Color("cfe4e6")
	env.fog_density = 0.0062
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	_day.append(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffefcf")
	sun.light_energy = 1.18
	sun.rotation_degrees = Farm.SUN
	add_child(sun)
	_day.append(sun)

## One plane with a texel a cell: what lies there, and in the alpha what kind it is (ground.gdshader).
func _ground() -> void:
	var f: RefCounted = _rules.field
	var g: int = f.grid
	var out := PackedByteArray()
	out.resize(g * g * 4)
	var plan: RefCounted = _rules.plan
	for id in g * g:
		var grass: bool = f.cluster_of[id] == 0
		var c := GRASS if grass else EARTH
		var bare := false
		if plan != null and grass:                        # each region has its own green (#262), and what the plan keeps for something else its own colour: rock, sand, the floor of water
			c = REGION_GRASS[clampi(plan.region_at(id) + 1, 0, 4)]
			match int(plan.ground[id]):
				plan.ROCK:
					c = ROCK
					bare = true
				plan.SAND:
					c = SAND
					bare = true
				plan.WATER:
					c = BED
					bare = true
			if not bare and f.base(id) < -0.02:               # ground that goes down to water is sand before it is wet
				c = c.lerp(SAND, clampf(-f.base(id) / 0.35, 0.0, 1.0))
				bare = f.base(id) < -0.2
		var much := 0.94 + 0.12 * (hash(id) & 255) / 255.0
		out[id * 4] = int(c.r * much * 255.0)
		out[id * 4 + 1] = int(c.g * much * 255.0)
		out[id * 4 + 2] = int(c.b * much * 255.0)
		out[id * 4 + 3] = (64 if bare else 0) if grass else 128      # (a quarter: neither blades nor furrows: bare ground)
	_earth = Image.create_from_data(g, g, false, Image.FORMAT_RGBA8, out)
	_ground_of = ImageTexture.create_from_image(_earth)
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/view/ground.gdshader")
	m.set_shader_parameter("cells", _ground_of)
	m.set_shader_parameter("grain", preload("res://assets/ground/grain.png"))
	m.set_shader_parameter("yard", preload("res://assets/ground/yard.png"))
	var hub: Dictionary = _rules.data["world"]["hub"]
	m.set_shader_parameter("yard_box", Vector4(float(hub["x0"]) - 0.8, float(hub["z0"]) - 0.8, float(hub["x1"]) - float(hub["x0"]) + 1.6, float(hub["z1"]) - float(hub["z0"]) + 1.6))
	m.set_shader_parameter("wide", g * f.cell)
	m.render_priority = 100                           # after the corn that stands on it
	var inner: ShaderMaterial = m.duplicate()         # well inside the yard nothing of the fields shows: a dot there costs less than half
	inner.shader = Shader.new()
	inner.shader.code = m.shader.code.replace("#define FIELDS\n", "")
	var box: Vector4 = m.get_shader_parameter("yard_box")
	ground_pieces = 0
	ground_triangles = 0
	decks = 0
	landmarks = null
	water = null
	if plan != null and not plan.flat:                # the ground has a height (#261): the very triangles the rules stand on
		_terrain(plan, m)
		_decks(plan)
		water = Water.new()
		add_child(water)
		water.build(plan)
		landmarks = Landmarks.new()
		add_child(landmarks)
		landmarks.build(_rules, Shapes.paint(true))
		return
	_piece(ground_mesh(g * f.cell, Rect2(box.x + box.z * YARD_EDGE, box.y + box.w * YARD_EDGE, box.z * (1.0 - 2.0 * YARD_EDGE), box.w * (1.0 - 2.0 * YARD_EDGE)), m, inner))

## A deck of planks where the plan has a bridge: what the rules let one walk on there (world_plan.floor_at) is something one sees. Plain boards on
## two beams, with a post at each corner down to the bed; its rails and the water under it are Step 29's.
func _decks(plan: RefCounted) -> void:
	var s := Shapes.new()
	var top: float = plan.ground_is("bridge_m")
	for b: Dictionary in plan.data["reserved"]:
		if b["kind"] != "bridge":
			continue
		var r: Array = b["rect"]
		var from: Vector2 = Vector2(float(r[0]), float(r[1])) * float(plan.cell)
		var to: Vector2 = Vector2(float(r[2]), float(r[3])) * float(plan.cell)
		var along_x: bool = to.x - from.x >= to.y - from.y
		var long: float = to.x - from.x if along_x else to.y - from.y
		var wide: float = to.y - from.y if along_x else to.x - from.x
		var turn := Basis.IDENTITY if along_x else Basis(Vector3.UP, -PI * 0.5)
		var mid := Vector3((from.x + to.x) * 0.5, top, (from.y + to.y) * 0.5)
		var planks := roundi(long / 0.4)
		for i in planks:
			var x := -long * 0.5 + long * (i + 0.5) / planks
			s.box(mid + turn * Vector3(x, -0.04, 0), Vector3(long / planks - 0.03, 0.08, wide), Farm._aged(Farm.WOOD, 1200 + i, 0.22), turn, 4)
		for side: float in [-1.0, 1.0]:
			s.box(mid + turn * Vector3(0, -0.2, side * (wide * 0.5 - 0.2)), Vector3(long, 0.24, 0.2), Farm.BEAM, turn)
			for end: float in [-0.5, -0.17, 0.17, 0.5]:
				var at: Vector3 = mid + turn * Vector3(end * (long - 0.4), 0, side * (wide * 0.5 - 0.2))
				s.bar(Vector3(at.x, plan.height(Vector2(at.x, at.z)) - 0.3, at.z), Vector3(at.x, top + 0.12, at.z), 0.13, 0.11, 6, Farm.BEAM.lightened(0.08))
		# rails, where there is water beside the deck: there nobody steps off it (the water's cells are closed), and a rail says so
		for side: float in [-1.0, 1.0]:
			var first := INF
			var last := -INF
			for i in planks:
				var x := -long * 0.5 + long * (i + 0.5) / planks
				var beside: Vector3 = mid + turn * Vector3(x, 0, side * (wide * 0.5 + plan.cell * 0.5))
				var c: int = plan.id(floori(beside.x / plan.cell), floori(beside.z / plan.cell))
				if plan.ground[c] == plan.WATER:
					first = minf(first, x - long / planks * 0.5)
					last = maxf(last, x + long / planks * 0.5)
			if last > first:
				var z := side * (wide * 0.5 - 0.12)
				s.box(mid + turn * Vector3((first + last) * 0.5, 0.92, z), Vector3(last - first + 0.3, 0.10, 0.12), Farm._aged(Farm.WOOD.lightened(0.06), 1300, 0.15), turn)
				s.box(mid + turn * Vector3((first + last) * 0.5, 0.52, z), Vector3(last - first, 0.08, 0.08), Farm._aged(Farm.WOOD, 1301, 0.15), turn)
				var posts := maxi(2, roundi((last - first) / 1.6) + 1)
				for i in posts:
					var x := first + (last - first) * i / (posts - 1)
					var foot: Vector3 = mid + turn * Vector3(x, 0, z)
					s.bar(foot, foot + Vector3(0, 1.02, 0), 0.07, 0.06, 5, Farm.BEAM.lightened(0.1))
	if s.corners() > 0:
		_piece(s.mesh(Shapes.paint(true)))
		decks = s.corners() / 3

## The ground of the world of regions, from the plan's lattice of heights: a triangle here is a triangle of world_plan.height(), cut the same way.
## In pieces of GROUND_CHUNK squares, each of which the card leaves out when it is not in the picture; a piece that is level all over (most are:
## Homestead, the sea, the land outside) is two triangles, and all of those are one mesh.
func _terrain(plan: RefCounted, paint: Material) -> void:
	var n: int = plan.rows - 1
	var step: float = plan.cell * plan.lattice
	var half := n * step * 0.5
	var at := func(i: int, j: int) -> Vector3: return Vector3(i * step - half, plan.high[j * plan.rows + i], j * step - half)
	var up := func(i: int, j: int) -> Vector3:            # smooth over the corners: from the corners on either side
		var a: float = plan.high[j * plan.rows + maxi(i - 1, 0)]
		var b: float = plan.high[j * plan.rows + mini(i + 1, n)]
		var c: float = plan.high[maxi(j - 1, 0) * plan.rows + i]
		var d: float = plan.high[mini(j + 1, n) * plan.rows + i]
		return Vector3(a - b, 2.0 * step, c - d).normalized()
	var plain := SurfaceTool.new()                    # every piece that is level, in one mesh: each is two triangles, and a hundred draw calls for them cost more than the triangles
	plain.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cj in range(0, n, GROUND_CHUNK):
		for ci in range(0, n, GROUND_CHUNK):
			var i1 := mini(ci + GROUND_CHUNK, n)
			var j1 := mini(cj + GROUND_CHUNK, n)
			var first: float = plan.high[cj * plan.rows + ci]
			var level := true
			for j in range(cj, j1 + 1):
				for i in range(ci, i1 + 1):
					level = level and plan.high[j * plan.rows + i] == first
			var s := plain
			if not level:
				s = SurfaceTool.new()
				s.begin(Mesh.PRIMITIVE_TRIANGLES)
			var squares: Array = [[ci, cj, i1, j1]] if level else []
			if not level:
				for j in range(cj, j1):
					for i in range(ci, i1):
						squares.append([i, j, i + 1, j + 1])
			for q: Array in squares:
				for corner: Array in [[q[0], q[1]], [q[2], q[1]], [q[0], q[3]], [q[2], q[1]], [q[2], q[3]], [q[0], q[3]]]:
					s.set_normal(up.call(corner[0], corner[1]))
					s.add_vertex(at.call(corner[0], corner[1]))
			ground_triangles += squares.size() * 2
			if level:
				continue
			s.index()
			var mesh := s.commit()
			mesh.surface_set_material(0, paint)
			_piece(mesh)
			ground_pieces += 1
	plain.index()
	var rest := plain.commit()
	rest.surface_set_material(0, paint)
	_piece(rest)
	ground_pieces += 1

## The ground: squares of some 11 m, because the air between is worked out at their corners, cut along the yard's edges, so that the yard is a surface of its own.
static func ground_mesh(wide: float, yard: Rect2, outer: Material, inner: Material) -> ArrayMesh:
	var lines: Array = []                             # where the squares are cut: along x, along z
	for ends: Array in [[yard.position.x, yard.end.x], [yard.position.y, yard.end.y]]:
		var cuts: Array = range(26).map(func(i: int) -> float: return wide * (i / 25.0 - 0.5)) + ends
		cuts.sort()
		lines.append(cuts)
	var mesh := ArrayMesh.new()
	for within: bool in [false, true]:
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		s.set_normal(Vector3.UP)
		for i in lines[0].size() - 1:
			for j in lines[1].size() - 1:
				var a := Vector3(lines[0][i], 0, lines[1][j])
				var b := Vector3(lines[0][i + 1], 0, lines[1][j + 1])
				if yard.has_point(Vector2(a.x + b.x, a.z + b.z) * 0.5) == within:
					for p: Vector3 in [a, Vector3(b.x, 0, a.z), b, a, b, Vector3(a.x, 0, b.z)]:
						s.add_vertex(p)
		s.index()
		s.commit(mesh)
	mesh.surface_set_material(0, outer)
	mesh.surface_set_material(1, inner)
	return mesh

## Where corn was cut lies straw: the way one has made is seen from afar. The card gets it a few times a second, not for every plant.
func _show_straw(now := false) -> void:
	if _straw.is_empty() or (not now and _rules.tick % 10 != 0):
		return
	var g: int = _rules.field.grid
	for id in _straw:
		_earth.set_pixel(id % g, id / g, Color(STRAW.darkened(0.10 * (hash(id) & 255) / 255.0), 1.0))
	_straw = []
	_ground_of.update(_earth)

## The world ends at a fence, and the fence is where one is stopped.
func _fence(paint: Material) -> void:
	fences = null
	pen = null
	_key_sign = null
	if _rules.plan != null:                           # the world of regions: a fence on every boundary of a region, and the gates in them
		fences = Fences.new()
		add_child(fences)
		fences.build(_rules, paint)
		if not _rules.pen.is_empty() and _rules.pen_at != _rules.PEN_GONE:
			pen = Pen.new()
			add_child(pen)
			pen.build(_rules, paint)
		return
	const LONG := 3.2
	var half: float = _rules.field.grid * _rules.field.cell * 0.5
	var mesh: Mesh = Farm.fence(LONG).mesh(paint)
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
	var s := Shapes.new()                             # all of them in one mesh, and the stall with them
	for k in _rules.field.clusters.size():
		var c: Dictionary = _rules.field.clusters[k]
		var big := sqrt(int(c["size"]) / 3000.0)
		var at := Vector3(float(c["x"]), _rules.field.high(Vector2(float(c["x"]), float(c["z"]))), float(c["z"]))
		if c.has("starter"):                              # small, so its flag is its own: as high as a large field's, a pennant in the colour of the door
			Farm.flag(s, at, 4.6, 0.62, Color("ff7043"))
			_edge(s, c)
			continue
		Farm.flag(s, at, 7.0 * big, big, {3000: Color("fff3d8"), 5000: Color("36a394"), 7000: Color("7a64c8"), 10000: Color("ffb32e")}.get(int(c["size"]), Color.WHITE))
	s.join(Farm.stall(), _spot("stall"))
	flags_mark = hash([s._at, s._colour])
	flags_mesh = s.mesh(paint)
	_piece(flags_mesh)
	var quad := QuadMesh.new()                        # over each flag, what the field gives once that is known (#260), and a question mark until then; on gold when it was given
	var badge := ShaderMaterial.new()
	badge.shader = preload("res://src/view/badge.gdshader")
	var icons: Array[Image] = []
	for stat: String in Bonuses.ICONS:
		var image := (load("res://assets/icons/%s.svg" % Bonuses.ICONS[stat]) as Texture2D).get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.generate_mipmaps()
		icons.append(image)
	var unknown := (preload("res://assets/icons/unknown.svg") as Texture2D).get_image()      # the last picture: a field whose gift nobody has found yet. The same for all of them
	unknown.convert(Image.FORMAT_RGBA8)
	unknown.generate_mipmaps()
	icons.append(unknown)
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

## The starter field's edge: a pale line on the ground round it and a stake with a pennant at each corner. One sees where it ends when it stands
## and where it stood when it is cut. Nothing of it is in the way.
func _edge(s: RefCounted, c: Dictionary) -> void:
	var f: RefCounted = _rules.field
	var box: Array = c["box"]
	var a: Vector2 = Vector2(int(box[0]) - f.grid / 2, int(box[1]) - f.grid / 2) * float(f.cell) - Vector2.ONE * 0.16
	var b: Vector2 = Vector2(int(box[2]) + 1 - f.grid / 2, int(box[3]) + 1 - f.grid / 2) * float(f.cell) + Vector2.ONE * 0.16
	var corners: Array[Vector3] = [Vector3(a.x, 0.035, a.y), Vector3(b.x, 0.035, a.y), Vector3(b.x, 0.035, b.y), Vector3(a.x, 0.035, b.y)]
	for i in 4:
		var p: Vector3 = corners[i]
		var q: Vector3 = corners[(i + 1) % 4]
		var out: Vector3 = (q - p).normalized().cross(Vector3.UP) * 0.14
		s.quad(p + out, q + out, q - out, p - out, Color("fff3c4"), Vector3.UP)
		s.bar(Vector3(p.x, 0.0, p.z), Vector3(p.x, 1.15, p.z), 0.05, 0.04, 6, Color("8a5a32"))
		var to: Vector3 = (Vector3(float(c["x"]), 0, float(c["z"])) - p).normalized()
		s.tri(Vector3(p.x, 1.12, p.z), Vector3(p.x, 0.86, p.z), Vector3(p.x, 0.99, p.z) - to * 0.42, Color("ff7043"), to.cross(Vector3.UP))
		s.tri(Vector3(p.x, 0.86, p.z), Vector3(p.x, 1.12, p.z), Vector3(p.x, 0.99, p.z) - to * 0.42, Color("ff7043"), -to.cross(Vector3.UP))

func _show_badges() -> void:
	var newest := -1000                               # they change when a field is done, and stand still otherwise
	for id in _rules.cleared_at:
		newest = maxi(newest, int(_rules.cleared_at[id]))
	for id in _found_at:
		newest = maxi(newest, int(_found_at[id]))
	var now := [_rules.lasting, _rules.found.size()]
	if _badged == now and _rules.tick - newest > 41:
		return
	_badged = now.duplicate(true)
	for k in _rules.field.clusters.size():
		var c: Dictionary = _rules.field.clusters[k]
		var big := sqrt(int(c["size"]) / 3000.0)
		var given: bool = _rules.cleared(k)
		var age: int = _rules.tick - int(_rules.cleared_at.get(c["id"], -1000))
		var learnt: int = _rules.tick - int(_found_at.get(c["id"], -1000))      # the question mark turns into what it is, with a nod
		var wide := 2.6 * big * (1.25 if given else 1.0) * (1.0 + (0.8 * sin(PI * age / 40.0) if given and age < 40 else (0.5 * sin(PI * learnt / 40.0) if learnt >= 0 and learnt < 40 else 0.0)))
		_badges.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * wide), Vector3(float(c["x"]), 7.0 * big + 1.5 * big + _rules.field.high(Vector2(float(c["x"]), float(c["z"]))), float(c["z"]))))
		var gift: String = _rules.shown_gift(k)["stat"]      # nothing of a gift that is not known reaches the picture: every such field has the same badge
		var which: int = Bonuses.ICONS.keys().find(gift) if gift != "" else Bonuses.ICONS.size()
		_badges.set_instance_custom_data(k, Color(which, 1.0 if given else 0.0, 0.0, 0.0))
		if badges_shown.size() <= k:
			badges_shown.resize(k + 1)
		badges_shown[k] = [which, 1 if given else 0]

func _house(paint: Material) -> void:
	var house: RefCounted = Farm.house(_rules.data)
	var back := Farm.set_back(_rules.data)
	for t: Dictionary in _rules.data["tools"]:                 # the stands of the shop are of one piece with it
		if t.has("stand"):
			var at := Vector3(_rules.stand(t).x, 0.06, _rules.stand(t).y - back)
			house.box(at + Vector3(0, 0.28, 0), Vector3(0.86, 0.56, 0.86), Color("7c4f2a"))
			house.box(at + Vector3(0, 0.60, 0), Vector3(0.96, 0.08, 0.96), Color("e8c287"))
			Farm.board(house, _rules.data, t["id"], Vector3(at.x, 2.42, float(_rules.data["house"]["z1"]) - back - 0.06))
	var stands := _piece(house.mesh(paint))
	stands.layers |= INDOORS
	stands.position.z = back

func _over(plant: int) -> Vector3:
	var c: Vector2 = _rules.field.centre(plant)
	return Vector3(c.x, _rules.field.base(plant), c.y)

func _spot(id: String) -> Vector3:
	return Vector3(_rules.data[id]["x"], 0.0, _rules.data[id]["z"])

func _machine(paint: Material) -> void:
	var at := _spot("machine")
	_maker = _piece(Farm.machine().mesh(paint))
	_maker.position = at
	var pane := StandardMaterial3D.new()
	pane.vertex_color_use_as_albedo = true
	pane.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.cull_mode = BaseMaterial3D.CULL_DISABLED
	_piece(Farm.glass().mesh(pane), _maker)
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
	var lamp := Shapes.new()
	lamp.lump(Vector3.ZERO, Vector3(0.12, 0.12, 0.12), 8, 5, Color.WHITE)
	_lit = [-1, -1, -1]
	_lamps = _many(lamp.mesh(Shapes.bright()), 3, true)
	for i in 3:                                       # one lights up for each third of the batch
		_lamps.set_instance_transform(i, Transform3D(Basis(), at + Vector3(1.08, 2.52, -0.5 + i * 0.5)))
		_lamps.set_instance_color(i, Color("6b4a3a"))
	_lamps.visible_instance_count = 3

static func popcorn_piece(s: RefCounted, at: Vector3, size: float) -> void:
	for i in 4:
		var a := i * 2.1 + at.x * 7.0
		s.lump(at + Vector3(cos(a), 0.4 * sin(a * 1.7), sin(a)) * size * 0.45, Vector3.ONE * size * 0.55, 5, 3, [Color("fffaf0"), Color("fff0d2"), Color("f0dcb4"), Color("ffd77a")][i])

## A stand for each tool, before the back wall of the house: seen from the middle of the hub through the open front.
func _shop(paint: Material) -> void:
	_stands = {}
	var lamp := OmniLight3D.new()                     # the one lamp of the world: under the roof, on what is for sale
	lamp.position = Vector3(0, 3.3, 6.2 + Farm.set_back(_rules.data))
	lamp.omni_range = 10.0
	lamp.omni_attenuation = 0.7
	lamp.light_color = Color("ffe2b0")
	lamp.light_energy = 1.7
	lamp.light_cull_mask = INDOORS                    # not on the grass outside, through the walls
	add_child(lamp)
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
		var price := Label3D.new()
		price.text = preload("res://src/view/hud.gd").money(int(t["cents"]))
		price.font_size = 84
		price.outline_size = 26
		price.pixel_size = 0.0042
		price.outline_modulate = Color(0.12, 0.09, 0.05)
		price.rotation.y = PI
		price.position = at + Vector3(0, 0.92, -0.50)          # over the stand's edge: lower down the player's own hand covers it
		add_child(price)
		var free := Label3D.new()                         # under the price, while the demo gives it away
		free.text = Words.say("demo_free")
		free.font_size = 46
		free.outline_size = 18
		free.pixel_size = 0.0042
		free.modulate = Color("9be870")
		free.outline_modulate = Color(0.08, 0.14, 0.06)
		free.rotation.y = PI
		free.position = price.position + Vector3(0, -0.30, 0)
		add_child(free)
		var tag := Shapes.new()                           # a wooden tag behind the two: over the stand's edge they were written into each other
		tag.block(Vector3(0, -0.13, 0.035), Vector3(1.10, 0.66, 0.035), Color("d9b98a"), 0.02)
		tag.block(Vector3(0, -0.13, 0.05), Vector3(1.18, 0.74, 0.02), Color("8a5a32"), 0.02)
		for side: float in [-1.0, 1.0]:
			tag.bar(Vector3(side * 0.42, -0.50, 0.045), Vector3(side * 0.42, -0.86, 0.045), 0.022, 0.022, 6, Color("8a5a32"))
		var board := _piece(tag.mesh(paint))
		board.position = price.position
		board.layers |= INDOORS
		var shape: Mesh = Gear.mesh(t["id"], paint)
		_stands[t["id"]] = {"tool": _piece(shape), "shape": shape, "price": price, "free": free, "board": board, "at": at}
		_stands[t["id"]]["tool"].layers |= INDOORS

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
		var can: bool = not mine and (_rules.free_tools() or _rules.cents >= int(_rules.tool(id)["cents"]))
		var it: MeshInstance3D = p["tool"]
		it.position = p["at"] + Vector3(0, 0.98 if mine else 1.30, 0)
		it.mesh = _done if mine else p["shape"]
		(p["price"] as Label3D).visible = not mine and near and before != id      # from close by it is under the aim (hud.gd)
		(p["free"] as Label3D).visible = (p["price"] as Label3D).visible and _rules.free_tools()
		(p["board"] as MeshInstance3D).visible = (p["price"] as Label3D).visible
		(p["free"] as Label3D).text = Words.say("demo_free")
		(p["price"] as Label3D).modulate = Color("ffd23f") if can else Color(0.80, 0.80, 0.76)
		var big := 1.0 + (0.18 if before == id else 0.0) + (0.04 * sin(_rules.tick * 0.09) if can else 0.0)
		it.basis = Basis(Vector3.UP, PI) if mine else (Basis(Vector3.UP, _rules.tick / 60.0 * (1.1 if can else 0.35) + 0.9) * Basis(Vector3.RIGHT, float(Gear.ON_STAND[id][1]))).scaled(Vector3.ONE * big * float(Gear.ON_STAND[id][0]))

# ---- what moves --------------------------------------------------------------------------------------------------------------

func _make_hand(paint: Material) -> void:
	_hand = Node3D.new()
	_hand.scale = Vector3.ONE * NEAR
	camera.add_child(_hand)
	for pose: String in ["open", "grip", "pole"]:
		_hands[pose] = Gear.hand(pose, paint)
	_glove = _piece(_hands["open"], _hand)
	_gears = {}
	for id: String in _stands:
		_gears[id] = _stands[id]["shape"]
	_gear = _piece(null, _hand)
	for part: MeshInstance3D in [_glove, _gear]:
		part.layers |= INDOORS

func _make_falling(paint: Material) -> void:
	var cob := Shapes.new()
	cob.lump(Vector3.ZERO, Vector3(0.06, 0.17, 0.06), 8, 6, Color("ffcf3f"))
	cob.leaf(Vector3(0.0, -0.14, 0.0), Vector3(1, 0, 0), 0.10, 0.05, 0.16, 0.0, 2, Color("5f9a3a"), Color("9ccb57"))
	cob.leaf(Vector3(0.0, -0.14, 0.0), Vector3(-1, 0, 0), 0.10, 0.05, 0.16, 0.0, 2, Color("5f9a3a"), Color("9ccb57"))
	_cobs = _many(cob.mesh(paint))
	_stems = _many(CornView.corn_mesh(corn.material), MOST_FALLING, true, true)      # with what the plant had lost before: it falls from the way it stood (#271)
	var bit := Shapes.new()
	for face: Vector3 in [Vector3.UP, Vector3.DOWN]:                   # a torn piece of leaf: folded, with a point at either end
		bit.tri(Vector3(0, 0, 0.085), Vector3(-0.036, 0.014, 0.01), Vector3(0, -0.004, -0.10), Color(0.90, 0.90, 0.90), face)
		bit.tri(Vector3(0, 0, 0.085), Vector3(0.036, 0.014, 0.01), Vector3(0, -0.004, -0.10), Color.WHITE, face)
	_bits = _many(bit.mesh(paint), MOST_BITS + PULLED, true)

func _many(mesh: Mesh, most := MOST_FALLING, coloured := false, says := false) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = coloured
	m.use_custom_data = says
	m.mesh = mesh
	m.instance_count = most
	m.visible_instance_count = 0
	m.custom_aabb = AABB(Vector3(-400, -10, -400), Vector3(800, 40, 800))
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_all_many.append(m)
	return m

## Where so many of a kind grow: always the same places, none nearer to a path than `gap` and none in a building.
static func sown(data: Dictionary, count: int, gap: float) -> Array[Transform3D]:
	var hub: Dictionary = data["world"]["hub"]
	var dice := RandomNumberGenerator.new()
	dice.seed = 21 + count
	var rows: Array[Transform3D] = []
	for i in count * 3:
		var at := Vector2(dice.randf_range(float(hub["x0"]) + 0.2, float(hub["x1"]) - 0.2), dice.randf_range(float(hub["z0"]) + 0.2, float(hub["z1"]) - 0.2))
		var big := dice.randf_range(0.45, 1.05)
		var turn := dice.randf() * TAU
		if rows.size() < count and Farm.path(data, at) > gap and not Farm.built(data, at):
			rows.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * big), Vector3(at.x, 0.0, at.y)))
	return rows

## Tufts and a few flowers in the yard, where neither a path nor a building is; and one mesh for the stubble round the player where corn was cut.
func _make_grass() -> void:
	_grass = ShaderMaterial.new()
	_grass.shader = preload("res://src/view/grass.gdshader")
	var tuft := Shapes.new()
	for i in 4:
		var a := i * 2.4
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP) * 0.028
		var c := Color("7fae48") if i % 2 == 0 else Color("a6cb62")
		tuft.tri(out * 0.03 - side, out * 0.03 + side, out * (0.09 + 0.03 * (i % 3)) + Vector3(0, 0.17 + 0.05 * (i % 3), 0), c, Vector3.UP)
	var flower := Shapes.new()
	flower.tri(Vector3(-0.008, 0, 0), Vector3(0.008, 0, 0), Vector3(0, 0.20, 0), Color("6f9c3f"), Vector3.UP)
	for i in 5:
		var a := TAU * i / 5.0
		var b := a + 0.95
		flower.tri(Vector3(0, 0.20, 0), Vector3(cos(a) * 0.045, 0.215, sin(a) * 0.045), Vector3(cos(b) * 0.045, 0.215, sin(b) * 0.045), Color("fffaf0"), Vector3.UP)
	flower.tri(Vector3(-0.014, 0.212, -0.010), Vector3(0.014, 0.212, -0.010), Vector3(0, 0.212, 0.016), Color("ffcf3f"), Vector3.UP)
	var hub: Dictionary = _rules.data["world"]["hub"]
	for kind: Array in [[tuft, TUFTS, 0.25], [flower, FLOWERS, 0.7]]:
		var rows := sown(_rules.data, kind[1], kind[2])
		var many := _many((kind[0] as Shapes).mesh(_grass), rows.size())
		for i in rows.size():
			many.set_instance_transform(i, rows[i])
		many.visible_instance_count = rows.size()
		(get_child(-1) as GeometryInstance3D).visibility_range_end = GRASS_TO
		many.custom_aabb = AABB(Vector3(float(hub["x0"]), 0, float(hub["z0"])), Vector3(float(hub["x1"]) - float(hub["x0"]), 0.6, float(hub["z1"]) - float(hub["z0"])))
	var stub := Shapes.new()
	stub.bar(Vector3.ZERO, Vector3(0.012, 0.13, 0.0), 0.024, 0.021, 5, Color("a88f4a"), Color("d8c27a"))
	for i in 3:
		var a := i * 2.1 + 0.4
		var out := Vector3(cos(a), 0, sin(a))
		stub.tri(out * 0.02 + Vector3(0, 0.02, 0), out * 0.30 + Vector3(0, 0.02, 0) + out.cross(Vector3.UP) * 0.03, out * 0.36 + Vector3(0, 0.035, 0), Color("ecd58e") if i != 1 else Color("b9b45c"), Vector3.UP)
	_stubble = _many(stub.mesh(_grass), STUBS)

## Only what is near is worth a stub: the list is made anew when the player stands on another cell or something near was cut.
func _show_stubble() -> void:
	_grass.set_shader_parameter("now", _rules.tick / 60.0)
	var f: RefCounted = _rules.field
	var g: int = f.grid
	var here := Vector2i((_rules.place() / f.cell).floor()) + Vector2i.ONE * (g / 2)
	if here == _stood and _rules.harvested == _stubbed:
		return
	_stood = here
	_stubbed = _rules.harvested
	var count := 0
	for y in range(maxi(0, here.y - STUB_CELLS), mini(g, here.y + STUB_CELLS + 1)):
		for x in range(maxi(0, here.x - STUB_CELLS), mini(g, here.x + STUB_CELLS + 1)):
			var id := y * g + x
			if f.hp[id] == 0 and f.cluster_of[id] != 0 and count < STUBS and Vector2i(x, y).distance_squared_to(here) <= STUB_CELLS * STUB_CELLS:
				_stubble.set_instance_transform(count, CornView.stand(f, id))
				count += 1
	_stubble.visible_instance_count = count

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

var _still := false                       # the title is up: the eye is not the player's
var _round := 0.0

## The title's picture: the hand is put away and the eye leaves the player; or all of it comes back.
func hold_still(on: bool) -> void:
	_still = on
	_show_walled()
	_hand.visible = not on
	_round = 0.0
	if not on:
		resync()

## A glass that is held upright shows the game on its side (#256): the picture is seen through the same eye rolled a quarter, so that what is up in the
## world is to the glass's right, where the top of the picture is for who holds it on its side. Everything else of the eye stays as it is: where it is,
## where it looks, what hangs on it. `from_screen` leads from a place of the screen to the same place of the picture as the player sees it.
func turn(on: bool, from_screen: Transform2D) -> void:
	sideways = on
	to_glass = from_screen
	if camera == null:
		return                              # before the picture is built: build() looks at what was said here
	if on:
		lens.make_current()
	else:
		camera.make_current()
	_roll()

## The rolled eye sees as wide as the other: what was its height is the screen's width now.
func _roll() -> void:
	lens.fov = camera.fov
	lens.keep_aspect = Camera3D.KEEP_WIDTH if camera.keep_aspect == Camera3D.KEEP_HEIGHT else Camera3D.KEEP_HEIGHT

## The glass as the player sees it: of one that shows the game on its side, the long side is the width.
func glass() -> Vector2:
	var s := get_viewport().get_visible_rect().size
	return Vector2(s.y, s.x) if sideways else s

## Where something of the world is on the glass the player sees.
func on_glass(at: Vector3) -> Vector2:
	return to_glass * (lens if sideways else camera).unproject_position(at)

## The farm from above, turning slowly round the yard.
func vista(delta: float) -> void:
	_round += delta
	var a := -0.62 + 0.20 * sin(_round * 0.11)
	var from := Vector3(sin(a) * 25.0, 8.6, 1.5 - cos(a) * 25.0)
	camera.position = from
	camera.look_at(Vector3(0.0, 2.4, 3.0), Vector3.UP)
	var shape := glass()
	camera.keep_aspect = Camera3D.KEEP_WIDTH if shape.y > shape.x else Camera3D.KEEP_HEIGHT
	camera.fov = 58.0 if shape.y > shape.x else 52.0
	_roll()

## Where to next: for a quarter of a minute after a field's feast, the flag of the nearest field that still stands. Else null.
func next_field() -> Variant:
	if _rules.shut_in():
		return null                                # nobody can get to another field yet
	var newest := -100000
	for id in _rules.cleared_at:
		newest = maxi(newest, int(_rules.cleared_at[id]))
	var since: int = _rules.tick - newest
	if since < Bonuses.FEAST or since > Bonuses.FEAST + 900 or (_rules.zone >= 0 and not _rules.cleared(_rules.zone)):
		return null
	var best: Variant = null
	var least := INF
	for k in _rules.field.clusters.size():
		var c: Dictionary = _rules.field.clusters[k]
		var far: float = _rules.place().distance_to(Vector2(float(c["x"]), float(c["z"]))) - sqrt(int(c["size"]) / PI) * float(_rules.field.cell)
		if not _rules.cleared(k) and far < least:
			least = far
			best = Vector3(float(c["x"]), 2.6 + _rules.field.high(Vector2(float(c["x"]), float(c["z"]))), float(c["z"]))
	return best

## Which building has something to do for the player now, or "".
func wanted() -> String:
	if _rules.popcorn > 0:
		return "stall"
	if _rules.tray > 0 or _rules.corn >= _rules.value("machine.corn"):
		return "machine"
	if _rules.stuck() and _rules.mission() in ["hit", "one", "ten", "field"] and _rules.nearest_left() >= 0:
		return "plant"                             # twenty seconds without one: the nearest that is left (#269)
	return "house" if _rules.tempts() else ""

## Where that is, at the height of the eye.
func place_of(what: String) -> Vector3:
	return (_over(_rules.nearest_left()) if what == "plant" else _spot(what)) + Vector3(0, 1.6, 0)

## Where the gate is that the key in the pocket opens, at the height of the eye; nothing without a key, or with no gate left. While the farm's first
## enclosure stands it is that one's gate and no other.
func gate_spot() -> Variant:
	if _rules.shut_in():
		var own: Vector2 = _rules.pen["gate"]["at"]
		return Vector3(own.x, 1.2, own.y) if _rules.pen_key() and not Pen.on_its_way(_rules) else null
	if _rules.keys_held() < 1 or _rules.next_gate() < 0:
		return null
	var at: Vector2 = _rules.plan.gate_place(_rules.plan.gates[_rules.next_gate()])["at"]
	return Vector3(at.x, 1.6, at.y)

## A key turns over that gate, high enough to be seen over the corn from far.
func _show_key_sign() -> void:
	var at: Variant = gate_spot() if not _rules.shut_in() else null
	if at == null:
		if _key_sign != null:
			_key_sign.visible = false
		return
	if _key_sign == null:
		_key_sign = Sprite3D.new()
		_key_sign.texture = preload("res://assets/icons/key.svg")
		_key_sign.pixel_size = 3.4 / 128.0
		_key_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_key_sign.shaded = false
		_key_sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_key_sign)
	_key_sign.visible = true
	_key_sign.position = (at as Vector3) + Vector3(0, 4.5 + 0.3 * sin(_rules.tick * 0.07), 0)      # over the gate's beam
	_key_sign.scale = Vector3.ONE * (1.0 + 0.08 * sin(_rules.tick * 0.14))

## The picture of the tick that has just been.
func show_tick() -> void:
	if _rules.keyed():
		_show_key_sign()
	if fences != null:
		fences.show_tick()
	if pen != null:
		pen.show_tick()
	if water != null:
		water.show_tick(_rules.tick)
	for n in _rules.news:
		if int(n["seq"]) > _seen and String(n["kind"]) == "harvested":
			corn.fell(int(n["plant"]))
			_straw.append(int(n["plant"]))
		elif int(n["seq"]) > _seen and String(n["kind"]) == "hit":
			corn.struck(int(n["plant"]), _rules.tick)
		elif int(n["seq"]) > _seen and String(n["kind"]) == "found":
			_found_at[n["field"]] = int(n["tick"])
	_seen = _rules.news_count
	_show_walled()
	corn.near(_rules.place())
	if landmarks != null:
		landmarks.near(_rules.place())
	corn.refresh(false, _rules.tick)
	_was = _is
	_is = _rules.eye()
	_show_blows()
	_show_falling()
	_show_bits()
	_show_straw()
	_show_stubble()
	_show_hub()
	_show_badges()
	_flights.show_tick()
	_show_mist()
	_show_hand()

# While the enclosure stands its wall hides the fields and fences behind it, and to draw them all the same was a quarter of the first picture (#270:
# 5.8 of 21.6 ms). What is certainly behind it is not drawn: for an eye that stands, over the lowest plank, at the wall's farthest corner. Who jumps
# may see over it: then all is drawn, and also from the first tick of its fall.
const PLANKS := 0.24                       # metres that the lowest plank is under the wall's height (pen.gd)
const STANDS := 0.04                       # and that an eye may be over where it is when one stands
var _fences_from := Vector2.INF

func _show_walled() -> void:
	var high: float = maxf(_rules.eye().y, _is.y)
	var least: float = float(_rules.data["player"]["eye_m"]) + STANDS
	var wall := Vector2.ZERO
	if _rules.penned() and not _still and high <= least and _rules.in_pen(_rules.place()):
		var r: Rect2 = _rules.pen["rect"]
		var far := 0.0
		for c: Vector2 in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
			far = maxf(far, _rules.place().distance_to(c))
		wall = Vector2(far, float(_rules.pen["tall"]) - PLANKS - least)
	var turned: bool = (wall == Vector2.ZERO) != (corn.wall == Vector2.ZERO)
	corn.wall = wall
	corn.eye_high = least
	if turned and _still:
		corn.near(_rules.place())
	if fences != null and (turned or (wall != Vector2.ZERO and _fences_from.distance_to(_rules.place()) > 0.5)):
		_fences_from = _rules.place()
		for s: Dictionary in fences.stretches:
			var hid: bool = corn.hides(wall, least, corn._away(s["box"], _rules.place()), s["top"])
			for n: Node3D in s["nodes"]:
				n.visible = not hid

func _show_blows() -> void:
	var gust := PackedVector3Array()
	var to := PackedVector2Array()
	var burst := PackedFloat32Array()
	var done := -1
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age > 60 or gust.size() == 4:
			break
		if String(n["kind"]) == "spent" and String(n["by"]) == "corn" and age < 24:      # a popcorn out of the gun: it harms nothing, and the leaves it hits shake
			var dart := Vector2(float(n["way"][0]), float(n["way"][2])).normalized()
			gust.append(Vector3(float(n["at"][0]), float(n["at"][2]), 1.0 / 0.9))
			to.append(dart * 1.1 * exp(-age / 6.0) * cos(age * 0.62))
			burst.append(0.0)
		if String(n["kind"]) in ["hit", "harvested"] and int(n["tick"]) != done:      # one gust for all that one blow struck
			done = int(n["tick"])
			var at: Vector2 = _rules.field.centre(int(n["first"]))
			var way := Vector2(-sin(float(n["yaw"])), -cos(float(n["yaw"])))
			var felt := exp(-age / 10.0) * cos(age * 26.0 / 60.0)      # to and fro, and less each time
			match String(n["by"]):
				"rake":                               # sideways, the way the rake goes
					at += way * 0.8
					gust.append(Vector3(at.x, at.y, 1.0 / 2.6))
					to.append(Vector2(way.y, -way.x) * 1.2 * felt)
				"vacuum":                             # and towards the mouth
					at += way * 1.8
					gust.append(Vector3(at.x, at.y, 1.0 / 4.4))
					to.append(way * -1.1 * felt)
				"rocket":                             # and away from the burst on every side
					gust.append(Vector3(float(n["from"][0]), float(n["from"][1]), 1.0 / 8.0))
					to.append(Vector2(2.1 * felt, 0.0))
				_:
					way = (at - _rules.place()).normalized()
					gust.append(Vector3(at.x, at.y, 1.0 / 1.3))
					to.append(way * 0.9 * felt)
			burst.append(1.0 if String(n["by"]) == "rocket" else 0.0)
	var m: ShaderMaterial = corn.material
	m.set_shader_parameter("gusts", gust.size())
	gust.resize(4)
	to.resize(4)
	burst.resize(4)
	m.set_shader_parameter("now", _rules.tick / 60.0)
	m.set_shader_parameter("beat", (_rules.tick % 512) / 512.0)
	(corn.far as ShaderMaterial).set_shader_parameter("now", _rules.tick / 60.0)
	m.set_shader_parameter("body", _rules.place())
	m.set_shader_parameter("gust", gust)
	m.set_shader_parameter("gust_to", to)
	m.set_shader_parameter("gust_round", burst)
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
		if age >= FALL_TICKS + LATE or count == MOST_FALLING:
			break
		if String(n["kind"]) != "harvested":
			continue
		var t := (age - late(n)) / FALL_TICKS
		if t >= 1.0:
			continue
		t = maxf(t, 0.0)
		var by := String(n["by"])
		var push := push_of(n)
		var way := Vector3(push.x, 0.0, push.y)
		var hard := _hard(n)
		var stood := CornView.stand(_rules.field, int(n["plant"]))
		_stems.set_instance_transform(count, stem_at(n, t))
		_stems.set_instance_color(count, Color.WHITE)
		_stems.set_instance_custom_data(count, Color(1.0, float(corn._fell.get(int(n["plant"]), 0.0)), (int(n["tick"]) % 512) / 512.0, 0.0))
		var from := stood.origin + Vector3(0, 1.25, 0)
		var pulled := by == "vacuum"
		var place := from.lerp(mouth if pulled else bag, t * t if pulled else smoothstep(0.25, 1.0, t)) + Vector3(0, (0.12 if pulled else (2.6 if by == "rocket" else 0.42)) * sin(PI * minf(1.0, t * 1.15)), 0) + (way * (0.8 + 1.4 * hard) * sin(PI * minf(1.0, t * 1.3)) if by == "rocket" else Vector3.ZERO)
		_cobs.set_instance_transform(count, Transform3D(Basis(_way_of(int(n["plant"])), t * (6.0 + n["plant"] % 7) + n["plant"] % 6).scaled(Vector3.ONE * lerpf(1.15, 0.30, smoothstep(0.2, 0.9, t)) * clampf((place.distance_to(_rules.eye()) - 0.15) / 2.2, 0.10, 1.0)), place))
		count += 1
	if count == 0 and not corn._fell.is_empty():
		corn._fell.clear()
	_stems.visible_instance_count = count
	_cobs.visible_instance_count = count

## A plant that was cut, at a part of its fall: how it lies, where, and how large it still is.
func stem_at(n: Dictionary, t: float) -> Transform3D:
	var by := String(n["by"])
	var push := push_of(n)
	var way := Vector3(push.x, 0.0, push.y)
	var hard := _hard(n)
	var stood := CornView.stand(_rules.field, int(n["plant"]))
	var down := minf(1.0, t * (1.75 + 1.4 * hard))        # a breath, then faster and faster, and once up again from the ground
	var tips := 1.50 * down * down * down - 0.16 * sin(PI * clampf((t - 0.571) / 0.22, 0.0, 1.0))
	var gone := Vector3.ZERO                              # how far it is from where it stood: a burst throws it, a vacuum drags it
	var left := 1.0 - smoothstep(0.82, 1.0, t)
	if by == "rocket":
		gone = way * (0.5 + 1.5 * hard) * (1.0 - (1.0 - t) * (1.0 - t)) + Vector3(0, (0.25 + 1.1 * hard) * sin(PI * minf(1.0, t * 1.5)), 0)
	elif by == "vacuum":                                  # it leans to the mouth as far as there is room before the eye, and goes in
		var room: float = _rules.place().distance_to(Vector2(stood.origin.x, stood.origin.z))
		tips = asin(clampf((room - 0.7) / 2.2, 0.08, 0.92)) * minf(1.0, t * 2.2)
		gone = way * maxf(0.0, room - 0.9) * 0.75 * t * t + Vector3(0, 1.1 * t * t, 0)
		left = 1.0 - smoothstep(0.35, 0.85, t)
	return Transform3D((Basis(way.cross(Vector3.UP).normalized(), -tips) * stood.basis).scaled(Vector3.ONE * left), stood.origin + gone)

## How near a burst was to the plant it struck, 0 at its edge to 1 under it; 0 for every other tool.
func _hard(n: Dictionary) -> float:
	return 1.0 - minf(1.0, _rules.field.centre(int(n["plant"])).distance_to(Vector2(n["from"][0], n["from"][1])) / 4.4) if String(n["by"]) == "rocket" else 0.0

## The way a blow pushes the plant it struck, by what struck it (the owner, 2026-12-31: what a tool does should look a little as it would): a hand and what
## it holds away from the player, a rake along its sweep, a vacuum towards its mouth, a burst away from its middle.
func push_of(n: Dictionary) -> Vector2:
	var yaw := float(n["yaw"])
	match String(n["by"]):
		"rake":
			return Vector2(-cos(yaw), sin(yaw))
		"rocket":
			return Vector2(-sin(yaw), -cos(yaw))
	var off: Vector2 = _rules.field.centre(int(n["plant"])) - _rules.place()
	off = off.normalized() if off.length() > 0.01 else Vector2(-sin(yaw), -cos(yaw))
	return -off if String(n["by"]) == "vacuum" else off

## And how many ticks after the blow that reaches it: a burst goes outwards, a rake from the right to the left, a vacuum has the nearest first.
func late(n: Dictionary) -> float:
	var at: Vector2 = _rules.field.centre(int(n["plant"]))
	match String(n["by"]):
		"rocket":
			return minf(LATE, at.distance_to(Vector2(n["from"][0], n["from"][1])) * 1.7)
		"rake":
			return clampf((1.6 - (at - _rules.place()).dot(Vector2(cos(float(n["yaw"])), -sin(float(n["yaw"]))))) * 2.2, 0.0, LATE - 1.0)
		"vacuum":
			return clampf((at.distance_to(_rules.place()) - 1.0) * 1.2, 0.0, LATE - 2.0)
	return 0.0

## A direction of its own for each plant: what flies from many at once does not turn like one.
static func _way_of(plant: int) -> Vector3:
	var h := hash(plant * 37 + 5)
	return Vector3((h & 255) - 127.4, ((h >> 8) & 255) - 127.4, ((h >> 16) & 255) - 127.4).normalized()

## Leaf flies at every blow, and kernels when the plant falls. Where each bit is follows from the plant, its own number and its age.
func _show_bits() -> void:
	var count := 0
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age >= BIT_TICKS + LATE or count >= MOST_BITS:
			break
		var falls := String(n["kind"]) == "harvested"
		if not falls and String(n["kind"]) != "hit":
			continue
		var since: float = age - late(n)
		if since < 0.0 or since >= BIT_TICKS:
			continue
		var t := since / 60.0
		var at: Vector2 = _rules.field.centre(int(n["plant"]))
		var way := push_of(n)
		var thrown := String(n["by"]) == "rocket"
		for b in mini(clampi(MOST_BITS / 2 / int(n["of"]), 2, 18 if falls else 7), MOST_BITS - count):      # many struck at once share them
			var h := hash(int(n["plant"]) * 97 + b * 13 + int(n["tick"]))
			var x := (h & 255) / 255.0 - 0.5
			var y := ((h >> 8) & 255) / 255.0
			var z := ((h >> 16) & 255) / 255.0 - 0.5
			var go := Vector3(way.x * 1.1 + x * 1.9, 0.8 + 1.7 * y, way.y * 1.1 + z * 1.9)      # away from the player more than to them
			match String(n["by"]):
				"rake":                               # along with the sweep
					go += Vector3(way.x, 0.0, way.y) * 1.6
				"rocket":                             # with the burst, and high
					go = Vector3(way.x * (2.2 + 3.4 * y) + x * 1.6, 1.8 + 3.2 * absf(z) * 2.0, way.y * (2.2 + 3.4 * y) + z * 1.6)
			var foot: float = _rules.field.high(at)        # the ground the plant stood on (#261)
			var here := Vector3(at.x + x * 0.2, foot + 1.05 + 0.45 * y, at.y + z * 0.2) + go * t + Vector3(0, -4.2 * t * t, 0)
			here.y = maxf(here.y, foot + 0.03)
			var small := (1.0 - smoothstep(0.6, 1.0, since / BIT_TICKS)) * clampf((here.distance_to(_is) - 0.45) / 1.3, 0.0, 1.0)      # none fills the eye
			_bits.set_instance_transform(count, Transform3D(Basis(Vector3(x, 0.4, z).normalized(), t * (9.0 + 14.0 * y) + b).scaled(Vector3.ONE * small * (0.45 + 0.5 * y)), here))
			_bits.set_instance_color(count, Color("6b4a2c").lightened(0.2 * y) if thrown and b % 2 == 0 else (Color("ffcf3f") if falls and b % 3 == 0 else Color("6fae3d").lightened(0.25 * y)))      # a burst throws earth too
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
		var way := Vector3(from.x, _rules.field.base(id) + 0.7 + 1.1 * ((h >> 8) & 255) / 255.0, from.y)
		var round := Basis((mouth - way).normalized(), t * 7.0 + s) * Vector3(0.0, 0.30 * (1.0 - t), 0.0)
		var big := smoothstep(0.0, 0.25, t) * (1.0 - 0.75 * t) * 0.9
		_bits.set_instance_transform(count, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), t * 11.0 + s).scaled(Vector3.ONE * big), way.lerp(mouth, t * t) + round))
		_bits.set_instance_color(count, Color("8fc653") if s % 4 != 0 else Color("e8d48a"))
		count += 1
	return count

## Dust where a plant falls, steam over the popcorn, and what a shot and a burst leave in the air: soft round clouds that always face the eye, in one mesh
## and never more than MISTS of them.
func _make_mist() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/view/mist.gdshader")
	var quad := QuadMesh.new()
	quad.material = m
	_mist = _many(quad, MISTS, true)

func _cloud(count: int, at: Vector3, wide: float, c: Color, thick: float) -> int:
	var near := clampf((at.distance_to(_is) - 0.6 - wide * 0.5) / 1.4, 0.0, 1.0)      # none lies on the eye
	if count >= MISTS or thick * near < 0.01:
		return count
	_mist.set_instance_transform(count, Transform3D(Basis().scaled(Vector3.ONE * wide), at))
	_mist.set_instance_color(count, Color(c, thick * near))
	return count + 1

func _show_mist() -> void:
	var count := 0
	if _rules.popping_until != 0 or _last("popped") < 60:
		var over := _spot("machine") + Vector3(0, 3.05, 0)
		for i in 7:
			var t := fposmod(_rules.tick / 150.0 + i / 7.0, 1.0)
			var rises := 1.0 if _rules.popping_until != 0 else 1.0 - _last("popped") / 60.0
			count = _cloud(count, over + Vector3(0.22 * sin(t * 5.0 + i), 1.5 * t, 0.18 * cos(t * 4.0 + i * 2.0)), 0.35 + 0.75 * t, Color("fffaf0"), 0.42 * sin(PI * t) * rises)
	var plants := 0
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age >= 50 or count >= MISTS:
			break
		match String(n["kind"]):
			"harvested":
				plants += 1
				if age < 34 and plants <= 14:
					var t := age / 34.0
					var at: Vector2 = _rules.field.centre(int(n["plant"]))
					count = _cloud(count, Vector3(at.x, _rules.field.high(at) + 0.18 + 0.35 * t, at.y), 0.45 + 0.9 * t, Color("cdb083"), 0.40 * (1.0 - t) * minf(1.0, age / 3.0))
			"shot":
				if age < 12:
					count = _cloud(count, _mouth() + Vector3(0, 0.05 + 0.02 * age, 0), 0.10 + 0.03 * age, Color("fffdf4"), 0.5 * (1.0 - age / 12.0))
			"pen_fell":                                # a piece of the enclosure's fence: the ground answers along its far edge
				if age < 38 and pen != null and pen.way_of(int(n["piece"])) != 0:
					var p: Dictionary = _rules.pen["pieces"][int(n["piece"])]
					var t := age / 38.0
					var out: Vector2 = p["out"] * float(pen.way_of(int(n["piece"])))
					for k in 3:
						var at: Vector2 = p["from"] + p["way"] * float(p["long"]) * (k + 0.5) / 3.0 + out * (float(_rules.pen["tall"]) * 0.75 + 0.9 * t)
						count = _cloud(count, Vector3(at.x, 0.22 + 0.55 * t, at.y), 0.8 + 1.5 * t, Color("d8c39a"), 0.46 * (1.0 - t) * minf(1.0, age / 3.0))
			"blast":
				var t := age / 50.0
				var mid := Vector3(n["at"][0], n["at"][1], n["at"][2])
				var far := 1.0 - (1.0 - t) * (1.0 - t)
				for k in 12:
					var a := TAU * k / 12.0 + 0.3 * (k % 3)
					count = _cloud(count, Vector3(mid.x + cos(a) * (0.8 + 3.4 * far), mid.y + 0.35 + 0.7 * t, mid.z + sin(a) * (0.8 + 3.4 * far)), 1.1 + 1.9 * far, Color("dcc79c"), 0.55 * (1.0 - t) * (1.0 - t))
				for k in 4:                                # the smoke of it rises over the middle
					count = _cloud(count, mid + Vector3(0.35 * sin(k * 2.4), 0.5 + (0.9 + 0.75 * k) * far, 0.35 * cos(k * 2.4)), 1.0 + (1.5 - 0.2 * k) * far, Color("a89880"), 0.5 * (1.0 - t) * minf(1.0, age / 5.0))
	_mist.visible_instance_count = count

## Everything that will first be seen in the middle of a burst is drawn once at the start, as small as a grain of dust before the eye: the graphics card has then
## made ready what it needs, and the first rocket costs no more than the second.
func _warm_up() -> void:
	_warm -= 1
	var grain := Transform3D(Basis().scaled(Vector3.ONE * 0.0002), camera.position - camera.basis.z * 0.5)
	if _warm == WARM - 1:
		for of: MultiMesh in _all_many:                          # a copy of its own: what shows the news sets the true one back to none in the same tick
			var one := MultiMesh.new()
			one.transform_format = MultiMesh.TRANSFORM_3D
			one.use_colors = of.use_colors
			one.use_custom_data = of.use_custom_data
			one.mesh = of.mesh
			one.instance_count = 1
			one.set_instance_transform(0, grain)
			var node := MultiMeshInstance3D.new()
			node.multimesh = one
			add_child(node)
			_copies.append(node)
		for id: Node3D in _flights.get_children() + [_arrow, _tray]:
			var still := id as MeshInstance3D
			if still != null and not still.visible:
				var copy := _piece(still.mesh)
				copy.transform = grain
				_copies.append(copy)
	elif _warm == 0:
		for copy in _copies:
			copy.queue_free()
		_copies = []

## Where the mouth of the vacuum is in the world, a little before the eye.
func _mouth() -> Vector3:
	return _rules.eye() + Basis.from_euler(Vector3(_rules.pitch, _rules.yaw, 0.0)) * Vector3(0.16, -0.22, -0.95)

var _lit := [-1, -1, -1]                   # the machine's three lamps as they are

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
		if _lit[i] != int(on):
			_lit[i] = int(on)
			_lamps.set_instance_color(i, Color("ffe066") if on else Color("6b4a3a"))
	_maker.position = _spot("machine") + (Vector3(0.007 * sin(_rules.tick * 1.7), 0.006 * absf(sin(_rules.tick * 1.1)), 0.0) if pops else Vector3.ZERO)
	_goods.show_tick()
	_show_shop()
	var to := wanted()
	_arrow.visible = to != ""
	if to != "":
		var at := _spot(to) if to != "plant" else _over(_rules.nearest_left())
		_arrow.position = at + Vector3(0, {"house": 4.1, "stall": 5.1, "plant": 3.2}.get(to, 4.2) + 0.18 * sin(_rules.tick / 60.0 * 5.0), 0)
		_arrow.rotation.y = _rules.tick / 60.0 * 1.5
	for id in _rings:
		_rings[id].visible = id == to
		var wide: float = _rules.zone_of(id) / float(_rules.data[id]["zone_m"])
		_rings[id].scale = Vector3(wide, 1.0, wide)

## The hand goes back a moment before the next blow, is at the plant in the tick of the blow, and comes home. It goes to where that plant is, also
## when it stands beside the middle of the picture.
func _show_hand() -> void:
	_glove.mesh = _hands[Gear.HOLDS[_rules.held]]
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
	var rest := Vector3(0.15 if _upright and _rules.held in ["vacuum", "gun", "rocket"] else 0.24, -0.23, -0.52) + bob      # what is broad is nearer to the middle where the glass is narrow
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
	var shaken: float = _flights.shake + (pen.shake if pen != null else 0.0)                  # the picture only: where one aims stays where it was
	camera.rotation = Vector3(clampf(_rules.pitch + turn.y - _kick + shaken * sin(_rules.tick * 1.9), -1.5, 1.5), _rules.yaw + turn.x, shaken * 0.8 * sin(_rules.tick * 2.3))
	var shape := glass()                                    # upright, the width is what one needs to see
	_upright = shape.y > shape.x
	camera.keep_aspect = Camera3D.KEEP_WIDTH if _upright else Camera3D.KEEP_HEIGHT
	camera.fov = 64.0 if _upright else 74.0
	_roll()
	if _warm > 0:
		_warm_up()
