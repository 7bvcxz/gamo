extends Node3D
## The delivery robot (#284), as the rules have it: nothing here decides anything. It is no second harvester: slim and red, on two large wheels, a bow at
## its neck, and its striped bucket stands on its head, where the popcorn in it is seen from every side. Its neck grows until the bucket is as high as the
## machine's tray or the stall's counter. Until it is bought it sleeps in its place beside the machine with its price next to it.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const Worker := preload("res://src/view/worker.gd")
const Other := preload("res://src/view/robot_view.gd")      # whose face, lamp colours and price tag it has
const WHEEL := 0.16                        # metres: a wheel's radius
const NECK := Vector3(0, 0.46, 0.02)       # where the neck comes out of the body
const GROWS := 0.36                        # metres by which it does
const FACE := Vector3(0, 0.17, 0.10)       # from the harvester's eyes to its own
const RIM := 1.03                          # how high the bucket's brim is
const PIECES := 18                         # popcorn that is seen in the bucket when it is full
static var RED: Color:
	get: return Look.paint(&"porter.red", Color("d9503f"))
static var PALE: Color:
	get: return Look.paint(&"porter.pale", Color("fff1d6"))
static var DARK: Color:
	get: return Look.paint(&"porter.dark", Color("2c3338"))

var _rules: RefCounted = null
var _body: Node3D = null
var _top: Node3D = null                    # the head with the bucket: it goes up, and bows
var _neck: MeshInstance3D = null
var _eyes: MeshInstance3D = null
var _lids: MeshInstance3D = null
var _whole: MeshInstance3D = null
var _fine: Array[Node3D] = []
var _lamp: MeshInstance3D = null
var _lamp_paint: StandardMaterial3D = null
var _wheels: MeshInstance3D = null
var _heap: MultiMesh = null
var _load: MultiMeshInstance3D = null
var _tag: Node3D = null
var is_doing: RefCounted = null            # worker.gd, as the other one has
var _was := Transform3D.IDENTITY
var _is := Transform3D.IDENTITY
var _up_was := 0.0
var _up := 0.0                             # how far the neck has grown, 0 to 1
var _bow_was := 0.0
var _bow := 0.0                            # and how far it bows over the counter
var seen := 0                              # popcorn that is drawn in the bucket: for a test

static func body() -> RefCounted:
	var s := Shapes.new()
	s.of("enamel")
	s.lump(Vector3(0, 0.33, 0.02), Vector3(0.215, 0.205, 0.20), 22, 14, RED)
	s.lump(Vector3(0, 0.315, -0.105), Vector3(0.140, 0.140, 0.110), 18, 12, PALE)                # an apron
	s.of("metal")
	s.bar(Vector3(-0.20, WHEEL, 0.03), Vector3(0.20, WHEEL, 0.03), 0.035, 0.035, 12, DARK)          # the axle
	s.lump(Vector3(0, 0.055, 0.20), Vector3(0.05, 0.055, 0.05), 8, 6, DARK)                        # the small wheel behind
	s.pipe(Vector3(0, 0.10, 0.19), Vector3(0, 0.22, 0.12), 0.022, 0.030, 6, DARK)
	s.of("cloth")
	for side: float in [-1.0, 1.0]:
		s.lump(Vector3(side * 0.048, 0.475, -0.150), Vector3(0.048, 0.034, 0.022), 12, 8, Color("ffcf3f"))      # a bow
		s.lump(Vector3(side * 0.225, 0.40, 0.0), Vector3(0.045, 0.055, 0.055), 12, 8, RED.darkened(0.12))
	s.lump(Vector3(0, 0.475, -0.158), Vector3(0.017, 0.020, 0.020), 6, 4, Color("e6a817"))
	return s

