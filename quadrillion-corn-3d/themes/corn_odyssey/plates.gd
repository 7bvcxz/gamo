extends RefCounted
## The glass of Corn Odyssey (#292): boards of dark wood with notched corners, a rim of gold and a nail in each corner, as the signs of an inn are made.
const Plate := preload("res://themes/plate.gd")
const GOLD := Color(1.0, 0.80, 0.22)
const DARK := Color(0.16, 0.09, 0.03)

static func plate(kind: StringName, fill: Color, round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind in [&"bar_full", &"focus"]:
		return null
	var b := Plate.new()
	b.fill = fill
	b.corner = "notch"
	b.radius = clampf(round * 0.7, 4.0, 12.0)
	b.wide = maxf(2.0, wide * 0.8)
	b.line = line if line.a > 0.0 else Color(GOLD, minf(1.0, fill.a + 0.1))
	b.inner = Color(DARK, 0.55)
	b.inset = 3.0
	match kind:
		&"numbers", &"money", &"mission", &"key", &"title_back":
			b.fill = Color(fill, minf(1.0, fill.a + 0.18))
			b.fill_low = Color(fill.darkened(0.25), minf(1.0, fill.a + 0.18))
		&"slot", &"slot_held":
			b.line = Color(GOLD, 1.0) if kind == &"slot_held" else Color(GOLD.darkened(0.35), 0.8)
			b.wide = 3.0 if kind == &"slot_held" else 2.0
			b.fill_low = Color(fill.darkened(0.2), fill.a)
		&"panel", &"card", &"map", &"title_card":
			b.fill_low = Color(fill.darkened(0.30), fill.a)
			b.screws = Color(GOLD, 0.95)
			b.glow = Color(0, 0, 0, 0.22)
			b.reach = 7.0
		&"title_first", &"title_button", &"button", &"tab", &"tab_open", &"price":
			b.fill_low = Color(fill.darkened(0.22), fill.a)
			b.glow = Color(0, 0, 0, 0.18)
			b.reach = 4.0
	return b
