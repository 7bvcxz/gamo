extends RefCounted
## The harvest robot (#275): one, on wheels, knee-high. It drives to the field it was sent to, cuts there what stands nearest to it, carries what its
## crate holds back to the machine and pours it in, and goes again. It is told a field and nothing else.
## It works under the same rules as the player: a plant it cuts falls by the field's own count, its corn is in its crate and nowhere else until the
## machine has it, and it goes where there is a way on the ground. It opens no gate, finds out no gift, sells nothing.
## It is no solid: the player can step over it, so it can shut nobody in. It waits a moment when the player stands before it.
##
## Where it is, is one of two things. On the road: `route` and `along`, a place on the tree of ways from the machine's intake (data/robot_ways.json,
## tools/build_robot_ways.gd), worked out once for this world. In a field: `cell`, one of the field's cut cells or the open ground beside it, and
## `path`, the places it still has to go to; those are found when they are needed, on a table of that one field.
## All of it is saved but the table and the ways, which follow from the data and the corn.
const Field := preload("res://src/field.gd")
const DT := 1.0 / 60.0
const STATES: Array[String] = ["shed", "road", "field"]
const ROUND := 5                           # cells about the place it cut last in which the next plant is looked for before the whole field is
const NEAR_BY := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
const TRIES := 6                           # far plants that are tried in one tick when none is near
const LEFT_FOR := 3600                     # ticks for which a field is left alone whose last plants it cannot get to

var state := "shed"
var at := Vector2.ZERO                     # metres
var yaw := 0.0                             # 0 looks to -z, as the player's
var cargo := 0                             # corn in its crate
var work := ""                             # the field it works in; "": none
var rests := false                        # the player told it to stand still
var route := "shed"                        # the way it is on: a field's id, or "shed"
var along := 0.0                           # metres from the intake on that way
var cell := -1                             # in a field: the cell it is on, or was on last
var path: Array = []                       # and those it still has to go to
var aim := -1                              # the plant it is going for
var ready := 0                             # the tick from which it can cut, or pour, or look for work again
var yields := 0                            # ticks it has waited for the player in its way
var cut := 0                               # plants it cut, corn it brought, times it brought some, and metres it drove: for the page and for Studio
var brought := 0
var trips := 0
var driven := 0.0
var shut: Dictionary = {}                 # field -> the tick until which it is left alone
var waits := false                         # the machine has enough to do: it stands before it with its corn
var moved := 0.0                           # metres of this tick, for the wheels. Not saved
const SAVED: Array[String] = ["state", "at", "yaw", "cargo", "work", "rests", "route", "along", "cell", "path", "aim", "ready", "yields", "cut", "brought", "trips", "driven", "waits", "shut"]

var _ways: Dictionary = {}                 # route -> {at: the places from the intake on, far: metres to each}
var _table: AStarGrid2D = null             # the cells of one field and round it
var _of := ""                              # which field's
var _box := Rect2i()

## In its shed, new.
func begin(r: RefCounted) -> void:
	state = "shed"
	route = "shed"
	along = length(r, "shed")
	at = place(r, "shed", along)
	yaw = 0.0
	cargo = 0
	work = ""
	rests = false
	cell = -1
	path = []
	aim = -1
	ready = 0
	yields = 0
	cut = 0
	brought = 0
	trips = 0
	driven = 0.0
	shut = {}
	waits = false
	moved = 0.0
	_ways = {}
	_table = null
	_of = ""

# ---- the ways ------------------------------------------------------------------------------------------------------------------

## A way from the intake to its end: its places and how far along it each is.
func way(r: RefCounted, id: String) -> Dictionary:
	if _ways.has(id):
		return _ways[id]
	var tree: Dictionary = r.data["robot_ways"]
	if not tree["to"].has(id):
		return {"at": [], "far": []}
	var chain: Array = []
	var p := int(tree["to"][id])
	while p >= 0:
		chain.push_front(p)
		p = int(tree["pieces"][p]["after"])
	var all: Array = []
	for i: int in chain:
		for q: Array in tree["pieces"][i]["at"]:
			var here: Vector2 = Vector2(float(q[0]), float(q[1])) * r.field.cell * 0.5
			if all.is_empty() or all.back() != here:
				all.append(here)
	var far: Array = [0.0]
	for i in range(1, all.size()):
		far.append(far[i - 1] + (all[i] as Vector2).distance_to(all[i - 1]))
	_ways[id] = {"at": all, "far": far}
	return _ways[id]

