extends Node2D
## A game whose checkpoint is taken at any tick and cannot be put back at some: a screen that nobody can make again (Momonium had several).
var given := 0.0
func _ready() -> void:
	add_child(_pad())
## A square that takes a press, and `cover` lays another over it.
func _pad() -> Control:
	var c := ColorRect.new()
	c.size = Vector2(100, 100)
	return c
func cover() -> void:
	add_child(_pad())
func _process(delta: float) -> void:
	given += delta
