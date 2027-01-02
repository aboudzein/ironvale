extends Node3D
## The shields that Bastion Projectors put over a place: plates of light that lock
## together, ring where something strikes them, and go out one by one. The rules say where
## each stands and for how long. An army's shield goes along with it.
const Camera = preload("res://client/input/camera.gd")
const Terrain = preload("res://game/terrain.gd")
const PAINT = preload("dome.gdshader")
## How high the crown is for a circle of one metre.
const HIGH := 0.56
## Half the width of a plate, for the same circle, as it lies on the flat map of the dome.
const PLATE := 0.084
const SIDES := 96
## Ticks. One with more than this left hasn't run out.
const LAST := 6
const OUTS := 0.8
const HITS := 8
## Nothing that drives or flies takes its shield further than this in one tick, in map
## units. A longer step is a group that has lost somebody far from the others, and then the
## shield glides over to its new middle. It is there after about a third of a second.
const STEP := 16.0
const GLIDES := 11.0
const TINTS := {"player": [Color(0.20, 0.62, 1.0), Color(0.80, 0.96, 1.0)], "rival": [Color(1.0, 0.26, 0.10), Color(1.0, 0.86, 0.62)]}


class Dome:
	var node: MeshInstance3D
	var paint: ShaderMaterial
	var side := ""
	var pos := Vector2.ZERO
	var size := 1.0
	var since := 0.0
	var ends := INF
	var left := 0
	# Its last two places, for one that goes along with an army.
	var before := Vector2.ZERO
	var after := Vector2.ZERO
	# How far it still is behind its new middle.
	var lag := Vector2.ZERO
	var seen := 0.0
	var hits: Array[Vector4] = []
	var next := 0


## Set by the field.
var ranks
var _domes := {}
var _going: Array[Dome] = []
static var _mesh: ArrayMesh


## The shield of this Projector, or null.
func find(id: int) -> Dome:
	return _domes.get(id)


func count() -> int:
	return _domes.size() + _going.size()


func present(list: Array, events: Array, clock: float) -> void:
	if list.is_empty() and _domes.is_empty() and _going.is_empty():
		return
	var fresh := {}
	for event: Dictionary in events:
		if event.type == "dome":
			fresh[event.id] = true
	var here := {}
	for record: Dictionary in list:
		here[record.id] = true
		var dome: Dome = _domes.get(record.id)
		if dome == null:
			# One that was there already, or that has just come into sight, stands complete.
			dome = _raise(record, clock if fresh.has(record.id) else -INF)
			_domes[record.id] = dome
		if dome.after != record.pos:
			dome.before = dome.after
			if Terrain.distance(dome.after, record.pos) > STEP:
				dome.before = record.pos
				dome.lag = dome.pos - record.pos
			dome.after = record.pos
		elif ranks == null or ranks.ticked:
			dome.before = dome.after
		dome.left = record.left
		dome.lag *= exp(-GLIDES * maxf(0.0, clock - dome.seen))
		dome.seen = clock
		dome.pos = dome.before.lerp(dome.after, ranks.blend if ranks else 1.0) + dome.lag
		dome.node.position = Camera.ground(dome.pos, 0.015)
	for id: int in _domes.keys():
		if not here.has(id):
			var dome: Dome = _domes[id]
			_domes.erase(id)
			if dome.left > LAST:
				# It still stands. The player has only lost sight of it.
				dome.node.queue_free()
				continue
			dome.ends = clock
			_going.append(dome)
	for dome: Dome in _domes.values():
		_tell(dome, clock)
	for i in range(_going.size() - 1, -1, -1):
		if clock - _going[i].ends > OUTS:
			_going[i].node.queue_free()
			_going.remove_at(i)
		else:
			_tell(_going[i], clock)


func _tell(dome: Dome, clock: float) -> void:
	dome.paint.set_shader_parameter(&"clock", clock)
	dome.paint.set_shader_parameter(&"age", minf(clock - dome.since, 100.0))
	dome.paint.set_shader_parameter(&"gone", clock - dome.ends if is_finite(dome.ends) else -1.0)


func _raise(record: Dictionary, since: float) -> Dome:
	var dome := Dome.new()
	dome.side = record.side
	dome.since = since
	dome.before = record.pos
	dome.after = record.pos
	dome.pos = record.pos
	dome.size = record.radius / Camera.UNITS
	dome.paint = ShaderMaterial.new()
	dome.paint.shader = PAINT
	dome.paint.render_priority = 4
	dome.paint.set_shader_parameter("tint", TINTS[dome.side][0])
	dome.paint.set_shader_parameter("core", TINTS[dome.side][1])
	dome.hits.resize(HITS)
	dome.hits.fill(Vector4(0, 0, 0, -100.0))
	dome.paint.set_shader_parameter("hits", dome.hits)
	dome.node = MeshInstance3D.new()
	dome.node.mesh = plates()
	dome.node.material_override = dome.paint
	dome.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.node.scale = Vector3.ONE * dome.size
	# The plates come from further out than they end up.
	dome.node.extra_cull_margin = dome.size
	add_child(dome.node)
	return dome


