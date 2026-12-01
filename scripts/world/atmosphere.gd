class_name Atmosphere
extends Node3D
## Sky, depth fog, sun and ashfall. Defaults to the Ash Wastes look without
## ashfall (the sandbox); the world blends looks per frame via apply_look().

const ASHFALL_PARTICLES := 2200
const ASHFALL_HEIGHT := 14.0
const CHANGE_EPSILON := 0.002

## Ashfall is centred above this node, if set.
var follow: Node3D

var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _ashfall: GPUParticles3D
var _last_fog := Color(-1, -1, -1)


func _ready() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.ground_bottom_color = Color(0.2, 0.19, 0.16)
	var sky := Sky.new()
	sky.sky_material = _sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Morrowind-style short draw distance: depth fog that fully hides the far plane.
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_density = 1.0
	_env.fog_sky_affect = 1.0
	_env.adjustment_enabled = true  # Brightness setting.
	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-55, -35, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 80.0
	add_child(_sun)

	_build_ashfall()
	var ash := Biome.Id.ASH_WASTES
	apply_look(Biome.FOG_COLORS[ash], Biome.SKY_TOP_COLORS[ash], Biome.SUN_COLORS[ash],
		20.0, 100.0, 0.0)  # Sandbox keeps its original high sun.


func apply_look(fog: Color, sky_top: Color, sun: Color, fog_begin: float, fog_end: float, ashfall: float) -> void:
	_ashfall.amount_ratio = ashfall
	_ashfall.emitting = ashfall > 0.01
	_env.fog_depth_begin = fog_begin
	_env.fog_depth_end = fog_end
	# Sky changes re-render the radiance map, so skip imperceptible updates.
	if _colors_close(fog, _last_fog):
		return
	_last_fog = fog
	_env.fog_light_color = fog
	_sky_mat.sky_horizon_color = fog
	_sky_mat.ground_horizon_color = fog
	_sky_mat.sky_top_color = sky_top
	_sun.light_color = sun


## Cave lighting: no sun or sky, dim tinted ambient and close, dark fog.
## Turning it off hands control back to apply_look().
func set_interior(enabled: bool, tint := Color.BLACK) -> void:
	_sun.visible = not enabled
	_ashfall.emitting = false
	_last_fog = Color(-1, -1, -1)  # Force the next apply_look() to refresh everything.
	if enabled:
		_env.background_mode = Environment.BG_COLOR
		_env.background_color = Color.BLACK
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = tint.lerp(Color(0.05, 0.05, 0.06), 0.6)
		_env.ambient_light_energy = 0.6
		_env.fog_light_color = tint.darkened(0.88)
		_env.fog_depth_begin = 6.0
		_env.fog_depth_end = 48.0
	else:
		_env.background_mode = Environment.BG_SKY
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_env.ambient_light_energy = 1.0


func apply_look_dict(look: Dictionary) -> void:
	_sun.rotation_degrees.x = look["sun_pitch"]
	apply_look(look["fog"], look["sky_top"], look["sun"], look["fog_begin"], look["fog_end"], look["ashfall"])


func _process(_delta: float) -> void:
	_env.adjustment_brightness = Settings.value("video", "brightness")
	if follow != null:
		_ashfall.global_position = follow.global_position + Vector3.UP * ASHFALL_HEIGHT


func _build_ashfall() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(35, 1, 35)
	process.direction = Vector3(0, -1, 0)
	process.spread = 15.0
	process.initial_velocity_min = 0.6
	process.initial_velocity_max = 1.4
	process.gravity = Vector3(0.35, -0.6, 0.15)  # Slow fall with a light drift.

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.82, 0.78, 0.64)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	quad.material = mat

	_ashfall = GPUParticles3D.new()
	_ashfall.amount = ASHFALL_PARTICLES
	_ashfall.lifetime = 14.0
	_ashfall.preprocess = 14.0
	_ashfall.local_coords = false  # Flakes stay put in the world as the emitter follows.
	_ashfall.process_material = process
	_ashfall.draw_pass_1 = quad
	_ashfall.visibility_aabb = AABB(Vector3(-45, -40, -45), Vector3(90, 50, 90))
	_ashfall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ashfall.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_ashfall)


func _colors_close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < CHANGE_EPSILON and absf(a.g - b.g) < CHANGE_EPSILON and absf(a.b - b.b) < CHANGE_EPSILON
