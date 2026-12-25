extends RefCounted
## GAMO Studio adapter for Popcorn & Glory (Step 30, architecture/ADOPTION.md). Its rules count whole milliseconds and move only by
## advance(ms), which PopApp._process calls once a frame. Four things of the app are set from outside, none of them in its code:
## - The app runs while the tree is paused (PROCESS_MODE_ALWAYS), so a frame between two ticks would be game time. Under Studio's clock
##   the root is an ordinary node; under the game's own driver it is as the game made it.
## - After a hitch the app counts the wall clock instead of the frame's delta (0.05 s and more apart). A frame of a stepped or a slow
##   session looks like a hitch. The app is told before each tick that there was no frame before it (_has_last), so it takes the delta.
## - Two taps are judged by the wall clock: the second tap on restart within 2.5 s, and a contest entry within 0.6 s of its list moving.
##   Under Studio's clock both are counted in ticks, as many as pass in that time at 1x: the wall time the app has noted is written again
##   before every tick's inputs (_bind). So the same tap at the same tick is the same tap at every speed.
## The clock is the sum of the frame deltas its purchase button keeps for its own shine (PopUpgradeButton._t): the one time in the app
## that runs on every screen and never starts again. The rules' own clock is in the state, so the two are compared at every tick.

const RATE := 60.0

var game: Node = null
var bypass := {}
var carry: RefCounted = null
var ring: RefCounted = null
var _mode := "realtime"
var _log: Object = null
var _log_total := 0
var _reload_pending := false
var _armed_tick := -1                # the tick before which restart was tapped once; -1: nobody has asked
var _moved_tick := NEVER             # the tick that last moved the contests under a finger
var _moved_seen := NEVER             # what was last written into the view's note of it
const NEVER := -1000000
const ARMED_TICKS := 150             # 2.5 s: the app's timer of that length ends in the 151st frame
const SETTLE_TICKS := 36             # 0.6 s

const LEAVE := {
	"main.gd:web": "the page this browser shows",
	"main.gd:bridge": "the page's functions",
	"main.gd:economy": "the numbers of data/, the same in every build of a commit",
	"click_rules.gd:economy": "the same numbers",
	"explosion_rules.gd:economy": "the same numbers",
	"factory_rules.gd:economy": "the same numbers",
	"perfect_rules.gd:economy": "the same numbers",
	"stand_rules.gd:economy": "the same numbers",
	"stub_rules.gd:economy": "the same numbers",
	"main.gd:prof": "milliseconds of wall time, for the developer",
	"main.gd:ui": "nodes the app makes when it starts",
	"main.gd:chooser": "a node the app makes when it starts",
	"main.gd:audio": "a node the app makes when it starts",
	"main.gd:_last_text": "the text of the last save, which holds its date: carried apart (wall), compared by nothing",
	"main.gd:_last_us": "the wall clock of the last frame",
	"main.gd:_has_last": "set before every tick",
}

## What is carried of the views: whether something is pressed, and what of them decides a tap. The rest is their picture (hundreds of
## nodes they make as they go) and they make it again from the rules.
const PRESSED := ["now_ms", "last_input_ms", "_t", "_held", "_key_held", "reduced_motion", "_jump", "_squash", "_squash_v", "_gains", "focus_releases", "milestones_shown"]
const KETTLE := PRESSED + ["_flash", "_flash_col", "_last_outcome", "_mark_ms", "_mark_age", "_mark_kind", "_chain", "_fountain", "_meter_flash", "_burst_glow"]
const KEEP := {
	"factory_view.gd": KETTLE + ["selected", "sel_machine", "sel_slot", "overview", "ov_machine", "news_open", "news_tab", "_contest_info", "_cancel_armed", "_cooking", "_spooning", "_wide_default", "_contest_sig",
		"_ov_flash_line", "_ov_flash_until", "low_effects", "ring_waiting", "_who", "_arrived",
		"announced", "_announced_at", "coach_shown", "_coach_from", "_full_until", "full_cues", "_overview_t", "_low_wallet", "_clock", "_ticker", "_cticker", "_spoon_fx", "_spoon_seen", "_events_seen",
		"_contest_before", "_contest_last", "contest_taps_held", "papers_folded", "ring_ready_flashes"],
	"stand_view.gd": KETTLE + ["_shake_dir", "_shake_anchor", "_wobble", "_crank", "_even_glow", "_shaken_ever", "_bags", "_served", "_react", "_loads", "_helper_kick", "_recipe_flash", "_auto_flash", "_cool_deny"],
	"click_view.gd": PRESSED + ["streak", "best_streak", "shown_pops", "_last_press", "_pending"],
	"perfect_view.gd": KETTLE,
	"explosion_view.gd": PRESSED + ["_show_total", "_show_drawn", "_show_len", "_show_age", "_boom", "_drops", "_tier"],
	"frame.gd": ["trial", "dev", "clock_ms", "accent", "wide", "arms_restart", "has_auto", "show_motion"],
}

