class_name TitleScreen
extends CanvasLayer
## Save slot selection: continue a character, start a new one in an empty
## slot, or delete one (with confirmation).

signal continue_requested(slot: int, data: Dictionary)
signal new_requested(slot: int)

const CARD_SIZE := Vector2(320, 300)

var _cards: HBoxContainer
var _confirm: ConfirmationDialog
var _pending_delete := -1


func _ready() -> void:
	layer = 10
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var box := MenuKit.screen(self, MenuKit.BACKDROP, 28)
	MenuKit.label(box, "Game Thing 2", 44, HORIZONTAL_ALIGNMENT_CENTER)
	MenuKit.label(box, "Choose a character", 18, HORIZONTAL_ALIGNMENT_CENTER, MenuKit.DIM)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 24)
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_cards)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 16)
	box.add_child(bottom)
	MenuKit.button(bottom, "Settings", func() -> void: SettingsMenu.open(self), 160)
	MenuKit.button(bottom, "Quit", get_tree().quit, 160)

	_confirm = ConfirmationDialog.new()
	_confirm.ok_button_text = "Delete"
	_confirm.confirmed.connect(func() -> void:
		SaveGame.delete(_pending_delete)
		_rebuild())
	add_child(_confirm)
	_rebuild()


func _rebuild() -> void:
	for child in _cards.get_children():
		child.queue_free()
	for slot in SaveGame.SLOTS:
		_cards.add_child(_card(slot))


func _card(slot: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.add_theme_stylebox_override("panel", CharacterSheet.style(Color(0.1, 0.09, 0.08), Color(0.45, 0.4, 0.33), 1))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	MenuKit.label(box, "Slot %d" % (slot + 1), 14, HORIZONTAL_ALIGNMENT_LEFT, MenuKit.DIM)

	var data := SaveGame.read(slot)
	var spacer := Control.new()
	if not data.is_empty():
		MenuKit.label(box, data["name"], 28)
		MenuKit.label(box, "Level %d %s" % [int(data.get("level", 1)), ClassBook.INFO[data["class"]]["name"]], 16,
			HORIZONTAL_ALIGNMENT_LEFT, MenuKit.GOLD)
		MenuKit.label(box, str(data.get("location", "")), 15)
		MenuKit.label(box, "$%d" % int(data.get("money", 0)), 15, HORIZONTAL_ALIGNMENT_LEFT, Color(1.0, 0.85, 0.3))
		MenuKit.label(box, "Saved %s" % MenuKit.local_time(int(data.get("saved_at", 0))), 13,
			HORIZONTAL_ALIGNMENT_LEFT, MenuKit.DIM)
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(spacer)
		MenuKit.button(box, "Continue", continue_requested.emit.bind(slot, data))
		MenuKit.button(box, "Delete", _ask_delete.bind(slot, "Delete %s forever?" % data["name"]))
	elif SaveGame.exists(slot):
		MenuKit.label(box, "Damaged save", 22, HORIZONTAL_ALIGNMENT_LEFT, Color(1, 0.45, 0.4))
		MenuKit.label(box, "This file couldn't be read.", 14, HORIZONTAL_ALIGNMENT_LEFT, MenuKit.DIM)
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(spacer)
		MenuKit.button(box, "Delete", _ask_delete.bind(slot, "Delete the damaged save in slot %d?" % (slot + 1)))
	else:
		MenuKit.label(box, "Empty", 22, HORIZONTAL_ALIGNMENT_LEFT, MenuKit.DIM)
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(spacer)
		MenuKit.button(box, "New Character", new_requested.emit.bind(slot))
	return card


func _ask_delete(slot: int, question: String) -> void:
	_pending_delete = slot
	_confirm.dialog_text = question
	_confirm.popup_centered()
