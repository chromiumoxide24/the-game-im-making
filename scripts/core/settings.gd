class_name Settings
extends RefCounted
## Player options, stored in user://settings.cfg (the per-user folder, never
## shipped) and kept apart from character saves. `init()` loads and applies
## them at scene start; `set_value()` applies its section at once, and the
## settings menu saves when it closes.
## Gameplay code reads live values through `value()` (cheap dictionary lookups).

const PATH := "user://settings.cfg"

enum WindowMode { WINDOWED, FULLSCREEN, EXCLUSIVE }
enum Shadows { LOW, MEDIUM, HIGH }

const DEFAULTS := {
	"audio": {"master": 1.0, "effects": 1.0, "music": 0.8, "ambience": 0.8, "mute_unfocused": false},
	"video": {"window_mode": WindowMode.WINDOWED, "resolution": Vector2i(1600, 900), "vsync": true,
		"fps_cap": 0, "render_scale": 1.0, "shadows": Shadows.HIGH, "fov": 70.0, "brightness": 1.0},
	"controls": {"mouse_sensitivity": 1.0, "invert_y": false, "max_zoom": 28.0, "bindings": {}},
	"interface": {"ui_scale": 1.0, "combat_text": true, "nameplates": true, "nameplate_distance": 35.0,
		"key_help": true},
	"gameplay": {"auto_loot": false, "spell_queue": 0.4},
}
## Audio buses created on first apply, each sending to Master.
const BUSES := {"effects": &"Effects", "music": &"Music", "ambience": &"Ambience"}
const SHADOW_ATLAS := {Shadows.LOW: 1024, Shadows.MEDIUM: 2048, Shadows.HIGH: 4096}

static var _values := {}  # section -> {key -> value}
static var _loaded := false


## Loads once per run, makes sure the focus watcher exists, and applies.
static func init(tree: SceneTree) -> void:
	if not _loaded:
		_load()
		var watcher := _FocusWatcher.new()
		watcher.name = "SettingsFocusWatcher"
		tree.root.add_child.call_deferred(watcher)  # Outlives scene reloads.
	apply(tree)


static func value(section: String, key: String) -> Variant:
	if not _loaded:
		_load()
	return _values[section][key]


static func set_value(section: String, key: String, v: Variant, tree: SceneTree) -> void:
	_values[section][key] = v
	_apply_section(section, tree)


## Puts a whole section back to its defaults.
static func reset_section(section: String, tree: SceneTree) -> void:
	_values[section] = DEFAULTS[section].duplicate(true)
	_apply_section(section, tree)


static func save() -> void:
	var cfg := ConfigFile.new()
	for section: String in _values:
		for key: String in _values[section]:
			cfg.set_value(section, key, _values[section][key])
	var err := cfg.save(PATH)
	if err != OK:
		push_error("Couldn't save %s: %s" % [PATH, error_string(err)])


## Pushes every option to the engine and to what's already in the scene.
## Options read live by gameplay (FOV, sensitivity, brightness...) need nothing here.
static func apply(tree: SceneTree) -> void:
	for section: String in DEFAULTS:
		_apply_section(section, tree)


static func _apply_section(section: String, tree: SceneTree) -> void:
	match section:
		"audio":
			_apply_audio()
		"video":
			_apply_video(tree.root)
		"controls":
			InputSetup.apply_overrides(value("controls", "bindings"))
		"interface":
			tree.root.content_scale_factor = value("interface", "ui_scale")
			for node in tree.get_nodes_in_group("units"):
				(node as Unit).apply_nameplate_settings()


## Defaults filled in under whatever the file holds, with types checked, so a
## stale or hand-edited file can't break anything.
static func _load() -> void:
	_values = DEFAULTS.duplicate(true)
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for section: String in _values:
		for key: String in _values[section]:
			var saved: Variant = cfg.get_value(section, key, null)
			if saved != null and typeof(saved) == typeof(DEFAULTS[section][key]):
				_values[section][key] = saved


static func _apply_audio() -> void:
	for key: String in BUSES:
		if AudioServer.get_bus_index(BUSES[key]) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, BUSES[key])
			AudioServer.set_bus_send(i, &"Master")
	_set_volume(0, value("audio", "master"))
	for key: String in BUSES:
		_set_volume(AudioServer.get_bus_index(BUSES[key]), value("audio", key))


static func _set_volume(bus: int, linear: float) -> void:
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(linear, 0.0001)))
	if bus != 0:  # Master's mute belongs to the focus watcher.
		AudioServer.set_bus_mute(bus, linear <= 0.0)


static func _apply_video(root: Window) -> void:
	# The editor's embedded game window can't change mode or size.
	if not Engine.is_embedded_in_editor():
		var mode: int = value("video", "window_mode")
		var target := DisplayServer.WINDOW_MODE_WINDOWED
		if mode == WindowMode.FULLSCREEN:
			target = DisplayServer.WINDOW_MODE_FULLSCREEN
		elif mode == WindowMode.EXCLUSIVE:
			target = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if DisplayServer.window_get_mode() != target:
			DisplayServer.window_set_mode(target)
		if target == DisplayServer.WINDOW_MODE_WINDOWED:
			var res: Vector2i = value("video", "resolution")
			if DisplayServer.window_get_size() != res:
				DisplayServer.window_set_size(res)
				var screen := DisplayServer.screen_get_usable_rect()
				DisplayServer.window_set_position(screen.position + Vector2i(Vector2(screen.size - res) * 0.5))
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if value("video", "vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = value("video", "fps_cap")
	root.scaling_3d_scale = value("video", "render_scale")
	var shadows: int = value("video", "shadows")
	var atlas: int = SHADOW_ATLAS[shadows]
	RenderingServer.directional_shadow_atlas_set_size(atlas, true)
	root.positional_shadow_atlas_size = atlas
	var quality: int = [RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][shadows]
	RenderingServer.directional_soft_shadow_filter_set_quality(quality)
	RenderingServer.positional_soft_shadow_filter_set_quality(quality)


## Mutes Master while the window is unfocused, if that option is on.
class _FocusWatcher extends Node:
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _notification(what: int) -> void:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			AudioServer.set_bus_mute(0, Settings.value("audio", "mute_unfocused"))
		elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
			AudioServer.set_bus_mute(0, false)
