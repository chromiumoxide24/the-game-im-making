class_name Stats
extends RefCounted
## A unit's attributes and resistances: class base values plus bonuses keyed
## by source (an item, a talent, a buff, "debug"...), so anything that grants
## stats can add and later remove exactly its own contribution.
## What the numbers do lives in StatRules.

enum Stat { NONE, STAMINA, STRENGTH, AGILITY, PSYCHE, SOUL, PERCEPTION, FIRE_RESISTANCE, ARMOR }
enum DamageType { PHYSICAL, FIRE }

const NAMES := {
	Stat.STAMINA: "Stamina", Stat.STRENGTH: "Strength", Stat.AGILITY: "Agility",
	Stat.PSYCHE: "Psyche", Stat.SOUL: "Soul", Stat.PERCEPTION: "Perception",
	Stat.FIRE_RESISTANCE: "Fire Resistance", Stat.ARMOR: "Armor",
}
const ATTRIBUTES: Array[Stat] = [Stat.STAMINA, Stat.STRENGTH, Stat.AGILITY, Stat.PSYCHE, Stat.SOUL, Stat.PERCEPTION]
const DAMAGE_NAMES := {DamageType.PHYSICAL: "Physical", DamageType.FIRE: "Fire"}
const DAMAGE_COLORS := {DamageType.PHYSICAL: Color(1, 0.9, 0.3), DamageType.FIRE: Color(1.0, 0.5, 0.15)}
## Which stat resists each damage type.
const RESISTED_BY := {DamageType.PHYSICAL: Stat.ARMOR, DamageType.FIRE: Stat.FIRE_RESISTANCE}

## Emitted whenever a total may have changed.
signal changed

var base := {}      # Stat -> float
var _bonuses := {}  # source -> {Stat -> float}


func get_stat(stat: Stat) -> float:
	var total: float = base.get(stat, 0.0)
	for bonus: Dictionary in _bonuses.values():
		total += bonus.get(stat, 0.0)
	return total


func set_base(values: Dictionary) -> void:
	base = values.duplicate()
	changed.emit()


## Replaces whatever `source` previously granted.
func set_bonus(source: StringName, values: Dictionary) -> void:
	_bonuses[source] = values.duplicate()
	changed.emit()


func remove_bonus(source: StringName) -> void:
	if _bonuses.erase(source):
		changed.emit()


func has_bonus(source: StringName) -> bool:
	return _bonuses.has(source)


func resistance(type: DamageType) -> float:
	return get_stat(RESISTED_BY[type]) if RESISTED_BY.has(type) else 0.0
