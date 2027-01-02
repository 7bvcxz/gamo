extends RefCounted
## GAMO Studio adapter for Quadrillion Corn (3D): how Studio reads the game and sends it what a player's hands would. The game knows nothing of
## this file and a build does not contain it. Contract: gamo-studio/architecture/ADAPTER_CONTRACT.md.
##
## The whole game is in the rules (src/rules.gd) and the corn they hold (src/field.gd). The world on the screen is made from them and
## holds nothing of its own, so a checkpoint carries the rules and the few variables of main.gd, and the picture is made again from them.

var game: Node = null
var bypass := {}
var carry: RefCounted = null         # the SDK's helper (sdk/godot/studio/carry.gd)
var ring: RefCounted = null
var canvas_open := true
var _said := 0                       # the news already in the ring
var _reload_pending := false

## What a checkpoint leaves to the rebuilt scene, and why.
const LEFT := {
	"main.gd:view": "the picture: made again from the rules (show_now)",
	"main.gd:hud": "the picture: made again from the rules (show_now)",
	"main.gd:smooth": "whether the eye glides between two ticks: this adapter turns it off in every session",
	"main.gd:stamps": "whether a save says when it was written: this adapter turns it off in every session",
	"main.gd:title": "the title's page: shown from main.titled, and a session of Studio is never on it (attach)",
	"main.gd:read_a_save": "whether the game was read from a save when it was opened: for the title's word, not part of a run",
	"main.gd:titled": "whether the title is up: this adapter leaves it in attach, and no run has it",
	"main.gd:title_first": "whether the game opens on its title: how it was launched, not part of a run",
	"main.gd:_on_leave": "the browser's",
	"main.gd:_caught": "the window's pointer: Studio has none",
	"main.gd:settings": "the player's own keys and speed of the head: not part of a run, in a file of their own",
	"touch.gd:buttons": "the controls that lie over the world: made with the scene",
	"touch.gd:_base": "a picture: put where the fingers say (touch.show_now)",
	"touch.gd:_knob": "a picture: put where the fingers say (touch.show_now)",
	"touch.gd:_hand": "a picture: put where the fingers say (touch.show_now)",
	"touch.gd:_jump": "a picture: put where the fingers say (touch.show_now)",
	"touch.gd:_stop": "a picture, always in its place",
	"touch.gd:_wide": "a picture, always in its place",
	"touch.gd:widens": "whether this browser may give the whole glass",
	"main.gd:sheet": "the pause screen: shown from main.paused (show_now)",
	"main.gd:tree": "the upgrades' page: shown from main.page (show_now)",
	"main.gd:_buys": "a press on the tree that no tick has seen yet",
	"main.gd:_picks": "a tool picked that no tick has seen yet",
	"main.gd:_calls": "the robot called by a press that no tick has seen yet",
	"main.gd:_rests": "and told to rest or go on by one",
	"robot.gd:_ways": "the ways it drives, with their lengths: from the data (robot_ways.json), worked out when first asked",
	"wheels.gd:_table": "which cells about a robot are open: from the corn, looked up anew after a restore",
	"wheels.gd:_box": "and which cells these are",
	"robot.gd:_of": "which field that table is of",
	"main.gd:sound": "what is heard: Studio listens to nothing",
	"main.gd:music": "and the music, which no rule knows of",
	"main.gd:lab": "the page of themes: shown from main.page (show_now); which theme is worn is the player's own and in no save (#290)",
	"main.gd:wardrobe": "what fetches and puts on a theme: how the game looks and sounds, which no rule knows of (#289)",
	# The map of the world: it follows from the data and the world's seed alone, the rebuilt scene has made the same one, and no tick changes it.
	# With the world of regions (0.1.11, #264) these tables are two megabytes, more than one answer carries. What does change, every plant (field.gd:hp)
	# and what was cut of each field, is carried to the bit.
	"rules.gd:plan": "the plan of the world of regions: from the data, the same in the rebuilt scene",
	"rules.gd:fences": "where the plan lays the fences: from the plan; which of them is up follows from the ledger, which is carried",
	"rules.gd:pen": "the pieces of the enclosure a farm begins in (#265): from the plan; whether it stands, falls or is gone follows from pen_at, which is carried",
	"rules.gd:landmarks": "the trees and large rocks: from the plan and the map",
	"field.gd:land": "the same plan, for the ground's height",
	"field.gd:cluster_of": "which field a cell is of: from the world's seed",
	"field.gd:_cells": "a field's cells in their order: listed once from cluster_of",
	"field.gd:_runs": "the same as stretches of rows",
	"main.gd:over": "the layer that all of the glass lies in: made with the scene",
	"main.gd:glass": "the picture as the player sees it, turned when a phone is held upright: made with the scene, laid out from the window",
	"main.gd:map": "the map's page: shown from main.page, drawn from the rules (show_now)",
	"main.gd:picker": "the page of all tools: shown from main.page, drawn from the rules (show_now); what it takes is a `tool` of the next tick's inputs (#296)",
	"main.gd:data_change": "a test's own way to give a farm other data before it begins: never set in a session of Studio",
}

