class_name DiscipleMechanic
extends ClassMechanic
## Momentum (0-100, passive): built by landing hits, raises damage and attack
## speed, decays after a few seconds without a hit (held while Perfect Form
## is high), halved by stuns.
## Perfect Form (0-5, spent): granted by builders, consumed by finishers,
## whose numbers scale per point and with Momentum.

const MAX_MOMENTUM := 100.0
const MAX_FORM := 5
const HIGH_MOMENTUM := 60.0          ## Threshold for momentum-conditional extras.
const DECAY_DELAY := 3.0             ## Seconds without a hit before decay starts.
const DECAY_RATE := 20.0             ## Per second.
const HOLD_FORM := 4                 ## Perfect Form at or above this pauses decay.
const MAX_DAMAGE_BONUS := 0.20       ## At full Momentum.
const MAX_HASTE_BONUS := 0.30
const MAX_FINISHER_BONUS := 0.25
const STUN_MOMENTUM_KEPT := 0.5
const COUNTER_MOMENTUM := 25.0

var momentum := 0.0
var form := 0

var _since_hit := 0.0


func prepare(ability: Ability) -> Ability:
	if form < ability.combo_cost or (ability.finisher and form == 0 and not ability.combo_optional):
		unit.error_message.emit("Not enough Perfect Form")
		return null
	if not ability.finisher and ability.id not in [&"iron_body"]:
		return ability

	var a := ability.duplicate() as Ability
	if ability.finisher:
		var bonus := 1.0 + MAX_FINISHER_BONUS * _fraction()
		a.min_amount = (a.min_amount + a.per_point_amount * form) * bonus
		a.max_amount = (a.max_amount + a.per_point_amount * form) * bonus
		a.aura_duration += a.per_point_aura_duration * form
		a.cast_time = (a.cast_time + a.per_point_cast_time * form) / haste()
		a.tick_count += a.per_point_ticks * form
	if momentum >= HIGH_MOMENTUM:
		match ability.id:
			&"overhand_smash":
				AbilityBook.add_aura(a, Aura.Type.DAZED, 1.5 + 0.5 * form, 0.25)
			&"iron_body":
				a.aura_duration = 8.0
				a.aura_magnitude = 0.40
	return a


func on_used(ability: Ability) -> void:
	if ability.finisher:
		form = 0
	form -= ability.combo_cost
	var gain := ability.combo_gain
	if ability.id == &"body_blow" and momentum >= HIGH_MOMENTUM:
		gain += 1
	form = mini(form + gain, MAX_FORM)


func on_hit(ability: Ability, _target: Unit, _amount: float) -> void:
	if ability.momentum_gain > 0.0:
		momentum = minf(momentum + ability.momentum_gain, MAX_MOMENTUM)
		_since_hit = 0.0


func on_parry(_attacker: Unit) -> void:
	momentum = minf(momentum + COUNTER_MOMENTUM, MAX_MOMENTUM)
	form = mini(form + 1, MAX_FORM)
	_since_hit = 0.0
	FloatingText.spawn(unit, "Counter!", DiscipleKit.COLOR)
	SoundBank.play(&"unarmed_medium", unit)


func on_hard_cc() -> void:
	momentum *= STUN_MOMENTUM_KEPT


func tick(delta: float) -> void:
	_since_hit += delta
	if _since_hit > DECAY_DELAY and form < HOLD_FORM:
		momentum = maxf(momentum - DECAY_RATE * delta, 0.0)


func reset() -> void:
	momentum = 0.0
	form = 0


func damage_multiplier() -> float:
	return 1.0 + MAX_DAMAGE_BONUS * _fraction()


func haste() -> float:
	return 1.0 + MAX_HASTE_BONUS * _fraction()


func describe(ability: Ability) -> Array[String]:
	var high := "At %d+ Momentum: " % HIGH_MOMENTUM
	var notes: Array[String] = []
	match ability.id:
		&"body_blow":
			notes.append(high + "grants 1 extra Perfect Form.")
		&"overhand_smash":
			notes.append(high + "also Dazes the target (25% less damage dealt) for 1.5 s +0.5 s per point.")
		&"iron_body":
			notes.append(high + "40% for 8 s instead.")
		&"parry":
			notes.append("Each parried attack is a Counter: +%d Momentum and 1 Perfect Form." % COUNTER_MOMENTUM)
		&"flurry":
			notes.append("Momentum shortens the channel without losing hits.")
	if ability.finisher:
		notes.append("Momentum adds up to +%d%% to finisher strength." % roundi(MAX_FINISHER_BONUS * 100.0))
	return notes


func meter() -> Dictionary:
	return {"label": "Momentum", "value": momentum, "max": MAX_MOMENTUM, "color": Color(0.95, 0.55, 0.15)}


func pips() -> Vector2i:
	return Vector2i(form, MAX_FORM)


func _fraction() -> float:
	return momentum / MAX_MOMENTUM
