extends Node2D
## The lines between the player's hackers and the buildings they are in. Only the
## player's own. A line lies over the fog, because both of its ends are known, and
## under everything marks.gd says about them.
##
## The shader moves all of it by the clock. A line is told something new only when
## the camera moves, or when its break-in or trace stops being where it was heading.
const Camera = preload("res://client/input/camera.gd")
const Library = preload("res://client/models/library.gd")
const Terrain = preload("res://game/terrain.gd")
const PAINT = preload("wire.gdshader")
const SEGMENTS := 420
## A Field Operator's dish over the knees of whoever carries it, in metres.
const DISH := Vector3(0, 0.21, 0)
## Off by this much, and a line gets its numbers again.
const SLACK := 0.004
const FADES := 1.0
enum { BREAKING, CONNECTED, LEFT, CUT }
const GOLD := Color("ffd35c")
const ICE := Color("d8fbff")


class Line:
	var node: MeshInstance2D
	var paint: ShaderMaterial
	var phase := -1
	var since := -INF
	var op := ""
	var target := 0
	var from := Vector3.INF
	var to := Vector3.INF
	# Break-in and trace: where they were, when, and how fast they moved.
	var level := Vector2.ZERO
	var pace := Vector2.ZERO
	var stamp := 0.0
	var read := -INF
	var named := 0
	# The two models it hangs between. While they stand, so does the line.
	var near: Node3D
	var far: Node3D


## Lines that were told something other than the time on this frame, for tests.
var touched := 0
var _lines := {}
var _ending: Array[Line] = []
var _spare: Array[Line] = []
var _mesh: ArrayMesh
var _sight := []
var _frame := 0


func present(signals, estate, ranks, camera: Camera, clock: float) -> void:
	touched = 0
	if signals.links.is_empty() and _lines.is_empty() and _ending.is_empty():
		return
	_frame += 1
	var panned := _look(camera)
	for hacker: Dictionary in signals.links:
		_follow(hacker, estate, ranks, panned, clock)
	for id: int in _lines.keys():
		var line: Line = _lines[id]
		if line.named != _frame:
			_lines.erase(id)
			_finish(line, id, signals, clock)
	for i in range(_ending.size() - 1, -1, -1):
		var line := _ending[i]
		if clock - line.since > FADES:
			line.node.visible = false
			_spare.append(line)
			_ending.remove_at(i)
			continue
		if panned:
			_aim(line)
		line.paint.set_shader_parameter(&"clock", clock)


func count() -> int:
	return _lines.size() + _ending.size()


func find(id: int) -> Line:
	return _lines.get(id)


func _look(camera: Camera) -> bool:
	var base := camera.to_screen(Vector2.ZERO)
	var sight := [base, camera.to_screen(Vector2(Camera.UNITS, 0)) - base,
		camera.to_screen(Vector2(0, Camera.UNITS * Terrain.ASPECT)) - base,
		base.y - camera.to_screen(Vector2.ZERO, 1.0).y]
	if sight == _sight:
		return false
	_sight = sight
	return true


