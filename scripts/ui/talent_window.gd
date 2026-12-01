class_name TalentWindow
extends PanelContainer
## Classic-style talent tree (toggle: N). Click a talent to learn a rank.
## Border colours: green = can learn or partly learned, gold = maxed, grey = locked.
## Arrows show "requires" links. Reset refunds everything (until trainers).

const CELL := 60.0
const GAP := Vector2(26, 30)
const GREEN := Color(0.3, 0.85, 0.3)
const GOLD := Color(1.0, 0.82, 0.3)
const LOCKED := Color(0.35, 0.33, 0.3)

var player: Player
var tooltip: Tooltip

var _grid: Control
var _buttons := {}  # Talent -> {"button": Button, "rank": Label}
var _footer: Label
var _hovered: Talent


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", CharacterSheet.style(Color(0.07, 0.06, 0.06, 0.95), Color(0.45, 0.4, 0.33), 1))


func _ready() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	var title := Label.new()
	title.text = "Talents"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", GOLD)
	header.add_child(title)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	header.add_child(close)

	var rows := 0
	for t in player.talents.tree:
		rows = maxi(rows, t.row + 1)
	var grid_frame := PanelContainer.new()
	grid_frame.add_theme_stylebox_override("panel", CharacterSheet.style(Color(0.1, 0.09, 0.08), Color(0.3, 0.27, 0.22), 1))
	box.add_child(grid_frame)
	_grid = Control.new()
	_grid.custom_minimum_size = Vector2(Talents.COLUMNS * CELL + (Talents.COLUMNS - 1) * GAP.x,
		rows * CELL + (rows - 1) * GAP.y)
	_grid.draw.connect(_draw_arrows)
	grid_frame.add_child(_grid)
	for t in player.talents.tree:
		_add_button(t)

	var footer_row := HBoxContainer.new()
	box.add_child(footer_row)
	_footer = Label.new()
	_footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer.add_theme_color_override("font_color", GOLD)
	footer_row.add_child(_footer)
	var reset := Button.new()
	reset.text = "Reset"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(player.talents.reset)
	footer_row.add_child(reset)

	player.talents.changed.connect(_refresh)
	player.level_changed.connect(_refresh)
	visibility_changed.connect(func() -> void:
		if not visible:
			tooltip.visible = false)
	_refresh()


func _process(_delta: float) -> void:
	if visible:
		position = Vector2(40, ((get_viewport_rect().size.y - size.y) * 0.5)).floor()


func _cell_pos(t: Talent) -> Vector2:
	return Vector2(t.col * (CELL + GAP.x), t.row * (CELL + GAP.y))


func _add_button(t: Talent) -> void:
	var button := Button.new()
	button.text = CharacterSheet.initials(t.display_name)
	button.position = _cell_pos(t)
	button.size = Vector2(CELL, CELL)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(func() -> void:
		var why := player.talents.blocker(t)
		if why == "":
			player.talents.learn(t)
		elif why != "Maxed":
			player.error_message.emit(why))
	button.mouse_entered.connect(func() -> void:
		_hovered = t
		tooltip.show_text(_tooltip_text(t)))
	button.mouse_exited.connect(func() -> void:
		_hovered = null
		tooltip.visible = false)
	_grid.add_child(button)

	var rank := Label.new()
	rank.add_theme_font_size_override("font_size", 12)
	rank.add_theme_constant_override("outline_size", 4)
	rank.add_theme_color_override("font_outline_color", Color.BLACK)
	rank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_child(rank)
	_buttons[t] = {"button": button, "rank": rank}


func _refresh() -> void:
	var talents := player.talents
	for t: Talent in _buttons:
		var r := talents.rank(t)
		var why := talents.blocker(t)
		var color := GOLD if r >= t.max_rank else (GREEN if why == "" or r > 0 else LOCKED)
		var button: Button = _buttons[t]["button"]
		for state in ["normal", "hover", "pressed"]:
			var box := CharacterSheet.style(Color(0.13, 0.12, 0.11) if state == "normal" else Color(0.2, 0.18, 0.15), color, 2)
			button.add_theme_stylebox_override(state, box)
		var usable := r > 0 or why == ""
		button.modulate = Color.WHITE if usable else Color(0.55, 0.55, 0.55)
		var rank: Label = _buttons[t]["rank"]
		rank.text = "%d/%d" % [r, t.max_rank]
		rank.add_theme_color_override("font_color", color if usable else Color(0.7, 0.7, 0.7))
		rank.reset_size()
		rank.position = _cell_pos(t) + Vector2(CELL - rank.size.x - 2, CELL - rank.size.y + 4)
	_footer.text = "%s: %d      Unspent Talents: %d" % [talents.tree_name, talents.spent(), talents.unspent()]
	_grid.queue_redraw()
	if _hovered != null:
		tooltip.show_text(_tooltip_text(_hovered))


## Vertical arrows from a required talent down to the one that needs it.
func _draw_arrows() -> void:
	for t in player.talents.tree:
		var req := player.talents.find(t.requires)  # null when there's no requirement.
		if req == null:
			continue
		var met := player.talents.rank(req) >= req.max_rank
		var color := GOLD if met else LOCKED
		var from := _cell_pos(req) + Vector2(CELL * 0.5, CELL)
		var to := _cell_pos(t) + Vector2(CELL * 0.5, 0.0)
		_grid.draw_line(from, to - Vector2(0, 6), color, 4.0)
		_grid.draw_colored_polygon(PackedVector2Array([to, to + Vector2(-7, -9), to + Vector2(7, -9)]), color)


func _tooltip_text(t: Talent) -> String:
	var talents := player.talents
	var r := talents.rank(t)
	var lines: Array[String] = ["[b]%s[/b]" % t.display_name, "Rank %d/%d" % [r, t.max_rank]]
	lines.append(t.describe(maxi(r, 1)))
	if r > 0 and r < t.max_rank:
		lines.append("")
		lines.append("[color=#d0c090]Next rank:[/color]")
		lines.append(t.describe(r + 1))
	var why := talents.blocker(t)
	if why == "":
		lines.append("[color=#55dd55]Click to learn[/color]")
	elif why != "Maxed":
		lines.append("[color=#ff5544]%s[/color]" % why)
	return "\n".join(lines)
