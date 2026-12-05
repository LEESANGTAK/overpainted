extends RefCounted
## Placeholder art for the overpaint theme (decided 2026-12-01 from mockups/paint): the canvas cloth,
## a hidden painting, the muddy overpaint over it, impasto dabs, and masking tape. (The pointer, a bead of solvent, is drawn by board_view.gd.)
## Everything is drawn in code, so it is only a stand-in until real paintings exist. The painting is
## varied per level from a seed (window side, time of day, the object on the table).
## Drawing functions take the CanvasItem whose _draw is running.

## Earth pigments, matte (2026-12-05 art pass): vermilion, prussian blue, yellow ochre, terre verte,
## a madder violet, lead white. Muted to sit with the paintings, still far apart in hue and value.
const PIGMENTS: Array[Color] = [
	Color("#9e3f2c"), Color("#28466f"), Color("#b38a3c"), Color("#41735f"), Color("#64436d"), Color("#d9cfba"),
]

const VEIL_SHADER := """
shader_type canvas_item;
// The overpaint over the hidden painting. It opens where paint has come off (reveal per cell, 0..1)
// and thins for a moment where solvent ran (trails). `fade` lifts all of it when the painting is restored.
uniform vec2 grid = vec2(5.0, 4.0);
uniform float pad = 0.35;
uniform float reveal[64];
uniform vec4 trails[16];
uniform float trail_a[16];
uniform float fade = 0.0;
uniform float base_alpha = 0.97;
uniform sampler2D linen_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D linen_normal_tex : repeat_enable, filter_linear_mipmap;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p), u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 p = UV * (grid + 2.0 * pad) - vec2(pad);
	vec2 luv = p * 1.15;
	c.rgb *= mix(1.0, texture(linen_tex, luv).r, 0.55);
	float wob = (noise(p * 4.0) - 0.5) * 0.2 + (noise(p * 11.0) - 0.5) * 0.07;
	float keep = 1.0;
	int gw = int(grid.x);
	int n = gw * int(grid.y);
	for (int i = 0; i < 64; i++) {
		if (i >= n) break;
		float r = reveal[i];
		if (r <= 0.0) continue;
		vec2 cc = vec2(float(i % gw), float(i / gw)) + 0.5;
		float R = 0.68 * r;
		// uneven at every size: a multiplicative ripple keeps even a small opening from being a disc
		vec2 dd = p - cc;
		float ang = atan(dd.y, dd.x);
		float ragged = 1.0 + 0.28 * sin(ang * 3.0 + float(i) * 1.7) + 0.14 * sin(ang * 7.0 + float(i) * 2.9)
			+ 0.35 * (noise(p * 9.0 + cc * 3.1) - 0.5);
		keep *= smoothstep(R * 0.55, R + 0.001, length(dd) * ragged + wob * smoothstep(0.0, 0.5, r));
	}
	// Solvent wicking along the weave (designer, 2026-12-06: the drawn wet line with ticks read as a rail
	// track). Wet cloth darkens; the band is widest where the drop landed and thins toward the front;
	// its edges fray along the threads (noise stretched along the run), and the front is ragged, not round.
	float wet = 0.0;
	float rim = 0.0;
	for (int i = 0; i < 16; i++) {
		float a = trail_a[i];
		if (a <= 0.0) continue;
		vec2 A = trails[i].xy, ab = trails[i].zw - trails[i].xy;
		float len = max(length(ab), 0.0001);
		vec2 dir = ab / len, perp = vec2(-dir.y, dir.x);
		float along = dot(p - A, dir);      // cells from the landing point
		float side = dot(p - A, perp);
		float t = clamp(along / max(len, 0.3), 0.0, 1.0);
		// a soft wet band, wider near the drop, whose edge wavers; single threads carry the wet a little
		// ahead at the front (fine strips across the run, each with its own reach)
		float thread = floor(side * 70.0);
		float reach = hash(vec2(thread, A.x * 13.0 + A.y * 7.0 + float(i)));
		// each side of the band wanders on its own, slowly along the run, so it is never a ruled stroke
		float lump = noise(vec2(along * 1.7, sign(side) * 4.0) + A * 3.0 + float(i) * 1.3);
		float fray = noise(vec2(along * 1.5, side * 45.0) + A * 5.0);
		float w = (0.06 + 0.09 * (1.0 - t) * (1.0 - t)) * (0.5 + 1.0 * lump);
		float d = abs(side) - w * (0.85 + 0.3 * fray);
		float band = 1.0 - smoothstep(-0.05, 0.035, d);
		float lead = len * (0.9 + 0.12 * reach * reach * smoothstep(0.08, 0.0, abs(side)));
		float front = 1.0 - smoothstep(-0.06, 0.02, along - lead);
		float back = smoothstep(-0.05, 0.0, along);
		float wi = a * band * front * back;
		// the drop's own puddle where it landed: an uneven blot
		vec2 q = p - A;
		float ang = atan(q.y, q.x);
		float pr = 0.16 * (1.0 + 0.3 * sin(ang * 3.0 + A.x * 5.0) + 0.15 * sin(ang * 7.0 + A.y * 3.0)) * (0.8 + 0.4 * noise(q * 6.0 + A * 3.0));
		wi = max(wi, a * (1.0 - smoothstep(pr * 0.7, pr, length(q))));
		wet = max(wet, wi);
		// as it dries the edge darkens into a tide line
		rim = max(rim, a * front * back * smoothstep(-0.04, -0.01, d) * (1.0 - smoothstep(-0.01, 0.025, d)));
	}
	wet = wet * (0.75 + 0.25 * noise(p * 14.0));
	// wet paint goes deeper and a little richer, not grey
	c.rgb = mix(c.rgb, pow(c.rgb, vec3(1.6)), wet) * (1.0 - 0.10 * wet - 0.12 * rim);
	keep *= 1.0 - 0.22 * wet; // wet overpaint turns a little translucent
	COLOR = vec4(c.rgb, c.a * base_alpha * keep * (1.0 - fade));
	NORMAL_MAP = texture(linen_normal_tex, luv).rgb;
	NORMAL_MAP_DEPTH = 0.28;
}
void light() {
	float ndotl = max(dot(normalize(NORMAL), normalize(LIGHT_DIRECTION)), 0.0);
	LIGHT = vec4(COLOR.rgb * ndotl * LIGHT_COLOR.rgb * LIGHT_ENERGY * 0.26, LIGHT_COLOR.a);
}
"""

