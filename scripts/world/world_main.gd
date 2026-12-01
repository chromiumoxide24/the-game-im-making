extends Node3D
## World prototype: streamed procedural terrain with the four starter biomes,
## camps, and caves you can enter (F) and leave from their daylight exit.
##
## Flow: title screen (save slots) -> character creation for an empty slot
## -> the world. Each character gets its own world seed. Esc opens the game
## menu (save anywhere); closing the window saves too. Permadeath: dying
## deletes the slot's save and shows the death screen.
##
## Debug: hold Shift to move 4x faster; F1-F4 teleport to the nearest
## Ash Wastes / Swamp / Wilderness / Tar Desert; F5 nearest tar pit;
## F6 nearest swamp water; F7 nearest camp (in a cave: nearest pack);
## Shift+F7 nearest cave mouth; Shift+F6 gain a level; Shift+F5 toggle
## +100 Fire Resistance; Shift+F4 add the test items to the bags.
## (F9+ are editor debugger shortcuts when the game runs embedded.)

const DEBUG_SPEED_FACTOR := 4.0
const FALL_LIMIT := -30.0
const SEARCH_STEP := 40.0
const SEARCH_DIRECTIONS := 24
const INTERACT_RADIUS := 4.0
const CAVE_FACING := -PI / 2.0     ## Caves run along +X from the entrance.
const EXIT_CLEARANCE := 7.0        ## Metres beyond the mouth point when leaving a cave.

var generator: WorldGenerator
var player: Player

var _slot := -1                    ## Save slot being played.
var _game_menu: GameMenu

var _streamer: WorldStreamer
var _atmosphere: Atmosphere
var _director: SpawnDirector
var _hud: Hud
var _debug_label: Label
var _base_speed := 0.0

var _cave: CaveInterior            ## Non-null while the player is inside one.
var _cave_name := ""
var _cave_return := Vector3.ZERO   ## Overworld spot to come back out at.
var _cave_return_yaw := 0.0
var _torch: OmniLight3D
var _cave_in_reach: Dictionary = {} ## Cave POI whose mouth the player stands at.


func _ready() -> void:
	InputSetup.register()
	Settings.init(get_tree())
	get_tree().paused = false  # Coming back from the game menu.
	_show_title()


func _show_title() -> void:
	var title := TitleScreen.new()
	add_child(title)
	title.continue_requested.connect(func(slot: int, data: Dictionary) -> void:
		title.queue_free()
		_begin(slot, data))
	title.new_requested.connect(func(slot: int) -> void:
		title.queue_free()
		_show_creation(slot))


func _show_creation(slot: int) -> void:
	var creation := CharacterCreation.new()
	add_child(creation)
	creation.cancelled.connect(func() -> void:
		creation.queue_free()
		_show_title())
	creation.created.connect(func(character_name: String, cls: StringName) -> void:
		creation.queue_free()
		_begin(slot, {"name": character_name, "class": cls, "seed": SaveGame.new_seed()})
		_save())  # On disk from the first moment, so the slot is taken.


## Builds the world for a save (or a fresh character: just name, class and seed).
func _begin(slot: int, data: Dictionary) -> void:
	_slot = slot
	generator = WorldGenerator.new(data["seed"])
	WorldGenerator.active = generator
	_atmosphere = Atmosphere.new()
	add_child(_atmosphere)
	_add_water()
	_streamer = WorldStreamer.new()
	_streamer.generator = generator
	add_child(_streamer)

	player = Player.create(Vector3.ZERO, data["name"], data["class"])
	player.respawn_time = 0.0  # Permadeath.
	player.load_state(data)
	var cave: Variant = data.get("cave")
	var spawn := SaveGame.vec_from(data.get("position"), Vector3.INF)
	if cave is Dictionary:
		spawn = SaveGame.vec_from(cave.get("return"), Vector3.INF)  # Overworld anchor while inside.
	if spawn == Vector3.INF:
		spawn = _find_biome(Biome.Id.ASH_WASTES)  # New character: searches out from the origin.
	else:
		spawn.y = maxf(spawn.y, generator.height_at(spawn.x, spawn.z) + 0.05)
	_streamer.load_around_now(spawn)
	player.position = spawn
	add_child(player)
	player.face(float(data.get("yaw", 0.0)))
	player.died.connect(_on_player_died)
	_base_speed = player.move_speed
	_streamer.target = player
	_atmosphere.follow = player

	_director = SpawnDirector.new()
	_director.generator = generator
	_director.player = player
	add_child(_director)

	_hud = Hud.new()
	_hud.player = player
	add_child(_hud)
	_build_debug_overlay()

	_game_menu = GameMenu.new()
	add_child(_game_menu)
	player.menu_requested.connect(func() -> void:
		if not player.is_dead:
			_game_menu.open())
	_game_menu.save_requested.connect(func() -> void:
		_game_menu.show_status("Saved." if _save() else "Couldn't save. See the Output log."))
	_game_menu.leave_requested.connect(_leave_game)

	if cave is Dictionary:
		_open_cave(int(cave.get("seed", 0)), int(cave.get("biome", 0)), spawn, float(cave.get("return_yaw", 0.0)))
		_place_player(SaveGame.vec_from(data.get("position"), _cave.start_position))
		player.face(float(data.get("yaw", CAVE_FACING)))


