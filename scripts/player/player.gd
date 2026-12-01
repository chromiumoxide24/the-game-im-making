class_name Player
extends Unit
## WoW-style controller: keyboard turning, RMB steering, LMB free-look,
## both buttons to run, tab/click targeting, right-click looting and a
## spell-queue window (Settings: gameplay/spell_queue).
##
## Input events only queue requests; they are resolved in the physics frame
## because targeting and ability checks raycast the physics space.

const TAB_RANGE := 45.0
const CLICK_DRAG_THRESHOLD := 6.0   ## Pixels of mouse travel before a click becomes a drag.
const XP_COLOR := Color(0.75, 0.5, 1.0)

@export var turn_speed := 3.0       ## Radians/s for keyboard turning.
@export var mouse_sensitivity := 0.005  ## Radians per pixel, times the Settings multiplier.
@export var jump_velocity := 7.3    ## Apex ~1.5 m, matching WoW's jump height.
@export var air_gravity := 17.6     ## ~1.8x Earth (WoW's value); short, snappy arc.
@export var backpedal_factor := 0.6

var abilities: Array[Ability] = []
var class_id: StringName = ClassBook.DEFAULT
var equipment := Equipment.new(stats)
var inventory := Inventory.new()
var money := 0
var xp := 0                ## Progress into the current level.
var talents: Talents

## Right-clicked a corpse or chest in range.
signal loot_opened(source: LootSource)
signal money_changed
## Esc with nothing left to cancel (no cast, no target).
signal menu_requested
signal died
signal level_changed
signal xp_changed
var camera_rig: CameraRig
var target_in_los := false  ## Cached per physics frame for the HUD.
var autorun := false

var _lmb := false
var _rmb := false
var _drag := 0.0
var _press_pos := Vector2.ZERO
var _keyboard_turning := false
var _queued_slot := -1
var _queued_tab := false
var _queued_click := false
var _click_was_right := false
var _ring: MeshInstance3D
var _saved_vitals := {}  ## Health and power from a save, applied once stats exist.


## A player character of the given class (stats, power, kit, mechanic).
static func create(spawn_point: Vector3, character_name: String, cls: StringName) -> Player:
	var p := Player.new()
	p.unit_name = character_name
	p.class_id = cls
	p.faction = Unit.Faction.FRIENDLY
	ClassBook.apply(p, cls)
	p.talents = Talents.new(p)
	p.body_color = Color(0.3, 0.45, 0.8)
	p.model_path = "res://assets/characters/player/Player_TPose.fbx"
	p.respawn_time = 5.0
	p.position = spawn_point
	return p


func _unit_ready() -> void:
	add_to_group("player")
	if get_model() != null:
		var gear := GearVisuals.new()
		gear.model = get_model()
		gear.equipment = equipment
		add_child(gear)

	camera_rig = CameraRig.new()
	camera_rig.follow = self
	add_child(camera_rig)

	# Target selection ring, drawn under whatever is targeted.
	var torus := TorusMesh.new()
	torus.inner_radius = 0.65
	torus.outer_radius = 0.8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.2, 0.15)
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = mat
	_ring.scale = Vector3(1, 0.15, 1)
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring)

	if not _saved_vitals.is_empty():
		health = clampf(float(_saved_vitals["health"]), 1.0, max_health)
		power = clampf(float(_saved_vitals["power"]), 0.0, max_power)


## Sets the level and the class stats for it. Before the player enters the
## tree this only sets the base values that _ready builds from.
func set_level(new_level: int) -> void:
	level = clampi(new_level, 1, LevelRules.MAX_LEVEL)
	var base_health := ClassBook.base_health_at(level)
	if is_inside_tree():
		_base_max_health = base_health
	else:
		max_health = base_health
	stats.set_base(ClassBook.stats_at(class_id, level))  # Emits changed -> refresh_stats once in the tree.
	level_changed.emit()


func add_xp(amount: int) -> void:
	if amount <= 0 or level >= LevelRules.MAX_LEVEL:
		return
	xp += amount
	FloatingText.spawn(self, "+%d XP" % amount, XP_COLOR, 0.9)
	while level < LevelRules.MAX_LEVEL and xp >= LevelRules.xp_to_next(level):
		xp -= LevelRules.xp_to_next(level)
		_level_up()
	if level >= LevelRules.MAX_LEVEL:
		xp = 0
	xp_changed.emit()


## Experience for a kill this player had a hand in (see Enemy._on_died).
func reward_kill(enemy: Enemy) -> void:
	add_xp(roundi(LevelRules.kill_xp(level, enemy.level) * enemy.xp_multiplier))


