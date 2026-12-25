extends RefCounted
## GAMO Studio adapter for Momonium (Step 30, architecture/ADOPTION.md). The island is a Simulation: whole milliseconds and a queue of
## events, moved in one place (Main._process) by the frame's delta. The screen shows it and decides nothing of it.
## - The clock is the island's own: its milliseconds and the fraction it carries, in sixtieths of a second. A sale, the demo and a reset
##   start another island by reloading the scene, at its own time: the adapter goes on counting from the tick it was at.
## - The controls are laid out in deferred calls, so a tick ends after them (`tick_phase: "deferred"`).
## - The island stands while the game is in the background: a hold.
## - A mouse press within 0.6 s of wall time after a touch is dropped by the game as the browser's echo: such a press is counted and fails
##   the verdict (wall_guarded_input).

const RATE := 60.0

var game: Node = null
var bypass := {}
var canvas_open := true
var carry: RefCounted = null
var ring: RefCounted = null
var _mode := "realtime"
var _base := 0                     # ticks counted before this island's clock began, less where it began
var _last := 0                     # the clock when it was last asked
var _bus: Object = null
var _reload_pending := false
var _late_look := {}                 # what the screen has to look like once all that a restore put off has run
var _restoring: Dictionary = {}
var _stands := false               # the frame after coming back: the island does not move in it, by its own rule (PlaySession)

const LEAVE := {
	"main.gd:sim": "the island: carried by its own save_state and then every variable of every system (island)",
	"simulation.gd:data": "the tables of data/, the same in every build of a commit",
	"simulation.gd:bus": "who listens: the screen of the rebuilt scene",
	"simulation.gd:_event_handlers": "which system takes which event: made by its constructor",
	"simulation.gd:_command_handlers": "which system takes which command: made by its constructor",
	"momo_system.gd:_watch_index": "who looks after which tile: made again from the Momos when it is asked for and out of date",
	"momo_system.gd:_watch_sig": "what that index was made from",
	"job_system.gd:dispatch_usec": "microseconds of wall time spent choosing jobs, for the benchmarks",
}

## What the screen decides: carried by name. The rest of it is shown again from the island.
const KEEP := {
	"main.gd": ["persist", "load_status", "save_blocked", "in_demo", "demo_kind", "hud_actions", "_pending_banner", "_tip_check", "_autosave_left", "saves_written"],
	"selection_controller.gd": ["kind", "selected_id", "selected_cell", "momo_slack"],
	"camera_controller.gd": ["fit_zoom"],
	"land_buyer.gd": ["pending", "hover"],
	"manual_chip.gd": ["used", "limit", "full"],
	"research_view.gd": ["selected", "fresh"],
	"rp_view.gd": ["draft"],
	"input_router.gd": ["mode", "_points", "_press_pos", "_press_id", "_pinch_distance", "_pinch_mid", "last_tap_mouse", "_was_blocked"],
	"build_strip.gd": ["cell", "open", "mode"],
	"watch_editor.gd": ["momo", "active", "side", "_op", "_touched", "_changed", "_before", "_last_world", "_stroking"],
	"tutorial.gd": ["_momo_done", "_land_done", "_edited", "running", "step", "farm", "ripe_start", "_farms_at_start", "_time", "target", "target2"],
	"land_preview.gd": ["focus", "affordable", "hint", "invite", "_poll"],
}

