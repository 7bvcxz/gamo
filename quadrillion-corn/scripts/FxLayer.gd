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
const ToolLook = preload("res://scripts/ToolLook.gd")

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


func setup(view_: Object) -> void:
	view = view_
	atlas = view.atlas
	z_index = 4050


func clear() -> void:
	hint_kind = ""
	for f: Dictionary in flights:
		if f["kind"] == "golden":
			landed.emit("golden")                # she left before it reached her: it is hers all the same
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
	glints.clear()
	queue_redraw()


func alive() -> int:
	return popups.size() + flights.size() + bounces.size() + wobbles.size() + keys.size() + gates.size() + pops.size() + pulls.size() + shots.size() + glints.size()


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
			_popup("+%d" % int(ev.get("n", 1)), view.player_view() + Vector2(-34.0, -86.0), "corn")      # beside the count of the basket, not under it
		"sale":
			# the ears leave the basket one after another and fly to the sell point; the money appears there. Presentation only:
			# the ledger paid the whole sale on the tick it happened, whatever happens (or does not) on screen.
			var to_at: Vector2 = view._to_view(ev["to"]) if ev.has("to") else at
			var n: int = mini(int(ev.get("n", 1)), 12)
			for i in n:
				_flight(view.player_view() + Vector2(20.0, -44.0), "sale", "corn/drop", to_at + Vector2(0.0, -16.0), 0.05 * float(i))
			_popup("+" + (Fmt.money(int(ev["cents"])) if ev.has("cents") else str(ev.get("text", "$"))), to_at + Vector2(0.0, -58.0), "money")
		"golden_pickup":
			# She picks it up on the very tick it falls, nearly always. It is seen to fall first, then it flies: found, then taken.
			var wait: float = 0.0
			for b: Dictionary in bounces:
				if int(b["id"]) == int(ev.get("id", -2)):
					wait = (1.0 - float(b["t"])) * float(b["dur"])
			_flight(at, "golden", "corn/golden", null, wait)
		"proc_in":
			_flight(view.player_view() + Vector2(20.0, -44.0), "pickup", "corn/drop", view._to_view(ev["pos"]) + Vector2(0.0, -40.0))
		"proc_out":
			_flight(view._to_view(ev["pos"]) + Vector2(0.0, -40.0), "pickup", "item/seasoned" if ev.get("kind", "") == "seasoned" else "item/popcorn", view.player_view() + Vector2(20.0, -44.0))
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
				_shot(tl, pk, ev["from"], ev["pos"], float(ev.get("radius", 0.0)), int(ev.get("tick", view.sim.tick)) + Defs.HARVEST_HIT_DELAY_TICKS, float(ToolLook.of(tl)["after"]))
		"boomerang_back":
			_shot("boomerang", "back", ev["pos"], ev["from"], 0.0, int(ev.get("tick", view.sim.tick)) + BACK_TICKS, 0.0, BACK_TICKS)
		"talent_fx":
			var kn: String = String(ev.get("kind", ""))
			_gate(view._to_view(ev["pos"]))             # the expanding ring of a gate, at the swing: seen as a pulse across the reach
			_popup(Loc.t("popup." + kn) if ["chain", "shockwave", "finale"].has(kn) else Loc.t("popup.talent"), view.player_view() + Vector2(0.0, -70.0), "corn")
		"respec":
			_popup(Loc.t("popup.refund"), view.player_view() + Vector2(0.0, -86.0), "golden")
		"golden_drop":
			_bounce(at, view._to_view(ev.get("ear", ev.get("pos", Vector2.ZERO))), int(ev.get("id", -1)), "corn/golden")
			_glint(at)
		"area_cleared":
			_gate(view.player_view())              # the same expanding ring as a gate opening, at the player: this area is DONE
			_popup(Loc.t("popup.cleared"), view.player_view() + Vector2(0.0, -86.0), "corn")
			var gift: Dictionary = ev.get("reward", {})
			if gift.get("kind", "") == "tool" and bool(gift.get("new", false)):
				_key(GIFT_ART.get(gift["id"], "item/key"))        # the tool itself comes up over her head and goes into her basket
		"key":
			_key("item/key")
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
	if flights.size() >= Defs.FX_MAX_FLIGHTS and kind != "golden":      # there are fifteen of those in a whole game: none is dropped
		stats["dropped"] += 1
		return
	flights.append({"sprite": sprite, "from": from, "to": to, "delay": delay, "t": 0.0, "dur": 0.38 if to == null else 0.5, "lift": 46.0 if to == null else 60.0, "kind": kind})
	stats["started"] += 1


