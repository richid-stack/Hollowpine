class_name Atmosphere
extends Node3D
## Sky, sun, bounced light, haze and the film-like finishing of the picture.

const SUN_BEARING := deg_to_rad(-112.0)  ## where the sun stands: 0 is north (-Z), positive is east
const LOWEST_SUN := deg_to_rad(17.0)  ## a sunset sun lower than this would leave the yard in shadow
const SKY_BRIGHTNESS := 0.62  ## average brightness the sky is scaled to

var environment := Environment.new()
var sun := DirectionalLight3D.new()  ## at night this is the moon
## True builds the night: a maths-made sky, a faint moon and dense haze for the lamps' beams. Set before adding.
var night := false


func _ready() -> void:
	var data: Dictionary = Materials.info().sky
	if night:
		_build_night_sky()
		_build_moon()
		_build_effects()
		_night_effects()
	else:
		_build_sky(data)
		_build_light(data)
		_build_effects()
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


func _build_sky(data: Dictionary) -> void:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/sky.gdshader")
	material.set_shader_parameter("panorama", load("res://assets/surfaces/sky.hdr"))
	material.set_shader_parameter("yaw", SUN_BEARING - float(data.sun_azimuth))
	material.set_shader_parameter("energy", SKY_BRIGHTNESS / maxf(float(data.mean_luminance), 0.02))
	var sky := Sky.new()
	sky.sky_material = material
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


func _build_light(data: Dictionary) -> void:
	var up := maxf(float(data.sun_elevation), LOWEST_SUN)
	var toward := Vector3(sin(SUN_BEARING) * cos(up), sin(up), -cos(SUN_BEARING) * cos(up))
	var tint: Array = data.sun_colour
	sun.light_color = Color(1.0, 0.78, 0.56).lerp(Color(tint[0], tint[1], tint[2]).linear_to_srgb(), 0.35)
	sun.light_energy = 3.4
	sun.light_angular_distance = 0.6
	sun.light_volumetric_fog_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 80.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.1
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	sun.look_at_from_position(toward * 20.0, Vector3.ZERO)


const MOON_BEARING := deg_to_rad(-38.0)  ## the moon stands to the north-west
const MOON_HEIGHT := deg_to_rad(41.0)


func _build_night_sky() -> void:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/night_sky.gdshader")
	var toward := _moon_direction()
	material.set_shader_parameter("moon_direction", toward)
	var sky := Sky.new()
	sky.sky_material = material
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.15
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


func _moon_direction() -> Vector3:
	return Vector3(sin(MOON_BEARING) * cos(MOON_HEIGHT), sin(MOON_HEIGHT), -cos(MOON_BEARING) * cos(MOON_HEIGHT))


func _build_moon() -> void:
	sun.light_color = Color(0.62, 0.74, 1.0)
	sun.light_energy = 0.45
	sun.light_angular_distance = 0.9
	sun.light_volumetric_fog_energy = 0.5
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 80.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.4
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	sun.look_at_from_position(_moon_direction() * 20.0, Vector3.ZERO)


## Night: darker, cooler, with plenty of haze so that lamps show their beams.
func _night_effects() -> void:
	var e := environment
	e.tonemap_exposure = 1.42
	e.fog_light_color = Color(0.1, 0.13, 0.2)
	e.fog_light_energy = 1.0
	e.fog_density = 0.0024
	e.fog_aerial_perspective = 0.4
	e.fog_sun_scatter = 0.0
	e.volumetric_fog_density = 0.012
	e.volumetric_fog_length = 36.0
	e.volumetric_fog_albedo = Color(0.58, 0.66, 0.8)
	e.volumetric_fog_anisotropy = 0.7
	e.volumetric_fog_gi_inject = 1.0
	e.glow_intensity = 0.8
	e.glow_hdr_threshold = 0.85
	e.glow_bloom = 0.03
	e.adjustment_saturation = 0.98


func _build_effects() -> void:
	var e := environment
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.12
	e.ssao_radius = 0.9
	e.ssao_intensity = 2.4
	e.ssao_power = 1.5
	e.ssil_radius = 4.0
	e.ssil_intensity = 0.8
	e.ssr_max_steps = 64
	e.ssr_fade_in = 0.1
	e.ssr_fade_out = 2.0
	e.ssr_depth_tolerance = 0.35
	e.sdfgi_cascades = 4
	e.sdfgi_min_cell_size = 0.16
	e.sdfgi_use_occlusion = true
	e.sdfgi_bounce_feedback = 0.45
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_strength = 0.95
	e.glow_bloom = 0.015
	e.glow_hdr_threshold = 1.15
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.fog_enabled = true
	e.fog_light_color = Color(0.6, 0.47, 0.42)
	e.fog_light_energy = 0.85
	e.fog_density = 0.0015
	e.fog_aerial_perspective = 0.55
	e.fog_sky_affect = 0.0
	e.fog_sun_scatter = 0.08
	e.volumetric_fog_density = 0.004
	e.volumetric_fog_albedo = Color(0.86, 0.8, 0.74)
	e.volumetric_fog_anisotropy = 0.62
	e.volumetric_fog_length = 70.0
	e.volumetric_fog_gi_inject = 0.7
	e.volumetric_fog_sky_affect = 0.0
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.07
	e.adjustment_saturation = 1.04


## "high" turns everything on; "low" is for weak graphics chips; "lowest" is for integrated chips that "low" is still too heavy for:
## it also draws at half size, drops the glow and keeps one cheap shadow (the distance haze stays: it costs little and
## without it the far buildings look painted on).
func apply_quality(level: String, viewport: Viewport) -> void:
	var high := level == "high"
	var lowest := level == "lowest"
	var low := level == "low" or lowest
	environment.ssao_enabled = not low
	environment.ssil_enabled = high
	environment.ssr_enabled = not low
	environment.sdfgi_enabled = not low
	environment.volumetric_fog_enabled = not low
	environment.glow_enabled = not lowest
	viewport.msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if low else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 0.5 if lowest else (0.75 if low else 1.0)
	sun.directional_shadow_mode = (DirectionalLight3D.SHADOW_ORTHOGONAL if lowest
			else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	sun.directional_shadow_max_distance = 30.0 if lowest else 80.0
	RenderingServer.directional_shadow_atlas_set_size(4096 if high else (1024 if lowest else 2048), true)
	_lamp_shadows.call_deferred(not lowest)  # the yard's lamps may not exist yet


func _lamp_shadows(on: bool) -> void:
	for lamp: Node in get_tree().root.find_children("*", "SpotLight3D", true, false):
		if not lamp.has_meta("shadows"):
			lamp.set_meta("shadows", (lamp as SpotLight3D).shadow_enabled)
		(lamp as SpotLight3D).shadow_enabled = bool(lamp.get_meta("shadows")) and on