## Debug: straight to the next level.
func debug_level_up() -> void:
	if level >= LevelRules.MAX_LEVEL:
		error_message.emit("Already at the level cap")
		return
	xp = 0
	_level_up()
	xp_changed.emit()


func _level_up() -> void:
	set_level(level + 1)
	health = max_health
	if power_is_mana:
		power = max_power
	FloatingText.spawn(self, "Level %d!" % level, Color(1.0, 0.85, 0.3), 1.8, true)


## Character state for a save file (see SaveGame for the full layout).
func save_state() -> Dictionary:
	return {
		"level": level,
		"xp": xp,
		"talents": talents.to_data(),
		"health": health,
		"power": power,
		"money": money,
		"inventory": inventory.to_data(),
		"equipment": equipment.to_data(),
	}


## Restores `save_state()` output. Call before the player enters the tree.
func load_state(data: Dictionary) -> void:
	money = maxi(int(data.get("money", 0)), 0)
	set_level(int(data.get("level", 1)))
	xp = clampi(int(data.get("xp", 0)), 0, maxi(LevelRules.xp_to_next(level) - 1, 0))
	if data.get("talents") is Dictionary:
		talents.load_data(data["talents"])
	if data.get("equipment") is Dictionary:
		equipment.load_data(data["equipment"])
	if data.get("inventory") is Dictionary:
		inventory.load_data(data["inventory"])
	if data.get("health") is float:
		_saved_vitals = {"health": data["health"], "power": data.get("power", 0.0)}


func add_money(amount: int) -> void:
	money += amount
	money_changed.emit()
	FloatingText.spawn(self, "+$%d" % amount, Color(1.0, 0.85, 0.3))


## Debug: puts the test kit (gear, bags, junk) into the bags.
func give_test_items() -> void:
	ItemBook.give_test_items(inventory)


## Debug: toggles a +100 Fire Resistance bonus (for testing against tar).
func toggle_debug_fire_resistance() -> void:
	if stats.has_bonus(&"debug"):
		stats.remove_bonus(&"debug")
		FloatingText.spawn(self, "Debug fire resistance off", Color.WHITE)
	else:
		stats.set_bonus(&"debug", {Stats.Stat.FIRE_RESISTANCE: 100.0})
		FloatingText.spawn(self, "+100 Fire Resistance (debug)", Stats.DAMAGE_COLORS[Stats.DamageType.FIRE])


## Turns the character and snaps the camera behind it (after teleports).
func face(yaw: float) -> void:
	rotation.y = yaw
	camera_rig.yaw = yaw


## Action bar buttons route through here so clicks share the keybind path.
func use_slot(index: int) -> void:
	_queued_slot = index


