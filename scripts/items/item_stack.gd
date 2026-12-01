class_name ItemStack
extends RefCounted
## One inventory slot's contents: an item and how many.

var item: Item
var count := 1


func _init(stack_item: Item, stack_count := 1) -> void:
	item = stack_item
	count = stack_count


## How many more of this item fit on the stack.
func room() -> int:
	return item.max_stack - count
