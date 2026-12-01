class_name WorldStreamer
extends Node3D
## Streams terrain chunks around a target. Height, colour and prop placement are
## generated on worker threads; meshes, MultiMeshes and collision are built on
## the main thread.

const CHUNK_SIZE := 64.0
const CELLS := 32                     ## Quads per chunk side (2 m: chunky, Morrowind-like).
const CELL := CHUNK_SIZE / CELLS
const LOAD_RADIUS := 2                ## Chunks; always covers the 120 m far clip.
const UNLOAD_RADIUS := 3              ## Hysteresis so border crossings don't thrash.
const MAX_IN_FLIGHT := 3
## Props fade out of their placement band near biome borders, between these weights.
const PROP_FADE_START := 0.55
const PROP_FADE_END := 0.9

var generator: WorldGenerator
var target: Node3D

var _chunks: Dictionary = {}          # Vector2i -> StaticBody3D
var _pending: Dictionary = {}         # Vector2i -> {"task": int, "data": Dictionary}
var _material: StandardMaterial3D
var _props: PropLibrary
var _indices: PackedInt32Array
var _max_coord: int


func _ready() -> void:
	_material = GameMaterials.noise_material(Color(0.8, 0.8, 0.8), Color.WHITE, 0.08)
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_max_coord = int(WorldGenerator.WORLD_HALF_SIZE / CHUNK_SIZE)
	_indices = _build_indices()
	_props = PropLibrary.new()


func chunk_count() -> int:
	return _chunks.size()


## Builds every missing chunk around a point immediately (spawn, teleport).
func load_around_now(point: Vector3) -> void:
	for coord in _wanted(_coord_of(point)):
		if not _chunks.has(coord):
			_add_chunk(coord, _generate(coord))


func _process(_delta: float) -> void:
	if target == null:
		return
	var center := _coord_of(target.global_position)
	_collect_finished(center)
	_unload_far(center)
	for coord in _wanted(center):
		if _pending.size() >= MAX_IN_FLIGHT:
			break
		if not _chunks.has(coord) and not _pending.has(coord):
			var data := {}
			var task := WorkerThreadPool.add_task(_generate_into.bind(coord, data))
			_pending[coord] = {"task": task, "data": data}


func _exit_tree() -> void:
	for entry: Dictionary in _pending.values():
		WorkerThreadPool.wait_for_task_completion(entry["task"])


func _collect_finished(center: Vector2i) -> void:
	for coord: Vector2i in _pending.keys():
		var entry: Dictionary = _pending[coord]
		if not WorkerThreadPool.is_task_completed(entry["task"]):
			continue
		WorkerThreadPool.wait_for_task_completion(entry["task"])
		_pending.erase(coord)
		if not _chunks.has(coord) and _ring_distance(coord, center) <= UNLOAD_RADIUS:
			_add_chunk(coord, entry["data"])


func _unload_far(center: Vector2i) -> void:
	for coord: Vector2i in _chunks.keys():
		if _ring_distance(coord, center) > UNLOAD_RADIUS:
			_chunks[coord].queue_free()
			_chunks.erase(coord)


## In-bounds chunk coords within LOAD_RADIUS, nearest first.
func _wanted(center: Vector2i) -> Array[Vector2i]:
	var coords: Array[Vector2i] = []
	for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var c := center + Vector2i(dx, dz)
			if c.x >= -_max_coord and c.x < _max_coord and c.y >= -_max_coord and c.y < _max_coord:
				coords.append(c)
	coords.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())
	return coords


func _generate_into(coord: Vector2i, out: Dictionary) -> void:
	out.merge(_generate(coord))


## Pure data for one chunk. Samples a 1-cell border so normals match across seams.
func _generate(coord: Vector2i) -> Dictionary:
	var n := CELLS + 1
	var m := n + 2
	var origin := Vector2(coord) * CHUNK_SIZE
	var heights := PackedFloat32Array()
	heights.resize(m * m)
	var colors := PackedColorArray()
	colors.resize(n * n)
	for j in m:
		for i in m:
			var x := origin.x + (i - 1) * CELL
			var z := origin.y + (j - 1) * CELL
			var w := generator.biome_weights(x, z)
			var surf := generator.surface(x, z, w)
			heights[j * m + i] = surf.x
			if i > 0 and j > 0 and i < m - 1 and j < m - 1:
				colors[(j - 1) * n + (i - 1)] = generator.ground_color(x, z, w, surf.y)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(n * n)
	normals.resize(n * n)
	for j in n:
		for i in n:
			var k := (j + 1) * m + (i + 1)
			verts[j * n + i] = Vector3(i * CELL, heights[k], j * CELL)
			var dx := heights[k - 1] - heights[k + 1]
			var dz := heights[k - m] - heights[k + m]
			normals[j * n + i] = Vector3(dx, 2.0 * CELL, dz).normalized()
	var data := {"verts": verts, "normals": normals, "colors": colors}
	data.merge(_scatter_props(coord))
	var x1 := origin.x + CHUNK_SIZE
	var z1 := origin.y + CHUNK_SIZE
	data["pits"] = generator.tar_pits_in_area(origin.x, origin.y, x1, z1)
	data["pois"] = generator.pois_in_area(origin.x, origin.y, x1, z1)
	return data


