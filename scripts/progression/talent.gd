class_name Talent
extends RefCounted
## One talent in a class tree: where it sits, how many ranks it has, what it
## needs, and its effects per rank. Pure data; Talents applies it.

enum Effect {
	STAT,      ## +value of `stat` per rank.
	DAMAGE,    ## +value (fraction) damage per rank.
	HEALING,   ## +value (fraction) healing per rank.
	CRIT,      ## +value (fraction) crit chance per rank.
	COOLDOWN,  ## -value seconds cooldown per rank.
	COST,      ## -value (fraction) power cost per rank.
}

var id: StringName
var display_name := ""
var row := 0                  ## Tier; unlocks at row x Talents.TIER_POINTS points spent.
var col := 0
var max_rank := 1
var requires: StringName = &"" ## Talent that must be maxed first (drawn as an arrow).
## "{v}" is replaced with the effect total at the shown rank.
var description := ""
## Each: {"type": Effect, "value": float, "stat": Stats.Stat, "abilities": Array[StringName]}.
## Empty `abilities` = every ability the effect can apply to.
var effects: Array[Dictionary] = []


## Description text at `at_rank`, from the first effect's per-rank value.
func describe(at_rank: int) -> String:
	if effects.is_empty():
		return description
	var e: Dictionary = effects[0]
	var total: float = e["value"] * at_rank
	var shown := ""
	match e["type"]:
		Effect.STAT, Effect.COOLDOWN:
			shown = TooltipText.num(total)
		_:
			shown = TooltipText.num(total * 100.0)
	return description.replace("{v}", shown)
