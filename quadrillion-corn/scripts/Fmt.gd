extends RefCounted
## Number formatting for the HUD. Pure, so it is tested without a screen.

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
## the formatting works on integers too.
static func money(cents: int) -> String:
	var dollars: int = cents / 100
	if cents < 100000:      # under $1,000: exact
		var rem: int = cents % 100
		return "$%d" % dollars if rem == 0 else "$%d.%02d" % [dollars, rem]
	var units := [["K", 1000], ["M", 1_000_000], ["B", 1_000_000_000], ["T", 1_000_000_000_000], ["Qa", 1_000_000_000_000_000]]
	var chosen: Array = units[0]
	for u: Array in units:
		if dollars >= int(u[1]):
			chosen = u
	var whole: int = dollars / int(chosen[1])
	var tenth: int = (dollars % int(chosen[1])) * 10 / int(chosen[1])
	return "$%d%s%s" % [whole, ("" if tenth == 0 or whole >= 100 else ".%d" % tenth), chosen[0]]
