extends Area2D
## A fast projectile (Step 09): 720 px/s along +x, moved per physics tick by `delta` like game code
## usually does — 12 px a tick at 60 Hz, 24 at 30 Hz. The overlap window with the 8 px target is 16 px:
## at 60 Hz the bullet cannot skip it; at 30 Hz it can, depending on where it was fired (measured,
## Step 09 review L-1) — Studio's claim is that the result is the same at every speed, not that a game
## cannot tunnel. A scaled dt (Engine.time_scale 20) moves it 240 px a tick and tunnels at 60 Hz too.

const SPEED := 720.0

func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	monitoring = false
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 4.0
	cs.shape = c
	add_child(cs)

func _physics_process(delta: float) -> void:
	position.x += SPEED * delta
	if position.x > 660.0:
		queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, 4.0, Color(1, 0.4, 0.3))
