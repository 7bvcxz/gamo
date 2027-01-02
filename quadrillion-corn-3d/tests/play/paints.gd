extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## The two paints on flat cards: what stands outside is lit at its corners (paint_out.gdshader) and must look as it would by the renderer's own light
## (paint.gdshader). No play: cards before the eye, the pixels read.      tests/play.sh paints
const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_open = true                              # the enclosure a farm begins in (#265) was opened long ago: tests/play/pen.gd is about it
	main.title_first = false                    # FIXTURE: straight into the game. The title has tests/test_title.gd, and first_sale and session press Play
	root.add_child(main)
	for i in 5:
		await process_frame
	for c: Node in main.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var cam: Camera3D = main.view.camera
	for c: Node in main.view.get_children() + cam.get_children():
		if c is Node3D and not c is Camera3D and not c is DirectionalLight3D:
			c.visible = false
	var worst := 0.0
	var seen := 0
	for far: float in [0.5, 12.0]:
		for way: Vector3 in [Vector3.DOWN, Vector3.UP, Farm.to_sun(), Vector3(0.829, 0.0, 0.559).normalized(), Vector3.LEFT, Vector3.BACK]:
			for tone: Color in [Color(0.2, 0.2, 0.2), Color(0.45, 0.45, 0.45), Color(0.5, 0.25, 0.12), Color(0.12, 0.4, 0.35)]:
				var read: Array[Color] = []
				for outside: bool in [false, true]:
					var s := SurfaceTool.new()
					s.begin(Mesh.PRIMITIVE_TRIANGLES)
					for p: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1)]:
						s.set_normal(way)
						s.set_color(tone)
						s.add_vertex(Vector3(p.x, p.y, 0) * far * 0.1)      # small: its corners are as far as its middle
					var card := MeshInstance3D.new()
					card.mesh = s.commit()
					card.material_override = Shapes.paint(outside)
					main.view.add_child(card)
					card.global_position = cam.global_position - cam.global_basis.z * far
					for i in 2:
						await process_frame
					await RenderingServer.frame_post_draw
					read.append(root.get_texture().get_image().get_pixel(root.size.x / 2, root.size.y / 2))
					card.free()
				var off := maxf(absf(read[0].r - read[1].r), maxf(absf(read[0].g - read[1].g), absf(read[0].b - read[1].b)))
				seen += 1 if read[0].get_luminance() > 0.05 else 0
				if off > worst:
					worst = off
					print("PLAY %s" % JSON.stringify({"far_m": far, "way": str(way), "tone": tone.to_html(false), "lit": read[0].to_html(false), "outside": read[1].to_html(false)}))
	var good := seen >= 40 and worst < 0.02
	print("%s the two paints look alike on 48 cards, near and at 12 m: %.3f apart at the most" % ["ok" if good else "FAIL", worst])
	print("play OK" if good else "play FAILED")
	main.queue_free()
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 400:
		await process_frame
	quit(0 if good else 1)
