extends Node
## Seeded: the clock is restored to 4200 in _ready (a loaded save). Not a game.
var tick := 0
var focus_held := false
var changing := false
func _ready() -> void:
	tick = 4200
func _physics_process(_d: float) -> void:
	tick += 1
