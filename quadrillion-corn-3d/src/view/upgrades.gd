extends Control
## What money makes better: a tree that grows out of the hand. A node is a picture, what it does now and would do next, and its price. What is not
## reached yet is not there at all. The world goes on behind it and the machine works; only the player's hands rest.
## What all tools share and what is one tool's own are pages of their own, with a tab each (#268): data/rules.json, `tabs`.
## A click, a short tap or Enter on a node buys its next step, at once and once (#278, the owner: no second button). A pointer over it, or the keys on it,
## show its card before that; a finger does not hover, so one that stays shows the card, and then buys nothing. A press that wanders off, that a second
## finger joins or that the system takes back buys nothing either. The price stands under each node: it is read before it is paid.

signal closed
signal wanted(id: String)
signal turned(event: String)              # another tab, or one that cannot be opened: for the ear
signal robot_told(which: String)          # "robot" or "porter": to stand still, or to go on (#275, #284)

const Look := preload("res://src/theme/look.gd")
const Card := preload("res://src/view/upgrade_card.gd")
const Sums := preload("res://src/view/sums.gd")

const NODE := 104.0                        # a node's circle at full size
const UNIT := Vector2(172, 190)            # between two places of the data's `at`
const GROW := 34                           # ticks a new branch takes
const HOLD := 24                           # ticks after which a finger that stays has come to look, not to buy
const SLOP := 24.0                         # how far a press may wander, in the canvas's units: about two millimetres on a phone
const AGAIN := 14                          # ticks after a purchase, and after a page has come, in which no press buys: a finger that bounces, or lands twice
const SHAKE := 20                          # ticks a node shakes its head
static var WARM: Color:
	get: return Look.c(&"gold.main")
static var DONE: Color:
	get: return Look.c(&"good.done")
static var COLD: Color:
	get: return Look.c(&"text.cold")

var _rules: RefCounted = null
var _nodes: Dictionary = {}                # id -> Button
var _born: Dictionary = {}                 # id -> the tick at which it was first seen here
var _money: Label = null
var sums: Control = null                   # sums.gd: what is given for good, in the lower left corner
var card: Control = null                   # upgrade_card.gd: of the node that is looked at
var _pinned := ""                          # the node whose card a finger has brought: it stays until the next press
var _pressed := ""                         # the node that is pressed now, and
var _void := true                          # whether that press can still buy
var _lifted := false                       # whether what is heard now lets something go: a button that is hidden, or that loses the focus, is let go by the engine as well
var _by_finger := false                    # what presses: a finger, or a mouse or a key; and
var _by_key := false                       # or a key;
var _by_first := false                     # the first finger, of which the engine makes a mouse; and
var _touch := -1                           # which finger
var _press_from := Vector2.ZERO            # where it came down, and
var _press_tick := 0                       # when
var _deaf := 0                             # until this tick no press buys
var _refused := {}                         # node -> the tick at which it was pressed and could not be bought
var _finger := false                       # what moved last was a finger: a finger does not hover
var _slide := Vector2.INF                  # where the card is on its way to its place: the tree moves while it grows
var _big := 1.0                            # the scale at which all that is shown fits
var _mid := Vector2.ZERO
var _upright := false
var _tab := ""                             # the page that is open
var _tabs: Dictionary = {}                 # id -> Button, in the order of the data
var _shaken := {}                          # page -> the tick at which it was pressed and could not be opened
var _side := 88.0                          # a tab's side, and
var _low := false                          # whether they have a row of their own, under the money: on a narrow glass
var _lock: Texture2D = Look.icon("lock")
var _font: Font = Look.font()
var robot_box := Rect2()                   # on the robot's page: how it is and what it carries, and
var robot_button: Button = null            # the button that lets it rest or go on
var porter_box := Rect2()                  # the same of the second robot (#284)
var porter_button: Button = null
const PORTER_DOES := {"idle": "home", "home": "home", "goes": "machine", "takes": "machine", "waits": "machine", "carries": "coin", "sells": "coin", "blocked": "walk", "rests": "pause"}
const ROBOT_DOES := {"idle": "home", "home": "home", "goes": "field", "cuts": "corn", "carries": "machine", "waits": "machine", "rests": "pause"}      # what it is about, as a picture
var _pictures := {}
var _breath: Control = null                # what glows behind a node that can be bought: it moves in every tick, so it is drawn by itself; and
var _front: Control = null                 # the nodes, over that
var _on: CanvasItem = self                 # what is being drawn on
var _looked: Array = []                    # all that was on the page when it was last drawn

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_money = Label.new()
	_money.add_theme_font_size_override("font_size", 44)
	_money.add_theme_constant_override("outline_size", 9)
	_money.position = Vector2(24, 14)
	_money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_money)
	add_to_group("dressed")
	dress()
	var back := Button.new()
	back.icon = Look.icon("close")
	back.expand_icon = true
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	back.size = Vector2(88, 88)
	back.position += Vector2(-102, 14)
	back.pressed.connect(func() -> void: closed.emit())
	add_child(back)
	robot_button = _stop_or_go("robot")
	porter_button = _stop_or_go("porter")
	for id: String in ROBOT_DOES.values() + PORTER_DOES.values() + ["play", "robot", "porter"]:
		_pictures[id] = Look.icon(id)
	_breath = Control.new()
	_breath.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_breath.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breath.draw.connect(_draw_breath)
	add_child(_breath)
	_front = Control.new()
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	add_child(_front)
	sums = Sums.new()
	sums.build()
	add_child(sums)
	card = Card.new()
	card.build()
	add_child(card)
	visible = false

