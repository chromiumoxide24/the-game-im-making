class_name Hud
extends CanvasLayer
## Sandbox HUD: unit frames, cast bars, action bar, error text.
## Polls the player each frame, which keeps combat code free of UI wiring.

const SLOT_SIZE := 72.0  # Fits "Counterspell" on one line.
const SLOT_GAP := 6.0
const AURA_ICON_SIZE := 34.0
const AURA_ICONS_PER_ROW := 6
const PIP_SIZE := Vector2(40, 10)

var player: Player

var _player_hp: ProgressBar
var _player_power: ProgressBar
var _player_meter: ProgressBar
var _pips: Array[ColorRect] = []
var _player_title: Label
var _xp_bar: ProgressBar
var _talent_window: TalentWindow
var _target_frame: Control
var _target_name: Label
var _target_hp: ProgressBar
var _target_cast: ProgressBar
var _cast_bar: ProgressBar
var _slots: Array[Dictionary] = []
var _error: Label
var _error_tween: Tween
var _death_label: Label
var _help: Label
var _prompt: Label
var _player_auras: Array[Dictionary] = []
var _target_auras: Array[Dictionary] = []
var _tooltip: Tooltip
var _sheet: CharacterSheet
var _bags: InventoryUI
var _loot_window: LootWindow
var _scene_prompt := ""  ## From the scene (e.g. caves); loot prompts take priority.
## What the mouse is over: {"ability": Ability} or {"row": "player"/"target", "index": int}.
var _hover := {}


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var pf := _vbox(root, Vector2(20, 20))
	_player_title = _label(pf, "", 16)
	_player_hp = _bar(pf, Color(0.15, 0.65, 0.2), Vector2(220, 22))
	_player_power = _bar(pf, player.power_color, Vector2(220, 14))
	_player_power.visible = player.max_power > 0.0
	var meter := player.mechanic.meter()
	_player_meter = _bar(pf, meter.get("color", Color.WHITE), Vector2(220, 14))
	_player_meter.visible = not meter.is_empty()
	_pips = _make_pips(pf, player.mechanic.pips().y)
	_player_auras = _make_aura_row(pf, "player")

	_target_frame = _vbox(root, Vector2(270, 20))
	_target_name = _label(_target_frame, "", 16)
	_target_hp = _bar(_target_frame, Color(0.75, 0.15, 0.1), Vector2(220, 22))
	_target_cast = _bar(_target_frame, Color(0.95, 0.6, 0.1), Vector2(220, 14))
	_target_auras = _make_aura_row(_target_frame, "target")

	_cast_bar = _bar(root, Color(0.95, 0.75, 0.2), Vector2(300, 22))
	_anchor_bottom_center(_cast_bar, 300, 22, 128)

	var action_bar := HBoxContainer.new()
	action_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_bar.add_theme_constant_override("separation", int(SLOT_GAP))
	root.add_child(action_bar)
	var n := player.abilities.size()
	_anchor_bottom_center(action_bar, n * SLOT_SIZE + (n - 1) * SLOT_GAP, SLOT_SIZE, 24)
	for i in n:
		_slots.append(_make_slot(action_bar, i))
	var bar_width := n * SLOT_SIZE + (n - 1) * SLOT_GAP
	_xp_bar = _bar(root, Player.XP_COLOR.darkened(0.25), Vector2(bar_width, 16))
	_anchor_bottom_center(_xp_bar, bar_width, 16, 102)

	_error = _label(root, "", 20)
	_error.add_theme_color_override("font_color", Color(1, 0.3, 0.25))
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error.anchor_right = 1.0
	_error.offset_top = 110.0
	_error.offset_bottom = 140.0

	_prompt = _label(root, "", 18)
	_prompt.add_theme_color_override("font_color", Color(1.0, 0.95, 0.8))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.anchor_right = 1.0
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_top = -195.0
	_prompt.offset_bottom = -165.0

	_death_label = _label(root, "You have died. Respawning...", 28)
	_death_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_death_label.visible = false

	_help = _label(root, "", 12)
	_help.modulate = Color(1, 1, 1, 0.6)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_help.anchor_left = 1.0
	_help.anchor_right = 1.0
	_help.offset_left = -700.0
	_help.offset_right = -16.0
	_help.offset_top = 16.0

	player.error_message.connect(_show_error)

	_tooltip = Tooltip.new()  # Shared by everything below; added last to draw on top.

	_bags = InventoryUI.new()
	_bags.player = player
	_bags.tooltip = _tooltip
	root.add_child(_bags)

	_sheet = CharacterSheet.new()
	_sheet.player = player
	_sheet.tooltip = _tooltip
	_sheet.destroy_requested.connect(_bags.request_destroy)
	root.add_child(_sheet)

	_loot_window = LootWindow.new()
	_loot_window.player = player
	_loot_window.tooltip = _tooltip
	root.add_child(_loot_window)
	player.loot_opened.connect(_loot_window.open)

	_talent_window = TalentWindow.new()
	_talent_window.player = player
	_talent_window.tooltip = _tooltip
	root.add_child(_talent_window)

	root.add_child(_tooltip)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("character_sheet"):
		_sheet.visible = not _sheet.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("bags"):
		_bags.toggle_all()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("talents"):
		_talent_window.visible = not _talent_window.visible
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_player_title.text = "%s  -  %s  (Level %d)" % [player.unit_name, ClassBook.display_name(player.class_id), player.level]
	var needed := LevelRules.xp_to_next(player.level)
	if needed > 0:
		_set_bar(_xp_bar, float(player.xp) / needed, "Level %d    %d / %d XP" % [player.level, player.xp, needed])
	else:
		_set_bar(_xp_bar, 1.0, "Level %d (max)" % player.level)
	_set_bar(_player_hp, player.health / player.max_health,
		"%d / %d" % [ceili(player.health), roundi(player.max_health)])
	if _player_power.visible:
		_set_bar(_player_power, player.power / player.max_power,
			"%s  %d / %d" % [player.power_name, floori(player.power), roundi(player.max_power)])
	var meter := player.mechanic.meter()
	if not meter.is_empty():
		_set_bar(_player_meter, meter["value"] / meter["max"], "%s  %d" % [meter["label"], floori(meter["value"])])
	var filled := player.mechanic.pips().x
	for i in _pips.size():
		_pips[i].color = Color(1.0, 0.8, 0.3) if i < filled else Color(0, 0, 0, 0.55)
	_update_cast_bar(_cast_bar, player)
	_update_auras(_player_auras, player)
	_update_target()
	_update_slots()
	_update_tooltip()
	_update_prompt()
	_help.visible = Settings.value("interface", "key_help")
	if _help.visible:
		_help.text = _help_text()
	_death_label.visible = player.is_dead and player.respawn_time > 0.0  # Permadeath has its own screen.


