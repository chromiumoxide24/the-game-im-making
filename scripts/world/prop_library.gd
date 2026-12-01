class_name PropLibrary
extends RefCounted
## Procedural low-poly props (flat-shaded, vertex-coloured placeholders) and the
## per-biome scatter rules that place them. Built once on the main thread;
## worker threads only read the rule fields of `kinds`.
##
## Mesh space: Y up, origin on the ground, metres. Each kind gets VARIANTS
## shapes from fixed seeds, so the library is identical every run.

const VARIANTS := 3

## Scatter rules, one Dictionary per kind:
##   biome, spacing (grid cell, m), chance (per cell), scale_min/max,
##   sink (m below ground, pre-scale), height_min/max (allowed ground height),
##   shadow (bool), variants: [{"mesh": ArrayMesh, "colliders": [[base, radius, height]]}]
var kinds: Array[Dictionary] = []
## Unit-radius glossy disk for tar-pit surfaces.
var pit_mesh: ArrayMesh
## Camp structures (placed by POIs, not scattered).
var camp_fire: ArrayMesh
var camp_flames: ArrayMesh
var camp_tent: ArrayMesh
var camp_banners: Array[ArrayMesh] = []  ## Indexed by Biome.Id.
## Cave entrance: rocky arch over a hillock (per biome) plus the dark opening.
var cave_mouths: Array[ArrayMesh] = []   ## Indexed by Biome.Id.
var cave_hole: ArrayMesh

const CAVE_ROCK_COLORS: Array[Color] = [
	Color(0.55, 0.50, 0.40), Color(0.30, 0.32, 0.24), Color(0.36, 0.30, 0.38), Color(0.20, 0.17, 0.17),
]

const BANNER_COLORS: Array[Color] = [
	Color(0.78, 0.70, 0.52), Color(0.32, 0.42, 0.18), Color(0.46, 0.26, 0.62), Color(0.62, 0.08, 0.06),
]

var _material: StandardMaterial3D


func _init() -> void:
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED  # Blades and fans are single triangles.
	_material.roughness = 1.0

	var ash := Biome.Id.ASH_WASTES
	var swamp := Biome.Id.SWAMP
	var wild := Biome.Id.WILDERNESS
	var tar := Biome.Id.TAR_DESERT
	#         name            biome  spacing chance scale       sink  shadow builder
	_add_kind("skeleton",     ash,   70.0,  0.45,  0.8, 1.4,  0.6,  true,  _skeleton)
	_add_kind("bones",        ash,   9.0,   0.35,  0.7, 1.3,  0.0,  false, _bones)
	_add_kind("swamp_tree",   swamp, 11.0,  0.6,   0.8, 1.3,  0.2,  true,  _swamp_tree, -0.3)
	_add_kind("log",          swamp, 16.0,  0.35,  0.8, 1.2,  0.15, true,  _log)
	_add_kind("reeds",        swamp, 4.0,   0.5,   0.8, 1.3,  0.0,  false, _reeds, -0.45, 0.3)
	_add_kind("fern",         swamp, 4.5,   0.4,   0.8, 1.4,  0.0,  false, _fern, 0.0)
	_add_kind("fan_plant",    wild,  2.8,   0.7,   0.7, 1.4,  0.0,  false, _fan_plant)
	_add_kind("bulb_trunk",   wild,  13.0,  0.45,  0.8, 1.3,  0.1,  true,  _bulb_trunk)
	_add_kind("stalks",       wild,  7.0,   0.35,  0.8, 1.3,  0.0,  true,  _stalks)
	_add_kind("dry_bush",     wild,  6.0,   0.35,  0.8, 1.4,  0.0,  false, _dry_bush)
	_add_kind("growth",       wild,  30.0,  0.4,   0.8, 1.5,  0.2,  true,  _growth)
	_add_kind("crimson",      tar,   6.0,   0.4,   0.8, 1.4,  0.0,  false, _crimson)
	_add_kind("dead_stick",   tar,   5.0,   0.35,  0.8, 1.3,  0.0,  false, _dead_stick)
	pit_mesh = _build_pit_disk()
	_build_camp_meshes()