# --- Saving and permadeath -------------------------------------------------------

## Writes the current character to its slot. Never while dead (the save is
## already gone). Returns false if nothing was written.
func _save() -> bool:
	if player == null or player.is_dead or _slot < 0:
		return false
	var data := player.save_state()
	data["name"] = player.unit_name
	data["class"] = String(player.class_id)
	data["seed"] = generator.seed_value
	data["location"] = _location_name()
	data["position"] = SaveGame.vec_to(player.global_position)
	data["yaw"] = player.rotation.y
	data["cave"] = null
	if _cave != null:
		data["cave"] = {
			"seed": _cave.cave_seed, "biome": _cave.biome,
			"return": SaveGame.vec_to(_cave_return), "return_yaw": _cave_return_yaw,
		}
	return SaveGame.write(_slot, data)


func _leave_game(to_desktop: bool) -> void:
	if not _save():
		_game_menu.show_status("Couldn't save, so you haven't left. See the Output log.")
		return
	get_tree().paused = false
	if to_desktop:
		get_tree().quit()
	else:
		get_tree().reload_current_scene()  # Back to the title screen.


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save()  # Closing the window is "save and quit", never a way to undo.


func _on_player_died() -> void:
	SaveGame.delete(_slot)
	_game_menu.close()
	var screen := DeathScreen.new()
	screen.character_name = player.unit_name
	screen.class_id = player.class_id
	screen.level = player.level
	screen.location = _location_name()
	screen.money = player.money
	add_child(screen)
	screen.finished.connect(get_tree().reload_current_scene)


func _location_name() -> String:
	if _cave != null:
		return _cave_name
	var pos := player.global_position
	return Biome.NAMES[Biome.dominant(generator.biome_weights(pos.x, pos.z))]


func _exit_tree() -> void:
	if WorldGenerator.active == generator:
		WorldGenerator.active = null  # Static: would otherwise leak into the next scene.


