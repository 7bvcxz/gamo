extends SceneTree
## Runner.control_under() against the engine's own window: a few hundred controls at random, nested, clipped, passed over, hidden, turned, on three canvas
## layers and under plain nodes; at each of 1,500 points the control the window says the pointer is over is the one the runner finds. (tests/unit/sdk30.test.mjs)

const Runner := preload("res://runner.gd")

func _initialize() -> void:
	await process_frame
	root.size = Vector2i(800, 600)          # the headless window begins at 64 by 64, and outside it nothing is hovered
	var luck := RandomNumberGenerator.new()
	luck.seed = 30
	var homes: Array = [root]
	for i in 3:
		var l := CanvasLayer.new()
		l.layer = [2, -1, 5][i]
		root.add_child(l)
		homes.append(l)
	var all: Array = []
	for i in 260:
		var c: Control = [Control, Button, Panel, Label, ColorRect][luck.randi_range(0, 4)].new()
		c.name = "c%d" % i
		var plain := Node2D.new() if luck.randf() < 0.08 else null
		var home: Node = homes[luck.randi_range(0, homes.size() - 1)] if all.is_empty() or luck.randf() < 0.25 else all[luck.randi_range(0, all.size() - 1)]
		if plain != null:
			plain.position = Vector2(luck.randf_range(-40, 40), luck.randf_range(-40, 40))
			plain.visible = luck.randf() < 0.8
			home.add_child(plain)
			home = plain
		home.add_child(c)
		c.position = Vector2(luck.randf_range(-60, 500), luck.randf_range(-60, 400)) if not home is Control else Vector2(luck.randf_range(-30, 120), luck.randf_range(-30, 120))
		c.size = Vector2(luck.randf_range(10, 260), luck.randf_range(10, 200))
		c.mouse_filter = [Control.MOUSE_FILTER_STOP, Control.MOUSE_FILTER_PASS, Control.MOUSE_FILTER_IGNORE][luck.randi_range(0, 2)]
		c.clip_contents = luck.randf() < 0.3
		c.visible = luck.randf() < 0.88
		if luck.randf() < 0.1:
			c.rotation = luck.randf_range(-0.6, 0.6)
			c.scale = Vector2(luck.randf_range(0.5, 1.6), luck.randf_range(0.5, 1.6))
		all.append(c)
	await process_frame
	await process_frame
	var none := 0
	var bad := 0
	for i in 1500:
		var p := Vector2(luck.randf_range(0, 800), luck.randf_range(0, 600))
		var m := InputEventMouseMotion.new()
		m.position = p
		m.global_position = p
		root.push_input(m, true)
		var engine := root.gui_get_hovered_control()
		var mine: Control = Runner.control_under(root, p)
		none += 1 if engine == null else 0
		if engine != mine:
			bad += 1
			if bad < 6:
				print("BAD at %s: the window %s, the runner %s" % [p, engine.name if engine != null else "none", mine.name if mine != null else "none"])
	print("%s %d of 1500 points, %d on no control" % ["ok" if bad == 0 else "BAD", 1500 - bad, none])
	quit(1 if bad else 0)
