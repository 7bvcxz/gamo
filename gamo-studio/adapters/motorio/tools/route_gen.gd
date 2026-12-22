extends SceneTree
## Step 29: generates Motorio's routes for Studio: a run played from the title with the keyboard only, in the game's own words a
## new player's: the opening left with Escape, the case searched, the hut made at the fire and put up, the pickaxe, the first
## stones, the first cat thawed and put to work, and on toward iron.
##
## Who plays: the game's own planner (tools/agent/mind.gd: what to do next, read from the state) with another pair of hands. The
## game's harness (tools/agent/body.gd) walks with an analogue stick and writes facing, tool, cursor and machines directly.
## These hands have a keyboard: W A S D as the movement actions and Shift, and Z X R B 1-3 and the arrows as keys, each pressed
## and released at a tick. A check that a press did what was meant reads the state, as an eye would. Nothing is written.
##
## The clock is Studio's: each tick is the inputs, the body's physics step and every node's _process at 1/60 s, in the order the
## engine runs them, with Studio's adapter attached (the entropy pin). The keys, played by a Studio session at any speed, must
## give the same states: the hashes in the output say what they were here.
##
## Run on a COPY of the game with scratch XDG folders:
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path <copy> --script <abs>/route_gen.gd -- --adapter <abs adapter.gd>
##     --out <file.json> [--id fresh-play] [--until first_automation|mining_rig|conveyor|second_day|first_iron|...] [--tail 600] [--wait 30] [--cap-minutes 40] [--title "..."]
## `--wait` is the tick the first key falls: the game draws its world then, so another wait is another world.
## Output: a scenario (contracts/scenario.schema.json) and `<out>.trace.json`: milestones by tick, hashes every 600 ticks.

const DT := 1.0 / 60.0
const MOVES := ["move_left", "move_right", "move_up", "move_down", "sprint"]
const KEYS := {"Z": KEY_Z, "X": KEY_X, "R": KEY_R, "B": KEY_B, "1": KEY_1, "2": KEY_2, "3": KEY_3, "Up": KEY_UP, "Down": KEY_DOWN, "Escape": KEY_ESCAPE, "Enter": KEY_ENTER}

# ---- The keyboard and the clock ------------------------------------------------------------------------------------------------

class Board extends RefCounted:
	var main: Node2D
	var adapter: RefCounted
	var tick := 0
	var inputs: Array = []           # [{tick, name, hold_ticks}] in the order the keys went down
	var held := {}                   # name -> its place in inputs
	var want := {}                   # what the hands hold for the next tick
	var procs: Array = []
	var hashes: Array = []
	var cap := 1 << 60

	func setup(main_ref: Node2D, adapter_ref: RefCounted) -> void:
		main = main_ref
		adapter = adapter_ref
		_collect(main)

	## Every node with a _process of its own, in tree order: the order the engine calls them in (all have priority 0).
	func _collect(n: Node) -> void:
		var s: Script = n.get_script()
		if s != null and s.get_script_method_list().any(func(m: Dictionary) -> bool: return String(m["name"]) == "_process"):
			procs.append(n)
		for c in n.get_children():
			_collect(c)

	func _send(name: String, pressed: bool) -> void:
		if name in MOVES:
			var a := InputEventAction.new()
			a.action = name
			a.pressed = pressed
			a.strength = 1.0 if pressed else 0.0
			Input.parse_input_event(a)
		else:
			var k := InputEventKey.new()
			k.keycode = KEYS[name]
			k.physical_keycode = KEYS[name]
			k.pressed = pressed
			Input.parse_input_event(k)
		Input.flush_buffered_events()

	func step() -> void:
		var t := tick + 1
		adapter.before_inputs(t)
		for name in held.keys():
			if not want.has(name):
				inputs[held[name]]["hold_ticks"] = t - int(inputs[held[name]]["tick"])
				held.erase(name)
				_send(name, false)
		for name in want:
			if not held.has(name):
				held[name] = inputs.size()
				inputs.append({"tick": t, "name": name, "hold_ticks": 1})
				_send(name, true)
		adapter.before_tick()
		main.player._physics_process(DT)
		for n in procs:
			n._process(DT)
		tick = t
		if tick % 600 == 0:
			hashes.append({"tick": tick, "sha256": adapter.state_hash()})

	func steps(n: int) -> void:
		for _i in n:
			step()

	func hold(names: Array) -> void:
		want.clear()
		for n in names:
			want[n] = true

	## One press of a key, and the tick after it that lets it go.
	func tap(name: String, ticks := 1) -> void:
		hold([name])
		steps(ticks)
		hold([])
		step()

