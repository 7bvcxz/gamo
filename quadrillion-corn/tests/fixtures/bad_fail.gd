extends SceneTree
const Kit = preload("res://tests/kit.gd")
func _initialize() -> void:
	var k := Kit.new("bad_fail")
	k.eq(1 + 1, 3, "arithmetic")
	quit(k.finish())
