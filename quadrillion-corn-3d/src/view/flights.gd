extends Node3D
## What flies: popcorn out of the gun, the dummies it is shot at, the rocket on its way, and where it lands. All of it follows from the rules' state and
## news and the tick, as everything else that is seen. Every kind of piece has a fixed number of places: nothing here grows with what is fired.

const Shapes := preload("res://src/view/shapes.gd")
const World := preload("res://src/view/world_view.gd")
const MOST_SHOTS := 24                     # popcorn in flight and popcorn that has just hit something
const MOST_PUFFS := 110                    # white puffs: the rocket's trail and its burst
const TRAIL := 26                          # ticks a puff of the trail stays
const BURST := 48                          # ticks the burst lasts
const WOBBLE := 70.0                       # ticks a dummy rocks
var _rules: RefCounted = null
var _shots: MultiMesh = null
var _puffs: MultiMesh = null
var _rocket: MeshInstance3D = null
var _flash: MeshInstance3D = null
var _wave: MeshInstance3D = null
var _frame: MeshInstance3D = null          # round the plants the rocket would strike
var _dummies: Dictionary = {}              # id -> node
var shake := 0.0                           # how much the burst shakes the picture now

func build(rules: RefCounted, paint: Material, many: Callable) -> void:
	_rules = rules
	var pop := Shapes.new()
	World.popcorn_piece(pop, Vector3.ZERO, 0.075)
	_shots = many.call(pop.mesh(Shapes.bright()), MOST_SHOTS)
	var puff := Shapes.new()
	World.popcorn_piece(puff, Vector3.ZERO, 0.16)
	_puffs = many.call(puff.mesh(Shapes.bright()), MOST_PUFFS)
	var cob := Shapes.new()                           # a corncob with its leaves for fins, nose to -z
	cob.lump(Vector3(0, 0, -0.10), Vector3(0.10, 0.10, 0.30), 10, 8, Color("ffcf3f"))
	for i in 5:
		var a := TAU * i / 5.0
		cob.leaf(Vector3(cos(a) * 0.05, sin(a) * 0.05, 0.10), Vector3(cos(a), sin(a), 1.2).normalized(), 0.30, 0.07, 0.0, 0.05, 2, Color("5f9a3a"), Color("9ccb57"))
	_rocket = _piece(cob.mesh(paint))
	var ball := Shapes.new()
	ball.lump(Vector3.ZERO, Vector3.ONE, 14, 9, Color("fff2b0"))
	_flash = _piece(ball.mesh(Shapes.bright()))
	var wave := Shapes.new()
	for i in 40:
		var a := Vector3(cos(TAU * i / 40.0), 0, sin(TAU * i / 40.0))
		var b := Vector3(cos(TAU * (i + 1) / 40.0), 0, sin(TAU * (i + 1) / 40.0))
		wave.quad(a * 0.90, b * 0.90, b, a, Color("fff6cf"), Vector3.UP)
	_wave = _piece(wave.mesh(Shapes.bright()))
	var cells: Array = rules.data["rocket"]["rows"]
	var deep: float = cells.size() * rules.field.cell
	var wide: float = int(cells[0]) * rules.field.cell
	var frame := Shapes.new()                         # four corners, from the aimed plant's row to the last
	for x: float in [-1.0, 1.0]:
		for z: float in [0.0, 1.0]:
			var at := Vector3(x * wide * 0.5, 0.0, 0.5 * rules.field.cell - z * deep)
			frame.box(at + Vector3(-x * 0.45, 0, 0), Vector3(0.96, 0.07, 0.07), Color("ffd23f"))
			frame.box(at + Vector3(0, 0, (z - 0.5) * 0.9), Vector3(0.07, 0.07, 0.96), Color("ffd23f"))
			frame.box(at + Vector3(0, -0.45, 0), Vector3(0.05, 0.9, 0.05), Color("ffd23f"))
	_frame = _piece(frame.mesh(Shapes.bright()))
	_dummies = {}
	for d: Dictionary in rules.data["dummies"]:
		var node := _piece(_dummy(float(d["height_m"])).mesh(paint))
		node.position = Vector3(d["x"], 0.0, d["z"])
		_dummies[d["id"]] = node

