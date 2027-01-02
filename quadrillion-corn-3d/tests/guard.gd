extends RefCounted
## A test writes saves. Godot takes no XDG_DATA_HOME that is not an absolute path and uses the player's own folder then, without a word: twelve runs
## of a QA wrote test farms over the desktop game's first slot (#298). Every test asks here before anything else is made, and ends if it is there.
static func only_in_scratch() -> bool:
	var home := OS.get_environment("HOME")
	if home != "" and OS.get_user_data_dir().begins_with(home.path_join(".local/share")):
		printerr("FAIL this test would write into the player's own saves (%s): give an absolute XDG_DATA_HOME" % OS.get_user_data_dir())
		OS.kill(OS.get_process_id())
	return true
