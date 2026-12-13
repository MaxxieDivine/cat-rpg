extends RefCounted
## Merges keyboard, gamepad and the touch controls into one move vector, a run
## flag and interact presses. Registers the input actions in code so they live
## in one place. preload() this script.

const ACTIONS := {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"run": [KEY_SHIFT],
	"interact": [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER],
	# Hunting: hold to stalk; pounce shares Interact's keys (game.gd
	# pounces when a mouse is in range, else interacts).
	"crouch": [KEY_C, KEY_CTRL],
	"pounce": [KEY_SPACE, KEY_E],
	# Combat (the combat sandbox): built on these actions, never on keys.
	# special_1 / special_2: Fern's specials (Part D); command_wick comes alive in Part E.
	"swipe": [KEY_J, KEY_SPACE, KEY_ENTER],
	"dodge": [KEY_K, KEY_SHIFT],
	"special_1": [KEY_U],
	"special_2": [KEY_I],
	"command_wick": [KEY_Q, KEY_TAB],
}
const PAD_BUTTONS := {
	"move_left": [JOY_BUTTON_DPAD_LEFT],
	"move_right": [JOY_BUTTON_DPAD_RIGHT],
	"move_up": [JOY_BUTTON_DPAD_UP],
	"move_down": [JOY_BUTTON_DPAD_DOWN],
	"run": [JOY_BUTTON_B],
	"interact": [JOY_BUTTON_A],
	"crouch": [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER],
	"pounce": [JOY_BUTTON_A],
	"swipe": [JOY_BUTTON_X],
	"dodge": [JOY_BUTTON_A],
	"special_1": [JOY_BUTTON_Y],
	"special_2": [JOY_BUTTON_B],
	"command_wick": [JOY_BUTTON_RIGHT_SHOULDER],
}
const PAD_AXES := {
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_up": [JOY_AXIS_LEFT_Y, -1.0],
	"move_down": [JOY_AXIS_LEFT_Y, 1.0],
}


static func ensure_actions() -> void:
	for action: String in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for key: Key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		for b: JoyButton in PAD_BUTTONS.get(action, []):
			var jb := InputEventJoypadButton.new()
			jb.button_index = b
			InputMap.action_add_event(action, jb)
		if PAD_AXES.has(action):
			var ja := InputEventJoypadMotion.new()
			ja.axis = PAD_AXES[action][0]
			ja.axis_value = PAD_AXES[action][1]
			InputMap.action_add_event(action, ja)


## Combat: {"move": Vector2 (length <= 1)}: the touch stick while a thumb is
## on it, else keys / pad. Swipe / dodge are presses (actions or touch
## signals), read by the combat sandbox.
static func read_move(touch) -> Vector2:
	if touch != null and touch.is_visible_in_tree() and touch.stick_vector != Vector2.ZERO:
		return touch.stick_vector
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## Returns {"move": Vector2 (length <= 1), "run": bool, "crouch": bool}.
## The touch stick wins while a thumb is on it. Crouch: held (keys / pad) or
## the touch Crouch toggle.
static func read(touch) -> Dictionary:
	var crouch := Input.is_action_pressed("crouch")
	if touch != null and touch.is_visible_in_tree():
		crouch = crouch or touch.crouch_on
		if touch.stick_vector != Vector2.ZERO:
			return {"move": touch.stick_vector, "run": touch.trot, "crouch": crouch}
	var move := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	return {"move": move, "run": Input.is_action_pressed("run"), "crouch": crouch}
