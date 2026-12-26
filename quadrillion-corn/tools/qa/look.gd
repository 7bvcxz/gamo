extends SceneTree
## Contact sheets of CONSECUTIVE rendered frames of the real game, one frame per simulation tick, from a fixture that is the same every
## time -- so a "before" and an "after" of the same scene can be laid side by side (#188, #192, #193).
##   xvfb-run -a -s "-screen 0 960x540x24" godot --path . --fixed-fps 30 --script res://tools/qa/look.gd -- <out dir> <scene> [scene ...]
## Scenes: tool:<id>  collect  golden  robots  depot  popcorn  seasoner  gate  key  walk  view:<area>:<x>:<y>
## It needs a renderer (the headless one draws nothing). QC_NO_SAVE is set here: it never reads or writes a player's save.

const TOOLS := ["pitchfork", "rake", "knife", "boomerang", "vacuum", "grenade", "cannon", "laser", "airstrike", "giant_bomb"]
const CELL := Vector2i(300, 260)

const Defs = preload("res://scripts/Defs.gd")

var main: Node
var out_dir: String
var ticking: bool = false


func _initialize() -> void:
	OS.set_environment("QC_NO_SAVE", "1")
	_run()


func _dev(d: Dictionary) -> void:
	main._apply_dev(JSON.stringify(d))


## One tick of the game and the one frame that shows it. The engine's own steps are off (_fresh): nothing here depends on how fast it draws.
func _tick() -> void:
	if ticking:
		main._physics_process(Defs.TICK)
		main._process(Defs.TICK)
	await process_frame


func _wait(n: int) -> void:
	for i in n:
		await _tick()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	for i in range(1, args.size()):
		await _scene(args[i])
	quit(0)


func _fresh() -> void:
	ticking = false
	if main != null:
		main.queue_free()
		await _wait(2)
	main = load("res://scenes/Main.tscn").instantiate()
	main.persist = false
	root.add_child(main)
	await _wait(3)
	main.studio_seam(true, Callable())
	main.set_physics_process(false)
	main.set_process(false)
	ticking = true
	await _wait(2)


## `n` frames in a row, cropped round `centre` (a function: the camera moves), `every` ticks apart, `cols` to a row.
func _sheet(fname: String, n: int, centre: Callable, every: int = 1, cols: int = 5, cell: Vector2i = CELL) -> void:
	var sheet := Image.create(cols * cell.x, ((n + cols - 1) / cols) * cell.y, false, Image.FORMAT_RGB8)
	for i in n:
		await RenderingServer.frame_post_draw
		var im: Image = root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		var c: Vector2 = centre.call()
		var o := Vector2i(clampi(int(c.x) - cell.x / 2, 0, im.get_width() - cell.x), clampi(int(c.y) - cell.y / 2, 0, im.get_height() - cell.y))
		sheet.blit_rect(im, Rect2i(o, cell - Vector2i(2, 2)), Vector2i((i % cols) * cell.x, (i / cols) * cell.y))
		await _wait(every)
	sheet.save_png("%s/%s.png" % [out_dir, fname])
	print("sheet ", fname)


func _player() -> Vector2:
	return main.view.player_screen() + Vector2(0.0, -40.0)


func _at(world: Vector2, lift: float) -> Callable:
	return func() -> Vector2: return main.view.position + main.view._to_view(world) + Vector2(0.0, -lift)


