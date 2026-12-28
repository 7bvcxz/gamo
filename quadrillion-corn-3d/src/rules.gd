extends RefCounted
## The rules, with no screen in them. One call of step() is one tick (a sixtieth of a second); what a player does arrives as an intent.
## Everything a rule needs is a variable of this object (and of `field`, the corn), so a save, a test and Studio see the player's game.
##
## Rules here never ask for the time of day, a frame's length or the global random generator. Every number is data (data/rules.json),
## and which of them the owner has confirmed is written in design/DESIGN.md.

const Field := preload("res://src/field.gd")
const TICKS_PER_SECOND := 60
const DT := 1.0 / TICKS_PER_SECOND

## What a player can want in one tick. `move`: x to the right, y forward, at most 1 long. `look`: radians to the left and up.
## `buy`: the name of an upgrade, or "". `tool`: the name of the one to take into the hand, or "".
const NOTHING := {"move": Vector2.ZERO, "look": Vector2.ZERO, "jump": false, "harvest": false, "buy": "", "tool": ""}

var data: Dictionary = {}            # data/rules.json
var field := Field.new()             # the corn
var solids: Array[Rect2] = []        # what never moves out of the way: walls, the machine, the stall

var tick := 0                        # ticks since the run began: the game's one clock
var pos := Vector3.ZERO              # the player's feet
var going := Vector2.ZERO            # metres a second over the ground
var rising := 0.0                    # metres a second upwards
var yaw := 0.0                       # 0 looks to -z, growing to the left
var pitch := 0.0                     # up is positive
var walked := 0.0                    # metres walked: the step of the feet
var ready_at := 0                    # the tick from which the hand can strike again
var struck_at := -1000               # the tick of the last strike
var holding := false                 # whether the player wants to strike in this tick: the hand draws back before the next blow

var corn := 0                        # in the bag
var popcorn := 0                     # in the other bag
var cents := 0                       # money, in hundredths
var hopper := 0                      # corn that waits in the machine for its turn, in whole batches
var popping_until := 0               # the tick what pops in the machine is done; 0: nothing pops
var popping := 0                     # batches that pop together
var tray := 0                        # popcorn that waits in the machine
var harvested := 0                   # plants cut in this run
var sold := 0                        # popcorn sold in this run

var made := 0                        # popcorn made in this run

var tools: Dictionary = {}           # tool -> true, for each that was paid. The hand is not in it: everyone has one
var held := "hand"                   # the tool in the hand
var looked := 0                      # the dearest tool the player has stood before with the money for it, by its price
var qa := false                      # QA access: every tool can be held, none is owned by it. Never in a release (main.gd set_qa), never in the player's save

var owned: Dictionary = {}           # upgrade -> how many times it was bought
var extra: Dictionary = {}           # what they add to a number of the data, by its key ("hand.damage" -> 10). Not saved: it follows from `owned`
var luck := RandomNumberGenerator.new()
var news: Array = []                 # what happened, for the screen and for Studio: {kind, tick, ...}; the last 256
var news_count := 0

func begin(rows: Dictionary, luck_seed: int) -> void:
	data = rows
	field.plant(data["world"], int(data["plant"]["hp"]))
	solids = []
	for w in data["walls"]:
		solids.append(Rect2(float(w["x0"]), float(w["z0"]), float(w["x1"]) - float(w["x0"]), float(w["z1"]) - float(w["z0"])))
	for id in ["machine", "stall"]:
		var b: Dictionary = data[id]
		solids.append(Rect2(float(b["x"]) - float(b["half_x"]), float(b["z"]) - float(b["half_z"]), 2.0 * float(b["half_x"]), 2.0 * float(b["half_z"])))
	for t in data["tools"]:
		if t.has("stand"):
			solids.append(Rect2(stand(t) - Vector2.ONE * float(data["house"]["stand_half"]), Vector2.ONE * 2.0 * float(data["house"]["stand_half"])))
	tick = 0
	pos = Vector3(float(data["spawn"]["x"]), 0.0, float(data["spawn"]["z"]))
	going = Vector2.ZERO
	rising = 0.0
	yaw = deg_to_rad(float(data["spawn"]["yaw_deg"]))
	pitch = 0.0
	walked = 0.0
	ready_at = 0
	struck_at = -1000
	holding = false
	corn = 0
	popcorn = 0
	cents = 0
	hopper = 0
	popping_until = 0
	tray = 0
	harvested = 0
	sold = 0
	made = 0
	popping = 0
	tools = {}
	held = "hand"
	looked = 0
	owned = {}
	extra = {}
	news = []
	news_count = 0
	luck.seed = luck_seed
	_tell("begun", {})

