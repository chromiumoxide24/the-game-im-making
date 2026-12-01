class_name CharacterCreation
extends CanvasLayer
## Name entry and class selection. Emits `created` once both are valid (the
## caller saves the character and frees this screen), or `cancelled` on Back.

signal created(character_name: String, cls: StringName)
signal cancelled

const CARD_SIZE := Vector2(250, 230)

var _name_edit: LineEdit
var _name_error: Label
var _begin: Button
var _selected: StringName = ClassBook.DEFAULT


func _ready() -> void:
	layer = 10
	var box := MenuKit.screen(self, MenuKit.BACKDROP)

	MenuKit.label(box, "Create your character", 34, HORIZONTAL_ALIGNMENT_CENTER)

	MenuKit.label(box, "Name", 16, HORIZONTAL_ALIGNMENT_LEFT)
	_name_edit = LineEdit.new()
	_name_edit.max_length = SaveGame.NAME_MAX
	_name_edit.placeholder_text = "Your name"
	_name_edit.custom_minimum_size = Vector2(320, 40)
	_name_edit.add_theme_font_size_override("font_size", 20)
	_name_edit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_name_edit.text_changed.connect(_refresh.unbind(1))
	_name_edit.text_submitted.connect(_try_begin.unbind(1))
	box.add_child(_name_edit)
	_name_error = MenuKit.label(box, "", 14, HORIZONTAL_ALIGNMENT_LEFT)
	_name_error.add_theme_color_override("font_color", Color(1, 0.45, 0.4))

	MenuKit.label(box, "Class", 16, HORIZONTAL_ALIGNMENT_LEFT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var group := ButtonGroup.new()
	for id in ClassBook.IDS:
		row.add_child(_make_card(id, group))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	MenuKit.button(buttons, "Back", cancelled.emit, 160)
	_begin = MenuKit.button(buttons, "Begin", _try_begin, 200)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_name_edit.grab_focus.call_deferred()
	_refresh()


func _make_card(id: StringName, group: ButtonGroup) -> Button:
	var info: Dictionary = ClassBook.INFO[id]
	var card := Button.new()
	card.toggle_mode = true
	card.button_group = group
	card.button_pressed = id == _selected
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_NONE
	var chosen := StyleBoxFlat.new()  # Selected card: lighter fill, gold border.
	chosen.bg_color = Color(0.2, 0.17, 0.12)
	chosen.set_border_width_all(2)
	chosen.border_color = Color(0.95, 0.75, 0.4)
	card.add_theme_stylebox_override("pressed", chosen)
	card.add_theme_stylebox_override("hover_pressed", chosen)
	card.toggled.connect(func(on: bool) -> void:
		if on:
			_selected = id)

	var inner := VBoxContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 12
	inner.offset_right = -12
	inner.offset_top = 10
	inner.offset_bottom = -10
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 8)
	card.add_child(inner)
	MenuKit.label(inner, info["name"], 22, HORIZONTAL_ALIGNMENT_LEFT)
	var role := MenuKit.label(inner, info["role"], 13, HORIZONTAL_ALIGNMENT_LEFT)
	role.add_theme_color_override("font_color", MenuKit.GOLD)
	var blurb := MenuKit.label(inner, info["blurb"], 13, HORIZONTAL_ALIGNMENT_LEFT)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return card


func _refresh() -> void:
	var problem := SaveGame.validate_name(_name_edit.text.strip_edges())
	_begin.disabled = problem != ""
	# Only nag once something has been typed.
	_name_error.text = problem if _name_edit.text != "" else ""


func _try_begin() -> void:
	var character_name := _name_edit.text.strip_edges()
	if SaveGame.validate_name(character_name) == "":
		created.emit(character_name, _selected)

