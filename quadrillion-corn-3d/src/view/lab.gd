extends Control
## The nine themes (#290): how the farm can look and sound, chosen by its picture. To choose one only shows it, larger; the button with the brush puts it on.
## Open from the settings, on the title and in a paused game. Nothing of it is a rule's or a save's: it speaks to the wardrobe (src/theme/wardrobe.gd), and
## that says what became of it. A theme that is not made yet is a drawing with a dashed rim and a hammer, and has no button to put it on.

signal closed
signal placed                               # what can be pressed, and where, is another
signal listens(id: StringName)              # a few seconds of its music, "" for no more

const Look := preload("res://src/theme/look.gd")
const PALE_RIM := 0.28
const WIDE := 16.0 / 9.0
const BIG := 100.0                          # how high the buttons are: a finger's, on the smallest glass there is (720 units high)
const SHUT := 96.0                          # and of the way back: 48 of a phone's own
const GAP := 14.0

var wardrobe: Node = null
var chosen: StringName = &""
var hears: StringName = &""                 # whose music is tried out,
var unheard: StringName = &""               # whose music did not come
var hears_now := false                      # and whether it has come
var hears_left := func() -> float: return 1.0     # how much of it is still to come: main.gd says
var silent := false                         # the player has the music off: nothing is tried out
var own := func() -> StringName: return wardrobe.worn()      # the player's setting: main.gd says. Another than what is worn, where theirs did not come
var room := Callable()                      # the part of the glass no notch covers (touch.gd)
var cards: Dictionary = {}                  # id -> its Button
var on: Button = null                       # puts it on; what it shows is how far that is
var off: Button = null                      # calls it off
var hear: Button = null
var back: Button = null
var _big := Rect2()                         # the large picture
var _name := Rect2()
var _pictures: Dictionary = {}              # id -> Texture2D, while the page is open
var _since := 0.0
var _by_keys := false                       # the last hand on it was a keyboard's: the focus goes along with what is done

func build(of: Node) -> void:
	wardrobe = of
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("dressed")
	wardrobe.changed.connect(func(_id: StringName) -> void: _place())
	resized.connect(_place)
	visible = false

## Its buttons are there while it is open: most who play never open it, and each is a thing the engine goes over in every frame.
func _make() -> void:
	for t: Dictionary in wardrobe.all:
		var id := StringName(t["id"])
		var c := _button(_draw_card.bind(id))
		c.pressed.connect(_pressed.bind(id))
		c.focus_entered.connect(choose.bind(id))      # who walks with the keys sees each one large as they come to it
		cards[id] = c
	on = _button(_draw_on)
	on.pressed.connect(_put_on)
	off = _button(_draw_off)
	off.pressed.connect(func() -> void: wardrobe.cancel())
	hear = _button(_draw_hear)
	hear.pressed.connect(_hear)
	back = _button(_draw_back)
	back.pressed.connect(func() -> void: closed.emit())

