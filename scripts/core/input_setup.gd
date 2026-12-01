class_name InputSetup
extends RefCounted
## Default key bindings, registered at startup. Players rebind one key per
## action in the settings menu; those overrides (Settings "controls/bindings")
## replace the defaults via apply_overrides().

const BINDINGS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"turn_left": [KEY_A, KEY_LEFT],
	"turn_right": [KEY_D, KEY_RIGHT],
	"strafe_left": [KEY_Q],
	"strafe_right": [KEY_E],
	"jump": [KEY_SPACE],
	"autorun": [KEY_NUMLOCK, KEY_R],
	"target_next": [KEY_TAB],
	"cancel": [KEY_ESCAPE],
	"interact": [KEY_F],
	"character_sheet": [KEY_C],
	"bags": [KEY_B],
	"talents": [KEY_N],
	"ability_1": [KEY_1],
	"ability_2": [KEY_2],
	"ability_3": [KEY_3],
	"ability_4": [KEY_4],
	"ability_5": [KEY_5],
	"ability_6": [KEY_6],
	"ability_7": [KEY_7],
	"ability_8": [KEY_8],
	"ability_9": [KEY_9],
	"ability_10": [KEY_0],
}


## Display names, in the order the settings menu lists them.
const NAMES := {
	"move_forward": "Move Forward", "move_back": "Move Back", "turn_left": "Turn Left",
	"turn_right": "Turn Right", "strafe_left": "Strafe Left", "strafe_right": "Strafe Right",
	"jump": "Jump", "autorun": "Autorun", "target_next": "Target Nearest Enemy",
	"cancel": "Cancel / Game Menu", "interact": "Interact", "character_sheet": "Character",
	"bags": "Bags", "talents": "Talents",
	"ability_1": "Action Button 1", "ability_2": "Action Button 2", "ability_3": "Action Button 3",
	"ability_4": "Action Button 4", "ability_5": "Action Button 5", "ability_6": "Action Button 6",
	"ability_7": "Action Button 7", "ability_8": "Action Button 8", "ability_9": "Action Button 9",
	"ability_10": "Action Button 10",
}


static func register() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		_set_keys(action, BINDINGS[action])


## Rebinds from Settings: {action: physical keycode} replaces that action's
## default keys with the one chosen; every other action gets its defaults back.
static func apply_overrides(overrides: Dictionary) -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			_set_keys(action, [overrides[action]] if overrides.has(action) else BINDINGS[action])


## The physical keycode an action is bound to first (what the menu shows).
static func primary_code(action: String) -> Key:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return (ev as InputEventKey).physical_keycode
	return KEY_NONE


## Key name for on-screen hints, in the player's keyboard layout.
static func key_label(action: String) -> String:
	return code_label(primary_code(action))


static func code_label(code: Key) -> String:
	if code == KEY_NONE:
		return "-"
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(code))


static func _set_keys(action: String, codes: Array) -> void:
	InputMap.action_erase_events(action)
	for code: Key in codes:
		var ev := InputEventKey.new()
		ev.physical_keycode = code  # Physical so WASD stays put on non-QWERTY layouts.
		InputMap.action_add_event(action, ev)
