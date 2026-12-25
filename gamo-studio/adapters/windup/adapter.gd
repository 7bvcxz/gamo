extends RefCounted
## GAMO Studio adapter for Windup (Step 30, architecture/ADOPTION.md). One function moves everything, rules, picture and scheduled
## sound: WindupMain.advance(seconds), called by its _process with the frame's delta. Under Studio a frame is 1/60 s and one piece.
## - The clock is AtelierView._anim, the sum of the game time the view was given. GameClock.time is not it: a new game (the restart
##   button, a legal press) starts it again from 0.
## - The game pauses itself: the window losing focus, the page hidden. Its frames still run and its clock stands: a hold. While it lasts
##   only the environment and a press that ends it get through (a press on the key takes the focus back and counts, as in the game).
## - There is no randomness in it, and the wall clock is read for the date in the save only.

const RATE := 60.0

var game: Node = null
var bypass := {}
var canvas_open := true
var carry: RefCounted = null
var ring: RefCounted = null
var _mode := "realtime"
var _log: Object = null            # the game's own event log, read by place: it is cleared by a new game
var _log_at := 0
var _log_total := 0
var _reload_pending := false

const LEAVE := {
	"web.gd:_callbacks": "the page's listeners: this browser's",
	"web.gd:_document": "the page",
	"bridge.gd:_callbacks": "the page's functions: this browser's",
}

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "engine_fixed_step": true, "snapshot": true,
		"tick_phase": "idle", "hold_reasons": ["focus", "hidden"], "hold_actions": [], "projection": true, "events": true, "draw_gate": true, "presentation_binding": "exact"}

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
	_mark_log()

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()

func clock_mode(mode: String) -> void:
	_mode = mode

func clock() -> int:
	return roundi(float(game.view._anim) * RATE)

func hold() -> Array:
	return (game.clock._reasons as Dictionary).keys().filter(func(r: String) -> bool: return r in ["focus", "hidden"])

## A press on the key, or Space, while the only reason is the lost focus: the player is back (WindupMain.press).
func gesture_ends_hold(e: Dictionary) -> bool:
	if (game.clock._reasons as Dictionary).keys() != ["focus"] or not bool(e.get("pressed", false)):
		return false
	if String(e["kind"]) == "key":
		return int(e["keycode"]) == KEY_SPACE
	return bool(game.view.key_hit(game.view.to_local(Vector2(float(e["x"]), float(e["y"])))))

func barrier() -> String:
	return "scene_change_pending" if _reload_pending else ""

func before_inputs(_tick: int) -> void:
	pull()

func before_tick() -> void:
	if bool(bypass.get("wall_energy", false)):
		# a planted fault: energy that the wall clock gives, another amount at every speed. The matrix must catch it. (It moved the atelier's time before, which
		# only says when the next turn may come: at two speeds that let every turn come the energy was the same, and the fault went by.)
		var now := Time.get_ticks_usec()
		game.atelier.energy += float(now - int(bypass.get("_wall_last", now))) / 1000000.0
		bypass["_wall_last"] = now

## Its _draw functions paint; what a tap hits is laid out in _layout and advance().
func draw_gate(open: bool) -> void:
	canvas_open = open
	if attached():
		game.view.visible = open
		game.hud.visible = open

func seed_bypass(rule: String, on: bool, _args := {}) -> void:
	bypass[rule] = on

# ---- events: the game's own log ---------------------------------------------------------------------------------------------

func _mark_log() -> void:
	_log = game.telemetry
	_log_total = _log_count()

## How many events the log has had since it was last cleared.
func _log_count() -> int:
	return (game.telemetry.events as Array).size() + int(game.telemetry.dropped)

func pull() -> void:
	if not attached():
		return
	var now := _log_count()
	if now < _log_total or game.telemetry != _log:
		_log_total = 0                       # a new game began its log again: the line that said so was cleared with it
		ring.add("restart", clock(), {"session": game.session})
		_log = game.telemetry
	var events: Array = game.telemetry.events
	for i in range(events.size() - (now - _log_total), events.size()):
		var e: Dictionary = events[i].duplicate()
		var kind := String(e["ev"])
		e.erase("ev")
		ring.add(kind, clock(), e)
	_log_total = now

func event_window() -> Dictionary:
	pull()
	return ring.window()

func events_since(seq: int) -> Array:
	pull()
	return ring.since(seq)

# ---- state -------------------------------------------------------------------------------------------------------------------

func project(select: String) -> Dictionary:
	if select == "presentation" or select.begins_with("presentation."):
		return carry.pick({"presentation": {"canvas_open": canvas_open, "key_angle": game.view.key_angle, "gears": game.view.gears_shown(), "counter": game.hud.shown(), "flash": game.hud.flash, "notes": game.music.notes_played}}, select)
	if select == "game" or select.begins_with("game."):
		return carry.pick({"game": {"fingerprint": carry.fingerprint([game], _opts()), "build": game.build_id()}}, select)
	var a: Object = game.atelier
	var v: Object = game.view
	var places: Array = []
	for d in v.dolls:
		places.append([d.position, d.activity, d.facing, d.pose_name, d.wake_time])
	var all := {
		"tick": clock(),
		"run": {"session": game.session, "time": game.clock.time, "variant": String(game.config.variant), "paused": bool(game.clock.paused), "winds": game.winds, "presses": game.inputs, "since_save": game._since_save},
		"energy": {"now": a.energy, "by_hand": a.manual_energy, "by_dolls": a.auto_energy, "spent": a.spent, "rate": a.auto_rate(), "spring": a.spring},
		"dolls": {"awake": a.awake, "waking": a.waking, "wake_left": a.wake_left, "target": a.target(), "fill": a.target_fill(), "stage": a.stage, "digest": carry.digest([places])},
		"key": {"held": bool(game.input.holding()), "turns": a.turns, "refused": a.blocked, "can_turn": bool(a.can_turn())},
		"view": {"hint": v.hint, "hold_hint": v.hold_hint, "restart_armed": game.hud.armed, "volume": game.settings.volume_step, "reduced_motion": game.settings.reduced_motion},
		"log": {"events": _log_count(), "digest": carry.digest([game.telemetry._counts])},
		"rest": {"main": carry.rest(game), "rules": carry.rest(a), "view": carry.rest(v), "hud": carry.rest(game.hud), "input": carry.rest(game.input), "music": carry.digest([carry.rest(game.music), carry.rest(game.ambient), carry.rest(game.sfx)])},
	}
	return all if select == "" or select == "all" else carry.pick(all, select)

