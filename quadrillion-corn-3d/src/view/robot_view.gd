extends Node3D
## The harvest robot and its shed (#275), as the rules have them: nothing here decides anything. A small thing on four wheels: a round teal body with two
## big eyes, a reel of blades before it, and a wooden crate on its back in which its corn is seen. The lamp on its head and its eyes say how it is, as
## a face does: awake, cutting, waiting, asleep. Until it is bought it sleeps in its shed with its price before it.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const Words := preload("res://src/words.gd")
const Worker := preload("res://src/view/worker.gd")
const NEAR := 30.0                         # metres up to which its wheels, eyes and corn are drawn; farther off it is one shape
const IN_ONE := 12.0                       # metres from which on it is drawn in one piece, as long as its crate lies flat
const WHEEL := 0.135                       # metres: a wheel's radius
const WHEELS := [Vector3(0.31, WHEEL, -0.22), Vector3(-0.31, WHEEL, -0.22), Vector3(0.31, WHEEL, 0.27), Vector3(-0.31, WHEEL, 0.27)]
const REEL := Vector3(0, 0.17, -0.44)
const EYES := Vector3(0, 0.52, -0.262)
const LAMP := Vector3(0.0, 0.90, -0.06)
const HINGE := Vector3(0.0, 0.345, 0.05)  # the lower edge over which its crate tips: the one towards what it stands before
const LIFTS := Vector3(0.0, 0.33, 0.05)    # how far it is lifted for that, on two posts: past its head
const COBS := 14                           # that are seen in the crate when it is full
static var TEAL: Color:
	get: return Look.paint(&"robot.teal", Color("2fa394"))
static var DARK: Color:
	get: return Look.paint(&"robot.dark", Color("2c3338"))
const LAMPS := {"idle": &"lamp.idle", "goes": &"lamp.good", "cuts": &"lamp.good", "carries": &"lamp.full", "home": &"lamp.good", "waits": &"lamp.waits", "takes": &"lamp.good", "sells": &"lamp.good", "blocked": &"lamp.waits", "rests": &"lamp.rests"}
const BLINK := 210                         # ticks from one blink to the next

var _rules: RefCounted = null
var _body: Node3D = null                   # all of it, where it is
var _hull: MeshInstance3D = null
var _head: Node3D = null
var _eyes: MeshInstance3D = null
var _lids: MeshInstance3D = null
var _lamp: MeshInstance3D = null
var _lamp_paint: StandardMaterial3D = null
var _wheels: Array[MeshInstance3D] = []
var _reel: MeshInstance3D = null
var _whole: MeshInstance3D = null          # the seven of its hull, crate, wheels and blades in one piece, for an eye from which nobody sees them turn
var _fine: Array[Node3D] = []              # and those seven
var _one: Mesh = null
var _afar: Mesh = null                     # and with its head and its eyes, for an eye that is not near at all
var cobs_lie: Array[Transform3D] = []      # where each of them lies in the crate: a multimesh of a headless game tells nothing
var _cobs: MultiMesh = null
var _load: MultiMeshInstance3D = null
var _crate: Node3D = null                  # the crate with what is in it: it jumps at a cob, and tips
var _posts: Node3D = null                  # what the crate is lifted on: as long as it is up
var is_doing: RefCounted = null            # worker.gd: what it does, in the words the picture and the ear share (#283)
var _tag: Node3D = null                    # the price before the shed
var _was := Transform3D.IDENTITY
var _is := Transform3D.IDENTITY
var _laden := -1
var cobs_seen := 0                         # for a test

## The body: what never moves on it. It looks to -z.
## The colour of its lamp while it does that.
static func lamp(doing: String) -> Color:
	return Look.c(LAMPS.get(doing, LAMPS["idle"]))