## The ear leaves the plant and bounces to where it will lie; only then does the ear that stays
## on the ground become visible (view.reveal_ear), so there is one ear, never two.
func _bounce(at: Vector2, to: Vector2, id: int, sprite: String = "corn/drop") -> void:
	if bounces.size() >= Defs.FX_MAX_FLIGHTS and sprite != "corn/golden":
		stats["dropped"] += 1
		if id >= 0:
			view.reveal_ear(id)
		return
	bounces.append({"sprite": sprite, "at": at + Vector2(0.0, -30.0), "to": to, "id": id, "t": 0.0, "dur": 0.62})
	stats["started"] += 1


var pops: Array = []              # {at, t, dur}: the plant that was cut, for a moment
var pulls: Array = []             # {tool, from, to, ears, t, dur}: the rake dragging ears in / the vacuum's stream (one: the tool in use)
var shots: Array = []             # Step 23 harvest-tool shapes: {tool, kind, from (world), to (world), mz (view), r, t, dur, hit} (at most 4 alive)
var glints: Array = []            # {at, t, dur}: a golden ear has just been found (at most 2: a second one in the same second is rare)


## A harvest tool's visible action, drawn from the swing event (world positions; the draw projects them). Presentation only: the plants
## were chosen and are cut by the simulation. `due` is the tick it lands on, `ticks` how long it flies, `after` how many seconds of it are
## seen once it has landed. On its way it is where the simulation's clock says (WorldView.strike), so it lands with the cut and not near it.
func _shot(tool: String, kind: String, from: Vector2, to: Vector2, r: float, due: int, after: float, ticks: int = Defs.HARVEST_HIT_DELAY_TICKS) -> void:
	shots = shots.filter(func(o: Dictionary) -> bool: return not (o["kind"] == "line" and float(o["w"]) >= 0.0))      # one beam: the machine has turned
	if shots.size() >= 4:
		stats["dropped"] += 1
		return
	var feet: Vector2 = view._to_view(from)
	var d: Vector2 = view._to_view(to) - feet
	var mz: Vector2 = feet + (ToolLook.muzzle(atlas, tool, d.normalized(), signf(d.x) if absf(d.normalized().x) > 0.35 else float(view._tool_side)) if d.length() > 0.5 else Vector2(0.0, -30.0))
	shots.append({"tool": tool, "kind": kind, "from": from, "to": to, "mz": mz, "r": r, "due": due, "ticks": ticks, "after": after, "w": -1.0})
	stats["started"] += 1


const BACK_TICKS := 9                    # Defs.TOOLS, the boomerang's back_ticks (test_tool_look holds them equal)
const GIFT_ART := {"pitchfork": "tool/pitchfork", "rake": "tool/rake", "knife": "tool/knife", "boomerang": "tool/boomerang", "vacuum": "tool/vacuum",
	"grenade": "tool/grenade", "cannon": "tool/cannon", "laser": "tool/laser", "airstrike": "fx/plane", "giant_bomb": "fx/bomb"}


## Golden ears on their way to her: found, but not in the basket's count yet (Hud).
func golden_coming() -> int:
	return flights.filter(func(f: Dictionary) -> bool: return f["kind"] == "golden").size()


## Whether a shot of this tool is in the air.
func airborne(tool: String) -> bool:
	return shots.any(func(o: Dictionary) -> bool: return o["tool"] == tool and float(o["w"]) < 0.0)


## The moment a golden ear shows itself: a shape and a colour nothing else in the game has (white rays that turn, no ring).
func _glint(at: Vector2) -> void:
	if glints.size() >= 2:
		stats["dropped"] += 1
		return
	glints.append({"at": at + Vector2(0.0, -26.0), "t": 0.0, "dur": 1.0})
	stats["started"] += 1