func step(want: Dictionary = NOTHING) -> void:
	tick += 1
	if want["buy"] != "":
		buy(want["buy"])
	if want["tool"] != "":
		hold(want["tool"])
	_turn(want["look"])
	_walk(want["move"])
	_jump(want["jump"])
	var pressed: bool = want["harvest"] and not holding
	holding = want["harvest"]
	_shop(pressed)
	if holding:
		strike()
	_pop()
	_sell()

## A number of the data as it is for this player now: "machine.ticks", "hand.damage", … Every rule that an upgrade may change asks here.
func value(key: String) -> int:
	return int(data[key.get_slice(".", 0)][key.get_slice(".", 1)]) + int(extra.get(key, 0))

# ---- upgrades: money makes a number of the data better, for good ------------------------------------------------------------------

func upgrade(id: String) -> Dictionary:
	for u in data["upgrades"]:
		if u["id"] == id:
			return u
	return {}

func level(id: String) -> int:
	return int(owned.get(id, 0))

## Whether the player has come so far that it is there at all. What is not shown cannot be bought.
func shown(id: String) -> bool:
	var u := upgrade(id)
	if u.is_empty():
		return false
	for n in u["needs"]:
		if level(n) < int(u["needs"][n]):
			return false
	return true

## What the next one costs, in hundredths; -1 when there is no next one.
func price(id: String) -> int:
	var all: Array = upgrade(id).get("cents", [])
	return int(all[level(id)]) if level(id) < all.size() else -1

func can_buy(id: String) -> bool:
	return shown(id) and price(id) >= 0 and cents >= price(id)

func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	var paid := price(id)
	cents -= paid
	owned[id] = level(id) + 1
	_add_up()
	_tell("bought", {"id": id, "level": level(id), "cents": paid})
	return true

func _add_up() -> void:
	extra = {}
	for u in data["upgrades"]:
		for key in u["adds"]:
			for i in level(u["id"]):
				extra[key] = int(extra.get(key, 0)) + int(u["adds"][key][i])

# ---- tools: paid once in the house, for good -----------------------------------------------------------------------------------

func tool(id: String) -> Dictionary:
	for t in data["tools"]:
		if t["id"] == id:
			return t
	return {}

func stand(t: Dictionary) -> Vector2:
	return Vector2(float(t["stand"][0]), float(t["stand"][1]))

func owns(id: String) -> bool:
	return id == "hand" or tools.has(id)

## Whether it can be taken into the hand: it is the player's, or this is a QA run.
func usable(id: String) -> bool:
	return owns(id) or (qa and not tool(id).is_empty())

func hold(id: String) -> bool:
	if id == held or not usable(id):
		return false
	held = id
	ready_at = maxi(ready_at, tick + int(data["house"]["draw_ticks"]))      # nothing is gained by changing in the middle of a blow
	_tell("held", {"id": id})
	return true

## The next usable tool in the order of the slots, or the one before it: for a wheel.
func next_tool(way: int) -> String:
	var all: Array = data["tools"].map(func(t: Dictionary) -> String: return t["id"]).filter(usable)
	return all[posmod(all.find(held) + way, all.size())]

func in_house() -> bool:
	var h: Dictionary = data["house"]
	return Rect2(float(h["x0"]), float(h["z0"]), float(h["x1"]) - float(h["x0"]), float(h["z1"]) - float(h["z0"])).has_point(place())

