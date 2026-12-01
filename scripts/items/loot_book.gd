class_name LootBook
extends RefCounted
## Loot tables by id. Each table:
##   money:  [min, max] dollars
##   always: [[item id, min count, max count], ...] - always dropped
##   pool:   [[item id, min count, max count], ...] - `picks` random entries
##   picks:  how many pool entries to roll (with repeats allowed)
##   chance: odds each pick actually drops (1.0 for now: everything drops)

const GEAR_POOL := [
	[&"wastewalker_hood", 1, 1], [&"wastewalker_mantle", 1, 1], [&"wastewalker_vest", 1, 1],
	[&"wastewalker_grips", 1, 1], [&"wastewalker_leggings", 1, 1], [&"wastewalker_treads", 1, 1],
	[&"scrap_cleaver", 1, 1], [&"pitchwood_buckler", 1, 1],
	[&"linen_pouch", 1, 1], [&"tarred_satchel", 1, 1],
	[&"ash_shard", 1, 4], [&"ash_shard", 1, 4],  # Junk twice, so it's the most common pick.
]

const TABLES := {
	&"mob": {"money": [5, 5], "pool": GEAR_POOL, "picks": 1, "chance": 1.0},
	&"chest": {
		"money": [15, 30], "always": [[&"ash_shard", 2, 6]],
		"pool": GEAR_POOL + [[&"wastewalker_pack", 1, 1]], "picks": 2, "chance": 1.0,
	},
}


static func roll(table_id: StringName) -> Loot:
	var loot := Loot.new()
	var table: Dictionary = TABLES.get(table_id, {})
	if table.is_empty():
		push_warning("Unknown loot table: %s" % table_id)
		return loot
	var money: Array = table.get("money", [0, 0])
	loot.money = randi_range(money[0], money[1])
	for entry: Array in table.get("always", []):
		_add(loot, entry)
	var pool: Array = table.get("pool", [])
	if not pool.is_empty():
		for i in int(table.get("picks", 0)):
			if randf() < float(table.get("chance", 1.0)):
				_add(loot, pool.pick_random())
	return loot


## Merges into an existing stack of the same item where possible.
static func _add(loot: Loot, entry: Array) -> void:
	var item := ItemBook.get_item(entry[0])
	if item == null:
		push_warning("Loot table refers to unknown item: %s" % entry[0])
		return
	var count := randi_range(entry[1], entry[2])
	for stack in loot.items:
		if stack.item == item and stack.room() >= count:
			stack.count += count
			return
	loot.items.append(ItemStack.new(item, count))