## What no tick changes and so is not in the digest that is taken every tick: the map of the world as the data and the seed lay it (LEFT says the
## same of a checkpoint). With the world of regions these were more than half of what a tick's digest cost, and twenty times real time ran at 4.6 (#264).
const STILL_RULES := ["fences", "landmarks", "pen", "solids", "heights", "named", "paged", "asks"]      # (the last five since #295: walls and their heights, the upgrades by name and page, what the first run asks: made in begin() and never changed)
## Every plant (field.gd:hp, 331,776 bytes in the world of regions) is in the tick's digest by the engine's own hash of the bytes ("plants"): written
## out as the other variables are, it alone was 0.8 ms of a tick. At the probes it is compared to the bit with all else (the matrix's `whole`).
## The corn that lies on the ground (field.gd:lies) is a table of the same size, and in the digest the same way ("ground").
## What was planted (`clusters`) never changes in a run, and where the heaps are (`_heaps`) follows from `lies`: a tenth of a millisecond a tick (#295).
const STILL_FIELD := ["cluster_of", "_cells", "_runs", "hp", "lies", "clusters", "_heaps"]

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "engine_fixed_step": true, "snapshot": true, "hold_reasons": ["paused"],
		"hold_actions": ["pause"], "projection": true, "events": true, "draw_gate": true, "presentation_binding": "exact"}

func attach(scene: Node, ctx: Dictionary) -> void:
	if game == scene and attached():
		return
	if carry == null:
		carry = ctx["carry"].new()
		ring = carry.Ring.new()
	game = scene
	_reload_pending = false
	canvas_open = true
	_said = 0
	game.smooth = false
	game.stamps = false                  # a save that says when it was written differs from run to run (the time matrix found it: the file of the save at every probe)
	# A player's luck is their own (main.gd new_game). Here every run begins with the same, or no two could be compared: it is named before the game is
	# entered, for the farm begins there (since 0.1.9 a new farm is written into its save at once: named afterwards, the save had another luck in it, and
	# the run that was read back from it differed from the next at its first tick). A run that is read from a save has its luck in it.
	game.luck_seed = 1
	game.enter()                         # a session of Studio begins in the game: the title is how a player comes in (tests/test_title.gd, tests/play/first_sale.gd)
	pull()

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()

## The game's own count of its ticks. Studio compares it with its own at every one.
func clock() -> int:
	return int(game.rules.tick)

func hold() -> Array:
	return ["paused"] if game.paused else []

func barrier() -> String:
	return "scene_change_pending" if _reload_pending else ""

func before_inputs(_tick: int) -> void:
	pull()

func before_tick() -> void:
	if bool(bypass.get("wall_points", false)):
		# a planted fault: money by the wall clock, another number at every speed. The time-equivalence matrix must catch it
		var now := Time.get_ticks_msec()
		game.rules.cents += now - int(bypass.get("_wall_last", now))
		bypass["_wall_last"] = now

## The picture is drawn from the state and writes nothing: held back while nobody can see it.
func draw_gate(open: bool) -> void:
	canvas_open = open
	if attached():
		game.view.visible = open
		game.hud.visible = open