## One action of the rake or the vacuum: one tool, whatever it brings in. The simulation tells every ear by itself; the ears of one action
## come in one tick, before a frame has shown the tool, and join it.
func _pull(tool: String, from: Vector2, to: Vector2) -> void:
	for p: Dictionary in pulls:
		if p["tool"] == tool and float(p["t"]) == 0.0:
			if (p["ears"] as Array).size() < 6:
				(p["ears"] as Array).append(to)
			var sum := Vector2.ZERO
			for e: Vector2 in p["ears"]:
				sum += e
			p["to"] = sum / float((p["ears"] as Array).size())
			return
	pulls = [{"tool": tool, "from": from, "to": to, "ears": [to], "t": 0.0, "dur": 0.32 if tool == "rake" else 0.4}]        # she has one of each: the next action takes it over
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


func _key(sprite: String) -> void:
	if keys.size() >= 1:
		return
	keys.append({"t": 0.0, "dur": 0.9, "sprite": sprite})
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
	if view != null and (view.sim.processor_active() or not view.sim.robots.bots.is_empty() or not view.sim.golden_drops.is_empty()):
		queue_redraw()
	# the 20 s hint: a pulsing ring on the next thing to do, wordless. Asked of the sim a few times a second.
	_hint_t += dt
	if view.frame_no() % 6 == 0:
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
		if kind == "golden":
			_popup("+1", view.player_view() + Vector2(-34.0, -96.0), "golden")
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
		if float(sh["w"]) >= 0.0:
			sh["w"] = float(sh["w"]) + dt / maxf(float(sh["after"]), 0.001)
		elif int(view.sim.tick) >= int(sh["due"]):
			sh["w"] = 0.0                    # this frame shows the tick of the blow
	shots = shots.filter(func(sh): return float(sh["w"]) < (1.0 if float(sh["after"]) > 0.0 else 0.0))
	var beams: Array = shots.filter(func(sh): return sh["kind"] == "line" and float(sh["w"]) >= 0.0)
	if beams.size() > 1:                         # several ticks in one frame: only the last beam is still lit
		shots = shots.filter(func(sh): return not (sh["kind"] == "line" and float(sh["w"]) >= 0.0) or is_same(sh, beams[-1]))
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
	for gl: Dictionary in glints:
		gl["t"] = float(gl["t"]) + dt / float(gl["dur"])
	glints = glints.filter(func(gl): return float(gl["t"]) < 1.0)
	queue_redraw()


# --- drawing ---------------------------------------------------------------------------------------

func _draw() -> void:
	if view == null:
		return
	_draw_machine()
	_draw_automation()
	_draw_golden_marks()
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
			# the rake reaches out to the ear, then drags it back; the handle runs on to the hands
			var head: Vector2 = fr.lerp(to, 1.0 - absf(1.0 - 2.0 * u3))
			var xr: Transform2D = atlas.along("tool/rake", head, dirv)
			var end: Vector2 = atlas.placed("tool/rake", xr, "tail")
			if (fr - end).dot(dirv) < 0.0:
				draw_line(fr, end, Color(0.32, 0.18, 0.08, 0.95), 5.0)
				draw_line(fr, end, Color(0.60, 0.36, 0.17, 0.95), 3.0)
			atlas.draw_placed(self, "tool/rake", xr)
		else:
			# the vacuum: a wide nozzle, a cone of suction, and ears streaming into it
			var nozzle: Vector2 = fr + dirv * 24.0
			var tip: Vector2 = fr.lerp(to, 0.8)
			if (tip - nozzle).dot(dirv) > 2.0:
				draw_colored_polygon(PackedVector2Array([nozzle + nrm * 7.0, nozzle - nrm * 7.0, tip - nrm * 22.0, tip + nrm * 22.0]), Color(0.4, 0.75, 0.95, 0.30 * (1.0 - u3)))
			var xv: Transform2D = atlas.along("tool/vacuum", nozzle, dirv)
			draw_line(fr, atlas.placed("tool/vacuum", xv, "tail"), Color(0.28, 0.22, 0.20, 0.95), 8.0)
			draw_line(fr, atlas.placed("tool/vacuum", xv, "tail"), Color(0.45, 0.36, 0.33, 0.95), 4.0)
			atlas.draw_placed(self, "tool/vacuum", xv)
			for ear: Vector2 in pl["ears"]:
				for q in 3:
					var phase: float = fposmod(u3 * 3.0 + float(q) / 3.0, 1.0)
					draw_circle(ear.lerp(nozzle, phase), 2.6, Color(1.0, 0.9, 0.35, 0.85))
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
	for gl: Dictionary in glints:
		_draw_glint(gl["at"], float(gl["t"]))
	for k: Dictionary in keys:
		_draw_key(float(k["t"]), basket, k["sprite"])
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


