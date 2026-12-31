extends RefCounted
## A theme of a test: every plate has a cut corner. null leaves a kind as it is usually.
static func plate(kind: StringName, fill: Color, _round: float, wide: int, line: Color, _shade: int, _drop: int) -> StyleBox:
	if kind == &"bar" or kind == &"bar_full":
		return null
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = line
	b.set_border_width_all(wide)
	b.corner_detail = 1
	b.corner_radius_top_left = 14
	b.corner_radius_bottom_right = 14
	return b
