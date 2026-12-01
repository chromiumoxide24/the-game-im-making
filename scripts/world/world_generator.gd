class_name WorldGenerator
extends RefCounted
## Deterministic terrain and biome sampling. Every query is a pure function of
## (seed, x, z), so chunks can be generated in any order, on any thread, and
## rebuilt identically later. A save only needs the seed.
##
## Biome layout: two low-frequency noise fields split the world by the sign of
## each (A x B quadrants), which gives each biome roughly 25% of the area.
## Blend weights come from how close A and B are to zero. Swap biome_weights()
## for a painted-map lookup later; nothing else depends on how it's derived.

enum Hazard { NONE, WATER, TAR }
enum PoiKind { CAMP, CAVE }

const WORLD_HALF_SIZE := 2000.0
const WATER_LEVEL := 0.0
const MAX_WATER_DEPTH := 0.5     ## Ground never dips deeper than this: no swimming.
const BIOME_FREQUENCY := 0.0012  ## ~800 m regions.
const BLEND_WIDTH := 0.2         ## Noise units either side of a border; ~50-100 m.
const WADE_DEPTH := 0.08         ## Feet this far below the water line count as wading.

const TAR_PIT_SPACING := 24.0    ## One candidate pit per grid cell.
const TAR_PIT_CHANCE := 0.4
const TAR_PIT_DEPTH := 0.8       ## Bowl depth at the centre.
const TAR_SURFACE_DROP := 0.3    ## Tar surface sits this far below the rim.
const TAR_HAZARD_THRESHOLD := 0.35

const POI_SPACING := 150.0       ## One candidate point of interest per grid cell.
const POI_CHANCE := 0.6
const POI_MIN_WEIGHT := 0.75     ## POIs sit well inside a single biome.
const POI_CLEARANCE := 13.0      ## No scattered props within this radius of a POI.
const CAVE_SHARE := 0.35         ## Fraction of POIs that are caves rather than camps.
const CAVE_MOUTH_OFFSET := 3.0   ## Interaction point in front of a cave's arch.
## Anything below this height is a cave interior (built under the overworld).
const INTERIOR_CUTOFF := -100.0

const ASH_LOW := Color(0.33, 0.29, 0.20)
const ASH_HIGH := Color(0.50, 0.46, 0.33)
const SWAMP_LOW := Color(0.17, 0.17, 0.11)
const SWAMP_HIGH := Color(0.29, 0.27, 0.17)
const WILD_LOW := Color(0.18, 0.12, 0.17)
const WILD_HIGH := Color(0.32, 0.21, 0.29)
const WILD_RUST := Color(0.36, 0.09, 0.06)
const TAR_LOW := Color(0.05, 0.05, 0.065)
const TAR_HIGH := Color(0.12, 0.115, 0.135)
const TAR_RISER := Color(0.30, 0.22, 0.19)
const TAR_PIT_STAIN := Color(0.02, 0.02, 0.025)

## The generator for the running world; null outside it (e.g. the sandbox).
## Units read it for terrain hazards.
static var active: WorldGenerator

var seed_value: int

var _biome_a: FastNoiseLite
var _biome_b: FastNoiseLite
var _dunes: FastNoiseLite
var _dune_ridges: FastNoiseLite
var _hills: FastNoiseLite
var _rugged: FastNoiseLite
var _marsh: FastNoiseLite
var _detail: FastNoiseLite
var _streaks: FastNoiseLite


func _init(world_seed: int) -> void:
	seed_value = world_seed
	_biome_a = _noise(1, BIOME_FREQUENCY, 3)
	_biome_b = _noise(2, BIOME_FREQUENCY, 3)
	_dunes = _noise(3, 0.006, 2)
	_dune_ridges = _noise(9, 0.011, 2)
	_hills = _noise(4, 0.009, 3)
	_rugged = _noise(5, 0.007, 3)
	_marsh = _noise(6, 0.025, 2)
	_detail = _noise(7, 0.06, 2)
	_streaks = _noise(8, 0.02, 1)


## Blend weights indexed by Biome.Id; always sum to 1.
func biome_weights(x: float, z: float) -> PackedFloat32Array:
	var a := smoothstep(-BLEND_WIDTH, BLEND_WIDTH, _biome_a.get_noise_2d(x, z))
	var b := smoothstep(-BLEND_WIDTH, BLEND_WIDTH, _biome_b.get_noise_2d(x, z))
	var w := PackedFloat32Array()
	w.resize(Biome.COUNT)
	w[Biome.Id.ASH_WASTES] = a * b
	w[Biome.Id.SWAMP] = (1.0 - a) * b
	w[Biome.Id.WILDERNESS] = a * (1.0 - b)
	w[Biome.Id.TAR_DESERT] = (1.0 - a) * (1.0 - b)
	return w


