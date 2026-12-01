class_name LootSource
extends Node3D
## Makes its parent lootable (corpses, chests): holds a Loot and shows a gold
## sparkle while there's anything left. The player right-clicks it to loot
## (`under_cursor`); `nearest()` drives the HUD prompt. `emptied` fires when
## the last thing is taken.

signal emptied

const GROUP := &"lootable"
const RANGE := 4.0
const SPARKLE_HEIGHT := 1.1
const PICK_RADIUS := 48.0   ## Screen pixels around a source that count as clicking it.
const PICK_DISTANCE := 40.0 ## Sources farther than this are never picked.

var display_name := ""
var loot: Loot

var _sparkle: Node3D
var _time := 0.0


func _ready() -> void:
	_sparkle = Node3D.new()
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.07
	sphere.height = 0.14
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.3)
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparkle.add_child(mesh)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.35)
	light.light_energy = 0.8
	light.omni_range = 2.5
	_sparkle.add_child(light)
	add_child(_sparkle)
	_sparkle.visible = false


func _process(delta: float) -> void:
	if _sparkle.visible:
		_time += delta
		_sparkle.position = Vector3(0, SPARKLE_HEIGHT + sin(_time * 3.0) * 0.08, 0)


func fill(new_loot: Loot) -> void:
	clear()
	if new_loot.is_empty():
		return
	loot = new_loot
	loot.changed.connect(_on_changed)
	add_to_group(GROUP)
	_sparkle.visible = true


func clear() -> void:
	if loot != null and loot.changed.is_connected(_on_changed):
		loot.changed.disconnect(_on_changed)
	loot = null
	if is_in_group(GROUP):
		remove_from_group(GROUP)
	_sparkle.visible = false


func has_loot() -> bool:
	return loot != null and not loot.is_empty()


## The closest source with loot within RANGE of `from`, or null.
static func nearest(from: Node3D) -> LootSource:
	var best: LootSource = null
	var best_d := RANGE
	for node in from.get_tree().get_nodes_in_group(GROUP):
		var source := node as LootSource
		if source == null or not source.has_loot():
			continue
		var d := source.global_position.distance_to(from.global_position)
		if d <= best_d:
			best = source
			best_d = d
	return best


## The LootSource attached to `node` (a corpse or chest body), or null.
static func find_on(node: Node) -> LootSource:
	for child in node.get_children():
		if child is LootSource:
			return child
	return null


## The source with loot the cursor is over: the body under it, else the
## closest source within PICK_RADIUS on screen (corpses lie outside their
## upright colliders, so the ray alone often misses them).
static func under_cursor(cam: Camera3D, screen_pos: Vector2, hit_body: Node) -> LootSource:
	if hit_body != null:
		var direct := find_on(hit_body)
		if direct != null and direct.has_loot():
			return direct
	var best: LootSource = null
	var best_d := PICK_RADIUS
	for node in cam.get_tree().get_nodes_in_group(GROUP):
		var source := node as LootSource
		if source == null or not source.has_loot():
			continue
		if source.global_position.distance_to(cam.global_position) > PICK_DISTANCE:
			continue
		for height: float in [0.3, SPARKLE_HEIGHT]:  # The body on the ground, then the sparkle.
			var p := source.global_position + Vector3.UP * height
			if cam.is_position_behind(p):
				continue
			var d := cam.unproject_position(p).distance_to(screen_pos)
			if d < best_d:
				best = source
				best_d = d
	return best


func _on_changed() -> void:
	if loot.is_empty():
		clear()
		emptied.emit()