## What keeps the colours it was given: they are the worn theme's (#289).
func dress() -> void:
	_money.add_theme_color_override("font_color", Look.c(&"gold.money"))
	_money.add_theme_color_override("font_outline_color", Look.c(&"edge.text", 0.9))

## Another game, or a save that was read: what is there now was there before.
func begin(rules: RefCounted) -> void:
	_rules = rules
	for n in _nodes.values():
		n.queue_free()
	for t in _tabs.values():
		t.queue_free()
	_nodes = {}
	_born = {}
	_tabs = {}
	_shaken = {}
	_refused = {}
	let_go()
	_tab = "hand" if rules.level("hand") == 0 else "common"      # the first thing there is to buy is the hand's
	_mid = Vector2.ZERO
	var there: Array = rules.tabs().map(func(t: Dictionary) -> String: return t["id"])
	for u: Dictionary in rules.data["upgrades"]:
		if u["tab"] in there and not _late(u["tab"]):      # the upgrades of a page of a tool beyond the five have no node until that page is the one shown, and none after it (#297, #298)
			_node(String(u["id"]))
		if rules.shown(u["id"]):
			_born[u["id"]] = -1000
	_set_tabs()
	move_child(card, -1)                       # over the nodes

## Whether a page is that of a tool beyond the first five: its buttons are there only while it is the page shown.
func _late(tab: String) -> bool:
	for t: Dictionary in _rules.data["tabs"]:
		if t["id"] == tab:
			return t.has("tool") and not _rules.tool(t["tool"]).has("key")
	return false

## The button of an upgrade, made when it is first asked for.
func _node(id: String) -> Button:
	if _nodes.has(id):
		return _nodes[id]
	var u: Dictionary = _rules.upgrade(id)
	var b := Button.new()
	b.flat = true
	b.icon = Look.icon(u["icon"])
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())      # the ring is drawn round the circle (_draw_node)
	b.add_theme_color_override("icon_disabled_color", Color.WHITE)    # bought out is finished, not switched off
	b.button_down.connect(_press.bind(id))      # what is under the finger when it lands is meant: the tree moves while it grows
	b.button_up.connect(_release.bind(id))
	b.set_meta("id", id)
	add_child(b)
	if card != null and card.get_parent() == self:
		move_child(card, -1)
	_nodes[id] = b
	b.visible = false
	return b

## A tab for each page there is now. A page may come later than the others (rules.gd, tabs()).
func _set_tabs() -> void:
	for t: Dictionary in _rules.tabs():
		if _tabs.has(t["id"]):
			continue
		var b := Button.new()
		b.flat = true
		b.icon = Look.icon(t["icon"])
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		b.pressed.connect(turn_to.bind(String(t["id"])))
		add_child(b)
		_tabs[t["id"]] = b
	move_child(card, -1)

## Another page. Nothing is spent by it, and for a moment nothing on it can be bought: what was pressed was the page before.
func turn_to(tab: String) -> void:
	if not _rules.tab_open(tab):
		_shaken[tab] = _rules.tick             # a tool that is not the player's: its tab shakes its head
		turned.emit("tab_locked")
		return
	if tab == _tab:
		return
	let_go()
	_tab = tab
	_mid = Vector2.ZERO
	_deaf = _rules.tick + AGAIN
	turned.emit("page_turn")
	show_tick()

## The next page that can be opened, or the one before it.
func _turn_by(way: int) -> void:
	var all: Array = _tabs.keys().filter(_rules.tab_open)
	turn_to(all[posmod(all.find(_tab) + way, all.size())])
	_first_focus()

func _on_page() -> Array:
	return _rules.data["upgrades"].filter(func(u: Dictionary) -> bool: return u["tab"] == _tab and _born.has(u["id"]))

## Open, with the keys on something that can be bought.
func open() -> void:
	visible = true
	_mid = Vector2.ZERO
	let_go()
	_deaf = _rules.tick + AGAIN                 # the finger that opened it, landing twice
	if not _rules.tab_open(_tab):
		_tab = "common"                          # (a tool that only a QA run had)
	show_tick()
	_first_focus()

