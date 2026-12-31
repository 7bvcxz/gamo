extends MeshInstance3D
## The water of the world of regions (#262): one level surface at the plan's `water_m`, over every piece that the plan keeps for water and a
## little beyond it, cut into the lattice's squares so that each corner knows how deep the ground lies under it. Where the ground is higher it
## hides the water: the water's edge is where the ground goes under it, and the plan lays the ground so that this is where nobody walks on.

const Look := preload("res://src/theme/look.gd")
var triangles := 0
var _paint: ShaderMaterial = null

func build(plan: RefCounted) -> void:
	var level: float = plan.ground_is("water_m")
	var step: float = plan.cell * plan.lattice
	var half: float = (plan.rows - 1) * step * 0.5
	var wet := {}                                       # squares of the lattice that have water over some of them
	for r: Dictionary in plan.data["reserved"]:
		if r["kind"] != "water":
			continue
		var rect: Array = r["rect"]
		for j in range(floori(float(int(rect[1]) + plan.half) / plan.lattice) - 1, ceili(float(int(rect[3]) + plan.half) / plan.lattice) + 1):
			for i in range(floori(float(int(rect[0]) + plan.half) / plan.lattice) - 1, ceili(float(int(rect[2]) + plan.half) / plan.lattice) + 1):
				if i >= 0 and j >= 0 and i < plan.rows - 1 and j < plan.rows - 1:
					var under: float = minf(minf(plan.high[j * plan.rows + i], plan.high[j * plan.rows + i + 1]), minf(plan.high[(j + 1) * plan.rows + i], plan.high[(j + 1) * plan.rows + i + 1]))
					if under < level:
						wet[Vector2i(i, j)] = true
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_normal(Vector3.UP)
	for q: Vector2i in wet:
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var i := q.x + corner.x
			var j := q.y + corner.y
			s.set_color(Color(clampf((level - plan.high[j * plan.rows + i]) / 4.0, 0.0, 1.0), 0, 0))
			s.add_vertex(Vector3(i * step - half, level, j * step - half))
	s.index()
	triangles = wet.size() * 2
	_paint = Look.material("water")
	_paint.set_shader_parameter("shallow", Look.light(&"water.shallow"))
	_paint.set_shader_parameter("far_out", Look.light(&"water.deep"))
	_paint.set_shader_parameter("foam", Look.light(&"water.foam"))
	_paint.render_priority = 90                         # after the corn, before the ground: little of it is seen, and what is hidden costs nothing
	mesh = s.commit()
	mesh.surface_set_material(0, _paint)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func show_tick(tick: int) -> void:
	if _paint != null:
		_paint.set_shader_parameter("now", tick / 60.0)
