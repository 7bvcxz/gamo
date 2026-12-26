extends Node2D
## Thin orchestration: gather input, advance the simulation in fixed steps, hand
## the result to the views. Owns no rules (those are Sim and Defs).
##
## This is the foundation shell: a ground grid, a marker for the player and a
## touch probe, enough to prove the canvas, the clock, the input path and the
## browser bridge. The world, HUD and joystick arrive in Steps 04-05.

const Loc = preload("res://scripts/Loc.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const ArtCheck = preload("res://scripts/ArtCheck.gd")
const WorldView = preload("res://scripts/WorldView.gd")
const HudLib = preload("res://scripts/Hud.gd")
const Store = preload("res://scripts/SaveStore.gd")
const DebugLib = preload("res://scripts/Debug.gd")
const Iso = preload("res://scripts/Iso.gd")
const Anim = preload("res://scripts/Anim.gd")

var sim: Sim = Sim.new()
var _acc: float = 0.0
var _last_usec: int = 0
var dropped_ticks: int = 0
var frames: int = 0

## Touch probe (test fixture for the landscape touch path): every finger that
## lands is counted, with where it landed as a fraction of the viewport.
var touches: int = 0
var last_touch: Vector2 = Vector2(-1.0, -1.0)
var _publish_t: float = 0.0
var art: Node2D = null
var _art_layer: CanvasLayer = null
var _art_json: String = ""
var view: Node2D
var _dev_json: String = ""
var _dev_move: Variant = null     # dev bridge: a fixed stick vector for the browser tests
var _frame_ms: PackedFloat32Array = PackedFloat32Array()
var _last_frame_usec: int = 0
var _last_frame_usec_prev: int = 0
var _label: Label
## Persistence is on everywhere except under the test runner (QC_NO_SAVE), so a test
## never reads or leaves behind the developer's own save.
var persist: bool = not OS.has_environment("QC_NO_SAVE")
var _save_t: float = 0.0
var save_path: String = Defs.SAVE_FILE   # a test points this at a scratch file
var _reset_gate: bool = false      # Step 27: from a confirmed reset until its erase is durable, NOTHING may be written
var stale_tab: bool = false        # another tab reset the game: this tab's state is old and must never be written back
var reset_state: String = "idle"   # idle | flushing | ok | failed
var resets: int = 0
var _reset_t: float = 0.0
var _reset_poll_t: float = 0.0
var _stale_seen: int = 0
var _block_save: bool = false      # dev: after a deliberate corruption, nothing may overwrite the damaged file
var saves: int = 0
var save_ok: bool = true
var save_bytes: int = 0
var load_status: String = "none"
var load_error: String = ""
var _saved_area: String = ""
## What each simulation event sounds like (the speakers answer events, never state).
const TOOL_SOUND := {"pitchfork": "tool_pitchfork", "knife": "tool_knife", "boomerang": "tool_boomerang", "grenade": "tool_grenade", "cannon": "tool_cannon", "laser": "tool_laser", "airstrike": "tool_airstrike", "giant_bomb": "tool_giant_bomb"}
const EVENT_SOUND := {"step": "step", "hit": "hit", "swing": "swing", "drop": "drop", "pickup": "pickup", "sale": "sale", "key": "key", "gate_open": "gate", "upgrade": "upgrade", "area_cleared": "gate", "robot_hired": "upgrade", "frontier_team": "upgrade", "frontier_fleet": "upgrade", "world_complete": "gate", "robot_upgrade": "upgrade", "crate": "drop", "robot_swing": "swing", "robot_pick": "pickup", "robot_unload": "drop", "proc_in": "pickup", "proc_out": "pickup", "proc_pop": "pop", "golden_drop": "golden_found", "golden_found_by_robot": "golden_pickup", "boomerang_back": "tool_boomerang", "talent": "upgrade", "respec": "ui_tap", "talent_fx": "pop", "tool": "upgrade", "equip": "ui_tap", "process": "pop"}
var _dev_rng := RandomNumberGenerator.new()
var hud: CanvasLayer
var _cancel_seen: int = 0
var _metrics_t: float = 0.0
var cmd_now: Vector2 = Vector2.ZERO      # the movement command given to the last tick
var portrait: bool = false               # the window is taller than wide: gameplay is held, a rotate card is shown
var fixture_mode: bool = false           # ?qa=fixture: the TEST bridge (state injection) is allowed
var dbg: Node = null
var _rotate: CanvasLayer = null
var _url_flags: String = ""
var _was_portrait: bool = false
var _orient_tried: bool = false
const FADE_SECONDS := 0.7
var _fade_t: float = 0.0
var _fade_rect: ColorRect = null
## GAMO Studio's clock seam (gamo-studio/architecture/PILOT_CORN.md §2.1). Nothing in the game sets these: as shipped the
## clock is the game's own pacer (_realtime_ticks). Only a Studio adapter, attached by Studio's runner in an isolated QA
## session, calls studio_seam(); a browser or a player's run never does.
var studio_clock: bool = false           # Studio's clock: one tick per engine physics step (_physics_process)
var studio_sink: Callable = Callable()   # Studio's event tap: offered every simulation event as it is dispatched
var _studio_ticks: int = 0               # ticks the physics step ran since the last frame (the debug panel's count)


func _ready() -> void:
	_pacer_rebase()
	set_physics_process(false)           # the clock seam's physics step is off unless Studio turns it on
	view = WorldView.new()
	add_child(view)
	view.setup(sim)
	hud = HudLib.new()
	add_child(hud)
	hud.bind(sim)
	_url_flags = _read_url_flags()
	fixture_mode = Defs.DEV_BRIDGE and (_url_flags.contains(Defs.FIXTURE_FLAG) or OS.has_environment("QC_FIXTURE"))
	dbg = DebugLib.new()
	add_child(dbg)
	var dflag: String = _flag_value("debug")
	dbg.setup(self, dflag != "", dflag == "1")
	_build_rotate_card()
	Loc.connect_changed(_on_locale)
	var fl := CanvasLayer.new()
	fl.layer = 9
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.03, 0.05, 0.04, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fl.add_child(_fade_rect)
	add_child(fl)
	view.fx.landed.connect(_on_landed)
	hud.reset_confirmed.connect(_reset_game)
	hud.buy_requested.connect(_on_buy)
	hud.tool_requested.connect(_on_tool)
	hud.talent_requested.connect(_on_talent)
	hud.robot_requested.connect(_on_robot)
	hud.frontier_requested.connect(_on_frontier)
	# The development marker: small, bottom-left, on the HUD's own layer
	_label = Label.new()
	_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.75, 0.85))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_label.add_theme_font_size_override("font_size", 11)
	_label.text = "%s  v%s" % [Defs.BUILD_STAGE, ProjectSettings.get_setting("application/config/version")]
	hud.add_child(_label)
	get_viewport().size_changed.connect(_place_label)
	_place_label()
	_install_web_hooks()
	_load_game()
	_poll_dev()                     # a fixture's first command holds from the first tick (a slow first frame runs several before it is read again)


