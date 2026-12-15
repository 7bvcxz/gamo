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
## After a tap ends the banner, the rest of that gesture is the banner's too: the twin a touch makes (a mouse press
## emulated from it, or the touch from an emulated mouse) and the releases arrive after the banner has hidden, and
## used to fall through to the game's _unhandled_input (Step 13 delta-3 L1). Swallowed until the frame after the
## gesture's release, and never for more than SWALLOW_MAX_MS.
const SWALLOW_MAX_MS := 2000
var _swallow_until_ms := -1
var _swallow_release_frame := -1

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
	if _swallow_until_ms >= 0 and (Time.get_ticks_msec() >= _swallow_until_ms or (_swallow_release_frame >= 0 and Engine.get_process_frames() > _swallow_release_frame)):
		_swallow_until_ms = -1
		_swallow_release_frame = -1

func _input(event: InputEvent) -> void:
	if _swallow_until_ms < 0 or not (event is InputEventMouseButton or event is InputEventScreenTouch):
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed():
		_swallow_release_frame = Engine.get_process_frames()

## Tap to continue: a press on the banner ends the hold now; the press is the banner's (accepted), not the game's.
func _gui_input(event: InputEvent) -> void:
	if holding and ((event is InputEventMouseButton and (event as InputEventMouseButton).pressed) or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)):
		accept_event()
		_swallow_until_ms = Time.get_ticks_msec() + SWALLOW_MAX_MS
		_swallow_release_frame = -1
		_end("tap")

func _end(by: String) -> void:
	holding = false
	visible = false
	ended_by = by
	hidden_ms = Time.get_ticks_msec()
	hidden_tick = int(main.tick)
	main.banner_done()
