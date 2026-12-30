extends Control
## What money makes better: a tree that grows out of the hand. A node is a picture, what it does now and would do next, and its price. What is not
## reached yet is not there at all. The world goes on behind it and the machine works; only the player's hands rest.
## A node never spends money (#267). A pointer over it shows its card; a click, a tap or Enter chooses it, and then the card has a button: that buys.

signal closed
signal wanted(id: String)

const Card := preload("res://src/view/upgrade_card.gd")

const NODE := 104.0                        # a node's circle at full size
const UNIT := Vector2(172, 190)            # between two places of the data's `at`
const GROW := 34                           # ticks a new branch takes
const WARM := Color("ffd23f")
const DONE := Color("9fdc7c")
const COLD := Color(0.62, 0.68, 0.64)

var _rules: RefCounted = null
var _nodes: Dictionary = {}                # id -> Button
var _born: Dictionary = {}                 # id -> the tick at which it was first seen here
var _money: Label = null
var card: Control = null                   # upgrade_card.gd: of the node that is chosen, or of the one that is looked at
var _chosen := ""                          # the node whose card stays
var _finger := false                       # what moved last was a finger: a finger does not hover
var _slide := Vector2.INF                  # where the card is on its way to its place: the tree moves while it grows
var _big := 1.0                            # the scale at which all that is shown fits
var _mid := Vector2.ZERO
var _upright := false
var _font: Font = ThemeDB.fallback_font

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_money = Label.new()
	_money.add_theme_font_size_override("font_size", 44)
	_money.add_theme_color_override("font_color", Color("ffe680"))
	_money.add_theme_color_override("font_outline_color", Color(0.10, 0.08, 0.05, 0.9))
	_money.add_theme_constant_override("outline_size", 9)
	_money.position = Vector2(24, 14)
	_money.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_money)
	var back := Button.new()
	back.icon = load("res://assets/icons/close.svg")
	back.expand_icon = true
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	back.size = Vector2(88, 88)
	back.position += Vector2(-102, 14)
	back.pressed.connect(func() -> void: closed.emit())
	add_child(back)
	card = Card.new()
	card.build()
	card.buys.connect(func(id: String) -> void: wanted.emit(id))
	add_child(card)
	visible = false

## Another game, or a save that was read: what is there now was there before.
func begin(rules: RefCounted) -> void:
	_rules = rules
	for n in _nodes.values():
		n.queue_free()
	_nodes = {}
	_born = {}
	let_go()
	_mid = Vector2.ZERO
	for u: Dictionary in rules.data["upgrades"]:
		var b := Button.new()
		b.flat = true
		b.icon = load("res://assets/icons/%s.svg" % u["icon"])
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())      # the ring is drawn round the circle (_draw_node)
		b.add_theme_color_override("icon_disabled_color", Color.WHITE)    # bought out is finished, not switched off
		b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS      # the tree moves while it grows: what is under the finger when it lands is meant
		b.pressed.connect(choose.bind(String(u["id"])))
		b.set_meta("id", String(u["id"]))
		add_child(b)
		_nodes[u["id"]] = b
		if rules.shown(u["id"]):
			_born[u["id"]] = -1000
		b.visible = false
	move_child(card, -1)                       # over the nodes

## Open, with the keys on something that can be bought.
func open() -> void:
	visible = true
	_mid = Vector2.ZERO
	let_go()
	show_tick()
	for u: Dictionary in _rules.data["upgrades"]:
		if _rules.can_buy(u["id"]):
			_nodes[u["id"]].grab_focus()
			return
	(_nodes[_rules.data["upgrades"][0]["id"]] as Button).grab_focus()

## This one: its card stays, with the button. Nothing is spent.
func choose(id: String) -> void:
	_chosen = id
	_slide = Vector2.INF
	show_tick()
	if _keys() and card.button.visible:
		card.button.grab_focus()

## The node under the mouse, or the one the keys have come to; "" under a finger, which does not hover.
func _looked_at() -> String:
	var on: Control = get_viewport().gui_get_focus_owner() if _keys() else (null if _finger else get_viewport().gui_get_hovered_control())
	return String(on.get_meta("id")) if on != null and on.has_meta("id") else ""

## No card.
func let_go() -> void:
	_chosen = ""
	_slide = Vector2.INF
	card.leave()

