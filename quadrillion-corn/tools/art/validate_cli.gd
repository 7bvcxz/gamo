extends SceneTree
## Prints every art gate and exits non-zero on a violation.
##   godot --headless --path quadrillion-corn --script res://tools/art/validate_cli.gd
const Validate = preload("res://tools/art/validate.gd")

func _initialize() -> void:
	var v = Validate.new()
	v.run()
	for line in v.report:
		print(line)
	print("art validate: %d gates, %d failed" % [v.report.size(), v.failed])
	quit(1 if v.failed > 0 else 0)
