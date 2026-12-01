class_name Chest
extends StaticBody3D
## Placeholder treasure chest: a box and a lid, filled from a LootBook table.
## The lid swings open once it's emptied. With `refill_time` > 0 it closes
## and refills after that many seconds (sandbox testing); otherwise it stays
## open until its chunk or cave is rebuilt.

const SIZE := Vector3(1.0, 0.55, 0.65)
const LID_HEIGHT := 0.22

var loot_table: StringName = &"chest"
var refill_time := 0.0

var _lid_pivot: Node3D
var _loot: LootSource


func _ready() -> void:
	collision_layer = Unit.WORLD_MASK
	collision_mask = 0
	var wood := Color(0.36, 0.22, 0.12)
	var band := Color(0.55, 0.5, 0.4)
	_box(self, SIZE, Vector3(0, SIZE.y * 0.5, 0), wood)
	_box(self, Vector3(SIZE.x + 0.04, 0.08, SIZE.z + 0.04), Vector3(0, SIZE.y * 0.75, 0), band)
	_lid_pivot = Node3D.new()  # Hinged along the back edge.
	_lid_pivot.position = Vector3(0, SIZE.y, -SIZE.z * 0.5)
	add_child(_lid_pivot)
	_box(_lid_pivot, Vector3(SIZE.x, LID_HEIGHT, SIZE.z), Vector3(0, LID_HEIGHT * 0.5, SIZE.z * 0.5), wood.lightened(0.08))
	_box(_lid_pivot, Vector3(0.14, 0.14, 0.05), Vector3(0, 0.0, SIZE.z + 0.02), band)  # Clasp.

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(SIZE.x, SIZE.y + LID_HEIGHT, SIZE.z)
	shape.shape = box_shape
	shape.position.y = (SIZE.y + LID_HEIGHT) * 0.5
	add_child(shape)

	_loot = LootSource.new()
	_loot.display_name = "Chest"
	add_child(_loot)
	_loot.emptied.connect(_on_emptied)
	_refill()


func _refill() -> void:
	_lid_pivot.rotation.x = 0.0
	_loot.fill(LootBook.roll(loot_table))


func _on_emptied() -> void:
	_lid_pivot.rotation.x = -deg_to_rad(110.0)
	if refill_time > 0.0:
		get_tree().create_timer(refill_time).timeout.connect(_refill)


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mesh.material_override = mat
	parent.add_child(mesh)