# ---- The hands ---------------------------------------------------------------------------------------------------------------------

class Hands extends "res://tools/agent/body.gd":
	var board: Board

	func use(b: Board) -> void:
		board = b

	func run(seconds: float, doing: String = "") -> void:
		var was: String = activity
		if doing != "":
			activity = doing
		for _i in maxi(1, roundi(seconds * 60.0)):
			board.step()
			clock += DT
			if telemetry != null:
				telemetry.tick(activity, DT)
		activity = was

	func _tick(n := 1) -> void:
		for _i in n:
			board.step()
			clock += DT

	func _tap(key: String, ticks := 1) -> void:
		board.tap(key, ticks)
		clock += DT * (ticks + 1)

	func _toward(to: Vector2, dead: float) -> Array:
		var d: Vector2 = to - main.player.position
		var out: Array = []
		if absf(d.x) > dead:
			out.append("move_right" if d.x > 0.0 else "move_left")
		if absf(d.y) > dead:
			out.append("move_down" if d.y > 0.0 else "move_up")
		return out

	func _follow(route: Array[Vector2i], budget: float) -> String:
		var spent := 0.0
		for next: Vector2i in route:
			var target: Vector2 = nav.safe_point(next)
			var stuck := 0
			while main.player.position.distance_to(target) > 6.0:
				if spent >= budget:
					board.hold([])
					return TIMEOUT
				var before: Vector2 = main.player.position
				# held up by a corner: her body overlaps it by a pixel, so take the last pixel across, at a walk
				board.hold(_toward(target, 2.5) + ["sprint"] if stuck == 0 else _toward(target, 0.6))
				_tick()
				spent += DT
				if main.player.position.distance_to(before) < 0.1:
					stuck += 1
					if stuck > 30:
						board.hold([])
						_tick(2)
						return "REPLAN"
				else:
					stuck = 0
		board.hold([])
		_tick(2)
		return OK

	func settle(cell: Vector2i, _patience: float = 0.6) -> void:
		var target: Vector2 = nav.safe_point(cell)
		for _i in 90:
			var dirs := _toward(target, 0.8)
			if dirs.is_empty():
				break
			var before: Vector2 = main.player.position
			board.hold(dirs)
			_tick()
			board.hold([])
			_tick()
			if main.player.position.distance_to(before) < 0.02:
				break
		board.hold([])
		_tick(2)

	## Look that way: a tick of the key turns her (and moves her under half a pixel).
	func look(dir: Vector2i) -> bool:
		if main.player.facing != dir:
			board.hold(["move_right" if dir.x > 0 else "move_left" if dir.x < 0 else "move_down" if dir.y > 0 else "move_up"])
			_tick()
			board.hold([])
			_tick(2)
		return main.player.facing == dir

	func face(target: Vector2i) -> void:
		var d: Vector2i = target - main.player.cell()
		if d != Vector2i.ZERO:
			look(Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y)))

	func move_near_rect(rect: Rect2i, budget: float = 60.0, keep_clear: bool = false) -> String:
		for _try in 3:
			var plan: Dictionary = nav.interaction_rect(main.player.cell(), rect, keep_clear)
			if plan.is_empty():
				return BLOCKED
			if main.player.cell() != plan["stand"]:
				var verdict: String = move_to(plan["stand"], budget)
				if verdict != OK:
					return verdict
			settle(plan["stand"])
			if look(plan["face"]) and main.player.cell() == plan["stand"]:
				return OK
		return FAILED

	## Hands that will not swing: with the pickaxe up and a seam in reach, a tap of Z is a swing. Another tool, then.
	func _quiet() -> void:
		if main.holding_pickaxe() and sim.can_hand_mine(main._hand_target()) and main.tool_unlocked(main.TOOL_BUILD_GUN):
			equip_tool(main.TOOL_BUILD_GUN)
		elif main.holding_build_gun() and main._gun_builds_here():
			equip_tool(main.TOOL_PICKAXE)

	## The nearest place beside `rect` where none of the four cells she would stand on is `bad`, and look at the rect from it.
	func _stand_beside(rect: Rect2i, bad: Callable) -> bool:
		var stands: Array[Vector2i] = []
		for stand: Vector2i in Grid.edge_cells(rect):
			if nav.walkable(stand) and not Grid.near_block(nav.safe_point(stand)).any(bad):
				stands.append(stand)
		stands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - main.player.cell()).length_squared() < (b - main.player.cell()).length_squared())
		for stand: Vector2i in stands.slice(0, 4):
			if move_to(stand, 40.0) != OK:
				continue
			settle(stand)
			var near := Vector2i(clampi(stand.x, rect.position.x, rect.end.x - 1), clampi(stand.y, rect.position.y, rect.end.y - 1))
			if look(near - stand):
				return true
		return false

	func interact(target: Vector2i, budget: float = 60.0) -> String:
		var verdict: String = move_near(target, budget)
		if verdict != OK:
			interaction_failures += 1
			return verdict
		_quiet()
		if main.holding_pickaxe() and sim.can_hand_mine(main._hand_target()):
			# on the edge of a seam the pickaxe in her hand swings at what is under her feet (Main._hand_target): step off it
			_stand_beside(nav.footprint(target), func(c: Vector2i) -> bool: return sim.can_hand_mine(c))
		_tap("Z", 2)
		run(0.15, "interacting")
		return OK

	func hold_interact(target: Vector2i, done: Callable, patience: float = 12.0) -> String:
		var verdict: String = move_near(target, 60.0)
		if verdict != OK:
			interaction_failures += 1
			return verdict
		return OK if _hold_z(done, patience, "interacting") else TIMEOUT

	func _hold_z(done: Callable, patience: float, doing: String) -> bool:
		var spent := 0.0
		board.hold(["Z"])
		while not done.call() and spent < patience and (sim.is_warm(main.player.cell()) or not sim.base_placed or main.player.warmth > 30.0):
			run(0.1, doing)
			spent += 0.1
		board.hold([])
		_tick(2)
		return done.call()

	func mine(seam: Vector2i, patience: float = 18.0) -> String:
		if not sim.has_ore(seam):
			return INVALID
		if not sim.can_touch(seam):
			return BLOCKED
		var item_type: int = sim.ore_type_at(seam)
		if equip_tool(main.TOOL_PICKAXE) != OK:
			return INVALID
		# from the warm side when there is one: what a swing breaks off falls at her feet, and with one of her four cells frozen
		# she cannot take it up again (Main._collect_ground)
		if not _stand_beside(Sim.ore_rect(sim.ore_origin_at(seam)), func(c: Vector2i) -> bool: return main._frozen_out_there(c)):
			var verdict: String = move_near(seam, 60.0)
			if verdict != OK:
				interaction_failures += 1
				return verdict
		var before: int = int(sim.collected.get(item_type, 0))
		# one swing is ten seconds, and it is over when its ring starts again: what it broke off is then in her bag or on the snow
		var ring := [0.0]
		_hold_z(func() -> bool:
			var again: bool = sim.hand_progress < ring[0] - 0.5
			ring[0] = sim.hand_progress
			return again or int(sim.collected.get(item_type, 0)) > before, patience, "mining")
		_tick(4)
		if int(sim.collected.get(item_type, 0)) == before:
			_fetch(item_type)
		collect_loose()
		return OK if int(sim.collected.get(item_type, 0)) > before else TIMEOUT

	## What a swing breaks off falls at her feet, and at the edge of the warm ground she cannot take it: one cell of the four she
	## stands on is frozen, and that is all she hears (Main._collect_ground). Stand beside it on the warm side.
	func _fetch(item_type: int) -> void:
		for cell: Vector2i in sim.ground.keys():
			if int(sim.ground[cell]) != item_type or Vector2(cell - main.player.cell()).length() >= 6.0:
				continue
			for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				var stand: Vector2i = cell + d
				var under: Array[Vector2i] = Grid.near_block(nav.safe_point(stand))
				if not nav.walkable(stand) or not under.has(cell) or under.any(func(c: Vector2i) -> bool: return main._frozen_out_there(c)):
					continue
				if move_to(stand, 15.0) == OK:
					settle(stand)
					_tick(3)
					if not sim.ground.has(cell):
						return

	# ---- windows: the cursor with the arrows, the row with Z, out with X

	func _cursor_to(index: int, open: Callable, at: Callable) -> bool:
		for _i in 40:
			if not open.call():
				return false
			if at.call() == index:
				return true
			_tap("Down")
		return false

	func open_base(budget: float = 45.0) -> String:
		if main.base_menu_open:
			return OK
		var verdict: String = move_near(sim.core_cell, budget)
		if verdict != OK:
			return verdict
		_tap("Z", 2)
		return OK if main.base_menu_open else FAILED

	func _close_base() -> void:
		if main.base_menu_open:
			_tap("X")

	func craft(id: String) -> String:
		if open_base() != OK:
			return BLOCKED
		var rows: Array[Dictionary] = main.base_rows()
		var found := -1
		for index in rows.size():
			if String(rows[index]["kind"]) == "craft" and String(Defs.BASE_CRAFTS[int(rows[index]["craft"])]["id"]) == id:
				found = index
		if found < 0 or not _cursor_to(found, func() -> bool: return main.base_menu_open, func() -> int: return main.menu_index):
			_close_base()
			return INVALID
		_tap("Z")
		_close_base()
		var seconds := 0.0
		for row: Dictionary in Defs.BASE_CRAFTS:
			if String(row["id"]) == id:
				seconds = float(row.get("seconds", 0.0))
		run(seconds + 0.4, "crafting")
		return OK

	func feed_fire() -> String:
		if not sim.can_feed_base():
			return INVALID
		if open_base() != OK:
			return BLOCKED
		var rows: Array[Dictionary] = main.base_rows()
		var fuel := -1
		for index in rows.size():
			if String(rows[index]["kind"]) == "fuel":
				fuel = index
		var before: int = sim.stones_in
		if fuel >= 0 and _cursor_to(fuel, func() -> bool: return main.base_menu_open, func() -> int: return main.menu_index):
			_tap("Z")
		_close_base()
		run(0.1, "interacting")
		return OK if sim.stones_in > before else FAILED

	func select_build(type: int) -> String:
		if not sim.is_unlocked(type):
			return INVALID
		if equip_tool(main.TOOL_BUILD_GUN) != OK:
			return INVALID
		if main.selected_type() == type:
			return OK
		_tap("B")
		if not main.build_menu_open:
			return FAILED
		if _cursor_to(Defs.BUILDABLE.find(type), func() -> bool: return main.build_menu_open, func() -> int: return main.menu_index):
			_tap("Z")
		if main.build_menu_open:
			_tap("X")
		return OK if main.selected_type() == type else FAILED

	## What a press would put down from `stand` looking `face`, asked the way Main.build_anchor asks it.
	func _would_place(type: int, stand: Vector2i, face_dir: Vector2i, dir: Vector2i) -> Vector2i:
		var at: Vector2 = nav.safe_point(stand)
		if Defs.machine_mines(type):
			for probed: Vector2i in Grid.probe(at, face_dir, Grid.SCALE + 1):
				var node: Vector2i = sim.ore_origin_at(probed)
				if node != Sim.NONE:
					return node
		var size: Vector2i = Grid.rotated(Defs.machine_size(type), dir)
		var rect: Rect2i = Grid.ahead(at, face_dir, size)
		var local: Vector2i = Defs.machine_anchor(type)
		return rect.position + (Grid.default_anchor(size) if local == Grid.AUTO else Grid.rotate_local(local, Defs.machine_size(type), dir))

	func place_machine(type: int, cell: Vector2i, dir: Vector2i) -> String:
		if not sim.is_unlocked(type) or not sim.can_afford(type):
			return FAILED
		if sim.can_build(type, cell, dir) != "":
			return BLOCKED
		var picked: String = select_build(type)
		if picked != OK:
			return picked
		var rect: Rect2i = Defs.machine_footprint(type, cell, dir)
		var stands: Array = []
		for ring in [1, 2, 3]:
			for stand: Vector2i in Grid.edge_cells(rect.grow(ring - 1)):
				if not nav.walkable(stand) or nav._body_over(stand, rect):
					continue
				for f: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if _would_place(type, stand, f, dir) == cell:
						stands.append([Vector2(stand - main.player.cell()).length() + ring, stand, f])
		stands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for s in stands.slice(0, 5):
			if main.player.cell() != s[1] and move_to(s[1], 45.0) != OK:
				continue
			settle(s[1])
			# R turns the machine she faces when there is one: turn the ghost while looking at open ground
			for f: Vector2i in [s[2], Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]:
				if main.build_dir == dir:
					break
				look(f)
				var facing = sim.machine_at(main.target_cell())
				if facing == null or not (facing.type in Defs.DIRECTIONAL_MACHINES):
					for _i in 4:
						if main.build_dir != dir:
							_tap("R")
			look(s[2])
			if main.build_dir != dir or main.build_anchor(type) != cell or sim.can_build(type, cell, dir, main.body_cells()) != "":
				continue
			_tap("Z", 2)
			run(0.15, "building")
			var built = sim.machine_at(cell)
			if built != null and built.type == type and built.cell == cell:
				return OK
		interaction_failures += 1
		return FAILED

	func place_carried(around: Rect2i, good: Callable, rings: int = 10) -> String:
		var tried: Dictionary = {}
		for ring in range(1, rings + 1):
			var stands: Array[Vector2i] = []
			for cell: Vector2i in Grid.edge_cells(around.grow(ring * Grid.SCALE)):
				if not tried.has(cell) and nav.walkable(cell):
					stands.append(cell)
			stands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				return Vector2(a - main.player.cell()).length_squared() < Vector2(b - main.player.cell()).length_squared())
			for stand: Vector2i in stands.slice(0, 6):
				tried[stand] = true
				if move_to(stand, 40.0) != OK:
					continue
				settle(stand)
				for facing: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
					if look(facing) and good.call(carried_spot()):
						_tap("Z", 2)
						run(0.15, "interacting")
						if not sim.carried_frozen and sim.carried_kit == Defs.KIT_NONE:
							return OK
		return FAILED

	## Walk up to a cat and take it in her arms. It wanders, so look again each time.
	func lift(cat) -> String:
		for _try in 8:
			var at: Vector2i = sim.cell_of(cat.pos)
			if move_near_rect(Rect2i(at, Vector2i.ONE), 30.0) != OK:
				run(0.5, "waiting")
				continue
			_quiet()
			if main._reach_find(func(c: Vector2i) -> bool: return sim.cat_on(c) == cat) == Sim.NONE:
				continue
			_tap("Z", 2)
			if sim.carried_cat == cat:
				return OK
		interaction_failures += 1
		return FAILED

	## Carry it to a post (a rig or a bare seam) and set it to work.
	func seat(post: Vector2i) -> String:
		for _try in 3:
			if move_near(post, 60.0) != OK:
				return BLOCKED
			if main._reach_find(func(c: Vector2i) -> bool: return sim.post_anchor(c) != Sim.NONE) == Sim.NONE:
				continue
			_tap("Z", 2)
			if sim.carried_cat == null:
				for cat in sim.cats:
					if cat.assigned == sim.post_anchor(post):
						return OK
				return FAILED
		return FAILED

	func open_machine(cell: Vector2i) -> String:
		var verdict: String = interact(cell)
		if verdict != OK:
			return verdict
		return OK if main.machine_menu_open else FAILED

	func _press_row(wanted: Dictionary) -> String:
		var rows: Array[Dictionary] = main.machine_rows()
		for index in rows.size():
			var hit := true
			for key in wanted:
				if not rows[index].has(key) or rows[index][key] != wanted[key]:
					hit = false
			if hit and _cursor_to(index, func() -> bool: return main.machine_menu_open, func() -> int: return main.menu_index):
				_tap("Z")
				if main.machine_menu_open:
					_tap("X")
				return OK
		if main.machine_menu_open:
			_tap("X")
		return INVALID

	func turn_machine(cell: Vector2i, dir: Vector2i) -> String:
		var machine = sim.machine_at(cell)
		if machine == null:
			return INVALID
		if move_near(cell, 60.0) != OK:
			return BLOCKED
		for _press in 4:
			if machine.dir == dir:
				return OK
			_tap("R")
		return OK if machine.dir == dir else FAILED

	func equip_tool(tool: int) -> String:
		var index: int = main.TOOLS.find(tool)
		if index < 0 or not main.tool_unlocked(tool):
			return INVALID
		if main.tool_index != index:
			_tap(str(index + 1))
		return OK if main.tool_index == index else FAILED

	func light_torch() -> String:
		if sim.torches <= 0 or equip_tool(main.TOOL_TORCH) != OK:
			return INVALID
		_tap("Z", 2)
		run(0.15, "interacting")
		return OK if sim.torch_left > 0.0 else FAILED

