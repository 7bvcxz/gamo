extends Control
## One upgrade, looked at: what it is, how far it is bought, what the next step changes, what that costs, what had to be there before it, and how much of
## the price is saved already. Nothing on it can be pressed: the node itself is what buys (#278, upgrades.gd).

const WIDE := 400.0
const LOW := 138.0                         # as tall as it is with nothing more to say
const TALL := 190.0                        # and with a row for what it needed, what is saved and what it costs
const Hud := preload("res://src/view/hud.gd")
const Words := preload("res://src/words.gd")
const DONE := Color("9fdc7c")
const WARM := Color("ffd23f")
const COLD := Color(0.62, 0.68, 0.64)

var id := ""                               # whose card it is; "" while there is none
var _rules: RefCounted = null
var _icon: Texture2D = null
var _needs: Array = []                     # the pictures of what had to be bought before it, or of its tool
var _what: Array = []                      # what it is now, and what the next one makes of it
var _looked: Array = []                    # all that was on it when it was last drawn
var _font: Font = ThemeDB.fallback_font

func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

## `solid`: what lies behind it cannot be pressed through it. Not under a mouse that only passes: there the next node behind it can be looked at.
func show_for(rules: RefCounted, u: Dictionary, what: Array, solid: bool) -> void:
	_rules = rules
	if id != u["id"]:
		_icon = load("res://assets/icons/%s.svg" % u["icon"])
		var before: Array = u["needs"].keys().map(func(n: String) -> String: return rules.upgrade(n)["icon"])
		if before.is_empty() and String(u["tab"]) not in ["common", "hand"]:
			before = [rules.paged[u["tab"]]["icon"]]
		_needs = before.map(func(name: String) -> Texture2D: return load("res://assets/icons/%s.svg" % name))
	id = u["id"]
	_what = what
	size = Vector2(WIDE, TALL if rules.price(id) >= 0 or not _needs.is_empty() else LOW)
	mouse_filter = Control.MOUSE_FILTER_STOP if solid else Control.MOUSE_FILTER_IGNORE
	visible = true
	var looks := [id, size, rules.level(id), rules.price(id), rules.can_buy(id), what]
	if short():
		looks.append(rules.cents)               # what is saved towards it
	if looks != _looked:
		_looked = looks
		queue_redraw()

## There is a next step, and not enough money for it.
func short() -> bool:
	return _rules.price(id) > _rules.cents

func leave() -> void:
	id = ""
	visible = false

## Where it goes: beside the node, down and to the right of it; where there is no room for that, to the other side, or up. Always whole on the glass, and not
## on what is given for good (`off`). Of the places there is room for it is the one that hides least of the other nodes and their prices (`others`), and of those the nearest: first the four beside the node, then higher and lower on either side.
## Where one of them would be hidden wherever it goes at its side, it goes over the node or under it, or along the edge of a neighbour (`own`: the node with its
## price, which it never lies on).
static func beside(node: Vector2, gap: Vector2, card: Vector2, glass: Rect2, off := Rect2(), others: Array = [], own := Rect2()) -> Vector2:
	var best := Vector2.INF
	var least := INF
	var tries: Array[Vector3] = []                     # [where, how far that is from where it would be best]
	for way: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		tries.append(Vector3(node.x + gap.x if way.x > 0 else node.x - gap.x - card.x, node.y - gap.y if way.y > 0 else node.y + gap.y - card.y, 0.0))
	if not others.is_empty():
		for by in range(1, 9):
			for t: Vector3 in tries.slice(0, 4):
				tries.append(Vector3(t.x, t.y + (24.0 * by if t.y < node.y - card.y * 0.5 else -24.0 * by), 24.0 * by))
				tries.append(Vector3(t.x + (40.0 * by if t.x > node.x else -40.0 * by), t.y, 40.0 * by))
	if not others.is_empty() and own.has_area():
		var xs := PackedFloat32Array([own.position.x - card.x, own.end.x, own.get_center().x - card.x * 0.5, glass.position.x, glass.end.x - card.x])
		var ys := PackedFloat32Array([own.position.y - card.y, own.end.y, own.get_center().y - card.y * 0.5, glass.position.y, glass.end.y - card.y])
		for o: Rect2 in others:
			xs.append_array([o.position.x - card.x, o.end.x])
			ys.append_array([o.position.y - card.y, o.end.y])
		for x: float in xs:
			for y: float in ys:
				var there := Rect2(Vector2(x, y), card)
				if glass.encloses(there) and not there.grow(-0.5).intersects(own):
					var apart := Vector2(maxf(0.0, maxf(own.position.x - there.end.x, x - own.end.x)), maxf(0.0, maxf(own.position.y - there.end.y, y - own.end.y)))
					tries.append(Vector3(x, y, 8.0 + apart.length()))
	for t: Vector3 in tries:
		var at := Vector2(t.x, t.y)
		if not glass.encloses(Rect2(at, card)) or Rect2(at, card).intersects(off):
			continue
		var hides := t.z * 6.0
		for o: Rect2 in others:
			hides += Rect2(at, card).intersection(o).get_area()
		if hides < least - 1.0:
			least = hides
			best = at
	if best != Vector2.INF:
		return best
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
	if price < 0:
		_check(Vector2(WIDE - 58, 88), 1.0)      # all of it is bought
	x = 24.0
	for need: Texture2D in _needs:             # what had to be there first, and is
		draw_texture_rect(need, Rect2(x, 134, 42, 42), false, Color(0.86, 0.90, 0.87))
		_check(Vector2(x + 26, 166), 0.62)
		x += 72.0
	if price >= 0:
		var worth: String = Hud.money(price)
		var wide := _wide(worth, 32) + 28.0
		var tag := Rect2(WIDE - 20.0 - wide, 134, wide, 42)
		var look := StyleBoxFlat.new()
		look.bg_color = WARM if can else Color(0.17, 0.23, 0.21)
		look.set_corner_radius_all(13)
		draw_style_box(look, tag)
		draw_string(_font, Vector2(tag.position.x + 14.0, 166), worth, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color("2a2210") if can else COLD)
		if short():
			_draw_saved(Rect2(x, 146, tag.position.x - 16.0 - x, 18), price)

## How much of the price is there already.
func _draw_saved(at: Rect2, price: int) -> void:
	var look := StyleBoxFlat.new()
	look.set_corner_radius_all(9)
	look.bg_color = Color(0, 0, 0, 0.45)
	draw_style_box(look, at)
	var share: float = clampf(float(_rules.cents) / price, 0.0, 1.0)
	if share > 0.0:
		var part := look.duplicate() as StyleBoxFlat
		part.bg_color = Color("ffb45e")
		draw_style_box(part, Rect2(at.position, Vector2(maxf(18.0, at.size.x * share), at.size.y)))

func _check(at: Vector2, big: float) -> void:
	draw_polyline(PackedVector2Array([at, at + Vector2(13, 13) * big, at + Vector2(36, -14) * big]), DONE, 7.0 * big, true)

func _wide(words: String, px: int) -> float:
	return _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

func _write(at: Vector2, words: String, px: int, colour: Color) -> void:
	draw_string_outline(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0.05, 0.08, 0.06, 0.9))
	draw_string(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)
