class_name CharacterModel
extends Node3D
## Rigged, animated unit visual: a Mixamo-rigged model ("With Skin") plus clips
## loaded from separate "Without Skin" FBX files that share its skeleton.
## Picks a clip from the owning unit's state every frame and crossfades.

const BLEND_TIME := 0.18
## Movement speed (m/s) at which locomotion clips play at 1x.
const RUN_CLIP_SPEED := 7.0
const BACKPEDAL_CLIP_SPEED := 4.2
## The instant-cast clip is long for a GCD, so it plays sped up.
const INSTANT_CLIP_SPEED := 1.8
## Strike gestures longer than this are sped up to fit.
const MAX_GESTURE_TIME := 0.9

## Clip name -> [file in the model's folder, loops].
## Player set for now; per-character sets come with more models.
const CLIPS := {
	&"idle":         ["Player_Idle.fbx", true],
	&"run":          ["Player_Running.fbx", true],
	&"run_back":     ["Player_RunningBackward.fbx", true],
	&"strafe_left":  ["Player_LeftStrafe.fbx", true],
	&"strafe_right": ["Player_RightStrafe.fbx", true],
	&"cast_loop":    ["Player_HardCastLoop.fbx", true],
	&"channel":      ["Player_SustainedChannel.fbx", true],
	&"cast_instant": ["Player_1HMagicAttackInstant.fbx", false],
	&"death":        ["Player_Death.fbx", false],
}
## Loaded only if the file exists (melee set; see the Mixamo list in docs).
## Abilities name these in Ability.anim; missing ones fall back gracefully.
const OPTIONAL_CLIPS := {
	&"fight_idle": ["Player_FightIdle.fbx", true],
	&"hook":       ["Player_Hook.fbx", false],
	&"cross":      ["Player_Cross.fbx", false],
	&"body_blow":  ["Player_BodyBlow.fbx", false],
	&"elbow":      ["Player_Elbow.fbx", false],
	&"knee":       ["Player_Knee.fbx", false],
	&"liver_shot": ["Player_LiverShot.fbx", false],
	&"overhand":   ["Player_Overhand.fbx", false],
	&"flurry":     ["Player_Flurry.fbx", true],
	&"block":      ["Player_Block.fbx", false],
	&"sweep":      ["Player_Sweep.fbx", false],
	&"taunt1":     ["Player_ClownTaunt1.fbx", false],
	&"taunt2":     ["Player_ClownTaunt2.fbx", false],
	&"taunt3":     ["Player_ClownTaunt3.fbx", false],
	&"taunt4":     ["Player_ClownTaunt4.fbx", false],
	&"taunt5":     ["Player_ClownTaunt5.fbx", false],
}
## An Ability.anim naming a group plays a random loaded member (never the same
## twice in a row), at natural speed: these are emotes, not strikes.
const CLIP_GROUPS := {
	&"taunt": [&"taunt1", &"taunt2", &"taunt3", &"taunt4", &"taunt5"],
}

var model_path := ""

var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _current: StringName
var _gesture: StringName       ## One-shot clip playing over idle, if any.
var _gesture_left := 0.0
var _gesture_speed := 1.0
var _alternate := {}           ## Ability id -> bool, for anim/anim_alt swaps.
var _last_in_group := {}       ## Group -> clip last played.


func _ready() -> void:
	var model := (load(model_path) as PackedScene).instantiate() as Node3D
	add_child(model)
	rotation.y = PI  # Mixamo characters face +Z; units face -Z.

	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		_player = AnimationPlayer.new()
		model.add_child(_player)
	else:
		_player = players[0]

	var skeleton_path := String(_player.get_node(_player.root_node).get_path_to(_skeleton))
	var library := AnimationLibrary.new()
	var folder := model_path.get_base_dir()
	for clip: StringName in CLIPS:
		var anim := _load_clip(folder.path_join(CLIPS[clip][0]), skeleton_path)
		anim.loop_mode = Animation.LOOP_LINEAR if CLIPS[clip][1] else Animation.LOOP_NONE
		library.add_animation(clip, anim)
	_strip_horizontal_root_motion(library.get_animation(&"death"))
	for clip: StringName in OPTIONAL_CLIPS:
		var path := folder.path_join(OPTIONAL_CLIPS[clip][0])
		if not ResourceLoader.exists(path):
			continue
		var anim := _load_clip(path, skeleton_path)
		anim.loop_mode = Animation.LOOP_LINEAR if OPTIONAL_CLIPS[clip][1] else Animation.LOOP_NONE
		_strip_horizontal_root_motion(anim)  # Not every combat clip offers "In Place".
		library.add_animation(clip, anim)

	for existing in _player.get_animation_library_list():
		_player.remove_animation_library(existing)
	_player.add_animation_library(&"", library)
	_play(&"idle")


