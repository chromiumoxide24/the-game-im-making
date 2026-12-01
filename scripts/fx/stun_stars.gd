class_name StunStars
extends Node3D
## WoW-style dazed indicator: small stars circling above a stunned unit's head.

const STAR_COUNT := 3
const ORBIT_RADIUS := 0.22
const ORBIT_SPEED := 4.0  ## Radians per second.
const STAR_SIZE := 0.07

var _stars: Array[MeshInstance3D] = []
var _angle := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # Animated in _process.
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.85, 0.2)
	var mesh := _star_mesh()
	for i in STAR_COUNT:
		var star := MeshInstance3D.new()
		star.mesh = mesh
		star.material_override = mat
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(star)
		_stars.append(star)
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_angle = fmod(_angle + ORBIT_SPEED * delta, TAU)
	for i in _stars.size():
		var a := _angle + TAU * i / _stars.size()
		_stars[i].position = Vector3(cos(a) * ORBIT_RADIUS, sin(a * 2.0) * 0.03, sin(a) * ORBIT_RADIUS)


## Flat five-point star in the XY plane (billboarded by its material).
func _star_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var outer: Array[Vector3] = []
	for i in 10:
		var r := STAR_SIZE if i % 2 == 0 else STAR_SIZE * 0.45
		var a := PI / 2.0 + TAU * i / 10.0
		outer.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for i in 10:
		verts.append(Vector3.ZERO)
		verts.append(outer[i])
		verts.append(outer[(i + 1) % 10])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
