extends Node3D
## A building going up, or an upgrade rising over the building it replaces.
##
## Everything is a pose of `work`, 0 to 1, so a site that is paused, waiting for
## a crew or loaded halfway simply stands there half built. Only the welders'
## flicker uses the clock, and only while work is being done.
##
##   0.00 foundation   stakes and string, formwork, then a poured slab
##   0.16 frame        steel under the future roof, and the shape in bare girders
##   0.42 panels       a tower crane hangs primed panels from the ground up
##   0.86 finishing    scaffolding comes down and the colours go on, last the flag
##
## An upgrade keeps the old building standing and replaces it from the ground up
## in the same rhythm. Walls and gates get stakes, girders and panels without the
## crane, scaffolding or stores, which is one extra mesh for each section.
##
##   setup(air, seen, model, old, rust, light, seed)
##   show_work(work, busy, clock)
##   release(clock)
const Air = preload("air.gd")
const Kit = preload("kit.gd")
const Coat = preload("res://client/models/coat.gd")
const FRAME := 0.16
const PANELS := 0.42
const FINISH := 0.86
var clad := 0.0
var _air: Air
var _seen: Dictionary
var _coat: Coat
var _before: Coat
var _props := {}
var _steel: Coat
var _rig: Coat
var _light := false
var _rust := false
var _half := Vector2.ONE
# The land it is built on, which is the whole plot or less, and where that lies. Earth,
# slab and stores lie there, and nowhere if there is none.
var _land := Vector2.ONE
var _yard: Node3D
var _mast := 0.0
var _reach := 1.0
var _trips := 4.0
var _welds: Array[Dictionary] = []
var _seed := 0
var _work := -1.0


func setup(air: Air, seen: Dictionary, coat: Coat, before: Coat, rust: bool, light: bool, seed: int) -> void:
	name = "Site"
	_air = air
	_seen = seen
	_coat = coat
	_before = before
	_rust = rust
	_light = light
	_seed = seed
	# Round up, so neighbours of nearly the same size share their meshes.
	_half = Vector2(ceilf(seen.half.x * 20.0) / 20.0, ceilf(seen.half.y * 20.0) / 20.0)
	if light:
		_prop("stakes", "trench", [_half])
		return
	_land = _half
	_yard = Node3D.new()
	_yard.name = "Yard"
	add_child(_yard)
	var whole: Rect2 = Rect2(-seen.half, seen.half * 2.0)
	if seen.plot != whole:
		_land = Vector2(ceilf(seen.plot.size.x * 10.0), ceilf(seen.plot.size.y * 10.0)) / 20.0
		_yard.position = Vector3(seen.plot.get_center().x, 0, seen.plot.get_center().y)
		_yard.visible = seen.plot.has_area()
	_mast = ceilf((seen.top + 0.42) * 10.0) / 10.0
	# The jib reaches the panel stack in front from the far corner.
	_reach = snappedf(Vector2(_half.x * 1.14, _half.y * 2.0 + 0.19).length() + 0.06, 0.1)
	# About one trip of the crane every four seconds on a single crew.
	_trips = maxf(3.0, roundf(8.5 * pow(_half.length(), 2.5)))
	if not before:
		_lay("stakes", "stakes", [_land + Vector2(0.05, 0.05)])
		_lay("earth", "earth", [_land])
		_lay("formwork", "formwork", [_land * 0.96])
		_lay("slab", "slab", [_land * 0.95])
		# An open yard has nothing tall enough for columns.
		if seen.roofs.any(func(tall: float) -> bool: return tall >= Kit.STOREY):
			_steel = _works("frame", [seen.half * 0.86, seen.across, seen.deep, seen.roofs])
	_rig = _works("scaffold", [_half, ceilf(seen.top * 5.0) / 5.0])
	_prop("mast", "crane_mast", [_mast]).position = Vector3(-_half.x - 0.02, 0, -_half.y - 0.02)
	_prop("jib", "crane_jib", [_reach]).position = _props.mast.position + Vector3.UP * _mast
	_prop("cable", "cable", [])
	_prop("load", "load_panel", [])
	var front := _land.y + 0.17
	for i in 2:
		_lay("girders%d" % i, "girders", [5 - i * 3]).position = Vector3(-_land.x * 0.50, 0, front)
		_lay("panels%d" % i, "panels", [7 - i * 4]).position = Vector3(_land.x * 0.12, 0, front + 0.01)
	_lay("stores", "stores", []).position = Vector3(_land.x * 0.68, 0, front)


