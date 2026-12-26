extends CanvasLayer
## The whole HUD: top-left Area Corn, top-right wallet with Upgrade under it,
## the stick bottom-right, an optional carry bubble by the player, and the
## Upgrade panel. Screen space; nothing here writes the simulation.
##
## Layout is computed in `layout()` from the view size and the safe-area insets;
## every rectangle that can be touched is kept (and published to the browser
## tests), and each hit rectangle is padded up to a comfortable touch size.

const Loc = preload("res://scripts/Loc.gd")
const Defs = preload("res://scripts/Defs.gd")
const Fmt = preload("res://scripts/Fmt.gd")
const Areas = preload("res://scripts/Areas.gd")
const Frontier = preload("res://scripts/Frontier.gd")
const Stats = preload("res://scripts/Stats.gd")
const HudStyle = preload("res://scripts/HudStyle.gd")
const AtlasLib = preload("res://scripts/Atlas.gd")
const Settings = preload("res://scripts/Settings.gd")
const StickLib = preload("res://scripts/Stick.gd")

signal upgrade_toggled(open: bool)
signal reset_confirmed
signal buy_requested(index: int)
signal tool_requested(id: String)
signal talent_requested(id: String)
signal robot_requested(role: String, id: String)
signal frontier_requested(kind: String)

var stick: StickLib = StickLib.new()
var panel_open: bool = false
var sim
var view_size: Vector2 = Vector2(960, 540)
var insets: Vector4 = Vector4.ZERO         # top, right, bottom, left (view px)
var css_per_px: float = 1.0                # CSS pixels per view pixel (web), 1 elsewhere
var stick_visible: bool = false            # touch device, or a finger has been down
var forced: bool = false                   # the browser tests / a tester showed it by hand
var last_touch_msec: int = -100000
var carry_at: Vector2 = Vector2(-1000, -1000)
var golden_coming: int = 0           # golden ears still in the air: counted when they arrive (Main, from FxLayer)

var r_area: Rect2
var r_money: Rect2
var r_upgrade: Rect2
var r_upgrade_hit: Rect2
var r_panel: Rect2
var r_close: Rect2
var r_close_hit: Rect2
var show_money: bool = false
var show_upgrade: bool = false

# --- the Settings modal (Step 26): a gear next to the Area Corn panel opens ONE compact modal ---
var settings_open: bool = false
var r_gear: Rect2
var r_gear_hit: Rect2
var r_set: Rect2
var r_set_en: Rect2
var r_set_ko: Rect2
var r_set_en_hit: Rect2
var r_set_ko_hit: Rect2
var r_set_sound: Rect2
var r_set_sound_hit: Rect2
var r_set_shake: Rect2
var r_set_shake_hit: Rect2
var r_set_done: Rect2
var r_set_done_hit: Rect2
var r_set_reset: Rect2              # Step 27: "Reset Game", the last row of Settings, below a rule
var r_set_reset_hit: Rect2
var r_set_rule: float = 0.0         # y of the rule that separates it from the ordinary controls
# the reset confirmation: its own modal on top of Settings. It is confirmed ONLY by a press and release on its Reset button.
var confirm_open: bool = false
var r_conf: Rect2
var r_conf_cancel: Rect2
var r_conf_cancel_hit: Rect2
var r_conf_reset: Rect2
var r_conf_reset_hit: Rect2
var _conf_text_pos: Vector2
var _conf_text_w: float = 100.0
var _conf_opened_msec: int = -100000
var _notice_key: String = ""

var _canvas: Node2D
var _font: Font = ThemeDB.fallback_font
var _owned: Dictionary = {}
var _notice: String = ""
var _notice_until_msec: int = 0
var _money_pulse: float = 0.0
var _pulse: float = 0.0                # touch index -> "upgrade" | "close"
var _dirty: bool = true


class HudCanvas extends Node2D:
	var hud
	func _draw() -> void:
		hud.paint(self)


func _ready() -> void:
	layer = 10
	_font = ThemeDB.fallback_font
	_canvas = HudCanvas.new()
	_canvas.hud = self
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS      # the tool icons are stored at 2 texels per game pixel and drawn smaller
	add_child(_canvas)
	Loc.connect_changed(_on_locale)
	get_viewport().size_changed.connect(_on_resize)
	layout()
	stick_visible = true          # also on a desktop: a mouse player can use the ring (keys never hide it)


## The language changed: every cached width, rectangle and notice is rebuilt now (no reload).
func _on_locale(_l: String) -> void:
	if _notice_key != "":
		_notice = Loc.t(_notice_key)
	layout()
	_sig = -1
	_redraw()


func bind(sim_: Object) -> void:
	sim = sim_
	_on_resize()


# --- layout --------------------------------------------------------------------------

func _on_resize() -> void:
	if is_inside_tree():
		view_size = get_viewport().get_visible_rect().size
	layout()


## `css_per_px` lets "comfortable touch size" be stated in CSS px; on the web it is
## the canvas's CSS width over the view width.
func set_metrics(css_per_px_: float, insets_: Vector4) -> void:
	if absf(css_per_px_ - css_per_px) > 0.001 or insets_ != insets:
		css_per_px = css_per_px_
		insets = insets_
		layout()


func _hit_pad(r: Rect2) -> Rect2:
	var min_px: float = Defs.MIN_TOUCH_CSS_PX / maxf(css_per_px, 0.01)
	var w: float = maxf(r.size.x, min_px)
	var h: float = maxf(r.size.y, min_px)
	return Rect2(r.position - Vector2((w - r.size.x) * 0.5, (h - r.size.y) * 0.5), Vector2(w, h))


