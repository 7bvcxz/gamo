extends SceneTree
## Step 26: localization. Both languages have exactly the same keys and {placeholders}; every game name resolves
## in both; a missing key falls back to English and never crashes; an invalid locale is refused; compact numbers read
## right in both; the settings file keeps every writer's keys; EVERY character of every Korean string exists in the
## bundled font; and the HUD (gear + Settings modal) lays out without overlap in both languages and owns its input.
const Kit = preload("res://tests/kit.gd")
const Loc = preload("res://scripts/Loc.gd")
const Fmt = preload("res://scripts/Fmt.gd")
const Defs = preload("res://scripts/Defs.gd")
const Sim = preload("res://scripts/Sim.gd")
const Settings = preload("res://scripts/Settings.gd")
const HudLib = preload("res://scripts/Hud.gd")

func _initialize() -> void:
	_run()

func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e

func _tap(hud: CanvasLayer, pos: Vector2) -> void:
	hud.handle(_touch(7, pos, true))
	hud.handle(_touch(7, pos, false))

func _view(w: float, h: float) -> Vector2:
	var aspect: float = w / h
	return Vector2(540.0 * aspect, 540.0) if aspect >= 960.0 / 540.0 else Vector2(960.0, 960.0 / aspect)

func _placeholders(s: String) -> Array:
	var out: Array = []
	var rx := RegEx.new()
	rx.compile("\\{[a-z_]+\\}")
	for m in rx.search_all(s):
		out.append(m.get_string())
	out.sort()
	return out

