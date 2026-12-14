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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
		holding = false
		visible = false
		hidden_ms = Time.get_ticks_msec()
		hidden_tick = int(main.tick)
		main.banner_done()
