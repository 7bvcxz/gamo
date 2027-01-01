shader_type spatial;
render_mode diffuse_lambert, ambient_light_disabled;
#include "res://src/view/matter.gdshaderinc"
#include "res://src/view/style.gdshaderinc"
// Everything that is made of shapes.gd and is not corn: the corner's colour, in the sun and in the light of the sky above and the ground below it. What it
// takes to work that out is done for a corner and not for a dot. The colour's alpha is how dull it is: 1 has no shine at all.

uniform vec3 above = vec3(0.60, 0.66, 0.74);      // the light from the sky, and what the ground gives back
uniform vec3 below = vec3(0.50, 0.44, 0.34);

varying vec3 tone;
varying vec3 around;
varying float shine;

void vertex() {
	grain = grain_of(UV, UV2.x);
	tone = COLOR.rgb;                    // as it is: this renderer wants no other curve (measured, evidence/step11)
	shine = 1.0 - COLOR.a;
	vec3 out_way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	around = mix(below, above, out_way.y * 0.5 + 0.5);
}

void fragment() {
	if (grain.w < 0.0) {                 // a lamp, a pane with a light behind it: its own colour, whatever falls on it
		ALBEDO = vec3(0.0);
		EMISSION = tone;
		SPECULAR = 0.0;
	} else {
	vec3 seen = tone * grain_seen(grain, texture(grains, vec3(grain.xy, floor(grain.z + 0.5))).r);
	ALBEDO = seen;
	EMISSION = seen * around;
	ROUGHNESS = 1.0 - 0.72 * shine;
	SPECULAR = 0.55 * shine;
#ifdef INK
	float turned = abs(dot(NORMAL, VIEW));             // (a leaf seen from behind is no edge: without this a palm was a black blob, #292's review)
	float line = smoothstep(style_line * 0.55, style_line, turned);
	ALBEDO *= line;
	EMISSION = mix(style_ink, EMISSION, line);
#endif
#ifdef GLOW
	EMISSION += style_glow * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), style_rim);
#endif
	}
}
#if defined(BANDS) || defined(HATCH)
void light() {
	DIFFUSE_LIGHT += light_falls(hatched(clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION, FRAGCOORD.xy)) * LIGHT_COLOR / PI;
}
#endif
