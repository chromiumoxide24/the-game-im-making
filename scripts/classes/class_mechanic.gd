class_name ClassMechanic
extends RefCounted
## Per-class combat rules layered on Unit: extra resources, ability scaling
## and reactions. The base class is a no-op, for classes whose power rules
## (Unit's power_* settings) are enough.

var unit: Unit


## Returns the ability to actually use (possibly a scaled duplicate), or null
## to block it, after reporting why via unit.error_message.
func prepare(ability: Ability) -> Ability:
	return ability


## After a successful use: spend or grant class resources.
func on_used(_ability: Ability) -> void:
	pass


## A hit (ability or auto-attack) landed on `_target` for `_amount`.
func on_hit(_ability: Ability, _target: Unit, _amount: float) -> void:
	pass


## A melee attack from `_attacker` was parried.
func on_parry(_attacker: Unit) -> void:
	pass


## Stunned (a hard interrupt).
func on_hard_cc() -> void:
	pass


func tick(_delta: float) -> void:
	pass


func reset() -> void:
	pass


func damage_multiplier() -> float:
	return 1.0


## Divides swing time and channel duration.
func haste() -> float:
	return 1.0


## Tooltip notes on class-specific behaviour of `_ability` (auto summaries).
func describe(_ability: Ability) -> Array[String]:
	return []


## HUD: an extra meter {label, value, max, color}, or {} for none.
func meter() -> Dictionary:
	return {}


## HUD: combo pips (x = filled, y = total); y = 0 for none.
func pips() -> Vector2i:
	return Vector2i.ZERO