func layout() -> void:
	if sim == null:
		return
	var m: float = HudStyle.MARGIN
	var ml: float = m + insets.w
	var mt: float = m + insets.x
	var mr: float = m + insets.y
	var cfg: Dictionary = Defs.HUD_BY_AREA[sim.area]
	show_money = bool(cfg["money"])
	show_upgrade = bool(cfg["upgrade"])
	# Area Corn: title and the small "n / total" on ONE row, a thin bar under them
	var title_w: float = HudStyle.text_width(_font, Loc.t("hud.area"), HudStyle.FONT_NORMAL)
	var count_w: float = HudStyle.text_width(_font, _counts_text(), HudStyle.FONT_SMALL)
	var w: float = maxf(title_w + 18.0 + count_w + HudStyle.PAD * 2.0, 156.0)
	r_area = Rect2(ml, mt, w, 40.0)
	r_gear = Rect2(r_area.end.x + 8.0, mt + 4.0, 32.0, 32.0)
	r_gear_hit = _hit_pad(r_gear)
	# wallet and Upgrade
	var money_w: float = maxf(HudStyle.text_width(_font, Fmt.money(sim.money), HudStyle.FONT_TITLE) + HudStyle.PAD * 2.0, 84.0)
	var bw: float = maxf(money_w, 96.0)
	r_money = Rect2(view_size.x - mr - bw, mt, bw, 32.0)
	r_upgrade = Rect2(view_size.x - mr - bw, mt + 32.0 + HudStyle.GAP, bw, 30.0)
	r_upgrade_hit = _hit_pad(r_upgrade)
	# the stick
	var min_r: float = 56.0 / maxf(css_per_px, 0.01)
	stick.layout(view_size, insets, min_r)
	# the panel: centred, rows sized to fit the shorter screens
	# the upgrades are a grid of tappable cards, two columns: every card is a button big enough for a thumb
	var cols: int = 2
	var rows: int = int(ceil(float(Defs.UPGRADES.size()) / float(cols)))
	var head: float = 34.0
	var avail: float = view_size.y - (mt + insets.z + m) - 4.0
	var min_card: float = Defs.MIN_TOUCH_CSS_PX / maxf(css_per_px, 0.01)        # a card is a button: at least a thumb tall
	var row_h: float = clampf((avail - head - HudStyle.PAD * (float(rows) + 1.0)) / float(rows), min_card, maxf(66.0, min_card))
	var ph: float = head + (row_h + HudStyle.PAD) * float(rows) + HudStyle.PAD
	var pw: float = minf(view_size.x - ml - mr, 640.0)
	r_panel = Rect2((view_size.x - pw) * 0.5, maxf(mt, (view_size.y - ph) * 0.5), pw, ph)
	r_close = Rect2(r_panel.end.x - 30.0, r_panel.position.y + 4.0, 26.0, 26.0)
	r_close_hit = _hit_pad(r_close)
	_layout_settings()
	_row_h = row_h
	r_cards.clear()
	r_card_hits.clear()
	var cw: float = (pw - HudStyle.PAD * float(cols + 1)) / float(cols)
	for k in Defs.UPGRADES.size():
		var cx: float = r_panel.position.x + HudStyle.PAD + float(k % cols) * (cw + HudStyle.PAD)
		var cy: float = r_panel.position.y + head + HudStyle.PAD + float(k / cols) * (row_h + HudStyle.PAD)
		var rc := Rect2(cx, cy, cw, row_h)
		r_cards.append(rc)
		r_card_hits.append(rc)            # the card IS the button: it already fills its cell
	r_tab_up = Rect2(r_panel.position.x + HudStyle.PAD, r_panel.position.y + 4.0, _tab_w("tab.upgrades", 80.0), 26.0)
	r_tab_tools = Rect2(r_tab_up.end.x + 4.0, r_tab_up.position.y, _tab_w("tab.tools", 52.0), 26.0)
	r_tab_talents = Rect2(r_tab_tools.end.x + 4.0, r_tab_up.position.y, _tab_w("tab.talents", 66.0), 26.0)
	r_tab_talents_hit = _hit_pad(r_tab_talents)
	r_tab_robots = Rect2(r_tab_talents.end.x + 4.0, r_tab_up.position.y, _tab_w("tab.robots", 64.0), 26.0)
	r_tab_robots_hit = _hit_pad(r_tab_robots)
	r_tab_world = Rect2(r_tab_robots.end.x + 4.0, r_tab_up.position.y, _tab_w("tab.world", 58.0), 26.0)
	r_tab_world_hit = _hit_pad(r_tab_world)
	# the World tab: two tappable cards (crews, fleet) on the second row; everything else is read-only
	var wy: float = r_panel.position.y + head + HudStyle.PAD + 44.0
	var wcw: float = (pw - HudStyle.PAD * 3.0) / 2.0
	r_world_team = Rect2(r_panel.position.x + HudStyle.PAD, wy, wcw, 46.0)
	r_world_fleet = Rect2(r_world_team.end.x + HudStyle.PAD, wy, wcw, 46.0)
	# the Robots tab: three columns (harvester / collector / hauler); row 0 = hire, then that role's upgrades (at most 5)
	r_robot_cards.clear()
	var rcw: float = (pw - HudStyle.PAD * 4.0) / 3.0
	var rrh: float = (ph - head - HudStyle.PAD * 7.0) / 6.0
	var rcol: int = 0
	for role in Defs.ROBOTS:
		var rx: float = r_panel.position.x + HudStyle.PAD + float(rcol) * (rcw + HudStyle.PAD)
		var ry: float = r_panel.position.y + head + HudStyle.PAD
		r_robot_cards.append({"rect": Rect2(rx, ry, rcw, rrh), "role": role, "id": ""})
		var rrow: int = 1
		for u: Dictionary in Defs.ROBOTS[role]["ups"]:
			r_robot_cards.append({"rect": Rect2(rx, ry + float(rrow) * (rrh + HudStyle.PAD), rcw, rrh), "role": role, "id": u["id"]})
			rrow += 1
		rcol += 1
	# the talent tree: 4 branch columns x 3 tiers of cards, a footer line (counts) and the Respec button
	r_talent_cards.clear()
	var t_foot: float = 30.0
	var tcw: float = (pw - HudStyle.PAD * 5.0) / 4.0
	var tch: float = (ph - head - t_foot - HudStyle.PAD * 3.0) / 3.0
	for td: Dictionary in Defs.TALENTS:
		r_talent_cards.append(Rect2(r_panel.position.x + HudStyle.PAD + float(int(td["col"])) * (tcw + HudStyle.PAD), r_panel.position.y + head + HudStyle.PAD * 0.5 + float(int(td["row"])) * (tch + HudStyle.PAD * 0.5), tcw, tch))
	var respec_w: float = maxf(120.0, HudStyle.text_width(_font, Loc.t("talent.respec"), HudStyle.FONT_SMALL) + 18.0)
	r_respec = Rect2(r_panel.end.x - HudStyle.PAD - respec_w, r_panel.end.y - t_foot - 2.0, respec_w, 26.0)
	r_respec_hit = _hit_pad(r_respec)
	r_tab_up_hit = _hit_pad(r_tab_up)
	r_tab_tools_hit = _hit_pad(r_tab_tools)
	r_tool_cards.clear()
	# Step 23: harvest tools fill two columns (4 rows), the collection tools the third column; the "active" card sits under them
	var tcw3: float = (pw - HudStyle.PAD * 4.0) / 3.0
	var thead: float = 16.0
	var trow_h: float = (ph - head - HudStyle.PAD * 5.0 - thead) / 4.0
	var n_h: int = 0
	var n_p: int = 0
	for t: Dictionary in Defs.TOOLS:
		var ccol: int
		var crow: int
		if t["slot"] == "harvest":
			ccol = n_h % 2
			crow = n_h / 2
			n_h += 1
		else:
			ccol = 2
			crow = n_p
			n_p += 1
		r_tool_cards.append(Rect2(r_panel.position.x + HudStyle.PAD + float(ccol) * (tcw3 + HudStyle.PAD), r_panel.position.y + head + HudStyle.PAD + thead + float(crow) * (trow_h + HudStyle.PAD), tcw3, trow_h))
	r_tool_active = Rect2(r_panel.position.x + HudStyle.PAD + 2.0 * (tcw3 + HudStyle.PAD), r_panel.position.y + head + HudStyle.PAD + thead + 2.0 * (trow_h + HudStyle.PAD), tcw3, trow_h * 2.0 + HudStyle.PAD)
	r_tool_heads = [Rect2(r_panel.position.x + HudStyle.PAD, r_panel.position.y + head + HudStyle.PAD - 2.0, tcw3 * 2.0 + HudStyle.PAD, thead), Rect2(r_panel.position.x + HudStyle.PAD + 2.0 * (tcw3 + HudStyle.PAD), r_panel.position.y + head + HudStyle.PAD - 2.0, tcw3, thead)]
	_dirty = true
	if _canvas != null:
		_canvas.queue_redraw()


## A tab as wide as its (language's) label needs, never narrower than the English design width.
func _tab_w(key: String, min_w: float) -> float:
	return maxf(min_w, HudStyle.text_width(_font, Loc.t(key), HudStyle.FONT_SMALL) + 16.0)


## The Settings modal: title row with the close X, a Language row (two buttons), a Sound row (one toggle), a Close button.
func _layout_settings() -> void:
	# every control's hit area is >= MIN_TOUCH_CSS_PX tall and rows are spaced so those areas never overlap, at any zoom
	var hh: float = maxf(36.0, Defs.MIN_TOUCH_CSS_PX / maxf(css_per_px, 0.01))
	var row_h: float = hh + 6.0
	var head: float = 40.0
	var w: float = minf(view_size.x - HudStyle.MARGIN * 2.0, 400.0)
	var rule_gap: float = 16.0
	var h: float = head + row_h * 3.0 + hh * 0.5 + 10.0 + hh + 6.0 + rule_gap + hh + 8.0
	r_set = Rect2((view_size.x - w) * 0.5, maxf(HudStyle.MARGIN + insets.x, (view_size.y - h) * 0.5), w, h)
	var bw: float = 104.0
	var c1: float = r_set.position.y + head + row_h * 0.5
	var c2: float = c1 + row_h
	var c2b: float = c2 + row_h
	var c3: float = c2b + row_h * 0.5 + hh * 0.5 + 6.0
	r_set_ko = Rect2(r_set.end.x - 14.0 - bw, c1 - 18.0, bw, 36.0)
	r_set_en = Rect2(r_set_ko.position.x - 8.0 - bw, c1 - 18.0, bw, 36.0)
	r_set_sound = Rect2(r_set.end.x - 14.0 - bw, c2 - 18.0, bw, 36.0)
	r_set_shake = Rect2(r_set.end.x - 14.0 - bw, c2b - 18.0, bw, 36.0)
	r_set_done = Rect2(r_set.position.x + (w - 140.0) * 0.5, c3 - 18.0, 140.0, 36.0)
	# Reset Game: the last row, under a rule, with a clear gap to the ordinary controls above it
	r_set_rule = r_set_done_hit_bottom(c3, hh) + rule_gap * 0.5
	var c4: float = c3 + hh * 0.5 + rule_gap + hh * 0.5
	r_set_reset = Rect2(r_set.position.x + (w - 200.0) * 0.5, c4 - 18.0, 200.0, 36.0)
	r_set_reset_hit = _hit_pad(r_set_reset)
	_layout_confirm(hh)
	r_set_en_hit = _hit_pad(r_set_en)
	r_set_ko_hit = _hit_pad(r_set_ko)
	r_set_sound_hit = _hit_pad(r_set_sound)
	r_set_shake_hit = _hit_pad(r_set_shake)
	r_set_done_hit = _hit_pad(r_set_done)


func r_set_done_hit_bottom(c3: float, hh: float) -> float:
	return c3 + hh * 0.5


## The confirmation: a short question (wrapped to its width), then Cancel (left, the default) and Reset (right) with a wide gap.
func _layout_confirm(hh: float) -> void:
	var w: float = minf(view_size.x - HudStyle.MARGIN * 2.0, 380.0)
	_conf_text_w = w - 32.0
	var text_h: float = _font.get_multiline_string_size(Loc.t("reset.question"), HORIZONTAL_ALIGNMENT_LEFT, _conf_text_w, HudStyle.FONT_NORMAL).y
	var h: float = 18.0 + text_h + 18.0 + hh + 16.0
	r_conf = Rect2((view_size.x - w) * 0.5, maxf(HudStyle.MARGIN + insets.x, (view_size.y - h) * 0.5), w, h)
	_conf_text_pos = Vector2(r_conf.position.x + 16.0, r_conf.position.y + 18.0 + float(HudStyle.FONT_NORMAL))
	var by: float = r_conf.end.y - 16.0 - hh * 0.5
	var bw: float = minf(130.0, (w - 48.0) * 0.5)
	r_conf_cancel = Rect2(r_conf.position.x + 16.0, by - 18.0, bw, 36.0)
	r_conf_reset = Rect2(r_conf.end.x - 16.0 - bw, by - 18.0, bw, 36.0)
	r_conf_cancel_hit = _hit_pad(r_conf_cancel)
	r_conf_reset_hit = _hit_pad(r_conf_reset)


