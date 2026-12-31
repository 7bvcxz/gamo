shader_type spatial;
render_mode unshaded, world_vertex_coords, cull_disabled, fog_disabled, shadows_disabled;
// The shell of sky.gd, always round the eye and drawn after all else, so that it costs only where it is seen. The colour's alpha is how much of a cloud shows.

uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;      // the picture's own alpha is how thick it is
uniform vec3 cloud_colour : source_color = vec3(1.0);
varying vec4 tone;

void vertex() {
	vec3 d = normalize(VERTEX - MODEL_MATRIX[3].xyz);
	UV = d.xz / (max(d.y, 0.0) + 0.22) * 0.085;
	tone = COLOR;
	VERTEX = CAMERA_POSITION_WORLD + (VERTEX - MODEL_MATRIX[3].xyz) * 200.0;
}

void fragment() {
	vec4 cloud = texture(clouds, UV);
	ALBEDO = mix(tone.rgb, cloud.rgb * cloud_colour, cloud.a * tone.a);
}
