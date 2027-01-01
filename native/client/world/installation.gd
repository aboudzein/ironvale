extends Node3D
## A transient service rig. Its clock is driven by a construction event for a
## structure and the saved, authoritative job progress for a vehicle refit.
const Rig = preload("res://client/models/service_rig.gd")
const Coat = preload("res://client/models/coat.gd")
static var _parts := {}
var _fresh: Coat
var _worn: Coat
var _old: Node3D
var _height := 0.0
var _mast: MeshInstance3D
var _lift: MeshInstance3D
var _tools: Array[MeshInstance3D] = []
var _arcs: Array[MeshInstance3D] = []


func _piece(kind: String) -> MeshInstance3D:
	if not _parts.has(kind):
		var forge := Rig.new()
		forge.call(kind)
		_parts[kind] = forge.finish()
	var piece := MeshInstance3D.new()
	piece.mesh = _parts[kind]
	piece.name = kind.capitalize()
	add_child(piece)
	return piece


# Both finishes wear a shared coat for the length of the job. It keeps the
# original weathering, optics and gear motion.
func _coat(model: Node3D) -> Coat:
	for child in model.get_children():
		if child is MeshInstance3D and child.name != "Contact" and Coat.worn(child.get_active_material(0)):
			var bounds: AABB = child.transform * child.mesh.get_aabb()
			_height = maxf(_height, bounds.end.y)
	return Coat.new(model, 1.3, false, 7.5, true)


func setup(fresh: Node3D, old: Node3D, span: Vector2, yaw: float) -> void:
	name = "ServiceRig"
	_fresh = _coat(fresh)
	_old = old
	if old:
		_worn = _coat(old)
	rotation.y = yaw
	scale = Vector3(span.x, minf(1.0, span.x), span.y)
	_height = maxf(0.18, _height + 0.025)
	_piece("rails")
	_mast = _piece("mast")
	_lift = _piece("platform")
	for side in [-1,1]:
		var tool := _piece("carriage")
		tool.rotation.y = PI if side < 0 else 0.0
		var sparks := _piece("spatter")
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arcs.append(sparks)
		_tools.append(tool)


func advance(u: float, time: float) -> void:
	var work := smoothstep(0.06, 0.88, u)
	var cut := lerpf(-0.03, _height, work)
	_fresh.rise(cut, cut)
	if _worn:
		_worn.rise(cut, cut, Coat.WHOLE, Coat.OLD)
	var extend := smoothstep(0.0,0.12,u) * (1.0 - smoothstep(0.87,1.0,u))
	var top := (_height + 0.09) / scale.y
	_mast.scale.y = maxf(0.01, top * extend)
	_lift.position.y = 0.09 + maxf(0.0, (cut / scale.y) - 0.09) * extend
	for i in 2:
		var side := -1 if i == 0 else 1
		var pass_z := sin(u * TAU * 2.6 + i * PI) * 0.84
		var p := Vector3(1.022 * side, _lift.position.y + 0.074, pass_z)
		_tools[i].position = p
		var weld := _arcs[i]
		weld.visible = u > 0.08 and u < 0.80 and sin(time * 31.0 + i) > -0.27
		weld.position = p - Vector3.RIGHT * (0.29 * side)
		weld.rotation = Vector3(time * 21, PI if i == 0 else 0.0, sin(time * 6.0))
		weld.scale = Vector3.ONE * (1.1 + 0.53 * sin(time * 53.0 + i))


func finish() -> void:
	_fresh.off()
	if _old:
		_old.free()