func _process(_delta: float) -> void:
	var ticks: int = 0
	if studio_clock:
		_update_portrait()
		ticks = _studio_ticks        # Studio's clock: the tick ran in this frame's physics step (_physics_process)
		_studio_ticks = 0
	else:
		ticks = _realtime_ticks()
	_dispatch(sim.drain_events())
	if _acc >= Defs.TICK:
		dropped_ticks += int(_acc / Defs.TICK)
		_acc = fmod(_acc, Defs.TICK)
	frames += 1
	var now_f: int = _frame_metrics()
	# the part of a tick that has elapsed since the last one: the view draws the player
	# that far between the two simulated positions, so a 30 Hz sim is smooth at 60+ fps.
	# Under Studio's clock a frame shows the state after its tick (no sub-tick interpolation).
	var alpha: float = 1.0 if studio_clock else clampf(_acc / Defs.TICK, 0.0, 1.0)
	view.update(_delta, get_viewport_rect().size, alpha)
	dbg.frame(float(now_f - _last_frame_usec_prev) / 1000.0 if _last_frame_usec_prev != 0 else 0.0, ticks, alpha)
	_last_frame_usec_prev = now_f
	dbg.tick_ui(_delta)
	if _fade_t > 0.0:
		_fade_t = maxf(_fade_t - _delta, 0.0)
		_fade_rect.color.a = Anim.ease_out_cubic(_fade_t / FADE_SECONDS) * 0.96
	hud.golden_coming = view.fx.golden_coming()
	hud.refresh(view.player_screen())
	_poll_web(_delta)
	_poll_reset(_delta)
	_save_t += _delta
	if _save_t >= Defs.AUTOSAVE_SECONDS or sim.area != _saved_area:
		_saved_area = sim.area
		save_now("autosave")
	_poll_dev()
	_publish_t += _delta
	if _publish_t >= 0.1:
		_publish_t = 0.0
		_publish()


## The game's own clock (as shipped): the wall time since the last frame is banked and spent in ticks of Defs.TICK, at most
## MAX_TICKS_PER_FRAME a frame (the rest is counted as dropped in _process). Under Studio's clock it never runs.
func _realtime_ticks() -> int:
	# Wall clock, not `delta`: Godot clamps `delta` to ~0.13 s a frame, which
	# would make the game clock run slow after a stall (AGENTS lessons).
	var now: int = Time.get_ticks_usec()
	_acc += float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	var ticks: int = 0
	_update_portrait()
	if _held():
		_acc = 0.0                   # a paused clock does not bank time
	while _acc >= Defs.TICK and ticks < Defs.MAX_TICKS_PER_FRAME:
		_acc -= Defs.TICK
		_tick()
		ticks += 1
	return ticks


## The pacer starts again from now with nothing banked: at start, when gameplay resumes, when Studio's clock lets go.
func _pacer_rebase() -> void:
	_last_usec = Time.get_ticks_usec()
	_acc = 0.0


## The game's own hold: an open upgrade panel (UPGRADE_PANEL_PAUSES) or a portrait window. A held clock does not tick.
func _held() -> bool:
	return (hud.modal_open() and Defs.UPGRADE_PANEL_PAUSES) or portrait


## One simulation tick with the player's command: the same statements under either clock.
func _tick() -> void:
	cmd_now = _command()
	sim.set_move(cmd_now)
	sim.step()


## The frame-time diagnostics (wall clock): the last 300 frame times, and this frame's wall time for the debug panel.
func _frame_metrics() -> int:
	var now_f: int = Time.get_ticks_usec()
	if _last_frame_usec != 0:
		_frame_ms.append(float(now_f - _last_frame_usec) / 1000.0)
		if _frame_ms.size() > 300:
			_frame_ms.remove_at(0)
	_last_frame_usec = now_f
	return now_f


## Studio's clock (the seam). Off as shipped: physics processing is disabled in _ready and only studio_seam() enables it.
## Studio launches the engine at a fixed 30 frames and 30 physics steps a second and runs the tree only in the frames it
## schedules, so one physics step is one tick: no wall clock, no per-frame cap, nothing dropped. The hold is the game's
## own rule, as in _realtime_ticks. The tick's events are dispatched here, so they reach the views and Studio's tap in
## the step that made them.
func _physics_process(_delta: float) -> void:
	_update_portrait()
	if _held():
		return
	_tick()
	_studio_ticks += 1
	_dispatch(sim.drain_events())


