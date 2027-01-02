extends Control
## The game stands: go on, how fast the head turns, and the keys. Pictures and the names of keys, no sentences.

const Look := preload("res://src/theme/look.gd")
signal go_on
signal changed
signal qa_wanted
signal again_wanted
signal title_wanted                         # out of the game, to the title: main.gd saves first
signal themes_wanted                        # the page of the nine themes (lab.gd, #290)

const AGAIN_AFTER := 3.0                    # seconds that the seedling is held down before the farm begins anew: nobody does that by mistake

const ROWS := [["move_forward", "jump"], ["move_left", "harvest"], ["move_back", "upgrade"], ["move_right", "look_up"], ["map", "look_left"], ["robot", "look_down"], ["sprint", "look_right"], ["tools", "tool_spare"], ["", ""]]
var settings: RefCounted = null
var asks := ""                              # the action whose key the next key press will be
var slider: HSlider = null                  # how fast the head turns
var loud: HSlider = null                    # how loud the sounds are,
var music_loud: HSlider = null              # and the music, each with its own button to silence it (#276)
const WALKS := ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"]
var _shade: ColorRect = null
var _play: Button = null
var _keys: Dictionary = {}                  # action -> its button
var _grid: Control = null
var _again: Button = null                   # a new farm
var _out: Button = null                     # to the title
var _held := 0.0                            # how long it has been held down
var _swap: Button = null
var _speed: TextureRect = null
var _sound: Button = null
var _music: Button = null
var _buzz: Button = null                    # a phone shakes at a blow, or it does not
var _sway: Button = null                    # the picture shakes and dips with what happens, or it keeps still
var _qa: Button = null                      # only in builds under test: into the QA run and back
var themes: Button = null                   # how it all looks and sounds: the picture of what is worn, and into the page of the others
var _draws := Callable()                    # (its button, the place on it): draws the theme that is worn (lab.gd)
const FOR_FINGERS := 96.0                   # how large a button is on a phone, of 720 units: 48 of its own at the least. A pointer needs less

func build(of: RefCounted) -> void:
	settings = of
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("dressed")
	_shade = ColorRect.new()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 20)
	middle.add_child(all)
	var top := _line(all)
	themes = Button.new()
	themes.flat = true
	themes.custom_minimum_size = Vector2(200, 112)
	themes.draw.connect(_draw_themes)
	themes.pressed.connect(func() -> void: themes_wanted.emit())
	var other_side := Control.new()         # the button that goes on stays in the middle
	other_side.custom_minimum_size = themes.custom_minimum_size
	other_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(other_side)
	_play = _button("play", 112)
	_play.pressed.connect(func() -> void: go_on.emit())
	top.add_child(_play)
	top.add_child(themes)
	var line := _line(all)
	_speed = _icon("look", 56, line)
	slider = _slider(line, -1.0, _slide)    # as many times faster to the right as slower to the left
	_play.focus_neighbor_bottom = _play.get_path_to(slider)      # down is the row below, and not whatever button lies nearest under the middle
	slider.focus_neighbor_top = slider.get_path_to(_play)
	_sway = _button("sway", 64)
	_sway.pressed.connect(_change_sway)
	line.add_child(_sway)
	_qa = Button.new()
	_qa.text = "QA"
	_qa.custom_minimum_size = Vector2(72, 56)
	_qa.add_theme_font_size_override("font_size", 26)
	_qa.pressed.connect(func() -> void: qa_wanted.emit())
	_qa.visible = false
	line.add_child(_qa)
	_again = _button("again", 64)
	_again.draw.connect(_draw_held)
	line.add_child(_again)
	_out = _button("door", 64)
	_out.pressed.connect(func() -> void: title_wanted.emit())
	line.add_child(_out)
	line = _line(all)
	_sound = _button("sound", 64)
	_sound.pressed.connect(_change_sound)
	line.add_child(_sound)
	loud = _slider(line, 0.0, _louder, 176.0)
	_music = _button("music", 64)
	_music.pressed.connect(_change_music)
	line.add_child(_music)
	music_loud = _slider(line, 0.0, _more_music, 176.0)
	_buzz = _button("buzz", 64)
	_buzz.pressed.connect(_change_buzz)
	line.add_child(_buzz)
	_grid = VBoxContainer.new()
	_grid.add_theme_constant_override("separation", 4)
	all.add_child(_grid)
	for row: Array in ROWS:
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 40)
		_grid.add_child(h)
		for action: String in row:
			_key_row(action, h)
	dress()

