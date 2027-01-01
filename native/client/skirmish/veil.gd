extends Node3D
## The dark shimmer along the edge of each of the player's working Veil Towers. It
## goes up when the tower gets power and drops in the moment it loses it. The
## Union's towers are never drawn: a veil nobody knows about is the point of one.
const Camera = preload("res://client/input/camera.gd")
const Cinder = preload("res://client/models/cinder.gd")
const PAINT = preload("veil.gdshader")
const TALL := 0.52
const SIDES := 160
const RISES := 1.4
const DROPS := 0.35


class Shroud:
	var node: MeshInstance3D
	var paint: ShaderMaterial
	var on := false
	var since := -INF
	var cover := 0.0


var _shrouds := {}
var _mesh: ArrayMesh
var _started := false


## `towers` are the player's own that have power now, as the rules list them.
func present(towers: Array, clock: float) -> void:
	var fresh := not _started
	_started = true
	if towers.is_empty() and _shrouds.is_empty():
		return
	var here := {}
	for tower: Dictionary in towers:
		here[tower.id] = true
		# One that stood before the field did has long gone up.
		_hang(tower, -INF if fresh else clock)
	for id: int in _shrouds.keys():
		var shroud: Shroud = _shrouds[id]
		if not here.has(id) and shroud.on:
			shroud.on = false
			shroud.since = clock
		var age := clock - shroud.since
		if not shroud.on and age >= DROPS:
			shroud.node.free()
			_shrouds.erase(id)
			continue
		shroud.paint.set_shader_parameter(&"clock", clock)
		if age < RISES + 0.2:
			shroud.paint.set_shader_parameter(&"show", smoothstep(0.0, RISES, age) if shroud.on else 1.0 - age / DROPS)


func count() -> int:
	return _shrouds.size()


func _hang(tower: Dictionary, since: float) -> void:
	var shroud: Shroud = _shrouds.get(tower.id)
	if shroud == null:
		if _mesh == null:
			_mesh = _curtain()
		shroud = Shroud.new()
		shroud.paint = ShaderMaterial.new()
		shroud.paint.shader = PAINT
		shroud.paint.set_shader_parameter("grain", Cinder.grain())
		shroud.node = MeshInstance3D.new()
		shroud.node.mesh = _mesh
		shroud.node.material_override = shroud.paint
		shroud.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shroud.node.position = Camera.ground(tower.pos, 0.01)
		add_child(shroud.node)
		_shrouds[tower.id] = shroud
	if not shroud.on:
		shroud.on = true
		shroud.since = since
	if shroud.cover != tower.stats.cover:
		shroud.cover = tower.stats.cover
		var reach: float = shroud.cover / Camera.UNITS
		shroud.node.scale = Vector3(reach, 1, reach)
		shroud.paint.set_shader_parameter(&"around", reach * TAU)


static func _curtain() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in SIDES + 1:
		var way := Vector2.from_angle(TAU * i / SIDES)
		for up in 2:
			tool.set_uv(Vector2(float(i) / SIDES, up))
			tool.add_vertex(Vector3(way.x, up * TALL, way.y))
	return tool.commit()