static func hull() -> RefCounted:
	var s := Shapes.new()
	s.of("enamel")
	s.block(Vector3(0, 0.27, 0.02), Vector3(0.50, 0.20, 0.74), TEAL.darkened(0.12), 0.05)      # the tub
	s.of("metal")
	for side: float in [-1.0, 1.0]:                                                             # rivets along the tub, and its seam
		for i in 5:
			s.lump(Vector3(side * 0.252, 0.335, -0.26 + i * 0.14), Vector3(0.008, 0.012, 0.012), 6, 4, Farm.IRON)
	s.block(Vector3(0, 0.165, 0.02), Vector3(0.44, 0.05, 0.62), DARK, 0.02)
	s.of("enamel")
	s.block(Vector3(0, 0.30, -0.345), Vector3(0.52, 0.10, 0.06), Farm.CREAM, 0.025)              # a bumper
	for side: float in [-1.0, 1.0]:                                                             # and the arms of the reel
		s.of("metal")
		s.block(Vector3(side * 0.27, 0.21, -0.40), Vector3(0.035, 0.07, 0.17), DARK, 0.01, Basis(Vector3.RIGHT, 0.35))
	return s

## The crate, of wood, open at the top.
static func box() -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	var c := Vector3(0, 0.45, 0.24)
	var wood: Color = Farm.WOOD.lightened(0.10)
	s.box(c + Vector3(0, -0.085, 0), Vector3(0.46, 0.03, 0.36), wood.darkened(0.25))      # over the tub, not in it
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var y := -0.065 + i * 0.085
			s.block(c + Vector3(side * 0.235, y, 0), Vector3(0.025, 0.072, 0.40), Farm._aged(wood, 40 + i + int(side), 0.18), 0.008)
			s.block(c + Vector3(0, y, side * 0.19), Vector3(0.46, 0.072, 0.025), Farm._aged(wood, 50 + i + int(side), 0.18), 0.008)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			s.box(c + Vector3(x * 0.225, 0.02, z * 0.18), Vector3(0.05, 0.28, 0.05), Farm.BEAM.lightened(0.12))
	return s

## The head, on a short neck. Its middle is where the neck meets the tub.
static func head() -> RefCounted:
	var s := Shapes.new()
	s.of("rubber")
	for i in 3:                                                                                  # a neck that bends
		s.bar(Vector3(0, 0.34 + i * 0.04, -0.10), Vector3(0, 0.375 + i * 0.04, -0.10), 0.072, 0.066, 12, DARK)
	s.of("enamel")
	s.lump(Vector3(0, 0.55, -0.10), Vector3(0.235, 0.19, 0.185), 20, 13, TEAL)
	s.lump(Vector3(0, 0.525, -0.155), Vector3(0.195, 0.135, 0.145), 18, 12, Farm.CREAM)          # its face
	for side: float in [-1.0, 1.0]:                                                             # ears like two bolts
		s.of("metal")
		s.bar(Vector3(side * 0.215, 0.56, -0.10), Vector3(side * 0.268, 0.56, -0.10), 0.052, 0.045, 14, Color("e9a23b"))
		s.bar(Vector3(side * 0.262, 0.56, -0.10), Vector3(side * 0.276, 0.56, -0.10), 0.024, 0.020, 6, DARK)
	s.pipe(Vector3(0, 0.72, -0.08), Vector3(0, 0.87, -0.06), 0.012, 0.010, 5, DARK)
	for a: float in [0.0, 1.0]:                                                                  # two leaves of corn for hair
		s.leaf(Vector3(0, 0.72, -0.08), Vector3(cos(a * PI + 0.5), 0, 0.3), 0.17, 0.035, 0.10, 0.10, 4, Color("5f9a3a"), Color("8fc653"))
	return s

static func eyes(plain := false) -> RefCounted:      # `plain`: as they are from thirty metres on, a point high
	var s := Shapes.new()
	for side: float in [-1.0, 1.0]:
		s.lump(EYES + Vector3(side * 0.082, 0.02, 0), Vector3(0.050, 0.062, 0.036), 6 if plain else 14, 4 if plain else 9, Color(0.14, 0.16, 0.17, 0.35))
		if plain:
			continue
		s.lump(EYES + Vector3(side * 0.082 + 0.016, 0.045, -0.029), Vector3(0.017, 0.020, 0.012), 6, 4, Color("ffffff"))
	return s

