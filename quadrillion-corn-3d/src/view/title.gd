extends Control
## The first thing after the game is opened or the page is loaded again (#252, with the owner's word of 2026-12-29 on it): the farm from above, the name, and a
## menu. With no save that can be gone on with: New Game, Settings, Exit. With one: Continue before them. New Game and Continue both open the three saves.
## An empty one begins a farm; one that is taken is begun anew only after a yes that names it; Continue takes only what can be read. Nothing of the game
## goes on behind any of it, and nothing is written by looking: main.gd writes when a save was chosen and the game has begun.

signal slot_wanted(n: int, fresh: bool)    # into the game: the save, and whether it begins anew
signal settings_wanted
signal exit_wanted
signal changed                             # another page of it is up: a test asks where the buttons are

const Look := preload("res://src/theme/look.gd")
const Words := preload("res://src/words.gd")
const Hud := preload("res://src/view/hud.gd")
const MENU: Array[String] = ["continue", "new_game", "settings", "exit"]
const TOOLS: Array[String] = ["rake", "vacuum", "gun", "rocket"]
static var GOLD: Color:
	get: return Look.c(&"title.gold")
static var INK: Color:
	get: return Look.c(&"title.ink")
static var PALE: Color:
	get: return Look.c(&"title.pale")
static var WARM: Color:
	get: return Look.c(&"title.warm")

var state := "menu"                        # "menu"; "new" and "continue": the three saves; "confirm": a yes is asked for `asked`; "stopped": the page may be closed
var slots: Array = []                      # what Save.peek says of each of the three, in their order
var holds := 0                              # this save was chosen and is opened in a moment: main.gd waits for the theme it is to be seen in
var asked := 0                             # the save that would be begun anew
var by_touch := false                      # the last button was pressed by a finger: main.gd shows the thumbs' buttons then
var by_key := false                        # or the last choice was made by a key: no pointer is taken then
var buttons: Dictionary = {}               # a word of MENU -> its Button
var cards: Array[Button] = []
var back: Button = null
var yes: Button = null
var no: Button = null
var home: Button = null                    # from "stopped" to the menu again
var zone_minutes := 0                      # the device's own time is this far from the saves'
var _font: Font = Look.font()
var _since := 0.0

func build() -> void:
	zone_minutes = int(Time.get_time_zone_from_system()["bias"])
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP          # no click falls through to the world behind
	for word: String in MENU:
		buttons[word] = _wide(word, _menu.bind(word))
	for i in 3:
		var card := _button(pick.bind(i + 1))
		card.draw.connect(_draw_card.bind(i))
		cards.append(card)
	yes = _wide("replace_yes", func() -> void: slot_wanted.emit(asked, true))
	no = _wide("cancel", _to.bind("new"))
	home = _wide("to_title", _to.bind("menu"))
	back = _button(_to.bind("menu"))
	back.draw.connect(_draw_back)
	resized.connect(place)
	place()

func _button(pressed: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenTouch or (e is InputEventMouseButton and e.device == InputEvent.DEVICE_ID_EMULATION):
			by_touch = true
			by_key = false
		elif e is InputEventMouseButton:
			by_touch = false
			by_key = false)
	b.pressed.connect(pressed)
	add_child(b)
	return b

func _wide(word: String, pressed: Callable) -> Button:
	var b := _button(pressed)
	b.draw.connect(_draw_wide.bind(b, word))
	return b

## The menu's words, in their order: Continue only where a save can be gone on with.
func menu() -> Array[String]:
	return MENU if recent() != 0 else MENU.slice(1)

func good(n: int) -> bool:
	return n >= 1 and n <= slots.size() and slots[n - 1]["is"] == "good"

func empty(n: int) -> bool:
	return n >= 1 and n <= slots.size() and slots[n - 1]["is"] == "empty"

## The save that was played last, of those that can be gone on with; 0 where there is none.
func recent() -> int:
	var best := 0
	for n in range(1, slots.size() + 1):
		if good(n) and (best == 0 or int(slots[n - 1]["at"]) > int(slots[best - 1]["at"])):
			best = n
	return best

func first_empty() -> int:
	for n in range(1, slots.size() + 1):
		if empty(n):
			return n
	return 0

## What Enter takes on the page of saves: the last played to go on with, the first empty one to begin in. An occupied save is never begun anew by Enter alone.
func usual() -> int:
	return recent() if state == "continue" else first_empty() if state == "new" else 0

func begin(of_slots: Array) -> void:
	slots = of_slots
	by_touch = false
	by_key = false
	_since = 0.0
	visible = true
	_to("menu")

func _to(to: String) -> void:
	state = to
	holds = 0
	if to != "confirm":
		asked = 0
	place()
	changed.emit()

