extends Node3D
## A cosmetic service network. Buildings keep their real footprints and
## vehicles still choose their own routes through the surrounding valley.
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const Camera = preload("res://client/input/camera.gd")
const SITES := ["hq", "power", "refinery", "factory", "district"]
const MAX_SPAN := 455.0
const DETOUR := 1.22
const HALF_WIDTH := 0.31
const CLEARANCE := HALF_WIDTH * Camera.UNITS + 5.0

# UVs are in metres along each street. Filtering keeps the paint legible
# up close without bright dotted lines flashing at strategic zoom.
const SURFACE := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

float aggregate(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	h += dot(h, h.yzx + 19.19);
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	float side = abs(UV.x);
	float forward = UV.y;
	float aa = clamp(fwidth(side) * 0.56, 0.001, 0.035);
	float pixel = clamp(fwidth(forward) * 0.55, 0.001, 0.035);
	// At inspection distance a coarse grid looks like paving blocks.
	float grains = aggregate(floor(UV * 317.0)) - 0.5;
	grains *= 1.0 - smoothstep(0.002, 0.012, pixel);
	grains += (aggregate(floor(UV * 62.0)) - 0.5) * 0.35;
	float tread = 1.0 - smoothstep(0.014, 0.061, abs(side - 0.136));
	float joint = abs(fract(forward / 0.64 + 0.5) - 0.5) * 0.64;
	float cut = 1.0 - smoothstep(0.004 - pixel, 0.004 + pixel, joint);
	float curbstone = smoothstep(0.258 - aa, 0.258 + aa, side);
	float border = smoothstep(0.29 - aa, 0.29 + aa, side);
	float dash = abs(fract(forward / 0.47) - 0.5) * 0.47;
	float mark = (1.0 - smoothstep(0.011 - aa, 0.011 + aa, side))
		* (1.0 - smoothstep(0.103 - pixel, 0.103 + pixel, dash));
	vec3 pavement = vec3(0.256, 0.256, 0.245) - tread * 0.027;
	pavement = mix(pavement, vec3(0.453, 0.435, 0.374), curbstone);
	pavement = mix(pavement, vec3(0.165, 0.165, 0.134), border);
	pavement *= 1.0 - cut * (0.18 + 0.25 * curbstone);
	pavement = mix(pavement, vec3(0.69, 0.537, 0.267), mark * 0.91);
	ALBEDO = pavement + grains * 0.068;
	ROUGHNESS = 0.97;
}
"""

# Root positions are in metres on the ground plane. An object identity
# keeps coincident decorations independent when a lot is sold.
class Root:
	var cluster: MultiMeshInstance3D
	var slot: int
	var point: Vector2
	var reach: float


static var _pavement: ShaderMaterial
var _surface := MeshInstance3D.new()
var _links := {}
var _cover := {}
var _sources := {}
var _trimmed := {}
var _provisional := {}
var _pointer := Vector2.INF
var _end := Vector2.INF
var _radius := 0.0
var _spread := 0.0
# The dummy renderer keeps no instance buffers to clone or restore.
var _render := DisplayServer.get_name() != "headless"


func _init() -> void:
	if not _pavement:
		var shader := Shader.new()
		shader.code = SURFACE
		_pavement = ShaderMaterial.new()
		_pavement.shader = shader
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_surface.material_override = _pavement
	add_child(_surface)


## Index cover once. A batch stays shared until its first affected plant.
func index_cover(clusters: Array) -> void:
	# A reused street layer can switch surveys or start the same map over.
	for cluster in _sources:
		if is_instance_valid(cluster):
			cluster.multimesh = _sources[cluster]
	_surface.mesh = null
	_cover.clear()
	_sources.clear()
	_trimmed.clear()
	_provisional.clear()
	_links.clear()
	_pointer = Vector2.INF
	_end = Vector2.INF
	_radius = 0.0
	_spread = 0.0
	for cluster: MultiMeshInstance3D in clusters:
		var source := cluster.multimesh
		var roots: PackedVector3Array = source.get_meta("roots")
		_sources[cluster] = source
		for i in roots.size():
			var root := Root.new()
			root.cluster = cluster
			root.slot = i
			root.point = Vector2(roots[i].x, roots[i].y)
			root.reach = roots[i].z
			_spread = maxf(_spread, root.reach)
			var cell := Vector2i(root.point.floor())
			if not _cover.has(cell):
				_cover[cell] = []
			_cover[cell].append(root)


func _restore(hidden: Dictionary) -> void:
	if not _render:
		hidden.clear()
		return
	for plant: Root in hidden:
		var source: MultiMesh = _sources[plant.cluster]
		plant.cluster.multimesh.set_instance_transform(plant.slot, source.get_instance_transform(plant.slot))
	hidden.clear()


func _clear_segment(a: Vector3, b: Vector3, radius: float, temporary := false) -> void:
	var start := Vector2(a.x, a.z)
	var stop := Vector2(b.x, b.z)
	var rect := Rect2(start, Vector2.ZERO).expand(stop).grow(radius + _spread)
	var hidden := _provisional if temporary else _trimmed
	for y in range(floori(rect.position.y), ceili(rect.end.y)):
		for x in range(floori(rect.position.x), ceili(rect.end.x)):
			for plant: Root in _cover.get(Vector2i(x, y), []):
				if _trimmed.has(plant):
					continue
				var p := plant.point
				var near := start if start == stop else Geometry2D.get_closest_point_to_segment(p, start, stop)
				var reach := radius + plant.reach
				if p.distance_squared_to(near) >= reach * reach:
					continue
				hidden[plant] = true
				if not _render:
					continue
				var cluster := plant.cluster
				if cluster.multimesh == _sources[cluster]:
					cluster.multimesh = cluster.multimesh.duplicate()
				# Keep hidden trees inside their original tile's horizontal bounds.
				var buried := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(p.x, -1.8, p.y))
				cluster.multimesh.set_instance_transform(plant.slot, buried)


## Move the provisional clearing without disturbing existing roads or lots.
## Call with no arguments when the building ghost disappears, and with the other end of a
## line that is being laid.
func preview(pos := Vector2.INF, radius := 0.0, end := pos) -> void:
	if _pointer == pos and _radius == radius and _end == end:
		return
	_restore(_provisional)
	_pointer = pos
	_radius = radius
	_end = end
	if radius > 0.0 and pos.is_finite():
		_clear_segment(Camera.ground(pos), Camera.ground(end), radius / Camera.UNITS, true)


func rebuild(buildings: Array, roads := true, trucks: Dictionary = {}) -> void:
	preview()
	_restore(_trimmed)
	for building in buildings:
		var lot := Camera.ground(building.pos)
		_clear_segment(lot, lot, building.radius / Camera.UNITS)
	if not roads:
		_surface.mesh = null
		_links.clear()
		return
	# Keep the loading bay and vehicle corridors clear of soft ground cover.
	for home in trucks:
		var path: Array = trucks[home].path
		var last := Camera.ground(home)
		for point: Vector2 in path:
			var next := Camera.ground(point)
			_clear_segment(last, next, 0.36)
			last = next
	# Shortest links first, with at most one path between any pair of lots.
	# Remote clusters stay separate until development fills the gap.
	var sites := buildings.filter(func(b): return b.sprite in SITES)
	var links := []
	for a in sites.size():
		for b in range(a + 1, sites.size()):
			var span := Terrain.distance(sites[a].pos, sites[b].pos)
			if span <= MAX_SPAN:
				links.append(Vector3(span, a, b))
	links.sort()
	var component := range(sites.size())
	var lanes := SurfaceTool.new()
	lanes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	var current := {}
	for link: Vector3 in links:
		var a := int(link.y)
		var b := int(link.z)
		if component[a] == component[b]:
			continue
		var start: Vector2 = sites[a].pos
		var goal: Vector2 = sites[b].pos
		var route := _route(buildings, start, goal, link.x, current)
		if route.is_empty():
			continue
		var old: int = component[b]
		for i in component.size():
			if component[i] == old:
				component[i] = component[a]
		_ribbon(lanes, route, 0.002 + (count % 41) * 0.00005)
		count += 1
		if count + 1 == sites.size():
			break
	_links = current
	_surface.mesh = lanes.commit() if count else null


func _route(buildings: Array, start: Vector2, goal: Vector2, span: float, current: Dictionary) -> Array[Vector2]:
	# All admissible detours lie within an ellipse around the two endpoints.
	# Only changes in that corridor can invalidate a previous routing decision.
	var width := span * 0.5 * sqrt(DETOUR * DETOUR - 1.0)
	var area := Rect2(start, Vector2.ZERO).expand(goal).grow(width + CLEARANCE)
	var key := PackedVector3Array([Vector3(start.x, start.y, 0), Vector3(goal.x, goal.y, 0)])
	var obstacles := []
	for item in buildings:
		if item.pos != start and item.pos != goal and area.grow(item.radius).has_point(item.pos):
			obstacles.append(item)
			key.append(Vector3(item.pos.x, item.pos.y, item.radius))
	if _links.has(key):
		current[key] = _links[key]
	else:
		var path := Routes.new(obstacles, CLEARANCE).route(start, goal)
		if not path.is_empty() and Routes.length_from(start, path) <= span * DETOUR:
			path.push_front(start)
		else:
			path.clear()
		current[key] = path
	return current[key]


## The middle of the road, with its corners taken off.
static func _bevel(route: Array, height: float) -> PackedVector3Array:
	var points := PackedVector3Array([Camera.ground(route[0], height)])
	for i in range(1, route.size() - 1):
		var corner := Camera.ground(route[i], height)
		var from := Camera.ground(route[i - 1], height) - corner
		var to := Camera.ground(route[i + 1], height) - corner
		# Gentle bevels stay inside the planner's extra five units of clearance.
		var cut := minf(0.16, minf(from.length(), to.length()) * 0.34)
		var left := corner + from.normalized() * cut
		var right := corner + to.normalized() * cut
		for j in 4:
			var t := j / 3.0
			points.append(left.lerp(corner, t).lerp(corner.lerp(right, t), t))
	points.append(Camera.ground(route.back(), height))
	return points


func _ribbon(tool: SurfaceTool, route: Array[Vector2], height: float) -> void:
	var points := _bevel(route, height)
	var distance := 0.0
	var previous := Vector3.ZERO
	for i in points.size():
		var before := points[maxi(0, i - 1)]
		var next := points[mini(points.size() - 1, i + 1)]
		var side := (next - before).normalized().cross(Vector3.UP) * HALF_WIDTH
		if i > 0:
			var start := points[i - 1]
			var end := points[i]
			_clear_segment(start, end, HALF_WIDTH + 0.05)
			var length := start.distance_to(end)
			_vertex(tool, start - previous, -HALF_WIDTH, distance)
			_vertex(tool, end - side, -HALF_WIDTH, distance + length)
			_vertex(tool, end + side, HALF_WIDTH, distance + length)
			_vertex(tool, start - previous, -HALF_WIDTH, distance)
			_vertex(tool, end + side, HALF_WIDTH, distance + length)
			_vertex(tool, start + previous, HALF_WIDTH, distance)
			distance += length
		previous = side


func _vertex(tool: SurfaceTool, p: Vector3, across: float, along: float) -> void:
	tool.set_normal(Vector3.UP)
	tool.set_uv(Vector2(across, along))
	tool.add_vertex(p)
