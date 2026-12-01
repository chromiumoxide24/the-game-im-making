class_name ItemBook
extends RefCounted
## Item definitions, looked up by id (loot tables refer to items by id).
## Placeholder content for now; per-file item data comes later.

static var _registry := {}  # StringName -> Item, built on first lookup


## Shared definition for an id (items are immutable data, so sharing is safe).
static func get_item(id: StringName) -> Item:
	if _registry.is_empty():
		var all: Array[Item] = test_set()
		all.append_array(bags())
		all.append(ash_shard())
		for item in all:
			_registry[item.id] = item
	return _registry.get(id)


## Everything needed to test the inventory: the gear set, three bags of
## different sizes and a stack of junk (more than one stack's worth).
static func give_test_items(inv: Inventory) -> void:
	for item in test_set():
		inv.add(get_item(item.id))
	for bag in bags():
		inv.add(get_item(bag.id))
	inv.add(get_item(&"ash_shard"), 25)


static func bags() -> Array[Item]:
	return [_bag(&"linen_pouch", "Linen Pouch", 6, Item.Quality.COMMON),
		_bag(&"tarred_satchel", "Tarred Satchel", 8, Item.Quality.UNCOMMON),
		_bag(&"wastewalker_pack", "Wastewalker Pack", 10, Item.Quality.RARE)]


## Stackable junk.
static func ash_shard() -> Item:
	var item := Item.new()
	item.id = &"ash_shard"
	item.display_name = "Ash Shard"
	item.kind = Item.Kind.MISC
	item.quality = Item.Quality.POOR
	item.max_stack = 20
	item.color = Color(0.35, 0.33, 0.3)
	item.flavor = "Brittle and faintly warm."
	return item


static func _bag(id: StringName, display_name: String, size: int, quality: Item.Quality) -> Item:
	var item := Item.new()
	item.id = id
	item.display_name = display_name
	item.kind = Item.Kind.BAG
	item.bag_size = size
	item.quality = quality
	item.color = Color(0.5, 0.38, 0.22)
	return item


## One item per slot, for testing equipment, armor and the character panel.
static func test_set() -> Array[Item]:
	var S := Stats.Stat
	var leather := Color(0.42, 0.30, 0.20)
	return [
		_make(&"wastewalker_hood", "Wastewalker Hood", Item.Slot.HEAD, Item.Quality.UNCOMMON, leather,
			{S.ARMOR: 18, S.STAMINA: 3, S.PERCEPTION: 2}),
		_make(&"wastewalker_mantle", "Wastewalker Mantle", Item.Slot.SHOULDERS, Item.Quality.UNCOMMON, leather,
			{S.ARMOR: 16, S.STAMINA: 2, S.AGILITY: 2}),
		_make(&"wastewalker_vest", "Wastewalker Vest", Item.Slot.CHEST, Item.Quality.UNCOMMON, leather.darkened(0.15),
			{S.ARMOR: 30, S.STAMINA: 4, S.STRENGTH: 2, S.FIRE_RESISTANCE: 10}),
		_make(&"wastewalker_grips", "Wastewalker Grips", Item.Slot.HANDS, Item.Quality.UNCOMMON, leather,
			{S.ARMOR: 12, S.AGILITY: 3}),
		_make(&"wastewalker_leggings", "Wastewalker Leggings", Item.Slot.LEGS, Item.Quality.UNCOMMON, leather.darkened(0.1),
			{S.ARMOR: 24, S.STAMINA: 3, S.STRENGTH: 2}),
		_make(&"wastewalker_treads", "Wastewalker Treads", Item.Slot.FEET, Item.Quality.COMMON, leather.darkened(0.3),
			{S.ARMOR: 14, S.AGILITY: 2, S.SOUL: 2}),
		_make(&"scrap_cleaver", "Scrap Cleaver", Item.Slot.MAIN_HAND, Item.Quality.RARE, Color(0.55, 0.55, 0.58),
			{S.STRENGTH: 4, S.AGILITY: 2}),
		_make(&"pitchwood_buckler", "Pitchwood Buckler", Item.Slot.OFF_HAND, Item.Quality.UNCOMMON, Color(0.25, 0.17, 0.10),
			{S.ARMOR: 25, S.STAMINA: 2, S.FIRE_RESISTANCE: 10}),
	]


static func _make(id: StringName, display_name: String, slot: Item.Slot, quality: Item.Quality,
		color: Color, stats: Dictionary) -> Item:
	var item := Item.new()
	item.id = id
	item.display_name = display_name
	item.slot = slot
	item.quality = quality
	item.color = color
	item.stats = stats
	return item
