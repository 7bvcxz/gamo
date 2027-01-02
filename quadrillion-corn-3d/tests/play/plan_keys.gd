extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## A route for Studio, by keys alone: the rules are played here without a screen by hands that can only hold a key down or let it go, and what
## they did is written as the inputs of a scenario, tick by tick. The scenario then plays it through the engine's own input. Run again when the
## rules or the map change:  godot --headless --path . --script res://tests/play/plan_keys.gd
const Rules := preload("res://src/rules.gd")
const SCENARIO := "res://../gamo-studio/adapters/quadrillion-corn-3d/scenarios/first-minute.json"
## PLAN=enclosure writes the other one, first-enclosure: the same beginning, and then the whole hundred, the key, the gate, and out (#265).
const PEN := "res://../gamo-studio/adapters/quadrillion-corn-3d/scenarios/first-enclosure.json"
var all_of_it := OS.get_environment("PLAN") == "enclosure"
var LAST := 40000 if all_of_it else 4200
const KEYS := {"W": Vector2(0, 1), "S": Vector2(0, -1), "A": Vector2(-1, 0), "D": Vector2(1, 0)}

var r := Rules.new()
var down: Dictionary = {}              # what is held -> since when
var inputs: Array = []
var route: Array = []                  # the way round the starter field: before the house, then up the lane beside it
const YARD := 0.9                      # between the starter field and the house
const WEST := -5.5                     # between it and the machine
const EAST := 4.4                      # and between it and the stall

func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["world"]["layout"] = "regions"                  # the world that is published (main.gd _ready): until Step 32 the route was planned in the one before it
	data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	r.begin(data, 1)
	var sales := 0
	var stage := "cut"
	var out := 0
	while r.tick < LAST - 40 and not (all_of_it and out > 0 and r.tick > out + 130):
		var hold := {}
		while not route.is_empty() and r.place().distance_to(route[0]) < 0.45:
			route.pop_front()
		match stage:
			"cut" when all_of_it and sales > 0:
				if r.pen_key():
					stage = "gate"
					route = [r.pen["gate"]["at"] + Vector2(0, 1.7)]
				elif r.room() == 0:                       # these hands buy nothing: ten at a time to the machine (#266)
					stage = "trip"
					route = [Vector2(r.pos.x, YARD), Vector2(WEST, YARD), Vector2(WEST, float(r.data["machine"]["z"]) + 1.6)]
				elif not route.is_empty():
					_go(hold, route[0], 0.2)
				elif r.aimed() >= 0:
					hold["F"] = true
				else:
					_go(hold, r.field.centre(_nearest()), 1.0)
			"trip":
				if r.room() > 0:
					stage = "cut"
					route = [Vector2(WEST, YARD), Vector2(float(r.data["spawn"]["x"]), YARD)]
				elif not route.is_empty():
					_go(hold, route[0], 0.2)
			"gate":
				if not route.is_empty():
					_go(hold, route[0], 0.2)
				elif not r.shut_in():
					out = r.tick if out == 0 else out
					hold["W"] = true                  # and out, over the fence
				elif not r.pen_faced():
					_go(hold, r.pen["gate"]["at"], 3.0)
				elif r.penned():
					hold["F"] = true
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
	if all_of_it:
		LAST = r.tick + 20
	while r.tick < LAST:
		_tick({})
	var file := ProjectSettings.globalize_path(PEN if all_of_it else SCENARIO).simplify_path()
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(SCENARIO).simplify_path()))
	inputs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["tick"] < b["tick"])
	s["id"] = "first-enclosure" if all_of_it else "first-minute"
	s["title"] = "Quadrillion Corn (3D), the first enclosure by keys: a popcorn sold, the hundred of the first field, its key, the gate, and out over the fallen fence" if all_of_it else "Quadrillion Corn (3D), a new game by keys and the mouse button: to the corn, ten cut by hand, popped, sold, and back to the corn"
	s["session"]["viewport"] = "1280x720"
	s["preconditions"] = [{"path": "tick", "op": "==", "value": 0}, {"path": "cents", "op": "==", "value": "0"}, {"path": "harvested", "op": "==", "value": 0}]
	s["inputs"] = inputs
	var kinds := {}
	for n in r.news:
		kinds[n["kind"]] = int(kinds.get(n["kind"], 0)) + 1
	s["assertions"] = [{"at": "end", "path": "cents", "op": "==", "value": str(r.cents)}, {"at": "end", "path": "harvested", "op": "==", "value": r.harvested}, {"at": "end", "path": "corn", "op": "==", "value": r.corn}]
	if all_of_it:
		s["assertions"].append_array([{"at": "end", "path": "enclosure.stands", "op": "==", "value": false}, {"at": "end", "path": "enclosure.pieces", "op": "==", "value": 0}, {"at": "end", "path": "keys.held", "op": "==", "value": 1}])
	for k in (["pen_key", "pen_turned", "pen_down"] if all_of_it else ["harvested", "hit", "popping", "sold"]):
		s["assertions"].append({"event": k, "count": kinds.get(k, 0)})
	s["end"]["max_ticks"] = LAST
	s["end"]["until"]["value"] = LAST
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(JSON.stringify(s, " ", false) + "\n")
	f.close()
	print("plan: %d inputs, %d harvested, $%d, corn %d, %d of news; at the end at %s with %d popcorn, %d in the tray, %d in the hopper, route %s" % [inputs.size(), r.harvested, r.cents / 100, r.corn, r.news_count, r.place(), r.popcorn, r.tray, r.hopper, route])
	quit(0 if r.cents > 0 and (not r.shut_in() and not r.in_pen(r.place()) if all_of_it else r.news_count <= 256) else 1)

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
	for id in r.field.cells_of(r.pen_field()):              # neither route leaves the first enclosure before its field is done
		if r.strikeable(id):
			var d: float = r.field.centre(id).distance_squared_to(r.place()) + (0.0 if r.field.hp[id] == 100 else -0.5)
			if d < least:
				least = d
				best = id
	return best