## Something on its way between these two places struck it. Rings run over the plates from
## there.
func strike(dome: Dome, from: Vector3, to: Vector3, clock: float) -> Vector3:
	var at := crossing(dome, from, to)
	if not at.is_finite():
		at = to
	var spot := (at - dome.node.position) / dome.size
	dome.hits[dome.next] = Vector4(spot.x, spot.y, spot.z, clock)
	dome.next = (dome.next + 1) % HITS
	dome.paint.set_shader_parameter(&"hits", dome.hits)
	return at


## Where a round between these two places meets the shield, or INF if it never does.
func crossing(dome: Dome, from: Vector3, to: Vector3) -> Vector3:
	var squash := Vector3(1, 1.0 / HIGH, 1) / dome.size
	var a := (from - dome.node.position) * squash
	var b := (to - dome.node.position) * squash
	var way := b - a
	# Two places on a sphere of one metre. It counts where the round comes in.
	var half := a.dot(way)
	var long := way.length_squared()
	var root := half * half - long * (a.length_squared() - 1.0)
	if a.length_squared() <= 1.0 or root < 0.0 or long < 0.000001:
		return Vector3.INF
	var u := (-half - sqrt(root)) / long
	return from + (to - from) * u if u >= 0.0 and u <= 1.0 else Vector3.INF


func over(side: String) -> Array:
	return _domes.values().filter(func(dome: Dome) -> bool: return dome.side == side) if not _domes.is_empty() else []


## Does this place on the map lie under a shield of that side?
func covers(side: String, pos: Vector2) -> bool:
	return over(side).any(func(dome: Dome) -> bool: return Terrain.distance(dome.pos, pos) < dome.size * Camera.UNITS)


## The shield that stands between a gun and what belongs to `side`, or null.
func between(side: String, from: Vector3, to: Vector3) -> Dome:
	for dome: Dome in _domes.values():
		if dome.side == side and crossing(dome, from, to).is_finite():
			return dome
	return null


# The mesh ---------------------------------------------------------------------

## A place on the flat map of the dome, lifted onto it. Distances from the crown stay as
## they are, so all plates are about as large.
static func _lift(at: Vector2) -> Vector3:
	var far := minf(at.length(), 1.0) * PI * 0.5
	var way := at.normalized() * sin(far)
	return Vector3(way.x, cos(far) * HIGH, way.y)


static func plates() -> ArrayMesh:
	if _mesh:
		return _mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var dice := RandomNumberGenerator.new()
	dice.seed = 6
	var step := Vector2(PLATE * 1.5, PLATE * sqrt(3.0))
	for x in range(-12, 13):
		for y in range(-12, 13):
			var middle := Vector2(x * step.x, (y + 0.5 * absi(x % 2)) * step.y)
			if middle.length() > 1.0 - PLATE * 0.25:
				continue
			var seat := _lift(middle)
			var own := Vector2(1.0 - middle.length(), dice.randf())
			var ring := []
			for i in 6:
				# A seam between every two, and straight feet on the ground.
				ring.append(_lift((middle + Vector2.from_angle(TAU * i / 6.0) * PLATE * 0.955).limit_length(1.0)))
			for i in 6:
				var corners: Array[Vector3] = [seat, ring[i], ring[(i + 1) % 6]]
				var normal := (corners[2] - corners[0]).cross(corners[1] - corners[0])
				if normal.length() < 0.00001:
					continue
				normal = (seat * Vector3(1, 1.0 / HIGH / HIGH, 1)).normalized()
				for k in 3:
					tool.set_normal(normal)
					tool.set_uv(Vector2(minf(k, 1.0), 0))
					tool.set_uv2(own)
					tool.set_custom(0, Color(seat.x, seat.y, seat.z, 0.0))
					tool.add_vertex(corners[k])
	for i in SIDES:
		var a := Vector2.from_angle(TAU * i / SIDES)
		var b := Vector2.from_angle(TAU * (i + 1) / SIDES)
		var quad := [[a, 0.975, 0.0, i], [b, 0.975, 0.0, i + 1], [b, 1.025, 1.0, i + 1], [a, 0.975, 0.0, i], [b, 1.025, 1.0, i + 1], [a, 1.025, 1.0, i]]
		for corner: Array in quad:
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(corner[2], float(corner[3]) / SIDES))
			tool.set_uv2(Vector2.ZERO)
			tool.set_custom(0, Color(0, 0, 0, 1))
			tool.add_vertex(Vector3(corner[0].x * corner[1], 0.0, corner[0].y * corner[1]))
	_mesh = tool.commit()
	return _mesh


## One of them, for rehearsal.gd.
func sample() -> void:
	var dome := _raise({"side": "player", "pos": Vector2.ZERO, "radius": 300.0}, -INF)
	_tell(dome, 1.0)