## The same eyes shut: two bows.
static func lids() -> RefCounted:
	var s := Shapes.new()
	for side: float in [-1.0, 1.0]:
		var was := Vector3.ZERO
		for i in 6:
			var t := i / 5.0 * 2.0 - 1.0
			var p := EYES + Vector3(side * 0.082 + t * 0.05, 0.012 - 0.024 * (1.0 - t * t), -0.022 + 0.012 * t * t)
			if i > 0:
				s.pipe(was, p, 0.010, 0.010, 5, Color("23282c"))
			was = p
	return s

static func wheel() -> RefCounted:
	var s := Shapes.new()
	s.of("rubber")
	s.bar(Vector3(-0.040, 0, 0), Vector3(0.040, 0, 0), WHEEL, WHEEL, 18, DARK)
	for side: float in [-1.0, 1.0]:                                                             # round at its shoulders
		s.pipe(Vector3(side * 0.040, 0, 0), Vector3(side * 0.057, 0, 0), WHEEL, WHEEL - 0.022, 18, DARK.lightened(0.06))
		s.pipe(Vector3(side * 0.057, 0, 0), Vector3(side * 0.050, 0, 0), WHEEL - 0.022, 0.05, 18, DARK.darkened(0.1))
	for i in 8:                                                                                  # treads
		var turn := Basis(Vector3.RIGHT, TAU * i / 8.0)
		s.block(turn * Vector3(0, WHEEL, 0), Vector3(0.105, 0.026, 0.045), DARK.darkened(0.3), 0.008, turn)
	s.of("enamel")
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.050, 0, 0), Vector3(side * 0.066, 0, 0), 0.070, 0.055, 14, Farm.CREAM)
		s.bar(Vector3(side * 0.064, 0, 0), Vector3(side * 0.072, 0, 0), 0.020, 0.016, 6, Farm.IRON)
	return s

## And as it is from there.
static func plain_wheel(s: RefCounted, at: Vector3, radius: float, half: float, hub: Color) -> void:
	s.of("rubber")
	s.bar(at - Vector3(half, 0, 0), at + Vector3(half, 0, 0), radius, radius, 12, DARK)
	s.of("enamel")
	s.bar(at - Vector3(half + 0.012, 0, 0), at + Vector3(half + 0.012, 0, 0), radius * 0.5, radius * 0.5, 8, hub)

static func reel() -> RefCounted:
	var s := Shapes.new()
	s.of("metal")
	s.bar(Vector3(-0.27, 0, 0), Vector3(0.27, 0, 0), 0.026, 0.026, 10, DARK)
	for side: float in [-1.0, 1.0]:                                                             # a plate at either end holds the blades
		s.bar(Vector3(side * 0.250, 0, 0), Vector3(side * 0.258, 0, 0), 0.105, 0.105, 16, Farm.IRON.darkened(0.15))
	for i in 5:
		var turn := Basis(Vector3.RIGHT, TAU * i / 5.0)
		s.box(turn * Vector3(0, 0.075, 0), Vector3(0.50, 0.085, 0.012), Color("dfe5e8"), turn)
		s.box(turn * Vector3(0, 0.122, 0.008), Vector3(0.50, 0.018, 0.030), Color("f0b43c"), turn)
	return s

const SHED_TALL := 1.18

## The height of the roof's underside over the shed's floor, `x` from the middle: as high as the back wall is sawn, and a finger into the shingles.
static func under(half: Vector2, x: float) -> float:
	return SHED_TALL - 0.02 + 0.63 * (1.0 - absf(x) / (half.x + 0.20))