## Deterministic prop placement for one chunk. Each kind has its own world-aligned
## grid; a cell's jittered point belongs to whichever chunk contains it, so props
## never duplicate or vanish at chunk seams.
func _scatter_props(coord: Vector2i) -> Dictionary:
	var x0 := coord.x * CHUNK_SIZE
	var z0 := coord.y * CHUNK_SIZE
	var x1 := x0 + CHUNK_SIZE
	var z1 := z0 + CHUNK_SIZE
	var instances := {}   # Vector2i(kind, variant) -> Array of Transform3D
	var colliders := []   # [base position (chunk-local), radius, height]
	for k in _props.kinds.size():
		var kind: Dictionary = _props.kinds[k]
		var s: float = kind["spacing"]
		var salt := k * 16
		for cz in range(floori(z0 / s), floori((z1 - 0.001) / s) + 1):
			for cx in range(floori(x0 / s), floori((x1 - 0.001) / s) + 1):
				if generator.hash01(cx, cz, salt) > kind["chance"]:
					continue
				var px := (cx + generator.hash01(cx, cz, salt + 1)) * s
				var pz := (cz + generator.hash01(cx, cz, salt + 2)) * s
				if px < x0 or px >= x1 or pz < z0 or pz >= z1:
					continue
				var w := generator.biome_weights(px, pz)
				var fade := inverse_lerp(PROP_FADE_START, PROP_FADE_END, w[kind["biome"]])
				if generator.hash01(cx, cz, salt + 3) >= fade:
					continue  # Thins props out towards biome borders.
				var surf := generator.surface(px, pz, w)
				if surf.y > 0.0 or surf.x < kind["height_min"] or surf.x > kind["height_max"]:
					continue  # Never in tar pits; respects the kind's height band.
				if generator.near_poi(px, pz):
					continue  # Keep camps clear.
				var variants: Array = kind["variants"]
				var variant := mini(int(generator.hash01(cx, cz, salt + 4) * variants.size()), variants.size() - 1)
				var prop_scale := lerpf(kind["scale_min"], kind["scale_max"], generator.hash01(cx, cz, salt + 5))
				var prop_basis := Basis(Vector3.UP, TAU * generator.hash01(cx, cz, salt + 6)).scaled(Vector3.ONE * prop_scale)
				var origin := Vector3(px - x0, surf.x - kind["sink"] * prop_scale, pz - z0)
				var key := Vector2i(k, variant)
				if not instances.has(key):
					instances[key] = []
				instances[key].append(Transform3D(prop_basis, origin))
				for col: Array in variants[variant]["colliders"]:
					colliders.append([origin + prop_basis * (col[0] as Vector3), col[1] * prop_scale, col[2] * prop_scale])
	return {"instances": instances, "colliders": colliders}


func _add_chunk(coord: Vector2i, data: Dictionary) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data["verts"]
	arrays[Mesh.ARRAY_NORMAL] = data["normals"]
	arrays[Mesh.ARRAY_COLOR] = data["colors"]
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var body := StaticBody3D.new()
	body.collision_layer = Unit.WORLD_MASK
	body.collision_mask = 0
	body.position = Vector3(coord.x * CHUNK_SIZE, 0.0, coord.y * CHUNK_SIZE)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _material
	body.add_child(mesh_instance)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	_add_props(body, data)
	for poi: Dictionary in data["pois"]:
		if poi["kind"] == WorldGenerator.PoiKind.CAVE:
			_add_cave_mouth(body, poi)
		else:
			_add_camp(body, poi)
	add_child(body)
	_chunks[coord] = body


