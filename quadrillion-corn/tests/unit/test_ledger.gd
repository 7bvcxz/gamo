extends SceneTree
## The authoritative ledger: planted -> dropped -> held -> sold. Every corn is exactly
## one of those; each operation happens once, is integer-checked, and keeps the
## invariants. Deterministic replay at the end.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")

func _initialize() -> void:
	var k := Kit.new("test_ledger")
	var s := Sim.new()
	s.enter_area("test_plot")
	k.eq(s.check_invariants(), [], "a new game is consistent")
	# --- cutting --------------------------------------------------------------------------
	k.ok(s.cut_plant(10), "a plant can be cut")
	k.ok(not s.cut_plant(10), "the same plant cannot be cut twice (no double ear)")
	k.ok(not s.cut_plant(-1) and not s.cut_plant(3000) and not s.cut_plant(99999), "a plant that does not exist cannot be cut")
	k.eq(s.drops.size(), 1, "one cut, one ear on the ground")
	k.eq(s.world.count_cut("test_plot"), 1, "one plant is cut")
	k.eq(s.check_invariants(), [], "consistent after a cut")
	var evs: Array = s.drain_events()
	k.ok(evs.size() == 1 and evs[0]["t"] == "drop", "a cut emits one drop event")
	# --- picking up ------------------------------------------------------------------------------
	var did: int = int(s.drops[0]["id"])
	k.ok(not s.pick_up(did + 99), "an ear that is not there cannot be picked up")
	k.ok(s.pick_up(did), "an ear can be picked up")
	k.ok(not s.pick_up(did), "and only once")
	k.eq(s.carried, 1, "it is in the basket")
	k.eq(s.area_picked("test_plot"), 1, "and credited to the area it grew in, once")
	k.eq(s.drops.size(), 0, "no longer on the ground")
	k.eq(s.check_invariants(), [], "consistent after a pickup")
	# --- the basket is exactly 10 and nothing is lost when it is full -----------------------------------
	for i in range(100, 112):
		s.cut_plant(i)
	k.eq(s.drops.size(), 12, "twelve ears on the ground")
	var picked_ok: int = 0
	for d: Dictionary in s.drops.duplicate():
		if s.pick_up(int(d["id"])):
			picked_ok += 1
	k.eq(s.carried, Defs.START_CAPACITY, "the basket holds exactly START_CAPACITY (10)")
	k.eq(picked_ok, 9, "nine more fit (one was already carried)")
	k.eq(s.drops.size(), 3, "the rest stay on the ground: nothing is deleted, nothing teleports into the basket")
	k.eq(s.check_invariants(), [], "consistent with a full basket")
	k.ok(not s.pick_up(int(s.drops[0]["id"])), "a full basket refuses another ear")
	k.eq(s.drops.size(), 3, "and the ear is still there")
	# --- selling -------------------------------------------------------------------------------------------
	s.drain_events()
	var earned: int = s.sell(100)
	k.eq(earned, 1000, "ten corn at $1 is 1000 cents")
	k.eq(s.money, 1000, "the wallet has it")
	k.eq(s.sold, 10, "and it is counted as sold")
	k.eq(s.carried, 0, "the basket is empty")
	var sale: Array = s.drain_events()
	k.ok(sale.size() == 1 and sale[0]["t"] == "sale" and sale[0]["text"] == "$10", "a sale emits one event with the formatted amount")
	k.eq(s.sell(100), 0, "selling an empty basket earns nothing and changes nothing")
	k.eq(s.check_invariants(), [], "consistent after a sale")
	# --- overflow is refused, state untouched ------------------------------------------------------------------
	s.money = Defs.MONEY_MAX - 5
	s.carried = 3
	s.picked["test_plot"] = int(s.picked["test_plot"]) + 0
	var before: int = s.state_hash()
	k.eq(s.sell(100), -1, "a sale the wallet cannot hold is refused")
	k.eq(s.state_hash(), before, "and changes nothing at all")
	s.carried = 0
	s.money = 0
	# --- compaction: a chunk with every plant cut becomes one flag -------------------------------------------------
	var s2 := Sim.new()
	s2.enter_area("test_plot")
	for i in 3000:
		s2.cut_plant(i)
	k.eq(s2.world.count_cut("test_plot"), 3000, "all 3000 plants cut")
	var chunks: int = s2.world.cut.size()
	var all_flags: bool = true
	for key in s2.world.cut:
		if not (s2.world.cut[key] is bool):
			all_flags = false
	k.ok(all_flags, "every fully cut chunk is compacted to a flag")
	k.ok(chunks <= 48, "the cut structure is per chunk, never per plant (%d entries for 3000 plants)" % chunks)
	k.eq(s2.drops.size(), 3000, "3000 ears on the ground")
	k.eq(s2.check_invariants(), [], "a fully cut area is consistent")
	var cut_seen: int = 0
	for cy in 6:
		for cx in 8:
			for p: Dictionary in s2.world.chunk("test_plot", cx, cy):
				if p["cut"]:
					cut_seen += 1
	k.eq(cut_seen, 3000, "the chunk generator reports every plant as cut")
	# --- every ear can be reached (#185: the last corn must always be recoverable) ------------------------
	var unreachable: int = 0
	for d: Dictionary in s2.drops:
		if not s2.world.is_free("test_plot", d["pos"], Defs.PLAYER_RADIUS):
			unreachable += 1
	k.eq(unreachable, 0, "all 3000 ears land where the player can stand to pick them up (none outside the fence)")
	var s4 := Sim.new()
	for i in 100:
		s4.cut_plant(i)
	var unreachable_tut: int = 0
	for d: Dictionary in s4.drops:
		if not s4.world.is_free("tutorial", d["pos"], Defs.PLAYER_RADIUS):
			unreachable_tut += 1
	k.eq(unreachable_tut, 0, "and all 100 tutorial ears")
	# --- conservation under random play, and deterministic replay -----------------------------------------------------
	var h1: int = _play(k, 4242, 3000)
	var h2: int = _play(k, 4242, 3000)
	var h3: int = _play(k, 777, 3000)
	k.eq(h1, h2, "the same seed replays to the same state hash")
	k.ok(h1 != h3, "a different seed gives a different state")
	quit(k.finish())

## 3000 random operations; the invariants are checked after EVERY one. Returns the final hash.
func _play(k, seed: int, ops: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s := Sim.new()
	var broken: String = ""
	for n in ops:
		var r: int = rng.randi() % 10
		if r < 5:
			s.enter_area("tutorial" if rng.randi() % 4 == 0 else "test_plot")
			s.cut_plant(rng.randi() % 3100)
		elif r < 8 and not s.drops.is_empty():
			s.pick_up(int(s.drops[rng.randi() % s.drops.size()]["id"]))
		elif r < 9:
			s.sell(100 * (1 + rng.randi() % 5))
		else:
			s.set_move(Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
			for t in 10:
				s.step()
		var bad: Array = s.check_invariants()
		if not bad.is_empty() and broken == "":
			broken = "op %d: %s" % [n, bad[0]]
		s.drain_events()
	k.eq(broken, "", "seed %d: the invariants held after every one of %d operations" % [seed, ops])
	return s.state_hash()