var _row_h: float = 24.0
var r_cards: Array = []             # Rect2 per Defs.UPGRADES entry (the card, which is also its hit area)
var r_card_hits: Array = []
var _card_flash: Dictionary = {}    # upgrade index -> time it was bought (a short flash)
var panel_tab: int = 0              # 0 = Upgrades, 1 = Tools, 2 = Talents, 3 = Robots, 4 = World (the 10^12 progress and the Frontier)
var r_tab_world: Rect2
var r_tab_world_hit: Rect2
var r_world_team: Rect2
var r_world_fleet: Rect2
var r_tab_robots: Rect2
var r_tab_robots_hit: Rect2
var r_robot_cards: Array = []       # {rect, role, id} (id "" = the hire card of the role)
var r_tab_talents: Rect2
var r_tab_talents_hit: Rect2
var r_talent_cards: Array = []
var r_respec: Rect2
var r_respec_hit: Rect2
var r_tab_up: Rect2
var r_tab_tools: Rect2
var r_tab_up_hit: Rect2
var r_tab_tools_hit: Rect2
var r_tool_active: Rect2
var r_tool_heads: Array = []
var r_tool_cards: Array = []        # Rect2 per Defs.TOOLS entry (harvest column left, pickup column right)
var _tool_flash: Dictionary = {}


func _counts_text() -> String:
	if sim == null:
		return "0 / 0"
	return "%s / %s" % [Fmt.commas(sim.area_picked()), Fmt.commas(sim.area_total())]


func _audio_node() -> Node:
	return get_node_or_null("/root/Audio") if is_inside_tree() else null


func _sfx(event: String) -> void:
	var a: Node = _audio_node()
	if a != null:
		a.play(event)


## A short line at the bottom of the screen (the save was loaded, was unreadable...).
func notify(text: String, secs: float = 5.0) -> void:
	_notice_key = ""
	_notice = text
	_notice_until_msec = Time.get_ticks_msec() + int(secs * 1000.0)
	_redraw()


## A notice by key: it is re-translated if the language changes while it is showing.
func notify_key(key: String, secs: float = 5.0) -> void:
	notify(Loc.t(key), secs)
	_notice_key = key


func pulse_carry() -> void:
	_pulse = 1.0
	_redraw()


## The wallet swells for a moment when sold corn arrives at the sell point.
func pulse_money() -> void:
	_money_pulse = 1.0
	_redraw()


# --- state --------------------------------------------------------------------------

## True while any modal (the Upgrade panel or Settings) owns the screen: no walking, no clock banked.
func modal_open() -> bool:
	return panel_open or settings_open


func _release_moves() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		if InputMap.has_action(a):
			Input.action_release(a)


## Open or close Settings. Opening/closing lets go of the stick and held movement keys, so nothing walks on
## after the modal goes away; the Upgrade panel and Settings never both open.
func set_settings(open: bool) -> void:
	if open == settings_open or (open and panel_open):
		return
	settings_open = open
	_sfx("ui_open" if open else "ui_close")
	stick.cancel()
	_release_moves()
	_owned.clear()
	if not open:
		confirm_open = false
	if _canvas != null:
		_canvas.queue_redraw()


func set_panel(open: bool) -> void:
	if open == panel_open or (open and settings_open):
		return
	panel_open = open
	_sfx("ui_open" if open else "ui_close")
	if open:
		stick.cancel()           # a held thumb does not walk the player under a menu
		_owned.clear()
	upgrade_toggled.emit(open)
	if _canvas != null:
		_canvas.queue_redraw()


## The stick's command, or zero while the panel is open.
func move_vector() -> Vector2:
	if modal_open():
		return Vector2.ZERO
	return stick.vector


## Focus loss, touch-cancel, a tab going to the background: everything lets go.
func cancel_all() -> void:
	stick.cancel()
	_owned.clear()
	if _canvas != null:
		_canvas.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_all()


## Called every frame; redraws only when what is shown has changed.
func refresh(player_screen: Vector2) -> void:
	if _money_pulse > 0.0:
		_money_pulse = maxf(_money_pulse - get_process_delta_time() * 3.0, 0.0)
		_redraw()
	if _pulse > 0.0:
		_pulse = maxf(_pulse - get_process_delta_time() * 4.0, 0.0)
		_redraw()
	if _notice != "" and Time.get_ticks_msec() > _notice_until_msec:
		_notice = ""
		_redraw()
	for flashes: Dictionary in [_card_flash, _tool_flash]:
		for k in flashes.keys():
			if Time.get_ticks_msec() - int(flashes[k]) >= FLASH_MSEC:
				flashes.erase(k)
	var sig: int = hash([sim.golden, golden_coming, sim.area_picked(), sim.area_total(), sim.money, sim.carried, sim.capacity, panel_open, stick.finger, stick.knob, stick_visible, int(player_screen.x / 2.0), int(player_screen.y / 2.0), sim.area, sim.has_key, int(Time.get_ticks_msec() / 40) if sim.has_key else 0, sim.levels, int(Time.get_ticks_msec() / 60) if (not _card_flash.is_empty() or not _tool_flash.is_empty()) else 0, panel_tab, sim.owned, sim.equipped, sim.golden, sim.talents, settings_open, confirm_open, Loc.locale, sim.held_pop, sim.held_sea, sim.robots.levels, sim.robots.bots.size(), sim.frontier.signature() if panel_tab == 4 else 0, int(Time.get_ticks_msec() / 500) if panel_tab == 4 else 0])
	carry_at = player_screen
	if sig != _sig:
		_sig = sig
		if _area_key != sim.area or _counts_key != _counts_text() or _money_key != sim.money:
			layout()
		_area_key = sim.area
		_counts_key = _counts_text()
		_money_key = sim.money
		_canvas.queue_redraw()


## A bought card shines for this long. While one does the HUD is drawn again every 60 ms; a flash that is over is forgotten, or the
## first card ever bought would keep the HUD drawing for the rest of the game (Studio's gameplay QA found it as wall time in the picture).
const FLASH_MSEC := 450

var _sig: int = 0
var _area_key: String = ""
var _counts_key: String = ""
var _money_key: int = -1


func _redraw() -> void:
	if _canvas != null:
		_canvas.queue_redraw()


# --- input --------------------------------------------------------------------------

