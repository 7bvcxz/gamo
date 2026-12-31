extends Node3D
## Corn that lies on the ground (#279): what a rake and a rocket cut, until somebody picks it up. A corn has one place to lie, by its plant's number, always
## the same; how it falls there and how it goes into the bag is worked out from the tick at which that began (world_view.gd, _show_cobs).
##
## Thousands may lie: they are drawn in squares of SIDE cells, a mesh each, and only the squares about the player are there. One that comes or goes is
## one instance written, whatever else lies.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const SIDE := 16                           # cells along one side of a square
const WHOLE_WITHIN := 5.0                  # metres to a square in which its corn is drawn whole; beyond it a few triangles
const CROWD := Vector2i(16, 26)            # where more than 26 lie in a square they are drawn a little simpler, until fewer than 16 are left: a rocket leaves sixty-nine (#287)
const SEEN := 44.0                         # and from which it is not drawn: there it is as high as two dots
const GIVEN_UP := 54.0                     # and from which its mesh is given up
const BIG := 1.25                          # how much larger than on the plant: it is looked down on from the height of a man
const THICK := 0.06                        # metres from its middle to its side, and
const UNDER := -0.055                      # to the ground it lies on

var _field: RefCounted = null
var _squares: Dictionary = {}              # number -> {box, ids: what lies in it, in the order in which it is drawn, at: {id: its place in that}, node or null}
var _shown := 0                            # how many the squares have
var _eye := Vector2.INF
var _whole: Mesh = null
var _many: Mesh = null
var _far: Mesh = null

func build(field: RefCounted, paint: Material) -> void:
	_field = field
	_whole = cob_mesh(paint)
	_many = cob_mesh(paint, true, true)
	var s := Shapes.new()
	s.lump(Vector3.ZERO, Vector3(THICK, 0.17, THICK), 4, 3, Color("ffd34d"))
	s.tri(Vector3(0.0, -0.10, 0.0), Vector3(0.09, -0.24, 0.02), Vector3(-0.09, -0.24, 0.02), Color("86b64c"), Vector3.BACK)
	_far = Look.shape(&"cob_far", s).mesh(paint)
	resync()

## A corn with its husk open, along y; what is under it when it lies is on its -z side, and there is a dark spot for its shadow.
static func cob_mesh(paint: Material, crowd := false, lies := true) -> Mesh:      # `crowd`: one of very many. One that flies has no shade under it
	var s := Shapes.new()
	s.of("cob")
	s.lump(Vector3.ZERO, Vector3(THICK, 0.17, THICK), 6 if crowd else 10, 4 if crowd else 7, Color("ffcf3f"))
	s.of("leaf")
	for i in 3:                                       # the husk, opened like a hand behind it
		var side := (i - 1) * 0.95
		s.leaf(Vector3(sin(side) * 0.02, -0.12, -0.01), Vector3(sin(side), -cos(side), 0.12).normalized(), 0.17, 0.075, 0.03, 0.0, 1 if crowd else 2, Color("5f9a3a"), Color("a6d35f"))
	s.of("plain")
	var round := 6 if crowd else 10
	for i in round if lies or not crowd else 0:
		var a := TAU * i / round
		var b := TAU * (i + 1) / round
		s.tri(Vector3(0.012, -0.01, UNDER), Vector3(0.012 + cos(a) * 0.088, sin(a) * 0.205 - 0.01, UNDER), Vector3(0.012 + cos(b) * 0.088, sin(b) * 0.205 - 0.01, UNDER), Color("9a7a41"), Vector3.BACK)
	return Look.shape(&"cob", s, [crowd, lies]).mesh(paint)

## Where the corn of a plant lies: beside its stub, on its side, along the ground as the ground lies there.
static func rest(field: RefCounted, id: int) -> Transform3D:
	var h := hash(id * 53 + 7)
	var at: Vector2 = field.centre(id) + Vector2.from_angle(TAU * (h & 255) / 256.0) * 0.22
	var up: Vector3 = field.land.normal(at) if field.land != null else Vector3.UP
	var flat := Vector2.from_angle(TAU * ((h >> 8) & 255) / 256.0)
	var along := Vector3(flat.x, 0.0, flat.y)
	along = (along - up * along.dot(up)).normalized()
	return Transform3D(Basis(along.cross(up), along, up) * Basis.from_scale(Vector3.ONE * BIG), Vector3(at.x, field.high(at), at.y) + up * THICK * BIG)

## On its way down, `t` from 0 to 1, from where it hung on the plant: up a little (`hard`: a burst throws it high), down, and twice up again.
static func fall(field: RefCounted, id: int, hung: Vector3, t: float, hard := 0.0) -> Transform3D:
	var end := rest(field, id)
	var down := 0.50 + 0.14 * hard                    # the part of the time after which it first meets the ground
	var high := 0.0
	if t < down:
		var u := t / down
		high = (hung.y - end.origin.y) * (1.0 - u * u) + (0.7 + 6.0 * hard) * u * (1.0 - u)
	elif t < 0.84:
		var u := (t - down) / (0.84 - down)
		high = 0.95 * u * (1.0 - u)
	else:
		var u := (t - 0.84) / 0.16
		high = 0.22 * u * (1.0 - u)
	var on := 1.0 - (1.0 - t) * (1.0 - t)
	var h := hash(id * 37 + 5)
	var axis := Vector3((h & 255) - 127.4, ((h >> 8) & 255) - 127.4, ((h >> 16) & 255) - 127.4).normalized()
	var turns := pow(1.0 - minf(1.0, t / 0.9), 1.6) * (4.0 + (h >> 24 & 3) + 5.0 * hard)
	return Transform3D(Basis(axis, turns) * end.basis, Vector3(lerpf(hung.x, end.origin.x, on), end.origin.y + high, lerpf(hung.z, end.origin.z, on)))

