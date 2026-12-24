extends RefCounted
## An adapter whose attach() ends in an error before it has taken the scene: what a wrong seam name does.
var game: Node = null
func capabilities() -> Dictionary: return {"modes": ["realtime", "engine-fixed-step", "step"]}
func attach(scene: Node, _ctx: Dictionary) -> void:
	scene.no_such_function()
	game = scene
func attached() -> bool: return game != null and is_instance_valid(game)
func clock() -> int: return int(game.tick) if attached() else 0
func hold() -> Array: return []
func barrier() -> String: return ""
func project(_select: String) -> Dictionary: return {"tick": clock()}
func state_hash() -> String: return str(clock()).sha256_text()
