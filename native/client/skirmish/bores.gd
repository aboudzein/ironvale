extends RefCounted
## Finds where a gun's barrels end by measuring its model, so flashes and tracers
## leave the real muzzles of any turret, including ones that do not exist yet.
## Every armament points along its own +X.
const Terrain = preload("res://game/terrain.gd")
const TIP := 0.03
## Barrels closer together than this fire as one.
const APART := 0.035
static var _known := {}


## Muzzles in the turret's own frame, from one side to the other.
static func of(turret: Mesh) -> PackedVector3Array:
	if _known.has(turret):
		return _known[turret]
	var far := turret.get_aabb().end.x - TIP
	var tips: Array[Vector3] = []
	for surface in turret.get_surface_count():
		for point: Vector3 in turret.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if point.x > far:
				tips.append(point)
	tips.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	var found := PackedVector3Array()
	var start := 0
	for i in range(1, tips.size() + 1):
		if i == tips.size() or tips[i].z - tips[i - 1].z > APART:
			var box := AABB(tips[start], Vector3.ZERO)
			for k in range(start, i):
				box = box.expand(tips[k])
			found.append(Vector3(far + TIP, box.get_center().y, box.get_center().z))
			start = i
	_known[turret] = found
	return found


## Map angles are measured on the squashed map, where a circle on the ground is
## an ellipse. Models turn on the ground itself.
static func yaw(angle: float) -> float:
	return -atan2(sin(angle) / Terrain.ASPECT, cos(angle))


static func bearing(from: Vector2, to: Vector2) -> float:
	return -((to - from) * Terrain.GROUND).angle()
