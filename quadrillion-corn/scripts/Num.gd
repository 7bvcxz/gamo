extends RefCounted
## Integer discipline for the ledger. GDScript's `int` is a signed 64-bit integer,
## but JSON (and JavaScript) numbers are doubles: anything above 2^53 silently
## loses its low digits on the way through a JSON number. So the rule is:
##   * counts and money are `int` in memory and checked on every change;
##   * in the save file they are DECIMAL STRINGS, parsed back strictly;
##   * a bare JSON number is accepted only if it is an exact integer below 2^53.

const SAFE_INT := 9007199254740992   # 2^53


## a + b with a ceiling: {"ok": bool, "v": int}. Overflow (or passing `limit`, or
## going below 0 when `floor0`) is reported, never wrapped.
static func add(a: int, b: int, limit: int, floor0: bool = true) -> Dictionary:
	if b > 0 and a > limit - b:
		return {"ok": false, "v": a}
	if b < 0 and floor0 and a < -b:
		return {"ok": false, "v": a}
	if b < 0 and not floor0 and a < -9223372036854775807 - b:
		return {"ok": false, "v": a}
	return {"ok": true, "v": a + b}


## a * b with a ceiling: {"ok": bool, "v": int}; both must be >= 0.
static func mul(a: int, b: int, limit: int) -> Dictionary:
	if a < 0 or b < 0:
		return {"ok": false, "v": 0}
	if a != 0 and b > limit / a:
		return {"ok": false, "v": 0}
	return {"ok": true, "v": a * b}


static func to_s(n: int) -> String:
	return str(n)


## Strict decimal parse: digits only (optional leading '-'), no spaces, no
## exponent, no leading zeros, fits int64. {"ok": bool, "v": int}.
static func from_s(text: Variant) -> Dictionary:
	if typeof(text) != TYPE_STRING:
		return {"ok": false, "v": 0}
	var s: String = text
	if s.is_empty() or s.length() > 20:
		return {"ok": false, "v": 0}
	var neg: bool = s.begins_with("-")
	var digits: String = s.substr(1) if neg else s
	# canonical form only: no empty digits, no leading zeros, no "-0"
	if digits.is_empty() or digits.length() > 19 or (digits.length() > 1 and digits.begins_with("0")) or (neg and digits == "0"):
		return {"ok": false, "v": 0}
	for c in digits:
		if c < "0" or c > "9":
			return {"ok": false, "v": 0}
	if digits.length() == 19 and digits > "9223372036854775807":
		return {"ok": false, "v": 0}
	return {"ok": true, "v": int(s)}


## A number that came out of a JSON document: only an exact integer below 2^53 is
## trusted; anything else (a float with a fraction, a huge double) is refused.
static func from_json_number(v: Variant) -> Dictionary:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return {"ok": true, "v": int(v)}
	if t == TYPE_FLOAT:
		var f: float = v
		if f == floor(f) and absf(f) < float(SAFE_INT):
			return {"ok": true, "v": int(f)}
	return {"ok": false, "v": 0}