func _piece(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## A straw fellow on a round foot, with a bucket for a hat and rings on its belly: something to throw popcorn at, and nothing more.
static func _dummy(high: float) -> RefCounted:
	var s := Shapes.new()
	var straw := Color("e6c36a")
	s.lump(Vector3(0, 0.20, 0), Vector3(0.36, 0.22, 0.36), 12, 6, Color("8a5a30"))
	s.lump(Vector3(0, high * 0.45, 0), Vector3(0.32, 0.40, 0.30), 12, 8, straw)
	s.lump(Vector3(0, high * 0.80, 0), Vector3(0.21, 0.21, 0.21), 10, 7, straw.lightened(0.12))
	s.pipe(Vector3(0, high * 0.90, 0), Vector3(0, high * 0.90 + 0.24, 0), 0.23, 0.16, 12, Color("5c8fb8"))
	s.bar(Vector3(0, high * 0.90 + 0.235, 0), Vector3(0, high * 0.90 + 0.245, 0), 0.16, 0.16, 12, Color("7fb0d6"))
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.24, high * 0.52, 0), Vector3(side * 0.50, high * 0.62, 0), 0.05, 0.035, 6, Color("8a5a30"))
	for face: float in [-1.0, 1.0]:                   # rings and eyes, to the front and to the back
		for i in 3:
			s.bar(Vector3(0, high * 0.45, face * (0.285 + 0.012 * i)), Vector3(0, high * 0.45, face * (0.297 + 0.012 * i)), 0.19 - 0.065 * i, 0.19 - 0.065 * i, 14, [Color("d8412f"), Color("fff3d8"), Color("d8412f")][i])
		for x: float in [-0.075, 0.075]:
			s.lump(Vector3(x, high * 0.82, face * 0.19), Vector3(0.028, 0.036, 0.02), 6, 4, Color("2b2118"))
	return s

func show_tick() -> void:
	_show_shots()
	_show_rocket()
	_show_frame()
	for id in _dummies:
		(_dummies[id] as Node3D).basis = Basis()
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age > WOBBLE:
			break
		if String(n["kind"]) == "bonk":                # away from where it came, and back, and again
			var node: Node3D = _dummies[n["id"]]
			var t := age / WOBBLE
			node.basis = Basis(Vector3(cos(float(n["yaw"])), 0.0, -sin(float(n["yaw"]))), -0.32 * (1.0 - t) * (1.0 - t) * sin(age * 0.33)) * node.basis

func _show_shots() -> void:
	var count := 0
	for s: Array in _rules.shots:
		if count < MOST_SHOTS:
			_shots.set_instance_transform(count, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), _rules.tick * 0.4 + count), Vector3(s[0], s[1], s[2])))
			count += 1
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age >= 24 or count == MOST_SHOTS:
			break
		if String(n["kind"]) == "spent":               # it bounces off a little and is gone
			var way := Vector3(n["way"][0], n["way"][1], n["way"][2]).normalized()
			var at := Vector3(n["at"][0], n["at"][1], n["at"][2]) - way * 0.05 * age + Vector3(0, 0.07 * age - 0.006 * age * age, 0)
			_shots.set_instance_transform(count, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), age * 0.5).scaled(Vector3.ONE * (1.0 - smoothstep(0.5, 1.0, age / 24.0))), Vector3(at.x, maxf(0.05, at.y), at.z)))
			count += 1
	_shots.visible_instance_count = count

## Where the rocket is at a part of its way: a low arc that ends at the foot of the third plant in, in the middle of what it strikes.
func _on_the_way(from: Vector3, to: Vector3, part: float) -> Vector3:
	return from.lerp(to, part) + Vector3(0, 1.5 * sin(PI * part) * minf(1.0, from.distance_to(to) / 8.0), 0)

func _middle(plant: int, yaw: float) -> Vector3:
	var at: Vector2 = _rules.field.centre(plant) + Vector2(-sin(yaw), -cos(yaw)) * _rules.field.cell * (_rules.rows("rocket").size() / 2)
	return Vector3(at.x, 0.9 + _rules.field.high(at), at.y)

