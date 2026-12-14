extends RefCounted
## Number formatting for the HUD. Pure apart from the current language (Loc), so it is tested without a screen.
const Loc = preload("res://scripts/Loc.gd")

## Magnitude units. English: K M B T Qa. Korean counts in myriads: 만 (10^4), 억 (10^8), 조 (10^12), 경 (10^16).
const UNITS_EN := [["K", 1000], ["M", 1_000_000], ["B", 1_000_000_000], ["T", 1_000_000_000_000], ["Qa", 1_000_000_000_000_000]]
const UNITS_KO := [["만", 10_000], ["억", 100_000_000], ["조", 1_000_000_000_000], ["경", 10_000_000_000_000_000]]


static func _units(lang: String) -> Array:
	var l: String = lang
	if l == "":
		l = "ko" if Loc.is_ko() else "en"
	return UNITS_KO if l == "ko" else UNITS_EN
## 18 -> "18", 3000 -> "3,000", 1234567 -> "1,234,567".
static func commas(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	var count: int = 0
	for i in range(s.length() - 1, -1, -1):
		if count == 3:
			out = "," + out
			count = 0
		out = s[i] + out
		count += 1
	return ("-" if n < 0 else "") + out


## Money is held in integer cents. 2400 -> "$24", 2450 -> "$24.50",
## 1_240_000 -> "$12.4K", 1_500_000_000 -> "$15M". Never a float in the ledger;
## the formatting works on integers too. `lang` "en"/"ko" forces a language ("" = the current one); Korean reads 12_000_000 cents
## as "$12만" and 1_500_000_000 dollars as "$15억". The simulation stamps English.
static func money(cents: int, lang: String = "") -> String:
	var dollars: int = cents / 100
	var units: Array = _units(lang)
	var korean: bool = units == UNITS_KO
	if cents < (100000 if not korean else 1_000_000):      # under $1,000 ($10,000 in Korean: the first unit is 만): exact
		var rem: int = cents % 100
		if rem != 0 and cents < 100000:
			return "$%d.%02d" % [dollars, rem]
		return "$%s" % (commas(dollars) if korean else str(dollars))
	var chosen: Array = units[0]
	for u: Array in units:
		if dollars >= int(u[1]):
			chosen = u
	var whole: int = dollars / int(chosen[1])
	var tenth: int = (dollars % int(chosen[1])) * 10 / int(chosen[1])
	return "$%d%s%s" % [whole, ("" if tenth == 0 or whole >= 100 else ".%d" % tenth), chosen[0]]


## A count with a short suffix, integers only: 999 -> "999", 12_345 -> "12.3K", 1_500_000 -> "1.5M", 2e12 -> "2T". Used for the 10^12 goal
## and the aggregate rates; below 10,000 the exact number (with commas) is shown.
static func compact(n: int, lang: String = "") -> String:
	if n < 10000:
		return commas(n)
	var units: Array = _units(lang)
	var chosen: Array = units[0]
	for u: Array in units:
		if n >= int(u[1]):
			chosen = u
	var whole: int = n / int(chosen[1])
	var tenth: int = (n % int(chosen[1])) * 10 / int(chosen[1])
	return "%d%s%s" % [whole, ("" if tenth == 0 or whole >= 100 else ".%d" % tenth), chosen[0]]
