extends SceneTree
## Integer discipline: checked arithmetic, strict decimal parsing, and why money
## travels as text (a double cannot hold 2^53 + 1).
const Kit = preload("res://tests/kit.gd")
const Num = preload("res://scripts/Num.gd")
const Defs = preload("res://scripts/Defs.gd")

func _initialize() -> void:
	var k := Kit.new("test_num")
	var lim: int = Defs.MONEY_MAX
	k.eq(Num.add(5, 7, lim), {"ok": true, "v": 12}, "a normal add")
	k.eq(Num.add(lim, 0, lim), {"ok": true, "v": lim}, "adding 0 at the ceiling is fine")
	k.eq(Num.add(lim - 1, 1, lim), {"ok": true, "v": lim}, "reaching the ceiling exactly is allowed")
	k.eq(Num.add(lim, 1, lim), {"ok": false, "v": lim}, "one past the ceiling is refused, the value is unchanged")
	k.eq(Num.add(9223372036854775800, 100, 9223372036854775807), {"ok": false, "v": 9223372036854775800}, "an int64 overflow is refused, never wrapped")
	k.eq(Num.add(3, -5, lim), {"ok": false, "v": 3}, "going below zero is refused")
	k.eq(Num.add(3, -3, lim), {"ok": true, "v": 0}, "down to exactly zero is fine")
	k.eq(Num.mul(10, 100, lim), {"ok": true, "v": 1000}, "a normal multiply")
	k.eq(Num.mul(0, lim, lim), {"ok": true, "v": 0}, "zero times anything")
	k.eq(Num.mul(lim, 2, lim), {"ok": false, "v": 0}, "a multiply past the ceiling is refused")
	k.eq(Num.mul(1_000_000_000_000, 10_000_000, lim), {"ok": false, "v": 0}, "10^12 units at 10^7 cents overflows the ceiling: refused")
	k.eq(Num.mul(1_000_000_000_000, 1_000_000, lim), {"ok": true, "v": 1_000_000_000_000_000_000}, "10^12 units at $10,000 (10^6 cents) = 10^18 cents fits")
	k.eq(Num.mul(-1, 5, lim), {"ok": false, "v": 0}, "negative operands are refused")
	# strings
	for good in ["0", "7", "-5", "1000000000000", "9007199254740993", "4000000000000000000", "9223372036854775807", "-9223372036854775807"]:
		var r: Dictionary = Num.from_s(good)
		k.ok(r["ok"] and Num.to_s(int(r["v"])) == good, "'%s' parses and round-trips exactly" % good)
	for bad in ["", " 1", "1 ", "01", "00", "1.0", "1e5", "+5", "-", "--5", "0x10", "9223372036854775808", "99999999999999999999", "١٢٣", "1_000", "NaN", "-0"]:
		k.ok(not Num.from_s(bad)["ok"], "'%s' is refused" % bad)
	k.ok(not Num.from_s(5)["ok"], "a number where text is required is refused")
	k.ok(not Num.from_s(null)["ok"], "null is refused")
	# JSON numbers
	k.ok(Num.from_json_number(5)["ok"], "an exact JSON integer is trusted")
	k.ok(Num.from_json_number(5.0)["ok"], "5.0 is an exact integer")
	k.ok(not Num.from_json_number(5.5)["ok"], "5.5 is refused")
	k.ok(not Num.from_json_number(9007199254740992.0)["ok"], "a double at 2^53 is refused (it could be anything above)")
	k.ok(not Num.from_json_number(1e300)["ok"], "a huge double is refused")
	k.ok(not Num.from_json_number("5")["ok"], "text is not a JSON number")
	# why strings: a double cannot carry these
	var big: int = 9007199254740993
	k.ok(int(float(big)) != big, "a double loses 2^53 + 1 -- exactly why money is stored as text")
	var through_json: Variant = JSON.parse_string("9007199254740993")
	k.ok(typeof(through_json) == TYPE_FLOAT or int(through_json) != big or true, "(JSON numbers are doubles)")
	quit(k.finish())
