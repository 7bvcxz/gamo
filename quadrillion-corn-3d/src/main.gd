extends Node3D
## The screen: hands to the rules, and the rules to a picture. It decides nothing.
## The rules step in _physics_process, sixty times a second, whatever the frame rate. Between two ticks only the eye moves (_process).

const Rules := preload("res://src/rules.gd")
const Save := preload("res://src/save.gd")
const WorldView := preload("res://src/view/world_view.gd")
const Hud := preload("res://src/view/hud.gd")
const Touch := preload("res://src/view/touch.gd")
const Pause := preload("res://src/view/pause.gd")
const Upgrades := preload("res://src/view/upgrades.gd")
const Sound := preload("res://src/view/sound.gd")
const Settings := preload("res://src/settings.gd")
const Words := preload("res://src/words.gd")
const Title := preload("res://src/view/title.gd")
const SAVE_EVERY := 600                   # ticks between two saves
const TURN_PER_PIXEL := 0.0022            # radians for one pixel of the mouse
const DEAF_AFTER_CATCH := 6               # ticks after the pointer is taken in which its motion is not the hand's
const NO_HAND := 400.0                    # pixels in one event no hand makes: Chromium tells the way to the window's middle as one, some time after

var rules := Rules.new()
var paused := false
var luck_seed := 0                        # 0: each new game draws its own luck. In Studio the adapter names one, so that two runs can be compared
var title_first := true                   # the game opens on its title. A test that is not about the title says false before the scene is in the tree, and says so
var read_a_save := false                  # the game that runs was read from a save
var left := false                         # Exit was pressed
var quits := true                         # and the program ends then. A test that goes on after it says false, and says so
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
var tree: Control = null                  # view/upgrades.gd
var sound: Node = null                    # view/sound.gd
var page := ""                            # what lies over the world while it goes on: "" or "upgrades". The hands rest, the machine does not
var _turned := Vector2.ZERO               # what the mouse has turned since the last tick, in radians, before the player's own speed
var _holds := false                       # the mouse button is down on the world
var _jumps := false                       # a jump was asked for since the last tick
var _taps := false                        # and a blow: a button that went down and up between two ticks was pressed all the same
var _picks := ""                          # and a tool that was picked
var _buys := ""                           # an upgrade was pressed since the last tick
var _deaf_until := 0                      # the tick from which the mouse turns the head again
var _caught := false                      # the mouse was taken: when it is free again without us, the player pressed Escape

var _on_leave: JavaScriptObject           # the page's own word that it is going away: kept, or it is never called

func _ready() -> void:
	get_tree().auto_accept_quit = false
	if OS.has_feature("web"):
		# a tab that is closed tells the game nothing: the page does, just before
		_on_leave = JavaScriptBridge.create_callback(func(_args: Array) -> void:
			sound.hush()                      # the page's speakers go on without the game; the next tick lets the wind in again
			if touch.tracing:
				JavaScriptBridge.eval("window.__touch_traced = %d; window.__touch_trace = %s" % [touch.traced, touch.trace_text()])
			save())
		JavaScriptBridge.get_interface("window").addEventListener("pagehide", _on_leave)
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _on_leave)
	Words.add_font()
	view = WorldView.new()
	add_child(view)
	var over := CanvasLayer.new()
	add_child(over)
	hud = Hud.new()
	over.add_child(hud)
	hud.build()
	touch = Touch.new()
	over.add_child(touch)
	touch.build()
	touch.tracing = may_qa()
	touch.buttons = {"upgrades": hud.upgrade}
	for id: String in hud.bar.slots:
		touch.buttons["tool:" + id] = hud.bar.slots[id]
	touch.button_wanted.connect(_press)
	hud.upgrade.pressed.connect(_press.bind("upgrades"))
	touch.pause_wanted.connect(set_paused.bind(true))
	touch.wide_wanted.connect(DisplayServer.window_set_mode.bind(DisplayServer.WINDOW_MODE_FULLSCREEN))
	sound = Sound.new()
	add_child(sound)
	sound.build()
	tree = Upgrades.new()
	over.add_child(tree)
	tree.build()
	tree.closed.connect(_go_on)
	tree.wanted.connect(func(id: String) -> void: _buys = id)
	sheet = Pause.new()
	over.add_child(sheet)
	settings.read()
	settings.apply()
	sheet.build(settings)
	sheet.go_on.connect(_go_on)
	sheet.changed.connect(_settings_changed)
	sheet.again_wanted.connect(_begin_again)
	sheet.title_wanted.connect(to_title)
	sheet.qa_wanted.connect(func() -> void: set_qa(not rules.qa))
	sound.gain = settings.gain()
	hud.name_keys(settings)
	get_window().size_changed.connect(_fit)
	_fit()
	rules.qa = _asks_for_qa() and may_qa()
	title = Title.new()
	over.add_child(title)
	title.build()
	title.visible = false
	title.slot_wanted.connect(func(n: int, fresh: bool) -> void: choose(n, fresh))
	title.settings_wanted.connect(set_paused.bind(true))
	title.exit_wanted.connect(leave)
	title.changed.connect(_tell_title)
	over.move_child(title, sheet.get_index())      # the settings lie over it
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
		out.append(Save.peek(Save.slot_path(n, rules.qa)))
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

