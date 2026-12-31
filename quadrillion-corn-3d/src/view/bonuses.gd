extends Control
## What the fields give: beside the count, what this one gives while one is in it; at the top, what is given for good; and the feast when the last plant of
## a field falls. All of it follows from the rules and their clock, so a game that is read again in the middle of a feast goes on with it.

const Words := preload("res://src/words.gd")
const Told := preload("res://src/view/told.gd")
const ICONS := {"harvest": "quick", "price": "coin", "walk": "feet"}
const EACH := 134.0                        # the room of one sum in the row of what is given for good
const UNDER := 54.0                        # the room under the count that the field's own bonus takes: the bags of a thumb's glass begin below it
const RISES := 26                          # ticks until the badge stands
const LEAVES := 130                        # until it leaves for the top
const LANDS := 160                         # until it is there, and counts
const REVEAL := 44                         # ticks of the ring round a gift that was just found (#260)
const FEAST := 190                         # and all is over

var _rules: RefCounted = null
var _icons: Dictionary = {}
var _pop: Texture2D = preload("res://assets/icons/one_pop.svg")
var _font: Font = ThemeDB.fallback_font
var _beside := Vector2.ZERO                # where the field's own bonus begins: after the count, or under it
var _high := 38.0                          # where the row of what is given for good is: under the count and the bags on an upright glass
var _small := false                        # an upright glass: the words a size smaller, so that they end before the pause button
var room_right := INF                      # the row of what is given for good ends before this: the keys beside the money begin there (hud.gd)
var row_box := Rect2()                     # where that row was laid last, for a test: empty when nothing is given yet
var here_box := Rect2()                    # where what this field gives was drawn last, for a test: empty when there is none
var _shown := ""                           # what was drawn last: nothing is drawn again that is the same

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for stat in ICONS:
		_icons[stat] = load("res://assets/icons/%s.svg" % ICONS[stat])

## 30 -> +0.3%, 125 -> +1.25%
static func percent(bp: int) -> String:
	return "+%d.%s%%" % [bp / 100, ("%02d" % (bp % 100)).trim_suffix("0") if bp % 100 != 0 else "0"]

## The height of the row of what is given for good, as it will be laid in this tick.
func row(fingers := false) -> float:
	return (112.0 if fingers else 38.0) if size.x > size.y else 282.0      # a thumb's glass has the pause button at the top in the middle

func show_tick(rules: RefCounted, count: Control, paused: bool, fingers := false) -> void:
	_rules = rules
	visible = not paused
	_high = row(fingers)
	_small = size.x < size.y
	_beside = count.position + Vector2(0.0, count.size.y + 27.0)      # under the count, on every glass (#249): beside it there is the pause button on a narrow one
	here_box = Rect2()                             # worked out here and not while drawing: without a screen nothing is drawn
	if rules.zone >= 0 and rules.shown_gift(rules.zone)["stat"] != "":      # what is shown of a gift, and never the gift itself (#260)
		var b: Dictionary = rules.shown_gift(rules.zone)
		var words := "%s %s" % [Words.say(b["stat"]), percent(int(b["bp"]))]
		here_box = Rect2(_beside.x, _beside.y - 21.0, 60.0 + _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 20 if _small else 24).x + (40.0 if rules.cleared(rules.zone) else 0.0), 42.0)
	var given: int = ICONS.keys().filter(func(s: String) -> bool: return int(rules.lasting.get(s, 0)) > 0).size()
	row_box = Rect2(_middle(given) - given * EACH * 0.5, _high - 21.0, given * EACH, 42.0) if given > 0 else Rect2()
	var moves: bool = rules.tick - rules.zone_since <= 16 or not _feasts().is_empty() or _found_since() < REVEAL + 2
	var now := "%d %s %s %s %s %s %s" % [rules.zone, rules.lasting, _beside, size, rules.zone >= 0 and rules.cleared(rules.zone), Words.lang, row_box]
	if moves or now != _shown:
		_shown = now if not moves else ""
		queue_redraw()

## The middle of the row of what is given for good: the middle of the glass, or as far to the left of it as the keys beside the money ask.
func _middle(given: int) -> float:
	return minf(size.x * 0.5, room_right - 8.0 - given * EACH * 0.5)

