extends RefCounted
## Adapter for the GAMO Studio reference slice (ADAPTER_CONTRACT §2). It lives outside the game's
## res:// and is loaded by the SDK runner by absolute path. It reads the game through the seam
## symbols declared in studio.json (`seams`) and never calls anything else of the game (T-ADP-SYMBOLS).
## The reference uses engine physics, so time is advanced by the runner in engine-fixed-step mode
## (CLOCK_CONTRACT §6); `step` is not offered (Godot has no script-level physics step).

var game: Node = null
var bypass := {}            # seeded-bypass controls for T-LOOP-EQUIV v2 (tests only)

func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "exact_step": false, "hold_reasons": ["focus", "banner"], "projection": true, "events": true}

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

func project(select: String) -> Dictionary:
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
		var coin_rot := 0.0
		for c in game.get_children():
			if String(c.name).begins_with("Coin"):
				coin_rot = snappedf(float(c.rotation), 0.000001)
				break
		var gt: Variant = (game.pulse.material as ShaderMaterial).get_shader_parameter("game_time")
		var pres := {"coin_rotation": coin_rot, "notice_visible": game.notice.visible, "notice_left": game.notice_left,
			"notice_alpha": snappedf(float(game.notice.modulate.a), 0.000001), "pulse_rotation": snappedf(float(game.pulse.rotation), 0.000001),
			"pulse_game_time": snappedf(float(gt) if gt != null else 0.0, 0.000001),
			"sparks_emitting": game.sparks.emitting, "sfx_played": game.sfx_played, "free_glow_visible": game.free_glow.visible}
		if select == "presentation":
			return {"value": pres}
		var pk := select.substr(13)
		return {"value": pres[pk]} if pres.has(pk) else {"error": "no field %s" % select}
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
			"banner_holding": b.holding, "banner_shown_tick": b.shown_tick, "banner_hidden_tick": b.hidden_tick, "banner_shown_ms": b.shown_ms, "banner_hidden_ms": b.hidden_ms,
			"music_position": snappedf(game.music.get_playback_position(), 0.001), "music_playing": game.music.playing, "music_stream_paused": game.music.stream_paused,
			"loader_polls": game.loader.polls, "loader_pending": game.loader.pending(), "last_load_polls": game.last_load_polls}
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
	return JSON.stringify(project("all"), "", true).sha256_text()

## The game's event ring (256 most recent): the oldest seq still held and the last seq (Step 11).
func event_window() -> Dictionary:
	return {"oldest": int(game.event_count) - game.events.size() + 1, "last": int(game.event_count)}

## Stable entity ids (Step 11): player, exit, target, coin:<node name>, bullet:<node name>. A page is
## built from the requested kind only; nothing walks every entity of the game to answer one page.
const ENTITY_KINDS := ["player", "exit", "target", "coin", "bullet"]

func entities(kind: String, offset: int, limit: int) -> Dictionary:
	var kinds: Array = ENTITY_KINDS if kind == "" else [kind]
	var ids: Array = []
	for k in kinds:
		if k == "player" or k == "exit" or k == "target":
			ids.append(k)
		elif k == "coin" or k == "bullet":
			var prefix := "Coin" if k == "coin" else "Bullet"
			var names: Array = []
			for c in game.get_children():
				if String(c.name).begins_with(prefix) and not c.is_queued_for_deletion():
					names.append(String(c.name))
			names.sort()
			for n in names:
				ids.append("%s:%s" % [k, n])
	if bypass.get("entity_overflow", false):
		limit = ids.size()               # test control: an adapter that answers more than a page (the runner must cut it)
	var items: Array = []
	for i in range(offset, mini(ids.size(), offset + limit)):
		var e: Dictionary = entity(ids[i])
		items.append({"id": ids[i], "kind": e.get("kind", ""), "summary": {"x": e.get("x"), "y": e.get("y")}})
	return {"items": items, "total": ids.size()}

## One entity's state, or {} when no such entity exists (a collected coin, a bullet gone).
func entity(id: String) -> Dictionary:
	var kind := id.get_slice(":", 0)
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
	var out: Array = []
	var first: int = int(game.event_count) - game.events.size()
	for i in game.events.size():
		if first + i + 1 > seq:
			var e: Dictionary = game.events[i].duplicate()
			e["seq"] = first + i + 1
			out.append(e)
	return out

## Seeded bypass of the coin dispatch: disconnect the coins' signal (test control only).
func seed_bypass(rule: String, on: bool) -> void:
	bypass[rule] = on
	if rule == "free_glow":
		game.free_glow.visible = on          # the presentation-free control (shader TIME)
		return
	if rule == "hidden_tick" and on:
		game.tick += 1                   # test control: game time that no scheduled tick ran (must be counted: review M-3)
		return
	if rule == "dispatch" and on:
		for c in game.get_children():
			if c is Area2D and String(c.name).begins_with("Coin"):
				for conn in c.body_entered.get_connections():
					c.body_entered.disconnect(conn["callable"])