## Called by Studio's adapter only (its attach, and a change of Studio's clock mode): `clock_on` gives the ticks to Studio's
## engine-fixed-step or step clock, off gives them back to the game's own pacer, which starts again from now (the time
## spent under Studio's clock is never caught up). `sink` is Studio's event tap (an empty Callable removes it).
func studio_seam(clock_on: bool, sink: Callable) -> void:
	studio_sink = sink
	if clock_on == studio_clock:
		return
	studio_clock = clock_on
	view.tick_clock = clock_on                # the hint's cadence counts ticks (WorldView.frame_no)
	set_physics_process(clock_on)
	if clock_on:
		get_viewport().size_changed.connect(_update_portrait)    # between Studio's ticks the tree is paused: a turned window still ends the hold
	else:
		get_viewport().size_changed.disconnect(_update_portrait)
		_pacer_rebase()


## The stick's command, else the keys; zero under an open panel. A held stick
## wins over the keys (a hand on the glass is what the player is doing).
## Every simulation event goes to the view (the player's swing), the feedback layer
## (what the world shows) and the speakers -- once. Presentation reads; it never
## writes the sim and never holds an event back.
func _dispatch(events: Array) -> void:
	var audio: Node = _audio()
	if audio != null:
		audio.listener = sim.pos
	for ev: Dictionary in events:
		if studio_sink.is_valid():
			studio_sink.call(ev)                      # Studio's tap (a QA session only): it copies the event, never writes it
		if dbg.telemetry and ev["t"] != "step":
			var detail: Dictionary = {"pos": [snappedf(ev["pos"].x, 0.01), snappedf(ev["pos"].y, 0.01)]} if ev.has("pos") else {}
			detail["tick"] = int(ev["tick"])
			for key in ["hp", "max", "id", "banked", "n", "cents", "unit", "cost", "level", "dmg", "area", "from", "to", "crit", "spill", "k", "on", "kind", "refunded", "tool", "pattern", "radius", "slot"]:
				if ev.has(key):
					detail[key] = ev[key]
			if ev.has("uid"):
				detail["uid"] = str(ev["uid"])
			dbg.note("event:" + str(ev["t"]), detail)
		if ev["t"] == "area_change":
			_fade_t = FADE_SECONDS                    # the next area fades in from black; the world is already the new one
			hud.layout()                              # the HUD of the new area (wallet, Upgrade)
			_saved_area = ""                          # save now: the area changed
		if ev["t"] == "full":
			hud.pulse_carry()                         # the basket says it is full (the world also shows FULL)
		if ev["t"] == "area_cleared":
			_save_t = Defs.AUTOSAVE_SECONDS           # an area was finished (and its reward granted): save now
		if ev["t"] == "gate_open":
			_save_t = Defs.AUTOSAVE_SECONDS           # the key was spent: save now
		if ev["t"] == "key":
			_save_t = Defs.AUTOSAVE_SECONDS          # an important thing happened: save now
		view.on_event(ev)
		view.fx.handle(ev)
		if audio != null:
			for sname: String in sounds_of(ev):
				if ev.has("pos"):
					audio.play_at(sname, ev["pos"])
				else:
					audio.play(sname)


## The sounds of an event: a swing sounds like the tool that swings; a rake and a vacuum are heard as well as the ear they bring.
static func sounds_of(ev: Dictionary) -> Array:
	if ev["t"] == "swing" and TOOL_SOUND.has(ev.get("tool", "")):
		return [TOOL_SOUND[ev["tool"]]]
	var one: String = EVENT_SOUND.get(ev["t"], "")
	if ev["t"] == "pickup" and String(ev.get("tool", "")) in ["rake", "vacuum"]:
		return [one, String(ev["tool"])]
	return [one] if one != "" else []


func _audio() -> Node:
	return get_node_or_null("/root/Audio")


## A tap on an upgrade card. The sim decides (affordable? maxed?); the UI never changes the wallet itself.
func _on_buy(index: int) -> void:
	if sim.buy(index):
		dbg.note("buy", {"id": Defs.UPGRADES[index]["id"], "level": int(sim.levels[index])})
		hud.pulse_money()


## A tap on a tool card: an unowned tool is bought (and auto-equipped if it is a higher tier), an owned one is equipped,
## an equipped one gives its slot back to the hand. The sim decides; the UI never changes the wallet or a slot itself.
func _on_tool(id: String) -> void:
	var done: bool = false
	if sim.owned.has(id):
		var slot: String = String(Defs.TOOLS[sim.tool_index(id)]["slot"])
		done = sim.unequip(slot) if sim.equipped[slot] == id else sim.equip(id)
	else:
		done = sim.buy_tool(id)
	if done:
		dbg.note("tool", {"id": id})
		hud.pulse_money()


## A tap on a talent card: learn it (spends golden corn) or, if already learned, forget it (refunds the golden). Both reversible.
## A tap on a robot card: hire one in this area (id "") or buy one upgrade of the role.
func _on_robot(role: String, id: String) -> void:
	var done: bool = sim.robots.hire(role) if id == "" else sim.robots.buy_upgrade(role, id)
	if done:
		dbg.note("robot", {"role": role, "id": id})
		hud.pulse_money()


## A tap on a Frontier card in the World tab: one more crew, or one more fleet level.
func _on_frontier(kind: String) -> void:
	var done: bool = sim.frontier.buy_team() if kind == "team" else sim.frontier.buy_fleet()
	if done:
		dbg.note("frontier", {"kind": kind})
		hud.pulse_money()


func _on_talent(id: String) -> void:
	var done: bool = (sim.respec() > 0) if id == "respec" else (sim.forget(id) if sim.talents.has(id) else sim.learn(id))
	if done:
		dbg.note("talent", {"id": id})
		hud.pulse_money()


func _on_landed(kind: String) -> void:
	if kind == "golden" and _audio() != null:
		_audio().play("golden_pickup")          # when it reaches her: in play she picks it up on the tick it falls, and the find would drown it
	if kind == "sale":
		hud.pulse_money()
	else:
		hud.pulse_carry()


