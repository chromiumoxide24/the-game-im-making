class_name CharacterSheet
extends PanelContainer
## WoW-style character panel (toggle: C): equipment slots around a live 3D
## preview of the character (drag to rotate), stats on the right.
## The preview renders only while the panel is open.

const PREVIEW_SIZE := Vector2i(300, 420)
const LEFT_SLOTS: Array[Item.Slot] = [Item.Slot.HEAD, Item.Slot.SHOULDERS, Item.Slot.CHEST]
const RIGHT_SLOTS: Array[Item.Slot] = [Item.Slot.HANDS, Item.Slot.LEGS, Item.Slot.FEET]
const BOTTOM_SLOTS: Array[Item.Slot] = [Item.Slot.MAIN_HAND, Item.Slot.OFF_HAND]
const ROTATE_SPEED := 0.01  ## Radians per pixel dragged.
## Empty-slot labels, short enough for the slot (indexed by Item.Slot).
const EMPTY_LABELS: Array[String] = ["Head", "Shldr", "Chest", "Hands", "Legs", "Feet", "Main\nHand", "Off\nHand"]

var player: Player
## Shared HUD tooltip, for item hovers.
var tooltip: Tooltip

var _stats_label: RichTextLabel
var _title: Label
## Emitted when an equipment slot's item is dragged out and dropped nowhere.
signal destroy_requested(address: Dictionary)

var _viewport: SubViewport
var _pivot: Node3D


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP  # Clicks on the panel don't reach the world.
	add_theme_stylebox_override("panel", style(Color(0.07, 0.06, 0.06, 0.95), Color(0.45, 0.4, 0.33), 1))


func _ready() -> void:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	outer.add_child(_title)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	outer.add_child(row)

	var paperdoll := VBoxContainer.new()
	paperdoll.add_theme_constant_override("separation", 8)
	row.add_child(paperdoll)
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 8)
	paperdoll.add_child(middle)
	middle.add_child(_slot_column(LEFT_SLOTS))
	middle.add_child(_build_preview())
	middle.add_child(_slot_column(RIGHT_SLOTS))
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 8)
	for slot in BOTTOM_SLOTS:
		bottom.add_child(_slot_button(slot))
	paperdoll.add_child(bottom)

	var stats_box := PanelContainer.new()
	stats_box.add_theme_stylebox_override("panel", style(Color(0.1, 0.09, 0.08), Color(0.3, 0.27, 0.22), 1))
	stats_box.custom_minimum_size.x = 330
	row.add_child(stats_box)
	_stats_label = RichTextLabel.new()
	_stats_label.bbcode_enabled = true
	_stats_label.fit_content = true
	_stats_label.scroll_active = false
	_stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_label.add_theme_font_size_override("normal_font_size", 14)
	_stats_label.add_theme_font_size_override("bold_font_size", 15)
	stats_box.add_child(_stats_label)

	visibility_changed.connect(_on_visibility_changed)


func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(player):
		return
	var view := get_viewport_rect().size
	position = ((view - size) * 0.5).floor()
	_title.text = "%s  -  Level %d %s" % [player.unit_name, player.level, ClassBook.display_name(player.class_id)]
	_stats_label.text = _build_stats()


func _on_visibility_changed() -> void:
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if not visible:
		tooltip.visible = false


# --- Preview -----------------------------------------------------------------

## Own 3D world with a copy of the player's model wearing the same gear.
func _build_preview() -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", style(Color(0.03, 0.03, 0.035), Color(0.3, 0.27, 0.22), 1))
	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = PREVIEW_SIZE
	container.gui_input.connect(_on_preview_input)
	frame.add_child(container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.52, 0.5)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_viewport.add_child(world_env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 150, 0)
	key.light_energy = 1.3
	_viewport.add_child(key)

	var camera := Camera3D.new()
	camera.fov = 32.0
	var eye := Vector3(0, 1.05, -3.6)  # Units face -Z, so look from -Z.
	# Built directly: look_at() needs the node in the tree, which it isn't yet.
	camera.transform = Transform3D(Basis.looking_at(Vector3(0, 0.95, 0) - eye, Vector3.UP), eye)
	_viewport.add_child(camera)

	_pivot = Node3D.new()
	_viewport.add_child(_pivot)
	if player.model_path != "":
		var model := CharacterModel.new()
		model.model_path = player.model_path
		_pivot.add_child(model)
		var gear := GearVisuals.new()
		gear.model = model
		gear.equipment = player.equipment
		_pivot.add_child(gear)
	return frame


