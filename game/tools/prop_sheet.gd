extends SceneTree
## Pictures of the real prop models on a plain floor in even light, to judge their size, pivot and textures.
##   xvfb-run -a godot --path game --rendering-driver vulkan --resolution 1600x900 --script res://tools/prop_sheet.gd -- <out dir> <kind> <kind> ...
## Nine kinds to a picture. Not part of the game.

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var kinds: Array = Array(args).slice(1)
	var sheet := 0
	while not kinds.is_empty():
		var group: Array = kinds.slice(0, 9)
		kinds = kinds.slice(9)
		await _shoot(group, "%s/sheet_%d.png" % [out, sheet])
		sheet += 1
	print("PROP SHEETS OK: %d" % sheet)
	quit()


func _shoot(group: Array, path: String) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.36, 0.42)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.3, 0.3, 0.3)
	floor_mat.roughness = 0.95
	floor_mesh.material_override = floor_mat
	world.add_child(floor_mesh)
	for i in group.size():
		var col := i % 3
		var row := i / 3
		var at := Vector3((col - 1) * 2.6, 0.0, (row - 1) * 2.6)
		var prop := Prop.new()
		prop.kind = group[i]
		prop.position = at
		world.add_child(prop)
		var label := Label3D.new()
		label.text = group[i]
		label.position = at + Vector3(0.0, 1.9, 0.0)
		label.pixel_size = 0.006
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		world.add_child(label)
	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.position = Vector3(0.0, 4.8, 9.2)
	world.add_child(cam)
	cam.look_at(Vector3(0.0, 0.6, 0.4))
	cam.current = true
	for i in 12:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(path)
	world.queue_free()
	await process_frame
