class_name GearVisuals
extends Node
## Placeholder shapes for equipped items, attached to a character's bones so
## they follow animation. Stand-ins until real armor meshes exist: each slot
## is a few boxes/cylinders tinted with the item's colour.

## Slot -> pieces: [bone name (without "mixamorig" prefix), shape, size, offset].
## Shapes: "box" (size = extents) or "cyl" (size.x = radius, size.y = height).
## Sizes and offsets are in metres, in the bone's space (+Y runs along the bone).
const PIECES := {
	Item.Slot.HEAD: [["Head", "box", Vector3(0.25, 0.24, 0.27), Vector3(0, 0.11, 0.01)]],
	Item.Slot.SHOULDERS: [
		["LeftArm", "box", Vector3(0.17, 0.11, 0.17), Vector3(0, 0.03, 0)],
		["RightArm", "box", Vector3(0.17, 0.11, 0.17), Vector3(0, 0.03, 0)],
	],
	Item.Slot.CHEST: [["Spine2", "box", Vector3(0.38, 0.34, 0.26), Vector3(0, 0.04, 0.07)]],
	Item.Slot.HANDS: [
		["LeftHand", "box", Vector3(0.1, 0.13, 0.11), Vector3(0, 0.05, 0)],
		["RightHand", "box", Vector3(0.1, 0.13, 0.11), Vector3(0, 0.05, 0)],
	],
	Item.Slot.LEGS: [
		["LeftUpLeg", "cyl", Vector3(0.095, 0.42, 0), Vector3(0, 0.21, 0)],
		["RightUpLeg", "cyl", Vector3(0.095, 0.42, 0), Vector3(0, 0.21, 0)],
		["LeftLeg", "cyl", Vector3(0.075, 0.4, 0), Vector3(0, 0.2, 0)],
		["RightLeg", "cyl", Vector3(0.075, 0.4, 0), Vector3(0, 0.2, 0)],
	],
	Item.Slot.FEET: [
		["LeftFoot", "box", Vector3(0.12, 0.24, 0.12), Vector3(0, 0.07, 0)],
		["RightFoot", "box", Vector3(0.12, 0.24, 0.12), Vector3(0, 0.07, 0)],
	],
	Item.Slot.MAIN_HAND: [["RightHand", "box", Vector3(0.05, 0.85, 0.11), Vector3(0, 0.45, 0)]],
	Item.Slot.OFF_HAND: [["LeftForeArm", "box", Vector3(0.05, 0.42, 0.42), Vector3(0.07, 0.15, 0)]],
}

## Set both before adding. Add after `model`, so its skeleton exists by _ready.
var model: CharacterModel
var equipment: Equipment

var skeleton: Skeleton3D
var _attachments: Array[Node] = []


func _ready() -> void:
	skeleton = model.get_skeleton()
	equipment.changed.connect(_rebuild)
	_rebuild()


func _rebuild() -> void:
	for node in _attachments:
		node.queue_free()
	_attachments.clear()
	for item in equipment.equipped():
		for piece: Array in PIECES.get(item.slot, []):
			_attach(piece, item.color)


func _attach(piece: Array, color: Color) -> void:
	var bone := _find_bone(piece[0])
	if bone < 0:
		push_warning("GearVisuals: no bone like %s" % piece[0])
		return
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = skeleton.get_bone_name(bone)
	skeleton.add_child(attachment)
	_attachments.append(attachment)

	var holder := Node3D.new()  # Undoes the rig's scale so sizes are in metres.
	attachment.add_child(holder)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = _shape(piece[1], piece[2])
	mesh_instance.position = piece[3]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh_instance.material_override = mat
	holder.add_child(mesh_instance)
	_normalize_scale.call_deferred(attachment, holder)


func _normalize_scale(attachment: BoneAttachment3D, holder: Node3D) -> void:
	if is_instance_valid(attachment) and attachment.is_inside_tree():
		var s := attachment.global_basis.get_scale()
		holder.scale = Vector3(1.0 / s.x, 1.0 / s.y, 1.0 / s.z)


func _shape(kind: String, size: Vector3) -> Mesh:
	if kind == "cyl":
		var cyl := CylinderMesh.new()
		cyl.top_radius = size.x
		cyl.bottom_radius = size.x
		cyl.height = size.y
		cyl.radial_segments = 8
		return cyl
	var box := BoxMesh.new()
	box.size = size
	return box


## Mixamo bones import as "mixamorig:Head" or "mixamorig_Head" depending on the
## importer; match on the suffix.
func _find_bone(short_name: String) -> int:
	for i in skeleton.get_bone_count():
		var n := skeleton.get_bone_name(i)
		if n == short_name or n.ends_with(":" + short_name) or n.ends_with("_" + short_name):
			return i
	return -1