## What of the screen may be another after a restore, and why. Everything else is compared, and a checkpoint that does not come back whole is
## refused with the names of what is missing (carry.gd look): nobody taps on a screen that only looks like the one that was saved.
const PICTURE := {
	"audio_service.gd": "sound: which one plays is wall time",
	"momo_rig.gd": "the pose of the drawing",
	"mood_bubble.gd": "when its picture was last looked at",
	"feedback_fx.gd": "numbers that float away",
	"level_up_fx.gd": "a banner's picture",
	"sea_life.gd": "fish and foam",
	"watch_overlay.gd": "the drawing of a Momo's round",
	"away_view.gd:_sparkle": "a glitter",
	"perf_overlay.gd": "a meter of the machine",
	"island_renderer.gd": "how often the ground was drawn, and how fast",
	"hand_works.gd": "how often it was drawn",
	"building_view.gd:_drawn_state": "what was drawn last",
	"building_view.gd:_look": "what was drawn last",
	"building_view.gd:_moves_type": "what was drawn last",
	"building_view.gd:_moves": "what was drawn last",
	"building_view.gd:_pennant": "what was drawn last",
	"building_view.gd:_since_draw": "what was drawn last",
	"building_view.gd:_bounce": "a drawing: it springs when work begins",
	"building_view.gd:_shake": "a drawing: it shakes its head",
	"building_view.gd:_celebrate": "a drawing: rays, for a second",
	"building_view.gd:_sparkle": "a drawing: stars, for a second",
	"building_view.gd:_impact": "a drawing: a ring, for a third of a second",
	"panel_frame.gd:avoid": "what a card kept clear of when it was last laid out: asked again when it opens, and where an open one lies is compared",
	"exp_bar.gd:value": "the bar's own way to the experience the island has",
	"building_view.gd:impacts": "how often it was drawn",
	"building_view.gd:ring_draws": "how often it was drawn",
	"momo_actor.gd:_marked": "what was drawn last",
	"momo_actor.gd:_mood_reason": "what its bubble was last drawn for",
	"momo_actor.gd:drag_world": "where one was last carried",
	"momo_actor.gd:_next_sit": "when it next sits down to look about: a pose",
	"momo_actor.gd:_sit_until": "when it gets up again: a pose",
	"donut.gd": "the hour's ring",
	"bar.gd": "how full a bar is drawn",
	"selection_marker.gd": "the glow under a chosen tile",
	"mailbox_view.gd:_shown_rows": "what the list was last made for: made again when it is shown",
	"hud_button.gd:_pulse": "a button's heartbeat",
	"research_view.gd:_room": "how tall its tree may be: told again whenever its panel is laid out",
	"research_view.gd:_narrow": "whether its tree fits: asked again whenever its panel is laid out",
	"building_detail_view.gd:_shown_refits": "what the buttons of the last building were made for",
	"building_detail_view.gd:_shown_recipes": "what the buttons of the last building were made for",
	"building_detail_view.gd:_shown_varieties": "what the buttons of the last building were made for",
	"research_view.gd:_shown": "what the tree was last drawn for",
	"research_view.gd:_shown_sig": "what the tree was last drawn for",
	"context_panel.gd:_shown_state": "what the cards of the last building were made for",
	"context_panel.gd:_shown_variety": "what the cards of the last building were made for",
	"hud.gd:_level_from": "where the last level's banner began",
	"tips.gd:_age": "of a tip that is gone; of one on the screen it is carried",
	"tips.gd:target": "of a tip that is gone; of one on the screen its place is compared",
	"tier_celebration.gd": "a banner and its paper bits, over nothing that takes a tap",
	"land_preview.gd:_t": "the pulse of the glow",
	"tips.gd:_t": "the pulse of the glow",
	"input_router.gd:_last_touch_ms": "wall time: such a press is counted (wall_guarded_input)",
	"hud.gd:_hire_check_at": "wall time: when the red dot of Hire is looked at again",
	"hud.gd:_shown": "the words written last, for what changes",
	"hud.gd:pops": "numbers that floated away, for the tests",
	"hud.gd:_news_at": "wall time: when a letter was last announced",
	"hud_button.gd:pulse_count": "how often it has pulsed",
	"hud_button.gd:badge": "a red dot, looked at again by wall time",
	"hud_button.gd:count": "the number on a button, written when the HUD looks again",
	"momo_list_view.gd:_ids": "the rows of a panel, made when it opens",
	"main.gd:saves_written": "how often this session wrote its save",
	"selection_controller.gd:last_result": "the island's answer to the last tap, for the tests",
	"watch_editor.gd:last_result": "the island's answer to the last tap, for the tests",
	"build_strip.gd:last_result": "the island's answer to the last tap, for the tests",
	"mailbox_view.gd:last_result": "the island's answer to the last tap, for the tests",
	"rp_view.gd:last_result": "the island's answer to the last tap, for the tests",
	"research_view.gd:last_result": "the island's answer to the last tap, for the tests",
	"tier_view.gd:last_result": "the island's answer to the last tap, for the tests",
	"land_buyer.gd:last_result": "the island's answer to the last tap, for the tests",
	"momo_drag.gd:last_result": "the island's answer to the last tap, for the tests",
	"main.gd:shop_last": "the shop's answer to the last tap, for the tests",
	"main.gd:last_sale": "the answer to the last sale, for the tests",
	"inventory_view.gd:_shown": "what was listed when it was last looked at: listed again when it opens",
	"momo_actor.gd:_shake": "a drawing: it shakes its head",
	"momo_actor.gd:_pop": "a drawing: it hops",
	"land_rise_effect.gd": "a drawing: bought ground rises, for nine tenths of a second",
	"island_props.gd:_dirty": "the grass is drawn again in the next frame",
	"ocean_renderer.gd:_shore_dirty": "the shore is drawn again in the next frame",
	"panel_frame.gd:right_reserved": "what a card kept clear of when it was last laid out: asked again when it opens, and where an open one lies is compared",
	"panel_frame.gd:room": "how high a card could be when it was last laid out: asked again when it opens",
	"building_detail_view.gd:last_result": "the island's answer to the last tap, for the tests",
	"reset_dialog.gd:_t": "its own seconds: what counts is how long until it takes a tap, which is carried",
	"reset_dialog.gd:_armed_at": "its own seconds: what counts is how long until it takes a tap, which is carried",
}

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "engine_fixed_step": true, "snapshot": true,
		"tick_phase": "deferred", "hold_reasons": ["background"], "projection": true, "events": true, "draw_gate": true, "presentation_binding": "tolerance",
		"presentation_reason": "the sea, the effects over working buildings and the gaps between sounds read the wall clock; everything else follows the frame delta or the island's own milliseconds"}

func attach(scene: Node, ctx: Dictionary) -> void:
	_mode = String(ctx.get("mode", _mode))
	if game == scene and attached():
		return
	var first := carry == null         # not `game == null`: that is also true of an island whose scene is gone
	if first:
		carry = ctx["carry"].new()
		ring = carry.Ring.new()
	game = scene
	_reload_pending = false
	canvas_open = true
	if game.sim == null:
		return
	_base = 0
	if not first:
		_base = _last - _island_ticks()
		if _restoring.is_empty():
			ring.add("island", _last, {"how": game.load_status})
	_listen()

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion() and game.sim != null

