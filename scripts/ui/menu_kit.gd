class_name MenuKit
extends RefCounted
## Shared builders for the full-screen menus (title, creation, game menu, death).

const GOLD := Color(0.95, 0.75, 0.4)
const DIM := Color(0.7, 0.66, 0.6)
const BACKDROP := Color(0.06, 0.05, 0.05)


static func label(parent: Control, text: String, font_size: int,
		align := HORIZONTAL_ALIGNMENT_LEFT, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


static func button(parent: Control, text: String, on_pressed: Callable, width := 240.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 44)
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	parent.add_child(b)
	return b


## Full-screen backdrop plus a centred vertical box to fill.
static func screen(parent: Node, backdrop: Color, separation := 18) -> VBoxContainer:
	var bg := ColorRect.new()
	bg.color = backdrop
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	center.add_child(box)
	return box


## A unix time as local "YYYY-MM-DD HH:MM".
static func local_time(unix: int) -> String:
	var bias_minutes: int = Time.get_time_zone_from_system().get("bias", 0)
	return Time.get_datetime_string_from_unix_time(unix + bias_minutes * 60, true).left(16)
