extends SceneTree
## The renderer, construction ghosts and command portraits share these models.
const Arsenal = preload("res://client/models/arsenal.gd")
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _inspect(model: Node3D, other: Node3D) -> float:
	var top := 0.0
	for child: MeshInstance3D in model.get_children():
		var twin := other.get_node(NodePath(child.name)) as MeshInstance3D
		var mesh := child.mesh
		_check(twin != child and twin.mesh == mesh, "Share meshes but keep independent transforms")
		var bounds := child.transform * mesh.get_aabb()
		_check(bounds.is_finite() and bounds.has_volume(), "Portrait needs a finite silhouette")
		top = maxf(top, bounds.end.y)
		var points := mesh.get_faces()
		var valid := not points.is_empty()
		for i in range(0, points.size(), 3):
			var normal := (points[i + 1] - points[i]).cross(points[i + 2] - points[i])
			if not normal.is_finite() or normal.length_squared() < 1e-16:
				valid = false
				break
		_check(valid, "%s / %s contains degenerate faces" % [model.name, child.name])
	return top


func _factory(model: Node3D, other: Node3D, tier: int) -> void:
	var trolley := model.get_node("Carrier") as MeshInstance3D
	Arsenal.animate(model, 0.0, true)
	_check(trolley.visible and not model.get_node("Shutter").visible, "Open the production bay")
	var initial := trolley.position
	Arsenal.animate(model, 0.52, true)
	_check(trolley.position.distance_to(initial) > 0.1, "A working factory advances its production line")
	_check(not other.get_node("Carrier").visible, "Another factory should still be idle")
	_check(model.has_node("Hoist") == (tier > 1), "Upgraded workshops need a gantry")
	Arsenal.animate(model, 1.0)
	_check(not trolley.visible and model.get_node("Shutter").visible, "Idle factories close the bay")


func _initialize() -> void:
	for kind in ["district", "factory"]:
		var height := 0.0
		for tier in range(1, 4):
			var model := Arsenal.building(kind, tier)
			var other := Arsenal.building(kind, tier)
			var top := _inspect(model, other)
			_check(top > height, "%s tier %d should have a taller silhouette" % [kind, tier])
			height = top
			if kind == "factory":
				_factory(model, other, tier)
			model.free()
			other.free()
	for kind in ["scout", "tank", "siege"]:
		var unit := Arsenal.vehicle(kind, true)
		var other := Arsenal.vehicle(kind, true)
		var enemy := Arsenal.vehicle(kind)
		_inspect(unit, other)
		_check(unit.get_node("Body").mesh != enemy.get_node("Body").mesh, "Faction paint was reused")
		unit.get_node("Turret").rotation.y = 1.0
		_check(is_zero_approx(other.get_node("Turret").rotation.y), "Other units turned with this turret")
		unit.free()
		other.free()
		enemy.free()
	print("Ironvale models: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)
