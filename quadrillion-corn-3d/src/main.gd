extends Node3D
## The screen: hands to the rules, and the rules to a picture. It decides nothing.
## The rules step in _physics_process, sixty times a second, whatever the frame rate. Between two ticks only the eye moves (_process).

const Rules := preload("res://src/rules.gd")
const Save := preload("res://src/save.gd")
const WorldView := preload("res://src/view/world_view.gd")
const Hud := preload("res://src/view/hud.gd")
const Touch := preload("res://src/view/touch.gd")
const Pause := preload("res://src/view/pause.gd")
const Lab := preload("res://src/view/lab.gd")
const Upgrades := preload("res://src/view/upgrades.gd")
const WorldMap := preload("res://src/view/map.gd")
const Picker := preload("res://src/view/picker.gd")
const Sound := preload("res://src/view/sound.gd")
const Music := preload("res://src/view/music.gd")
const Settings := preload("res://src/settings.gd")
const Words := preload("res://src/words.gd")
const Title := preload("res://src/view/title.gd")
const Look := preload("res://src/theme/look.gd")
const Wardrobe := preload("res://src/theme/wardrobe.gd")
const SAVE_EVERY := 600                   # ticks between two saves
const TURN_PER_PIXEL := 0.0022            # radians for one pixel of the mouse
const DEAF_AFTER_CATCH := 6               # ticks after the pointer is taken in which its motion is not the hand's
const WAITS_FOR_THEME := 3.0              # seconds of its frames, of which none counts for more than a twentieth: a slow device reads and opens it in as many frames as a fast one
const FADE := 0.45                        # seconds in which the picture before another theme goes
const NO_HAND := 400.0                    # pixels in one event no hand makes: Chromium tells the way to the window's middle as one, some time after

var rules := Rules.new()
var paused := false
var luck_seed := 0                        # 0: each new game draws its own luck. In Studio the adapter names one, so that two runs can be compared
var title_first := true                   # the game opens on its title. A test that is not about the title says false before the scene is in the tree, and says so
var read_a_save := false                  # the game that runs was read from a save
var left := false                         # Exit was pressed
var quits := true                         # and the program ends then. A test that goes on after it says false, and says so
var over: CanvasLayer = null               # what lies over the world
var glass: Control = null                 # and what all of it lies in: the picture as the player sees it
var sideways := false                     # a phone held upright shows the game on its side, a quarter turned, without being asked (#256): no game is played upright on a phone
var held_upright := -1                    # -1: the device is asked whether it is a phone. A test says 1 or 0 before the scene is in the tree, and says so
var world_layout := ""                     # "": the world that is published, or what the command or the address says (regions()). A test says "regions" or "rings" before the scene is in the tree
var world_level := false                   # a test's own word: the world of regions without its heights, to compare what they cost (tests/play/ground_frames.gd)
var world_open := false                    # a test's own word: a farm whose first enclosure (#265) was opened long ago, for what is not about it
var _asked_regions := -1
var slot := 0                             # which of the three saves is played; 0 while none is chosen: nothing is written then
var titled := false                       # the title is up: no tick passes, nothing is saved, no hand reaches the world
var title: Control = null                 # view/title.gd
var smooth := true                        # the eye glides between two ticks. In Studio it stands where the tick has it
var stamps := true                        # a save says when it was written. In Studio it does not: two runs of the same inputs write the same letters
var view: Node3D = null                   # view/world_view.gd
var hud: Control = null                   # view/hud.gd
var settings := Settings.new()            # the player's own: how fast the head turns, and the keys
var touch: Control = null                 # view/touch.gd
var sheet: Control = null                 # view/pause.gd
var lab: Control = null                   # view/lab.gd: the nine themes, open from the pause page
var tree: Control = null                  # view/upgrades.gd
var map: Control = null                   # view/map.gd: the map of the whole world (the world of regions, #263)
var picker: Control = null                # view/picker.gd: every tool there is, to take one into the hand (#296)
var data_change := Callable()             # FIXTURE, for a test only: what it does to the data before a farm begins (tests/test_arsenal.gd makes nineteen tools of five). Never set by the game
var sound: Node = null                    # view/sound.gd
var music: Node = null                    # view/music.gd: one piece on the title, another in the game (#276)
var wardrobe: Node = null                 # src/theme/wardrobe.gd: which theme is worn, and how another comes (#289)
var _cover: CanvasLayer = null            # the picture as it was before another theme was put on, going
var page := ""                            # what lies over the world while it goes on: "" or "upgrades". The hands rest, the machine does not
var _opening: Tween = null                # a page that is just coming
var glides := DisplayServer.get_name() != "headless"      # where nothing is drawn a page stands where it belongs at once: whoever measures it on a busy machine met it on its way
var _turned := Vector2.ZERO               # what the mouse has turned since the last tick, in radians, before the player's own speed
var _down := {"sprint": false, "jump": false, "harvest": false}      # these keys went down on the world, and nothing let them go since
var _holds := false                       # the mouse button is down on the world
var _jumps := false                       # a jump was asked for since the last tick
var _taps := false                        # and a blow: a button that went down and up between two ticks was pressed all the same
var _picks := ""                          # and a tool that was picked
var _buys := ""                           # an upgrade was pressed since the last tick
var _calls := false                       # the robot was called (#275), or
var _rests: Array[String] = []            # told on their page to stand still or go on: "robot", "porter"
var _deaf_until := 0                      # the tick from which the mouse turns the head again
var _handheld := -1                        # 1: fingers are what this device is used with (asked once)
var _asked := false                       # the press on a save has asked for the mouse already, before the farm was made
var _caught := false                      # the mouse was taken: when it is free again without us, the player pressed Escape