func _button(draws: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	for s: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.draw.connect(func() -> void: draws.call(b))
	add_child(b)
	return b

func open() -> void:
	if visible:
		return
	_make()
	for id: StringName in cards:
		_pictures[id] = _picture(id)
	chosen = wardrobe.wanted if cards.has(wardrobe.wanted) else wardrobe.worn()
	hears = &""
	unheard = &""
	_since = 0.0
	visible = true
	_place()

func shut() -> void:
	if not visible:
		return
	if hears != &"":
		stop_listening()
	visible = false
	for b: Button in cards.values() + [on, off, hear, back]:
		b.queue_free()
	cards = {}
	placed.emit()
	_pictures = {}                              # nine pictures: given back while nobody looks at them

static func picture_of(id: StringName) -> Texture2D:
	var path := "res://assets/themes/%s.webp" % id
	return load(path) if ResourceLoader.exists(path) else null

func _picture(id: StringName) -> Texture2D:
	return picture_of(id) if finished(id) else null

## A theme that a player can wear. In a build under test one that is not finished can be tried, too, and still is shown as what it is.
func finished(id: StringName) -> bool:
	return bool(wardrobe.entry(id).get("ready", false))

func choose(id: StringName) -> void:
	if chosen == id or not cards.has(id):
		return
	chosen = id
	unheard = &""
	if hears != &"" and hears != id:
		stop_listening()
	_place()

## A finger or a mouse shows it large. Enter on it goes on to the button that puts it on: two presses, and never one by mistake.
func _pressed(id: StringName) -> void:
	choose(id)
	if _by_keys and not on.disabled:
		on.grab_focus()

func _put_on() -> void:
	stop_listening()
	wardrobe.wear(chosen)
	if _by_keys and off.visible:
		cards[chosen].grab_focus()              # not the button that calls it off: who pressed Enter once more than they had to lost what they had just asked for

func _hear() -> void:
	if hears == chosen:
		stop_listening()
		return
	hears = chosen
	hears_now = false
	unheard = &""
	listens.emit(chosen)
	_place()

func stop_listening() -> void:
	if hears == &"":
		return
	hears = &""
	hears_now = false
	listens.emit(&"")
	_place()

## Its music did not come: the button says so until it is pressed again or another theme is looked at.
func not_heard(id: StringName) -> void:
	unheard = id
	_place()

func dress() -> void:
	if visible:
		_place()

const WALKS := ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev", "ui_accept"]
## Who has only keys: the first of them takes the focus to the one that is chosen, and from there the engine walks.
func walk(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventJoypadButton:
		_by_keys = true
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		_by_keys = false
	var has := get_viewport().gui_get_focus_owner()
	if (has != null and is_ancestor_of(has) and has.is_visible_in_tree()) or not WALKS.any(func(a: String) -> bool: return event.is_action_pressed(a)):
		return false
	cards[chosen].grab_focus()
	return true

## Worn, and theirs: there is nothing left to be done with it. With another one on its way, or theirs not come at the last start, it can still be taken.
func settled(id: StringName) -> bool:
	return id == wardrobe.worn() and not wardrobe.busy() and own.call() == id

func state(id: StringName) -> String:
	return String(wardrobe.states[id]["is"])

func busy(id: StringName) -> bool:
	return state(id) in ["fetching", "opening", "waiting", "making"]

## How far a theme on its way is: fetched, opened, and the world made in it.
func part(id: StringName) -> float:
	var p := float(wardrobe.states[id]["part"])
	return {"fetching": 0.5 * p, "opening": 0.5 + 0.1 * p, "waiting": 0.6, "making": 0.6 + 0.4 * p}.get(state(id), 0.0)

func _place() -> void:
	if not visible or size.x <= 0.0:
		return
	var r: Rect2 = room.call() if room.is_valid() else Rect2(Vector2.ZERO, size)
	r = r.grow(-26.0)
	var up := size.y > size.x
	var side := Rect2()                         # what is chosen
	var wall := Rect2()                         # and all nine
	if up:
		var high := (r.size.x - 2.0 * GAP) / 3.0 / WIDE + 34.0
		wall = Rect2(r.position.x, r.end.y - 3.0 * high - 2.0 * GAP, r.size.x, 3.0 * high + 2.0 * GAP)
		var tall := minf(r.size.x / WIDE, wall.position.y - r.position.y - SHUT - BIG - 3.0 * GAP)
		side = Rect2(r.position.x, r.position.y, r.size.x, SHUT + tall + BIG + 2.0 * GAP)
	else:
		var high := (r.size.y - 2.0 * GAP) / 3.0
		var wide := minf((high - 34.0) * WIDE, (r.size.x * 0.60 - 2.0 * GAP) / 3.0)
		high = wide / WIDE + 34.0
		var all := Vector2(3.0 * wide + 2.0 * GAP, 3.0 * high + 2.0 * GAP)
		wall = Rect2(r.position + Vector2(0.0, (r.size.y - all.y) * 0.5), all)
		side = Rect2(wall.end.x + 30.0, r.position.y, r.end.x - wall.end.x - 30.0, r.size.y)
	var one := Vector2((wall.size.x - 2.0 * GAP) / 3.0, (wall.size.y - 2.0 * GAP) / 3.0)
	var i := 0
	for id: StringName in cards:
		var c: Button = cards[id]
		c.position = wall.position + Vector2((one.x + GAP) * (i % 3), (one.y + GAP) * (i / 3))
		c.size = one
		c.queue_redraw()
		i += 1
	back.size = Vector2(SHUT, SHUT)
	back.position = Vector2(side.end.x - SHUT, side.position.y)
	_name = Rect2(side.position, Vector2(side.size.x - SHUT - GAP, SHUT))
	var wide := minf(side.size.x, (side.size.y - SHUT - BIG - 2.0 * GAP) * WIDE)
	_big = Rect2(side.position + Vector2((side.size.x - wide) * 0.5, SHUT + GAP), Vector2(wide, wide / WIDE))
	if not up:                                  # its name, the picture and what can be done with it: one thing, in the middle of the side
		_big.position.y = maxf(_big.position.y, side.get_center().y - (_big.size.y + BIG + GAP - 64.0) * 0.5)
		_name = Rect2(_big.position - Vector2(0, 70.0), Vector2(_big.size.x - (SHUT + GAP if _big.position.y < back.position.y + SHUT + 70.0 else 0.0), 64.0))
	var y := _big.end.y + GAP
	hear.size = Vector2(BIG, BIG)
	hear.position = Vector2(_big.position.x, y)
	on.size = Vector2(_big.size.x - BIG - GAP, BIG)
	on.position = Vector2(_big.position.x + BIG + GAP, y)
	off.visible = busy(chosen)
	off.size = Vector2(BIG, BIG)
	off.position = on.position + Vector2(on.size.x - BIG, 0.0)
	if off.visible:
		on.size.x -= BIG + GAP
	on.disabled = settled(chosen) or busy(chosen) or not wardrobe.ready_to(chosen)
	on.focus_mode = Control.FOCUS_NONE if on.disabled else Control.FOCUS_ALL
	hear.visible = wardrobe.ready_to(chosen) and (finished(chosen) or wardrobe.entry(chosen).has("hear"))      # (what a draft has to hear is not beside a player's page)
	hear.disabled = silent
	for b: Button in [on, off, hear, back]:
		b.queue_redraw()
	queue_redraw()
	placed.emit()

func _process(delta: float) -> void:
	if not visible:
		return
	_since += delta
	if busy(chosen):
		on.queue_redraw()
		cards[chosen].queue_redraw()
	if hears != &"":
		hear.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Look.c(&"glass.pause", 0.72))
	if chosen == &"":
		return
	var font := Look.font()
	var say := String(wardrobe.entry(chosen)["name"])
	var px := 40
	while px > 20 and font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > _name.size.x:
		px -= 2
	draw_string(font, _name.position + Vector2(0, _name.size.y * 0.66), say, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Look.c(&"text.main"))
	_show(self, _big, chosen, 5.0)

## The picture of a theme: the game itself in it, or for one that is not made yet a drawing of what it will be.
func _show(of: CanvasItem, at: Rect2, id: StringName, rim: float) -> void:
	var p: Texture2D = _pictures.get(id)
	if p != null:
		of.draw_texture_rect(p, at, false)
		of.draw_rect(at, Look.c(&"title.rim"), false, rim)
		return
	var colours: Array = wardrobe.entry(id).get("sketch", []).map(func(c: String) -> Color: return Color(c))
	if colours.size() == 7:
		sketch(of, at, colours)
	var dash := Look.c(&"text.main", 0.6)
	for line: Array in [[at.position, Vector2(at.end.x, at.position.y)], [Vector2(at.end.x, at.position.y), at.end], [at.end, Vector2(at.position.x, at.end.y)], [Vector2(at.position.x, at.end.y), at.position]]:
		of.draw_dashed_line(line[0], line[1], dash, rim * 0.7, 12.0)
	var side := minf(at.size.y * 0.34, 84.0)
	of.draw_texture_rect(Look.icon("hammer"), Rect2(at.end - Vector2(side, side) * 1.12, Vector2(side, side)), false)

## Draws a theme small, for the button on the settings that leads here: its picture, or the drawing that stands for it.
static func little(entry: Dictionary) -> Callable:
	var p := picture_of(StringName(entry["id"]))
	var colours: Array = entry.get("sketch", []).map(func(c: String) -> Color: return Color(c))
	return func(of: CanvasItem, at: Rect2) -> void:
		if p != null:
			of.draw_texture_rect(p, at, false)
		elif colours.size() == 7:
			sketch(of, at, colours)

## A farm in seven colours: the sky above and below, the hills, the ground, the corn, what shines, the house.
static func sketch(of: CanvasItem, at: Rect2, c: Array) -> void:
	var to := func(x: float, y: float) -> Vector2: return at.position + at.size * Vector2(x, y)
	of.draw_polygon(PackedVector2Array([to.call(0, 0), to.call(1, 0), to.call(1, 0.62), to.call(0, 0.62)]), PackedColorArray([c[0], c[0], c[1], c[1]]))
	of.draw_circle(to.call(0.78, 0.22), at.size.y * 0.09, c[5])
	var hills: PackedVector2Array = [to.call(0, 0.62)]
	for i in 25:
		var x := i / 24.0
		hills.append(to.call(x, 0.50 - 0.08 * sin(x * 7.0 + 0.6) - 0.03 * sin(x * 17.0)))
	hills.append(to.call(1, 0.62))
	of.draw_colored_polygon(hills, c[2])
	of.draw_rect(Rect2(to.call(0, 0.62), at.size * Vector2(1, 0.38)), c[3])
	of.draw_colored_polygon(PackedVector2Array([to.call(0.10, 0.64), to.call(0.10, 0.44), to.call(0.21, 0.30), to.call(0.32, 0.44), to.call(0.32, 0.64)]), c[6])
	of.draw_rect(Rect2(to.call(0.18, 0.50), at.size * Vector2(0.06, 0.14)), c[5])
	for row in 3:
		var y := 0.72 + 0.12 * row
		var n := 13 - 2 * row
		for i in n:
			var x := (i + 0.5) / n
			var high := 0.13 + 0.05 * row
			of.draw_line(to.call(x, y), to.call(x, y - high), c[4], at.size.x * (0.006 + 0.002 * row))
			for turn: float in [-1.0, 1.0]:
				of.draw_line(to.call(x, y - high * 0.45), to.call(x + turn * 0.022, y - high * 0.8), c[4], at.size.x * (0.005 + 0.002 * row))
			if (i + row) % 2 == 0:
				of.draw_circle(to.call(x + 0.008, y - high * 0.55), at.size.x * (0.006 + 0.002 * row), c[5])

func _draw_card(b: Button, id: StringName) -> void:
	var worn: bool = id == wardrobe.worn()
	var rim := Look.c(&"gold.main") if worn else Look.c(&"text.main") if id == chosen else Look.c(&"text.main", 0.7 if b.is_hovered() else PALE_RIM)
	var fill := Look.c(&"title.glass", 0.92 if id == chosen else 0.70)
	b.draw_style_box(Look.plate(&"title_card", fill, 12, 6 if id == chosen else 3, rim, 0, 0), Rect2(Vector2.ZERO, b.size))
	var at := Rect2(Vector2(7, 7), Vector2(b.size.x - 14.0, b.size.y - 41.0))
	_show(b, at, id, 0.0 if _pictures.get(id) != null else 3.0)
	if not finished(id):
		b.draw_rect(at, Look.c(&"glass.pause", 0.30))
	var font := Look.font()
	var say := String(wardrobe.entry(id)["name"])
	var px := 22
	while px > 14 and font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > at.size.x:
		px -= 1
	b.draw_string(font, Vector2(7, b.size.y - 11.0), say, HORIZONTAL_ALIGNMENT_CENTER, at.size.x, px, Look.c(&"text.main", 1.0 if finished(id) else 0.6))
	var badge := Vector2(at.end.x - 24.0, at.position.y + 24.0)
	if busy(id):
		b.draw_circle(badge, 21.0, Look.c(&"title.glass", 0.9))
		b.draw_arc(badge, 14.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(0.04, part(id)), 32, Look.c(&"gold.main"), 6.0, true)
	elif worn:
		b.draw_circle(badge, 21.0, Look.c(&"gold.main"))
		_check(b, badge, 11.0, Look.c(&"title.ink"))
	elif state(id) == "failed":
		b.draw_circle(badge, 21.0, Look.c(&"title.glass", 0.9))
		b.draw_texture_rect(Look.icon("broken"), Rect2(badge - Vector2(17, 17), Vector2(34, 34)), false)

static func _check(of: CanvasItem, at: Vector2, half: float, ink: Color) -> void:
	of.draw_polyline(PackedVector2Array([at + Vector2(-half, 0), at + Vector2(-half * 0.25, half * 0.75), at + Vector2(half, -half * 0.75)]), ink, half * 0.42, true)

func _plate(b: Button, fill: Color, line: Color) -> void:
	b.draw_style_box(Look.plate(&"title_button", fill, 24, 6 if b.has_focus() else 4, Look.c(&"text.main") if b.has_focus() else line), Rect2(Vector2.ZERO, b.size))

func _pic(b: Button, icon: String, at: Vector2, side: float, ink := Color.WHITE) -> void:
	b.draw_texture_rect(Look.icon(icon), Rect2(at - Vector2(side, side) * 0.5, Vector2(side, side)), false, ink)

func _draw_on(b: Button) -> void:
	var mid := b.size * 0.5
	var glass := Look.c(&"title.glass", 0.72)
	var line := Look.c(&"title.line", 0.55)
	if busy(chosen):
		_plate(b, glass, line)
		var bar := Rect2(Vector2(24, mid.y - 11.0), Vector2(b.size.x - 48.0, 22.0))
		b.draw_style_box(Look.plate(&"bar", Look.c(&"text.main", 0.2), 11), bar)
		b.draw_style_box(Look.plate(&"bar_full", Look.c(&"gold.main"), 11), Rect2(bar.position, Vector2(maxf(22.0, bar.size.x * part(chosen)), bar.size.y)))
		var glint := fposmod(_since * 0.7, 1.0) * bar.size.x * part(chosen)      # it is alive, also while nothing comes
		b.draw_circle(bar.position + Vector2(maxf(11.0, glint), 11.0), 6.0, Color(1, 1, 1, 0.55))
		return
	if settled(chosen):
		_plate(b, glass, Look.c(&"gold.main"))
		_check(b, mid, 24.0, Look.c(&"gold.main"))
		return
	if not wardrobe.ready_to(chosen):
		_plate(b, glass, Look.c(&"title.line", 0.25))
		_pic(b, "hammer", mid, 58.0, Color(1, 1, 1, 0.6))
		return
	var failed := state(chosen) == "failed"
	_plate(b, Look.c(&"title.first") if not b.button_pressed else Look.c(&"title.first_down"), Look.c(&"title.rim"))
	if failed:                                  # it did not come: once more
		_pic(b, "broken", mid - Vector2(36, 0), 56.0)
		_pic(b, "retry", mid + Vector2(36, 0), 60.0)
		return
	var bytes := 0 if wardrobe.is_here(chosen) else int(wardrobe.entry(chosen)["pack"]["bytes"])
	if bytes == 0:
		_pic(b, "theme", mid, 72.0)
		return
	var font := Look.font()                     # what it takes from the line, for who counts it
	var say := "%.1f MB" % (bytes / 1000000.0)
	var wide := font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var x := mid.x - (72.0 + 12.0 + 28.0 + 6.0 + wide) * 0.5
	_pic(b, "theme", Vector2(x + 36.0, mid.y), 72.0)
	_pic(b, "down", Vector2(x + 98.0, mid.y), 28.0)
	b.draw_string(font, Vector2(x + 118.0, mid.y + 9.0), say, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Look.c(&"title.ink"))

func _draw_off(b: Button) -> void:
	_plate(b, Look.c(&"title.glass", 0.72), Look.c(&"title.line", 0.55))
	_pic(b, "close", b.size * 0.5, 56.0)

func _draw_hear(b: Button) -> void:
	var plays := hears == chosen
	_plate(b, Look.c(&"title.glass", 0.72), Look.c(&"gold.main") if plays else Look.c(&"title.line", 0.55))
	_pic(b, "no_music" if silent else "broken" if unheard == chosen else "listen", b.size * 0.5, 62.0, Color(1, 1, 1, 0.45 if silent else 1.0))
	if plays:
		var mid := b.size * 0.5
		var turn := _since * 3.0 if not hears_now else 0.0
		b.draw_arc(mid, 42.0, -PI * 0.5 + turn, -PI * 0.5 + turn + (TAU * 0.25 if not hears_now else TAU * float(hears_left.call())), 40, Look.c(&"gold.main"), 5.0, true)

func _draw_back(b: Button) -> void:
	_plate(b, Look.c(&"title.glass", 0.72), Look.c(&"title.line", 0.55))      # an arrow and no cross: it goes one page back, and a cross beside it calls a theme off
	var mid := b.size * 0.5
	b.draw_polyline(PackedVector2Array([mid + Vector2(11, -22), mid + Vector2(-13, 0), mid + Vector2(11, 22)]), Look.c(&"text.main"), 8.0, true)

## Where everything is, in parts of the glass, for a test's finger.
func where() -> Dictionary:
	if not visible:
		return {}
	var out := {"chosen": chosen, "worn": wardrobe.worn(), "hears": hears, "is": state(chosen)}
	for b: Array in [["on", on], ["off", off], ["hear", hear], ["back", back]] + cards.keys().map(func(id: StringName) -> Array: return [id, cards[id]]):
		if b[1].visible and not b[1].disabled:
			var mid: Vector2 = (b[1] as Button).get_global_rect().get_center() / size
			out[b[0]] = [snappedf(mid.x, 0.001), snappedf(mid.y, 0.001)]
	return out
