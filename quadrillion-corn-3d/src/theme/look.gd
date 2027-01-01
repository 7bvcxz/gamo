extends RefCounted
## What everything that is drawn or heard asks how it looks (#289): one dress is worn at a time (dress.gd), and whoever draws names what a thing is and not its
## colour or its file. Only src/theme/wardrobe.gd changes what is worn. No rule asks anything here.

const Dress := preload("res://src/theme/dress.gd")

static var now: Dress = null
static var _icons: Dictionary = {}         # name -> the one picture everybody holds: what is in it changes with the theme
static var _font: FontVariation = null
static var _theme: Theme = null

static func worn() -> Dress:
	if now == null:
		now = Dress.of(load(Dress.Profile.DEFAULT))
	return now

## Puts it on for whatever is made from here on. What everybody holds (the icons, the font, the look of buttons) changes only with `all`: until then a new
## world can be made behind the old one, and nothing on the glass knows of it.
static func wear(dress: Dress, all := true) -> void:
	now = dress
	if not all:
		return
	for name: String in _icons:
		(_icons[name] as AtlasTexture).atlas = dress.icon(name)
	if _font != null:
		_font.base_font = dress.font()
	if _theme != null:
		_dress_controls()

## A colour by its name (data/theme_slots.json).
static func c(name: StringName, alpha := 1.0) -> Color:
	return worn().colour(name, alpha)

## What a shape is painted with, by a name; `usual` is what the default's shapes say. The tone of what it is made of comes over it when it becomes a mesh.
static func paint(name: StringName, usual: Color) -> Color:
	var own: Variant = worn().paints.get(name)
	return usual if own == null else Color(own, usual.a)

static func number(name: StringName) -> float:
	return worn().numbers[name]

## A light, as the shaders add it up: its colour in light and not in sRGB, times how strong it is.
static func light(name: StringName) -> Vector3:
	var l := c(name).srgb_to_linear() * float(worn().numbers.get(name, 1.0))
	return Vector3(l.r, l.g, l.b)

## A material of one of the shaders of src/view, in this theme's light and air.
static func material(shader_name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = worn().shader(shader_name)
	in_the_air(m)
	return m

static func in_the_air(m: ShaderMaterial) -> void:
	for name: StringName in [&"air.sun", &"air.around", &"air.far", &"air.back"]:
		m.set_shader_parameter(String(name).replace(".", "_"), light(name))
	m.set_shader_parameter("air_thick", number(&"air.thick"))
	for name: StringName in worn().numbers:
		if String(name).begins_with("style."):
			m.set_shader_parameter(String(name).replace(".", "_"), worn().numbers[name])
	for name: StringName in [&"style.ink", &"style.glow"]:
		m.set_shader_parameter(String(name).replace(".", "_"), light(name))

## A shape of the game by its name. `usual` makes the default's (what it needs is bound to it). A theme that has one of its own gets `usual` to begin with, or
## to leave: static func house(usual: Callable, of: Array) -> RefCounted; `of` is what the shape depends on (how far it is seen from, how high). What it makes,
## it gives back as Shapes. The rules' walls stand where they stood, whatever it makes.
static func model(name: StringName, usual: Callable, of := []) -> RefCounted:
	if worn().made.has(name):
		return worn().profile.models.call(name, usual, of)
	return usual.call()

## The same for a shape that is made already.
static func shape(name: StringName, made: RefCounted, of := []) -> RefCounted:
	return model(name, func() -> RefCounted: return made, of) if worn().made.has(name) else made

static func picture(name: String) -> Texture:
	return worn().picture(name)

static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		var t := AtlasTexture.new()
		t.atlas = worn().icon(name)
		_icons[name] = t
	return _icons[name]

static func font() -> Font:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = worn().font()
	return _font

## What lies behind words and numbers. `kind` says what for, in case a theme draws it by itself.
static func plate(kind: StringName, fill: Color, round: float, wide := 0, line := Color.TRANSPARENT, shade := 0, drop := 0) -> StyleBox:
	if worn().profile.plates != null:
		var own: StyleBox = worn().profile.plates.call("plate", kind, fill, round, wide, line, shade, drop)
		if own != null:
			own.set_content_margin_all(wide)      # what stands on a plate stands where it does on the usual one, whose rim is `wide`
			return own
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.set_corner_radius_all(roundi(round * number(&"plate.round")))
	b.set_border_width_all(roundi(wide * number(&"plate.line")))
	b.border_color = line
	if shade > 0:
		b.shadow_color = c(&"glass.shade", 0.35)
		b.shadow_size = shade
		b.shadow_offset = Vector2(0, drop)
	return b

## What the engine's own buttons, sliders and labels look like: for the one Control all of the glass hangs on.
static func controls() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_dress_controls()
	return _theme

static func _dress_controls() -> void:
	_theme.clear()
	_theme.default_font = font()
	if worn().id == &"golden_harvest":
		return                                 # the engine's own, as ever
	_theme.set_color("font_color", "Label", c(&"text.main"))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_theme.set_color(state, "Button", c(&"text.main"))
	_theme.set_stylebox("normal", "Button", _button(&"button", c(&"glass.off")))
	_theme.set_stylebox("hover", "Button", _button(&"button", c(&"glass.off").lightened(0.10)))
	_theme.set_stylebox("pressed", "Button", _button(&"button", c(&"glass.node")))
	_theme.set_stylebox("focus", "Button", plate(&"focus", Color.TRANSPARENT, 8, 2, c(&"gold.main")))
	for side: Array in [["slider", &"glass.off"], ["grabber_area", &"gold.main"], ["grabber_area_highlight", &"gold.rim"]]:
		var groove := StyleBoxFlat.new()
		groove.bg_color = c(side[1])
		groove.set_corner_radius_all(4)
		groove.content_margin_top = 4
		groove.content_margin_bottom = 4
		_theme.set_stylebox(side[0], "HSlider", groove)

static func _button(kind: StringName, fill: Color) -> StyleBox:
	var b := plate(kind, fill, 8, 1, c(&"line.panel", 0.6))
	b.set_content_margin_all(6)
	return b

## What is written changes its colour: said to the label only when it is another.
## What a picture is multiplied by when it is to look put back. On the usual dark glass that is the colour of such words, a light one, and the picture grows
## dim. Where a theme writes dark on light plates the same colour would turn the picture black (#292's review): there it is let through thinly instead.
static func faded(name: StringName, thin := 0.5, a := 1.0) -> Color:
	var is_now := c(name, a)
	return is_now if is_now.get_luminance() > 0.35 else Color(1, 1, 1, thin)

## A colour that marks something (gold for what is pressed, for the way to the gate) beside the same thing unmarked, which is white. In a theme where the
## mark is white too (one without colours: #293's review) it is told by how bright it is instead.
static func marked(name: StringName, a := 1.0) -> Color:
	var is_now := c(name, a)
	return is_now if Vector3(1.0 - is_now.r, 1.0 - is_now.g, 1.0 - is_now.b).length() > 0.16 else Color(0.58, 0.58, 0.58, a)

## White pictures on the glass (the door, the two hands): as they are where words are light, and in the colour of words where plates are light.
static func inked() -> Color:
	var words := c(&"text.main")
	return Color.WHITE if words.get_luminance() > 0.5 else words

static func write(label: Control, colour: Color) -> void:
	if label.get_theme_color("font_color") != colour:
		label.add_theme_color_override("font_color", colour)
