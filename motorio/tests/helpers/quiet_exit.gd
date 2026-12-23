extends RefCounted
## How a test that made a sound leaves: the game goes first, then a quarter of a second, then the process. The audio thread lets go
## of a sound at its next mix after its player is freed; a test that quits with the wind still blowing, or in the frame the game was
## freed, leaves "resources still in use at exit" in its log, and a runner that counts engine errors (GAMO Studio's quality gate)
## then fails a test that passed.

static func leave(tree: SceneTree, code: int) -> void:
	for node in tree.root.get_children():
		node.queue_free()
	await tree.process_frame
	await tree.create_timer(0.25, false).timeout
	tree.quit(code)
