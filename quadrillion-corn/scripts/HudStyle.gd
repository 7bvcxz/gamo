extends RefCounted
## One look for everything drawn in screen space. Adapted from Motorio's HudStyle
## (one function draws every panel; the numbers live here once) with a warm,
## FLAT palette taken from the reference HUD -- no gloss, no gradients, no glow.
##
## Units are game pixels of the 960x540 layout; the engine scales them. Nothing in
## here is ever multiplied by a screen size: responsive placement is the HUD's job
## (Hud.layout), and spacing/typography are tokens.

# --- Spacing -------------------------------------------------------------------
const MARGIN := 12.0            # screen edge to a panel
const PAD := 8.0                # panel edge to its content
const GAP := 6.0                # between two stacked panels
const RADIUS := 9
const BORDER := 2

# --- Typography (the engine's default font: ASCII only, no Hangul) --------------
const FONT_SMALL := 13
const FONT_NORMAL := 16
const FONT_TITLE := 20

# --- Colour (sampled from the reference: tools/art/spec.json "palette") ---------
const PANEL := Color("#f1e2c1")
const PANEL_EDGE := Color("#b58b52")
const PANEL_SHADOW := Color(0.25, 0.15, 0.05, 0.28)
const INK := Color("#4a3418")          # text on a panel
const INK_DIM := Color("#8a6a3e")
const TRACK := Color("#d9c49a")        # an empty bar
const FILL := Color("#5bb12f")         # progress / the green button
const FILL_EDGE := Color("#3f8a1e")
const BUTTON := Color("#5bb12f")
const BUTTON_OFF := Color("#b9ab8a")
const SCRIM := Color(0.10, 0.06, 0.02, 0.55)
const STICK_RING := Color(1.0, 1.0, 1.0, 0.30)
const STICK_KNOB_FILL := Color(1.0, 1.0, 1.0, 0.62)

static var _boxes: Dictionary = {}

enum { PANEL_BOX, BUTTON_BOX, BUTTON_OFF_BOX, CHIP_BOX, DANGER_BOX }


## The shapes, built once: a StyleBoxFlat already draws a rounded, bordered,
## shadowed rectangle with antialiased corners.
static func box(kind: int) -> StyleBoxFlat:
	if _boxes.has(kind):
		return _boxes[kind]
	var b := StyleBoxFlat.new()
	b.anti_aliasing = true
	b.set_corner_radius_all(RADIUS)
	b.set_border_width_all(BORDER)
	b.bg_color = PANEL
	b.border_color = PANEL_EDGE
	b.shadow_color = PANEL_SHADOW
	b.shadow_size = 3
	b.shadow_offset = Vector2(0.0, 2.0)
	match kind:
		BUTTON_BOX:
			b.bg_color = BUTTON
			b.border_color = FILL_EDGE
		BUTTON_OFF_BOX:
			b.bg_color = BUTTON_OFF
			b.border_color = PANEL_EDGE
		DANGER_BOX:
			b.bg_color = Color("#b3412f")
			b.border_color = Color("#7d2518")
		CHIP_BOX:
			b.set_corner_radius_all(RADIUS + 4)
			b.shadow_size = 2
	_boxes[kind] = b
	return b


static func draw_box(canvas: CanvasItem, rect: Rect2, kind: int = PANEL_BOX) -> void:
	canvas.draw_style_box(box(kind), rect)


## Text width at a size, so panels fit their content instead of a guess.
static func text_width(font: Font, text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


static func draw_text(canvas: CanvasItem, font: Font, at: Vector2, text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	canvas.draw_string(font, at, text, align, width, size, color)
