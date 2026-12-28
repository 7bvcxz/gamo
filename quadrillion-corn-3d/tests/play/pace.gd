extends SceneTree
## A projection, not play and not a person: a scripted pair of hands works the loop for MINUTES of the game's time and buys the cheapest thing it can
## reach at each visit to the stall. Real inputs, nothing drawn. BUY=0 never buys, to compare with.
##   PLAY_ARGS="--fixed-fps 60" tests/play.sh pace
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var failures := 0
var h: RefCounted = null

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.view.visible = false
	root.disable_3d = true
	h = Hands.new(self, main, "")
	var r: RefCounted = main.rules
	var minutes := float(OS.get_environment("MINUTES")) if OS.get_environment("MINUTES") != "" else 10.0
	var buys := OS.get_environment("BUY") != "0"
	var m := Vector2(r.data["machine"]["x"], r.data["machine"]["z"])
	var s := Vector2(r.data["stall"]["x"], r.data["stall"]["z"])
	var per_minute: Array = []
	var earned := 0
	var round_no := 0
	while r.tick < minutes * 3600:
		round_no += 1
		var bag: int = [10, 20, 30][mini(round_no, 3) - 1]
		if round_no > 1 and not await h.go(r.field.centre(h.nearest_plant(r.place())), 2.0):
			print("FAIL no way to the corn")
			failures += 1
			break
		await h.cut_until(bag)
		if not await h.go(m, 2.3):
			print("FAIL no way to the machine")
			failures += 1
			break
		var most: int = r.tick + 3600
		while (r.popping_until != 0 or r.tray > 0) and r.tick < most:       # it waits for all of it: a person may well go on cutting
			await physics_frame
		if not await h.go(s, 2.5):
			print("FAIL no way to the stall")
			failures += 1
			break
		await h.ticks(3)
		earned = 0
		for id: String in r.owned:
			for i in r.level(id):
				earned += int(r.upgrade(id)["cents"][i])
		earned += r.cents
		h.note("round", {"n": round_no, "corn": r.harvested, "earned_dollars": earned / 100})
		while buys:
			var can: Array = r.data["upgrades"].filter(func(u: Dictionary) -> bool: return r.can_buy(u["id"]))
			if can.is_empty():
				break
			can.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return r.price(a["id"]) < r.price(b["id"]))
			var id: String = can[0]["id"]
			var cost: int = r.price(id)
			if not await h.buy(id):
				print("FAIL %s was not bought" % id)
				failures += 1
				break
			h.note("bought", {"id": id, "level": r.level(id), "dollars": cost / 100})
		if main.page != "":
			await h.close_page()
	h.write(OS.get_environment("PLAY_OUT") + "/pace%s.json" % ("" if buys else "_without"), {"buys": buys, "corn": r.harvested, "earned_dollars": earned / 100, "note": "a projection by a scripted player, not a person"})
	print("play %s" % ("OK" if failures == 0 else "FAILED"))
	await h.end(failures)
