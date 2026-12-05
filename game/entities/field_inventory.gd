class_name FieldInventory
extends RefCounted

const CAPACITY := 16
const STACK_LIMIT := 99
const CATALOG := {
	"medkit": {"name": "Полевая аптечка", "category": "consumables", "icon": "medkit"},
	"cloak": {"name": "Плащ Путника", "description": "Старый плащ. Не даёт бонуса к защите.", "category": "equipment", "icon": "res://assets/ui/inventory/ash-cloak.svg", "slot": "cloak"},
	"ward": {"name": "Медный оберег", "description": "+1 к защите, пока оберег надет.", "category": "equipment", "icon": "amulet", "slot": "amulet", "defense": 1},
}
var bag: Dictionary = {"ward": 1}
var equipped: Dictionary = {"cloak": "cloak"}


func can_add(id: String) -> bool:
	return CATALOG.has(id) and (bag.size() < CAPACITY or bag.has(id)) and int(bag.get(id, 0)) < _stack_limit(id)


func add(id: String) -> bool:
	if not can_add(id):
		return false
	bag[id] = int(bag.get(id, 0)) + 1
	return true


func consume(id: String) -> bool:
	if int(bag.get(id, 0)) < 1:
		return false
	if bag[id] == 1:
		bag.erase(id)
	else:
		bag[id] -= 1
	return true


func equip(id: String) -> bool:
	var slot := slot_for(id)
	if slot.is_empty() or not bag.has(id) or equipped.get(slot) == id:
		return false
	var old: String = equipped.get(slot, "")
	if not old.is_empty() and not bag.has(old) and bag.size() == CAPACITY and bag[id] > 1:
		return false
	consume(id)
	if not old.is_empty():
		add(old)
	equipped[slot] = id
	return true


func unequip(id: String) -> bool:
	var slot := slot_for(id)
	if slot.is_empty() or equipped.get(slot) != id or not add(id):
		return false
	equipped.erase(slot)
	return true


func armor() -> int:
	var result := 0
	for id: String in equipped.values():
		result += int(CATALOG[id].get("defense", 0))
	return result


func encode() -> Dictionary:
	return {"bag": bag.duplicate(), "equipped": equipped.duplicate()}


func decode(data: Variant) -> void:
	if not data is Dictionary or not data.get("bag") is Dictionary or not data.get("equipped") is Dictionary:
		return
	bag.clear()
	equipped.clear()
	for id: Variant in data["bag"]:
		var count: Variant = data["bag"][id]
		if id is String and CATALOG.has(id) and count is int and count > 0 and bag.size() < CAPACITY:
			bag[id] = mini(count, _stack_limit(id))
	for slot: Variant in data["equipped"]:
		var id: Variant = data["equipped"][slot]
		if slot is String and id is String and not slot.is_empty() and slot_for(id) == slot:
			equipped[slot] = id
			bag.erase(id)


static func slot_for(id: String) -> String:
	return CATALOG.get(id, {}).get("slot", "")


static func _stack_limit(id: String) -> int:
	return STACK_LIMIT if slot_for(id).is_empty() else 1
