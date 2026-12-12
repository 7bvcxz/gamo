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
var cut: Dictionary = {}           # "area:cx:cy" -> PackedByteArray bitset (1 = cut) | true when the whole chunk is cut
var cut_count: Dictionary = {}     # area -> how many plants are cut
var chunks_built: int = 0          # how many chunk builds, ever (tests and the benchmark read it)


func _init() -> void:
	for name in Defs.AREAS:
		_infos[name] = AreaGen.area_info(Defs.AREAS[name])


func info(area: String) -> Dictionary:
	return _infos[area]


## World-space rectangle of an area (cells -> units).
func bounds(area: String) -> Rect2:
	var a: Dictionary = Defs.AREAS[area]
	# `yard_north`: cells of bare ground between the last row of plants and the north fence
	# (the gate's apron). The plants still live in `size`; the fence and the collision
	# enclose the yard as well.
	var yard: float = float(a.get("yard_north", 0)) * Defs.CELL
	return Rect2(Vector2(a["origin"]) * Defs.CELL - Vector2(0.0, yard), Vector2(a["size"]) * Defs.CELL + Vector2(0.0, yard))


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
					"pos": AreaGen.plant_pos(inf, i), "variant": AreaGen.stable_hash(int(inf["seed"]), i + 77) % 3,
					"cut": is_cut(area, Vector2i(x, y))})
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


# --- what has been done to the plants (sparse) ----------------------------------------------
## Plants are never stored; what happens to them is. A chunk that has seen a cut
## keeps ONE BIT per cell (Defs.CHUNK^2 bits, 8 bytes at 8x8), nothing for a chunk
## that has not, and a chunk whose every plant is cut is compacted to `true`. No
## array of `count` anything exists at any scale.

static func _ckey(area: String, cx: int, cy: int) -> String:
	return "%s:%d:%d" % [area, cx, cy]


func is_cut(area: String, cell: Vector2i) -> bool:
	var key: String = _ckey(area, cell.x / Defs.CHUNK, cell.y / Defs.CHUNK)
	if not cut.has(key):
		return false
	var v: Variant = cut[key]
	if v is bool:
		return true
	var bit: int = (cell.y % Defs.CHUNK) * Defs.CHUNK + (cell.x % Defs.CHUNK)
	return ((v as PackedByteArray)[bit >> 3] >> (bit & 7)) & 1 == 1


## Marks the plant with this id cut. False if it does not exist or already is
## (a plant is cut exactly once).
func cut_plant(area: String, i: int) -> bool:
	var inf: Dictionary = _infos[area]
	if i < 0 or i >= int(inf["count"]):
		return false
	var cell: Vector2i = AreaGen.cell_of_plant(inf, i)
	if is_cut(area, cell):
		return false
	var cx: int = cell.x / Defs.CHUNK
	var cy: int = cell.y / Defs.CHUNK
	var key: String = _ckey(area, cx, cy)
	if not cut.has(key):
		var bytes := PackedByteArray()
		bytes.resize((Defs.CHUNK * Defs.CHUNK + 7) / 8)
		cut[key] = bytes
	var bits: PackedByteArray = cut[key]
	var bit: int = (cell.y % Defs.CHUNK) * Defs.CHUNK + (cell.x % Defs.CHUNK)
	bits[bit >> 3] = bits[bit >> 3] | (1 << (bit & 7))
	cut[key] = bits
	cut_count[area] = int(cut_count.get(area, 0)) + 1
	_cache.erase(key)
	_lru.erase(key)
	_compact(area, cx, cy)
	return true


## Plants a chunk holds (how many the generator put in it).
func chunk_plants(area: String, cx: int, cy: int) -> int:
	var inf: Dictionary = _infos[area]
	var n: int = 0
	for y in range(cy * Defs.CHUNK, mini((cy + 1) * Defs.CHUNK, int(inf["h"]))):
		for x in range(cx * Defs.CHUNK, mini((cx + 1) * Defs.CHUNK, int(inf["w"]))):
			if AreaGen.plant_in_cell(inf, x, y) >= 0:
				n += 1
	return n


func _compact(area: String, cx: int, cy: int) -> void:
	var key: String = _ckey(area, cx, cy)
	var v: Variant = cut[key]
	if v is bool:
		return
	var set_bits: int = 0
	for b: int in (v as PackedByteArray):
		for k in 8:
			set_bits += (b >> k) & 1
	if set_bits >= chunk_plants(area, cx, cy):
		cut[key] = true


## Cut plants in an area, by counting the sparse structure (not a running tally,
## so a loaded save can be checked against it).
func count_cut(area: String) -> int:
	var n: int = 0
	var prefix: String = area + ":"
	for key: String in cut:
		if not key.begins_with(prefix):
			continue
		var parts: PackedStringArray = key.split(":")
		var v: Variant = cut[key]
		if v is bool:
			n += chunk_plants(area, int(parts[1]), int(parts[2]))
		else:
			for b: int in (v as PackedByteArray):
				for k in 8:
					n += (b >> k) & 1
	return n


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
