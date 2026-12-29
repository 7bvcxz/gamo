shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// A soft round cloud that faces the eye: dust, steam, smoke. Its colour and how thick it is come with each one.

varying vec4 tone;

void vertex() {
	float wide = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * wide, INV_VIEW_MATRIX[1] * wide, INV_VIEW_MATRIX[2] * wide, MODEL_MATRIX[3]);
	tone = COLOR;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = tone.rgb;
	ALPHA = tone.a * smoothstep(1.0, 0.15, r);
}