func seed_bypass(rule: String, on: bool, _args := {}) -> void:
	bypass[rule] = on

# ---- events: the game's own news -----------------------------------------------------------------------------------------------

func pull() -> void:
	if not attached():
		return
	if int(game.rules.news_count) < _said:
		_said = 0                        # a new game tells its news from the beginning
	for n in game.rules.news:
		if int(n["seq"]) > _said:
			var what: Dictionary = n.duplicate()
			var kind := String(what["kind"])
			for k in ["kind", "tick", "seq"]:
				what.erase(k)
			ring.add(kind, int(n["tick"]), what)
	_said = int(game.rules.news_count)

func event_window() -> Dictionary:
	pull()
	return ring.window()

func events_since(seq: int) -> Array:
	pull()
	return ring.since(seq)

# ---- state -------------------------------------------------------------------------------------------------------------------

func project(select: String) -> Dictionary:
	var r: Object = game.rules
	if select == "presentation" or select.begins_with("presentation."):
		return carry.pick({"presentation": {"canvas_open": canvas_open, "plants_drawn": game.view.corn.drawn(), "corn_on_the_ground": game.view.drops.drawn(), "wanted": game.view.wanted(), "aimed_has": r.field.hp[r.aimed()] if r.aimed() >= 0 else 0, "aimed_looks": game.view.corn.says(r.aimed()) if r.aimed() >= 0 else [], "theme": _theme()}}, select)
	if select == "game" or select.begins_with("game."):
		return carry.pick({"game": {"fingerprint": carry.fingerprint(_run(), _opts()), "version": str(ProjectSettings.get_setting("application/config/version", ""))}}, select)
	var all := {"tick": clock(), "paused": game.paused, "corn": r.corn, "popcorn": r.popcorn, "cents": str(r.cents), "harvested": r.harvested, "sold": r.sold,
		"machine": {"left": maxi(0, r.popping_until - r.tick), "tray": r.tray, "waiting": r.hopper, "made": r.made},
		"player": {"x": r.pos.x, "y": r.pos.y, "z": r.pos.z, "yaw": r.yaw, "pitch": r.pitch, "aimed": r.aimed(), "cluster": r.here(), "where": r.where()},
		"tools": {"held": r.held, "spare": r.spare, "spinning": r.spinning, "lance_ready_in": maxi(0, r.lance_at - r.tick), "disc_out": not r.flung.is_empty(), "wave_out": not r.wave.is_empty(), "there": r.data["tools"].size(), "owned": r.tools.keys(), "offered": r.offered(), "qa": r.qa, "ammo": r.ammo, "clip": r.clip, "in_the_air": r.shots.size() + r.flying.size(), "rockets": r.flying.map(func(f: Dictionary) -> Array: return _xyz(r.rocket_at(f, r.tick - int(f["fired"])))), "last_burst": _last_burst()},
		"upgrades": {"page": game.page, "owned": r.owned.duplicate(), "shown": _shown()},
		"keys": {"points": r.points(), "made": r.keys_made(), "spent": r.keys_spent(), "held": r.keys_held(), "have": int(r.gauge()["have"]), "need": int(r.gauge()["need"]), "done": (r.ledger["done"] as Array).duplicate(), "opened": (r.ledger["opened"] as Array).duplicate(), "crossed": (r.ledger["crossed"] as Array).duplicate(), "region": r.region(), "gate_faced": r.gate_faced(), "fences": r.fences.size()},
		"enclosure": _enclosure(), "bag": {"holds": r.carry(), "room": r.room()}, "hands": {"hold": r.popcorn_carry(), "room": r.popcorn_room()}, "robot": _robot(), "porter": _porter(),
		"ground": {"lies": r.field.lying, "falls": r.falling.size(), "picked_up_from_m": r.pickup(), "digest": _digest(1, r.field.lies)},
		"clusters": _clusters(), "bonus": {"harvest": r.bonus("harvest"), "price": r.bonus("price"), "walk": r.bonus("walk"), "lasting": r.lasting.duplicate()}, "rest": {"rules": carry.rest(r, ["news", "data", "field", "bot"] + STILL_RULES), "field": carry.rest(r.field, STILL_FIELD), "plants": _digest(0, r.field.hp), "luck": str(r.luck.state)}}
	return all if select == "" or select == "all" else carry.pick(all, select)

