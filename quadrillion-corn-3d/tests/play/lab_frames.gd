extends SceneTree
var _scratch := preload("res://tests/guard.gd").only_in_scratch()
## Step 57 (#290): the page of the nine themes as it looks: from the title and from a paused game, each state a card can be in, and the settings page it is
## opened from.      SIZE=1280x720 | 960x432 (a phone that lies) | 1024x768 (a tablet) | 720x1280 (a window on its end)      FINGERS=1: as on a phone
const Hands := preload("res://tests/play/hands.gd")
var main: Node = null
var h: RefCounted = null
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func ok(condition: bool, what: String) -> void:
	print("%s %s" % ["ok" if condition else "FAIL", what])
	failures += 0 if condition else 1

func snap(id: String) -> void:
	for i in 14:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("PLAY_OUT"), id])

## Everything that can be pressed lies on the glass, apart from everything else, and is large enough for a finger on a phone 360 high.
func fits(what: String, all: Array, least: float) -> void:
	var glass := Rect2(Vector2.ZERO, main.glass.size).grow(0.5)
	var wrong := []
	for i in all.size():
		var a: Rect2 = (all[i] as Control).get_global_rect()
		if not glass.encloses(a) or minf(a.size.x, a.size.y) < least:
			wrong.append([i, a])
		for k in i:
			if a.grow(-0.5).intersects((all[k] as Control).get_global_rect()):
				wrong.append([i, k, a, (all[k] as Control).get_global_rect()])
	ok(wrong.is_empty(), "%s: all %d of it lie on the glass (%s), apart, at least %d large %s" % [what, all.size(), main.glass.size, least, wrong])

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = true
	root.add_child(main)
	h = Hands.new(self, main, OS.get_environment("PLAY_OUT"))
	main.settings.calm = true
	var fingers := OS.get_environment("FINGERS") == "1"
	await h.ticks(12)
	main.title.by_touch = fingers
	main.set_paused(true)
	await snap("01_settings")
	var sheet: Control = main.sheet
	var s := [sheet._play, sheet.themes, sheet.slider, sheet._sway, sheet._sound, sheet.loud, sheet._music, sheet.music_loud]
	fits("the settings", s + ([sheet._buzz] if fingers else sheet._keys.values()), 96.0 if fingers else 44.0)
	sheet.themes.pressed.emit()
	var lab: Control = main.lab
	await snap("02_lab")
	var parts := func() -> Array: return lab.cards.values() + [lab.back] + [lab.on, lab.off, lab.hear].filter(func(b: Button) -> bool: return b.visible)
	fits("the nine themes", parts.call(), 76.0)
	for id: StringName in lab.cards.keys().filter(func(n: StringName) -> bool: return not lab.finished(n)).slice(0, 1):
		lab.choose(id)
		await snap("03_not_yet")
		fits("one that is not made yet", parts.call(), 76.0)
	lab.choose(&"midnight_harvest")
	await snap("04_can_be_put_on")
	main.wardrobe.states[&"midnight_harvest"] = {"is": "fetching", "part": 0.45, "why": ""}
	lab._place()
	await snap("05_on_its_way")
	fits("one that is on its way", parts.call(), 76.0)
	main.wardrobe.states[&"midnight_harvest"] = {"is": "failed", "part": 0.0, "why": "x"}
	lab._place()
	await snap("06_did_not_come")
	main.wardrobe.states[&"midnight_harvest"] = {"is": "", "part": 0.0, "why": ""}
	lab.choose(&"golden_harvest")
	lab.hear.pressed.emit()
	await snap("07_heard")
	lab.choose(&"midnight_harvest")
	lab.on.pressed.emit()
	while main.wardrobe.busy():
		await process_frame
	for i in 50:
		await process_frame
	await snap("08_worn")
	ok(main.wardrobe.worn() == &"midnight_harvest", "put on")
	main.go_back()
	main.set_paused(false)
	main.choose(1, true)
	await h.ticks(6)
	main.touch.visible = fingers
	main.set_paused(true)
	await snap("09_pause")
	s = [sheet._play, sheet.themes, sheet.slider, sheet._sway, sheet._again, sheet._out, sheet._sound, sheet.loud, sheet._music, sheet.music_loud]
	fits("the pause page", s + ([sheet._buzz] if fingers else sheet._keys.values()), 96.0 if fingers else 44.0)
	sheet.themes.pressed.emit()
	await snap("10_lab_in_a_game")
	print("play OK" if failures == 0 else "play FAILED: %d" % failures)
	await h.end(1 if failures > 0 else 0)
