extends Node2D
## World-space feedback: +N popups, bouncing drops, pickup flights, plant wobbles,
## the key's pop-hover-absorb, the gate's pulse. Adapted from Motorio's FxLayer
## (pooled, bounded) and WorldProgress (the world says it, not a banner).
##
## Presentation only, and it follows the simulation: effects are started by EVENTS
## the Sim already emitted. Nothing here writes sim state, delays it, or answers an
## event twice. Budgets (Defs.FX_MAX_*) cap what is alive; past a budget popups are
## MERGED into a live neighbour and the rest are dropped and counted -- an effect
## queue that can grow is a leak with a delay.
##
## Everything is in view space (the same space as the bands), so it moves with the
## camera for free.

const Loc = preload("res://scripts/Loc.gd")
const Fmt = preload("res://scripts/Fmt.gd")
const Defs = preload("res://scripts/Defs.gd")
const Iso = preload("res://scripts/Iso.gd")
const Anim = preload("res://scripts/Anim.gd")
const HudStyle = preload("res://scripts/HudStyle.gd")

signal landed(kind: String)         # an item reached the basket / the player

var view                            # WorldView: _to_view, player_view, atlas, suppress API
var atlas
var _font: Font = ThemeDB.fallback_font
var popups: Array = []              # {text, at, t, dur, count, kind}
var flights: Array = []             # {sprite, from, t, dur, lift, kind, tint}
var bounces: Array = []             # {sprite, at, t, dur}
var wobbles: Array = []             # {uid, band, sprite, at, t, dur, node}
var keys: Array = []                # {t, dur}
var gates: Array = []               # {at, t, dur}
var stats: Dictionary = {"merged": 0, "dropped": 0, "started": 0, "landed": 0}
var _wobble_nodes: Array = []       # pooled Node2D, fixed after first use


## A sprite of the supplied art, or a LABELLED placeholder drawn from primitives
## where the supplied sheets have none (there is no key and no gate in them).
const PLACEHOLDER_KEY := "placeholder: key (no supplied art)"


func setup(view_: Object) -> void:
	view = view_
	atlas = view.atlas
	z_index = 4050


func clear() -> void:
	hint_kind = ""
	for w: Dictionary in wobbles:
		_end_wobble(w)
	popups.clear()
	flights.clear()
	bounces.clear()
	pops.clear()
	pulls.clear()
	shots.clear()
	wobbles.clear()
	keys.clear()
	gates.clear()
	queue_redraw()


func alive() -> int:
	return popups.size() + flights.size() + bounces.size() + wobbles.size() + keys.size() + gates.size() + pops.size() + pulls.size() + shots.size()


# --- events -> effects ------------------------------------------------------------------------

## One simulation event. Events the feedback has no effect for are ignored here
## (sound and the player's own animation answer them elsewhere).
func handle(ev: Dictionary) -> void:
	var at: Vector2 = Vector2.ZERO
	if ev.has("pos"):
		at = view._to_view(ev["pos"])
	match ev["t"]:
		"hit":
			if int(ev.get("hp", 1)) > 0:
				_wobble(ev, at)          # a damaged plant sways; the plant that was just cut pops instead
			else:
				_pop(at)
		"drop":
			_bounce(at, view._to_view(ev.get("ear", ev.get("pos", Vector2.ZERO))), int(ev.get("id", -1)))
		"full":
			_popup(Loc.t("popup.full"), view.player_view() + Vector2(0.0, -86.0), "full")
		"pickup":
			if String(ev.get("tool", "hand")) != "hand" and ev.has("from"):
				_pull(String(ev["tool"]), view.player_view() + Vector2(0.0, -26.0), at)
			_flight(at, "pickup", "corn/drop")
			_popup("+%d" % int(ev.get("n", 1)), view.player_view() + Vector2(0.0, -86.0), "corn")
		"sale":
			# the ears leave the basket one after another and fly to the sell point; the money appears there. Presentation only:
			# the ledger paid the whole sale on the tick it happened, whatever happens (or does not) on screen.
			var to_at: Vector2 = view._to_view(ev["to"]) if ev.has("to") else at
			var n: int = mini(int(ev.get("n", 1)), 12)
			for i in n:
				_flight(view.player_view() + Vector2(20.0, -44.0), "sale", "corn/drop", to_at + Vector2(0.0, -16.0), 0.05 * float(i))
			_popup("+" + (Fmt.money(int(ev["cents"])) if ev.has("cents") else str(ev.get("text", "$"))), to_at + Vector2(0.0, -58.0), "money")
		"golden_pickup":
			_flight(at, "pickup", "corn/drop")
			_popup("+1", view.player_view() + Vector2(0.0, -96.0), "golden")
		"proc_in":
			_flight(view.player_view() + Vector2(20.0, -44.0), "pickup", "corn/drop", view._to_view(ev["pos"]) + Vector2(0.0, -40.0))
		"proc_out":
			_flight(view._to_view(ev["pos"]) + Vector2(0.0, -40.0), "pickup", "corn/drop", view.player_view() + Vector2(20.0, -44.0))
		"world_complete":
			_popup(Loc.t("popup.all"), view.player_view() + Vector2(0.0, -110.0), "golden")
		"proc_pop":
			pass            # the machine shows its own popping (live kernels) and the speaker plays "pop"; no text
		"golden_found_by_robot":
			_popup(Loc.t("popup.golden_found"), view.player_view() + Vector2(0.0, -96.0), "golden")
		"swing":
			var pk: String = String(ev.get("pattern", ""))
			var tl: String = String(ev.get("tool", "hand"))
			if ["burst", "wave", "line", "strike", "boomerang"].has(pk):
				_shot(tl, pk, ev["from"], ev["pos"], float(ev.get("radius", 0.0)), {"burst": 0.5, "wave": 0.9, "line": 0.35, "strike": 0.8, "boomerang": 0.5}[pk])
		"boomerang_back":
			_shot("boomerang", "back", ev["pos"], ev["from"], 0.0, 0.3)
		"talent_fx":
			var kn: String = String(ev.get("kind", ""))
			_gate(view._to_view(ev["pos"]))             # the expanding ring of a gate, at the swing: seen as a pulse across the reach
			_popup(Loc.t("popup." + kn) if ["chain", "shockwave", "finale"].has(kn) else Loc.t("popup.talent"), view.player_view() + Vector2(0.0, -70.0), "corn")
		"respec":
			_popup(Loc.t("popup.refund"), view.player_view() + Vector2(0.0, -86.0), "golden")
		"golden_drop":
			_bounce(at, view._to_view(ev.get("ear", ev.get("pos", Vector2.ZERO))), int(ev.get("id", -1)))
		"area_cleared":
			_gate(view.player_view())              # the same expanding ring as a gate opening, at the player: this area is DONE
			_popup(Loc.t("popup.cleared"), view.player_view() + Vector2(0.0, -86.0), "corn")
		"key":
			_key()
		"gate_open":
			_gate(at)


