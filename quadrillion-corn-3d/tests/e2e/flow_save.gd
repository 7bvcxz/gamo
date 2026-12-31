extends SceneTree
## FIXTURE for tests/e2e/flow.mjs and the handset (#281): farms a step before the machine or the stall, written as the game writes a save; nothing in them
## was earned here.
##   -- small    23 corn in the bag, five popcorn done, hands for three; a step outside the machine's ring
##   -- large    500 popcorn in the hands and 5,000 corn in the bag; a step outside the stall's ring
const Rules := preload("res://src/rules.gd")
const Save := preload("res://src/save.gd")

func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["world"]["layout"] = "regions"
	data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	data["robot_ways"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/robot_ways.json"))
	var r := Rules.new()
	r.begin(data, 7)
	var large: bool = OS.get_cmdline_user_args().has("large")
	var k: int = r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f00")
	for c: int in r.field.cells_of(k):
		r.field.hit(c, 100000)
		r.harvested += 1
	r._done(k, true)
	r.found = ["f00"]
	r.pen_at = r.PEN_GONE
	r.guide = r.asks.size()
	r.tick = 60000
	r.made = 5
	r.owned = {"hand": 1, "bag": 8, "sack": 6} if large else {"hand": 1, "bag": 1}
	r.corn = 5000 if large else 23
	r.popcorn = 500 if large else 0
	r.tray = 0 if large else 5
	r.harvested = 100000
	var b: Dictionary = data["stall" if large else "machine"]
	var at := Vector2(float(b["x"]), float(b["z"]) + float(b["zone_m"]) + 0.7)
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.yaw = 0.0
	r.pitch = -0.1
	Save.write(r.to_save(), "user://flow_fixture.json", 1767000000)
	print("FIXTURE\t%s\t%d corn, %d popcorn" % [ProjectSettings.globalize_path("user://flow_fixture.json"), r.corn, r.popcorn])
	quit()
