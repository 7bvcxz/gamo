extends RefCounted
## GAMO Studio adapter for the Momonium Fun Lab (Step 30, architecture/ADOPTION.md): a launcher and nine small experiments, each run from
## nothing and kept nowhere. Every experiment moves by tick(dt), which the frame around it (LabHost) calls once a frame.
## - The clock is the run's own play time (LabSession.active_ms); on the launcher, where nothing is played, the time its sea has moved.
##   Opening, leaving and restarting begin another of these: the adapter goes on counting from the tick it was at.
## - The app and its frame run while the tree is paused (PROCESS_MODE_ALWAYS), so a frame between two ticks would be play time. Under
##   Studio's clock they are ordinary nodes; under the game's own driver they are as the game made them.
## - The page's lost focus stops the run: a hold.
## - The Lab keeps nothing, so there is no checkpoint: a run is had again by its inputs, from its start.

const RATE := 60.0

var game: Node = null
var bypass := {}
var carry: RefCounted = null
var ring: RefCounted = null
var _mode := "realtime"
var _base := 0                     # the tick at which the present run (or launcher) began
var _last := 0
var _source: Object = null
var _log: Object = null
var _log_total := 0

## What of each experiment is a rule or decides a tap. The rest of its variables are its picture.
const RULES := {
	"island": ["coins", "earned", "level"],
	"evolution": ["coins", "earned", "level", "cycle_t", "passes"],
	"rock": ["coins", "earned", "pick", "rock_index", "hp", "max_hp", "taps", "hits", "misses", "damage_total", "breaks", "first_break_ms", "rise_left"],
	"rock-plus": ["coins", "earned", "pick", "rock_index", "hp", "max_hp", "taps", "hits", "hold_hits", "misses", "damage_total", "breaks", "big_breaks", "chunks", "chunk_coins",
		"first_break_ms", "rise_left", "_hold_left", "_burst_reward", "_rock_paid", "_holding", "_hold_t"],
	"harvest": ["coins", "earned", "level", "progress", "ripe", "harvests", "last_payout", "ready_wait_ms", "_this_wait_ms", "_rest"],
	"tycoon": ["coins", "earned", "level"],
	"tycoon-plus": ["coins", "earned", "level"],
	"tree": ["coins", "earned", "stage"],
	"stub": ["coins", "level"],
}
## Of the run's record: the second it began and the frame rates noted at three, five, ten and fifteen minutes are wall time.
const RECORD_WALL := ["started_unix", "at_three", "at_marks", "probe"]

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "engine_fixed_step": true, "snapshot": false,
		"tick_phase": "idle", "hold_reasons": ["paused"], "projection": true, "events": true, "presentation_binding": "tolerance",
		"presentation_reason": "the crops of Harvest sway by the wall clock and two hit sounds within 40 ms of wall time are one; everything else follows the frame delta"}

func attach(scene: Node, ctx: Dictionary) -> void:
	_mode = String(ctx.get("mode", _mode))
	if game == scene and attached():
		return
	if carry == null:
		carry = ctx["carry"].new()
		ring = carry.Ring.new()
	game = scene
	if game._ui == null:
		return
	game._ui.child_entered_tree.connect(func(n: Node) -> void: n.ready.connect(_own_clock, CONNECT_ONE_SHOT))
	_own_clock()

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion() and game._ui != null

func clock_mode(mode: String) -> void:
	_mode = mode
	_own_clock()

func _own_clock() -> void:
	if not attached():
		return
	var how := Node.PROCESS_MODE_ALWAYS if _mode == "realtime" or bool(bypass.get("runs_while_paused", false)) else Node.PROCESS_MODE_INHERIT
	game.process_mode = how
	if game.host != null:
		game.host.process_mode = how

func clock() -> int:
	var now: Object = game.host.session if game.host != null else game.launcher
	if now != _source:
		_source = now
		_base = _last
	var own := 0.0
	if game.host != null:
		own = float(now.active_ms) / 1000.0
	elif now != null:
		own = float(now._ocean._time)
	_last = _base + roundi(own * RATE)
	return _last

func hold() -> Array:
	return ["paused"] if game.host != null and game.host.is_paused() else []