func length(r: RefCounted, id: String) -> float:
	var w := way(r, id)
	return w["far"].back() if not w["far"].is_empty() else 0.0

func place(r: RefCounted, id: String, metres: float) -> Vector2:
	var w := way(r, id)
	for i in range(1, w["at"].size()):
		if metres <= w["far"][i]:
			return (w["at"][i - 1] as Vector2).lerp(w["at"][i], (metres - w["far"][i - 1]) / maxf(0.0001, w["far"][i] - w["far"][i - 1]))
	return w["at"].back() if not w["at"].is_empty() else Vector2.ZERO

## How far two ways from the intake are one.
func shared(r: RefCounted, a: String, b: String) -> float:
	if a == b:
		return length(r, a)
	var one := way(r, a)
	var two := way(r, b)
	var out := 0.0
	for i in mini(one["at"].size(), two["at"].size()):
		if one["at"][i] != two["at"][i]:
			break
		out = one["far"][i]
	return out

# ---- what it is told -------------------------------------------------------------------------------------------------------------

## Whether it can be sent to a field: one whose gift the player has found out, in a region that is open, with corn that stands, and a way to it.
func can_work(r: RefCounted, k: int) -> bool:
	return k >= 0 and r.known(k) and not r.cleared(k) and not r.penned() and r.unlocked(r.plan.region_at(r.field.cells_of(k)[0])) and r.data["robot_ways"]["to"].has(r.field.clusters[k]["id"])

func send(r: RefCounted, id: String) -> void:
	work = id
	shut.erase(id)
	rests = false
	waits = false
	ready = mini(ready, r.tick)
	if state != "field" or route != id:
		aim = -1

## The field nearest to the machine that it can work in, or "".
func nearest(r: RefCounted) -> String:
	var best := ""
	for k in r.field.clusters.size():
		var id: String = r.field.clusters[k]["id"]
		if can_work(r, k) and r.tick >= int(shut.get(id, 0)) and (best == "" or length(r, id) < length(r, best)):
			best = id
	return best

## What it is doing, in a word: for the page, the lamp on its head and Studio.
func doing(r: RefCounted) -> String:
	if rests:
		return "rests"
	if state == "shed":
		return "idle"
	if waits:
		return "waits"
	if state == "field":
		return "cuts" if not _leaves(r) else ("carries" if cargo > 0 else "goes")
	return "carries" if _full(r) or (cargo > 0 and work == "") else ("goes" if work != "" else "home")

# ---- a tick ----------------------------------------------------------------------------------------------------------------------

func step(r: RefCounted) -> void:
	moved = 0.0
	if rests:
		return
	if work != "" and not can_work(r, _k(r, work)):      # it is done: the next one, by itself
		work = ""
	if work == "" and (state != "shed" or r.tick >= ready):
		work = nearest(r)
		if work == "" and state == "shed":          # nothing it knows of: it looks up twice a second
			ready = r.tick + 30
	match state:
		"shed":
			if work != "" or cargo > 0:
				state = "road"
		"road":
			_on_the_road(r)
		"field":
			_in_the_field(r)

func _k(r: RefCounted, id: String) -> int:
	return r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)

func _full(r: RefCounted) -> bool:
	return cargo >= r.value("robot.carry")

## In a field: whether it is on its way out of it.
func _leaves(r: RefCounted) -> bool:
	return _full(r) or work != route

func _on_the_road(r: RefCounted) -> void:
	var batch: int = r.value("machine.corn")
	var pours := _full(r) or (cargo > 0 and work == "")      # with nothing left to cut it brings what it has: else the last few corn would never be popped
	var to := route if pours else (work if work != "" else "shed")
	var goal := 0.0 if pours else length(r, to)
	if to != route:                                # onto the other way where the two part, or back to there
		var fork := shared(r, route, to)
		if along <= fork + 0.001:
			route = to
		else:
			goal = fork
	if not _along_to(r, goal):
		return
	if pours and along <= 0.0:
		_pour(r, batch)
	elif not pours and route == to and to == "shed":
		if _faces(r, Vector2(0, -1)):               # it stands with its face to the door
			state = "shed"
			ready = r.tick + 30
	elif not pours and route == to and to == work:
		state = "field"
		cell = r.field.at(at)
		path = []
		aim = -1