## The tool whose stand the player is before and looks at, or "".
func offered() -> String:
	var best := ""
	if not in_house():
		return best
	var most := 0.8
	for t in data["tools"]:
		if t.has("stand"):
			var to := stand(t) - place()
			if to.length() <= float(data["house"]["reach_m"]) and to.normalized().dot(ahead()) > most:
				most = to.normalized().dot(ahead())
				best = t["id"]
	return best

## A press before a stand takes what is on it, if there is the money. A button that was already down when the player came there buys nothing.
func _shop(pressed: bool) -> void:
	if not in_house():
		return
	for t in data["tools"]:
		if cents >= int(t["cents"]):
			looked = maxi(looked, int(t["cents"]))
	var id := offered() if pressed else ""
	if id == "" or owns(id):
		return
	var cost := int(tool(id)["cents"])
	if cents < cost:
		_tell("refused", {"id": id, "cents": cost})
		return
	cents -= cost
	tools[id] = true
	_tell("got", {"id": id, "cents": cost})
	hold(id)

## Whether there is a tool in the house that can be paid and has not been looked at since it could.
func tempts() -> bool:
	return data["tools"].any(func(t: Dictionary) -> bool: return not owns(t["id"]) and cents >= int(t["cents"]) and int(t["cents"]) > looked)

# ---- the body ----------------------------------------------------------------------------------------------------------------

func place() -> Vector2:
	return Vector2(pos.x, pos.z)

func ahead() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))

func eye() -> Vector3:
	return pos + Vector3(0.0, float(data["player"]["eye_m"]), 0.0)

func _turn(by: Vector2) -> void:
	yaw = wrapf(yaw + by.x, -PI, PI)
	var most := deg_to_rad(float(data["player"]["pitch_max_deg"]))
	pitch = clampf(pitch + by.y, -most, most)

func _walk(move: Vector2) -> void:
	var p: Dictionary = data["player"]
	var f := ahead()
	var aim_for := (Vector2(-f.y, f.x) * move.x + f * move.y).limit_length(1.0) * float(p["walk_mps"]) * value("player.walk_pct") / 100.0
	going = going.move_toward(aim_for, float(p["accel_mps2"]) * DT)
	if going == Vector2.ZERO:
		return
	var was := place()
	var now := _slide(was, was + going * DT)
	walked += was.distance_to(now)
	going = (now - was) / DT                       # what a wall stopped is gone, or it would push again when the wall is
	pos.x = now.x
	pos.z = now.y

func _jump(wants: bool) -> void:
	var p: Dictionary = data["player"]
	if pos.y <= 0.0 and rising <= 0.0:
		if not wants:
			return
		rising = float(p["jump_mps"])
		_tell("jumped", {})
	rising -= float(p["gravity_mps2"]) * DT
	pos.y += rising * DT
	if pos.y <= 0.0:
		pos.y = 0.0
		rising = 0.0
		_tell("landed", {})

## Where a body that wants to go to `to` ends. Standing corn fills its cell from the ground to the sky: nobody jumps over it, and where it is
## cut the cell is open to its edges. The deepest contact is answered first, so a row of plants is a flat wall and its joints cannot be felt.
func _slide(from: Vector2, to: Vector2) -> Vector2:
	var p := to
	for i in 4:
		var out := _deepest(p)
		if out == Vector2.ZERO:
			return p
		p += out
	if _deepest(p).length() < 0.001:
		return p
	for q: Vector2 in [Vector2(to.x, from.y), Vector2(from.x, to.y)]:
		if _deepest(q) == Vector2.ZERO:
			return q
	return from

## The way out of the thing the body is deepest in, or nothing.
func _deepest(p: Vector2) -> Vector2:
	var r := float(data["player"]["radius_m"])
	var out := Vector2.ZERO
	for cz in range(field.column(p.y - r), field.column(p.y + r) + 1):
		for cx in range(field.column(p.x - r), field.column(p.x + r) + 1):
			if field.blocked(cx, cz):
				out = _deeper(out, p, Rect2((cx - field.grid / 2) * field.cell, (cz - field.grid / 2) * field.cell, field.cell, field.cell), r)
	for s in solids:
		out = _deeper(out, p, s, r)
	return out