## Another theme is worn, perhaps while this page is open.
func dress() -> void:
	_shade.color = Look.c(&"glass.pause", 0.62)
	show_now()

func _line(parent: Node) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 18)
	parent.add_child(line)
	return line

func _slider(parent: Node, least: float, slides: Callable, wide := 270.0) -> HSlider:
	var s := HSlider.new()
	s.custom_minimum_size = Vector2(wide, 56)          # with every button beside it the row stays on an upright glass, 720 wide
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.min_value = least
	s.max_value = 1.0
	s.step = 0.05
	s.value_changed.connect(slides)
	parent.add_child(s)
	return s

func _icon(id: String, side: float, parent: Node) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Look.icon(id)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(side, side)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

func _button(id: String, side: float) -> Button:
	var b := Button.new()
	b.icon = Look.icon(id)
	b.expand_icon = true
	b.flat = true
	b.custom_minimum_size = Vector2(side, side)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return b

const PICTURE := {"move_forward": ["walk", 0.0], "move_left": ["walk", -90.0], "move_back": ["walk", 180.0], "move_right": ["walk", 90.0], "jump": ["jump", 0.0], "sprint": ["run", 0.0], "harvest": ["hand", 0.0], "upgrade": ["up", 0.0], "map": ["map", 0.0], "robot": ["robot", 0.0], "tools": ["tools", 0.0], "tool_spare": ["hand", 0.0],
	"look_up": ["eye", 0.0], "look_left": ["eye", -90.0], "look_down": ["eye", 180.0], "look_right": ["eye", 90.0]}

func _key_row(action: String, parent: Node) -> void:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(230, 46)
	h.add_theme_constant_override("separation", 14)
	parent.add_child(h)
	if action == "":
		if _swap == null:                   # the empty places at the end of the walking keys: walking and looking change hands
			_swap = _button("swap", 46)
			_swap.pressed.connect(_swap_hands)
			h.alignment = BoxContainer.ALIGNMENT_CENTER
			h.add_child(_swap)
		return
	var place := Control.new()              # a container puts the turn of its children back to none: a place that draws its picture turned is left as it is
	place.custom_minimum_size = Vector2(44, 44)
	place.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(place)
	var picture: Texture2D = Look.icon(PICTURE[action][0])
	place.draw.connect(func() -> void:
		place.draw_set_transform(Vector2(22, 22), deg_to_rad(PICTURE[action][1]))
		place.draw_texture_rect(picture, Rect2(-22, -22, 44, 44), false))
	var b := Button.new()
	b.custom_minimum_size = Vector2(150, 46)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(_ask.bind(action))
	h.add_child(b)
	_keys[action] = b

func _ask(action: String) -> void:
	asks = "" if asks == action else action
	show_now()

func _process(delta: float) -> void:
	if _again == null:
		return
	var was := _held
	_held = _held + delta if _again.button_pressed and is_visible_in_tree() else 0.0
	if _held != was:
		_again.queue_redraw()
	if _held >= AGAIN_AFTER:
		_held = -INF                        # once for one press
		again_wanted.emit()

## What is worn, small, with the palette on it: another look is behind it.
func _draw_themes() -> void:
	var at := Rect2(Vector2(5, 5), themes.size - Vector2(10, 10))
	var rim := Look.c(&"text.main") if themes.has_focus() or themes.is_hovered() else Look.c(&"title.rim")
	if _draws.is_valid():
		_draws.call(themes, at)
	themes.draw_rect(at, rim, false, 5.0)
	themes.draw_texture_rect(Look.icon("theme"), Rect2(at.end - Vector2(66, 66), Vector2(60, 60)), false)

func shows(draws: Callable) -> void:
	_draws = draws
	themes.queue_redraw()

func _draw_held() -> void:
	if _held > 0.0:
		_again.draw_arc(_again.size * 0.5, _again.size.x * 0.56, -PI * 0.5, -PI * 0.5 + TAU * minf(1.0, _held / AGAIN_AFTER), 40, Look.c(&"warn.held"), 7.0, true)

func _slide(v: float) -> void:
	settings.look = clampf(pow(settings.LOOK_MOST, v), settings.LOOK_LEAST, settings.LOOK_MOST)
	changed.emit()

