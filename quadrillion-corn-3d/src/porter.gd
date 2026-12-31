extends "res://src/wheels.gd"
## The delivery robot (#284): the second one. It takes popcorn out of the machine's tray into a bucket of its own, drives it over to the stall, sells it
## there and comes back for more. When the machine has nothing it stands in its place beside it and rests its wheels.
## It works under the player's rules: what it takes is out of the tray and in its bucket and nowhere else, what it sells is paid at the stall's price and
## there only, and it goes where there is a way on the ground, round corn that stands and round whoever stands in its way. In a tick in which both
## could take from the tray the player has been served first (rules.gd step). It knows no gate, no field and no other machine.
## Nothing of where it goes is remembered but the goal, the place there and the cells on its way: a farm that is read goes on from where it stood.
const GOALS: Array[String] = ["home", "tray", "stall"]
const AROUND := 0.95                       # metres round somebody in its way that it drives about, and
const LOOKS_AHEAD := 1.3                   # how far before it it looks for them
const WIDE := 0.72                         # and how far from its own line they are out of it
const TURNS_AT := 24                       # ticks it waits for them before it looks for a way round
const FREE_FOR := 45                       # ticks without anybody after which it waits for the next one anew: who keeps walking before it cannot hold it up for ever

var cargo := 0                             # popcorn in its bucket
var rests := false                         # the player told it to stand still
var goal := "home"                         # where it is going, or is
var spot := 0                              # which of the places there (data: at_tray, at_stall)
var there := true                          # whether it has come
var path: Array = []                       # the cells it still has to pass
var ready := 0                             # the tick from which it has its hands free
var since := 0                             # the tick in which it last got some, or came
var carried := 0                           # popcorn it sold, what that brought, and the times it went: for its page and for Studio
var earned := 0
var trips := 0
var clear := 0                             # ticks for which nobody has been in its way
const SAVED: Array[String] = ["at", "yaw", "cargo", "rests", "goal", "spot", "there", "path", "ready", "since", "yields", "clear", "carried", "earned", "trips", "driven"]

func its() -> String:
	return "porter"

func begin(r: RefCounted) -> void:
	at = r.porter_at()
	yaw = PI                                   # with its face to who comes from the house
	cargo = 0
	rests = false
	_home()
	ready = r.tick + 45                        # (it wakes)
	since = 0
	yields = 0
	clear = 0
	carried = 0
	earned = 0
	trips = 0
	driven = 0.0
	moved = 0.0
	_table = null

func _home() -> void:
	goal = "home"
	spot = 0
	there = true
	path = []

## The places at a goal, each [x, z] in metres.
func _spots(r: RefCounted, of: String) -> Array:
	return [r.data["porter"]["home"]] if of == "home" else r.data["porter"]["at_" + of]

func _place(r: RefCounted) -> Vector2:
	var p: Array = _spots(r, goal)[spot]
	return Vector2(float(p[0]), float(p[1]))

func _room(r: RefCounted) -> int:
	return maxi(0, r.value("porter.carry") - cargo)

## What it is doing, in a word: for the page, the lamp on its head, the ear and Studio.
func doing(r: RefCounted) -> String:
	if rests:
		return "rests"
	if yields > 6 and moved == 0.0:
		return "blocked"
	if not there:
		return {"tray": "goes", "stall": "carries", "home": "home"}[goal]
	if goal == "home":
		return "idle"
	if goal == "stall":
		return "sells"
	return "takes" if r.tick < ready else "waits"

# ---- a tick ----------------------------------------------------------------------------------------------------------------------

func step(r: RefCounted) -> void:
	moved = 0.0
	if rests:
		return
	_look(r)
	if not there:
		_drives(r)
		return
	yields = 0
	var turned := _faces(r, _looks_to(r))
	if not turned or r.tick < ready:
		return
	match goal:
		"home":
			if cargo > 0:                           # (put down here with something in its bucket)
				_go(r, "stall")
			elif r.machine_works():
				_go(r, "tray")
		"tray":
			_at_the_tray(r)
		"stall":
			if cargo > 0:
				var count := cargo
				cargo = 0
				earned += r.porter_sells(count)
				carried += count
				trips += 1
				ready = r.tick + maxi(30, count * r.value("porter.ticks"))
			else:
				_go(r, "tray" if r.machine_works() else "home")

## It takes what is there, as much as goes in. It goes when it is full, when no more is coming, and when for a while nothing came that it got.
func _at_the_tray(r: RefCounted) -> void:
	var takes: int = r.porter_takes(_room(r))
	if takes > 0:
		cargo += takes
		since = r.tick
		ready = r.tick + takes * r.value("porter.ticks")
	elif cargo > 0 and (_room(r) == 0 or not r.machine_works() or r.tick - since >= int(r.data["porter"]["patience"])):
		_go(r, "stall")
	elif cargo == 0 and not r.machine_works():
		_go(r, "home")

## Which way it looks where it stands: to the machine, to the stall, or out from its place.
func _looks_to(r: RefCounted) -> Vector2:
	if goal == "home":
		return Vector2(0, 1)
	var b: Dictionary = r.data["machine" if goal == "tray" else "stall"]
	return Vector2(float(b["x"]), float(b["z"])) - at

# ---- its way ---------------------------------------------------------------------------------------------------------------------

## Its part of the world: between the machine and the stall, and a little about them.
func _look(r: RefCounted) -> void:
	if _table != null:
		return
	var b: Array = r.data["porter"]["box"]
	var a := Vector2i(r.field.column(float(b[0])), r.field.column(float(b[1])))
	_look_over(r, Rect2i(a, Vector2i(r.field.column(float(b[2])), r.field.column(float(b[3]))) - a + Vector2i.ONE))