# ---- The planner, where it wrote the world itself ----------------------------------------------------------------------------

## The planner knows the way to iron, not the way through a night or a cold spell: those first, then its own list.
class Head extends "res://tools/agent/mind.gd":
	func _choose_goal() -> String:
		if main.state != main.State.PLAY or main.player.locked:
			return "wait_it_out"
		if main.room_open:
			return "sleep_in_bed" if main.is_night() else "leave_the_hut"
		if main.is_night() and sim.shelter_placed and not sim.hands_full():
			return "go_to_bed"
		if sim.base_placed and not sim.is_warm(main.player.cell()) and main.player.warmth < 55.0:
			return "warm_up"
		# a line of belts as soon as the fire has power: the planner's own list lets the fire come first for half an hour
		if sim.power_ever and sim.is_unlocked(Defs.M_BELT) and sim.machine_count(Defs.M_BELT) == 0 and not sim.hands_full() and _rig_without_belt() != Vector2i(9999, 9999):
			return "lay_belt" if int(sim.stock.get(Defs.ITEM_COPPER, 0)) >= 8 else "mine_copper"
		return super()

	func _note_milestones() -> void:
		super()
		if main.day_number >= 2:
			telemetry.milestone("second_day")

	func _pursue(which: String) -> String:
		match which:
			"wait_it_out":
				body.run(1.0, "waiting")
				return Body.OK
			"warm_up":
				var back: String = body.move_near(sim.core_cell, 60.0)
				for _i in 60:
					if main.player.warmth >= 95.0:
						break
					body.run(0.5, "waiting")
				return back
			"go_to_bed":
				if body.move_near(sim.shelter_cell, 60.0) != Body.OK:
					return Body.BLOCKED
				body._tap("Z", 2)
				return Body.OK if main.room_open else Body.FAILED
			"leave_the_hut", "sleep_in_bed":
				var piece: int = Defs.ROOM_BED if which == "sleep_in_bed" else Defs.ROOM_DOOR
				for row: Dictionary in Defs.ROOM_PIECES:
					if int(row["id"]) != piece:
						continue
					var at := Rect2i(Defs.ROOM_ORIGIN * Grid.SCALE + Vector2i(row["cell"]) * Grid.SCALE, Vector2i(row["size"]) * Grid.SCALE)
					if body.move_near_rect(at, 20.0) != Body.OK:
						return Body.BLOCKED
				body._tap("Z", 2)
				if which == "leave_the_hut":
					return Body.OK if not main.room_open else Body.FAILED
				return Body.OK if main.room_sleeping else Body.FAILED
		return super(which)

	func _assign_idle_cat() -> String:
		var cat = _idle_cat()
		var post: Vector2i = _free_post()
		if cat == null or post == Vector2i(9999, 9999):
			return Body.INVALID
		if body.lift(cat) != Body.OK:
			return Body.FAILED
		return body.seat(post)

	func _ensure_rig_worker(rig: Vector2i) -> String:
		for cat in sim.cats:
			if cat.assigned == rig:
				return Body.OK
		var idle = _idle_cat()
		if idle == null:
			for cat in sim.cats:
				if cat.has_job() and not sim.machines.has(cat.assigned):
					idle = cat
					break
		if idle == null or body.lift(idle) != Body.OK:
			return Body.FAILED
		return body.seat(rig)

	## The generator fed by hand, five stones at a time, through its own window (Factory Interaction Pass 01 gave it one).
	func _fuel_generator() -> String:
		var generator: Vector2i = _machine_cell(Defs.M_GENERATOR)
		if generator == Vector2i(9999, 9999):
			return Body.INVALID
		if int(sim.stock.get(Defs.ITEM_HEATSTONE, 0)) < 5:
			return _mine_nearest(Defs.ITEM_HEATSTONE)
		return Body.OK if body.fuel_generator(generator, 5) > 0 else Body.FAILED

