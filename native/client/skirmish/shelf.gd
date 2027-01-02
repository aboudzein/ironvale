extends RefCounted
## Building models that no match of this session has shown yet, in the order in which one
## is likely to, and how fast they may be made while somebody plays. Making one takes up to
## a tenth of a second, so it comes in two halves, and neither comes at a bad moment.
##
##   shelf.fill(kinds, coastal)          at the start of a match
##   shelf.next(passed, hurry)           once a frame: what to make now, or []
##   shelf.spent(seconds)                how long that took
##   shelf.needed(kind, level, style)    somebody has just put this one up
##
## What next() returns is [kind, level, style, half]. MODEL is the building itself, WEAR
## what its site, its fires and its ruin are made of.
const Structures = preload("res://game/catalogs/structures.gd")
enum { MODEL, WEAR }
## Frames from one half to the next.
const APART := 4
## After one that took a while the next waits this many times as long.
const RESTS := 4.0
## A frame this much longer than usual is busy with something else.
const LONG := 1.4
## Nobody sees much of the Union at first, and the third tier is a long way off.
const ABROAD := 3
const FAR := 4
const THIRD := 4

var _jobs: Array[Array] = []
var _frames := 0
var _since := 0.0
var _cost := 0.0
var _usual := 0.0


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
			_jobs.append([kit[2], kit[3], kit[4], half])


func left() -> int:
	return _jobs.size()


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
	if _frames < APART or not hurry and (busy or _since < _cost * RESTS):
		return []
	_frames = 0
	_since = 0.0
	_cost = 0.0
	return _jobs.pop_front()


func spent(seconds: float) -> void:
	_cost = seconds


## It was made on the spot, because somebody needed it. Its turn is over, and what its
## fires and its ruin need comes next, now that it can be hit.
func needed(kind: String, level: int, style: String) -> void:
	var at := _jobs.find([kind, level, style, WEAR])
	if at < 0:
		return
	_jobs.remove_at(at)
	_jobs.erase([kind, level, style, MODEL])
	_jobs.push_front([kind, level, style, WEAR])


## Everything about this one is there.
func made(kind: String, level: int, style: String) -> void:
	_jobs.erase([kind, level, style, MODEL])
	_jobs.erase([kind, level, style, WEAR])
