extends RefCounted
## GAMO Studio adapter for Snowball Relay (Step 30, architecture/ADOPTION.md). The rules are a RefCounted (Sim.gd) stepped by
## Main._process with the frame's delta; Main keeps the sum of those deltas (_clock) and never resets it, so that sum in sixtieths
## is the clock. The tick ends after Main's _process. Nothing of the game is changed and it knows nothing of this file.
##
## The global generator is used for sparks only (the rules have a seeded one). It is pinned to the tick all the same: two sessions
## then draw the same picture, and a checkpoint compares to the bit. The core gesture is a swipe: Studio's drag (input.gesture).

const RATE := 60.0
const PIN := 20260930            # the same for both prototypes: any number

var game: Node = null
var bypass := {}
var canvas_open := true
var carry: RefCounted = null
var ring: RefCounted = null
var _mode := "realtime"
var _seen := {}
var _reload_pending := false

## What a checkpoint does not carry, and why (carry.gd `leave`).
const LEAVE := {"Main.gd:_haptics": "whether the browser can vibrate: this browser's own answer"}
const BROWSER := ["_haptics", "_buzz_t"]     # and when it last did, which only a browser that can moves: in no comparison of a native run with a Web one

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "engine_fixed_step": true, "snapshot": true,
		"tick_phase": "idle", "hold_reasons": [], "projection": true, "events": true, "draw_gate": true, "presentation_binding": "exact"}

func attach(scene: Node, ctx: Dictionary) -> void:
	_mode = String(ctx.get("mode", _mode))
	if game == scene and attached():
		return
	if carry == null:
		carry = ctx["carry"].new()
		ring = carry.Ring.new()
	game = scene
	_reload_pending = false
	canvas_open = true
	_seen = _counts()

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()

func clock_mode(mode: String) -> void:
	_mode = mode

func clock() -> int:
	return roundi(float(game._clock) * RATE)

func hold() -> Array:
	return []

func barrier() -> String:
	return "scene_change_pending" if _reload_pending else ""

func before_inputs(_tick: int) -> void:
	pull()                                # nothing in the game's handlers draws: what a push throws about is drawn in _process

func before_tick() -> void:
	if _mode != "realtime":
		seed(hash([PIN, clock() + 1]))
	if not canvas_open:
		game._layout()          # its picture lays the controls out at every frame; with no picture they would lie as at the last touch
	if bool(bypass.get("wall_roll", false)):
		# a planted fault: the ball rolls on by the wall clock, a different way at every speed. The matrix must catch it
		var now := Time.get_ticks_usec()
		game.sim.dist += float(now - int(bypass.get("_wall_last", now))) / 1000000.0
		bypass["_wall_last"] = now

## Its _draw lays the controls out and writes nothing else that a rule or a tap reads: before_tick does that where nothing is drawn.
func draw_gate(open: bool) -> void:
	canvas_open = open
	if attached():
		game.visible = open

func seed_bypass(rule: String, on: bool, _args := {}) -> void:
	bypass[rule] = on

# ---- events: what the rules counted, told apart once a tick (the game drains its own queue within the frame) -------------------

func _counts() -> Dictionary:
	var s: Object = game.sim
	return {"sim": s.get_instance_id(), "pushes": s.pushes, "breaks": s.breaks, "rolls": s.rolls, "lv": (s.lv as Array).duplicate()}

func pull() -> void:
	if not attached():
		return
	var now := _counts()
	var tick := clock()
	if now["sim"] != _seen["sim"]:
		ring.add("reset", tick, {})
	else:
		if now["pushes"] != _seen["pushes"]:
			ring.add("push", tick, {"count": now["pushes"], "speed": game.sim.speed})
		if now["breaks"] != _seen["breaks"]:
			ring.add("break", tick, {"props": int(now["breaks"]) - int(_seen["breaks"]), "earned": game.sim.earned})
		if now["rolls"] != _seen["rolls"]:
			ring.add("stop", tick, {"seconds": game.sim.last_roll_len})
		for i in 5:
			if now["lv"][i] != _seen["lv"][i]:
				ring.add("buy", tick, {"upgrade": String(game.Sim.NAMES[i]).to_lower(), "level": now["lv"][i]})
	_seen = now

func event_window() -> Dictionary:
	pull()
	return ring.window()

func events_since(seq: int) -> Array:
	pull()
	return ring.since(seq)

# ---- state -------------------------------------------------------------------------------------------------------------------

