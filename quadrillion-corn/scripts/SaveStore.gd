extends RefCounted
## The save file: versioned, checksummed, written atomically, read strictly.
##
## What is saved is only what the Sim holds (design/ARCHITECTURE.md: no unused
## future fields): where the player is, the ledger (money, carried, sold, picked per
## area), the eight upgrade levels, ears lying on the ground, and WHAT HAS BEEN
## CUT as sparse per-chunk bitsets (plants themselves are regenerated from the
## area's seed, so a trillion-plant world is a few kilobytes of save).
##
## Numbers: counts and money are decimal STRINGS in the file (JSON numbers are
## doubles and lose digits above 2^53); small counts are plain numbers and are
## accepted only as exact integers. Every value is range-checked, the staged state
## must pass `Sim.check_invariants`, and nothing touches the live game until it all
## does. A file that fails is REFUSED and kept (quarantined), never silently
## replaced with a fresh game.

const Defs = preload("res://scripts/Defs.gd")
const Num = preload("res://scripts/Num.gd")
const SimLib = preload("res://scripts/Sim.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")


# --- encode ---------------------------------------------------------------------------------

static func payload(sim) -> Dictionary:
	var cut: Dictionary = {}
	for key: String in sim.world.cut:
		var parts: PackedStringArray = key.split(":")
		var area: String = parts[0]
		if not cut.has(area):
			cut[area] = {}
		var v: Variant = sim.world.cut[key]
		cut[area]["%s:%s" % [parts[1], parts[2]]] = "full" if v is bool else (v as PackedByteArray).hex_encode()
	var picked: Dictionary = {}
	for a: String in sim.picked:
		picked[a] = Num.to_s(int(sim.picked[a]))
	var drops: Array = []
	for d: Dictionary in sim.drops:
		drops.append([Num.to_s(int(d["id"])), d["area"], Num.to_s(int(d["uid"])), int(round(float(d["pos"].x) * 1000.0)), int(round(float(d["pos"].y) * 1000.0))])
	var hp: Dictionary = {}
	for uid in sim.hp_left:
		hp[Num.to_s(int(uid))] = int(sim.hp_left[uid])
	return {
		"banked": Num.to_s(sim.banked), "hp": hp,
		"key": {"awarded": sim.key_awarded, "held": sim.has_key}, "gates_open": sim.gates_open.keys(), "completed": sim.completed.keys(),
		"tools": {"owned": sim.owned.keys(), "equipped": sim.equipped.duplicate()},
		"cleared": sim.cleared.keys(), "keys": sim.keys, "unlocks": sim.unlocks.duplicate(),
		"frontier": {"teams": sim.frontier.teams, "fleet": sim.frontier.fleet, "cut": Num.to_s(sim.frontier.cut), "picked": Num.to_s(sim.frontier.picked), "sold": Num.to_s(sim.frontier.sold_units),
			"acc": [Num.to_s(sim.frontier.acc_h), Num.to_s(sim.frontier.acc_c), Num.to_s(sim.frontier.acc_t)], "regions": sim.frontier.cleared_regions, "complete": sim.frontier.complete, "batches": Num.to_s(sim.frontier.batches)},
		"robots": {"next": sim.robots.next_id, "levels": sim.robots.levels.duplicate(),
			"bots": sim.robots.bots.map(func(b: Dictionary) -> Array: return [b["id"], b["role"], b["area"], int(round(float(b["pos"].x) * 1000.0)), int(round(float(b["pos"].y) * 1000.0)), b["st"], b["why"], Num.to_s(int(b["tgt"])), b["tgt_i"], b["inv"], b["pop"], b["sea"], (b["crates"] as Array).duplicate(), b["cd"], b["prog"], b["wait"], (b["skip"] as Dictionary).keys().map(func(k) -> Array: return [Num.to_s(int(k)), (b["skip"] as Dictionary)[k] - sim.tick])]),
			"depots": sim.robots.depot.keys().map(func(an: String) -> Array: return [an, sim.robots.depot[an]["loose"], (sim.robots.depot[an]["crates"] as Array).duplicate(), sim.tick - int(sim.robots.depot[an]["last"])]),
			"stats": sim.robots.stats.duplicate(true)},
		"processors": {"deposited": sim.deposited, "held": [sim.held_pop, sim.held_sea], "counts": [sim.made_pop, sim.made_sea, sim.coll_pop, sim.coll_sea, sim.sold_pop, sim.sold_sea],
			"areas": sim.proc.keys().map(func(an: String) -> Array: return [an, sim.proc[an]["in"], sim.proc[an]["pop"], sim.proc[an]["sea"], sim.proc[an]["t1"], sim.proc[an]["t2"]])},
		"golden": {"held": sim.golden, "earned": sim.golden_earned, "sources": sim.golden_sources.keys(), "talents": sim.talents.keys(), "sales": sim.sale_count,
			"drops": sim.golden_drops.map(func(g: Dictionary) -> Array: return [Num.to_s(int(g["id"])), g["area"], Num.to_s(int(g["uid"])), int(round(float(g["pos"].x) * 1000.0)), int(round(float(g["pos"].y) * 1000.0))])},
		"tick": Num.to_s(sim.tick), "area": sim.area,
		"pos": [int(round(sim.pos.x * 1000.0)), int(round(sim.pos.y * 1000.0))],
		"money": Num.to_s(sim.money), "carried": sim.carried, "sold": Num.to_s(sim.sold),
		"picked": picked, "levels": sim.levels.duplicate(), "drops": drops, "next_drop_id": Num.to_s(sim.next_drop_id), "cut": cut,
	}


