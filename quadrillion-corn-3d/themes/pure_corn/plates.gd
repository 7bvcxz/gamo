extends RefCounted
## The glass of Pure Corn (#293): a plate is a soft round of off-white and nothing more. No rim, unless the hand is on it: then one line of mint.
const Plate := preload("res://themes/plate.gd")
const MINT := Color(0.36, 0.68, 0.56)

static func plate(kind: StringName, fill: Color, round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind in [&"bar_full", &"focus"]:
		return null
	var b := Plate.new()
	b.fill = fill
	b.corner = "round"
	b.radius = clampf(round * 1.5, 8.0, 28.0)
	b.wide = maxf(1.0, wide * 0.45)
	b.line = Color(line, line.a * 0.8) if line.a > 0.0 else Color(0, 0, 0, 0)
	b.glow = Color(0.16, 0.24, 0.22, 0.07)
	b.reach = 6.0
	match kind:
		&"numbers", &"money", &"mission", &"key", &"title_back":
			b.fill = Color(fill, minf(1.0, fill.a + 0.12))
		&"slot", &"slot_held":
			b.line = Color(MINT, 1.0) if kind == &"slot_held" else Color(0, 0, 0, 0)
			b.wide = 2.5
		&"panel", &"card", &"map", &"title_card":
			b.glow = Color(0.16, 0.24, 0.22, 0.10)
			b.reach = 12.0
	return b
