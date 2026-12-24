extends Node2D
## A scene that keeps no save: numbers, a generator, objects that hold each other, a typed list, a texture made at start.
const Part := preload("res://part.gd")
var coins := 0
var share := 0.1
var words: Array[String] = []
var at_cells: Dictionary[Vector2i, int] = {}
var luck := RandomNumberGenerator.new()
var parts: Array = []
var chosen: RefCounted = null
var paper: ImageTexture = null
var on_tap := Callable()
var wall_ms := 0
var machines: Array[Dictionary] = [{"id": 1, "done": 0}, {"id": 2, "done": 0}]
var by_kind := {"cooker": [machines[0]], "mixer": [machines[1]]}   # the same dictionaries under another name
var same_list: Array[Dictionary] = machines
var heard := 0
var later: Variant = null             # nothing yet, and nobody has said what it will be
const STAGES := [["asleep", 0.3], ["awake", 0.7]]
var stage_of_one: Array = []
var stage_of_two: Array = []
func _ready() -> void:
	luck.seed = 7
	paper = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_L8))
	add_part("first")
	on_tap = add_part
	var c := Node2D.new()
	c.name = "Child"
	add_child(c)
	var eye := Camera2D.new()
	eye.name = "Eye"
	eye.position_smoothing_enabled = true
	add_child(eye)
	var bell := Timer.new()
	bell.name = "Bell"
	bell.wait_time = 9.0
	add_child(bell)
	bell.start()
	var page := Control.new()
	page.name = "Page"
	page.size = Vector2(300, 200)
	add_child(page)
	var press := Button.new()
	press.name = "Press"
	press.position = Vector2(20, 30)
	press.size = Vector2(80, 40)
	page.add_child(press)
func add_part(n: String) -> void:
	var p := Part.new(n)
	p.owner_of = weakref(self)
	p.next = parts[-1] if not parts.is_empty() else null
	p.spent.connect(func() -> void: heard += 1)
	parts.append(p)
	chosen = p
func play() -> void:
	coins += luck.randi_range(1, 1000)
	share += 0.1
	words.append("w%d" % coins)
	at_cells[Vector2i(coins, words.size())] = coins
	chosen.amount += share
	position += Vector2(share, 3)
	get_node("Child").rotation += 0.25
	wall_ms = Time.get_ticks_usec()
	by_kind["cooker"][0]["done"] += 1
	if words.size() == 2:
		stage_of_one = STAGES
	if words.size() == 3:
		stage_of_two = STAGES          # from here on two variables hold the script's constant
	same_list[1]["done"] += machines[0]["done"]
