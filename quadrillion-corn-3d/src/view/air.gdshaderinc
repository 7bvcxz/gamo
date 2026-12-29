// The day's light and the air between, for everything that is worked out for a corner and not for a dot of the glass: leaves lie over leaves many deep, and
// what a dot costs is paid for each of them. All colours are light and not sRGB, as a corner's COLOR is too when a shader gets it.
// The same numbers as the sun and the fog of world_view.gd: tests/test_art.gd holds them together.
const vec3 TO_SUN = vec3(-0.344276, 0.788011, 0.510410);
const vec3 SUN = vec3(1.1800, 1.0185, 0.7363);
const vec3 AROUND = vec3(0.3744, 0.4609, 0.5328);
const vec3 AIR = vec3(0.6240, 0.7758, 0.7913);
const float THICK = 0.0062;

const vec3 GIVEN_BACK = vec3(0.17, 0.14, 0.05);      // by the ground, to what looks down

vec3 in_the_light(vec3 c, vec3 way_out) {
	return c * (AROUND + GIVEN_BACK * (0.5 - 0.5 * way_out.y) + SUN * max(dot(way_out, TO_SUN), 0.0));
}

vec3 through_the_air(vec3 c, float far) {
	return mix(AIR, c, exp(-far * THICK));
}
