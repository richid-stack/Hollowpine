class_name GunEffects
extends RefCounted
## What a shot leaves in the world: the flash at the muzzle (and the light it throws), the empty case that flies out
## and rings on the ground, and where the round lands: dust and a hole in concrete, sparks on metal, a spray on a body.
## Everything cleans itself up; a long fight does not fill the yard.

const MAX_CASINGS := 40
const MAX_HOLES := 60

static var _casings: Array = []  ## RigidBody3D (untyped: a freed one must be poppable)
static var _holes: Array = []  ## Decal
static var _hole_texture: ImageTexture


## A short bright flash and a light that makes the night yard jump, for two or three frames.
static func muzzle_flash(_host: Node, gun: Firearm) -> void:
	var at := gun.model.get_node("Muzzle") as Node3D
	var flash := Node3D.new()
	at.add_child(flash)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.42)
	light.light_energy = 9.0
	light.omni_range = 11.0
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = Vector3(0.0, 0.0, -0.14)
	flash.add_child(light)
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.03
	sphere.height = 0.06
	sphere.radial_segments = 10
	sphere.rings = 6
	core.mesh = sphere
	core.scale = Vector3(1.0, 1.0, 3.4)
	core.position = Vector3(0.0, 0.0, -0.07)
	core.rotation.z = randf() * TAU
	core.material_override = _glow(Color(1.0, 0.82, 0.5), 7.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.add_child(core)
	var star := MeshInstance3D.new()  # the spiky bloom of the burst, across the barrel
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	star.mesh = quad
	star.position = Vector3(0.0, 0.0, -0.03)
	star.rotation.z = randf() * TAU
	star.material_override = _glow(Color(1.0, 0.7, 0.35), 4.0, true)
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.add_child(star)
	flash.get_tree().create_timer(0.055, true, false, true).timeout.connect(flash.queue_free)


static func _glow(colour: Color, energy: float, billboard := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m


## The empty case springs out to the right, tumbles, and rings on the ground (heard once).
static func eject_casing(host: Node, gun: Firearm) -> void:
	var port := gun.model.get_node("Eject") as Node3D
	var body := RigidBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	body.mass = 0.006
	body.continuous_cd = true
	body.contact_monitor = true
	body.max_contacts_reported = 1
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.005
	cylinder.height = 0.019
	shape.shape = cylinder
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.0045
	tube.bottom_radius = 0.0049
	tube.height = 0.019
	tube.radial_segments = 8
	mesh.mesh = tube
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.78, 0.55, 0.2)
	brass.metallic = 1.0
	brass.roughness = 0.3
	mesh.material_override = brass
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh)
	host.add_child(body)
	var basis := port.global_transform.basis
	body.global_position = port.global_position
	body.global_basis = basis
	var out := basis.x.normalized()
	body.linear_velocity = out * randf_range(1.6, 2.6) + Vector3.UP * randf_range(1.2, 2.0) + basis.z * randf_range(0.2, 0.7)
	body.angular_velocity = Vector3(randf_range(-30.0, 30.0), randf_range(-30.0, 30.0), randf_range(-30.0, 30.0))
	var rang := [false]
	body.body_entered.connect(func(_other: Node) -> void:
		if not rang[0]:
			rang[0] = true
			Sfx.play("gun_casing", body.global_position))
	_casings.append(body)
	while _casings.size() > MAX_CASINGS:
		var old: Variant = _casings.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	body.get_tree().create_timer(8.0).timeout.connect(func() -> void:
		if is_instance_valid(body):
			body.queue_free())


## Where a round landed. `kind` is "concrete", "metal", "flesh" or "armour"; `result` comes from Ballistics.trace.
static func impact(host: Node, result: Dictionary, kind: String, dir: Vector3) -> void:
	var point: Vector3 = result.point
	var normal: Vector3 = result.normal
	if normal.length() < 0.5:
		normal = -dir
	normal = normal.normalized()
	var puff := CPUParticles3D.new()
	host.add_child(puff)
	puff.global_position = point + normal * 0.01
	puff.one_shot = true
	puff.explosiveness = 1.0
	puff.emitting = true
	puff.direction = normal
	puff.local_coords = false
	match kind:
		"metal":
			_sparks(puff, normal)
		"flesh":
			_spray(puff, dir, normal)
		"armour":
			_dust(puff, normal, Color(0.2, 0.2, 0.19), 8, 0.35)
		_:
			_dust(puff, normal, Color(0.3, 0.29, 0.27), 16, 0.7)
	puff.get_tree().create_timer(1.4).timeout.connect(puff.queue_free)
	if result.kind == "world":
		_hole(host, point, normal, kind)


