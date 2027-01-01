extends "res://client/models/forge.gd"
## Soldiers. A squad is one MultiMesh: every figure shares one mesh that holds the
## body and each trade's equipment, and infantry.gdshader poses it. That costs one
## draw call for the squad and one for the soft shadows under its feet.
##
## Figures stand about 0.19 m tall, larger than the vehicles' scale, so a soldier
## still reads beside a tank from the tactical camera. Each part is modelled around
## its own joint with +X forward, +Y up and +Z to the right.
##
## Files in units/ choose the trades, and with them how many figures there are.
## Nothing here is random: a squad's phase decides how they stand and when each of
## them steps.

enum { PELVIS, CHEST, HEAD, THIGH, SHIN = 5, FOOT = 7, ARM = 9, FOREARM = 11, WEAPON = 13, COAT, CART = 16, WHEEL, WARHEAD, ARC, CASE, DISH, FEED, POLE }
enum { RIFLE = 1, LAUNCHER, WELDER, MECHANIC, TROLLEY, OPERATOR }
const SHADER = preload("res://client/models/infantry.gdshader")
const SHADE = preload("res://client/models/infantry_shade.gdshader")
const CINDER := "cinder"
## Seconds from the hit until the last trace has gone.
const FALL := 3.0
## A loose group, in metres. Nobody stands in rank and file.
const LOOSE: Array[Vector2] = [Vector2(0.16, 0.02), Vector2(0.04, -0.15), Vector2(0.02, 0.16), Vector2(-0.11, 0.01), Vector2(-0.145, -0.17)]
## Engineers leave room behind the first of them, who pulls the trolley.
const CONVOY: Array[Vector2] = [Vector2(0.15, 0.0), Vector2(0.10, -0.155), Vector2(0.05, 0.16), Vector2(-0.10, -0.155), Vector2(-0.15, 0.15)]
## Two who work close together.
const PAIR: Array[Vector2] = [Vector2(0.065, 0.045), Vector2(-0.065, -0.080)]
const GUN_STEEL := Color("4a4543", 0.98)
const RUST_BAND := Color("8a4a2c", 0.93)
const YELLOW := Color("eab42c", 0.93)
const PAPER := Color("e9e5d6", 0.93)
## Radius of the trolley's wheels. The shader rolls them by the same number.
const AXLE := 0.024

static var _meshes := {}
static var _cloth: ShaderMaterial
static var _shadow: PlaneMesh

var _joint := 0
var _joints := PackedByteArray()
var union := false
var suit := Color("b7a884", 0.93)
var legs := Color("8d8266", 0.93)
var vest := Color("3f474c", 0.93)
var straps := Color("6a5a3e", 0.93)
var boots := Color("2a2623", 0.97)
var skin := Color("c8977a", 0.93)
var gun := Color("4d5458", 0.98)
var badge := BLUE


# Squads -----------------------------------------------------------------------

## trades lists one role for each figure. The first is the last to fall.
static func squad(trades: Array, team: Color, style: String, convoy := false) -> Node3D:
	var key := [trades, team, style]
	if not _meshes.has(key):
		var figure := new(team, style == CINDER)
		if WELDER in trades:
			figure._engineer()
		elif OPERATOR in trades:
			figure._operative()
		else:
			figure._soldier()
		# Two figures of one trade share their gear.
		for trade: int in [RIFLE, LAUNCHER, WELDER, MECHANIC, OPERATOR]:
			if trade in trades:
				figure._equip(trade)
		if convoy:
			figure._equip(TROLLEY)
		_meshes[key] = figure.finish()
	var model := Node3D.new()
	model.name = "Squad"
	var figures := MultiMeshInstance3D.new()
	figures.name = "Figures"
	var crowd := MultiMesh.new()
	crowd.transform_format = MultiMesh.TRANSFORM_3D
	# The compatibility renderer tints by an unset colour unless one is stored.
	crowd.use_colors = true
	crowd.use_custom_data = true
	crowd.mesh = _meshes[key]
	crowd.instance_count = trades.size() + int(convoy)
	for i in crowd.instance_count:
		crowd.set_instance_color(i, Color.WHITE)
	figures.multimesh = crowd
	model.add_child(figures)
	model.set_meta("crew", Crew.new(model, trades, convoy))
	return model