func _update_target() -> void:
	var t := player.target
	_target_frame.visible = t != null
	if t == null:
		return
	_update_auras(_target_auras, t)
	_target_name.text = "[%d] %s%s" % [t.level, t.unit_name, "  (dead)" if t.is_dead else ""]
	var color := LevelRules.difficulty_color(player.level, t.level) if t.faction != player.faction else Color.WHITE
	_target_name.add_theme_color_override("font_color", color)
	_set_bar(_target_hp, t.health / t.max_health, "%d / %d" % [ceili(t.health), roundi(t.max_health)])
	_update_cast_bar(_target_cast, t)


func _update_cast_bar(bar: ProgressBar, unit: Unit) -> void:
	bar.visible = unit.casting != null
	if bar.visible:
		_set_bar(bar, unit.get_cast_progress(), "%s  %.1f" % [unit.casting.display_name, unit.get_cast_remaining()])


## Cooldown sweep, cooldown seconds, and tint: red = out of range / no LOS,
## blue = can't pay (power or Perfect Form).
func _update_slots() -> void:
	var t := player.target
	var hostile_target := t != null and not t.is_dead and t.faction != player.faction
	for slot in _slots:
		var ability: Ability = slot["ability"]
		var shade: ColorRect = slot["shade"]
		var cd_text: Label = slot["cd_text"]
		var button: Button = slot["button"]
		(slot["key"] as Label).text = InputSetup.key_label(slot["action"])  # Follows rebinding.
		shade.anchor_top = 1.0 - player.get_cooldown_fraction(ability)
		var own := player.get_own_cooldown(ability)
		cd_text.text = str(ceili(own)) if own > Unit.GCD_DURATION else ""

		var tint := Color.WHITE
		var points := player.mechanic.pips().x
		var short_points := points < ability.combo_cost \
			or (ability.finisher and not ability.combo_optional and player.mechanic.pips().y > 0 and points == 0)
		if player.power < ability.cost or short_points:
			tint = Color(0.45, 0.55, 1.0)
		elif ability.target_type == Ability.TargetType.ENEMY and hostile_target:
			var out_of_range := player.global_position.distance_to(t.global_position) > ability.max_range
			if out_of_range or (ability.requires_los and not player.target_in_los):
				tint = Color(1.0, 0.35, 0.35)
		button.modulate = tint