var _on_leave: JavaScriptObject           # the page's own word that it is going away: kept, or it is never called
var _on_wear: JavaScriptObject = null
var _on_taken: JavaScriptObject = null    # (kept: a callback nobody holds is gone)

func _ready() -> void:
	get_tree().auto_accept_quit = false
	if OS.has_feature("web"):
		# a tab that is closed tells the game nothing: the page does, just before
		_on_leave = JavaScriptBridge.create_callback(func(_args: Array) -> void:
			sound.hush()                      # the page's speakers go on without the game; the next tick lets the wind in again
			music.hush(true)                  # and the next frame, which only comes when the page is looked at, the music
			if touch.tracing:
				JavaScriptBridge.eval("window.__touch_traced = %d; window.__touch_trace = %s" % [touch.traced, touch.trace_text()])
			save())
		JavaScriptBridge.get_interface("window").addEventListener("pagehide", _on_leave)
		_on_taken = JavaScriptBridge.create_callback(func(_args: Array) -> void: tree.taken_back())
		JavaScriptBridge.get_interface("window").addEventListener("touchcancel", _on_taken, true)      # the engine hands a touch that the browser took back on as one that was let go
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _on_leave)
	Words.add_font()
	settings.read()
	wardrobe = Wardrobe.new()
	add_child(wardrobe)
	wardrobe.read()
	wardrobe.stands = func() -> bool: return titled or paused
	wardrobe.puts_on = put_on
	wardrobe.changed.connect(_theme_changed)
	if OS.has_feature("web") and may_qa():
		_on_wear = JavaScriptBridge.create_callback(func(of: Array) -> void: wardrobe.wear(StringName(str(of[0]))) if str(of[0]) != "" else wardrobe.cancel())
		JavaScriptBridge.get_interface("window").__wear = _on_wear
		_tell_theme.call_deferred()
	wardrobe.begin(_asks_for_theme() if _asks_for_theme() != &"" else settings.theme)      # before anything is made: it is made in the theme that is worn
	view = WorldView.new()
	add_child(view)
	over = CanvasLayer.new()
	add_child(over)
	glass = Control.new()                 # the children lie in it, and it is as large as the picture: on a glass that shows the game on its side, the long side is its width
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.theme = Look.controls()
	over.add_child(glass)
	hud = Hud.new()
	glass.add_child(hud)
	hud.build()
	touch = Touch.new()
	glass.add_child(touch)
	touch.build()
	touch.tracing = may_qa()
	touch.buttons = {"upgrades": hud.upgrade, "map": hud.map_button, "robot": hud.robot_button}
	for id: String in hud.bar.slots:
		touch.buttons["tool:" + id] = hud.bar.slots[id]
	hud.bar.grew.connect(func() -> void:
		touch.buttons["tool:spare"] = hud.bar.spare
		touch.buttons["tools"] = hud.bar.more)
	touch.button_wanted.connect(_press)
	hud.upgrade.pressed.connect(_press.bind("upgrades"))
	hud.map_button.pressed.connect(_press.bind("map"))
	hud.robot_button.pressed.connect(_press.bind("robot"))
	touch.pause_wanted.connect(set_paused.bind(true))
	touch.wide_wanted.connect(_whole_glass)
	sound = Sound.new()
	add_child(sound)
	sound.build()
	music = Music.new()
	add_child(music)
	music.build()
	tree = Upgrades.new()
	glass.add_child(tree)
	tree.build()
	tree.closed.connect(_go_on)
	map = WorldMap.new()
	glass.add_child(map)
	map.build()
	map.closed.connect(_go_on)
	tree.turned.connect(sound.says)
	tree.wanted.connect(func(id: String) -> void: _buys = id)
	tree.robot_told.connect(func(which: String) -> void: _rests.append(which))
	sheet = Pause.new()
	glass.add_child(sheet)
	settings.apply()
	sheet.build(settings)
	sheet.go_on.connect(_go_on)
	sheet.changed.connect(_settings_changed)
	sheet.again_wanted.connect(_begin_again)
	sheet.title_wanted.connect(to_title)
	sheet.qa_wanted.connect(func() -> void: set_qa(not rules.qa))
	lab = Lab.new()
	glass.add_child(lab)
	lab.room = touch.room
	lab.own = func() -> StringName: return wardrobe.worn() if _asks_for_theme() != &"" else settings.theme
	lab.hears_left = func() -> float: return music.try_left / music.TRY
	lab.build(wardrobe)
	lab.closed.connect(show_themes.bind(false))
	lab.listens.connect(_try_music)
	music.tried.connect(lab.stop_listening)
	sheet.themes_wanted.connect(show_themes.bind(true))
	lab.placed.connect(_tell_lab)
	sheet.shows(Lab.little(wardrobe.entry(wardrobe.worn())))
	view.calm = settings.calm
	hud.guide.calm = settings.calm
	sound.gain = settings.gain()
	music.gain = settings.music_gain()
	hud.name_keys(settings)
	get_window().size_changed.connect(_fit)
	_fit()
	rules.qa = _asks_for_qa() and may_qa()
	title = Title.new()
	glass.add_child(title)
	title.build()
	title.visible = false
	title.slot_wanted.connect(_open_farm)
	title.settings_wanted.connect(set_paused.bind(true))
	title.exit_wanted.connect(leave)
	title.changed.connect(_tell_title)
	glass.move_child(title, sheet.get_index())      # the settings lie over it
	Save.move_in(false)                            # the one save of the builds before 0.1.9, into a slot: once
	Save.move_in(true)
	if title_first and not "--no-title" in OS.get_cmdline_user_args():
		new_game(false)
		_show_title()
	else:
		slot = usual_slot()
		new_game(false)

