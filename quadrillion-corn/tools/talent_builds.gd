extends SceneTree
## Step 22: compact balance comparison of three legal 15-point builds (draft numbers; run: godot --headless --path . --script res://tools/talent_builds.gd).
## Per build: plants cut in 60 s of the SAME manual play (a fixture hops to fresh corn every 20 ticks), the basket size, the price of one popcorn
## ear (corn price 100), the popcorn stage time, and the robot harvester's swing rate / walk speed (robot level 0).
const Sim = preload("res://scripts/Sim.gd")
const Defs = preload("res://scripts/Defs.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

const BUILDS := {
	"A manual (13+2)": ["overkill", "chain", "shockwave", "overclock", "finale", "magnet"],
	"B economy (14)": ["overkill", "magnet", "bottomless", "critical", "pop_mastery", "parallel"],
	"C automation (13)": ["overclock", "magnet", "critical", "overkill", "chain", "bottomless"],
	"none": [],
}


func _initialize() -> void:
	print("| build | points | plants/60s | basket | popcorn ear (c) | pop stage (ticks) | robot swing/s | robot walk |")
	print("|---|---|---|---|---|---|---|---|")
	for name in BUILDS:
		var s := Sim.new()
		s.enter_area("farm_1")
		s.money = 1_000_000_000
		s.buy_tool("combine")
		for q in 15:
			s.golden_sources["plant:b%d" % q] = true
		s.golden = 15
		s.golden_earned = 15
		for id in BUILDS[name]:
			s.learn(id)
		for i in 30 * 60:
			if i % 20 == 0:
				s.pos = AreaGen.plant_pos(s.world.info("farm_1"), 40 + (i / 20) * 9)
				s.prev_pos = s.pos
			s.step()
			s.drain_events()
		print("| %s | %d | %d | %d | %d | %d | %.2f | %.2f |" % [name, s.talent_spent(), int(s.world.cut_count.get("farm_1", 0)), s.capacity, s.product_cents("popcorn", 100), s._stage_ticks("pop_ticks"), s.robots.value("harvester", "speed"), s.robots.value("harvester", "move")])
	quit()
