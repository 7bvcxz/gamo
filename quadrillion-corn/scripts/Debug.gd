extends CanvasLayer
## The developer's window onto the running game (Step 07*). READ-ONLY: it observes
## Sim, the views and the HUD and writes none of them. Hidden by default.
##
##   F3   panel (compact, collapsible, draggable)      ?debug=1  starts with it open
##   F4   world overlay (collision, range, nearby plants and drops, grid)
##   F6   export the snapshot + frame trace as a JSON download
##   ?debug=telemetry   the rich `debug` block in window.__qc without any panel
##
## One schema (SCHEMA), versioned, documented in design/QA_AND_DEBUG.md. A field a
## feature step has not built yet is `null` and named in `unimplemented`; it is never
## a made-up zero. Everything is bounded: nearby lists are capped, the event log and
## the frame trace are ring buffers, and nothing here ever holds a per-plant array.
##
## With debug off, `telemetry` is false: no event is recorded, no trace is kept, no
## nearby query runs and the panel node does not process. (tests/e2e/step07star.mjs
## measures the difference.)

const Defs = preload("res://scripts/Defs.gd")
const Iso = preload("res://scripts/Iso.gd")
const Areas = preload("res://scripts/Areas.gd")
const Frontier = preload("res://scripts/Frontier.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")
const SCHEMA := 1
const NEARBY_RADIUS := 3.5
const NEARBY_MAX := 8
const LOG_MAX := 64
const TRACE_MAX := 900

## What a later step will fill in. Named here so "not built yet" is never read as 0.
const UNIMPLEMENTED := ["equipment", "talents", "machines", "automation"]

var main: Node
var telemetry: bool = false
var panel_on: bool = false
var overlay_on: bool = false
var ev_log: Array = []
var trace: Array = []
var trace_on: bool = false
var cap_on: bool = false                  # the visual test asked for per-frame ids (window.__qc_cap); telemetry builds only
var _win: JavaScriptObject = null
var _text: Label
var _box: PanelContainer
var _body: VBoxContainer
var _collapsed: bool = false
var _t: float = 0.0
var _drag: bool = false
var _overlay: Node2D


class Overlay extends Node2D:
	var dbg
	func _draw() -> void:
		dbg.paint_overlay(self)


func setup(main_: Node, telemetry_: bool, panel_: bool) -> void:
	main = main_
	layer = 90
	telemetry = telemetry_
	_build_panel()
	set_panel(panel_)
	trace_on = telemetry_
	_overlay = Overlay.new()
	_overlay.dbg = self
	_overlay.z_index = 4090
	_overlay.visible = false
	main.view.add_child(_overlay)
	set_process(false)


func _build_panel() -> void:
	_box = PanelContainer.new()
	_box.position = Vector2(8, 64)
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.05, 0.04, 0.82)
	st.set_content_margin_all(5)
	st.set_corner_radius_all(4)
	_box.add_theme_stylebox_override("panel", st)
	_body = VBoxContainer.new()
	_box.add_child(_body)
	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = "DEBUG (F3)  drag here"
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(0.7, 1.0, 0.8))
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.gui_input.connect(_on_head_input)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.custom_minimum_size = Vector2(0, 20)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	var fold := Button.new()
	fold.text = "-"
	fold.focus_mode = Control.FOCUS_NONE
	fold.custom_minimum_size = Vector2(22, 16)
	fold.add_theme_font_size_override("font_size", 10)
	fold.pressed.connect(_toggle_fold)
	head.add_child(fold)
	_body.add_child(head)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 9)
	_text.custom_minimum_size = Vector2(250, 0)
	_text.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_text.add_theme_color_override("font_color", Color(0.9, 1.0, 0.92))
	_body.add_child(_text)
	add_child(_box)


func _on_head_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		_box.position += e.relative
	elif e is InputEventScreenTouch:
		_drag = e.pressed
	elif e is InputEventScreenDrag and _drag:
		_box.position += e.relative


