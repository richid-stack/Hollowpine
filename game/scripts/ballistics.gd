class_name Ballistics
extends RefCounted
## Where a bullet goes. It travels in a straight line and stops at the first wall or part of a body it meets. A body is
## a set of capsules along the skeleton (head, neck, chest, belly, pelvis, arms, legs) so that a bullet that passes
## beside a man's shoulder misses him, and a head shot is a head shot.


## Where a ray meets a capsule (the points `a` to `b`, thickened by `r`): the distance along the ray, or -1 if it misses.
static func ray_capsule(origin: Vector3, dir: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a
	var oa := origin - a
	var baba := ba.dot(ba)
	if baba < 0.000001:
		return _ray_sphere(origin, dir, a, r)
	var bard := ba.dot(dir)
	var baoa := ba.dot(oa)
	var rdoa := dir.dot(oa)
	var oaoa := oa.dot(oa)
	var k := baba - bard * bard
	var b2 := baba * rdoa - baoa * bard
	var c := baba * oaoa - baoa * baoa - r * r * baba
	if absf(k) < 0.000001:  # running along the capsule: only its end caps can be hit
		var best := minf(_pos(_ray_sphere(origin, dir, a, r)), _pos(_ray_sphere(origin, dir, b, r)))
		return best if best < 1e11 else -1.0
	var h := b2 * b2 - k * c
	if h < 0.0:
		return -1.0
	var t := (-b2 - sqrt(h)) / k
	var y := baoa + t * bard
	if y > 0.0 and y < baba:
		return t if t >= 0.0 else -1.0
	var centre := a if y <= 0.0 else b
	return _ray_sphere(origin, dir, centre, r)


static func _pos(t: float) -> float:
	return t if t >= 0.0 else 1e12


static func _ray_sphere(origin: Vector3, dir: Vector3, centre: Vector3, r: float) -> float:
	var oc := origin - centre
	var b := dir.dot(oc)
	var c := oc.dot(oc) - r * r
	var h := b * b - c
	if h < 0.0:
		return -1.0
	var t := -b - sqrt(h)
	return t if t >= 0.0 else -1.0


## The nearest thing a shot from `from` along `dir` (a unit vector) hits within `reach` metres.
## Returns {"kind": "none"|"world"|"body", "distance", "point", "normal", and for a body "fighter", "zone", "height_fraction",
## for the world "collider"}. Men in `ignore` are skipped (the shooter).
static func trace(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float, ignore: Array = []) -> Dictionary:
	var result := {"kind": "none", "distance": reach, "point": from + dir * reach, "normal": -dir}
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * reach)
	var skip: Array[RID] = []
	for f: Fighter in Fighter.roster:
		skip.append(f.get_rid())  # bodies are tested through their capsules below, not their walking collider
	query.exclude = skip
	query.collision_mask = 1
	var world := space.intersect_ray(query)
	if not world.is_empty():
		result = {"kind": "world", "distance": from.distance_to(world.position), "point": world.position,
			"normal": world.normal, "collider": world.collider}
	for f: Fighter in Fighter.roster:
		if f in ignore or not is_instance_valid(f):
			continue
		var hit := f.trace_body(from, dir, float(result.distance))
		if not hit.is_empty():
			result = {"kind": "body", "distance": hit.distance, "point": hit.point, "normal": hit.normal,
				"fighter": f, "zone": hit.zone, "height_fraction": hit.height_fraction}
	return result