## The moment for every squad posed with `live` in its state. They share one clock,
## so those who only stand and breathe need no attention from anyone.
static func beat(clock: float) -> void:
	if _cloth:
		_cloth.set_shader_parameter(&"tempo", fmod(clock, 3600.0))


static func animate(model: Node3D, state: Dictionary, time: float, dt: float) -> void:
	model.get_meta("crew").pose(state, time, dt)


## What one squad remembers between frames: how far each change of pose has come,
## and where its fallen lie. The first pose after loading snaps into place.
class Crew:
	var _model: Node3D
	var _figures: MultiMeshInstance3D
	var _trades: Array
	var _count := 0
	var _convoy: bool
	var _phase := INF
	var _alive := -1
	var _run := 0.0
	var _aim := 0.0
	var _mend := 0.0
	var _duck := 0.0
	var _heading := 0.0
	var _march := 0.0
	# What the shader was last told.
	var _gait := Vector4.ZERO
	var _act := Vector4(0, 0, 100, 0)
	var _twist := 0.0
	# Seconds since each figure fell, or -1. Then where, and how far it has faded in.
	var _fell := PackedFloat32Array()
	var _grave: Array[Transform3D] = []
	var _parked := Transform3D.IDENTITY
	var _frame := Transform3D.IDENTITY
	var _shown := PackedFloat32Array()


	func _init(model: Node3D, trades: Array, convoy: bool) -> void:
		_model = model
		_figures = model.get_child(0)
		_trades = trades
		_count = trades.size()
		_convoy = convoy
		_fell.resize(_count)
		_fell.fill(-1.0)
		_shown.resize(_count)
		_shown.fill(1.0)
		_grave.resize(_count)


	func pose(state: Dictionary, time: float, dt: float) -> void:
		var fresh := _alive < 0
		var doing: String = state.get("doing", "stand")
		var age: float = state.get("shot_age", 100.0)
		var aim: float = state.get("aim", 0.0)
		var speed: float = state.get("speed", 0.0)
		var moving := 1.0 if doing == "walk" or (doing == "enter" and speed > 0.01) else 0.0
		var firing := 1.0 if doing == "fire" or age < 0.7 else 0.0
		var ease := 1.0 if fresh else 1.0 - exp(-9.0 * dt)
		_run = lerpf(_run, moving, ease)
		_aim = lerpf(_aim, firing, 1.0 if fresh else 1.0 - exp(-14.0 * dt))
		_mend = lerpf(_mend, 1.0 if doing == "mend" or doing == "hack" else 0.0, ease)
		_duck = lerpf(_duck, 1.0 if doing == "enter" else 0.0, ease)
		# Soldiers turn on their heels. The ground they hold doesn't turn with them,
		# so a new order never swings the whole group around its middle.
		var bearing := _model.rotation.y
		var facing := bearing if moving > 0.0 else bearing + aim
		_heading = facing if fresh else lerp_angle(_heading, facing, 1.0 - exp(-11.0 * dt))
		_march = bearing if fresh else lerp_angle(_march, bearing, 1.0 - exp(-7.0 * dt))
		var ground := _march if _convoy else 0.0
		if _figures.rotation.y != ground - bearing:
			_figures.rotation.y = ground - bearing
		var twist := clampf(angle_difference(0.0, aim), -1.3, 1.3) if moving > 0.0 else 0.0
		var gait := Vector4(state.get("walked", 0.0), _run, _duck, _heading - ground)
		if gait != _gait:
			_gait = gait
			_figures.set_instance_shader_parameter(&"gait", gait)
		var act := Vector4(_aim, _mend, age, -1.0 if state.get("live", false) else fmod(time, 3600.0))
		if act != _act:
			_act = act
			_figures.set_instance_shader_parameter(&"act", act)
		if twist != _twist:
			_twist = twist
			_figures.set_instance_shader_parameter(&"twist", twist)
		_muster(clampi(state.get("alive", _count), 0, _count), state.get("phase", 0.0), fresh, dt)


	## Stand the living in place and lay the fallen where they dropped.
	func _muster(alive: int, phase: float, fresh: bool, dt: float) -> void:
		var changed := alive != _alive or phase != _phase
		var crowd := _figures.multimesh
		var frame := _model.transform * _figures.transform
		var ground := _figures.rotation.y + _model.rotation.y
		_phase = phase
		# Those who lie on the ground stay there while the rest walk on.
		var moved := changed or frame != _frame
		_frame = frame
		var falling := false
		for i in _count:
			if i < alive:
				if _fell[i] >= 0.0:
					# A replacement walks in. Nobody rises from the dead.
					_fell[i] = -1.0
					_shown[i] = 0.0
					changed = true
				if _shown[i] < 1.0:
					_shown[i] = minf(1.0, _shown[i] + dt * 2.0)
					changed = true
			elif fresh:
				_fell[i] = FALL
				changed = true
			elif _fell[i] < 0.0:
				_fell[i] = 0.0
				_grave[i] = frame * Transform3D(Basis(Vector3.UP, _heading - ground), _post(i))
				if i == 0:
					_parked = frame * Transform3D(Basis.IDENTITY, _post(0))
				changed = true
			elif _fell[i] < FALL:
				_fell[i] = minf(FALL, _fell[i] + dt)
				falling = true
				changed = changed or moved or _fell[i] >= FALL
		_alive = alive
		if not changed:
			if falling:
				for i in crowd.instance_count:
					if i < _count and _fell[i] >= 0.0:
						crowd.set_instance_custom_data(i, Color(_seed(i), _trade(i), _fell[i], shown(i)))
			return
		var far := 0.5
		for i in crowd.instance_count:
			var at := place(i)
			var fell := _fell[i] if i < _count else -1.0
			crowd.set_instance_transform(i, at)
			crowd.set_instance_custom_data(i, Color(_seed(i), _trade(i), fell, shown(i)))
			far = maxf(far, at.origin.length() + 0.3)
		_figures.custom_aabb = AABB(Vector3(-far, -0.05, -far), Vector3(far * 2.0, 0.4, far * 2.0))


	## Where a figure stands or lies, as seen from the squad's own drawing node.
	## The one after the last engineer is the trolley. It belongs to the first of them
	## and goes when they do.
	func place(i: int) -> Transform3D:
		var owner := i if i < _count else 0
		if _fell[owner] >= FALL:
			return Transform3D(Basis.from_scale(Vector3.ZERO), _post(owner))
		if _fell[owner] < 0.0:
			return Transform3D(Basis.IDENTITY, _post(owner))
		return (_model.transform * _figures.transform).affine_inverse() * (_grave[i] if i < _count else _parked)


	## How much of a figure is left to see, from zero to one.
	func shown(i: int) -> float:
		var owner := i if i < _count else 0
		return _shown[owner] * (1.0 - smoothstep(1.7, FALL, _fell[owner]))


	func _seed(i: int) -> float:
		return fposmod(_phase * 0.618 + i * 0.382, 1.0)


	## A welder with both hands free is marked by a fraction. The first one tows.
	func _trade(i: int) -> float:
		if i == _count:
			return TROLLEY
		return _trades[i] + (0.25 if _trades[i] == WELDER and i > 0 else 0.0)


	## Where a figure belongs, before the whole group turns or moves.
	func _post(i: int) -> Vector3:
		var spot: Vector2 = CONVOY[i] if _convoy else (PAIR if _count == 2 else LOOSE)[i].rotated(fposmod(_phase * 2.4, TAU))
		if i > 0 or not _convoy:
			spot += Vector2.from_angle(_phase * 5.0 + i * 2.4) * 0.016
		return Vector3(spot.x, 0, spot.y)


