extends RefCounted
## Building models that no match of this session has shown yet, in the order in which one
## is likely to, and how fast they may be made while somebody plays.
##
##   shelf.fill(kinds, coastal)          at the start of a match
##   shelf.work(wear, passed, hurry)     once a frame, with the time the last one took
##   shelf.needed(kind, level, style)    somebody has just put this one up
##
## A job is [kind, level, style, half]. MODEL is the building itself, WEAR what its site,
## its fires and its ruin are made of.
##
## How fast goes by what the jobs cost here. Where they are cheap they fill every frame up
## to a budget, and a quick computer is done in a few seconds. That is also the best for
## it: with pauses in between its processor slows down, and every job takes two or three
## times as long. Where they are dear each one comes alone, with a rest after it, and never
## in a frame that is long already. Two more tries later on are for the case that something
## else was in the way at first.
const Library = preload("res://client/models/library.gd")
const Structures = preload("res://game/catalogs/structures.gd")
enum { MODEL, WEAR }
## Seconds of work in one frame while the jobs are cheap, and what one costs on average
## when they no longer are.
const BUDGET := 0.012
const DEAR := 0.020
## Seconds until each new try, and above which cost there is no point in one.
const PATIENCE: Array[float] = [3.0, 12.0]
const HOPELESS := 0.026
## Frames from one dear job to the next.
const APART := 4
## After one that took a while the next waits this many times as long.
const RESTS := 4.0
## A frame this much longer than usual is busy with something else.
const LONG := 1.4
## Nobody sees much of the Union at first, and the third tier is a long way off.
const ABROAD := 3
const FAR := 4
const THIRD := 4

## What has been made since the program started. It is kept for every further match.
static var _done := {}
## Microseconds. Measurements on a busy machine count the processor's time instead.
static var ticks: Callable = Time.get_ticks_usec

## Whether jobs are cheap here, as far as anybody can tell.
var quick := true
var _jobs: Array[Array] = []
var _frames := 0
var _since := 0.0
# What the last job cost, and what one costs on average.
var _cost := 0.0
var _mean := BUDGET
var _usual := 0.0
var _slow := 0.0
var _tries := 0


## How many steps of building it takes to get to this kind.
static func depth(kind: String, trail := []) -> int:
	var far := 0
	for need: String in Structures.spec(kind).get("needs", []):
		if need not in trail:
			far = maxi(far, 1 + depth(need, trail + [kind]))
	return far


## The lower, the sooner somebody can have one in front of them.
static func rank(kind: String, level: int, style: String) -> int:
	var far := depth(kind)
	return far + (level - 1) * 2 + (ABROAD if style == "cinder" else 0) + (FAR if far >= THIRD else 0)


func fill(kinds: Array, coastal: bool) -> void:
	_jobs.clear()
	var kits := []
	for kind: String in kinds:
		# Nobody can build these without a coast.
		if not coastal and Structures.spec(kind).has("site"):
			continue
		for level in [1, 2, 3]:
			for style: String in ["vale", "cinder"]:
				kits.append([rank(kind, level, style), kits.size(), kind, level, style])
	kits.sort()
	for kit: Array in kits:
		for half in [MODEL, WEAR]:
			var job := [kit[2], kit[3], kit[4], half]
			if not _done.has(_key(job)):
				_jobs.append(job)


func left() -> int:
	return _jobs.size()


# A pack may bring another building under a name that was there before.
static func _key(job: Array) -> Array:
	var spec := Structures.spec(job[0])
	return job + [spec.get("sprite", ""), spec.get("color", "")]


## Make what this frame has room for. `wear` is where the sites and ruins come from.
func work(wear, passed: float, hurry := false) -> void:
	var job := next(passed, hurry)
	var used := 0.0
	while not job.is_empty():
		var start: int = ticks.call()
		if job[3] == MODEL:
			Library.structure(job[0], job[1], job[2]).free()
		else:
			wear.prepare(job[0], job[1], job[2], Structures.spec(job[0]).radius)
		_done[_key(job)] = true
		var took: float = (ticks.call() - start) / 1e6
		spent(took)
		used += took
		job = more(used)


## `passed` is how long the last frame took. In a `hurry` only the distance counts.
func next(passed: float, hurry := false) -> Array:
	if _jobs.is_empty():
		return []
	_frames += 1
	_since += passed
	var busy := _usual > 0.0 and passed > _usual * LONG
	if _frames > 1:
		# The frame after one of ours is long because of it, and says nothing.
		_usual = lerpf(_usual, passed, 0.1) if _usual > 0.0 else passed
	if not quick:
		_slow += passed
		if _tries < PATIENCE.size() and _slow >= PATIENCE[_tries] and _mean < HOPELESS:
			_tries += 1
			quick = true
			_mean = BUDGET
	if quick:
		return [] if busy and _frames > 1 and not hurry else _take()
	if _frames < APART or not hurry and (busy or _since < _cost * RESTS):
		return []
	return _take()


## Another one in the same frame, after so many seconds of work in it, or [].
func more(used: float) -> Array:
	# It may go over by half a job, or the last bit of room would never be used.
	return _take() if quick and not _jobs.is_empty() and used + _mean * 0.5 <= BUDGET else []


func _take() -> Array:
	_frames = 0
	_since = 0.0
	return _jobs.pop_front()


func spent(seconds: float) -> void:
	_cost = seconds
	# One very large building doesn't make a slow computer.
	_mean = lerpf(_mean, minf(seconds, _mean * 4.0), 0.07)
	if quick and _mean > DEAR:
		quick = false
		_slow = 0.0


## It was made on the spot, because somebody needed it. Its turn is over, and what its
## fires and its ruin need comes next, now that it can be hit.
func needed(kind: String, level: int, style: String) -> void:
	var at := _jobs.find([kind, level, style, WEAR])
	if at < 0:
		return
	_jobs.remove_at(at)
	_jobs.erase([kind, level, style, MODEL])
	_done[_key([kind, level, style, MODEL])] = true
	_jobs.push_front([kind, level, style, WEAR])


## Everything about this one is there.
func made(kind: String, level: int, style: String) -> void:
	for half in [MODEL, WEAR]:
		_jobs.erase([kind, level, style, half])
		_done[_key([kind, level, style, half])] = true
