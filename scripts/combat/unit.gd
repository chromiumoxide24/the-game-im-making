class_name Unit
extends CharacterBody3D
## Shared combat core for the player and NPCs: power, casting, cooldowns,
## auras, auto-attack, and range / facing / line-of-sight validation.
## Class-specific rules plug in through `mechanic` (see ClassMechanic).
##
## Subclasses hook in via _unit_ready() and _unit_physics() rather than
## overriding _ready/_physics_process, so the combat tick always runs.

signal error_message(text: String)
## Emitted after an ability successfully starts (or fires, for instants).
signal ability_used(ability: Ability)
## Emitted when an auto-attack swing lands.
signal auto_attacked

enum Faction { FRIENDLY, HOSTILE }

const GCD_DURATION := 1.5
const EYE_HEIGHT := 1.5
const PUSHBACK := 0.5
const MAX_PUSHBACKS := 2
const WORLD_MASK := 1
const UNIT_MASK := 2
## Classic-style diminishing returns for stuns and roots (separate categories):
## successive applications last 100% / 50% / 25%, then the target is immune.
## The window resets DR_RESET_TIME seconds after the last effect would expire.
## Slows are not diminished.
const DR_FACTORS: Array[float] = [1.0, 0.5, 0.25]
const DR_RESET_TIME := 18.0
## Terrain hazards (world only): movement factors and tar damage.
const WADING_SPEED := 0.7
const TAR_SPEED := 0.45
const TAR_DAMAGE := 6.0
const TAR_TICK := 1.0
## Seconds after the last hostile action before a unit counts as out of combat.
const COMBAT_LINGER := 5.0
const STRIDE := 2.2          ## Metres per footstep sound.
const HURT_SOUND_GAP := 0.4  ## Minimum seconds between hurt sounds.

@export var unit_name := "Unit"
@export var faction: Faction = Faction.HOSTILE
## Scales damage and healing (LevelRules.power) and decides misses.
@export var level := 1
## Before Stamina; the live value is max_health (see refresh_stats).
@export var max_health := 100.0
@export_group("Power")
## The ability resource (mana, zeal, laughter...). max_power 0 = none.
@export var power_name := "Mana"
@export var power_color := Color(0.2, 0.35, 0.9)
@export var max_power := 0.0
@export var power_starts_full := true
## Mana-style power: grows with Psyche and regenerates faster with Soul.
@export var power_is_mana := false
@export var power_regen := 0.0         ## Per second, always.
@export var power_regen_ooc := 0.0     ## Extra per second out of combat.
@export var power_decay_ooc := 0.0     ## Lost per second out of combat (rage-style).
@export var power_per_damage_taken := 0.0  ## Gained per point of damage taken.
@export_group("")
## Fraction of max health regained per second out of combat.
@export var health_regen_ooc := 0.0
## SoundBank sets for footsteps (per stride while grounded) and taking damage.
@export var footstep_sound: StringName = &""
@export var hurt_sound: StringName = &""
@export var move_speed := 7.0
@export var body_color := Color(0.6, 0.6, 0.6)
@export var respawn_time := 15.0  ## <= 0 disables respawn.
## Rigged model scene (Mixamo FBX). Empty = placeholder capsule.
@export var model_path := ""

var health := 0.0
var power := 0.0
var target: Unit
var mechanic := ClassMechanic.new()
var stats := Stats.new()
var _base_max_health := 0.0
var _base_max_power := 0.0
## Melee swing on a timer; started by melee abilities, stopped by target loss.
var auto_attack: Ability
var auto_attacking := false
var is_dead := false
var spawn_position := Vector3.ZERO

