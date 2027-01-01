extends RefCounted
## Everything that sails, by its id: "boat", "lander", "submarine" and "frigate".
## Local +X is the bow, y = 0 is the water, and lengths are metres.
##
## On the battlefield all ships of one kind and side are drawn in one call:
##
##   herd.pen_for(Ships.mesh(kind, team, style), false)         casts no shadow
##   stall.poses[0] = Transform3D(Basis(UP, yaw), place) * Ships.lie(kind, speed, turn, health, sunk, swell, time)
##   stall.motion = Ships.motion(kind, aim, tool, kick, risen, hold, health)
##
## Cards, galleries and the slip want a node of their own:
##
##   var model := Ships.create(kind, team, style)
##   Ships.pose(model, {"speed": 1.2, "open": 1.0, "carry": ["rifle", "tank"]}, time)
##
## speed    metres a second over the water
## turn     radians a second, as rotation.y grows: positive to the left
## health   share of its health. It looks hurt below 0.66, and below 0.33 it also lists
## sunk     0 afloat, 1 gone. It goes down by the stern
## swell    0 in a harbor, on the slip and under water, 1 on the open sea
## time     seconds of the game's clock. Add something of its own to each ship, and they
##          don't all roll as one
## aim      where its guns look from the bow, in radians like rotation.y
## tool     0 to 1. A Landing Craft lets its ramp down, a Frigate raises its tubes
## kick     1 at the shot, back to 0 in about a fifth of a second. Patrol Boat only
## risen    0 under water, 0.5 with its tower out, 1 on the surface. Submarine only. One
##          that is lost comes up first: let it reach 1 in the first tenth of `sunk`
## hold     who stands in a Landing Craft, from hold(). 0 for any other ship
##
## Every pose follows from the arguments alone. The water has to be drawn before ships
## and hide what is below it, as the lakes do.
const Forge = preload("res://client/models/forge.gd")
const UNITS := "res://client/models/units/%s.gd"
const KINDS := ["boat", "lander", "submarine", "frigate"]
const PLACES := 4
const HURT := 0.66
const SINKING := 0.33
## Who takes the place of a few soldiers in the hold. Everything else is a vehicle.
const SOLDIERS := ["rifle", "rocket", "engineer", "operator"]
## How steeply one goes down.
const PLUNGE := 0.80

static var _files := {}
static var _meshes := {}
static var _looks := {}


## How one kind lies in the water, read from its file once. Forty ships ask every frame.
class Look:
	var top := 1.0
	var turn := 1.0
	var heel := 0.0
	var lift := 0.0
	var sway := 0.0
	var long := 1.0
	var tall := 0.3
	var dives := false


	func _init(script: GDScript) -> void:
		top = script.TOP
		turn = script.TURN
		heel = script.HEEL
		lift = script.LIFT
		sway = script.SWAY
		long = script.LENGTH
		tall = script.TALL
		dives = script.get_script_constant_map().has("DRAUGHT")


static func _look(kind: String) -> Look:
	var look: Look = _looks.get(kind)
	if look == null:
		look = Look.new(file(kind))
		_looks[kind] = look
	return look


## A model file of its own, with its LENGTH and BEAM and how it lies in the water.
static func file(kind: String) -> GDScript:
	if not _files.has(kind):
		_files[kind] = load(UNITS % kind)
	return _files[kind]


## Everything in one mesh: hull, guns, ramp, tubes, radar and whoever is on board. Far
## away it draws a much simpler shape by itself.
static func mesh(kind: String, team: Color, style := "vale") -> ArrayMesh:
	var key := [kind, team, style]
	if not _meshes.has(key):
		_meshes[key] = file(kind).build(team, style)
	return _meshes[key]


## The numbers that pose a mesh, in herd.gd's order: travel, recoil and pace. hull.gd
## says how they are packed.
static func motion(kind: String, aim: float, tool: float, kick: float, risen: float, hold: int, health: float) -> Color:
	return Color(hold + minf(fposmod(aim / TAU, 1.0), 0.999),
		clampf(tool, 0.0, 1.0) + (4.0 if health < SINKING else (2.0 if health < HURT else 0.0)),
		clampf(risen if _look(kind).dives else kick, 0.0, 1.0), 0.0)


## One number for up to four units on board, by their ids, in the order they stand.
static func hold(kinds: Array) -> int:
	var sum := 0
	for i in mini(kinds.size(), PLACES):
		sum += (1 if kinds[i] in SOLDIERS else 2) * roundi(pow(3.0, i))
	return sum