## True if the HUD took the event (it must not reach anything else).
func handle(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		last_touch_msec = Time.get_ticks_msec()
		stick_visible = true
		if t.pressed:
			return _press(t.index, t.position)
		return _release(t.index, t.position)
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		last_touch_msec = Time.get_ticks_msec()
		if stick.drag(d.index, d.position):
			_redraw()
			return true
		return _owned.has(d.index)
	# mouse: ignored for a moment after any touch (a browser may synthesise one)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if Time.get_ticks_msec() - last_touch_msec < Defs.SYNTHETIC_MOUSE_GUARD_MSEC:
			return false
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return false
		if mb.pressed:
			return _press(StickLib.MOUSE, mb.position)
		return _release(StickLib.MOUSE, mb.position)
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Time.get_ticks_msec() - last_touch_msec < Defs.SYNTHETIC_MOUSE_GUARD_MSEC:
			return false
		if stick.drag(StickLib.MOUSE, mm.position):
			_redraw()
			return true
		return false
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if confirm_open:
				# Escape and Enter/Space both mean the SAFE answer (Cancel); nothing on the keyboard can confirm a reset
				if k.keycode == KEY_ESCAPE or k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER or k.keycode == KEY_SPACE:
					close_confirm()
				return true
			if k.keycode == KEY_ESCAPE and settings_open:
				set_settings(false)
				return true
			if k.keycode == KEY_ESCAPE and panel_open:
				set_panel(false)
				return true
			if k.keycode == KEY_U and show_upgrade and not settings_open:
				set_panel(not panel_open)
				return true
			pass
	return false


func _press(index: int, pos: Vector2) -> bool:
	if confirm_open:
		# the confirmation owns every pointer: only its two buttons act, an outside tap does nothing (it never cancels
		# and never confirms), and a Reset press during the first moments after it opened is not taken (a double tap)
		if r_conf_cancel_hit.has_point(pos):
			_owned[index] = "cf:cancel"
		elif r_conf_reset_hit.has_point(pos) and Time.get_ticks_msec() - _conf_opened_msec >= CONFIRM_ARM_MSEC:
			_owned[index] = "cf:reset"
		return true
	if settings_open:
		# modal: only its own controls act; a tap outside closes it; everything else is swallowed (no click-through)
		if r_set_done_hit.has_point(pos):
			_owned[index] = "set:close"
		elif r_set_en_hit.has_point(pos):
			_owned[index] = "set:en"
		elif r_set_ko_hit.has_point(pos):
			_owned[index] = "set:ko"
		elif r_set_sound_hit.has_point(pos):
			_owned[index] = "set:sound"
		elif r_set_shake_hit.has_point(pos):
			_owned[index] = "set:shake"
		elif r_set_reset_hit.has_point(pos):
			_owned[index] = "set:reset"
		elif not r_set.has_point(pos):
			_owned[index] = "set:outside"
		return true
	if panel_open:
		if r_tab_up_hit.has_point(pos):
			_owned[index] = "tab:0"
			return true
		if r_tab_tools_hit.has_point(pos):
			_owned[index] = "tab:1"
			return true
		if r_tab_talents_hit.has_point(pos):
			_owned[index] = "tab:2"
			return true
		if r_tab_robots_hit.has_point(pos):
			_owned[index] = "tab:3"
			return true
		if r_tab_world_hit.has_point(pos):
			_owned[index] = "tab:4"
			return true
		if panel_tab == 4:
			if r_world_team.has_point(pos):
				_owned[index] = "world:team"
				return true
			if r_world_fleet.has_point(pos):
				_owned[index] = "world:fleet"
				return true
		if panel_tab == 3:
			for k in r_robot_cards.size():
				if (r_robot_cards[k]["rect"] as Rect2).has_point(pos):
					_owned[index] = "robot:%d" % k
					return true
		if panel_tab == 0:
			for k in r_card_hits.size():
				if (r_card_hits[k] as Rect2).has_point(pos):
					_owned[index] = "card:%d" % k
					return true
		elif panel_tab == 1:
			for k in r_tool_cards.size():
				if (r_tool_cards[k] as Rect2).has_point(pos):
					_owned[index] = "tool:%d" % k
					return true
		else:
			if panel_tab == 2 and r_respec_hit.has_point(pos):
				_owned[index] = "talent:respec"
				return true
			for k in r_talent_cards.size():
				if (r_talent_cards[k] as Rect2).has_point(pos):
					_owned[index] = "talent:%d" % k
					return true
		# the panel is modal: its close button, or a tap outside it, closes it;
		# a tap on the panel itself is swallowed
		if r_close_hit.has_point(pos) or not r_panel.has_point(pos):
			_owned[index] = "close"
		return true
	if r_gear_hit.has_point(pos):
		_owned[index] = "gear"
		return true
	if show_upgrade and r_upgrade_hit.has_point(pos):
		_owned[index] = "upgrade"
		return true
	if stick_visible or forced:
		if stick.press(index, pos):
			_redraw()
			return true
	return false


func _release(index: int, pos: Vector2) -> bool:
	if _owned.has(index):
		var what: String = _owned[index]
		_owned.erase(index)
		if what.begins_with("set:"):
			_release_settings(what.substr(4), pos)
			return true
		if what == "gear":
			if r_gear_hit.has_point(pos):
				set_settings(true)
			return true
		if what.begins_with("cf:"):
			_release_confirm(what.substr(3), pos)
		elif what.begins_with("tab:"):
			var tabn: int = int(what.substr(4))
			if [r_tab_up_hit, r_tab_tools_hit, r_tab_talents_hit, r_tab_robots_hit, r_tab_world_hit][tabn].has_point(pos):
				panel_tab = tabn
				_sfx("ui_tap")
			_redraw()
		elif what.begins_with("world:"):
			var wk: String = what.substr(6)
			if (wk == "team" and r_world_team.has_point(pos)) or (wk == "fleet" and r_world_fleet.has_point(pos)):
				frontier_requested.emit(wk)
				_tool_flash[300 if wk == "team" else 301] = Time.get_ticks_msec()
			_redraw()
		elif what.begins_with("robot:"):
			var rk: int = int(what.substr(6))
			if rk >= 0 and rk < r_robot_cards.size() and (r_robot_cards[rk]["rect"] as Rect2).has_point(pos):
				robot_requested.emit(String(r_robot_cards[rk]["role"]), String(r_robot_cards[rk]["id"]))
				_tool_flash[200 + rk] = Time.get_ticks_msec()
			_redraw()
		elif what == "talent:respec":
			if panel_tab == 2 and r_respec_hit.has_point(pos):
				talent_requested.emit("respec")
				_tool_flash[199] = Time.get_ticks_msec()
			_redraw()
		elif what.begins_with("talent:"):
			var tl: int = int(what.substr(7))
			if tl >= 0 and tl < r_talent_cards.size() and (r_talent_cards[tl] as Rect2).has_point(pos):
				talent_requested.emit(String(Defs.TALENTS[tl]["id"]))
				_tool_flash[100 + tl] = Time.get_ticks_msec()
			_redraw()
		elif what.begins_with("tool:"):
			var tk: int = int(what.substr(5))
			if tk >= 0 and tk < r_tool_cards.size() and (r_tool_cards[tk] as Rect2).has_point(pos):
				tool_requested.emit(String(Defs.TOOLS[tk]["id"]))      # buy / equip / put the hand back: the sim decides
				_tool_flash[tk] = Time.get_ticks_msec()
			_redraw()
		elif what.begins_with("card:"):
			var k: int = int(what.substr(5))
			if k >= 0 and k < r_card_hits.size() and (r_card_hits[k] as Rect2).has_point(pos):
				buy_requested.emit(k)             # a press and a release on the same card: one purchase, no confirmation
				_card_flash[k] = Time.get_ticks_msec()
			_redraw()
		elif what == "upgrade" and r_upgrade_hit.has_point(pos):
			set_panel(true)
		elif what == "close" and (r_close_hit.has_point(pos) or not r_panel.has_point(pos)):
			set_panel(false)
		return true
	if stick.release(index):
		_redraw()
		return true
	return modal_open()


const CONFIRM_ARM_MSEC := 450          # a Reset press this soon after the confirmation opened is ignored


## Opens the confirmation on top of Settings. Anything held lets go first, so no stale touch can reach its buttons.
func open_confirm() -> void:
	if confirm_open or not settings_open:
		return
	_owned.clear()
	stick.cancel()
	_release_moves()
	confirm_open = true
	_conf_opened_msec = Time.get_ticks_msec()
	_sfx("ui_open")
	_redraw()


## Cancel: closes ONLY the confirmation. Settings, the game and every counter stay exactly as they were.
func close_confirm() -> void:
	if not confirm_open:
		return
	confirm_open = false
	_owned.clear()
	_sfx("ui_close")
	_redraw()


## Everything a reset must not leave open or half-pressed (Main calls this before it resets the world).
func reset_view_state() -> void:
	confirm_open = false
	settings_open = false
	panel_open = false
	panel_tab = 0
	_owned.clear()
	_card_flash.clear()
	_tool_flash.clear()
	_pulse = 0.0
	_money_pulse = 0.0
	stick.cancel()
	_release_moves()
	_notice = ""
	_notice_key = ""
	_sig = -1
	layout()
	_redraw()


func _release_confirm(what: String, pos: Vector2) -> void:
	if not confirm_open:
		return                              # the modal went away under the finger: nothing happens
	if what == "cancel":
		if r_conf_cancel_hit.has_point(pos):
			close_confirm()
	elif what == "reset":
		if r_conf_reset_hit.has_point(pos):
			confirm_open = false
			settings_open = false
			_owned.clear()
			_sfx("ui_close")
			_redraw()
			reset_confirmed.emit()          # the ONLY place this is emitted
	_redraw()


func _release_settings(what: String, pos: Vector2) -> void:
	match what:
		"close":
			if r_set_done_hit.has_point(pos):
				set_settings(false)
		"outside":
			if not r_set.has_point(pos):
				set_settings(false)
		"en", "ko":
			if (what == "en" and r_set_en_hit.has_point(pos)) or (what == "ko" and r_set_ko_hit.has_point(pos)):
				_sfx("ui_tap")
				Loc.set_locale(what)              # emits changed -> _on_locale rebuilds every width at once
		"reset":
			if r_set_reset_hit.has_point(pos):
				open_confirm()
		"sound":
			if r_set_sound_hit.has_point(pos):
				var au: Node = _audio_node()
				if au != null:
					au.set_muted(not au.muted)
					_sfx("ui_tap")
		"shake":
			if r_set_shake_hit.has_point(pos):
				Settings.set_shake(not Settings.shake)
				_sfx("ui_tap")
	_redraw()


# --- drawing ------------------------------------------------------------------------

func paint(c: Node2D) -> void:
	if sim == null:
		return
	_paint_area(c)
	_paint_key(c)
	_paint_golden(c)
	if show_money:
		HudStyle.draw_box(c, r_money.grow(4.0 * _money_pulse))
		HudStyle.draw_text(c, _font, Vector2(r_money.position.x, r_money.position.y + 23.0), Fmt.money(sim.money), HudStyle.FONT_TITLE, HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_money.size.x)
	if show_upgrade:
		HudStyle.draw_box(c, r_upgrade, HudStyle.BUTTON_BOX)
		HudStyle.draw_text(c, _font, Vector2(r_upgrade.position.x, r_upgrade.position.y + 21.0), Loc.t("hud.upgrade"), HudStyle.FONT_NORMAL, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r_upgrade.size.x)
	_paint_carry(c)
	if stick_visible or forced:
		c.draw_circle(stick.center, stick.radius, Color(1, 1, 1, 0.10))
		c.draw_arc(stick.center, stick.radius, 0.0, TAU, 48, HudStyle.STICK_RING, 2.0, true)
		c.draw_circle(stick.knob, Defs.STICK_KNOB, HudStyle.STICK_KNOB_FILL)
	_paint_gear(c)
	if panel_open:
		_paint_panel(c)
	if settings_open:
		_paint_settings(c)
	if confirm_open:
		_paint_confirm(c)
	if _notice != "":
		var nw: float = HudStyle.text_width(_font, _notice, HudStyle.FONT_SMALL) + 24.0
		var nr := Rect2((view_size.x - nw) * 0.5, view_size.y - 56.0, nw, 26.0)
		HudStyle.draw_box(c, nr, HudStyle.CHIP_BOX)
		HudStyle.draw_text(c, _font, Vector2(nr.position.x, nr.position.y + 18.0), _notice, HudStyle.FONT_SMALL, HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, nr.size.x)


## The settings gear: a small flat icon beside the Area Corn panel (its hit area is padded to a thumb).
func _paint_gear(c: Node2D) -> void:
	HudStyle.draw_box(c, r_gear, HudStyle.BUTTON_OFF_BOX if settings_open else HudStyle.PANEL_BOX)
	var at: Vector2 = r_gear.get_center()
	for k in 8:
		var a: float = float(k) / 8.0 * TAU
		var d := Vector2(cos(a), sin(a))
		c.draw_line(at + d * 7.0, at + d * 11.5, HudStyle.INK, 4.0)
	c.draw_circle(at, 9.0, HudStyle.INK)
	c.draw_circle(at, 3.6, HudStyle.PANEL)


func _paint_settings(c: Node2D) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, view_size), HudStyle.SCRIM)
	HudStyle.draw_box(c, r_set)
	var x0: float = r_set.position.x + 14.0
	HudStyle.draw_text(c, _font, Vector2(x0, r_set.position.y + 27.0), Loc.t("settings.title"), HudStyle.FONT_TITLE, HudStyle.INK)
	HudStyle.draw_text(c, _font, Vector2(x0, r_set_en.position.y + 24.0), Loc.t("settings.language"), HudStyle.FONT_NORMAL, HudStyle.INK)
	var ko: bool = Loc.is_ko()
	HudStyle.draw_box(c, r_set_en, HudStyle.BUTTON_BOX if not ko else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_set_en.position.x, r_set_en.position.y + 24.0), Loc.NAME_EN, HudStyle.FONT_NORMAL, Color.WHITE if not ko else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_set_en.size.x)
	HudStyle.draw_box(c, r_set_ko, HudStyle.BUTTON_BOX if ko else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_set_ko.position.x, r_set_ko.position.y + 24.0), Loc.NAME_KO, HudStyle.FONT_NORMAL, Color.WHITE if ko else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_set_ko.size.x)
	var au: Node = _audio_node()
	var is_muted: bool = au != null and au.muted
	HudStyle.draw_text(c, _font, Vector2(x0, r_set_sound.position.y + 24.0), Loc.t("settings.sound"), HudStyle.FONT_NORMAL, HudStyle.INK)
	HudStyle.draw_box(c, r_set_sound, HudStyle.BUTTON_OFF_BOX if is_muted else HudStyle.BUTTON_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_set_sound.position.x, r_set_sound.position.y + 24.0), Loc.t("settings.off") if is_muted else Loc.t("settings.on"), HudStyle.FONT_NORMAL, HudStyle.INK if is_muted else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r_set_sound.size.x)
	HudStyle.draw_text(c, _font, Vector2(x0, r_set_shake.position.y + 24.0), Loc.t("settings.shake"), HudStyle.FONT_NORMAL, HudStyle.INK)
	HudStyle.draw_box(c, r_set_shake, HudStyle.BUTTON_BOX if Settings.shake else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_set_shake.position.x, r_set_shake.position.y + 24.0), Loc.t("settings.on") if Settings.shake else Loc.t("settings.off"), HudStyle.FONT_NORMAL, Color.WHITE if Settings.shake else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_set_shake.size.x)
	HudStyle.draw_box(c, r_set_done, HudStyle.BUTTON_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_set_done.position.x, r_set_done.position.y + 24.0), Loc.t("settings.close"), HudStyle.FONT_NORMAL, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r_set_done.size.x)
	c.draw_line(Vector2(x0, r_set_rule), Vector2(r_set.end.x - 14.0, r_set_rule), HudStyle.PANEL_EDGE, 2.0)
	HudStyle.draw_box(c, r_set_reset, HudStyle.DANGER_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_set_reset.position.x, r_set_reset.position.y + 24.0), Loc.t("settings.reset"), HudStyle.FONT_NORMAL, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r_set_reset.size.x)


