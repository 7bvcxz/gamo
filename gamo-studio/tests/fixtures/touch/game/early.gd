extends Node
## What the game hears of its device before its scene is there: in a static variable, in a field, as it is made, and as it enters the tree.
static var in_static := DisplayServer.is_touchscreen_available()
var in_field := DisplayServer.is_touchscreen_available()
var in_init := false
var in_tree := false
func _init() -> void:
	in_init = DisplayServer.is_touchscreen_available()
func _enter_tree() -> void:
	in_tree = DisplayServer.is_touchscreen_available()
func heard() -> Array:
	return [in_static, in_field, in_init, in_tree]
