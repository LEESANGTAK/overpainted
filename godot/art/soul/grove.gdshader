shader_type canvas_item;
uniform float progress = 0.0;
uniform bool stag = false;

uniform float dawn = 1.0;
uniform float reveal = 1.0;
uniform float wave = -1.0;
uniform vec2 origin;

void fragment() {
	vec2 p = floor(UV * vec2(640., 400.));
	vec3 c = COLOR.rgb;
	// Before the first chapter, replace warm stars with the adjacent night sky.
	if ((!stag || reveal < 1.0) && p.x > 519. && p.x < 601. && p.y > 85. && p.y < 162.) {
		vec3 sky = texture(TEXTURE, vec2(1034. / 640. - UV.x, UV.y)).rgb;
		float mask = smoothstep(519., 531., p.x) * (1. - smoothstep(588., 601., p.x));
		mask *= smoothstep(85., 93., p.y) * (1. - smoothstep(155., 162., p.y));
		c = mix(c, sky, mask * (stag ? smoothstep(reveal * 64. - 7., reveal * 64., distance(p, vec2(554., 137.))) : 1.));
	}
	float life = progress;
	if (wave >= 0.) {
		float d = distance(origin, p);
		life *= mix(dawn, 1., smoothstep(d - 24., d + 18., wave));
	}
	float woods = smoothstep(85., 175., p.y);
	float bloom = smoothstep(0.0, 0.65, life);
	if (p.x < 197. && p.y > 98. && p.y < 185. && c.r > c.b * 1.4) {
		c *= mix(vec3(0.36, 0.45, 0.6), vec3(1.), bloom);
	}
	c *= mix(vec3(0.65, 0.73, 0.88), vec3(1.), life) + vec3(0.08 * life * woods);
	float glow = max(0., 1. - distance(p, vec2(94., 250.)) / 36.);
	c += vec3(1., 0.43, 0.06) * glow * glow * (0.28 + 0.07 * sin(TIME * 6.) + 0.04 * sin(TIME * 11.));
	// The light travels across the landscape and lingers in the blossoms.
	if (wave > 0.) {
		float d = distance(origin, p);
		float crest = max(0., 1. - abs(d - wave) / 55.);
		float after = smoothstep(d - 30., d + 10., wave) * (1. - smoothstep(d, d + 215., wave));
		c += vec3(1., 0.69, 0.29) * (crest * crest * 0.17 + after * 0.24) * (0.15 + woods) * (c.g + 0.28);
	}
	if (p.x > 477. && p.x < 590. && p.y > 211. && p.y < 252.) {
		float rune = smoothstep(0.16, 0.48, c.r - c.b);
		c += vec3(0.55, 0.36, 0.12) * rune * progress * (0.6 + 0.4 * sin(TIME * 2. - p.y * 0.2));
	}
	COLOR = vec4(c, 1.);
}
