extends RefCounted
## GAMO Studio adapter for Motorio (Step 29, architecture/PILOT_MOTORIO.md). Motorio is built unlike Corn: no simulation tick,
## no clock of its own, its rules in Main._process(delta) and its body in PlayerActor._physics_process(delta), and everything
## painted in _draw. Nothing of that is changed to look like Corn. The adapter says what is true instead:
## - the quantum is one engine frame of 1/60 s (the engine's physics default, which the game ships with): under Studio's clock
##   every iteration is one physics step and one _process of every node, at exactly 1/60 (CLOCK_CONTRACT §6);
## - the tick ends after the last node's _process (`tick_phase: "idle"`), not between the two callbacks;
## - the clock is the game's own accumulator of the frame delta it was given (MachineLayer.pulse, which never resets): 60 of
##   them a second, whatever screen is up. A larger delta (Engine.time_scale, the F2 debug speed) is more than one tick in it;
## - no holds: the title and the settings screen are states of the game in which frames still run and no rule advances.
## The game has no Studio seam: not one line of it is there for this adapter.
##
## Entropy: Motorio calls randomize() when it starts and draws its world's seed from the global generator, so two launches are
## two worlds. The adapter pins that one outside input (as a fixed viewport is pinned): the first scene's world is drawn again
## from a fixed seed at attach, by the game's own _start_run, and before each tick's inputs the global generator is seeded from
## the pin and the tick. A new game chosen at tick T is then the same world in every session, at every speed, after a restore.
## Which world it is, is still the game's own draw. The `new_world` fixture names a seed instead.

const RATE := 60.0
const RING := 2048
const PIN := 20260929            # the entropy pin: any number; named in game.entropy_pin
const FAR := Vector2i(9999, 9999)

var game: Node = null
var bypass := {}
var events: Array = []           # {seq, kind, tick, data}: the newest RING
var event_count := 0
var footsteps := 0
var canvas_open := true

var _mode := "realtime"
var _defs: Dictionary = {}       # Defs.gd constants
var _defs_script: Script = null
var _const: Dictionary = {}      # Main.gd constants (its enums)
var _tick := 0                   # the tick an event belongs to: the one running, or the last one between ticks
var _log_head: Variant = null    # the two newest play-log lines taken, by reference: the game's log is read, never written
var _log_next: Variant = null    # (two: a line said twice in a row replaces the newest one in place)
var _reload_pending := false
var _restore_pulse: Variant = null   # a restore rebuilt the scene: the new one starts at the checkpoint's clock, not at 0
var _items: Dictionary = {}      # item id -> key
var _machines: Dictionary = {}   # machine type -> key

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "engine_fixed_step": true, "snapshot": true,
		"tick_phase": "idle", "hold_reasons": [], "projection": true, "events": true, "draw_gate": true,
		"presentation_binding": "tolerance",
		"presentation_reason": "four HUD pulses read the wall clock (the title's cursor, the cold vignette, the snow over it, the warmth bar), and audio playback is wall time; everything else follows the frame delta"}

# ---- Attach, clock, tick -------------------------------------------------------------------------------------------------

func attach(scene: Node, ctx: Dictionary) -> void:
	_mode = String(ctx.get("mode", _mode))
	if game == scene and attached():
		return                               # once per scene: the runner attaches again on the first frame
	game = scene
	_reload_pending = false
	canvas_open = true
	_defs_script = load("res://scripts/Defs.gd") as Script
	_defs = _defs_script.get_script_constant_map()
	_const = (game.get_script() as Script).get_script_constant_map()
	for row in _defs["ITEMS"]:
		_items[int(row["id"])] = String(row["key"])
	for row in _defs["MACHINES"]:
		_machines[int(row["id"])] = String(row["key"])
	_connect_events()
	if _restore_pulse != null:
		game.machine_layer.pulse = float(_restore_pulse)
		_restore_pulse = null                # the rest is set when the runner applies the checkpoint to this scene (restore)
	elif int(game.state) == int(_const["State"]["TITLE"]) and not bool(game.resumed):
		# the world behind the title was drawn from the machine's entropy an instant ago: drawn again, pinned (see the header)
		_pin(0)
		game._start_run()
	_tick = clock()
	_mark_log()

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()

func clock_mode(mode: String) -> void:
	_mode = mode

## Frames the game was given, counted in its own accumulator of their length. The sum of 1/60 in a double is within 1e-4 of a
## frame after a million frames; a frame of another length is not one tick, and shows as hidden ticks or a mismatch.
func clock() -> int:
	return roundi(float(game.machine_layer.pulse) * RATE)

func hold() -> Array:
	return []

## A restore asked the engine to rebuild the scene (a deferred call): no tick until the new scene is attached.
func barrier() -> String:
	return "scene_change_pending" if _reload_pending else ""

## Before the inputs of `tick` are delivered, at the boundary that ends the tick before it. In realtime nothing is pinned.
func before_inputs(tick: int) -> void:
	pull()
	_tick = tick
	if _mode != "realtime" and not bool(bypass.get("free_entropy", false)):
		_pin(tick)

func before_tick() -> void:
	pull()
	_tick = clock() + 1
	if _mode != "realtime" and not bool(bypass.get("free_entropy", false)):
		# again, after the last tick's picture and before this tick's nodes (review F2): one draw function takes two numbers from
		# the generator each time it runs (MachineLayer._draw_hand_progress), so what this tick's sparks drew depended on whether
		# the last tick had been painted
		seed(hash([PIN, _tick, "nodes"]))
	if bool(bypass.get("wall_warmth", false)):
		# a planted fault: the cold taken by the wall clock (what a rule read from Time would do), a different amount at
		# every speed. The time-equivalence matrix must catch it
		var now := Time.get_ticks_usec()
		var last := int(bypass.get("_wall_last", now))
		game.player.warmth = maxf(1.0, float(game.player.warmth) - float(now - last) / 1000000.0)
		bypass["_wall_last"] = now

func _pin(tick: int) -> void:
	seed(hash([PIN, tick]))

## The runner's canvas gate (SDK 0.2.1): Motorio paints itself in _draw (ground, machines, cats, HUD), which costs more than its
## rules and runs whether or not the frame is drawn. Its _draw code writes nothing a rule, a save or a hit test reads (the audit
## behind PILOT_MOTORIO.md §2.3; the HUD's rectangles are laid out in _process), so while no frame can be seen the three roots
## of what is painted are hidden: the world (the scene's own node) and the two canvas layers.
func draw_gate(open: bool) -> void:
	if bool(bypass.get("draw_always", false)):
		open = true
	canvas_open = open
	if attached():
		game.visible = open
		game.get_node("UI").visible = open
		game.get_node("Grade").visible = open