func _popup(text: String, at: Vector2, kind: String) -> void:
	# batching: a popup of the same kind near a live young one adds to it
	for p: Dictionary in popups:
		if p["kind"] == kind and float(p["t"]) < Defs.FX_COALESCE_SEC and (p["at"] as Vector2).distance_to(at) < Defs.FX_COALESCE_PX:
			p["count"] = int(p["count"]) + 1
			if kind == "corn":
				p["text"] = "+%d" % (int(p["count"]) + (int(p["base"]) - 1))
			p["t"] = 0.0
			stats["merged"] += 1
			return
	if popups.size() >= Defs.FX_MAX_POPUPS:
		stats["dropped"] += 1
		return
	var base: int = 1
	if kind == "corn" and text.begins_with("+"):
		base = int(text.substr(1))
	popups.append({"text": text, "at": at, "t": 0.0, "dur": 0.85, "count": 1, "kind": kind, "base": base})
	stats["started"] += 1


func _flight(from: Vector2, kind: String, sprite: String, to: Variant = null, delay: float = 0.0) -> void:
	if flights.size() >= Defs.FX_MAX_FLIGHTS:
		stats["dropped"] += 1
		return
	flights.append({"sprite": sprite, "from": from, "to": to, "delay": delay, "t": 0.0, "dur": 0.38 if to == null else 0.5, "lift": 46.0 if to == null else 60.0, "kind": kind})
	stats["started"] += 1


## The ear leaves the plant and bounces to where it will lie; only then does the ear that stays
## on the ground become visible (view.reveal_ear), so there is one ear, never two.
func _bounce(at: Vector2, to: Vector2, id: int) -> void:
	if bounces.size() >= Defs.FX_MAX_FLIGHTS:
		stats["dropped"] += 1
		if id >= 0:
			view.reveal_ear(id)
		return
	bounces.append({"sprite": "corn/drop", "at": at + Vector2(0.0, -30.0), "to": to, "id": id, "t": 0.0, "dur": 0.62})
	stats["started"] += 1


var pops: Array = []              # {at, t, dur}: the plant that was cut, for a moment
var pulls: Array = []             # {tool, from, to, t, dur}: a rake dragging an ear in / a vacuum's stream (bounded)
var shots: Array = []             # Step 23 harvest-tool shapes: {tool, kind, from (world), to (world), r, t, dur} (at most 4 alive)


## A harvest tool's visible action, drawn from the swing event (world positions; the draw projects them). Presentation only: the plants
## were chosen and are cut by the simulation.
func _shot(tool: String, kind: String, from: Vector2, to: Vector2, r: float, dur: float) -> void:
	if shots.size() >= 4:
		stats["dropped"] += 1
		return
	shots.append({"tool": tool, "kind": kind, "from": from, "to": to, "r": r, "t": 0.0, "dur": dur})
	stats["started"] += 1


func _pull(tool: String, from: Vector2, to: Vector2) -> void:
	if pulls.size() >= 6:
		stats["dropped"] += 1
		return
	pulls.append({"tool": tool, "from": from, "to": to, "t": 0.0, "dur": 0.32 if tool == "rake" else 0.4})
	stats["started"] += 1


func _pop(at: Vector2) -> void:
	if pops.size() >= 6:
		stats["dropped"] += 1
		return
	pops.append({"at": at, "t": 0.0, "dur": 0.22})
	stats["started"] += 1