func _menu(word: String) -> void:
	match word:
		"continue":
			_to("continue")
		"new_game":
			_to("new")
		"settings":
			settings_wanted.emit()
		"exit":
			exit_wanted.emit()

## A save is pressed. To go on: only one that can be read. To begin: an empty one at once, one that is taken after a yes.
func pick(n: int) -> void:
	if holds != 0:
		return
	if state == "continue" and good(n):
		slot_wanted.emit(n, false)
	elif state == "new" and empty(n):
		slot_wanted.emit(n, true)
	elif state == "new" and n >= 1 and n <= slots.size():
		asked = n
		_to("confirm")

## The page may be closed now (a browser's tab can not be closed by the game): what was played is saved.
func stop() -> void:
	_to("stopped")

## Android's Back and Escape: one page back. False on the menu itself.
func step_back() -> bool:
	if state == "menu":
		return false
	_to("new" if state == "confirm" else "menu")
	return true

## Enter, Escape and the numbers of the saves. Escape is one page back, and on the menu itself the settings, as it is the pause page in the game: who has only keys gets there too.
func key(event: InputEvent) -> bool:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return false
	if event.is_action_pressed("ui_accept"):
		by_touch = false
		by_key = true
		match state:
			"menu":
				_menu(menu()[0])
			"new", "continue":
				if usual() != 0:
					pick(usual())
			"confirm":
				slot_wanted.emit(asked, true)
			"stopped":
				_to("menu")
		return true
	if event.is_action_pressed("ui_cancel"):
		if state == "menu":
			by_touch = false               # the settings are a keyboard's, whatever opened them last
			by_key = true
			_menu("settings")
			return true
		return step_back()
	if state in ["new", "continue"] and k.keycode >= KEY_1 and k.keycode <= KEY_3:
		by_touch = false
		by_key = true
		pick(k.keycode - KEY_1 + 1)
		return true
	return false

## Where everything is, on a glass of any shape, in parts of the glass: tests and the handset's harness press there (where()).
func place() -> void:
	var up := size.y > size.x
	var high := clampf(size.y * 0.105, 64.0, 96.0)
	var wide := minf(size.x - 80.0, 440.0)
	var shown := menu()
	for word: String in MENU:
		var b: Button = buttons[word]
		var i := shown.find(word)
		b.visible = state == "menu" and i >= 0
		b.size = Vector2(wide, high)
		b.position = Vector2((size.x - wide) * 0.5, size.y * (0.50 + 0.125 * i) - high * 0.5)
	var picking := state in ["new", "continue", "confirm"]
	for i in cards.size():
		var c := cards[i]
		c.visible = picking
		if up:
			c.size = Vector2(minf(size.x - 80.0, 560.0), size.y * 0.16)
			c.position = Vector2((size.x - c.size.x) * 0.5, size.y * (0.36 + 0.19 * i) - c.size.y * 0.5)
		else:
			c.size = Vector2(minf(size.x * 0.27, 380.0), size.y * 0.44)
			c.position = Vector2(size.x * (0.20 + 0.30 * i) - c.size.x * 0.5, size.y * 0.56 - c.size.y * 0.5)
		var can := state == "new" or (state == "continue" and good(i + 1))
		c.disabled = not can
		c.modulate.a = 1.0 if can or (state == "confirm" and asked == i + 1) else 0.40
		c.queue_redraw()
	var half := minf(size.x * 0.30, 300.0)
	for pair: Array in [[yes, 0.33], [no, 0.67]]:
		var b: Button = pair[0]
		b.visible = state == "confirm"
		b.size = Vector2(half, high)
		b.position = Vector2(size.x * float(pair[1]) - half * 0.5, size.y * 0.90 - high * 0.5)
	home.visible = state == "stopped"
	home.size = Vector2(wide, high)
	home.position = Vector2((size.x - wide) * 0.5, size.y * 0.625 - high * 0.5)
	back.visible = state in ["new", "continue"]
	back.size = Vector2(76, 76)
	back.position = Vector2(28.0, size.y - 76.0 - 28.0)
	queue_redraw()

## The middle of each thing that can be pressed now, in parts of the glass.
func where() -> Dictionary:
	var out := {"state": state, "slots": slots.map(func(s: Dictionary) -> String: return s["is"]), "recent": recent(), "asked": asked}
	for b: Button in get_children():
		if b.visible and not b.disabled:
			var name_of := ""
			for word: String in buttons:
				if buttons[word] == b:
					name_of = word
			if cards.has(b):
				name_of = "slot%d" % (cards.find(b) + 1)
			for pair: Array in [[yes, "yes"], [no, "no"], [home, "home"], [back, "back"]]:
				if pair[0] == b:
					name_of = pair[1]
			var mid := b.get_global_rect().get_center() / size
			out[name_of] = [snappedf(mid.x, 0.001), snappedf(mid.y, 0.001)]
	return out