## What of the screen may be another after a restore, and why; everything else is compared (carry.gd look), and what does not come back is
## named and the checkpoint refused.
const PICTURE := {
	"audio.gd": "sound: which one plays, and when, is wall time",
	"main.gd:prof": "milliseconds of wall time, for the developer",
	"main.gd:_last_us": "the wall clock of the last frame",
	"main.gd:_has_last": "set before every tick",
	"icon_button.gd:icon": "a drawing",
	"icon_button.gd:hovered": "a drawing: where the pointer rests",
	"icon_button.gd:_deny": "a drawing: a button that said no shakes for 0.4 s",
	"upgrade_button.gd:_deny": "a drawing: a button that said no shakes for 0.4 s",
	"frame.gd:_armed_at": "wall time: written again before every tick's inputs (_bind); that it is asked at all is the button's to show, and is compared",
	"press_area.gd:hovered": "a drawing: where the pointer rests",
	"upgrade_button.gd:hovered": "a drawing: where the pointer rests",
	"upgrade_button.gd:_pic_key": "what was drawn last",
	"upgrade_button.gd:_shine": "a glitter",
	"auto_button.gd:_t": "a glitter's clock",
	"auto_button.gd:_shine": "a glitter",
	"money_view.gd:_shown": "a number that counts up to the money",
	"money_view.gd:_coin": "a coin that hops",
	"actor.gd": "people and goods on their way: made again as the next ones come",
	"machine_node.gd": "how a machine was drawn last",
	"money_view.gd:_bump": "a number that hops",
	"stand_view.gd:_helper_look": "what was drawn last",
	"factory_view.gd:log_count": "how many flights of goods the view has drawn, for the game's own tests: one under way at a checkpoint is not drawn again",
	"factory_view.gd:_contest_sig_ms": "wall time: written again before every tick's inputs (_bind)",
	"factory_view.gd:_goods_key": "the state its goods were last drawn for",
	"factory_view.gd:_goods_pending": "whether the goods are to be drawn again",
	"factory_view.gd:redraws": "how often it was drawn",
	"factory_view.gd:cargo_log": "the last flights of goods, for the game's own tests",
	"factory_view.gd:_nozzle_key": "the state the nozzle was last drawn for",
	"factory_view.gd:_hint_key": "the state its hint was last drawn for",
	"factory_view.gd:_heat_shown": "the heat last drawn",
	"factory_view.gd:_cue": "the cue being drawn: which one is asked again in the next frame",
	"factory_view.gd:_cue_key": "the state the cue was last drawn for",
	"factory_view.gd:_hover": "the place the pointer lights up: asked again when it moves, and no tap asks it",
	"factory_view.gd:_stats_key": "the state the numbers were last drawn for",
	"factory_view.gd:_status": "the words of the status line, as last written",
	"factory_view.gd:_spoon_key": "the state the spoon was last drawn for",
	"factory_view.gd:_floors_key": "the state the floors were last drawn for",
	"factory_view.gd:_news_key": "the state the paper was last drawn for",
	"factory_view.gd:_belt_key": "the state the belt was last drawn for",
	"factory_view.gd:_detail_stale": "whether the detail is to be drawn again",
	"factory_view.gd:_redraw_once": "whether all is to be drawn once more",
	"factory_view.gd:prof": "milliseconds of wall time, for the developer",
	"factory_view.gd:_pt": "the wall clock of the profile",
	"factory_view.gd:_ring_key": "the state the ring was last drawn for",
	"factory_view.gd:_ring_live": "whether the ring's light is moving",
	"factory_view.gd:cargo_stats": "how many flights were drawn, for the game's own tests",
	"factory_view.gd:cast_stats": "how many people were drawn, for the game's own tests",
	"factory_view.gd:_slot_cache": "where the places are, asked anew in every frame",
	"factory_view.gd:_payers": "who walks to the counter with coins in the drawing: the sale is in the rules",
	"factory_view.gd:storm": "a developer's load test",
	"factory_view.gd:_storm_ids": "a developer's load test",
	"factory_view.gd:_storm_next": "a developer's load test",
	"factory_view.gd:_sound_t": "an ambient sound's or a wisp's clock",
	"factory_view.gd:_kitchen_run": "an ambient sound's or a wisp's clock",
	"factory_view.gd:_arrivals": "an ambient sound's or a wisp's clock",
	"factory_view.gd:_emitters": "an ambient sound's or a wisp's clock",
	"factory_view.gd:_emit_t": "an ambient sound's or a wisp's clock",
	"factory_view.gd:_emit_i": "an ambient sound's or a wisp's clock",
	"factory_view.gd:_cs_cache": "the contests as this frame asked for them: asked again in the next",
	"factory_view.gd:_cs_frame": "the contests as this frame asked for them: asked again in the next",
	"factory_view.gd:_cs_events": "the contests as this frame asked for them: asked again in the next",
}

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "engine_fixed_step": true, "snapshot": true,
		"tick_phase": "idle", "hold_reasons": [], "projection": true, "events": true, "presentation_binding": "tolerance",
		"presentation_reason": "customers, goods and icons are baked into textures over drawn frames, and the gaps between sounds are wall time; the rest of the picture follows the frame delta"}