var casting: Ability
var cast_target: Unit
var cast_elapsed := 0.0
var gcd_remaining := 0.0
var silence_remaining := 0.0
var auras: Array[Aura] = []
var terrain_hazard: WorldGenerator.Hazard = WorldGenerator.Hazard.NONE

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var _cast_pushbacks := 0
var _channel_ticks := 0
var _cooldowns: Dictionary = {}  # StringName -> seconds remaining
var _dr: Dictionary = {}         # Aura.Type -> {"count": int, "timer": float}
var _tar_timer := 0.0
var _swing_timer := 0.0
var _combat_timer := 0.0
var _stride := 0.0
var _hurt_sound_timer := 0.0
var _visual: Node3D
var _model: CharacterModel
var _stun_stars: StunStars
var _nameplate: Label3D


func _ready() -> void:
	add_to_group("units")
	collision_layer = UNIT_MASK
	collision_mask = WORLD_MASK  # Units pass through each other.
	_base_max_health = max_health
	_base_max_power = max_power
	refresh_stats()
	stats.changed.connect(refresh_stats)
	health = max_health
	power = max_power if power_starts_full else 0.0
	mechanic.unit = self
	spawn_position = global_position
	_build_body()
	_unit_ready()


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	_update_terrain_hazard(delta)
	if not is_dead:
		_update_cast(delta)
		_update_auto_attack(delta)
		mechanic.tick(delta)
	_unit_physics(delta)
	_update_sounds(delta)
	_stun_stars.visible = is_stunned()
	if _model != null:
		_model.update_from(self, delta)


# --- Subclass hooks -------------------------------------------------------

func _unit_ready() -> void:
	pass


func _unit_physics(_delta: float) -> void:
	pass


## Called whenever a hostile action lands on this unit (threat hook).
func _on_attacked(_source: Unit, _amount: float) -> void:
	pass


func _on_died() -> void:
	pass


func _on_respawn() -> void:
	pass


func is_immune() -> bool:
	return false


# --- Ability use ----------------------------------------------------------

## Validates and starts an ability. Returns false (and emits error_message)
## if anything blocks it.
func try_use_ability(ability: Ability) -> bool:
	if is_dead:
		return false
	if is_stunned():
		return _fail("Can't do that while stunned")
	if casting != null:
		return _fail("Another action is in progress")
	if silence_remaining > 0.0:
		return _fail("Can't do that while silenced")
	if get_cooldown_remaining(ability) > 0.0:
		return _fail("Ability is not ready yet")
	if power < ability.cost:
		return _fail("Not enough %s" % power_name.to_lower())
	ability = mechanic.prepare(ability)
	if ability == null:
		return false

	var tgt := _resolve_target(ability)
	if tgt == null:
		return false
	var problem := validate_target(ability, tgt)
	if problem != "":
		return _fail(problem)
	if ability.kind != Ability.Kind.INSTANT and is_moving():
		return _fail("Can't do that while moving")

	if ability.triggers_gcd:
		gcd_remaining = GCD_DURATION
	match ability.kind:
		Ability.Kind.INSTANT:
			_commit(ability)
			_deliver(ability, tgt)
		Ability.Kind.CAST:
			_begin_cast(ability, tgt)  # Mana and cooldown are paid on completion.
		Ability.Kind.CHANNEL:
			_commit(ability)
			_begin_cast(ability, tgt)
	mechanic.on_used(ability)
	SoundBank.play(ability.sound, self)
	if ability.is_melee() and auto_attack != null:
		auto_attacking = true
	ability_used.emit(ability)
	return true


## Range, facing and LOS checks. Returns an error string, or "" if valid.
func validate_target(ability: Ability, tgt: Unit) -> String:
	if tgt == self:
		return ""
	if global_position.distance_to(tgt.global_position) > ability.max_range:
		return "Out of range"
	if ability.requires_facing and not is_facing(tgt):
		return "You are facing the wrong way"
	if ability.requires_los and not has_line_of_sight(tgt):
		return "Target not in line of sight"
	return ""


func cancel_cast(reason: String = "") -> void:
	if casting == null:
		return
	casting = null
	cast_target = null
	if reason != "":
		_fail(reason)


