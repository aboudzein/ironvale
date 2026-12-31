extends RefCounted
## All positions are in logical viewport pixels or native world coordinates.
const Terrain = preload("res://game/terrain.gd")
const TOP := 80.0
const FOOT := 216.0
var size := Vector2(1600, 900)
var center: Vector2 = Terrain.START[0]
var zoom := 0.96
var _velocity := Vector2.ZERO
var _target_zoom := zoom
var _pivot := Vector2.ZERO
var _aim := Vector2(-1, -1)

func anchor() -> Vector2:
	return Vector2(size.x / 2.0, (size.y + TOP - FOOT) / 2.0)

func scale_min() -> float:
	return maxf(size.x / Terrain.WORLD.x, size.y / Terrain.WORLD.y)

func to_world(point: Vector2) -> Vector2:
	return center + (point - anchor()) / zoom

func to_screen(point: Vector2) -> Vector2:
	return anchor() + (point - center) * zoom

func _bounded(point: Vector2) -> Vector2:
	var low := anchor() / zoom
	return point.clamp(low, (Terrain.WORLD - (size - anchor()) / zoom).max(low))

func focus(point: Vector2) -> void:
	_velocity = Vector2.ZERO
	_aim = point
	_pivot = anchor()
	# Avoid hiding a destination under the command deck when zoomed out.
	var needed := (FOOT + 36.0) / maxf(Terrain.WORLD.y - point.y, 1.0)
	_target_zoom = maxf(_target_zoom, minf(1.2, needed))

func home() -> void:
	_target_zoom = maxf(0.96, scale_min())
	focus(Terrain.START[0])

func zoom_by(factor: float, at: Vector2) -> void:
	_aim = Vector2(-1, -1)
	_pivot = at
	_velocity = Vector2.ZERO
	_target_zoom = clampf(_target_zoom * factor, scale_min(), maxf(2.15, scale_min()))

func drag(delta: Vector2) -> void:
	_aim = Vector2(-1, -1)
	_target_zoom = zoom
	_velocity = Vector2.ZERO
	center = _bounded(center - delta / zoom)

func release(velocity: Vector2) -> void:
	_velocity = -velocity.limit_length(1900.0)

func advance(dt: float, viewport: Vector2, direction: Vector2) -> void:
	size = viewport
	var before := to_world(_pivot)
	_target_zoom = maxf(_target_zoom, scale_min())
	zoom = maxf(scale_min(), lerpf(zoom, _target_zoom, 1.0 - exp(-17.0 * dt)))
	center += before - to_world(_pivot)
	if direction != Vector2.ZERO:
		_aim = Vector2(-1, -1)
	if _aim.x >= 0:
		var goal := _bounded(_aim)
		center = center.lerp(goal, 1.0 - exp(-14.0 * dt))
		if center.distance_to(goal) < 0.1 and absf(_target_zoom - zoom) < 0.0001:
			center = goal
			_aim = Vector2(-1, -1)
	else:
		var rate := 10.0 if direction == Vector2.ZERO else 15.0
		var blend := 1.0 - exp(-rate * dt)
		var target := direction.limit_length() * 1050.0
		center += (target * dt + (_velocity - target) * blend / rate) / zoom
		_velocity = _velocity.lerp(target, blend)
		if _velocity.length() < 0.1:
			_velocity = Vector2.ZERO
	center = _bounded(center)
