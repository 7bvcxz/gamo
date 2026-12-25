extends SceneTree

## The game's own word on its numbers (Step 36, CONTENT.md): PopEconomy reads data/economy.json as the game does and says what is
## wrong with it. Run by content.validate, plan and apply in a project that holds these files alone, on the proposed bytes.
## data/machines.json has no check in the game's code; its tests judge it (tests/unit).

func _init() -> void:
	var economy: RefCounted = load("res://core/economy.gd").load_default()
	print("STUDIO_CHECK " + JSON.stringify({"problems": economy.errors}))
	quit(0)
