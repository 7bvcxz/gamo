extends Control
## The first run's six things, one at a time, under the upgrade button: a picture, a few words, and a count where there is one. It shows what the
## rules say (rules.gd `guide`) and nothing of its own: it asks for nothing, takes no finger and cannot be pressed. When one is done it says so for a
## moment; after the sixth it is gone for good.

const Words := preload("res://src/words.gd")
const ICONS := {"hit": "palm", "one": "corn", "ten": "corn", "pop": "machine", "sell": "coin", "hand": "up", "field": "field", "gate": "pen_key"}
const SAYS := 54                           # ticks for which a thing that was just done is shown with its tick
const WIDE := 318.0
const HIGH := 50.0

var _rules: RefCounted = null
var _icons: Dictionary = {}
var _font: Font = ThemeDB.fallback_font
var _shown := ""
var box := Rect2()                         # where it is, for the layout and for a test: empty when nothing is shown
var words := ""                            # what it says now, for a test
var big := 1.0                             # on an upright glass a unit of the canvas is small: everything a third larger

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id: String in ICONS.values():
		_icons[id] = load("res://assets/icons/%s.svg" % id)

## What is asked for now, in words. The fourth has three faces: the corn has to go in, it pops, it waits to be taken.
static func say(rules: RefCounted) -> String:
	match rules.guide_now():
		"ten":
			return "%s %d/%d" % [Words.say("guide_ten"), mini(rules.harvested, rules.GUIDE_TEN), rules.GUIDE_TEN]
		"pop":
			return Words.say("guide_take") if rules.tray > 0 else Words.say("guide_popping") if rules.popping_until != 0 or rules.hopper > 0 else Words.say("guide_pop")
		"field":
			var k: int = rules.pen_field()
			return "%s %d/%d" % [Words.say("guide_field"), rules.field.cut[k], int(rules.field.clusters[k]["size"])]
		"":
			return ""
	return Words.say("guide_" + rules.guide_now())

## `under`: the upgrade button's box. The panel hangs under it, its right edge on the button's.
func show_tick(rules: RefCounted, under: Rect2, paused: bool) -> void:
	_rules = rules
	var since: int = rules.tick - rules.guide_at
	var done: bool = rules.guide >= rules.asks.size()
	visible = not paused and (not done or since < SAYS)
	words = say(rules) if visible else ""
	big = 1.32 if size.y > size.x else 1.0
	var wide := maxf(WIDE * big, needs(words))      # the longest of them with its count is wider than the others (Step 32: on a phone "Cut the whole field 61/100" ran out of the glass)
	box = Rect2(under.end.x - wide, under.end.y + 30.0, wide, HIGH * big) if visible else Rect2()
	var now := "%s %d %s %s %s %s" % [words, rules.guide, box, since < SAYS + 14, Words.lang, big]
	if since < SAYS + 14 or now != _shown:
		_shown = now
		queue_redraw()

## How wide the panel has to be for these words: the picture before them, and room for the tick after them.
func needs(said: String) -> float:
	return 62.0 * big + _font.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(23 * big)).x + 44.0 * big

func _draw() -> void:
	if _rules == null or box.size.x == 0.0:
		return
	var since: int = _rules.tick - _rules.guide_at
	var just: bool = since < SAYS and _rules.guide > 0          # the one before is shown as done
	var what: String = _rules.asks[_rules.guide - 1] if just else _rules.guide_now()
	if what == "":
		return
	var said: String = Words.say("guide_" + what) if just else words
	var slide: float = 0.0 if just else (1.0 - smoothstep(0.0, 14.0, float(since - SAYS))) * 26.0      # the next one comes in from the right
	var text := roundi(23 * big)
	var wide := needs(said)
	var at := Rect2(box.end.x - wide + slide, box.position.y, wide, HIGH * big)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.13, 0.26, 0.12, 0.90) if just else Color(0.09, 0.13, 0.11, 0.82)
	back.set_corner_radius_all(roundi(14 * big))
	back.set_border_width_all(2)
	back.border_color = Color("9be870") if just else Color(1.0, 0.82, 0.25, 0.95)
	draw_style_box(back, at)
	draw_texture_rect(_icons[ICONS[what]], Rect2(at.position + Vector2(10, 7) * big, Vector2(36, 36) * big), false)
	draw_string(_font, at.position + Vector2(56, 33) * big, said, HORIZONTAL_ALIGNMENT_LEFT, -1, text, Color("d9f7c4") if just else Color.WHITE)
	var mark := at.position + Vector2(at.size.x - 24.0 * big, HIGH * big * 0.5)
	if just:                                           # done: a tick that swells once
		var up := 1.0 + 0.5 * sin(PI * clampf(since / 16.0, 0.0, 1.0))
		draw_circle(mark, 12.0 * up * big, Color("9be870"))
		draw_polyline(PackedVector2Array([mark + Vector2(-6, 0) * up * big, mark + Vector2(-2, 5) * up * big, mark + Vector2(7, -5) * up * big]), Color("12300c"), 3.5 * big, true)
	else:                                              # which of the six it is: small dots
		for i in _rules.asks.size():
			draw_circle(Vector2(at.position.x + (58.0 + i * 11.0) * big, at.end.y - 7.0 * big), 3.0 * big, Color("9be870") if i < _rules.guide else (Color("ffd23f") if i == _rules.guide else Color(1, 1, 1, 0.28)))
