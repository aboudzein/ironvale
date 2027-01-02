extends RefCounted
## Where ground units come out of a building: at its front, or at the next place around it
## from which they get away. A boulder, ore or another building can close a gap in front of
## a door, and no order leads out of one.
##
## A door leads away if its ground hangs together with a large piece of land, or if a unit
## just fits through to one. No door can lie beyond a wall, so this works in a base behind
## its own walls as well, with the gate open or shut. Where a base splits the land, both
## parts are large and the front stays the front. If no door leads away, as on a small
## island, they use the widest ground there is.
##
##   var doors := Door.new(routes, building, radius)
##   for i in doors.open:             where a unit of this radius has room, the front first
##       if doors.leads(i):           and gets away from there
##           doors.place(i)
##
## `routes` is a grid of routes.gd, or of commander/ground.gd for a plan. Nothing is worked
## out before somebody asks for it. Nearly always that is one door.
const Terrain = preload("res://game/terrain.gd")
## Where the front of every building looks at angle 0: to the south and a little to the west.
const FRONT := PI * 0.5 + 0.47
const COUNT := 30
## Between the footprint of the building and that of the unit.
const STEP := 27.0
## Ground with this many cells of the grid is more than a gap. The largest that the maps
## close off themselves is Kestrel Isle with 222, and the land they leave has thousands.
const ROOM := 400
const UNKNOWN := -2
const NONE := -1
var open: Array
var _routes
var _b: Dictionary
var _radius: float
var _widest := UNKNOWN
var _any := UNKNOWN
# Ground -> whether a unit gets from there to a large piece of land.
var _ways := {}


func _init(routes, b: Dictionary, radius: float) -> void:
	_routes = routes
	_b = b
	_radius = radius
	open = range(COUNT).filter(func(i: int) -> bool: return routes._open(place(i)))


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


## Does a unit get away from here? Where none does, the widest ground has to do, or every
## door if not even that is left.
func leads(i: int) -> bool:
	return _out(i) or not away() and (_routes.land(place(i)) == widest() or _widest == NONE)


func _out(i: int) -> bool:
	var land: int = _routes.land(place(i))
	if land == NONE:
		return false
	if not _ways.has(land):
		_ways[land] = _routes.room(land) >= ROOM or not _routes.legs(place(i), ROOM).is_empty()
	return _ways[land]


## The first door that will do, or none.
func first() -> int:
	for i: int in open:
		if leads(i):
			return i
	return NONE


## Does any door lead away?
func away() -> bool:
	if _any == UNKNOWN:
		_any = int(open.any(_out))
	return _any == 1


## The ground with the most room around this building.
func widest() -> int:
	if _widest == UNKNOWN:
		_widest = NONE
		for i: int in open:
			var land: int = _routes.land(place(i))
			if land != NONE and land != _widest and (_widest == NONE or _routes.room(land) > _routes.room(_widest)):
				_widest = land
	return _widest