func _toggle_fold() -> void:
	_collapsed = not _collapsed
	_text.visible = not _collapsed
	_box.size = Vector2.ZERO


func set_panel(on: bool) -> void:
	panel_on = on
	_box.visible = on
	if on:
		telemetry = true
		trace_on = true


func toggle_panel() -> void:
	set_panel(not panel_on)


func toggle_overlay() -> void:
	overlay_on = not overlay_on
	_overlay.visible = overlay_on
	if overlay_on:
		telemetry = true


## True if a screen point is on the panel (Main uses it to keep the stick from
## starting underneath it).
func covers(p: Vector2) -> bool:
	return panel_on and Rect2(_box.global_position, _box.size).has_point(p)


## Everything the panel and the snapshot show about the player and the world.
func block() -> Dictionary:
	var sim = main.sim
	var view = main.view
	var hud = main.hud
	var b: Rect2 = sim.world.bounds(sim.area)
	var v: Vector2 = (sim.pos - sim.prev_pos) / Defs.TICK
	var plants: Array = []
	for p: Dictionary in sim.world.plants_near(sim.area, sim.pos, NEARBY_RADIUS):
		if plants.size() >= NEARBY_MAX:
			break
		if p["cut"]:
			continue                  # the list is the plants still STANDING (harvestable): a field of stumps must not crowd it out
		plants.append({"uid": str(p["uid"]), "i": p["i"], "pos": _v(p["pos"]), "cut": p["cut"], "d": snappedf(sim.pos.distance_to(p["pos"]), 0.01)})
	var drops: Array = []
	for d: Dictionary in sim.drops:
		if d["area"] == sim.area and sim.pos.distance_to(d["pos"]) <= NEARBY_RADIUS:
			if drops.size() >= NEARBY_MAX:
				break
			drops.append({"id": d["id"], "uid": str(d["uid"]), "pos": _v(d["pos"]), "d": snappedf(sim.pos.distance_to(d["pos"]), 0.01)})
	var inside: bool = sim.pos.x - Defs.PLAYER_RADIUS >= b.position.x - 0.0001 and sim.pos.y - Defs.PLAYER_RADIUS >= b.position.y - 0.0001 \
		and sim.pos.x + Defs.PLAYER_RADIUS <= b.end.x + 0.0001 and sim.pos.y + Defs.PLAYER_RADIUS <= b.end.y + 0.0001
	var src: String = "none"
	if hud.stick.active():
		src = "stick"
	elif main.cmd_now != Vector2.ZERO:
		src = "keys"
	return {
		"schema": SCHEMA,
		"player": {"world": _v(sim.pos), "prev": _v(sim.prev_pos), "render": _v(view.render_pos), "screen": _v(view.player_screen()),
			"velocity_units_s": _v(v), "speed_units_s": snappedf(v.length(), 0.001), "facing": "right" if sim.facing_right else "left",
			"state": view.anim_state, "anim": view.anim_frame, "flip": view.player_flip(), "chest": _v(view.chest_screen()), "vis_off": _v(view.vis_offset), "gait": snappedf(view._gait, 0.001), "move_hold": snappedf(view._move_hold, 0.001), "z_band": view._band_of(view._to_view(view.render_pos).y)},
		"viewport": _v(main.get_viewport_rect().size),
		"input": {"cmd": _v(main.cmd_now), "source": src, "stick_owner": hud.stick.finger, "stick_vec": _v(hud.stick.vector), "panel_open": hud.panel_open,
			"portrait_paused": main.portrait},
		"camera": {"centre": _v(view.camera.centre), "origin": _v(view.origin)},
		"area": {"name": sim.area, "bounds": [b.position.x, b.position.y, b.size.x, b.size.y], "enclosed": bool(Defs.AREAS[sim.area]["enclosed"]), "gate": view.gate_info(sim.area)},
		"counts": {"planted_in_area": sim.area_total(), "cut_in_area": int(sim.world.cut_count.get(sim.area, 0)), "on_ground": sim.drops.size(),
			"picked_in_area": sim.area_picked(), "banked": sim.banked, "carried": sim.carried, "capacity": sim.capacity, "sold": str(sim.sold)},
		"nearby": {"radius": NEARBY_RADIUS, "plants": plants, "drops": drops},
		"harvest": {"range": sim.stat("harvest_range"), "period_ticks": Defs.HARVEST_PERIOD_TICKS, "cooldown_ticks": sim.harvest_cd, "target_plant": sim.harvest_target, "swing_pending": not sim._swing.is_empty(),
			"damage": Defs.HARVEST_DAMAGE, "hp_max": int(Defs.AREAS[sim.area]["hp"]), "hp_target": (sim.hp_of(AreaGen.uid(int(sim.world.info(sim.area)["id"]), sim.harvest_target)) if sim.harvest_target >= 0 else null),
			"swings": sim.swings, "hits": sim.hits, "whiffs": sim.whiffs, "damaged_plants": sim.hp_left.size(), "reach": snappedf(view.reach, 0.001)},
		"tutorial": {"picked": int(sim.picked.get("tutorial", 0)), "total": int(Defs.AREAS["tutorial"]["count"]), "key_awarded": sim.key_awarded, "has_key": sim.has_key,
			"gate_open": bool(sim.gates_open.get("tutorial", false)), "completed": bool(sim.completed.get("tutorial", false)), "idle_s": snappedf(float(sim.idle_ticks) * Defs.TICK, 0.1),
			"hint": (sim.hint().get("kind", null) if not sim.hint().is_empty() else null)},
		"upgrades": _upgrades_block(sim),
		"robots": _robots_block(sim),
		"frontier": _frontier_block(sim),
		"processor": {"active": sim.processor_active(), "seasoning": sim.seasoning_on(), "area": sim.processor_of(sim.area).duplicate() if sim.proc.has(sim.area) else {}, "site": _v(Defs.processor_site(sim.area)),
			"range": Defs.PROCESSOR["range"], "caps": {"in": Defs.PROCESSOR["cap_in"], "pop": Defs.PROCESSOR["cap_pop"], "sea": Defs.PROCESSOR["cap_sea"], "bag": Defs.PROCESSOR["hold_cap"]},
			"rates_ticks": {"pop": sim._stage_ticks("pop_ticks"), "sea": sim._stage_ticks("sea_ticks"), "xfer": Defs.PROCESSOR["xfer_ticks"]},
			"deposited": sim.deposited, "made": {"popcorn": sim.made_pop, "seasoned": sim.made_sea}, "collected": {"popcorn": sim.coll_pop, "seasoned": sim.coll_sea},
			"held": {"popcorn": sim.held_pop, "seasoned": sim.held_sea}, "sold": {"popcorn": sim.sold_pop, "seasoned": sim.sold_sea},
			"prices_cents": {"raw": int(sim.stat("corn_price")), "popcorn": sim.product_cents("popcorn", int(sim.stat("corn_price"))), "seasoned": sim.product_cents("seasoned", int(sim.stat("corn_price")))}},
		"golden": {"held": sim.golden, "earned": sim.golden_earned, "spent_on_talents": sim.talent_spent(), "talents": sim.talents.keys(), "sales": sim.sale_count,
			"on_ground": sim.golden_drops.size(), "sources": sim.golden_sources.size(), "recent_sources": sim.golden_sources.keys().slice(maxi(0, sim.golden_sources.size() - 4)),
			"golden_plants_in_area": AreaGen.golden_count(sim.world.info(sim.area)), "nearby_golden": _nearby_golden(sim), "cap": Defs.GOLDEN["cap"], "migration": sim.migration_note, "legacy_converted": sim.legacy_converted, "capacity": sim.capacity, "tree": _tree_block(sim), "total_tree_cost": Defs.TALENTS.reduce(func(a: int, t: Dictionary) -> int: return a + int(t["cost"]), 0), "area_sources": _area_sources(sim), "robot_notes": sim.golden_robot_notes},
		"areas": {"here": {"name": sim.area, "picked": sim.area_picked(), "total": sim.area_total(), "left": sim.remaining(sim.area)},
			"cleared": sim.cleared.keys(), "keys": sim.keys, "unlocks": sim.unlocks.duplicate(),
			"pads": (Defs.AREAS[sim.area].get("pads", []) as Array).map(func(pd: Dictionary) -> Dictionary: return {"to": pd["to"], "open": sim.pad_open(pd), "back": bool(pd.get("back", false)), "pos": _v(pd["pos"]), "dist": snappedf(sim.pos.distance_to(pd["pos"]), 0.01), "reward": Areas.reward_of(String(pd["to"])) if not bool(pd.get("back", false)) else {}}),
			"last_item": _last_item(sim)},
		"equipment": {"equipped": sim.equipped.duplicate(), "owned": sim.owned.keys(), "mods": sim.mods.duplicate(),
			"tools": Defs.TOOLS.map(func(t: Dictionary) -> Dictionary: return {"id": t["id"], "slot": t["slot"], "price": t["price"], "owned": sim.owned.has(t["id"]), "can_buy": sim.can_buy_tool(t["id"])})},
		"pickup": {"range": sim.stat("pickup_range"), "period_ticks": Defs.PICKUP_PERIOD_TICKS, "cooldown_ticks": sim.pickup_cd, "target_drop": sim.pickup_target, "basket_blocked": sim.basket_blocked,
			"auto_bank": bool(Defs.AREAS[sim.area]["auto_bank"]), "pickups": sim.pickups_auto, "ears_drawn": view.ears_drawn},
		"collision": {"inside_bounds": inside, "last_correction": snappedf(sim.last_correction, 0.0001), "corrections": sim.corrections, "player_radius": Defs.PLAYER_RADIUS},
		"economy": {"money_cents": str(sim.money), "ledger_bad": sim.invariants_cached(), "sold": str(sim.sold), "sales": sim.sales, "unit_cents": Defs.CORN_UNIT_CENTS,
			"sell": ({"pos": _v(sim.sell_point()), "range": float(Defs.AREAS[sim.area]["sell"]["range"]), "dist": snappedf(sim.pos.distance_to(sim.sell_point()), 0.01),
				"in_range": sim.pos.distance_to(sim.sell_point()) <= float(Defs.AREAS[sim.area]["sell"]["range"]), "cooldown_ticks": sim.sell_cd} if Defs.AREAS[sim.area].has("sell") else null),
			"blocked_s": snappedf(float(sim.blocked_ticks) * Defs.TICK, 0.1)},
		"save": {"saves": main.saves, "ok": main.save_ok, "load": main.load_status, "bytes": main.save_bytes},
		"perf": {"frame_ms": main._frame_stats(), "ticks": sim.tick, "dropped_ticks": main.dropped_ticks, "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"draw_calls": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
			"mem_static_kb": int(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024, "process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01)},
		"panel": {"on": panel_on, "overlay": overlay_on, "folded": _collapsed, "rect": [_box.global_position.x, _box.global_position.y, _box.size.x, _box.size.y]},
		"events": ev_log.slice(maxi(0, ev_log.size() - 24)),
		"unimplemented": UNIMPLEMENTED,
	}


func _last_item(sim) -> Variant:
	if int(sim.remaining(sim.area)["total"]) > 12:
		return null                       # only when a handful is left: the question is about the LAST corn
	var li: Dictionary = sim.last_item(sim.area)
	return null if li.is_empty() else {"kind": li["kind"], "pos": _v(li["pos"])}


## The aggregated late game and the global progress toward 10^12 (every number a string: they exceed what a JSON double holds exactly).
func _frontier_block(sim) -> Dictionary:
	var f = sim.frontier
	var r: Dictionary = f.rates()
	var cr: Dictionary = f.crew_rates()
	return {"unlocked": f.unlocked(), "teams": f.teams, "fleet": f.fleet, "fleet_mult": str(f.fleet_mult()), "cut": str(f.cut), "picked": str(f.picked), "sold_units": str(f.sold_units), "ground": str(f.ground()), "carried": str(f.carried()),
		"regions_cleared": str(f.cleared_regions), "global_picked": str(f.global_picked()), "total": str(Areas.TOTAL), "catalog_total": str(Frontier.catalog_total()), "complete": f.complete,
		"completed_at_tick": f.completed_at_tick, "batches": str(f.batches), "front_region": f.front_region(), "team_cost": f.team_cost(), "fleet_cost": f.fleet_cost(),
		"rate_ears_per_s": {"h": snappedf(r["h"], 0.001), "c": snappedf(r["c"], 0.001), "t": snappedf(r["t"], 0.001), "min": snappedf(r["min"], 0.001), "per_crew": {"h": snappedf(cr["h"], 0.0001), "c": snappedf(cr["c"], 0.0001), "t": snappedf(cr["t"], 0.0001)}},
		"eta_seconds": str(f.eta_seconds()), "buffer": str(f.buffer()), "batch": Defs.FRONTIER["batch"]}


## Robots: every robot's task, target, reservation, route and WHY it is waiting, the depot, and per-area counters (bounded: at most 64 robots).
func _robots_block(sim) -> Dictionary:
	var rows: Array = []
	for b: Dictionary in sim.robots.bots.slice(0, 24):
		rows.append({"id": b["id"], "role": b["role"], "area": b["area"], "state": b["st"], "why": b["why"], "target": str(b["tgt"]), "reserved": sim.robots.res_plants.has(int(b["tgt"])) or sim.robots.res_drops.has(int(b["tgt"])),
			"pos": _v(b["pos"]), "inv": b["inv"], "pop": b["pop"], "sea": b["sea"], "crates": (b["crates"] as Array).size(), "cd": b["cd"], "stuck": b["stuck"]})
	var dep: Dictionary = {}
	for an in sim.robots.depot:
		dep[an] = {"loose": sim.robots.depot[an]["loose"], "crates": (sim.robots.depot[an]["crates"] as Array).size(), "crate_sizes": (sim.robots.depot[an]["crates"] as Array).slice(0, 10)}
	var hire: Dictionary = {}
	for role in Defs.ROBOTS:
		hire[role] = {"count_here": sim.robots.count(role, sim.area), "max": Defs.ROBOTS[role]["max"], "next_cost": sim.robots.hire_cost(role, sim.area)}
	return {"count": sim.robots.bots.size(), "bots": rows, "depot": dep, "hire": hire, "levels": sim.robots.levels.duplicate(), "stats": sim.robots.stats.duplicate(true),
		"corn_in_automation": sim.robots.corn_total(), "reserved_plants": sim.robots.res_plants.size(), "reserved_drops": sim.robots.res_drops.size(), "depot_site": _v(sim.robots.depot_site(sim.area)) if sim.robots.available(sim.area) else []}


## Debug only: this area's catalog source plants (<= 3) -- uid, position, and whether still standing. Never shown to the player.
func _tree_block(sim) -> Dictionary:
	var out: Dictionary = {}
	for t: Dictionary in Defs.TALENTS:
		out[t["id"]] = {"cost": t["cost"], "learned": sim.talents.has(t["id"]), "can_learn": sim.can_learn(String(t["id"])), "missing": sim.missing_req(String(t["id"]))}
	return out


func _area_sources(sim) -> Array:
	var out: Array = []
	var inf: Dictionary = sim.world.info(sim.area)
	for i in AreaGen.golden_ids(inf):
		out.append({"i": int(i), "uid": str(AreaGen.uid(int(inf["id"]), int(i))), "pos": _v(AreaGen.plant_pos(inf, int(i))), "cut": sim.world.is_cut(sim.area, AreaGen.cell_of_plant(inf, int(i)))})
	return out


func _nearby_golden(sim) -> Array:
	var out: Array = []
	for p: Dictionary in sim.world.plants_near(sim.area, sim.pos, 12.0):
		if not p["cut"] and AreaGen.is_golden(sim.world.info(sim.area), int(p["i"])):
			out.append({"uid": str(p["uid"]), "pos": _v(p["pos"]), "d": snappedf(sim.pos.distance_to(p["pos"]), 0.01)})
			if out.size() >= 4:
				break
	return out


func _upgrades_block(sim) -> Array:
	var out: Array = []
	for i in Defs.UPGRADES.size():
		var id: String = Defs.UPGRADES[i]["id"]
		out.append({"id": id, "level": int(sim.levels[i]), "value": sim.stat(id), "next_cost": sim.upgrade_cost(i), "can_buy": sim.can_buy(i)})
	out.append({"wasted_damage": sim.wasted_damage, "purchases": sim.purchases})
	return out


func _v(a: Vector2) -> Array:
	return [snappedf(a.x, 0.0001), snappedf(a.y, 0.0001)]


func note(kind: String, detail: Dictionary = {}) -> void:
	if not telemetry:
		return
	var e: Dictionary = detail.duplicate()
	e["k"] = kind
	e["ms"] = Time.get_ticks_msec()
	if not e.has("tick"):
		e["tick"] = main.sim.tick      # events carry the simulation tick they happened on (not the frame's)
	ev_log.append(e)
	if ev_log.size() > LOG_MAX:
		ev_log.remove_at(0)


## One frame of the movement trace (only while tracing). Everything needed to tell a
## stutter from a collision from a stall.
func frame(wall_ms: float, ticks: int, alpha: float) -> void:
	if not trace_on:
		return
	var sim = main.sim
	var view = main.view
	var rec: Array = [snappedf(Time.get_ticks_usec() / 1000.0, 0.001), snappedf(wall_ms, 0.001), ticks, snappedf(alpha, 0.0001),
		snappedf(main.cmd_now.x, 0.001), snappedf(main.cmd_now.y, 0.001),
		snappedf(sim.prev_pos.x, 0.0001), snappedf(sim.prev_pos.y, 0.0001), snappedf(sim.pos.x, 0.0001), snappedf(sim.pos.y, 0.0001),
		snappedf(view.player_screen().x, 0.01), snappedf(view.player_screen().y, 0.01),
		snappedf(view.camera.centre.x, 0.01), snappedf(view.camera.centre.y, 0.01),
		snappedf(sim.last_correction, 0.0001), view.anim_frame, main.dropped_ticks, 1 if view.interpolate else 0,
		Engine.get_frames_drawn(), 1 if view.player_flip() else 0, snappedf(view.chest_screen().x, 0.01), snappedf(view.chest_screen().y, 0.01), view.anim_state]
	trace.append(rec)
	if cap_on and _win != null:
		# the visual test's capture hook reads this in the SAME requestAnimationFrame callback that rendered the frame
		_win.__qc_frame = Engine.get_frames_drawn()
	if trace.size() > TRACE_MAX:
		trace.remove_at(0)


const TRACE_FIELDS := ["t_ms", "dt_ms", "ticks", "alpha", "cmd_x", "cmd_y", "prev_x", "prev_y", "cur_x", "cur_y", "foot_sx", "foot_sy", "cam_x", "cam_y", "correction", "anim", "dropped", "interp", "frame_id", "flip", "chest_sx", "chest_sy", "state"]


func export_json() -> String:
	return JSON.stringify({"schema": SCHEMA, "trace_fields": TRACE_FIELDS, "trace": trace, "snapshot": block(), "viewport": [main.get_viewport_rect().size.x, main.get_viewport_rect().size.y]})


func tick_ui(delta: float) -> void:
	if not (panel_on and not _collapsed):
		return
	_t += delta
	if _t < 0.2:
		return
	_t = 0.0
	var b: Dictionary = block()
	var p: Dictionary = b["player"]
	var c: Dictionary = b["counts"]
	var fm: Dictionary = b["perf"]["frame_ms"]
	var lines: PackedStringArray = [
		"area %s  tick %d" % [b["area"]["name"], b["perf"]["ticks"]],
		"pos %s  v %.2f u/s  %s" % [p["world"], p["speed_units_s"], p["facing"]],
		"screen %s  cam %s" % [p["screen"], b["camera"]["centre"]],
		"in %s %s  owner %d" % [b["input"]["source"], b["input"]["cmd"], b["input"]["stick_owner"]],
		"anim %s  band %d" % [p["anim"], p["z_band"]],
		"plants %d cut %d  ground %d  held %d/%d" % [c["planted_in_area"], c["cut_in_area"], c["on_ground"], c["carried"], c["capacity"]],
		"near: %d plants %d drops" % [b["nearby"]["plants"].size(), b["nearby"]["drops"].size()],
		"wall: inside %s  corr %d" % [b["collision"]["inside_bounds"], b["collision"]["corrections"]],
		"money %s  ledger %s" % [b["economy"]["money_cents"], "OK" if b["economy"]["ledger_bad"].is_empty() else "BAD"],
		"frame p50 %.1f p95 %.1f  nodes %d  dc %d" % [fm["p50"], fm["p95"], b["perf"]["nodes"], b["perf"]["draw_calls"]],
		"not built: " + ", ".join(UNIMPLEMENTED),
	]
	_text.text = "\n".join(lines)


func paint_overlay(c: Node2D) -> void:
	var sim = main.sim
	var view = main.view
	var bnd: Rect2 = sim.world.bounds(sim.area)
	var corners: Array = [bnd.position, Vector2(bnd.end.x, bnd.position.y), bnd.end, Vector2(bnd.position.x, bnd.end.y), bnd.position]
	for i in 4:
		c.draw_line(view._to_view(corners[i]), view._to_view(corners[i + 1]), Color(1, 0.2, 0.2, 0.9), 2.0)
	# the walkable limit: the fence pulled in by the player's radius
	var inner: Rect2 = bnd.grow(-Defs.PLAYER_RADIUS)
	var ic: Array = [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y), inner.position]
	for i in 4:
		c.draw_line(view._to_view(ic[i]), view._to_view(ic[i + 1]), Color(1, 0.8, 0.2, 0.8), 1.0)
	# coordinate grid, one unit, around the player
	var ctr := Vector2(round(sim.pos.x), round(sim.pos.y))
	for k in range(-6, 7):
		var a0: Vector2 = view._to_view(ctr + Vector2(k, -6))
		var a1: Vector2 = view._to_view(ctr + Vector2(k, 6))
		c.draw_line(a0, a1, Color(1, 1, 1, 0.10), 1.0)
		var b0: Vector2 = view._to_view(ctr + Vector2(-6, k))
		var b1: Vector2 = view._to_view(ctr + Vector2(6, k))
		c.draw_line(b0, b1, Color(1, 1, 1, 0.10), 1.0)
	# the player's collision circle, as the ellipse a circle on the ground becomes
	_ellipse(c, view._to_view(view.render_pos), Defs.PLAYER_RADIUS, Color(0.3, 1, 0.5, 0.95))
	for p: Dictionary in sim.world.plants_near(sim.area, sim.pos, NEARBY_RADIUS):
		_ellipse(c, view._to_view(p["pos"]), 0.18, Color(0.6, 0.6, 0.6, 0.6) if p["cut"] else Color(1.0, 0.9, 0.2, 0.9))
	for d: Dictionary in sim.drops:
		if d["area"] == sim.area and sim.pos.distance_to(d["pos"]) <= NEARBY_RADIUS * 2.0:
			_ellipse(c, view._to_view(d["pos"]), 0.12, Color(1, 0.5, 0.1, 0.95))


func _ellipse(c: Node2D, centre: Vector2, r_units: float, col: Color) -> void:
	# `centre` is a view-space point; a circle on the ground is an ellipse on screen
	var w: Vector2 = Iso.to_world(centre) + main.view.origin
	var pts := PackedVector2Array()
	for k in 25:
		var a: float = float(k) / 24.0 * TAU
		pts.append(main.view._to_view(w + Vector2(cos(a), sin(a)) * r_units))
	c.draw_polyline(pts, col, 1.5)