## The head and the bucket on it. Their middle is where the neck ends.
static func top() -> RefCounted:
	var s := Shapes.new()
	s.of("enamel")
	s.lump(Vector3(0, 0.64, 0.0), Vector3(0.205, 0.150, 0.165), 22, 14, RED)
	s.lump(Vector3(0, 0.632, -0.090), Vector3(0.160, 0.098, 0.096), 18, 12, PALE)
	for side: float in [-1.0, 1.0]:
		s.lump(Vector3(side * 0.112, 0.600, -0.152), Vector3(0.024, 0.016, 0.012), 6, 4, Color("f2a08e"))      # its cheeks
		s.bar(Vector3(side * 0.190, 0.65, 0.0), Vector3(side * 0.232, 0.65, 0.0), 0.040, 0.034, 14, Color("ffcf3f"))
	s.of("plain")
	var stripes := 16
	for i in stripes:                                                                            # the bucket: wider above, red and white by turns
		var a := TAU * i / stripes
		var b := TAU * (i + 1) / stripes
		var tone := RED if i % 2 == 0 else Color("fffaf0")
		var low_a := Vector3(cos(a) * 0.150, 0.775, sin(a) * 0.150)
		var low_b := Vector3(cos(b) * 0.150, 0.775, sin(b) * 0.150)
		var top_a := Vector3(cos(a) * 0.205, RIM, sin(a) * 0.205)
		var top_b := Vector3(cos(b) * 0.205, RIM, sin(b) * 0.205)
		var out := Vector3(cos((a + b) * 0.5), -0.2, sin((a + b) * 0.5)).normalized()
		s.quad(low_a, low_b, top_b, top_a, tone, out)
		s.quad(low_a * Vector3(0.93, 1, 0.93), low_b * Vector3(0.93, 1, 0.93), top_b * Vector3(0.93, 1, 0.93), top_a * Vector3(0.93, 1, 0.93), Color("e9d9b8"), -out)
		s.bar(top_a, top_b, 0.011, 0.011, 5, Color("fffaf0"))
	s.bar(Vector3(0, 0.775, 0), Vector3(0, 0.79, 0), 0.150, 0.150, 16, Color("e9d9b8"))
	return s

static func wheels() -> RefCounted:
	var s := Shapes.new()
	s.of("rubber")
	for side: float in [-1.0, 1.0]:
		s.of("rubber")
		s.bar(Vector3(side * 0.243, 0, 0), Vector3(side * 0.292, 0, 0), WHEEL, WHEEL, 22, DARK)
		s.pipe(Vector3(side * 0.292, 0, 0), Vector3(side * 0.304, 0, 0), WHEEL, WHEEL - 0.020, 22, DARK.lightened(0.06))
		s.pipe(Vector3(side * 0.304, 0, 0), Vector3(side * 0.300, 0, 0), WHEEL - 0.020, 0.10, 22, DARK.darkened(0.1))
		s.of("enamel")
		s.bar(Vector3(side * 0.300, 0, 0), Vector3(side * 0.312, 0, 0), 0.105, 0.095, 18, Color("ffcf3f"))
		for i in 5:                                                                              # spokes, so that it is seen to roll
			var turn := Basis(Vector3.RIGHT, TAU * i / 5.0)
			s.box(Vector3(side * 0.314, 0, 0) + turn * Vector3(0, 0.055, 0), Vector3(0.008, 0.085, 0.022), RED, turn)
	return s

