extends RefCounted
## Choreography for one Vehicle Works. Progress decides every step of the job, while
## simulation time only drives arc flicker, sparks and the doors' travel speed.
## Coordinates are in the building frame: +Z leaves the hall, before the model's yaw.

const YAW := -0.47
const BAY := -0.149
const DECK := 0.203
const PIT := 0.46
const STORE := 0.42
const LEAVES := [-0.25, 0.065, 0.38]
const GARAGE := -0.565
const JIB := Vector3(-0.765, 0.985, 0.13)
const JIB_PARKED := PI * 0.5
const JIB_REST := 0.52
const UPPER := 0.21
const FORE := 0.25
const HEADROOM := 0.955
const LONGEST := 0.80
## Unscaled size of the bare chassis jig.
const JIG := Vector3(0.48, 0.24, 0.70)
const UP := Vector3.UP

## Body length, height and width used until a real product is supplied, then the
## number of armor lifts and weld seams that suit the class.
const CLASSES := {
	"scout": [Vector3(0.65, 0.40, 0.35), 1, 5],
	"tank": [Vector3(0.81, 0.33, 0.58), 2, 8],
	"siege": [Vector3(0.96, 0.33, 0.69), 3, 11],
	"flaktrack": [Vector3(0.64, 0.64, 0.38), 1, 6],
}
const GEAR := Vector2(0.03, 0.22)
const PLATES := Vector2(0.15, 0.49)
const TURRET := Vector2(0.49, 0.75)
const RING := Vector2(0.735, 0.80)
const COAT := Vector2(0.79, 0.90)
const ROLL := Vector2(0.88, 1.0)

static var _glow: ShaderMaterial
static var _cut := {}

var _axis := Basis(UP, YAW)
var _nodes := {}
var _level := 1
var _clock := -INF
var _open := 0.0
var _line := 0.0
var _settled := false
var _step := INF
var _last_hook := Vector3(BAY, HEADROOM, 0)
var _reach := {}
# Facts about the current product, measured once when it arrives.
var _product_id := 0
var _size := Vector3.ONE
var _fit := 1.0
var _skins: Array[Dictionary] = []
var _extras: Array[Dictionary] = []
var _turret_rest := Transform3D.IDENTITY
var _turret_top := 0.24
var _dressed := false


static func of(model: Node3D):
	if not model.has_meta("assembly"):
		var rig = load("res://client/models/assembly.gd").new()
		rig._bind(model)
		model.set_meta("assembly", rig)
	return model.get_meta("assembly")


static func arms(level: int) -> int:
	return [1, 2, 4][clampi(level, 1, 3) - 1]


static func shoulder(index: int, level: int) -> Vector3:
	var side := -1.0 if index % 2 == 0 else 1.0
	var z := -0.12 if level < 3 else (-0.32 if index < 2 else 0.1)
	return Vector3(BAY + side * 0.425, 0.56, z)


static func idle_winch(level: int) -> Vector3:
	if level == 1:
		return JIB + Vector3(JIB_REST, -0.026, 0).rotated(UP, JIB_PARKED)
	return Vector3(BAY, 1.092, 0)


static func idle_hook(level: int) -> Vector3:
	# The tier one boom parks beside the eaves, clear of the closed roof.
	return idle_winch(level) - UP * (0.10 if level == 1 else 0.13)


static func glow() -> ShaderMaterial:
	if not _glow:
		_glow = ShaderMaterial.new()
		_glow.shader = Shader.new()
		_glow.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
