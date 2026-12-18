extends SceneTree
## Writes the yard scenes (scenes/yard_night.tscn and scenes/yard_test.tscn) from the code in yard.gd that used to place every prop
## each time the game started. After this the scenes are the thing to edit: open one in the Godot editor, select a container and
## drag it, turn it, change its colour in the inspector, or add another prop. Run this again only to start the files over from the
## code (it overwrites them): bash tools/bake_yard.sh
##
## The files only say "this kind of prop, this colour, here" (and the lights that hang on a prop); the model comes from the
## Prop script. The ground, the ground cover, the wires and the police tape are still made by the code at the start of the game.

const PLURAL := {"bollard": "Bollards", "barrier": "Barriers", "container": "Containers", "crate": "Crates", "crane": "Cranes",
	"drum": "Drums", "gate": "Gates", "hut": "Huts", "lamp_post": "Lamp posts", "marker": "Evidence markers", "mast": "Masts",
	"pallet": "Pallets", "pipes": "Pipes", "plank": "Planks", "pole": "Poles", "skip": "Skips", "skyline": "Skyline",
	"skyline_night": "Skyline", "spool": "Cable spools", "tyre": "Tyres", "wall": "Walls", "warehouse": "Warehouse"}


func _initialize() -> void:
	Yard.from_code = true
	var summary := ""
	for layout: String in ["night", "test"]:
		var yard := Yard.new(layout)
		root.add_child(yard)
		await process_frame  # its _ready, which lays the yard out in code, runs once the tree is up
		var props: Array[Prop] = []
		for child in yard.get_children():
			if child is Prop:
				props.append(child)
		var scene := Node3D.new()
		scene.name = "Layout"
		var groups := {}
		var counts := {}
		var lights := 0
		for prop in props:
			var group_name: String = PLURAL.get(prop.kind, prop.kind.capitalize())
			if not groups.has(group_name):
				var group := Node3D.new()
				group.name = group_name
				scene.add_child(group)
				group.owner = scene
				groups[group_name] = group
			counts[prop.kind] = int(counts.get(prop.kind, 0)) + 1
			var copy := Prop.new()
			copy.name = "%s %d" % [prop.kind.capitalize().replace("_", " "), counts[prop.kind]]
			copy.kind = prop.kind
			copy.tint = prop.tint
			copy.transform = prop.transform
			groups[group_name].add_child(copy)
			copy.owner = scene
			for node in prop.get_children():
				if node is Light3D:
					var lamp := node.duplicate()
					lamp.name = "Light"
					copy.add_child(lamp)
					lamp.owner = scene
					lights += 1
		var packed := PackedScene.new()
		packed.pack(scene)
		var path := "res://scenes/yard_%s.tscn" % layout
		ResourceSaver.save(packed, path)
		summary += "%s: %d props in %d groups, %d lights; " % [layout, props.size(), groups.size(), lights]
		scene.free()
		yard.free()
	print("BAKED yard scenes: ", summary)
	quit()
