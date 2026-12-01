class_name CameraRig
extends Node3D
## WoW-style orbit camera. Top-level child of the player, positioned from the
## player's interpolated transform every render frame so it stays smooth at
## any refresh rate.

const PIVOT_HEIGHT := 1.7
const MIN_PITCH := -1.35  ## Looking down from above.
const MAX_PITCH := 0.6    ## Low, looking up.

@export var min_distance := 2.0  ## Max distance and FOV come from Settings.
@export var zoom_step := 1.5
@export var follow_rate := 4.0  ## How fast the camera swings behind a moving player.

var follow: Player
var yaw := 0.0
var pitch := -0.35:
	set(value):
		pitch = clampf(value, MIN_PITCH, MAX_PITCH)
var distance := 10.0
var camera: Camera3D

var _pitch_pivot: Node3D
var _arm: SpringArm3D


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	yaw = follow.rotation.y

	_pitch_pivot = Node3D.new()
	add_child(_pitch_pivot)

	var probe := SphereShape3D.new()
	probe.radius = 0.25
	_arm = SpringArm3D.new()
	_arm.shape = probe
	_arm.collision_mask = Unit.WORLD_MASK  # Units never push the camera in.
	_arm.spring_length = distance
	_pitch_pivot.add_child(_arm)

	camera = Camera3D.new()
	camera.fov = 70.0
	camera.far = 120.0  # Just past fog end, Morrowind-style.
	_arm.add_child(camera)
	camera.make_current()


func zoom(direction: float) -> void:
	distance = clampf(distance + direction * zoom_step, min_distance, Settings.value("controls", "max_zoom"))


func _process(delta: float) -> void:
	camera.fov = Settings.value("video", "fov")
	distance = minf(distance, Settings.value("controls", "max_zoom"))
	if follow.camera_should_follow():
		yaw = lerp_angle(yaw, follow.rotation.y, minf(follow_rate * delta, 1.0))
	global_position = follow.get_global_transform_interpolated().origin + Vector3.UP * PIVOT_HEIGHT
	rotation = Vector3(0.0, yaw, 0.0)
	_pitch_pivot.rotation.x = pitch
	_arm.spring_length = lerpf(_arm.spring_length, distance, minf(12.0 * delta, 1.0))
