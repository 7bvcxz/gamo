extends SceneTree
## Step 12 delta-3: the runner's held-control check (GamoStudioRunner.held_controls_in) on real nodes driven by
## real input: a TouchScreenButton held by a touch, a push button held by a mouse press, a pressed toggle (a
## value, not a hold), and a tree larger than the walk's limit (fail closed). Prints one HELD_RESULT line.
## Everything sits inside the headless root window (64 x 64 px): outside it the mouse can hover nothing.
const Runner := preload("res://runner.gd")

var frames := 0
var scene: Node2D
var out := {}

func _initialize() -> void:
	scene = Node2D.new()
	scene.name = "Scene"
	root.add_child(scene)
	var tsb := TouchScreenButton.new()
	tsb.name = "TouchDash"
	var shape := RectangleShape2D.new()
	shape.size = Vector2(12, 12)
	tsb.shape = shape
	tsb.position = Vector2(48, 48)
	scene.add_child(tsb)
	var layer := CanvasLayer.new()
	scene.add_child(layer)
	var hold := Button.new()
	hold.name = "HoldButton"
	hold.position = Vector2(4, 4)
	hold.size = Vector2(24, 24)
	layer.add_child(hold)
	var toggle := Button.new()
	toggle.name = "Toggle"
	toggle.toggle_mode = true
	toggle.button_pressed = true
	toggle.position = Vector2(4, 34)
	toggle.size = Vector2(20, 20)
	layer.add_child(toggle)
	# a HUD outside the scene, as a game's autoload is (Step 12 delta-4): a touch-screen button held by finger 1
	var hud := CanvasLayer.new()
	hud.name = "AutoloadHud"
	root.add_child(hud)
	var hud_touch := TouchScreenButton.new()
	hud_touch.name = "HudTouch"
	var hs := RectangleShape2D.new()
	hs.size = Vector2(10, 10)
	hud_touch.shape = hs
	hud_touch.position = Vector2(56, 8)
	hud.add_child(hud_touch)

func _touch(pressed: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = pressed
	t.position = Vector2(48, 48)
	root.push_input(t)
	var h := InputEventScreenTouch.new()
	h.index = 1
	h.pressed = pressed
	h.position = Vector2(56, 8)
	root.push_input(h)

func _hover() -> void:
	# a real mouse moves onto the button before it presses: a button starts a press only while hovered, and the
	# hover is taken when the frame's mouse-over is updated, so the move comes a frame before the press
	var mv := InputEventMouseMotion.new()
	mv.position = Vector2(12, 12)
	mv.global_position = mv.position
	root.push_input(mv)

func _mouse(pressed: bool) -> void:
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_LEFT
	m.pressed = pressed
	m.position = Vector2(12, 12)
	m.global_position = m.position
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(m)

func _process(_delta: float) -> bool:
	frames += 1
	if frames == 2:
		_hover()
	elif frames == 3:
		out["before"] = Runner.held_controls_in(scene, 4096)
		_touch(true)
		_mouse(true)
	elif frames == 6:
		out["held"] = Runner.held_controls_in(scene, 4096)
		out["held_root"] = Runner.held_controls_in(root, 4096)
		_touch(false)
		_mouse(false)
	elif frames == 9:
		out["released"] = Runner.held_controls_in(scene, 4096)
		var big := Node.new()
		for i in 5000:
			big.add_child(Node.new())
		out["big"] = Runner.held_controls_in(big, 4096)
		out["within"] = Runner.held_controls_in(big, 6000)
		big.free()
		print("HELD_RESULT " + JSON.stringify(out))
		quit(0)
	return false
