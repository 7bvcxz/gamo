extends RefCounted
## The glass of Midnight Harvest (#291): plates of enamelled iron with a screw in each corner, and behind numbers an old tube that draws in lines.
const Plate := preload("res://themes/plate.gd")

static func plate(kind: StringName, fill: Color, round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind in [&"bar_full", &"focus"]:
		return null
	var b := Plate.new()
	b.fill = fill
	b.corner = "cut"
	b.radius = minf(7.0, round * 0.45)
	b.wide = maxf(wide, 1.0)
	b.line = line if line.a > 0.0 else Color(0.66, 0.60, 0.42, fill.a * 0.55)
	match kind:
		&"numbers", &"money", &"mission", &"slot", &"slot_held", &"key", &"title_back":
			b.fill = Color(fill.darkened(0.25), minf(1.0, fill.a + 0.18))
			b.bars = Color(0.62, 0.85, 0.58, 0.055)
			b.inner = Color(0, 0, 0, 0.45)
			b.inset = b.wide + 1.0
		&"panel", &"card", &"map", &"title_card":
			b.fill_low = Color(fill.darkened(0.22), fill.a)
			b.screws = Color(0.62, 0.58, 0.45, 0.9)
			b.inner = Color(line.lightened(0.1), 0.28) if line.a > 0.0 else Color(0.66, 0.60, 0.42, 0.28)
			b.inset = b.wide + 4.0
			b.glow = Color(0, 0, 0, 0.45)
			b.reach = 5.0
			b.drop = 3.0
		&"title_first", &"title_button", &"button", &"tab", &"tab_open", &"price":
			b.fill_low = Color(fill.darkened(0.30), fill.a)
			b.inner = Color(1.0, 0.92, 0.70, 0.22)
			b.inset = b.wide + 1.5
			b.glow = Color(0, 0, 0, 0.35)
			b.reach = 3.0
			b.drop = 2.0
		&"bar":
			b.fill = Color(fill.darkened(0.3), fill.a)
	return b
