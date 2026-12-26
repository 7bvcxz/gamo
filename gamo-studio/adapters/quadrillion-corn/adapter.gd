extends RefCounted
## GAMO Studio adapter for Quadrillion Corn (Steps 27–28, architecture/PILOT_CORN.md). A thin, read-mostly view of the game:
## the authoritative Sim stays the game's. The adapter reads its state, its events and its entities. Its commands are the
## game's own UI handlers (what a tap on a card calls), plus two fixtures that act only on the session's private save file
## (load a save, reset): an isolated copy, never the player's.
## The clock (Step 28): the game's own pacer (Main._realtime_ticks: wall time, 30 ticks a second, at most 8 a frame) runs in
## realtime. Under Studio's engine-fixed-step and step clocks the adapter turns on the game's clock seam (Main.studio_seam):
## Main._physics_process then runs exactly one tick per engine physics step, and Studio's runner launches --fixed-fps 30 at
## 30 physics steps a second and runs the tree only in the frames it schedules. The runner says the mode at attach (ctx.mode)
## and on every change (clock_mode). The same seam hands the adapter every simulation event as Main dispatches it (no
## 64-entry log to turn over); a game without the seam falls back to its telemetry log, with turnovers reported.

var game: Node = null                 # Main
var events: Array = []                # {seq, t, tick, ...}: the newest 512 the telemetry tap saw
var event_count: int = 0
var _tap: Node = null
var _last: Variant = null             # the last telemetry entry taken, held by reference: the game's log is never written
var _log_ref: Variant = null          # the game's log array itself: a different one is a reloaded scene, not a loss
var upstream_gaps: Array = []         # seqs after which the game's 64-entry log turned over between two reads
var _defs: Dictionary = {}            # the game's Defs.gd constants (loaded at attach: the adapter lives outside the project)
var _loc: Script = null               # the game's Loc.gd (static methods, called by name)
var _settings: Script = null         # Corn 0.1.14: the screen shake lives in the settings file, as a static variable
var _mode: String = "realtime"        # Studio's clock mode, from the runner (attach ctx.mode, clock_mode)
var _seam: bool = false               # the game has the clock seam (Main.studio_seam): events come through its sink
var _telemetry_only: bool = false     # ctx.event_tap == "telemetry": the fallback tap even where the seam exists (self-test)
var footsteps: int = 0                # "step" events (a footstep's sound cue while walking): counted, not kept in the ring
var _reload_pending: bool = false     # load_save asked the engine to reload the scene: a barrier until the new scene attaches
var bypass: Dictionary = {}           # seeded faults (control.seed, fixture sessions only): wall_pacer (Step 28 part 2), reset_ticks (part 3)
const RING := 512
## The detail an event carries (the same fields the game's own telemetry records, Main._dispatch).
const DETAIL_KEYS := ["hp", "max", "id", "banked", "n", "cents", "unit", "cost", "level", "dmg", "area", "from", "to", "crit", "spill", "k", "on", "kind", "refunded", "tool", "pattern", "radius", "slot"]

## The frame tap: a node added to the scene that pulls the telemetry each frame (it reads, never writes the game).
class Tap extends Node:
	var adapter = null
	func _process(_d: float) -> void:
		if adapter != null:
			adapter.pull()

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"] if _seam else ["realtime"], "exact_step": false, "engine_fixed_step": _seam, "snapshot": _seam,
		"hold_reasons": ["modal", "portrait"], "projection": true, "events": true, "event_tap": "telemetry" if (_telemetry_only or not _seam) else "seam",
		# the manifest's presentation_binding (part-1 review F7): the world layer follows the tick, the HUD's flashes, notices,
		# the key's bob and audio playback stay on the wall clock, so a frame is presentation within a tolerance, not exactly
		"presentation_binding": "tolerance", "presentation_reason": "the HUD's wall-time consumers (450 ms card flashes, the key's bob, redraw buckets, notices) and audio playback"}

func attach(scene: Node, ctx: Dictionary) -> void:
	_mode = String(ctx.get("mode", _mode))
	# once per scene: the runner attaches provisionally at the scene's ready and again at its first frame (review L: two
	# taps ran); a reloaded scene (load_save) is a new Main with a new log, and the old tap was freed with the old scene
	if game == scene and attached() and (_seam or (_tap != null and is_instance_valid(_tap) and _tap.get_parent() == scene)):
		_apply_mode()
		_watch_canvas()
		return
	game = scene
	_last = null
	_log_ref = null
	_reload_pending = false
	_defs = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()
	_loc = load("res://scripts/Loc.gd") as Script
	_settings = load("res://scripts/Settings.gd") as Script
	_telemetry_only = String(ctx.get("event_tap", "")) == "telemetry"
	_seam = scene.has_method("studio_seam")
	_apply_mode()
	_watch_canvas()
	if _seam and not _telemetry_only:
		return
	# the fallback: the game's own telemetry tap. Debug.note records every simulation event Main dispatches; the adapter
	# turns it on (a log, no rule changes) and copies new entries each frame into a ring with sequence numbers. Its log keeps
	# 64 entries, so a burst between two reads can turn it over: each turnover is reported (upstream_gaps), never silent.
	game.dbg.telemetry = true
	_tap = Tap.new()
	_tap.name = "StudioEventTap"
	_tap.process_priority = 1000           # after Main: its _process dispatched this frame's events
	_tap.adapter = self
	game.add_child(_tap)

## The runner's clock mode changed (realtime, engine-fixed-step, step): the game's clock follows it.
func clock_mode(mode: String) -> void:
	_mode = mode
	if attached():
		_apply_mode()

## Studio's clock (engine-fixed-step, step) takes the game's ticks through its seam; realtime gives them back to its pacer.
## The event sink is set in every mode (it observes; it decides nothing).
func _apply_mode() -> void:
	if _seam:
		# the wall_pacer fault (a test control) leaves the game's own wall-clock pacer ticking under Studio's clock: the
		# time-equivalence matrix must catch it as a clock that depends on the speed (timescale/corn-matrix.json)
		game.studio_seam(_mode != "realtime" and not bool(bypass.get("wall_pacer", false)), Callable() if _telemetry_only else _on_event)

## The test controls in force (control.seed): a recording or a checkpoint taken over one is marked (Step 13 delta R2).
func active_controls() -> Array:
	var out: Array = []
	for k in bypass.keys():
		if bool(bypass[k]):
			out.append(String(k))
	out.sort()
	return out

