extends RefCounted
## Curated mapping from Demo Chapter 1–5 level IDs to master paintings and
## aspect-preserving focal crops. Unmapped levels (Chapters 6–10) fall back to Art.draw_scene.

const ENTRIES := {
	# Chapter 1 · 용제 (어린 시절: 함께 있던 평범한 날). OpenAI paintings drawn against art/reference/sheet.png
	# (2026-12-05). Fragments show at most a sliver of the scarf's red; the whole paintings at the chapter's end show the hidden person.
	"p-01":      {"path": "res://assets/paintings/ch1_window.png",    "crop": Rect2(0.30, 0.25, 0.50, 0.70)}, # the painter at the table
	"p-02":      {"path": "res://assets/paintings/ch1_courtyard.png", "crop": Rect2(0.42, 0.00, 0.40, 0.55)}, # the arched window from outside
	"p-alone":   {"path": "res://assets/paintings/ch1_window.png",    "crop": Rect2(0.62, 0.00, 0.38, 0.75)}, # the empty stairs
	"p-03":      {"path": "res://assets/paintings/ch1_courtyard.png", "crop": Rect2(0.62, 0.30, 0.38, 0.70)}, # the painter with the basket
	"p-pair":    {"path": "res://assets/paintings/ch1_window.png",    "crop": Rect2(0.22, 0.40, 0.36, 0.40)}, # the two cups
	"p-05":      {"path": "res://assets/paintings/ch1_courtyard.png", "crop": Rect2(0.00, 0.00, 1.00, 1.00)},
	"p-06":      {"path": "res://assets/paintings/ch1_window.png",    "crop": Rect2(0.00, 0.00, 1.00, 1.00)},

	# Chapter 2 · 방패 (자라는 시절: 사람이 사물 뒤에, 문 너머에). OpenAI, against the reference sheet (2026-12-05).
	# As in chapter 1, the fragments leave the hidden person out; the whole paintings show them half hidden.
	"p-order":   {"path": "res://assets/paintings/ch2_doorway.png",   "crop": Rect2(0.15, 0.00, 0.45, 0.90)}, # the painter at the easel
	"p-reach":   {"path": "res://assets/paintings/ch2_doorway.png",   "crop": Rect2(0.00, 0.40, 0.36, 0.60)}, # brushes and the two cups
	"p-apart":   {"path": "res://assets/paintings/ch2_kitchen.png",   "crop": Rect2(0.15, 0.55, 0.45, 0.45)}, # the table: cups and the book
	"p-08":      {"path": "res://assets/paintings/ch2_doorway.png",   "crop": Rect2(0.00, 0.00, 1.00, 1.00)},
	"p-hold":    {"path": "res://assets/paintings/ch2_kitchen.png",   "crop": Rect2(0.00, 0.00, 1.00, 1.00)},

	# Chapter 3 · 두 겹 (위험의 시작: 반쯤 닫힌 커튼, 잔 하나). OpenAI, against the reference sheet, passed with
	# --dim 0.35 --red 0.4 (2026-12-05; 0.6 made the reveal holes murky in the game): darker, and the scarf's red only faint from here on.
	"p-twice":   {"path": "res://assets/paintings/ch3_curtain.png",   "crop": Rect2(0.10, 0.00, 0.45, 0.80)}, # the hand on the curtain
	"p-count":   {"path": "res://assets/paintings/ch3_curtain.png",   "crop": Rect2(0.00, 0.50, 0.35, 0.50)}, # the one cup
	"p-thin":    {"path": "res://assets/paintings/ch3_stairwell.png", "crop": Rect2(0.70, 0.40, 0.30, 0.60)}, # the cracked frame
	"p-09":      {"path": "res://assets/paintings/ch3_curtain.png",   "crop": Rect2(0.00, 0.00, 1.00, 1.00)},
	"p-10":      {"path": "res://assets/paintings/ch3_stairwell.png", "crop": Rect2(0.00, 0.00, 1.00, 1.00)},

	# Chapter 4 · 밑칠 (처음부터 숨겨 그린 그림: 외투 아래 목도리와 열쇠)
	"p-under":   {"path": "res://assets/paintings/ch4_coatstand.png", "crop": Rect2(0.32, 0.12, 0.50, 0.76)},
	"p-onemore": {"path": "res://assets/paintings/ch4_coatstand.png", "crop": Rect2(0.52, 0.44, 0.46, 0.52)},
	"p-peel":    {"path": "res://assets/paintings/ch4_alcove.png",    "crop": Rect2(0.08, 0.14, 0.48, 0.74)},
	"p-turn":    {"path": "res://assets/paintings/ch4_coatstand.png", "crop": Rect2(0.00, 0.00, 1.00, 1.00)},
	"p-toosoon": {"path": "res://assets/paintings/ch4_alcove.png",    "crop": Rect2(0.00, 0.00, 1.00, 1.00)},

	# Chapter 5 · 혼색 (함께 버틴 시간과 데모 결말: 봉인된 편지)
	"p-mix1":     {"path": "res://assets/paintings/ch5_lamp.png",     "crop": Rect2(0.28, 0.42, 0.48, 0.54)},
	"p-mix2":     {"path": "res://assets/paintings/ch5_letter.png",   "crop": Rect2(0.08, 0.36, 0.56, 0.62)},
	"p-mix3":     {"path": "res://assets/paintings/ch5_lamp.png",     "crop": Rect2(0.14, 0.42, 0.70, 0.58)},
	"p-mix4":     {"path": "res://assets/paintings/ch5_letter.png",   "crop": Rect2(0.38, 0.24, 0.58, 0.66)},
	"p-mix5":     {"path": "res://assets/paintings/ch5_lamp.png",     "crop": Rect2(0.22, 0.40, 0.58, 0.58)},
	"p-mixbelow": {"path": "res://assets/paintings/ch5_letter.png",   "crop": Rect2(0.00, 0.00, 1.00, 1.00)},
}


static func get_entry(level_id: String) -> Dictionary:
	return ENTRIES.get(level_id, {})


static func load_texture(level_id: String) -> Texture2D:
	var e := get_entry(level_id)
	if e.is_empty():
		return null
	var path: String = e.path
	if not ResourceLoader.exists(path):
		return null
	return load(path)


## Aspect-preserving source rectangle inside `tex_size` centered on normalized `crop`.
static func source_rect(tex_size: Vector2, target_size: Vector2, crop: Rect2) -> Rect2:
	var region := Rect2(crop.position * tex_size, crop.size * tex_size)
	var target_aspect := target_size.x / maxf(target_size.y, 1.0)
	var reg_aspect := region.size.x / maxf(region.size.y, 1.0)
	var w := region.size.x
	var h := region.size.y
	if reg_aspect > target_aspect:
		w = h * target_aspect
	else:
		h = w / target_aspect
	var center := region.get_center()
	var pos := center - Vector2(w, h) * 0.5
	pos.x = clampf(pos.x, 0.0, maxf(0.0, tex_size.x - w))
	pos.y = clampf(pos.y, 0.0, maxf(0.0, tex_size.y - h))
	return Rect2(pos, Vector2(minf(w, tex_size.x), minf(h, tex_size.y)))
