extends SceneTree
## Step 27: the Reset Game flow. Part 1 is the HUD (Reset lives in Settings, the confirmation is its own modal, only a
## press+release on its Reset button confirms, everything else is a no-op or Cancel). Part 2 runs the real Main scene against
## a scratch save: a late fixture state (tools, golden, talents, robots, Frontier, every recovery file) is erased completely,
## the new game equals a brand-new Sim field for field, language and audio survive, other files are never touched, nothing
## can be written back while the erase is pending or from a stale tab, and a reload finds no old game.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Loc = preload("res://scripts/Loc.gd")
const Sim = preload("res://scripts/Sim.gd")
const Store = preload("res://scripts/SaveStore.gd")
const Settings = preload("res://scripts/Settings.gd")
const HudLib = preload("res://scripts/Hud.gd")

const SAVE := "user://test_reset_save.json"
const OTHER := "user://other_game_save.json"          # a stand-in for another game's / another file's data in the same folder
const SETTINGS := "user://test_reset_settings.cfg"

func _initialize() -> void:
	_run()

func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e

func _tap(hud: CanvasLayer, pos: Vector2, index: int = 7) -> void:
	hud.handle(_touch(index, pos, true))
	hud.handle(_touch(index, pos, false))

func _key(code: int, echo: bool = false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	e.echo = echo
	return e

func _view(w: float, h: float) -> Vector2:
	var aspect: float = w / h
	return Vector2(540.0 * aspect, 540.0) if aspect >= 960.0 / 540.0 else Vector2(960.0, 960.0 / aspect)

func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)

func _clean() -> void:
	for suffix in Store.RECOVERY_SUFFIXES:
		DirAccess.remove_absolute(_abs(SAVE + suffix))
	for f in ["user://other_game_save.json", "user://test_reset_save.json.corrupt-1", SETTINGS]:
		DirAccess.remove_absolute(_abs(f))

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

## A late-game state through the labelled fixture calls and the ordinary sim API (no UI): tools, golden, talents, robots, the Frontier.
func _late(sim: Sim) -> void:
	for nm in ["tutorial", "farm_1", "farm_2", "farm_3", "farm_4"]:
		sim.fixture_clear(nm, 0)
	sim.key_awarded = true
	sim.money = 987_654_321
	for id in ["pitchfork", "rake", "knife", "vacuum"]:
		sim.owned[id] = true
	sim.equipped = {"harvest": "knife", "pickup": "vacuum"}
	sim.golden_earned = 15
	sim.golden = 12
	sim.talents = {"overkill": true, "magnet": true}
	sim.levels[0] = 3
	sim.fixture_frontier(5000)
	sim.frontier.teams = 2
	sim.frontier.fleet = 3
	sim.robots.hire("harvester")
	sim.robots.hire("collector")
	sim.sale_count = 77

