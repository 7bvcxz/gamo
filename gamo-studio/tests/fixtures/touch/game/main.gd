extends Node2D
## A game that asks whether it is on a touch device, once and before anything else, and writes down every pointer event it is given.
var given := 0.0
var touchscreen := false
var seen: Array = []
func _ready() -> void:
	touchscreen = DisplayServer.is_touchscreen_available()
func _process(delta: float) -> void:
	given += delta
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		seen.append("touch %d %s" % [e.index, "down" if e.pressed else "up"])
	elif e is InputEventMouseButton:
		seen.append("%s %s" % ["mouse made of a touch" if e.device == InputEvent.DEVICE_ID_EMULATION else "mouse", "down" if e.pressed else "up"])