func _wobble(ev: Dictionary, at: Vector2) -> void:
	var uid: int = int(ev.get("uid", -1))
	for w: Dictionary in wobbles:
		if int(w["uid"]) == uid:
			w["t"] = 0.0             # hit again while swaying: restart the sway, keep the node
			return
	if wobbles.size() >= Defs.FX_MAX_WOBBLES or uid < 0:
		stats["dropped"] += 1
		return
	var lost: int = clampi(int(ev.get("max", 3)) - int(ev.get("hp", 3)), 0, 2)
	var sprite: String = ("corn/hit_%d" % lost) if lost > 0 else "corn/idle_" + ["a", "b", "c"][int(ev.get("variant", 0)) % 3]
	var band: int = view._band_of(at.y)
	var node: Node2D = _take_node()
	node.z_index = band
	node.position = at
	node.set_meta("sprite", sprite)
	node.set_meta("angle", 0.0)
	node.visible = true
	view.set_suppressed(uid, band, true)
	wobbles.append({"uid": uid, "band": band, "sprite": sprite, "at": at, "t": 0.0, "dur": 0.55, "node": node})
	stats["started"] += 1


func _key() -> void:
	if keys.size() >= 1:
		return
	keys.append({"t": 0.0, "dur": 0.9})
	stats["started"] += 1


func _gate(at: Vector2) -> void:
	if gates.size() >= 2:
		stats["dropped"] += 1
		return
	gates.append({"at": at, "t": 0.0, "dur": 0.6})
	stats["started"] += 1


# --- the pooled wobble nodes (a fixed few, reused) -----------------------------------------------

class WobbleNode extends Node2D:
	var atlas
	func _draw() -> void:
		var sname: String = get_meta("sprite", "corn/idle_a")
		var ang: float = float(get_meta("angle", 0.0))
		var squash: float = 1.0 - absf(ang) * 0.35
		# sway about the foot: the transform pivots on the anchor, which is the origin here
		draw_set_transform(Vector2.ZERO, ang, Vector2(1.0 + absf(ang) * 0.3, squash))
		atlas.draw(self, sname, Vector2.ZERO)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _take_node() -> Node2D:
	for n: Node2D in _wobble_nodes:
		if not n.visible:
			return n
	var n := WobbleNode.new()
	n.atlas = atlas
	n.visible = false
	view.add_child(n)
	_wobble_nodes.append(n)
	return n


func _end_wobble(w: Dictionary) -> void:
	view.set_suppressed(int(w["uid"]), int(w["band"]), false)
	var n: Node2D = w["node"]
	n.visible = false


# --- time ----------------------------------------------------------------------------------------

var hint_pos: Vector2 = Vector2.ZERO
var hint_kind: String = ""
var _hint_t: float = 0.0
var hints_shown: int = 0            # how many times a hint began to show (the 20 s rule: never for a player who is progressing)


func update(dt: float) -> void:
	_mach_t += dt
	if view != null and (view.sim.processor_active() or not view.sim.robots.bots.is_empty()):
		queue_redraw()
	# the 20 s hint: a pulsing ring on the next thing to do, wordless. Asked of the sim a few times a second.
	_hint_t += dt
	if Engine.get_process_frames() % 6 == 0:
		var h: Dictionary = view.sim.hint()
		if h.is_empty():
			hint_kind = ""
		else:
			if hint_kind == "":
				hints_shown += 1
			hint_kind = String(h["kind"])
			hint_pos = view._to_view(h["pos"])
	if hint_kind != "":
		queue_redraw()
	if alive() == 0:
		return
	for p: Dictionary in popups:
		p["t"] = float(p["t"]) + dt / float(p["dur"])
	popups = popups.filter(func(p): return float(p["t"]) < 1.0)
	var arrived: Array = []
	for f: Dictionary in flights:
		if float(f.get("delay", 0.0)) > 0.0:
			f["delay"] = float(f["delay"]) - dt
			continue
		f["t"] = float(f["t"]) + dt / float(f["dur"])
		if float(f["t"]) >= 1.0:
			arrived.append(f["kind"])
	flights = flights.filter(func(f): return float(f["t"]) < 1.0)
	for kind in arrived:
		stats["landed"] += 1
		landed.emit(kind)
	for b: Dictionary in bounces:
		b["t"] = float(b["t"]) + dt / float(b["dur"])
		if float(b["t"]) >= 1.0 and int(b["id"]) >= 0:
			view.reveal_ear(int(b["id"]))
	bounces = bounces.filter(func(b): return float(b["t"]) < 1.0)
	for pp: Dictionary in pops:
		pp["t"] = float(pp["t"]) + dt / float(pp["dur"])
	pops = pops.filter(func(pp): return float(pp["t"]) < 1.0)
	for pl: Dictionary in pulls:
		pl["t"] = float(pl["t"]) + dt / float(pl["dur"])
	pulls = pulls.filter(func(pl): return float(pl["t"]) < 1.0)
	for sh: Dictionary in shots:
		sh["t"] = float(sh["t"]) + dt / float(sh["dur"])
	shots = shots.filter(func(sh): return float(sh["t"]) < 1.0)
	for w: Dictionary in wobbles:
		w["t"] = float(w["t"]) + dt / float(w["dur"])
		var n: Node2D = w["node"]
		n.set_meta("angle", Anim.wobble(float(w["t"])) * deg_to_rad(7.0))
		n.queue_redraw()
	var done: Array = wobbles.filter(func(w): return float(w["t"]) >= 1.0)
	for w: Dictionary in done:
		_end_wobble(w)
	wobbles = wobbles.filter(func(w): return float(w["t"]) < 1.0)
	for k: Dictionary in keys:
		k["t"] = float(k["t"]) + dt / float(k["dur"])
		if float(k["t"]) >= 1.0:
			stats["landed"] += 1
			landed.emit("key")
	keys = keys.filter(func(k): return float(k["t"]) < 1.0)
	for g: Dictionary in gates:
		g["t"] = float(g["t"]) + dt / float(g["dur"])
	gates = gates.filter(func(g): return float(g["t"]) < 1.0)
	queue_redraw()


