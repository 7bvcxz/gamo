extends SceneTree

## The three questions asked of every frozen cat every tick -- is it on a belt,
## is it near enough the fire to thaw, has the fire's ground reached any of them
## -- answer exactly what they did when each cat was asked in full.
##
## A world holds near two hundred of them, and asking cost two thirds of a tick.
## They are asked of the belts and of a square around the fire now. The oracles
## below are the old loops, word for word, run on a second world beside the first.

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for seed_value: int in [1, 7, 1234, 31337, 990001]:
		_test_side_by_side(seed_value)
	_test_edges()
	if failures == 0:
		print("FROZEN_SCAN: PASS")
	else:
		print("FROZEN_SCAN: FAIL (%d)" % failures)
	quit(failures)

func _assert(condition: bool, label: String) -> void:
	if condition:
		print("  ok   %s" % label)
	else:
		failures += 1
		print("  FAIL %s" % label)

# --- The old loops --------------------------------------------------------------

func _old_drift(sim: Sim, delta: float) -> void:
	if sim.frozen_cats.is_empty():
		return
	for cell: Vector2i in sim.frozen_cats.keys():
		var drift: Vector2 = sim._prop_drift(cell)
		if drift == Vector2.ZERO:
			sim.frozen_offset.erase(cell)
			continue
		var step := Vector2i(signi(int(round(drift.x))), signi(int(round(drift.y))))
		var ahead: Vector2i = cell + step
		var blocked := false
		var from: Rect2i = sim.prop_rect(cell)
		for covered: Vector2i in Grid.cells_in(sim.prop_rect(ahead)):
			if not from.has_point(covered) and not sim._frozen_may_enter(covered):
				blocked = true
				break
		if blocked:
			sim.frozen_offset.erase(cell)
			continue
		var offset: Vector2 = sim.frozen_offset.get(cell, Vector2.ZERO)
		offset += drift * delta
		if offset.length() < float(Grid.CELL):
			sim.frozen_offset[cell] = offset
			continue
		sim.frozen_offset.erase(cell)
		sim.frozen_cats[ahead] = sim.frozen_cats[cell]
		sim.frozen_cats.erase(cell)
		if sim.thawed.has(cell):
			sim.thawed[ahead] = true
		sim.frozen_offset[ahead] = offset - Vector2(step) * float(Grid.CELL)

func _old_thaw(sim: Sim, delta: float) -> void:
	var woken: Array[Vector2i] = []
	for cell: Vector2i in sim.frozen_cats:
		if not sim.can_thaw(cell):
			continue
		var progress: float = sim.frozen_cats[cell] + delta / Defs.THAW_SECONDS
		if progress >= 1.0:
			woken.append(cell)
		else:
			sim.frozen_cats[cell] = progress
	for cell: Vector2i in woken:
		sim.frozen_cats.erase(cell)
		sim._wake_cat(cell)

func _old_warmth(sim: Sim) -> bool:
	for cell: Vector2i in sim.frozen_cats:
		if sim.is_warm(cell):
			return true
	return false

# --- Side by side -----------------------------------------------------------------

func _world(seed_value: int) -> Sim:
	var sim := Sim.new()
	sim.setup(seed_value)
	return sim

