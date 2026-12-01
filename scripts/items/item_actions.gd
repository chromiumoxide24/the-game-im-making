class_name ItemActions
extends RefCounted
## Item moves between a player's bags, equipment and bag slots. UI slots
## describe themselves with an address dictionary:
##   {"kind": "bag", "c": container, "i": index}
##   {"kind": "equip", "slot": Item.Slot}
##   {"kind": "bagslot", "b": bag slot index}
## Actions return "" on success, otherwise an error for the HUD to show.


static func bag(c: int, i: int) -> Dictionary:
	return {"kind": "bag", "c": c, "i": i}


static func equip(slot: int) -> Dictionary:
	return {"kind": "equip", "slot": slot}


static func bag_slot(b: int) -> Dictionary:
	return {"kind": "bagslot", "b": b}


## What's at an address: the stack, or null.
static func stack_at(p: Player, at: Dictionary) -> ItemStack:
	match at["kind"]:
		"bag":
			return p.inventory.get_stack(at["c"], at["i"])
		"equip":
			var worn := p.equipment.get_item(at["slot"])
			return ItemStack.new(worn) if worn != null else null
		"bagslot":
			var b: Item = p.inventory.bags[at["b"]]
			return ItemStack.new(b) if b != null else null
	return null


## Drag-and-drop from `src` onto `dst`.
static func drop(p: Player, src: Dictionary, dst: Dictionary) -> String:
	var inv := p.inventory
	var moving := stack_at(p, src)
	if moving == null or src == dst:
		return ""
	var target := stack_at(p, dst)
	match [src["kind"], dst["kind"]]:
		["bag", "bag"]:
			inv.move(Vector2i(src["c"], src["i"]), Vector2i(dst["c"], dst["i"]))
		["bag", "equip"]:
			if moving.item.kind != Item.Kind.EQUIPMENT or moving.item.slot != dst["slot"]:
				return "That doesn't go there"
			var old := p.equipment.equip(moving.item)
			inv.set_stack(src["c"], src["i"], ItemStack.new(old) if old != null else null)
		["equip", "bag"]:
			if target != null and (target.item.kind != Item.Kind.EQUIPMENT or target.item.slot != src["slot"]):
				return "That doesn't go there"
			if target != null:
				p.equipment.equip(target.item)
			else:
				p.equipment.unequip(src["slot"])
			inv.set_stack(dst["c"], dst["i"], moving)
		["bag", "bagslot"]:
			return _put_bag(p, moving.item, src, dst["b"])
		["bagslot", "bag"]:
			if not inv.is_container_empty(src["b"] + 1):
				return "You can only move empty bags"
			if dst["c"] == src["b"] + 1:
				return "Can't put a bag inside itself"
			if target != null:
				return "That slot isn't empty"
			inv.set_bag(src["b"], null)
			inv.set_stack(dst["c"], dst["i"], moving)
		["bagslot", "bagslot"]:
			inv.swap_bags(src["b"], dst["b"])
		_:
			return "That doesn't go there"
	return ""


## Right-click: equip from bags, unequip to bags, or put a bag in a free bag slot.
static func use(p: Player, at: Dictionary) -> String:
	var stack := stack_at(p, at)
	if stack == null:
		return ""
	match at["kind"]:
		"bag":
			match stack.item.kind:
				Item.Kind.EQUIPMENT:
					return drop(p, at, equip(stack.item.slot))
				Item.Kind.BAG:
					var free := p.inventory.bags.find(null)
					if free < 0:
						return "No free bag slot"
					return drop(p, at, bag_slot(free))
		"equip":
			var spot := p.inventory.first_free()
			if spot.x < 0:
				return "Inventory is full"
			return drop(p, at, bag(spot.x, spot.y))
	return ""


## Removes the item at an address for good.
static func destroy(p: Player, at: Dictionary) -> String:
	match at["kind"]:
		"bag":
			p.inventory.set_stack(at["c"], at["i"], null)
		"equip":
			p.equipment.unequip(at["slot"])
		"bagslot":
			if not p.inventory.is_container_empty(at["b"] + 1):
				return "You can only destroy empty bags"
			p.inventory.set_bag(at["b"], null)
	return ""


static func _put_bag(p: Player, bag_item: Item, src: Dictionary, b: int) -> String:
	if bag_item.kind != Item.Kind.BAG:
		return "That's not a bag"
	var inv := p.inventory
	if src["c"] == b + 1:
		return "Can't put a bag inside itself"
	if inv.bags[b] != null and not inv.is_container_empty(b + 1):
		return "That bag isn't empty"
	var old := inv.set_bag(b, bag_item)
	inv.set_stack(src["c"], src["i"], ItemStack.new(old) if old != null else null)
	return ""

