class_name Loot
extends RefCounted
## What's waiting on a corpse or in a chest: item stacks and money.
## Taking moves things into the player's inventory; anything that doesn't
## fit stays behind.

signal changed

var items: Array[ItemStack] = []
var money := 0


func is_empty() -> bool:
	return items.is_empty() and money == 0


## Returns "" or an error (inventory full).
func take_item(index: int, p: Player) -> String:
	var stack := items[index]
	var left := p.inventory.add(stack.item, stack.count)
	if left == stack.count:
		return "Inventory is full"
	if left > 0:
		stack.count = left
	else:
		items.remove_at(index)
	changed.emit()
	return "Inventory is full" if left > 0 else ""


func take_money(p: Player) -> void:
	if money > 0:
		p.add_money(money)
		money = 0
		changed.emit()


func take_all(p: Player) -> String:
	take_money(p)
	var error := ""
	for i in range(items.size() - 1, -1, -1):
		var e := take_item(i, p)
		if e != "":
			error = e
	return error