## Motorio decides one kind of input by wall time, on a touch device only (a pad a finger brought up on any other display is
## `forced`, and stays): with the touch pad up, a mouse press within 750 ms of a touch is taken for
## the browser's echo of it and does not put the pad away (TouchControls._input). The pad changes the zoom and what a tap hits,
## so such a press could replay differently at another speed: the runner counts it and the verdict fails.
func wall_guarded_input(e: Dictionary) -> String:
	if String(e.get("kind", "")) == "mouse" and bool(game.touch.visible) and not bool(game.touch.forced) and int(game.touch.last_touch_msec) > -100000:      # -100000: no touch yet, and the pad goes whatever the time
		return "a mouse press after a touch while the pad is up: within 750 ms of wall time of the touch the pad stays, later it goes (TouchControls._input)"
	return ""

func active_controls() -> Array:
	var out: Array = []
	for k in bypass:
		if not String(k).begins_with("_") and bool(bypass[k]):
			out.append(String(k))
	out.sort()
	return out

## Test controls (fixture sessions only). wall_warmth: a rule on the wall clock. free_entropy: the pin is not renewed, so a new
## game's world depends on what drew from the global generator before it. draw_always: the canvas gate stays open.
func seed_bypass(rule: String, on: bool, _args := {}) -> void:
	if not rule in ["wall_warmth", "free_entropy", "draw_always"]:
		push_error("no Motorio control %s" % rule)
		return
	bypass[rule] = on
	bypass.erase("_wall_last")
	if rule == "draw_always" and on:
		draw_gate(true)

# ---- Events --------------------------------------------------------------------------------------------------------------

func _connect_events() -> void:
	var sim: Node = game.sim
	sim.fuel_added.connect(func(n: int, cell: Vector2i, item: int) -> void: _emit("fuel_added", {"count": n, "cell": _cell(cell), "item": _item(item)}))
	sim.item_delivered.connect(func(item: int, cell: Vector2i) -> void: _emit("item_delivered", {"item": _item(item), "cell": _cell(cell)}))
	sim.recipe_produced.connect(func(cell: Vector2i, item: int, n: int) -> void: _emit("recipe_produced", {"cell": _cell(cell), "item": _item(item), "count": n}))
	sim.machine_worked.connect(func(cell: Vector2i, type: int) -> void: _emit("machine_worked", {"cell": _cell(cell), "machine": _machine(type)}))
	sim.machine_built.connect(func(cell: Vector2i, type: int) -> void: _emit("machine_built", {"cell": _cell(cell), "machine": _machine(type)}))
	sim.machine_removed.connect(func(cell: Vector2i, type: int) -> void: _emit("machine_removed", {"cell": _cell(cell), "machine": _machine(type)}))
	sim.machine_rotated.connect(func(cell: Vector2i, dir: Vector2i) -> void: _emit("machine_rotated", {"cell": _cell(cell), "dir": _cell(dir)}))
	sim.build_rejected.connect(func(reason: String, cell: Vector2i) -> void: _emit("build_rejected", {"reason": reason, "cell": _cell(cell)}))
	sim.warmth_changed.connect(func(radius: float) -> void: _emit("warmth_changed", {"radius_tiles": radius}))
	sim.cat_adopted.connect(func(total: int) -> void: _emit("cat_adopted", {"total": total}))
	sim.cat_thawed.connect(func(total: int, at: Vector2) -> void: _emit("cat_thawed", {"total": total, "x": at.x, "y": at.y}))
	sim.base_upgraded.connect(func(level: int, radius: float) -> void: _emit("base_upgraded", {"level": level, "radius_tiles": radius}))

func _emit(kind: String, data: Dictionary) -> void:
	event_count += 1
	events.append({"seq": event_count, "kind": kind, "tick": _tick, "data": data})
	while events.size() > RING:
		events.remove_at(0)

## The game's play log (Main.play_log, newest first, at most 240 lines) as `said` events: what it announced (an unlock, a
## mission, a refusal), which has no signal. New lines are the ones above the newest line taken before.
func pull() -> void:
	if not attached():
		return
	var log: Array = game.play_log
	if log.is_empty():
		_mark_log()
		return
	if _log_head != null and is_same(log[0], _log_head):
		return
	var fresh: Array = []
	for line in log:
		if (_log_head != null and is_same(line, _log_head)) or (_log_next != null and is_same(line, _log_next)):
			break
		fresh.append(line)
	_mark_log()
	fresh.reverse()
	for line in fresh:
		_emit("said", {"text": String(line.get("text", ""))})

func _mark_log() -> void:
	var log: Array = game.play_log
	_log_head = log[0] if log.size() > 0 else null
	_log_next = log[1] if log.size() > 1 else null

func event_window() -> Dictionary:
	pull()
	return {"oldest": event_count - events.size() + 1, "last": event_count, "gap_seqs": []}

func events_since(seq: int) -> Array:
	pull()
	var out: Array = []
	for i in range(clampi(seq - (event_count - events.size()), 0, events.size()), events.size()):   # seqs are consecutive in the ring
		out.append(events[i].duplicate(true))
	return out

func _cell(c: Vector2i) -> Array:
	return [c.x, c.y]

func _item(id: int) -> String:
	return String(_items.get(id, "item_%d" % id))

func _machine(type: int) -> String:
	return String(_machines.get(type, "machine_%d" % type))

# ---- State --------------------------------------------------------------------------------------------------------------

func _by_item(d: Dictionary) -> Dictionary:
	var out := {}
	for id in d:
		out[_item(int(id))] = d[id]
	return out

func _name_of(table: String, value: int) -> String:
	var e: Dictionary = _const[table]
	for k in e:
		if int(e[k]) == value:
			return String(k).to_lower()
	return str(value)

const TOOL_KEYS := ["pickaxe", "build_gun", "torch"]
const KIT_KEYS := ["none", "base", "shelter", "food"]

## Everything that moves by itself, to the bit: every script variable of every machine and cat, the loose items, the ice and
## what is on it. A count can agree where a factory does not; this cannot. World sets that only a generator or she changes
## (ore, wreckage, the explored map) are counted in `world`.
func _digest(values: Array) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(values))
	return h.finish().hex_encode().substr(0, 16)

## A digest of what seldom changes and is large (near two hundred frozen cats): hashed again only when its bytes are others.
var _kept: Dictionary = {}

func _digest_kept(key: String, values: Array) -> String:
	var b := var_to_bytes(values)
	var last: Array = _kept.get(key, [])
	if last.is_empty() or last[0] != b:
		last = [b, _digest(values)]
		_kept[key] = last
	return last[1]

## The variables a state hash does not name one by one, as one digest each for the run, the simulation, the body and the HUD: the
## opening's picture, a dig half done, the seconds of a collapse, a key the game holds. Without them two runs with another
## future shared a hash until it came (review F8). Left out: what the named fields hold already and is large, the log (its lines
## are events), and where the window puts things.
const REST_LEFT_OUT := {
	"main": ["play_log", "messages", "migration_report", "slot_list"],      # slot_list: what the disk said when the list was opened, with the time of day in it
	"sim": ["ore_nodes", "_ore_cell", "purity", "mined_rocks", "shards", "frozen_cats", "village", "trail", "ground", "ground_stack", "stock", "collected", "delivered", "frozen_offset", "thawed",
		"debris", "drops", "explored", "unlocked", "learned", "_rate_history", "_marked_at", "_marked_radius", "_marked_size"],      # _marked_*: which ground was marked last, so that it is not marked again
	"player": [],
	"hud": [],
}
var _rest_names: Dictionary = {}