## `v` = 0..1 the way to the target, there on the contact tick; `w` = 0..1 what is seen after it.
func _draw_shot(sh: Dictionary) -> void:
	var landed: bool = float(sh["w"]) >= 0.0
	var v: float = 1.0 if landed else view.strike(int(sh["due"]), int(sh["ticks"]))
	var w: float = clampf(float(sh["w"]), 0.0, 1.0)
	var open: float = 0.25 + 0.75 * Anim.ease_out_cubic(w)       # a ring is there on the frame of the blow, and opens from there
	var from: Vector2 = sh["mz"]
	var to: Vector2 = view._to_view(sh["to"])
	match String(sh["kind"]):
		"boomerang":
			_spin("tool/boomerang", Anim.arc(from, to + Vector2(0.0, -10.0), 26.0, Anim.ease_out_cubic(v)), v * 9.0)
		"back":
			_spin("tool/boomerang", Anim.arc(view._to_view(sh["from"]) + Vector2(0.0, -10.0), view._to_view(sh["to"]) + Vector2(0.0, -30.0), -22.0, v), 9.0 + v * 14.0)
		"burst":
			var big: bool = String(sh["tool"]) == "cannon"
			if not landed:
				# the seed grenade / the cannonball: in the air exactly as long as the swing
				var bp: Vector2 = Anim.arc(from, to + Vector2(0.0, -8.0), 38.0 if not big else 56.0, v)
				_shadow(view._to_view((sh["from"] as Vector2).lerp(sh["to"], v)), 6.0 if not big else 9.0, 0.25)
				draw_circle(bp, 6.5 if not big else 10.0, Color(0.10, 0.12, 0.08))
				draw_circle(bp, 5.5 if not big else 9.0, Color(0.30, 0.55, 0.25) if not big else Color(0.27, 0.25, 0.27))
				draw_circle(bp + Vector2(-1.5, -2.0), 2.0 if not big else 3.4, Color(0.75, 0.90, 0.60) if not big else Color(0.62, 0.58, 0.60))
				if v < 0.5:
					_puff(from, v * 2.0, 5 if big else 3, 12.0 if big else 7.0)
			else:
				var a: float = 1.0 - w
				_ground_ring(sh["to"], float(sh["r"]) * open, Color(0.97, 0.94, 0.86, a), 4.0)
				_puff(to, w, 7 if big else 5, 20.0 if big else 14.0)
		"line":
			var far: Vector2 = view._to_view((sh["from"] as Vector2) + ((sh["to"] as Vector2) - (sh["from"] as Vector2)).normalized() * 2.0 * float(view.sim.stat("harvest_range")))
			if not landed:
				# it charges while the swing runs; the light is there on the tick that cuts
				draw_circle(from, 3.0 + 7.0 * v, Color(1.0, 0.45, 0.35, 0.45))
				draw_circle(from, 1.5 + 3.5 * v, Color(1.0, 0.95, 0.9, 0.95))
			else:
				var a2: float = 1.0 - w * w
				var bw: float = 9.0 * (1.0 - 0.6 * w)
				draw_line(from, far, Color(1.0, 0.2, 0.3, 0.40 * a2), bw + 6.0, true)
				draw_line(from, far, Color(1.0, 0.5, 0.55, 0.95 * a2), bw, true)
				draw_line(from, far, Color(1.0, 1.0, 1.0, a2), maxf(bw * 0.4, 1.0), true)
		"strike":
			# the little farm plane is over the target on the contact tick, and flies on
			var along: float = lerpf(-5.0, 0.0, v) if not landed else 9.0 * w
			var ground: Vector2 = view._to_view((sh["to"] as Vector2) + Vector2(along, 0.0))
			var fade: float = 1.0 if not landed else 1.0 - Anim.ease_in_cubic(w)
			_shadow(ground, 16.0, 0.28 * fade)
			for c0: Vector2 in strike_places(String(sh["tool"]), sh["to"]):
				if landed:
					_ground_ring(c0, float(sh["r"]) * open, Color(0.97, 0.94, 0.86, 1.0 - w), 3.0)
				elif v > 0.4:
					# five seed sacks fall from it
					var fall: float = (v - 0.4) / 0.6
					var pv: Vector2 = view._to_view(c0) + Vector2(0.0, -64.0 * (1.0 - fall * fall))
					draw_circle(pv, 4.5, Color(0.25, 0.15, 0.08))
					draw_circle(pv, 3.4, Color(0.80, 0.58, 0.32))
			atlas.draw_placed(self, "fx/plane", atlas.along("fx/plane", ground + Vector2(0.0, -70.0), Iso.to_screen(Vector2(1.0, 0.0))), Color(1.0, 1.0, 1.0, fade))
		"wave":
			if not landed:
				var bv: Vector2 = Anim.arc(from, to, 60.0, v)
				_shadow(view._to_view((sh["from"] as Vector2).lerp(sh["to"], v)), 14.0, 0.3)
				atlas.draw_placed(self, "fx/bomb", atlas.standing("fx/bomb", bv, to - from))
			else:
				for q in 3:
					_ground_ring(sh["to"], float(sh["r"]) * clampf(0.2 + w * 1.05 - 0.16 * q, 0.0, 1.0), Color(1.0, 0.42 - 0.08 * q, 0.22, 1.0 - w), 5.0 - q)
				_puff(to, w, 9, 34.0)


