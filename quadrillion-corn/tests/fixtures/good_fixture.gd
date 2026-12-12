extends SceneTree
const Kit = preload("res://tests/kit.gd")
func _initialize() -> void:
	var k := Kit.new("good_fixture")
	k.ok(true, "true is true")
	quit(k.finish())
