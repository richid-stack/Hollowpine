class_name Gear
extends RefCounted
## What a man wears and carries: body armour, a helmet, a holster, a torch, magazine pouches. Armour takes a share
## of the damage of a blow that lands on the part it covers and wears out as it does; a fresh vest stops most of a pistol
## round, a worn one stops less, a broken one nothing. The numbers are in game/data/gear.json.

signal changed  ## something was put on or taken off
signal worn_out(item: String)

const FILE := "res://data/gear.json"
## Armour is tried in this order: the first piece that covers the part that was hit takes the blow.
const ARMOUR_ORDER: Array[String] = ["helmet", "plates", "vest"]

static var _table := {}

var items := {}  ## item name -> durability left (armour) or 0 for things that do not wear


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _table


func equip(item: String) -> void:
	if not table().has(item):
		return
	items[item] = float(table()[item].get("durability", 0.0))
	changed.emit()


func remove(item: String) -> void:
	items.erase(item)
	changed.emit()


func has(item: String) -> bool:
	return items.has(item)


## Durability left, in points (0 for an item that does not wear or is not worn).
func durability(item: String) -> float:
	return float(items.get(item, 0.0))


## How much of a piece of armour is left, 0 to 1.
func fraction(item: String) -> float:
	if not items.has(item):
		return 0.0
	var full := float(table()[item].get("durability", 0.0))
	return clampf(durability(item) / full, 0.0, 1.0) if full > 0.0 else 1.0


## The vest or plates the man is wearing, if any ("" for none).
func body_armour() -> String:
	return "plates" if has("plates") else ("vest" if has("vest") else "")


func weight() -> float:
	var kilos := 0.0
	for item: String in items:
		kilos += float(table()[item].get("weight", 0.0))
	return kilos


## A blow of `damage` lands. Returns {"damage": what gets through, "item": the armour that took it ("" for none),
## "absorbed": what it took}. The armour that took it wears by the amount it absorbed (and a little for being hit).
func protect(hit: Dictionary, damage: float) -> Dictionary:
	var result := {"damage": damage, "item": "", "absorbed": 0.0}
	var zone: String = hit.get("zone", "")
	if zone == "":  # a punch or kick names only a part of the body
		zone = {"head": "head", "body": "chest"}.get(hit.get("region", ""), "")
	var ranged: bool = hit.get("ranged", false)
	for item: String in ARMOUR_ORDER:
		if not items.has(item):
			continue
		var spec: Dictionary = table()[item]
		if not (zone in spec.zones) or fraction(item) <= 0.0:
			continue
		# a helmet covers the top of the head, not the face
		if item == "helmet" and float(hit.get("height_fraction", 1.0)) < float(spec.get("cover", 0.3)):
			continue
		var share: float = float(spec.ranged if ranged else spec.melee)
		share *= 1.0 - float(hit.get("penetration", 0.0))
		# full effect while more than half is left, then fading to nothing as it breaks
		share *= clampf(fraction(item) * 2.0, 0.0, 1.0)
		var absorbed := damage * share
		result.damage = damage - absorbed
		result.item = item
		result.absorbed = absorbed
		var before: float = items[item]
		items[item] = maxf(0.0, before - absorbed - 0.5)
		if before > 0.0 and float(items[item]) <= 0.0:
			worn_out.emit(item)
		return result
	return result
