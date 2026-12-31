extends RefCounted
## One orthographic projection for the camera, orders, terrain overlays and radar.
const Terrain = preload("res://game/terrain.gd")
const SIDEBAR := 316.0
const DEFAULT_ZOOM := 0.97
const UNITS := 100.0
var size := Vector2(1600, 900)
var headquarters: Vector2 = Terrain.START[0]
var center: Vector2 = Terrain.START[0]
var zoom := DEFAULT_ZOOM
var yaw := 0.0
var _target_yaw := 0.0
var _velocity := Vector2.ZERO
var _target_zoom := zoom
var _pivot := Vector2.ZERO
var _aim := Vector2(-1, -1)


func field_rect() -> Rect2:
	return Rect2(0, 0, size.x - SIDEBAR, size.y)


func anchor() -> Vector2:
	return field_rect().get_center()


func scale_min() -> float:
	var ratio := field_rect().size / Terrain.WORLD
	return minf(ratio.x, ratio.y)


static func ground(point: Vector2, height := 0.0) -> Vector3:
	return Vector3(point.x / UNITS, height, point.y / (UNITS * Terrain.ASPECT))


func _delta(offset: Vector2) -> Vector2:
	return (offset * Terrain.GROUND).rotated(-yaw) / Terrain.GROUND / zoom


func to_world(point: Vector2) -> Vector2:
	return center + _delta(point - anchor())


func to_screen(point: Vector2, height := 0.0) -> Vector2:
	var ground_delta := ((point - center) * Terrain.GROUND).rotated(yaw)
	var elevation := height * UNITS * sqrt(1.0 - Terrain.ASPECT * Terrain.ASPECT)
	return anchor() + (ground_delta / Terrain.GROUND - Vector2(0, elevation)) * zoom


func apply_to(lens: Camera3D) -> void:
	lens.size = size.y / (UNITS * zoom)
	var depth := clampf(lens.size * 0.5 + 5, 12, 39)
	lens.near = 48.0 - depth
	lens.far = 48.0 + depth
	# The sidebar occludes the right of the physical viewport. Center on playable pixels.
	var focus_at := ground(to_world(size / 2.0))
	var axes := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -asin(Terrain.ASPECT))
	lens.transform = Transform3D(axes, focus_at + axes.z * 48.0)


func _bounded(point: Vector2) -> Vector2:
	# Clamp the screen-aligned map view at the four cardinal angles. At oblique
	# angles leave room for the corners to pass over the coastal backdrop.
	var mid := Terrain.WORLD / 2
	var extents := anchor() * Terrain.GROUND / zoom
	var c := absf(cos(yaw))
	var s := absf(sin(yaw))
	var low := Vector2(maxf(c * extents.x, s * extents.y), maxf(s * extents.x, c * extents.y))
	low = mid.min(low / Terrain.GROUND)
	return point.clamp(low, Terrain.WORLD - low)


func focus(point: Vector2) -> void:
	_velocity = Vector2.ZERO
	_aim = point.clamp(Vector2.ZERO, Terrain.WORLD)
	_pivot = anchor()


func home() -> void:
	_target_zoom = maxf(DEFAULT_ZOOM, scale_min())
	_target_yaw = 0.0
	focus(headquarters)


func orbit(step: int) -> void:
	_target_yaw = wrapf(_target_yaw + step * PI / 4.0, -PI, PI)
	_velocity = Vector2.ZERO
	_pivot = anchor()


func zoom_by(factor: float, at: Vector2) -> void:
	_aim = Vector2(-1, -1)
	_pivot = at
	_velocity = Vector2.ZERO
	_target_zoom = clampf(_target_zoom * factor, scale_min(), maxf(2.65, scale_min()))


func drag(delta: Vector2) -> void:
	_aim = Vector2(-1, -1)
	_target_zoom = zoom
	_velocity = Vector2.ZERO
	center = _bounded(center - _delta(delta))


func release(velocity: Vector2) -> void:
	_velocity = -velocity.limit_length(1900.0)


func advance(dt: float, viewport: Vector2, direction: Vector2) -> void:
	size = viewport
	var before := to_world(_pivot)
	_target_zoom = maxf(_target_zoom, scale_min())
	zoom = maxf(scale_min(), lerpf(zoom, _target_zoom, 1.0 - exp(-17.0 * dt)))
	yaw = lerp_angle(yaw, _target_yaw, 1.0 - exp(-14 * dt))
	if absf(angle_difference(yaw, _target_yaw)) < 0.0001:
		yaw = _target_yaw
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
		center += _delta(target * dt + (_velocity - target) * blend / rate)
		_velocity = _velocity.lerp(target, blend)
		if _velocity.length() < 0.1:
			_velocity = Vector2.ZERO
	center = _bounded(center)
