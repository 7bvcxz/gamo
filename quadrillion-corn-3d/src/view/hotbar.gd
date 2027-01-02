extends Control
## The five tools in a row: which one is in the hand, which are the player's, which are not yet. A key's name for who has keys, a thumb's width for who
## has thumbs. In a QA run it says so, always.
##
## There are more tools than five (#296), and the row does not grow with them. Once the player can hold one that has no key of its own, two places come
## to its end and not before: the one such tool that was last in the hand ("spare"), and a little grid that opens the page of them all ("more").

const Look := preload("res://src/theme/look.gd")
var slots: Dictionary = {}                 # tool -> its place on the glass, for fingers
var keys: Array = []                       # what is written on the key of each
var spare: Control = null                  # the place of the tool without a key that was last held, and
var more: Control = null                   # of the grid that opens the page of all tools: both are there only when there is such a tool to hold
var spare_key := ""                        # what is written on their keys
var more_key := ""
var extras := 0                            # how many of the two are shown now
var _grid: Texture2D = Look.icon("tools")
var _glass := Vector2.ZERO
var _icons: Dictionary = {}
var _pop: Texture2D = Look.icon("one_pop")
var _lock: Texture2D = Look.icon("lock")
var _rules: RefCounted = null
var _side := 62.0
var _fingers := false
var _font: Font = Look.font()
var _shown := 0                            # what is drawn, in one number; 0: something moves
var _had := -1                             # how many tools there were, and until when a new one is shown to be new
var _got_until := -1

func build(tools: Array) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var quick: Array = tools.filter(func(t: Dictionary) -> bool: return t.has("key"))
	quick.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["key"]) < int(b["key"]))
	for t: Dictionary in quick:
		slots[t["id"]] = _place_for()
		_icons[t["id"]] = Look.icon(t["icon"])

signal grew                                # the two places at its end are there now: whoever keeps the thumbs' buttons hears it

## Whether one of the two places at the end is on the glass now.
func has_spare() -> bool:
	return spare != null and spare.visible

func has_more() -> bool:
	return more != null and more.visible

func _place_for() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c

func _icon(id: String) -> Texture2D:
	if not _icons.has(id):
		_icons[id] = Look.icon(_rules.tool(id)["icon"])
	return _icons[id]

## Between the thumbs on a wide glass, over them on an upright one.
func place(glass: Vector2, fingers: bool) -> void:
	_fingers = fingers
	_glass = glass
	_side = 84.0 if fingers else 62.0
	var gap := 8.0
	var wide := (slots.size() + extras) * (_side + gap) - gap
	size = Vector2(wide, _side)
	# on a narrow glass the longer row (#296) would lie on the two numbers in the corner: there it goes over them
	var over := 92.0 if not fingers and (glass.x - wide) * 0.5 < 178.0 else 16.0
	position = Vector2((glass.x - wide) * 0.5, glass.y - _side - (484.0 if fingers and glass.y > glass.x else over))
	var x := 0.0
	for id in slots:
		(slots[id] as Control).position = Vector2(x, 0)
		(slots[id] as Control).size = Vector2(_side, _side)
		x += _side + gap
	for c: Control in ([spare, more] if spare != null else []):
		c.position = Vector2(x, 0)
		c.size = Vector2(_side, _side)
		if c.visible:
			x += _side + gap

## Drawn anew only when something of it is another (#270): the five plates in every tick were one of the 22 ms of a frame.
func show_tick(rules: RefCounted) -> void:
	_rules = rules
	var held: String = rules.held
	var moves: bool = _since("held", held) <= 15 or _since("got", held) <= 41 or (held in ["gun", "rocket"] and rules.tick <= rules.ready_at + 1) or (held == "solar_lance" and rules.tick <= rules.lance_at + 1) \
			or (rules.tick <= _got_until)
	if rules.tools.size() != _had:
		_had = rules.tools.size()
		_got_until = rules.tick + 41
		moves = true
	var others: bool = rules.data["tools"].any(func(t: Dictionary) -> bool: return not t.has("key") and rules.usable(t["id"]))
	var shown: bool = rules.spare != "" and rules.usable(rules.spare)
	if (others or shown) and spare == null:             # made when there is first something for them: a farm of five tools has no node of theirs
		spare = _place_for()
		more = _place_for()
		spare.visible = false
		more.visible = false
		grew.emit()
	if spare != null and (others != more.visible or shown != spare.visible):       # the row is longer or shorter by a place: laid anew, in the middle as before
		more.visible = others
		spare.visible = shown
		extras = int(others) + int(shown)
		place(_glass, _fingers)
		moves = true
	var now := hash([rules.spare, spare_key, more_key, held, rules.tools, rules.gifts, rules.qa, _can_fire(rules) if held == "gun" else 0, rules.value("gun.shots") if held == "gun" else 0, size, position, _side, _fingers, keys, slots.keys().map(rules.usable)])
	if moves or now != _shown:
		_shown = 0 if moves else now
		queue_redraw()

## How many shots the gun has before it stops: until it has to be made ready again, or until the corn is gone (#282).
static func _can_fire(rules: RefCounted) -> int:
	return mini(rules.clip, rules.ammo + rules.corn)

## The age of the last news of a kind about a tool, in ticks.
func _since(kind: String, id: String) -> int:
	for i in range(_rules.news.size() - 1, maxi(-1, _rules.news.size() - 40), -1):
		var n: Dictionary = _rules.news[i]
		if String(n["kind"]) == kind and String(n["id"]) == id:
			return _rules.tick - int(n["tick"])
	return 1000

