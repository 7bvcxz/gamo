extends SceneTree
## The project contract from the Step 02 issue and design/ARCHITECTURE.md, read
## from the actual project settings and the export preset -- not from the docs.
const Kit = preload("res://tests/kit.gd")
const Defs = preload("res://scripts/Defs.gd")

func _initialize() -> void:
	var k := Kit.new("test_project")
	var ps := ProjectSettings
	k.eq(int(ps.get_setting("display/window/size/viewport_width")), 960, "viewport width 960")
	k.eq(int(ps.get_setting("display/window/size/viewport_height")), 540, "viewport height 540")
	k.eq(str(ps.get_setting("display/window/stretch/mode")), "canvas_items", "stretch canvas_items")
	k.eq(str(ps.get_setting("display/window/stretch/aspect")), "expand", "aspect expand (responsive)")
	k.eq(int(ps.get_setting("display/window/handheld/orientation")), 0, "landscape orientation")
	k.eq(bool(ps.get_setting("input_devices/pointing/emulate_mouse_from_touch")), false, "no touch->mouse emulation")
	k.eq(str(ps.get_setting("rendering/renderer/rendering_method")), "gl_compatibility", "GL Compatibility renderer")
	k.ok(bool(ps.get_setting("application/config/use_custom_user_dir")), "custom user dir on (shared web origin)")
	k.eq(str(ps.get_setting("application/config/custom_user_dir_name")), Defs.SLUG, "user dir named after the slug")
	var features: PackedStringArray = ps.get_setting("application/config/features")
	k.ok(features.has("GL Compatibility"), "feature list names GL Compatibility")
	k.ok(str(ps.get_setting("application/config/version")).split(".").size() == 3, "semantic version")
	# The Web export preset.
	var cfg := ConfigFile.new()
	k.eq(cfg.load("res://export_presets.cfg"), OK, "export_presets.cfg loads")
	k.eq(str(cfg.get_value("preset.0", "platform", "")), "Web", "preset 0 is Web")
	k.eq(cfg.get_value("preset.0.options", "variant/thread_support", true), false, "single-threaded Web (no COOP/COEP needed)")
	var excl: String = str(cfg.get_value("preset.0", "exclude_filter", ""))
	for dir in ["tests/*", "tools/*", "evidence/*", "design/*", "art_src/*"]:
		k.ok(excl.contains(dir), "export excludes " + dir)
	# Inputs the shell reads.
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		k.ok(InputMap.has_action(a), "input action " + a)
	# Constants that must not drift.
	k.eq(Defs.TOTAL_CORN, 1_000_000_000_000, "the lifetime total is exactly one trillion")
	k.eq(Defs.TICK_RATE * Defs.TICK > 0.999 and Defs.TICK_RATE * Defs.TICK < 1.001, true, "TICK matches TICK_RATE")
	k.eq(Defs.DEV_BRIDGE, Defs.BUILD_STAGE.contains("DEV"), "the dev bridge is on exactly while the build is marked as a development build")
	quit(k.finish())