func project(select: String) -> Dictionary:
	if select == "presentation" or select.begins_with("presentation."):
		return carry.pick({"presentation": {"canvas_open": canvas_open, "particles": (game._particles as Array).size(), "zoom": game._zoom, "shown": game._gain_shown}}, select)
	if select == "game" or select.begins_with("game."):
		return carry.pick({"game": {"fingerprint": carry.fingerprint([game], _opts()), "version": str(ProjectSettings.get_setting("application/config/version", ""))}}, select)
	var s: Object = game.sim
	var up := {}
	for i in 5:
		up[String(game.Sim.NAMES[i]).to_lower()] = {"level": s.lv[i], "cost": s.cost(i), "affordable": s.can_buy(i), "maxed": s.maxed(i)}
	var all := {
		"tick": clock(),
		"economy": {"snow": s.snow, "earned": s.earned},
		"ball": {"mass": s.mass, "radius": s.radius(), "distance": s.dist, "speed": s.speed, "top_speed": s.v0(), "roll_s": s.roll_time(), "rolling": s.speed > 0.0},
		"upgrades": up,
		"road": {"props": (s.props as Array).size(), "next": s.props[0]["d"] if not (s.props as Array).is_empty() else -1.0, "digest": carry.digest([s.props])},
		"totals": {"pushes": s.pushes, "breaks": s.breaks, "rolls": s.rolls, "moving_s": s.moving_time},
		"gesture": {"down": game._gid != -99, "on": game._g_target, "path_px": game._g_len, "held_s": (game._clock - game._g_t0) if game._gid != -99 else 0.0},
		"view": {"panel": game.panel_open, "mirror": game.mirror, "numbers_hidden": game.numbers_hidden, "muted": game.muted},
		"session_s": game._clock - game._session_t0,
		"rest": {"main": carry.rest(game, BROWSER), "sim": carry.rest(s), "metrics": carry.rest(game.metrics), "generator": str(s._rng.state)},
	}
	return all if select == "" or select == "all" else carry.pick(all, select)

func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()

## Where a tap lands: the upgrades, the pad, the small buttons (each a rectangle Main lays out every frame).
func entities(kind: String, offset: int, limit: int) -> Dictionary:
	if not kind in ["", "ui"]:
		return {"error": "no kind %s" % kind}
	var ids: Array = (game._rects as Dictionary).keys().filter(func(k: String) -> bool: return k != "u")
	ids.sort()
	var items: Array = []
	for k in ids.slice(offset, offset + limit):
		items.append(entity("ui:%s" % k))
	return {"items": items, "total": ids.size()}

func entity(id: String) -> Dictionary:
	var k := id.trim_prefix("ui:")
	if not id.begins_with("ui:") or not (game._rects as Dictionary).has(k):
		return {}
	var r: Rect2 = game._rects[k]
	var c := r.get_center()
	return {"id": id, "kind": "ui", "x": c.x, "y": c.y, "w": r.size.x, "h": r.size.y}

# ---- checkpoints ---------------------------------------------------------------------------------------------------------------

func _opts() -> Dictionary:
	return {"leave": LEAVE, "shown": [game]}

func snapshot(_o := {}) -> Dictionary:
	var out: Dictionary = carry.pack([game], _opts())
	if not out.has("error"):
		out["tick"] = clock()
	return out

func restore(data: Dictionary, opts := {}) -> Dictionary:
	if not data.has("tree") or not data.has("tick"):
		return {"error": "not a checkpoint of this adapter"}
	if not bool(opts.get("rebuilt", false)):
		_reload_pending = true
		return {"reload": String(game.scene_file_path)}
	var why: String = carry.unpack([game], data, _opts())
	if why != "":
		return {"error": why}
	AudioServer.set_bus_mute(0, bool(game.muted))
	_seen = _counts()
	if clock() != int(data["tick"]):
		return {"error": "restored at tick %d, not the checkpoint's %d" % [clock(), int(data["tick"])]}
	return {"ok": true, "picture": true}

# ---- commands: what a finger or a key calls -------------------------------------------------------------------------------------

func command(name: String, args: Dictionary) -> Dictionary:
	match name:
		"push":
			return {"done": bool(game._do_push(clampf(float(args.get("strength", 0.7)), 0.45, 1.0))), "speed": game.sim.speed}
		"buy":
			var i := (game.Sim.NAMES as Array).map(func(n: String) -> String: return n.to_lower()).find(String(args.get("upgrade", "")))
			if i < 0:
				return {"error": "E_SCHEMA", "message": "no upgrade %s" % args.get("upgrade")}
			return {"done": bool(game._buy(i)), "level": game.sim.lv[i], "snow": game.sim.snow}
		"settings":
			var now := {"panel": game.panel_open, "mirror": game.mirror, "numbers": not game.numbers_hidden, "sound": not game.muted}
			var keys := {"panel": "info", "mirror": "mirror", "numbers": "num", "sound": "mute"}
			for k: String in keys:
				if args.has(k) and bool(args[k]) != bool(now[k]):
					game._press_button(keys[k])
			return {"done": true, "settings": {"panel": game.panel_open, "mirror": game.mirror, "numbers": not game.numbers_hidden, "sound": not game.muted}}
		"view":
			var which := String(args.get("toggle", ""))
			var key: String = {"panel": "info", "mirror": "mirror", "numbers": "num", "sound": "mute"}.get(which, "")
			if key == "":
				return {"error": "E_SCHEMA", "message": "nothing to toggle named %s" % which}
			game._press_button(key)
			return {"done": true, "view": project("view")["value"]}
		"new_session":
			game._reset()
			return {"done": true}
	return {"error": "E_UNKNOWN_COMMAND", "message": "no command %s" % name}