func _scene(s: String) -> void:
	await _fresh()
	var sim = main.sim
	var part: PackedStringArray = s.split(":")
	match part[0]:
		"tool":
			var id: String = part[1]
			_dev({"area": "farm_1", "money": 60000000, "levels": {"carry_capacity": 30}, "auto": false})
			for t in TOOLS:
				sim.buy_tool(t)
			var slot: String = "pickup" if id in ["rake", "vacuum"] else "harvest"
			sim.unequip("harvest")
			sim.unequip("pickup")
			sim.equip(id)
			sim.pos = Vector2(243.0, 28.0)
			sim.prev_pos = sim.pos
			if slot == "pickup":
				_dev({"cut_near": 6})
			await _wait(30)
			_dev({"auto": true})
			main.sim.set_auto_work(true)
			var swung: int = sim.swings
			var held: int = sim.carried
			for i in 90:
				if (slot == "harvest" and sim.swings > swung) or (slot == "pickup" and sim.carried > held):
					break
				await _tick()
			await _sheet("tool-" + id, 20, _player)
		"collect":
			# harvesting and collecting are two actions (#192): the tool cuts, an ear lies on the ground, and a later pickup takes it
			_dev({"area": "farm_1", "auto": false, "levels": {"harvest_damage": 2}})
			sim.owned["pitchfork"] = true
			sim.equipped["harvest"] = "pitchfork"
			sim._apply_levels()
			sim.pos = Vector2(231.0, 46.9)
			sim.prev_pos = sim.pos
			await _wait(30)
			main.sim.set_auto_work(true)
			for i in 90:
				if sim.swings > 0:
					break
				await _tick()
			var noted := func() -> Vector2:
				print("tick %d swings %d on the ground %d carried %d" % [sim.tick, sim.swings, sim.drops.size(), sim.carried])
				return _player()
			await _sheet("collect", 40, noted, 2, 8)
		"golden":
			_dev({"area": "farm_1", "auto": false})
			var inf: Dictionary = sim.world.info("farm_1")
			var AreaGen: GDScript = load("res://scripts/AreaGen.gd")
			var g: int = -1
			for i in 4000:
				if AreaGen.is_golden(inf, i):
					g = i
					break
			sim.pos = AreaGen.plant_pos(inf, g) + Vector2(0.9, 0.6)
			sim.prev_pos = sim.pos
			await _wait(40)
			sim.cut_plant(g)
			await _wait(1)
			await _sheet("golden", 40, _player, 1, 8)
		"robots", "depot":
			_dev({"area": "farm_1", "auto": false})
			sim.pos = Vector2(236.0, 49.0)
			sim.prev_pos = sim.pos
			_dev({"robots": {"money": 100000000, "hire": ["harvester", "harvester", "collector", "collector", "hauler"]}})
			await _wait(part[1].to_int() if part.size() > 1 else 600)
			var b: Dictionary = sim.robots.bots[0]
			if part[0] == "depot":
				await _sheet("depot", 1, _at(sim.robots.depot_site("farm_1"), 20.0), 1, 1, Vector2i(700, 420))
				return
			sim.pos = (b["pos"] as Vector2) + Vector2(1.2, 1.4)
			sim.prev_pos = sim.pos
			await _wait(20)
			await _sheet("robots", 30, _player, 2, 6)
		"popcorn", "seasoner":
			_dev({"area": "farm_1", "auto": false, "talents": {"learn": ["factory", "seasoning"] if part[0] == "seasoner" else ["factory"]}})
			var site: Vector2 = Defs.processor_site("farm_1")
			sim.pos = site + Vector2(-1.4, 1.9)
			sim.prev_pos = sim.pos
			await _wait(20)
			await _sheet(part[0] + "-idle", 1, _at(site, 50.0), 1, 1, Vector2i(520, 380))
			sim.processor_of("farm_1")["in"] = 12
			sim.processor_of("farm_1")["pop"] = 3
			await _wait(3)
			await _sheet(part[0] + "-work", 12, _at(site + Vector2(0.6, 0.0), 40.0), 4, 4, Vector2i(420, 320))
		"gate":
			sim.pos = Vector2(6.0, -1.6)
			sim.prev_pos = sim.pos
			_dev({"auto": false})
			await _wait(30)
			await _sheet("gate-locked", 1, _player, 1, 1, Vector2i(560, 420))
			sim.has_key = true
			for i in 60:                      # she walks up to it with the key
				if not sim.gate_locked("tutorial"):
					break
				_dev({"move": [0.4, -1.0]})
				await _tick()
			_dev({"move": null})
			await _sheet("gate-opens", 20, _player, 2)
		"key":
			_dev({"auto": false})
			await _wait(10)
			sim.emit({"t": "key"})
			sim.has_key = true
			await _sheet("key", 20, _player, 2)
		"walk":
			# eight ways, four frames of each, on the open yard
			_dev({"area": "farm_1", "auto": false})
			for q in 8:
				sim.pos = Vector2(243.0, 53.0)
				sim.prev_pos = sim.pos
				var d := Vector2.from_angle(float(q) / 8.0 * TAU)
				_dev({"move": [d.x, d.y]})
				await _wait(16)
				await _sheet("walk-%d" % q, 8, _player, 2, 8, Vector2i(150, 150))
			_dev({"move": null})
		"view":
			if part.size() > 1 and part[1] != "tutorial":
				_dev({"area": part[1], "auto": false})
			else:
				_dev({"auto": false})
			if part.size() > 3:
				sim.pos = Vector2(part[2].to_float(), part[3].to_float())
				sim.prev_pos = sim.pos
			await _wait(40)
			await _sheet("view-%s" % "-".join(part.slice(1)), 1, func() -> Vector2: return Vector2(480, 270), 1, 1, Vector2i(960, 540))
