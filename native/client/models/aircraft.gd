extends RefCounted
## Everything that flies, by its id: "drone", "jet" and "gunship". Local +X is the
## nose, the wheels stand on y = 0, and lengths are metres.
##
## On the battlefield all aircraft of one kind and side are drawn in one call:
##
##   herd.pen_for(Aircraft.mesh(kind, team, style), false)      casts no shadow
##   stall.poses[0] = Transform3D(Basis(UP, yaw) * Aircraft.lean(kind, speed, turn, height), place)
##   stall.motion = Aircraft.motion(kind, speed, height, armed, health, time)
##
## Cards, galleries and hangars want a node of their own:
##
##   var model := Aircraft.create(kind, team, style)
##   Aircraft.fly(model, speed, turn, height, time)
##   Aircraft.arm(model, share)
##   Aircraft.hurt(model, health)
##
## speed    metres a second over the ground
## turn     radians a second, as rotation.y grows: positive to the left
## height   0 on the pad, 1 at cruising height, as in the unit's record
## share    what is left of its arms, 0 to 1. Bombs go one at a time, rockets too
## health   share of its health. It looks hurt below 0.66 and about to fall below 0.33
## time     seconds of the game's clock. Add something of its own to each aircraft, and
##          their rotors don't all turn as one
##
## Every pose follows from the arguments alone. On its pad nothing moves but one lamp.
const Airframe = preload("res://client/models/airframe.gd")
const UNITS := "res://client/models/units/%s.gd"
const KINDS := ["drone", "jet", "gunship"]
const HURT := 0.66
const FALLING := 0.33
## Turns that a rotor makes while it starts, before the clock takes over. By then it
## is a blur and the change can't be seen.
const START := 7.0

static var _files := {}
static var _meshes := {}
static var _looks := {}


## How one kind flies, read from its file once. Sixty aircraft ask every frame.
class Look:
	var top := 1.0
	var spin := 1.0
	var bank := 0.0
	var turn := 1.0
	var dip := 0.0
	var climb := 0.0
	var grown := 1.0


	func _init(script: GDScript) -> void:
		top = script.TOP
		spin = script.SPIN
		bank = script.BANK
		turn = script.TURN
		dip = script.DIP
		climb = script.CLIMB
		grown = script.GROWN


static func _look(kind: String) -> Look:
	var look: Look = _looks.get(kind)
	if look == null:
		look = Look.new(file(kind))
		_looks[kind] = look
	return look


## A model file of its own, with the numbers that describe how it flies.
static func file(kind: String) -> GDScript:
	if not _files.has(kind):
		_files[kind] = load(UNITS % kind)
	return _files[kind]


## Everything in one mesh: hull, rotors, gear, arms and lights. Far away it draws a
## much simpler shape by itself.
static func mesh(kind: String, team: Color, style := "vale") -> ArrayMesh:
	var key := [kind, team, style]
	if not _meshes.has(key):
		_meshes[key] = file(kind).build(team, style)
	return _meshes[key]


## The four numbers that pose a mesh, in herd.gd's order: travel, recoil and pace.
## airframe.gd says how they are packed.
static func motion(kind: String, speed: float, height: float, share: float, health: float, time: float) -> Color:
	var look := _look(kind)
	var turn := fposmod(time * look.spin if height >= 1.0 else height * height * START, 1.0)
	var fast := minf(absf(speed) / look.top, 1.0) if height > 0.0 else 0.0
	return Color(roundf(fast * Airframe.PACES) + minf(turn, 0.999),
		clampf(share, 0.0, 1.0) + (4.0 if health < FALLING else (2.0 if health < HURT else 0.0)), clampf(height, 0.0, 1.0), 0.0)


