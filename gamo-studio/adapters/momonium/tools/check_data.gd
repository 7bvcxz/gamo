extends SceneTree

## The game's own word on its tables (Step 36, CONTENT.md): GameData reads all eight as the game does at its start and says what is
## wrong with them. Run by content.validate, plan and apply in a project that holds these files alone, on the proposed bytes.

func _init() -> void:
	var data: RefCounted = load("res://src/data/game_data.gd").load_default()
	print("STUDIO_CHECK " + JSON.stringify({"problems": data.errors}))
	quit(0)
