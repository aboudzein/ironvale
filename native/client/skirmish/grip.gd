extends Node3D
## What a hacker does to a building, on the building itself. An outline says that
## somebody is in there: red and blinking on the player's own, cyan where the
## hacker is theirs. Each operation then adds one thing of its own:
##
##   blackout     a red lamp over a plant that has gone dark (wear.gd takes its light)
##   lock         a barred door
##   takeover     the hacker's colour on the muzzles, and a ring around the gun
##   open         lamps that flash in turn on both towers of the gate
##   siphon       coins that rise from the roof
##   investigate  a band of light that passes over the walls
##
## Nobody gets an entry here without a hacker, so an untouched base costs nothing.
const Arsenal = preload("res://client/models/arsenal.gd")
const Bores = preload("bores.gd")
const Camera = preload("res://client/input/camera.gd")
const Coat = preload("res://client/models/coat.gd")
const Forge = preload("res://client/models/forge.gd")
const Library = preload("res://client/models/library.gd")
const Whole = preload("res://client/models/whole.gd")
const MASK = preload("grip_mask.gdshader")
const EDGE = preload("grip_edge.gdshader")
const GLOW = preload("grip_glow.gdshader")
const MINE := Color("5fe0ff")
const THEIRS := Color("ff3b26")
const GOLD := Color("ffc83d")
## Where a gate's lamps stand along its own line.
const TOWER := 0.655
enum { CLIMBS, STANDS, BLINKS, BEATS }
enum { LAMP, RING, COINS }


class Grip:
	var spells: Array = []
	var own := false
	var model: Node3D
	# One pair of coats for a joined building and one for a part that stands alone,
	# each made when it is first needed.
	var masks := {}
	var edges: Array[ShaderMaterial] = []
	var clad: Array[MeshInstance3D] = []
	var props: Array[Node3D] = []
	# What has to hear the time, and what sits on a turret that turns.
	var glows: Array[ShaderMaterial] = []
	var tips: Node3D
	var work := -1.0
	var named := 0


## Buildings that were given a new look on this frame, for tests.
var dressed := 0
var _grips := {}
var _frame := 0
static var _quad: QuadMesh
static var _plane: PlaneMesh
static var _bars := {}
static var _sleeves := {}


func present(signals, estate, clock: float) -> void:
	dressed = 0
	if signals.holds.is_empty() and _grips.is_empty():
		return
	_frame += 1
	for id: int in signals.holds:
		var actor = estate.find(id)
		if actor and actor.node:
			_hold(signals.holds[id], actor, clock)
	for id: int in _grips.keys():
		if _grips[id].named != _frame:
			_free(_grips[id])
			_grips.erase(id)


func count() -> int:
	return _grips.size()


func find(id: int) -> Grip:
	return _grips.get(id)


## The outline around a model, and one of each light, for rehearsal.gd.
func sample(model: Node3D) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if _solid(part):
			var joined := part.name == &"Whole"
			var mask := _coat(MASK, joined, 1)
			mask.next_pass = _coat(EDGE, joined, 2)
			part.material_overlay = mask


func sample_lights() -> void:
	var grip := Grip.new()
	_lamp(grip, Vector3.ZERO, 0.3, MINE, 1.0, 0.0)
	_ring(grip, Vector3.ZERO, 1.0, MINE)


func _hold(hold, actor, clock: float) -> void:
	var grip: Grip = _grips.get(hold.id)
	if grip == null or grip.model != actor.node or grip.spells != hold.spells or grip.own != hold.own:
		if grip:
			_free(grip)
		grip = _dress(hold, actor)
		grip.spells = hold.spells
		grip.own = hold.own
		_grips[hold.id] = grip
		dressed += 1
	grip.named = _frame
	if not actor.watched:
		return
	if not hold.inside:
		var work := 0.0
		for guest in hold.guests:
			work = maxf(work, guest.work)
		if work != grip.work:
			grip.work = work
			for edge in grip.edges:
				edge.set_shader_parameter(&"work", work)
	for edge in grip.edges:
		edge.set_shader_parameter(&"clock", clock)
	for mask: ShaderMaterial in grip.masks.values():
		mask.set_shader_parameter(&"clock", clock)
	for glow in grip.glows:
		glow.set_shader_parameter(&"clock", clock)
	if grip.tips:
		grip.tips.transform = actor.node.transform * actor.turret.transform