const STRIKE_AT := [Vector2.ZERO, Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]


## Where the five blows of a strike fall: the rule's own spread (Defs.TOOLS), so the rings stand where it hits.
static func strike_places(tool: String, at: Vector2) -> Array:
	var sp: float = 0.0
	for t: Dictionary in Defs.TOOLS:
		if t["id"] == tool:
			sp = float(t["pattern"].get("spread", 0.0))
	return STRIKE_AT.map(func(o: Vector2) -> Vector2: return at + o * sp)


func _spin(sname: String, at: Vector2, ang: float) -> void:
	draw_set_transform(at, ang, Vector2.ONE)
	atlas.draw(self, sname, Vector2.ZERO)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Smoke: a few pale balls that open and thin out.
func _puff(at: Vector2, u: float, n: int, spread: float) -> void:
	for q in n:
		var a: float = float(q) * 2.4
		var p: Vector2 = at + Vector2(cos(a), sin(a) * 0.55) * spread * Anim.ease_out_cubic(u) * (0.55 + 0.15 * float(q % 4)) + Vector2(0.0, -10.0 * u)
		draw_circle(p, 3.0 + 4.0 * u, Color(0.95, 0.93, 0.90, 0.55 * (1.0 - u)))


## Eight white rays turning round the place a golden ear came out of, and four sparks that rise. No ring: rings belong to blows and gates.
func _draw_glint(at: Vector2, t: float) -> void:
	var a: float = Anim.envelope(t, 0.08, 0.55)
	var grow: float = Anim.ease_out_back(minf(t * 3.0, 1.0))
	for q in 8:
		var ang: float = float(q) / 8.0 * TAU + t * 1.2
		var d := Vector2.from_angle(ang)
		var n := Vector2(-d.y, d.x)
		var r1: float = (46.0 if q % 2 == 0 else 30.0) * grow
		draw_colored_polygon(PackedVector2Array([at + d * 9.0 + n * 3.2, at + d * r1, at + d * 9.0 - n * 3.2]), Color(1.0, 1.0, 0.92, 0.85 * a))
	for q in 4:
		var x: float = (float(q) - 1.5) * 13.0
		var p: Vector2 = at + Vector2(x, 10.0 - (34.0 + 9.0 * float(q % 2)) * Anim.ease_out_cubic(t))
		var z: float = 4.5 * (1.0 - t)
		if z > 0.4:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -z * 1.6), p + Vector2(z * 0.6, 0), p + Vector2(0, z * 1.6), p + Vector2(-z * 0.6, 0)]), Color(1.0, 0.97, 0.75, a))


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


var _mach_t: float = 0.0
var flip_of: Dictionary = {}       # robot id -> last facing (sprite mirrored = moving right; the pack art faces left), so a stopped robot keeps its facing