## Before the machine: what makes whole batches goes in, and with no more to cut all of it, unless so much waits in it already that it could not start on it soon.
func _pour(r: RefCounted, batch: int) -> void:
	var b: Dictionary = r.data["machine"]
	if not _faces(r, Vector2(float(b["x"]), float(b["z"])) - at):
		ready = r.tick + r.value("robot.pour_ticks")
		return
	waits = r.hopper >= int(r.data["robot"]["queue"])
	if waits or r.tick < ready:
		return
	var whole := cargo / batch * batch if work != "" else cargo
	cargo -= whole
	brought += whole
	trips += 1
	r.robot_pours(whole)

func _in_the_field(r: RefCounted) -> void:
	_look_up(r)
	if _leaves(r):
		aim = -1
		var door: int = r.field.at(way(r, route)["at"].back())
		if cell == door and path.is_empty():
			along = length(r, route)
			if _to(r, place(r, route, along)):
				state = "road"
			return
		if path.is_empty() or path.back() != door:
			path = _way_to(r, door)
			if path.is_empty():                     # it cannot be: what it came by is still open. Then set down where the field is entered, with what it has
				_set_down(r)
				return
		_on_the_path(r)
		return
	if aim >= 0 and not r.strikeable(aim):          # somebody was quicker
		aim = -1
	if aim < 0:
		if r.tick < ready:
			return
		if not _next(r):                            # what is left stands where it cannot get to: another field, and this one again later
			shut[work] = r.tick + LEFT_FOR
			work = nearest(r)
			return
	if not path.is_empty():
		_on_the_path(r)
		return
	if _faces(r, r.field.centre(aim) - at) and r.tick >= ready:
		if r.robot_strikes(aim):
			cargo += 1
			cut += 1
			aim = -1
		ready = r.tick + r.value("robot.ticks")

# ---- in a field ------------------------------------------------------------------------------------------------------------------

func _point(r: RefCounted, id: int) -> Vector2i:
	return Vector2i(id % r.field.grid, id / r.field.grid)

## The table of the field it is in: a cell is shut where corn of any field stands, where nobody walks and where something solid is. Corn only ever
## falls, so what is open stays open; whoever fells a plant, its cell is open from then on (fell).
func _look_up(r: RefCounted) -> void:
	if _of == route and _table != null:
		return
	_of = route
	var f: RefCounted = r.field
	var b: Array = f.clusters[_k(r, route)]["box"]
	_box = Rect2i(int(b[0]) - 3, int(b[1]) - 3, int(b[2]) - int(b[0]) + 7, int(b[3]) - int(b[1]) + 7).intersection(Rect2i(0, 0, f.grid, f.grid))
	_table = AStarGrid2D.new()
	_table.region = _box
	_table.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_table.update()
	for z in range(_box.position.y, _box.end.y):
		for x in range(_box.position.x, _box.end.x):
			var id: int = z * f.grid + x
			if f.hp[id] > 0 or not r.plan.walkable(id):
				_table.set_point_solid(Vector2i(x, z))
	var shut := func(solid: Rect2) -> void:
		var g := solid.grow(float(r.data["robot"]["half_m"]) + 0.06)
		var cells := Rect2i(f.column(g.position.x), f.column(g.position.y), 0, 0).expand(Vector2i(f.column(g.end.x) + 1, f.column(g.end.y) + 1)).intersection(_box)
		for z in range(cells.position.y, cells.end.y):
			for x in range(cells.position.x, cells.end.x):
				if g.has_point(f.centre(z * f.grid + x)):
					_table.set_point_solid(Vector2i(x, z))
	for s: Rect2 in r.solids:
		shut.call(s)
	for piece: Dictionary in r.fences:
		if not piece["opening"]:
			shut.call(piece["rect"])

## The corn is not what it was when it looked (a checkpoint of Studio was read): it looks its field up again.
func anew() -> void:
	_table = null

