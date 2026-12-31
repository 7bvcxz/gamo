extends SceneTree
## FIXTURE for tests/e2e/robot.mjs: a farm after the first field, two metres before the robot's shed, looking at it, with $410 (none of it earned here).
## With `-- field`: the robot was bought and works in the second field, and the player stands in the third.
## With `-- beside`: it cuts in the second field and the player stands three metres behind it. With `-- beside left`: as near as there is an open place (who
## stands among corn is set down in the yard when a farm is read), turned so that it is to the player's left; `-- beside right`: to the right. Written as the game writes a save.
## With `-- porter`: for tests/e2e/porter.mjs (#284). The robot rests, the second one is for sale before the player, and 12 popcorn wait in the tray.
const Rules := preload("res://src/rules.gd")
const Save := preload("res://src/save.gd")

func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["world"]["layout"] = "regions"
	data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	data["robot_ways"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/robot_ways.json"))
	var r := Rules.new()
	r.begin(data, 7)
	var k: int = r.field.starter()
	for c: int in r.field.cells_of(k):
		r.field.hp[c] = 0
	r.field.cut[k] = int(r.field.clusters[k]["size"])
	r._done(k)
	r.found = ["f00", "f01", "f03"]
	r.pen_at = r.PEN_GONE
	r.guide = r.asks.size()
	r.harvested = 100
	r.tick = 60000
	r.cents = 41000
	var at: Vector2 = r.shed_at() + Vector2(0, -2.0)
	var to: Vector2 = r.shed_at()
	if "field" in OS.get_cmdline_user_args():
		r.pos = Vector3(at.x, r.ground(at), at.y)
		r.yaw = PI
		r._shed(true)
		for i in 2400:
			r.step()
		at = r.bot.way(r, "f03")["at"].back()
		var middle: Vector2 = Vector2.ZERO
		var cells: Array = Array(r.field.cells_of(r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f03")))
		for c: int in cells:
			middle += r.field.centre(c) / cells.size()
		to = middle
	if "porter" in OS.get_cmdline_user_args():
		r.own_robot()
		r.bot.rests = true
		r.cents = 76000
		r.made = 12
		r.tray = 12
		at = r.porter_at() + Vector2(0.3, 2.0)
		to = r.porter_at()
		r.pitch = -0.2
	if "beside" in OS.get_cmdline_user_args():
		r.found = ["f00", "f01"]
		r.pos = Vector3(at.x, r.ground(at), at.y)
		r.yaw = PI
		r._shed(true)
		for i in 12000:
			r.step()
			if r.bot.cargo >= 9 and r.bot.aim >= 0 and r.bot.path.is_empty():
				break
		at = r.bot.at + Vector2(1.8, 2.9)
		to = r.bot.at
		r.pitch = -0.28
		for side: String in ["left", "right"]:
			if side in OS.get_cmdline_user_args():
				var best := 1e9
				for z in range(-6, 7):
					for x in range(-6, 7):
						var c: int = r.field.at(r.bot.at) + z * r.field.grid + x
						var d: float = r.field.centre(c).distance_to(r.bot.at)
						if d > 1.4 and d < best and r.field.hp[c] <= 0 and r.plan.walkable(c):
							best = d
							at = r.field.centre(c)
				var way: Vector2 = r.bot.at - at
				to = at + (Vector2(-way.y, way.x) if side == "left" else Vector2(way.y, -way.x))
	r.pos = Vector3(at.x, r.ground(at), at.y)
	r.yaw = atan2(at.x - to.x, at.y - to.y)
	r.step()
	Save.write(r.to_save(), "user://robot_fixture.json", 1767000000)
	print("FIXTURE\t%s\trobot %s, offered %s, wanted %d" % [ProjectSettings.globalize_path("user://robot_fixture.json"), r.robot, r.robot_offered(), r.robot_wanted()])
	quit()
