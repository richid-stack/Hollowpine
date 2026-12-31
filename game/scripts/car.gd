class_name Car
extends VehicleBody3D
## The man's car: real wheels on springs (the physics engine does the suspension and grip), headlights and brake
## lights. It does what `throttle`, `steer` and `handbrake` say; the Trip node feeds them from the controls.

const POWER := 3600.0
const BRAKE := 45.0
const TOP_SPEED := 27.0  ## metres a second, about 100 km/h

var throttle := 0.0  ## -1 (brake, then reverse) to 1
var steer := 0.0  ## -1 right to 1 left
var handbrake := false

var _lamps: Array[SpotLight3D] = []


func _ready() -> void:
	mass = 1300.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.28, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 0.8, 4.4)
	shape.shape = box
	shape.position = Vector3(0.0, 0.85, 0.0)
	add_child(shape)
	var model: Node3D = null
	if ResourceLoader.exists(CarBody.MODEL):
		model = (load(CarBody.MODEL) as PackedScene).instantiate() as Node3D
		add_child(model)
	else:
		add_child(CarBody.make(Color(0.055, 0.065, 0.075), false))
	for x: float in [-0.8, 0.8]:
		for z: float in [-1.38, 1.38]:
			var radius := 0.34
			var hub := Vector3(x, radius, z)
			var visual: Node3D = null
			if model:
				visual = model.find_child("wheel_" + ("f" if z > 0.0 else "r") + ("l" if x > 0.0 else "r"), true, false) as Node3D
			if visual:
				hub = visual.position
				radius = hub.y
				visual.get_parent().remove_child(visual)
				visual.owner = null
				visual.position = Vector3.ZERO
			else:
				visual = CarBody.wheel()
			var w := VehicleWheel3D.new()
			w.position = hub + Vector3(0.0, 0.18, 0.0)
			w.wheel_radius = radius
			w.wheel_rest_length = 0.18
			w.suspension_travel = 0.18
			w.suspension_stiffness = 42.0
			w.suspension_max_force = 20000.0
			w.damping_compression = 3.2
			w.damping_relaxation = 4.2
			w.wheel_friction_slip = 2.6 if z > 0.0 else 2.4
			w.wheel_roll_influence = 0.15
			w.use_as_steering = z > 0.0
			w.use_as_traction = true
			w.add_child(visual)
			add_child(w)
	for x: float in [-0.6, 0.6]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(x, 0.74, 2.4)
		lamp.rotation = Vector3(-0.07, PI, 0.0)
		lamp.spot_range = 45.0
		lamp.spot_angle = 30.0
		lamp.light_color = Color(1.0, 0.93, 0.8)
		lamp.light_energy = 16.0
		lamp.shadow_enabled = x < 0.0
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)


func set_lamps(on: bool) -> void:
	for lamp in _lamps:
		lamp.visible = on


## Metres a second along the way the car faces (negative when reversing).
func forward_speed() -> float:
	return linear_velocity.dot(global_transform.basis.z)


func _physics_process(delta: float) -> void:
	var speed := forward_speed()
	var drive := 0.0
	var stop := 0.0
	if throttle > 0.05:
		if speed < -1.0:
			stop = BRAKE * throttle
		else:
			drive = POWER * throttle * clampf(1.0 - speed / TOP_SPEED, 0.0, 1.0)
	elif throttle < -0.05:
		if speed > 1.0:
			stop = BRAKE * -throttle
		else:
			drive = POWER * 0.5 * throttle * clampf(1.0 + speed / 7.0, 0.0, 1.0)
	else:
		stop = 4.0 if absf(speed) > 0.6 else BRAKE
	if handbrake:
		stop = BRAKE * 1.3
		drive = 0.0
	engine_force = drive
	brake = stop * delta * 60.0 * 0.7
	# less lock at speed, and the wheel is turned by hand, not snapped
	var lock := lerpf(0.6, 0.16, clampf(absf(speed) / 22.0, 0.0, 1.0))
	steering = move_toward(steering, steer * lock, delta * 1.8)