# ---- The run ----------------------------------------------------------------------------------------------------------------------

var opt := {"adapter": "", "out": "", "id": "fresh-play", "until": "first_automation", "tail": "600", "wait": "30", "cap-minutes": "40", "title": "", "stop-tick": "0"}

func _initialize() -> void:
	call_deferred("_boot")

func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size() - 1, 2):
		opt[String(args[i]).trim_prefix("--")] = String(args[i + 1])
	var main: Node2D = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var adapter: RefCounted = (load(opt["adapter"]) as GDScript).new()
	adapter.attach(main, {"mode": "step"})
	main.process_mode = Node.PROCESS_MODE_DISABLED     # the engine leaves it alone; the board steps it
	main.set_process_unhandled_input(true)
	var board := Board.new()
	board.setup(main, adapter)
	main.process_mode = Node.PROCESS_MODE_ALWAYS       # inputs must reach it: nothing else runs in this one call
	board.steps(int(opt["wait"]) - 1)
	board.tap("Enter")
	board.steps(30)
	board.tap("Escape")
	var guard := 0
	while (main.state != main.State.PLAY or main.waking() or main.player.locked) and guard < 1800:
		board.step()
		guard += 1
	var seedv: int = main.run_seed
	print("ROUTE world %d, on her feet at tick %d" % [seedv, board.tick])
	var began := board.tick
	var telemetry = (load("res://tools/agent/telemetry.gd") as GDScript).new(main, seedv, "qa", func() -> float: return 0.0)
	var hands := Hands.new(main, telemetry)
	hands.use(board)
	telemetry.clock_ref = func() -> float: return hands.clock
	var eyes = (load("res://tools/agent/observe.gd") as GDScript).new(main.sim, "qa")
	var head := Head.new(main, hands, eyes, telemetry, "qa", String(opt["until"]), float(opt["cap-minutes"]) * 60.0)
	head.play()
	board.hold([])
	board.steps(int(opt["tail"]))
	var end := board.tick
	print("ROUTE %s: %s at tick %d (%.1f minutes); %s %s" % [opt["until"], head.result, end, end / 3600.0, head.failure_kind, head.failure_reason])
	var marks := {}
	for id in telemetry.milestones:
		marks[id] = began + roundi(float(telemetry.milestones[id]["t"]) * 60.0)
		print("ROUTE   %-20s tick %d" % [id, marks[id]])
	for s in telemetry.stuck_events:
		print("ROUTE   stuck: ", s)
	var inputs: Array = []
	for i in board.inputs:
		if String(i["name"]) in MOVES:
			inputs.append({"tick": i["tick"], "action": i["name"], "kind": "hold", "hold_ticks": i["hold_ticks"]})
		else:
			inputs.append({"tick": i["tick"], "gesture": {"device": "key", "key": i["name"]}, "kind": "hold", "hold_ticks": i["hold_ticks"]})
	var st: Dictionary = adapter.project("all")
	var scenario := {"format": "gamo-scenario", "format_version": 1, "id": opt["id"], "title": opt["title"] if opt["title"] != "" else "Motorio from the title to %s, keyboard only" % opt["until"],
		"tags": ["natural", "motorio"], "kind": "play", "start": {"fresh": true}, "session": {"mode": "step", "runtime": "native-headless"},
		"preconditions": [{"path": "run.screen", "op": "==", "value": "title"}, {"path": "tick", "op": "==", "value": 0}], "fixtures": [],
		"artifacts": {"replay": "on_failure", "checkpoint_on_failure": true, "screenshot_on_failure": false}, "inputs": inputs,
		"end": {"until": {"path": "tick", "op": ">=", "value": end}, "max_ticks": end, "wall_deadline_ms": 3600000, "stall_ms": 60000},
		"assertions": [{"at": "end", "path": "run.seed", "op": "==", "value": seedv}, {"at": "end", "path": "base.level", "op": "==", "value": st["base"]["level"]},
			{"at": "end", "path": "base.shelter", "op": "==", "value": st["base"]["shelter"]}, {"at": "end", "path": "cats.count", "op": "==", "value": st["cats"]["count"]},
			{"at": "end", "path": "factory.machines", "op": "==", "value": st["factory"]["machines"]}, {"at": "end", "path": "run.day", "op": "==", "value": st["run"]["day"]}, {"event": "cat_thawed", "min": 1}]}
	var f := FileAccess.open(opt["out"], FileAccess.WRITE)
	f.store_string(JSON.stringify(scenario, "  ") + "\n")
	f.close()
	var g := FileAccess.open(String(opt["out"]).trim_suffix(".json") + ".trace.json", FileAccess.WRITE)
	g.store_string(JSON.stringify({"until": opt["until"], "result": head.result, "seed": seedv, "end": end, "milestones": marks, "inputs": inputs.size(), "end_hash": adapter.state_hash(), "end_fingerprint": adapter.project("game.fingerprint").get("value", ""), "hashes": board.hashes, "failures": hands.interaction_failures, "replans": hands.replans}, " ") + "\n")
	g.close()
	quit(0 if head.result == "completed" else 1)
