class_name Tooltip
extends PanelContainer
## Floating tooltip panel that follows the mouse and stays on screen.

const WIDTH := 300.0
const OFFSET := Vector2(18, -14)

var _label: RichTextLabel


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.06, 0.94)
	style.border_color = Color(0.45, 0.4, 0.33)
	style.set_border_width_all(1)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size.x = WIDTH
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", 14)
	_label.add_theme_font_size_override("bold_font_size", 16)
	add_child(_label)


func show_text(bbcode: String) -> void:
	if _label.text != bbcode:
		_label.text = bbcode
		reset_size()
	visible = true
	_place()


func _process(_delta: float) -> void:
	if visible:
		_place()


## Above-right of the cursor, flipped or clamped to stay inside the viewport.
func _place() -> void:
	var view := get_viewport_rect().size
	var mouse := get_global_mouse_position()
	var pos := mouse + Vector2(OFFSET.x, OFFSET.y - size.y)
	if pos.x + size.x > view.x:
		pos.x = mouse.x - OFFSET.x - size.x
	if pos.y < 0.0:
		pos.y = mouse.y - OFFSET.y
	global_position = pos.clamp(Vector2.ZERO, (view - size).max(Vector2.ZERO))