func _add_kind(kind_name: String, biome: int, spacing: float, chance: float, scale_min: float,
		scale_max: float, sink: float, shadow: bool, builder: Callable,
		height_min := -INF, height_max := INF) -> void:
	var variants: Array[Dictionary] = []
	for v in VARIANTS:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(kind_name) + v * 977
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var colliders: Array = []
		builder.call(st, rng, colliders)
		st.generate_normals()  # No index buffer, so normals come out flat (faceted).
		var mesh := st.commit()
		mesh.surface_set_material(0, _material)
		variants.append({"mesh": mesh, "colliders": colliders})
	kinds.append({
		"name": kind_name, "biome": biome, "spacing": spacing, "chance": chance,
		"scale_min": scale_min, "scale_max": scale_max, "sink": sink, "shadow": shadow,
		"height_min": height_min, "height_max": height_max, "variants": variants,
	})


# --- Ash Wastes ------------------------------------------------------------

## Half-buried amorphous skeleton: snaking arched spine, uneven ribcage,
## lumpy skull with claw-like jaw spikes.
func _skeleton(st: SurfaceTool, rng: RandomNumberGenerator, colliders: Array) -> void:
	var bone := Color(0.84, 0.80, 0.68)
	var dark := Color(0.68, 0.63, 0.51)
	var length := rng.randf_range(8.0, 13.0)
	var arch := rng.randf_range(2.5, 4.5)
	var wiggle := rng.randf_range(0.3, 0.7)
	var segs := 9
	var spine := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in segs + 1:
		var t := float(i) / segs
		var y := sin(t * PI) * arch - 0.6 + rng.randf_range(-0.2, 0.2)  # Ends dip underground.
		spine.append(Vector3((t - 0.5) * length, y, sin(t * TAU * wiggle) * 0.8))
		radii.append(lerpf(0.42, 0.18, absf(t - 0.35) * 1.5))
	tube(st, spine, radii, 6, bone)
	for i in range(1, segs):
		blob(st, spine[i] + Vector3.UP * 0.25, Vector3(0.22, 0.3, 0.22), dark)

	var rib_count := rng.randi_range(4, 7)
	for r in rib_count:
		var t := lerpf(0.25, 0.7, float(r) / maxf(rib_count - 1, 1))
		var root := spine[int(t * segs)]
		var span := rng.randf_range(1.6, 2.8) * sin(t * PI)
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.15:
				continue  # Broken or missing rib.
			var pts := PackedVector3Array()
			var rr := PackedFloat32Array()
			for s in 6:
				var u := s / 5.0
				pts.append(root + Vector3(rng.randf_range(-0.15, 0.15), -u * (root.y + 0.8),
					sin(u * PI * 0.8) * span * side))
				rr.append(lerpf(0.16, 0.06, u))
			tube(st, pts, rr, 4, bone.lerp(dark, rng.randf() * 0.5))
			colliders.append([Vector3(pts[5].x, 0.0, pts[5].z), 0.25, 2.5])

	var head := spine[segs] + Vector3(0.6, 0.6, 0.0)
	blob(st, head, Vector3(0.9, 0.6, 0.7), bone)
	for i in 3:
		var off := (i - 1) * 0.35
		cone(st, head + Vector3(0.4, -0.2, off),
			head + Vector3(1.6, -0.9 - rng.randf() * 0.4, off * 1.7), 0.12, 4, dark)
	colliders.append([Vector3(spine[0].x, 0.0, spine[0].z), 0.45, 2.0])
	colliders.append([Vector3(head.x, 0.0, head.z), 0.8, 1.6])