## What stands in the world and moves or changes: the machines with their two bins, the depot and the robots, read from the simulation.
## The view draws each at the depth of its feet (WorldView.set_actors), so corn and the farmer in front of a robot cover it.
func actors() -> Array:
	var out: Array = []
	_machine_actors(out)
	_depot_actors(out)
	_robot_actors(out)
	return out


func _put(out: Array, sname: String, at: Vector2, extra: Dictionary = {}, size: float = 1.0) -> void:
	var k: float = atlas.scale * size
	var an: Array = atlas.manifest["sprites"][sname]["anchor"]
	var xf := Transform2D(0.0, Vector2(k, k), 0.0, at - Vector2(float(an[0]), float(an[1])) * k)
	var a: Dictionary = {"sprite": sname, "at": at, "xf": xf}
	a.merge(extra, true)
	out.append(a)


func machine_on() -> bool:
	var sim = view.sim
	return sim.processor_active() and Defs.AREAS[sim.area].has("sell") and sim.area != "tutorial" and sim.area != "test_plot"


func popping(pr: Dictionary) -> bool:
	return int(pr["in"]) >= 1 and int(pr["pop"]) < int(Defs.PROCESSOR["cap_pop"])


## The machine shows whether it works (one picture for each, never one over the other); the bin on its west side how much corn waits,
## the bin on its east side what is ready.
func _machine_actors(out: Array) -> void:
	var sim = view.sim
	if not machine_on():
		if Defs.AREAS[sim.area].has("sell") and sim.area != "tutorial" and sim.area != "test_plot":
			_put(out, "machine/popcorn", view._to_view(Defs.processor_site(sim.area)), {"mod": Color(0.42, 0.44, 0.50)})      # not yet: a dark shape behind its padlock
		return
	var pr: Dictionary = sim.processor_of(sim.area)
	var site: Vector2 = Defs.processor_site(sim.area)
	var c: Vector2 = view._to_view(site)
	_put(out, "machine/popcorn_on" if popping(pr) else "machine/popcorn", c)
	var east: Vector2 = c + Vector2(88.0, 6.0)
	if sim.seasoning_on():
		_put(out, "machine/seasoner_on" if int(pr["t2"]) > 0 else "machine/seasoner", view._to_view(site + Vector2(1.9, 0.0)))
		east = c + Vector2(156.0, 34.0)
	_put(out, _crate(int(pr["in"]), int(Defs.PROCESSOR["cap_in"])), c + Vector2(-84.0, 4.0), {}, BIN)
	_put(out, "depot/crate_empty", east, {}, BIN)
	if int(pr["pop"]) > 0:
		_put(out, "item/popcorn", east + Vector2(-7.0, -15.0), {"y": east.y})
	if int(pr["sea"]) > 0:
		_put(out, "item/seasoned", east + Vector2(8.0, -15.0), {"y": east.y})


const BIN := 1.6                    # the machine's two bins are bigger than a crate at the depot


func _crate(n: int, full: int) -> String:
	return "depot/crate_empty" if n <= 0 else ("depot/crate_full" if n >= full else "depot/crate_part")


## The depot: loose ears in a pile that grows, and one crate for every crate that is packed, full or not as it is.
func _depot_actors(out: Array) -> void:
	var sim = view.sim
	var an: String = sim.area
	if not sim.robots.available(an):
		return
	var dp: Dictionary = sim.robots.depot_of(an)
	var crates: Array = dp["crates"]
	var loose: int = int(dp["loose"])
	if sim.robots.bots.is_empty() and loose == 0 and crates.is_empty():
		return
	var site: Vector2 = view._to_view(sim.robots.depot_site(an))
	_put(out, "depot/pallet", site + Vector2(-26.0, 6.0))
	_put(out, "depot/pallet", site + Vector2(26.0, 6.0))
	if loose > 0:
		_put(out, "corn/drop" if loose < 3 else ("corn/pile_small" if loose < 12 else "corn/pile_large"), site + Vector2(-26.0, -4.0), {"y": site.y + 6.0})
	for q in crates.size():
		# two rows of two on the pallet, then the next layer
		var col: int = q % 4
		var at: Vector2 = site + Vector2(26.0 + [0.0, -12.0, 12.0, 0.0][col], -13.0 + [0.0, 6.0, 6.0, 12.0][col] - 15.0 * float(q / 4))
		_put(out, _crate(int(crates[q]), Defs.CRATE_SIZE), at, {"y": site.y + 6.0})