func _first_focus() -> void:
	var all := _on_page()
	for u: Dictionary in all:
		if _rules.can_buy(u["id"]):
			_node(u["id"]).grab_focus()
			return
	if not all.is_empty():
		_node(all[0]["id"]).grab_focus()

## A node is pressed: by a mouse, by a finger (a mouse the engine makes of it) or by a key.
func _press(id: String) -> void:
	_pressed = id
	_press_tick = _rules.tick

## And let go. The one place where money is spent.
func _release(id: String) -> void:
	var meant: bool = _lifted and _pressed == id and not _void and not (_by_finger and _rules.tick - _press_tick >= HOLD)
	_pressed = ""
	_void = true
	if not meant or _rules.tick < _deaf:
		return
	if _pinned != id:
		_pinned = ""
	if _rules.can_buy(id):
		_deaf = _rules.tick + AGAIN
		wanted.emit(id)
	else:
		if _rules.price(id) >= 0:
			_refused[id] = _rules.tick
		if _by_finger:
			pin(id)                            # what is missing is on its card

## The system took a touch back: whatever comes of it now was not meant. (A browser's page says so before the engine does: main.gd.)
func taken_back() -> void:
	_void = true
	if _rules != null:
		_deaf = maxi(_deaf, _rules.tick + 6)      # (its landing may still be on its way here)

## The card of this one stays.
func pin(id: String) -> void:
	_pinned = id
	_slide = Vector2.INF

## What a press is made of. It comes here before the node hears it. Of the first finger the engine makes a mouse, and tells of the finger after that;
## a second one reaches the nodes as a finger.
func _watch(event: InputEvent) -> void:
	_lifted = event.is_action_released("ui_accept") if _by_key else ((event is InputEventMouseButton or event is InputEventScreenTouch) and not event.is_pressed())      # (a key that was held from before does not let go of what the mouse holds)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var made: bool = event.device == InputEvent.DEVICE_ID_EMULATION
		if event.pressed and _pressed != "":
			_void = true                       # (the first finger, back while a second one is on a node)
		elif event.pressed:
			_begin(event.position, made)
			_by_first = made
		elif event.canceled or ((_by_first or not _by_finger) and _strayed(event.position)):      # (a thumb that rested and goes says nothing of a second finger that is on a node)
			_void = true
	elif event is InputEventMouseMotion:
		_void = _void or (not _by_finger and event.button_mask & MOUSE_BUTTON_MASK_LEFT != 0 and _strayed(event.position))
	elif event is InputEventScreenDrag:
		_void = _void or (event.index == _touch and _strayed(event.position))
	elif event is InputEventScreenTouch:
		if event.canceled:
			_void = true
		elif event.pressed and _by_finger and _touch == -1:
			_touch = event.index
		elif event.pressed and _pressed != "":
			_void = true                       # a node is under one finger, and another one joins: that is no tap
		elif event.pressed:
			_begin(event.position, true)       # (a thumb may rest on the glass meanwhile)
			_touch = event.index
		elif event.index == _touch and _strayed(event.position):
			_void = true                       # let go away from where it came down, though no move was told
	elif event.is_action_pressed("ui_accept"):
		_begin(Vector2.ZERO, false)
		_by_key = true

func _strayed(to: Vector2) -> bool:
	return to.distance_to(_press_from) > SLOP      # (what comes to _input is in the canvas's units already)

func _begin(at: Vector2, by_finger: bool) -> void:
	_void = false
	_press_from = at
	_by_finger = by_finger
	_by_key = false
	_by_first = false
	_touch = -1

## The node under the mouse, or the one the keys have come to; "" under a finger, which does not hover.
func _looked_at() -> String:
	var on: Control = get_viewport().gui_get_focus_owner() if _keys() else (null if _finger else get_viewport().gui_get_hovered_control())
	return String(on.get_meta("id")) if on != null and on.has_meta("id") else ""

## No card, and what is pressed now buys nothing.
func let_go() -> void:
	var held := _pressed
	_pinned = ""
	_pressed = ""
	_void = true
	if _nodes.has(held):
		(_nodes[held] as Button).disabled = true      # the engine's button forgets that it is held (a second finger's press outlives a page that goes); show_tick gives it back
	_slide = Vector2.INF
	card.leave()

## Back, once: from a card that stays to the tree. False when there is none: then it is the page that is left.
func step_back() -> bool:
	if _pinned == "":
		return false
	let_go()
	return true

## A press beside everything: the card goes.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		let_go()

func _room() -> Rect2:
	var top := 106.0 + (_side + 12.0 if _low else 0.0)      # under the money, the tabs and the way out
	return Rect2(Vector2(16, top), size - Vector2(32, top + 16 + _foot() + (sums.size.y + 12.0 if sums.visible and size.y > size.x else 0.0)))      # on an upright glass what is given for good has a strip of its own

