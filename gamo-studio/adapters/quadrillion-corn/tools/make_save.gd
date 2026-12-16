extends SceneTree
## Step 27: a Corn save at a later stage, PLAYED by the game's own rules, not written by hand. The game's loader refuses an
## inconsistent save (an area marked cleared whose corn was not all picked up), so the state is earned:
## - Sim enters farm_1 and hires a robot team, as Corn's unit tests do (tests/unit/test_robots.gd);
## - it steps until the farm is cleared, which unlocks the Frontier.
## Then the run is given money for purchases and golden corn up to 5. Golden is added to held and earned alike, as
## test_frontier.gd does, so held + spent = earned stays exact. The game's own SaveStore.encode writes the file, and its
## decode reads it back. It is a fixture: used only through game.quadrillion-corn.load_save, with --allow fixture,
## in an isolated session.
## Run it on a COPY of the game (Godot writes .godot/ into what it opens):
##   godot --headless --path <copy> --script /abs/make_save.gd -- <out file> [money cents]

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
	while not s.cleared.has("farm_1") and ticks < 30 * 3600 * 8:
		s.step()
		ticks += 1
	print("FIXTURE played %d ticks (%.1f game hours): farm_1 cleared %s, golden earned %d" % [ticks, float(ticks) / 108000.0, str(s.cleared.has("farm_1")), int(s.golden_earned)])
	s.money = int(args[1]) if args.size() > 1 else 100_000_000_000
	if int(s.golden_earned) < 5:
		var add: int = 5 - int(s.golden_earned)
		s.golden += add
		s.golden_earned += add
	var text: String = (load("res://scripts/SaveStore.gd") as GDScript).call("encode", s)
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var check: Dictionary = (load("res://scripts/SaveStore.gd") as GDScript).call("decode", text)
	print("FIXTURE %s area=%s money=%s golden=%d cleared=%s decodes=%s %s" % [args[0], s.area, str(s.money), s.golden, str(s.cleared.keys()), str(check.get("ok", false)), str(check.get("error", ""))])
	quit(0 if check.get("ok", false) else 3)