## The hash of one of the field's two long rows (a byte a plant, 330,000 of them), counted anew only when the row is another: a state is asked for at
## every tick of a matrix, and counting both each time held twenty times the speed down to less than nine (#295).
var _rows: Array = [PackedByteArray(), PackedByteArray()]
var _row_hash: Array = [0, 0]
func _digest(which: int, row: PackedByteArray) -> int:
	if row != _rows[which] or (_row_hash[which] == 0 and not row.is_empty()):
		_rows[which] = row.duplicate()
		_row_hash[which] = hash(row)
	return _row_hash[which]

static func _xyz(p: Vector3) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]

## What the farm looks and sounds like (#289): the theme that is worn, the one that is asked for, and what became of each that was. It is a thing of the
## picture and of nobody's save: it is in no hash and in no checkpoint, and the same inputs give the same run in every one of them.
func _theme() -> Dictionary:
	var w: Node = game.wardrobe
	return {"worn": str(w.worn()), "wanted": str(w.wanted), "states": w.states.duplicate(true), "fetched": w.fetched, "took_ms": w.took_ms}

## Where the last rocket burst, on what, and how many plants it struck (#272); nothing when none did lately.
func _last_burst() -> Dictionary:
	for i in range(game.rules.news.size() - 1, -1, -1):
		var n: Dictionary = game.rules.news[i]
		if n["kind"] == "blast":
			return {"at": _xyz(Vector3(n["at"][0], n["at"][1], n["at"][2])), "by": n["by"], "of": n["of"], "tick": n["tick"]}
	return {}

## The enclosure a new farm begins in (#265): whether it stands, whether its key is in the pocket, whether its gate is faced, and what still stops a body.
func _enclosure() -> Dictionary:
	var r: Object = game.rules
	return {"stands": r.penned(), "falls": r.shut_in() and not r.penned(), "key": r.pen_key(), "faced": r.pen_faced(), "asks": r.guide_now(), "mission": r.mission(), "stuck": r.stuck(), "runs": r.runs,
		"pieces": 0 if r.pen.is_empty() or r.pen_at == r.PEN_GONE else r.pen["pieces"].filter(r._pen_stops).size()}

## The harvest robot (#275): whose it is, what it is about, where, and what it has done. `rest`: a digest of all it remembers.
func _robot() -> Dictionary:
	var r: Object = game.rules
	if r.bot == null:
		return {"owned": false, "offered": r.robot_offered()}
	var b: Object = r.bot
	return {"owned": true, "does": b.doing(r), "rests": b.rests, "works_in": b.work, "x": snappedf(b.at.x, 0.001), "z": snappedf(b.at.y, 0.001), "cargo": b.cargo, "holds": r.value("robot.carry"), "cut": b.cut, "brought": b.brought,
		"trips": b.trips, "could_be_called_to": r.field.clusters[r.robot_wanted()]["id"] if r.robot_wanted() >= 0 else "", "rest": carry.rest(b, ["_ways", "_table", "_of", "_box"])}

## The delivery robot (#284), in the same way.
func _porter() -> Dictionary:
	var r: Object = game.rules
	if r.porter_bot == null:
		return {"owned": false, "here": r.porter_here(), "offered": r.porter_offered()}
	var b: Object = r.porter_bot
	return {"owned": true, "does": b.doing(r), "rests": b.rests, "goal": b.goal, "x": snappedf(b.at.x, 0.001), "z": snappedf(b.at.y, 0.001), "cargo": b.cargo, "holds": r.value("porter.carry"), "carried": b.carried,
		"earned": str(b.earned), "trips": b.trips, "rest": carry.rest(b, ["_table", "_box"])}

func _clusters() -> Dictionary:
	var out := {}
	for i in game.rules.field.clusters.size():
		var c: Dictionary = game.rules.field.clusters[i]
		out[c["id"]] = {"size": c["size"], "cut": game.rules.field.cut[i], "gives": game.rules.buff(i)["stat"], "bp": int(game.rules.buff(i)["bp"]), "known": game.rules.known(i), "shown": game.rules.shown_gift(i)["stat"]}      # gives: the truth, for QA; shown: what a player may see (#260)
	return out