## The tabs lie between the money and the way out; where there is no room for that, under them.
func _place_tabs() -> void:
	var n := _tabs.size()
	var free := size.x - 2.0 * 230.0
	_low = free < n * 92.0                      # (76 before #297: with ten tabs the row reached under a purse of five figures)
	_side = minf(88.0, (size.x - 32.0 if _low else free) / n - 8.0)
	var left := (size.x - n * (_side + 8.0) + 8.0) * 0.5
	var i := 0
	for t: String in _tabs:
		var b: Button = _tabs[t]
		var gone: int = _rules.tick - int(_shaken.get(t, -1000))
		b.size = Vector2(_side, _side)
		b.position = Vector2(left + i * (_side + 8.0) + (sin(gone * 0.9) * 7.0 * (1.0 - gone / 22.0) if gone < 22 else 0.0), 106.0 if _low else 14.0)
		b.modulate = Color.WHITE if t == _tab else (Look.faded(&"text.tab", 0.7) if _rules.tab_open(t) else Look.faded(&"text.tab_shut", 0.3))
		i += 1

## A tab: its picture, bright and joined to the page when it is the open one; a yellow dot when something on it can be bought now; a lock when the
## tool is not the player's.
func _draw_tabs() -> void:
	for t: String in _tabs:
		var b: Button = _tabs[t]
		var r := Rect2(b.position, b.size)
		draw_style_box(Look.plate(&"tab_open" if t == _tab else &"tab", Look.c(&"glass.tab") if t == _tab else Look.c(&"glass.panel", 0.9), 16, 4 if t == _tab else 2, Look.c(&"line.white") if t == _tab else Look.c(&"line.panel", 0.6)), r)
		if b.has_focus() and _keys():
			draw_rect(r.grow(6), WARM, false, 3.0)
		if not _rules.tab_open(t):
			draw_texture_rect(_lock, Rect2(r.end - Vector2(34, 36), Vector2(32, 32)), false)
		elif t != _tab and _rules.data["upgrades"].any(func(u: Dictionary) -> bool: return u["tab"] == t and _rules.can_buy(u["id"])):
			draw_circle(Vector2(r.end.x - 8, r.position.y + 8), 12.0, Look.c(&"glass.well"))
			draw_circle(Vector2(r.end.x - 8, r.position.y + 8), 8.5, WARM)

const ROBOT_HIGH := 104.0

func _stop_or_go(which: String) -> Button:
	var b := Button.new()
	b.expand_icon = true
	b.flat = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.size = Vector2(84, 84)
	b.visible = false
	b.pressed.connect(func() -> void: robot_told.emit(which))
	add_child(b)
	return b

## Whether the two robots' boxes stand one over the other: on a glass that is not wide enough for both.
func _stacked() -> bool:
	return _rules.porter_bot != null and size.x < 760.0

func _foot() -> float:
	return (ROBOT_HIGH + 12.0) * (2.0 if _stacked() else 1.0) if _tab == "robot" else 0.0

## At the foot of the robots' page: each robot and what it is about, how much is in its crate or its bucket, and a button that lets it stand still or go
## on. Each stands on the side of its own branch.
func _place_robot() -> void:
	var on: bool = _tab == "robot" and _rules.bot != null
	var two: bool = on and _rules.porter_bot != null
	robot_button.visible = on
	porter_button.visible = two
	robot_box = Rect2()
	porter_box = Rect2()
	if not on:
		return
	var beside := two and not _stacked()
	var wide := minf(520.0, (size.x - 48.0) * 0.5 if beside else size.x - 32.0)
	var left := size.x * 0.5 - wide - 8.0 if beside else (size.x - wide) * 0.5
	robot_box = Rect2(Vector2(left, size.y - ROBOT_HIGH - 14.0 - (ROBOT_HIGH + 12.0 if two and not beside else 0.0)), Vector2(wide, ROBOT_HIGH))
	_seat(robot_button, robot_box, _rules.bot)
	if two:
		porter_box = Rect2(Vector2(left + wide + 16.0 if beside else left, size.y - ROBOT_HIGH - 14.0), robot_box.size)
		_seat(porter_button, porter_box, _rules.porter_bot)

func _seat(b: Button, box: Rect2, whose: RefCounted) -> void:
	b.position = Vector2(box.end.x - b.size.x - 12.0, box.get_center().y - b.size.y * 0.5)
	b.icon = _pictures["play" if whose.rests else "pause"]

func _draw_robots() -> void:
	if robot_box.size != Vector2.ZERO:
		_draw_robot("robot", robot_box, _rules.bot, ROBOT_DOES)
	if porter_box.size != Vector2.ZERO:
		_draw_robot("porter", porter_box, _rules.porter_bot, PORTER_DOES)