func attach(scene: Node, ctx: Dictionary) -> void:
	_mode = String(ctx.get("mode", _mode))
	if game == scene and attached():
		return
	if carry == null:
		carry = ctx["carry"].new()
		ring = carry.Ring.new()
	game = scene
	_reload_pending = false
	_armed_tick = -1
	_moved_tick = NEVER
	_moved_seen = NEVER
	_own_clock()
	_mark_log()

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()

func clock_mode(mode: String) -> void:
	_mode = mode
	_own_clock()

func _own_clock() -> void:
	if attached():
		game.process_mode = Node.PROCESS_MODE_ALWAYS if _mode == "realtime" else Node.PROCESS_MODE_INHERIT

func clock() -> int:
	return roundi(float(game.frame.upgrade_button._t) * RATE)

func hold() -> Array:
	return []

func barrier() -> String:
	return "scene_change_pending" if _reload_pending else ""

func before_inputs(tick: int) -> void:
	pull()
	_bind(tick)

func before_tick() -> void:
	if _mode != "realtime" and not bool(bypass.get("wall_hitch", false)):
		game._has_last = false          # a planted fault leaves this out: the app's own hitch rule, another time at every speed
	if _mode != "realtime":
		if int(game.frame._armed_at) < 0:
			_armed_tick = -1
		elif _armed_tick < 0:
			_armed_tick = clock() + 1           # tapped just now
		elif clock() + 1 - _armed_tick >= ARMED_TICKS:
			game.frame._disarm()                # the app's timer ends in this frame, and would ask the wall clock whether it may
			_armed_tick = -1

## The two notes of wall time, written again in ticks: "just now" while the time has not passed, "long ago" when it has.
func _bind(tick: int) -> void:
	if _mode == "realtime":
		return
	if int(game.frame._armed_at) >= 0:
		game.frame._armed_at = Time.get_ticks_msec()
	var play: Control = game.frame.play
	if game.screen != "play" or game.exp_id != "factory" or play == null or not play.news_open or play.news_tab != "contests":
		return
	play._contest_layout(play.detail_rect())     # its picture lays the page out at every frame and notes then that the list moved; nothing may be drawn here
	if play._contest_sig_ms != _moved_seen:
		_moved_tick = tick - 1 if play._contest_sig_ms > 0 else NEVER
	play._contest_sig_ms = Time.get_ticks_msec() if tick - _moved_tick <= SETTLE_TICKS else NEVER
	_moved_seen = play._contest_sig_ms

func seed_bypass(rule: String, on: bool, _args := {}) -> void:
	bypass[rule] = on

# ---- events: the lines of the run's own log ------------------------------------------------------------------------------------

func _mark_log() -> void:
	_log = game.session
	_log_total = (game.session.lines as Array).size()