func _rest(part: String, o: Object) -> String:
	if not _rest_names.has(part):
		_rest_names[part] = _names_of(o).filter(func(n: StringName) -> bool:
			return not (String(n) in SKIP[part] or String(n) in REST_LEFT_OUT[part] or _laid_out(part, String(n))))
	var out: Array = []
	for n in _rest_names[part]:
		out.append(o.get(n))
	return _digest(out)

func _object_values(o: Object) -> Array:
	var out: Array = []
	for n in _names_of(o):
		out.append(o.get(n))
	return out

## The script variables of an object's class, listed once per class (the list is most of the cost of a digest, and a digest is
## taken every tick while a run is recorded).
var _names: Dictionary = {}
func _names_of(o: Object) -> Array:
	var s: Script = o.get_script()
	if not _names.has(s):
		var out: Array = []
		for p in o.get_property_list():
			if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
				out.append(StringName(p["name"]))
		_names[s] = out
	return _names[s]

func _machine_rows() -> Array:
	var rows: Array = []
	for cell in game.sim.machines:
		rows.append([cell, _object_values(game.sim.machines[cell])])
	return rows

func _cat_rows() -> Array:
	var rows: Array = []
	for cat in game.sim.cats:
		rows.append(_object_values(cat))
	return rows

func project(select: String) -> Dictionary:
	if select == "game" or select.begins_with("game."):
		return _diagnostic(select)
	if select == "presentation" or select.begins_with("presentation."):
		return _pick({"presentation": {"message": String(game.message), "messages": (game.messages as Array).size(), "hud_reveal": float(game.hud_reveal),
			"canvas_open": canvas_open, "flights": int(game.fx.flights()), "fog_visible": bool(game.cold_fog.visible)}}, select)
	var sim: Node = game.sim
	var p: Node2D = game.player
	var by_type := {}
	for cell in sim.machines:
		var k := _machine(int(sim.machines[cell].type))
		by_type[k] = int(by_type.get(k, 0)) + 1
	var unlocked: Array = []
	for t in sim.unlocked:
		if bool(sim.unlocked[t]):
			unlocked.append(_machine(int(t)))
	unlocked.sort()
	var learned: Array = sim.learned.keys()
	learned.sort()
	var held := "none"
	if sim.carried_cat != null:
		held = "cat"
	elif bool(sim.carried_frozen):
		held = "frozen_cat"
	elif int(sim.carried_kit) != 0:
		held = "%s_kit" % KIT_KEYS[int(sim.carried_kit)]
	var missions_open: Array = (game.missions_open as Dictionary).keys()
	var missions_done: Array = (game.missions_done as Dictionary).keys()
	missions_open.sort()
	missions_done.sort()
	var all := {
		"tick": clock(),
		"run": {"screen": _name_of("State", int(game.state)), "seed": int(game.run_seed), "day": int(game.day_number), "time_left": float(game.time_left),
			"tutorial": _name_of("Mission", int(game.mission)), "missions_open": missions_open, "missions_done": missions_done, "waking": bool(game.waking()),
			"night_phase": _name_of("Phase", int(game.night_phase)), "night_timer": float(game.night_timer), "indoors": bool(sim.indoors), "autosave_elapsed": float(game.autosave_elapsed)},
		"player": {"x": p.position.x, "y": p.position.y, "vx": float(p.velocity.x), "vy": float(p.velocity.y), "facing": _cell(p.facing), "cell": _cell(p.cell()),
			"warmth": float(p.warmth), "locked": bool(p.locked), "collapse": float(p.collapse), "tool": TOOL_KEYS[int(game.tool_index)], "holding": held, "z_held": bool(game.mine_held)},
		"base": {"placed": bool(sim.base_placed), "level": int(sim.base_level), "stones_in": int(sim.stones_in), "warm_radius": float(sim.warm_radius), "kit_progress": float(sim.kit_progress),
			"shelter": bool(sim.shelter_placed), "food_bin": bool(sim.food_placed), "crafting": String(game.craft_making), "craft_left": float(game.craft_left)},
		"economy": {"stock": _by_item(sim.stock), "collected": _by_item(sim.collected), "delivered": _by_item(sim.delivered), "torches": int(sim.torches), "torch_left": float(sim.torch_left),
			"food": int(sim.food), "coins": int(sim.coins)},
		"tools": {"pickaxe": bool(sim.has_pickaxe), "build_gun": bool(sim.has_gun), "loaded": _machine(int(game.selected_type())), "build_dir": _cell(game.build_dir)},
		"factory": {"machines": sim.machines.size(), "by_type": by_type, "unlocked": unlocked, "power_capacity": float(sim.power_capacity), "power_draw": float(sim.power_draw),
			"power_ever": bool(sim.power_ever), "digest": _digest([_machine_rows()])},
		"cats": {"count": sim.cats.size(), "working": (sim.cats as Array).filter(func(c: Object) -> bool: return int(c.get("state")) == 2).size(), "digest": _digest([_cat_rows()])},
		"loose": {"ground": sim.ground.size(), "drops": sim.drops.size(), "digest": _digest([sim.ground, sim.ground_stack, sim.drops])},
		"ice": {"frozen": sim.frozen_cats.size(), "digest": _digest_kept("ice", [sim.frozen_cats, sim.frozen_offset, sim.thawed, sim.thaw_progress])},
		"world": {"ore": sim.ore_nodes.size(), "debris": sim.debris.size(), "explored": sim.explored.size(), "learned": learned, "walked": float(sim.walked)},
		"rng": {"wander": str(sim.wander_rng.state), "debris": str(sim.debris_rng.state), "gacha": str(sim.gacha_rng.state)},
		"windows": {"build": bool(game.build_menu_open), "base": bool(game.base_menu_open), "machine": bool(game.machine_menu_open), "map": bool(game.map_open), "log": bool(game.log_open),
			"quests": bool(game.quest_open), "gacha": bool(game.gacha_open), "room": bool(game.room_open), "cursor": int(game.menu_index)},
		"view": {"pad": bool(game.touch.visible), "ui_scale": float(game.ui_scale), "game_scale": float(game.game_scale), "sliders_laid_out": _sliders_laid_out(),
			"settings_tab": int(game.hud.settings_tab), "slot_picker": int(game.hud.slot_picker), "slot": int(game.hud.slot_index)},
		"rest": {"run": _rest("main", game), "sim": _rest("sim", sim), "body": _rest("player", p), "hud": _rest("hud", game.hud)},
	}
	if select == "" or select == "all":
		return all
	return _pick(all, select)

func _pick(from: Dictionary, select: String) -> Dictionary:
	var cur: Variant = from
	for part in select.split("."):
		if cur is Dictionary and (cur as Dictionary).has(part):
			cur = cur[part]
		else:
			return {"error": "no field %s" % select}
	return {"value": cur}

