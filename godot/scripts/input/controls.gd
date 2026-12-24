extends RefCounted
## The game's input actions: keyboard and gamepad bound to the same names (the prototype's pad layout,
## prototype/pad.js). Registered in code so the bindings are readable here; call ensure() once at start.
##
##   cursor_up/down/left/right  D-pad, arrow keys (the left stick is read directly, along the board's lanes)
##   strike    A, Space, Enter        undo      B, Z           restart   Y, R
##   prev_level LB, Page Up           next_level RB, Page Down
##   menu      Menu (Start), Esc: the pause menu (on the title / list: back)
##   list      View (Back), Tab: straight to the list of boards (designer, 2026-12-14)
##   sound     M (also in the settings)    tool  X, T
##   sight     V: lines of sight (also the eye button and the settings)
## No hint button (designer, 2026-12-14): play.hint() stays, nothing on the pad or keys calls it.

const STICK_DEAD := 0.5        ## how far the stick must lean to count as a direction
const REPEAT_DELAY := 0.26     ## a held direction steps again after this...
const REPEAT_EVERY := 0.11     ## ...and then this often

const ACTIONS := {
	"cursor_up": [KEY_UP, JOY_BUTTON_DPAD_UP],
	"cursor_down": [KEY_DOWN, JOY_BUTTON_DPAD_DOWN],
	"cursor_left": [KEY_LEFT, JOY_BUTTON_DPAD_LEFT],
	"cursor_right": [KEY_RIGHT, JOY_BUTTON_DPAD_RIGHT],
	"strike": [KEY_SPACE, KEY_ENTER, JOY_BUTTON_A],
	"undo": [KEY_Z, JOY_BUTTON_B],
	"restart": [KEY_R, JOY_BUTTON_Y],
	"prev_level": [KEY_PAGEUP, JOY_BUTTON_LEFT_SHOULDER],
	"next_level": [KEY_PAGEDOWN, JOY_BUTTON_RIGHT_SHOULDER],
	"menu": [KEY_ESCAPE, JOY_BUTTON_START],
	"list": [KEY_TAB, JOY_BUTTON_BACK],
	"sound": [KEY_M],
	"sight": [KEY_V],
	"tool": [KEY_T, JOY_BUTTON_X],
}

## Godot's own UI actions (buttons, focus moves) come with keys only: add the pad to them, so the
## result card and any menu work with A and the D-pad / left stick.
const UI_PAD := {
	"ui_accept": [JOY_BUTTON_A],
	"ui_up": [JOY_BUTTON_DPAD_UP], "ui_down": [JOY_BUTTON_DPAD_DOWN],
	"ui_left": [JOY_BUTTON_DPAD_LEFT], "ui_right": [JOY_BUTTON_DPAD_RIGHT],
}
const UI_STICK := {"ui_left": [JOY_AXIS_LEFT_X, -1.0], "ui_right": [JOY_AXIS_LEFT_X, 1.0], "ui_up": [JOY_AXIS_LEFT_Y, -1.0], "ui_down": [JOY_AXIS_LEFT_Y, 1.0]}

## Key codes and joypad button indices overlap as numbers; keys are all >= this.
const _KEY_MIN := 32
## A new InputEvent belongs to device 0, so a binding made in code only hears the first pad. Under
## Steam Input the pad Godot sees is often a later device (its virtual pad), and then the buttons
## and D-pad did nothing while the stick (read from every pad) worked. -1 = any pad.
const ALL_PADS := -1


static func ensure() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code in ACTIONS[action]:
			var e: InputEvent
			if code >= _KEY_MIN:
				e = InputEventKey.new()
				e.physical_keycode = code
			else:
				e = InputEventJoypadButton.new()
				e.button_index = code
				e.device = ALL_PADS
			InputMap.action_add_event(action, e)
	for action in UI_PAD:
		for index in UI_PAD[action]:
			var e := InputEventJoypadButton.new()
			e.button_index = index
			e.device = ALL_PADS
			if not InputMap.action_has_event(action, e):
				InputMap.action_add_event(action, e)
	for action in UI_STICK:
		var e := InputEventJoypadMotion.new()
		e.device = ALL_PADS
		e.axis = UI_STICK[action][0]
		e.axis_value = UI_STICK[action][1]
		if not InputMap.action_has_event(action, e):
			InputMap.action_add_event(action, e)


## The board's four lanes (the rows and columns the lightning runs along) as they lie on the diamond
## (2:1 isometric) screen: grid step -> screen direction. The D-pad keeps the grid's own steps
## (up = the up-right lane, right = down-right, down = down-left, left = up-left, as isometric tactics
## games do); the stick follows the lanes as drawn (designer, 2026-12-13).
const LANES := {
	Vector2i(1, 0): Vector2(2, 1), Vector2i(-1, 0): Vector2(-2, -1),
	Vector2i(0, 1): Vector2(-2, 1), Vector2i(0, -1): Vector2(2, -1),
}
const STICK_KEEP := 15.0       ## degrees: a held lane is kept until another one is this much closer (no flicker)
const STICK_STRAIGHT := 12.0   ## degrees: a fresh push this close to straight up/right/down/left is read as the D-pad


## The direction held now, in grid steps: D-pad / arrows first, else the left stick of any pad.
## prev is the direction held last frame (for the stick's hysteresis). Vector2i.ZERO if none.
static func held_direction(prev := Vector2i.ZERO) -> Vector2i:
	var d := Vector2i(
		int(Input.is_action_pressed("cursor_right")) - int(Input.is_action_pressed("cursor_left")),
		int(Input.is_action_pressed("cursor_down")) - int(Input.is_action_pressed("cursor_up")))
	if d != Vector2i.ZERO:
		return Vector2i(d.x, 0) if d.x != 0 else Vector2i(0, d.y)
	for pad in Input.get_connected_joypads():
		var s := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if s.length() > STICK_DEAD:
			return stick_lane(s, prev)
	return Vector2i.ZERO


## The lane a stick push (screen x right, y down) points along, as a grid step.
static func stick_lane(s: Vector2, prev := Vector2i.ZERO) -> Vector2i:
	var n := s.normalized()
	if not LANES.has(prev):
		# a fresh push straight along an axis: the same step as that D-pad direction
		var deg := rad_to_deg(atan2(n.y, n.x))
		var axis := roundf(deg / 90.0)
		if absf(deg - axis * 90.0) < STICK_STRAIGHT:
			return [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)][posmod(int(axis), 4)]
	var best := Vector2i.ZERO
	var best_dot := -2.0
	for step in LANES:
		var dot: float = n.dot(LANES[step].normalized())
		if dot > best_dot:
			best_dot = dot
			best = step
	if LANES.has(prev) and rad_to_deg(acos(clampf(n.dot(LANES[prev].normalized()), -1.0, 1.0))) < rad_to_deg(acos(clampf(best_dot, -1.0, 1.0))) + STICK_KEEP:
		return prev
	return best