func pull() -> void:
	if not attached():
		return
	var lines: Array = game.session.lines
	if game.session != _log or lines.size() < _log_total:
		_log = game.session                  # another run began its own log
		_log_total = 0
	for i in range(_log_total, lines.size()):
		var e: Dictionary = (lines[i] as Dictionary).duplicate(true)
		var kind := String(e.get("type", "line"))
		e.erase("type")
		ring.add(kind, clock(), e)
	_log_total = lines.size()

func event_window() -> Dictionary:
	pull()
	return ring.window()

func events_since(seq: int) -> Array:
	pull()
	return ring.since(seq)

# ---- state -------------------------------------------------------------------------------------------------------------------

## What of the factory's view decides a tap: which floor, place, paper or list is open. No command carries it.
const VIEW := ["selected", "sel_machine", "sel_slot", "overview", "ov_machine", "news_open", "news_tab", "_contest_info", "_cancel_armed", "_cooking", "_spooning"]

func project(select: String) -> Dictionary:
	if select == "presentation" or select.begins_with("presentation."):
		return carry.pick({"presentation": {"button_t": game.frame.upgrade_button._t, "nodes": game.get_tree().get_node_count(), "effects": game.frame.play.fx.alive if game.frame.play != null else 0}}, select)
	if select == "game" or select.begins_with("game."):
		return carry.pick({"game": {"fingerprint": carry.fingerprint(_nodes(), _opts()), "version": game.version()}}, select)
	var playing: bool = game.screen == "play" and game.rules != null
	var all := {
		"tick": clock(),
		"app": {"screen": game.screen, "experiment": game.exp_id, "calm": game.reduced_motion, "sound": game.audio.level_name(), "parked": (game._parked as Dictionary).keys(), "finished_runs": (game.history as Array).size()},
		"run": {}, "kettle": {}, "shop": {}, "view": {}, "rest": {},
	}
	if playing:
		var r: Object = game.rules
		all["run"] = {"ms": game.clock.now_ms, "rules_ms": r.now_ms, "fraction": game.clock._ms_f - float(game.clock.now_ms), "paused": game.clock.pause_reasons(), "money": r.money, "level": r.level, "earned": r.earned, "presses": r.presses, "next_price": r.cost()}
		if "heating" in r:
			all["kettle"] = {"heating": r.heating, "heat_ms": r.heat_ms, "cooling_ms": r.cooldown_left, "gold": [r.window_start(), r.window_end(), r.burn_at()], "outcomes": r.outcomes, "crescendo": r.crescendo}
		if game.exp_id == "factory":
			all["shop"] = {"queue": (r.queue as Array).size(), "shelf": (r.shelf as Array).size(), "machines": (r.machines as Array).size(), "bin": r.bin_portions(), "sign": r.sign_tier, "packer": r.packer_tier, "flow_ms": r.flow_ms, "stats": r.stats}
			for k in VIEW:
				all["view"][k] = game.frame.play.get(k)
		var b: Control = game.frame.upgrade_button
		all["view"]["offer"] = {"what": b.art_key, "price": b.price, "enabled": b.enabled}
		all["view"]["pressed"] = game.frame.play._held or game.frame.play._key_held
		all["view"]["restart_asked"] = maxi(0, _armed_tick + ARMED_TICKS - clock()) if _armed_tick >= 0 else 0      # ticks in which a second tap restarts
		all["view"]["list_moved"] = maxi(0, _moved_tick + SETTLE_TICKS - clock())                                       # ticks in which an entry is held back
		all["rest"] = {"rules": carry.rest(r, ["_events"]), "log": (game.session.lines as Array).size()}
	return all if select == "" or select == "all" else carry.pick(all, select)

func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()

## Every place a tap lands on this screen, as the game itself lists them (PopApp._rects, in window pixels).
func _places() -> Dictionary:
	var out := {}
	var back := game.get_viewport().get_final_transform().affine_inverse()
	var rects: Dictionary = game._rects()
	for k in rects:
		var r: Array = rects[k]
		out["ui:%s" % k] = back * Rect2(r[0], r[1], r[2], r[3])
	return out

func entities(kind: String, offset: int, limit: int) -> Dictionary:
	if not kind in ["", "ui"]:
		return {"error": "no kind %s" % kind}
	var ids: Array = _places().keys()
	ids.sort()
	var items: Array = []
	for id in ids.slice(offset, offset + limit):
		items.append(entity(id))
	return {"items": items, "total": ids.size()}

