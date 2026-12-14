extends Node
## A background job (Step 10): the next level is loaded on a worker thread (ResourceLoader threaded
## load) and the scene changes once it is ready. The loading runs in wall time; the game's rules wait
## for it — the adapter reports the barrier "deferred_rule_effect" while it is pending, so under
## Studio's clock no tick runs until the load is done (CLOCK §5) and the stop tick is the same at every
## speed. This node polls while the tree is paused (Studio gates the tree between ticks), so it runs in
## PROCESS_MODE_ALWAYS and is declared wall-operational; it never changes game state itself.

var main: Node
var path := ""
var polls := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func begin(next_path: String) -> void:
	path = next_path
	ResourceLoader.load_threaded_request(path)

func pending() -> bool:
	return path != ""

func _process(_delta: float) -> void:
	if path == "":
		return
	polls += 1
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		var packed := ResourceLoader.load_threaded_get(path) as PackedScene
		path = ""
		Engine.set_meta("studio_ref_load_polls", polls)
		main.get_tree().change_scene_to_packed.call_deferred(packed)
