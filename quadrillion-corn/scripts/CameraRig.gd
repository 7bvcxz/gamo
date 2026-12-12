extends RefCounted
## The follow camera. Presentation only: it reads where the player is and never
## writes the simulation. The player has no camera controls (design: the camera
## follows by itself); it eases toward the target and is clamped to the area so
## the view never shows beyond it -- or, if the area is smaller than the view on
## an axis, sits centred on it.
##
## Everything is in screen space (game pixels, relative to the view origin).

## Exponential smoothing rate (1/s). Higher = tighter. [draft]
const SMOOTH := 7.0

var centre: Vector2 = Vector2.ZERO


func snap(target: Vector2, view: Vector2, bounds: Rect2) -> void:
	centre = clamp_to(target, view, bounds)


func follow(target: Vector2, dt: float, view: Vector2, bounds: Rect2) -> void:
	var k: float = 1.0 - exp(-SMOOTH * dt)
	centre = clamp_to(centre.lerp(target, k), view, bounds)


static func clamp_to(c: Vector2, view: Vector2, bounds: Rect2) -> Vector2:
	var half: Vector2 = view * 0.5
	var out: Vector2 = c
	if bounds.size.x <= view.x:
		out.x = bounds.position.x + bounds.size.x * 0.5
	else:
		out.x = clampf(c.x, bounds.position.x + half.x, bounds.end.x - half.x)
	if bounds.size.y <= view.y:
		out.y = bounds.position.y + bounds.size.y * 0.5
	else:
		out.y = clampf(c.y, bounds.position.y + half.y, bounds.end.y - half.y)
	return out