func entity(id: String) -> Dictionary:
	var p := _places()
	if not p.has(id):
		return {}
	var r: Rect2 = p[id]
	return {"id": id, "kind": "ui", "x": r.get_center().x, "y": r.get_center().y, "w": r.size.x, "h": r.size.y}

# ---- checkpoints: the app, the run and the open screen's variables. The view's own nodes (customers, machines, goods) are made again by it ----

## The app, its frame, and the view of the run. On the chooser the view of the last run is still there, unseen: a second finger that goes down in the
## tick in which the first opens a run meets it (it is freed at the end of that frame), so it belongs to the checkpoint too.
func _nodes() -> Array:
	return [game, game.frame] + ([game.frame.play] if game.frame.play != null else [])

## Which experiment's view that is, by the app's own list; "" when there is none.
func _view_of() -> String:
	if game.frame.play == null:
		return ""
	var path := String((game.frame.play.get_script() as Script).resource_path)
	var list: GDScript = load("res://app/registry.gd")
	for e: Dictionary in list.EXPERIMENTS:
		if String(e["view"]) == path:
			return String(e["id"])
	return ""

func _opts() -> Dictionary:
	var play: Control = game.frame.play
	return {"leave": LEAVE, "keep": KEEP, "only": true, "objects": [play.rules] if game.screen != "play" and play != null and play.rules != null else []}      # the view left on the chooser still draws the rules it had

## The screen as a hand finds it: every place that takes a tap, as the game lists them, every control and what every script of it remembers.
func _look() -> Dictionary:
	var out: Dictionary = carry.look(game, PICTURE)
	var places := _places()
	for id in places:
		var r: Rect2 = places[id]
		out["tap"][id] = [snappedf(r.position.x, 0.01), snappedf(r.position.y, 0.01), snappedf(r.size.x, 0.01), snappedf(r.size.y, 0.01)]
	return out

## The app's own buttons, in the order of the tree. One that is held knows it (`held`), and the release on it is the press.
func _buttons() -> Array:
	var out: Array = []
	var stack: Array = [game]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and "held" in n and "enabled" in n:
			out.append(n)
		stack.append_array(n.get_children())
	return out

func snapshot(_o := {}) -> Dictionary:
	var out: Dictionary = carry.pack(_nodes(), _opts())
	if not out.has("error"):
		out["tick"] = clock()
		out["experiment"] = game.exp_id if game.screen == "play" else ""
		out["last_view"] = _view_of()
		out["button_t"] = Marshalls.raw_to_base64(var_to_bytes(game.frame.upgrade_button._t))
		out["sound"] = game.audio.level_name()
		var all := _buttons()
		out["held"] = range(all.size()).filter(func(i: int) -> bool: return all[i].held)
		out["asked"] = clock() - _armed_tick if _armed_tick >= 0 else -1
		out["moved"] = clock() - _moved_tick
		out["wall"] = {"last_text": game._last_text}
		out["picture"] = {"look": _look()}     # compared here, by apart(), with the names of what differs
	return out

func restore(data: Dictionary, opts := {}) -> Dictionary:
	for k in ["tree", "tick", "experiment", "button_t", "sound"]:
		if not data.has(k):
			return {"error": "the checkpoint has no %s" % k}
	if not bool(opts.get("rebuilt", false)):
		_reload_pending = true
		return {"reload": String(game.scene_file_path)}
	if String(data["experiment"]) != "":
		game._start(String(data["experiment"]))      # the game's own way in: the rules, the clock, the view; set over below
	elif String(data.get("last_view", "")) != "":
		game._start(String(data["last_view"]))
		game._show_chooser()
	game.audio.set_level_name(String(data["sound"]))
	game.frame.set_sound(game.audio.level_name())
	var why: String = carry.unpack(_nodes(), data, _opts())
	if why != "":
		return {"error": why}
	game._last_text = String((data.get("wall", {}) as Dictionary).get("last_text", ""))
	game.frame.upgrade_button._t = bytes_to_var(Marshalls.base64_to_raw(String(data["button_t"])))
	var shown: Object = game.rules if game.rules != null else game.frame.play.rules if game.frame.play != null else null
	if shown != null:
		game.frame.refresh(shown, game.clock.now_ms)           # what the purchase button offers, as every frame sets it (on the chooser: as the last one did)
	var all := _buttons()
	for i in data.get("held", []):
		if int(i) < all.size():
			all[int(i)].held = true
	if int(data.get("asked", -1)) >= 0:
		_armed_tick = clock() - int(data["asked"])
		game.frame._armed_at = Time.get_ticks_msec()
		game.frame.restart_button.armed = true
	_moved_tick = clock() - int(data.get("moved", -NEVER))
	_moved_seen = game.frame.play._contest_sig_ms if game.exp_id == "factory" and game.screen == "play" else NEVER
	_mark_log()
	var apart: Array = [] if bool(opts.get("other_window", false)) else carry.apart(data["picture"]["look"], _look())      # in a window of another size everything lies elsewhere: the restore says so
	if not apart.is_empty():
		return {"error": "the screen is not the one that was saved (%d things): %s" % [apart.size(), "; ".join(apart.slice(0, 40))]}
	if clock() != int(data["tick"]):
		return {"error": "restored at tick %d, not the checkpoint's %d" % [clock(), int(data["tick"])]}
	return {"ok": true, "picture": false}

