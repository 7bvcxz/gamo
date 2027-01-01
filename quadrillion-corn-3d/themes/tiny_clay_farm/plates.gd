extends RefCounted
## The glass of Tiny Clay Farm (#293): slabs of pale clay with a thick soft rim that a finger smoothed, never quite even.
const Plate := preload("res://themes/plate.gd")
const RIM := Color(0.93, 0.68, 0.60)

static func plate(kind: StringName, fill: Color, round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind in [&"bar_full", &"focus"]:
		return null
	var b := Plate.new()
	b.fill = fill
	b.corner = "round"
	b.radius = clampf(round * 1.3, 8.0, 24.0)
	b.wide = maxf(2.5, wide * 0.9)
	b.line = line if line.a > 0.0 else Color(RIM, minf(1.0, fill.a * 0.9))
	b.shake = 0.6
	match kind:
		&"numbers", &"money", &"mission", &"key", &"title_back":
			b.fill = Color(fill, minf(1.0, fill.a + 0.14))
		&"slot", &"slot_held":
			b.line = Color(RIM.darkened(0.25), 1.0) if kind == &"slot_held" else Color(RIM, 0.7)
			b.wide = 4.0 if kind == &"slot_held" else 2.5
		&"panel", &"card", &"map", &"title_card":
			b.fill_low = Color(fill.darkened(0.05), fill.a)
			b.glow = Color(0.3, 0.2, 0.16, 0.12)
			b.reach = 7.0
			b.drop = 4.0
		&"title_first", &"title_button", &"button", &"tab", &"tab_open", &"price":
			b.fill_low = Color(fill.darkened(0.07), fill.a)
	return b
