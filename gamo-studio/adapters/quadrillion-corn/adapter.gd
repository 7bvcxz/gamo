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
		return
	game = scene
	_last = null
	_log_ref = null
	_reload_pending = false
	_defs = (load("res://scripts/Defs.gd") as Script).get_script_constant_map()
	_loc = load("res://scripts/Loc.gd") as Script
	_telemetry_only = String(ctx.get("event_tap", "")) == "telemetry"
	_seam = scene.has_method("studio_seam")
	_apply_mode()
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
const ENTITY_KINDS := ["player", "drop", "golden", "robot"]

func _ids(kind: String) -> Array:
	var sim = game.sim
	var ids: Array = []
	match kind:
		"player":
			ids = ["player"]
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
		items.append({"id": ids[i], "kind": e.get("kind", ""), "summary": {"x": e.get("x"), "y": e.get("y")}})
	return {"items": items, "total": ids.size()}

## The page order: the kind's place in ENTITY_KINDS, then the id's number. Ids compare by this key, never as strings
## ("drop:10" < "drop:9" as text: the first version's pages repeated and skipped entities).
func _key(id: String) -> Array:
	return [ENTITY_KINDS.find(id.get_slice(":", 0)), int(id.get_slice(":", 1)) if id.contains(":") else -1]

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
	if game.hud.modal_open():
		return "a HUD panel is open: its UI state is not checkpointed, and under it the stick gives no command"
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
	for k in ["sim", "robots", "frontier", "world"]:
		if (out[k] as Dictionary).has("__error"):
			return {"error": "%s: %s" % [k, out[k]["__error"]]}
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
	return {"ok": true}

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
			var tl0: Array = sim.talents.keys()
			tl0.sort()
			game._on_talent(String(args.get("id", "")))
			var tl: Array = sim.talents.keys()
			tl.sort()
			return {"done": tl.size() != tl0.size() or tl != tl0, "talents": tl, "golden": int(sim.golden)}
		"settings":
			var out := {}
			if args.has("locale"):
				var want := String(args["locale"])
				if not want in ["en", "ko"]:
					return {"error": "E_SCHEMA", "message": "locale is en or ko"}
				_loc.call("set_locale", want)
				out["locale"] = want
			if args.has("sound"):
				var a: Node = game._audio()
				if a == null:
					return {"error": "E_UNSUPPORTED", "message": "no audio in this session"}
				a.set_muted(not bool(args["sound"]))
				out["sound"] = bool(args["sound"])
			return {"done": true, "settings": out}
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
