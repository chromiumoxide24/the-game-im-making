class_name ClownMechanic
extends ClassMechanic
## Rolls the Clown's unreliable gags: the mallet BONKs or squeaks, the pie
## sometimes backfires, and a pratfall pays out Laughter.

const BONK_CHANCE := 0.15
const BONK_MULTIPLIER := 3.0
const SQUEAK_CHANCE := 0.15
const BACKFIRE_CHANCE := 0.2
const BACKFIRE_STUN := 1.0
const PRATFALL_LAUGHTER := 30.0
const TAUNT_LAUGHTER := 10.0

var _backfire := false
var _pending_text := ""  ## Shown only if the rolled ability actually goes off.


func prepare(ability: Ability) -> Ability:
	_backfire = false
	_pending_text = ""
	match ability.id:
		&"squeaky_mallet":
			var roll := randf()
			if roll < BONK_CHANCE:
				return _with_text(ability, "BONK!", BONK_MULTIPLIER)
			if roll < BONK_CHANCE + SQUEAK_CHANCE:
				var a := _with_text(ability, "squeak", 0.0)
				a.min_amount = 1.0
				a.max_amount = 1.0
				return a
		&"cream_pie":
			if randf() < BACKFIRE_CHANCE:
				_backfire = true
				var a := ability.duplicate() as Ability
				a.effect = Ability.Effect.NONE
				a.applies_aura = false
				return a
	return ability


func on_used(ability: Ability) -> void:
	if _pending_text != "":
		FloatingText.spawn(unit, _pending_text, ClownKit.COLOR)
		_pending_text = ""
	if _backfire:
		_backfire = false
		FloatingText.spawn(unit, "Pie in the face!", ClownKit.COLOR)
		unit.apply_aura(Aura.Type.STUN, "Pie in the Face", BACKFIRE_STUN, 0.0, unit)
	elif ability.id == &"pratfall":
		unit.gain_power(PRATFALL_LAUGHTER)
	elif ability.id == &"taunt":
		unit.gain_power(TAUNT_LAUGHTER)


func describe(ability: Ability) -> Array[String]:
	match ability.id:
		&"squeaky_mallet":
			return ["%d%% chance to BONK for triple damage, %d%% chance to squeak for 1." % [
				roundi(BONK_CHANCE * 100.0), roundi(SQUEAK_CHANCE * 100.0)]]
		&"cream_pie":
			return ["%d%% chance to hit yourself instead (stunned %s s)." % [
				roundi(BACKFIRE_CHANCE * 100.0), TooltipText.num(BACKFIRE_STUN)]]
		&"pratfall":
			return ["+%d Laughter." % roundi(PRATFALL_LAUGHTER)]
		&"taunt":
			return ["+%d Laughter." % roundi(TAUNT_LAUGHTER)]
	return []


func _with_text(ability: Ability, text: String, multiplier: float) -> Ability:
	_pending_text = text
	var a := ability.duplicate() as Ability
	a.min_amount *= multiplier
	a.max_amount *= multiplier
	return a