## Applies an ability's effect immediately. Projectiles call this on impact.
func apply_ability_effect(ability: Ability, tgt: Unit) -> void:
	if not is_instance_valid(tgt) or tgt.is_dead:
		return
	var amount := randf_range(ability.min_amount, ability.max_amount) * LevelRules.power(level)
	var hostile := tgt.faction != faction
	match ability.effect:
		Ability.Effect.DAMAGE:
			if hostile and randf() < LevelRules.miss_chance(level, tgt.level):
				tgt.receive_miss(self)
				_combat_timer = COMBAT_LINGER
				return  # A miss carries no follow-up effects either.
			amount *= outgoing_damage_multiplier() * StatRules.scaling(stats, ability)
			var crit := randf() < StatRules.crit_chance(stats, ability)
			if crit:
				amount *= StatRules.CRIT_MULTIPLIER
			if not tgt.take_damage(amount, self, ability, crit):
				return  # Parried or evaded: no follow-up effects.
			SoundBank.play(ability.impact_sound, tgt)
		Ability.Effect.HEAL:
			amount *= StatRules.scaling(stats, ability)
			var crit := randf() < StatRules.crit_chance(stats, ability)
			tgt.receive_heal(amount * (StatRules.CRIT_MULTIPLIER if crit else 1.0), crit)
		Ability.Effect.INTERRUPT:
			tgt.receive_interrupt(ability.lockout, self)
		Ability.Effect.TAUNT:
			tgt.receive_taunt(self)
	if ability.applies_aura and not tgt.is_dead:
		tgt.apply_aura(ability.aura_type, ability.display_name, ability.aura_duration,
			ability.aura_magnitude, self)
	if hostile:
		_combat_timer = COMBAT_LINGER
		gain_power(ability.power_gain)
		mechanic.on_hit(ability, tgt, amount)


## Applies (or refreshes) a crowd-control aura, subject to diminishing returns.
## Returns false if it was resisted (dead, evading, or DR-immune).
func apply_aura(type: Aura.Type, aura_name: String, duration: float, magnitude: float, source: Unit) -> bool:
	if is_dead or is_immune():
		return false
	if Aura.has_diminishing_returns(type):
		var entry: Dictionary = _dr.get(type, {"count": 0, "timer": 0.0})
		if entry["count"] >= DR_FACTORS.size():
			FloatingText.spawn(self, "Immune", Color.WHITE)
			_on_attacked(source, 0.0)
			return false
		duration *= DR_FACTORS[entry["count"]]
		entry["count"] += 1
		entry["timer"] = duration + DR_RESET_TIME
		_dr[type] = entry

	var existing: Aura = null
	for aura in auras:
		if aura.type == type and aura.source == source:
			existing = aura
			break
	if existing != null:
		existing.duration = duration
		existing.remaining = duration
		existing.magnitude = magnitude
	else:
		auras.append(Aura.new(type, aura_name, duration, magnitude, source))

	FloatingText.spawn(self, aura_name, Aura.COLORS[type])
	if type == Aura.Type.STUN:
		cancel_cast("Interrupted")
		mechanic.on_hard_cc()
	if source != null and source.faction != faction:
		_on_attacked(source, 0.0)
	return true


# --- Receiving effects ----------------------------------------------------