func clock_mode(mode: String) -> void:
	_mode = mode

func _island_ticks() -> int:
	return roundi((float(game.sim.clock.now_ms) + float(game.sim._remainder_ms)) * RATE / 1000.0)

func clock() -> int:
	if _stands and not bool(game.session._skip):
		_stands = false
		_base += 1                     # a tick in which the island stood
	_last = _base + _island_ticks()
	return _last

func hold() -> Array:
	return [] if game.session.foreground else ["background"]

## Another island is on its way (Main reloads the scene in a deferred call): no tick until it is there.
func barrier() -> String:
	if _reload_pending or Engine.has_meta("momonium_handoff") or Engine.has_meta("momonium_demo") != bool(game.in_demo):
		return "scene_change_pending"
	if not (game.last_reset as Dictionary).is_empty() and bool(game.last_reset.get("ok", false)):
		return "scene_change_pending"
	return ""

func before_inputs(_tick: int) -> void:
	clock()                        # where this island is, asked before an input may end it: the next one begins there

func before_tick() -> void:
	_late_look = {}                    # the screen goes on: what it was right after a restore is asked before any tick, or never
	_stands = bool(game.session._skip) and bool(game.session.foreground)
	if bool(bypass.get("wall_money", false)):
		# a planted fault: income by the wall clock, another amount at every speed. The matrix must catch it
		var now := Time.get_ticks_msec()
		game.sim.system(&"economy").money += now - int(bypass.get("_wall_last", now))
		bypass["_wall_last"] = now

func wall_guarded_input(e: Dictionary) -> String:
	if String(e["kind"]) == "mouse" and Time.get_ticks_msec() - int(game.router._last_touch_ms) < 600:
		return "a mouse press within 0.6 s of wall time after a touch is dropped as its echo"
	return ""

## Everything it paints is under these roots; what a tap hits is laid out in _process and deferred calls, not in _draw.
func draw_gate(_open: bool) -> void:
	canvas_open = true               # a hidden Control takes no press and lays nothing out: the canvas stays open (measured cost in ADOPTION.md)

func seed_bypass(rule: String, on: bool, _args := {}) -> void:
	bypass[rule] = on

# ---- events: what the island reports on its bus ------------------------------------------------------------------------------

func _listen() -> void:
	if _bus != game.sim.bus:
		_bus = game.sim.bus
		_bus.emitted.connect(_heard)

func _heard(type: StringName, payload: Dictionary) -> void:
	if _mode == "" or bool(game.sim.replaying):
		return
	ring.add(String(type), clock(), carry.pick({"p": _plain(payload)}, "p")["value"])

