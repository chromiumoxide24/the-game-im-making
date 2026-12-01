class_name SpawnDirector
extends Node3D
## Spawns each camp's pack when the player comes near and despawns it once the
## player is far away. Leashing sends packs home long before that distance, so
## despawning never cuts into a real fight. Packs are rebuilt from the seed on
## each visit (no persistence yet), so a cleared camp repopulates.

const ACTIVATE_RADIUS := 110.0    ## Inside the streamer's guaranteed loaded area.
const DEACTIVATE_RADIUS := 170.0  ## Hysteresis so packs don't flicker at the edge.
const POLL_INTERVAL := 0.5
const RING_MIN := 3.5             ## Pack members stand between these distances
const RING_MAX := 6.0             ## from the campfire.

var generator: WorldGenerator
var player: Player

var _packs: Dictionary = {}       # Vector2i (POI cell) -> {"centre": Vector3, "members": Array[Enemy]}
var _poll := 0.0


func _process(delta: float) -> void:
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = POLL_INTERVAL
	var pos := player.global_position
	for poi in generator.pois_near(pos.x, pos.z, ACTIVATE_RADIUS):
		var cell: Vector2i = poi["cell"]
		if poi["kind"] == WorldGenerator.PoiKind.CAMP and not _packs.has(cell):
			_spawn_pack(poi)
	for cell: Vector2i in _packs.keys():
		var centre: Vector3 = _packs[cell]["centre"]
		if Vector2(centre.x - pos.x, centre.z - pos.z).length() > DEACTIVATE_RADIUS:
			_despawn_pack(cell)


func _spawn_pack(poi: Dictionary) -> void:
	var cell: Vector2i = poi["cell"]
	var centre: Vector3 = poi["position"]
	var templates := EnemyBook.pack_for(poi["biome"], poi["roll"])
	var level := LevelRules.pack_level(poi["biome"], generator.hash01(cell.x, cell.y, 330))
	var pack_id := StringName("poi_%d_%d" % [cell.x, cell.y])
	var members: Array[Enemy] = []
	for i in templates.size():
		var a := TAU * i / templates.size() + generator.hash01(cell.x, cell.y, 300 + i) * 0.8
		var r := lerpf(RING_MIN, RING_MAX, generator.hash01(cell.x, cell.y, 310 + i))
		var x := centre.x + cos(a) * r
		var z := centre.z + sin(a) * r
		var e := EnemyBook.create(templates[i], Vector3(x, generator.height_at(x, z), z), level)
		e.pack_id = pack_id
		e.rotation.y = generator.hash01(cell.x, cell.y, 320 + i) * TAU
		add_child(e)
		members.append(e)
	_packs[cell] = {"centre": centre, "members": members}


func _despawn_pack(cell: Vector2i) -> void:
	for e: Enemy in _packs[cell]["members"]:
		if player.target == e:
			player.set_target(null)  # Don't leave the player holding a freed unit.
		e.queue_free()
	_packs.erase(cell)
