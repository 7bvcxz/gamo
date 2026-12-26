extends SceneTree
## The save file: round trip at the limits, byte-stable encoding, size, every kind
## of damage refused WITHOUT touching the live game or the files, atomic writes,
## the previous file as a fallback, quarantine instead of silent reset.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const Num = preload("res://scripts/Num.gd")

const TMP := "user://test_save_tmp.json"

func _clean() -> void:
	for suffix in ["", ".tmp", ".bak", ".erased"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP + suffix))
	var dir := DirAccess.open("user://")
	if dir != null:
		for f in dir.get_files():
			if f.begins_with("test_save_tmp.json.corrupt-"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))

func _game() -> Sim:
	var s := Sim.new()
	s.enter_area("test_plot")
	s.pos = Vector2(72.5, 23.25)
	for i in range(0, 3000, 7):
		s.cut_plant(i)
	for n in 14:
		s.pick_up(int(s.drops[n]["id"]))
	s.sell(100)
	for n in 4:
		s.pick_up(int(s.drops[n]["id"]))
	s.levels[3] = 4
	s.tick = 123456
	s.money = 9007199254740993          # 2^53 + 1: a double cannot hold this
	return s

func _try(k, text: String, want: String, what: String) -> void:
	var r: Dictionary = Store.decode(text)
	k.ok(not r["ok"] and r["sim"] == null, "refused: " + what)
	k.ok(str(r["error"]).to_lower().contains(want.to_lower()), "  and it says why (%s) -- got '%s'" % [want, r["error"]])