# Mesh -------------------------------------------------------------------------

func _init(team := BLUE, cinder := false) -> void:
	super(team, 1)
	union = cinder
	# Small figures need a clearer pigment than a building to carry their side.
	badge = Color.from_hsv(team.h, clampf(team.s, 0.68, 0.80), 0.72)
	if union:
		badge = Color("d22a1f")
		suit = Color("7d6d66", 0.93)
		legs = Color("544844", 0.93)
		vest = Color("3a3130", 0.93)
		straps = Color("b08e62", 0.93)
		boots = Color("1b1817", 0.97)


## Everything built until the next call hangs from this joint, and only the given
## trade carries it. Trade 0 is the body all of them share.
func _hang(joint: int, trade := 0) -> void:
	_mark()
	_joint = joint + trade * 32


func _mark() -> void:
	var from := _joints.size()
	_joints.resize(_points.size())
	for i in range(from, _joints.size()):
		_joints[i] = _joint


func finish() -> ArrayMesh:
	_mark()
	for i in _finish.size():
		_finish[i].y = _joints[i]
	var mesh := super()
	if _cloth == null:
		_cloth = ShaderMaterial.new()
		_cloth.shader = SHADER
		_cloth.set_shader_parameter("grain", mesh.surface_get_material(0).get_shader_parameter("grain"))
		_shadow = PlaneMesh.new()
		_shadow.size = Vector2(0.19, 0.15)
		_shadow.center_offset = Vector3(0.008, 0.006, 0)
	mesh.surface_set_material(0, _cloth)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _shadow.get_mesh_arrays())
	var patch := ShaderMaterial.new()
	patch.shader = SHADE
	mesh.surface_set_material(1, patch)
	return mesh


