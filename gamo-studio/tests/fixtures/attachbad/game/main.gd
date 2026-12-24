extends Node2D
## A game an adapter does not know how to attach to (Step 30, T-ATTACH-TOLD).
var tick := 0
func _physics_process(_d: float) -> void: tick += 1
