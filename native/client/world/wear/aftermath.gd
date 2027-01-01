extends RefCounted
## What still goes on in the ruins of the five strategic buildings, on top of the heap and
## the smoke that every building leaves. Each loses what it was built around:
##
##   reactor       the core keeps glowing blue under steam, and lightning jumps out of it
##   silo          fuel burns out of the shaft like out of a blowtorch
##   interceptor   the rounds that were left go off one after the other
##   bastion       the lens discharges into its broken arms, violet and slower each time
##   satellite     cables spark where the bowls came down
##
##   Aftermath.start(air, kind, place, seen, at, clock, seed) -> Array
##       sources that burn until their `until`. The caller drops them
const Air = preload("air.gd")
const COOKS := 7.0


static func _dice(seed: float, lane: float) -> float:
	return fposmod(sin(seed * 91.7 + lane * 37.3) * 43758.5, 1.0)


static func start(air: Air, kind: String, place: Transform3D, seen: Dictionary, at: float, clock: float, seed: float) -> Array[Dictionary]:
	var lasting: Array[Dictionary] = []
	var heart := place * Vector3(0, 0.22, 0)
	var half: Vector2 = seen.half
	var age := clock - at
	match kind:
		"reactor":
			for i in 9:
				_discharge(air, heart, at + 1.6 + i * i * 0.16 + i * 0.35, clock, seed + i, 0.95 - i * 0.05, "63d6ffff")
			_keep(air, lasting, "glow", heart, at + 1.0, at + 40.0, clock, 1.0, 2.6, "2fb4ff90")
			_keep(air, lasting, "steam", heart, at + 1.0, at + 34.0, clock, 1.0, 2.2)
			_keep(air, lasting, "steam", place * Vector3(half.x * 0.45, 0.15, -half.y * 0.3), at + 1.6, at + 26.0, clock, 0.9, 1.5)
		"silo":
			# The shaft is a chimney, so the flame stands straight up and is narrow.
			_keep(air, lasting, "flame", heart, at + 0.9, at + 22.0, clock, 1.0, 1.7, "", {"speed": 1.25, "spread": 0.06, "life": 0.62})
			_keep(air, lasting, "flame", heart + Vector3(0, 0.1, 0), at + 1.2, at + 14.0, clock, 1.0, 2.3, "", {"speed": 1.5, "spread": 0.05, "life": 0.55})
			_keep(air, lasting, "glow", heart, at + 0.9, at + 24.0, clock, 1.0, 2.4)
			_keep(air, lasting, "soot", heart + Vector3(0, 0.7, 0), at + 1.0, at + 30.0, clock, 1.0, 1.25)
		"interceptor":
			for i in 6:
				var when := at + 1.2 + (i + _dice(seed + i, 1.0) * 0.8) / 6.0 * (COOKS - 1.2)
				if clock > when + 3.0:
					continue
				var spot := place * Vector3(half.x * lerpf(-0.5, 0.5, _dice(seed + i, 2.0)), 0.16, half.y * lerpf(-0.5, 0.5, _dice(seed + i, 3.0)))
				var way := Vector2.from_angle(_dice(seed + i, 4.0) * TAU) * lerpf(0.5, 1.3, _dice(seed + i, 5.0))
				air.burst("flash", spot, when, 0.55, seed + i)
				air.burst("ball", spot, when, 0.40, seed + i, Color.TRANSPARENT, 0.6)
				air.burst("sparks", spot, when, 0.7, seed + i * 3.0)
				# What is left of it flies off and draws its smoke behind it.
				air.cast("trail", spot, when, seed + i * 5.0, {"lean": way, "speed": 1.5, "spread": 0.9, "size": 0.13, "count": 9, "life": 1.7, "tint": "8a8581b0"})
		"bastion":
			for i in 8:
				_discharge(air, heart, at + 1.3 + i * 0.42 + i * i * 0.13, clock, seed + i, 0.80 - i * 0.04, "b49bffff")
			_keep(air, lasting, "glow", heart, at + 1.0, at + 18.0, clock, 1.0, 1.7, "8a6cff80")
		"satellite":
			for i in 2:
				var spot := place * Vector3(half.x * [0.5, -0.45][i], 0.20, half.y * [-0.2, 0.4][i])
				_keep(air, lasting, "spray", spot, at + 1.2 + i * 0.6, at + 9.0 + i * 5.0, clock, 0.8, 1.0)
				if age < 9.0 + i * 5.0:
					_discharge(air, spot, at + 2.0 + i * 2.3, clock, seed + i, 0.35, "9fd4ffff")
	return lasting


static func _keep(air: Air, lasting: Array[Dictionary], kind: String, spot: Vector3, since: float, until: float, clock: float, strength: float,
		size: float, tint := "", more := {}) -> void:
	if clock >= until:
		return
	var source := air.plume(kind, spot, since, strength, size)
	if tint != "":
		source.tint = Color(tint)
	if not more.is_empty():
		source.tune = source.tune.merged(more, true)
	air.lasts(source, until)
	lasting.append(source)


# A handful of sparks that find their way to the ground, and the light they give.
static func _discharge(air: Air, spot: Vector3, when: float, clock: float, seed: float, reach: float, tint: String) -> void:
	if clock > when + 1.0:
		return
	air.cast("arc", spot, when, seed, {"count": 5, "life": 0.28, "spill": 0.06, "speed": reach, "spread": 0.9, "size": 0.20, "tint": tint})
	air.cast("flash", spot, when, seed, {"size": reach * 1.1, "life": 0.22, "tint": tint})