func _robot_actors(out: Array) -> void:
	var sim = view.sim
	if not sim.robots.available(sim.area):
		return
	for b: Dictionary in sim.robots.bots:
		if b["area"] != sim.area:
			continue
		var p: Vector2 = _robot_at(b)
		var dxr: float = (b["pos"] as Vector2).x - (b["prev"] as Vector2).x
		var flip: bool = dxr > 0.0005 or (dxr >= -0.0005 and bool(flip_of.get(int(b["id"]), false)))
		flip_of[int(b["id"])] = flip
		var role: String = b["role"]
		var loaded: bool = (role == "collector" and int(b["inv"]) > 0) or (role == "hauler" and not (b["crates"] as Array).is_empty())
		var spr: String = "robot/%s%s" % [role, "_load" if loaded else ""]
		# at work: the harvester throws itself at the plant, the collector dips its hose, the hauler sinks under each crate; moving: a bob
		var ph: float = _mach_t * 14.0 + float(b["id"])
		var off := Vector2(0.0, 2.0 * sin(_mach_t * 9.0 + float(b["id"]))) if b["st"] in MOVING else Vector2.ZERO
		var lean: float = 0.0
		var ahead: float = 1.0 if flip else -1.0
		match String(b["st"]):
			"swing":
				off = Vector2(ahead * 5.0 * maxf(sin(ph), 0.0), 0.0)
				lean = ahead * 0.10 * sin(ph)
			"pick":
				lean = ahead * 0.08 * (0.5 + 0.5 * sin(ph))
			"load":
				off = Vector2(0.0, 1.5 * absf(sin(ph * 0.5)))
		var k: float = atlas.scale
		var an: Array = atlas.manifest["sprites"][spr]["anchor"]
		var xf := Transform2D(lean, Vector2(-k if flip else k, k), 0.0, p + off)
		xf.origin = p + off - xf.basis_xform(Vector2(float(an[0]), float(an[1])))
		out.append({"sprite": spr, "at": p, "xf": xf, "shadow": 17.0})


const MOVING := ["move", "to_depot", "to_machine", "to_sell", "seek"]


func _robot_at(b: Dictionary) -> Vector2:
	return view._to_view((b["prev"] as Vector2).lerp(b["pos"], view.robot_alpha))


## What must be read through the corn: the STATUS DOT over each robot (green = working, grey = idle because there is nothing to do,
## amber = waiting (loading / wallet), red = blocked (depot full)), the bits a harvester throws up, and the full depot's red mark. The
## reason is in the debug window; the colour is the only cue the player needs.
func _draw_automation() -> void:
	var sim = view.sim
	var an: String = sim.area
	if not sim.robots.available(an):
		return
	if (sim.robots.depot_of(an)["crates"] as Array).size() >= Defs.DEPOT_MAX_CRATES:
		draw_circle(view._to_view(sim.robots.depot_site(an)) + Vector2(26.0, -62.0), 6.0, Color(0.85, 0.15, 0.12))
	for b: Dictionary in sim.robots.bots:
		if b["area"] != an:
			continue
		var p: Vector2 = _robot_at(b)
		if b["st"] == "swing":
			var ahead: float = 1.0 if bool(flip_of.get(int(b["id"]), false)) else -1.0
			for q in 4:
				var ph: float = fposmod(_mach_t * 2.2 + float(q) * 0.25, 1.0)
				var bit: Vector2 = p + Vector2(ahead * (24.0 + 10.0 * ph + 3.0 * float(q % 2)), -8.0 - 26.0 * sin(ph * PI))
				draw_circle(bit, 2.0, Color(0.55, 0.75, 0.25, 1.0 - ph) if q % 2 == 0 else Color(1.0, 0.85, 0.3, 1.0 - ph))
		var dot: Color = Color(0.3, 0.9, 0.35)
		match String(b["st"]):
			"idle":
				dot = Color(0.85, 0.15, 0.12) if b["why"] in ["depot_full"] else (Color(0.95, 0.75, 0.2) if b["why"] in ["wallet_full", "ground_full"] else Color(0.6, 0.6, 0.62))
			"load":
				dot = Color(0.95, 0.75, 0.2)
		draw_circle(p + Vector2(0.0, -58.0), 4.2, Color(0.08, 0.08, 0.08, 0.8))
		draw_circle(p + Vector2(0.0, -58.0), 3.0, dot)

