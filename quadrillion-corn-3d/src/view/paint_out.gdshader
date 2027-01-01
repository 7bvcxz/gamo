shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://src/view/air.gdshaderinc"
#include "res://src/view/matter.gdshaderinc"
// The paint of what stands outside and is large in the picture (the machine, the stall, the gates, the fence): the same light as paint.gdshader gets, worked
// out for a corner and not for a dot, as the corn's is. No lamp reaches it and it has no shine: what is held, and the house with its lamp, keep the other one.
// The renderer adds the sun and the air to light and not to sRGB, and so does this (read off cards: tests/play/paints.gd).

uniform vec3 above = vec3(0.60, 0.66, 0.74);      // the light from the sky, and what the ground gives back
uniform vec3 below = vec3(0.50, 0.44, 0.34);

varying vec3 shade;

vec3 to_light(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

void vertex() {
	grain = grain_of(UV, UV2.x);
	vec3 out_way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 lit = to_light(COLOR.rgb * mix(below, above, out_way.y * 0.5 + 0.5)) + to_light(COLOR.rgb) * air_sun * light_falls(max(dot(out_way, TO_SUN), 0.0));
	if (grain.w < 0.0) {
		lit = to_light(COLOR.rgb);
	}
	vec3 to_eye = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = at_the_rim(lit, dot(out_way, normalize(to_eye)));
	shade = to_srgb(through_the_air(lit, length(to_eye)));
}

void fragment() {
	ALBEDO = shade * grain_seen(grain, texture(grains, vec3(grain.xy, floor(grain.z + 0.5))).r);
}
