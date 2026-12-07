class_name Torch
extends SpotLight3D
## A hand torch (or the light on the rail of the pistol). It is a real light with a soft-edged beam: it throws shadows
## and shows in the night fog. While the gun is up it sits on the gun and points where the gun points; otherwise it is
## held at the chest and points where the camera looks. AimPose puts it in place each frame; the man who carries it
## switches it on and off.

## Shadows from the beam are the costly part: Main turns them off at the lowest graphics level.
static var shadows := true

var on := false:
	set(value):
		on = value
		visible = value
		_lens_glow()
var lens: MeshInstance3D  ## the glass of the light on the gun, which glows while the torch is on


func _ready() -> void:
	var spec: Dictionary = Gear.table().torch
	spot_range = float(spec.range)
	spot_angle = float(spec.angle)
	light_energy = float(spec.energy)
	spot_attenuation = 0.9
	light_color = Color(1.0, 0.95, 0.86)
	light_volumetric_fog_energy = 1.6
	light_specular = 1.0
	shadow_enabled = shadows
	shadow_bias = 0.03
	light_projector = _beam()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placed every frame, in the skeleton's space
	visible = on


## The pattern of the beam: bright in the middle with a soft rim, so the circle on a wall has an edge and a hot spot.
static func _beam() -> Texture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1), Color(0.82, 0.82, 0.8), Color(0.28, 0.28, 0.28), Color(0, 0, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256
	return texture


func _lens_glow() -> void:
	if lens != null and lens.material_override is StandardMaterial3D:
		(lens.material_override as StandardMaterial3D).emission_energy_multiplier = 6.0 if on else 0.0
