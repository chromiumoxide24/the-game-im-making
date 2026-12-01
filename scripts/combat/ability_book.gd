class_name AbilityBook
extends RefCounted
## Shared helpers and NPC ability definitions. Player kits live in
## scripts/classes/*_kit.gd. Tuning numbers are placeholders.


static func make(id: StringName, display_name: String, kind: Ability.Kind) -> Ability:
	var a := Ability.new()
	a.id = id
	a.display_name = display_name
	a.kind = kind
	return a


static func add_aura(a: Ability, type: Aura.Type, duration: float, magnitude: float) -> void:
	a.applies_aura = true
	a.aura_type = type
	a.aura_duration = duration
	a.aura_magnitude = magnitude


# --- NPC ------------------------------------------------------------------

## Melee auto-attack. The cooldown acts as the swing timer.
static func strike(min_dmg: float, max_dmg: float, swing_time: float) -> Ability:
	var a := make(&"strike", "Strike", Ability.Kind.INSTANT)
	a.cooldown = swing_time
	a.max_range = 3.5
	a.min_amount = min_dmg
	a.max_amount = max_dmg
	a.triggers_gcd = false
	a.requires_facing = false
	a.is_auto_attack = true
	return a


static func skull_slam() -> Ability:
	var a := make(&"skull_slam", "Skull Slam", Ability.Kind.INSTANT)
	a.cooldown = 12.0
	a.max_range = 3.5
	a.min_amount = 10.0
	a.max_amount = 14.0
	a.triggers_gcd = false
	a.requires_facing = false
	add_aura(a, Aura.Type.STUN, 2.0, 0.0)
	return a


static func crippling_hex() -> Ability:
	var a := make(&"crippling_hex", "Crippling Hex", Ability.Kind.CAST)
	a.effect = Ability.Effect.NONE
	a.cast_time = 1.5
	a.cooldown = 15.0
	a.max_range = 28.0
	a.projectile_speed = 22.0
	a.color = Color(0.4, 0.75, 0.3)
	add_aura(a, Aura.Type.SLOW, 6.0, 0.5)
	return a


## Pitch Cultist's fire bolt.
static func burning_pitch() -> Ability:
	var a := shadow_bolt()
	a.id = &"burning_pitch"
	a.display_name = "Burning Pitch"
	a.damage_type = Stats.DamageType.FIRE
	a.color = Color(1.0, 0.45, 0.1)
	return a


static func shadow_bolt() -> Ability:
	var a := make(&"shadow_bolt", "Shadow Bolt", Ability.Kind.CAST)
	a.cast_time = 2.5
	a.max_range = 28.0
	a.min_amount = 14.0
	a.max_amount = 18.0
	a.projectile_speed = 22.0
	a.color = Color(0.55, 0.2, 0.9)
	return a
