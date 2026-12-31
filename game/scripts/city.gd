class_name City
extends Node3D
## A district of Akraba, the port town south of the container yard: a grid of streets with pavements, shop houses,
## street lamps, power lines and parked cars. Everything is made here from code, the same way every time.
## North is -Z. The yard sits north of the front road; the drive to it starts at `start`.

const ROAD := 10.0  ## width of every street
const STREETS_X: Array[float] = [-90.0, 0.0, 90.0]  ## centre lines of the north-south streets
const STREETS_Z: Array[float] = [37.0, 130.0, 230.0, 320.0]  ## and of the east-west ones
const WEST := -150.0
const EAST := 150.0
const SOUTH := 360.0
const PAINTS: Array[Color] = [Color(0.62, 0.52, 0.34), Color(0.55, 0.24, 0.13), Color(0.66, 0.64, 0.57),
	Color(0.18, 0.34, 0.36), Color(0.56, 0.38, 0.12), Color(0.3, 0.38, 0.22), Color(0.6, 0.4, 0.34), Color(0.25, 0.3, 0.46)]
const SIGNS: Array[String] = ["AKOSUA PROVISIONS", "MOMO AGENT", "CHOP BAR", "BLACK STAR SPARES", "GOD'S TIME VENTURES",
	"PHONE REPAIRS", "COLD STORE", "UNITY BARBERING", "PORT VIEW HOTEL", "AUNTIE EFIA FABRICS", "SEA NEVER DRY",
	"VULCANIZER", "PHARMACY", "PEACE AND LOVE CHEMICALS"]

var start := Vector3(-87.5, 0.6, 250.0)  ## where the car waits, facing north
var destination := Vector3(0.0, 0.0, 29.0)  ## the yard's gate

var _rng := RandomNumberGenerator.new()
var _walls: Array[ShaderMaterial] = []
var _flat := {}


func _ready() -> void:
	_rng.seed = 2031
	for i in PAINTS.size() * 2:
		var colour := PAINTS[i % PAINTS.size()]
		var surface: String = "plaster" if i < PAINTS.size() or i % 3 else "brick"
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/facade.gdshader")
		m.set_shader_parameter("paint", colour)
		m.set_shader_parameter("noise_tex", Materials.noise())
		m.set_shader_parameter("albedo_tex", Materials.texture(surface, "albedo"))
		m.set_shader_parameter("normal_tex", Materials.texture(surface, "normal"))
		m.set_shader_parameter("rough_tex", Materials.texture(surface, "rough"))
		m.set_shader_parameter("tile", float(Materials.info().textures[surface].tile))
		var mean: Array = Materials.info().textures[surface].get("mean", [0.3, 0.3, 0.3])
		m.set_shader_parameter("mean_luminance", maxf(0.2126 * mean[0] + 0.7152 * mean[1] + 0.0722 * mean[2], 0.05))
		_walls.append(m)
	var xs := [WEST, STREETS_X[0], STREETS_X[1], STREETS_X[2], EAST]
	var zs := [STREETS_Z[0], STREETS_Z[1], STREETS_Z[2], STREETS_Z[3], SOUTH]
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var from := Vector2(xs[i] + (ROAD / 2.0 if i > 0 else 0.0), zs[j] + ROAD / 2.0)
			var to := Vector2(xs[i + 1] - (ROAD / 2.0 if i < xs.size() - 2 else 0.0), zs[j + 1] - (ROAD / 2.0 if j < zs.size() - 2 else 0.0))
			_block(Rect2(from, to - from))
	# either side of the yard, up to the front road
	for x: float in [WEST, -85.0, 24.0, 95.0]:
		var to_x: float = {WEST: -95.0, -85.0: -24.0, 24.0: 85.0, 95.0: EAST}[x]
		_block(Rect2(x, -28.0, to_x - x, 60.0))
	_markings()
	_lamps()
	_parked()
	_trees()
	_moon()
	for edge: Array in [[Vector3(WEST - 1.0, 3.0, 170.0), Vector3(2.0, 6.0, 420.0)], [Vector3(EAST + 1.0, 3.0, 170.0), Vector3(2.0, 6.0, 420.0)],
			[Vector3(0.0, 3.0, SOUTH + 1.0), Vector3(310.0, 6.0, 2.0)]]:
		_solid(edge[1], edge[0])