## Seeded faults (fixture sessions only). wall_pacer: the clock seam stays off under Studio's clock, so the game's own pacer
## ticks on the wall clock (30 a wall second, at most 8 a frame) — what Corn did before the seam (Step 28 part 1).
## reset_ticks (Step 28 part 3, the part-2 review's M-C): the reset fixture also runs `value` (default 3) simulation steps
## after the reset, so the game is not at the clock the fixture states (0): the runner must count it (P9).
func seed_bypass(rule: String, on: bool, args := {}) -> void:
	if not rule in ["wall_pacer", "reset_ticks"]:
		push_error("no Corn control %s" % rule)
		return
	bypass[rule] = (int(args.get("value", 3)) if rule == "reset_ticks" else true) if on else false
	if attached():
		_apply_mode()

## The game's event sink (Main._dispatch offers each simulation event once, as it dispatches it): copied into the ring
## with a sequence number. The event is the game's: read, never written.
func _on_event(ev: Dictionary) -> void:
	var k := String(ev.get("t", ""))
	if k == "step":
		footsteps += 1
		return
	var data := {}
	if ev.has("pos"):
		var p: Vector2 = ev["pos"]
		data["pos"] = [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]
	for key in DETAIL_KEYS:
		if ev.has(key):
			var v: Variant = ev[key]
			data[key] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	if ev.has("uid"):
		data["uid"] = str(ev["uid"])
	event_count += 1
	events.append({"seq": event_count, "kind": k, "tick": int(ev.get("tick", -1)), "data": data})
	while events.size() > RING:
		events.remove_at(0)

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()

func clock() -> int:
	return int(game.sim.tick)

## What holds the game's clock (Main._process banks no time): an open modal panel, or a portrait window.
func hold() -> Array:
	var out := []
	if game.hud.modal_open() and bool(_defs.get("UPGRADE_PANEL_PAUSES", true)):
		out.append("modal")
	if game.portrait:
		out.append("portrait")
	return out

## A load_save fixture asked the engine to reload the scene (a deferred call): no tick until the new scene is attached.
func barrier() -> String:
	return "scene_change_pending" if _reload_pending else ""

func before_tick() -> void:
	pass

## Copy new telemetry entries into the ring (called by the tap each frame, and before each read).
func pull() -> void:
	if game == null or (_seam and not _telemetry_only):
		return                               # the seam's sink records each event as the game dispatches it
	# each telemetry entry is taken once, found again by reference (is_same): the game's log is read, never written
	var log: Array = game.dbg.ev_log
	if not is_same(log, _log_ref):
		_log_ref = log                       # a new log (a reloaded scene): nothing was lost, start from its first entry
		_last = null
	var start := 0
	if _last != null:
		start = -1
		for i in range(log.size() - 1, -1, -1):
			if is_same(log[i], _last):
				start = i + 1
				break
		if start < 0:
			# the last entry taken rotated out: at least 64 entries arrived since the last read (8 ticks in one frame
			# with robots can do it), so some may never have reached the tap. Never silent: events.since reports it
			# (upstream_gaps). The game's clock seam is that hook (its sink sees every event); this is the fallback
			upstream_gaps.append(event_count)
			if upstream_gaps.size() > RING:
				upstream_gaps.remove_at(0)
			start = 0
	for i in range(start, log.size()):
		var e: Dictionary = log[i]
		var k := String(e.get("k", ""))
		if not k.begins_with("event:"):
			continue
		event_count += 1
		var ev := {"seq": event_count, "kind": k.substr(6), "tick": int(e.get("tick", -1))}
		var data := {}
		for key in e.keys():
			if not String(key) in ["k", "ms", "tick"]:
				data[key] = e[key]
		ev["data"] = data
		events.append(ev)
	if log.size() > 0:
		_last = log[log.size() - 1]
	while events.size() > RING:
		events.remove_at(0)

func _area_summary(sim) -> Dictionary:
	return {"name": sim.area, "gates_open": sim.gates_open.keys(), "completed": sim.completed.keys(), "cleared": sim.cleared.keys()}

func project(select: String) -> Dictionary:
	pull()
	var sim = game.sim
	var bots := []
	for b in sim.robots.bots:
		bots.append({"id": int(b["id"]), "role": String(b["role"]), "area": String(b["area"])})
	var all := {
		"tick": int(sim.tick), "area": _area_summary(sim),
		"player": {"x": snappedf(sim.pos.x, 0.0001), "y": snappedf(sim.pos.y, 0.0001), "facing_right": sim.facing_right},
		"economy": {"money_cents": str(sim.money), "carried": int(sim.carried), "capacity": int(sim.capacity), "sold": str(sim.sold),
			"sale_count": int(sim.sale_count), "levels": sim.levels.duplicate(), "owned_tools": sim.owned.keys(), "equipped": sim.equipped.duplicate()},
		"golden": {"held": int(sim.golden), "earned": int(sim.golden_earned), "sources": sim.golden_sources.size()},
		"talents": sim.talents.keys(),
		"keys": {"tutorial_key_awarded": sim.key_awarded, "has_key": sim.has_key, "keys": int(sim.keys)},
		"processor": {"held_pop": int(sim.held_pop), "held_sea": int(sim.held_sea), "made_pop": int(sim.made_pop), "made_sea": int(sim.made_sea)},
		"robots": {"count": bots.size(), "bots": bots},
		"frontier": {"teams": int(sim.frontier.teams), "fleet": int(sim.frontier.fleet), "complete": sim.frontier.complete},
		"drops": sim.drops.size(), "golden_drops": sim.golden_drops.size(),
	}
	all["talents"].sort()
	all["economy"]["owned_tools"].sort()
	if select == "" or select == "all":
		return all
	if select == "game" or select.begins_with("game."):
		# the game's own runtime facts (never hashed): its version, save status, dropped ticks, the frame loop
		var g := {"version": str(ProjectSettings.get_setting("application/config/version", "")), "load_status": game.load_status, "saves": int(game.saves),
			"save_ok": game.save_ok, "dropped_ticks": int(game.dropped_ticks), "frames": int(game.frames), "locale": "ko" if bool(_loc.call("is_ko")) else "en",
			"fixture_mode": game.fixture_mode, "reset_state": game.reset_state, "wall_usec": str(Time.get_ticks_usec()), "sim_tick": int(game.sim.tick), "portrait": game.portrait, "modal_open": game.hud.modal_open(),
			"art": _art_loaded(), "studio_clock": bool(game.studio_clock) if _seam else false, "clock_mode": _mode, "event_tap": "telemetry" if (_telemetry_only or not _seam) else "seam", "footsteps": footsteps}
		if select == "game":
			return {"value": g}
		var gk := select.substr(5)
		return {"value": g[gk]} if g.has(gk) else {"error": "no field %s" % select}
	var cur: Variant = all
	for part in select.split("."):
		if cur is Dictionary and (cur as Dictionary).has(part):
			cur = cur[part]
		else:
			return {"error": "no field %s" % select}
	return {"value": cur}