func _paint_confirm(c: Node2D) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, view_size), HudStyle.SCRIM)
	HudStyle.draw_box(c, r_conf)
	c.draw_multiline_string(_font, _conf_text_pos, Loc.t("reset.question"), HORIZONTAL_ALIGNMENT_LEFT, _conf_text_w, HudStyle.FONT_NORMAL, -1, HudStyle.INK)
	# Cancel is the default: the filled green button with a focus ring; Reset is the destructive red one
	c.draw_rect(r_conf_cancel.grow(4.0), HudStyle.INK, false, 2.0)
	HudStyle.draw_box(c, r_conf_cancel, HudStyle.BUTTON_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_conf_cancel.position.x, r_conf_cancel.position.y + 24.0), Loc.t("reset.cancel"), HudStyle.FONT_NORMAL, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r_conf_cancel.size.x)
	HudStyle.draw_box(c, r_conf_reset, HudStyle.DANGER_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_conf_reset.position.x, r_conf_reset.position.y + 24.0), Loc.t("reset.confirm"), HudStyle.FONT_NORMAL, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r_conf_reset.size.x)


func _paint_area(c: Node2D) -> void:
	HudStyle.draw_box(c, r_area)
	var ix: float = r_area.position.x + HudStyle.PAD
	HudStyle.draw_text(c, _font, Vector2(ix, r_area.position.y + 19.0), Loc.t("hud.area"), HudStyle.FONT_NORMAL, HudStyle.INK)
	HudStyle.draw_text(c, _font, Vector2(ix, r_area.position.y + 19.0), _counts_text(), HudStyle.FONT_SMALL, HudStyle.INK_DIM, HORIZONTAL_ALIGNMENT_RIGHT, r_area.size.x - HudStyle.PAD * 2.0)
	var bar := Rect2(ix, r_area.position.y + 26.0, r_area.size.x - HudStyle.PAD * 2.0, 7.0)
	c.draw_rect(bar, HudStyle.TRACK)
	var frac: float = float(sim.area_picked()) / float(maxi(sim.area_total(), 1))
	if frac > 0.0:
		c.draw_rect(Rect2(bar.position, Vector2(maxf(bar.size.x * frac, 3.0), bar.size.y)), HudStyle.FILL)


## The key, held: a small gold key under the Area Corn panel while the player has it and the gate is still shut. A
## LABELLED PLACEHOLDER drawn from primitives (the supplied sheets have no key; design/ART_PIPELINE.md).
func _paint_key(c: Node2D) -> void:
	if sim == null or not sim.has_key:
		return
	var at := Vector2(r_area.position.x + 22.0, r_area.end.y + 22.0 + 2.0 * sin(float(Time.get_ticks_msec()) * 0.006))
	c.draw_circle(at, 13.0, Color(0, 0, 0, 0.25))
	_paint_item(c, "item/key", at, 24.0)


## A sprite of the world's atlas as a small icon: its drawn pixels, centred on `at`, `h` tall.
func _paint_item(c: Node2D, sname: String, at: Vector2, h: float) -> void:
	var atlas: RefCounted = AtlasLib.get_instance()
	var b: Array = atlas.manifest["sprites"][sname]["content"]
	var src := Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3]))
	var size := Vector2(h * src.size.x / src.size.y, h)
	c.draw_texture_rect_region(atlas.texture(sname), Rect2(at - size * 0.5, size), src)


## The carry count, near the player, only when there is something carried.
func carry_visible() -> bool:
	return sim != null and sim.carried > 0


func _paint_carry(c: Node2D) -> void:
	if not carry_visible():
		return
	var text: String = "%d/%d" % [sim.carried, sim.capacity]
	var w: float = HudStyle.text_width(_font, text, HudStyle.FONT_SMALL) + 16.0
	var r := Rect2(carry_at.x - w * 0.5 + 34.0, carry_at.y - 112.0, w, 22.0).grow(3.0 * _pulse)
	HudStyle.draw_box(c, r, HudStyle.CHIP_BOX)
	var full: bool = sim.carried >= sim.capacity
	HudStyle.draw_text(c, _font, Vector2(r.position.x, r.position.y + 16.0), text, HudStyle.FONT_SMALL, Color("#a03a1a") if full else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _paint_panel(c: Node2D) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, view_size), HudStyle.SCRIM)
	HudStyle.draw_box(c, r_panel)
	HudStyle.draw_box(c, r_tab_up, HudStyle.BUTTON_BOX if panel_tab == 0 else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_tab_up.position.x, r_tab_up.position.y + 19.0), Loc.t("tab.upgrades"), HudStyle.FONT_SMALL, Color.WHITE if panel_tab == 0 else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_tab_up.size.x)
	HudStyle.draw_box(c, r_tab_tools, HudStyle.BUTTON_BOX if panel_tab == 1 else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_tab_tools.position.x, r_tab_tools.position.y + 19.0), Loc.t("tab.tools"), HudStyle.FONT_SMALL, Color.WHITE if panel_tab == 1 else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_tab_tools.size.x)
	HudStyle.draw_box(c, r_tab_talents, HudStyle.BUTTON_BOX if panel_tab == 2 else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_tab_talents.position.x, r_tab_talents.position.y + 19.0), Loc.t("tab.talents"), HudStyle.FONT_SMALL, Color.WHITE if panel_tab == 2 else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_tab_talents.size.x)
	HudStyle.draw_box(c, r_tab_robots, HudStyle.BUTTON_BOX if panel_tab == 3 else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_tab_robots.position.x, r_tab_robots.position.y + 19.0), Loc.t("tab.robots"), HudStyle.FONT_SMALL, Color.WHITE if panel_tab == 3 else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_tab_robots.size.x)
	HudStyle.draw_box(c, r_tab_world, HudStyle.BUTTON_BOX if panel_tab == 4 else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_tab_world.position.x, r_tab_world.position.y + 19.0), Loc.t("tab.world"), HudStyle.FONT_SMALL, Color.WHITE if panel_tab == 4 else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_tab_world.size.x)
	if panel_tab == 2:
		# the golden corn you hold, bottom-left of the panel (the header is full)
		var gy: float = r_panel.end.y - 18.0
		_paint_star(c, Vector2(r_panel.position.x + HudStyle.PAD + 12.0, gy), 9.0)
		HudStyle.draw_text(c, _font, Vector2(r_panel.position.x + HudStyle.PAD + 26.0, gy + 5.0), "x %d" % sim.golden, HudStyle.FONT_NORMAL, HudStyle.INK)
	HudStyle.draw_box(c, r_close, HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_close.position.x, r_close.position.y + 19.0), "X", HudStyle.FONT_NORMAL, HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_close.size.x)
	if panel_tab == 0:
		for k in Defs.UPGRADES.size():
			_paint_card(c, k)
	elif panel_tab == 1:
		_paint_tool_heads(c)
		for k in Defs.TOOLS.size():
			_paint_tool(c, k)
	elif panel_tab == 2:
		# the links first (they run card centre to card centre, so the cards painted over them hide the middle of each line)
		_paint_tree_extras(c)
		for k in Defs.TALENTS.size():
			_paint_talent(c, k)
	elif panel_tab == 3:
		for k in r_robot_cards.size():
			_paint_robot(c, k)
	else:
		_paint_world(c)


