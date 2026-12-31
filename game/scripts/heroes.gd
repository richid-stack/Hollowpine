class_name Heroes
extends RefCounted
## The characters the player may choose between. Each is built from a ready-made model that must not be shared as a
## file (Mixamo), so only private builds hold them (tools/build_heroes.sh). A build without them uses the built-in man
## and asks nothing.

const LIST: Array[Dictionary] = [
	{"id": "joe", "name": "Joe", "about": "Navy suit and tie", "model": "res://assets/character/joe/hero.glb"},
	{"id": "swat", "name": "SWAT", "about": "Dark tactical gear", "model": "res://assets/character/swat/hero.glb",
		"shade": Color(0.42, 0.45, 0.5)},  # the file's camouflage is pale grey; a night operator wears it dark
]

## The man in the yard, built the same way; without him the opponent is the built-in man.
const FOE := "res://assets/character/foe/hero.glb"

static var chosen := ""  ## kept while the game runs, so restarting the yard does not ask again


static func available() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for hero: Dictionary in LIST:
		if ResourceLoader.exists(hero.model):
			out.append(hero)
	return out


## Darkens a character whose entry asks for it.
static func shade(model: Node, path: String) -> void:
	for hero: Dictionary in LIST:
		if hero.model != path or not hero.has("shade"):
			continue
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			for i in part.mesh.get_surface_count():
				var source := part.get_active_material(i) as BaseMaterial3D
				if source != null:
					var m := source.duplicate() as BaseMaterial3D
					m.albedo_color *= hero.shade
					part.set_surface_override_material(i, m)


## The model file for a choice, or the built-in man's when that choice is not in this build.
static func model_of(id: String) -> String:
	for hero: Dictionary in available():
		if hero.id == id:
			return hero.model
	return Fighter.MODEL