func _deeper(out: Vector2, p: Vector2, box: Rect2, r: float) -> Vector2:
	var near := p.clamp(box.position, box.end)
	var away := p - near
	var d := away.length()
	if d >= r:
		return out
	if d < 0.00001:                                # the middle is inside: out by the nearest side
		var sides := [Vector2(box.position.x - r - p.x, 0.0), Vector2(box.end.x + r - p.x, 0.0), Vector2(0.0, box.position.y - r - p.y), Vector2(0.0, box.end.y + r - p.y)]
		sides.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
		return sides[0] if (sides[0] as Vector2).length_squared() > out.length_squared() else out
	return away / d * (r - d) if r - d > out.length() else out

# ---- the hand ----------------------------------------------------------------------------------------------------------------

## The plant a strike would hit first, or -1: the one that is looked at, else the one the body stands against and looks towards. Without the second, who
## walks on with the button held is stopped by a plant half beside the way, and the hand finds nothing to do.
func aimed() -> int:
	var id := sighted(float(data[held]["reach_m"]) if data.has(held) else 0.0)
	return id if id >= 0 else _in_the_way()

## The standing plant that touches the body, or nearly, in front of it; the nearest one.
func _in_the_way() -> int:
	var from := place()
	var most := float(data["player"]["radius_m"]) + float(data["hand"]["touch_m"])
	var high := pos.y + float(data["player"]["eye_m"]) + tan(pitch) * most
	if high < 0.0 or high > float(data["plant"]["height_m"]):      # who looks at the sky or at the own feet strikes nothing
		return -1
	var best := -1
	for cz in range(field.column(from.y - most), field.column(from.y + most) + 1):
		for cx in range(field.column(from.x - most), field.column(from.x + most) + 1):
			if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid or field.hp[cz * field.grid + cx] == 0:
				continue
			var corner := Vector2(cx - field.grid / 2, cz - field.grid / 2) * field.cell
			var to := from.clamp(corner, corner + Vector2.ONE * field.cell) - from
			if to.length() < most and to.normalized().dot(ahead()) > 0.5:
				most = to.length()
				best = cz * field.grid + cx
	return best

## The first standing plant that the line of sight enters within reach, at a height where there is plant, or -1.
func sighted(reach := 0.0) -> int:
	if reach == 0.0:
		reach = float(data["hand"]["reach_m"])
	var dir := ahead()
	var from := place()
	var slope := tan(pitch)
	var high := pos.y + float(data["player"]["eye_m"])
	var tall := float(data["plant"]["height_m"])
	var cx := field.column(from.x)
	var cz := field.column(from.y)
	var sx := 1 if dir.x > 0.0 else -1
	var sz := 1 if dir.y > 0.0 else -1
	var edge := func(c: int, s: int) -> float: return (c - field.grid / 2 + (1 if s > 0 else 0)) * field.cell
	var tx: float = (edge.call(cx, sx) - from.x) / dir.x if absf(dir.x) > 0.000001 else INF
	var tz: float = (edge.call(cz, sz) - from.y) / dir.y if absf(dir.y) > 0.000001 else INF
	var into := 0.0
	while into <= reach:
		var leaves := minf(tx, tz)
		if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid:
			return -1
		if field.hp[cz * field.grid + cx] > 0:
			var a := high + slope * into
			var b := high + slope * leaves
			if minf(a, b) <= tall and maxf(a, b) >= 0.0:
				return cz * field.grid + cx
		if high + slope * leaves < 0.0:            # the ground ends the line of sight
			return -1
		into = leaves
		if tx < tz:
			cx += sx
			tx += field.cell / absf(dir.x)
		else:
			cz += sz
			tz += field.cell / absf(dir.y)
	return -1