## Facts about the running game that are not its state: never hashed.
func _diagnostic(select: String) -> Dictionary:
	var g := {"version": str(ProjectSettings.get_setting("application/config/version", "")), "entropy_pin": PIN, "clock_mode": _mode, "resumed": bool(game.resumed),
		"ui_scale": float(game.ui_scale), "game_scale": float(game.game_scale), "touch_pad": bool(game.touch.visible), "footstep_frame": int(game.last_step_frame),
		"time_scale": Engine.time_scale, "canvas_open": canvas_open, "clock_residue": float(game.machine_layer.pulse) * RATE - float(clock()),
		"play_log_lines": (game.play_log as Array).size(), "message": String(game.message), "node_count": game.get_tree().get_node_count(),
		"saves_digest": _saves_digest(), "fingerprint": _fingerprint()} if select == "game" else {}
	if select == "game":
		return {"value": g}
	match select.substr(5):
		"fingerprint":
			return {"value": _fingerprint()}
		"saves_digest":
			return {"value": _saves_digest()}
		"clock_residue":
			return {"value": float(game.machine_layer.pulse) * RATE - float(clock())}
	return _pick({"game": _diagnostic("game")["value"]}, select)

## One hash over everything a checkpoint carries (every script variable of the simulation, the run and the body): the whole
## state, to the bit. "" when the state cannot be checkpointed now.
func _fingerprint() -> String:
	var s := _collect()
	if not s.has("error") and not (game.slot_list as Array).is_empty():
		# the list of saves on the screen has the time of day of each in it: another for two runs that are the same
		var cards: Array = (game.slot_list as Array).duplicate(true)
		for card in cards:
			(card as Dictionary).erase("saved_at")
		s["vars"]["main"]["slot_list"] = Marshalls.raw_to_base64(var_to_bytes(cards))
	return "" if s.has("error") else JSON.stringify(s, "", true).sha256_text().substr(0, 16)

## The save files of this session's folder without the one thing in them that is wall time (the card's saved_at).
func _saves_digest() -> String:
	var parts: Array = []
	for slot in int(_const["SAVE_SLOTS"]):
		var path: String = game.slot_path(slot)
		if not FileAccess.file_exists(path):
			continue
		var c := ConfigFile.new()
		if c.load(path) != OK:
			parts.append([slot, "unreadable"])
			continue
		var card: Dictionary = (c.get_value("motorio", "card", {}) as Dictionary).duplicate(true)
		card.erase("saved_at")
		parts.append([slot, c.get_value("motorio", "schema", -1), card, c.get_value("motorio", "state", {})])
	return _digest(parts)

func state_hash() -> String:
	return JSON.stringify(project("all"), "", true).sha256_text()

# ---- Entities -----------------------------------------------------------------------------------------------------------

const ENTITY_KINDS := ["player", "machine", "cat", "item", "drop", "frozen", "debris", "ore", "ui", "pad"]
const PAD_IDS := ["stick", "run", "z", "x", "c"]      # the buttons in the order of TouchControls.button_centers, after the stick
const UI_IDS := ["settings", "map", "log", "tool_0", "tool_1", "tool_2", "minimap"]

func _source(kind: String) -> Dictionary:
	var sim: Node = game.sim
	match kind:
		"machine": return sim.machines
		"item": return sim.ground
		"drop": return sim.drops
		"frozen": return sim.frozen_cats
		"debris": return sim.debris
		"ore": return sim.ore_nodes
	return {}

## Ids: player; machine|item|drop|frozen|debris|ore:<x>,<y> (the cell that names it); cat:<index in the crew>; ui:<name>.
func _ids(kind: String) -> Array:
	var ids: Array = []
	match kind:
		"player":
			ids = ["player"]
		"cat":
			for i in game.sim.cats.size():
				ids.append("cat:%d" % i)
		"ui":
			for n in UI_IDS:
				ids.append("ui:%s" % n)
		"pad":
			for n in PAD_IDS:
				ids.append("pad:%s" % n)
		_:
			var cells: Array = _source(kind).keys()
			cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
			for c in cells:
				ids.append("%s:%d,%d" % [kind, c.x, c.y])
	return ids

## The order of the pages: the kind's place, then the cell in reading order, the index or the name's place.
func _key(id: String) -> Array:
	var kind := id.get_slice(":", 0)
	var rest := id.get_slice(":", 1) if id.contains(":") else ""
	var k := ENTITY_KINDS.find(kind)
	if kind == "ui":
		return [k, UI_IDS.find(rest), 0]
	if kind == "pad":
		return [k, PAD_IDS.find(rest), 0]
	if rest.contains(","):
		return [k, int(rest.get_slice(",", 1)), int(rest.get_slice(",", 0))]
	return [k, int(rest) if rest != "" else 0, 0]

func _key_after(a: Array, b: Array) -> bool:
	for i in 3:
		if a[i] != b[i]:
			return a[i] > b[i]
	return false

func entities(kind: String, offset: int, limit: int) -> Dictionary:
	var ids: Array = []
	for k in (ENTITY_KINDS if kind == "" else [kind]):
		ids.append_array(_ids(k))
	var items: Array = []
	for i in range(offset, mini(ids.size(), offset + limit)):
		var e: Dictionary = entity(ids[i])
		items.append({"id": ids[i], "kind": e.get("kind", ""), "summary": {"x": e.get("x"), "y": e.get("y")}})
	return {"items": items, "total": ids.size()}

func entities_after(kind: String, after: String, limit: int) -> Dictionary:
	var ids: Array = []
	for k in (ENTITY_KINDS if kind == "" else [kind]):
		ids.append_array(_ids(k))
	var ak := _key(after) if after != "" else []
	var out: Array = []
	for id in ids:
		if after != "" and not _key_after(_key(id), ak):
			continue
		var e: Dictionary = entity(id)
		out.append({"id": id, "kind": e.get("kind", ""), "summary": {"x": e.get("x"), "y": e.get("y")}})
		if out.size() >= limit:
			break
	return {"items": out, "total": ids.size()}