## Ticks since the gift of the field the player is at became known by coming to it; many when that was not lately.
func _found_since() -> int:
	if _rules == null or _rules.zone < 0:
		return 100000
	if Told.since(_rules, "found") == 100000:
		return 100000
	var id: String = _rules.field.clusters[_rules.zone]["id"]
	for i in range(_rules.news.size() - 1, maxi(-1, _rules.news.size() - 80), -1):
		var n: Dictionary = _rules.news[i]
		if String(n["kind"]) == "found" and n["field"] == id and n["how"] == "contact":
			return _rules.tick - int(n["tick"])
	return 100000

## The fields whose feast is on: [place in field.clusters, its age], the oldest first.
func _feasts() -> Array:
	var out: Array = []
	for k in _rules.field.clusters.size():
		var age: int = _rules.tick - int(_rules.cleared_at.get(_rules.field.clusters[k]["id"], -100000))
		if age >= 0 and age < FEAST and _rules.cleared(k):
			out.append([age, k])
	out.sort()
	out.reverse()
	return out.map(func(a: Array) -> Array: return [a[1], a[0]])

## `from`: 0.5 swells from its middle, less from nearer its left end (one that hangs under the count swells to the right, into the glass).
func _chip(at: Vector2, stat: String, words: String, up: float, gold: bool, from := 0.5) -> float:
	var text := 20 if _small and from != 0.5 else 24
	var wide := 46.0 + _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, text).x + 14.0
	draw_set_transform(at + Vector2(wide * 0.5, 0) + Vector2(wide * (0.5 - from) * (up - 1.0), 0), 0.0, Vector2.ONE * up)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.36, 0.23, 0.03, 0.86) if gold else Color(0.09, 0.15, 0.11, 0.78)
	box.set_corner_radius_all(21)
	box.set_border_width_all(2)
	box.border_color = Color("ffd23f") if gold else Color(0.72, 0.95, 0.54, 0.9)
	draw_style_box(box, Rect2(-wide * 0.5, -21, wide, 42))
	draw_texture_rect(_icons[stat], Rect2(-wide * 0.5 + 8, -16, 32, 32), false)
	draw_string(_font, Vector2(-wide * 0.5 + 46, 9), words, HORIZONTAL_ALIGNMENT_LEFT, -1, text, Color("ffe680") if gold else Color("c8f7a0"))
	draw_set_transform(Vector2.ZERO)
	return wide

func _draw() -> void:
	if _rules == null:
		return
	if _rules.zone >= 0:                               # what this field gives: green while it stands and counts here; gold with a tick when it is cut and counts everywhere
		var here: Dictionary = _rules.shown_gift(_rules.zone)
		if here["stat"] != "":
			var since: int = _rules.tick - _rules.zone_since
			var done: bool = _rules.cleared(_rules.zone)
			var fresh := _found_since()                    # found just now: the chip comes with a ring that widens and is gone, once
			var up := 1.0 + 0.3 * sin(PI * clampf(since / 16.0, 0.0, 1.0))
			if fresh < REVEAL:
				up = 1.0 + 0.55 * sin(PI * clampf(fresh / 26.0, 0.0, 1.0))
				var part := fresh / float(REVEAL)
				draw_arc(_beside + Vector2(96.0, 0.0), 30.0 + 150.0 * part, 0.0, TAU, 40, Color(1.0, 0.93, 0.55, 0.85 * (1.0 - part)), 5.0 * (1.0 - part) + 1.0, true)
			var wide := _chip(_beside, here["stat"], "%s %s" % [Words.say(here["stat"]), percent(int(here["bp"]))], up, done, 0.2)
			if done:
				var at := _beside + Vector2(wide + 20.0, 0.0)
				draw_circle(at, 15.0, Color("ffd23f"))
				draw_polyline(PackedVector2Array([at + Vector2(-7, 0), at + Vector2(-2, 6), at + Vector2(8, -6)]), Color("3a2a05"), 4.0, true)
	var feasts := _feasts()
	var on_the_way: Dictionary = {}                # what has not landed yet is not in the sum that is shown
	var landed: Dictionary = {}
	for f: Array in feasts:
		var b: Dictionary = _rules.buff(f[0])
		if int(f[1]) < LANDS:
			on_the_way[b["stat"]] = int(on_the_way.get(b["stat"], 0)) + int(b["bp"])
		else:
			landed[b["stat"]] = int(f[1]) - LANDS
	var all: Array = ICONS.keys().filter(func(s: String) -> bool: return int(_rules.lasting.get(s, 0)) > 0)
	var at: Dictionary = {}
	for i in all.size():
		at[all[i]] = Vector2(_middle(all.size()) + (i - (all.size() - 1) * 0.5) * EACH, _high)
		var sum: int = int(_rules.lasting[all[i]]) - int(on_the_way.get(all[i], 0))
		if sum > 0:
			var up: float = 1.0 + 0.4 * sin(PI * clampf(int(landed.get(all[i], 1000)) / 24.0, 0.0, 1.0))
			_chip(at[all[i]] - Vector2(60, 0), all[i], percent(sum), up, true)
	for i in feasts.size():
		if int(feasts[i][1]) < LANDS:
			_feast(feasts[i][0], feasts[i][1], (i - (feasts.size() - 1) * 0.5) * 330.0, at.get(_rules.buff(feasts[i][0])["stat"], Vector2(size.x * 0.5, _high)))

