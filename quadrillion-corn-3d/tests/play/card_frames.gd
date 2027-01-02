extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 45 (#278): the page of upgrades: a node looked at with the mouse, bought by a click, too dear, bought out, at the edges of the tree. Rendered:
##   [SIZE=1600x720] tests/play.sh card_frames
## FIXTURE: the money and what is owned are set here; tests/play/pen.gd and session.gd buy with what they earned.
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var r: RefCounted = null
var failures := 0

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func _initialize() -> void:
	run.call_deferred()

func whole(id: String) -> void:
	var c: Rect2 = main.tree.card.get_global_rect()
	ok(main.tree.card.visible and main.tree.card.id == id and root.get_visible_rect().encloses(c), "%s: its card is whole on the glass %s" % [id, c])

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.world_open = true
	main.title_first = false
	root.add_child(main)
	await process_frame
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	r = main.rules
	r.cents = 1000
	h.key(KEY_TAB, true)
	h.key(KEY_TAB, false)
	await h.ticks(30)
	await h.shot("01_the_page")
	await h.look_at_node("hand")
	whole("hand")
	ok(r.cents == 1000, "looked at")
	await h.shot("02_the_mouse_over_the_hand")
	ok(await h.buy("hand") and r.cents == 500, "bought by one click")
	await h.ticks(4)
	await h.shot("04_bought")
	await h.ticks(50)
	r.owned = {"hand": 1, "bag": 3, "quick": 3, "kettle": 2, "feet": 1, "wide": 2}
	r._add_up()
	r.cents = 6200
	await h.ticks(90)
	r.tools = {"rake": true, "vacuum": true, "rocket": true}
	for id: String in ["quick", "purse", "yield", "pots", "feet", "bag", "wide", "grip", "nozzle", "reload"]:
		await h.look_at_node(id)
		await h.ticks(20)
		whole(id)
		await h.shot("05_%s" % id)
		ok(r.cents == 6200, "ten of them were looked at on five pages, and $62 are still there")
	for t: String in ["rake", "vacuum", "gun", "rocket"]:
		r.tools[t] = true
	for u: Dictionary in r.data["upgrades"]:
		r.owned[u["id"]] = u["cents"].size() - 1 if u["cents"].size() > 1 else 0
	for id: String in ["grip", "nozzle", "hand"]:
		r.owned[id] = 1
	r._add_up()
	r.cents = 9000000
	for t: String in main.tree._tabs:
		await h.turn_page(t)
		main.tree.let_go()
		await h.ticks(60)
		await h.shot("06_page_%s" % t)
	print("play %s" % ("OK" if failures == 0 else "FAILED %d" % failures))
	await h.end(failures)
