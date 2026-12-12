extends SceneTree
# The real trap: a runtime error ends only the function it happened in, the
# caller carries on, and the file prints PASS and exits 0.
const Kit = preload("res://tests/kit.gd")
func _boom(k) -> void:
	var a: Array = []
	k.ok(a[3] == 0, "never reached")   # SCRIPT ERROR: out of bounds
	k.ok(true, "also never reached")
func _initialize() -> void:
	var k := Kit.new("bad_script_error")
	k.ok(true, "the checks that ran")
	_boom(k)
	quit(k.finish())
