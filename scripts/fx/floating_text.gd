class_name FloatingText
extends Label3D
## Rising, fading combat text (damage, heals, "Evade", ...).


## `scale_factor` > 1 for emphasis (crits). Hidden when combat text is turned
## off in Settings, unless `always` (milestones like level-ups).
static func spawn(at: Node3D, text_value: String, color: Color, scale_factor := 1.0, always := false) -> void:
	if not always and not Settings.value("interface", "combat_text"):
		return
	var t := FloatingText.new()
	t.text = text_value
	t.font_size = roundi(48 * scale_factor)
	t.modulate = color
	t.position = at.global_position + Vector3(randf_range(-0.4, 0.4), 2.6, 0.0)
	at.get_tree().current_scene.add_child(t)


func _ready() -> void:
	# Animated by a tween in idle frames, so keep it out of physics interpolation.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	outline_size = 10
	fixed_size = true
	pixel_size = 0.0015

	var tween := create_tween().set_parallel()
	tween.tween_property(self, "position:y", position.y + 1.5, 1.0)
	tween.tween_property(self, "modulate:a", 0.0, 0.7).set_delay(0.3)
	tween.chain().tween_callback(queue_free)