## Loads the save if there is one. A damaged file is REFUSED and kept (quarantined),
## the player is told, and a fresh game starts: never a silent reset.
func _load_game() -> void:
	if not persist:
		load_status = "disabled"
		return
	var r: Dictionary = Store.load_file(save_path)
	load_status = r["status"]
	load_error = r["error"]
	match r["status"]:
		"ok":
			sim.adopt(r["sim"])
			hud.notify_key("notice.loaded")
		"recovered":
			Store.quarantine(save_path)              # the next save takes its place, and it may be the newer of the two
			sim.adopt(r["sim"])
			hud.notify_key("notice.recovered")
		"corrupt":
			Store.quarantine(save_path)
			hud.notify_key("notice.corrupt")
	view.enter_area(sim.area)
	hud.layout()
	_saved_area = sim.area


func save_now(_why: String = "") -> bool:
	if not persist or _block_save or _reset_gate or stale_tab:
		return false
	var text: String = Store.encode(sim)
	save_ok = Store.write_atomic(save_path, text)
	save_bytes = text.length()
	saves += 1
	_save_t = 0.0
	return save_ok


## A confirmed reset (the Settings modal's Reset button is the only caller). Order matters:
##  1. the save gate closes, so no autosave / background save can write the old game back;
##  2. every recovery file of THIS game is deleted (not just the save: .bak would bring it back);
##  3. the simulation, view and HUD are rebuilt through the same lifecycle as a new game;
##  4. on the web the IndexedDB transaction is awaited, and only then is "New game" claimed.
func _reset_game() -> void:
	if _reset_gate:
		return                                  # a second confirmation while one is in flight is ignored
	_reset_gate = true
	_block_save = false                         # a fixture's deliberate corruption belongs to the old game
	_save_t = 0.0
	hud.reset_view_state()
	var left: Array = []
	if persist:
		left = Store.erase_all(save_path)
	sim.reset()
	_acc = 0.0
	_fade_t = 0.0
	_fade_rect.color.a = 0.0
	_dev_move = null
	view.new_game()
	hud.layout()
	_saved_area = sim.area
	var a: Node = _audio()
	if a != null:
		a.stop_voices()
	load_status = "reset"
	resets += 1
	if persist and OS.has_feature("web"):
		_broadcast_reset()
		reset_state = "flushing"
		_reset_t = 0.0
		_reset_poll_t = 0.0
		hud.notify_key("notice.resetting", 8.0)
		JavaScriptBridge.eval(_flush_js(), true)
	else:
		_reset_done(left.is_empty())


func _reset_done(ok: bool) -> void:
	reset_state = "ok" if ok else "failed"
	_reset_gate = false
	_save_t = 0.0
	hud.notify_key("notice.new" if ok else "notice.reset_failed", 5.0 if ok else 12.0)


## JS that waits until none of this game's recovery files is left in the persistent store (the engine's IndexedDB,
## database "/userfs", store FILE_DATA). window.__qc_flush becomes "ok" or "fail:<why>".
func _flush_js() -> String:
	var keys: Array = []
	for f in Store.RECOVERY_SUFFIXES:
		keys.append(ProjectSettings.globalize_path(save_path + f))
	return """(function(){ const keys = %s; window.__qc_flush = 'pending'; const t0 = Date.now();
	const look = () => new Promise((res, rej) => { const q = indexedDB.open('/userfs'); q.onerror = () => rej('open'); q.onsuccess = () => { const db = q.result;
	  try { const st = db.transaction('FILE_DATA').objectStore('FILE_DATA'); const left = []; let n = keys.length;
	    keys.forEach((k) => { const g = st.count(k); g.onsuccess = () => { if (g.result > 0) left.push(k); if (--n === 0) { db.close(); res(left); } }; g.onerror = () => { db.close(); rej('read'); }; });
	  } catch (e) { db.close(); rej('tx'); } }; });
	(async () => { for (;;) { try { const left = await look(); if (left.length === 0) { window.__qc_flush = 'ok'; return; } } catch (e) { window.__qc_flush = 'fail:' + e; return; }
	  if (Date.now() - t0 > 6000) { window.__qc_flush = 'fail:timeout'; return; } await new Promise((r) => setTimeout(r, 60)); } })(); })();""" % JSON.stringify(keys)


func _poll_reset(delta: float) -> void:
	if reset_state != "flushing":
		return
	_reset_t += delta
	_reset_poll_t += delta
	if _reset_poll_t < 0.05:
		return
	_reset_poll_t = 0.0
	var r: String = str(JavaScriptBridge.eval("window.__qc_flush || 'pending'", true))
	if r == "ok":
		_reset_done(true)
	elif r.begins_with("fail") or _reset_t > 10.0:
		_reset_done(false)


## Other tabs of this game share the one IndexedDB. A tab that did not reset still holds the OLD game in memory and its
## next autosave would bring it back, so the resetting tab tells the others (BroadcastChannel) and they stop writing.
func _broadcast_reset() -> void:
	JavaScriptBridge.eval("window.__qc_bc && window.__qc_bc.postMessage({from: window.__qc_tab, t: 'reset'})", true)


func _on_other_tab_reset() -> void:
	stale_tab = true
	if persist:
		Store.erase_all(save_path)                       # this tab's memory copy of the files must not be synced back either
	hud.notify_key("notice.other_tab", 3600.0)


func _command() -> Vector2:
	if _dev_move != null:
		return _dev_move
	if hud.modal_open():
		return Vector2.ZERO
	if hud.stick.active():
		return hud.move_vector()
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


