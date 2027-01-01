extends RefCounted
## Signs that say what a weapon is for, painted large enough to read from above.
## An aircraft inside a gun sight stands on everything that shoots at aircraft, and
## on nothing else. A tank in profile stands on guns that only reach the ground, and a
## ship on those that hit nothing but ships. A falling missile in the same gun sight stands
## on what meets missiles and bombs. An anchor marks the harbor and a satellite the
## station that looks down from the sky.
##
## Every sign lies in the plane of `on`, whose Y looks out of the paint and whose -Z
## is up. `kit` is the model being built, a building or a vehicle.
##
##   Emblem.aircraft(self, Transform3D(Basis.IDENTITY, roof), 0.07)
##   Emblem.aircraft(self, Emblem.board(self, foot, 0.38, 0.38, accent), 0.16)

## Yellow enough to be left alone by the Union, which paints over anything white.
const CHALK := Color("f0e4b8", 0.93)
const INK := Color("23262c", 0.93)
## Layers of paint, far enough apart not to flicker at the far zoom.
const COAT := 0.0022
const SIDES := 24
## Half a jet seen from above, its nose up. Each piece is convex, in parts of the radius.
const JET: Array[Array] = [
	[Vector2(0.0, 0.76), Vector2(0.085, 0.56), Vector2(0.13, 0.28), Vector2(0.13, -0.46), Vector2(0.07, -0.66), Vector2(0.0, -0.66)],
	[Vector2(0.10, 0.30), Vector2(0.70, -0.16), Vector2(0.70, -0.36), Vector2(0.10, -0.20)],
	[Vector2(0.06, -0.36), Vector2(0.36, -0.58), Vector2(0.36, -0.74), Vector2(0.06, -0.64)],
]
## A whole tank from the side, its gun to the right.
const TANK: Array[Array] = [
	[Vector2(-0.86, -0.10), Vector2(-0.94, -0.26), Vector2(-0.72, -0.56), Vector2(0.60, -0.56), Vector2(0.84, -0.26), Vector2(0.78, -0.10)],
	[Vector2(-0.80, -0.04), Vector2(0.80, -0.04), Vector2(0.62, 0.14), Vector2(-0.76, 0.14)],
	[Vector2(-0.50, 0.14), Vector2(0.26, 0.14), Vector2(0.16, 0.50), Vector2(-0.38, 0.50)],
	[Vector2(0.18, 0.24), Vector2(1.04, 0.30), Vector2(1.04, 0.44), Vector2(0.18, 0.40)],
]


## Half a missile, upright: body, fin and flame.
const ROCKET: Array[Array] = [
	[Vector2(0.0, 1.0), Vector2(0.10, 0.80), Vector2(0.19, 0.50), Vector2(0.19, -0.44), Vector2(0.0, -0.44)],
	[Vector2(0.24, 0.02), Vector2(0.52, -0.36), Vector2(0.52, -0.62), Vector2(0.24, -0.44)],
	[Vector2(0.0, -0.52), Vector2(0.15, -0.52), Vector2(0.20, -0.70), Vector2(0.0, -1.02)],
]
## A warship in profile, its bow to the right: hull, bridge, funnel, mast and gun.
const SHIP: Array[Array] = [
	[Vector2(-0.88, -0.02), Vector2(-0.74, -0.34), Vector2(0.66, -0.34), Vector2(0.98, 0.06)],
	[Vector2(-0.34, -0.03), Vector2(0.28, 0.01), Vector2(0.20, 0.28), Vector2(-0.28, 0.28)],
	[Vector2(-0.14, 0.28), Vector2(0.10, 0.28), Vector2(0.05, 0.46), Vector2(-0.10, 0.46)],
	[Vector2(-0.045, 0.44), Vector2(0.035, 0.44), Vector2(0.025, 0.80), Vector2(-0.035, 0.80)],
	[Vector2(-0.64, -0.03), Vector2(-0.44, -0.03), Vector2(-0.46, 0.18), Vector2(-0.62, 0.18)],
	[Vector2(0.38, 0.00), Vector2(0.60, 0.02), Vector2(0.56, 0.16), Vector2(0.40, 0.16)],
	[Vector2(0.50, 0.08), Vector2(0.88, 0.20), Vector2(0.86, 0.27), Vector2(0.48, 0.16)],
]


static func aircraft(kit, on: Transform3D, r: float) -> void:
	_sight(kit, on, r)
	for piece in JET:
		for s: float in [-1.0, 1.0]:
			_shape(kit, on, r * 0.98, piece.map(func(p: Vector2) -> Vector2: return Vector2(p.x * s, p.y + 0.02)), CHALK, 3 if piece != JET[0] else 4)