func _block(at: Vector3, size: Vector3, color: Color, taper := 0.0, cut := 0.0, axis := Basis.IDENTITY) -> void:
	box(at, size, color, cut, axis, taper)


func _limbs(sleeve: Color, trousers: Color) -> void:
	for side in 2:
		var s := side * 2.0 - 1.0
		_hang(THIGH + side)
		_block(Vector3(0, -0.019, 0), Vector3(0.025, 0.046, 0.0235), trousers)
		_hang(SHIN + side)
		_block(Vector3(-0.001, -0.019, 0), Vector3(0.0205, 0.044, 0.020), trousers.darkened(0.08))
		_block(Vector3(0.0095, -0.003, 0), Vector3(0.008, 0.017, 0.018), vest)
		_hang(FOOT + side)
		_block(Vector3(0.0065, -0.002, 0), Vector3(0.037, 0.018, 0.0205), boots, 0.0025)
		_block(Vector3(-0.001, 0.010, 0), Vector3(0.0215, 0.014, 0.021), boots)
		_hang(ARM + side)
		_block(Vector3(0, -0.015, 0), Vector3(0.021, 0.040, 0.0205), sleeve)
		# The shoulder carries the side's colour, turned up toward the camera.
		_block(Vector3(0, 0.0045, s * 0.0035), Vector3(0.033, 0.017, 0.0275), badge, 0.004, 0.007)
		_block(Vector3(0, -0.011, s * 0.0105), Vector3(0.022, 0.016, 0.004), badge)
		_hang(FOREARM + side)
		_block(Vector3(0, -0.015, 0), Vector3(0.0175, 0.034, 0.0175), sleeve.darkened(0.06))
		_block(Vector3(0, -0.035, 0), Vector3(0.0165, 0.014, 0.0165), boots.lightened(0.10))


func _soldier() -> void:
	_limbs(suit, legs)
	_hang(PELVIS)
	_block(Vector3(0, 0.002, 0), Vector3(0.032, 0.027, 0.050), legs)
	_block(Vector3(0, 0.0145, 0), Vector3(0.036, 0.008, 0.054), straps)
	for s: float in [-1.0, 1.0]:
		_block(Vector3(0.003, 0.007, s * 0.028), Vector3(0.022, 0.018, 0.010), straps.darkened(0.15))
	_hang(CHEST)
	_block(Vector3(0, 0.024, 0), Vector3(0.036, 0.050, 0.054), suit, 0.0, 0.008)
	_block(Vector3(0.002, 0.027, 0), Vector3(0.044, 0.034, 0.050), vest, 0.002, 0.008)
	for i in 3:
		_block(Vector3(0.0245, 0.017, (i - 1) * 0.0155), Vector3(0.008, 0.018, 0.012), straps)
	if union:
		_greatcoat()
		# A respirator drum rides on the back.
		tube(Vector3(-0.031, 0.006, 0), Vector3(-0.031, 0.048, 0), 0.017, GUN_STEEL, 8)
		tube(Vector3(-0.031, 0.048, 0), Vector3(-0.031, 0.054, 0), 0.010, RUST_BAND, 8)
		_block(Vector3(-0.031, 0.027, 0), Vector3(0.037, 0.008, 0.037), badge)
	else:
		_block(Vector3(-0.031, 0.027, 0), Vector3(0.026, 0.042, 0.042), straps.lightened(0.08), 0.002, 0.007)
		tube(Vector3(-0.031, 0.053, -0.024), Vector3(-0.031, 0.053, 0.024), 0.0095, suit.darkened(0.25), 7)
		_block(Vector3(-0.0455, 0.030, 0), Vector3(0.006, 0.020, 0.026), straps)
	_head()