## What the running game loaded from its art manifest (Atlas, once, at start): the animations' speeds and loops, read
## back so a draft of the manifest can be seen in the game that loaded it (never hashed: diagnostic).
func _art_loaded() -> Dictionary:
	var atlas: Script = load("res://scripts/Atlas.gd") as Script
	var inst: Variant = atlas.call("get_instance")
	var out := {}
	if inst != null:
		for name in (inst.manifest.get("animations", {}) as Dictionary).keys():
			var a: Dictionary = inst.manifest["animations"][name]
			out[name] = {"fps": int(a.get("fps", 0)), "loop": bool(a.get("loop", false)), "frames": (a.get("frames", []) as Array).size()}
	return {"animations": out}

func state_hash() -> String:
	return JSON.stringify(project("all"), "", true).sha256_text()

func event_window() -> Dictionary:
	pull()
	return {"oldest": event_count - events.size() + 1, "last": event_count, "gap_seqs": upstream_gaps.duplicate()}

func events_since(seq: int) -> Array:
	pull()
	var out: Array = []
	for e in events:
		if int(e["seq"]) > seq:
			out.append(e.duplicate(true))
	return out

## Stable ids: player, drop:<id>, golden:<id>, robot:<id>. A page is built from the requested kind only.
const ENTITY_KINDS := ["player", "drop", "golden", "robot", "ui"]
const UI := {"upgrade": "r_upgrade", "gear": "r_gear", "close": "r_close", "settings_done": "r_set_done", "world": "r_tab_world",
	"settings_en": "r_set_en", "settings_ko": "r_set_ko", "settings_sound": "r_set_sound", "settings_shake": "r_set_shake", "settings_reset": "r_set_reset",
	"confirm_reset": "r_conf_reset", "confirm_cancel": "r_conf_cancel"}      # the HUD's buttons, by the rectangle each is drawn in

func _ids(kind: String) -> Array:
	var sim = game.sim
	var ids: Array = []
	match kind:
		"player":
			ids = ["player"]
		"ui":
			for n in UI:
				ids.append("ui:%s" % n)
		"drop":
			for d in sim.drops:
				if String(d["area"]) == sim.area:
					ids.append("drop:%d" % int(d["id"]))
		"golden":
			for d in sim.golden_drops:
				if String(d["area"]) == sim.area:
					ids.append("golden:%d" % int(d["id"]))
		"robot":
			for b in sim.robots.bots:
				ids.append("robot:%d" % int(b["id"]))
	# the page order is numeric within a kind (the game's lists are append-ordered; the order is stated, not assumed)
	ids.sort_custom(func(a, b): return int(String(a).get_slice(":", 1)) < int(String(b).get_slice(":", 1)))
	return ids

func entities(kind: String, offset: int, limit: int) -> Dictionary:
	var ids: Array = []
	for k in (ENTITY_KINDS if kind == "" else [kind]):
		ids.append_array(_ids(k))
	var items: Array = []
	for i in range(offset, mini(ids.size(), offset + limit)):
		var e: Dictionary = entity(ids[i])
		var s := {"x": e.get("x"), "y": e.get("y")}
		if e.has("shown"):
			s["shown"] = e["shown"]      # a button of a panel that is closed has its place, and nobody sees it
		items.append({"id": ids[i], "kind": e.get("kind", ""), "summary": s})
	return {"items": items, "total": ids.size()}

## The page order: the kind's place in ENTITY_KINDS, then the id's number. Ids compare by this key, never as strings
## ("drop:10" < "drop:9" as text: the first version's pages repeated and skipped entities).
func _key(id: String) -> Array:
	var rest := id.get_slice(":", 1) if id.contains(":") else ""
	return [ENTITY_KINDS.find(id.get_slice(":", 0)), UI.keys().find(rest) if id.begins_with("ui:") else (int(rest) if rest != "" else -1)]

func _key_after(a: Array, b: Array) -> bool:
	return a[0] > b[0] or (a[0] == b[0] and a[1] > b[1])

func entities_after(kind: String, after: String, limit: int) -> Dictionary:
	var all := entities(kind, 0, 1000000)
	var out: Array = []
	var ak := _key(after) if after != "" else []
	for it in all["items"]:
		if after == "" or _key_after(_key(String(it["id"])), ak):
			out.append(it)
			if out.size() >= limit:
				break
	return {"items": out, "total": all["total"]}

func entity(id: String) -> Dictionary:
	var sim = game.sim
	var kind := id.get_slice(":", 0)
	match kind:
		"ui":
			var name := id.get_slice(":", 1)
			if not UI.has(name):
				return {}
			var hud: Node = game.hud
			var r: Rect2 = hud.get(UI[name])
			var shown: bool = {"upgrade": bool(hud.show_upgrade) and not hud.modal_open(), "gear": not hud.modal_open(), "close": bool(hud.panel_open), "world": bool(hud.panel_open), "confirm_reset": bool(hud.confirm_open), "confirm_cancel": bool(hud.confirm_open)}.get(name, bool(hud.settings_open) and not bool(hud.confirm_open))
			return {"kind": "ui", "x": r.get_center().x, "y": r.get_center().y, "w": r.size.x, "h": r.size.y, "shown": shown}
		"player":
			return {"kind": "player", "x": snappedf(sim.pos.x, 0.0001), "y": snappedf(sim.pos.y, 0.0001), "area": sim.area, "carried": int(sim.carried), "capacity": int(sim.capacity)}
		"drop", "golden":
			var n := int(id.get_slice(":", 1))
			for d in (sim.drops if kind == "drop" else sim.golden_drops):
				if int(d["id"]) == n:
					return {"kind": kind, "x": snappedf(d["pos"].x, 0.0001), "y": snappedf(d["pos"].y, 0.0001), "area": String(d["area"]), "uid": str(d.get("uid", ""))}
		"robot":
			var n := int(id.get_slice(":", 1))
			for b in sim.robots.bots:
				if int(b["id"]) == n:
					return {"kind": "robot", "role": String(b["role"]), "area": String(b["area"]), "x": snappedf(b["pos"].x, 0.0001), "y": snappedf(b["pos"].y, 0.0001), "state": String(b.get("st", ""))}
	return {}

## ---- Wall-guarded input (Step 28 part 2) -------------------------------------------------------------------------------
## Two of Corn's input paths are decided by wall time on purpose (TIME_DOMAINS wall-guard: a person must be able to read and
## confirm at any speed; production unchanged): Hud.handle ignores mouse events for 750 ms of wall time after any touch (a
## browser synthesises a mouse event after each touch), and the reset confirmation's Reset button takes no press for 450 ms of
## wall time after it opens. Under Studio's clock the wall time between two ticks depends on the speed, so a gesture into
## either path could replay differently at 1x and 20x. The runner asks this for every pointer gesture it delivers under
## Studio's clock and counts the ones named (wall_guarded_inputs; the verdict fails): Studio's Corn replays use one pointer
## kind, the movement keys for walking, the game's own handlers (action commands) for cards, and the reset fixture for a reset.
func wall_guarded_input(e: Dictionary) -> String:
	var k := String(e.get("kind", ""))
	if k == "mouse" and int(game.hud.last_touch_msec) > -100000:
		return "a mouse event in a session that has had a touch: Corn ignores mouse events for 750 ms of wall time after a touch (Hud.handle)"
	if bool(e.get("pressed", false)) and (k == "mouse" or k == "touch") and bool(game.hud.confirm_open):
		return "a press into the reset confirmation, whose Reset button takes no press for 450 ms of wall time after it opens (Hud._press)"
	return ""

