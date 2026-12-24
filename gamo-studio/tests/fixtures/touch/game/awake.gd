extends Node
## Never stands still: it hears what is pressed while the tree is paused, too.
var heard: Array = []
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		heard.append("touch %d %s" % [e.index, "down" if e.pressed else "up"])
