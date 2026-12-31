extends Control
## What the fields give. The words are written elsewhere: what the field here gives under its count (hud.gd), what is given for good on the page of upgrades
## (sums.gd). Here are the two moments: the ring round a gift that was just found, and the feast when the last plant of a field falls, which goes to where its
## sum is kept. All of it follows from the rules and their clock, so a game that is read again in the middle of a feast goes on with it.

const Words := preload("res://src/words.gd")
const Told := preload("res://src/view/told.gd")
const ICONS := {"harvest": "quick", "price": "coin", "walk": "feet"}
const RISES := 26                          # ticks until the badge stands
const LEAVES := 130                        # until it leaves for the upgrades
const LANDS := 160                         # until it is there
const REVEAL := 44                         # ticks of the ring round a gift that was just found (#260)
const FEAST := 190                         # and all is over

var _rules: RefCounted = null
var _icons: Dictionary = {}
var _pop: Texture2D = preload("res://assets/icons/one_pop.svg")
var _font: Font = ThemeDB.fallback_font
var here_box := Rect2()                    # where what this field gives is written; empty when there is nothing
var _to := Vector2.ZERO                    # where a feast goes: the button of the upgrades
var _shown := ""                           # what was drawn last: nothing is drawn again that is the same

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for stat in ICONS:
		_icons[stat] = load("res://assets/icons/%s.svg" % ICONS[stat])

## 30 -> +0.3%, 125 -> +1.25%
static func percent(bp: int) -> String:
	return "+%d.%s%%" % [bp / 100, ("%02d" % (bp % 100)).trim_suffix("0") if bp % 100 != 0 else "0"]

## What the field the player is in gives, in words; "" where there is none, or while it is not known. What is shown of a gift, and never the gift itself (#260).
static func here(rules: RefCounted) -> String:
	var b: Dictionary = rules.shown_gift(rules.zone) if rules.zone >= 0 else {"stat": ""}
	return "%s %s" % [Words.say(b["stat"]), percent(int(b["bp"]))] if b["stat"] != "" else ""

func show_tick(rules: RefCounted, written: Rect2, goal: Vector2, paused: bool) -> void:
	_rules = rules
	visible = not paused
	here_box = written
	_to = goal
	var moves: bool = not _feasts().is_empty() or _found_since() < REVEAL + 2
	var now := "%s %s" % [_to, size]
	if moves or now != _shown:
		_shown = now if not moves else ""
		queue_redraw()

## 1 in the tick in which a feast arrives at the upgrades, 0 a third of a second later.
func arrived() -> float:
	return _feasts().reduce(func(most: float, f: Array) -> float: return maxf(most, 1.0 - (int(f[1]) - LANDS) / 24.0 if int(f[1]) >= LANDS else 0.0), 0.0)

## How much larger what is written is now: it swells when the gift was just found.
func swell() -> float:
	var fresh := _found_since()
	return 1.0 + 0.35 * sin(PI * clampf(fresh / 26.0, 0.0, 1.0)) if fresh < REVEAL else 1.0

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

func _draw() -> void:
	if _rules == null:
		return
	var fresh := _found_since()                    # found just now: a ring that widens and is gone, once
	if here_box.size != Vector2.ZERO and fresh < REVEAL:
		var part := fresh / float(REVEAL)
		draw_arc(here_box.get_center(), 30.0 + 150.0 * part, 0.0, TAU, 40, Color(1.0, 0.93, 0.55, 0.85 * (1.0 - part)), 5.0 * (1.0 - part) + 1.0, true)
	var feasts := _feasts()
	for i in feasts.size():
		if int(feasts[i][1]) < LANDS:
			_feast(feasts[i][0], feasts[i][1], (i - (feasts.size() - 1) * 0.5) * 330.0, _to)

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
