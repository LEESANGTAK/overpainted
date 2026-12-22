shader_type canvas_item;
// The title comes to light from the middle outward (title_intro.gd), on the 256-pixel grid.
uniform float reach = 0.0;

void fragment() {
	float d = abs(floor(UV.x * 256.) - 128.);
	float lit = 1. - smoothstep(reach - 56., reach, d);
	COLOR.rgb += vec3(0.30, 0.20, 0.08) * (1. - lit);
	COLOR.a *= lit;
}
