class_name InventoryUI
extends Control
## WoW-style bags: a bag bar at the bottom right (backpack + bag slots), and
## one window per container stacked above it. Click a bag to toggle its
## window; `toggle_all` (B) opens or closes every bag. Dropping an item
## nowhere asks to destroy it.

const COLUMNS := 4
const MARGIN := 16.0
const BAR_GAP := 6.0

var player: Player
var tooltip: Tooltip

var _bar: HBoxContainer
var _backpack_button: Button
var _money: Label
var _windows: Array[PanelContainer] = []
var _grids: Array[GridContainer] = []
var _titles: Array[Label] = []
var _confirm: ConfirmationDialog
var _pending_destroy := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", int(BAR_GAP))
	add_child(_bar)
	for b in Inventory.BAG_SLOTS:
		var slot := _make_slot(ItemActions.bag_slot(b))
		slot.empty_label = "Bag"
		slot.clicked.connect(_toggle.bind(b + 1))
		_bar.add_child(slot)
	_backpack_button = Button.new()
	_backpack_button.custom_minimum_size = Vector2(ItemSlot.SIZE * 1.25, ItemSlot.SIZE * 1.25)
	_backpack_button.focus_mode = Control.FOCUS_NONE
	_backpack_button.pressed.connect(_toggle.bind(0))
	_bar.add_child(_backpack_button)

	_money = Label.new()
	_money.add_theme_font_size_override("font_size", 18)
	_money.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_money.add_theme_constant_override("outline_size", 5)
	_money.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(_money)

	for c in player.inventory.container_count():
		_make_window()

	_confirm = ConfirmationDialog.new()
	_confirm.ok_button_text = "Destroy"
	_confirm.confirmed.connect(_destroy_confirmed)
	add_child(_confirm)

	player.inventory.changed.connect(_rebuild_grids)
	_rebuild_grids()


func _process(_delta: float) -> void:
	var view := get_viewport_rect().size
	_bar.position = (view - _bar.size - Vector2(MARGIN, MARGIN)).floor()
	_backpack_button.text = "Bags\n(%d)" % player.inventory.free_slots()
	_money.text = "$%d" % player.money
	_money.position = Vector2(_bar.position.x - _money.size.x - 12.0, _bar.position.y + (_bar.size.y - _money.size.y) * 0.5).floor()
	# Open windows stack upward from the bar, wrapping left into a new column.
	var x := view.x - MARGIN
	var y := _bar.position.y - BAR_GAP
	var column_width := 0.0
	for w in _windows:
		if not w.visible:
			continue
		var s := w.get_combined_minimum_size()
		if y - s.y < MARGIN:
			x -= column_width + BAR_GAP
			y = _bar.position.y - BAR_GAP
			column_width = 0.0
		w.size = s
		w.position = Vector2(x - s.x, y - s.y).floor()
		y -= s.y + BAR_GAP
		column_width = maxf(column_width, s.x)


func toggle_all() -> void:
	var open := not _windows.any(func(w: PanelContainer) -> bool: return w.visible)
	for c in _windows.size():
		_windows[c].visible = open and player.inventory.container_size(c) > 0


## Shared by the character panel's equipment slots.
func request_destroy(address: Dictionary) -> void:
	var stack := ItemActions.stack_at(player, address)
	if stack == null:
		return
	_pending_destroy = address
	_confirm.dialog_text = "Destroy %s%s?" % [stack.item.display_name, " (%d)" % stack.count if stack.count > 1 else ""]
	_confirm.popup_centered()


func _destroy_confirmed() -> void:
	var error := ItemActions.destroy(player, _pending_destroy)
	if error != "":
		player.error_message.emit(error)
	_pending_destroy = {}


func _toggle(c: int) -> void:
	if player.inventory.container_size(c) > 0:
		_windows[c].visible = not _windows[c].visible


func _make_window() -> void:
	var window := PanelContainer.new()
	window.visible = false
	window.mouse_filter = Control.MOUSE_FILTER_STOP
	window.add_theme_stylebox_override("panel", CharacterSheet.style(Color(0.07, 0.06, 0.06, 0.95), Color(0.45, 0.4, 0.33), 1))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	window.add_child(box)
	var title := Label.new()
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	title.add_theme_font_size_override("font_size", 14)
	box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	add_child(window)
	_windows.append(window)
	_grids.append(grid)
	_titles.append(title)


## Matches each window's slot count to its container (bags change size when swapped).
func _rebuild_grids() -> void:
	var inv := player.inventory
	for c in _windows.size():
		var grid := _grids[c]
		var slot_count := inv.container_size(c)
		_titles[c].text = inv.container_name(c)
		if grid.get_child_count() == slot_count:
			continue
		var newly_added := grid.get_child_count() == 0 and slot_count > 0
		if newly_added and _windows[0].visible:
			_windows[c].visible = true  # A new bag opens if the bags are open.
		for child in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
		for i in slot_count:
			grid.add_child(_make_slot(ItemActions.bag(c, i)))
		if slot_count == 0:
			_windows[c].visible = false


func _make_slot(address: Dictionary) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.player = player
	slot.tooltip = tooltip
	slot.address = address
	slot.destroy_requested.connect(request_destroy)
	return slot