## A payload as data: vectors as pairs, names as text.
func _plain(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[str(k)] = _plain(v[k])
			return out
		TYPE_ARRAY:
			return (v as Array).map(_plain)
		TYPE_VECTOR2I, TYPE_VECTOR2:
			return [v.x, v.y]
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return v
	return str(v)

func event_window() -> Dictionary:
	return ring.window()

func events_since(seq: int) -> Array:
	return ring.since(seq)

# ---- state -------------------------------------------------------------------------------------------------------------------

func _open_frame() -> Array:
	var open := _open_frames()
	return open[0] if not open.is_empty() else ["", -1]

## Every panel that is open: two fingers can open two (one holds Research while the other opens Settings).
func _open_frames() -> Array:
	return game._frames().filter(func(f: Object) -> bool: return f.visible).map(func(f: Object) -> Array: return [String(f.name), int(f.current)])

func project(select: String) -> Dictionary:
	if select == "presentation" or select.begins_with("presentation."):
		return carry.pick({"presentation": {"nodes": game.get_tree().get_node_count(), "zoom": game.camera.zoom.x}}, select)
	if select == "game" or select.begins_with("game."):
		return carry.pick({"game": {"fingerprint": carry.fingerprint(_nodes(), _opts([game.sim])), "version": str(ProjectSettings.get_setting("application/config/version", "")), "save_path": game.save_path}}, select)
	var sim: Object = game.sim
	var eco: Object = sim.system(&"economy")
	var state: Dictionary = sim.save_state()
	var parts := {}
	for k in state.get("systems", {}):
		parts[String(k)] = carry.digest([state["systems"][k]])
	var sel: Object = game.selection
	var all := {
		"tick": clock(),
		"island": {"ms": sim.clock.now_ms, "fraction": sim._remainder_ms, "day": sim.clock.day_number(), "status": game.load_status, "demo": game.demo_kind if game.in_demo else "", "next_event_ms": sim.scheduler.peek_time() if not sim.scheduler.is_empty() else -1, "waiting": sim.scheduler._heap.size()},
		"economy": {"money": eco.money, "today": _plain(eco.today)},
		"population": {"buildings": (sim.system(&"buildings").buildings as Dictionary).size(), "momos": (sim.system(&"momo").momos as Dictionary).size()},
		"systems": parts,
		"settings": _preferences(),
		"queue": carry.digest([sim.scheduler._heap, sim.scheduler._next_seq]),
		"hands": {"selected": sel.kind, "id": sel.selected_id, "cell": _plain(sel.selected_cell), "building": game.build_strip.open, "scheduling": game.watch_editor.active, "fingers": (game.router._points as Dictionary).size(), "mode": int(game.router.mode)},
		"view": {"panel": _open_frame(), "panels_under_it": _open_frames().slice(1), "hire": game.hire_menu.visible, "erase_asked": game.reset_dialog.visible, "camera": [game.camera.position.x, game.camera.position.y, game.camera.zoom.x], "tutorial": game.tutorial.step if game.tutorial.running else "", "autosave_left": game._autosave_left},
	}
	return all if select == "" or select == "all" else carry.pick(all, select)

func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()

## Where a tap lands: every button that can be pressed now, the buildings, the Momos and the tiles of the island.
func _buttons() -> Dictionary:
	var out := {}
	var stack: Array = [game.get_node("UI")] + (game.reset_dialog.get_children() if game.reset_dialog.visible else [])      # its two questions lie over everything, in a layer of their own
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and not (n as Control).visible:
			continue
		if n is BaseButton and not (n as BaseButton).disabled:
			var id := "button:%s" % _name_of(n)
			var k := 2
			while out.has(id):
				id = "button:%s-%d" % [_name_of(n), k]
				k += 1
			out[id] = (n as Control).get_global_rect()
		var below: Array = n.get_children()
		below.reverse()
		stack.append_array(below)          # in the order of the tree, so that a second one of a name is always the second
	return out

## The panel a button is in, what holds it there and its own name; one the game gave no name is named by its kind and its place.
func _name_of(n: Node) -> String:
	var parts: Array = [String(n.name) if not String(n.name).begins_with("@") else "%s%d" % [n.get_class(), n.get_index()]]
	var root: Node = game.get_node("UI/Root")
	var named: Array = []
	n = n.get_parent()
	while n != null and n != root and n != game:
		if not String(n.name).begins_with("@"):
			named.push_front(String(n.name))
		n = n.get_parent()
	if named.size() > 2:
		named = [named[1], named[-1]]           # the layer it is in says nothing, and what lies between is layout
	return ".".join(named + parts).left(60)

func _on_screen(world: Vector2) -> Vector2:
	return game.get_viewport().get_canvas_transform() * world

func entities(kind: String, offset: int, limit: int) -> Dictionary:
	var ids: Array = []
	for k in (["button", "building", "momo", "tile"] if kind == "" else [kind]):
		var some: Variant = _ids(k)
		if some == null:
			return {"error": "no kind %s" % k}
		ids.append_array(some)
	ids.sort()
	return {"items": ids.slice(offset, offset + limit).map(entity), "total": ids.size()}

func _ids(kind: String) -> Variant:
	match kind:
		"button":
			return _buttons().keys()
		"building":
			return (game.sim.system(&"buildings").buildings as Dictionary).keys().map(func(k: int) -> String: return "building:%d" % k)
		"momo":
			return (game.sim.system(&"momo").momos as Dictionary).keys().map(func(k: int) -> String: return "momo:%d" % k)
		"tile":
			return (game.sim.system(&"world").land as Dictionary).keys().map(func(c: Vector2i) -> String: return "tile:%d,%d" % [c.x, c.y])
	return null

func entity(id: String) -> Dictionary:
	var kind := id.get_slice(":", 0)
	var rest := id.substr(kind.length() + 1)
	match kind:
		"button":
			var b := _buttons()
			if not b.has(id):
				return {}
			var r: Rect2 = b[id]
			return {"id": id, "kind": kind, "x": r.get_center().x, "y": r.get_center().y, "w": r.size.x, "h": r.size.y}
		"tile":
			var c := Vector2i(int(rest.get_slice(",", 0)), int(rest.get_slice(",", 1)))
			if not (game.sim.system(&"world").land as Dictionary).has(c):
				return {}
			var at := _on_screen(game.projection.to_screen(Vector2(c) + Vector2(0.5, 0.5), 0.0))
			return {"id": id, "kind": kind, "x": at.x, "y": at.y}
		"building":
			var all: Dictionary = game.sim.system(&"buildings").buildings
			if not rest.is_valid_int() or not all.has(int(rest)):
				return {}
			var v: Node2D = game.building_views.view(int(rest))
			var at := _on_screen(v.hit_rect().get_center()) if v != null else Vector2.ZERO
			return {"id": id, "kind": kind, "x": at.x, "y": at.y, "row": _plain(all[int(rest)])}
		"momo":
			var all: Dictionary = game.sim.system(&"momo").momos
			if not rest.is_valid_int() or not all.has(int(rest)):
				return {}
			var a: Node2D = game.momo_views.actor(int(rest))
			var at := _on_screen(a.hit_rect().get_center()) if a != null else Vector2.ZERO
			return {"id": id, "kind": kind, "x": at.x, "y": at.y, "row": _plain(all[int(rest)])}
	return {}

# ---- checkpoints ---------------------------------------------------------------------------------------------------------------
## The island by its own save_state, which a new Main is given through the door a sale uses, and then every variable of every system of
## it to the bit (what save_state leaves out: the fraction of a millisecond, the last minute's income). Of the screen, what decides a tap.

func _nodes() -> Array:
	return [game, game.selection, game.router, game.build_strip, game.watch_editor, game.tutorial, game.cameras, game.panel.manual_chip, game.land_preview, game.rp_view] + Array(game.research_views)

func _opts(objects: Array = []) -> Dictionary:
	return {"leave": LEAVE, "keep": KEEP, "only": true, "objects": objects, "make": {"res://src/sim/day_cycle.gd": _day_cycle}}

## The day of the island as its systems ask for it: made the first time one is needed, out of the tables alone.
func _day_cycle() -> Object:
	return load("res://src/sim/day_cycle.gd").new(game.sim.data)

## The screen as a hand finds it: every control and every script of it, and where the buildings and the Momos take a tap.
func _look() -> Dictionary:
	var out: Dictionary = carry.look(game, PICTURE)
	for id in game.building_views.views:
		out["tap"]["building %d" % id] = str(game.building_views.view(id).hit_rect())
	for id in (game.sim.system(&"momo").momos as Dictionary):
		if game.momo_views.actor(id) != null:
			out["tap"]["momo %d" % id] = str(game.momo_views.actor(id).hit_rect())
	return out

func snapshot(o := {}) -> Dictionary:
	var late := _late_look
	_late_look = {}
	if bool(o.get("for_rollback", false)) and not late.is_empty():      # the look after a restore, when everything put off has run
		var apart: Array = carry.apart(late, _look())
		if not apart.is_empty():
			return {"error": "once laid out, the screen is not the one that was saved (%d things): %s" % [apart.size(), "; ".join(apart.slice(0, 40))]}
	if int(game.router.mode) == 3 or game.watch_editor._stroking:
		return {"error": "something is being dragged: the drag is a call the game holds"}
	if game.session._skip:
		return {"error": "the game has just come back to the screen: its island stands in the next frame"}
	if game.hud._feedback_queued:
		return {"error": "the HUD is gathering what to tell, for a twelfth of a second: a timer that shows it cannot be carried"}
	if game.hud.money_pill.scale != Vector2.ONE or game.hud.exp_pill.scale != Vector2.ONE:
		return {"error": "the money or the experience on the screen is swelling, for a third of a second: a tween, which cannot be carried"}
	if game.ui_busy() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return {"error": "a finger is down while a panel is open: that it began on the panel's shade is kept where nothing can read it"}
	var out: Dictionary = carry.pack(_nodes(), _opts([game.sim, game.land_buyer]))
	if out.has("error"):
		return out
	out["tick"] = clock()
	out["base"] = _base
	out["island"] = carry._bytes((game.sim.save_state()))
	out["screen"] = _screen()
	out["picture"] = {"look": _look(), "places": carry.places(game)}     # compared here, by apart(), with the names of what differs; as the picture it is in no comparison of states
	return out

## What of the screen is put back by the calls that show it, or set where they begin anew.
func _screen() -> Dictionary:
	return {"demo": game.demo_kind if game.in_demo else "", "standing": _standing(), "card_of": game.panel.building_id, "marked": game.building_views.views.keys().filter(func(id: int) -> bool: return game.building_views.views[id].selected), "rp_listed": game.rp_view._ids_shown != "", "frames": _open_frames(), "hire": game.hire_menu.visible, "camera": carry._bytes(([game.camera.position, game.camera.zoom])), "settings": carry._bytes((game.settings.values)),
		"scroll": _scrolls(), "tabs": game._frames().map(func(f: Object) -> int: return f.current), "next_look": carry._bytes((game._frames().map(func(f: Object) -> float: return f._refresh_left))), "letter": game.mailbox_view.open_id, "details": game.detail_view.building_id, "trash_asked": game.panel.confirm_button.visible, "tile_said": [game.panel._tile_pill.visible, game.panel._tile_label.text], "sale_asked": game.sale_view.confirming,
		"erase": [game.reset_dialog.stage, carry._bytes(game.reset_dialog._armed_at - game.reset_dialog._t)] if game.reset_dialog.visible else [],
		"tip": [game.tips.tip, game.tips.text.text, carry._bytes(game.tips._age)] if game.tips.tip != "" else [], "advanced": game.settings_view.advanced_box.visible}

## Who stands on the island, in the order of the tree and of the views' own lists: a building that is refitted is drawn by a new view, the last of all, and
## where two lie at one depth the first of the list takes the tap.
func _standing() -> Dictionary:
	var who := {}
	for id in game.building_views.views:
		who[game.building_views.views[id]] = "b%d" % id
	for id in game.momo_views.actors:
		who[game.momo_views.actors[id]] = "m%d" % id
	return {"tree": game.building_views.layer.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion()).map(func(c: Node) -> String: return who.get(c, "")),
		"buildings": game.building_views.views.keys(), "momos": game.momo_views.actors.keys()}

