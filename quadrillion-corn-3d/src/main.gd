extends Node3D
## The screen: hands to the rules, and the rules to a picture. It decides nothing.
## The rules step in _physics_process, sixty times a second, whatever the frame rate. Between two ticks only the eye moves (_process).

const Rules := preload("res://src/rules.gd")
const Save := preload("res://src/save.gd")
const WorldView := preload("res://src/view/world_view.gd")
const Hud := preload("res://src/view/hud.gd")
const SAVE_EVERY := 600                   # ticks between two saves
const TURN_PER_PIXEL := 0.0022            # radians for one pixel of the mouse
const DEAF_AFTER_CATCH := 6               # ticks after the pointer is taken in which its motion is not the hand's
const NO_HAND := 400.0                    # pixels in one event no hand makes: Chromium tells the way to the window's middle as one, some time after

var rules := Rules.new()
var paused := false
var luck_seed := 0                        # 0: each new game draws its own luck. In Studio the adapter names one, so that two runs can be compared
var smooth := true                        # the eye glides between two ticks. In Studio it stands where the tick has it
var view: Node3D = null                   # view/world_view.gd
var hud: Control = null                   # view/hud.gd
var _turned := Vector2.ZERO               # what the mouse has turned since the last tick, in radians
var _holds := false                       # the mouse button is down on the world
var _jumps := false                       # a jump was asked for since the last tick
var _deaf_until := 0                      # the tick from which the mouse turns the head again
var _caught := false                      # the mouse was taken: when it is free again without us, the player pressed Escape

var _on_leave: JavaScriptObject           # the page's own word that it is going away: kept, or it is never called

func _ready() -> void:
	get_tree().auto_accept_quit = false
	if OS.has_feature("web"):
		# a tab that is closed tells the game nothing: the page does, just before
		_on_leave = JavaScriptBridge.create_callback(func(_args: Array) -> void: save())
		JavaScriptBridge.get_interface("window").addEventListener("pagehide", _on_leave)
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _on_leave)
	view = WorldView.new()
	add_child(view)
	var over := CanvasLayer.new()
	add_child(over)
	hud = Hud.new()
	over.add_child(hud)
	hud.build()
	new_game(false)

func save() -> void:
	Save.write(rules.to_save())

## A new run, or the saved one.
func new_game(fresh: bool) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	rules.begin(data, luck_seed if luck_seed != 0 else randi())
	if fresh:
		Save.clear()
	var saved := {} if fresh else Save.read()
	if not saved.is_empty():
		rules.from_save(saved)
	_turned = Vector2.ZERO
	view.build(rules)
	show_now()

## The picture of the rules as they are, whatever they were before.
func show_now() -> void:
	view.resync()
	view.look(1.0, Vector2.ZERO)
	hud.show_tick(rules, paused)

func _physics_process(_delta: float) -> void:
	if _caught and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_caught = false
		set_paused(true)
	if paused:
		return
	rules.step(_want())
	if rules.tick % SAVE_EVERY == 0:
		save()
	view.show_tick()
	hud.show_tick(rules, paused)
	if not smooth:
		_look()

func _process(_delta: float) -> void:
	if smooth and not paused:
		_look()

func _look() -> void:
	view.look(Engine.get_physics_interpolation_fraction() if smooth else 1.0, _turned)
	var to: String = view.wanted()
	hud.point(view.camera, null if to == "" else Vector3(rules.data[to]["x"], 1.6, rules.data[to]["z"]))

## What the hands say in this tick.
func _want() -> Dictionary:
	var keys := Input.get_vector("look_right", "look_left", "look_down", "look_up")
	var out := {
		"move": Input.get_vector("move_left", "move_right", "move_back", "move_forward"),
		"look": _turned + keys * deg_to_rad(float(rules.data["player"]["look_key_dps"])) / Rules.TICKS_PER_SECOND,
		"jump": _jumps or Input.is_action_pressed("jump"),
		"harvest": _holds or Input.is_action_pressed("harvest"),
	}
	_turned = Vector2.ZERO
	_jumps = false
	return out

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if is_node_ready():
			_holds = false
			save()                        # a phone puts the game away and may never bring it back

func _unhandled_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if press != null and press.button_index == MOUSE_BUTTON_LEFT and press.device != InputEvent.DEVICE_ID_EMULATION:
		_holds = press.pressed
		if press.pressed:
			if paused:
				set_paused(false)
			catch_mouse()
	elif motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if rules.tick < _deaf_until or motion.screen_relative.length() > NO_HAND:
			return
		_turned -= motion.screen_relative * TURN_PER_PIXEL
	elif event.is_action_pressed("jump"):
		_jumps = true
	elif event.is_action_pressed("pause"):
		set_paused(not paused)

func catch_mouse() -> void:
	if not smooth or DisplayServer.is_touchscreen_available():
		return                            # Studio's hands have no pointer to catch, and a finger has none either
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_deaf_until = rules.tick + DEAF_AFTER_CATCH
	_caught = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func set_paused(on: bool) -> void:
	paused = on
	if on:
		_holds = false
		_caught = false
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_tick(rules, paused)
