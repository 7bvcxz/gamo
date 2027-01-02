extends Control
## Every tool there is, on one page (#296): Q, or the little grid at the end of the row of tools. The row on the glass has five places and one to spare,
## and there will be nineteen tools; this is where the others are taken from. What the player has comes first and is bright, and a press takes it into
## the hand at once and shuts the page. What they do not have is there too, dim, with a lock and the price that stands on its stand in the house:
## nothing is bought here, and nothing is given. It says no more than that, in pictures and a number.
##
## A mouse or a finger presses a tool. Keys: the keys of walking or the arrows go from one to the next, the key that strikes (or Enter) takes it, the
## five keys of the five first tools take theirs as they always do, the wheel goes through those that can be held. The world goes on behind it.

const Look := preload("res://src/theme/look.gd")
signal picked(id: String)
signal closed
signal refused(id: String)                 # a press on one that is not the player's: for the ear

const MOST_ACROSS := 7                     # in a row: nineteen are three rows on a glass that lies, and never so small that a thumb misses one
var cells: Dictionary = {}                 # tool -> where it is on the glass now (for fingers, and for a test)
var order: Array = []                      # the tools as they lie on the page: the player's first
var at := ""                               # the one the keys are on
var keys: Dictionary = {}                  # tool -> what is written on its key, for those that have one
var _tools: Array = []
var _icons: Dictionary = {}
var _lock: Texture2D = Look.icon("lock")
var _rules: RefCounted = null
var _font: Font = Look.font()
var _fingers := false
var _side := 96.0
var _shown := 0
var _no := ""                              # the one that was pressed and is not the player's, and
var _no_at := -1000                        # when: it shakes its head for a moment
var _close: Button = null

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP              # nothing under it hears a click
	visible = false
	_close = Button.new()
	_close.icon = Look.icon("close")
	_close.expand_icon = true
	_close.flat = true
	_close.focus_mode = Control.FOCUS_NONE
	_close.custom_minimum_size = Vector2(64, 64)
	_close.size = Vector2(64, 64)
	_close.pressed.connect(func() -> void: closed.emit())
	add_child(_close)
	resized.connect(_lay)

## The tools of this farm's data: all that can be had. Called when a farm begins, for a test may give it more of them than the game has.
func begin(rules: RefCounted) -> void:
	_rules = rules
	_tools = rules.data["tools"]
	_icons = {}
	for t: Dictionary in _tools:
		_icons[t["id"]] = Look.icon(t["icon"])
	_shown = 0

func for_fingers(yes: bool) -> void:
	_fingers = yes
	_lay()

func open() -> void:
	visible = true
	_sort()
	at = _rules.held if order.has(_rules.held) else (order[0] if not order.is_empty() else "")
	_lay()
	show_now()

## What the player has first, each kind in the order of the data (which is the order of the keys and of the house).
func _sort() -> void:
	var mine: Array = []
	var not_mine: Array = []
	for t: Dictionary in _tools:
		(mine if _rules.usable(t["id"]) else not_mine).append(t["id"])
	order = mine + not_mine

func across() -> int:
	return clampi(ceili(order.size() / 3.0), mini(5, maxi(1, order.size())), MOST_ACROSS)

func _lay() -> void:
	if _rules == null or order.is_empty():
		return
	var n := across()
	var rows := ceili(order.size() / float(n))
	var gap := 12.0
	_side = clampf(minf((size.x - 120.0 - (n - 1) * gap) / n, (size.y - 150.0 - (rows - 1) * gap) / rows), 56.0, 116.0 if _fingers else 104.0)
	var wide := n * _side + (n - 1) * gap
	var high := rows * _side + (rows - 1) * gap
	var from := Vector2((size.x - wide) * 0.5, (size.y - high) * 0.5)
	cells = {}
	for i in order.size():
		cells[order[i]] = Rect2(from + Vector2(i % n, i / n) * (_side + gap), Vector2(_side, _side))
	_close.position = Vector2(size.x - 84.0, 20.0)
	_shown = 0
	queue_redraw()

## Drawn anew only when something of it is another.
func show_now() -> void:
	if not visible or _rules == null:
		return
	var shakes: bool = _rules.tick - _no_at < 24
	var now := hash([_rules.held, _rules.tools, _rules.qa, at, size, _side, _rules.cents / 100, keys, _fingers])
	if shakes or now != _shown:
		_shown = 0 if shakes else now
		queue_redraw()

