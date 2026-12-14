extends Area2D
## A fast projectile (Step 09): 720 px/s along +x, moved per physics tick by `delta` like game code
## usually does — 12 px a tick at 60 Hz, 24 at 30 Hz. The target strip is 8 px wide and the bullet
## 8 px, so at the engine's fixed dt it cannot pass the strip without overlapping it; a scaled dt
## (Engine.time_scale) moves it 20 times as far per tick and tunnels (T-PHY-TUNNEL).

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
