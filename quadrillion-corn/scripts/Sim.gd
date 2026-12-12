extends RefCounted
## The authoritative state of the game. No drawing, no input devices, no nodes:
## a headless test can play a whole session through it.
##
## Commands go in (`set_move`), `step()` advances one fixed tick, events come out
## (`drain_events`), and the views read plain accessors. Nothing outside this
## file writes to it.

const Defs = preload("res://scripts/Defs.gd")
const World = preload("res://scripts/World.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")
const Iso = preload("res://scripts/Iso.gd")
const Num = preload("res://scripts/Num.gd")
const Fmt = preload("res://scripts/Fmt.gd")

var tick: int = 0
var world: World = World.new()
var area: String = "tutorial"
var pos: Vector2 = Vector2.ZERO
## Where the player stood one tick ago. Presentation interpolates between this and
## `pos` (Main passes the fraction of a tick that has elapsed), so a 30 Hz simulation
## moves smoothly on a 60+ Hz display. Never part of a save or of the state hash.
var prev_pos: Vector2 = Vector2.ZERO
## Wall contact, for the debug window: the distance the collision took off the last
## move, and how many moves it has shortened (observation only).
var last_correction: float = 0.0
var corrections: int = 0
var facing_right: bool = true
var walked: float = 0.0   # world units travelled, drives the walk cycle
## Ledger fields the HUD reads. Nothing writes them until Step 08; they exist so the
## HUD binds to the simulation now and not to a stub of its own.
var money: int = 0                      # integer cents
var picked: Dictionary = {}             # area name -> corn picked up from it (credited once)
var carried: int = 0
var capacity: int = Defs.START_CAPACITY
var sold: int = 0                       # corn units sold, ever
var drops: Array = []                   # corn lying on the ground: {id, area, uid, pos}
var next_drop_id: int = 1
var levels: Array = [0, 0, 0, 0, 0, 0, 0, 0]   # one per Defs.UPGRADES entry; prices/effects are Step 11
var _move: Vector2 = Vector2.ZERO
var _events: Array = []
var _since_step: float = 0.0


func _init() -> void:
	enter_area("tutorial")


## Puts the player at an area's start. (Area transitions arrive in Step 13.)
func enter_area(name: String) -> void:
	area = name
	pos = Defs.AREAS[name]["start"]
	prev_pos = pos                # an explicit transition: no interpolation across it
	_move = Vector2.ZERO


## `dir` is a screen direction; its length is the analog strength, clamped to 1
## so a diagonal is never faster than a straight line.
func set_move(dir: Vector2) -> void:
	_move = dir.limit_length(1.0)


func step() -> void:
	tick += 1
	prev_pos = pos
	if _move != Vector2.ZERO:
		# The stick is a SCREEN direction (up = away from the camera) and the speed
		# is constant on screen, so a thumb pushed up and a thumb pushed right
		# cover the same number of pixels per second. The step is turned into world
		# units through the camera's inverse (the world is rotated and squashed).
		Iso.load_spec()
		var step: Vector2 = Iso.to_world(_move * (Defs.PLAYER_SPEED * Iso.px_per_unit * Defs.TICK))
		var before: Vector2 = pos
		pos = world.slide(area, pos, step, Defs.PLAYER_RADIUS)
		var moved: float = pos.distance_to(before)
		last_correction = step.length() - moved
		if last_correction > 0.0005:
			corrections += 1
		walked += moved
		_since_step += moved
		if _since_step >= Defs.FOOTFALL_UNITS:
			_since_step -= Defs.FOOTFALL_UNITS      # keep the remainder: no distance is lost
			emit({"t": "step", "pos": pos})
		if absf(_move.x) > 0.05:
			facing_right = _move.x > 0.0


# --- the ledger: planted -> dropped -> held -> sold ---------------------------------------------
## Each corn is exactly one of: still planted, lying on the ground, in the basket,
## or sold. These are the only operations that move it, each is integer-checked,
## each happens once, and `check_invariants` states what must always be true.
## (WHEN they happen -- the auto-harvest and auto-pickup schedulers -- is Step 08.)

## Cuts plant `i` of the current area: it becomes a stump and one real ear lands on
## the ground. False if there is no such plant or it was already cut.
func cut_plant(i: int) -> bool:
	if not world.cut_plant(area, i):
		return false
	var inf: Dictionary = world.info(area)
	var at: Vector2 = AreaGen.plant_pos(inf, i)
	var uid: int = AreaGen.uid(int(inf["id"]), i)
	# The ear lands beside its plant, but never where the player cannot stand: a plant
	# at the edge of a fenced area would otherwise drop its ear in or behind the fence,
	# and the last corn of an area must always be recoverable (#185). The ear is the same
	# real ear, nothing is created or lost by moving it.
	var b: Rect2 = world.bounds(area)
	var lo: Vector2 = b.position + Vector2(Defs.PLAYER_RADIUS + 0.001, Defs.PLAYER_RADIUS + 0.001)
	var hi: Vector2 = b.end - Vector2(Defs.PLAYER_RADIUS + 0.001, Defs.PLAYER_RADIUS + 0.001)
	var landed := Vector2(clampf(at.x + 0.18, lo.x, hi.x), clampf(at.y + 0.22, lo.y, hi.y))
	drops.append({"id": next_drop_id, "area": area, "uid": uid, "pos": landed})
	next_drop_id += 1
	emit({"t": "drop", "pos": at, "uid": uid})
	return true