func _prop(label: String, method: String, args: Array) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label.capitalize()
	node.mesh = Kit.piece(method, _rust, args)
	add_child(node)
	_props[label] = node
	return node


## Something that needs ground under it.
func _lay(label: String, method: String, args: Array) -> MeshInstance3D:
	var node := _prop(label, method, args)
	node.reparent(_yard, false)
	return node


func _works(method: String, args: Array) -> Coat:
	var holder := Node3D.new()
	holder.name = method.capitalize() + "Rig"
	add_child(holder)
	_prop(method, method, args).reparent(holder, false)
	return Coat.new(holder, 1.3, _rust)


static func _span(work: float, from: float, to: float) -> float:
	return clampf((work - from) / (to - from), 0.0, 1.0)


## How high panels, steel and colour have come: clad, frame, paint.
static func reach(work: float, roof: float, light: bool) -> Vector3:
	var top := roof + 0.04
	if light:
		return Vector3(lerpf(-0.10, top + 0.1, _span(work, 0.34, 0.88)), lerpf(-0.02, top, _span(work, 0.10, 0.48)),
			lerpf(-0.06, top + 0.06, _span(work, 0.88, 0.99)))
	# The plinth is cast before the first column stands on it.
	var clad_at := lerpf(-0.10, lerpf(0.10, top + 0.10, _span(work, PANELS, FINISH)), _span(work, 0.11, FRAME))
	return Vector3(clad_at, lerpf(0.0, top, _span(work, FRAME, 0.50)), lerpf(-0.06, top + 0.06, _span(work, FINISH, 0.985)))


func show_work(work: float, busy: bool, clock: float) -> void:
	if work == _work and busy != _welds.is_empty():
		return
	_work = work
	var top: float = _seen.top + 0.04
	var now := reach(work, _seen.top, _light)
	clad = now.x
	_coat.rise(now.x, now.y, now.z)
	_coat.strip(work < 0.97)
	if _before:
		_before.rise(clad, top, Coat.WHOLE, Coat.OLD)
		_before.strip(work > PANELS)
	if _light:
		_props.stakes.visible = work < 0.90
	else:
		_building(work, top, now.y)
	_weld(busy and work > FRAME and work < 0.88, clock)


func _building(work: float, top: float, frame: float) -> void:
	if not _before:
		_props.stakes.visible = work < 0.30
		_props.earth.visible = work < FRAME + 0.02
		_props.formwork.visible = work > 0.03 and work < FRAME
		# Concrete runs in from the far side.
		var pour := _span(work, 0.065, 0.135)
		_props.slab.visible = pour > 0.0 and work < FRAME + 0.02
		_props.slab.scale.z = maxf(0.01, pour)
		_props.slab.position.z = -_land.y * 0.95 * (1.0 - pour)
		if _steel:
			_steel.rise(clad - 0.12, frame * 1.02, Coat.WHOLE, Coat.WORKS)
			_props.frame.visible = work > FRAME and work < FINISH
	# Scaffolding climbs with the panels and is struck from the top down.
	var climb := minf(clad + 0.34, top + 0.16) * _span(work, 0.30, PANELS)
	climb = lerpf(climb, 0.0, _span(work, FINISH + 0.02, 0.97))
	if _before:
		climb = lerpf(0.0, top + 0.16, _span(work, 0.04, 0.30)) * (1.0 - _span(work, FINISH + 0.02, 0.97))
	_rig.rise(-0.1, climb, Coat.WHOLE, Coat.WORKS)
	_props.scaffold.visible = climb > 0.02
	_props.girders0.visible = work > 0.06 and work < 0.28
	_props.girders1.visible = work >= 0.28 and work < 0.44
	_props.panels0.visible = work > 0.20 and work < 0.62
	_props.panels1.visible = work >= 0.62 and work < 0.82
	_props.stores.visible = work > 0.04 and work < 0.95
	_crane(work)


