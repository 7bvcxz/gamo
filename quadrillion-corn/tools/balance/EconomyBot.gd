extends RefCounted
## A headless player for the first farm: harvest what is in reach (walking to the nearest standing plant or ear),
## walk to the seller when the basket is full, and spend money on the cheapest upgrade it can afford. It plays through the
## SAME Sim a person plays through (movement by stick vectors, no state writes except the purchase command), so it
## measures real bottlenecks -- but it is a SIMULATION, not a human, and says nothing about fun.
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Iso = preload("res://scripts/Iso.gd")

var sim: Sim
var buy_order: Array = []          # upgrade indices; empty = cheapest affordable
var walk_ticks: int = 0
var harvest_ticks: int = 0
var blocked_ticks: int = 0
var first_buy_tick: int = -1
var buys: Array = []               # [tick, id, level, cost]


func _init(s: Sim) -> void:
	sim = s


func _toward(target: Vector2, strength: float = 1.0) -> void:
	var d: Vector2 = target - sim.pos
	if d.length() < 0.2:
		sim.set_move(Vector2.ZERO)
		return
	sim.set_move(Iso.to_screen(d).normalized() * strength)


func _nearest_plant(centre: Vector2) -> Vector2:
	for r in [2.0, 5.0, 14.0, 40.0]:
		for p: Dictionary in sim.world.plants_near(sim.area, centre, r):
			if not p["cut"]:
				return p["pos"]
	return Vector2(INF, INF)


## One tick of play.
func tick() -> void:
	# spend first: the cheapest thing the wallet can pay for
	var pick: int = -1
	var best: int = 1 << 60
	for i in Defs.UPGRADES.size():
		if sim.can_buy(i):
			var c: int = sim.upgrade_cost(i)
			if c < best:
				best = c
				pick = i
	if pick >= 0 and sim.buy(pick):
		if first_buy_tick < 0:
			first_buy_tick = sim.tick
		buys.append([sim.tick, Defs.UPGRADES[pick]["id"], int(sim.levels[pick]), best])
	var sell: Vector2 = sim.sell_point()
	var full: bool = sim.carried >= sim.capacity
	var near_ear: bool = not sim.nearest_drop(sim.pos, Defs.PICKUP_RANGE).is_empty()
	var near_plant: bool = false
	for p: Dictionary in sim.world.plants_near(sim.area, sim.pos, Defs.HARVEST_RANGE):
		if not p["cut"]:
			near_plant = true
			break
	if sim.basket_blocked:
		blocked_ticks += 1
	if full or (sim.carried > 0 and sim.pos.distance_to(sell) <= float(Defs.AREAS[sim.area]["sell"]["range"]) + 0.2):
		# to the seller, and wait until it has taken the basket
		if sim.pos.distance_to(sell) > float(Defs.AREAS[sim.area]["sell"]["range"]) - 0.3:
			_toward(sell + Vector2(0.3, 1.5))
			walk_ticks += 1
		else:
			sim.set_move(Vector2.ZERO)
		return
	if near_plant or near_ear or not sim._swing.is_empty():
		sim.set_move(Vector2.ZERO)
		harvest_ticks += 1
		return
	var drop: Dictionary = sim.nearest_drop(sim.pos, 6.0)
	if not drop.is_empty() and sim.carried < sim.capacity:
		_toward(drop["pos"])
		walk_ticks += 1
		return
	var t: Vector2 = _nearest_plant(sim.pos)
	if t.x == INF:
		sim.set_move(Vector2.ZERO)
		return
	_toward(t, 0.8)
	walk_ticks += 1
