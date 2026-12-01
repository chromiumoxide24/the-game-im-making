class_name SaveGame
extends RefCounted
## Save slots: one JSON file per character in the user data folder (outside
## the project, never shipped with a build). Permadeath: a character's file
## is deleted the moment it dies, so there is never a save to go back to.
##
## File layout (VERSION 1):
##   version, saved_at (unix time), name, class, seed, location (display text),
##   position [x, y, z], yaw, level, xp, talents {id: rank}, health, power, money,
##   cave: null or {seed, biome, return [x, y, z], return_yaw},
##   inventory: Inventory.to_data(), equipment: Equipment.to_data()

const SLOTS := 2
const VERSION := 1
const DIR := "user://saves"
const NAME_MIN := 2
const NAME_MAX := 16


static func path(slot: int) -> String:
	return "%s/slot_%d.json" % [DIR, slot + 1]


static func exists(slot: int) -> bool:
	return FileAccess.file_exists(path(slot))


## The slot's save, or {} if it's empty or unreadable. Name, class and seed
## are validated; everything else is checked where it's applied.
static func read(slot: int) -> Dictionary:
	if not exists(slot):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path(slot)))
	if not data is Dictionary:
		push_warning("Save slot %d is unreadable." % (slot + 1))
		return {}
	if int(data.get("version", 0)) != VERSION or validate_name(str(data.get("name", ""))) != "":
		push_warning("Save slot %d is from an unsupported version or is damaged." % (slot + 1))
		return {}
	if not (data.get("seed") is float):
		return {}
	data["seed"] = int(data["seed"])  # JSON numbers load as floats.
	var cls := StringName(str(data.get("class", "")))
	data["class"] = cls if cls in ClassBook.IDS else ClassBook.DEFAULT
	return data


## Writes to a temporary file first and swaps it in, so a crash mid-write
## never leaves a half-written save. Returns false on failure.
static func write(slot: int, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	data["version"] = VERSION
	data["saved_at"] = int(Time.get_unix_time_from_system())
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Couldn't write %s: %s" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var err := DirAccess.rename_absolute(tmp, path(slot))
	if err != OK:
		push_error("Couldn't replace %s: %s" % [path(slot), error_string(err)])
		return false
	return true


static func delete(slot: int) -> void:
	if exists(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path(slot)))


## A fresh random world seed for a new character.
static func new_seed() -> int:
	return randi() & 0x7FFFFFFF


## "" if valid, otherwise why not. Letters plus single spaces, apostrophes
## and hyphens between them.
static func validate_name(character_name: String) -> String:
	if character_name.length() < NAME_MIN or character_name.length() > NAME_MAX:
		return "Names are %d to %d characters." % [NAME_MIN, NAME_MAX]
	var re := RegEx.create_from_string("^\\p{L}+(?:[ '\\-]\\p{L}+)*$")
	if re.search(character_name) == null:
		return "Letters only, with single spaces, hyphens or apostrophes between them."
	return ""


## Vector3 <-> [x, y, z] for JSON.
static func vec_to(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func vec_from(value: Variant, fallback := Vector3.ZERO) -> Vector3:
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback
