extends SceneTree
## The pistol without a screen: the data, the geometry of a bullet against a body, drawing, aiming, firing, ammunition,
## reloading, where shots land and what armour does about them.
##   godot --headless --fixed-fps 60 --path game -s res://tests/test_firearm.gd

var _failures := 0
var _checks := 0
var _game: Node
var _player: Player
var _enemy: Enemy
var _rig: CameraRig
var _shots: Array[Dictionary] = []
var _falls := 0
var _foe_shots := 0
var _foe_reloads := 0


## Runs as the last modifier on the skeleton, so the bones are as they are drawn: how deep each hand and finger bone's own
## skin sits inside the gun, in millimetres (the worst point of each bone).
class HandProbe extends SkeletonModifier3D:
	var solid: GripSolid
	var skin: Dictionary
	var gun: Node3D
	var depth := {}

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		var to_gun := gun.global_transform.affine_inverse() * skeleton.global_transform
		for key: String in skin:
			var xf := to_gun * skeleton.get_bone_global_pose(skeleton.find_bone(key))
			var deepest := 0.0
			for p: Vector3 in skin[key]:
				deepest = minf(deepest, solid.at(xf * p))
			depth[key] = -deepest * 1000.0


func _initialize() -> void:
	OS.set_environment("HOLLOWPINE_FOE", "builtin")  # the worn gear tested here is fitted to the built-in man
	OS.set_environment("HOLLOWPINE_TEST", "1")
	OS.set_environment("HOLLOWPINE_FIGHT", "1")
	OS.set_environment("HOLLOWPINE_LOADOUT", "light")
	seed(20261206)
	_run()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _seconds(duration: float) -> void:
	for i in int(duration * 60.0):
		await physics_frame


## Both men on their feet `gap` metres apart on open ground, the player facing the enemy, who stands still and bare.
func _stage(gap: float) -> void:
	Engine.time_scale = 1.0
	_enemy.thinking = false
	_enemy.command = {"move": Vector2.ZERO}
	_player.command = {"move": Vector2.ZERO}
	_player.recover_fully()
	_enemy.recover_fully()
	for item: String in _enemy.gear.items.keys():
		_enemy.gear.remove(item)
	for item: String in _player.gear.items.keys():
		_player.gear.remove(item)
	_player.teleport(Vector3(0.0, 0.02, 9.0), PI)
	_enemy.teleport(Vector3(0.0, 0.02, 9.0 - gap), 0.0)
	_rig.yaw = 0.0
	_shots.clear()
	await physics_frame
	_rig.snap()
	await _seconds(0.4)


## Raises the gun on `point` and fires once, as a steady aimed shot. Returns the shot's record.
func _aimed_shot(point: Vector3) -> Dictionary:
	_player.command = {"guard": true, "aim_at": point, "move": Vector2.ZERO}
	await _seconds(0.5)
	_player.command = {"guard": true, "aim_at": point, "move": Vector2.ZERO, "trigger_pressed": true}
	await _seconds(0.25)
	return _shots.back() if not _shots.is_empty() else {}


func _chest(who: Fighter) -> Vector3:
	return who.bone_point("Spine1")


func _head(who: Fighter) -> Vector3:
	return who.bone_point("Head") + Vector3(0.0, 0.07, 0.0)