func _square(id: int) -> int:
	return id / _field.grid / SIDE * 1000 + id % _field.grid / SIDE

## All of it anew from the table: after a save was read.
func resync() -> void:
	for n in _squares:
		if _squares[n]["node"] != null:
			(_squares[n]["node"] as Node).queue_free()
	_squares = {}
	_shown = 0
	if _field.lying > 0:
		var id: int = _field.lies.find(1)
		while id >= 0:
			_add(id)
			id = _field.lies.find(1, id + 1)
	_eye = Vector2.INF

func _add(id: int) -> void:
	var n := _square(id)
	if not _squares.has(n):
		var corner: Vector2 = Vector2(id % _field.grid / SIDE * SIDE - _field.grid / 2, id / _field.grid / SIDE * SIDE - _field.grid / 2) * _field.cell
		_squares[n] = {"box": Rect2(corner, Vector2.ONE * SIDE * _field.cell), "ids": PackedInt32Array(), "at": {}, "node": null, "near": false}
		_eye = Vector2.INF                              # it may be one that is near
	var s: Dictionary = _squares[n]
	if s["at"].has(id):
		return
	s["at"][id] = s["ids"].size()
	s["ids"].append(id)
	_shown += 1
	if s["node"] != null:
		var many: MultiMesh = s["node"].multimesh
		many.set_instance_transform(s["ids"].size() - 1, rest(_field, id))
		many.visible_instance_count = s["ids"].size()
		_look(s)

## One is gone: the last of its square takes its place.
func _lose(id: int) -> void:
	var s: Dictionary = _squares.get(_square(id), {})
	if s.is_empty() or not s["at"].has(id):
		return
	var i: int = s["at"][id]
	var ids: PackedInt32Array = s["ids"]
	var last := ids[ids.size() - 1]
	ids[i] = last
	ids.resize(ids.size() - 1)
	s["ids"] = ids
	s["at"][last] = i
	s["at"].erase(id)
	_shown -= 1
	if s["node"] != null:
		var many: MultiMesh = s["node"].multimesh
		if last != id:
			many.set_instance_transform(i, rest(_field, last))
		many.visible_instance_count = ids.size()
		_look(s)

## The shape of all that lies in a square, by how near it is and how many they are.
func _look(s: Dictionary) -> void:
	var many: MultiMesh = s["node"].multimesh
	var mesh := _far
	if s["near"]:
		mesh = _many if s["ids"].size() > CROWD.y or many.mesh == _many and s["ids"].size() >= CROWD.x else _whole
	if many.mesh != mesh:
		many.mesh = mesh

## What the rules told since the last tick: what came down, and what was picked up.
func told(n: Dictionary) -> void:
	if n["kind"] == "lies":
		for id: int in n["plants"]:
			if _field.lies[id] != 0:                   # (several ticks may be shown at once, and it is in the bag by now)
				_add(id)
	elif n["kind"] == "picked":
		_lose(int(n["plant"]))

func show_tick(eye: Vector2) -> void:
	if _shown != _field.lying:                      # more was told than the news hold: from the table
		resync()
	if _squares.is_empty() or eye.distance_to(_eye) < 0.5:
		return
	_eye = eye
	for n: int in _squares.keys():
		var s: Dictionary = _squares[n]
		var away := eye.distance_to(eye.clamp(s["box"].position, s["box"].end))
		if s["ids"].is_empty() or away > GIVEN_UP:
			if s["node"] != null:
				(s["node"] as Node).queue_free()
				s["node"] = null
			if s["ids"].is_empty():
				_squares.erase(n)
			continue
		if away < SEEN and s["node"] == null:
			s["node"] = _make(s)
		if s["node"] != null:
			(s["node"] as Node3D).visible = away < SEEN
			s["near"] = away < WHOLE_WITHIN
			_look(s)

func _make(s: Dictionary) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _far
	many.instance_count = SIDE * SIDE
	var low := INF
	var top := -INF
	for i in s["ids"].size():
		many.set_instance_transform(i, rest(_field, s["ids"][i]))
	for x in 5:
		for z in 5:
			var h: float = _field.high(s["box"].position + s["box"].size * Vector2(x, z) / 4.0)
			low = minf(low, h)
			top = maxf(top, h)
	many.visible_instance_count = s["ids"].size()
	many.custom_aabb = AABB(Vector3(s["box"].position.x - 0.3, low - 0.8, s["box"].position.y - 0.3), Vector3(s["box"].size.x + 0.6, top - low + 1.6, s["box"].size.y + 0.6))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## What the picture has: how many lie in all its squares, how many in those that are there, and how many squares are. For tests and the Studio.
func drawn() -> Dictionary:
	var out := {"lie": _shown, "seen": 0, "squares": 0}
	for n in _squares:
		if _squares[n]["node"] != null and _squares[n]["node"].visible:
			out["seen"] += _squares[n]["ids"].size()
			out["squares"] += 1
	return out
