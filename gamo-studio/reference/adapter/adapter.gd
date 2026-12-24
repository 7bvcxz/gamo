extends RefCounted
## Adapter for the GAMO Studio reference slice (ADAPTER_CONTRACT §2). It lives outside the game's
## res:// and is loaded by the SDK runner by absolute path. It reads the game through the seam
## symbols declared in studio.json (`seams`) and never calls anything else of the game (T-ADP-SYMBOLS).
## The reference uses engine physics, so time is advanced by the runner in engine-fixed-step mode
## (CLOCK_CONTRACT §6); `step` is not offered (Godot has no script-level physics step).

var game: Node = null
var bypass := {}            # seeded-bypass controls for T-LOOP-EQUIV v2 (tests only)
# the Step 19 faults: a timer and an RNG tied to wall time, which the time-equivalence matrix must catch
var wall_cd_until := 0       # usec: when a wall-timed cooldown ends
var wall_cd_dashes := -1     # the dash count the wall-timed cooldown was started for
var wall_rng_last := 0       # usec: the previous tick's wall time
## How often each read function ran (Step 11 review H-2): with nothing observing, a tick must cost none of
## them — a counter in the adapter sees every caller, an always-on hash in the runner included.
var read_calls := {"project": 0, "state_hash": 0, "entities": 0, "entity": 0, "events_since": 0, "snapshot": 0}

func read_counts() -> Dictionary:
	return read_calls.duplicate()

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "hold_reasons": ["focus", "banner"], "projection": true, "events": true}

## Which gestures end a hold (Step 13 delta N1): a press on the level banner ends the banner hold (tap to continue).
## Every other gesture waits through the hold, as an action does. Coordinates are the game's canvas pixels.
func gesture_ends_hold(g: Dictionary) -> bool:
	if game == null or not game.banner.holding or not bool(g.get("pressed", true)):
		return false
	if not String(g.get("kind", "")) in ["mouse", "touch"]:
		return false
	return (game.banner as Control).get_global_rect().has_point(Vector2(float(g.get("x", -1)), float(g.get("y", -1))))

## The test controls in force (control.seed): a recording is refused over them (Step 13 delta R2).
func active_controls() -> Array:
	var out: Array = []
	for k in bypass.keys():
		if String(k) != "jumped" and bool(bypass[k]):
			out.append(String(k))
	out.sort()
	return out

func attach(scene: Node, _ctx: Dictionary) -> void:
	game = scene
	if bypass.get("reload_jump", false) and int(game.level) > 1 and not bypass.get("jumped", false):
		bypass["jumped"] = true
		game.tick += 3                   # test control: a game whose clock jumps across a reload (must be counted: Step 08 review H-2)

func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()

## The game's own clock: one per physics tick it ran, never while held.
func clock() -> int:
	return int(game.tick)

func hold() -> Array:
	if bypass.get("hold", false):
		return []
	var out := []
	if game.focus_held:
		out.append("focus")
	if game.banner.holding:
		out.append("banner")
	return out

## A rule effect the scheduler must let the engine resolve before the next tick (CLOCK_CONTRACT §5).
func barrier() -> String:
	if game.changing and game.loader.pending():
		return "deferred_rule_effect"        # the next level is still loading on a worker thread (a background job)
	return "scene_change_pending" if game.changing else ""

## Seeded bypass controls: each makes Studio skip exactly one rule (they must make T-LOOP-EQUIV fail).
func before_tick() -> void:
	if bypass.get("modal", false):
		game.menu_open = false
	if bypass.get("cooldown", false):
		game.player.cooldown = 0
	if bypass.get("wall_timer", false):
		# a faulty timer (Step 19): the dash cooldown runs on elapsed wall time (a 60 Hz frame is 16,667 us),
		# not on game ticks — a game that measures its cooldown with the real clock
		var now := Time.get_ticks_usec()
		var p: CharacterBody2D = game.player
		if p.dashes != wall_cd_dashes:
			wall_cd_dashes = p.dashes
			if p.cooldown > 0:
				wall_cd_until = now + p.cooldown * 16667
		var left := wall_cd_until - now
		p.cooldown = 0 if left <= 0 else int(ceil(float(left) / 16667.0)) + 1   # the player takes one off this tick
	if bypass.get("wall_rng", false):
		# a faulty RNG (Step 19): numbers drawn per slice of wall time (one per 200 us since the previous tick),
		# as a game that draws in a per-frame callback at a variable frame rate
		var t := Time.get_ticks_usec()
		if wall_rng_last > 0:
			for _i in int((t - wall_rng_last) / 200):
				game.rng.randi()
		wall_rng_last = t