## The upgrades the player can see, and what the next one of each costs in hundredths (-1: bought out).
func _shown() -> Dictionary:
	var out := {}
	for u in game.rules.data["upgrades"]:
		if game.rules.shown(u["id"]):
			out[u["id"]] = game.rules.price(u["id"])
	return out

func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()

## The two buildings, the plant in reach and, while the tree is open, its nodes: where they are on the screen.
func entities(kind: String, offset: int, limit: int) -> Dictionary:
	if not kind in ["", "building", "gate", "plant", "upgrade", "tab", "stand", "robot"]:        # no kind asks for every kind
		return {"error": "no kind %s" % kind}
	var ids: Array = []
	if kind in ["", "building"]:
		ids.append_array(["building:machine", "building:stall"])
	if kind in ["", "gate"] and game.rules.penned():
		ids.append("gate:enclosure")
	if kind in ["", "robot"] and game.rules.plan != null:
		ids.append("robot:harvest")          # in its shed until it is bought
		if game.rules.porter_here():
			ids.append("robot:porter")
	if kind in ["", "stand"]:
		for t in game.rules.data["tools"]:
			if t.has("stand"):
				ids.append("stand:" + String(t["id"]))
	if kind in ["", "upgrade"] and game.page == "upgrades":
		ids.append_array(_shown().keys().filter(func(n: String) -> bool: return game.rules.upgrade(n)["tab"] == game.tree._tab).map(func(n: String) -> String: return "upgrade:" + n))      # of the open page
	if kind in ["", "tab"] and game.page == "upgrades":
		ids.append_array(game.tree._tabs.keys().map(func(t: String) -> String: return "tab:" + t))      # the pages (#268)
	if kind in ["", "plant"] and game.rules.aimed() >= 0:
		ids.append("plant:%d" % game.rules.aimed())
	return {"items": ids.slice(offset, offset + limit).map(entity), "total": ids.size()}

func entity(id: String) -> Dictionary:
	var name := id.get_slice(":", 1)
	if id.begins_with("upgrade:"):
		var node: Control = game.tree._nodes.get(name)
		if game.page != "upgrades" or node == null or not node.is_visible_in_tree():
			return {}
		var mid := node.get_global_rect().get_center()
		return {"id": id, "kind": "upgrade", "x": mid.x, "y": mid.y, "r": node.size.x * 0.5, "level": game.rules.level(name), "price": game.rules.price(name)}      # a tap on it buys (#278)
	if id.begins_with("tab:"):
		if game.page != "upgrades" or not game.tree._tabs.has(name):
			return {}
		var on_tab: Vector2 = game.tree._tabs[name].get_global_rect().get_center()
		return {"id": id, "kind": "tab", "x": on_tab.x, "y": on_tab.y, "r": game.tree._side * 0.5, "open": game.rules.tab_open(name), "chosen": game.tree._tab == name}
	var at := Vector3.ZERO
	if id.begins_with("building:") and name in ["machine", "stall"]:
		at = Vector3(game.rules.data[name]["x"], 1.2, game.rules.data[name]["z"])
	elif id == "gate:enclosure" and game.rules.penned():
		at = Vector3(game.rules.pen["gate"]["at"].x, 1.18, game.rules.pen["gate"]["at"].y)
	elif id == "robot:harvest" and game.rules.plan != null:
		var there: Vector2 = game.rules.bot.at if game.rules.bot != null else game.rules.shed_at()
		at = Vector3(there.x, game.rules.ground(there) + 0.5, there.y)
	elif id == "robot:porter" and game.rules.porter_here():
		var by: Vector2 = game.rules.porter_bot.at if game.rules.porter_bot != null else game.rules.porter_at()
		at = Vector3(by.x, game.rules.ground(by) + 0.6, by.y)
	elif id.begins_with("stand:") and game.rules.tool(name).has("stand"):
		at = Vector3(game.rules.stand(game.rules.tool(name)).x, 1.2, game.rules.stand(game.rules.tool(name)).y)
	elif id.begins_with("plant:") and name.is_valid_int() and game.rules.field.standing(name.to_int()):
		var c: Vector2 = game.rules.field.centre(name.to_int())
		at = Vector3(c.x, 1.2, c.y)
	else:
		return {}
	var camera: Camera3D = game.view.camera
	var on := camera.unproject_position(at) if not camera.is_position_behind(at) else Vector2(-1, -1)
	return {"id": id, "kind": id.get_slice(":", 0), "x": on.x, "y": on.y, "r": 40, "world_x": at.x, "world_z": at.z}