func _free(grip: Grip) -> void:
	for part in grip.clad:
		if is_instance_valid(part):
			part.material_overlay = null
	for prop in grip.props:
		prop.free()


func _dress(hold, actor) -> Grip:
	var grip := Grip.new()
	var tint := MINE if hold.own else THEIRS
	var top: float = Library.height(actor.kind, maxi(1, actor.level))
	grip.model = actor.node
	for part: MeshInstance3D in actor.node.find_children("*", "MeshInstance3D", true, false):
		if _solid(part):
			var joined := part.name == &"Whole"
			if not grip.masks.has(joined):
				_mix(grip, joined, hold, tint, top)
			part.material_overlay = grip.masks[joined]
			grip.clad.append(part)
	for guest in hold.guests:
		if guest.state == "connected":
			_mark(grip, guest.op, actor, tint, top)
	return grip


## The mask and the edge behind it. Only those of a joined building read the table, so
## that a gun with moving barrels keeps the numbers of its own.
func _mix(grip: Grip, joined: bool, hold, tint: Color, top: float) -> void:
	var edge := _coat(EDGE, joined, 2)
	edge.set_shader_parameter("tint", tint)
	edge.set_shader_parameter("top", top)
	edge.set_shader_parameter("way", (STANDS if hold.inside else CLIMBS) if hold.own else (BEATS if hold.inside else BLINKS))
	var mask := _coat(MASK, joined, 1)
	mask.next_pass = edge
	mask.set_shader_parameter("tint", tint)
	mask.set_shader_parameter("top", top)
	mask.set_shader_parameter("wash", 0.0 if hold.own or not hold.inside else 0.05)
	mask.set_shader_parameter("scan", float("investigate" in hold.spells))
	grip.masks[joined] = mask
	grip.edges.append(edge)


static func _coat(shader: Shader, joined: bool, order: int) -> ShaderMaterial:
	var paint := Whole.follower(shader) if joined else ShaderMaterial.new()
	if not joined:
		paint.shader = shader
	paint.render_priority = order
	return paint


## Everything painted, which is one mesh for nearly every building. The parts joined in
## it are still there as nodes, but they draw nothing. A battery's gun has a finish of
## its own, which only adds the recoil.
##
## Cloth and slag move in shaders of their own, and an outline can't follow them. The
## vehicle on a line comes and goes, half cut and in a skin of its own.
static func _solid(part: MeshInstance3D) -> bool:
	if part.name == &"Contact" or part.get_parent().name == &"Workpiece" or part.has_meta(&"joined"):
		return false
	var paint := part.mesh.surface_get_material(0)
	return (paint == Coat.stock() or paint == Whole.paint() or part.name == &"Turret") and (part.material_override == null or part.material_override == Coat.worn(paint))


