extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 65 (#298): the crescent scythe, the chain spark and the returning disc as they look: on their stands along the side wall under their boards,
## in the hand, and what each shows when it is used. FIXTURE: the tools are given and the player is set down; the sweep, the spark's way and the
## disc's flight are the rules' own.
## Rendered: tests/play.sh trio_frames      THEME=<id>      SIZE=960x432 FINGERS=1
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	main.settings.calm = true
	await h.ticks(20)
	var theme := OS.get_environment("THEME")
	if theme != "":
		main.set_paused(true)
		main.wardrobe.wear(StringName(theme))
		for i in 3000:
			await process_frame
			if not main.wardrobe.busy():
				break
		main.set_paused(false)
		await h.ticks(20)
		ok(main.wardrobe.worn() == StringName(theme), "it is worn: %s" % main.wardrobe.worn())
	var r: RefCounted = main.rules
	r.pen_at = r.PEN_GONE
	main.touch.visible = OS.get_environment("FINGERS") == "1"
	var view: Node3D = main.view
	# the house as one comes in, nothing owned: the side wall's three stands, their boards, and the price tags of the six cheapest
	r.pos = Vector3(0.6, 0.0, 6.0)
	r.yaw = PI * 0.62
	r.pitch = 0.04
	r.going = Vector2.ZERO
	view.resync()
	await h.ticks(30)
	await h.shot("01_side_wall")
	var tags: Array = view._tags.filter(func(g: Dictionary) -> bool: return (g["price"] as Label3D).visible).map(func(g: Dictionary) -> String: return (g["price"] as Label3D).text)
	ok(tags.size() == view.TAGS and tags.has("$250") and tags.has("$1,200") and tags.has("$900"), "the tags of the six cheapest are out: %s" % [tags])
	r.pos = Vector3(0.0, 0.0, 5.6)
	r.yaw = PI
	view.resync()
	await h.ticks(20)
	await h.shot("02_from_the_door")
	for t: Dictionary in r.data["tools"]:
		if t["id"] != "hand":
			r.tools[t["id"]] = true
	var edge: Dictionary = r.field.clusters[0]
	var before := Vector3(float(edge["x"]), 0.0, float(edge["z"]) + 7.0)
	var n := 3
	for id: String in ["crescent_scythe", "chain_spark", "returning_disc"]:
		r.pos = before + Vector3((n - 3) * 6.0, 0.0, 0.0)      # each before corn of its own
		r.pos.y = r.ground(r.place())
		r.yaw = 0.0
		r.pitch = -0.10
		r.going = Vector2.ZERO
		r.hold(id)
		view.resync()
		await h.ticks(40)
		main.set_physics_process(false)
		await h.shot("%02d_%s_in_hand" % [n, id])
		main.set_physics_process(true)
		ok(view._glove.visible and view._gears.has(id), "%s is in the hand" % id)
		var cut0: int = r.harvested
		main._taps = true
		await h.ticks(5 if id != "returning_disc" else 14)
		var d: Dictionary = view.arsenal.drawn()
		if id == "crescent_scythe":
			ok(d["flash"] == "swept" and float(d["flash_alpha"]) > 0.2, "the sweep is drawn (%.2f bright)" % d["flash_alpha"])
		elif id == "chain_spark":
			ok(d["flash"] == "spark" and int(d["branches"]) == int(r.value("chain_spark.jumps")) + 1, "the spark's way is drawn, %d branches" % d["branches"])
		else:
			ok(d["disc"] == true and (d["disc_at"] as Vector3).distance_to(r.pos) > 2.0 and view._gear.mesh == view._thrown, "the disc is in the air, %.1f m out, and the hand holds its grip alone" % (d["disc_at"] as Vector3).distance_to(r.pos))
		main.set_physics_process(false)                    # the moment is held for the picture
		await h.shot("%02d_%s_used" % [n + 1, id])
		main.set_physics_process(true)
		await h.ticks(200)
		d = view.arsenal.drawn()
		var struck: int = r.news.filter(func(b: Dictionary) -> bool: return b["kind"] in ["hit", "harvested"] and b.get("by") == id).size()
		ok(d["flash"] == "" and d["disc"] == false and struck > 4 and (id != "returning_disc" or (r.harvested > cut0 and view._gear.mesh != view._thrown)), "afterwards nothing of it is left in the air; %d blows, %d plants cut" % [struck, r.harvested - cut0])
		n += 2
	ok(view.arsenal.get_child_count() == 0, "and the farm has no node of theirs left")
	main._press("tools")
	await h.ticks(12)
	await h.shot("09_page_of_ten")
	main._go_on()
	await h.end(failures)