func _plain(colour: Color, rough := 0.85, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := [colour, rough, metal, glow]
	if not _flat.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = rough
		m.metallic = metal
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = colour
			m.emission_energy_multiplier = glow
		_flat[key] = m
	return _flat[key]


func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = at
	body.add_child(shape)
	add_child(body)


func _mesh(mesh: Mesh, at: Vector3, material: Material, yaw := 0.0, far := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation.y = yaw
	if far > 0.0:
		node.visibility_range_end = far
	add_child(node)
	return node


func _cube(size: Vector3, at: Vector3, material: Material, yaw := 0.0, far := 0.0) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(box, at, material, yaw, far)


## A bright tropical moon, so that the town has shape away from the lamps.
func _moon() -> void:
	var moon := DirectionalLight3D.new()
	moon.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(35.0), 0.0)
	moon.light_color = Color(0.55, 0.68, 1.0)
	moon.light_energy = 0.35
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 90.0
	add_child(moon)


## A photo-scanned surface laid over any box by its place in the world.
func _scanned(surface: String, tint: Color, metal := 0.0) -> StandardMaterial3D:
	var key := [surface, tint, metal]
	if not _flat.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = Materials.texture(surface, "albedo")
		m.albedo_color = tint
		m.normal_enabled = true
		m.normal_texture = Materials.texture(surface, "normal")
		m.roughness_texture = Materials.texture(surface, "rough")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.metallic = metal
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / float(Materials.info().textures[surface].tile)
		_flat[key] = m
	return _flat[key]


## An artist-made model from the private library, stood on the ground and scaled to its true height. The public build
## does not have them and leaves the spot empty.
func _model(name: String, at: Vector3, height: float, yaw: float, far := 0.0) -> Node3D:
	var path := "res://assets/city/%s.glb" % name
	if not ResourceLoader.exists(path):
		return null
	var node := (load(path) as PackedScene).instantiate() as Node3D
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var xform := mesh.transform
		var parent := mesh.get_parent() as Node3D
		while parent and parent != node:
			xform = parent.transform * xform
			parent = parent.get_parent() as Node3D
		var one := xform * mesh.get_aabb()
		box = one if first else box.merge(one)
		first = false
		if far > 0.0:
			mesh.visibility_range_end = far
	var scale_to := height / maf_height(box)
	var holder := Node3D.new()
	node.scale *= scale_to
	node.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * scale_to
	holder.add_child(node)
	holder.position = at
	holder.rotation.y = yaw
	add_child(holder)
	return holder


func maf_height(box: AABB) -> float:
	return maxf(box.size.y, 0.01)


## Palms along the pavements and wooden poles down the side streets.
func _trees() -> void:
	for x in STREETS_X:
		var z := 66.0
		while z < SOUTH - 10.0:
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			var tall := _rng.randf() < 0.6
			var at := Vector3(x + side * (ROAD / 2.0 + 1.7), 0.14, z)
			var off_cross := true
			for street_z in STREETS_Z:
				off_cross = off_cross and absf(z - street_z) > ROAD
			if off_cross and _model("palm_tall" if tall else "palm_bushy", at,
					_rng.randf_range(7.5, 10.0) if tall else _rng.randf_range(4.0, 5.5), _rng.randf() * TAU, 220.0):
				_solid(Vector3(0.4, 4.0, 0.4), at + Vector3.UP * 2.0)
			z += _rng.randf_range(17.0, 30.0)
	for street_z in STREETS_Z:
		var x := WEST + 14.0
		while x < EAST - 8.0:
			var at := Vector3(x, 0.14, street_z - ROAD / 2.0 - 0.8)
			if absf(x) > ROAD and absf(absf(x) - 90.0) > ROAD:
				_model("power_pole", at, 9.0, PI / 2.0, 250.0)
			x += 32.0


## One block: a raised pavement with a row of buildings along each of its sides.
func _block(rect: Rect2) -> void:
	var centre := rect.get_center()
	_cube(Vector3(rect.size.x, 0.14, rect.size.y), Vector3(centre.x, 0.07, centre.y), _scanned("concrete", Color(0.55, 0.5, 0.45)))
	_solid(Vector3(rect.size.x, 0.14, rect.size.y), Vector3(centre.x, 0.07, centre.y))
	var inner := rect.grow(-3.0)  # the pavement left in front of the buildings
	for side in 4:
		var horizontal := side < 2
		var length := inner.size.x if horizontal else inner.size.y - 20.0
		var along := 0.0
		while along < length - 6.0:
			var wide := minf(_rng.randf_range(7.0, 14.0), length - along)
			var deep := 9.0
			var floors := _rng.randi_range(1, 3) + (1 if _rng.randf() < 0.12 else 0)
			var tall := floors * 3.1 + 0.3
			var mid: float = (inner.position.x if horizontal else inner.position.y + 10.0) + along + wide / 2.0
			var at := Vector2.ZERO
			match side:
				0: at = Vector2(mid, inner.position.y + deep / 2.0)
				1: at = Vector2(mid, inner.end.y - deep / 2.0)
				2: at = Vector2(inner.position.x + deep / 2.0, mid)
				3: at = Vector2(inner.end.x - deep / 2.0, mid)
			var size := Vector3(wide - 0.4, tall, deep) if horizontal else Vector3(deep, tall, wide - 0.4)
			_building(Vector3(at.x, 0.0, at.y), size, side, floors)
			along += wide + (_rng.randf_range(1.0, 3.0) if _rng.randf() < 0.2 else 0.0)


func _building(at: Vector3, size: Vector3, side: int, floors: int) -> void:
	_cube(size, at + Vector3(0.0, size.y / 2.0, 0.0), _walls[_rng.randi() % _walls.size()])
	_solid(size, at + Vector3(0.0, size.y / 2.0, 0.0))
	var out: Vector3 = [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)][side]
	var depth := size.z if side < 2 else size.x
	var width := size.x if side < 2 else size.z
	var yaw := atan2(out.x, out.z)
	var front := at + out * depth / 2.0
	# the roof: rusting corrugated sheets on a low pitch, or a flat one with a water tank
	var rust := _scanned("rusty" if _rng.randf() < 0.6 else "cladding", Color(0.75, 0.72, 0.7), 0.35)
	if floors <= 2 and _rng.randf() < 0.65:
		var roof := PrismMesh.new()
		roof.size = Vector3(depth + 0.8, 1.3, width + 0.5)
		_mesh(roof, at + Vector3(0.0, size.y + 0.65, 0.0), rust, yaw + PI / 2.0)
	else:
		_cube(Vector3(size.x + 0.3, 0.25, size.z + 0.3), at + Vector3(0.0, size.y + 0.12, 0.0), _plain(Color(0.25, 0.23, 0.2)))
		if _rng.randf() < 0.7:
			var tank := CylinderMesh.new()
			tank.top_radius = 0.65
			tank.bottom_radius = 0.75
			tank.height = 1.4
			_mesh(tank, at + Vector3(_rng.randf_range(-2.0, 2.0), size.y + 0.95, 0.0), _plain(Color(0.015, 0.015, 0.018), 0.4), 0.0, 180.0)
	# a shop: awning, painted sign board
	if _rng.randf() < 0.55:
		var awning := _cube(Vector3(width * 0.8, 0.07, 1.5), front + out * 0.7 + Vector3(0.0, 2.75, 0.0), rust, yaw, 160.0)
		awning.rotate_object_local(Vector3.RIGHT, 0.18)
		var colour: Color = [Color(0.75, 0.6, 0.08), Color(0.05, 0.25, 0.55), Color(0.55, 0.04, 0.03), Color(0.03, 0.3, 0.12), Color(0.8, 0.8, 0.76)][_rng.randi() % 5]
		var board := Vector3(minf(width * 0.75, 6.0), 0.6, 0.08)
		_cube(board, front + out * 0.06 + Vector3(0.0, 3.2, 0.0), _plain(colour, 0.6), yaw, 140.0)
		var text := Label3D.new()
		text.text = SIGNS[_rng.randi() % SIGNS.size()]
		text.font_size = 96
		text.pixel_size = minf(0.004, board.x / maf(text.text.length()))
		text.modulate = Color(0.05, 0.05, 0.05) if colour.get_luminance() > 0.4 else Color(0.95, 0.93, 0.85)
		text.outline_size = 0
		text.shaded = true
		text.position = front + out * 0.12 + Vector3(0.0, 3.2, 0.0)
		text.rotation.y = yaw
		text.visibility_range_end = 70.0
		add_child(text)
		if _rng.randf() < 0.22:  # an open shop spills its light on the pavement
			var spill := OmniLight3D.new()
			spill.position = front + out * 1.1 + Vector3(0.0, 2.4, 0.0)
			spill.omni_range = 9.0
			spill.light_energy = 2.6
			spill.light_color = [Color(0.8, 0.9, 1.0), Color(1.0, 0.75, 0.45)][_rng.randi() % 2]
			spill.distance_fade_enabled = true
			spill.distance_fade_begin = 55.0
			spill.distance_fade_length = 20.0
			add_child(spill)
		if _rng.randf() < 0.3:  # a bare tube over the door
			_cube(Vector3(1.2, 0.06, 0.06), front + out * 0.14 + Vector3(0.0, 2.6, 0.0), _plain(Color(0.75, 0.9, 1.0), 0.5, 0.0, 3.0), yaw, 120.0)
	# upper floors: a balcony walk with a rail
	if floors >= 2 and _rng.randf() < 0.45:
		_cube(Vector3(width * 0.94, 0.14, 1.1), front + out * 0.55 + Vector3(0.0, 3.1, 0.0), _plain(Color(0.35, 0.33, 0.3)), yaw)
		_cube(Vector3(width * 0.94, 0.05, 0.05), front + out * 1.07 + Vector3(0.0, 4.1, 0.0), _plain(Color(0.04, 0.04, 0.04), 0.4, 0.6), yaw, 110.0)
		var across := out.cross(Vector3.UP)
		for k in int(width * 0.94 / 0.5):
			_cube(Vector3(0.03, 0.95, 0.03), front + out * 1.07 + across * (k * 0.5 - width * 0.45) + Vector3(0.0, 3.65, 0.0),
				_plain(Color(0.04, 0.04, 0.04), 0.4, 0.6), yaw, 60.0)
	for k in _rng.randi_range(0, 2):  # air conditioners
		var across2 := out.cross(Vector3.UP)
		_cube(Vector3(0.8, 0.5, 0.3), front + out * 0.16 + across2 * _rng.randf_range(-width / 3.0, width / 3.0)
			+ Vector3(0.0, 2.45 + 3.1 * _rng.randi_range(0, floors - 1), 0.0), _plain(Color(0.55, 0.55, 0.52), 0.5), yaw, 70.0)