# ---- checkpoints: the rules and the corn whole, to the bit (carry.gd) ---------------------------------------------------------------

## The run, and what each finger on the glass has as its job: Studio puts a finger down again where it landed and the game is not told (runner.gd
## _hold_again), so a thumb that holds the stick at a checkpoint walks on only if the checkpoint knows it. A player's own save knows no fingers.
func _run() -> Array:
	return [game, game.touch]

func _opts() -> Dictionary:
	return {"only": true, "leave": LEFT}

func snapshot(_o := {}) -> Dictionary:
	var out: Dictionary = carry.pack(_run(), _opts())
	if not out.has("error"):
		out["tick"] = clock()
	return out

func restore(data: Dictionary, opts := {}) -> Dictionary:
	if not data.has("tree") or not data.has("tick"):
		return {"error": "not a checkpoint of this adapter"}
	if not bool(opts.get("rebuilt", false)):
		_reload_pending = true
		return {"reload": String(game.scene_file_path)}
	var why: String = carry.unpack(_run(), data, _opts())
	if why != "":
		return {"error": why}
	if game.rules.bot != null:
		game.rules.bot.anew()                # the corn is another: it looks its field up again
	game.show_now()
	game.touch.show_now()
	_said = int(game.rules.news_count)
	if clock() != int(data["tick"]):
		return {"error": "restored at tick %d, not the checkpoint's %d" % [clock(), int(data["tick"])]}
	return {"ok": true, "picture": true}

# ---- commands: what the hands and the keys call -----------------------------------------------------------------------------------

func command(name: String, args: Dictionary) -> Dictionary:
	match name:
		"pause":
			game.set_paused(bool(args.get("on", true)))
			return {"done": true, "paused": game.paused}
		"qa_tools":
			game.rules.qa = bool(args.get("on", true)) and game.may_qa()      # the session's own throw-away home: no save of a player is near
			return {"done": true, "qa": game.rules.qa}
		"open_enclosure":                    # FIXTURE, as qa_tools is: a session that is not about the first enclosure begins outside it
			game.rules.pen_at = game.rules.PEN_GONE
			game.show_now()
			return {"done": true, "stands": game.rules.penned()}
		"own_robot":                         # FIXTURE: the harvest robot without its price; a session about the robot begins with it
			if game.rules.plan == null or game.rules.penned():
				return {"error": "E_PRECONDITION", "message": "the robot's shed is outside the first enclosure: open_enclosure first"}
			if game.rules.bot == null:
				game.rules.own_robot()
			game.show_now()
			return {"done": true, "robot": _robot()}
		"own_porter":                        # FIXTURE: the delivery robot without its price; it needs the first one, as in a game
			if not game.rules.porter_here():
				return {"error": "E_PRECONDITION", "message": "the delivery robot comes when the harvest robot is owned: own_robot first"}
			if game.rules.porter_bot == null:
				game.rules.own_porter()
			game.show_now()
			return {"done": true, "porter": _porter()}
		"theme":                             # asks for it as the player would: it comes while the game stands (or on the title), never while it goes on
			var id := StringName(str(args.get("id", "")))
			if not game.wardrobe.ready_to(id):
				return {"error": "E_PRECONDITION", "message": "there is no theme %s to be worn" % id}
			game.wardrobe.wear(id)
			return {"done": true, "theme": _theme()}
		"new_game":
			game.new_game(true)          # with the luck attach named
			_said = 0
			return {"done": true, "clock_rebase": "a new game", "clock_rebase_to": 0}
	return {"error": "E_UNKNOWN_COMMAND", "message": "no command %s" % name}
