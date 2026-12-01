class_name Enemy
extends Unit
## Basic MMO mob: proximity aggro, threat table, chase-to-range, leash and
## evade back to spawn. Abilities are tried in list order each frame.
## Enemies sharing a pack_id pull together and reset together.

enum State { IDLE, COMBAT, EVADE }

const EVADE_SPEED_FACTOR := 1.6
## Falling this far below spawn (e.g. ground streamed out underneath) sends it home.
const FALL_RESCUE_DEPTH := 30.0

@export var aggro_radius := 12.0
@export var leash_radius := 45.0     ## Max distance from spawn before resetting.
@export var engage_range := 2.5      ## Stops closing in at this distance.
@export var passive := false         ## Never aggros or fights back (training dummy).
@export var pack_id: StringName = &""
@export var pack_link_radius := 20.0 ## Pack-mates within this range join a pull.
@export var loot_table: StringName = &"mob"  ## LootBook table rolled on death; "" = none.
@export var xp_multiplier := 1.0     ## On top of LevelRules.kill_xp (tougher templates give more).

var abilities: Array[Ability] = []
var state := State.IDLE

var _threat: Dictionary = {}  # Unit -> float
var _loot: LootSource


func _unit_physics(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	if global_position.y < spawn_position.y - FALL_RESCUE_DEPTH:
		_return_home()
		return
	if is_dead or passive:
		_stop()
	else:
		match state:
			State.IDLE:
				_idle()
			State.COMBAT:
				_combat()
			State.EVADE:
				_evade()
	move_and_slide()


func is_immune() -> bool:
	return state == State.EVADE


func _on_attacked(source: Unit, amount: float) -> void:
	if passive or is_dead or state == State.EVADE or source == null or source == self:
		return
	_add_threat(source, amount + 1.0)  # +1 so zero-damage actions (CC, interrupts) still aggro.


func _unit_ready() -> void:
	_loot = LootSource.new()
	_loot.display_name = unit_name
	add_child(_loot)


func _on_died() -> void:
	if passive:
		return
	if loot_table != &"":
		_loot.fill(LootBook.roll(loot_table))
	for key: Variant in _threat.keys():  # Anyone who fought it gets the XP.
		if is_instance_valid(key) and key is Player:
			(key as Player).reward_kill(self)


func _on_respawn() -> void:
	_loot.clear()
	state = State.IDLE
	_threat.clear()
	set_target(null)


func _idle() -> void:
	_stop()
	for node in get_tree().get_nodes_in_group("units"):
		var other := node as Unit
		if other.is_dead or other.faction == faction:
			continue
		if global_position.distance_to(other.global_position) <= aggro_radius and has_line_of_sight(other):
			_add_threat(other, 1.0)
			return


func _combat() -> void:
	for key: Variant in _threat.keys():  # Untyped: entries may be freed (e.g. a respec).
		if not is_instance_valid(key) or (key as Unit).is_dead:
			_threat.erase(key)
	if _threat.is_empty() or global_position.distance_to(spawn_position) > leash_radius:
		_begin_evade()
		return

	var top: Unit = null
	var best := -1.0
	for u: Unit in _threat:
		if _threat[u] > best:
			best = _threat[u]
			top = u
	set_target(top)

	if is_stunned():
		_stop()
		return
	_face(top.global_position)

	if casting != null:
		_stop()  # Moving would cancel the cast.
		return
	var dist := global_position.distance_to(top.global_position)
	if dist > engage_range or not has_line_of_sight(top):
		_move_toward(top.global_position, move_speed)
	else:
		_stop()

	for ability in abilities:
		if get_cooldown_remaining(ability) > 0.0 or power < ability.cost:
			continue
		if ability.kind != Ability.Kind.INSTANT and is_moving():
			continue
		if validate_target(ability, top) != "":
			continue
		if try_use_ability(ability):
			break


func _return_home() -> void:
	_begin_evade()
	state = State.IDLE
	health = max_health
	global_position = spawn_position
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	refresh_nameplate()


func _begin_evade() -> void:
	state = State.EVADE
	_threat.clear()
	auras.clear()  # Resetting mobs shed all debuffs.
	cancel_cast()
	set_target(null)
	for mate in _pack_mates():
		if mate.state == State.COMBAT:
			mate._begin_evade()


func _evade() -> void:
	var to := spawn_position - global_position
	to.y = 0.0
	if to.length() < 0.5:
		state = State.IDLE
		health = max_health
		refresh_nameplate()
		_stop()
		return
	_face(spawn_position)
	_move_toward(spawn_position, move_speed * EVADE_SPEED_FACTOR)


## Jumps `source` to the top of the threat table (10% over the current top).
func receive_taunt(source: Unit) -> void:
	if passive or is_dead or is_immune():
		return
	_on_attacked(source, 0.0)
	var top := 0.0
	for v: float in _threat.values():
		top = maxf(top, v)
	_threat[source] = top * 1.1 + 10.0


func _add_threat(unit: Unit, amount: float) -> void:
	_threat[unit] = _threat.get(unit, 0.0) + amount
	if state != State.IDLE:
		return
	state = State.COMBAT  # Set before alerting so the chain can't loop back.
	for mate in _pack_mates():
		if mate.state == State.IDLE and global_position.distance_to(mate.global_position) <= pack_link_radius:
			mate._add_threat(unit, 0.5)


## Living, non-passive enemies sharing this enemy's pack_id.
func _pack_mates() -> Array[Enemy]:
	var mates: Array[Enemy] = []
	if pack_id == &"":
		return mates
	for node in get_tree().get_nodes_in_group("units"):
		var other := node as Enemy
		if other != null and other != self and other.pack_id == pack_id and not other.is_dead and not other.passive:
			mates.append(other)
	return mates


func _move_toward(point: Vector3, speed: float) -> void:
	if not can_move():
		_stop()
		return
	var dir := point - global_position
	dir.y = 0.0
	dir = dir.normalized()
	speed *= get_speed_multiplier()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed


func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _face(point: Vector3) -> void:
	var flat := Vector3(point.x, global_position.y, point.z)
	if global_position.distance_squared_to(flat) > 0.01:
		look_at(flat, Vector3.UP)