func entity(id: String) -> Dictionary:
	var sim: Node = game.sim
	var kind := id.get_slice(":", 0)
	var rest := id.get_slice(":", 1) if id.contains(":") else ""
	match kind:
		"player":
			var p: Node2D = game.player
			return {"kind": "player", "x": p.position.x, "y": p.position.y, "cell": _cell(p.cell()), "facing": _cell(p.facing), "warmth": float(p.warmth)}
		"cat":
			if not rest.is_valid_int() or int(rest) < 0 or int(rest) >= sim.cats.size():
				return {}
			var c: Object = sim.cats[int(rest)]
			return {"kind": "cat", "x": c.pos.x, "y": c.pos.y, "state": int(c.state), "hunger": float(c.hunger), "job": _cell(c.assigned) if c.has_job() else null,
				"carrying": _item(int(c.carrying)) if int(c.carrying) >= 0 else null, "rarity": int(c.rarity)}
		"ui":
			return _ui(rest)
		"pad":
			return _pad(rest)
	if not kind in ENTITY_KINDS or not rest.contains(","):
		return {}
	var cell := Vector2i(int(rest.get_slice(",", 0)), int(rest.get_slice(",", 1)))
	var src := _source(kind)
	if not src.has(cell):
		return {}
	var size := 16.0                         # Grid.CELL
	var out := {"kind": kind, "x": (cell.x + 0.5) * size, "y": (cell.y + 0.5) * size, "cell": _cell(cell)}
	match kind:
		"machine":
			var m: Object = src[cell]
			out.merge({"machine": _machine(int(m.type)), "dir": _cell(m.dir), "progress": float(m.progress), "operated": bool(m.operated), "stalled": bool(m.stalled), "tier": int(m.tier),
				"items": (m.items as Array).map(func(i: Dictionary) -> Dictionary: return {"item": _item(int(i["type"])), "t": float(i["t"])}), "buffer": _by_item(m.buffer), "outbox": _by_item(m.outbox), "recipe": String(m.recipe_key)})
		"item":
			out["item"] = _item(int(src[cell]))
			out["count"] = int(sim.ground_stack.get(cell, 1))
		"frozen":
			out["thaw"] = float(src[cell])
		"ore":
			out["item"] = _item(int(src[cell]))
		"drop", "debris":
			out["shape"] = int(src[cell])
	return out

## Where a thumb presses the touch pad, in viewport pixels: the stick's centre and how far it goes, a button's centre and the circle that
## takes a tap. There whether it is on the screen or not (`shown`): on a touch device it is from the start.
func _pad(name: String) -> Dictionary:
	var i: int = PAD_IDS.find(name)
	if i < 0:
		return {}
	var at: Vector2 = game.touch.joystick_center if i == 0 else game.touch.button_centers[i - 1]
	return {"kind": "pad", "x": at.x, "y": at.y, "r": float(game.touch.wheel_radius() if i == 0 else game.touch.button_hit_radius()), "shown": bool(game.touch.visible)}

## Where a mouse or a touch presses a HUD control: its centre and size in viewport pixels (the HUD lays out in its own scale).
func _ui(name: String) -> Dictionary:
	var hud: Control = game.hud
	var r := Rect2()
	match name:
		"settings": r = hud.settings_button_rect
		"map": r = hud.map_button_rect
		"log": r = hud.log_button_rect
		"minimap": r = hud.minimap_rect
		"tool_0", "tool_1", "tool_2":
			var i := int(name.get_slice("_", 1))
			if i < (hud.hotbar_rects as Array).size():
				r = hud.hotbar_rects[i]
		_:
			return {}
	var k: float = hud.scale.x
	return {"kind": "ui", "x": r.get_center().x * k, "y": r.get_center().y * k, "w": r.size.x * k, "h": r.size.y * k, "shown": r.has_area()}

# ---- Checkpoints (SNAPSHOTS.md) --------------------------------------------------------------------------------------------
## A Motorio save is a checkpoint of durable facts, not of the moment: it leaves out where a cat was going, every hold in progress, the
## windows, the night's phase and her velocity (audit §8; what a cat carries and the generators are in it since 1.0.47). A Studio
## checkpoint is every script variable of the simulation, the run, the body, the HUD and the painted layers' clocks, to the
## bit (var_to_bytes), with the crew and the machines as tables and the generators by their state. A restore rebuilds the
## scene and sets them. Left out: references to nodes, what is rebuilt from the rest (the path grid, the occupancy map), what
## is wall time (the last touch), and sound.
const SKIP := {
	"sim": ["machines", "cats", "carried_cat", "gacha_rng", "wander_rng", "debris_rng", "_grid", "_grid_dirty", "_occupancy", "_occupied_count"],
	"main": ["sim", "ground_layer", "cold_fog", "world_layer", "machine_layer", "cats_layer", "fx", "player", "camera", "hud", "audio", "music", "touch", "atmosphere"],
	"player": ["blocked", "belt_drift", "character", "carry_layer"],
	"hud": ["main"],
	"touch": ["main_controller", "player", "last_touch_msec"],
	"machine_layer": ["sim", "_marks_layer"],
	"world_layer": ["sim"],
	"cats_layer": ["sim", "_views"],
	"fx": ["_flights"],
}

## What the size of the window decides: where the HUD's controls and the pad are, what the camera sees. A tap is decided by it, so a
## checkpoint carries it, apart from the state (`layout`, with the size of the window it is for): restored to the bit in a window
## of that size, laid out by the game's own code in another one.
func _laid_out(part: String, name: String) -> bool:
	match part:
		"hud":
			return name.ends_with("_rect") or name.ends_with("_rects")
		"touch":
			return name in ["joystick_center", "joystick_knob", "button_centers", "_effective"]
	return name == "view_rect"

const LAID_OUT_PARTS := ["hud", "touch", "machine_layer", "world_layer", "cats_layer"]

## The two sliders of the settings have a place only while their page is up (since 1.0.47; before, they stayed where they were and a tap on
## another page took hold of them), and a tap is tested against it (HUD.slider_at): whether they have one is state (review F1).
func _sliders_laid_out() -> bool:
	return (game.hud.slider_hit_rects[0] as Rect2).has_area()

func _layout() -> Dictionary:
	var view: Vector2 = game.get_viewport_rect().size
	var out := {"view": [view.x, view.y], "vars": {}}
	var parts := _parts()
	for k in LAID_OUT_PARTS:
		var v := {}
		for n in _names_of(parts[k]):
			if _laid_out(k, String(n)):
				v[String(n)] = Marshalls.raw_to_base64(var_to_bytes(parts[k].get(n)))
		out["vars"][k] = v
	return out

## After the state is set: the pad's and the HUD's places as they were, or as this window has them. An empty string, or why not.
func _lay_out(layout: Dictionary, sliders: bool) -> String:
	var hud: Control = game.hud
	game.touch._update_layout()
	hud._apply_scale()
	var view: Vector2 = game.get_viewport_rect().size
	if is_equal_approx(view.x, float(layout["view"][0])) and is_equal_approx(view.y, float(layout["view"][1])):
		var parts := _parts()
		for k in layout["vars"]:
			for n in layout["vars"][k]:
				parts[k].set(String(n), bytes_to_var(Marshalls.base64_to_raw(String(layout["vars"][k][n]))))
		return ""
	if sliders:
		# their page as the game lays it out in this window, then the page that was up
		var tab: int = hud.settings_tab
		hud.settings_tab = int((hud.get_script() as Script).get_script_constant_map()["TAB_GAME"])
		hud._layout_settings()
		hud.settings_tab = tab
	hud._layout()
	return "" if _sliders_laid_out() == sliders else "the settings' sliders cannot be laid out in this window as they were in the checkpoint's"

