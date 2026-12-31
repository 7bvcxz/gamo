extends Control
## One upgrade, looked at: what it is, how far it is bought, what the next one changes, and what it costs. Looking costs nothing. The one thing on the
## whole page that spends money is this card's button, and it is there only for the upgrade that was chosen (a click, a tap, Enter): not while a pointer
## passes over a node.

signal buys(id: String)

const WIDE := 400.0
const LOW := 138.0                         # as tall as it is with nothing to press
const TALL := 236.0                        # and with the button
const AGAIN := 14                          # ticks after a purchase in which the button does nothing: a finger that bounces buys one
const Hud := preload("res://src/view/hud.gd")
const Words := preload("res://src/words.gd")
const DONE := Color("9fdc7c")
const WARM := Color("ffd23f")
const COLD := Color(0.62, 0.68, 0.64)

var id := ""                               # whose card it is; "" while there is none
var chosen := false                        # with its button, or only a look
var button: Button = null
var _rules: RefCounted = null
var _icon: Texture2D = null
var _what: Array = []                      # what it is now, and what the next one makes of it
var _bought_at := -1000
var _looked: Array = []                    # all that was on it when it was last drawn
var _font: Font = ThemeDB.fallback_font

func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	button = Button.new()
	button.flat = true                       # it is drawn here, with what is saved towards the price
	button.focus_mode = Control.FOCUS_ALL
	button.position = Vector2(14, LOW - 2)
	button.size = Vector2(WIDE - 28, TALL - LOW - 12)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(press)           # when it is let go over it: who slides off has changed their mind
	add_child(button)

## Exactly one purchase for one press, and none that cannot be paid.
func press() -> void:
	if id == "" or not chosen or not _rules.can_buy(id) or _rules.tick - _bought_at < AGAIN:
		return
	_bought_at = _rules.tick
	buys.emit(id)

func show_for(rules: RefCounted, u: Dictionary, with_button: bool, what: Array) -> void:
	_rules = rules
	if id != u["id"]:
		_icon = load("res://assets/icons/%s.svg" % u["icon"])
		_bought_at = -1000
	id = u["id"]
	chosen = with_button
	_what = what
	button.visible = chosen and rules.price(id) >= 0
	button.disabled = not rules.can_buy(id)
	size = Vector2(WIDE, TALL if button.visible else LOW)
	mouse_filter = Control.MOUSE_FILTER_STOP if chosen else Control.MOUSE_FILTER_IGNORE      # a look lies under no pointer: what is behind it can be looked at next
	visible = true
	var looks := [id, chosen, size, rules.level(id), rules.price(id), rules.can_buy(id), what, button.visible, button.is_pressed(), button.is_hovered(), button.has_focus(), rules.tick - _bought_at < AGAIN]
	if button.visible and button.disabled:
		looks.append(rules.cents)               # what is saved towards it
	if looks != _looked:
		_looked = looks
		queue_redraw()

## The page under it was changed: the button does nothing for a moment. What was pressed was the other page.
func hush() -> void:
	_bought_at = _rules.tick if _rules != null else -1000

func leave() -> void:
	id = ""
	chosen = false
	visible = false

## Where it goes: beside the node, down and to the right of it; where there is no room for that, to the other side, or up. Always whole on the glass.
static func beside(node: Vector2, gap: Vector2, card: Vector2, glass: Rect2) -> Vector2:
	for way: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var at := Vector2(node.x + gap.x if way.x > 0 else node.x - gap.x - card.x, node.y - gap.y if way.y > 0 else node.y + gap.y - card.y)
		if glass.encloses(Rect2(at, card)):
			return at
	# a narrow glass has no room at either side: under it, or over it
	var under := node.y + gap.x + card.y <= glass.end.y
	var to := Vector2(node.x - card.x * 0.5, node.y + gap.x if under else node.y - gap.x - card.y)
	return to.clamp(glass.position, (glass.end - card).max(glass.position))