func _run() -> void:
	_game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	await physics_frame
	_game.encounter.enemy.thinking = false
	await _seconds(1.0)
	_player = _game.player
	_rig = _game.rig
	_enemy = _game.encounter.enemy
	_enemy.fell.connect(func(_who: Fighter) -> void: _falls += 1)
	_player.gun.fired.connect(func(record: Dictionary) -> void: _shots.append(record))

	# --- the tables
	var spec := Weapons.spec("pistol")
	_check(not spec.is_empty() and int(spec.magazine) == 15 and float(spec.damage) > 0.0, "the pistol is in the weapons table (%s)" % [spec.get("label", "?")])
	_check(float(spec.zones.head) > float(spec.zones.chest) and float(spec.zones.chest) > float(spec.zones.arm), "a head shot hurts more than a chest shot, and a chest shot more than an arm")
	_check(Gear.table().has("vest") and Gear.table().has("helmet") and Gear.table().has("torch"), "the gear table lists vest, helmet and torch")

	# --- the geometry of a bullet against a body part
	var a := Vector3(0.0, 1.0, 0.0)
	var b := Vector3(0.0, 1.6, 0.0)
	var t := Ballistics.ray_capsule(Vector3(0.0, 1.3, 5.0), Vector3(0.0, 0.0, -1.0), a, b, 0.2)
	_check(absf(t - 4.8) < 0.001, "a ray at a capsule's middle hits its side %.2f m along" % t)
	_check(Ballistics.ray_capsule(Vector3(0.5, 1.3, 5.0), Vector3(0.0, 0.0, -1.0), a, b, 0.2) < 0.0, "a ray beside it misses")
	t = Ballistics.ray_capsule(Vector3(0.0, 2.5, 0.0), Vector3(0.0, -1.0, 0.0), a, b, 0.2)
	_check(absf(t - 0.7) < 0.001, "a ray down onto its end hits the rounded cap %.2f m along" % t)
	_check(Ballistics.ray_capsule(Vector3(0.0, 1.3, 5.0), Vector3(0.0, 0.0, 1.0), a, b, 0.2) < 0.0, "a ray pointing away misses")
	_check(absf(Ballistics.ray_capsule(Vector3(0.0, 0.0, 5.0), Vector3(0.0, 0.0, -1.0), Vector3.ZERO, Vector3.ZERO, 0.3) - 4.7) < 0.001, "a capsule of no length is a ball")

	# --- carried, then drawn
	await _stage(8.0)
	_check(_player.gun != null and _player.gun.state == Firearm.State.HOLSTERED, "the player starts with the pistol in its holster")
	_check(_player.gun.magazine == 16 and _player.gun.reserve == 45, "fifteen in the magazine, one in the chamber, forty-five spare (%d, %d)" % [_player.gun.magazine, _player.gun.reserve])
	_check(Fighter.roster.has(_player) and Fighter.roster.has(_enemy), "both men are known to the bullets")
	_player.command = {"attack": "light"}
	await _seconds(0.6)
	_check(_player.action != "" or _player.stamina < _player.max_stamina, "with the gun holstered the left button is still a punch")
	await _seconds(1.0)
	Sfx.history.clear()
	_player.command = {"draw": true}
	await _seconds(0.1)
	_check(_player.gun.state == Firearm.State.DRAWING, "pressing 1 draws the pistol")
	_check(Sfx.history.has("gun_draw"), "the draw is heard")
	await _seconds(0.6)
	_check(_player.gun.state == Firearm.State.READY and _player.gun.in_hand(), "and it is in the hand a moment later")
	_check(_player.gun.ready_amount > 0.99, "fully drawn")
	_player.command = {"attack": "light"}
	var swings_before := _player.stamina
	await _seconds(0.8)
	_check(_player.action == "" and _player.stamina >= swings_before - 0.5, "with the gun in the hand the left button no longer punches")
	_player.command = {"move": Vector2.ZERO}
	await _seconds(0.2)

	# --- the aim: the gun points where the man looks, and so does his body
	var chest := _chest(_enemy)
	_player.command = {"guard": true, "aim_at": chest, "move": Vector2.ZERO}
	await _seconds(0.6)
	_check(_player.gun.aiming and _player.gun.aim_amount > 0.95, "the right button raises the gun to the eye")
	var muzzle := _player.gun.muzzle_point()
	var bore := (_player.gun.model.get_node("Muzzle") as Node3D).global_transform.basis * Vector3(0.0, 0.0, -1.0)
	var toward := (chest - muzzle).normalized()
	var off := rad_to_deg(acos(clampf(bore.dot(toward), -1.0, 1.0)))
	_check(off < 6.0, "the gun points at what he aims at (%.1f degrees off)" % off)
	_check(_player.gun.spread_now() < 1.0, "an aimed, steady shot is tight (%.2f degrees)" % _player.gun.spread_now())
	var rounds := _player.gun.magazine

	# --- a body shot
	var shot := await _aimed_shot(chest)
	_check(_shots.size() == 1 and _player.gun.magazine == rounds - 1, "one pull, one round fired (%d left)" % _player.gun.magazine)
	_check(shot.get("result", {}).get("kind", "") == "body", "an aimed shot at his chest finds his body")
	_check(shot.get("result", {}).get("zone", "") in ["chest", "abdomen"], "in the chest (%s)" % shot.get("result", {}).get("zone", "?"))
	var done: float = shot.get("hit", {}).get("damage_done", 0.0)
	_check(absf(done - float(spec.damage)) < 1.5, "a chest shot does the table's damage (%.1f of %.0f)" % [done, float(spec.damage)])
	_check(_enemy.health < _enemy.max_health - 15.0, "and takes it off his health (%.0f)" % _enemy.health)
	_check(shot.get("hit", {}).get("ranged", false), "the blow is marked as a bullet, so no guard stops it")
	_check(Sfx.history.has("shot_pistol") and Sfx.history.has("impact_flesh"), "the shot and the hit are heard")
	_check(not GunEffects._casings.is_empty(), "an empty case flies out")
	_check(_rig.pitch > -0.09 + 0.002, "the view climbs with the recoil (pitch %.3f)" % _rig.pitch)
	_check(float(shot.get("spread", 0.0)) < 1.0, "the shot was a tight one (%.2f degrees)" % float(shot.get("spread", 0.0)))
	_player.command = {"guard": true, "aim_at": chest, "move": Vector2.ZERO, "trigger_pressed": true}
	await _seconds(0.05)
	_check(_player.gun.bloom > 0.3, "a shot throws the next one off a little (bloom %.2f degrees)" % _player.gun.bloom)
	_check(_player.gun.spread_now() > 0.6, "so a second shot straight after is looser (%.2f degrees)" % _player.gun.spread_now())

	# --- other parts of the body
	await _stage(8.0)
	var head_shot := await _aimed_shot(_head(_enemy))
	var head_done: float = head_shot.get("hit", {}).get("damage_done", 0.0)
	_check(head_shot.get("result", {}).get("zone", "") == "head", "a shot at his head finds it")
	_check(head_done > float(spec.damage) * 3.0, "and does far more than a body shot (%.0f)" % head_done)
	await _stage(8.0)
	var leg_shot := await _aimed_shot(_enemy.bone_point("RightLeg"))
	_check(leg_shot.get("result", {}).get("zone", "") == "leg", "a shot at the knee finds a leg")
	_check(float(leg_shot.get("hit", {}).get("damage_done", 99.0)) < float(spec.damage), "and does less than a body shot (%.1f)" % float(leg_shot.get("hit", {}).get("damage_done", 0.0)))
	await _stage(8.0)
	var arm_shot := await _aimed_shot(_enemy.bone_point("LeftForeArm"))
	_check(arm_shot.get("result", {}).get("zone", "") == "arm", "a shot at his forearm finds an arm")
	_check(float(arm_shot.get("hit", {}).get("damage_done", 99.0)) < float(spec.damage) * 0.6, "and does little (%.1f)" % float(arm_shot.get("hit", {}).get("damage_done", 0.0)))

	# --- a miss beside the shoulder
	await _stage(8.0)
	var side := _chest(_enemy) + Vector3(0.45, 0.0, 0.0)
	var wide := await _aimed_shot(side)
	_check(wide.get("result", {}).get("kind", "") != "body" and _enemy.health == _enemy.max_health, "a round passing half a metre beside him does him no harm")

	# --- the ground and the dust
	await _stage(8.0)
	var holes := GunEffects._holes.size()
	var ground := await _aimed_shot(Vector3(0.0, 0.0, 5.0))
	_check(ground.get("result", {}).get("kind", "") == "world", "a shot at the ground hits the ground")
	_check(GunEffects._holes.size() > holes, "and leaves a mark")
	_check(Sfx.history.has("impact_concrete"), "that is heard")

	# --- the damage falls off with distance
	var gun := _player.gun
	_check(gun.carry(10.0) == 1.0 and gun.carry(30.0) == 1.0, "inside thirty metres a round keeps all its force")
	_check(absf(gun.carry(55.0) - 0.75) < 0.001 and absf(gun.carry(80.0) - 0.5) < 0.001, "then it fades: three quarters at 55 m, half at 80 m")

	# --- ammunition: firing, the empty click, reloading
	await _stage(8.0)
	_player.gun.refill()
	for i in 3:
		await _aimed_shot(_chest(_enemy))
		_enemy.health = _enemy.max_health
		_enemy.mode = Fighter.Mode.FREE
		await _seconds(0.3)
	_check(_player.gun.magazine == 13, "three shots leave thirteen (%d)" % _player.gun.magazine)
	Sfx.history.clear()
	_player.command = {"guard": true, "aim_at": _chest(_enemy), "reload": true}
	await _seconds(0.2)
	_check(_player.gun.state == Firearm.State.RELOADING, "R starts a reload")
	_player.command = {"guard": true, "aim_at": _chest(_enemy)}
	await _seconds(2.0)
	_check(_player.gun.state == Firearm.State.READY and _player.gun.magazine == 16, "a reload with a round in the chamber leaves sixteen (%d)" % _player.gun.magazine)
	_check(_player.gun.reserve == 42, "and costs three of the spare rounds (%d left)" % _player.gun.reserve)
	_check(Sfx.history.has("gun_mag_out") and Sfx.history.has("gun_mag_in"), "the magazine is heard coming out and going in")
	_player.gun.magazine = 1
	await _aimed_shot(_chest(_enemy))
	_check(_player.gun.magazine == 0, "the last round goes")
	_enemy.health = _enemy.max_health
	_enemy.mode = Fighter.Mode.FREE
	Sfx.history.clear()
	_player.command = {"guard": true, "aim_at": _chest(_enemy), "trigger_pressed": true}
	await _seconds(0.4)
	_check(_player.gun.magazine == 0 and Sfx.history.has("gun_dry"), "a pull on an empty gun is only a click")
	_player.command = {"guard": true, "aim_at": _chest(_enemy), "trigger_pressed": true}
	await _seconds(0.4)
	_check(_player.gun.state == Firearm.State.RELOADING, "a second click reloads it")
	_player.command = {"guard": true, "aim_at": _chest(_enemy)}
	await _seconds(2.6)
	_check(_player.gun.magazine == 15 and _player.gun.reserve == 27, "an empty gun takes fifteen (no round was chambered): %d, %d spare" % [_player.gun.magazine, _player.gun.reserve])
	_check(Sfx.history.has("gun_slide"), "and the slide is heard")

	# --- knocking a man down
	await _stage(7.0)
	_falls = 0
	_player.gun.refill()
	for i in 8:
		if _enemy.mode == Fighter.Mode.DOWN:
			break
		await _aimed_shot(_chest(_enemy))
		await _seconds(0.2)
	_check(_falls == 1 and not _enemy.is_alive(), "five or six body shots put him down (%d falls, %.0f health)" % [_falls, _enemy.health])

	# --- armour
	await _stage(8.0)
	_enemy.gear.equip("vest")
	var vest_shot := await _aimed_shot(_chest(_enemy))
	var vest_done: float = vest_shot.get("hit", {}).get("damage_done", 99.0)
	_check(vest_shot.get("hit", {}).get("armour", "") == "vest", "a round into the chest of a man in a vest is taken by the vest")
	_check(vest_done < float(spec.damage) * 0.5 and vest_done > 0.0, "most of the damage is stopped, not all of it (%.1f)" % vest_done)
	_check(_enemy.gear.durability("vest") < 60.0, "and the vest is worn by it (%.1f of 60 left)" % _enemy.gear.durability("vest"))
	var fresh := vest_done
	await _stage(8.0)
	_enemy.gear.equip("vest")
	var head_in_vest := await _aimed_shot(_head(_enemy))
	_check(head_in_vest.get("hit", {}).get("armour", "x") == "", "a vest does nothing for the head")
	for i in 12:
		_enemy.health = _enemy.max_health
		_enemy.mode = Fighter.Mode.FREE
		_enemy.gear.items["vest"] = 0.0 if i == 11 else _enemy.gear.durability("vest")
		await _aimed_shot(_chest(_enemy))
		await _seconds(0.1)
	var worn_done: float = _shots.back().get("hit", {}).get("damage_done", 0.0)
	_check(_enemy.gear.durability("vest") <= 0.0 and worn_done > float(spec.damage) * 0.95, "a worn-out vest stops nothing (%.1f, was %.1f fresh)" % [worn_done, fresh])
	await _stage(8.0)
	_enemy.gear.equip("plates")
	var plate_shot := await _aimed_shot(_chest(_enemy))
	_check(float(plate_shot.get("hit", {}).get("damage_done", 99.0)) < vest_done, "plates stop more than a vest (%.1f against %.1f)" % [float(plate_shot.get("hit", {}).get("damage_done", 0.0)), vest_done])
	await _stage(8.0)
	_enemy.gear.equip("helmet")
	var helmet_shot := await _aimed_shot(_head(_enemy))
	_check(helmet_shot.get("hit", {}).get("armour", "") == "helmet" and float(helmet_shot.get("hit", {}).get("damage_done", 999.0)) < head_done * 0.7, "a helmet takes much of a head shot (%.0f against %.0f)" % [float(helmet_shot.get("hit", {}).get("damage_done", 0.0)), head_done])
	if ResourceLoader.exists("res://assets/gear/vest.skin.glb"):
		_enemy.gear.equip("vest")
		await _seconds(0.1)
		var skinned := 0
		for node: Node3D in _enemy._worn:
			var piece := node as MeshInstance3D
			var rig := piece.get_node_or_null(piece.skeleton) as Skeleton3D if piece != null and piece.skin != null else null
			if rig == null:
				continue
			var found := piece.skin.get_bind_count() > 0
			for i in piece.skin.get_bind_count():
				found = found and rig.find_bone(piece.skin.get_bind_name(i)) >= 0
			skinned += 1 if found else 0
		_check(skinned >= 2, "the vest and the helmet are skinned to the character's own skeleton (%d worn pieces)" % skinned)
		var hair_shown := false
		for node: Node in _enemy.find_children("Hair", "MeshInstance3D", true, false):
			hair_shown = hair_shown or (node as MeshInstance3D).visible
		_check(not hair_shown, "the hair is not drawn under the helmet")
	var bare := Fighter.new()
	_check(bare.burden() == 1.0, "a man with no kit runs at full speed")
	bare.gear.equip("plates")
	_check(bare.burden() < 0.97, "plates slow a run (%.3f)" % bare.burden())
	bare.free()

	# --- the enemy can shoot too, and the player's vest helps him
	await _stage(8.0)
	Loadout.apply(_enemy, "armed")
	_enemy.command = {"draw": true}
	await _seconds(0.7)
	_player.gear.equip("vest")
	var player_health := _player.health
	_enemy.command = {"guard": true, "aim_at": _player.bone_point("Spine2")}
	await _seconds(0.5)  # raises the gun and steadies it, as the player does
	_enemy.command = {"guard": true, "aim_at": _player.bone_point("Spine2"), "trigger_pressed": true}
	await _seconds(0.4)
	_check(_player.health < player_health, "a man with a gun can shoot the player (%.0f of %.0f left)" % [_player.health, _player.max_health])
	print("    the player was hit in the %s" % _player.last_hit.get("zone", "?"))
	_check(_player.last_hit.get("armour", "") == "vest", "and the vest takes its share")

	# --- and he fights with it on his own: draws, shoots, rests, reloads, spares a man who is down, puts it away when empty
	await _stage(8.0)
	Loadout.apply(_enemy, "armed")
	_enemy.command = {}
	_enemy.brain.skill = 1.0
	_enemy.brain.aggression = 1.0
	_enemy.gun.fired.connect(func(_s: Dictionary) -> void: _foe_shots += 1)
	_enemy.gun.reload_started.connect(func() -> void: _foe_reloads += 1)
	var tough := _player.max_health
	_player.max_health = 900.0
	_player.health = 900.0
	_player.gear.equip("vest")
	_foe_shots = 0
	_enemy.thinking = true
	await _seconds(1.0)
	_check(_enemy.gun.in_hand(), "an armed enemy draws his gun when the fight starts")
	await _seconds(7.0)
	_check(_foe_shots >= 2, "and fires it at the player (%d shots in 8 seconds)" % _foe_shots)
	_check(_foe_shots <= 14, "not like a machine gun (%d shots in 8 seconds)" % _foe_shots)
	_check(_player.health < 900.0, "and some of the rounds find him (%.0f of 900 left)" % _player.health)
	var distance := _enemy.global_position.distance_to(_player.global_position)
	_check(distance > 3.0 and distance < 12.0, "while he keeps his distance (%.1f m)" % distance)
	var before := _foe_shots
	_player.mode = Fighter.Mode.DOWN
	await _seconds(3.0)
	_check(_foe_shots == before, "he does not shoot a man who is lying down")
	_player.mode = Fighter.Mode.FREE
	_enemy.gun.magazine = 1
	_foe_reloads = 0
	await _seconds(6.0)
	_check(_foe_reloads >= 1, "he changes the magazine when it runs low")
	_enemy.gun.magazine = 0
	_enemy.gun.reserve = 0
	await _seconds(2.0)
	_check(not _enemy.gun.in_hand(), "with no rounds left he puts the gun away")
	_enemy.thinking = false
	_player.max_health = tough
	_player.recover_fully()

	# --- he does not see through walls, and he looks for cover when shot at
	await _stage(8.0)
	Loadout.apply(_enemy, "armed")
	_enemy.command = {}
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.6, 0.3)
	shape.shape = box
	wall.add_child(shape)
	_game.add_child(wall)
	wall.global_position = Vector3(0.0, 1.3, 5.0)
	_foe_shots = 0
	_enemy.thinking = true
	await _seconds(0.3)
	_check(not _enemy.brain.sees, "with a wall between them he does not see the player")
	_check(_foe_shots == 0, "and does not shoot at the wall")
	wall.global_position = Vector3(2.6, 1.3, 2.5)  # off to one side now: somewhere to hide
	await _seconds(0.2)
	var hide: Variant = _enemy.brain._find_cover(_player)
	_check(hide != null, "he finds a spot behind a wall that the player cannot see into")
	wall.queue_free()
	_enemy.thinking = false

	# --- stepping sideways with the gun up turns the legs, not the chest
	await _stage(8.0)
	_player.command = {"guard": true, "aim_at": _enemy.bone_point("Spine2"), "dir": Vector3(1.0, 0.0, 0.0)}
	await _seconds(0.8)
	var legs: LegTurn = _player._leg_turn
	_check(absf(legs.angle) > 0.7, "a sidestep turns the legs the way he goes (%.0f degrees)" % rad_to_deg(legs.angle))
	_player.command = {"move": Vector2.ZERO}
	await _seconds(0.8)
	_check(absf(legs.angle) < 0.1, "and they square up again when he stops")

	# --- the hands hold the gun and do not go through it
	await _stage(8.0)
	if not _player.gun.in_hand():
		_player.command = {"draw": true}
		await _seconds(1.2)
	_check(_player.gun.in_hand(), "the gun is in the hand for the hold test")
	var probe := HandProbe.new()
	probe.solid = GripSolid.from_triangles(GripSolid.gun_triangles(_player.gun.model), 0.0025, 0.04)
	probe.skin = GripSolid.hand_points(_player.get_node("Model"))
	probe.gun = _player.gun.model
	_player.skeleton().add_child(probe)
	for deg in [0, 40, -40]:
		var eye := _player.bone_point("Head")
		var aim := eye + Vector3(0.0, sin(deg_to_rad(deg)), -cos(deg_to_rad(deg))) * 6.0
		_player.command = {"guard": true, "aim_at": aim, "move": Vector2.ZERO}
		await _seconds(1.0)
		var worst := 0.0
		var where := ""
		for key: String in probe.depth:
			if probe.depth[key] > worst:
				worst = probe.depth[key]
				where = key
		_check(worst < 3.0, "aiming %+d degrees, no skin of either hand sinks more than 3 mm into the gun (deepest %.1f mm, %s)" % [deg, worst, where])
	_check(probe.depth.size() >= 30, "the probe watched every hand and finger bone (%d)" % probe.depth.size())
	probe.queue_free()
	_player.command = {}
	await _seconds(0.3)

	# --- holstering
	await _stage(8.0)
	_player.command = {"draw": true}
	await _seconds(0.1)
	_check(_player.gun.state == Firearm.State.HOLSTERING, "pressing 1 again lowers the gun")
	await _seconds(0.7)
	_check(_player.gun.state == Firearm.State.HOLSTERED and not _player.gun.in_hand(), "and it is back in the holster")

	print("%d checks, %d failed" % [_checks, _failures])
	print("TESTS OK" if _failures == 0 else "TESTS FAILED")
	quit(1 if _failures > 0 else 0)
