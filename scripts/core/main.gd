extends Node3D
## Combat sandbox: builds the arena, environment, player, enemy camps and HUD
## procedurally, so the only scene file is this root.
## Uses the first saved character's name and class (read-only: the sandbox
## never saves, and deaths here respawn). F1-F4 swap class on the spot (keeping
## the level); Shift+F6 gains a level; Shift+F5 toggles +100 Fire Resistance;
## Shift+F4 adds the test items to the bags.

const SPAWN := Vector3(0, 0.05, 8)

var _player: Player
var _hud: Hud


func _ready() -> void:
	InputSetup.register()
	Settings.init(get_tree())
	add_child(Atmosphere.new())
	_build_arena()
	var chest := Chest.new()  # Refills, so loot can be tested repeatedly.
	chest.refill_time = 30.0
	chest.position = Vector3(4.0, 0.0, 4.0)
	chest.rotation.y = -PI / 4.0
	add_child(chest)
	var saved := {}
	for slot in SaveGame.SLOTS:
		saved = SaveGame.read(slot)
		if not saved.is_empty():
			break
	_spawn_player(saved.get("name", "You"), saved.get("class", ClassBook.DEFAULT), SPAWN)
	_spawn_enemies()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F5 and key.shift_pressed:
		_player.toggle_debug_fire_resistance()
		return
	if key.keycode == KEY_F4 and key.shift_pressed:
		_player.give_test_items()
		return
	if key.keycode == KEY_F6 and key.shift_pressed:
		_player.debug_level_up()
		return
	var i := key.keycode - KEY_F1
	if i >= 0 and i < ClassBook.IDS.size():
		var pos := _player.global_position
		var character_name := _player.unit_name
		var level := _player.level
		_player.queue_free()
		_hud.queue_free()
		_spawn_player(character_name, ClassBook.IDS[i], pos, level)


func _build_arena() -> void:
	var ground := GameMaterials.noise_material(Color(0.30, 0.27, 0.19), Color(0.46, 0.42, 0.30), 0.04)
	var stone := GameMaterials.noise_material(Color(0.32, 0.31, 0.29), Color(0.52, 0.50, 0.46), 0.08)

	_add_block(Vector3(0, -0.5, 0), Vector3(240, 1, 240), ground)

	# Pillars for line-of-sight play.
	for p: Vector2 in [Vector2(-8, -18), Vector2(8, -18), Vector2(-12, -38), Vector2(14, -40),
			Vector2(22, -30), Vector2(-20, -25), Vector2(30, -55)]:
		_add_block(Vector3(p.x, 3, p.y), Vector3(2, 6, 2), stone)

	# Ruined walls.
	_add_block(Vector3(0, 1.5, -62), Vector3(30, 3, 1.5), stone)
	_add_block(Vector3(-32, 1.5, -48), Vector3(1.5, 3, 20), stone)

	# Jumpable steps.
	_add_block(Vector3(12, 0.4, 4), Vector3(4, 0.8, 4), stone)
	_add_block(Vector3(16, 0.8, 4), Vector3(4, 1.6, 4), stone)


func _spawn_player(character_name: String, cls: StringName, pos: Vector3, level := 1) -> void:
	_player = Player.create(pos, character_name, cls)
	_player.set_level(level)
	add_child(_player)
	_hud = Hud.new()
	_hud.player = _player
	add_child(_hud)


func _spawn_enemies() -> void:
	add_child(EnemyBook.create(&"training_dummy", Vector3(-6, 0, -4)))
	for pos: Vector3 in [Vector3(-4, 0, -28), Vector3(0, 0, -31), Vector3(4, 0, -28)]:
		_spawn_in_pack(&"ash_ghoul", pos, &"ghoul_camp", 2)
	for pos: Vector3 in [Vector3(24, 0, -46), Vector3(30, 0, -42)]:
		_spawn_in_pack(&"ash_cultist", pos, &"cultist_camp", 3)
	add_child(EnemyBook.create(&"bonewalker_brute", Vector3(-34, 0, -62), 4))


func _spawn_in_pack(template: StringName, pos: Vector3, pack: StringName, level: int) -> void:
	var e := EnemyBook.create(template, pos, level)
	e.pack_id = pack
	add_child(e)


func _add_block(pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = Unit.WORLD_MASK
	body.collision_mask = 0

	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.add_child(shape)

	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = box_mesh
	mesh.material_override = mat
	body.add_child(mesh)
	add_child(body)