func _place_label() -> void:
	_label.position = Vector2(10.0, get_viewport_rect().size.y - 20.0)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			dbg.toggle_panel()
		elif event.keycode == KEY_F4:
			dbg.toggle_overlay()
		elif event.keycode == KEY_F6:
			_export_debug()
	if dbg.panel_on and (event is InputEventMouseButton or event is InputEventScreenTouch) and dbg.covers(event.position):
		return                       # a press on the debug panel never starts the stick underneath
	if portrait:
		return                       # a portrait window holds the game: nothing reaches the HUD
	if event is InputEventScreenTouch and event.pressed:
		var size: Vector2 = get_viewport_rect().size
		touches += 1
		last_touch = event.position / size
	if (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed):
		var a: Node = _audio()
		if a != null:
			a.gesture()          # the first real gesture unlocks the browser's audio
		if OS.has_feature("web") and not _orient_tried:
			_orient_tried = true
			JavaScriptBridge.eval("window.__qc_lockOrient && window.__qc_lockOrient()", true)   # best effort, after a gesture
	hud.handle(event)
	if dbg.telemetry:
		_log_input(event)


## Read-only snapshot for the browser tests.
func snapshot() -> Dictionary:
	var size: Vector2 = get_viewport_rect().size
	return {
		"tick": sim.tick,
		"seconds": sim.seconds(),
		"pos": [sim.pos.x, sim.pos.y],
		"hash": sim.state_hash(),
		"frames": frames,
		"dropped_ticks": dropped_ticks,
		"touches": touches,
		"last_touch": [last_touch.x, last_touch.y],
		"viewport": [size.x, size.y],
		"area": sim.area,
		"hud": hud.rects(),
		"player_screen": [view.player_screen().x, view.player_screen().y],
		"audio": _audio_stats(),
		"save": {"saves": saves, "ok": save_ok, "bytes": save_bytes, "load": load_status, "load_error": load_error, "file": FileAccess.file_exists(save_path), "files": _user_files(), "reset": {"state": reset_state, "count": resets, "gate": _reset_gate, "stale_tab": stale_tab, "t": snappedf(_reset_t, 0.01), "recovery": Store.recovery_files(save_path)}},
		"ledger": {"money": sim.money, "carried": sim.carried, "sold": sim.sold, "picked": sim.picked, "cut": sim.world.cut_count, "drops": sim.drops.size(), "bad": sim.invariants_cached()},
		"fx": {"alive": view.fx.alive(), "stats": view.fx.stats, "suppressed": view.suppressed.size()},
		"player": [sim.pos.x, sim.pos.y],
		"player_view": [view._to_view(sim.pos).x, view._to_view(sim.pos).y],
		"camera": [view.camera.centre.x, view.camera.centre.y],
		"occluded": view.occluded,
		"built_items": view.built_items,
		"pending_bands": view._pending.size(),
		"rebuilds": view.rebuilds,
		"chunks_built": sim.world.chunks_built,
		"band_nodes": view.band_nodes,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"mem_static": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"object_count": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resource_count": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"ticks": sim.tick,
		"draw_calls": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)),
		"texture_mem": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)),
		"frame_ms": _frame_stats(),
		"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"rebuild_ms_first": snappedf(view.rebuild_usec_max / 1000.0, 0.01),
		"chunk_load_ms_max": snappedf(view.load_usec_max / 1000.0, 0.01),
		"rebuild_ms_recent_max": snappedf(float(view.rebuild_recent.max() if not view.rebuild_recent.is_empty() else 0) / 1000.0, 0.01),
		"version": ProjectSettings.get_setting("application/config/version"),
		"stage": Defs.BUILD_STAGE,
		"art": art != null,
		"fixture": fixture_mode,
		"iso": [[Iso.ax.x, Iso.ax.y], [Iso.ay.x, Iso.ay.y], Iso.px_per_unit],
		"portrait": portrait,
		"debug_on": dbg.telemetry,
		"interp": view.interpolate,
		"corrections": sim.corrections,
		"render": [view.render_pos.x, view.render_pos.y],
		"debug": dbg.block() if dbg.telemetry else null,
	}


## Dev bridge (development builds only): the browser tests can ask for the art
## check scene. Not reachable from the game UI.
## Browser hooks: touch-cancel, window blur and the tab going to the background
## each count up window.__qc_cancel (the stick lets go when it changes), and a
## hidden probe reads the safe-area insets. Godot delivers a touchcancel as a plain
## release, which is why the explicit counter exists for the other two.
func _install_web_hooks() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("""(function(){ if (window.__qc_init) return; window.__qc_init = 1; window.__qc_cancel = 0;
	const css = document.createElement('style');
	css.textContent = 'html,body{overflow:hidden;overscroll-behavior:none;touch-action:none;-webkit-user-select:none;user-select:none}';
	document.head.appendChild(css);
	window.__qc_lockOrient = () => { try { const o = screen.orientation; if (o && o.lock) o.lock('landscape').catch(() => {}); } catch (e) {} };
	window.__qc_tab = Math.random().toString(36).slice(2); window.__qc_stale = 0;
	try { window.__qc_bc = new BroadcastChannel('quadrillion_corn'); window.__qc_bc.onmessage = (e) => { if (e.data && e.data.t === 'reset' && e.data.from !== window.__qc_tab) window.__qc_stale++; }; } catch (e) {}
	const bump = () => { window.__qc_cancel++; };
	window.addEventListener('blur', bump);
	document.addEventListener('visibilitychange', () => { if (document.hidden) bump(); });
	window.addEventListener('touchcancel', bump, { capture: true, passive: true });
	const p = document.createElement('div');
	p.style.cssText = 'position:fixed;left:0;top:0;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
	document.body.appendChild(p); window.__qc_probe = p; })();""", true)