## Aura tooltips refresh every frame (time remaining); ability text is built
## once on hover. Hides when the hovered thing disappears.
func _update_tooltip() -> void:
	if _hover.is_empty():
		return
	if _hover.has("row"):
		var unit: Unit = player if _hover["row"] == "player" else player.target
		var text := _aura_tooltip(unit, _hover["index"])
		if text == "":
			_tooltip.visible = false
		else:
			_tooltip.show_text(text)


## Index past the unit's auras means its terrain-hazard icon.
func _aura_tooltip(unit: Unit, index: int) -> String:
	if not is_instance_valid(unit):
		return ""
	if index < unit.auras.size():
		return TooltipText.aura(unit.auras[index])
	if index == unit.auras.size() and unit.terrain_hazard != WorldGenerator.Hazard.NONE:
		return TooltipText.hazard(unit.terrain_hazard)
	return ""


func _hover_ability(ability: Ability) -> void:
	_hover = {"ability": ability}
	_tooltip.show_text(TooltipText.ability(ability, player))


func _hover_aura(row: String, index: int) -> void:
	_hover = {"row": row, "index": index}
	_update_tooltip()


func _end_hover() -> void:
	_hover = {}
	_tooltip.visible = false


## Fills a row of aura icons, then a terrain-hazard icon; unused icons are hidden.
func _update_auras(icons: Array[Dictionary], unit: Unit) -> void:
	var shown := 0
	for aura in unit.auras:
		if shown >= icons.size():
			break
		var time := "%.1f" % aura.remaining if aura.remaining < 10.0 else str(ceili(aura.remaining))
		_show_icon(icons[shown], Aura.LABELS[aura.type], Aura.COLORS[aura.type].darkened(0.25), time)
		shown += 1
	if unit.terrain_hazard != WorldGenerator.Hazard.NONE and shown < icons.size():
		if unit.terrain_hazard == WorldGenerator.Hazard.TAR:
			_show_icon(icons[shown], "TAR", Color(0.12, 0.10, 0.10), "")
		else:
			_show_icon(icons[shown], "WADE", Color(0.22, 0.40, 0.48), "")
		shown += 1
	for i in range(shown, icons.size()):
		var unused: ColorRect = icons[i]["icon"]
		unused.visible = false


func _show_icon(entry: Dictionary, label: String, color: Color, time_text: String) -> void:
	var icon: ColorRect = entry["icon"]
	var kind: Label = entry["kind"]
	var time: Label = entry["time"]
	icon.visible = true
	icon.color = color
	kind.text = label
	time.text = time_text


## Context prompt above the cast bar (e.g. "Press F to enter"); "" hides it.
func set_prompt(text: String) -> void:
	_scene_prompt = text


func _update_prompt() -> void:
	var lootable := LootSource.nearest(player) if not player.is_dead else null
	_prompt.text = "Right-click to loot %s" % lootable.display_name if lootable != null else _scene_prompt


