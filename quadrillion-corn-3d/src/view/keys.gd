extends Control
## Keys (#258), in the world of regions: how far the next key is, and the keys in the pocket. It hangs beside the money at the top right: a key, a
## pip for every field the next one costs, the same as a number, and a gold key with a count when one is held. A field that is done fills a pip;
## the pip that makes the key lets it rise in the middle of the glass, after the field's own feast, and fly into the pocket. Nothing is pressed
## for it. All of it follows from the rules and their clock. In the published world of two rings there are no keys, and nothing is drawn.

const WAITS := 150                         # ticks from the key being made to its show: the field's feast (bonuses.gd) is first
const RISES := 18                          # until it stands in the middle
const STANDS := 78                         # until it leaves for the pocket
const LANDS := 104                         # until it is there, and counts
const NO := 30                             # ticks the gauge shakes when a gate was tried without a key
const OVER := 210                          # ticks the sign of the jump stands after a gate was passed for the first time (#259)
const Pen := preload("res://src/view/pen.gd")
const MOST_PIPS := 6                       # a key that costs more is a number alone

var _rules: RefCounted = null
var _icon: Texture2D = preload("res://assets/icons/key.svg")
var _own: Texture2D = preload("res://assets/icons/pen_key.svg")      # the key of the enclosure a farm begins in (#265)
var _jump: Texture2D = preload("res://assets/icons/jump.svg")
var over_box := Rect2()                    # where the sign of the jump was laid last, for a test; empty when there is none
var _font: Font = ThemeDB.fallback_font
var _shown := ""
var _right := Vector2.ZERO                 # the right end of the row, at the height of its middle
var box := Rect2()                         # where the gauge was laid last, for a test; empty when there is none
var held_box := Rect2()                    # and the keys in the pocket
var showing := false                       # a key is on its way to the pocket

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## What is written now: {have, need, held, full}. A key that was just made is not in the pocket before its show has landed, and until the show
## begins the gauge stands full: what was filled is seen filled.
func state() -> Dictionary:
	var g: Dictionary = _rules.gauge()
	var held: int = _rules.keys_held()
	var out := {"have": int(g["have"]), "need": int(g["need"]), "held": held, "full": false, "age": -1}
	for i in range(_rules.news.size() - 1, -1, -1):
		var n: Dictionary = _rules.news[i]
		var age: int = _rules.tick - int(n["tick"])
		if age >= WAITS + LANDS:
			break
		if String(n["kind"]) == "key":
			out["held"] = maxi(0, int(out["held"]) - 1)
			if int(out["age"]) < 0:
				out["age"] = age - WAITS
				if age < WAITS + RISES:
					var needs: Array[int] = _rules.plan.key_needs()
					out["need"] = needs[int(n["nth"]) - 1]
					out["have"] = out["need"]
					out["full"] = true
	return out

