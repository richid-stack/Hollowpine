extends SceneTree

func _initialize() -> void:
	var scene := (load("res://assets/character/hero.glb") as PackedScene).instantiate()
	root.add_child(scene)
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	print("PLAYER root_node ", player.root_node, " path ", player.get_path())
	print("ANIMS ", player.get_animation_list())
	var a := player.get_animation("jab")
	print("jab length ", a.length, " tracks ", a.get_track_count())
	for i in 6:
		print("TRACK ", a.track_get_path(i), " type ", a.track_get_type(i))
	var skel: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	print("SKEL path ", scene.get_path_to(skel), " bones ", skel.get_bone_count())
	var names := []
	for i in skel.get_bone_count():
		names.append(skel.get_bone_name(i))
	print("BONES ", names)
	print("TREE")
	var n := scene
	for c in scene.get_children():
		print("  ", c.name, " ", c.get_class())
	quit()