## All the way to the left is no sound, and any other place is sound again.
func _louder(v: float) -> void:
	settings.sound = v > 0.0
	settings.loud = v
	show_now()
	changed.emit()

func _change_sound() -> void:
	settings.sound = not settings.sound
	if settings.sound and settings.loud == 0.0:
		settings.loud = 0.5
	show_now()
	changed.emit()

func _more_music(v: float) -> void:
	settings.music = v > 0.0
	settings.music_loud = v
	show_now()
	changed.emit()

func _change_music() -> void:
	settings.music = not settings.music
	if settings.music and settings.music_loud == 0.0:
		settings.music_loud = 0.5
	show_now()
	changed.emit()

func _change_buzz() -> void:
	settings.buzz = not settings.buzz
	show_now()
	changed.emit()

func _change_sway() -> void:
	settings.calm = not settings.calm
	show_now()
	changed.emit()

func _swap_hands() -> void:
	settings.swapped = not settings.swapped
	show_now()
	changed.emit()

## A key while an action waits for one. True when it was taken: Escape gives up, and so does a hand that presses anything else on the glass.
func take(event: InputEvent) -> bool:
	var press := event as InputEventMouseButton
	if asks != "" and press != null and press.pressed and not _on(_keys[asks], press.position):
		asks = ""
		show_now()
	var key := event as InputEventKey
	if asks == "" or key == null or not key.pressed or key.echo:
		return false
	if key.physical_keycode != KEY_ESCAPE:
		settings.bind(asks, key.physical_keycode)
		changed.emit()
	asks = ""
	show_now()
	return true

## Whether a place on the glass is on one of its buttons, however the picture lies: on a phone held upright it is turned (#256).
func _on(b: Control, at: Vector2) -> bool:
	return Rect2(Vector2.ZERO, b.size).has_point(b.get_global_transform_with_canvas().affine_inverse() * at)

## Who has only keys: with nothing in the focus an arrow or Tab goes nowhere. The first one takes it to the button that goes on, and from there the
## engine walks from one to the next; Enter and Space press, left and right move a slider.
func walk(event: InputEvent) -> bool:
	if get_viewport().gui_get_focus_owner() != null or not WALKS.any(func(a: String) -> bool: return event.is_action_pressed(a)):
		return false
	_play.grab_focus()
	return true

func show_now() -> void:
	slider.set_value_no_signal(log(settings.look) / log(settings.LOOK_MOST))
	_sound.icon = Look.icon(("sound" if settings.sound else "mute"))
	loud.set_value_no_signal(settings.loud if settings.sound else 0.0)
	_music.icon = Look.icon(("music" if settings.music else "no_music"))
	music_loud.set_value_no_signal(settings.music_loud if settings.music else 0.0)
	_buzz.modulate = Color.WHITE if settings.buzz else Color(1, 1, 1, 0.35)
	_sway.modulate = Color(1, 1, 1, 0.35) if settings.calm else Color.WHITE
	if Look.marked(&"gold.main") == Look.c(&"gold.main"):
		_swap.modulate = Look.c(&"gold.main") if settings.swapped else Look.inked()
	else:                                    # a theme without colours: on is the whole picture, off a pale one (the other way round it read as off, #294's review)
		_swap.modulate = Look.inked() if settings.swapped else Color(Look.inked(), 0.4)
	_out.modulate = Look.inked()
	for a in _keys:
		(_keys[a] as Button).text = "…" if asks == a else settings.name_of(settings.keys[a])

func show_qa(may: bool, on: bool) -> void:
	_qa.visible = may
	_qa.modulate = Look.c(&"warn.main") if on else Color.WHITE

## Over the title these are the settings and no more: there is no farm to begin anew and none to leave.
func over_title(yes: bool) -> void:
	_again.visible = not yes
	_out.visible = not yes

## The keys are for who has a keyboard.
func for_fingers(yes: bool) -> void:
	_grid.visible = not yes
	_buzz.visible = yes
	for b: Button in [_sway, _again, _out, _sound, _music, _buzz]:
		b.custom_minimum_size = Vector2.ONE * (FOR_FINGERS if yes else 64.0)
	for s: HSlider in [slider, loud, music_loud]:
		s.custom_minimum_size.y = FOR_FINGERS if yes else 56.0
	slider.custom_minimum_size.x = 200.0 if yes else 270.0      # the row still fits on an upright glass, 720 wide
	_speed.texture = Look.icon(("eye" if yes else "look"))
