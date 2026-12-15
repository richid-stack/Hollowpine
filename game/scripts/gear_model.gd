class_name GearModel
extends RefCounted
## What the gear looks like on a man's body: body armour, a helmet, a belt with a holster and magazine pouches. Each piece
## is a stand-in made of rounded boxes, fixed to a bone so that it moves with the body. A build with real models
## (res://assets/gear/<item>.glb, made by the private build) uses those instead, placed the same way. When the build also
## made <item>.skin.glb (tools/gear/skin_fit.py: the model reshaped to this body and skinned to this skeleton) that is worn
## like clothing: its mesh is skinned to the character's own skeleton, so it bends with the spine and neck instead of being a
## stiff shell fixed to one bone.
## Positions are metres in the skeleton's rest pose: +Z is the way the body faces, +Y up, the man's right is -X.

const FOLDER := "res://assets/gear/"

## item -> list of parts: [bone, centre, size (x, y, z), corner radius, colour, roughness, turn about the vertical in degrees (optional)]
## The numbers come from measuring the character's body: the chest is about 0.33 m wide and 0.25 m deep, centred 0.035 m
## in front of the spine bone, the head 0.17 m wide.
const VEST_COLOUR := Color(0.105, 0.115, 0.085)
const PLATE_COLOUR := Color(0.088, 0.096, 0.074)  # the cloth pocket that holds a plate
const PARTS := {
	"vest": [
		["Spine2", Vector3(-0.115, 1.495, 0.015), Vector3(0.07, 0.026, 0.21), 0.011, VEST_COLOUR, 0.95],
		["Spine2", Vector3(0.115, 1.495, 0.015), Vector3(0.07, 0.026, 0.21), 0.011, VEST_COLOUR, 0.95],
		["Spine1", Vector3(-0.085, 1.185, 0.197), Vector3(0.075, 0.1, 0.034), 0.01, Color(0.085, 0.09, 0.07), 0.95],
		["Spine1", Vector3(0.0, 1.185, 0.2), Vector3(0.075, 0.1, 0.034), 0.01, Color(0.085, 0.09, 0.07), 0.95],
		["Spine1", Vector3(0.085, 1.185, 0.197), Vector3(0.075, 0.1, 0.034), 0.01, Color(0.085, 0.09, 0.07), 0.95],
	],
	"plates": [
		["Spine2", Vector3(-0.12, 1.5, 0.015), Vector3(0.08, 0.03, 0.22), 0.013, VEST_COLOUR, 0.95],
		["Spine2", Vector3(0.12, 1.5, 0.015), Vector3(0.08, 0.03, 0.22), 0.013, VEST_COLOUR, 0.95],
		["Spine2", Vector3(0.0, 1.36, 0.19), Vector3(0.29, 0.34, 0.04), 0.02, PLATE_COLOUR, 0.95],
		["Spine2", Vector3(0.0, 1.36, -0.125), Vector3(0.29, 0.34, 0.04), 0.02, PLATE_COLOUR, 0.95],
		["Spine1", Vector3(-0.088, 1.185, 0.199), Vector3(0.078, 0.105, 0.036), 0.01, Color(0.085, 0.09, 0.07), 0.95],
		["Spine1", Vector3(0.0, 1.185, 0.202), Vector3(0.078, 0.105, 0.036), 0.01, Color(0.085, 0.09, 0.07), 0.95],
		["Spine1", Vector3(0.088, 1.185, 0.199), Vector3(0.078, 0.105, 0.036), 0.01, Color(0.085, 0.09, 0.07), 0.95],
	],
	"holster": [
		["Hips", Vector3(-0.2, 0.955, 0.035), Vector3(0.05, 0.2, 0.115), 0.018, Color(0.03, 0.03, 0.032), 0.55],
		["Hips", Vector3(-0.2, 1.04, 0.035), Vector3(0.056, 0.05, 0.122), 0.015, Color(0.03, 0.03, 0.032), 0.55],
	],
	"pouches": [
		["Hips", Vector3(0.15, 1.075, 0.118), Vector3(0.06, 0.1, 0.045), 0.012, Color(0.075, 0.08, 0.065), 0.95, 30.0],
		["Hips", Vector3(0.1, 1.075, 0.146), Vector3(0.06, 0.1, 0.045), 0.012, Color(0.075, 0.08, 0.065), 0.95, 15.0],
	],
}