## What each of the three saves is, for the title. Asking changes nothing.
func saves() -> Array:
	var out := []
	for n in range(1, Save.SLOTS + 1):
		out.append(Save.peek(slot_path(n)))
	return out

## The save a run takes that does not choose: the one played last, or the first that is empty.
func usual_slot() -> int:
	var all := saves()
	var best := 0
	for n in range(1, all.size() + 1):
		if all[n - 1]["is"] == "good" and (best == 0 or int(all[n - 1]["at"]) > int(all[best - 1]["at"])):
			best = n
	if best == 0:
		for n in range(1, all.size() + 1):
			if all[n - 1]["is"] == "empty":
				return n
	return maxi(best, 1)

## The title: the farm that was played last, seen from above. Time stands, no save is chosen, and whatever is done here writes nothing.
func _show_title() -> void:
	titled = true
	slot = 0
	title.begin(saves())
	hud.visible = false
	touch.visible = false
	touch.let_go()
	view.hold_still(true)
	_rest()

## In a build under test the page says where the title's buttons are, so that a finger of the test finds them.
func _tell_title() -> void:
	if OS.has_feature("web") and may_qa():
		JavaScriptBridge.eval("window.__title = %s" % JSON.stringify(title.where()))

## And where those of the page of themes are, or on the settings the one that opens it.
func _tell_lab() -> void:
	if OS.has_feature("web") and may_qa():
		var it: Dictionary = lab.where()
		if it.is_empty() and paused:
			var mid: Vector2 = sheet.themes.get_global_rect().get_center() / glass.size
			it = {"open": [snappedf(mid.x, 0.001), snappedf(mid.y, 0.001)]}
		JavaScriptBridge.eval("window.__lab = %s" % JSON.stringify(it))

## A save is pressed on the title. Who comes back presses it before their theme is out of the browser's store, and would play in the usual one until the next
## pause: it is waited for, a moment and no longer (the browser still counts it as the press that may ask for the pointer).
func _open_farm(n: int, fresh: bool) -> void:
	if title.holds != 0:
		return
	title.holds = n
	# what a browser only gives to the press itself is asked for now: it forgets the press after some seconds, and on a slow device making the world takes them
	if title.by_touch:
		if sideways:
			_whole_glass()
	elif not title.by_key and smooth:
		_asked = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var waited := 0.0
	while wardrobe.comes_soon() and waited < WAITS_FOR_THEME:
		await get_tree().process_frame
		waited += minf(get_process_delta_time(), 0.05)
		if title.holds != n or not titled:
			if titled and _asked:             # gone back a page meanwhile
				_rest()
			return
	title.holds = 0
	choose(n, fresh)

## A save was chosen on the title: to go on with, or to begin in. Beginning in one that is taken puts what was there beside it (Save.put_away), never away.
func choose(n: int, fresh: bool, by_key := false) -> void:
	if not titled or n < 1 or n > Save.SLOTS:
		return
	slot = n
	wardrobe.along(_begin_in)
	new_game(fresh)
	_into_the_game(by_key or title.by_key)
	if fresh:
		save()                            # from its first moment the save is this farm's

## For a run that does not choose (Studio's adapter, a test that is not about the title): on with the save played last, or a new farm in the first empty one.
func enter(by_key := false) -> void:
	if not titled:
		return
	var n := usual_slot()
	title.by_touch = title.by_touch and not by_key
	choose(n, Save.peek(slot_path(n))["is"] != "good", by_key)

## Exit. The game was saved when it was left for the title. A browser's page can not be closed by what is in it: there the game says that it may be closed.
func leave() -> void:
	left = true
	if OS.has_feature("web"):
		sound.hush()
		title.stop()
	elif quits:
		get_tree().quit()

## Out of the game to the title: saved first.
func to_title() -> void:
	if titled:
		return
	save()
	set_paused(false)
	_show_title()                         # the farm that was just written stays behind it
	_show_page()

