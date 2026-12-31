extends RefCounted
## Each model combines a fixed body with individually moving mechanisms.
## Generated meshes can be shared by all units with the same paint and loadout.

const Forge = preload("res://client/models/forge.gd")
const Industry = preload("res://client/models/industry.gd")
const Defense = preload("res://client/models/defense.gd")
const Works = preload("res://client/models/works.gd")
const Quarters = preload("res://client/models/quarters.gd")
const Vehicle = preload("res://client/models/vehicles.gd")
const YAW := -0.47
const UP := Vector3.UP
const ZERO := Vector3.ZERO
static var _cache := {}


static func building(kind: String, level: int = 1, tint: Color = Color.WHITE) -> Node3D:
	var team := Forge.BLUE if tint == Color.WHITE else tint
	var key := "structure/%s/%d/%s" % [kind, level, team.to_html(false)]
	if not _cache.has(key):
		_cache[key] = _structure(kind, level, team)
	return _spawn(kind, _cache[key])


static func vehicle(kind: String, friendly: bool = false) -> Node3D:
	var team := Forge.BLUE if friendly else Forge.CRIMSON
	var key := "vehicle/%s/%s" % [kind, friendly]
	if not _cache.has(key):
		var chassis := Vehicle.new(team)
		chassis.chassis(kind, friendly)
		var turret := Vehicle.new(team)
		turret.turret(kind, friendly)
		var mount := Vector3(-0.02, 0.361 if kind == "scout" else 0.327, 0)
		_cache[key] = [_part("Body", chassis), _part("Turret", turret, mount)]
	return _spawn(kind, _cache[key])


static func _part(label: String, assembly: Forge, pos := ZERO, yaw := 0.0) -> Dictionary:
	return {"name": label, "mesh": assembly.finish(), "pos": pos, "yaw": yaw}


static func _structure(kind: String, level: int, team: Color) -> Array:
	if kind == "district":
		var quarters := Quarters.new(team, level)
		quarters.district()
		return [_part("Body", quarters, ZERO, YAW)]
	if kind == "factory":
		var shell := Works.new(team, level)
		shell.factory()
		var shutter := Works.new(team, level)
		shutter.shutter()
		var carrier := Works.new(team, level)
		carrier.carrier()
		var parts := [_part("Body", shell, ZERO, YAW), _part("Shutter", shutter, ZERO, YAW),
			_part("Carrier", carrier, ZERO, YAW)]
		if level >= 2:
			var hoist := Works.new(team, level)
			hoist.hoist()
			parts.append(_part("Hoist", hoist, ZERO, YAW))
		return parts
	if kind in ["hq", "power", "refinery"]:
		var shell := Industry.new(team, level)
		var detail := Industry.new(team, level)
		match kind:
			"hq":
				shell.headquarters()
				detail.radar()
				var pivot := Vector3(0.033, 1.223, -0.244).rotated(UP, YAW)
				return [_part("Body", shell, ZERO, YAW), _part("Radar", detail, pivot, 0.41)]
			"refinery":
				shell.refinery()
				detail.crane()
				var pivot := Vector3(-0.389, 0.854, 0.048).rotated(UP, YAW)
				return [_part("Body", shell, ZERO, YAW), _part("Crane", detail, pivot, YAW)]
			"power":
				shell.power()
				detail.turbine()
				var axis := Basis(UP, YAW)
				var rotor := _part("FanLeft", detail, axis * Vector3(-0.269, 0.999, -0.105))
				var mirror := rotor.duplicate()
				mirror.name = "FanRight"
				mirror.pos = axis * Vector3(0.269, 0.999, -0.105)
				return [_part("Body", shell, ZERO, YAW), rotor, mirror]
	var base := Defense.new(team, level)
	if kind == "tesla":
		base.coil()
		return [_part("Body", base, ZERO, YAW)]
	base.platform()
	var weapon := Defense.new(team, level)
	if kind == "missile":
		weapon.missiles()
	else:
		weapon.cannon()
	return [_part("Body", base, ZERO, YAW), _part("Turret", weapon, UP * 0.378)]


static func _spawn(kind: String, parts: Array) -> Node3D:
	var model := Node3D.new()
	model.name = kind.capitalize().replace(" ", "")
	for part in parts:
		var instance := MeshInstance3D.new()
		instance.name = part.name
		instance.mesh = part.mesh
		instance.visible = part.name != "Carrier"
		instance.position = part.pos
		instance.rotation.y = part.yaw
		model.add_child(instance)
	return model


static func animate(model: Node3D, sim_time: float, active: bool = false) -> void:
	if model.get_child_count() == 1:
		return
	var gate := model.get_node_or_null("Shutter") as Node3D
	if gate:
		var carrier := model.get_node("Carrier") as Node3D
		var hoist := model.get_node_or_null("Hoist") as Node3D
		var travel := sin(sim_time * 2.14) if active else 0.0
		gate.visible = not active
		carrier.visible = active
		carrier.position = carrier.basis.z * (0.441 + travel * 0.225)
		if hoist:
			hoist.position = hoist.basis.z * (-0.099 + travel * 0.305)
		return
	var fan := model.get_node_or_null("FanLeft") as Node3D
	if fan:
		fan.rotation.y = sim_time * 2.5
		model.get_node("FanRight").rotation.y = -fan.rotation.y
		return
	var radar := model.get_node_or_null("Radar") as Node3D
	if radar:
		radar.rotation.y = sim_time * 0.87 + 0.41
		return
	var crane := model.get_node_or_null("Crane") as Node3D
	if crane:
		crane.rotation.y = YAW + 0.29 * sin(sim_time * 0.66)
