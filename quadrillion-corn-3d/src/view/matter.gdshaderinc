// What a thing is made of (data/looks.json): a shape's corner says how many metres it is along and across its own piece (UV), and which matter it is of
// (UV2.x). One small picture for each grain, light and dark round the middle: it changes no colour's mean, and far away it is that mean and nothing.
uniform sampler2DArray grains : filter_linear_mipmap, repeat_enable;
uniform vec4 matters[24];            // which picture, metres across it, metres along it, how much of it is seen

varying vec4 grain;

// (only vertex() itself may write to a varying: this gives where in which picture, and how much of it)
vec4 grain_of(vec2 metres, float which) {
	vec4 m = matters[int(which + 0.5)];
	return vec4(metres / max(m.yz, vec2(0.01)), m.x, m.w);
}

float grain_seen(vec4 g, float here) {
	return 1.0 + (here * 2.0 - 1.0) * max(g.w, 0.0);      // less than nothing: it shines by itself, and has no grain
}
