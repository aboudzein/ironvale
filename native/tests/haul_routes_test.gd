extends SceneTree
## Exercise autonomous routes independently of mission ticks or presentation.
const Catalog = preload("res://game/catalog.gd")
const HaulRoutes = preload("res://game/haul_routes.gd")
const Routes = preload("res://game/navigation.gd")
const Terrain = preload("res://game/terrain.gd")
const LARGE = preload("res://maps/highland-reach.json")
const HOME := Vector2(540, 900)
var passed := 0
var failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _initialize() -> void:
	var original := Terrain.current
	_starting_city()
	Terrain.use_map(Terrain.decode(LARGE.data))
	_starting_city()
	var raw: Dictionary = Terrain.DEFAULT.data.duplicate(true)
	raw.ore = [[1340, 900], [500, 1760]]
	for key in ["edges", "rocks", "camps", "lakes"]:
		raw[key] = []
	Terrain.use_map(Terrain.decode(raw))
	_construction()
	_shared_ore()
	_disconnected()
	Terrain.use_map(original)
	print("Haul routes: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _starting_city() -> void:
	var buildings := []
	for i in Catalog.STARTING.size():
		var id: String = Catalog.STARTING[i]
		buildings.append(Catalog.structure(Catalog.CORE[id], id, Terrain.START[i]))
	var planner := HaulRoutes.new(buildings)
	var home := Terrain.START[4]
	var deposits := Terrain.ORE.duplicate()
	deposits.reverse()
	var result := planner.plan(home, deposits)
	_check(not result.is_empty(), "Missing starter route on " + Terrain.current.name)
	if result.is_empty():
		return
	_check(result.ore == Terrain.ORE[0] and result == planner.plan(home, Terrain.ORE), "Use nearest known ore without modifying inputs")
	_check(result.dock.y > home.y and result.path.front() == result.dock and result.path.back() == result.mine, "Dock and mine endpoints")
	_check(is_equal_approx(Terrain.distance(result.dock, home), 77.0 + HaulRoutes.DOCK_OFFSET), "Bed must reach the refinery")
	_check(is_equal_approx(Terrain.distance(result.mine, result.ore), HaulRoutes.MINE_RADIUS), "Bucket must reach the seam")
	var length := Routes.length_from(result.dock, result.to_mine)
	_check(length > 175 and length < 235, "Keep the opening shuttle visible")
	_check(result.to_dock.is_empty() and result.to_mine == result.path.slice(1), "Initial departure")
	var inbound := planner.plan(home, deposits, result.mine)
	_check(inbound.to_mine.is_empty() and inbound.to_dock.back() == result.dock, "Return from existing berth")
	_check(planner.plan(home, []).is_empty() and planner.plan(Vector2.ZERO, deposits).is_empty(), "Missing deposit or refinery")
	_check(not planner.valid_path(home, []) and not planner.valid_path(result.mine, [home]), "Truck inside a structure")
	_check(not planner.valid_path(result.mine, [Vector2(NAN, 0)]) and not planner.valid_path(result.mine, [false]), "Invalid saved waypoint")


func _construction() -> void:
	var buildings := [{"pos": HOME, "radius": 77}]
	var base := HaulRoutes.new(buildings)
	var first := base.plan(HOME, Terrain.ORE)
	var site: Vector2 = first.dock.lerp(first.mine, 0.5)
	var origin: Vector2 = first.dock.lerp(first.mine, 0.75)
	buildings.append({"pos": site, "radius": 94})
	var planner := HaulRoutes.new(buildings)
	_check(not planner.valid_path(first.dock, first.to_mine), "A new factory obstructs the old trip")
	_check(planner.plan(HOME, Terrain.ORE, site).is_empty(), "A planner cannot silently reposition a truck")
	var rerouted := planner.plan(HOME, Terrain.ORE, origin)
	_check(not rerouted.is_empty() and rerouted.path.size() > 2, "A factory should cause a detour")
	if rerouted.is_empty():
		return
	_check(rerouted.ore == first.ore and planner.valid_path(rerouted.dock, rerouted.path), "Keep a reachable ore assignment")
	_check(planner.valid_path(origin, rerouted.to_mine) and rerouted.to_mine.back() == rerouted.mine, "Resume outbound at the current position")
	_check(planner.valid_path(origin, rerouted.to_dock) and rerouted.to_dock.back() == rerouted.dock, "Return loaded along a safe route")
	var back: Array = rerouted.path.duplicate()
	back.reverse()
	_check(planner.valid_path(rerouted.mine, back), "An entire circuit must be reversible")
	buildings.pop_back()
	_check(HaulRoutes.new(buildings).plan(HOME, Terrain.ORE) == first, "Selling the factory restores the shorter path")
	buildings.append({"pos": HOME + Vector2(0, 110), "radius": 58})
	var alternate := HaulRoutes.new(buildings).plan(HOME, Terrain.ORE)
	_check(not alternate.is_empty() and alternate.dock != first.dock, "Move a covered dock to a clear side of the refinery")


func _shared_ore() -> void:
	var other := HOME - Vector2(0, 160)
	var buildings := [{"pos": HOME, "radius": 77}, {"pos": other, "radius": 77}]
	var planner := HaulRoutes.new(buildings)
	var first := planner.plan(HOME, [Terrain.ORE[0]])
	var second := planner.plan(other, [Terrain.ORE[0]])
	_check(not first.is_empty() and not second.is_empty(), "A shared seam can service multiple refineries")
	if not first.is_empty() and not second.is_empty():
		_check(Terrain.distance(first.mine, second.mine) >= 2.0 * HaulRoutes.RADIUS, "Leave room for both trucks to load")
		_check(planner.plan(other, [Terrain.ORE[0]]) == second, "Planning twice keeps the same berth")


func _disconnected() -> void:
	var buildings := [{"pos": HOME, "radius": 77}]
	for y in range(80, 2600, 150):
		buildings.append({"pos": Vector2(925, y), "radius": 104})
	var planner := HaulRoutes.new(buildings)
	_check(planner.plan(HOME, [Terrain.ORE[0]]).is_empty(), "Do not pass through a sealed wall")
	var fallback := planner.plan(HOME, Terrain.ORE)
	_check(not fallback.is_empty() and fallback.ore == Terrain.ORE[1], "Find a farther accessible seam")
	for i in 8:
		var offset := Vector2.from_angle(TAU * i / 8) * 160 / Terrain.GROUND
		buildings.append({"pos": HOME + offset, "radius": 54})
	_check(HaulRoutes.new(buildings).plan(HOME, Terrain.ORE).is_empty(), "A sealed refinery has no workable dock")
