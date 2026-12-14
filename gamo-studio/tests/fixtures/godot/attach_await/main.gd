extends Node
## Seeded: _ready awaits one frame before its clock starts. It must attach cleanly at clock 0 and
## never tick unobserved.
var tick := 0
var started := false
var focus_held := false
var changing := false
func _ready() -> void:
	await get_tree().process_frame
	started = true
func _physics_process(_d: float) -> void:
	if started:
		tick += 1
