class_name InquisitorKit
extends RefCounted
## Inquisitor: torch-bearing zealot, melee to mid range. Zeal (rage-style)
## builds from striking and being struck and fades out of combat; it pays
## for judgments, fire and self-healing. Draft kit for the user to revise.
## Numbers are placeholders.

const COLOR := Color(1.0, 0.6, 0.2)


static func abilities() -> Array[Ability]:
	return [brand(), censer_strike(), judgment(), censure(), pyre(), penance()]


static func mace() -> Ability:
	var a := AbilityBook.make(&"mace", "Mace", Ability.Kind.INSTANT)
	a.max_range = 4.0
	a.min_amount = 9.0
	a.max_amount = 13.0
	a.cooldown = 2.4  # Swing time.
	a.is_auto_attack = true
	a.triggers_gcd = false
	a.power_gain = 6.0
	return a


## Mid-range filler that builds Zeal.
static func brand() -> Ability:
	var a := AbilityBook.make(&"brand", "Brand", Ability.Kind.INSTANT)
	a.max_range = 15.0
	a.min_amount = 10.0
	a.max_amount = 14.0
	a.power_gain = 15.0
	a.color = COLOR
	_holy_fire(a)
	return a


## Melee hit that builds more Zeal.
static func censer_strike() -> Ability:
	var a := AbilityBook.make(&"censer_strike", "Censer Strike", Ability.Kind.INSTANT)
	a.max_range = 4.0
	a.cooldown = 6.0
	a.min_amount = 14.0
	a.max_amount = 18.0
	a.power_gain = 20.0
	a.color = COLOR
	return a


## Zeal spender.
static func judgment() -> Ability:
	var a := AbilityBook.make(&"judgment", "Judgment", Ability.Kind.INSTANT)
	a.max_range = 20.0
	a.cooldown = 8.0
	a.cost = 40.0
	a.min_amount = 38.0
	a.max_amount = 46.0
	a.color = Color(1.0, 0.9, 0.5)
	_holy_fire(a)
	return a


## Interrupt.
static func censure() -> Ability:
	var a := AbilityBook.make(&"censure", "Censure", Ability.Kind.INSTANT)
	a.effect = Ability.Effect.INTERRUPT
	a.max_range = 20.0
	a.cooldown = 15.0
	a.cost = 10.0
	a.lockout = 4.0
	a.triggers_gcd = false
	a.color = Color(0.9, 0.85, 0.7)
	return a


## Ring of fire around you; slows.
static func pyre() -> Ability:
	var a := AbilityBook.make(&"pyre", "Pyre", Ability.Kind.INSTANT)
	a.target_type = Ability.TargetType.AREA_AROUND_SELF
	a.area_radius = 8.0
	a.cooldown = 12.0
	a.cost = 30.0
	a.min_amount = 14.0
	a.max_amount = 18.0
	a.color = COLOR
	_holy_fire(a)
	AbilityBook.add_aura(a, Aura.Type.SLOW, 4.0, 0.3)
	return a


## Brand, Judgment and Pyre: fire damage, scaling with Soul (faith) rather than Strength.
static func _holy_fire(a: Ability) -> void:
	a.damage_type = Stats.DamageType.FIRE
	a.scaling = Stats.Stat.SOUL


## Zeal into healing.
static func penance() -> Ability:
	var a := AbilityBook.make(&"penance", "Penance", Ability.Kind.INSTANT)
	a.target_type = Ability.TargetType.SELF
	a.effect = Ability.Effect.HEAL
	a.cooldown = 20.0
	a.cost = 50.0
	a.min_amount = 60.0
	a.max_amount = 75.0
	a.color = Color(1.0, 0.85, 0.55)
	return a
