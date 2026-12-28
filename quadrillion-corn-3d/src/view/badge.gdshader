shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// A round badge that always faces the eye: which picture and whether it is on gold comes with each instance.

uniform sampler2DArray icons : source_color, filter_linear_mipmap;
varying flat vec2 kind;

void vertex() {
	kind = INSTANCE_CUSTOM.xy;
	float wide = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * wide, INV_VIEW_MATRIX[1] * wide, INV_VIEW_MATRIX[2] * wide, MODEL_MATRIX[3]);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	if (r > 1.0) {
		discard;
	}
	vec3 under = mix(vec3(0.94, 0.90, 0.78), vec3(1.0, 0.66, 0.04), kind.y);
	under = r > 0.86 ? mix(vec3(0.20, 0.32, 0.22), vec3(1.0, 0.95, 0.55), kind.y) : under;
	vec4 seen = texture(icons, vec3((UV - 0.5) * 1.45 + 0.5, kind.x));
	ALBEDO = mix(under, seen.rgb, r > 0.86 ? 0.0 : seen.a);
}