## The Union's heavier outline: high collar, a flared coat and long tails.
func _greatcoat() -> void:
	_block(Vector3(0, 0.050, 0), Vector3(0.038, 0.014, 0.046), suit.darkened(0.12), 0.0, 0.008)
	_block(Vector3(0.021, 0.024, 0), Vector3(0.006, 0.048, 0.010), badge)
	_hang(PELVIS)
	_block(Vector3(0, 0.002, 0), Vector3(0.046, 0.024, 0.064), suit, 0.004, 0.008)
	for side in 2:
		var s := side * 2.0 - 1.0
		_hang(COAT + side)
		_block(Vector3(-0.002, -0.023, s * 0.006), Vector3(0.040, 0.056, 0.037), suit, 0.0, 0.006, Basis(X, s * 0.10))
		_block(Vector3(-0.002, -0.049, s * 0.009), Vector3(0.043, 0.008, 0.040), suit.darkened(0.25), 0.0, 0.006, Basis(X, s * 0.10))


func _head() -> void:
	_hang(HEAD)
	_block(Vector3(0, 0.0, 0), Vector3(0.020, 0.014, 0.020), skin.darkened(0.15))
	if union:
		# A tall ridged hood over a mask with lit eyes.
		_block(Vector3(0.008, 0.013, 0), Vector3(0.040, 0.024, 0.033), vest, 0.0, 0.007)
		_block(Vector3(0.030, 0.004, 0), Vector3(0.015, 0.013, 0.015), GUN_STEEL)
		for s: float in [-1.0, 1.0]:
			_block(Vector3(0.0285, 0.0145, s * 0.0085), Vector3(0.006, 0.010, 0.011), lens(Color("ff9a3c")))
		lathe(Vector3(-0.002, 0.018, 0), [Vector2(0.0310, 0.002), Vector2(0.0300, 0.008), Vector2(0.0285, 0.018), Vector2(0.0245, 0.0275), Vector2(0.015, 0.031)],
			[vest, badge, badge, badge.lightened(0.04)], 8)
		_block(Vector3(-0.004, 0.043, 0), Vector3(0.060, 0.021, 0.009), vest.lightened(0.10), 0.005)
		return
	_block(Vector3(0.002, 0.014, 0), Vector3(0.030, 0.024, 0.029), skin, 0.0, 0.006)
	_block(Vector3(0.0165, 0.018, 0), Vector3(0.006, 0.009, 0.027), Color("20282d", 0.95))
	lathe(Vector3(-0.002, 0.017, 0), [Vector2(0.0295, 0.0), Vector2(0.0305, 0.006), Vector2(0.029, 0.015), Vector2(0.022, 0.0245), Vector2(0.010, 0.029)],
		[badge.darkened(0.28), badge, badge, badge.lightened(0.06)], 10)
	_block(Vector3(0.027, 0.0195, 0), Vector3(0.014, 0.005, 0.034), badge.darkened(0.2))
	for s: float in [-1.0, 1.0]:
		_block(Vector3(-0.003, 0.012, s * 0.0275), Vector3(0.018, 0.016, 0.007), vest)


func _engineer() -> void:
	# Bright work gear on both sides. The Union's is scorched and worn under a coat.
	var overall := YELLOW if not union else Color("d8982a", 0.93)
	var pale := PAPER if not union else Color("cfc3a8", 0.93)
	suit = overall
	_limbs(overall, overall.darkened(0.22))
	_hang(PELVIS)
	_block(Vector3(0, 0.002, 0), Vector3(0.033, 0.027, 0.051), overall.darkened(0.22))
	_block(Vector3(0, 0.0145, 0), Vector3(0.038, 0.009, 0.056), straps.darkened(0.3))
	for s: float in [-1.0, 1.0]:
		_block(Vector3(0.0, 0.003, s * 0.031), Vector3(0.026, 0.024, 0.012), straps)
	_hang(CHEST)
	_block(Vector3(0, 0.024, 0), Vector3(0.038, 0.050, 0.055), overall, 0.0, 0.008)
	# White bib crossed by two dark straps.
	_block(Vector3(0.002, 0.026, 0), Vector3(0.042, 0.034, 0.050), pale, 0.002, 0.008)
	_block(Vector3(0.0, 0.020, 0), Vector3(0.047, 0.006, 0.054), overall.darkened(0.45))
	if union:
		suit = Color("70503c", 0.93)
		_greatcoat()
		_hang(CHEST)
	# The tool pack is as wide as its owner.
	_block(Vector3(-0.034, 0.026, 0), Vector3(0.030, 0.046, 0.050), pale, 0.002, 0.007)
	_block(Vector3(-0.034, 0.051, 0), Vector3(0.033, 0.008, 0.053), overall.darkened(0.1))
	_block(Vector3(-0.0505, 0.022, 0), Vector3(0.006, 0.020, 0.034), straps)
	tube(Vector3(-0.036, 0.050, 0.018), Vector3(-0.036, 0.075, 0.021), 0.0035, ALLOY, 5)
	_block(Vector3(-0.036, 0.077, 0.021), Vector3(0.016, 0.007, 0.007), STEEL)
	tube(Vector3(-0.036, 0.050, -0.016), Vector3(-0.036, 0.070, -0.018), 0.004, Color("b8452c", 0.93), 5)
	_head()