## The shed: open to the north, a red roof like the house's, a sill it drives over.
static func shed(half: Vector2) -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	var tall := SHED_TALL
	var wood: Color = Farm.WOOD
	s.box(Vector3(0, 0.02, 0), Vector3(half.x * 2.0, 0.05, half.y * 2.0), Farm.BEAM.lightened(0.10), Basis.IDENTITY, Shapes.BOTTOM)
	for side: float in [-1.0, 1.0]:
		s.of("wood")
		for i in 5:
			var z := -half.y + (i + 0.5) * half.y * 2.0 / 5.0
			s.box(Vector3(side * (half.x - 0.05), under(half, half.x) * 0.5, z), Vector3(0.07, under(half, half.x), half.y * 2.0 / 5.0 - 0.012), Farm._aged(wood, 200 + i + int(side) * 7, 0.20))
		s.box(Vector3(side * (half.x - 0.05), under(half, half.x) * 0.5, 0), Vector3(0.03, under(half, half.x), half.y * 2.0 - 0.02), Farm.BEAM, Basis.IDENTITY, 63 - Shapes.ENDS[0])      # behind their joints: a thin bright line was in the wall
		s.box(Vector3(side * (half.x - 0.05), tall * 0.5, -half.y + 0.03), Vector3(0.13, tall, 0.10), Farm.CREAM.darkened(0.06))
	for i in 6:                                                                                  # the back wall: each plank is sawn off along the roof
		var x0 := -half.x + i * half.x / 3.0
		var x1 := x0 + half.x / 3.0
		var c: Color = Farm._aged(wood, 220 + i, 0.20)
		for face: float in [-1.0, 1.0]:
			var z := half.y - 0.05 + face * 0.035
			s.quad(Vector3(x0, 0, z), Vector3(x1, 0, z), Vector3(x1, under(half, x1), z), Vector3(x0, under(half, x0), z), c.darkened(0.04 * (i % 2)), Vector3(0, 0, face))
	s.box(Vector3(0, tall - 0.02, -half.y + 0.03), Vector3(half.x * 2.0, 0.12, 0.10), Farm.CREAM.darkened(0.06))
	var ridge := tall + 0.58
	var out := half.x + 0.20
	var rows := 4
	s.of("shingle")
	for side: float in [-1.0, 1.0]:
		var slope := Vector2(out, ridge - tall + 0.05)
		for i in rows:                                                                           # shingles, row over row
			var t := (i + 0.5) / rows
			var tilt := atan2(slope.y, slope.x)
			s.box(Vector3(side * out * (1.0 - t), tall - 0.05 + slope.y * t + 0.03 + 0.012 * (rows - i), 0), Vector3(slope.length() / rows + 0.05, 0.05, half.y * 2.0 + 0.34), Farm._aged(Farm.RED, 240 + i, 0.14), Basis(Vector3.BACK, -side * tilt))
	s.box(Vector3(0, ridge + 0.06, 0), Vector3(0.14, 0.09, half.y * 2.0 + 0.40), Farm.RED.darkened(0.25))
	s.of("wood")
	for side: float in [-1.0, 1.0]:                                                              # the gable to the front
		s.tri(Vector3(side * half.x, tall + 0.03, -half.y + 0.02), Vector3(0, ridge, -half.y + 0.02), Vector3(0, tall + 0.03, -half.y + 0.02), wood.lightened(0.08), Vector3.FORWARD)
		s.tri(Vector3(side * half.x, tall + 0.03, -half.y + 0.02), Vector3(0, tall + 0.03, -half.y + 0.02), Vector3(0, ridge, -half.y + 0.02), wood.lightened(0.08), Vector3.FORWARD)
	return s

