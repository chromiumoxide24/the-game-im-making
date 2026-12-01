class_name Aura
extends RefCounted
## A timed effect on a unit: crowd control, debuffs and defensive buffs.
## Only STUN and ROOT are subject to diminishing returns.

enum Type {
	STUN,      ## No moving, turning, acting; breaks casts.
	ROOT,      ## No moving; casting allowed.
	SLOW,      ## Movement speed reduced by magnitude.
	SLUGGISH,  ## Auto-attack swing time increased by magnitude.
	EXPOSED,   ## Damage taken increased by magnitude.
	DAZED,     ## Damage dealt reduced by magnitude.
	GUARD,     ## Damage taken reduced by magnitude.
	PARRY,     ## Melee attacks are parried.
}

## Short HUD labels and icon colours, indexed by Type.
const LABELS: Array[String] = ["STUN", "ROOT", "SLOW", "SLUG", "EXPOSE", "DAZED", "GUARD", "PARRY"]
const COLORS: Array[Color] = [
	Color(0.85, 0.65, 0.15), Color(0.3, 0.6, 0.95), Color(0.45, 0.8, 0.85), Color(0.6, 0.5, 0.35),
	Color(0.85, 0.35, 0.3), Color(0.65, 0.55, 0.8), Color(0.75, 0.7, 0.45), Color(0.95, 0.9, 0.6),
]

var type: Type
var display_name := ""
var duration := 0.0
var remaining := 0.0
## Effect strength as a fraction (0.4 = 40%); unused by STUN / ROOT / PARRY.
var magnitude := 0.0
var source: Unit


func _init(aura_type: Type, aura_name: String, seconds: float, amount: float, caster: Unit) -> void:
	type = aura_type
	display_name = aura_name
	duration = seconds
	remaining = seconds
	magnitude = amount
	source = caster


static func has_diminishing_returns(t: Type) -> bool:
	return t == Type.STUN or t == Type.ROOT
