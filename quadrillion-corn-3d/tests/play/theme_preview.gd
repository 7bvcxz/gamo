extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## The picture of a theme on its card (#290): the game itself, always the same farm from the same place at the same moment, without hands and without what lies
## on the glass.      THEME=neon_corn tests/play.sh theme_preview      (THEME=res://… wears that profile)      -> $PLAY_OUT/<name>.png, 1280 by 720
## tools/theme_preview.sh makes assets/themes/<id>.webp of it.      LOOK="x,y,z,x,y,z,fov" tries another place to stand
const Hands := preload("res://tests/play/hands.gd")
const LOOK := "-7.4,2.7,-11.4,1.6,1.5,3.0,56"
var main: Node = null

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var theme := OS.get_environment("THEME")
	var id := theme.get_file().get_basename()
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	root.add_child(main)
	var h: RefCounted = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	main.settings.calm = true
	var r: RefCounted = main.rules
	r.guide = r.asks.size()
	r.pen_at = r.PEN_GONE
	main.world_open = true
	main.set_qa(true)
	r = main.rules
	r.guide = r.asks.size()
	r.corn = 30
	for k in r.field.clusters.size():                 # some of the field in front is cut: one sees that this is what is done here
		if r.field.clusters[k]["id"] == "start":
			for cell: int in r.field.cells_of(k):
				var at: Vector2 = r.field.centre(cell)
				if at.x < -1.0 and at.y < 1.6 and r.field.hp[cell] != 0:
					r.field.hp[cell] = 0
					r.field.cut[k] += 1
	r.own_robot()
	r.porter = true
	main.show_now()
	await h.ticks(90)
	if theme != "" and theme != "golden_harvest":
		var dress: RefCounted = null
		if theme.begins_with("res://"):
			dress = load("res://src/theme/dress.gd").of(load(theme))
			await main.put_on(dress)
		else:
			main.set_paused(true)
			main.wardrobe.wear(StringName(theme))
			while main.wardrobe.busy():
				await process_frame
			main.set_paused(false)
		print("%s it is worn: %s" % ["ok" if main.wardrobe.worn() == StringName(id) or theme.begins_with("res://") else "FAIL", main.wardrobe.worn()])
	main.set_physics_process(false)
	main.set_process(false)
	main.glass.visible = false
	main.view.hold_still(true)
	var v: Node3D = main.view
	var n: PackedStringArray = (OS.get_environment("LOOK") if OS.get_environment("LOOK") != "" else LOOK).split(",")
	var from := Vector3(float(n[0]), float(n[1]), float(n[2]))
	v.camera.position = from
	v.camera.look_at(Vector3(float(n[3]), float(n[4]), float(n[5])), Vector3.UP)
	v.camera.fov = float(n[6])
	var eye := Vector2(from.x, from.z)
	if v.landmarks != null:
		var looks: Vector3 = -v.camera.basis.z
		v.landmarks.near(eye, Vector2(looks.x, looks.z).normalized())
	v.corn.near(eye, true)
	v.corn.refresh(true, r.tick)
	v.edges.near(eye)
	v.drops.show_tick(eye)
	for i in 45:                             # (the page that was open takes 0.45 s to fade: after six frames its ghost was in the picture, #292's review)
		await process_frame
	await RenderingServer.frame_post_draw
	var seen := root.get_texture().get_image()
	seen.save_png("%s/%s.png" % [OS.get_environment("PLAY_OUT"), id if id != "" else "golden_harvest"])
	print("ok the picture of %s is taken" % (id if id != "" else "golden_harvest"))
	await h.end(0)