# --- drawing ---------------------------------------------------------------------------------------

func _draw() -> void:
	if view == null:
		return
	_draw_machine()
	_draw_automation()
	if hint_kind != "":
		var pulse: float = 0.5 + 0.5 * sin(_hint_t * 5.0)
		var rr: float = 20.0 + 8.0 * pulse
		draw_arc(hint_pos + Vector2(0, -6), rr, 0.0, TAU, 36, Color(1.0, 0.9, 0.3, 0.55 + 0.4 * pulse), 3.0, true)
		draw_arc(hint_pos + Vector2(0, -6), rr * 0.6, 0.0, TAU, 28, Color(1.0, 0.95, 0.6, 0.35 + 0.3 * pulse), 2.0, true)
		var bob: float = 6.0 * sin(_hint_t * 6.0)
		var tip: Vector2 = hint_pos + Vector2(0, -42.0 + bob)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(0, 10), tip + Vector2(-8, -2), tip + Vector2(8, -2)]), Color(1.0, 0.9, 0.3, 0.9))
	var basket: Vector2 = view.player_view() + Vector2(20.0, -44.0)
	for b: Dictionary in bounces:
		var u: float = float(b["t"])
		var h: float = Anim.bounce_height(u)
		var ground: Vector2 = (b["at"] as Vector2 + Vector2(0.0, 30.0)).lerp(b["to"], Anim.ease_out_cubic(minf(u * 1.6, 1.0)))
		var at: Vector2 = ground + Vector2(0.0, -4.0 - h * 30.0)
		_shadow(ground, 7.0 - h * 3.0, 0.22 - h * 0.1)
		atlas.draw(self, b["sprite"], at, false, Color(1, 1, 1, Anim.envelope(u, 0.0, 0.15)))
	for sh: Dictionary in shots:
		_draw_shot(sh)
	for pl: Dictionary in pulls:
		var u3: float = float(pl["t"])
		var fr: Vector2 = pl["from"]
		var to: Vector2 = pl["to"]
		var dirv: Vector2 = (to - fr).normalized()
		var nrm := Vector2(-dirv.y, dirv.x)
		if pl["tool"] == "rake":
			# the rake reaches out to the ear, then drags it back: a long handle and a row of tines
			var head: Vector2 = fr.lerp(to, 1.0 - absf(1.0 - 2.0 * u3))
			draw_line(fr, head, Color(0.45, 0.28, 0.12, 0.95), 4.0)
			draw_line(head - nrm * 9.0, head + nrm * 9.0, Color(0.55, 0.55, 0.6, 0.95), 4.0)
			for q in 4:
				var o: float = (float(q) / 3.0 - 0.5) * 16.0
				draw_line(head + nrm * o, head + nrm * o + dirv * 6.0, Color(0.85, 0.88, 0.92, 0.95), 2.0)
		else:
			# the vacuum: a wide nozzle, a cone of suction, and ears streaming into it
			var nozzle: Vector2 = fr + dirv * 16.0
			var tip: Vector2 = fr.lerp(to, 0.8)
			draw_colored_polygon(PackedVector2Array([nozzle + nrm * 7.0, nozzle - nrm * 7.0, tip - nrm * 22.0, tip + nrm * 22.0]), Color(0.4, 0.75, 0.95, 0.30 * (1.0 - u3)))
			draw_line(fr, nozzle, Color(0.35, 0.37, 0.42, 0.95), 11.0)
			for q in 7:
				var phase: float = fposmod(u3 * 3.0 + float(q) / 7.0, 1.0)
				var ptn: Vector2 = tip.lerp(nozzle, phase) + nrm * (float(q % 3) - 1.0) * 9.0 * (1.0 - phase)
				draw_circle(ptn, 2.6, Color(1.0, 0.9, 0.35, 0.85))
	for pp: Dictionary in pops:
		var pu: float = float(pp["t"])
		_sprite_scaled("corn/pop", pp["at"], 1.0 + 0.25 * pu, Color(1, 1, 1, 1.0 - pu))
	for f: Dictionary in flights:
		if float(f.get("delay", 0.0)) > 0.0:
			continue
		var u2: float = Anim.ease_in_out(float(f["t"]))
		var p: Vector2 = Anim.arc(f["from"], f["to"] if f["to"] != null else basket, float(f["lift"]), u2)
		var sc: float = lerpf(1.0, 0.55, u2)
		_sprite_scaled(f["sprite"], p, sc, Color(1, 1, 1, Anim.envelope(float(f["t"]), 0.0, 0.2)))
	for g: Dictionary in gates:
		var gu: float = float(g["t"])
		var r: float = 14.0 + Anim.ease_out_cubic(gu) * 46.0
		draw_arc(g["at"] + Vector2(0, -10), r, 0.0, TAU, 40, Color(1.0, 0.85, 0.35, 1.0 - gu), 3.0, true)
		for k in 6:
			var a: float = float(k) / 6.0 * TAU + gu
			draw_line(g["at"] + Vector2(0, -10) + Vector2.from_angle(a) * (r + 4.0), g["at"] + Vector2(0, -10) + Vector2.from_angle(a) * (r + 10.0 + 8.0 * gu), Color(1, 0.95, 0.6, 1.0 - gu), 2.0)
	for k: Dictionary in keys:
		_draw_key(float(k["t"]), basket)
	for p: Dictionary in popups:
		var pu: float = float(p["t"])
		var rise: float = Anim.ease_out_cubic(pu) * 30.0
		var col: Color = Color("#fff3c4") if p["kind"] == "corn" else (Color("#ffd23f") if p["kind"] == "golden" else Color("#d8f5a0"))
		var a2: float = Anim.envelope(pu, 0.1, 0.4)
		var pos: Vector2 = (p["at"] as Vector2) + Vector2(0.0, -rise)
		var pop: float = Anim.ease_out_back(minf(pu * 4.0, 1.0))
		var size: int = int(round(15.0 * (0.7 + 0.3 * pop)))
		draw_string_outline(_font, pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER, -1.0, size, 4, Color(0.25, 0.14, 0.04, a2))
		draw_string(_font, pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER, -1.0, size, Color(col.r, col.g, col.b, a2))


