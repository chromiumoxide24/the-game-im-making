class_name Ability
extends Resource
## Pure data for one ability. All behaviour lives in Unit (and the owner's
## ClassMechanic), so definitions can move to .tres files later.
## Mechanics that scale an ability (finishers, random outcomes) work on a
## duplicate, so the original definition never changes.

enum Kind { INSTANT, CAST, CHANNEL }
enum TargetType { ENEMY, SELF, AREA_AROUND_SELF }
enum Effect { NONE, DAMAGE, HEAL, INTERRUPT, TAUNT }

## Abilities with max_range at or below this count as melee (parryable,
## start auto-attack).
const MELEE_RANGE := 5.0

@export var id: StringName
@export var display_name := ""
@export var kind: Kind = Kind.INSTANT
@export var target_type: TargetType = TargetType.ENEMY
@export var effect: Effect = Effect.DAMAGE
## CAST: time to complete. CHANNEL: total channel duration.
@export var cast_time := 0.0
## CHANNEL only: evenly spaced effect ticks over cast_time.
@export var tick_count := 1
@export var cooldown := 0.0
## The stat that scales this ability's damage or healing (see StatRules).
@export var scaling: Stats.Stat = Stats.Stat.NONE
@export var damage_type: Stats.DamageType = Stats.DamageType.PHYSICAL
## Extra crit chance on top of stats (talents).
@export var crit_bonus := 0.0
## Paid from the caster's power (mana, zeal, laughter...).
@export var cost := 0.0
## Power the caster gains when this lands (zeal from strikes, etc.).
@export var power_gain := 0.0
@export var max_range := 30.0
## Rolled per hit (per tick for channels).
@export var min_amount := 0.0
@export var max_amount := 0.0
## INTERRUPT only: seconds the target is locked out of casting.
@export var lockout := 0.0
## AREA_AROUND_SELF only: hits every hostile within this radius (with LOS).
@export var area_radius := 0.0

@export_group("Aura")
## Applies an aura on hit, alongside the main effect (to the target, or to
## the caster for SELF abilities).
@export var applies_aura := false
@export var aura_type: Aura.Type = Aura.Type.STUN
@export var aura_duration := 0.0
## SLOW / SLUGGISH / EXPOSED / DAZED / GUARD: strength as a fraction.
@export var aura_magnitude := 0.0
@export_group("")

@export_group("Combo points")
## Points granted on use (Disciple: Perfect Form).
@export var combo_gain := 0
## Fixed point cost; the ability is unusable with fewer.
@export var combo_cost := 0
## Spends every point (minimum 1); the per-point fields below scale it.
@export var finisher := false
## Finisher that is also usable with no points (spends whatever there is).
@export var combo_optional := false
@export var per_point_amount := 0.0
@export var per_point_aura_duration := 0.0
@export var per_point_cast_time := 0.0
@export var per_point_ticks := 0
@export_group("")

## Class meter gained on hit (Disciple: Momentum).
@export var momentum_gain := 0.0
## Melee swing on a timer (cooldown = swing time); slowed by SLUGGISH.
@export var is_auto_attack := false
## 0 = lands instantly; otherwise projectile speed in m/s.
@export var projectile_speed := 0.0
@export var triggers_gcd := true
@export var requires_los := true
@export var requires_facing := true
@export var color := Color.WHITE
## Animation clips (CharacterModel names); alternates between the two when
## both are set. Empty = the generic instant-cast gesture.
@export var anim: StringName = &""
@export var anim_alt: StringName = &""
## SoundBank sets: `sound` plays at the caster on use, `impact_sound` at the
## target on each landed hit (each tick for channels).
@export var sound: StringName = &""
@export var impact_sound: StringName = &""


func is_melee() -> bool:
	return target_type == TargetType.ENEMY and max_range <= MELEE_RANGE