## The plants that one use of the held tool strikes now, the one that is aimed at first. Each kind of tool (`act` in the data) has its own way to
## find them; what happens to them is the same for all (strike). A tool whose way is not made yet finds none.
func targets() -> Array:
	match String(tool(held).get("act", "")):
		"blow":
			var id := aimed()
			return [] if id < 0 else [id] + _beside(id, value("hand.targets") - 1)
		"rows":
			var id := aimed()
			return [] if id < 0 else footprint(id, data[held]["rows"]).filter(field.standing)
	return []

## The cells a tool with `rows` covers from the aimed plant on: row after row away from the player, each as many cells wide as the data says, laid
## the way the player looks and not the way the grid lies. A cell is covered when its middle is, so there is no hole in it and no cell twice, and
## never more cells than the rows have: turned askew a few more middles may lie inside, and then the farthest are left out.
func footprint(first: int, rows: Array) -> Array:
	var most := 0
	var wide := 0
	for w in rows:
		most += int(w)
		wide = maxi(wide, int(w))
	var f := ahead()
	var span := ceili(Vector2(rows.size(), wide * 0.5 + 0.5).length())
	var cx := first % field.grid
	var cz := first / field.grid
	var found: Array = []
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			if (dx == 0 and dz == 0) or cx + dx < 0 or cz + dz < 0 or cx + dx >= field.grid or cz + dz >= field.grid:
				continue
			var deep := dx * f.x + dz * f.y                 # in cells, from the aimed plant away from the player
			var side := absf(dz * f.x - dx * f.y)
			var row := floori(deep + 0.5)
			if row >= 0 and row < rows.size() and side <= int(rows[row]) * 0.5:
				found.append([roundi(deep * 1024.0), roundi(side * 1024.0), first + dz * field.grid + dx])
	found.sort()
	return [first] + found.slice(0, most - 1).map(func(c: Array) -> int: return c[2])

## One use of the held tool, if it is ready and something is in reach. With nothing in reach it stays ready: walking up to a plant with the button
## held strikes at the moment it can be reached.
func strike() -> bool:
	if tick < ready_at:
		return false
	var all := targets()
	if all.is_empty():
		return false
	ready_at = tick + value(held + ".cooldown_ticks")
	struck_at = tick
	for id: int in all:
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": held, "yaw": yaw})
	return true

## The one way in which a plant is struck, whatever strikes it. `what` is for the screen: the plant, the first and the number of those struck together.
func _blow(id: int, what: Dictionary) -> void:
	if field.hit(id, value(held + ".damage")):
		corn += 1
		harvested += 1
		_tell("harvested", what)
	else:
		_tell("hit", what)

## The standing plants next to one, those nearest to the player first: what a wider hand takes along.
func _beside(id: int, most: int) -> Array:
	var near: Array = []
	if most <= 0:
		return near
	for dz: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			var other := id + dz * field.grid + dx
			if (dx != 0 or dz != 0) and field.standing(other):
				near.append([place().distance_squared_to(field.centre(other)), other])
	near.sort()
	return near.slice(0, most).map(func(n: Array) -> int: return n[1])

# ---- the hub: nobody presses anything, being there is enough ---------------------------------------------------------------------

func at_building(id: String) -> bool:
	var b: Dictionary = data[id]
	return place().distance_to(Vector2(float(b["x"]), float(b["z"]))) <= float(b["zone_m"])

## The machine works by itself, near or far: a batch at a time, from what waits in it. Whoever comes by puts in every whole batch from the bag (less
## than one stays in the bag) and takes what is done.
func _pop() -> void:
	var batch := value("machine.corn")
	if popping_until != 0 and tick >= popping_until:
		popping_until = 0
		var out := popping * value("machine.popcorn")
		popping = 0
		tray += out
		made += out
		_tell("popped", {"count": out})
	if at_building("machine"):
		if tray > 0:
			popcorn += tray
			_tell("collected", {"count": tray})
			tray = 0
		var whole := corn / batch * batch
		if whole > 0:
			corn -= whole
			hopper += whole
			_tell("loaded", {"corn": whole})
	if popping_until == 0 and hopper >= batch:
		popping = mini(hopper / batch, value("machine.pots"))
		hopper -= popping * batch
		popping_until = tick + value("machine.ticks")
		_tell("popping", {"corn": popping * batch})