# ---- commands ------------------------------------------------------------------------------------------------------------------

## The commands the views send (PopApp.on_command), with the fields each takes.
const ACTS := ["press", "release", "shake", "recipe", "build", "buy_line", "pause_all", "sell_machine", "upgrade_machine", "pause_machine", "pause_floor", "select_machine", "refill",
	"set_flavor", "finish_press", "finish_release", "news_read", "news_focus", "contest_enter", "contest_cancel", "contests_seen"]

func command(name: String, args: Dictionary) -> Dictionary:
	match name:
		"open":
			if game.screen != "chooser":
				return {"done": false, "why": "a tile is pressed on the chooser: go back first"}
			game.open(String(args.get("experiment", "")))
			return {"done": game.exp_id == String(args.get("experiment", "")), "screen": game.screen}
		"back":
			game.back()
			return {"done": game.screen == "chooser"}
		"kettle":
			if game.screen != "play":
				return {"done": false, "why": "no kettle on this screen"}
			var before: int = game.rules.presses
			game.frame.play.key(bool(args.get("down", true)))
			return {"done": true, "presses": game.rules.presses, "counted": game.rules.presses > before, "money": game.rules.money}
		"act":
			var kind := String(args.get("type", ""))
			if not kind in ACTS or game.screen != "play":
				return {"error": "E_SCHEMA", "message": "no command %s on this screen" % kind}
			var cmd := {"type": kind}
			for k in ["machine", "floor", "slot", "flavor", "id", "paused"]:
				if args.has(k):
					cmd[k] = int(args[k]) if k in ["id", "slot"] and str(args[k]).is_valid_int() else args[k]
			var lines: int = (game.session.lines as Array).size()
			game.on_command(kind, cmd)
			for i in range(lines, (game.session.lines as Array).size()):
				if String(game.session.lines[i].get("type", "")) == "refused":
					return {"done": false, "why": String((game.session.lines[i].get("data", game.session.lines[i]) as Dictionary).get("reason", ""))}
			return {"done": true, "money": game.rules.money}
		"buy":
			if game.screen != "play":
				return {"done": false, "why": "nothing is for sale here"}
			var had: int = game.rules.money
			if bool(args.get("helper", false)):
				game.buy_auto()
			else:
				game.buy()
			return {"done": game.rules.money < had, "money": game.rules.money, "level": game.rules.level}
		"settings":
			# by name and value; the buttons step from one to the next, so they are pressed until it is there
			if args.has("sound"):
				for _i in 4:
					if game.audio.level_name() == String(args["sound"]):
						break
					game.toggle_sound()
			if args.has("calm_motion") and bool(args["calm_motion"]) != game.reduced_motion:
				game.toggle_motion()
			return {"done": true, "settings": {"sound": game.audio.level_name(), "calm_motion": game.reduced_motion}}
		"comfort":
			if String(args.get("setting", "")) == "sound":
				game.toggle_sound()
			else:
				game.toggle_motion()
			return {"done": true, "sound": game.audio.level_name(), "calm": game.reduced_motion}
		"restart":
			game.restart()
			return {"done": true, "run_ms": game.clock.now_ms}
		"prepare":
			# fixtures: the app's own test hooks (PopBridge dev_*)
			var hook := String(args.get("what", ""))
			var got: Variant = game.bridge.query("dev_%s" % hook, args.get("value", null))
			return {"done": got is Dictionary and bool((got as Dictionary).get("ok", false)), "answer": got}
	return {"error": "E_UNKNOWN_COMMAND", "message": "no command %s" % name}