func barrier() -> String:
	return ""

func before_inputs(_tick: int) -> void:
	clock()                        # where the run is, asked before an input may end it: the next one begins there
	pull()

func before_tick() -> void:
	if bool(bypass.get("wall_coins", false)) and game.host != null:
		# a planted fault: coins by the wall clock, another amount at every speed. The matrix must catch it
		var now := Time.get_ticks_msec()
		game.host.experiment.coins += now - int(bypass.get("_wall_last", now))
		bypass["_wall_last"] = now

func seed_bypass(rule: String, on: bool, _args := {}) -> void:
	bypass[rule] = on
	_own_clock()

# ---- events: the lines of the run's own record ---------------------------------------------------------------------------------

func pull() -> void:
	if not attached() or game.host == null:
		return
	var s: Object = game.host.session
	if s != _log:
		_log = s
		_log_total = 0
	var lines: Array = (s.events as Array).duplicate(false)
	for i in range(_log_total, lines.size()):
		var e: Dictionary = (lines[i] as Dictionary).duplicate(true)
		var kind := String(e.get("kind", "line"))
		e.erase("kind")
		e["run"] = game.host.exp_id
		ring.add(kind, clock(), e)
	_log_total = lines.size()

func event_window() -> Dictionary:
	pull()
	return ring.window()

func events_since(seq: int) -> Array:
	pull()
	return ring.since(seq)

# ---- state -------------------------------------------------------------------------------------------------------------------

func project(select: String) -> Dictionary:
	if select == "presentation" or select.begins_with("presentation."):
		return carry.pick({"presentation": {"nodes": game.get_tree().get_node_count(), "sea": game.launcher._ocean._time if game.launcher != null else game.host.experiment.ocean._time}}, select)
	if select == "game" or select.begins_with("game."):
		return carry.pick({"game": {"version": str(ProjectSettings.get_setting("application/config/version", "")), "variables": _whole()}}, select)
	var all := {
		"tick": clock(),
		"app": {"screen": "launcher" if game.host == null else "run", "experiment": game.host.exp_id if game.host != null else "", "way": game.host.alt if game.host != null else "",
			"calm": game.reduced_motion, "muted": game.audio.muted, "runs_ended": (game.history as Array).size() + ((game.host.finished as Array).size() if game.host != null else 0)},
		"run": {}, "rules": {}, "line": {}, "offer": {}, "view": {},
	}
	if game.host != null:
		var h: Node = game.host
		var x: Node = h.experiment
		var s: Object = h.session
		all["run"] = {"ms": s.active_ms, "number": h.runs, "paused": (h.paused_reasons as Dictionary).keys(), "actions": s.counts, "upgrades": (s.upgrades as Array).size(), "milestones": (s.milestones as Array).size(), "record": carry.rest(s, RECORD_WALL)}
		for k in RULES.get(h.exp_id, []):
			all["rules"][String(k).trim_prefix("_")] = x.get(k)
		if "line" in x:
			all["line"] = {"items": (x.line.items as Array).size(), "spawned": x.line.spawned, "delivered": x.line.delivered, "coins_made": x.line.coins_made, "rest": carry.rest(x.line, [])}
		var offer: Dictionary = x.action_info()
		all["offer"] = {"what": str(offer.get("label", "")), "cost": offer.get("cost", 0), "affordable": bool(offer.get("affordable", true))} if not offer.is_empty() else {}
		all["view"] = {"question": h.intent_card.visible, "report": h.report_panel.visible}
	return all if select == "" or select == "all" else carry.pick(all, select)

## Every plain variable of the run, its picture's too, but for the ones the wall clock moves: what a matrix compares at its probes.
func _whole() -> Dictionary:
	if game.host == null:
		return {"launcher": carry.rest(game.launcher, [])}
	var out := {"frame": carry.rest(game.host, ["t15_saves", "finished"]), "finished": carry.digest([_undated(game.host.finished)]), "experiment": carry.rest(game.host.experiment, ["hit_sounds", "_sound_ms"])}
	for k in ["swing", "bits", "bar", "rock_view", "momo", "ocean", "island"]:
		if k in game.host.experiment:
			out[k] = carry.rest(game.host.experiment.get(k), [])
	return out