## ---- Checkpoints (Step 28 part 2; architecture/SNAPSHOTS.md, PILOT_CORN.md §9) -------------------------------------
## A Corn checkpoint is the game's own save file (SaveStore.encode: what a save holds, in the game's format) plus every other
## script variable of the simulation, exactly (var_to_bytes, base64): the Sim, its Robots, its Frontier and its World, and
## the Main fields that decide when the game writes (the autosave cadence) and the area fade. A save leaves out, by design,
## what a load starts fresh — the swing and pickup schedulers (cooldowns, targets, a swing in flight), the footstep and idle
## counters, Sim.swings (the Finale and Shockwave talents count it), proc_cd, _full_notice, robots' stuck and age and
## reservations, Frontier._rates_cache and completed_at_tick (the audit's list, §5.1) — so a reload of a save diverges from a
## continuous run; a checkpoint carries them, and a restore continues exactly. The game's save format is not changed.
## Left out, and never compared: the World's chunk cache (_cache, _lru, chunks_built: rebuilt on demand from the area's seed
## and the cut sets, which are carried), the event list (empty at a tick boundary: refused otherwise), and the object
## references between them.
const SKIP := {"sim": ["world", "frontier", "robots", "_events"], "robots": ["_ref", "sim"], "frontier": ["_ref", "sim"], "world": ["_cache", "_lru", "chunks_built"]}

## Why the state cannot be checkpointed exactly now, or "".
func unsupported_snapshot_state(_for_rollback := false) -> String:
	if _reload_pending:
		return "a save is being loaded (the scene is reloading)"
	if game.hud.stick.active() or not (game.hud._owned as Dictionary).is_empty():
		return "a pointer is held on the HUD (the stick or a card)"
	if game.portrait:
		return "held: portrait"
	if game._dev_move != null:
		return "the dev bridge drives the stick"
	if String(game.reset_state) == "flushing":
		return "a reset is still flushing"
	if not (game.sim._events as Array).is_empty():
		return "events of the last tick are not dispatched yet"
	return ""

## Every script variable of `o` but `skip`, exactly; an object inside one is refused (it cannot be carried by value).
func _vars(o: Object, skip: Array) -> Dictionary:
	var out := {}
	for p in o.get_property_list():
		if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var n := String(p["name"])
		if n in skip:
			continue
		var v: Variant = o.get(n)
		if _holds_object(v):
			return {"__error": "%s holds an object" % n}
		out[n] = Marshalls.raw_to_base64(var_to_bytes(v))
	return out

func _holds_object(v: Variant) -> bool:
	if typeof(v) == TYPE_OBJECT:
		return v != null
	if v is Array:
		for x in v:
			if _holds_object(x):
				return true
	elif v is Dictionary:
		for k in v:
			if _holds_object(k) or _holds_object(v[k]):
				return true
	return false

func snapshot(opts := {}) -> Dictionary:
	var why := unsupported_snapshot_state(bool(opts.get("for_rollback", false)))
	if why != "":
		return {"error": why}
	var sim = game.sim
	var store = load("res://scripts/SaveStore.gd")
	var out := {"tick": int(sim.tick), "save": store.encode(sim),
		"sim": _vars(sim, SKIP["sim"]), "robots": _vars(sim.robots, SKIP["robots"]), "frontier": _vars(sim.frontier, SKIP["frontier"]), "world": _vars(sim.world, SKIP["world"]),
		"main": {"_save_t": Marshalls.raw_to_base64(var_to_bytes(game._save_t)), "_saved_area": Marshalls.raw_to_base64(var_to_bytes(game._saved_area)),
			"_fade_t": Marshalls.raw_to_base64(var_to_bytes(game._fade_t)), "cmd_now": Marshalls.raw_to_base64(var_to_bytes(game.cmd_now))}}
	# an open panel, and the tab it opens on, decide what a tap does (Step 35): state, compared, not only a picture. Written only when it says something:
	# a checkpoint from before could not be taken with a panel open
	var modal := [game.hud.panel_open, game.hud.settings_open, game.hud.confirm_open, int(game.hud.panel_tab)]
	if modal != [false, false, false, 0]:
		out["main"]["modal"] = modal
	for k in ["sim", "robots", "frontier", "world"]:
		if (out[k] as Dictionary).has("__error"):
			return {"error": "%s: %s" % [k, out[k]["__error"]]}
	if game.dbg.panel_on or game.dbg.overlay_on:
		out["main"]["developer"] = [game.dbg.panel_on, game.dbg.overlay_on]      # an open panel swallows what is pressed on it
	# the picture is no state, and never costs the checkpoint: one that cannot be taken is said to be missing, and why
	var picture := _picture()
	out["picture"] = picture if bool(picture.get("whole", false)) or picture.has("missing") else {"missing": "reading it ended in an error (the session's log has it)"}
	return out

## Apply a checkpoint. First the game's own load: its save file is written into this session's folder and the scene is rebuilt
## (Main._ready → _load_game reads it, as a player's load does); then, in the rebuilt scene, every carried variable is set.
func restore(data: Dictionary, opts := {}) -> Dictionary:
	for k in ["tick", "save", "sim", "robots", "frontier", "world", "main"]:
		if not data.has(k):
			return {"error": "the checkpoint has no %s" % k}
	if not bool(opts.get("rebuilt", false)):
		var f := FileAccess.open(game.save_path, FileAccess.WRITE)
		if f == null:
			return {"error": "cannot write the session's save file"}
		f.store_string(String(data["save"]))
		f.close()
		_reload_pending = true
		return {"reload": String(game.scene_file_path)}
	if String(game.load_status) != "ok":
		return {"error": "the game did not load the checkpoint's save (%s: %s)" % [String(game.load_status), String(game.load_error)]}
	var sim = game.sim
	for pair in [[sim, data["sim"]], [sim.robots, data["robots"]], [sim.frontier, data["frontier"]], [sim.world, data["world"]]]:
		var o: Object = pair[0]
		for n in (pair[1] as Dictionary):
			if not (String(n) in o):
				return {"error": "the checkpoint names %s, which this build's %s does not have" % [String(n), o.get_script().resource_path.get_file()]}
			o.set(String(n), bytes_to_var(Marshalls.base64_to_raw(String(pair[1][n]))))
	var m: Dictionary = data["main"]
	game._save_t = bytes_to_var(Marshalls.base64_to_raw(String(m["_save_t"])))
	game._saved_area = bytes_to_var(Marshalls.base64_to_raw(String(m["_saved_area"])))
	game._fade_t = bytes_to_var(Marshalls.base64_to_raw(String(m["_fade_t"])))
	game.cmd_now = bytes_to_var(Marshalls.base64_to_raw(String(m["cmd_now"])))
	if int(sim.tick) != int(data["tick"]):
		return {"error": "restored at tick %d, not the checkpoint's %d" % [int(sim.tick), int(data["tick"])]}
	var modal: Array = m.get("modal", [false, false, false, 0])
	game.hud.panel_open = bool(modal[0])
	game.hud.settings_open = bool(modal[1])
	game.hud.confirm_open = bool(modal[2])
	game.hud.panel_tab = int(modal[3])
	var developer: Array = m.get("developer", [false, false])
	if game.dbg.panel_on != bool(developer[0]):
		game.dbg.toggle_panel()
	if game.dbg.overlay_on != bool(developer[1]):
		game.dbg.toggle_overlay()
	return _put_picture_back(data["picture"] if data.get("picture") is Dictionary else {})

