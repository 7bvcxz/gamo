extends RefCounted
## Adapter of the idle fixture (Step 29): tick_phase "idle", the canvas gate, the entropy pin. IDLE_FIXTURE_PHASE=physics is the
## control: the same game with its tick said to end where the physics step ends, which it does not.
var game: Node = null
var open := true
func capabilities() -> Dictionary:
	var phase := OS.get_environment("IDLE_FIXTURE_PHASE")
	return {"modes": ["realtime", "engine-fixed-step", "step"], "tick_phase": phase if phase != "" else "idle", "snapshot": true}
func attach(scene: Node, _ctx: Dictionary) -> void: game = scene
func attached() -> bool: return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()
func clock() -> int: return roundi(game.given * 60.0)
func hold() -> Array: return []
func barrier() -> String: return ""
func before_inputs(tick: int) -> void: seed(hash([29, tick]))
func draw_gate(o: bool) -> void:
	open = o
	game.visible = o
func project(select: String) -> Dictionary:
	if select.begins_with("game"):
		return {"value": {"painted": game.painted, "open": open} if select == "game" else game.painted}
	var all := {"tick": clock(), "x": game.x, "score": game.score, "held_from": game.held_from, "luck": game.luck.duplicate()}
	return all if select in ["", "all"] else ({"value": all[select]} if all.has(select) else {"error": "no field %s" % select})
func state_hash() -> String: return JSON.stringify(project("all"), "", true, true).sha256_text()
func snapshot(_o := {}) -> Dictionary:
	return {"tick": clock(), "v": Marshalls.raw_to_base64(var_to_bytes([game.given, game.frames, game.x, game.held, game.held_from, game.score, game.luck]))}
func restore(data: Dictionary, _o := {}) -> Dictionary:
	var v: Array = bytes_to_var(Marshalls.base64_to_raw(String(data["v"])))
	game.given = v[0]; game.frames = v[1]; game.x = v[2]; game.held = v[3]; game.held_from = v[4]; game.score = v[5]; game.luck = v[6]
	return {"ok": true}
