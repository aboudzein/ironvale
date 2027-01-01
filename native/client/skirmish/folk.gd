extends "res://client/models/forge.gd"
## The people and carts of a base, each one small mesh. They stand as tall as a
## squad's soldiers and are far simpler, because nobody commands them. Local +X is
## forward. UV2.y names the parts walker.gdshader moves.
enum { HAND, PORTER, GUARD, CART }
enum { BODY, LEFT_LEG, RIGHT_LEG, LEFT_ARM, RIGHT_ARM, LOAD, GUN, WHEELS }
const SKIN := Color("c8977a", 0.93)
const VEST := Color("e07a24", 0.93)
const STRIPE := Color("f2ead0", 0.93)
const CLOTH := Color("4f5f72", 0.93)
const COAT := Color("3a3331", 0.93)
const BOOT := Color("2a2623", 0.97)
const HAT := Color("f0c033", 0.93)
static var _meshes := {}
var _part := BODY
var _axle := 0.0


static func mesh(role: int, union: bool) -> ArrayMesh:
	var key := [role, union]
	if not _meshes.has(key):
		# A static function cannot name its own script, so load the cached one.
		var forge = load("res://client/skirmish/folk.gd").new(CRIMSON if union else BLUE)
		if role == CART:
			forge._cart(union)
		else:
			forge._person(role, union)
		_meshes[key] = forge.finish()
	return _meshes[key]


func _face(vertices: PackedVector3Array, color: Color) -> void:
	var first := _finish.size()
	super(vertices, color)
	_mark(first)


func _turned(lower: PackedVector3Array, upper: PackedVector3Array, c: Color, axis: Basis) -> void:
	var first := _finish.size()
	super(lower, upper, c, axis)
	_mark(first)


func _mark(first: int) -> void:
	for i in range(first, _finish.size()):
		_finish[i].y = _part
		if _part == WHEELS:
			_surface[i].x = _axle


func _person(role: int, union: bool) -> void:
	var trousers := COAT if union else CLOTH
	var shirt := COAT.lightened(0.10) if union else CLOTH.lightened(0.12)
	var vest := Color(paint, 0.93) if role == GUARD else (Color("b0452f", 0.93) if union else VEST)
	for s: int in [-1, 1]:
		_part = LEFT_LEG if s < 0 else RIGHT_LEG
		box(Vector3(0.0, 0.045, s * 0.017), Vector3(0.026, 0.072, 0.024), trousers, 0.004)
		box(Vector3(0.006, 0.008, s * 0.017), Vector3(0.042, 0.016, 0.026), BOOT, 0.003)
		_part = LEFT_ARM if s < 0 else RIGHT_ARM
		box(Vector3(0.0, 0.104, s * 0.043), Vector3(0.022, 0.056, 0.019), shirt, 0.004)
		box(Vector3(0.0, 0.070, s * 0.043), Vector3(0.019, 0.018, 0.017), SKIN, 0.003)
	_part = BODY
	box(Y * 0.106, Vector3(0.042, 0.064, 0.064), vest, 0.008)
	box(Y * 0.100, Vector3(0.0435, 0.007, 0.0655), STRIPE if role != GUARD else DARK)
	box(Y * 0.078, Vector3(0.038, 0.014, 0.056), trousers, 0.004)
	drum(Y * 0.152, 0.0155, 0.026, SKIN, 8)
	var hat := Color(paint, 0.93) if role == GUARD else (Color("c9c2b4", 0.93) if union else HAT)
	lathe(Y * 0.160, [Vector2(0.0215, 0), Vector2(0.0205, 0.010), Vector2(0.011, 0.020)], [hat], 8)
	box(Vector3(0.014, 0.161, 0), Vector3(0.026, 0.003, 0.030), hat)
	if role == PORTER:
		_part = LOAD
		box(Vector3(0.060, 0.098, 0), Vector3(0.056, 0.046, 0.066), OCHRE.lightened(0.15), 0.004)
		box(Vector3(0.060, 0.098, 0), Vector3(0.058, 0.007, 0.068), DARK)
	elif role == GUARD:
		_part = GUN
		bar(Vector3(0.010, 0.088, 0.030), Vector3(0.070, 0.112, -0.030), 0.010, DARK)
		bar(Vector3(0.060, 0.108, -0.020), Vector3(0.086, 0.118, -0.046), 0.005, DECK)


## An electric tug with a flat bed and a load of crates.
func _cart(union: bool) -> void:
	var body := Color("7a2f26") if union else Color("dca32b")
	for axle: float in [0.085, -0.095]:
		_part = WHEELS
		_axle = axle
		for s: float in [-1.0, 1.0]:
			tube(Vector3(axle, 0.035, s * 0.062), Vector3(axle, 0.035, s * 0.088), 0.035, RUBBER, 12)
			tube(Vector3(axle, 0.035, s * 0.0885), Vector3(axle, 0.035, s * 0.091), 0.018, ALLOY, 6)
	_part = BODY
	box(Vector3(-0.005, 0.052, 0), Vector3(0.310, 0.022, 0.120), DECK, 0.006)
	box(Vector3(0.105, 0.084, 0), Vector3(0.096, 0.046, 0.136), body, 0.012)
	box(Vector3(0.022, 0.100, 0), Vector3(0.020, 0.084, 0.126), body, 0.004)
	box(Vector3(0.155, 0.078, 0), Vector3(0.006, 0.014, 0.100), lens(WHITE_LIGHT))
	bar(Vector3(0.090, 0.10, 0.0), Vector3(0.072, 0.135, 0.0), 0.006, DARK)
	# The driver keeps both hands on the wheel.
	box(Vector3(0.048, 0.128, 0), Vector3(0.038, 0.056, 0.056), COAT if union else VEST, 0.008)
	for s: float in [-1.0, 1.0]:
		bar(Vector3(0.050, 0.142, s * 0.030), Vector3(0.080, 0.126, s * 0.010), 0.012, CLOTH)
	drum(Vector3(0.050, 0.168, 0), 0.0155, 0.026, SKIN, 8)
	lathe(Vector3(0.050, 0.176, 0), [Vector2(0.0215, 0), Vector2(0.0205, 0.010), Vector2(0.011, 0.020)], [Color("c9c2b4", 0.93) if union else HAT], 8)
	_part = LOAD
	box(Vector3(-0.055, 0.098, -0.026), Vector3(0.082, 0.070, 0.056), OCHRE.lightened(0.12), 0.005)
	box(Vector3(-0.072, 0.090, 0.032), Vector3(0.060, 0.054, 0.050), paint, 0.005)
	box(Vector3(-0.126, 0.086, 0.004), Vector3(0.044, 0.046, 0.080), DECK, 0.005)
