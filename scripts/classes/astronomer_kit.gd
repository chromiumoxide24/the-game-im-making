class_name AstronomerKit
extends RefCounted
## Astronomer: ranged mana caster drawing on the heavens. Draft kit (the
## sandbox's original spells, re-themed) for the user to revise.
## Numbers are placeholders.


static func abilities() -> Array[Ability]:
	return [comet(), meteor_shard(), starlight_barrage(), eclipse(), moonwell(), orbital_drag(), gravity_well()]


## Slow, heavy nuke.
static func comet() -> Ability:
	var a := AbilityBook.make(&"comet", "Comet", Ability.Kind.CAST)
	a.cast_time = 2.0
	a.cost = 20.0
	a.max_range = 35.0
	a.min_amount = 38.0
	a.max_amount = 48.0
	a.projectile_speed = 28.0
	a.color = Color(1.0, 0.85, 0.5)
	a.damage_type = Stats.DamageType.FIRE
	return a


static func meteor_shard() -> Ability:
	var a := AbilityBook.make(&"meteor_shard", "Meteor Shard", Ability.Kind.INSTANT)
	a.cooldown = 8.0
	a.cost = 15.0
	a.max_range = 20.0
	a.min_amount = 22.0
	a.max_amount = 28.0
	a.color = Color(1.0, 0.5, 0.25)
	a.damage_type = Stats.DamageType.FIRE
	return a


static func starlight_barrage() -> Ability:
	var a := AbilityBook.make(&"starlight_barrage", "Starlight Barrage", Ability.Kind.CHANNEL)
	a.cast_time = 3.0
	a.tick_count = 5
	a.cost = 30.0
	a.max_range = 30.0
	a.min_amount = 9.0
	a.max_amount = 11.0
	a.projectile_speed = 40.0
	a.color = Color(0.75, 0.8, 1.0)
	return a


## Interrupt.
static func eclipse() -> Ability:
	var a := AbilityBook.make(&"eclipse", "Eclipse", Ability.Kind.INSTANT)
	a.effect = Ability.Effect.INTERRUPT
	a.cooldown = 15.0
	a.cost = 10.0
	a.max_range = 30.0
	a.lockout = 4.0
	a.triggers_gcd = false
	a.color = Color(0.35, 0.3, 0.55)
	return a


static func moonwell() -> Ability:
	var a := AbilityBook.make(&"moonwell", "Moonwell", Ability.Kind.CAST)
	a.target_type = Ability.TargetType.SELF
	a.effect = Ability.Effect.HEAL
	a.cast_time = 1.5
	a.cost = 25.0
	a.min_amount = 45.0
	a.max_amount = 55.0
	a.color = Color(0.7, 0.85, 1.0)
	return a


## Slowing nuke.
static func orbital_drag() -> Ability:
	var a := AbilityBook.make(&"orbital_drag", "Orbital Drag", Ability.Kind.CAST)
	a.cast_time = 2.5
	a.cost = 20.0
	a.max_range = 30.0
	a.min_amount = 30.0
	a.max_amount = 36.0
	a.projectile_speed = 26.0
	a.color = Color(0.55, 0.6, 0.95)
	AbilityBook.add_aura(a, Aura.Type.SLOW, 5.0, 0.4)
	return a


## Point-blank root.
static func gravity_well() -> Ability:
	var a := AbilityBook.make(&"gravity_well", "Gravity Well", Ability.Kind.INSTANT)
	a.target_type = Ability.TargetType.AREA_AROUND_SELF
	a.area_radius = 8.0
	a.cooldown = 20.0
	a.cost = 25.0
	a.min_amount = 8.0
	a.max_amount = 12.0
	a.color = Color(0.45, 0.4, 0.8)
	AbilityBook.add_aura(a, Aura.Type.ROOT, 6.0, 0.0)
	return a