## A run's record without the date it began and the frames a second it had: the machine's, in every mark of it.
func _undated(v: Variant) -> Variant:
	if v is Array:
		return (v as Array).map(_undated)
	if v is Dictionary:
		var out := {}
		for k in v:
			if not str(k) in ["started", "fps"]:
				out[k] = _undated(v[k])
		return out
	return v

func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()

## Every place a tap lands on this screen: the Lab's own lists of them, and the rock.
func _places() -> Dictionary:
	var out := {}
	if game.host == null:
		for of in [game.launcher.focus_rects(), game.launcher.rects()]:
			for k in of:
				out["ui:%s" % k] = of[k]
		return out
	var rects: Dictionary = game.host.rects()
	for k in rects:
		if k != "resource":            # a number, not a button
			out["ui:%s" % k] = rects[k]
	var x: Node = game.host.experiment
	if "rock_view" in x:
		var at: Vector2 = x.rock_view.get_global_transform() * x.rock_view.centre
		out["ui:rock"] = [at.x, at.y, 0.0, 0.0]
	return out

func entities(kind: String, offset: int, limit: int) -> Dictionary:
	if not kind in ["", "ui"]:
		return {"error": "no kind %s" % kind}
	var ids: Array = _places().keys()
	ids.sort()
	return {"items": ids.slice(offset, offset + limit).map(entity), "total": ids.size()}

func entity(id: String) -> Dictionary:
	var p := _places()
	if not p.has(id):
		return {}
	var r: Array = p[id]
	return {"id": id, "kind": "ui", "x": r[0] + r[2] * 0.5, "y": r[1] + r[3] * 0.5, "w": r[2], "h": r[3]}

# ---- commands ------------------------------------------------------------------------------------------------------------------

func command(name: String, args: Dictionary) -> Dictionary:
	var h: Node = game.host
	if h == null and name in ["press", "strike", "answer", "restart", "sound", "background", "prepare"]:
		return {"done": false, "why": "no experiment is open"}
	match name:
		"open":
			game.route["alt"] = String(args.get("way", ""))
			game.open(String(args.get("experiment", "")))
			return {"done": game.host != null and game.host.exp_id == String(args.get("experiment", ""))}
		"back":
			game.back()
			return {"done": game.host == null}
		"press":
			var bought: int = int((h.session.counts as Dictionary).get("button", 0))
			h.press_action()
			return {"done": int((h.session.counts as Dictionary).get("button", 0)) > bought, "coins": h.experiment.coins}
		"strike":
			var x: Node = h.experiment
			if not "rock_view" in x:
				return {"done": false, "why": "this experiment has no rock"}
			var had: int = x.hits
			var at: Vector2 = x.rock_view.get_global_transform() * x.rock_view.centre
			x.tap_at(x.get_global_transform().affine_inverse() * at)
			return {"done": x.hits > had, "hp": x.hp, "coins": x.coins}
		"answer":
			if not h.intent_card.visible:
				return {"done": false, "why": "nothing is asked"}
			h.answer_intent(String(args.get("answer", "no")))
			return {"done": not h.intent_card.visible}
		"restart":
			h.restart()
			return {"done": true, "run": h.runs}
		"settings":
			var now := {"sound": not game.audio.muted}
			if args.has("sound") and bool(args["sound"]) != bool(now["sound"]):
				if h == null:
					return {"done": false, "why": "no experiment is open: the speaker is on an experiment's page", "settings": now}
				h.sound_button.pressed.emit()
			return {"done": true, "settings": {"sound": not game.audio.muted}}
		"sound":
			h.sound_button.pressed.emit()
			return {"done": true, "muted": game.audio.muted}
		"background":
			h.set_pause("focus", bool(args.get("on", true)))
			return {"done": true, "paused": h.is_paused()}
		"prepare":
			return {"done": true, "answer": str(game.bridge.query("dev_%s" % String(args.get("what", "")), args.get("value", null)))}
	return {"error": "E_UNKNOWN_COMMAND", "message": "no command %s" % name}