## How it lies in the air, in its own frame: into the turn, and nose down or up. It
## also grows on the way up, as something does that comes nearer to the eye. The
## camera has no perspective to do that, and a pad has no room for a larger one.
static func lean(kind: String, speed: float, turn: float, height: float) -> Basis:
	if height <= 0.0:
		return Basis.IDENTITY
	var look := _look(kind)
	var up := smoothstep(0.3, 1.0, height)
	var roll := -look.bank * clampf(turn / look.turn, -1.0, 1.0) * up
	var nose := -look.dip * clampf(speed / look.top, 0.0, 1.0) * up
	var size := look.grown
	if height < 1.0:
		nose += look.climb * sin(PI * height)
		size = lerpf(1.0, size, smoothstep(0.0, 1.0, height))
	# Roll about the nose, then lift the nose.
	var ahead := Vector3(cos(nose), sin(nose), 0.0) * size
	var over := Vector3(-ahead.y, ahead.x, 0.0)
	var side := Vector3(0.0, 0.0, size)
	return Basis(ahead, over * cos(roll) + side * sin(roll), side * cos(roll) - over * sin(roll))


## Places on a model in its own frame, before it leans. lean() * place puts them right:
##   "arms"    where each bomb or rocket leaves, in the order they go
##   "gun"     muzzle under the nose
##   "jets"    nozzles, for heat and smoke
##   "tips"    wing tips, for trails
##   "smoke"   where a hurt one burns
static func points(kind: String, name: String) -> Array:
	return file(kind).POINTS.get(name, [])


# Nodes ------------------------------------------------------------------------------

static func create(kind: String, team: Color, style := "vale") -> Node3D:
	var model := Node3D.new()
	model.name = kind.capitalize()
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = mesh(kind, team, style)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(body)
	model.set_meta(&"kind", kind)
	# Speed, turn, height, time, arms, health.
	model.set_meta(&"flight", [0.0, 0.0, 0.0, 0.0, 1.0, 1.0])
	_pose(model)
	return model


static func fly(model: Node3D, speed: float, turn: float, height: float, time: float) -> void:
	var flight: Array = model.get_meta(&"flight")
	flight[0] = speed
	flight[1] = turn
	flight[2] = height
	flight[3] = time
	_pose(model)


static func arm(model: Node3D, share: float) -> void:
	model.get_meta(&"flight")[4] = share
	_pose(model)


static func hurt(model: Node3D, health: float) -> void:
	model.get_meta(&"flight")[5] = health
	_pose(model)


static func _pose(model: Node3D) -> void:
	var kind: String = model.get_meta(&"kind")
	var flight: Array = model.get_meta(&"flight")
	var now := motion(kind, flight[0], flight[2], flight[4], flight[5], flight[3])
	var body: MeshInstance3D = model.get_node(^"Body")
	body.basis = lean(kind, flight[0], flight[1], flight[2])
	body.set_instance_shader_parameter(&"travel", now.r)
	body.set_instance_shader_parameter(&"recoil", now.g)
	body.set_instance_shader_parameter(&"pace", now.b)
	body.set_instance_shader_parameter(&"clock", flight[3])


## What library.gd calls. Anything the state leaves out is as on a card: in the air
## at half its speed, armed and sound.
static func animate(model: Node3D, state: Dictionary, time: float) -> void:
	var flight: Array = model.get_meta(&"flight")
	flight[0] = state.get("speed", 0.0)
	flight[1] = state.get("turn", 0.0)
	flight[2] = state.get("height", 1.0)
	flight[3] = time
	flight[4] = state.get("arms", 1.0)
	flight[5] = state.get("health", 1.0)
	_pose(model)


## What is left of one on the ground, for wreck.gd: a burnt hull called "Body", and a
## "Turret" that is torn off and thrown, a wing or a rotor. An ordinary model, so it
## chars and smokes like any vehicle.
static func wreck(kind: String, team: Color, style := "vale") -> Node3D:
	var key := [kind, team, style, "wreck"]
	if not _meshes.has(key):
		_meshes[key] = file(kind).ruin(team, style)
	var parts: Array = _meshes[key]
	var model := Node3D.new()
	model.name = "Wreck"
	for i in parts.size():
		var part := MeshInstance3D.new()
		part.name = ["Body", "Turret"][i]
		part.mesh = parts[i].mesh
		part.transform = parts[i].at
		model.add_child(part)
	return model


## Poses a model for its card in the sidebar and turns it to the light.
static func portrait(model: Node3D) -> void:
	var look := file(model.get_meta(&"kind"))
	model.rotation.y = look.CARD
	fly(model, look.TOP * 0.55, 0.0, 1.0, 0.13)