func _poll_web(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	var cancel: int = int(JavaScriptBridge.eval("window.__qc_cancel || 0", true))
	if cancel != _cancel_seen:
		dbg.note("cancel", {"n": cancel})
		_cancel_seen = cancel
		hud.cancel_all()
		save_now("background")          # the tab went away: checkpoint
	var stale: int = int(JavaScriptBridge.eval("window.__qc_stale || 0", true))
	if stale != _stale_seen:
		_stale_seen = stale
		_on_other_tab_reset()
	_metrics_t += delta
	if _metrics_t < 0.25:
		return
	_metrics_t = 0.0
	var m: Variant = JSON.parse_string(str(JavaScriptBridge.eval("""(function(){ const c = document.querySelector('canvas'); const p = window.__qc_probe;
	if (!c || !p) return ''; const s = getComputedStyle(p);
	return JSON.stringify({w: c.clientWidth, t: parseFloat(s.paddingTop) || 0, r: parseFloat(s.paddingRight) || 0, b: parseFloat(s.paddingBottom) || 0, l: parseFloat(s.paddingLeft) || 0}); })()""", true)))
	if typeof(m) == TYPE_DICTIONARY and float(m["w"]) > 0.0:
		var css_per_px: float = float(m["w"]) / get_viewport_rect().size.x
		# insets are CSS px; the HUD works in view px
		hud.set_metrics(css_per_px, Vector4(float(m["t"]), float(m["r"]), float(m["b"]), float(m["l"])) / css_per_px)


func _poll_dev() -> void:
	if not (fixture_mode and OS.has_feature("web")):
		return
	var dev: String = str(JavaScriptBridge.eval("window.__qc_dev || ''", true))
	if dev != _dev_json:
		_dev_json = dev
		_apply_dev(dev)
	var raw: Variant = JavaScriptBridge.eval("window.__qc_art || ''", true)
	var json: String = str(raw)
	if json == _art_json:
		return
	_art_json = json
	if json == "":
		if art != null:
			_art_layer.queue_free()
			art = null
		return
	if art == null:
		# its own canvas layer: it must sit above the whole world, whatever z the
		# world's bands use
		_art_layer = CanvasLayer.new()
		_art_layer.layer = 5
		add_child(_art_layer)
		art = ArtCheck.new()
		_art_layer.add_child(art)
	art.apply(JSON.parse_string(json))


## {"area": name, "move": [x, y] | null}: lets a browser test put the player in an
## area and hold a stick direction (the commands the joystick will send in Step 05).
func _apply_dev(json: String) -> void:
	if json == "":
		_dev_move = null
		return
	var d: Variant = JSON.parse_string(json)
	if typeof(d) != TYPE_DICTIONARY:
		return
	if d.has("area") and Defs.AREAS.has(d["area"]) and d["area"] != sim.area:
		sim.enter_area(d["area"])
	if d.get("stick", false):
		hud.forced = true
		hud.stick_visible = true
	if d.has("carried"):
		sim.carried = int(d["carried"])
	if d.has("money"):
		sim.money = int(d["money"])
	if d.has("picked"):
		sim.picked[sim.area] = int(d["picked"])
	if d.has("panel"):
		hud.set_panel(bool(d["panel"]))
	if d.has("settings"):
		hud.set_settings(bool(d["settings"]))
	if d.has("events"):
		for e: Dictionary in d["events"]:
			sim.emit(_resolve_event(e))
	if d.has("stress"):
		_stress(int(d["stress"]))
	if d.has("cut_near"):
		var made: int = 0
		for p: Dictionary in sim.world.plants_near(sim.area, sim.pos, 12.0):
			if made >= int(d["cut_near"]):
				break
			if not p["cut"] and sim.cut_plant(int(p["i"])):
				made += 1
	if d.get("pickup_all", false):
		for dr: Dictionary in sim.drops.duplicate():
			sim.pick_up(int(dr["id"]))
	if d.get("sell", false):
		sim.sell(100)
	if d.get("save_now", false):
		save_now("dev")
	if d.get("corrupt_save", false):
		_block_save = true
		var fh := FileAccess.open(save_path, FileAccess.WRITE)
		fh.store_string("{\"schema\": 1, \"this was damaged")
		fh.close()
		var fb := FileAccess.open(save_path + ".bak", FileAccess.WRITE)
		fb.store_string("garbage")
		fb.close()
	if d.get("reload_game", false):
		_load_game()
	if d.has("clear_area"):                              # fixture only: {"area": "farm_1", "leave": 3}
		sim.fixture_clear(String(d["clear_area"]["area"]), int(d["clear_area"]["leave"]))
		view.enter_area(sim.area)                     # the fixture changed the world behind the view's back: rebuild it from the sim
	if d.has("frontier"):                                # fixture only: {"unlock": true, "money": cents, "teams": n, "fleet": n, "sold_to": n, "finish_world": true}
		var fx: Dictionary = d["frontier"]
		if fx.get("unlock", false) and not sim.cleared.has("farm_1"):
			sim.fixture_clear("farm_1", 0)
		if fx.get("finish_world", false):
			for nm in ["tutorial", "farm_2", "farm_3", "farm_4"]:
				sim.fixture_clear(nm, 0)
			sim.key_awarded = true
		if fx.has("money"):
			sim.money += int(fx["money"])
		if fx.has("teams"):
			sim.frontier.teams = int(fx["teams"])
		if fx.has("fleet"):
			sim.frontier.fleet = int(fx["fleet"])
		if fx.has("sold_to"):
			sim.fixture_frontier(int(fx["sold_to"]))
	if d.has("robots"):                                  # fixture only: {"hire": ["harvester", ...], "money": cents} hires robots here through the ledger
		var rb: Dictionary = d["robots"]
		if rb.has("money"):
			sim.money += int(rb["money"])
		for role in rb.get("hire", []):
			sim.money += maxi(sim.robots.hire_cost(String(role), sim.area), 0)
			sim.robots.hire(String(role))
	if d.has("talents"):                                 # fixture only: {"golden": 5, "learn": ["factory"]} grants golden corn (through the ledger) and learns talents
		var tg: Dictionary = d["talents"]
		if tg.has("golden"):
			var g_add: int = mini(int(tg["golden"]), int(Defs.GOLDEN["cap"]) - sim.golden_earned)     # fixture only, and still capped at 15
			for q in range(maxi(g_add, 0)):
				sim.golden_sources["plant:fixture%d" % (sim.golden_sources.size())] = true
				sim.golden += 1
				sim.golden_earned += 1
		for tid in tg.get("learn", []):
			sim.learn(String(tid))
	if d.has("levels"):                                  # fixture only: {"carry_capacity": 20} sets upgrade levels
		for id in d["levels"]:
			var li: int = Stats_index(String(id))
			if li >= 0:
				sim.levels[li] = int(d["levels"][id])
		sim._apply_levels()
	if d.has("fx_demo"):                                 # fixture only: {"tool": "cannon", "kind": "burst", "r": 1.6, "dur": 0.5} plays one tool shape at the player's feet (visual evidence; changes no simulation state)
		var fd: Dictionary = d["fx_demo"]
		view.fx._shot(String(fd["tool"]), String(fd["kind"]), sim.pos, sim.pos + Vector2(2.2, 0.4), float(fd.get("r", 1.0)), int(sim.tick) + Defs.HARVEST_HIT_DELAY_TICKS, float(fd.get("dur", 0.5)))
	if d.has("tools"):                                   # fixture only: {"own": ["pitchfork", ...], "equip": {"harvest": "pitchfork", "pickup": "rake"}} puts owned/equipped tools in place (no payment)
		var tl: Dictionary = d["tools"]
		for tid in tl.get("own", []):
			if Defs.TOOLS.any(func(t: Dictionary) -> bool: return t["id"] == tid):
				sim.owned[String(tid)] = true
		for slot in tl.get("equip", {}):
			sim.equipped[String(slot)] = String(tl["equip"][slot])
		sim._apply_levels()
	if d.get("recovery_files", false):                   # fixture only: leaves a stand-in for every OTHER recovery generation next to the save
		for suffix in [".legacy.bak", ".tmp", ".erased"]:
			var rf := FileAccess.open(save_path + suffix, FileAccess.WRITE)
			rf.store_string("{\"schema\": 9, \"fixture_stand_in\": true}")
			rf.close()
	if d.get("pending_save", false):                     # fixture only: an autosave is due right now (the next frame would write)
		_save_t = Defs.AUTOSAVE_SECONDS
	if d.has("auto"):
		sim.set_auto_work(bool(d["auto"]))          # fixture only: a quiet world for suites that test something else
	if d.has("interp"):
		view.interpolate = bool(d["interp"])
	if d.has("mute"):
		var au: Node = _audio()
		if au != null:
			au.set_muted(bool(d["mute"]))
	if d.has("pos") and d["pos"] != null:
		sim.pos = Vector2(float(d["pos"][0]), float(d["pos"][1]))
		sim.prev_pos = sim.pos
	if d.has("move") and d["move"] != null:
		_dev_move = Vector2(float(d["move"][0]), float(d["move"][1]))
	else:
		_dev_move = null


func Stats_index(id: String) -> int:
	for i in Defs.UPGRADES.size():
		if Defs.UPGRADES[i]["id"] == id:
			return i
	return -1


## A dev event: `near` takes its place, uid and variant from the plant nearest the
## player; `at_player` and `pos` give a place.
func _resolve_event(e: Dictionary) -> Dictionary:
	var out: Dictionary = e.duplicate()
	if e.get("near", false):
		var near: Array = sim.world.plants_near(sim.area, sim.pos, 5.0)
		if not near.is_empty():
			out["pos"] = near[0]["pos"]
			out["uid"] = near[0]["uid"]
			out["variant"] = near[0]["variant"]
	elif e.get("at_player", false):
		out["pos"] = sim.pos
	elif e.has("pos"):
		out["pos"] = Vector2(float(e["pos"][0]), float(e["pos"][1]))
	return out


## n random events around the player in one frame, to prove the budgets hold.
func _stress(n: int) -> void:
	_dev_rng.seed = 99
	var near: Array = sim.world.plants_near(sim.area, sim.pos, 6.0)
	var kinds: Array = ["hit", "drop", "pickup", "sale", "step", "swing"]
	for i in n:
		var k: String = kinds[_dev_rng.randi() % kinds.size()]
		var ev := {"t": k, "pos": sim.pos + Vector2(_dev_rng.randf_range(-6.0, 6.0), _dev_rng.randf_range(-6.0, 6.0)), "n": 1, "text": "$1"}
		if k == "hit" and not near.is_empty():
			var p: Dictionary = near[_dev_rng.randi() % near.size()]
			ev["pos"] = p["pos"]
			ev["uid"] = p["uid"]
			ev["variant"] = p["variant"]
		sim.emit(ev)


func _percentile(sorted: Array, q: float) -> float:
	if sorted.is_empty():
		return 0.0
	return float(sorted[mini(sorted.size() - 1, int(float(sorted.size()) * q))])


func _user_files() -> Array:
	var out: Array = []
	var dir := DirAccess.open("user://")
	if dir != null:
		for f in dir.get_files():
			out.append(f)
	return out


func _audio_stats() -> Dictionary:
	var a: Node = _audio()
	if a == null:
		return {}
	return {"unlocked": a.unlocked, "started": a.started, "muted": a.muted, "volume": a.volume, "active": a.active(), "plays": a.plays, "rejected": a.rejected, "pool": a.POOL, "buses": AudioServer.bus_count}


func _frame_stats() -> Dictionary:
	var arr: Array = Array(_frame_ms)
	arr.sort()
	return {"n": arr.size(), "p50": _percentile(arr, 0.5), "p95": _percentile(arr, 0.95), "max": float(arr[arr.size() - 1]) if arr.size() > 0 else 0.0}


func _publish() -> void:
	# Nobody reads the snapshot in an ordinary session, so an ordinary session does not build or hand over a ~10 KB string
	# ten times a second: the observation API is published only when the page asked for it (?debug=... or ?qa=fixture).
	if not (dbg.telemetry or fixture_mode):
		return
	if OS.has_feature("web") and dbg.trace_on:
		dbg.cap_on = bool(JavaScriptBridge.eval("!!window.__qc_cap", true))
		if dbg.cap_on and dbg._win == null:
			dbg._win = JavaScriptBridge.get_interface("window")
		# a test asks for the frame trace by raising window.__qc_trace_req (1 = send, 2 = clear)
		var req: int = int(JavaScriptBridge.eval("window.__qc_trace_req || 0", true))
		if req == 1:
			JavaScriptBridge.eval("window.__qc_trace_data = %s; window.__qc_trace_req = 0;" % JSON.stringify(JSON.stringify({"fields": dbg.TRACE_FIELDS, "rows": dbg.trace})), true)
		elif req == 2:
			dbg.trace.clear()
			JavaScriptBridge.eval("window.__qc_trace_req = 0;", true)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.%s = %s;" % [Defs.BRIDGE, JSON.stringify(JSON.stringify(snapshot()))], true)


# --- URL flags, orientation, debug export ---------------------------------------------------------
## The address the page was opened with. The shared runner tidies the address bar as it
## starts, so the original query is read from the navigation entry, which keeps it.
func _read_url_flags() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("(function(){ const n = performance.getEntriesByType('navigation')[0]; return (n && n.name) || location.href; })()", true))
	return " ".join(OS.get_cmdline_user_args())


