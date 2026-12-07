class_name Weapons
extends RefCounted
## The table of firearms (game/data/weapons.json). One place says how every gun behaves, so adding a gun is adding
## a few numbers, not code.

const FILE := "res://data/weapons.json"

static var _table := {}


static func all() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _table


## The numbers for one gun, or an empty dictionary if there is no such gun.
static func spec(weapon: String) -> Dictionary:
	return all().get(weapon, {})