func project(select: String) -> Dictionary:
	read_calls["project"] += 1
	var p: CharacterBody2D = game.player
	var all := {
		"level": game.level, "tick": game.tick, "coins": game.coins, "coins_total": game.coins_total,
		"menu_open": game.menu_open, "focus_held": game.focus_held, "changing": game.changing,
		"player": {"x": snappedf(p.position.x, 0.0001), "y": snappedf(p.position.y, 0.0001), "vx": snappedf(p.velocity.x, 0.0001), "vy": snappedf(p.velocity.y, 0.0001),
			"dash_left": p.dash_left, "cooldown": p.cooldown, "dashes": p.dashes},
		"event_count": game.event_count, "hud_refreshes": game.hud_refreshes, "saves": game.saves,
		"sparkles": game.sparkles, "autosaves": game.autosaves, "focus_events": game.focus_events,
		"hits": game.hits, "shots": game.shots, "marks": game.marks, "bullets": game.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Bullet") and not n.is_queued_for_deletion()).size(),
	}
	if select == "" or select == "all":
		return all
	if select == "presentation" or select.begins_with("presentation."):
		# presentation at the current tick (Step 10): readable, never part of the state hash
		var gt: Variant = (game.pulse.material as ShaderMaterial).get_shader_parameter("game_time")
		var pres := {"notice_visible": game.notice.visible, "notice_left": game.notice_left,
			"notice_alpha": snappedf(float(game.notice.modulate.a), 0.000001), "pulse_rotation": snappedf(float(game.pulse.rotation), 0.000001),
			"sparks_emitting": game.sparks.emitting, "sfx_played": game.sfx_played, "free_glow_visible": game.free_glow.visible}
		if game.beacon != null:
			pres["beacon"] = {"x": game.beacon.position.x, "y": game.beacon.position.y, "frame": game.beacon.frame}
		# absent is not zero (Step 11 review L-1): no coin left means no coin_rotation, an unset uniform no pulse_game_time
		for c in game.get_children():
			if String(c.name).begins_with("Coin") and not c.is_queued_for_deletion():
				pres["coin_rotation"] = snappedf(float(c.rotation), 0.000001)
				break
		if gt != null:
			pres["pulse_game_time"] = snappedf(float(gt), 0.000001)
		if select == "presentation":
			return {"value": pres}
		var pk := select.substr(13)
		return {"value": pres[pk]} if pres.has(pk) else {"error": "no field %s" % select}
	if select == "diagnostic.float_fingerprint":
		# the bit pattern of every position and velocity (the checkpoint's fingerprint), readable every tick: the
		# projection snaps positions to 1e-4, so a time-equivalence matrix compares this to see one ulp (Step 19 review M-3)
		return {"value": float_fingerprint()}
	if select == "diagnostic" or select.begins_with("diagnostic."):
		# where the game keeps its files on this machine: private (the manifest marks it redacted), never hashed
		var diag := {"save_file": ProjectSettings.globalize_path(game.SAVE_PATH), "user_dir": OS.get_user_data_dir(), "save_exists": FileAccess.file_exists(game.SAVE_PATH)}
		if select == "diagnostic":
			return {"value": diag}
		var dk := select.substr(11)
		return {"value": diag[dk]} if diag.has(dk) else {"error": "no field %s" % select}
	if select == "wall" or select.begins_with("wall."):
		# wall-domain presentation (TIME_DOMAINS.md): readable, never part of the state hash
		var t: Label = game.toast
		var b: Label = game.banner
		var wall := {"toast_visible": t.visible, "toasts_shown": t.shown, "last_shown_ms": t.last_shown_ms, "last_hidden_ms": t.last_hidden_ms,
			"last_shown_tick": t.last_shown_tick, "last_hidden_tick": t.last_hidden_tick,
			"banner_holding": b.holding, "banner_ended_by": b.ended_by, "banner_shown_tick": b.shown_tick, "banner_hidden_tick": b.hidden_tick, "banner_shown_ms": b.shown_ms, "banner_hidden_ms": b.hidden_ms,
			"music_position": snappedf(game.music.get_playback_position(), 0.001), "music_playing": game.music.playing, "music_stream_paused": game.music.stream_paused,
			"loader_polls": game.loader.polls, "loader_pending": game.loader.pending(), "last_load_polls": game.last_load_polls,
			"unhandled_pointer_presses": game.unhandled_pointer_presses}
		if select == "wall":
			return {"value": wall}
		var k := select.substr(5)
		return {"value": wall[k]} if wall.has(k) else {"error": "no field %s" % select}
	var cur: Variant = all
	for part in select.split("."):
		if cur is Dictionary and (cur as Dictionary).has(part):
			cur = cur[part]
		else:
			return {"error": "no field %s" % select}
	return {"value": cur}

