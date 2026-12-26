extends RefCounted
## Scenery that nothing in the rules knows about (#188): trees, bushes, rocks and flowers round a fenced area. It has no footprint --
## World.is_free never reads this list -- so it stands only where nobody can walk, outside the fence. What is behind the area (north and
## west of it) may be tall; what is in front of it (south and east) is low, so it never covers the corn or the farmer.
## The same area always gives the same scenery: a place is a place.

const Defs = preload("res://scripts/Defs.gd")

const TALL := ["deco/tree_red", "deco/tree_yellow", "deco/bush_green", "deco/bush_orange", "deco/tree_yellow", "deco/rock_a", "deco/bush_yellow", "deco/sunflowers"]
const LOW := ["deco/flowers_white", "deco/pebbles", "deco/bush_green", "deco/flowers_yellow", "deco/rock_b", "deco/flowers_pink", "deco/bush_berries", "deco/sunflowers"]
const STEP := 4.5                   # about one thing every so many units along the fence
const NEAR := 2.2                   # the closest to the fence (a gate post, a leaf that swings out)
const DEPTH := 3.0
const MAX_PER_EDGE := 12            # a large farm is not a forest: every item is drawn


static func of(area: String, bounds: Rect2) -> Array:
	var out: Array = []
	var a: Dictionary = Defs.AREAS[area]
	if not a["enclosed"]:
		return out
	var seed_i: int = area.hash()
	for e in 4:                       # north, east, south, west
		var along: float = bounds.size.x if e % 2 == 0 else bounds.size.y
		var n: int = mini(int(along / STEP), MAX_PER_EDGE)
		var tall: bool = e == 0 or e == 3
		for k in n:
			var h: int = _mix(seed_i + e * 1009 + k * 7919)
			var t: float = (float(k) + 0.2 + 0.6 * float(h % 97) / 97.0) / float(n) * along
			var d: float = NEAR + DEPTH * float((h / 97) % 89) / 89.0
			var p: Vector2
			match e:
				0: p = Vector2(bounds.position.x + t, bounds.position.y - d)
				1: p = Vector2(bounds.end.x + d, bounds.position.y + t)
				2: p = Vector2(bounds.position.x + t, bounds.end.y + d)
				_: p = Vector2(bounds.position.x - d, bounds.position.y + t)
			if _blocked(area, a, bounds, p):
				continue
			var list: Array = TALL if tall else LOW
			out.append({"sprite": list[(h / 8633) % list.size()], "pos": p})
	return out


## Not in the way out of a gate, and not on top of the supplied trees and houses.
static func _blocked(area: String, a: Dictionary, bounds: Rect2, p: Vector2) -> bool:
	if a.has("gate") and a["gate"]["edge"] == "north":
		var x: float = p.x - bounds.position.x
		if p.y < bounds.position.y and x > float(a["gate"]["from"]) - 2.0 and x < float(a["gate"]["to"]) + 2.0:
			return true
	for pr: Dictionary in Defs.PROPS:
		if pr.get("area", area) == area and (pr["pos"] as Vector2).distance_to(p) < 5.0:
			return true
	return false


static func _mix(v: int) -> int:
	var h: int = v & 0x7fffffff
	h = ((h ^ (h >> 15)) * 0x2c1b3c6d) & 0x7fffffff
	h = ((h ^ (h >> 12)) * 0x297a2d39) & 0x7fffffff
	return h ^ (h >> 15)
