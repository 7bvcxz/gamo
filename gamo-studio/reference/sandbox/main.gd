extends Node2D
# Step 03 sandbox: a fixed-step counter and a moving square, enough to prove the project
# imports, runs headless, exports to Web and draws. No wall-clock reads; game time = ticks.
const TICK_RATE := 60
var tick := 0
var pos := Vector2(40, 180)
func _physics_process(_dt: float) -> void:
	tick += 1
	pos.x = 40.0 + float(tick % 480)
	queue_redraw()
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), Color(0.12, 0.14, 0.2))
	draw_rect(Rect2(pos - Vector2(12, 12), Vector2(24, 24)), Color(0.95, 0.7, 0.2))
	draw_string(ThemeDB.fallback_font, Vector2(16, 28), "GAMO Studio sandbox  tick %d" % tick, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