# ---- The picture (Step 35, #232) ----------------------------------------------------------------------------------------------
## What is drawn follows the state, but not at once: the camera eases, an ear bounces, the panel is open. Those are variables of the view, its effects,
## the player's two figures and the HUD; a rebuilt scene begins them anew, and at the restored tick nine pixels in ten were others. They are carried beside
## the state (`picture`, never compared with it) and put back, and the scene is drawn once more without any time passing.
##
## The picture never decides whether there is a checkpoint: one that cannot be taken is `missing`, with why; one that cannot be put back leaves the state and
## the answer `picture: false`, with why. And `picture: true` is not a hope: what is back is read again and compared, value by value.
##
## Left out: nodes and what is made from the state when it is drawn (bands of plants, tiles, chunk lists), and how long that took.
## Wall time is carried as an age: a notice that had two seconds left has two seconds left.
const PICTURE_LEFT := {
	"view": ["sim", "atlas", "camera", "fx", "origin", "_ground", "_bands", "_player", "_ghost", "_item_cache", "_static_cache", "_chunk_rects", "_window_chunks", "_window_area",
		"_pending", "_ears", "_ear_band", "ears_drawn", "suppressed", "hidden_ears", "_built_centre", "_built_size", "_ground_for", "_ground_window", "_ground_rect", "_chunk_ver", "_static_ver", "_view_size",
		"rebuild_usec_max", "load_usec_max", "rebuild_recent", "rebuilds", "built_items", "band_nodes", "tick_clock", "interpolate"],
	"fx": ["view", "atlas", "_font", "wobbles", "_wobble_nodes"],
	"figure": ["atlas", "view_ref", "_hand"],
	"hud": ["stick", "sim", "_canvas", "_font", "_owned", "_icon_tex", "_icon_rects", "last_touch_msec", "_conf_opened_msec", "_notice_until_msec", "_card_flash", "_tool_flash"],
	"stick": [],
}
## The HUD's variables that are the window's (with every r_ rectangle): in a window of another size they are that window's own.
const WINDOWS_OWN := ["css_per_px", "insets", "view_size", "carry_at"]
const HUD_AGES := ["last_touch_msec", "_conf_opened_msec", "_notice_until_msec"]
const HUD_FLASHES := ["_card_flash", "_tool_flash"]
const NEVER := -100000               # what the HUD writes for "it has not happened". What is older than the process that restores it lies beyond that, and has happened
const PICTURE_KINDS := {"window": TYPE_ARRAY, "ghost_shown": TYPE_BOOL, "locale": TYPE_STRING, "order": TYPE_ARRAY, "view": TYPE_DICTIONARY, "fx": TYPE_DICTIONARY, "player": TYPE_DICTIONARY, "ghost": TYPE_DICTIONARY, "hud": TYPE_DICTIONARY, "stick": TYPE_DICTIONARY}
const PICTURE_VALUES := {"camera": TYPE_VECTOR2, "fade": TYPE_FLOAT, "ears": TYPE_ARRAY, "queue": TYPE_ARRAY, "wobbles": TYPE_ARRAY, "ages": TYPE_DICTIONARY, "sound": TYPE_ARRAY}

var _chip_at := Vector2.ZERO         # where the count of the basket stands on the screen: the HUD follows her every frame, and is drawn again only when she has moved two pixels
var _chip_of: Node = null            # the HUD that was drawn

func _watch_canvas() -> void:
	var canvas: CanvasItem = game.hud._canvas if game.hud != null else null
	if canvas != null and not canvas.draw.is_connected(_on_canvas_drawn):
		canvas.draw.connect(_on_canvas_drawn)

func _on_canvas_drawn() -> void:
	if attached():
		_chip_of = game.hud
		_chip_at = game.hud.carry_at

func _b64(v: Variant) -> String:
	return Marshalls.raw_to_base64(var_to_bytes(v))

func _val(s: Variant) -> Variant:
	return bytes_to_var(Marshalls.base64_to_raw(String(s)))

func _window() -> Array:
	var size: Vector2 = game.get_viewport_rect().size
	return [size.x, size.y]

func _sound() -> Node:
	return game.get_node_or_null("/root/Audio")

func _picture_parts() -> Dictionary:
	return {"view": game.view, "fx": game.view.fx, "player": game.view._player, "ghost": game.view._ghost, "hud": game.hud, "stick": game.hud.stick}

## Every script variable of `o` but `skip`, exactly. One that holds an object is a loss, and is named.
func _shown_vars(o: Object, skip: Array, who: String, lost: Array) -> Dictionary:
	var out := {}
	for p in o.get_property_list():
		var n := String(p["name"])
		if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or n in skip:
			continue
		var v: Variant = o.get(n)
		if _holds_object(v):
			lost.append("%s.%s holds an object" % [who, n])
		else:
			out[n] = _b64(v)
	return out

## The children of the view that share a depth are drawn in the order of the tree: who stands where in it.
func _drawn_order(view: Node) -> Array:
	var who := {view._ground: "ground", view._player: "player", view._ghost: "ghost", view.fx: "fx"}
	for i in view._bands:
		if not (view._bands[i].parts as Array).is_empty() or not (view._bands[i].ears as Array).is_empty() or not (view._bands[i].actors as Array).is_empty():      # one that draws nothing stands nowhere
			who[view._bands[i]] = "band:%d" % i
	for w in view.fx.wobbles:
		who[w["node"]] = "wobble:%d" % int(w["uid"])
	var out: Array = []
	for c in view.get_children():
		if who.has(c):
			out.append(who[c])
	return out

