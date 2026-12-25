extends SceneTree
## Puts the renders side by side: rows now / A / B / C, columns colour / greyscale / deuteranopia.
##   ... --script <this file> -- <this folder> <board id>
const DEUTAN := [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.01182, 0.04294, 0.968881]]


func _seen(c: Color, mode: int) -> Color:
	if mode == 0:
		return c
	var l := c.srgb_to_linear()
	if mode == 1:
		var y := 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
		return Color(y, y, y).linear_to_srgb()
	var o := []
	for m in DEUTAN:
		o.append(clampf(m[0] * l.r + m[1] * l.g + m[2] * l.b, 0.0, 1.0))
	return Color(o[0], o[1], o[2]).linear_to_srgb()


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var w := 128
	var h := 94
	var out := Image.create_empty((w + 4) * 3 - 4, (h + 4) * 4 - 4, false, Image.FORMAT_RGB8)
	var r := 0
	for v in ["now", "mark", "shape", "grain"]:
		var im := Image.load_from_file("%s/img/%s-%s.png" % [a[0], v, a[1]])
		for mode in 3:
			for y in h:
				for x in w:
					out.set_pixel((w + 4) * mode + x, (h + 4) * r + y, _seen(im.get_pixel(64 + x, 36 + y), mode))
		r += 1
	out.resize(out.get_width() * 3, out.get_height() * 3, Image.INTERPOLATE_NEAREST)
	out.save_png("%s/img/sheet-%s.png" % [a[0], a[1]])
	quit()