## The whole file as text.
static func encode(sim) -> String:
	var body: String = JSON.stringify(payload(sim), "", true)
	return JSON.stringify({
		"schema": Defs.SAVE_SCHEMA, "generator": Defs.GENERATOR_VERSION,
		"app": str(ProjectSettings.get_setting("application/config/version", "")),
		"payload": body, "sha256": body.sha256_text(),
	}, "", true)


# --- decode --------------------------------------------------------------------------------------

## A damaged file is an expected input here, not an engine error: `JSON.parse_string`
## prints an ERROR line for every bad document, which would bury the real ones.
## `JSON.new().parse` only returns the error code.
static func _parse(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK:
		return null
	return j.data


static func _robot_max(role: String, id: String) -> int:
	for u: Dictionary in Defs.ROBOTS[role]["ups"]:
		if u["id"] == id:
			return int(u["max_level"])
	return 0


static func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "sim": null}


## Parses and validates `text` and, only if all of it holds, returns {"ok": true,
## "sim": a staged Sim carrying the saved state}. Otherwise {"ok": false, "error"}.
static func decode(text: String) -> Dictionary:
	var h: Dictionary = _envelope(text)
	if not h["ok"]:
		return h
	var p: Variant = _parse(h["payload"])
	if typeof(p) != TYPE_DICTIONARY:
		return _err("payload is not an object")
	return _stage(p, h["schema"])


