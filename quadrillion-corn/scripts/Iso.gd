extends RefCounted
## The one pair of world <-> screen transforms. Everything that turns a world
## position into pixels (or back) goes through here, so the ground, the crops,
## the player, the collision queries and the camera cannot disagree.
##
## World: units, x/y on the top-down plane (a grid cell is one unit).
## Screen: game pixels of the 960x540 layout, relative to the world origin.
## The camera numbers come from tools/art/spec.json through the art manifest.

static var _loaded: bool = false
static var ax: Vector2          # screen vector of one world unit along +x
static var ay: Vector2          # ... along +y
static var px_per_unit: float
static var elevation_deg: float
static var yaw_deg: float


static func load_spec() -> void:
	if _loaded:
		return
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/manifest.json"))
	var rt: Dictionary = m["runtime"]
	elevation_deg = float(rt["camera"]["elevation_deg"])
	yaw_deg = float(rt["camera"]["yaw_deg"])
	px_per_unit = float(rt["world"]["px_per_unit"])
	var yaw: float = deg_to_rad(yaw_deg)
	var sn: float = sin(deg_to_rad(elevation_deg))
	ax = Vector2(cos(yaw), sin(yaw) * sn) * px_per_unit
	ay = Vector2(-sin(yaw), cos(yaw) * sn) * px_per_unit
	_loaded = true


static func to_screen(w: Vector2) -> Vector2:
	load_spec()
	return ax * w.x + ay * w.y


static func to_world(s: Vector2) -> Vector2:
	load_spec()
	var det: float = ax.x * ay.y - ay.x * ax.y
	return Vector2((s.x * ay.y - ay.x * s.y) / det, (ax.x * s.y - s.x * ax.y) / det)


## The grid cell a world position is in.
static func cell_of(w: Vector2) -> Vector2i:
	return Vector2i(int(floor(w.x)), int(floor(w.y)))


## The world-space axis-aligned box that covers a screen rectangle (all four
## corners go through the inverse, so a rotated view is covered, not clipped).
static func world_aabb(screen_rect: Rect2) -> Rect2:
	var c: Array = [screen_rect.position, Vector2(screen_rect.end.x, screen_rect.position.y),
		screen_rect.end, Vector2(screen_rect.position.x, screen_rect.end.y)]
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector2 in c:
		var w: Vector2 = to_world(p)
		lo = Vector2(minf(lo.x, w.x), minf(lo.y, w.y))
		hi = Vector2(maxf(hi.x, w.x), maxf(hi.y, w.y))
	return Rect2(lo, hi - lo)
