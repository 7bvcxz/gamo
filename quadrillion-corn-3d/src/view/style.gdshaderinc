// What a theme does differently with the light on things (#289). Nothing of it is there, and nothing of it costs anything, unless the theme's profile names it
// in `style`: then the word is defined before the rest of the shader is read (src/theme/dress.gd).
//   BANDS  the light falls in steps, as on a drawing or a toy        INK   what turns away from the eye becomes a dark line, as a pen draws it
//   GLOW   what turns away from the eye shines, as glass and neon do
//   HATCH  what lies half in the shade is drawn in strokes, as a pencil does it: by where it is on the screen, so it costs a sine and no picture (#292)
uniform float style_bands = 3.0;       // how many steps
uniform vec3 style_ink = vec3(0.05);   // the line's colour, and
uniform float style_line = 0.35;       // how wide it is: from which part of the way round on
uniform vec3 style_glow = vec3(0.0);   // what shines at the rim, and
uniform float style_rim = 2.5;         // how narrow that is

float light_falls(float much) {
#ifdef BANDS
	float s = much * style_bands;
	return (floor(s) + smoothstep(0.35, 0.65, fract(s))) / style_bands;
#else
	return much;
#endif
}

// `much`: how much light falls on it; `on`: where on the screen
float hatched(float much, vec2 on) {
#ifdef HATCH
	float stroke = 0.5 + 0.5 * sin((on.x + on.y) * 0.62 + 1.8 * sin(on.y * 0.047 + on.x * 0.013));
	float cross_it = 0.5 + 0.5 * sin((on.x - on.y) * 0.62 + 1.8 * sin(on.x * 0.041));
	float dark = 1.0 - much;
	return clamp(much + 0.36 * (stroke - 0.5) * smoothstep(0.12, 0.6, dark) + 0.20 * (cross_it - 0.5) * smoothstep(0.78, 1.0, dark), 0.0, 1.0);
#else
	return much;
#endif
}

// `turned`: 1 where a side looks at the eye, 0 where it is seen from its edge
vec3 at_the_rim(vec3 c, float turned) {
#ifdef INK
	c = mix(style_ink, c, smoothstep(style_line * 0.55, style_line, abs(turned)));      // (abs: a leaf seen from behind is no edge)
#endif
#ifdef GLOW
	c += style_glow * pow(1.0 - clamp(turned, 0.0, 1.0), style_rim);
#endif
	return c;
}
