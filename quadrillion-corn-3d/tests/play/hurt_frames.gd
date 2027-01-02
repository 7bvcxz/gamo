extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 38 (#271): what a plant looks like that has lost a part of its health, near and farther, and a blow and a harvest tick by tick.
##   tests/play.sh hurt_frames          SIZE=1600x720 tests/play.sh hurt_frames
## It also measures what an eye goes by, from the four distances at which a plant is drawn in four ways: how high it stands, how far its top hangs to
## one side, and how yellow it is. (Not how many pixels are others: a stem is so thin that a finger's breadth to one side makes all of them others.)
## FIXTURE: a row of plants alone in the first field, their health set here; the blows are the hand's own.
const Hands := preload("res://tests/play/hands.gd")
const LEFT := [100, 80, 60, 50, 40, 20, 10]
var main: Node = null
var h: RefCounted = null
var failures := 0

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func still(name: String) -> void:
	main.set_physics_process(false)
	await h.shot(name)
	main.set_physics_process(true)

func look() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Of what is there and is not in the picture without it: [pixels, the top of it, the bottom, how far the top fifth is to the side of the foot, how yellow].
func seen(a: Image, bare: Image) -> Array:
	var x := a.get_data()
	var y := bare.get_data()
	var wide := a.get_width()
	var each := x.size() / (wide * a.get_height())
	var rows: Dictionary = {}                          # row -> [pixels, the sum of their columns]
	var sum := 0
	var yellow := 0.0
	for i in range(0, x.size(), each):
		if absi(x[i] - y[i]) + absi(x[i + 1] - y[i + 1]) + absi(x[i + 2] - y[i + 2]) > 30:
			var at := i / each
			var row: Array = rows.get_or_add(at / wide, [0, 0])
			row[0] += 1
			row[1] += at % wide
			sum += 1
			yellow += float(x[i] - x[i + 1]) / maxf(1.0, x[i] + x[i + 1])
	if sum == 0:
		return [0, 0, 0, 0.0, 0.0]
	var all: Array = rows.keys()
	all.sort()
	var middle := func(some: Array) -> float: return some.reduce(func(m: float, k: int) -> float: return m + rows[k][1], 0.0) / some.reduce(func(m: float, k: int) -> float: return m + rows[k][0], 0.0)
	var fifth := maxi(1, all.size() / 5)
	return [sum, all[0], all[-1], middle.call(all.slice(0, fifth)) - middle.call(all.slice(-maxi(1, fifth / 4))), yellow / sum]

func told_apart(r: RefCounted, mine: Array, mid: int) -> void:
	var g: int = r.field.grid
	var first: int = mid / g / 2 * 2 * g + mid % g / 2 * 2      # the first of a block of four: far away they are one picture
	var eye := Camera3D.new()
	root.add_child(eye)
	for how: Array in [["before the eye", 2.2, 1, 1.6], ["a few steps off", 8.0, 1, 3.0], ["farther", 14.4, 1, 3.0], ["far away, four of them", 40.0, 4, 14.0]]:      # [how far, how many, how high the eye]: the last from the other side, over the corn there, where no house is between
		for id: int in mine:
			r.field.hp[id] = 0
		var those: Array = [first, first + 1, first + g, first + g + 1].slice(0, how[2])
		var c: Vector2 = r.field.centre(first)
		main.set_physics_process(true)
		r.pos = Vector3(c.x, 0, c.y + how[1])
		r.pos.y = r.ground(r.place())
		r.going = Vector2.ZERO
		await h.ticks(70)
		main.set_physics_process(false)                # the wind stands still, and nothing else moves
		var foot := Vector3(c.x, r.ground(c), c.y)
		eye.look_at_from_position(foot + Vector3(0, how[3], how[1] if how[2] == 1 else -how[1]), foot + Vector3(0, 1.0, 0))      # over what stands before it, and as large as the picture allows
		eye.fov = clampf(rad_to_deg(2.0 * atan(1.7 / float(how[1]))), 4.0, 74.0)
		eye.make_current()
		main.view.resync()
		var bare: Image = await look()
		var pictures: Array = []
		for hp: int in LEFT:
			for id: int in those:
				r.field.hp[id] = hp
			main.view.resync()
			pictures.append(await look())
		main.view.resync()
		ok(pictures[-1].get_data() == (await look()).get_data(), "%s: the same state twice is the same picture" % how[0])
		var full: Array = seen(pictures[0], bare)
		var tall: float = full[2] - full[1]
		var looks: Array = pictures.map(func(one: Image) -> Array:
			var now: Array = seen(one, bare)
			return [snappedf((full[2] - now[1]) / tall, 0.01), snappedf((now[3] - full[3]) / tall, 0.01), snappedf(now[4] - full[4], 0.01)])
		for i in LEFT.size():
			print("  %3d left: stands %.2f as high, its top %.2f to the side, %.2f yellower" % [LEFT[i], looks[i][0], looks[i][1], looks[i][2]])
		var other := func(a: int, b: int) -> float:           # how much of a difference there is between two, in what is seen the most
			var x: Array = looks[LEFT.find(a)]
			var y: Array = looks[LEFT.find(b)]
			return maxf(maxf(absf(x[0] - y[0]), absf(x[1] - y[1])), absf(x[2] - y[2]))
		ok(full[0] > 300 and other.call(100, 60) >= 0.05 and other.call(100, 50) >= 0.08, "  %d pixels; one blow is seen: 100 to 60 by %.2f, to 50 by %.2f" % [full[0], other.call(100, 60), other.call(100, 50)])
		var much := 0.30 if how[2] == 1 else 0.15           # (four of them are one shape without a top that breaks)
		ok(other.call(60, 20) >= much and other.call(50, 10) >= much and looks[5][0] < looks[2][0] - 0.10 and looks[6][0] > 0.5, "  the next one more: 60 to 20 by %.2f, 50 to 10 by %.2f; it is lower, and stands" % [other.call(60, 20), other.call(50, 10)])
		var strip := Image.create(pictures[0].get_height() / 2 * LEFT.size(), pictures[0].get_height(), false, pictures[0].get_format())
		for i in LEFT.size():
			strip.blit_rect(pictures[i], Rect2i(pictures[i].get_width() / 2 - pictures[i].get_height() / 4, 0, pictures[i].get_height() / 2, pictures[i].get_height()), Vector2i(i * pictures[i].get_height() / 2, 0))
		strip.save_jpg("%s/states_%02d.jpg" % [OS.get_environment("PLAY_OUT"), int(how[1])], 0.88)
	main.view.camera.make_current()
	eye.free()
	main.set_physics_process(true)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	main.world_open = true
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	var r: RefCounted = main.rules
	main.hud.visible = false
	var g: int = r.field.grid
	var mine: Array = r.field.cells_of(r.field.starter())
	var mid: int = r.field.at(Vector2(0.4, -3.0))
	var row: Array = []
	for i in LEFT.size():
		row.append(mid + (i - 3) * 1)
	for id: int in mine:
		r.field.hp[id] = 0
	for i in row.size():
		r.field.hp[row[i]] = LEFT[i]
	main.view.resync()
	main.view._hand.visible = false
	for back: float in [3.6, 6.6, 8.2]:
		var c: Vector2 = r.field.centre(row[3])
		r.pos = Vector3(c.x, 0, c.y + back)
		r.pos.y = r.ground(r.place())
		r.yaw = 0.0
		r.pitch = -0.05
		r.going = Vector2.ZERO
		await h.ticks(70)
		main.view.camera.fov = 74.0
		await still("row_%02d" % int(back))
	# a big field in seven bands, from where its plants are plants to where four of them are one clump: the bands are the same ones from everywhere
	var near_one := -1
	for c in r.field.clusters.size():
		if c != r.field.starter() and (near_one < 0 or r.field.cells_of(c).size() < r.field.cells_of(near_one).size()):
			near_one = c
	var big: Array = r.field.cells_of(near_one)
	var low := Vector2(INF, INF)
	var top := Vector2(-INF, -INF)
	for id: int in big:
		low = low.min(r.field.centre(id))
		top = top.max(r.field.centre(id))
	for id: int in big:
		r.field.hp[id] = LEFT[clampi(int((r.field.centre(id).x - low.x) / (top.x - low.x) * 7.0), 0, 6)]
	main.view.resync()
	r.yaw = PI                                      # (from behind: the farm is before it)
	for back: float in [7.0, 11.0, 15.0, 19.0]:
		r.pos = Vector3((low.x + top.x) * 0.5, 0, low.y - back)
		r.pos.y = r.ground(r.place())
		await h.ticks(70)
		main.set_physics_process(false)             # the eye is lifted over the fence for the picture: what is drawn how is by where the player stands
		var high := Camera3D.new()
		high.fov = 60.0
		root.add_child(high)
		high.global_transform = main.view.camera.global_transform.translated(Vector3.UP * 5.0).rotated_local(Vector3.RIGHT, -0.26)
		high.make_current()
		await h.shot("bands_%02d" % int(back))
		main.view.camera.make_current()
		high.free()
		main.set_physics_process(true)
	print("field %d, %d plants, %s to %s" % [near_one, big.size(), low, top])
	r.yaw = 0.0
	for id: int in big:                             # what is behind it is whole again
		r.field.hp[id] = 100
	main.view._hand.visible = false
	await told_apart(r, mine, mid)
	# the hand's three blows, tick by tick
	for id: int in mine:
		r.field.hp[id] = 0
	for id: int in [mid, mid - 1, mid + 1, mid - g]:
		r.field.hp[id] = 100
	main.view.resync()
	var c: Vector2 = r.field.centre(mid)
	r.pos = Vector3(c.x, 0, c.y + 1.5)
	r.pos.y = r.ground(r.place())
	r.yaw = 0.0
	r.pitch = -0.22
	r.ready_at = 0
	main.view._hand.visible = true
	await h.ticks(30)
	for blow in 3:
		var from: int = -1
		h.button(true)
		while r.struck_at < r.tick - 5:
			await physics_frame
		from = r.struck_at
		h.button(false)
		for at: int in ([1, 4, 8, 14, 50] if blow < 2 else [1, 4, 8, 12, 16, 20, 26, 32]):
			while r.tick - from < at:
				await physics_frame
			await still("blow%d_%02d" % [blow + 1, at])
		while r.tick < r.ready_at:
			await physics_frame
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
