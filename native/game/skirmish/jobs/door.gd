extends RefCounted
## Where ground units come out of a building: at its front, or at the next place around it
## from which they get away. A boulder, ore or another building can close a gap in front of
## a door, and no order leads out of one.
##
## A door leads away if its ground is more than a gap, or if a tight place or a gate of their
## own leads on to such ground. So a base behind its own walls sends its units into the yard,
## with the gate open or shut. If no door leads away, as on a small island, they use the ground
## with the most room.
##
##   var doors := Door.new(routes, building, radius)
##   for i in doors.open:             where a unit of this radius has room, the front first
##       if doors.leads(i):           and gets away from there
##           doors.place(i)
##
## `routes` is a grid of routes.gd, or of commander/ground.gd for a plan. Nothing is worked
## out before somebody asks for it. Nearly always that is one door.
const Terrain = preload("res://game/terrain.gd")
const Regions = preload("../regions.gd")
## Where the front of every building looks at angle 0: to the south and a little to the west.
const FRONT := PI * 0.5 + 0.47
const COUNT := 30
## Between the footprint of the building and that of the unit.
const STEP := 27.0
const NONE := -1
var open: Array:
	get:
		if not _looked:
			_looked = true
			open = range(COUNT).filter(_fits)
		return open
var _looked := false
var _routes
var _b: Dictionary
var _radius: float
# The most ground that any door leads to, once somebody has asked.
var _most := NONE


func _init(routes, b: Dictionary, radius: float) -> void:
	_routes = routes
	_b = b
	_radius = radius


## Only some buildings send anybody out on the ground. Aircraft have a way of their own, and
## ships a slip.
static func sends(jobs: Dictionary) -> bool:
	return jobs.has("produce") and not jobs.has("pads") and not jobs.has("dock")


static func front(b: Dictionary) -> float:
	return FRONT + b.get("angle", 0.0)


## The angle of a door on the ground. They take turns to the left and right of the front.
func bearing(i: int) -> float:
	return front(_b) + ceili(i / 2.0) * (-1 if i % 2 else 1) * TAU / COUNT


func place(i: int) -> Vector2:
	return _b.pos + Vector2.from_angle(bearing(i)) * (_b.radius + _radius + STEP) / Terrain.GROUND


func _fits(i: int) -> bool:
	return _routes._open(place(i))


## Does a unit get away from here, or at least as far as from any other door?
func leads(i: int) -> bool:
	var far: int = _routes.far(place(i))
	if far < Regions.GAP:
		return far == _farthest()
	_most = far
	return true


## The first door that will do, or none.
func first() -> int:
	for i in COUNT:
		if _fits(i) and leads(i):
			return i
	return NONE


## Does any door lead away?
func away() -> bool:
	return _farthest() >= Regions.GAP


func _farthest() -> int:
	if _most == NONE:
		_most = 0
		for i: int in open:
			_most = maxi(_most, _routes.far(place(i)))
			if _most >= Regions.GAP:
				break
	return _most