static func _dust(puff: CPUParticles3D, normal: Vector3, colour: Color, count: int, life: float) -> void:
	puff.amount = count
	puff.lifetime = life
	puff.spread = 55.0
	puff.initial_velocity_min = 0.5
	puff.initial_velocity_max = 1.9
	puff.gravity = Vector3(0.0, -0.8, 0.0)
	puff.damping_min = 1.5
	puff.damping_max = 3.0
	puff.scale_amount_min = 0.7
	puff.scale_amount_max = 1.6
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	puff.mesh = quad
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	puff.material_override = m
	var fade := Gradient.new()
	fade.set_color(0, Color(colour.r, colour.g, colour.b, 0.55))
	fade.set_color(1, Color(colour.r, colour.g, colour.b, 0.0))
	puff.color_ramp = fade


static func _sparks(puff: CPUParticles3D, _normal: Vector3) -> void:
	puff.amount = 12
	puff.lifetime = 0.4
	puff.spread = 70.0
	puff.initial_velocity_min = 2.0
	puff.initial_velocity_max = 6.0
	puff.gravity = Vector3(0.0, -9.8, 0.0)
	var box := BoxMesh.new()
	box.size = Vector3(0.004, 0.004, 0.018)
	puff.mesh = box
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.72, 0.3)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.2)
	m.emission_energy_multiplier = 3.0
	puff.material_override = m
	puff.particle_flag_align_y = true


static func _spray(puff: CPUParticles3D, dir: Vector3, normal: Vector3) -> void:
	puff.amount = 9
	puff.lifetime = 0.45
	puff.direction = (dir * 0.8 + normal * 0.5).normalized()
	puff.spread = 32.0
	puff.initial_velocity_min = 0.8
	puff.initial_velocity_max = 3.2
	puff.gravity = Vector3(0.0, -7.0, 0.0)
	var sphere := SphereMesh.new()
	sphere.radius = 0.007
	sphere.height = 0.014
	sphere.radial_segments = 6
	sphere.rings = 3
	puff.mesh = sphere
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.02, 0.02)
	m.roughness = 0.2
	puff.material_override = m


## A hole in the wall: a small dark patch with chipped edges that stays (the oldest are removed past MAX_HOLES).
static func _hole(host: Node, point: Vector3, normal: Vector3, kind: String) -> void:
	var decal := Decal.new()
	decal.size = Vector3(0.14, 0.1, 0.14)
	decal.texture_albedo = _hole_image(kind == "metal")
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 30.0
	decal.distance_fade_length = 10.0
	decal.upper_fade = 0.2
	decal.lower_fade = 0.2
	host.add_child(decal)
	var up := normal
	var side := up.cross(Vector3.RIGHT) if absf(up.dot(Vector3.RIGHT)) < 0.9 else up.cross(Vector3.FORWARD)
	side = side.normalized()
	var basis := Basis(side, up, side.cross(up).normalized()).rotated(up, randf() * TAU)
	decal.global_transform = Transform3D(basis, point)
	_holes.append(decal)
	while _holes.size() > MAX_HOLES:
		var old: Variant = _holes.pop_front()
		if is_instance_valid(old):
			old.queue_free()


static func _hole_image(metal: bool) -> ImageTexture:
	if _hole_texture != null and not metal:
		return _hole_texture
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if not metal else 11
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5) / float(size) * 2.0 - Vector2.ONE
			var angle := atan2(p.y, p.x)
			# an uneven edge: the radius wobbles with the angle
			var wobble := 1.0 + 0.28 * sin(angle * 5.0 + 1.0) + 0.2 * sin(angle * 9.0 + 2.0)
			var r := p.length() / wobble
			var colour := Color(0, 0, 0, 0)
			if r < 0.2:
				colour = Color(0.015, 0.015, 0.015, 1.0)
			elif r < 0.5:
				var t := (r - 0.2) / 0.3
				var chip := 0.5 + 0.5 * rng.randf()
				var tone := 0.55 if not metal else 0.25
				colour = Color(tone, tone * 0.97, tone * 0.92, (1.0 - t) * 0.65 * chip)
			image.set_pixel(x, y, colour)
	var texture := ImageTexture.create_from_image(image)
	if not metal:
		_hole_texture = texture
	return texture