## Canonical state hash: the projection as JSON with sorted keys (floats snapped to 1e-4).
func state_hash() -> String:
	read_calls["state_hash"] += 1
	return JSON.stringify(project("all"), "", true).sha256_text()

## The game's event ring (256 most recent): the oldest seq still held and the last seq (Step 11).
func event_window() -> Dictionary:
	return {"oldest": int(game.event_count) - game.events.size() + 1, "last": int(game.event_count)}

## Stable entity ids (Step 11): player, exit, target, coin:<node name>, bullet:<node name>. A page is
## built from the requested kind only; nothing walks every entity of the game to answer one page.
const ENTITY_KINDS := ["player", "exit", "target", "coin", "bullet", "ui", "beacon"]

func entities(kind: String, offset: int, limit: int) -> Dictionary:
	read_calls["entities"] += 1
	var kinds: Array = ENTITY_KINDS if kind == "" else [kind]
	var ids: Array = []
	for k in kinds:
		if k == "player" or k == "exit" or k == "target":
			ids.append(k)
		elif k == "ui":
			ids.append("ui:dash")
		elif k == "beacon" and game.beacon != null:
			ids.append("beacon")
		elif k == "coin" or k == "bullet":
			var prefix := "Coin" if k == "coin" else "Bullet"
			var names: Array = []
			for c in game.get_children():
				if String(c.name).begins_with(prefix) and not c.is_queued_for_deletion():
					names.append(String(c.name))
			names.sort_custom(func(a: String, b: String) -> bool: return _id_key("%s:%s" % [k, a]) < _id_key("%s:%s" % [k, b]))
			for n in names:
				ids.append("%s:%s" % [k, n])
	if bypass.get("entity_overflow", false):
		limit = ids.size()               # test control: an adapter that answers more than a page (the runner must cut it)
	var items: Array = []
	for i in range(offset, mini(ids.size(), offset + limit)):
		var e: Dictionary = entity(ids[i])
		items.append({"id": ids[i], "kind": e.get("kind", ""), "summary": {"x": e.get("x"), "y": e.get("y")}})
	return {"items": items, "total": ids.size()}

## A page after an id in id order (a cursor over a live set: an entity that left does not shift the next page).
func entities_after(kind: String, after: String, limit: int) -> Dictionary:
	var all := entities(kind, 0, 1000000)
	var items: Array = all["items"]
	var start := 0
	while start < items.size() and _id_key(String(items[start]["id"])) <= _id_key(after):
		start += 1
	return {"items": items.slice(start, start + limit), "total": all["total"], "offset": start}

