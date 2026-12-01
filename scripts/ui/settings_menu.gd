class_name SettingsMenu
extends CanvasLayer
## Tabbed options screen (Audio, Video, Controls, Interface, Gameplay),
## opened from the title screen and the game menu. Every change applies at
## once; the file is written when the menu closes. Rebinding: click a key, then press the new one (Esc
## cancels); taking a key another action uses swaps the two.

signal closed

const SECTIONS := ["audio", "video", "controls", "interface", "gameplay"]
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1440), Vector2i(3840, 2160)]
const FPS_CAPS: Array[int] = [0, 30, 60, 120, 144, 165, 240]

var _tabs: TabContainer
var _rebinding := ""          ## Action waiting for a key, or "".
var _bind_buttons := {}       ## action -> Button


## Opens a settings screen over `parent`; returns it so callers can await `closed`.
static func open(parent: Node) -> SettingsMenu:
	var menu := SettingsMenu.new()
	parent.add_child(menu)
	return menu


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS  # Works while the game is paused.
	var box := MenuKit.screen(self, Color(0.04, 0.035, 0.035, 0.96), 14)
	MenuKit.label(box, "Settings", 32, HORIZONTAL_ALIGNMENT_CENTER)
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(720, 520)
	box.add_child(_tabs)
	_build_tabs()

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	MenuKit.button(buttons, "Reset This Tab", _reset_tab, 200)
	MenuKit.button(buttons, "Close", _close, 200)


func _build_tabs() -> void:
	var current := _tabs.current_tab
	for child in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	_bind_buttons.clear()
	_tabs.add_child(_audio_tab())
	_tabs.add_child(_video_tab())
	_tabs.add_child(_controls_tab())
	_tabs.add_child(_interface_tab())
	_tabs.add_child(_gameplay_tab())
	if current >= 0:
		_tabs.current_tab = current


# --- Tabs ----------------------------------------------------------------------

func _audio_tab() -> Control:
	var rows := _page("Audio")
	_slider(rows, "Master Volume", "audio", "master", 0.0, 1.0, 0.05, _percent)
	_slider(rows, "Effects", "audio", "effects", 0.0, 1.0, 0.05, _percent)
	_slider(rows, "Music", "audio", "music", 0.0, 1.0, 0.05, _percent)
	_slider(rows, "Ambience", "audio", "ambience", 0.0, 1.0, 0.05, _percent)
	_toggle(rows, "Mute when the window is in the background", "audio", "mute_unfocused")
	_note(rows, "Music and ambience have no sounds yet; the sliders are ready for them.")
	return rows.get_parent().get_parent()


func _video_tab() -> Control:
	var rows := _page("Video")
	var embedded := Engine.is_embedded_in_editor()
	var mode := _choice(rows, "Window Mode", "video", "window_mode",
		["Windowed", "Fullscreen (borderless)", "Fullscreen (exclusive)"])
	var res_names: Array[String] = []
	var res_values: Array = []
	var screen := DisplayServer.screen_get_size()
	for r in RESOLUTIONS:
		if r.x <= screen.x and r.y <= screen.y:
			res_names.append("%d x %d" % [r.x, r.y])
			res_values.append(r)
	var res := _choice(rows, "Resolution (windowed)", "video", "resolution", res_names, res_values)
	var vsync := _toggle(rows, "VSync", "video", "vsync")
	if embedded:
		for c: Control in [mode, res, vsync]:
			c.set("disabled", true)
		_note(rows, "Window mode, resolution and VSync apply when the game runs outside the editor.")
	var fps_names: Array[String] = []
	for f in FPS_CAPS:
		fps_names.append("Unlimited" if f == 0 else str(f))
	_choice(rows, "FPS Cap", "video", "fps_cap", fps_names, FPS_CAPS)
	_slider(rows, "Render Scale", "video", "render_scale", 0.5, 1.0, 0.05, _percent)
	_choice(rows, "Shadow Quality", "video", "shadows", ["Low", "Medium", "High"])
	_slider(rows, "Field of View", "video", "fov", 60.0, 100.0, 1.0, func(v: float) -> String: return "%d°" % v)
	_slider(rows, "Brightness", "video", "brightness", 0.7, 1.3, 0.05, _percent)
	return rows.get_parent().get_parent()


func _controls_tab() -> Control:
	var rows := _page("Controls")
	_slider(rows, "Mouse Sensitivity", "controls", "mouse_sensitivity", 0.25, 2.0, 0.05,
		func(v: float) -> String: return "%.2fx" % v)
	_toggle(rows, "Invert Mouse Y", "controls", "invert_y")
	_slider(rows, "Max Camera Distance", "controls", "max_zoom", 10.0, 40.0, 1.0,
		func(v: float) -> String: return "%d m" % v)
	_heading(rows, "Key Bindings")
	for action: String in InputSetup.NAMES:
		var row := _row(rows, InputSetup.NAMES[action])
		var button := Button.new()
		button.custom_minimum_size = Vector2(180, 32)
		button.focus_mode = Control.FOCUS_NONE
		button.text = InputSetup.key_label(action)
		button.pressed.connect(_begin_rebind.bind(action))
		row.add_child(button)
		_bind_buttons[action] = button
	return rows.get_parent().get_parent()