## Ground height and tar-pit factor at (x, z), given that point's biome weights.
func surface(x: float, z: float, w: PackedFloat32Array) -> Vector2:
	var h := 0.0
	if w[Biome.Id.ASH_WASTES] > 0.0:
		h += w[Biome.Id.ASH_WASTES] * _ash_height(x, z)
	if w[Biome.Id.SWAMP] > 0.0:
		h += w[Biome.Id.SWAMP] * _swamp_height(x, z)
	if w[Biome.Id.WILDERNESS] > 0.0:
		h += w[Biome.Id.WILDERNESS] * _wild_height(x, z)
	if w[Biome.Id.TAR_DESERT] > 0.0:
		h += w[Biome.Id.TAR_DESERT] * _tar_height(x, z)
	var pit := 0.0
	if w[Biome.Id.TAR_DESERT] > 0.0:
		pit = tar_pit(x, z)
		h -= TAR_PIT_DEPTH * pit * w[Biome.Id.TAR_DESERT]
	h += _detail.get_noise_2d(x, z) * 0.3
	return Vector2(maxf(h, WATER_LEVEL - MAX_WATER_DEPTH), pit)


func height(x: float, z: float, w: PackedFloat32Array) -> float:
	return surface(x, z, w).x


func height_at(x: float, z: float) -> float:
	return height(x, z, biome_weights(x, z))


## Terrain hazard for a unit whose feet are at (x, feet_y, z).
func hazard_at(x: float, z: float, feet_y: float) -> Hazard:
	if feet_y < INTERIOR_CUTOFF:
		return Hazard.NONE  # Inside a cave; the overworld's water and tar don't apply.
	if biome_weights(x, z)[Biome.Id.TAR_DESERT] > 0.5 and tar_pit(x, z) > TAR_HAZARD_THRESHOLD:
		return Hazard.TAR
	if feet_y < WATER_LEVEL - WADE_DEPTH:
		return Hazard.WATER
	return Hazard.NONE


func ground_color(x: float, z: float, w: PackedFloat32Array, pit: float) -> Color:
	var v := _detail.get_noise_2d(x * 1.7, z * 1.7) * 0.5 + 0.5
	var c := Color(0, 0, 0)
	c += ASH_LOW.lerp(ASH_HIGH, v) * w[Biome.Id.ASH_WASTES]
	c += SWAMP_LOW.lerp(SWAMP_HIGH, v) * w[Biome.Id.SWAMP]
	if w[Biome.Id.WILDERNESS] > 0.0:
		var rust := smoothstep(0.45, 0.6, _streaks.get_noise_2d(x, z))
		c += WILD_LOW.lerp(WILD_HIGH, v).lerp(WILD_RUST, rust * 0.5) * w[Biome.Id.WILDERNESS]
	if w[Biome.Id.TAR_DESERT] > 0.0:
		# Exposed rock on the terrace risers, read from the terrace shape itself.
		var r := _terrace_coord(x, z)
		var riser := smoothstep(0.86, 0.94, r - floorf(r))
		var tar := TAR_LOW.lerp(TAR_HIGH, v).lerp(TAR_RISER, riser)
		c += tar.lerp(TAR_PIT_STAIN, smoothstep(0.0, 0.5, pit)) * w[Biome.Id.TAR_DESERT]
	return c


## Deterministic hash of (seed, a, b, c) to [0, 1). Thread-safe; used for all
## placement decisions so the world is identical every time it's generated.
func hash01(a: int, b: int, c: int) -> float:
	return hash_mix(seed_value, a, b, c)


## The underlying hash, for generators with their own seed (e.g. caves).
static func hash_mix(hash_seed: int, a: int, b: int, c: int) -> float:
	var h: int = (hash_seed * 73856093) ^ (a * 19349663) ^ (b * 83492791) ^ (c * 50331653)
	h = (h ^ (h >> 15)) * 2246822519
	h = (h ^ (h >> 13)) * 3266489917
	h ^= h >> 16
	return float(h & 0xFFFFFF) / 16777216.0