## Ids in list order: kinds in ENTITY_KINDS order, then names (Coin2 < Coin10 by number).
func _id_key(id: String) -> String:
	var kind := id.get_slice(":", 0)
	var name := id.get_slice(":", 1) if id.contains(":") else ""
	var num := name.trim_prefix("Coin").trim_prefix("Bullet")
	return "%02d|%s" % [ENTITY_KINDS.find(kind), num.lpad(12, "0") if num.is_valid_int() else name]

## One entity's state, or {} when no such entity exists (a collected coin, a bullet gone).
func entity(id: String) -> Dictionary:
	read_calls["entity"] += 1
	var kind := id.get_slice(":", 0)
	if id == "beacon" and game.beacon != null:
		# a presentation entity (Step 14): its place and frame follow the tick; the texture names its source
		return {"kind": "beacon", "x": game.beacon.position.x, "y": game.beacon.position.y, "frame": game.beacon.frame, "texture": String(game.content.get("landmark", {}).get("asset", "")), "size": 12}
	if id == "ui:dash" and game.dash_button != null:
		# where a mouse click or a touch presses it (its rectangle in the viewport)
		var r: Rect2 = game.dash_button.get_global_rect()
		return {"kind": "ui", "x": r.get_center().x, "y": r.get_center().y, "w": r.size.x, "h": r.size.y, "pressed": game.dash_button.button_pressed, "text": game.dash_button.text}
	var node: Node2D = null
	match kind:
		"player":
			node = game.player
		"exit":
			node = game.get_node_or_null("Exit")
		"target":
			node = game.get_node_or_null("Target")
		"coin", "bullet":
			if id.get_slice_count(":") != 2:
				return {}
			var n := id.get_slice(":", 1)
			if not n.begins_with("Coin" if kind == "coin" else "Bullet"):
				return {}
			node = game.get_node_or_null(n)
		_:
			return {}
	if node == null or node.is_queued_for_deletion():
		return {}
	var out := {"kind": kind, "x": snappedf(node.position.x, 0.0001), "y": snappedf(node.position.y, 0.0001)}
	match kind:
		"player":
			var p: CharacterBody2D = game.player
			out.merge({"vx": snappedf(p.velocity.x, 0.0001), "vy": snappedf(p.velocity.y, 0.0001), "dash_left": p.dash_left, "cooldown": p.cooldown, "dashes": p.dashes})
		"exit":
			out["open"] = int(game.coins) >= int(game._coins_needed())
		"target":
			out["hits"] = int(game.hits)
		"bullet":
			out["vx"] = float(node.get_script().get_script_constant_map().get("SPEED", 0.0))
	return out

func events_since(seq: int) -> Array:
	read_calls["events_since"] += 1
	var out: Array = []
	var first: int = int(game.event_count) - game.events.size()
	for i in game.events.size():
		if first + i + 1 > seq:
			var e: Dictionary = game.events[i].duplicate()
			e["seq"] = first + i + 1
			out.append(e)
	return out

## ---- Checkpoints (Step 12, SNAPSHOTS.md) ----------------------------------------------------------
## A QA checkpoint is everything the game needs to continue exactly from this tick: its rules' state, the
## RNG, entities in flight, the event ring. Not in it: wall UI (toasts), sound playback, the game's files
## (saves and preferences belong to the player and are never written by a restore).

