class_name DeathScreen
extends CanvasLayer
## Permadeath summary, faded in over the world after the player dies. The
## save is already gone by the time this shows.

signal finished

const DELAY := 1.5   ## Seconds to watch the death before the screen fades in.
const FADE := 1.2

var character_name := ""
var class_id: StringName
var level := 1
var location := ""
var money := 0


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.modulate.a = 0.0
	add_child(root)
	var box := MenuKit.screen(root, Color(0.08, 0.0, 0.0, 0.82), 14)
	MenuKit.label(box, "You have died.", 48, HORIZONTAL_ALIGNMENT_CENTER, Color(0.9, 0.25, 0.2))
	MenuKit.label(box, "%s, level %d %s" % [character_name, level, ClassBook.INFO[class_id]["name"]], 22, HORIZONTAL_ALIGNMENT_CENTER)
	MenuKit.label(box, "Fell in the %s with $%d" % [location, money], 16, HORIZONTAL_ALIGNMENT_CENTER, MenuKit.DIM)
	MenuKit.label(box, "Their save has been erased.", 14, HORIZONTAL_ALIGNMENT_CENTER, MenuKit.DIM)
	var back := MenuKit.button(box, "Return to Title", finished.emit)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.disabled = true  # Not clickable while still invisible.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var tween := create_tween()
	tween.tween_property(root, "modulate:a", 1.0, FADE).set_delay(DELAY)
	tween.tween_callback(func() -> void: back.disabled = false)
