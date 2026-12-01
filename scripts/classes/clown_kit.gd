class_name ClownKit
extends RefCounted
## Clown: the class you play when you want to suffer. Laughter builds only
## from taking damage (and falling over on purpose); gags are unreliable by
## design (see ClownMechanic). Draft kit for the user to revise.
## Numbers are placeholders.

const COLOR := Color(1.0, 0.45, 0.75)


static func abilities() -> Array[Ability]:
	return [squeaky_mallet(), cream_pie(), seltzer(), honk(), pratfall(), grand_finale(), taunt()]


static func slap() -> Ability:
	var a := AbilityBook.make(&"slap", "Slap", Ability.Kind.INSTANT)
	a.max_range = 4.0
	a.min_amount = 3.0
	a.max_amount = 6.0
	a.cooldown = 1.6  # Swing time.
	a.is_auto_attack = true
	a.triggers_gcd = false
	return a


## Filler. Sometimes BONK, sometimes squeak.
static func squeaky_mallet() -> Ability:
	var a := AbilityBook.make(&"squeaky_mallet", "Squeaky Mallet", Ability.Kind.INSTANT)
	a.max_range = 4.0
	a.min_amount = 8.0
	a.max_amount = 12.0
	a.color = COLOR
	a.impact_sound = &"toy_hammer"
	return a


## Ranged slow. Occasionally ends up in your own face.
static func cream_pie() -> Ability:
	var a := AbilityBook.make(&"cream_pie", "Cream Pie", Ability.Kind.INSTANT)
	a.max_range = 25.0
	a.cooldown = 6.0
	a.min_amount = 6.0
	a.max_amount = 9.0
	a.projectile_speed = 18.0
	a.color = Color(1.0, 0.97, 0.9)
	AbilityBook.add_aura(a, Aura.Type.SLOW, 4.0, 0.5)
	return a


## Interrupt.
static func seltzer() -> Ability:
	var a := AbilityBook.make(&"seltzer", "Seltzer", Ability.Kind.INSTANT)
	a.effect = Ability.Effect.INTERRUPT
	a.max_range = 15.0
	a.cooldown = 15.0
	a.lockout = 4.0
	a.triggers_gcd = false
	a.color = Color(0.7, 0.9, 1.0)
	return a


## Point-blank stun, paid in Laughter.
static func honk() -> Ability:
	var a := AbilityBook.make(&"honk", "Honk", Ability.Kind.INSTANT)
	a.target_type = Ability.TargetType.AREA_AROUND_SELF
	a.area_radius = 8.0
	a.effect = Ability.Effect.NONE
	a.cooldown = 20.0
	a.cost = 40.0
	a.color = Color(1.0, 0.85, 0.2)
	a.sound = &"honk"
	AbilityBook.add_aura(a, Aura.Type.STUN, 1.5, 0.0)
	return a


## Fall over on purpose: stun yourself, heal a little, gain Laughter.
static func pratfall() -> Ability:
	var a := AbilityBook.make(&"pratfall", "Pratfall", Ability.Kind.INSTANT)
	a.target_type = Ability.TargetType.SELF
	a.effect = Ability.Effect.HEAL
	a.cooldown = 20.0
	a.min_amount = 30.0
	a.max_amount = 40.0
	a.color = COLOR
	AbilityBook.add_aura(a, Aura.Type.STUN, 1.5, 0.0)
	return a


## Goad the target into attacking you (more suffering, more Laughter).
## Plays a random taunt animation.
static func taunt() -> Ability:
	var a := AbilityBook.make(&"taunt", "Taunt", Ability.Kind.INSTANT)
	a.effect = Ability.Effect.TAUNT
	a.max_range = 30.0
	a.cooldown = 8.0
	a.color = COLOR
	a.anim = &"taunt"
	return a


## Spend all your suffering at once. Wildly variable.
static func grand_finale() -> Ability:
	var a := AbilityBook.make(&"grand_finale", "Grand Finale", Ability.Kind.INSTANT)
	a.max_range = 30.0
	a.cost = 100.0
	a.min_amount = 40.0
	a.max_amount = 160.0
	a.projectile_speed = 30.0
	a.color = Color(1.0, 0.3, 0.6)
	return a