func _flag_value(key: String) -> String:
	var q: String = _url_flags
	var i: int = q.find("?")
	if i >= 0:
		q = q.substr(i + 1)
	for part in q.replace("&", " ").replace("--", " ").split(" ", false):
		if part.begins_with(key + "="):
			return part.substr(key.length() + 1)
	return ""


class RotateCard extends Node2D:
	var size: Vector2 = Vector2(960, 540)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.07, 0.06, 1.0))
		var c: Vector2 = size * 0.5 + Vector2(0, -size.y * 0.06)
		var u: float = minf(size.x, size.y) * 0.16
		# a phone turning from upright to sideways
		var up := PackedVector2Array([c + Vector2(-u * 0.5, -u), c + Vector2(u * 0.5, -u), c + Vector2(u * 0.5, u), c + Vector2(-u * 0.5, u), c + Vector2(-u * 0.5, -u)])
		var side := PackedVector2Array([c + Vector2(-u, -u * 0.5), c + Vector2(u, -u * 0.5), c + Vector2(u, u * 0.5), c + Vector2(-u, u * 0.5), c + Vector2(-u, -u * 0.5)])
		draw_polyline(up, Color(0.55, 0.65, 0.6), 3.0)
		draw_polyline(side, Color(1.0, 0.85, 0.3), 6.0)
		draw_arc(c, u * 1.5, deg_to_rad(-70), deg_to_rad(-10), 24, Color(1.0, 0.85, 0.3), 4.0)
		var font: Font = ThemeDB.fallback_font
		var fs: int = int(maxf(20.0, size.x * 0.07))
		draw_string(font, Vector2(0, c.y + u * 2.3), Loc.t("rotate.title"), HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(1, 0.95, 0.8))
		draw_string(font, Vector2(0, c.y + u * 2.3 + fs * 1.3), Loc.t("rotate.sub"), HORIZONTAL_ALIGNMENT_CENTER, size.x, int(fs * 0.6), Color(0.7, 0.8, 0.75))