## Field Operators wear cool grey over dark webbing, with a lit visor. Nothing on
## them is yellow, which belongs to the engineers.
func _operative() -> void:
	suit = Color("a9b9ba", 0.93) if not union else Color("8b8f92", 0.93)
	legs = Color("5f7076", 0.93) if not union else Color("4d5054", 0.93)
	vest = Color("27343c", 0.93) if not union else Color("2b2a2e", 0.93)
	straps = Color("3f5660", 0.93) if not union else Color("5a4a48", 0.93)
	_soldier()
	_hang(HEAD)
	_block(Vector3(0.0195, 0.0165, 0), Vector3(0.006, 0.011, 0.030), lens(Color("7fe6ff") if not union else Color("ff9a3c")))


# Equipment --------------------------------------------------------------------

func _equip(trade: int) -> void:
	match trade:
		RIFLE: _rifle()
		LAUNCHER: _launcher()
		WELDER: _torch()
		MECHANIC: _wrench()
		TROLLEY: _trolley()
		OPERATOR: _station()


func _rifle() -> void:
	# Drawn heavy, or it would vanish at the tactical zoom.
	_hang(WEAPON, RIFLE)
	_block(Vector3(0.012, 0.006, 0), Vector3(0.056, 0.016, 0.0105), gun)
	_block(Vector3(-0.030, 0.003, 0), Vector3(0.032, 0.017, 0.0095), straps if union else gun.lightened(0.10))
	_block(Vector3(-0.001, -0.006, 0), Vector3(0.009, 0.016, 0.009), gun)
	_block(Vector3(0.018, -0.009, 0), Vector3(0.012, 0.024, 0.008), gun.lightened(0.16), 0, 0, Basis(Z, 0.2))
	_block(Vector3(0.052, 0.006, 0), Vector3(0.028, 0.013, 0.012), straps if union else gun.lightened(0.14))
	tube(Vector3(0.060, 0.007, 0), Vector3(0.100, 0.007, 0), 0.0036, gun, 6)
	tube(Vector3(0.092, 0.007, 0), Vector3(0.104, 0.007, 0), 0.0052, gun, 6)
	_block(Vector3(0.014, 0.0185, 0), Vector3(0.022, 0.009, 0.009), gun.lightened(0.08))
	if union:
		# A drum magazine and a perforated jacket.
		tube(Vector3(0.018, -0.010, -0.009), Vector3(0.018, -0.010, 0.009), 0.012, gun.lightened(0.12), 9)


func _launcher() -> void:
	# The tube rests on the right shoulder, above and behind the grip.
	_hang(WEAPON, LAUNCHER)
	var tint := Color("d8d2bf", 0.99) if not union else Color("b5a895", 0.99)
	var high := Y * 0.021
	var r := 0.0135 if not union else 0.0165
	tube(high - X * 0.080, high + X * 0.092, r, tint, 9)
	tube(high + X * 0.084, high + X * 0.100, r * 1.22, gun, 9)
	tube(high - X * 0.100, high - X * 0.078, r * 1.55, gun, 9, r * 1.05)
	tube(high - X * 0.055, high - X * 0.040, r * 1.10, badge, 9)
	tube(high + X * 0.050, high + X * 0.065, r * 1.10, badge, 9)
	tube(high + X * 0.1005, high + X * 0.1012, r * 0.95, BLACK, 9)
	_block(Vector3(0, 0.002, 0), Vector3(0.010, 0.024, 0.009), gun)
	_block(Vector3(0.036, 0.002, 0), Vector3(0.010, 0.022, 0.009), gun)
	_block(Vector3(0.020, 0.030, -0.018), Vector3(0.030, 0.018, 0.013), gun.lightened(0.10))
	_block(Vector3(0.0365, 0.031, -0.018), Vector3(0.003, 0.011, 0.009), lens(CYAN if not union else Color("ff9a3c")))
	# Spare rounds on the back tell a gunner from an escort.
	_hang(CHEST, LAUNCHER)
	for s: float in [-1.0, 1.0]:
		tube(Vector3(-0.050, 0.002, s * 0.012), Vector3(-0.050, 0.064, s * 0.012), 0.0085, tint.darkened(0.15), 7)
		tube(Vector3(-0.050, 0.064, s * 0.012), Vector3(-0.050, 0.080, s * 0.012), 0.0085, Color("d2602a", 0.99), 7, 0.002)
	_hang(WARHEAD, LAUNCHER)
	tube(high + X * 0.096, high + X * 0.108, 0.0125, Color("d2602a", 0.99), 9)
	tube(high + X * 0.108, high + X * 0.130, 0.0125, Color("e0702f", 0.99), 9, 0.003)


