class_name Firearm
extends Node3D
## A gun in a man's hand: drawing it, aiming, firing, reloading, holstering, how many rounds are left, where each
## round goes and what it does when it gets there. How the gun behaves (rounds, spread, recoil, damage) is in
## game/data/weapons.json; how the body holds it is AimPose; how it looks is GunModel.
##
## It lives inside the skeleton, so its position is in the skeleton's space, the same numbers the bones use.
## In plain words, for the owner:
## * The left button fires, the right button aims. Aiming steadies the shot and the camera moves in.
## * Every shot leaves the muzzle in a straight line towards the middle of the picture, bent a little by the spread
##   (how steady the shot is: aiming and standing still are best; running and a long burst are worst).
## * The line is stopped by the first wall or body part it meets. The part decides the damage: head shots hurt most.

signal fired(shot: Dictionary)  ## a round left the barrel
signal dry_fired  ## the trigger was pulled on an empty gun
signal reload_started
signal reloaded
signal state_changed(state: int)

enum State { HOLSTERED, DRAWING, READY, RELOADING, HOLSTERING }

## Hip fire is wildly wide beyond this distance; used only to scale the crosshair on screen.
const CAMERA_FAR := 200.0

var weapon_name := "pistol"
var shooter: Fighter
var spec: Dictionary
var state := State.HOLSTERED
var state_time := 0.0
var magazine := 0  ## rounds in the gun, the one in the chamber included
var reserve := 0  ## spare rounds in the pouches
var aiming := false
var aim_amount := 0.0  ## 0 gun low, 1 gun up at the eye
var ready_amount := 0.0  ## 0 in the holster, 1 in the hand
var bloom := 0.0  ## degrees of extra spread from the last shots
var since_shot := 10.0
var recoil_pose := 0.0  ## the gun's kick, 1 at the shot and dying away
var last_shot: Dictionary = {}
var shots_fired := 0
var model: Node3D
var torch_shadows := true

var _cooldown := 0.0
var _dry_clicks := 0
var _dry_age := 10.0
var _step := 0  ## which sounds of the reload have played
var _reload_total := 1.0
var _chambered_round := false


func _ready() -> void:
	spec = Weapons.spec(weapon_name)
	model = GunModel.build(weapon_name)
	add_child(model)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placed afresh every frame by AimPose, in the skeleton's space
	refill()


## Full magazine (and a round in the chamber) and all the spare rounds.
func refill() -> void:
	magazine = int(spec.magazine) + 1
	reserve = int(spec.reserve)


## Fits a small light on the gun's rail, and returns its glass (so the torch can make it glow).
func mount_light() -> MeshInstance3D:
	return GunModel.mount_light(model)


func in_hand() -> bool:
	return state != State.HOLSTERED


func is_empty() -> bool:
	return magazine <= 0


## The gun is in the hand and not busy: it can be fired.
func can_fire() -> bool:
	return state == State.READY and _cooldown <= 0.0 and shooter.mode == Fighter.Mode.FREE


## A part of the model (a marker such as "Muzzle" or "GripR") in the gun's own space.
func marker(label: String) -> Transform3D:
	var node := model.get_node_or_null(label) as Node3D
	return node.transform if node != null else Transform3D.IDENTITY


func muzzle_point() -> Vector3:
	return (model.get_node("Muzzle") as Node3D).global_position


## How many seconds the current (or the last) reload takes.
func reload_time() -> float:
	return _reload_total


## How far through the reload it is, 0 to 1 (0 when not reloading).
func reload_progress() -> float:
	return clampf(state_time / _reload_total, 0.0, 1.0) if state == State.RELOADING else 0.0


## The spread of the next shot, in degrees: a cone around where the gun points.
func spread_now() -> float:
	var s: Dictionary = spec.spread
	var base := lerpf(float(s.hip), float(s.aim), aim_amount)
	var moving := clampf(shooter.speed / Fighter.JOG, 0.0, 1.0) * float(s.move) * lerpf(1.0, 0.35, aim_amount)
	return base + moving + bloom