void fragment() {
	// Halos have opaque vertex color, sparks have zero alpha.
	float core = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float halo = 0.42 * pow(core, 3.0) + 2.6 * smoothstep(0.93, 1.0, core);
	ALBEDO = COLOR.rgb * mix(1.6, halo, COLOR.a);
}"""
	return _glow


func _bind(model: Node3D) -> void:
	for child in model.get_children():
		if child is MeshInstance3D:
			_nodes[String(child.name)] = child
	_level = 1 if _nodes.has("Jib") or not _nodes.has("Hoist") else (3 if _nodes.has("Slide3") else 2)
	for key: String in _nodes:
		if key.begins_with("Arc") or key.begins_with("Sparks"):
			_nodes[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func pose(progress: float, kind: String, time: float, product: Node3D) -> void:
	var active := not kind.is_empty()
	# Snap when first shown or when time is rewound, then travel at machine speed.
	var step := time - _clock if time >= _clock and is_finite(_clock) else INF
	_clock = time
	_step = step
	if not active:
		if product:
			product.visible = false
		if _settled:
			return
	_settled = false
	_open = move_toward(_open, 1.0 if active else 0.0, minf(step * 1.15, 1.0))
	_shell()
	if not active:
		_product_id = 0
		for key: String in _nodes:
			if key in ["Carrier", "Load", "Frame", "Bogies", "Lift"] or key.begins_with("Arc") or key.begins_with("Sparks"):
				_nodes[key].visible = false
		# A cancelled job may leave the crane out over the apron.
		_crane(_last_hook.move_toward(Vector3(BAY, HEADROOM, 0), minf(step * 1.8, 4.0)))
		for i in arms(_level):
			_arm(i, Vector3.ZERO, 0.0)
		_settled = _open <= 0.0
		return

	var p := clampf(progress, 0.0, 1.0)
	var spec: Array = CLASSES.get(kind, CLASSES.tank)
	_receive(product, spec[0])
	# The empty cradle runs back to the first station between consecutive jobs.
	_line = move_toward(_line, _station(p), minf(step * 2.6, 2.0))
	var sink := _ease(p, 0.93, 1.0) * 0.022
	var cradle := Vector3(BAY, 0, _line)
	var bed := cradle + UP * (DECK - sink)
	_put("Carrier", Vector3(0, -sink, _line))
	var size := _fit * lerpf(1.0, 1.0 / _fit, _ease(p, ROLL.x, 0.985))
	var fill := _filled(p, spec[1])
	var on_station := absf(_line - _station(p)) < 0.05

	var frame: Node3D = _nodes.get("Frame")
	if frame:
		frame.visible = on_station and fill < 0.93
		var drop := (1.0 - _ease(p, 0.0, GEAR.x)) * 0.12
		var span := Vector3(_size.z * 0.86, _size.y * 0.72, _size.x * 0.9) * _fit / JIG
		frame.transform = Transform3D(_axis * Basis.from_scale(span), _axis * (bed + UP * drop))
		var bogies: Node3D = _nodes.get("Bogies")
		if bogies:
			bogies.visible = frame.visible and kind != "scout"
			bogies.transform = frame.transform
	if product:
		product.visible = on_station and p >= GEAR.x
		product.transform = Transform3D(Basis(UP, YAW - PI * 0.5).scaled(Vector3.ONE * size), _axis * bed)
		_reveal(p, fill, product)
	_supply(p, spec[1], bed, product)
	for i in arms(_level):
		_tool(i, p, fill, spec[2], bed, time)


func _shell() -> void:
	# The blast door drops first. The leaves collect one another on the way back.
	var door := smoothstep(0.0, 0.55, _open)
	_put("Shutter", UP * (door * -0.60), door < 0.999)
	var travel := smoothstep(0.12, 1.0, _open)
	for i in 3:
		var home: float = LEAVES[i]
		var front := lerpf(LEAVES[2], GARAGE + 0.02, travel)
		var z := minf(home, front + (2 - i) * 0.006)
		var climb := smoothstep(0.0, 0.09, home - z) * (i + 1) * 0.041
		_put("Roof" + "ABC"[i], Vector3(0, climb, z - home))


func _station(p: float) -> float:
	var z := lerpf(-0.17, -0.12, _ease(p, 0.05, 0.50))
	z = lerpf(z, 0.03, _ease(p, 0.60, 0.78))
	z = lerpf(z, 0.10, _ease(p, 0.78, ROLL.x))
	return lerpf(z, 0.52, _ease(p, ROLL.x, ROLL.y))


## Fraction of the hull in place. Armor rises only after its lift has landed.
func _filled(p: float, lifts: int) -> float:
	var hull := 0.0
	var cycle := (PLATES.y - PLATES.x) / lifts
	for i in lifts:
		var landed := PLATES.x + cycle * (i + 0.86)
		hull += _ramp(p, landed, landed + minf(cycle * 0.85, 0.15))
	return 0.50 * _ramp(p, GEAR.x, GEAR.y) + 0.50 * hull / lifts


func _supply(p: float, lifts: int, bed: Vector3, product: Node3D) -> void:
	var load_: Node3D = _nodes.get("Load")
	var high := Vector3(BAY, HEADROOM, 0.0)
	var over := Vector3(BAY, HEADROOM, bed.z)
	var hook := high
	var deck := -STORE * _ease(p, 0.0, 0.10)
	var carrying := false
	if p >= PLATES.x and p < PLATES.y:
		var cycle := (PLATES.y - PLATES.x) / lifts
		var turn := floorf((p - PLATES.x) / cycle)
		var q := (p - PLATES.x) / cycle - turn
		# Later panels land progressively farther forward on the hull.
		var lay := over + Vector3.BACK * ((turn + 0.5) / lifts - 0.5) * _size.x * _fit * 0.5
		var land := bed.y + _size.y * _fit * (0.62 + 0.3 * turn / lifts) + 0.166
		var start := high if turn == 0 else over + Vector3.BACK * ((turn - 0.5) / lifts - 0.5) * _size.x * _fit * 0.5
		hook = _haul(q, start, 0.31, Vector3(lay.x, land, lay.z))
		deck = _elevator(q) - STORE * _ease(q, 0.86, 1.0)
		carrying = q < 0.88
		if load_:
			var at := hook if q >= 0.33 else Vector3(BAY, 0.31 + deck, PIT)
			load_.transform = Transform3D(_axis, _axis * at)
	elif p >= TURRET.x and p < TURRET.y:
		var q := (p - TURRET.x) / (TURRET.y - TURRET.x)
		var seat := bed + (Vector3(0, _turret_rest.origin.y, _turret_rest.origin.x) * _fit)
		var eye := _turret_top * _fit + 0.012
		var start := over + Vector3.BACK * (0.5 - 0.5 / lifts) * _size.x * _fit * 0.5
		hook = _haul(q, start, 0.137 + eye, seat + UP * eye)
		deck = _elevator(q)
		var turret := product.get_node_or_null("Turret") as Node3D if product else null
		if turret:
			var at := (hook if q >= 0.33 else Vector3(BAY, 0.137 + eye + deck, PIT)) - UP * eye
			if q >= 0.88:
				at = seat
			var from_seat := (at - seat) / _fit
			turret.transform = Transform3D(_turret_rest.basis,
				_turret_rest.origin + Vector3(from_seat.z, from_seat.y, -from_seat.x))
	elif p >= TURRET.y:
		hook = over.lerp(high, _ease(p, 0.77, 0.88))
		deck = 0.0
	if load_:
		load_.visible = carrying
	_put("Lift", UP * deck)
	_crane(hook)


## Fetch from the elevator, clear the hull, travel and set down. Attached for q .33–.88.
func _haul(q: float, start: Vector3, pick: float, land: Vector3) -> Vector3:
	var fetch := Vector3(BAY, HEADROOM, PIT)
	if q < 0.33:
		var at := start.lerp(fetch, _ease(q, 0.0, 0.24))
		at.y = lerpf(HEADROOM, pick, _ease(q, 0.20, 0.32))
		return at
	var carry := maxf(minf(HEADROOM, land.y + 0.13), pick)
	var at := Vector3(BAY, lerpf(pick, carry, _ease(q, 0.34, 0.48)), PIT)
	at.z = lerpf(PIT, land.z, _ease(q, 0.42, 0.70))
	at.x = lerpf(BAY, land.x, _ease(q, 0.42, 0.70))
	at.y = lerpf(at.y, land.y, _ease(q, 0.70, 0.86))
	if q > 0.88:
		at.y = lerpf(land.y, HEADROOM, _ease(q, 0.88, 1.0))
	return at


func _elevator(q: float) -> float:
	return -STORE * (1.0 - _ease(q, 0.04, 0.29))


func _crane(hook: Vector3) -> void:
	_last_hook = hook
	var trolley := Vector3(hook.x, 1.092, hook.z)
	if _level == 1:
		var reach := Vector2(hook.x - JIB.x, hook.z - JIB.z)
		var slew := smoothstep(0.35, 1.0, _open)
		var turn := lerp_angle(JIB_PARKED, -reach.angle(), slew)
		var out := lerpf(JIB_REST, reach.length(), slew)
		trolley = JIB + Vector3(out, -0.026, 0).rotated(UP, turn)
		hook.y = lerpf(idle_hook(1).y, minf(hook.y, trolley.y - 0.075), slew)
		var jib: Node3D = _nodes.get("Jib")
		if jib:
			jib.transform = Transform3D(_axis * Basis(UP, turn), _axis * JIB)
	else:
		hook.y = lerpf(idle_hook(_level).y, hook.y, smoothstep(0.35, 1.0, _open))
		_put("Hoist", Vector3(0, 0, hook.z))
	_put("Winch", trolley)
	_put("Hook", Vector3(trolley.x, hook.y, trolley.z))
	var cable: Node3D = _nodes.get("Cable")
	if cable:
		var length := maxf(trolley.y - hook.y - 0.06, 0.01)
		cable.transform = Transform3D(_axis * Basis.from_scale(Vector3(1, length, 1)), _axis * trolley)


## Choose a work point for one tool. Seams advance with the job, never with the clock.
func _tool(index: int, p: float, fill: float, seams: int, bed: Vector3, time: float) -> void:
	var side := -1.0 if index % 2 == 0 else 1.0
	var bank := index / 2
	var half := Vector3(_size.z * 0.5, _size.y, _size.x * 0.5) * _fit
	var target := Vector3.ZERO
	var engaged := 0.0
	var arc := false
	if p > GEAR.x and p < RING.x and fill < 0.995:
		# Hop along the open edge, dwell on each seam and strike an arc.
		var beat := _ramp(p, GEAR.x, 0.64) * seams * 2.0 + index * 0.37
		var hop := floorf(beat)
		var q := beat - hop
		var a := _seam(hop - 1, index)
		var b := _seam(hop, index)
		var along := lerpf(a, b, _ease(q, 0.0, 0.32)) + (q - 0.32) * 0.09 * float(q > 0.32)
		if _level == 3:
			along = along * 0.5 + (-0.42 if bank == 0 else 0.42)
		var height := bed.y + half.y * clampf(fill * 0.96, 0.2, 0.92)
		var lift := sin(clampf(q / 0.32, 0.0, 1.0) * PI) * 0.055
		target = Vector3(BAY + side * (half.x * 0.88 + lift * 0.6), height + lift, bed.z + along * half.z)
		engaged = _ease(p, GEAR.x, 0.06)
		arc = q > 0.34 and engaged > 0.99
	elif p >= RING.x and p < COAT.x:
		var spin := _ramp(p, RING.x, RING.y)
		var angle := lerpf(-0.7, 0.7, spin) + bank * 0.9
		var radius := minf(half.x * 0.62, 0.17)
		var mount := _turret_rest.origin * _fit
		target = bed + Vector3(side * cos(angle) * radius, mount.y + 0.012, mount.x + sin(angle) * radius)
		engaged = 1.0
		arc = p > 0.742 and p < 0.785
	elif p >= COAT.x and p < 0.93:
		# The same heads trace the wet edge while the finish coat is sprayed.
		var sweep := lerpf(-1.0, 1.0, _ramp(p, COAT.x, COAT.y))
		var wave := sin(p * 210.0 + index * 1.7)
		target = Vector3(BAY + side * half.x * 1.05, bed.y + half.y * (0.72 + 0.26 * wave), bed.z + sweep * half.z)
		engaged = 1.0 - _ease(p, 0.90, 0.93)
	var tip := _arm(index, target, engaged)
	arc = arc and tip.distance_to(target) < 0.05
	var flicker := _noise(floorf(time * 27.0), index)
	arc = arc and _noise(floorf(time * 5.0), index + 9) > 0.12
	var flash: Node3D = _nodes.get("Arc%d" % index)
	if flash:
		flash.visible = arc and flicker > 0.16
		var bright := 0.55 + flicker * 0.75
		flash.transform = Transform3D(_axis.scaled(Vector3.ONE * bright), _axis * tip)
	var sparks: Node3D = _nodes.get("Sparks%d" % index)
	if sparks:
		var life := fposmod(time * 3.1 + index * 0.43, 1.0)
		sparks.visible = arc
		var burst := Vector3(0.5 + life * 1.2, maxf(0.7 + life * (0.5 - life), 0.1), 0.5 + life * 1.2)
		var spin := Basis(UP, floorf(time * 3.1 + index * 0.43) * 1.9)
		sparks.transform = Transform3D(_axis * spin * Basis.from_scale(burst), _axis * (tip - UP * life * life * 0.12))


func _seam(hop: float, index: int) -> float:
	return -0.78 + 1.56 * _noise(hop, index + 3)


## Two-link inverse kinematics from a carriage on the wall rail. Returns the tip.
func _arm(index: int, target: Vector3, engaged: float) -> Vector3:
	var root := shoulder(index, _level)
	var side := signf(root.x - BAY)
	var stowed := root + Vector3(-side * 0.07, -0.17, 0.05)
	if engaged > 0.0:
		var low := -0.44 if _level < 3 or index < 2 else -0.06
		var high := 0.37 if _level < 3 or index >= 2 else -0.16
		root.z = lerpf(root.z, clampf(target.z, low, high), engaged)
		target = stowed.lerp(target, engaged)
	else:
		target = stowed
	# Servos have a top speed, so stage changes never teleport a tool.
	var servo := minf(_step * 2.4, 4.0)
	if _reach.has(index):
		root.z = move_toward(_reach[index][0], root.z, servo)
		target = _reach[index][1].move_toward(target, servo)
	_reach[index] = [root.z, target]
	var offset := target - root
	var reach := clampf(offset.length(), absf(UPPER - FORE) + 0.005, UPPER + FORE - 0.002)
	var way := offset.normalized()
	var tip := root + way * reach
	var hint := (UP + Vector3(-side * 0.35, 0, 0))
	var bend := (hint - way * hint.dot(way)).normalized()
	var along := (UPPER * UPPER - FORE * FORE + reach * reach) / (2.0 * reach)
	var elbow := root + way * along + bend * sqrt(maxf(UPPER * UPPER - along * along, 0.0))
	_put("Slide%d" % index, root)
	_aim("Upper%d" % index, root, elbow)
	_aim("Fore%d" % index, elbow, tip)
	return tip


func _aim(label: String, from: Vector3, to: Vector3) -> void:
	var node: Node3D = _nodes.get(label)
	if not node:
		return
	var x := from.direction_to(to)
	var z := x.cross(UP if absf(x.y) < 0.98 else Vector3.BACK).normalized()
	node.transform = Transform3D(_axis * Basis(x, z.cross(x), z), _axis * from)


func _put(label: String, at: Vector3, shown := true) -> void:
	var node: Node3D = _nodes.get(label)
	if node:
		node.visible = shown
		node.transform = Transform3D(_axis, _axis * at)


# Product measurements and unfinished surfaces

func _receive(product: Node3D, fallback: Vector3) -> void:
	var id := product.get_instance_id() if product else -1
	if id == _product_id:
		return
	_product_id = id
	_size = fallback
	_turret_rest = Transform3D(Basis.IDENTITY, Vector3(-0.02, fallback.y, 0))
	_turret_top = 0.24
	_skins.clear()
	_extras.clear()
	_dressed = false
	if product:
		var body := product.get_node_or_null("Body") as MeshInstance3D
		if body and body.mesh:
			var bounds := body.transform * body.mesh.get_aabb()
			_size = Vector3(bounds.size.x, bounds.end.y, bounds.size.z)
		var turret := product.get_node_or_null("Turret") as Node3D
		if turret:
			_turret_rest = turret.transform
			_turret_top = 0.05
			for mesh: MeshInstance3D in _meshes(turret):
				var to_turret := turret.transform.affine_inverse() * _within(mesh, product)
				_turret_top = maxf(_turret_top, _crown(mesh, to_turret))
		for child in product.get_children():
			if child is Node3D and child != turret and child != body:
				_extras.append({"node": child, "gear": _is_gear(child, body)})
		for mesh: MeshInstance3D in _meshes(product):
			_undress(mesh, product, turret)
	_fit = minf(1.0, LONGEST / maxf(_size.x, 0.1))


## Lifting eye height near the turret's center, ignoring whip aerials.
func _crown(mesh: MeshInstance3D, xform: Transform3D) -> float:
	if not mesh.mesh:
		return 0.0
	var top := 0.0
	for point in mesh.mesh.get_faces():
		var at := xform * point
		if Vector2(at.x, at.z).length() < 0.085:
			top = maxf(top, at.y)
	return top


func _is_gear(node: Node, body: Node3D) -> bool:
	var label := String(node.name).to_lower()
	for word in ["gear", "wheel", "track", "tread", "axle", "road", "sprocket", "suspension"]:
		if label.contains(word):
			return true
	return body != null and node is Node3D and node.position.y < 0.15


func _meshes(root: Node) -> Array:
	var found := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		found.push_front(root)
	return found


func _within(node: Node3D, root: Node3D) -> Transform3D:
	var result := node.transform
	var parent := node.get_parent() as Node3D
	while parent and parent != root:
		result = parent.transform * result
		parent = parent.get_parent() as Node3D
	return result


func _undress(mesh: MeshInstance3D, product: Node3D, turret: Node3D) -> void:
	if not mesh.mesh:
		return
	var aloft := turret != null and (mesh == turret or turret.is_ancestor_of(mesh))
	var place := _within(mesh, product)
	for i in mesh.mesh.get_surface_count():
		var source := mesh.get_active_material(i) as ShaderMaterial
		if not source or not source.shader:
			continue
		var shader := _cutaway(source.shader)
		if not shader:
			continue
		var skin := source.duplicate() as ShaderMaterial
		skin.shader = shader
		skin.set_shader_parameter("build_place", Projection(place))
		skin.set_shader_parameter("build_size", _size)
		mesh.set_surface_override_material(i, skin)
		_skins.append({"mesh": mesh, "surface": i, "skin": skin, "aloft": aloft})


func _reveal(p: float, fill: float, product: Node3D) -> void:
	var finished := p >= COAT.y + 0.005
	var turret := product.get_node_or_null("Turret") as Node3D
	if turret:
		turret.visible = p >= TURRET.x
		if p >= TURRET.y:
			turret.transform = _turret_rest
	for extra in _extras:
		if is_instance_valid(extra.node):
			extra.node.visible = p >= (GEAR.x if extra.gear else TURRET.y)
	if finished:
		# Hand back the shared production material before the vehicle leaves.
		if not _dressed:
			_dressed = true
			for item in _skins:
				if is_instance_valid(item.mesh):
					item.mesh.set_surface_override_material(item.surface, null)
		return
	if _dressed:
		_dressed = false
		for item in _skins:
			if is_instance_valid(item.mesh):
				item.mesh.set_surface_override_material(item.surface, item.skin)
	var coat := _ramp(p, COAT.x, COAT.y)
	for item in _skins:
		item.skin.set_shader_parameter("build_fill", 2.0 if item.aloft else fill)
		item.skin.set_shader_parameter("build_coat", coat)


## Extend the vehicle's own shader with a panel-by-panel cutaway, bare metal and a
## paint line. Its later edits therefore remain visible during production too.
static func _cutaway(source: Shader) -> Shader:
	var key := source.get_instance_id()
	if _cut.has(key):
		return _cut[key]
	var code := source.code
	var result: Shader = null
	var body := code.find("void fragment() {")
	var close := -1
	var depth := 0
	if body >= 0:
		for i in range(code.find("{", body), code.length()):
			if code[i] == "{":
				depth += 1
			elif code[i] == "}":
				depth -= 1
				if depth == 0:
					close = i
					break
	if close > 0 and code.contains("shader_type spatial;"):
		code = code.insert(close, """
	float build_bare = smoothstep(build_coat * 1.1 - 0.05, build_coat * 1.1 - 0.03, build_at.x / build_size.x + 0.5);
	float build_tone = dot(ALBEDO, vec3(0.3, 0.55, 0.15));
	ALBEDO = mix(ALBEDO, vec3(0.115, 0.092, 0.077) + build_tone * vec3(0.42, 0.37, 0.33), build_bare * 0.94);
	EMISSION *= 1.0 - build_bare;
	EMISSION += vec3(1.0, 0.36, 0.08) * smoothstep(0.04, 0.0, build_edge) * (1.0 - build_flat) * 0.8;
	if (!FRONT_FACING) {
		ALBEDO = vec3(0.035, 0.038, 0.042);
	}
