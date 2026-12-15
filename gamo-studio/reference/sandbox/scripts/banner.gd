extends Label
## The level banner: when a level starts after a scene change, the game HOLDS for SHOW_MS of wall
## time while "LEVEL n" is shown (a wall-timed hold: TIME_DOMAINS.md, CLOCK_CONTRACT §3). In play the
## game pauses the tree and this node, which runs while paused, ends the hold on time. Under Studio's
## clock the adapter reports the hold reason "banner" and the scheduler must not run a tick until it
## ends — nothing in the game's own rules stops a tick, so this is the hold Studio has to enforce
## (Step 07 review H-5). It records the game tick at show and hide: they must be equal.

const SHOW_MS := 750

var main: Node
var holding := false
var until_ms := -1
var shown_tick := -1
var hidden_tick := -1
var shown_ms := -1
var hidden_ms := -1
var ended_by := ""                   # "time" (after SHOW_MS) or "tap" (a press on the banner: tap to continue, Step 13 delta N1)
## After a tap ends the banner, the rest of THAT tap is the banner's too: its own pointer's later events (a press
## delivered again, the release) and the twin Godot emulates from it (a mouse press from a touch, a touch from a mouse,
## as the project's emulation settings say). They used to fall through to the game's _unhandled_input (Step 13 delta-3
## L1). Only that pointer: a second finger, or a click on DASH, is the game's (delta-4 N2). Each pointer key ends at its
## own release, never by time, so the same events give the same game at every replay speed (delta-4 N3).
var _swallow := {}                   # pointer key -> true, until that pointer's release

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP     # a press on the banner reaches it (a Label ignores the mouse by default)
	visible = false

func begin(message: String) -> void:
	text = message
	visible = true
	holding = true
	shown_ms = Time.get_ticks_msec()
	shown_tick = int(main.tick)
	until_ms = shown_ms + SHOW_MS

func _process(_delta: float) -> void:
	if holding and Time.get_ticks_msec() >= until_ms:
		_end("time")

## Which pointer an event is: a touch by its finger index, a mouse press by its button; an emulated one apart.
static func pointer_key(event: InputEvent) -> String:
	var emu := "emu" if event.device == InputEvent.DEVICE_ID_EMULATION else "dev"
	if event is InputEventScreenTouch:
		return "touch:%d:%s" % [(event as InputEventScreenTouch).index, emu]
	if event is InputEventMouseButton:
		return "mouse:%d:%s" % [(event as InputEventMouseButton).button_index, emu]
	return ""

func _swallow_tap(event: InputEvent) -> void:
	_swallow.clear()
	_swallow[pointer_key(event)] = true
	# the twin Godot makes of this pointer, when the project emulates one from the other (finger 0 and the left button)
	var real := event.device != InputEvent.DEVICE_ID_EMULATION
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).index == 0 and real and bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)):
		_swallow["mouse:%d:emu" % MOUSE_BUTTON_LEFT] = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if not real:
			_swallow["touch:0:dev"] = true          # the touch this press was emulated from (its own press comes after)
		elif bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)):
			_swallow["touch:0:emu"] = true

func _input(event: InputEvent) -> void:
	if _swallow.is_empty():
		return
	var k := pointer_key(event)
	if k == "" or not _swallow.has(k):
		return                               # another finger, another button: the game's
	get_viewport().set_input_as_handled()
	if not event.is_pressed():
		_swallow.erase(k)

## Tap to continue: a press on the banner ends the hold now; the press is the banner's (accepted), not the game's.
func _gui_input(event: InputEvent) -> void:
	if holding and ((event is InputEventMouseButton and (event as InputEventMouseButton).pressed) or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)):
		accept_event()
		_swallow_tap(event)
		_end("tap")

func _end(by: String) -> void:
	holding = false
	visible = false
	ended_by = by
	hidden_ms = Time.get_ticks_msec()
	hidden_tick = int(main.tick)
	main.banner_done()
