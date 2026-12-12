extends SceneTree
## Headless early-economy measurement: godot --headless --path . --script res://tools/balance/economy_sim.gd -- [minutes...]
## Prints, for the first farm played by EconomyBot (starting where the tutorial leaves the player), what 3 / 10 / 30
## minutes yield: corn sold, money, purchases, levels, and where the time went. A SIMULATION, not a human.
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Bot = preload("res://tools/balance/EconomyBot.gd")

func _initialize() -> void:
	var minutes: Array = [3, 10, 30]
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		minutes = []
		for a in args:
			minutes.append(int(a))
	var s := Sim.new()
	s.enter_area("farm_1")
	var bot := Bot.new(s)
	var out: Array = []
	var next: int = 0
	var last_sold: int = 0
	var per_min: Array = []
	var total_ticks: int = int(minutes.max()) * 60 * Defs.TICK_RATE
	for t in total_ticks:
		bot.tick()
		s.step()
		s.drain_events()
		if (t + 1) % (60 * Defs.TICK_RATE) == 0:
			per_min.append(s.sold - last_sold)
			last_sold = s.sold
		if next < minutes.size() and t + 1 == int(minutes[next]) * 60 * Defs.TICK_RATE:
			out.append({"minutes": minutes[next], "sold": s.sold, "money_now_cents": s.money, "purchases": s.purchases, "levels": s.levels.duplicate(),
				"first_purchase_s": float(bot.first_buy_tick) * Defs.TICK, "walk_share": snappedf(float(bot.walk_ticks) / float(t + 1), 0.001),
				"harvest_share": snappedf(float(bot.harvest_ticks) / float(t + 1), 0.001), "basket_blocked_share": snappedf(float(bot.blocked_ticks) / float(t + 1), 0.001),
				"wasted_damage": s.wasted_damage, "invariants": s.check_invariants()})
			next += 1
	print(JSON.stringify({"corn_per_minute": per_min, "snapshots": out, "first_buys": bot.buys.slice(0, 12)}, "  "))
	quit(0)
