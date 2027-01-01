extends Node3D
## What is left of a building for the 60 seconds the game keeps its ruin: the
## fall, broken walls around a heap, smoke that thins out, and a fade into burnt
## ground at the end. Everything is a pose of the ruin's age.
##
##   setup(air, entry, model, seen, coat, light, clock)   the ruin owns the model
##   present(clock)
##   release()                                            drops its smoke
const Aftermath = preload("aftermath.gd")
const Air = preload("air.gd")
const Coat = preload("res://client/models/coat.gd")
const Cinder = preload("res://client/models/cinder.gd")
const Collapse = preload("collapse.gd")
const Kit = preload("kit.gd")
const Twin = preload("res://client/models/twin.gd")
const MARK = preload("mark.gdshader")
const LASTS := 60.0
const FADES := 8.0
## How long the remains keep burning and smoking.
const BURNS := 16.0
const SMOKES := 44.0
const OIL := 40.0
static var _plane: PlaneMesh
static var _scorch: ShaderMaterial

var at := 0.0
# When the game takes it away, which a blast that came late does not put off.
var _ends := LASTS
var _air: Air
var _coat: Coat
var _heap_coat: Coat
var _model: Node3D
var _heap: Node3D
var _mark: Twin
var _contact: Node3D
var _smoke: Array[Dictionary] = []
var _radius := 1.0
var _top := 1.0
var _foot := 0.0
var _from := Vector2.ZERO
var _light := false
# Land that carries the heap. The sea closes over what falls into it.
var _dry := true
# A model file that lets go of its own parts as it comes down.
var _parts: GDScript
var _last := -1.0


## Burnt ground, shared with wrecks.
static func scorch(size: Vector2) -> Twin:
	if not _plane:
		_plane = PlaneMesh.new()
		_plane.size = Vector2.ONE
		_scorch = ShaderMaterial.new()
		_scorch.shader = MARK
		_scorch.set_shader_parameter("grain", Coat.stock().get_shader_parameter("grain"))
		_scorch.render_priority = -1
	var mark := Twin.new()
	mark.material_override = _scorch
	mark.name = "Scorch"
	mark.mesh = _plane
	mark.scale = Vector3(size.x, 1.0, size.y)
	mark.position.y = 0.008
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mark


## The heap of a fallen footprint, on shared meshes.
static func rubble(seen: Dictionary, radius: float, rust: bool, light: bool, variant: int) -> MeshInstance3D:
	if rust and not light:
		var clinker := Cinder.wreckage(maxf(0.4, snappedf(radius, 0.1)))
		clinker.transform = Transform3D.IDENTITY
		return clinker
	var heap := MeshInstance3D.new()
	var half := Vector2(seen.half * 0.96).snappedf(0.05).max(Vector2(0.16, 0.10))
	heap.mesh = Kit.piece("heap", rust, [half, variant])
	return heap


func setup(air: Air, entry: Dictionary, model: Node3D, seen: Dictionary, coat: Coat, radius: float, light: bool, clock: float) -> void:
	name = "Ruin"
	_air = air
	_model = model
	_coat = coat
	_radius = radius
	_light = light
	_top = seen.top
	_foot = model.position.y
	_from = Vector2(model.position.x, model.position.z)
	at = entry.at
	_ends = entry.get("fell", at) + LASTS
	var rust: bool = entry.style == "cinder"
	var place := Transform3D(model.transform.basis * seen.facing, model.position)
	for loose in ["Workpiece", "ReceivingBay"]:
		var extra := model.get_node_or_null(loose)
		if extra:
			extra.free()
	_contact = model.get_node_or_null("Contact")
	var file: GDScript = model.get_meta("file") if model.has_meta("file") else null
	_parts = file if file and file.has_method("fall") else null
	_heap = Node3D.new()
	_heap.transform = place
	add_child(_heap)
	var land: Rect2 = seen.plot
	_dry = land.has_area()
	var part := seen
	if _dry and land != Rect2(-seen.half, seen.half * 2.0):
		part = seen.merged({"half": land.size * 0.5}, true)
		_heap.transform = place * Transform3D(Basis.IDENTITY, Vector3(land.get_center().x, 0, land.get_center().y))
	_heap.visible = _dry
	_heap.add_child(rubble(part, radius, rust and part == seen, light, int(entry.id) % 3))
	# A tall building leaves a tall heap.
	_heap.scale.y = clampf(_top * 1.1, 0.6, 1.4)
	_heap_coat = Coat.new(_heap, 1.3, rust)
	_heap_coat.wear(0.22)
	var half_size: Vector2 = part.half * (2.5 if light else 3.0)
	_mark = scorch(half_size.max(Vector2.ONE * 0.7))
	_mark.transform = Transform3D(place.basis, Vector3(_heap.position.x, 0.008, _heap.position.z)) * Transform3D(Basis.from_scale(_mark.scale), Vector3.ZERO)
	_mark.visible = _dry
	add_child(_mark)
	var seed := float(int(entry.id) % 97)
	Collapse.blow(air, seen, place, radius, at, clock, seed, rust, light, entry.get("swept", false))
	if not light:
		_smoke.append_array(Aftermath.start(air, entry.kind, place, seen, at, clock, seed))
	if entry.get("swept", false):
		_cinder(place, seen, clock, int(entry.id))
	elif not light:
		var size := clampf(0.5 + radius * 0.55, 0.6, 1.15)
		for i in 3:
			var spot := place * Vector3(seen.half.x * [0.40, -0.48, 0.05][i], 0.12, seen.half.y * [0.30, -0.05, -0.50][i])
			if clock < at + SMOKES:
				_linger(air.plume("soot" if i == 0 else "ember", spot, at + 0.6 + i * 0.3, [0.8, 1.0, 1.0][i], size), at + SMOKES - i * 8.0)
			# Oil burns on the water for as long as nobody can build there again.
			var burns := BURNS if _dry else OIL
			if clock < at + burns and i < 2:
				_linger(air.plume("flame", spot, at + 0.5, 0.65 if _dry else 1.0, size * 0.7), at + burns - i * 6.0)