""")
		code = code.insert(body + "void fragment() {".length(), """
	float build_cell = fract(sin(floor(build_at.x * 11.0) * 41.7 + step(0.0, build_at.z) * 17.3) * 437.5);
	float build_edge = build_fill * 1.17 - build_cell * 0.16 - build_at.y / build_size.y;
	if (build_edge < 0.0) discard;
""")
		var head := "\nuniform mat4 build_place = mat4(1.0);\nuniform vec3 build_size = vec3(1.0);\n" \
			+ "uniform float build_fill = 1.0;\nuniform float build_coat = 1.0;\nvarying vec3 build_at;\nvarying float build_flat;\n"
		var assign := "\n\tbuild_at = (build_place * vec4(VERTEX, 1.0)).xyz;\n\tbuild_flat = abs(NORMAL.y);\n"
		if code.contains("void vertex() {"):
			code = code.replace("void vertex() {", "void vertex() {" + assign)
		else:
			code += "\nvoid vertex() {" + assign + "}\n"
		if code.contains("render_mode "):
			code = code.replace("render_mode ", "render_mode cull_disabled, ")
		else:
			head = "\nrender_mode cull_disabled;" + head
		# Uniforms belong after the render mode, before the shader's own code.
		var modes := code.find("render_mode ")
		var at := code.find(";", modes) + 1 if modes >= 0 else code.find(";") + 1
		code = code.insert(at, head)
		result = Shader.new()
		result.code = code
	_cut[key] = result
	return result


static func _noise(step: float, lane: int) -> float:
	return fposmod(sin(step * 12.9898 + lane * 78.233) * 43758.5453, 1.0)


static func _ramp(value: float, from: float, to: float) -> float:
	return clampf((value - from) / (to - from), 0.0, 1.0)


static func _ease(value: float, from: float, to: float) -> float:
	return smoothstep(from, to, value)