## Into the game, by the hand that pressed. The press itself strikes nothing.
func _into_the_game(by_key := false) -> void:
	titled = false
	if OS.has_feature("web") and may_qa():
		JavaScriptBridge.eval("window.__title = null")
	title.visible = false
	view.hold_still(false)
	hud.visible = true
	_let_go()
	touch.let_go()
	touch.visible = title.by_touch
	set_paused(false)
	show_now()
	if not touch.visible and not by_key:
		catch_mouse()                     # a click on the button is the click that takes the pointer. After Enter the first click on the world takes it, as ever

## A theme is worn, or it could not be. Only one that is worn becomes the player's setting: what failed or was called off leaves the one they had.
func _theme_changed(id: StringName) -> void:
	if id == wardrobe.worn() and wardrobe.wanted == id and settings.theme != id and _asks_for_theme() == &"":
		settings.theme = id
		settings.write()
	if sheet != null:
		sheet.shows(Lab.little(wardrobe.entry(wardrobe.worn())))
	_tell_theme()

## In a build under test the page says which theme is worn and how one is coming, and a test can ask for one (window.__wear).
func _tell_theme() -> void:
	if OS.has_feature("web") and may_qa():
		JavaScriptBridge.eval("window.__theme = %s" % JSON.stringify({"worn": wardrobe.worn(), "wanted": wardrobe.wanted, "states": wardrobe.states, "fetched": wardrobe.fetched, "took_ms": wardrobe.took_ms}))

