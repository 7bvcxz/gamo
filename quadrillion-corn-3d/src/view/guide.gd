extends Control
## The mission of the first run, one at a time, under the upgrade button: a picture, a title, one short line under it, and how far it is where there is
## something to count (#269). It shows what the rules say (rules.gd `mission`) and nothing of its own: it asks for nothing, takes no finger and cannot
## be pressed. When one is done it says so for a moment. Who does not get on for twenty seconds gets one more line; when the last one is done the
## whole of it fades, for good.

const Words := preload("res://src/words.gd")
const ICONS := {"hit": "palm", "one": "corn", "ten": "corn", "pop": "machine", "sell": "coin", "hand": "up", "bag": "bag", "field": "field", "gate": "pen_key"}
const HELPS := {"hit": "help_hit", "one": "help_one", "ten": "help_ten", "pop": "help_arrow", "sell": "help_arrow", "hand": "help_hand", "field": "help_arrow", "gate": "help_gate"}
const SAYS := 54                           # ticks for which a thing that was just done is shown with its tick
const COMES := 14                          # ticks in which the next one comes
const LEAVES := 9                          # and those in which the one that is done goes before it
const FADES := 40                          # and those in which the last one goes
const WIDE := 300.0
const TITLE := 24
const SMALL := 20

var keys := {}                             # what is written on the keys that help names: hud.gd name_keys()
var _rules: RefCounted = null
var _icons: Dictionary = {}
var _font: Font = ThemeDB.fallback_font
var _shown := ""
var _fingers := false
var box := Rect2()                         # where it is, for the layout and for a test: empty when nothing is shown
var words := ""                            # the title with its count, as it is now
var more := ""                             # the line under it
var help := ""                             # and the one for who is stuck
var part := -1.0                           # how far it is, 0 to 1; -1 where there is nothing to count
var calm := false                          # who wants a picture that keeps still sees it fade and not slide
var _bar := 0.0                            # how far the bar is drawn: it runs after `part`
var big := 1.0                             # on a small glass a unit of the canvas is small: everything larger

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id: String in ICONS.values():
		_icons[id] = load("res://assets/icons/%s.svg" % id)

## What is asked for now: [title, the line under it, how far]. Making popcorn has four faces: there is not enough corn, it has to go in, it pops, it waits.
static func say(rules: RefCounted) -> Array:
	var what: String = rules.mission()
	match what:
		"":
			return ["", "", -1.0]
		"ten":
			var n := mini(rules.harvested, rules.GUIDE_TEN)
			return ["%s %d/%d" % [Words.say("guide_ten"), n, rules.GUIDE_TEN], Words.say("more_ten"), float(n) / rules.GUIDE_TEN]
		"pop":
			var batch: int = rules.value("machine.corn")
			if rules.tray > 0:
				return [Words.say("guide_take"), Words.say("more_take"), -1.0]
			if rules.popping_until != 0:
				return [Words.say("guide_popping"), Words.say("more_popping"), clampf(1.0 - float(rules.popping_until - rules.tick) / rules.value("machine.ticks"), 0.0, 1.0)]
			if rules.corn + rules.hopper < batch:
				return ["%s %d/%d" % [Words.say("guide_pop"), rules.corn + rules.hopper, batch], Words.say("more_need"), float(rules.corn + rules.hopper) / batch]
		"field":
			var k: int = rules.pen_field()
			var all := int(rules.field.clusters[k]["size"])
			return ["%s %d/%d" % [Words.say("guide_field"), rules.field.cut[k], all], Words.say("more_field"), float(rules.field.cut[k]) / all]
	return [Words.say("guide_" + what), Words.say("more_" + what), -1.0]

## The line for who is stuck: what to press, by its name on this machine; or that the arrow leads.
func _help(what: String) -> String:
	if not HELPS.has(what):
		return ""
	if keys.has(what):
		return Words.say(HELPS[what] + "_touch") if _fingers else Words.say(HELPS[what]) % keys[what]
	return Words.say(HELPS[what])