# One of many that a single blast brought down. Every third one burns, or the smoke of a
# whole base would hide it.
func _cinder(place: Transform3D, seen: Dictionary, clock: float, id: int) -> void:
	var size := clampf(0.5 + _radius * 0.55, 0.6, 1.15)
	var spot := place * Vector3(seen.half.x * 0.3, 0.12, seen.half.y * 0.2)
	if clock < at + SMOKES * 0.6:
		_linger(_air.plume("soot" if id % 3 == 0 else "ember", spot, at + 1.0, 0.7, size), at + SMOKES * (0.6 if id % 3 == 0 else 0.4))
	if clock < at + BURNS and id % 3 == 0:
		_linger(_air.plume("flame", spot, at + 0.5, 0.65 if _dry else 1.0, size * 0.7), at + BURNS)


# The end is known from the start, so the smoke needs no further attention.
func _linger(source: Dictionary, until: float) -> void:
	_air.lasts(source, until)
	_smoke.append(source)


func present(clock: float) -> void:
	var age := clock - at
	if age < 0.0:
		# The blast is on its way.
		_coat.wear(0.001)
		_heap.position.y = -0.45
		_mark.tell(Color(0, 0, 0))
		return
	var fall := Collapse.amount(age, _radius)
	var left := _ends - clock
	var gone := 1.0 - smoothstep(0.5, FADES, left)
	if fall >= 1.0 and gone <= 0.0 and _last == 1.0 and _dry:
		_coat.wear(1.0, 1.0, 1.0, _embers(age))
		return
	_last = fall if gone <= 0.0 else -1.0
	# The first blast blackens it, then it drops into its own footprint.
	_coat.wear(minf(1.0, 0.45 + age * 1.6), maxf(0.001, fall), minf(1.0, age * 4.0), _embers(age))
	_coat.strip(fall > 0.06)
	if _parts:
		_parts.fall(_model, fall)
		if _model.has_meta(&"whole"):
			_model.get_meta(&"whole").update()
	var drop := _top * 0.10 * fall * fall
	var shake := sin(age * 46.0) * 0.012 * (1.0 - fall) * smoothstep(0.0, 0.08, age)
	_model.position.y = _foot - drop
	if not _dry:
		# Its legs give way, and by the time the fire is out it has gone under.
		_model.position.y -= _top * (0.35 * fall + 0.9 * smoothstep(OIL * 0.5, OIL + 4.0, age))
	_model.position.x = _from.x + shake
	_model.position.z = _from.y + shake * 0.6
	_heap.position.y = lerpf(-0.45, 0.0, smoothstep(0.25, 0.9, fall)) - gone * (0.46 * _heap.scale.y)
	_coat.fade(gone)
	if _contact:
		_contact.visible = fall < 0.6
	_mark.tell(Color(smoothstep(0.1, 0.9, fall) * smoothstep(0.0, 3.0, left), 0, 0))


func _embers(age: float) -> float:
	# Stepped, because the walls only need telling when it shows.
	return snappedf(1.0 - smoothstep(4.0, 30.0, age), 0.05)


func release() -> void:
	for source in _smoke:
		_air.drop(source)
	_smoke.clear()
