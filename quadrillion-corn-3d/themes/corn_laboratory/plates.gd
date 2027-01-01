extends RefCounted
## The glass of Corn Laboratory (#292): white cards with round corners, a hair of grey round each and a soft shade under it, as labels lie on a bench. What
## the hand is on has an orange line; a short orange stroke says where a card begins.
const Plate := preload("res://themes/plate.gd")
const GREY := Color(0.52, 0.59, 0.65)
const ORANGE := Color(0.91, 0.45, 0.10)

static func plate(kind: StringName, fill: Color, round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind in [&"bar_full", &"focus"]:
		return null
	var b := Plate.new()
	b.fill = fill
	b.corner = "round"
	b.radius = clampf(round * 1.1, 5.0, 20.0)
	b.wide = maxf(1.0, wide * 0.55)
	b.line = line if line.a > 0.0 else Color(GREY, minf(1.0, fill.a * 0.9))
	b.glow = Color(0.10, 0.16, 0.22, 0.10)
	b.reach = 5.0
	match kind:
		&"numbers", &"money", &"mission", &"key", &"title_back":
			b.fill = Color(fill, minf(1.0, fill.a + 0.14))
			b.dash = Color(ORANGE, 0.95)
		&"slot", &"slot_held":
			b.line = Color(ORANGE, 1.0) if kind == &"slot_held" else Color(GREY, 0.8)
			b.wide = 3.0 if kind == &"slot_held" else 1.0
			b.inner = Color(1, 1, 1, 0.9) if kind == &"slot_held" else Color(0, 0, 0, 0)
			b.inset = 3.0
		&"panel", &"card", &"map", &"title_card":
			b.fill_low = Color(fill.darkened(0.045), fill.a)
			b.dash = Color(ORANGE, 0.95)
			b.glow = Color(0.10, 0.16, 0.22, 0.14)
			b.reach = 9.0
		&"title_first", &"title_button", &"button", &"tab", &"tab_open", &"price":
			b.fill_low = Color(fill.darkened(0.07), fill.a)
			b.dash = Color(1, 1, 1, 0.7) if kind == &"title_first" else Color(0, 0, 0, 0)
	return b