func _on_locale(_l: String) -> void:
	_rotate.get_child(0).queue_redraw()


func _build_rotate_card() -> void:
	_rotate = CanvasLayer.new()
	_rotate.layer = 100
	var card := RotateCard.new()
	_rotate.add_child(card)
	_rotate.visible = false
	add_child(_rotate)
	_update_portrait()


## Portrait is never gameplay: the world and HUD stay hidden under an opaque card, the
## clock stops banking time, every held input is released, and nothing reaches the HUD
## until the window is wider than tall again.
func _update_portrait() -> void:
	var size: Vector2 = get_viewport_rect().size
	portrait = size.y > size.x
	if portrait != _was_portrait:
		_was_portrait = portrait
		_rotate.visible = portrait
		(_rotate.get_child(0) as Node2D).set("size", size)
		_rotate.get_child(0).queue_redraw()
		if portrait:
			hud.cancel_all()
			dbg.note("portrait_hold")
		else:
			dbg.note("landscape_resume")
			_pacer_rebase()
	elif portrait:
		var card: Node2D = _rotate.get_child(0)
		if card.get("size") != size:
			card.set("size", size)
			card.queue_redraw()


func _export_debug() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(j){ const b = new Blob([j], {type:'application/json'}); const a = document.createElement('a'); a.href = URL.createObjectURL(b); a.download = 'quadrillion-corn-debug.json'; document.body.appendChild(a); a.click(); a.remove(); })(%s)" % JSON.stringify(dbg.export_json()), true)
	else:
		var f := FileAccess.open("user://debug-export.json", FileAccess.WRITE)
		f.store_string(dbg.export_json())


func _log_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		dbg.note("touch_down" if event.pressed else "touch_up", {"index": event.index})
	elif event is InputEventMouseButton:
		dbg.note("mouse_down" if event.pressed else "mouse_up", {"button": event.button_index})
	elif event is InputEventKey and not event.echo:
		dbg.note("key_down" if event.pressed else "key_up", {"key": OS.get_keycode_string(event.keycode)})