## The file around the state: its form, a schema and a generator that this build reads, and a payload that is what was written
## (its checksum). {"ok", "error", "schema", "payload"}. Not the state in it: that is `_stage`'s to refuse.
static func _envelope(text: String) -> Dictionary:
	var parsed: Variant = _parse(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return _err("not a JSON object")
	var f: Dictionary = parsed
	for key in ["schema", "generator", "payload", "sha256"]:
		if not f.has(key):
			return _err("missing '%s'" % key)
	var schema: Dictionary = Num.from_json_number(f["schema"])
	if not schema["ok"]:
		return _err("bad schema")
	if int(schema["v"]) > Defs.SAVE_SCHEMA:
		return _err("saved by a newer version (schema %d)" % int(schema["v"]))
	# Migrations. Schema 1 -> 2: version 1 had no partial-HP records and no tutorial bank, so both start empty
	# (nothing was ever damaged or banked). Schema 2 -> 3: no key, gate or completed areas existed; the key is DERIVED from
	# what the player did (all 100 tutorial corn picked = the key was earned and is held, the gate still shut).
	if int(schema["v"]) < 1:
		return _err("schema %d is older than 1 and no migration exists" % int(schema["v"]))
	var gen: Dictionary = Num.from_json_number(f["generator"])
	if not gen["ok"] or int(gen["v"]) != Defs.GENERATOR_VERSION:
		return _err("made with another world generator: its stumps would land on the wrong plants")
	if typeof(f["payload"]) != TYPE_STRING or typeof(f["sha256"]) != TYPE_STRING:
		return _err("payload/sha256 are not text")
	var body: String = f["payload"]
	if body.sha256_text() != f["sha256"]:
		return _err("checksum mismatch: the file was changed or damaged")
	return {"ok": true, "error": "", "schema": int(schema["v"]), "payload": body}


static func _int(d: Dictionary, key: String, lo: int, hi: int) -> Dictionary:
	if not d.has(key):
		return {"ok": false, "v": 0, "why": "missing '%s'" % key}
	var r: Dictionary = Num.from_s(d[key]) if typeof(d[key]) == TYPE_STRING else Num.from_json_number(d[key])
	if not r["ok"]:
		return {"ok": false, "v": 0, "why": "'%s' is not an exact integer" % key}
	if int(r["v"]) < lo or int(r["v"]) > hi:
		return {"ok": false, "v": 0, "why": "'%s' = %d is outside %d..%d" % [key, int(r["v"]), lo, hi]}
	return r


static func _stage(p: Dictionary, schema: int = 2) -> Dictionary:
	var sim = SimLib.new()
	var r: Dictionary
	r = _int(p, "tick", 0, 4_000_000_000_000)
	if not r["ok"]: return _err(r["why"])
	sim.tick = int(r["v"])
	if typeof(p.get("area")) != TYPE_STRING or not Defs.AREAS.has(p["area"]):
		return _err("unknown area")
	sim.area = p["area"]
	if typeof(p.get("pos")) != TYPE_ARRAY or (p["pos"] as Array).size() != 2:
		return _err("bad pos")
	var px: Dictionary = Num.from_json_number(p["pos"][0])
	var py: Dictionary = Num.from_json_number(p["pos"][1])
	if not px["ok"] or not py["ok"] or absi(int(px["v"])) > 10_000_000_000 or absi(int(py["v"])) > 10_000_000_000:
		return _err("bad pos value")
	sim.pos = Vector2(float(px["v"]) / 1000.0, float(py["v"]) / 1000.0)
	r = _int(p, "money", 0, Defs.MONEY_MAX)
	if not r["ok"]: return _err(r["why"])
	sim.money = int(r["v"])
	r = _int(p, "sold", 0, Defs.TOTAL_CORN)
	if not r["ok"]: return _err(r["why"])
	sim.sold = int(r["v"])
	r = _int(p, "next_drop_id", 1, 9_000_000_000_000_000_000)
	if not r["ok"]: return _err(r["why"])
	sim.next_drop_id = int(r["v"])
	if schema >= 9:
		var fr: Variant = p.get("frontier")
		if typeof(fr) != TYPE_DICTIONARY or typeof(fr.get("acc")) != TYPE_ARRAY or (fr["acc"] as Array).size() != 3 or typeof(fr.get("complete")) != TYPE_BOOL:
			return _err("bad frontier record")
		var fnums: Array = []
		for key in ["cut", "picked", "sold", "batches"]:
			var fv: Dictionary = Num.from_s(fr.get(key, "-1")) if typeof(fr.get(key)) == TYPE_STRING else {"ok": false, "v": 0}
			if not fv["ok"] or int(fv["v"]) < 0 or int(fv["v"]) > Defs.TOTAL_CORN * 10:
				return _err("bad frontier count")
			fnums.append(int(fv["v"]))
		var facc: Array = []
		for a in fr["acc"]:
			var av: Dictionary = Num.from_s(a) if typeof(a) == TYPE_STRING else {"ok": false, "v": 0}
			if not av["ok"] or int(av["v"]) < 0 or int(av["v"]) > 4_000_000_000_000_000_000:
				return _err("bad frontier accumulator")
			facc.append(int(av["v"]))
		var ft: Dictionary = Num.from_json_number(fr.get("teams", -1))
		var ff: Dictionary = Num.from_json_number(fr.get("fleet", -1))
		var frg: Dictionary = Num.from_json_number(fr.get("regions", -1))
		if not ft["ok"] or not ff["ok"] or not frg["ok"] or int(ft["v"]) < 0 or int(ft["v"]) > int(Defs.FRONTIER["teams_max"]) or int(ff["v"]) < 0 or int(ff["v"]) > int(Defs.FRONTIER["fleet_max"]) or int(frg["v"]) < 0:
			return _err("bad frontier levels")
		sim.frontier.cut = fnums[0]
		sim.frontier.picked = fnums[1]
		sim.frontier.sold_units = fnums[2]
		sim.frontier.batches = fnums[3]
		sim.frontier.acc_h = facc[0]
		sim.frontier.acc_c = facc[1]
		sim.frontier.acc_t = facc[2]
		sim.frontier.teams = int(ft["v"])
		sim.frontier.fleet = int(ff["v"])
		sim.frontier.cleared_regions = int(frg["v"])
		sim.frontier.complete = bool(fr["complete"])
	if schema >= 8:
		var rr: Variant = p.get("robots")
		if typeof(rr) != TYPE_DICTIONARY or typeof(rr.get("bots")) != TYPE_ARRAY or typeof(rr.get("depots")) != TYPE_ARRAY or typeof(rr.get("levels")) != TYPE_DICTIONARY or typeof(rr.get("stats")) != TYPE_DICTIONARY:
			return _err("bad robots record")
		if (rr["bots"] as Array).size() > 64 or (rr["depots"] as Array).size() > 16:
			return _err("too many robots")
		var nx: Dictionary = Num.from_json_number(rr.get("next", -1))
		if not nx["ok"] or int(nx["v"]) < 1 or int(nx["v"]) > 1_000_000:
			return _err("bad robot counter")
		sim.robots.next_id = int(nx["v"])
		for key in rr["levels"]:
			var role_id: PackedStringArray = String(key).split(".")
			var lv: Dictionary = Num.from_json_number(rr["levels"][key])
			if role_id.size() != 2 or not Defs.ROBOTS.has(role_id[0]) or not lv["ok"] or int(lv["v"]) < 0 or int(lv["v"]) > 64:
				return _err("bad robot upgrade level")
			var known: bool = false
			for u: Dictionary in Defs.ROBOTS[role_id[0]]["ups"]:
				if u["id"] == role_id[1]:
					known = true
			if not known or int(lv["v"]) > 0 and int(lv["v"]) > int(_robot_max(role_id[0], role_id[1])):
				return _err("unknown robot upgrade")
			sim.robots.levels[key] = int(lv["v"])
		var states: Array = ["idle", "seek", "move", "swing", "pick", "to_depot", "load", "to_machine", "to_sell"]
		for row in rr["bots"]:
			if typeof(row) != TYPE_ARRAY or (row as Array).size() != 17 or typeof(row[16]) != TYPE_ARRAY or (row[16] as Array).size() > 64:
				return _err("bad robot row")
			var nums: Array = []
			for k in [0, 3, 4, 8, 9, 10, 11, 13, 14, 15]:
				var nv: Dictionary = Num.from_json_number(row[k])
				if not nv["ok"] or absi(int(nv["v"])) > 10_000_000:
					return _err("bad robot number")
				nums.append(int(nv["v"]))
			var tg: Dictionary = Num.from_s(row[7])
			if not tg["ok"] or typeof(row[1]) != TYPE_STRING or not Defs.ROBOTS.has(row[1]) or typeof(row[2]) != TYPE_STRING or not Defs.AREAS.has(row[2]) or typeof(row[5]) != TYPE_STRING or not states.has(row[5]) or typeof(row[6]) != TYPE_STRING or typeof(row[12]) != TYPE_ARRAY or (row[12] as Array).size() > 32:
				return _err("bad robot values")
			var cr: Array = []
			for c in row[12]:
				var cn: Dictionary = Num.from_json_number(c)
				if not cn["ok"] or int(cn["v"]) < 0 or int(cn["v"]) > Defs.CRATE_SIZE:
					return _err("bad robot crate")
				cr.append(int(cn["v"]))
			var skp := {}
			for kv in row[16]:
				if typeof(kv) != TYPE_ARRAY or (kv as Array).size() != 2:
					return _err("bad robot skip entry")
				var sk0: Dictionary = Num.from_s(kv[0])
				var sk1: Dictionary = Num.from_json_number(kv[1])
				if not sk0["ok"] or not sk1["ok"] or int(sk1["v"]) > Defs.ROBOT_SKIP_TICKS:
					return _err("bad robot skip value")
				skp[int(sk0["v"])] = sim.tick + int(sk1["v"])
			sim.robots.bots.append({"id": nums[0], "role": row[1], "area": row[2], "pos": Vector2(float(nums[1]) / 1000.0, float(nums[2]) / 1000.0), "prev": Vector2(float(nums[1]) / 1000.0, float(nums[2]) / 1000.0),
				"st": row[5], "why": row[6], "tgt": int(tg["v"]), "tgt_i": nums[3], "inv": nums[4], "pop": nums[5], "sea": nums[6], "crates": cr, "cd": nums[7], "prog": nums[8], "stuck": 0, "age": 0, "wait": nums[9], "skip": skp})
		for row in rr["depots"]:
			if typeof(row) != TYPE_ARRAY or (row as Array).size() != 4 or typeof(row[0]) != TYPE_STRING or not Defs.AREAS.has(row[0]) or typeof(row[2]) != TYPE_ARRAY or (row[2] as Array).size() > Defs.DEPOT_MAX_CRATES:
				return _err("bad depot row")
			var lo: Dictionary = Num.from_json_number(row[1])
			var ag: Dictionary = Num.from_json_number(row[3])
			if not lo["ok"] or not ag["ok"] or int(lo["v"]) < 0 or int(lo["v"]) > Defs.DEPOT_LOOSE_MAX or int(ag["v"]) < 0:
				return _err("bad depot numbers")
			var dc: Array = []
			for c in row[2]:
				var cn2: Dictionary = Num.from_json_number(c)
				if not cn2["ok"] or int(cn2["v"]) < 0 or int(cn2["v"]) > Defs.CRATE_SIZE:
					return _err("bad depot crate")
				dc.append(int(cn2["v"]))
			sim.robots.depot[row[0]] = {"loose": int(lo["v"]), "crates": dc, "last": sim.tick - int(ag["v"])}
		for an in rr["stats"]:
			if not Defs.AREAS.has(an) or typeof(rr["stats"][an]) != TYPE_DICTIONARY:
				return _err("bad robot stats")
			var sd: Dictionary = {"cut": 0, "collected": 0, "crates": 0, "delivered": 0, "to_machine": 0, "sold_units": 0, "recoveries": 0}
			for kk in sd:
				var sv: Dictionary = Num.from_json_number(rr["stats"][an].get(kk, 0))
				if not sv["ok"] or int(sv["v"]) < 0:
					return _err("bad robot stat")
				sd[kk] = int(sv["v"])
			sim.robots.stats[an] = sd
		sim.robots.rebuild_reservations()
	if schema >= 7:
		var pr: Variant = p.get("processors")
		if typeof(pr) != TYPE_DICTIONARY or typeof(pr.get("held")) != TYPE_ARRAY or typeof(pr.get("counts")) != TYPE_ARRAY or typeof(pr.get("areas")) != TYPE_ARRAY:
			return _err("bad processors record")
		if (pr["held"] as Array).size() != 2 or (pr["counts"] as Array).size() != 6 or (pr["areas"] as Array).size() > 16:
			return _err("bad processors shape")
		var dep: Dictionary = Num.from_json_number(pr.get("deposited", -1))
		if not dep["ok"] or int(dep["v"]) < 0 or int(dep["v"]) > Defs.TOTAL_CORN:
			return _err("bad deposited count")
		sim.deposited = int(dep["v"])
		var nums: Array = []
		for v in (pr["held"] as Array) + (pr["counts"] as Array):
			var nv: Dictionary = Num.from_json_number(v)
			if not nv["ok"] or int(nv["v"]) < 0 or int(nv["v"]) > Defs.TOTAL_CORN:
				return _err("bad processor count")
			nums.append(int(nv["v"]))
		sim.held_pop = nums[0]
		sim.held_sea = nums[1]
		sim.made_pop = nums[2]
		sim.made_sea = nums[3]
		sim.coll_pop = nums[4]
		sim.coll_sea = nums[5]
		sim.sold_pop = nums[6]
		sim.sold_sea = nums[7]
		for row in pr["areas"]:
			if typeof(row) != TYPE_ARRAY or (row as Array).size() != 6 or typeof(row[0]) != TYPE_STRING or not Defs.AREAS.has(row[0]):
				return _err("bad processor row")
			var vals: Array = []
			for k in range(1, 6):
				var rv: Dictionary = Num.from_json_number(row[k])
				if not rv["ok"] or int(rv["v"]) < 0 or int(rv["v"]) > 100000:
					return _err("bad processor row value")
				vals.append(int(rv["v"]))
			sim.proc[row[0]] = {"in": vals[0], "pop": vals[1], "sea": vals[2], "t1": vals[3], "t2": vals[4]}
	if schema >= 6:
		var gd: Variant = p.get("golden")
		if typeof(gd) != TYPE_DICTIONARY or typeof(gd.get("sources")) != TYPE_ARRAY or typeof(gd.get("talents")) != TYPE_ARRAY or typeof(gd.get("drops")) != TYPE_ARRAY:
			return _err("bad golden record")
		var gh: Dictionary = Num.from_json_number(gd.get("held", -1))
		var ge: Dictionary = Num.from_json_number(gd.get("earned", -1))
		var gs: Dictionary = Num.from_json_number(gd.get("sales", -1))
		if not gh["ok"] or not ge["ok"] or not gs["ok"] or int(gh["v"]) < 0 or int(ge["v"]) < 0 or int(gs["v"]) < 0 or int(ge["v"]) > 1_000_000_000:
			return _err("bad golden counts")
		sim.golden = int(gh["v"])
		sim.golden_earned = int(ge["v"])
		sim.sale_count = int(gs["v"])
		if (gd["sources"] as Array).size() > 1_000_000 or (gd["talents"] as Array).size() > 32 or (gd["drops"] as Array).size() > 100_000:
			return _err("golden record too large")
		for src in gd["sources"]:
			if typeof(src) != TYPE_STRING:
				return _err("bad golden source")
			sim.golden_sources[src] = true
		for tid in gd["talents"]:
			if typeof(tid) != TYPE_STRING or (sim._talent(tid).is_empty() and not ["factory", "seasoning"].has(tid)):
				return _err("unknown talent")
			sim.talents[tid] = true
		for row in gd["drops"]:
			if typeof(row) != TYPE_ARRAY or (row as Array).size() != 5:
				return _err("bad golden drop")
			var gid: Dictionary = Num.from_s(row[0])
			var guid: Dictionary = Num.from_s(row[2])
			var gx: Dictionary = Num.from_json_number(row[3])
			var gy: Dictionary = Num.from_json_number(row[4])
			if not gid["ok"] or not guid["ok"] or not gx["ok"] or not gy["ok"] or typeof(row[1]) != TYPE_STRING or not Defs.AREAS.has(row[1]):
				return _err("bad golden drop values")
			sim.golden_drops.append({"id": int(gid["v"]), "area": row[1], "uid": int(guid["v"]), "pos": Vector2(float(gx["v"]) / 1000.0, float(gy["v"]) / 1000.0)})
	if schema >= 5:
		if typeof(p.get("cleared")) != TYPE_ARRAY or typeof(p.get("unlocks")) != TYPE_DICTIONARY or (p["cleared"] as Array).size() > 64:
			return _err("bad cleared record")
		for nm in p["cleared"]:
			if typeof(nm) != TYPE_STRING or not Defs.AREAS.has(nm):
				return _err("cleared names an unknown area")
			sim.cleared[nm] = true
		var kk: Dictionary = Num.from_json_number(p.get("keys", 0))
		if not kk["ok"] or int(kk["v"]) < 0 or int(kk["v"]) > 1000:
			return _err("bad keys")
		sim.keys = int(kk["v"])
		for uk in p["unlocks"]:
			var uv: Dictionary = Num.from_json_number(p["unlocks"][uk])
			if typeof(uk) != TYPE_STRING or not uv["ok"] or int(uv["v"]) < 0:
				return _err("bad unlock")
			sim.unlocks[uk] = int(uv["v"])
	if schema >= 4:
		var tl: Variant = p.get("tools")
		if typeof(tl) != TYPE_DICTIONARY or typeof(tl.get("owned")) != TYPE_ARRAY or typeof(tl.get("equipped")) != TYPE_DICTIONARY or (tl["owned"] as Array).size() > 32:
			return _err("bad tools record")
		for id0 in tl["owned"]:
			var id: Variant = Defs.LEGACY_TOOLS.get(id0, id0) if (schema < 12 and typeof(id0) == TYPE_STRING) else id0     # Step 23: old tool ids keep their owned value
			if typeof(id) != TYPE_STRING or sim.tool_index(id) < 0:
				return _err("owned names an unknown tool")
			sim.owned[id] = true
		for slot in Defs.TOOL_SLOTS:
			var eq: Variant = tl["equipped"].get(slot, "hand")
			if typeof(eq) != TYPE_STRING:
				return _err("bad equipped tool")
			if schema < 12:
				eq = Defs.LEGACY_TOOLS.get(eq, eq)
			sim.equipped[slot] = eq
	if schema >= 3:
		if typeof(p.get("key")) != TYPE_DICTIONARY or typeof(p["key"].get("awarded")) != TYPE_BOOL or typeof(p["key"].get("held")) != TYPE_BOOL:
			return _err("bad key record")
		sim.key_awarded = bool(p["key"]["awarded"])
		sim.has_key = bool(p["key"]["held"])
		for field in ["gates_open", "completed"]:
			if typeof(p.get(field)) != TYPE_ARRAY or (p[field] as Array).size() > 16:
				return _err("bad %s" % field)
			for nm in p[field]:
				if typeof(nm) != TYPE_STRING or not Defs.AREAS.has(nm):
					return _err("%s names an unknown area" % field)
				if field == "gates_open":
					sim.gates_open[nm] = true
				else:
					sim.completed[nm] = true
	if schema >= 2:
		r = _int(p, "banked", 0, Defs.TOTAL_CORN)
		if not r["ok"]: return _err(r["why"])
		sim.banked = int(r["v"])
		if typeof(p.get("hp")) != TYPE_DICTIONARY or (p["hp"] as Dictionary).size() > 4096:
			return _err("bad hp records")
		for key: String in p["hp"]:
			var hu: Dictionary = Num.from_s(key)
			var hv: Dictionary = Num.from_json_number(p["hp"][key])
			if not hu["ok"] or not hv["ok"] or int(hv["v"]) < 1 or int(hv["v"]) > 1000:
				return _err("bad hp record")
			sim.hp_left[int(hu["v"])] = int(hv["v"])
	# upgrade levels
	if typeof(p.get("levels")) != TYPE_ARRAY or (p["levels"] as Array).size() != Defs.UPGRADES.size():
		return _err("levels do not match the %d upgrades" % Defs.UPGRADES.size())
	for i in Defs.UPGRADES.size():
		var lv: Dictionary = Num.from_json_number(p["levels"][i])
		if not lv["ok"] or int(lv["v"]) < 0 or int(lv["v"]) > int(Defs.UPGRADES[i]["max_level"]):
			return _err("bad upgrade level")
		sim.levels[i] = int(lv["v"])
	sim._apply_levels()             # the basket's size follows Carry Capacity: known before "carried" is checked
	r = _int(p, "carried", 0, sim.capacity)
	if not r["ok"]: return _err(r["why"])
	sim.carried = int(r["v"])
	# picked per area
	if typeof(p.get("picked")) != TYPE_DICTIONARY:
		return _err("bad picked")
	for a: String in p["picked"]:
		if not Defs.AREAS.has(a):
			return _err("picked names unknown area '%s'" % a)
		var pk: Dictionary = Num.from_s(p["picked"][a])
		if not pk["ok"] or int(pk["v"]) < 0 or int(pk["v"]) > int(Defs.AREAS[a]["count"]):
			return _err("picked[%s] is not a count within the area" % a)
		sim.picked[a] = int(pk["v"])
	# what has been cut
	if typeof(p.get("cut")) != TYPE_DICTIONARY:
		return _err("bad cut")
	for a: String in p["cut"]:
		if not Defs.AREAS.has(a):
			return _err("cut names unknown area '%s'" % a)
		var inf: Dictionary = sim.world.info(a)
		var chunks_w: int = (int(inf["w"]) + Defs.CHUNK - 1) / Defs.CHUNK
		var chunks_h: int = (int(inf["h"]) + Defs.CHUNK - 1) / Defs.CHUNK
		if typeof(p["cut"][a]) != TYPE_DICTIONARY:
			return _err("bad cut[%s]" % a)
		for ck: String in p["cut"][a]:
			var cp: PackedStringArray = ck.split(":")
			if cp.size() != 2 or not cp[0].is_valid_int() or not cp[1].is_valid_int():
				return _err("bad chunk key '%s'" % ck)
			var cx: int = int(cp[0])
			var cy: int = int(cp[1])
			if cx < 0 or cy < 0 or cx >= chunks_w or cy >= chunks_h:
				return _err("chunk %s is outside %s" % [ck, a])
			var v: Variant = p["cut"][a][ck]
			var key: String = "%s:%d:%d" % [a, cx, cy]
			if typeof(v) != TYPE_STRING:
				return _err("bad chunk value")
			if v == "full":
				sim.world.cut[key] = true
			else:
				var hex: String = v
				var bytes: PackedByteArray = hex.hex_decode()
				if hex.length() != ((Defs.CHUNK * Defs.CHUNK + 7) / 8) * 2 or bytes.size() != (Defs.CHUNK * Defs.CHUNK + 7) / 8:
					return _err("a chunk bitset has the wrong size")
				sim.world.cut[key] = bytes
		sim.world.cut_count[a] = sim.world.count_cut(a)
	# the ears on the ground
	if typeof(p.get("drops")) != TYPE_ARRAY:
		return _err("bad drops")
	var seen := {}
	for row in p["drops"]:
		if typeof(row) != TYPE_ARRAY or (row as Array).size() != 5:
			return _err("bad drop row")
		var did: Dictionary = Num.from_s(row[0])
		var uid: Dictionary = Num.from_s(row[2])
		var dx: Dictionary = Num.from_json_number(row[3])
		var dy: Dictionary = Num.from_json_number(row[4])
		if not did["ok"] or not uid["ok"] or not dx["ok"] or not dy["ok"] or typeof(row[1]) != TYPE_STRING or not Defs.AREAS.has(row[1]):
			return _err("bad drop values")
		if int(did["v"]) < 1 or seen.has(int(did["v"])):
			return _err("duplicate or bad drop id")
		seen[int(did["v"])] = true
		sim.drops.append({"id": int(did["v"]), "area": row[1], "uid": int(uid["v"]), "pos": Vector2(float(dx["v"]) / 1000.0, float(dy["v"]) / 1000.0)})
		# the plant it came from must exist in that area and be cut
		var inf2: Dictionary = sim.world.info(row[1])
		var plant: int = int(uid["v"]) & ((1 << 40) - 1)
		if (int(uid["v"]) >> 40) != int(inf2["id"]) or plant >= int(inf2["count"]) or not sim.world.is_cut(row[1], AreaGen.cell_of_plant(inf2, plant)):
			return _err("a drop on the ground names a plant that was never cut")
	if schema < 11:
		# schema 10 -> 11 (Step 22): the Factory Key and Seasoning talents became progression unlocks. A save that learned them keeps the
		# processors (through `unlocks`) and gets those golden points back (held + spent == earned stays exact).
		for lid in ["factory", "seasoning"]:
			if sim.talents.has(lid):
				sim.talents.erase(lid)
				sim.unlocks[lid] = 1
				sim.legacy_converted.append(lid)
		sim.golden = sim.golden_earned - sim.talent_spent()
	if schema < 10:
		# schema 9 -> 10 (Step 21): the old abundant golden corn becomes a bounded allocation of at most 15 catalog slots (see Sim.cap_golden).
		# Older saves (< 6) had none and start with none. Money, crops, tools, products and robots are never touched.
		sim.cap_golden()
	if schema < 5:
		# schema 4 -> 5: cleared areas did not exist. Derive them from what was done: an area with ALL its corn picked up is cleared
		# (its reward is NOT re-granted in a migration: the bonus/tool effects of old saves are the player's, never doubled).
		for an in Defs.AREAS:
			if an != "test_plot" and int(sim.picked.get(an, 0)) >= int(Defs.AREAS[an]["count"]):
				sim.cleared[an] = true
	if schema < 3:
		sim.key_awarded = int(sim.picked.get("tutorial", 0)) >= int(Defs.AREAS["tutorial"]["count"])
		sim.has_key = sim.key_awarded
	sim._apply_levels()             # modifiers follow the equipped tools
	var bad: Array = sim.check_invariants()
	if not bad.is_empty():
		return _err("inconsistent state: " + "; ".join(bad))
	return {"ok": true, "error": "", "sim": sim}


# --- the files ---------------------------------------------------------------------------------------

static func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)