## A plant fell, by whomever.
func fell(r: RefCounted, id: int) -> void:
	if _table != null and _box.has_point(_point(r, id)):
		_table.set_point_solid(_point(r, id), false)

## Whether it can stand on a cell now.
func _open(p: Vector2i) -> bool:
	return _box.has_point(p) and not _table.is_point_solid(p)

## The next plant: the nearest by the way it has to go, and of those the one straight ahead, so that it mows in rows. Looked for in rings about where
## it stands; and when there is none near, over the whole field.
func _next(r: RefCounted) -> bool:
	var g: int = r.field.grid
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var turn := posmod(roundi(atan2(ahead.x, -ahead.y) / (PI * 0.5)), 4)      # which of the four ways it looks
	var dirs: Array = []
	for i in 4:
		dirs.append(NEAR_BY[(turn + [0, 1, 3, 2][i]) % 4])
	for i in 4:
		dirs.append(NEAR_BY[4 + (turn + [0, 3, 1, 2][i]) % 4])
	var start := _point(r, cell)
	var from := {start: start}
	var ring: Array = [start]
	var mine := _k(r, route) + 1
	for far in (ROUND * 2 + 1):
		var after: Array = []
		for p: Vector2i in ring:
			for d: Vector2i in dirs:
				var q := p + d
				var id := q.y * g + q.x
				if _box.has_point(q) and r.field.cluster_of[id] == mine and r.field.hp[id] > 0:
					aim = id
					path = []
					var back := p
					while back != start:
						path.push_front(back.y * g + back.x)
						back = from[back]
					return true
			for d: Vector2i in dirs.slice(0, 4):
				var q := p + d
				if not from.has(q) and maxi(absi(q.x - start.x), absi(q.y - start.y)) <= ROUND and _open(q):
					from[q] = p
					after.append(q)
		ring = after
		if ring.is_empty():
			break
	return _next_far(r, mine)

func _next_far(r: RefCounted, mine: int) -> bool:
	var g: int = r.field.grid
	var tried := {}
	for i in TRIES:
		var best := -1
		var beside := -1
		var least := INF
		for id: int in r.field.cells_of(mine - 1):
			if r.field.hp[id] == 0 or tried.has(id):
				continue
			var d: float = r.field.centre(id).distance_squared_to(at)
			if d >= least:
				continue
			for n: Vector2i in NEAR_BY.slice(0, 4):
				if _open(_point(r, id) + n):
					least = d
					best = id
					beside = id + n.y * g + n.x
					break
		if best < 0:
			return false
		tried[best] = true
		var there := _way_to(r, beside)
		if not there.is_empty() or beside == cell:
			aim = best
			path = there
			return true
	return false

## The cells at which it turns on its way to another cell of the field, or [] where there is none (or it is there).
func _way_to(r: RefCounted, to: int) -> Array:
	if to == cell:
		return []
	var f: RefCounted = r.field
	var a := _point(r, cell)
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
	var side: Vector2 = (q - p).normalized().orthogonal() * (float(r.data["robot"]["half_m"]) / r.field.cell)
	var n := ceili(p.distance_to(q) * 3.0)
	for i in n + 1:
		var m := p.lerp(q, float(i) / n)
		for s: Vector2 in [m, m + side, m - side]:
			var c := Vector2i(roundi(s.x), roundi(s.y))
			if not _box.has_point(c) or _table.is_point_solid(c):
				return false
	return true

func _on_the_path(r: RefCounted) -> void:
	var to: int = path[0]
	if _to(r, r.field.centre(to)):
		cell = to
		path.pop_front()

# ---- moving ----------------------------------------------------------------------------------------------------------------------

## Turns to look one way. True once it does.
func _faces(r: RefCounted, to: Vector2) -> bool:
	if to.length_squared() < 0.0001:
		return true
	var want := atan2(-to.x, -to.y)
	yaw = wrapf(rotate_toward(yaw, want, deg_to_rad(float(r.data["robot"]["turn_dps"])) * DT), -PI, PI)
	return absf(angle_difference(yaw, want)) < 0.05

