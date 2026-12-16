extends SceneTree
## Step 28 part 2: generates Quadrillion Corn's time-equivalence route — a natural fresh run, played with legal input only
## (the game's own InputMap movement actions, move_*), from the tutorial through its gate into the first farm, a first sale
## there and the first golden ear (the rare reveal) picked up. It is the route `scenarios/natural-route.json` that
## `timescale/corn-matrix.json` records once and replays at every speed (architecture/PILOT_CORN.md §9).
##
## A bot plays the committed game under Studio's clock seam: the adapter attached in step mode, the physics rate the quantum's
## (30, as Studio's runner sets it under --fixed-fps 30), so Main._physics_process runs exactly one tick per frame — the same
## clock a Studio step session runs. Each frame, after the tick, the bot looks at the state (where the player, the corn, the
## ears, the seller and the golden plant are: read only) and holds the keys a player would for the next tick, as the browser
## bots of the game do with the stick (tests/e2e/play_tutorial.mjs, play_farm.mjs): stand while something is in reach, walk
## to the nearest ear or standing plant, to the gate once the key is held, to the seller when the basket is full, then to the
## farm's nearest golden plant and its ear. It writes no game state: what it records is the keys, as tick-indexed holds.
##
## Run it on a COPY of the game (Godot writes .godot/ into what it opens), with scratch XDG folders:
##   QC_NO_SAVE=1 XDG_DATA_HOME=<s> XDG_CONFIG_HOME=<s> XDG_CACHE_HOME=<s> \
##     godot --headless --audio-driver Dummy --fixed-fps 30 --path <copy> --script /abs/route_gen.gd -- <out.json> <abs adapter.gd>
## Output: the scenario file, and `ROUTE ...` lines (the milestones' ticks).
## ROUTE_GOAL=pad instead starts from the save the game loads from its (scratch) user folder — the later-stage fixture of
## tools/make_save.gd, written there first — and walks from the first farm onto its travel pad to farm_2 (run without
## QC_NO_SAVE, so the game loads it). It writes {start_tick, inputs: [{tick (counted from the load), action, kind, hold_ticks}],
## end} for corn-speed-28's later segment.

const KEYS := ["move_left", "move_right", "move_up", "move_down"]
const MAX_TICKS := 30000
const TAIL := 45                     # ticks after the golden ear is picked up: the route ends standing still