func _feast(k: int, age: int, aside: float, to: Vector2) -> void:
	var b: Dictionary = _rules.buff(k)
	if b["stat"] == "":
		return
	var middle := Vector2(size.x * 0.5 + aside * minf(1.0, size.x / 1100.0), size.y * 0.31)
	var way := smoothstep(LEAVES, LANDS, age)
	var up := minf(1.0, age / float(RISES))
	var wide := 1.0 + 0.45 * sin(PI * up) * (1.0 - up) if up >= 0.35 else up / 0.35 * 1.3
	var at := middle.lerp(to, way * way)
	var big := wide * lerpf(1.0, 0.3, way)
	if way == 0.0:
		for i in 14:                               # rays that turn behind it
			var a := TAU * i / 14.0 + age * 0.012
			var far := 150.0 * minf(1.0, age / 14.0)
			draw_colored_polygon(PackedVector2Array([at, at + Vector2.from_angle(a - 0.085) * far, at + Vector2.from_angle(a + 0.085) * far]), Color(1.0, 0.86, 0.32, 0.42 * (1.0 - smoothstep(LEAVES - 30, LEAVES, age))))
	for i in 46:                                   # popcorn that is thrown up and comes down
		var h := hash(Vector2i(k, i))
		var t := (age - (h & 7)) / 60.0
		if t <= 0.0 or t > 2.0:
			continue
		var p := middle + Vector2((((h >> 4) & 255) / 255.0 - 0.5) * 760.0 * t, -(260.0 + ((h >> 12) & 255) * 1.7) * t + 420.0 * t * t)
		var s := 20.0 + ((h >> 20) & 15)
		draw_set_transform(p, t * (((h >> 24) & 7) - 3.5))
		draw_texture_rect(_pop, Rect2(-s * 0.5, -s * 0.5, s, s), false, Color(1, 1, 1, 1.0 - smoothstep(1.4, 2.0, t)))
	draw_set_transform(at, 0.0, Vector2.ONE * big)
	draw_circle(Vector2.ZERO, 78.0, Color("fff3d8"))
	draw_circle(Vector2.ZERO, 70.0, Color("ffb31a"))
	draw_texture_rect(_icons[b["stat"]], Rect2(-50, -50, 100, 100), false)
	draw_set_transform(Vector2.ZERO)
	if way == 0.0:
		var words := percent(int(b["bp"]))
		var w := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 58).x
		var under := middle + Vector2(-w * 0.5, 146.0)
		var seen := smoothstep(10.0, 22.0, age) * (1.0 - smoothstep(LEAVES - 14, LEAVES, age))
		draw_string_outline(_font, under, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 58, 14, Color(0.10, 0.08, 0.05, 0.9 * seen))
		draw_string(_font, under, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 58, Color(1.0, 0.92, 0.5, seen))