## Every control where it lay, again and again behind the calls that containers and the HUD have put off, until nothing moves.
func _put_places(places: Dictionary, rounds: int) -> void:
	if attached() and carry.put(game, places) > 0 and rounds > 0:
		_put_places.call_deferred(places, rounds - 1)

func _stand_again(standing: Dictionary) -> void:
	for row in [[game.building_views.views, standing["buildings"]], [game.momo_views.actors, standing["momos"]]]:
		var all: Dictionary = row[0]
		var had := all.duplicate()
		all.clear()
		for id in (row[1] as Array) + had.keys():
			if had.has(int(id)) and not all.has(int(id)):
				all[int(id)] = had[int(id)]
	var layer: Node = game.building_views.layer
	var others := layer.get_children().filter(func(c: Node) -> bool: return not c in game.building_views.views.values() and not c in game.momo_views.actors.values())
	var i := 0
	for who in standing["tree"]:
		var c: Node = null
		if String(who) == "":
			c = others.pop_front()
		else:
			c = (game.building_views.views if String(who)[0] == "b" else game.momo_views.actors).get(int(String(who).substr(1)))
		if c != null:
			layer.move_child(c, i)
			i += 1

func restore(data: Dictionary, opts := {}) -> Dictionary:
	for k in ["tree", "tick", "base", "island", "screen", "picture"]:
		if not data.has(k):
			return {"error": "the checkpoint has no %s" % k}
	if not bool(opts.get("rebuilt", false)):
		_restoring = data
		if String(data["screen"]["demo"]) != "":
			Engine.set_meta("momonium_demo", String(data["screen"]["demo"]))
		elif Engine.has_meta("momonium_demo"):
			Engine.remove_meta("momonium_demo")
		var state: Dictionary = carry._value((String(data["island"])))
		Engine.set_meta("momonium_handoff", (game.sim.get_script() as Script).from_save(state, game.sim.data))
		_reload_pending = true
		return {"reload": String(game.scene_file_path)}
	_restoring = {}
	var screen: Dictionary = data["screen"]
	game._close_frames()
	game.settings.values = carry._value((String(screen["settings"])))
	var spoken := String(game.settings.get_value("language"))
	game.settings.set_value("language", spoken)      # and into its file (the session's own): the next scene of this run reads it there
	var locales: Script = load("res://src/ui/locale_service.gd")
	locales.apply(spoken if spoken != "" else locales.detect())
	game.apply_options()                   # what Settings changed has to be so on this screen too: its size, the camera's buttons
	game.audio.apply_settings()
	game.hud._layout()
	game._layout()
	var why: String = carry.unpack(_nodes(), data, _opts([game.sim, game.land_buyer]))
	if why != "":
		return {"error": why}
	var tells: bool = game.tips.allowed
	game.tips.allowed = false              # showing a thing again is no reason for the game to explain it
	_show_again(screen)
	for id in game.building_views.views:   # what is left of an earlier moment: marked, or read about, and no longer
		game.building_views.views[id].selected = int(id) in (screen["marked"] as Array).map(func(m: Variant) -> int: return int(m))
	game.detail_view.building_id = int(screen["details"])
	game.panel.building_id = int(screen["card_of"])
	if not bool(opts.get("other_window", false)):
		_put_places(data["picture"]["places"], 0)
		if bool(bypass.get("restore_shifts", false)) or bool(bypass.get("restores_shift", false)):      # test controls, once or always: something moves behind a restore, as a call put off could
			bypass.erase("restore_shifts")
			(func() -> void: game.hud.money_pill.position.x -= 40.0).call_deferred()
		else:
			_put_places.call_deferred(data["picture"]["places"], 12)
		_late_look = data["picture"]["look"]
	_base = int(data["base"])
	var apart: Array = []
	var shown := _screen()
	if not bool(opts.get("other_window", false)):      # in a window of another size everything lies elsewhere: the restore says so (`window_changed`)
		game.tips.allowed = tells
		apart = carry.apart(data["picture"]["look"], _look())
		game.tips.allowed = false
	(func() -> void: game.tips.allowed = tells).call_deferred()      # behind the tips it has put off
	for k in shown if apart.is_empty() and not bool(opts.get("other_window", false)) else {}:
		if JSON.stringify(JSON.parse_string(JSON.stringify(shown[k]))) != JSON.stringify(JSON.parse_string(JSON.stringify(screen.get(k)))):
			apart.append("%s is %s, was %s" % [k, shown[k], screen.get(k)])
	if not apart.is_empty():
		return {"error": "the screen is not the one that was saved (%d things): %s" % [apart.size(), "; ".join(apart.slice(0, 40))]}
	if clock() != int(data["tick"]):
		return {"error": "restored at tick %d, not the checkpoint's %d" % [clock(), int(data["tick"])]}
	return {"ok": true, "picture": false}