func _sell() -> void:
	if popcorn == 0 or not at_building("stall"):
		return
	var paid := popcorn * value("stall.cents")
	cents += paid
	sold += popcorn
	_tell("sold", {"count": popcorn, "cents": paid})
	popcorn = 0

## Where the player is, for the count at the top: "hub", "field" (in one, or with a plant of one in reach) or "outside" (beyond the fields, or on ground
## between them that is nobody's). A field that is only near is not named.
func where() -> String:
	if here() >= 0:
		return "field"
	return "hub" if field.in_hub(data["world"]["hub"], place()) else "outside"

## The cluster the player is in or has a plant of in reach, by its place in field.clusters; -1 in the hub or between fields.
func here() -> int:
	var id := field.at(place())
	if id >= 0 and field.cluster_of[id] != 0:
		return field.cluster_of[id] - 1
	id = aimed()
	return field.cluster_of[id] - 1 if id >= 0 else -1

func _tell(kind: String, what: Dictionary) -> void:
	news_count += 1
	what["kind"] = kind
	what["tick"] = tick
	what["seq"] = news_count
	news.append(what)
	if news.size() > 256:
		news.pop_front()

# ---- the save: every variable that is not data -------------------------------------------------------------------------------

## The variables of a run, by name. A new variable of the rules is added here and is saved: tests/test_rules.gd names the one that is not.
## A save from before it was there keeps what a new game gives it.
const SAVED: Array[String] = ["tick", "pos", "going", "rising", "yaw", "pitch", "walked", "ready_at", "struck_at", "holding", "corn", "popcorn", "cents",
	"hopper", "popping_until", "popping", "tray", "harvested", "sold", "made", "owned", "tools", "held", "looked"]

func to_save() -> Dictionary:
	var out := {"luck_seed": str(luck.seed), "luck_state": str(luck.state), "field_hp": field.hp, "map": field.mark()}
	for k in SAVED:
		out[k] = get(k)
	return out

## Called on a run that has just begun. What the save does not have, or has as another kind of value, stays as it began: it is never half read.
func from_save(s: Dictionary) -> void:
	for k in SAVED:
		if s.has(k):
			set(k, _like(s[k], get(k)))
	var had: Dictionary = owned                    # a save may have an upgrade that is no more, or more of one than there are
	owned = {}
	for u in data["upgrades"]:
		if had.get(u["id"]) is int or had.get(u["id"]) is float:
			owned[u["id"]] = clampi(int(had[u["id"]]), 0, u["cents"].size())
	_add_up()
	var paid: Dictionary = tools
	tools = {}
	for t in data["tools"]:
		if t["id"] != "hand" and paid.get(t["id"]) is bool and paid[t["id"]]:
			tools[t["id"]] = true
	if not usable(held):
		held = "hand"
	if popping_until != 0 and popping == 0:
		popping = 1                                # a save from before there were pots
	if s.get("field_hp") is PackedByteArray and s["field_hp"].size() == field.hp.size():
		_regrow(s["field_hp"])
	if s.get("luck_seed") is String and s.get("luck_state") is String:
		luck.seed = String(s["luck_seed"]).to_int()
		luck.state = String(s["luck_state"]).to_int()

## The corn as it was, and the counts from it: they are never read from a file, so they cannot disagree with the plants.
func _regrow(hp: PackedByteArray) -> void:
	field.hp = hp.duplicate()
	field.cut.fill(0)
	for i in hp.size():
		var c := field.cluster_of[i]
		if c == 0:
			field.hp[i] = 0
		elif hp[i] == 0:
			field.cut[c - 1] += 1

## The saved value where it is of the kind the game has there, else what the game began with. A number is a number: one that was whole when it was
## saved and is a fraction in the game now (or the other way round) is still the player's.
func _like(got: Variant, mine: Variant) -> Variant:
	if got is int and mine is float:
		return float(got)
	if got is float and mine is int:
		return int(got)
	return got if mine == null or typeof(got) == typeof(mine) else mine
