class_name LevelRules
extends RefCounted
## Levels, experience and level-difference rules, in one place for tuning.
## Zone levels, Classic WoW-style: each biome has a level range, caves run a
## little hotter, and mobs far below you are grey and give nothing.

const MAX_LEVEL := 20

## XP to go from level N to N+1 (index N - 1): Classic's curve, scaled down
## by XP_SCALE because there are no quests yet.
const XP_TABLE: Array[int] = [400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600,
	8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400, 21300]
const XP_SCALE := 0.4

## Level range per biome; Ash Wastes is the starting zone.
const BIOME_LEVELS := {
	Biome.Id.ASH_WASTES: Vector2i(1, 5),
	Biome.Id.WILDERNESS: Vector2i(5, 10),
	Biome.Id.SWAMP: Vector2i(10, 15),
	Biome.Id.TAR_DESERT: Vector2i(15, 20),
}
const CAVE_BONUS := 2           ## Cave packs are this many levels above their biome.
const MAX_MOB_LEVEL := MAX_LEVEL + CAVE_BONUS + 1

## Damage and healing for every unit grow per level (stands in for spell ranks).
const POWER_PER_LEVEL := 0.10
## Mob health grows a little faster than player damage, which also gains from stats.
const MOB_HEALTH_PER_LEVEL := 0.15

## Hostile damage can miss: 5% against an equal level, +3% per level the
## target is above the attacker, -1% per level below. Clamped to 1..50%.
const BASE_MISS := 0.05
const MISS_PER_LEVEL_ABOVE := 0.03
const MISS_PER_LEVEL_BELOW := 0.01

## One talent point per level from 2 (19 at the cap).
const FIRST_TALENT_LEVEL := 2

const COLOR_GREY := Color(0.6, 0.6, 0.6)
const COLOR_GREEN := Color(0.3, 0.85, 0.3)
const COLOR_YELLOW := Color(1.0, 0.85, 0.2)
const COLOR_ORANGE := Color(1.0, 0.5, 0.15)
const COLOR_RED := Color(1.0, 0.2, 0.15)


## XP needed to finish `level` (0 at the cap).
static func xp_to_next(level: int) -> int:
	if level >= MAX_LEVEL:
		return 0
	return roundi(XP_TABLE[level - 1] * XP_SCALE)


static func talent_points(level: int) -> int:
	return maxi(level - FIRST_TALENT_LEVEL + 1, 0)


## Highest mob level that gives no XP (0 = nothing is grey yet).
static func grey_level(level: int) -> int:
	if level <= 5:
		return 0
	return level - floori(level / 10.0) - 5


## Classic "zero difference": how many levels below you a mob can be before
## it stops giving XP, used to taper XP for lower-level kills.
static func zero_difference(level: int) -> int:
	if level <= 7:
		return 5
	if level <= 9:
		return 6
	if level <= 11:
		return 7
	if level <= 15:
		return 8
	if level <= 19:
		return 9
	return 11


## Classic kill XP: 5 x level + 45 for an even fight, +5% per level the mob
## is above you (capped at +4 levels), tapering to nothing toward grey.
static func kill_xp(player_level: int, mob_level: int) -> int:
	if mob_level <= grey_level(player_level):
		return 0
	var base := player_level * 5 + 45
	var diff := mob_level - player_level
	if diff >= 0:
		return roundi(base * (1.0 + 0.05 * mini(diff, 4)))
	return maxi(roundi(base * (1.0 + float(diff) / zero_difference(player_level))), 0)


## Nameplate / target frame colour for a mob's level, relative to the player.
static func difficulty_color(player_level: int, mob_level: int) -> Color:
	var diff := mob_level - player_level
	if diff >= 5:
		return COLOR_RED
	if diff >= 3:
		return COLOR_ORANGE
	if diff >= -2:
		return COLOR_YELLOW
	if mob_level > grey_level(player_level):
		return COLOR_GREEN
	return COLOR_GREY


static func miss_chance(attacker_level: int, target_level: int) -> float:
	var diff := target_level - attacker_level
	var chance := BASE_MISS + (diff * MISS_PER_LEVEL_ABOVE if diff > 0 else diff * MISS_PER_LEVEL_BELOW)
	return clampf(chance, 0.01, 0.5)


static func power(level: int) -> float:
	return 1.0 + POWER_PER_LEVEL * (level - 1)


static func mob_health(level: int) -> float:
	return 1.0 + MOB_HEALTH_PER_LEVEL * (level - 1)


## A pack's level from its biome and a 0..1 roll; caves add CAVE_BONUS.
static func pack_level(biome: int, roll: float, in_cave := false) -> int:
	var r: Vector2i = BIOME_LEVELS.get(biome, Vector2i(1, 1))
	var level := r.x + mini(floori(roll * (r.y - r.x + 1)), r.y - r.x)
	return level + (CAVE_BONUS if in_cave else 0)