## What was open is opened again by the calls that open it, and then what each of them began anew is set to where it was.
func _show_again(screen: Dictionary) -> void:
	var cam: Array = carry._value((String(screen["camera"])))
	game.camera.position = cam[0]
	game.camera.zoom = cam[1]
	game.camera.force_update_scroll()
	_stand_again(screen["standing"])
	for v in [game.building_views, game.momo_views]:
		v._process(0.0)                  # each view as the island has it now: what a finger hits is the size of its drawing
	for id in game.building_views.views:
		var b: Node = game.building_views.views[id]
		if b.is_processing():
			b._process(0.0)              # one that is being built grows with the work
	var sel: Object = game.selection
	var kind := String(sel.kind)
	var id := int(sel.selected_id)
	var strip: Object = game.build_strip
	var building := [strip.open, strip.mode, strip.cell]
	var editing := {}
	for n in KEEP["watch_editor.gd"]:
		editing[n] = game.watch_editor.get(n)
	sel.kind = ""
	match kind:
		"momo":
			sel.select_momo(id)
		"building":
			sel.select_building(id)
			if int(screen["card_of"]) == 0:
				game.panel.hide_panel()         # chosen still, and gone: its card is
		"tile":
			sel.select_tile(sel.selected_cell, "tile.grass")
	sel.kind = kind
	sel.selected_id = id
	for n in editing:
		game.watch_editor.set(n, editing[n])
	if building[0]:
		strip.show_for(building[2])
		if building[1] != "core":
			strip.show_specials()
	if int(screen["details"]) != 0:
		game.detail_view.show_building(int(screen["details"]))
	game._update_research_tabs()
	for i in game._frames().size():
		var f: Object = game._frames()[i]
		var had: Array = (screen["frames"] as Array).filter(func(o: Array) -> bool: return String(o[0]) == String(f.name))
		if not had.is_empty():
			f.open(int(had[0][1]))
		elif int(screen["tabs"][i]) >= 0:
			f.show_tab(int(screen["tabs"][i]))     # closed, and on the tab it was closed on
	game.hire_menu.visible = false
	if bool(screen["hire"]):
		game.hire_menu.open()
	game._place_hire_menu()
	if int(screen["letter"]) != 0:
		game.mailbox_view.open_id = int(screen["letter"])
		game.mailbox_view.refresh()
	game.settings_view.advanced_box.visible = bool(screen["advanced"])
	game.panel.confirm_button.visible = bool(screen["trash_asked"])
	game.panel._tile_pill.visible = bool(screen["tile_said"][0])
	game.panel._tile_label.text = String(screen["tile_said"][1])
	if bool(screen["sale_asked"]):
		game.sale_view.confirming = true
		game.sale_view.refresh()
	if not (screen["erase"] as Array).is_empty():
		var d: Object = game.reset_dialog
		d.open()
		d._to_stage(int(screen["erase"][0]))
		d._armed_at = d._t + float(carry._value(String(screen["erase"][1])))
		d.confirm_button.disabled = d._t < d._armed_at
	var buyer: Object = game.land_buyer
	var said: String = game.land_preview.hint      # in the language it was said in
	if buyer.pending != game.land_preview.NONE:
		buyer._show(buyer.pending, buyer.tr_hint("land.tap_again"))
	elif buyer.hover != game.land_preview.NONE:
		buyer._show(buyer.hover, "")
	game.land_preview.hint = said
	game.hud.refresh(true)
	if bool(screen["rp_listed"]):
		game.rp_view.refresh()            # the points as they were being placed
	if game.tutorial.running:
		var at := [game.tutorial.target, game.tutorial.target2]      # where its frame pointed: a Momo may have walked on since
		game.tutorial.visible = true
		game.tutorial._update()
		game.tutorial.target = at[0]
		game.tutorial.target2 = at[1]
		game.tutorial._place_bubble()
	if not (screen["tip"] as Array).is_empty():
		var t: Object = game.tips
		t.tip = String(screen["tip"][0])
		t.text.text = String(screen["tip"][1])
		t.ok_button.text = t.tr("tutorial.ok")
		t._age = carry._value(String(screen["tip"][2]))
		t._follow = _tip_place.bind(t.tip)
		t.visible = true
		t._place()
	for i in 6:                          # a card is as high as its text, whose height is known when its width is: a few rounds, as frames would
		var was: String = carry.digest([carry.look(game, PICTURE)["tap"]])
		carry.lay_out(game)
		game._place_frames()
		game._place_hire_menu()
		if was == carry.digest([carry.look(game, PICTURE)["tap"]]):
			break
	_scroll_to(screen["scroll"])
	carry.lay_out(game)
	if game.tips.tip != "":
		game.tips._place()                # it points at something that has only now its place
		carry.lay_out(game.tips)
	var left: Array = carry._value((String(screen["next_look"])))
	for i in left.size():
		game._frames()[i]._refresh_left = left[i]

