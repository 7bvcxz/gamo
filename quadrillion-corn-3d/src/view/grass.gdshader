shader_type spatial;
render_mode world_vertex_coords, cull_disabled, unshaded, fog_disabled;
#include "res://src/view/air.gdshaderinc"
// Tufts and flowers in the yard, and the stubble where corn was cut: they stand in the same wind as the corn.

uniform float now = 0.0;
varying vec3 tone;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float high = max(0.0, VERTEX.y - root.y);
	float own = fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5453);
	VERTEX.xz += vec2(sin(now * 1.5 + root.x * 0.5 + own * 2.0), 0.6 * sin(now * 1.2 + root.z * 0.5)) * high * high * 0.55;
	tone = through_the_air(in_the_light(COLOR.rgb * (0.62 + 0.34 * own), vec3(0.0, 1.0, 0.0)), distance(VERTEX, CAMERA_POSITION_WORLD));
}

void fragment() {
	ALBEDO = tone;
}