## The plants that a waiting band still draws as they were: cut or hit since, and not drawn so yet.
func _not_yet(drawn: Array, coming: Array) -> Array:
	var next := {}
	for part in coming:
		for it in part:
			if it.has("uid"):
				next[it["uid"]] = it["src"]
	var out: Array = []
	for part in drawn:
		for it in part:
			if it.has("uid") and next.has(it["uid"]) and next[it["uid"]] != it["src"]:
				out.append([it["uid"], it["src"], it["dst"]])
	return out

## What is drawn, `whole`, or {"missing": why}. An error in the middle gives neither: the engine ends the function there and returns nothing.
func _picture() -> Dictionary:
	var view: Node = game.view
	var fx: Node = view.fx
	var hud: Node = game.hud
	var lost: Array = []
	var out := {"window": _window(), "camera": _b64(view.camera.centre), "ghost_shown": bool(view._ghost.visible), "fade": _b64(float(game._fade_rect.color.a)), "locale": "ko" if bool(_loc.call("is_ko")) else "en", "order": _drawn_order(view)}
	var parts := _picture_parts()
	for k in parts:
		out[k] = _shown_vars(parts[k], PICTURE_LEFT["figure" if k in ["player", "ghost"] else k], k, lost)
	if _chip_of == hud:
		out["hud"]["carry_at"] = _b64(_chip_at)
	var sound := _sound()
	out["sound"] = _b64([false, 1.0, bool(_settings.get("shake"))] if sound == null else [bool(sound.muted), float(sound.volume), bool(_settings.get("shake"))])      # an open Settings panel shows it
	# ears lie in the order they fell; one that is still in the air is hidden where it will lie
	var ears := {}
	var bands: Array = view._ears.keys()
	bands.sort()
	for band in bands:
		if not (view._ears[band] as Array).is_empty():
			ears[band] = (view._ears[band] as Array).map(func(e: Dictionary) -> int: return int(e["id"]))
			if view._bands.has(band) and (view._ears[band] as Array).any(func(e: Dictionary) -> bool: return bool(e.get("gold", false))):
				view._bands[band].queue_redraw()
	var hidden: Array = view.hidden_ears.keys()
	hidden.sort()
	out["ears"] = _b64([ears, hidden])
	# after a load or a walk into another area the bands come in forty a frame: which are still to come, in their order, and what stands there until then
	out["queue"] = _b64((view._pending as Array).map(func(u: Array) -> Array:
		var band: Node = view._bands.get(u[0])
		return [int(u[0]), "none" if band == null else ("empty" if band.sig == "" else "old"), String(u[2]) == "", _not_yet(band.parts, u[1]) if band != null else []]))
	out["wobbles"] = _b64(fx.wobbles.map(func(w: Dictionary) -> Dictionary: var c: Dictionary = w.duplicate(); c.erase("node"); c["angle"] = float((w["node"] as Node).get_meta("angle", 0.0)); return c))
	var now := Time.get_ticks_msec()
	var ages := {}
	for n in HUD_AGES:
		ages[n] = null if int(hud.get(n)) == NEVER else now - int(hud.get(n))
	for n in HUD_FLASHES:
		var f := {}
		for k in hud.get(n):
			f[k] = now - int(hud.get(n)[k])
		ages[n] = f
	out["ages"] = _b64(ages)
	if game.dbg.panel_on:
		lost.append("the developer's panel (F3) is open, and shows wall time")
	if not lost.is_empty():
		return {"missing": "; ".join(lost)}
	out["whole"] = true
	return out

## Why a picture cannot be drawn by this build at all, or "": something is not there, or is not the kind of thing it is here. Asked before anything is set.
func _no_picture(p: Dictionary) -> String:
	for k in PICTURE_KINDS:
		if typeof(p.get(k)) != PICTURE_KINDS[k]:
			return "its picture has no %s" % k
	for k in PICTURE_VALUES:
		if typeof(p.get(k)) != TYPE_STRING or typeof(_val(p[k])) != PICTURE_VALUES[k]:
			return "its picture has no %s that can be read" % k
	if not String(p["locale"]) in ["en", "ko"]:
		return "its picture is in a language this build does not have (%s)" % p["locale"]
	var parts := _picture_parts()
	for k in parts:
		for n in p[k]:
			var got: Variant = _val(p[k][n]) if p[k][n] is String else null
			var mine: Variant = parts[k].get(String(n)) if String(n) in parts[k] else null
			if got != null and mine != null and typeof(got) != typeof(mine):
				return "in its picture %s.%s is another kind of thing" % [k, n]
	# what the state puts back itself is not the picture's to say: a picture that disagrees is not drawn, and never costs the state
	for x in [["hud", "panel_open"], ["hud", "settings_open"], ["hud", "confirm_open"], ["hud", "panel_tab"], ["stick", "finger"]]:
		if p[x[0]].has(x[1]) and _val(p[x[0]][x[1]]) != parts[x[0]].get(x[1]):
			return "its picture and its state do not agree on %s.%s" % x
	return ""

## The variables of the checkpoint that this build does not have: they are not put back, and are named.
func _gone(p: Dictionary) -> Array:
	var out: Array = []
	var parts := _picture_parts()
	for k in parts:
		for n in p[k]:
			if not (String(n) in parts[k]):
				out.append("%s.%s" % [k, n])
	return out

func _set_all(o: Object, values: Dictionary, leave := []) -> void:
	for n in values:
		if not n in leave and String(n) in o:
			o.set(String(n), _val(values[n]))

