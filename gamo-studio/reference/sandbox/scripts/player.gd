extends CharacterBody2D
## The reference player: moves with the move_* actions unless the menu is open (modal input gate),
## dashes on a just-pressed `dash` gesture with a cooldown counted in game ticks.

const SPEED := 180.0
const DASH_SPEED := 540.0
const DASH_TICKS := 6
const DASH_COOLDOWN := 30

var main: Node
var dash_left := 0
var cooldown := 0
var dashes := 0
var dash_dir := Vector2.RIGHT

func _ready() -> void:
	# a top-down body (Step 12 review B-1): grounded mode keeps floor and wall contact state from the last
	# move that no setter can put back, so a checkpoint against a wall continued differently
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16, 16)
	shape.shape = rect
	add_child(shape)

func _physics_process(_delta: float) -> void:
	if main.focus_held:
		return
	var dir := Vector2.ZERO
	if not main.menu_open:
		dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if Input.is_action_just_pressed("dash") and cooldown == 0:
			dash_left = DASH_TICKS
			cooldown = DASH_COOLDOWN
			dashes += 1
			if dir != Vector2.ZERO:
				dash_dir = dir.normalized()
			main.event("dash", {"dashes": dashes})
		if Input.is_action_just_pressed("fire"):
			main.fire(position)
	if cooldown > 0:
		cooldown -= 1
	if dash_left > 0:
		dash_left -= 1
		velocity = dash_dir * DASH_SPEED
	else:
		velocity = dir * SPEED
	if dir != Vector2.ZERO:
		dash_dir = dir.normalized()
	move_and_slide()

func _draw() -> void:
	draw_rect(Rect2(-8, -8, 16, 16), Color(0.95, 0.7, 0.2))