## States a checkpoint cannot represent exactly, said instead of captured (an empty string: none).
## `for_rollback`: the capture an in-place load takes to roll back to; no physics step runs between the
## apply and that rollback, so pending area contacts cannot fire twice and are not refused (review L-5).
func unsupported_snapshot_state(_for_rollback := false) -> String:
	if game.changing:
		return "a scene change is pending (the next level is loading)"
	if game.banner.holding:
		return "held: banner"
	if game.focus_held:
		return "held: focus"
	var pl: CharacterBody2D = game.player
	if pl.motion_mode == CharacterBody2D.MOTION_MODE_GROUNDED and (pl.is_on_floor() or pl.is_on_wall() or pl.is_on_ceiling()):
		# a grounded body's floor and wall contact is engine state no setter puts back (review B-1)
		return "the player is a grounded body touching a floor, wall or ceiling (its contact state cannot be checkpointed)"
	# (Step 12 review L-5 let a rollback capture skip the area refusals; the delta found that the rollback apply
	# rebuilds the scene too, so a pending contact is lost there as well (NEW-2): areas are refused for every capture)
	# by geometry, not by the areas' own lists: a contact made in the tick just run is delivered at the start of the
	# next physics step, and a restore cannot carry a pending signal (it would arrive a tick late or twice)
	for n: String in game.overlapping_now(game.player):
		if n.begins_with("Coin") or n == "Exit":
			return "the player touches %s (its enter signal is pending or would fire again after a restore)" % n
	var target: Area2D = game.get_node_or_null("Target")
	if target != null:
		for n: String in game.overlapping_now(target, 2):
			if n.begins_with("Bullet"):
				return "%s touches the target (its hit is pending or would count again after a restore)" % n
	return ""

## The raw bits of every float a checkpoint carries (positions, velocities, directions): a restore that
## did not receive them exactly (a lossy number format on the way) is refused, not continued approximately.
func float_fingerprint() -> String:
	var p: CharacterBody2D = game.player
	var vals: Array = [p.position, p.velocity, p.dash_dir]
	var names: Array = []
	for c in game.get_children():
		if not c.is_queued_for_deletion() and (String(c.name).begins_with("Bullet") or String(c.name).begins_with("Coin")):
			names.append(String(c.name))
	names.sort()
	for n in names:
		vals.append(game.get_node(NodePath(n)).position)
	return var_to_bytes(vals).hex_encode().sha256_text()

func snapshot(opts: Dictionary = {}) -> Dictionary:
	read_calls["snapshot"] += 1
	var why := unsupported_snapshot_state(bool(opts.get("for_rollback", false)))
	if why != "":
		return {"error": why}
	var p: CharacterBody2D = game.player
	var coins_left: Array = []
	var bullets: Array = []
	for c in game.get_children():
		if c.is_queued_for_deletion():
			continue
		var n := String(c.name)
		if n.begins_with("Coin"):
			coins_left.append({"name": n, "x": c.position.x, "y": c.position.y})
		elif n.begins_with("Bullet"):
			bullets.append({"name": n, "x": c.position.x, "y": c.position.y})
	coins_left.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["name"]) < String(b["name"]))
	var out := {"float_fingerprint": float_fingerprint(), "level": int(game.level), "tick": int(game.tick), "built_at_tick": int(game.built_at_tick), "menu_open": game.menu_open,
		"rng_seed": str(game.rng.seed), "rng_state": str(game.rng.state), "events": game.events.duplicate(true), "coins_left": coins_left, "bullets": bullets,
		"hud_text": game.hud.text,
		# wall-time playback (TIME_DOMAINS §4): put back best-effort, never compared as state
		"wall": {"music_playing": game.music.playing},
		"player": {"x": p.position.x, "y": p.position.y, "vx": p.velocity.x, "vy": p.velocity.y, "dash_left": p.dash_left, "cooldown": p.cooldown,
			"dashes": p.dashes, "dash_dir_x": p.dash_dir.x, "dash_dir_y": p.dash_dir.y}}
	out.merge({"coins": int(game.coins), "coins_total": int(game.coins_total), "event_count": int(game.event_count), "hud_refreshes": int(game.hud_refreshes),
		"saves": int(game.saves), "dashes_before": int(game.dashes_before), "sparkles": int(game.sparkles), "autosaves": int(game.autosaves),
		"focus_events": int(game.focus_events), "hits": int(game.hits), "shots": int(game.shots), "marks": int(game.marks), "notice_left": int(game.notice_left),
		"sfx_played": int(game.sfx_played)})
	return out