func build(rules: RefCounted, paint: Material) -> void:
	_rules = rules
	var d: Dictionary = rules.data["robot"]
	var at: Vector2 = rules.shed_at()
	var home := MeshInstance3D.new()
	home.mesh = Look.model(&"robot_shed", shed.bind(Vector2(d["shed_half"][0], d["shed_half"][1])), [Vector2(d["shed_half"][0], d["shed_half"][1])]).mesh(paint)
	home.position = Vector3(at.x, rules.ground(at), at.y)
	home.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(home)
	_body = Node3D.new()
	add_child(_body)
	is_doing = Worker.new()
	_hull = part(Look.model(&"robot_hull", hull).mesh(paint), _body)
	_crate = Node3D.new()
	_crate.position = HINGE
	_body.add_child(_crate)
	var crate_box := part(Look.model(&"robot_crate", box).mesh(paint), _crate)
	crate_box.position = -HINGE
	var two := Shapes.new()
	for side: float in [-1.0, 1.0]:
		two.pipe(Vector3(side * 0.13, 0, 0), Vector3(side * 0.13, 1, 0), 0.022, 0.022, 6, Color("c9c2b4"))
	_posts = part(Look.shape(&"robot_posts", two).mesh(paint), _body)
	_posts.position = Vector3(0, 0.34, 0.27)
	_head = Node3D.new()
	_body.add_child(_head)
	part(Look.model(&"robot_head", head).mesh(paint), _head)
	_eyes = part(Look.model(&"robot_eyes", eyes, [false]).mesh(paint), _head)
	_lids = part(Look.model(&"robot_lids", lids).mesh(paint), _head)
	var light := Shapes.new()
	light.lump(LAMP, Vector3(0.042, 0.042, 0.042), 8, 6, Color.WHITE)
	_lamp_paint = StandardMaterial3D.new()
	_lamp_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lamp = part(light.mesh(_lamp_paint), _head)
	_wheels = []
	var round: Mesh = Look.model(&"robot_wheel", wheel).mesh(paint)
	for w: Vector3 in WHEELS:
		var m := part(round, _body)
		m.position = w
		_wheels.append(m)
	_reel = part(Look.model(&"robot_reel", reel).mesh(paint), _body)
	_reel.position = REEL
	var all := Shapes.new()
	for piece: Array in [[Look.model(&"robot_hull", hull), Vector3.ZERO], [Look.model(&"robot_crate", box), Vector3.ZERO], [Look.model(&"robot_reel", reel), REEL]] + WHEELS.map(func(w: Vector3) -> Array: return [Look.model(&"robot_wheel", wheel), w]):
		all.join(piece[0], piece[1])
	_one = all.mesh(paint)
	all = Shapes.new()
	for piece: Array in [[Look.model(&"robot_hull", hull), Vector3.ZERO], [Look.model(&"robot_crate", box), Vector3.ZERO], [Look.model(&"robot_reel", reel), REEL], [Look.model(&"robot_head", head), Vector3.ZERO], [Look.model(&"robot_eyes", eyes.bind(true), [true]), Vector3.ZERO]]:
		all.join(piece[0], piece[1])
	for w: Vector3 in WHEELS:
		plain_wheel(all, w, WHEEL, 0.054, Farm.CREAM)
	_afar = all.mesh(paint)
	_whole = part(_one, _body)
	_fine = [_hull, crate_box, _reel]
	_fine.append_array(_wheels)
	var cob := Shapes.new()
	cob.of("cob")                                     # (the one with every kernel is for the machine's sign: fourteen of those were as much as a small field)
	cob.lump(Vector3.ZERO, Vector3(0.033, 0.147, 0.033), 8, 6, Color("ffcf3f"))
	cob.of("leaf")
	for i in 3:
		var a := i * TAU / 3.0 + 0.4
		cob.leaf(Vector3(cos(a) * 0.012, -0.140, sin(a) * 0.012), Vector3(cos(a), 5.0, sin(a)).normalized(), 0.125, 0.036, 0.0, 0.0, 2, Color("7fa945"), Color("a9c863"))
	_cobs = MultiMesh.new()
	_cobs.transform_format = MultiMesh.TRANSFORM_3D
	_cobs.mesh = Look.shape(&"cob_carried", cob).mesh(paint)
	_cobs.instance_count = COBS
	cobs_lie = []
	for i in COBS:                                                                               # they lie as they fell, in three layers
		var layer := i / 5
		var h := hash(i * 31 + 7)
		var place := Vector3(((i % 5) - 2.0) * 0.058 + ((h & 15) - 7.5) * 0.002, 0.415 + layer * 0.060, 0.24 + (((h >> 4) & 15) - 7.5) * 0.003)
		cobs_lie.append(Transform3D(Basis(Vector3.UP, ((h >> 8) & 63) / 63.0 * 0.2 - 0.1) * Basis(Vector3.RIGHT, PI * 0.5 + (((h >> 14) & 15) - 7.5) * 0.03), place))
		_cobs.set_instance_transform(i, cobs_lie[i])
	_cobs.visible_instance_count = 0
	_load = MultiMeshInstance3D.new()
	_load.multimesh = _cobs
	_load.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_load.position = -HINGE
	_crate.add_child(_load)
	_tag = tag(int(d["cents"]), paint)                                                            # beside the way in: on the left, where no hand covers it
	_tag.position = Vector3(at.x + 0.80, rules.ground(at), at.y - float(d["shed_half"][1]) - 0.22)
	add_child(_tag)
	_laden = -1
	resync()

