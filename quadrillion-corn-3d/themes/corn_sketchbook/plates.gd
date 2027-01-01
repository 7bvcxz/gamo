extends RefCounted
## The glass of Corn Sketchbook (#292): slips of paper, each with an outline a hand drew twice in pencil and never quite straight.
const Plate := preload("res://themes/plate.gd")
const PENCIL := Color(0.22, 0.22, 0.27)

static func plate(kind: StringName, fill: Color, round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind in [&"bar_full", &"focus"]:
		return null
	var b := Plate.new()
	b.fill = fill
	b.corner = "round"
	b.radius = clampf(round * 0.5, 3.0, 9.0)
	b.wide = maxf(1.2, wide * 0.5)
	b.line = line if line.a > 0.0 else Color(PENCIL, minf(1.0, fill.a * 0.95))
	b.shake = 1.1
	b.twice = true
	match kind:
		&"numbers", &"money", &"mission", &"key", &"title_back":
			b.fill = Color(fill, minf(1.0, fill.a + 0.14))
		&"slot", &"slot_held":
			b.line = Color(PENCIL, 1.0 if kind == &"slot_held" else 0.55)
			b.wide = 2.6 if kind == &"slot_held" else 1.2
			b.shake = 0.8
		&"panel", &"card", &"map", &"title_card":
			b.glow = Color(0.2, 0.18, 0.12, 0.12)
			b.reach = 6.0
			b.drop = 3.0
			b.shake = 1.6
		&"title_first", &"title_button", &"button", &"tab", &"tab_open", &"price":
			b.fill_low = Color(fill.darkened(0.05), fill.a)
	return b
