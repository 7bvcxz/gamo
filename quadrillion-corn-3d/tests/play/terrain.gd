extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 28 (#261): the ground's height by real key and mouse events, in the rendered game, in the world of regions (DEVELOPMENT). FIXTURES, all
## of them said where they are used: every gate is open (keys and gates have tests/play/gates.gd), the hands are set down at the place of each
## scene, and for one scene they are given the rocket. What happens at each place is done by keys and the mouse.
##   tests/play.sh terrain
const Hands := preload("res://tests/play/hands.gd")
const Throw := preload("res://tests/throw.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func ok(condition: bool, what: String) -> void:
	failures += 0 if condition else 1
	print("%s %s" % ["ok" if condition else "FAIL", what])

func look(at: Vector2, height := 1.1) -> void:
	for i in 400:
		if h.turn_to(at, height):
			break
		await physics_frame
	await h.ticks(2)

## FIXTURE: the hands are set down somewhere on the ground, looking one way.
func put(x: float, z: float, yaw: float) -> void:
	await h.ticks(4)                                   # what the keys did last has reached the game: a key that was let go is up
	r.pos = Vector3(x, r.ground(Vector2(x, z)), z)
	r.yaw = yaw
	r.pitch = 0.0
	r.going = Vector2.ZERO
	r.rising = 0.0
	await h.ticks(4)

func off_the_ground() -> float:
	return absf(r.pos.y - r.ground(r.place()))

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_layout = "regions"                       # DEVELOPMENT (#257)
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.luck_seed = 7
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	h.big_bag()
	ok(await h.play(), "into the game by the title's own buttons")
	r = main.rules
	r.guide = r.asks.size()                            # FIXTURE: the first run is over
	r.ledger = {"done": [], "opened": ["g1", "g2", "g3"], "crossed": ["g1", "g2", "g3"]}      # FIXTURE: every gate is open
	r._fence_up()
	main.view.resync()
	# the approach, the slope and the crest: along the lane that goes over the foot of the 9 m hill
	await put(-126.4, 24.0, PI)
	await h.shot("01_approach_the_hill_ahead")
	h.key(KEY_W, true)
	var worst := 0.0
	var top := 0.0
	var crest := Vector3.ZERO
	for i in 420:
		await physics_frame
		worst = maxf(worst, off_the_ground())
		if r.pos.y > top:
			top = r.pos.y
			crest = r.pos
		if i == 150:
			await h.shot("02_on_the_slope")
	h.key(KEY_W, false)
	ok(top > 0.9 and worst < 0.001 and r.pos.z > 50.0, "W held for seven seconds along the lane: up %.2f m and down again, the feet never more than %.4f m off the ground" % [top, worst])
	await put(crest.x, crest.z, PI)
	await h.shot("03_on_the_crest_looking_down")
	# a jump on the slope
	await put(-126.4, 34.0, PI)
	h.key(KEY_W, true)
	await h.ticks(20)
	var before: int = r.news_count
	h.key(KEY_SPACE, true)
	await h.ticks(10)
	await h.shot("04_a_jump_going_uphill")
	h.key(KEY_SPACE, false)
	var highest := 0.0
	for i in 60:
		await physics_frame
		highest = maxf(highest, r.pos.y - r.ground(r.place()))
	h.key(KEY_W, false)
	var said: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > before).map(func(n: Dictionary) -> String: return n["kind"])
	ok(said.has("jumped") and said.has("landed") and off_the_ground() < 0.001 and highest > 0.5, "Space while walking uphill: up %.2f m over the ground and down onto it again" % highest)
	# harvest on the slope: a plant of the field on the 9 m hill, at its edge by the lane, struck with the hand
	var best := -1
	var least := INF
	for c in r.field.cells_of(r.field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == "f12")):
		var d: float = r.field.centre(c).distance_to(Vector2(-123.0, 46.0))
		if d < least and r.field.base(c) > 0.6:
			least = d
			best = c
	ok(await h.go(r.field.centre(best) + Vector2(-1.5, 0), 0.5, 2400, true), "on foot to a plant that stands %.2f m up the hill" % r.field.base(best))
	await look(r.field.centre(best), 1.0)
	var cut: int = r.harvested
	h.button(true)
	for i in 400:
		if r.harvested >= cut + 2:
			break
		var at: int = r.aimed()
		if at < 0:
			h.turn_to(r.field.centre(best), 1.0)
		await physics_frame
		if i == 30:
			await h.shot("05_harvest_on_the_slope")
	h.button(false)
	ok(r.harvested >= cut + 2, "the mouse button held before it: %d plants cut on the slope, from %.2f m below the highest of them" % [r.harvested - cut, r.field.base(best) - r.pos.y])
	await h.shot("06_cut_on_the_slope")
	# the rocket at corn that stands higher: FIXTURE: the rocket is given
	r.tools = {"rocket": true}
	r.hold("rocket")
	await put(-127.6, 58.0, -PI * 0.5)                    # at the lane's far side, the hill and its corn to the east
	await look(Vector2(-118.0, 58.0), 1.3)
	r.pitch = Throw.pitch_for(r, 9.6, r.ground(Vector2(-118.0, 58.0)) - r.pos.y)      # FIXTURE: the look is set to where one that is thrown comes down up the hill (#272)
	var where: Vector3 = Throw.lands(r)["at"]
	var far: int = r.field.at(Vector2(where.x, where.z))
	ok(where.y > r.pos.y + 0.3, "from the lane a rocket is thrown at corn up the hill, %.1f m off" % r.field.centre(far).distance_to(r.place()))
	await h.shot("07_the_rocket_aimed_up_the_hill")
	cut = r.harvested
	before = r.news_count
	var stood: Array = r.patch(r.cell_of(far), r.rows("rocket")).filter(r.field.standing)
	h.button(true)                                     # held until it is away: the hand that cut a moment ago is not ready at once
	for i in 120:
		if not r.flying.is_empty():
			break
		await physics_frame
	h.button(false)
	for i in 120:
		await physics_frame
		if i == 32:
			await h.shot("08_the_rocket_lands_on_the_hill")
	var blast: Array = r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > before and n["kind"] == "blast")
	var up := 0.0
	for c: int in stood:
		up = maxf(up, r.field.base(c) - r.pos.y)
	ok(blast.size() == 1 and r.harvested > cut + 10 and up > 0.6, "a click: the rocket lands there and %d plants fall, the highest of them %.2f m above where one stands" % [r.harvested - cut, up])
	r.hold("hand")
	# the ridge: against it, and through its pass
	await put(-100.0, -144.0, 0.0)
	await h.shot("09_before_the_ridge")
	h.key(KEY_W, true)
	h.key(KEY_SPACE, true)
	await h.ticks(150)
	h.key(KEY_SPACE, false)
	h.key(KEY_W, false)
	ok(r.pos.z > -148.9 and r.plan.walkable(r.field.at(r.place())), "W and Space held against the rock for 150 ticks: at its foot still (z %.2f)" % r.pos.z)
	await put(-126.4, -142.0, 0.0)
	h.key(KEY_W, true)
	worst = 0.0
	top = 0.0
	for i in 520:
		await physics_frame
		worst = maxf(worst, off_the_ground())
		top = maxf(top, r.pos.y)
		if i == 200:
			await h.shot("10_in_the_pass")
	h.key(KEY_W, false)
	ok(r.pos.z < -172.0 and top > 2.0 and worst < 0.001, "W held through the pass: over its floor at %.2f m and out on the other side (z %.1f), the feet on the ground (%.4f m off at most)" % [top, r.pos.z, worst])
	await h.shot("11_beyond_the_ridge")
	# a gate on level ground, and the bridge
	await put(-58.4, -60.0, 0.0)
	h.key(KEY_W, true)
	await h.ticks(110)
	h.key(KEY_W, false)
	ok(r.region() == "ridge" and r.pos.y == 0.0, "through the second gate on foot: the gates stand on level ground")
	await h.shot("12_through_the_second_gate")
	await put(2.0, -72.0, -PI * 0.5)
	await h.shot("13_before_the_bridge")
	h.key(KEY_W, true)
	var deck := 0.0
	for i in 300:
		await physics_frame
		if r.pos.x > 6.5 and r.pos.x < 15.9:
			deck = maxf(deck, absf(r.pos.y))
		if i == 110:
			await h.shot("14_on_the_bridge")
	h.key(KEY_W, false)
	ok(r.pos.x > 20.0 and deck < 0.001, "W held over the bridge: across the creek on the deck")
	h.note("the end", {"tick": r.tick})
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