class Bot extends Node:
	var main: Node = null
	var adapter: Variant = null
	var adapter_path: String = ""
	var out_path: String = ""
	var iso: Script = null
	var area_gen: Script = null
	var held: Dictionary = {}          # action -> tick its current hold began
	var inputs: Array = []             # {tick, action, kind: hold, hold_ticks}
	var milestones: Dictionary = {}
	var last_pos: Vector2 = Vector2.ZERO
	var still: int = 0
	var side: int = 0                  # ticks left of a sidestep (stuck: walk across for a moment)
	var side_dir: Vector2 = Vector2.ZERO
	var done_at: int = -1
	var finished: bool = false
	var golden_target: Vector2 = Vector2.INF
	var goal: String = ""              # "" (the natural route) or "pad" (from a loaded save: onto farm_1's pad to farm_2)
	var t0: int = -1                   # the game's tick at the first frame (a loaded save's)

	func _process(_d: float) -> void:
		if finished or main == null or main.get("sim") == null:
			return
		if adapter == null:
			adapter = (load(adapter_path) as GDScript).new()
			adapter.attach(main, {"mode": "step"})       # Studio's step clock: the seam on, one tick per physics step
			iso = load("res://scripts/Iso.gd") as Script
			area_gen = load("res://scripts/AreaGen.gd") as Script
			print("ROUTE attached: studio_clock %s, physics rate %d" % [str(main.studio_clock), Engine.physics_ticks_per_second])
		var sim: Object = main.sim
		var t: int = int(sim.tick)
		if t0 < 0:
			t0 = t
			print("ROUTE start tick %d area %s load %s" % [t, String(sim.area), String(main.load_status)])
		_note(sim, t)
		if goal == "pad":
			if done_at < 0 and String(sim.area) == "farm_2":
				done_at = t
		elif done_at < 0 and int(sim.golden) >= 1:
			done_at = t
		if (done_at >= 0 and t >= done_at + TAIL) or t - t0 >= MAX_TICKS:
			_finish(t)
			return
		_hold(_keys_for(_want(sim)), t + 1)

	## What happened, by tick (the route's assertions are checked on the recorded baseline; these name the ticks).
	func _note(sim: Object, t: int) -> void:
		if not milestones.has("key") and bool(sim.key_awarded):
			milestones["key"] = t
		if not milestones.has("farm_1") and String(sim.area) == "farm_1":
			milestones["farm_1"] = t
		if not milestones.has("first_sale") and int(sim.sale_count) > 0:
			milestones["first_sale"] = t
		if not milestones.has("golden_drop") and not (sim.golden_drops as Array).is_empty():
			milestones["golden_drop"] = t
		if not milestones.has("golden_pickup") and int(sim.golden) >= 1:
			milestones["golden_pickup"] = t

	## The world direction to walk in, or ZERO to stand.
	func _want(sim: Object) -> Vector2:
		var me: Vector2 = sim.pos
		var target: Vector2 = Vector2.INF
		var stand := false
		var area: String = sim.area
		if goal == "pad":
			if area != "farm_1":
				return Vector2.ZERO
			var areas: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()["AREAS"]
			for pad: Dictionary in areas["farm_1"]["pads"]:
				if String(pad["to"]) == "farm_2":
					return Vector2(pad["pos"]) - me
			return Vector2.ZERO
		if area == "tutorial":
			if bool(sim.key_awarded) or int(sim.area_picked()) >= 100:
				# all of it picked up: line up on the gate's gap and walk out through it (the browser bot's way)
				target = Vector2(6.0, -6.5)
				if me.y > 1.2:
					target = Vector2(6.0, -1.0)
				elif absf(me.x - 6.0) > 0.5 and me.y > -2.4:
					target = Vector2(6.0, me.y - 0.8)
			else:
				var r := _harvest(sim, 1.3, 1.0)
				stand = r[0]
				target = r[1]
		elif area == "farm_1":
			if int(sim.golden) >= 1:
				stand = true
			elif not (sim.golden_drops as Array).is_empty():
				target = (sim.golden_drops[0] as Dictionary)["pos"]          # the golden ear: walk onto it until it is picked up
			elif int(sim.sale_count) == 0:
				var sp: Vector2 = sim.sell_point()
				var areas: Dictionary = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()["AREAS"]
				var in_range: bool = me.distance_to(sp) <= float(areas["farm_1"]["sell"]["range"]) - 0.2
				if int(sim.carried) >= int(sim.capacity) or (int(sim.carried) > 0 and in_range):
					if in_range and int(sim.carried) > 0:
						stand = true
					else:
						target = sp + Vector2(0.3, 1.6)                       # in front of the seller (the browser bot's spot)
				else:
					var r := _harvest(sim, 1.4, 1.05)
					stand = r[0]
					target = r[1]
			else:
				if golden_target == Vector2.INF:
					golden_target = _nearest_golden(sim)
				if me.distance_to(golden_target) <= 0.75:
					stand = true                                             # beside it: the auto-harvest cuts it
				else:
					target = golden_target
		else:
			stand = true
		if stand or target == Vector2.INF:
			return Vector2.ZERO
		var d: Vector2 = target - me
		if d.length() < 0.15:
			return Vector2.ZERO
		return d

	## Stand while an ear or a standing plant is in reach; else walk to the nearest ear, else the nearest standing plant.
	func _harvest(sim: Object, ear_r: float, plant_r: float) -> Array:
		var me: Vector2 = sim.pos
		var best_ear: Vector2 = Vector2.INF
		var can_take: bool = String(sim.area) == "tutorial" or int(sim.carried) < int(sim.capacity)   # the tutorial banks every ear
		for d: Dictionary in sim.drops:
			if String(d["area"]) != String(sim.area):
				continue
			var p: Vector2 = d["pos"]
			if can_take and me.distance_to(p) <= ear_r:
				return [true, Vector2.INF]
			if best_ear == Vector2.INF or me.distance_to(p) < me.distance_to(best_ear):
				best_ear = p
		var best_plant: Vector2 = Vector2.INF
		for r in [3.5, 8.0, 16.0, 40.0]:
			for p: Dictionary in sim.world.plants_near(String(sim.area), me, r):
				if bool(p["cut"]):
					continue
				var pp: Vector2 = p["pos"]
				if me.distance_to(pp) <= plant_r:
					return [true, Vector2.INF]
				if best_plant == Vector2.INF or me.distance_to(pp) < me.distance_to(best_plant):
					best_plant = pp
			if best_plant != Vector2.INF:
				break
		if best_ear != Vector2.INF and can_take:
			return [false, best_ear]
		return [false, best_plant]

	## The farm's golden plant nearest the seller (AreaGen.golden_ids: fixed places, at most 3 an area).
	func _nearest_golden(sim: Object) -> Vector2:
		var info: Dictionary = sim.world.info("farm_1")
		var sp: Vector2 = sim.sell_point()
		var best: Vector2 = Vector2.INF
		for i in area_gen.call("golden_ids", info):
			var p: Vector2 = area_gen.call("plant_pos", info, int(i))
			if best == Vector2.INF or sp.distance_to(p) < sp.distance_to(best):
				best = p
		print("ROUTE golden plant at (%.2f, %.2f)" % [best.x, best.y])
		return best

	## The keys a player holds to walk in world direction `d`: its screen direction in eight ways (the InputMap gives the
	## game a key's full strength; two keys a diagonal). Stuck against something: walk across it for a moment.
	func _keys_for(d: Vector2) -> Array:
		var me: Vector2 = main.sim.pos
		if d == Vector2.ZERO:
			still = 0
			side = 0
			last_pos = me
			return []
		if side > 0:
			side -= 1
			d = side_dir
		elif me.distance_to(last_pos) < 0.004:
			still += 1
			if still >= 8:
				still = 0
				side = 18
				side_dir = Vector2(-d.y, d.x) if (int(main.sim.tick) / 64) % 2 == 0 else Vector2(d.y, -d.x)
				d = side_dir
		else:
			still = 0
		last_pos = me
		var s: Vector2 = (iso.call("to_screen", d) as Vector2).normalized()
		var keys: Array = []
		if s.x > 0.38:
			keys.append("move_right")
		elif s.x < -0.38:
			keys.append("move_left")
		if s.y > 0.38:
			keys.append("move_down")
		elif s.y < -0.38:
			keys.append("move_up")
		return keys

	## Hold exactly `keys` from tick `t`: a key let go ends its hold (recorded with its length), a new key starts one.
	func _hold(keys: Array, t: int) -> void:
		for a in KEYS:
			var want: bool = keys.has(a)
			if want and not held.has(a):
				held[a] = t
				Input.action_press(a)
			elif not want and held.has(a):
				inputs.append({"tick": int(held[a]), "action": a, "kind": "hold", "hold_ticks": t - int(held[a])})
				held.erase(a)
				Input.action_release(a)

	func _finish(t: int) -> void:
		finished = true
		_hold([], t + 1)
		inputs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tick"]) < int(b["tick"]) or (int(a["tick"]) == int(b["tick"]) and String(a["action"]) < String(b["action"])))
		var sim: Object = main.sim
		if goal == "pad":
			var rel: Array = []
			for i: Dictionary in inputs:
				rel.append({"tick": int(i["tick"]) - t0, "action": i["action"], "kind": "hold", "hold_ticks": int(i["hold_ticks"])})
			var pf := FileAccess.open(out_path, FileAccess.WRITE)
			pf.store_string(JSON.stringify({"goal": "pad", "start_tick": t0, "end": t - t0, "area": String(sim.area), "inputs": rel}, "  ", false) + "\n")
			pf.close()
			print("ROUTE pad end %d (from %d) inputs %d area %s" % [t - t0, t0, rel.size(), String(sim.area)])
			get_tree().quit(0)
			return
		var end_tick: int = t
		var doc := {
			"format": "gamo-scenario", "format_version": 1, "id": "natural-route",
			"title": "Corn's time-equivalence route (Step 28 part 2): a fresh game, movement keys only - the tutorial and its key, the gate, the first farm, a basket sold, the farm's nearest golden ear picked up (tools/route_gen.gd)",
			"tags": ["timescale", "equivalence", "natural", "corn"], "kind": "play", "start": {"fresh": true},
			"session": {"mode": "step", "runtime": "native-headless"},
			"preconditions": [{"path": "area.name", "op": "==", "value": "tutorial"}, {"path": "tick", "op": "==", "value": 0}],
			"fixtures": [], "artifacts": {"replay": "on_failure", "checkpoint_on_failure": true, "screenshot_on_failure": false},
			"inputs": inputs,
			"end": {"until": {"path": "tick", "op": ">=", "value": end_tick}, "max_ticks": end_tick, "wall_deadline_ms": 1800000, "stall_ms": 60000},
			"assertions": [
				{"at": "end", "path": "area.name", "op": "==", "value": "farm_1"},
				{"at": "end", "path": "keys.tutorial_key_awarded", "op": "==", "value": true},
				{"at": "end", "path": "golden.held", "op": ">=", "value": 1},
				{"at": "end", "path": "economy.sale_count", "op": ">=", "value": 1},
				{"event": "key", "count": 1}, {"event": "gate_open", "count": 1}, {"event": "area_change", "count": 1},
				{"event": "sale", "min": 1}, {"event": "golden_drop", "min": 1}, {"event": "golden_pickup", "min": 1},
				{"event": "hit", "min": 100}, {"event": "pickup", "min": 100}],
		}
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(doc, "  ", false) + "\n")
		f.close()
		print("ROUTE end %d inputs %d milestones %s money %s sold %s golden %d area %s" % [end_tick, inputs.size(), JSON.stringify(milestones), str(sim.money), str(sim.sold), int(sim.golden), String(sim.area)])
		print("ROUTE wrote %s" % out_path)
		get_tree().quit(0)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <out scenario.json> <abs adapter.gd>")
		quit(2)
		return
	Engine.physics_ticks_per_second = 30          # as Studio's runner does under --fixed-fps 30 (the quantum 1/30)
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	var bot := Bot.new()
	bot.process_priority = -1000                  # before Main: its decisions are for the next physics step's tick
	bot.out_path = args[0]
	bot.adapter_path = args[1]
	bot.goal = OS.get_environment("ROUTE_GOAL")
	root.add_child(bot)
	root.add_child(main)
	bot.main = main
