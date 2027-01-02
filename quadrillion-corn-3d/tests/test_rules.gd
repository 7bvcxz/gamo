extends "res://tests/kit.gd"
## The save, and the numbers the owner has confirmed. Every variable of the rules comes back, through the player's own kind of file.

## Every variable that is not in the save by its own name, and why.
const NOT_SAVED := {"queued": "saved, but true for a fifth of a second only: tests/test_save.gd puts games away in the middle of anything and finds it", "lance_at": "saved, but only who has fired the solar lance has one: tests/test_lance.gd", "spinning": "never saved: a farm that is opened finds the reapers still (tests/test_orbit.gd)", "reaped": "not saved: which plant the reapers have just been through is over in half a second (tests/test_orbit.gd)", "spare": "saved, but only a farm with more than the five first tools has one: tests/test_arsenal.gd", "later": "written into `tools` and `gifts` again, and only a save of a later build has any: tests/test_arsenal.gd", "later_owned": "written into `owned` again, the same way: tests/test_arsenal.gd", "bot": "saved by itself (robot.gd to_save): tests/test_robot.gd", "robot": "saved, but only a world of regions has one: tests/test_robot.gd", "porter": "saved, but only a world of regions has one: tests/test_porter.gd", "porter_bot": "saved by itself (porter.gd to_save): tests/test_porter.gd", "data": "the data", "solids": "made from the data", "heights": "with them", "field": "its plants are saved as field_hp, the rest is made from the data", "luck": "saved as its seed and its state",
	"extra": "follows from what is owned", "qa": "how the game was opened: a QA run has a file of its own", "news": "what the screen has shown already", "news_count": "the count of it",
	"used": "whether the press that is down has done its work: a farm is read with the hands off",
	"asks": "what the first run asks for: follows from the plan", "pen": "the enclosure's pieces, from the plan: made in begin()", "before_pen": "whether the save was older than the enclosure: read, never written",
	"_none_at": "where it was last asked what lies about", "_none_in": "and how far one can go from there before anything is in reach: asked anew", "_about_at": "where it was last asked what stands about, for the corn that lies", "_about_reach": "and for which reach", "_about": "and the answer", "_about_rough": "and whether there is water or rock about", "_near_from": "where it was last looked what lies about", "_near_reach": "and for which reach", "_near_lie": "and what did", "_kept_when": "for whom and when it was last asked what a fence or a wall is before", "_kept": "and the answers", "_near_at": "where it was last asked what stands near the body: asked anew", "_near_solids": "and the answer", "_near_fences": "and the answer", "runs": "whether the last step was a run: what the hands ask for now", "over_fence": "whether the body is over a low fence: from where it is", "slips": "which way one slips off its top: found anew", "guide_last": "what of the first run was done last: for the screen, for a second", "moved_at": "the tick of the last move towards what is asked; a save that is read starts it anew", "_seen": "and what it was known by", "named": "the upgrades of the data by their name: made in begin(), never saved", "paged": "and their pages", "old_land": "whether the save was of the map before the starter field: read, never written", "landmarks": "the trees and large rocks, from the plan and the map: made in begin(), never saved; tests/test_landmarks.gd", "fences": "the pieces of fence, from the plan: made in begin(), never saved; tests/test_gates.gd", "fence_high": "how high each piece stands now: it follows from the ledger; tests/test_gates.gd", "gifts_now": "what each field gives, by its place: it follows from `gives` and the data; tests/test_gifts.gd", "plan": "the world of regions, where the data asks for it (#257): made in begin() from the data, never saved; tests/test_world.gd", "carried": "whether the save was of another world and carried over field by field: read, never written; tests/test_world.gd", "came_from": "which rules of money the save was written under: read, never written", "econ": "saved, and always the newest in a running game: tests/test_save.gd reads a save from before it"}

func _init() -> void:
	_confirmed()
	_save_and_back()
	done("rules", ["confirmed", "save"])

## design/DESIGN.md has a table of the numbers with who decided them. Each row is a key of data/rules.json: they cannot tell two things.
func _confirmed() -> void:
	var data := rows()
	var found := 0
	for line in FileAccess.get_file_as_string("res://design/DESIGN.md").split("\n"):
		var cells := Array(line.split("|")).map(func(c: String) -> String: return c.strip_edges())
		if cells.size() < 5 or not String(cells[1]).begins_with("`"):
			continue
		var at: Variant = data
		for k in String(cells[1]).trim_prefix("`").trim_suffix("`").split("."):
			at = at[k.to_int()] if at is Array else (at as Dictionary).get(k)
		found += 1
		if var_to_str(at if not at is float or at != floorf(at) else int(at)) != String(cells[2]) and JSON.stringify(at) != String(cells[2]) and not (at is Array and at == JSON.parse_string(String(cells[2]))):
			ok(false, "%s is %s in the data and %s in DESIGN.md" % [cells[1], JSON.stringify(at), cells[2]])
	ok(found >= 10, "the %d numbers of DESIGN.md are those of the data" % found)
	part("confirmed")

func variables(r: RefCounted) -> Dictionary:
	var out := {"luck.state": str(r.luck.state), "field.hp": var_to_str(r.field.hp).sha256_text(), "field.cut": var_to_str(r.field.cut), "field.lies": var_to_str(r.field.lies).sha256_text(), "field.lies_in": var_to_str([r.field.lying, r.field.lies_in, r.field._heaps])}
	for p in r.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not NOT_SAVED.has(p["name"]):
			out[p["name"]] = var_to_str(r.get(p["name"]))
	return out

