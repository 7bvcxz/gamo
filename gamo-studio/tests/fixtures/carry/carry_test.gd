extends SceneTree
## The SDK's helper (sdk/godot/studio/carry.gd) on a small scene: what it carries, what it refuses, and that it says which. Run by
## tests/unit/sdk30.test.mjs in a scratch project: godot --headless --path <dir> --script res://carry_test.gd -- <abs carry.gd>
const Thing := preload("res://thing.gd")
var bad := 0
func ok(c: bool, what: String, detail: Variant = "") -> void:
	print("%s %s%s" % ["ok" if c else "BAD", what, "" if c else " -- %s" % str(detail)])
	bad += 0 if c else 1

func scene() -> Node2D:
	var t: Node2D = Thing.new()
	t.name = "Thing"
	root.add_child(t)
	return t

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var carry: RefCounted = load(OS.get_cmdline_user_args()[0]).new()
	var made := {"res://part.gd": func() -> RefCounted: return Thing.Part.new("made")}
	var leave := {"thing.gd:wall_ms": "the wall clock", "thing.gd:heard": "counted by a function written in place"}
	var o := {"leave": leave, "make": made}
	var a := scene()
	a.play()
	a.play()
	var data: Dictionary = carry.pack([a], o)
	ok(not data.has("error"), "a small scene is carried", data.get("error"))
	data = JSON.parse_string(JSON.stringify(data))        # as a checkpoint travels
	var print0: String = carry.fingerprint([a], o)
	a.play()
	ok(carry.fingerprint([a], o) != print0, "the fingerprint moves with the game")
	var after: String = carry.fingerprint([a], o)
	var straight := [a.coins, a.share, a.words, a.at_cells, a.position, a.get_node("Child").rotation, a.chosen.amount, a.luck.state, a.machines]
	root.remove_child(a)
	a.free()
	var b := scene()
	b.play()                                               # a rebuilt scene that has gone its own way
	b.add_part("another")
	b.parts.pop_back()
	b.chosen = b.parts[0]
	var why: String = carry.unpack([b], data, o)
	ok(why == "", "it is set into the scene rebuilt", why)
	ok(carry.fingerprint([b], o) == print0, "and is the same to the bit: numbers, containers, objects, the generator, the engine's properties")
	ok(is_same(b.machines[0], b.by_kind["cooker"][0]) and is_same(b.machines, b.same_list) and not is_same(b.machines[0], b.machines[1]) and b.machines.is_typed(), "a dictionary and a list that two variables hold are one after it, and two are two")
	ok(b.words.is_typed() and b.at_cells.is_typed(), "a typed list stays typed")
	ok(b.chosen == b.parts[0] and b.chosen.owner_of.get_ref() == b, "two variables that held one object hold one, and a weak reference refers to the scene that is there now")
	b.on_tap.call("second")
	ok(b.parts.size() == 2, "a function of the game's own is called on the new scene")
	b.parts.pop_back()
	b.chosen = b.parts[0]
	b.play()
	ok([b.coins, b.share, b.words, b.at_cells, b.position, b.get_node("Child").rotation, b.chosen.amount, b.luck.state, b.machines] == straight, "played on, it goes where the first one went", [b.coins, straight[0]])
	ok(carry.fingerprint([b], o) == after, "to the bit, though two variables now hold a constant of the script: a constant is nobody's")
	# a clock that runs and an eye that eases: neither is a variable or a property
	b.get_node("Bell").start(2.5)
	b.get_node("Bell").wait_time = 9.0
	b.get_node("Eye").position = Vector2(400, 0)
	b.get_node("Eye").force_update_scroll()
	b.get_node("Eye").reset_smoothing()
	b.get_node("Eye").position = Vector2(900, 0)
	b.get_node("Eye").force_update_scroll()
	var eased: Vector2 = b.get_node("Eye").get_screen_center_position()
	var clocks: Dictionary = carry.pack([b], o)
	root.remove_child(b)                  # one camera looks at a time
	var again := scene()
	ok(carry.unpack([again], clocks, o) == "", "a running timer and an easing camera are carried")
	ok(is_equal_approx(again.get_node("Bell").time_left, 2.5) and again.get_node("Bell").wait_time == 9.0, "the timer goes on from what it had left", again.get_node("Bell").time_left)
	ok(again.get_node("Eye").get_screen_center_position().distance_to(eased) < 1.0 and again.get_node("Eye").position == Vector2(900, 0) and eased.x < 899.0, "the camera is where it was on its way, and goes where it was going", [eased, again.get_node("Eye").get_screen_center_position()])
	# the look of a screen: what is not back is named
	var was: Dictionary = carry.look(again, {"thing.gd:heard": "a count"})
	ok(carry.apart(was, carry.look(again, {"thing.gd:heard": "a count"})).is_empty() and carry.apart(was, JSON.parse_string(JSON.stringify(was))).is_empty(), "a screen is like itself, also when it was written to a file")
	again.heard += 5
	again.coins += 1
	again.get_node("Page/Press").position.x = 90
	var says: String = "; ".join(carry.apart(was, carry.look(again, {"thing.gd:heard": "a count"})))
	ok(says.contains("Press at") or says.contains("Button at [90"), "a button that lies elsewhere is told", says)
	ok(says.contains("thing.gd:coins is") and not says.contains("heard"), "a variable that is another is told, and one that may differ is not", says)
	again.get_node("Page/Press").disabled = true
	again.get_node("Page").visible = false
	says = "; ".join(carry.apart(was, carry.look(again, {"thing.gd:heard": "a count"})))
	ok(says.contains("to touch"), "a button that is gone is told", says)
	root.remove_child(again)
	again.free()
	root.add_child(b)
	# an object the rebuilt scene does not have is made, by the adapter's word where its script needs arguments
	b.add_part("second")
	ok(String(carry.pack([b], {"leave": leave}).get("error", "")).contains("part.gd, whose script cannot be made without arguments"), "what could not be made again is refused when it is saved, by the name of who holds it")
	var two: Dictionary = carry.pack([b], {"leave": leave, "rebuilt": ["res://part.gd"]})
	var c := scene()
	ok(carry.unpack([c], two, {"leave": leave}).contains("cannot be made without its arguments"), "an object that needs arguments is refused with its name when the adapter does not say how to make it")
	root.remove_child(c)
	c.free()
	c = scene()
	var how: String = carry.unpack([c], two, o)
	ok(how.contains("connected signals"), "an object the game had connected and a new one has not is refused, not carried deaf", how)
	root.remove_child(c)
	c.free()
	# what cannot be carried is named
	c = scene()
	c.on_tap = func(_n: String) -> void: pass
	ok(String(carry.pack([c], o).get("error", "")).contains("thing.gd:on_tap"), "a function written in place is refused by the name of its variable")
	c.on_tap = Callable()
	c.create_tween().tween_property(c, "position:x", 5.0, 1.0)
	ok(String(carry.pack([c], o).get("error", "")).contains("a tween is running"), "a running tween is refused")
	root.remove_child(c)
	c.free()
	# only: the nodes given and what they hold; a reference to any other node has to be named
	var d := scene()
	d.set_meta("x", 1)
	d.on_tap = Callable()
	d.play()
	var only := {"only": true, "leave": leave, "make": made}
	ok(String(carry.pack([d], only).get("error", "")).contains("thing.gd:paper"), "with only, what the engine made has to be named in leave", carry.pack([d], only).get("error"))
	only["leave"] = leave.merged({"thing.gd:paper": "drawn at start", "thing.gd:parts": "their own", "thing.gd:chosen": "their own", "thing.gd:on_tap": "the game's own function"})
	var part: Dictionary = carry.pack([d], only)
	ok(not part.has("error") and (part["props"] as Dictionary).is_empty(), "with only, no engine property is carried", part.get("error"))
	only["keep"] = {"thing.gd": ["coins"]}
	ok((carry.pack([d], only)["vars"]["n0"] as Dictionary).keys() == ["coins"], "keep names the variables carried of a view")
	# objects no variable holds, given in the same order
	var loose: RefCounted = Thing.Part.new("loose")
	loose.amount = 5.5
	var g: Dictionary = carry.pack([d], only.merged({"objects": [loose]}))
	var other: RefCounted = Thing.Part.new("x")
	ok(carry.unpack([d], g, only.merged({"objects": [other]})) == "" and other.amount == 5.5 and other.name_of == "loose", "an object given beside the nodes is carried")
	# digests and the ring
	ok(carry.rest(d, ["wall_ms"]) == carry.rest(d, ["wall_ms"]) and carry.rest(d).length() == 16, "a digest of the plain variables")
	var none: String = carry.rest(d)
	d.later = 3
	var three: String = carry.rest(d)
	d.later = d
	ok(three != none and carry.rest(d) == none, "a variable that held nothing when it was first asked is in it once it holds something, and an object still is not")
	d.later = null
	var fresh: RefCounted = carry.get_script().new()
	d.later = d
	ok(fresh.rest(d) == none, "and a digest first asked while it held an object is the same one")
	d.later = null
	var kept: Array = d.parts
	d.parts = []
	var early: RefCounted = carry.get_script().new()
	var first: String = early.rest(d)
	d.parts = kept
	ok(early.rest(d) == first and fresh.rest(d) == first, "and so is one first asked while a list of objects was still empty")
	d.later = [{"at": 3}]
	var plain: String = early.rest(d)
	d.later = [{"at": 3, "who": d}]
	ok(plain != first and early.rest(d) == first, "a list that is plain now and holds an object then is in it only while it is plain")
	d.later = null
	var ring: RefCounted = carry.Ring.new()
	ring.size = 3
	for i in 5:
		ring.add("e", i, {"i": i})
	ok(ring.window() == {"oldest": 3, "last": 5, "size": 3} and ring.since(4).size() == 1 and ring.since(0).size() == 3, "the ring keeps the last and says which", ring.window())
	ok(carry.pick({"a": {"b": 2}}, "a.b") == {"value": 2} and carry.pick({"a": {}}, "a.c").has("error"), "a value by its path, or why not")
	# a long row (a field of plants: a byte each) is pressed together on its way, and a short value is written as it always was
	var row := PackedByteArray()
	row.resize(300000)
	for i in 300000:
		row[i] = 3 if i % 977 < 900 else i % 4
	var long: String = carry._bytes(row)
	ok(long.length() < 30000 and carry._value(long) == row, "a row of 300,000 plants travels in a tenth of its size and comes back to the byte", long.length())
	ok(carry._bytes(7) == Marshalls.raw_to_base64(var_to_bytes(7)) and carry._value(Marshalls.raw_to_base64(var_to_bytes(row))) == row, "a small value is written as before, and a checkpoint of before is still read")
	for n in [b, d]:
		n.free()
	print("carry %s" % ("OK" if bad == 0 else "FAILED %d" % bad))
	quit(bad)
