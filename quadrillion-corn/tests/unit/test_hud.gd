extends SceneTree
## HUD, stick and number formatting: layout at every supported screen, the stick's
## rules, finger ownership, the modal Upgrade panel, resize and cancel.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")
const Fmt = preload("res://scripts/Fmt.gd")
const Sim = preload("res://scripts/Sim.gd")
const StickLib = preload("res://scripts/Stick.gd")
const HudLib = preload("res://scripts/Hud.gd")

# Visible rectangle (game px) a browser window of this size gets: height 540
# for wider-than-16:9 windows, width 960 for narrower ones ("expand").
func _view(w: float, h: float) -> Vector2:
	var aspect: float = w / h
	return Vector2(540.0 * aspect, 540.0) if aspect >= 960.0 / 540.0 else Vector2(960.0, 960.0 / aspect)

func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e

func _drag(index: int, pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	return e

func _initialize() -> void:
	_run()

func _run() -> void:
	var k := Kit.new("test_hud")
	# --- number formatting -------------------------------------------------------------
	k.eq(Fmt.commas(0), "0", "commas 0")
	k.eq(Fmt.commas(18), "18", "commas 18")
	k.eq(Fmt.commas(3000), "3,000", "commas 3000")
	k.eq(Fmt.commas(1_000_000_000_000), "1,000,000,000,000", "commas one trillion")
	k.eq(Fmt.commas(-1234567), "-1,234,567", "commas negative")
	k.eq(Fmt.money(2400), "$24", "money $24")
	k.eq(Fmt.money(2450), "$24.50", "money cents")
	k.eq(Fmt.money(99999), "$999.99", "money just under 1K stays exact")
	k.eq(Fmt.money(1_240_000), "$12.4K", "money $12.4K")
	k.eq(Fmt.money(1_500_000_000), "$15M", "money $15M")
	k.eq(Fmt.money(100_000_000_000_000), "$1T", "money $1T")
	# --- the stick: pure ------------------------------------------------------------------
	var st := StickLib.new()
	st.layout(Vector2(960, 540), Vector4.ZERO, 0.0)
	var r: float = st.radius
	k.ok(not st.press(1, Vector2(20, 20)), "a touch outside the zone is not the stick's")
	k.ok(st.press(1, st.home), "a touch on the ring takes the stick")
	k.ok(st.active(), "the stick is active")
	k.eq(st.vector, Vector2.ZERO, "touching the middle reads zero (dead zone)")
	st.drag(1, st.center + Vector2(0, -r))
	k.near(st.vector.length(), 1.0, 0.001, "full push up is magnitude 1")
	k.near(st.vector.y, -1.0, 0.001, "pushed up reads y = -1 (up the screen)")
	st.drag(1, st.center + Vector2(r * 0.5, 0))
	k.near(st.vector.x, (0.5 - Defs.STICK_DEADZONE) / (1.0 - Defs.STICK_DEADZONE), 0.001, "half push is rescaled past the dead zone (analog, not a switch)")
	st.drag(1, st.center + Vector2(r * 5.0, 0))
	k.near(st.vector.length(), 1.0, 0.001, "a drag far outside the ring is clamped to magnitude 1")
	k.near(st.knob.distance_to(st.center), r, 0.01, "the knob stays on the ring")
	for deg in [0.0, 37.0, 90.0, 143.0, 211.0, 305.0]:
		var dir := Vector2.from_angle(deg_to_rad(deg))
		st.drag(1, st.center + dir * r * 0.8)
		var ang: float = rad_to_deg(st.vector.angle())
		k.near(fposmod(ang - deg + 180.0, 360.0) - 180.0, 0.0, 0.01, "360-degree analog: %d deg is preserved" % int(deg))
	k.ok(not st.press(2, st.home), "a second finger is not given a second stick")
	k.ok(not st.drag(2, st.center + Vector2(r, 0)), "a drag by another finger does nothing")
	k.ok(not st.release(2), "releasing another finger does not release the stick")
	k.ok(st.active(), "still held by the first finger")
	k.ok(st.release(1), "the owner's release lets go")
	k.eq(st.vector, Vector2.ZERO, "released: exactly zero")
	k.ok(not st.active(), "released: inactive")
	st.press(StickLib.MOUSE, st.home)
	st.drag(StickLib.MOUSE, st.center + Vector2(r, 0))
	st.cancel()
	k.eq(st.vector, Vector2.ZERO, "cancel (focus loss / touch cancel) zeroes the output")
	k.ok(not st.active(), "cancel releases the stick")
	# floating: the ring appears where the thumb lands, kept inside the zone
	var fl := StickLib.new()
	fl.mode = "floating"
	fl.layout(Vector2(960, 540), Vector4.ZERO, 0.0)
	k.ok(fl.press(3, fl.zone.position + Vector2(5, 5)), "floating: a touch in the corner of the zone is accepted")
	k.ok(fl.zone.grow(0.01).encloses(Rect2(fl.center - Vector2(fl.radius, fl.radius), Vector2(fl.radius, fl.radius) * 2.0)), "floating: the ring is moved to stay inside the zone")
	# layout at every supported screen, with safe-area insets
	var windows := {"640x360": Vector2(640, 360), "844x390": Vector2(844, 390), "915x412": Vector2(915, 412), "1024x768": Vector2(1024, 768), "1260x540 (21:9)": Vector2(1260, 540), "1280x720": Vector2(1280, 720)}
	for wname in windows:
		var win: Vector2 = windows[wname]
		var v: Vector2 = _view(win.x, win.y)
		var s2 := StickLib.new()
		var inset := Vector4(0, 24, 18, 24)    # a notch and a home bar
		s2.layout(v, inset, 56.0 / (win.x / v.x))
		k.ok(Rect2(Vector2.ZERO, v).encloses(s2.zone), "%s: the stick zone is on the screen" % wname)
		k.ok(s2.zone.has_point(s2.home), "%s: the ring sits inside its zone" % wname)
		k.ok(s2.home.x + s2.radius <= v.x - inset.y + 0.01 and s2.home.y + s2.radius <= v.y - inset.z + 0.01, "%s: the ring respects the right/bottom safe insets" % wname)
		k.ok(s2.radius <= minf(v.x, v.y) * 0.27 + 0.01, "%s: the ring is at most 27%% of the short side" % wname)
		var css_r: float = s2.radius * (win.x / v.x)
		k.ok(css_r >= 50.0 or s2.radius >= minf(v.x, v.y) * 0.27 - 0.01, "%s: the ring is a comfortable thumb (%.0f css px radius)" % [wname, css_r])
	# --- the HUD ---------------------------------------------------------------------------
	var sim := Sim.new()
	var hud: CanvasLayer = HudLib.new()
	root.add_child(hud)
	hud.bind(sim)
	await process_frame
	for wname in windows:
		var win2: Vector2 = windows[wname]
		var v2: Vector2 = _view(win2.x, win2.y)
		var cps: float = win2.x / v2.x
		hud.view_size = v2
		hud.css_per_px = cps
		sim.enter_area("test_plot")
		hud.layout()
		var screen := Rect2(Vector2.ZERO, v2)
		var parts := {"area": hud.r_area, "money": hud.r_money, "upgrade": hud.r_upgrade, "stick": Rect2(hud.stick.home - Vector2(hud.stick.radius, hud.stick.radius), Vector2(hud.stick.radius, hud.stick.radius) * 2.0)}
		for pn in parts:
			k.ok(screen.encloses(parts[pn]), "%s: %s is on the screen" % [wname, pn])
		var names: Array = parts.keys()
		var clash: Array = []
		for i in names.size():
			for j in range(i + 1, names.size()):
				if (parts[names[i]] as Rect2).intersects(parts[names[j]]):
					clash.append("%s/%s" % [names[i], names[j]])
		k.ok(clash.is_empty(), "%s: no HUD element overlaps another" % wname, )
		k.ok(hud.r_upgrade.position.y >= hud.r_money.end.y, "%s: Upgrade sits directly under the wallet" % wname)
		k.near(hud.r_upgrade.end.x, hud.r_money.end.x, 0.01, "%s: Upgrade is right-aligned with the wallet" % wname)
		k.ok(hud.r_upgrade_hit.size.x * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01 and hud.r_upgrade_hit.size.y * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01, "%s: the Upgrade hit area is >= %d css px (%.0f x %.0f)" % [wname, int(Defs.MIN_TOUCH_CSS_PX), hud.r_upgrade_hit.size.x * cps, hud.r_upgrade_hit.size.y * cps])
		k.ok(hud.r_close_hit.size.x * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01, "%s: the panel's close hit area is >= %d css px" % [wname, int(Defs.MIN_TOUCH_CSS_PX)])
		k.ok(screen.encloses(hud.r_panel), "%s: the Upgrade panel fits the screen (%s in %s)" % [wname, hud.r_panel, v2])
		k.ok(hud.r_panel.encloses(hud.r_sound) and not hud.r_sound.intersects(hud.r_close), "%s: the Sound chip sits inside the panel header, clear of the close button" % wname)
		k.ok(hud.r_panel.encloses(hud.r_reset) and not hud.r_reset.intersects(hud.r_sound) and not hud.r_reset.intersects(hud.r_close), "%s: the Reset chip sits in the header between the title and Sound" % wname)
		k.ok(hud.r_reset.position.x > hud.r_panel.position.x + 140.0, "%s: Reset clears the 'Upgrades' title" % wname)
		k.ok(hud.r_sound_hit.size.x * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01 and hud.r_sound_hit.size.y * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01, "%s: the Sound chip's hit area is >= %d css px" % [wname, int(Defs.MIN_TOUCH_CSS_PX)])
		var cards_ok: bool = hud.r_cards.size() == Defs.UPGRADES.size()
		var smallest: float = 9999.0
		var overlap: bool = false
		for ci in hud.r_cards.size():
			var rc: Rect2 = hud.r_cards[ci]
			if not hud.r_panel.encloses(rc):
				cards_ok = false
			smallest = minf(smallest, minf(rc.size.x, rc.size.y) * cps)
			for cj in range(ci + 1, hud.r_cards.size()):
				if rc.intersects(hud.r_cards[cj]):
					overlap = true
		k.ok(cards_ok and not overlap, "%s: all %d upgrade cards sit inside the panel and none overlaps another" % [wname, Defs.UPGRADES.size()])
		k.ok(smallest >= Defs.MIN_TOUCH_CSS_PX - 0.01, "%s: every upgrade card is a hit area >= %d css px (smallest side %.0f)" % [wname, int(Defs.MIN_TOUCH_CSS_PX), smallest])
		k.ok(hud.r_area.end.y < hud.stick.zone.position.y and hud.r_upgrade.end.y < hud.stick.zone.position.y, "%s: the top panels never reach the thumb zone" % wname)
	# the HUD shows the area's own counts: picked of the initial total, never a global
	sim.enter_area("tutorial")
	hud.view_size = Vector2(960, 540)
	hud.layout()
	k.eq(hud._counts_text(), "0 / 100", "the tutorial shows 0 / 100")
	sim.picked["tutorial"] = 18
	k.eq(hud._counts_text(), "18 / 100", "the count is what was picked up from THIS area")
	sim.enter_area("test_plot")
	k.eq(hud._counts_text(), "0 / 3,000", "the first farm shows its own total, not the tutorial's")
	# tutorial hides what it cannot use
	sim.enter_area("tutorial")
	hud.layout()
	k.ok(hud.show_money and hud.show_upgrade, "Step 19: the tutorial shows the wallet and Upgrade from the first frame")
	k.eq(Fmt.money(sim.money), "$0", "the tutorial wallet is the real $0")
	hud.stick_visible = true
	var up0: Vector2 = hud.r_upgrade_hit.get_center()
	hud.handle(_touch(1, up0, true))
	hud.handle(_touch(1, up0, false))
	k.ok(hud.panel_open, "a tap on Upgrade opens the panel in the tutorial")
	hud.set_panel(false)
	k.ok(not hud.panel_open, "and closing it works")
	# --- the stick through the HUD, panel modality, ownership -------------------------------
	sim.enter_area("test_plot")
	hud.layout()
	hud.stick_visible = true
	hud.last_touch_msec = -100000
	var home: Vector2 = hud.stick.home
	k.ok(hud.handle(_touch(1, home, true)), "a finger on the ring is consumed")
	hud.handle(_drag(1, home + Vector2(hud.stick.radius, 0)))
	k.near(hud.move_vector().x, 1.0, 0.001, "dragging right commands full speed right")
	# a second finger taps Upgrade while the first holds the stick
	var up: Vector2 = hud.r_upgrade_hit.get_center()
	k.ok(hud.handle(_touch(2, up, true)), "the second finger on Upgrade is consumed")
	k.ok(hud.stick.active(), "pressing Upgrade does not disturb the held stick yet")
	hud.handle(_touch(2, up, false))
	k.ok(hud.panel_open, "releasing on Upgrade opens the panel")
	k.ok(not hud.stick.active(), "opening the panel lets go of the stick: a held thumb does not walk under a menu")
	k.eq(hud.move_vector(), Vector2.ZERO, "under the panel the command is zero")
	hud.handle(_touch(1, home, false))
	k.ok(hud.panel_open, "the first finger's late release changes nothing")
	# a tap on the panel body is swallowed, outside it closes
	var body: Vector2 = hud.r_panel.get_center()
	hud.handle(_touch(3, body, true))
	hud.handle(_touch(3, body, false))
	k.ok(hud.panel_open, "a tap on the panel body does not close it")
	hud.handle(_touch(4, Vector2(8, 8) if not hud.r_panel.has_point(Vector2(8, 8)) else Vector2(2, 530), true))
	hud.handle(_touch(4, Vector2(8, 8) if not hud.r_panel.has_point(Vector2(8, 8)) else Vector2(2, 530), false))
	k.ok(not hud.panel_open, "a tap outside the panel closes it")
	hud.set_panel(true)
	var kc := InputEventKey.new()
	kc.keycode = KEY_ESCAPE
	kc.pressed = true
	hud.handle(kc)
	k.ok(not hud.panel_open, "Escape closes the panel")
	hud.handle(_touch(5, hud.r_upgrade_hit.get_center(), true))
	hud.handle(_touch(5, Vector2(100, 300), false))
	k.ok(not hud.panel_open, "pressing Upgrade but releasing elsewhere is not a tap")
	# panel open with the world running: the setting is data
	k.eq(Defs.UPGRADE_PANEL_PAUSES, false, "[draft] the panel does not pause the world")
	# --- resize while held, cancel -----------------------------------------------------------
	hud.stick.mode = "fixed"
	hud.handle(_touch(6, hud.stick.home, true))
	hud.handle(_drag(6, hud.stick.home + Vector2(30, -20)))
	var before: Vector2 = hud.stick.vector
	hud.view_size = Vector2(1200, 540)
	hud.layout()
	k.ok(hud.stick.active(), "a resize while held keeps the stick held")
	k.ok(hud.stick.zone.has_point(hud.stick.home), "after the resize the ring is in the new zone")
	k.ok(hud.stick.vector.length() > 0.0 and before.length() > 0.0, "the held stick still reads a push after a resize")
	hud.cancel_all()
	k.eq(hud.move_vector(), Vector2.ZERO, "cancel_all (focus loss, touch cancel) zeroes the command")
	k.ok(not hud.stick.active(), "cancel_all releases the stick")
	# --- the synthetic-mouse guard -------------------------------------------------------------
	hud.view_size = Vector2(960, 540)
	hud.layout()
	hud.forced = true
	hud.handle(_touch(7, Vector2(10, 10), true))      # a touch somewhere: starts the guard
	hud.handle(_touch(7, Vector2(10, 10), false))
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.position = hud.stick.home
	k.ok(not hud.handle(mb), "a mouse event right after a touch is ignored (browser-synthesised)")
	hud.last_touch_msec = Time.get_ticks_msec() - Defs.SYNTHETIC_MOUSE_GUARD_MSEC - 50
	k.ok(hud.handle(mb), "a mouse press after the guard is a real mouse")
	mb.pressed = false
	hud.handle(mb)
	k.ok(not hud.stick.active(), "the mouse release lets go")
	# --- Reset needs two taps; the first only arms it ---------------------------------------------
	var resets: Array = []
	hud.reset_confirmed.connect(func(): resets.append(1))
	hud.set_panel(true)
	var rc: Vector2 = hud.r_reset_hit.get_center()
	hud.handle(_touch(21, rc, true))
	hud.handle(_touch(21, rc, false))
	k.ok(hud.reset_armed() and resets.is_empty(), "the first tap on Reset only arms it (nothing erased)")
	k.ok(hud.panel_open, "and the panel stays open")
	hud._reset_armed_msec = Time.get_ticks_msec() - int(Defs.RESET_CONFIRM_SECONDS * 1000.0) - 100
	k.ok(not hud.reset_armed(), "the armed state times out")
	hud.handle(_touch(22, rc, true))
	hud.handle(_touch(22, rc, false))
	k.ok(hud.reset_armed() and resets.is_empty(), "after the timeout a tap only arms it again")
	hud.handle(_touch(23, rc, true))
	hud.handle(_touch(23, rc, false))
	k.eq(resets.size(), 1, "the second tap within the window confirms (exactly once)")
	k.ok(not hud.reset_armed() and not hud.panel_open, "and disarms and closes the panel")
	hud.notify("hello", 1.0)
	k.eq(hud._notice, "hello", "a notice can be shown")
	# --- the Sound chip: a tap inside the open panel toggles mute -------------------------------
	var au: Node = root.get_node_or_null("Audio")
	if au != null:
		var was: bool = au.muted
		hud.set_panel(true)
		var chip: Vector2 = hud.r_sound_hit.get_center()
		hud.handle(_touch(11, chip, true))
		hud.handle(_touch(11, chip, false))
		k.ok(au.muted != was, "tapping the Sound chip toggles mute")
		hud.handle(_touch(12, chip, true))
		hud.handle(_touch(12, chip, false))
		k.eq(au.muted, was, "and tapping it again restores it")
		k.ok(hud.panel_open, "the Sound chip does not close the panel")
		hud.set_panel(false)
		au.set_muted(was)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(au.SETTINGS_PATH))
	# --- the carry bubble ------------------------------------------------------------------------
	sim.carried = 0
	k.ok(not hud.carry_visible(), "nothing carried: no bubble by the player")
	sim.carried = 3
	k.ok(hud.carry_visible(), "carrying: the bubble shows")
	quit(k.finish())

func HudStyleLib_pad() -> float:
	return load("res://scripts/HudStyle.gd").PAD
