extends Node3D
## Corn, popcorn and money on their way through the hub: from the bag into the machine, from its tray into the bag, over the counter, and back as coins.
## Each flight follows from the rules' news and its age. The rules have counted everything already; this only shows where it went.

const Shapes := preload("res://src/view/shapes.gd")
const Told := preload("res://src/view/told.gd")
const MOST := 40                           # pieces of a kind in the air
const LIFE := 30                           # ticks one piece flies
const STEP := 2                            # ticks between two pieces
const PILE := 12                           # pieces drawn for one flight, however many there are
## News -> flights: [what flies, from, to, ticks after the news].
const FLIGHTS := {
	"loaded": [["cob", "bag", "trough", 0]],
	"collected": [["kernel", "tray", "bag", 0]],
	"sold": [["kernel", "bag", "counter", 0], ["coin", "counter", "bag", 14]],
}
var _rules: RefCounted = null
var _air: Dictionary = {}                  # kind -> MultiMesh
var _waiting: MultiMesh = null             # cobs in the machine's trough
var _heap: Node3D = null                   # popcorn in its tray

func build(rules: RefCounted, paint: Material, many: Callable, heap: Node3D) -> void:
	_rules = rules
	_heap = heap
	var cob := Shapes.new()
	cob.lump(Vector3.ZERO, Vector3(0.055, 0.15, 0.055), 7, 5, Color("ffcf3f"))
	cob.leaf(Vector3(0.0, -0.12, 0.0), Vector3(1, 0, 0), 0.09, 0.045, 0.14, 0.0, 2, Color("5f9a3a"), Color("9ccb57"))
	var kernel := Shapes.new()
	preload("res://src/view/world_view.gd").popcorn_piece(kernel, Vector3.ZERO, 0.10)
	var coin := Shapes.new()
	coin.bar(Vector3(0, -0.012, 0), Vector3(0, 0.012, 0), 0.085, 0.085, 12, Color("ffcf3f"), Color("e6a817"))
	coin.bar(Vector3(0, 0.012, 0), Vector3(0, 0.014, 0), 0.055, 0.055, 10, Color("ffe89a"))
	var cob_mesh := cob.mesh(paint)
	_air = {"cob": many.call(cob_mesh, MOST), "kernel": many.call(kernel.mesh(Shapes.bright()), MOST), "coin": many.call(coin.mesh(Shapes.bright()), MOST)}
	_waiting = many.call(cob_mesh, PILE * 2)

func spot(id: String) -> Vector3:
	match id:
		"bag":
			var f: Vector2 = _rules.ahead()
			return _rules.eye() + Vector3(f.x * 0.45 - f.y * 0.12, -0.55, f.y * 0.45 + f.x * 0.12)
		"trough":
			return _of("machine") + Vector3(1.24, 0.95, 0)
		"tray":
			return _of("machine") + Vector3(0, 1.25, 0)
	return _of("stall") + Vector3(0, 1.2, 0)

func _of(building: String) -> Vector3:
	return Vector3(float(_rules.data[building]["x"]), 0.0, float(_rules.data[building]["z"]))

func show_tick() -> void:
	var count := {"cob": 0, "kernel": 0, "coin": 0}
	var flies: bool = FLIGHTS.keys().any(func(kind: String) -> bool: return Told.since(_rules, kind) <= LIFE + PILE * STEP + 14)
	for i in range(_rules.news.size() - 1 if flies else -1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age > LIFE + PILE * STEP + 14:
			break
		for f: Array in FLIGHTS.get(String(n["kind"]), []):
			var pieces := mini(PILE, int(n.get("count", n.get("corn", PILE))))
			for k in pieces:
				var t := float(age - int(f[3]) - k * STEP) / LIFE
				if t <= 0.0 or t >= 1.0 or count[f[0]] >= MOST:
					continue
				var h := hash(int(n["seq"]) * 31 + k)
				var aside := Vector3(((h & 63) / 63.0 - 0.5) * 0.5, 0.0, (((h >> 6) & 63) / 63.0 - 0.5) * 0.5)
				var a := spot(f[1])
				var b := spot(f[2])
				var place := a.lerp(b, smoothstep(0.0, 1.0, t)) + aside * sin(PI * t) + Vector3(0, (0.55 + 0.25 * ((h >> 12) & 3)) * sin(PI * t), 0)
				var near := clampf((place.distance_to(_rules.eye()) - 0.2) / 0.9, 0.15, 1.0)
				_air[f[0]].set_instance_transform(count[f[0]], Transform3D(Basis(Vector3(0.6, 0.3, 0.74).normalized(), t * 11.0 + k).scaled(Vector3.ONE * near), place))
				count[f[0]] += 1
	for id in _air:
		_air[id].visible_instance_count = count[id]
	_show_waiting()
	# the tray: a larger heap for more, up to the glass
	_heap.visible = _rules.tray > 0
	_heap.scale = Vector3(1.0, clampf(0.55 + _rules.tray / 40.0, 0.55, 2.4), 1.0)

## As many cobs as wait, up to what the trough holds: ten and twenty look like ten and twenty.
func _show_waiting() -> void:
	var on := mini(_rules.hopper, PILE * 2)
	if _waiting.visible_instance_count == on:
		return
	_waiting.visible_instance_count = on
	for k in on:
		var row := k / 10                      # ten side by side, the next ten on them
		var lean := ((hash(k) & 63) / 63.0 - 0.5) * 0.35
		_waiting.set_instance_transform(k, Transform3D(Basis.from_euler(Vector3(lean, lean, PI * 0.5)), spot("trough") + Vector3(0.02, -0.20 + 0.10 * row, -0.60 + 0.133 * (k % 10) + 0.05 * (row % 2))))
