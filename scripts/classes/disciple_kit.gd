class_name DiscipleKit
extends RefCounted
## Disciple: unarmed martial artist. Builders grant Perfect Form (1-5) and
## Momentum; finishers spend all Perfect Form and scale per point.
## Momentum-conditional extras live in DiscipleMechanic. Numbers are placeholders.

const REACH := 4.0        ## Melee range (unit centres; mobs stop at 2.5 m).
const CLOSE_REACH := 3.0  ## Elbow / Knee.
const COLOR := Color(1.0, 0.7, 0.3)


static func abilities() -> Array[Ability]:
	return [hook(), body_blow(), elbow_knee(), liver_shot(), overhand_smash(),
		flurry(), iron_body(), parry(), second_wind(), trip()]


static func fists() -> Ability:
	var a := _melee(&"fists", "Fists", 6.0, 9.0)
	a.cooldown = 2.0  # Swing time.
	a.is_auto_attack = true
	a.triggers_gcd = false
	a.momentum_gain = 3.0
	a.impact_sound = &"unarmed_small"
	a.anim = &"cross"
	a.anim_alt = &"hook"
	return a


## Main filler.
static func hook() -> Ability:
	var a := _melee(&"hook", "Heavy Hook", 12.0, 16.0)
	a.momentum_gain = 8.0
	a.combo_gain = 1
	a.anim = &"hook"
	a.anim_alt = &"cross"
	a.impact_sound = &"unarmed_medium"
	return a


## Exposes the target; an extra point at high Momentum.
static func body_blow() -> Ability:
	var a := _melee(&"body_blow", "Body Blow", 9.0, 12.0)
	a.cooldown = 8.0
	a.momentum_gain = 8.0
	a.combo_gain = 1
	AbilityBook.add_aura(a, Aura.Type.EXPOSED, 6.0, 0.10)
	a.anim = &"body_blow"
	a.impact_sound = &"unarmed_medium"
	return a


## Close range, big Momentum.
static func elbow_knee() -> Ability:
	var a := _melee(&"elbow_knee", "Elbow / Knee", 10.0, 13.0)
	a.max_range = CLOSE_REACH
	a.cooldown = 5.0
	a.momentum_gain = 15.0
	a.combo_gain = 1
	a.anim = &"elbow"
	a.anim_alt = &"knee"
	a.impact_sound = &"unarmed_medium"
	return a


## Fixed 2-point spender; slows the target's attacks.
static func liver_shot() -> Ability:
	var a := _melee(&"liver_shot", "Liver Shot", 24.0, 30.0)
	a.cooldown = 10.0
	a.combo_cost = 2
	a.momentum_gain = 6.0
	AbilityBook.add_aura(a, Aura.Type.SLUGGISH, 8.0, 0.30)
	a.anim = &"liver_shot"
	a.impact_sound = &"unarmed_large"
	return a


## Big finisher; dazes at high Momentum.
static func overhand_smash() -> Ability:
	var a := _melee(&"overhand_smash", "Overhand Smash", 10.0, 14.0)
	a.finisher = true
	a.per_point_amount = 16.0
	a.momentum_gain = 6.0
	a.anim = &"overhand"
	a.impact_sound = &"unarmed_large"
	return a


## Channelled finisher: longer and more punches per point; Momentum hastes it.
static func flurry() -> Ability:
	var a := _melee(&"flurry", "Flurry of Blows", 5.0, 7.0)
	a.kind = Ability.Kind.CHANNEL
	a.cooldown = 12.0
	a.finisher = true
	a.cast_time = 1.0
	a.per_point_cast_time = 0.5
	a.tick_count = 3
	a.per_point_ticks = 2
	a.momentum_gain = 2.0
	a.anim = &"flurry"
	a.impact_sound = &"unarmed_small"
	return a


## Brace; stronger and longer at high Momentum.
static func iron_body() -> Ability:
	var a := _self(&"iron_body", "Iron Body")
	a.cooldown = 30.0
	a.triggers_gcd = false
	AbilityBook.add_aura(a, Aura.Type.GUARD, 6.0, 0.30)
	a.anim = &"block"
	return a


## Parries every melee attack briefly; each parry is a Counter.
static func parry() -> Ability:
	var a := _self(&"parry", "Parry")
	a.cooldown = 20.0
	a.triggers_gcd = false
	AbilityBook.add_aura(a, Aura.Type.PARRY, 2.5, 0.0)
	a.anim = &"block"
	return a


## Heal + damage reduction; spends any Perfect Form for more.
static func second_wind() -> Ability:
	var a := _self(&"second_wind", "Second Wind")
	a.effect = Ability.Effect.HEAL
	a.cooldown = 45.0
	a.min_amount = 25.0
	a.max_amount = 35.0
	a.finisher = true
	a.combo_optional = true
	a.per_point_amount = 15.0
	AbilityBook.add_aura(a, Aura.Type.GUARD, 5.0, 0.15)
	return a


## Control finisher: root scales per point.
static func trip() -> Ability:
	var a := _melee(&"trip", "Trip", 5.0, 8.0)
	a.cooldown = 15.0
	a.finisher = true
	AbilityBook.add_aura(a, Aura.Type.ROOT, 1.5, 0.0)
	a.per_point_aura_duration = 0.75
	a.anim = &"sweep"
	a.impact_sound = &"unarmed_large"
	return a


static func _melee(id: StringName, display_name: String, lo: float, hi: float) -> Ability:
	var a := AbilityBook.make(id, display_name, Ability.Kind.INSTANT)
	a.max_range = REACH
	a.min_amount = lo
	a.max_amount = hi
	a.color = COLOR
	return a


static func _self(id: StringName, display_name: String) -> Ability:
	var a := AbilityBook.make(id, display_name, Ability.Kind.INSTANT)
	a.target_type = Ability.TargetType.SELF
	a.effect = Ability.Effect.NONE
	a.color = COLOR
	return a