## What is drawn at a tick and no variable of the state holds (the re-check of Step 29, N1). The frame code sets it, and none has run
## in a scene just rebuilt: at the restored tick 227,078 of 230,400 pixels were others (her sprite, the zoom, the camera's place,
## the fog), and two of them stay: the camera eases towards her, and the fog is baked again only when the fire's reach has moved
## by a step. None of it decides a rule, so it is apart from the state and in no hash; a checkpoint carries it so that a look at a
## restored session is a look at the run. Not carried: the HUD paints 30 times a second, so its picture here may be one frame newer.
const DRAWN_NODES := {
	"Player": ["visible"],
	"Player/Character": ["region_rect", "position", "rotation", "scale", "flip_h", "modulate"],
	"Player/Camera2D": ["zoom", "offset"],
	"ColdFog": ["visible"],
	"UI/HUD": ["modulate"],
}
const DRAWN_VARS := {
	"ground_layer": ["night", "sky_night", "view_rect", "torch_at", "torch_radius"],
	"cold_fog": ["night", "view_rect", "torch_at", "torch_radius"],
}
const ATMOSPHERE := {"_night": "night", "_vignette": "vignette_strength"}   # what its shader was last given: it is given again only when it has moved by 0.01

func _picture() -> Dictionary:
	var out := {"nodes": {}, "vars": {}, "atmosphere": {}, "sheet": String(game.player.character.texture.resource_path), "fog_baked": float(game.cold_fog._baked_radius)}
	for at in DRAWN_NODES:
		var n: Node = game.get_node(NodePath(String(at)))
		for p in DRAWN_NODES[at]:
			out["nodes"]["%s:%s" % [at, p]] = Marshalls.raw_to_base64(var_to_bytes(n.get(p)))
	for k in DRAWN_VARS:
		for p in DRAWN_VARS[k]:
			out["vars"]["%s:%s" % [k, p]] = Marshalls.raw_to_base64(var_to_bytes((game.get(k) as Object).get(p)))
	for p in ATMOSPHERE:
		out["atmosphere"][p] = float(game.atmosphere.get(p))
	# where the camera was looking: its easing has no name in the engine's API, its place on the screen has
	out["looking_at"] = Marshalls.raw_to_base64(var_to_bytes(game.camera.get_screen_center_position() - game.camera.offset))
	return out

func _draw_as(p: Dictionary, same_window: bool) -> String:
	for k in ["nodes", "vars", "atmosphere", "sheet", "fog_baked", "looking_at"]:
		if not p.has(k):
			return "the checkpoint's picture has no %s" % k
	for at in p["nodes"]:
		var where := String(at).rsplit(":", true, 1)
		game.get_node(NodePath(where[0])).set(where[1], bytes_to_var(Marshalls.base64_to_raw(String(p["nodes"][at]))))
	var sheet := load(String(p["sheet"])) as Texture2D
	if sheet == null:
		return "this build has no picture %s" % p["sheet"]
	game.player.character.texture = sheet
	# the camera is taken to where it was looking, told to be there, and let go again: from here it eases as it would have
	var camera: Camera2D = game.camera
	var own: Vector2 = camera.position
	camera.global_position = bytes_to_var(Marshalls.base64_to_raw(String(p["looking_at"])))
	camera.reset_smoothing()
	camera.force_update_scroll()
	camera.position = own
	for at in p["vars"]:
		var where := String(at).rsplit(":", true, 1)
		(game.get(where[0]) as Object).set(where[1], bytes_to_var(Marshalls.base64_to_raw(String(p["vars"][at]))))
	if not same_window:
		var view: Rect2 = game._view_rect()       # this window sees another piece of the world: the game's own answer
		for layer in [game.ground_layer, game.cold_fog, game.machine_layer, game.cats_layer]:
			layer.view_rect = view
		game.world_layer.set_view(view)
	for n in ATMOSPHERE:
		if float(p["atmosphere"][n]) >= 0.0:
			game.atmosphere.set(n, float(p["atmosphere"][n]))
			game.atmosphere.material.set_shader_parameter(ATMOSPHERE[n], float(p["atmosphere"][n]))
	if float(p["fog_baked"]) > 0.0:
		game.cold_fog.rebake(float(p["fog_baked"]))
	# the two layers whose frame code only draws: a frame of no length gives the fog's shader the torch and every cat its view
	game.cold_fog._process(0.0)
	game.cats_layer._process(0.0)
	return ""

func _parts() -> Dictionary:
	return {"sim": game.sim, "main": game, "player": game.player, "hud": game.hud, "touch": game.touch, "machine_layer": game.machine_layer, "world_layer": game.world_layer,
		"cats_layer": game.cats_layer, "fx": game.fx}

func unsupported_snapshot_state(_for_rollback := false) -> String:
	if _reload_pending:
		return "a checkpoint is being restored (the scene is rebuilding)"
	if int(game.fx.flights()) > 0:
		return "something is flying into her hands (its landing is a call the game holds, at most a second and a half)"
	if int(game.touch.joystick_touch) >= 0 or not (game.touch.button_touch as Dictionary).is_empty():
		return "a finger is on the touch pad"
	if int(game.hud.dragging_slider) >= 0 or bool(game.hud.dragging_map_zoom):
		return "a slider is being dragged"
	return ""

func _carries(v: Variant) -> bool:
	match typeof(v):
		TYPE_OBJECT:
			return v != null
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return true
		TYPE_ARRAY:
			for x in v:
				if _carries(x):
					return true
		TYPE_DICTIONARY:
			for k in v:
				if _carries(k) or _carries(v[k]):
					return true
	return false

func _vars(o: Object, skip: Array, part := "") -> Dictionary:
	var out := {}
	for sn in _names_of(o):
		var n := String(sn)
		if n in skip or (part != "" and _laid_out(part, n)):
			continue
		var v: Variant = o.get(n)
		if _carries(v):
			return {"__error": "%s holds an object or a call" % n}
		out[n] = Marshalls.raw_to_base64(var_to_bytes(v))
	return out

func _collect() -> Dictionary:
	var why := unsupported_snapshot_state()
	if why != "":
		return {"error": why}
	var out := {"tick": clock(), "vars": {}, "position": Marshalls.raw_to_base64(var_to_bytes(game.player.position))}
	var parts := _parts()
	for k in parts:
		var v := _vars(parts[k], SKIP[k], k)
		if v.has("__error"):
			return {"error": "%s: %s" % [k, v["__error"]]}
		out["vars"][k] = v
	var sim: Node = game.sim
	out["machines"] = []
	for cell in sim.machines:
		var v := _vars(sim.machines[cell], [])
		if v.has("__error"):
			return {"error": "a machine: %s" % v["__error"]}
		(out["machines"] as Array).append([cell.x, cell.y, v])
	out["cats"] = []
	for cat in sim.cats:
		var v := _vars(cat, [])
		if v.has("__error"):
			return {"error": "a cat: %s" % v["__error"]}
		(out["cats"] as Array).append(v)
	var arms: int = (sim.cats as Array).find(sim.carried_cat) if sim.carried_cat != null else -1
	if sim.carried_cat != null and arms < 0:
		return {"error": "the cat in her arms is not one of the crew"}
	out["carried_cat"] = arms
	# node properties that no variable holds and no frame sets again: whether the pad is up decides the HUD's scale, the zoom and
	# what a tap hits (review F1)
	out["pad_up"] = bool(game.touch.visible)
	out["sliders_laid_out"] = _sliders_laid_out()
	out["rng"] = {}
	for g in ["gacha_rng", "wander_rng", "debris_rng"]:
		var r: RandomNumberGenerator = sim.get(g)
		out["rng"][g] = [str(r.seed), str(r.state)]
	return out