func _draw() -> void:
	if _rules == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Look.c(&"glass.shade", 0.62))
	for id: String in order:
		var r: Rect2 = cells[id]
		var mine: bool = _rules.usable(id)
		var held: bool = _rules.held == id
		if id == _no and _rules.tick - _no_at < 24:
			r.position.x += sin((_rules.tick - _no_at) * 1.3) * 5.0 * (1.0 - (_rules.tick - _no_at) / 24.0)
		draw_style_box(Look.plate(&"slot_held" if held else &"slot", Look.c(&"glass.slot", 0.86) if mine else Look.c(&"glass.slot_off", 0.55), 14, 4 if held else 2,
			Look.c(&"gold.main") if held else (Look.c(&"good.slot", 0.9) if mine else Look.c(&"line.white", 0.18))), r)
		if id == at and not _fingers:              # where the keys are: a second line, inside the first
			draw_style_box(Look.plate(&"slot", Color.TRANSPARENT, 10, 2, Look.c(&"text.main", 0.9)), r.grow(-6.0))
		var side := _side * (0.62 if mine else 0.52)
		draw_texture_rect(_icons[id], Rect2(r.get_center() - Vector2(side * 0.5, side * (0.5 if mine else 0.62)), Vector2.ONE * side), false, Color.WHITE if mine else Look.faded(&"text.cannot", 0.4, 0.80))
		if not mine:
			var small := _side * 0.26
			draw_texture_rect(_lock, Rect2(r.position + Vector2(6, 6), Vector2.ONE * small), false)
			var price := "$%s" % _thousands(int(_rules.tool(id)["cents"]) / 100)
			var tall := int(clampf(_side * 0.19, 13.0, 20.0))
			var can: bool = _rules.free_tools() or _rules.cents >= int(_rules.tool(id)["cents"])
			draw_string_outline(_font, Vector2(r.position.x, r.end.y - 9.0), price, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, tall, 5, Look.c(&"edge.slot", 0.9))
			draw_string(_font, Vector2(r.position.x, r.end.y - 9.0), price, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, tall, Look.c(&"gold.main") if can else Look.c(&"text.cannot"))
		elif not _rules.owns(id):                      # it can be held only because this is a QA run
			draw_circle(r.end - Vector2(12, 12), 7.0, Look.c(&"warn.main"))
		if keys.has(id) and not _fingers:
			draw_string_outline(_font, r.position + Vector2(r.size.x - 26.0, 22.0), keys[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Look.c(&"edge.slot", 0.9))
			draw_string(_font, r.position + Vector2(r.size.x - 26.0, 22.0), keys[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Look.c(&"text.main"))

static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in s.length():
		out += s[i]
		if (s.length() - i - 1) % 3 == 0 and i < s.length() - 1:
			out += ","
	return out

## A press on the page. On a tool of the player's: it is taken. On another: it shakes its head. Beside them all: the page goes.
func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or press.button_index != MOUSE_BUTTON_LEFT or press.pressed:
		return                                     # taken when it is let go, as every button is: a finger that lands on it while it opens takes nothing
	accept_event()
	take(under(press.position))

func under(where: Vector2) -> String:
	for id: String in cells:
		if (cells[id] as Rect2).has_point(where):
			return id
	return ""

## What a press on this tool does; "" is a press beside them all.
func take(id: String) -> void:
	if id == "":
		closed.emit()
	elif _rules.usable(id):
		picked.emit(id)
	else:
		_no = id
		_no_at = _rules.tick
		refused.emit(id)
		queue_redraw()

## A key on the page: true when it was for the page.
func walk(event: InputEvent) -> bool:
	if not visible or order.is_empty():
		return false
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_step(-1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1, true)
		return true
	var n := across()
	for way: Array in [["move_left", "ui_left", -1], ["move_right", "ui_right", 1], ["move_forward", "ui_up", -n], ["move_back", "ui_down", n]]:
		if event.is_action_pressed(way[0], true) or event.is_action_pressed(way[1], true):
			_step(way[2], false)
			return true
	if event.is_action_pressed("harvest") or event.is_action_pressed("ui_accept"):
		take(at)
		return true
	return false

## The keys go to the next one: along the row and no farther than the page has tools. The wheel goes through those that can be held only, round and round.
func _step(by: int, only_mine: bool) -> void:
	var i := maxi(0, order.find(at))
	if only_mine:
		var mine: Array = order.filter(_rules.usable)
		if mine.is_empty():
			return
		at = mine[posmod(maxi(0, mine.find(at)) + by, mine.size())]
	elif i + by >= 0 and i + by < order.size():
		at = order[i + by]
	queue_redraw()