func _initialize() -> void:
	var k := Kit.new("test_save")
	_clean()
	# --- namespace --------------------------------------------------------------------------
	k.ok(Defs.SAVE_FILE.contains("quadrillion_corn"), "the save file is named for this game (the web origin is shared)")
	k.eq(str(ProjectSettings.get_setting("application/config/custom_user_dir_name")), Defs.SLUG, "and lives in its own user directory")
	# --- round trip ------------------------------------------------------------------------------
	var s: Sim = _game()
	k.eq(s.check_invariants(), [], "the game being saved is consistent")
	var text: String = Store.encode(s)
	var r: Dictionary = Store.decode(text)
	k.ok(r["ok"], "a fresh save decodes (%s)" % r["error"])
	var t: Sim = r["sim"]
	k.eq(t.state_hash(), s.state_hash(), "the loaded game has the same state hash")
	k.eq(t.money, 9007199254740993, "money above 2^53 survives exactly")
	k.eq(t.tick, 123456, "the tick is restored exactly (nothing accrues while the game was closed)")
	k.near(t.pos.x, 72.5, 0.001, "position x")
	k.near(t.pos.y, 23.25, 0.001, "position y")
	k.eq(t.carried, s.carried, "carried")
	k.eq(t.sold, s.sold, "sold")
	k.eq(t.picked, s.picked, "picked per area")
	k.eq(t.levels, s.levels, "upgrade levels")
	k.eq(t.drops.size(), s.drops.size(), "ears on the ground")
	k.eq(t.world.count_cut("test_plot"), s.world.count_cut("test_plot"), "cut plants")
	k.eq(t.check_invariants(), [], "the loaded game is consistent")
	k.eq(Store.encode(t), text, "re-encoding a loaded save gives the same bytes (canonical)")
	# the cut plants are the same plants
	var same: bool = true
	for cy in 6:
		for cx in 8:
			var a: Array = s.world.chunk("test_plot", cx, cy)
			var b: Array = t.world.chunk("test_plot", cx, cy)
			for i in a.size():
				if a[i]["cut"] != b[i]["cut"] or a[i]["uid"] != b[i]["uid"]:
					same = false
	k.ok(same, "every plant is cut or not exactly as before")
	# --- limits ---------------------------------------------------------------------------------------
	var lim := Sim.new()
	lim.money = Defs.MONEY_MAX
	var rl: Dictionary = Store.decode(Store.encode(lim))
	k.ok(rl["ok"] and rl["sim"].money == Defs.MONEY_MAX, "money at MONEY_MAX round-trips")
	# --- size: sparse, not per plant --------------------------------------------------------------------------
	var full := Sim.new()
	full.enter_area("test_plot")
	for i in 3000:
		full.cut_plant(i)
	var big: String = Store.encode(full)
	var budgets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://perf/budgets.json"))
	k.ok(big.length() < int(budgets["save_bytes_max_full_plot"]) + 3000 * 64, "a fully cut 3000-plant area plus 3000 ears saves in %d bytes" % big.length())
	var cut_only := Sim.new()
	cut_only.enter_area("test_plot")
	for i in 3000:
		cut_only.world.cut_plant("test_plot", i)
		cut_only.world.cut_count["test_plot"] = cut_only.world.count_cut("test_plot")
	var sparse_len: int = Store.encode(cut_only).length()
	k.ok(sparse_len < int(budgets["save_bytes_max_full_plot"]), "the cut structure of a fully cleared 3000-plant area is %d bytes (compacted per chunk)" % sparse_len)
	var rf: Dictionary = Store.decode(big)
	k.ok(rf["ok"] and rf["sim"].drops.size() == 3000, "and the big one loads back (%s)" % rf["error"])
	# --- damage is refused, the live game is not touched ----------------------------------------------------------------
	_try(k, "", "not a json", "an empty file")
	_try(k, text.substr(0, text.length() / 2), "not a json", "a truncated file")
	_try(k, "[1,2,3]", "not a json", "an array")
	var f: Dictionary = JSON.parse_string(text)
	var flipped: Dictionary = f.duplicate()
	flipped["payload"] = (f["payload"] as String).replace("\"carried\":", "\"carried\": ")
	_try(k, JSON.stringify(flipped), "checksum", "a payload changed by one space")
	var wrong: Dictionary = f.duplicate()
	wrong["sha256"] = "0".repeat(64)
	_try(k, JSON.stringify(wrong), "checksum", "a wrong checksum")
	for key in ["schema", "generator", "payload", "sha256"]:
		var m: Dictionary = f.duplicate()
		m.erase(key)
		_try(k, JSON.stringify(m), "missing", "a file without '%s'" % key)
	var newer: Dictionary = f.duplicate()
	newer["schema"] = Defs.SAVE_SCHEMA + 1
	_try(k, JSON.stringify(newer), "newer", "a save from a newer version")
	var older: Dictionary = f.duplicate()
	older["schema"] = 0
	_try(k, JSON.stringify(older), "older", "an old schema with no migration")
	var gen: Dictionary = f.duplicate()
	gen["generator"] = Defs.GENERATOR_VERSION + 1
	_try(k, JSON.stringify(gen), "generator", "a save from another world generator")
	# a payload that is valid JSON with a CORRECT checksum but wrong content: each rule on its own
	var base: Dictionary = JSON.parse_string(f["payload"])
	var cases: Array = [
		["money", 1.5, "exact integer", "money as a fraction"],
		["money", 9007199254740993, "exact integer", "money as a bare JSON number above 2^53 (a double: digits already lost)"],
		["money", "-1", "outside", "negative money"],
		["money", str(Defs.MONEY_MAX + 1), "outside", "money above the ceiling"],
		["money", "12a", "exact integer", "money that is not a number"],
		["money", "007", "exact integer", "money with leading zeros"],
		["carried", Defs.START_CAPACITY + 1, "outside", "more carried than the basket holds"],
		["carried", -1, "outside", "negative carried"],
		["sold", str(Defs.TOTAL_CORN + 1), "outside", "more sold than the world has"],
		["tick", "-5", "outside", "a negative tick"],
		["area", "nowhere", "unknown area", "an unknown area"],
		["pos", [1], "bad pos", "a position with one coordinate"],
		["pos", ["a", 2], "bad pos", "a position that is not numeric"],
		["levels", [0, 0], "levels", "the wrong number of upgrade levels"],
		["picked", {"nowhere": "1"}, "unknown area", "picked naming an unknown area"],
		["picked", {"test_plot": "99999"}, "within the area", "picked above the area's total"],
		["cut", {"test_plot": {"99:99": "full"}}, "outside", "a chunk outside the area"],
		["cut", {"test_plot": {"0:0": "00"}}, "wrong size", "a chunk bitset of the wrong size"],
		["cut", {"test_plot": {"x:y": "full"}}, "bad chunk key", "a chunk key that is not coordinates"],
		["drops", [["1", "test_plot", "5"]], "bad drop row", "a malformed drop row"],
		["next_drop_id", "0", "outside", "a drop id counter below 1"],
	]
	for c: Array in cases:
		var p: Dictionary = base.duplicate(true)
		p[c[0]] = c[1]
		var body: String = JSON.stringify(p, "", true)
		var file: Dictionary = f.duplicate()
		file["payload"] = body
		file["sha256"] = body.sha256_text()
		_try(k, JSON.stringify(file), str(c[2]), str(c[3]))
	# state that parses but breaks a conservation rule
	var cons: Dictionary = base.duplicate(true)
	cons["sold"] = Num.to_s(int(Num.from_s(base["sold"])["v"]) + 5)
	var cbody: String = JSON.stringify(cons, "", true)
	var cfile: Dictionary = f.duplicate()
	cfile["payload"] = cbody
	cfile["sha256"] = cbody.sha256_text()
	_try(k, JSON.stringify(cfile), "inconsistent", "corn that was sold but never cut (conservation)")
	var ghost: Dictionary = base.duplicate(true)
	(ghost["drops"] as Array).append(["999999", "test_plot", Num.to_s((90 << 40) | 2999), 70000, 20000])
	var gbody: String = JSON.stringify(ghost, "", true)
	var gfile: Dictionary = f.duplicate()
	gfile["payload"] = gbody
	gfile["sha256"] = gbody.sha256_text()
	_try(k, JSON.stringify(gfile), "never cut", "an ear on the ground that came from a plant that was never cut")
	# --- atomic writes and fallbacks ------------------------------------------------------------------------------------------
	k.ok(Store.save(s, TMP), "save writes a file")
	k.ok(not FileAccess.file_exists(TMP + ".tmp"), "no temporary file is left behind")
	k.eq(Store.load_file(TMP)["status"], "ok", "and it loads")
	s.money = 5000
	s.carried = 0
	for d: Dictionary in s.drops.duplicate():
		s.drops.erase(d)
	var s3: Sim = _game()
	k.ok(Store.save(s3, TMP), "a second save")
	k.ok(FileAccess.file_exists(TMP + ".bak"), "the previous save is kept as .bak")
	# damage the main file: the previous one is used, and the game is told
	var fh := FileAccess.open(TMP, FileAccess.WRITE)
	fh.store_string("{ this is not a save")
	fh.close()
	var rec: Dictionary = Store.load_file(TMP)
	k.eq(rec["status"], "recovered", "a damaged main file falls back to the previous save")
	k.ok(str(rec["error"]) != "", "and carries why the main file was refused")
	k.ok(FileAccess.get_file_as_string(TMP).begins_with("{ this is not"), "the damaged file itself is left untouched")
	# the next save over a file that is refused: the good previous one stays the previous one, whatever is wrong with the file
	var good: String = FileAccess.get_file_as_string(TMP + ".bak")
	var digit: String = good.replace("9007199254740993", "9007199254740994")
	k.ok(digit != good, "a digit of the money can be changed in the file")
	var later: Dictionary = JSON.parse_string(good)
	later["schema"] = Defs.SAVE_SCHEMA + 1
	var odd: Dictionary = JSON.parse_string(good)
	odd["schema"] = null
	for bad: Array in [["cut short", "{ this is not a save"], ["empty", ""], ["one digit changed", digit], ["of a newer version", JSON.stringify(later)], ["with a schema that is no number", JSON.stringify(odd)]]:
		fh = FileAccess.open(TMP, FileAccess.WRITE)
		fh.store_string(bad[1])
		fh.close()
		k.eq(Store.load_file(TMP)["status"], "recovered", "a main file %s: the previous save is used" % bad[0])
		k.ok(Store.save(s3, TMP) and Store.load_file(TMP)["status"] == "ok", "a save over a file %s writes a good one" % bad[0])
		k.ok(FileAccess.get_file_as_string(TMP + ".bak") == good, "and the file %s does not replace the good previous save" % bad[0])
	k.ok(Store.save(s3, TMP), "a save over a good one")
	k.ok(Store.load_file(TMP + ".bak")["status"] == "ok", "and the previous save is a good one again")
	fh = FileAccess.open(TMP, FileAccess.WRITE)
	fh.store_string("{ this is not a save")
	fh.close()
	# both damaged: refused, nothing deleted, nothing silently reset
	var fb := FileAccess.open(TMP + ".bak", FileAccess.WRITE)
	fb.store_string("garbage")
	fb.close()
	var dead: Dictionary = Store.load_file(TMP)
	k.eq(dead["status"], "corrupt", "when both files are damaged the load says 'corrupt' (it does not return a fresh game)")
	k.ok(dead["sim"] == null, "and returns no game")
	k.ok(FileAccess.file_exists(TMP) and FileAccess.file_exists(TMP + ".bak"), "neither file was deleted or replaced")
	var kept: String = Store.quarantine(TMP)
	k.ok(kept != "" and FileAccess.file_exists(kept), "quarantine keeps a copy of the damaged file")
	# erase moves aside, one level of undo
	Store.erase(TMP)
	k.ok(not FileAccess.file_exists(TMP) and FileAccess.file_exists(TMP + ".erased"), "erase moves the save aside instead of deleting it")
	k.eq(Store.load_file(TMP)["status"], "none", "after erase there is no save")
	_clean()
	quit(k.finish())
