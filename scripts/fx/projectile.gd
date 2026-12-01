class_name Projectile
extends Node3D
## Homing spell projectile. Always hits; the effect applies on arrival.

const AIM_HEIGHT := 1.0

var source: Unit
var target: Unit
var ability: Ability


static func launch(caster: Unit, victim: Unit, spell: Ability) -> void:
	var p := Projectile.new()
	p.source = caster
	p.target = victim
	p.ability = spell
	p.position = caster.global_position + Vector3.UP * Unit.EYE_HEIGHT - caster.global_basis.z * 0.6
	caster.get_tree().current_scene.add_child(p)


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = ability.color
	var sphere := SphereMesh.new()
	sphere.radius = 0.18
	sphere.height = 0.36
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	mesh.material_override = mat
	add_child(mesh)

	var light := OmniLight3D.new()
	light.light_color = ability.color
	light.omni_range = 3.0
	add_child(light)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target) or target.is_dead or not is_instance_valid(source):
		queue_free()  # Target died, or the caster was despawned mid-flight.
		return
	var to := target.global_position + Vector3.UP * AIM_HEIGHT - global_position
	var step := ability.projectile_speed * delta
	if to.length() <= step:
		source.apply_ability_effect(ability, target)
		queue_free()
	else:
		global_position += to.normalized() * step