func build(rules: RefCounted, paint: Material) -> void:
	_rules = rules
	is_doing = Worker.new()
	is_doing.kind = "porter"
	_body = Node3D.new()
	add_child(_body)
	var hull := Other.part(Look.model(&"porter_body", body).mesh(paint), _body)
	_wheels = Other.part(Look.model(&"porter_wheels", wheels).mesh(paint), _body)
	_wheels.position = Vector3(0, WHEEL, 0.03)
	var pipe := Shapes.new()
	pipe.of("metal")
	pipe.pipe(Vector3.ZERO, Vector3(0, 1, 0), 0.042, 0.042, 14, Color("c9c2b4"))
	_neck = Other.part(Look.shape(&"porter_neck", pipe).mesh(paint), _body)
	_neck.position = NECK
	_neck.scale.y = 0.10
	_top = Node3D.new()
	_body.add_child(_top)
	Other.part(Look.model(&"porter_top", top).mesh(paint), _top)
	_eyes = Other.part(Look.model(&"robot_eyes", Other.eyes, [false]).mesh(paint), _top)
	_eyes.position = FACE
	_lids = Other.part(Look.model(&"robot_lids", Other.lids).mesh(paint), _top)
	_lids.position = FACE
	_lamp_paint = StandardMaterial3D.new()
	_lamp_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var light := Shapes.new()                                                                    # its lamp: a button on the apron, for the head has the bucket
	light.lump(Vector3(0, 0.355, -0.205), Vector3(0.036, 0.036, 0.020), 8, 6, Color.WHITE)
	_lamp = Other.part(light.mesh(_lamp_paint), _body)
	var all := Shapes.new()                                                                      # all of it in one piece, for an eye that is not near
	for piece: Array in [[Look.model(&"porter_body", body), Vector3.ZERO], [Look.model(&"porter_top", top), Vector3.ZERO], [Look.model(&"robot_eyes", Other.eyes.bind(true), [true]), FACE]]:
		all.join(piece[0], piece[1])
	for side: float in [-1.0, 1.0]:
		Other.plain_wheel(all, _wheels.position + Vector3(side * 0.274, 0, 0), WHEEL, 0.030, Color("ffcf3f"))
	_whole = Other.part(all.mesh(paint), _body)
	_fine = [hull, _wheels, _neck, _top]
	var one := Shapes.new()
	Farm.popcorn(one, Vector3.ZERO, 0.092)
	_heap = MultiMesh.new()
	_heap.transform_format = MultiMesh.TRANSFORM_3D
	_heap.mesh = Look.shape(&"popcorn", one, [false]).mesh(Shapes.bright())
	_heap.instance_count = PIECES
	for i in PIECES:                                                                             # a layer in the bucket, one at the brim and a small one on top
		var layer := 0 if i < 8 else (1 if i < 14 else 2)
		var nth: int = i - [0, 8, 14][layer]
		var ring: float = [0.070, 0.100, 0.052][layer]
		var a: float = nth * TAU / [8, 6, 4][layer] + layer * 0.5
		var h := hash(i * 17 + 3)
		_heap.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a * 1.7) * Basis(Vector3.RIGHT, (h & 15) * 0.1), Vector3(cos(a) * ring, [0.945, 1.03, 1.095][layer] + ((h >> 4) & 7) * 0.003, sin(a) * ring)))
	_heap.visible_instance_count = 0
	_load = MultiMeshInstance3D.new()
	_load.multimesh = _heap
	_load.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_top.add_child(_load)
	var at: Vector2 = rules.porter_at()
	_tag = Other.tag(int(rules.data["porter"]["cents"]), paint)
	_tag.position = Vector3(at.x - 0.78, rules.ground(at), at.y + 0.18)
	_tag.rotation.y = PI                                                                          # (the harvester's tag looks north, and this one to the house)
	add_child(_tag)
	resync()

func resync() -> void:
	is_doing.resync(_rules)
	show_tick()
	_was = _is
	_up_was = _up
	_bow_was = _bow
	look(1.0)

func _stands() -> Transform3D:
	var b: RefCounted = _rules.porter_bot
	var at: Vector2 = _rules.porter_at() if b == null else b.at
	var yaw: float = PI if b == null else b.yaw
	var up: Vector3 = _rules.plan.normal(at)
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := ahead.cross(up).normalized()
	return Transform3D(Basis(right, up, right.cross(up)), Vector3(at.x, _rules.ground(at), at.y))

## As the other robot's (robot_view.gd): what is small on it, for an eye that is near.
func seen_from(eye: Vector2) -> bool:
	var close: bool = Vector2(_is.origin.x, _is.origin.z).distance_to(eye) <= Other.NEAR
	var asleep: bool = is_doing.doing in ["asleep", "rests"]
	_lamp.visible = close
	_eyes.visible = close and not asleep
	_lids.visible = close and asleep
	_load.visible = close and seen > 0
	_whole.visible = not close and _up <= 0.0 and _bow <= 0.0      # its bucket may be up to be filled: then it is not the shape that was made in one
	for n: Node3D in _fine:
		n.visible = not _whole.visible
	return close

