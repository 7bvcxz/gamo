extends "res://tests/kit.gd"
## The page of upgrades is drawn anew when something on it is another, and only then (#275). Each circle and line of a page is a thing of its own for
## the graphics card, made again with each drawing; 60 times a second, for a page that stood still, the S23 showed 30 frames a second instead of 60.

const Boot := preload("res://scenes/main.tscn")
var main: Node
var drawn := 0
var card := 0
var drawn_all := 0

func _initialize() -> void:
	run.call_deferred()

## Some ticks go by with nobody touching anything: how often the page was drawn, and the card.
func still(ticks: int) -> Array:
	drawn = 0
	card = 0
	for i in ticks:
		await physics_frame
		await process_frame
	drawn_all += drawn
	return [drawn, card]

func run() -> void:
	main = Boot.instantiate()
	main.title_first = false
	root.add_child(main)
	for i in 5:
		await physics_frame
	var r: RefCounted = main.rules
	r.pen_at = r.PEN_GONE                    # FIXTURE: out of the first enclosure, with every upgrade bought but one
	r.tools = {"rake": true, "vacuum": true, "gun": true, "rocket": true}
	for u: Dictionary in r.data["upgrades"]:
		r.owned[u["id"]] = u["cents"].size()
	r.owned["bag"] = 1
	r._add_up()
	r.cents = 0
	main.show_now()
	var tree: Control = main.tree
	tree._front.draw.connect(func() -> void: drawn += 1)
	var under := [0]
	tree.draw.connect(func() -> void: under[0] += 1)
	tree.card.draw.connect(func() -> void: card += 1)
	main.page = "upgrades"
	main._show_page()
	await still(140)
	var n: Array = await still(60)
	ok(tree.visible and n[0] == 0, "a page that stands still is not drawn again (%d times in 60 ticks)" % n[0])
	r.cents = 100000000
	n = await still(60)
	ok(n[0] >= 1 and n[0] <= 3, "money comes, and it is drawn for that (%d times)" % n[0])
	ok(tree._breath.visible and r.can_buy("bag"), "the bag can be bought now, and what glows round it is drawn by itself")
	tree.pin("bag")
	n = await still(60)
	ok(n[0] >= 1 and n[0] <= 3 and n[1] >= 1 and n[1] <= 4 and tree.card.visible, "a card is brought: the page and the card are drawn for that (%d and %d times)" % n)
	n = await still(60)
	ok(n == [0, 0], "and then neither (%d and %d)" % n)
	tree.wanted.emit("bag")
	n = await still(90)
	ok(r.owned["bag"] == 2 and n[0] >= 18 and n[0] <= 45 and n[1] >= 1, "it is bought: its ring goes round for a third of a second, and what grew grows (%d and %d times)" % n)
	n = await still(60)
	ok(n == [0, 0], "and it stands still again (%d and %d)" % n)
	tree.turn_to("hand")
	n = await still(60)
	ok(n[0] >= 1, "another page: it is drawn (%d times)" % n[0])
	n = await still(60)
	ok(n == [0, 0], "and stands still (%d and %d)" % n)
	# all that the page draws is in what it looks at: each of these alone brings a drawing
	tree.turn_to("common")
	await still(60)
	r.cents = 0
	await still(30)
	for what: Array in [
			["a level", func() -> void: r.owned["bag"] += 1; r._add_up()],
			["another node", func() -> void: r.owned[r.data["upgrades"].filter(func(u: Dictionary) -> bool: return u["tab"] == "common" and u["id"] != "bag" and u["needs"].size() > 0)[-1]["id"]] = 0; r._add_up()],
			["a tool that is another's", func() -> void: r.tools.erase("rocket")],
			["the window", func() -> void: root.size = Vector2i(1500, 700)]]:
		(what[1] as Callable).call()
		n = await still(80)
		ok(n[0] >= 1, "%s is another, and the page is drawn (%d times)" % [what[0], n[0]])
	# an arrow leads somewhere, also when nothing has the focus
	tree.let_go()
	root.gui_release_focus()
	var e := InputEventKey.new()
	e.keycode = KEY_RIGHT
	e.physical_keycode = KEY_RIGHT
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await still(2)
	ok(root.gui_get_focus_owner() != null and root.gui_get_focus_owner().has_meta("id") and tree.card.visible, "with nothing in the focus an arrow comes to a node, and its card is there")
	ok(under[0] >= 5 and absi(under[0] - drawn_all) <= 3, "what lies under the nodes is drawn with them (%d, %d)" % [under[0], drawn_all])
	part("the end")
	done("still", ["the end"])
