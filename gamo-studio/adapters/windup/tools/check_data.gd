extends SceneTree

## The game's own word on its numbers (Step 36, CONTENT.md): Balance reads balance.json, alone and with each variant over it, as the
## game does, and says what is wrong. Run by content.validate, plan and apply in a project that holds these files alone.

func _init() -> void:
	var balance: GDScript = load("res://src/game/balance.gd")
	var out: Array = []
	var variants: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(balance.VARIANTS_PATH))
	for id: String in ["base"] + variants.keys():
		if id.begins_with("_"):
			continue
		for p: String in balance.load_variant(id).problems():
			out.append(p if id == "base" else "variant %s: %s" % [id, p])
	print("STUDIO_CHECK " + JSON.stringify({"problems": out}))
	quit(0)