func maf(letters: int) -> float:
	return letters * 58.0  # font units a sign of this many letters needs


## Faded paint down the middle of every street.
func _markings() -> void:
	var paint := _plain(Color(0.45, 0.33, 0.05), 0.7)
	for x in STREETS_X:
		var z := 46.0
		while z < SOUTH - 6.0:
			_cube(Vector3(0.14, 0.008, 2.4), Vector3(x, 0.005, z), paint, 0.0, 130.0)
			z += 6.0
	for street_z in STREETS_Z:
		var x := WEST + 4.0
		while x < EAST - 4.0:
			_cube(Vector3(2.4, 0.008, 0.14), Vector3(x, 0.005, street_z), paint, 0.0, 130.0)
			x += 6.0


func _lamps() -> void:
	var metal := _plain(Color(0.09, 0.09, 0.09), 0.5, 0.6)
	var glow := _plain(Color(1.0, 0.66, 0.3), 0.5, 0.0, 6.0)
	for x in STREETS_X:
		var z := 52.0
		var side := 1.0
		while z < SOUTH - 8.0:
			var at := Vector3(x + side * (ROAD / 2.0 + 0.5), 0.0, z)
			_cube(Vector3(0.16, 6.4, 0.16), at + Vector3(0.0, 3.2, 0.0), metal)
			_solid(Vector3(0.16, 6.4, 0.16), at + Vector3(0.0, 3.2, 0.0))
			_cube(Vector3(1.8, 0.09, 0.09), at + Vector3(-side * 0.9, 6.35, 0.0), metal, 0.0, 120.0)
			_cube(Vector3(0.5, 0.12, 0.24), at + Vector3(-side * 1.75, 6.28, 0.0), glow)
			var light := SpotLight3D.new()
			light.position = at + Vector3(-side * 1.75, 6.15, 0.0)
			light.rotation.x = -PI / 2.0
			light.spot_angle = 74.0
			light.spot_range = 17.0
			light.light_color = Color(1.0, 0.64, 0.3)
			light.light_energy = 22.0
			light.distance_fade_enabled = true
			light.distance_fade_begin = 70.0
			light.distance_fade_length = 25.0
			add_child(light)
			# wires from pole to pole
			if z + 26.0 < SOUTH - 8.0:
				for k in 2:
					_wire(at + Vector3(0.0, 6.2 - k * 0.45, 0.0), Vector3(x - side * (ROAD / 2.0 + 0.5), 6.2 - k * 0.45, z + 26.0))
			z += 26.0
			side = -side