## Belts under the ice, across it, and a loop beside it; blocks around the fire.
func _dress(sim: Sim, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
	var ice: Array[Vector2i] = []
	for cell: Vector2i in sim.frozen_cats:
		ice.append(cell)
	sim.unlocked[Defs.M_BELT] = true
	for item_type: int in Defs.COUNTED_ITEMS:
		sim.stock[item_type] = 100000
	for index in 24:
		var origin: Vector2i = ice[rng.randi_range(0, ice.size() - 1)]
		var dir: Vector2i = dirs[index % 4]
		var lane: Vector2i = origin + Vector2i(rng.randi_range(0, 1), rng.randi_range(0, 1))
		for step in 7:
			_lay(sim, lane + dir * step, dir)
	# Ice at every distance from the fire that the thaw radius could turn on.
	var rect: Rect2i = sim.base_rect()
	for reach in range(-1, 9):
		for at: Vector2i in [Vector2i(rect.end.x + reach, rect.position.y + reach),
				Vector2i(rect.position.x - 2 - reach, rect.end.y - 3)]:
			if sim.frozen_key(at) == Sim.NONE:
				sim.frozen_cats[at] = rng.randf() * 0.9

## A belt written straight into the world: what is under the ice is the point,
## and the player's own placement rules would refuse most of these.
func _lay(sim: Sim, cell: Vector2i, dir: Vector2i) -> void:
	if sim.machine_at(cell) != null:
		return
	var belt := Sim.Machine.new()
	belt.type = Defs.M_BELT
	belt.cell = cell
	belt.dir = dir
	sim.machines[cell] = belt

func _same(a: Sim, b: Sim) -> bool:
	return str(a.frozen_cats) == str(b.frozen_cats) and _offsets(a) == _offsets(b) \
		and str(a.thawed) == str(b.thawed) and a.cats.size() == b.cats.size()

func _offsets(sim: Sim) -> Dictionary:
	var out: Dictionary = {}
	for cell: Vector2i in sim.frozen_offset:
		out[cell] = var_to_bytes(sim.frozen_offset[cell]).hex_encode()
	return out

func _test_side_by_side(seed_value: int) -> void:
	var now: Sim = _world(seed_value)
	var was: Sim = _world(seed_value)
	_dress(now, seed_value)
	_dress(was, seed_value)
	_assert(_same(now, was) and now.frozen_cats.size() > 100, "seed %d: 같은 두 세계에서 시작한다 (%d마리)" % [seed_value, now.frozen_cats.size()])
	var start: String = str(now.frozen_cats.keys())
	var apart := -1
	var rode := 0
	var woke: int = now.cats.size()
	for tick in 1800:
		# Belts come and go under the ice, as they do when she builds.
		if tick % 300 == 299:
			for sim: Sim in [now, was]:
				var gone := 0
				for cell: Vector2i in sim.machines.keys():
					if sim.machines[cell].type == Defs.M_BELT and gone < 9:
						sim.remove_machine(cell)
						gone += 1
		now._tick_thaw(1.0 / 60.0)
		now._tick_frozen_drift(1.0 / 60.0)
		_old_thaw(was, 1.0 / 60.0)
		_old_drift(was, 1.0 / 60.0)
		rode = maxi(rode, now.frozen_offset.size())
		if not _same(now, was) or now.frozen_in_warmth() != _old_warmth(was):
			apart = tick
			break
	_assert(apart < 0, "seed %d: 1800틱 동안 옛 계산과 한 틱도 다르지 않다 (%d)" % [seed_value, apart])
	_assert(rode > 0 and str(now.frozen_cats.keys()) != start, "seed %d: 그동안 얼음이 실제로 벨트를 탔다 (%d)" % [seed_value, rode])
	_assert(now.cats.size() > woke, "seed %d: 그리고 실제로 깨어났다 (%d)" % [seed_value, now.cats.size() - woke])
	now.free()
	was.free()

## The circle, not the square: a block in the square's corner is still cold.
func _test_edges() -> void:
	var sim: Sim = _world(5)
	var wrong := 0
	var warm := 0
	for radius: float in [1.0, 4.5, 7.0, 7.25, 12.0, 33.3, 100.0]:
		sim.warm_radius = radius
		var span: int = ceili(Grid.cells(radius)) + 3
		var middle: Vector2i = Grid.cell_at(sim.core_centre())
		for index in 400:
			var angle: float = TAU * float(index) / 400.0
			for nudge: float in [-1.2, -0.3, 0.0, 0.3, 1.2]:
				sim.frozen_cats.clear()
				sim.frozen_cats[middle + Vector2i((Vector2.from_angle(angle) * (Grid.cells(radius) + nudge)).round())] = 0.0
				if sim.frozen_in_warmth() != _old_warmth(sim):
					wrong += 1
				elif sim.frozen_in_warmth():
					warm += 1
		sim.frozen_cats.clear()
		sim.frozen_cats[middle + Vector2i.ONE * (span - 2)] = 0.0
		if sim.frozen_in_warmth():
			wrong += 1
	_assert(wrong == 0 and warm > 1000, "불의 원 가장자리에서도 같은 답이다 (%d 틀림, %d 따뜻함)" % [wrong, warm])
	sim.base_placed = false
	sim.frozen_cats.clear()
	sim.frozen_cats[sim.core_cell] = 0.0
	_assert(not sim.frozen_in_warmth(), "불이 없으면 아무도 따뜻하지 않다")
	# The slide of a cell whose cat has woken or been picked up was never touched
	# by the old loop: it only ever asked about cells that still hold a cat.
	var left := Vector2(3.25, -1.5)
	var gone: Vector2i = sim.core_cell + Vector2i(40, 0)
	sim.frozen_offset[gone] = left
	sim.frozen_offset[sim.core_cell] = left
	var asked: Sim = _world(5)
	asked.frozen_cats.clear()
	asked.frozen_cats[asked.core_cell] = 0.0
	asked.frozen_offset[gone] = left
	asked.frozen_offset[asked.core_cell] = left
	sim._tick_frozen_drift(1.0 / 60.0)
	_old_drift(asked, 1.0 / 60.0)
	_assert(_offsets(sim) == _offsets(asked) and sim.frozen_offset.get(gone) == left,
		"고양이가 떠난 칸에 남은 미끄러짐은 예전처럼 그대로 둔다")
	asked.free()
	sim.free()