## Apply a checkpoint. Another level is a scene: it is built through the game's own hand-off first
## ({"reload": path}); the runner applies the checkpoint again once that scene is attached.
func restore(data: Dictionary, opts: Dictionary = {}) -> Dictionary:
	if not int(data.get("level", 0)) in [1, 2]:
		return {"error": "the checkpoint names level %s; this build has levels 1 and 2" % str(data.get("level"))}
	if bypass.get("restore_fail", false):
		bypass.erase("restore_fail")     # test control, once: a restore that fails halfway (the gateway must roll back)
		game.tick = int(data["tick"])
		game.coins = 99
		return {"error": "test control: the restore failed halfway"}
	# every apply rebuilds the level through the game's own hand-off first (review B-2): the scene that ran on
	# keeps physics-server state no setter rewinds; the runner applies the checkpoint again once rebuilt
	if not bool(opts.get("rebuilt", false)) or int(data.get("level", 0)) != int(game.level):
		Engine.set_meta("studio_ref_handoff", {"tick": int(data["tick"]), "coins": int(data["coins"]), "dashes": int(data["dashes_before"]), "saves": int(data["saves"]),
			"event_count": int(data["event_count"]), "sparkles": int(data["sparkles"]), "autosaves": int(data["autosaves"]), "rng_seed": int(String(data["rng_seed"])),
			"rng_state": int(String(data["rng_state"])), "hits": int(data["hits"]), "shots": int(data["shots"]), "marks": int(data["marks"]), "events": data["events"]})
		return {"reload": "res://level2.tscn" if int(data["level"]) == 2 else "res://main.tscn"}
	game.end_banner_now()
	var p: CharacterBody2D = game.player
	var keep: Dictionary = {}
	for cd: Dictionary in data.get("coins_left", []):
		keep[String(cd["name"])] = cd
	for c in game.get_children():
		var n := String(c.name)
		if (n.begins_with("Coin") and not keep.has(n)) or n.begins_with("Bullet"):
			c.free()                     # now, not queued: a restored bullet takes the same name
	for n: String in keep:
		if game.get_node_or_null(NodePath(n)) == null:   # collected in the run being rewound: the checkpoint has it again
			game.spawn_coin(n, Vector2(float(keep[n]["x"]), float(keep[n]["y"])))
	for b: Dictionary in data.get("bullets", []):
		game.spawn_bullet(String(b["name"]), Vector2(float(b["x"]), float(b["y"])))
	var pd: Dictionary = data["player"]
	p.position = Vector2(float(pd["x"]), float(pd["y"]))
	p.velocity = Vector2(float(pd["vx"]), float(pd["vy"]))
	p.dash_left = int(pd["dash_left"])
	p.cooldown = int(pd["cooldown"])
	p.dashes = int(pd["dashes"])
	p.dash_dir = Vector2(float(pd["dash_dir_x"]), float(pd["dash_dir_y"]))
	game.tick = int(data["tick"])
	game.built_at_tick = int(data["built_at_tick"])
	game.menu_open = bool(data["menu_open"])
	game.rng.seed = int(String(data["rng_seed"]))
	game.rng.state = int(String(data["rng_state"]))
	game.events.clear()
	for e: Dictionary in data["events"]:
		game.events.append(e)
	game.coins = int(data["coins"])
	game.hud.text = String(data.get("hud_text", game.hud.text))   # the HUD as it was drawn at the checkpoint (review M-1), not refreshed now
	game.coins_total = int(data["coins_total"])
	game.event_count = int(data["event_count"])
	game.hud_refreshes = int(data["hud_refreshes"])
	game.saves = int(data["saves"])
	game.dashes_before = int(data["dashes_before"])
	game.sparkles = int(data["sparkles"])
	game.autosaves = int(data["autosaves"])
	game.focus_events = int(data["focus_events"])
	game.hits = int(data["hits"])
	game.shots = int(data["shots"])
	game.marks = int(data["marks"])
	game.notice_left = int(data["notice_left"])
	game.sfx_played = int(data["sfx_played"])
	game.restore_presentation()
	if data.has("float_fingerprint") and float_fingerprint() != String(data["float_fingerprint"]):
		return {"error": "the checkpoint's floats did not arrive exactly (bit fingerprint mismatch): a lossy number format on the way"}
	if bool((data.get("wall", {}) as Dictionary).get("music_playing", data.get("music_playing", false))) and not game.music.playing:
		game.music.play()
	if bypass.get("restore_rng", false):
		bypass.erase("restore_rng")      # test control, once: a restore that leaves the RNG state behind (not in the state hash: review M-2)
		game.rng.state = game.rng.state + 1
	if bypass.get("restore_broken", false):
		return {"error": "broken on purpose"}      # test control, for good: neither a checkpoint nor the state before it can be applied (Step 30 review C1)
	if bypass.get("restore_corrupt", false):
		bypass.erase("restore_corrupt")  # test control, once: a restore that reaches another state than the checkpoint's
		game.coins += 1
	return {"ok": true, "picture": not bypass.get("restore_bare", false)}   # restore_presentation put back what is drawn (T-SNAP-PICTURE); restore_bare: a test control, an adapter that does not