func _follow(hacker: Dictionary, estate, ranks, panned: bool, clock: float) -> void:
	var far = estate.find(hacker.target)
	if far == null:
		return
	var line: Line = _lines.get(hacker.id)
	if line and line.near and is_instance_valid(line.near) and line.far == far.node and line.target == hacker.target \
			and line.op == hacker.op and (line.phase == CONNECTED) == (hacker.state == "connected"):
		line.named = _frame
		if panned:
			_aim(line)
		_pace(line, hacker, clock)
		line.paint.set_shader_parameter(&"clock", clock)
		return
	var from := Vector3.INF
	var near: Node3D
	if hacker.unit:
		var crew = ranks.find(hacker.unit)
		if crew:
			# The one with the dish kneels at the first place of the two.
			var figures: Node3D = crew.node.get_child(0)
			from = crew.node.transform * figures.transform * crew.node.get_meta(&"crew").place(0).origin + DISH
	else:
		var bureau = estate.find(hacker.seat)
		if bureau and bureau.node:
			near = bureau.node
			# The tip of the tallest mast, where a ring climbs for each connection.
			from = bureau.node.transform * (bureau.node.get_node(^"Vane0") as Node3D).position
	if not from.is_finite() or far.node == null:
		return
	if line and line.target != hacker.target:
		# It changed its mind within one frame. That is another line.
		_lines.erase(hacker.id)
		_release(line, LEFT, clock)
		line = null
	var phase := CONNECTED if hacker.state == "connected" else BREAKING
	if line == null:
		line = _take()
		line.target = hacker.target
		_lines[hacker.id] = line
		# A line that was there before the field was has no beginning to show.
		line.since = clock if _frame > 1 and phase == BREAKING else -100.0
		_aim(line)
	elif panned:
		_aim(line)
	line.named = _frame
	line.near = near
	line.far = far.node
	var to: Vector3 = far.node.position + Vector3(0, Library.height(far.kind, maxi(1, far.level)) * 0.82, 0)
	if from != line.from or to != line.to:
		line.from = from
		line.to = to
		line.paint.set_shader_parameter(&"from", from)
		line.paint.set_shader_parameter(&"to", to)
		line.paint.set_shader_parameter(&"lift", clampf(from.distance_to(to) * 0.10, 0.30, 1.25))
		touched += 1
	if phase != line.phase or hacker.op != line.op:
		if line.phase == BREAKING and phase == CONNECTED:
			line.since = clock
		line.phase = phase
		line.op = hacker.op
		line.paint.set_shader_parameter(&"phase", phase)
		line.paint.set_shader_parameter(&"since", line.since)
		line.paint.set_shader_parameter(&"homeward", hacker.op in ["investigate", "siphon"])
		line.paint.set_shader_parameter(&"cargo", GOLD if hacker.op == "siphon" else ICE)
		line.read = -INF
	_pace(line, hacker, clock)
	line.paint.set_shader_parameter(&"clock", clock)


## Both numbers climb evenly for as long as nobody interferes, so the shader can
## work out where they are.
func _pace(line: Line, hacker: Dictionary, clock: float) -> void:
	if clock == line.read:
		return
	var now := Vector2(hacker.work, hacker.trace)
	var due := line.level + line.pace * (clock - line.stamp)
	var fresh := not is_finite(line.read)
	if fresh or absf(now.x - due.x) > SLACK or absf(now.y - due.y) > SLACK:
		line.pace = Vector2.ZERO if fresh else (now - line.level) / (clock - line.stamp)
		line.level = now
		line.stamp = clock
		line.paint.set_shader_parameter(&"work", Vector2(now.x, line.pace.x))
		line.paint.set_shader_parameter(&"trace", Vector2(now.y, line.pace.y))
		line.paint.set_shader_parameter(&"stamp", clock)
		touched += 1
	line.read = clock


func _aim(line: Line) -> void:
	line.paint.set_shader_parameter(&"origin", _sight[0])
	line.paint.set_shader_parameter(&"east", _sight[1])
	line.paint.set_shader_parameter(&"south", _sight[2])
	line.paint.set_shader_parameter(&"rise", _sight[3])
	touched += 1


## Called off, or torn. Only a hacker who was cut off loses the line with a snap.
func _finish(line: Line, id: int, signals, clock: float) -> void:
	_release(line, CUT if id in signals.severed else LEFT, clock)


func _release(line: Line, phase: int, clock: float) -> void:
	line.phase = phase
	line.since = clock
	line.paint.set_shader_parameter(&"phase", phase)
	line.paint.set_shader_parameter(&"since", clock)
	line.paint.set_shader_parameter(&"clock", clock)
	_ending.append(line)


func _take() -> Line:
	if not _spare.is_empty():
		var used: Line = _spare.pop_back()
		var line := Line.new()
		line.node = used.node
		line.paint = used.paint
		line.node.visible = true
		return line
	if _mesh == null:
		_mesh = _ribbon()
	var line := Line.new()
	line.paint = ShaderMaterial.new()
	line.paint.shader = PAINT
	line.node = MeshInstance2D.new()
	line.node.mesh = _mesh
	line.node.material = line.paint
	add_child(line.node)
	# The shader places every point, so the canvas cannot know where the line is.
	RenderingServer.canvas_item_set_custom_rect(line.node.get_canvas_item(), true, Rect2(-20000, -20000, 40000, 40000))
	return line


static func _ribbon() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in SEGMENTS + 1:
		for side in 2:
			tool.set_uv(Vector2(side, float(i) / SEGMENTS))
			tool.add_vertex(Vector3(side, float(i) / SEGMENTS, 0))
	return tool.commit()