static func write_atomic(path: String, text: String) -> bool:
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	# read it back: a write that did not land is found now, before it replaces anything
	if FileAccess.get_file_as_string(tmp) != text:
		DirAccess.remove_absolute(_abs(tmp))
		return false
	if FileAccess.file_exists(path):
		# a file that this build refuses (cut short, changed, of a newer version) is no previous save: it does not take the place of
		# the good one that the game was just read from. The game keeps such a file apart when it meets it (quarantine)
		var old: Dictionary = _envelope(FileAccess.get_file_as_string(path))
		if old["ok"]:
			# Step 21: a pre-cap (schema < 10) save is kept ONCE, untouched, beside the new file before it is replaced
			if int(old["schema"]) < 10 and not FileAccess.file_exists(path + ".legacy.bak"):
				DirAccess.copy_absolute(_abs(path), _abs(path + ".legacy.bak"))
			DirAccess.copy_absolute(_abs(path), _abs(path + ".bak"))
	return DirAccess.rename_absolute(_abs(tmp), _abs(path)) == OK


static func save(sim, path: String = Defs.SAVE_FILE) -> bool:
	return write_atomic(path, encode(sim))


## {"status": "none" | "ok" | "recovered" | "corrupt", "sim", "error", "source"}.
## "recovered" = the main file was refused but the previous one (.bak) was good.
static func load_file(path: String = Defs.SAVE_FILE) -> Dictionary:
	var had_main: bool = FileAccess.file_exists(path)
	var had_bak: bool = FileAccess.file_exists(path + ".bak")
	if not had_main and not had_bak:
		return {"status": "none", "sim": null, "error": "", "source": ""}
	var first_error: String = ""
	if had_main:
		var r: Dictionary = decode(FileAccess.get_file_as_string(path))
		if r["ok"]:
			return {"status": "ok", "sim": r["sim"], "error": "", "source": path}
		first_error = r["error"]
	if had_bak:
		var b: Dictionary = decode(FileAccess.get_file_as_string(path + ".bak"))
		if b["ok"]:
			return {"status": "recovered", "sim": b["sim"], "error": first_error, "source": path + ".bak"}
		if first_error == "":
			first_error = b["error"]
	return {"status": "corrupt", "sim": null, "error": first_error, "source": path}