## Returns false if the hit was avoided (dead, evading, or parried).
## `ability` is the attack that caused it, if any (null for terrain).
## `damage_type` is only used when there's no ability (e.g. terrain).
func take_damage(amount: float, source: Unit, ability: Ability = null, crit := false,
		damage_type := Stats.DamageType.PHYSICAL) -> bool:
	if is_dead:
		return false
	if is_immune():
		FloatingText.spawn(self, "Evade", Color.WHITE)
		return false
	if ability != null and ability.is_melee() and has_aura(Aura.Type.PARRY):
		FloatingText.spawn(self, "Parry", Aura.COLORS[Aura.Type.PARRY])
		mechanic.on_parry(source)
		_on_attacked(source, 0.0)
		return false
	var type := ability.damage_type if ability != null else damage_type
	amount *= incoming_damage_multiplier() * (1.0 - StatRules.resist_fraction(stats, type))
	if source != null:
		_combat_timer = COMBAT_LINGER
	gain_power(amount * power_per_damage_taken)
	if amount > 0.0 and _hurt_sound_timer <= 0.0 and hurt_sound != &"":
		_hurt_sound_timer = HURT_SOUND_GAP
		SoundBank.play(hurt_sound, self)
	health = maxf(health - amount, 0.0)
	var color: Color = Color(1, 0.25, 0.2) if faction == Faction.FRIENDLY else Stats.DAMAGE_COLORS[type]
	FloatingText.spawn(self, str(roundi(amount)) + ("!" if crit else ""), color, 1.4 if crit else 1.0)
	refresh_nameplate()

	# Classic-style pushback: hard casts lose progress when hit, capped per cast.
	if casting != null and casting.kind == Ability.Kind.CAST and _cast_pushbacks < MAX_PUSHBACKS:
		cast_elapsed = maxf(cast_elapsed - PUSHBACK, 0.0)
		_cast_pushbacks += 1

	_on_attacked(source, amount)
	if health <= 0.0:
		die()
	return true


## An attack from `source` missed (level difference).
func receive_miss(source: Unit) -> void:
	FloatingText.spawn(self, "Miss", Color.WHITE)
	_combat_timer = COMBAT_LINGER
	_on_attacked(source, 0.0)


func receive_heal(amount: float, crit := false) -> void:
	if is_dead:
		return
	health = minf(health + amount, max_health)
	FloatingText.spawn(self, "+%d" % roundi(amount) + ("!" if crit else ""), Color(0.4, 1, 0.4), 1.4 if crit else 1.0)
	refresh_nameplate()


## Forced to attack `_source`. Only AI cares (see Enemy).
func receive_taunt(_source: Unit) -> void:
	pass


func receive_interrupt(lockout: float, source: Unit) -> void:
	if is_dead or is_immune():
		return
	if casting != null:
		cancel_cast("Interrupted")
		silence_remaining = lockout
		FloatingText.spawn(self, "Interrupted", Color(0.4, 0.9, 1))
	_on_attacked(source, 0.0)


## Recomputes max health (Stamina) and max mana (Psyche), keeping current
## values within the new maximums.
func refresh_stats() -> void:
	max_health = StatRules.max_health(_base_max_health, stats)
	if power_is_mana:
		max_power = StatRules.max_mana(_base_max_power, stats)
	health = minf(health, max_health)
	power = minf(power, max_power)
	if _nameplate != null:  # Not built yet on the first call from _ready.
		refresh_nameplate()


func gain_power(amount: float) -> void:
	if max_power > 0.0 and amount != 0.0:
		power = clampf(power + amount, 0.0, max_power)


func in_combat() -> bool:
	return _combat_timer > 0.0


## Strongest aura of a type's magnitude (0 if none).
func aura_magnitude(type: Aura.Type) -> float:
	var m := 0.0
	for aura in auras:
		if aura.type == type:
			m = maxf(m, aura.magnitude)
	return m


func outgoing_damage_multiplier() -> float:
	return mechanic.damage_multiplier() * (1.0 - aura_magnitude(Aura.Type.DAZED))


func incoming_damage_multiplier() -> float:
	return (1.0 + aura_magnitude(Aura.Type.EXPOSED)) * (1.0 - aura_magnitude(Aura.Type.GUARD))


## Current swing time for auto-attacks: haste speeds it up, SLUGGISH slows it.
func swing_time(base: float) -> float:
	return base / mechanic.haste() * (1.0 + aura_magnitude(Aura.Type.SLUGGISH))


func die() -> void:
	is_dead = true
	health = 0.0
	auras.clear()
	auto_attacking = false
	cancel_cast()
	velocity = Vector3.ZERO
	if _model == null:
		_visual.rotation.x = -PI / 2.0  # Placeholder "corpse"; models play a death clip.
	refresh_nameplate()
	_on_died()
	if respawn_time > 0.0:
		get_tree().create_timer(respawn_time).timeout.connect(respawn)


