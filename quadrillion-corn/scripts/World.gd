extends RefCounted
## The spatial side of the simulation: which plants are where, in chunks that
## exist only while someone is looking, plus the collision the player walks
## against. Pure data (no nodes), so tests and the Sim use it headless.
##
## A chunk is Defs.CHUNK x Defs.CHUNK cells of one area. It is built from AreaGen
## on demand and kept in a small least-recently-used cache. Changes to the world
## (a plant harvested, a drop picked up) are NOT stored here yet: Step 07 adds the
## sparse per-chunk delta; this file only answers "what was planted".

const Defs = preload("res://scripts/Defs.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

var _infos: Dictionary = {}        # area name -> AreaGen.area_info
var _cache: Dictionary = {}        # "area:cx:cy" -> Array of plant dicts
var _lru: Array = []               # keys, oldest first
var chunks_built: int = 0          # how many chunk builds, ever (tests and the benchmark read it)


func _init() -> void:
	for name in Defs.AREAS:
		_infos[name] = AreaGen.area_info(Defs.AREAS[name])


func info(area: String) -> Dictionary:
	return _infos[area]


## World-space rectangle of an area (cells -> units).
func bounds(area: String) -> Rect2:
	var a: Dictionary = Defs.AREAS[area]
	return Rect2(Vector2(a["origin"]) * Defs.CELL, Vector2(a["size"]) * Defs.CELL)


## Plants of one chunk (cx, cy are chunk coordinates local to the area), each
## {"i": id, "uid": stable id, "cell": Vector2i (local), "pos": Vector2 (world),
## "variant": 0..2}.
func chunk(area: String, cx: int, cy: int) -> Array:
	var key: String = "%s:%d:%d" % [area, cx, cy]
	if _cache.has(key):
		_lru.erase(key)
		_lru.append(key)
		return _cache[key]
	var inf: Dictionary = _infos[area]
	var out: Array = []
	var x0: int = cx * Defs.CHUNK
	var y0: int = cy * Defs.CHUNK
	for y in range(maxi(y0, 0), mini(y0 + Defs.CHUNK, int(inf["h"]))):
		for x in range(maxi(x0, 0), mini(x0 + Defs.CHUNK, int(inf["w"]))):
			var i: int = AreaGen.plant_in_cell(inf, x, y)
			if i >= 0:
				out.append({"i": i, "uid": AreaGen.uid(int(inf["id"]), i), "cell": Vector2i(x, y),
					"pos": AreaGen.plant_pos(inf, i), "variant": AreaGen.stable_hash(int(inf["seed"]), i + 77) % 3})
	chunks_built += 1
	_cache[key] = out
	_lru.append(key)
	while _lru.size() > Defs.CHUNK_CACHE:
		_cache.erase(_lru[0])
		_lru.remove_at(0)
	return out


## Chunk coordinate ranges (inclusive) of an area that overlap a world rectangle.
func chunk_range(area: String, rect: Rect2) -> Rect2i:
	var a: Dictionary = Defs.AREAS[area]
	var inf: Dictionary = _infos[area]
	var lx0: int = int(floor(rect.position.x - float(a["origin"].x)))
	var ly0: int = int(floor(rect.position.y - float(a["origin"].y)))
	var lx1: int = int(floor(rect.end.x - float(a["origin"].x)))
	var ly1: int = int(floor(rect.end.y - float(a["origin"].y)))
	lx0 = clampi(lx0, 0, int(inf["w"]) - 1)
	lx1 = clampi(lx1, 0, int(inf["w"]) - 1)
	ly0 = clampi(ly0, 0, int(inf["h"]) - 1)
	ly1 = clampi(ly1, 0, int(inf["h"]) - 1)
	if rect.end.x < float(a["origin"].x) or rect.position.x > float(a["origin"].x + inf["w"]) \
			or rect.end.y < float(a["origin"].y) or rect.position.y > float(a["origin"].y + inf["h"]):
		return Rect2i(0, 0, 0, 0)
	return Rect2i(lx0 / Defs.CHUNK, ly0 / Defs.CHUNK, lx1 / Defs.CHUNK - lx0 / Defs.CHUNK + 1, ly1 / Defs.CHUNK - ly0 / Defs.CHUNK + 1)


## Every plant whose position lies within `radius` of `centre`, nearest first.
## Only the chunks the circle touches are built.
func plants_near(area: String, centre: Vector2, radius: float) -> Array:
	var r := Rect2(centre - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	var cr: Rect2i = chunk_range(area, r)
	var found: Array = []
	var r2: float = radius * radius
	for cy in range(cr.position.y, cr.position.y + cr.size.y):
		for cx in range(cr.position.x, cr.position.x + cr.size.x):
			for p: Dictionary in chunk(area, cx, cy):
				if (p["pos"] as Vector2).distance_squared_to(centre) <= r2:
					found.append(p)
	found.sort_custom(func(a, b): return (a["pos"] as Vector2).distance_squared_to(centre) < (b["pos"] as Vector2).distance_squared_to(centre) or \
		((a["pos"] as Vector2).distance_squared_to(centre) == (b["pos"] as Vector2).distance_squared_to(centre) and a["i"] < b["i"]))
	return found


# --- collision --------------------------------------------------------------------

## Is a disc at `pos` inside the area and clear of every prop footprint?
## Plants are not solid: the player walks among them and cuts them.
func is_free(area: String, pos: Vector2, radius: float) -> bool:
	if Defs.AREAS[area]["enclosed"]:
		var b: Rect2 = bounds(area)
		if pos.x - radius < b.position.x or pos.y - radius < b.position.y or pos.x + radius > b.end.x or pos.y + radius > b.end.y:
			return false
	for p: Dictionary in Defs.PROPS:
		var c: Vector2 = p["pos"]
		var f: Vector2 = p["foot"]
		var dx: float = maxf(absf(pos.x - c.x) - f.x * 0.5, 0.0)
		var dy: float = maxf(absf(pos.y - c.y) - f.y * 0.5, 0.0)
		if dx * dx + dy * dy < radius * radius:
			return false
	return true


## Moves a disc by `delta`, sliding along whatever blocks it (axis by axis).
func slide(area: String, pos: Vector2, delta: Vector2, radius: float) -> Vector2:
	var out: Vector2 = pos
	var tx: Vector2 = Vector2(pos.x + delta.x, pos.y)
	if is_free(area, tx, radius):
		out = tx
	var ty: Vector2 = Vector2(out.x, pos.y + delta.y)
	if is_free(area, ty, radius):
		out = ty
	return out