func _go(r: RefCounted, to: String) -> void:
	goal = to
	there = false
	since = r.tick
	_plan(r, _others(r).filter(func(p: Vector2) -> bool: return p.distance_to(at) < 4.0))

## Who may stand in its way: the player and the other robot.
func _others(r: RefCounted) -> Array:
	return [r.place()] if r.bot == null else [r.place(), r.bot.at]

## The place at its goal that is nearest by the way it has to go, and that way, round whoever is there. Where there is none round them: as if they were not there.
func _plan(r: RefCounted, round_them: Array) -> void:
	var from := _cell(r)
	var shut: Array[Vector2i] = []
	for p: Vector2 in round_them:
		var c := Vector2i(r.field.column(p.x), r.field.column(p.y))
		for z in range(c.y - 2, c.y + 3):
			for x in range(c.x - 2, c.x + 3):
				var q := Vector2i(x, z)
				var id: int = z * r.field.grid + x
				if id != from and _open(q) and r.field.centre(id).distance_to(p) < AROUND:
					_table.set_point_solid(q)
					shut.append(q)
	var best := -1
	var least := INF
	var way: Array = []
	var spots := _spots(r, goal)
	for i in spots.size():
		var s := Vector2(float(spots[i][0]), float(spots[i][1]))
		if round_them.any(func(p: Vector2) -> bool: return p.distance_to(s) < AROUND):
			continue
		var to: int = r.field.at(s)
		var w := _between(r, from, to)
		if w.is_empty() and to != from:
			continue
		var far := at.distance_to(r.field.centre(w[0])) if not w.is_empty() else 0.0
		for k in range(1, w.size()):
			far += r.field.centre(w[k - 1]).distance_to(r.field.centre(w[k]))
		if far < least:
			least = far
			best = i
			way = w
	for q in shut:
		_table.set_point_solid(q, false)
	if best < 0:
		if not round_them.is_empty():
			_plan(r, [])
		else:                                       # no way at all, which no farm has: it is where it would go
			at = r.porter_at()
			_home()
		return
	spot = best
	if not way.is_empty():                          # the last cell is the place itself: it is gone to straight
		way.pop_back()
	path = way

## The cell it is on, or the open one nearest to it.
func _cell(r: RefCounted) -> int:
	var id: int = r.field.at(at)
	var c := _point(r, id)
	if _open(c):
		return id
	var best := id
	var least := INF
	for z in range(c.y - 2, c.y + 3):
		for x in range(c.x - 2, c.x + 3):
			var n: int = z * r.field.grid + x
			if _open(Vector2i(x, z)) and r.field.centre(n).distance_squared_to(at) < least:
				least = r.field.centre(n).distance_squared_to(at)
				best = n
	return best

func _drives(r: RefCounted) -> void:
	if yields == TURNS_AT:                          # they stand there still: round them
		yields += 1
		_plan(r, _others(r).filter(func(p: Vector2) -> bool: return p.distance_to(at) < 4.0))
	if not path.is_empty():
		if _to(r, r.field.centre(path[0])):
			path.pop_front()
	elif _to(r, _place(r)):
		there = true
		since = r.tick
		ready = r.tick + 12

## Somebody stands in the strip it is about to drive over, or in the place it goes to.
func _in_its_way(r: RefCounted, to: Vector2) -> bool:
	var ahead := (to - at).limit_length(LOOKS_AHEAD)
	return _others(r).any(func(p: Vector2) -> bool:
		return (p - at).dot(ahead) > 0.0 and Geometry2D.get_closest_point_to_segment(p, at, at + ahead).distance_to(p) < WIDE)

func _free_again(r: RefCounted, to: Vector2) -> bool:
	if yields == 0:
		return true
	clear = 0 if _in_its_way(r, to) or _others(r).any(func(p: Vector2) -> bool: return p.distance_to(at) <= WIDE) else clear + 1
	return clear >= FREE_FOR

# ---- the save --------------------------------------------------------------------------------------------------------------------

func to_save(_r: RefCounted) -> Dictionary:
	var out := {}
	for k in SAVED:
		out[k] = get(k)
	return out

## Whatever is not as it can be is left as it began. What is in its bucket is kept; where it is, only if it can stand there: else it is in its place.
func from_save(r: RefCounted, s: Dictionary) -> void:
	for k in SAVED:
		if s.has(k):
			set(k, r._like(s[k], get(k)))
	cargo = clampi(cargo, 0, r.value("porter.carry"))
	for k: String in ["carried", "earned", "trips", "yields", "clear", "ready", "since"]:
		set(k, maxi(0, get(k)))
	ready = mini(ready, r.tick + 600)
	since = mini(since, r.tick)
	driven = maxf(0.0, driven) if is_finite(driven) else 0.0
	yaw = wrapf(yaw, -PI, PI) if is_finite(yaw) else PI
	_table = null
	_look(r)
	path = path.duplicate()
	var fits: bool = goal in GOALS and at.is_finite() and Rect2(_box).has_point(Vector2(_point(r, r.field.at(at)))) and _open(_point(r, _cell(r))) \
		and at.distance_to(r.field.centre(_cell(r))) < 1.2 and spot >= 0 and spot < _spots(r, goal if goal in GOALS else "home").size()
	if not fits:
		at = r.porter_at()
		_home()
		return
	if there and at.distance_to(_place(r)) > 0.01:
		there = false
	if not path.all(func(c: Variant) -> bool: return (c is int or c is float) and int(c) >= 0 and int(c) < r.field.hp.size() and _open(_point(r, int(c)))):
		path = []
	path = path.map(func(c: Variant) -> int: return int(c))
	if there:
		path = []
	elif path.is_empty() and not _straight(r, _point(r, _cell(r)), _point(r, r.field.at(_place(r)))):
		_plan(r, [])