const DAB_SHADER := """
shader_type canvas_item;
uniform sampler2D normal_tex : filter_linear_mipmap;
uniform sampler2D spec_tex : filter_linear_mipmap;
uniform sampler2D mix_tex : filter_linear_mipmap;
uniform sampler2D crack_tex : filter_linear_mipmap;
uniform sampler2D crack_norm_tex : filter_linear_mipmap;
uniform vec4 color_a = vec4(0.77, 0.28, 0.18, 1.0);
uniform vec4 color_b = vec4(0.18, 0.31, 0.65, 1.0);
uniform float has_mix = 0.0;
uniform float wet = 0.0;
uniform float crack = 0.0;
uniform float dull = 0.0;
uniform float alpha_mul = 1.0;

void fragment() {
	vec4 albedo = texture(TEXTURE, UV);
	float m_raw = texture(mix_tex, UV).r;
	float m = has_mix * m_raw;
	vec3 pig = mix(color_a.rgb, color_b.rgb, m);
	float seam = 4.0 * m * (1.0 - m);
	pig = mix(pig, pig * 1.08, seam * 0.65);
	pig = mix(pig, vec3(0.43, 0.39, 0.35), 0.36 * dull);
	float ao = texture(spec_tex, UV).g;
	vec3 col = pig * albedo.rgb * mix(0.82, 1.0, ao);
	vec2 cr_s = texture(crack_tex, UV).rg;
	float cr = max(crack * mix(cr_s.g, cr_s.r, crack), dull * 0.72 * cr_s.r);
	col *= 1.0 - 0.72 * cr;
	col *= mix(1.0, 0.92, wet);
	float top_sheen = smoothstep(0.35, -0.35, UV.x + UV.y - 1.0) * 0.14 * wet;
	col += vec3(0.98, 0.95, 0.88) * top_sheen * albedo.rgb;
	COLOR = vec4(col, albedo.a * alpha_mul);
	vec3 n_base = texture(normal_tex, UV).rgb * 2.0 - 1.0;
	float mx = texture(mix_tex, UV + vec2(0.006, 0.0)).r - m_raw;
	float my = texture(mix_tex, UV + vec2(0.0, 0.006)).r - m_raw;
	n_base = normalize(n_base + vec3(-mx, -my, 0.0) * 1.35 * has_mix);
	vec3 n_cr = texture(crack_norm_tex, UV).rgb * 2.0 - 1.0;
	NORMAL_MAP = normalize(mix(n_base, n_cr, cr * 0.55)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.1;
}

void light() {
	vec3 N = normalize(NORMAL);
	vec3 L = normalize(LIGHT_DIRECTION);
	float ndotl = max(dot(N, L), 0.0);
	vec3 H = normalize(L + vec3(0.0, 0.0, 1.0));
	float spec_m = texture(spec_tex, UV).r;
	float shininess = mix(9.0, 48.0, wet);
	float spec_k = mix(0.06, 0.6, wet) * (1.0 - 0.65 * dull) * spec_m;
	float spec = pow(max(dot(N, H), 0.0), shininess) * spec_k;
	LIGHT = vec4((COLOR.rgb * ndotl + vec3(spec)) * LIGHT_COLOR.rgb * LIGHT_ENERGY, LIGHT_COLOR.a);
}
"""

