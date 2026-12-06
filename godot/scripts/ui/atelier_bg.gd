extends Control
## The page behind the board and the list: a warm bisque light, the same for every chapter (2026-12-07,
## ceramic tiles; the paint theme's dark studio wall is kept at tag overpainted-final).

const Tiles := preload("res://scripts/game/tile_art.gd")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func set_mood(_chapter_id: String) -> void:
	pass


func _draw() -> void:
	if size.x >= 4.0 and size.y >= 4.0:
		Tiles.draw_page(self, size)