## Called every physics step by the man who carries it, with what he wants to do (see Fighter._intent).
func update(delta: float, wanted: Dictionary) -> void:
	state_time += delta
	since_shot += delta
	_dry_age += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	bloom = maxf(0.0, bloom - float(spec.spread.recover) * delta)
	recoil_pose *= exp(-float(spec.recoil.recover) * delta)
	var free := shooter.mode == Fighter.Mode.FREE
	if free and wanted.get("draw", false):
		match state:
			State.HOLSTERED:
				_go(State.DRAWING)
			State.READY, State.DRAWING, State.RELOADING:
				_go(State.HOLSTERING)
	match state:
		State.DRAWING:
			if state_time >= float(spec.draw):
				_go(State.READY)
		State.HOLSTERING:
			if state_time >= float(spec.holster):
				_go(State.HOLSTERED)
		State.RELOADING:
			_reload_step()
	aiming = state == State.READY and free and bool(wanted.get("guard", false))
	aim_amount = move_toward(aim_amount, 1.0 if aiming else 0.0, delta * 8.0)
	match state:
		State.HOLSTERED:
			ready_amount = 0.0
		State.DRAWING:
			ready_amount = smoothstep(0.0, 1.0, state_time / float(spec.draw))
		State.HOLSTERING:
			ready_amount = 1.0 - smoothstep(0.0, 1.0, state_time / float(spec.holster))
		_:
			ready_amount = 1.0
	if state != State.READY or not free:
		return
	var pulled: bool = wanted.get("trigger_pressed", false)
	var held: bool = wanted.get("trigger", false)
	if (pulled or (bool(spec.auto) and held)) and _cooldown <= 0.0:
		if magazine > 0:
			_shoot()
		elif pulled:
			_dry_fire()
	if wanted.get("reload", false) and _can_reload():
		_begin_reload()


func _go(next: State) -> void:
	if state == next:
		return
	state = next
	state_time = 0.0
	if next == State.DRAWING:
		Sfx.play("gun_draw", global_position)
	elif next == State.HOLSTERED:
		Sfx.play("gun_holster", global_position)
	state_changed.emit(next)


func _can_reload() -> bool:
	return state == State.READY and reserve > 0 and magazine < int(spec.magazine) + 1


func _dry_fire() -> void:
	_cooldown = 0.22
	Sfx.play("gun_dry", muzzle_point())
	dry_fired.emit()
	# a second click on an empty gun with rounds in the pouch is "reload"
	_dry_clicks = _dry_clicks + 1 if _dry_age < 1.2 else 1
	_dry_age = 0.0
	if _dry_clicks >= 2 and reserve > 0:
		_dry_clicks = 0
		_begin_reload()


func _begin_reload() -> void:
	_chambered_round = magazine > 0
	_reload_total = float(spec.reload if _chambered_round else spec.reload_empty)
	_step = 0
	_go(State.RELOADING)
	reload_started.emit()


## The sounds fall at set moments of the reload; the rounds go in at the end.
func _reload_step() -> void:
	var t := state_time / _reload_total
	if _step == 0 and t >= 0.28:
		_step = 1
		Sfx.play("gun_mag_out", global_position)
	elif _step == 1 and t >= 0.72:
		_step = 2
		Sfx.play("gun_mag_in", global_position)
	elif _step == 2 and t >= 0.86 and not _chambered_round:
		_step = 3
		Sfx.play("gun_slide", global_position)
	if state_time >= _reload_total:
		var room := int(spec.magazine) + (1 if _chambered_round else 0) - magazine
		var taken := mini(maxi(room, 0), reserve)
		magazine += taken
		reserve -= taken
		_go(State.READY)
		reloaded.emit()


## The man holding the gun was hit: his aim is thrown off.
func on_hit(damage: float) -> void:
	bloom = minf(bloom + 0.8 + damage * 0.05, float(spec.spread.bloom_max) * 1.5)


