class_name HeroRim
extends DirectionalLight3D
## A soft cool edge light that only touches the player, so that he stays readable against the night.
## It follows the camera: it always comes from beyond him and to one side. The yard is not lit by it.

const LAYER := 1 << 1  ## render layer 2: the player's own meshes
const SIDE := deg_to_rad(55.0)  ## how far round from straight behind him
const DOWN := deg_to_rad(28.0)

var _wait := 0.0


func _ready() -> void:
	light_color = Color(0.62, 0.76, 1.0)
	light_energy = 4.5
	light_cull_mask = LAYER
	light_volumetric_fog_energy = 0.0
	shadow_enabled = false
	sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var toward := camera.global_basis.z  # from the scene back to the camera
		toward.y = 0.0
		var travel := toward.normalized().rotated(Vector3.UP, SIDE) * cos(DOWN) + Vector3.DOWN * sin(DOWN)
		global_basis = Basis.looking_at(travel)
	_wait -= delta
	if _wait <= 0.0:  # gear and the gun are put on later, so look again now and then
		_wait = 0.5
		for player: Node in get_tree().get_nodes_in_group("player"):
			for mesh: Node in player.find_children("*", "GeometryInstance3D", true, false):
				(mesh as GeometryInstance3D).layers |= LAYER