## `under`: the upgrade button's box. The panel hangs under it, its right edge on the button's.
func show_tick(rules: RefCounted, under: Rect2, paused: bool, fingers := false) -> void:
	_rules = rules
	_fingers = fingers
	var since: int = rules.tick - rules.guide_at
	var done: bool = rules.guide >= rules.asks.size()
	visible = not paused and (not done or since < SAYS + FADES)
	modulate.a = 1.0 - smoothstep(float(SAYS), float(SAYS + FADES), float(since)) if done else 1.0
	var now: Array = say(rules) if visible else ["", "", -1.0]
	words = now[0]
	more = now[1]
	part = now[2]
	help = _help(rules.mission()) if visible and rules.stuck() else ""
	big = 1.32 if size.y > size.x else (1.12 if fingers else 1.0)
	var wide := maxf(WIDE * big, needs(words, more, help))
	box = Rect2(under.end.x - wide, under.end.y + 30.0, wide, high() * big) if visible else Rect2()
	self_modulate.a = 1.0 if done else (smoothstep(-2.0, 3.0, float(since)) * (1.0 - smoothstep(float(SAYS - LEAVES), float(SAYS), float(since))) if since < SAYS and rules.guide_last != "" else smoothstep(0.0, float(COMES), float(since - SAYS + 1)))
	var runs := part if part <= 0.0 or absf(part - _bar) < 0.002 or since < SAYS else lerpf(_bar, part, 0.22)
	var all := "%s|%s|%s %.3f %d %s %s %s %s" % [words, more, help, runs, rules.guide, box, since < SAYS + COMES, Words.lang, big]
	_bar = runs
	if since < SAYS + COMES or all != _shown:
		_shown = all
		queue_redraw()

func high() -> float:
	return 70.0 + (26.0 if help != "" else 0.0) + (13.0 if part >= 0.0 else 0.0)

func _long(said: String, px: int) -> float:
	return _font.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(px * big)).x

## How wide the panel has to be for these lines: the picture before them, and a little room after them.
func needs(title: String, line := "", last := "") -> float:
	return 74.0 * big + maxf(_long(title, TITLE), maxf(_long(line, SMALL), _long(last, SMALL))) + 20.0 * big

func _draw() -> void:
	if _rules == null or box.size.x == 0.0:
		return
	var since: int = _rules.tick - _rules.guide_at
	var just: bool = since < SAYS + (FADES if _rules.guide >= _rules.asks.size() else 0) and _rules.guide_last != ""
	if just:
		_draw_done(Words.say("guide_" + _rules.guide_last), ICONS[_rules.guide_last], since)
		return
	var what: String = _rules.mission()
	if what == "":
		return
	var slide := 0.0 if calm else (1.0 - smoothstep(0.0, float(COMES), float(since - SAYS))) * 26.0      # the next one comes in from the right
	var at := Rect2(box.position + Vector2(slide, 0), box.size)
	_plate(at, Color(0.09, 0.13, 0.11, 0.82), Color(1.0, 0.82, 0.25, 0.95))
	draw_texture_rect(_icons[ICONS[what]], Rect2(at.position + Vector2(12, 12) * big, Vector2(46, 46) * big), false)
	var left := at.position + Vector2(70, 0) * big
	draw_string(_font, left + Vector2(0, 31) * big, words, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(TITLE * big), Color.WHITE)
	draw_string(_font, left + Vector2(0, 57) * big, more, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(SMALL * big), Color(0.84, 0.90, 0.85))
	var y := 70.0
	if help != "":
		draw_string(_font, left + Vector2(0, 83) * big, help, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(SMALL * big), Color("ffd23f"))
		y += 26.0
	if part >= 0.0:
		var bar := Rect2(left + Vector2(0, y - 2.0) * big, Vector2(at.size.x - 88.0 * big, 7.0 * big))
		draw_rect(bar, Color(1, 1, 1, 0.20))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * _bar, bar.size.y)), Color("9be870"))

## Done: green, with a tick that swells once.
func _draw_done(said: String, icon: String, since: int) -> void:
	var wide := 74.0 * big + _long(said, TITLE) + 52.0 * big
	var at := Rect2(box.end.x - wide, box.position.y, wide, 70.0 * big)
	_plate(at, Color(0.13, 0.26, 0.12, 0.90), Color("9be870"))
	draw_texture_rect(_icons[icon], Rect2(at.position + Vector2(12, 12) * big, Vector2(46, 46) * big), false)
	draw_string(_font, at.position + Vector2(70, 44) * big, said, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(TITLE * big), Color("d9f7c4"))
	var mark := Vector2(at.end.x - 28.0 * big, at.get_center().y)
	var up := (1.0 + (0.0 if calm else 0.5 * sin(PI * clampf(since / 16.0, 0.0, 1.0)))) * big
	draw_circle(mark, 12.0 * up, Color("9be870"))
	draw_polyline(PackedVector2Array([mark + Vector2(-6, 0) * up, mark + Vector2(-2, 5) * up, mark + Vector2(7, -5) * up]), Color("12300c"), 3.5 * big, true)

func _plate(at: Rect2, fill: Color, rim: Color) -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = fill
	back.set_corner_radius_all(roundi(14 * big))
	back.set_border_width_all(2)
	back.border_color = rim
	draw_style_box(back, at)