# --- Tar pits ---------------------------------------------------------------
# One candidate per TAR_PIT_SPACING cell. A candidate is real only if its centre
# is deep in the Tar Desert and the whole pit sits on a single flat terrace.

## 0..1 pit factor at (x, z): 1 across a pit's floor, 0 outside any pit.
func tar_pit(x: float, z: float) -> float:
	var cx := floori(x / TAR_PIT_SPACING)
	var cz := floori(z / TAR_PIT_SPACING)
	var best := 0.0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var pit := _tar_pit_candidate(cx + dx, cz + dz)
			if pit.is_empty():
				continue
			var d := Vector2(x - pit[0], z - pit[1]).length()
			if d >= pit[2] or not _pit_site_valid(pit[0], pit[1], pit[2]):
				continue
			best = maxf(best, smoothstep(pit[2], pit[2] * 0.55, d))
	return best


## Valid pits whose centre lies in [x0, x1) x [z0, z1), as
## [centre relative to (x0, z0) with y = tar surface height, radius].
func tar_pits_in_area(x0: float, z0: float, x1: float, z1: float) -> Array:
	var pits := []
	for cz in range(floori(z0 / TAR_PIT_SPACING), floori((z1 - 0.001) / TAR_PIT_SPACING) + 1):
		for cx in range(floori(x0 / TAR_PIT_SPACING), floori((x1 - 0.001) / TAR_PIT_SPACING) + 1):
			var pit := _tar_pit_candidate(cx, cz)
			if pit.is_empty() or pit[0] < x0 or pit[0] >= x1 or pit[1] < z0 or pit[1] >= z1:
				continue
			if not _pit_site_valid(pit[0], pit[1], pit[2]):
				continue
			var rim := height_at(pit[0], pit[1]) + TAR_PIT_DEPTH
			pits.append([Vector3(pit[0] - x0, rim - TAR_SURFACE_DROP, pit[1] - z0), pit[2]])
	return pits


## [x, z, radius] for the cell's candidate pit, or empty if the cell has none.
func _tar_pit_candidate(cx: int, cz: int) -> PackedFloat32Array:
	if hash01(cx, cz, 101) > TAR_PIT_CHANCE:
		return PackedFloat32Array()
	return PackedFloat32Array([
		(cx + 0.2 + 0.6 * hash01(cx, cz, 102)) * TAR_PIT_SPACING,
		(cz + 0.2 + 0.6 * hash01(cx, cz, 103)) * TAR_PIT_SPACING,
		2.5 + 3.5 * hash01(cx, cz, 104),
	])


