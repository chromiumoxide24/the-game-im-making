class_name CaveInterior
extends Node3D
## A cave interior generated from a seed. Random walkers carve connected
## tunnels and chambers on a grid; open cells are meshed as one faceted rock
## shell (floor, walls, ceiling) sharing jittered corners, so it's watertight.
## Glowing crystals light it, packs wait in the deepest chambers, and a shaft
## of daylight marks the exit. Built far below the overworld (no scene change).

const ORIGIN := Vector3(0.0, -1000.0, 0.0)
const SIZE := 44                 ## Grid cells per side (solid border kept).
const CELL := 3.0                ## Metres per cell.
const CEILING := 5.5
const WALKERS := 4
const WALK_STEPS := 140
const PACK_MIN_DEPTH := 10       ## Grid steps from the entrance before packs appear.
const MAX_PACKS := 3
const PACK_SPACING := 8          ## Minimum grid distance between packs.
const EXIT_RADIUS := 3.0
const CRYSTAL_CLUSTERS := 14
const STALAGMITES := 22
const STALACTITES := 28

const FLOOR_COLORS: Array[Color] = [
	Color(0.42, 0.38, 0.30), Color(0.22, 0.24, 0.16), Color(0.30, 0.24, 0.32), Color(0.11, 0.10, 0.11),
]
const WALL_COLORS: Array[Color] = [
	Color(0.34, 0.31, 0.25), Color(0.18, 0.20, 0.14), Color(0.25, 0.20, 0.28), Color(0.17, 0.14, 0.14),
]
const GLOW_COLORS: Array[Color] = [
	Color(1.0, 0.85, 0.55), Color(0.5, 1.0, 0.4), Color(0.75, 0.45, 1.0), Color(1.0, 0.28, 0.15),
]

## Set before adding to the tree.
var cave_seed := 0
var biome := 0

## Filled in _ready (global positions).
var start_position: Vector3
var exit_position: Vector3
## Debug: a spot a few cells up the tunnel from each pack (global).
var pack_approaches: Array[Vector3] = []

var _open := PackedByteArray()
var _rng := RandomNumberGenerator.new()
var _start := Vector2i.ZERO
var _chambers: Array[Vector2i] = []


func _ready() -> void:
	position = ORIGIN  # Before any children, so their spawn points come out global-correct.
	_rng.seed = cave_seed
	_carve()
	_build_shell()
	_build_props()
	_build_exit()
	_spawn_packs()


func is_near_exit(point: Vector3) -> bool:
	return Vector2(point.x - exit_position.x, point.z - exit_position.z).length() < EXIT_RADIUS


# --- Layout ------------------------------------------------------------------

func _carve() -> void:
	_open.resize(SIZE * SIZE)
	_open.fill(0)
	_start = Vector2i(4, SIZE >> 1)
	_disc(_start, 2)
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0)]
	for w in WALKERS:
		var pos := _start
		var dir := Vector2i(1, 0)
		for s in WALK_STEPS:
			if _rng.randf() < 0.25:
				# Mostly random turns, with a pull deeper into the cave.
				dir = dirs[_rng.randi_range(0, 3)] if _rng.randf() < 0.7 else Vector2i(1, 0)
			pos = Vector2i(clampi(pos.x + dir.x, 3, SIZE - 4), clampi(pos.y + dir.y, 3, SIZE - 4))
			_disc(pos, 1)
			if _rng.randf() < 0.03:
				_disc(pos, _rng.randi_range(3, 4))
				_chambers.append(pos)
		_disc(pos, 3)  # Every tunnel ends in a chamber.
		_chambers.append(pos)


## Opens a rough disc of cells, never touching the outer border.
func _disc(c: Vector2i, r: int) -> void:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := c.x + dx
			var z := c.y + dz
			if dx * dx + dz * dz <= r * r + r and x >= 1 and z >= 1 and x <= SIZE - 2 and z <= SIZE - 2:
				_open[z * SIZE + x] = 1


