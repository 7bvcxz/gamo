extends SceneTree
## Which sheet each combination of direction and speed actually reaches. The
## selection is four branches and a screenshot cannot tell two of them apart.
func _init() -> void:
	var main := load("res://scenes/Main.tscn").instantiate() as Node2D
	root.add_child(main)
	await process_frame
	await process_frame
	var actor: PlayerActor = main.player
	var cases := [
		[Vector2(0, 1), false, PlayerActor.WALK_SHEET, "아래로 걷기 -> 정면 걷기"],
		[Vector2(0, 1), true, PlayerActor.RUN_SHEET, "아래로 달리기 -> 정면 달리기"],
		[Vector2(1, 0), false, PlayerActor.WALK_E_SHEET, "옆으로 걷기 -> 측면 걷기"],
		[Vector2(1, 0), true, PlayerActor.RUN_E_SHEET, "옆으로 달리기 -> 측면 달리기"],
		[Vector2(-1, 0), true, PlayerActor.RUN_E_SHEET, "왼쪽 달리기 -> 측면 달리기(반전)"],
		[Vector2(0.7, 0.7), true, PlayerActor.RUN_E_SHEET, "대각 달리기 -> 측면 달리기"],
		[Vector2(0, -1), false, PlayerActor.WALK_N_SHEET, "위로 걷기 -> 뒷모습 걷기"],
		[Vector2(0, -1), true, PlayerActor.RUN_N_SHEET, "위로 달리기 -> 뒷모습 달리기"],
		[Vector2(0.3, -1), false, PlayerActor.WALK_N_SHEET, "위쪽 대각 걷기 -> 뒷모습"],
	]
	var failures := 0
	for case in cases:
		actor.set("_walk_input", case[0])
		actor._moving(case[1], 0.016)
		if actor.character.texture != case[2]:
			print("  FAIL: ", case[3]); failures += 1
		else:
			print("  ok  : ", case[3])
	# Mining, which plays only while standing and reads its direction from
	# `facing` rather than from movement -- there is no movement to read.
	actor.set("_walk_input", Vector2.ZERO)
	actor.mining = 0.5
	for m in [[Vector2i.LEFT, PlayerActor.MINE_W_SHEET, "왼쪽 채굴 -> 측면 채굴"],
			  [Vector2i.RIGHT, PlayerActor.MINE_W_SHEET, "오른쪽 채굴 -> 측면 채굴(반전)"],
			  [Vector2i.UP, PlayerActor.MINE_N_SHEET, "위쪽 채굴 -> 뒷모습 채굴"],
			  [Vector2i.DOWN, PlayerActor.MINE_SHEET, "아래쪽 채굴 -> 정면 채굴"]]:
		actor.facing = m[0]
		actor._mining()
		if actor.character.texture != m[1]:
			print("  FAIL: ", m[2]); failures += 1
		else:
			print("  ok  : ", m[2])

	# And standing still without a seam is idle, not a swing frozen mid-air.
	actor.mining = 0.0
	actor._idle()
	if actor.character.texture != PlayerActor.IDLE_SHEET:
		print("  FAIL:  채굴이 끝나면 대기로"); failures += 1
	else:
		print("  ok  :  채굴이 끝나면 대기로")

	# The cats. They only exist once boxes have been carried to the shelter, so a
	# running game shows none for a long time -- which is exactly why the choice
	# is a function rather than something buried in a draw call.
	for cat_case in [
		[Defs.CAT_HAUL_TO_ITEM, Vector2(-1, 0), true, MachineLayer.CAT_WALK_E_SHEET, true, "물건 주우러 -> 측면"],
		[Defs.CAT_HAUL_TO_BASE, Vector2(0, 1), true, MachineLayer.CAT_WALK_SHEET, false, "기지로 나르며 -> 정면"],
		[Defs.CAT_ASLEEP, Vector2(0, 1), false, MachineLayer.CAT_IDLE_SHEET, false, "자는 고양이 -> 서 있기"],
		[Defs.CAT_IDLE, Vector2(1, 0), false, MachineLayer.CAT_IDLE_SHEET, false, "선 고양이 -> 서 있기"],
		# Loitering: the state is idle and the legs are moving. Derived from the
		# state, this case comes out as a cat sliding across the snow.
		[Defs.CAT_IDLE, Vector2(1, 0), true, MachineLayer.CAT_WALK_E_SHEET, false, "어슬렁 -> 걷기"],
		[Defs.CAT_IDLE, Vector2(-1, 0), true, MachineLayer.CAT_WALK_E_SHEET, true, "어슬렁 왼쪽 -> 걷기(반전)"],
		[Defs.CAT_WORKING, Vector2(1, 0), true, MachineLayer.CAT_WORK_SHEET, false, "일하는 고양이 -> 작업"],
		[Defs.CAT_EATING, Vector2(-1, 0), true, MachineLayer.CAT_EAT_SHEET, false, "먹는 고양이 -> 식사(방향 무시)"],
		[Defs.CAT_WORKING, Vector2(0, -1), true, MachineLayer.CAT_WORK_SHEET, false, "작업은 방향을 무시한다"],
		[Defs.CAT_TO_MINER, Vector2(1, 0), true, MachineLayer.CAT_WALK_E_SHEET, false, "오른쪽으로 -> 측면"],
		[Defs.CAT_TO_MINER, Vector2(-1, 0), true, MachineLayer.CAT_WALK_E_SHEET, true, "왼쪽으로 -> 측면(반전)"],
		[Defs.CAT_TO_FOOD, Vector2(0, -1), true, MachineLayer.CAT_WALK_N_SHEET, false, "위로 -> 뒷모습"],
		[Defs.CAT_TO_SHELTER, Vector2(0, 1), true, MachineLayer.CAT_WALK_SHEET, false, "아래로 -> 정면"],
		[Defs.CAT_TO_MINER, Vector2(0.7, 0.7), true, MachineLayer.CAT_WALK_E_SHEET, false, "대각 -> 측면"],
	]:
		var got: Array = MachineLayer.cat_sheet(int(cat_case[0]), cat_case[1], cat_case[2])
		if got[0] != cat_case[3] or got[1] != cat_case[4]:
			print("  FAIL: ", cat_case[5]); failures += 1
		else:
			print("  ok  : ", cat_case[5])

	# The heading a walking cat is drawn with must be the direction it is really
	# travelling, in every travelling state. This used to be re-derived at draw
	# time from a list of states and their goals, and the list was short by two:
	# a hauling cat crossed the map facing front no matter which way it went.
	# Driving the real sim is the only way to catch that -- the draw call cannot
	# be wrong about a goal it never asks for.
	var sim: Sim = main.sim
	sim.setup(4242)
	var cat := Sim.Cat.new()
	cat.pos = sim.cell_centre(sim.core_cell) + Vector2(96.0, 0.0)
	sim.cats.append(cat)
	for travel in [
		[Vector2i(6, 0), "동쪽 목표 -> 오른쪽을 향함", Vector2(1, 0)],
		[Vector2i(-6, 0), "서쪽 목표 -> 왼쪽을 향함", Vector2(-1, 0)],
		[Vector2i(3, 8), "남쪽 목표 -> 아래를 향함", Vector2(0, 1)],
		[Vector2i(3, -8), "북쪽 목표 -> 위를 향함", Vector2(0, -1)],
	]:
		var goal: Vector2i = travel[0]
		sim.ground[goal] = 0
		cat.haul_target = goal
		cat.state = Defs.CAT_HAUL_TO_ITEM
		cat.assigned = Vector2i(9999, 9999)
		cat.pos = sim.cell_centre(goal) - Vector2(travel[2]) * 60.0
		sim._cat_fetch(cat, 0.05)
		var want: Vector2 = travel[2]
		if cat.heading.dot(want) < 0.9:
			print("  FAIL: ", travel[1], " heading=", cat.heading); failures += 1
		else:
			print("  ok  : ", travel[1])
		sim.ground.erase(goal)

	# How many swings a mining sheet contains.
	#
	# All three play at one shared fps over one shared frame count, so the rate a
	# player sees is decided entirely by how many swings the eight frames hold --
	# and the side sheet held two of them for eleven versions, which made Grim
	# work twice as fast facing east as facing north. Nothing in the code said
	# so; it was in the picture, and only a person watching both could tell.
	#
	# Counted off the topmost opaque row, which rises when the pickaxe goes up.
	for sheet in [[PlayerActor.MINE_SHEET, "정면 채굴"], [PlayerActor.MINE_N_SHEET, "뒷모습 채굴"],
			[PlayerActor.MINE_W_SHEET, "측면 채굴"]]:
		var swings: int = _swings(sheet[0] as Texture2D)
		if swings != 1:
			print("  FAIL: %s 시트에 곡괭이질이 %d회 (1회여야 한다)" % [sheet[1], swings])
			failures += 1
		else:
			print("  ok  : %s 시트의 곡괭이질은 8프레임에 1회" % sheet[1])

	print("SHEETS: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	preload("res://tests/helpers/quiet_exit.gd").leave(self, failures)


## Swings in one sheet, from the top of the silhouette frame by frame.
##
## The tool above the head is the highest thing in the picture, so the profile is
## a wave: one trough per swing. Counted as descents of the top row -- a fall of
## more than a fifth of the sheet's travel, so shading noise does not register as
## a swing -- and wrapped around, because the sheet loops.
static func _swings(sheet: Texture2D) -> int:
	var image: Image = sheet.get_image()
	var size: int = image.get_height()
	var frames: int = image.get_width() / size
	var tops: Array[int] = []
	for index in frames:
		var top: int = size
		for y in size:
			var found := false
			for x in size:
				if image.get_pixel(index * size + x, y).a > 0.125:
					found = true
					break
			if found:
				top = y
				break
		tops.append(top)
	var lowest: int = tops.min()
	var highest: int = tops.max()
	var threshold: float = float(highest - lowest) * 0.5
	var swings := 0
	for index in frames:
		var here: int = tops[index]
		var next: int = tops[(index + 1) % frames]
		# The tool coming back down: the top row moving away from the ceiling.
		if float(next - here) > threshold:
			swings += 1
	return swings
