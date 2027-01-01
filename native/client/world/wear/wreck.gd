extends Node3D
## A vehicle dies: a flash, its turret or cab thrown clear, then a black hull that
## burns for 12 seconds and sinks. The game forgets a unit when it is lost, so a
## wreck belongs to the picture alone and a loaded game starts without it.
##
##   setup(air, model, radius, rust, clock, seed)   the wreck owns the model
##   present(clock) -> bool                         false when there is nothing left
##   release()
const Air = preload("air.gd")
const Coat = preload("res://client/models/coat.gd")
const Ruin = preload("ruin.gd")
const BURNS := 12.0
const SINKS := 3.0
const PULL := 3.4
var _air: Air
var _model: Node3D
var _coat: Coat
var _mark: Ruin.Twin
var _turret: Node3D
var _rest: Transform3D
var _fire: Array[Dictionary] = []
var _at := 0.0
var _foot := 0.0
var _seed := 0.0
var _flight := 0.0


func setup(air: Air, model: Node3D, radius: float, rust: bool, clock: float, seed: int) -> void:
	name = "Wreck"
	_air = air
	_model = model
	_at = clock
	_foot = model.position.y
	_seed = float(seed % 89)
	_coat = Coat.new(model, 1.3, rust, 7.5, true)
	_coat.strip(true)
	# The hull already covers the ground its tracks could shade.
	var gear := model.get_node_or_null("Gear") as GeometryInstance3D
	if gear:
		gear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var at := model.position
	var size := clampf(radius * 2.0, 0.6, 1.15)
	_mark = Ruin.scorch(Vector2.ONE * size * 1.25)
	_mark.position += Vector3(at.x, 0, at.z)
	add_child(_mark)
	_turret = model.get_node_or_null("Turret") as Node3D
	if _turret:
		_rest = _turret.transform
		_flight = 0.95 + 0.25 * sin(_seed)
	var core := at + Vector3(0, 0.22, 0)
	air.burst("flash", core, clock, size * 1.15, _seed)
	air.burst("ball", core, clock, size * 0.85, _seed + 1.0)
	air.burst("sparks", core, clock, size, _seed + 2.0)
	air.burst("puff", at + Vector3(0, 0.04, 0), clock + 0.05, size * 1.6, _seed + 3.0)
	air.throw(core, clock, 9, 0.62, Color("3f3b39"), _seed, 0.085, BURNS)
	for kind: String in ["soot", "flame", "glow"]:
		var source := air.plume(kind, at + Vector3(0, 0.26 if kind == "soot" else 0.20, 0), clock + 0.1, 1.0, size * (1.05 if kind == "flame" else 0.78))
		air.lasts(source, clock + BURNS - (0.0 if kind == "soot" else 2.5))
		_fire.append(source)


func present(clock: float) -> bool:
	var age := clock - _at
	if age >= BURNS + SINKS:
		return false
	_coat.wear(minf(1.0, 0.5 + age * 2.0), 0.0, 1.0, snappedf(1.0 - smoothstep(2.0, BURNS, age), 0.05))
	var sunk := smoothstep(BURNS - 0.5, BURNS + SINKS, age)
	_model.position.y = _foot - sunk * 0.42 + 0.10 * maxf(0.0, sin(minf(age / 0.34, 1.0) * PI))
	_mark.tell(Color(smoothstep(0.0, 0.4, age) * (1.0 - sunk) * 0.9, 0, 0))
	if _turret:
		_toss(age)
	return true


# Up off its ring, over once, and down beside the tracks.
func _toss(age: float) -> void:
	var u := clampf(age / _flight, 0.0, 1.0)
	var way := Vector3(cos(_seed * 2.3), 0, sin(_seed * 2.3)) * 0.46
	var land := 0.10 - _rest.origin.y
	var rise := land * u + 0.5 * PULL * _flight * _flight * u * (1.0 - u)
	var spin := Basis(Vector3(sin(_seed), 0.15, cos(_seed)).normalized(), u * (TAU + 0.42))
	_turret.transform = Transform3D(spin * _rest.basis, _rest.origin + way * u + Vector3.UP * rise)


func release() -> void:
	for source in _fire:
		_air.drop(source)
	_fire.clear()