## A few loose bones lying on the ground.
func _bones(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	var bone := Color(0.82, 0.78, 0.66)
	for i in rng.randi_range(2, 3):
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var c := Vector3(rng.randf_range(-0.6, 0.6), 0.05, rng.randf_range(-0.6, 0.6))
		var half := rng.randf_range(0.25, 0.5)
		tube(st, PackedVector3Array([c - dir * half, c + dir * half]),
			PackedFloat32Array([0.05, 0.05]), 4, bone)
		blob(st, c - dir * half, Vector3.ONE * 0.08, bone, 2, 4)
		blob(st, c + dir * half, Vector3.ONE * 0.08, bone, 2, 4)


# --- Swamp -----------------------------------------------------------------

## Gnarled tree: leaning trunk, flared roots, droopy canopy lumps with hanging moss.
func _swamp_tree(st: SurfaceTool, rng: RandomNumberGenerator, colliders: Array) -> void:
	var bark := Color(0.20, 0.16, 0.10)
	var leaf := Color(0.22, 0.26, 0.12)
	var moss := Color(0.38, 0.40, 0.22)
	var height := rng.randf_range(6.0, 9.0)
	var trunk := PackedVector3Array()
	var radii := PackedFloat32Array()
	var lean := Vector3.ZERO
	for i in 5:
		var t := i / 4.0
		lean += Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)) * t
		trunk.append(Vector3(0.0, -0.3 + t * height, 0.0) + lean)
		radii.append(lerpf(0.75, 0.3, t))
	tube(st, trunk, radii, 6, bark)

	for i in rng.randi_range(4, 5):
		var a := TAU * i / 5.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		tube(st, PackedVector3Array([Vector3(0, 0.9, 0) + out * 0.3, out * 1.2 + Vector3.UP * 0.3, out * 2.1 + Vector3.DOWN * 0.3]),
			PackedFloat32Array([0.3, 0.2, 0.08]), 4, bark)

	var tops: Array[Vector3] = [trunk[4]]
	for i in rng.randi_range(3, 4):
		var start := trunk[rng.randi_range(2, 3)]
		var a := rng.randf() * TAU
		var tip := start + Vector3(cos(a) * rng.randf_range(2.0, 3.2), rng.randf_range(0.8, 1.8), sin(a) * rng.randf_range(2.0, 3.2))
		tube(st, PackedVector3Array([start, start.lerp(tip, 0.5) + Vector3.UP * 0.4, tip]),
			PackedFloat32Array([0.22, 0.14, 0.07]), 4, bark)
		tops.append(tip)
	for top in tops:
		var r := Vector3(rng.randf_range(1.6, 2.4), rng.randf_range(0.8, 1.2), rng.randf_range(1.6, 2.4))
		blob(st, top, r, leaf.lerp(moss, rng.randf() * 0.4), 3, 7)
		for m in 3:
			var a := rng.randf() * TAU
			var base := top + Vector3(cos(a) * r.x * 0.7, -r.y * 0.4, sin(a) * r.z * 0.7)
			cone(st, base, base + Vector3.DOWN * rng.randf_range(1.0, 2.0), 0.05, 3, moss)
	colliders.append([Vector3.ZERO, 0.65, 6.0])


## Fallen, half-sunk log with two broken stubs.
func _log(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	var bark := Color(0.24, 0.19, 0.12)
	var half := rng.randf_range(2.0, 3.5)
	var r := rng.randf_range(0.35, 0.45)
	var bend := rng.randf_range(-0.4, 0.4)
	tube(st, PackedVector3Array([Vector3(-half, r, 0), Vector3(0, r + 0.1, bend), Vector3(half, r, 0)]),
		PackedFloat32Array([r, r * 0.95, r * 0.8]), 6, bark)
	for i in 2:
		var x := rng.randf_range(-half * 0.6, half * 0.6)
		tube(st, PackedVector3Array([Vector3(x, r * 1.5, 0), Vector3(x + 0.2, r * 1.5 + 0.7, rng.randf_range(-0.3, 0.3))]),
			PackedFloat32Array([0.1, 0.04]), 3, bark)


## Cluster of tall thin reed blades.
func _reeds(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	var green := Color(0.35, 0.38, 0.18)
	for i in rng.randi_range(8, 14):
		var base := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5))
		var tip := base + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(1.0, 1.8), rng.randf_range(-0.3, 0.3))
		cone(st, base, tip, 0.03, 3, green.lerp(Color(0.45, 0.42, 0.22), rng.randf()))