## Where each open panel is scrolled to: its body and its tabs.
func _scrolls() -> Array:
	return game._frames().filter(func(f: Object) -> bool: return f.visible).map(func(f: Object) -> Array: return [f.scroll.scroll_vertical, f.scroll.scroll_horizontal, f.tab_scroll.scroll_horizontal if f.tab_scroll.is_visible_in_tree() else 0])     # a panel of one page hides its tabs

func _scroll_to(at: Array) -> void:
	var open: Array = game._frames().filter(func(f: Object) -> bool: return f.visible)
	for i in mini(open.size(), at.size()):
		open[i].scroll.scroll_vertical = int(at[i][0])
		open[i].scroll.scroll_horizontal = int(at[i][1])
		open[i].tab_scroll.scroll_horizontal = int(at[i][2])

## What a tip points at, by its name: the game gives it a function written in place (Main._connect_tips, _check_land_tip).
func _tip_place(tip: String) -> Rect2:
	match tip:
		"watch":
			return game.watch_editor.schedule.get_global_rect() if game.watch_editor.visible else Rect2()
		"special":
			return game.build_strip.back_button.get_global_rect() if game.build_strip.back_button != null and game.build_strip.open else Rect2()
		"tier":
			return game.status_panel.tier_view.get_global_rect() if game.status_panel.tier_view.is_visible_in_tree() else Rect2()
		"rp":
			return game.rp_view.head.get_global_rect() if game.rp_view.is_visible_in_tree() else Rect2()
		"special_built":
			var newest := 0
			for id in game.building_views.views:
				if game.sim.system(&"buildings").is_special(String(game.sim.system(&"buildings").get_building(id).get("type", ""))):
					newest = maxi(newest, int(id))
			return game.tutorial._building_rect(newest)
		"land":
			return game.tutorial._cell_rect(game.land_preview.invitation())
	return Rect2()

