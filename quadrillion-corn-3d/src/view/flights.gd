extends Node3D
## What flies: popcorn out of the gun, the dummies it is shot at, the rockets on their way (#272: thrown, and not steered), and where they land. All of it follows from the rules' state and
## news and the tick, as everything else that is seen. Every kind of piece has a fixed number of places: nothing here grows with what is fired.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Told := preload("res://src/view/told.gd")
const Farm := preload("res://src/view/farm.gd")
const MOST_SHOTS := 24                     # popcorn in flight and popcorn that has just hit something
const TRAIL := 26                          # ticks a puff of the trail stays
const EVERY := 2                           # ticks from one puff of it to the next
const SPRAY := 84                          # white puffs of a burst
const BURSTS := 2                          # bursts seen at once: the newest
const BURST := 48                          # ticks a burst lasts
const HEARD := 34.0                        # metres from which a burst no longer shakes the picture
const WOBBLE := 70.0                       # ticks a dummy rocks
var _rules: RefCounted = null
var _shots: MultiMesh = null
var _puffs: MultiMesh = null
var _rockets: Array[MeshInstance3D] = []
var _flashes: Array[MeshInstance3D] = []
var _waves: Array[MeshInstance3D] = []
var _dummies: Dictionary = {}              # id -> node
var shake := 0.0                           # how much the burst shakes the picture now

func build(rules: RefCounted, paint: Material, many: Callable) -> void:
	_rules = rules
	var pop := Shapes.new()
	Farm.popcorn(pop, Vector3.ZERO, 0.075)
	_shots = many.call(Look.shape(&"shot", pop).mesh(Shapes.bright()), MOST_SHOTS)
	var puff := Shapes.new()
	Farm.popcorn(puff, Vector3.ZERO, 0.16, 2, Vector2i(6, 3))                # a hundred of them for a moment: two clouds each (#287)
	_puffs = many.call(Look.shape(&"puff", puff).mesh(Shapes.bright()), int(rules.data["rocket"]["most"]) * (TRAIL / EVERY) + BURSTS * (TRAIL / EVERY + SPRAY))
	var cob := Shapes.new()                           # a corncob with its leaves for fins, nose to -z
	cob.lump(Vector3(0, 0, -0.10), Vector3(0.10, 0.10, 0.30), 14, 10, Color("ffcf3f"))
	for i in 5:
		var a := TAU * i / 5.0
		cob.leaf(Vector3(cos(a) * 0.05, sin(a) * 0.05, 0.10), Vector3(cos(a), sin(a), 1.2).normalized(), 0.30, 0.07, 0.0, 0.05, 2, Color("5f9a3a"), Color("9ccb57"))
	var made: Mesh = Look.shape(&"rocket", cob).mesh(paint)
	for i in int(rules.data["rocket"]["most"]):
		_rockets.append(_piece(made))
	var ball := Shapes.new()
	ball.lump(Vector3.ZERO, Vector3.ONE, 14, 9, Color("fff2b0"))
	made = Look.shape(&"flash", ball).mesh(Shapes.bright())
	for i in BURSTS:
		_flashes.append(_piece(made))
	var wave := Shapes.new()
	for i in 40:
		var a := Vector3(cos(TAU * i / 40.0), 0, sin(TAU * i / 40.0))
		var b := Vector3(cos(TAU * (i + 1) / 40.0), 0, sin(TAU * (i + 1) / 40.0))
		wave.quad(a * 0.90, b * 0.90, b, a, Color("fff6cf"), Vector3.UP)
	made = Look.shape(&"wave", wave).mesh(Shapes.bright())
	for i in BURSTS:
		_waves.append(_piece(made))
	_dummies = {}
	for d: Dictionary in rules.data["dummies"]:
		var node := _piece(Look.model(&"scarecrow", _dummy.bind(float(d["height_m"])), [float(d["height_m"])]).mesh(paint))
		node.position = Vector3(d["x"], 0.0, d["z"])
		node.visibility_range_end = 90.0              # from there it is four points high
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
	s.of("wood")
	s.lump(Vector3(0, 0.20, 0), Vector3(0.36, 0.22, 0.36), 12, 6, Color("8a5a30"))
	s.of("bark")                               # straw, bound upright
	s.lump(Vector3(0, high * 0.45, 0), Vector3(0.32, 0.40, 0.30), 18, 11, straw)
	s.lump(Vector3(0, high * 0.80, 0), Vector3(0.21, 0.21, 0.21), 16, 10, straw.lightened(0.12))
	s.of("metal")
	s.pipe(Vector3(0, high * 0.90, 0), Vector3(0, high * 0.90 + 0.24, 0), 0.23, 0.16, 18, Color("5c8fb8"))
	s.bar(Vector3(0, high * 0.90 + 0.235, 0), Vector3(0, high * 0.90 + 0.245, 0), 0.16, 0.16, 18, Color("7fb0d6"))
	s.of("wood")
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(side * 0.24, high * 0.52, 0), Vector3(side * 0.50, high * 0.62, 0), 0.05, 0.035, 6, Color("8a5a30"))
	s.of("painted")
	for face: float in [-1.0, 1.0]:                   # rings and eyes, to the front and to the back
		for i in 3:
			s.bar(Vector3(0, high * 0.45, face * (0.285 + 0.012 * i)), Vector3(0, high * 0.45, face * (0.297 + 0.012 * i)), 0.19 - 0.065 * i, 0.19 - 0.065 * i, 14, [Color("d8412f"), Color("fff3d8"), Color("d8412f")][i])
		for x: float in [-0.075, 0.075]:
			s.lump(Vector3(x, high * 0.82, face * 0.19), Vector3(0.028, 0.036, 0.02), 6, 4, Color("2b2118"))
	return s

