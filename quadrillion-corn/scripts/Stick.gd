extends RefCounted
## The one joystick: pure logic, no drawing, so every rule is a headless test.
## Adapted from Motorio's TouchControls (finger ownership, a synthetic-mouse
## guard, clamping to the screen) with its eight-way snap REMOVED: the stick is
## analog over 360 degrees, because this game has nothing else to do with a thumb.
##
## Output (`vector`) is a screen direction, y down, length 0..1: pushed up the
## player walks up the screen. The dead zone is rescaled away so the first
## millimetre past it is a slow step, not a jump.

const Defs = preload("res://scripts/Defs.gd")

var mode: String = Defs.JOYSTICK_MODE
var zone: Rect2 = Rect2()          # where a thumb may land (view px)
var home: Vector2 = Vector2.ZERO   # the fixed ring's centre
var radius: float = Defs.STICK_RADIUS
var center: Vector2 = Vector2.ZERO # the ring's centre right now
var knob: Vector2 = Vector2.ZERO
var finger: int = -1               # touch index that owns the stick; MOUSE for the mouse; -1 none
var vector: Vector2 = Vector2.ZERO
var last_pos: Vector2 = Vector2.ZERO

const MOUSE := -2


func active() -> bool:
	return finger != -1


## Lay the stick out for a view: the zone is the bottom-right of the screen inside
## the safe margins, the radius is at least `min_radius` (a comfortable thumb in
## CSS px, converted by the caller) and never more than a quarter of the screen.
func layout(view: Vector2, insets: Vector4, min_radius: float) -> void:
	# insets: top, right, bottom, left
	var r: float = maxf(Defs.STICK_RADIUS, min_radius)
	r = minf(r, minf(view.x, view.y) * 0.27)
	radius = r
	var zx: float = view.x * (1.0 - Defs.STICK_ZONE_W)
	var zy: float = view.y * (1.0 - Defs.STICK_ZONE_H)
	zone = Rect2(zx, zy, view.x - insets.y - zx, view.y - insets.z - zy)
	home = Vector2(view.x - insets.y - 14.0 - r - 8.0, view.y - insets.z - 10.0 - r - 8.0)
	if finger == -1:
		center = home
		knob = home
	elif mode == "fixed":
		center = home
		_aim(last_pos)
	else:
		center = _clamp_centre(center)
		_aim(last_pos)


func _clamp_centre(c: Vector2) -> Vector2:
	var lo := zone.position + Vector2(radius, radius)
	var hi := zone.end - Vector2(radius, radius)
	if hi.x < lo.x or hi.y < lo.y:
		return zone.get_center()
	return Vector2(clampf(c.x, lo.x, hi.x), clampf(c.y, lo.y, hi.y))


## A finger (or the mouse) lands. Returns true if the stick takes it.
func press(index: int, pos: Vector2) -> bool:
	if finger != -1:
		return false                 # one hand, one stick: a second finger is not ours
	if not zone.has_point(pos):
		return false
	finger = index
	if mode == "floating":
		center = _clamp_centre(pos)
	else:
		center = home
	_aim(pos)
	return true


func drag(index: int, pos: Vector2) -> bool:
	if index != finger:
		return false
	_aim(pos)
	return true


## Returns true if this finger was the stick's.
func release(index: int) -> bool:
	if index != finger:
		return false
	cancel()
	return true


## Release, cancel, focus loss: the stick lets go and the output is exactly zero.
func cancel() -> void:
	finger = -1
	vector = Vector2.ZERO
	center = home
	knob = home


func _aim(pos: Vector2) -> void:
	last_pos = pos
	var off: Vector2 = pos - center
	var l: float = off.length()
	if l > radius:
		off = off / l * radius
		l = radius
	knob = center + off
	var f: float = l / radius
	if f < Defs.STICK_DEADZONE:
		vector = Vector2.ZERO
	else:
		var mag: float = (f - Defs.STICK_DEADZONE) / (1.0 - Defs.STICK_DEADZONE)
		vector = off / l * mag
