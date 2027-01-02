extends RefCounted
const Landing = preload("jobs/landing.gd")
const Flight = preload("jobs/flight.gd")
const Pads = preload("jobs/pads.gd")
## Match-owned side. Commanders attach to side.commander and implement
## tick(game, side). Use side.intel, side.detected and side.scouted for
## reconnaissance, and the commands here for every order.
const Rules = preload("res://game/rules.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Hack = preload("jobs/hack.gd")
const Research = preload("jobs/research.gd")
const Trade = preload("jobs/trade.gd")
const Refit = preload("refit.gd")
const Capture = preload("capture.gd")
const Mend = preload("jobs/mend.gd")
const Garrison = preload("jobs/garrison.gd")
const Gate = preload("jobs/gate.gd")
const Produce = preload("jobs/produce.gd")
const Door = preload("jobs/door.gd")
const Routes = preload("routes.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Builders = preload("jobs/builders.gd")
const Radar = preload("jobs/radar.gd")
const Wall = preload("jobs/wall.gd")
const Orders = preload("orders.gd")
const Fog = preload("fog.gd")
const Terrain = preload("res://game/terrain.gd")
const Targets = preload("field.gd")
var _match: WeakRef
var game:
	get: return _match.get_ref()
var id: String
var name: String
var hq := 0
var credits := Rules.CREDITS
var alloy := 12
var supply := 0
var demand := 0
var dark := []
var last_cuts := []
var crew_used := 0
var crew_total := 0
var builders_used := 0
var builders_total := 0
var rate := 1.0
var earned := 0
var per_minute := 0
var tax := 0
var tax_remainder := 0
var history := [0]
var deposits := []
var orders: Orders
var size := 0
var commander
var buildings := []
var units := []
var trucks := []
var hackers := []
var defending := false
var traced := {}
var researched := []
var flows := {"siphoned": 0, "stolen": 0, "sold": 0, "bought": 0}
var forts := []
var active := []
var projects := []
var radars := []
var veils := []
var shields := []
var field_records := []
var field := Targets.new([])
var sky := Targets.new([])
var aircraft := []
var ships := []
var sea_until := 0
var siren_until := 0
var intel := Fog.new()
var outposts := []
var scouted := {}
var kills := {}
var lost := {}
var vanguard := 0
var recovery := 0


func _init(g, owner: String, title: String) -> void:
	_match = weakref(g)
	orders = Orders.new(self)
	id = owner
	name = title


func sees(pos: Vector2) -> bool:
	return intel.visible(pos)


func shows(record: Dictionary) -> bool:
	if record.get("owner") == id:
		return true
	return not record.get("hidden", false) and not record.get("inside", 0) \
			and (traced.has(record.get("id", 0)) or sees(record.pos))


func offshore_deposits() -> Array:
	return Builders.Harbor.deposits(self)


func in_reach(unit_id: int) -> int:
	var u: Dictionary = game.find(unit_id)
	if u.get("owner") != id:
		return 0
	var mobile := u.has("order")
	if mobile:
		if not u.damage or u.inside or u.refitting:
			return 0
	elif not u.get("jobs", {}).has("weapon") or u.stats.aims != ["hull"] or not u.working or game.weapon_owner(u) != id:
		return 0
	var stats: Dictionary = u if mobile else u.stats
	var t: Dictionary = game.Weapon._choose(game, u, stats, mobile)
	return t.id if t and (stats.get("spot", false) or shows(t)) else 0


func detected(pos: Vector2) -> bool:
	return sees(pos) or Radar.contact(self, pos)


# Never hand out a live record or a destination under fog. Radar alone
# marks a position, while visual contact allows an explicit attack order.
func contacts() -> Array:
	var result := []
	for u in game.units + game.trucks:
		if u.owner == id or u.get("inside", 0) or u.get("hidden", false):
			continue
		if shows(u):
			result.append({"pos": u.pos, "id": u.id, "kind": u.kind})
		elif Radar.contact(self, u.pos):
			result.append({"pos": u.pos, "id": 0, "kind": ""})
	return result


func missing(kind: String) -> Array:
	return Builders.missing(self, kind)


func _building(site: int) -> Dictionary:
	var b: Dictionary = game.find(site)
	if game.finished() or b.get("owner") != id or not b.has("ready"):
		return {}
	return b


func waiting(site: int) -> String:
	return _building(site).get("why", "Select your own building")


func problem(kind: String, pos: Vector2, angle := 0.0, preview := false) -> String:
	return Builders.problem(game, self, kind, pos, angle, [], false, false, preview)


func place(kind: String, pos: Vector2, angle := 0.0) -> String:
	return Builders.place(game, self, kind, [pos], angle)


# A full base can trade the old lot for a new one. Commit the sale
# only once the construction crew has checked the ground under fog.
func relocate(site: int, pos: Vector2) -> String:
	var b := _building(site)
	if not b or b.fort or site == hq:
		return "Choose a building to replace"
	return Builders.place(game, self, b.kind, [pos], b.angle, site)


func place_line(kind: String, points: Array, angle := 0.0) -> String:
	return Builders.place_line(game, self, kind, points, angle)


## Where ground units will come out of each of these buildings, as far as the player can
## know. They may already stand or still be in hand. An empty answer means that nobody
## comes out at all. `front` is false if they have to use another door, and `away` if even
## that one opens to ground that is cut off.
func exits(kind: String, points: Array, angle: float) -> Array:
	return exits_of(points.map(func(p: Vector2) -> Dictionary: return {"kind": kind, "pos": p, "angle": angle}))


## The same for sites of any kind that will all stand one day, such as those marked for
## later. Those that send nobody out are only in the way of the others.
func exits_of(sites: Array) -> Array:
	var planned := []
	for site: Dictionary in sites:
		if site.kind != "gate" and not buildings.any(func(b): return b.pos == site.pos):
			planned.append({"id": -1, "owner": id, "jobs": {}, "fort": false, "radius": Buildings.spec(site.kind).radius,
				"slots": Wall.slots(site.kind, site.pos, site.angle)})
	return sites.map(func(site: Dictionary) -> Dictionary:
		var spec := Buildings.spec(site.kind)
		if not Door.sends(spec.jobs):
			return {}
		var radius := 0.0
		for unit in spec.jobs.produce.units:
			radius = maxf(radius, Units.spec(unit).radius)
		var doors := Door.new(game.charted_land(radius, planned), {"pos": site.pos, "angle": site.angle, "radius": spec.radius}, radius)
		var i := doors.first()
		return {} if i == Door.NONE else {"bearing": doors.bearing(i), "pos": doors.place(i), "front": i == 0, "away": doors.away()})


func wall_line(start: Vector2, end: Vector2) -> Array:
	return Wall.line(self, start, end)


func place_wall(start: Vector2, end: Vector2) -> String:
	return Builders.place(game, self, "wall", wall_line(start, end), ((end - start) * Terrain.GROUND).angle())


func upgrade(site: int) -> String:
	var b := _building(site)
	return Builders.upgrade(game, self, b) if b else "Select your own building"


func cancel(site: int) -> String:
	var b := _building(site)
	return Builders.cancel(game, self, b) if b else "Select your own building"


func sell(site: int) -> String:
	var b := _building(site)
	if not b or site == hq:
		return "Choose a building other than headquarters"
	if b.jobs.has("pads") and aircraft.any(func(u): return u.home == site and u.armor == "light"):
		return "Aircraft are on the pads"
	if b.raising or b.project or not b.queue.is_empty() or not b.garrison.is_empty():
		return "Cancel work and empty the building first"
	if b.working and b.stats.has("crew") and crew_total - b.stats.crew < crew_used:
		return "Provide housing for the displaced crew first"
	var refund := floori(b.spent * 0.75 * b.hp / b.max_hp)
	credits += refund
	var data: Dictionary = game.describe(b)
	data.amount = refund
	game.event(self, "sell", data)
	game.remove(b)
	game.refresh(self, true)
	return ""


func switch(site: int) -> String:
	var b := _building(site)
	if not b or not b.ready or site == hq:
		return "Choose a finished building other than headquarters"
	b.on = not b.on
	if b.jobs.has("gate") and not b.on:
		Gate.close(game, self, b)
	game.refresh(self, b.jobs.has("gate"))
	return ""


## A finished Yard is enough, even in the dark. Otherwise losing a power plant
## would also switch off the means to bring it back.
func can_rebuild() -> bool:
	return buildings.any(func(b): return b.ready and b.jobs.has("builders") and b.id != hq)


func rebuild(site: int) -> String:
	for ruin in game.ruins:
		if ruin.id == site and ruin.owner == id:
			if not can_rebuild():
				return "Requires an Engineering Yard"
			var result := place(ruin.kind, ruin.pos, ruin.angle)
			if result == "":
				game.ruins.erase(ruin)
			return result
	return "Choose one of your ruins"


func declare_war() -> String:
	if game.phase != "prep":
		return "Ceasefire has ended"
	game.phase = "combat"
	game.event(self, "war")
	return ""


func train(site: int, unit: String) -> String:
	return Produce.train(self, _building(site), unit)


func untrain(site: int) -> String:
	return Produce.cancel(self, _building(site))


func rally(site: int, pos: Vector2) -> String:
	return Produce.rally(_building(site), pos)


func move(ids: Array, pos: Vector2) -> String:
	return Flight.order(game, self, ids, "move", pos)


func guard(ids: Array, pos: Vector2) -> String:
	return Flight.order(game, self, ids, "guard", pos)


func attack(ids: Array, target: int) -> String:
	return Flight.order(game, self, ids, "attack", Vector2.ZERO, target)


func hold(ids: Array) -> String:
	return Flight.order(game, self, ids, "hold", Vector2.ZERO)


func patrol(ids: Array, from: Vector2, to: Vector2) -> String:
	return Flight.order(game, self, ids, "patrol", from, 0, to)


func load(craft: int, ids: Array) -> String:
	return Landing.embark(game, self, game.find(craft), ids)


func unload(craft: int, pos: Vector2) -> String:
	return Landing.unload(game, self, game.find(craft), pos)


func home(ids: Array) -> String:
	return Flight.order(game, self, ids, "home", Vector2.ZERO)


func armed_in(aircraft_id: Variant) -> int:
	var u: Dictionary = game.find(aircraft_id) if aircraft_id is int else (aircraft_id if aircraft_id is Dictionary else {})
	if u.get("owner") != id or u.get("flight") != "parked":
		return -1
	if u.arms >= 1.0:
		return 0
	var b := _building(u.home)
	if not b or not Pads.operating(b):
		return -1
	return ceili((u.cooldown if u.kind == "jet" else (1.0 - u.arms) * u.arm) - 1e-9)


func strike(pos: Vector2) -> String:
	return Flight.strike(game, self, pos)


func strike_ready() -> String:
	return Flight.strike_ready(self)


func mark(target: int) -> String:
	if game.finished() or not scouted.has(target):
		return "Scout an enemy building first"
	if target in orders.marks:
		return "Already marked"
	orders.marks.append(target)
	return ""


func unmark(target: int) -> String:
	if game.finished() or target not in orders.marks:
		return "Choose a marked building"
	orders.marks.erase(target)
	return ""


func watch_over(pos: Vector2) -> String:
	return orders.watch_over(pos)


func repair(site: int, automatic := false) -> String:
	return Mend.repair(game, self, site, automatic)


func enter(ids: Array, bunker: int) -> String:
	return Garrison.enter(game, self, ids, _building(bunker))


func leave(bunker: int) -> String:
	return Garrison.leave(game, self, _building(bunker))


func mend(ids: Array, target: int) -> String:
	return Mend.mend(game, self, ids, target)


func capture(ids: Array, target: int) -> String:
	return Capture.order(game, self, ids, game.find(target))


func refit_cost(unit: int) -> Dictionary:
	return Refit.cost(game.find(unit))


func refit(unit: int) -> String:
	return Refit.begin(game, self, game.find(unit))


func researchable(lab: int, project: String) -> String:
	return Research.problem(self, _building(lab), project)


func research(lab: int, project: String) -> String:
	return Research.begin(self, _building(lab), project)


func abandon(lab: int) -> String:
	return Research.abandon(self, _building(lab))


func boost(project: String) -> float:
	return Projects.spec(project).factor if project in researched else 1.0


func trade(terminal: int, mode: String) -> String:
	var b := _building(terminal)
	var error := Trade.change(b, mode)
	if not error:
		for id in b.freight:
			var r: Dictionary = game.find(id).rig
			if not r.bill:
				r.layout = -1
	return error


func hacker(number: int) -> Dictionary:
	for h in hackers:
		if h.id == number:
			return h
	return {}


func recruit(bureau: int) -> String:
	return Hack.recruit(game, self, _building(bureau))


func dismiss(number: int) -> String:
	return Hack.dismiss(game, self, hacker(number))


func hackable(number: int, op: String, target := 0) -> String:
	return Hack.problem(game, self, hacker(number), op, target)


func hack(number: int, op: String, target := 0) -> String:
	return Hack.start(game, self, hacker(number), op, target)


func unhack(number: int) -> String:
	return Hack.stop(game, hacker(number))


func due(number: int) -> int:
	return Hack.due(game, hacker(number))


func reading(number: int) -> Dictionary:
	return Hack.reading(game, hacker(number))



func weapon_owner(b: Dictionary) -> String:
	return game.weapon_owner(b)


func hostile_guns() -> Array:
	var result := []
	for b in scouted.values():
		if b.working and (b.jobs.has("weapon") or b.jobs.has("garrison")) and weapon_owner(b) != id:
			result.append(b)
	for b in buildings:
		if b.working and b.jobs.has("weapon") and weapon_owner(b) != id:
			result.append(b)
	result.sort_custom(func(a, b): return a.id < b.id)
	return result


func countdowns() -> Array:
	return game.strategic.countdowns(self)


func missiles() -> Array:
	return game.strategic.missiles(self)


func scans() -> Array:
	return game.strategic.scans(self)


func domes() -> Array:
	return game.strategic.domes(self)


func craters() -> Array:
	return game.strategic.craters(self)


func caught(pos: Vector2, reach: float) -> Array:
	var ids := []
	for b in buildings:
		if Terrain.distance(pos, b.pos) <= reach:
			ids.append(b.id)
	return ids


func scannable(station: int, pos: Vector2) -> String:
	return game.strategic.check(self, station, "scan", pos)


func scan(station: int, pos: Vector2) -> String:
	var reason := scannable(station, pos)
	if not reason:
		game.strategic.scan(self, game.find(station), pos)
	return reason


func fireable(silo: int, pos: Vector2) -> String:
	return game.strategic.check(self, silo, "silo", pos)


func fire_silo(silo: int, pos: Vector2) -> String:
	var reason := fireable(silo, pos)
	if not reason:
		game.strategic.fire(self, game.find(silo), pos)
	return reason


func protectable(projector: int, pos: Vector2, ids := []) -> String:
	return game.strategic.check(self, projector, "bastion", pos, ids)


func protect(projector: int, pos: Vector2, ids := []) -> String:
	var reason := protectable(projector, pos, ids)
	if not reason:
		game.strategic.protect(self, game.find(projector), pos, ids)
	return reason


func ration(battery: int, on: bool) -> String:
	var b := _building(battery)
	if not b or not b.has("ration") or not b.ready:
		return "Choose a finished Interceptor Battery"
	b.ration = on
	b.manual = true
	return ""