func _interface_tab() -> Control:
	var rows := _page("Interface")
	# Applied on release: rescaling mid-drag would move the slider out from under the cursor.
	_slider(rows, "UI Scale", "interface", "ui_scale", 0.75, 1.5, 0.05, _percent, false)
	_toggle(rows, "Floating Combat Text", "interface", "combat_text")
	_toggle(rows, "Enemy Nameplates", "interface", "nameplates")
	_slider(rows, "Nameplate Distance", "interface", "nameplate_distance", 15.0, 60.0, 1.0,
		func(v: float) -> String: return "%d m" % v)
	_toggle(rows, "Key Help Overlay", "interface", "key_help")
	return rows.get_parent().get_parent()


func _gameplay_tab() -> Control:
	var rows := _page("Gameplay")
	_toggle(rows, "Auto Loot (right-click takes everything)", "gameplay", "auto_loot")
	_slider(rows, "Spell Queue Window", "gameplay", "spell_queue", 0.0, 0.5, 0.05,
		func(v: float) -> String: return "%d ms" % roundi(v * 1000.0))
	_note(rows, "Ability presses this close to ready fire automatically.")
	return rows.get_parent().get_parent()


# --- Rebinding --------------------------------------------------------------------

func _begin_rebind(action: String) -> void:
	_rebinding = action
	_bind_buttons[action].text = "Press a key..."


## Captures the next key before anything else sees it.
func _input(event: InputEvent) -> void:
	if _rebinding == "":
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	get_viewport().set_input_as_handled()
	var action := _rebinding
	_rebinding = ""
	if key.physical_keycode == KEY_ESCAPE and action != "cancel":
		_bind_buttons[action].text = InputSetup.key_label(action)
		return
	var bindings: Dictionary = Settings.value("controls", "bindings").duplicate()
	var old := InputSetup.primary_code(action)
	for other: String in InputSetup.NAMES:
		if other != action and InputSetup.primary_code(other) == key.physical_keycode:
			bindings[other] = old  # Swap, so no action is ever left unbound.
	bindings[action] = key.physical_keycode
	Settings.set_value("controls", "bindings", bindings, get_tree())
	for a: String in _bind_buttons:
		_bind_buttons[a].text = InputSetup.key_label(a)


func _unhandled_input(event: InputEvent) -> void:
	if _rebinding == "" and event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		_close()


# --- Builders ------------------------------------------------------------------------

## A scrolling page named `title`; returns the VBox to add rows to.
func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	scroll.add_child(margin)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	margin.add_child(rows)
	return rows


func _row(rows: VBoxContainer, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	rows.add_child(row)
	var label := MenuKit.label(row, text, 16)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row


func _heading(rows: VBoxContainer, text: String) -> void:
	MenuKit.label(rows, text, 18, HORIZONTAL_ALIGNMENT_LEFT, MenuKit.GOLD)


func _note(rows: VBoxContainer, text: String) -> void:
	var l := MenuKit.label(rows, text, 13, HORIZONTAL_ALIGNMENT_LEFT, MenuKit.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## `live` false: the value is only applied when the drag ends.
func _slider(rows: VBoxContainer, text: String, section: String, key: String,
		lo: float, hi: float, step: float, fmt: Callable, live := true) -> HSlider:
	var row := _row(rows, text)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.custom_minimum_size = Vector2(240, 24)
	slider.focus_mode = Control.FOCUS_NONE
	slider.value = Settings.value(section, key)
	var shown := MenuKit.label(row, fmt.call(slider.value), 15, HORIZONTAL_ALIGNMENT_RIGHT)
	shown.custom_minimum_size.x = 70
	row.add_child(slider)
	row.move_child(shown, -1)
	slider.value_changed.connect(func(v: float) -> void:
		shown.text = fmt.call(v)
		if live or not slider.get_meta(&"dragging", false):  # Clicks still apply at once.
			Settings.set_value(section, key, v, get_tree()))
	if not live:
		slider.drag_started.connect(func() -> void: slider.set_meta(&"dragging", true))
		slider.drag_ended.connect(func(_changed: bool) -> void:
			slider.set_meta(&"dragging", false)
			Settings.set_value(section, key, slider.value, get_tree()))
	return slider


func _toggle(rows: VBoxContainer, text: String, section: String, key: String) -> CheckButton:
	var row := _row(rows, text)
	var check := CheckButton.new()
	check.focus_mode = Control.FOCUS_NONE
	check.button_pressed = Settings.value(section, key)
	check.toggled.connect(func(on: bool) -> void: Settings.set_value(section, key, on, get_tree()))
	row.add_child(check)
	return check


## A dropdown. Without `values` the stored value is the option's index.
func _choice(rows: VBoxContainer, text: String, section: String, key: String,
		names: Array[String], values: Array = []) -> OptionButton:
	var row := _row(rows, text)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(240, 32)
	option.focus_mode = Control.FOCUS_NONE
	for n in names:
		option.add_item(n)
	var current: Variant = Settings.value(section, key)
	option.selected = maxi(values.find(current) if not values.is_empty() else int(current), 0)
	option.item_selected.connect(func(i: int) -> void:
		Settings.set_value(section, key, values[i] if not values.is_empty() else i, get_tree()))
	row.add_child(option)
	return option


static func _percent(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


func _reset_tab() -> void:
	Settings.reset_section(SECTIONS[_tabs.current_tab], get_tree())
	_build_tabs()


func _close() -> void:
	closed.emit()
	queue_free()


func _exit_tree() -> void:
	Settings.save()  # Also covers quitting with the menu open.
