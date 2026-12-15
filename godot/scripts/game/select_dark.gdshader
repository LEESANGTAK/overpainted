// The dark over a region of the select screen (level_select.gd): ordered (Bayer) dither on the 256x160 art
// grid, in four steps, lifted round each light (a freed spirit, a trapped one glowing through its stone,
// the cursor). `base` is how dark the region is with no light: less with every spirit freed.
shader_type canvas_item;

const int MAX_LIGHTS = 24;
uniform vec4 lights[MAX_LIGHTS]; // x, y (art px), radius, strength
uniform int n_lights = 0;
uniform float base = 0.0;
uniform float horizon = 58.0;
uniform vec4 dark_col : source_color = vec4(0.016, 0.02, 0.04, 1.0);

const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 p = floor(UV * vec2(256.0, 160.0));
	float l = 0.0;
	for (int i = 0; i < MAX_LIGHTS; i++) {
		if (i >= n_lights) break;
		vec4 L = lights[i];
		vec2 d = (p - L.xy) / vec2(L.z, L.z * 0.6);
		float q = 1.0 - dot(d, d);
		if (q > 0.0) l += q * L.w;
	}
	float k = floor((base * (p.y < horizon ? 0.8 : 1.0) - l) * 4.0 + 0.5) / 4.0;
	int b = int(mod(p.y, 4.0)) * 4 + int(mod(p.x, 4.0));
	COLOR = BAYER[b] < k * 16.0 ? dark_col : vec4(0.0);
}