# ---- commands ------------------------------------------------------------------------------------------------------------------

## The settings panel by name: its own controls are moved, so whatever a player's finger on them does happens here too.
func _settings(args: Dictionary) -> Dictionary:
	var v: Object = game.settings_view
	v.refresh()
	if args.has("language"):
		(v.lang_buttons[String(args["language"])] as Button).pressed.emit()
	for k: String in v.sliders:
		if args.has(k):
			(v.sliders[k] as HSlider).value = float(args[k])
	if args.has("ui_scale"):
		(v.scale_slider as HSlider).value = float(args["ui_scale"])
	var flags := {"muted": v.mute_toggle, "mute_unfocused": v.background_toggle, "low_power": v.low_power_toggle, "camera_buttons": v.camera_toggle,
		"tips": v.tips_toggle, "effects": v.effects_toggle, "reduce_motion": v.motion_toggle, "perf_overlay": v.perf_toggle}
	for k: String in flags:
		if args.has(k):
			(flags[k] as CheckButton).button_pressed = bool(args[k])
	if args.has("press"):
		({"replay_tutorial": v.tutorial_button, "replay_tips": v.tips_button, "save_now": v.save_button, "reset": v.reset_button}[String(args["press"])] as Button).pressed.emit()
	v.refresh()
	return {"done": true, "settings": _preferences()}


## What the panel shows, without what the game notes for itself beside it (the tips already seen, the tutorial done).
func _preferences() -> Dictionary:
	var out := {"language": TranslationServer.get_locale()}
	for k: String in game.settings.values:
		if not k in ["language", "tips_seen", "tutorial_done"]:
			out[k] = game.settings.values[k]
	return out


func command(name: String, args: Dictionary) -> Dictionary:
	match name:
		"do":
			var cmd: Dictionary = (args.get("command", {}) as Dictionary).duplicate(true)
			if not bool(game.sim.handles_command(String(cmd.get("type", "")))):
				return {"error": "E_SCHEMA", "message": "the island has no command %s" % cmd.get("type", "")}
			for k in cmd:
				if cmd[k] is Array and (cmd[k] as Array).size() == 2 and k in ["cell", "at", "anchor", "to"]:
					cmd[k] = Vector2i(int(cmd[k][0]), int(cmd[k][1]))
				elif cmd[k] is float and cmd[k] == floorf(cmd[k]):
					cmd[k] = int(cmd[k])
			var r: Dictionary = game.sim.execute(cmd)
			return {"done": bool(r.get("ok", false)), "answer": _plain(r)}
		"press":
			var which := StringName(String(args.get("button", "")))
			var b: Button = game.hud.power_pill if which == &"power" else game.hud.buttons.get(which)
			if b == null or not b.is_visible_in_tree() or b.disabled:
				return {"done": false, "why": "no button %s to press on this screen" % which}
			game._on_hud_action(which)
			return {"done": true, "panel": _open_frame()[0]}
		"settings":
			return _settings(args)
		"close":
			if _open_frame()[0] == "":
				return {"done": false, "why": "no panel is open"}
			game._close_frames()
			return {"done": _open_frame()[0] == ""}
		"select":
			var kind := String(args.get("kind", ""))
			var id := int(args.get("id", 0))
			if kind == "none":
				game.selection.deselect()
				return {"done": game.selection.kind == ""}
			var v: Node2D = game.momo_views.actor(id) if kind == "momo" else game.building_views.view(id)
			if v == null:
				return {"done": false, "why": "no %s %d on the island" % [kind, id]}
			if game.ui_busy():
				return {"done": false, "why": "a panel is open over the island"}
			game.router.last_tap_mouse = false
			game.selection.on_tap(Vector2.ZERO, v.hit_rect().get_center())      # what a finger there does: it may meet a Momo that stands in front, and a building begins its work
			return {"done": game.selection.kind == kind and game.selection.selected_id == id, "selected": game.selection.kind, "id": game.selection.selected_id}
		"sell_island":
			var r: Dictionary = game.last_sale
			game.sell_settlement()
			return {"done": Engine.has_meta("momonium_handoff"), "answer": _plain({"ok": game.last_sale.get("ok", false), "reason": game.last_sale.get("reason", "")}) if game.last_sale != r else {}}
		"demo":
			if bool(args.get("on", true)):
				game.enter_demo(String(args.get("kind", "full")))
			else:
				game.leave_demo()
			return {"done": true, "clock_rebase": "another island", "reloading": true}
		"background":
			if bool(args.get("on", true)):
				game.go_background()
			else:
				game.come_back()
			return {"done": game.session.foreground != bool(args.get("on", true)), "foreground": game.session.foreground}
		"prepare":
			var q: Dictionary = game.bridge._queries
			var hook := "dev_%s" % String(args.get("what", ""))
			if not q.has(hook):
				return {"error": "E_SCHEMA", "message": "the game has no test hook %s" % hook}
			return {"done": true, "answer": _plain((q[hook] as Callable).call(args.get("value", null)))}
	return {"error": "E_UNKNOWN_COMMAND", "message": "no command %s" % name}
