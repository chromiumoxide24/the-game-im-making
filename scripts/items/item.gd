class_name Item
extends Resource
## Pure data for one item. Equipment grants its `stats` (armor included)
## while worn; bags add `bag_size` slots when placed in a bag slot; anything
## with max_stack > 1 stacks in the inventory. `color` tints placeholders.

enum Slot { HEAD, SHOULDERS, CHEST, HANDS, LEGS, FEET, MAIN_HAND, OFF_HAND }
enum Quality { POOR, COMMON, UNCOMMON, RARE, EPIC }
enum Kind { EQUIPMENT, BAG, MISC }

const SLOT_NAMES: Array[String] = ["Head", "Shoulders", "Chest", "Hands", "Legs", "Feet", "Main Hand", "Off Hand"]
const QUALITY_COLORS: Array[Color] = [
	Color(0.62, 0.62, 0.62), Color.WHITE, Color(0.12, 1.0, 0.0), Color(0.0, 0.44, 0.87), Color(0.64, 0.21, 0.93),
]

@export var id: StringName
@export var display_name := ""
@export var kind: Kind = Kind.EQUIPMENT
## EQUIPMENT only: where it's worn.
@export var slot: Slot = Slot.CHEST
## BAG only: slots it adds.
@export var bag_size := 0
@export var max_stack := 1
@export var quality: Quality = Quality.COMMON
## Stats.Stat -> amount, e.g. {Stats.Stat.ARMOR: 30, Stats.Stat.STAMINA: 4}.
@export var stats := {}
@export var color := Color(0.5, 0.4, 0.3)
@export_multiline var flavor := ""
