extends RefCounted
## Lights, machinery and exhaust follow the current. `dark` runs from 0, lit, to 1.
##
##   begin(lit, clock)   what it looked like a moment ago
##   present(on, clock)
##   dark                for the coat's lights and the slag
##   time                the clock to animate machinery with. It slows to a stop
##                       in a cut and runs on from there
##
## A lamp stutters as it dies and catches twice before it holds. Both patterns are
## plain functions of the time since the switch.
const DIES := 0.45
const CATCHES := 1.1
const COASTS := 1.4
var dark := 0.0
var time := 0.0
var idle := true
var _on := true
var _since := -INF
var _last := 0.0


## `lit` is what the player saw a moment ago. Something first seen in the dark
## was always dark, and does not stutter.
func begin(lit: bool, clock: float) -> void:
	_on = lit
	_last = clock


func present(on: bool, clock: float) -> void:
	if on != _on:
		_on = on
		_since = clock
	var age := clock - _since
	# Flywheels and fans coast down, and wind up again the same way.
	var speed := clampf(age / COASTS, 0.0, 1.0)
	time += maxf(0.0, clock - _last) * (speed if _on else 1.0 - speed)
	_last = clock
	dark = _lit(age) if _on else _dying(age)
	idle = _on and age >= maxf(CATCHES, COASTS)


## Out for good, or not at all. Nothing changes until the switch is thrown.
func settled(clock: float) -> bool:
	return not _on and clock - _since >= maxf(DIES, COASTS)


static func _dying(age: float) -> float:
	if age >= DIES:
		return 1.0
	return 0.25 if fmod(age, 0.15) > 0.08 else 0.9


static func _lit(age: float) -> float:
	if age >= CATCHES:
		return 0.0
	# Two short catches, a gap, then a last shiver before it holds.
	for spark: Vector2 in [Vector2(0.06, 0.14), Vector2(0.24, 0.30), Vector2(0.52, 0.66)]:
		if age >= spark.x and age < spark.y:
			return 0.1
	return 1.0 if age < 0.74 else 0.35 * (1.0 - (age - 0.74) / (CATCHES - 0.74))


## Exhaust made of ordinary particles, as details.gd and the original yard use.
## Smoke already in the air drifts away, and the pause still freezes it.
static func exhaust(emitters: Array, working: bool, paused: bool) -> void:
	for emitter: CPUParticles3D in emitters:
		emitter.emitting = working
		emitter.speed_scale = 0.0 if paused else 1.0