func _on_preview_input(event: InputEvent) -> void:
	var drag := event as InputEventMouseMotion
	if drag != null and drag.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_pivot.rotation.y += drag.relative.x * ROTATE_SPEED


# --- Slots -------------------------------------------------------------------

func _slot_column(slots: Array[Item.Slot]) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	for slot in slots:
		column.add_child(_slot_button(slot))
	return column


func _slot_button(slot: Item.Slot) -> ItemSlot:
	var item_slot := ItemSlot.new()
	item_slot.player = player
	item_slot.tooltip = tooltip
	item_slot.address = ItemActions.equip(slot)
	item_slot.empty_label = EMPTY_LABELS[slot]
	item_slot.destroy_requested.connect(destroy_requested.emit)
	return item_slot


# --- Stats -------------------------------------------------------------------

func _build_stats() -> String:
	var s := player.stats
	var muted := TooltipText.MUTED
	var lines: Array[String] = []
	lines.append("[b]Health[/b]  %d" % roundi(player.max_health))
	if player.max_power > 0.0:
		lines.append("[b]%s[/b]  %d" % [player.power_name, roundi(player.max_power)])
	lines.append("\n[b][color=#d9b46c]Attributes[/color][/b]")
	for stat in Stats.ATTRIBUTES:
		lines.append("%s  [b]%d[/b]\n   [color=%s]%s[/color]" % [Stats.NAMES[stat], roundi(s.get_stat(stat)), muted, _effect(stat)])
	lines.append("\n[b][color=#d9b46c]Defense[/color][/b]")
	lines.append(_resist_line("Armor", Stats.Stat.ARMOR, Stats.DamageType.PHYSICAL, "physical"))
	lines.append(_resist_line("Fire Resistance", Stats.Stat.FIRE_RESISTANCE, Stats.DamageType.FIRE, "fire"))
	return "\n".join(lines)


func _resist_line(label: String, stat: Stats.Stat, type: Stats.DamageType, word: String) -> String:
	var pct := roundi(StatRules.resist_fraction(player.stats, type) * 100.0)
	return "%s  [b]%d[/b]   [color=%s]%d%% less %s damage[/color]" % [
		label, roundi(player.stats.get_stat(stat)), TooltipText.MUTED, pct, word]


## What a stat's current value is doing, from StatRules.
func _effect(stat: Stats.Stat) -> String:
	var v := player.stats.get_stat(stat)
	var parts: Array[String] = []
	match stat:
		Stats.Stat.STAMINA:
			parts.append("+%d health" % roundi(v * StatRules.HEALTH_PER_STAMINA))
		Stats.Stat.SOUL:
			parts.append("+%d%% healing" % roundi(v * StatRules.SCALING_PER_POINT[stat] * 100.0))
			parts.append("+%d%% regeneration" % roundi(v * StatRules.REGEN_PER_SOUL * 100.0))
		_:
			parts.append("+%s%% %s damage" % [TooltipText.num(v * StatRules.SCALING_PER_POINT[stat] * 100.0), Stats.NAMES[stat]])
	if StatRules.POINTS_PER_CRIT.has(stat):
		parts.append("+%s%% crit" % TooltipText.num(v / StatRules.POINTS_PER_CRIT[stat]))
	if stat == Stats.Stat.PSYCHE and player.power_is_mana:
		parts.append("+%d mana" % roundi(v * StatRules.MANA_PER_PSYCHE))
	return ", ".join(parts)


static func initials(text: String) -> String:
	var out := ""
	for word in text.split(" ", false):
		out += word[0]
	return out


static func style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(width)
	box.set_content_margin_all(10)
	return box