## Low drooping fern fan.
func _fern(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	fan(st, rng, Vector3(0, 0.25, 0), rng.randf_range(0.6, 0.8), rng.randi_range(7, 9), 0.1, 0.35,
		Color(0.20, 0.30, 0.12))


# --- Wilderness ------------------------------------------------------------

const WILD_FOLIAGE: Array[Color] = [
	Color(0.32, 0.22, 0.46), Color(0.40, 0.30, 0.52), Color(0.26, 0.16, 0.34), Color(0.24, 0.21, 0.42),
]


## Signature umbrella plant: thin stalks topped with radial fans of long blades.
func _fan_plant(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	var stem := Color(0.25, 0.15, 0.25)
	for i in rng.randi_range(1, 3):
		var base := Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
		var top := base + Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(0.2, 0.9), rng.randf_range(-0.15, 0.15))
		tube(st, PackedVector3Array([base, top]), PackedFloat32Array([0.03, 0.02]), 3, stem)
		fan(st, rng, top, rng.randf_range(0.5, 0.9), rng.randi_range(9, 13), 0.05,
			rng.randf_range(0.25, 0.45), WILD_FOLIAGE[rng.randi() % WILD_FOLIAGE.size()])


## Bulbous tan trunk tapering up to a dark frond fan.
func _bulb_trunk(st: SurfaceTool, rng: RandomNumberGenerator, colliders: Array) -> void:
	var bulb := Color(0.58, 0.40, 0.32)
	var height := rng.randf_range(3.0, 5.0)
	blob(st, Vector3(0, 0.6, 0), Vector3(1.0, 0.9, 1.0) * rng.randf_range(0.9, 1.2), bulb, 4, 8)
	var top := Vector3(rng.randf_range(-0.4, 0.4), height, rng.randf_range(-0.4, 0.4))
	tube(st, PackedVector3Array([Vector3(0, 1.0, 0), top * Vector3(0.5, 0.6, 0.5), top]),
		PackedFloat32Array([0.45, 0.28, 0.15]), 6, bulb.darkened(0.1))
	fan(st, rng, top, rng.randf_range(1.2, 1.8), 10, 0.1, 0.7, Color(0.24, 0.14, 0.26))
	colliders.append([Vector3.ZERO, 0.9, 3.0])


## Tall thin purple stalks with small bulbs at the tips.
func _stalks(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	var stalk := Color(0.30, 0.18, 0.30)
	for i in rng.randi_range(3, 5):
		var base := Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4))
		var h := rng.randf_range(2.0, 4.0)
		var bow := Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4))
		var top := base + bow + Vector3.UP * h
		tube(st, PackedVector3Array([base, base + bow * 0.3 + Vector3.UP * h * 0.5, top]),
			PackedFloat32Array([0.06, 0.04, 0.02]), 3, stalk)
		blob(st, top, Vector3.ONE * 0.1, Color(0.60, 0.25, 0.45), 2, 4)


## Dried tan bush: a burst of thin spikes.
func _dry_bush(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	var straw := Color(0.55, 0.45, 0.30)
	for i in rng.randi_range(25, 40):
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1.0), rng.randf_range(-1, 1)).normalized()
		var base := Vector3(0, 0.1, 0)
		cone(st, base, base + dir * rng.randf_range(0.6, 1.2), 0.02, 3, straw.lerp(Color(0.40, 0.32, 0.22), rng.randf()))