func show_tick() -> void:
	_show_shots()
	_show_rockets()
	for id in _dummies:
		(_dummies[id] as Node3D).basis = Basis()
	for i in range(_rules.news.size() - 1 if Told.since(_rules, "bonk") <= WOBBLE else -1, -1, -1):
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
	for i in range(_rules.news.size() - 1 if Told.since(_rules, "spent") < 24 else -1, -1, -1):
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

func _show_rockets() -> void:
	var count := 0
	for i in _rockets.size():
		_rockets[i].visible = i < _rules.flying.size()
		if not _rockets[i].visible:
			continue
		var f: Dictionary = _rules.flying[i]
		var gone: int = _rules.tick - int(f["fired"])
		var at: Vector3 = _rules.rocket_at(f, gone)
		_rockets[i].transform = Transform3D((_nose_to(_rules.rocket_at(f, gone + 0.5) - at) * Basis(Vector3.BACK, gone * 0.35)).scaled(Vector3.ONE * clampf(at.distance_to(_rules.eye()) / 14.0, 1.0, 1.8)), at)
		count = _show_trail(f, gone, 0, count)
	shake = 0.0
	var shown := 0
	for i in range(_rules.news.size() - 1 if Told.since(_rules, "blast") < BURST else -1, -1, -1):
		var n: Dictionary = _rules.news[i]
		if _rules.tick - int(n["tick"]) >= BURST or shown == BURSTS:
			break
		if String(n["kind"]) == "blast":
			count = _show_burst(n, shown, count)
			shown += 1
	for i in range(shown, BURSTS):
		_flashes[i].visible = false
		_waves[i].visible = false
	_puffs.visible_instance_count = count