## Draws the restored tick as it was drawn. "drawn" when it came to its end, and nothing else: an error on the way returns "".
func _draw_as(p: Dictionary) -> String:
	var view: Node = game.view
	var fx: Node = view.fx
	var hud: Node = game.hud
	var same_window: bool = p["window"] == _window()
	_loc.call("set_locale", String(p["locale"]), false)
	var sound := _sound()
	var heard: Array = _val(p["sound"])
	if heard.size() == 3:
		_settings.set("shake", heard[2])           # what the picture does after a heavy blow; the player's settings are not written
	if sound != null and heard.size() >= 2 and (sound.muted != heard[0] or sound.volume != heard[1]):
		sound.muted = heard[0]                     # as set_muted does, but the player's settings are not written
		sound.volume = heard[1]
		sound._apply_master()
	view.enter_area(game.sim.area)                 # the bands, tiles and ears of the state that is there now
	_set_all(view, p["view"])
	_set_all(fx, p["fx"])
	view.camera.centre = _val(p["camera"])
	view.update(0.0, game.get_viewport_rect().size, 1.0)
	while not (view._pending as Array).is_empty():
		view._apply_pending()
	for u in _val(p["queue"]):
		var i: int = u[0]
		var band: Node = view._bands.get(i)
		view._pending.append([i, band.parts if band != null and not u[2] else [], band.sig if band != null and not u[2] else ""])
		if u[2] and u[1] == "old":
			view._band(i).set_parts([[]], "left behind")       # a band she walked away from: outside the window, still there until its turn comes
		elif band != null and not (u[3] as Array).is_empty():
			var was := {}
			for x in u[3]:
				was[x[0]] = x
			var drawn: Array = []
			for part in band.parts:
				drawn.append((part as Array).map(func(it: Dictionary) -> Dictionary:
					if not it.has("uid") or not was.has(it["uid"]):
						return it
					var c := it.duplicate()
					c["src"] = was[it["uid"]][1]
					c["dst"] = was[it["uid"]][2]
					return c))
			band.set_parts(drawn, "as it was")
		elif band != null and u[1] == "none":
			view.remove_child(band)
			band.free()
			view._bands.erase(i)
		elif band != null and u[1] == "empty":
			band.set_parts([], "")
	var ears: Array = _val(p["ears"])
	for band in ears[0]:
		if view._ears.has(band):
			var at := {}
			for i in (ears[0][band] as Array).size():
				at[int(ears[0][band][i])] = i
			(view._ears[band] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(at.get(int(a["id"]), 1 << 30)) < int(at.get(int(b["id"]), 1 << 30)))
	# an ear that lies there and that the run did not draw is not drawn here either: the plain ear of a golden plant is one until the area is loaded again
	# (up to Corn 0.1.13 Sim.cut_plant told its "drop" with the golden ear's number, and the view had that one already)
	var seen := {}
	for band in ears[0]:
		for id in ears[0][band]:
			seen[int(id)] = true
	for id in view._ear_band.keys():
		if not seen.has(int(id)):
			view.remove_ear(int(id))
	view.hidden_ears.clear()
	for id in ears[1]:
		view.hidden_ears[id] = true
	for w in _val(p["wobbles"]):
		var node: Node2D = fx._take_node()
		node.z_index = int(w["band"])
		node.position = w["at"]
		node.set_meta("sprite", w["sprite"])
		node.set_meta("angle", w["angle"])
		node.visible = true
		view.set_suppressed(int(w["uid"]), int(w["band"]), true)
		w.erase("angle")
		w["node"] = node
		fx.wobbles.append(w)
	# once more, exactly: a frame of no time still moves what eases by a ten-thousandth
	_set_all(view, p["view"])
	_set_all(fx, p["fx"])
	_set_all(view._player, p["player"])
	_set_all(view._ghost, p["ghost"])
	view._ghost.visible = bool(p["ghost_shown"])
	for who in p["order"]:
		if String(who).begins_with("band:"):
			view._band(int(String(who).get_slice(":", 1)))     # ears lie in fields she has left, too: their bands have no plants, and are there
	var there := {"ground": view._ground, "player": view._player, "ghost": view._ghost, "fx": fx}
	for i in view._bands:
		there["band:%d" % i] = view._bands[i]
	for w in fx.wobbles:
		there["wobble:%d" % int(w["uid"])] = w["node"]
	var place := 0
	for who in p["order"]:
		if there.has(who):
			view.move_child(there[who], place)
			place += 1
	# the HUD: what is open and what it says; where it lies is the window's
	_set_all(hud, p["hud"], [] if same_window else (p["hud"] as Dictionary).keys().filter(func(n: String) -> bool: return n.begins_with("r_") or n in WINDOWS_OWN))
	if same_window:
		_set_all(hud.stick, p["stick"])
	else:
		hud.layout()
		hud.carry_at = view.player_screen()
	var now := Time.get_ticks_msec()
	var ages: Dictionary = _val(p["ages"])
	for n in HUD_AGES:
		hud.set(n, NEVER if ages[n] == null else now - int(ages[n]) - (1 if now - int(ages[n]) == NEVER else 0))
	for n in HUD_FLASHES:
		var f := {}
		for k in ages[n]:
			f[k] = now - int(ages[n][k])
		hud.set(n, f)
	_chip_of = hud
	_chip_at = hud.carry_at
	game._fade_rect.color.a = _val(p["fade"])
	view._redraw_tree(view)
	hud._canvas.queue_redraw()
	return "drawn"

## What of the picture is not back: read again, and compared value by value. The ages of wall time may have moved on by the moment this took.
func _not_back(p: Dictionary) -> Array:
	var now := _picture()
	if not bool(now.get("whole", false)):
		return [String(now.get("missing", "it cannot be read again"))]
	now = JSON.parse_string(JSON.stringify(now, "", true, true))
	var out: Array = []
	for k in p:
		if k == "ages":
			var a: Dictionary = _val(p[k])
			var b: Dictionary = _val(now[k])
			for n in a:
				if a[n] is Dictionary and a[n].keys() != b[n].keys() or not a[n] is Dictionary and (a[n] == null) != (b[n] == null) or not a[n] is Dictionary and a[n] != null and absi(int(a[n]) - int(b[n])) > 250:
					out.append("ages.%s" % n)
		elif p[k] is Dictionary:
			for n in p[k]:
				if p[k][n] != now[k].get(n):
					out.append("%s.%s" % [k, n])
			for n in now[k]:
				if not p[k].has(n):
					out.append("%s.%s (not in the checkpoint)" % [k, n])      # it stands as the new session has it: nothing to put back
		elif p[k] != now.get(k):
			out.append(k)
	return out

## The picture of a checkpoint, put back after its state: {"ok": true, "picture": true}, or false with why. The state stands either way.
func _put_picture_back(p: Dictionary) -> Dictionary:
	if p.is_empty():
		return {"ok": true, "picture": false, "why": "the checkpoint is from before Corn's picture was carried (Step 35)"}
	if p.has("missing"):
		return {"ok": true, "picture": false, "why": "the checkpoint was taken without it: %s" % p["missing"]}
	var whole: Variant = p.get("whole")
	var why := "it is not whole" if not (whole is bool and whole) else _no_picture(p)
	if why == "":
		var end := _draw_as(p)
		if end == "drawn":
			var gone := _gone(p)
			var apart: Array = _not_back(p) if gone.is_empty() and p["window"] == _window() else []
			if gone.is_empty() and apart.is_empty():
				return {"ok": true, "picture": true}
			return {"ok": true, "picture": false, "why": "this build does not have %s; the rest is drawn" % ", ".join(gone) if not gone.is_empty() else "it is not all back: %s" % ", ".join(apart.slice(0, 8))}
		why = "drawing it ended in an error (the session's log has it)"
	# no half picture: what the game itself draws of this state
	game.view.fx.clear()
	game.view.enter_area(game.sim.area)
	game.view._redraw_tree(game.view)
	return {"ok": true, "picture": false, "why": why}