func _run() -> void:
	var k := Kit.new("test_reset")
	_clean()
	Settings.path = SETTINGS
	Loc.set_locale("en", false)
	# =========================== Part 1: the HUD ===========================
	var sim := Sim.new()
	var hud: CanvasLayer = HudLib.new()
	root.add_child(hud)
	hud.bind(sim)
	await process_frame
	var emitted: Array = []
	hud.reset_confirmed.connect(func() -> void: emitted.append(1))
	var windows := {"640x360": Vector2(640, 360), "844x390": Vector2(844, 390), "915x412": Vector2(915, 412), "1280x720": Vector2(1280, 720)}
	for lang in ["en", "ko"]:
		Loc.set_locale(lang, false)
		for wname in windows:
			var win: Vector2 = windows[wname]
			var v: Vector2 = _view(win.x, win.y)
			var cps: float = win.x / v.x
			hud.view_size = v
			hud.css_per_px = cps
			sim.enter_area("test_plot")
			hud.layout()
			var tag: String = "%s %s" % [lang, wname]
			var screen := Rect2(Vector2.ZERO, v)
			k.ok(screen.encloses(hud.r_set) and screen.encloses(hud.r_set_reset_hit), "%s: Settings with its Reset row fits the screen" % tag)
			k.ok(hud.r_set.encloses(hud.r_set_reset) and hud.r_set_reset.position.y > hud.r_set_done.end.y + 8.0, "%s: Reset Game is the last row, below the Close button" % tag)
			k.ok(hud.r_set_rule > hud.r_set_done_hit.end.y and hud.r_set_rule < hud.r_set_reset_hit.position.y, "%s: a rule separates Reset from the ordinary controls" % tag)
			for b: Rect2 in [hud.r_set_reset_hit, hud.r_conf_cancel_hit, hud.r_conf_reset_hit]:
				k.ok(b.size.x * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01 and b.size.y * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01, "%s: a reset hit area is >= 44 css px (%.0f x %.0f)" % [tag, b.size.x * cps, b.size.y * cps])
			for other: Rect2 in [hud.r_set_en_hit, hud.r_set_ko_hit, hud.r_set_sound_hit, hud.r_set_done_hit]:
				k.ok(not other.intersects(hud.r_set_reset_hit), "%s: Reset's hit area touches no ordinary control" % tag)
			k.ok(screen.encloses(hud.r_conf) and hud.r_conf.encloses(hud.r_conf_cancel_hit.intersection(hud.r_conf)) and hud.r_conf.encloses(hud.r_conf_reset), "%s: the confirmation fits the screen and holds both buttons" % tag)
			k.ok(not hud.r_conf_cancel_hit.intersects(hud.r_conf_reset_hit) and hud.r_conf_reset.position.x - hud.r_conf_cancel.end.x >= 24.0, "%s: Cancel and Reset are far apart (%.0f px)" % [tag, hud.r_conf_reset.position.x - hud.r_conf_cancel.end.x])
			var text_h: float = ThemeDB.fallback_font.get_multiline_string_size(Loc.t("reset.question"), HORIZONTAL_ALIGNMENT_LEFT, hud._conf_text_w, 16).y
			k.ok(hud._conf_text_pos.y - 16.0 + text_h <= hud.r_conf_cancel.position.y, "%s: the question's lines end above the buttons" % tag)
	# --- the flow ----------------------------------------------------------------------------------
	Loc.set_locale("en", false)
	var v2: Vector2 = _view(844, 390)
	hud.view_size = v2
	hud.css_per_px = 844.0 / v2.x
	sim.enter_area("test_plot")
	hud.layout()
	hud.set_settings(true)
	_tap(hud, hud.r_set_reset_hit.get_center())
	k.ok(hud.confirm_open and hud.settings_open and emitted.is_empty(), "tapping Reset Game only opens the confirmation (nothing reset)")
	# outside tap, a tap on the question, on Settings underneath: nothing
	_tap(hud, Vector2(2.0, 2.0))
	k.ok(hud.confirm_open and hud.settings_open and emitted.is_empty(), "an outside tap neither confirms nor cancels")
	_tap(hud, hud.r_set_done_hit.get_center())
	k.ok(hud.confirm_open and hud.settings_open, "a tap where Settings' Close button is does not reach it")
	# keyboard: nothing confirms; Escape and Enter are Cancel
	hud.handle(_key(KEY_ENTER, true))
	k.ok(hud.confirm_open and emitted.is_empty(), "a repeated (echo) key does nothing")
	hud.handle(_key(KEY_ESCAPE))
	k.ok(not hud.confirm_open and hud.settings_open and emitted.is_empty(), "Escape cancels only the confirmation (Settings stays, nothing reset)")
	hud.open_confirm()
	hud.handle(_key(KEY_ENTER))
	k.ok(not hud.confirm_open and emitted.is_empty(), "Enter is Cancel, never Reset")
	hud.open_confirm()
	hud.handle(_key(KEY_SPACE))
	k.ok(not hud.confirm_open and emitted.is_empty(), "Space is Cancel, never Reset")
	hud.open_confirm()
	hud.handle(_key(KEY_R))
	hud.handle(_key(KEY_Y))
	k.ok(hud.confirm_open and emitted.is_empty(), "no other key confirms")
	# the first moments: a Reset press is not taken (a double tap), and no timeout ever confirms
	_tap(hud, hud.r_conf_reset_hit.get_center())
	k.ok(hud.confirm_open and emitted.is_empty(), "a Reset press right after the modal opened is ignored (double tap)")
	hud._conf_opened_msec -= 600_000
	k.ok(hud.confirm_open and emitted.is_empty(), "waiting never confirms")
	# press on Reset, release elsewhere: nothing; press elsewhere, release on Reset: nothing
	hud.handle(_touch(5, hud.r_conf_reset_hit.get_center(), true))
	hud.handle(_touch(5, hud.r_conf_cancel_hit.get_center(), false))
	k.ok(emitted.is_empty() and hud.confirm_open, "press on Reset + release off it does nothing")
	hud.handle(_touch(5, Vector2(3.0, 3.0), true))
	hud.handle(_touch(5, hud.r_conf_reset_hit.get_center(), false))
	k.ok(emitted.is_empty() and hud.confirm_open, "press off Reset + release on it does nothing")
	# a stale touch: pressed before the modal existed, released on where Reset now is
	hud.close_confirm()
	hud.handle(_touch(9, hud.r_conf_reset_hit.get_center(), true))
	hud.open_confirm()
	hud.handle(_touch(9, hud.r_conf_reset_hit.get_center(), false))
	k.ok(emitted.is_empty() and hud.confirm_open, "a touch that started before the modal cannot confirm it")
	hud._conf_opened_msec -= 600_000
	# a mouse click works too, only on the button
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	hud.last_touch_msec = Time.get_ticks_msec() - Defs.SYNTHETIC_MOUSE_GUARD_MSEC - 50
	mb.position = hud.r_conf_cancel_hit.get_center()
	mb.pressed = true
	hud.handle(mb)
	mb.pressed = false
	hud.handle(mb)
	k.ok(not hud.confirm_open and hud.settings_open and emitted.is_empty(), "a mouse click on Cancel cancels")
	hud.open_confirm()
	hud._conf_opened_msec -= 600_000
	_tap(hud, hud.r_conf_reset_hit.get_center())
	k.eq(emitted.size(), 1, "press + release on Reset confirms exactly once")
	k.ok(not hud.confirm_open and not hud.settings_open and not hud.modal_open(), "and every modal is closed")
	_tap(hud, hud.r_conf_reset_hit.get_center())
	k.eq(emitted.size(), 1, "a second tap in the same place cannot confirm again")
	# closing Settings while the confirmation is up (programmatic) closes the confirmation too
	hud.set_settings(true)
	hud.open_confirm()
	hud.set_settings(false)
	k.ok(not hud.confirm_open, "closing Settings closes the confirmation")
	# the Upgrade panel has no reset
	hud.set_panel(true)
	k.ok(not hud.rects().has("reset"), "the Upgrade panel has no Reset entry")
	hud.set_panel(false)
	hud.queue_free()
	await process_frame

	# =========================== Part 2: Main against a scratch save ===========================
	Loc.set_locale("ko", true)             # persisted in the scratch settings file
	var au: Node = root.get_node_or_null("Audio")
	if au != null:
		au.set_muted(true)
		au.set_volume(0.3)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.persist = true
	main.save_path = SAVE
	main._load_game()
	k.eq(main.load_status, "none", "no save to start")
	var fresh_payload: String = JSON.stringify(Store.payload(Sim.new()))
	var fresh_hash: int = Sim.new().state_hash()
	_late(main.sim)
	k.ok(main.sim.check_invariants().is_empty(), "the late fixture state is consistent: %s" % str(main.sim.check_invariants()))
	k.ok(main.sim.state_hash() != fresh_hash, "the late state differs from a new game")
	k.ok(main.save_now("test"), "late state saved")
	main.sim.money += 5
	k.ok(main.save_now("test"), "saved again (so .bak exists)")
	_write(SAVE + ".legacy.bak", "{\"schema\": 9, \"old\": true}")
	_write(SAVE + ".tmp", "{\"half\"")
	_write(SAVE + ".erased", "{\"schema\": 12}")
	_write(SAVE + ".corrupt-1", "evidence nobody loads")
	_write(OTHER, "{\"another\": \"game\"}")
	k.eq(Store.recovery_files(SAVE).size(), 5, "all five recovery generations exist before the reset")
	var lr: Dictionary = Store.load_file(SAVE)
	k.eq(lr["status"], "ok", "the late save loads: " + str(lr["error"]))
	main._block_save = true                # a fixture's deliberate corruption flag
	main._dev_move = Vector2.RIGHT
	main.sim.emit({"t": "key"})            # an old event still queued
	main._save_t = 999.0                   # an autosave is due
	main.hud.set_settings(true)
	main.hud.open_confirm()
	# the confirmation's Reset button is the only way in
	main.hud._conf_opened_msec -= 600_000
	var saves_before: int = main.saves
	_tap(main.hud, main.hud.r_conf_reset_hit.get_center())
	k.eq(main.resets, 1, "the real confirmation button ran the reset once")
	k.eq(main.reset_state, "ok", "the (synchronous, non-web) erase reported success")
	k.eq(Store.recovery_files(SAVE), [], "every recovery generation (.bak .tmp .legacy.bak .erased and the save) is gone")
	k.ok(FileAccess.file_exists(SAVE + ".corrupt-1"), "quarantined evidence (never auto-loaded) is kept")
	k.ok(FileAccess.file_exists(OTHER), "an unrelated file in the same folder is untouched (sentinel)")
	k.eq(Store.load_file(SAVE)["status"], "none", "a reload finds no old game")
	k.eq(JSON.stringify(Store.payload(main.sim)), fresh_payload, "the whole save payload equals a brand-new game's, field for field")
	k.eq(main.sim.state_hash(), fresh_hash, "and so does the state hash")
	var s: Sim = main.sim
	k.ok(s.area == "tutorial" and s.money == 0 and s.carried == 0 and s.sold == 0 and s.picked.is_empty(), "tutorial, $0, nothing carried/sold/picked")
	k.ok(s.gate_locked() and not s.has_key and not s.key_awarded, "the gate is locked and there is no key")
	k.eq(s.area_total(), 100, "100 planted")
	k.eq(s.area_picked(), 0, "0 / 100 picked")
	k.ok(s.owned.is_empty() and s.equipped == {"harvest": "hand", "pickup": "hand"}, "no tools owned; the hand harvests and collects")
	k.ok(s.golden == 0 and s.golden_earned == 0 and s.talents.is_empty() and s.unlocks.is_empty() and s.golden_sources.is_empty(), "no golden corn, talents or unlocks")
	k.ok(s.robots.bots.is_empty() and s.frontier.teams == 0 and s.frontier.fleet == 0 and s.frontier.sold_units == 0 and s.cleared.is_empty(), "no robots, no Frontier, no cleared areas")
	k.ok(s.check_invariants().is_empty() and s.drain_events().is_empty(), "invariants hold and no old event survived")
	k.ok(not main._block_save and main._dev_move == null and main._save_t == 0.0, "the fixture flags, the stick override and the due autosave are cleared")
	k.ok(not main.hud.modal_open() and not main.hud.confirm_open, "the HUD shows the game, not a modal")
	k.eq(main.saves, saves_before, "the reset itself wrote nothing")
	# language and audio survive
	k.eq(Loc.locale, "ko", "the language survived")
	k.eq(String(Settings.read("ui", "locale", "")), "ko", "and its file entry")
	if au != null:
		k.ok(au.muted and absf(au.volume - 0.3) < 0.001, "mute and volume survived")
	# the new game saves normally and a "reload" gets exactly it
	main.sim.money = 700
	k.ok(main.save_now("test"), "the new game saves")
	var main2: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main2)
	for i in 3:
		await process_frame
	main2.persist = true
	main2.save_path = SAVE
	main2._load_game()
	k.eq(main2.load_status, "ok", "a reload loads the NEW game's save")
	k.eq(main2.sim.money, 700, "with the new game's money, nothing old")
	k.ok(main2.sim.owned.is_empty() and main2.sim.golden == 0, "and none of the old tools / golden corn")
	main2.queue_free()
	# the race: while the erase is not durable nothing is written; a stale tab never writes
	main._reset_gate = true
	k.ok(not main.save_now("race") and Store.recovery_files(SAVE).size() == 1, "save_now is refused while a reset is in flight (the save of 700 is the only file, unchanged)")
	main._save_t = 999.0
	for i in 3:
		await process_frame
	k.eq(main.saves, saves_before + 1, "an autosave due during the pending erase wrote nothing")
	main._reset_gate = false
	main._reset_done(true)
	main.sim.money = 55
	main._on_other_tab_reset()
	k.ok(main.stale_tab and not main.save_now("stale"), "after another tab reset, this tab never writes its old game back")
	k.eq(Store.recovery_files(SAVE), [], "and it removed its own copy of the files")
	main.stale_tab = false
	# repeated reset: the second one is just as clean
	_late(main.sim)
	main.save_now("test")
	main._reset_game()
	main._reset_game()
	k.eq(main.resets, 3, "reset again (the one after a finished reset runs; a reset inside a reset is ignored)")
	k.eq(JSON.stringify(Store.payload(main.sim)), fresh_payload, "a repeated reset gives a brand-new game again")
	k.eq(Store.recovery_files(SAVE), [], "and again leaves no recovery file")
	# a failed erase is reported, not hidden
	main._reset_done(false)
	k.eq(main.reset_state, "failed", "a failed erase says so")
	k.eq(main.hud._notice, Loc.t("notice.reset_failed"), "with the localized notice")
	for key in ["reset.question", "reset.cancel", "reset.confirm", "settings.reset", "notice.resetting", "notice.reset_failed", "notice.other_tab"]:
		k.ok(Loc.has_key(key, "en") and Loc.has_key(key, "ko") and Loc.KO[key] != Loc.EN[key], "%s is translated" % key)
	# --- a damaged main file with a good previous one, through the real game: the refused file is kept, and the good one stays the previous one
	Store.erase_all(SAVE)
	main.sim.money = 700
	main.save_now("test")
	main.sim.money = 701
	main.save_now("test")
	_write(SAVE, "{\"schema\": 1, \"cut short")
	var main3: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main3)
	for n in 3:
		await process_frame
	main3.persist = true
	main3.save_path = SAVE
	main3._load_game()
	k.eq([main3.load_status, main3.sim.money], ["recovered", 700], "a damaged save: the previous one is loaded")
	var refused: Array = []
	for n in DirAccess.open("user://").get_files():
		if n.begins_with(SAVE.get_file() + ".corrupt-") and not n.ends_with("-1"):
			refused.append("user://" + n)
	k.eq(refused.map(func(p: String) -> String: return FileAccess.get_file_as_string(p)), ["{\"schema\": 1, \"cut short"], "and the refused file is kept, as it was")
	k.ok(main3.save_now("test") and Store.load_file(SAVE)["status"] == "ok", "the next save is whole")
	k.eq(Store.load_file(SAVE + ".bak")["status"], "ok", "and the previous save beside it still is")
	for p: String in refused:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	main3.queue_free()
	if au != null:
		au._exit_tree()
	main.queue_free()
	await create_timer(0.35).timeout
	await process_frame
	_clean()
	Loc.set_locale("en", false)
	quit(k.finish())
