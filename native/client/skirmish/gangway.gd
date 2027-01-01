extends RefCounted
## The ramp of a Landing Craft is one vehicle wide. The rules put everyone ashore in one
## tick and take two aboard in the same moment, so the picture sends them over it one
## after the other. This is the way of one of them from the ramp to where the game has it.
const TICKET := 0.4
## Seconds from the ramp to the place on the beach, less than two tickets, so at most one
## is still rolling when the next comes down.
const ROLLS := 0.8
## Seconds to make up for it once the game wants it elsewhere, and how much sooner those
## who are still on board come down then.
const CATCHES := 0.28
const HURRY := 0.3
## Four units fit on a craft because its hold shows them small. On the ramp they shrink
## and grow on the way.
const STOWED := 0.42

var craft := 0
var ramp: Vector3
## Away from the water, where everyone looks in the end, as a yaw.
var inland := 0.0
## When it comes down.
var starts := 0.0
var rushed := false
var at: Vector3
var yaw := 0.0
var size := STOWED
var over := false
# How far behind the game it was when it began to catch up, and how small.
var _lag := Vector3.INF
var _small := 1.0


func _init(from: int, foot: Vector3, way: float, when: float) -> void:
	craft = from
	ramp = foot
	inland = way
	starts = when
	at = foot
	yaw = way


## Everyone of a craft in the order they come down: who has the longest way goes first,
## and nobody has to pass the one in front of the ramp.
static func order(units: Array, from: Vector2) -> Array:
	units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var far := from.distance_squared_to(a.pos)
		var near := from.distance_squared_to(b.pos)
		return far > near if far != near else a.id < b.id)
	return units


func waits(clock: float) -> bool:
	return clock < starts


## The game has other plans for it: an order, a fight, or the craft leaves.
func rush(clock: float) -> void:
	if rushed:
		return
	rushed = true
	starts = clock + maxf(0.0, starts - clock) * HURRY


## One frame further. `goal` is where the game has it now.
func advance(goal: Vector3, clock: float) -> void:
	if clock < starts:
		return
	if rushed:
		if not _lag.is_finite():
			_lag = at - goal
			_small = size
			starts = clock
		var caught := smoothstep(0.0, 1.0, (clock - starts) / CATCHES)
		at = goal + _lag * (1.0 - caught)
		size = lerpf(_small, 1.0, caught)
		over = caught >= 1.0
		return
	var u := clampf((clock - starts) / ROLLS, 0.0, 1.0)
	over = u >= 1.0
	# Quick off the ramp, and it slows down where it stops.
	var t := 1.0 - (1.0 - u) * (1.0 - u)
	size = lerpf(STOWED, 1.0, smoothstep(0.0, 0.7, u))
	var ahead := Basis(Vector3.UP, inland).x
	var reach := minf(ramp.distance_to(goal) * 0.4, maxf(0.05, (goal - ramp).dot(ahead) * 0.9))
	var first := ramp + ahead * reach
	var second := goal - ahead * reach
	at = ramp.bezier_interpolate(first, second, goal, t)
	var along := ramp.bezier_derivative(first, second, goal, t)
	yaw = inland if over or Vector2(along.x, along.z).length() < 0.001 else -Vector2(along.x, along.z).angle()
