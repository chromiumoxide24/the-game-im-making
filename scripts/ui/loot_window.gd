class_name LootWindow
extends PanelContainer
## WoW-style loot window: one row per item (plus money); click a row to take
## it, or Take All. Closes when emptied, when the player walks away, or when
## the corpse/chest goes away.

const ROW_HEIGHT := 40.0
const CLOSE_DISTANCE := LootSource.RANGE + 1.5

var player: Player
var tooltip: Tooltip

var _source: LootSource
var _title: Label
var _rows: VBoxContainer


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.x = 250
	add_theme_stylebox_override("panel", CharacterSheet.style(Color(0.07, 0.06, 0.06, 0.95), Color(0.45, 0.4, 0.33), 1))


func _ready() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	header.add_child(_title)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_window)
	header.add_child(close)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	box.add_child(_rows)
	var take_all := Button.new()
	take_all.text = "Take All"
	take_all.focus_mode = Control.FOCUS_NONE
	take_all.pressed.connect(func() -> void:
		if _source != null and _source.loot != null:
			_report(_source.loot.take_all(player)))
	box.add_child(take_all)


func open(source: LootSource) -> void:
	if _source != null and _source != source and is_instance_valid(_source) and _source.loot != null:
		_source.loot.changed.disconnect(_rebuild)
	_source = source
	if not _source.loot.changed.is_connected(_rebuild):
		_source.loot.changed.connect(_rebuild)
	_title.text = source.display_name
	visible = true
	_rebuild()


func close_window() -> void:
	if _source != null and is_instance_valid(_source) and _source.loot != null and _source.loot.changed.is_connected(_rebuild):
		_source.loot.changed.disconnect(_rebuild)
	_source = null
	visible = false
	tooltip.visible = false


func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(_source) or not _source.has_loot() \
			or _source.global_position.distance_to(player.global_position) > CLOSE_DISTANCE:
		close_window()
		return
	# Top edge pinned, so rows don't shift under the cursor as they're taken.
	position = Vector2(40, 260)


func _rebuild() -> void:
	if _source == null or _source.loot == null:
		return
	tooltip.visible = false  # Its row may be about to disappear.
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var loot := _source.loot
	if loot.money > 0:
		_rows.add_child(_row("$%d" % loot.money, Color(1.0, 0.85, 0.3), "$", Color(0.3, 0.25, 0.1),
			func() -> void: loot.take_money(player), ""))
	for i in loot.items.size():
		var stack := loot.items[i]
		var label := stack.item.display_name + (" x%d" % stack.count if stack.count > 1 else "")
		_rows.add_child(_row(label, Item.QUALITY_COLORS[stack.item.quality], CharacterSheet.initials(stack.item.display_name),
			stack.item.color.darkened(0.35), func() -> void: _report(loot.take_item(i, player)), TooltipText.item(stack.item)))
	reset_size()


## A clickable row: small coloured square with initials, then the name.
func _row(text: String, color: Color, badge: String, badge_color: Color, take: Callable, tip: String) -> Button:
	var row := Button.new()
	row.custom_minimum_size.y = ROW_HEIGHT
	row.focus_mode = Control.FOCUS_NONE
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.text = "            " + text  # Room for the badge.
	row.add_theme_color_override("font_color", color)
	row.add_theme_color_override("font_hover_color", color.lightened(0.3))
	row.pressed.connect(take)
	var square := Panel.new()
	square.mouse_filter = Control.MOUSE_FILTER_IGNORE
	square.position = Vector2(4, 4)
	square.size = Vector2(ROW_HEIGHT - 8, ROW_HEIGHT - 8)
	square.add_theme_stylebox_override("panel", CharacterSheet.style(badge_color, color, 2))
	row.add_child(square)
	var initials := Label.new()
	initials.text = badge
	initials.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initials.add_theme_font_size_override("font_size", 10)
	square.add_child(initials)
	if tip != "":
		row.mouse_entered.connect(func() -> void: tooltip.show_text(tip))
		row.mouse_exited.connect(func() -> void: tooltip.visible = false)
	return row


func _report(error: String) -> void:
	if error != "":
		player.error_message.emit(error)
