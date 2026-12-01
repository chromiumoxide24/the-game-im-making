class_name Inventory
extends RefCounted
## WoW-style bags: a fixed backpack plus bag slots holding bag items, each of
## which adds a container. Containers are addressed by index: 0 = backpack,
## 1..BAG_SLOTS = the bag in bag slot (index - 1). Slots hold an ItemStack or null.
## Moves that also involve equipment live in ItemActions.

signal changed

const BACKPACK_SIZE := 16
const BAG_SLOTS := 3

var bags: Array[Item] = []  # Per bag slot; null = empty.
var _containers: Array[Array] = []


func _init() -> void:
	bags.resize(BAG_SLOTS)
	_containers.append(_empty(BACKPACK_SIZE))
	for b in BAG_SLOTS:
		_containers.append([])


func container_count() -> int:
	return _containers.size()


func container_size(c: int) -> int:
	return _containers[c].size()


func container_name(c: int) -> String:
	return "Backpack" if c == 0 else (bags[c - 1].display_name if bags[c - 1] != null else "")


func get_stack(c: int, i: int) -> ItemStack:
	return _containers[c][i]


func set_stack(c: int, i: int, stack: ItemStack) -> void:
	_containers[c][i] = stack
	changed.emit()


func is_container_empty(c: int) -> bool:
	return _containers[c].all(func(s: ItemStack) -> bool: return s == null)


func free_slots() -> int:
	var n := 0
	for container in _containers:
		n += container.count(null)
	return n


## First empty slot as Vector2i(container, index), skipping `exclude`; (-1, -1) if full.
func first_free(exclude := -1) -> Vector2i:
	for c in _containers.size():
		if c == exclude:
			continue
		var i := _containers[c].find(null)
		if i >= 0:
			return Vector2i(c, i)
	return Vector2i(-1, -1)


## Tops up existing stacks, then fills empty slots. Returns how many didn't fit.
func add(item: Item, count := 1) -> int:
	if item.max_stack > 1:
		for container in _containers:
			for s: ItemStack in container:
				if count > 0 and s != null and s.item.id == item.id and s.room() > 0:
					var n := mini(count, s.room())
					s.count += n
					count -= n
	while count > 0:
		var spot := first_free()
		if spot.x < 0:
			break
		var n := mini(count, item.max_stack)
		_containers[spot.x][spot.y] = ItemStack.new(item, n)
		count -= n
	changed.emit()
	return count


## Moves between inventory slots: merges matching stacks, otherwise swaps.
func move(from: Vector2i, to: Vector2i) -> void:
	if from == to:
		return
	var a: ItemStack = _containers[from.x][from.y]
	var b: ItemStack = _containers[to.x][to.y]
	if a != null and b != null and a.item.id == b.item.id and b.room() > 0:
		var n := mini(a.count, b.room())
		b.count += n
		a.count -= n
		if a.count == 0:
			_containers[from.x][from.y] = null
	else:
		_containers[from.x][from.y] = b
		_containers[to.x][to.y] = a
	changed.emit()


## Places a bag item in a bag slot (which must be empty or hold an empty bag);
## returns the bag it replaced, if any.
func set_bag(bag_slot: int, bag: Item) -> Item:
	var old := bags[bag_slot]
	bags[bag_slot] = bag
	_containers[bag_slot + 1] = _empty(bag.bag_size if bag != null else 0)
	changed.emit()
	return old


## Swaps two bag slots along with their contents.
func swap_bags(a: int, b: int) -> void:
	var bag := bags[a]
	bags[a] = bags[b]
	bags[b] = bag
	var contents := _containers[a + 1]
	_containers[a + 1] = _containers[b + 1]
	_containers[b + 1] = contents
	changed.emit()


## Saved form: {"bags": [id or null per bag slot], "slots": [per container,
## [[id, count] or null per slot]]}. Items are stored by id.
func to_data() -> Dictionary:
	var bag_ids := []
	for bag in bags:
		var id: Variant = null
		if bag != null:
			id = String(bag.id)
		bag_ids.append(id)
	var slots := []
	for container in _containers:
		var saved := []
		for s: ItemStack in container:
			var entry: Variant = null
			if s != null:
				entry = [String(s.item.id), s.count]
			saved.append(entry)
		slots.append(saved)
	return {"bags": bag_ids, "slots": slots}


## Restores `to_data()` output into this (empty) inventory. Unknown items are
## dropped with a warning; anything that no longer fits its old slot (e.g. a
## bag got smaller) goes into the first free space.
func load_data(data: Dictionary) -> void:
	var bag_ids: Array = data.get("bags", [])
	for b in mini(bag_ids.size(), BAG_SLOTS):
		var bag := _saved_item(bag_ids[b])
		if bag != null and bag.kind == Item.Kind.BAG:
			set_bag(b, bag)
	var overflow: Array[ItemStack] = []
	var slots: Array = data.get("slots", [])
	for c in mini(slots.size(), _containers.size()):
		var saved: Array = slots[c] if slots[c] is Array else []
		for i in saved.size():
			if not (saved[i] is Array and saved[i].size() == 2):
				continue
			var item := _saved_item(saved[i][0])
			if item == null:
				continue
			var stack := ItemStack.new(item, clampi(int(saved[i][1]), 1, item.max_stack))
			if i < _containers[c].size() and _containers[c][i] == null:
				_containers[c][i] = stack
			else:
				overflow.append(stack)
	for stack in overflow:
		if add(stack.item, stack.count) > 0:
			push_warning("No room to restore %s." % stack.item.display_name)
	changed.emit()


static func _saved_item(id: Variant) -> Item:
	if not id is String:
		return null
	var item := ItemBook.get_item(StringName(id))
	if item == null:
		push_warning("Unknown item id in save: %s" % id)
	return item


static func _empty(n: int) -> Array:
	var slots := []
	slots.resize(n)
	return slots
