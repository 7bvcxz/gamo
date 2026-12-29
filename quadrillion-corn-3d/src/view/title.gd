extends Control
## The first thing after the game is opened or the page is loaded again: the farm from above, the name, and one large button. Play on a farm that is
## new, Continue on one that was saved. Small beside it: the settings (the pause screen's own) and, where there is a farm, a new one, for which the
## button has to be held as on the pause screen. Nothing of the game goes on behind it, and nothing is saved from it.

signal play_wanted                         # the large button, or Enter
signal settings_wanted
signal again_wanted                        # the small one, held to its end

const Words := preload("res://src/words.gd")
const AGAIN_AFTER := 3.0                   # seconds, as on the pause screen
const GOLD := Color("ffd23f")

var play: Button = null
var gear: Button = null
var again: Button = null
var saved := false                         # there is a farm to go on with
var by_touch := false                      # the large button was pressed by a finger: main.gd shows the thumbs' buttons then
var _font: Font = ThemeDB.fallback_font
var _held := 0.0
var _since := 0.0

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP          # no click falls through to the world behind
	play = Button.new()
	play.flat = true
	play.focus_mode = Control.FOCUS_NONE
	play.draw.connect(_draw_play)
	play.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenTouch or (e is InputEventMouseButton and e.device == InputEvent.DEVICE_ID_EMULATION):
			by_touch = true)
	play.pressed.connect(func() -> void: play_wanted.emit())
	add_child(play)
	gear = _small("gear")
	gear.pressed.connect(func() -> void: settings_wanted.emit())
	again = _small("again")
	var pale := StyleBoxFlat.new()                    # its picture is dark: a pale plate
	pale.bg_color = Color(1.0, 0.96, 0.84, 0.78)
	pale.set_corner_radius_all(38)
	pale.set_content_margin_all(12)
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		again.add_theme_stylebox_override(state, pale)
	again.draw.connect(func() -> void:
		if _held > 0.0:
			again.draw_arc(again.size * 0.5, again.size.x * 0.56, -PI * 0.5, -PI * 0.5 + TAU * minf(1.0, _held / AGAIN_AFTER), 40, Color("ff7a5c"), 7.0, true))
	resized.connect(place)
	place()

func _small(icon: String) -> Button:
	var b := Button.new()
	b.icon = load("res://assets/icons/%s.svg" % icon)
	b.expand_icon = true
	b.focus_mode = Control.FOCUS_NONE
	b.size = Vector2(76, 76)
	var plate := StyleBoxFlat.new()                   # a dark round plate: the picture behind is bright in places and dark in others
	plate.bg_color = Color(0.07, 0.10, 0.08, 0.62)
	plate.set_corner_radius_all(38)
	plate.set_content_margin_all(12)
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, plate)
	add_child(b)
	return b

## Where everything is, on a glass of any shape: the name in the upper third, the large button under the middle, the small ones in the lower corners.
func place() -> void:
	var wide: float = minf(size.x - 80.0, 440.0)
	play.size = Vector2(wide, 108.0)
	play.position = Vector2((size.x - wide) * 0.5, size.y * 0.66 - 54.0)
	gear.position = Vector2(size.x - 76.0 - 28.0, size.y - 76.0 - 28.0)
	again.position = Vector2(28.0, size.y - 76.0 - 28.0)
	again.visible = saved
	queue_redraw()

func begin(has_save: bool) -> void:
	saved = has_save
	by_touch = false
	_held = 0.0
	_since = 0.0
	visible = true
	place()

func _process(delta: float) -> void:
	if not visible:
		return
	_since += delta
	var was := _held
	_held = _held + delta if again.visible and again.button_pressed else 0.0
	if _held != was:
		again.queue_redraw()
	if _held >= AGAIN_AFTER:
		_held = -INF                        # once for one press
		again_wanted.emit()
	play.queue_redraw()

func words() -> String:
	return Words.say("continue" if saved else "play")

func _draw_play() -> void:
	var box := StyleBoxFlat.new()
	var down: bool = play.button_pressed
	box.bg_color = Color("f2b632") if not down else Color("d99a1c")
	box.set_corner_radius_all(30)
	box.set_border_width_all(5)
	box.border_color = Color("5a3a0c")
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 10
	box.shadow_offset = Vector2(0, 6)
	var breathe := 1.0 + 0.025 * sin(_since * 3.2)
	play.draw_set_transform(play.size * 0.5, 0.0, Vector2.ONE * (0.97 if down else breathe))
	play.draw_style_box(box, Rect2(-play.size * 0.5, play.size))
	var say := words()
	var px := 52
	var w := _font.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var icon: Texture2D = load("res://assets/icons/play.svg")
	var all := w + 64.0
	play.draw_texture_rect(icon, Rect2(-all * 0.5, -26, 52, 52), false, Color("3a2508"))
	play.draw_string(_font, Vector2(-all * 0.5 + 64.0, 19), say, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("3a2508"))
	play.draw_set_transform(Vector2.ZERO)

## The name: two lines, large, gold with a dark edge, and a cob beside it.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.07, 0.03, 0.16))
	draw_rect(Rect2(0, size.y * 0.5, size.x, size.y * 0.5), Color(0.04, 0.07, 0.03, 0.14))
	var big: float = clampf(size.x / 6.4, 64.0, 132.0)
	var mid := Vector2(size.x * 0.5, size.y * 0.26)
	var lines := ["Quadrillion", "Corn"]
	for i in lines.size():
		var px := int(big * (1.0 if i == 0 else 1.25))
		var w := _font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at := mid + Vector2(-w * 0.5, (i - 0.2) * big * 1.08)
		draw_string_outline(_font, at + Vector2(0, 6), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, int(big * 0.22), Color(0.16, 0.09, 0.02, 0.55))
		draw_string_outline(_font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, int(big * 0.2), Color("4a2c08"))
		draw_string(_font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, GOLD if i == 1 else Color("fff3c4"))
	var cob: Texture2D = load("res://assets/icons/corn.svg")
	var side := big * 1.25
	var corn_w := _font.get_string_size("Corn", HORIZONTAL_ALIGNMENT_LEFT, -1, int(big * 1.25)).x
	draw_texture_rect(cob, Rect2(mid + Vector2(corn_w * 0.5 + 10.0, big * 0.02), Vector2(side, side)), false)
