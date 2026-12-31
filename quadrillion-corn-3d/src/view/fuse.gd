extends MultiMeshInstance3D
## The spark at the end of the popcorn gun's fuse, on its right side (#282): an ember that glows and dies down again, short rays that grow out of it and go,
## and now and then a spark that jumps off it and falls. It is a picture and nothing else: it follows from the tick, so it stands when the game stands and is gone with the gun; it harms
## nothing, lights nothing and makes no sound. A handful of small pieces in one mesh, and none of them ever large or white over more than a finger's nail.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const END := Vector3(0.172, 0.082, 0.115)      # the end of the fuse, on the gun (gear.gd draws the fuse to it): beside its back, where the eye behind it sees it
const RAYS := 4                            # about the ember, one after the other
const RAY := 12                            # ticks one of them takes to grow and go
const SPARKS := 5                          # that can be seen at once
const LIFE := 20                           # ticks one of them is seen
const EVERY := 7                           # ticks between two that might jump: two in five of them do
static var EMBER: Color:
	get: return Look.c(&"fuse.ember")
static var HOT: Color:
	get: return Look.c(&"fuse.hot")

func build() -> void:
	var bit := Shapes.new()                    # a grain with a point at either end
	for i in 4:
		var a := Vector3(cos(TAU * i / 4.0), sin(TAU * i / 4.0), 0.0) * 0.42
		var b := Vector3(cos(TAU * (i + 1) / 4.0), sin(TAU * (i + 1) / 4.0), 0.0) * 0.42
		bit.tri(a, b, Vector3(0, 0, -1.0), Color.WHITE, (a + b).normalized())
		bit.tri(b, a, Vector3(0, 0, 1.0), Color.WHITE, (a + b).normalized())
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	bit.as_is = true
	multimesh.mesh = bit.mesh(Shapes.bright())
	multimesh.instance_count = 1 + RAYS + SPARKS
	multimesh.custom_aabb = AABB(Vector3(-0.4, -0.4, -0.6), Vector3(0.9, 0.9, 0.9))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## How bright the ember is, 0 to 1: it breathes, slower and faster, and never goes from dark to bright in less than five ticks.
static func glow(tick: int) -> float:
	return clampf(0.62 + 0.24 * sin(tick * 0.23) + 0.16 * sin(tick * 0.57 + 1.3), 0.0, 1.0)

## Whether a spark jumped off in the n-th of the moments in which one might.
static func jumps(n: int) -> bool:
	return n >= 0 and hash(n * 7919) % 5 < 2

func show_tick(tick: int) -> void:
	var hot := glow(tick)
	multimesh.set_instance_transform(0, Transform3D(Basis(Vector3.UP, tick * 0.05).scaled_local(Vector3(1.9, 1.9, 0.8) * (0.0105 + 0.0045 * hot)), END + Vector3(0, 0.007, 0)))
	multimesh.set_instance_color(0, EMBER.lerp(HOT, hot))
	var count := 1
	for i in RAYS:
		var at := tick + i * RAY / RAYS
		var long := sin(PI * (at % RAY + 0.5) / RAY) * (0.65 + 0.35 * hot)
		var h := hash(at / RAY * 31 + i)
		var out := Vector3((h % 97) / 48.0 - 1.0, 0.15 + (h / 97 % 89) / 88.0, (h / 8633 % 83) / 41.0 - 1.0).normalized()
		multimesh.set_instance_transform(count, Transform3D(Basis.looking_at(out, Vector3(0.31, 0.2, 0.93)).scaled_local(Vector3(0.011, 0.011, 0.034 * long)), END + Vector3(0, 0.007, 0) + out * 0.020 * long))
		multimesh.set_instance_color(count, EMBER.lerp(HOT, 0.35 + 0.65 * long))
		count += 1
	var n := tick / EVERY
	while n * EVERY > tick - LIFE and count < 1 + RAYS + SPARKS:
		if jumps(n):
			var age := float(tick - n * EVERY)
			var h := hash(n * 104729)
			var way := Vector3(0.0042 + 0.0030 * (h % 97) / 96.0, 0.0062 + 0.0036 * (h / 97 % 89) / 88.0, 0.0045 * ((h / 8633 % 83) / 41.0 - 1.0))
			var goes := way + Vector3(0, -0.00052 * 2.0 * age, 0)
			var left := 1.0 - age / LIFE
			multimesh.set_instance_transform(count, Transform3D(Basis.looking_at(goes, Vector3(0.31, 0.2, 0.93)).scaled_local(Vector3(0.0085, 0.0085, 0.021) * (0.35 + 0.65 * left)), END + way * age + Vector3(0, -0.00052 * age * age, 0)))
			multimesh.set_instance_color(count, HOT.lerp(EMBER, 1.0 - left))
			count += 1
		n -= 1
	multimesh.visible_instance_count = count