func _add_props(body: StaticBody3D, data: Dictionary) -> void:
	var instances: Dictionary = data["instances"]
	for key: Vector2i in instances:
		var kind: Dictionary = _props.kinds[key.x]
		var xforms: Array = instances[key]
		var mmi := _multimesh(kind["variants"][key.y]["mesh"], xforms)
		if not kind["shadow"]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mmi)

	for col: Array in data["colliders"]:
		var cylinder := CylinderShape3D.new()
		cylinder.radius = col[1]
		cylinder.height = col[2]
		var shape := CollisionShape3D.new()
		shape.shape = cylinder
		shape.position = (col[0] as Vector3) + Vector3.UP * (col[2] * 0.5)
		body.add_child(shape)

	var pits: Array = data["pits"]
	if not pits.is_empty():
		var xforms: Array = []
		for pit: Array in pits:
			var r: float = pit[1] * 0.8
			xforms.append(Transform3D(Basis().scaled(Vector3(r, 1.0, r)), pit[0]))
		var tar := _multimesh(_props.pit_mesh, xforms)
		tar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(tar)


## Campfire (with light), tents facing the fire and a biome banner. Built on the
## main thread; POIs are rare, so plain MeshInstances are fine here.
func _add_camp(body: StaticBody3D, poi: Dictionary) -> void:
	var centre: Vector3 = poi["position"]
	var roll: float = poi["roll"]
	_add_piece(body, _props.camp_fire, centre, 0.0, 0.8, 0.6)
	_add_piece(body, _props.camp_flames, centre, 0.0, 0.0, 0.0, false)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 2.5
	light.omni_range = 12.0
	light.position = centre - body.position + Vector3.UP * 1.0
	body.add_child(light)

	var tents := 2 + int(roll * 2.0)
	for i in tents:
		var a := TAU * i / tents + roll * TAU
		var x := centre.x + cos(a) * 7.0
		var z := centre.z + sin(a) * 7.0
		# Mesh opening is +X; turn it to face the fire.
		_add_piece(body, _props.camp_tent, Vector3(x, generator.height_at(x, z) - 0.1, z), PI - a, 1.4, 1.8)
	var ba := roll * TAU + 0.6
	var bx := centre.x + cos(ba) * 3.5
	var bz := centre.z + sin(ba) * 3.5
	_add_piece(body, _props.camp_banners[poi["biome"]], Vector3(bx, generator.height_at(bx, bz) - 0.2, bz), roll * TAU, 0.15, 5.0)

	# Treasure chest across the fire from the banner, facing it.
	var cx := centre.x + cos(ba + PI) * 4.5
	var cz := centre.z + sin(ba + PI) * 4.5
	var chest := Chest.new()
	chest.position = Vector3(cx, generator.height_at(cx, cz) - 0.05, cz) - body.position
	chest.rotation.y = atan2(centre.x - cx, centre.z - cz)
	body.add_child(chest)


## Rock arch and hillock with a dark opening; the hillock and pillars are solid.
func _add_cave_mouth(body: StaticBody3D, poi: Dictionary) -> void:
	var p: Vector3 = poi["position"] + Vector3.DOWN * 0.4  # Seat it into slopes.
	var yaw: float = poi["yaw"]
	var rot := Basis(Vector3.UP, yaw)
	_add_piece(body, _props.cave_mouths[poi["biome"]], p, yaw, 0.0, 0.0)
	_add_piece(body, _props.cave_hole, p, yaw, 0.0, 0.0, false)
	_add_collider(body, p + rot * Vector3(-4.2, 0, 0), 3.4, 5.0)
	for side: float in [-1.0, 1.0]:
		_add_collider(body, p + rot * Vector3(0.6, 0, 1.8 * side), 0.8, 3.5)


## Places a mesh at a world position (yaw in radians) with an optional cylinder collider.
func _add_piece(body: StaticBody3D, mesh: Mesh, world_pos: Vector3, yaw: float,
		radius: float, height: float, shadow := true) -> void:
	var local := world_pos - body.position
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = local
	mi.rotation.y = yaw
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	if radius > 0.0:
		_add_collider(body, world_pos, radius, height)


func _add_collider(body: StaticBody3D, world_base: Vector3, radius: float, height: float) -> void:
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	var shape := CollisionShape3D.new()
	shape.shape = cylinder
	shape.position = world_base - body.position + Vector3.UP * (height * 0.5)
	body.add_child(shape)


func _multimesh(mesh: Mesh, xforms: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	return mmi


## Two clockwise (Godot front-face) triangles per grid cell.
func _build_indices() -> PackedInt32Array:
	var n := CELLS + 1
	var idx := PackedInt32Array()
	for j in CELLS:
		for i in CELLS:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	return idx


func _coord_of(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CHUNK_SIZE), floori(point.z / CHUNK_SIZE))


func _ring_distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