## Keeps a refused file instead of overwriting it: returns where it went.
static func quarantine(path: String = Defs.SAVE_FILE) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var dest: String = "%s.corrupt-%d" % [path, int(Time.get_unix_time_from_system())]
	DirAccess.copy_absolute(_abs(path), _abs(dest))
	return dest


## Erase = move aside (one level of undo), not delete.
static func erase(path: String = Defs.SAVE_FILE) -> void:
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(_abs(path), _abs(path + ".erased"))
		DirAccess.remove_absolute(_abs(path))
	if FileAccess.file_exists(path + ".bak"):
		DirAccess.remove_absolute(_abs(path + ".bak"))


## Every file of THIS game's save that could bring the progress back: the save, its previous generation (.bak, which
## load_file falls back to), a half-written .tmp, the one-time pre-cap copy (.legacy.bak) and the old move-aside (.erased).
## Quarantined `.corrupt-<time>` evidence is NOT here: nothing ever loads it. Other games' files are never named.
const RECOVERY_SUFFIXES := ["", ".bak", ".tmp", ".legacy.bak", ".erased"]


static func recovery_files(path: String = Defs.SAVE_FILE) -> Array:
	var out: Array = []
	for suffix in RECOVERY_SUFFIXES:
		if FileAccess.file_exists(path + suffix):
			out.append(path + suffix)
	return out


## The reset: really deletes (no undo) every recovery file of this game. Returns the files that are STILL there (empty = done).
static func erase_all(path: String = Defs.SAVE_FILE) -> Array:
	for f in recovery_files(path):
		DirAccess.remove_absolute(_abs(f))
	return recovery_files(path)
