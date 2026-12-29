extends SceneTree
## A route for Studio, by keys alone: the rules are played here without a screen by hands that can only hold a key down or let it go, and what
## they did is written as the inputs of a scenario, tick by tick. The scenario then plays it through the engine's own input. Run again when the
## rules or the map change:  godot --headless --path . --script res://tests/play/plan_keys.gd
const Rules := preload("res://src/rules.gd")
const SCENARIO := "res://../gamo-studio/adapters/quadrillion-corn-3d/scenarios/first-minute.json"
const LAST := 4200
const KEYS := {"W": Vector2(0, 1), "S": Vector2(0, -1), "A": Vector2(-1, 0), "D": Vector2(1, 0)}

var r := Rules.new()
var down: Dictionary = {}              # what is held -> since when
var inputs: Array = []
var route: Array = []                  # the way round the starter field: before the house, then up the lane beside it
const YARD := 0.9                      # between the starter field and the house
const WEST := -5.5                     # between it and the machine
const EAST := 4.4                      # and between it and the stall

func _initialize() -> void:
	r.begin(JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json")), 1)
	var sales := 0
	var stage := "cut"
	while r.tick < LAST - 40:
		var hold := {}
		while not route.is_empty() and r.place().distance_to(route[0]) < 0.45:
			route.pop_front()
		match stage:
			"cut":
				if r.corn >= 10:
					stage = "machine"
					route = [Vector2(r.pos.x, YARD), Vector2(WEST, YARD), Vector2(WEST, float(r.data["machine"]["z"]) + 1.6)]
				elif not route.is_empty():
					_go(hold, route[0], 0.2)
				elif r.aimed() >= 0:
					hold["Mouse" if sales == 0 else "F"] = true
				else:
					_go(hold, r.field.centre(_nearest()), 1.0)
			"machine":
				if r.at_building("machine") and r.popcorn >= 1:
					stage = "stall"
					route = [Vector2(WEST, YARD), Vector2(EAST, YARD), Vector2(EAST, float(r.data["stall"]["z"]) + 1.2)]
				elif not route.is_empty():
					_go(hold, route[0], 0.2)
			"stall":
				if r.popcorn == 0:
					sales += 1
					stage = "cut"
					route = [Vector2(EAST, YARD), Vector2(float(r.data["spawn"]["x"]), YARD)]
				elif not route.is_empty():
					_go(hold, route[0], 0.2)
		_tick(hold)
	_tick({})
	while r.tick < LAST:
		_tick({})
	var file := ProjectSettings.globalize_path(SCENARIO).simplify_path()
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	inputs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["tick"] < b["tick"])
	s["title"] = "Quadrillion Corn (3D), a new game by keys and the mouse button: to the corn, ten cut by hand, popped, sold, and back to the corn"
	s["session"]["viewport"] = "1280x720"
	s["preconditions"] = [{"path": "tick", "op": "==", "value": 0}, {"path": "cents", "op": "==", "value": "0"}, {"path": "harvested", "op": "==", "value": 0}]
	s["inputs"] = inputs
	var kinds := {}
	for n in r.news:
		kinds[n["kind"]] = int(kinds.get(n["kind"], 0)) + 1
	s["assertions"] = [{"at": "end", "path": "cents", "op": "==", "value": str(r.cents)}, {"at": "end", "path": "harvested", "op": "==", "value": r.harvested}, {"at": "end", "path": "corn", "op": "==", "value": r.corn}]
	for k in ["harvested", "hit", "popping", "sold"]:
		s["assertions"].append({"event": k, "count": kinds.get(k, 0)})
	s["end"]["max_ticks"] = LAST
	s["end"]["until"]["value"] = LAST
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(JSON.stringify(s, " ", false) + "\n")
	f.close()
	print("plan: %d inputs, %d harvested, $%d, corn %d, %d of news; at the end at %s with %d popcorn, %d in the tray, %d in the hopper, route %s" % [inputs.size(), r.harvested, r.cents / 100, r.corn, r.news_count, r.place(), r.popcorn, r.tray, r.hopper, route])
	quit(0 if r.cents > 0 and r.news_count <= 256 else 1)

func _tick(hold: Dictionary) -> void:
	var at: int = r.tick + 1
	for k in down.keys():
		if not hold.has(k):
			_write(k, down[k], at)
			down.erase(k)
	for k in hold:
		if not down.has(k):
			down[k] = at
	var w: Dictionary = Rules.NOTHING.duplicate()
	var move := Vector2.ZERO
	for k in KEYS:
		if hold.has(k):
			move += KEYS[k]
	w["move"] = move.limit_length(1.0)
	var turn := Vector2(float(hold.has("Left")) - float(hold.has("Right")), float(hold.has("Up")) - float(hold.has("Down"))).limit_length(1.0)
	w["look"] = turn * deg_to_rad(float(r.data["player"]["look_key_dps"])) / 60.0
	w["harvest"] = hold.has("F") or hold.has("Mouse")
	r.step(w)

func _write(k: String, from: int, to: int) -> void:
	var g := {"device": "mouse", "x": 640, "y": 360} if k == "Mouse" else {"device": "key", "key": k}
	inputs.append({"tick": from, "gesture": g, "kind": "hold", "hold_ticks": to - from})

func _spot(id: String) -> Vector2:
	return Vector2(r.data[id]["x"], r.data[id]["z"])

func _near(id: String, far: float) -> bool:
	return r.place().distance_to(_spot(id)) <= far

func _go(hold: Dictionary, to: Vector2, near: float) -> void:
	var way: Vector2 = to - r.place()
	var off := wrapf(atan2(-way.x, -way.y) - r.yaw, -PI, PI)
	if absf(off) > 0.03:
		hold["Left" if off > 0.0 else "Right"] = true
	if absf(off) < 0.5 and way.length() > near:
		hold["W"] = true

func _nearest() -> int:
	var best := -1
	var least := INF
	for id in r.field.hp.size():
		if r.field.hp[id] > 0:
			var d: float = r.field.centre(id).distance_squared_to(r.place()) + (0.0 if r.field.hp[id] == 100 else -0.5)
			if d < least:
				least = d
				best = id
	return best