## The World tab: the progress toward all 10^12 ears (the ONLY place it is shown -- never in the main HUD), the Frontier's two purchases, its
## throughput and a plainly labelled DRAFT estimate, and the pipeline's three stocks. Compact numbers throughout (Fmt.compact).
func _paint_world(c: Node2D) -> void:
	var f = sim.frontier
	var x0: float = r_panel.position.x + HudStyle.PAD
	var wfull: float = r_panel.size.x - HudStyle.PAD * 2.0
	var y0: float = r_panel.position.y + 34.0 + HudStyle.PAD
	var gp: int = f.global_picked()
	HudStyle.draw_text(c, _font, Vector2(x0, y0 + 14.0), Loc.t("world.title"), HudStyle.FONT_NORMAL, HudStyle.INK)
	HudStyle.draw_text(c, _font, Vector2(x0, y0 + 14.0), "%s / %s" % [Fmt.compact(gp), Fmt.compact(Areas.TOTAL)], HudStyle.FONT_NORMAL, HudStyle.INK, HORIZONTAL_ALIGNMENT_RIGHT, wfull)
	var bar := Rect2(x0, y0 + 22.0, wfull, 10.0)
	c.draw_rect(bar, Color(0.1, 0.1, 0.1, 0.35))
	var frac: float = float(gp) / float(Areas.TOTAL)
	c.draw_rect(Rect2(bar.position, Vector2(maxf(bar.size.x * frac, 3.0 if gp > 0 else 0.0), bar.size.y)), Color("#4caf2a"))
	if f.complete:
		HudStyle.draw_text(c, _font, Vector2(x0 + 130.0, y0 + 14.0), Loc.t("world.all"), HudStyle.FONT_SMALL, Color("#2a7a12"))
	if not f.unlocked():
		var lk := Rect2(x0, r_world_team.position.y, wfull, 46.0)
		HudStyle.draw_box(c, lk, HudStyle.PANEL_BOX)
		c.draw_circle(Vector2(lk.position.x + 24.0, lk.position.y + 23.0), 9.0, Color(0.8, 0.65, 0.2))
		c.draw_rect(Rect2(lk.position.x + 15.0, lk.position.y + 24.0, 18.0, 13.0), Color(0.9, 0.72, 0.2))
		HudStyle.draw_text(c, _font, Vector2(lk.position.x + 46.0, lk.position.y + 28.0), Loc.t("world.locked"), HudStyle.FONT_SMALL, HudStyle.INK)
		return
	for card in [["team", r_world_team], ["fleet", r_world_fleet]]:
		var r: Rect2 = card[1]
		var is_team: bool = card[0] == "team"
		var cost: int = f.team_cost() if is_team else f.fleet_cost()
		var can: bool = cost >= 0 and sim.money >= cost
		var fl: float = 0.0
		var fk: int = 300 if is_team else 301
		if _tool_flash.has(fk):
			fl = clampf(1.0 - float(Time.get_ticks_msec() - int(_tool_flash[fk])) / float(FLASH_MSEC), 0.0, 1.0)
		HudStyle.draw_box(c, r.grow(2.0 * fl), HudStyle.PANEL_BOX)
		var title: String = Loc.t("world.crews", {"a": f.teams, "b": int(Defs.FRONTIER["teams_max"])}) if is_team else Loc.t("world.fleet", {"a": f.fleet, "m": Fmt.compact(f.fleet_mult())})
		HudStyle.draw_text(c, _font, Vector2(r.position.x + 10.0, r.position.y + 20.0), title, HudStyle.FONT_NORMAL, HudStyle.INK)
		var sub: String = Loc.t("world.crew_sub") if is_team else Loc.t("world.fleet_sub", {"n": int(Defs.FRONTIER["fleet_base"])})
		HudStyle.draw_text(c, _font, Vector2(r.position.x + 10.0, r.position.y + 38.0), sub, HudStyle.FONT_SMALL - 2, HudStyle.INK_DIM)
		var price: String = Loc.t("hud.full") if cost < 0 else Fmt.money(cost)
		HudStyle.draw_text(c, _font, Vector2(r.position.x, r.position.y + 20.0), price, HudStyle.FONT_NORMAL, Color("#2a7a12") if can else (HudStyle.INK_DIM if cost < 0 else Color("#a03a1a")), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10.0)
		if can:
			c.draw_rect(r.grow(-1.0), HudStyle.FILL, false, 3.0)
	var ry: float = r_world_team.end.y + HudStyle.PAD + 6.0
	var rt: Dictionary = f.rates()
	HudStyle.draw_text(c, _font, Vector2(x0, ry + 12.0), Loc.t("world.rate", {"n": "0" if f.teams == 0 else Fmt.compact(int(rt["min"]))}), HudStyle.FONT_NORMAL, HudStyle.INK)
	var eta: int = f.eta_seconds()
	var eta_text: String = "" if (eta < 0 or f.complete or f.picked >= Frontier.catalog_total()) else Loc.t("world.eta", {"n": Fmt.compact(maxi(eta / 3600, 1))})
	HudStyle.draw_text(c, _font, Vector2(x0, ry + 12.0), eta_text, HudStyle.FONT_SMALL, HudStyle.INK_DIM, HORIZONTAL_ALIGNMENT_RIGHT, wfull)
	HudStyle.draw_text(c, _font, Vector2(x0, ry + 32.0), Loc.t("world.regions", {"n": Fmt.compact(f.cleared_regions)}), HudStyle.FONT_SMALL, HudStyle.INK)
	# the pipeline: standing -> ground -> carried -> sold (bars scale to the buffer; sold is a running total)
	var by: float = ry + 44.0
	var buf: float = float(maxi(f.buffer(), 1))
	var stages: Array = [["world.ground", float(f.ground()) / buf, Color("#c9a227")], ["world.carried", float(f.carried()) / buf, Color("#d98b2b")]]
	var bx: float = x0
	for st: Array in stages:
		c.draw_rect(Rect2(bx, by, 150.0, 10.0), Color(0.1, 0.1, 0.1, 0.35))
		c.draw_rect(Rect2(bx, by, 150.0 * clampf(float(st[1]), 0.0, 1.0), 10.0), st[2] if float(st[1]) < 0.98 else Color(0.85, 0.15, 0.12))
		HudStyle.draw_text(c, _font, Vector2(bx, by + 24.0), Loc.t(String(st[0])), HudStyle.FONT_SMALL - 2, HudStyle.INK_DIM)
		bx += 170.0
	HudStyle.draw_text(c, _font, Vector2(bx, by + 10.0), Loc.t("world.sold", {"n": Fmt.compact(f.sold_units)}), HudStyle.FONT_SMALL, HudStyle.INK)


## A robot card. Column header (id ""): the role, how many work in this area and the price of the next one. Others: one upgrade of that
## role (name, level, price). Green outline = affordable; red price = not yet; MAX / FULL when nothing more can be bought.
func _paint_robot(c: Node2D, k: int) -> void:
	var cd: Dictionary = r_robot_cards[k]
	var r: Rect2 = cd["rect"]
	var role: String = cd["role"]
	var id: String = cd["id"]
	var flash: float = 0.0
	if _tool_flash.has(200 + k):
		flash = clampf(1.0 - float(Time.get_ticks_msec() - int(_tool_flash[200 + k])) / float(FLASH_MSEC), 0.0, 1.0)
	var cost: int = 0
	var title: String = ""
	var right: String = ""
	var hire: bool = id == ""
	if hire:
		cost = sim.robots.hire_cost(role, sim.area)
		title = "%s %d/%d" % [Loc.t("robot." + role), sim.robots.count(role, sim.area), int(Defs.ROBOTS[role]["max"])]
		right = Loc.t("hud.full") if cost < 0 else Fmt.money(cost)
	else:
		cost = sim.robots.upgrade_cost(role, id)
		var nm: String = id
		for u: Dictionary in Defs.ROBOTS[role]["ups"]:
			if u["id"] == id:
				nm = Loc.name_of("rup", role + "." + id, String(u["name"]))
		title = "%s %s" % [nm, Loc.t("hud.lv", {"n": sim.robots.level(role, id)})]
		right = Loc.t("hud.max") if cost < 0 else Fmt.money(cost)
	var can: bool = cost >= 0 and sim.money >= cost and (sim.robots.available(sim.area) if hire else sim.robots.has_role(role))
	var tint: Color = Defs.ROBOT_COLORS[role]
	HudStyle.draw_box(c, r.grow(2.0 * flash), HudStyle.PANEL_BOX)
	if hire:
		c.draw_rect(Rect2(r.position.x + 4.0, r.position.y + 4.0, 6.0, r.size.y - 8.0), tint)
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 14.0, r.position.y + r.size.y * 0.5 + 5.0), title, HudStyle.FONT_SMALL, HudStyle.INK)
	HudStyle.draw_text(c, _font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 5.0), right, HudStyle.FONT_SMALL, Color("#2a7a12") if can else (HudStyle.INK_DIM if cost < 0 else Color("#a03a1a")), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0)
	if can:
		c.draw_rect(r.grow(-1.0), HudStyle.FILL, false, 3.0)


## A five-point gold star (the golden corn mark, also over golden plants in the world).
func _paint_star(c: Node2D, at: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var ang: float = -PI / 2.0 + float(k) / 10.0 * TAU
		pts.append(at + Vector2(cos(ang), sin(ang)) * (r if k % 2 == 0 else r * 0.45))
	c.draw_colored_polygon(pts, Color("#ffd23f"))
	c.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("#9a6a12"), 1.5)