func snapshot(_opts := {}) -> Dictionary:
	var out := _collect()
	if not out.has("error"):
		out["layout"] = _layout()
		out["picture"] = _picture()
	return out

func restore(data: Dictionary, opts := {}) -> Dictionary:
	for k in ["tick", "vars", "machines", "cats", "carried_cat", "rng", "position", "pad_up", "sliders_laid_out", "layout", "picture"]:
		if not data.has(k):
			return {"error": "the checkpoint has no %s" % k}
	if not bool(opts.get("rebuilt", false)):
		var layer: Variant = (data["vars"] as Dictionary).get("machine_layer", {}).get("pulse", null)
		if layer == null:
			return {"error": "the checkpoint has no clock (machine_layer.pulse)"}
		_restore_pulse = bytes_to_var(Marshalls.base64_to_raw(String(layer)))
		_reload_pending = true
		return {"reload": String(game.scene_file_path)}
	var parts := _parts()
	for k in parts:
		if not (data["vars"] as Dictionary).has(k):
			return {"error": "the checkpoint has no %s" % k}
		var o: Object = parts[k]
		for n in data["vars"][k]:
			if not (String(n) in o):
				return {"error": "the checkpoint names %s.%s, which this build does not have" % [k, n]}
			o.set(String(n), bytes_to_var(Marshalls.base64_to_raw(String(data["vars"][k][n]))))
	var sim: Node = game.sim
	var inner: Dictionary = (sim.get_script() as Script).get_script_constant_map()
	sim.machines.clear()
	for row in data["machines"]:
		var m: Object = inner["Machine"].new()
		for n in row[2]:
			m.set(String(n), bytes_to_var(Marshalls.base64_to_raw(String(row[2][n]))))
		sim.machines[Vector2i(int(row[0]), int(row[1]))] = m
	sim.cats.clear()
	for row in data["cats"]:
		var c: Object = inner["Cat"].new()
		for n in row:
			c.set(String(n), bytes_to_var(Marshalls.base64_to_raw(String(row[n]))))
		sim.cats.append(c)
	sim.carried_cat = sim.cats[int(data["carried_cat"])] if int(data["carried_cat"]) >= 0 else null
	for g in data["rng"]:
		var r: RandomNumberGenerator = sim.get(String(g))
		r.seed = String(data["rng"][g][0]).to_int()
		r.state = String(data["rng"][g][1]).to_int()
	sim._grid_dirty = true
	sim._occupied_count = -1
	game.player.position = bytes_to_var(Marshalls.base64_to_raw(String(data["position"])))
	game.touch.visible = bool(data["pad_up"])
	var why := _lay_out(data["layout"], bool(data["sliders_laid_out"]))
	if why != "":
		return {"error": why}
	var view: Vector2 = game.get_viewport_rect().size
	why = _draw_as(data["picture"], is_equal_approx(view.x, float(data["layout"]["view"][0])) and is_equal_approx(view.y, float(data["layout"]["view"][1])))
	if why != "":
		return {"error": why}
	_tick = clock()
	_mark_log()
	if clock() != int(data["tick"]):
		return {"error": "restored at tick %d, not the checkpoint's %d" % [clock(), int(data["tick"])]}
	return {"ok": true, "picture": true}

# ---- Commands (studio.json `commands`) ---------------------------------------------------------------------------------------
## `action` commands call what the keyboard, a click or the touch pad calls; where the game has only a key branch (picking a
## tool), the key goes through Main._unhandled_input. `fixture` commands put a state there that she did not earn: they need
## --allow fixture and taint the session.

func _key_press(code: int) -> void:
	for down in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = down
		game._unhandled_input(k)

func _screen() -> String:
	return _name_of("State", int(game.state))

func _bad(message: String) -> Dictionary:
	return {"error": "E_SCHEMA", "message": message}

func command(name: String, args: Dictionary) -> Dictionary:
	# A command is the next tick's first input (a replay records it there), so what it draws from the global generator is that
	# tick's: a new game begun by the command is the world the key would have begun. Pinned again after it, so that the rest of
	# the tick draws the same whether the command came between the ticks or, in a playback, inside the next one
	_tick = clock()
	if _mode != "realtime":
		_pin(_tick + 1)
	var out := _command(name, args)
	if _mode != "realtime":
		_pin(_tick + 1)
	return out