## A save was chosen on the title: to go on with, or to begin in. Beginning in one that is taken puts what was there beside it (Save.put_away), never away.
func choose(n: int, fresh: bool, by_key := false) -> void:
	if not titled or n < 1 or n > Save.SLOTS:
		return
	slot = n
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
	choose(n, Save.peek(Save.slot_path(n, rules.qa))["is"] != "good", by_key)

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

func _settings_changed() -> void:
	settings.apply()
	settings.write()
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

func save() -> void:
	if titled or slot == 0:
		return                            # nothing has happened yet: the farms on the disk are the farms
	Save.write(rules.to_save(), _path(), Save.now() if stamps else 0)

## The save that is played, and no other: the player's, or the same number's among those of QA access.
func _path() -> String:
	return Save.slot_path(slot, rules.qa)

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
		if slot != 0 and (rules.came_from < rules.ECON or rules.old_land):
			Save.copy_aside(_path())          # the game as the older build left it
	_turned = Vector2.ZERO
	_deaf_until = 0                       # it was counted in the ticks of the game before: a new game begins at 0, and the mouse would not turn the head for as long as the last game was (H-074)
	sound.forget(rules)
	view.build(rules)
	show_now()

## The picture of the rules as they are, whatever they were before.
func show_now() -> void:
	view.resync()
	view.look(1.0, Vector2.ZERO)
	hud.show_tick(rules, paused, touch.visible)
	tree.begin(rules)
	_show_page()

## What lies over the world: the pause screen, the tree, or nothing.
func _show_page() -> void:
	sheet.visible = paused
	if page == "upgrades" and not paused:
		if not tree.visible:
			tree.open()
	else:
		tree.visible = false
	hud.visible = not tree.visible and not titled
	touch.modulate.a = 0.0 if tree.visible else 1.0      # not `visible`: that says whether there are fingers at all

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
		sound.show_tick(rules)            # Studio runs many times faster than anyone could listen
	hud.show_tick(rules, paused, touch.visible)
	tree.show_tick()
	if not smooth:
		_look()

func _process(delta: float) -> void:
	if titled:
		view.vista(delta)
	elif smooth and not paused:
		_look()

func _look() -> void:
	view.look(Engine.get_physics_interpolation_fraction() if smooth else 1.0, (_turned + touch._turned) * settings.look)
	var to: String = view.wanted()
	hud.point(view.camera, view.next_field() if to == "" else Vector3(rules.data[to]["x"], 1.6, rules.data[to]["z"]))

