extends RefCounted
## The adapter of tests/fixtures/touch: what the game was told of its device, and every pointer event it got.
var game: Node = null
var _reload := false
func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "tick_phase": "idle", "snapshot": true}
func attach(scene: Node, _ctx: Dictionary) -> void:
	game = scene
	_reload = false
func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()
func clock() -> int:
	return roundi(game.given * 60.0)
func hold() -> Array:
	return []
func barrier() -> String:
	return "scene_change_pending" if _reload else ""
func project(select: String) -> Dictionary:
	var all := {"tick": clock(), "touchscreen": game.touchscreen, "early": game.get_node("/root/Early").heard(), "awake": game.get_node("Awake").heard, "seen": game.seen}
	return all if select in ["", "all"] else {"value": all.get(select)}
func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()
func snapshot() -> Dictionary:
	return {"tick": clock(), "given": Marshalls.raw_to_base64(var_to_bytes([game.given, game.touchscreen, game.seen, game.get_node("Awake").heard]))}
func restore(data: Dictionary, opts := {}) -> Dictionary:
	if not bool(opts.get("rebuilt", false)):
		_reload = true
		return {"reload": String(game.scene_file_path)}
	var was: Array = bytes_to_var(Marshalls.base64_to_raw(String(data["given"])))
	game.given = was[0]
	game.touchscreen = was[1]
	game.seen = was[2]
	game.get_node("Awake").heard = was[3]
	return {"ok": true, "picture": true}