## A missile on its way down inside the same gun sight, for what meets missiles and bombs.
static func missile(kit, on: Transform3D, r: float) -> void:
	_sight(kit, on, r)
	var fall := on * Transform3D(Basis(Vector3.UP, PI - 0.62), Vector3.ZERO)
	_shape(kit, fall, r, [Vector2(-0.13, -0.34), Vector2(0.13, -0.34), Vector2(0.13, 0.26), Vector2(0.075, 0.46), Vector2(0.0, 0.62), Vector2(-0.075, 0.46), Vector2(-0.13, 0.26)], CHALK, 3)
	for s: float in [-1.0, 1.0]:
		_shape(kit, fall, r, [Vector2(s * 0.11, -0.10), Vector2(s * 0.33, -0.34), Vector2(s * 0.33, -0.50), Vector2(s * 0.11, -0.36)], CHALK, 3)
		# Its trail, in two streaks.
		_shape(kit, fall, r, [Vector2(s * 0.045, -0.42), Vector2(s * 0.125, -0.42), Vector2(s * 0.105, -0.70), Vector2(s * 0.065, -0.70)], CHALK, 3)


static func tank(kit, on: Transform3D, r: float) -> void:
	for piece in TANK:
		_shape(kit, on, r, piece, CHALK, 2)
	# Wheels show dark in the tracks.
	for i in 5:
		_disc(kit, on.translated_local(Vector3((-0.60 + i * 0.27) * r, 0, 0.35 * r)), r * 0.085, INK, 3)


static func ship(kit, on: Transform3D, r: float) -> void:
	for piece in SHIP:
		_shape(kit, on, r, piece, CHALK, 2)
	# Three waves under the keel.
	for i in 3:
		var x := (i - 1) * 0.56
		for s: float in [-1.0, 1.0]:
			_shape(kit, on, r, [Vector2(x + s * 0.30, -0.42), Vector2(x + s * 0.30, -0.52), Vector2(x, -0.62), Vector2(x, -0.52)], CHALK, 2)


## An anchor, for whatever belongs to the harbor. It has no plate of its own.
static func anchor(kit, on: Transform3D, r: float) -> void:
	_shape(kit, on, r, [Vector2(-0.075, 0.52), Vector2(0.075, 0.52), Vector2(0.085, -0.74), Vector2(-0.085, -0.74)], CHALK, 2)
	_shape(kit, on, r, [Vector2(-0.38, 0.40), Vector2(0.38, 0.40), Vector2(0.38, 0.26), Vector2(-0.38, 0.26)], CHALK, 3)
	for i in 10:
		var a := Vector2.from_angle(i * TAU / 10)
		var b := Vector2.from_angle((i + 1) * TAU / 10)
		_shape(kit, on, r, [a * 0.20 + Vector2(0, 0.70), b * 0.20 + Vector2(0, 0.70), b * 0.09 + Vector2(0, 0.70), a * 0.09 + Vector2(0, 0.70)], CHALK, 2)
	for i in 8:
		var a := Vector2.from_angle(PI * 1.06 + i * PI * 0.11)
		var b := Vector2.from_angle(PI * 1.06 + (i + 1) * PI * 0.11)
		_shape(kit, on, r, [a * 0.78, b * 0.78, b * 0.60, a * 0.60], CHALK, 3)
	for s: float in [-1.0, 1.0]:
		_shape(kit, on, r, [Vector2(s * 0.44, -0.06), Vector2(s * 0.94, -0.24), Vector2(s * 0.74, 0.26)], CHALK, 4)


## A missile standing on its flame, for the one weapon that everybody fears.
static func rocket(kit, on: Transform3D, r: float) -> void:
	for piece in ROCKET:
		for s: float in [-1.0, 1.0]:
			_shape(kit, on, r, piece.map(func(p: Vector2) -> Vector2: return Vector2(p.x * s, p.y)), CHALK, 2)


## Three paths around a heart, for the fire inside a Fusion Reactor.
static func atom(kit, on: Transform3D, r: float) -> void:
	for turn in 3:
		var way := turn * PI / 3.0
		for i in SIDES:
			var ring := []
			for p: Array in [[i, 1.0, 0.36], [i + 1, 1.0, 0.36], [i + 1, 0.86, 0.24], [i, 0.86, 0.24]]:
				var a: float = p[0] * TAU / SIDES
				ring.append(Vector2(cos(a) * p[1], sin(a) * p[2]).rotated(way))
			_shape(kit, on, r, ring, CHALK, 2 + turn)
	_disc(kit, on, r * 0.17, CHALK, 5)