func _shoot() -> void:
	magazine -= 1
	shots_fired += 1
	since_shot = 0.0
	_cooldown = float(spec.rate)
	var muzzle := muzzle_point()
	var way := shooter.aim_point() - muzzle
	if way.length() < 1.5:  # aiming at something an arm's length away: the camera's own direction is steadier
		way = shooter.aim_direction()
	var dir := _scatter(way.normalized(), spread_now())
	var space := get_world_3d().direct_space_state
	var shoulders := (shooter.bone_point("LeftArm") + shooter.bone_point("RightArm")) * 0.5
	# a wall between the man's shoulders and the end of his barrel (a gun pushed into a corner) takes the round at once
	var behind := Ballistics.trace(space, shoulders, (muzzle - shoulders).normalized(), shoulders.distance_to(muzzle), [shooter])
	var result := behind if behind.kind == "world" else Ballistics.trace(space, muzzle, dir, float(spec.range), [shooter])
	var shot := {"muzzle": muzzle, "direction": dir, "result": result, "spread": spread_now(), "hit": {}}
	var kind := "none"
	if result.kind == "body":
		kind = _hit_body(result, dir, shot)
	elif result.kind == "world":
		kind = _surface_of(result.collider)
	shot["surface"] = kind
	last_shot = shot
	bloom = minf(bloom + float(spec.spread.bloom), float(spec.spread.bloom_max))
	recoil_pose = 1.0
	Sfx.play("shot_" + weapon_name, muzzle)
	_near_misses(muzzle, dir, float(result.distance), result)
	var host := shooter.get_parent()
	GunEffects.muzzle_flash(host, self)
	GunEffects.eject_casing(host, self)
	if result.kind != "none":
		GunEffects.impact(host, result, kind, dir)
		Sfx.play("impact_" + kind, result.point)
	if shooter.camera != null:
		var r: Dictionary = spec.recoil
		shooter.camera.recoil(float(r.pitch) * randf_range(0.8, 1.2), float(r.yaw) * randf_range(-1.0, 1.0))
	shooter.kick_back(0.5)
	fired.emit(shot)


## How much of its force a round still has after `distance` metres: all of it up to the first number of the gun's
## "falloff", then fading to the last number by the second.
func carry(distance: float) -> float:
	var falloff: Array = spec.falloff
	var near := float(falloff[0])
	var far := float(falloff[1])
	return 1.0 if distance <= near else lerpf(1.0, float(falloff[2]), clampf((distance - near) / (far - near), 0.0, 1.0))


func _hit_body(result: Dictionary, dir: Vector3, shot: Dictionary) -> String:
	var victim: Fighter = result.fighter
	var zone: String = result.zone
	var distance: float = result.distance
	var damage := float(spec.damage) * carry(distance) * float(spec.zones.get(zone, 1.0))
	var flat := Vector3(dir.x, 0.0, dir.z)
	var away := flat.normalized() if flat.length() > 0.05 else (victim.global_position - shooter.global_position).normalized()
	var hit := {"move": "shot", "damage": damage, "push": spec.push, "stun": spec.stun, "region": Fighter.ZONE_REGION[zone],
		"zone": zone, "point": result.point, "direction": away, "heavy": false, "attacker": shooter, "ranged": true,
		"penetration": spec.penetration, "height_fraction": result.height_fraction, "weapon": weapon_name, "distance": distance}
	victim.receive(shooter, hit)
	shot["hit"] = victim.last_hit if victim.last_hit.get("distance", -1.0) == distance else {}
	return "armour" if str(shot.hit.get("armour", "")) != "" else "flesh"


## What a wall is made of: a body in the scene can say ("surface" metadata); otherwise it is concrete.
func _surface_of(collider: Object) -> String:
	if collider is Node and (collider as Node).has_meta("surface"):
		return str((collider as Node).get_meta("surface"))
	return "concrete"


## A round that passes close to another man is heard cracking by.
func _near_misses(muzzle: Vector3, dir: Vector3, reach: float, result: Dictionary) -> void:
	for f: Fighter in Fighter.roster:
		if f == shooter or f.camera == null or (result.kind == "body" and result.fighter == f):
			continue
		var ear := f.bone_point("Head")
		var along := clampf((ear - muzzle).dot(dir), 0.0, reach)
		var closest := muzzle + dir * along
		if closest.distance_to(ear) < 2.5 and along > 1.0:
			Sfx.play("bullet_whiz", closest)


## Turns a direction by a random angle inside a cone of `degrees` (most shots near the middle).
func _scatter(dir: Vector3, degrees: float) -> Vector3:
	var angle := deg_to_rad(degrees) * sqrt(randf())
	var around := randf() * TAU
	var across := dir.cross(Vector3.UP)
	if across.length() < 0.01:
		across = dir.cross(Vector3.RIGHT)
	across = across.normalized()
	var up := across.cross(dir).normalized()
	var offset := (across * cos(around) + up * sin(around)) * tan(angle)
	return (dir + offset).normalized()