## A circle on the ground (world radius) projected through the view, as an outline: the footprint of a burst, a wave or a strike.
func _ground_ring(centre: Vector2, r_world: float, col: Color, width: float) -> void:
	if r_world < 0.12:
		return                       # a ring this small is a degenerate polygon (the engine cannot triangulate it)
	var pts := PackedVector2Array()
	for i in 25:
		var a: float = float(i) / 24.0 * TAU
		pts.append(view._to_view(centre + Vector2(cos(a), sin(a)) * r_world))
	var fill := Color(col.r, col.g, col.b, col.a * 0.22)
	draw_colored_polygon(pts, fill)
	draw_polyline(pts, Color(0.25, 0.14, 0.04, minf(col.a * 1.4, 0.9)), width + 3.0, true)       # a dark edge so the ring reads over the corn
	draw_polyline(pts, Color(col.r, col.g, col.b, minf(col.a * 1.5, 1.0)), width, true)


func _draw_shot(sh: Dictionary) -> void:
	var u: float = float(sh["t"])
	var a: float = clampf(1.3 - u, 0.0, 1.0)
	var from: Vector2 = view._to_view(sh["from"]) + Vector2(0.0, -30.0)
	var to: Vector2 = view._to_view(sh["to"])
	var kind: String = String(sh["kind"])
	var orange := Color(1.0, 0.62, 0.2, a)
	var gold := Color(1.0, 0.86, 0.35, a)
	match kind:
		"boomerang":
			# out along a curve, a spinning wooden crescent
			var p: Vector2 = Anim.arc(from, to + Vector2(0.0, -10.0), 26.0, Anim.ease_out_cubic(u))
			draw_arc(p, 9.0, u * 22.0, u * 22.0 + 2.6, 10, Color(0.62, 0.4, 0.18, 1.0), 5.0, true)
			draw_arc(p, 9.0, u * 22.0, u * 22.0 + 2.6, 10, Color(0.9, 0.7, 0.4, 1.0), 2.0, true)
		"back":
			var p2: Vector2 = Anim.arc(view._to_view(sh["from"]) + Vector2(0.0, -10.0), view._to_view(sh["to"]) + Vector2(0.0, -30.0), -22.0, u)
			draw_arc(p2, 9.0, -u * 22.0, -u * 22.0 + 2.6, 10, Color(0.62, 0.4, 0.18, 1.0), 5.0, true)
			draw_arc(p2, 9.0, -u * 22.0, -u * 22.0 + 2.6, 10, Color(0.9, 0.7, 0.4, 1.0), 2.0, true)
		"burst":
			var big: bool = String(sh["tool"]) == "cannon"
			var flight: float = minf(u * 2.0, 1.0)
			if u < 0.5:
				# the orb (grenade) / oversized ball (cannon) arcs in, a cartoon bounce
				var bp: Vector2 = Anim.arc(from, to, 38.0 if not big else 56.0, Anim.ease_in_out(flight))
				draw_circle(bp, 6.0 if not big else 11.0, Color(0.25, 0.3, 0.2, 1.0))
				draw_circle(bp + Vector2(-1.5, -2.0), 2.5 if not big else 4.0, Color(0.7, 0.85, 0.55, 1.0))
			else:
				var k: float = (u - 0.5) * 2.0
				_ground_ring(sh["to"], float(sh["r"]) * Anim.ease_out_cubic(k), gold, 4.0)
				_ground_ring(sh["to"], float(sh["r"]) * 0.6 * Anim.ease_out_cubic(k), orange, 3.0)
		"line":
			var beam_to: Vector2 = view._to_view((sh["from"] as Vector2) + ((sh["to"] as Vector2) - (sh["from"] as Vector2)).normalized() * 6.0)
			var w: float = 8.0 * Anim.envelope(u, 0.1, 0.5)
			draw_line(from, beam_to, Color(1.0, 0.2, 0.3, 0.35 * a), w + 6.0, true)
			draw_line(from, beam_to, Color(1.0, 0.55, 0.6, 0.9 * a), w, true)
			draw_line(from, beam_to, Color(1.0, 1.0, 1.0, a), maxf(w * 0.35, 1.0), true)
		"strike":
			var sp: float = 1.5
			for off in [Vector2.ZERO, Vector2(sp, 0.0), Vector2(-sp, 0.0), Vector2(0.0, sp), Vector2(0.0, -sp)]:
				var c0: Vector2 = (sh["to"] as Vector2) + off
				if u < 0.45:
					# the tiny farm plane passes over; its shadow runs along the ground
					var sx: float = lerpf(-1.0, 1.0, u / 0.45)
					var sp2: Vector2 = view._to_view(c0 + Vector2(sx * 2.4, 0.0))
					_shadow(sp2, 9.0, 0.3)
					if off == Vector2.ZERO:
						draw_colored_polygon(PackedVector2Array([sp2 + Vector2(-14, -52), sp2 + Vector2(12, -52), sp2 + Vector2(18, -46), sp2 + Vector2(-14, -46)]), Color(0.85, 0.2, 0.15, 1.0))
						draw_line(sp2 + Vector2(-4, -52), sp2 + Vector2(-4, -60), Color(0.3, 0.3, 0.35, 1.0), 3.0)
				else:
					_ground_ring(c0, float(sh["r"]) * Anim.ease_out_cubic((u - 0.45) / 0.55), orange, 3.0)
		"wave":
			if u < 0.3:
				# a huge cartoon seed drops in, with a wind-up wobble before it lands
				var sp3: Vector2 = view._to_view(sh["to"]) + Vector2(0.0, -150.0 * (1.0 - Anim.ease_in_out(u / 0.3)))
				draw_circle(sp3, 20.0, Color(0.55, 0.35, 0.15, 1.0))
				draw_circle(sp3 + Vector2(-5, -6), 7.0, Color(0.85, 0.65, 0.35, 1.0))
			else:
				var k2: float = (u - 0.3) / 0.7
				for q in 3:
					_ground_ring(sh["to"], float(sh["r"]) * clampf(k2 * (1.0 - 0.18 * q), 0.0, 1.0), Color(1.0, 0.75 - 0.15 * q, 0.25, a), 5.0 - q)


