extends SceneTree
## Step 27: a Corn save at a later stage, partly PLAYED by the game's own rules and partly SET (a fixture):
## - played: Sim enters farm_1 (the tutorial skipped) and hires a robot team, as Corn's unit tests do
##   (tests/unit/test_robots.gd), and steps until the farm is cleared, which unlocks the Frontier. The loader refuses an
##   area marked cleared with corn left, so this part is not written by hand;
## - set: money, then golden corn up to 5 on held and earned alike (as test_frontier.gd does; held + spent = earned).
## The game's own SaveStore.encode writes the file and its decode reads it back. The loader accepts other hand-made
## states (the Step 27 review loaded 15 golden with no source), so this is a fixture, not a legal progression. It is used
## only through game.quadrillion-corn.load_save, with --allow fixture, in an isolated session.
## Run it on a COPY of the game (Godot writes .godot/ into what it opens):
##   godot --headless --path <copy> --script /abs/make_save.gd -- <out file> [money cents] [ticks] [{"pos": [x, y], "work": ticks, "golden_ear": true}]
## With ticks it stops there (Step 35): the farm half cut, the robots on their way (0 or none: to its end). The last argument sets her place
## (and she works there for some ticks), or cuts a golden plant and puts her beside the ear: set, not played.

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 1:
		push_error("usage: -- <out file> [money cents]")
		quit(2)
		return
	var s: Object = (load("res://scripts/Sim.gd") as GDScript).new()
	s.enter_area("farm_1")
	s.money = 1_000_000
	for role in ["harvester", "harvester", "collector", "collector", "hauler"]:
		s.robots.hire(role)
	var ticks: int = 0
	while not s.cleared.has("farm_1") and ticks < (int(args[2]) if args.size() > 2 and int(args[2]) > 0 else 30 * 3600 * 8):
		s.step()
		ticks += 1
	print("FIXTURE played %d ticks (%.1f game hours): farm_1 cleared %s, golden earned %d" % [ticks, float(ticks) / 108000.0, str(s.cleared.has("farm_1")), int(s.golden_earned)])
	s.money = int(args[1]) if args.size() > 1 else 100_000_000_000
	if int(s.golden_earned) < 5:
		var add: int = 5 - int(s.golden_earned)
		s.golden += add
		s.golden_earned += add
	var set_by_hand: Dictionary = JSON.parse_string(args[3]) if args.size() > 3 else {}
	if bool(set_by_hand.get("golden_ear", false)):
		var inf: Dictionary = s.world.info(s.area)
		for i in int(inf["count"]):
			if (load("res://scripts/AreaGen.gd") as GDScript).call("is_golden", inf, i) and s.cut_plant(i):
				s.pos = s.golden_drops[0]["pos"] + Vector2(3.2, 3.2)
				break
	if set_by_hand.has("pos"):
		s.pos = Vector2(set_by_hand["pos"][0], set_by_hand["pos"][1])
	s.prev_pos = s.pos
	for i in int(set_by_hand.get("work", 0)):
		s.step()
	s._events.clear()
	var text: String = (load("res://scripts/SaveStore.gd") as GDScript).call("encode", s)
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var check: Dictionary = (load("res://scripts/SaveStore.gd") as GDScript).call("decode", text)
	print("FIXTURE %s area=%s money=%s golden=%d cleared=%s decodes=%s %s" % [args[0], s.area, str(s.money), s.golden, str(s.cleared.keys()), str(check.get("ok", false)), str(check.get("error", ""))])
	quit(0 if check.get("ok", false) else 3)
