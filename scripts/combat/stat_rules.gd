class_name StatRules
extends RefCounted
## Every formula that turns stats into results, in one place for tuning.
## Units without stats (most enemies, for now) simply get the base values.

const HEALTH_PER_STAMINA := 10.0
const MANA_PER_PSYCHE := 5.0           ## Only for classes whose power is mana.

## Damage (or healing) bonus per point of an ability's scaling stat.
const SCALING_PER_POINT := {
	Stats.Stat.STRENGTH: 0.010,
	Stats.Stat.AGILITY: 0.0075,
	Stats.Stat.PSYCHE: 0.010,
	Stats.Stat.SOUL: 0.010,
	Stats.Stat.PERCEPTION: 0.0075,
}

const BASE_CRIT := 0.05
const CRIT_MULTIPLIER := 1.5
## Points of an ability's scaling stat per +1% crit (absent = no crit from it).
const POINTS_PER_CRIT := {
	Stats.Stat.AGILITY: 20.0,
	Stats.Stat.PERCEPTION: 20.0,
	Stats.Stat.PSYCHE: 30.0,
}

## Soul: each point adds this fraction to out-of-combat health regen and mana regen.
const REGEN_PER_SOUL := 0.01

## Resistance R reduces damage of its type by R / (R + RESIST_CONSTANT):
## 50 -> 33%, 100 -> 50%, 300 -> 75%. Never reaches 100%.
const RESIST_CONSTANT := 100.0
## Armor works the same way against physical damage, but item armor values run
## larger, so the curve is wider: 150 -> 33%, 300 -> 50%, 900 -> 75%.
const ARMOR_CONSTANT := 300.0


static func max_health(base_health: float, stats: Stats) -> float:
	return base_health + stats.get_stat(Stats.Stat.STAMINA) * HEALTH_PER_STAMINA


static func max_mana(base_mana: float, stats: Stats) -> float:
	return base_mana + stats.get_stat(Stats.Stat.PSYCHE) * MANA_PER_PSYCHE


## Damage/healing multiplier from the ability's scaling stat.
static func scaling(stats: Stats, ability: Ability) -> float:
	var per: float = SCALING_PER_POINT.get(ability.scaling, 0.0)
	return 1.0 + per * stats.get_stat(ability.scaling)


static func crit_chance(stats: Stats, ability: Ability) -> float:
	var points: float = POINTS_PER_CRIT.get(ability.scaling, 0.0)
	var bonus := stats.get_stat(ability.scaling) / points / 100.0 if points > 0.0 else 0.0
	return BASE_CRIT + bonus + ability.crit_bonus


static func regen_multiplier(stats: Stats) -> float:
	return 1.0 + stats.get_stat(Stats.Stat.SOUL) * REGEN_PER_SOUL


## Fraction of damage of this type that's prevented.
static func resist_fraction(stats: Stats, type: Stats.DamageType) -> float:
	var r := maxf(stats.resistance(type), 0.0)
	var k := ARMOR_CONSTANT if type == Stats.DamageType.PHYSICAL else RESIST_CONSTANT
	return r / (r + k)