## The drying canvas after a dead end: the prototype's filter (desaturate, sepia, darker) on what is
## already drawn, plus fine cracks.
const DRY_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float dry : hint_range(0.0, 1.0) = 0.0;
uniform vec2 rect_size = vec2(500.0, 400.0);
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float edge(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	float d1 = 8.0, d2 = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		float d = length(g + h2(i + g) - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return d2 - d1;
}
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(l), 0.7 * dry);
	vec3 sepia = vec3(dot(c, vec3(0.393, 0.769, 0.189)), dot(c, vec3(0.349, 0.686, 0.168)), dot(c, vec3(0.272, 0.534, 0.131)));
	c = mix(c, sepia, 0.18 * dry);
	c = (c - 0.5) * (1.0 - 0.1 * dry) + 0.5;
	c *= 1.0 - 0.26 * dry;
	vec2 p = UV * rect_size / 46.0;
	float crack = 1.0 - smoothstep(0.0, 0.035, edge(p) + 0.02 * sin(p.x * 9.0 + p.y * 7.0));
	c *= 1.0 - crack * 0.55 * smoothstep(0.3, 1.0, dry);
	COLOR = vec4(c, 1.0);
}
"""


static func make_rng(seed: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	return r


## Short loose brush strokes of `colors` over `rect` (angle: NAN for any direction).
static func daubs(ci: CanvasItem, rect: Rect2, colors: Array, n: int, length: float, r: RandomNumberGenerator, angle := NAN) -> void:
	for i in n:
		var p := rect.position + Vector2(r.randf(), r.randf()) * rect.size
		var a := (r.randf() * TAU if is_nan(angle) else angle) + (r.randf() - 0.5) * 0.7
		var l := length * (0.4 + r.randf() * 0.8)
		var c: Color = colors[r.randi() % colors.size()]
		c.a = 0.16 + r.randf() * 0.26
		ci.draw_line(p, p + Vector2.from_angle(a) * l, c, length * 0.14 * (0.5 + r.randf()), true)


## Warp and weft: the threads the solvent runs along.
static func weave(ci: CanvasItem, size: Vector2, r: RandomNumberGenerator, strength := 1.0) -> void:
	var y := 0.0
	while y < size.y:
		ci.draw_line(Vector2(0, y), Vector2(size.x, y + r.randf() - 0.5), Color(0.43, 0.33, 0.2, (0.05 + r.randf() * 0.06) * strength), 1.0)
		y += 2.6
	var x := 0.0
	while x < size.x:
		ci.draw_line(Vector2(x, 0), Vector2(x + r.randf() - 0.5, size.y), Color(1, 0.97, 0.9, (0.04 + r.randf() * 0.06) * strength), 1.0)
		x += 2.6


static func _gradient_rect(ci: CanvasItem, rect: Rect2, top: Color, bottom: Color, diagonal := false) -> void:
	var a := rect.position
	var b := rect.position + Vector2(rect.size.x, 0)
	var c := rect.end
	var d := rect.position + Vector2(0, rect.size.y)
	var cols := PackedColorArray([top, top.lerp(bottom, 0.5) if diagonal else top, bottom, top.lerp(bottom, 0.5) if diagonal else bottom])
	ci.draw_polygon(PackedVector2Array([a, b, c, d]), cols)


static func _branch(ci: CanvasItem, p: Vector2, a: float, length: float, width: float, depth: int, r: RandomNumberGenerator) -> void:
	if depth == 0 or length < 2.0:
		return
	var q := p + Vector2.from_angle(a) * length
	ci.draw_line(p, q, Color(0.13, 0.1, 0.16, 0.85), width, true)
	for i in (2 if r.randf() < 0.6 else 1):
		_branch(ci, q, a + (r.randf() - 0.5) * 1.1, length * (0.62 + r.randf() * 0.15), width * 0.68, depth - 1, r)


static func _arch(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(x, y + h)])
	for i in 25:
		pts.append(Vector2(x + w / 2, y + w / 2) + Vector2.from_angle(PI + PI * i / 24.0) * w / 2)
	pts.append(Vector2(x + w, y + h))
	return pts


## The hidden painting: someone in a room by a window. Never shows a face.
static func draw_scene(ci: CanvasItem, size: Vector2, seed: int) -> void:
	var r := make_rng(seed)
	var w := size.x
	var h := size.y
	var skies := [
		[Color("#202a52"), Color("#5c4f7c"), Color("#d89c70")], # dusk
		[Color("#0f1430"), Color("#26305a"), Color("#4b5a86")], # night
		[Color("#6f86a8"), Color("#c7b7b0"), Color("#efc69a")], # dawn
		[Color("#4d5560"), Color("#7d8288"), Color("#a9a49a")], # overcast
	]
	var sky: Array = skies[r.randi() % skies.size()]
	var left := r.randf() < 0.5 # window on the left, figure on the right
	_gradient_rect(ci, Rect2(Vector2.ZERO, size), Color("#b8a48b"), Color("#5e4c3e"), true)
	daubs(ci, Rect2(Vector2.ZERO, size), [Color("#a89378"), Color("#8e7962"), Color("#c3b096"), Color("#74614f")], int(w * h / 260.0), w * 0.06, r, -0.4)
	# a lamp on the figure's side
	var lamp := Vector2(w * (0.85 if left else 0.12), h * 0.3)
	for i in 10:
		ci.draw_circle(lamp, w * 0.45 * (1.0 - i / 10.0), Color(1, 0.84, 0.58, 0.055))
	# the window
	var ww := w * 0.33
	var wx := w * (0.1 if left else 0.56)
	var wy := h * 0.06
	var wh := h * 0.72
	var arch := _arch(wx, wy, ww, wh)
	var cols := PackedColorArray()
	for p in arch:
		var k := clampf((p.y - wy) / wh, 0.0, 1.0)
		cols.append((sky[0] as Color).lerp(sky[1], k * 2.0) if k < 0.5 else (sky[1] as Color).lerp(sky[2], (k - 0.5) * 2.0))
	ci.draw_polygon(arch, cols)
	daubs(ci, Rect2(wx + ww * 0.08, wy + ww * 0.25, ww * 0.84, wh * 0.7), [sky[0], sky[1], sky[2]], 120, ww * 0.12, r, 0.0)
	ci.draw_circle(Vector2(wx + ww * 0.3, wy + wh * 0.24), ww * 0.06, Color(0.99, 0.95, 0.82, 0.92))
	_branch(ci, Vector2(wx + ww * 0.75, wy + wh), -PI / 2 - 0.25, wh * 0.3, 4.0, 7, r)
	var frame := Color("#2e221b")
	ci.draw_polyline(arch, frame, w * 0.016, true)
	ci.draw_line(Vector2(wx + ww / 2, wy), Vector2(wx + ww / 2, wy + wh), frame, w * 0.009)
	ci.draw_line(Vector2(wx, wy + wh * 0.5), Vector2(wx + ww, wy + wh * 0.5), frame, w * 0.009)
	# the table, and something left on it
	_gradient_rect(ci, Rect2(0, h * 0.8, w, h * 0.2), Color("#4c372a"), Color("#2c1f17"))
	daubs(ci, Rect2(0, h * 0.8, w, h * 0.2), [Color("#5c4233"), Color("#38261e"), Color("#6d4f3b")], 160, w * 0.08, r, 0.0)
	ci.draw_rect(Rect2(0, h * 0.8, w, h * 0.012), Color(1, 0.82, 0.58, 0.3))
	_draw_object(ci, Vector2(w * (0.3 if left else 0.7), h * 0.87), w, h, r.randi() % 4, r)
	# the figure, turned toward the window, lit on that side
	var fx := w * (0.62 if left else 0.38)
	var face := -1.0 if left else 1.0
	var body := PackedVector2Array()
	var head := Vector2(fx, h * 0.35)
	var hr := h * 0.075
	for i in 33:
		body.append(head + Vector2.from_angle(TAU * i / 32.0) * hr)
	var torso := PackedVector2Array([
		Vector2(fx - face * w * 0.01, h * 0.41), Vector2(fx - face * w * 0.08, h * 0.47), Vector2(fx - face * w * 0.15, h * 0.62),
		Vector2(fx - face * w * 0.18, h * 1.0), Vector2(fx + face * w * 0.14, h * 1.0), Vector2(fx + face * w * 0.11, h * 0.62),
		Vector2(fx + face * w * 0.05, h * 0.45), Vector2(fx + face * w * 0.01, h * 0.41)])
	var bun := Vector2(fx - face * h * 0.06, h * 0.31)
	var lit := Vector2(face * h * 0.012, 0)
	# rim light: the shape in light, the dark body laid over it shifted away from the window
	ci.draw_colored_polygon(torso, Color("#e0a978"))
	ci.draw_circle(head, hr, Color("#e0a978"))
	ci.draw_circle(bun, h * 0.045, Color("#e0a978"))
	var dark := Color("#2c2320")
	var shifted := PackedVector2Array()
	for p in torso:
		shifted.append(p - lit)
	ci.draw_colored_polygon(shifted, dark)
	ci.draw_circle(head - lit, hr, dark)
	ci.draw_circle(bun - lit, h * 0.045, dark)
	var body_box := Rect2(fx - w * 0.15, h * 0.48, w * 0.28, h * 0.5)
	for i in 120:
		var p := body_box.position + Vector2(r.randf(), r.randf()) * body_box.size
		if Geometry2D.is_point_in_polygon(p, shifted):
			ci.draw_line(p, p + Vector2.from_angle(1.3 + (r.randf() - 0.5) * 0.6) * w * 0.03, Color(0.23, 0.17, 0.19, 0.3), 2.0, true)
	weave(ci, size, r, 0.5)


static func _draw_object(ci: CanvasItem, at: Vector2, w: float, h: float, kind: int, r: RandomNumberGenerator) -> void:
	var xf := Transform2D(-0.12 + r.randf() * 0.24, at)
	ci.draw_set_transform_matrix(xf)
	match kind:
		0: # a sealed letter
			ci.draw_rect(Rect2(-w * 0.07, -h * 0.045, w * 0.14, h * 0.09), Color("#e6d9bd"))
			ci.draw_polyline(PackedVector2Array([Vector2(-w * 0.07, -h * 0.045), Vector2(0, h * 0.01), Vector2(w * 0.07, -h * 0.045)]), Color(0.47, 0.39, 0.27, 0.6), 1.0)
			ci.draw_circle(Vector2(0, h * 0.008), h * 0.017, Color("#a3301e"))
		1: # a key
			ci.draw_arc(Vector2(-w * 0.04, 0), h * 0.025, 0, TAU, 20, Color("#b89a5a"), 3.0, true)
			ci.draw_line(Vector2(-w * 0.04 + h * 0.025, 0), Vector2(w * 0.05, 0), Color("#b89a5a"), 3.0)
			ci.draw_line(Vector2(w * 0.04, 0), Vector2(w * 0.04, h * 0.02), Color("#b89a5a"), 3.0)
			ci.draw_line(Vector2(w * 0.025, 0), Vector2(w * 0.025, h * 0.015), Color("#b89a5a"), 3.0)
		2: # a cup, still warm
			ci.draw_rect(Rect2(-w * 0.025, -h * 0.05, w * 0.05, h * 0.06), Color("#d9cfbd"))
			ci.draw_arc(Vector2(w * 0.03, -h * 0.025), h * 0.015, -PI / 2, PI / 2, 10, Color("#d9cfbd"), 2.0, true)
			for i in 3:
				ci.draw_line(Vector2(-w * 0.01 + i * w * 0.01, -h * 0.06), Vector2(-w * 0.005 + i * w * 0.01, -h * 0.1), Color(1, 1, 1, 0.15), 1.5, true)
		_: # a closed book with a ribbon
			ci.draw_rect(Rect2(-w * 0.06, -h * 0.035, w * 0.12, h * 0.06), Color("#5a2e2a"))
			ci.draw_rect(Rect2(-w * 0.06, h * 0.018, w * 0.12, h * 0.008), Color("#e3d6b8"))
			ci.draw_line(Vector2(w * 0.02, -h * 0.035), Vector2(w * 0.03, h * 0.05), Color("#a3301e"), 2.0)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## The overpaint: someone's dull grey-umber coat, brushed over the whole picture in broad strokes. It
## hides the painting (2026-12-05 art pass): the picture is seen only where the overpaint comes off.
static func draw_veil(ci: CanvasItem, size: Vector2, seed: int) -> void:
	var r := make_rng(seed + 99)
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color("#857a69"))
	daubs(ci, Rect2(Vector2(-20, -20), size + Vector2(40, 40)), [Color("#7a6f5f"), Color("#918673"), Color("#80766a"), Color("#8c7f68")], int(size.x * size.y / 300.0), size.x * 0.22, r, 0.15)


static func textures() -> Dictionary:
	var dab_albedo: Array[Texture2D] = []
	var dab_normal: Array[Texture2D] = []
	var dab_spec: Array[Texture2D] = []
	var mix_swirl: Array[Texture2D] = []
	var flakes: Array[Texture2D] = []
	for i in 4:
		dab_albedo.append(load("res://assets/textures/dab_%d_albedo.png" % i))
		dab_normal.append(load("res://assets/textures/dab_%d_normal.png" % i))
		dab_spec.append(load("res://assets/textures/dab_%d_spec.png" % i))
		mix_swirl.append(load("res://assets/textures/mix_swirl_%d.png" % i))
		flakes.append(load("res://assets/textures/flake_%d.png" % i))
	var tape := CanvasTexture.new()
	tape.diffuse_texture = load("res://assets/textures/tape_strip_albedo.png")
	tape.normal_texture = load("res://assets/textures/tape_strip_normal.png")
	tape.specular_shininess = 0.15
	return {
		"dab_albedo": dab_albedo,
		"dab_normal": dab_normal,
		"dab_spec": dab_spec,
		"mix_swirl": mix_swirl,
		"crack_mask": load("res://assets/textures/crack_mask.png"),
		"crack_normal": load("res://assets/textures/crack_normal.png"),
		"linen_albedo": load("res://assets/textures/linen_albedo.png"),
		"linen_normal": load("res://assets/textures/linen_normal.png"),
		"tape_tex": tape,
		"flakes": flakes,
		"light_soft": load("res://assets/textures/light_soft.png"),
	}


# ---------- dabs ----------

## One dab's outline for tile `t`: a rounded square, a little uneven, of radius 1 (scale when drawing).
static func dab_shape(seed: int) -> PackedVector2Array:
	var r := make_rng(seed)
	var n := 22
	var pts: Array[Vector2] = []
	for i in n:
		var a := TAU * i / n
		var sq := minf(1.22, pow(1.0 / maxf(absf(cos(a)), absf(sin(a))), 0.8))
		pts.append(Vector2.from_angle(a) * sq * (0.9 + r.randf() * 0.1))
	# smooth corners: quadratic through the midpoints
	var out := PackedVector2Array()
	for i in n:
		var p0 := (pts[(i - 1 + n) % n] + pts[i]) / 2
		var p1 := pts[i]
		var p2 := (pts[i] + pts[(i + 1) % n]) / 2
		for k in 3:
			var s := k / 3.0
			out.append(p0.lerp(p1, s).lerp(p1.lerp(p2, s), s))
	return out


## Strokes of the knife across a dab (relative to radius 1), and the cracks it shows as it lifts.
static func dab_marks(seed: int) -> Dictionary:
	var r := make_rng(seed + 7)
	var ridges := []
	for i in 7:
		var y := -0.75 + 1.5 * r.randf()
		var line := PackedVector2Array()
		for k in 7:
			var x := -0.8 + 1.6 * k / 6.0
			line.append(Vector2(x, y + sin(x * 2.5 + i) * 0.08 + (r.randf() - 0.5) * 0.04))
		ridges.append(line)
	var cracks := []
	for i in 6:
		var line := PackedVector2Array()
		var p := Vector2(r.randf() - 0.5, r.randf() - 0.5)
		var a := r.randf() * TAU
		for k in 5:
			line.append(p)
			a += (r.randf() - 0.5) * 1.2
			p += Vector2.from_angle(a) * 0.28
			p = p.limit_length(0.95)
		cracks.append(line)
	return {"ridges": ridges, "cracks": cracks}


## Draw a dab of `color` (with `second` swirled in for a mixed tile) at `at` with radius `rad`.
static func draw_dab(ci: CanvasItem, at: Vector2, rad: float, shape: PackedVector2Array, marks: Dictionary, color: Color, second: int, alpha: float, wet := 0.0, crack := 0.0, shadow := 1.0, dull := false) -> void:
	if dull:
		color = color.lerp(Color("#6d6458"), 0.45)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var shade_pts := PackedVector2Array()
	for p in shape:
		pts.append(at + p * rad)
		shade_pts.append(at + p * rad * 1.03 + Vector2(0, rad * 0.12 * shadow))
		var k := clampf((p.x + p.y) * 0.5, -1.0, 1.0) # light from the top left
		cols.append(Color(color.lightened(0.22 * maxf(0.0, -k)).darkened(0.32 * maxf(0.0, k)), alpha))
	ci.draw_colored_polygon(shade_pts, Color(0, 0, 0, 0.32 * alpha * shadow))
	ci.draw_polygon(pts, cols)
	if second >= 0: # marbled: streaks of the second pigment through the first
		var c2 := PIGMENTS[second]
		for k in 2: # two broad bands: about half the dab, so the mix reads at a glance
			var off := -0.36 + 0.72 * k
			var line := PackedVector2Array()
			var half := 0.62
			for i in 9:
				var x := -half + 2.0 * half * i / 8.0
				line.append(at + Vector2(x, off + sin(x * 3.2 + k * 1.7) * 0.12).rotated(-0.5) * rad)
			ci.draw_polyline(line, Color(c2.lightened(0.06 * k), alpha), rad * 0.5, true)
	for i in marks.ridges.size():
		var light: bool = i % 2 == 0
		var line := PackedVector2Array()
		for p in marks.ridges[i]:
			line.append(at + p * rad)
		var c := (color.lightened(0.35) if light else color.darkened(0.4))
		ci.draw_polyline(line, Color(c, (0.32 if light else 0.22) * alpha), rad * 0.11, true)
	ci.draw_circle(at + Vector2(-0.42, -0.45) * rad, rad * 0.32, Color(1, 1, 1, 0.08 * alpha))
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_polyline(outline, Color(color.darkened(0.5), 0.5 * alpha), 1.2, true)
	if wet > 0.0:
		ci.draw_line(at + Vector2(-0.6, -0.05) * rad, at + Vector2(-0.05, -0.6) * rad, Color(1, 0.99, 0.94, 0.6 * wet * alpha), rad * 0.16, true)
		ci.draw_line(at + Vector2(-0.15, 0.45) * rad, at + Vector2(0.45, -0.15) * rad, Color(1, 0.99, 0.94, 0.3 * wet * alpha), rad * 0.09, true)
	if crack > 0.0 or dull:
		var ca := (crack if crack > 0.0 else 0.6) * alpha
		for line in marks.cracks:
			var l := PackedVector2Array()
			for p in line:
				l.append(at + p * rad)
			ci.draw_polyline(l, Color(0.08, 0.05, 0.03, 0.9 * ca), 1.3, true)


## Masking tape laid as an X (old tape: grey paper; the player's: fresh cream).
static func draw_tape(ci: CanvasItem, rect: Rect2, fresh: bool) -> void:
	var c := Color("#f1e6c8") if fresh else Color("#9a9384")
	var m := rect.size.x * 0.16
	var wdt := rect.size.x * 0.16
	for diag in [[rect.position + Vector2(m, m), rect.end - Vector2(m, m)], [Vector2(rect.end.x - m, rect.position.y + m), Vector2(rect.position.x + m, rect.end.y - m)]]:
		var a: Vector2 = diag[0]
		var b: Vector2 = diag[1]
		var n := (b - a).normalized().orthogonal() * wdt / 2
		var strip := PackedVector2Array([a + n, b + n, b - n, a - n])
		ci.draw_colored_polygon(strip, Color(c, 0.9))
		ci.draw_polyline(PackedVector2Array([a + n, b + n]), Color(1, 1, 1, 0.25), 1.0)
		ci.draw_polyline(PackedVector2Array([a - n, b - n]), Color(0, 0, 0, 0.25), 1.0)
