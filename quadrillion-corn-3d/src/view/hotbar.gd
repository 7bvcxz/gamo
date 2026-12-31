extends Control
## The five tools in a row: which one is in the hand, which are the player's, which are not yet. A key's name for who has keys, a thumb's width for who
## has thumbs. In a QA run it says so, always.

var slots: Dictionary = {}                 # tool -> its place on the glass, for fingers
var keys: Array = []                       # what is written on the key of each
var _icons: Dictionary = {}
var _pop: Texture2D = preload("res://assets/icons/one_pop.svg")
var _lock: Texture2D = preload("res://assets/icons/lock.svg")
var _rules: RefCounted = null
var _side := 62.0
var _fingers := false
var _font: Font = ThemeDB.fallback_font
var _shown := 0                            # what is drawn, in one number; 0: something moves
var _had := -1                             # how many tools there were, and until when a new one is shown to be new
var _got_until := -1

func build(tools: Array) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for t: Dictionary in tools:
		var c := Control.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		slots[t["id"]] = c
		_icons[t["id"]] = load("res://assets/icons/%s.svg" % t["icon"])

## Between the thumbs on a wide glass, over them on an upright one.
func place(glass: Vector2, fingers: bool) -> void:
	_fingers = fingers
	_side = 84.0 if fingers else 62.0
	var gap := 8.0
	var wide := slots.size() * (_side + gap) - gap
	size = Vector2(wide, _side)
	position = Vector2((glass.x - wide) * 0.5, glass.y - _side - (484.0 if fingers and glass.y > glass.x else 16.0))
	var x := 0.0
	for id in slots:
		(slots[id] as Control).position = Vector2(x, 0)
		(slots[id] as Control).size = Vector2(_side, _side)
		x += _side + gap

## Drawn anew only when something of it is another (#270): the five plates in every tick were one of the 22 ms of a frame.
func show_tick(rules: RefCounted) -> void:
	_rules = rules
	var held: String = rules.held
	var moves: bool = _since("held", held) <= 15 or _since("got", held) <= 41 or (held in ["gun", "rocket"] and rules.tick <= rules.ready_at + 1) \
			or (rules.tick <= _got_until)
	if rules.tools.size() != _had:
		_had = rules.tools.size()
		_got_until = rules.tick + 41
		moves = true
	var now := hash([held, rules.tools, rules.gifts, rules.qa, _can_fire(rules) if held == "gun" else 0, rules.value("gun.shots") if held == "gun" else 0, size, position, _side, _fingers, keys, slots.keys().map(rules.usable)])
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
	var n := 0
	for id: String in slots:
		var box := Rect2((slots[id] as Control).position, Vector2(_side, _side))
		var active: bool = _rules.held == id
		var mine: bool = _rules.owns(id)
		var up := 1.0 + 0.18 * maxf(0.0, 1.0 - _since("held", id) / 14.0) + 0.35 * maxf(0.0, 1.0 - _since("got", id) / 40.0)
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color(0.09, 0.15, 0.11, 0.78) if mine or active else Color(0.09, 0.12, 0.10, 0.45)
		panel.set_corner_radius_all(12)
		panel.set_border_width_all(4 if active else 2)
		panel.border_color = Color("ffd23f") if active else (Color(0.62, 0.86, 0.49, 0.9) if mine else Color(1, 1, 1, 0.18))
		draw_style_box(panel, box)
		var side := _side * 0.70 * up
		var place_of := Rect2(box.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side)
		var may: bool = _rules.usable(id)
		draw_texture_rect(_icons[id], place_of, false, Color.WHITE if may else Color(0, 0, 0, 0.55))
		if not may:
			var small := _side * 0.36
			draw_texture_rect(_lock, Rect2(box.end - Vector2.ONE * (small + 4.0), Vector2.ONE * small), false)
		elif not mine:                                 # it can be held only because this is a QA run
			draw_circle(box.end - Vector2(12, 12), 7.0, Color("ff9a3c"))
		if not _fingers and n < keys.size():
			draw_string_outline(_font, box.position + Vector2(6, 18), keys[n], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Color(0.08, 0.10, 0.08, 0.9))
			draw_string(_font, box.position + Vector2(6, 18), keys[n], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		n += 1
	if _rules.held == "gun":                          # the shots until the next pause, over the slots: those there is a corn for are bright
		var full: int = _rules.value("gun.shots")
		var loads: bool = _rules.ready_at - _rules.tick > _rules.value("gun.cooldown_ticks")
		var there: float = _can_fire(_rules) if not loads else floorf(_can_fire(_rules) * (1.0 - float(_rules.ready_at - _rules.tick) / _rules.value("gun.load_ticks")))
		for i in full:
			var at := Vector2(size.x * 0.5 + (i - (full - 1) * 0.5) * 30.0 - 13.0, -40.0)
			draw_texture_rect(_pop, Rect2(at, Vector2(26, 26)), false, Color.WHITE if i < there else Color(0, 0, 0, 0.35))
	elif _rules.held == "rocket" and _rules.tick < _rules.ready_at:      # and how far the next rocket is
		var part: float = 1.0 - float(_rules.ready_at - _rules.tick) / _rules.value("rocket.cooldown_ticks")
		draw_rect(Rect2(size.x * 0.5 - 90, -26, 180, 10), Color(0, 0, 0, 0.4))
		draw_rect(Rect2(size.x * 0.5 - 90, -26, 180 * clampf(part, 0.0, 1.0), 10), Color("ffd23f"))
	if _rules.qa:
		var tag := Rect2(-64, _side * 0.5 - 19, 54, 38)
		var orange := StyleBoxFlat.new()
		orange.bg_color = Color("ff9a3c")
		orange.set_corner_radius_all(8)
		draw_style_box(orange, tag)
		draw_string(_font, tag.position + Vector2(8, 28), "QA", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("2a1a08"))
