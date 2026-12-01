class_name ItemSlot
extends Panel
## One item slot anywhere in the UI (bags, bag bar, character panel).
## Shows whatever ItemActions says is at `address`; drag to move, drop to
## receive, right-click to use, left-click (without dragging) emits `clicked`.
## A drag dropped somewhere that doesn't accept it asks to destroy the item.

signal clicked
signal destroy_requested(address: Dictionary)

const SIZE := 52.0

var player: Player
var tooltip: Tooltip
var address: Dictionary
## Shown when empty (e.g. "Head").
var empty_label := ""

var _name: Label
var _count: Label
var _dragging := false
var _hovered := false
var _shown := []  ## [item, count, hovered] last drawn; restyle only on change.


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_name = _label(10, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER)
	_count = _label(12, HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_BOTTOM)
	_count.offset_right = -4
	mouse_entered.connect(func() -> void: _hovered = true)
	mouse_exited.connect(func() -> void:
		_hovered = false
		tooltip.visible = false)


func _process(_delta: float) -> void:
	refresh()
	if _hovered and is_visible_in_tree():
		var text := _tooltip_text()
		if text == "":
			tooltip.visible = false
		else:
			tooltip.show_text(text)


func refresh() -> void:
	var stack := ItemActions.stack_at(player, address)
	var item := stack.item if stack != null else null
	var key := [item, stack.count if stack != null else 0, _hovered]
	if key == _shown:
		return
	_shown = key
	_name.text = CharacterSheet.initials(item.display_name) if item != null else empty_label
	_name.add_theme_color_override("font_color", Color.WHITE if item != null else Color(0.5, 0.47, 0.42))
	_count.text = str(stack.count) if stack != null and stack.count > 1 else ""
	var border := Item.QUALITY_COLORS[item.quality] if item != null else Color(0.3, 0.27, 0.22)
	var fill := item.color.darkened(0.35) if item != null else Color(0.1, 0.09, 0.08)
	if _hovered:
		fill = fill.lightened(0.12)
	add_theme_stylebox_override("panel", CharacterSheet.style(fill, border, 2))


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		_report(ItemActions.use(player, address))
	elif mb.button_index == MOUSE_BUTTON_LEFT and not _dragging:
		clicked.emit()


func _get_drag_data(_at: Vector2) -> Variant:
	var stack := ItemActions.stack_at(player, address)
	if stack == null:
		return null
	_dragging = true
	var preview := Panel.new()
	preview.size = Vector2(SIZE, SIZE)
	preview.modulate.a = 0.8
	preview.add_theme_stylebox_override("panel", get_theme_stylebox("panel"))
	set_drag_preview(preview)
	return {"item_address": address}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("item_address")


func _drop_data(_at: Vector2, data: Variant) -> void:
	_report(ItemActions.drop(player, data["item_address"], address))


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _dragging:
		_dragging = false
		if not get_viewport().gui_is_drag_successful():
			destroy_requested.emit(address)


func _tooltip_text() -> String:
	var stack := ItemActions.stack_at(player, address)
	if stack == null:
		return "[b]%s[/b]\n[color=%s]Empty[/color]" % [empty_label.replace("\n", " "), TooltipText.MUTED] if empty_label != "" else ""
	var hint := ""
	match [address["kind"], stack.item.kind]:
		["bag", Item.Kind.EQUIPMENT]: hint = "Right-click to equip"
		["bag", Item.Kind.BAG]: hint = "Right-click to put in a bag slot"
		["equip", _]: hint = "Right-click to unequip"
	if stack.count > 1:
		hint = ("Stack of %d. " % stack.count) + hint
	return TooltipText.item(stack.item, hint)


func _report(error: String) -> void:
	if error != "":
		player.error_message.emit(error)


func _label(font_size: int, h: HorizontalAlignment, v: VerticalAlignment) -> Label:
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = h
	label.vertical_alignment = v
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(label)
	return label
