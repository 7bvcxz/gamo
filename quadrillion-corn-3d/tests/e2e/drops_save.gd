extends SceneTree
## FIXTURE for tests/e2e/drops.mjs, tests/e2e/gun.mjs and the handset (#279, #282): farms after the first field, written as the game writes a save; nothing in them was earned here.
##   -- rake     a rake in the hand, before corn that falls at a stroke, a bag of ten
##   -- much     the second and the third field cut and all their 8,000 corn lying about the player, who has a rocket and a bag of 5,000
##   -- none     the same with none of it lying there: to compare with
##   -- gun      a farm as 0.1.12 wrote it: the gun in the hand with five popcorn left of the corn that went in, and forty corn in the bag (#282)
const Rules := preload("res://src/rules.gd")
const Save := preload("res://src/save.gd")

func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["world"]["layout"] = "regions"
	data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	data["robot_ways"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/robot_ways.json"))
	var r := Rules.new()
	r.begin(data, 7)
	var how: String = (OS.get_cmdline_user_args() + PackedStringArray(["rake"]))[0]
	_cut(r, "f00", 0)
	r.found = ["f00", "f01"]
	r.pen_at = r.PEN_GONE
	r.guide = r.asks.size()
	r.tick = 60000
	r.tools = {"rake": true, "rocket": true}
	var cells: PackedInt32Array = r.field.cells_of(_k(r, "f01"))
	if how == "rake":
		var id := cells[cells.size() / 2]
		for dz in range(-6, 8):
			for dx in range(-3, 4):
				var c: int = id + dz * r.field.grid + dx
				if r.field.hp[c] > 0 and dz > 0:
					r.field.hit(c, 100000)
					r.harvested += 1
				elif r.field.hp[c] > 0:
					r.field.hp[c] = 40
		var at: Vector2 = r.field.centre(id) + Vector2(0, 2.1)
		r.pos = Vector3(at.x, r.ground(at), at.y)
		r.pitch = -0.3
		r.held = "rake"
	elif how == "gun":
		r.tools["gun"] = true
		r.held = "gun"
		r.pos = Vector3(9.0, r.ground(Vector2(9.0, 0.4)), 0.4)
		r.corn = 40
		r.popcorn = 2
		r.ammo = 5
	else:
		_cut(r, "f01", 1 if how == "much" else 0)
		_cut(r, "f03", 1 if how == "much" else 0)
		r.found.append("f03")
		r.owned = {"bag": 8}
		var at: Vector2 = r.field.centre(cells[cells.size() / 2])
		r.pos = Vector3(at.x, r.ground(at), at.y)
		r.held = "rocket"
	r.yaw = 0.0
	var save: Dictionary = r.to_save()
	if how == "gun":
		save.erase("clip")
	Save.write(save, "user://drops_fixture.json", 1767000000)
	print("FIXTURE\t%s\t%d cut, %d lie" % [ProjectSettings.globalize_path("user://drops_fixture.json"), r.harvested, r.field.lying])
	quit()

func _k(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

func _cut(r: RefCounted, id: String, lies: int) -> void:
	var k := _k(r, id)
	for c: int in r.field.cells_of(k):
		r.field.hit(c, 100000)
		r.harvested += 1
		if lies == 1:
			r.field.lay(c)
	r._done(k, true)