func _command(name: String, args: Dictionary) -> Dictionary:
	var sim: Node = game.sim
	var before := _screen()
	match name:
		"title":
			if before != "title":
				return {"done": false, "why": "the title is not on screen (%s)" % before}
			var rows: Array = game.title_menu()
			var at: int = rows.find({"continue": int(_const["MENU_CONTINUE"]), "new_game": int(_const["MENU_NEW"]), "settings": int(_const["MENU_SETTINGS"])}.get(String(args.get("choice", "")), -1))
			if at < 0:
				return {"done": false, "why": "the menu has no such row now"}
			game.title_index = at
			game.title_confirm()
			return {"done": _screen() != before, "screen": _screen()}
		"skip_opening":
			if before != "opening":
				return {"done": false, "why": "the opening is not playing (%s)" % before}
			game._end_cutscene()
			return {"done": true, "screen": _screen()}
		"interact":
			game.touch_primary(true)
			game.touch_primary(false)
			return {"done": true, "screen": _screen(), "message": String(game.message)}
		"hold":
			game.touch_primary(bool(args.get("on", true)))
			return {"done": bool(game.mine_held) == bool(args.get("on", true)), "z_held": bool(game.mine_held)}
		"demolish":
			var n: int = sim.machines.size()
			game.touch_secondary()
			return {"done": sim.machines.size() != n, "machines": sim.machines.size()}
		"rotate":
			var d0: Vector2i = game.build_dir
			var e0 := event_count
			game.rotate_pressed()
			return {"done": game.build_dir != d0 or event_count != e0, "build_dir": _cell(game.build_dir)}
		"meter":
			var m0: Vector2i = game.meter_cell
			game.touch_meter()
			return {"done": game.meter_cell != m0, "open": game.meter_cell != FAR}
		"tool":
			var i := TOOL_KEYS.find(String(args.get("tool", "")))
			if i < 0:
				return _bad("tool is pickaxe, build_gun or torch")
			_key_press(KEY_1 + i)
			return {"done": int(game.tool_index) == i, "tool": TOOL_KEYS[int(game.tool_index)]}
		"load_gun":
			var type := -1
			for t in _machines:
				if String(_machines[t]) == String(args.get("machine", "")):
					type = int(t)
			var row: int = (_defs_script.get("BUILDABLE") as Array).find(type)
			if row < 0:
				return _bad("no buildable machine %s" % String(args.get("machine", "")))
			if not (game.build_list() as Array).has(row):
				return {"done": false, "why": "not on the build list yet"}
			# as she does it: the list opened (which marks what is new in it as seen), the row, Z
			if not bool(game.build_menu_open):
				game.toggle_build_menu()
			game.menu_index = row
			game._load_build_gun(row)
			if bool(game.build_menu_open):
				game.toggle_build_menu()
			# the list also shows machines that are still locked, and the row may have been selected all along: done is a gun that holds it
			var open: bool = bool(game.sim.is_unlocked(type))
			var res := {"done": open and int(game.selected_index) == row, "loaded": _machine(int(game.selected_type()))}
			if not open:
				res["why"] = "locked"
			return res
		"window":
			var flags := {"build": "build_menu_open", "map": "map_open", "log": "log_open", "quests": "quest_open"}
			var w := String(args.get("name", ""))
			if not flags.has(w):
				return _bad("window is build, map, log or quests")
			var want := bool(args.get("open", true))
			if bool(game.get(flags[w])) != want:
				match w:
					"build": game.toggle_build_menu()
					"map": game.toggle_map()
					"log": game.toggle_log()
					"quests": game.toggle_quests()
			return {"done": bool(game.get(flags[w])) == want, "open": bool(game.get(flags[w]))}
		"fire":
			if not bool(game.base_menu_open):
				return {"done": false, "why": "the fire's window is not open: stand in front of the base and interact"}
			var rows: Array = game.base_rows()
			var want := String(args.get("row", ""))
			var ids: Array = rows.map(func(r: Dictionary) -> String: return "fuel" if String(r["kind"]) == "fuel" else String(_defs["BASE_CRAFTS"][int(r["craft"])]["id"]))
			var at := ids.find(want)
			if at < 0:
				return {"done": false, "why": "no such row", "rows": ids}
			var e0 := [int(sim.stones_in), String(game.craft_making), event_count, int(sim.torches), bool(sim.food_placed), sim.drops.size()]
			game.menu_index = at
			game._base_menu_confirm()
			return {"done": e0 != [int(sim.stones_in), String(game.craft_making), event_count, int(sim.torches), bool(sim.food_placed), sim.drops.size()], "rows": ids, "crafting": String(game.craft_making)}
		"machine":
			if not bool(game.machine_menu_open):
				return {"done": false, "why": "no machine's window is open: stand in front of it and interact"}
			var rows: Array = game.machine_rows()
			var at := int(args.get("row", -1))
			var shown: Array = rows.map(func(r: Dictionary) -> Dictionary: return {"kind": String(r.get("kind", "recipe")), "item": _item(int(r["item"])) if r.has("item") else null, "count": r.get("count", null), "recipe": r.get("key", null)})
			if at < 0:
				return {"done": true, "rows": shown}
			if at >= rows.size():
				return {"done": false, "why": "no such row", "rows": shown}
			var b0 := [sim.stock.duplicate(), String(sim.machine_at(game.machine_menu_cell).recipe_key)]
			game.menu_index = at
			var cell: Vector2i = game.machine_menu_cell
			game._machine_menu_confirm()
			return {"done": b0 != [sim.stock.duplicate(), String(sim.machine_at(cell).recipe_key)], "rows": shown, "stock": _by_item(sim.stock)}
		"settings":
			var out := {}
			if args.has("ui_scale"):
				game.set_ui_scale(float(args["ui_scale"]))
			if args.has("game_scale"):
				game.set_game_scale(float(args["game_scale"]))
			out["ui_scale"] = float(game.ui_scale)
			out["game_scale"] = float(game.game_scale)
			return {"done": true, "settings": out}
		"save_slot", "load_slot":
			# the settings screen's own list: open it (when it is not), pick the slot, and leave as a player leaves
			var slot := int(args.get("slot", 1))
			if before == "play":
				game.open_settings()
			elif before != "settings" and before != "title":
				return {"done": false, "why": "no settings screen now (%s)" % before}
			if name == "save_slot":
				if before == "title":
					return {"done": false, "why": "nothing to save on the title"}
				game.settings_save()
				game.confirm_slot(slot)
				var saved := float(game.hud.saved_flash) > 0.0
				game.close_slot_picker()
				game.close_settings()
				return {"done": saved, "slot": slot, "screen": _screen()}
			if before == "title":
				game.state_before_settings = int(_const["State"]["TITLE"])
				game.state = int(_const["State"]["SETTINGS"])
				game._open_slot_picker(2)
			else:
				game.settings_load()
			game.confirm_slot(slot)
			var ok := int(game.hud.slot_picker) == 0
			if not ok:
				game.close_slot_picker()
				game.close_settings()
			return {"done": ok, "slot": slot, "screen": _screen(), "migration": _plain(game.migration_report)}
		"new_world":
			# the title's 처음부터 with the world named instead of drawn (Main._start_run takes a seed for exactly this)
			game._start_new_run()
			game._start_run(int(args.get("seed", 0)))
			if not bool(args.get("opening", false)):
				game._end_cutscene()
			return {"done": true, "seed": int(game.run_seed), "screen": _screen()}
		"load_save":
			# a save file's text written into this session's private folder, then read by the game's own loader and migrations
			var text := String(args.get("text", ""))
			if text == "":
				return _bad("text is the save file's content")
			var slot := int(args.get("slot", 1))
			var f := FileAccess.open(game.slot_path(slot), FileAccess.WRITE)
			if f == null:
				return {"error": "E_RUNTIME", "message": "cannot write the session's save file"}
			f.store_string(text)
			f.close()
			game.state_before_settings = int(_const["State"]["TITLE"])
			game.state = int(_const["State"]["SETTINGS"])
			game._open_slot_picker(2)
			game.confirm_slot(slot)
			var ok := int(game.hud.slot_picker) == 0
			if not ok:
				game.close_slot_picker()
			return {"done": true, "loaded": ok, "slot": slot, "screen": _screen(), "migration": _plain(game.migration_report)}
		"situation":
			# the game's own debug builders (its F-keys), by name
			var calls := {"unlock_all": "debug_unlock_all", "starter_factory": "debug_scenario", "crowd": "debug_crowd", "belt_loop": "debug_belt_loop", "spill": "debug_spill",
				"rescue": "debug_rescue", "debris": "debug_debris", "village": "debug_village", "room": "open_room"}
			var which := String(args.get("name", ""))
			if not calls.has(which):
				return _bad("situation is one of %s" % ", ".join(calls.keys()))
			if before != "play":
				return {"done": false, "why": "no run is being played (%s)" % before}
			game.call(calls[which])
			return {"done": true, "machines": sim.machines.size(), "cats": sim.cats.size()}
		"set_day_clock":
			if before != "play":
				return {"done": false, "why": "no run is being played (%s)" % before}
			game.time_left = clampf(float(args.get("time_left", 60.0)), 0.0, float(_defs["DAY_SECONDS"]))
			return {"done": true, "time_left": float(game.time_left)}
	return _bad("no command %s" % name)

func _plain(v: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(v))