## Call after a successful ability use; instants get a one-shot gesture
## (their own clip if loaded, otherwise the generic cast gesture).
func notify_ability_used(ability: Ability) -> void:
	if ability.kind != Ability.Kind.INSTANT:
		return
	if CLIP_GROUPS.has(ability.anim):
		var picked := _pick_from_group(ability.anim)
		if picked != &"":
			_start_gesture(picked, 1.0)
			return
	var clip := _clip_for(ability)
	if clip == &"":
		_start_gesture(&"cast_instant", INSTANT_CLIP_SPEED)
	else:
		_start_gesture(clip, 0.0)


## Auto-attack swings only animate when a strike clip exists.
func notify_auto_attack(ability: Ability) -> void:
	var clip := _clip_for(ability)
	if clip != &"":
		_start_gesture(clip, 0.0)


func _pick_from_group(group: StringName) -> StringName:
	var options: Array[StringName] = []
	for clip: StringName in CLIP_GROUPS[group]:
		if _player.has_animation(clip):
			options.append(clip)
	if options.size() > 1:
		options.erase(_last_in_group.get(group, &""))
	if options.is_empty():
		return &""
	var picked: StringName = options.pick_random()
	_last_in_group[group] = picked
	return picked


func _clip_for(ability: Ability) -> StringName:
	var clip := ability.anim
	if ability.anim_alt != &"":
		var flip: bool = _alternate.get(ability.id, false)
		_alternate[ability.id] = not flip
		if flip:
			clip = ability.anim_alt
	return clip if clip != &"" and _player.has_animation(clip) else &""


## `speed` 0 = natural speed, sped up to fit MAX_GESTURE_TIME.
func _start_gesture(clip: StringName, speed: float) -> void:
	var length := _player.get_animation(clip).length
	if speed <= 0.0:
		speed = maxf(1.0, length / MAX_GESTURE_TIME)
	_gesture = clip
	_gesture_speed = speed
	_gesture_left = length / speed
	_current = &""  # Force a restart even if already playing.


## Chooses the clip for this frame from the unit's state.
func get_skeleton() -> Skeleton3D:
	return _skeleton


func update_from(unit: Unit, delta: float) -> void:
	_gesture_left = maxf(_gesture_left - delta, 0.0)
	if unit.is_dead:
		_play(&"death")
		return
	if unit.casting != null:
		var own := unit.casting.anim
		if own != &"" and _player.has_animation(own):
			_play(own)
		else:
			_play(&"channel" if unit.casting.kind == Ability.Kind.CHANNEL else &"cast_loop")
		return

	var local := unit.global_basis.inverse() * Vector3(unit.velocity.x, 0.0, unit.velocity.z)
	var speed := local.length()
	if speed > 0.3:
		_gesture_left = 0.0  # Full-body gesture would slide; running wins.
		if absf(local.x) > absf(local.z) * 1.2:
			_play(&"strafe_right" if local.x > 0.0 else &"strafe_left", speed / RUN_CLIP_SPEED)
		elif local.z > 0.0:
			_play(&"run_back", speed / BACKPEDAL_CLIP_SPEED)  # Forward is -Z.
		else:
			_play(&"run", speed / RUN_CLIP_SPEED)
		return
	if _gesture_left > 0.0:
		_play(_gesture, _gesture_speed)
		return
	_play(&"fight_idle" if unit.auto_attacking and _player.has_animation(&"fight_idle") else &"idle")


func _play(clip: StringName, speed := 1.0) -> void:
	_player.speed_scale = speed
	if clip == _current:
		return
	_current = clip
	_player.play(clip, BLEND_TIME)


## Pulls the first clip out of an animation-only FBX and points its bone
## tracks at this model's skeleton.
func _load_clip(path: String, skeleton_path: String) -> Animation:
	var scene := (load(path) as PackedScene).instantiate()
	var source: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var clip_name := ""
	for n in source.get_animation_list():
		if n != "RESET":
			clip_name = n
			break
	var anim := source.get_animation(clip_name).duplicate(true) as Animation
	scene.free()
	for t in anim.get_track_count():
		var track_path := anim.track_get_path(t)
		if track_path.get_subname_count() > 0:
			anim.track_set_path(t, NodePath(skeleton_path + ":" + track_path.get_concatenated_subnames()))
	return anim


## Pins the hips' horizontal position so the clip plays in place while keeping
## the vertical drop (death animations otherwise drift away from the capsule).
func _strip_horizontal_root_motion(anim: Animation) -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not String(anim.track_get_path(t)).ends_with("Hips"):
			continue
		var first: Vector3 = anim.track_get_key_value(t, 0)
		for k in anim.track_get_key_count(t):
			var v: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))