func respawn() -> void:
	is_dead = false
	health = max_health
	power = max_power if power_starts_full else 0.0
	mechanic.reset()
	_combat_timer = 0.0
	silence_remaining = 0.0
	_cooldowns.clear()
	auras.clear()
	_dr.clear()
	global_position = spawn_position
	velocity = Vector3.ZERO
	_visual.rotation = Vector3.ZERO
	reset_physics_interpolation()  # Teleport, don't glide.
	refresh_nameplate()
	_on_respawn()


# --- Queries --------------------------------------------------------------

func set_target(unit: Unit) -> void:
	if unit != target:
		auto_attacking = false
	target = unit


## Remaining lockout for an ability, including the GCD where it applies.
func get_cooldown_remaining(ability: Ability) -> float:
	var cd: float = _cooldowns.get(ability.id, 0.0)
	if ability.triggers_gcd:
		cd = maxf(cd, gcd_remaining)
	return cd


## The ability's own cooldown, ignoring the GCD.
func get_own_cooldown(ability: Ability) -> float:
	return _cooldowns.get(ability.id, 0.0)


## 0..1 fill for cooldown sweeps; uses whichever of own cooldown / GCD is longer.
func get_cooldown_fraction(ability: Ability) -> float:
	var own := get_own_cooldown(ability)
	var gcd := gcd_remaining if ability.triggers_gcd else 0.0
	if own > 0.0 and own >= gcd:
		return own / ability.cooldown
	if gcd > 0.0:
		return gcd / GCD_DURATION
	return 0.0


## Cast bar fill. Hard casts fill up; channels drain.
func get_cast_progress() -> float:
	if casting == null or casting.cast_time <= 0.0:
		return 0.0
	var t := clampf(cast_elapsed / casting.cast_time, 0.0, 1.0)
	return 1.0 - t if casting.kind == Ability.Kind.CHANNEL else t


func get_cast_remaining() -> float:
	if casting == null:
		return 0.0
	return maxf(casting.cast_time - cast_elapsed, 0.0)


func has_aura(type: Aura.Type) -> bool:
	for aura in auras:
		if aura.type == type:
			return true
	return false


func is_stunned() -> bool:
	return has_aura(Aura.Type.STUN)


func is_rooted() -> bool:
	return has_aura(Aura.Type.ROOT)


func can_move() -> bool:
	return not is_stunned() and not is_rooted()


## Movement speed factor from slows (strongest wins) and terrain.
func get_speed_multiplier() -> float:
	var slow := aura_magnitude(Aura.Type.SLOW)
	var terrain := 1.0
	match terrain_hazard:
		WorldGenerator.Hazard.WATER:
			terrain = WADING_SPEED
		WorldGenerator.Hazard.TAR:
			terrain = TAR_SPEED
	return (1.0 - slow) * terrain


## Turning in place doesn't count; translating or being airborne does.
func is_moving() -> bool:
	return Vector2(velocity.x, velocity.z).length() > 0.1 or not is_on_floor()


## True if the other unit is within this unit's front 180 degrees.
func is_facing(other: Unit) -> bool:
	var to := other.global_position - global_position
	to.y = 0.0
	if to.length_squared() < 0.01:
		return true
	var forward := -global_basis.z
	forward.y = 0.0
	return forward.normalized().dot(to.normalized()) >= 0.0


## Eye-to-eye ray against world geometry only. Call from physics frames.
func has_line_of_sight(other: Unit) -> bool:
	var from := global_position + Vector3.UP * EYE_HEIGHT
	var to := other.global_position + Vector3.UP * EYE_HEIGHT
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## The rigged model, or null for capsule units.
func get_model() -> CharacterModel:
	return _model


