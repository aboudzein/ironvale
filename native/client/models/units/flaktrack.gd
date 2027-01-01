extends RefCounted
## Flak Track: a light tracked hull with a small open mount, whose two barrels point
## at the sky. An ordinary vehicle of three parts, so ranks.gd drives it like a Tank.
const Forge = preload("res://client/models/forge.gd")
const Gear = preload("res://client/models/running_gear.gd")
const CONTACT := 0.34
## Refits give it a second and a third mark.
const LEVELS := 3
const MOUNT := Vector3(-0.09, 0.19, 0)

static var _meshes := {}


static func create(team: Color, style := "vale", level := 1) -> Node3D:
	var key := [team, style, level]
	if not _meshes.has(key):
		var hull := Kit.new(team, level)
		hull._hull()
		var mount := Kit.new(team, level)
		mount._mount()
		var tracks := Kit.new(team, level)
		tracks.gear("tank", style != "cinder")
		_meshes[key] = {"Body": hull.finish(), "Turret": mount.finish(), "Gear": tracks.finish()}
	var model := Node3D.new()
	model.name = "FlakTrack"
	for part: String in _meshes[key]:
		var node := MeshInstance3D.new()
		node.name = part
		node.mesh = _meshes[key][part]
		model.add_child(node)
	model.get_node(^"Turret").position = MOUNT
	return model


static func animate(model: Node3D, state: Dictionary, time: float, _dt: float) -> void:
	model.get_node(^"Turret").rotation.y = state.get("aim", 0.0)
	Gear.drive(model, state.get("walked", 0.0), state.get("speed", 0.0), 1.0 - smoothstep(0.0, 0.20, state.get("shot_age", 100.0)), time)


static func portrait(model: Node3D) -> void:
	model.rotation.y = PI


class Kit extends Gear:
	func _hull() -> void:
		box(Vector3(0, 0.13, 0), Vector3(0.6, 0.12, 0.28), coat)

	func _mount() -> void:
		for s: float in [-1.0, 1.0]:
			tube(Vector3(0, 0.05, s * 0.05), Vector3(0.18, 0.26, s * 0.05), 0.012, GUNMETAL, 8)
