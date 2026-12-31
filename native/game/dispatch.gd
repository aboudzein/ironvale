extends RefCounted
## A blueprint records intent. Credits, power, moving obstacles and routes are
## checked by the mission when it actually tries to construct the building.
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const MAX_PLANS := 24
const IDLE := Vector2(-1, -1)

var plans: Array[Dictionary] = []
var rally := IDLE


func problem(g, kind: String, pos: Vector2) -> String:
	if not g.no_rush:
		return "Planning requires No Rush"
	if plans.size() >= MAX_PLANS:
		return "Up to %d sites can be planned" % MAX_PLANS
	var issue: String = g.site_problem(kind, pos)
	if issue != "":
		return issue
	var radius: float = g.catalog[kind].radius
	for site in plans:
		if Terrain.distance(site.pos, pos) < g.catalog[site.kind].radius + radius + 8:
			return "Overlaps another planned site"
	if rally != IDLE and Terrain.distance(rally, pos) < radius + Routes.TANK_RADIUS:
		return "Move the rally point first"
	return ""


func plan(g, kind: String, pos: Vector2) -> String:
	var issue := problem(g, kind, pos)
	if issue.is_empty():
		plans.append({"kind": kind, "pos": pos})
	return issue


func undo() -> String:
	if plans.is_empty():
		return "No planned sites"
	plans.pop_back()
	return ""


## A successful manual build can supersede several reserved footprints.
## Keep plans in insertion order and never let a stale marker break a save.
func built(g, building: Dictionary) -> void:
	for i in range(plans.size() - 1, -1, -1):
		var site := plans[i]
		if Terrain.distance(site.pos, building.pos) < g.catalog[site.kind].radius + building.radius + 8:
			plans.remove_at(i)
	if rally != IDLE and Terrain.distance(rally, building.pos) < Routes.TANK_RADIUS + building.radius:
		rally = IDLE


func rally_problem(g, point: Vector2) -> String:
	if not g.no_rush:
		return "Rally points require No Rush"
	if not g.intel.known(point):
		return "Scout the rally point first"
	if Terrain.blocked(point, Routes.TANK_RADIUS):
		return "Choose open ground for the rally point"
	for building: Dictionary in g.player_obstacles():
		if Terrain.distance(point, building.pos) < Routes.TANK_RADIUS + building.radius:
			return "Rally point inside a building"
	for site in plans:
		if Terrain.distance(point, site.pos) < Routes.TANK_RADIUS + g.catalog[site.kind].radius:
			return "Rally point inside a planned site"
	return ""


func set_rally(g, point: Vector2) -> String:
	if point != IDLE or not g.no_rush:
		var issue := rally_problem(g, point)
		if not issue.is_empty():
			return issue
	rally = point
	return ""


## Only the new arrival gets an order. Army reserves the other vehicles'
## destinations, so consecutive arrivals fan out around the same marker.
func send(g, id: int) -> String:
	if rally == IDLE:
		return ""
	var unit: Dictionary = g.army.get_unit(id)
	if unit.is_empty():
		return "No trained vehicle to dispatch"
	if unit.moving:
		return ""
	return g.command([id], rally)


func snapshot() -> Dictionary:
	return {"plans": plans.duplicate(true), "rally": rally}


func restore(data: Dictionary, g) -> bool:
	if not g.no_rush or data.size() != 2 or not data.get("plans") is Array or not data.get("rally") is Vector2:
		return false
	if data.plans.size() > MAX_PLANS:
		return false
	# Reapply the same placement rules to an isolated candidate. Only swap
	# state once every entry has passed, including relations between sites.
	var candidate = get_script().new()
	for site in data.plans:
		if not site is Dictionary or site.size() != 2 or not site.get("kind") is String or not site.get("pos") is Vector2:
			return false
		if candidate.plan(g, site.kind, site.pos) != "":
			return false
	if candidate.set_rally(g, data.rally) != "":
		return false
	plans = candidate.plans
	rally = candidate.rally
	return true