func _torch() -> void:
	_hang(WEAPON, WELDER)
	tube(Vector3(-0.012, 0, 0), Vector3(0.020, 0, 0), 0.005, Color("b8452c", 0.93), 6)
	tube(Vector3(0.018, 0, 0), Vector3(0.042, 0.004, 0), 0.003, ALLOY, 6)
	# A four-pointed flash at the tip, drawn only while it burns.
	_hang(ARC, WELDER)
	var tip := Vector3(0.046, 0.004, 0)
	_block(tip, Vector3.ONE * 0.016, lens(Color("eaf6ff")), 0, 0, Basis(Vector3(1, 1, 0).normalized(), 0.8))
	for way: Vector3 in [X, Y, Z]:
		tube(tip, tip + way * 0.030, 0.0045, lens(Color("9fd8ff")), 4, 0.0006)
		tube(tip, tip - way * 0.030, 0.0045, lens(Color("9fd8ff")), 4, 0.0006)


func _wrench() -> void:
	_hang(WEAPON, MECHANIC)
	_block(Vector3(0.020, 0, 0), Vector3(0.060, 0.007, 0.006), ALLOY)
	_block(Vector3(0.054, 0.0, 0), Vector3(0.016, 0.019, 0.008), ALLOY.lightened(0.1))
	_hang(CASE, MECHANIC)
	# A tool case hangs from the right hand and stands beside its owner at work.
	_block(Vector3(0, -0.020, 0), Vector3(0.052, 0.030, 0.020), Color("b8452c", 0.99), 0, 0.005)
	_block(Vector3(0, -0.012, 0), Vector3(0.054, 0.005, 0.022), PAPER)
	_block(Vector3(0, -0.001, 0), Vector3(0.022, 0.006, 0.007), gun)


func _trolley() -> void:
	# Gas bottles and a welding set on two wheels, towed by the handle.
	_hang(CART, TROLLEY)
	var at := Vector3(-0.165, AXLE, 0)
	var frame := Color("3b4246", 0.98)
	_block(at + Vector3(0, 0.010, 0), Vector3(0.112, 0.010, 0.074), frame)
	_block(at + Vector3(-0.053, 0.026, 0), Vector3(0.007, 0.036, 0.074), frame)
	_block(at + Vector3(0.026, 0.033, 0), Vector3(0.046, 0.040, 0.060), YELLOW if not union else Color("8d1d17", 0.99), 0.003, 0.006)
	_block(at + Vector3(0.026, 0.054, 0), Vector3(0.050, 0.006, 0.064), PAPER if not union else frame)
	_block(at + Vector3(0.050, 0.034, 0), Vector3(0.004, 0.020, 0.036), frame)
	_block(at + Vector3(0.0525, 0.038, 0.009), Vector3(0.002, 0.006, 0.008), lens(Color("8dffc4") if not union else Color("ff9a3c")))
	for s: float in [-1.0, 1.0]:
		var bottle := Color("e6e2d4", 0.99) if s < 0.0 else Color("c65a2a", 0.99)
		tube(at + Vector3(-0.024, 0.014, s * 0.018), at + Vector3(-0.024, 0.066, s * 0.018), 0.0150, bottle, 9)
		tube(at + Vector3(-0.024, 0.066, s * 0.018), at + Vector3(-0.024, 0.078, s * 0.018), 0.0150, bottle.darkened(0.1), 9, 0.005)
		tube(at + Vector3(-0.024, 0.078, s * 0.018), at + Vector3(-0.024, 0.085, s * 0.018), 0.005, BRASS, 6)
	_block(at + Vector3(-0.024, 0.046, 0), Vector3(0.034, 0.005, 0.070), frame)
	for s: float in [-1.0, 1.0]:
		bar(at + Vector3(0.055, 0.012, s * 0.016), Vector3(-0.032, 0.074, 0.030 + s * 0.006), 0.005, frame)
	bar(Vector3(-0.032, 0.074, 0.016), Vector3(-0.032, 0.074, 0.044), 0.007, gun)
	_hang(WHEEL, TROLLEY)
	for s: float in [-1.0, 1.0]:
		tube(Vector3(0, 0, s * 0.040), Vector3(0, 0, s * 0.052), AXLE, RUBBER, 12)
		tube(Vector3(0, 0, s * 0.040), Vector3(0, 0, s * 0.0535), AXLE * 0.55, PAPER.darkened(0.15), 8)
		for spin in 2:
			_block(Vector3(0, 0, s * 0.054), Vector3(AXLE * 1.3, 0.005, 0.002), frame, 0, 0, Basis(Z, spin * PI / 2))