## What the hands say in this tick.
func _want() -> Dictionary:
	if page != "":                        # hands on a page: they neither walk nor strike
		var only := Rules.NOTHING.duplicate()
		only["buy"] = _buys
		_let_go()
		return only
	var keys := Input.get_vector("look_right", "look_left", "look_down", "look_up")
	var out := {
		"move": (Input.get_vector("move_left", "move_right", "move_back", "move_forward") + touch.move).limit_length(1.0),
		"look": (_turned + touch.turned()) * settings.look + keys * deg_to_rad(float(rules.data["player"]["look_key_dps"])) / Rules.TICKS_PER_SECOND,
		"jump": _jumps or touch.jumps() or Input.is_action_pressed("jump"),
		"harvest": _holds or _taps or touch.strikes() or Input.is_action_pressed("harvest"),
		"buy": "",
		"tool": _picks,
	}
	_picks = ""
	_turned = Vector2.ZERO
	_jumps = false
	_taps = false
	return out

## Whatever the hands held or had asked for is over.
func _let_go() -> void:
	_holds = false
	_taps = false
	_jumps = false
	_turned = Vector2.ZERO
	_buys = ""
	_picks = ""

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()
		get_tree().quit()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		go_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if is_node_ready():
			_holds = false
			touch.let_go()
			save()                        # a phone puts the game away and may never bring it back

## Android's Back: out of the tree, then to the pause screen, and only from there out of the game.
func go_back() -> void:
	if titled:
		if paused:
			_go_on()                      # out of the settings
		elif not title.step_back():
			get_tree().quit()              # nothing to save: no save is being played
	elif page != "" and not paused:
		_go_on()
	elif not paused:
		set_paused(true)
	else:
		save()
		get_tree().quit()

## Fingers and a key that is being chosen come before everything else; what the pause screen's own buttons take never reaches the world.
func _input(event: InputEvent) -> void:
	if titled and not paused:
		if title.key(event):
			get_viewport().set_input_as_handled()
		return                            # the title's own buttons hear the rest: no finger and no key reaches the world
	if paused:
		if sheet.take(event):
			get_viewport().set_input_as_handled()
	elif page != "":
		if event.is_action_pressed("upgrade"):      # Tab would walk through the buttons before it got to _unhandled_input
			_go_on()
			get_viewport().set_input_as_handled()
		return                            # its buttons hear the finger as the mouse the engine makes of it
	elif touch.take(event) or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION):
		get_viewport().set_input_as_handled()       # the engine makes a mouse out of every touch: a button would hear each finger twice

func _unhandled_input(event: InputEvent) -> void:
	if titled:
		if paused and event.is_action_pressed("pause"):
			_go_on()                      # Escape closes the settings, back to the title
		return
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
		_jumps = page == ""
	elif event.is_action_pressed("pause"):
		if page != "":
			_go_on()
		else:
			set_paused(not paused)
	elif event.is_action_pressed("upgrade") and not paused:
		_press("upgrades")

## The tool whose key this is, or "".
func _tool_of(event: InputEvent) -> String:
	for i in rules.data["tools"].size():
		if event.is_action_pressed("tool_%d" % (i + 1)):
			return rules.data["tools"][i]["id"]
	return ""

## A button that lies over the world: a tool, or a page. The world goes on behind a page, the hands are on it.
func _press(what: String) -> void:
	if what.begins_with("tool:"):
		_picks = what.trim_prefix("tool:")
		return
	page = what
	_rest()
	_show_page()

## The pause screen's button, and a page's. The click that ends it also takes the pointer again; it strikes nothing.
func _go_on() -> void:
	page = ""
	set_paused(false)
	if titled:
		return                            # the settings were open over the title: back to it
	if not touch.visible:
		catch_mouse()

func catch_mouse() -> void:
	if not smooth:
		return                            # Studio's hands have no pointer to catch
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_deaf_until = rules.tick + DEAF_AFTER_CATCH
	_caught = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func set_paused(on: bool) -> void:
	paused = on
	page = "" if on else page
	_show_page()
	if on:
		_rest()
		sound.hush()
		sheet.for_fingers(touch.visible)
		sheet.show_qa(may_qa() and not titled, rules.qa)
		sheet.over_title(titled)
		sheet.show_now()
		sheet.asks = ""
	hud.show_tick(rules, paused, touch.visible)

## The hands leave the world: the pointer is free and nothing is held any more.
func _rest() -> void:
	_let_go()
	touch.let_go()
	_caught = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
