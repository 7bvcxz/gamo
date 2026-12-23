extends Node2D
## The shape of a game Studio did not fit before Step 29: the body moves in the physics step, every rule runs in _process(delta),
## a held key is a verb, a press draws a number from the global generator (randomize() at the start, as games do), and _draw runs
## every frame and draws from that generator too.

var given := 0.0          # the sum of the frame deltas: its only clock
var frames := 0
var x := 0.0
var held := false
var held_from := -1       # the frame in which the rule first saw the key down
var score := 0.0
var luck: Array = []
var painted := 0
## IDLE_FIXTURE_RULES=physics: the same rules in the physics step instead, so that what must hold for both shapes is tried on both.
var by_physics := OS.get_environment("IDLE_FIXTURE_RULES") == "physics"

func _ready() -> void:
	randomize()

func _physics_process(delta: float) -> void:
	if Input.is_action_pressed("go"):
		x += 60.0 * delta
	if by_physics:
		_rules(delta)

func _process(delta: float) -> void:
	if not by_physics:
		_rules(delta)

func _rules(delta: float) -> void:
	given += delta
	frames += 1
	if held:
		if held_from < 0:
			held_from = frames
		score += x * delta
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_Z:
		held = event.pressed
		if event.pressed:
			luck.append(randi() % 100000)

func _draw() -> void:
	painted += 1
	draw_circle(Vector2(100.0 + x + randf(), 100.0), 8.0, Color.WHITE)