## For a build under test: `-- --theme=neon_corn` behind the command, or ?theme=neon_corn behind the page's address, whatever the player has set.
static func _asks_for_theme() -> StringName:
	if not may_qa():
		return &""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--theme="):
			return StringName(a.trim_prefix("--theme="))
	return StringName(str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('theme') || ''", true))) if OS.has_feature("web") else &""

## Another theme, all of it at once (#289): a new picture of the same moment is made behind the one that is seen, a part in each frame, and when it is
## whole it takes that one's place, together with what lies on the glass, the sounds and the music. The rules are asked for nothing but what they are,
## and nothing is said to them. `still` says after each frame whether this is still wanted: if not, what was made is thrown away and nobody has seen it.
## Without `still` it is all done now.
func put_on(dress: RefCounted, still := Callable()) -> bool:
	var before: RefCounted = Look.worn()
	var next := WorldView.new()
	next.calm = view.calm
	next.sideways = view.sideways
	next.to_glass = view.to_glass
	var parts: Array = next.parts(rules, view)
	for i in parts.size():
		Look.wear(dress, false)
		(parts[i] as Callable).call()
		Look.wear(before, false)
		if still.is_valid():
			wardrobe.grows(float(i + 1) / parts.size())
			await get_tree().process_frame
			if not still.call():
				next.free()
				return false
	if smooth and glides:
		_fade_from(get_viewport().get_texture().get_image())
	Look.wear(dress)
	next.take_over(view)
	_put_in_place(next)
	if titled:
		view.vista(0.0)
	hud.lit = view.lit()
	hud.show_tick(rules, paused, touch.visible)
	map.begin(rules)
	return true

## The page of the themes, over the settings and instead of them: open or shut. What was on its way to be worn goes on coming when it is shut.
func show_themes(yes: bool) -> void:
	if yes == lab.visible or (yes and not paused):
		return
	if yes:
		lab.silent = music.gain <= 0.0
		lab.open()
		_opens(lab)
	else:
		lab.shut()
		if touch.visible or (titled and title.by_touch):
			get_viewport().gui_release_focus()
		else:
			sheet.themes.grab_focus()      # who came by the keys is where they were
	_show_page()

## Some seconds of a theme's music, or no more of them. They may have to be fetched first: whoever has gone on by then hears nothing.
func _try_music(id: StringName) -> void:
	music.end_try()
	if id == &"":
		return
	var still := func() -> bool: return lab.hears == id and paused
	var got: Array = await wardrobe.some_music(id, still)
	if not still.call():
		return
	if got.is_empty():
		lab.stop_listening()
		lab.not_heard(id)
		return
	music.try_out(got[0], got[1], got[2])
	lab.hears_now = true

## A farm is about to be opened in another theme than the title had: new_game makes its world, in a view that has nothing of the other's.
func _begin_in(dress: RefCounted) -> void:
	var next := WorldView.new()
	next.calm = view.calm
	next.sideways = view.sideways
	next.to_glass = view.to_glass
	Look.wear(dress)
	_put_in_place(next)

func _put_in_place(next: Node3D) -> void:
	remove_child(view)
	view.free()
	view = next
	add_child(view)
	move_child(view, 0)
	view.turn(sideways, over.transform.affine_inverse())
	sound.dress()
	music.dress()
	get_tree().call_group("dressed", "dress")
	_draw_anew(glass)

## Whatever draws itself on the glass draws itself again.
func _draw_anew(of: Node) -> void:
	if of is CanvasItem:
		of.queue_redraw()
	for c in of.get_children(true):
		_draw_anew(c)

## The picture as it was lies over the new one for a moment and goes: no flash, and nothing jumps.
func _fade_from(picture: Image) -> void:
	if picture == null or picture.is_empty():
		return
	if _cover != null:
		_cover.free()
	_cover = CanvasLayer.new()
	_cover.layer = 100
	add_child(_cover)
	var it := TextureRect.new()
	it.texture = ImageTexture.create_from_image(picture)
	it.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	it.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	it.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(it)
	var going := it.create_tween()
	going.tween_property(it, "modulate:a", 0.0, FADE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	going.tween_callback(_cover.queue_free)
	going.tween_callback(func() -> void: _cover = null)

func _settings_changed() -> void:
	view.calm = settings.calm
	hud.guide.calm = settings.calm
	settings.apply()
	settings.write()
	music.gain = settings.music_gain()
	if sound.gain != settings.gain():
		sound.gain = settings.gain()
		sound.play("pop_2", 0.7)          # so loud it is now
	hud.name_keys(settings)

## A canvas as wide as the picture needs, on its side or upright, so that a thumb's button is a thumb wide on both.
func _fit() -> void:
	var w := get_window()
	var upright := w.size.y > w.size.x
	var side := Vector2i(720, 1280) if upright else Vector2i(1280, 720)
	if w.content_scale_size != side:
		w.content_scale_size = side
	# A phone that is held upright: the game on its side. The layer of everything over the world is turned a quarter about the glass's upper right corner,
	# so that the picture's top is at the glass's right edge; what lies in it is laid out for the long side as its width, as on a glass that lies.
	# A window on a desk that is higher than wide keeps its own upright layout: nobody turns a monitor.
	var on := upright and handheld()
	var all := Vector2(w.size) / minf(float(w.size.x) / side.x, float(w.size.y) / side.y)      # what the stretch makes of the window: get_visible_rect() says it a frame later
	over.transform = Transform2D(PI * 0.5, Vector2(all.x, 0.0)) if on else Transform2D.IDENTITY
	glass.position = Vector2.ZERO
	glass.size = Vector2(all.y, all.x) if on else all
	if view != null:
		view.turn(on, over.transform.affine_inverse())
	if on != sideways:
		sideways = on
		if is_node_ready():
			_let_go()                     # a finger that was down when the glass turned is where it was no more: it has left
			touch.let_go()
	_tell_glass()

## The whole glass, and where the game is on its side, the glass itself laid down: a browser turns it only when it has the whole of it, and only when a
## finger has just asked (here: the save that was chosen, or the button for the whole glass). Where it does, the page becomes a lying one and nothing
## is drawn on its side any more (_fit). Where it refuses (an iPhone has no whole glass; a page inside another's page may not), the game stays on its
## side, which is as good to play. What the browser said is kept for whoever asks (window.__landscape).
func _whole_glass() -> void:
	if not OS.has_feature("web"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if not sideways:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	JavaScriptBridge.eval("""(async () => { const c = document.querySelector('canvas'); try {
		if (!document.fullscreenElement) await c.requestFullscreen({ navigationUI: 'hide' });
		await screen.orientation.lock('landscape'); window.__landscape = 'lying'; }
	catch (e) { window.__landscape = 'refused: ' + (e && e.name ? e.name : e); } })()""")

## Whether this is a phone or a tablet, held in the hands: a browser on a device of fingers, or the app.
func handheld() -> bool:
	if held_upright >= 0:
		return held_upright == 1
	if _handheld < 0:
		_handheld = 1 if OS.has_feature("mobile") or (OS.has_feature("web") and bool(JavaScriptBridge.eval("navigator.maxTouchPoints > 0 && matchMedia('(pointer: coarse)').matches === true"))) else 0
	return _handheld == 1

## A build under test tells the page how the glass lies, so that a finger of the test finds what it looks for.
func _tell_glass() -> void:
	if OS.has_feature("web") and may_qa():
		JavaScriptBridge.eval("window.__glass = %s" % JSON.stringify({"sideways": sideways, "size": [glass.size.x, glass.size.y]}))

func save() -> void:
	if titled or slot == 0:
		return                            # nothing has happened yet: the farms on the disk are the farms
	Save.write(rules.to_save(), _path(), Save.now() if stamps else 0)

## The save that is played, and no other: the player's, or the same number's among those of QA access.
func _path() -> String:
	return slot_path(slot)

## Where the n-th save is. The world of regions, while it is being built, has saves of its own: a run in it never writes a player's farm.
func slot_path(n: int) -> String:
	return Save.slot_path(n, rules.qa) if regions() else Save.slot_path(n, rules.qa).replace(".json", "-rings.json")

## Whether this run is in the world of regions: the world that is published since 0.1.11 (#264). The world of two rings before it (0.1.0–0.1.10)
## is still there for a build under test, to compare with and to make old saves in: `-- --world=rings` behind the command, ?world=rings behind the
## page's address, or a test's own word. It has saves of its own there (…-rings.json). A release is always in the world that is published.
func regions() -> bool:
	if world_layout != "":
		return world_layout == "regions"
	if _asked_regions < 0:
		_asked_regions = 0 if may_qa() and ("--world=rings" in OS.get_cmdline_user_args() or (OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(location.search).get('world') === 'rings'")))) else 1
	return _asked_regions == 1

## QA access to every tool is for builds under test. A release has none, however it is asked.
static func may_qa() -> bool:
	return OS.is_debug_build()

## `-- --qa-tools` behind the command, or ?qa=tools behind the page's address.
static func _asks_for_qa() -> bool:
	return "--qa-tools" in OS.get_cmdline_user_args() or (OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(location.search).get('qa') === 'tools'")))

## Into the QA run, or back to the player's own. Each has its own save, and neither sees the other's.
func set_qa(on: bool) -> void:
	if on == rules.qa or (on and not may_qa()):
		return
	save()
	rules.qa = on
	new_game(false)

## Asked for on the pause page by a press of three seconds. The game that was is put away beside the save, not thrown away.
func _begin_again() -> void:
	if titled:
		return
	save()
	new_game(true)
	save()
	_go_on()

## A new run, or the saved one.
func new_game(fresh: bool) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	if regions():                         # the world of regions (#257–#264): what is published since 0.1.11
		data["world"]["layout"] = "regions"
		data["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
		data["robot_ways"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/robot_ways.json"))
		if world_level:
			data["world_plan"]["terrain"] = []      # for a measurement: the same world on level ground
	if data_change.is_valid():
		data_change.call(data)
	rules.begin(data, luck_seed if luck_seed != 0 else randi())
	var saved := {}
	if slot == 0:                         # behind the title: the farm that was played last, as it is on the disk, and nothing on the disk is touched
		var all := saves()
		var last := usual_slot()
		if all[last - 1]["is"] == "good":
			saved = all[last - 1]["rules"]
	elif fresh:
		Save.put_away(_path())
	else:
		saved = Save.read(_path())        # once: a second reading would take the save before a newer build's for the player's (seen in Step 19)
	read_a_save = not saved.is_empty()
	if not saved.is_empty():
		rules.from_save(saved)
		if slot != 0 and (Save.older(_path()) or rules.came_from < rules.ECON or rules.old_land or rules.carried != "" or rules.before_pen):
			Save.copy_aside(_path())          # the game as the older build left it
	if world_open or (may_qa() and ("--pen=open" in OS.get_cmdline_user_args() or (OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(location.search).get('pen') === 'open'"))))):
		rules.pen_at = rules.PEN_GONE     # `-- --pen=open` or ?pen=open: a build under test only, as with the world above
	_turned = Vector2.ZERO
	_deaf_until = 0                       # it was counted in the ticks of the game before: a new game begins at 0, and the mouse would not turn the head for as long as the last game was (H-074)
	sound.forget(rules)
	view.build(rules)
	show_now()

## The picture of the rules as they are, whatever they were before.
func show_now() -> void:
	view.resync()
	view.look(1.0, Vector2.ZERO)
	hud.lit = view.lit()
	hud.show_tick(rules, paused, touch.visible)
	tree.begin(rules)
	map.begin(rules)
	if picker != null:
		picker.begin(rules)
	_show_page()

## What lies over the world: the pause screen, the tree, or nothing.
func _show_page() -> void:
	if not paused and lab.visible:
		lab.shut()
	if paused and not sheet.visible and not lab.visible:
		_opens(sheet)
	sheet.visible = paused and not lab.visible
	if page == "upgrades" and not paused:
		if not tree.visible:
			tree.open()
			_opens(tree)
	else:
		tree.visible = false
	if page == "map" and not paused and rules.keyed() and not rules.shut_in():
		if not map.visible:
			map.open()
			_opens(map)
	else:
		map.visible = false
	if page == "tools" and not paused:
		if picker == null:
			_make_picker()
		if not picker.visible:
			picker.keys = {}
			for id: String in rules.quick():
				picker.keys[id] = settings.name_of(settings.keys["tool_%d" % int(rules.tool(id)["key"])])
			picker.for_fingers(touch.visible)
			picker.open()
			_opens(picker)
	elif picker != null:
		picker.visible = false
	var picking: bool = picker != null and picker.visible
	hud.visible = not tree.visible and not map.visible and not picking and not titled and not lab.visible      # (its money lay under the themes' way back)
	title.modulate.a = 0.0 if paused else 1.0            # its words shone through the settings that lie over it. (Not `visible`, either: it is still what one comes back to)
	touch.modulate.a = 0.0 if tree.visible or picking else 1.0      # not `visible`: that says whether there are fingers at all
	_tell_lab.call_deferred()

## A browser gives the pointer some time after it was asked for it: the frame that asks still reads that there is none. Whoever has it is known from the frame in
## which it comes, or its loss says nothing (#290: the first Escape freed the pointer, and the farm went on). One that comes when nobody plays any more is let go.
func _mind_pointer() -> void:
	if not smooth or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if titled:
		if not _asked:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif paused or page != "":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_caught = true

func _physics_process(_delta: float) -> void:
	if titled:
		return
	if _caught and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_caught = false
		set_paused(true)
	if paused:
		return
	rules.step(_want())
	if rules.tick % SAVE_EVERY == 0:
		save()
	view.show_tick()
	if smooth:
		sound.buzz = settings.buzz and touch.visible
		sound.workers = view.workers
		sound.body = view.body
		sound.show_tick(rules)            # Studio runs many times faster than anyone could listen
	hud.lit = view.lit()
	hud.show_tick(rules, paused, touch.visible)
	tree.show_tick()
	map.show_tick()
	if not smooth:
		_look()

func _process(delta: float) -> void:
	_mind_pointer()
	music.hush(false)
	music.wants = ("" if title.state == "stopped" else "title") if titled else "rows"      # after Exit the page may be closed: nothing plays on in it
	music.soft = paused and not titled
	sound.beside = music.peak()
	if titled:
		view.vista(delta)
	elif not paused:
		view.pace(delta)
		if smooth:
			_look()
	else:
		view._warm_up()                       # another theme was put on while the world stands: what is not seen yet is made ready now, and not when it goes on

func _look() -> void:
	view.look(Engine.get_physics_interpolation_fraction() if smooth else 1.0, (_turned + touch._turned) * settings.look)
	var to: String = view.wanted()
	var gate: Variant = view.gate_spot() if to == "" else null      # a key in the pocket: the gate it opens, unless something waits at a building
	hud.point(view, gate if gate != null else (view.next_field() if to == "" else view.place_of(to)), gate != null)

## What the hands say in this tick.
func _want() -> Dictionary:
	if page != "":                        # hands on a page: they neither walk nor strike
		var only := Rules.NOTHING.duplicate()
		only["buy"] = _buys
		only["rest"] = "robot" in _rests
		only["rest_porter"] = "porter" in _rests
		_let_go()
		return only
	var keys := Input.get_vector("look_right", "look_left", "look_down", "look_up")
	var out := {
		"move": (Input.get_vector("move_left", "move_right", "move_back", "move_forward") + touch.move).limit_length(1.0),
		"look": (_turned + touch.turned()) * settings.look + keys * deg_to_rad(float(rules.data["player"]["look_key_dps"])) / Rules.TICKS_PER_SECOND,
		"sprint": _held("sprint") or touch.runs,
		"jump": _jumps or touch.jumps() or _held("jump"),
		"harvest": _holds or _taps or touch.strikes() or _held("harvest"),
		"buy": "",
		"tool": _picks,
		"call": _calls,
		"rest": false,
	}
	_picks = ""
	_calls = false
	_turned = Vector2.ZERO
	_jumps = false
	_taps = false
	return out

## A key that is held for the world: one that was down already on the title, on a page or in another window is not, until it is pressed anew.
func _held(action: String) -> bool:
	return _down[action] and Input.is_action_pressed(action)

## Whatever the hands held or had asked for is over.
func _let_go() -> void:
	_holds = false
	for action: String in _down:
		_down[action] = false
	_taps = false
	_jumps = false
	_turned = Vector2.ZERO
	_buys = ""
	_picks = ""
	_calls = false
	_rests = []

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()
		get_tree().quit()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		go_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if is_node_ready():
			if what == NOTIFICATION_APPLICATION_PAUSED:
				music.hush(true)              # the phone rings, or another app is opened
			_let_go()
			touch.let_go()
			save()                        # a phone puts the game away and may never bring it back

## Android's Back: out of the tree, then to the pause screen, and only from there out of the game.
func go_back() -> void:
	if titled:
		if lab.visible:
			show_themes(false)
		elif paused:
			_go_on()                      # out of the settings
		elif not title.step_back():
			get_tree().quit()              # nothing to save: no save is being played
	elif page != "" and not paused:
		if page != "upgrades" or not tree.step_back():
			_go_on()
	elif not paused:
		set_paused(true)
	elif lab.visible:
		show_themes(false)
	else:
		save()
		get_tree().quit()

## Fingers and a key that is being chosen come before everything else; what the pause screen's own buttons take never reaches the world.
func _input(event: InputEvent) -> void:
	if sideways and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		event = event.xformed_by(over.transform.affine_inverse())      # a finger is where it is on the picture as the player sees it: once, here, for all that follows
	if titled and not paused:
		if title.key(event):
			get_viewport().set_input_as_handled()
		return                            # the title's own buttons hear the rest: no finger and no key reaches the world
	if paused and lab.visible:
		if event.is_action_pressed("pause"):
			show_themes(false)            # one page back, on the title as in the game
			get_viewport().set_input_as_handled()
		elif lab.walk(event):
			get_viewport().set_input_as_handled()
	elif paused:
		if sheet.take(event) or sheet.walk(event):
			get_viewport().set_input_as_handled()
	elif page != "":
		if event.is_action_pressed("upgrade") or (page == "map" and event.is_action_pressed("map")) or (page == "tools" and event.is_action_pressed("tools")):      # Tab would walk through the buttons before it got to _unhandled_input; the map's own key shuts the map, and the tools' theirs
			_go_on()
			get_viewport().set_input_as_handled()
		elif page == "tools" and event is InputEventKey and _tool_of(event) != "":      # the five keys take their tools from the page as from the farm; one that is not the player's is refused as a press on it is
			picker.take(_tool_of(event))
			get_viewport().set_input_as_handled()
		elif page == "tools" and picker.walk(event):
			get_viewport().set_input_as_handled()
		return                            # its buttons hear the finger as the mouse the engine makes of it
	elif touch.take(event) or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION):
		get_viewport().set_input_as_handled()       # the engine makes a mouse out of every touch: a button would hear each finger twice

func _unhandled_input(event: InputEvent) -> void:
	if titled:
		if paused and event.is_action_pressed("pause"):
			_go_on()                      # Escape closes the settings, back to the title
		return
	for action: String in _down:              # held, and pressed anew after a page, the pause or another window: no key that was let go elsewhere makes anybody run (#270), jump or strike (#277)
		if event.is_action(action):
			_down[action] = event.is_pressed() and (_down[action] or not event.is_echo()) and not paused and page == ""
	var press := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if press != null and press.button_index == MOUSE_BUTTON_LEFT and press.device != InputEvent.DEVICE_ID_EMULATION:
		var plays := not paused and page == ""
		_holds = press.pressed and plays
		_taps = _taps or _holds
		if press.pressed and plays:
			touch.visible = false             # a real mouse: there are no thumbs on the glass
			catch_mouse()
	elif motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if rules.tick < _deaf_until or motion.screen_relative.length() > NO_HAND:
			return
		_turned -= motion.screen_relative * TURN_PER_PIXEL
	elif press != null and press.pressed and press.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if not paused and page == "":
			_picks = rules.next_tool(-1 if press.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif event is InputEventKey and _tool_of(event) != "":
		_picks = _tool_of(event) if not paused and page == "" else ""
	elif event.is_action_pressed("jump"):
		_jumps = page == "" and not paused       # pressed on the pause page it is for the page: it was kept, and one jumped when the game went on
	elif event.is_action_pressed("pause"):
		if page == "":
			set_paused(not paused)
		elif page != "upgrades" or not tree.step_back():      # out of a chosen node first, then out of the page
			_go_on()
	elif event.is_action_pressed("upgrade") and not paused:
		_press("upgrades")
	elif event.is_action_pressed("map") and not paused:
		_press("map")
	elif event.is_action_pressed("tools") and not paused:
		_press("tools")
	elif event.is_action_pressed("robot") and not paused:
		_press("robot")

## The page of all tools (#296), made when it is first asked for: a farm in which nobody asks has no node of it.
func _make_picker() -> void:
	picker = Picker.new()
	glass.add_child(picker)
	glass.move_child(picker, map.get_index() + 1)
	picker.build()
	picker.begin(rules)
	picker.closed.connect(_go_on)
	picker.picked.connect(func(id: String) -> void:
		_picks = id
		_go_on())
	picker.refused.connect(func(_id: String) -> void: sound.says("refused"))

## The tool whose key this is, or "".
func _tool_of(event: InputEvent) -> String:
	for t: Dictionary in rules.data["tools"]:
		if t.has("key") and event.is_action_pressed("tool_%d" % int(t["key"])):
			return t["id"]
	if event.is_action_pressed("tool_spare"):      # the one without a key of its own that was last in the hand (#296)
		return rules.spare
	return ""

## A page comes from a little nearer in the time of a blink, and can be used from its first frame. It goes at once: whoever closes it wants the farm.
func _opens(page_of: Control) -> void:
	if not smooth:
		return
	if page_of != sheet and page_of != lab:    # (behind the pause page the farm stands, and is still)
		sound.says("page")
	if not glides:
		return
	if _opening != null:
		_opening.custom_step(1.0)              # another one was on its way: it is there
	_opening = create_tween().set_parallel()
	page_of.pivot_offset = page_of.size * 0.5
	page_of.modulate.a = 0.4
	_opening.tween_property(page_of, "modulate:a", 1.0, 0.10)
	if not settings.calm:
		page_of.scale = Vector2.ONE * 1.03
		_opening.tween_property(page_of, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## A button that lies over the world: a tool, or a page. The world goes on behind a page, the hands are on it.
func _press(what: String) -> void:
	if what.begins_with("tool:"):
		_picks = rules.spare if what == "tool:spare" else what.trim_prefix("tool:")
		return
	if what == "robot":                        # to the field the player is in; where that cannot be, nothing
		_calls = page == ""
		return
	if what == "map" and (not rules.keyed() or rules.shut_in()):
		return                            # the world of two rings has no map, and a farm that is still in its enclosure none yet
	page = what
	_rest()
	_show_page()

## The pause screen's button, and a page's. The click that ends it also takes the pointer again; it strikes nothing.
func _go_on() -> void:
	if page != "" and smooth:
		sound.says("page_shut")
	page = ""
	set_paused(false)
	if titled:
		return                            # the settings were open over the title: back to it
	if not touch.visible:
		catch_mouse()

func catch_mouse() -> void:
	if not smooth:
		return                            # Studio's hands have no pointer to catch
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _asked:
		return
	if not _asked:                        # (a browser that is asked twice for one press may answer the second time that it knows of none)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_asked = false
	_deaf_until = rules.tick + DEAF_AFTER_CATCH
	_caught = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func set_paused(on: bool) -> void:
	paused = on
	page = "" if on else page
	_show_page()
	if on:
		_rest()
		sound.hush()
		sheet.for_fingers(touch.visible or (titled and title.by_touch))      # on the title there are no thumbs yet to go by: the finger that opened it says so
		sheet.show_qa(may_qa() and not titled, rules.qa)
		sheet.over_title(titled)
		sheet.show_now()
		sheet.asks = ""
	hud.lit = view.lit()
	hud.show_tick(rules, paused, touch.visible)

## The hands leave the world: the pointer is free and nothing is held any more.
func _rest() -> void:
	_let_go()
	touch.let_go()
	_caught = false
	_asked = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
