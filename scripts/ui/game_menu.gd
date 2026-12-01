class_name GameMenu
extends CanvasLayer
## Esc menu. Pauses the game while open. Leaving always saves first, so
## quitting can't be used to undo anything (roguelike rules).

signal save_requested
signal leave_requested(to_desktop: bool)

var _status: Label


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var box := MenuKit.screen(self, Color(0, 0, 0, 0.55), 12)
	MenuKit.label(box, "Game Menu", 30, HORIZONTAL_ALIGNMENT_CENTER)
	MenuKit.button(box, "Resume", close)
	MenuKit.button(box, "Save", save_requested.emit)
	MenuKit.button(box, "Settings", func() -> void: SettingsMenu.open(self))
	MenuKit.button(box, "Save and Return to Title", leave_requested.emit.bind(false))
	MenuKit.button(box, "Save and Quit", leave_requested.emit.bind(true))
	_status = MenuKit.label(box, "", 15, HORIZONTAL_ALIGNMENT_CENTER, MenuKit.GOLD)


func open() -> void:
	_status.text = ""
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	get_tree().paused = false


func show_status(text: String) -> void:
	_status.text = text


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel"):
		close()
		get_viewport().set_input_as_handled()
