extends Node
## Seeded: sets its own process mode to ALWAYS in _ready, so it would tick while Studio's gate pauses
## the tree. The eligibility lint must refuse engine-fixed-step/step for it (CLOCK_CONTRACT §6).
var tick := 0
var focus_held := false
var changing := false
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
func _physics_process(_d: float) -> void:
	tick += 1