## One talent card of the tree. Learned = filled green (tap to forget, refunds its cost); available = green outline; locked = dimmed with
## the missing prerequisite named; a red cost = not enough golden yet. The text is split over two lines to fit the narrow card.
func _paint_talent(c: Node2D, k: int) -> void:
	var t: Dictionary = Defs.TALENTS[k]
	var r: Rect2 = r_talent_cards[k]
	var on: bool = sim.talents.has(t["id"])
	var miss: Array = [] if on else sim.missing_req(String(t["id"]))
	var locked: bool = not miss.is_empty()
	var can: bool = sim.can_learn(String(t["id"]))
	var flash: float = 0.0
	if _tool_flash.has(100 + k):
		flash = clampf(1.0 - float(Time.get_ticks_msec() - int(_tool_flash[100 + k])) / float(FLASH_MSEC), 0.0, 1.0)
	HudStyle.draw_box(c, r.grow(2.0 * flash), HudStyle.BUTTON_BOX if on else HudStyle.PANEL_BOX)
	var ink: Color = Color.WHITE if on else (Color(HudStyle.INK, 0.45) if locked else HudStyle.INK)
	var fs: int = HudStyle.FONT_SMALL - 2
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 6.0, r.position.y + 14.0), Loc.t("talent.%s.name" % t["id"]), HudStyle.FONT_SMALL - 1, ink)
	var ttext: String = Loc.t("talent.%s.text" % t["id"])
	var words: PackedStringArray = ttext.split(" ")
	var l1: String = ""
	var l2: String = ""
	var half: int = ttext.length() / 2
	for w in words:
		if l1.length() < half:
			l1 += ("" if l1 == "" else " ") + w
		else:
			l2 += ("" if l2 == "" else " ") + w
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 6.0, r.position.y + 28.0), l1, fs, ink)
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 6.0, r.position.y + 40.0), l2, fs, ink)
	var status: String
	if on:
		status = Loc.t("talent.active")
	elif locked:
		status = Loc.t("talent.needs", {"name": Loc.t("talent.%s.name" % String(miss[0]))})
	else:
		status = Loc.t("talent.learn")
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 6.0, r.end.y - 6.0), status, fs, ink if (on or locked or can) else Color("#a03a1a"))
	_paint_star(c, Vector2(r.end.x - 30.0, r.position.y + 10.0), 6.0)
	HudStyle.draw_text(c, _font, Vector2(r.position.x, r.position.y + 14.0), "%d" % int(t["cost"]), HudStyle.FONT_SMALL, ink if (on or can) else Color("#a03a1a"), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 6.0)
	if can:
		c.draw_rect(r.grow(-1.0), HudStyle.FILL, false, 3.0)


## Prerequisite links between the cards (drawn under them), the lifetime count (found / 15) kept apart from the unspent points, and Respec.
func _paint_tree_extras(c: Node2D) -> void:
	for k in Defs.TALENTS.size():
		for rq in Defs.TALENTS[k]["req"]:
			var j: int = -1
			for q in Defs.TALENTS.size():
				if Defs.TALENTS[q]["id"] == rq:
					j = q
			var a: Rect2 = r_talent_cards[j]
			var b: Rect2 = r_talent_cards[k]
			var col: Color = Color("#3c8f3a") if sim.talents.has(rq) else Color("#8a6a3a")
			var p0: Vector2 = a.get_center()
			var p1: Vector2 = b.get_center()
			c.draw_line(p0, p1, col, 3.0)
	var foot_y: float = r_respec.position.y + 18.0
	HudStyle.draw_text(c, _font, Vector2(r_panel.position.x + HudStyle.PAD + 66.0, foot_y), Loc.t("talent.footer", {"found": sim.golden_earned, "cap": int(Defs.GOLDEN["cap"]), "unspent": sim.golden, "spent": sim.talent_spent()}), HudStyle.FONT_SMALL, HudStyle.INK)
	var any: bool = not sim.talents.is_empty()
	HudStyle.draw_box(c, r_respec, HudStyle.BUTTON_BOX if any else HudStyle.BUTTON_OFF_BOX)
	HudStyle.draw_text(c, _font, Vector2(r_respec.position.x, r_respec.position.y + 18.0), Loc.t("talent.respec"), HudStyle.FONT_SMALL, Color.WHITE if any else HudStyle.INK, HORIZONTAL_ALIGNMENT_CENTER, r_respec.size.x)


## The golden corn count, beside the key while the player has any (or has ever had any).
func _paint_products(c: Node2D) -> void:
	if sim == null or not sim.processor_active():
		return
	var y: float = r_area.end.y + (46.0 if sim.golden_earned > 0 else 24.0)
	var x: float = r_area.position.x + 8.0
	# a tub of popcorn, a tub of the seasoned kind. Counts beside them; the bag is bounded, so a full bag turns red.
	var full: bool = sim.held_pop + sim.held_sea >= int(Defs.PROCESSOR["hold_cap"])
	_paint_item(c, "item/popcorn", Vector2(x + 5.0, y - 1.0), 22.0)
	HudStyle.draw_text(c, _font, Vector2(x + 18.0, y + 5.0), "x %d" % sim.held_pop, HudStyle.FONT_SMALL, Color("#c0302a") if full else HudStyle.INK)
	if sim.seasoning_on():
		_paint_item(c, "item/seasoned", Vector2(x + 74.0, y - 1.0), 22.0)
		HudStyle.draw_text(c, _font, Vector2(x + 88.0, y + 5.0), "x %d" % sim.held_sea, HudStyle.FONT_SMALL, Color("#c0302a") if full else HudStyle.INK)


func _paint_golden(c: Node2D) -> void:
	_paint_products(c)
	if sim == null or sim.golden_earned <= 0 or panel_open:         # the open Talents tab already shows the counts (the chip would sit on its footer)
		return
	var at := Vector2(r_area.position.x + 72.0, r_area.end.y + 24.0)
	_paint_item(c, "corn/golden", at + Vector2(-1.0, 0.0), 24.0)
	HudStyle.draw_text(c, _font, Vector2(at.x + 13.0, at.y + 5.0), "x %d" % maxi(sim.golden - golden_coming, 0), HudStyle.FONT_SMALL, Color("#ffd23f"))


## Step 23: the two roles are labelled and the active tool of each slot is shown, so a collection tool is never read as a harvest one.
func _paint_tool_heads(c: Node2D) -> void:
	HudStyle.draw_text(c, _font, Vector2(r_tool_heads[0].position.x + 2.0, r_tool_heads[0].end.y - 3.0), Loc.t("tools.harvest_head"), HudStyle.FONT_SMALL - 1, HudStyle.INK)
	HudStyle.draw_text(c, _font, Vector2(r_tool_heads[1].position.x + 2.0, r_tool_heads[1].end.y - 3.0), Loc.t("tools.collect_head"), HudStyle.FONT_SMALL - 1, HudStyle.INK)
	var r: Rect2 = r_tool_active
	HudStyle.draw_box(c, r, HudStyle.PANEL_BOX)
	var hv: Dictionary = Stats.tool_of(String(sim.equipped["harvest"]))
	var pk: Dictionary = Stats.tool_of(String(sim.equipped["pickup"]))
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 8.0, r.position.y + 16.0), Loc.t("tools.active"), HudStyle.FONT_SMALL - 1, HudStyle.INK_DIM)
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 8.0, r.position.y + 34.0), Loc.t("tools.harvest_line", {"name": _tool_name(hv)}), HudStyle.FONT_SMALL, HudStyle.INK)
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 8.0, r.position.y + 49.0), Loc.t("tools.harvest_sub", {"pattern": Loc.name_of("pattern", String(hv.get("pattern", {}).get("kind", "tug"))), "n": int(sim.stat("harvest_amount"))}), HudStyle.FONT_SMALL - 2, HudStyle.INK_DIM)
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 8.0, r.position.y + 68.0), Loc.t("tools.collect_line", {"name": _tool_name(pk)}), HudStyle.FONT_SMALL, HudStyle.INK)
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 8.0, r.position.y + 83.0), Loc.t("tools.collect_sub", {"r": "%.1f" % float(sim.stat("pickup_range")), "n": int(sim.stat("pickup_amount"))}), HudStyle.FONT_SMALL - 2, HudStyle.INK_DIM)


## The tool's name in the current language ({} = the bare hand).
func _tool_name(t: Dictionary) -> String:
	if t.is_empty():
		return Loc.t("tool.hand")
	return Loc.name_of("tool", String(t["id"]), String(t.get("name", "")))


## An upgrade's value for the card ("1.25/s" -> "1.25/초" in Korean; every number stays exact).
func _stat_text(id: String, level: int) -> String:
	return Stats.text(id, level).replace("/s", Loc.t("unit.per_s"))


## What a tool does, from its own data ("reach +0.45  speed +0.25/s  +1 target").
func _tool_text(t: Dictionary) -> String:
	var parts: PackedStringArray = []
	var m: Dictionary = t["mods"]
	var pre: String = String(t["slot"])
	if m.has(pre + "_range"):
		parts.append(Loc.t("tools.reach", {"v": "%.2f" % float(m[pre + "_range"])}))
	if m.has(pre + "_speed"):
		parts.append(Loc.t("tools.speed", {"v": "%.2f" % float(m[pre + "_speed"])}))
	if m.has(pre + "_amount"):
		parts.append(Loc.t("tools.amount_plants" if pre == "harvest" else "tools.amount_ears", {"n": int(m[pre + "_amount"])}))
	if m.has(pre + "_damage"):
		parts.append(Loc.t("tools.damage", {"n": int(m[pre + "_damage"])}))
	return "  ".join(parts)