## Seeded bypass of the coin dispatch: disconnect the coins' signal (test control only).
func seed_bypass(rule: String, on: bool, args := {}) -> void:
	bypass[rule] = on
	if rule == "free_glow":
		game.free_glow.visible = on          # the presentation-free control (shader TIME)
		return
	if rule == "unload" and on:
		# test control (Step 11 delta NEW-1): the game frees its scene and adds none
		game.get_tree().current_scene.queue_free()
		return
	if rule == "big_events" and on:
		# test control (Step 11 delta NEW-2): Korean event data — 150 events of 6,000 characters (18 KB each)
		# and one of 120,000 characters (360 KB, larger than a page allows for one event)
		for i in 150:
			game.event("note", {"i": i, "text": "가".repeat(6000)})
		game.event("note", {"i": 150, "text": "나".repeat(120000)})
		return
	if rule in ["beacon_mirror", "beacon_mirror_cell", "beacon_mirror_scale", "beacon_region"]:
		# test controls (Step 16 delta N1, delta-2 L1/L2): the landmark drawn facing the other way, mirrored about its
		# anchor (beacon_mirror), flipped inside its cell (beacon_mirror_cell, the H-001 symptom), mirrored by a negative
		# x scale (beacon_mirror_scale); or drawn as a Sprite2D animated by its region (beacon_region)
		var mode := {"beacon_mirror": "anchor", "beacon_mirror_cell": "cell", "beacon_mirror_scale": "scale", "beacon_region": "region"}
		game.beacon_mirror = String(mode[rule]) if on else ""
		game._place_beacon()
		return
	if rule == "rng_seed" and on:
		# test control (Step 18): reseed the game's RNG — a "rare" draw forced, never earned play
		game.rng.seed = int(args.get("value", game.rng.seed))
		return
	if rule == "coins" and on:
		# test control (Step 18): the player carries this many coins — a fixture, never earned play
		game.coins = int(args.get("value", game.coins))
		game._refresh_hud()
		return
	if rule == "dash_button_disabled":
		# test control (Step 13 review L9): a disabled on-screen button takes no click or touch
		game.dash_button.disabled = on
		return
	if rule == "grounded":
		# test control (Step 12 review B-1): a grounded body, whose floor and wall contact cannot be checkpointed
		game.player.motion_mode = CharacterBody2D.MOTION_MODE_GROUNDED if on else CharacterBody2D.MOTION_MODE_FLOATING
		return
	if rule == "hidden_tick" and on:
		game.tick += 1                   # test control: game time that no scheduled tick ran (must be counted: review M-3)
		return
	if rule == "dispatch" and on:
		for c in game.get_children():
			if c is Area2D and String(c.name).begins_with("Coin"):
				for conn in c.body_entered.get_connections():
					c.body_entered.disconnect(conn["callable"])
