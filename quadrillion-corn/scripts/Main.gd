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
var _art_json: String = ""


func _ready() -> void:
	_last_usec = Time.get_ticks_usec()
	get_viewport().size_changed.connect(queue_redraw)


func _process(_delta: float) -> void:
	# Wall clock, not `delta`: Godot clamps `delta` to ~0.13 s a frame, which
	# would make the game clock run slow after a stall (AGENTS lessons).
	var now: int = Time.get_ticks_usec()
	_acc += float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	var ticks: int = 0
	while _acc >= Defs.TICK and ticks < Defs.MAX_TICKS_PER_FRAME:
		_acc -= Defs.TICK
		sim.set_move(Input.get_vector("move_left", "move_right", "move_up", "move_down"))
		sim.step()
		ticks += 1
	if _acc >= Defs.TICK:
		dropped_ticks += int(_acc / Defs.TICK)
		_acc = fmod(_acc, Defs.TICK)
	frames += 1
	_poll_dev()
	_publish_t += _delta
	if _publish_t >= 0.1:
		_publish_t = 0.0
		_publish()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		var size: Vector2 = get_viewport_rect().size
		touches += 1
		last_touch = event.position / size


func _draw() -> void:
	var size: Vector2 = get_viewport_rect().size
	var step: float = 64.0
	var col := Color(0.25, 0.19, 0.11)
	var x: float = 0.0
	while x <= size.x:
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), col)
		x += step
	var y: float = 0.0
	while y <= size.y:
		draw_line(Vector2(0.0, y), Vector2(size.x, y), col)
		y += step
	var centre: Vector2 = size * 0.5 + sim.pos * step
	draw_circle(centre, 14.0, Color(0.95, 0.78, 0.25))
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(10.0, 22.0), "%s  v%s" % [Defs.BUILD_STAGE, ProjectSettings.get_setting("application/config/version")], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(1.0, 0.85, 0.4))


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
		"version": ProjectSettings.get_setting("application/config/version"),
		"stage": Defs.BUILD_STAGE,
		"art": art != null,
	}


## Dev bridge (development builds only): the browser tests can ask for the art
## check scene. Not reachable from the game UI.
func _poll_dev() -> void:
	if not (Defs.DEV_BRIDGE and OS.has_feature("web")):
		return
	var raw: Variant = JavaScriptBridge.eval("window.__qc_art || ''", true)
	var json: String = str(raw)
	if json == _art_json:
		return
	_art_json = json
	if json == "":
		if art != null:
			art.queue_free()
			art = null
		return
	if art == null:
		art = ArtCheck.new()
		add_child(art)
	art.apply(JSON.parse_string(json))


func _publish() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.%s = %s;" % [Defs.BRIDGE, JSON.stringify(JSON.stringify(snapshot()))], true)
