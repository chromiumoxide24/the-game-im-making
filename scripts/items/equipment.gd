class_name Equipment
extends RefCounted
## What a unit is wearing, one item per slot. Each equipped item's stats are
## a Stats bonus keyed by its slot, so swapping an item replaces exactly
## that slot's contribution.

signal changed

var stats: Stats
var _items := {}  # Item.Slot -> Item


func _init(owner_stats: Stats) -> void:
	stats = owner_stats


func get_item(slot: Item.Slot) -> Item:
	return _items.get(slot)


## Equips `item` in its slot; returns whatever was there before (or null).
func equip(item: Item) -> Item:
	var previous: Item = _items.get(item.slot)
	_items[item.slot] = item
	stats.set_bonus(_source(item.slot), item.stats)
	changed.emit()
	return previous


func unequip(slot: Item.Slot) -> Item:
	var item: Item = _items.get(slot)
	if item != null:
		_items.erase(slot)
		stats.remove_bonus(_source(slot))
		changed.emit()
	return item


func equipped() -> Array[Item]:
	var out: Array[Item] = []
	out.assign(_items.values())
	return out


## Saved form: {slot name: item id}. Slot names (not numbers) so adding
## slots later doesn't shift existing saves.
func to_data() -> Dictionary:
	var out := {}
	for slot: Item.Slot in _items:
		out[Item.Slot.keys()[slot]] = String(_items[slot].id)
	return out


## Equips everything in `to_data()` output that still exists and still fits
## the slot it was saved in.
func load_data(data: Dictionary) -> void:
	for slot_name: String in data:
		if not Item.Slot.has(slot_name) or not data[slot_name] is String:
			continue
		var item := ItemBook.get_item(StringName(data[slot_name]))
		if item != null and item.kind == Item.Kind.EQUIPMENT and item.slot == Item.Slot[slot_name]:
			equip(item)
		else:
			push_warning("Couldn't re-equip %s in %s." % [data[slot_name], slot_name])


func _source(slot: Item.Slot) -> StringName:
	return StringName("equip_%d" % slot)
