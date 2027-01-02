extends RefCounted
## Measures a model instead of asking for a table, so a building that does not
## exist yet gets a frame that fits under its roof and fires that sit on it.
## Results are kept for each kind, level and style.
##
##   facing  turns the building's own frame, front along +Z, into the model's
##   half    half the footprint in that frame, metres
##   plot    the part of the footprint that is land, as x and z. A building on the shore
##           has some, and one in the sea none. Its file says so with PLOT
##   top     the highest wall, without flags, masts and a file's LOOSE parts
##   fires   where flames sit when it burns, worst last
##   roofs   finished height over a grid of `across` by `deep` posts
const Arsenal = preload("res://client/models/arsenal.gd")
const Coat = preload("res://client/models/coat.gd")
const PITCH := 0.28
const INSET := 0.86
static var _known := {}


## Walls and gates change shape with their neighbours, so they are measured
## afresh, without roofs, and burn only where their file says.
static func of(model: Node3D, kind: String, level: int, style: String, radius: float, light := false) -> Dictionary:
	if light:
		var outline := _plot(model, _outline(model, level, INF))
		outline.fires = _fires(model, level)
		return outline
	var key := [kind, level, style]
	if not _known.has(key):
		_known[key] = _roofs(model, _plot(model, _outline(model, level, radius)), level)
	return _known[key]


static func _walls(model: Node3D) -> Array:
	var walls := []
	var free := Coat.loose(model)
	for part in model.get_children():
		if part is MeshInstance3D and part.visible and part.mesh and not Coat.is_loose(part, free):
			if part.mesh.get_surface_count() > 0 and part.mesh.surface_get_material(0) == Coat.stock():
				walls.append(part)
	return walls


# The cached frame must fit the gun at rest, whether the first model
# came from the shelf or has already turned to fire. Leave its aim alone.
static func _at_rest(part: MeshInstance3D) -> Transform3D:
	var pose := part.transform
	if part.name == &"Turret":
		pose.basis = Basis(Vector3.UP, Arsenal.REST)
	return pose


static func _outline(model: Node3D, _level: int, radius: float) -> Dictionary:
	# Models from their own file turn as a whole. The original thirteen turn each part.
	var facing := Basis.IDENTITY if model.has_meta("file") else Basis(Vector3.UP, Arsenal.YAW)
	var low := Vector3(INF, INF, INF)
	var high := -low
	for part: MeshInstance3D in _walls(model):
		var bounds: AABB = Transform3D(facing.inverse()) * _at_rest(part) * part.mesh.get_aabb()
		low = low.min(bounds.position)
		high = high.max(bounds.end)
	if high.y < low.y:
		low = Vector3(-0.3, 0, -0.3)
		high = Vector3(0.3, 0.5, 0.3)
	# Gun barrels reach past the plinth. The plot they stand on does not.
	var half := Vector2(maxf(-low.x, high.x), maxf(-low.z, high.z)).min(Vector2.ONE * radius * 0.86)
	return {"facing": facing, "half": half, "top": maxf(high.y, 0.12), "fires": [], "across": 0, "deep": 0, "roofs": []}


static func _plot(model: Node3D, seen: Dictionary) -> Dictionary:
	var file: GDScript = model.get_meta("file") if model.has_meta("file") else null
	seen.plot = file.get_script_constant_map().get("PLOT", Rect2(-seen.half, seen.half * 2.0)) if file else Rect2(-seen.half, seen.half * 2.0)
	return seen


static func _roofs(model: Node3D, seen: Dictionary, level: int) -> Dictionary:
	var half: Vector2 = seen.half * INSET
	var shapes := []
	for part: MeshInstance3D in _walls(model):
		shapes.append([part.mesh.generate_triangle_mesh(), _at_rest(part).affine_inverse() * Transform3D(seen.facing)])
	var above := func(x: float, z: float) -> float:
		var best := 0.0
		for shape: Array in shapes:
			var into: Transform3D = shape[1]
			var hit: Dictionary = shape[0].intersect_ray(into * Vector3(x, 10.0, z), into.basis * Vector3.DOWN)
			if not hit.is_empty():
				best = maxf(best, (into.affine_inverse() * hit.position).y)
		return best
	seen.across = maxi(2, roundi(half.x * 2.0 / PITCH) + 1)
	seen.deep = maxi(2, roundi(half.y * 2.0 / PITCH) + 1)
	for i: int in seen.across:
		for k: int in seen.deep:
			var x := lerpf(-half.x, half.x, float(i) / (seen.across - 1))
			var z := lerpf(-half.y, half.y, float(k) / (seen.deep - 1))
			# The lowest of a small cluster keeps posts from poking through a slope.
			var roof := INF
			for near: Vector2 in [Vector2.ZERO, Vector2(0.05, 0.05), Vector2(-0.05, -0.05)]:
				roof = minf(roof, above.call(x + near.x, z + near.y))
			seen.roofs.append(snappedf(maxf(0.0, roof - 0.03), 0.01))
	seen.fires = _fires(model, level)
	if seen.fires.is_empty():
		# Spread around the front first, where the camera sees them, and end on
		# the highest roof.
		for at: Vector2 in [Vector2(0.58, 0.30), Vector2(-0.50, 0.42), Vector2(0.10, -0.25)]:
			var x := at.x * half.x
			var z := at.y * half.y
			seen.fires.append(Vector3(x, maxf(0.12, above.call(x, z)) - 0.02, z))
	return seen


static func _fires(model: Node3D, level: int) -> Array:
	var file: GDScript = model.get_meta("file") if model.has_meta("file") else null
	if file and file.get_script_method_list().any(func(method: Dictionary) -> bool: return method.name == "fires"):
		return file.fires(level)
	return []
