class_name EnemyBook
extends RefCounted
## Enemy templates and per-biome pack compositions, shared by the sandbox and
## the world. Tuning numbers are placeholders.


## A configured, not-yet-added enemy of the given template at `spawn_point`.
## Tar Desert natives shrug off some fire (33% less with the default formula).
const TAR_FIRE_RESISTANCE := 50.0


## `level` is the pack's level; tougher templates sit a level above it and
## give extra XP. Health scales with the final level.
static func create(template: StringName, spawn_point: Vector3, level := 1) -> Enemy:
	var e := Enemy.new()
	e.position = spawn_point + Vector3.UP * 0.05
	e.respawn_time = 60.0  # Long enough to loot the corpse.
	e.level = level
	match template:
		&"training_dummy":
			_setup(e, "Training Dummy", 100000.0, Color(0.6, 0.5, 0.3), [], 0.0)
			e.passive = true
		&"ash_ghoul":
			_setup(e, "Ash Ghoul", 150.0, Color(0.45, 0.5, 0.4), [AbilityBook.strike(7, 11, 2.0)], 2.5, 10.0, 6.0)
		&"ash_cultist":
			_setup(e, "Ash Cultist", 110.0, Color(0.55, 0.15, 0.15),
				[AbilityBook.crippling_hex(), AbilityBook.shadow_bolt(), AbilityBook.strike(4, 6, 2.0)], 24.0, 14.0)
		&"bonewalker_brute":
			_setup(e, "Bonewalker Brute", 700.0, Color(0.8, 0.78, 0.7),
				[AbilityBook.skull_slam(), AbilityBook.strike(16, 22, 2.6)], 2.5, 9.0, 5.5)
			e.level += 1
			e.xp_multiplier = 2.5
		&"bog_lurker":
			_setup(e, "Bog Lurker", 170.0, Color(0.25, 0.32, 0.2), [AbilityBook.strike(8, 12, 2.2)], 2.5, 10.0, 5.5)
		&"mire_witch":
			_setup(e, "Mire Witch", 100.0, Color(0.38, 0.42, 0.26),
				[AbilityBook.crippling_hex(), AbilityBook.shadow_bolt(), AbilityBook.strike(3, 5, 2.0)], 22.0, 14.0)
		&"thornback":
			_setup(e, "Thornback", 140.0, Color(0.42, 0.25, 0.45), [AbilityBook.strike(8, 10, 1.8)], 2.5, 10.0, 6.5)
		&"spore_caller":
			_setup(e, "Spore Caller", 95.0, Color(0.6, 0.45, 0.65),
				[AbilityBook.shadow_bolt(), AbilityBook.strike(3, 5, 2.0)], 24.0, 14.0)
		&"tar_crawler":
			_setup(e, "Tar Crawler", 160.0, Color(0.12, 0.1, 0.1), [AbilityBook.strike(9, 13, 2.2)], 2.5, 10.0, 5.5)
			e.stats.set_base({Stats.Stat.FIRE_RESISTANCE: TAR_FIRE_RESISTANCE})
		&"pitch_cultist":
			_setup(e, "Pitch Cultist", 110.0, Color(0.5, 0.1, 0.08),
				[AbilityBook.crippling_hex(), AbilityBook.burning_pitch(), AbilityBook.strike(4, 6, 2.0)], 24.0, 14.0)
			e.stats.set_base({Stats.Stat.FIRE_RESISTANCE: TAR_FIRE_RESISTANCE})
		_:
			push_error("Unknown enemy template: %s" % template)
	e.level = clampi(e.level, 1, LevelRules.MAX_MOB_LEVEL)
	if not e.passive:
		e.max_health *= LevelRules.mob_health(e.level)
	return e


## Template names for a camp pack in `biome`; `roll` (0..1) picks the variant.
static func pack_for(biome: int, roll: float) -> Array[StringName]:
	match biome:
		Biome.Id.ASH_WASTES:
			if roll < 0.7:
				return [&"ash_ghoul", &"ash_ghoul", &"ash_ghoul"]
			return [&"ash_ghoul", &"ash_ghoul", &"bonewalker_brute"]
		Biome.Id.SWAMP:
			return [&"bog_lurker", &"bog_lurker", &"mire_witch"]
		Biome.Id.WILDERNESS:
			return [&"thornback", &"thornback", &"spore_caller"]
		_:
			if roll < 0.7:
				return [&"tar_crawler", &"tar_crawler", &"pitch_cultist"]
			return [&"tar_crawler", &"bonewalker_brute"]


static func _setup(e: Enemy, display_name: String, hp: float, color: Color, kit: Array,
		engage_range: float, aggro_radius := 12.0, move_speed := 7.0) -> void:
	e.unit_name = display_name
	e.max_health = hp
	e.body_color = color
	e.abilities.assign(kit)
	e.engage_range = engage_range
	e.aggro_radius = aggro_radius
	e.move_speed = move_speed