func _draw_robot(id: String, place: Rect2, b: RefCounted, does: Dictionary) -> void:
	draw_style_box(Look.plate(&"panel", Look.c(&"glass.panel", 0.95), 20, 2, Look.c(&"line.panel", 0.8)), place)
	var doing: String = b.doing(_rules)
	var mid := place.get_center().y
	var x := place.position.x + 14.0
	draw_texture_rect(_pictures[id], Rect2(x, mid - 38, 76, 76), false, Look.faded(&"text.rests", 0.45) if b.rests else Color.WHITE)
	draw_circle(Vector2(x + 70, mid - 30), 11.0, Look.c(&"glass.well"))
	draw_circle(Vector2(x + 70, mid - 30), 7.5, preload("res://src/view/robot_view.gd").lamp(doing))
	x += 92.0
	draw_texture_rect(_pictures[does[doing]], Rect2(x, mid - 28, 56, 56), false)
	x += 74.0
	var most: int = _rules.value(id + ".carry")
	var bar := Rect2(x, mid + 12, maxf(60.0, place.end.x - robot_button.size.x - 30.0 - x), 14)
	_write(Vector2(bar.get_center().x, mid - 14), "%d/%d" % [b.cargo, most], roundi(30 / _big), Look.c(&"text.main"))
	draw_rect(bar, Look.c(&"glass.shade", 0.45))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * b.cargo / float(most), bar.size.y)), Look.c(&"warn.main") if b.cargo >= most else Look.c(&"gold.bar"))

var _card_by: Array = []
var _card_to := Vector2.ZERO

func _show_card() -> void:
	if _pressed != "" and _by_finger and not _void and _rules.tick - _press_tick >= HOLD:
		pin(_pressed)
	var id := _looked_at()
	id = _pinned if id == "" else id
	if id == "" or not _born.has(id) or _out(id) < 1.0:
		card.leave()
		_slide = Vector2.INF
		return
	var u: Dictionary = _rules.upgrade(id)
	if card.id != id:
		_slide = Vector2.INF
	card.show_for(_rules, u, _what(u, _rules.level(id), _rules.price(id) < 0), id == _pinned or _keys())
	var by: Array = [_place(u), Vector2(maxf(NODE * 0.5 * _big + 16.0, 92.0 * _big), NODE * 0.3 * _big), card.size, _room(), sums.get_rect() if sums.visible else Rect2(), _others(id), _taken(u)]
	if by != _card_by:                             # looked for anew only when something moved
		_card_by = by
		_card_to = Card.beside.callv(by)
	var to := _card_to
	_slide = to if _slide == Vector2.INF else _slide.lerp(to, 0.2)
	card.position = _slide

## Where the other nodes are that one can see, each with its price under it: the card of one leaves them be, as far as it can.
func _others(but: String) -> Array:
	var out: Array = []
	for id: String in _nodes:
		if id != but and _born.has(id) and (_nodes[id] as Control).is_visible_in_tree():
			out.append(_taken(_rules.upgrade(id)))
	return out

## The room a node takes, with its price under it.
func _taken(u: Dictionary) -> Rect2:
	return Rect2(_place(u) - Vector2(60.0, NODE * 0.5) * _big, Vector2(120.0, NODE + 34.0) * _big)

func _at(u: Dictionary) -> Vector2:
	var p := Vector2(float(u["at"][0]), float(u["at"][1]))
	return (Vector2(p.y, p.x) if _upright else p) * UNIT

## Everything that is shown, as large as it fits: nothing to drag, and nothing beside the glass.
func _fit() -> void:
	_upright = size.y > size.x
	var box := Rect2()
	var first := true
	for u: Dictionary in _on_page():
		var r := Rect2(_at(u) - Vector2(80, 66), Vector2(160, 190))
		box = r if first else box.merge(r)
		first = false
	var room := _room()
	var big := minf(1.25, minf(room.size.x / box.size.x, room.size.y / box.size.y))
	var mid := room.get_center() - box.get_center() * big
	if sums.visible and not _upright and _on_page().any(func(u: Dictionary) -> bool: return Rect2(mid + (_at(u) - Vector2(84, 66)) * big, Vector2(168, 194) * big).intersects(sums.get_rect())):
		room = room.grow_side(SIDE_LEFT, -sums.size.x - 8.0)      # a tree that would lie on what is given for good makes room for it
		big = minf(1.25, minf(room.size.x / box.size.x, room.size.y / box.size.y))
		mid = room.get_center() - box.get_center() * big
	var soft := 1.0 if _mid == Vector2.ZERO else 0.14            # the tree draws back a little as it grows
	_big = lerpf(_big, big, soft) if absf(big - _big) > 0.0005 else big
	_mid = _mid.lerp(mid, soft) if _mid.distance_to(mid) > 0.1 else mid          # it arrives: then the page stands still

