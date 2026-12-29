shader_type spatial;
render_mode world_vertex_coords, cull_disabled, unshaded, fog_disabled;
#include "res://src/view/air.gdshaderinc"
#define NEAR
// Corn: every plant of a chunk is one instance of one mesh. The wind and what a blow does to the plants around it are here, so a field that
// moves costs nothing on the processor. NEAR is taken out for the clumps (corn_view.gd): no blow reaches them. What the wind and a blow need is said once a tick for all plants (world_view.gd).

uniform sampler2D tints : filter_nearest, repeat_disable;      // a texel a cell: the colour of its field, 0.5 is unchanged
uniform float cell = 0.8;
uniform float now = 0.0;            // seconds of the game's own clock
uniform float wind = 1.0;
uniform int gusts = 0;              // how many blows are still felt; how each fades is the same for all plants and is worked out once (world_view.gd)
uniform vec3 gust[4];               // a blow: x, z, one over how far it reaches
uniform vec2 gust_to[4];            // the way it pushes now, and how hard
uniform sampler2D aims : filter_nearest, repeat_disable;       // a texel a cell round the aimed plant: white for each plant the next blow strikes
uniform ivec2 aims_at = ivec2(-99999);                         // the cell of its first texel

uniform vec2 body;                  // where the player stands: leaves give way, and none goes through the eye

varying vec3 shade;                 // the colour of the side that is seen, with the light and the air in it

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float high = max(0.0, VERTEX.y - root.y);
	float bend = high * high * 0.18;
	float own = fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 push = wind * vec2(sin(now * 1.3 + root.x * 0.35 + root.z * 0.2) + 0.5 * sin(now * 2.9 + own * 6.28), 0.6 * sin(now * 1.1 + root.z * 0.4 + own * 3.0)) * 0.10;
#ifdef NEAR
	for (int i = 0; i < gusts; i++) {
		push += gust_to[i] * max(0.0, 1.0 - distance(root.xz, gust[i].xy) * gust[i].z);
	}
#endif
	VERTEX.xz += push * bend;
	VERTEX.y -= dot(push, push) * bend * 0.12;
#ifdef NEAR
	vec2 away = VERTEX.xz - body;
	float off = length(away);
	VERTEX.xz += away / max(off, 0.01) * max(0.0, 0.62 - off) * smoothstep(0.1, 0.6, high);
#endif
	float lit = 0.0;
#ifdef NEAR
	ivec2 on = ivec2(floor(root.xz / cell)) - aims_at;
	if (all(greaterThanEqual(on, ivec2(0))) && all(lessThan(on, textureSize(aims, 0)))) {
		lit = texelFetch(aims, on, 0).r;
	}
#endif
	ivec2 grid = textureSize(tints, 0);
	vec3 of_field = texelFetch(tints, clamp(ivec2(floor(root.xz / cell)) + grid / 2, ivec2(0), grid - 1), 0).rgb * 2.0;
	// each plant a green of its own; dark at the foot, where little light comes; and a leaf between the eye and the sun lets it through
	vec3 look = VERTEX - CAMERA_POSITION_WORLD;
	float far = length(look);
	float through = max(0.0, dot(look, TO_SUN) / far);
	through *= through * smoothstep(0.5, 1.8, high);
	vec3 of_plant = mix(vec3(0.80, 0.94, 0.80), vec3(1.14, 1.06, 0.90), own);
	shade = COLOR.rgb * of_field * of_plant * (0.34 + 0.70 * smoothstep(0.0, 1.8, high)) * (1.0 + 0.38 * lit) * (vec3(1.0) + vec3(0.42, 0.34, 0.05) * through);
	vec3 way = normalize(NORMAL);
	shade = through_the_air(in_the_light(shade, dot(way, look) > 0.0 ? -way : way), far);      // a leaf is flat: which side is seen is known at its corners
}

void fragment() {
	ALBEDO = shade;
}
