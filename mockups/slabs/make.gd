extends SceneTree
## Two more slabs from the first (godot/art/soul/slab.png): one cracked, one worn. Only the top face's marks differ;
## the outline, the lit edge and the base colour stay, so a mixed board reads as one floor.
##   godot --headless --path godot --script <repo>/mockups/slabs/make.gd        then --import
const BASE := "79848e"
const CUT := "424653"   # a groove: the first slab's own dark
const SHALLOW := "5e6874"
const LIT := "919aa4"   # the lip of a groove

const CRACKED := { # a crack from the back edge to the front one, with a branch to each side
	CUT: [[8, 3], [9, 4], [10, 4], [11, 5], [12, 5], [12, 6], [13, 7], [14, 7], [14, 8], [15, 9], [15, 5], [16, 5], [9, 7]],
	SHALLOW: [[7, 3], [13, 6], [14, 6], [17, 4], [11, 6], [10, 7], [8, 8], [15, 10]],
	LIT: [[9, 3], [10, 5], [11, 4], [13, 5], [12, 7], [13, 8], [15, 8], [15, 6], [16, 6], [9, 8]]}
const WORN := { # flakes broken off the face: two hollows and a few pits
	CUT: [[5, 6], [6, 6], [7, 5], [8, 5], [15, 7], [16, 6], [17, 6], [18, 6], [12, 2]],
	SHALLOW: [[6, 7], [7, 6], [8, 6], [9, 5], [9, 6], [7, 7], [16, 7], [17, 7], [18, 7], [13, 3], [12, 9], [13, 9], [11, 4]],
	LIT: [[8, 7], [9, 7], [10, 6], [7, 8], [6, 8], [17, 8], [16, 8], [18, 8], [13, 10], [12, 10], [14, 3], [19, 6]]}

func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://art/soul/")
	for made in [["slab_2", CRACKED], ["slab_3", WORN]]:
		var im := Image.load_from_file(dir + "slab.png")
		im.convert(Image.FORMAT_RGBA8)
		for p in [[17, 3], [10, 8], [11, 8], [12, 8]]: # the first slab's own scratches
			im.set_pixel(p[0], p[1], Color(BASE))
		for col in made[1]:
			for p in made[1][col]:
				im.set_pixel(p[0], p[1], Color(col))
		im.save_png(dir + made[0] + ".png")
	quit()
