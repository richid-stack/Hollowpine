@tool
class_name Materials
## Builds each surface material once and hands it out by the name used in the models.

const FOLDER := "res://assets/surfaces/"

static var _info: Dictionary = {}
static var _cache: Dictionary = {}


static func info() -> Dictionary:
	if _info.is_empty():
		_info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/surfaces.json"))
	return _info


static func texture(surface: String, kind: String) -> Texture2D:
	return load(FOLDER + "%s_%s.jpg" % [surface, kind])


static func noise() -> Texture2D:
	return load(FOLDER + "noise.png")


static func named(label: String) -> Material:
	if not _cache.has(label):
		_cache[label] = _build(label)
	return _cache[label]


static func ground() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	for surface: String in ["asphalt", "concrete"]:
		for kind: String in ["albedo", "normal", "rough"]:
			m.set_shader_parameter(surface + "_" + kind, texture(surface, kind))
		m.set_shader_parameter(surface + "_tile", info().textures[surface].tile)
	m.set_shader_parameter("noise_tex", noise())
	return m


static func _scanned(surface: String, tint := Color.WHITE, rough := 1.0, metal := 0.0, finer := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture(surface, "albedo")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = texture(surface, "normal")
	m.roughness_texture = texture(surface, "rough")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = rough
	m.metallic = metal
	var s: float = finer / info().textures[surface].tile
	m.uv1_scale = Vector3(s, s, s)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _painted(tint: Color, instance_weight: float, wear: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/painted.gdshader")
	for kind: String in ["albedo", "normal", "rough"]:
		m.set_shader_parameter("paint_" + kind, texture("paint", kind))
	m.set_shader_parameter("rust_albedo", texture("rust", "albedo"))
	m.set_shader_parameter("rust_normal", texture("rust", "normal"))
	m.set_shader_parameter("noise_tex", noise())
	m.set_shader_parameter("paint_tile", info().textures.paint.tile)
	m.set_shader_parameter("rust_tile", info().textures.rust.tile)
	var mean: Array = info().textures.paint.mean
	m.set_shader_parameter("mean_luminance", 0.2126 * mean[0] + 0.7152 * mean[1] + 0.0722 * mean[2])
	m.set_shader_parameter("material_tint", tint)
	m.set_shader_parameter("instance_weight", instance_weight)
	m.set_shader_parameter("wear", wear)
	return m


static func _plain(colour: Color, rough: float, metal := 0.0, grime := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = rough
	m.metallic = metal
	if grime > 0.0:
		# Break up the flat finish with the noise map, projected from three sides.
		m.roughness_texture = noise()
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.roughness = clampf(rough * (1.0 + grime), 0.0, 1.0)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.9
	return m


static func _glow(colour: Color, energy: float) -> StandardMaterial3D:
	var m := _plain(colour.darkened(0.6), 0.25)
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	return m


static func _build(label: String) -> Material:
	# the far town at night: the same walls, but little but moonlight and haze reaches them, so they are dark and the
	# lit windows stand out (a wall name with "_n" after it)
	if label.begins_with("town_") and label.ends_with("_n"):
		var wall: StandardMaterial3D = _build(label.trim_suffix("_n")).duplicate()
		wall.albedo_color = wall.albedo_color * Color(0.34, 0.38, 0.5)
		return wall
	match label:
		"brick":
			return _scanned("brick", Color(0.9, 0.84, 0.8))
		"concrete":
			return _scanned("concrete", Color(0.92, 0.9, 0.88))
		"plaster":
			return _scanned("plaster")
		"cladding":
			return _scanned("cladding", Color(0.72, 0.76, 0.8), 0.9, 0.35)
		"rusty":
			return _scanned("rusty", Color(0.8, 0.76, 0.74), 0.95, 0.3)
		"rust":
			return _scanned("rust", Color(0.8, 0.76, 0.72), 1.0, 0.3)
		"wood":
			return _scanned("wood", Color(1.05, 1.0, 0.95))
		"shutter":
			return _scanned("shutter", Color(1.15, 1.15, 1.15), 0.85, 0.3)
		"paint":
			return _painted(Color.WHITE, 1.0, 0.42)
		"yellow":
			return _painted(Color(0.78, 0.5, 0.03), 0.0, 0.36)
		"steel":
			return _plain(Color(0.3, 0.31, 0.32), 0.45, 0.85, 0.5)
		"dark":
			return _plain(Color(0.028, 0.028, 0.03), 0.5, 0.35, 0.5)
		"rubber":
			return _plain(Color(0.011, 0.011, 0.012), 0.82, 0.0, 0.2)
		"cable":  # overhead wires: matte black, and haze may not brighten them (a wire thinner than a pixel would flicker)
			var wire := _plain(Color(0.008, 0.008, 0.01), 0.9)
			wire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			wire.disable_fog = true
			return wire
		"glass":
			return _plain(Color(0.015, 0.02, 0.028), 0.06, 0.55)
		"glass_lit":
			return _glow(Color(1.0, 0.62, 0.25), 1.6)
		"glass_lit_cool":  # a television or a tube light
			return _glow(Color(0.62, 0.78, 1.0), 1.3)
		"glass_lit_dim":  # a lamp behind a curtain
			return _glow(Color(1.0, 0.5, 0.18), 0.7)
		"lamp":
			return _glow(Color(1.0, 0.76, 0.45), 7.0)
		"lamp_cold":  # LED floodlights
			return _glow(Color(0.82, 0.9, 1.0), 9.0)
		"grass":
			var m := _plain(Color(0.085, 0.105, 0.032), 0.9)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.backlight_enabled = true
			m.backlight = Color(0.22, 0.24, 0.06)
			return m
		"far":
			return _plain(Color(0.045, 0.046, 0.055), 0.9)
		"grit":  # loose stones and broken concrete on the ground
			return _scanned("concrete", Color(0.42, 0.37, 0.32))
		# Distant buildings: worn concrete as stucco (the plaster scan repeats like wallpaper at this size).
		"town_cream":
			return _scanned("concrete", Color(1.0, 0.93, 0.8), 1.0, 0.0, 1.5)
		"town_ochre":
			return _scanned("concrete", Color(0.96, 0.76, 0.58), 1.0, 0.0, 1.5)
		"town_grey":
			return _scanned("concrete", Color(0.8, 0.8, 0.82), 1.0, 0.0, 1.5)
		"town_blue":
			return _scanned("concrete", Color(0.7, 0.8, 0.86), 1.0, 0.0, 1.5)
		"town_brick":
			return _scanned("brick", Color(0.78, 0.66, 0.6), 1.0, 0.0, 1.6)
		"town_trim":
			return _plain(Color(0.3, 0.28, 0.25), 0.8)
		"town_glass":
			return _plain(Color(0.03, 0.04, 0.055), 0.07, 0.65)
	push_warning("no material called " + label)
	return _plain(Color(0.5, 0.0, 0.5), 0.8)
