extends RefCounted
## Screen text in Korean and English (the prototype's prototype/i18n.js wording): Strings.t("key", {n = 1}).
## Kept as a plain table rather than Godot translation files: two languages, a few dozen lines, and
## level names and notes come from the levels file anyway.

static var lang := "ko"


## The language to start in when the player has not chosen one: Korean on a Korean system, else English.
static func system_lang() -> String:
	return "ko" if OS.get_locale_language() == "ko" else "en"

const STR := {
	"ko": {
		"strikes": "타격", "layers_left": "남은 겹", "cleared": "완성",
		"undo": "되돌리기", "restart": "처음부터", "prev": "이전", "next": "다음", "retry": "다시",
		"chapter_label": "{n}장 · {name}",
		"restored": "완성",
		"next_chapter": "다음 장: {name}",
		"dead_end": "이대로는 다 떼어낼 수 없습니다. 모든 판은 풀 수 있습니다 — 실수는 더 앞에 있을지도 모릅니다.",
		"ruined": "깨면 안 되는 타일이 깨졌습니다. 되돌리세요.",
		"stuck": "이대로는 다 떼어낼 수 없습니다. 되돌려 보세요.",
		"keys": "방향키 커서 · Space 두드리기 · Z 되돌리기 · R 처음부터 · H 힌트 · M 소리 · PgUp/PgDn 판 · Esc 목록",
		"keys_pad": "십자키 이동 · A 두드리기 · B 되돌리기 · View 처음부터 · Y 힌트 · LB/RB 판 · Menu 목록",
		"keys_tool": "방향키 커서 · Space 두드리기 · T 도구 · Z 되돌리기 · R 처음부터 · H 힌트 · M 소리 · Esc 목록",
		"keys_pad_tool": "십자키 이동 · A 두드리기 · X 도구 · B 되돌리기 · View 처음부터 · Y 힌트 · Menu 목록",
		"tool_tape": "돌", "tool_palette": "팔레트",
		"hint_tape": "이 칸에 돌을 놓으세요.",
		"hint_palette": "이 칸에 팔레트를 쓰세요.",
		"palette_no": "두 가지 색이 보이는 빈칸에만 팔레트를 쓸 수 있습니다.",
		"hint_lost": "지금 상태로는 풀 수 없습니다. 모든 판은 풀 수 있으니 — 더 앞으로 되돌려 보세요.",
		"hint_too_big": "판이 너무 커서 힌트를 계산할 수 없습니다.",
		"title": "딸깍",
		"title_sub": "빈칸을 두드려 같은 색 타일을 떼어내는 퍼즐",
		"paintings": "판", "back_to_list": "판 목록", "extra": "Extra", "locked": "잠김",
		"unlock_hint": "{name} 판을 풀면 열립니다",
		"chapter_done": "{n}장 「{name}」을(를) 모두 풀었습니다.",
		"lang_button": "English", "sight": "시선 미리 보기", "sound": "소리",
		"select_keys": "방향키·십자키로 고르고 Enter·A로 엽니다 · Esc 메뉴",
		"rec": "● 녹화",
		"menu_play": "플레이", "menu_options": "옵션", "menu_quit": "나가기", "language": "언어",
		"reset": "진행 초기화", "reset_confirm": "한 번 더 누르면 모든 기록이 지워집니다",
		"reset_done": "진행을 초기화했습니다.", "close": "닫기", "to_menu": "메뉴",
		"w_title": "플레이 테스트에 참여해 주셔서 감사합니다",
		"w1": "첫 판부터 순서대로 플레이해 주세요.",
		"w2": "막히면 그만두거나 다음 판으로 넘어가도 괜찮습니다. 그것도 소중한 기록입니다.",
		"w3": "힌트는 되도록 쓰지 말아 주세요.",
		"w4": "다 하셨으면 게임을 닫기만 하면 됩니다. 따로 보내실 것은 없습니다.",
		"w_name_label": "이름 또는 별명",
		"w_name_ph": "예: 민수",
		"w_data": "입력하신 이름과 플레이 기록(어디를 언제 두드렸는지, 되돌리기)이 개발자에게 자동으로 전송됩니다. 그 밖의 개인정보는 수집하지 않습니다.",
		"w_start": "시작하기",
	},
	"en": {
		"strikes": "Strikes", "layers_left": "Layers left", "cleared": "Cleared",
		"undo": "Undo", "restart": "Restart", "prev": "Previous", "next": "Next", "retry": "Retry",
		"chapter_label": "Chapter {n} · {name}",
		"restored": "CLEARED",
		"next_chapter": "Next chapter: {name}",
		"dead_end": "This can no longer be cleared. Every board can be — the mistake may lie further back.",
		"ruined": "A tile that must stay was broken. Undo.",
		"stuck": "This can no longer be cleared. Undo.",
		"keys": "Arrows cursor · Space strike · Z undo · R restart · H hint · M sound · PgUp/PgDn boards · Esc list",
		"keys_pad": "D-pad move · A strike · B undo · View restart · Y hint · LB/RB board · Menu list",
		"keys_tool": "Arrows cursor · Space strike · T tool · Z undo · R restart · H hint · M sound · Esc list",
		"keys_pad_tool": "D-pad move · A strike · X tool · B undo · View restart · Y hint · Menu list",
		"tool_tape": "Stone", "tool_palette": "Palette",
		"hint_tape": "Place a stone on this cell.",
		"hint_palette": "Use the palette on this cell.",
		"palette_no": "The palette needs an empty cell seeing at least two tiles of exactly two colours.",
		"hint_lost": "This can no longer be cleared as it is. Every board can be — undo further back.",
		"hint_too_big": "Position too large to hint.",
		"title": "Clack",
		"title_sub": "Strike an empty cell; matching tiles come off",
		"paintings": "Boards", "back_to_list": "Boards", "extra": "Extra", "locked": "locked",
		"unlock_hint": "Clear {name} to open this",
		"chapter_done": "Chapter {n}, {name}: every board cleared.",
		"lang_button": "한국어", "sight": "Show lines of sight", "sound": "Sound",
		"select_keys": "Arrows or D-pad to choose, Enter or A to open · Esc menu",
		"rec": "● REC",
		"menu_play": "Play", "menu_options": "Options", "menu_quit": "Quit", "language": "Language",
		"reset": "Reset progress", "reset_confirm": "Press again to erase all progress",
		"reset_done": "Progress erased.", "close": "Close", "to_menu": "Menu",
		"w_title": "Thank you for playtesting",
		"w1": "Play the boards in order, starting with the first.",
		"w2": "If you get stuck, it is fine to stop or skip ahead. That is useful too.",
		"w3": "Please avoid hints.",
		"w4": "When you are done, just close the game. Nothing to send.",
		"w_name_label": "Name or nickname",
		"w_name_ph": "e.g. Alex",
		"w_data": "The name you enter and your play (where and when you struck, undos) are sent to the developer automatically. No other personal details are collected.",
		"w_start": "Start",
	},
}


static func t(key: String, args: Dictionary = {}) -> String:
	var s: String = STR[lang].get(key, STR["en"].get(key, key))
	for k in args:
		s = s.replace("{%s}" % k, str(args[k]))
	return s


## A level's or chapter's own text field ("name", "note") in the current language.
static func field(def: Dictionary, key: String) -> String:
	if lang != "en" and def.has(lang) and def[lang].has(key):
		return String(def[lang][key])
	return String(def.get(key, ""))