## How it lies in the water, from where it would float upright: rolling in the swell,
## leaning in a turn, its bow up at speed, down by the stern when it sinks.
static func lie(kind: String, speed: float, turn: float, health: float, sunk: float, swell: float, time: float) -> Transform3D:
	var look := _look(kind)
	var fast := clampf(speed / look.top, 0.0, 1.0)
	var roll := look.heel * clampf(turn / look.turn, -1.0, 1.0) * fast
	var nose := look.lift * fast
	var drop := 0.0
	if swell > 0.0:
		var sway := look.sway * swell
		roll += sway * (sin(time * 1.1) + 0.5 * sin(time * 1.73 + 1.0))
		nose += sway * 0.35 * sin(time * 0.9 + 0.6)
		drop = -0.005 * swell * sin(time * 1.3)
	# A submarine keeps its trim, or its shape under water would cut through the surface.
	if health < SINKING and not look.dives:
		roll += 0.09
		nose += 0.025
		drop += 0.014
	if sunk > 0.0:
		var steep := smoothstep(0.0, 0.60, sunk) * PLUNGE
		nose += steep
		roll += 0.30 * sunk
		# First the stern goes under, then the bow stands for a moment and slides after it.
		drop += pow(smoothstep(0.20, 1.0, sunk), 1.7) * (look.long * 0.5 * sin(PLUNGE + 0.05) + look.tall)
	if roll == 0.0 and nose == 0.0 and drop == 0.0:
		return Transform3D.IDENTITY
	# Roll about the bow, then lift the bow.
	var ahead := Vector3(cos(nose), sin(nose), 0.0)
	var over := Vector3(-ahead.y, ahead.x, 0.0)
	return Transform3D(Basis(ahead, over * cos(roll) + Vector3.BACK * sin(roll), Vector3.BACK * cos(roll) - over * sin(roll)), Vector3(0.0, -drop, 0.0))


## Places on a model in its own frame. lie() * place puts them right:
##   "gun"     where shells, missiles and torpedoes leave, in turn. Those of a gun or
##             a rack turn with it, see muzzle()
##   "bow"     both sides of the cutwater, for the wave
##   "stern"   where the wake begins
##   "smoke"   where a hurt one burns, the first place first
##   "hold"    where each unit on board stands
##   "ramp"    the foot of the ramp when it is down
static func points(kind: String, name: String) -> Array:
	return file(kind).POINTS.get(name, [])


## The mouth number `shot` of its guns, turned the way they look and, for tubes, raised
## as far as `tool` says.
static func muzzle(kind: String, aim: float, tool: float, shot: int) -> Vector3:
	var mouths := points(kind, "gun")
	if mouths.is_empty():
		return Vector3.ZERO
	return file(kind).mouth(mouths[shot % mouths.size()], aim, tool)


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
	pose(model, {}, 0.0)
	return model


## Whatever the state leaves out is as at the quay: afloat, sound, still and empty.
## `carry` lists the ids of those on board. `built`, 0 to 1, grows a hull on the slip
## from its stern to its bow.
static func pose(model: Node3D, state: Dictionary, time: float) -> void:
	var kind: String = model.get_meta(&"kind")
	var health: float = state.get("health", 1.0)
	var sunk: float = state.get("sunk", 0.0)
	var risen := maxf(state.get("risen", 1.0), minf(sunk * 10.0, 1.0))
	var now := motion(kind, state.get("aim", 0.0), state.get("open", 0.0), state.get("kick", 0.0), risen, hold(state.get("carry", [])), health)
	if state.get("built", 1.0) < 1.0:
		now.r = 100.0 + 100.0 * state.built
	var body: MeshInstance3D = model.get_node(^"Body")
	body.transform = lie(kind, state.get("speed", 0.0), state.get("turn", 0.0), health, sunk, state.get("swell", 0.0), time)
	body.set_instance_shader_parameter(&"travel", now.r)
	body.set_instance_shader_parameter(&"recoil", now.g)
	body.set_instance_shader_parameter(&"pace", now.b)
	body.set_instance_shader_parameter(&"clock", time)


## Poses a model for its card in the sidebar and turns it to the light.
static func portrait(model: Node3D) -> void:
	var look := file(model.get_meta(&"kind"))
	model.rotation.y = look.CARD
	pose(model, look.SHOWN, 0.4)