## Hostile plates only, within the Settings distance (hidden further out, MMO-style).
func apply_nameplate_settings() -> void:
	if _nameplate == null:
		return
	_nameplate.visible = faction == Faction.HOSTILE and Settings.value("interface", "nameplates")
	_nameplate.visibility_range_end = Settings.value("interface", "nameplate_distance")


func refresh_nameplate() -> void:
	_nameplate.text = "[%d] %s\n%d / %d" % [level, unit_name, ceili(health), roundi(max_health)]


# --- Internals ------------------------------------------------------------

func _fail(message: String) -> bool:
	error_message.emit(message)
	return false


func _resolve_target(ability: Ability) -> Unit:
	if ability.target_type != Ability.TargetType.ENEMY:
		return self
	if target == null:
		_fail("You have no target")
		return null
	if target.is_dead:
		_fail("Your target is dead")
		return null
	if target.faction == faction:
		_fail("Invalid target")
		return null
	return target


func _commit(ability: Ability) -> void:
	power -= ability.cost
	if ability.cooldown > 0.0:
		var cd := swing_time(ability.cooldown) if ability.is_auto_attack else ability.cooldown
		_cooldowns[ability.id] = cd


func _begin_cast(ability: Ability, tgt: Unit) -> void:
	casting = ability
	cast_target = tgt
	cast_elapsed = 0.0
	_cast_pushbacks = 0
	_channel_ticks = 0


func _deliver(ability: Ability, tgt: Unit) -> void:
	if ability.target_type == Ability.TargetType.AREA_AROUND_SELF:
		AreaPulse.spawn(self, ability.area_radius, ability.color)
		for node in get_tree().get_nodes_in_group("units"):
			var u := node as Unit
			if u.is_dead or u.faction == faction:
				continue
			if global_position.distance_to(u.global_position) > ability.area_radius:
				continue
			if ability.requires_los and not has_line_of_sight(u):
				continue
			apply_ability_effect(ability, u)
		return
	if ability.projectile_speed > 0.0 and tgt != self:
		Projectile.launch(self, tgt, ability)
	else:
		apply_ability_effect(ability, tgt)


func _update_cast(delta: float) -> void:
	if casting == null:
		return
	if is_moving():
		cancel_cast("Interrupted")
		return
	if not is_instance_valid(cast_target) or cast_target.is_dead:
		cancel_cast()
		return

	cast_elapsed += delta
	if casting.kind == Ability.Kind.CHANNEL:
		var interval := casting.cast_time / casting.tick_count
		while _channel_ticks < casting.tick_count and cast_elapsed >= interval * (_channel_ticks + 1):
			_channel_ticks += 1
			_deliver(casting, cast_target)
		if _channel_ticks >= casting.tick_count:
			cancel_cast()
	elif cast_elapsed >= casting.cast_time:
		var ability := casting
		var tgt := cast_target
		var problem := validate_target(ability, tgt)  # Re-checked at completion.
		if problem != "":
			cancel_cast(problem)
			return
		cancel_cast()
		_commit(ability)
		_deliver(ability, tgt)


## Footsteps by distance travelled on the ground; hurt-sound rate limit.
func _update_sounds(delta: float) -> void:
	_hurt_sound_timer = maxf(_hurt_sound_timer - delta, 0.0)
	if footstep_sound == &"" or is_dead or not is_on_floor():
		return
	_stride += Vector2(velocity.x, velocity.z).length() * delta
	if _stride >= STRIDE:
		_stride = 0.0
		SoundBank.play(footstep_sound, self)


## Swings at the target whenever the timer is up and it's in reach. The timer
## keeps counting while out of range, so the first swing on arrival is instant.
func _update_auto_attack(delta: float) -> void:
	_swing_timer = maxf(_swing_timer - delta, 0.0)
	if not auto_attacking or auto_attack == null:
		return
	if not is_instance_valid(target) or target.is_dead or target.faction == faction:
		auto_attacking = false
		return
	if _swing_timer > 0.0 or is_stunned() or casting != null:
		return
	if validate_target(auto_attack, target) != "":
		return
	_swing_timer = swing_time(auto_attack.cooldown)
	apply_ability_effect(auto_attack, target)
	auto_attacked.emit()