## A golden ear that lies on the ground stays findable behind the corn: a small white twinkle over it, from the moment it has landed until it
## is picked up. Never before the cut (#189): only ears that exist are read here.
func golden_marks() -> Array:
	return view.sim.golden_drops.filter(func(g: Dictionary) -> bool: return g["area"] == view.sim.area and not view.hidden_ears.has(int(g["id"])))


func _draw_golden_marks() -> void:
	for g: Dictionary in golden_marks():
		var p: Vector2 = view._to_view(g["pos"]) + Vector2(0.0, -34.0 + 2.5 * sin(_mach_t * 3.0 + float(g["id"])))
		var z: float = 6.5 + 1.8 * sin(_mach_t * 5.0 + float(g["id"]))
		for k in 2:
			var r: float = z + (2.5 if k == 0 else 0.0)
			var w: float = r * (0.42 if k == 0 else 0.28)
			var pts := PackedVector2Array()
			for q in 8:
				pts.append(p + Vector2.from_angle(float(q) / 8.0 * TAU) * (r if q % 2 == 0 else w))
			draw_colored_polygon(pts, Color(0.35, 0.22, 0.05, 0.75) if k == 0 else Color(1.0, 0.98, 0.80))


## The machine's live parts, read through whatever stands in front: three small fill gauges (corn waiting / popcorn / seasoned), steam and
## kernels popping out while it works, orange seasoning sparks, and a blinking red mark when its output is full (the machine is BLOCKED --
## collect to resume). The gauges turn red when full. No text.
func _draw_machine() -> void:
	if not machine_on():
		return
	var sim = view.sim
	var P: Dictionary = Defs.PROCESSOR
	var pr: Dictionary = sim.processor_of(sim.area)
	var c: Vector2 = view._to_view(Defs.processor_site(sim.area))
	var gx: float = c.x - 30.0
	var gy: float = c.y - 138.0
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
	if popping(pr):
		var vent: Vector2 = c + Vector2(0.0, -76.0)
		for q in 4:
			var ps: float = fposmod(_mach_t * 0.8 + float(q) * 0.25, 1.0)
			draw_circle(vent + Vector2(8.0 * ps + 3.0 * sin(float(q) * 2.0 + ps * 5.0), -24.0 * ps), 4.0 + 6.0 * ps, Color(0.96, 0.95, 0.94, 0.55 * (1.0 - ps)))
		for q in 5:
			var ph: float = fposmod(_mach_t * 1.6 + float(q) * 0.2, 1.0)
			var kn: Vector2 = vent + Vector2((float(q) - 2.0) * 11.0 * ph, 4.0 - 30.0 * sin(ph * PI))
			draw_circle(kn, 3.2, Color(1.0, 0.98, 0.88, 1.0 - ph * 0.6))
	if sim.seasoning_on() and int(pr["t2"]) > 0:
		var sm: Vector2 = view._to_view(Defs.processor_site(sim.area) + Vector2(1.9, 0.0))
		for q in 4:
			var ph2: float = fposmod(_mach_t * 2.0 + float(q) * 0.25, 1.0)
			draw_circle(sm + Vector2(-14.0 + sin(float(q) * 2.0) * 9.0, -46.0 - 30.0 * ph2), 3.0, Color(1.0, 0.55, 0.12, 1.0 - ph2))
	if blocked and int(_mach_t * 2.5) % 2 == 0:
		var m: Vector2 = Vector2(c.x + 10.0, c.y - 150.0)
		draw_circle(m, 9.0, Color(0.85, 0.15, 0.12))
		draw_rect(Rect2(m.x - 1.5, m.y - 5.0, 3.0, 6.0), Color.WHITE)
		draw_rect(Rect2(m.x - 1.5, m.y + 2.5, 3.0, 2.5), Color.WHITE)


## The key, or a tool that was given: pop -> hover -> absorb: rises from the feet with a back-ease, bobs over the head, then shrinks into the basket.
func _draw_key(t: float, basket: Vector2, sprite: String) -> void:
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
	_sprite_scaled(sprite, at, sc * 1.5, Color.WHITE)