func _save_and_back() -> void:
	# a run in the middle of everything: in the air, a batch on, popcorn waiting, plants half cut
	var r := fresh()
	stand_before(r, front(r))
	steps(r, 200, {"harvest": true, "look": Vector2(0.001, 0.0002)})
	r.corn += 33                                     # one batch pops, one waits, the rest stays in the bag
	r.popcorn = 4
	r.cents = 9007199254740993
	r.tray = 3
	r.sold = 7
	r.made = 7
	r.pos = beside(r, "machine", 1.7)
	r.luck.randi()
	r.cents += 500 + 500 + 3000
	ok(r.buy("hand") and r.buy("bag") and r.buy("quick"), "three upgrades are bought")
	r.tools = {"rake": true}
	r.gifts = {"rake": true}
	r.looked = 10000
	ok(r.hold("rake"), "a tool is in the hand")
	r.ammo = 4
	r.clip = 6
	r.data["stall"]["cents"] = 1111                      # a price with a bonus that leaves parts of a cent
	var cut: PackedByteArray = r.field.hp.duplicate()    # and a field that is wholly cut
	for i in cut.size():
		cut[i] = 0 if r.field.cluster_of[i] == 2 else cut[i]
	r._regrow(cut)
	r._count_up()
	r._find(1, "done")                                   # as the rules do when a field's last plant falls: what it gave is known (#260)
	r.cleared_at = {"f02": r.tick - 5}
	r._pay(1111)
	r.shots = [[9.5, 1.25, -2.0, 0.5, 2.0, -20.0, r.tick + 60]]
	r.flying = [{"from": [0.5, 1.5, 0.25], "way": [0.25, 18.0, -3.5], "drop": 14.0, "fired": r.tick}]
	steps(r, 9, {"move": Vector2(0.4, -0.9)})
	r.flung = {"x": r.pos.x, "z": r.pos.z - 3.0, "dx": 0.0, "dz": -1.0, "gone_m": 3.0, "pass": 0, "fired": r.tick, "struck": []}      # (#298) and a disc in the air
	r.wave = {"x": r.pos.x, "z": r.pos.z, "y": r.pos.y, "fired": r.tick}      # (#299) and a quake's wave going out
	r.tray = 3
	for id: int in r.field.cells_of(1).slice(50, 60):                   # and corn on the ground, some of it still falling (#279)
		r.field.lay(id)
	r.falling = [[r.field.cells_of(1)[70], r.tick + 30], [r.field.cells_of(1)[71], r.tick + 31]]
	steps(r, 1, {"jump": true, "harvest": true})
	r.tray = 3
	r.zone = 1
	r.pen_at = 4                                          # (in the world of rings it means nothing, and is kept all the same)
	var other := variables(fresh(2))
	var now := variables(r)
	for k in now:
		if now[k] == other[k] and k != "ledger" and k != "gives":      # (and what each field gives is dealt as the data has it in that world: tests/test_gifts.gd saves a deal and reads it in the world of regions)      # the ledger of keys is empty in the published world of two rings, which this run is in: tests/test_keys.gd saves it and reads it in the world of regions
			ok(false, "at the save %s is the same as in a new game: play on until it changes, or it is not tested here" % k)
	const FILE := "user://test_rules_save.json"
	ok(Save.write(r.to_save(), FILE), "the save is written")
	var again := fresh(2)
	again.from_save(Save.read(FILE))
	var back := variables(again)
	for k in now:
		if back[k] != now[k]:
			ok(false, "%s comes back as %s, and was %s (is it in SAVED?)" % [k, back[k], now[k]])
	ok(back == now, "all %d variables come back" % now.size())
	for one in [r, again]:
		steps(one, 400, {"move": Vector2(0.3, 1.0).limit_length(1.0), "harvest": true, "look": Vector2(0.01, 0.0)})
	ok(variables(r) == variables(again), "four hundred ticks on, the run read back is the run that went on")
	# nonsense in it
	var old := fresh()
	old.from_save({"tick": 5000, "corn": "many", "field_hp": PackedByteArray([1, 2, 3])})
	ok(old.tick == 5000 and old.corn == 0 and old.field.cut[0] == 0, "an old save keeps what it has, and the rest begins as in a new game")
	old = fresh()
	var hp: PackedByteArray = old.field.hp.duplicate()
	hp[old.field.cluster_of.find(0)] = 100
	old.from_save({"field_hp": hp})
	ok(old.field.hp[old.field.cluster_of.find(0)] == 0, "a plant where no field is does not come from a file")
	for text in ["{\"schema\": 999, \"rules\": {\"tick\": 1}}", "{\"schema\": null, \"rules\": {}}", "{\"schema\": 1, \"ru"]:
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		ok(Save.read(FILE).is_empty() and Save.read(FILE).is_empty(), "a save that is not this game's is not read: %s" % text.left(16))
	ok(not FileAccess.file_exists(FILE + ".kept-4") and FileAccess.file_exists(FILE + ".kept-3"), "each of them is kept once")
	for x in ["", ".kept", ".kept-2", ".kept-3"]:
		Save.clear(FILE + x)
	part("save")