func show_tick() -> void:
	if _rules == null or not visible:
		return
	for u: Dictionary in _rules.data["upgrades"]:
		if u["tab"] == _tab and not _born.has(u["id"]) and _rules.shown(u["id"]):      # a branch grows when its page is looked at
			_born[u["id"]] = _rules.tick
	_set_tabs()
	_place_tabs()
	_place_robot()
	sums.show_tick(_rules)
	sums.position = Vector2(16.0, size.y - 16.0 - _foot() - sums.size.y)
	_fit()
	_money.text = preload("res://src/view/hud.gd").money(_rules.cents)
	for u: Dictionary in _rules.data["upgrades"]:
		if u["tab"] != _tab and _nodes.has(u["id"]) and _late(u["tab"]) and u["id"] != _pressed and u["id"] != _pinned:
			(_nodes[u["id"]] as Button).queue_free()       # ten tools have thirty upgrades: only the page that is open has its buttons
			_nodes.erase(u["id"])
		if u["tab"] != _tab and not _nodes.has(u["id"]):
			continue
		var b: Button = _node(u["id"])
		b.visible = u["tab"] == _tab and _born.has(u["id"])
		if not b.visible:
			continue
		var out := _out(u["id"])
		var side := NODE * _big * (out if out < 1.0 else 1.0 + 0.16 * _struck(u["id"]))
		b.size = Vector2(side, side) * 0.74
		b.position = _place(u) + _shake(u["id"]) - b.size * 0.5
		b.disabled = out < 1.0                                    # a branch that is still growing is under no finger on purpose
		b.modulate = Color.WHITE if _rules.can_buy(u["id"]) or _rules.level(u["id"]) > 0 else Look.faded(&"text.dim", 0.45)
	_show_card()
	var looks := _looks()
	if looks != _looked:                       # every line and dot of it is a thing of its own for the graphics card: 60 times a second for nothing took half of a phone's time (#275)
		_looked = looks
		queue_redraw()
		_breath.queue_redraw()
		_front.queue_redraw()
	elif _on_page().any(func(u: Dictionary) -> bool: return _rules.can_buy(u["id"])):
		_breath.queue_redraw()

## Everything that _draw reads. What is drawn there and is not in here would be seen too late: tests/test_still.gd.
func _looks() -> Array:
	var on := get_viewport().gui_get_focus_owner()
	var out := [size, _tab, _big, _mid, _pinned, _pressed if not _void else "", _keys(), on.get_instance_id() if on != null else 0]
	for t: String in _tabs:
		out.append_array([_tabs[t].position, _tabs[t].size, _rules.tab_open(t), _rules.data["upgrades"].any(func(u: Dictionary) -> bool: return u["tab"] == t and _rules.can_buy(u["id"]))])
	for u: Dictionary in _on_page():
		var id: String = u["id"]
		out.append_array([id, _rules.level(id), _rules.can_buy(id), _grown(id), _struck(id), _shake(id)])
		out.append_array(_what(u, _rules.level(id), _rules.price(id) < 0))
	if robot_box.size != Vector2.ZERO:
		out.append_array([robot_box, _rules.bot.doing(_rules), _rules.bot.cargo, _rules.bot.rests, _rules.value("robot.carry")])
	if porter_box.size != Vector2.ZERO:
		out.append_array([porter_box, _rules.porter_bot.doing(_rules), _rules.porter_bot.cargo, _rules.porter_bot.rests, _rules.value("porter.carry")])
	return out

## What can be bought breathes: a glow behind its circle.
func _draw_breath() -> void:
	if _rules == null:
		return
	for u: Dictionary in _on_page():
		if _rules.can_buy(u["id"]) and _out(u["id"]) > 0.0:
			_breath.draw_circle(_place(u), _round(u["id"]) + (7.0 + 4.0 * sin(_rules.tick * 0.09)) * _big, Color(WARM, 0.28))

func _draw_front() -> void:
	if _rules == null:
		return
	_on = _front
	for u: Dictionary in _on_page():
		if _out(u["id"]) > 0.0:
			_draw_node(u)
	_on = self

## How large the circle of a node is now.
func _round(id: String) -> float:
	return NODE * 0.5 * _big * _out(id) * (1.0 + 0.16 * _struck(id)) * (0.93 if _pressed == id and not _void else 1.0)

## Pressed, and not to be had: it shakes its head.
func _shake(id: String) -> Vector2:
	var gone: int = _rules.tick - int(_refused.get(id, -1000))
	return Vector2(sin(gone * 0.9) * 7.0 * _big * (1.0 - gone / float(SHAKE)), 0) if gone < SHAKE else Vector2.ZERO