## Back, once: from a chosen node to the tree. False when nothing is chosen: then it is the page that is left.
func step_back() -> bool:
	if _chosen == "":
		return false
	var was := _chosen
	let_go()
	if _keys():
		(_nodes[was] as Button).grab_focus()
	return true

## A press beside everything: nothing is chosen any more.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		let_go()

func _room() -> Rect2:
	return Rect2(Vector2(16, 106), size - Vector2(32, 122))      # under the money and the way out

func _show_card() -> void:
	var id := _looked_at()
	if id != "" and _keys():
		_chosen = _chosen if _chosen == id else ""      # the keys went on to another one
	id = _chosen if id == "" else id
	if id == "" or not _born.has(id) or _out(id) < 1.0:
		card.leave()
		_slide = Vector2.INF
		return
	var u: Dictionary = _rules.upgrade(id)
	if card.id != id:
		_slide = Vector2.INF
	card.show_for(_rules, u, id == _chosen, _what(u, _rules.level(id), _rules.price(id) < 0))
	var to: Vector2 = Card.beside(_place(u), Vector2(maxf(NODE * 0.5 * _big + 16.0, 92.0 * _big), NODE * 0.3 * _big), card.size, _room())
	if card.button.is_pressed() and _slide != Vector2.INF:
		to = _slide                              # it does not slip away from under a finger
	_slide = to if _slide == Vector2.INF else _slide.lerp(to, 0.2)
	card.position = _slide

func _at(u: Dictionary) -> Vector2:
	var p := Vector2(float(u["at"][0]), float(u["at"][1]))
	return (Vector2(p.y, p.x) if _upright else p) * UNIT

## Everything that is shown, as large as it fits: nothing to drag, and nothing beside the glass.
func _fit() -> void:
	_upright = size.y > size.x
	var box := Rect2()
	var first := true
	for u: Dictionary in _rules.data["upgrades"]:
		if _born.has(u["id"]):
			var r := Rect2(_at(u) - Vector2(80, 66), Vector2(160, 176))
			box = r if first else box.merge(r)
			first = false
	var room := _room()
	var big := minf(1.25, minf(room.size.x / box.size.x, room.size.y / box.size.y))
	var mid := room.get_center() - box.get_center() * big
	var soft := 1.0 if _mid == Vector2.ZERO else 0.14            # the tree draws back a little as it grows
	_big = lerpf(_big, big, soft)
	_mid = _mid.lerp(mid, soft)

func show_tick() -> void:
	if _rules == null or not visible:
		return
	for u: Dictionary in _rules.data["upgrades"]:
		if not _born.has(u["id"]) and _rules.shown(u["id"]):
			_born[u["id"]] = _rules.tick
	_fit()
	_money.text = preload("res://src/view/hud.gd").money(_rules.cents)
	for u: Dictionary in _rules.data["upgrades"]:
		var b: Button = _nodes[u["id"]]
		b.visible = _born.has(u["id"])
		if not b.visible:
			continue
		var out := _out(u["id"])
		var side := NODE * _big * (out if out < 1.0 else 1.0 + 0.16 * _struck(u["id"]))
		b.size = Vector2(side, side) * 0.74
		b.position = _place(u) - b.size * 0.5
		b.disabled = out < 1.0                                    # a branch that is still growing is under no finger on purpose
		b.modulate = Color.WHITE if _rules.can_buy(u["id"]) or _rules.level(u["id"]) > 0 else Color(0.72, 0.74, 0.72)
	_show_card()
	queue_redraw()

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
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.13, 0.10, 0.86))
	if _rules == null:
		return
	for u: Dictionary in _rules.data["upgrades"]:
		if not _born.has(u["id"]):
			continue
		for need: String in u["needs"]:
			var a := _place(_rules.upgrade(need))
			var b := _place(u)
			draw_line(a, a.lerp(b, _grown(u["id"])), Color("7fae76") if _rules.level(u["id"]) > 0 else Color(0.45, 0.55, 0.47), 7.0 * _big, true)
	for u: Dictionary in _rules.data["upgrades"]:
		if _born.has(u["id"]) and _out(u["id"]) > 0.0:
			_draw_node(u)

