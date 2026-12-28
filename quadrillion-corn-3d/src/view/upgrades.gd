extends Control
## What money makes better. For now only its frame: the hand it begins with, and the way back. The tree grows in it in Step 05.

signal closed

var _money: Label = null

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.07, 0.13, 0.10, 0.80)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var root := TextureRect.new()
	root.texture = load("res://assets/icons/hand.svg")
	root.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	root.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	root.size = Vector2(140, 140)
	root.position -= Vector2(70, 70)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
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
	visible = false