func _pit_site_valid(x: float, z: float, radius: float) -> bool:
	if biome_weights(x, z)[Biome.Id.TAR_DESERT] < 0.85:
		return false
	var t := _terrace_coord(x, z)
	if t - floorf(t) > 0.6:
		return false
	var step := floorf(t)
	for d: Vector2 in [Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
		var edge := _terrace_coord(x + d.x, z + d.y)
		if floorf(edge) != step or edge - floorf(edge) > 0.85:
			return false
	return true


# --- Points of interest -----------------------------------------------------
# One candidate per POI_SPACING cell. The cheap part (does the cell roll a POI,
# and where) is hash-only; the biome/terrain checks run only when needed.

## The POI in a cell as {cell, kind, biome, position, roll, yaw, seed}, or {} if none.
func poi_at_cell(cx: int, cz: int) -> Dictionary:
	var xz := _poi_xz(cx, cz)
	if xz == Vector2.INF or not in_bounds(xz.x, xz.y):
		return {}
	var w := biome_weights(xz.x, xz.y)
	var biome := Biome.dominant(w)
	if w[biome] < POI_MIN_WEIGHT:
		return {}
	var h := height(xz.x, xz.y, w)
	match biome:
		Biome.Id.SWAMP:
			if h < WATER_LEVEL - 0.1:
				return {}  # Camps sit on dry ground.
		Biome.Id.TAR_DESERT:
			var t := _terrace_coord(xz.x, xz.y)
			if t - floorf(t) > 0.7 or tar_pit(xz.x, xz.y) > 0.0:
				return {}  # Not on a ledge or in a pit.
	var kind := PoiKind.CAVE if hash01(cx, cz, 205) < CAVE_SHARE else PoiKind.CAMP
	return {
		"cell": Vector2i(cx, cz), "kind": kind, "biome": biome,
		"position": Vector3(xz.x, h, xz.y), "roll": hash01(cx, cz, 203),
		"yaw": hash01(cx, cz, 206) * TAU, "seed": int(hash01(cx, cz, 207) * 1000000000.0),
	}


## Where the player stands to enter a cave POI (just outside its arch, which
## faces +X before the POI's yaw is applied).
func cave_mouth(poi: Dictionary) -> Vector3:
	var p: Vector3 = poi["position"]
	var dir := Basis(Vector3.UP, poi["yaw"]) * Vector3.RIGHT
	var x := p.x + dir.x * CAVE_MOUTH_OFFSET
	var z := p.z + dir.z * CAVE_MOUTH_OFFSET
	return Vector3(x, height_at(x, z), z)


## POIs whose centre lies in [x0, x1) x [z0, z1).
func pois_in_area(x0: float, z0: float, x1: float, z1: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for cz in range(floori(z0 / POI_SPACING), floori((z1 - 0.001) / POI_SPACING) + 1):
		for cx in range(floori(x0 / POI_SPACING), floori((x1 - 0.001) / POI_SPACING) + 1):
			var xz := _poi_xz(cx, cz)
			if xz == Vector2.INF or xz.x < x0 or xz.x >= x1 or xz.y < z0 or xz.y >= z1:
				continue
			var poi := poi_at_cell(cx, cz)
			if not poi.is_empty():
				found.append(poi)
	return found


## POIs within `radius` of (x, z).
func pois_near(x: float, z: float, radius: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for poi in pois_in_area(x - radius, z - radius, x + radius, z + radius):
		var p: Vector3 = poi["position"]
		if Vector2(p.x - x, p.z - z).length() <= radius:
			found.append(poi)
	return found


## True if (x, z) is inside a POI's clear area (keeps scattered props out of camps).
func near_poi(x: float, z: float) -> bool:
	var cx := floori(x / POI_SPACING)
	var cz := floori(z / POI_SPACING)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var xz := _poi_xz(cx + dx, cz + dz)
			if xz != Vector2.INF and xz.distance_to(Vector2(x, z)) < POI_CLEARANCE \
					and not poi_at_cell(cx + dx, cz + dz).is_empty():
				return true
	return false


## Hash-only candidate position for a cell, or Vector2.INF if it rolled none.
func _poi_xz(cx: int, cz: int) -> Vector2:
	if hash01(cx, cz, 201) > POI_CHANCE:
		return Vector2.INF
	return Vector2((cx + 0.2 + 0.6 * hash01(cx, cz, 202)) * POI_SPACING,
		(cz + 0.2 + 0.6 * hash01(cx, cz, 204)) * POI_SPACING)


func in_bounds(x: float, z: float) -> bool:
	return absf(x) < WORLD_HALF_SIZE and absf(z) < WORLD_HALF_SIZE


# --- Per-biome height shapes ----------------------------------------------
# Non-swamp shapes stay above ~0.5 m so the global water plane only shows in swamps.

## Tall wind-shaped dunes, stretched along Z: big swells plus a ridged layer
## (1 - |noise|, cubed) for sharp crests over wide, soft bowls. Peaks ~25 m.
func _ash_height(x: float, z: float) -> float:
	var swell := _unit(_dunes.get_noise_2d(x * 0.5, z * 0.25))
	var ridge := 1.0 - absf(_dune_ridges.get_noise_2d(x, z * 0.5))
	return 1.0 + 14.0 * swell + 10.0 * ridge * ridge * ridge


## Flat and waterlogged: pools where the marsh noise dips below the water line.
func _swamp_height(x: float, z: float) -> float:
	return 0.15 + 0.7 * _marsh.get_noise_2d(x, z)


## Gentle rolling hills.
func _wild_height(x: float, z: float) -> float:
	return 1.0 + 6.0 * _unit(_hills.get_noise_2d(x, z))


## Flat 3 m terraces with steep risers between them; ravines in the low bands.
func _tar_height(x: float, z: float) -> float:
	var r := _terrace_coord(x, z)
	var step := floorf(r)
	var rise := smoothstep(0.9, 1.0, r - step)  # Narrow band = steep ledge.
	return 1.5 + (step + rise) * 3.0


## Continuous terrace index; the integer part is the terrace, the fraction its rise.
func _terrace_coord(x: float, z: float) -> float:
	return _unit(_rugged.get_noise_2d(x, z)) * 6.0


func _unit(n: float) -> float:
	return n * 0.5 + 0.5


func _noise(offset: int, frequency: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value + offset * 7919
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency
	n.fractal_octaves = octaves
	return n
