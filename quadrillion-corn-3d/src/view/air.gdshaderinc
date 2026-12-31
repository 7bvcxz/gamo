// The day's light and the air between, for everything that is worked out for a corner and not for a dot of the glass: leaves lie over leaves many deep, and
// what a dot costs is paid for each of them. All colours are light and not sRGB, as a corner's COLOR is too when a shader gets it.
// The same as the sun, the sky's light and the fog of world_view.gd: both are the theme's (src/theme/look.gd, in_the_air), and tests/test_art.gd holds them together.
// The sun stands where it stands in every theme: the shade on the ground and in the corners is drawn for it.
const vec3 TO_SUN = vec3(-0.344276, 0.788011, 0.510410);
uniform vec3 air_sun = vec3(1.1800, 1.0185, 0.7363);
uniform vec3 air_around = vec3(0.3744, 0.4609, 0.5328);
uniform vec3 air_far = vec3(0.6240, 0.7758, 0.7913);
uniform float air_thick = 0.0062;
uniform vec3 air_back = vec3(0.17, 0.14, 0.05);      // given back by the ground, to what looks down
#include "res://src/view/style.gdshaderinc"

vec3 in_the_light(vec3 c, vec3 way_out) {
	return c * (air_around + air_back * (0.5 - 0.5 * way_out.y) + air_sun * light_falls(max(dot(way_out, TO_SUN), 0.0)));
}

vec3 through_the_air(vec3 c, float far) {
	return mix(air_far, c, exp(-far * air_thick));
}