func _place(u: Dictionary) -> Vector2:
	return _mid + _at(u) * _big

## How far a branch has grown, 0 to 1; its node opens in the last third.
func _grown(id: String) -> float:
	return clampf((_rules.tick - int(_born[id])) / float(GROW), 0.0, 1.0)
func _out(id: String) -> float:
	return smoothstep(0.55, 1.0, _grown(id))

## 1 in the tick of the last purchase of it, 0 a third of a second later.
func _struck(id: String) -> float:
	for i in range(_rules.news.size() - 1, maxi(-1, _rules.news.size() - 40), -1):
		var n: Dictionary = _rules.news[i]
		if String(n["kind"]) == "bought" and String(n["id"]) == id:
			return maxf(0.0, 1.0 - (_rules.tick - int(n["tick"])) / 20.0)
	return 0.0

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Look.c(&"glass.page", 0.86))
	if _rules == null:
		return
	_draw_tabs()
	_draw_robots()
	for u: Dictionary in _on_page():
		for need: String in u["needs"]:
			var a := _place(_rules.upgrade(need))
			var b := _place(u)
			draw_line(a, a.lerp(b, _grown(u["id"])), Look.c(&"good.way") if _rules.level(u["id"]) > 0 else Look.c(&"line.panel"), 7.0 * _big, true)

func _draw_node(u: Dictionary) -> void:
	var id: String = u["id"]
	var at := _place(u) + _shake(id)
	var most: int = u["cents"].size()
	var has: int = _rules.level(id)
	var price: int = _rules.price(id)
	var can: bool = _rules.can_buy(id)
	var r := _round(id)
	var rim := DONE if price < 0 else (WARM if can else COLD)
	if _struck(id) > 0.0:
		_on.draw_arc(at, r + 70.0 * _big * (1.0 - _struck(id)), 0.0, TAU, 40, Color(WARM, _struck(id)), 6.0 * _big, true)
	_on.draw_circle(at, r, Look.c(&"glass.node") if can or has > 0 else Look.c(&"glass.node_off"))
	_on.draw_arc(at, r, 0.0, TAU, 48, rim, 5.0 * _big, true)
	if id == _pinned or (_node(id).has_focus() and _keys()):
		_on.draw_arc(at, r + 9.0 * _big, 0.0, TAU, 48, Look.c(&"line.white"), 3.0 * _big, true)
	if _out(id) < 1.0:
		return
	if most > 1:                                  # one dot for each time it can be bought
		for i in most:
			var a := -PI * 0.5 + (i - (most - 1) * 0.5) * 0.42
			var spot := at + Vector2(cos(a), sin(a)) * r
			_on.draw_circle(spot, 9.5 * _big, Look.c(&"glass.well"))
			_on.draw_circle(spot, 6.5 * _big, DONE if i < has else Look.c(&"line.off"))
	_write_change(at + Vector2(0, r + 28.0 * _big), _what(u, has, price < 0))
	if price >= 0:
		_write_price(at + Vector2(0, r + 57.0 * _big), preload("res://src/view/hud.gd").money(price), can)

## The price on a tag of its own: yellow, when a press pays it; dull, when there is not enough.
func _write_price(mid: Vector2, words: String, can: bool) -> void:
	var px := maxi(8, roundi(28 * _big))
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var tag := Rect2(mid - Vector2(wide * 0.5 + 13.0 * _big, 18.0 * _big), Vector2(wide + 26.0 * _big, 36.0 * _big))
	_on.draw_style_box(Look.plate(&"price", WARM if can else Look.c(&"glass.off", 0.95), roundi(12 * _big), maxi(1, roundi(2 * _big)), Look.c(&"gold.rim") if can else Look.c(&"line.off")), tag)
	_on.draw_string(_font, Vector2(mid.x - wide * 0.5, mid.y + 10.0 * _big), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Look.c(&"gold.ink") if can else COLD)

## The keys lead, not a pointer or a finger: then it is worth showing where they are.
func _keys() -> bool:
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and get_meta("keys", false)

## "now", or "now" and "then" with a small arrow between them. The arrow is drawn: a browser has no other font to borrow the sign from.
func _write_change(mid: Vector2, words: Array) -> void:
	if words.size() == 1:
		_write(mid, words[0], 23, Look.c(&"text.main"))
		return
	var px := maxi(8, roundi(23 * _big))
	var a := _font.get_string_size(words[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var b := _font.get_string_size(words[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var gap := 30.0 * _big
	var left := mid.x - (a + gap + b) * 0.5
	_write(Vector2(left + a * 0.5, mid.y), words[0], 23, Look.c(&"text.old"))
	_write(Vector2(left + a + gap + b * 0.5, mid.y), words[1], 23, Look.c(&"text.main"))
	var tip := Vector2(left + a + gap * 0.5 + 6.0 * _big, mid.y - 8.0 * _big)
	_on.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-11, -7) * _big, tip + Vector2(-11, 7) * _big]), DONE)