## A wooden tag on a post with a price, looking north. The other robot has the same.
static func tag(cents: int, paint: Material) -> Node3D:
	var out := Node3D.new()
	var post := Shapes.new()
	post.of("wood")
	post.box(Vector3(0, 0.42, 0.05), Vector3(0.07, 0.84, 0.07), Farm.BEAM.lightened(0.10))
	post.block(Vector3(0, 0.86, 0.02), Vector3(0.72, 0.34, 0.04), Color("d9b98a"), 0.02)
	post.block(Vector3(0, 0.86, 0.035), Vector3(0.80, 0.42, 0.02), Color("8a5a32"), 0.02)
	part(post.mesh(paint), out)
	var says := Label3D.new()
	says.name = "price"
	says.text = preload("res://src/view/hud.gd").money(cents)
	says.font_size = 84
	says.outline_size = 26
	says.pixel_size = 0.0034
	says.outline_modulate = Look.c(&"sign.edge")
	says.rotation.y = PI
	says.position = Vector3(0, 0.86, -0.012)
	out.add_child(says)
	return out

## Bright, and breathing, when there is the money for it.
static func price(on: Node3D, rules: RefCounted, id: String) -> void:
	var can: bool = rules.cents >= int(rules.data[id]["cents"])
	var says: Label3D = on.get_node("price")
	says.modulate = Look.c(&"sign.can") if can else Look.c(&"sign.robot_cannot")
	says.scale = Vector3.ONE * (1.0 + (0.05 * sin(rules.tick * 0.09) if can else 0.0))

static func part(mesh: Mesh, parent: Node) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 110.0                    # a robot is half a metre high: from there it is a point or two
	parent.add_child(m)
	return m

func resync() -> void:
	is_doing.resync(_rules)
	show_tick()
	_was = _is
	look(1.0)

## Where it stands, and how: upright on the ground there, with its face where it looks.
func _stands() -> Transform3D:
	var at: Vector2 = _rules.shed_at()
	var yaw := 0.0
	if _rules.bot != null:
		at = _rules.bot.at
		yaw = _rules.bot.yaw
	var up: Vector3 = _rules.plan.normal(at)
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := ahead.cross(up).normalized()
	return Transform3D(Basis(right, up, right.cross(up)), Vector3(at.x, _rules.ground(at) + (0.05 if at.distance_to(_rules.shed_at()) < 0.95 else 0.0), at.y))

## What is small on it is there for an eye that is near: the player's, or on the title the one that goes about the farm. Says whether it is near.
func seen_from(eye: Vector2) -> bool:
	var close: bool = Vector2(_is.origin.x, _is.origin.z).distance_to(eye) <= NEAR
	var in_one: bool = not Vector2(_is.origin.x, _is.origin.z).distance_to(eye) <= IN_ONE and is_doing.tips <= 0.0
	for n: Node3D in _fine:
		n.visible = not in_one
	_whole.visible = in_one
	_head.visible = close or not in_one
	var looks := _one if close else _afar
	if _whole.mesh != looks:
		_whole.mesh = looks
	_lamp.visible = close
	var asleep: bool = is_doing.doing in ["asleep", "rests"]
	_eyes.visible = close and not asleep
	_lids.visible = close and asleep
	_load.visible = close and _laden > 0
	return close

