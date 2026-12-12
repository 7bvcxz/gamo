extends SceneTree
const Kit = preload("res://tests/kit.gd")
func _initialize() -> void:
	var k := Kit.new("bad_engine_error")
	k.ok(true, "ran")
	push_error("an engine-level error")
	quit(k.finish())