func _draw() -> void:
	if id == "":
		return
	var has: int = _rules.level(id)
	var most: int = _rules.upgrade(id)["cents"].size()
	var price: int = _rules.price(id)
	var can: bool = _rules.can_buy(id)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.09, 0.16, 0.13, 0.97)
	box.border_color = DONE if price < 0 else (WARM if can else COLD)
	box.set_border_width_all(3)
	box.set_corner_radius_all(18)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 10
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	draw_texture_rect(_icon, Rect2(16, 16, 72, 72), false)
	_write(Vector2(104, 48), Words.say("up_" + id), 30, Color.WHITE)
	_write(Vector2(WIDE - 20 - _wide("%d/%d" % [has, most], 24), 46), "%d/%d" % [has, most], 24, DONE if has > 0 else COLD)
	var x := 104.0
	_write(Vector2(x, 102), _what[0], 36, Color(0.86, 0.90, 0.87) if _what.size() > 1 else DONE)
	if _what.size() > 1:
		x += _wide(_what[0], 36) + 14.0
		draw_colored_polygon(PackedVector2Array([Vector2(x + 16, 90), Vector2(x, 80), Vector2(x, 100)]), DONE)
		_write(Vector2(x + 30, 102), _what[1], 36, DONE)
	if not button.visible:
		if price >= 0:
			_write(Vector2(WIDE - 20 - _wide(Hud.money(price), 30), 102), Hud.money(price), 30, WARM if can else COLD)
		else:
			draw_polyline(PackedVector2Array([Vector2(WIDE - 58, 88), Vector2(WIDE - 45, 101), Vector2(WIDE - 22, 74)]), DONE, 7.0, true)      # all of it is bought
		return
	_draw_button(price, can)

## The button: bright when it can be paid. When it cannot, it is dull and fills up with what is there already.
func _draw_button(price: int, can: bool) -> void:
	var at := Rect2(button.position, button.size)
	var down := button.is_pressed() and can
	var look := StyleBoxFlat.new()
	look.set_corner_radius_all(14)
	look.bg_color = Color("ffd23f") if can else Color(0.22, 0.27, 0.25)
	if can and (down or _rules.tick - _bought_at < AGAIN):
		look.bg_color = Color("fff0a8")
	elif can and button.is_hovered():
		look.bg_color = Color("ffe071")
	draw_style_box(look, at.grow(-3.0 if down else 0.0))
	if not can and _rules.cents > 0:
		var part := StyleBoxFlat.new()
		part.set_corner_radius_all(14)
		part.bg_color = Color(0.36, 0.42, 0.33)
		var share: float = clampf(float(_rules.cents) / price, 0.0, 1.0)
		draw_style_box(part, Rect2(at.position, Vector2(maxf(28.0, at.size.x * share), at.size.y)))
	if button.has_focus():
		var ring := StyleBoxFlat.new()
		ring.set_corner_radius_all(17)
		ring.draw_center = false
		ring.border_color = Color.WHITE
		ring.set_border_width_all(3)
		draw_style_box(ring, at.grow(4.0))
	var ink := Color("2a2210") if can else Color(0.80, 0.83, 0.80)
	var y := at.position.y + at.size.y * 0.5 + 12.0
	var word: String = Words.say("buy")
	var worth: String = Hud.money(price)
	var left := at.position.x + (at.size.x - _wide(word, 32) - 18.0 - _wide(worth, 36)) * 0.5
	draw_string(_font, Vector2(left, y), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, ink)
	draw_string(_font, Vector2(left + _wide(word, 32) + 18.0, y + 1.0), worth, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, ink if can else Color("ffb45e"))

func _wide(words: String, px: int) -> float:
	return _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

func _write(at: Vector2, words: String, px: int, colour: Color) -> void:
	draw_string_outline(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0.05, 0.08, 0.06, 0.9))
	draw_string(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)
