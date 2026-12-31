extends Node3D
## Corn, popcorn and money on their way through the hub: one by one from the bag into the machine's trough, from the kettle into its tray, from the tray into
## the bag, quickly over the counter, and back as coins. The rules have counted everything already; when each piece is seen is flow.gd's, where is here.
## What the robots bring and take comes out of the one's crate and into the other's bucket, what the player brings out of the player's bag (#281, #284).

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Flow := preload("res://src/view/flow.gd")
const MOST := 72                           # pieces of a kind in the air, and on the counter
const PILE := 24                           # cobs seen in the trough
const PLAIN := 12.0                        # metres from which on a piece in the tray is two clouds and not four: forty of them were eight thousand triangles
const HEAP := 40                           # popcorn seen one by one in the tray: more of it is the heap, and the heap grows
## A leg of the way: what flies, from, to. "bag" is of whoever brings it.
const WAYS := {"load": ["cob", "bag", "trough"], "drop": ["kernel", "kettle", "tray"], "take": ["kernel", "tray", "bag"], "sell": ["kernel", "bag", "counter"], "pay": ["coin", "counter", "bag"]}
var bags: Dictionary = {}                  # whose bag is where, but for the player's: "robot" (its crate) and "porter" (its bucket) -> Callable
var _rules: RefCounted = null
var _air: Dictionary = {}                  # kind -> MultiMesh
var _waiting: MultiMesh = null             # cobs in the machine's trough
var _few: MultiMesh = null                 # popcorn in its tray, one by one
var _few_looks: Array = []                 # from close by, and from where a piece is a finger-nail
var _heap: Node3D = null                   # and when it is more
var _from: Dictionary = {}                 # [the news' number, the leg, the piece] -> where it set out from: whoever walks on does not draw it along
var in_tray := 0                           # how many are seen in it: for tests
var in_trough := 0

func build(rules: RefCounted, paint: Material, many: Callable, heap: Node3D) -> void:
	_rules = rules
	_heap = heap
	var cob := Shapes.new()
	cob.of("cob")
	cob.lump(Vector3.ZERO, Vector3(0.055, 0.15, 0.055), 7, 5, Color("ffcf3f"))
	cob.of("leaf")
	cob.leaf(Vector3(0.0, -0.12, 0.0), Vector3(1, 0, 0), 0.09, 0.045, 0.14, 0.0, 2, Color("5f9a3a"), Color("9ccb57"))
	var kernel := Shapes.new()
	preload("res://src/view/farm.gd").popcorn(kernel, Vector3.ZERO, 0.10)
	var coin := Shapes.new()
	coin.bar(Vector3(0, -0.012, 0), Vector3(0, 0.012, 0), 0.085, 0.085, 12, Color("ffcf3f"), Color("e6a817"))
	coin.bar(Vector3(0, 0.012, 0), Vector3(0, 0.014, 0), 0.055, 0.055, 10, Color("ffe89a"))
	var large := Shapes.new()
	preload("res://src/view/farm.gd").popcorn(large, Vector3.ZERO, 0.13)
	var cob_mesh: Mesh = Look.shape(&"cob_carried", cob).mesh(paint)
	_air = {"cob": many.call(cob_mesh, MOST), "kernel": many.call(Look.shape(&"popcorn_flying", kernel).mesh(Shapes.bright()), MOST), "coin": many.call(Look.shape(&"coin", coin).mesh(Shapes.bright()), MOST)}
	_waiting = many.call(cob_mesh, PILE)
	var plain := Shapes.new()
	preload("res://src/view/farm.gd").popcorn(plain, Vector3.ZERO, 0.13, 2, Vector2i(6, 3))
	_few_looks = [Look.shape(&"popcorn", large, [false]).mesh(Shapes.bright()), Look.shape(&"popcorn", plain, [true]).mesh(Shapes.bright())]
	_few = many.call(_few_looks[0], HEAP)

func _of(building: String) -> Vector3:
	return Vector3(float(_rules.data[building]["x"]), 0.0, float(_rules.data[building]["z"]))

func _bag(who: String) -> Vector3:
	if bags.has(who):
		return bags[who].call()
	var f: Vector2 = _rules.ahead()
	return _rules.eye() + Vector3(f.x * 0.45 - f.y * 0.12, -0.55, f.y * 0.45 + f.x * 0.12)

## Where a piece is before its way or after it. `k` is which one it is, `of` how many there are, `h` a number of its own.
func _spot(id: String, who: String, k: int, of: int, h: int) -> Vector3:
	match id:
		"bag":
			return _bag(who)
		"trough":
			return _of("machine") + Vector3(1.24, 0.80 + 0.06 * (h & 1), -0.60 + 0.133 * (k % 10))
		"kettle":
			return _of("machine") + Vector3(0.18 * sin(h), 2.08, 0.18 * cos(h))
		"tray":
			return _of("machine") + _place_in_tray(h % HEAP)
	return _of("stall") + _place_on_counter(k)

## The same places as those of the heap's own pieces: forty of them are the heap.
static func _place_in_tray(k: int) -> Vector3:
	var a := k * 2.4
	var r := 0.72 * sqrt(k / float(HEAP))
	return Vector3(cos(a) * r, 1.0 + 0.30 * (1.0 - r), sin(a) * r)

