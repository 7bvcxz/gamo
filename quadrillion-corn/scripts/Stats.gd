extends RefCounted
## The one place a stat becomes a number: base + level * step from Defs.UPGRADES, then the clamps. Equipment and
## talents (Steps 12, 15) will add modifiers HERE and nowhere else, so what the sim reads is always combined the
## same way and in the same order (level first, then modifiers, then the clamp).
##
## Integers stay integers (amounts, damage, capacity, price in cents), so nothing here can overflow or round
## differently between runs. Floats (speeds) are only ever turned into a whole number of ticks by `period_ticks`.

const Defs = preload("res://scripts/Defs.gd")


static func index_of(id: String) -> int:
	for i in Defs.UPGRADES.size():
		if Defs.UPGRADES[i]["id"] == id:
			return i
	return -1


## The raw value of stat `id` at `level` (no modifiers): int for the integer stats, float for the speeds.
static func raw(id: String, level: int) -> Variant:
	if Defs.EXTRA_STATS.has(id):
		return float(Defs.EXTRA_STATS[id])               # reach: no upgrade level, only equipment
	var u: Dictionary = Defs.UPGRADES[index_of(id)]
	var lv: int = clampi(level, 0, int(u["max_level"]))
	if typeof(u["base"]) == TYPE_INT:
		return int(u["base"]) + lv * int(u["step"])
	return float(u["base"]) + float(lv) * float(u["step"])


## The value the simulation uses: the level value, any modifiers (none yet), and the clamp for that stat.
static func value(id: String, level: int, mods: Dictionary = {}) -> Variant:
	var v: Variant = raw(id, level)
	if mods.has(id):
		v = v + mods[id]
	if id == "move_speed":
		return clampf(float(v), 0.5, Defs.MOVE_SPEED_MAX)
	if Defs.EXTRA_STATS.has(id):
		return clampf(float(v), 0.3, 6.0)
	if typeof(v) == TYPE_INT:
		return maxi(int(v), 1)
	if id == "harvest_speed" or id == "pickup_speed":
		return clampf(float(v), 0.05, float(Defs.TICK_RATE) / float(Defs.MIN_ACTION_TICKS))    # the rate the period can actually deliver
	return maxf(float(v), 0.05)


## The tool with this id (a Defs.TOOLS row) or {}.
static func tool_of(id: String) -> Dictionary:
	for t: Dictionary in Defs.TOOLS:
		if t["id"] == id:
			return t
	return {}


## The summed modifiers of a set of equipped tool ids ("hand" and unknown ids add nothing).
static func mods_of(equipped_ids: Array) -> Dictionary:
	var out: Dictionary = {}
	for id in equipped_ids:
		var t: Dictionary = tool_of(String(id))
		if t.is_empty():
			continue
		for stat in t["mods"]:
			out[stat] = out.get(stat, 0) + t["mods"][stat]
	return out


## An action rate (per second) as a whole number of ticks between actions: never below MIN_ACTION_TICKS, never zero.
static func period_ticks(rate_per_s: float) -> int:
	return maxi(Defs.MIN_ACTION_TICKS, int(round(float(Defs.TICK_RATE) / maxf(rate_per_s, 0.05))))


## The price of the NEXT level (cents), or -1 at the maximum level. Whole cents, growth applied then rounded to a
## whole dollar-cent multiple of 10 so the numbers read cleanly.
static func cost(id: String, level: int) -> int:
	var u: Dictionary = Defs.UPGRADES[index_of(id)]
	if level >= int(u["max_level"]):
		return -1
	var c: float = float(u["cost"]) * pow(float(u["growth"]), float(level))
	return maxi(int(round(c / 10.0)) * 10, 10)


## How an upgrade's value reads in the panel ("1.25/s", "$1.12", "15").
static func text(id: String, level: int) -> String:
	var u: Dictionary = Defs.UPGRADES[index_of(id)]
	var v: Variant = value(id, level)
	match id:
		"corn_price":
			return "$%d.%02d" % [int(v) / 100, int(v) % 100]
		"harvest_speed", "pickup_speed":
			return "%.2f/s" % float(v)
		"move_speed":
			return "%.1f" % float(v)
		_:
			return str(int(v))