func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()

## Where a click lands: the key, the three buttons, the dolls and the spirit.
func _places() -> Dictionary:
	var v: Node2D = game.view
	var k: Vector2 = v.to_global(v.key_center())
	var out := {"ui:key": [k, v.KEY_HIT_RADIUS], "ui:restart": [game.hud.restart_center(), game.hud.BUTTON_RADIUS], "ui:volume": [game.hud.volume_center(), game.hud.BUTTON_RADIUS],
		"ui:motion": [game.hud.motion_center(), game.hud.BUTTON_RADIUS], "ui:spirit": [v.to_global(v._spirit_home(v.key_center())), 42.0]}
	for i in (v.dolls as Array).size():
		out["doll:%d" % i] = [v.dolls[i].global_position + Vector2(0, -38), 58.0]
	return out

func entities(kind: String, offset: int, limit: int) -> Dictionary:
	if not kind in ["", "ui", "doll"]:
		return {"error": "no kind %s" % kind}
	var ids: Array = _places().keys().filter(func(k: String) -> bool: return kind == "" or k.begins_with(kind + ":"))
	ids.sort()
	var items: Array = []
	for id in ids.slice(offset, offset + limit):
		items.append(entity(id))
	return {"items": items, "total": ids.size()}

func entity(id: String) -> Dictionary:
	var p := _places()
	if not p.has(id):
		return {}
	var out := {"id": id, "kind": id.get_slice(":", 0), "x": p[id][0].x, "y": p[id][0].y, "r": p[id][1]}
	if id.begins_with("doll:"):
		var i := int(id.get_slice(":", 1))
		out.merge({"state": game.atelier.doll_state(i), "activity": game.view.dolls[i].activity, "cost": game.balance.costs[i], "rate": game.balance.rates[i]})
	return out

# ---- checkpoints ---------------------------------------------------------------------------------------------------------------

func _opts() -> Dictionary:
	return {"leave": LEAVE, "shown": [game.view, game.hud], "rebuilt": ["res://src/core/telemetry.gd", "res://src/game/atelier.gd", "res://src/game/wind_input.gd"]}      # made by the scene itself, with its clock and its numbers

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
	game.settings.apply_audio()
	_mark_log()
	if clock() != int(data["tick"]):
		return {"error": "restored at tick %d, not the checkpoint's %d" % [clock(), int(data["tick"])]}
	return {"ok": true, "picture": true}

# ---- commands: what the mouse, Space and the three buttons call --------------------------------------------------------------------

func command(name: String, args: Dictionary) -> Dictionary:
	match name:
		"key":
			var before: int = game.atelier.turns
			if bool(args.get("down", true)):
				game.press("click")
				return {"done": game.atelier.turns > before, "turns": game.atelier.turns, "energy": game.atelier.energy}
			game.release("click")
			return {"done": true, "energy": game.atelier.energy}
		"poke":
			var p := _places()
			var id := String(args.get("what", ""))
			if not p.has(id) or id in ["ui:key", "ui:restart", "ui:volume", "ui:motion"]:
				return {"error": "E_SCHEMA", "message": "nothing to touch named %s" % id}
			game.view.poke(game.view.to_local(p[id][0]))
			return {"done": true}
		"restart":
			game.hud.press_restart()
			return {"done": true, "armed": game.hud.armed > 0.0, "session": game.session}
		"settings":
			# by name and value; the buttons step from one to the next, so they are pressed until it is there
			var steps := ["full", "half", "off"]
			if args.has("volume"):
				for _i in steps.size():
					if steps[game.settings.volume_step] == String(args["volume"]):
						break
					game.hud.volume_pressed.emit()
			if args.has("reduced_motion") and bool(args["reduced_motion"]) != game.settings.reduced_motion:
				game.hud.motion_pressed.emit()
			return {"done": true, "settings": {"volume": steps[game.settings.volume_step], "reduced_motion": game.settings.reduced_motion}}
		"comfort":
			if String(args.get("setting", "")) == "volume":
				game.hud.volume_pressed.emit()
			else:
				game.hud.motion_pressed.emit()
			return {"done": true, "volume": game.settings.volume_step, "reduced_motion": game.settings.reduced_motion}
		"variant":
			# a fixture: the variant is chosen by the address or the command line before the game starts; here a new game in another one
			var id := String(args.get("id", "c"))
			game.config.variant = id
			game.balance = load("res://src/game/balance.gd").load_variant(id)
			game.store.path = "user://windup_save%s.json" % ("" if id == "base" else "_" + id)
			game.new_game(int(args.get("seed", 1)))
			return {"done": true, "build": game.build_id()}
		"energy":
			game.atelier.energy += float(args.get("add", 0.0))
			game.atelier.manual_energy += float(args.get("add", 0.0))
			return {"done": true, "energy": game.atelier.energy}
	return {"error": "E_UNKNOWN_COMMAND", "message": "no command %s" % name}