func _wire(from: Vector3, to: Vector3) -> void:
	var points := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		var p := from.lerp(to, t) + Vector3.DOWN * 1.4 * t * (1.0 - t)
		points.append(p)
		if i > 0 and i < 12:
			points.append(p)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	_mesh(mesh, Vector3.ZERO, Materials.named("cable"), 0.0, 90.0)


## Cars left along the kerbs.
func _parked() -> void:
	for spot: Array in [[-87.0, 90.0, 0.0], [-93.0, 175.0, PI], [-93.0, 290.0, PI], [-60.0, 227.0, PI / 2.0], [-25.0, 233.0, -PI / 2.0],
			[3.0, 180.0, 0.0], [-3.0, 95.0, PI], [3.0, 64.0, 0.0], [40.0, 127.0, PI / 2.0], [93.0, 160.0, 0.0]]:
		var colour: Color = [Color(0.5, 0.5, 0.52), Color(0.04, 0.09, 0.2), Color(0.3, 0.02, 0.02), Color(0.7, 0.7, 0.68), Color(0.03, 0.03, 0.035)][_rng.randi() % 5]
		var body: Node3D
		if ResourceLoader.exists(CarBody.MODEL):
			body = (load(CarBody.MODEL) as PackedScene).instantiate() as Node3D
			_repaint(body, colour)
		else:
			body = CarBody.make(colour, true)
		body.position = Vector3(spot[0], 0.0, spot[1])
		body.rotation.y = spot[2]
		add_child(body)
		_solid(Vector3(1.85, 1.3, 4.4), body.position + Vector3(0.0, 0.75, 0.0))
		get_child(get_child_count() - 1).rotation.y = spot[2]


## Another colour for a copy of the artist-made car: only its body paint ("main_paint" in the model).
func _repaint(body: Node3D, colour: Color) -> void:
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if material and material.resource_name.begins_with("main_paint"):
				var painted := material.duplicate() as BaseMaterial3D
				painted.albedo_color = colour
				mesh.set_surface_override_material(i, painted)