## Step 25: the tool icons come from the GridPack atlas (assets/art/gridpack, verified by tools/art/check_gridpack.gd). tool id -> manifest sprite id.
const ICON_ID := {"pitchfork": "pitchfork", "rake": "rake", "knife": "knife", "boomerang": "boomerang", "vacuum": "vacuum_cleaner", "grenade": "grenade_launcher",
	"cannon": "cannon", "laser": "laser_cannon", "airstrike": "airstrike", "giant_bomb": "giant_bomb"}
var _icon_tex: Texture2D = null
var _icon_rects: Dictionary = {}


func _icon_of(tool_id: String) -> Rect2:
	if _icon_tex == null:
		_icon_tex = load("res://assets/art/gridpack/02_tool_icons.png")
		var man: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/gridpack/tool_icons.json"))
		if typeof(man) == TYPE_DICTIONARY:
			for s: Dictionary in man["sprites"]:
				var cr: Array = s["content_rect"]
				_icon_rects[String(s["id"])] = Rect2(float(cr[0]), float(cr[1]), float(cr[2]), float(cr[3]))     # the drawn pixels only (the cell's margin is skipped)
	return _icon_rects.get(String(ICON_ID.get(tool_id, "")), Rect2())


## One tool: its name and slot, what it adds, and its state -- the price while it can be bought (green outline when the wallet
## can pay), OWNED (tap to equip), or EQUIPPED (tap to put the hand back).
func _paint_tool(c: Node2D, k: int) -> void:
	var t: Dictionary = Defs.TOOLS[k]
	var r: Rect2 = r_tool_cards[k]
	var owned: bool = sim.owned.has(t["id"])
	var on: bool = sim.equipped[t["slot"]] == t["id"]
	var can: bool = sim.can_buy_tool(t["id"])
	var flash: float = 0.0
	if _tool_flash.has(k):
		flash = clampf(1.0 - float(Time.get_ticks_msec() - int(_tool_flash[k])) / float(FLASH_MSEC), 0.0, 1.0)
	HudStyle.draw_box(c, r.grow(2.0 * flash), HudStyle.BUTTON_BOX if on else (HudStyle.BUTTON_OFF_BOX if owned else HudStyle.PANEL_BOX))
	var ink: Color = Color.WHITE if on else HudStyle.INK
	var dim: Color = Color(1, 1, 1, 0.85) if on else HudStyle.INK_DIM
	var isz: float = minf(r.size.y - 10.0, 44.0)
	var icon: Rect2 = _icon_of(String(t["id"]))
	if icon.size.x > 0.0 and _icon_tex != null:
		# fit the drawn pixels into an isz square, keeping the aspect (never stretched), centred
		var sc: float = isz / maxf(icon.size.x, icon.size.y)
		var dst := Rect2(r.position.x + 6.0 + (isz - icon.size.x * sc) * 0.5, r.position.y + 5.0 + (isz - icon.size.y * sc) * 0.5, icon.size.x * sc, icon.size.y * sc)
		c.draw_texture_rect_region(_icon_tex, dst, icon, Color(1, 1, 1, 1.0 if (owned or can) else 0.55))
	var tx: float = r.position.x + 12.0 + isz
	HudStyle.draw_text(c, _font, Vector2(tx, r.position.y + 15.0), _tool_name(t), HudStyle.FONT_SMALL - 1, ink)
	HudStyle.draw_text(c, _font, Vector2(r.position.x, r.position.y + 15.0), Loc.name_of("pattern", String(t["pattern"]["kind"])), HudStyle.FONT_SMALL - 3, dim, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 9.0)
	var tl: PackedStringArray = _tool_text(t).split("  ")
	var half: int = (tl.size() + 1) / 2
	HudStyle.draw_text(c, _font, Vector2(tx, r.position.y + 28.0), "  ".join(tl.slice(0, half)), HudStyle.FONT_SMALL - 2, ink)
	HudStyle.draw_text(c, _font, Vector2(tx, r.position.y + 41.0), "  ".join(tl.slice(half)), HudStyle.FONT_SMALL - 2, ink)
	var status: String = Loc.t("tools.equipped") if on else (Loc.t("tools.owned") if owned else Fmt.money(int(t["price"])))
	var col: Color = ink if (on or owned) else (Color("#2a7a12") if can else Color("#a03a1a"))
	HudStyle.draw_text(c, _font, Vector2(r.position.x, r.position.y + r.size.y - 9.0), status, HudStyle.FONT_SMALL, col, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 9.0)
	if can and not owned:
		c.draw_rect(r.grow(-1.0), HudStyle.FILL, false, 3.0)
	if on:
		c.draw_rect(Rect2(r.position.x + 9.0, r.end.y - 14.0, 8.0, 4.0), Color("#ffd23f"))


## One upgrade: its name and level, what it is now and what it will be, and the price. Green and tappable when the
## wallet can pay, grey when it cannot, "MAX" when there is nothing left to buy. A bought card flashes for a moment.
func _paint_card(c: Node2D, k: int) -> void:
	var u: Dictionary = Defs.UPGRADES[k]
	var r: Rect2 = r_cards[k]
	var lv: int = int(sim.levels[k])
	var cost: int = sim.upgrade_cost(k)
	var affordable: bool = sim.can_buy(k)
	var maxed: bool = cost < 0
	var flash: float = 0.0
	if _card_flash.has(k):
		flash = clampf(1.0 - float(Time.get_ticks_msec() - int(_card_flash[k])) / float(FLASH_MSEC), 0.0, 1.0)
	HudStyle.draw_box(c, r.grow(2.0 * flash), HudStyle.BUTTON_BOX if affordable else HudStyle.PANEL_BOX)
	var ink: Color = Color.WHITE if affordable else HudStyle.INK
	var dim: Color = Color(1, 1, 1, 0.85) if affordable else HudStyle.INK_DIM
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 9.0, r.position.y + 17.0), Loc.name_of("up", String(u["id"]), String(u["name"])), HudStyle.FONT_SMALL, ink)
	HudStyle.draw_text(c, _font, Vector2(r.position.x, r.position.y + 17.0), Loc.t("hud.lv", {"n": lv}), HudStyle.FONT_SMALL - 1, dim, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 9.0)
	var now_t: String = _stat_text(String(u["id"]), lv)
	var line: String = now_t if maxed else "%s  >  %s" % [now_t, _stat_text(String(u["id"]), lv + 1)]
	HudStyle.draw_text(c, _font, Vector2(r.position.x + 9.0, r.position.y + r.size.y * 0.5 + 9.0), line, HudStyle.FONT_NORMAL, ink)
	var price: String = Loc.t("hud.max") if maxed else Fmt.money(cost)
	HudStyle.draw_text(c, _font, Vector2(r.position.x, r.position.y + r.size.y - 9.0), price, HudStyle.FONT_SMALL, ink if (affordable or maxed) else Color("#a03a1a"), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 9.0)
	# level pips along the bottom edge: how far this upgrade is from its maximum
	var pips: int = int(u["max_level"])
	var pw: float = (r.size.x - 18.0 - 70.0) / float(pips)
	for q in pips:
		var pr := Rect2(r.position.x + 9.0 + float(q) * pw, r.end.y - 11.0, maxf(pw - 1.5, 1.0), 3.0)
		c.draw_rect(pr, (Color(1, 1, 1, 0.95) if affordable else HudStyle.FILL) if q < lv else Color(0, 0, 0, 0.15))


## Normalised rectangles for the browser tests (fractions of the view).
func rects() -> Dictionary:
	var n := func(r: Rect2) -> Array: return [r.position.x / view_size.x, r.position.y / view_size.y, r.size.x / view_size.x, r.size.y / view_size.y]
	return {"area": n.call(r_area), "money": n.call(r_money) if show_money else null, "upgrade": n.call(r_upgrade_hit) if show_upgrade else null,
		"upgrade_visual": n.call(r_upgrade) if show_upgrade else null,
		"stick_zone": n.call(stick.zone), "stick": [stick.home.x / view_size.x, stick.home.y / view_size.y, stick.radius / view_size.x],
		"panel": n.call(r_panel), "close": n.call(r_close_hit), "gear": n.call(r_gear_hit), "gear_visual": n.call(r_gear), "settings_open": settings_open, "locale": Loc.locale, "set_panel": n.call(r_set), "set_close": n.call(r_set_done_hit), "set_en": n.call(r_set_en_hit), "set_ko": n.call(r_set_ko_hit), "sound": n.call(r_set_sound_hit), "set_reset": n.call(r_set_reset_hit), "set_shake": n.call(r_set_shake_hit), "shake": Settings.shake, "set_reset_visual": n.call(r_set_reset), "confirm_open": confirm_open, "conf": n.call(r_conf), "conf_cancel": n.call(r_conf_cancel_hit), "conf_reset": n.call(r_conf_reset_hit), "notice": _notice, "stick_visible": stick_visible or forced, "panel_open": panel_open,
		"stick_vec": [stick.vector.x, stick.vector.y], "stick_active": stick.active(), "css_per_px": css_per_px,
		"cards": r_cards.map(func(r: Rect2) -> Array: return n.call(r)), "tool_cards": r_tool_cards.map(func(r: Rect2) -> Array: return n.call(r)),
		"tab_up": n.call(r_tab_up_hit), "tab_tools": n.call(r_tab_tools_hit), "tab_talents": n.call(r_tab_talents_hit), "tab_robots": n.call(r_tab_robots_hit), "tab_world": n.call(r_tab_world_hit), "world_team": n.call(r_world_team), "world_fleet": n.call(r_world_fleet), "robot_cards": r_robot_cards.map(func(rc: Dictionary) -> Dictionary: return {"role": rc["role"], "id": rc["id"], "rect": n.call(rc["rect"])}), "talent_cards": r_talent_cards.map(func(r: Rect2) -> Array: return n.call(r)), "respec": n.call(r_respec), "panel_tab": panel_tab}
