@tool
class_name Prop
extends Node3D
## One thing standing in the yard: a container, a drum, a lamp post. The scene file only says which model it is (`kind`), its
## colour (`tint`) and where it stands; the model, its materials and, when the game is running, its solid shape come from here.
## It also draws in the Godot editor (this is a tool script), so the yard can be opened and rearranged by eye.
##
## The model is a child that is made, not saved, so the scene file stays a few lines per prop and always shows the current model.

const MODELS := "res://assets/props/%s.glb"

static var _meshes: Dictionary = {}

@export var kind := "":
	set(value):
		kind = value
		if is_node_ready():
			_build()
@export var tint := Color(0.0, 0.0, 0.0, 0.0):  ## the colour of a container or drum; transparent means the model's own
	set(value):
		tint = value
		if is_node_ready():
			_apply_tint()

var _shape: MeshInstance3D


## The model's mesh with the game's own materials on it (by the name the model gives each surface), made once.
static func mesh_of(model: String) -> Mesh:
	if not _meshes.has(model):
		var scene: Node = (load(MODELS % model) as PackedScene).instantiate()
		var found: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var mesh := found.mesh
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, Materials.named(mesh.surface_get_material(i).resource_name))
		scene.free()
		_meshes[model] = mesh
	return _meshes[model]


func _ready() -> void:
	_build()


func _build() -> void:
	if kind == "" or not ResourceLoader.exists(MODELS % kind):
		return
	if _shape == null:
		_shape = MeshInstance3D.new()
		_shape.name = "Model"
		add_child(_shape)  # not given an owner, so it is not saved with the scene
		_shape.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	_shape.mesh = mesh_of(kind)
	_apply_tint()
	if not Engine.is_editor_hint():
		_make_solid()


func _apply_tint() -> void:
	if _shape != null and tint.a > 0.0:
		_shape.set_instance_shader_parameter("instance_tint", tint)


## The shape the player and the bullets meet. It is the box or post that the old code gave each kind of prop.
func _make_solid() -> void:
	if has_node("Solid"):
		return
	match kind:
		"container", "pallet", "crate", "barrier", "skip", "pipes", "spool", "gate":
			var bounds := _shape.mesh.get_aabb()
			_box(bounds.size, bounds.get_center())
		"wall":
			_box(Vector3(4.5, 2.9, 0.5), Vector3(0.0, 1.45, 0.0))
		"warehouse":
			_box(Vector3(22.2, 6.5, 9.15), Vector3(0.0, 3.25, 0.0))
			for x in [-6.55, -1.25]:
				_post(0.1, 1.1, Vector3(x, 0.55, 4.95))
		"drum":
			_post(0.3, 0.88, Vector3(0.0, 0.44, 0.0))
		"tyre":
			_post(0.42, 0.22, Vector3(0.0, 0.11, 0.0))
		"bollard":
			_post(0.09, 0.96, Vector3(0.0, 0.48, 0.0))
		"lamp_post":
			_post(0.13, 5.0, Vector3(0.0, 2.5, 0.0))
		"pole":
			_post(0.16, 9.0, Vector3(0.0, 4.5, 0.0))
		"mast":
			_post(0.22, 11.0, Vector3(0.0, 5.5, 0.0))
		"hut":
			_box(Vector3(3.0, 2.8, 3.5), Vector3(0.0, 1.4, 0.0))


func _body(shape: Shape3D, centre: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = centre
	body.add_child(collider)
	add_child(body)


func _box(size: Vector3, centre: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(shape, centre)


func _post(radius: float, height: float, centre: Vector3) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_body(shape, centre)