## The crane's whole routine is a pose of the work done. Each trip takes a panel
## from the stack, swings it over the plot, sets it down and comes back empty.
func _crane(work: float) -> void:
	var raised := _span(work, 0.17, 0.24) * (1.0 - _span(work, 0.88, 0.93))
	for label: String in ["mast", "jib", "cable", "load"]:
		_props[label].visible = raised > 0.0
	if raised <= 0.0:
		return
	_props.mast.scale.y = raised
	var trip := work * _trips
	var turn := floorf(trip)
	var u := trip - turn
	var hub: Vector3 = _props.mast.position + Vector3.UP * _mast * raised
	var stack := _yard.position + Vector3(_land.x * 0.12, 0.12, _land.y + 0.17)
	var place := Vector3(_half.x * (0.72 * sin(turn * 2.4 + _seed)), maxf(clad, 0.16) + 0.12, _half.y * (0.1 + 0.62 * cos(turn * 1.7)))
	var swing := smoothstep(0.16, 0.44, u) - smoothstep(0.66, 0.94, u)
	var from := Vector2(stack.x - hub.x, stack.z - hub.z)
	var to := Vector2(place.x - hub.x, place.z - hub.z)
	var angle := lerp_angle(from.angle(), to.angle(), swing)
	var out := lerpf(from.length(), to.length(), swing)
	var deep := lerpf(stack.y, place.y, swing)
	var carry := minf(hub.y - 0.16, _seen.top + 0.30)
	# The hook drops only at either end of the trip.
	var hook := lerpf(carry, deep + 0.25, maxf(1.0 - smoothstep(0.0, 0.16, u), smoothstep(0.44, 0.52, u) * (1.0 - smoothstep(0.56, 0.66, u))))
	hook = lerpf(hook, stack.y + 0.25, smoothstep(0.94, 1.0, u))
	_props.jib.position = hub
	_props.jib.rotation.y = -angle
	var trolley := hub + Vector3(cos(angle) * out, 0.03, sin(angle) * out)
	_props.cable.position = trolley
	_props.cable.scale.y = maxf(0.02, trolley.y - hook)
	_props.load.position = Vector3(trolley.x, hook, trolley.z)
	_props.load.rotation.y = -angle
	_props.load.visible = raised >= 1.0 and u > 0.04 and u < 0.56 and work < FINISH


## Two welders follow the working edge while a crew is on the site.
func _weld(busy: bool, clock: float) -> void:
	if busy == _welds.is_empty():
		if busy:
			for i in 2:
				_welds.append(_air.plume("weld", _seam(i), clock, 1.0, 0.8 if _light else 1.0))
				_welds.append(_air.plume("spray", _seam(i), clock))
		else:
			_lay_down(clock)
	elif busy:
		for i in _welds.size():
			_air.move(_welds[i], _seam(i / 2))


func _seam(i: int) -> Vector3:
	var side := -1.0 if i else 1.0
	# They move a bay at a time, never with every tick.
	var step := floorf(clad / 0.15)
	var spot := Vector3(side * _half.x * 0.96, maxf(0.14, step * 0.15 + 0.10), _half.y * sin(step * 2.1 + i * 1.4) * 0.8)
	if i == 0 and int(step) % 2 == 0:
		spot = Vector3(_half.x * sin(step * 1.3) * 0.7, spot.y, _half.y * 0.98)
	return transform * spot


func _lay_down(clock: float) -> void:
	for source in _welds:
		_air.stop(source, clock)
	_welds.clear()


func release(clock: float) -> void:
	_lay_down(clock)