func _draw() -> void:
	if _rules == null:
		return
	# plates, pictures, locks and letters, each for all of the slots: drawn slot by slot the renderer changed over four times for each (#290)
	var at := {}
	for id: String in slots:
		at[id] = Rect2((slots[id] as Control).position, Vector2(_side, _side))
		var active: bool = _rules.held == id
		var mine: bool = _rules.owns(id)
		draw_style_box(Look.plate(&"slot_held" if active else &"slot", Look.c(&"glass.slot", 0.78) if mine or active else Look.c(&"glass.slot_off", 0.45), 12, 4 if active else 2,
			Look.c(&"gold.main") if active else (Look.c(&"good.slot", 0.9) if mine else Look.c(&"line.white", 0.18))), at[id])
	for id: String in slots:
		var up := 1.0 + 0.18 * maxf(0.0, 1.0 - _since("held", id) / 14.0) + 0.35 * maxf(0.0, 1.0 - _since("got", id) / 40.0)
		var side := _side * 0.70 * up
		draw_texture_rect(_icon(id), Rect2((at[id] as Rect2).get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color.WHITE if _rules.usable(id) else Look.faded(&"text.cannot", 0.4, 0.80))      # (a black shape was lost on a dark slot: #291's review)
	for id: String in slots:
		var small := _side * 0.36
		if not _rules.usable(id):
			draw_texture_rect(_lock, Rect2((at[id] as Rect2).end - Vector2.ONE * (small + 4.0), Vector2.ONE * small), false)
		elif not _rules.owns(id):                      # it can be held only because this is a QA run
			draw_circle((at[id] as Rect2).end - Vector2(12, 12), 7.0, Look.c(&"warn.main"))
	if not _fingers:
		for i in mini(slots.size(), keys.size()):
			draw_string_outline(_font, (at.values()[i] as Rect2).position + Vector2(6, 18), keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Look.c(&"edge.slot", 0.9))
		for i in mini(slots.size(), keys.size()):
			draw_string(_font, (at.values()[i] as Rect2).position + Vector2(6, 18), keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Look.c(&"text.main"))
	if has_spare():                                   # the one tool without a key of its own that was last in the hand
		var r := Rect2(spare.position, Vector2(_side, _side))
		var active: bool = _rules.held == _rules.spare
		draw_style_box(Look.plate(&"slot_held" if active else &"slot", Look.c(&"glass.slot", 0.78), 12, 4 if active else 2, Look.c(&"gold.main") if active else Look.c(&"good.slot", 0.9)), r)
		var up := 1.0 + 0.18 * maxf(0.0, 1.0 - _since("held", _rules.spare) / 14.0)
		draw_texture_rect(_icon(_rules.spare), Rect2(r.get_center() - Vector2.ONE * _side * 0.35 * up, Vector2.ONE * _side * 0.70 * up), false)
		if not _fingers and spare_key != "":
			draw_string_outline(_font, r.position + Vector2(6, 18), spare_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Look.c(&"edge.slot", 0.9))
			draw_string(_font, r.position + Vector2(6, 18), spare_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Look.c(&"text.main"))
	if has_more():                                    # and the way to all the others
		var r := Rect2(more.position, Vector2(_side, _side))
		draw_style_box(Look.plate(&"slot", Look.c(&"glass.slot", 0.6), 12, 2, Look.c(&"line.white", 0.3)), r)
		draw_texture_rect(_grid, Rect2(r.get_center() - Vector2.ONE * _side * 0.29, Vector2.ONE * _side * 0.58), false)
		if not _fingers and more_key != "":
			draw_string_outline(_font, r.position + Vector2(6, 18), more_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Look.c(&"edge.slot", 0.9))
			draw_string(_font, r.position + Vector2(6, 18), more_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Look.c(&"text.main"))
	if _rules.held == "gun":                          # the shots until the next pause, over the slots: those there is a corn for are bright
		var full: int = _rules.value("gun.shots")
		var loads: bool = _rules.ready_at - _rules.tick > _rules.value("gun.cooldown_ticks")
		var there: float = _can_fire(_rules) if not loads else floorf(_can_fire(_rules) * (1.0 - float(_rules.ready_at - _rules.tick) / _rules.value("gun.load_ticks")))
		for i in full:
			var shot := Vector2(size.x * 0.5 + (i - (full - 1) * 0.5) * 30.0 - 13.0, -40.0)
			draw_texture_rect(_pop, Rect2(shot, Vector2(26, 26)), false, Color.WHITE if i < there else Look.c(&"glass.shade", 0.35))
	elif _rules.held == "solar_lance" and _rules.tick < _rules.lance_at:      # how far the lance's light is: the same bar as the rocket's, over ten seconds (#297)
		var part: float = 1.0 - float(_rules.lance_at - _rules.tick) / _rules.value("solar_lance.cooldown_ticks")
		draw_rect(Rect2(size.x * 0.5 - 90, -26, 180, 10), Look.c(&"glass.shade", 0.4))
		draw_rect(Rect2(size.x * 0.5 - 90, -26, 180 * clampf(part, 0.0, 1.0), 10), Look.c(&"gold.main"))
	elif _rules.held == "rocket" and _rules.tick < _rules.ready_at:      # and how far the next rocket is
		var part: float = 1.0 - float(_rules.ready_at - _rules.tick) / _rules.value("rocket.cooldown_ticks")
		draw_rect(Rect2(size.x * 0.5 - 90, -26, 180, 10), Look.c(&"glass.shade", 0.4))
		draw_rect(Rect2(size.x * 0.5 - 90, -26, 180 * clampf(part, 0.0, 1.0), 10), Look.c(&"gold.main"))
	if _rules.qa:
		var tag := Rect2(-64, _side * 0.5 - 19, 54, 38)
		draw_style_box(Look.plate(&"qa", Look.c(&"warn.main"), 8), tag)
		draw_string(_font, tag.position + Vector2(8, 28), "QA", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Look.c(&"warn.ink"))
