class_name AreaPulse
extends MeshInstance3D
## Expanding, fading ground ring that shows an area effect's radius.

const DURATION := 0.35

var radius := 1.0


static func spawn(at: Node3D, area_radius: float, color: Color) -> void:
	var pulse := AreaPulse.new()
	pulse.radius = area_radius
	pulse.position = at.global_position + Vector3.UP * 0.1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	pulse.material_override = mat
	at.get_tree().current_scene.add_child(pulse)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # Tween-driven.
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	mesh = torus
	scale = Vector3(0.1, 0.1, 0.1)

	var mat := material_override as StandardMaterial3D
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector3(radius, 1.0, radius), DURATION)
	tween.tween_property(mat, "albedo_color:a", 0.0, DURATION)
	tween.chain().tween_callback(queue_free)