func _run() -> void:
	var k := Kit.new("test_loc")
	var scratch: String = "user://test_loc_settings.cfg"
	Settings.path = scratch
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	Loc.set_locale("en", false)
	# --- same keys, same placeholders ---------------------------------------------------------------
	var missing_ko: Array = []
	var missing_en: Array = []
	var bad_ph: Array = []
	var empty: Array = []
	for key in Loc.EN:
		if not Loc.KO.has(key):
			missing_ko.append(key)
		elif _placeholders(String(Loc.EN[key])) != _placeholders(String(Loc.KO[key])):
			bad_ph.append(key)
		if String(Loc.EN[key]).strip_edges() == "":
			empty.append(key)
	for key in Loc.KO:
		if not Loc.EN.has(key):
			missing_en.append(key)
		if String(Loc.KO[key]).strip_edges() == "":
			empty.append(key)
	k.eq(missing_ko, [], "every English key has a Korean text")
	k.eq(missing_en, [], "every Korean key has an English text")
	k.eq(bad_ph, [], "both languages use the same {placeholders} for every key")
	k.eq(empty, [], "no empty text in either language")
	k.ok(Loc.EN.size() > 100, "the table is the whole UI (%d keys)" % Loc.EN.size())
	# no Hangul in English, no untranslated copy in Korean (a Korean text must contain Hangul or be a pure symbol/unit)
	var hangul := RegEx.new()
	hangul.compile("[\\x{AC00}-\\x{D7A3}]")
	var en_with_hangul: Array = []
	var ko_without: Array = []
	for key in Loc.KO:
		if hangul.search(String(Loc.EN[key])) != null:
			en_with_hangul.append(key)
		if hangul.search(String(Loc.KO[key])) == null and String(Loc.KO[key]) != String(Loc.EN[key]):
			ko_without.append(key)
	k.eq(en_with_hangul, [], "English texts contain no Hangul")
	k.eq(ko_without, [], "a Korean text without Hangul is only allowed when identical to English (a unit)")
	var same: Array = []
	for key in Loc.KO:
		if String(Loc.KO[key]) == String(Loc.EN[key]):
			same.append(key)
	k.eq(same, [], "no Korean text is left identical to the English one (%s)" % str(same))
	# --- every game name has a key in both languages ---------------------------------------------------
	var gaps: Array = []
	var need: Array = []
	for u: Dictionary in Defs.UPGRADES:
		need.append("up." + String(u["id"]))
	for t: Dictionary in Defs.TOOLS:
		need.append("tool." + String(t["id"]))
		need.append("pattern." + String(t["pattern"]["kind"]))
	need.append("tool.hand")
	need.append("pattern.tug")
	for t: Dictionary in Defs.TALENTS:
		need.append("talent.%s.name" % t["id"])
		need.append("talent.%s.text" % t["id"])
	for role in Defs.ROBOTS:
		need.append("robot." + String(role))
		for u: Dictionary in Defs.ROBOTS[role]["ups"]:
			need.append("rup.%s.%s" % [role, u["id"]])
	for key in need:
		if not Loc.has_key(key, "en") or not Loc.has_key(key, "ko"):
			gaps.append(key)
	k.eq(gaps, [], "every upgrade, tool (all 11), pattern, talent and robot has a name in both languages")
	k.eq(Loc.KO["tool.pitchfork"] + "/" + Loc.KO["tool.rake"] + "/" + Loc.KO["tool.knife"] + "/" + Loc.KO["tool.boomerang"] + "/" + Loc.KO["tool.vacuum"] + "/" + Loc.KO["tool.grenade"] + "/" + Loc.KO["tool.cannon"] + "/" + Loc.KO["tool.laser"] + "/" + Loc.KO["tool.airstrike"] + "/" + Loc.KO["tool.giant_bomb"],
		"쇠스랑/갈퀴/칼/부메랑/진공청소기/유탄발사기/대포/레이저포/공습/대형폭탄", "the ten tools after the hand use the ladder names the issue fixed")
	k.eq(Loc.KO["tool.hand"], "손", "the hand")
	k.eq([Loc.KO["hud.area"], Loc.KO["hud.upgrade"], Loc.KO["tab.tools"], Loc.KO["tab.talents"], Loc.KO["tab.robots"], Loc.KO["tab.world"]], ["옥수수", "강화", "도구", "특성", "로봇", "전체 진행"], "the fixed Korean UI names")
	k.eq([Loc.KO["up.carry_capacity"], Loc.KO["tools.harvest_head"].begins_with("수확"), Loc.KO["tools.collect_head"].begins_with("채집")], ["소지량", true, true], "Carry Capacity / Harvest / Collection")
	# --- t(): placeholders, fallback, unknown keys ----------------------------------------------------
	k.eq(Loc.t("hud.upgrade"), "Upgrade", "English by default (test locale)")
	k.eq(Loc.t("hud.lv", {"n": 7}), "Lv 7", "a named placeholder is filled")
	k.eq(Loc.t("no.such.key"), "no.such.key", "an unknown key returns itself (the test above forbids any in the UI)")
	k.eq(Loc.name_of("tool", "no_such_tool", "Fallback"), "Fallback", "an unknown id uses the supplied fallback name")
	k.eq(Loc.name_of("tool", "no_such_tool"), "no_such_tool", "or its own id")
	# --- locale choice -------------------------------------------------------------------------------------
	k.eq(Loc.from_tag("ko-KR"), "ko", "ko-KR starts Korean")
	k.eq(Loc.from_tag("ko_KR"), "ko", "ko_KR (a POSIX tag) too")
	k.eq(Loc.from_tag("KO"), "ko", "case does not matter")
	k.eq([Loc.from_tag("en-US"), Loc.from_tag(""), Loc.from_tag("fr-FR"), Loc.from_tag("ja-JP"), Loc.from_tag("zh-CN")], ["en", "en", "en", "en", "en"], "every other or unsupported language is English")
	k.ok(not Loc.set_locale("fr", false), "an unsupported locale is refused")
	k.ok(not Loc.set_locale("", false), "an empty locale is refused")
	k.ok(not Loc.set_locale("ko-KR", false), "a tag is not a locale")
	k.eq(Loc.locale, "en", "and the locale is unchanged by a refused change")
	k.eq(Loc.t("hud.upgrade"), "Upgrade", "no crash, still English")
	var heard: Array = []
	var on_changed := func(l: String) -> void: heard.append(l)
	Loc.connect_changed(on_changed)
	k.ok(Loc.set_locale("ko", false), "Korean can be chosen")
	k.eq(Loc.t("hud.upgrade"), "강화", "and text follows at once")
	k.eq(heard, ["ko"], "a change is announced once")
	Loc.set_locale("ko", false)
	k.eq(heard, ["ko"], "choosing the same language again announces nothing")
	# --- numbers ----------------------------------------------------------------------------------------------
	k.eq(Fmt.money(2400), "$24", "Korean: small money exact")
	k.eq(Fmt.money(2450), "$24.50", "Korean: cents under $1,000")
	k.eq(Fmt.money(123_400), "$1,234", "Korean: $1,234 stays exact (the first unit is 만)")
	k.eq(Fmt.money(12_400_000), "$12.4만", "Korean: $124,000 -> $12.4만")
	k.eq(Fmt.money(1_200_000), "$1.2만", "Korean: $12,000 -> $1.2만")
	k.eq(Fmt.money(1_500_000_000), "$1500만", "Korean: $15,000,000 -> $1500만 (1500 x 10^4, never an ambiguous K/M)")
	k.eq(Fmt.money(1_500_000_000, "en"), "$15M", "forced English")
	k.eq(Fmt.money(100_000_000_000_000, "ko"), "$1조", "$10^12 -> $1조")
	k.eq(Fmt.money(100_000_000_000_000, "en"), "$1T", "and in English")
	k.eq(Fmt.compact(1_234), "1,234", "exact below 10,000 in Korean")
	k.eq(Fmt.compact(12_345), "1.2만", "Korean 12,345 -> 1.2만")
	k.eq(Fmt.compact(1_500_000), "150만", "Korean 1.5M -> 150만")
	k.eq(Fmt.compact(250_000_000), "2.5억", "Korean 2.5e8")
	k.eq(Fmt.compact(1_000_000_000_000), "1조", "Korean 10^12 -> 1조 (unambiguous)")
	k.eq(Fmt.compact(1_000_000_000_000, "en"), "1T", "English 10^12 -> 1T")
	k.eq(Fmt.compact(12_345, "en"), "12.3K", "English unchanged")
	k.eq(Fmt.commas(1_000_000_000_000), "1,000,000,000,000", "exact integers are never converted")
	Loc.set_locale("en", false)
	k.eq(Fmt.compact(12_345), "12.3K", "the current language drives the default")
	# --- the settings file: both writers keep each other's keys -------------------------------------------------
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	Settings.write("audio", "muted", true)
	Settings.write("audio", "volume", 0.35)
	Loc.set_locale("ko")                              # persisted
	k.eq(bool(Settings.read("audio", "muted", false)), true, "saving the language keeps the muted flag")
	k.near(float(Settings.read("audio", "volume", 0.0)), 0.35, 0.0001, "and the volume")
	k.eq(String(Settings.read("ui", "locale", "")), "ko", "and the choice is stored in its own section")
	var au: Node = root.get_node_or_null("Audio")
	if au != null:
		au.set_muted(false)                                   # the audio writer saves too
		k.eq(String(Settings.read("ui", "locale", "")), "ko", "saving sound keeps the language")
		k.eq(bool(Settings.read("audio", "muted", true)), false, "and writes its own value")
		au.set_muted(true)
		au._load_settings()
		k.ok(au.muted, "the audio settings load back from the merged file")
		au.set_muted(false)
	var cfg := ConfigFile.new()
	k.eq(cfg.load(scratch), OK, "the file is a valid config")
	k.eq(cfg.get_sections().size(), 2, "with exactly the audio and ui sections")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	k.eq(String(Settings.read("ui", "locale", "none")), "none", "a missing settings file reads as the defaults")
	k.ok(Settings.write("ui", "locale", "en"), "and is created by the first write")
	k.eq(String(Settings.read("ui", "locale", "")), "en", "which reads back")
	# --- font: every character the Korean tables can draw exists in the bundled font ------------------------------
	var font: Font = load(Loc.FONT_PATH)
	k.ok(font != null, "the bundled Korean font loads")
	if font != null:
		var lacking: Array = []
		var seen: Dictionary = {}
		var all_text: String = Loc.NAME_KO + Loc.NAME_EN
		for key in Loc.KO:
			all_text += String(Loc.KO[key])
		for key in Loc.EN:
			all_text += String(Loc.EN[key])
		for u in Fmt.UNITS_KO:
			all_text += String(u[0])
		for u in Fmt.UNITS_EN:
			all_text += String(u[0])
		all_text += "0123456789$%+-/.,: x X()!"
		for i in all_text.length():
			var cp: int = all_text.unicode_at(i)
			if not seen.has(cp):
				seen[cp] = true
				if not font.has_char(cp):
					lacking.append(all_text[i])
		k.eq(lacking, [], "no character of any string is missing from the font (tofu)")
		var base: Font = ThemeDB.fallback_font
		var has_kr: bool = false
		for fb in base.fallbacks:
			if fb == font:
				has_kr = true
		k.ok(has_kr, "the Korean font is installed as a fallback of the default font (HUD, popups, world text, labels)")
		k.ok(base.get_string_size("한국어", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x > 30.0, "Hangul measures as real glyphs in the default font")
	# --- the HUD in both languages --------------------------------------------------------------------------------
	var sim := Sim.new()
	var hud: CanvasLayer = HudLib.new()
	root.add_child(hud)
	hud.bind(sim)
	await process_frame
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
			k.ok(screen.encloses(hud.r_gear), "%s: the gear is on the screen" % tag)
			k.ok(not hud.r_gear.intersects(hud.r_area) and not hud.r_gear.intersects(hud.r_money) and not hud.r_gear.intersects(hud.r_upgrade), "%s: the gear overlaps neither the Area panel, the wallet nor Upgrade" % tag)
			k.ok(hud.r_gear_hit.size.x * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01 and hud.r_gear_hit.size.y * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01, "%s: the gear's hit area is >= %d css px (%.0f x %.0f)" % [tag, int(Defs.MIN_TOUCH_CSS_PX), hud.r_gear_hit.size.x * cps, hud.r_gear_hit.size.y * cps])
			k.ok(not hud.r_gear_hit.intersects(hud.r_money) and not hud.r_gear_hit.intersects(hud.r_upgrade_hit), "%s: the gear's hit area does not overlap the wallet or the Upgrade button" % tag)
			k.ok(screen.encloses(hud.r_set) and screen.encloses(hud.r_set_en_hit) and screen.encloses(hud.r_set_done_hit), "%s: the Settings modal fits the screen" % tag)
			var btns: Array = [hud.r_set_en_hit, hud.r_set_ko_hit, hud.r_set_sound_hit, hud.r_set_shake_hit, hud.r_set_done_hit, hud.r_set_reset_hit, hud.r_conf_cancel_hit, hud.r_conf_reset_hit]
			var clash: Array = []
			btns.remove_at(6); btns.remove_at(6)      # the confirmation is a different modal on top: test_reset checks its buttons
			for i in btns.size():
				for j in range(i + 1, btns.size()):
					if (btns[i] as Rect2).intersects(btns[j]):
						clash.append("%d/%d" % [i, j])
			k.eq(clash, [], "%s: no two Settings hit areas overlap" % tag)
			for b: Rect2 in btns:
				k.ok(b.size.x * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01 and b.size.y * cps >= Defs.MIN_TOUCH_CSS_PX - 0.01, "%s: a Settings hit area is >= 44 css px (%.0f x %.0f)" % [tag, b.size.x * cps, b.size.y * cps])
			# the panel header: tabs and X never overlap, in either language
			var header: Array = [hud.r_tab_up, hud.r_tab_tools, hud.r_tab_talents, hud.r_tab_robots, hud.r_tab_world, hud.r_close]
			var hclash: Array = []
			for i in header.size():
				k.ok(hud.r_panel.encloses(header[i]), "%s: header item %d is inside the panel" % [tag, i])
				for j in range(i + 1, header.size()):
					if (header[i] as Rect2).intersects(header[j]):
						hclash.append("%d/%d" % [i, j])
			k.eq(hclash, [], "%s: tabs and X do not overlap" % tag)
			k.ok(hud.r_panel.encloses(hud.r_respec), "%s: Respec is inside the panel" % tag)
			var area_w: float = hud.r_area.size.x - HudLib_PAD() * 2.0
			var title_w: float = ThemeDB.fallback_font.get_string_size(Loc.t("hud.area"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
			k.ok(title_w < area_w, "%s: the Area title fits its panel" % tag)
	# --- Settings input ownership ------------------------------------------------------------------------------------
	Loc.set_locale("en", false)
	var v2: Vector2 = _view(844, 390)
	hud.view_size = v2
	hud.css_per_px = 844.0 / v2.x
	sim.enter_area("test_plot")
	hud.layout()
	var buys: Array = []
	hud.buy_requested.connect(func(i: int) -> void: buys.append(i))
	k.ok(not hud.settings_open and not hud.modal_open(), "Settings is closed at the start")
	# a held stick is released by opening
	hud.stick_visible = true
	hud.handle(_touch(3, hud.stick.home, true))
	k.ok(hud.stick.active(), "a finger holds the stick")
	_tap(hud, hud.r_gear_hit.get_center())
	k.ok(hud.settings_open and hud.modal_open(), "tapping the gear opens Settings")
	k.ok(not hud.stick.active(), "opening let go of the stick")
	k.eq(hud.move_vector(), Vector2.ZERO, "no movement while Settings is open")
	hud.handle(_touch(3, hud.stick.home, false))
	# keys: a held move key is released by opening and closing
	Input.action_press("move_right", 1.0)
	hud.set_settings(false)
	hud.set_settings(true)
	k.eq(Input.get_action_strength("move_right"), 0.0, "opening Settings released a held move key")
	Input.action_press("move_left", 1.0)
	hud.set_settings(false)
	k.eq(Input.get_action_strength("move_left"), 0.0, "closing released it too")
	hud.set_settings(true)
	# no click-through: a tap on where the Upgrade button / a card are does nothing underneath
	_tap(hud, hud.r_set.position + Vector2(20.0, 8.0))     # an empty spot of the modal (its title row)
	k.ok(hud.settings_open and not hud.panel_open, "a tap inside the modal does not open the Upgrade panel")
	k.eq(buys, [], "nothing was bought")
	hud.set_panel(true)
	k.ok(not hud.panel_open, "the Upgrade panel cannot open over Settings")
	# language buttons switch at once and are persisted
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	_tap(hud, hud.r_set_ko_hit.get_center())
	k.eq(Loc.locale, "ko", "tapping 한국어 switches the language")
	k.ok(hud.settings_open, "and the modal stays open")
	k.eq(String(Settings.read("ui", "locale", "")), "ko", "and persists it")
	_tap(hud, hud.r_set_en_hit.get_center())
	k.eq(Loc.locale, "en", "tapping English switches back")
	# sound
	if au != null:
		var was: bool = au.muted
		_tap(hud, hud.r_set_sound_hit.get_center())
		k.ok(au.muted != was, "the Sound toggle mutes")
		_tap(hud, hud.r_set_sound_hit.get_center())
		k.eq(au.muted, was, "and unmutes")
		k.eq(String(Settings.read("ui", "locale", "")), "en", "sound changes never erase the language")
	# the shake: a switch that is kept
	var shook: bool = Settings.shake
	_tap(hud, hud.r_set_shake_hit.get_center())
	k.ok(Settings.shake != shook and bool(Settings.read("view", "shake", shook)) != shook, "the shake switch turns it over, and that is kept")
	_tap(hud, hud.r_set_shake_hit.get_center())
	k.eq(Settings.shake, shook, "and back")
	k.eq(String(Settings.read("ui", "locale", "")), "en", "without touching the language")
	# an outside tap and Esc close it
	_tap(hud, Vector2(2.0, v2.y - 2.0))
	k.ok(not hud.settings_open, "a tap outside closes Settings")
	hud.set_settings(true)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	hud.handle(esc)
	k.ok(not hud.settings_open, "Esc closes Settings")
	hud.set_settings(true)
	_tap(hud, hud.r_set_done_hit.get_center())
	k.ok(not hud.settings_open, "the Close button closes it")
	# the language change re-translates a showing notice
	hud.notify_key("notice.new")
	Loc.set_locale("ko", false)
	k.eq(hud._notice, "새 게임", "a showing notice follows the language")
	Loc.set_locale("en", false)
	k.eq(hud._notice, "New game", "both ways")
	# Reset lives in Settings (exactly one reset entry, none in the Upgrade panel)
	hud.set_panel(true)
	k.ok(hud.panel_open and not hud.rects().has("reset"), "the Upgrade panel has no Reset entry")
	hud.set_panel(false)
	Loc.disconnect_changed(on_changed)
	au = root.get_node_or_null("Audio")
	if au != null:
		au.set_muted(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	Settings.path = Settings.DEFAULT_PATH
	Loc.set_locale("en", false)
	quit(k.finish())

func HudLib_PAD() -> float:
	return load("res://scripts/HudStyle.gd").PAD
