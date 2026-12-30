extends SceneTree
## FIXTURE for tests/e2e/gates.mjs: a farm in the world of regions that stands two metres before the first gate and looks at it, with one key
## (two fields cut by this script) or, with `-- nokey`, with none. It is written as the game writes a save; the test puts it where the browser
## keeps saves. Earning the key by play takes ten to twenty-seven minutes of the game's clock (tests/play/session.gd WORLD=regions does that).
const Rules := preload("res://src/rules.gd")
const Save := preload("res://src/save.gd")

func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["world"]["layout"] = "regions"
	data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	var r := Rules.new()
	r.begin(data, 7)
	if not "nokey" in OS.get_cmdline_user_args():
		for id: String in ["f00", "f01"]:
			var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)
			for c in r.field.cells_of(k):
				r.field.hp[c] = 0
			r.field.cut[k] = int(r.field.clusters[k]["size"])
			r._done(k)
	r.pen_at = r.PEN_GONE                              # and the enclosure it began in (#265) is down
	r.guide = r.asks.size()                            # the first run is over
	r.harvested = 3100 if r.keys_held() > 0 else 12
	r.corn = 4
	r.tick = 60000
	var gate: Dictionary = r.plan.gate_place(r.plan.gates[0])
	var at: Vector2 = (gate["at"] as Vector2) - (gate["through"] as Vector2) * 2.0
	r.pos = Vector3(at.x, 0, at.y)
	r.yaw = atan2(-(gate["through"] as Vector2).x, -(gate["through"] as Vector2).y)
	Save.write(r.to_save(), "user://gate_fixture.json", 1767000000)
	print("FIXTURE\t%s\tkeys %d, the gate that is faced %d" % [ProjectSettings.globalize_path("user://gate_fixture.json"), r.keys_held(), r.gate_faced()])
	quit()