func _draw_node(u: Dictionary) -> void:
	var id: String = u["id"]
	var at := _place(u)
	var most: int = u["cents"].size()
	var has: int = _rules.level(id)
	var price: int = _rules.price(id)
	var can: bool = _rules.can_buy(id)
	var r := NODE * 0.5 * _big * _out(id) * (1.0 + 0.16 * _struck(id))
	var rim := DONE if price < 0 else (WARM if can else COLD)
	if can:                                       # what can be bought breathes
		draw_circle(at, r + (7.0 + 4.0 * sin(_rules.tick * 0.09)) * _big, Color(WARM, 0.28))
	if _struck(id) > 0.0:
		draw_arc(at, r + 70.0 * _big * (1.0 - _struck(id)), 0.0, TAU, 40, Color(WARM, _struck(id)), 6.0 * _big, true)
	draw_circle(at, r, Color("24483a") if can or has > 0 else Color("22302a"))
	draw_arc(at, r, 0.0, TAU, 48, rim, 5.0 * _big, true)
	if id == _chosen or ((_nodes[id] as Button).has_focus() and _keys()):
		draw_arc(at, r + 9.0 * _big, 0.0, TAU, 48, Color.WHITE, 3.0 * _big, true)
	if _out(id) < 1.0:
		return
	if most > 1:                                  # one dot for each time it can be bought
		for i in most:
			var a := -PI * 0.5 + (i - (most - 1) * 0.5) * 0.42
			var spot := at + Vector2(cos(a), sin(a)) * r
			draw_circle(spot, 9.5 * _big, Color("16261f"))
			draw_circle(spot, 6.5 * _big, DONE if i < has else Color(0.40, 0.47, 0.42))
	_write_change(at + Vector2(0, r + 28.0 * _big), _what(u, has, price < 0))
	if price >= 0:
		_write(at + Vector2(0, r + 60.0 * _big), preload("res://src/view/hud.gd").money(price), 28, WARM if can else COLD)

## The keys lead, not a pointer or a finger: then it is worth showing where they are.
func _keys() -> bool:
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and get_meta("keys", false)

## "now", or "now" and "then" with a small arrow between them. The arrow is drawn: a browser has no other font to borrow the sign from.
func _write_change(mid: Vector2, words: Array) -> void:
	if words.size() == 1:
		_write(mid, words[0], 23, Color.WHITE)
		return
	var px := maxi(8, roundi(23 * _big))
	var a := _font.get_string_size(words[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var b := _font.get_string_size(words[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var gap := 30.0 * _big
	var left := mid.x - (a + gap + b) * 0.5
	_write(Vector2(left + a * 0.5, mid.y), words[0], 23, Color(0.86, 0.90, 0.87))
	_write(Vector2(left + a + gap + b * 0.5, mid.y), words[1], 23, Color.WHITE)
	var tip := Vector2(left + a + gap * 0.5 + 6.0 * _big, mid.y - 8.0 * _big)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-11, -7) * _big, tip + Vector2(-11, 7) * _big]), DONE)

func _write(mid: Vector2, words: String, size_px: int, colour: Color) -> void:
	var px := maxi(8, roundi(size_px * _big))
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := mid - Vector2(wide * 0.5, 0)
	draw_string_outline(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(3, roundi(8 * _big)), Color(0.05, 0.08, 0.06, 0.9))
	draw_string(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)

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
	var now: int = _rules.value(key)
	var then: int = now + (0 if full else int(u["adds"][key][has]))
	return [_say(key, now)] if full else [_say(key, now), _say(key, then)]

func _say(key: String, n: int) -> String:
	match key:
		"hand.damage", "rake.damage":
			return "×%d" % ceili(float(_rules.data["plant"]["hp"]) / n)
		"machine.ticks":
			return "%.1fs" % (n / 60.0)
		"machine.reach_cm":
			return "%.1fm" % (float(_rules.data["machine"]["zone_m"]) + n / 100.0)
		"stall.cents":
			return preload("res://src/view/hud.gd").money(n)
		"player.walk_pct", "player.harvest_pct":
			return "%d%%" % n
	return preload("res://src/view/hud.gd").number(n)

func _input(event: InputEvent) -> void:
	if visible:
		if event is InputEventKey:
			set_meta("keys", get_meta("keys", false) or not event.is_action("pause"))      # Escape alone does not take the lead from the mouse
		elif event is InputEventMouseButton or event is InputEventScreenTouch:
			set_meta("keys", false)
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			_finger = true
		elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
			_finger = false
			if event.relative != Vector2.ZERO:
				set_meta("keys", false)            # the mouse again
