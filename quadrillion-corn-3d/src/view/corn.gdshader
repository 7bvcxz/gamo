shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, unshaded, fog_disabled;
#include "res://src/view/air.gdshaderinc"
#define NEAR
#ifdef NEAR
#include "res://src/view/matter.gdshaderinc"      // veins on a leaf, kernels on a cob: only what is a few steps away has them
#endif
// Corn: every plant of a chunk is one instance of one mesh. The wind and what a blow does to the plants around it are here, so a field that
// moves costs nothing on the processor. NEAR is taken out for the clumps (corn_view.gd): no blow reaches them. What the wind and a blow need is said once a tick for all plants (world_view.gd).

uniform sampler2D tints : filter_nearest, repeat_disable;      // a texel a cell: the colour of its field, 0.5 is unchanged
uniform float cell = 0.8;
uniform float now = 0.0;            // seconds of the game's own clock
uniform float wind = 1.0;
uniform int gusts = 0;              // how many blows are still felt; how each fades is the same for all plants and is worked out once (world_view.gd)
uniform vec3 gust[4];               // a blow: x, z, one over how far it reaches
uniform vec2 gust_to[4];            // the way it pushes now, and how hard
uniform float gust_round[4];        // 1 for a burst: it pushes away from its middle, as hard as gust_to.x says (#272)
uniform sampler2D aims : filter_nearest, repeat_disable;       // a texel a cell round the aimed plant: white for each plant the next blow strikes
uniform ivec2 aims_at = ivec2(-99999);                         // the cell of its first texel

uniform vec3 dry_colour = vec3(0.86, 0.60, 0.17);              // of a leaf that has lost its water
uniform float differ = 1.0;         // how far the plants are of greens of their own
uniform float beat = 0.0;           // the clock again, as a part of 512 ticks: what an instance says of a time is kept in half a number, and has to be small
uniform vec2 body;                  // where the player stands: leaves give way, and none goes through the eye

varying vec3 shade;                 // the colour of the side that is seen, with the light and the air in it

#ifdef NEAR
// How a plant stands that has lost a part of its health (#271), and nothing else says it: `hurt` is the part that is gone, 0 to 1. A little: the stem
// bends and a leaf or two hang. A lot: its top is broken over and hangs beside the stem, all its leaves hang and are dry. What stands of it stays in its
// place with the cob on it, whichever way it leans: nobody takes it for a plant that is gone. It is worked
// out along the plant's own axes, so each leans its own way, always the same. The alpha of a corner says what it is of: under 0.6 a leaf, by its
// number; 0.75 the cob; 0.875 a stem without a joint; 1 the rest.
vec3 as_hurt(vec3 v, float hurt, float own, float part, out float dry) {
	dry = 0.35 * hurt;
	if (part < 0.6) {
		float order = fract(part * 9.888 + own * 7.0);
		float hangs = smoothstep(order * 0.55, order * 0.55 + 0.35, hurt);
		v.y -= length(v.xz) * 1.15 * hangs;
		v.xz *= 1.0 - 0.42 * hangs;
		v.y = max(v.y, 0.03 + 0.05 * order);      // on the ground, not in it
		dry = 0.85 * hangs;
	} else if (part < 0.8) {
		v += vec3(0.03, -0.12, 0.0) * smoothstep(0.45, 0.80, hurt);
	}
	const float BREAKS = 1.60;                    // metres up the stem, over the cob: the stem has a joint there (corn_view.gd, BREAKS)
	float broken = smoothstep(0.52, 0.80, hurt) * 2.35;
	if (v.y > BREAKS && broken > 0.0) {
		if (part > 0.8 && part < 0.95) {
			v.y = mix(v.y, BREAKS, broken / 2.35);
		} else {
			float c = cos(broken), s = sin(broken);
			vec2 off = vec2(v.x, v.y - BREAKS);
			v.xy = vec2(off.x * c + off.y * s, BREAKS + off.y * c - off.x * s);
		}
	}
	float lean = (0.22 + 0.16 * hurt) * hurt;     // as a straight stick does: what hangs on the stem stays on it, and it needs no more joints
	float up = max(0.0, v.y);
	v.x += up * lean;
	v.y -= up * lean * lean * 0.5;
	return v;
}
#endif

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float own = fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 local = VERTEX;
	float dry = 0.0;
#ifdef NEAR
	grain = grain_of(UV, UV2.x);
	if (INSTANCE_CUSTOM.x + INSTANCE_CUSTOM.y > 0.0) {      // from what it was to what it is as a stem swings that was struck: there, past it, and back
		float since = fract(beat - INSTANCE_CUSTOM.z) * 512.0 / 60.0;
		float hurt = INSTANCE_CUSTOM.x + (INSTANCE_CUSTOM.y - INSTANCE_CUSTOM.x) * exp(-since * 11.0) * cos(since * 24.0);
		local = as_hurt(local, clamp(hurt, 0.0, 1.0), own, COLOR.a, dry);
	}
#else
	dry = 1.0 - COLOR.a;                              // four plants in one: how dry they are is worked out where they are placed (corn_view.gd, _write_big)
#endif
	VERTEX = (MODEL_MATRIX * vec4(local, 1.0)).xyz;
	float high = max(0.0, VERTEX.y - root.y);
	float bend = high * high * 0.18;
	vec2 push = wind * vec2(sin(now * 1.3 + root.x * 0.35 + root.z * 0.2) + 0.5 * sin(now * 2.9 + own * 6.28), 0.6 * sin(now * 1.1 + root.z * 0.4 + own * 3.0)) * 0.10;
#ifdef NEAR
	for (int i = 0; i < gusts; i++) {
		vec2 off = root.xz - gust[i].xy;
		float far_off = length(off);
		push += mix(gust_to[i], off / max(far_off, 0.2) * gust_to[i].x, gust_round[i]) * max(0.0, 1.0 - far_off * gust[i].z);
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
	vec3 of_plant = mix(vec3(1.0), mix(vec3(0.80, 0.94, 0.80), vec3(1.14, 1.06, 0.90), own), differ);
	shade = mix(COLOR.rgb, dry_colour, dry) * of_field * of_plant * (0.34 + 0.70 * smoothstep(0.0, 1.8, high)) * (1.0 + 0.38 * lit) * (vec3(1.0) + mix(vec3(0.27), vec3(0.42, 0.34, 0.05), differ) * through);
	vec3 way = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	shade = through_the_air(in_the_light(shade, dot(way, look) > 0.0 ? -way : way), far);      // a leaf is flat: which side is seen is known at its corners
	VERTEX = (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = shade;
#ifdef NEAR
	if (grain.w > 0.0) {
		ALBEDO *= grain_seen(grain, texture(grains, vec3(grain.xy, floor(grain.z + 0.5))).r);
	}
#endif
}