## Picks the ear `drop_id` up. False (and the ear stays where it is) if there is no
## such ear or the basket is full: nothing is deleted, nothing teleports.
func pick_up(drop_id: int) -> bool:
	if carried >= capacity:
		return false
	for k in drops.size():
		if int(drops[k]["id"]) == drop_id:
			var d: Dictionary = drops[k]
			drops.remove_at(k)
			carried += 1
			picked[d["area"]] = int(picked.get(d["area"], 0)) + 1   # credited to the area it grew in, once
			emit({"t": "pickup", "pos": d["pos"], "n": 1})
			return true
	return false


## Sells everything carried at `unit_cents` each. Returns the cents earned, or -1
## and changes nothing if the wallet could not hold it.
func sell(unit_cents: int = 100) -> int:
	if carried <= 0:
		return 0
	var value: Dictionary = Num.mul(carried, unit_cents, Defs.MONEY_MAX)
	if not value["ok"]:
		return -1
	var wallet: Dictionary = Num.add(money, int(value["v"]), Defs.MONEY_MAX)
	if not wallet["ok"]:
		return -1
	var total: Dictionary = Num.add(sold, carried, Defs.TOTAL_CORN)
	if not total["ok"]:
		return -1
	money = int(wallet["v"])
	sold = int(total["v"])
	carried = 0
	emit({"t": "sale", "pos": pos, "text": Fmt.money(int(value["v"]))})
	return int(value["v"])


## What must always be true. Empty means consistent. Tests run this after every
## operation and after every load.
func check_invariants() -> Array:
	var bad: Array = []
	if money < 0 or money > Defs.MONEY_MAX:
		bad.append("money %d outside 0..MONEY_MAX" % money)
	if carried < 0 or carried > capacity:
		bad.append("carried %d outside 0..capacity %d" % [carried, capacity])
	if sold < 0 or sold > Defs.TOTAL_CORN:
		bad.append("sold %d outside 0..TOTAL_CORN" % sold)
	var cut_total: int = 0
	var picked_total: int = 0
	for name in Defs.AREAS:
		var n_cut: int = world.count_cut(name)
		cut_total += n_cut
		if n_cut != int(world.cut_count.get(name, 0)):
			bad.append("%s: cut tally %d != structure %d" % [name, int(world.cut_count.get(name, 0)), n_cut])
		if n_cut > int(Defs.AREAS[name]["count"]):
			bad.append("%s: more plants cut (%d) than were planted" % [name, n_cut])
		var p: int = int(picked.get(name, 0))
		picked_total += p
		if p > n_cut:
			bad.append("%s: picked %d > cut %d" % [name, p, n_cut])
	if cut_total != drops.size() + carried + sold:
		bad.append("conservation: cut %d != on ground %d + carried %d + sold %d" % [cut_total, drops.size(), carried, sold])
	if picked_total != carried + sold:
		bad.append("conservation: picked %d != carried %d + sold %d" % [picked_total, carried, sold])
	var ids := {}
	for d: Dictionary in drops:
		if ids.has(d["id"]):
			bad.append("duplicate drop id %d" % d["id"])
		ids[d["id"]] = true
		if not Defs.AREAS.has(d["area"]):
			bad.append("drop %d in unknown area" % d["id"])
	return bad


## Takes over every piece of state from `other` (a loaded save or a fresh game) while
## this object stays the one everybody already holds.
func adopt(other: Object) -> void:
	tick = other.tick
	world = other.world
	area = other.area
	pos = other.pos
	prev_pos = pos                # load/reset is a discontinuity, never smoothed
	_move = Vector2.ZERO
	facing_right = other.facing_right
	walked = other.walked
	money = other.money
	picked = other.picked
	carried = other.carried
	capacity = other.capacity
	sold = other.sold
	drops = other.drops
	next_drop_id = other.next_drop_id
	levels = other.levels
	_since_step = 0.0
	_events.clear()


## A brand new game.
func reset() -> void:
	adopt(load("res://scripts/Sim.gd").new())


## Plants an area started with (the HUD's total).
func area_total(name: String = "") -> int:
	return int(Defs.AREAS[area if name == "" else name]["count"])


func area_picked(name: String = "") -> int:
	return int(picked.get(area if name == "" else name, 0))


## The player's position `alpha` (0..1) of the way from the previous tick to this one.
func render_pos(alpha: float) -> Vector2:
	return prev_pos.lerp(pos, clampf(alpha, 0.0, 1.0))


## The tutorial gate. Locked until the key exists (Step 09); there is no way to
## unlock it yet, and nothing here pretends otherwise.
func gate_locked(name: String = "") -> bool:
	return Defs.AREAS[area if name == "" else name].has("gate")


func seconds() -> float:
	return float(tick) * Defs.TICK


## The one way anything happens that the views and the speakers should answer:
## an event with a type `t` and, where it has a place, `pos` (world units). Events
## are facts about what the simulation already did; presentation reads them once
## and never writes back (Step 06: it never delays or duplicates state).
func emit(ev: Dictionary) -> void:
	ev["tick"] = tick
	_events.append(ev)


func drain_events() -> Array:
	var out: Array = _events
	_events = []
	return out


## A fingerprint of everything that matters, for determinism tests. Floats are
## quantised first so the number means "same state", not "same bit pattern".
func state_hash() -> int:
	return hash([tick, area, int(round(pos.x * 1000.0)), int(round(pos.y * 1000.0)), money, carried, sold, picked, drops.size(), world.cut_count, levels])