## The puffs a rocket left on the last ticks of its way: each stays where it was left, and grows thin there, also when the rocket has burst (`since` ticks ago).
func _show_trail(f: Dictionary, gone: int, since: int, count: int) -> int:
	for k in range(EVERY - gone % EVERY, mini(gone, TRAIL), EVERY):
		if k < since:
			continue
		var h := hash(int(f["fired"]) + gone - k)
		var side := Vector3((h & 255) / 255.0 - 0.5, ((h >> 8) & 255) / 255.0 - 0.3, ((h >> 16) & 255) / 255.0 - 0.5) * 0.012 * k
		var place: Vector3 = _rules.rocket_at(f, gone - k) + side
		var far: float = place.distance_to(_rules.eye())      # thicker far away: across a field it is the trail that says where the rocket is
		_puffs.set_instance_transform(count, Transform3D(Basis(Vector3.UP, h).scaled(Vector3.ONE * (0.75 + 0.05 * k) * (1.0 - float(k) / TRAIL) * near(far) * clampf(far / 11.0, 1.0, 2.6)), place))
		count += 1
	return count

## A frame whose nose (-z) points along a way, straight up and straight down too.
static func _nose_to(way: Vector3) -> Basis:
	var dir := way.normalized()
	return Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)

## One burst, where the rocket was stopped: a flash, a ring that runs out over the ground as the ground lies there, and what was full of corn is full of
## popcorn for a moment. A burst against a wall has no ring. How many puffs are used by then.
func _show_burst(n: Dictionary, nth: int, count: int) -> int:
	var age: int = _rules.tick - int(n["tick"])
	var at := Vector3(n["at"][0], n["at"][1], n["at"][2])
	var on := Vector2(at.x, at.z)
	var floor: float = _rules.ground(on)
	var half: float = _rules.rows("rocket").size() * _rules.field.cell * 0.5
	var far: float = at.distance_to(_rules.eye())
	_flashes[nth].visible = age < 6
	_flashes[nth].transform = Transform3D(Basis().scaled(Vector3.ONE * maxf(0.01, minf(half * 0.62, far * 0.24) * sin(PI * minf(1.0, (age + 2) / 9.0)))), at + Vector3(0, 0.5, 0))
	var low: bool = n["by"] == "ground" or n["by"] == "water"
	_waves[nth].visible = age < 26 and low
	if low:
		var out := 1.0 - pow(1.0 - minf(1.0, age / 26.0), 2.0)
		var up: Vector3 = _rules.plan.normal(on) if _rules.plan != null and n["by"] == "ground" else Vector3.UP
		_waves[nth].transform = Transform3D((Basis(Quaternion(Vector3.UP, up)) if up.y < 0.9999 else Basis()).scaled_local(Vector3(half * out + 0.01, 1.0, half * out + 0.01)), at + up * 0.12)
	shake = maxf(shake, 0.014 * pow(1.0 - minf(1.0, age / 22.0), 2.0) * clampf(1.0 - far / HEARD, 0.0, 1.0))
	count = _show_trail(n["flight"], _rules.tick - int(n["flight"]["fired"]), age, count)
	var t := age / 60.0
	for k in SPRAY:
		var h := hash(int(n["seq"]) * 31 + k)
		var a := TAU * (h & 1023) / 1023.0
		var fast := 1.0 + 8.5 * ((h >> 10) & 255) / 255.0
		var place := at + Vector3(cos(a) * fast * t, 0.2 + (4.0 + 7.5 * ((h >> 18) & 255) / 255.0) * t - 11.0 * t * t, sin(a) * fast * t)
		place.y = maxf(floor + 0.06, place.y)
		_puffs.set_instance_transform(count, Transform3D(Basis(Vector3(0.6, 0.0, 0.8), t * 9.0 + k).scaled(Vector3.ONE * (1.0 + 1.3 * ((h >> 4) & 63) / 63.0) * near(place.distance_to(_rules.eye())) * (1.0 - smoothstep(0.65, 1.0, float(age) / BURST))), place))
		count += 1
	return count

## How much of its size a piece of the burst keeps so far from the eye. A rocket may land two steps away, and what comes after it must still be seen.
static func near(metres: float) -> float:
	return clampf((metres - 0.8) / 4.2, 0.0, 1.0)
