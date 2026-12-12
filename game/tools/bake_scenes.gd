extends SceneTree
## Writes the scene files that the game then loads. The pistol: scenes/pistol.tscn, the stand-in gun with its markers
## (the real model of the private build replaces the shapes but keeps the markers). The characters: scenes/fighter.tscn (the body: a collider, the model, the
## three skeleton modifiers that pose the arms, hands and spine, and the animation tree's node) and the two scenes built
## on it, scenes/player.tscn and scenes/enemy.tscn.
##
## The scenes are the thing to edit from now on: open them in the Godot editor, move or add nodes (an IK node on an arm,
## a look-at on the head), change settings in the inspector. Run this again only to start the files over from here (it
## overwrites them): bash tools/bake_scenes.sh
##
## The files are written as text on purpose. Saving the scene from the running game would copy the character model's own
## meshes and animations into the file (3 MB, and out of date at the next rebuild of the model); this way the file only
## says "the model is that file, and these nodes are added under its skeleton", which is what the editor saves too.
##
## What stays out of the files because it follows the character's data and the files made for it: the strikes and the
## gun layer in the animation tree (from hero.json and the clips), the skin, eye, hair and cloth settings, and the gear.

const MODEL := "res://assets/character/hero.glb"
const FIGHTER := "res://scenes/fighter.tscn"


func _initialize() -> void:
	var model := (load(MODEL) as PackedScene).instantiate()
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var skeleton_path := "Model/" + str(model.get_path_to(skeleton))  # e.g. Model/Hero/Skeleton3D
	var skeleton_parent := skeleton_path.get_base_dir()
	var player_path := model.get_path_to(model.find_children("*", "AnimationPlayer", true, false)[0])
	var first := skeleton.get_child_count()  # where the modifiers come in among the skeleton's children
	var skeleton_name := str(skeleton.name)
	var skeleton_index := skeleton.get_index()
	model.free()
	var text := ""
	text += '[gd_scene load_steps=7 format=3]\n\n'
	text += '[ext_resource type="Script" path="res://scripts/fighter.gd" id="1"]\n'
	text += '[ext_resource type="PackedScene" path="%s" id="2"]\n' % MODEL
	text += '[ext_resource type="Script" path="res://scripts/reaction.gd" id="3"]\n'
	text += '[ext_resource type="Script" path="res://scripts/fist_pose.gd" id="4"]\n'
	text += '[ext_resource type="Script" path="res://scripts/aim_pose.gd" id="5"]\n\n'
	text += '[sub_resource type="CapsuleShape3D" id="Capsule"]\nradius = 0.3\nheight = 1.8\n\n'
	text += '[node name="Fighter" type="CharacterBody3D"]\nscript = ExtResource("1")\n\n'
	text += '[node name="Collider" type="CollisionShape3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.9, 0)\nshape = SubResource("Capsule")\n\n'
	text += '[node name="Model" parent="." instance=ExtResource("2")]\n\n'
	text += '[node name="%s" parent="%s" index="%d"]\n\n' % [skeleton_name, skeleton_parent, skeleton_index]
	# the order matters: each of these has the final say over what is before it, and AimPose is last
	var labels := ["Reaction", "FistPose", "AimPose"]
	for i in labels.size():
		text += '[node name="%s" type="SkeletonModifier3D" parent="%s" index="%d"]\nscript = ExtResource("%d")\n\n' % [labels[i], skeleton_path, first + i, 3 + i]
	text += '[node name="AnimationTree" type="AnimationTree" parent="Model"]\nanim_player = NodePath("../%s")\n' % player_path
	_write(FIGHTER, text)
	_write("res://scenes/player.tscn", _derived("Player", "res://scripts/player.gd"))
	_write("res://scenes/enemy.tscn", _derived("Enemy", "res://scripts/enemy.gd"))
	var pistol := GunModel.stand_in()
	_own(pistol, pistol)
	var packed := PackedScene.new()
	packed.pack(pistol)
	ResourceSaver.save(packed, "res://scenes/pistol.tscn")
	pistol.free()
	print("BAKED pistol, fighter, player and enemy scenes")
	quit()


## Every node made in code gets the scene's root as its owner, which is what makes it part of the saved file.
func _own(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_own(child, scene_root)


## A scene that is the fighter scene with a different script on the root.
func _derived(label: String, script: String) -> String:
	return '[gd_scene load_steps=3 format=3]\n\n[ext_resource type="PackedScene" path="%s" id="1"]\n[ext_resource type="Script" path="%s" id="2"]\n\n[node name="%s" instance=ExtResource("1")]\nscript = ExtResource("2")\n' % [FIGHTER, script, label]


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
