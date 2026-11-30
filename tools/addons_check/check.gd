# Makes each add-on do a small real job and reports PASS or FAIL.
extends Node3D

const TESTS := ["limboai", "dialogue_manager", "phantom_camera", "road_generator",
	"vehicle_physics", "sky3d", "proton_scatter", "nexus_resonance", "debug_menu"]


func _ready() -> void:
	var failed: Array[String] = []
	for test in TESTS:
		var stage := Node3D.new()
		stage.name = test
		add_child(stage)
		# A script error inside a test makes it return something other than true.
		var result = await call("test_" + test, stage)
		var ok: bool = typeof(result) == TYPE_BOOL and result
		print("ADDON %s %s" % ["PASS" if ok else "FAIL", test])
		if not ok:
			failed.append(test)
		stage.queue_free()
		await get_tree().process_frame
	print("ADDON SUMMARY %d of %d passed" % [TESTS.size() - failed.size(), TESTS.size()])
	get_tree().quit(1 if failed.size() > 0 else 0)


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


# Enemy behaviour: a two-step behaviour tree runs and then succeeds.
func test_limboai(stage: Node3D) -> bool:
	var sequence = ClassDB.instantiate("BTSequence")
	var wait = ClassDB.instantiate("BTWaitTicks")
	wait.num_ticks = 2
	sequence.add_child(wait)
	var tree = ClassDB.instantiate("BehaviorTree")
	tree.set_root_task(sequence)
	var instance = tree.instantiate(stage, ClassDB.instantiate("Blackboard"), stage, stage)
	var seen := []
	for i in 6:
		seen.append(instance.update(0.016))
		if seen.back() == 3:
			break
	print("  statuses ", seen, " (1 running, 3 success)")
	return seen.front() == 1 and seen.back() == 3


# Dialogue: compile a written script and read back its first line.
func test_dialogue_manager(_stage: Node3D) -> bool:
	var manager := get_node("/root/DialogueManager")
	var script_resource = manager.create_resource_from_text("~ start\nAma: The case is closed.\n=> END")
	var line = await manager.get_next_dialogue_line(script_resource, "start")
	print("  ", line.character, ": ", line.text)
	return line.character == "Ama" and line.text == "The case is closed."


# Camera: follows a character at a set offset.
func test_phantom_camera(stage: Node3D) -> bool:
	var target := Node3D.new()
	stage.add_child(target)
	target.position = Vector3(5, 0, -3)
	var camera := Camera3D.new()
	camera.add_child(load("res://addons/phantom_camera/scripts/phantom_camera_host/phantom_camera_host.gd").new())
	stage.add_child(camera)
	var rig = load("res://addons/phantom_camera/scripts/phantom_camera/phantom_camera_3d.gd").new()
	rig.follow_mode = 2
	rig.follow_target = target
	rig.follow_offset = Vector3(0, 2, 4)
	stage.add_child(rig)
	await frames(20)
	await physics(5)
	print("  camera at ", camera.global_position)
	return camera.global_position.distance_to(Vector3(5, 2, 1)) < 0.05


# Roads: two connected points produce road geometry.
func test_road_generator(stage: Node3D) -> bool:
	var manager = load("res://addons/road-generator/nodes/road_manager.gd").new()
	stage.add_child(manager)
	var container = load("res://addons/road-generator/nodes/road_container.gd").new()
	manager.add_child(container)
	var point_script = load("res://addons/road-generator/nodes/road_point.gd")
	var first = point_script.new()
	var second = point_script.new()
	container.add_child(first)
	container.add_child(second)
	second.position = Vector3(0, 0, 40)
	await frames(3)
	var joined: bool = first.connect_roadpoint(0, second, 1)
	container.rebuild_segments(true)
	await frames(5)
	var vertices := 0
	for mesh_node in container.find_children("*", "MeshInstance3D", true, false):
		if mesh_node.mesh:
			for surface in mesh_node.mesh.get_surface_count():
				vertices += mesh_node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX].size()
	print("  connected ", joined, ", road vertices ", vertices)
	return joined and vertices > 0


# Driving: a car settles on the ground, then moves under throttle.
func test_vehicle_physics(stage: Node3D) -> bool:
	var ground := StaticBody3D.new()
	ground.add_to_group("Road")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(400, 1, 400)
	ground.add_child(shape)
	ground.position.y = -0.5
	stage.add_child(ground)
	var car = load("res://addons/gevp/scenes/arcade_car.tscn").instantiate()
	car.position.y = 0.8
	stage.add_child(car)
	await physics(120)
	var start: Vector3 = car.global_position
	for i in 240:
		car.throttle_input = 1.0
		await get_tree().physics_frame
	var moved: float = car.global_position.distance_to(start)
	print("  drove %.1f m in 4 s" % moved)
	return moved > 3.0 and car.global_position.y > -0.5


# Sky: builds its sun, moon and sky dome.
func test_sky3d(stage: Node3D) -> bool:
	var sky = load("res://addons/sky_3d/src/Sky3D.gd").new()
	stage.add_child(sky)
	await frames(10)
	var parts: Array = sky.get_children().map(func(n): return String(n.name))
	print("  parts ", parts)
	return sky.environment != null and parts.size() >= 3


# Scattering: copies one object many times inside a box.
func test_proton_scatter(stage: Node3D) -> bool:
	var folder := "res://addons/proton_scatter/src/"
	var original := MeshInstance3D.new()
	original.name = "Rock"
	original.mesh = BoxMesh.new()
	stage.add_child(original)
	var scatter = load(folder + "scatter.gd").new()
	var create = load(folder + "modifiers/create_inside_random.gd").new()
	create.amount = 50
	var steps = load(folder + "stack/modifier_stack.gd").new()
	steps.add(create)
	scatter.modifier_stack = steps
	var item = load(folder + "scatter_item.gd").new()
	item.source = 0
	item.path = NodePath("../../Rock")
	var area = load(folder + "scatter_shape.gd").new()
	area.shape = load(folder + "shapes/box_shape.gd").new()
	area.shape.size = Vector3(20, 1, 20)
	scatter.add_child(item)
	scatter.add_child(area)
	stage.add_child(scatter)
	scatter.full_rebuild()
	var count := 0
	for attempt in 300:
		await get_tree().process_frame
		count = 0
		for node in scatter.find_children("*", "MultiMeshInstance3D", true, false):
			if node.multimesh:
				count += node.multimesh.instance_count
		if count == 50:
			break
	print("  scattered objects ", count)
	return count == 50


# Spatial sound: the native library loads and its sound player can be created.
func test_nexus_resonance(stage: Node3D) -> bool:
	for type in ["ResonanceServer", "ResonancePlayer", "ResonanceGeometry", "ResonanceListener", "ResonanceMaterial"]:
		if not ClassDB.class_exists(type):
			print("  missing ", type)
			return false
	var player = ClassDB.instantiate("ResonancePlayer")
	stage.add_child(player)
	await frames(3)
	return player.is_inside_tree()


# Performance overlay: loaded as an always-available node.
func test_debug_menu(_stage: Node3D) -> bool:
	return get_node_or_null("/root/DebugMenu") != null
