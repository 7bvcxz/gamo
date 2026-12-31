shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;
#include "res://src/view/air.gdshaderinc"
// Water (#262): a level surface over the sea and the creek. How deep it is at a corner comes with the corner (COLOR.r, in metres over 4): pale
// and clear where it is shallow, blue where it is deep, a line of foam at its very edge that comes and goes. Nothing is mirrored and nothing is
// looked through: one picture's worth of sums for a dot. The waves are bounded: two slow sines of the place and the time.

uniform float now = 0.0;             // seconds of the game's clock
uniform vec3 shallow = vec3(0.50, 0.80, 0.78);
uniform vec3 far_out = vec3(0.13, 0.42, 0.62);
uniform vec3 foam = vec3(0.96, 0.98, 0.95);
varying vec2 at;
varying float deep;
varying float clear;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	deep = COLOR.r * 4.0;
	clear = exp(-distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD) * air_thick);
}

void fragment() {
	float wave = sin(at.x * 0.9 + now * 1.1) * sin(at.y * 0.7 - now * 0.8) + 0.5 * sin((at.x + at.y) * 1.9 + now * 1.7);
	vec3 c = mix(shallow, far_out, smoothstep(0.05, 1.3, deep));
	c += 0.035 * wave;                                           // light on the ripples
	float edge = 1.0 - smoothstep(0.0, 0.16 + 0.05 * wave, deep);   // foam where the water ends
	c = mix(c, foam, edge * 0.85);
	ALBEDO = mix(air_far, c * (air_around + air_sun * TO_SUN.y) * 0.80, clear);
}
