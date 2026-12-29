shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://src/view/air.gdshaderinc"
// The ground: a texel a cell says what lies there (its colour, and in the alpha what kind: 0 grass, a half earth, 1 straw), one small picture that
// repeats gives each kind its grain, and the yard round the house has a picture of its own with its paths and the shadows that never move.

uniform sampler2D cells : source_color, filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;      // r blades, g clods and furrows, b straw
uniform sampler2D yard : source_color, filter_linear_mipmap, repeat_disable;      // the colour, and in the alpha the light that falls there
uniform vec4 yard_box;               // x, z, its width and its depth
uniform float wide = 281.6;          // of the world

varying vec2 at;
varying float clear;                // how much of it the air lets through

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	clear = exp(-distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD) * THICK);
}

void fragment() {
	vec3 fine = texture(grain, at * 0.42).rgb;
	vec3 broad = texture(grain, at * 0.057 + 0.31).rgb;
	vec2 ragged = (vec2(fine.r, fine.g) - 0.5) * 0.9 + (vec2(broad.g, broad.b) - 0.5) * 0.9;      // no straight edge between what is cut and what is not
	vec4 here = texture(cells, (at + ragged) / wide + 0.5);
	float grass = max(0.0, 1.0 - here.a * 2.0);
	float straw = max(0.0, here.a * 2.0 - 1.0);
	float soil = 1.0 - grass - straw;
	float much = dot(vec3(grass, soil, straw), fine) * 0.75 + dot(vec3(grass, soil, straw), broad) * 0.45;
	vec3 c = here.rgb * (0.46 + 0.92 * much);
	vec2 in_yard = (at - yard_box.xy) / yard_box.zw;
	vec4 y = texture(yard, in_yard);
	vec2 edge = smoothstep(vec2(0.0), vec2(0.03), in_yard) * smoothstep(vec2(0.0), vec2(0.03), 1.0 - in_yard);
	float on = edge.x * edge.y;
	vec3 floor_of_yard = y.rgb * (0.80 + 0.40 * fine.r);
	// the ground is flat: the sun falls on all of it alike, and where the yard's picture says there is shade, only the sky's light is left
	vec3 lights = (AROUND * mix(1.0, 0.60 + 0.40 * y.a, on) + SUN * TO_SUN.y) * 0.80;
	ALBEDO = mix(AIR, mix(c, floor_of_yard, on) * mix(1.0, 0.52 + 0.48 * y.a, on) * lights, clear);
}