## ---- Commands (studio.json `commands`): the game's own handlers, as a tap on its UI calls them --------------------
## buy_upgrade / tool / robot / frontier / talent call Main's signal handlers (Main._on_buy …): the sim decides, the
## wallet is the game's. settings sets the language or sound as the settings panel does. load_save and reset act on
## the session's private user folder only (an isolated copy): the player's own save is never reachable from here.
func command(name: String, args: Dictionary) -> Dictionary:
	var sim = game.sim
	var before := {"money_cents": str(sim.money), "tick": int(sim.tick)}
	match name:
		"buy_upgrade":
			var i := int(args.get("index", -1))
			var ups: Array = _defs["UPGRADES"]
			if i < 0 or i >= ups.size():
				return {"error": "E_SCHEMA", "message": "no upgrade %d (0..%d)" % [i, ups.size() - 1]}
			var lv := int(sim.levels[i])
			game._on_buy(i)
			return {"done": int(sim.levels[i]) > lv, "upgrade": String(ups[i]["id"]), "level": int(sim.levels[i]), "before": before, "money_cents": str(sim.money)}
		"tool":
			var id := String(args.get("id", ""))
			if sim.tool_index(id) < 0:
				return {"error": "E_SCHEMA", "message": "no tool %s" % id}
			var owned0: bool = sim.owned.has(id)
			var eq0: Dictionary = sim.equipped.duplicate()
			game._on_tool(id)
			return {"done": sim.owned.has(id) != owned0 or sim.equipped != eq0, "owned": sim.owned.has(id), "equipped": sim.equipped.duplicate(), "before": before, "money_cents": str(sim.money)}
		"robot":
			# a name the game does not have is not a purchase it refused (Step 28 QA round 5, D42)
			var role := String(args.get("role", ""))
			if not _defs["ROBOTS"].has(role):
				return {"error": "E_SCHEMA", "message": "no robot %s (%s)" % [role, ", ".join(PackedStringArray(_defs["ROBOTS"].keys()))]}
			var ups: Array = (_defs["ROBOTS"][role]["ups"] as Array).map(func(u: Dictionary) -> String: return String(u["id"]))
			if String(args.get("upgrade", "")) != "" and not String(args["upgrade"]) in ups:
				return {"error": "E_SCHEMA", "message": "no upgrade %s of the %s (%s)" % [args["upgrade"], role, ", ".join(PackedStringArray(ups))]}
			var n0: int = sim.robots.bots.size()
			var lv0: Dictionary = sim.robots.levels.duplicate()
			game._on_robot(String(args.get("role", "")), String(args.get("upgrade", "")))
			return {"done": sim.robots.bots.size() != n0 or sim.robots.levels != lv0, "robots": sim.robots.bots.size(), "before": before, "money_cents": str(sim.money)}
		"frontier":
			var t0: int = sim.frontier.teams
			var f0: int = sim.frontier.fleet
			game._on_frontier(String(args.get("kind", "")))
			return {"done": sim.frontier.teams != t0 or sim.frontier.fleet != f0, "teams": int(sim.frontier.teams), "fleet": int(sim.frontier.fleet), "before": before, "money_cents": str(sim.money)}
		"talent":
			var known: Array = (_defs["TALENTS"] as Array).map(func(t: Dictionary) -> String: return String(t["id"])) + ["respec"]   # the button that gives them all back
			if not String(args.get("id", "")) in known and not sim.unlocks.has(String(args.get("id", ""))):
				return {"error": "E_SCHEMA", "message": "no talent %s (%s)" % [args.get("id", ""), ", ".join(PackedStringArray(known))]}
			var tl0: Array = sim.talents.keys()
			tl0.sort()
			game._on_talent(String(args.get("id", "")))
			var tl: Array = sim.talents.keys()
			tl.sort()
			return {"done": tl.size() != tl0.size() or tl != tl0, "talents": tl, "golden": int(sim.golden)}
		"settings":
			if args.has("locale"):
				var want := String(args["locale"])
				if not want in ["en", "ko"]:
					return {"error": "E_SCHEMA", "message": "locale is en or ko"}
				_loc.call("set_locale", want)
			var a: Node = game._audio()
			if args.has("sound"):
				if a == null:
					return {"error": "E_UNSUPPORTED", "message": "no audio in this session"}
				a.set_muted(not bool(args["sound"]))
			if args.has("shake"):
				_settings.call("set_shake", bool(args["shake"]))
			return {"done": true, "settings": {"locale": "ko" if bool(_loc.call("is_ko")) else "en", "sound": null if a == null else not bool(a.muted), "shake": bool(_settings.get("shake"))}}
		"load_save":
			# the session's own user folder only (user:// of this isolated run): writes the given save text, then
			# reloads the scene so the game's own loader (and its migrations) reads it
			var text := String(args.get("text", ""))
			if text == "":
				return {"error": "E_SCHEMA", "message": "text is the save file's content"}
			var f := FileAccess.open(game.save_path, FileAccess.WRITE)
			if f == null:
				return {"error": "E_RUNTIME", "message": "cannot write the session's save file"}
			f.store_string(text)
			f.close()
			_reload_pending = true
			game.get_tree().call_deferred("reload_current_scene")
			# the reloaded scene starts at the clock the game's own loader reaches: a re-base the session asked for, declared
			# (CLOCK_CONTRACT §11), to that tick (clock_rebase_to: the runner counts any other clock at the re-attach, review
			# P9). The loader only reads, so asked now it answers what the reload will do: the given save's tick when the game
			# takes it, its previous generation's (.bak) when the game refuses it and recovers, 0 when it refuses both and
			# starts a new game. Reading the tick from the text instead stated 1800 for a damaged save the game recovered at
			# 900, and the verdict failed a correct session (found with the save QA's D1, Step 28)
			var out_l := {"done": true, "path": ProjectSettings.globalize_path(game.save_path), "reloading": true, "clock_rebase": "load_save"}
			var pre: Dictionary = (load("res://scripts/SaveStore.gd") as GDScript).call("load_file", game.save_path) if game.persist else {"status": "disabled"}
			out_l["load_status"] = String(pre.get("status", ""))
			match out_l["load_status"]:
				"ok", "recovered":
					out_l["clock_rebase_to"] = int(pre["sim"].tick)
				_:
					out_l["clock_rebase_to"] = 0
			return out_l
		"reset":
			# the game's own confirmed reset path (Main._reset_game), in this isolated session
			game._reset_game()
			if int(bypass.get("reset_ticks", 0)) > 0:
				for _i in int(bypass["reset_ticks"]):
					game.sim.step()                  # the planted fault: the reset moves the clock by itself (review M-C)
			# a new game starts at tick 0: a re-base the session asked for, declared (CLOCK_CONTRACT §11), to 0 (review P9)
			return {"done": true, "reset_state": game.reset_state, "clock_rebase": "reset", "clock_rebase_to": 0}
	return {"error": "E_SCHEMA", "message": "no command %s" % name}