## Between the money and the paper bags that stand there: a small heap, and a second layer on it.
static func _place_on_counter(k: int) -> Vector3:
	var a := k * 2.4
	var r := 0.30 * sqrt((k % 20) / 20.0)
	return Vector3(-0.14 + cos(a) * r * 0.8, 1.12 + 0.075 * (k / 20), sin(a) * r * 1.5)

func show_tick() -> void:
	var count := {"cob": 0, "kernel": 0, "coin": 0}
	var on: Array = Flow.on(_rules)
	if on.is_empty() and not _from.is_empty():
		_from = {}
	for it: Dictionary in on:
		_show_leg(it, count)
	for id in _air:
		_air[id].visible_instance_count = count[id]
	var still: Dictionary = Flow.still(_rules)
	_show_trough(int(_rules.hopper) + int(still["hopper"]))
	_show_tray(int(_rules.tray) + int(still["tray"]))

func _show_leg(it: Dictionary, count: Dictionary) -> void:
	var id: String = it["leg"]
	var row: Dictionary = Flow.leg(id)
	var way: Array = WAYS[id]
	var kind: String = way[0]
	var of: int = it["of"]
	var age: int = _rules.tick - int(it["begins"])
	var flies := float(row["flies"])
	var ends: int = int(it["ends"]) - int(it["begins"])
	for k in Flow.gone(id, of, age):
		var t := (age - Flow.sets_out(id, k, of)) / flies
		if count[kind] >= MOST or (t >= 1.0 and id != "sell"):
			continue
		var h := hash(int(it["seq"]) * 31 + k)
		var key := [it["seq"], id, k]
		if not _from.has(key):
			_from[key] = _spot(way[1], it["who"], k, of, h)
		var to := _spot(way[2], it["who"], k, of, h)
		var big := 1.0
		var place := to
		if t < 1.0:
			var aside := Vector3(((h & 63) / 63.0 - 0.5) * 0.4, 0.0, (((h >> 6) & 63) / 63.0 - 0.5) * 0.4)
			var ease := t if id == "sell" or id == "drop" else smoothstep(0.0, 1.0, t)
			place = (_from[key] as Vector3).lerp(to, ease) + aside * sin(PI * t) + Vector3(0, float(row["high_m"]) * (0.75 + 0.17 * ((h >> 12) & 3)) * sin(PI * t), 0)
		else:                                           # on the counter it hops once more, lies there until all of it does, and is sold
			var lain := age - Flow.sets_out(id, k, of) - flies
			place.y += 0.09 * absf(sin(PI * minf(1.0, lain / 9.0)))
			var leaves := clampf((age - ends - float(Flow.data()["lies_on_the_counter"])) / float(Flow.data()["into_the_bags"]) * 1.4 - 0.4 * k / of, 0.0, 1.0)
			if leaves >= 1.0:                           # into the paper bags that stand beside it
				continue
			var bag := _of("stall") + Vector3(0.36 + 0.36 * (h % 3), 1.47, 0.12 * (h % 3 % 2) - 0.12)
			place = place.lerp(bag, leaves) + Vector3(0, 0.32 * sin(PI * leaves), 0)
			big = 1.0 - 0.45 * leaves
		big *= clampf((place.distance_to(_rules.eye()) - 0.2) / 0.9, 0.15, 1.0)
		var turn := t * 11.0 + k if t < 1.0 else 11.0 + k
		_air[kind].set_instance_transform(count[kind], Transform3D(Basis(Vector3(0.6, 0.3, 0.74).normalized(), turn).scaled(Vector3.ONE * big), place))
		count[kind] += 1

## As many cobs as have come and are not popped yet, up to what the trough shows: what the kettle has taken sinks in while it pops.
func _show_trough(waits: int) -> void:
	if _rules.popping_until != 0:
		waits += ceili(_rules.popping * _rules.value("machine.corn") * clampf((_rules.popping_until - _rules.tick) / float(_rules.value("machine.ticks")), 0.0, 1.0))
	in_trough = waits
	var on := mini(in_trough, PILE)
	if _waiting.visible_instance_count == on:
		return
	_waiting.visible_instance_count = on
	for k in on:
		var row := k / 10                      # ten side by side, the next ten on them
		var lean := ((hash(k) & 63) / 63.0 - 0.5) * 0.35
		_waiting.set_instance_transform(k, Transform3D(Basis.from_euler(Vector3(lean, lean, PI * 0.5)), _of("machine") + Vector3(1.26, 0.75 + 0.10 * row, -0.60 + 0.133 * (k % 10) + 0.05 * (row % 2))))

## One is seen as one and seven as seven; from forty on it is a heap, which grows up to the glass.
func _show_tray(waits: int) -> void:
	in_tray = waits
	_heap.visible = waits > HEAP
	if _heap.visible:
		_heap.scale = Vector3(1.0, clampf(1.0 + 0.32 * log(waits / float(HEAP)), 1.0, 2.4), 1.0)
	var on := 0 if _heap.visible else waits
	var looks: Mesh = _few_looks[int(_rules.place().distance_to(Vector2(_of("machine").x, _of("machine").z)) > PLAIN)]
	if _few.mesh != looks:
		_few.mesh = looks
	if _few.visible_instance_count == on:
		return
	_few.visible_instance_count = on
	for k in on:
		_few.set_instance_transform(k, Transform3D(Basis(Vector3(0.6, 0.3, 0.74).normalized(), k * 1.7), _of("machine") + _place_in_tray(k)))
