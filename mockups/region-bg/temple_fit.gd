extends SceneTree
## The temple was painted with its platform too low and too flat for the board: this makes it as round as the board's
## angle has it (twice as wide as tall) and lifts it to the board. temple.png -> temple_fit.png
##   godot --headless --path godot --script <repo>/mockups/region-bg/temple_fit.gd
const OLD := Vector2(128, 107)
const OLD_R := Vector2(85, 27)
const NEW := Vector2(128, 92)
const NEW_R := Vector2(92, 46)
const EDGE := 5 # the platform's side, art pixels

func _initialize() -> void:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var im := Image.load_from_file(dir.path_join("temple.png"))
	im.convert(Image.FORMAT_RGB8)
	var out: Image = im.duplicate()
	var water := im.get_pixel(18, 128)
	var light := im.get_pixel(128, 143)
	for y in 160:
		for x in 256:
			var o := absf(x - OLD.x) / (OLD_R.x + 1)
			var in_old := o < 1.0 and y > OLD.y - (OLD_R.y + 1) * sqrt(1 - o * o) and y < OLD.y + (OLD_R.y + 1) * sqrt(1 - o * o) + EDGE
			if in_old:
				out.set_pixel(x, y, light if posmod(y, 4) == 0 and posmod(x + y * 7, 29) < 11 else water)
			var n := absf(x - NEW.x) / NEW_R.x
			if n >= 1.0:
				continue
			var half := NEW_R.y * sqrt(1 - n * n)
			if y < NEW.y - half or y > NEW.y + half + EDGE:
				continue
			var sx := roundi(OLD.x + (x - NEW.x) * (OLD_R.x - 1) / NEW_R.x)
			var old_half := OLD_R.y * sqrt(maxf(0.0, 1 - pow((sx - OLD.x) / OLD_R.x, 2)))
			var sy := OLD.y + (y - NEW.y) * old_half / maxf(half, 0.5) if y <= NEW.y + half else OLD.y + old_half + (y - NEW.y - half)
			out.set_pixel(x, y, im.get_pixel(sx, clampi(roundi(sy), 0, 159)))
	out.save_png(dir.path_join("temple_fit.png"))
	quit()
