extends Node2D
## A game that lays itself out in calls it puts off, one of which puts off another, as a container's sort does (Momonium's shape). What a
## tick ends with is what the last of them has done; the key of the next tick must meet it. A finger that is dragged moves it by what it moved.
var given := 0.0
var frames := 0
var first := 0
var second := 0
var third := 0
var seen: Array = []
var dragged := Vector2.ZERO
func _process(delta: float) -> void:
	given += delta
	frames += 1
	lay.call_deferred()
func lay() -> void:
	first = frames
	lay_again.call_deferred()
func lay_again() -> void:
	second = frames
	lay_last.call_deferred()
func lay_last() -> void:
	third = frames
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		seen.append([frames, first, second, third])
	if event is InputEventScreenDrag:
		dragged += event.relative