func _write(mid: Vector2, words: String, size_px: int, colour: Color) -> void:
	var px := maxi(8, roundi(size_px * _big))
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := mid - Vector2(wide * 0.5, 0)
	_on.draw_string_outline(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(3, roundi(8 * _big)), Look.c(&"edge.page", 0.9))
	_on.draw_string(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)

## The words of a node in another game's rules: for the test of the font.
func _what_of(rules: RefCounted, u: Dictionary) -> Array:
	var mine := _rules
	_rules = rules
	var out := _what(u, rules.level(u["id"]), rules.price(u["id"]) < 0)
	_rules = mine
	return out

## What it is now, and what the next one makes of it. Blows and not damage: how strong a hand is stays the corn's secret.
func _what(u: Dictionary, has: int, full: bool) -> Array:
	var key: String = u["adds"].keys()[0]
	var tool := key.get_slice(".", 0)
	if key.ends_with(".wide") or key.ends_with(".deep"):      # how many plants at once
		var many := func(more: int) -> String:
			var by := func(k: String) -> int: return _rules.value(tool + k) + (int(u["adds"].get(tool + k, [0])[has]) if more > 0 and u["adds"].has(tool + k) else 0)
			var sum := 0
			for w: int in _rules.rows_of(tool, by.call(".wide"), by.call(".deep")):
				sum += w
			return str(sum)
		return [many.call(0)] if full else [many.call(0), many.call(1)]
	if key.ends_with(".across"):                             # the same for what bursts
		var under := func(across: int) -> String: return str(_rules.disc(across).reduce(func(a: int, b: int) -> int: return a + b, 0))
		return [under.call(_rules.value(key))] if full else [under.call(_rules.value(key)), under.call(_rules.value(key) + int(u["adds"][key][has]))]
	var now: int = _rules.value(key)
	var then: int = now + (0 if full else int(u["adds"][key][has]))
	return [_say(key, now)] if full else [_say(key, now), _say(key, then)]

func _say(key: String, n: int) -> String:
	match key:
		"hand.damage", "rake.damage", "vacuum.damage":
			return "×%d" % ceili(float(_rules.data["plant"]["hp"]) / n)
		"machine.ticks", "gun.load_ticks":
			return "%.1fs" % (n / 60.0)
		"rake.cooldown_ticks", "vacuum.cooldown_ticks", "gun.cooldown_ticks", "rocket.cooldown_ticks":
			return "%.2fs" % (n / 60.0)
		"robot.ticks", "porter.ticks":
			return "%.2fs" % (n / 60.0)
		"robot.speed_cm", "porter.speed_cm":
			return "%.1fm/s" % (n / 100.0)
		"player.pickup_cm":
			return "%.1fm" % (n / 100.0)
		"machine.reach_cm":
			return "%.1fm" % (float(_rules.data["machine"]["zone_m"]) + n / 100.0)
		"stall.cents":
			return preload("res://src/view/hud.gd").money(n)
		"player.walk_pct", "player.harvest_pct", "rocket.speed_pct":
			return "%d%%" % n
	return preload("res://src/view/hud.gd").number(n)

func _input(event: InputEvent) -> void:
	if visible:
		_watch(event)
		if event is InputEventKey:
			_turn_by_key(event)
			set_meta("keys", get_meta("keys", false) or not event.is_action("pause"))      # Escape alone does not take the lead from the mouse
		elif event is InputEventMouseButton or event is InputEventScreenTouch:
			set_meta("keys", false)
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			_finger = true
		elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
			_finger = false
			if event.relative != Vector2.ZERO:
				set_meta("keys", false)            # the mouse again

## Q and E go from page to page, and a tool's own key leads to its page. A key the player gave to leaving the page, leaves it.
func _turn_by_key(event: InputEventKey) -> void:
	if not event.pressed or event.is_echo() or event.is_action("upgrade") or event.is_action("pause"):
		return
	for t: Dictionary in _rules.data["tools"]:
		if t.has("key") and event.is_action_pressed("tool_%d" % int(t["key"])):
			set_meta("keys", true)
			turn_to(String(t["id"]))
			_first_focus()
			get_viewport().set_input_as_handled()
			return
	if get_viewport().gui_get_focus_owner() == null and ["ui_left", "ui_right", "ui_up", "ui_down"].any(func(a: String) -> bool: return event.is_action_pressed(a)):
		set_meta("keys", true)                 # after a press beside everything nothing has the focus, and an arrow would go nowhere
		_first_focus()
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode in [KEY_Q, KEY_E]:
		set_meta("keys", true)
		_turn_by(-1 if event.physical_keycode == KEY_Q else 1)
		get_viewport().set_input_as_handled()
