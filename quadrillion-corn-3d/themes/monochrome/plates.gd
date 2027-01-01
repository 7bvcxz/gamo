extends RefCounted
## The glass of Monochrome (#293): black cards with a white rule, square at the corners, as the plates of a printed book. What the hand is on is the
## other way round: its rule is twice as thick, and a second one runs within.
const Plate := preload("res://themes/plate.gd")
const WHITE := Color(0.96, 0.96, 0.96)

static func plate(kind: StringName, fill: Color, round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind in [&"bar_full", &"focus"]:
		return null
	var b := Plate.new()
	b.fill = fill
	b.corner = "square" if kind in [&"panel", &"card", &"map", &"title_card", &"numbers", &"money"] else "cut"
	b.radius = clampf(round * 0.4, 3.0, 8.0)
	b.wide = maxf(1.5, wide * 0.6)
	b.line = line if line.a > 0.0 else Color(WHITE, minf(1.0, fill.a * 0.7))
	match kind:
		&"slot", &"slot_held":
			b.line = Color(WHITE, 1.0 if kind == &"slot_held" else 0.4)
			b.wide = 3.0 if kind == &"slot_held" else 1.5
			b.inner = Color(WHITE, 0.8) if kind == &"slot_held" else Color(0, 0, 0, 0)
			b.inset = 5.0
		&"panel", &"card", &"map", &"title_card":
			b.inner = Color(WHITE, 0.35)
			b.inset = 5.0
		&"numbers", &"money", &"mission", &"key", &"title_back":
			b.fill = Color(fill, minf(1.0, fill.a + 0.16))
	return b
