extends Label
## A confirmation toast in WALL time (TIME_DOMAINS.md: wall-guard). It stays readable for SHOW_MS of
## wall time at any game speed and while game time is paused, so it runs while the tree is paused
## and reads the monotonic wall clock. It never changes game state; the adapter keeps it out of the
## state hash. It records when it was shown and hidden, in wall ms and in game ticks, so a test can
## see the two clocks diverge at 20x (T-CLK-DOMAIN).

const SHOW_MS := 1500

var main: Node
var until_ms := -1
var shown := 0
var last_shown_ms := -1
var last_hidden_ms := -1
var last_shown_tick := -1
var last_hidden_tick := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

func show_toast(message: String) -> void:
	text = message
	visible = true
	shown += 1
	last_shown_ms = Time.get_ticks_msec()
	last_shown_tick = int(main.tick)
	last_hidden_ms = -1
	last_hidden_tick = -1
	until_ms = last_shown_ms + SHOW_MS

func _process(_delta: float) -> void:
	if until_ms >= 0 and Time.get_ticks_msec() >= until_ms:
		visible = false
		until_ms = -1
		last_hidden_ms = Time.get_ticks_msec()
		last_hidden_tick = int(main.tick)
