extends RefCounted
## The glass of Neon Corn (#291): dark panes with two corners cut off, a hair of light round each, and a short thick stroke where the eye begins and ends.
const Plate := preload("res://themes/plate.gd")
const CYAN := Color(0.25, 0.95, 0.95)
const PINK := Color(1.0, 0.30, 0.70)

static func plate(kind: StringName, fill: Color, round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind in [&"bar_full", &"focus"]:
		return null
	var b := Plate.new()
	b.fill = fill
	b.corner = "cut"
	b.cut_two = true
	b.radius = clampf(round * 0.8, 4.0, 18.0)
	b.wide = maxf(1.0, wide * 0.6)
	b.line = line if line.a > 0.0 else Color(CYAN, fill.a * 0.45)
	match kind:
		&"numbers", &"money", &"mission", &"key", &"title_back":
			b.fill = Color(fill, minf(1.0, fill.a + 0.16))
			b.fill_low = Color(fill.lerp(Color(0.24, 0.10, 0.42), 0.5), minf(1.0, fill.a + 0.10))
			b.dash = Color(b.line, minf(1.0, b.line.a * 2.0))
		&"slot", &"slot_held":
			b.dash = Color(PINK if kind == &"slot" else b.line, 0.9 if kind == &"slot_held" else 0.45)
			b.glow = Color(b.line, 0.28 if kind == &"slot_held" else 0.0)
			b.reach = 5.0
		&"panel", &"card", &"map", &"title_card":
			b.fill_low = Color(fill.lerp(Color(0.20, 0.08, 0.38), 0.55), fill.a)
			b.dash = Color(PINK, 0.95)
			b.glow = Color(b.line.lerp(CYAN, 0.4), 0.16)
			b.reach = 9.0
		&"title_first", &"title_button", &"button", &"tab", &"tab_open", &"price":
			b.fill_low = Color(fill.lerp(Color(0.30, 0.10, 0.60), 0.45), fill.a)
			b.glow = Color(b.line, 0.20)
			b.reach = 6.0
			b.dash = Color(1, 1, 1, 0.55) if kind == &"title_first" else Color(b.line, 0.9)
	return b