func camera_should_follow() -> bool:
	return not (_lmb or _rmb) and (is_moving() or _keyboard_turning)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				_on_mouse_button(mb)
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					camera_rig.zoom(-1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					camera_rig.zoom(1.0)
	elif event is InputEventMouseMotion:
		if _lmb or _rmb:
			var rel := (event as InputEventMouseMotion).relative
			_drag += rel.length()
			var sens: float = mouse_sensitivity * Settings.value("controls", "mouse_sensitivity")
			camera_rig.yaw -= rel.x * sens
			camera_rig.pitch -= rel.y * sens * (-1.0 if Settings.value("controls", "invert_y") else 1.0)
			if _rmb and not is_stunned():
				rotation.y = camera_rig.yaw
	elif event.is_action_pressed("target_next"):
		_queued_tab = true
	elif event.is_action_pressed("cancel"):
		_queued_slot = -1
		if casting != null:
			cancel_cast()
		elif target != null:
			set_target(null)
		else:
			menu_requested.emit()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("autorun"):
		autorun = not autorun
	else:
		for i in abilities.size():
			if event.is_action_pressed("ability_%d" % (i + 1)):
				_queued_slot = i
				return


func _on_mouse_button(mb: InputEventMouseButton) -> void:
	var left := mb.button_index == MOUSE_BUTTON_LEFT
	if mb.pressed:
		if not _lmb and not _rmb:
			_press_pos = mb.position
			_drag = 0.0
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if left:
			_lmb = true
		else:
			_rmb = true
			if not is_stunned():
				rotation.y = camera_rig.yaw  # RMB snaps the character to the camera.
		return

	# Ignore releases for presses we never saw (e.g. pressed on a UI button).
	if left:
		if not _lmb:
			return
		_lmb = false
	else:
		if not _rmb:
			return
		_rmb = false
	if not _lmb and not _rmb:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.warp_mouse(_press_pos)
		if _drag < CLICK_DRAG_THRESHOLD:
			_queued_click = true
			_click_was_right = not left


func _unit_physics(delta: float) -> void:
	_release_stale_mouse_look()
	_process_queued_input()
	_move(delta)
	target_in_los = target != null and has_line_of_sight(target)
	_ring.visible = target != null
	if target != null:
		_ring.global_position = target.global_position + Vector3.UP * 0.05


## Drops mouse-look if a button release was missed (e.g. focus lost mid-drag),
## which would otherwise leave the cursor captured.
func _release_stale_mouse_look() -> void:
	if _lmb and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_lmb = false
	if _rmb and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_rmb = false
	if not _lmb and not _rmb and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process_queued_input() -> void:
	if _queued_tab:
		_queued_tab = false
		_cycle_target()
	if _queued_click:
		_queued_click = false
		_click_under_cursor(_press_pos, _click_was_right)
	if _queued_slot < 0:
		return
	var ability := abilities[_queued_slot]
	var wait := maxf(get_cooldown_remaining(ability), get_cast_remaining())
	if wait > 0.0 and wait <= Settings.value("gameplay", "spell_queue"):
		return  # Held until ready, so chain-casting doesn't need frame-perfect presses.
	_queued_slot = -1
	try_use_ability(ability)


func _move(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= air_gravity * delta
	if is_dead or is_stunned():
		velocity.x = 0.0
		velocity.z = 0.0
		_keyboard_turning = false
		move_and_slide()
		return

	if Input.is_action_just_pressed("move_forward") or Input.is_action_just_pressed("move_back"):
		autorun = false

	var forward := Input.get_axis("move_back", "move_forward")
	if autorun or (_lmb and _rmb):
		forward = 1.0
	var strafe := Input.get_axis("strafe_left", "strafe_right")
	var turn := Input.get_axis("turn_right", "turn_left")  # +1 = left.

	# With RMB held, A/D strafe instead of turning.
	if _rmb:
		strafe = clampf(strafe - turn, -1.0, 1.0)
		_keyboard_turning = false
	else:
		rotation.y += turn * turn_speed * delta
		_keyboard_turning = turn != 0.0

	var local := Vector3(strafe, 0.0, -forward)
	if local.length() > 1.0:
		local = local.normalized()
	var speed := move_speed * get_speed_multiplier() * (backpedal_factor if forward < 0.0 else 1.0)
	if is_rooted():
		speed = 0.0  # Rooted: can still turn, jump in place and cast.
	var horizontal := global_basis * local * speed
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
	move_and_slide()


## Cycles nearest-first through hostile, on-screen, visible units.
func _cycle_target() -> void:
	var cam := camera_rig.camera
	var view := get_viewport().get_visible_rect()
	var candidates: Array[Unit] = []
	for node in get_tree().get_nodes_in_group("units"):
		var u := node as Unit
		if u == self or u.is_dead or u.faction == faction:
			continue
		if global_position.distance_to(u.global_position) > TAB_RANGE:
			continue
		var p := u.global_position + Vector3.UP
		if cam.is_position_behind(p) or not view.has_point(cam.unproject_position(p)):
			continue
		if not has_line_of_sight(u):
			continue
		candidates.append(u)
	if candidates.is_empty():
		return
	var origin := global_position
	candidates.sort_custom(func(a: Unit, b: Unit) -> bool:
		return origin.distance_squared_to(a.global_position) < origin.distance_squared_to(b.global_position))
	var i := candidates.find(target)  # -1 when untargeted, so we start at nearest.
	set_target(candidates[(i + 1) % candidates.size()])


## Left click targets. Right click targets a living unit, otherwise loots
## the corpse or chest under the cursor.
func _click_under_cursor(screen_pos: Vector2, right: bool) -> void:
	var cam := camera_rig.camera
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 200.0
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK | UNIT_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var body: Node = hit.get("collider")
	var unit := body as Unit
	if unit != null and (not right or not unit.is_dead):
		set_target(unit)
		return
	if not right or is_dead:
		return
	var source := LootSource.under_cursor(cam, screen_pos, body)
	if source == null:
		return
	if source.global_position.distance_to(global_position) > LootSource.RANGE:
		error_message.emit("You are too far away.")
	elif Settings.value("gameplay", "auto_loot"):
		var problem := source.loot.take_all(self)  # Leftovers (full bags) open the window.
		if problem != "":
			error_message.emit(problem)
			loot_opened.emit(source)
	else:
		loot_opened.emit(source)


func _on_died() -> void:
	autorun = false
	died.emit()


func _on_respawn() -> void:
	autorun = false
