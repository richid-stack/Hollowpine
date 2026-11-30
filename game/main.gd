# Tech test 0: a lighting and performance scene, not the final game.
extends Node3D

const POND := Vector2(1.5, -9.0)
var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var _cam: Camera3D
var _label: Label
var _yaw := 0.0
var _pitch := 0.0

func ground_y(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(POND)
	var h := noise.get_noise_2d(x, z) * 1.4 + noise.get_noise_2d(x * 4.0, z * 4.0) * 0.16
	h += smoothstep(18.0, 60.0, Vector2(x, z).length()) * 5.0
	return lerpf(-0.9, h + 0.15, smoothstep(3.0, 10.0, d))

func tex(n: String) -> ImageTexture:
	var img: Image = (load("res://assets/%s.png" % n) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func pbr(a: String, nm: String, scale: float, rough: float, triplanar := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(a)
	m.normal_enabled = true
	m.normal_texture = tex(nm)
	m.normal_scale = 1.1
	m.roughness = rough
	m.uv1_scale = Vector3(scale, scale, scale)
	if triplanar:
		m.uv1_triplanar = true
	return m

func card_mat(n: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(n)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	m.backlight_enabled = true
	m.backlight = Color(0.28, 0.34, 0.08)
	return m

func model_mesh(n: String) -> Mesh:
	var scene: Node = (load("res://assets/%s.glb" % n) as PackedScene).instantiate()
	var found: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var mesh := found.mesh
	scene.free()
	return mesh

func place(mesh: Mesh, mats: Array, pos: Vector3, s: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	for i in mats.size():
		mi.set_surface_override_material(i, mats[i])
	mi.position = pos
	mi.scale = s
	mi.rotation.y = yaw
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(mi)

func _ready() -> void:
	rng.seed = 5
	noise.seed = 21
	noise.frequency = 0.045
	_environment()
	_terrain()
	var rock_mat := pbr("rock_a", "rock_n", 0.55, 0.92, true)
	var bark := pbr("bark_a", "bark_n", 1.0, 0.95)
	var needles := card_mat("needles")
	var rocks := [model_mesh("rock0"), model_mesh("rock1"), model_mesh("rock2")]
	var pines := [model_mesh("pine0"), model_mesh("pine1"), model_mesh("pine2")]
	for i in 46:
		var a := rng.randf() * TAU
		var r := rng.randf_range(3.6, 6.2) if i < 36 else rng.randf_range(7.0, 20.0)
		var p := POND + Vector2(cos(a), sin(a)) * r
		if p.distance_to(Vector2(0, 3)) < 4.0:
			continue
		var s := rng.randf_range(0.18, 0.75) * (1.9 if i % 9 == 0 else 1.0)
		place(rocks[i % 3], [rock_mat], Vector3(p.x, ground_y(p.x, p.y) + s * 0.12, p.y), Vector3.ONE * s, rng.randf() * TAU)
	place(rocks[0], [rock_mat], Vector3(-4.2, ground_y(-4.2, -2.6) + 0.35, -2.6), Vector3(1.25, 1.05, 1.1), 0.7)
	place(model_mesh("log"), [bark], Vector3(2.4, ground_y(4.3, -2.2) + 0.28, -2.2), Vector3.ONE * 0.9, 0.35)
	var count := 0
	while count < 300:
		var x := rng.randf_range(-48, 48)
		var z := rng.randf_range(-62, 4)
		if Vector2(x, z).distance_to(POND) < 10.5 or (absf(x) < 13.0 and z > -13.0):
			continue
		var s := rng.randf_range(0.65, 1.35)
		place(pines[count % 3], [bark, needles], Vector3(x, ground_y(x, z) - 0.15, z), Vector3.ONE * s, rng.randf() * TAU)
		count += 1
	_grass()
	_water()
	var cam := Camera3D.new()
	cam.fov = 62
	add_child(cam)
	cam.look_at_from_position(Vector3(-0.6, ground_y(-0.6, 3.6) + 1.75, 3.6), Vector3(0.8, 0.9, -9.0))
	_cam = cam
	_yaw = cam.rotation.y
	_pitch = cam.rotation.x
	if OS.get_environment("FRAMES") == "":
		_hud()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var frames := int(OS.get_environment("FRAMES"))
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var out := OS.get_environment("SHOT")
	get_viewport().get_texture().get_image().save_png(out if out != "" else "res://shot.png")
	print("RENDERED %d frames on %s" % [frames, RenderingServer.get_video_adapter_name()])
	get_tree().quit()

func _hud() -> void:
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	var layer := CanvasLayer.new()
	layer.add_child(_label)
	add_child(layer)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.0025
		_pitch = clampf(_pitch - event.relative.y * 0.0025, -1.3, 1.3)
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		get_tree().quit()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)

func _process(delta: float) -> void:
	if _label == null:
		return
	_cam.rotation = Vector3(_pitch, _yaw, 0)
	var dir := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var speed := 7.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 3.2
	var move := Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, _yaw).normalized() * speed * delta
	var p := _cam.position + move
	p.x = clampf(p.x, -30.0, 30.0)
	p.z = clampf(p.z, -45.0, 15.0)
	p.y = maxf(ground_y(p.x, p.z), -0.32) + 1.7
	_cam.position = p
	var win := DisplayServer.window_get_size()
	_label.text = "%d FPS  |  %dx%d  |  %s\nWASD move, mouse look, Shift run, F11 fullscreen, Esc quit" % [Engine.get_frames_per_second(), win.x, win.y, RenderingServer.get_video_adapter_name()]

func _environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-19, -142, 0)
	sun.light_color = Color(1.0, 0.76, 0.52)
	sun.light_energy = 2.6
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.15
	e.ssao_enabled = true
	e.ssao_intensity = 2.5
	e.ssil_enabled = true
	e.ssr_enabled = true
	e.ssr_max_steps = 384
	e.ssr_depth_tolerance = 1.5
	e.sdfgi_enabled = true
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.014
	e.volumetric_fog_albedo = Color(0.9, 0.86, 0.8)
	e.volumetric_fog_anisotropy = 0.65
	e.volumetric_fog_length = 80.0
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)

func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 300
	var size := 140.0
	for j in n + 1:
		for i in n + 1:
			var x := -size / 2 + size * i / n
			var z := -size / 2 - 20 + size * j / n
			st.set_uv(Vector2(x, z) * 0.22)
			st.add_vertex(Vector3(x, ground_y(x, z), z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for k in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	place(st.commit(), [pbr("ground_a", "ground_n", 1.0, 0.97)], Vector3.ZERO, Vector3.ONE, 0.0)

func _grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var dir := Vector3(cos(k * PI / 3.0), 0, sin(k * PI / 3.0)) * 0.22
		var q := [[-dir, Vector2(0, 1)], [dir, Vector2(1, 1)], [dir + Vector3(0, 0.42, 0), Vector2(1, 0)], [-dir + Vector3(0, 0.42, 0), Vector2(0, 0)]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(q[i][1])
			st.add_vertex(q[i][0])
	var xf: Array[Transform3D] = []
	while xf.size() < 16000:
		var x := rng.randf_range(-20, 20)
		var z := rng.randf_range(-27, 5)
		if Vector2(x, z).distance_to(POND) < 5.4 or noise.get_noise_2d(x * 5.0 + 40, z * 5.0) < -0.08:
			continue
		var s := rng.randf_range(0.45, 1.15)
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, ground_y(x, z) - 0.02, z)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = card_mat("grass")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(18, 18)
	var ripple := NoiseTexture2D.new()
	ripple.seamless = true
	ripple.as_normal_map = true
	ripple.bump_strength = 1.2
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	ripple.noise = fn
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.015, 0.03, 0.028)
	m.roughness = 0.03
	m.metallic = 0.45
	m.metallic_specular = 1.0
	m.normal_enabled = true
	m.normal_texture = ripple
	m.normal_scale = 0.12
	m.uv1_scale = Vector3(3, 3, 3)
	place(plane, [m], Vector3(POND.x, -0.32, POND.y), Vector3.ONE, 0.0)
