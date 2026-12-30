class_name Loadout
extends RefCounted
## What a man starts with. Named sets, so a test, a recording or the game can say "full" instead of listing kit.
##   none     bare hands
##   light    a pistol in a holster
##   full     pistol, holster, spare magazines, soft body armour and a torch (the player in the yard)
##   heavy    as full, with a plate carrier and a helmet
##   vest     bare hands, wearing soft body armour (an enemy that takes more punishment)
##   armed    a pistol and nothing else (an enemy with a gun)

const SETS := {
	"none": {"gun": "", "gear": []},
	"light": {"gun": "pistol", "gear": ["holster"]},
	"full": {"gun": "pistol", "gear": ["holster", "pouches", "vest", "torch"]},
	"heavy": {"gun": "pistol", "gear": ["holster", "pouches", "plates", "helmet", "torch"]},
	"vest": {"gun": "", "gear": ["vest"]},
	"armed": {"gun": "pistol", "gear": ["holster"]},
	"ready": {"gun": "pistol", "gear": []},
}


static func apply(fighter: Fighter, name: String) -> void:
	var set: Dictionary = SETS.get(name, SETS["none"])
	if str(set.gun) != "":
		fighter.equip_gun(str(set.gun))
	for item: String in set.gear:
		fighter.gear.equip(item)