func _process(delta: float) -> void:
	if not visible:
		return
	_since += delta
	if state == "menu":
		(buttons[menu()[0]] as Button).queue_redraw()      # it breathes
	if holds != 0:
		cards[holds - 1].queue_redraw()

func _draw_wide(b: Button, word: String) -> void:
	var first: bool = (state == "menu" and word == menu()[0]) or b == home
	var down := b.button_pressed
	var fill := Look.c(&"title.glass", 0.72 if not down else 0.9)
	var line := Look.c(&"title.line", 0.55)
	var ink := PALE
	if first:
		fill = Look.c(&"title.first") if not down else Look.c(&"title.first_down")
		line = Look.c(&"title.rim")
		ink = INK
	elif b == yes:
		fill = WARM if not down else WARM.darkened(0.2)
		line = Look.c(&"title.yes_rim")
		ink = Look.c(&"title.yes_ink")
	var box := Look.plate(&"title_first" if first else &"title_button", fill, int(b.size.y * 0.32), 4, line, 8, 5)
	var breathe := 1.0 + (0.022 * sin(_since * 3.2) if first and state == "menu" else 0.0)
	b.draw_set_transform(b.size * 0.5, 0.0, Vector2.ONE * (0.97 if down else breathe))
	b.draw_style_box(box, Rect2(-b.size * 0.5, b.size))
	var say := Words.say(word)
	var px := int(b.size.y * (0.50 if first else 0.44))
	var w := _font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	b.draw_string(_font, Vector2(-w * 0.5, px * 0.36), say, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
	b.draw_set_transform(Vector2.ZERO)

func _draw_back() -> void:
	back.draw_style_box(Look.plate(&"title_back", Look.c(&"title.glass", 0.72 if not back.button_pressed else 0.9), 38), Rect2(Vector2.ZERO, back.size))
	var mid := back.size * 0.5
	back.draw_polyline(PackedVector2Array([mid + Vector2(8, -16), mid + Vector2(-10, 0), mid + Vector2(8, 16)]), PALE, 7.0, true)

## A save: its number, and what is in it: the money, the plants cut, how long it was played, when it was written, the tools.
func _draw_card(i: int) -> void:
	var c := cards[i]
	var s: Dictionary = slots[i] if i < slots.size() else {"is": "empty"}
	var is_empty: bool = s["is"] == "empty"
	var fill := Look.c(&"title.glass", 0.70) if is_empty else Look.c(&"title.card", 0.95)
	var line := Look.c(&"title.line", 0.55) if is_empty else Look.c(&"title.rim")
	var wide := 5
	if state == "confirm" and asked == i + 1:
		line = WARM
		wide = 9
	elif state != "confirm" and i + 1 == recent():
		line = GOLD                                  # the one that was played last
		wide = 9
	if c.button_pressed:
		fill = fill.darkened(0.12)
	c.draw_style_box(Look.plate(&"title_card", fill, 26, wide, line, 8, 5), Rect2(Vector2.ZERO, c.size))
	var ink := PALE if is_empty else INK
	var flat := c.size.x > c.size.y * 1.6
	var badge := Vector2(46, 46)
	c.draw_circle(badge, 28, ink)
	if holds == i + 1:
		c.draw_arc(badge, 34, _since * 5.0, _since * 5.0 + TAU * 0.3, 24, WARM, 7.0, true)
	var n := str(i + 1)
	c.draw_string(_font, badge + Vector2(-_font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x * 0.5, 13), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Look.c(&"title.badge_ink") if is_empty or absf(PALE.get_luminance() - ink.get_luminance()) < 0.3 else PALE)      # (a theme of light plates has dark words: then the number is the other one, #292's review)
	if s["is"] != "good":
		var say := Words.say(String(s["is"]))
		var px := 30
		var mid := c.size * 0.5
		if is_empty and state == "new":
			c.draw_line(mid + Vector2(-22, -18), mid + Vector2(22, -18), ink, 8.0, true)
			c.draw_line(mid + Vector2(0, -40), mid + Vector2(0, 4), ink, 8.0, true)
			mid.y += 44.0
		elif not is_empty:
			c.draw_texture_rect(Look.icon("lock"), Rect2(mid + Vector2(-26, -62), Vector2(52, 52)), false, ink)
			mid.y += 26.0
		c.draw_string(_font, mid + Vector2(-_font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 10), say, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(ink, 0.85))
		return
	var r: Dictionary = s["rules"]
	var cash := Hud.money(int(r.get("cents", 0)))
	var cut := Hud.number(int(r.get("harvested", 0)))
	var secs := int(r.get("tick", 0)) / 60
	var played := "%d:%02d:%02d" % [secs / 3600, secs / 60 % 60, secs % 60]
	var when := _when(int(s["at"]))
	var big := 50 if not flat else 44
	var small := 28
	var muted := Color(INK, 0.7)
	# the tools that are owned, in the upper right corner
	var owned: Dictionary = r["tools"] if r.get("tools") is Dictionary else {}
	var x := c.size.x - 24.0
	for id: String in TOOLS:
		if owned.get(id) is bool and owned[id]:
			x -= 40.0
			c.draw_texture_rect(Look.icon(id), Rect2(x, 22, 36, 36), false)
	if flat:
		var left := 96.0
		var right := c.size.x * 0.56
		c.draw_string(_font, Vector2(left, c.size.y * 0.56), cash, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Look.c(&"title.money"))
		c.draw_string(_font, Vector2(left, c.size.y * 0.84), when, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, muted)
		_row(c, Vector2(right, c.size.y * 0.56), "corn", cut, small)
		_row(c, Vector2(right, c.size.y * 0.84), "", played, small)
	else:
		var mid_x := c.size.x * 0.5
		c.draw_string(_font, Vector2(mid_x - _font.get_string_size(cash, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x * 0.5, c.size.y * 0.46), cash, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Look.c(&"title.money"))
		_row(c, Vector2(mid_x - (_font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 38.0) * 0.5, c.size.y * 0.63), "corn", cut, small)
		_row(c, Vector2(mid_x - (_font.get_string_size(played, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 38.0) * 0.5, c.size.y * 0.78), "", played, small)
		c.draw_string(_font, Vector2(mid_x - _font.get_string_size(when, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x * 0.5, c.size.y * 0.92), when, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, muted)

## A small picture and a number beside it; with no picture's name, a clock.
func _row(c: Button, at: Vector2, icon: String, say: String, px: int) -> void:
	if icon != "":
		c.draw_texture_rect(Look.icon(icon), Rect2(at + Vector2(0, -px * 0.86), Vector2(px, px)), false)
	else:
		var mid := at + Vector2(px * 0.5, -px * 0.36)
		c.draw_arc(mid, px * 0.40, 0.0, TAU, 24, INK, 3.0, true)
		c.draw_line(mid, mid + Vector2(0, -px * 0.26), INK, 3.0, true)
		c.draw_line(mid, mid + Vector2(px * 0.18, 0), INK, 3.0, true)
	c.draw_string(_font, at + Vector2(px + 10.0, 0), say, HORIZONTAL_ALIGNMENT_LEFT, -1, px, INK)

## When a save was written, by the device's own clock. A save of a build before 0.1.9 does not say.
func _when(at: int) -> String:
	if at <= 0:
		return ""
	var d := Time.get_datetime_dict_from_unix_time(at + zone_minutes * 60)
	return "%04d-%02d-%02d %02d:%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"]]

## The name, and on the other pages what is asked.
func _draw() -> void:
	var picking := state != "menu"
	draw_rect(Rect2(Vector2.ZERO, size), Look.c(&"title.shade", 0.46 if picking else 0.16))
	if not picking:
		draw_rect(Rect2(0, size.y * 0.5, size.x, size.y * 0.5), Look.c(&"title.shade", 0.14))
	var big: float = minf(clampf(size.x / 6.4, 64.0, 132.0), size.y / 6.6) * (0.50 if picking else 1.0)
	var mid := Vector2(size.x * 0.5, size.y * (0.09 if picking else 0.24))
	var lines := ["Quadrillion", "Corn"]
	for i in lines.size():
		var px := int(big * (1.0 if i == 0 else 1.25))
		var w := _font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at := mid + Vector2(-w * 0.5, (i - 0.2) * big * 1.08)
		draw_string_outline(_font, at + Vector2(0, 6), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, int(big * 0.22), Look.c(&"title.shadow", 0.55))
		draw_string_outline(_font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, int(big * 0.2), Look.c(&"title.name_rim"))
		draw_string(_font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, GOLD if i == 1 else PALE)
	var cob: Texture2D = Look.icon("corn")
	var side := big * 1.25
	var corn_w := _font.get_string_size("Corn", HORIZONTAL_ALIGNMENT_LEFT, -1, int(big * 1.25)).x
	draw_texture_rect(cob, Rect2(mid + Vector2(corn_w * 0.5 + 10.0, big * 0.02), Vector2(side, side)), false)
	if not picking:
		return
	var say := Words.say("stopped")
	var ink := PALE
	match state:
		"new":
			say = Words.say("new_game")
		"continue":
			say = Words.say("continue")
		"confirm":
			say = Words.say("replace") % asked
			ink = Look.c(&"title.stopped")
	var px := 44
	while px > 22 and _font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > size.x - 60.0:
		px -= 2
	var at := Vector2((size.x - _font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) * 0.5, size.y * (0.27 if state != "stopped" else 0.46))
	draw_string_outline(_font, at, say, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 10, Look.c(&"title.outline", 0.8))
	draw_string(_font, at, say, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