func show_tick(rules: RefCounted, purse: Control, paused: bool, _fingers := false) -> void:
	_rules = rules
	visible = rules.keyed() and not paused
	box = Rect2()
	held_box = Rect2()
	showing = false
	if not rules.keyed():
		return
	_right = Vector2(purse.position.x - 22.0, purse.position.y + purse.size.y * 0.5)
	if rules.shut_in():                            # in the enclosure there is one key, its own: nothing is said yet of those of the regions
		over_box = Rect2()
		if rules.pen_key() and not Pen.on_its_way(rules):
			held_box = Rect2(_right.x - 56.0, _right.y - 21.0, 56.0, 42.0)
		var it := "pen %s %s %s" % [held_box, _right, size]
		if it != _shown:
			_shown = it
			queue_redraw()
		return
	var s := state()
	showing = int(s["age"]) >= 0
	var x := _right.x
	if int(s["need"]) > 0:
		var wide := _gauge_wide(s)
		box = Rect2(x - wide, _right.y - 21.0, wide, 42.0)
		x -= wide + 10.0
	if int(s["held"]) > 0 or showing:
		var wide := 50.0 + _font.get_string_size("x%d" % maxi(1, int(s["held"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 12.0
		held_box = Rect2(x - wide, _right.y - 21.0, wide, 42.0)
	over_box = Rect2(size.x * 0.5 - 92.0, size.y * 0.31 - 46.0, 184.0, 92.0) if _since("crossed") < OVER else Rect2()
	var moves := showing or _since("point") < 30 or _since("key") < WAITS + LANDS + 30 or _since("locked") < NO + 2 or _since("crossed") < OVER + 2
	var now := "%s %s %s" % [s, _right, size]
	if moves or now != _shown:
		_shown = "" if moves else now
		queue_redraw()

## Where the keys begin, from the left; the whole glass's width when there are none.
func left() -> float:
	var x := INF
	for r: Rect2 in [box, held_box]:
		if r.size.x > 0.0:
			x = minf(x, r.position.x)
	return x

## The height of the middle of their row.
func row() -> float:
	return _right.y

func _gauge_wide(s: Dictionary) -> float:
	var pips: float = int(s["need"]) * 18.0 + 4.0 if int(s["need"]) <= MOST_PIPS else 0.0
	return 46.0 + pips + _font.get_string_size("%d/%d" % [s["have"], s["need"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 14.0

func _since(kind: String) -> int:
	for i in range(_rules.news.size() - 1, maxi(-1, _rules.news.size() - 64), -1):
		if String(_rules.news[i]["kind"]) == kind:
			return _rules.tick - int(_rules.news[i]["tick"])
	return 100000

func _plate(r: Rect2, gold: bool) -> void:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.36, 0.23, 0.03, 0.86) if gold else Color(0.09, 0.15, 0.11, 0.78)
	plate.set_corner_radius_all(21)
	plate.set_border_width_all(2)
	plate.border_color = Color("ffd23f") if gold else Color(1, 1, 1, 0.28)
	draw_style_box(plate, r)

func _ring(colour: Color) -> StyleBoxFlat:
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(0, 0, 0, 0)
	ring.set_corner_radius_all(21)
	ring.set_border_width_all(3)
	ring.border_color = colour
	return ring

func _draw() -> void:
	if _rules == null or not _rules.keyed():
		return
	if _rules.shut_in():
		if held_box.size.x > 0.0:
			var landed := _since("pen_key") - Pen.KEY_WAITS - Pen.KEY_FLIES
			draw_set_transform(held_box.get_center(), 0.0, Vector2.ONE * (1.0 + 0.45 * sin(PI * clampf(landed / 26.0, 0.0, 1.0))))
			_plate(Rect2(-held_box.size * 0.5, held_box.size), false)
			draw_texture_rect(_own, Rect2(-18, -18, 36, 36), false)
			draw_set_transform(Vector2.ZERO)
		return
	var s := state()
	var no := _since("locked")
	if no < NO:                                    # a gate was tried without a key: what it wants shakes its head
		draw_set_transform(Vector2(9.0 * sin(no * 0.9) * (1.0 - no / float(NO)), 0.0))
	if box.size.x > 0.0:
		var full: bool = s["full"]
		_plate(box, full)
		if no < NO:
			draw_style_box(_ring(Color(1.0, 0.45, 0.35, 1.0 - no / float(NO))), box)
		draw_texture_rect(_icon, Rect2(box.position.x + 9, box.position.y + 6, 30, 30), false, Color.WHITE if int(s["have"]) > 0 else Color(1, 1, 1, 0.72))
		var x := box.position.x + 46.0
		if int(s["need"]) <= MOST_PIPS:
			var fresh := _since("point")
			for i in int(s["need"]):
				var on: bool = i < int(s["have"])
				var newest: bool = on and i == int(s["have"]) - 1 and fresh < 30
				var r := 6.5 * (1.0 + 0.9 * sin(PI * fresh / 30.0) if newest else 1.0)
				draw_circle(Vector2(x + 7.0, _right.y), r + 1.5, Color(0, 0, 0, 0.5))
				draw_circle(Vector2(x + 7.0, _right.y), r, Color("ffd23f") if on else Color(1, 1, 1, 0.22))
				x += 18.0
			x += 4.0
		draw_string(_font, Vector2(x, _right.y + 8.0), "%d/%d" % [s["have"], s["need"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffe680") if full else Color(0.93, 0.96, 0.90))
	draw_set_transform(Vector2.ZERO)
	var since := _since("crossed")
	if since < OVER:                               # a gate was passed for the first time: its fence can be jumped now. A fence, and a jump over it
		var seen := minf(1.0, since / 10.0) * (1.0 - smoothstep(OVER - 40.0, OVER, since))
		var up := 1.0 + 0.35 * sin(PI * clampf(since / 22.0, 0.0, 1.0))
		draw_set_transform(over_box.get_center(), 0.0, Vector2.ONE * up)
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color(0.09, 0.15, 0.11, 0.78 * seen)
		plate.set_corner_radius_all(26)
		plate.set_border_width_all(2)
		plate.border_color = Color(0.72, 0.95, 0.54, 0.9 * seen)
		draw_style_box(plate, Rect2(-92, -46, 184, 92))
		var wood := Color(0.80, 0.58, 0.36, seen)
		for x: float in [-34.0, 0.0, 34.0]:
			draw_rect(Rect2(x - 4, 6, 8, 30), wood)
		draw_rect(Rect2(-44, 12, 88, 7), wood)
		draw_rect(Rect2(-44, 25, 88, 7), wood)
		var hop := fmod(since / 46.0, 1.0)                # the jump goes over it, again and again
		var at := Vector2(lerpf(-62.0, 62.0, hop), -4.0 - 34.0 * sin(PI * hop))
		draw_texture_rect(_jump, Rect2(at - Vector2(17, 17), Vector2(34, 34)), false, Color(1, 1, 1, seen))
		draw_set_transform(Vector2.ZERO)
	if held_box.size.x > 0.0 and int(s["held"]) > 0:
		var landed: int = int(s["age"]) - LANDS if showing else _since("key") - WAITS - LANDS
		var up := 1.0 + 0.35 * sin(PI * clampf(landed / 24.0, 0.0, 1.0)) if landed >= 0 else 1.0
		draw_set_transform(held_box.get_center(), 0.0, Vector2.ONE * up)
		_plate(Rect2(-held_box.size * 0.5, held_box.size), true)
		draw_texture_rect(_icon, Rect2(-held_box.size.x * 0.5 + 9, -16, 32, 32), false)
		draw_string(_font, Vector2(-held_box.size.x * 0.5 + 48, 9), "x%d" % int(s["held"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("ffe680"))
		draw_set_transform(Vector2.ZERO)
	var age := int(s["age"])
	if age >= 0 and age < LANDS:                   # the key that was just made: it rises in the middle, turns once, and flies to the pocket
		var middle := Vector2(size.x * 0.5, size.y * 0.33)
		var to := held_box.get_center() if held_box.size.x > 0.0 else _right
		var way := smoothstep(STANDS, LANDS, age)
		var up := minf(1.0, age / float(RISES))
		var big := (1.0 + 0.5 * sin(PI * up) * (1.0 - up) if up >= 0.35 else up / 0.35 * 1.3) * lerpf(1.0, 0.2, way)
		var at := middle.lerp(to, way * way)
		if way == 0.0:
			for i in 12:
				var a := TAU * i / 12.0 - age * 0.014
				var far := 132.0 * minf(1.0, age / 12.0)
				draw_colored_polygon(PackedVector2Array([at, at + Vector2.from_angle(a - 0.09) * far, at + Vector2.from_angle(a + 0.09) * far]), Color(1.0, 0.86, 0.32, 0.45 * (1.0 - smoothstep(STANDS - 24, STANDS, age))))
		draw_set_transform(at, 0.25 * sin(age * 0.09) * (1.0 - way), Vector2.ONE * big)
		draw_circle(Vector2.ZERO, 74.0, Color("fff3d8"))
		draw_circle(Vector2.ZERO, 66.0, Color("3d6b4a"))
		draw_texture_rect(_icon, Rect2(-54, -54, 108, 108), false)
		draw_set_transform(Vector2.ZERO)
