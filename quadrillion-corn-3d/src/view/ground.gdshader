shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://src/view/air.gdshaderinc"
#define FIELDS
// The ground: a texel a cell says what lies there (its colour, and in the alpha what kind: 0 grass, a half earth, 1 straw), one small picture that
// repeats gives each kind its grain, and the yard round the house has a picture of its own with its paths and the shadows that never move.
// FIELDS is taken out for the inside of the yard (world_view.gd), where none of the first shows.

uniform sampler2D cells : source_color, filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;      // r blades, g clods and furrows, b straw, a the stones of a road
uniform sampler2D edges : filter_linear_mipmap, repeat_disable;     // how far it is to where a field ends (edges.gd)
uniform sampler2D ways : filter_linear_mipmap, repeat_disable;      // green: the shade of what stands there and never moves. Red: how far a place is inside a road or a trail: 0 is 1.2 m beside it, 1 is 1.6 m inside (tools/build_ground.gd)
uniform bool ways_there = false;
uniform sampler2D yard : source_color, filter_linear_mipmap, repeat_disable;      // the colour, and in the alpha the light that falls there
uniform vec4 yard_box;               // x, z, its width and its depth
uniform float wide = 281.6;          // of the world
uniform vec3 of_worn = vec3(0.36, 0.36, 0.13);      // the grass beside a way, a trail's earth, a road's gravel and what is between its stones, a field's furrow and its bank
uniform vec3 of_way = vec3(0.47, 0.33, 0.175);
uniform vec3 of_gravel = vec3(0.88, 0.82, 0.69);
uniform vec3 of_gravel_dark = vec3(0.30, 0.245, 0.170);
uniform vec3 of_furrow = vec3(0.205, 0.125, 0.070);
uniform vec3 of_bank = vec3(0.56, 0.40, 0.23);
#ifdef TONED
uniform vec3 yard_tint = vec3(1.0);  // the yard's picture is the default's: what the theme does to such colours is done to it here
uniform vec4 yard_tone = vec4(1.0, 1.0, 1.0, 0.0);      // how much of its own colour stays, how light, the contrast, how much is added
#endif

varying vec2 at;
varying float clear;                // how much of it the air lets through
varying float lit;                  // how much of the sun the ground gets there, of what level ground gets: 1 on level ground (#261: a slope that faces the sun is brighter, one that turns away darker)

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	clear = exp(-distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD) * air_thick);
	lit = clamp(dot(normalize(NORMAL), TO_SUN) / TO_SUN.y, 0.25, 1.35);
}

void fragment() {
	vec4 grains = texture(grain, at * 0.42);
	vec3 fine = grains.rgb;
	vec2 in_yard = (at - yard_box.xy) / yard_box.zw;
	vec4 y = texture(yard, in_yard);
#ifdef TONED
	vec3 own = pow(y.rgb, vec3(0.4545));
	own = own * yard_tone.x + yard_tint * dot(own, vec3(0.2126, 0.7152, 0.0722)) * (1.0 - yard_tone.x);
	y.rgb = pow(clamp(((own - 0.5) * yard_tone.z + 0.5 + yard_tone.w) * yard_tone.y, 0.0, 1.0), vec3(2.2));
#endif
	vec3 c = y.rgb * (0.80 + 0.40 * fine.r);
	float shade = y.a;
#ifdef FIELDS
	vec3 broad = texture(grain, at * 0.057 + 0.31).rgb;
	vec2 ragged = (vec2(fine.r, fine.g) - 0.5) * 0.9 + (vec2(broad.g, broad.b) - 0.5) * 0.9;      // no straight edge between what is cut and what is not
	vec4 here = texture(cells, (at + ragged) / wide + 0.5);
	float grass = max(0.0, 1.0 - here.a * 2.0);
	float straw = max(0.0, here.a * 2.0 - 1.0);
	float soil = 1.0 - grass - straw;
	float much = dot(vec3(grass, soil, straw), fine) * 0.75 + dot(vec3(grass, soil, straw), broad) * 0.45;
	vec2 edge = smoothstep(vec2(0.0), vec2(0.03), in_yard) * smoothstep(vec2(0.0), vec2(0.03), 1.0 - in_yard);
	float on = edge.x * edge.y;
	c = mix(here.rgb * (0.46 + 0.92 * much), c, on);
	shade = mix(1.0, y.a, on);
	// roads and trails (#274): worn grass, then trodden earth, and where a road is broad gravel in its middle with two ruts
	if (ways_there) {
		vec2 way = texture(ways, at / wide + 0.5).rg;
		shade *= 1.0 - 0.80 * way.g;
		float inside = way.r * 2.8 - 1.2 + (broad.g - 0.5) * 0.7 + (fine.r - 0.5) * 0.5;
		c = mix(c, of_worn * (0.6 + 0.8 * fine.r), 0.55 * smoothstep(-0.55, 0.05, inside));
		c = mix(c, mix(of_way, here.rgb, 0.12) * (0.66 + 0.68 * fine.g), smoothstep(-0.08, 0.20, inside));
		float gravel = smoothstep(0.66, 0.92, inside + (grains.a - 0.4) * 0.5);
		vec3 stones = mix(of_gravel_dark, of_gravel, grains.a) * (0.82 + 0.40 * broad.r);
		c = mix(c, mix(stones, here.rgb, 0.10), 0.92 * gravel);
	}
	// where a field ends: a furrow, and on its outer side the earth that came out of it. 2.4: metres from one end of the picture's scale to the other
	float off = (texture(edges, (at + (broad.rg - 0.5) * 0.5) / wide + 0.5, -1.0).r - 0.5) * 2.4 + (fine.g - 0.5) * 0.30;
	float furrow = 1.0 - smoothstep(0.17, 0.40, abs(off));
	float bank = (1.0 - smoothstep(0.10, 0.34, abs(off + 0.56))) * (1.0 - furrow);
	c = mix(c, of_furrow * (0.7 + 0.6 * fine.g), 0.72 * furrow);
	c = mix(c, of_bank * (0.7 + 0.6 * fine.g), 0.66 * bank);
#endif
	// the ground is flat: the sun falls on all of it alike, and where the yard's picture says there is shade, only the sky's light is left
	vec3 lights = (air_around * (0.60 + 0.40 * shade) + air_sun * TO_SUN.y * lit) * 0.80;
	ALBEDO = mix(air_far, c * (0.52 + 0.48 * shade) * lights, clear);
}