## How far it gets in this tick towards a place: nothing before it looks there more or less, and nothing for a moment while the player is in its way.
func _stride(r: RefCounted, to: Vector2) -> float:
	_faces(r, to - at)
	var off := absf(angle_difference(yaw, atan2(-(to.x - at.x), -(to.y - at.y))))
	if off > 0.7:
		return 0.0
	var me: Vector2 = r.place() - at
	if me.length() < float(r.data["robot"]["polite_m"]) and me.dot(to - at) > 0.0 and yields < int(r.data["robot"]["polite_ticks"]):
		yields += 1
		return 0.0
	if me.length() >= float(r.data["robot"]["polite_m"]) + 0.3:
		yields = 0
	return r.value("robot.speed_cm") / 100.0 * DT * (1.0 - off)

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

## Along the way it is on, to so many metres from the intake. True once it is there.
func _along_to(r: RefCounted, goal: float) -> bool:
	if absf(along - goal) < 0.0001:
		along = goal
		at = place(r, route, along)
		return true
	var w := way(r, route)
	var next := goal                               # the next bend of it, or the goal if that is nearer
	if goal > along:
		for m: float in w["far"]:
			if m > along + 0.0001:
				next = minf(goal, m)
				break
	else:
		for i in range(w["far"].size() - 1, -1, -1):
			if w["far"][i] < along - 0.0001:
				next = maxf(goal, w["far"][i])
				break
	var by := minf(_stride(r, place(r, route, next)), absf(next - along))
	along = next if by >= absf(next - along) else along + by * signf(next - along)
	at = place(r, route, along)
	_went(by)
	return absf(along - goal) < 0.0001

func _went(by: float) -> void:
	moved = by
	driven += by

# ---- the save --------------------------------------------------------------------------------------------------------------------

func to_save(r: RefCounted) -> Dictionary:
	var out := {"ways": r.data["robot_ways"]["mark"]}
	for k in SAVED:
		out[k] = get(k)
	return out

## Whatever is not as it can be is left as it began. What it carries is kept; where it is, only if it can be there on these ways and in this corn: else
## it is set down where its field is entered, or in its shed.
func from_save(r: RefCounted, s: Dictionary) -> void:
	for k in SAVED:
		if s.has(k):
			set(k, r._like(s[k], get(k)))
	path = path.duplicate()
	cargo = clampi(cargo, 0, r.value("robot.carry"))
	var later := shut
	shut = {}
	for id: String in later:
		if _k(r, id) >= 0 and r._is_number(later[id]):
			shut[id] = mini(int(later[id]), r.tick + LEFT_FOR)
	for k: String in ["cut", "brought", "trips", "yields", "ready"]:
		set(k, maxi(0, get(k)))
	ready = mini(ready, r.tick + 600)
	driven = maxf(0.0, driven) if is_finite(driven) else 0.0
	yaw = wrapf(yaw, -PI, PI) if is_finite(yaw) else 0.0
	if not state in STATES or not at.is_finite() or not is_finite(along):
		state = "road"
		along = -1.0
	if work != "" and _k(r, work) < 0:
		work = ""
	if not r.data["robot_ways"]["to"].has(route):
		route = "shed"
		along = -1.0
	var here: bool = s.get("ways") == r.data["robot_ways"]["mark"] and along >= 0.0 and along <= length(r, route) + 0.001
	if here and state == "field":
		here = _k(r, route) >= 0 and cell >= 0 and cell < r.field.hp.size() and path.all(func(c: Variant) -> bool: return c is int or c is float)
		if here:
			path = path.map(func(c: Variant) -> int: return int(c))
			_table = null
			_look_up(r)
			for c: int in [cell] + path:
				here = here and c >= 0 and c < r.field.hp.size() and _open(_point(r, c))
			here = here and _box.has_point(_point(r, r.field.at(at)))      # anywhere in its field: a straight line there may be a hundred cells long, and may touch the corner of a cell that is shut
	elif here:
		here = at.distance_to(place(r, route, along)) < 0.01
	if aim >= r.field.hp.size():
		aim = -1
	if not here:
		_set_down(r)

## At the end of the way it is on, with what it has.
func _set_down(r: RefCounted) -> void:
	along = length(r, route)
	at = place(r, route, along)
	state = "road" if route != "shed" else "shed"
	path = []
	aim = -1
	cell = -1
	_table = null