## A house under a dome, for whatever makes a place untouchable.
static func ward(kit, on: Transform3D, r: float) -> void:
	for i in 14:
		var a := Vector2.from_angle(i * PI / 14)
		var b := Vector2.from_angle((i + 1) * PI / 14)
		var low := Vector2(0, -0.46)
		_shape(kit, on, r, [a * 1.12 + low, b * 1.12 + low, b * 0.95 + low, a * 0.95 + low], CHALK, 2)
	_shape(kit, on, r, [Vector2(-1.12, -0.46), Vector2(1.12, -0.46), Vector2(1.12, -0.62), Vector2(-1.12, -0.62)], CHALK, 2)
	_shape(kit, on, r, [Vector2(-0.40, -0.38), Vector2(0.40, -0.38), Vector2(0.40, 0.0), Vector2(-0.40, 0.0)], CHALK, 2)
	_shape(kit, on, r, [Vector2(-0.56, 0.02), Vector2(0.56, 0.02), Vector2(0.0, 0.42)], CHALK, 3)


## A satellite with its wings spread, sending down. Its plate belongs to the model.
static func satellite(kit, on: Transform3D, r: float) -> void:
	# It leans, so that it seems to pass overhead.
	var lean := on * Transform3D(Basis(Vector3.UP, 0.34), Vector3(0.02 * r, 0, -0.30 * r))
	_shape(kit, lean, r, [Vector2(-0.20, -0.30), Vector2(0.20, -0.30), Vector2(0.20, 0.30), Vector2(-0.20, 0.30)], CHALK, 2)
	for s: float in [-1.0, 1.0]:
		_shape(kit, lean, r, [Vector2(s * 0.16, -0.05), Vector2(s * 0.34, -0.05), Vector2(s * 0.34, 0.05), Vector2(s * 0.16, 0.05)], CHALK, 2)
		for i in 2:
			var x := s * (0.31 + i * 0.32)
			_shape(kit, lean, r, [Vector2(x, -0.24), Vector2(x + s * 0.27, -0.24), Vector2(x + s * 0.27, 0.24), Vector2(x, 0.24)], CHALK, 3)
	# Waves below it, each wider than the last.
	for k in 2:
		var far := 0.52 + k * 0.28
		for i in 6:
			var a := Vector2.from_angle(PI * 1.5 + (i - 3) * 0.26)
			var b := Vector2.from_angle(PI * 1.5 + (i - 2) * 0.26)
			var foot := Vector2(0.0, 0.14)
			_shape(kit, on, r, [foot + a * far, foot + b * far, foot + b * (far + 0.13), foot + a * (far + 0.13)], CHALK, 2)


## A plate that leans toward whoever looks at the base, on a low plinth. `foot` is the
## middle of its lower edge, and the sign goes where the returned transform says.
static func board(kit, foot: Vector3, wide: float, high: float, frame: Color, turn := Basis.IDENTITY, lean := 0.76) -> Transform3D:
	var slope := turn * Basis(Vector3.RIGHT, lean)
	var middle := foot + slope * Vector3(0, 0, -high * 0.5)
	kit.box(middle, Vector3(wide, 0.026, high), frame, 0.012, slope)
	kit.box(middle + slope.y * 0.014, Vector3(wide - 0.030, 0.006, high - 0.030), INK, 0.010, slope)
	# Two struts carry it from behind.
	for s: float in [-1.0, 1.0]:
		var top := foot + slope * Vector3(s * wide * 0.34, -0.012, -high * 0.86)
		kit.bar(Vector3(top.x, 0.0, top.z) + turn * Vector3(0, foot.y, -0.01), top, 0.024, INK)
	return Transform3D(slope, middle + slope.y * 0.017)


static func _sight(kit, on: Transform3D, r: float) -> void:
	_disc(kit, on, r * 1.02, INK, 1)
	for i in SIDES:
		var a := Vector2.from_angle(i * TAU / SIDES)
		var b := Vector2.from_angle((i + 1) * TAU / SIDES)
		_shape(kit, on, r, [a, b, b * 0.84, a * 0.84], CHALK, 2)
	# Four marks of the sight reach in from the ring. They stop short of the jet.
	for i in 4:
		var way := Vector2.from_angle((i + 0.5) * PI * 0.5)
		var side := way.orthogonal() * 0.055
		_shape(kit, on, r, [way * 0.86 + side, way * 0.86 - side, way * 0.64 - side, way * 0.64 + side], CHALK, 2)


static func _disc(kit, on: Transform3D, r: float, color: Color, coat: int) -> void:
	var ring := []
	for i in SIDES if r > 0.03 else 10:
		ring.append(Vector2.from_angle(i * TAU / (SIDES if r > 0.03 else 10)))
	_shape(kit, on, r, ring, color, coat)


static func _shape(kit, on: Transform3D, r: float, outline: Array, color: Color, coat: int) -> void:
	var points := PackedVector3Array()
	for p: Vector2 in outline:
		points.append(on * Vector3(p.x * r, coat * COAT, -p.y * r))
	# _face() looks along the normal of (c - a) x (b - a).
	if (points[2] - points[0]).cross(points[1] - points[0]).dot(on.basis.y) < 0.0:
		points.reverse()
	kit._face(points, color)