## Odd blue-grey stone/bone growth: stacked lumps with a couple of spikes.
func _growth(st: SurfaceTool, rng: RandomNumberGenerator, colliders: Array) -> void:
	var stone := Color(0.28, 0.34, 0.36)
	var y := 0.0
	for i in rng.randi_range(3, 5):
		var r := Vector3(rng.randf_range(0.4, 0.8), rng.randf_range(0.35, 0.6), rng.randf_range(0.4, 0.8)) * (1.0 - i * 0.12)
		var c := Vector3(rng.randf_range(-0.2, 0.2), y + r.y * 0.8, rng.randf_range(-0.2, 0.2))
		blob(st, c, r, stone.lerp(Color(0.40, 0.46, 0.46), rng.randf()), 3, 6)
		y = c.y + r.y * 0.6
	for i in 2:
		var a := rng.randf() * TAU
		var base := Vector3(cos(a) * 0.4, y * 0.6, sin(a) * 0.4)
		cone(st, base, base + Vector3(cos(a), 1.2, sin(a)) * 0.8, 0.1, 4, stone)
	colliders.append([Vector3.ZERO, 0.6, 2.0])


# --- Tar Desert ------------------------------------------------------------

## Crimson spiky tuft, either on the ground or atop a pale stem.
func _crimson(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	var centre := Vector3.ZERO
	if rng.randf() < 0.6:
		centre = Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(0.4, 1.2), rng.randf_range(-0.1, 0.1))
		tube(st, PackedVector3Array([Vector3.ZERO, centre]), PackedFloat32Array([0.025, 0.015]), 3, Color(0.80, 0.76, 0.68))
	for i in rng.randi_range(10, 16):
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.3, 1.2), rng.randf_range(-1, 1)).normalized()
		cone(st, centre, centre + dir * rng.randf_range(0.3, 0.7), 0.04, 3,
			Color(0.72, 0.05, 0.04).lerp(Color(0.88, 0.14, 0.06), rng.randf()))


## A few thin bleached dead sticks.
func _dead_stick(st: SurfaceTool, rng: RandomNumberGenerator, _colliders: Array) -> void:
	for i in rng.randi_range(1, 3):
		var base := Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
		var top := base + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(1.5, 3.0), rng.randf_range(-0.3, 0.3))
		tube(st, PackedVector3Array([base, base.lerp(top, 0.5) + Vector3(0.08, 0, 0.05), top]),
			PackedFloat32Array([0.03, 0.02, 0.01]), 3, Color(0.85, 0.82, 0.74))


# --- Camps -------------------------------------------------------------------

func _build_camp_meshes() -> void:
	camp_fire = _single(_campfire)
	camp_tent = _single(_tent)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.vertex_color_use_as_albedo = true
	flame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	camp_flames = _single(_flames, flame_mat)
	for color in BANNER_COLORS:
		camp_banners.append(_single(_banner.bind(color)))
	for color in CAVE_ROCK_COLORS:
		cave_mouths.append(_single(_cave_mouth.bind(color)))
	var hole_mat := StandardMaterial3D.new()
	hole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hole_mat.albedo_color = Color.BLACK
	hole_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cave_hole = _single(_cave_opening, hole_mat)


## Builds one mesh from a builder taking (st, rng), with a fixed seed.
func _single(builder: Callable, material: Material = null) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st, rng)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, material if material != null else _material)
	return mesh