func _physics_process(_delta: float) -> void:
	if player == null:
		return  # Still on the title or creation screen.
	player.move_speed = _base_speed * (DEBUG_SPEED_FACTOR if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	var pos := player.global_position
	if _cave != null:
		if pos.y < CaveInterior.ORIGIN.y + FALL_LIMIT:
			_place_player(_cave.start_position)  # Fell through a crack.
		return
	var limit := WorldGenerator.WORLD_HALF_SIZE - 2.0
	if absf(pos.x) > limit or absf(pos.z) > limit:
		player.global_position = Vector3(clampf(pos.x, -limit, limit), pos.y, clampf(pos.z, -limit, limit))
	if pos.y < FALL_LIMIT:
		_teleport(_ground_point(pos.x, pos.z))  # Safety net for streaming gaps.


func _process(_delta: float) -> void:
	if player == null:
		return
	var pos := player.global_position
	if _cave != null:
		_hud.set_prompt("Press F to leave the cave" if _cave.is_near_exit(pos) else "")
		_debug_label.text = "%s\nx %d  z %d  y %.1f\nfps %d\nShift: fast   F7: nearest pack   Shift+F6: +1 level" % [_cave_name, pos.x, pos.z, pos.y,
			Engine.get_frames_per_second()]
		return

	var w := generator.biome_weights(pos.x, pos.z)
	_atmosphere.apply_look_dict(Biome.blended_look(w))
	_cave_in_reach = _cave_mouth_near(pos)
	_hud.set_prompt("" if _cave_in_reach.is_empty() else
		"Press F to enter the %s cave" % Biome.NAMES[_cave_in_reach["biome"]])

	var mix := ""
	for i in Biome.COUNT:
		if w[i] > 0.01:
			mix += "%s %d%%  " % [Biome.NAMES[i], roundi(w[i] * 100.0)]
	_debug_label.text = "%s\n%s\nx %d  z %d  y %.1f\nchunks %d   fps %d\n%s" % [
		Biome.NAMES[Biome.dominant(w)], mix, pos.x, pos.z, pos.y,
		_streamer.chunk_count(), Engine.get_frames_per_second(),
		"Shift: fast   F1-F4: biome   F5: tar pit   F6: water   F7: camp   Shift+F7: cave   Shift+F6: +1 level   Shift+F5: +100 fire res   Shift+F4: test items"]


func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return
	if event.is_action_pressed("interact"):
		if _cave != null:
			if _cave.is_near_exit(player.global_position):
				_leave_cave()
		elif not _cave_in_reach.is_empty():
			_enter_cave(_cave_in_reach)
		return

	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var key := key_event.keycode
	if key == KEY_F5 and key_event.shift_pressed:  # Works in caves too.
		player.toggle_debug_fire_resistance()
		return
	if key == KEY_F4 and key_event.shift_pressed:
		player.give_test_items()
		return
	if key == KEY_F6 and key_event.shift_pressed:
		player.debug_level_up()
		return
	if _cave != null:
		if key == KEY_F7 and not _cave.pack_approaches.is_empty():
			_place_player(_nearest(_cave.pack_approaches))
		return  # Other debug jumps are overworld-only.
	var found := Vector3.INF
	if key >= KEY_F1 and key <= KEY_F4:
		var biome := key - KEY_F1
		found = _search(func(x: float, z: float) -> bool: return generator.biome_weights(x, z)[biome] > 0.97)
	elif key == KEY_F5:
		found = _search(func(x: float, z: float) -> bool: return generator.tar_pit(x, z) > 0.9, 4.0)
	elif key == KEY_F6:
		found = _search(func(x: float, z: float) -> bool: return generator.height_at(x, z) < -0.3, 8.0)
	elif key == KEY_F7 and key_event.shift_pressed:
		var cave := _nearest_poi(WorldGenerator.PoiKind.CAVE)
		if not cave.is_empty():
			var m := generator.cave_mouth(cave)
			var out := _mouth_dir(cave)
			_teleport(_ground_point(m.x + out.x * 4.0, m.z + out.z * 4.0))
			player.face(cave["yaw"] + PI / 2.0)  # Looking at the arch.
		return
	elif key == KEY_F7:
		found = _near_camp()
	if found != Vector3.INF:
		_teleport(found)


# --- Caves -------------------------------------------------------------------

func _enter_cave(poi: Dictionary) -> void:
	# Come back out facing away from the arch, far enough that the camera clears it.
	var m := generator.cave_mouth(poi)
	var out := _mouth_dir(poi)
	_open_cave(poi["seed"], poi["biome"],
		_ground_point(m.x + out.x * EXIT_CLEARANCE, m.z + out.z * EXIT_CLEARANCE), poi["yaw"] - PI / 2.0)
	_place_player(_cave.start_position)
	player.face(CAVE_FACING)


## Builds a cave interior and switches the scene into it; the player is
## placed by the caller. `return_point`/`return_yaw`: where leaving puts you.
func _open_cave(cave_seed: int, biome: int, return_point: Vector3, return_yaw: float) -> void:
	_cave_return = return_point
	_cave_return_yaw = return_yaw
	_cave_name = "%s cave" % Biome.NAMES[biome]
	_streamer.target = null        # Overworld streaming and spawning pause while inside.
	_director.set_process(false)
	player.set_target(null)

	_cave = CaveInterior.new()
	_cave.cave_seed = cave_seed
	_cave.biome = biome
	add_child(_cave)
	_atmosphere.set_interior(true, CaveInterior.GLOW_COLORS[_cave.biome])
	_torch = OmniLight3D.new()
	_torch.light_color = Color(1.0, 0.75, 0.45)
	_torch.light_energy = 1.6
	_torch.omni_range = 14.0
	_torch.shadow_enabled = true
	_torch.position = Vector3.UP * 2.3
	player.add_child(_torch)


func _leave_cave() -> void:
	player.set_target(null)       # Cave enemies are about to be freed.
	_cave.queue_free()
	_cave = null
	_torch.queue_free()
	_torch = null
	_atmosphere.set_interior(false)
	_hud.set_prompt("")
	_teleport(_cave_return)
	player.face(_cave_return_yaw)
	_streamer.target = player
	_director.set_process(true)


## Nearest cave POI whose mouth is within reach, or {}.
func _cave_mouth_near(pos: Vector3) -> Dictionary:
	for poi in generator.pois_near(pos.x, pos.z, WorldGenerator.POI_CLEARANCE):
		if poi["kind"] == WorldGenerator.PoiKind.CAVE and generator.cave_mouth(poi).distance_to(pos) < INTERACT_RADIUS:
			return poi
	return {}


func _nearest(points: Array[Vector3]) -> Vector3:
	var best := points[0]
	for p in points:
		if p.distance_to(player.global_position) < best.distance_to(player.global_position):
			best = p
	return best


func _place_player(point: Vector3) -> void:
	player.global_position = point
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


# --- Debug jumps -----------------------------------------------------------------

## A spot 20 m from the nearest camp's fire, so the pack hasn't noticed you yet.
func _near_camp() -> Vector3:
	var camp := _nearest_poi(WorldGenerator.PoiKind.CAMP)
	if camp.is_empty():
		return Vector3.INF
	var pos := player.global_position
	var p: Vector3 = camp["position"]
	var away := Vector3(pos.x - p.x, 0.0, pos.z - p.z).normalized()
	if away == Vector3.ZERO:
		away = Vector3.BACK
	return _ground_point(p.x + away.x * 20.0, p.z + away.z * 20.0)


## Horizontal direction a cave's arch opens toward.
func _mouth_dir(cave: Dictionary) -> Vector3:
	return Basis(Vector3.UP, cave["yaw"]) * Vector3.RIGHT  # Matches WorldGenerator.cave_mouth.


func _nearest_poi(kind: WorldGenerator.PoiKind) -> Dictionary:
	var pos := player.global_position
	var best := {}
	var radius := WorldGenerator.POI_SPACING
	while best.is_empty() and radius < WorldGenerator.WORLD_HALF_SIZE * 2.0:
		for poi in generator.pois_near(pos.x, pos.z, radius):
			if poi["kind"] != kind:
				continue
			if best.is_empty() or (poi["position"] as Vector3).distance_to(pos) < (best["position"] as Vector3).distance_to(pos):
				best = poi
		radius *= 2.0
	return best


func _find_biome(biome: int) -> Vector3:
	return _search(func(x: float, z: float) -> bool: return generator.biome_weights(x, z)[biome] > 0.97)


## Nearest ground point (spiral search outward from the player) passing `test`.
func _search(test: Callable, step := SEARCH_STEP) -> Vector3:
	var origin := player.position  # Works before the player enters the tree.
	var radius := 0.0
	while radius < WorldGenerator.WORLD_HALF_SIZE * 2.0:
		var directions := maxi(SEARCH_DIRECTIONS, int(TAU * radius / step))
		for d in directions:
			var a := TAU * d / directions
			var x := origin.x + cos(a) * radius
			var z := origin.z + sin(a) * radius
			if generator.in_bounds(x, z) and test.call(x, z):
				return _ground_point(x, z)
		radius += step
	return Vector3.INF


func _teleport(point: Vector3) -> void:
	_streamer.load_around_now(point)
	_place_player(point)


func _ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, generator.height_at(x, z) + 1.0, z)


## One shallow water plane at WATER_LEVEL; terrain keeps it confined to swamps.
func _add_water() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20, 0.23, 0.15, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mat.metallic = 0.3
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (WorldGenerator.WORLD_HALF_SIZE * 2.0)
	var water := MeshInstance3D.new()
	water.mesh = plane
	water.material_override = mat
	water.position.y = WorldGenerator.WATER_LEVEL
	add_child(water)


func _build_debug_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_debug_label = Label.new()
	_debug_label.position = Vector2(20, 200)
	_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_label.add_theme_font_size_override("font_size", 14)
	_debug_label.add_theme_constant_override("outline_size", 4)
	_debug_label.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(_debug_label)