## A pack as tall as a torso, with a dish folded into a bud on top of it. The shader
## opens the petals around the dish's own axis, which is +Y here, and raises it on
## its pole above the operator's head.
func _station() -> void:
	var shell := Color("e4e6df", 0.99) if not union else Color("d6cebf", 0.99)
	var glow := Color("7fe6ff") if not union else Color("ff8a2e")
	_hang(CHEST, OPERATOR)
	_block(Vector3(-0.050, 0.034, 0), Vector3(0.036, 0.088, 0.058), shell, 0.0, 0.006)
	_block(Vector3(-0.050, 0.026, 0), Vector3(0.038, 0.014, 0.060), badge)
	_block(Vector3(-0.0695, 0.054, 0), Vector3(0.004, 0.020, 0.036), vest)
	for i in 3:
		_block(Vector3(-0.072, 0.054, (i - 1) * 0.011), Vector3(0.003, 0.006, 0.006), lens(glow))
	_block(Vector3(-0.050, 0.080, 0), Vector3(0.026, 0.010, 0.032), vest)
	tube(Vector3(-0.056, 0.068, 0.020), Vector3(-0.064, 0.170, 0.024), 0.0026, gun, 5, 0.0014)
	_block(Vector3(-0.064, 0.171, 0.024), Vector3.ONE * 0.007, lens(BEACON))
	_hang(POLE, OPERATOR)
	tube(Vector3.ZERO, Y, 0.0065, STEEL, 6)
	_hang(DISH, OPERATOR)
	drum(Y * 0.002, 0.013, 0.010, vest, 8)
	const PETALS := 8
	for i in PETALS:
		var out := Basis(Y, i * TAU / PETALS).x
		var side := Basis(Y, i * TAU / PETALS).z
		var last := Vector3(0.012, 0.004, 0.005)
		for next: Vector3 in [Vector3(0.052, 0.014, 0.0205), Vector3(0.094, 0.038, 0.0340)]:
			var low := [out * last.x + Y * last.y - side * last.z, out * last.x + Y * last.y + side * last.z]
			var high := [out * next.x + Y * next.y + side * next.z, out * next.x + Y * next.y - side * next.z]
			var inner := PackedVector3Array([low[0], low[1], high[0], high[1]])
			if (inner[2] - inner[0]).cross(inner[1] - inner[0]).y < 0.0:
				inner.reverse()
			_face(inner, shell)
			var outer := inner.duplicate()
			for k in 4:
				outer[k] -= Y * 0.0025
			outer.reverse()
			_face(outer, shell.darkened(0.06) if last.x > 0.02 else badge)
			last = next
	tube(Y * 0.006, Y * 0.056, 0.0035, gun, 5)
	_hang(FEED, OPERATOR)
	drum(Y * 0.062, 0.0105, 0.017, lens(glow), 7)
	# A handheld screen, out only while they work.
	_hang(WEAPON, OPERATOR)
	_block(Vector3(0.004, 0.0, -0.018), Vector3(0.030, 0.006, 0.046), vest)
	_block(Vector3(0.004, 0.0036, -0.018), Vector3(0.024, 0.003, 0.038), lens(glow))
