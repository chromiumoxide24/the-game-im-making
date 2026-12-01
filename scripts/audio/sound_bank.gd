class_name SoundBank
extends RefCounted
## Named sets of sound variations. play() picks one at random (never the same
## file twice in a row), jitters its pitch, and fires it as a one-shot 3D
## sound that outlives the unit that made it.

const ROOT := "res://assets/audio/"
const MAX_DISTANCE := 45.0
## name -> {files, volume (dB), jitter (pitch, +/- fraction)}
const SETS := {
	&"unarmed_small": {"volume": -2.0, "jitter": 0.08, "files": [
		"disciple/UnarmedAttackSmallA.ogg", "disciple/UnarmedAttackSmallB.ogg", "disciple/UnarmedAttackSmallC.ogg"]},
	&"unarmed_medium": {"volume": 0.0, "jitter": 0.08, "files": [
		"disciple/UnarmedAttackMediumA.ogg", "disciple/UnarmedAttackMediumB.ogg", "disciple/UnarmedAttackMediumC.ogg"]},
	&"unarmed_large": {"volume": 2.0, "jitter": 0.06, "files": [
		"disciple/UnarmedAttackLargeA.ogg", "disciple/UnarmedAttackLargeB.ogg", "disciple/UnarmedAttackLargeC.ogg"]},
	&"toy_hammer": {"volume": 0.0, "jitter": 0.08, "files": [
		"clown/ToyHammerHit1.ogg", "clown/ToyHammerHit2.ogg", "clown/ToyHammerHit3.ogg",
		"clown/ToyHammerHit4.ogg", "clown/ToyHammerHit5.ogg", "clown/ToyHammerHit6.ogg"]},
	# One file, so a wider pitch range keeps it from sounding identical.
	&"honk": {"volume": 0.0, "jitter": 0.18, "files": ["clown/Honk.ogg"]},
	&"clown_step": {"volume": -8.0, "jitter": 0.1, "files": [
		"clown/FootstepClown2.ogg", "clown/FootstepClown3.ogg", "clown/FootstepClown4.ogg"]},
	&"clown_hurt": {"volume": -2.0, "jitter": 0.1, "files": ["clown/HitClown1.ogg", "clown/HitClown2.ogg"]},
}

static var _streams := {}  # name -> Array[AudioStream], loaded on first use
static var _last := {}     # name -> index last played


## Plays a random variation of `set_name` at `at`'s position. "" is a no-op.
static func play(set_name: StringName, at: Node3D) -> void:
	if set_name == &"" or not is_instance_valid(at) or not at.is_inside_tree():
		return
	var streams := _load(set_name)
	if streams.is_empty():
		return
	var i := randi() % streams.size()
	if streams.size() > 1 and i == _last.get(set_name, -1):
		i = (i + 1 + randi() % (streams.size() - 1)) % streams.size()
	_last[set_name] = i

	var info: Dictionary = SETS[set_name]
	var jitter: float = info["jitter"]
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[i]
	p.volume_db = info["volume"]
	p.pitch_scale = randf_range(1.0 - jitter, 1.0 + jitter)
	p.max_distance = MAX_DISTANCE
	p.bus = &"Effects"  # Created by Settings; falls back to Master if missing.
	at.get_tree().current_scene.add_child(p)
	p.global_position = at.global_position + Vector3.UP
	p.finished.connect(p.queue_free)
	p.play()


static func _load(set_name: StringName) -> Array:
	if not _streams.has(set_name):
		var loaded: Array[AudioStream] = []
		if SETS.has(set_name):
			for file: String in SETS[set_name]["files"]:
				var stream := load(ROOT + file) as AudioStream
				if stream != null:
					loaded.append(stream)
		else:
			push_warning("Unknown sound set: %s" % set_name)
		_streams[set_name] = loaded
	return _streams[set_name]
