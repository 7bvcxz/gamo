extends RefCounted
## The adapter of tests/fixtures/late: its tick ends after what the frame put off (`tick_phase: "deferred"`).
var game: Node = null
func capabilities() -> Dictionary:
	return {"modes": ["realtime", "engine-fixed-step", "step"], "tick_phase": "deferred", "snapshot": false}
func attach(scene: Node, _ctx: Dictionary) -> void:
	game = scene
func attached() -> bool:
	return game != null and is_instance_valid(game) and not game.is_queued_for_deletion()
func clock() -> int:
	return roundi(game.given * 60.0)
func hold() -> Array:
	return []
func barrier() -> String:
	return ""
func command(name: String, _args: Dictionary) -> Dictionary:
	if name != "leave":
		return {"error": "E_UNKNOWN_COMMAND", "message": name}
	# to the same scene again, by a way that takes a fifth of a second in which there is none
	var tree := game.get_tree()
	tree.create_timer(0.2).timeout.connect(func() -> void: tree.change_scene_to_file("res://main.tscn"))
	tree.unload_current_scene()
	return {"done": true, "clock_rebase": "the scene begins anew", "reloading": true}
func project(select: String) -> Dictionary:
	var all := {"tick": clock(), "frames": game.frames, "laid": [game.first, game.second, game.third], "seen": game.seen.duplicate(true), "dragged": [game.dragged.x, game.dragged.y]}
	return all if select in ["", "all"] else {"value": all.get(select)}
func state_hash() -> String:
	return JSON.stringify(project("all"), "", true, true).sha256_text()
