extends Node2D
## Thin orchestration: gather input, advance the simulation in fixed steps, hand
## the result to the views. Owns no rules (those are Sim and Defs).
##
## This is the foundation shell: a ground grid, a marker for the player and a
## touch probe, enough to prove the canvas, the clock, the input path and the
## browser bridge. The world, HUD and joystick arrive in Steps 04-05.

const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const ArtCheck = preload("res://scripts/ArtCheck.gd")
const WorldView = preload("res://scripts/WorldView.gd")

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
var _label: Label


func _ready() -> void:
	_last_usec = Time.get_ticks_usec()
	view = WorldView.new()
	add_child(view)
	view.setup(sim)
	# The development marker lives on its own canvas layer: HUD, not world.
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(10, 6)
	_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_label.add_theme_font_size_override("font_size", 14)
	_label.text = "%s  v%s" % [Defs.BUILD_STAGE, ProjectSettings.get_setting("application/config/version")]
	hud.add_child(_label)


func _process(_delta: float) -> void:
	# Wall clock, not `delta`: Godot clamps `delta` to ~0.13 s a frame, which
	# would make the game clock run slow after a stall (AGENTS lessons).
	var now: int = Time.get_ticks_usec()
	_acc += float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	var ticks: int = 0
	while _acc >= Defs.TICK and ticks < Defs.MAX_TICKS_PER_FRAME:
		_acc -= Defs.TICK
		sim.set_move(_dev_move if _dev_move != null else Input.get_vector("move_left", "move_right", "move_up", "move_down"))
		sim.step()
		ticks += 1
	if _acc >= Defs.TICK:
		dropped_ticks += int(_acc / Defs.TICK)
		_acc = fmod(_acc, Defs.TICK)
	frames += 1
	var now_f: int = Time.get_ticks_usec()
	if _last_frame_usec != 0:
		_frame_ms.append(float(now_f - _last_frame_usec) / 1000.0)
		if _frame_ms.size() > 300:
			_frame_ms.remove_at(0)
	_last_frame_usec = now_f
	view.update(_delta, get_viewport_rect().size)
	_poll_dev()
	_publish_t += _delta
	if _publish_t >= 0.1:
		_publish_t = 0.0
		_publish()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		var size: Vector2 = get_viewport_rect().size
		touches += 1
		last_touch = event.position / size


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
		"player": [sim.pos.x, sim.pos.y],
		"camera": [view.camera.centre.x, view.camera.centre.y],
		"occluded": view.occluded,
		"built_items": view.built_items,
		"pending_bands": view._pending.size(),
		"rebuilds": view.rebuilds,
		"chunks_built": sim.world.chunks_built,
		"band_nodes": view.band_nodes,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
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
	}


## Dev bridge (development builds only): the browser tests can ask for the art
## check scene. Not reachable from the game UI.
func _poll_dev() -> void:
	if not (Defs.DEV_BRIDGE and OS.has_feature("web")):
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
	if d.has("pos") and d["pos"] != null:
		sim.pos = Vector2(float(d["pos"][0]), float(d["pos"][1]))
	if d.has("move") and d["move"] != null:
		_dev_move = Vector2(float(d["move"][0]), float(d["move"][1]))
	else:
		_dev_move = null


func _percentile(sorted: Array, q: float) -> float:
	if sorted.is_empty():
		return 0.0
	return float(sorted[mini(sorted.size() - 1, int(float(sorted.size()) * q))])


func _frame_stats() -> Dictionary:
	var arr: Array = Array(_frame_ms)
	arr.sort()
	return {"n": arr.size(), "p50": _percentile(arr, 0.5), "p95": _percentile(arr, 0.95), "max": float(arr[arr.size() - 1]) if arr.size() > 0 else 0.0}


func _publish() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.%s = %s;" % [Defs.BRIDGE, JSON.stringify(JSON.stringify(snapshot()))], true)
