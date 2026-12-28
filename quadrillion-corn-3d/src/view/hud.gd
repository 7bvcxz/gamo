extends Control
## What lies over the world: how much of this field is cut, the money, what is in the bags, and where to go when it is not in sight. Pictures and
## numbers, no sentences. A plant's health and a tool's damage are never shown.

const HINT_AFTER := 20 * 60               # ticks without a first blow before the mouse is drawn (the repository's rule: help comes late, or never)

var field_box: Control = null
var field_icon: TextureRect = null
var field_text: Label = null
var cash: Label = null
var corn_text: Label = null
var popcorn_box: Control = null
var popcorn_text: Label = null
var pips: Array[ColorRect] = []
var corn_icon: TextureRect = null
var _had := -1                            # plants cut when last looked at
var _got_at := -1000                      # and the tick at which it grew
var dot: ColorRect = null
var way: TextureRect = null
var hint: TextureRect = null
var _click: Texture2D = preload("res://assets/icons/click.svg")
var _hand: Texture2D = preload("res://assets/icons/hand.svg")
var bags: Control = null

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	field_box = _row(Control.PRESET_TOP_LEFT, Vector2(20, 16))
	field_icon = _icon("field", 44, field_box)
	field_text = _text(30, field_box)
	var right := _row(Control.PRESET_TOP_RIGHT, Vector2(-20, 16))
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	cash = _text(40, right)
	cash.add_theme_color_override("font_color", Color("ffe680"))
	bags = _row(Control.PRESET_BOTTOM_LEFT, Vector2(20, -76))
	corn_icon = _icon("corn", 52, bags)
	corn_icon.pivot_offset = Vector2(26, 26)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	bags.add_child(stack)
	corn_text = _text(30, stack)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 3)
	stack.add_child(line)
	for i in 10:                                       # one for each corn of a batch
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(9, 9)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(pip)
		pips.append(pip)
	popcorn_box = HBoxContainer.new()
	popcorn_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bags.add_child(popcorn_box)
	_icon("popcorn", 52, popcorn_box)
	popcorn_text = _text(30, popcorn_box)
	dot = ColorRect.new()
	dot.size = Vector2(6, 6)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)
	way = _icon("arrow", 56, self)
	way.pivot_offset = Vector2(28, 28)
	hint = _icon("click", 84, self)

func _row(corner: int, at: Vector2) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	row.set_anchors_and_offsets_preset(corner as Control.LayoutPreset)
	row.position += at
	return row

func _icon(id: String, side: float, parent: Control) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://assets/icons/%s.svg" % id)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(side, side)
	t.size = Vector2(side, side)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

func _text(size_px: int, parent: Control) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_outline_color", Color(0.10, 0.08, 0.05, 0.9))
	l.add_theme_constant_override("outline_size", 9)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## 1234567 -> 1,234,567. Beyond a million millions it is shortened by its own steps later (Step 10).
static func number(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + out

static func money(cents: int) -> String:
	return "$" + number(cents / 100) + ("" if cents % 100 == 0 else ".%02d" % (cents % 100))

func show_tick(rules: RefCounted, paused: bool, fingers := false) -> void:
	for_fingers(fingers)
	var c: int = rules.here()
	var icon := "field" if c >= 0 else "home"
	if field_icon.get_meta("is", "") != icon:
		field_icon.set_meta("is", icon)
		field_icon.texture = load("res://assets/icons/%s.svg" % icon)
	_say(field_text, "%s / %s" % [number(rules.field.cut[c]), number(int(rules.field.clusters[c]["size"]))] if c >= 0 else "")
	_say(cash, money(rules.cents))
	_say(corn_text, number(rules.corn))
	_say(popcorn_text, number(rules.popcorn))
	popcorn_box.visible = rules.popcorn > 0
	var batch := int(rules.data["machine"]["corn"])
	for i in pips.size():
		pips[i].color = Color("ffcf3f") if rules.corn * pips.size() >= (i + 1) * batch else Color(0, 0, 0, 0.45)
	dot.position = size * 0.5 - dot.size * 0.5
	dot.color = Color("ffe066") if rules.aimed() >= 0 else Color(1, 1, 1, 0.75)
	var bump: float = maxf(0.0, 1.0 - (rules.tick - _got_at) / 12.0)      # a corn that came in jumps
	if rules.harvested != _had:
		if _had >= 0 and rules.harvested > _had:
			_got_at = rules.tick
		_had = rules.harvested
	corn_icon.scale = Vector2.ONE * (1.0 + 0.35 * bump)
	hint.visible = rules.harvested == 0 and rules.struck_at < 0 and rules.tick > HINT_AFTER and not paused
	hint.texture = _hand if fingers else _click
	hint.position = size * 0.5 + Vector2(-42, 60 + 8.0 * sin(rules.tick * 0.1))

## The left thumb has the lower corner: then the bags are under the field's count.
func for_fingers(yes: bool) -> void:
	bags.position = Vector2(20, 76) if yes else Vector2(20, size.y - 76)

func _say(l: Label, words: String) -> void:
	if l.text != words:                                # a label that is told the same lays itself out again all the same
		l.text = words

## The arrow at the rim: where the wanted building is when it is not in sight.
func point(camera: Camera3D, to: Variant) -> void:
	if to == null:
		way.visible = false
		return
	var seen: Vector3 = camera.global_transform.affine_inverse() * (to as Vector3)
	var at := camera.unproject_position(to) if seen.z < -0.1 else Vector2.ZERO
	var room := Rect2(Vector2.ZERO, size).grow(-90.0)
	way.visible = seen.z >= -0.1 or not room.has_point(at)
	if not way.visible:
		return
	var out := Vector2(seen.x, -seen.y * 0.4).normalized()
	if seen.z >= -0.1:
		out = Vector2(signf(seen.x) if absf(seen.x) > 0.01 else 1.0, 0.15).normalized()
	var half := room.size * 0.5
	var far := minf(half.x / maxf(absf(out.x), 0.001), half.y / maxf(absf(out.y), 0.001))
	way.position = size * 0.5 + out * far - way.pivot_offset
	way.rotation = out.angle()