func show_tick() -> void:
	_was = _is
	_is = _stands()
	if _is.origin.distance_to(_was.origin) > 1.0:                  # a farm was read, or begun: it did not drive there
		_was = _is
	is_doing.take(_rules)
	var b: RefCounted = _rules.bot
	var far: bool = not seen_from(_rules.place())
	_tag.visible = b == null
	if b == null and not far:
		price(_tag, _rules, "robot")
	if far:
		return
	var doing: String = is_doing.doing
	var tick: int = _rules.tick
	var asleep: bool = doing in ["asleep", "rests"]
	var blinks: bool = not asleep and tick % BLINK < 7
	_eyes.visible = not asleep and not blinks
	_lids.visible = not _eyes.visible
	_lamp_paint.albedo_color = lamp(doing) if doing != "waits" or tick % 60 < 36 else Look.c(&"lamp.dark")
	# the head: down while it sleeps, about while it waits, a little to the plant while it cuts
	var turned := 0.0
	var nods := 0.0
	match doing:
		"asleep", "rests":
			nods = -0.20 + 0.02 * sin(tick * 0.035)
		"idle", "waits":
			turned = 0.55 * sin(tick * 0.021) * smoothstep(0.2, 0.7, absf(sin(tick * 0.0105)))
		"cuts":
			nods = -0.10 + 0.05 * sin(tick * 0.55)
		"carries":
			nods = 0.06
	_head.basis = Basis(Vector3.UP, turned) * Basis(Vector3.RIGHT, nods)
	for i in _wheels.size():                                                                     # they roll as far as it goes, and the two in front turn where it turns
		_wheels[i].basis = Basis(Vector3.UP, is_doing.steers * 0.42 if WHEELS[i].z < 0.0 else 0.0) * Basis(Vector3.RIGHT, -is_doing.rolled / WHEEL)
	_reel.basis = Basis(Vector3.RIGHT, -is_doing.turned)
	var dropped: int = is_doing.ago("loads")
	var up := smoothstep(0.0, 0.75, is_doing.tips)
	_crate.transform = Transform3D(Basis(Vector3.RIGHT, -0.42 * smoothstep(0.4, 1.0, is_doing.tips)), HINGE + LIFTS * up - Vector3(0, 0.016 * exp(-dropped / 3.0), 0))
	_posts.visible = up > 0.0 and not far
	_posts.scale.y = maxf(0.01, 0.42 * up)
	var share: int = 0 if b == null or b.cargo == 0 else clampi(ceili(float(b.cargo) / _rules.value("robot.carry") * COBS), 1, COBS)
	if share != _laden:
		_laden = share
		_cobs.visible_instance_count = share
	_load.visible = share > 0 and not far
	cobs_seen = share

## Between two ticks, and with a little spring in it: it shakes as it drives, sits back when it sets off and dips when it brakes, leans out of a turn, nods
## when its blades go through a stalk and hops when it wakes or is full. A picture only: where it stands is the rules'.
func look(part: float) -> void:
	var t := _was.interpolate_with(_is, part)
	if is_doing.here:
		var now: float = _rules.tick + part
		var shakes := minf(1.0, is_doing.goes * 2.5)
		var nods := exp(-(is_doing.ago("cuts") + part) / 5.0)
		var hop := 0.0
		for row: Array in [["wakes", 20.0, 0.06], ["full", 14.0, 0.035]]:
			var h: float = (is_doing.ago(row[0]) + part) / float(row[1])
			hop += float(row[2]) * sin(PI * h) if h < 1.0 else 0.0
		t = t * Transform3D(Basis(Vector3.BACK, 0.012 * shakes * sin(now * 0.7) - 0.05 * is_doing.steers * shakes) * Basis(Vector3.RIGHT, 0.05 * is_doing.leans - 0.06 * nods), Vector3(0, 0.008 * shakes * absf(sin(now * 0.45)) + hop, 0))
	_body.transform = t

## Where its corn goes: into the crate.
func crate() -> Vector3:
	return _is * (_crate.transform * (Vector3(0, 0.62, 0.24) - HINGE))