func _show_error(text: String) -> void:
	_error.text = text
	_error.modulate.a = 1.0
	if _error_tween:
		_error_tween.kill()
	_error_tween = create_tween()
	_error_tween.tween_interval(1.2)
	_error_tween.tween_property(_error, "modulate:a", 0.0, 0.6)


## Controls overlay, built from the current bindings so it follows rebinding.
func _help_text() -> String:
	var k := InputSetup.key_label
	return ("%s/%s move   %s/%s turn (strafe while holding RMB)   %s/%s strafe   %s jump   %s autorun\n"
		% [k.call("move_forward"), k.call("move_back"), k.call("turn_left"), k.call("turn_right"),
			k.call("strafe_left"), k.call("strafe_right"), k.call("jump"), k.call("autorun")]
		+ "RMB drag: steer   LMB drag: look around   LMB+RMB: run   Wheel: zoom\n"
		+ "%s / click: target   %s: stop cast, clear target, menu   Right-click: loot   %s: interact   %s: character   %s: bags   %s: talents"
		% [k.call("target_next"), k.call("cancel"), k.call("interact"), k.call("character_sheet"),
			k.call("bags"), k.call("talents")])


# --- Builders -------------------------------------------------------------

func _make_slot(parent: Control, index: int) -> Dictionary:
	var ability := player.abilities[index]
	var button := Button.new()
	button.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(player.use_slot.bind(index))
	button.mouse_entered.connect(_hover_ability.bind(ability))
	button.mouse_exited.connect(_end_hover)
	parent.add_child(button)

	var title := _label(button, ability.display_name, 11)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var key := _label(button, InputSetup.key_label("ability_%d" % (index + 1)), 12)
	key.position = Vector2(4, 2)

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.65)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.anchor_right = 1.0
	shade.anchor_bottom = 1.0
	shade.anchor_top = 1.0
	button.add_child(shade)

	var cd_text := _label(button, "", 22)
	cd_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cd_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	return {"ability": ability, "button": button, "shade": shade, "cd_text": cd_text, "key": key, "action": "ability_%d" % (index + 1)}


## Combo pips (Perfect Form); none when `count` is 0.
func _make_pips(parent: Control, count: int) -> Array[ColorRect]:
	var pips: Array[ColorRect] = []
	if count == 0:
		return pips
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	for i in count:
		var pip := ColorRect.new()
		pip.custom_minimum_size = PIP_SIZE
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pip)
		pips.append(pip)
	return pips


## Pooled row of aura icons (type label on top, seconds remaining below).
func _make_aura_row(parent: Control, row_name: String) -> Array[Dictionary]:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	parent.add_child(row)
	var icons: Array[Dictionary] = []
	for i in AURA_ICONS_PER_ROW:
		var icon := ColorRect.new()
		icon.custom_minimum_size = Vector2(AURA_ICON_SIZE, AURA_ICON_SIZE)
		icon.mouse_filter = Control.MOUSE_FILTER_PASS  # Hover for a tooltip.
		icon.mouse_entered.connect(_hover_aura.bind(row_name, i))
		icon.mouse_exited.connect(_end_hover)
		icon.visible = false
		row.add_child(icon)
		var kind := _label(icon, "", 10)
		kind.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kind.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		var time := _label(icon, "", 12)
		time.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		time.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		icons.append({"icon": icon, "kind": kind, "time": time})
	return icons


func _vbox(parent: Control, pos: Vector2) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.position = pos
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	return box


func _label(parent: Control, content: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = content
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	parent.add_child(label)
	return label


## Progress bar with a centered text overlay (first child).
func _bar(parent: Control, fill: Color, min_size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = min_size
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	parent.add_child(bar)

	var overlay := _label(bar, "", 12)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return bar


func _set_bar(bar: ProgressBar, fraction: float, text: String) -> void:
	bar.value = fraction
	(bar.get_child(0) as Label).text = text


func _anchor_bottom_center(c: Control, width: float, height: float, bottom_margin: float) -> void:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = -width / 2.0
	c.offset_right = width / 2.0
	c.offset_top = -bottom_margin - height
	c.offset_bottom = -bottom_margin