func _show_rocket() -> void:
	var count := 0
	var f: Dictionary = _rules.flying
	_rocket.visible = not f.is_empty()
	if not f.is_empty():
		var from := Vector3(f["from"][0], f["from"][1], f["from"][2])
		var to := _middle(int(f["to"]), float(f["yaw"]))
		var whole := float(int(f["lands"]) - int(f["fired"]))
		var gone: int = _rules.tick - int(f["fired"])
		var at := _on_the_way(from, to, gone / whole)
		var next := _on_the_way(from, to, gone / whole + 0.02)
		_rocket.transform = Transform3D(Basis.looking_at((next - at).normalized(), Vector3.UP) * Basis(Vector3.BACK, gone * 0.35), at)
		for k in mini(gone, TRAIL):
			if count < MOST_PUFFS:
				var h := hash(int(f["fired"]) + gone - k)
				var side := Vector3((h & 255) / 255.0 - 0.5, ((h >> 8) & 255) / 255.0 - 0.3, ((h >> 16) & 255) / 255.0 - 0.5) * 0.012 * k
				_puffs.set_instance_transform(count, Transform3D(Basis(Vector3.UP, h).scaled(Vector3.ONE * (0.5 + 0.03 * k) * (1.0 - float(k) / TRAIL)), _on_the_way(from, to, (gone - k) / whole) + side))
				count += 1
	var age := 1000
	var blast: Dictionary = {}
	for i in range(_rules.news.size() - 1, -1, -1):
		if _rules.tick - int(_rules.news[i]["tick"]) >= BURST:
			break
		if String(_rules.news[i]["kind"]) == "blast":
			blast = _rules.news[i]
			age = _rules.tick - int(blast["tick"])
			break
	_flash.visible = age < 6
	_wave.visible = age < 26
	shake = 0.0
	if blast.is_empty():
		_puffs.visible_instance_count = count
		return
	var mid := _middle(int(blast["plant"]), float(blast["yaw"]))
	var half: float = _rules.rows("rocket").size() * _rules.field.cell * 0.5
	_flash.transform = Transform3D(Basis().scaled(Vector3.ONE * maxf(0.01, half * 0.75 * sin(PI * minf(1.0, (age + 2) / 9.0)))), mid + Vector3(0, 0.5, 0))
	var out := 1.0 - pow(1.0 - minf(1.0, age / 26.0), 2.0)
	_wave.transform = Transform3D(Basis().scaled(Vector3(half * 1.2 * out + 0.01, 1.0, half * 1.2 * out + 0.01)), Vector3(mid.x, 0.12, mid.z))
	shake = 0.016 * pow(1.0 - minf(1.0, age / 22.0), 2.0) * clampf(1.2 - mid.distance_to(_rules.eye()) / 22.0, 0.3, 1.0)
	var t := age / 60.0
	for k in MOST_PUFFS - TRAIL:                       # what was full of corn is full of popcorn for a moment
		var h := hash(int(blast["tick"]) * 31 + k)
		var a := TAU * (h & 1023) / 1023.0
		var fast := 1.0 + 7.5 * ((h >> 10) & 255) / 255.0
		var at := mid + Vector3(cos(a) * fast * t, 0.2 + (4.0 + 7.5 * ((h >> 18) & 255) / 255.0) * t - 11.0 * t * t, sin(a) * fast * t)
		at.y = maxf(0.06, at.y)
		_puffs.set_instance_transform(count, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), t * 9.0 + k).scaled(Vector3.ONE * (1.0 + 1.3 * ((h >> 4) & 63) / 63.0) * near(at.distance_to(_rules.eye())) * (1.0 - smoothstep(0.65, 1.0, float(age) / BURST))), at))
		count += 1
	_puffs.visible_instance_count = count

## How much of its size a piece of the burst keeps so far from the eye. A rocket may land two steps away, and what comes after it must still be seen.
static func near(metres: float) -> float:
	return clampf((metres - 0.8) / 4.2, 0.0, 1.0)

## The corners of the piece of field that the rocket would strike now, over the tops of the corn.
func _show_frame() -> void:
	var to: int = _rules.aimed() if _rules.held == "rocket" and _rules.flying.is_empty() else -1
	_frame.visible = to >= 0
	if to >= 0:
		var at: Vector2 = _rules.field.centre(to)
		var ready := 1.0 if _rules.tick >= _rules.ready_at else 0.6
		var much: float = float(_rules.rows("rocket").size()) / _rules.data["rocket"]["rows"].size()      # the frame is made for the rocket as it is sold
		_frame.transform = Transform3D(Basis(Vector3.UP, _rules.yaw).scaled(Vector3(much, ready, much)), Vector3(at.x, 2.62 + _rules.field.base(to) + 0.04 * sin(_rules.tick * 0.12), at.y))
