extends Node2D
## What a Satellite Station looks at, drawn over the fog: a beam comes down, a ring opens
## outward and lifts the fog in front of it like a lid, and a faint line sweeps over the
## circle for as long as it lasts. shroud.gd moves the fog itself by the same clock.
##
## At level 3 a scan has no circle. Then the ring runs out from the station over the whole
## map.
const Camera = preload("res://client/input/camera.gd")
const Terrain = preload("res://game/terrain.gd")
const PAINT = preload("scan.gdshader")
## Seconds until the lid begins to move, and until it is gone.
const WAITS := 0.30
const OPENS := 1.10
## The same for the whole map, in map units a second.
const RUNS := 9000.0
const CLOSES := 0.7
## How far the beam reaches up, in metres.
const TALL := 9.0


class Scan:
	var id := 0
	var pos := Vector2.ZERO
	var radius := 0.0
	var since := 0.0
	var ends := INF
	var node: MeshInstance2D
	var paint: ShaderMaterial


	## How far the lid is off, from 0 to 1, or -1 if it is the whole map and runs.
	func open(clock: float) -> float:
		return clampf((clock - since - WAITS) / OPENS, 0.0, 1.0)


var _scans: Array[Scan] = []
var _quad: QuadMesh


## Everything that is open or closing now, for shroud.gd.
func list() -> Array[Scan]:
	return _scans


func present(records: Array, events: Array, camera: Camera, clock: float) -> void:
	if records.is_empty() and _scans.is_empty():
		return
	var fresh := {}
	for event: Dictionary in events:
		if event.type == "scan":
			fresh[event.id] = true
	var here := {}
	for record: Dictionary in records:
		here[record.id] = true
		if not _scans.any(func(scan: Scan) -> bool: return scan.id == record.id and not is_finite(scan.ends)):
			_open(record, clock if fresh.has(record.id) else -INF, camera)
	for i in range(_scans.size() - 1, -1, -1):
		var scan := _scans[i]
		if not here.has(scan.id) and not is_finite(scan.ends):
			scan.ends = clock
		if clock - scan.ends > CLOSES:
			scan.node.queue_free()
			_scans.remove_at(i)
			continue
		_place(scan, camera, clock)


func _open(record: Dictionary, since: float, _camera: Camera) -> void:
	var scan := Scan.new()
	scan.id = record.id
	scan.pos = record.pos
	scan.radius = record.radius
	scan.since = since
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	scan.paint = ShaderMaterial.new()
	scan.paint.shader = PAINT
	scan.node = MeshInstance2D.new()
	scan.node.mesh = _quad
	scan.node.material = scan.paint
	add_child(scan.node)
	_scans.append(scan)


func _place(scan: Scan, camera: Camera, clock: float) -> void:
	var age := minf(clock - scan.since, 1000.0)
	var gone := clock - scan.ends if is_finite(scan.ends) else -1.0
	var whole := scan.radius <= 0.0
	var radius := maxf(1.0, (age - WAITS) * RUNS) if whole else scan.radius
	var at := camera.to_screen(scan.pos)
	var r := radius * camera.zoom
	# The ring over the whole map is done when it has left the map.
	scan.node.visible = not (whole and radius > Terrain.WORLD.length() * 1.4)
	var up := TALL * Camera.UNITS * camera.zoom * sqrt(1.0 - Terrain.ASPECT * Terrain.ASPECT) if age < WAITS + OPENS + 0.6 and not whole else 0.0
	var box := Rect2(at - Vector2(r * 1.15, r * 1.15 * Terrain.ASPECT + up), Vector2(r * 2.3, r * 2.3 * Terrain.ASPECT + up))
	if whole:
		box = camera.field_rect()
	scan.node.position = box.get_center()
	scan.node.scale = box.size
	scan.paint.set_shader_parameter(&"corner", box.position)
	scan.paint.set_shader_parameter(&"extent", box.size)
	scan.paint.set_shader_parameter(&"middle", at)
	scan.paint.set_shader_parameter(&"reach", r)
	scan.paint.set_shader_parameter(&"flat_", Terrain.ASPECT)
	scan.paint.set_shader_parameter(&"open", 1.0 if whole else scan.open(clock))
	scan.paint.set_shader_parameter(&"age", age)
	scan.paint.set_shader_parameter(&"gone", gone)
	scan.paint.set_shader_parameter(&"whole", whole)
	scan.paint.set_shader_parameter(&"clock", clock)


## One of them, for rehearsal.gd.
func sample() -> void:
	_open({"id": 1, "pos": Vector2.ZERO, "radius": 100.0}, 0.0, null)
	_scans[0].node.scale = Vector2(64, 64)


func count() -> int:
	return _scans.size()
