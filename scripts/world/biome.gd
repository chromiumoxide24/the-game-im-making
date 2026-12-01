class_name Biome
extends RefCounted
## Biome ids and their atmosphere settings. Arrays are indexed by Id, and the
## generator's weight arrays use the same order.

enum Id { ASH_WASTES, SWAMP, WILDERNESS, TAR_DESERT }

const COUNT := 4
const NAMES: Array[String] = ["Ash Wastes", "Swamp", "Wilderness", "Tar Desert"]

const FOG_COLORS: Array[Color] = [
	Color(0.60, 0.58, 0.50),  # Beige haze.
	Color(0.36, 0.36, 0.27),  # Murky green-brown.
	Color(0.40, 0.34, 0.43),  # Purple tint.
	Color(0.36, 0.25, 0.23),  # Dim warm dusk.
]
const SKY_TOP_COLORS: Array[Color] = [
	Color(0.36, 0.40, 0.42),
	Color(0.30, 0.32, 0.26),
	Color(0.30, 0.25, 0.36),
	Color(0.20, 0.13, 0.17),
]
const SUN_COLORS: Array[Color] = [
	Color(1.00, 0.92, 0.78),
	Color(0.85, 0.85, 0.70),
	Color(0.90, 0.80, 0.95),
	Color(0.92, 0.70, 0.56),
]
## Sun elevation in degrees (negative = above the horizon). The Ash Wastes get a
## low sun so dune crests and bowls read with strong light/shade contrast.
const SUN_PITCH: Array[float] = [-30.0, -55.0, -55.0, -55.0]
const FOG_BEGIN: Array[float] = [18.0, 4.0, 12.0, 25.0]
const FOG_END: Array[float] = [95.0, 50.0, 80.0, 110.0]
## 0..1 share of the full ashfall particle count.
const ASHFALL: Array[float] = [1.0, 0.0, 0.0, 0.0]


## Weighted blend of the per-biome atmosphere values.
static func blended_look(weights: PackedFloat32Array) -> Dictionary:
	var fog := Color(0, 0, 0)
	var sky := Color(0, 0, 0)
	var sun := Color(0, 0, 0)
	var pitch := 0.0
	var begin := 0.0
	var end := 0.0
	var ash := 0.0
	for i in COUNT:
		var w := weights[i]
		fog += FOG_COLORS[i] * w
		sky += SKY_TOP_COLORS[i] * w
		sun += SUN_COLORS[i] * w
		pitch += SUN_PITCH[i] * w
		begin += FOG_BEGIN[i] * w
		end += FOG_END[i] * w
		ash += ASHFALL[i] * w
	return {"fog": fog, "sky_top": sky, "sun": sun, "sun_pitch": pitch, "fog_begin": begin, "fog_end": end, "ashfall": ash}


static func dominant(weights: PackedFloat32Array) -> int:
	var best := 0
	for i in COUNT:
		if weights[i] > weights[best]:
			best = i
	return best