## Ring of stones around crossed logs.
func _campfire(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for i in 9:
		var a := TAU * i / 9.0
		blob(st, Vector3(cos(a) * 0.75, 0.1, sin(a) * 0.75), Vector3(0.22, 0.16, 0.2),
			Color(0.32, 0.30, 0.28).lerp(Color(0.45, 0.42, 0.38), rng.randf()), 2, 5)
	for i in 3:
		var a := TAU * i / 3.0 + 0.3
		var d := Vector3(cos(a), 0.0, sin(a))
		tube(st, PackedVector3Array([d * 0.55 + Vector3.UP * 0.05, Vector3.UP * 0.45]),
			PackedFloat32Array([0.07, 0.05]), 4, Color(0.18, 0.12, 0.08))


func _flames(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for i in 5:
		var a := TAU * i / 5.0
		var base := Vector3(cos(a) * 0.18, 0.15, sin(a) * 0.18)
		cone(st, base, base * 0.3 + Vector3.UP * rng.randf_range(0.7, 1.1), 0.14, 4,
			Color(1.0, 0.45, 0.1).lerp(Color(1.0, 0.8, 0.3), rng.randf()))


## A-frame hide tent, open at the front (+X faces the fire once rotated).
func _tent(st: SurfaceTool, _rng: RandomNumberGenerator) -> void:
	var hide := Color(0.48, 0.38, 0.26)
	var h := 1.7
	var half_len := 1.4
	var half_w := 1.2
	var ridge_b := Vector3(-half_len, h, 0)
	var ridge_f := Vector3(half_len, h, 0)
	st.set_color(hide)
	for side: float in [-1.0, 1.0]:
		var foot_b := Vector3(-half_len, 0, half_w * side)
		var foot_f := Vector3(half_len, 0, half_w * side)
		tri(st, ridge_b, ridge_f, foot_f)
		tri(st, ridge_b, foot_f, foot_b)
	st.set_color(hide.darkened(0.2))
	tri(st, ridge_b, Vector3(-half_len, 0, half_w), Vector3(-half_len, 0, -half_w))  # Closed back.
	for x: float in [-half_len, half_len]:
		tube(st, PackedVector3Array([Vector3(x, 0, 0), Vector3(x, h + 0.25, 0)]),
			PackedFloat32Array([0.05, 0.04]), 3, Color(0.25, 0.18, 0.12))


## Tall pole with a tattered three-strip flag, visible through the fog.
func _banner(st: SurfaceTool, rng: RandomNumberGenerator, color: Color) -> void:
	var top := 5.0
	tube(st, PackedVector3Array([Vector3.ZERO, Vector3.UP * top]), PackedFloat32Array([0.07, 0.05]), 4,
		Color(0.22, 0.16, 0.10))
	for i in 3:
		var z0 := 0.1 + i * 0.4
		var z1 := z0 + 0.38
		var drop := rng.randf_range(1.4, 2.0)
		st.set_color(color.darkened(rng.randf() * 0.25))
		tri(st, Vector3(0, top - 0.1, z0), Vector3(0, top - 0.1, z1), Vector3(0.1, top - drop, z1))
		tri(st, Vector3(0, top - 0.1, z0), Vector3(0.1, top - drop, z1), Vector3(0.05, top - drop + 0.3, z0))


## Rock arch (opening faces +X) in front of a hillock the cave runs into.
func _cave_mouth(st: SurfaceTool, rng: RandomNumberGenerator, color: Color) -> void:
	var rock := func() -> Color: return color.lerp(color.darkened(0.3), rng.randf())
	blob(st, Vector3(-4.0, 1.2, 0), Vector3(4.2, 3.6, 4.6), rock.call(), 4, 8)  # Front face at x≈0.2.
	for side: float in [-1.0, 1.0]:
		blob(st, Vector3(0.6, 0.8, 1.8 * side), Vector3(1.0, 1.3, 0.9), rock.call(), 3, 6)
		blob(st, Vector3(0.5, 2.2, 1.6 * side), Vector3(0.9, 0.9, 0.8), rock.call(), 3, 6)
		blob(st, Vector3(0.5, 3.3, 0.7 * side), Vector3(1.1, 0.7, 1.0), rock.call(), 3, 6)


## Black opening filling the arch.
func _cave_opening(st: SurfaceTool, _rng: RandomNumberGenerator) -> void:
	st.set_color(Color.BLACK)
	tri(st, Vector3(0.4, -0.2, -1.3), Vector3(0.4, -0.2, 1.3), Vector3(0.4, 3.0, 1.0))
	tri(st, Vector3(0.4, -0.2, -1.3), Vector3(0.4, 3.0, 1.0), Vector3(0.4, 3.0, -1.0))


func _build_pit_disk() -> ArrayMesh:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.015, 0.015, 0.02)
	mat.roughness = 0.06
	mat.metallic = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var sides := 16
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		tri(st, Vector3.ZERO, Vector3(cos(a0), 0, sin(a0)), Vector3(cos(a1), 0, sin(a1)))
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


# --- Primitives ------------------------------------------------------------
# Static so other generators (e.g. CaveInterior) build with the same toolkit.

static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Open tube along a polyline, one ring per point.
static func tube(st: SurfaceTool, pts: PackedVector3Array, radii: PackedFloat32Array, sides: int, color: Color) -> void:
	st.set_color(color)
	var rings: Array[PackedVector3Array] = []
	for i in pts.size():
		var dir := (pts[i] - pts[i - 1]) if i == pts.size() - 1 else (pts[i + 1] - pts[i])
		dir = dir.normalized()
		var u := dir.cross(Vector3.UP)
		if u.length_squared() < 0.01:
			u = dir.cross(Vector3.RIGHT)
		u = u.normalized()
		var v := dir.cross(u)
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * k / sides
			ring.append(pts[i] + (u * cos(a) + v * sin(a)) * radii[i])
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			tri(st, rings[i][k], rings[i + 1][k], rings[i + 1][k2])
			tri(st, rings[i][k], rings[i + 1][k2], rings[i][k2])


## Low-poly ellipsoid.
static func blob(st: SurfaceTool, c: Vector3, r: Vector3, color: Color, lat := 3, lon := 6) -> void:
	st.set_color(color)
	var top := c + Vector3.UP * r.y
	var bottom := c + Vector3.DOWN * r.y
	var rings: Array[PackedVector3Array] = []
	for i in range(1, lat):
		var t := PI * i / lat
		var ring := PackedVector3Array()
		for j in lon:
			var p := TAU * j / lon
			ring.append(c + Vector3(sin(t) * cos(p) * r.x, cos(t) * r.y, sin(t) * sin(p) * r.z))
		rings.append(ring)
	for j in lon:
		var j2 := (j + 1) % lon
		tri(st, top, rings[0][j2], rings[0][j])
		tri(st, bottom, rings[-1][j], rings[-1][j2])
		for i in rings.size() - 1:
			tri(st, rings[i][j], rings[i][j2], rings[i + 1][j2])
			tri(st, rings[i][j], rings[i + 1][j2], rings[i + 1][j])


## Open cone from a base ring to a point (spikes, blades, moss strands).
static func cone(st: SurfaceTool, base: Vector3, tip: Vector3, radius: float, sides: int, color: Color) -> void:
	st.set_color(color)
	var dir := (tip - base).normalized()
	var u := dir.cross(Vector3.UP)
	if u.length_squared() < 0.01:
		u = dir.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := dir.cross(u)
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		tri(st, base + (u * cos(a0) + v * sin(a0)) * radius, tip, base + (u * cos(a1) + v * sin(a1)) * radius)


## Radial fan of separate leaf blades that widen, then taper and arch down.
## `width` is the half-width at the blade's widest point.
static func fan(st: SurfaceTool, rng: RandomNumberGenerator, centre: Vector3, radius: float, blades: int,
		width: float, droop: float, color: Color) -> void:
	for b in blades:
		var a := TAU * b / blades + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var mid := centre + dir * radius * 0.55 + Vector3.UP * droop * 0.1
		var tip := centre + dir * radius * rng.randf_range(0.85, 1.1) + Vector3.DOWN * droop
		st.set_color(color.lerp(color.lightened(0.25), rng.randf()))
		tri(st, centre, mid + side * width, mid - side * width)
		tri(st, mid + side * width, tip, mid - side * width)