func _is_open(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < SIZE and c.y < SIZE and _open[c.y * SIZE + c.x] == 1


func _cell_center(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, 0.0, (c.y + 0.5) * CELL)


## Shared, jittered grid corner; floor/ceiling/walls all use these, so seams close.
func _corner(i: int, j: int, ceiling: bool) -> Vector3:
	var jx := (_h(i, j, 3) - 0.5) * 1.2
	var jz := (_h(i, j, 4) - 0.5) * 1.2
	var y := CEILING + (_h(i, j, 2) - 0.5) * 2.0 if ceiling else (_h(i, j, 1) - 0.5) * 0.5
	return Vector3(i * CELL + jx, y, j * CELL + jz)


func _h(a: int, b: int, c: int) -> float:
	return WorldGenerator.hash_mix(cave_seed, a, b, c)


# --- Geometry ----------------------------------------------------------------

func _build_shell() -> void:
	var floor_color := FLOOR_COLORS[biome]
	var wall_color := WALL_COLORS[biome]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in SIZE:
		for i in SIZE:
			if not _is_open(Vector2i(i, j)):
				continue
			var f00 := _corner(i, j, false)
			var f10 := _corner(i + 1, j, false)
			var f01 := _corner(i, j + 1, false)
			var f11 := _corner(i + 1, j + 1, false)
			var c00 := _corner(i, j, true)
			var c10 := _corner(i + 1, j, true)
			var c01 := _corner(i, j + 1, true)
			var c11 := _corner(i + 1, j + 1, true)
			st.set_color(_shade(floor_color, _h(i, j, 9)))
			PropLibrary.tri(st, f00, f10, f01)
			PropLibrary.tri(st, f10, f11, f01)
			st.set_color(_shade(wall_color.darkened(0.35), _h(i, j, 10)))
			PropLibrary.tri(st, c00, c01, c10)
			PropLibrary.tri(st, c10, c01, c11)
			st.set_color(_shade(wall_color, _h(i, j, 11)))
			if not _is_open(Vector2i(i, j - 1)):
				_quad(st, f00, f10, c10, c00)
			if not _is_open(Vector2i(i, j + 1)):
				_quad(st, f01, f11, c11, c01)
			if not _is_open(Vector2i(i - 1, j)):
				_quad(st, f00, f01, c01, c00)
			if not _is_open(Vector2i(i + 1, j)):
				_quad(st, f10, f11, c11, c10)
	st.generate_normals()
	var mesh := st.commit()

	var mat := GameMaterials.noise_material(Color(0.72, 0.72, 0.72), Color.WHITE, 0.1)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Viewed from inside; winding varies.
	var shell := MeshInstance3D.new()
	shell.mesh = mesh
	shell.material_override = mat
	add_child(shell)

	var body := StaticBody3D.new()
	body.collision_layer = Unit.WORLD_MASK
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var trimesh := mesh.create_trimesh_shape()
	trimesh.backface_collision = true  # Solid from either side, whatever the winding.
	shape.shape = trimesh
	body.add_child(shape)
	add_child(body)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	PropLibrary.tri(st, a, b, c)
	PropLibrary.tri(st, a, c, d)


func _shade(color: Color, t: float) -> Color:
	var k := 0.85 + 0.3 * t
	return Color(color.r * k, color.g * k, color.b * k)


func _build_props() -> void:
	var near_wall: Array[Vector2i] = []
	var interior: Array[Vector2i] = []
	for j in SIZE:
		for i in SIZE:
			var c := Vector2i(i, j)
			if not _is_open(c) or (c - _start).length() < 4.0:
				continue
			var walled := not (_is_open(c + Vector2i.LEFT) and _is_open(c + Vector2i.RIGHT)
				and _is_open(c + Vector2i.UP) and _is_open(c + Vector2i.DOWN))
			(near_wall if walled else interior).append(c)
	_shuffle(near_wall)
	_shuffle(interior)

	var glow := GLOW_COLORS[biome]
	var crystal_st := SurfaceTool.new()
	crystal_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in near_wall.slice(0, CRYSTAL_CLUSTERS):
		var base := _cell_center(c)
		for k in _rng.randi_range(3, 5):
			var dir := Vector3(_rng.randf_range(-0.6, 0.6), 1.0, _rng.randf_range(-0.6, 0.6)).normalized()
			var foot := base + Vector3(_rng.randf_range(-0.6, 0.6), 0.0, _rng.randf_range(-0.6, 0.6))
			PropLibrary.cone(crystal_st, foot, foot + dir * _rng.randf_range(0.6, 1.6), _rng.randf_range(0.12, 0.25), 4,
				glow.lerp(Color.WHITE, _rng.randf() * 0.3))
		var light := OmniLight3D.new()
		light.light_color = glow
		light.light_energy = 1.4
		light.omni_range = 7.0
		light.position = base + Vector3.UP * 0.9
		add_child(light)
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crystal_mat.vertex_color_use_as_albedo = true
	_add_mesh(crystal_st, crystal_mat, false)

	var rock_st := SurfaceTool.new()
	rock_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock := WALL_COLORS[biome]
	var body := StaticBody3D.new()
	body.collision_layer = Unit.WORLD_MASK
	body.collision_mask = 0
	add_child(body)
	for c in interior.slice(0, STALAGMITES):
		var base := _cell_center(c) + Vector3(_rng.randf_range(-0.8, 0.8), -0.2, _rng.randf_range(-0.8, 0.8))
		var h := _rng.randf_range(1.0, 2.8)
		PropLibrary.cone(rock_st, base, base + Vector3.UP * h, _rng.randf_range(0.35, 0.6), 5, _shade(rock, _rng.randf()))
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.4
		cylinder.height = h
		var shape := CollisionShape3D.new()
		shape.shape = cylinder
		shape.position = base + Vector3.UP * (h * 0.5)
		body.add_child(shape)
	for c in interior.slice(STALAGMITES, STALAGMITES + STALACTITES):
		var top := _cell_center(c) + Vector3(_rng.randf_range(-1.0, 1.0), CEILING + 0.5, _rng.randf_range(-1.0, 1.0))
		PropLibrary.cone(rock_st, top, top + Vector3.DOWN * _rng.randf_range(0.8, 2.0), _rng.randf_range(0.25, 0.45), 5,
			_shade(rock.darkened(0.2), _rng.randf()))
	var rock_mat := StandardMaterial3D.new()
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.vertex_color_is_srgb = true
	rock_mat.roughness = 1.0
	_add_mesh(rock_st, rock_mat, true)


func _add_mesh(st: SurfaceTool, mat: Material, shadow: bool) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Daylight shaft at the back of the entrance chamber (always open: inside the
## start disc); the player arrives 12 m further in, facing away from it.
func _build_exit() -> void:
	var p := _cell_center(_start + Vector2i(-2, 0))
	exit_position = ORIGIN + p
	start_position = ORIGIN + _cell_center(_start + Vector2i(2, 0)) + Vector3.UP * 0.5

	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft_mat.albedo_color = Color(0.95, 0.9, 0.75, 0.14)  # Back-culled: invisible from inside it.
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.3
	cylinder.bottom_radius = 1.3
	cylinder.height = CEILING + 1.0
	var shaft := MeshInstance3D.new()
	shaft.mesh = cylinder
	shaft.material_override = shaft_mat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shaft.position = p + Vector3.UP * (CEILING * 0.5)
	add_child(shaft)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.95, 0.85)
	light.light_energy = 2.5
	light.omni_range = 14.0
	light.position = p + Vector3.UP * 2.0
	add_child(light)


# --- Enemies -----------------------------------------------------------------

## Packs in the deepest chambers (by walking distance), spaced apart.
func _spawn_packs() -> void:
	var depth := _distances_from_start()
	var candidates: Array[Vector2i] = []
	for c in _chambers:
		if depth.get(c, 0) >= PACK_MIN_DEPTH and not candidates.has(c):
			candidates.append(c)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return depth[a] > depth[b])
	var picks: Array[Vector2i] = []
	for c in candidates:
		if picks.size() >= MAX_PACKS:
			break
		var spaced := true
		for p in picks:
			if (c - p).length() < PACK_SPACING:
				spaced = false
				break
		if spaced:
			picks.append(c)

	if not picks.is_empty():  # Reward in the deepest chamber, ringed by its pack.
		var chest := Chest.new()
		chest.position = _cell_center(picks[0])
		add_child(chest)
	for n in picks.size():
		var centre := picks[n]
		pack_approaches.append(ORIGIN + _cell_center(_step_back(centre, depth, 6)) + Vector3.UP * 0.5)
		var templates := EnemyBook.pack_for(biome, _h(centre.x, centre.y, 12))
		var level := LevelRules.pack_level(biome, _h(centre.x, centre.y, 13), true)
		for i in templates.size():
			var a := TAU * i / templates.size()
			var spot := _cell_center(centre) + Vector3(cos(a), 0.0, sin(a)) * 3.5
			var cell := Vector2i(floori(spot.x / CELL), floori(spot.z / CELL))
			if not _is_open(cell):
				spot = _cell_center(centre)
			var e := EnemyBook.create(templates[i], spot + Vector3.UP * 0.3, level)
			e.pack_id = StringName("cave_%d_%d" % [cave_seed, n])
			add_child(e)


## The cell `steps` moves back toward the entrance along the shortest path.
func _step_back(c: Vector2i, depth: Dictionary, steps: int) -> Vector2i:
	for s in steps:
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if depth.get(c + d, 1 << 30) < depth[c]:
				c += d
				break
	return c


## Breadth-first walking distance (in cells) from the entrance to every open cell.
func _distances_from_start() -> Dictionary:
	var dist := {_start: 0}
	var queue: Array[Vector2i] = [_start]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + d
			if _is_open(n) and not dist.has(n):
				dist[n] = dist[c] + 1
				queue.append(n)
	return dist


func _shuffle(cells: Array[Vector2i]) -> void:
	for i in range(cells.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp := cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
