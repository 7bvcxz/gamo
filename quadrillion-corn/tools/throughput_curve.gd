extends SceneTree
## Step 24: measured throughput per ladder step (draft numbers). Same 60 s of play in the dense part of farm_1 for each configuration: a fixture
## hops to fresh corn every 20 ticks (about a player walking on), basket capacity raised so the pickup rate is what is measured, nothing sold.
## Run: godot --headless --path . --script res://tools/throughput_curve.gd
const Sim = preload("res://scripts/Sim.gd")
const Defs = preload("res://scripts/Defs.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

const STEPS := [
	["hand", "hand"], ["pitchfork", "hand"], ["pitchfork", "rake"], ["knife", "rake"], ["boomerang", "rake"], ["boomerang", "vacuum"],
	["grenade", "vacuum"], ["cannon", "vacuum"], ["laser", "vacuum"], ["airstrike", "vacuum"], ["giant_bomb", "vacuum"]]


func _initialize() -> void:
	print("| harvest | collect | cut/min | ears/min | $/min (corn $1) | cost to reach (cents, cumulative) | payback of last purchase (min) |")
	print("|---|---|---|---|---|---|---|")
	var cum: int = 0
	var owned: Dictionary = {}
	var prev_rate: float = 0.0
	for st in STEPS:
		var m: Dictionary = measure(st)
		var cut: int = m["cut"]
		var ears: int = m["ears"]
		var price_now: int = 0
		for id in st:
			if id != "hand" and not owned.has(id):
				owned[id] = true
				price_now += int(Sim.Stats.tool_of(id)["price"])
		cum += price_now
		var rate: float = float(ears) * float(m["price"]) / 100.0
		var gain: float = rate - prev_rate
		var payback: String = "-" if price_now == 0 or gain <= 0.0 else "%.1f" % (float(price_now) / 100.0 / gain)
		print("| %s | %s | %d | %d | %.0f | %d | %s |" % [st[0], st[1], cut, ears, rate, cum, payback])
		prev_rate = rate
	quit()

## One minute with one pair of tools: {cut, ears, price: what an ear sells for}. tests/unit/test_tool_ladder.gd asks the same question.
static func measure(st: Array) -> Dictionary:
	var s := Sim.new()
	s.enter_area("farm_1")
	s.money = 1_000_000_000
	s.levels[Sim.Stats.index_of("carry_capacity")] = 30
	for id in st:
		if id != "hand":
			s.buy_tool(id)
	s._apply_levels()
	s.money = 0
	var hop: int = 0
	s.pos = AreaGen.plant_pos(s.world.info("farm_1"), 40)
	s.prev_pos = s.pos
	for i in 30 * 60:
		# the player walks on to fresh corn once nothing standing or lying is left in reach (a fixture teleport of ~5 s walk-time is NOT charged)
		if s._choose_nearest(1).is_empty() and s.nearest_drop(s.pos, float(s.stat("pickup_range"))).is_empty():
			var d: Dictionary = s.nearest_drop(s.pos, 9.0)
			if not d.is_empty():
				s.pos = d["pos"]               # walk to the nearest ear lying outside reach (the player would)
			else:
				hop += 1
				s.pos = AreaGen.plant_pos(s.world.info("farm_1"), 40 + hop * 37)
			s.prev_pos = s.pos
		s.step()
		s.drain_events()
		if s.carried >= s.capacity - 2:
			s.carried = 0                       # fixture: keep the basket from filling (the sale is not what is measured)
			s.picked["farm_1"] = int(s.picked.get("farm_1", 0))
	var cut: int = int(s.world.cut_count.get("farm_1", 0))
	var ears: int = int(s.picked.get("farm_1", 0))
	return {"cut": cut, "ears": ears, "price": float(s.stat("corn_price"))}