func show_tick() -> void:
	visible = _rules.porter_here()
	_was = _is
	_is = _stands()
	if _is.origin.distance_to(_was.origin) > 1.0:                  # a farm was read, or begun: it did not drive there
		_was = _is
	is_doing.take(_rules)
	if not visible:
		return
	var b: RefCounted = _rules.porter_bot
	var far: bool = not seen_from(_rules.place())
	_tag.visible = b == null
	if b == null and not far:
		Other.price(_tag, _rules, "porter")
	var doing: String = is_doing.doing
	var tick: int = _rules.tick
	_up_was = _up
	_up = smoothstep(0.0, 1.0, is_doing.tips)
	_bow_was = _bow
	_bow = move_toward(_bow, 1.0 if doing == "sells" and _up > 0.9 else 0.0, 0.07)
	if far:
		return
	var asleep: bool = doing in ["asleep", "rests"]
	_eyes.visible = not asleep and (tick + 70) % Other.BLINK >= 7
	_lids.visible = not _eyes.visible
	_lamp_paint.albedo_color = Other.lamp(doing) if doing != "blocked" or tick % 40 < 24 else Look.c(&"lamp.dark")
	_wheels.basis = Basis(Vector3.RIGHT, -is_doing.rolled / WHEEL)
	var share: int = 0 if b == null or b.cargo == 0 else clampi(ceili(float(b.cargo) / _rules.value("porter.carry") * PIECES), 1, PIECES)
	if share != seen:
		seen = share
		_heap.visible_instance_count = share
	_load.visible = share > 0 and not far

## Between two ticks. It stands on two wheels, so it leans into its way as it sets off and back when it brakes; it shakes its head when somebody is in its
## way, looks about while it waits, and hops when it wakes or its bucket is full.
func look(part: float) -> void:
	var t := _was.interpolate_with(_is, part)
	var now: float = _rules.tick + part
	var turned := 0.0
	var nods := 0.0
	if is_doing.here:
		var rolls := minf(1.0, is_doing.goes * 2.5)
		var hop := 0.0
		for row: Array in [["wakes", 22.0, 0.07], ["full", 16.0, 0.05]]:
			var h: float = (is_doing.ago(row[0]) + part) / float(row[1])
			hop += float(row[2]) * sin(PI * h) if h < 1.0 else 0.0
		t = t * Transform3D(Basis(Vector3.BACK, 0.02 * rolls * sin(now * 0.33) + 0.06 * is_doing.steers * rolls) * Basis(Vector3.RIGHT, -0.10 * is_doing.leans - 0.05 * is_doing.goes), Vector3(0, 0.010 * rolls * absf(sin(now * 0.3)) + hop, 0))
	match is_doing.doing:
		"asleep", "rests":
			nods = -0.16 + 0.02 * sin(now * 0.035)
		"idle", "waits":
			turned = 0.5 * sin(now * 0.019) * smoothstep(0.2, 0.7, absf(sin(now * 0.0095)))
		"blocked":
			turned = 0.28 * sin(now * 0.28)
	_body.transform = t
	var up := lerpf(_up_was, _up, part) * GROWS
	nods -= 0.62 * lerpf(_bow_was, _bow, part)
	var pivot := Vector3(0, 0.52, 0.0)
	_top.transform = Transform3D(Basis(Vector3.UP, turned) * Basis(Vector3.RIGHT, nods), pivot + Vector3(0, up, 0)) * Transform3D(Basis.IDENTITY, -pivot)
	_neck.scale.y = 0.10 + up

## Where its popcorn goes in, and comes out.
func bucket() -> Vector3:
	return _is * (_top.transform * Vector3(0, RIM + 0.08, 0))