## Samples the world's terrain hazard at the unit's feet; tar burns on a timer.
func _update_terrain_hazard(delta: float) -> void:
	var gen := WorldGenerator.active
	if gen == null or is_dead:
		terrain_hazard = WorldGenerator.Hazard.NONE
		return
	var feet := global_position
	terrain_hazard = gen.hazard_at(feet.x, feet.z, feet.y)
	if terrain_hazard != WorldGenerator.Hazard.TAR:
		_tar_timer = TAR_TICK * 0.5  # First burn comes quickly after stepping in.
		return
	_tar_timer -= delta
	if _tar_timer <= 0.0:
		_tar_timer += TAR_TICK
		take_damage(TAR_DAMAGE, null, null, false, Stats.DamageType.FIRE)


func _tick_timers(delta: float) -> void:
	gcd_remaining = maxf(gcd_remaining - delta, 0.0)
	silence_remaining = maxf(silence_remaining - delta, 0.0)
	for id: StringName in _cooldowns.keys():
		_cooldowns[id] -= delta
		if _cooldowns[id] <= 0.0:
			_cooldowns.erase(id)
	for i in range(auras.size() - 1, -1, -1):
		auras[i].remaining -= delta
		if auras[i].remaining <= 0.0:
			auras.remove_at(i)
	for type: int in _dr.keys():
		_dr[type]["timer"] -= delta
		if _dr[type]["timer"] <= 0.0:
			_dr.erase(type)
	_combat_timer = maxf(_combat_timer - delta, 0.0)
	if is_dead:
		return
	var ooc := not in_combat()
	if max_power > 0.0:
		var regen := power_regen + (power_regen_ooc if ooc else 0.0)
		if power_is_mana:
			regen *= StatRules.regen_multiplier(stats)
		var rate := regen - (power_decay_ooc if ooc else 0.0)
		gain_power(rate * delta)
	if ooc and health_regen_ooc > 0.0 and health < max_health:
		health = minf(health + max_health * health_regen_ooc * StatRules.regen_multiplier(stats) * delta, max_health)
		refresh_nameplate()


## Placeholder body: capsule + "nose" box so facing is readable.
func _build_body() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	_visual = Node3D.new()
	add_child(_visual)

	_stun_stars = StunStars.new()
	_stun_stars.position.y = 2.05
	add_child(_stun_stars)

	if model_path != "":
		_model = CharacterModel.new()
		_model.model_path = model_path
		_visual.add_child(_model)
		ability_used.connect(_model.notify_ability_used)
		auto_attacked.connect(func() -> void: _model.notify_auto_attack(auto_attack))
		_build_nameplate()
		return

	var mat := StandardMaterial3D.new()
	mat.albedo_color = body_color
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.4
	body_mesh.height = 1.8
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.material_override = mat
	body.position.y = 0.9
	_visual.add_child(body)

	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = body_color.darkened(0.5)
	var nose_mesh := BoxMesh.new()
	nose_mesh.size = Vector3(0.2, 0.2, 0.4)
	var nose := MeshInstance3D.new()
	nose.mesh = nose_mesh
	nose.material_override = nose_mat
	nose.position = Vector3(0, 1.5, -0.45)
	_visual.add_child(nose)
	_build_nameplate()


func _build_nameplate() -> void:
	_nameplate = Label3D.new()
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.position.y = 2.3
	_nameplate.font_size = 32
	_nameplate.outline_size = 8
	_nameplate.fixed_size = true
	_nameplate.pixel_size = 0.0009
	_nameplate.modulate = Color(1, 0.45, 0.35) if faction == Faction.HOSTILE else Color(0.5, 1, 0.5)
	add_child(_nameplate)
	apply_nameplate_settings()
	refresh_nameplate()
