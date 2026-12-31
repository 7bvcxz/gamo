extends RefCounted
## What drives by itself (#275, #284): where it is, how it turns and drives, that it waits a moment for whoever is in its way, and a table of open cells on
## which it finds its way round corn and whatever is solid. What it drives for is for those that extend it: robot.gd cuts, porter.gd carries and sells.
## Their numbers are data/rules.json's, each under its own name (its).
const DT := 1.0 / 60.0
const NEAR_BY := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]

var at := Vector2.ZERO                     # metres
var yaw := 0.0                             # 0 looks to -z, as the player's
var yields := 0                            # ticks it has waited for somebody in its way
var driven := 0.0                          # metres
var moved := 0.0                           # metres of this tick, for the wheels. Not saved
var _table: AStarGrid2D = null             # the cells about it, and
var _box := Rect2i()                       # which these are

func its() -> String:
	return "robot"

func _number(r: RefCounted, what: String) -> float:
	return float(r.data[its()][what])

# ---- the cells -------------------------------------------------------------------------------------------------------------------

func _point(r: RefCounted, id: int) -> Vector2i:
	return Vector2i(id % r.field.grid, id / r.field.grid)

## A table of these cells: one is shut where corn of any field stands, where nobody walks and where something solid is. Corn only ever falls, so what is
## open stays open; whoever fells a plant, its cell is open from then on (fell).
func _look_over(r: RefCounted, box: Rect2i) -> void:
	var f: RefCounted = r.field
	_box = box.intersection(Rect2i(0, 0, f.grid, f.grid))
	_table = AStarGrid2D.new()
	_table.region = _box
	_table.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_table.update()
	for z in range(_box.position.y, _box.end.y):
		for x in range(_box.position.x, _box.end.x):
			var id: int = z * f.grid + x
			if f.hp[id] > 0 or not r.plan.walkable(id):
				_table.set_point_solid(Vector2i(x, z))
	for s: Rect2 in r.solids:
		_shut(r, s)
	for piece: Dictionary in r.fences:
		if not piece["opening"]:
			_shut(r, piece["rect"])

func _shut(r: RefCounted, solid: Rect2) -> void:
	var f: RefCounted = r.field
	var g := solid.grow(_number(r, "half_m") + 0.06)
	var cells := Rect2i(f.column(g.position.x), f.column(g.position.y), 0, 0).expand(Vector2i(f.column(g.end.x) + 1, f.column(g.end.y) + 1)).intersection(_box)
	for z in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			if g.has_point(f.centre(z * f.grid + x)):
				_table.set_point_solid(Vector2i(x, z))

## The corn is not what it was when it looked (a checkpoint of Studio was read): it looks again.
func anew() -> void:
	_table = null

## A plant fell, by whomever.
func fell(r: RefCounted, id: int) -> void:
	if _table != null and _box.has_point(_point(r, id)):
		_table.set_point_solid(_point(r, id), false)

## Whether it can stand on a cell now.
func _open(p: Vector2i) -> bool:
	return _box.has_point(p) and not _table.is_point_solid(p)

## The cells at which it turns on its way from one to another, or [] where there is no way (or it is there).
func _between(r: RefCounted, from: int, to: int) -> Array:
	if to == from:
		return []
	var f: RefCounted = r.field
	var a := _point(r, from)
	var b := _point(r, to)
	if not _open(a) or not _open(b):
		return []
	var all := _table.get_id_path(a, b)
	var out: Array = []
	var i := 0
	while i < all.size() - 1:
		var best := i + 1
		var shy := mini(all.size(), i + 64)         # the first of them that is known to be out of a straight line, or beyond them all
		var by := 2
		while best + 1 < shy:                       # twice as far each time while it goes, then halfway
			var j := mini(shy - 1, i + by) if by > 0 else (best + shy) / 2
			if _straight(r, all[i], all[j]):
				best = j
				by *= 2
			else:
				shy = j
				by = 0
		out.append(all[best].y * f.grid + all[best].x)
		i = best
	return out

## Whether nothing stands in a straight line between two cells, as wide as it is.
func _straight(r: RefCounted, a: Vector2i, b: Vector2i) -> bool:
	var p := Vector2(a)
	var q := Vector2(b)
	var side: Vector2 = (q - p).normalized().orthogonal() * (_number(r, "half_m") / r.field.cell)
	var n := ceili(p.distance_to(q) * 3.0)
	for i in n + 1:
		var m := p.lerp(q, float(i) / n)
		for s: Vector2 in [m, m + side, m - side]:
			var c := Vector2i(roundi(s.x), roundi(s.y))
			if not _box.has_point(c) or _table.is_point_solid(c):
				return false
	return true

# ---- moving ----------------------------------------------------------------------------------------------------------------------

## Turns to look one way. True once it does.
func _faces(r: RefCounted, to: Vector2) -> bool:
	if to.length_squared() < 0.0001:
		return true
	var want := atan2(-to.x, -to.y)
	yaw = wrapf(rotate_toward(yaw, want, deg_to_rad(_number(r, "turn_dps")) * DT), -PI, PI)
	return absf(angle_difference(yaw, want)) < 0.05

## Whether somebody is in its way to a place.
func _in_its_way(r: RefCounted, to: Vector2) -> bool:
	var me: Vector2 = r.place() - at
	return me.length() < _number(r, "polite_m") and me.dot(to - at) > 0.0

## Whether nobody is any more, and the next one who is will be waited for again.
func _free_again(r: RefCounted, _to_there: Vector2) -> bool:
	return r.place().distance_to(at) >= _number(r, "polite_m") + 0.3

## How far it gets in this tick towards a place: nothing before it looks there more or less, and nothing for a moment while somebody is in its way.
func _stride(r: RefCounted, to: Vector2) -> float:
	_faces(r, to - at)
	var off := absf(angle_difference(yaw, atan2(-(to.x - at.x), -(to.y - at.y))))
	if off > 0.7:
		return 0.0
	if yields < int(_number(r, "polite_ticks")) and _in_its_way(r, to):
		yields += 1
		return 0.0
	if _free_again(r, to):
		yields = 0
	return r.value(its() + ".speed_cm") / 100.0 * DT * (1.0 - off)

## Straight to a place. True once it is there.
func _to(r: RefCounted, to: Vector2) -> bool:
	var left := at.distance_to(to)
	if left < 0.0001:
		at = to
		return true
	var by := minf(_stride(r, to), left)
	at = at.move_toward(to, by)
	_went(by)
	return by >= left

func _went(by: float) -> void:
	moved = by
	driven += by