func _mark(grip: Grip, op: String, actor, tint: Color, top: float) -> void:
	var at: Vector3 = actor.node.position
	var span: float = actor.record.radius / Camera.UNITS
	match op:
		"blackout":
			_lamp(grip, at + Vector3(0, top + 0.10, 0), 0.42, tint, 0.55, 0.0)
		"lock":
			# Across the front, where the doors of every hall are.
			var bar := MeshInstance3D.new()
			bar.mesh = _bar(tint)
			bar.transform = Transform3D(Basis(Vector3.UP, Library.heading(actor.kind, actor.record.get("angle", 0.0))), at) * Transform3D(Basis.IDENTITY, Vector3(0, 0, span * 0.86))
			add_child(bar)
			grip.props.append(bar)
			for side: int in [-1, 1]:
				_lamp(grip, bar.transform * Vector3(side * 0.43, 0.36, 0), 0.16, tint, 0.8, side * 0.25)
		"takeover":
			_ring(grip, at, span * 1.32, tint)
			if actor.turret:
				grip.tips = MeshInstance3D.new()
				grip.tips.mesh = _sleeve(actor.turret.mesh, tint)
				add_child(grip.tips)
				grip.props.append(grip.tips)
				grip.tips.transform = actor.node.transform * actor.turret.transform
			else:
				_lamp(grip, at + Vector3(0, top, 0), 0.30, tint, 0.9, 0.0)
		"open":
			for side: int in [-1, 1]:
				_lamp(grip, actor.node.transform * Vector3(side * TOWER, top + 0.05, 0), 0.30, tint, 1.1, side * 0.25)
		"siphon":
			var coins := _light(grip, COINS, GOLD, _card())
			coins.transform = Transform3D(Basis.from_scale(Vector3(0.24, 0.42, 1)), at + Vector3(0, top + 0.34, 0))


func _light(grip: Grip, shape: int, tint: Color, mesh: Mesh) -> MeshInstance3D:
	var paint := ShaderMaterial.new()
	paint.shader = GLOW
	paint.render_priority = 3
	paint.set_shader_parameter("shape", shape)
	paint.set_shader_parameter("tint", tint)
	grip.glows.append(paint)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	grip.props.append(node)
	return node


func _lamp(grip: Grip, at: Vector3, size: float, tint: Color, pace: float, shift: float) -> void:
	var lamp := _light(grip, LAMP, tint, _card())
	lamp.transform = Transform3D(Basis.from_scale(Vector3.ONE * size), at)
	grip.glows[-1].set_shader_parameter("pace", pace)
	grip.glows[-1].set_shader_parameter("shift", shift)


func _ring(grip: Grip, at: Vector3, size: float, tint: Color) -> void:
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2, 2)
	var ring := _light(grip, RING, tint, _plane)
	ring.transform = Transform3D(Basis.from_scale(Vector3(size, 1, size)), at + Vector3(0, 0.02, 0))


static func _card() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(2, 2)
		# It is turned and sized by the shader.
		_quad.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	return _quad


## A heavy barrier between two posts, in warning stripes.
static func _bar(tint: Color) -> ArrayMesh:
	if not _bars.has(tint):
		var forge := Forge.new()
		var lit := forge.lens(tint)
		for side: int in [-1, 1]:
			forge.box(Vector3(side * 0.43, 0.15, 0), Vector3(0.075, 0.30, 0.085), Forge.DARK, 0.01)
			forge.box(Vector3(side * 0.43, 0.31, 0), Vector3(0.055, 0.03, 0.055), lit, 0.006)
		for row in 2:
			for i in 7:
				forge.box(Vector3((i - 3) * 0.116, 0.12 + row * 0.115, 0.02), Vector3(0.117, 0.062, 0.045), Forge.BLACK if i % 2 else lit)
		_bars[tint] = forge.finish()
	return _bars[tint]


## One sleeve over the end of each barrel, in the turret's own frame.
static func _sleeve(turret: Mesh, tint: Color) -> ArrayMesh:
	var key := [turret, tint]
	if not _sleeves.has(key):
		var forge := Forge.new()
		var lit := forge.lens(tint)
		for tip in Bores.of(turret):
			forge.tube(tip - Vector3(0.13, 0, 0), tip + Vector3(0.008, 0, 0), 0.040, lit, 10)
			forge.tube(tip - Vector3(0.15, 0, 0), tip - Vector3(0.13, 0, 0), 0.046, Forge.BLACK, 10)
		_sleeves[key] = forge.finish()
	return _sleeves[key]
