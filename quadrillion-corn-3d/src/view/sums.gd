extends PanelContainer
## What is given for good (#285), in a corner of the page of upgrades and nowhere else: every kind of bonus that whole fields have given, in words, with its
## sum. It is read from the rules' own sums (rules.lasting) and can only be read: nothing on it is pressed. What only counts in the field one stands in is not
## on it, and neither is what a field would give. More kinds than there is room for are scrolled to. Without any it is not there at all.

const Look := preload("res://src/theme/look.gd")
const Bonuses := preload("res://src/view/bonuses.gd")
const Words := preload("res://src/words.gd")
const MOST := 5                            # rows that are seen at once

var _rows: VBoxContainer = null
var _scroll: ScrollContainer = null
var _title: Label = null
var _told: Array = []                      # what is written now

func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	visible = false
	var all := VBoxContainer.new()
	all.mouse_filter = Control.MOUSE_FILTER_PASS
	all.add_theme_constant_override("separation", 2)
	add_child(all)
	_title = _label(17, Look.c(&"text.head"), all)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	all.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_PASS
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 0)
	_scroll.add_child(_rows)
	add_to_group("dressed")
	dress()

## What keeps the colours it was given: they are the worn theme's (#289). The rows are written anew.
func dress() -> void:
	var look := Look.plate(&"panel", Look.c(&"glass.panel", 0.95), 16, 2, Look.c(&"gold.edge", 0.45))
	look.set_content_margin_all(10)
	look.content_margin_left = 16
	look.content_margin_right = 16
	add_theme_stylebox_override("panel", look)
	Look.write(_title, Look.c(&"text.head"))
	_told = []

func _label(px: int, colour: Color, into: Control) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	into.add_child(l)
	return l

## Every kind that has a sum: [[its name in words, the sum as it is written] ...], in the order in which the rules came to have them.
static func told(rules: RefCounted) -> Array:
	var out: Array = []
	for stat: String in rules.lasting:
		if int(rules.lasting[stat]) > 0:
			out.append([Words.say(stat), Bonuses.percent(int(rules.lasting[stat]))])
	return out

func show_tick(rules: RefCounted) -> void:
	var now := told(rules)
	visible = not now.is_empty()
	if now == _told or now.is_empty():
		return
	_told = now
	_title.text = Words.say("for_good")
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var need := Vector2.ZERO                   # as wide as the widest of them, and as tall as one
	for row: Array in now:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_PASS
		line.add_theme_constant_override("separation", 18)
		_rows.add_child(line)
		_label(21, Look.c(&"text.row"), line).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(21, Look.c(&"gold.money"), line)
		(line.get_child(0) as Label).text = row[0]
		(line.get_child(1) as Label).text = row[1]
		need = need.max(line.get_combined_minimum_size())
	var more := now.size() > MOST
	_scroll.custom_minimum_size = Vector2(need.x + (14.0 if more else 0.0), need.y * minf(MOST + (0.5 if more else 0.0), now.size()))      # half a row more: there is something under it
	size = Vector2.ZERO