func _shadow(at: Vector2, rx: float, alpha: float) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		var a: float = float(i) / 14.0 * TAU
		pts.append(at + Vector2(cos(a) * rx, sin(a) * rx * 0.38))
	draw_colored_polygon(pts, Color(0, 0, 0, clampf(alpha, 0.0, 0.5)))


func _sprite_scaled(sname: String, at: Vector2, sc: float, mod: Color) -> void:
	var d: Rect2 = atlas.dst(sname, Vector2.ZERO)
	draw_set_transform(at, 0.0, Vector2(sc, sc))
	draw_texture_rect_region(atlas.texture(sname), d, atlas.src(sname), mod)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The key: a LABELLED PLACEHOLDER drawn with primitives (the supplied sheets have
## no key). pop -> hover -> absorb: rises from the feet with a back-ease, bobs over
## the head, then shrinks into the basket.
var _mach_t: float = 0.0
const ROBOT_SCALE := 1.35
var flip_of: Dictionary = {}       # robot id -> last facing (sprite mirrored = moving right; the pack art faces left), so a stopped robot keeps its facing

## The depot (a pile of loose ears and a rack of counted crates) and the robots, drawn from the simulation every frame. A robot is a small
## coloured body with a role mark (harvester: a blade that swings; collector: a basket; hauler: a cart with its crates), a shadow, and a
## STATUS DOT over its head: green = working, grey = idle because there is nothing to do (depleted / no input), amber = waiting (loading /
## wallet), red = blocked (depot full). The reason is in the debug window; the colour is the only cue the player needs.
func _draw_automation() -> void:
	var sim = view.sim
	var an: String = sim.area
	if not sim.robots.available(an):
		return
	var dp: Dictionary = sim.robots.depot_of(an)
	var any: bool = not sim.robots.bots.is_empty() or int(dp["loose"]) > 0 or not (dp["crates"] as Array).is_empty()
	if not any:
		return
	var site: Vector2 = view._to_view(sim.robots.depot_site(an))
	draw_circle(site + Vector2(0.0, 4.0), 30.0, Color(0.25, 0.18, 0.1, 0.35))
	var loose: int = int(dp["loose"])
	for q in mini(loose, 24):
		var a: float = float(q) * 2.4
		draw_circle(site + Vector2(cos(a) * (3.0 + float(q % 5) * 2.0) - 14.0, sin(a) * 4.0 + 2.0 - float(q / 6) * 3.0), 3.2, Color(0.98, 0.82, 0.2))
	var crates: Array = dp["crates"]
	for q in crates.size():
		var cx: float = site.x + 4.0 + float(q % 5) * 11.0
		var cy: float = site.y - 2.0 - float(q / 5) * 10.0
		draw_rect(Rect2(cx, cy, 10.0, 9.0), Color(0.62, 0.42, 0.2))
		draw_rect(Rect2(cx, cy, 10.0, 9.0), Color(0.3, 0.18, 0.08), false, 1.0)
		if int(crates[q]) < Defs.CRATE_SIZE:
			draw_rect(Rect2(cx + 2.0, cy + 2.0, 6.0, 2.0), Color(0.9, 0.4, 0.2))           # a PARTIAL crate carries an orange stripe
	if crates.size() >= Defs.DEPOT_MAX_CRATES:
		draw_circle(site + Vector2(0.0, -26.0), 6.0, Color(0.85, 0.15, 0.12))
	for b: Dictionary in sim.robots.bots:
		if b["area"] != an:
			continue
		var wp: Vector2 = (b["prev"] as Vector2).lerp(b["pos"], view.robot_alpha)
		var p: Vector2 = view._to_view(wp)
		var role: String = b["role"]
		var col: Color = Defs.ROBOT_COLORS[role]
		var loaded: bool = (role == "harvester" and b["st"] == "swing") or (role == "collector" and int(b["inv"]) > 0) or (role == "hauler" and not (b["crates"] as Array).is_empty())
		var spr: String = "robot/%s%s" % [role, "_load" if loaded else ""]
		var use_sprite: bool = view.atlas.has(spr)      # Step 20: the v02 pack art; the primitive body below is the fallback only
		var rs: float = 1.0 if use_sprite else ROBOT_SCALE
		draw_set_transform(p * (1.0 - rs), 0.0, Vector2(rs, rs))      # primitive robots are drawn 1.35x so they read next to the farmer; undone below
		var bob: float = 2.0 * sin(_mach_t * 9.0 + float(b["id"])) if b["st"] in ["move", "to_depot", "to_machine", "to_sell", "seek"] else 0.0
		_shadow(p + Vector2(0.0, 4.0), 13.0 if use_sprite else 11.0, 0.3)
		if use_sprite:
			var dxr: float = (b["pos"] as Vector2).x - (b["prev"] as Vector2).x
			var flip: bool = dxr > 0.0005 or (dxr >= -0.0005 and bool(flip_of.get(int(b["id"]), false)))
			flip_of[int(b["id"])] = flip
			view.atlas.draw(self, spr, p + Vector2(0.0, bob), flip)
		else:
			var body := Rect2(p.x - 9.0, p.y - 24.0 + bob, 18.0, 20.0)
			draw_rect(body, col.darkened(0.25))
			draw_rect(Rect2(body.position.x + 1.5, body.position.y + 1.5, body.size.x - 3.0, body.size.y - 3.0), col)
			draw_rect(Rect2(p.x - 6.0, p.y - 20.0 + bob, 12.0, 6.0), Color(0.12, 0.12, 0.15))      # the visor
			draw_circle(Vector2(p.x - 3.0, p.y - 17.0 + bob), 1.6, Color(0.7, 0.95, 1.0))
			draw_circle(Vector2(p.x + 3.0, p.y - 17.0 + bob), 1.6, Color(0.7, 0.95, 1.0))
			match role:
				"harvester":
					var sw: float = sin(_mach_t * 14.0) * 0.9 if b["st"] == "swing" else -0.6
					var tip: Vector2 = Vector2(p.x + 8.0, p.y - 12.0 + bob) + Vector2(cos(sw), sin(sw)) * 14.0
					draw_line(Vector2(p.x + 8.0, p.y - 12.0 + bob), tip, Color(0.85, 0.85, 0.9), 3.0)
				"collector":
					draw_rect(Rect2(p.x + 7.0, p.y - 14.0 + bob, 9.0, 8.0), Color(0.55, 0.36, 0.16))
					for q in mini(int(b["inv"]), 5):
						draw_circle(Vector2(p.x + 9.5 + float(q) * 1.4, p.y - 16.0 + bob - float(q % 2)), 2.0, Color(0.98, 0.82, 0.2))
				"hauler":
					draw_rect(Rect2(p.x - 14.0, p.y - 8.0, 28.0, 6.0), Color(0.4, 0.28, 0.12))
					draw_circle(Vector2(p.x - 9.0, p.y - 1.0), 3.0, Color(0.15, 0.15, 0.15))
					draw_circle(Vector2(p.x + 9.0, p.y - 1.0), 3.0, Color(0.15, 0.15, 0.15))
					for q in mini((b["crates"] as Array).size(), 4):
						draw_rect(Rect2(p.x - 12.0 + float(q) * 7.0, p.y - 17.0, 7.0, 8.0), Color(0.62, 0.42, 0.2))
						draw_rect(Rect2(p.x - 12.0 + float(q) * 7.0, p.y - 17.0, 7.0, 8.0), Color(0.3, 0.18, 0.08), false, 1.0)
		var dot: Color = Color(0.3, 0.9, 0.35)
		match String(b["st"]):
			"idle":
				dot = Color(0.85, 0.15, 0.12) if b["why"] in ["depot_full"] else (Color(0.95, 0.75, 0.2) if b["why"] in ["wallet_full", "ground_full"] else Color(0.6, 0.6, 0.62))
			"load":
				dot = Color(0.95, 0.75, 0.2)
		var dot_y: float = (-58.0 if use_sprite else -32.0)
		draw_circle(Vector2(p.x, p.y + dot_y + bob), 4.2, Color(0.08, 0.08, 0.08, 0.8))
		draw_circle(Vector2(p.x, p.y + dot_y + bob), 3.0, dot)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## The machine's live parts: three small fill gauges (corn waiting / popcorn / seasoned), kernels popping out of the glass while it
## works, orange seasoning sparks, and a blinking red mark when its output is full (the machine is BLOCKED -- collect to resume). The
## gauges turn red when full. No text.
func _draw_machine() -> void:
	var sim = view.sim
	if not sim.processor_active() or not Defs.AREAS[sim.area].has("sell") or sim.area == "tutorial" or sim.area == "test_plot":
		return
	var P: Dictionary = Defs.PROCESSOR
	var pr: Dictionary = sim.processor_of(sim.area)
	var c: Vector2 = view._to_view(Defs.processor_site(sim.area))
	var gx: float = c.x - 30.0
	var gy: float = c.y - 118.0
	var specs: Array = [["in", "cap_in", Color(0.9, 0.78, 0.2)], ["pop", "cap_pop", Color(1.0, 0.97, 0.85)]]
	if sim.seasoning_on():
		specs.append(["sea", "cap_sea", Color(1.0, 0.55, 0.12)])
	var blocked: bool = int(pr["pop"]) >= int(P["cap_pop"]) and int(pr["in"]) > 0
	for k in specs.size():
		var sp: Array = specs[k]
		var frac: float = float(pr[sp[0]]) / float(P[sp[1]])
		var x: float = gx + float(k) * 20.0
		draw_rect(Rect2(x, gy, 14.0, 36.0), Color(0.1, 0.1, 0.1, 0.75))
		var col: Color = Color(0.9, 0.2, 0.15) if frac >= 1.0 else sp[2]
		draw_rect(Rect2(x + 2.0, gy + 34.0 - 32.0 * frac, 10.0, 32.0 * frac), col)
	if int(pr["in"]) >= 1 and int(pr["pop"]) < int(P["cap_pop"]) and atlas.has("machine/popcorn_on"):
		atlas.draw(self, "machine/popcorn_on", c)      # Step 20: the working frame over the static body
	if int(pr["in"]) >= 1 and int(pr["pop"]) < int(P["cap_pop"]):
		for q in 5:
			var ph: float = fposmod(_mach_t * 1.6 + float(q) * 0.2, 1.0)
			var kx: float = c.x - 16.0 + float(q) * 8.0 + sin(ph * 9.0 + float(q)) * 4.0
			var ky: float = c.y - 52.0 - 38.0 * sin(ph * PI)
			draw_circle(Vector2(kx, ky), 5.0, Color(1.0, 0.98, 0.88, 0.9 * (1.0 - ph * 0.5)))
	if sim.seasoning_on() and int(pr["t2"]) > 0:
		for q in 4:
			var ph2: float = fposmod(_mach_t * 2.0 + float(q) * 0.25, 1.0)
			draw_circle(Vector2(c.x + 98.0 + sin(float(q) * 2.0) * 9.0, c.y - 30.0 - 30.0 * ph2), 3.4, Color(1.0, 0.55, 0.12, 1.0 - ph2))
	if blocked and int(_mach_t * 2.5) % 2 == 0:
		var m: Vector2 = Vector2(c.x + 10.0, c.y - 134.0)
		draw_circle(m, 9.0, Color(0.85, 0.15, 0.12))
		draw_rect(Rect2(m.x - 1.5, m.y - 5.0, 3.0, 6.0), Color.WHITE)
		draw_rect(Rect2(m.x - 1.5, m.y + 2.5, 3.0, 2.5), Color.WHITE)


func _draw_key(t: float, basket: Vector2) -> void:
	var feet: Vector2 = view.player_view()
	var head: Vector2 = feet + Vector2(0.0, -118.0)
	var at: Vector2
	var sc: float = 1.0
	if t < 0.33:
		var u: float = Anim.ease_out_back(t / 0.33)
		at = feet.lerp(head, u)
		sc = 0.4 + 0.6 * u
	elif t < 0.62:
		at = head + Vector2(0.0, sin((t - 0.33) / 0.29 * TAU) * 3.0)
	else:
		var u2: float = Anim.ease_in_cubic((t - 0.62) / 0.38)
		at = head.lerp(basket, u2)
		sc = 1.0 - 0.7 * u2
	var gold := Color("#ffd23f")
	var edge := Color("#9a6a12")
	draw_set_transform(at, 0.0, Vector2(sc, sc))
	draw_circle(Vector2(-7, 0), 6.0, edge)
	draw_circle(Vector2(-7, 0), 4.2, gold)
	draw_circle(Vector2(-7, 0), 1.6, edge)
	draw_rect(Rect2(-2, -1.6, 15, 3.2), edge)
	draw_rect(Rect2(-1.5, -0.9, 14, 1.8), gold)
	draw_rect(Rect2(8, 0, 2.6, 5), edge)
	draw_rect(Rect2(8.6, 0.6, 1.4, 3.6), gold)
	draw_rect(Rect2(4, 0, 2.6, 4), edge)
	draw_rect(Rect2(4.6, 0.6, 1.4, 2.6), gold)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
