extends SceneTree
## The renderer, construction ghosts and command portraits share these models.
const Harvester = preload("res://client/models/harvester.gd")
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
	var product := Arsenal.vehicle("tank", true)
	model.add_child(product)
	var gate := model.get_node("Shutter")
	var roof := model.get_node("RoofC")
	var parked: Transform3D = roof.transform
	Arsenal.production(model, 0.12, "tank", 1.0, product)
	_check(trolley.visible and not gate.visible, "Open the production bay")
	_check(not roof.transform.is_equal_approx(parked), "Roof never retracted over the assembly line")
	var initial := trolley.position
	Arsenal.production(model, 0.62, "tank", 3.0, product)
	var suspended: Vector3 = product.get_node("Turret").position
	var tool: Transform3D = model.get_node("Upper0").transform
	Arsenal.production(model, 0.62, "tank", 3.0, product)
	_check(model.get_node("Upper0").transform == tool, "Paused robot arm drifted")
	Arsenal.production(model, 1.0, "tank", 6.0, product)
	_check(product.visible and product.get_node("Turret").visible, "Finished workpiece hidden")
	_check(not product.get_node("Turret").position.is_equal_approx(suspended), "Turret never settled onto its mount")
	_check(trolley.position.distance_to(initial) > 0.4, "A working factory advances its production line")
	_check(not other.get_node("Carrier").visible, "Another factory should still be idle")
	_check(model.has_node("Hoist") == (tier > 1), "Upgraded workshops need a gantry")
	Arsenal.production(model, 0.0, "", 7.5, null)
	_check(not trolley.visible and gate.visible and roof.transform.is_equal_approx(parked), "Idle factories close the bay")


## One of the numbers a truck's parts are swung by on the GPU.
func _told(truck: Node3D, part: String, key: String) -> Variant:
	return truck.get_node(part).get_instance_shader_parameter(key)


func _harvester(tier: int) -> void:
	var truck := Harvester.create(tier)
	var other := Harvester.create(tier)
	_inspect(truck, other)
	_check(truck.get_child_count() <= 2, "An ore truck takes more than two draw calls and a shadow")
	# The bed's angle, the gate's, the boom's and the ram's.
	var rest: Vector4 = _told(truck, "Body", "tools")
	_check(not truck.get_node("Load").visible, "Empty harvester carries a load")
	Harvester.animate(truck, 1.2, 0.0, "loading", 0.5, 0.5, 4.0)
	_check(_told(truck, "Body", "tools").z < rest.z - 0.1 and _told(truck, "Load", "strength") > 0.9, "Mining head did not engage")
	_check(_told(truck, "Body", "run").y > 1.0 and _told(truck, "Body", "run").z > 0.0, "Cutter and belt stand still over the ore")
	_check(truck.get_node("Load").visible and not other.get_node("Load").visible, "Shared meshes leaked cargo between trucks")
	Harvester.animate(truck, 1.2, 0.7, "returning", 0.3, 1.0, 6.0)
	_check(_told(truck, "Load", "strength") == 0.0 and _told(truck, "Load", "fill") == 1.0, "Laden truck spilled ore on the road")
	_check(is_equal_approx(_told(truck, "Body", "run").x, 1.2) and _told(truck, "Body", "ride") != Vector4(0, 0, 0, 255), "Wheels or springs ignore the road")
	Harvester.animate(truck, 0.0, 0.0, "unloading", 0.5, 0.5, 9.0)
	var tipping: Vector4 = _told(truck, "Body", "tools")
	_check(tipping.x > 0.5 and _told(truck, "Load", "strength") > 0.5, "Bed did not tip into the grate")
	_check(tipping.y < -tipping.x and _told(truck, "Body", "run").w > 0.1, "Gate or ram does not follow the bed")
	_check(is_equal_approx(_told(truck, "Load", "tilt"), tipping.x) and _told(truck, "Load", "ride") == _told(truck, "Body", "ride"), "The ore leaves its bed")
	Harvester.animate(truck, 0.0, 0.0, "unloading", 0.5, 0.5, 9.0)
	_check(tipping == _told(truck, "Body", "tools"), "Dump mechanism moved while paused")
	Harvester.animate(truck, 0.0, 0.0, "outbound", 0.0, 0.0, 10.0)
	_check(_told(truck, "Body", "tools") == rest and not truck.get_node("Load").visible, "Empty bed did not reset")
	truck.free()
	other.free()


func _repaint() -> void:
	const Forge = preload("res://client/models/forge.gd")
	const Union = preload("res://client/models/cinder_forge.gd")
	var piece := Forge.new(Union.CRIMSON)
	piece.box(Vector3.ZERO, Vector3.ONE, Color.WHITE)
	var stock := piece.finish()
	var painted := Union.repaint(stock)
	_check(painted != stock and Union.repaint(stock) == painted, "Reuse the Union finish on a shared mesh")
	var original: WeakRef = weakref(stock)
	var copy: WeakRef = weakref(painted)
	stock = null
	painted = null
	_check(not original.get_ref() and not copy.get_ref(), "Repainting must not keep a temporary mesh or its copy alive")


func _initialize() -> void:
	_repaint()
	for tier in range(1, 4):
		_harvester(tier)
		for kind in ["radar", "shield", "barrage", "gatling", "mortar"]:
			var model := Arsenal.building(kind, tier)
			var other := Arsenal.building(kind, tier)
			_inspect(model, other)
			Arsenal.animate(model, 1.0, 0.0)
			Arsenal.animate(model, 1.1, 0.1)
			if kind in ["radar", "shield"]:
				var pivot := "Antenna" if kind == "radar" else "Rotor"
				var pose: Transform3D = model.get_node(pivot).transform
				_check(pose != other.get_node(pivot).transform, "Station failed to rotate independently")
				Arsenal.animate(model, 1.1, 0.1)
				_check(pose == model.get_node(pivot).transform, "Station moved while paused")
			else:
				var turret := model.get_node("Turret")
				_check(turret.get_meta("spin") > 0.0 and not other.get_node("Turret").has_meta("spin"), "Shared firing state")
				var spin: float = turret.get_meta("spin")
				Arsenal.animate(model, 1.1, 0.1)
				_check(turret.get_meta("spin") == spin, "Paused barrel moved")
			model.free()
			other.free()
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
