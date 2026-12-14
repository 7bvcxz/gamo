extends RefCounted
## Minimal adapter for the Step 07 attach fixtures: clock, no holds, no barriers.
var game: Node = null
func capabilities() -> Dictionary: return {"modes": ["realtime", "engine-fixed-step", "step"]}
func attach(scene: Node, _ctx: Dictionary) -> void: game = scene
func attached() -> bool: return game != null and is_instance_valid(game)
func clock() -> int: return int(game.tick)
func hold() -> Array: return ["focus"] if game.focus_held else []
func barrier() -> String: return "scene_change_pending" if game.changing else ""
func project(_select: String) -> Dictionary: return {"tick": game.tick}
func state_hash() -> String: return str(game.tick).sha256_text()