## Soft body armour wraps the chest: rings of ellipses from the waist to the chest, [height, half width, half depth, centre z].
## The front and back reach up to the collar, the sides stop below the arms.
const BANDS := {
	"vest": {
		"rings": [Vector4(1.1, 0.168, 0.126, 0.045), Vector4(1.2, 0.174, 0.13, 0.04), Vector4(1.3, 0.19, 0.14, 0.035),
			Vector4(1.4, 0.19, 0.14, 0.03), Vector4(1.48, 0.172, 0.118, 0.015)],
		"top_front": 1.47, "top_side": 1.37, "bone": "Spine2", "colour": VEST_COLOUR, "rough": 0.95,
	},
	"belt": {
		"rings": [Vector4(1.0, 0.18, 0.132, 0.027), Vector4(1.05, 0.18, 0.132, 0.027)],
		"top_front": 1.05, "top_side": 1.05, "bone": "Hips", "colour": Color(0.03, 0.03, 0.03), "rough": 0.6,
	},
}
const WEAVE := 128
const BONE_OF := {"vest": "Spine2", "plates": "Spine2", "holster": "Hips", "pouches": "Hips"}

static var _weave_colour: ImageTexture
static var _weave_normal: ImageTexture


## All the parts of what a man is wearing, as nodes already fixed to his skeleton (they are returned so they can be removed).
static func build(skeleton: Skeleton3D, gear: Gear) -> Array[Node3D]:
	var made: Array[Node3D] = []
	for item: String in PARTS:
		if not gear.has(item) or (item == "vest" and gear.has("plates")):
			continue
		var path := FOLDER + item + ".glb"
		var worn := _attach_skinned(skeleton, FOLDER + item + ".skin.glb")
		if worn != null:
			made.append(worn)
			if item == "holster":  # the belt it hangs on comes with it
				var belt := _attach_skinned(skeleton, FOLDER + "belt.skin.glb")
				made.append(belt if belt != null else _band(skeleton, BANDS["belt"]))
			continue
		if ResourceLoader.exists(path):
			made.append(_attach_model(skeleton, load(path) as PackedScene, BONE_OF[item]))
			continue
		if item == "vest" or item == "plates":
			made.append(_band(skeleton, BANDS["vest"]))
		elif item == "holster":
			made.append(_band(skeleton, BANDS["belt"]))
		for part: Array in PARTS[item]:
			made.append(_attach(skeleton, part))
	var hair_hidden := false
	if gear.has("helmet"):
		var path := FOLDER + "helmet.glb"
		var worn := _attach_skinned(skeleton, FOLDER + "helmet.skin.glb")
		if worn != null:
			made.append(worn)
			hair_hidden = true  # the helmet is shaped to the skull, not to the hair, so the hair is not drawn under it
		elif ResourceLoader.exists(path):
			made.append(_attach_model(skeleton, load(path) as PackedScene, "Head"))
		else:
			made.append(_helmet(skeleton))
	for node: Node in skeleton.get_parent().find_children("Hair", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visible = not hair_hidden
	return made


## The body mesh of the character: the gear is made in the same space as it and shares its bind poses.
static func _body_mesh(skeleton: Skeleton3D) -> MeshInstance3D:
	for node: Node in skeleton.get_parent().find_children("Body", "MeshInstance3D", true, false):
		return node as MeshInstance3D
	return null


## A model made by tools/gear/skin_fit.py: a mesh skinned to the hero's bones (by name), added next to the body so it is moved by the
## same skeleton. Its bind poses are the body's own (the two were made in the same resting pose), so it bends where the body bends.
## Returns null when there is no such file or the body cannot be found (then the caller wears the plain model or a stand-in).
static func _attach_skinned(skeleton: Skeleton3D, path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var body := _body_mesh(skeleton)
	if body == null or body.skin == null:
		return null
	var scene := load(path) as PackedScene
	var inst := scene.instantiate()
	var source: MeshInstance3D = null
	for node: Node in inst.find_children("*", "MeshInstance3D", true, false):
		source = node as MeshInstance3D
		break
	if source == null or source.skin == null:
		inst.free()
		return null
	var mine := {}  # the body's bind pose of each bone, by name
	for i in body.skin.get_bind_count():
		var label := body.skin.get_bind_name(i)
		if label == "":
			label = skeleton.get_bone_name(body.skin.get_bind_bone(i))
		mine[label] = body.skin.get_bind_pose(i)
	var own_skeleton := inst.find_children("*", "Skeleton3D", true, false)
	var skin := Skin.new()
	for i in source.skin.get_bind_count():
		var label := source.skin.get_bind_name(i)
		if label == "" and not own_skeleton.is_empty():
			label = (own_skeleton[0] as Skeleton3D).get_bone_name(source.skin.get_bind_bone(i))
		skin.add_named_bind(label, mine.get(label, source.skin.get_bind_pose(i)))
	var worn := MeshInstance3D.new()
	worn.name = path.get_file().get_basename()
	worn.mesh = source.mesh
	worn.skin = skin
	worn.transform = body.transform
	worn.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	body.get_parent().add_child(worn)
	worn.skeleton = worn.get_path_to(skeleton)
	inst.free()
	return worn


## A real model (made by tools/gear/fit.py in the resting skeleton's own space) fixed to the bone that carries it.
static func _attach_model(skeleton: Skeleton3D, scene: PackedScene, bone_name: String) -> Node3D:
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone_name
	skeleton.add_child(holder)
	var model := scene.instantiate() as Node3D
	model.transform = skeleton.get_bone_global_rest(skeleton.find_bone(bone_name)).affine_inverse()
	holder.add_child(model)
	return holder


static func _attach(skeleton: Skeleton3D, part: Array) -> Node3D:
	var bone := skeleton.find_bone(part[0])
	var holder := BoneAttachment3D.new()
	holder.bone_name = part[0]
	skeleton.add_child(holder)
	var mesh := MeshInstance3D.new()
	mesh.mesh = rounded_box(part[2], part[3])
	mesh.material_override = _fabric(part[4], part[5], part[5] >= 0.9)  # rough cloth is woven, hard shells are smooth
	# the position is given in the resting skeleton; the attachment follows the bone, so it is turned into the bone's own space
	var rest := skeleton.get_bone_global_rest(bone)
	var turn := Basis(Vector3.UP, deg_to_rad(part[6] if part.size() > 6 else 0.0))
	mesh.transform = rest.affine_inverse() * Transform3D(turn, part[1])
	holder.add_child(mesh)
	return holder


## A band of cloth round the body: for every angle, a column of points from the lowest ring up to that angle's top edge.
static func _band(skeleton: Skeleton3D, spec: Dictionary) -> Node3D:
	var rings: Array = spec["rings"]
	var bottom: float = (rings[0] as Vector4).x
	var steps := 48
	var rows := 12
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps:
		var points: Array[Array] = []
		for k in 2:
			var column: Array[Vector3] = []
			var normals: Array[Vector3] = []
			var angle := TAU * float(i + k) / steps  # 0 is straight ahead
			var top := lerpf(spec["top_side"], spec["top_front"], cos(angle) * cos(angle))
			for j in rows + 1:
				var y := lerpf(bottom, top, float(j) / rows)
				var ring := _ring_at(rings, y)
				column.append(Vector3(ring.y * sin(angle), y, ring.w + ring.z * cos(angle)))
				normals.append(Vector3(sin(angle) / ring.y, 0.0, cos(angle) / ring.z).normalized())
			points.append([column, normals])
		for j in rows:
			for corner: Array in [[0, j], [1, j + 1], [1, j], [0, j], [0, j + 1], [1, j + 1]]:
				var data: Array = points[corner[0]]
				tool.set_normal((data[1] as Array[Vector3])[corner[1]])
				tool.add_vertex((data[0] as Array[Vector3])[corner[1]])
	var holder := BoneAttachment3D.new()
	holder.bone_name = spec["bone"]
	skeleton.add_child(holder)
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	var cloth := _fabric(spec["colour"], spec["rough"], spec["bone"] != "Hips")
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = cloth
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone(spec["bone"]))
	mesh.transform = rest.affine_inverse()
	holder.add_child(mesh)
	return holder


## The ellipse the band follows at a height: the rings give it at their own heights, in between it is blended.
static func _ring_at(rings: Array, y: float) -> Vector4:
	var first: Vector4 = rings[0]
	if y <= first.x:
		return first
	for k in range(1, rings.size()):
		var low: Vector4 = rings[k - 1]
		var high: Vector4 = rings[k]
		if y <= high.x:
			return low.lerp(high, (y - low.x) / maxf(high.x - low.x, 0.0001))
	return rings[rings.size() - 1]


## A helmet shell on the head: an egg-shaped dome whose lower edge is high at the forehead, lower over the ears and lowest at the nape.
static func _helmet(skeleton: Skeleton3D) -> Node3D:
	var bone := skeleton.find_bone("Head")
	var holder := BoneAttachment3D.new()
	holder.bone_name = "Head"
	skeleton.add_child(holder)
	var centre := Vector3(0.0, 1.715, 0.06)
	var radii := Vector3(0.104, 0.172, 0.14)
	var steps := 56
	var rows := 16
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps:
		var columns: Array[Array] = []
		for k in 2:
			var angle := TAU * float(i + k) / steps
			var ahead := cos(angle)
			var edge := 1.665 + (0.1 * ahead if ahead > 0.0 else 0.065 * ahead)
			var reach := acos(clampf((edge - centre.y) / radii.y, -1.0, 1.0))
			var column: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for j in rows + 1:
				var polar := reach * float(j) / rows
				var on_unit := Vector3(sin(polar) * sin(angle), cos(polar), sin(polar) * cos(angle))
				column.append(centre + on_unit * radii)
				normals.append((on_unit / radii).normalized())
			columns.append([column, normals])
		for j in rows:
			for corner: Array in [[0, j], [1, j], [1, j + 1], [0, j], [1, j + 1], [0, j + 1]]:
				var data: Array = columns[corner[0]]
				tool.set_normal((data[1] as Array[Vector3])[corner[1]])
				tool.add_vertex((data[0] as Array[Vector3])[corner[1]])
	var rim := _rim(centre, radii, steps)
	var shell := MeshInstance3D.new()
	shell.mesh = tool.commit()
	var cover := _fabric(Color(0.1, 0.11, 0.085), 0.8, true)
	cover.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.material_override = cover
	shell.transform = skeleton.get_bone_global_rest(bone).affine_inverse()
	holder.add_child(shell)
	var edge := MeshInstance3D.new()
	edge.mesh = rim
	var rubber := _fabric(Color(0.035, 0.037, 0.033), 0.5, false)
	rubber.cull_mode = BaseMaterial3D.CULL_DISABLED
	edge.material_override = rubber
	edge.transform = shell.transform
	holder.add_child(edge)
	return holder


## The rolled rubber edge round the helmet's lower rim: a thin tube following the edge line.
static func _rim(centre: Vector3, radii: Vector3, steps: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 8
	var tube := 0.0065
	var rings: Array[Array] = []
	for i in steps + 1:
		var angle := TAU * float(i) / steps
		var ahead := cos(angle)
		var edge := 1.665 + (0.1 * ahead if ahead > 0.0 else 0.065 * ahead)
		var polar := acos(clampf((edge - centre.y) / radii.y, -1.0, 1.0))
		var on_unit := Vector3(sin(polar) * sin(angle), cos(polar), sin(polar) * cos(angle))
		var normal := (on_unit / radii).normalized()
		var along := Vector3(cos(angle), 0.0, -sin(angle))
		var side := normal.cross(along).normalized()
		var ring: Array[Vector3] = []
		var directions: Array[Vector3] = []
		for k in around:
			var a := TAU * float(k) / around
			var direction := normal * cos(a) + side * sin(a)
			directions.append(direction)
			ring.append(centre + on_unit * radii + direction * tube)
		rings.append([ring, directions])
	for i in steps:
		for k in around:
			var k2 := (k + 1) % around
			var low: Array = rings[i]
			var high: Array = rings[i + 1]
			for corner: Array in [[low, k], [high, k2], [high, k], [low, k], [low, k2], [high, k2]]:
				var data: Array = corner[0]
				tool.set_normal((data[1] as Array[Vector3])[corner[1]])
				tool.add_vertex((data[0] as Array[Vector3])[corner[1]])
	return tool.commit()


static func _fabric(colour: Color, rough: float, woven := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = rough
	m.metallic = 0.0
	if woven:
		_make_weave()
		# no texture coordinates on these meshes: the weave is projected from three sides, one repeat for every 4 cm
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 25.0
		m.albedo_texture = _weave_colour
		m.normal_enabled = true
		m.normal_texture = _weave_normal
		m.normal_scale = 0.7
	return m


## A fine woven pattern (4 pixels to a thread) with a little random unevenness, as a colour variation and as a bump.
static func _make_weave() -> void:
	if _weave_colour != null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var height := Image.create(WEAVE, WEAVE, false, Image.FORMAT_L8)
	var tone := Image.create(WEAVE, WEAVE, false, Image.FORMAT_RGB8)
	for y in WEAVE:
		for x in WEAVE:
			var warp := 0.5 + 0.5 * sin(float(x) * TAU / 4.0)
			var weft := 0.5 + 0.5 * sin(float(y) * TAU / 4.0)
			var over := ((x / 4) + (y / 4)) % 2 == 0
			var h := (warp if over else weft) * 0.7 + rng.randf() * 0.3
			height.set_pixel(x, y, Color(h, h, h))
			var g := 0.7 + 0.3 * h
			tone.set_pixel(x, y, Color(g, g, g))
	height.bump_map_to_normal_map(3.0)
	tone.generate_mipmaps()
	height.generate_mipmaps()
	_weave_colour = ImageTexture.create_from_image(tone)
	_weave_normal = ImageTexture.create_from_image(height)


## A box with rounded edges and corners: a cube's surface with every point pushed out from a smaller inner box.
static func rounded_box(size: Vector3, radius: float, steps := 8) -> ArrayMesh:
	var half := size * 0.5
	var inner := half - Vector3.ONE * minf(radius, minf(half.x, minf(half.y, half.z)) * 0.95)
	var r := minf(radius, minf(half.x, minf(half.y, half.z)) * 0.95)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in 6:
		var axis := face / 2  # 0 x, 1 y, 2 z
		var sign := 1.0 if face % 2 == 0 else -1.0
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for i in steps:
			for j in steps:
				var corners: Array[Vector3] = []
				for d: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
					var p := Vector3.ZERO
					p[axis] = sign
					p[u] = ((i + d.x) / steps) * 2.0 - 1.0
					p[v] = ((j + d.y) / steps) * 2.0 - 1.0
					var on_box := p * half
					var core := Vector3(clampf(on_box.x, -inner.x, inner.x), clampf(on_box.y, -inner.y, inner.y), clampf(on_box.z, -inner.z, inner.z))
					var out := on_box - core
					var normal := out.normalized() if out.length() > 0.00001 else p
					corners.append(core + normal * r)
				var order := [0, 2, 1, 0, 3, 2] if sign > 0.0 else [0, 1, 2, 0, 2, 3]  # Godot draws the clockwise side
				for k: int in order:
					var corner := corners[k]
					var out2 := corner - Vector3(clampf(corner.x, -inner.x, inner.x), clampf(corner.y, -inner.y, inner.y), clampf(corner.z, -inner.z, inner.z))
					tool.set_normal(out2.normalized() if out2.length() > 0.00001 else Vector3.UP)
					tool.add_vertex(corner)
	return tool.commit()
