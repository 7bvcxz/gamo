extends RefCounted
## The adapter of tests/fixtures/oneway: what it takes between the ticks 40 and 59 it cannot put back, and says so only then.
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
func command(_name: String, _args: Dictionary) -> Dictionary:
	game.cover()
	return {"done": true}
func entities(kind: String, _offset: int, _limit: int) -> Dictionary:
	return {"error": "nobody has counted them (%s)" % kind}
func project(select: String) -> Dictionary:
	var all := {"tick": clock()}
	return all if select in ["", "all"] else {"value": all.get(select)}
func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()
func snapshot() -> Dictionary:
	return {"tick": clock(), "given": Marshalls.raw_to_base64(var_to_bytes(game.given))}
func restore(data: Dictionary, opts := {}) -> Dictionary:
	if not bool(opts.get("rebuilt", false)):
		_reload = true
		return {"reload": String(game.scene_file_path)}
	if int(data["tick"]) >= 40 and int(data["tick"]) < 60:
		return {"error": "nobody can make that screen again"}
	game.given = bytes_to_var(Marshalls.base64_to_raw(String(data["given"])))
	return {"ok": true}
